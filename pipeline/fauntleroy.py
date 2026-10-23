"""Lincoln Park's Colman Pool and the Fauntleroy ferry terminal, where the High Point run ends.

colman_pool       The 50 m heated saltwater pool (1941) on Point Williams, filled from the Sound. The
                  2021 lidar caught it full: its water returns lie 0.21 m under the deck round it
                  (median DEM 4.29 m inside the OSM pool outline, 4.50 m on a 4 m ring outside it).
                  The model is that water, a surface the rider skims (rider.gd) like a spring pond
                  skim, over a basin from 3.5 ft at the south end to 12.5 ft at the north end
                  (Westside Seattle), with walls at the outline and the concrete deck POOL_DECK_W
                  wide round it at the deck's lidar height. terrain_fills() lowers the terrain inside
                  the outline to the basin floor, so a rider too slow to skim goes in.
fauntleroy_dock   The terminal trestle (OSM way 35554932) at its roadway where the lidar sees it
                  bare: the 10th percentile across each DOCK_BIN m of the deck. Cars waiting in the
                  holding lanes lift the median the export's pier slabs take by up to 1.4 m, so that
                  slab is dropped for this one. The trestle's narrow west tongue is the transfer
                  span, lowered from where the lidar caught it (raised, the apron 1.3 m over the car
                  deck) onto the ferry's car deck, and hung from its two steel towers; the berthing
                  dolphins round the slip stand at their own returns.
fauntleroy_ferry  The Washington State Ferries Issaquah-class boat the lidar caught in the slip,
                  fitted like the Colman Dock ferry (ships.fit_hull): 101 x 23 m from its returns,
                  the class's 100 x 24 m. Its levels are the lidar's, its layout and livery from
                  photographs (ships.py's kit and colours): a car deck open at both ends and running
                  through the hull, the passenger cabin with pointed ends under the sun deck, a
                  pilothouse with a radar mast on each end of the sun deck, the deckhouses between,
                  and one funnel where the lidar has its exhaust. The High Point run finishes on the
                  car deck.

Heights. The pool and the dock are ground, y = E(z) (config.engine_y: true scale at the waterline).
The ferry, the span's towers and the dolphins are mapped like the Colman Dock ferry: E(z) below the
dock's roadway D, true size above it (ships.ship_frame), so the car deck meets the span.
"""
import math
import warnings

import geopandas as gpd
import numpy as np
import rasterio
import shapely
import shapely.affinity
from rasterio.features import rasterize
from rasterio.windows import from_bounds
from scipy import ndimage
from shapely.geometry import LineString, Point, Polygon, box
from shapely.geometry.polygon import orient
from shapely.ops import unary_union

from config import CRS, OUT, ROOT, WORK, engine_y
from lidarkit import SNOW
from meshkit import export_glb, flat_mesh, gx, gz, join, merge, prism
import ships
from ships import WSF, Kit, Side, rounded_rect, ship_frame, sym

ASSETS = ROOT / "game" / "assets"
NODATA = -9999.0

# ---------------------------------------------------------------- Colman Pool --

POOL_WAY = "247534093"                   # OSM leisure=swimming_pool
POOL_DEPTH = (1.07, 3.81)                # m at the south and north ends (3.5 ft, 12.5 ft)
POOL_DECK_W = 2.5                        # m of concrete deck round the water
POOL_STRIPS = 10                         # the floor's steps along the pool (terrain_fills)
POOL_RGB = (64, 150, 168)                # sRGB, saltwater over a pale floor (photographs)
CONCRETE = (196, 194, 188)


def pool_outline():
    mp = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["osm_way_id"],
                       where=f"osm_way_id = '{POOL_WAY}'").to_crs(CRS)
    return orient(mp.geometry.iloc[0].geoms[0] if hasattr(mp.geometry.iloc[0], "geoms") else mp.geometry.iloc[0], 1.0)


def pool_levels(pool):
    """(water, deck) true heights: the median DEM 2 m inside the outline (the lidar's returns off the
    water), and on a 4 m ring outside it."""
    with rasterio.open(OUT / "dem_1m.tif") as dem:
        win = from_bounds(*pool.buffer(8).bounds, dem.transform).round_offsets().round_lengths()
        a = dem.read(1, window=win).astype(float)
        tr = dem.window_transform(win)
    inner = rasterize([(pool.buffer(-2.0), 1)], out_shape=a.shape, transform=tr) > 0
    ring = (rasterize([(pool.buffer(4.0), 1)], out_shape=a.shape, transform=tr) > 0) & \
        ~(rasterize([(pool, 1)], out_shape=a.shape, transform=tr) > 0)
    return float(np.median(a[inner & (a > NODATA)])), float(np.median(a[ring & (a > NODATA)]))


def pool_axis(pool):
    """The pool's south and north end midpoints (its long axis runs between them)."""
    c = np.asarray(pool.exterior.coords)[:-1]
    edges = [(c[i], c[(i + 1) % len(c)]) for i in range(len(c))]
    short = sorted(edges, key=lambda e: np.hypot(*(e[1] - e[0])))[:2]
    mids = sorted([(a + b) / 2 for a, b in short], key=lambda p: p[1])
    return mids[0], mids[1]


