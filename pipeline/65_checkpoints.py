"""Checkpoints for the in-engine verification (game/checkpoints.json).

ngs:    NGS benchmarks with adjusted NAVD88 heights, set flush with the ground
        (concrete monuments, pavement, rods, pipes; no posts, buildings, bridges,
        walls). Their horizontal positions are adjusted or scaled; only the
        height is tested.
slopes: 3000 random points on >15 % slopes inside the city with the master DEM
        height and gradient there. A horizontal shift (dx, dy) in the engine
        import shows up as residual = gradient . (dx, dy), which least squares
        recovers.
needle: NGS SY4314 Space Needle intersection station, for the engine mesh apex.

Reads game/manifest.json (run after 50_export_engine.py): ground points inside its
terrain fills, and buildings it rebuilt as landmark models, are not checkpoints.
"""
import json

import geopandas as gpd
import numpy as np
import rasterio
from pyproj import Transformer
from shapely.geometry import Point, Polygon
from shapely.ops import unary_union

from config import CRS, NEEDLE_LON_LAT, ORIGIN_E, ORIGIN_N, OUT, RAW, ROOT, WORK

FLUSH = ("7 =", "31 =", "59 =", "17 =", "2 =", "15 =", "50 =", "46 =", "49 =", "57 =", "21 =", "4 =")


def bilinear(src, e, n):
    """Master DEM at exact coordinates (pixel centres at +0.5 m)."""
    c = (e - src.bounds.left) - 0.5
    r = (src.bounds.top - n) - 0.5
    c0, r0 = int(np.floor(c)), int(np.floor(r))
    a = src.read(1, window=rasterio.windows.Window(c0, r0, 2, 2)).astype(float)
    fc, fr = c - c0, r - r0
    return (a[0, 0] * (1 - fc) * (1 - fr) + a[0, 1] * fc * (1 - fr) + a[1, 0] * (1 - fc) * fr + a[1, 1] * fc * fr)


def main():
    to_utm = Transformer.from_crs(4326, CRS, always_xy=True)
    city = gpd.read_file(WORK / "aoi.gpkg").to_crs(CRS).geometry.iloc[0]
    manifest = json.loads((ROOT / "game" / "manifest.json").read_text())
    fills = unary_union([Polygon(f["ring"]) for f in manifest.get("terrain_fills", [])])
    city = city.difference(fills)
    marks = json.loads((RAW / "ngs" / "marks.json").read_text())
    out = {"origin_utm10n": [ORIGIN_E, ORIGIN_N], "ngs": [], "slopes": []}
    with rasterio.open(OUT / "dem_1m.tif") as dem:
        for m in marks:
            if m["vertSource"].strip() not in ("ADJUSTED", "GPS OBS") or not m["orthoHt"].strip():
                continue
            if not m["setting"].startswith(FLUSH) or "BRIDGE" in m["name"].upper():
                continue
            if m["condition"].strip().upper() in ("MARK NOT FOUND", "DESTROYED", "POOR", "NOT FOUND"):
                continue
            e, n = to_utm.transform(float(m["lon"]), float(m["lat"]))
            if not city.contains(Point(e, n)):
                continue
            out["ngs"].append({"pid": m["pid"], "name": m["name"], "e": e, "n": n,
                               "x": e - ORIGIN_E, "z": ORIGIN_N - n, "ngs_h": float(m["orthoHt"]),
                               "dem_h": round(bilinear(dem, e, n), 3), "setting": m["setting"][:40],
                               "pos_source": m["posSource"]})

        rng = np.random.default_rng(1)
        minx, miny, maxx, maxy = city.bounds
        while len(out["slopes"]) < 3000:
            e, n = rng.uniform(minx + 10, maxx - 10), rng.uniform(miny + 10, maxy - 10)
            if not city.contains(Point(e, n)):
                continue
            h = bilinear(dem, e, n)
            ge = (bilinear(dem, e + 2, n) - bilinear(dem, e - 2, n)) / 4
            gn = (bilinear(dem, e, n + 2) - bilinear(dem, e, n - 2)) / 4
            if np.hypot(ge, gn) < 0.15 or h < 2:
                continue
            out["slopes"].append({"x": e - ORIGIN_E, "z": ORIGIN_N - n, "dem_h": round(h, 3),
                                  "ge": round(ge, 4), "gn": round(gn, 4)})

    # Building probes: single-prism buildings (no lidar tiers), a point well inside
    # the footprint, and the roof the engine should report there.
    b = gpd.read_file(OUT / "buildings.gpkg")
    own = np.zeros(len(b), bool)
    own[manifest.get("replaced_building_rows", [])] = True    # landmark models, not extruded prisms
    single = b[~b.osm_way_id.duplicated(keep=False) & (b.height >= 6) & (b.area >= 150) & ~own]
    probes = single.sample(300, random_state=3)
    out["buildings"] = []
    for _, r in probes.iterrows():
        inner = r.geometry.buffer(-2.0)
        if inner.is_empty:
            continue
        p = inner.representative_point()
        out["buildings"].append({"x": p.x - ORIGIN_E, "z": ORIGIN_N - p.y, "base": r.base, "uphill": r.uphill,
                                 "height": r.height})

    prof = json.loads((OUT / "space_needle_profile.json").read_text())
    e, n = to_utm.transform(*NEEDLE_LON_LAT)
    out["needle"] = {"ngs_e": e, "ngs_n": n, "ngs_top_h": 226.9, "ground_m": prof["ground_m"]}
    (ROOT / "game" / "checkpoints.json").write_text(json.dumps(out))
    print(f"{len(out['ngs'])} NGS ground benchmarks, {len(out['slopes'])} slope points")


if __name__ == "__main__":
    main()
