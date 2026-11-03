"""Street-skiing spots -> data/out/street_spots.json and street_spots.png
(after 20_merge_dem.py, 30_buildings.py and 35_trees.py; reads the engine's
exaggeration from data/out/engine/manifest.json when it exists).

The rails, stair sets, ledges, banks, gaps and drops a city edit is filmed on,
found in the survey data rather than placed by hand:

- Stairways: OSM highway=steps (not indoor, tunnels or escalators). A
  flight whose top is within LANDING m of another's bottom, and lower,
  carries on from it, so a hillside stairway broken by landings and the
  streets it crosses is one run of kinked rails. The profile is the 1 m
  lidar ground every metre along it, or the lidar surface for a flight on
  hard ground that climbs a structure the ground model lacks: one OSM puts
  on a bridge or a raised layer, or whose tagged steps read flat on the
  ground and as built risers on the surface. A stairway with a handrail tagged on at least half
  its length is a rail, the rest are stair sets (gaps). OSM step_count,
  where tagged, checks the lidar: drop / steps is the riser height, 15-19 cm
  on built stairs. Flights of one OSM name either side of a gap wider than
  LANDING, up to STREET_GAP m, stay separate spots (a bar across the street
  would be wrong), and each carries the whole stairway's figures: the Howe
  Street Stairs cross Lakeview Boulevard in a 39 m gap.
- Rails: OSM barrier=handrail on its own. One whose ground varies under FLATBAR_DROP along it is a flat bar, not a
  stair or ramp rail.
- Ledges and walls: OSM barrier=wall and retaining_wall. The height is the
  OSM height tag where there is one. A retaining wall's is otherwise the
  ground step across it (lidar ground OFFSET m either side, less the
  terrain's own slope across it), and a free-standing wall's the lidar
  surface on it above the ground: the median, or over WALL_SUSPECT_M the 20th
  percentile, since crowns, roofs and decks only ever read high. Above
  WALL_SUSPECT_M a wall whose two figures differ by WALL_UNSURE_M, or under
  canopy, and any wall on a bridge or deck, is height_from "lidar-unverified"
  and capped at WALL_SUSPECT_M. LEDGE_M is ledge height, above it a wall to
  drop off or ride. Against the walls OSM gives a height: retaining walls come
  out 0.20 m low (median), 88 % in the right class; free-standing walls: see
  the README, Street spots.
- Plaza ledges: a granite ledge or planter edge has no OSM tag, so read the full-density returns (returnkit.py)
  over each plaza (highway=pedestrian or place=square area), a metre clear of footprints and clear of roads, water
  and every OSM barrier or stair. On a 0.5 m grid of last returns, cells at LEDGE_M over the local ground (the median
  cell within 2.5 m) make connected lines. A line at least WALL_MIN_M long, no wider than RET_LEDGE_W, not a ring
  or a wiggle, is a ledge if its top reads along it as one level band of returns, with no gap over RET_SOLID_GAP, with
  a face on both sides, few returns halfway up those faces (a mound's have many), and little else low around it. A
  second pass joins straight rows of thin blocks across gaps of up to RET_GAP (broken: true), as along Westlake's
  fountain: blocks about 0.7 m long every 2 m. The game places a row as a marker, since a box along its line would
  stand across the gaps. Fetching the tiles needs the network the first time, about 5 tiles a second; after that
  the step runs offline. They are candidates: see the README, which has what a sample of them reads as.
- Banks: smooth concrete on a walkway or plaza (lidar ground returns only,
  NAIP NDVI below BANK_NDVI; 2 m clear of building outlines and their eaves;
  not on roads, ramps, bridges, car parks, building sites, beaches or the
  shore) at BANK_DEG, at least BANK_AREA m2 and BANK_RISE m high. They are
  candidates: about half of them are banks on the aerial photos (the
  International Fountain's bowl, the Ship Canal's sloped banks); the rest
  are building sites, roofs or freeway shoulders. Banks against buildings
  are not found at all: the lidar files many roofs as ground, and dry
  summer grass reads as bare in NAIP, so near buildings every candidate was
  a roof edge or a lawn.
- Skateparks: OSM sport=skateboard areas.
- Gaps: two walkable surfaces GAP_M apart at a height step across a road. The ground across each road: a level top
  it climbs GAP_STEP to, a walkway at that lip and one across the road, GAP_STEP lower, no building between and
  the air clear on the surface model and then on the returns, which see the fence along the top of a retaining wall.
- Wallrides: a wall spot of WALLRIDE_H or more with a walkway along its foot for WALLRIDE_RUN m on hard, clear, nearly
  level ground, its height read again from that foot on the returns. Marks the stretch; the wall spot is the wall.
- Banks to walls: banks()' test up against a wall or building, read on the returns: a smooth plane of single
  returns, and past its top a wall, not a level crest. Very few survive: see the README.
- Roof drops: an edge of a low roof, ROOF_M over the ground at its foot, about flat, with a clear and nearly level
  landing below it on a walkway or hard open ground.
- The last four are markers in the game: the terrain, the wall spot or the building is the thing itself.

Heights are true NAVD88 metres. Each spot also carries its line in the Godot
frame (x east, y up, z south; y is config.engine_y of the ground), and the
angle it rides at in the engine: the exaggeration steepens a 30 deg stair
to about 60 deg above the shore band.

usage: 56_street_spots.py (s3-us-west-2.amazonaws.com allowed, unless data/raw/ept_tiles holds the plazas already)
"""
import itertools
import json
import re
import time

import geopandas as gpd
import matplotlib
import numpy as np
from pyproj import Transformer
import rasterio
from rasterio.enums import Resampling
from rasterio.features import rasterize
from rasterio.windows import Window, from_bounds
from scipy import ndimage
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import dijkstra
from scipy.spatial import cKDTree
from shapely.geometry import LineString, Point, box
from shapely.ops import unary_union

from config import CRS, OUT, RAW, WORK, engine_slope, engine_y
from meshkit import gx, gz
import returnkit

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

NODATA = -9999.0
STEP = 1.0           # m between profile samples
LANDING = 30.0       # m from one flight's bottom to the next one's top that still makes one stairway (a street or plaza crossed)
STREET_GAP = 45.0    # m, the same across a wider street when the flights share an OSM name (Howe's 39 m over Lakeview Boulevard)
MIN_DROP = 1.0       # m; less than this is a curb, not a stair set
RISER = (0.15, 0.19) # m, a built stair's riser height
FLATBAR_DROP = 0.3   # m a handrail's ground may vary along it and it still be a flat bar, not a stair or ramp rail
OFFSET = 2.0         # m either side of a retaining wall where its ground is read
LEDGE_M = (0.25, 1.2)
WALL_MIN_M = 4.0     # m of wall length worth riding
WALL_SUSPECT_M = 3.0 # m; S6's threshold: 13 of the 14 free-standing walls with an OSM height are 2 m or under
WALL_UNSURE_M = 1.0  # m between a wall's median and 20th percentile that says the median is not the wall (S6)
DSM_REACH = 1.41     # m, how far a return reaches in the DSM: PDAL writers.gdal's default radius, resolution x sqrt(2)
PLAZA_LEDGE_W = 4.0  # m of mask: a ledge up to 1.2 m wide, plus DSM_REACH either side
LEVEL_M = 0.4        # m between the 10th and 90th percentile of height along a ledge: a ledge's top is level
RET_GROUND = 2.5     # m, the radius of the local ground a low structure is read over
RET_RAISED = 1.2     # m, the most the local ground may stand over the DEM and still be the ground
RET_CELL = 0.5       # m, the grid full-density returns are read on over a plaza: about 5 first returns a cell
RET_SHARE = 0.34     # share of a cell's last returns at ledge height that makes it part of a structure
RET_CLEAR = 1.2      # m, how far a low structure keeps from an OSM barrier or stair, which is a spot already or a fence
RET_LEDGE_W = 3.0    # m, the widest low structure that is still a ledge and not a raised slab
RET_ASPECT = 3.0     # a line's length over its width: a round plinth or a planter's top is no ledge
RET_ASPECT_SHORT = 6.0  # the same under RET_LONG: a short, wide line is a block, not a ledge
RET_TURN = 0.35      # radians a metre, a radius of about 3 m: a tighter line is a ring round a tree or a wiggle
RET_BROKEN_M = 10.0  # m, the shortest row of blocks that counts as a broken ledge
RET_LATERAL = 0.5    # m, the width of a row's offset bins
RET_GAP = 2.0        # m, the widest gap a row of blocks jumps
RET_MOUND = 0.14     # share of the returns over a line and its sides halfway up it: above this it's a mound
RET_BROKEN_ALONG = 0.85  # share of a row's blocks whose top reads LEDGE_M[0] or more over the local ground
RET_SOLID_GAP = 1.0  # m, the longest stretch of a line with no return on its top
RET_TOP_SHARE = 0.8  # share of a line's length with a return within RET_TOP_BAND of its top
RET_ROW_SHARE = 0.65 # the same for a row, whose blocks stand apart and can step between each other
RET_ROW_WIDE = 1.5   # m to either side of a row's block where something low makes it too wide to be a ledge
RET_ROW_THIN = 0.7   # share of a row's blocks that must be thin
RET_ROW_HITS = 3.0   # returns at ledge height a metre along a row: fewer is something too thin to stand on
RET_ROW_LEVEL = 0.5  # m, LEVEL_M for a row: its blocks stand apart, so it can step between them
RET_COVER = 0.4      # share of a row's half-metre bins with a block in them
RET_CLUTTER = 4.0    # m, the ring round a line read for other low things
RET_CLUTTER_MAX = 0.05  # the share of that ring at ledge height above which a short line or a row is left out
RET_LONG = 8.0       # m, a solid line this long stays whatever is round it
RET_TOP_BAND = 0.1   # m round a line's fitted top that counts as on it: a ledge's top on these returns is a few cm thick
RET_TOP = 85         # the percentile of the returns over a line that reads as its top
RET_STATION = 0.5    # m between readings along a candidate's line
RET_SIDE = 1.1       # m of surface read beyond the structure's edge on each side
RET_FACE = 0.15      # m the surface beyond must lie under the top to make that side a face
RET_WALL = 1.0       # m the surface beyond must stand over the top to be a wall behind a bench, not the next stair
RET_ALONG = 0.8      # share of a line's stations where its top reads LEDGE_M[0] or more over the local ground
RET_TWO_SIDED = 0.7  # share of a line's stations with a face on both sides
RET_ROUGH = 0.08     # m, the most the top may wander from its own running median
BANK_DEG = (18.0, 40.0)
BANK_AREA = 20.0     # m2
BANK_RISE = 1.5      # m
HARD_NDVI = 0.15     # NAIP NDVI below this is pavement, concrete or roof, not a canopy
BANK_NDVI = 0.0      # below this, concrete (plazas -0.06 to -0.02), not summer-dry grass (0.02 to 0.14)
ROAD_M = 6.0         # m either side of a road, bridge or parking aisle that is not a bank
BLOCK, HALO = 2000, 8
GAP_M = (3.0, 10.0)  # m from lip to landing: docs/STREET_SPOT_REFERENCE.md's working figure
GAP_STEP = 0.5       # m, the least the lip stands over the road and the landing, more than a curb and a crown
GAP_LEVEL = 0.25     # m over 2 m beyond the lip: the walkway a rider comes along is about level
GAP_ROAD_STEP = 3.0  # m between readings along a road
GAP_WALK_M = 1.5     # m from the lip or landing to a walkway's line: half a sidewalk and OSM's scatter
GAP_CLEAR = 0.3      # m a surface may stand over the flight line: a curb, the DSM's reach
GAP_HEAD = 3.0       # m over the flight line where a surface is overhead (a crown) and not in the way
GAP_MERGE = 15.0     # m along a road between readings of one wall: closer ones are one gap
GAP_CORRIDOR = 1.0   # m either side of the flight line read on the returns
GAP_RUN_IN = 2.0     # m before the lip and past the landing, read on the returns too
GAP_HITS = 4         # returns in that corridor make an obstacle: fewer may be a wire
WALLRIDE_H = 2.0     # m, docs/STREET_SPOT_REFERENCE.md's working figure
WALLRIDE_RUN = 6.0   # m of walkway along the foot, about a second at the 20-35 km/h it is hit at
WALLRIDE_FOOT = 1.5  # m out from the wall, past the DSM's reach
WALLRIDE_WALK = 3.0  # m from that line to a walkway
WALLRIDE_CLEAR = 0.5 # m, the most the surface model may stand over the ground at the foot
WALLRIDE_DEG = 15.0  # true degrees along the foot
WALLRIDE_ON = 1.5    # m from a wall's line in which its top is read on the returns: OSM's line can be a metre off
ROOF_M = (2.0, 5.0)  # m, the reference's roof drop
ROOF_LOOK_M = 7.0    # m of 30_buildings.py's height: taller isn't worth reading, whichever edge is low
ROOF_AREA = 20.0     # m2, under this is a shed or a bus stop
ROOF_STEP = 2.0      # m round a footprint
ROOF_IN = (1.5, 3.5) # m in from the outline: past the DSM's reach, and further on to see the roof's pitch
ROOF_OUT = (2.0, 6.0)  # m out from the outline: the foot, past the DSM's reach, and the landing
ROOF_FLAT = 0.3      # m between those two readings of the roof: about 8 deg
ROOF_CLEAR = 0.3     # m, the most the surface may stand over the ground at the foot and the landing
ROOF_LEVEL = 0.6     # m between the foot and the landing: about 8 deg
ROOF_WALK = 2.0      # m from the landing to a walkway
ROOF_EDGE = 4.0      # m of edge: a rider needs a stretch to go off
BANK_WALL_M = 2.0    # m from a bank's top to a wall or building line
BANK_WALL_H = 2.0    # m the surface must stand over the bank's top past it
BANK_WALK = 5        # m from a bank's foot to the walkways' mask, which is itself 3 m either side of a path
BANK_CORRIDOR = 1.5  # m either side of a bank's fall line read on the returns
BANK_SPLIT = 0.25    # share of the pulses on a bank that may split: more is planting or a crown
BANK_SCATTER = 0.12  # m, the median distance of a bank's returns from their plane
BANK_LEVEL = 0.5     # share of the returns just past a bank's top at its height: more and the ground carries on level
RAIL_TAGS = {"yes", "both", "multiple", "left", "right", "center"}

