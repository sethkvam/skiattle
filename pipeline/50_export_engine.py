"""Export the true-scale master data to the Godot/Terrain3D project.

usage: 50_export_engine.py [exaggeration] [tower_scale]
       50_export_engine.py --buildings-only    the ordinary buildings' glbs alone (under a minute), at the last
                                               export's scales and with the rows its landmarks replaced

Godot frame (metres): x = east, y = up, z = south, origin at config.ORIGIN_E/N.
Terrain3D vertices sit exactly on the 2 m grid E = XMIN + 2j, N = YMAX - 2i
(pixel-is-point), so the heightmap imports at (XMIN-ORIGIN_E, 0, ORIGIN_N-YMAX),
which config places on a Terrain3D region corner.

Vertical exaggeration k applies to the ground through config.engine_y: true
scale at the waterline, k from 20 m above sea level (terrain, bridges, water
levels, tree bases). Structures stand on that ground and are stretched by
config.structure_scale: true height for low-rise, tower_scale for towers and
the Space Needle. Trees keep their true height.

Writes (data/out/engine/):  heights.exr (engine y: Terrain3D imports it at scale 1),
color.png, manifest.json; and into game/assets/: glb meshes (buildings with
facade colour and style in the vertex colours and their class and ID in the UVs
(building_id.py), bridges, piers, Space Needle,
Great Wheel, Volunteer Park water tower, the venues and statues (venues.py), the
landmark modules in LANDMARKS, lakes), and the trees (treekit.py: a conifer and a
bare deciduous mesh, per-tile instance buffers in Godot's MultiMesh layout and
trunk collision tiles, trees/*.bin).

The landmark modules replace building rows with their own models, and may clear
lidar trees (cherry trees for conifers), name the lidar trees round them deciduous where their
sources say so (the classifier's guess, where no inventory has the tree), or paint the terrain
colour (plazas);
venues.terrain_fills() levels terrain the 2021 lidar caught mid-construction,
fauntleroy.terrain_fills() lowers Colman Pool's floor and campus.terrain_fills() Drumheller
Fountain's. groom() levels the ground across
the hand-picked runs where they cross slopes (their lines from 51_runs.py's last run), and
grades the stretches they name.
"""
import json
import math
import os
import re
import sys
import time
import warnings

os.environ["OPENCV_IO_ENABLE_OPENEXR"] = "1"
os.environ.setdefault("MPLCONFIGDIR", os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".tools", "mpl"))
import cv2  # noqa: E402
import geopandas as gpd  # noqa: E402
import numpy as np  # noqa: E402
import rasterio  # noqa: E402
from scipy import ndimage  # noqa: E402
from rasterio.features import rasterize  # noqa: E402
import shapely  # noqa: E402
from shapely.geometry import MultiPolygon, Point, Polygon  # noqa: E402
from shapely.ops import unary_union  # noqa: E402

from config import (CRS, ENGINE_SPACING, ORIGIN_E, ORIGIN_N, OUT, REGION_M, ROOT, SUN_ALTITUDE_AZIMUTH_DEG,  # noqa: E402
                    WORK, XMAX, SHORE_BAND_M, PUGET_MSL, engine_y, structure_scale, structure_top,
                    XMIN, YMAX, YMIN)
from lidarkit import pier_deck  # noqa: E402
from meshkit import (arch, beam, export_glb, flat_mesh, gx, gz, join, lathe, merge, pin_import,  # noqa: E402
                     polygon_mesh, prism, wall_panel, wall_spans)
import building_id  # noqa: E402
import campus  # noqa: E402
import downtown  # noqa: E402
import fauntleroy  # noqa: E402
import fremont  # noqa: E402
import gasworks  # noqa: E402
import locks  # noqa: E402
import market  # noqa: E402
import queen_anne  # noqa: E402
import seattle_center  # noqa: E402
import ships  # noqa: E402
import spheres  # noqa: E402
import stations  # noqa: E402
import treekit  # noqa: E402
import venues  # noqa: E402
import volunteer_park  # noqa: E402
import waterfront  # noqa: E402
import west_seattle  # noqa: E402

LANDMARKS = [downtown, market, waterfront, ships, campus, seattle_center, stations, spheres, fremont, gasworks, locks,
             fauntleroy, queen_anne, volunteer_park, west_seattle]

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
CANOPY = (112, 138, 120)  # reads as forest beyond the 3D trees' draw distance
BARE = (200, 198, 194)    # snow under bare deciduous crowns, greyed by their twigs from afar
SHORE = (205, 198, 182)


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


GROOM_W = 4.0       # m either side of a run's line the ground is levelled where it slopes across it ...
GROOM_BLEND = 2.0   # ... meeting the ground again over this much more
GROOM_CROSS = 1.0   # m (true) the ground GROOM_W to one side must stand off the line for it to be levelled


