"""Rebuild the Space Needle as a lathe from its own lidar returns.

An extruded footprint cannot represent the waist, saucer and spire. Instead,
take every full-density lidar return within 30 m of the tower axis, find the
axis from the highest returns, and record the outer radius in 1 m height bins.
Writes data/out/space_needle_profile.json (axis E/N, base, list of [z, r]).
"""
import json

import numpy as np
import pdal
from pyproj import Transformer

from config import CRS, EPT_URL, NEEDLE_LON_LAT, OUT

NGS_LON, NGS_LAT = NEEDLE_LON_LAT
RADIUS = 32.0


def main():
    to_utm = Transformer.from_crs(4326, CRS, always_xy=True)
    e0, n0 = to_utm.transform(NGS_LON, NGS_LAT)
    to3857 = Transformer.from_crs(CRS, "EPSG:3857", always_xy=True)
    xs, ys = zip(*(to3857.transform(e0 + dx, n0 + dy) for dx in (-RADIUS, RADIUS) for dy in (-RADIUS, RADIUS)))
    p = pdal.Pipeline(json.dumps([
        {"type": "readers.ept", "filename": EPT_URL,
         "bounds": f"([{min(xs)},{max(xs)}],[{min(ys)},{max(ys)}])"},
        # Class 18 (high noise) also holds genuine returns off the top-house rim;
        # the per-bin support threshold below is what rejects the real noise.
        {"type": "filters.expression", "expression": "Classification != 7"},
        {"type": "filters.reprojection", "in_srs": "EPSG:3857", "out_srs": CRS},
    ]))
    p.execute()
    a = p.arrays[0]
    x, y, z = a["X"], a["Y"], a["Z"]
    ground = np.median(z[(a["Classification"] == 2) & (np.hypot(x - e0, y - n0) > 25)])

    # The axis is the centroid of the saucer (the widest, best-sampled ring).
    top = z.max()
    saucer = (z > ground + 150) & (z < ground + 165)
    ex, ny = float(x[saucer].mean()), float(y[saucer].mean())
    r = np.hypot(x - ex, y - ny)
    keep = r < RADIUS
    x, y, z, r = x[keep], y[keep], z[keep], r[keep]

    zs = np.arange(np.floor(ground), np.ceil(top) + 1, 1.0)
    rad = np.full(len(zs), np.nan)
    for i, zb in enumerate(zs):
        rb = np.sort(r[(z >= zb) & (z < zb + 1)])
        # The spire is thin and sparsely hit; everything else needs real support.
        if rb.size >= (3 if zb > top - 25 else 20):
            # Outer envelope (the silhouette): 10th-largest radius in dense bins, 3rd
            # in sparse ones. A percentile would be dragged inward by roof returns.
            rad[i] = rb[-10] if rb.size >= 50 else rb[-3]
    # Airborne lidar cannot see under the top house: bins hidden by the overhang
    # keep the radius of the structure below them (the waist), not a guess.
    for i in range(1, len(rad)):
        if np.isnan(rad[i]):
            rad[i] = rad[i - 1]
    prof = np.column_stack([zs + 0.5, rad])

    # Below the top house the tower is open: three leg pairs around an elevator
    # core (too close to the legs at the waist for the lidar to separate). Leg
    # returns are the outer ones (beyond 60 % of the envelope radius); their
    # azimuths folded onto 120 degrees give the pairs' common phase.
    env = np.interp(z, prof[:, 0], prof[:, 1])
    hgt = z - ground
    legs = (hgt > 25) & (hgt < 110) & (r > 0.6 * env)
    az = np.degrees(np.arctan2(x[legs] - ex, y[legs] - ny)) % 120.0     # bearing from north
    hist, edges = np.histogram(az, bins=60, range=(0, 120))
    hist = np.convolve(np.concatenate([hist[-3:], hist, hist[:3]]), np.ones(5) / 5, mode="same")[3:-3]
    phase = float((edges[hist.argmax()] + 1.0) % 120.0)
    out = {
        "leg_bearings_deg": [round(phase + 120.0 * i, 1) for i in range(3)],
        "leg_points": int(legs.sum()),
        "axis_e": round(ex, 2), "axis_n": round(ny, 2), "ground_m": round(float(ground), 2),
        "top_m": round(float(top), 2), "points": int(len(z)),
        "ngs_offset_m": round(float(np.hypot(ex - e0, ny - n0)), 2),
        "profile": prof.round(2).tolist(),
    }
    (OUT / "space_needle_profile.json").write_text(json.dumps(out))
    print({k: v for k, v in out.items() if k != "profile"})
    print("radius at heights above ground:",
          {int(h - ground): round(rr, 1) for h, rr in prof[::15]})


if __name__ == "__main__":
    main()