def floor_depth(pool, p):
    """Depth (m) under the water at plan point p, from the south end's to the north end's."""
    s, n = pool_axis(pool)
    t = np.clip(np.dot(np.asarray(p) - s, n - s) / np.dot(n - s, n - s), 0.0, 1.0)
    return POOL_DEPTH[0] + t * (POOL_DEPTH[1] - POOL_DEPTH[0])


def pool_strips(pool):
    """The outline cut across its axis into POOL_STRIPS pieces, each with its floor's true height."""
    water, _ = pool_levels(pool)
    s, n = pool_axis(pool)
    u = (n - s) / np.linalg.norm(n - s)
    L = float(np.linalg.norm(n - s))
    out = []
    for i in range(POOL_STRIPS):
        a, b = s + u * (L * i / POOL_STRIPS - (5 if i == 0 else 0)), s + u * (L * (i + 1) / POOL_STRIPS + (5 if i == POOL_STRIPS - 1 else 0))
        w = np.array([-u[1], u[0]]) * 30
        piece = pool.intersection(Polygon([a - w, b - w, b + w, a + w]))
        if not piece.is_empty:
            out.append((piece, water - floor_depth(pool, (a + b) / 2)))
    return out


def terrain_fills():
    """[(polygon, true height m)] where the export lowers the terrain: Colman Pool's floor."""
    return pool_strips(pool_outline())


def build_pool(k, b):
    pool = pool_outline()
    water, deck = pool_levels(pool)
    yw, yd = engine_y(water, k), engine_y(deck, k)
    export_glb({"colman_pool_water": merge([flat_mesh(pool, yw, POOL_RGB)])}, ASSETS / "colman_pool_water.glb")
    # The deck: a ring round the water, clipped by the bathhouse and sheds (OSM buildings), on a slab
    # that reaches a metre into the ground so the terrain's 2 m cells, falling to the floor inside the
    # outline, never show through it.
    near = b[b.intersects(pool.buffer(POOL_DECK_W + 1))]
    ring = pool.buffer(POOL_DECK_W, join_style="mitre").difference(pool).difference(unary_union(list(near.geometry)))
    parts = prism(ring, yd - 1.0, yd + 0.02, CONCRETE, roof=CONCRETE)
    # The basin: walls facing in from the floor (its lowest, the north end's) to the deck.
    y_floor = engine_y(water - POOL_DEPTH[1], k) - 0.2
    c = np.asarray(pool.exterior.coords)
    for a, b_ in zip(c[:-1], c[1:]):
        q = np.array([[gx(a[0]), y_floor, gz(a[1])], [gx(b_[0]), y_floor, gz(b_[1])],
                      [gx(b_[0]), yd + 0.02, gz(b_[1])], [gx(a[0]), yd + 0.02, gz(a[1])]])
        # The ring runs counter-clockwise seen from above, so the water is on its left: wind the wall to face it.
        inward = np.array([-(b_[1] - a[1]), 0.0, -(b_[0] - a[0])])  # left of travel, in Godot axes (z = -north)
        F = np.array([[0, 1, 2], [0, 2, 3]])
        nrm = np.cross(q[1] - q[0], q[2] - q[0])
        if np.dot(nrm, inward) < 0:
            F = F[:, ::-1]
        parts.append((q, F, np.tile((182, 206, 210), (4, 1))))
    export_glb({"colman_pool-col": merge([join(parts)])}, ASSETS / "colman_pool.glb")
    s, n = pool_axis(pool)
    return {
        "glb": "res://assets/colman_pool.glb", "lidar_check": True, "scale": 1.0,
        "ground_plane": [round(float(pool.centroid.x), 2), round(float(pool.centroid.y), 2), 0.0, 0.0, round(deck, 3)],
        "water_glb": "res://assets/colman_pool_water.glb",
        "water_m": round(water, 3), "water_y": round(float(yw), 3), "deck_m": round(deck, 3), "deck_y": round(float(yd), 3),
        "depth_m": list(POOL_DEPTH), "length_m": round(float(np.linalg.norm(n - s)), 1),
        "width_m": round(float(pool.area / np.linalg.norm(n - s)), 1),
        "south_end_en": [round(float(v), 1) for v in s], "north_end_en": [round(float(v), 1) for v in n],
        "sources": [
            "OSM way 247534093 (leisure=swimming_pool), Colman Pool, Lincoln Park",
            "King County 2021 lidar: data/out/dem_1m.tif returns off the water (median inside the outline) and "
            "the deck (median on a 4 m ring outside it)",
            "Depth 3.5 ft at the south end to 12.5 ft at the north end, 50 m x 20 yd: Westside Seattle, "
            "https://westsideseattle.com/node/28866",
            "Seattle Parks and Recreation: 50-meter, 8-lane heated saltwater pool, summer only: "
            "https://seattle.gov/parks/pools",
        ],
    }


