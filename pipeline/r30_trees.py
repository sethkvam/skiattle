"""Individual trees for each ski area from its canopy height -> data/resorts/<key>/out/trees.npz.

usage: r30_trees.py [baker|stevens|crystal ...]

The method is Seattle's (35_trees.py): canopy height = surface - ground, tree tops are local
maxima of the smoothed canopy at least MIN_H tall, crowns the marker-controlled watershed basins
around them, crown radius sqrt(area / pi). Masked first: OSM buildings (+1.5 m), water, and a
4 m band either side of every lift line, whose towers and cables stand in the first returns.

There is no NAIP vegetation test here: away from the base areas nothing tall stands in the
forest but trees, and the masks above take out what does. Every tree is drawn as the snow-laden
conifer: the forests of all three areas are subalpine fir, mountain hemlock, Pacific silver fir
and Alaska yellow-cedar.

Writes trees.npz (e, n, height, radius, ground; true metres) and trees_check.json. Where r20_lidar.py
kept the Meta/WRI canopy map beside first returns (Baker), trees_check.json also checks the lidar's trees
against the ones the same detector finds in the canopy map, over the cells with first returns: count,
heights, cover, and the height difference at tree tops within 3 m of each other.
"""
import json
import sys
import time

import geopandas as gpd
import numpy as np
import rasterio
from rasterio.features import rasterize
from rasterio.windows import Window
from scipy import ndimage
from skimage.feature import peak_local_max
from skimage.segmentation import watershed

from resorts import Resort, keys

BLOCK, HALO = 2000, 40
MIN_H, MAX_H = 4.0, 80.0     # the Cascades' old growth reaches 70 m
LIFT_CLEAR = 4.0
NODATA = -9999.0


def masks(r, shape, transform):
    osm = r.work / "osm.gpkg"
    geoms = []
    for layer, buf in (("buildings", 1.5), ("water", 0.0), ("lifts", LIFT_CLEAR)):
        try:
            g = gpd.read_file(osm, layer=layer)
        except ValueError:
            continue
        geoms += [x.buffer(buf) if buf else x for x in g.geometry if x is not None]
    if not geoms:
        return np.zeros(shape, bool)
    return rasterize(((g, 1) for g in geoms), out_shape=shape, transform=transform, dtype="uint8") > 0


def read(src, win):
    return src.read(1, window=win, boundless=True, fill_value=NODATA)


def find_trees(dem, surface, mask_all):
    """Tree tops and crowns where `surface(window)` stands over the ground -> rows (e, n, height, radius, ground)."""
    out = []
    H, W = dem.height, dem.width
    for by in range(0, H, BLOCK):
        for bx in range(0, W, BLOCK):
            win = Window(bx - HALO, by - HALO, BLOCK + 2 * HALO, BLOCK + 2 * HALO)
            a = read(dem, win)
            s = surface(win)
            m = np.zeros(a.shape, bool)
            i0, j0 = max(by - HALO, 0), max(bx - HALO, 0)
            i1, j1 = min(by + BLOCK + HALO, H), min(bx + BLOCK + HALO, W)
            m[i0 - (by - HALO):i1 - (by - HALO), j0 - (bx - HALO):j1 - (bx - HALO)] = mask_all[i0:i1, j0:j1]
            valid = (a != NODATA) & (s != NODATA)
            chm = np.where(valid & ~m, s - a, 0.0).astype(np.float32)
            chm[(chm < 0) | (chm > MAX_H + 20)] = 0
            sm = ndimage.gaussian_filter(chm, 1.0)
            peaks = peak_local_max(sm, min_distance=2, threshold_abs=MIN_H, exclude_border=False)
            if not len(peaks):
                continue
            markers = np.zeros(a.shape, np.int32)
            markers[peaks[:, 0], peaks[:, 1]] = np.arange(1, len(peaks) + 1)
            lab = watershed(-sm, markers, mask=sm > 2.0)
            area = ndimage.sum_labels(np.ones_like(sm), lab, np.arange(1, len(peaks) + 1))
            h = sm[peaks[:, 0], peaks[:, 1]]
            core = ((peaks[:, 0] >= HALO) & (peaks[:, 0] < HALO + BLOCK) & (peaks[:, 1] >= HALO)
                    & (peaks[:, 1] < HALO + BLOCK))
            ok = core & (h <= MAX_H) & (area >= 4)
            rad = np.clip(np.sqrt(area / np.pi), 1.0, 0.45 * h + 1.0)
            tr = dem.window_transform(win)
            xs, ys = rasterio.transform.xy(tr, peaks[ok, 0], peaks[ok, 1])
            out.append(np.column_stack([xs, ys, h[ok], rad[ok], a[peaks[ok, 0], peaks[ok, 1]]]))
    return np.vstack(out) if out else np.zeros((0, 5))