def groom(hts):
    """Level the ground across the hand-picked runs (data/out/run_lines.json, written by 51_runs.py) where
    it slopes across them. A path cut across a slope is level across its width, but on the 2 m grid and
    at k-fold relief it becomes a ledge on a cliff; so wherever the ground GROOM_W to a side of a run
    stands more than GROOM_CROSS off the line's height (a 5-point running median of its true height
    along the line), and a few metres either side of that, the ground within GROOM_W of the line is set
    to the line's own height there, blending back over GROOM_BLEND. Only where the run rides the ground,
    not a deck, a roof or water, and only a band at least 2 * GROOM_BLEND long: across a shorter one the
    blends from its two ends meet and it can't hold the line's height. Then the stretches a run names as
    "grade" are set straight between their ends, over the same width. Past the end of a levelled band or
    a grade the ground meets the ground again within GROOM_BLEND along the line, so neither ends in a
    shelf nor starts with a step, and along the line the ground keeps the height it had (task F3); a
    band that starts or ends the run keeps a level pad behind its start or past its finish. Edits hts (true heights) in place; returns the number of vertices moved."""
    from scipy.spatial import cKDTree
    f = OUT / "run_lines.json"
    if not f.exists():
        return 0
    runs = json.loads(f.read_text())

    def at(e, n):
        return ndimage.map_coordinates(hts, [(YMAX - np.asarray(n)) / SPACING, (np.asarray(e) - XMIN) / SPACING],
                                       order=1, mode="nearest")

    def level(pts, zs, past=None):
        """Set the vertices within GROOM_W of the points to their heights, blending back over GROOM_BLEND.
        past(V, k): how far past the stretch's ends each vertex V stands, k its nearest point, for the blend
        to count that too."""
        tree = cKDTree(pts)
        lo, hi = pts.min(0) - GROOM_W - GROOM_BLEND, pts.max(0) + GROOM_W + GROOM_BLEND
        j0, j1 = int((lo[0] - XMIN) // SPACING), int((hi[0] - XMIN) // SPACING) + 2
        i0, i1 = int((YMAX - hi[1]) // SPACING), int((YMAX - lo[1]) // SPACING) + 2
        J, I = np.meshgrid(np.arange(j0, j1), np.arange(i0, i1))
        V = np.column_stack([XMIN + SPACING * J.ravel(), YMAX - SPACING * I.ravel()])
        dist, k = tree.query(V, distance_upper_bound=GROOM_W + GROOM_BLEND)
        near = np.isfinite(dist)
        over = dist[near] - GROOM_W if past is None else np.maximum(dist[near] - GROOM_W, past(V[near], k[near]))
        w = np.clip(over / GROOM_BLEND, 0.0, 1.0)
        ii, jj = I.ravel()[near], J.ravel()[near]
        hts[ii, jj] = zs[k[near]] + w * (hts[ii, jj] - zs[k[near]])
        return set(zip(ii.tolist(), jj.tolist()))

    pts, zs, outward, stretches = [], [], [], []
    for r in runs.values():
        P, on = np.asarray(r["en"], float), np.asarray(r["terrain"], bool)
        d = np.gradient(P, axis=0)
        d /= np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-6)
        side = np.column_stack([d[:, 1], -d[:, 0]])
        zl = at(*P.T)                                             # the line's own height
        zc = ndimage.median_filter(zl, 5, mode="nearest")         # and its running median, to judge the slope by
        cross = np.maximum(np.abs(at(*(P + GROOM_W * side).T) - zc), np.abs(at(*(P - GROOM_W * side).T) - zc))
        keep = ndimage.binary_dilation(on & (cross > GROOM_CROSS), iterations=3) & on
        bands, _ = ndimage.label(keep[:-1] & keep[1:])
        for b, in ndimage.find_objects(bands):                    # each band: the line between its kept points,
            q, z = [], []                                         # every 0.5 m, and its last kept point
            for i in range(b.start, b.stop):
                t = np.linspace(0, 1, max(int(np.hypot(*(P[i + 1] - P[i])) / 0.5), 1), endpoint=False)[:, None]
                q.append(P[i] + t * (P[i + 1] - P[i]))
                z.append(zl[i] + t[:, 0] * (zl[i + 1] - zl[i]))
            q, z = np.vstack(q + [P[b.stop]]), np.concatenate(z + [zl[b.stop:b.stop + 1]])
            if np.hypot(*np.diff(q, axis=0).T).sum() < 2 * GROOM_BLEND:
                continue    # its two ends' blends would meet across it, so it can't hold the line's height
            out = np.zeros_like(q)                                # the way out of the band at its two ends,
            if b.start > 0:                                       # but not at the run's own start or finish,
                out[0] = q[0] - q[1]                              # which keep a level pad behind or past them
            if b.stop < len(P) - 1:
                out[-1] = q[-1] - q[-2]
            out /= np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-6)
            pts.append(q)
            zs.append(z)
            outward.append(out)
        stretches += [(P[i0:i1 + 1], zl[i0], zl[i1]) for i0, i1 in r.get("grade", [])]
    if pts:   # a vertex whose nearest point ends a band stands this far past it
        pts, outward = np.vstack(pts), np.vstack(outward)
        moved = level(pts, np.concatenate(zs), lambda V, k: np.einsum("ij,ij->i", V - pts[k], outward[k]))
    else:
        moved = set()
    for Q, z0, z1 in stretches:
        L = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(Q, axis=0).T))])
        t = np.arange(0, L[-1], 0.5)
        q = np.column_stack([np.interp(t, L, Q[:, 0]), np.interp(t, L, Q[:, 1])])
        d0, d1 = q[1] - q[0], q[-1] - q[-2]
        d0, d1 = d0 / np.linalg.norm(d0), d1 / np.linalg.norm(d1)
        moved |= level(q, z0 + (z1 - z0) * t / L[-1], lambda V, k: np.maximum((q[0] - V) @ d0, (V - q[-1]) @ d1))
    return len(moved)


# ---------------------------------------------------------------- meshes -----

# Facade colour (sRGB) and style for building.gdshader (vertex alpha: 0 blank
# wall, 128 punched windows, 255 curtain wall). OSM building:colour and
# building:material win where tagged; otherwise the class picks a palette.
PALETTES = {
    "curtain": ([(84, 100, 116), (66, 78, 90), (118, 126, 134), (90, 106, 102), (58, 64, 72)], 255),
    "midrise": ([(178, 170, 156), (150, 150, 148), (142, 86, 68), (118, 94, 78), (202, 198, 188)], 128),
    "house": ([(118, 132, 146), (198, 194, 182), (112, 124, 106), (152, 130, 106), (86, 90, 96),
               (158, 74, 62), (214, 214, 210)], 128),
    "blank": ([(152, 152, 148), (124, 128, 130), (172, 162, 142)], 0),
}
HOUSES = {"house", "detached", "semidetached_house", "terrace", "bungalow", "houseboat", "cabin", "residential"}
SHEDS = {"garage", "garages", "shed", "roof", "carport", "service", "industrial", "warehouse", "boathouse", "hut",
         "greenhouse", "storage_tank", "transformer_tower", "parking", "hangar"}
MATERIAL = {"brick": ("midrise", (142, 86, 68)), "glass": ("curtain", None), "concrete": ("midrise", (176, 172, 164)),
            "wood": ("house", None), "metal": ("blank", (138, 142, 146)), "stone": ("midrise", (190, 182, 166))}
# Both are rebuilt by downtown.py; the entries stay so the palette draws of every other row keep their colours.
NAMED = {"Smith Tower": ((232, 228, 216), 128), "Columbia Center": ((48, 52, 58), 255)}


