"""Bare earth and first-return surface for each ski area -> data/resorts/<key>/out/.

usage: r20_lidar.py [baker|stevens|crystal ...] [--rockyweb]
       r20_lidar.py --fetch baker     only download the LAZ tiles from rockyweb (resumable; hours, see below)
       r20_lidar.py --fetch crystal   only list the flight lines (raw/laz_index.json); lazrange.py fetches them

Writes (1 m, UTM 10N, NAVD88 m, pixel corners on whole metres of the AOI):
  dem_1m.tif   bare earth
  dsm_1m.tif   top surface (ground + trees); trees come from it in r30_trees.py
  ground_source.tif  per cell: 1 lidar ground (returns, or USGS's 1 m lidar DEM), 2 filled from the
               edges of a gap in the returns, 3 the 1/3" seamless DEM (no lidar DEM covers it), 4 a
               1/9 arc-second (about 3 m) lidar DEM
  canopy_map_1m.tif  (ept, laz) the Meta/WRI canopy height over the whole AOI: the surface where the
               flight has no first returns, and what r30_trees.py checks the lidar's trees against
  first_returns_1m.tif  (ept, laz) per cell, band 1 the first returns of classes 1 and 2, band 2 those of
               them with more returns behind (COUNTS): r30_trees.py tells crowns from rock with them
  lidar.json   what each came from, coverage, and the elapsed time per stage

Sources (resorts.RESORTS[key]["lidar"]):
  ept   Stevens Pass: the USGS 3DEP point tiles, streamed per 1 km tile as Seattle's are
        (10_lidar_tiles.py): IDW of class-2 ground returns (window 4) and the highest first
        return of classes 1 and 2. Gaps under dense canopy, where no ground return reached the
        floor, are filled from USGS's own 1 m DEM of the same flight, then from the edges (rasterio
        fillnodata, as 20_merge_dem.py fills under buildings). The ground is cross-checked against
        that DEM (median, MAD and the best horizontal shift), and the returns blend into it over
        FEATHER_M next to each gap. That DEM was published 1.27 m off the flight's frame and is read
        back through the inverse of EPSG:1901 (DEM_FRAME).
  laz   Mt. Baker: the WA Western North 2016 QL1 flight has no Entwine copy over Baker (the bucket's
        USGS_LPC_WA_Western_North_2016_LAS_2018 is an Entwine subset build stopped at subset 113 of
        1024, with no ept.json; Baker would be subsets 899-911), so it is read from the flight's own
        tiles. Each 1 km tile is gridded from every return in the tiles it overlaps, by the same PDAL
        writers as ept. The tiles come from one of two places:
        copc  (the default) Microsoft Planetary Computer's 3dep-lidar-copc collection: USGS's 2018
              re-delivery of the same returns as COPC, in NAD83 / UTM 10N and NAVD88 metres on the
              points' own datum, so taken as they are. All 44 tiles over the AOI are streamed, each
              1 km tile reading only the octree nodes it needs (readers.copc over HTTPS with a SAS
              token from pckit; no local copy), about 25 min for the AOI.
        laz   (--rockyweb, or when Planetary Computer doesn't answer) the LAZ tiles within reach_m of
              a run or lift, downloaded from USGS rockyweb (raw/laz/, about 100-300 MB each),
              LAZ_CONNECTIONS at a time. rockyweb queues downloads: it answers HTTP 429 until there
              is room, then sends about 35-106 KiB/s per connection, so the 35 tiles take 5 h;
              download() waits, retries and resumes, and logs every attempt to work/laz_fetch.jsonl.
              The tiles' NAD83(HARN) / Washington South feet go to UTM 10N on their datum and their
              NAVD88 feet to metres.
  swath Crystal Mountain: Pierce County's 2010 flight, which USGS keeps only as raw flight lines (one LAZ
        per line, all class 1). lazrange.py downloads the stretches of each line over the map (the
        ones near the runs and lifts first), listed by swath_index; swath_tile classifies ground (SMRF)
        and grids each 1 km tile as laz_tile does. The cross-check and the fill are USGS's 1/9 arc-second
        DEM of the same project, read back onto the returns by its measured offset (DEM_SHIFT).
  dem   (no map uses it now) the ground from USGS's gridded lidar DEMs alone, and the surface that ground
        plus the Meta / WRI 1 m global canopy height map (Tolan et al. 2024: heights from Maxar imagery,
        trained on aircraft lidar), so trees there are an image model's, not lidar's.
"""
import http.client
import json
import os
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

import numpy as np
import pdal
from numpy.lib.recfunctions import repack_fields
import rasterio
from osgeo import gdal
from pyproj import Transformer
from rasterio.enums import Resampling
from rasterio.fill import fillnodata
from rasterio.transform import from_origin
from rasterio.vrt import WarpedVRT

sys.path.insert(0, str(Path(__file__).resolve().parent))   # run as `python -I` (it reads downloads), which drops it
import pckit  # noqa: E402
from config import CRS  # noqa: E402
from resorts import RESORTS, Resort, keys  # noqa: E402

NODATA = -9999.0
TILE = 1000
BUFFER = 20               # m of overlap so IDW is continuous across tile edges
EPT_RESOLUTION = 1.5      # EPSG:3857 units (~1 m on the ground at 47.7N): forest floors need the density
COARSE_RESOLUTION = 3.0   # Seattle's, for a tile whose finest node can't be read
LAZ_CONNECTIONS = 4       # rockyweb downloads at once (each gets about 35-50 KiB/s)
LAZ_WORKERS = 3           # 1 km tiles gridded at once from LAZ: each holds ~30 M points (about 2 GB)
COPC_THREADS = 8          # node requests at once per COPC tile read (each blob connection gets ~4 MB/s)
# A 1 km tile streamed from COPC takes 0.5-2.5 min, and one that takes this long has hung; a slower link than
# the Mac's sets R20_COPC_TILE_S (README, Windows: 6.1 min there for the biggest tile).
COPC_TILE_S = int(os.environ.get("R20_COPC_TILE_S", 300))
FILL_M = 50               # gaps up to this from an edge are interpolated; wider ones take the 1/3" DEM
FEATHER_M = 5             # the returns' ground blends into the DEM over this much next to a gap (see from_points)
FILL_SMOOTH = 10          # passes of GDAL's 3 x 3 smoothing over the cells filled from the edges
SRC_LIDAR, SRC_FILLED, SRC_SEAMLESS, SRC_LIDAR_3M = 1, 2, 3, 4   # ground_source.tif codes
POINTS_ENV = "R20_POINTS"  # laz kind: "copc" or "laz", from point_source(), for the tile subprocesses
# Per-tile counts beside dtm and dsm (ept and laz): the first returns of classes 1 and 2 in each cell, and
# those with more returns behind them. A crown lets part of each pulse through to what is under it; rock
# stops it, so r30_trees.py drops Baker's "trees" whose first returns within 2 m are nearly all single.
COUNTS = {"first_n": "ReturnNumber == 1 && (Classification == 1 || Classification == 2)",
          "first_multi_n": "ReturnNumber == 1 && NumberOfReturns > 1 && (Classification == 1 || Classification == 2)"}
