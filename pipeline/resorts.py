"""The three ski-area maps: Mt. Baker, Stevens Pass and Crystal Mountain.

Each resort is its own map, built by the r*.py scripts into data/resorts/<key>/ and
game/resorts/<key>/. The frame is the same as Seattle's: UTM 10N metres with NAVD88 heights,
and in Godot x = east, y = up, z = south from the resort's own origin. The ground is at true
scale (no exaggeration): real mountains don't need it, and the checks against the resorts'
published elevations read straight off the engine heights.

The area of interest (aoi) is the OSM ski-area boundary, its pistes and lifts, buffered by
AOI_BUFFER_M and snapped out to whole kilometres (r10_osm.py writes it to
data/resorts/<key>/aoi.json; every later script reads it from there).

Lidar, per resort (see r20_lidar.py for why the three kinds):
  stevens  USGS 3DEP WA_CentralWildfire_1_D22 (2022), streamed from the Entwine point tiles
           like Seattle's King County flight: ground and first returns
  baker    USGS 3DEP WA Western North 2016 QL1, the flight's own tiles (it has no Entwine copy over
           Baker), streamed as COPC from Microsoft Planetary Computer, or downloaded as LAZ from USGS
           rockyweb: ground and first returns
  crystal  Pierce County's 2010 flight lines from USGS rockyweb, the stretches within reach of the runs
           and lifts (lazrange.py): ground classified here, and first returns
"""
import json
import math

from config import DATA, ROOT

RESORT_DATA = DATA / "resorts"
GAME_RESORTS = ROOT / "game" / "resorts"
AOI_BUFFER_M = 1500.0   # past the outermost run or lift: the ridges a rider sees from the lifts
SPACING = 2.0           # engine vertex spacing, as Seattle
REGION_M = 1024 * SPACING

RESORTS = {
    "baker": {
        "title": "Mt. Baker",
        "osm": ("relation", 19108017),
        # The tiles are in NAD83(HARN) / Washington South, US survey feet, heights NAVD88 feet (their
        # headers); the index is the project's virtual point cloud, with each tile's outline. They go to
        # UTM 10N on their own datum (EPSG:3740), the frame of USGS's 1 m DEM of the flight and of the
        # rest of the map, which takes NAD83 as WGS84 (config.py). PROJ's NAD83(HARN) -> WGS 84 path
        # goes through the HARN grid and puts the ground 1.3 m north-west of that DEM. All 44 tiles are
        # streamed from Planetary Computer's COPC copies ("copc"): USGS's 2018 re-delivery of the same
        # returns in NAD83 / UTM 10N and NAVD88 metres, converted on their own datum (r20_copc_check.py:
        # the LAZ points to 3 mm), so they are taken as they are. Without Planetary Computer (or with
        # --rockyweb) the LAZ tiles within reach_m of a run or lift are downloaded from rockyweb instead:
        # all 44 are 8.2 GB, hours at its pace; past them the ground is that DEM and the trees the canopy map.
        "lidar": {"kind": "laz", "project": "WA_Western_North_2016", "year": 2016, "reach_m": 600,
                  "copc": {"collection": "3dep-lidar-copc", "project": "USGS_LPC_WA_Western_North_2016_LAS_2018",
                           "srs": "EPSG:26910", "z_unit": "metre"},
                  "index": "https://prd-tnm.s3.amazonaws.com/StagedProducts/Elevation/LPC/Projects/"
                           "WA_Western_WA_QL1_LiDAR_2016_B16/WA_Western_North_2016/WA_Western_North_2016.vpc",
                  "url": "https://rockyweb.usgs.gov/vdelivery/Datasets/Staged/Elevation/LPC/Projects/"
                         "WA_Western_WA_QL1_LiDAR_2016_B16/WA_Western_North_2016/",
                  "srs": "EPSG:2927", "utm": "EPSG:3740", "z_to_m": 1200 / 3937,
                  "same_flight_dem": "WA_Western_North_2016"},
        "road": "SR 542 (Mount Baker Highway)",
    },
    "stevens": {
        "title": "Stevens Pass",
        "osm": ("way", 1564558952),
        "lidar": {"kind": "ept", "project": "WA_CentralWildfire_1_D22", "year": 2022,
                  "url": "https://s3-us-west-2.amazonaws.com/usgs-lidar-public/WA_CentralWildfire_1_D22/ept.json",
                  "same_flight_dem": "WA_CentralWildfire_D22"},
        "road": "US 2 (Stevens Pass Highway)",
    },
    "crystal": {
        "title": "Crystal Mountain",
        "osm": ("relation", 11518092),
        # Pierce County's lidar, flown over the ski area on 2010-10-19..21 by Watershed Sciences; USGS keeps it
        # as one LAZ file per flight line (about 1.4 x 25 km, north-south), in NAD83 / UTM 10N metres with
        # NAVD88 metres, all class 1: the returns as flown, before the vendor classified ground. Only the
        # stretch of each line within reach_m of a run or lift is downloaded (lazrange.py), and ground is
        # classified here (SMRF). Its own DEM is USGS's 1/9 arc-second one of the same project, from Pierce
        # County's 3 ft bare-earth grid. NAD83 is taken as WGS84 as everywhere else (config.py).
        "lidar": {"kind": "swath", "project": "ARRA_WA_PIERCECO_2010", "year": 2010, "reach_m": 600,
                  "rest_of_map": True,
                  "index": "https://prd-tnm.s3.amazonaws.com/StagedProducts/Elevation/LPC/Projects/legacy/"
                           "ARRA_WA_PIERCECO_2010/ARRA_WA_PIERCECO_2010.vpc",
                  "url": "https://rockyweb.usgs.gov/vdelivery/Datasets/Staged/Elevation/LPC/Projects/legacy/"
                         "ARRA_WA_PIERCECO_2010/",
                  "srs": "EPSG:26910", "same_flight_dem": "wa_pierceco_2011"},
        "road": "SR 410 (Chinook Pass Highway) and Crystal Mountain Boulevard",
    },
}


class Resort:
    """One resort's paths, area and Godot frame."""

    def __init__(self, key):
        self.key = key
        self.info = RESORTS[key]
        self.title = self.info["title"]
        self.data = RESORT_DATA / key
        self.raw = self.data / "raw"
        self.work = self.data / "work"
        self.out = self.data / "out"
        self.game = GAME_RESORTS / key
        for d in (self.raw, self.work, self.out):
            d.mkdir(parents=True, exist_ok=True)

    @property
    def aoi(self):
        """(xmin, ymin, xmax, ymax), UTM 10N metres, whole kilometres."""
        return tuple(json.loads((self.data / "aoi.json").read_text())["utm"])

    @property
    def origin(self):
        """(E, N) of Godot's origin: the AOI centre, put on a Terrain3D region corner measured from the
        AOI's north-west corner (Terrain3D snaps its import position to the region grid)."""
        x0, y0, x1, y1 = self.aoi
        return (x0 + math.ceil((x1 - x0) / 2 / REGION_M) * REGION_M,
                y1 - math.ceil((y1 - y0) / 2 / REGION_M) * REGION_M)

    def gx(self, e):
        return e - self.origin[0]

    def gz(self, n):
        return self.origin[1] - n


def keys(argv):
    """Resort keys named on the command line, or all three."""
    ks = [a for a in argv if a in RESORTS]
    return ks or list(RESORTS)