def facade(b):
    """(n, 4) uint8 facade colour + style per building row, and its class's code (building_id.CLASS_CODES)."""
    from matplotlib.colors import to_rgb
    rng = np.random.default_rng(7)
    out, codes = np.zeros((len(b), 4), np.uint8), np.zeros(len(b), np.int64)
    for i, (name, kind, h, colour, material) in enumerate(zip(b["name"], b.building, b.height, b.colour, b.material)):
        if name in NAMED:
            rgb, style = NAMED[name]
            out[i], codes[i] = (*rgb, style), building_id.CLASS_CODES["landmark"]
            continue
        cls = "curtain" if h >= 45 and kind not in HOUSES else "house" if kind in HOUSES and h < 15 else \
            "blank" if kind in SHEDS else "midrise"
        rgb = None
        if isinstance(material, str) and material in MATERIAL:
            cls, rgb = MATERIAL[material][0], MATERIAL[material][1]
        pal, style = PALETTES[cls]
        if rgb is None:
            rgb = pal[rng.integers(len(pal))]
        if isinstance(colour, str):
            try:
                rgb = tuple(int(round(255 * c)) for c in to_rgb(colour.strip().replace(" ", "")))
            except ValueError:
                pass
        out[i], codes[i] = (*rgb, style), building_id.CLASS_CODES[cls]
    return out, codes


# Open below: OSM building=roof and =carport are roofs on posts (fuel-station and market canopies,
# the Convention Center Arch over Pike Street), building=bridge a skybridge over a street. Each is a
# slab this deep (true m) under its roof, with a blank fascia and soffit, instead of a block to the
# ground that would wall off the street.
HANGING = {"roof": 1.0, "carport": 1.0, "bridge": 5.0}


PUNCHED = 128   # facade()'s alpha for a wall of punched windows
WINDOWED = (building_id.CLASS_CODES["house"], building_id.CLASS_CODES["midrise"])


# Godot's importer quantises a mesh's UVs to 16 bits when it compresses its attributes, which it does for a mesh
# without tangents: every building ID would come back changed. force_disable_compression keeps TEXCOORD_0 a float32
# (building_id.py), and test_facades.gd reads it back. ensure_tangents stays on: its tangents (4 of a vertex's 32 bytes)
# are a known cost of Godot 4.7.2, not something to turn off.
BUILDING_IMPORT = {"meshes/force_disable_compression": "true"}


def building_tiles(b, k, tower_scale, modelled):
    """modelled: rows (bool array) that venues.py rebuilds; they and the water tower are left out. Every vertex of
    a building carries its class and ID (building_id.encode); a canopy's fascia is a blank wall, so that is its class."""
    files = []
    b = b.assign(tx=np.floor((b.centroid.x - XMIN) / MESH_TILE).astype(int),
                 ty=np.floor((YMAX - b.centroid.y) / MESH_TILE).astype(int))
    b["top"] = structure_top(b.base.to_numpy(), b.uphill.to_numpy(), b.height.to_numpy(), k, tower_scale)
    fac, codes = facade(b)
    ids = building_id.building_ids(b, building_id.part_outlines())
    b = b[(b.osm_way_id != WATER_TOWER_WAY) & ~modelled]  # after facade() so other buildings' colours don't shift
    for (tx, ty), grp in b.groupby(["tx", "ty"]):
        out = {}
        for label, sel in (("tall", grp.height >= TALL), ("low", grp.height < TALL)):
            parts, uvs, spans = [], [], []
            for geom, base, top, i, kind, h in zip(grp.geometry[sel], grp.base[sel], grp.top[sel], grp.index[sel],
                                                   grp.building[sel], grp.height[sel]):
                polys = geom.geoms if isinstance(geom, MultiPolygon) else [geom]
                depth = HANGING.get(kind)
                hangs = depth is not None and h > depth + 2.0
                cls = building_id.CLASS_CODES["blank"] if hangs and kind != "bridge" else codes[i]
                wall = fac[i]
                if wall[3] == PUNCHED and cls in WINDOWED:
                    wall = (*wall[:3], building_id.punched_alpha(ids[i], cls, top))
                for p in polys:
                    uvs.append(building_id.encode(ids[i], cls))
                    if hangs:
                        blank = (*fac[i][:3], 0) if kind != "bridge" else wall
                        bottom = top - structure_scale(h, tower_scale) * depth
                        solid = prism(p, bottom, top, blank, (*SNOW, 255), floor=(*fac[i][:3], 0))
                    else:
                        solid = prism(p, engine_y(base, k) - 2.0, top, wall, (*SNOW, 255)) if p.area > 1e-9 else []
                    parts.append(join(solid))
                    spans.append(wall_spans(solid) if solid and label == "tall" else None)
            # The windows of the tall tiles, 2 % of the buildings' vertices, are laid out wall by wall (UV2).
            out[f"bldg_{label}_{tx}_{ty}-col"] = merge(parts, uvs, spans if label == "tall" else None)
        for label in ("tall", "low"):
            f = ASSETS / "buildings" / f"{label}_{tx}_{ty}.glb"
            if export_glb({kk: v for kk, v in out.items() if f"_{label}_" in kk}, f):
                pin_import(f, BUILDING_IMPORT)
                files.append({"path": f"res://assets/buildings/{f.name}", "kind": label})
    return files


