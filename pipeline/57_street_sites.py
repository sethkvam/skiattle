"""Where Seattle's walls and roofs can carry street detail -> game/assets/street_sites/ (task V14).

    ../.tools/env/bin/python 57_street_sites.py [--rejects FILE]

Data only, for V7's shop fronts, stairs, balconies and roof pieces: no scene, terrain or collision file is
touched. The walls are the ones 50_export_engine.py extrudes (data/out/buildings.gpkg) and the ground is the
one Terrain3D shows (data/out/engine/heights.exr).

A **candidate** is a stretch of outside wall, SLOT_M to 2 SLOT_M long, that looks straight at a street: its
middle sees the centreline of a street within FRONT_M, nearly parallel to it, with no building between. Each
candidate becomes a site or is counted under the first of REASONS that rules it out, so `candidates` is the
sites and the reject counts together. One bad stretch leaves the rest of its wall alone.

A **roof** is the flat top of a building row that has a site, or of a tier on one: where its free circle
sits, clear of its edge and of the tiers standing on it.

Every site and roof has one owner, the 64 m cell its `at` falls in: floor(x / 64), floor(z / 64) in the Godot
frame (x east, z south, metres from the world origin). A roof that crosses cells lists the others in `cells`. The cells are
packed 16 by 16 into 1,024 m tile files, tile_<tx>_<tz>.json, so a city is hundreds of files and not tens of thousands; the
grid header of the index and of every tile is V12's contract (VisualCells.mismatch()). game/assets/street_sites/ holds a
.gdignore: Godot doesn't import it. README, "Street sites", gives the schema. `--rejects` also writes the rejected
candidates, for 90_preview.py's overlay; nothing else is written outside game/assets/street_sites/.

The building ID and class come from pipeline/building_id.py (V5), which writes them into the meshes. Without
that file the copies below give the same ones, and test_street_sites.py compares the two when it is there.
"""
import argparse
import hashlib
import importlib.util
import json
import os
import re
import sys
import time
import zlib
from collections import Counter
from pathlib import Path
from types import SimpleNamespace

import numpy as np
import shapely
import shapely.ops
from scipy.spatial import cKDTree

from config import CRS, ORIGIN_E, ORIGIN_N, OUT, ROOT, WORK, XMIN, YMAX, engine_y, structure_top

try:
    import building_id as shared_id   # V5's, once it lands
except ModuleNotFoundError as err:
    if err.name != "building_id":
        raise
    shared_id = None

FORMAT_VERSION = 1      # of these files' layout: raise it when a field changes meaning
# The grid every cell-keyed file shares (V12's VisualCells.CONTRACT, which mismatch() checks key by key): written whole into
# index.json and into the header of every tile file. Its schema_version is the contract's, not this layout's.
GRID = {"schema_version": 1, "cell_m": 64.0, "origin_xz": [0.0, 0.0], "units": "m"}
CELL_M = GRID["cell_m"]
TILE_CELLS = 16         # cells along a tile's side: VisualCells.CELLS_PER_TILE
SHARD_M = CELL_M * TILE_CELLS   # 1,024 m, the tree tiles' side: VisualCells.TILE_M
SITES = ROOT / "game" / "assets" / "street_sites"

# The walls.
FRONT_M = 24.0         # m a wall looks for its street: V3's ray (game/v3/street.gd)
PARALLEL = 0.88        # least cosine between the wall's normal and the street's: V3's again, 28 degrees
FLAT_M = 0.1           # m a wall may bend and still be one wall
CORNER_M = 0.4         # m of wall left free at each corner
SLOT_M = 8.0           # m, the least stretch a long wall is cut into: V3's widest front is 7.4 m and its cornice 0.55 more
SHORT_M = 4.0          # m, the shortest usable stretch: V3's narrowest front is 5.6 m, a house's porch less
STUB_M = 2.0           # m; a shorter piece of wall is a jog, not a candidate
# What stands out from the wall.
DEPTH_M = 1.6          # m, V3's deepest piece: the cafe's awning, 1.45 m of cloth and its snow
WALK_M = 1.22          # m of sidewalk kept free past it: 48 in, PROWAG R302.2's pedestrian access route
CLEAR_MAX_M = 12.0     # m; clearance is not measured further
ALIGN_M = 1.5          # m the lidar and OSM may differ (config.py): a clearance this close to the limit is uncertain
STEEP = 0.40           # rise over run on the engine's ground, along or away from the wall: V3's limit, 1.6 m over 4 m
WALL_MIN_M = 3.0       # m of wall over the ground at its higher end: 30_buildings.py's MIN_HEIGHT
FOOT_M, OUT_M = 0.5, 3.0   # m out from the wall where the ground is read: its foot, and the sidewalk
SHORE_M = 0.5          # m over the Sound that still counts as water
SAME_M = 1.0           # m between two sites facing one way that makes them one wall drawn twice
# What they keep clear of.
COURSE_M = 6.0         # m from a run's line: 50_export_engine.py levels and blends the ground this far out
DOOR_M = 6.0           # m round a secret building's door
APPROACH_M = 15.0      # m of a secret run's line outside its door ...
APPROACH_W = 3.0       # ... kept clear this far to each side
HOLE_M = 3.0           # m round a terrain hole's or a lowered vertex
SPOT_M = 2.0           # m round a street spot's line
FEATURE_M = 2.0        # m round a built feature
STOP_M = 15.0          # m round a bus stop: game/scripts/maps.gd:22 STOP_RADIUS, where the game offers the bus (tools/check_copies.py)
LANDMARK_M = 3.0       # m round a modelled landmark's walls
LANDMARK_LOW_M = 6.0   # m over the ground: a landmark's parts above this don't stand in a front's way
GATE_M, ENTRANCE_M, BARRIER_M = 3.0, 1.5, 0.3
CROSSING_M = 1.5       # m round a crossing
JUNCTION_M = 3.0       # m past the corner of the two streets' pavement at a junction
LANE_M = 3.05          # m a lane: 10 ft, where a way has more lanes than the export's width allows for
# The roofs.
PARAPET_M = 1.0        # m kept free at a roof's edge and round a tier on it
CENTRAL = 0.9          # share of the largest free circle that makes the roof's centroid do instead
ROOF_MIN_M2 = 12.0     # m2 of free roof worth a piece
BURIED_M = 0.3         # m a roof must stand over the ground all round its free circle: the 3x relief swallows some
TIER_SHARE = 0.8       # share of a part's plan inside a wider footprint that makes it a tier on it