# ---------------------------------------------------------------- the dock --

DOCK_WAY = "35554932"                    # OSM man_made=pier, amenity=ferry_terminal
DOCK_BIN = 5.0                           # m along the trestle per deck sample
SPAN_E = 545461.0                        # east of this the trestle; west of it (to the slip) the transfer span
TIMBER = (44, 38, 34)                    # creosoted piles and wingwalls (photographs)
STEEL_GREY = (196, 200, 202)             # the span towers' paint


def dock_polygon():
    mp = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["osm_way_id"],
                       where=f"osm_way_id = '{DOCK_WAY}'").to_crs(CRS)
    g = mp.geometry.iloc[0]
    return orient(max(getattr(g, "geoms", [g]), key=lambda p: p.area), 1.0)


def dock_profile(poly, b):
    """True roadway height along the trestle: (E of bin centres, z), the 10th percentile of the DSM
    1-10 m above MSL in each DOCK_BIN of easting (buildings masked out), smoothed over three bins."""
    with rasterio.open(OUT / "dsm_1m.tif") as dsm:
        win = from_bounds(*poly.bounds, dsm.transform).round_offsets().round_lengths()
        a = dsm.read(1, window=win, boundless=True, fill_value=NODATA).astype(float)
        tr = dsm.window_transform(win)
    inside = rasterize([(poly, 1)], out_shape=a.shape, transform=tr) > 0
    near = b[b.intersects(poly)]
    if len(near):
        inside &= ~(rasterize(((g, 1) for g in near.geometry), out_shape=a.shape, transform=tr) > 0)
    level = ships.msl()
    I, J = np.nonzero(inside & (a > level + 1) & (a < level + 10))
    E = tr.c + J + 0.5
    v = a[I, J]
    edges = np.arange(SPAN_E, poly.bounds[2] + DOCK_BIN, DOCK_BIN)
    cen, z = [], []
    for e0, e1 in zip(edges[:-1], edges[1:]):
        sel = (E >= e0) & (E < e1)
        if sel.sum() >= 10:
            cen.append((e0 + e1) / 2)
            z.append(np.percentile(v[sel], 10))
    z = np.convolve(np.pad(z, 1, mode="edge"), np.ones(3) / 3, mode="valid")
    return np.array(cen), z


def draped(poly, cuts, height, k, rgb_top, rgb_wall, bottom):
    """A slab over poly whose top follows height(e) (true m, linear between the eastings in `cuts`),
    at y = E(z); walls down to Godot y `bottom`. Each strip between two cuts is triangulated on its own,
    so the top is exactly the piecewise-linear profile."""
    parts = []
    xs = [poly.bounds[0] - 1] + [c for c in cuts if poly.bounds[0] < c < poly.bounds[2]] + [poly.bounds[2] + 1]
    for e0, e1 in zip(xs[:-1], xs[1:]):
        strip = poly.intersection(box(e0, poly.bounds[1] - 1, e1, poly.bounds[3] + 1))
        for p in getattr(strip, "geoms", [strip]):
            if isinstance(p, Polygon) and p.area > 0.01:
                parts += prism(p, bottom, lambda e, n: engine_y(height(e), k), rgb_wall, roof=rgb_top, step=2.0)
    return parts


# ------------------------------------------------------------ the ferry --

ISQ = dict(length=100.0, beam=23.98, draft=5.03)   # Issaquah class: 328 ft x 78 ft 8 in, draft 16 ft 6 in (WSDOT)
ISQ_SEED = (545380.0, 5263478.0)          # the hull in Fauntleroy's slip (2021 DSM)
ISQ_SLIP_E = 545428.0                     # east of this the transfer span and its towers join the hull
ISQ_NAME = "CATHLAMET"                    # the lidar cannot tell the sisters apart: an estimate (NTSB photographs
                                          # show her at this dock in 2022)
# Half-width of the deck plan vs distance from midship (m): the DSM outline of every level over 3 m,
# eroded by ships.DSM_OUTER, the west end (the east end lies under the span), the beam the class's.
ISQ_PLAN = [(0, 11.99), (25, 11.99), (27, 11.5), (30, 11.05), (33, 10.6), (36, 10.25), (38, 9.6), (40, 8.3),
            (42, 7.5), (43, 7.3), (44, 6.45), (46, 5.25), (48, 4.25), (49, 3.3), (50, 1.3)]
# Plan of each level in the midship frame (x along the heading, y to port), from where the DSM steps
# between levels less ships.DSM_STEP, both ends alike (the east end's where the span leaves it seen).
ISQ_X = dict(
    deck_end=45.0,                       # the passenger deck's open end decks reach here; the car deck beyond
    notch=(39.0, 1.8, 2.8),              # car deck open to the sky at each end's centre: |y| < 1.8 at |x| 39,
                                         # widening to |y| < 2.8 at the end deck's end
    cabin=[(28.0, 11.0), (32.0, 9.4), (34.0, 6.5), (35.5, 2.5), (36.3, 0.0)],   # its pointed ends (x, half-width)
    pilot=((23.5, 33.0, 35.0), 5.3, 3.0),  # x from, x where the end narrows, x to; half-width, at its end
    inner_house=((16.5, 23.5), 4.6),     # lower deckhouses inboard of the pilothouses
    mid_house=(4.8, 5.3),                # the deckhouse at midship (half-length, half-width)
    mast=(24.75, 0.25),
    funnel=(14.5, -4.0, 1.6, 1.2),       # centre x, y; semi-axes of its oval plan (on the starboard side)
    tunnel=7.0)                          # half-width of the car deck between the side casings


