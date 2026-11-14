"""Every named OSM run of each ski area, checked against the ground -> data/resorts/<key>/out/runs.json.

usage: r40_runs.py [baker|stevens|crystal ...]

A run is every downhill piste (piste:type=downhill) sharing a name (piste:name, else name): its ways
are merged, oriented downhill, and chained part to part where one part ends within CHAIN_M of the
next part's top. A named run mapped only as an area gets a line down it: the least-cost path from
its highest to its lowest point inside the area.

Two checks against the ground, because OSM runs are often drawn by hand over imagery:

  Lane. A run is cut through forest, so its line should sit in the open lane the canopy shows:
  cells under 2 m of canopy (r20_lidar.py: Stevens' and Baker's first returns, else the canopy map). Each run's
  offset is the mean distance from its line (every 2 m) to the nearest open cell. Over LANE_M the
  line is snapped: the least-cost path from its top to its bottom through a corridor of CORRIDOR_M
  either side, where forest costs FOREST_COST times open snow. A snapped line still over LANE_M off
  is dropped. Glades (tree skiing by design: names with Trees or Glade, piste:difficulty=freeride)
  are kept as drawn. Every case is logged.

  Slope. Steepness over 30 m along each line, true scale, compared with its trail-map rating:
  greens should have under 10 % of their length steeper than 25°, double blacks a 30 m pitch over
  35°. Runs that miss are listed as outliers; the line stays.

  Rideable. A line that crosses something a skier goes around (a building, a lift tower or a
  terminal post, OSM's own positions; or ground steeper than WALL_DEG, which the rider cannot
  hold: its floor_max_angle is 55 deg) is rerouted on the least-cost path around it through the same
  corridor, forest still costing more than open snow: the whole line on a fresh path from top to bottom,
  or, when that path climbs CLIMB_MORE_M more, only each stretch that crosses one (with SPLICE_M either
  side) replaced by the path between its ends, the rest of the line as drawn. Each metre the path
  climbs on a step steeper than the grade the rider skates (SKATE_DEG) costs CLIMB_COST_M of open snow,
  and STEEP_CLIMB_X times that on ground steeper than STEEP_CLIMB_DEG: ignoring height, the path had
  taken cat tracks such as Crystal's I-405 down hollows and up 32° pitches to get round a few cells of
  road bank. For cliff lines (Stevens' Cowboy Cliffs) the fresh path is the better way down. A course
  built by the path search ends at the bottom of its final climb if that climb rises over END_CLIMB_M
  with a pitch the rider steps up (see build()); a final climb it skates stays.
  A course starts where its line first falls
  down the slope (START_STEP_M over the next 6 m and START_DROP_M over 20 m, heading within
  START_ACROSS_DEG of the fall line, on ground of START_SLOPE_DEG or more; at most START_MAX_M in): the rider can't push off from a
  standstill across a side slope, and a skier skates that bit off the unload ramp anyway. Both are logged per run.

Baker's trail map names runs OSM doesn't (K2). resort_spec.json's trail_map_aliases gives the map's names for an OSM
run where they differ, and traced_runs adds the rest: an OSM way the map's line follows, or a line traced from
the map on the lidar, centred in its open lane (TRACE_M either side, lane_cost). These go through the same checks as OSM's.

Trees whose trunk stands within CLEAR_M of a kept line are cleared (their ids go in runs.json; the
export leaves them out), as Seattle's runs clear the street trees on their line.

Each kept run becomes a course for the game: points every STEP_M on the engine terrain plus LINE_OVER_M
(1 m, as Seattle's courses), from top to bottom.
"""
import json
import math
import re
import sys
import time
import unicodedata
from difflib import SequenceMatcher

import geopandas as gpd
import numpy as np
import shapely
import shapely.ops
from scipy import ndimage
from scipy.sparse import csr_matrix
from scipy.sparse.csgraph import dijkstra
from shapely.geometry import LineString, MultiLineString, Point
from shapely.ops import linemerge, unary_union

from config import ROOT
from resortkit import Grid, lift_lines
from resorts import Resort, keys

