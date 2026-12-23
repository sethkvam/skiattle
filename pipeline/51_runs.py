"""Hand-picked runs -> game/manifest.json "courses" (after 50_export_engine.py).

The fall-line courses (40_courses.py) start on summits and follow the steepest
descent, so none passes downtown, the waterfront or the landmark models. These
runs are picked by hand: each is a list of waypoints, street intersections or
points, and the route between them is the shortest path on the OSM street and
footpath graph (streets, footways, steps, plazas; not indoor corridors), weighted
against climbing, or a straight line where the run crosses a terrace, follows a
model's deck or runs along a beach.

Each point's height is the surface a skier would be on in the engine: a ray cast
down from 2.2 m above the previous point onto the terrain, bridge and pier decks,
building tiles, every landmark model and Colman Pool's water. So the run rides the Overlook Walk's
deck and MarketFront's terrace and passes under signs and skybridges. A wall in
the way is a step up of more than 1.5 m between points 2 m apart, or anything a
level ray 1 m above the snow hits before the next point.

Trees whose trunks stand on a run's line (street trees on a footway's centreline,
mostly), and small conifers whose drawn crown the line passes under, are cleared from the
exported tree and trunk-collision tiles, and the bough tiles are written from what stands.

Each run's line, with where it rides the bare ground, goes to data/out/run_lines.json:
50_export_engine.groom() levels the ground across the lines where they cross slopes,
so the export runs again after this, and this after it. The stretches over water a
rider skims (Colman Pool) are each run's "skim_m", in the arc length the game
measures along the exported points.

The fall lines (40_courses.py's traces) are laid here too, on the engine's ground: see FALL_LINES.

usage: 51_runs.py                (rewrites the courses in game/manifest.json: the fall lines and the hand-picked runs)
       51_runs.py --fall-lines   (only the fall lines, on the ground and trees on disk; the hand-picked runs stay)
"""
import json
import math
import sys
import time

import cv2
import geopandas as gpd
import networkx as nx
import numpy as np
import open3d as o3d
import rasterio
import shapely
import trimesh
from scipy import ndimage
from scipy.sparse import csr_matrix
from scipy.sparse.csgraph import dijkstra
from shapely.geometry import LineString, Point

import boughs
from config import CRS, ORIGIN_E, ORIGIN_N, OUT, ROOT, WORK, true_z
from meshkit import gx, gz

GAME = ROOT / "game"
STEP = 2.0
HEAD = 2.2          # m above the last point a ray starts (a skier's height): steps up are ridden, roofs overhead are not
WALL = 1.5          # a rise bigger than this between neighbouring points is a wall in the way
CLIMB_COST = 30.0   # m of route a metre of climb costs when routing
CLEAR = 0.6         # m a run keeps from a trunk; trees closer are cleared
# The game's numbers the runs assume, each a copy of the game's own that tools/check_copies.py holds to it (task I10), so
# that a change on either side fails the gate's tools step until the other follows. START_M below is one too.
LINE_OVER_M = 1.0   # course.gd's LINE_OVER_M: a course's points sit this far over the snow
EFH_CLEAN = 1.5     # rider.gd's EFH_CLEAN, m: the hardest landing ridden away clean
EFH_CRASH = 3.0     # rider.gd's EFH_CRASH, m: past it a landing is a crash
CLIMB_V = 0.4       # rider.gd's CLIMB_V, m/s: the most height a step up gains a second
ROUTABLE = {"primary", "secondary", "tertiary", "residential", "unclassified", "living_street", "service",
            "pedestrian", "footway", "path", "steps", "cycleway", "primary_link", "secondary_link"}

# Waypoints: ("x", street a, street b) is their intersection; ("pt", e, n) a point reached along the street graph;
# ("line", e, n) a point reached in a straight line from the previous one.
# The Overlook Walk's points are its deck's guide line in market.walk_profile (entered clear of its
# rails), ending on the Ocean Pavilion's roof, then the Salish Steps.
# "start_m" starts the run that far along its routed line, where the street node nearest a start lies under a
# building, so the run starts on the snow. A whole number of metres: the autopilot reads the snow every 0.5 m of
# the line from its start, so the readings past the new start fall where they fell, and its plan stays (start_at).
# "grade" names stretches ((e, n), (e, n)) of the line whose ground 50_export_engine.groom() grades straight between
# the two ends, where the lidar shows a steady street or path that the engine's ground has stepped: James Street, where
# the DEM's gap fill stepped it, the Interlaken ravine, where groom's levelling across the line ended in a shelf, and
# 7th Avenue West's sidewalk on Kinnear Park's run, where the 2 m grid averaged the bank beside it into a hollow.
# A grade that comes down to a terrace ends where the line flattens onto it, not where groom's levelled band begins: on
# the ravine, 511 m against about 508 m. Its last pitch stopped 2 m short of the terrace, and the riders flew off the
# ledge that left inside the bend (task R8).
WALK = [(549379.0, 5273087.0), (549384.0, 5273064.0), (549397.0, 5273038.0), (549411.0, 5273012.0),
        (549398.0, 5272998.0), (549379.0, 5273001.0), (549356.0, 5273000.0), (549338.0, 5272993.0),
        (549318.0, 5272986.0)]
