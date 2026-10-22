"""Hand-picked runs -> game/manifest.json "courses" (after 50_export_engine.py).

The fall-line courses (40_courses.py) start on summits and follow the steepest
descent, so none passes downtown, the waterfront or the landmark models. These
runs are picked by hand: each is a list of waypoints, street intersections or
points, and the route between them is the shortest path on the OSM street and
footpath graph (streets, footways, steps, plazas; not indoor corridors), or a
straight line where the run crosses a terrace or follows a model's deck.

Each point's height is the surface a skier would be on in the engine: a ray cast
down from 3 m above the previous point onto the terrain, bridge and pier decks,
building tiles and every landmark model. So the run rides the Overlook Walk's
deck and MarketFront's terrace and passes under signs and skybridges. A wall in
the way is a step up of more than 1.5 m between points 2 m apart, or anything a
level ray 1 m above the snow hits before the next point.

usage: 51_runs.py   (rewrites the hand-picked entries in game/manifest.json)
"""
import json
import time

import cv2
import geopandas as gpd
import networkx as nx
import numpy as np
import open3d as o3d
import trimesh
from shapely.geometry import LineString, Point

from config import CRS, ROOT, WORK, true_z
from meshkit import gx, gz

GAME = ROOT / "game"
STEP = 2.0
HEAD = 2.2          # m above the last point a ray starts (a skier's height): steps up are ridden, roofs overhead are not
WALL = 1.5          # a rise bigger than this between neighbouring points is a wall in the way
ROUTABLE = {"primary", "secondary", "tertiary", "residential", "unclassified", "living_street", "service",
            "pedestrian", "footway", "path", "steps", "cycleway", "primary_link", "secondary_link"}

# Waypoints: ("x", street a, street b) is their intersection; ("pt", e, n) a point reached along the street graph;
# ("line", e, n) a point reached in a straight line from the previous one.
# The Overlook Walk's points are its deck's guide line in market.walk_profile (entered clear of its
# rails), ending on the Ocean Pavilion's roof, then the Salish Steps.
WALK = [(549379.0, 5273087.0), (549384.0, 5273064.0), (549397.0, 5273038.0), (549411.0, 5273012.0),
        (549398.0, 5272998.0), (549379.0, 5273001.0), (549356.0, 5273000.0), (549338.0, 5272993.0),
        (549318.0, 5272986.0)]
RUNS = {
    "First Hill to Smith Tower": {
        "about": "Down James Street from First Hill, past Smith Tower on Second Avenue, to Pioneer Square",
        "via": [("x", "James Street", "Broadway"), ("x", "James Street", "2nd Avenue"),
                ("x", "Yesler Way", "2nd Avenue"), ("x", "Yesler Way", "1st Avenue")]},
    "Pike Street to the piers": {
        "about": "Down Pike Street from Capitol Hill to the Market, under the PUBLIC MARKET sign, along Pike Place, "
                 "through the North Arcade, over the Desimone Bridge and across MarketFront's plaza, then down "
                 "the Overlook Walk and the Salish Steps to the waterfront",
        "via": [("x", "East Pike Street", "Broadway"), ("x", "Pike Street", "1st Avenue"),
                ("x", "Pike Place", "Pike Street"), ("pt", 549449.0, 5273118.0),         # along Pike Place
                ("line", 549430.0, 5273122.0), ("line", 549362.0, 5273122.0),         # arcade, bridge, plaza
                ("line", 549362.0, 5273110.0), ("line", 549374.0, 5273096.0)]        # MarketFront's terraces
        + [("line", e, n) for e, n in WALK]},
}


def streets():
    g = gpd.read_file(WORK / "osm.gpkg", layer="lines", columns=["highway", "name", "other_tags"],
                      where="highway IS NOT NULL").to_crs(CRS)
    tags = g.other_tags.fillna("")
    return g[g.highway.isin(ROUTABLE) & ~tags.str.contains('"tunnel"=>"yes"')].reset_index(drop=True)