def isq_half_width(x, scale=1.0):
    xs, ws = np.array(ISQ_PLAN).T
    return np.interp(np.abs(x) / scale, xs, ws)


def isq_stations(xmax=None):
    L = ISQ["length"] / 2
    bp = [b for b, _ in ISQ_PLAN if b > 0] + [ISQ_X["deck_end"], ISQ_X["cabin"][0][0]]
    x = np.unique(np.round(np.concatenate([np.linspace(-L, L, 101), bp, -np.asarray(bp)]), 4))
    if xmax is not None:
        x = np.unique(np.concatenate([x[np.abs(x) < xmax], [-xmax, xmax]]))
    return x


def isq_plan(xmax=None, inset=0.0):
    t = isq_stations()
    w = isq_half_width(t)
    p = Polygon(np.vstack([np.column_stack([t, -w]), np.column_stack([t[::-1], w[::-1]])])).buffer(0)
    if xmax is not None:
        p = p.intersection(box(-xmax, -30, xmax, 30))
    if inset:
        p = p.buffer(-inset, join_style="mitre")
    return p


def fit_isq():
    """The vessel's fit (ships.fit_hull) and its levels: medians of the DSM over boxes of each."""
    fit, at = ships.fit_hull(ISQ_SEED, ISQ_SLIP_E, r=110, edge_a=(-40, 40), mirror_a=(-45, 40), prof_a=70)

    def med(*bx):
        return ships.box_median(at, *bx)

    def top(x0, x1, y0, y1, q=75):
        X, Y = np.meshgrid(np.arange(x0, x1, 0.5), np.arange(y0, y1, 0.5))
        with warnings.catch_warnings():
            warnings.simplefilter("ignore", RuntimeWarning)
            return float(np.nanpercentile(at(X, Y), q))
    mx, my = ISQ_X["mast"]
    fx, fy = ISQ_X["funnel"][:2]
    lv = {"car_deck_m": med(-50.0, -40.0, -2.0, 2.0),                 # west end (the span covers the east end)
          "end_deck_m": float(np.median([med(-44, -37, 5, 10), med(-44, -37, -10, -5), med(37, 42, 5, 10),
                                         med(37, 42, -10, -5)])),
          "sun_deck_m": float(np.median([med(-15, -6, -11, 11), med(6, 15, -11, 11)])),
          "pilot_roof_m": float(np.median([med(-34, -24, -5, 5), med(24, 34, -5, 5)])),
          "inner_house_m": float(np.median([med(-22, -17.5, -4, 4), med(17.5, 22, -4, 4)])),
          "mid_house_m": med(-4, 4, -4, 4),
          "mast_top_m": float(np.mean([top(-mx - 2.25, -mx + 2.75, my - 1.75, my + 1.75),
                                       top(mx - 2.25, mx + 2.75, my - 1.75, my + 1.75)])),
          "funnel_top_m": top(fx - 1.5, fx + 2.0, fy - 1.5, fy + 2.0, q=100)}
    return fit, {k_: round(v, 2) for k_, v in lv.items()}