STREETS = {"trunk", "primary", "secondary", "tertiary", "residential", "unclassified", "living_street", "pedestrian"}
ROADS = STREETS | {"motorway", "motorway_link", "trunk_link", "primary_link", "secondary_link", "tertiary_link", "service",
                   "busway"}
PATHS = {"footway", "path", "cycleway", "steps", "track", "bridleway"}
GATES = {"gate", "lift_gate", "swing_gate", "sliding_gate", "entrance"}

# A candidate is counted under the first of these that rules it out.
ROW_REASONS = ("replaced_row", "hanging", "upper_tier")
ZONES = ("facade_landmark", "landmark_model", "secret_door", "secret_hole", "street_spot", "feature", "bus_stop", "course",
         "gate", "entrance", "intersection", "path", "barrier", "water")
REASONS = ROW_REASONS + ZONES + ("missing_data", "short_wall", "unsupported_corner", "narrow_sidewalk", "steep", "low_wall",
                                 "duplicate")
ROOF_REASONS = ("duplicate", "small", "buried")


# Where a circle's ground is read: its centre, and eight points each at half its radius and on it.
RING = np.array([(0.0, 0.0)] + [(k * np.cos(a), k * np.sin(a)) for k in (0.5, 1.0) for a in np.arange(8) * np.pi / 4])


# ---------------------------------------------------------------- identity ---

# The rule of pipeline/building_id.py (V5), word for word where it matters, for a checkout without that file.

CLASS_CODES = {"landmark": 0, "blank": 1, "house": 2, "midrise": 3, "curtain": 4}
ASSIGNED = 0x60000000   # an ID made from a centroid: above every OSM way so far, and still 31 bits
ID_END = 1 << 31


def way_number(osm_way_id):
    try:
        way = int(osm_way_id)
    except (TypeError, ValueError):    # None, NaN, ""
        return None
    return way if way > 0 else None


def building_id(osm_way_id, centroid):
    """A building's 31-bit ID: its OSM way, or without one (a relation's) ASSIGNED and the low 29 bits of the
    CRC-32 of its centroid (east, north in config.CRS) rounded to the metre."""
    way = way_number(osm_way_id)
    if way is None:
        key = "%d,%d" % (round(float(centroid[0])), round(float(centroid[1])))
        return ASSIGNED | (zlib.crc32(key.encode()) & (ASSIGNED ^ (ID_END - 1)))
    if way >= ID_END:
        raise ValueError(f"OSM way {way} needs more than 31 bits")
    return way


def part_outlines():
    """The OSM building outlines that hold a building:part, largest first."""
    import geopandas as gpd
    src = {"layer": "multipolygons", "columns": ["osm_way_id", "building"]}
    parts = gpd.read_file(WORK / "osm.gpkg", where="other_tags LIKE '%\"building:part\"%'", **src)
    around = parts.geometry.representative_point()
    g = gpd.read_file(WORK / "osm.gpkg", where="building IS NOT NULL", mask=around.union_all(), **src)
    g = g[g.geometry.notna() & g.geometry.is_valid].to_crs(CRS)
    return g.assign(area_m2=g.area).sort_values("area_m2", ascending=False, kind="stable").reset_index(drop=True)


def building_ids(b, outlines):
    """One ID per row of buildings.gpkg, the same for every row of one building: a lidar tier takes its
    footprint's, and a building:part (and what its parts leave of an outline) the largest outline's it lies in."""
    ways = [way_number(w) for w in b.osm_way_id]
    is_part = b.is_part.to_numpy(bool)
    geoms, base, uphill = b.geometry.to_numpy(), b.base.to_numpy(), b.uphill.to_numpy()
    root, first = np.arange(len(b)), {}
    for i, way in enumerate(ways):     # 30_buildings.py appends the tiers, so a building's own row comes first
        same = first.setdefault(way if way is not None else (base[i], uphill[i]), [])
        root[i] = next((j for j in same if way is not None or geoms[j].intersects(geoms[i])), i)
        if root[i] == i:
            same.append(i)
    out = np.zeros(len(b), np.int64)
    index = outlines.sindex
    for i in np.unique(root):
        way, centre = ways[i], geoms[i].centroid
        if is_part[i] or way is None:
            inside = index.query(geoms[i].representative_point(), predicate="within")
            if len(inside):
                o = outlines.iloc[int(inside.min())]    # sorted by area
                way, centre = way_number(o.osm_way_id), o.geometry.centroid
        out[i] = building_id(way, (centre.x, centre.y))
    return out[root]


def building_classes(b, houses, sheds, materials, named):
    """facade()'s class per row, as its name: before V5, facade() returns only the colour and the style."""
    out = []
    for name, kind, h, material in zip(b["name"], b.building, b.height, b.material):
        cls = "curtain" if h >= 45 and kind not in houses else "house" if kind in houses and h < 15 else \
            "blank" if kind in sheds else "midrise"
        if isinstance(material, str) and material in materials:
            cls = materials[material][0]
        out.append("landmark" if name in named else cls)
    return out


# ---------------------------------------------------------------- geometry ---
# In plan everything is (x, n): metres east and north of the world origin, so z = -n.

def local(geoms):
    """EPSG:32610 geometries -> plan."""
    return shapely.transform(np.asarray(geoms, object), lambda c: c - [ORIGIN_E, ORIGIN_N])


