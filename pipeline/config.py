"""Shared constants for the Seattle terrain pipeline.

All rasters use EPSG:32610 (UTM 10N, metres) with NAVD88 heights in metres.
The USGS EPT copy of the lidar is stored in EPSG:3857 with no datum shift
applied, so its coordinates are effectively NAD83(2011); OSM is WGS84. In
Seattle the two differ by roughly 1-1.5 m horizontally, which is below the
alignment tolerance used in verification.
"""
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data"
RAW = DATA / "raw"
WORK = DATA / "work"
OUT = DATA / "out"

CRS = "EPSG:32610"

# Seattle city limits (OSM relation extent) snapped outward to 1 km.
XMIN, XMAX = 540_000, 560_000
YMIN, YMAX = 5_258_000, 5_288_000
TILE = 1000  # metres
RES = 1.0  # master DEM resolution, metres

# Godot frame: x = east, y = up, z = south, metres from ORIGIN_E/N. Terrain3D's
# import_images snaps the import position down to its region grid (1024 vertices
# x 2 m), so the origin is chosen to put the map's NW corner on a region corner.
ENGINE_SPACING = 2.0
REGION_M = 1024 * ENGINE_SPACING
ORIGIN_E = XMIN + math.ceil((XMAX - XMIN) / 2 / REGION_M) * REGION_M
ORIGIN_N = YMAX - math.ceil((YMAX - YMIN) / 2 / REGION_M) * REGION_M

EPT_URL = "https://s3-us-west-2.amazonaws.com/usgs-lidar-public/WA_KingCo_1_2021/ept.json"
# EPT octree resolution in EPSG:3857 units (~2 m on the ground at 47.6N).
# Benchmarked on Queen Anne: 0.10 m RMSE vs full density on a 1 m grid.
EPT_RESOLUTION = 3.0

CUDEM_BASE = "https://chs.coast.noaa.gov/htdata/raster2/elevation/NCEI_ninth_Topobathy_2014_8483/wash_pugetsound"
CUDEM_TILES = [
    "ncei19_n47x75_w122x50_2023v1.tif",
    "ncei19_n47x75_w122x25_2023v1.tif",
    "ncei19_n47x50_w122x50_2023v1.tif",
    "ncei19_n47x50_w122x25_2023v1.tif",
]