def deck_profile(zs, zg, win=15, tol=2.0):
    """Smooth deck height from surface samples every 2 m along a bridge centreline.

    Samples further than tol from the running median (30 m) are lamps, trusses,
    trucks or the water seen through a gap; they and lidar gaps are bridged by
    linear interpolation along the deck instead of falling to the ground."""
    n = len(zs)
    pad = np.pad(zs, win // 2, mode="edge")
    with warnings.catch_warnings():
        warnings.simplefilter("ignore", RuntimeWarning)  # all-NaN windows over lidar gaps
        med = np.array([np.nanmedian(pad[i:i + win]) for i in range(n)])
    good = np.isfinite(zs) & (np.abs(zs - med) <= tol)
    if good.sum() < 2:
        return zg.copy()
    i = np.arange(n)
    z = np.interp(i, i[good], zs[good])
    k = np.ones(5) / 5
    return np.convolve(np.pad(z, 2, mode="edge"), k, mode="valid")


FOOTWAYS = {"footway", "pedestrian", "steps", "path", "cycleway", "corridor"}
STACK_CLEAR = 6.5   # m from a stacked deck's top to the one above: 4.9 m (16 ft) headroom + the upper deck's depth
STACK_GRADE = 0.10  # steepest ramp a hidden deck takes to get under the deck above
HIGH_DECK = 6.0     # m over the ground: lidar "trees" on such a deck are the deck
END_LAND = 1.5      # m (true) a deck end may stand over the ground and still be landing on it
END_RAMP = 15.0     # m over which a deck end is eased onto the ground or the deck it meets
JOIN_MAX = 3.0      # m (engine) two deck ends 2 m apart may differ and still be one joint


def layer(other):
    """OSM layer of a bridge way (bridges default to 1)."""
    try:
        return float(tag(other, "layer") or 1)
    except ValueError:
        return 1.0


def land_ends(lines, eng, k):
    """Ease bridge deck ends onto what they meet, in place on eng {i: engine deck heights}.

    A deck's profile is smoothed over 30 m, so at an abutment it can stand a few tenths of a metre off
    the ground, and two ways of one bridge can end at different heights. The exaggeration triples
    those steps past what a skier rides up (0.5 m). Ends of different ways within 2 m of each other
    and less than JOIN_MAX apart in height meet at their mean; an end alone, less than END_LAND
    over the ground, is set so the deck's top (0.3 m over its line) is flush with the engine ground.
    Each change is eased in over END_RAMP (half the deck, if shorter)."""
    from scipy.spatial import cKDTree
    keys = list(lines)
    P = np.array([lines[i][0][e] for i in keys for e in (0, -1)])
    Y = np.array([eng[i][e] for i in keys for e in (0, -1)])
    owner = np.repeat(keys, 2)
    parent = list(range(len(P)))

    def root(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    for a, b in cKDTree(P).query_pairs(2.0):
        if owner[a] != owner[b] and abs(Y[a] - Y[b]) < JOIN_MAX:
            parent[root(a)] = root(b)
    groups = {}
    for a in range(len(P)):
        groups.setdefault(root(a), []).append(a)
    target = np.full(len(P), np.nan)
    for members in groups.values():
        if len(members) > 1:
            target[members] = Y[members].mean()
        else:
            a = members[0]
            i, e = owner[a], (0 if a % 2 == 0 else -1)
            zg, deck = lines[i][1][e], lines[i][2][e]
            if deck - zg < END_LAND:
                target[a] = engine_y(zg, k) - 0.3
    for j, i in enumerate(keys):
        xy, yd = lines[i][0], eng[i]
        s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(xy, axis=0).T))])
        ramp = max(min(END_RAMP, s[-1] / 2), 1e-6)
        for a, w in ((2 * j, np.clip(1 - s / ramp, 0, 1)), (2 * j + 1, np.clip(1 - (s[-1] - s) / ramp, 0, 1))):
            if np.isfinite(target[a]):
                yd += (target[a] - Y[a]) * w


def bridges(k, pier_decks=(), skip=None):
    """Bridge decks along OSM bridge lines at their lidar height.

    Road bridges sit at engine_y(deck), so each meets the engine ground at its
    abutments, and land_ends makes the meeting flush. Footbridges mostly hang
    between buildings (skybridges, the walkways to the ferry slips): an end
    standing more than 2 m above the ground under it keeps its true clearance
    there, as the buildings it meets do, and the deck blends between its two ends. The ground on a pier is its deck (pier_decks:
    [(polygon, true deck m)]), over open water the Sound. Lines whose midpoint is
    in `skip` (structures a landmark model rebuilds) are left out.

    Stacked decks: where a deck runs under one with a higher OSM layer (I-5's
    express lanes, the Ship Canal Bridge's lower deck) the lidar sees the upper
    deck, so those samples are bridged from the deck's own open stretches. A deck
    hidden end to end runs straight between the decks it joins at each end (the
    ground where it joins none), at least STACK_CLEAR under the deck above it, with
    ramps of at most STACK_GRADE (its ends may then sit under the decks they join).
    Returns (bridges, decks hidden end to end, footprint of the decks HIGH_DECK over the ground:
    the lidar trees there are the deck)."""
    g = gpd.read_file(WORK / "osm.gpkg", layer="lines", columns=["highway", "name", "other_tags"],
                      where="highway IS NOT NULL AND other_tags LIKE '%\"bridge\"=>\"yes\"%'").to_crs(CRS)
    g = g[g.length > 20]
    if skip is not None and not skip.is_empty:
        g = g[~shapely.contains(skip, g.geometry.interpolate(0.5, normalized=True))]
    g = g.reset_index(drop=True)
    lay = np.array([layer(o) for o in g.other_tags])
    foot = [line.buffer(ROAD_WIDTH.get(hw, 6) / 2, cap_style="flat") for line, hw in zip(g.geometry, g.highway)]
    tree = shapely.STRtree(foot)
    msl = levels_msl()
    lines, hidden, covers = {}, [], {}
    with rasterio.open(OUT / "dsm_1m.tif") as dsm, rasterio.open(OUT / "dem_1m.tif") as dem:
        for i, line in enumerate(g.geometry):
            n = max(int(line.length / 2), 2)
            xy = np.array([line.interpolate(t, normalized=True).coords[0][:2] for t in np.linspace(0, 1, n)])
            zs = np.array([v[0] for v in dsm.sample(xy)], float)
            zg = np.array([v[0] for v in dem.sample(xy)], float)
            zs[zs == NODATA] = np.nan
            pts = shapely.points(xy)
            covers[i] = []
            for j in tree.query(line):
                if lay[j] > lay[i]:
                    under = shapely.contains(foot[j], pts)
                    zs[under] = np.nan
                    if under.any():
                        covers[i].append((j, under))
            lines[i] = [xy, zg, None]
            if np.isfinite(zs).sum() >= 2:
                lines[i][2] = np.maximum(deck_profile(zs, zg), zg)
            else:
                hidden.append(i)
    n_hidden = len(hidden)
    for rnd in range(3):                                 # hidden decks take the decks they join, in chains
        ends = [(xy[e], deck[e]) for xy, _, deck in lines.values() if deck is not None for e in (0, -1)]
        E, Z = np.array([p for p, _ in ends]), np.array([z for _, z in ends])
        for i in list(hidden):
            xy, zg, _ = lines[i]
            got = []
            for e in (0, -1):
                dist = np.hypot(*(E - xy[e]).T)
                got.append(float(Z[dist.argmin()]) if dist.min() < 2.0 else None)
            if got == [None, None] and rnd < 2:        # wait for a neighbour to be resolved first
                continue
            z0, z1 = (z if z is not None else float(zg[e]) for z, e in zip(got, (0, -1)))
            deck = np.linspace(z0, z1, len(xy))
            for j, under in covers[i]:                   # headroom under the deck above
                if lines[j][2] is not None:
                    up = lines[j][2][np.argmin(np.hypot(*(lines[j][0][None] - xy[under][:, None]).transpose(2, 0, 1)), axis=1)]
                    deck[under] = np.minimum(deck[under], up - STACK_CLEAR)
            s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(xy, axis=0).T))])
            deck = (deck[None, :] + STACK_GRADE * np.abs(s[:, None] - s[None, :])).min(1)   # ramps of at most 10 %
            lines[i][2] = np.maximum(deck, zg)
            hidden.remove(i)
    parts, high, eng = [], [], {}
    for i, hw in enumerate(g.highway):
        xy, zg, deck = lines[i]
        if (deck - zg).max() > HIGH_DECK:
            high.append(foot[i])
        n = len(xy)
        yd = engine_y(deck, k)
        if hw in FOOTWAYS:
            lift = []                       # how far E(deck) overshoots the true clearance at each end
            for e in (0, -1):
                end = Point(xy[e])
                under = next((dz for poly, dz in pier_decks if poly.contains(end)), max(float(zg[e]), msl))
                lift.append(engine_y(deck[e], k) - engine_y(under, k) - (deck[e] - under)
                            if deck[e] - under > 2.0 else 0.0)
            t = np.linspace(0, 1, n)
            yd = yd - (lift[0] * (1 - t) + lift[1] * t)
        eng[i] = yd
    land_ends(lines, eng, k)
    for i, hw in enumerate(g.highway):
        xy, yd = lines[i][0], eng[i]
        n = len(xy)
        w = ROAD_WIDTH.get(hw, 6) / 2
        d = np.gradient(xy, axis=0)
        d /= np.linalg.norm(d, axis=1, keepdims=True) + 1e-9
        nrm = np.column_stack([-d[:, 1], d[:, 0]])
        L, R = xy + nrm * w, xy - nrm * w
        top, bot = yd + 0.3, yd - 1.2
        V = np.vstack([np.column_stack([gx(side[:, 0]), yy, gz(side[:, 1])])
                       for side, yy in ((L, top), (R, top), (L, bot), (R, bot))])
        f = []
        for s in range(n - 1):
            a, b_, c, d_ = s, n + s, 2 * n + s, 3 * n + s
            f += [[a, b_, b_ + 1], [a, b_ + 1, a + 1],          # deck top
                  [c, c + 1, d_ + 1], [c, d_ + 1, d_],          # underside
                  [a, a + 1, c + 1], [a, c + 1, c],             # left edge
                  [b_, d_, d_ + 1], [b_, d_ + 1, b_ + 1]]       # right edge
        parts.append((V, np.array(f), np.tile((176, 182, 192), (len(V), 1))))
    export_glb({"bridges-col": merge(parts)}, ASSETS / "bridges.glb")
    return len(g), n_hidden, unary_union(high)