STEP_M = 4.0
CHAIN_M = 60.0
LANE_M = 10.0
OPEN_CHM = 2.0
CORRIDOR_M = 60.0
FOREST_COST = 25.0
CLEAR_M = 2.0
GREEN_MAX, GREEN_SHARE = 25.0, 0.10
DOUBLE_MIN = 35.0
MIN_LEN = 60.0
WALL_DEG = 50.0
SPLICE_M = 40.0            # a reroute can replace the line just this far either side of what it crosses
CLIMB_MORE_M = 5.0         # and does, when a fresh path from top to bottom would climb this much more
CLIMB_COST_M = 50.0        # m of open snow a metre climbed costs: rider.gd steps up at most CLIMB_V of height,
                           # the autopilot made 0.18 m/s up I-405's 32° pitch (13 m in 71 s), and it
                           # rides at about 10 m/s: 25 to 55 m
SKATE_DEG = 10.0           # a step up a grade the rider skates costs nothing. Its PUSH_MS2 push, less the glide
                           # (MU_GLIDE) and air drag, holds speed up 9.4-9.6° from just under skate_max, and up 10°
                           # loses 0.065-0.104 m/s² from 0.5 m/s under it, so it still skates 14-30 m of height up
                           # it before slowing to the step-up's 1 m/s (test_contracts.gd), where the longest free
                           # climb on a ski area's line gains 4.3 m and on the city's 5.7 m; from a
                           # standstill it steps up 10° at 1 m/s. Steeper, it steps up the whole rise. 9° (I16)
                           # priced a 9.5° step as stepped up, and laid Highland Park's fall line over a 7.8 m drop
STEEP_CLIMB_DEG = 25.0     # and a metre climbed on ground steeper than this costs STEEP_CLIMB_X times as much: not
STEEP_CLIMB_X = 10.0       # for the time (straight up a plane the rider steps up at CLIMB_V to 41°), but a factor
                           # chosen against a stall. Up a face steeper than asin(CLIMB_V / 0.6 m/s), 41.8°, the
                           # step-up makes good under 0.6 m/s, the ride test's stuck speed, and the autopilot's hop
                           # throws the rider back down (test_contracts.gd). Ground over 25° by its slope over 5 m
                           # holds such faces on the engine's 2 m grid: 1.3-2.4 % of it at 25-30°, 0.1-0.2 %
                           # below 25° (README, "Rideable"). The skis took I-405's 32° pitch at 0.18 m/s and the
                           # snowboard stalled on it
OBSTACLE_CLEAR = 2.0       # m kept from a building or a tower
TERMINAL_W = 9.0           # m between a terminal's posts (r50_export.py)
START_DROP_M, START_STEP_M, START_MAX_M = 1.0, 0.6, 60.0   # over the next 20 m, the next 6 m; at most this far in
END_CLIMB_M = 2.0          # a path-built course ends at the bottom of a final climb higher than this (see build)
START_ACROSS_DEG = 50.0    # and heading at most this far off the fall line
START_SLOPE_DEG = 6.0      # on ground at least this steep (not a flat summit)
TRACE_M = 20.0             # a traced line is centred in its lane this far either side of the tracing
LANE_EDGE_M = 5.0          # and costs more this close to the canopy, so the path keeps to the lane's middle
HANGING = {"roof", "carport"}   # slabs overhead (r50_export.py); a rider passes under
# The game's numbers the lines assume, each a copy of the game's own that tools/check_copies.py holds to it (task I10),
# so that a change on either side fails the gate's tools step until the other follows.
LINE_OVER_M = 1.0          # course.gd's LINE_OVER_M: a course's points sit this far over the snow
CLIMB_V = 0.4              # rider.gd's CLIMB_V, m/s: the most height a step up gains a second (CLIMB_COST_M)
PUSH_MS2 = 2.0             # the riding profiles' skate, m/s²: the push below skate_max (SKATE_DEG)
MU_GLIDE = 0.035           # the riding profiles' mu_glide: the glide's 2° (SKATE_DEG)
SPEC = json.loads((ROOT / "pipeline" / "resort_spec.json").read_text())
OSM_RATING = {"novice": "green", "easy": "green", "intermediate": "blue", "advanced": "black", "expert": "double",
              "freeride": "double", "extreme": "double"}


def norm(name):
    s = unicodedata.normalize("NFKD", name).encode("ascii", "ignore").decode().lower()
    s = s.replace("’", "'").replace("'s", "s").replace("&", "and")
    s = re.sub(r"\b(the|run|trail)\b", " ", s)
    return re.sub(r"[^a-z0-9]+", "", s)


def match(name, names):
    """The trail-map name an OSM name stands for (exact after normalising, else the closest at >= 0.85)."""
    n = norm(name)
    best, score = None, 0.0
    for m in names:
        s = 1.0 if norm(m) == n else SequenceMatcher(None, n, norm(m)).ratio()
        if s > score:
            best, score = m, s
    return (best, round(score, 2)) if score >= 0.85 else (None, round(score, 2))


