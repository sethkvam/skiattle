"""Lincoln Park's Colman Pool and the Fauntleroy ferry terminal, where the High Point run ends.

colman_pool       The 50 m heated saltwater pool (1941) on Point Williams, filled from the Sound. The
                  2021 lidar caught it full: its water returns lie 0.21 m under the deck round it
                  (median DEM 4.29 m inside the OSM pool outline, 4.50 m on a 4 m ring outside it).
                  The model is that water, a surface the rider skims (rider.gd) like a spring pond
                  skim, over a basin from 3.5 ft at the south end to 12.5 ft at the north end
                  (Westside Seattle), with walls at the outline and the concrete deck POOL_DECK_W
                  wide round it at the deck's lidar height. terrain_fills() lowers the terrain inside
                  the outline to the basin floor, so a rider too slow to skim goes in.
colman_pool_slide The pool's corkscrew water slide on its west deck, 10 m south of its north end, from the
                  lidar's full-density returns and Seattle Parks' photograph: a blue steel tower, its platform
                  3.15 m over the deck with picket railings, a flag and a steep stair down to the north, and the
                  teal tube one clockwise turn round a 1.8 m radius from the platform to a run-out over the
                  water. The OSM pool outline lies 1.3 m west of the lidar's water, so a pad carries the deck out
                  to the water's true edge under the tower.
colman_pool_shed  The tan brick building across the pool's north end (OSM building=shed): a gable roof with its
                  ridge at 9.58 m from its own roof returns (buildings.gpkg took 13.15 m from a tree over its
                  north-east corner), and two low flat-roofed parts at its west end.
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
fauntleroy_terminal The Fauntleroy Ferry Terminal Building on the dock beside the roadway, with its walkway
                  canopy: one storey on the roadway, light grey walls, a navy standing-seam mansard band
                  round a flat roof that runs on over the canopy, two low front gables on it facing the
                  roadway, rooftop units. Heights from the lidar, form and colours from photographs.

Heights. The pool and the dock are ground, y = E(z) (config.engine_y: true scale at the waterline).
The ferry, the span's towers and the dolphins are mapped like the Colman Dock ferry: E(z) below the
dock's roadway D, true size above it (ships.ship_frame), so the car deck meets the span. The slide and
the shed stand the same way on the pool's deck, the terminal on the roadway.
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
from shapely.geometry import Polygon, box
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


# ------------------------------------------------------------ the slide --

# The pool frame: `along` the pool's axis from its south end's midpoint (pool_axis), `across` it to the east.
# The water's west edge is at across -9.47 in OSM and -8.15 in the lidar (the intensity step from deck to
# water): the OSM outline lies 1.3 m west of the water.
SLIDE_AXIS = (40.44, -9.08)          # the corkscrew's vertical axis (along, across): a circle fitted to the tube's returns
SLIDE_R = 1.8                        # radius of the tube's centre line round it
SLIDE_TUBE = 0.8                     # the tube's outside diameter (estimate: photographs; its crown returns stand
                                     # 0.8 m over the platform floor)
SLIDE_DECK = (40.2, 42.9, -11.45, -8.35)    # the platform (along from, to; across from, to): its returns, the corner
                                     # leg moved just outside the tube's turn
SLIDE_FLOOR_M = 7.65                 # platform floor, true m (median of its 73 returns)
SLIDE_RAIL = 1.07                    # railing height (its returns 8.65-8.72 m)
SLIDE_STAIR = (42.85, 45.8, -11.4, -10.5)   # the stair (along from its head to its foot; across): returns on its treads
SLIDE_CROWN = [(5, 8.45), (18, 8.55), (110, 7.42), (150, 6.90), (190, 6.64), (230, 6.25), (270, 6.0), (300, 5.65),
               (370, 5.36), (392, 5.30)]   # the tube's crown (true m) against the angle round the axis, clockwise
                                     # from `along` (degrees): its returns. It starts on the platform and leaves the
                                     # turn at 392 degrees.
SLIDE_RUNOUT = 1.0                   # m of straight tube past the turn, over the water
SLIDE_PAD = (38.0, 43.6)             # along: the deck carried out to the lidar's water edge under the tower
POOL_EDGE_LIDAR = -8.15              # across: the water's west edge in the lidar
SLIDE_BLUE = (34, 66, 146)           # the tower's paint (photographs)
SLIDE_TEAL = (28, 82, 84)            # the tube's gelcoat (photographs)


def tube(kit, C, r_out, r_in, rgb, seg=12):
    """A hollow tube along centre points C (m, 3), open at both ends: the outer wall faces out, the inner
    wall in, a ring closes each end."""
    C = np.asarray(C, float)
    T = np.gradient(C, axis=0)
    T /= np.linalg.norm(T, axis=1, keepdims=True)
    S = np.cross(T, [0, 0, 1.0])
    S /= np.linalg.norm(S, axis=1, keepdims=True)
    U = np.cross(S, T)
    a = np.linspace(0, 2 * math.pi, seg, endpoint=False)
    ring = np.cos(a)[None, :, None] * S[:, None] + np.sin(a)[None, :, None] * U[:, None]
    m = len(C)
    V = np.concatenate([(C[:, None] + r_out * ring).reshape(-1, 3), (C[:, None] + r_in * ring).reshape(-1, 3)])
    o, e = m * seg, (m - 1) * seg
    F = []
    for i in range(m - 1):
        for j in range(seg):
            a0, a1, b0, b1 = i * seg + j, i * seg + (j + 1) % seg, (i + 1) * seg + j, (i + 1) * seg + (j + 1) % seg
            F += [[a0, b0, b1], [a0, b1, a1], [o + a0, o + b1, o + b0], [o + a0, o + a1, o + b1]]
    for j in range(seg):
        k_ = (j + 1) % seg
        F += [[j, o + k_, k_], [j, o + j, o + k_], [e + j, e + k_, o + e + k_], [e + j, o + e + k_, o + e + j]]
    kit.add(V, np.array(F), rgb)


def build_slide(k):
    """Colman Pool's corkscrew slide: the tower (four legs, braced, the platform with its railings and flag, the
    stair), the tube with its supports, and the pad that carries the deck to the water's edge under them."""
    pool = pool_outline()
    water, deck = pool_levels(pool)
    s0, n_end = pool_axis(pool)
    u = (n_end - s0) / np.linalg.norm(n_end - s0)
    p = np.array([u[1], -u[0]])
    al0, ac0 = SLIDE_AXIS
    e0, n0 = s0 + u * al0 + p * ac0
    frame = ship_frame(e0, n0, math.degrees(math.atan2(u[0], u[1])), k, deck)   # x along, y = -across, z true m

    def L(al, ac):                                          # pool frame -> the slide's frame
        return np.asarray(al, float) - al0, -(np.asarray(ac, float) - ac0)
    kit = Kit()
    zt = SLIDE_FLOOR_M
    (x0, yW), (x1, yE) = L(SLIDE_DECK[0], SLIDE_DECK[2]), L(SLIDE_DECK[1], SLIDE_DECK[3])
    kit.box(x0, x1, yE, yW, zt - 0.14, zt, SLIDE_BLUE, top=(78, 88, 104))           # steel grate on its frame
    legs = [(x0 + 0.06, yW - 0.06), (x0 + 0.06, yE + 0.06), (x1 - 0.06, yW - 0.06), (x1 - 0.06, yE + 0.06)]
    for lx, ly in legs:
        kit.beam([lx, ly, deck - 0.05], [lx, ly, zt + SLIDE_RAIL], 0.1, 0.1, SLIDE_BLUE)
    # X braces on the west and north faces; on the south face only the diagonal over the tube's pass; none on
    # the east face, where the tube starts and leaves.
    for pa, pb, n_diag in ((legs[0], legs[2], 2), (legs[2], legs[3], 2), (legs[0], legs[1], 1)):
        for za, zb in ((zt - 0.3, deck + 0.4), (deck + 0.4, zt - 0.3))[:n_diag]:
            kit.beam([pa[0], pa[1], za], [pb[0], pb[1], zb], 0.05, 0.05, SLIDE_BLUE)
        kit.beam([pa[0], pa[1], deck + 0.4], [pb[0], pb[1], deck + 0.4], 0.06, 0.06, SLIDE_BLUE)
    # Picket railings, open at the stair head and where the tube starts (the east side's north half).
    (xs0, yS0), (xs1, yS1) = L(SLIDE_STAIR[0], SLIDE_STAIR[2]), L(SLIDE_STAIR[1], SLIDE_STAIR[3])
    x_tube = L(41.55, 0)[0]
    for pts in ([[x_tube, yE + 0.03], [x0 + 0.03, yE + 0.03], [x0 + 0.03, yW - 0.03], [x1 - 0.03, yW - 0.03],
                 [x1 - 0.03, yS0 - 0.03]], [[x1 - 0.03, yS1 + 0.03], [x1 - 0.03, yE + 0.6]]):
        kit.rail(pts, zt, SLIDE_BLUE, height=SLIDE_RAIL, post=0.15, w=0.035)
    fx, fy = x1 - 0.05, yS1 - 0.08                          # flag at the stair head: stripes and canton as slabs
    kit.cyl([fx, fy, zt], [fx, fy, zt + 2.6], 0.025, rgb=(220, 222, 224), seg=6)
    for i in range(5):
        kit.box(fx + 0.03, fx + 0.93, fy - 0.01, fy + 0.01, zt + 2.05 + 0.1 * i, zt + 2.15 + 0.1 * i,
                (178, 34, 52) if i % 2 == 0 else (240, 240, 240))
    kit.box(fx + 0.03, fx + 0.40, fy - 0.015, fy + 0.015, zt + 2.25, zt + 2.55, (40, 50, 110))
    # The stair: two stringers, open treads, handrails.
    n_steps = int(round((zt - deck) / 0.19))
    rise, run = (zt - deck) / n_steps, (xs1 - xs0) / n_steps
    for side in (yS0, yS1):
        kit.beam([xs0, side, zt - 0.12], [xs1, side, deck], 0.05, 0.25, SLIDE_BLUE)
        kit.beam([xs0 - 0.05, side, zt + 0.95], [xs1, side, deck + 0.95], 0.045, 0.045, SLIDE_BLUE)
        for t in (0.0, 0.5, 1.0):
            px, pz = xs0 + (xs1 - xs0) * t, zt + (deck - zt) * t
            kit.beam([px, side, pz - 0.05], [px, side, pz + 0.95], 0.045, 0.045, SLIDE_BLUE)
    for i in range(1, n_steps):
        xt = xs0 + i * run
        kit.box(xt - 0.02, xt + 0.24, yS1 + 0.03, yS0 - 0.03, zt - i * rise - 0.04, zt - i * rise, (64, 70, 80))
    # The tube: one clockwise turn from the platform, then the run-out over the water.
    crown = np.array(SLIDE_CROWN, float).T
    th = np.append(np.arange(crown[0, 0], crown[0, -1], 7.5), crown[0, -1])
    r = SLIDE_TUBE / 2
    C = np.column_stack([SLIDE_R * np.cos(np.radians(th)), -SLIDE_R * np.sin(np.radians(th)), np.interp(th, *crown) - r])
    t_end = math.radians(th[-1])
    tang = np.array([-math.sin(t_end), -math.cos(t_end), 0.0])
    C = np.vstack([C] + [C[-1] + tang * d - [0, 0, 0.03 * d] for d in (0.5, SLIDE_RUNOUT)])
    tube(kit, C, r, r - 0.05, SLIDE_TEAL)
    for ang in (160, 215, 300):                             # posts from the deck under the turn
        a = math.radians(ang)
        kit.beam([SLIDE_R * math.cos(a), -SLIDE_R * math.sin(a), deck - 0.05],
                 [SLIDE_R * math.cos(a), -SLIDE_R * math.sin(a), np.interp(ang, *crown) - SLIDE_TUBE + 0.02],
                 0.1, 0.1, SLIDE_BLUE)
    for (lx, ly), ang in ((legs[1], 95), (legs[3], 45), (legs[0], 265)):   # struts from the legs to it
        a = math.radians(ang)
        rr = SLIDE_R - r + 0.02 if math.hypot(lx, ly) < SLIDE_R else SLIDE_R + r - 0.02
        zc = np.interp(ang, *crown) - r
        kit.beam([lx, ly, zc], [rr * math.cos(a), -rr * math.sin(a), zc], 0.06, 0.06, SLIDE_BLUE)
    # The pad: the deck from the OSM outline out to the lidar's water edge, down to the basin floor.
    pad = pool.intersection(Polygon([s0 + u * a_ + p * c_ for a_, c_ in ((SLIDE_PAD[0], -9.9), (SLIDE_PAD[1], -9.9),
                                     (SLIDE_PAD[1], POOL_EDGE_LIDAR), (SLIDE_PAD[0], POOL_EDGE_LIDAR))]))
    ring = np.asarray(orient(pad, 1.0).exterior.coords)[:-1] - s0
    kit.prism(Polygon(np.column_stack(L(ring @ u, ring @ p))), water - POOL_DEPTH[1] - 0.25, deck + 0.02, CONCRETE,
              (182, 206, 210))
    faces, wind = ships.finish(kit, frame, "colman_pool_slide")
    ex, en_ = frame.en(C[-1:, 0], C[-1:, 1])
    return {
        "glb": "res://assets/colman_pool_slide.glb", "lidar_check": True, "scale": 1.0,
        "ground_plane": [round(float(e0), 2), round(float(n0), 2), 0.0, 0.0, round(deck, 3)],
        "axis_en": [round(float(e0), 2), round(float(n0), 2)], "deck_m": round(deck, 3),
        "platform_m": SLIDE_FLOOR_M, "railing_top_m": round(SLIDE_FLOOR_M + SLIDE_RAIL, 2),
        "tube": {"diameter_m": SLIDE_TUBE, "turn_radius_m": SLIDE_R, "turn_deg": SLIDE_CROWN[-1][0] - SLIDE_CROWN[0][0],
                 "crown_m": SLIDE_CROWN, "exit_en": [round(float(ex[0]), 2), round(float(en_[0]), 2)],
                 "exit_floor_m": round(float(C[-1, 2] - r), 2)},
        "pad": {"area_m2": round(pad.area, 1), "top_m": round(deck + 0.02, 3),
                "why": "the OSM pool outline (colman_pool) lies 1.3 m west of the lidar's water: the deck reaches the "
                       "true edge under the tower, so its legs stand on it"},
        "faces": faces, "winding": wind,
        "sources": [
            "King County 2021 lidar, full-density returns (USGS EPT WA_KingCo_1_2021, public domain): platform floor "
            "7.65 m (73 returns), railings 8.65-8.72 m, the tube's crown round a 1.8 m circle from 8.55 m at the "
            "platform to 5.3 m at the run-out, the stair's treads at 46 degrees; the water's west edge from the "
            "returns' intensity",
            "Seattle Parks and Recreation, Colman Pool: corkscrew water slide (rentals, $1), 1 m diving board, and the "
            "photograph 'Colman Pool slide' (City of Seattle): blue steel tower, picket railings, flag, steep stair, "
            "teal tube one turn into the pool: https://www.seattle.gov/parks/find/pools/colman-pool",
            "West Seattle Blog, 24 Jun 2012: the corkscrew slide 'maintaining its spot on the northwest side of the "
            "pool': https://westseattleblog.com/2012/06/followup-after-rain-delay-finishing-touches-at-colman-pool "
            "(photographs by WSB and Long Bach Nguyen)",
            "Seattle Times, 5 Jun 2004: Colman Pool's 50-foot corkscrew tube slide: "
            "https://archive.seattletimes.com/archive/20040605/aquaticother05/other-pools-where-you-can-go-slip-sliding-away",
        ],
    }


