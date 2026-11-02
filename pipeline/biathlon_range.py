"""Choose B1's biathlon range and check its lines on the ground the game rides.

    ../.tools/env/bin/python biathlon_range.py            # the park table and the lines, ~2 min
    ../.tools/env/bin/python biathlon_range.py --lines    # the lines in game/events.json only, ~10 s

The table: every named park or playfield within NEAR_M of a run's line, tried every GRID_M at every
15 deg for the flattest footprint of FOOT_L x FOOT_W m (the mat, the 50 m lane, the targets) with no
building, water or tree in it, on the engine's heights (the city's 3x relief). The lines: the length
and climb of the event's ski loop and penalty loop in game/events.json, and how close they and the
lane come to a building or a trunk. Writes data/out/biathlon_range.json.
"""
import json
import sys
import time
from pathlib import Path

import geopandas as gpd
import numpy as np
import pyproj
import rasterio
from rasterio.features import rasterize
from scipy.ndimage import binary_dilation
from scipy.spatial import cKDTree
from shapely.geometry import LineString, Point, box

import config

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "data/out"
NEAR_M = 150.0
GRID_M = 12.0
FOOT_L, FOOT_W = 64.0, 24.0
STEP = 2  # m per cell of the grids
CLEAR_M = 2.5  # m a line keeps from a trunk's centre or a building's wall


def load():
    m = json.loads((ROOT / "game/manifest.json").read_text())
    e = next(x for x in json.loads((ROOT / "game/events.json").read_text())["events"] if x["format"] == "biathlon")
    return m, e