RUNS = {
    "First Hill to Smith Tower": {
        "about": "Down James Street from First Hill, past Smith Tower on Second Avenue, to Pioneer Square",
        "via": [("x", "James Street", "Broadway"), ("x", "James Street", "2nd Avenue"),
                ("x", "Yesler Way", "2nd Avenue"), ("x", "Yesler Way", "1st Avenue")],
        "grade": [((550568.3, 5272564.7), (550515.9, 5272531.3))]},                  # under I-5's decks
    "Pike Street to the piers": {
        "about": "Down Pike Street from Capitol Hill to the Market, under the PUBLIC MARKET sign, along Pike Place, "
                 "through the North Arcade, over the Desimone Bridge and across MarketFront's plaza, then down "
                 "the Overlook Walk and the Salish Steps to the waterfront",
        "via": [("x", "East Pike Street", "Broadway"), ("x", "Pike Street", "1st Avenue"),
                ("x", "Pike Place", "Pike Street"), ("pt", 549449.0, 5273118.0),         # along Pike Place
                ("line", 549430.0, 5273122.0), ("line", 549362.0, 5273122.0),         # arcade, bridge, plaza
                ("line", 549362.0, 5273110.0), ("line", 549374.0, 5273096.0)]        # MarketFront's terraces
        + [("line", e, n) for e, n in WALK]},
    "Queen Anne to the Needle": {
        "about": "From Kerry Park down Queen Anne Avenue (the Counterbalance) and Warren Avenue into Seattle "
                 "Center, past the International Fountain to MoPOP at the foot of the Space Needle (the Needle and "
                 "the Science Center stand on a rise the run would have to climb)",
        "via": [("pt", 548074.0, 5275343.0), ("x", "West Highland Drive", "2nd Avenue West"),
                ("x", "Queen Anne Avenue North", "West Highland Drive"), ("x", "Queen Anne Avenue North", "Mercer Street"),
                ("pt", 548530.0, 5274776.0), ("pt", 548530.0, 5274640.0), ("pt", 548640.0, 5274628.0),
                ("line", 548690.0, 5274585.0), ("pt", 548915.0, 5274470.0)]},
    "Beacon Hill to the stadiums": {
        "about": "From the north end of the Jose Rizal Bridge, beside Dr. Jose Rizal Park, down the South Lane "
                 "Street steps and Dearborn Street to Royal Brougham Way between T-Mobile Park and Lumen Field, then "
                 "along Lumen Field and Pioneer Square's south edge on King Street to King Street Station, with "
                 "Union Station beyond",
        "via": [("pt", 551326.0, 5271705.0), ("pt", 551174.0, 5271651.0),
                ("x", "South Royal Brougham Way", "Airport Way South"),
                ("pt", 550470.0, 5271217.0), ("line", 550250.0, 5271210.0),
                ("x", "South Royal Brougham Way", "Occidental Avenue South"), ("x", "Occidental Avenue South", "South King Street"),
                ("line", 550326.0, 5271872.0)]},
    "Phinney Ridge to Gas Works": {
        "about": "From Phinney Ridge down Linden Avenue to the Fremont Troll, under the Aurora Bridge and along the "
                 "Ship Canal to Gas Works Park",
        "via": [("x", "Phinney Avenue North", "North 50th Street"), ("x", "Linden Avenue North", "North 50th Street"),
                ("pt", 548916.0, 5277739.0), ("x", "North 36th Street", "Troll Avenue North"),
                ("x", "Troll Avenue North", "North 34th Street"), ("line", 549205.0, 5277479.0),
                ("line", 549357.0, 5277446.0), ("pt", 549935.0, 5277144.0)]},
    "Red Square to Husky Stadium": {
        "about": "UW: from the Quad's cherry trees through Red Square and down Rainier Vista, then along Husky "
                 "Stadium's west side to the light rail station in front of it (the plaza south of the station "
                 "climbs again)",
        "via": [("pt", 552030.0, 5278510.0), ("pt", 552016.0, 5278449.0), ("pt", 551872.0, 5278284.0),
                ("pt", 551979.0, 5278056.0), ("pt", 552086.0, 5277835.0), ("pt", 552300.0, 5277560.0)],
        "start_m": 13.0},                                                            # off Raitt Hall's eave and its bank
    "Volunteer Park to Lake Union": {
        "about": "From the Volunteer Park Water Tower out onto East Prospect Street, north along 10th Avenue East "
                 "and over its bridge at Roanoke Park, then down Roanoke Street over I-5 to Lake Union at the "
                 "Roanoke Street Mini Park (the Blaine Street stairs, further south, are too steep to ski at the "
                 "map's exaggeration)",
        "via": [("pt", 551460.0, 5275296.0), ("x", "East Prospect Street", "10th Avenue East"),
                ("pt", 551070.0, 5276700.0), ("pt", 550410.0, 5276860.0)]},
    "Admiral to Alki Beach": {
        "about": "From the Admiral Junction west along Admiral Way, down Lander Street and Lander Place to Alki "
                 "Beach and along the beach to Little Liberty, the Statue of Liberty replica at 61st Avenue",
        "via": [("x", "California Avenue Southwest", "Southwest Admiral Way"),
                ("pt", 545557.0, 5269726.0), ("pt", 545086.0, 5269678.0),             # on the street, not the
                ("pt", 544915.0, 5269694.0), ("pt", 544320.0, 5269702.0)]},           # sidewalk under its bank
    "Kinnear Park to Elliott Avenue": {
        "about": "On Queen Anne's west slope: from West Highland Drive down 7th Avenue West to Kinnear Park's "
                 "upper lawn, along West Olympic Place and West Roy Street, down 3rd Avenue West to Mercer "
                 "Street, then West Mercer Place to Elliott Avenue West (the stairs down the park's slope are "
                 "too steep to ski at the map's exaggeration)",
        "via": [("x", "West Highland Drive", "7th Avenue West"), ("pt", 547757.0, 5275011.0),
                ("x", "West Olympic Place", "5th Avenue West"), ("pt", 548037.9, 5274908.3),
                ("line", 548039.0, 5274821.1), ("line", 548038.3, 5274775.4),        # down the street, not the
                ("line", 548006.6, 5274775.2), ("pt", 547798.0, 5274779.0),          # sidewalks by the walls
                ("pt", 547452.0, 5274996.0)],
        "grade": [((547632.9, 5275146.3), (547622.2, 5275127.0))]},                # 7th Avenue West's sidewalk,
                                                                                    # 255-277 m (task R7)
    "High Point to the Fauntleroy ferry": {
        "about": "West Seattle: from the High Point library down Graham Street to Fauntleroy Way, through Morgan "
                 "Junction and into Lincoln Park at its north end, along the bluff-top trail and down the bluff "
                 "path, off its last pitch to skim Colman Pool, round the pool's north shed and south along the "
                 "shore path and the beach below the Fauntleroy Cove houses, up Cove Park's path and along the "
                 "ferry dock onto the car deck of the ferry in the slip (C&P Coffee, on the ridge west of the "
                 "Fauntleroy valley, would take a climb the skier cannot skate)",
        "via": [("pt", 546959.0, 5266259.0), ("x", "California Avenue Southwest", "Fauntleroy Way Southwest"),
                ("pt", 545756.0, 5264996.0), ("line", 545650.0, 5265000.0),          # into the park at its north
                ("line", 545565.0, 5264985.0), ("pt", 545542.0, 5264948.0),          # end; the bluff-top trail
                ("pt", 545338.0, 5264494.0), ("pt", 545154.0, 5264276.0),             # down the bluff path
                ("line", 545145.0, 5264267.0), ("line", 545135.0, 5264258.0),        # off it, down the bluff's
                ("line", 545127.0, 5264252.0), ("line", 545117.0, 5264246.0),        # foot, round under the
                ("line", 545103.0, 5264242.0), ("line", 545090.0, 5264243.0),        # trees and west of the
                ("line", 545079.0, 5264247.0), ("line", 545072.0, 5264254.0),        # shed to Colman Pool's
                ("line", 545071.2, 5264259.0), ("line", 545071.9, 5264264.3),        # south end
                ("line", 545075.0, 5264280.0), ("line", 545076.2, 5264287.0),        # skimmed north, out over
                ("line", 545072.5, 5264295.0), ("line", 545069.0, 5264302.0),        # the west edge and round
                ("line", 545067.0, 5264312.0), ("line", 545066.5, 5264327.0),        # the north shed
                ("line", 545071.0, 5264336.0), ("line", 545082.0, 5264342.0),
                ("line", 545092.0, 5264342.0), ("pt", 545128.0, 5264313.0),          # to the service road
                ("pt", 545567.0, 5263812.0),                                          # the shore path south
                ("line", 545583.0, 5263790.0), ("line", 545586.0, 5263745.0),        # the beach, between the
                ("line", 545603.0, 5263700.0), ("line", 545614.0, 5263640.0),        # tide line and the houses
                ("line", 545616.0, 5263560.0), ("line", 545615.0, 5263510.0),        # Cove Park, beside the dock
                ("line", 545628.0, 5263515.0), ("pt", 545685.0, 5263512.0),          # its path up to the street
                ("pt", 545461.0, 5263483.0),                                          # along the dock
                ("line", 545429.2, 5263483.2), ("line", 545379.7, 5263476.4)],       # the span; the car deck
        "start_m": 11.0},                                                            # off the library's roof, onto Graham Street
    "Discovery Park to Lawtonwood": {
        "about": "Through the forest of Discovery Park: from Fort Lawton's California Avenue along Washington Avenue, "
                 "down a footway and its steps to Illinois Avenue, down that through the trees to Texas Way and "
                 "Bernie Whitebear Way, then out of the park's north side down Lawtonwood Road (the North Beach "
                 "Trail's stairs, 40-55 deg at the map's exaggeration, throw the rider off the bluff)",
        "via": [("pt", 544131.4, 5278469.5), ("pt", 544074.6, 5279761.8)]},
    "Interlaken ravine": {
        "about": "Capitol Hill: down Interlaken Drive East into the Interlaken Park ravine, then its forest footway "
                 "to East Interlaken Boulevard",
        "via": [("pt", 551972.5, 5275674.4), ("pt", 552134.7, 5276130.7)],
        "grade": [((552075.7, 5275955.2), (552087.2, 5275968.9)),                  # the spur's footway at 395-414,
                  ((552108.2, 5276015.2), (552111.5, 5276030.8)),                  # 466-482 and 496-511 m, over
                  ((552113.8, 5276044.7), (552119.0, 5276059.8)),                  # groom's shelves, the last on to
                  ((552130.1, 5276062.7), (552135.7, 5276073.2))]},                # its level terrace; and the steps
}


