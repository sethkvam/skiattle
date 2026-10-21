"""Export the true-scale master data to the Godot/Terrain3D project.

usage: 50_export_engine.py [exaggeration]

Godot frame (metres): x = east, y = up, z = south, origin at config.ORIGIN_E/N.
Terrain3D vertices sit exactly on the 2 m grid E = XMIN + 2j, N = YMAX - 2i
(pixel-is-point), so the heightmap imports at (XMIN-ORIGIN_E, 0, ORIGIN_N-YMAX),
which config places on a Terrain3D region corner.

Vertical exaggeration k applies to the ground (terrain, bridges, water levels).
Buildings keep their true lidar height above their exaggerated base, so the
skyline proportions stay real while the hills get steeper.

Writes (data/out/engine/):  heights.exr (true scale, k is applied on import),
color.png, manifest.json, checkpoints.json; and glb meshes into game/assets/.
"""
import json
import math
import os
import re
import sys
import time

os.environ["OPENCV_IO_ENABLE_OPENEXR"] = "1"
import cv2  # noqa: E402
import geopandas as gpd  # noqa: E402
import mapbox_earcut as earcut  # noqa: E402
import numpy as np  # noqa: E402
import rasterio  # noqa: E402
import trimesh  # noqa: E402
from rasterio.features import rasterize  # noqa: E402
from shapely.geometry import MultiPolygon, Polygon  # noqa: E402
from shapely.geometry.polygon import orient  # noqa: E402

from config import (CRS, ENGINE_SPACING, ORIGIN_E, ORIGIN_N, OUT, REGION_M, ROOT, WORK, XMAX,  # noqa: E402
                    XMIN, YMAX, YMIN)

SPACING = ENGINE_SPACING
SEAFLOOR_CLAMP = -30.0  # deeper water is never seen and only widens the height range
MESH_TILE = REGION_M
TALL = 25.0  # buildings at least this tall stay visible across the whole map
ENGINE = OUT / "engine"
ASSETS = ROOT / "game" / "assets"
NODATA = -9999.0

ROAD_WIDTH = {"motorway": 16, "trunk": 14, "primary": 13, "secondary": 11, "tertiary": 10,
              "motorway_link": 8, "trunk_link": 8, "primary_link": 8, "secondary_link": 7,
              "residential": 8, "unclassified": 8, "living_street": 6, "service": 5,
              "pedestrian": 6, "footway": 2.5, "path": 2, "cycleway": 3, "steps": 2.5, "track": 3}

SNOW = (236, 241, 248)
GROOMED = (196, 206, 222)
CANOPY = (150, 178, 160)
SHORE = (205, 198, 182)


def gx(e):
    return e - ORIGIN_E


def gz(n):
    return ORIGIN_N - n


def tag(other, key):
    m = re.search(r'"%s"=>"([^"]*)"' % re.escape(key), other or "")
    return m.group(1) if m else None


# ---------------------------------------------------------------- terrain ----

def heights_and_color(roads, buildings, water):
    W, H = int((XMAX - XMIN) / SPACING) + 1, int((YMAX - YMIN) / SPACING) + 1
    hts = np.empty((H, W), np.float32)
    canopy = np.zeros((H, W), bool)
    with rasterio.open(OUT / "dem_1m.tif") as dem, rasterio.open(OUT / "dsm_1m.tif") as dsm:
        assert dem.res == (1.0, 1.0)
        # Vertex (i, j) at N = YMAX - 2i, E = XMIN + 2j: mean of the four 1 m cells
        # touching that corner. Read padded by one cell; boundless edges replicate.
        strip = 1000
        for i0 in range(0, H, strip):
            i1 = min(i0 + strip, H)
            rows = rasterio.windows.Window(-1, 2 * i0 - 1, 2 * W, 2 * (i1 - i0))
            a = dem.read(1, window=rows, boundless=True, fill_value=NODATA)
            s = dsm.read(1, window=rows, boundless=True, fill_value=NODATA)
            for arr in (a, s):
                bad = arr == NODATA
                if bad.any():
                    arr[bad] = np.nan
            blk = a.reshape(i1 - i0, 2, W, 2)
            v = np.nanmean(blk, axis=(1, 3))
            sv = np.nanmax(s.reshape(i1 - i0, 2, W, 2), axis=(1, 3))
            hts[i0:i1] = v
            canopy[i0:i1] = (sv - v) > 3.0
    hts = np.nan_to_num(hts, nan=SEAFLOOR_CLAMP)
    np.maximum(hts, SEAFLOOR_CLAMP, out=hts)

    tr = rasterio.transform.from_origin(XMIN - SPACING / 2, YMAX + SPACING / 2, SPACING, SPACING)
    shape = (H, W)
    bmask = rasterize(((g, 1) for g in buildings.geometry), out_shape=shape, transform=tr, dtype="uint8") > 0
    road_geoms = [(g.buffer(ROAD_WIDTH.get(h, 4) / 2, cap_style="flat"), 1)
                  for g, h in zip(roads.geometry, roads.highway)]
    rmask = rasterize(road_geoms, out_shape=shape, transform=tr, dtype="uint8") > 0
    wmask = rasterize(((g, 1) for g in water.geometry), out_shape=shape, transform=tr, dtype="uint8") > 0

    color = np.empty((H, W, 4), np.uint8)
    color[..., :3] = SNOW
    color[..., 3] = 255
    color[canopy & ~bmask] = (*CANOPY, 255)
    color[(hts < 2.5) & (hts > 0.3) & ~wmask] = (*SHORE, 255)
    color[rmask] = (*GROOMED, 255)
    return hts, color