def grids(m):
    with rasterio.open(OUT / "dem_1m.tif") as ds:
        z = ds.read(1, out_shape=(ds.height // STEP, ds.width // STEP), resampling=rasterio.enums.Resampling.average)
        T = ds.transform * ds.transform.scale(ds.width / z.shape[1], ds.height / z.shape[0])
    y = config.engine_y(z.astype(float), m["exaggeration"])
    b = gpd.read_file(OUT / "buildings.gpkg", columns=["osm_way_id"])
    bld = rasterize(((g, 1) for g in b.geometry.buffer(3)), out_shape=z.shape, transform=T, dtype="uint8").astype(bool)
    t = np.load(OUT / "trees.npz")
    c, r = ~T * (t["e"], t["n"])
    c, r = c.astype(int), r.astype(int)
    ok = (r >= 0) & (r < z.shape[0]) & (c >= 0) & (c < z.shape[1])
    tree = np.zeros(z.shape, bool)
    tree[r[ok], c[ok]] = True
    return y, bld, binary_dilation(tree, iterations=2), T  # a crown about 5 m across


def table(m):
    t0 = time.time()
    y, bld, tree, T = grids(m)
    print(f"grids in {time.time() - t0:.0f} s")
    ox, oy = m["origin_utm10n"]
    g = gpd.read_file(ROOT / "data/work/osm.gpkg", layer="multipolygons", columns=["name", "natural", "leisure", "landuse"])
    wet = g[(g.natural == "water") | (g.landuse == "reservoir")]
    wet = rasterize(((x, 1) for x in wet.geometry.buffer(5)), out_shape=y.shape, transform=T, dtype="uint8").astype(bool)
    runs = [LineString([(p[0] + ox, oy - p[2]) for p in c["points"]]) for c in m["courses"]]
    names = [c["name"] for c in m["courses"]]
    parks = g[g.leisure.isin(["park", "pitch", "recreation_ground", "golf_course", "common"]) & g.name.notna()]
    parks = parks[parks.geometry.distance(gpd.GeoSeries(runs, crs=32610).union_all()) < NEAR_M]
    U, V = np.meshgrid(np.arange(-FOOT_L / 2, FOOT_L / 2 + 0.1, 4), np.arange(-FOOT_W / 2, FOOT_W / 2 + 0.1, 4))
    to = pyproj.Transformer.from_crs(32610, 4326, always_xy=True)
    best = {}
    for _, p in parks.iterrows():
        x0, y0, x1, y1 = p.geometry.bounds
        for e in np.arange(x0, x1, GRID_M):
            for n in np.arange(y0, y1, GRID_M):
                if not p.geometry.contains(Point(e, n)):
                    continue
                for a in np.radians(np.arange(0, 180, 15)):
                    E, N = e + U * np.cos(a) - V * np.sin(a), n + U * np.sin(a) + V * np.cos(a)
                    c, r = ~T * (E, N)
                    r, c = r.astype(int), c.astype(int)
                    if r.min() < 0 or c.min() < 0 or r.max() >= y.shape[0] or c.max() >= y.shape[1]:
                        continue
                    if bld[r, c].any() or wet[r, c].any() or tree[r, c].any():
                        continue
                    h = y[r, c].ravel()
                    A = np.c_[E.ravel() - e, N.ravel() - n, np.ones(h.size)]
                    co = np.linalg.lstsq(A, h, rcond=None)[0]
                    row = {"spread_m": round(float(np.ptp(h)), 2),
                           "tilt_deg": round(float(np.degrees(np.arctan(np.hypot(co[0], co[1])))), 2),
                           "x": round(float(e - ox)), "z": round(float(oy - n))}
                    if p["name"] not in best or row["spread_m"] < best[p["name"]]["spread_m"]:
                        ds = [q.distance(Point(e, n)) for q in runs]
                        i = int(np.argmin(ds))
                        lon, lat = to.transform(e, n)
                        row.update(park=p["name"], run=names[i], run_m=round(ds[i]), area_ha=round(p.geometry.area / 1e4, 1),
                                   lat=round(lat, 5), lon=round(lon, 5))
                        best[p["name"]] = row
    rows = sorted(best.values(), key=lambda r: r["spread_m"])
    for r in rows[:20]:
        print(f"{r['spread_m']:5.2f} m {r['tilt_deg']:5.2f} deg {r['area_ha']:6.1f} ha  {r['park']}: {r['run_m']} m from {r['run']}")
    return rows


def dense(P, step=1.0):
    P = np.asarray(P, float)
    d = np.hypot(*np.diff(P, axis=0).T)
    s = np.r_[0, np.cumsum(d)]
    u = np.arange(0, s[-1] + step, step)
    return np.c_[np.interp(u, s, P[:, 0]), np.interp(u, s, P[:, 1])], float(s[-1])


def lines(m, e):
    ox, oy = m["origin_utm10n"]
    pts = {"loop": e["loop"], "penalty": e["penalty"], "lane": [e["mat"], e["target"]]}
    xs = np.array([p[0] for v in pts.values() for p in v])
    zs = np.array([p[1] for v in pts.values() for p in v])
    x0, x1, z0, z1 = xs.min() - 20, xs.max() + 20, zs.min() - 20, zs.max() + 20
    b = gpd.read_file(OUT / "buildings.gpkg", bbox=(x0 + ox, oy - z1, x1 + ox, oy - z0), columns=["osm_way_id"])
    walls = b.geometry.union_all()
    t = np.load(OUT / "trees.npz")
    tx, tz = t["e"] - ox, oy - t["n"]
    keep = (tx > x0) & (tx < x1) & (tz > z0) & (tz < z1)
    trunks = np.c_[tx[keep], tz[keep]]
    tree = cKDTree(trunks)
    out = {}
    with rasterio.open(OUT / "dem_1m.tif") as ds:
        for name, line in pts.items():
            q, length = dense(line)
            ys = config.engine_y(np.array([v[0] for v in ds.sample(np.c_[q[:, 0] + ox, oy - q[:, 1]])], float), m["exaggeration"])
            d, i = tree.query(q)
            wall = np.array([walls.distance(Point(a + ox, oy - c)) for a, c in q])
            dy = np.diff(ys)
            out[name] = {"length_m": round(length, 1), "climb_m": round(float(dy[dy > 0].sum()), 1),
                         "low_y": round(float(ys.min()), 1), "high_y": round(float(ys.max()), 1),
                         "steepest_10m_deg": round(float(np.degrees(np.arctan(np.abs(ys[10:] - ys[:-10]).max() / 10))), 1),
                         "trunk_m": round(float(d.min()), 1), "wall_m": round(float(wall.min()), 1)}
            print(name, out[name])
            for k in np.where(d < CLEAR_M)[0]:
                print(f"  trunk at {trunks[i[k]].round(1)} from ({q[k][0]:.0f}, {q[k][1]:.0f})")
            for k in np.where(wall < CLEAR_M)[0][::4]:
                print(f"  wall near ({q[k][0]:.0f}, {q[k][1]:.0f})")
    return out


def main():
    m, e = load()
    path = OUT / "biathlon_range.json"
    report = json.loads(path.read_text()) if path.exists() else {}
    if "--lines" not in sys.argv:
        report["parks"] = table(m)
    report["lines"] = lines(m, e)
    path.write_text(json.dumps(report, indent=1))


if __name__ == "__main__":
    main()
