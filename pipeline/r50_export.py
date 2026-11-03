"""Export each ski area to the Godot project -> game/resorts/<key>/, and the buses -> game/resorts/buses.json.

usage: r50_export.py [baker|stevens|crystal ...]

Godot frame as Seattle's (x = east, y = up, z = south) from the resort's own origin (resorts.Resort),
at true scale: Terrain3D imports heights.exr at scale 1 and the ground is the true NAVD88 height.

Writes into data/resorts/<key>/out/ (outside the Godot project, as Seattle's engine/ images):
  heights.exr, color.png   the terrain on the 2 m vertex grid (resortkit.Grid) and its colour:
                           snow; groomed snow on the runs; forest where the canopy is over 3 m;
                           rock where the true slope is over ROCK_DEG; plowed road on OSM roads
and into game/resorts/<key>/ (all generated, ignored by git):
  lifts.glb                each chairlift and the gondola: a tower at each OSM pylon (else evenly;
                           resortkit.lift_lines), its head TOWER_H over the snow, the haul rope either
                           side, and at each end a terminal housing overhead on two posts; towers and
                           terminals collide (node names "-col"), ropes don't; where resort_spec.json's
                           lifts have a "chairs" table, chairs hang on the rope at the spacing it gives
                           (no collision, like the ropes)
  lodges.glb               OSM buildings as blocks with snow roofs (height: the first returns over the
                           footprint where there are any, else 9 m for a lodge over 500 m2, else 5 m);
                           building=roof and carport are slabs on posts, open underneath. The lodges
                           in resort_spec.json's lodge_models are modelled from their lidar instead
                           (r48_lodges.py): the roof's facets over eaves, walls up to the roof, and,
                           from the resort's photos, materials and windows ("lodge_details", no collision)
  tree.glb, trees/*.bin    the trees (r30_trees.py) as Seattle's: per 1024 m tile instance buffers and
                           trunk colliders (treekit's formats); trees on a run's line are left out
  manifest.json            what build_resort_scene.gd needs: terrain, assets, the runs as courses, the
                           bus stop and where the bus arrives
The buses (resort_spec.json "bus") go to game/resorts/buses.json with each Seattle stop's position in
Seattle's Godot frame, from its OSM building.
"""
import json
import math
import os
import sys
import time
import urllib.parse
import urllib.request

os.environ["OPENCV_IO_ENABLE_OPENEXR"] = "1"
import cv2  # noqa: E402
import geopandas as gpd  # noqa: E402
import numpy as np  # noqa: E402
import shapely  # noqa: E402
from rasterio.features import rasterize  # noqa: E402
from rasterio.transform import from_origin  # noqa: E402
from scipy import ndimage  # noqa: E402
from scipy.spatial import cKDTree  # noqa: E402

from config import ORIGIN_E, ORIGIN_N, ROOT, SUN_ALTITUDE_AZIMUTH_DEG  # noqa: E402
from meshkit import export_glb, merge, oriented, prism  # noqa: E402
from resortkit import Grid, lift_lines  # noqa: E402
from resorts import GAME_RESORTS, REGION_M, SPACING, Resort, keys  # noqa: E402
import boughs  # noqa: E402
import treekit  # noqa: E402

SPEC = json.loads((ROOT / "pipeline" / "resort_spec.json").read_text())
SNOW = (236, 241, 248)
GROOMED = (214, 222, 236)
CANOPY = (60, 84, 68)
ROCK = (112, 108, 104)
ROAD = (122, 124, 128)
ROCK_DEG = 50.0
RUN_HALF_W = {"green": 16.0, "blue": 13.0, "black": 10.0}     # groomed width either side of the line, m
ROAD_HALF_W = 4.0
TOWER_H, GONDOLA_H = 9.0, 14.0
TERMINAL_W, TERMINAL_CLEAR = 9.0, 4.0       # terminal posts this far apart; its housing this high over the snow
STEEL, TERMINAL, ROPE = (92, 96, 104), (150, 64, 52), (40, 40, 44)
WALL, ROOF = (112, 82, 62), SNOW
HANGING, HANGING_H = {"roof", "carport"}, 4.5
HANGER_M, SEAT_M, BACK_M = 2.6, 0.12, 0.7        # a chair below the rope: hanger, seat board, back
SEAT_W_PER_RIDER, SEAT_D = 0.55, 0.5
CHAIR_END_CLEAR = 7.0                            # none inside a terminal's housing (10 m long, r50 lifts)
CHAIR_RGB, HANGER_RGB = (46, 52, 66), (70, 72, 78)
EAVE_M = 0.6                                     # the walls stand this far in from the roof's outline
EAVE_THICK_M = 0.25
ROOF_FIT_M = 0.5
ROOF_INSET_M = 1.5
SNOW_SHARE = ((15.0, 30.0, 45.0), (0.9, 0.4, 0.1))   # share of a roof holding snow at these pitches, by eye from the resort's photos
STOREY_M, SILL_M, WIN_W, WIN_H, WIN_BAY_M = 3.6, 1.1, 1.5, 1.5, 4.0
OVERPASS = "https://overpass-api.de/api/interpreter"


def frame(r):
    def to3(a, b, h):
        a, b = np.asarray(a, float), np.asarray(b, float)
        return np.column_stack([r.gx(a), np.broadcast_to(np.asarray(h, float), a.shape), r.gz(b)])
    return to3