BIN = {"count": {"binmode": True}, "idw": {}, "max": {}}   # counts: the returns inside each cell, not within its radius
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
# USGS's 1 m DEM of WA_CentralWildfire_D22 is 1.12 m west and 0.62 m north of the flight's own returns, of the
# vendor's DEM it was made from (USGS OPR, NAD83(HARN) / Washington North ftUS) and of the King County 2021 and
# Eastern Cascades 2019 1 m DEMs: a displacement of the DEM, not of the returns. Warping NAD83(HARN) to NAD83 /
# UTM 10N without NOAA's NADCON5 HARN grid, PROJ goes through WGS 84: NAD83(HARN) -> WGS 84 by EPSG:1901, the
# 7-parameter Helmert "NAD83(HARN) to WGS 84 (3)", then WGS 84 -> NAD83 as a null (EPSG:1188), which moves every
# point by exactly that much. DEM_FRAME undoes it: the tile's coordinates are read as WGS 84 and carried back to
# NAD83(HARN) by the inverse of EPSG:1901 (README, "Stevens' ground and its DEM").
UNDO_EPSG1901 = ("+proj=pipeline +step +inv +proj=utm +zone=10 +ellps=GRS80 +step +proj=push +v_3 "
                 "+step +proj=cart +ellps=WGS84 +step +inv +proj=helmert +x=-0.991 +y=1.9072 +z=0.5129 "
                 "+rx=-0.0257899075194932 +ry=-0.0096500989602704 +rz=-0.0116599432323421 +s=0 "
                 "+convention=coordinate_frame +step +inv +proj=cart +ellps=GRS80 +step +proj=pop +v_3 "
                 "+step +proj=utm +zone=10 +ellps=GRS80")
DEM_FRAME = {"WA_CentralWildfire_D22": UNDO_EPSG1901}
# USGS's 1/9 arc-second DEM of Pierce County's 2011 lidar sits 1.03 m east and 0.82 m south of the Eastern Cascades
# 2019 1 m DEM (16 blocks of 1 km where both cover: sd 0.10 and 0.07 m), and as far from the flight's own returns,
# which sit on that DEM. No transformation PROJ knows moves it so: the inverse of EPSG:1901 is 1.12 m east and
# 0.62 m south; ITRF to NAD83 at any epoch from 1997 to 2012 is 1.12-1.36 m east and 0.39-0.61 m south; the WA
# HPGN grid is 0.3 m. One cell of the 3 ft State Plane grid it was made from, 0.91 m each way, comes nearest. So
# DEM_SHIFT reads it back by the measured offset, (east, north) in metres (README, "Crystal's point cloud").
DEM_SHIFT = {"wa_pierceco_2011": (1.03, -0.82)}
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
        with WarpedVRT(src, crs=CRS, transform=from_origin(x0, y1, 1.0, 1.0), width=round(x1 - x0),
                       height=round(y1 - y0), resampling=resampling, src_nodata=nd, nodata=NODATA) as v:
            return v.read(1).astype(np.float32)


def warp_to_grid_op(url, aoi, operation):
    """warp_to_grid through a stated PROJ pipeline from the file's coordinates to the map's."""
    x0, y0, x1, y1 = aoi
    path = url if url.startswith("/vsi") else "/vsicurl/" + url
    ds = gdal.Warp("", path, format="MEM", outputBounds=(x0, y0, x1, y1), xRes=1.0, yRes=1.0, dstSRS=CRS,
                   coordinateOperation=operation, resampleAlg="bilinear", dstNodata=NODATA, outputType=gdal.GDT_Float32)
    if ds is None:
        raise rasterio.errors.RasterioIOError(f"{url}: {gdal.GetLastErrorMsg()}")
    return ds.GetRasterBand(1).ReadAsArray().astype(np.float32)


def usgs_dem(r):
    """Mosaic of the resort's USGS lidar DEM tiles on the AOI grid (first source wins).
    -> (array, per-source share, ground_source code per cell, cells taken from the tiles of the flight
    the lidar source names as same_flight_dem)."""
    out = np.full((r.aoi[3] - r.aoi[1], r.aoi[2] - r.aoi[0]), NODATA, np.float32)
    code = np.zeros(out.shape, np.uint8)
    same = np.zeros(out.shape, bool)
    flight = r.info["lidar"].get("same_flight_dem")
    used = {}
    for rel in DEM_SOURCES[r.key]:
        t = time.time()
        url = rel if rel.startswith("/vsi") else f"{DEM_1M}/{rel}"
        try:
            op = next((v for k, v in DEM_FRAME.items() if k in rel), None)
            de, dn = next((v for k, v in DEM_SHIFT.items() if k in rel), (0.0, 0.0))
            x0, y0, x1, y1 = r.aoi     # the value a feature has at (x + de, y + dn) in the file belongs at (x, y)
            a = warp_to_grid_op(url, r.aoi, op) if op else _warp_any(url, (x0 + de, y0 + dn, x1 + de, y1 + dn))
        except rasterio.errors.RasterioIOError:
            print(f"  {rel}: not on the server", flush=True)
            continue
        take = (out == NODATA) & (a != NODATA) & (a > -1000)
        out[take] = a[take]
        code[take] = SRC_LIDAR_3M if "ned19" in rel else SRC_LIDAR
        if flight and (rel.startswith(flight + "/") or (rel.startswith("/vsi") and flight in rel)):
            same |= take
        used[rel.split("/")[0] + "/" + rel.rsplit("/", 1)[1] if not rel.startswith("/vsi") else
             rel.rsplit("/", 1)[1]] = round(float(take.mean()), 4)
        print(f"  {rel.rsplit('/', 1)[1]}: {take.mean() * 100:.1f}% of the AOI in {time.time() - t:.0f}s", flush=True)
    return out, used, code, same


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

