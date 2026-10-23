"""Street-skiing spots -> data/out/street_spots.json and street_spots.png
(after 20_merge_dem.py, 30_buildings.py and 35_trees.py; reads the engine's
exaggeration from data/out/engine/manifest.json when it exists).

The rails, stair sets, ledges and banks a city edit is filmed on, found in
the survey data rather than placed by hand:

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
  on built stairs.
- Rails: OSM barrier=handrail on its own.
- Ledges and walls: OSM barrier=wall and retaining_wall. The height is the
  OSM height tag where there is one. A retaining wall's is otherwise the
  ground step across it (lidar ground OFFSET m either side, less the
  terrain's own slope across it), and a free-standing wall's the lidar
  surface on it above the ground. LEDGE_M is ledge height, above it a wall
  to drop off or ride. Against the walls OSM gives a height: retaining
  walls come out 0.20 m low (median), 88 % in the right class; free-standing
  walls 0.24 m high, 67 %, where hedges and trees overhang them.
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

Heights are true NAVD88 metres. Each spot also carries its line in the Godot
frame (x east, y up, z south; y is config.engine_y of the ground), and the
angle it rides at in the engine: the exaggeration steepens a 30 deg stair
to about 60 deg above the shore band.

usage: 56_street_spots.py
"""
import json
import re
import time

import geopandas as gpd
import matplotlib
import numpy as np
import rasterio
from rasterio.enums import Resampling
from rasterio.features import rasterize
from rasterio.windows import Window, from_bounds
from scipy import ndimage
from scipy.spatial import cKDTree
from shapely.geometry import LineString, box

from config import CRS, OUT, RAW, WORK, engine_slope, engine_y
from meshkit import gx, gz

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

NODATA = -9999.0
STEP = 1.0           # m between profile samples
LANDING = 30.0       # m from one flight's bottom to the next one's top that still makes one stairway (a street or plaza crossed)
MIN_DROP = 1.0       # m; less than this is a curb, not a stair set
RISER = (0.15, 0.19) # m, a built stair's riser height
OFFSET = 2.0         # m either side of a retaining wall where its ground is read
LEDGE_M = (0.25, 1.2)
WALL_MIN_M = 4.0     # m of wall length worth riding
BANK_DEG = (18.0, 40.0)
BANK_AREA = 20.0     # m2
BANK_RISE = 1.5      # m
HARD_NDVI = 0.15     # NAIP NDVI below this is pavement, concrete or roof, not a canopy
BANK_NDVI = 0.0      # below this, concrete (plazas -0.06 to -0.02), not summer-dry grass (0.02 to 0.14)
ROAD_M = 6.0         # m either side of a road, bridge or parking aisle that is not a bank
BLOCK, HALO = 2000, 8
RAIL_TAGS = {"yes", "both", "multiple", "left", "right", "center"}

# Spots every Seattle street edit knows, to check the finder against: name, kinds, UTM point,
# search radius, and the OSM name the stairway must carry. Published step counts (Seattle Parks,
# Wikipedia) check the chaining of flights into one stairway.
KNOWN = [
    ("Howe Street Stairs", ("rail", "stairs"), (550800.0, 5276050.0), 250.0, "Howe", 388),
    ("Blaine Street Stairs", ("rail", "stairs"), (550950.0, 5275955.0), 150.0, "Blaine", 293),
    ("Harbor Steps", ("rail", "stairs"), (549690.0, 5272785.0), 60.0, "Harbor", None),
    ("Pike Street Hillclimb", ("rail", "stairs"), (549490.0, 5272970.0), 60.0, "Pike", None),
    ("International Fountain bowl", ("bank",), (548690.0, 5274520.0), 60.0, None, None),
    ("Freeway Park", ("bank", "ledge", "wall"), (550242.0, 5273138.0), 200.0, None, None),
    ("Seattle Center Skate Plaza", ("skatepark",), (549087.0, 5274430.0), 60.0, None, None),
]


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
    # A flight follows another when its top is within LANDING of the other's bottom and lower down.
    # Of those, the one that goes on down furthest, less a metre per 10 m of landing: a stairway
    # carries on down its main flights, not into the stub at a doorway beside its landing.
    tops = np.array([f.xy[0] for f in fl])
    tree = cKDTree(tops)
    nxt, best = {}, {}
    for i, f in enumerate(fl):
        for j in tree.query_ball_point(f.xy[-1], LANDING):
            g = fl[j]
            if j == i or g.z[0] > f.z[-1] + 0.5 or g.z[-1] >= f.z[-1]:
                continue
            score = float(f.z[-1] - g.z[-1] - np.hypot(*(g.xy[0] - f.xy[-1])) / 10)
            if score > best.get(i, (-np.inf,))[0]:
                best[i] = (score, j)
    taken = {}
    for i, (_, j) in sorted(best.items(), key=lambda x: -x[1][0]):
        if j not in taken:
            taken[j] = i
            nxt[i] = j
    spots = []
    for i in range(len(fl)):
        if i in taken:
            continue
        chain = [i]
        while chain[-1] in nxt:
            chain.append(nxt[chain[-1]])
        s = stairway([fl[j] for j in chain], ground, k)
        if s:
            spots.append(s)
    return spots, risers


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
        out.append({"kind": "rail", "name": r["name"] if isinstance(r["name"], str) else None,
                    "osm_ids": [int(r.osm_id)], "flights": 0, "drop_m": round(drop, 2),
                    "length_m": round(r.geometry.length, 1), "deg": round(deg, 1),
                    "engine_deg": round(engine_deg(deg, float(np.median(z)), k), 1),
                    "utm": [[round(e, 1), round(n, 1), round(float(h), 2)] for (e, n), h in zip(xy, z)],
                    "line": engine_line(xy, z, k)})
    return out