# ---------------------------------------------------------------- terrain ----

def terrain(r, g):
    H, W = g.verts.shape
    tr = from_origin(g.x0 - SPACING / 2, g.y1 + SPACING / 2, SPACING, SPACING)    # one cell per vertex
    color = np.empty((H, W, 4), np.uint8)
    color[..., :3] = SNOW
    color[..., 3] = 255
    osm = r.work / "osm.gpkg"
    runs = json.loads((r.out / "runs.json").read_text())["runs"]
    groomed = [(shapely.LineString([p[:2] for p in d["points_utm"]]).buffer(RUN_HALF_W[d["rating"]]), 1)
               for d in runs if d["rating"] in RUN_HALF_W and not d.get("glade") and not d.get("event")]
    if groomed:
        color[rasterize(groomed, out_shape=(H, W), transform=tr) > 0] = (*GROOMED, 255)
    pad = np.pad(g.chm, 1, mode="edge")
    i, j = (np.arange(H) * 2)[:, None], (np.arange(W) * 2)[None, :]
    chm = np.maximum.reduce([pad[i, j], pad[i, j + 1], pad[i + 1, j], pad[i + 1, j + 1]])
    color[chm > 3.0] = (*CANOPY, 255)
    gy, gx_ = np.gradient(g.verts, SPACING)
    color[np.degrees(np.arctan(np.hypot(gx_, gy))) > ROCK_DEG] = (*ROCK, 255)
    roads = gpd.read_file(osm, layer="roads")
    roads = roads[roads.highway.isin(["motorway", "trunk", "primary", "secondary", "tertiary", "unclassified",
                                      "residential", "service"])]
    if len(roads):
        color[rasterize(((x.buffer(ROAD_HALF_W), 1) for x in roads.geometry), out_shape=(H, W), transform=tr) > 0] = \
            (*ROAD, 255)
    r.game.mkdir(parents=True, exist_ok=True)
    cv2.imwrite(str(r.out / "heights.exr"), g.verts.astype(np.float32), [cv2.IMWRITE_EXR_TYPE, cv2.IMWRITE_EXR_TYPE_FLOAT])
    cv2.imwrite(str(r.out / "color.png"), cv2.cvtColor(color, cv2.COLOR_RGBA2BGRA))


# ---------------------------------------------------------------- lifts ------

def box_part(c, d, w, h, y0, rgb, to3):
    """A box over the plan rectangle centred c (e, n), long axis along unit d, w wide, from Godot y0 up h."""
    side = np.array([-d[1], d[0]])
    corners = [c + d * w[0] / 2 + side * w[1] / 2, c - d * w[0] / 2 + side * w[1] / 2,
               c - d * w[0] / 2 - side * w[1] / 2, c + d * w[0] / 2 - side * w[1] / 2]
    return prism(shapely.Polygon(corners), y0, y0 + h, rgb, rgb, rgb, to3=to3)