def piers(k, buildings, drop=()):
    """Pier decks (OSM man_made=pier polygons). The lidar classes decks as
    non-ground, so the terrain under them is the seabed; each deck becomes a slab
    at lidarkit.pier_deck (the median lidar surface on it, buildings masked out),
    reaching down below the water, at engine_y(deck). A landmark module that models a pier itself names
    its OSM way in `drop`. Returns ({name: engine y}, [(polygon, true deck)])."""
    g = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["name", "man_made", "osm_way_id"],
                      where="man_made = 'pier'").to_crs(CRS)
    g = g[(g.area > 50) & ~g.osm_way_id.isin(list(drop))]
    msl = levels_msl()
    parts, decks, polys_ = [], {}, []
    for name, poly in zip(g["name"], g.geometry):
        deck = pier_deck(poly, buildings)
        if deck is None:
            continue
        polys_.append((poly, deck))
        for p in (poly.geoms if isinstance(poly, MultiPolygon) else [poly]):
            parts.append(polygon_mesh(p, engine_y(msl, k) - 1.0, engine_y(deck, k), (150, 140, 126, 0), (*SNOW, 255)))
        if isinstance(name, str):
            decks[name] = round(engine_y(deck, k), 3)
    export_glb({"piers-col": merge(parts)}, ASSETS / "piers.glb")
    return decks, polys_


def levels_msl():
    return json.loads((OUT / "water_levels.json").read_text())["Puget Sound (NOAA 9447130 MSL)"]["surface_m"]


def space_needle(k, tower_scale):
    """The Needle's glb: the shell, with the observation deck's band and the elevators' shafts cut for its inside
    (secret_needle.py, task E5)."""
    import secret_needle
    mesh = secret_needle.cut_shell(space_needle_mesh(k, tower_scale), space_needle_rows(k, tower_scale))
    export_glb({"space_needle-col": mesh}, ASSETS / "space_needle.glb")


def space_needle_rows(k, tower_scale=1.0):
    """The Needle's shape from its lidar fit (45_space_needle.py), as space_needle_mesh() builds it: the axis, the
    ground, the stretch, the core's and the waist's radii, the top house's underside, the rows of (Godot y, radius) the
    top house and spire are lathed from, its apex, and the legs' radii (env, at heights zs). secret_needle.py reads the
    same, so the inside it builds keeps within the shell."""
    prof = json.loads((OUT / "space_needle_profile.json").read_text())
    ground, top = prof["ground_m"], prof["top_m"]
    s = float(structure_scale(float(top - ground), tower_scale))
    zr = np.array(prof["profile"])
    # Below ~28 m the 32 m search radius catches trees and the pavilion: use the
    # leg spread instead.
    low = zr[:, 0] < ground + 28
    zr[low, 1] = np.minimum(zr[low, 1], 13.0)
    waist = float(zr[(zr[:, 0] > ground + 60) & (zr[:, 0] < ground + 150), 1].min())
    house = float(zr[(zr[:, 0] > ground + 120) & (zr[:, 1] > 1.6 * waist), 0].min() - 1.0)  # top-house underside
    core = 0.6 * waist
    y0 = float(engine_y(ground, k))

    def y(z):
        return y0 + s * (z - ground)  # stretched structure above the engine ground

    zs = np.arange(ground - 1.0, house + 0.1, 4.0)
    return {"axis_en": (prof["axis_e"], prof["axis_n"]), "ground_m": ground, "top_m": top, "s": s, "ground_y": y0,
            "core": core, "waist": waist, "house_y": y(house), "base_y": y(ground - 1.0),
            "rows": [(y(z), float(r)) for z, r in [(house, core)] + [(z, r) for z, r in zr if house <= z < top]],
            "apex_y": y(top), "leg_bearings_deg": prof["leg_bearings_deg"],
            "legs": [(y(z), float(r)) for z, r in zip(zs, np.maximum(np.interp(zs, zr[:, 0], zr[:, 1]) - 1.2, core + 1.0))]}