def build_ferry(k, D):
    fit, lv = fit_isq()
    wl = ships.msl()
    X, c = ISQ_X, WSF
    L2, B2 = ISQ["length"] / 2, ISQ["beam"] / 2
    z_keel = wl - ISQ["draft"]
    z_car = lv["car_deck_m"]
    z_band, z_band_top = z_car - 0.9, z_car + 0.4                 # the green stripe
    z_end = lv["end_deck_m"]
    z_ceil = z_car + 4.8                                           # car deck clearance 15 ft 10 in (WSDOT)
    z_sun = lv["sun_deck_m"]
    z_pilot = lv["pilot_roof_m"]
    kit = Kit()

    # Hull: keel to car deck, the ends rising below the water (the Colman ferry's proportions).
    levels = [(z_keel, 0.813 * L2, 0.773 * B2), (z_keel + 1.4, 0.905 * L2, 0.926 * B2), (wl, 0.974 * L2, 0.984 * B2),
              (z_band, 0.997 * L2, B2), (z_car, L2, B2)]
    t = isq_stations() / L2
    rings = []
    for z, xe, we in levels:
        x = t * xe
        w = np.maximum(isq_half_width(x, xe / L2) * we / B2, 0.6)
        rings.append(np.vstack([np.column_stack([x, -w, np.full_like(x, z)]),
                                np.column_stack([x[::-1], w[::-1], np.full_like(x, z)])]))
    kit.loft(rings, lambda p, nrm: c["hull"] if p[2] < z_band else c["green"], cap_bottom=c["hull"], cap_top=c["asphalt"])

    # Car deck level: side casings round the drive-through deck, the passenger deck slab over it, open to
    # the sky at each end's centre.
    de = X["deck_end"]
    xs = isq_stations(de)
    w = isq_half_width(xs)
    w_in = np.minimum(X["tunnel"], w - 0.6)

    def side_wall(lo, hi, mid, nrm):
        if abs(nrm[1]) > 0.3 and np.sign(nrm[1]) == np.sign(mid[1]):
            return c["green"] if hi <= z_band_top + 1e-6 else c["white"]
        return c["white"] if abs(nrm[0]) > 0.9 else c["inner"]
    for sgn in (-1, 1):
        pts = np.vstack([np.column_stack([xs, sgn * w]), np.column_stack([xs[::-1], sgn * w_in[::-1]])])
        kit.prism(Polygon(pts).buffer(0), z_car, z_ceil, c["inner"], side_wall, cuts=(z_band_top,))
    nx, ny, ny_end = X["notch"]
    notch = sym(Polygon([(nx, -ny), (de, -ny_end), (de + 1, -ny_end), (de + 1, ny_end), (de, ny_end), (nx, ny)]))
    kit.prism(isq_plan(de).difference(notch), z_ceil, z_end, SNOW,
              lambda lo, hi, mid, nrm: c["inner"] if abs(mid[1]) < ny_end + 0.01 and abs(mid[0]) > nx - 0.01
              else c["white"], bottom=c["ceiling"])

    # Passenger cabin with pointed ends (the sun deck on its roof).
    half = X["cabin"]
    end = [(x, -y) for x, y in half] + [(x, y) for x, y in half[::-1][1:]]       # the +x end, starboard round to port
    outline = Polygon(end + [(-x, y) for x, y in end[::-1]])                   # and the -x end, port round to starboard
    cabin = outline.union(isq_plan(half[0][0])).intersection(isq_plan()).buffer(0)
    kit.prism(cabin, z_end, z_sun, SNOW, c["white"])

    # On the sun deck: a pilothouse at each end (green roof, windows all round), the deckhouses
    # inboard of them and at midship, the radar masts, and the funnel.
    (p0, pn, p1), ph, pe = X["pilot"]
    z_win0, z_win1 = z_sun + 1.7, z_pilot - 0.5
    for sgn in (-1, 1):
        hb = Polygon([(sgn * p0, -ph), (sgn * pn, -ph), (sgn * p1, -pe), (sgn * p1, pe), (sgn * pn, ph), (sgn * p0, ph)])
        kit.prism(hb, z_sun, z_pilot - 0.35, c["white"],
                  lambda lo, hi, mid, nrm: c["glass"] if z_win0 - 1e-6 <= lo and hi <= z_win1 + 1e-6 else c["white"],
                  cuts=(z_win0, z_win1))
        kit.prism(orient(hb, 1.0).buffer(0.35, join_style="mitre"), z_pilot - 0.35, z_pilot, SNOW, c["roof"],
                  bottom=c["roof"])
    (i0, i1), ih = X["inner_house"]
    kit.prism(sym(box(i0, -ih, i1, ih)), z_sun, lv["inner_house_m"], SNOW, c["white"])
    mh, mw = X["mid_house"]
    kit.prism(rounded_rect(mh, mw, 1.2), z_sun, lv["mid_house_m"], SNOW, c["white"])
    mx, my = X["mast"]
    zm = lv["mast_top_m"]
    for sgn in (-1, 1):
        m = sgn * mx
        kit.beam([m, my, z_pilot], [m, my, zm - 2.6], 1.0, 0.9, c["white"])                    # mast
        kit.box(m - 2.4, m + 2.4, my - 0.2, my + 0.2, zm - 3.2, zm - 2.9, c["black"])           # radar scanner
        kit.box(m - 1.0, m + 1.0, my - 0.9, my + 0.9, zm - 2.9, zm - 2.6, c["white"])           # platform
        kit.beam([m, my, zm - 2.6], [m, my, zm], 0.2, 0.2, c["white"])                        # top pole
        kit.beam([m, my - 1.6, zm - 1.4], [m, my + 1.6, zm - 1.4], 0.12, 0.12, c["white"])    # yard arm
    fx, fy, fa, fb = X["funnel"]
    z_ftop = lv["funnel_top_m"]
    z_casing = z_pilot + 0.2                                       # the casing; the exhaust pipe reaches the lidar top
    oval = shapely.affinity.translate(rounded_rect(fa, fb, 1.1), fx, fy)
    kit.prism(oval, z_sun, z_sun + 1.0, c["green"], c["green"])
    kit.prism(oval, z_sun + 1.0, z_casing - 0.6, c["white"], c["white"])
    kit.prism(oval, z_casing - 0.6, z_casing, c["black"], c["black"])
    kit.cyl([fx + 0.3, fy, z_casing], [fx + 0.3, fy, z_ftop], 0.45, rgb=c["black"])
    for sgn in (-1, 1):                                            # the WSF logo disc on each side
        yy = fy + sgn * (fb + 0.05)
        cz, rr = z_sun + 2.6, 0.75
        ang = np.linspace(0, 2 * math.pi, 16, endpoint=False)
        V = np.vstack([[fx, yy, cz], np.column_stack([fx + rr * np.cos(ang), np.full(16, yy), cz + rr * np.sin(ang)])])
        F = np.array([[0, 1 + i, 1 + (i + 1) % 16] for i in range(16)])
        n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
        F[n[:, 1] * sgn < 0] = F[n[:, 1] * sgn < 0][:, ::-1]
        kit.add(V, F, c["green"], solid=False)

    # Railings: the sun deck's edge (white) and the open end decks round the car deck's open centre (green).
    edge = np.asarray(orient(cabin.buffer(-0.12, join_style="mitre"), 1.0).exterior.coords)[:, :2]
    kit.rail(edge, z_sun, c["white"])
    x_cab = half[0][0]
    for sgn in (-1, 1):
        xe = np.linspace(sgn * x_cab, sgn * (de - 0.12), 8)
        for side in (-1, 1):
            kit.rail(np.column_stack([xe, side * (isq_half_width(xe) - 0.12)]), z_end, c["rail_green"])
            w_end = isq_half_width(de - 0.12) - 0.12
            kit.rail([[sgn * (de - 0.12), side * w_end], [sgn * (de - 0.12), side * (ny_end + 0.12)],
                      [sgn * (nx - 0.12), side * (ny + 0.12)]], z_end, c["rail_green"])

    # Rescue boat (orange) on the west end deck's port side, where the photographs have one.
    kit.box(-41.5, -37.5, 6.0, 8.0, z_end, z_end + 0.9, c["orange"])
    kit.box(-41.0, -38.0, 6.4, 7.6, z_end + 0.9, z_end + 1.4, c["white"])

    # Paint: two rows of windows on the car deck's sides, a row on the cabin, the name at each end.
    for sgn in (-1, 1):
        xs_s = isq_stations(de) if sgn < 0 else isq_stations(de)[::-1]
        side = Side(np.column_stack([xs_s, sgn * isq_half_width(xs_s)]), outward=1)
        for z0, z1, pitch, wdt, lim in ((z_car + 0.5, z_car + 1.5, 2.3, 1.5, 38.0),
                                        (z_car + 2.9, z_ceil - 0.6, 2.3, 1.6, 38.0),
                                        (z_end + 0.35, z_sun - 0.55, 2.2, 1.6, 33.0)):
            side.windows(kit, -lim, lim, z0, z1, pitch, wdt, c["glass"])
        for e in (-1, 1):
            s_c = side.s_of_x(e * 41.0)
            side.text(kit, s_c, z_band + 0.36, 0.56, ISQ_NAME, (246, 248, 246))
            side.text(kit, s_c, z_band + 0.03, 0.28, "SEATTLE WA", (246, 248, 246))

    e0, n0 = fit["midship_en"]
    frame = ship_frame(e0, n0, fit["heading_deg"], k, D)
    faces, wind = ships.finish(kit, frame, "fauntleroy_ferry")
    ring = np.asarray(isq_plan().exterior.coords)
    hull = Polygon(np.column_stack(frame.en(ring[:, 0], ring[:, 1])))
    info = {
        "glb": "res://assets/fauntleroy_ferry.glb", "lidar_check": True, "scale": 1.0,
        "ground_plane": [round(float(e0), 2), round(float(n0), 2), 0.0, 0.0, round(D, 3)],
        "vessel": f"Washington State Ferries Issaquah class (painted as MV {ISQ_NAME.title()}, an estimate)",
        "length_m": ISQ["length"], "beam_m": ISQ["beam"], "draft_m": ISQ["draft"],
        "heading_deg": fit["heading_deg"], "midship_en": [float(e0), float(n0)],
        "waterline_m": round(wl, 3), "keel_m": round(z_keel, 2), "dock_deck_m": round(D, 3),
        "car_deck_m": z_car, "car_deck_y": round(float(engine_y(z_car, k) if z_car <= D else engine_y(D, k) + z_car - D), 3),
        "levels_m": lv, "lidar_fit": {k_: (float(v) if isinstance(v, (float, np.floating)) else v) for k_, v in fit.items()},
        "faces": faces, "winding": wind,
        "plan_ring_en": [[round(a, 1), round(b_, 1)] for a, b_ in np.asarray(hull.exterior.coords)[::4]],
        "sources": [
            "King County 2021 lidar (USGS 3DEP WA_KingCo_1_2021, public domain): data/out/dsm_1m.tif first returns of "
            "the vessel in Fauntleroy's slip; heading, midship and every level height fitted from them "
            f"(lidar_fit, levels_m); DSM outline {fit['true_length_m']} x {fit['true_beam_m']} m less "
            f"{ships.DSM_OUTER} m a side: Issaquah class",
            "Issaquah class: 328 ft (100 m) x 78 ft 8 in (23.98 m), deck clearance 15 ft 2 in to 15 ft 10 in: "
            "https://en.wikipedia.org/wiki/Issaquah-class_ferry; draft 16 ft 6 in: https://en.wikipedia.org/wiki/MV_Issaquah",
            "Layout and livery: 'MV Issaquah north of Vashon', Joe Mabel, CC BY-SA 3.0, "
            "https://commons.wikimedia.org/wiki/File:MV_Issaquah_north_of_Vashon.jpg; "
            "'2014-04-28 MV KITTITAS - IMO 7808114', Gordon Leggett, CC BY-SA 4.0, "
            "https://commons.wikimedia.org/wiki/File:2014-04-28_MV_KITTITAS_-_IMO_7808114.jpg",
            "Name: 'MV Cathlamet collision with Fauntleroy dolphin - Jul. 28, 2022 - NTSB 01', NTSB, public domain, "
            "https://commons.wikimedia.org/wiki/File:MV_Cathlamet_collision_with_Fauntleroy_dolphin_-_Jul._28,_2022_-_NTSB_01.jpg",
        ],
    }
    return info, fit, frame