def tile_paths(d, x0, y0):
    """Each per-tile product's path, for those not written yet (a tile written before the return counts
    existed gets just those: its dtm and dsm stay as they were)."""
    paths = {k: d / k / f"{x0}_{y0}.tif" for k in ("dtm", "dsm", *COUNTS)}
    return {k: p for k, p in paths.items() if not p.exists()}


def ept_tile(url, x0, y0, d, resolution=EPT_RESOLUTION):
    """Grid one 1 km tile from the EPT: dtm/<x>_<y>.tif (IDW of ground), dsm/<x>_<y>.tif (max of first returns)
    and the COUNTS of first returns."""
    todo = tile_paths(d, x0, y0)
    if not todo:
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
    first = (a["ReturnNumber"] == 1) & np.isin(a["Classification"], (1, 2))
    for name, expr, sel, kind, window in (
            ("dtm", "Classification == 2", a["Classification"] == 2, "idw", 4),
            ("dsm", COUNTS["first_n"], first, "max", 1),
            ("first_n", COUNTS["first_n"], first, "count", 0),
            ("first_multi_n", COUNTS["first_multi_n"], first & (a["NumberOfReturns"] > 1), "count", 0)):
        if name in todo and sel.any():
            pdal.Pipeline(json.dumps([{"type": "filters.expression", "expression": expr},
                                      {**writer(todo[name], kind, window), **BIN[kind]}]), arrays=p.arrays).execute()
    return n


def tile_subprocess(key, x0, y0, coarse):
    # One interpreter per tile (see 10_lidar_tiles.py: PDAL holds the GIL and aborts on transient HTTP errors).
    # A tile whose finest octree node is unreadable on the server (a corrupt LAZ chunk table) is read
    # again at Seattle's coarser resolution, which stops one level above it; `coarse` collects those.
    # LAZ tiles and Crystal's flight-line stretches are local files: one attempt. COPC tiles are
    # streamed: retried as the EPT's are, each attempt with a fresh SAS token in its environment, and
    # stopped after COPC_TILE_S (a read can hang on connections the network has closed). POINTS_ENV
    # stays set after a laz resort, so the next resort in the same run reads it only if it is laz too.
    kind = RESORTS[key]["lidar"]["kind"]
    points = os.environ.get(POINTS_ENV) if kind == "laz" else None
    local = kind == "swath" or (kind == "laz" and points == "laz")
    for attempt in range(1 if local else 6):
        res_m = EPT_RESOLUTION if attempt < 3 else COARSE_RESOLUTION
        env = pckit.env(RESORTS[key]["lidar"]["copc"]["collection"]) if points == "copc" else None
        try:
            res = subprocess.run([sys.executable, "-I", "-X", "utf8", __file__, "--tile", key, str(x0), str(y0), str(res_m)],
                                 capture_output=True, text=True, env=env,
                                 timeout=COPC_TILE_S if points == "copc" else None)
        except subprocess.TimeoutExpired:
            res = subprocess.CompletedProcess([], 1, "", f"no answer in {COPC_TILE_S} s")
        if res.returncode == 0:
            if res_m != EPT_RESOLUTION and points != "copc":
                coarse.append([x0, y0])
            return int(res.stdout.strip().split()[-1])
        if not local:
            time.sleep(3 + 5 * (attempt % 3))
    raise RuntimeError(pckit.scrub(f"tile {x0},{y0}: {res.stderr.strip().splitlines()[-1:]}"))


# ------------------------------------------------------------------ laz -----

def laz_index(r):
    """The flight's LAZ tiles that reach the AOI (plus BUFFER), nearest the runs and lifts first, from the
    project's virtual point cloud (a STAC list of every tile with its outline) -> raw/laz_index.json."""
    path = r.raw / "laz_index.json"
    if path.exists():
        return json.loads(path.read_text())
    import geopandas as gpd
    from shapely.geometry import box, shape
    from shapely.ops import transform
    src = r.info["lidar"]
    vpc_path = r.raw / src["index"].rsplit("/", 1)[1]
    if not vpc_path.exists():
        download(src["index"], vpc_path, lambda rec: None, wait0=5.0)
    vpc = json.loads(vpc_path.read_text())
    to_utm = Transformer.from_crs("EPSG:4326", CRS, always_xy=True).transform
    x0, y0, x1, y1 = r.aoi
    reach = box(x0 - BUFFER, y0 - BUFFER, x1 + BUFFER, y1 + BUFFER)
    lines = gpd.read_file(r.work / "osm.gpkg", layer="pistes").geometry.union_all().union(
        gpd.read_file(r.work / "osm.gpkg", layer="lifts").geometry.union_all())
    tiles = []
    for f in vpc["features"]:
        g = transform(lambda x, y, z=None: to_utm(x, y), shape(f["geometry"]))
        if g.intersects(reach):
            assert pyproj_crs(f) == src["srs"], f"{f['id']}: {pyproj_crs(f)}, not {src['srs']}"
            tiles.append({"name": f["id"], "href": f["assets"]["data"]["href"].removeprefix("./"),
                          "points": f["properties"]["pc:count"], "bounds": [round(v, 1) for v in g.bounds],
                          "to_runs_m": round(g.distance(lines), 1)})
    tiles.sort(key=lambda t: (t["to_runs_m"], t["name"]))
    path.write_text(json.dumps(tiles, indent=1))
    return tiles


def laz_tiles(r):
    """The index's tiles within the source's reach_m of a run or lift: the ones fetched and gridded."""
    return [t for t in laz_index(r) if t["to_runs_m"] <= r.info["lidar"]["reach_m"]]


def pyproj_crs(feature):
    """The EPSG code of a VPC item's horizontal CRS, e.g. 'EPSG:2927'."""
    from pyproj import CRS as ProjCRS
    c = ProjCRS.from_wkt(feature["properties"]["proj:wkt2"])
    h = c.sub_crs_list[0] if c.is_compound else c
    return f"EPSG:{(h.source_crs if h.is_bound else h).to_epsg()}"   # bound: the header's null TOWGS84