def space_needle_mesh(k, tower_scale=1.0):
    """Space Needle from its lidar fit (45_space_needle.py). The top house and spire
    are a lathe of the measured envelope. Below it the tower is open: three leg
    pairs on the fitted bearings follow the envelope down to the ground, around an
    elevator core of 60 % of the waist radius (an estimate; the lidar cannot
    separate core and legs at the waist)."""
    nd = space_needle_rows(k, tower_scale)
    ax_e, ax_n = nd["axis_en"]
    core = nd["core"]
    white = (232, 234, 236, 255)
    parts = []
    V, F = lathe(ax_e, ax_n, nd["rows"], apex=nd["apex_y"])
    parts.append((V, F, np.tile(white, (len(V), 1))))
    V, F = lathe(ax_e, ax_n, [(nd["base_y"], core), (nd["house_y"], core)])
    parts.append((V, F, np.tile(white, (len(V), 1))))
    legs = np.array(nd["legs"])
    for bearing in nd["leg_bearings_deg"]:
        b = math.radians(bearing)
        rr = legs[:, 1]
        pts = np.column_stack([gx(ax_e + rr * math.sin(b)), legs[:, 0], gz(ax_n + rr * math.cos(b))])
        for p0, p1 in zip(pts[:-1], pts[1:]):
            V, F = beam(p0, p1, 2.2)
            parts.append((V, F, np.tile(white, (len(V), 1))))
    return merge(parts)


# Volunteer Park Water Tower (1906), measured from its own returns in the King County
# 2021 point cloud; heights in metres above the terrace at its foot.
WATER_TOWER_WAY = "40790430"
WATER_TOWER_R = 10.3                      # wall radius (side hits; the OSM footprint gives 10.16)
WATER_TOWER_BANDS = (7.3, 13.3, 18.8)     # tops of the three 16-inch granite bands (ledge returns)
WATER_TOWER_EAVE, WATER_TOWER_EAVE_R = 22.9, 10.95
WATER_TOWER_APEX, WATER_TOWER_TOP = 27.2, 28.4   # conical roof; ball finial


def water_tower(k, tower_scale, b):
    """The Volunteer Park Water Tower in place of its extruded footprint, which the
    facade shader dressed as an office block. Lidar gives the drum, bands, eave and
    roof (constants above); photographs give the rest: dark clinker brick, 14 barred
    arched windows round the observation deck with one over each door, a light
    cornice, a stair window over each door, and pedimented granite doorways at the
    two OSM entrances."""
    row = b[b.osm_way_id == WATER_TOWER_WAY].iloc[0]
    c = np.array([row.geometry.centroid.x, row.geometry.centroid.y])
    ground = float(row.uphill)
    s = structure_scale(WATER_TOWER_TOP, tower_scale)

    def y(h):
        return engine_y(ground, k) + s * np.asarray(h, float)

    pts = gpd.read_file(WORK / "osm.gpkg", layer="points", columns=["other_tags"],
                        bbox=(c[0] - 15, c[1] - 15, c[0] + 15, c[1] + 15)).to_crs(CRS)
    pts = pts[pts.other_tags.fillna("").str.contains('"entrance"') & (pts.distance(row.geometry.centroid) < 12)]
    doors = sorted(float(np.degrees(np.arctan2(p.x - c[0], p.y - c[1])) % 360) for p in pts.geometry)
    assert len(doors) == 2, f"expected the north and south entrances in OSM, found {doors}"
    south = min(doors, key=lambda d: abs(d - 180.0))

    brick, granite, stone = (98, 66, 60), (196, 192, 182), (218, 214, 204)
    dark, door_rgb, metal = (26, 28, 32), (70, 62, 56), (70, 74, 78)
    R, band = WATER_TOWER_R, 0.41
    prof = [(-2.0, R, brick)]                 # (height, radius, colour of the section above)
    for top in WATER_TOWER_BANDS:
        prof += [(top - band, R, granite), (top - band, R + 0.06, granite), (top, R + 0.06, granite), (top, R, brick)]
    eave, er = WATER_TOWER_EAVE, WATER_TOWER_EAVE_R
    prof += [(22.2, R, stone), (22.2, 10.55, stone), (22.5, 10.55, stone), (22.5, 10.8, stone),
             (eave, 10.8, stone), (eave, er, stone), (eave + 0.15, er, SNOW)]
    parts = []
    for (h0, r0, rgb), (h1, r1, _) in zip(prof[:-1], prof[1:]):   # one lathe per section: sharp edges
        V, F = lathe(*c, [(y(h0), r0), (y(h1), r1)], seg=64)
        parts.append((V, F, np.tile(rgb, (len(V), 1))))
    V, F = lathe(*c, [(y(eave + 0.15), er)], apex=y(WATER_TOWER_APEX), seg=64)
    parts.append((V, F, np.tile(SNOW, (len(V), 1))))
    ball = WATER_TOWER_TOP - 0.3
    rows = [(WATER_TOWER_APEX - 0.2, 0.12), (ball - 0.25, 0.12)] + \
        [(ball - 0.3 * math.cos(a), 0.3 * math.sin(a)) for a in np.linspace(0.6, math.pi - 0.3, 6)]
    V, F = lathe(*c, [(y(h), r) for h, r in rows], apex=y(WATER_TOWER_TOP), seg=12)
    parts.append((V, F, np.tile(metal, (len(V), 1))))

    for i in range(14):                       # observation deck, one window centred over the south door
        parts.append(wall_panel(c, south + i * 360 / 14, R + 0.04, arch(1.5, 19.1, 21.5), y, dark))
    for d in doors:
        parts.append(wall_panel(c, d, R + 0.04, arch(0.7, 15.4, 16.9), y, dark))
        parts.append(wall_panel(c, d, R + 0.25, [(-1.5, 0), (1.5, 0), (1.5, 3.6), (0, 4.4), (-1.5, 3.6)], y, granite))
        parts.append(wall_panel(c, d, R + 0.27, [(-0.85, 0), (0.85, 0), (0.85, 2.8), (-0.85, 2.8)], y, door_rgb))
    export_glb({"water_tower-col": merge(parts)}, ASSETS / "water_tower.glb")
    return {"center_e": round(float(c[0]), 2), "center_n": round(float(c[1]), 2), "ground_m": round(ground, 2),
            "top_m": round(ground + WATER_TOWER_TOP, 2), "door_bearings_deg": [round(d, 1) for d in doors]}


