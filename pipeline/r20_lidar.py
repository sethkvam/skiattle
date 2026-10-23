"""Bare earth and first-return surface for each ski area -> data/resorts/<key>/out/.

usage: r20_lidar.py [baker|stevens|crystal ...]

Writes (1 m, UTM 10N, NAVD88 m, pixel corners on whole metres of the AOI):
  dem_1m.tif   bare earth
  dsm_1m.tif   top surface (ground + trees); trees come from it in r30_trees.py
  ground_source.tif  per cell: 1 lidar ground (returns, or USGS's 1 m lidar DEM), 2 filled from the
               edges of a gap in the returns, 3 the 1/3" seamless DEM (no lidar DEM covers it), 4 a
               1/9 arc-second (about 3 m) lidar DEM
  lidar.json   what each came from, coverage, and the elapsed time per stage

Sources (resorts.RESORTS[key]["lidar"]):
  ept   Stevens Pass: the USGS 3DEP point tiles, streamed per 1 km tile as Seattle's are
        (10_lidar_tiles.py): IDW of class-2 ground returns (window 4) and the highest first
        return of classes 1 and 2. Gaps under dense canopy, where no ground return reached the
        floor, are filled from the edges (rasterio fillnodata, as 20_merge_dem.py fills under
        buildings). The surface is cross-checked against USGS's own 1 m DEM of the same flight.
  dem   Mt. Baker, Crystal Mountain: the point clouds there are only downloadable from USGS
        rockyweb and the WA DNR portal, and both refuse this machine (HTTP 429, 403), so the
        ground is the USGS 3DEP 1 m DEM: lidar bare earth, gridded by USGS from the project's
        own ground returns. With no first returns, the surface is that ground plus the Meta /
        WRI 1 m global canopy height map (Tolan et al. 2024: heights from Maxar imagery, trained
        on aircraft lidar), so trees there are an image model's, not lidar's.
"""
import json
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor, as_completed

import numpy as np
import pdal
import rasterio
from osgeo import gdal
from pyproj import Transformer
from rasterio.enums import Resampling
from rasterio.fill import fillnodata
from rasterio.transform import from_origin
from rasterio.vrt import WarpedVRT

from config import CRS
from resorts import RESORTS, Resort, keys

NODATA = -9999.0
TILE = 1000
BUFFER = 20               # m of overlap so IDW is continuous across tile edges
EPT_RESOLUTION = 1.5      # EPSG:3857 units (~1 m on the ground at 47.7N): forest floors need the density
COARSE_RESOLUTION = 3.0   # Seattle's, for a tile whose finest node can't be read
FILL_M = 50               # gaps up to this from an edge are interpolated; wider ones take the 1/3" DEM
SRC_LIDAR, SRC_FILLED, SRC_SEAMLESS, SRC_LIDAR_3M = 1, 2, 3, 4   # ground_source.tif codes
DEM_1M = "https://prd-tnm.s3.amazonaws.com/StagedProducts/Elevation/1m/Projects"
NED19 = "/vsizip//vsicurl/https://prd-tnm.s3.amazonaws.com/StagedProducts/Elevation/19/IMG/{0}.zip/{0}.img"
DEM_SOURCES = {
    # USGS 3DEP 1 m DEM tiles (10 km), newest flight first; a later tile only fills the gaps of earlier ones.
    "baker": ["WA_Western_North_2016/TIFF/USGS_one_meter_x59y542_WA_Western_North_2016.tif",
              "WA_Western_North_2016/TIFF/USGS_one_meter_x60y542_WA_Western_North_2016.tif",
              "WA_Western_North_2016/TIFF/USGS_one_meter_x59y541_WA_Western_North_2016.tif",
              "WA_Western_North_2016/TIFF/USGS_one_meter_x60y541_WA_Western_North_2016.tif",
              "WA_MtBaker_2015/TIFF/USGS_one_meter_x59y542_WA_MtBaker_2015.tif",
              "WA_MtBaker_2015/TIFF/USGS_one_meter_x59y541_WA_MtBaker_2015.tif"],
    # Crystal: the 2019 flight covers only the valley east of the ski area; the ski area itself is in
    # Pierce County's 2011 flight, published by USGS only as a 1/9 arc-second (about 3 m) DEM.
    "crystal": ["WA_EasternCascades_2019_B19/TIFF/USGS_1M_10_x61y520_WA_EasternCascades_2019_B19.tif",
                "WA_EasternCascades_2019_B19/TIFF/USGS_1M_10_x61y521_WA_EasternCascades_2019_B19.tif",
                NED19.format("ned19_n47x00_w121x50_wa_pierceco_2011"),
                NED19.format("ned19_n47x00_w121x75_wa_pierceco_2011")],
    # Stevens: the cross-check of the streamed ground (same 2022 flight), and the ground west of the
    # county line, which the 2022 flight stops at: King County's 2021 flight (no point tiles there).
    "stevens": ["WA_CentralWildfire_D22/TIFF/USGS_1M_10_x64y529_WA_CentralWildfire_D22.tif",
                "WA_CentralWildfire_D22/TIFF/USGS_1M_10_x64y530_WA_CentralWildfire_D22.tif",
                "WA_KingCounty_2021_B21/TIFF/USGS_1M_10_x64y529_WA_KingCounty_2021_B21.tif",
                "WA_KingCounty_2021_B21/TIFF/USGS_1M_10_x64y530_WA_KingCounty_2021_B21.tif",
                # Mill Valley's southern end, past both: the Eastern Cascades 2019 flight.
                "WA_EasternCascades_2019_B19/TIFF/USGS_1M_10_x64y529_WA_EasternCascades_2019_B19.tif"],
}
# Last resort for cells no 1 m tile covers: the USGS seamless 1/3 arc-second DEM (about 10 m), bilinear.
SEAMLESS = "https://prd-tnm.s3.amazonaws.com/StagedProducts/Elevation/13/TIFF/current/{0}/USGS_13_{0}.tif"
META_CHM ="https://dataforgood-fb-data.s3.amazonaws.com/forests/v1/alsgedi_global_v6_float/chm/{}.tif"
META_TILES = "https://dataforgood-fb-data.s3.amazonaws.com/forests/v1/alsgedi_global_v6_float/tiles.geojson"