def dolphins(fit):
    """Berthing dolphins round the slip: DSM blobs over the seabed beside the hull (not the trestle),
    each its outline eroded by the DSM's growth, standing to the blob's median height."""
    e0, n0 = fit["midship_en"]
    h = math.radians(fit["heading_deg"])
    u, p = np.array([math.sin(h), math.cos(h)]), np.array([-math.cos(h), math.sin(h)])
    with rasterio.open(OUT / "dsm_1m.tif") as dsm, rasterio.open(OUT / "dem_1m.tif") as dem:
        w = from_bounds(e0 - 90, n0 - 60, e0 + 90, n0 + 60, dsm.transform).round_offsets().round_lengths()
        S = dsm.read(1, window=w).astype(float)
        G = dem.read(1, window=w).astype(float)
        tr = dsm.window_transform(w)
    JJ, II = np.meshgrid(np.arange(S.shape[1]), np.arange(S.shape[0]))
    E, N = tr.c + JJ + 0.5, tr.f - II - 0.5
    x, y = (E - e0) * u[0] + (N - n0) * u[1], (E - e0) * p[0] + (N - n0) * p[1]
    hull = (np.abs(x) < ISQ["length"] / 2 + 2) & (np.abs(y) < ISQ["beam"] / 2 + 2)
    dock = rasterize([(dock_polygon().buffer(3), 1)], out_shape=S.shape, transform=tr) > 0
    lab, n = ndimage.label((G < 0.5) & (S > 3.0) & (S < 20.0) & ~hull & ~dock & (np.abs(x) < 60))
    out = []
    for k_ in range(1, n + 1):
        m = lab == k_
        if m.sum() < 20:
            continue
        pts = shapely.MultiPoint(np.column_stack([E[m], N[m]]))
        poly = pts.convex_hull.buffer(0.5).buffer(-ships.DSM_OUTER)
        if poly.is_empty or poly.area < 2.0:
            continue
        out.append((poly, float(np.median(S[m]))))
    return out


