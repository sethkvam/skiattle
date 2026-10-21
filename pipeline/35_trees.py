"""Individual trees from the lidar canopy height model -> data/out/trees.npz.

CHM = DSM (first returns) - DEM. Tree tops are local maxima of the smoothed CHM
at least MIN_H tall, and crowns are the watershed basins around them
(marker-controlled watershed, the usual individual-tree segmentation of a CHM).
A crown counts as a tree only if NAIP says it is vegetation (mean NDVI >=
MIN_NDVI, leaf-on summer imagery), which rejects cranes, containers, masts and
buildings missing from OSM. Building footprints (+1.5 m) and water are masked first.

Each tree keeps its top position (UTM 10N), height above ground (true scale),
crown radius sqrt(area / pi) and ground height.
"""
import json
import socket
import time
import urllib.request
from concurrent.futures import ThreadPoolExecutor

import geopandas as gpd
import numpy as np
import rasterio
from rasterio.features import rasterize
from rasterio.windows import Window
from scipy import ndimage
from shapely.geometry import box
from skimage.feature import peak_local_max
from skimage.segmentation import watershed

from config import OUT, RAW, WORK, XMAX, XMIN, YMAX, YMIN

NAIP = ("https://imagery.nationalmap.gov/arcgis/rest/services/USGSNAIPImagery/ImageServer/exportImage"
        "?bbox={x0},{y0},{x1},{y1}&bboxSR=32610&imageSR=32610&size={n},{n}&format=tiff&pixelType=U8"
        "&bandIds=0,3&renderingRule=%7B%22rasterFunction%22%3A%22None%22%7D&f=json")
NAIP_RES = 2.0
# Metres per request (1000 px). Streamed exportImage responses are routinely cut
# off a few kB short of the end, so the export is written server-side (f=json
# returns its link) and fetched with HTTP range resume. Tiles already on disk
# from a run with a bigger tile size are kept and cover their area.
NAIP_TILE = 2000
BLOCK, HALO = 2000, 40
MIN_H, MAX_H = 5.0, 70.0     # Seattle's tallest trees are ~60 m; cranes and masts go higher
MIN_NDVI = 0.15
NODATA = -9999.0


def fetch_resumable(url, path, tries=10):
    """GET url into path, resuming with HTTP Range after a dropped connection."""
    total = None
    for _ in range(tries):
        have = path.stat().st_size if path.exists() else 0
        if total is not None and have >= total:
            return
        req = urllib.request.Request(url, headers={"Range": f"bytes={have}-"} if have else {})
        try:
            with urllib.request.urlopen(req) as r, open(path, "ab") as f:
                if total is None:
                    total = have + int(r.headers["Content-Length"])
                while chunk := r.read(65536):
                    f.write(chunk)
        except OSError:
            time.sleep(2)
    if total is None or path.stat().st_size != total:
        raise OSError(f"incomplete download of {url}")


def naip_tiles():
    d = RAW / "naip_ndvi"
    d.mkdir(parents=True, exist_ok=True)
    have = []
    for p in d.glob("naip_*.tif"):
        with rasterio.open(p) as src:
            have.append((p, src.bounds))
    jobs = [(x, y) for x in range(XMIN, XMAX, NAIP_TILE) for y in range(YMIN, YMAX, NAIP_TILE)
            if not any(b.left <= x and b.bottom <= y and b.right >= x + NAIP_TILE and b.top >= y + NAIP_TILE
                       for _, b in have)]

    def get(xy):
        x, y = xy
        p = d / f"naip_{x}_{y}.tif"
        for attempt in range(8):
            try:
                if not p.exists():
                    q = NAIP.format(x0=x, y0=y, x1=x + NAIP_TILE, y1=y + NAIP_TILE, n=int(NAIP_TILE / NAIP_RES))
                    with urllib.request.urlopen(q) as r:
                        href = json.load(r)["href"]
                    tmp = p.with_suffix(".part")
                    tmp.unlink(missing_ok=True)
                    fetch_resumable(href, tmp)
                    tmp.rename(p)
                with rasterio.open(p) as src:
                    assert src.count == 2 and src.res == (NAIP_RES, NAIP_RES)
                return p
            except Exception as e:  # dropped connection, truncated or error response
                p.unlink(missing_ok=True)
                print(f"  NAIP {x},{y} attempt {attempt + 1}: {e}", flush=True)
                time.sleep(4 * (attempt + 1))
        raise RuntimeError(f"NAIP tile {x},{y} failed")

    socket.setdefaulttimeout(300)
    print(f"NAIP: {len(have)} tiles on disk, {len(jobs)} to fetch", flush=True)
    with ThreadPoolExecutor(4) as ex:
        return [p for p, _ in have] + list(ex.map(get, jobs))


def ndvi_mosaic(paths):
    vrt = RAW / "naip_ndvi" / "naip.vrt"
    from osgeo import gdal
    gdal.BuildVRT(str(vrt), [str(p) for p in paths])
    return vrt