def copc_index(r):
    """Planetary Computer's COPC copies of the flight's tiles that reach the AOI (plus BUFFER), from its
    STAC API -> raw/copc_index.json (hrefs unsigned; a token is added when a tile is read). Each tile's
    bounds are its points' extent (proj:bbox), in the COPC's own NAD83 / UTM 10N metres."""
    path = r.raw / "copc_index.json"
    if path.exists():
        return json.loads(path.read_text())
    import geopandas as gpd
    from pyproj import CRS as ProjCRS
    from shapely.geometry import box
    src = r.info["lidar"]["copc"]
    x0, y0, x1, y1 = r.aoi
    reach = box(x0 - BUFFER, y0 - BUFFER, x1 + BUFFER, y1 + BUFFER)
    lon, lat = Transformer.from_crs(CRS, "EPSG:4326", always_xy=True).transform(
        [x0 - BUFFER, x1 + BUFFER, x0 - BUFFER, x1 + BUFFER], [y0 - BUFFER, y0 - BUFFER, y1 + BUFFER, y1 + BUFFER])
    lines = gpd.read_file(r.work / "osm.gpkg", layer="pistes").geometry.union_all().union(
        gpd.read_file(r.work / "osm.gpkg", layer="lifts").geometry.union_all())
    tiles = []
    for it in pckit.search(src["collection"], (min(lon), min(lat), max(lon), max(lat))):
        p = it["properties"]
        if p.get("3dep:usgs_id") != src["project"]:
            continue
        g = box(*p["proj:bbox"][:2], *p["proj:bbox"][3:5])
        if not g.intersects(reach):
            continue
        h, v = ProjCRS.from_json_dict(p["proj:projjson"]).sub_crs_list
        assert f"EPSG:{h.to_epsg()}" == src["srs"] and v.axis_info[0].unit_name == src["z_unit"], \
            f"{it['id']}: {h.name} + {v.name}, not {src['srs']} with heights in {src['z_unit']}"
        tiles.append({"name": it["id"], "href": it["assets"]["data"]["href"], "points": p["pc:count"],
                      "bounds": [round(c, 1) for c in g.bounds], "to_runs_m": round(g.distance(lines), 1)})
    tiles.sort(key=lambda t: (t["to_runs_m"], t["name"]))
    path.write_text(json.dumps(tiles, indent=1))
    return tiles


def point_source(r, rep):
    """Where Baker's tiles come from this run: 'copc' (Planetary Computer, streamed), or 'laz' (rockyweb,
    downloaded) with --rockyweb or when Planetary Computer's STAC search or token service doesn't answer."""
    if "--rockyweb" in sys.argv:
        return "laz"
    try:
        tiles = copc_index(r)
        pckit.token(r.info["lidar"]["copc"]["collection"])
    except (OSError, ValueError, http.client.HTTPException) as e:   # ValueError: a bad JSON answer
        print(f"  Planetary Computer: {pckit.scrub(repr(e))}; downloading the LAZ tiles from rockyweb", flush=True)
        rep["copc_unavailable"] = pckit.scrub(repr(e))
        return "laz"
    rep["copc_tiles"] = len(tiles)
    rep["copc_points"] = sum(t["points"] for t in tiles)
    print(f"  {len(tiles)} COPC tiles over the AOI from Planetary Computer "
          f"({rep['copc_points'] / 1e9:.2f} G points), streamed", flush=True)
    return "copc"


def download(url, dest, log, wait0=20.0, wait_max=300.0, tries=200):
    """One file, resuming a partial .part with a Range request. rockyweb queues downloads and answers
    HTTP 429 ("a temporary error due to queuing requirements ... please re-try") until there is room:
    wait and ask again, longer each time. Every attempt goes into the log."""
    import urllib.error
    import urllib.request
    part = dest.with_suffix(dest.suffix + ".part")
    wait = wait0
    for attempt in range(1, tries + 1):
        have = part.stat().st_size if part.exists() else 0
        rec = {"utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "file": dest.name, "attempt": attempt,
               "from_byte": have}
        t = time.time()
        req = urllib.request.Request(url, headers={"User-Agent": "skiattle-pipeline (lidar for a ski game)",
                                                   **({"Range": f"bytes={have}-"} if have else {})})
        try:
            with urllib.request.urlopen(req, timeout=180) as res:
                if have and res.status != 206:
                    have = 0                     # the server sent the whole file
                total = int(res.headers["Content-Range"].split("/")[1]) if res.status == 206 else \
                    int(res.headers["Content-Length"])
                with open(part, "ab" if have else "wb") as f:
                    while b := res.read(1 << 20):
                        f.write(b)
            got = part.stat().st_size
            rec.update(status=res.status, bytes=got - have, s=round(time.time() - t, 1))
            if got == total:
                part.rename(dest)
                log(rec)
                return got
            rec["status"] = f"short: {got} of {total} bytes"
        except urllib.error.HTTPError as e:
            rec.update(status=e.code, s=round(time.time() - t, 1))
            if e.code not in (408, 429, 500, 502, 503, 504):
                log(rec)
                raise
        except (OSError, ValueError) as e:      # resets and timeouts mid-file: resume from what arrived
            rec.update(status=f"{type(e).__name__}: {e}", s=round(time.time() - t, 1),
                       bytes=(part.stat().st_size if part.exists() else 0) - have)
        log(rec)
        if rec.get("bytes", 0) > 0:
            wait = wait0                         # it was moving: ask again soon
        time.sleep(wait)
        wait = min(wait * 1.5, wait_max)
    raise RuntimeError(f"{dest.name}: not downloaded after {tries} attempts")