gdal.SetConfigOption("GDAL_HTTP_MAX_RETRY", "5")
gdal.SetConfigOption("GDAL_HTTP_RETRY_DELAY", "3")
gdal.SetConfigOption("GDAL_DISABLE_READDIR_ON_OPEN", "EMPTY_DIR")


def profile(aoi):
    x0, y0, x1, y1 = aoi
    return dict(driver="GTiff", width=int(x1 - x0), height=int(y1 - y0), count=1, dtype="float32", crs=CRS,
                transform=from_origin(x0, y1, 1.0, 1.0), nodata=NODATA, compress="deflate", predictor=3,
                tiled=True, blockxsize=512, blockysize=512)


def warp_to_grid(url, aoi, resampling=Resampling.bilinear, nodata_in=None):
    """A remote raster read onto the AOI's 1 m grid; NODATA where it has no data or doesn't reach."""
    return warp_to_grid_path("/vsicurl/" + url, aoi, resampling, nodata_in)


def warp_to_grid_path(path, aoi, resampling=Resampling.bilinear, nodata_in=None):
    x0, y0, x1, y1 = aoi
    with rasterio.open(path) as src:
        nd = src.nodata if nodata_in is None else nodata_in
        with WarpedVRT(src, crs=CRS, transform=from_origin(x0, y1, 1.0, 1.0), width=int(x1 - x0),
                       height=int(y1 - y0), resampling=resampling, src_nodata=nd, nodata=NODATA) as v:
            return v.read(1).astype(np.float32)


def usgs_dem(r):
    """Mosaic of the resort's USGS lidar DEM tiles on the AOI grid (first source wins).
    -> (array, per-source share, ground_source code per cell)."""
    out = np.full((r.aoi[3] - r.aoi[1], r.aoi[2] - r.aoi[0]), NODATA, np.float32)
    code = np.zeros(out.shape, np.uint8)
    used = {}
    for rel in DEM_SOURCES[r.key]:
        t = time.time()
        url = rel if rel.startswith("/vsi") else f"{DEM_1M}/{rel}"
        try:
            a = _warp_any(url, r.aoi)
        except rasterio.errors.RasterioIOError:
            print(f"  {rel}: not on the server", flush=True)
            continue
        take = (out == NODATA) & (a != NODATA) & (a > -1000)
        out[take] = a[take]
        code[take] = SRC_LIDAR_3M if "ned19" in rel else SRC_LIDAR
        used[rel.split("/")[0] + "/" + rel.rsplit("/", 1)[1] if not rel.startswith("/vsi") else
             rel.rsplit("/", 1)[1]] = round(float(take.mean()), 4)
        print(f"  {rel.rsplit('/', 1)[1]}: {take.mean() * 100:.1f}% of the AOI in {time.time() - t:.0f}s", flush=True)
    return out, used, code