def great_wheel(k):
    """The Seattle Great Wheel on Pier 57, fitted to its own lidar returns (OSM has
    only a point). DSM cells above WHEEL_Z m NAVD88 within 45 m of the point give
    the wheel plane (principal axis), centre, radius and top; the pier deck is the
    median surface below 10 m. Built at true size on the engine deck."""
    WHEEL_Z = 25.0
    pt = gpd.read_file(WORK / "osm.gpkg", layer="points", columns=["name"],
                       where="name = 'Seattle Great Wheel'").to_crs(CRS).geometry.iloc[0]
    with rasterio.open(OUT / "dsm_1m.tif") as dsm:
        win = rasterio.windows.from_bounds(pt.x - 45, pt.y - 45, pt.x + 45, pt.y + 45, dsm.transform)
        z = dsm.read(1, window=win)
        tr = dsm.window_transform(win)
    r, c = np.nonzero(z > WHEEL_Z)
    P = np.column_stack(rasterio.transform.xy(tr, r, c))
    ctr = P.mean(0)
    u = np.linalg.eigh(np.cov((P - ctr).T))[1][:, 1]
    proj = (P - ctr) @ u
    radius = float(proj.max() - proj.min()) / 2
    ctr = ctr + u * (proj.max() + proj.min()) / 2
    top, deck = float(z.max()), float(np.median(z[(z > 0) & (z < 10)]))
    w_ = np.array([-u[1], u[0]])
    hub = np.array([gx(ctr[0]), engine_y(deck, k) + (top - deck - radius), gz(ctr[1])])
    U = np.array([u[0], 0, -u[1]])           # in-plane horizontal (Godot: z = -north)
    Wn = np.array([w_[0], 0, -w_[1]])        # wheel axis
    Y = np.array([0, 1.0, 0])
    parts = []
    white, cabin = (238, 240, 242, 255), (214, 222, 230, 255)
    seg = 42
    ang = np.linspace(0, 2 * math.pi, seg, endpoint=False)
    for side in (-1.6, 1.6):
        rim = [hub + Wn * side + radius * (math.cos(a) * U + math.sin(a) * Y) for a in ang]
        for i in range(seg):
            v, f = beam(rim[i], rim[(i + 1) % seg], 0.9)
            parts.append((v, f, np.tile(white, (len(v), 1))))
            if i % 2 == 0:
                v, f = beam(hub + Wn * side, rim[i], 0.35)
                parts.append((v, f, np.tile(white, (len(v), 1))))
    for a in ang:                             # gondolas hang just inside the rim
        p = hub + (radius - 1.6) * (math.cos(a) * U + math.sin(a) * Y) - Y * 1.3
        v, f = beam(p - Wn * 1.2, p + Wn * 1.2, 2.4)
        parts.append((v, f, np.tile(cabin, (len(v), 1))))
    v, f = beam(hub - Wn * 2.5, hub + Wn * 2.5, 3.0)
    parts.append((v, f, np.tile(white, (len(v), 1))))
    foot = hub.copy()
    foot[1] = engine_y(deck, k)
    for su in (-1, 1):                        # A-frame legs on both sides of the wheel
        for sw in (-1, 1):
            v, f = beam(hub + Wn * 2.2 * sw, foot + U * 14 * su + Wn * 7 * sw, 1.4)
            parts.append((v, f, np.tile(white, (len(v), 1))))
    export_glb({"great_wheel-col": merge(parts)}, ASSETS / "great_wheel.glb")
    return {"center_e": round(float(ctr[0]), 2), "center_n": round(float(ctr[1]), 2),
            "radius_m": round(radius, 1), "top_m": round(top, 1), "deck_m": round(deck, 1),
            "plane_bearing_deg": round(float(np.degrees(np.arctan2(u[0], u[1]))) % 180, 1)}


def vertex_mask(geoms, shape):
    """Terrain vertices (2 m grid, pixel-is-point) inside any of `geoms`."""
    tr = rasterio.transform.from_origin(XMIN - SPACING / 2, YMAX + SPACING / 2, SPACING, SPACING)
    geoms = [g for g in geoms if not g.is_empty]
    if not geoms:
        return np.zeros(shape, bool)
    return rasterize(((g, 1) for g in geoms), out_shape=shape, transform=tr, dtype="uint8") > 0


def engine_ground(hts):
    """Godot y of the terrain at (e, n), bilinear between the engine heightmap's vertices like Terrain3D."""
    def ground_y(e, n):
        j = (np.atleast_1d(np.asarray(e, float)) - XMIN) / SPACING
        i = (YMAX - np.atleast_1d(np.asarray(n, float))) / SPACING
        i0 = np.clip(np.floor(i).astype(int), 0, hts.shape[0] - 2)
        j0 = np.clip(np.floor(j).astype(int), 0, hts.shape[1] - 2)
        fi, fj = i - i0, j - j0
        a, b_ = hts[i0, j0], hts[i0, j0 + 1]
        c, d = hts[i0 + 1, j0], hts[i0 + 1, j0 + 1]
        return (a * (1 - fj) + b_ * fj) * (1 - fi) + (c * (1 - fj) + d * fj) * fi
    return ground_y


def landmarks(b, k, tower_scale, taken):
    """Every module in LANDMARKS -> (rows they rebuild, {model: info}, glb paths). A row claimed by
    two models (or by a venue: `taken`) is a bug in one of them."""
    drop = np.zeros(len(b), bool)
    info, paths = {}, []
    for mod in LANDMARKS:
        t0 = time.time()
        d, inf, pth = mod.build(b, k, tower_scale)
        d = np.asarray(d, bool)
        clash = d & (drop | taken)
        assert not clash.any(), f"{mod.__name__} rebuilds rows already claimed: {b.osm_way_id[clash].tolist()}"
        assert not set(inf) & set(info), f"{mod.__name__}: duplicate model names {set(inf) & set(info)}"
        drop |= d
        info.update(inf)
        paths += pth
        print(f"  {mod.__name__}: {len(inf)} models, {int(d.sum())} building rows, {time.time() - t0:.0f}s", flush=True)
    cleared = [Polygon(r) for m in info.values() for r in m.get("tree_drop", [])]
    leafless = [Polygon(r) for m in info.values() for r in m.get("tree_deciduous", [])]
    paint = [(rgb, [Polygon(r) for r in rings]) for m in info.values() for rgb, rings in m.get("ground_paint", [])]
    return drop, info, paths, cleared, leafless, paint


def water_bodies(water, levels, k):
    """Lakes above the Locks and Green Lake at their engine level. Where two OSM water polygons overlap
    (Salmon Bay and the Ship Canal over the lock chambers) the first keeps the overlap, so no two
    surfaces share a plane."""
    meshes, taken = {}, Polygon()
    for name, info in levels.items():
        if name.startswith("Puget") or info.get("tidal"):
            continue
        poly = water[water.name == name].union_all().difference(taken)
        taken = taken.union(poly)
        parts = [flat_mesh(p.simplify(1.0), engine_y(info["surface_m"], k) + 0.05, (71, 97, 112))
                 for p in (poly.geoms if hasattr(poly, "geoms") else [poly])
                 if isinstance(p, Polygon) and p.area > 2000]
        meshes[re.sub(r"\W+", "_", name)] = merge(parts)
    export_glb(meshes, ASSETS / "lakes.glb")