# docs/STREET_SPOT_REFERENCE.md's table, to check the finder against: name, lat, lon, search radius, the
# kinds that count, the OSM name the spot must carry, the published step count (Seattle Parks, Wikipedia)
# and the tallest the spot can honestly be unless flagged unverified.
KNOWN = [
    ("Howe Street Stairs", 47.63582, -122.32325, 150.0, ("rail", "stairs"), "Howe", 388, None),
    ("Blaine Street Stairs", 47.63493, -122.32181, 150.0, ("rail", "stairs"), "Blaine", 293, None),
    ("Harbor Steps", 47.60675, -122.33859, 60.0, ("rail", "stairs"), "Harbor", None, None),
    ("Pike Street Hillclimb", 47.60825, -122.34152, 60.0, ("rail", "stairs"), "Pike", None, None),
    ("Yesler Hillclimb", 47.59993, -122.31974, 60.0, ("rail", "stairs"), "Yesler", None, None),
    ("Galer Street stairs", 47.63231, -122.34838, 60.0, ("rail", "stairs"), "Galer", None, None),
    ("Crockett Street stairs", 47.63802, -122.34146, 60.0, ("rail", "stairs"), "Crockett", None, None),
    ("West Howe Street stairs", 47.63603, -122.37324, 80.0, ("rail", "stairs"), "West Howe", None, None),
    ("South Lane Street stairs", 47.59664, -122.29016, 60.0, ("rail", "stairs"), "South Lane", None, None),
    ("Day Street Hillclimb", 47.59034, -122.29336, 60.0, ("rail", "stairs"), "Day Street", None, None),
    ("Randolph Avenue stairs", 47.60666, -122.28596, 60.0, ("rail", "stairs"), "Randolph", None, None),
    ("UW Red Square rail", 47.65603, -122.30944, 120.0, ("rail", "stairs"), None, None, None),
    ("Westlake Plaza ledges", 47.61091, -122.33699, 80.0, ("ledge",), None, None, None),
    ("Seattle Center Skate Plaza", 47.62141, -122.34672, 60.0, ("skatepark",), None, None, None),
    ("Lower Woodland skatepark", 47.66779, -122.34223, 60.0, ("skatepark",), None, None, None),
    ("Ballard Bowl", 47.67046, -122.38566, 60.0, ("skatepark",), None, None, None),
    ("Delridge Skatepark", 47.56446, -122.36419, 60.0, ("skatepark",), None, None, None),
    ("Jefferson Park skatepark", 47.56922, -122.30909, 60.0, ("skatepark",), None, None, None),
    ("Roxhill Skatepark", 47.52064, -122.36948, 60.0, ("skatepark",), None, None, None),
    ("Judkins Park skatepark", 47.59166, -122.30409, 60.0, ("skatepark",), None, None, None),
    ("Marginal Way Skatepark", 47.57583, -122.33942, 60.0, ("skatepark",), None, None, None),
    ("Freeway Park", 47.60970, -122.33150, 200.0, ("bank", "ledge", "wall"), None, None, 3.0),
    ("International Fountain bowl", 47.62225, -122.35199, 60.0, ("bank",), None, None, None),
]
WESTLAKE_FOUNTAIN = np.array([549807.5, 5273289.0])  # the trench down the fountain's middle, on the returns
WESTLAKE_REACH = 12.0  # m from it to the middle of a line that counts as beside the fountain
STEPS_OFF = 0.25     # of the published count, the most a stairway's steps can be off and still be right (S6)


def tag(other, key):
    if not isinstance(other, str):
        return None
    m = re.search(r'"%s"=>"([^"]*)"' % re.escape(key), other)
    return m.group(1) if m else None


def parse_m(v):
    m = re.match(r"\s*([\d.]+)\s*(m|ft|')?", v or "")
    if not m:
        return np.nan
    x = float(m.group(1))
    return x * 0.3048 if m.group(2) in ("ft", "'") else x


class Ground:
    """Bilinear lidar ground (true metres) at UTM points, NaN off the survey."""

    def __init__(self, path):
        self.src = rasterio.open(path)

    def __call__(self, xy):
        xy = np.asarray(xy, float)
        x0, y0 = xy.min(0) - 3
        x1, y1 = xy.max(0) + 3
        win = from_bounds(x0, y0, x1, y1, self.src.transform).round_offsets().round_lengths()
        a = self.src.read(1, window=win, boundless=True, fill_value=NODATA).astype(float)
        a[a == NODATA] = np.nan
        inv = ~self.src.window_transform(win)
        c, r = inv * (xy[:, 0], xy[:, 1])
        return ndimage.map_coordinates(a, [r - 0.5, c - 0.5], order=1, mode="nearest", cval=np.nan)


class NDVI:
    """NAIP NDVI (2 m, nearest) at UTM points."""

    def __init__(self, path):
        self.src = rasterio.open(path)

    def __call__(self, xy):
        rn = np.array(list(self.src.sample(np.asarray(xy, float))), np.float32)
        return (rn[:, 1] - rn[:, 0]) / (rn[:, 1] + rn[:, 0] + 1e-6)


def resample(line, step=STEP):
    n = max(int(np.ceil(line.length / step)), 1)
    return np.array([line.interpolate(d).coords[0] for d in np.linspace(0, line.length, n + 1)])


def engine_line(xy, z, k):
    return [[round(gx(e), 2), round(float(engine_y(h, k)), 2), round(gz(n), 2)] for (e, n), h in zip(xy, z)]


def engine_deg(true_deg, z, k):
    return float(np.degrees(np.arctan(np.tan(np.radians(true_deg)) * engine_slope(z, k))))


# ---------------------------------------------------------------- stairs ----

class Flight:
    """One OSM stair way, top to bottom, on the surface its steps are."""

    def __init__(self, r, ground, surface, ndvi):
        self.r = r
        xy = resample(r.geometry)
        z = ground(xy)
        t = r.other_tags
        self.rail = tag(t, "handrail") in RAIL_TAGS or any(tag(t, f"handrail:{s}") == "yes"
                                                            for s in ("left", "right", "center"))
        sc = tag(t, "step_count")
        self.steps = int(sc) if sc and sc.isdigit() else None
        # The ground model has no decks: a flight up to a footbridge or terrace reads flat on it. The
        # lidar surface is the step there, but it also holds handrails and canopy, so it is used only on
        # a flight OSM puts on a structure, or one whose tagged steps are flat on the ground and a
        # built stair on the surface, on hard ground.
        s = surface(xy)
        layer = tag(t, "layer") or "0"
        raised = tag(t, "bridge") is not None or (layer.isdigit() and int(layer) > 0)
        if self.steps and not raised:
            raised = np.ptp(z) / self.steps < RISER[0] / 2 and RISER[0] - 0.03 <= np.ptp(s) / self.steps <= RISER[1] + 0.03
        self.on_structure = bool(raised and np.isfinite(s).all() and np.nanmedian(ndvi(xy)) < HARD_NDVI
                                 and np.ptp(s) > np.ptp(z))
        if self.on_structure:
            z = s
        if z[0] < z[-1]:
            xy, z = xy[::-1], z[::-1]
        self.xy, self.z = xy, z
        self.ok = bool(np.isfinite(z).all())


def stairways(ground, k):
    cols = ["osm_id", "name", "other_tags"]
    steps = gpd.read_file(WORK / "osm.gpkg", layer="lines", columns=cols, where="highway='steps'").to_crs(CRS)
    inside = steps.other_tags.map(lambda t: tag(t, "indoor") == "yes" or tag(t, "tunnel") is not None
                                  or tag(t, "conveying") is not None)
    surface = Ground(OUT / "dsm_1m.tif")
    ndvi = NDVI(RAW / "naip_ndvi" / "naip.vrt")
    fl = [f for f in (Flight(r, ground, surface, ndvi) for _, r in steps[~inside].iterrows()) if f.ok]

    risers = np.array([(np.ptp(f.z) / f.steps, f.steps) for f in fl if f.steps and f.steps >= 5])
    tree = cKDTree(np.array([f.xy[0] for f in fl]))
    nxt, taken = link_flights(fl, tree, range(len(fl)), LANDING)
    by_head, tail = {}, {}
    for i in range(len(fl)):
        if i in taken:
            continue
        chain = [i]
        while chain[-1] in nxt:
            chain.append(nxt[chain[-1]])
        s = stairway([fl[j] for j in chain], ground, k)
        if s:
            by_head[i] = s
            tail[i] = chain[-1]

    # A stairway OSM names, carrying on across a street wider than LANDING: its pieces stay apart.
    def same_name(i, j):
        return j in by_head and isinstance(fl[i].r["name"], str) and fl[i].r["name"] == fl[j].r["name"]
    across, crossed = link_flights(fl, tree, tail.values(), STREET_GAP, same_name)
    for h in by_head:
        if h in crossed:
            continue
        group = [h]
        while tail[group[-1]] in across:
            group.append(across[tail[group[-1]]])
        if len(group) > 1:
            pieces = [by_head[g] for g in group]
            whole = whole_stairway(pieces)
            for piece in pieces:
                piece["stairway"] = whole
    return list(by_head.values()), risers