def fetch_laz(r, rep):
    """Every tile laz_tiles names into raw/laz/, LAZ_CONNECTIONS at a time; attempts -> work/laz_fetch.jsonl."""
    import threading
    tiles = laz_tiles(r)
    d = r.raw / "laz"
    d.mkdir(exist_ok=True)
    todo = [t for t in tiles if not (d / f"{t['name']}.laz").exists()]
    todo.sort(key=lambda t: not (d / f"{t['name']}.laz.part").exists())    # finish partial ones first
    lock = threading.Lock()
    logf = open(r.work / "laz_fetch.jsonl", "a")

    def log(rec):
        with lock:
            logf.write(json.dumps(rec) + "\n")
            logf.flush()

    t0 = time.time()
    done = len(tiles) - len(todo)
    print(f"  {len(tiles)} of the {len(laz_index(r))} LAZ tiles over the AOI are within "
          f"{r.info['lidar']['reach_m']} m of a run or lift ({sum(t['points'] for t in tiles) / 1e9:.2f} G points); "
          f"{done} already here, fetching {len(todo)}", flush=True)
    with ThreadPoolExecutor(LAZ_CONNECTIONS) as ex:
        futs = {ex.submit(download, r.info["lidar"]["url"] + t["href"], d / f"{t['name']}.laz", log): t for t in todo}
        for f in as_completed(futs):
            f.result()
            done += 1
            print(f"  {done}/{len(tiles)} LAZ tiles, {futs[f]['name']}, {(time.time() - t0) / 60:.1f} min", flush=True)
    logf.close()
    rep["laz_tiles"] = [len(tiles), len(laz_index(r))]
    rep["laz_points"] = sum(t["points"] for t in tiles)
    rep["laz_gb"] = round(sum(p.stat().st_size for p in d.glob("*.laz")) / 1e9, 2)
    return tiles


def tile_readers(r, points, x_lo, y_lo, x_hi, y_hi, only=None):
    """PDAL reader stages for the flight's tiles that overlap the box (UTM metres), each with the factor
    that turns its Z into metres: COPC streamed from Planetary Computer and cropped to the box as it is
    read, already in the frame's metres; or the rockyweb LAZ tiles, cropped in their own feet and then
    converted. `only`: the tile names (quarter-quad codes, e.g. q48121G6208) to use, all if None."""
    src = r.info["lidar"]
    box_utm = f"([{x_lo},{x_hi}],[{y_lo},{y_hi}])"
    tiles = copc_index(r) if points == "copc" else laz_tiles(r)
    out = []
    for t in tiles:
        b = t["bounds"]
        if not (b[0] < x_hi and b[2] > x_lo and b[1] < y_hi and b[3] > y_lo):
            continue
        if only is not None and not any(f"_{q}" in t["name"] for q in only):
            continue
        if points == "copc":
            out.append(([{"type": "readers.copc", "filename": pckit.sign(t["href"], src["copc"]["collection"]),
                          "bounds": box_utm, "threads": COPC_THREADS}], 1.0))
        else:
            # the box in the LAZ's own coordinates, a little larger, so only its points are reprojected
            xs, ys = Transformer.from_crs(src["utm"], src["srs"], always_xy=True).transform(
                [x_lo, x_hi, x_lo, x_hi], [y_lo, y_lo, y_hi, y_hi])
            native = f"([{min(xs) - 10:.1f},{max(xs) + 10:.1f}],[{min(ys) - 10:.1f},{max(ys) + 10:.1f}])"
            out.append(([{"type": "readers.las", "filename": str(r.raw / "laz" / f"{t['name']}.laz"),
                          "override_srs": src["srs"]},
                         {"type": "filters.crop", "bounds": native},
                         {"type": "filters.reprojection", "out_srs": src["utm"]}], src["z_to_m"]))
    return out


def laz_tile(r, x0, y0, d, points="copc", only=None):
    """Grid one 1 km tile from the flight's tiles that overlap it (tile_readers: COPC or LAZ), exactly as
    ept_tile grids the EPT's points: dtm/<x>_<y>.tif (IDW of ground, window 4), dsm/<x>_<y>.tif (max of
    first returns of classes 1 and 2) and the COUNTS of first returns. Each tile is streamed through PDAL
    with the noise and the returns no product uses dropped first, so a worker holds only the points it grids."""
    todo = tile_paths(d, x0, y0)
    if not todo:
        return 0
    x_lo, y_lo, x_hi, y_hi = x0 - BUFFER, y0 - BUFFER, x0 + TILE + BUFFER, y0 + TILE + BUFFER
    keep = ("X", "Y", "Z", "Classification", "ReturnNumber", "NumberOfReturns")
    parts = []
    for stages, z_to_m in tile_readers(r, points, x_lo, y_lo, x_hi, y_hi, only):
        p = pdal.Pipeline(json.dumps(stages + [
            {"type": "filters.expression",
             "expression": "Classification == 2 || (ReturnNumber == 1 && Classification == 1)"},
            {"type": "filters.crop", "bounds": f"([{x_lo},{x_hi}],[{y_lo},{y_hi}])"}]))
        for a in p.iterator(chunk_size=1_000_000):
            if len(a):
                a = repack_fields(a[list(keep)])
                a["Z"] *= z_to_m            # NAVD88 US survey feet (LAZ) -> metres; COPC is in metres
                parts.append(a)
    if not parts:
        return 0
    a = np.concatenate(parts)

    def writer(path, kind, window):
        return {"type": "writers.gdal", "filename": str(path), "resolution": 1.0, "origin_x": x0, "origin_y": y0,
                "width": TILE, "height": TILE, "output_type": kind, "window_size": window, "data_type": "float32",
                "nodata": NODATA, "gdalopts": "COMPRESS=DEFLATE,PREDICTOR=3,TILED=YES"}

    first = a["ReturnNumber"] == 1
    for name, sel, kind, window in (("dtm", a["Classification"] == 2, "idw", 4),
                                    ("dsm", first, "max", 1),
                                    ("first_n", first, "count", 0),
                                    ("first_multi_n", first & (a["NumberOfReturns"] > 1), "count", 0)):
        if name in todo and sel.any():
            pdal.Pipeline(json.dumps([{**writer(todo[name], kind, window), **BIN[kind]}]), arrays=[a[sel]]).execute()
    return len(a)


# ---------------------------------------------------------------- swath -----