# ---------------------------------------------------------------- main -------

def buildings_only():
    """Write the ordinary buildings' glbs again and nothing else: the manifest names the same files, at the scales and
    without the rows its export left out."""
    t0 = time.time()
    m = json.loads((ROOT / "game" / "manifest.json").read_text())
    b = gpd.read_file(OUT / "buildings.gpkg")
    left_out = np.zeros(len(b), bool)
    left_out[m["replaced_building_rows"]] = True
    files = building_tiles(b, m["exaggeration"], m["tower_scale"], left_out)
    assert files == m["buildings"], "the manifest lists other building tiles: this data needs the whole export (make city FROM=50)"
    print(f"{len(b)} buildings -> {len(files)} glb tiles in {time.time()-t0:.0f}s; now make import city-scene")


def main():
    if sys.argv[1:] == ["--buildings-only"]:
        return buildings_only()
    k = float(sys.argv[1]) if len(sys.argv) > 1 else 1.0
    tower_scale = float(sys.argv[2]) if len(sys.argv) > 2 else 2.0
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
    bare = treekit.crown_mask("deciduous", hts.shape) & ~treekit.crown_mask("conifer", hts.shape)
    color[bare & np.all(color[..., :3] == CANOPY, axis=-1)] = (*BARE, 255)
    fills = venues.terrain_fills() + fauntleroy.terrain_fills() + campus.terrain_fills(k)
    for poly, z in fills:
        hts[vertex_mask([poly], hts.shape)] = z
    groomed = groom(hts)
    print(f"terrain {hts.shape[1]}x{hts.shape[0]} vertices, {hts.min():.1f}..{hts.max():.1f} m, "
          f"{len(fills)} fill(s), {groomed} vertices levelled across runs in {time.time()-t0:.0f}s", flush=True)

    eng = engine_y(hts, k).astype(np.float32)   # what Terrain3D shows
    modelled, venue_info, venue_files = venues.build(b, k, tower_scale, engine_ground(eng))
    print(f"4 venues ({int(modelled.sum())} building rows replaced), {len(venue_info['statues'])} statues "
          f"in {time.time()-t0:.0f}s", flush=True)
    rebuilt, landmark_info, landmark_files, cleared, leafless, paint = landmarks(b, k, tower_scale, modelled)
    for rgb, rings in paint:
        color[vertex_mask(rings, hts.shape)] = (*rgb, 255)
    print(f"{len(landmark_info)} landmarks ({int(rebuilt.sum())} building rows replaced) in {time.time()-t0:.0f}s",
          flush=True)
    cv2.imwrite(str(ENGINE / "heights.exr"), eng, [cv2.IMWRITE_EXR_TYPE, cv2.IMWRITE_EXR_TYPE_FLOAT])
    cv2.imwrite(str(ENGINE / "color.png"), cv2.cvtColor(color, cv2.COLOR_RGBA2BGRA))
    files = building_tiles(b, k, tower_scale, modelled | rebuilt)
    print(f"{len(b)} buildings -> {len(files)} glb tiles in {time.time()-t0:.0f}s", flush=True)
    decks, pier_decks = piers(k, b, {w for m in landmark_info.values() for w in m.get("pier_drop", [])})
    skip = unary_union(list(b.geometry[rebuilt]) + [Polygon(r) for m in landmark_info.values()
                                                     for r in m.get("bridge_drop", [])])
    nb, nb_hidden, high_decks = bridges(k, pier_decks, skip)
    space_needle(k, tower_scale)
    wheel = great_wheel(k)
    tower = water_tower(k, tower_scale, b)
    water_bodies(water, levels, k)
    tree_info = treekit.build(k, unary_union(cleared + [high_decks]), engine_ground(eng),
                              deciduous=unary_union(leafless))
    print(f"{nb} bridges ({nb_hidden} under other decks end to end), Space Needle, lakes, {tree_info['count']} trees "
          f"in {time.time()-t0:.0f}s", flush=True)

    manifest = {
        "exaggeration": k,
        "height_mapping": {"function": "config.engine_y", "msl_m": PUGET_MSL, "shore_band_m": SHORE_BAND_M},
        "tower_scale": tower_scale,
        "sun_altitude_azimuth_deg": SUN_ALTITUDE_AZIMUTH_DEG,
        "building_shader": True,
        "origin_utm10n": [ORIGIN_E, ORIGIN_N],
        "vertex_spacing": SPACING,
        "region_size": 1024,
        "heights": str(ENGINE / "heights.exr"),
        "color": str(ENGINE / "color.png"),
        "import_position": [gx(XMIN), 0.0, gz(YMAX)],
        "aoi_godot": [gx(XMIN), gz(YMAX), gx(XMAX), gz(YMIN)],
        "puget_sound_level": engine_y(levels["Puget Sound (NOAA 9447130 MSL)"]["surface_m"], k),
        "buildings": files,
        "extras": ["res://assets/bridges.glb", "res://assets/piers.glb", "res://assets/space_needle.glb",
                   "res://assets/great_wheel.glb", "res://assets/water_tower.glb"] + venue_files + landmark_files
        + ["res://assets/lakes.glb"] + (["res://assets/backdrop.glb"] if (ASSETS / "backdrop.glb").exists() else []),
        "skim_water": ["res://assets/lakes.glb"] + [m["water_glb"] for m in landmark_info.values() if "water_glb" in m],
        "trees": tree_info,
        "great_wheel": wheel,
        "water_tower": tower,
        "venues": venue_info,
        "landmarks": landmark_info,
        "replaced_building_rows": np.nonzero(modelled | rebuilt | (b.osm_way_id == WATER_TOWER_WAY).to_numpy())[0].tolist(),
        "terrain_fills": [{"ring": [[round(x, 2), round(y_, 2)] for x, y_ in q.exterior.coords], "z_m": round(z, 2)}
                          for poly, z in fills for q in getattr(poly, "geoms", [poly])],
        "pier_decks_y": decks,
        "courses": [],  # 51_runs.py, next, lays the fall lines (40_courses.py's traces) and the hand-picked runs
    }
    (ENGINE / "manifest.json").write_text(json.dumps(manifest))
    (ROOT / "game" / "manifest.json").write_text(json.dumps(manifest))
    print(f"Total runtime: {(time.time()-t0)/60:.1f} min")


if __name__ == "__main__":
    main()