def streets():
    g = gpd.read_file(WORK / "osm.gpkg", layer="lines", columns=["highway", "name", "other_tags"],
                      where="highway IS NOT NULL").to_crs(CRS)
    tags = g.other_tags.fillna("")
    return g[g.highway.isin(ROUTABLE) & ~tags.str.contains('"tunnel"=>"yes"')].reset_index(drop=True)


def graph(g):
    """Directed street graph: each step costs its length plus CLIMB_COST per metre it climbs (bare earth),
    so routes go downhill where the streets allow."""
    segs = []
    for line in g.geometry:
        c = np.asarray(line.coords)[:, :2].round(2)
        segs += [(tuple(a), tuple(b)) for a, b in zip(c[:-1], c[1:]) if tuple(a) != tuple(b)]
    nodes = sorted({q for s in segs for q in s})
    with rasterio.open(ROOT / "data" / "out" / "dem_1m.tif") as dem:
        z = dict(zip(nodes, (float(v_[0]) for v_ in dem.sample(nodes))))
    G = nx.DiGraph()
    for a, b in segs:
        L = float(np.hypot(b[0] - a[0], b[1] - a[1]))
        G.add_edge(a, b, w=L + CLIMB_COST * max(z[b] - z[a], 0.0))
        G.add_edge(b, a, w=L + CLIMB_COST * max(z[a] - z[b], 0.0))
    return G


def waypoint(g, w, prev):
    if w[0] in ("pt", "line"):
        return Point(w[1], w[2])
    if w[0] == "x":
        a = g[g.name == w[1]].union_all()
        b = g[g.name == w[2]].union_all()
        x = a.intersection(b)
        assert not x.is_empty, f"{w[1]} and {w[2]} do not meet in OSM"
        pts = [p for p in getattr(x, "geoms", [x]) if isinstance(p, Point)] or [x.centroid]
        return min(pts, key=lambda p: p.distance(prev)) if prev is not None else pts[0]


def route(G, nodes, via, kinds):
    path = []
    for a, b, kind in zip(via[:-1], via[1:], kinds[1:]):
        if kind == "line":
            seg = [(a.x, a.y), (b.x, b.y)]
        else:
            na = tuple(nodes[np.argmin(np.hypot(*(nodes - (a.x, a.y)).T))])
            nb = tuple(nodes[np.argmin(np.hypot(*(nodes - (b.x, b.y)).T))])
            seg = nx.shortest_path(G, na, nb, weight="w")
        path += seg if not path else seg[1:]
    line = LineString(path)
    n = max(int(line.length / STEP), 2)
    return np.array([line.interpolate(t, normalized=True).coords[0][:2] for t in np.linspace(0, 1, n)])


