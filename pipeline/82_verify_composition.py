"""Landmark order from famous viewpoints under the engine's vertical transform.

From each viewpoint, every structure over 100 m (plus the Space Needle) gets
the elevation angle of its top: true scale vs. engine (ground x k, structures
by config.structure_top). Spearman rank correlation of the two angle lists
says how well the skyline order survives; the Space Needle's rank is reported
too. Tower scales 1 / 1.5 / 2 / 3 are scored so the chosen one can be compared.
Writes data/out/verify_composition.json.
"""
import json
import math
import sys

import geopandas as gpd
import numpy as np
import rasterio
from pyproj import Transformer
from scipy.stats import spearmanr

from config import CRS, OUT, PUGET_MSL, ROOT, engine_y, structure_scale, structure_top

VIEWPOINTS = {"Kerry Park": (-122.360143, 47.629427, 1.6), "Hamilton Viewpoint Park": (-122.3866, 47.5946, 1.6),
              "Dr. Jose Rizal Park": (-122.3170, 47.5903, 1.6), "Elliott Bay ferry": (-122.3660, 47.6000, 12.0)}
SCALES = (1.0, 1.5, 2.0, 3.0)


def main():
    m = json.loads((ROOT / "game" / "manifest.json").read_text())
    k, chosen = m["exaggeration"], m["tower_scale"]
    to = Transformer.from_crs(4326, CRS, always_xy=True)
    b = gpd.read_file(OUT / "buildings.gpkg", columns=["name", "height", "base", "uphill"])
    b = b[b.height > 100]
    prof = json.loads((OUT / "space_needle_profile.json").read_text())
    g, top = prof["ground_m"], prof["top_m"]
    c = b.geometry.centroid
    pts = [{"name": "Space Needle", "e": prof["axis_e"], "n": prof["axis_n"], "true": top,
            **{s: engine_y(g, k) + float(structure_scale(top - g, s)) * (top - g) for s in SCALES}}]
    for nm, x, y, base, up, h in zip(b.name.fillna("?"), c.x, c.y, b.base, b.uphill, b.height):
        pts.append({"name": nm, "e": x, "n": y, "true": base + h,
                    **{s: float(structure_top(base, up, h, k, s)) for s in SCALES}})
    out = {"exaggeration": k, "tower_scale": chosen, "structures": len(pts), "viewpoints": {}}
    with rasterio.open(OUT / "dem_1m.tif") as dem:
        for view, (lon, lat, eye_up) in VIEWPOINTS.items():
            e, n = to.transform(lon, lat)
            ground = max(float(next(dem.sample([(e, n)]))[0]), PUGET_MSL)
            d = np.array([math.hypot(p["e"] - e, p["n"] - n) for p in pts])
            true = np.degrees(np.arctan((np.array([p["true"] for p in pts]) - ground - eye_up) / d))
            res = {}
            for s in SCALES:
                eng = np.degrees(np.arctan((np.array([p[s] for p in pts]) - engine_y(ground, k) - eye_up) / d))
                res[str(s)] = {"spearman": round(float(spearmanr(true, eng)[0]), 3),
                               "needle_rank": int((eng > eng[0]).sum() + 1)}
            out["viewpoints"][view] = {"needle_rank_true": int((true > true[0]).sum() + 1), "tower_scale": res}
    (OUT / "verify_composition.json").write_text(json.dumps(out, indent=1))
    for view, r in out["viewpoints"].items():
        cells = " / ".join(f'{v["spearman"]:.2f} (Needle {v["needle_rank"]})' for v in r["tower_scale"].values())
        print(f"{view:24s} true Needle rank {r['needle_rank_true']:3d} | towers {'/'.join(map(str, SCALES))}: {cells}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