def main():
    t0 = time.time()
    vrt = ndvi_mosaic(naip_tiles())
    print(f"NAIP red/NIR tiles ready in {time.time() - t0:.0f}s", flush=True)
    b = gpd.read_file(OUT / "buildings.gpkg", columns=["height"])
    bfoot = b.geometry.buffer(1.5)
    water = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["natural"],
                          where="natural='water' OR landuse='reservoir'").to_crs(b.crs).geometry
    bsidx, wsidx = bfoot.sindex, water.sindex
    out = []
    with rasterio.open(OUT / "dem_1m.tif") as dem, rasterio.open(OUT / "dsm_1m.tif") as dsm, \
            rasterio.open(vrt) as nv:
        H, W = dem.height, dem.width
        blocks = [(bx, by) for by in range(0, H, BLOCK) for bx in range(0, W, BLOCK)]
        for n_done, (bx, by) in enumerate(blocks, 1):
            win = Window(bx - HALO, by - HALO, BLOCK + 2 * HALO, BLOCK + 2 * HALO)
            a = dem.read(1, window=win, boundless=True, fill_value=NODATA)
            s = dsm.read(1, window=win, boundless=True, fill_value=NODATA)
            valid = (a != NODATA) & (s != NODATA)
            if valid.mean() < 0.01:
                continue
            tr = dem.window_transform(win)
            bounds = rasterio.windows.bounds(win, dem.transform)
            bb = box(*bounds)
            mask = np.zeros(a.shape, bool)
            ids = bsidx.query(bb)
            if len(ids):
                mask |= rasterize(((bfoot.iloc[i], 1) for i in ids), out_shape=a.shape, transform=tr, dtype="uint8") > 0
            ids = wsidx.query(bb)
            if len(ids):
                mask |= rasterize(((water.iloc[i], 1) for i in ids), out_shape=a.shape, transform=tr, dtype="uint8") > 0
            chm = np.where(valid & ~mask, s - a, 0.0).astype(np.float32)
            chm[(chm < 0) | (chm > MAX_H + 20)] = 0
            sm = ndimage.gaussian_filter(chm, 1.0)
            # NDVI on the same 1 m grid (NAIP is 2 m; nearest neighbour is fine for crown means).
            red_nir = nv.read(window=rasterio.windows.from_bounds(*bounds, nv.transform), out_shape=(2, *a.shape),
                              boundless=True, fill_value=0).astype(np.float32)
            ndvi = (red_nir[1] - red_nir[0]) / (red_nir[1] + red_nir[0] + 1e-6)
            peaks = peak_local_max(sm, min_distance=2, threshold_abs=MIN_H, exclude_border=False)
            if not len(peaks):
                continue
            markers = np.zeros(a.shape, np.int32)
            markers[peaks[:, 0], peaks[:, 1]] = np.arange(1, len(peaks) + 1)
            lab = watershed(-sm, markers, mask=sm > 2.0)
            idx = np.arange(1, len(peaks) + 1)
            area = ndimage.sum_labels(np.ones_like(sm), lab, idx)
            nd = ndimage.mean(ndvi, lab, idx)
            h = sm[peaks[:, 0], peaks[:, 1]]
            core = ((peaks[:, 0] >= HALO) & (peaks[:, 0] < HALO + BLOCK) & (peaks[:, 1] >= HALO)
                    & (peaks[:, 1] < HALO + BLOCK))
            ok = core & (h <= MAX_H) & (nd >= MIN_NDVI) & (area >= 4)
            r = np.sqrt(area / np.pi)
            r = np.clip(r, 1.0, 0.45 * h + 1.0)
            xs, ys = rasterio.transform.xy(tr, peaks[ok, 0], peaks[ok, 1])
            out.append(np.column_stack([xs, ys, h[ok], r[ok], a[peaks[ok, 0], peaks[ok, 1]], nd[ok]]))
            if n_done % 25 == 0:
                print(f"  block {n_done}/{len(blocks)}: {sum(len(o) for o in out)} trees, "
                      f"{time.time() - t0:.0f}s", flush=True)
    trees = np.vstack(out).astype(np.float64)
    np.savez_compressed(OUT / "trees.npz", e=trees[:, 0], n=trees[:, 1], height=trees[:, 2].astype(np.float32),
                        radius=trees[:, 3].astype(np.float32), ground=trees[:, 4].astype(np.float32),
                        ndvi=trees[:, 5].astype(np.float32))
    rep = {"trees": int(len(trees)), "median_height_m": round(float(np.median(trees[:, 2])), 1),
           "p95_height_m": round(float(np.percentile(trees[:, 2], 95)), 1),
           "median_crown_radius_m": round(float(np.median(trees[:, 3])), 2)}
    (OUT / "trees_check.json").write_text(json.dumps(rep, indent=1))
    print(rep)
    print(f"Total runtime: {(time.time() - t0) / 60:.1f} min")


if __name__ == "__main__":
    main()