def lines_of(g):
    if g is None or g.is_empty:
        return []
    if isinstance(g, LineString):
        return [g]
    if isinstance(g, MultiLineString):
        return list(g.geoms)
    return [x for x in getattr(g, "geoms", []) if isinstance(x, LineString)]


def downhill(line, grid):
    z = grid.sample(grid.dem, *np.asarray(line.coords)[[0, -1], :2].T)
    return line if z[0] >= z[1] else LineString(line.coords[::-1])


def chain(parts, grid):
    """Parts oriented downhill, chained top to bottom where one ends within CHAIN_M of the next one's top.
    -> (line, parts left over)."""
    parts = [downhill(p, grid) for p in parts if p.length > 1.0]
    if not parts:
        return None, []
    top = lambda p: float(grid.sample(grid.dem, *np.asarray(p.coords[0])[:2]))  # noqa: E731
    parts.sort(key=top, reverse=True)
    line = list(parts.pop(0).coords)
    while parts:
        end = Point(line[-1])
        d = [Point(p.coords[0]).distance(end) for p in parts]
        k = int(np.argmin(d))
        if d[k] > CHAIN_M:
            break
        line += list(parts.pop(k).coords)
    return LineString(line), parts


def resample(line, step):
    n = max(int(np.ceil(line.length / step)), 1)
    pts = shapely.line_interpolate_point(line, np.linspace(0, line.length, n + 1))
    return shapely.get_coordinates(pts)


def lane_offset(xy, dist_open, grid):
    return grid.sample(dist_open, xy[:, 0], xy[:, 1], order=0)


def least_cost(grid, cost_fn, a, b, area):
    """Least-cost path from point a to b (east, north) over the 1 m cells inside `area` -> LineString or None.
    A step to a neighbouring cell costs its length times the mean of the two cells' costs, plus CLIMB_COST_M
    for each metre it climbs (on the ground smoothed over 3 m) if it climbs steeper than SKATE_DEG,
    STEEP_CLIMB_X times that where the ground is steeper than STEEP_CLIMB_DEG (its slope over 5 m, whichever
    way the step goes, so a zigzag up a steep face pays it too). The path is directed: down is cheaper than
    up. A step climbing under SKATE_DEG is free on any ground, so a path could gain height along a steep face
    just under it, which skis and the board ride but the snowskate, whose edges hold 19°, slides off; README,
    "Rideable", says how much the lines gain that way."""
    x0, y0, x1, y1 = [int(v) for v in area.bounds]
    x0, y0 = max(x0, grid.x0), max(y0, grid.y0)
    x1, y1 = min(x1 + 1, grid.x1), min(y1 + 1, grid.y1)
    r0, r1 = grid.y1 - y1, grid.y1 - y0
    c0, c1 = x0 - grid.x0, x1 - grid.x0
    from rasterio.features import rasterize
    from rasterio.transform import from_origin
    inside = rasterize([(area, 1)], out_shape=(r1 - r0, c1 - c0), transform=from_origin(x0, y1, 1, 1)) > 0
    cost = np.where(inside, cost_fn(slice(r0, r1), slice(c0, c1)), np.inf)
    ia = (int(y1 - a[1]), int(a[0] - x0))
    ib = (int(y1 - b[1]), int(b[0] - x0))
    for i, j in (ia, ib):
        if not (0 <= i < cost.shape[0] and 0 <= j < cost.shape[1]) or not np.isfinite(cost[i, j]):
            return None
    dem = grid.dem[r0:r1, c0:c1].astype(np.float64)
    z = ndimage.uniform_filter(dem, 3, mode="nearest")
    gy, gx = np.gradient(ndimage.uniform_filter(dem, 5, mode="nearest"))
    steep = np.hypot(gx, gy) > math.tan(math.radians(STEEP_CLIMB_DEG))
    R, C = cost.shape
    ok = np.isfinite(cost)
    idx = np.arange(R * C).reshape(R, C)
    src, dst, w = [], [], []
    for dr, dc in ((-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)):
        A = (slice(max(0, -dr), R - max(0, dr)), slice(max(0, -dc), C - max(0, dc)))
        B = (slice(max(0, dr), R - max(0, -dr)), slice(max(0, dc), C - max(0, -dc)))
        length = math.hypot(dr, dc)
        rise = z[B] - z[A]
        climb = np.where(rise > length * math.tan(math.radians(SKATE_DEG)), rise, 0.0)
        m = ok[A] & ok[B]
        step = length * 0.5 * (cost[A] + cost[B]) + \
            CLIMB_COST_M * climb * np.where(steep[A] | steep[B], STEEP_CLIMB_X, 1.0)
        src.append(idx[A][m])
        dst.append(idx[B][m])
        w.append(step[m])
    g = csr_matrix((np.concatenate(w), (np.concatenate(src), np.concatenate(dst))), shape=(R * C, R * C))
    start, end = ia[0] * C + ia[1], ib[0] * C + ib[1]
    dist, pred = dijkstra(g, directed=True, indices=start, return_predecessors=True)
    if not np.isfinite(dist[end]):      # the corridor has no way through
        return None
    path = [end]
    while path[-1] != start:
        path.append(pred[path[-1]])
    rr, cc = np.divmod(np.asarray(path[::-1]), C)
    if len(rr) < 2:
        return None
    return LineString(np.column_stack([x0 + cc + 0.5, y1 - rr - 0.5])).simplify(1.0)