# ---------------------------------------------------------------- meshes -----

def flat_mesh(poly, y, rgb):
    """Horizontal polygon at height y, triangles wound to face +y (glTF front = CCW)."""
    rings = [np.asarray(poly.exterior.coords)[:-1, :2]] + [np.asarray(r.coords)[:-1, :2] for r in poly.interiors]
    rings = [r for r in rings if len(r) >= 3]
    if not rings:
        return None
    flat = np.vstack(rings)
    ends = np.cumsum([len(r) for r in rings]).astype(np.uint32)
    tri = earcut.triangulate_float64(flat, ends).reshape(-1, 3).astype(np.int64)
    if not len(tri):
        return None
    v = np.column_stack([gx(flat[:, 0]), np.full(len(flat), y), gz(flat[:, 1])])
    n = np.cross(v[tri[:, 1]] - v[tri[:, 0]], v[tri[:, 2]] - v[tri[:, 0]])
    tri[n[:, 1] < 0] = tri[n[:, 1] < 0][:, ::-1]
    return v, tri, np.tile(rgb, (len(v), 1))


def polygon_mesh(poly, z_bottom, z_top, wall_rgb, roof_rgb):
    """Flat-roofed prism in Godot coordinates; separate vertices per face for flat shading."""
    poly = orient(poly, sign=1.0)  # exterior CCW, holes CW -> wall normals point outward
    roof = flat_mesh(poly, z_top, roof_rgb)
    if roof is None:
        return None
    verts, faces, cols = [roof[0]], [roof[1]], [roof[2]]
    n0 = len(roof[0])
    rings = [np.asarray(poly.exterior.coords)[:-1, :2]] + [np.asarray(r.coords)[:-1, :2] for r in poly.interiors]
    for r in rings:
        if len(r) < 3:
            continue
        nxt = np.roll(r, -1, axis=0)
        m = len(r)
        quad = np.empty((m * 4, 3))
        quad[0::4] = np.column_stack([gx(r[:, 0]), np.full(m, z_bottom), gz(r[:, 1])])
        quad[1::4] = np.column_stack([gx(nxt[:, 0]), np.full(m, z_bottom), gz(nxt[:, 1])])
        quad[2::4] = np.column_stack([gx(nxt[:, 0]), np.full(m, z_top), gz(nxt[:, 1])])
        quad[3::4] = np.column_stack([gx(r[:, 0]), np.full(m, z_top), gz(r[:, 1])])
        idx = n0 + np.arange(m)[:, None] * 4
        f = np.vstack([np.hstack([idx, idx + 1, idx + 2]), np.hstack([idx, idx + 2, idx + 3])])
        verts.append(quad)
        faces.append(f)
        cols.append(np.tile(wall_rgb, (len(quad), 1)))
        n0 += len(quad)
    return np.vstack(verts), np.vstack(faces), np.vstack(cols)


def merge(parts):
    parts = [p for p in parts if p is not None]
    if not parts:
        return None
    vs, fs, cs, n = [], [], [], 0
    for v, f, c in parts:
        vs.append(v)
        fs.append(f + n)
        cs.append(c)
        n += len(v)
    m = trimesh.Trimesh(np.vstack(vs), np.vstack(fs), vertex_colors=np.hstack(
        [np.vstack(cs), np.full((n, 1), 255)]).astype(np.uint8), process=False)
    return m


def export_glb(meshes, path):
    """meshes: dict node_name -> Trimesh. A '-col' suffix makes Godot build trimesh collision."""
    scene = trimesh.Scene()
    for name, m in meshes.items():
        if m is not None and len(m.faces):
            scene.add_geometry(m, node_name=name, geom_name=name)
    if scene.geometry:
        path.parent.mkdir(parents=True, exist_ok=True)
        scene.export(path)
        return True
    return False