def points_xz(xz):
    return shapely.points([(float(x), -float(z)) for x, z in xz])


def line_xz(xz):
    """The line through Godot (x, z) pairs, a point where there is only one."""
    p = [(float(x), -float(z)) for x, z in xz]
    return shapely.linestrings(p) if len(p) > 1 else shapely.points(p[0])


def cell_of(x, z):
    return int(np.floor(x / CELL_M)), int(np.floor(z / CELL_M))


def tile_of(cell):
    """The tile file a cell is in: floor(cell / TILE_CELLS) on each axis, as VisualCells.tile_of()."""
    return cell[0] // TILE_CELLS, cell[1] // TILE_CELLS


def tag(other, key):
    m = re.search(r'"%s"=>"([^"]*)"' % re.escape(key), other or "")
    return m.group(1) if m else None


def parents(geoms, is_part):
    """Per row, the widest row a part stands inside (TIER_SHARE of its plan), or -1."""
    out = np.full(len(geoms), -1)
    parts = np.nonzero(is_part)[0]
    if not len(parts):
        return out
    area = shapely.area(geoms)
    i, j = shapely.STRtree(geoms).query(geoms[parts], predicate="intersects")
    i = parts[i]
    wider = (area[j] > area[i]) & (i != j)
    i, j = i[wider], j[wider]
    inside = shapely.area(shapely.intersection(geoms[i], geoms[j])) >= TIER_SHARE * area[i]
    for a, b in sorted(zip(i[inside], j[inside]), key=lambda p: (p[0], area[p[1]])):
        out[a] = b
    return out


# ---------------------------------------------------------------- zones ------
# Each takes the file as the game reads it and returns the plan shapes a front must stay out of.

def secret_zones(secrets):
    doors, holes = [], []
    for s in secrets["buildings"]:
        line = np.array([[p[0], p[2]] for p in s.get("line", [])], float).reshape(-1, 2)
        for d in s["doors"]:
            at = np.array([d["at"][0], d["at"][2]], float)
            doors.append(shapely.buffer(line_xz([at]), DOOR_M))
            near = shapely.buffer(line_xz([at]), APPROACH_M)
            if len(line) > 1:
                doors.append(shapely.buffer(shapely.intersection(line_xz(line), near), APPROACH_W))
        cells = [(h[0], h[1]) for h in s.get("holes", []) + s.get("lowered", [])]
        if cells:
            holes.append(shapely.union_all(shapely.buffer(points_xz(cells), HOLE_M)))
    return {"secret_door": [g for g in doors if not shapely.is_empty(g)], "secret_hole": holes}


def spot_zones(spots):
    out = []
    for s in spots["spots"]:
        wide = np.sqrt(s["area_m2"] / np.pi) if s["kind"] == "skatepark" else 0.0   # a point and an area
        out.append(shapely.buffer(line_xz([(p[0], p[2]) for p in s["line"]]), SPOT_M + wide))
    return {"street_spot": out}


def feature_zones(features, courses):
    lines = {c["name"]: line_xz([(p[0], p[2]) for p in c["points"]]) for c in courses}
    out = []
    for f in features["features"]:
        (v0, v1), u = f["across"], [p[0] for p in f["profile"]]
        if "run" in f["frame"]:     # along a run, from s0 on
            s0 = f["frame"]["s0"]
            line = shapely.ops.substring(lines[f["frame"]["run"]], s0 + min(u), s0 + max(u))
            out.append(shapely.buffer(line, max(abs(v0), abs(v1)) + FEATURE_M))
            continue
        h = np.radians(f["frame"]["heading_deg"])   # u along the bearing, v to its right (scripts/features.gd)
        along, right = np.array([np.sin(h), np.cos(h)]), np.array([np.cos(h), -np.sin(h)])
        o = np.array([f["frame"]["origin"][0], -f["frame"]["origin"][2]])
        ring = [o + a * along + v * right for a, v in ((min(u), v0), (max(u), v0), (max(u), v1), (min(u), v1))]
        out.append(shapely.buffer(shapely.polygons(ring), FEATURE_M))
    return {"feature": out}


def stop_zones(buses):
    return {"bus_stop": [shapely.buffer(line_xz([r["seattle_xz"]]), STOP_M) for r in buses["routes"]]}


def course_zones(courses):
    return {"course": [shapely.buffer(line_xz([(p[0], p[2]) for p in c["points"]]), COURSE_M) for c in courses]}


def junction_zones(lines, widths):
    """A disc at each node where three or more arms of the streets meet, out to the corner of the widest
    one's pavement and JUNCTION_M past it."""
    arms, wide = Counter(), {}
    for line, w in zip(lines, widths):
        c = [tuple(p) for p in np.round(shapely.get_coordinates(line), 1)]
        for i, p in enumerate(c):
            arms[p] += (i > 0) + (i < len(c) - 1)
            wide[p] = max(wide.get(p, 0.0), w)
    nodes = sorted(p for p, k in arms.items() if k >= 3)
    if not nodes:
        return []
    return list(shapely.buffer(shapely.points(nodes), [wide[p] / 2 * np.sqrt(2) + JUNCTION_M for p in nodes]))


# ---------------------------------------------------------------- sites ------