def ascent(line, grid):
    """Metres the line climbs from its top to its bottom: the rises between points every STEP_M on the engine
    ground."""
    xy = resample(downhill(line, grid), STEP_M)
    z = grid.sample_verts(grid.verts, xy[:, 0], xy[:, 1])
    return float(np.clip(np.diff(z), 0, None).sum())


def splice(xy1, hit, route):
    """The line (points every 1 m) with each stretch that crosses an obstacle, widened by SPLICE_M either side
    and joined to the next when closer than that, replaced by route(stretch), a path between its ends ->
    (LineString, metres of the drawn line replaced), or (None, 0) when a stretch has no way round."""
    groups = []
    for k in np.flatnonzero(hit):
        if groups and k - groups[-1][1] <= 2 * SPLICE_M:
            groups[-1][1] = k
        else:
            groups.append([k, k])
    out, last, n, replaced = [], 0, len(xy1), 0
    for g0, g1 in groups:
        a, b = max(g0 - int(SPLICE_M), last), min(g1 + int(SPLICE_M), n - 1)
        path = route(xy1[a:b + 1])
        if path is None:
            return None, 0
        out += [xy1[last:a], np.asarray(path.coords)]
        replaced += b - a
        last = b + 1
    out.append(xy1[last:])
    return LineString(np.vstack([o for o in out if len(o)])), replaced


def slope_profile(xy, grid, window=30.0):
    """Steepness (deg) over `window` m along the line at each 2 m sample, true scale."""
    z = grid.sample(grid.dem, xy[:, 0], xy[:, 1])
    s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(xy, axis=0).T))])
    k = max(int(round(window / 2.0)), 1)
    if len(s) <= k:
        return z, s, np.degrees(np.arctan2(abs(z[0] - z[-1]), max(s[-1], 1.0))) * np.ones(1)
    dz = np.abs(z[k:] - z[:-k])
    ds = s[k:] - s[:-k]
    return z, s, np.degrees(np.arctan2(dz, ds))


def is_glade(name, rating):
    return bool(re.search(r"\b(trees|glades?|forest)\b", name, re.I)) or rating == "freeride"


OBSTACLE_KINDS = {"building": 1, "lift": 2, "steep": 3}