def swath_index(r):
    """The flight lines that cross the runs and lifts (plus reach_m), each with the stretch of y it is wanted
    over, from the project's virtual point cloud -> raw/laz_index.json, which lazrange.py downloads in its
    order. With the source's rest_of_map, each line's stretches over the rest of the AOI follow, as items of
    their own (<line>_south, <line>_north, or <line>_map for a line that misses the runs): the runs first."""
    path = r.raw / "laz_index.json"
    if path.exists():
        return json.loads(path.read_text())
    import geopandas as gpd
    from shapely.geometry import box, shape
    src = r.info["lidar"]
    vpc_path = r.raw / src["index"].rsplit("/", 1)[1]
    if not vpc_path.exists():
        download(src["index"], vpc_path, lambda rec: None, wait0=5.0)
    vpc = json.loads(vpc_path.read_text())
    x0, y0, x1, y1 = r.aoi
    lines = gpd.read_file(r.work / "osm.gpkg", layer="pistes").geometry.union_all().union(
        gpd.read_file(r.work / "osm.gpkg", layer="lifts").geometry.union_all())
    reach = lines.buffer(src["reach_m"]).intersection(box(x0, y0, x1, y1))
    items = []
    for f in vpc["features"]:
        g = shape(f["geometry"])            # this legacy index gives each line's box in UTM metres
        assert g.bounds[0] > 1000, f"{f['id']}: footprint not in metres"
        part = g.intersection(reach)
        if not part.is_empty:
            items.append({"name": f["id"], "href": f["assets"]["data"]["href"].removeprefix("./"),
                          "flown": f["properties"]["datetime"][:10], "points": f["properties"]["pc:count"],
                          "bounds": [round(g.bounds[0], 1), round(part.bounds[1], 1), round(g.bounds[2], 1),
                                     round(part.bounds[3], 1)],
                          "y_range": [round(part.bounds[1], 1), round(part.bounds[3], 1)]})
    items.sort(key=lambda t: t["bounds"][0])
    if src.get("rest_of_map"):
        near = {t["name"]: t["y_range"] for t in items}
        rest = []
        whole = box(x0 - SWATH_BUFFER, y0 - SWATH_BUFFER, x1 + SWATH_BUFFER, y1 + SWATH_BUFFER)
        for f in vpc["features"]:
            g = shape(f["geometry"])
            over = g.intersection(whole)
            if over.is_empty:
                continue
            ya, yb = over.bounds[1], over.bounds[3]
            ra, rb = near.get(f["id"], (None, None))
            spans = [("_map", ya, yb)] if ra is None else [("_south", ya, ra), ("_north", rb, yb)]
            for suffix, a, b in spans:
                if b - a > 50:
                    rest.append({"name": f["id"] + suffix, "href": f["assets"]["data"]["href"].removeprefix("./"),
                                 "flown": f["properties"]["datetime"][:10], "points": f["properties"]["pc:count"],
                                 "bounds": [round(g.bounds[0], 1), round(a, 1), round(g.bounds[2], 1), round(b, 1)],
                                 "y_range": [round(a, 1), round(b, 1)]})
        items += sorted(rest, key=lambda t: t["bounds"][0])
    path.write_text(json.dumps(items, indent=1))
    return items


def swath_report(r):
    """What lazrange.py downloaded, for lidar.json."""
    items = swath_index(r)
    d = r.raw / "laz"
    have = [t for t in items if (d / f"{t['name']}.laz").exists()]
    assert have, f"{r.key}: no flight lines in raw/laz/; run r20_lidar.py --fetch {r.key}, then lazrange.py {r.key}"
    parts = [json.loads(line)["part"] for line in open(r.work / "laz_fetch.jsonl") if '"part"' in line]
    return {"swaths": [len(have), len(items)], "flown": sorted({t["flown"] for t in have}),
            "swath_points": sum(p["points"] for p in parts if (d / f"{p['name']}.laz").exists()),
            "swath_gb": round(sum((d / f"{t['name']}.laz").stat().st_size for t in have) / 1e9, 2),
            "swath_lines": len({t["href"] for t in have}),
            "swath_gb_whole_lines": round(sum({p["name"].removesuffix("_south").removesuffix("_north")
                                              .removesuffix("_map"): p["of_bytes"] for p in parts}.values()) / 1e9, 2)}


SMRF = {"slope": 0.3, "window": 18.0, "threshold": 0.5, "scalar": 1.25, "cell": 1.0}   # see swath_tile
SWATH_BUFFER = 60   # m of points round a tile for SMRF's opening (window 18 m) and the noise filter
MAX_TREE_M = 100    # returns this far above the ground are noise (r30_trees.py drops canopy over 100 m too)
GUIDE_M, GUIDE_SLOPE_M = 1.5, 2.0   # SMRF ground over GUIDE_M + GUIDE_SLOPE_M x tan(slope) above the DEMs is not ground


def swath_tile(r, x0, y0, d):
    """Grid one 1 km tile from the flight lines over it, as laz_tile does from classified tiles, but these
    returns are as flown (all class 1). Returns below the ground (multipath) are marked noise by PDAL's
    extended local minimum filter, ground is classified by SMRF (a progressive morphological filter; slope
    0.3 rather than 0.15 for mountain ground), and returns more than MAX_TREE_M above it (birds, haze) are
    noise too. Then dtm = IDW of ground (window 4) and dsm = max of first returns not noise. A statistical
    outlier test found the same ground on a test tile but also took 0.8 % of the returns, tree tips among
    them, and took three times as long."""
    dtm, dsm = d / "dtm" / f"{x0}_{y0}.tif", d / "dsm" / f"{x0}_{y0}.tif"
    if dtm.exists() and dsm.exists():
        return 0
    x_lo, y_lo, x_hi, y_hi = x0 - SWATH_BUFFER, y0 - SWATH_BUFFER, x0 + TILE + SWATH_BUFFER, y0 + TILE + SWATH_BUFFER
    files = [r.raw / "laz" / f"{t['name']}.laz" for t in swath_index(r)
             if t["bounds"][0] < x_hi and t["bounds"][2] > x_lo and t["bounds"][1] < y_hi and t["bounds"][3] > y_lo]
    files = [f for f in files if f.exists()]
    if not files:
        return 0
    keep = ("X", "Y", "Z", "Classification", "ReturnNumber", "NumberOfReturns")
    parts = []
    for f in files:
        p = pdal.Pipeline(json.dumps([
            {"type": "readers.las", "filename": str(f), "override_srs": r.info["lidar"]["srs"]},
            {"type": "filters.crop", "bounds": f"([{x_lo},{x_hi}],[{y_lo},{y_hi}])"}]))
        for a in p.iterator(chunk_size=1_000_000):
            if len(a):
                parts.append(repack_fields(a[list(keep)]))
    if not parts:
        return 0
    a = np.concatenate(parts)
    a["Classification"] = 1
    p = pdal.Pipeline(json.dumps([{"type": "filters.elm"},
                                  {"type": "filters.smrf", "ignore": "Classification[7:7]", **SMRF}]), arrays=[a])
    p.execute()
    a = p.arrays[0]
    guide_ground(r, a, (x_lo, y_lo, x_hi, y_hi))
    p = pdal.Pipeline(json.dumps([{"type": "filters.hag_nn"}]), arrays=[a])
    p.execute()
    a = p.arrays[0]
    a["Classification"][(a["HeightAboveGround"] > MAX_TREE_M) & (a["Classification"] != 2)] = 7

    def writer(path, kind, window):
        return {"type": "writers.gdal", "filename": str(path), "resolution": 1.0, "origin_x": x0, "origin_y": y0,
                "width": TILE, "height": TILE, "output_type": kind, "window_size": window, "data_type": "float32",
                "nodata": NODATA, "gdalopts": "COMPRESS=DEFLATE,PREDICTOR=3,TILED=YES"}

    for sel, w in ((a["Classification"] == 2, writer(dtm, "idw", 4)),
                   ((a["ReturnNumber"] == 1) & (a["Classification"] != 7), writer(dsm, "max", 1))):
        if sel.any():
            pdal.Pipeline(json.dumps([w]), arrays=[a[sel]]).execute()
    return len(a)


