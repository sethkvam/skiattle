"""Horizontal check of the lidar against NGS intersection stations.

NGS triangulated the tops of towers, spires and tanks ("intersection stations")
to survey precision. For each station well above its surroundings, find the
lidar surface apex within 12 m: the centroid of DSM cells within 0.5 m of the
local maximum. The offset to the NGS position measures the lidar's absolute
horizontal accuracy, independent of OSM and NAIP.
Pass: median offset <= 1 m, every station <= 2 m.
"""
import json

import numpy as np
import rasterio
from pyproj import Transformer

from config import CRS, OUT, RAW

STATIONS = ["SY4314", "SY4513", "SY4467", "SY3856", "SY4621", "SY4623", "SY3864", "SY4528",
            "SY4442", "SY4002", "SY3981", "SY4339", "SY4316", "SY4413", "SY4242", "SY4398", "SY4816"]
SEARCH = 12


def main():
    marks = {m["pid"]: m for m in json.loads((RAW / "ngs" / "marks.json").read_text())}
    to_utm = Transformer.from_crs(4326, CRS, always_xy=True)
    rows = []
    with rasterio.open(OUT / "dsm_1m.tif") as dsm, rasterio.open(OUT / "dem_1m.tif") as dem:
        for pid in STATIONS:
            m = marks[pid]
            e, n = to_utm.transform(float(m["lon"]), float(m["lat"]))
            win = rasterio.windows.from_bounds(e - SEARCH, n - SEARCH, e + SEARCH, n + SEARCH, dsm.transform)
            a = dsm.read(1, window=win)
            g = dem.read(1, window=win)
            tr = dsm.window_transform(win)
            rr, cc = np.mgrid[0:a.shape[0], 0:a.shape[1]]
            xs, ys = rasterio.transform.xy(tr, rr.ravel(), cc.ravel())
            xs, ys = np.array(xs).reshape(a.shape), np.array(ys).reshape(a.shape)
            inside = np.hypot(xs - e, ys - n) <= SEARCH
            a = np.where(inside, a, -9999)
            top = a.max()
            prominence = top - np.median(g[inside])
            if prominence < 12:  # too low above ground to have a distinct apex
                continue
            sel = a >= top - 0.5
            ae, an = xs[sel].mean(), ys[sel].mean()
            rows.append({"pid": pid, "name": m["name"], "dx_e_m": round(ae - e, 2), "dy_n_m": round(an - n, 2),
                         "offset_m": round(float(np.hypot(ae - e, an - n)), 2),
                         "lidar_top_m": round(float(top), 2), "ngs_top_m": m["orthoHt"].strip() or None,
                         "height_above_ground_m": round(float(prominence), 1)})
    off = np.array([r["offset_m"] for r in rows])
    report = {"stations": rows, "n": len(rows), "median_offset_m": round(float(np.median(off)), 2),
              "max_offset_m": round(float(off.max()), 2),
              "mean_vector_m": [round(float(np.mean([r["dx_e_m"] for r in rows])), 2),
                                round(float(np.mean([r["dy_n_m"] for r in rows])), 2)],
              "pass": bool(np.median(off) <= 1.0 and off.max() <= 2.0)}
    (OUT / "verify_towers.json").write_text(json.dumps(report, indent=2))
    for r in rows:
        print(r)
    print({k: v for k, v in report.items() if k != "stations"})


if __name__ == "__main__":
    main()