# ------------------------------------------------------- the north building --

SHED_ID = "893269151"                # OSM building=shed: the pool's tan brick building across its north end
# Its frame: s east along its long south wall from the OSM outline's south-west corner, t north across it (m).
# The lidar puts the walls about 1 m east and 0.6 m south of the OSM outline; these are the lidar's.
SHED_MAIN = (3.7, 17.6, -0.6, 6.2)   # the gabled block's walls: s from, to; t from, to
SHED_ROOF = (3.4, 17.9, -1.05, 6.65)  # its roof's edges (the returns stop at s 3.4 and 17.9, t -1.05)
SHED_RIDGE = (2.8, 9.58)             # ridge (t, true m): two planes fitted to the roof's returns
SHED_PITCH = 0.49                    # rise per m of both planes (fitted 0.49 and 0.48)
SHED_ANNEX = ((0.5, 3.7, -0.6, 2.6), 6.75)   # flat-roofed annex at the west end (returns 6.6-6.9 m)
SHED_WING = ((0.75, 3.7, 2.6, 6.2), 7.45)    # and the wing north of it (returns 7.3-7.6 m)
BRICK = (170, 138, 102)              # tan brick like the bathhouse's (photographs)
SHINGLE = (96, 92, 90)
TRIM = (226, 216, 186)