def guide_ground(r, a, box):
    """SMRF keeps the crowns of dense subalpine clumps as ground on steep slopes (Silver Basin: 3-5 m above the
    vendor's ground, under 4-10 m of canopy). The USGS DEMs over the map (work/guide_dem.tif, written by
    from_points) are bare earth from classified returns, Pierce County's own among them: ground returns more than
    GUIDE_M + GUIDE_SLOPE_M x tan(slope) above them go back to unclassified. In place; -> how many."""
    from rasterio.windows import from_bounds
    from scipy.ndimage import map_coordinates
    guide = r.work / "guide_dem.tif"
    g = a["Classification"] == 2
    if not guide.exists() or not g.any():
        return 0
    x_lo, y_lo, x_hi, y_hi = box
    with rasterio.open(guide) as src:
        win = from_bounds(x_lo, y_lo, x_hi, y_hi, src.transform)
        d = src.read(1, window=win, boundless=True, fill_value=NODATA)
    d = np.where(d == NODATA, np.nan, d)
    gy, gx = np.gradient(d)
    tol = GUIDE_M + GUIDE_SLOPE_M * np.hypot(gx, gy)
    ij = [y_hi - a["Y"][g] - 0.5, a["X"][g] - x_lo - 0.5]
    over = a["Z"][g] - map_coordinates(d, ij, order=1, cval=np.nan) > map_coordinates(tol, ij, order=1, cval=np.nan)
    a["Classification"][np.flatnonzero(g)[over]] = 1
    return int(over.sum())


def merge_tiles(r, kind):
    files = sorted(str(p) for p in (r.work / kind).glob("*.tif"))
    vrt = r.work / f"{kind}.vrt"
    x0, y0, x1, y1 = r.aoi
    gdal.BuildVRT(str(vrt), files, outputBounds=(x0, y0, x1, y1), xRes=1, yRes=1, srcNodata=NODATA, VRTNodata=NODATA)
    with rasterio.open(vrt) as s:
        return s.read(1)


def best_shift(a, ref, step=6):
    """Where the ground `a` sits against `ref` (both on the AOI grid, NODATA where empty): the (dE, dN) in metres
    that minimise the MAD of a(x + dE, y + dN) - ref(x, y), searched over +-2 m in 0.25 m steps, then in 0.05 m
    steps round the best, on every step-th cell each way."""
    from scipy.ndimage import map_coordinates
    ii, jj = np.nonzero((a != NODATA) & (ref != NODATA))
    ii, jj = ii[::step * step], jj[::step * step]
    if len(ii) < 1000:
        return None
    ref_v = ref[ii, jj]
    f = np.where(a == NODATA, np.nan, a)

    def mad(de, dn):
        d = map_coordinates(f, [ii - dn, jj + de], order=1, cval=np.nan) - ref_v
        d = d[np.isfinite(d)]
        return float(np.median(np.abs(d - np.median(d))))

    best = (0.0, 0.0)
    for half, st in ((2.0, 0.25), (0.3, 0.05)):
        grid = [(best[0] + u, best[1] + v) for u in np.arange(-half, half + 1e-9, st)
                for v in np.arange(-half, half + 1e-9, st)]
        best = min(grid, key=lambda c: mad(*c))
    return {"dE_m": round(float(best[0]), 2), "dN_m": round(float(best[1]), 2), "mad_m": round(mad(*best), 3),
            "mad_at_0_m": round(mad(0.0, 0.0), 3)}


def seam(dtm, usgs, have, from_usgs):
    """The step in the ground where it switches from returns to the DEM: dtm - usgs on the return cells that
    touch a DEM-filled cell (both have a height there)."""
    from scipy.ndimage import binary_dilation
    edge = have & binary_dilation(from_usgs) & (usgs != NODATA)
    d = (dtm - usgs)[edge]
    if not len(d):
        return None
    return {"cells": int(edge.sum()), "median_m": round(float(np.median(d)), 3),
            "mad_m": round(float(np.median(np.abs(d - np.median(d)))), 3),
            "p95_abs_m": round(float(np.percentile(np.abs(d), 95)), 3)}