def _warp_any(url, aoi):
    """warp_to_grid for a /vsi path or an https URL."""
    return warp_to_grid(url, aoi) if url.startswith("http") else warp_to_grid_path(url, aoi)


def seamless_fill(r, dem, used):
    """Cells still empty after the 1 m tiles, from the 1/3" seamless DEM (its 1x1 degree tiles over the AOI)."""
    from pyproj import Transformer
    x0, y0, x1, y1 = r.aoi
    lon, lat = Transformer.from_crs(CRS, "EPSG:4326", always_xy=True).transform([x0, x1, x0, x1], [y0, y0, y1, y1])
    names = {f"n{int(np.floor(la)) + 1}w{-int(np.floor(lo)):03d}" for lo in (min(lon), max(lon)) for la in (min(lat), max(lat))}
    for name in sorted(names):
        gap = dem == NODATA
        if not gap.any():
            break
        a = warp_to_grid(SEAMLESS.format(name), r.aoi)
        take = gap & (a != NODATA) & (a > -1000)
        dem[take] = a[take]
        used[f"USGS_13_{name} (1/3 arc-second)"] = round(float(take.mean()), 4)
        print(f"  USGS_13_{name}: {take.mean() * 100:.1f}% of the AOI (cells no 1 m tile covers)", flush=True)
    return dem


# ------------------------------------------------------------------ ept -----

def ept_tile(url, x0, y0, d, resolution=EPT_RESOLUTION):
    """Grid one 1 km tile from the EPT: dtm/<x>_<y>.tif (IDW of ground), dsm/<x>_<y>.tif (max of first returns)."""
    dtm, dsm = d / "dtm" / f"{x0}_{y0}.tif", d / "dsm" / f"{x0}_{y0}.tif"
    if dtm.exists() and dsm.exists():
        return 0
    to3857 = Transformer.from_crs(CRS, "EPSG:3857", always_xy=True)
    xs, ys = to3857.transform([x0 - BUFFER, x0 + TILE + BUFFER, x0 - BUFFER, x0 + TILE + BUFFER],
                              [y0 - BUFFER, y0 - BUFFER, y0 + TILE + BUFFER, y0 + TILE + BUFFER])
    fetch = [{"type": "readers.ept", "filename": url, "resolution": resolution, "threads": 4,
              "bounds": f"([{min(xs):.1f},{max(xs):.1f}],[{min(ys):.1f},{max(ys):.1f}])"},
             {"type": "filters.expression", "expression": "Classification != 7 && Classification != 18"},
             {"type": "filters.reprojection", "in_srs": "EPSG:3857", "out_srs": CRS}]

    def writer(path, kind, window):
        return {"type": "writers.gdal", "filename": str(path), "resolution": 1.0, "origin_x": x0, "origin_y": y0,
                "width": TILE, "height": TILE, "output_type": kind, "window_size": window, "data_type": "float32",
                "nodata": NODATA, "gdalopts": "COMPRESS=DEFLATE,PREDICTOR=3,TILED=YES"}

    p = pdal.Pipeline(json.dumps(fetch))
    n = p.execute()
    if n == 0:
        return 0
    a = p.arrays[0]
    for expr, sel, w in (("Classification == 2", a["Classification"] == 2, writer(dtm, "idw", 4)),
                         ("ReturnNumber == 1 && (Classification == 1 || Classification == 2)",
                          (a["ReturnNumber"] == 1) & np.isin(a["Classification"], (1, 2)), writer(dsm, "max", 1))):
        if sel.any():
            pdal.Pipeline(json.dumps([{"type": "filters.expression", "expression": expr}, w]), arrays=p.arrays).execute()
    return n


def ept_tile_subprocess(key, x0, y0, coarse):
    # One interpreter per tile (see 10_lidar_tiles.py: PDAL holds the GIL and aborts on transient HTTP errors).
    # A tile whose finest octree node is unreadable on the server (a corrupt LAZ chunk table) is read
    # again at Seattle's coarser resolution, which stops one level above it; `coarse` collects those.
    for attempt in range(6):
        res_m = EPT_RESOLUTION if attempt < 3 else COARSE_RESOLUTION
        res = subprocess.run([sys.executable, __file__, "--tile", key, str(x0), str(y0), str(res_m)],
                             capture_output=True, text=True)
        if res.returncode == 0:
            if res_m != EPT_RESOLUTION:
                coarse.append([x0, y0])
            return int(res.stdout.strip().split()[-1])
        time.sleep(3 + 5 * (attempt % 3))
    raise RuntimeError(f"tile {x0},{y0}: {res.stderr.strip().splitlines()[-1:]}")