def building_tiles(b, k):
    rng = np.random.default_rng(7)
    shade = rng.integers(150, 200, len(b))
    files = []
    b = b.assign(tx=np.floor((b.centroid.x - XMIN) / MESH_TILE).astype(int),
                 ty=np.floor((YMAX - b.centroid.y) / MESH_TILE).astype(int), shade=shade)
    for (tx, ty), grp in b.groupby(["tx", "ty"]):
        out = {}
        for label, sel in (("tall", grp.height >= TALL), ("low", grp.height < TALL)):
            parts = []
            for geom, base, h, s in zip(grp.geometry[sel], grp.base[sel], grp.height[sel], grp.shade[sel]):
                polys = geom.geoms if isinstance(geom, MultiPolygon) else [geom]
                for p in polys:
                    parts.append(polygon_mesh(p, k * base - 2.0, k * base + h, (s, s, s + 8), SNOW))
            out[f"bldg_{label}_{tx}_{ty}-col"] = merge(parts)
        for label in ("tall", "low"):
            f = ASSETS / "buildings" / f"{label}_{tx}_{ty}.glb"
            if export_glb({kk: v for kk, v in out.items() if f"_{label}_" in kk}, f):
                files.append({"path": f"res://assets/buildings/{f.name}", "kind": label})
    return files