class Surface:
    """Engine geometry around a run: terrain (heights.exr is engine y), decks, tiles and models."""

    def __init__(self, m, xy, pad=150.0):
        t0 = time.time()
        lo, hi = xy.min(0) - pad, xy.max(0) + pad
        X0, X1, Z0, Z1 = gx(lo[0]), gx(hi[0]), gz(hi[1]), gz(lo[1])
        h = cv2.imread(m["heights"], cv2.IMREAD_UNCHANGED)
        ip, sp = np.array(m["import_position"])[[0, 2]], m["vertex_spacing"]
        j0, j1 = int((X0 - ip[0]) / sp), int((X1 - ip[0]) / sp) + 1
        i0, i1 = int((Z0 - ip[1]) / sp), int((Z1 - ip[1]) / sp) + 1
        sub = h[i0:i1 + 1, j0:j1 + 1].astype(np.float32)
        X, Z = ip[0] + sp * np.arange(j0, j1 + 1), ip[1] + sp * np.arange(i0, i1 + 1)
        V = np.column_stack([np.tile(X, len(Z)), sub.ravel(), np.repeat(Z, len(X))]).astype(np.float32)
        r, c = sub.shape
        idx = np.arange(r * c).reshape(r, c)
        a, b, cc, d = idx[:-1, :-1].ravel(), idx[:-1, 1:].ravel(), idx[1:, :-1].ravel(), idx[1:, 1:].ravel()
        self.scene = o3d.t.geometry.RaycastingScene()
        self.names = ["terrain"]          # geometry id -> what it is (for reports)
        self.water_ids = set()            # the ids of water a rider skims
        self.scene.add_triangles(o3d.core.Tensor(V), o3d.core.Tensor(
            np.vstack([np.column_stack([a, cc, b]), np.column_stack([b, cc, d])]).astype(np.uint32)))
        water = set(m.get("skim_water", [])) - {"res://assets/lakes.glb"}
        paths = [b_["path"] for b_ in m["buildings"]] + [p for p in m["extras"] if "backdrop" not in p and "lakes" not in p]
        n = 0
        for p in paths:
            # Only what Godot collides with: it builds collision for mesh nodes named "-col", and for every mesh
            # of the water a rider skims (tools/build_scene.gd; the lakes are left out, as no run crosses one).
            parts = [g for name, g in trimesh.load(GAME / p.replace("res://", ""), force="scene").geometry.items()
                     if name.endswith("-col") or p in water]
            if not parts:
                continue
            mesh = trimesh.util.concatenate(parts)
            if not len(mesh.faces):
                continue
            mlo, mhi = mesh.bounds
            if mhi[0] < X0 or mlo[0] > X1 or mhi[2] < Z0 or mlo[2] > Z1:
                continue
            self.scene.add_triangles(o3d.core.Tensor(np.asarray(mesh.vertices, np.float32)),
                                     o3d.core.Tensor(np.asarray(mesh.faces, np.uint32)))
            n += 1
            self.names.append(p)
            if p in water:
                self.water_ids.add(len(self.names) - 1)
        print(f"  surface: terrain {r}x{c} vertices + {n} meshes in {time.time() - t0:.1f}s", flush=True)

    def down(self, x, z, y_from):
        return self.down_on(x, z, y_from)[0]

    def down_on(self, x, z, y_from):
        """Engine y of the first surface under (x, z) below y_from, and its geometry id (0: the terrain)."""
        r = self.scene.cast_rays(o3d.core.Tensor(np.array([[x, y_from, z, 0, -1, 0]], np.float32)))
        t = float(r["t_hit"].numpy()[0])
        return (y_from - t, int(r["geometry_ids"].numpy()[0])) if np.isfinite(t) else (np.nan, -1)

    def ride(self, xy):
        """Engine y of the riding surface at each point, and the rises that are walls."""
        X, Z = gx(xy[:, 0]), gz(xy[:, 1])
        y = np.empty(len(xy))
        gid = np.full(len(xy), -1)
        y[0], gid[0] = self.down_on(X[0], Z[0], 5000.0)
        walls, self.blockers = [], []
        for i in range(1, len(xy)):
            y[i], gid[i] = self.down_on(X[i], Z[i], y[i - 1] + HEAD)
            d = np.array([X[i] - X[i - 1], 0.0, Z[i] - Z[i - 1]])
            L = float(np.linalg.norm(d))
            r = self.scene.cast_rays(o3d.core.Tensor(np.array([[X[i - 1], y[i - 1] + 1.0, Z[i - 1], *(d / L)]],
                                                              np.float32)))
            blocked = float(r["t_hit"].numpy()[0]) < L
            if blocked:
                self.blockers.append((i, self.names[int(r["geometry_ids"].numpy()[0])], float(r["t_hit"].numpy()[0])))
            if not np.isfinite(y[i]) or y[i] - y[i - 1] > WALL or blocked:
                walls.append(i)
                y[i] = self.down(X[i], Z[i], 5000.0) if not np.isfinite(y[i]) else y[i]
        self.on_terrain = gid == 0
        self.on_water = np.isin(gid, list(self.water_ids))
        return y, walls


def course_s(xy):
    """Arc length at each routed point as the game measures it: along the exported points (every third
    and the last), interpolated between them."""
    sub = np.unique(np.append(np.arange(0, len(xy), 3), len(xy) - 1))
    s_sub = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(xy[sub], axis=0).T))])
    return np.interp(np.arange(len(xy)), sub, s_sub)


def start_at(xy, start_m):
    """The routed points from arc length start_m on, as the game measures it. The first moves along the chord
    to the next exported point (every third is exported), and the exported points after it stay where they were."""
    s = course_s(xy)
    k = 3 * (int(np.searchsorted(s[::3], start_m, side="right")) - 1)
    assert start_m < s[k + 1], f"start_m {start_m} passes routed point {k + 1} at {s[k + 1]:.1f} m: the line would double back"
    out = xy[k:].copy()
    out[0] += (start_m - s[k]) / (s[k + 3] - s[k]) * (xy[k + 3] - xy[k])
    return out


def spans(s, flag):
    """[[s0, s1], ...] arc lengths (m) of the runs of True in flag."""
    edges = np.diff(np.concatenate([[0], flag.astype(int), [0]]))
    return [[round(float(s[a]), 1), round(float(s[b - 1]), 1)] for a, b in zip(np.nonzero(edges == 1)[0],
                                                                                np.nonzero(edges == -1)[0])]