def check_vs_canopy_map(r, dem, mask_all, t):
    """The lidar's trees against the ones the Meta/WRI canopy map gives the same detector, over the
    cells that have first returns (the canopy map only stands in elsewhere)."""
    from scipy.spatial import cKDTree
    with rasterio.open(r.out / "canopy_map_1m.tif") as cm, rasterio.open(r.work / "dsm.vrt") as fr, \
            rasterio.open(r.out / "dsm_1m.tif") as dsm:
        def map_surface(win):
            a = read(dem, win)
            return np.where(a == NODATA, NODATA, a + read(cm, win))

        m = find_trees(dem, map_surface, mask_all)
        first = fr.read(1) != NODATA
        canopy = np.where(mask_all, 0, cm.read(1))
        chm_lidar = np.where(mask_all, 0, dsm.read(1) - dem.read(1))
    x0, y1 = r.aoi[0], r.aoi[3]

    def on_lidar(rows):
        i = np.clip((y1 - rows[:, 1]).astype(int), 0, first.shape[0] - 1)
        j = np.clip((rows[:, 0] - x0).astype(int), 0, first.shape[1] - 1)
        return rows[first[i, j]]

    a, b = on_lidar(t), on_lidar(m)
    d, k = cKDTree(b[:, :2]).query(a[:, :2], distance_upper_bound=3.0)
    hit = np.isfinite(d)
    dh = b[k[hit], 2] - a[hit, 2]
    # the map's tallest within 3 m of each lidar tree top: does it see a tree there, and how tall?
    tall = ndimage.maximum_filter(canopy, 7)[(y1 - a[:, 1]).astype(int), (a[:, 0] - x0).astype(int)]
    return {"area_km2": round(float(first.sum()) / 1e6, 1),
            "trees_lidar": int(len(a)), "trees_canopy_map": int(len(b)),
            "median_height_m": [round(float(np.median(a[:, 2])), 1), round(float(np.median(b[:, 2])), 1)],
            "p95_height_m": [round(float(np.percentile(a[:, 2], 95)), 1), round(float(np.percentile(b[:, 2], 95)), 1)],
            "cover_over_2m": [round(float((chm_lidar[first] > 2).mean()), 3), round(float((canopy[first] > 2).mean()), 3)],
            "map_at_lidar_tops": {"median_map_minus_lidar_m": round(float(np.median(tall - a[:, 2])), 1),
                                  "share_map_under_2m": round(float((tall < 2).mean()), 3)},
            "lidar_trees_with_a_map_tree_within_3m": round(float(hit.mean()), 3),
            "matched_height_map_minus_lidar_m": {"median": round(float(np.median(dh)), 1),
                                                 "mad": round(float(np.median(np.abs(dh - np.median(dh)))), 1)},
            "pairs": "[lidar, canopy map]"}


def main():
    for key in keys(sys.argv[1:]):
        r = Resort(key)
        t0 = time.time()
        src = json.loads((r.out / "lidar.json").read_text())
        with rasterio.open(r.out / "dem_1m.tif") as dem, rasterio.open(r.out / "dsm_1m.tif") as dsm:
            mask_all = masks(r, (dem.height, dem.width), dem.transform)
            t = find_trees(dem, lambda win: read(dsm, win), mask_all)
            np.savez_compressed(r.out / "trees.npz", e=t[:, 0], n=t[:, 1], height=t[:, 2].astype(np.float32),
                                radius=t[:, 3].astype(np.float32), ground=t[:, 4].astype(np.float32))
            rep = {"trees": int(len(t)), "median_height_m": round(float(np.median(t[:, 2])), 1),
                   "p95_height_m": round(float(np.percentile(t[:, 2], 95)), 1),
                   "median_crown_radius_m": round(float(np.median(t[:, 3])), 2),
                   "canopy_source": src.get("canopy", "first returns of " + src["source"]["project"])}
            if (r.out / "canopy_map_1m.tif").exists() and (r.work / "dsm.vrt").exists():
                rep["vs_canopy_map"] = check_vs_canopy_map(r, dem, mask_all, t)
        rep["seconds"] = round(time.time() - t0, 1)
        (r.out / "trees_check.json").write_text(json.dumps(rep, indent=1))
        print(f"{key}: {rep}", flush=True)


if __name__ == "__main__":
    main()