def bridges(k):
    g = gpd.read_file(WORK / "osm.gpkg", layer="lines", columns=["highway", "name", "other_tags"],
                      where="highway IS NOT NULL AND other_tags LIKE '%\"bridge\"=>\"yes\"%'").to_crs(CRS)
    g = g[g.length > 20]
    parts = []
    with rasterio.open(OUT / "dsm_1m.tif") as dsm, rasterio.open(OUT / "dem_1m.tif") as dem:
        for line, hw in zip(g.geometry, g.highway):
            n = max(int(line.length / 2), 2)
            pts = [line.interpolate(t, normalized=True) for t in np.linspace(0, 1, n)]
            xy = [(p.x, p.y) for p in pts]
            zs = np.array([v[0] for v in dsm.sample(xy)], float)
            zg = np.array([v[0] for v in dem.sample(xy)], float)
            zs[zs == NODATA] = np.nan
            # Deck: running median of the surface along the centreline (cars, lamps and
            # spans of girders cancel out), never below the ground it sits on.
            win = 7
            pad = np.pad(zs, win // 2, mode="edge")
            deck = np.array([np.nanmedian(pad[i:i + win]) for i in range(n)])
            deck = np.fmax(np.nan_to_num(deck, nan=-1e9), zg)
            w = ROAD_WIDTH.get(hw, 6) / 2
            p = np.array(xy)
            d = np.gradient(p, axis=0)
            d /= np.linalg.norm(d, axis=1, keepdims=True) + 1e-9
            nrm = np.column_stack([-d[:, 1], d[:, 0]])
            L, R = p + nrm * w, p - nrm * w
            top, bot = k * deck + 0.3, k * deck - 1.2
            v = []
            for side, yy in ((L, top), (R, top), (L, bot), (R, bot)):
                v.append(np.column_stack([gx(side[:, 0]), yy, gz(side[:, 1])]))
            V = np.vstack(v)
            f = []
            for i in range(n - 1):
                a, b_, c, d_ = i, n + i, 2 * n + i, 3 * n + i
                f += [[a, b_, b_ + 1], [a, b_ + 1, a + 1],          # deck top
                      [c, c + 1, d_ + 1], [c, d_ + 1, d_],          # underside
                      [a, a + 1, c + 1], [a, c + 1, c],             # left edge
                      [b_, d_, d_ + 1], [b_, d_ + 1, b_ + 1]]       # right edge
            parts.append((V, np.array(f), np.tile((176, 182, 192), (len(V), 1))))
    m = merge(parts)
    export_glb({"bridges-col": m}, ASSETS / "bridges.glb")
    return len(g)


def space_needle(k):
    export_glb({"space_needle-col": space_needle_mesh(k)}, ASSETS / "space_needle.glb")


def space_needle_mesh(k):
    prof = json.loads((OUT / "space_needle_profile.json").read_text())
    ground = prof["ground_m"]
    zr = np.array(prof["profile"])
    # Below ~28 m the 30 m search radius catches trees and the pavilion: use the
    # leg spread instead.
    low = zr[:, 0] < ground + 28
    zr[low, 1] = np.minimum(zr[low, 1], 13.0)
    seg = 48
    ang = np.linspace(0, 2 * math.pi, seg, endpoint=False)
    rings = []
    for z, r in zr:
        y = k * ground + (z - ground)  # true structure height above exaggerated ground
        rings.append(np.column_stack([gx(prof["axis_e"] + r * np.cos(ang)), np.full(seg, y),
                                      gz(prof["axis_n"] + r * np.sin(ang))]))
    V = np.vstack(rings + [[[gx(prof["axis_e"]), k * ground + prof["top_m"] - ground, gz(prof["axis_n"])]]])
    f = []
    for i in range(len(rings) - 1):
        for j in range(seg):
            a, b = i * seg + j, i * seg + (j + 1) % seg
            c, d = a + seg, b + seg
            f += [[a, c, b], [b, c, d]]
    apex = len(V) - 1
    last = (len(rings) - 1) * seg
    f += [[last + j, apex, last + (j + 1) % seg] for j in range(seg)]
    return trimesh.Trimesh(V, np.array(f), vertex_colors=np.tile((222, 226, 232, 255), (len(V), 1)), process=False)


def water_bodies(water, levels, k):
    meshes = {}
    for name, info in levels.items():
        if name.startswith("Puget") or info.get("tidal"):
            continue
        poly = water[water.name == name].union_all()
        parts = [flat_mesh(p.simplify(1.0), k * info["surface_m"] + 0.05, (40, 70, 95))
                 for p in (poly.geoms if hasattr(poly, "geoms") else [poly])
                 if isinstance(p, Polygon) and p.area > 2000]
        meshes[re.sub(r"\W+", "_", name)] = merge(parts)
    export_glb(meshes, ASSETS / "lakes.glb")


# ---------------------------------------------------------------- main -------

def main():
    k = float(sys.argv[1]) if len(sys.argv) > 1 else 1.0
    t0 = time.time()
    ENGINE.mkdir(parents=True, exist_ok=True)
    b = gpd.read_file(OUT / "buildings.gpkg")
    roads = gpd.read_file(WORK / "osm.gpkg", layer="lines", columns=["highway", "other_tags"],
                          where="highway IS NOT NULL").to_crs(CRS)
    roads = roads[~roads.other_tags.fillna("").str.contains('"tunnel"=>"yes"')]
    water = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["name", "natural"],
                          where="natural='water' OR landuse='reservoir'").to_crs(CRS)
    levels = json.loads((OUT / "water_levels.json").read_text())

    ip = (gx(XMIN), gz(YMAX))
    assert ip[0] % REGION_M == 0 and ip[1] % REGION_M == 0, f"import position {ip} is off the region grid"
    hts, color = heights_and_color(roads, b, water)
    cv2.imwrite(str(ENGINE / "heights.exr"), hts, [cv2.IMWRITE_EXR_TYPE, cv2.IMWRITE_EXR_TYPE_FLOAT])
    cv2.imwrite(str(ENGINE / "color.png"), cv2.cvtColor(color, cv2.COLOR_RGBA2BGRA))
    print(f"terrain {hts.shape[1]}x{hts.shape[0]} vertices, {hts.min():.1f}..{hts.max():.1f} m "
          f"in {time.time()-t0:.0f}s", flush=True)

    files = building_tiles(b, k)
    print(f"{len(b)} buildings -> {len(files)} glb tiles in {time.time()-t0:.0f}s", flush=True)
    nb = bridges(k)
    space_needle(k)
    water_bodies(water, levels, k)
    print(f"{nb} bridges, Space Needle, lakes in {time.time()-t0:.0f}s", flush=True)

    courses = gpd.read_file(OUT / "courses.gpkg")
    course_out = []
    for _, c in courses.head(6).iterrows():
        pts = np.asarray(c.geometry.coords)[::3]
        course_out.append({"name": c["name"], "drop_m": c.drop_m, "length_m": c.length_m,
                           "points": [[gx(x), k * z + 1.0, gz(y)] for x, y, z in pts]})

    manifest = {
        "exaggeration": k,
        "origin_utm10n": [ORIGIN_E, ORIGIN_N],
        "vertex_spacing": SPACING,
        "region_size": 1024,
        "heights": str(ENGINE / "heights.exr"),
        "color": str(ENGINE / "color.png"),
        "import_position": [gx(XMIN), 0.0, gz(YMAX)],
        "puget_sound_level": k * levels["Puget Sound (NOAA 9447130 MSL)"]["surface_m"],
        "buildings": files,
        "extras": ["res://assets/bridges.glb", "res://assets/space_needle.glb", "res://assets/lakes.glb"],
        "courses": course_out,
    }
    (ENGINE / "manifest.json").write_text(json.dumps(manifest))
    (ROOT / "game" / "manifest.json").write_text(json.dumps(manifest))
    print(f"Total runtime: {(time.time()-t0)/60:.1f} min")


if __name__ == "__main__":
    main()