def clear_trees(m, lines):
    """Remove trees whose trunks are within their radius + CLEAR of any run line (Godot x, z polylines,
    0.5 m steps) from the trunk-collision tiles and the instance tiles; returns the cleared (x, z)."""
    from scipy.spatial import cKDTree
    qt = cKDTree(np.vstack(lines))
    trees = m["trees"]
    col = trees["collision"]
    d = GAME / col["dir"].replace("res://", "")
    cells, cm, tile = col["cells_per_tile"], col["cell_m"], trees["tile_m"]
    ox, oz = col["origin_xz"]
    head = (cells * cells + 1) * 4
    small = boughs.small_conifers(d)
    small = small[boughs.on_lines(small[:, [0, 2]], small[:, 3], qt)][:, [0, 2]]
    sq = cKDTree(small) if len(small) else None
    gone = []
    for t in col["tiles"]:
        i, j = t[0], t[1]
        f = d / col["file"].format(i=i, j=j)
        raw = np.fromfile(f, np.uint8)
        rec = np.frombuffer(raw[head:].tobytes(), np.float32).reshape(-1, 5)
        dist, _ = qt.query(rec[:, [0, 2]])
        bad = dist < rec[:, 3] + CLEAR
        if sq is not None:
            bad |= sq.query(rec[:, [0, 2]])[0] < 0.01
        if not bad.any():
            continue
        gone.append(rec[bad][:, [0, 2]])
        rec = rec[~bad]                                       # still sorted by cell
        ci = np.clip(np.floor((rec[:, 0] - ox - i * tile) / cm), 0, cells - 1)
        cj = np.clip(np.floor((rec[:, 2] - oz - j * tile) / cm), 0, cells - 1)
        off = np.searchsorted(cj * cells + ci, np.arange(cells * cells + 1)).astype(np.int32)
        with open(f, "wb") as fh:
            fh.write(off.tobytes())
            fh.write(rec.astype(np.float32).tobytes())
        t[2] = int(len(rec))
    if not gone:
        col["boughs"] = boughs.write_tiles(d, col, tile)
        return np.zeros((0, 2))
    gone = np.vstack(gone)
    gt = cKDTree(gone)
    total = 0
    for kd in trees["kinds"].values():
        for t in kd["tiles"]:
            f = GAME / t["buffer"].replace("res://", "").replace(".res", ".bin")
            buf = np.fromfile(f, np.float32).reshape(-1, 12)
            dist, _ = gt.query(buf[:, [3, 11]])
            keep = dist > 0.01
            if not keep.all():
                buf[keep].tofile(f)
                t["count"] = int(keep.sum())
        kd["count"] = int(sum(t["count"] for t in kd["tiles"]))
        total += kd["count"]
    trees["count"] = total
    col["boughs"] = boughs.write_tiles(d, col, tile)
    return gone


def window_grade(s, y, w):
    best = 0.0
    j = 0
    for i in range(len(s)):
        while s[i] - s[j] > w:
            j += 1
        if s[i] - s[j] >= w * 0.9:
            best = max(best, (y[j] - y[i]) / (s[i] - s[j]))
    return best


# The fall lines. 40_courses.py traces steepest descent from every summit on the bare earth, on a 4 m grid with
# buildings 4 m and taller raised as walls and its depressions breached, and keeps the courses that don't share most
# of their line; the six that drop most are the picker's fall lines. Exported as every third cell 1 m over the bare
# earth, their chords cut through buildings' corners, the breached channels climb the embankments they were cut
# through, and on the 3x ground they run off bluffs: in the ride test 1 of the 6 passed (task F2). So each is laid
# here on the engine's own ground: the least-cost path from its summit to its shore within FALL_CORRIDOR m of the
# trace, over the engine's 2 m vertices, clear of every building and of water, against climbs as r40_runs.py's path
# search costs them (K4), and against steep ground and the edges of it. Where buildings close the corridor or the
# path still drops over a cliff, the corridor takes in a circle round that place (lay_fall_line). A line starts
# below a drop in its first START_M and ends at the bottom of a climb the rider meets too slow to carry (fall_lines).
# Its heights are the riding surface, as a hand-picked run's are. The trees on it stay and the ground isn't groomed
# under it, so nothing a hand-picked run rides moves.
FALL_LINES = 6            # the six courses 40_courses.py ranks first by drop
FALL_CORRIDOR = 25.0      # m either side of the traced line the path keeps within
FALL_CLEAR = 1.5          # m from any building's footprint (the body's capsule is 0.3 m round), but those open under
HANGING = {"roof": 1.0, "carport": 1.0, "bridge": 5.0}  # 50_export_engine.HANGING: a canopy this deep, open under it
NEAR_M = 8.0              # closer than this to a footprint a step costs up to NEAR_X times more, rising to the wall:
NEAR_X = 2.0              # the autopilot strays up to 5 m off a fall line on its steep pitches
SKATE_DEG = 10.0          # r40_runs.py (K4, I16): a step climbing steeper than this costs CLIMB_COST_M a metre climbed,
CLIMB_COST_M = 50.0       # since the rider's push still skates up 10° and it steps up steeper ground at most CLIMB_V
STEEP_CLIMB_DEG = 25.0    # of height, and STEEP_CLIMB_X times that where the ground is steeper than this, which on the
STEEP_CLIMB_X = 10.0      # ski areas' ground holds faces the step-up stalls on (measured there, not here)
FACE_DEG = 35.0           # a step on ground steeper than this, or within FACE_EDGE_M of it, costs FACE_X times its
FACE_X = 10.0             # length, and on it FACE_M a metre it falls or climbs: the hand-picked runs' steepest 100 m
FACE_M = 50.0             # are 10-32° on the engine's ground (runs.json), and a 3x face of 60° throws the rider off
FACE_EDGE_M = 4.0         # it; a rider who strays off the line falls into a notch beside it
CLIFF_DEG = 45.0          # a stretch of a laid line over FACE_DEG with a step steeper than this, that drops more
CLIFF_M = EFH_CRASH       # than this (EFH_CRASH: a straight drop lands about its height), is a cliff;
START_M = 50.0            # in its first START_M (test_runs.gd's START_M, its start check, task G4) any stretch dropping
START_DROP_M = 1.0        # more than START_DROP_M is, as the check fails a landing over EFH_CLEAN there
WIDEN_MAX = 200.0         # m, the largest circle a corridor takes in round a block or a cliff
END_CLIMB_M = 2.0         # a line ends at the bottom of a climb higher than this, at a 4 m pitch over SKATE_DEG,
APPROACH_M = 50.0         # when the ground in the APPROACH_M before it drops less than it rises (High Point's last)
SHORE_M = 0.3             # the line ends on ground at least this far over the Sound's level, or a lake's shore