def candidates(b, streets):
    """The stretches of wall that look at a street, as arrays: row, a, c (the stretch's ends, along the wall
    with the outside to its right), m (middle), out (normal), wall (p, q: the whole wall), street (its index)
    and reach (m to its centreline)."""
    row, poly = [], []
    for i, g in enumerate(b.geometry):
        for p in getattr(g, "geoms", [g]):
            row.append(i)
            poly.append(p)
    rings = shapely.get_exterior_ring(shapely.orient_polygons(shapely.simplify(np.array(poly, object), FLAT_M)))
    c, k = shapely.get_coordinates(rings, return_index=True)
    same = k[:-1] == k[1:]
    p, q, row = c[:-1][same], c[1:][same], np.array(row)[k[:-1][same]]
    d = q - p
    ln = np.hypot(*d.T)
    ok = ln >= STUB_M
    p, q, row, ln = p[ok], q[ok], row[ok], ln[ok]
    d = d[ok] / ln[:, None]
    out = np.column_stack([d[:, 1], -d[:, 0]])
    use = ln - 2 * CORNER_M
    n = np.maximum((use // SLOT_M).astype(int), 1)
    w = np.repeat(np.arange(len(p)), n)
    i = np.arange(len(w)) - np.repeat(np.cumsum(n) - n, n)
    step = (use / n)[w]
    a = p[w] + d[w] * (CORNER_M + i * step)[:, None]
    e = a + d[w] * step[:, None]
    s = SimpleNamespace(row=row[w], a=a, c=e, m=(a + e) / 2, out=out[w], d=d[w], p=p[w], q=q[w], width=step)

    # The street: the nearest centreline straight ahead that runs along the wall.
    sc, sk = shapely.get_coordinates(streets.lines, return_index=True)
    join = sk[:-1] == sk[1:]
    s0, s1, sk = sc[:-1][join], sc[1:][join], sk[:-1][join]
    ray = shapely.linestrings(np.stack([s.m, s.m + FRONT_M * s.out], 1))
    ri, si = shapely.STRtree(shapely.linestrings(np.stack([s0, s1], 1))).query(ray, predicate="intersects")
    sd = s1[si] - s0[si]
    sn = np.column_stack([sd[:, 1], -sd[:, 0]]) / np.maximum(np.hypot(*sd.T), 1e-9)[:, None]
    face = np.einsum("ij,ij->i", sn, s.out[ri])
    ok = np.abs(face) > PARALLEL
    ri, si, sn, face = ri[ok], si[ok], sn[ok], face[ok]
    dist = np.einsum("ij,ij->i", sn, s0[si] - s.m[ri]) / face
    order = np.lexsort((sk[si], dist, ri))
    first = order[np.unique(ri[order], return_index=True)[1]]
    keep, street, reach = ri[first], sk[si[first]], dist[first]
    s = SimpleNamespace(**{f: v[keep] for f, v in vars(s).items()}, street=street, reach=reach)

    # Nothing between: not another building, nor a wing of its own. A tier doesn't hide behind the roof it stands on.
    solid = np.nonzero(~b.skybridge & (b.parent < 0))[0]
    sight = shapely.linestrings(np.stack([s.m + 0.3 * s.out, s.m + np.maximum(s.reach, 0.31)[:, None] * s.out], 1))
    si, bi = shapely.STRtree(b.geometry[solid]).query(sight, predicate="intersects")
    bi = solid[bi]
    hidden = np.zeros(len(sight), bool)
    hidden[si[b.root[s.row[si]] != bi]] = True
    hidden[si[(b.parent[s.row[si]] < 0) & (s.row[si] == bi)]] = True
    return SimpleNamespace(**{f: v[~hidden] for f, v in vars(s).items()}), solid


def free_circle(g):
    """The centre and radius of a circle inside a polygon: round its centroid if that has nearly the room of the
    largest one, which in a long roof could sit anywhere along it."""
    edge = shapely.boundary(g)
    best = []
    for p in (shapely.centroid(g), shapely.maximum_inscribed_circle(g, 0.25)):
        at = np.round(shapely.get_coordinates(p)[0], 2) + 0.0
        q = shapely.points(at)
        best.append((at, float(shapely.distance(q, edge)) if shapely.contains(g, q) else 0.0))
    return best[0] if best[0][1] >= CENTRAL * best[1][1] else best[1]


def build(b, streets, roads, zones, ground, sea_y=-np.inf, sidewalks=()):
    """The sites and roofs of the buildings `b`.

    b: arrays, one entry a row: geometry (plan), bid, code, rgba, top (roof's y), bottom (walls' lowest y), kind (OSM
       building=), replaced, hanging, skybridge and is_part (bools).
    streets, roads: lines (plan), width (m) and kind; the ones a front can look at, and everything with a kerb.
    zones: {reason: [plan shapes]}. ground(x, n) -> the terrain's y, nan where there is none.
    Returns sites, roofs, rejects ((x, z, reason, width, nx, nz)), reject_counts and roof_reject_counts. The order of
    the rows changes nothing."""
    b.geometry = shapely.normalize(b.geometry)      # so a ring may begin at any corner
    b.parent = parents(b.geometry, b.is_part)
    b.root = np.where(b.parent < 0, np.arange(len(b.parent)), b.parent)
    s, solid = candidates(b, streets)
    why = np.full(len(s.row), "", object)

    def rule(reason, bad):
        why[(why == "") & bad] = reason

    def hits(tree, query):
        hit = np.zeros(len(why), bool)
        if len(tree):
            hit[shapely.STRtree(np.asarray(tree, object)).query(query, predicate="intersects")[0]] = True
        return hit

    rule("replaced_row", b.replaced[s.row])
    rule("hanging", b.hanging[s.row])
    rule("upper_tier", b.parent[s.row] >= 0)
    near, far = 0.15 * s.out, DEPTH_M * s.out      # the room a front takes up, clear of the wall's own bends
    rect = shapely.polygons(np.stack([s.a + near, s.c + near, s.c + far, s.a + far], 1))
    for reason in ZONES:
        rule(reason, hits(zones.get(reason, []), rect))

    foot = np.stack([ground(*(p + FOOT_M * s.out).T) for p in (s.a, s.m, s.c)])
    walk = ground(*(s.m + OUT_M * s.out).T)
    along, away = (foot[2] - foot[0]) / s.width, (walk - foot[1]) / (OUT_M - FOOT_M)
    top, bottom = b.top[s.row], b.bottom[s.row]
    # A tier standing flush on the wall carries it up: the highest roof on the wall at the stretch's middle.
    flush = np.nonzero((b.parent >= 0) & ~b.hanging & ~b.replaced)[0]
    if len(flush):
        top = top.copy()
        hit, ti = shapely.STRtree(b.geometry[flush]).query(shapely.points(s.m), predicate="dwithin", distance=FLAT_M)
        ti = flush[ti]
        own = b.root[ti] == s.row[hit]
        np.maximum.at(top, hit[own], b.top[ti[own]])
    known = np.isfinite(foot).all(0) & np.isfinite(walk) & np.isfinite(top) & np.isfinite(bottom)
    rule("water", known & (np.minimum(foot.min(0), walk) < sea_y + SHORE_M))
    rule("missing_data", ~known)
    rule("short_wall", s.width < SHORT_M)
    rule("unsupported_corner", hits(b.geometry[solid], rect) | (foot.min(0) < bottom))
    clear = np.full(len(why), CLEAR_MAX_M)
    if len(roads.lines):
        tar = shapely.buffer(roads.lines, np.asarray(roads.width) / 2, cap_style="flat")
        (i, _), dist = shapely.STRtree(tar).query_nearest(shapely.linestrings(np.stack([s.a, s.c], 1)), max_distance=CLEAR_MAX_M,
                                                          return_distance=True, all_matches=False)
        clear[i] = dist
    rule("narrow_sidewalk", clear < DEPTH_M + WALK_M)
    rule("steep", np.maximum(np.abs(along), np.abs(away)) > STEEP)
    rule("low_wall", top - np.maximum(foot[0], foot[2]) < WALL_MIN_M)

    pave = np.full(len(why), np.nan)
    if len(sidewalks):
        (i, _), dist = shapely.STRtree(sidewalks).query_nearest(shapely.points(s.m), max_distance=CLEAR_MAX_M, return_distance=True,
                                                                all_matches=False)
        pave[i] = dist

    # Names that don't depend on the order of the rows or of a ring's corners.
    def name(prefix, i, pts):
        key = ";".join(sorted(f"{x:.1f},{y:.1f}" for x, y in np.round(pts, 1) + 0.0))
        return f"{b.bid[i]}/{prefix}{zlib.crc32(key.encode()):08x}"

    ids = np.array([f"{name('w', r, (p, q))}/{round(float(np.hypot(*(m - p))), 1)}"
                    for r, p, q, m in zip(s.row, s.p, s.q, s.m)], object)
    good = np.nonzero(why == "")[0]
    good = good[np.argsort(ids[good], kind="stable")]
    if len(good):                                   # one wall drawn twice: the first name keeps it
        gone = set()
        for i, j in sorted(cKDTree(s.m[good]).query_pairs(SAME_M)):
            if i not in gone and s.out[good[i]] @ s.out[good[j]] > 0.9:
                gone.add(j)
        why[good[sorted(gone)]] = "duplicate"

    # Roofs: of the rows with a site, and of the tiers on them.
    fine = why == ""
    rows = sorted(set(s.row[fine]) | set(np.nonzero(np.isin(b.parent, s.row[fine]) & ~b.replaced & ~b.hanging)[0]))
    roofs, roof_of, lost = [], {}, dict.fromkeys(ROOF_REASONS, 0)
    tiers = np.nonzero((b.parent >= 0) & ~b.hanging)[0]
    tier_tree = shapely.STRtree(b.geometry[tiers])
    named = set()
    for r in rows:
        roof = name("r", r, np.vstack([shapely.get_coordinates(shapely.centroid(b.geometry[r])), [[b.geometry[r].area, b.top[r]]]]))
        if roof in named:                           # 30_buildings.py can cut one tier at both of its levels
            lost["duplicate"] += 1
            continue
        named.add(roof)
        g = shapely.buffer(b.geometry[r], -PARAPET_M)
        over = tiers[tier_tree.query(b.geometry[r], predicate="intersects")]
        over = over[(over != r) & (b.top[over] > b.top[r])]
        if len(over):
            g = shapely.difference(g, shapely.buffer(shapely.union_all(b.geometry[np.sort(over)]), PARAPET_M))
        parts = [p for p in getattr(g, "geoms", [g]) if p.area >= ROOF_MIN_M2]
        if not parts:
            lost["small"] += 1
            continue
        g, area = max(parts, key=lambda p: (round(p.area, 2), p.bounds)), sum(p.area for p in parts)
        g = shapely.normalize(g)
        (x, n), radius = free_circle(g)
        if not ground(x + radius * RING[:, 0], n + radius * RING[:, 1]).max() < b.top[r] - BURIED_M:   # or unknown
            lost["buried"] += 1
            continue
        at = [float(x), round(float(b.top[r]), 2), float(-n) + 0.0]
        x0, n0, x1, n1 = b.geometry[r].bounds
        (cx0, cz0), (cx1, cz1) = cell_of(x0, -n1), cell_of(x1, -n0)
        span = [[cx, cz] for cx in range(cx0, cx1 + 1) for cz in range(cz0, cz1 + 1)
                if shapely.intersects(b.geometry[r], shapely.box(cx * CELL_M, -(cz + 1) * CELL_M, (cx + 1) * CELL_M, -cz * CELL_M))]
        roof_of[r] = roof, cell_of(at[0], at[2])
        roofs.append({"id": roof, "building_id": int(b.bid[r]), "building_class": int(b.code[r]), "at": at,
                      "radius_m": round(radius, 2),
                      "area_m2": round(float(b.geometry[r].area), 1), "free_m2": round(float(area), 1),
                      "tier": bool(b.parent[r] >= 0), "cells": span})
    sites = []
    for i in np.nonzero(fine)[0]:
        r = s.row[i]
        roof, roof_cell = roof_of.get(r, (None, None))
        sites.append({
            "id": ids[i], "building_id": int(b.bid[r]), "building_class": int(b.code[r]), "facade_rgba": [int(v) for v in b.rgba[r]],
            "building": b.kind[r] if isinstance(b.kind[r], str) else None, "street": streets.kind[s.street[i]],
            "wall": ids[i].rsplit("/", 1)[0], "wall_xz": [round(float(v), 2) + 0.0 for v in (s.p[i][0], -s.p[i][1], s.q[i][0], -s.q[i][1])],
            "roof": roof, "roof_cell": list(roof_cell) if roof_cell else None,
            "at": [round(float(v), 2) + 0.0 for v in (s.m[i][0], foot[1][i], -s.m[i][1])],
            "normal": [round(float(v), 4) + 0.0 for v in (s.out[i][0], -s.out[i][1])], "width_m": round(float(s.width[i]), 2),
            "wall_top_y": round(float(top[i]), 2), "slope_along": round(float(along[i]), 3) + 0.0,
            "slope_out": round(float(away[i]), 3) + 0.0, "clearance_m": round(float(clear[i]), 2),
            "sidewalk_m": None if np.isnan(pave[i]) else round(float(pave[i]), 2),
            "uncertain": bool(clear[i] < DEPTH_M + WALK_M + ALIGN_M)})
    bad = np.nonzero(why != "")[0]
    rejects = sorted([round(float(s.m[i][0]), 2), round(float(-s.m[i][1]), 2), why[i], round(float(s.width[i]), 2),
                      round(float(s.out[i][0]), 4), round(float(-s.out[i][1]), 4)] for i in bad)
    found = Counter(why[bad])
    return SimpleNamespace(sites=sorted(sites, key=lambda q: q["id"]), roofs=sorted(roofs, key=lambda q: q["id"]), rejects=rejects,
                           reject_counts={k: int(found[k]) for k in REASONS}, roof_reject_counts=lost)


# ---------------------------------------------------------------- output -----

def dump(x):
    return json.dumps(x, separators=(",", ":"), allow_nan=False) + "\n"


def cells_of(got):
    """{(cx, cz): {"sites": [...], "roofs": [...]}}: each site and roof in the cell its `at` falls in, and no other."""
    out = {}
    for kind in ("sites", "roofs"):
        for q in getattr(got, kind):
            out.setdefault(cell_of(q["at"][0], q["at"][2]), {"sites": [], "roofs": []})[kind].append(q)
    return out


def shards(got):
    """{(tx, tz): a tile's file}: the cells of one 1,024 m tile, keyed "cx,cz" in the order of the cells, under the grid."""
    out = {}
    for c, v in sorted(cells_of(got).items()):
        t = tile_of(c)
        out.setdefault(t, {"format_version": FORMAT_VERSION, "grid": GRID, "tile": list(t), "cells": {}})["cells"][f"{c[0]},{c[1]}"] = v
    return out


def index_of(got, tiles, sources, codes):
    names = {v: k for k, v in codes.items()}
    per = Counter(names[q["building_class"]] for q in got.sites)
    return {
        "format_version": FORMAT_VERSION, "grid": GRID, "shard_m": SHARD_M, "tile_cells": TILE_CELLS,
        "origin": {"crs": CRS, "easting": ORIGIN_E, "northing": ORIGIN_N, "axes": "x east, y up, z south"},
        "cell_key": "floor(x / cell_m), floor(z / cell_m) of at; a tile is floor(cell / tile_cells) and holds its cells as \"cx,cz\"",
        "class_codes": codes,
        "sites": len(got.sites), "roofs": len(got.roofs), "candidates": len(got.sites) + sum(got.reject_counts.values()),
        "class_counts": {k: per[k] for k in codes}, "uncertain": sum(q["uncertain"] for q in got.sites),
        "reject_counts": got.reject_counts, "roof_reject_counts": got.roof_reject_counts, "sources": dict(sorted(sources.items())),
        "cells": sum(len(v["cells"]) for v in tiles.values()),
        "tiles": [[*t, len(v["cells"]), sum(len(c["sites"]) for c in v["cells"].values()), sum(len(c["roofs"]) for c in v["cells"].values())]
                  for t, v in sorted(tiles.items())]}


def own_folder(folder, root=ROOT):
    """Make `folder` a real one in this checkout. tools/link_main_data.sh links what it can't clone, and a write
    through that link would land in the main checkout. Only the link goes; what it points at stays."""
    if folder.is_symlink():
        print(f"{folder.name} was a link to {os.readlink(folder)}: unlinked, writing a folder of this checkout's own", flush=True)
        folder.unlink()
    where = folder.parent.resolve()
    if not where.is_relative_to(Path(root).resolve()):
        raise SystemExit(f"{folder.parent} leads outside this checkout, to {where}: nothing written")
    folder.mkdir(parents=True, exist_ok=True)


def write(got, sources, codes, folder=SITES, root=ROOT):
    """The tiles, then the index, so a folder with an index is a whole one. A file whose bytes are already there is left
    alone, and a file no longer in the layout (an older `cell_*.json`, a tile gone) is removed. `.gdignore` keeps
    Godot from importing the JSON as resources. Returns {bytes, tiles, written, kept, removed}."""
    own_folder(folder, root)
    (folder / "index.json").unlink(missing_ok=True)
    (folder / ".gdignore").touch()
    tiles = shards(got)
    files = {f"tile_{x}_{z}.json": dump(v).encode() for (x, z), v in tiles.items()}
    removed = 0
    for old in (*folder.glob("cell_*.json"), *folder.glob("tile_*.json")):
        if old.name not in files or old.is_symlink():
            old.unlink()
            removed += 1
    written = 0
    for f, data in files.items():
        path = folder / f
        if not (path.is_file() and path.read_bytes() == data):
            path.write_bytes(data)
            written += 1
    index = dump(index_of(got, tiles, sources, codes)).encode()
    (folder / "index.json").write_bytes(index)
    return SimpleNamespace(bytes=sum(map(len, files.values())) + len(index), tiles=len(files), written=written,
                           kept=len(files) - written, removed=removed)


# ---------------------------------------------------------------- inputs -----

def exporter():
    """50_export_engine.py as a module, for facade() and the tables it builds the meshes from."""
    spec = importlib.util.spec_from_file_location("export_engine", Path(__file__).with_name("50_export_engine.py"))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def load_buildings(ex, manifest):
    import geopandas as gpd
    b = gpd.read_file(OUT / "buildings.gpkg")
    k, ts = manifest["exaggeration"], manifest["tower_scale"]
    dressed = ex.facade(b)
    if isinstance(dressed, tuple):      # V5's: the class codes beside the colours
        rgba, code = dressed
    else:
        rgba, names = dressed, building_classes(b, ex.HOUSES, ex.SHEDS, ex.MATERIAL, ex.NAMED)
        style = np.array([ex.PALETTES[c][1] if c != "landmark" else s for c, s in zip(names, rgba[:, 3])])
        odd = int((style != rgba[:, 3]).sum())
        assert not odd, f"{odd} rows' class doesn't give facade()'s style: building_classes() is out of date"
        code = np.array([CLASS_CODES[c] for c in names])
    rule = shared_id or sys.modules[__name__]
    geoms = local(b.geometry)
    kind, height, part = b.building.to_numpy(object), b.height.to_numpy(), b.is_part.to_numpy(bool)
    replaced = np.zeros(len(b), bool)
    replaced[manifest["replaced_building_rows"]] = True
    return SimpleNamespace(
        geometry=geoms, bid=rule.building_ids(b, rule.part_outlines()), code=code, rgba=rgba, kind=kind,
        top=structure_top(b.base.to_numpy(), b.uphill.to_numpy(), height, k, ts), bottom=engine_y(b.base.to_numpy(), k) - 2.0,
        replaced=replaced, hanging=np.isin(kind, list(ex.HANGING)), skybridge=kind == "bridge", is_part=part), rule.CLASS_CODES


def load_streets(widths):
    """(streets, roads, sidewalks, zones) from the OSM extract, with what is mapped printed."""
    import geopandas as gpd
    osm = WORK / "osm.gpkg"
    g = gpd.read_file(osm, layer="lines", columns=["highway", "barrier", "other_tags"],
                      where="highway IS NOT NULL OR barrier IS NOT NULL").to_crs(CRS)
    tags = g.other_tags.fillna("")
    hw, bar, geom = g.highway.to_numpy(object), g.barrier.to_numpy(object), local(g.geometry)
    up = (tags.str.contains('"tunnel"=>"') | tags.str.contains('"bridge"=>"') | tags.str.contains('"indoor"=>"yes"')).to_numpy()
    lanes = np.array([float(v) if (v := tag(t, "lanes") or "").isdigit() else 0.0 for t in tags])
    width = np.maximum([widths.get(h, 4) for h in hw], lanes * LANE_M)
    foot = np.array([tag(t, "footway") if h == "footway" else None for h, t in zip(hw, tags)], object)

    def ways(sel):
        return SimpleNamespace(lines=geom[sel], width=width[sel], kind=hw[sel])

    road, street = np.isin(hw, list(ROADS)) & ~up, np.isin(hw, list(STREETS)) & ~up
    path = np.isin(hw, list(PATHS)) & ~up & ~np.isin(foot, ["sidewalk", "crossing", "traffic_island"])
    crossing = (foot == "crossing") & ~up
    pts = gpd.read_file(osm, layer="points", columns=["barrier", "other_tags"],
                        where="barrier IS NOT NULL OR other_tags LIKE '%\"entrance\"=>%'").to_crs(CRS)
    at = local(pts.geometry)
    gate = np.isin(pts.barrier.to_numpy(object), list(GATES))
    entrance = pts.other_tags.fillna("").str.contains('"entrance"=>"').to_numpy()
    water = gpd.read_file(osm, layer="multipolygons", columns=["natural"], where="natural='water' OR landuse='reservoir'").to_crs(CRS)
    is_gate = np.isin(bar, list(GATES))
    wall = np.array([isinstance(v, str) for v in bar]) & ~is_gate & ~np.isin(bar, ["kerb", "handrail"])
    sidewalk = (foot == "sidewalk") & ~up
    st = ways(street)
    zones = {
        "gate": list(shapely.buffer(at[gate], GATE_M)) + list(shapely.buffer(geom[is_gate], GATE_M)),
        "entrance": list(shapely.buffer(at[entrance], ENTRANCE_M)),
        "intersection": junction_zones(st.lines, st.width) + list(shapely.buffer(geom[crossing], CROSSING_M)),
        "path": list(shapely.buffer(geom[path], width[path] / 2)), "barrier": list(shapely.buffer(geom[wall], BARRIER_M)),
        "water": list(local(water.geometry))}
    print(f"OSM: {int(street.sum())} street ways ({int((lanes[street] > 0).sum())} with lanes), {int(sidewalk.sum())} sidewalks, "
          f"{int(crossing.sum())} crossings, {int(path.sum())} paths, {int(gate.sum() + is_gate.sum())} gates, "
          f"{int(entrance.sum())} entrances", flush=True)
    return st, ways(road), geom[sidewalk], zones


def landmark_zones(files, ground):
    """The plan of the modelled landmarks' walls near the ground: the `_facade` nodes, and every other model's."""
    import trimesh
    out = {"facade_landmark": [], "landmark_model": []}
    for f in files:
        sc = trimesh.load(f, force="scene")
        for node in sc.graph.nodes_geometry:
            tf, geom = sc.graph[node]
            m = sc.geometry[geom].copy().apply_transform(tf)
            tri = np.asarray(m.triangles)[np.abs(m.face_normals[:, 1]) < 0.5]
            if not len(tri):
                continue
            low = tri[:, :, 1].min(1) - ground(tri[:, :, 0].mean(1), -tri[:, :, 2].mean(1))
            tri = tri[low < LANDMARK_LOW_M]
            if not len(tri):
                continue
            # A wall's triangle is a line in plan: its longest side, on a 0.1 m grid so a wall's many are one.
            xn = np.round(tri[:, :, [0, 2]] * [1, -1], 1)
            side = np.stack([xn[:, [0, 1]], xn[:, [1, 2]], xn[:, [2, 0]]], 1)
            far = np.argmax(np.hypot(*(side[:, :, 1] - side[:, :, 0]).transpose(2, 0, 1)), 1)
            seg = np.unique(np.sort(side[np.arange(len(side)), far].view("f8,f8"), axis=1).view("f8").reshape(-1, 4), axis=0)
            key = "facade_landmark" if "_facade" in node else "landmark_model"
            out[key].append(shapely.union_all(shapely.buffer(shapely.linestrings(seg.reshape(-1, 2, 2)), LANDMARK_M, quad_segs=2)))
    return out


def terrain(path):
    """ground(x, n): the y of the terrain Terrain3D shows, bilinear on its 2 m grid, nan off the map."""
    os.environ["OPENCV_IO_ENABLE_OPENEXR"] = "1"
    import cv2
    h = cv2.imread(str(path), cv2.IMREAD_UNCHANGED)
    assert h is not None and h.ndim == 2, f"can't read {path}"

    def ground(x, n):
        j, i = (np.asarray(x, float) + ORIGIN_E - XMIN) / 2.0, (YMAX - ORIGIN_N - np.asarray(n, float)) / 2.0
        on = (i >= 0) & (j >= 0) & (i <= h.shape[0] - 1) & (j <= h.shape[1] - 1)
        i0 = np.clip(np.floor(np.where(on, i, 0)).astype(int), 0, h.shape[0] - 2)
        j0 = np.clip(np.floor(np.where(on, j, 0)).astype(int), 0, h.shape[1] - 2)
        fi, fj = i - i0, j - j0
        y = (h[i0, j0] * (1 - fj) + h[i0, j0 + 1] * fj) * (1 - fi) + (h[i0 + 1, j0] * (1 - fj) + h[i0 + 1, j0 + 1] * fj) * fi
        return np.where(on, y, np.nan)
    return ground


def rel(p, root=ROOT):
    """`p` as a path from `root`, with forward slashes, for a folder that may be a link or junction to another disk
    (a worktree's `data/`): where `p` lies under `root` as written it goes by that, else by where it leads."""
    p, root = Path(p), Path(root)
    for a, b in ((p, root), (p.resolve(), root.resolve())):
        try:
            return a.relative_to(b).as_posix()
        except ValueError:
            pass
    return p.resolve().as_posix()


def sha256(f):
    with open(f, "rb") as h:
        return hashlib.file_digest(h, "sha256").hexdigest()


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--rejects", type=Path, help="also write the rejected candidates here, for 90_preview.py --sites")
    args = ap.parse_args(argv)
    t0 = time.time()

    def step(what, t):
        print(f"  {what} in {time.time() - t:.1f}s", flush=True)

    game = ROOT / "game"
    files = {k: p for k, p in (("manifest", game / "manifest.json"), ("secrets", game / "secrets.json"),
                               ("features", game / "features.json"), ("buses", game / "resorts" / "buses.json"),
                               ("spots", OUT / "street_spots.json"))}
    need = [*files.values(), OUT / "buildings.gpkg", WORK / "osm.gpkg", OUT / "engine" / "heights.exr"]
    gone = [rel(p) for p in need if not p.exists()]
    if gone:
        raise SystemExit("57_street_sites: missing " + ", ".join(gone) + " (tools/link_main_data.sh, or make city)")
    data = {k: json.loads(p.read_text()) for k, p in files.items()}
    m = data["manifest"]
    if not m["courses"]:
        raise SystemExit("57_street_sites: game/manifest.json has no courses: run 51_runs.py first")
    ground = terrain(OUT / "engine" / "heights.exr")
    ex = exporter()
    b, codes = load_buildings(ex, m)
    step(f"{len(b.bid)} building rows, IDs from {'building_id.py' if shared_id else 'the copy here (no building_id.py yet)'}", t0)
    t = time.time()
    streets, roads, sidewalks, zones = load_streets(ex.ROAD_WIDTH)
    zones |= secret_zones(data["secrets"]) | spot_zones(data["spots"]) | feature_zones(data["features"], m["courses"]) \
        | stop_zones(data["buses"]) | course_zones(m["courses"])
    step("streets and zones", t)
    t = time.time()
    glbs = [game / p.replace("res://", "") for p in m["extras"]
            if not re.search(r"bridge|backdrop|lakes|water\.glb|piers\.glb|cherry_trees", p)]
    zones |= landmark_zones(glbs, ground)
    step(f"{len(glbs)} landmark models", t)
    t = time.time()
    got = build(b, streets, roads, zones, ground, m["puget_sound_level"], sidewalks)
    step("sites", t)
    t = time.time()
    code = [p for p in (Path(__file__), *(Path(__file__).with_name(f) for f in ("50_export_engine.py", "building_id.py", "config.py")))
            if p.exists()]
    sources = {rel(p): sha256(p) for p in need + glbs + code}
    step(f"{len(sources)} sources hashed", t)
    t = time.time()
    out = write(got, sources, codes)
    if args.rejects:
        args.rejects.parent.mkdir(parents=True, exist_ok=True)
        args.rejects.write_text(dump(got.rejects))
    step(f"{out.tiles} tiles ({out.written} written, {out.kept} unchanged, {out.removed} removed), {out.bytes / 1e6:.1f} MB", t)
    total = len(got.sites) + len(got.rejects)
    print(f"{total} candidates -> {len(got.sites)} sites ({100 * len(got.sites) / max(total, 1):.0f} %, "
          f"{sum(q['uncertain'] for q in got.sites)} uncertain) and {len(got.roofs)} roofs "
          f"({sum(len(q['cells']) > 1 for q in got.roofs)} across cells)")
    print("rejected: " + ", ".join(f"{k} {v}" for k, v in got.reject_counts.items()))
    print(f"Total runtime: {time.time() - t0:.1f}s")


if __name__ == "__main__":
    sys.exit(main())
