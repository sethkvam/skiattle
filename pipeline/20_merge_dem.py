"""Merge lidar DTM, lidar DSM and CUDEM topobathy into the true-scale master DEM.

Outputs (data/out):
  dem_1m.tif        bare earth + bathymetry, NAVD88 m, true scale (the master)
  dsm_1m.tif        lidar first-return surface (buildings, bridges, trees)

Rules, per 1 m cell:
  lidar ground present                      -> lidar DTM
  inside a water polygon or CUDEM < MSL     -> CUDEM (bathymetry)
  otherwise (under buildings, small voids)  -> DTM interpolated from the edges
"""

import time

import geopandas as gpd
import numpy as np
import rasterio
from osgeo import gdal
from rasterio.features import rasterize
from rasterio.fill import fillnodata
from rasterio.windows import Window

from config import CRS, OUT, RES, WORK, XMAX, XMIN, YMAX, YMIN

PUGET_MSL = 1.309  # NAVD88 m, NOAA 9447130 (Seattle) 1983-2001 epoch
BLOCK = 2000
HALO = 300  # fill search distance under the largest buildings
NODATA = -9999.0


def build_vrt(kind):
    files = sorted(str(p) for p in (WORK / kind).glob("*.tif"))
    vrt = WORK / f"{kind}.vrt"
    gdal.BuildVRT(str(vrt), files, outputBounds=(XMIN, YMIN, XMAX, YMAX),
                  xRes=RES, yRes=RES, srcNodata=NODATA, VRTNodata=NODATA)
    return vrt


def water_polygons():
    osm = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons",
                        where="natural='water' OR landuse='reservoir' OR other_tags LIKE '%\"water\"=>%'",
                        columns=["name", "natural", "other_tags"])
    osm = osm[osm.geometry.notna()].to_crs(CRS)
    return osm


def main():
    t0 = time.time()
    OUT.mkdir(parents=True, exist_ok=True)
    dtm_vrt, dsm_vrt = build_vrt("dtm"), build_vrt("dsm")
    water = water_polygons()
    print(f"VRTs + {len(water)} water polygons in {time.time()-t0:.1f}s", flush=True)

    width, height = int((XMAX - XMIN) / RES), int((YMAX - YMIN) / RES)
    profile = dict(driver="GTiff", width=width, height=height, count=1, dtype="float32",
                   crs=CRS, transform=rasterio.transform.from_origin(XMIN, YMAX, RES, RES),
                   nodata=NODATA, compress="deflate", predictor=3, tiled=True,
                   blockxsize=512, blockysize=512, BIGTIFF="YES")
    stats = {"lidar": 0, "bathy": 0, "filled": 0, "empty": 0}
    with rasterio.open(dtm_vrt) as dtm_src, rasterio.open(WORK / "bathy" / "cudem_1m.tif") as bathy_src, \
            rasterio.open(OUT / "dem_1m.tif", "w", **profile) as dst:
        for by in range(0, height, BLOCK):
            for bx in range(0, width, BLOCK):
                # Read with a halo so interpolation under buildings sees both edges.
                x0, y0 = max(bx - HALO, 0), max(by - HALO, 0)
                x1, y1 = min(bx + BLOCK + HALO, width), min(by + BLOCK + HALO, height)
                win = Window(x0, y0, x1 - x0, y1 - y0)
                dtm = dtm_src.read(1, window=win)
                bathy = bathy_src.read(1, window=win)
                tr = dtm_src.window_transform(win)
                wmask = rasterize(((g, 1) for g in water.geometry), out_shape=dtm.shape,
                                  transform=tr, fill=0, dtype="uint8").astype(bool)

                have = dtm != NODATA
                is_water = ~have & (wmask | ((bathy != NODATA) & (bathy < PUGET_MSL)))
                # Treat water as known (from bathymetry) so fills never bleed land
                # surfaces out over the bay.
                seed = np.where(have, dtm, np.where(is_water & (bathy != NODATA), bathy, NODATA))
                filled = fillnodata(seed.copy(), mask=(seed != NODATA).astype("uint8"),
                                    max_search_distance=HALO, smoothing_iterations=0)
                out = np.where(have, dtm, np.where(is_water, bathy, filled))
                gap = (out == NODATA) & (bathy != NODATA)
                out[gap] = bathy[gap]

                cy, cx = by - y0, bx - x0
                ch, cw = min(BLOCK, height - by), min(BLOCK, width - bx)
                core = (slice(cy, cy + ch), slice(cx, cx + cw))
                stats["lidar"] += int(have[core].sum())
                stats["bathy"] += int((~have & is_water)[core].sum())
                stats["filled"] += int((~have & ~is_water & (out != NODATA))[core].sum())
                stats["empty"] += int((out[core] == NODATA).sum())
                dst.write(out[core].astype("float32"), 1, window=Window(bx, by, cw, ch))
            print(f"rows {by+BLOCK}/{height} done, {time.time()-t0:.0f}s", flush=True)
    total = width * height
    print({k: f"{v/total*100:.2f}%" for k, v in stats.items()})

    gdal.Translate(str(OUT / "dsm_1m.tif"), str(dsm_vrt),
                   creationOptions=["COMPRESS=DEFLATE", "PREDICTOR=3", "TILED=YES", "BIGTIFF=YES"])

    print(f"Total runtime: {(time.time()-t0)/60:.1f} min")


if __name__ == "__main__":
    main()