def fall_traces():
    """The FALL_LINES traces 40_courses.py ranks first by drop: [(name, UTM xy every 4 m cell)]."""
    c = gpd.read_file(OUT / "courses.gpkg").head(FALL_LINES)
    return [(row["name"], np.asarray(row.geometry.coords)[:, :2]) for _, row in c.iterrows()]


def lay_fall_line(trace, h, m, foot, water):
    """The least-cost path along a fall line's trace over the engine's vertices -> (UTM xy every STEP m, the
    circles its corridor took in [[e, n, radius, why]]), or (None, why). h: the engine's heights (heights.exr);
    foot: an STRtree of the buildings' footprints that are walls; water: the open water a line stops at. Where
    buildings close the corridor from side to side (the trace cut through a block), it takes in a circle of
    2 FALL_CORRIDOR round the trace just past the furthest point it reaches; where the path still drops over a
    cliff (cliffs()), a circle that size round the cliff. A circle that doesn't do it doubles, up to WIDEN_MAX;
    a cliff left then stays on the line."""
    line = LineString(trace)
    circles = []
    while True:
        corridor = shapely.union_all([line.buffer(FALL_CORRIDOR)] + [Point(e, n).buffer(r) for e, n, r, _ in circles])
        xy, far = _route(line, corridor, h, m, foot, water)
        if xy is None:
            at = line.interpolate(far + FALL_CORRIDOR)
            spots = [(at.x, at.y, "a block")]
        else:
            spots = [(*xy[(i + j) // 2], f"a {d:.0f} m drop") for i, j, d in cliffs(xy, h, m)]
        grew = False
        for e, n, why in spots:
            inside = [c for c in circles if math.hypot(c[0] - e, c[1] - n) < c[2]]
            if not inside:
                circles.append([round(e, 1), round(n, 1), 2.0 * FALL_CORRIDOR, why])
                grew = True
            elif inside[0][2] * 2.0 <= WIDEN_MAX:
                inside[0][2] *= 2.0
                grew = True
        if not grew:
            return (xy, circles) if xy is not None else (None, f"no way past {far:.0f} m along its trace")


def ground_at(h, m, xy):
    """The engine's terrain height (Godot y) at UTM points, bilinear between its vertices."""
    ip, sp = np.array(m["import_position"])[[0, 2]], m["vertex_spacing"]
    u, v = (gx(xy[:, 0]) - ip[0]) / sp, (gz(xy[:, 1]) - ip[1]) / sp
    j, i = np.floor(u).astype(int), np.floor(v).astype(int)
    fu, fv = u - j, v - i
    return ((h[i, j] * (1 - fu) + h[i, j + 1] * fu) * (1 - fv) + (h[i + 1, j] * (1 - fu) + h[i + 1, j + 1] * fu) * fv)


def cliffs(xy, h, m):
    """The cliffs a laid line drops over, on the engine's ground: each stretch of it steeper than FACE_DEG that has
    a step steeper than CLIFF_DEG and drops more than CLIFF_M, or in its first START_M drops more than START_DROP_M
    -> [(the index of its top, of its bottom, metres dropped)]."""
    y = ground_at(h, m, xy).astype(np.float64)
    ds = np.hypot(*np.diff(xy, axis=0).T)
    s = np.concatenate([[0], np.cumsum(ds)])
    pitch = np.degrees(np.arctan((y[:-1] - y[1:]) / np.maximum(ds, 1e-6)))
    out, i = [], 0
    while i < len(pitch):
        if pitch[i] <= FACE_DEG:
            i += 1
            continue
        j = i
        while j < len(pitch) and pitch[j] > FACE_DEG:
            j += 1
        drop = float(y[i] - y[j])
        if (pitch[i:j].max() > CLIFF_DEG and drop > CLIFF_M) or (s[i] < START_M and drop > START_DROP_M):
            out.append((i, j, drop))
        i = j
    return out


def _route(line, corridor, h, m, foot, water):
    """lay_fall_line's path within one corridor -> (UTM xy every STEP m, None), or (None, how far along the trace
    the start's open ground reaches). A step costs its length, CLIMB_COST_M a metre it climbs steeper than
    SKATE_DEG (STEEP_CLIMB_X times that where the ground, smoothed over 6 m, is steeper than STEEP_CLIMB_DEG),
    FACE_X times its length where the ground is steeper than FACE_DEG, or has a step to a neighbour that is, or is
    within FACE_EDGE_M of either, FACE_M a metre up or down on ground steeper than FACE_DEG over 6 m, and up to
    NEAR_X times its length more within NEAR_M of a footprint; a vertex within FALL_CLEAR of a footprint, on
    water or on ground under SHORE_M over the Sound is closed. It starts and ends at the open vertices nearest
    the trace's ends."""
    trace = np.asarray(line.coords)
    x0, n0, x1, n1 = corridor.bounds
    ip, sp = np.array(m["import_position"])[[0, 2]], m["vertex_spacing"]
    j0, j1 = int((gx(x0) - ip[0]) / sp), int((gx(x1) - ip[0]) / sp) + 1
    i0, i1 = int((gz(n1) - ip[1]) / sp), int((gz(n0) - ip[1]) / sp) + 1
    y = h[i0:i1 + 1, j0:j1 + 1].astype(np.float64)
    R, C = y.shape
    E = ip[0] + sp * np.arange(j0, j1 + 1) + ORIGIN_E
    N = ORIGIN_N - (ip[1] + sp * np.arange(i0, i1 + 1))
    EE, NN = np.meshgrid(E, N)
    shapely.prepare(corridor)
    ok = shapely.contains_xy(corridor, EE, NN)
    ok &= y >= m["puget_sound_level"] + SHORE_M
    if water is not None:
        ok &= ~shapely.contains_xy(water, EE, NN)
    cells = np.flatnonzero(ok)
    _, dist = foot.query_nearest(shapely.points(EE.ravel()[cells], NN.ravel()[cells]), return_distance=True,
                                 all_matches=False)
    ok.ravel()[cells[dist < FALL_CLEAR]] = False
    near = np.zeros(R * C)
    near[cells] = NEAR_X * np.clip((NEAR_M - dist) / (NEAR_M - FALL_CLEAR), 0.0, 1.0)
    near = near.reshape(R, C)
    sy, sx = np.gradient(ndimage.uniform_filter(y, 3, mode="nearest"), sp)
    slope = np.hypot(sx, sy)
    steep = slope > math.tan(math.radians(STEEP_CLIMB_DEG))
    # Steep: smoothed over 6 m, or the steepest step to a neighbouring vertex, which keeps a pit one vertex wide
    # (Queen Anne's at 1.7 km, 6 m under the ground round it on the engine's ground) that the smoothing hides.
    sharp = np.zeros_like(y)
    for dr, dc in ((-1, -1), (-1, 0), (-1, 1), (0, -1)):
        A = (slice(max(0, -dr), R - max(0, dr)), slice(max(0, -dc), C - max(0, dc)))
        B = (slice(max(0, dr), R - max(0, -dr)), slice(max(0, dc), C - max(0, -dc)))
        grade = np.abs(y[B] - y[A]) / (sp * math.hypot(dr, dc))
        sharp[A] = np.maximum(sharp[A], grade)
        sharp[B] = np.maximum(sharp[B], grade)
    on = slope > math.tan(math.radians(FACE_DEG))
    face = ndimage.binary_dilation(on | (sharp > math.tan(math.radians(FACE_DEG))), iterations=int(round(FACE_EDGE_M / sp)))
    idx = np.arange(R * C).reshape(R, C)
    src, dst, w = [], [], []
    for dr, dc in ((-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)):
        A = (slice(max(0, -dr), R - max(0, dr)), slice(max(0, -dc), C - max(0, dc)))
        B = (slice(max(0, dr), R - max(0, -dr)), slice(max(0, dc), C - max(0, -dc)))
        length = sp * math.hypot(dr, dc)
        rise = y[B] - y[A]
        climb = np.where(rise > length * math.tan(math.radians(SKATE_DEG)), rise, 0.0)
        step = length * (1.0 + FACE_X * (face[A] | face[B]) + 0.5 * (near[A] + near[B])) + \
            FACE_M * np.abs(rise) * (on[A] | on[B]) + \
            CLIMB_COST_M * climb * np.where(steep[A] | steep[B], STEEP_CLIMB_X, 1.0)
        both = ok[A] & ok[B]
        src.append(idx[A][both])
        dst.append(idx[B][both])
        w.append(step[both])
    g = csr_matrix((np.concatenate(w), (np.concatenate(src), np.concatenate(dst))), shape=(R * C, R * C))
    open_ = np.flatnonzero(ok)
    ends = []
    for e, n in (trace[0], trace[-1]):
        ends.append(open_[np.argmin(np.hypot(EE.ravel()[open_] - e, NN.ravel()[open_] - n))])
    dist, pred = dijkstra(g, directed=True, indices=ends[0], return_predecessors=True)
    if not np.isfinite(dist[ends[1]]):
        got = np.flatnonzero(np.isfinite(dist))
        return None, float(shapely.line_locate_point(line, shapely.points(EE.ravel()[got], NN.ravel()[got])).max())
    path = [ends[1]]
    while path[-1] != ends[0]:
        path.append(pred[path[-1]])
    rr, cc = np.divmod(np.asarray(path[::-1]), C)
    routed = LineString(np.column_stack([E[cc], N[rr]])).simplify(sp / 2)
    n = max(int(routed.length / STEP), 2)
    return np.array([routed.interpolate(t, normalized=True).coords[0][:2] for t in np.linspace(0, 1, n)]), None


def first_climb(y, s):
    """Index of the bottom of the first climb the rider meets too slow to carry, or None: one that rises over
    END_CLIMB_M at a 4 m pitch steeper than SKATE_DEG (so it can't skate up it), after APPROACH_M of ground that
    drops less than it rises. Points every STEP m. Such a climb comes after a flat, as High Point's last does."""
    lo = 0
    for i in range(1, len(y)):
        if y[i] < y[lo]:
            lo = i
        elif y[i] - y[lo] > END_CLIMB_M:
            j = i
            while j + 1 < len(y) and y[j + 1] >= y[j]:
                j += 1
            seg = y[lo:j + 1]
            pitch = math.degrees(math.atan(np.max(seg[2:] - seg[:-2], initial=0.0) / (2 * STEP)))
            before = y[max(0, int(np.searchsorted(s, s[lo] - APPROACH_M))):lo + 1]
            if pitch > SKATE_DEG and before.max() - y[lo] < y[j] - y[lo]:
                return lo
            lo = j
    return None


def fall_lines(m):
    """The fall lines laid on the engine's ground (see FALL_LINES), as manifest courses of kind "fall line"."""
    k = m["exaggeration"]
    t0 = time.time()
    h = cv2.imread(m["heights"], cv2.IMREAD_UNCHANGED)
    b = gpd.read_file(OUT / "buildings.gpkg", columns=["height", "building"])
    hang = np.array([kind in HANGING and ht > HANGING[kind] + 2.0 for kind, ht in zip(b.building, b.height)])
    foot = shapely.STRtree(b.geometry[~hang].to_numpy())
    w = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["natural"],
                      where="natural='water' OR landuse='reservoir'").to_crs(CRS)
    water = shapely.union_all([g for g in w.geometry if g is not None])
    shapely.prepare(water)
    print(f"fall lines: ground, {(~hang).sum()} footprints and the water in {time.time() - t0:.1f}s", flush=True)
    out = []
    for name, trace in fall_traces():
        t1 = time.time()
        xy, circles = lay_fall_line(trace, h, m, foot, water)
        assert xy is not None, f"{name}: {circles}"
        widened = [[round(LineString(trace).project(Point(e, n))), r, why] for e, n, r, why in circles]
        laid_xy = xy
        for _ in range(5):  # a drop in the first START_M that the corridor couldn't get round: start below it
            at = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(xy, axis=0).T))])
            first = [j for i, j, d in cliffs(xy, h, m) if at[i] < START_M]
            if not first:
                break
            xy = xy[max(first):]
        start_moved = float(np.hypot(*np.diff(laid_xy[:len(laid_xy) - len(xy) + 1], axis=0).T).sum())
        surf = Surface(m, xy)
        y, walls = surf.ride(xy)
        assert surf.on_terrain[0], f"{name} starts on a model, not the snow"
        s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(xy, axis=0).T))])
        laid = float(s[-1])
        lo = first_climb(y, s)
        if lo is not None:
            xy, y, s = xy[:lo + 1], y[:lo + 1], s[:lo + 1]
            walls = [i for i in walls if i <= lo]
        zt = true_z(y, k)
        up = np.diff(y)
        run = {"name": name, "kind": "fall line",
               "drop_m": round(float(zt[0] - zt[-1]), 1), "length_m": round(float(s[-1])),
               "engine_drop_m": round(float(y[0] - y[-1]), 1),
               "max_100m_slope_deg": round(float(np.degrees(np.arctan(window_grade(s, y, 100.0)))), 1),
               "mean_slope_deg": round(float(np.degrees(np.arctan((y[0] - y[-1]) / s[-1]))), 1),
               "climb_m": round(float(up[up > 0].sum()), 1), "walls": len(walls),
               "trace_m": round(float(LineString(trace).length)), "start_moved_m": round(start_moved),
               "end_trimmed_m": round(laid - float(s[-1])), "corridor_widened": widened,
               "cliffs": [[round(float(s[i])), round(d, 1)] for i, j, d in cliffs(xy, h, m)],
               "skim_m": spans(course_s(xy), surf.on_water[:len(xy)]),
               "points": [[float(gx(xy[i, 0])), float(y[i]) + LINE_OVER_M, float(gz(xy[i, 1]))]   # every third, and the last
                          for i in np.unique(np.append(np.arange(0, len(xy), 3), len(xy) - 1))]}
        out.append(run)
        print(f"{name}: {run['length_m']} m of a {run['trace_m']} m trace (starts {run['start_moved_m']} m in, "
              f"ends {run['end_trimmed_m']} m early), "
              f"drop {run['drop_m']} m true / {run['engine_drop_m']} m engine, steepest 100 m "
              f"{run['max_100m_slope_deg']} deg, climbs {run['climb_m']} m, {len(walls)} walls, corridor widened "
              f"{widened or 'nowhere'}, cliffs left {run['cliffs'] or 'none'} in {time.time() - t1:.1f}s",
              flush=True)
        for i in walls[:10]:
            print(f"   wall at {s[i]:.0f} m ({xy[i, 0]:.1f}, {xy[i, 1]:.1f}): {y[i - 1]:.1f} -> {y[i]:.1f}")
    return out