def obstacles(r, grid):
    """1 m masks of what a run goes around: (blocked, kind code per OBSTACLE_KINDS). Buildings (not
    the roofs on posts) and lift towers and terminal posts, OBSTACLE_CLEAR m out; ground steeper than
    WALL_DEG on the engine's 2 m grid."""
    from rasterio.features import rasterize
    from rasterio.transform import from_origin
    shape = grid.dem.shape
    tr = from_origin(grid.x0, grid.y1, 1, 1)
    what = np.zeros(shape, np.uint8)
    gy, gx_ = np.gradient(grid.verts, 2.0)
    steep_v = np.degrees(np.arctan(np.hypot(gx_, gy))) > WALL_DEG
    i = np.minimum((np.arange(shape[0]) + 0.5) / 2.0, steep_v.shape[0] - 1).round().astype(int)
    j = np.minimum((np.arange(shape[1]) + 0.5) / 2.0, steep_v.shape[1] - 1).round().astype(int)
    what[steep_v[i][:, j]] = OBSTACLE_KINDS["steep"]
    b = gpd.read_file(r.work / "osm.gpkg", layer="buildings")
    b = b[~b.building.isin(HANGING)]
    geoms = [(g.buffer(OBSTACLE_CLEAR), OBSTACLE_KINDS["building"]) for g in b.geometry if g is not None]
    if (r.out / "lodge_models.json").exists():      # a lodge modelled from its lidar stands where the roof does (r48_lodges.py)
        geoms += [(shapely.Polygon(m["outline"]).buffer(OBSTACLE_CLEAR), OBSTACLE_KINDS["building"])
                  for m in json.loads((r.out / "lodge_models.json").read_text()).values()]
    for _, _, line, s_towers, _ in lift_lines(r, grid):
        pts = shapely.get_coordinates(shapely.line_interpolate_point(line, s_towers)) if len(s_towers) else []
        geoms += [(Point(q).buffer(0.5 + OBSTACLE_CLEAR), OBSTACLE_KINDS["lift"]) for q in pts]
        xy = np.asarray(line.coords)
        for end, other in ((xy[0], xy[1]), (xy[-1], xy[-2])):
            d = (end - other) / np.linalg.norm(end - other)
            side = np.array([-d[1], d[0]])
            geoms += [(Point(end + side * sgn * TERMINAL_W / 2).buffer(0.3 + OBSTACLE_CLEAR), OBSTACLE_KINDS["lift"])
                      for sgn in (-1, 1)]
    if geoms:
        m = rasterize(geoms, out_shape=shape, transform=tr, dtype="uint8")
        what = np.where(m > 0, m, what)
    return what > 0, what


