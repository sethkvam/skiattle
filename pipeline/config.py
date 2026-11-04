"""Shared constants for the Seattle terrain pipeline.

All rasters use EPSG:32610 (UTM 10N, metres) with NAVD88 heights in metres.
The USGS EPT copy of the lidar is stored in EPSG:3857 with no datum shift
applied, so its coordinates are effectively NAD83(2011); OSM is WGS84. In
Seattle the two differ by roughly 1-1.5 m horizontally, which is below the
alignment tolerance used in verification.
"""
import json
import math
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data"
RAW = DATA / "raw"
WORK = DATA / "work"
OUT = DATA / "out"

CRS = "EPSG:32610"


def run_lines():
    """The hand-picked runs' lines, {name: {"en": [...], ...}}, from 51_runs.py. A first build's first
    50_export_engine.py comes before it, so {} then: the landmarks read them only for their clearance
    reports, and the steps' second 50_export_engine.py has them."""
    f = OUT / "run_lines.json"
    if not f.exists():
        print(f"no {f.name} yet: no run clearance in this pass's reports", flush=True)
        return {}
    return json.loads(f.read_text())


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
    top = engine_y(uphill, k) + structure_scale(height, tower_scale) * (base + height - uphill)
    return np.maximum(top, engine_y(base, k) + 3.0)


PUGET_MSL = 1.309  # NAVD88 m, NOAA 9447130 (Seattle) 1983-2001 epoch

# Ground under exaggeration. The relief is exaggerated by k above a shore band and
# kept true at the waterline, so seawalls, pier decks, docked ships and everything
# built on the waterfront keep their real heights above the water: the local
# stretch dE/dz rises smoothly from 1 at mean sea level to k at SHORE_BAND_M above
# it. Above the band E(z) = k z - (k - 1) SHORE_BAND_M / 2, so the city keeps the
# k-fold relief, 20 m lower; the Sound stays at k x MSL. Every height in the
# engine goes through engine_y: terrain, bridge decks, water levels, tree bases
# and the ground each structure stands on.
SHORE_BAND_M = 20.0


def _relief(h):
    """f(h): the part of the height h above MSL that is exaggerated; f' = smoothstep(h / band)."""
    h = np.asarray(h, float)
    x = np.clip(h / SHORE_BAND_M, 0.0, 1.0)
    return np.where(h >= SHORE_BAND_M, h - SHORE_BAND_M / 2, SHORE_BAND_M * (x ** 3 - x ** 4 / 2))


def engine_y(z, k):
    """Godot y of the ground at true NAVD88 height z (array or float)."""
    out = np.asarray(z, float) + (k - 1.0) * (PUGET_MSL + _relief(np.asarray(z, float) - PUGET_MSL))
    return float(out) if np.ndim(out) == 0 else out


def engine_slope(z, k):
    """dE/dz at true height z: the local vertical stretch of the ground."""
    x = np.clip((np.asarray(z, float) - PUGET_MSL) / SHORE_BAND_M, 0.0, 1.0)
    return 1.0 + (k - 1.0) * (3 * x ** 2 - 2 * x ** 3)


_BAND = np.linspace(PUGET_MSL, PUGET_MSL + SHORE_BAND_M, 2001)


def true_z(y, k):
    """Inverse of engine_y: the true height whose ground sits at Godot y."""
    y = np.asarray(y, float)
    lo, hi = engine_y(_BAND[0], k), engine_y(_BAND[-1], k)
    out = np.where(y <= lo, y - (k - 1.0) * PUGET_MSL,
                   np.where(y >= hi, (y + (k - 1.0) * SHORE_BAND_M / 2) / k,
                            np.interp(y, engine_y(_BAND, k), _BAND)))
    return float(out) if np.ndim(out) == 0 else out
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