def merge_tiles(r, kind):
    files = sorted(str(p) for p in (r.work / kind).glob("*.tif"))
    vrt = r.work / f"{kind}.vrt"
    x0, y0, x1, y1 = r.aoi
    gdal.BuildVRT(str(vrt), files, outputBounds=(x0, y0, x1, y1), xRes=1, yRes=1, srcNodata=NODATA, VRTNodata=NODATA)
    with rasterio.open(vrt) as s:
        return s.read(1)


def from_ept(r, rep):
    for kind in ("dtm", "dsm"):
        (r.work / kind).mkdir(exist_ok=True)
    x0, y0, x1, y1 = r.aoi
    tiles = [(x, y) for y in range(y0, y1, TILE) for x in range(x0, x1, TILE)]
    t0 = time.time()
    pts = done = 0
    coarse = []
    with ThreadPoolExecutor(6) as ex:
        futs = [ex.submit(ept_tile_subprocess, r.key, x, y, coarse) for x, y in tiles]
        for f in as_completed(futs):
            pts += f.result()
            done += 1
            if done % 10 == 0 or done == len(tiles):
                print(f"  {done}/{len(tiles)} tiles, {pts / 1e6:.0f}M points, {time.time() - t0:.0f}s", flush=True)
    rep["points_read"] = pts
    rep["tiles_read_coarse"] = coarse
    rep["stream_s"] = round(time.time() - t0, 1)
    dtm, dsm = merge_tiles(r, "dtm"), merge_tiles(r, "dsm")
    first = dsm != NODATA
    have = dtm != NODATA
    rep["ground_cells_from_returns"] = round(float(have.mean()), 4)
    # Cross-check: USGS's own 1 m DEM of the same 2022 flight, where both have ground from returns.
    usgs, used, _ = usgs_dem(r)
    same = np.zeros(usgs.shape, bool)       # cells the cross-check may use: the 2022 flight's own DEM
    for rel in DEM_SOURCES[r.key]:
        if "CentralWildfire" in rel:
            try:
                same |= warp_to_grid(f"{DEM_1M}/{rel}", r.aoi) != NODATA
            except rasterio.errors.RasterioIOError:
                pass
    both = have & same
    dz = (dtm - usgs)[both]
    rep["check_vs_usgs_1m_dem"] = {"tiles": used, "cells": int(both.sum()), "median_m": round(float(np.median(dz)), 3),
                                   "mad_m": round(float(np.median(np.abs(dz - np.median(dz)))), 3),
                                   "p95_abs_m": round(float(np.percentile(np.abs(dz), 95)), 3)}
    # Gaps in the streamed ground (forest floors no return reached at this resolution, or past the
    # flight's edge): USGS's 1 m DEM of the same flight, gridded from every ground return; then
    # interpolation from the edges; then the 1/3" seamless DEM.
    dem = dtm.copy()
    from_usgs = ~have & (usgs != NODATA)
    dem[from_usgs] = usgs[from_usgs]
    src = np.where(have | from_usgs, SRC_LIDAR, SRC_FILLED).astype(np.uint8)
    known = dem != NODATA
    dem = fillnodata(dem, mask=known.astype("uint8"), max_search_distance=FILL_M, smoothing_iterations=0)
    src[dem == NODATA] = SRC_SEAMLESS
    dem = seamless_fill(r, dem, used)
    rep["ground_cells_from_usgs_1m_dem"] = round(float(from_usgs.mean()), 4)
    # Trees where the 2022 flight has no first returns (west of the county line): the canopy map.
    chm, lost = meta_chm(r)
    dsm = np.where(first, np.maximum(dsm, dem), dem + chm)
    rep["surface_from_first_returns"] = round(float(first.mean()), 4)
    rep["surface_elsewhere"] = "ground + Meta/WRI 1 m canopy height (not lidar)"
    rep["canopy_rows_unreadable_m"] = lost
    print(f"  ground vs USGS 1 m DEM: {rep['check_vs_usgs_1m_dem']}", flush=True)
    return dem, dsm, src


# ------------------------------------------------------------------ dem -----

