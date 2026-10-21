"""Measure water-surface heights from lidar returns over open water.

Only DSM cells more than 50 m from any building, pier or bridge count, so boats
at moorings, houseboats, docks and the floating bridges drop out. Water-surface
returns then form a tight peak and the histogram mode is the level.

Lake Washington, Lake Union, Portage Bay, the Ship Canal and Salmon Bay are one
pool above the Ballard Locks, so they get a single pooled level. The spread of
their individual levels around it is the consistency check. Expected: inside
the USACE operating band of 16.8-18.8 ft NAVD88 (5.12-5.73 m).
"""
import json

import geopandas as gpd
import numpy as np
import rasterio
from rasterio.features import rasterize
from scipy import ndimage

from config import CRS, OUT, WORK, XMAX, XMIN, YMAX, YMIN

PUGET_MSL = 1.309  # NAVD88 m, NOAA 9447130 (Seattle) 1983-2001 epoch
LOCKS_POOL = {"Lake Washington", "Lake Union", "Portage Bay", "Lake Washington Ship Canal", "Salmon Bay",
              "Union Bay", "Montlake Cut"}
# Below the Locks the water is tidal; a single lidar snapshot catches one tide.
TIDAL = {"Duwamish River", "Cowley Cove", "Elliott Bay", "Shilshole Bay"}
R = 2.0
CLEAR = 50.0


def mode(v):
    hist, edges = np.histogram(v, bins=np.arange(np.floor(v.min()), np.ceil(v.max()) + 0.05, 0.05))
    return float(edges[hist.argmax()] + 0.025)


def main():
    water = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["name"],
                          where="natural='water' OR landuse='reservoir'").to_crs(CRS)
    named = water[water["name"].notna()].dissolve(by="name").reset_index()
    named = named[named.area > 50_000]
    structures = gpd.read_file(OUT / "buildings.gpkg", columns=["height"]).geometry
    piers = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["man_made"],
                          where="man_made IN ('pier','breakwater') OR other_tags LIKE '%\"bridge\"%'").to_crs(CRS).geometry
    bridges = gpd.read_file(WORK / "osm.gpkg", layer="lines", columns=["man_made"],
                            where="other_tags LIKE '%\"bridge\"=>\"yes\"%' OR man_made='pier'").to_crs(CRS).geometry.buffer(15)

    shape = (int((YMAX - YMIN) / R), int((XMAX - XMIN) / R))
    a = np.empty(shape, np.float32)
    f = int(R)
    with rasterio.open(OUT / "dsm_1m.tif") as dsm:
        for r0 in range(0, shape[0], 1000):  # max-reduce 1 m -> 2 m in strips
            r1 = min(r0 + 1000, shape[0])
            s = dsm.read(1, window=rasterio.windows.Window(0, r0 * f, shape[1] * f, (r1 - r0) * f))
            a[r0:r1] = s.reshape(r1 - r0, f, shape[1], f).max(axis=(1, 3))
        tr = dsm.transform * dsm.transform.scale(R, R)
    blocked = rasterize(((g, 1) for g in list(structures) + list(piers) + list(bridges) if g is not None),
                        out_shape=shape, transform=tr, dtype="uint8")
    clear = ndimage.distance_transform_edt(blocked == 0) * R > CLEAR

    levels, pooled = {}, []
    for _, row in named.iterrows():
        m = rasterize([(row.geometry.buffer(-20), 1)], out_shape=shape, transform=tr, dtype="uint8").astype(bool)
        v = a[m & clear & (a > -9000)]
        if v.size < 100:
            continue
        levels[row["name"]] = {"surface_m": round(mode(v), 2), "returns": int(v.size)}
        if row["name"] in LOCKS_POOL:
            pooled.append(v)
    pool = round(mode(np.concatenate(pooled)), 2)
    spread = {k: round(v["surface_m"] - pool, 2) for k, v in levels.items() if k in LOCKS_POOL}
    for k in levels:
        if k in LOCKS_POOL:
            levels[k]["surface_m"] = pool  # one level for one pool
        if k in TIDAL:
            levels[k] = {"surface_m": PUGET_MSL, "tidal": True}  # rendered by the Puget Sound plane
    levels["Puget Sound (NOAA 9447130 MSL)"] = {"surface_m": PUGET_MSL}
    report = {"levels": levels, "locks_pool_m": pool, "locks_pool_member_offsets_m": spread,
              "usace_band_navd88_m": [5.12, 5.73], "pool_in_usace_band": 5.12 <= pool <= 5.73}
    (OUT / "water_levels.json").write_text(json.dumps(levels, indent=2))
    (OUT / "verify_water.json").write_text(json.dumps(report, indent=2))
    print(json.dumps(report, indent=1))


if __name__ == "__main__":
    main()