def build(r):
    t0 = time.time()
    grid = Grid(r)
    spec = SPEC[r.key]
    official = list(spec["runs"])
    open_ = grid.chm < OPEN_CHM
    dist_open = ndimage.distance_transform_edt(~open_).astype(np.float32)
    pist = gpd.read_file(r.work / "osm.gpkg", layer="pistes")
    pist = pist[pist["piste:type"] == "downhill"].copy()
    pist["nm"] = pist["piste:name"].fillna(pist["name"])
    try:
        areas = gpd.read_file(r.work / "osm.gpkg", layer="piste_areas")
        areas = areas[areas["piste:type"] == "downhill"].copy()
        areas["nm"] = areas["piste:name"].fillna(areas["name"])
    except ValueError:
        areas = gpd.GeoDataFrame(columns=["nm", "geometry"], geometry="geometry", crs=pist.crs)
    t = np.load(r.out / "trees.npz")
    tree_xy = np.column_stack([t["e"], t["n"]])
    tree_tree = shapely.STRtree(shapely.points(tree_xy)) if len(tree_xy) else None

    def forest_cost(rs, cs):
        return np.where(open_[rs, cs], 1.0, FOREST_COST)

    blocked, what = obstacles(r, grid)
    free_idx = ndimage.distance_transform_edt(blocked, return_distances=False, return_indices=True)

    def clear_cost(rs, cs):
        return np.where(blocked[rs, cs], np.inf, forest_cost(rs, cs))

    def free_point(p):
        """The nearest cell centre outside every obstacle."""
        i, j = [int(v) for v in grid.cell(p[0], p[1])]
        i = min(max(i, 0), blocked.shape[0] - 1)
        j = min(max(j, 0), blocked.shape[1] - 1)
        fi, fj = free_idx[0][i, j], free_idx[1][i, j]
        return np.array([grid.x0 + fj + 0.5, grid.y1 - fi - 0.5])

    def lane_cost(rs, cs):
        edge = np.clip(1.0 - dist_forest[rs, cs] / LANE_EDGE_M, 0.0, 1.0)
        return np.where(blocked[rs, cs], np.inf, np.where(open_[rs, cs], 1.0 + 3.0 * edge, FOREST_COST))

    dist_forest = ndimage.distance_transform_edt(open_).astype(np.float32)
    runs, log, cleared = [], [], set()
    named = pist[pist.nm.notna()]
    unnamed = int(pist.nm.isna().sum())
    for name, grp in named.groupby("nm"):
        ratings = grp["piste:difficulty"].dropna().map(OSM_RATING).dropna()
        osm_rating = ratings.mode().iloc[0] if len(ratings) else None
        parts = [l for g in grp.geometry for l in lines_of(g)]
        u = unary_union(parts) if parts else None
        merged = linemerge(u) if isinstance(u, MultiLineString) else u
        line, left = chain(lines_of(merged), grid)
        rec = {"name": name, "osm_ids": [f"{a}/{b}" for a, b in zip(grp.osm_type, grp.osm_id)], "osm_rating": osm_rating,
               "parts_left_unchained": len(left)}
        if line is None or line.length < MIN_LEN:
            rec.update(action="dropped", reason=f"too short ({0 if line is None else line.length:.0f} m)")
            log.append(rec)
            continue
        if not grid.inside(*np.asarray(line.coords)[:, :2].T, margin=4.0).all():
            line = line.intersection(shapely.box(grid.x0 + 4, grid.y0 + 4, grid.x1 - 4, grid.y1 - 4))
            line = max(lines_of(line), key=lambda l: l.length) if lines_of(line) else None
            rec["clipped_to_map"] = True
            if line is None or line.length < MIN_LEN:
                rec.update(action="dropped", reason="outside the map")
                log.append(rec)
                continue
            line = downhill(line, grid)
        runs.append((name, line, rec))
    # Named runs mapped only as areas: a line down the area.
    have = {n for n, _, _ in runs}
    for name, grp in areas[areas.nm.notna()].groupby("nm"):
        if name in have:
            continue
        poly = unary_union(list(grp.geometry)).buffer(0)
        xy = np.asarray(poly.exterior.coords if poly.geom_type == "Polygon" else
                        max(poly.geoms, key=lambda p: p.area).exterior.coords)
        z = grid.sample(grid.dem, xy[:, 0], xy[:, 1])
        a, b = xy[int(np.argmax(z))], xy[int(np.argmin(z))]
        inner = poly.buffer(-2.0)
        a = np.asarray(inner.exterior.interpolate(inner.exterior.project(Point(a))).coords[0]) if not inner.is_empty and inner.geom_type == "Polygon" else a
        b = np.asarray(inner.exterior.interpolate(inner.exterior.project(Point(b))).coords[0]) if not inner.is_empty and inner.geom_type == "Polygon" else b
        line = least_cost(grid, lambda rs, cs: np.ones((rs.stop - rs.start, cs.stop - cs.start)), a, b, poly.buffer(1.0))
        ratings = grp["piste:difficulty"].dropna().map(OSM_RATING).dropna()
        rec = {"name": name, "osm_ids": [f"{a_}/{b_}" for a_, b_ in zip(grp.osm_type, grp.osm_id)],
               "osm_rating": ratings.mode().iloc[0] if len(ratings) else None, "from_area": True}
        if line is None or line.length < MIN_LEN:
            rec.update(action="dropped", reason="area too small for a line")
            log.append(rec)
            continue
        runs.append((name, downhill(line, grid), rec))

    # Trail-map runs OSM has no name for (resort_spec.json).
    traced = {k: v for k, v in spec.get("traced_runs", {}).items() if not k.startswith("_")}
    for name, t in traced.items():
        rec = {"name": name, "osm_ids": [f"way/{w}" for w in t.get("osm_way", [])], "osm_rating": None,
               "traced": "osm way" if "osm_way" in t else "trail map", "why": t["why"], "parts_left_unchained": 0}
        if "osm_way" in t:
            ways = pist[pist.osm_id.isin(t["osm_way"])]
            line, _ = chain([l for g in ways.geometry for l in lines_of(g)], grid)
            if "clip_m" in t:
                line = shapely.ops.substring(line, 0, t["clip_m"])
        else:
            drawn = LineString(t["line"])
            line = least_cost(grid, lane_cost, free_point(drawn.coords[0]), free_point(drawn.coords[-1]), drawn.buffer(TRACE_M))
            rec["traced_shift_m"] = round(float(np.mean([line.distance(Point(q)) for q in resample(drawn, 10.0)])), 1)
        runs.append((name, downhill(line, grid), rec))

    aliases = {k: v for k, v in spec.get("trail_map_aliases", {}).items() if not k.startswith("_")}
    out = []
    for name, line, rec in runs:
        xy = resample(line, 2.0)
        off = lane_offset(xy, dist_open, grid)
        rec["lane_offset_m"] = round(float(off.mean()), 1)
        if name in aliases:
            mapname, score = aliases[name][0], 1.0
            rec["trail_map_names"] = aliases[name]
        else:
            mapname, score = match(name, official)
            rec["trail_map_names"] = [mapname] if mapname else []
        rating = spec["runs"].get(mapname) if mapname else None
        rec.update(trail_map_name=mapname, match_score=score, rating=rating or rec["osm_rating"])
        glade = is_glade(name, rec["osm_rating"]) or (mapname is not None and is_glade(mapname, None))
        rec["glade"] = glade
        if rec.get("traced") == "trail map":
            rec["action"] = "traced"
        elif glade or off.mean() <= LANE_M:
            rec["action"] = "kept"
        else:
            corridor = line.buffer(CORRIDOR_M)
            snapped = least_cost(grid, forest_cost, xy[0], xy[-1], corridor)
            if snapped is None:
                rec.update(action="dropped", reason="no path through the corridor")
                log.append(rec)
                continue
            xy2 = resample(snapped, 2.0)
            off2 = lane_offset(xy2, dist_open, grid)
            rec["snapped_lane_offset_m"] = round(float(off2.mean()), 1)
            rec["snap_shift_m"] = round(float(np.mean([snapped.distance(Point(p)) for p in xy[::5]])), 1)
            if off2.mean() > LANE_M:
                rec.update(action="dropped", reason=f"still {off2.mean():.1f} m from the open lane after snapping")
                log.append(rec)
                continue
            rec["action"] = "snapped"
            line, xy = snapped, xy2
        # Rideable: around buildings, towers and walls.
        xy1 = resample(line, 1.0)
        hit = grid.sample(blocked.astype(np.float32), xy1[:, 0], xy1[:, 1], order=0) > 0.5
        if hit.any():
            kinds = grid.sample(what.astype(np.float32), xy1[hit, 0], xy1[hit, 1], order=0).astype(int)
            rec["crossed"] = {k: int((kinds == v).sum()) for k, v in OBSTACLE_KINDS.items() if (kinds == v).any()}
            def route(st):      # round one stretch, inside its own corridor
                return least_cost(grid, clear_cost, free_point(st[0]), free_point(st[-1]),
                                  LineString(st).buffer(CORRIDOR_M))

            # Two ways round: the whole line on a fresh path, or the stretches only, which are kept instead
            # when the fresh path climbs CLIMB_MORE_M more (climbs are what stop the rider).
            spliced, replaced = splice(xy1, hit, route)
            whole = least_cost(grid, clear_cost, free_point(xy1[0]), free_point(xy1[-1]), line.buffer(CORRIDOR_M))
            cands = {k: v for k, v in (("stretches", spliced), ("whole line", whole)) if v is not None}
            around = None
            if cands:
                climb = {k: ascent(v, grid) for k, v in cands.items()}
                more = climb.get("whole line", np.inf) - climb.get("stretches", np.inf)
                pick = "stretches" if "stretches" in climb and not more <= CLIMB_MORE_M else "whole line"
                around = cands[pick]
                rec["reroute"] = pick
                rec["reroute_climb_m"] = {k: round(v, 1) for k, v in climb.items()}
                if pick == "stretches":
                    rec["rerouted_stretch_m"] = int(replaced)
            if around is None:
                rec["reroute"] = "no way around inside the corridor; kept as drawn"
            else:
                rec["reroute_shift_m"] = round(float(np.mean([around.distance(Point(q)) for q in xy1[::10]])), 1)
                rec["action"] = "rerouted" if rec["action"] == "kept" else rec["action"] + "+rerouted"
                line = downhill(around, grid)
                xy = resample(line, 2.0)
        # The course starts where the line first falls, down the slope rather than across it.
        zz = grid.sample(grid.dem, xy[:, 0], xy[:, 1])
        gn, ge = np.gradient(grid.verts, 2.0)        # rows run south: d/dn = -gn
        fall = np.column_stack([-grid.sample_verts(ge, xy[:, 0], xy[:, 1]), grid.sample_verts(gn, xy[:, 0], xy[:, 1])])
        d = np.gradient(xy, axis=0)
        d /= np.linalg.norm(d, axis=1, keepdims=True) + 1e-9
        ground_deg = np.degrees(np.arctan(np.linalg.norm(fall, axis=1)))
        across = np.degrees(np.arccos(np.clip((fall * d).sum(1) / (np.linalg.norm(fall, axis=1) + 1e-9), -1, 1)))
        falls = [i for i in range(len(zz) - 10) if zz[i] - zz[i + 3] >= START_STEP_M and zz[i] - zz[i + 10] >= START_DROP_M
                 and across[i] <= START_ACROSS_DEG and ground_deg[i] >= START_SLOPE_DEG]
        if falls and 0 < falls[0] * 2.0 <= START_MAX_M:
            rec["start_trimmed_m"] = falls[0] * 2.0
            line = shapely.ops.substring(line, falls[0] * 2.0, line.length)
            xy = resample(line, 2.0)
        # A path search keeps the end the line was drawn with, which can be up a bank from where the
        # path bottoms out (Cowboy Cliffs' way round dips 11 m below it, outside its area, and stalled
        # on the 32° bank back up). Such a course ends at the bottom of its final climb when that climb
        # rises over END_CLIMB_M and has a pitch the rider steps up, steeper than STEEP_CLIMB_DEG over
        # 4 m of the engine ground; a final climb it skates stays.
        if rec["action"] != "kept" or rec.get("from_area"):
            zz = grid.sample_verts(grid.verts, xy[:, 0], xy[:, 1])
            low = len(zz) - 1
            while low > 0 and zz[low - 1] <= zz[low] + 0.3:
                low -= 1
            pitch = np.degrees(np.arctan(np.max(zz[low + 2:] - zz[low:-2], initial=0.0) / 4.0))
            if zz[-1] - zz[low] > END_CLIMB_M and pitch > STEEP_CLIMB_DEG and low >= 10:
                rec["end_trimmed_m"] = round(float(line.length - low * 2.0), 1)
                rec["end_climb"] = {"m": round(float(zz[-1] - zz[low]), 1), "steepest_4m_deg": round(float(pitch), 1)}
                line = shapely.ops.substring(line, 0, low * 2.0)
                xy = resample(line, 2.0)
        z, s, slope = slope_profile(xy, grid)
        rec["length_m"] = round(float(s[-1]), 1)
        rec["drop_m"] = round(float(z[0] - z[-1]), 1)
        rec["slope_mean_deg"] = round(float(np.degrees(np.arctan2(max(z[0] - z[-1], 0), s[-1]))), 1)
        rec["steepest_30m_deg"] = round(float(slope.max()), 1)
        rec["share_over_25deg"] = round(float((slope > GREEN_MAX).mean()), 3)
        if rec["rating"] == "green" and rec["share_over_25deg"] >= GREEN_SHARE:
            rec["slope_outlier"] = f"green with {rec['share_over_25deg'] * 100:.0f}% of its length over {GREEN_MAX:.0f} deg"
        elif rec["rating"] == "double" and rec["steepest_30m_deg"] <= DOUBLE_MIN:
            rec["slope_outlier"] = f"double black whose steepest 30 m is {rec['steepest_30m_deg']} deg"
        if hasattr(grid, "source"):
            src = grid.sample(grid.source, xy[:, 0], xy[:, 1], order=0).astype(int)
            rec["ground_from_lidar_share"] = round(float(np.isin(src, (1, 4)).mean()), 3)
            rec["ground_from_1m_lidar_share"] = round(float((src == 1).mean()), 3)
        if tree_tree is not None:
            hit = tree_tree.query(line, predicate="dwithin", distance=CLEAR_M)
            rec["trees_cleared"] = int(len(hit))
            cleared.update(int(i) for i in hit)
        pts = resample(line, STEP_M)
        y = grid.ground(pts[:, 0], pts[:, 1]) + LINE_OVER_M
        rec["points_utm"] = [[round(float(e), 2), round(float(n), 2), round(float(h), 2)] for (e, n), h in zip(pts, y)]
        out.append(rec)
        log.append({k: v for k, v in rec.items() if k != "points_utm"})
    out.sort(key=lambda d: (["green", "blue", "black", "double", None].index(d["rating"])
                            if d["rating"] in ("green", "blue", "black", "double") else 4, d["name"]))
    acts = [d["action"] for d in log]
    rep = {"runs": out, "log": log, "cleared_tree_ids": sorted(cleared), "unnamed_downhill_ways": unnamed,
           "counts": {a: acts.count(a) for a in sorted(set(acts))},
           "seconds": round(time.time() - t0, 1)}
    (r.out / "runs.json").write_text(json.dumps(rep))
    print(f"{r.key}: {len(out)} runs ({rep['counts']}), {unnamed} unnamed ways skipped, "
          f"{len(cleared)} trees cleared, {rep['seconds']}s", flush=True)
    for d in log:
        if d["action"] != "kept" or d.get("slope_outlier"):
            print(f"  {d['name']:28s} {d['action']:8s} lane {d.get('lane_offset_m', '-')}"
                  f"{' -> ' + str(d['snapped_lane_offset_m']) if 'snapped_lane_offset_m' in d else ''}"
                  f" {d.get('reason', '')} {d.get('slope_outlier', '')}", flush=True)


def main():
    for key in keys(sys.argv[1:]):
        build(Resort(key))


if __name__ == "__main__":
    main()