def read_bands(url, aoi, band, nodata_in, lost):
    """warp_to_grid in east-west bands of `band` m, so one unreadable strip of a remote file (the
    canopy tiles have some) costs only its own rows: a band that fails is read again in tenths, down
    to 10 m; rows still unreadable stay NODATA and their count goes into lost[0]."""
    x0, y0, x1, y1 = aoi
    out = np.full((y1 - y0, x1 - x0), NODATA, np.float32)
    for top in range(y1, y0, -band):
        bot = max(top - band, y0)
        try:
            out[y1 - top:y1 - bot] = warp_to_grid(url, (x0, bot, x1, top), Resampling.bilinear, nodata_in)
        except rasterio.errors.RasterioIOError:
            if band > 10:
                out[y1 - top:y1 - bot] = read_bands(url, (x0, bot, x1, top), band // 10, nodata_in, lost)
            else:
                lost[0] += top - bot
    return out


def meta_chm(r):
    """Meta/WRI 1 m canopy height (m above ground) on the AOI grid, from the tiles that cover it.
    -> (canopy, metres of AOI rows no tile could be read for)."""
    import geopandas as gpd
    from shapely.geometry import box
    idx = gpd.read_file(META_TILES)
    x0, y0, x1, y1 = r.aoi
    aoi_ll = gpd.GeoSeries([box(x0, y0, x1, y1)], crs=CRS).to_crs("EPSG:4326").iloc[0]
    out = np.zeros((y1 - y0, x1 - x0), np.float32)
    lost = {}
    for q in idx[idx.intersects(aoi_ll)]["tile"]:
        t = time.time()
        n_lost = [0]
        a = read_bands(META_CHM.format(q), r.aoi, 1000, 255, n_lost)
        ok = a != NODATA
        out[ok] = np.maximum(out[ok], a[ok])
        if n_lost[0]:
            lost[q] = n_lost[0]
        print(f"  canopy tile {q}: {ok.mean() * 100:.1f}% of the AOI in {time.time() - t:.0f}s"
              f"{f', {n_lost[0]} m of rows unreadable' if n_lost[0] else ''}", flush=True)
    return out, lost


def from_dem(r, rep):
    t = time.time()
    dem, used, src = usgs_dem(r)
    rep["ground_cells_from_lidar_dems"] = round(float((dem != NODATA).mean()), 4)
    src[src == 0] = SRC_SEAMLESS
    dem = seamless_fill(r, dem, used)
    rep["usgs_dem"] = used
    rep["dem_s"] = round(time.time() - t, 1)
    t = time.time()
    chm, failed = meta_chm(r)
    rep["canopy"] = "Meta/WRI global 1 m canopy height v1 (alsgedi_global_v6_float), not lidar"
    rep["canopy_rows_unreadable_m"] = failed
    rep["canopy_s"] = round(time.time() - t, 1)
    return dem, np.where(dem == NODATA, NODATA, dem + chm), src


def main():
    if sys.argv[1:2] == ["--tile"]:
        r = Resort(sys.argv[2])
        print(ept_tile(RESORTS[r.key]["lidar"]["url"], int(sys.argv[3]), int(sys.argv[4]), r.work, float(sys.argv[5])))
        return
    for key in keys(sys.argv[1:]):
        r = Resort(key)
        t0 = time.time()
        rep = {"source": r.info["lidar"], "aoi": r.aoi}
        print(f"{key}: aoi {r.aoi}, {r.info['lidar']['kind']} source", flush=True)
        dem, dsm, src = (from_ept if r.info["lidar"]["kind"] == "ept" else from_dem)(r, rep)
        assert (dem != NODATA).all(), f"{key}: ground has holes after filling"
        prof = profile(r.aoi)
        for name, a in (("dem_1m.tif", dem), ("dsm_1m.tif", dsm)):
            with rasterio.open(r.out / name, "w", **prof) as dst:
                dst.write(a.astype(np.float32), 1)
        with rasterio.open(r.out / "ground_source.tif", "w", **{**prof, "dtype": "uint8", "nodata": 0,
                                                                "predictor": 1}) as dst:
            dst.write(src, 1)
        rep["ground_source_share"] = {n: round(float((src == v).mean()), 4) for n, v in
                                      (("lidar", SRC_LIDAR), ("lidar_3m_dem", SRC_LIDAR_3M),
                                       ("filled_from_edges", SRC_FILLED), ("seamless_10m", SRC_SEAMLESS))}
        rep["ground_m"] = [round(float(dem.min()), 1), round(float(dem.max()), 1)]
        rep["total_s"] = round(time.time() - t0, 1)
        (r.out / "lidar.json").write_text(json.dumps(rep, indent=1))
        print(f"  ground {rep['ground_m'][0]}..{rep['ground_m'][1]} m; {key} done in {rep['total_s'] / 60:.1f} min",
              flush=True)


if __name__ == "__main__":
    main()