def from_points(r, rep):
    """Ground and surface from the flight's returns (EPT or LAZ tiles), checked against and filled from
    USGS's 1 m DEM of the same flight."""
    for kind in ("dtm", "dsm", *COUNTS):
        (r.work / kind).mkdir(exist_ok=True)
    laz = r.info["lidar"]["kind"] in ("laz", "swath")
    if r.info["lidar"]["kind"] == "laz":
        t = time.time()
        os.environ[POINTS_ENV] = rep["points_from"] = point_source(r, rep)    # the tile subprocesses read it
        if rep["points_from"] == "laz":
            fetch_laz(r, rep)
        rep["fetch_s"] = round(time.time() - t, 1)
    elif laz:
        rep.update(swath_report(r))
    x0, y0, x1, y1 = r.aoi
    tiles = [(x, y) for y in range(y0, y1, TILE) for x in range(x0, x1, TILE)]
    # USGS's DEMs of the flights over the map: the cross-check and the fill below, and swath_tile's guide
    usgs, used, code, same = usgs_dem(r)  # same: the cells the cross-check may use, the flight's own DEM
    if r.info["lidar"]["kind"] == "swath":
        with rasterio.open(r.work / "guide_dem.tif", "w", **profile(r.aoi)) as dst:
            dst.write(usgs, 1)
    t0 = time.time()
    pts = done = 0
    coarse = []
    with ThreadPoolExecutor(LAZ_WORKERS if laz else 6) as ex:
        futs = [ex.submit(tile_subprocess, r.key, x, y, coarse) for x, y in tiles]
        for f in as_completed(futs):
            pts += f.result()
            done += 1
            if done % 10 == 0 or done == len(tiles):
                print(f"  {done}/{len(tiles)} tiles, {pts / 1e6:.0f}M points, {time.time() - t0:.0f}s", flush=True)
    rep["points_read"] = pts
    rep["tiles_read_coarse"] = coarse
    rep["stream_s"] = round(time.time() - t0, 1)
    dtm, dsm = merge_tiles(r, "dtm"), merge_tiles(r, "dsm")
    if r.info["lidar"]["kind"] != "swath":   # swath_tile grids no return counts; only Baker's trees read them
        counts = np.stack([np.where(c == NODATA, 0, c) for c in (merge_tiles(r, k) for k in COUNTS)])
        with rasterio.open(r.out / "first_returns_1m.tif", "w", **{**profile(r.aoi), "count": 2, "dtype": "uint16",
                                                                   "nodata": None, "predictor": 2}) as dst:
            dst.write(np.clip(counts, 0, 65535).astype(np.uint16))
    first = dsm != NODATA
    have = dtm != NODATA
    rep["ground_cells_from_returns"] = round(float(have.mean()), 4)
    # Cross-check: USGS's own 1 m DEM of the same flight, where both have ground from returns.
    both = have & same
    dz = (dtm - usgs)[both]
    rep["check_vs_usgs_1m_dem"] = {"tiles": used, "cells": int(both.sum()), "median_m": round(float(np.median(dz)), 3),
                                   "mad_m": round(float(np.median(np.abs(dz - np.median(dz)))), 3),
                                   "p95_abs_m": round(float(np.percentile(np.abs(dz), 95)), 3),
                                   "best_shift": best_shift(np.where(both, dtm, NODATA), usgs)}
    # Gaps in the streamed ground (forest floors no return reached at this resolution, or past the
    # flight's edge): USGS's 1 m DEM of the same flight, gridded from every ground return; then
    # interpolation from the edges; then the 1/3" seamless DEM.
    dem = dtm.copy()
    from_usgs = ~have & (usgs != NODATA)
    rep["seam_vs_usgs_1m_dem"] = seam(dtm, usgs, have, from_usgs)
    dem[from_usgs] = usgs[from_usgs]
    # The cells of returns next to a gap are IDW reaching up to 4 m from the nearest ground return, the least
    # sure of the returns' ground: blend them into the DEM, which now shares their frame, over FEATHER_M.
    from scipy.ndimage import distance_transform_cdt
    dist = distance_transform_cdt(~from_usgs, metric="chessboard")
    band = have & (usgs != NODATA) & (dist >= 1) & (dist <= FEATHER_M)   # dist < 0: no gap anywhere
    w = (dist[band] - 0.5) / FEATHER_M
    dem[band] = w * dtm[band] + (1 - w) * usgs[band]
    rep["seam_after_feather"] = seam(dem, usgs, have, from_usgs)
    src = np.where(have, SRC_LIDAR, np.where(from_usgs, code, SRC_FILLED)).astype(np.uint8)
    # Cells no lidar covers: interpolated from the edges of the lidar ground, blending into the 1/3" DEM by
    # FILL_M from them. GDAL's edge fill alone leaves terraces (it takes the nearest edge cell in each of four
    # directions), and where a gap opens past the flight's edge it ended in a step to the 1/3" DEM at FILL_M:
    # walls of 4-5 m where Crystal's flight lines end inside the map.
    from scipy.ndimage import distance_transform_edt
    gap = dem == NODATA
    edge = fillnodata(dem.copy(), mask=(~gap).astype("uint8"), max_search_distance=FILL_M,
                      smoothing_iterations=FILL_SMOOTH)
    dem = seamless_fill(r, dem, used)
    near = gap & (edge != NODATA) & (dem != NODATA)
    w = np.clip(1 - distance_transform_edt(gap)[near] / FILL_M, 0, 1)
    dem[near] = w * edge[near] + (1 - w) * dem[near]
    dem[gap & (edge != NODATA) & (dem == NODATA)] = edge[gap & (edge != NODATA) & (dem == NODATA)]
    src[gap & (edge == NODATA)] = SRC_SEAMLESS
    rep["ground_cells_from_usgs_1m_dem"] = round(float(from_usgs.mean()), 4)
    # Trees where the flight has no first returns (Stevens west of the county line, Baker's north-east
    # ridges): the canopy map. It is kept for r30_trees.py to check the lidar's trees against.
    chm, lost = meta_chm(r)
    with rasterio.open(r.out / "canopy_map_1m.tif", "w", **profile(r.aoi)) as dst:
        dst.write(chm, 1)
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
    dem, used, src, _ = usgs_dem(r)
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
        x0, y0 = int(sys.argv[3]), int(sys.argv[4])
        kind = r.info["lidar"]["kind"]
        print(laz_tile(r, x0, y0, r.work, os.environ.get(POINTS_ENV, "copc")) if kind == "laz" else
              swath_tile(r, x0, y0, r.work) if kind == "swath" else
              ept_tile(r.info["lidar"]["url"], x0, y0, r.work, float(sys.argv[5])))
        return
    if sys.argv[1:2] == ["--fetch"]:
        for key in keys(sys.argv[2:]):
            if RESORTS[key]["lidar"]["kind"] == "laz":
                fetch_laz(Resort(key), {})
            elif RESORTS[key]["lidar"]["kind"] == "swath":
                n = len(swath_index(Resort(key)))
                print(f"{key}: {n} flight lines in raw/laz_index.json; download them with lazrange.py {key}")
        return
    for key in keys(sys.argv[1:]):
        r = Resort(key)
        t0 = time.time()
        rep = {"source": r.info["lidar"], "aoi": r.aoi}
        print(f"{key}: aoi {r.aoi}, {r.info['lidar']['kind']} source", flush=True)
        dem, dsm, src = (from_dem if r.info["lidar"]["kind"] == "dem" else from_points)(r, rep)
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