def main():
    t0 = time.time()
    m = json.loads((GAME / "manifest.json").read_text())
    if "--fall-lines" in sys.argv[1:]:  # only the fall lines, on the ground and trees on disk
        falls = fall_lines(m)
        m["courses"] = falls + [c for c in m["courses"] if c.get("kind") == "hand-picked"]
        for path in (GAME / "manifest.json", ROOT / "data" / "out" / "engine" / "manifest.json"):
            path.write_text(json.dumps(m))
        print(f"Total runtime: {time.time() - t0:.0f}s")
        return
    k = m["exaggeration"]
    g = streets()
    G = graph(g)
    nodes = np.array(list(G.nodes))
    print(f"street graph: {G.number_of_nodes()} nodes, {G.number_of_edges()} edges in {time.time() - t0:.1f}s", flush=True)
    out, lines, ground = [], [], {}
    for name, spec in RUNS.items():
        t1 = time.time()
        via, prev = [], None
        for w in spec["via"]:
            prev = waypoint(g, w, prev)
            via.append(prev)
        xy = route(G, nodes, via, [w[0] for w in spec["via"]])
        if "start_m" in spec:
            xy = start_at(xy, spec["start_m"])
        s0 = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(xy, axis=0).T))])
        t0_ = np.arange(0, s0[-1], 0.5)
        lines.append(np.column_stack([gx(np.interp(t0_, s0, xy[:, 0])), gz(np.interp(t0_, s0, xy[:, 1]))]))
        surf = Surface(m, xy)
        y, walls = surf.ride(xy)
        assert surf.on_terrain[0], f"{name} starts on a model, not the snow: give it a start_m"
        ground[name] = {"en": xy.round(2).tolist(), "terrain": surf.on_terrain.tolist()}
        if "grade" in spec:
            ground[name]["grade"] = [sorted(int(np.argmin(np.hypot(*(xy - np.array(q)).T))) for q in ends) for ends in spec["grade"]]
        s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(xy, axis=0).T))])
        zt = true_z(y, k)
        up = np.diff(y)
        run = {"name": name, "kind": "hand-picked", "about": spec["about"],
               "drop_m": round(float(zt[0] - zt[-1]), 1), "length_m": round(float(s[-1])),
               "engine_drop_m": round(float(y[0] - y[-1]), 1),
               "max_100m_slope_deg": round(float(np.degrees(np.arctan(window_grade(s, y, 100.0)))), 1),
               "mean_slope_deg": round(float(np.degrees(np.arctan((y[0] - y[-1]) / s[-1]))), 1),
               "climb_m": round(float(up[up > 0].sum()), 1), "walls": len(walls),
               "skim_m": spans(course_s(xy), surf.on_water),
               "waypoints_en": [[round(p.x, 1), round(p.y, 1)] for p in via],
               "points": [[float(gx(x)), float(yy) + LINE_OVER_M, float(gz(n_))] for (x, n_), yy in
                          zip(xy[::3], y[::3])] + [[float(gx(xy[-1, 0])), float(y[-1]) + LINE_OVER_M, float(gz(xy[-1, 1]))]]}
        out.append(run)
        print(f"{name}: {run['length_m']} m, drop {run['drop_m']} m true / {run['engine_drop_m']} m engine, "
              f"steepest 100 m {run['max_100m_slope_deg']} deg, climbs {run['climb_m']} m, {len(walls)} walls "
              f"in {time.time() - t1:.1f}s", flush=True)
        for i in walls[:10]:
            print(f"   wall at {s[i]:.0f} m ({xy[i, 0]:.1f}, {xy[i, 1]:.1f}): {y[i - 1]:.1f} -> {y[i]:.1f}")
    gone = clear_trees(m, lines)
    for r, ln in zip(out, lines):
        r["trees_cleared"] = int(sum(np.hypot(*(ln - g).T).min() < 4.0 for g in gone)) if len(gone) else 0
    print(f"{len(gone)} trees cleared off the run lines", flush=True)
    m["courses"] = fall_lines(m) + out
    for path in (GAME / "manifest.json", ROOT / "data" / "out" / "engine" / "manifest.json"):
        path.write_text(json.dumps(m))
    (ROOT / "data" / "out" / "run_lines.json").write_text(json.dumps(ground))   # 50_export_engine.groom
    (ROOT / "data" / "out" / "runs.json").write_text(json.dumps([{k_: v for k_, v in r.items() if k_ != "points"}
                                                                for r in out], indent=1))
    print(f"Total runtime: {time.time() - t0:.0f}s")


if __name__ == "__main__":
    main()