def build(b, k, tower_scale):
    """Colman Pool, the Fauntleroy dock and ferry glbs; returns (drop, info, paths). No buildings replaced."""
    drop = np.zeros(len(b), bool)
    pool = build_pool(k, b)
    poly = dock_polygon()
    cen, z = dock_profile(poly, b)
    D = float(np.min(z))                                           # the roadway at the slip end of the trestle
    ferry, fit, frame = build_ferry(k, D)
    z_car = ferry["car_deck_m"]
    bottom = engine_y(ships.msl(), k) - 1.0
    trestle = poly.intersection(box(SPAN_E, poly.bounds[1] - 1, poly.bounds[2] + 1, poly.bounds[3] + 1))
    dock_parts = draped(trestle, list(cen), lambda e: np.interp(e, cen, z), k, SNOW, (150, 140, 126), bottom)
    # The transfer span: the trestle's tongue, from the hinge at the trestle's end down onto the car deck
    # 1.5 m inside the hull's end (its apron), on two plate girders.
    L2 = ISQ["length"] / 2
    ex, _ = frame.en(np.array([L2 - 1.5]), np.array([0.0]))
    tongue = poly.intersection(box(poly.bounds[0] - 10, poly.bounds[1] - 1, SPAN_E, poly.bounds[3] + 1))
    ty0, ty1 = tongue.bounds[1], tongue.bounds[3]
    span = unary_union([tongue, box(float(ex[0]), ty0, SPAN_E, ty1)])
    z_hinge = float(np.interp(SPAN_E, cen, z))
    e_end = float(ex[0])

    def span_z(e):
        return z_car + 0.04 + (z_hinge - z_car - 0.04) * np.clip((np.asarray(e) - e_end) / (SPAN_E - e_end), 0, 1)
    dock_parts += draped(span, [e_end, SPAN_E], span_z, k, SNOW, (70, 74, 78), engine_y(z_car, k) - 1.6)
    export_glb({"fauntleroy_dock-col": merge([join(dock_parts)])}, ASSETS / "fauntleroy_dock.glb")

    # Towers and dolphins (true size above D, like the ferry).
    kit = Kit()
    tw_x = ISQ["length"] / 2 + 5.0                                 # the towers stand over the span's outer end
    for side in (-1, 1):
        yc = side * 7.0
        for dx in (-2.0, 2.0):
            for dy in (-1.6, 1.6):
                kit.beam([tw_x + dx, yc + dy, ships.msl() - 2.0], [tw_x + dx, yc + dy, 14.0], 0.5, 0.5, STEEL_GREY)
        for zz in (6.0, 10.0):                                     # bracing between the legs
            for dy in (-1.6, 1.6):
                kit.beam([tw_x - 2.0, yc + dy, zz], [tw_x + 2.0, yc + dy, zz + 4.0], 0.25, 0.25, STEEL_GREY)
        kit.box(tw_x - 2.6, tw_x + 2.6, yc - 2.2, yc + 2.2, 14.0, 14.6, STEEL_GREY, top=SNOW)
        kit.box(tw_x - 1.4, tw_x + 1.4, yc - 1.4, yc + 1.4, 14.6, 15.7, (120, 124, 126), top=SNOW)   # lift machinery
    kit.box(tw_x - 0.6, tw_x + 0.6, -7.0, 7.0, 13.4, 14.0, STEEL_GREY, top=SNOW)                     # gantry
    to_ship = _to_ship_frame(fit)
    piles = dolphins(fit)
    for poly_d, top in piles:
        ring = np.asarray(poly_d.exterior.coords)[:-1]
        xs_, ys_ = to_ship(ring[:, 0], ring[:, 1])
        kit.prism(Polygon(np.column_stack([xs_, ys_])).buffer(0), ships.msl() - 2.0, top, (60, 52, 46), TIMBER)
    ships.finish(kit, frame, "fauntleroy_slip")

    dock = {
        "glb": "res://assets/fauntleroy_dock.glb", "lidar_check": False,
        "why_not_in_lidar": "a ground slab (y = E(z)) like the export's piers; its roadway is the lidar's 10th "
                            "percentile, and the span is lowered from where the lidar caught it",
        "osm_way": DOCK_WAY, "roadway_profile_m": [[round(float(e), 1), round(float(v), 2)] for e, v in zip(cen, z)],
        "span_hinge_m": round(z_hinge, 2), "span_end_e": round(e_end, 1), "car_deck_m": z_car,
        "pier_drop": [DOCK_WAY],
        "sources": [
            "OSM way 35554932 (man_made=pier, Fauntleroy Ferry Terminal)",
            "King County 2021 lidar: the deck's 10th percentile per 5 m (cars in the holding lanes lift the median)",
            "Slip, towers, dolphins: 'Seattle - Fauntleroy ferry dock 01', Joe Mabel, CC BY-SA 3.0, "
            "https://commons.wikimedia.org/wiki/File:Seattle_-_Fauntleroy_ferry_dock_01.jpg",
        ],
    }
    slip = {
        "glb": "res://assets/fauntleroy_slip.glb", "lidar_check": True, "scale": 1.0,
        "ground_plane": [round(float(fit["midship_en"][0]), 2), round(float(fit["midship_en"][1]), 2), 0.0, 0.0, round(D, 3)],
        "dolphins": [{"centre_en": [round(p.centroid.x, 1), round(p.centroid.y, 1)], "area_m2": round(p.area, 1),
                      "top_m": round(t, 2)} for p, t in piles],
        "sources": ["King County 2021 lidar: the towers' and dolphins' own returns (DSM)",
                    "'Seattle - Fauntleroy ferry dock 01', Joe Mabel, CC BY-SA 3.0, "
                    "https://commons.wikimedia.org/wiki/File:Seattle_-_Fauntleroy_ferry_dock_01.jpg"],
    }
    info = {"colman_pool": pool, "fauntleroy_dock": dock, "fauntleroy_slip": slip, "fauntleroy_ferry": ferry}
    paths = ["res://assets/colman_pool.glb", "res://assets/colman_pool_water.glb", "res://assets/fauntleroy_dock.glb",
             "res://assets/fauntleroy_slip.glb", "res://assets/fauntleroy_ferry.glb"]
    return drop, info, paths


def _to_ship_frame(fit):
    """(east, north) -> the fit's midship frame (x along the heading, y to port)."""
    e0, n0 = fit["midship_en"]
    h = math.radians(fit["heading_deg"])
    u, p = np.array([math.sin(h), math.cos(h)]), np.array([-math.cos(h), math.sin(h)])

    def f(e, n):
        de, dn = np.asarray(e) - e0, np.asarray(n) - n0
        return de * u[0] + dn * u[1], de * p[0] + dn * p[1]
    return f