def graph(g):
    G = nx.Graph()
    for line in g.geometry:
        c = np.asarray(line.coords)[:, :2].round(2)
        for a, b in zip(map(tuple, c[:-1]), map(tuple, c[1:])):
            if a != b:
                G.add_edge(a, b, w=float(np.hypot(b[0] - a[0], b[1] - a[1])))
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
        self.scene.add_triangles(o3d.core.Tensor(V), o3d.core.Tensor(
            np.vstack([np.column_stack([a, cc, b]), np.column_stack([b, cc, d])]).astype(np.uint32)))
        paths = [b_["path"] for b_ in m["buildings"]] + [p for p in m["extras"] if "backdrop" not in p and "lakes" not in p]
        n = 0
        for p in paths:
            mesh = trimesh.load(GAME / p.replace("res://", ""), force="mesh")
            if not len(mesh.faces):
                continue
            mlo, mhi = mesh.bounds
            if mhi[0] < X0 or mlo[0] > X1 or mhi[2] < Z0 or mlo[2] > Z1:
                continue
            self.scene.add_triangles(o3d.core.Tensor(np.asarray(mesh.vertices, np.float32)),
                                     o3d.core.Tensor(np.asarray(mesh.faces, np.uint32)))
            n += 1
            self.names.append(p)
        print(f"  surface: terrain {r}x{c} vertices + {n} meshes in {time.time() - t0:.1f}s", flush=True)

    def down(self, x, z, y_from):
        r = self.scene.cast_rays(o3d.core.Tensor(np.array([[x, y_from, z, 0, -1, 0]], np.float32)))
        t = float(r["t_hit"].numpy()[0])
        return y_from - t if np.isfinite(t) else np.nan

    def ride(self, xy):
        """Engine y of the riding surface at each point, and the rises that are walls."""
        X, Z = gx(xy[:, 0]), gz(xy[:, 1])
        y = np.empty(len(xy))
        y[0] = self.down(X[0], Z[0], 5000.0)
        walls, self.blockers = [], []
        for i in range(1, len(xy)):
            y[i] = self.down(X[i], Z[i], y[i - 1] + HEAD)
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
        return y, walls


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
    out = []
    for name, spec in RUNS.items():
        t1 = time.time()
        via, prev = [], None
        for w in spec["via"]:
            prev = waypoint(g, w, prev)
            via.append(prev)
        xy = route(G, nodes, via, [w[0] for w in spec["via"]])
        surf = Surface(m, xy)
        y, walls = surf.ride(xy)
        s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(xy, axis=0).T))])
        zt = true_z(y, k)
        up = np.diff(y)
        run = {"name": name, "kind": "hand-picked", "about": spec["about"],
               "drop_m": round(float(zt[0] - zt[-1]), 1), "length_m": round(float(s[-1])),
               "engine_drop_m": round(float(y[0] - y[-1]), 1),
               "max_100m_slope_deg": round(float(np.degrees(np.arctan(window_grade(s, y, 100.0)))), 1),
               "mean_slope_deg": round(float(np.degrees(np.arctan((y[0] - y[-1]) / s[-1]))), 1),
               "climb_m": round(float(up[up > 0].sum()), 1), "walls": len(walls),
               "waypoints_en": [[round(p.x, 1), round(p.y, 1)] for p in via],
               "points": [[float(gx(x)), float(yy) + 1.0, float(gz(n_))] for (x, n_), yy in
                          zip(xy[::3], y[::3])] + [[float(gx(xy[-1, 0])), float(y[-1]) + 1.0, float(gz(xy[-1, 1]))]]}
        out.append(run)
        print(f"{name}: {run['length_m']} m, drop {run['drop_m']} m true / {run['engine_drop_m']} m engine, "
              f"steepest 100 m {run['max_100m_slope_deg']} deg, climbs {run['climb_m']} m, {len(walls)} walls "
              f"in {time.time() - t1:.1f}s", flush=True)
        for i in walls[:10]:
            print(f"   wall at {s[i]:.0f} m ({xy[i, 0]:.1f}, {xy[i, 1]:.1f}): {y[i - 1]:.1f} -> {y[i]:.1f}")
    m["courses"] = [c for c in m["courses"] if c.get("kind") != "hand-picked"] + out
    for path in (GAME / "manifest.json", ROOT / "data" / "out" / "engine" / "manifest.json"):
        path.write_text(json.dumps(m))
    (ROOT / "data" / "out" / "runs.json").write_text(json.dumps([{k_: v for k_, v in r.items() if k_ != "points"}
                                                                for r in out], indent=1))
    print(f"Total runtime: {time.time() - t0:.0f}s")


if __name__ == "__main__":
    main()
