"""Shared constants for the Seattle terrain pipeline.

All rasters use EPSG:32610 (UTM 10N, metres) with NAVD88 heights in metres.
The USGS EPT copy of the lidar is stored in EPSG:3857 with no datum shift
applied, so its coordinates are effectively NAD83(2011); OSM is WGS84. In
Seattle the two differ by roughly 1-1.5 m horizontally, which is below the
alignment tolerance used in verification.
"""
import math
from pathlib import Path

import numpy as np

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

# Structures under exaggeration. The ground is exaggerated by k. Structures keep
# their true height up to LOW_RISE_M and are stretched by the tower scale from
# TOWER_M up, linearly in between. With true-height towers, k = 3 drops the Space
# Needle below the skyline seen from Kerry Park; tower scale 2 keeps every famous
# viewpoint's landmark order (README, "Vertical exaggeration").
LOW_RISE_M, TOWER_M = 15.0, 60.0


def structure_scale(h, tower_scale):
    """Vertical stretch applied to a structure of true height h (array or float)."""
    return 1.0 + (tower_scale - 1.0) * np.clip((h - LOW_RISE_M) / (TOWER_M - LOW_RISE_M), 0.0, 1.0)


def structure_top(base, uphill, height, k, tower_scale):
    """Engine roof height. The roof keeps its true height above the uphill ground
    (stretched for towers), so exaggerated slopes never bury a wall. Roofs set into
    a hillside (below their uphill ground) still clear their base by 3 m."""
    top = k * uphill + structure_scale(height, tower_scale) * (base + height - uphill)
    return np.maximum(top, k * base + 3.0)


PUGET_MSL = 1.309  # NAVD88 m, NOAA 9447130 (Seattle) 1983-2001 epoch
# NGS SY4314 "SEATTLE SPACE NEEDLE" (third-order intersection station, NAD83(1991)).
NEEDLE_LON_LAT = (-122.3492842417, 47.6205015806)

# Sun for every render: Seattle, 20 Feb 2027 14:00 PST (NOAA solar position).
SUN_ALTITUDE_AZIMUTH_DEG = (27.8, 207.1)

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