# ----------------------------------------------------------------- walls ----

def walls(ground, k):
    g = gpd.read_file(WORK / "osm.gpkg", layer="lines", columns=["osm_id", "name", "barrier", "other_tags"],
                      where="barrier IN ('wall','retaining_wall')").to_crs(CRS)
    g = g[g.length >= WALL_MIN_M]
    dsm = rasterio.open(OUT / "dsm_1m.tif")
    out = []
    for _, r in g.iterrows():
        xy = resample(r.geometry)
        z = ground(xy)
        if not np.isfinite(z).all():
            continue
        h = parse_m(tag(r.other_tags, "height"))
        source = "osm"
        if not np.isfinite(h):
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
                h = float(np.nanmedian(s - z))
            source = "lidar"
        if not np.isfinite(h) or h < LEDGE_M[0]:
            continue
        kind = "ledge" if h <= LEDGE_M[1] else "wall"
        # A parapet on a bridge or deck (I-5's raised lanes): the ground model runs under the deck, so a
        # height read off the lidar is mostly the deck's.
        layer = tag(r.other_tags, "layer") or "0"
        on_structure = tag(r.other_tags, "bridge") is not None or (layer.isdigit() and int(layer) > 0)
        out.append({"kind": kind, "barrier": r.barrier, "name": r["name"] if isinstance(r["name"], str) else None,
                    "osm_ids": [int(r.osm_id)], "height_m": round(h, 2), "height_from": source,
                    "on_structure": on_structure,
                    "length_m": round(r.geometry.length, 1),
                    "utm": [[round(e, 1), round(n, 1), round(float(v), 2)] for (e, n), v in zip(xy, z)],
                    "line": engine_line(xy, z, k)})
    return out


# ----------------------------------------------------------------- banks ----

def banks(k):
    b = gpd.read_file(OUT / "buildings.gpkg", columns=["height"]).geometry
    bidx = b.sindex
    # Built ground is ridden from a walkway: footways, paths, steps and plazas, 3 m either side.
    paths = gpd.read_file(WORK / "osm.gpkg", layer="lines", columns=["highway"],
                          where="highway IN ('footway','path','pedestrian','steps','cycleway')").to_crs(CRS)
    plazas = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["name"],
                           where="other_tags LIKE '%\"highway\"=>\"pedestrian\"%' OR other_tags LIKE '%\"place\"=>\"square\"%'"
                           ).to_crs(CRS)
    paths = gpd.GeoSeries(list(paths.geometry.buffer(3.0)) + list(plazas.geometry), crs=CRS)
    widx = paths.sindex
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
    roads = gpd.GeoSeries(list(roads.geometry.buffer(np.where(wide, 3 * ROAD_M, ROAD_M))) + list(bare.geometry)
                          + list(water.geometry.buffer(10.0))
                          + list(shore.geometry.buffer(15.0)), crs=CRS)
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
    rows = []
    for label, kinds, (e, n), rad, name, published in KNOWN:
        hits = []
        for s in spots:
            if s["kind"] not in kinds or (name and name not in (s.get("name") or "")):
                continue
            p = np.array(s["utm"])[:, :2]
            if np.hypot(p[:, 0] - e, p[:, 1] - n).min() <= rad:
                hits.append(s)
        best = max(hits, key=lambda s: s.get("drop_m", s.get("height_m", s.get("area_m2", 0))), default=None)
        row = {"spot": label, "found": len(hits)}
        if best:
            row["biggest"] = {k: best.get(k) for k in ("id", "kind", "name", "flights", "steps", "steps_tagged",
                                                      "drop_m", "length_m", "deg", "engine_deg", "height_m",
                                                      "area_m2") if best.get(k) is not None}
        if published:
            row["published_steps"] = published
        rows.append(row)
    return rows


def hillshade(src, x0, x1, y0, y1, f):
    h = src.read(1, window=from_bounds(x0, y0, x1, y1, src.transform),
                 out_shape=(int((y1 - y0) / f), int((x1 - x0) / f)), resampling=Resampling.average).astype(float)
    h[h == NODATA] = np.nan
    gy, gxx = np.gradient(h, f)
    return np.cos(np.arctan(np.hypot(gxx, gy))), h


def draw(spots, path):
    style = {"rail": ("#d62728", 1.6), "stairs": ("#ff7f0e", 1.0), "ledge": ("#1f77b4", 0.8),
             "wall": ("#17becf", 0.8), "bank": ("#2ca02c", 0), "skatepark": ("#9467bd", 0)}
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
    bk = banks(k)
    print(f"banks: {len(bk)} in {time.time() - t:.1f}s", flush=True)

    spots = st + rails + wl + bk + parks
    order = {"rail": 0, "stairs": 1, "ledge": 2, "wall": 3, "bank": 4, "skatepark": 5}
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
    }
    (OUT / "street_spots.json").write_text(json.dumps({**summary, "spots": spots}))
    draw(spots, OUT / "street_spots.png")
    print(json.dumps(summary, indent=1))
    print(f"wrote {OUT / 'street_spots.json'} and street_spots.png in {time.time() - t0:.1f}s")


if __name__ == "__main__":
    main()
