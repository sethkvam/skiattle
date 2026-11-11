"""Horizontal check of the lidar against NGS intersection stations.

NGS triangulated the tops of towers, spires and tanks ("intersection stations")
to survey precision. For each station, the lidar apex is the DSM peak nearest
the station within SEARCH m: a cell that is the highest within PEAK_R m of it and
stands at least 12 m above the ground round the station. The apex position is
the centroid of the peak's plateau (connected cells within 0.5 m of its top).
The offset to the NGS position measures the lidar's absolute horizontal
accuracy, independent of OSM and NAIP. A taller roof or tree more than PEAK_R m
away no longer takes the station's place (Harborview's tower apex has a higher
rooftop 8 m west, Magnolia Presbyterian's spire a tree 11 m away).

Self-test: every station displaced 3 m in eight directions must read as
displaced (median offset >= 2.5 m), so the nearest-peak rule cannot pass by
finding some peak next to any point.
Pass: median offset <= 1 m, every station <= 2 m, and the self-test. A station in EXCLUDED is measured and
reported, not scored.
"""
import json

import numpy as np
import rasterio
from pyproj import Transformer
from scipy import ndimage

from config import CRS, OUT, RAW

STATIONS = ["SY4314", "SY4513", "SY4467", "SY3856", "SY4621", "SY4623", "SY3864", "SY4528",
            "SY4442", "SY4002", "SY3981", "SY4339", "SY4316", "SY4413", "SY4242", "SY4398", "SY4816"]
EXCLUDED = {"SY4316": "last recovered 1940; structure gone"}
SEARCH = 12
PEAK_R = 6
PAD = SEARCH + PEAK_R + 2
DISK = np.hypot(*np.mgrid[-PEAK_R:PEAK_R + 1, -PEAK_R:PEAK_R + 1]) <= PEAK_R


def apex(dsm, dem, e, n, min_h=12.0):
    """(apex east, north, top, height above ground) of the nearest peak, or None."""
    win = rasterio.windows.from_bounds(e - PAD, n - PAD, e + PAD, n + PAD, dsm.transform)
    a, g = dsm.read(1, window=win, boundless=True, fill_value=-9999), dem.read(1, window=win, boundless=True, fill_value=-9999)
    tr = dsm.window_transform(win)
    rr, cc = np.mgrid[0:a.shape[0], 0:a.shape[1]]
    xs, ys = rasterio.transform.xy(tr, rr.ravel(), cc.ravel())
    xs, ys = np.array(xs).reshape(a.shape), np.array(ys).reshape(a.shape)
    d = np.hypot(xs - e, ys - n)
    ground = float(np.median(g[(d <= SEARCH) & (g > -9000)]))
    peak = (a == ndimage.maximum_filter(a, footprint=DISK)) & (a - ground >= min_h) & (d <= SEARCH)
    if not peak.any():
        return None
    i, j = np.unravel_index(np.argmin(np.where(peak, d, np.inf)), a.shape)
    top = float(a[i, j])
    lab, _ = ndimage.label(a >= top - 0.5)
    sel = lab == lab[i, j]
    return float(xs[sel].mean()), float(ys[sel].mean()), top, top - ground


def main():
    marks = {m["pid"]: m for m in json.loads((RAW / "ngs" / "marks.json").read_text())}
    to_utm = Transformer.from_crs(4326, CRS, always_xy=True)
    rows, shifted, below = [], [], []
    with rasterio.open(OUT / "dsm_1m.tif") as dsm, rasterio.open(OUT / "dem_1m.tif") as dem:
        for pid in STATIONS:
            m = marks[pid]
            e, n = to_utm.transform(float(m["lon"]), float(m["lat"]))
            r = apex(dsm, dem, e, n)
            if r is None:  # nothing 12 m above the ground: no distinct apex; reported, not scored
                low = apex(dsm, dem, e, n, min_h=5.0)
                if low is not None:
                    below.append({"pid": pid, "name": m["name"], "offset_m": round(float(np.hypot(low[0] - e, low[1] - n)), 2),
                                  "height_above_ground_m": round(low[3], 1)})
                continue
            ae, an, top, prominence = r
            rows.append({"pid": pid, "name": m["name"], "dx_e_m": round(ae - e, 2), "dy_n_m": round(an - n, 2),
                         "offset_m": round(float(np.hypot(ae - e, an - n)), 2),
                         "lidar_top_m": round(top, 2), "ngs_top_m": m["orthoHt"].strip() or None,
                         "height_above_ground_m": round(prominence, 1)})
            for b in np.radians(np.arange(0, 360, 45)):
                se, sn = e + 3 * np.sin(b), n + 3 * np.cos(b)
                s = apex(dsm, dem, se, sn)
                if s is not None:
                    shifted.append(float(np.hypot(s[0] - se, s[1] - sn)))
    off = np.array([r["offset_m"] for r in rows if r["pid"] not in EXCLUDED])
    self_test = {"displacement_m": 3.0, "cases": len(shifted), "median_offset_m": round(float(np.median(shifted)), 2),
                 "pass": bool(np.median(shifted) >= 2.5)}
    report = {"stations": rows, "n": len(rows), "median_offset_m": round(float(np.median(off)), 2),
              "max_offset_m": round(float(off.max()), 2),
              "mean_vector_m": [round(float(np.mean([r["dx_e_m"] for r in rows])), 2),
                                round(float(np.mean([r["dy_n_m"] for r in rows])), 2)],
              "self_test": self_test, "below_12m_not_scored": below, "excluded": EXCLUDED,
              "pass": bool(np.median(off) <= 1.0 and off.max() <= 2.0 and self_test["pass"])}
    (OUT / "verify_towers.json").write_text(json.dumps(report, indent=2))
    for r in rows:
        print(r)
    print({k: v for k, v in report.items() if k != "stations"})


if __name__ == "__main__":
    main()