def build_pool_shed(k, b):
    """The pool's north building: a one-storey brick building with a gable roof along its length, two low
    flat-roofed parts at its west end, windows and a door toward the pool."""
    _, deck = pool_levels(pool_outline())
    g = b.geometry[b.osm_way_id == SHED_ID].iloc[0]
    c = np.asarray(orient(max(getattr(g, "geoms", [g]), key=lambda q: q.area), 1.0).exterior.coords)[:-1]
    south = max(((c[i], c[(i + 1) % len(c)]) for i in range(len(c))), key=lambda e: np.hypot(*(e[1] - e[0])))
    a_, b_ = sorted(south, key=lambda q: q[0])               # the long south wall, west end first
    along = (b_ - a_) / np.linalg.norm(b_ - a_)
    frame = ship_frame(a_[0], a_[1], math.degrees(math.atan2(-along[1], along[0])), k, deck)   # x = t, y = -s

    def rect(s0, s1, t0, t1):
        return Polygon([(t0, -s0), (t0, -s1), (t1, -s1), (t1, -s0)])

    tr, zr = SHED_RIDGE

    def z_roof(t):
        return zr - SHED_PITCH * np.abs(np.asarray(t, float) - tr)
    kit = Kit()
    zb = deck - 0.6
    s0, s1, t0, t1 = SHED_MAIN
    z_wall = float(min(z_roof(t0), z_roof(t1))) - 0.15
    kit.prism(rect(s0, s1, t0, t1), zb, z_wall, BRICK, BRICK)
    for s_end, ds in ((s0, 0.15), (s1, -0.15)):              # gable ends up to the roof
        V = np.array([[t0, -s_end, z_wall], [t1, -s_end, z_wall], [tr, -s_end, zr - 0.15]])
        kit.convex(np.vstack([V, V - [0, ds, 0]]), [[0, 1, 2], [3, 5, 4], [0, 3, 4], [0, 4, 1], [1, 4, 5], [1, 5, 2],
                                                     [2, 5, 3], [2, 3, 0]], BRICK)
    r0, r1, rt0, rt1 = SHED_ROOF
    for ta, tb in ((rt0, tr), (tr, rt1)):                    # the two roof planes, 0.15 m slabs, snow on top
        V = np.array([[t_, -s_, float(z_roof(t_)) + dz] for dz in (-0.15, 0.0) for t_ in (ta, tb) for s_ in (r0, r1)])
        col = np.tile(np.array(SHINGLE, float), (12, 1))
        col[2:4] = SNOW
        kit.convex(V, [[0, 1, 3], [0, 3, 2], [4, 6, 7], [4, 7, 5], [0, 4, 5], [0, 5, 1],
                       [2, 3, 7], [2, 7, 6], [0, 2, 6], [0, 6, 4], [1, 5, 7], [1, 7, 3]], col)
    kit.box(tr - 0.12, tr + 0.12, -r1, -r0, zr - 0.02, zr + 0.08, SHINGLE, top=SNOW)    # ridge cap
    for (a0, a1, c0, c1), top in (SHED_ANNEX, SHED_WING):
        kit.prism(rect(a0, a1, c0, c1), zb, top, SNOW, BRICK)
    for s_c, w, z_lo, z_hi, rgb in ((s0 + 3.0, 1.6, deck + 0.9, deck + 2.2, (50, 60, 70)),     # windows, door
                                    (s0 + 7.5, 1.6, deck + 0.9, deck + 2.2, (50, 60, 70)),
                                    (s0 + 11.3, 1.0, deck, deck + 2.1, (120, 92, 70))):
        for half, dz, col, off in ((w / 2 + 0.08, 0.08, TRIM, 0.03), (w / 2, 0.0, rgb, 0.05)):
            kit.quad([[t0 - off, -(s_c - half), z_lo - dz], [t0 - off, -(s_c + half), z_lo - dz],
                      [t0 - off, -(s_c + half), z_hi + dz], [t0 - off, -(s_c - half), z_hi + dz]], col, [-1.0, 0, 0])
    faces, wind = ships.finish(kit, frame, "colman_pool_shed")
    ce, cn = frame.en(np.array([(t0 + t1) / 2]), np.array([-(s0 + s1) / 2]))
    return {
        "glb": "res://assets/colman_pool_shed.glb", "lidar_check": True, "scale": 1.0,
        "ground_plane": [round(float(ce[0]), 2), round(float(cn[0]), 2), 0.0, 0.0, round(deck, 3)],
        "osm_way": SHED_ID, "ridge_m": zr, "eaves_m": round(float(z_roof(rt0)), 2), "pitch_deg": 26.1,
        "walls_m": [round(s1 - s0, 1), round(t1 - t0, 1)], "annex_m": SHED_ANNEX[1], "wing_m": SHED_WING[1],
        "faces": faces, "winding": wind,
        "why_replaced": "buildings.gpkg gives it a 13.15 m roof (8.7 m tall) from a tree crowning over its "
                        "north-east corner (multiple returns, 13-16 m); its own ridge is 9.58 m",
        "sources": [
            "OSM way 893269151 (building=shed)",
            "King County 2021 lidar, full-density returns (USGS EPT WA_KingCo_1_2021, public domain): two roof planes "
            "rising 0.49 and 0.48 m/m to a ridge at 9.58 m, level along its length (gable ends at s 3.4 and 17.9 m), "
            "eaves 7.7 m; annex 6.6-6.9 m and wing 7.3-7.6 m at its west end; the returns over its NE corner are a tree",
            "Seattle Parks and Recreation Colman Pool photographs (City of Seattle, "
            "https://www.seattle.gov/parks/find/pools/colman-pool): tan brick, grey roof, white trim",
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


# ------------------------------------------------------- the terminal building --

TERMINAL_ID, CANOPY_ID = "583611965", "859797582"   # OSM: the building, and its walkway canopy (building=roof)
TERM_EAVE_M = 6.65                   # the mansard band's foot (true m); its top 7.6 m (the parapet's returns)
TERM_BAND_TOP_M = 7.6
TERM_ROOF_M = (7.05, 7.40)           # the flat roof inside the band at its south and north walls (returns)
TERM_GABLES = [((545461.2, 545464.8), 5263476.0, 8.15), ((545474.2, 545478.2), 5263475.0, 8.4)]   # the two front
                                     # gables: east from, to; north from (to the band's north face); ridge m (returns)
TERM_UNITS = [(545477.0, 545479.0, 5263469.5, 5263471.5, 8.3), (545470.0, 545472.0, 5263469.5, 5263472.0, 8.0),
              (545466.8, 545468.0, 5263469.0, 5263470.5, 7.95)]   # rooftop units: east, north extents; top m (returns)
WSF_BLUE = (48, 78, 126)             # the standing-seam band, like the tollbooths' (photographs)
TERM_WALL = (204, 206, 204)
TERM_GLASS = (54, 66, 78)


def build_terminal(k, b, cen, z):
    """The terminal building: walls from the dock's deck, the mansard band round the roof and canopy, the flat
    roof inside it, front gables, rooftop units, canopy posts, windows and doors."""
    bld, can = (max(getattr(g, "geoms", [g]), key=lambda q: q.area).simplify(0.2)
                for g in (b.geometry[b.osm_way_id == i_].iloc[0] for i_ in (TERMINAL_ID, CANOPY_ID)))
    roof = unary_union([bld, can]).buffer(0.05, join_style="mitre").buffer(-0.05, join_style="mitre").simplify(0.2)
    c = bld.centroid
    D = float(np.interp(c.x, cen, z))                         # the dock's roadway there: its floor
    frame = ship_frame(c.x, c.y, 0.0, k, D)                   # x north, y west, z true m

    def loc(e, n):
        return np.asarray(n, float) - c.y, -(np.asarray(e, float) - c.x)

    def ring_of(g, d=0.0):
        g = g.buffer(-d, join_style="mitre") if d else g
        r_ = np.asarray(orient(g, 1.0).exterior.coords)[:-1]
        return np.column_stack(loc(r_[:, 0], r_[:, 1]))
    kit = Kit()
    x_s, x_n = loc(c.x, bld.bounds[1])[0], loc(c.x, bld.bounds[3])[0]

    def z_roof(x, y):
        return TERM_ROOF_M[0] + (TERM_ROOF_M[1] - TERM_ROOF_M[0]) * np.clip((x - x_s) / (x_n - x_s), 0, 1)
    kit.prism(Polygon(ring_of(bld)), D - 0.3, TERM_EAVE_M, TERM_WALL, TERM_WALL)
    # The band round roof and canopy: its outside sloping in 0.3 m, a cap, its inside down to the roof.
    outer = ring_of(roof)
    rings = [outer]
    for d in (0.3, 0.55):
        r_ = ring_of(roof, d)
        rings.append(np.roll(r_, -int(np.argmin(np.hypot(*(r_ - outer[0]).T))), axis=0))
    rings = [np.column_stack([r_, np.full(len(r_), zz)])
             for r_, zz in zip(rings + [rings[-1]], (TERM_EAVE_M, TERM_BAND_TOP_M, TERM_BAND_TOP_M, TERM_ROOF_M[0] - 0.2))]
    kit.loft(rings, lambda cc, nn: WSF_BLUE if nn[2] < 0.5 * np.linalg.norm(nn) else SNOW,
             cap_bottom=(214, 216, 216), cap_top=(214, 216, 216))
    kit.prism(Polygon(ring_of(roof, 0.56)), TERM_EAVE_M + 0.05, z_roof, SNOW, (214, 216, 216))
    x_face = loc(c.x, can.bounds[3])[0]
    for (e_a, e_b), n_from, zr in TERM_GABLES:
        ya, yb = loc(e_a, 0)[1], loc(e_b, 0)[1]
        xa, zl = loc(0, n_from)[0], TERM_BAND_TOP_M - 0.3
        V = [[xa, ya, zl], [xa, yb, zl], [xa, (ya + yb) / 2, zr], [x_face, ya, zl], [x_face, yb, zl], [x_face, (ya + yb) / 2, zr]]
        kit.convex(V, [[0, 2, 1], [3, 4, 5], [0, 1, 4], [0, 4, 3], [1, 2, 5], [1, 5, 4], [2, 0, 3], [2, 3, 5]], WSF_BLUE)
    for e_a, e_b, n_a, n_b, top in TERM_UNITS:
        (xa, ya), (xb, yb) = loc(e_b, n_a), loc(e_a, n_b)
        kit.box(xa, xb, ya, yb, TERM_ROOF_M[0] - 0.1, top, (160, 164, 164), top=SNOW)
    for e_p in np.linspace(can.bounds[0] + 0.3, can.bounds[2] - 0.3, 4):    # canopy posts on its outer edge
        y_p = loc(e_p, 0)[1]
        kit.box(x_face - 0.45, x_face - 0.25, y_p - 0.1, y_p + 0.1, D - 0.05, TERM_EAVE_M, (70, 84, 110))
    # A glazed front under the canopy (the photographs); windows on the west (slip) and south (cove) walls and
    # doors on the east are estimates.
    ring = np.asarray(orient(bld, 1.0).exterior.coords)
    for a_, b_ in zip(ring[:-1], ring[1:]):
        Lw = float(np.hypot(*(b_ - a_)))
        if Lw < 4.0:
            continue
        t_ = (b_ - a_) / Lw
        out = np.array([t_[1], -t_[0]])                       # outward: right of travel round a CCW ring
        facing = math.degrees(math.atan2(out[0], out[1])) % 360
        if facing >= 315 or facing < 45:
            spec, zz = [(f, 2.2 if i % 3 == 0 else 1.8) for i, f in enumerate(np.arange(1.6, Lw - 1.0, 2.6))], (0.15, 2.6)
        elif facing >= 225:
            spec, zz = [(f, 1.6) for f in np.arange(1.8, Lw - 1.0, 3.0)], (0.9, 2.3)
        elif facing >= 135:
            spec, zz = [(f, 1.6) for f in np.arange(2.5, Lw - 2.0, 4.0)], (0.9, 2.3)
        else:
            spec, zz = [(2.0, 1.1), (Lw - 2.5, 1.1)], (0.0, 2.2)
        nrm = np.array([*loc(c.x + out[0], c.y + out[1]), 0.0])
        for f, w in spec:
            for half, dz, col, off in ((w / 2 + 0.07, 0.07, (236, 238, 238), 0.03), (w / 2, 0.0, TERM_GLASS, 0.05)):
                pa, pb = a_ + t_ * (f - half) + out * off, a_ + t_ * (f + half) + out * off
                (xa, ya), (xb, yb) = loc(*pa), loc(*pb)
                kit.quad([[xa, ya, D + zz[0] - dz], [xb, yb, D + zz[0] - dz], [xb, yb, D + zz[1] + dz],
                          [xa, ya, D + zz[1] + dz]], col, nrm)
    faces, wind = ships.finish(kit, frame, "fauntleroy_terminal")
    return {
        "glb": "res://assets/fauntleroy_terminal.glb", "lidar_check": True, "scale": 1.0,
        "ground_plane": [round(c.x, 2), round(c.y, 2), 0.0, 0.0, round(D, 3)],
        "osm_ways": [TERMINAL_ID, CANOPY_ID], "floor_m": round(D, 3), "band_m": [TERM_EAVE_M, TERM_BAND_TOP_M],
        "roof_m": list(TERM_ROOF_M), "gable_ridges_m": [g_[2] for g_ in TERM_GABLES], "faces": faces, "winding": wind,
        "sources": [
            "OSM ways 583611965 (Fauntleroy Ferry Terminal Building) and 859797582 (building=roof, its canopy)",
            "King County 2021 lidar, full-density returns (USGS EPT WA_KingCo_1_2021, public domain): the floor is the "
            "dock's roadway (dock_profile, 4.07 m); flat roof 7.05 m at the south wall to 7.40 m at the north, the "
            "band's top 7.6 m all round and over the canopy, front gables 8.15 and 8.4 m, rooftop units 7.95-8.3 m",
            "'20 1224 3 Ferry Terminal', John M Feit, CC BY-SA 4.0, "
            "https://commons.wikimedia.org/wiki/File:20_1224_3_Ferry_Terminal.jpg: navy band, front gables, grey walls",
            "WSDOT, SR 160 Fauntleroy terminal project page, photograph 'Cars wait for the ferry on the Fauntleroy "
            "Ferry Terminal dock': the band and the tollbooths' matching blue standing seam: "
            "https://wsdot.wa.gov/construction-planning/major-projects/sr-160-fauntleroy-terminal-trestle-transfer-span-replacement",
            "'VashonDockCarsLinedUp', Chas Redmond, CC BY 2.0, https://commons.wikimedia.org/wiki/File:VashonDockCarsLinedUp.jpg",
            "'Seattle - Fauntleroy ferry dock 01', Joe Mabel, CC BY-SA 3.0, "
            "https://commons.wikimedia.org/wiki/File:Seattle_-_Fauntleroy_ferry_dock_01.jpg",
        ],
    }


def build(b, k, tower_scale):
    """Colman Pool (its slide and north building), the Fauntleroy dock, terminal building and ferry glbs; returns
    (drop, info, paths). Replaces the pool's north building and the terminal building with its canopy."""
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
    slide = build_slide(k)
    shed = build_pool_shed(k, b)
    terminal = build_terminal(k, b, cen, z)
    drop |= b.osm_way_id.isin([SHED_ID, TERMINAL_ID, CANOPY_ID]).to_numpy()
    info = {"colman_pool": pool, "fauntleroy_dock": dock, "fauntleroy_slip": slip, "fauntleroy_ferry": ferry,
            "colman_pool_slide": slide, "colman_pool_shed": shed, "fauntleroy_terminal": terminal}
    paths = ["res://assets/colman_pool.glb", "res://assets/colman_pool_water.glb", "res://assets/fauntleroy_dock.glb",
             "res://assets/fauntleroy_slip.glb", "res://assets/fauntleroy_ferry.glb",
             "res://assets/colman_pool_slide.glb", "res://assets/colman_pool_shed.glb",
             "res://assets/fauntleroy_terminal.glb"]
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