def link_flights(fl, tree, ends, radius, keep=None):
    """Which flight each of ends carries on into: {flight: next}, {next: flight}. A flight follows another
    when its top is within radius of the other's bottom and lower down. Of those, the one that goes on
    down furthest, less a metre per 10 m of landing: a stairway carries on down its main flights, not into
    the stub at a doorway beside its landing."""
    nxt, best, taken = {}, {}, {}
    for i in ends:
        f = fl[i]
        for j in tree.query_ball_point(f.xy[-1], radius):
            g = fl[j]
            if j == i or g.z[0] > f.z[-1] + 0.5 or g.z[-1] >= f.z[-1] or (keep and not keep(i, j)):
                continue
            score = float(f.z[-1] - g.z[-1] - np.hypot(*(g.xy[0] - f.xy[-1])) / 10)
            if score > best.get(i, (-np.inf,))[0]:
                best[i] = (score, j)
    for i, (_, j) in sorted(best.items(), key=lambda x: -x[1][0]):
        if j not in taken:
            taken[j] = i
            nxt[i] = j
    return nxt, taken


def whole_stairway(pieces):
    """The figures of a stairway split across streets, top piece first."""
    top, bottom = np.array(pieces[0]["utm"][0]), np.array(pieces[-1]["utm"][-1])
    gaps = sum(float(np.hypot(*(np.array(b["utm"][0]) - np.array(a["utm"][-1]))[:2])) for a, b in zip(pieces, pieces[1:]))
    return {"flights": sum(p["flights"] for p in pieces), "steps": sum(p["steps"] for p in pieces),
            "steps_tagged": all(p["steps_tagged"] for p in pieces), "drop_m": round(float(top[2] - bottom[2]), 2),
            "length_m": round(sum(p["length_m"] for p in pieces) + gaps, 1)}


def stairway(flights, ground, k):
    xy, z, on = [flights[0].xy[:1]], [flights[0].z[:1]], []
    for a, b in zip([None] + flights[:-1], flights):
        if a is not None:
            gap = resample(LineString([a.xy[-1], b.xy[0]]))[1:-1]
            if len(gap):
                xy.append(gap)
                z.append(ground(gap))
                on += [False] * len(gap)
        xy.append(b.xy[1:] if a is None else b.xy)
        z.append(b.z[1:] if a is None else b.z)
        on += [True] * (len(b.xy) - (1 if a is None else 0))
    xy, z, on = np.vstack(xy), np.concatenate(z), np.array(on)
    if not np.isfinite(z).all():
        return None
    drop = float(z[0] - z[-1])
    if drop < MIN_DROP:
        return None
    seg = np.hypot(*np.diff(xy, axis=0).T)
    stair_drop = float(sum(np.ptp(f.z) for f in flights))
    run = float(seg[on].sum())
    deg = float(np.degrees(np.arctan2(stair_drop, run)))
    lengths = np.array([f.r.geometry.length for f in flights])
    rail = sum(l for f, l in zip(flights, lengths) if f.rail) >= 0.5 * lengths.sum()
    tagged = all(f.steps for f in flights)
    names = sorted({f.r["name"] for f in flights if isinstance(f.r["name"], str)})
    return {
        "kind": "rail" if rail else "stairs",
        "name": " / ".join(names) or None,
        "osm_ids": [int(f.r.osm_id) for f in flights],
        "flights": len(flights),
        "steps": sum(f.steps for f in flights) if tagged else int(round(stair_drop / np.mean(RISER))),
        "steps_tagged": tagged,
        "on_structure": any(f.on_structure for f in flights),
        "drop_m": round(drop, 2),
        "length_m": round(float(seg.sum()), 1),
        "deg": round(deg, 1),
        "engine_deg": round(engine_deg(deg, float(np.median(z)), k), 1),
        "utm": [[round(e, 1), round(n, 1), round(float(h), 2)] for (e, n), h in zip(xy, z)],
        "line": engine_line(xy, z, k),
    }


def handrails(ground, k):
    g = gpd.read_file(WORK / "osm.gpkg", layer="lines", columns=["osm_id", "name"],
                      where="barrier='handrail'").to_crs(CRS)
    out = []
    for _, r in g.iterrows():
        if r.geometry.length < 3:
            continue
        xy = resample(r.geometry)
        z = ground(xy)
        if not np.isfinite(z).all():
            continue
        if z[0] < z[-1]:
            xy, z = xy[::-1], z[::-1]
        drop = float(z[0] - z[-1])
        deg = float(np.degrees(np.arctan2(drop, r.geometry.length)))
        # Over its whole length, not end to end: a rail up one side of a hump isn't level.
        out.append({"kind": "flatbar" if np.ptp(z) < FLATBAR_DROP else "rail",
                    "name": r["name"] if isinstance(r["name"], str) else None,
                    "osm_ids": [int(r.osm_id)], "flights": 0, "drop_m": round(drop, 2),
                    "length_m": round(r.geometry.length, 1), "deg": round(deg, 1),
                    "engine_deg": round(engine_deg(deg, float(np.median(z)), k), 1),
                    "utm": [[round(e, 1), round(n, 1), round(float(h), 2)] for (e, n), h in zip(xy, z)],
                    "line": engine_line(xy, z, k)})
    return out


# ----------------------------------------------------------------- walls ----

def free_wall_height(over, on_structure, ndvi):
    """A free-standing wall's height from the lidar surface over the ground along it, and whether that is
    unverified. Crowns, roofs and decks only ever read high, so a tall median takes the 20th percentile; if
    the two disagree, or the wall is under canopy or on a deck, the reading is not the wall's."""
    h = float(np.nanmedian(over))
    if not np.isfinite(h):
        return h, False
    suspect = h > WALL_SUSPECT_M
    low = float(np.nanpercentile(over, 20))
    unverified = on_structure or (suspect and (h - low > WALL_UNSURE_M or ndvi >= HARD_NDVI))
    if suspect:
        h = low
    return (min(h, WALL_SUSPECT_M) if unverified else h), unverified


def walls(ground, k):
    g = gpd.read_file(WORK / "osm.gpkg", layer="lines", columns=["osm_id", "name", "barrier", "other_tags"],
                      where="barrier IN ('wall','retaining_wall')").to_crs(CRS)
    g = g[g.length >= WALL_MIN_M]
    dsm = rasterio.open(OUT / "dsm_1m.tif")
    ndvi = NDVI(RAW / "naip_ndvi" / "naip.vrt")
    out = []
    for _, r in g.iterrows():
        xy = resample(r.geometry)
        z = ground(xy)
        if not np.isfinite(z).all():
            continue
        # A parapet on a bridge or deck (I-5's raised lanes): the ground model runs under the deck, so a
        # height read off the lidar is mostly the deck's.
        layer = tag(r.other_tags, "layer") or "0"
        on_structure = tag(r.other_tags, "bridge") is not None or (layer.isdigit() and int(layer) > 0)
        h = parse_m(tag(r.other_tags, "height"))
        source = "osm"
        if not np.isfinite(h):
            unverified = False
            if r.barrier == "retaining_wall":
                t = np.gradient(xy, axis=0)
                t /= np.linalg.norm(t, axis=1, keepdims=True) + 1e-9
                nrm = np.c_[-t[:, 1], t[:, 0]]
                zl, zr = ground(xy + OFFSET * nrm), ground(xy - OFFSET * nrm)
                zl2, zr2 = ground(xy + 2 * OFFSET * nrm), ground(xy - 2 * OFFSET * nrm)
                # The step across the wall, less the slope the ground has anyway (read further out).
                step = np.abs(zl - zr) - np.abs((zl2 - zl) + (zr - zr2)) / 2
                h = float(np.nanmedian(step))
                upper = np.where(zl > zr, 1.0, -1.0)
                xy_top = xy + 0.5 * upper[:, None] * nrm
                z = ground(xy_top)
                xy = xy_top
            else:
                s = np.array([v[0] for v in dsm.sample(xy)], float)
                s[s == NODATA] = np.nan
                h, unverified = free_wall_height(s - z, on_structure, float(np.nanmedian(ndvi(xy))))
            source = "lidar-unverified" if unverified else "lidar"
        if not np.isfinite(h) or h < LEDGE_M[0]:
            continue
        kind = "ledge" if h <= LEDGE_M[1] else "wall"
        out.append({"kind": kind, "barrier": r.barrier, "name": r["name"] if isinstance(r["name"], str) else None,
                    "osm_ids": [int(r.osm_id)], "height_m": round(h, 2), "height_from": source,
                    "on_structure": on_structure,
                    "length_m": round(r.geometry.length, 1),
                    "utm": [[round(e, 1), round(n, 1), round(float(v), 2)] for (e, n), v in zip(xy, z)],
                    "line": engine_line(xy, z, k)})
    return out


# ------------------------------------------------------- built ground, shared ----

def plaza_areas():
    return gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["osm_id", "osm_way_id", "name"],
                         where="other_tags LIKE '%\"highway\"=>\"pedestrian\"%' OR other_tags LIKE '%\"place\"=>\"square\"%'"
                         ).to_crs(CRS)


def off_limits():
    """Where nothing lidar reads on built ground is a feature."""
    # Roads, their ramps and decks, and car parks: the lidar keeps the ground on ramps and overpasses.
    roads = gpd.read_file(WORK / "osm.gpkg", layer="lines", columns=["highway"],
                          where="(highway IS NOT NULL AND highway NOT IN ('footway','path','pedestrian','steps',"
                                "'cycleway','track','bridleway')) OR other_tags LIKE '%\"bridge\"=>%' OR railway IS NOT NULL"
                          ).to_crs(CRS)
    # Car parks, building sites, beaches and the shore's riprap are bare and steep too.
    bare = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["amenity"],
                         where="amenity='parking' OR other_tags LIKE '%\"bridge\"=>%' OR landuse IN ('construction',"
                               "'brownfield','quarry') OR natural IN ('beach','sand','shingle','bare_rock','scree')"
                         ).to_crs(CRS)
    water = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["natural"],
                          where="natural='water' OR landuse='reservoir'").to_crs(CRS)
    shore = gpd.read_file(WORK / "osm.gpkg", layer="lines", columns=["name"],
                          where="other_tags LIKE '%\"natural\"=>\"coastline\"%'").to_crs(CRS)
    wide = roads.highway.isin(["motorway", "motorway_link", "trunk", "trunk_link"])
    return gpd.GeoSeries(list(roads.geometry.buffer(np.where(wide, 3 * ROAD_M, ROAD_M))) + list(bare.geometry)
                         + list(water.geometry.buffer(10.0))
                         + list(shore.geometry.buffer(15.0)), crs=CRS)


def burn(shapes, sindex, bounds, shape, transform, **kw):
    """The shapes that touch bounds, as a boolean mask."""
    ids = sindex.query(box(*bounds))
    if not len(ids):
        return np.zeros(shape, bool)
    return rasterize(((shapes.iloc[i], 1) for i in ids), out_shape=shape, transform=transform, dtype="uint8", **kw) > 0


# ---------------------------------------------------------- plaza ledges ----

