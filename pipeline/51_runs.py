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

usage: 51_runs.py   (rewrites the hand-picked entries in game/manifest.json)
"""
import json
import time

import cv2
import geopandas as gpd
import networkx as nx
import numpy as np
import open3d as o3d
import rasterio
import trimesh
from shapely.geometry import LineString, Point

import boughs
from config import CRS, ROOT, WORK, true_z
from meshkit import gx, gz

GAME = ROOT / "game"
STEP = 2.0
HEAD = 2.2          # m above the last point a ray starts (a skier's height): steps up are ridden, roofs overhead are not
WALL = 1.5          # a rise bigger than this between neighbouring points is a wall in the way
CLIMB_COST = 30.0   # m of route a metre of climb costs when routing
CLEAR = 0.6         # m a run keeps from a trunk; trees closer are cleared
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
# the DEM's gap fill stepped it, and the Interlaken ravine, where groom's levelling across the line ended in a shelf.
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
                ("pt", 547452.0, 5274996.0)]},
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
                  ((552108.2, 5276015.2), (552111.5, 5276030.8)),                  # 466-482 and 496-509 m, over
                  ((552113.8, 5276044.7), (552118.2, 5276058.0)),                  # groom's shelves; and the
                  ((552130.1, 5276062.7), (552135.7, 5276073.2))]},                # steps to the boulevard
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


def main():
    t0 = time.time()
    m = json.loads((GAME / "manifest.json").read_text())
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
               "points": [[float(gx(x)), float(yy) + 1.0, float(gz(n_))] for (x, n_), yy in
                          zip(xy[::3], y[::3])] + [[float(gx(xy[-1, 0])), float(y[-1]) + 1.0, float(gz(xy[-1, 1]))]]}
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
    m["courses"] = [c for c in m["courses"] if c.get("kind") != "hand-picked"] + out
    for path in (GAME / "manifest.json", ROOT / "data" / "out" / "engine" / "manifest.json"):
        path.write_text(json.dumps(m))
    (ROOT / "data" / "out" / "run_lines.json").write_text(json.dumps(ground))   # 50_export_engine.groom
    (ROOT / "data" / "out" / "runs.json").write_text(json.dumps([{k_: v for k_, v in r.items() if k_ != "points"}
                                                                for r in out], indent=1))
    print(f"Total runtime: {time.time() - t0:.0f}s")


if __name__ == "__main__":
    main()