def rope_part(a, b, half, rgb):
    """A thin box (the haul rope) between Godot points a and b, `half` m thick."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    d = b - a
    u = np.cross(d, [0, 1, 0])
    u = u / (np.linalg.norm(u) or 1) * half
    v = np.array([0, half, 0])
    V = np.array([a - u - v, a + u - v, a + u + v, a - u + v, b - u - v, b + u - v, b + u + v, b - u + v])
    F = np.array([[0, 1, 5], [0, 5, 4], [1, 2, 6], [1, 6, 5], [2, 3, 7], [2, 7, 6], [3, 0, 4], [3, 4, 7]])
    return V, F, np.tile(rgb, (8, 1))


def chair_parts(tops, side, off, spacing, phase, seats, to3):
    """Chairs hanging from one rope, tops [(e, n, y)] with the rope `off` to `side`: every `spacing` m along the
    rope from `phase`, clear of the terminals -> (mesh parts, chairs, lowest chair over the ground is left to
    the caller: the chairs' plan points and seat heights)."""
    t = np.asarray(tops, float)
    t[:, :2] += side * off
    ds = np.linalg.norm(np.diff(t, axis=0), axis=1)
    s = np.concatenate([[0.0], np.cumsum(ds)])
    at = np.arange(CHAIR_END_CLEAR + phase, s[-1] - CHAIR_END_CLEAR, spacing)
    parts, where = [], []
    w = seats * SEAT_W_PER_RIDER
    for q in at:
        k = min(int(np.searchsorted(s, q, side="right")) - 1, len(ds) - 1)
        p = t[k] + (t[k + 1] - t[k]) * (q - s[k]) / ds[k]
        d = (t[k + 1, :2] - t[k, :2]) / np.linalg.norm(t[k + 1, :2] - t[k, :2])
        c = p[:2]
        parts += box_part(c, d, (0.08, 0.08), HANGER_M, p[2] - HANGER_M, HANGER_RGB, to3)
        parts += box_part(c, d, (SEAT_D, w), SEAT_M, p[2] - HANGER_M - SEAT_M, CHAIR_RGB, to3)
        parts += box_part(c - d * SEAT_D / 2, d, (SEAT_M, w), BACK_M, p[2] - HANGER_M, CHAIR_RGB, to3)
        where.append((c[0], c[1], p[2] - HANGER_M - SEAT_M))
    return parts, where


def lifts(r, g):
    to3 = frame(r)
    solid, ropes, chairs, info = [], [], [], []
    table = SPEC[r.key]["lifts"].get("chairs", {})
    for name, kind, line, s_towers, from_osm in lift_lines(r, g):
        head = GONDOLA_H if kind == "gondola" else TOWER_H
        s = np.concatenate([[0.0], s_towers, [line.length]])
        pts = shapely.get_coordinates(shapely.line_interpolate_point(line, s))
        d = (pts[-1] - pts[0]) / np.linalg.norm(pts[-1] - pts[0])
        side = np.array([-d[1], d[0]])
        tops = []
        for k, (e, nn) in enumerate(pts):
            foot = float(np.min(g.ground(e + np.array([-1, 1, -1, 1]), nn + np.array([-1, -1, 1, 1]))))
            c = np.array([e, nn])
            if k in (0, len(pts) - 1):
                # Terminal: the bullwheel housing overhead on two posts, so the riders who unload (and
                # every run that starts) at the top station pass under it.
                for sgn in (-1, 1):
                    solid += box_part(c + side * sgn * TERMINAL_W / 2, d, (0.6, 0.6), head + 1.0, foot - 1.0, STEEL, to3)
                solid += box_part(c, d, (10.0, TERMINAL_W + 1.0), head - TERMINAL_CLEAR, foot + TERMINAL_CLEAR,
                                  TERMINAL, to3)
            else:
                solid += box_part(c, d, (0.9, 0.9), head + 1.0, foot - 1.0, STEEL, to3)
                solid += box_part(c, d, (0.5, 6.0), 0.5, foot + head - 0.5, STEEL, to3)
            tops.append((e, nn, foot + head))
        for off in (-2.5, 2.5):
            for (e0, n0, y0), (e1, n1, y1) in zip(tops[:-1], tops[1:]):
                a_ = to3([e0 + side[0] * off], [n0 + side[1] * off], [y0])[0]
                b_ = to3([e1 + side[0] * off], [n1 + side[1] * off], [y1])[0]
                ropes.append(rope_part(a_, b_, 0.05, ROPE))
        extra = {}
        if name in table:
            spec = table[name]
            spacing = spec["speed_m_s"] * 3600.0 * table["seats"] / spec["capacity_per_h"]
            hung = []
            for off, phase in ((-2.5, 0.0), (2.5, spacing / 2)):
                parts, where = chair_parts(tops, side, off, spacing, phase, table["seats"], to3)
                chairs += parts
                hung += where
            w = np.asarray(hung)
            extra = {"chairs": len(hung), "chair_spacing_m": round(spacing, 1),
                     "chair_lowest_clear_m": round(float((w[:, 2] - g.ground(w[:, 0], w[:, 1])).min()), 1)}
        xy = np.asarray(line.coords)
        zb, zt = g.ground(*xy[0]), g.ground(*xy[-1])
        info.append({"name": name, "kind": kind, "length_m": round(line.length, 1), **extra,
                     "towers": len(pts) - 2, "towers_from_osm_pylons": from_osm,
                     "bottom_utm": [round(float(xy[0, 0]), 1), round(float(xy[0, 1]), 1)],
                     "top_utm": [round(float(xy[-1, 0]), 1), round(float(xy[-1, 1]), 1)],
                     "vertical_m": round(float(zt - zb), 1)})
    export_glb({"lift_towers-col": merge(solid), "lift_ropes": merge(ropes), "lift_chairs": merge(chairs)},
               r.game / "lifts.glb")
    return info


# ---------------------------------------------------------------- lodges -----

def roof_surface(m):
    """The lodge's roof on the corners of r48_lodges.py's grid: labels, the corners' east, north and height, and their
    plan positions before the eaves moved them. A corner takes the plane, of the cells round it, nearest what the returns
    say there (the median of the 3x3 highest returns), so a seam stays on its true line whichever way the cells step
    across it, and the roof is one surface: a real step between two wings is a steep strip one cell wide. Where no plane
    comes within ROOF_FIT_M (a dormer too small to be a plane) the corner is the returns' own height. Corners on the
    roof's edge move to the outline, so the eaves are straight."""
    labels = np.asarray(m["labels"])
    H, W = labels.shape
    c = m["cell_m"]
    E, N = np.meshgrid(m["origin"][0] + np.arange(W + 1) * c, m["north"] - np.arange(H + 1) * c)
    X, Y = E - m["origin"][0], N - m["origin"][1]
    seen = ndimage.median_filter(np.asarray(m["top"], float), 3)
    pad = np.pad(seen, 1, mode="edge")
    near_top = np.median([pad[:-1, :-1], pad[:-1, 1:], pad[1:, :-1], pad[1:, 1:]], axis=0)
    best, gap, count = np.full(E.shape, np.nan), np.full(E.shape, np.inf), np.zeros(E.shape)
    for k, pl in enumerate(m["planes"]):
        a, b, z0 = pl["z"]
        z = a * X + b * Y + z0
        cells = labels == k
        around = np.zeros(E.shape, bool)
        for di, dj in ((0, 0), (0, 1), (1, 0), (1, 1)):
            mask = np.zeros(E.shape, bool)
            mask[di:di + H, dj:dj + W] = cells
            around |= mask
            count[mask] += 1
        closer = around & (np.abs(z - near_top) < gap)
        best[closer], gap[closer] = z[closer], np.abs(z - near_top)[closer]
    # By the eaves the 3x3 median reaches the ground below them: there a corner keeps its plane.
    inner = ndimage.binary_erosion(count == 4, iterations=int(ROOF_INSET_M / c))
    Z = np.where((gap <= ROOF_FIT_M) | ~inner, best, near_top)
    on = count > 0
    Z = np.where(on, Z, np.nan)
    idx = ndimage.distance_transform_edt(~on, return_distances=False, return_indices=True)
    Z = Z[tuple(idx)]
    edge = on & (count < 4)
    ring = shapely.Polygon(m["outline"]).exterior
    pts = shapely.line_interpolate_point(ring, ring.project(shapely.points(E[edge], N[edge])))
    q = shapely.get_coordinates(pts)
    near = np.hypot(q[:, 0] - E[edge], q[:, 1] - N[edge]) < 2.0 * c
    E2, N2 = E.copy(), N.copy()
    E2[edge] = np.where(near, q[:, 0], E[edge])
    N2[edge] = np.where(near, q[:, 1], N[edge])
    return labels, E2, N2, Z, (E, N)


def roof_colours(m, labels, look):
    """Cell colours: the roof with snow lying on it in patches, as in the resort's photos. A facet's share of snow goes
    down with its pitch (SNOW_SHARE); which cells hold it is smooth noise, a few metres across."""
    noise = ndimage.gaussian_filter(np.random.default_rng(int(m["origin"][0]) % 1000).standard_normal(labels.shape), 3.0 / m["cell_m"])
    noise = np.argsort(np.argsort(noise.ravel())).reshape(noise.shape) / noise.size
    pitch = np.array([p["pitch_deg"] for p in m["planes"]])
    share = np.interp(pitch, *SNOW_SHARE)[np.clip(labels, 0, None)]
    return np.where((noise < share)[..., None], np.asarray(SNOW, float), np.asarray(look["roof"], float))


def modelled_lodge(r, g, m, look, to3):
    """A lodge from r48_lodges.py's model and its materials -> (solid parts, detail parts)."""
    labels, E, N, Z, (E0, N0) = roof_surface(m)
    H, W = labels.shape
    c = m["cell_m"]
    outline = shapely.Polygon(m["outline"])

    def surface(a, b):
        i = (m["north"] - np.asarray(a * 0 + b)) / c
        j = (np.asarray(a) - m["origin"][0]) / c
        return ndimage.map_coordinates(Z, [np.ravel(i), np.ravel(j)], order=1, mode="nearest").reshape(np.shape(a))

    def corner(i, j):
        return i * (W + 1) + j

    ii, jj = np.nonzero(labels >= 0)
    V = to3(E.ravel(), N.ravel(), Z.ravel())
    a, b, cc, d = corner(ii, jj), corner(ii, jj + 1), corner(ii + 1, jj), corner(ii + 1, jj + 1)
    colours = roof_colours(m, labels, look)[ii, jj]
    # One vertex set per cell: colours stay per cell, and flat_shaded keeps each plane's normal.
    tri = np.arange(len(ii) * 4).reshape(-1, 4)
    roof_v = V[np.column_stack([a, b, cc, d]).ravel()]
    F = np.vstack([tri[:, [0, 2, 1]], tri[:, [1, 2, 3]]])
    solid = [(roof_v, oriented(roof_v, F, np.array([0.0, 1.0, 0.0])), np.repeat(colours, 4, axis=0))]
    # The eaves: a fascia down each outer edge of the roof, and the underside where it overhangs the walls.
    grown = np.pad(labels >= 0, 1)
    quads, want = [], []
    for (di, dj), pick in (((-1, 0), lambda i, j: (corner(i, j + 1), corner(i, j))),
                           ((1, 0), lambda i, j: (corner(i + 1, j), corner(i + 1, j + 1))),
                           ((0, -1), lambda i, j: (corner(i, j), corner(i + 1, j))),
                           ((0, 1), lambda i, j: (corner(i + 1, j + 1), corner(i, j + 1)))):
        out_cells = ~grown[ii + 1 + di, jj + 1 + dj]
        p, q = pick(ii[out_cells], jj[out_cells])
        quads.append(np.column_stack([p, q]))
        want.append(np.tile(to3(np.array([float(dj)]), np.array([float(-di)]), np.array([0.0]))[0] - to3(np.array([0.0]), np.array([0.0]), np.array([0.0]))[0], (len(p), 1)))
    quads, want = np.vstack(quads), np.vstack(want)
    drop = np.array([0.0, EAVE_THICK_M, 0.0])
    fv = np.stack([V[quads[:, 0]], V[quads[:, 1]], V[quads[:, 1]] - drop, V[quads[:, 0]] - drop], 1).reshape(-1, 3)
    t4 = np.arange(len(quads)).reshape(-1, 1) * 4
    ff = np.vstack([np.hstack([t4, t4 + 1, t4 + 2]), np.hstack([t4, t4 + 2, t4 + 3])])
    solid.append((fv, oriented(fv, ff, np.vstack([want, want])), np.tile(look["trim"], (len(fv), 1))))
    body = outline.buffer(-EAVE_M, join_style="mitre")
    body = max(body.geoms, key=lambda p_: p_.area) if body.geom_type == "MultiPolygon" else body
    centres_e, centres_n = E0[ii, jj] + c / 2, N0[ii, jj] - c / 2
    under = ~shapely.contains_xy(body, centres_e, centres_n)
    uv = V[np.column_stack([a, b, cc, d])[under].ravel()] - drop
    ut = np.arange(int(under.sum()) * 4).reshape(-1, 4)
    uf = np.vstack([ut[:, [0, 2, 1]], ut[:, [1, 2, 3]]])
    solid.append((uv, oriented(uv, uf, np.array([0.0, -1.0, 0.0])), np.tile(look["trim"], (len(uv), 1))))
    # The walls, up to the roof: gables come out of the planes, not from a drawn shape.
    base = float(np.min(g.ground(*np.asarray(body.exterior.coords).T)))
    noise = np.random.default_rng(int(m["origin"][0]) % 1000)

    def wall(out_, mid, lo, hi):
        over = lo - g.ground(mid[:, 0], mid[:, 1])
        col = np.tile(np.asarray(look["wall"], float), (len(mid), 1))
        col[over >= 2 * STOREY_M] = look["upper"]
        col[over < look["base_m"]] = look["base"]
        return np.clip(col * noise.uniform(0.97, 1.03, (len(mid), 1)), 0, 255)

    cuts = np.arange(base, m["top_m"], 1.0).tolist()
    solid += prism(body, base - 1.0, lambda a_, b_: surface(a_, b_) - EAVE_THICK_M, wall, cuts=cuts, step=0.5, to3=to3)
    # Windows: a dark pane in a frame, every WIN_BAY_M along each straight wall, a row per storey that fits under the
    # roof. Where they fall is representative: the lidar sees roofs, and the photos show one side of each lodge.
    detail = []
    ring = np.asarray(shapely.geometry.polygon.orient(body).exterior.coords)[:, :2]
    for A, B in zip(ring[:-1], ring[1:]):
        L = np.linalg.norm(B - A)
        if L < WIN_W + 2.0:
            continue
        along = (B - A) / L
        out_ = np.array([along[1], -along[0]])
        n = int((L - 1.0) // WIN_BAY_M) or 1
        for k in range(n):
            mid_ = A + along * (L / 2 + (k - (n - 1) / 2) * WIN_BAY_M) + out_ * 0.06
            foot = float(g.ground(mid_[0], mid_[1]))
            ends = np.array([mid_ - along * WIN_W / 2, mid_ + along * WIN_W / 2])
            eave = float(surface(ends[:, 0], ends[:, 1]).min())
            for storey in range(4):
                sill = foot + max(SILL_M, look["base_m"] + 0.4) + storey * STOREY_M
                if sill + WIN_H + 0.4 > eave:
                    break
                detail += box_part(mid_, along, (WIN_W + 0.2, 0.1), WIN_H + 0.2, sill - 0.1, look["frame"], to3)
                detail += box_part(mid_ + out_ * 0.03, along, (WIN_W, 0.1), WIN_H, sill, (38, 46, 54), to3)
    return solid, detail


def lodges(r, g, has_returns):
    to3 = frame(r)
    b = gpd.read_file(r.work / "osm.gpkg", layer="buildings")
    parts, details, out = [], [], []
    looks = SPEC[r.key].get("lodge_models", {})
    models = {}
    if (r.out / "lodge_models.json").exists():
        models = json.loads((r.out / "lodge_models.json").read_text())
    for name, kind, geom in zip(b.name, b.building, b.geometry):
        if name in models:
            m = models[name]
            solid, detail = modelled_lodge(r, g, m, looks[name], to3)
            parts += solid
            details += detail
            out.append({"name": name, "height_m": round(m["top_m"] - float(np.min(g.ground(*np.asarray(m["outline"]).T))), 1),
                         "modelled": True, "roof_planes": len(m["planes"]), "area_m2": m["area_m2"]})
            continue
        poly = geom.buffer(0)
        if poly.is_empty or not g.inside(*np.asarray(poly.exterior.coords if poly.geom_type == "Polygon" else
                                                       poly.convex_hull.exterior.coords).T, 2).all():
            continue
        c = poly.representative_point()
        xs = np.linspace(poly.bounds[0], poly.bounds[2], 12)
        ys = np.linspace(poly.bounds[1], poly.bounds[3], 12)
        X, Y = [a.ravel() for a in np.meshgrid(xs, ys)]
        inside = shapely.contains_xy(poly, X, Y)
        X, Y = (X[inside], Y[inside]) if inside.any() else (np.array([c.x]), np.array([c.y]))
        base = float(np.min(g.ground(X, Y)))
        h = None
        if has_returns(X, Y):
            h = float(np.percentile(g.sample(g.dsm, X, Y), 90) - np.percentile(g.sample(g.dem, X, Y), 2))
            h = h if 3.0 <= h <= 30.0 else None
        h = h or (9.0 if poly.area > 500 else 5.0)
        top = float(np.max(g.ground(X, Y))) + h
        if kind in HANGING:     # a roof on posts (lift-station shelters): a slab with the way open under it
            h = HANGING_H
            top = float(np.max(g.ground(X, Y))) + h
            parts += prism(poly, top - 0.8, top, WALL, ROOF, WALL, to3=to3)
        else:
            parts += prism(poly, base - 1.0, top, WALL, ROOF, to3=to3)
        out.append({"name": name if isinstance(name, str) else None, "height_m": round(h, 1)})
    export_glb({"lodges-col": merge(parts), "lodge_details": merge(details)}, r.game / "lodges.glb")
    return out


# ---------------------------------------------------------------- trees ------

def run_line_points(runs):
    """Every run's line, (easting, northing) every 0.5 m at most."""
    pts = []
    for d in runs:
        p = np.asarray(d["points_utm"], float)[:, :2]
        for a, b in zip(p[:-1], p[1:]):
            n = max(int(np.hypot(*(b - a)) / 0.5), 1)
            pts.append(a + np.linspace(0, 1, n, endpoint=False)[:, None] * (b - a))
        pts.append(p[-1:])
    return np.vstack(pts)


def standing(r, cleared, runs):
    """The trees the runs leave standing: easting, northing, height and crown radius, m. A small conifer the
    line passes under the drawn crown of goes too, as its bough collider would stand beside the line
    (boughs.py); r40_runs.py cleared the trunks on the lines, whatever their size."""
    t = np.load(r.out / "trees.npz")
    keep = np.ones(len(t["e"]), bool)
    keep[list(cleared)] = False
    small = np.nonzero(keep & (t["height"] < boughs.MAX_H))[0]
    near = boughs.on_lines(np.column_stack([t["e"][small], t["n"][small]]), t["radius"][small],
                           cKDTree(run_line_points(runs)))
    keep[small[near]] = False
    print(f"{r.key}: {int(near.sum())} small conifers cleared off the run lines, of {len(small)}", flush=True)
    if (r.out / "lodge_models.json").exists():    # the lidar's roof can reach past OSM's footprint, which masked the trees
        for m in json.loads((r.out / "lodge_models.json").read_text()).values():
            keep &= ~shapely.contains_xy(shapely.Polygon(m["outline"]).buffer(1.0), t["e"], t["n"])
    return t["e"][keep], t["n"][keep], t["height"][keep].astype(float), t["radius"][keep].astype(float)


def trees(r, g, stand):
    """treekit.build's output for the resort's frame from standing()'s trees: unit conifer, per-tile instance
    buffers and trunk colliders."""
    e, n, h, rad = stand
    yaw = np.random.default_rng(11).uniform(0, 2 * math.pi, len(e))
    tr = np.clip(treekit.TRUNK_R["conifer"] * rad, treekit.TRUNK_R_MIN, treekit.TRUNK_R_MAX)
    base = g.ground(e, n)
    for de, dn in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        base = np.minimum(base, g.ground(e + de * tr, n + dn * tr))
    base -= treekit.SINK
    c, s = np.cos(yaw), np.sin(yaw)
    z0 = np.zeros_like(rad)
    buf = np.column_stack([c * rad, z0, s * rad, r.gx(e), z0, h, z0, base, -s * rad, z0, c * rad, r.gz(n)]).astype(np.float32)
    T = treekit.TREE_TILE
    ti = np.floor((e - g.x0) / T).astype(int)
    tj = np.floor((g.y1 - n) / T).astype(int)
    d = r.game / "trees"
    d.mkdir(parents=True, exist_ok=True)
    export_glb({"tree": treekit.conifer_mesh()}, r.game / "tree.glb")
    res = f"res://resorts/{r.key}"
    tiles = []
    for (i, j), grp in treekit._groups(ti, tj, np.arange(len(e))):
        buf[grp].tofile(d / f"t_{i}_{j}.bin")
        tiles.append({"buffer": f"{res}/trees/t_{i}_{j}.res", "count": int(len(grp)),
                      "center": [r.gx(g.x0 + (i + 0.5) * T), 0.0, r.gz(g.y1 - (j + 0.5) * T)]})
    rec = np.column_stack([r.gx(e), base, r.gz(n), tr, treekit.TRUNK_H * h]).astype(np.float32)
    C = treekit.CELL
    ci = np.floor((e - g.x0 - ti * T) / C).clip(0, treekit.CELLS - 1).astype(int)
    cj = np.floor((g.y1 - n - tj * T) / C).clip(0, treekit.CELLS - 1).astype(int)
    cell = cj * treekit.CELLS + ci
    col = []
    for (i, j), grp in treekit._groups(ti, tj, np.arange(len(e))):
        grp = grp[np.argsort(cell[grp], kind="stable")]
        off = np.searchsorted(cell[grp], np.arange(treekit.CELLS ** 2 + 1)).astype(np.int32)
        with open(d / f"col_{i}_{j}.bin", "wb") as f:
            f.write(off.tobytes())
            f.write(rec[grp].tobytes())
        col.append([int(i), int(j), int(len(grp))])
    collision = {"dir": f"{res}/trees", "file": "col_{i}_{j}.bin", "cell_m": C, "cells_per_tile": treekit.CELLS,
                 "origin_xz": [r.gx(g.x0), r.gz(g.y1)], "record": ["x", "y_base", "z", "radius", "height"],
                 "tiles": col}
    collision["boughs"] = boughs.write_tiles(d, collision, T)
    return {"count": int(len(e)), "tile_m": T,
            "kinds": {"conifer": {"mesh": f"{res}/tree.glb", "tiles": tiles, "count": int(len(e))}},
            "collision": collision}


# ---------------------------------------------------------------- buses ------

def osm_named(names, bbox):
    """{name: (lon, lat)} of OSM objects with these names in bbox (s, w, n, e), from Overpass (cached)."""
    cache = ROOT / "data" / "resorts" / "bus_stops_osm.json"
    if cache.exists():
        got = json.loads(cache.read_text())
        if all(nm in got for nm in names):
            return got
    q = "[out:json][timeout:60];(" + "".join(
        f'nwr["name"="{nm}"]({bbox[0]},{bbox[1]},{bbox[2]},{bbox[3]});' for nm in names) + ");out center;"
    req = urllib.request.Request(OVERPASS, data=urllib.parse.urlencode({"data": q}).encode(),
                                 headers={"User-Agent": "skiattle-pipeline/1.0 (resort maps)"})
    d = json.load(urllib.request.urlopen(req, timeout=120))
    got = {}
    for el in d["elements"]:
        c = el.get("center", el)
        got.setdefault(el["tags"]["name"], (c["lon"], c["lat"]))
    cache.write_text(json.dumps(got))
    return got


def arrival(r, g, stop_name):
    """Where the bus stops at the resort: the OSM road point nearest the named lodge, facing the lodge."""
    b = gpd.read_file(r.work / "osm.gpkg", layer="buildings")
    lodge = b[b.name == stop_name].geometry.iloc[0].representative_point()
    roads = gpd.read_file(r.work / "osm.gpkg", layer="roads")
    roads = roads[roads.highway.isin(["primary", "secondary", "tertiary", "unclassified", "service", "residential"])]
    road = roads.geometry.iloc[int(np.argmin(roads.distance(lodge)))]
    p = road.interpolate(road.project(lodge))
    y = float(g.ground(p.x, p.y))
    return {"stop": stop_name, "utm": [round(p.x, 1), round(p.y, 1)],
            "position": [r.gx(p.x), y + 1.0, r.gz(p.y)], "look_at": [r.gx(lodge.x), y + 4.0, r.gz(lodge.y)]}


def buses(arrivals):
    names = sorted({SPEC[k]["bus"]["seattle_stop_osm"]["name"] for k in SPEC if not k.startswith("_")})
    got = osm_named(names, (47.59, -122.35, 47.63, -122.31))
    from pyproj import Transformer
    to = Transformer.from_crs("EPSG:4326", "EPSG:32610", always_xy=True)
    out = []
    for k in [k for k in SPEC if not k.startswith("_")]:
        bus = SPEC[k]["bus"]
        lon, lat = got[bus["seattle_stop_osm"]["name"]]
        e, n = to.transform(lon, lat)
        out.append({"key": k, "title": SPEC_TITLE[k], "scene": f"res://resorts/{k}/{k}.tscn",
                    "seattle_stop": bus["seattle_stop"], "address": bus["address"],
                    "seattle_xz": [round(e - ORIGIN_E, 1), round(ORIGIN_N - n, 1)], "seattle_utm": [round(e, 1), round(n, 1)],
                    "real": bus["real"], "operator": bus["operator"], "depart": bus["depart"], "arrive": bus["arrive"],
                    "back": bus.get("back"),
                    "road": bus["road"], "source": bus["source"], "arrival": arrivals.get(k)})
    (GAME_RESORTS / "buses.json").write_text(json.dumps({"seattle_scene": "res://seattle.tscn", "routes": out}, indent=1))
    return out


SPEC_TITLE = {}
# Capture views (game/tools/capture_resorts.gd), to set beside the real thing:
#   trailmap  the trail map's painted view: from VIEW_FROM (the side the painter looked from) over the
#             runs, VIEW_BACK_M out and VIEW_UP_M over the highest run; compare with the trail map
#   summit    from the top of the highest lift, eye height, toward the peak the resort is known for
VIEW_FROM = {"baker": (0.0, 1.0), "stevens": (0.0, 1.0), "crystal": (1.0, 0.0)}   # unit (east, north)
VIEW_PEAK = {"baker": ("Mount Shuksan", (-121.6033, 48.8311)), "stevens": ("Glacier Peak", (-121.1139, 48.1125)),
             "crystal": ("Mount Rainier", (-121.7603, 46.8529))}
VIEW_BACK_M, VIEW_UP_M = 4500.0, 700.0
# The summit eye starts SUMMIT_OUT_M past the terminal and steps on toward the peak until it stands
# CROWN_CLEAR_M outside every crown taller than the eye: at 15 m, Stevens' eye stood 3 m from a tree
# with a 5.9 m crown, and the top of the picture was its underside.
SUMMIT_OUT_M, SUMMIT_MAX_M, EYE_M, CROWN_CLEAR_M = 15.0, 60.0, 1.8, 1.0


def summit_out(te, tn, d, stand):
    """How far past the terminal (te, tn), along unit d, the summit eye stands clear of every crown, m."""
    e, n, h, rad = stand
    near = (np.hypot(e - te, n - tn) < SUMMIT_MAX_M + rad + CROWN_CLEAR_M) & (h > EYE_M)
    e, n, rad = e[near], n[near], rad[near]
    for s in np.arange(SUMMIT_OUT_M, SUMMIT_MAX_M + 0.5, 1.0):
        if not (np.hypot(e - (te + d[0] * s), n - (tn + d[1] * s)) < rad + CROWN_CLEAR_M).any():
            return float(s)
    print(f"  summit eye: no spot clear of crowns within {SUMMIT_MAX_M:.0f} m; keeping {SUMMIT_OUT_M:.0f} m")
    return SUMMIT_OUT_M


def views(r, g, runs, lift_info, stand):
    """Capture cameras in the Godot frame: [{file, eye, target, hfov, eye_ground_y}]. stand is standing()'s trees."""
    from pyproj import Transformer
    pts = np.array([p for d in runs for p in d["points_utm"]])
    ce, cn = pts[:, 0].mean(), pts[:, 1].mean()
    fe, fn = VIEW_FROM[r.key]
    eye_e, eye_n = ce + fe * VIEW_BACK_M, cn + fn * VIEW_BACK_M
    out = [{"file": "trailmap.png", "eye": [r.gx(eye_e), float(pts[:, 2].max()) + VIEW_UP_M, r.gz(eye_n)],
            "target": [r.gx(ce), float(pts[:, 2].mean()), r.gz(cn)], "hfov": 60.0}]
    top = max(lift_info, key=lambda d: g.ground(*d["top_utm"]))
    name, (lon, lat) = VIEW_PEAK[r.key]
    pe, pn = Transformer.from_crs(4326, "EPSG:32610", always_xy=True).transform(lon, lat)
    te, tn = top["top_utm"]
    d = np.array([pe - te, pn - tn]) / np.hypot(pe - te, pn - tn)
    s = summit_out(te, tn, d, stand)                  # out from under the terminal and the trees, toward the peak
    ee, en = te + d[0] * s, tn + d[1] * s
    gy = float(g.ground(ee, en))
    bd = json.loads((r.out / "backdrop.json").read_text())["peaks"].get(name, {})
    out.append({"file": "summit.png", "eye": [r.gx(ee), gy + EYE_M, r.gz(en)],
                "target": [r.gx(pe), float(bd.get("mesh_max_m") or gy), r.gz(pn)], "hfov": 50.0,
                "eye_ground_y": gy, "about": f"{name} from the top of {top['name']}"})
    return out


def main():
    from resorts import RESORTS
    SPEC_TITLE.update({k: v["title"] for k, v in RESORTS.items()})
    arrivals = {}
    prev = GAME_RESORTS / "buses.json"
    if prev.exists():
        arrivals = {d["key"]: d["arrival"] for d in json.loads(prev.read_text())["routes"] if d.get("arrival")}
    for key in keys(sys.argv[1:]):
        r = Resort(key)
        t0 = time.time()
        g = Grid(r)
        ip = (r.gx(g.x0), r.gz(g.y1))
        assert ip[0] % REGION_M == 0 and ip[1] % REGION_M == 0, f"import position {ip} is off the region grid"
        terrain(r, g)
        t1 = time.time()
        lift_info = lifts(r, g)
        src = json.loads((r.out / "lidar.json").read_text())
        has_returns = lambda X, Y: False  # noqa: E731
        if src["source"]["kind"] in ("ept", "laz"):
            import rasterio
            with rasterio.open(r.work / "dsm.vrt") as v:    # the first-return mosaic r20 made
                first = (v.read(1) != -9999.0).astype(np.float32)
            has_returns = lambda X, Y: g.sample(first, X, Y, order=0).mean() > 0.9  # noqa: E731
        lodge_info = lodges(r, g, has_returns)
        runs = json.loads((r.out / "runs.json").read_text())
        stand = standing(r, set(runs["cleared_tree_ids"]), runs["runs"])
        tree_info = trees(r, g, stand)
        t2 = time.time()
        courses = []
        for d in runs["runs"]:
            pts = [[r.gx(e), y, r.gz(n)] for e, n, y in d["points_utm"]]
            courses.append({"name": d["name"], "kind": d.get("kind", "piste"), "rating": d["rating"], "drop_m": d["drop_m"],
                            "length_m": d["length_m"], "about": d.get("trail_map_name") or "", "points": pts})
            if "gates_m" in d:
                courses[-1]["gates_m"] = d["gates_m"]
        arrivals[key] = arrival(r, g, SPEC[key]["bus"]["resort_stop_osm"]["name"])
        manifest = {
            "key": key, "title": r.title, "exaggeration": 1.0, "tower_scale": 1.0,
            "sun_altitude_azimuth_deg": SUN_ALTITUDE_AZIMUTH_DEG,
            "origin_utm10n": list(r.origin), "vertex_spacing": SPACING, "region_size": 1024,
            "heights": str(r.out / "heights.exr"), "color": str(r.out / "color.png"),
            "import_position": [ip[0], 0.0, ip[1]], "aoi_godot": [ip[0], ip[1], r.gx(g.x1), r.gz(g.y0)],
            "extras": [f"res://resorts/{key}/lifts.glb", f"res://resorts/{key}/lodges.glb"]
            + ([f"res://resorts/{key}/backdrop.glb"] if (r.game / "backdrop.glb").exists() else []),
            "lifts": lift_info, "lodges": lodge_info, "trees": tree_info, "courses": courses,
            "arrival": arrivals[key], "ground_source": src.get("ground_source_share"),
            "views": views(r, g, runs["runs"], lift_info, stand) if (r.out / "backdrop.json").exists() else [],
        }
        (r.game / "manifest.json").write_text(json.dumps(manifest, allow_nan=False))
        print(f"{key}: terrain {g.verts.shape[1]}x{g.verts.shape[0]} in {t1 - t0:.1f}s; {len(lift_info)} lifts, "
              f"{len(lodge_info)} lodges, {tree_info['count']} trees in {t2 - t1:.1f}s; {len(courses)} courses; "
              f"total {time.time() - t0:.1f}s", flush=True)
    routes = buses(arrivals)
    print(f"buses.json: {[(d['key'], d['seattle_stop'], d['seattle_xz']) for d in routes]}")


if __name__ == "__main__":
    main()