def centreline(cells):
    """The longest path through a connected mask, kept to its middle: rows and columns, end to end."""
    clear = ndimage.distance_transform_edt(np.pad(cells, 1))[1:-1, 1:-1]
    rr, cc = np.nonzero(cells)
    at = np.full(cells.shape, -1)
    at[rr, cc] = np.arange(len(rr))
    ii, jj, cost = [], [], []
    for dr, dc, step in ((0, 1, 1.0), (1, 0, 1.0), (1, 1, 2 ** 0.5), (1, -1, 2 ** 0.5)):
        r2, c2 = rr + dr, cc + dc
        ok = (r2 >= 0) & (r2 < cells.shape[0]) & (c2 >= 0) & (c2 < cells.shape[1])
        a = np.nonzero(ok)[0]
        a = a[at[r2[a], c2[a]] >= 0]
        b = at[r2[a], c2[a]]
        w = step / np.minimum(clear[rr[a], cc[a]], clear[rr[b], cc[b]])
        ii += [a, b]
        jj += [b, a]
        cost += [w, w]
    g = coo_matrix((np.concatenate(cost), (np.concatenate(ii), np.concatenate(jj))), shape=(len(rr), len(rr))).tocsr()
    d = dijkstra(g, indices=0)
    d[~np.isfinite(d)] = -1
    start = int(np.argmax(d))
    d, before = dijkstra(g, indices=start, return_predecessors=True)
    d[~np.isfinite(d)] = -1
    path = [int(np.argmax(d))]
    while path[-1] != start:
        path.append(int(before[path[-1]]))
    path = np.array(path[::-1])
    return rr[path], cc[path]


class LowGrid:
    """Last returns over a plaza on a RET_CELL grid. A last return is the lowest thing a pulse saw, so a ledge under
    a thin crown still reads. Height is over the local ground, the median cell within RET_GROUND m, not the DEM: the
    DEM dips 0.7 m along Westlake's fountain, so the plaza beside it reads as a ledge. share is the part of a cell's
    last returns at ledge height, not their median: a ledge 0.4 m wide straddles two cells."""

    def __init__(self, bounds, ground):
        x0, y0, x1, y1 = bounds
        self.tr = rasterio.transform.from_origin(x0, y1, RET_CELL, RET_CELL)
        self.shape = (int(np.ceil((y1 - y0) / RET_CELL)), int(np.ceil((x1 - x0) / RET_CELL)))
        H, W = self.shape
        r = returnkit.returns_in(x0, y0, x1, y1)
        last = r["rn"] == r["nr"]
        x, y, z = r["x"][last], r["y"][last], r["z"][last]
        iy = np.minimum(((y1 - y) / RET_CELL).astype(int), H - 1)
        ix = np.minimum(((x - x0) / RET_CELL).astype(int), W - 1)
        key = iy * W + ix
        order = np.lexsort((z, key))
        u, start, cnt = np.unique(key[order], return_index=True, return_counts=True)
        med = np.full(H * W, np.nan)
        med[u] = z[order][start + cnt // 2]
        med = med.reshape(H, W)
        fill = ndimage.distance_transform_edt(~np.isfinite(med), return_distances=False, return_indices=True)
        rad = int(RET_GROUND / RET_CELL)
        yy, xx = np.mgrid[-rad:rad + 1, -rad:rad + 1]
        self.base = ndimage.median_filter(med[tuple(fill)], footprint=xx * xx + yy * yy <= rad * rad)
        h = z - self.base[iy, ix]
        band = (h >= LEDGE_M[0]) & (h <= LEDGE_M[1])
        n = np.bincount(key, minlength=H * W).reshape(H, W)
        self.share = np.bincount(key, band, minlength=H * W).reshape(H, W) / np.maximum(n, 1)
        # A local ground well over the DEM is a roof's or a canopy's: a hip roof's ridges read as ledges on it.
        cols, rows = np.meshgrid(x0 + (np.arange(W) + 0.5) * RET_CELL, y1 - (np.arange(H) + 0.5) * RET_CELL)
        dem = ground(np.c_[cols.ravel(), rows.ravel()]).reshape(H, W)
        self.raised = ~(self.base - dem <= RET_RAISED)
        self.tree = cKDTree(np.c_[x, y]) if len(x) else None
        self.xyz = np.c_[x, y, z]
        self.inv = ~self.tr

    def base_at(self, p):
        c, r = self.inv * (p[0], p[1])
        return self.base[min(max(int(r), 0), self.shape[0] - 1), min(max(int(c), 0), self.shape[1] - 1)]


def ledge_mask(g, inside, blocked):
    """Cells of a low structure, closed across one cell: a return's scatter breaks a thin line, but ground between
    two bollards is wider than that, so a row of them stays a row."""
    low = (g.share >= RET_SHARE) & inside & ~blocked & ~g.raised
    closed = ndimage.binary_closing(low, structure=np.ones((3, 3))) & inside & ~blocked
    lab, _ = ndimage.label(closed, structure=np.ones((3, 3)))
    return lab, low


def ledge_section(line, width, g, at=None):
    """Read a candidate's line on the returns, every RET_STATION m: is there a top along it, level to itself, with
    a face on both sides? A side faces if the surface beyond it is RET_FACE lower, or a wall's height higher, or
    has no returns; a surface carrying on at the same height makes the line a step, a crest or a terrace's edge,
    and one a little higher makes it a stair."""
    half = max(0.5, width / 2)
    n = max(int(line.length / RET_STATION), 2)
    tops, overs, faces, slopes, strip = [], [], [], [], []
    hits = set()
    for d in (np.linspace(0, line.length, n + 1) if at is None else at):
        p = np.array(line.interpolate(d).coords[0])
        q = np.array(line.interpolate(min(d + 0.25, line.length)).coords[0]) - np.array(line.interpolate(max(d - 0.25, 0)).coords[0])
        q = q / (np.linalg.norm(q) + 1e-9)
        nrm = np.array([-q[1], q[0]])
        near = g.tree.query_ball_point(p, half + RET_SIDE + 0.5 + 0.6)
        strip.append(np.empty(0))
        if not near:
            tops.append(np.nan)
            overs.append(np.nan)
            faces.append(False)
            continue
        v = g.xyz[near, :2] - p
        al, ac, z = v @ q, v @ nrm, g.xyz[near, 2]
        ground_here = float(g.base_at(p))
        over = z - ground_here
        here = (np.abs(al) <= RET_STATION / 2) & (np.abs(ac) <= half) & (over >= LEDGE_M[0]) & (over <= LEDGE_M[1] + 0.2)
        strip[-1] = z[(np.abs(al) <= RET_STATION / 2) & (np.abs(ac) <= half)]
        hits.update(np.array(near)[here].tolist())
        keep = np.abs(al) <= 0.6
        al, ac, z = al[keep], ac[keep], z[keep]
        on = np.abs(ac) <= half
        lo = z[on & (z - ground_here <= LEDGE_M[1] + 0.2)]
        if not len(lo):
            tops.append(np.nan)
            overs.append(np.nan)
            faces.append(False)
            continue
        # Near the highest returns: on a wall 0.3 m wide most of those within half a metre are the ground beside it.
        t = float(np.percentile(lo, RET_TOP))
        tops.append(t)
        overs.append(t - ground_here)
        # A ledge's sides are faces, so few returns land halfway up one; a mound's slopes are full of them.
        rel = z[np.abs(ac) <= half + RET_SIDE] - ground_here
        slopes.append(float(np.mean((rel > 0.3 * (t - ground_here)) & (rel < 0.7 * (t - ground_here)))) if len(rel) else 0.0)
        ok = True
        for side in (-1.0, 1.0):
            band = (side * ac >= half + 0.5) & (side * ac <= half + 0.5 + RET_SIDE)
            if band.sum() < 2:
                continue
            m = float(np.median(z[band]))
            ok = ok and (t - m >= RET_FACE or m - t >= RET_WALL)
        faces.append(ok)
    tops, overs = np.array(tops), np.array(overs)
    have = np.isfinite(tops)
    if have.sum() < 3:
        return None
    t = tops[have]
    # Level to itself, on its own grade: the local ground wanders beside a trench or a block, a ledge's top doesn't.
    run = np.arange(len(tops))[have]
    fit = np.polyfit(run, t, 1)
    trend = np.polyval(fit, run)
    # One level top: a ledge's returns sit in a thin band on most of its length. A row of things, a fence, a planted
    # edge or half a line has something at ledge height all along, at every height.
    on_top = [bool(np.any(np.abs(zs - np.polyval(fit, i)) <= RET_TOP_BAND)) for i, zs in enumerate(strip)]
    # The longest stretch with nothing on that top: two planters in a line have the ground between them. At about 16
    # last returns a m2 a metre of ledge top is seldom missed.
    longest = max((len(list(v)) for k, v in itertools.groupby(on_top) if not k), default=0)
    return {"top_share": float(np.mean(on_top)), "gap_m": longest * RET_STATION, "hits_per_m": len(hits) / max(line.length, 1.0),
            "along": float(np.mean(np.nan_to_num(overs, nan=0.0) >= LEDGE_M[0])), "two_sided": float(np.mean(faces)),
            "rough": float(np.median(np.abs(t - ndimage.median_filter(t, size=7, mode="nearest")))),
            "height": float(np.nanmedian(overs)), "level": float(np.ptp(np.percentile(t - trend, [10, 90]))),
            "mound": float(np.mean(slopes)) if slopes else 0.0}


def wander(line):
    """Radians a line turns per metre, over a metre's steps: a small ring or a wiggle turns more than a ledge does."""
    p = resample(line)
    if len(p) < 3:
        return 0.0
    d = np.diff(p, axis=0)
    a = np.unwrap(np.arctan2(d[:, 1], d[:, 0]))
    return float(np.abs(np.diff(a)).sum() / line.length)


def broken_lines(g, low):
    """Straight rows of blocks a closing can't join: Westlake's fountain has a 4 m run and then 1 m blocks 2 m apart.
    The ledge cells, by angle and offset: each offset's cells in order along the line, split at gaps over RET_GAP,
    kept if RET_BROKEN_M long, at least RET_COVER full. Returns (LineString, distances along it with a block)."""
    rr, cc = np.nonzero(low)
    if len(rr) < RET_BROKEN_M:
        return []
    xs, ys = rasterio.transform.xy(g.tr, rr, cc)
    pts = np.c_[xs, ys]
    used = np.zeros(len(pts), bool)
    out = []
    for _ in range(50):
        best = None
        for deg in range(0, 180, 3):
            t = np.array([np.cos(np.radians(deg)), np.sin(np.radians(deg))])
            nrm = np.array([-t[1], t[0]])
            free = np.nonzero(~used)[0]
            ac, al = pts[free] @ nrm, pts[free] @ t
            bins = np.round(ac / RET_LATERAL).astype(np.int64)
            for b in np.unique(bins):
                on = np.nonzero(np.abs(bins - b) <= 1)[0]
                if len(on) * RET_CELL < RET_BROKEN_M * RET_COVER:
                    continue
                order = on[np.argsort(al[on])]
                a = al[order]
                cuts = np.nonzero(np.diff(a) > RET_GAP)[0] + 1
                for run in np.split(order, cuts):
                    span = al[run[-1]] - al[run[0]]
                    if span < RET_BROKEN_M:
                        continue
                    cover = len(np.unique(np.floor(al[run] / RET_CELL))) * RET_CELL / span
                    if cover >= RET_COVER and (best is None or span > best[0]):
                        best = (span, free[run])
        if best is None:
            return out
        idx = best[1]
        used[idx] = True
        c = pts[idx].mean(0)
        u = np.linalg.svd(pts[idx] - c)[2][0]
        al = (pts[idx] - c) @ u
        line = LineString([c + u * al.min(), c + u * al.max()])
        out.append((line, np.unique(np.round(al - al.min(), 1))))
    return out


def row_thin(g, low, line, at):
    """The share of a row's blocks with nothing low RET_ROW_WIDE m to either side: ledge blocks are thin across the
    row, and a row of round planters isn't."""
    thin = []
    for d in at:
        p = np.array(line.interpolate(float(d)).coords[0])
        q = np.array(line.coords[-1]) - np.array(line.coords[0])
        q = q / (np.linalg.norm(q) + 1e-9)
        wide = False
        for side in (-1.0, 1.0):
            c, r = g.inv * tuple(p + side * RET_ROW_WIDE * np.array([-q[1], q[0]]))
            r, c = int(r), int(c)
            wide = wide or (0 <= r < low.shape[0] and 0 <= c < low.shape[1] and bool(low[r, c]))
        thin.append(not wide)
    return float(np.mean(thin)) if thin else 0.0


def plaza_ledges(ground, k):
    areas = plaza_areas()
    aidx = areas.sindex
    buildings = gpd.read_file(OUT / "buildings.gpkg", columns=["height"]).geometry
    bidx = buildings.sindex
    limits = off_limits()
    lidx = limits.sindex
    # OSM's own lines, each a rail, wall or stair already, or a fence or hedge that reads as a ledge.
    drawn = gpd.read_file(WORK / "osm.gpkg", layer="lines", columns=["barrier"],
                          where="barrier IS NOT NULL OR highway='steps'").to_crs(CRS)
    drawn = gpd.GeoSeries(list(drawn.geometry.buffer(RET_CLEAR)), crs=CRS)
    didx = drawn.sindex
    merged = unary_union(list(areas.geometry))
    plazas = list(getattr(merged, "geoms", [merged]))
    returnkit.prefetch([(p.bounds[0] - 2, p.bounds[1] - 2, p.bounds[2] + 2, p.bounds[3] + 2) for p in plazas])
    out = []
    for plaza in plazas:
        x0, y0, x1, y1 = plaza.bounds
        bounds = (x0 - 2, y0 - 2, x1 + 2, y1 + 2)
        g = LowGrid(bounds, ground)
        inside = rasterize([(plaza, 1)], out_shape=g.shape, transform=g.tr, dtype="uint8", all_touched=True) > 0
        # Eaves read their roof's height on the returns, too high to be a ledge, so a metre's enough.
        blocked = ndimage.binary_dilation(burn(buildings, bidx, bounds, g.shape, g.tr, all_touched=True), iterations=2) \
            | burn(limits, lidx, bounds, g.shape, g.tr) | burn(drawn, didx, bounds, g.shape, g.tr, all_touched=True)
        lab, low = ledge_mask(g, inside, blocked)
        found = []
        for i, sl in enumerate(ndimage.find_objects(lab), 1):
            cells = lab[sl] == i
            if cells.sum() * RET_CELL < WALL_MIN_M:
                continue
            pr, pc = centreline(cells)
            e, nn = rasterio.transform.xy(g.tr, pr + sl[0].start, pc + sl[1].start)
            e, nn = np.array(e), np.array(nn)
            if len(e) < 5:
                continue
            # The cells' staircase, smoothed.
            kernel = np.ones(5) / 5
            line = LineString(np.c_[np.r_[e[:2], np.convolve(e, kernel, "valid"), e[-2:]],
                                    np.r_[nn[:2], np.convolve(nn, kernel, "valid"), nn[-2:]]]).simplify(0.15)
            own = low & (lab == i)
            width = own.sum() * RET_CELL ** 2 / line.length
            if line.length < WALL_MIN_M or width > RET_LEDGE_W or wander(line) > RET_TURN \
                    or line.length / width < (RET_ASPECT if line.length >= RET_LONG else RET_ASPECT_SHORT):
                continue
            sec = ledge_section(line, width, g)
            if sec is None or sec["along"] < RET_ALONG or sec["two_sided"] < RET_TWO_SIDED or sec["level"] > LEVEL_M \
                    or sec["rough"] > RET_ROUGH or sec["height"] < LEDGE_M[0] or sec["mound"] > RET_MOUND \
                    or sec["gap_m"] > RET_SOLID_GAP or sec["top_share"] < RET_TOP_SHARE:
                continue
            found.append((line, width, sec, False))
            low[lab == i] = False
        for line, at in broken_lines(g, low):
            sec = ledge_section(line, 0.5, g, at=at)
            if sec is not None and sec["along"] >= RET_BROKEN_ALONG and sec["two_sided"] >= RET_TWO_SIDED \
                    and sec["level"] <= RET_ROW_LEVEL and sec["height"] >= LEDGE_M[0] and sec["mound"] <= RET_MOUND \
                    and sec["hits_per_m"] >= RET_ROW_HITS and sec["top_share"] >= RET_ROW_SHARE \
                    and row_thin(g, low, line, at) >= RET_ROW_THIN:
                found.append((line, 0.5, sec, True))
        for line, width, sec, broken in found:
            ring = line.buffer(RET_CLUTTER).difference(line.buffer(width / 2 + 0.5))
            ring = rasterize([(ring, 1)], out_shape=g.shape, transform=g.tr, dtype="uint8") > 0
            clutter = float(np.mean((g.share >= RET_SHARE)[ring] & ~g.raised[ring])) if ring.any() else 0.0
            # A short line or a row among other low things is as likely the corner of something else. A long solid
            # line doesn't happen by chance, until the ground round it is full of them.
            if clutter > 2 * RET_CLUTTER_MAX or (clutter > RET_CLUTTER_MAX and (broken or line.length < RET_LONG)):
                continue
            xy = resample(line)
            zl = ground(xy)
            if not np.isfinite(zl).all():
                continue
            mid = line.interpolate(0.5, normalized=True)
            near = aidx.query(mid, predicate="within")
            a = areas.iloc[near[0]] if len(near) else areas.iloc[aidx.nearest(mid)[1][0]]
            osm = a.osm_id if isinstance(a.osm_id, str) else a.osm_way_id
            out.append({"kind": "ledge", "from": "plaza", "broken": broken, "name": a["name"] if isinstance(a["name"], str) else None,
                        "osm_ids": [int(osm)], "height_m": round(sec["height"], 2), "height_from": "returns",
                        "on_structure": False, "length_m": round(line.length, 1), "width_m": round(width, 2),
                        "top_along": round(sec["along"], 2), "two_sided": round(sec["two_sided"], 2),
                        "top_level_m": round(sec["level"], 2), "top_share": round(sec["top_share"], 2),
                        "utm": [[round(p, 1), round(q, 1), round(float(v), 2)] for (p, q), v in zip(xy, zl)],
                        "line": engine_line(xy, zl, k)})
    return out


# ----------------------------------------------------------------- banks ----

def banks(k):
    b = gpd.read_file(OUT / "buildings.gpkg", columns=["height"]).geometry
    bidx = b.sindex
    # Built ground is ridden from a walkway: footways, paths, steps and plazas, 3 m either side.
    paths = gpd.read_file(WORK / "osm.gpkg", layer="lines", columns=["highway"],
                          where="highway IN ('footway','path','pedestrian','steps','cycleway')").to_crs(CRS)
    paths = gpd.GeoSeries(list(paths.geometry.buffer(3.0)) + list(plaza_areas().geometry), crs=CRS)
    widx = paths.sindex
    roads = off_limits()
    ridx = roads.sindex
    out = []
    with rasterio.open(WORK / "dtm.vrt") as dtm, rasterio.open(RAW / "naip_ndvi" / "naip.vrt") as nv:
        H, W = dtm.height, dtm.width
        for by in range(0, H, BLOCK):
            for bx in range(0, W, BLOCK):
                win = Window(bx - HALO, by - HALO, BLOCK + 2 * HALO, BLOCK + 2 * HALO)
                z = dtm.read(1, window=win, boundless=True, fill_value=NODATA).astype(float)
                valid = z != NODATA
                if valid.mean() < 0.01:
                    continue
                tr = dtm.window_transform(win)
                bounds = rasterio.windows.bounds(win, dtm.transform)
                rn = nv.read(window=from_bounds(*bounds, nv.transform), out_shape=(2, *z.shape), boundless=True,
                             fill_value=0, resampling=Resampling.nearest).astype(np.float32)
                ndvi = (rn[1] - rn[0]) / (rn[1] + rn[0] + 1e-6)
                foot = np.zeros(z.shape, bool)
                ids = bidx.query(box(*bounds))
                if len(ids):
                    foot = rasterize(((b.iloc[i], 1) for i in ids), out_shape=z.shape, transform=tr,
                                     dtype="uint8", all_touched=True) > 0
                v = valid.astype(float)
                zs = ndimage.gaussian_filter(np.where(valid, z, 0.0), 1.0) / np.maximum(
                    ndimage.gaussian_filter(v, 1.0), 1e-6)
                gy, gxx = np.gradient(zs)
                slope = np.degrees(np.arctan(np.hypot(gxx, gy)))
                rough = np.abs(z - zs)
                road = np.zeros(z.shape, bool)
                ids = ridx.query(box(*bounds))
                if len(ids):
                    road = rasterize(((roads.iloc[i], 1) for i in ids), out_shape=z.shape, transform=tr,
                                     dtype="uint8") > 0
                # Clear of eaves: footprints are wall lines, and roofs overhang them. (Not the lidar surface:
                # it stood 17 m over the International Fountain's bowl in 2021.)
                eave = ndimage.binary_dilation(foot, iterations=2)
                m = (valid & ~eave & ~road & (ndvi < BANK_NDVI) & (slope >= BANK_DEG[0]) & (slope <= BANK_DEG[1])
                     & (rough < 0.25) & (ndimage.minimum_filter(v, 3) > 0))
                m = ndimage.binary_opening(m, np.ones((3, 3)))
                lab, n = ndimage.label(m)
                if not n:
                    continue
                walk = np.zeros(z.shape, bool)
                ids = widx.query(box(*bounds))
                if len(ids):
                    walk = rasterize(((paths.iloc[i], 1) for i in ids), out_shape=z.shape, transform=tr,
                                     dtype="uint8", all_touched=True) > 0
                for i, sl in enumerate(ndimage.find_objects(lab), 1):
                    cells = lab[sl] == i
                    area = int(cells.sum())
                    if area < BANK_AREA:
                        continue
                    rr, cc = np.nonzero(cells)
                    rr, cc = rr + sl[0].start, cc + sl[1].start
                    r0, c0 = rr.mean(), cc.mean()
                    if not (HALO <= r0 < HALO + BLOCK and HALO <= c0 < HALO + BLOCK):
                        continue
                    zz = zs[rr, cc]
                    rise = float(zz.max() - zz.min())
                    if rise < BANK_RISE or walk[rr, cc].mean() < 0.3:
                        continue
                    top, bot = np.argmax(zz), np.argmin(zz)
                    e, nn = rasterio.transform.xy(tr, [rr[top], rr[bot], r0], [cc[top], cc[bot], c0])
                    deg = float(np.median(slope[rr, cc]))
                    zt = [float(zz[top]), float(zz[bot])]
                    out.append({"kind": "bank", "name": None, "area_m2": area, "height_m": round(rise, 2),
                                "deg": round(deg, 1), "engine_deg": round(engine_deg(deg, float(np.mean(zt)), k), 1),
                                "centre_utm": [round(e[2], 1), round(nn[2], 1)],
                                "utm": [[round(e[j], 1), round(nn[j], 1), round(zt[j], 2)] for j in (0, 1)],
                                "line": engine_line(list(zip(e[:2], nn[:2])), zt, k)})
    return out


# ---------------------------------------------------- sampling, in blocks ----

def sample(path, xy):
    """A raster's bilinear value at many points, reading each BLOCK m square once. NaN where there's no data."""
    xy = np.asarray(xy, float)
    out = np.full(len(xy), np.nan)
    keys = np.floor(xy / BLOCK).astype(np.int64)
    block = keys[:, 0] * 100000 + keys[:, 1]
    order = np.argsort(block, kind="stable")
    cuts = np.nonzero(np.diff(block[order]))[0] + 1
    with rasterio.open(path) as src:
        for at in np.split(order, cuts):
            x0, y0 = keys[at[0]] * BLOCK
            win = from_bounds(x0 - 2, y0 - 2, x0 + BLOCK + 2, y0 + BLOCK + 2, src.transform).round_offsets().round_lengths()
            a = src.read(1, window=win, boundless=True, fill_value=NODATA).astype(float)
            a[a == NODATA] = np.nan
            c, r = (~src.window_transform(win)) * (xy[at, 0], xy[at, 1])
            out[at] = ndimage.map_coordinates(a, [r - 0.5, c - 0.5], order=1, mode="nearest", cval=np.nan)
    return out


def walkways():
    """Footways, paths, cycleways and plazas you can ride a line on, as an index over their geometries. A crossing
    lies on the road it crosses, and the ground model isn't what a bridge, tunnel or upper layer stands on."""
    w = gpd.read_file(WORK / "osm.gpkg", layer="lines", columns=["highway", "other_tags"],
                      where="highway IN ('footway','path','pedestrian','cycleway')").to_crs(CRS)
    t = w.other_tags.fillna("")
    w = w[~t.str.contains('"footway"=>"crossing"|"bridge"=>|"tunnel"=>|"indoor"=>"yes"|"layer"=>"-?[1-9]', regex=True)]
    geo = gpd.GeoSeries(list(w.geometry) + list(plaza_areas().geometry), crs=CRS)
    return geo, geo.sindex


# ------------------------------------------------------------------- gaps ----

def gaps(k):
    """Two walkable surfaces GAP_M apart at a height step across a road: the line runs from the lip to the landing.
    Cheap tests on the ground first, road by road every GAP_ROAD_STEP m: a level top the road side climbs to in a
    step, and lower ground across. Then the walkways at both ends, and the air between on the surface model."""
    cols = ["osm_id", "name", "highway", "other_tags"]
    roads = gpd.read_file(WORK / "osm.gpkg", layer="lines", columns=cols,
                          where="highway IS NOT NULL AND highway NOT IN ('footway','path','pedestrian','steps','cycleway',"
                                "'track','bridleway','corridor','elevator','construction','proposed','planned','motorway',"
                                "'motorway_link','trunk','trunk_link')").to_crs(CRS)
    t = roads.other_tags.fillna("")
    roads = roads[~t.str.contains('"bridge"=>|"tunnel"=>|"indoor"=>"yes"|"layer"=>"-?[1-9]', regex=True)]
    ids, pts, nrm = [], [], []
    for i, g in enumerate(roads.geometry):
        n = int(g.length // GAP_ROAD_STEP)
        if n < 1:
            continue
        ds = np.arange(n + 1) * GAP_ROAD_STEP
        p = np.array([g.interpolate(d).coords[0] for d in ds])
        q = np.array([g.interpolate(min(d + 1, g.length)).coords[0] for d in ds]) - \
            np.array([g.interpolate(max(d - 1, 0)).coords[0] for d in ds])
        q /= np.linalg.norm(q, axis=1, keepdims=True) + 1e-9
        ids.append(np.full(len(p), i))
        pts.append(p)
        nrm.append(np.c_[-q[:, 1], q[:, 0]])
    ids, pts, nrm = np.concatenate(ids), np.vstack(pts), np.vstack(nrm)
    off = np.arange(-int(GAP_M[1]), int(GAP_M[1]) + 1, dtype=float)      # m across the road, 1 m apart
    xy = (pts[:, None, :] + nrm[:, None, :] * off[None, :, None]).reshape(-1, 2)
    z = sample(OUT / "dem_1m.tif", xy).reshape(len(pts), len(off))
    mid = len(off) // 2
    hits = []
    for sign in (1, -1):
        up = z[:, mid::sign]                  # 0 .. GAP_M[1] m toward the upper side
        # The lip: the first offset where the ground has climbed GAP_STEP from the road, and goes on level.
        rise = up - up[:, :1]
        steep = (rise[:, 2:-2] - rise[:, :-4]) >= GAP_STEP
        level = np.abs(rise[:, 4:] - rise[:, 2:-2]) <= GAP_LEVEL
        high = rise[:, 2:-2] >= GAP_STEP
        ok = steep & level & high
        have = ok.any(1)
        lip = ok.argmax(1) + 2
        for r in np.nonzero(have)[0]:
            hits.append((r, sign, int(lip[r])))
    if not hits:
        return []
    walk, widx = walkways()
    rows = np.unique([h[0] for h in hits])
    surface = np.full((len(pts), len(off)), np.nan)
    surface[rows] = sample(OUT / "dsm_1m.tif", xy.reshape(len(pts), len(off), 2)[rows].reshape(-1, 2)).reshape(len(rows), len(off))
    bu = gpd.read_file(OUT / "buildings.gpkg", columns=["height"]).geometry
    bidx = bu.sindex
    runs = {}
    for r, sign, lip in hits:
        top = pts[r] + sign * lip * nrm[r]
        ztop = z[r, mid + sign * lip]
        near = widx.query(Point(top).buffer(GAP_WALK_M), predicate="intersects")
        if not len(near):
            continue
        # The landing: the first walkway across the road, GAP_M from the lip and GAP_STEP lower.
        for far in range(1, int(GAP_M[1]) + 1):
            span = lip + far
            if span < GAP_M[0]:
                continue
            if span > GAP_M[1]:
                break
            bottom = pts[r] - sign * far * nrm[r]
            zb = z[r, mid - sign * far]
            if not np.isfinite(zb) or ztop - zb < GAP_STEP:
                continue
            if not len(widx.query(Point(bottom).buffer(GAP_WALK_M), predicate="intersects")):
                continue
            # The air: nothing a rider would hit between the lip and the landing, on the surface model, and no building.
            cross = np.arange(-far, lip + 1)
            line_z = zb + (cross + far) / (lip + far) * (ztop - zb)
            s = surface[r, mid + sign * cross]
            air = s[1:-1] - line_z[1:-1]
            if np.any((air > GAP_CLEAR) & (air < GAP_HEAD)):
                continue
            if len(bidx.query(LineString([top, bottom]), predicate="intersects")):
                continue
            runs.setdefault((int(ids[r]), sign), []).append((r, lip, far, float(ztop), float(zb)))
            break
    out = []
    for (i, sign), rows in runs.items():
        rows.sort()
        group = [rows[0]]
        for row in rows[1:] + [None]:
            if row is not None and row[0] - group[-1][0] <= GAP_MERGE / GAP_ROAD_STEP:
                group.append(row)
                continue
            # Two road samples or more: a single reading is a kink in the ground model. The clear one with the biggest
            # step stands for the stretch: one retaining wall is one gap.
            for r, lip, far, ztop, zb in sorted(group, key=lambda g: g[4] - g[3]) if len(group) >= 2 else []:
                top, bottom = pts[r] + sign * lip * nrm[r], pts[r] - sign * far * nrm[r]
                if not flight_clear(top, bottom, ztop, zb):
                    continue
                road = roads.iloc[i]
                out.append({"kind": "gap", "name": road["name"] if isinstance(road["name"], str) else None,
                            "road": road["highway"], "osm_ids": [int(road.osm_id)], "gap_m": float(lip + far),
                            "step_m": round(ztop - zb, 2), "wide_m": round((len(group) - 1) * GAP_ROAD_STEP, 1),
                            "utm": [[round(top[0], 1), round(top[1], 1), round(ztop, 2)],
                                    [round(bottom[0], 1), round(bottom[1], 1), round(zb, 2)]],
                            "line": engine_line([top, bottom], [ztop, zb], k)})
                break
            group = [row]
    return out


def flight_clear(top, bottom, ztop, zb):
    """Nothing on the full-density returns between the lip and the landing that a rider would hit: dsm_1m.tif misses
    the fence along the top of a retaining wall, which is thin and takes up a cell at most."""
    u = bottom - top
    span = np.linalg.norm(u)
    u = u / span
    x0, y0 = np.minimum(top, bottom) - GAP_CORRIDOR - 1
    x1, y1 = np.maximum(top, bottom) + GAP_CORRIDOR + 1
    r = returnkit.returns_in(x0, y0, x1, y1)
    d = np.c_[r["x"] - top[0], r["y"] - top[1]]
    along, across = d @ u, d @ np.array([-u[1], u[0]])
    near = (np.abs(across) <= GAP_CORRIDOR) & (along >= -GAP_RUN_IN) & (along <= span + GAP_RUN_IN)
    fly = ztop + np.clip(along, 0, span) / span * (zb - ztop)
    over = r["z"] - fly
    return int(np.sum(near & (over > GAP_CLEAR) & (over < GAP_HEAD))) < GAP_HITS


# -------------------------------------------------------------- wallrides ----

def wallrides(wl, k):
    """A wall spot WALLRIDE_H high or more with a walkway running along its foot for WALLRIDE_RUN m, on hard, clear
    and nearly level ground: where a rider has the run-in. The wall spot stays as it is; this marks the stretch. The
    wall's height is read again on the returns, from that foot: a wall's lidar height doesn't say which side it's
    from, and a retaining wall seen from above is a curb."""
    walk, widx = walkways()
    ndvi = NDVI(RAW / "naip_ndvi" / "naip.vrt")
    surface = Ground(OUT / "dsm_1m.tif")
    ground = Ground(OUT / "dem_1m.tif")
    out = []
    for w in wl:
        if w["kind"] != "wall" or w["on_structure"] or w["height_from"] == "lidar-unverified" or w["height_m"] < WALLRIDE_H:
            continue
        p = np.array(w["utm"])
        if len(p) < WALLRIDE_RUN:
            continue
        xy = p[:, :2]
        t = np.gradient(xy, axis=0)
        t /= np.linalg.norm(t, axis=1, keepdims=True) + 1e-9
        nrm = np.c_[-t[:, 1], t[:, 0]]
        for side in (1.0, -1.0):
            foot = xy + side * WALLRIDE_FOOT * nrm
            zf = ground(foot)
            if not np.isfinite(zf).all():
                continue
            top = p[:, 2] + (0.0 if w["barrier"] == "retaining_wall" else w["height_m"])
            # A walkway at the foot, the wall high enough over it, nothing standing in the way, on hard ground.
            ok = (top - zf >= WALLRIDE_H) & (np.abs(surface(foot) - zf) <= WALLRIDE_CLEAR) & (ndvi(foot) < HARD_NDVI)
            ok &= np.array([len(widx.query(Point(q).buffer(WALLRIDE_WALK), predicate="intersects")) > 0 for q in foot])
            ok &= np.abs(np.gradient(zf)) <= np.tan(np.radians(WALLRIDE_DEG))
            best, cur = (0, 0), 0
            for i, v in enumerate(ok):
                cur = cur + 1 if v else 0
                if cur > best[0]:
                    best = (cur, i)
            if best[0] - 1 < WALLRIDE_RUN:
                continue
            j, i = best[1] - best[0] + 1, best[1]
            rise = wall_rise(xy[j:i + 1], float(np.median(zf[j:i + 1])))
            if rise is None or rise < WALLRIDE_H:
                continue
            out.append({"kind": "wallride", "name": w["name"], "osm_ids": w["osm_ids"], "barrier": w["barrier"],
                        "height_m": round(rise, 2), "height_from": "returns", "run_m": float(best[0] - 1),
                        "utm": [[round(a, 1), round(b, 1), round(float(c), 2)] for (a, b), c in zip(foot[j:i + 1], zf[j:i + 1])],
                        "line": engine_line(foot[j:i + 1], zf[j:i + 1], k)})
            break
    return out


def wall_rise(line, foot_z):
    """The wall's top on the last returns within WALLRIDE_ON m of its line, over the ground at its foot: near their
    highest, since a thin wall's top is a few returns among the ground beside it."""
    x0, y0 = line.min(0) - WALLRIDE_ON
    x1, y1 = line.max(0) + WALLRIDE_ON
    r = returnkit.returns_in(x0, y0, x1, y1)
    last = r["rn"] == r["nr"]
    if not last.any():
        return None
    d, _ = cKDTree(line).query(np.c_[r["x"][last], r["y"][last]])
    on = d <= WALLRIDE_ON
    return float(np.percentile(r["z"][last][on], 97)) - foot_z if on.sum() >= 3 else None


# ------------------------------------------------------------ roof drops ----

def roof_drops(k):
    """An edge of a low roof, ROOF_M over the ground at its foot, flat where the rider is, with a clear and nearly
    level landing below it on a walkway or hard open ground. Read on the surface model, every ROOF_STEP m round the
    footprint: 30_buildings.py floors its height at 3 m, so it can't say which roofs are low."""
    b = gpd.read_file(OUT / "buildings.gpkg", columns=["osm_way_id", "name", "building", "height"])
    b = b[(b.height <= ROOF_LOOK_M) & (b.area >= ROOF_AREA)]
    ids, xy, nrm = [], [], []
    for i, g in enumerate(b.geometry):
        for poly in getattr(g, "geoms", [g]):
            r = poly.exterior
            n = int(r.length // ROOF_STEP)
            if n < 2:
                continue
            ds = np.arange(n) * ROOF_STEP
            p = np.array([r.interpolate(d).coords[0] for d in ds])
            q = np.array([r.interpolate((d + 0.5) % r.length).coords[0] for d in ds]) - \
                np.array([r.interpolate((d - 0.5) % r.length).coords[0] for d in ds])
            q /= np.linalg.norm(q, axis=1, keepdims=True) + 1e-9
            s = 1.0 if r.is_ccw else -1.0
            ids.append(np.full(len(p), i))
            xy.append(p)
            nrm.append(s * np.c_[q[:, 1], -q[:, 0]])
    ids, xy, nrm = np.concatenate(ids), np.vstack(xy), np.vstack(nrm)
    dsm, dem = OUT / "dsm_1m.tif", OUT / "dem_1m.tif"
    roof_near = sample(dsm, xy - ROOF_IN[0] * nrm)
    roof_far = sample(dsm, xy - ROOF_IN[1] * nrm)
    foot = xy + ROOF_OUT[0] * nrm
    land = xy + ROOF_OUT[1] * nrm
    g_foot, g_land = sample(dem, foot), sample(dem, land)
    s_foot, s_land = sample(dsm, foot), sample(dsm, land)
    drop = roof_near - g_foot
    with np.errstate(invalid="ignore"):
        ok = (drop >= ROOF_M[0]) & (drop <= ROOF_M[1]) & (np.abs(roof_near - roof_far) <= ROOF_FLAT) \
            & (s_foot - g_foot <= ROOF_CLEAR) & (s_land - g_land <= ROOF_CLEAR) & (np.abs(g_foot - g_land) <= ROOF_LEVEL)
    ndvi = NDVI(RAW / "naip_ndvi" / "naip.vrt")
    at = np.nonzero(ok)[0]
    if not len(at):
        return []
    hard = np.zeros(len(xy), bool)
    hard[at] = ndvi(land[at]) < HARD_NDVI
    walk, widx = walkways()
    limits = off_limits()
    lidx = limits.sindex
    on_walk = np.zeros(len(xy), bool)
    open_ground = np.zeros(len(xy), bool)
    for i in at:
        p = Point(land[i])
        on_walk[i] = len(widx.query(p.buffer(ROOF_WALK), predicate="intersects")) > 0
        open_ground[i] = hard[i] and not len(lidx.query(p, predicate="intersects"))
    out = []
    keep = ok & (on_walk | open_ground)
    for i in np.unique(ids[keep]):
        idx = np.nonzero(ids == i)[0]
        m = keep[idx]
        # Runs of the ring, wrapped: the longest stretch of edge.
        if m.all():
            start, length = 0, len(m)
        else:
            roll = int(np.argmin(m))
            mm = np.roll(m, -roll)
            best, cur, end = 0, 0, 0
            for j, v in enumerate(mm):
                cur = cur + 1 if v else 0
                if cur > best:
                    best, end = cur, j
            start, length = (end - best + 1 + roll) % len(m), best
        if length < 2 or (length - 1) * ROOF_STEP < ROOF_EDGE:
            continue
        run = idx[(start + np.arange(length)) % len(m)]
        r = b.iloc[i]
        mid = run[len(run) // 2]
        zf = g_foot[run]
        out.append({"kind": "roof_drop", "name": r["name"] if isinstance(r["name"], str) else None,
                    "building": r["building"], "osm_ids": [int(r.osm_way_id)] if isinstance(r.osm_way_id, str) else [],
                    "drop_m": round(float(np.median(drop[run])), 2), "length_m": round((length - 1) * ROOF_STEP, 1),
                    "foot": "walkway" if on_walk[run].mean() >= 0.5 else "open",
                    "roof_m": round(float(roof_near[mid]), 2),
                    "utm": [[round(a, 1), round(c, 1), round(float(v), 2)] for (a, c), v in zip(foot[run], zf)],
                    "line": engine_line(foot[run], zf, k)})
    return out


# ------------------------------------------------------- banks to walls ----

def banks_to_walls(k, wl):
    """banks()' test, 2 m closer: outside the footprint, not outside its eaves, on smooth hard ground whose top ends
    within BANK_WALL_M of a wall or building line and whose foot doesn't, with a walkway at the foot. Near buildings
    that alone finds lawns and roofs (see the module's docstring), so each is read on the returns: bank_wall()."""
    b = gpd.read_file(OUT / "buildings.gpkg", columns=["height"]).geometry
    bidx = b.sindex
    lines = gpd.GeoSeries([LineString(np.array(w["utm"])[:, :2]) for w in wl
                           if w["kind"] == "wall" and not w["on_structure"] and len(w["utm"]) > 1], crs=CRS)
    lindx = lines.sindex
    paths = gpd.read_file(WORK / "osm.gpkg", layer="lines", columns=["highway"],
                          where="highway IN ('footway','path','pedestrian','steps','cycleway')").to_crs(CRS)
    paths = gpd.GeoSeries(list(paths.geometry.buffer(3.0)) + list(plaza_areas().geometry), crs=CRS)
    widx = paths.sindex
    roads = off_limits()
    ridx = roads.sindex
    reach = int(BANK_WALL_M)
    out = []
    with rasterio.open(WORK / "dtm.vrt") as dtm, rasterio.open(RAW / "naip_ndvi" / "naip.vrt") as nv:
        H, W = dtm.height, dtm.width
        for by in range(0, H, BLOCK):
            for bx in range(0, W, BLOCK):
                win = Window(bx - HALO, by - HALO, BLOCK + 2 * HALO, BLOCK + 2 * HALO)
                z = dtm.read(1, window=win, boundless=True, fill_value=NODATA).astype(float)
                valid = z != NODATA
                if valid.mean() < 0.01:
                    continue
                tr = dtm.window_transform(win)
                bounds = rasterio.windows.bounds(win, dtm.transform)
                rn = nv.read(window=from_bounds(*bounds, nv.transform), out_shape=(2, *z.shape), boundless=True,
                             fill_value=0, resampling=Resampling.nearest).astype(np.float32)
                ndvi = (rn[1] - rn[0]) / (rn[1] + rn[0] + 1e-6)
                v = valid.astype(float)
                zs = ndimage.gaussian_filter(np.where(valid, z, 0.0), 1.0) / np.maximum(ndimage.gaussian_filter(v, 1.0), 1e-6)
                gy, gxx = np.gradient(zs)
                slope = np.degrees(np.arctan(np.hypot(gxx, gy)))
                m = valid & (ndvi < BANK_NDVI) & (slope >= BANK_DEG[0]) & (slope <= BANK_DEG[1]) \
                    & (np.abs(z - zs) < 0.25) & (ndimage.minimum_filter(v, 3) > 0)
                if not m.any():
                    continue
                foot = burn(b, bidx, bounds, z.shape, tr, all_touched=True)
                m = ndimage.binary_opening(m & ~foot & ~burn(roads, ridx, bounds, z.shape, tr), np.ones((3, 3)))
                lab, n = ndimage.label(m)
                if not n:
                    continue
                wall = foot | burn(lines, lindx, bounds, z.shape, tr, all_touched=True)
                walk = burn(paths, widx, bounds, z.shape, tr, all_touched=True)
                for i, sl in enumerate(ndimage.find_objects(lab), 1):
                    cells = lab[sl] == i
                    area = int(cells.sum())
                    if area < BANK_AREA:
                        continue
                    rr, cc = np.nonzero(cells)
                    rr, cc = rr + sl[0].start, cc + sl[1].start
                    r0, c0 = rr.mean(), cc.mean()
                    if not (HALO <= r0 < HALO + BLOCK and HALO <= c0 < HALO + BLOCK):
                        continue
                    zz = zs[rr, cc]
                    rise = float(zz.max() - zz.min())
                    if rise < BANK_RISE:
                        continue
                    top, bot = int(np.argmax(zz)), int(np.argmin(zz))
                    near = lambda a, r, c, w: a[max(r - w, 0):r + w + 1, max(c - w, 0):c + w + 1].any()
                    if not near(wall, rr[top], cc[top], reach) or near(wall, rr[bot], cc[bot], reach) \
                            or not near(walk, rr[bot], cc[bot], BANK_WALK):
                        continue
                    e, nn = rasterio.transform.xy(tr, [rr[top], rr[bot], r0], [cc[top], cc[bot], c0])
                    zt = [float(zz[top]), float(zz[bot])]
                    read = bank_wall(np.array([e[0], nn[0]]), np.array([e[1], nn[1]]), zt[0])
                    if read is None:
                        continue
                    deg = float(np.median(slope[rr, cc]))
                    out.append({"kind": "bank_to_wall", "name": None, "area_m2": area, "height_m": round(rise, 2),
                                "wall_over_m": read["wall_over_m"], "bank_scatter_m": read["scatter_m"],
                                "wall": "building" if near(foot, rr[top], cc[top], reach) else "wall",
                                "deg": round(deg, 1), "engine_deg": round(engine_deg(deg, float(np.mean(zt)), k), 1),
                                "centre_utm": [round(e[2], 1), round(nn[2], 1)],
                                "utm": [[round(e[j], 1), round(nn[j], 1), round(zt[j], 2)] for j in (0, 1)],
                                "line": engine_line(list(zip(e[:2], nn[:2])), zt, k)})
    return out


def bank_wall(top, bot, ztop):
    """Whether the returns show a bank running up into a wall, or None. Along the fall line, BANK_CORRIDOR m either
    side: past the top the surface must rise BANK_WALL_H within BANK_WALL_M and not carry on level first, which is a
    lawn's crest with a house behind it. On the slope itself the pulses must not split, which is planting, and the
    last returns must lie on a plane, unlike a roof's ridges and steps."""
    u = (top - bot) / (np.linalg.norm(top - bot) + 1e-9)
    x0, y0 = np.minimum(top, bot) - BANK_WALL_M - BANK_CORRIDOR - 1
    x1, y1 = np.maximum(top, bot) + BANK_WALL_M + BANK_CORRIDOR + 1
    r = returnkit.returns_in(x0, y0, x1, y1)
    d = np.c_[r["x"] - top[0], r["y"] - top[1]]
    along, across = d @ u, d @ np.array([-u[1], u[0]])
    near = np.abs(across) <= BANK_CORRIDOR
    span = float(np.linalg.norm(top - bot))
    slope = near & (along <= 0) & (along >= -span) & (r["rn"] == r["nr"])
    if slope.sum() < 6 or np.mean(r["nr"][slope] > 1) > BANK_SPLIT:
        return None
    fit = np.polyfit(along[slope], r["z"][slope], 1)
    scatter = float(np.median(np.abs(r["z"][slope] - np.polyval(fit, along[slope]))))
    if scatter > BANK_SCATTER:
        return None
    past = near & (along > 0) & (along <= BANK_WALL_M)
    if past.sum() < 3:
        return None
    level = np.abs(r["z"][past] - ztop) <= 0.5
    over = float(np.percentile(r["z"][past], 90) - ztop)
    if over < BANK_WALL_H or level.mean() > BANK_LEVEL:
        return None
    return {"wall_over_m": round(over, 2), "scatter_m": round(scatter, 3)}


def skateparks(ground, k):
    g = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["osm_id", "osm_way_id", "name", "leisure"],
                      where="sport LIKE '%skateboard%' AND leisure IS NOT NULL").to_crs(CRS)
    out = []
    for _, r in g.iterrows():
        c = r.geometry.representative_point()
        z = float(ground([(c.x, c.y)])[0])
        if not np.isfinite(z):  # off the lidar survey
            continue
        osm = r.osm_id if isinstance(r.osm_id, str) else r.osm_way_id
        out.append({"kind": "skatepark", "name": r["name"] if isinstance(r["name"], str) else None,
                    "osm_ids": [int(osm)], "area_m2": round(r.geometry.area),
                    "centre_utm": [round(c.x, 1), round(c.y, 1)],
                    "utm": [[round(c.x, 1), round(c.y, 1), round(z, 2)]],
                    "line": engine_line([(c.x, c.y)], [z], k)})
    return out


# ----------------------------------------------------------------- check ----

def known_spots(spots):
    """docs/STREET_SPOT_REFERENCE.md's table: found, wrong dimensions or missed, by the rules it states."""
    to_utm = Transformer.from_crs("EPSG:4326", CRS, always_xy=True)
    rows = []
    for label, lat, lon, rad, kinds, name, published, tallest in KNOWN:
        e, n = to_utm.transform(lon, lat)
        hits = []
        for s in spots:
            if s["kind"] not in kinds or (name and name not in (s.get("name") or "")):
                continue
            p = np.array(s["utm"])[:, :2]
            if np.hypot(p[:, 0] - e, p[:, 1] - n).min() <= rad:
                hits.append(s)
        best = max(hits, key=lambda s: s.get("drop_m", s.get("height_m", s.get("area_m2", 0))), default=None)
        row = {"spot": label, "found": len(hits), "result": "missed" if best is None else "found"}
        if best:
            row["biggest"] = {k: best.get(k) for k in ("id", "kind", "name", "flights", "steps", "steps_tagged", "drop_m",
                                                      "length_m", "deg", "engine_deg", "height_m", "height_from",
                                                      "area_m2", "stairway") if best.get(k) is not None}
            steps = best.get("stairway", best).get("steps")
            if published and steps and abs(steps - published) > STEPS_OFF * published:
                row["result"] = "wrong dimensions"
            if tallest and best.get("height_m", 0) > tallest and best.get("height_from") != "lidar-unverified":
                row["result"] = "wrong dimensions"
        if published:
            row["published_steps"] = published
        rows.append(row)
    return rows


def fountain_ledges(spots):
    """The ledges beside Westlake's fountain, row 13's long ones: docs/STREET_SPOT_REFERENCE.md, What S8 measured."""
    out = []
    for s in spots:
        if s.get("from") == "plaza":
            p = np.array(s["utm"])[len(s["utm"]) // 2, :2]
            if np.hypot(*(p - WESTLAKE_FOUNTAIN)) <= WESTLAKE_REACH:
                out.append({k: s.get(k) for k in ("id", "length_m", "height_m", "broken")})
    return out


def hillshade(src, x0, x1, y0, y1, f):
    h = src.read(1, window=from_bounds(x0, y0, x1, y1, src.transform),
                 out_shape=(int((y1 - y0) / f), int((x1 - x0) / f)), resampling=Resampling.average).astype(float)
    h[h == NODATA] = np.nan
    gy, gxx = np.gradient(h, f)
    return np.cos(np.arctan(np.hypot(gxx, gy))), h


def draw(spots, path):
    style = {"rail": ("#d62728", 1.6), "stairs": ("#ff7f0e", 1.0), "ledge": ("#1f77b4", 0.8),
             "wall": ("#17becf", 0.8), "bank": ("#2ca02c", 0), "skatepark": ("#9467bd", 0),
             "flatbar": ("#e377c2", 1.6), "gap": ("#000000", 1.6), "wallride": ("#bcbd22", 1.2),
             "bank_to_wall": ("#8c564b", 1.2), "roof_drop": ("#7f7f7f", 1.2)}
    fig, axes = plt.subplots(1, 2, figsize=(18, 13), dpi=110, gridspec_kw={"width_ratios": [1, 1.25]})
    src = rasterio.open(OUT / "dem_1m.tif")
    b = src.bounds
    views = [(b.left, b.right, b.bottom, b.top, 8, "Seattle"),
             (548600, 550800, 5271800, 5274600, 1, "Downtown, Belltown and the waterfront")]
    for ax, (x0, x1, y0, y1, f, title) in zip(axes, views):
        shade, h = hillshade(src, x0, x1, y0, y1, f)
        ax.imshow(shade, cmap="gray", extent=[x0, x1, y0, y1], vmin=0.4 if f == 1 else 0.6, vmax=1.0)
        ax.imshow(np.ma.masked_where(~(h < 1.31), h), cmap="Blues_r", extent=[x0, x1, y0, y1], alpha=0.5)
        for s in spots:
            col, lw = style[s["kind"]]
            p = np.array(s["utm"])
            if lw:
                ax.plot(p[:, 0], p[:, 1], color=col, lw=lw * (2 if x1 - x0 < 5000 else 1))
            else:
                ax.plot(p[:, 0].mean(), p[:, 1].mean(), "o" if s["kind"] == "bank" else "*", color=col,
                        ms=(3 if s["kind"] == "bank" else 9) * (2 if x1 - x0 < 5000 else 1), mec="k", mew=0.3)
        ax.set_xlim(x0, x1)
        ax.set_ylim(y0, y1)
        ax.set_title(title)
        ax.set_xticks([])
        ax.set_yticks([])
    for kind, (col, _) in style.items():
        axes[0].plot([], [], color=col, lw=3, label=f"{kind} ({sum(s['kind'] == kind for s in spots)})")
    axes[0].legend(loc="lower left")
    fig.suptitle("Street-skiing spots from OSM, lidar ground and NAIP (56_street_spots.py)")
    fig.tight_layout(rect=(0, 0, 1, 0.97))
    fig.savefig(path)
    plt.close(fig)


def main():
    t0 = time.time()
    man = OUT / "engine" / "manifest.json"
    k = json.loads(man.read_text())["exaggeration"] if man.exists() else 3.0
    ground = Ground(OUT / "dem_1m.tif")

    st, risers = stairways(ground, k)
    print(f"stairways: {len(st)} in {time.time() - t0:.1f}s", flush=True)
    t = time.time()
    rails = handrails(ground, k)
    wl = walls(ground, k)
    parks = skateparks(ground, k)
    print(f"handrails {len(rails)}, ledges/walls {len(wl)}, skateparks {len(parks)} in {time.time() - t:.1f}s",
          flush=True)
    t = time.time()
    pl = plaza_ledges(ground, k)
    print(f"plaza ledges: {len(pl)} in {time.time() - t:.1f}s", flush=True)
    t = time.time()
    bk = banks(k)
    print(f"banks: {len(bk)} in {time.time() - t:.1f}s", flush=True)
    t = time.time()
    gp = gaps(k)
    print(f"gaps: {len(gp)} in {time.time() - t:.1f}s", flush=True)
    t = time.time()
    wr = wallrides(wl, k)
    print(f"wallrides: {len(wr)} in {time.time() - t:.1f}s", flush=True)
    t = time.time()
    bw = banks_to_walls(k, wl)
    print(f"banks to walls: {len(bw)} in {time.time() - t:.1f}s", flush=True)
    t = time.time()
    rd = roof_drops(k)
    print(f"roof drops: {len(rd)} in {time.time() - t:.1f}s", flush=True)

    spots = st + rails + wl + pl + bk + parks + gp + wr + bw + rd
    # A flat bar keeps the place among the rails it had as one, so the ids of the rails and stair sets stay put.
    order = {"rail": 0, "flatbar": 0, "stairs": 1, "ledge": 2, "wall": 3, "bank": 4, "skatepark": 5, "gap": 6,
             "wallride": 7, "bank_to_wall": 8, "roof_drop": 9}
    spots.sort(key=lambda s: (order[s["kind"]], -s.get("drop_m", s.get("height_m", s.get("area_m2", 0)))))
    for i, s in enumerate(spots):
        s["id"] = i
    # Riser = lidar drop / OSM step_count per tagged flight. Flights of under ~15 steps are short
    # for a 1 m ground model; a flat one is on a deck or terrace the ground model does not have.
    check = {}
    for label, m in (("5+ steps", risers[:, 1] >= 5), ("15+ steps", risers[:, 1] >= 15)):
        r = risers[m, 0]
        check[label] = {"flights": int(m.sum()), "p10_p50_p90_m": np.percentile(r, [10, 50, 90]).round(3).tolist(),
                        "built_12_22cm": round(float(np.mean((r >= 0.12) & (r <= 0.22))), 2),
                        "flat_under_6cm": round(float(np.mean(r < 0.06)), 2)}
    summary = {
        "exaggeration": k,
        "counts": {kind: sum(s["kind"] == kind for s in spots) for kind in order},
        "riser_check": check,
        "known_spots": known_spots(spots),
        "westlake_fountain": fountain_ledges(spots),
    }
    (OUT / "street_spots.json").write_text(json.dumps({**summary, "spots": spots}))
    draw(spots, OUT / "street_spots.png")
    print(json.dumps(summary, indent=1))
    print(f"wrote {OUT / 'street_spots.json'} and street_spots.png in {time.time() - t0:.1f}s")


if __name__ == "__main__":
    main()
