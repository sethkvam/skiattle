"""Suzzallo Library's Reading Room (task E2): in from Red Square, up to the 250 ft Gothic hall, and out again.

Called from campus.build, which cuts two of the three portals on Red Square out of the shell with cut_doors() and then writes
the rest with build(). `python secret_suzzallo.py` rebuilds Suzzallo's shell and inside alone on a built map
(`make suzzallo`); it leaves game/manifest.json as it is, so no scene needs building again. `python secret_suzzallo.py
--verify` checks that the inside stays inside the shell and that the shell, doors cut, still passes 64_verify_models' ray
check.

Laid out in a block frame on the west front (campus.SUZZALLO_FRONT): A out into Red Square, B north along the front, from the
middle of the front, heights in Godot metres; (A, y, B) has the handedness of Godot's (x, y, z). The inside does not go
through the shell's stretch (campus.Site's lidarkit.mapping): its floors are at true height from each other inside a shell
1.45 times as tall.

Figures and where they come from:
  The Reading Room      "The Suzzallo Reading Room measures 65 feet high, 52 feet wide, and 250 feet long", UW Libraries,
                        Suzzallo and Allen Libraries History (https://lib.uw.edu/suzzallo/visit/tour); the same in Wikipedia,
                        Suzzallo Library (https://en.wikipedia.org/wiki/Suzzallo_Library)
  Its floor             "spans the entire third floor of the west front" (Wikipedia); the 1961-63 addition "added a floor
                        between the first and second floors of the original building" (UW Libraries). Nothing published
                        gives its height. It is a reading of the facade: campus.py's string course, 8.6 m over the front's
                        ground (48.50 m, the median bare earth along it), from photographs, is taken as the floor, 57.10 m;
                        the landing at the portals is 49.48 m (campus.suzzallo_step_levels), so the floor is 7.62 m up
  Its windows           "Tall leaded windows feature 35 foot stained glass panels" (Wikipedia), on the facade's bays
  The vault             "a vaulted ceiling with vibrantly colored and gilded details" (UW Libraries); "a painted and
                        stenciled timber-vaulted ceiling" (Wikipedia). Its rise, 20 ft, has no source
  Its bookcases         "Oak bookcases along the walls are topped with hand-carved friezes representing native plants of
                        Washington State" (UW Libraries)
  The globes            "a hand-painted world globe" at each end of the room (UW Libraries), "on oriels" (Wikipedia)
  The Grand Staircase   "leads from the first to the third floors"; "At the top of the Grand Staircase is the Grand Stair
                        Hall"; "As you exit the Reading Room through the Grand Stair Hall" (UW Libraries); "on either side
                        of what was formerly a rotunda" (Wikipedia); its treads "travertine" (UW Libraries)
  The portals           the middle three of campus.suzzallo_west's eleven bays, the main doors on Red Square (Wikipedia:
                        "above the main entrance"; PCAD 5137: "the three portals of the west entrance")
  The room's place      its middle line under the lidar's ridge (data/out/dsm_1m.tif, the median of 34 sections), its
                        north end a metre inside the shell's oriel, its south end 250 ft from that

The tower stretch. The ground under the steps is tripled, but the floors keep their true height from the landing: the Reading
Room is 7.62 m over the entrance in the engine as in life. The shell stands 1.45 times as tall, so the extra goes over the
vault: its crown is 21 m under the shell's ridge in the engine, and 6.9 m under the lidar's in life.

Choices with no source, because a skier needs them. The real visitor climbs the Grand Staircase; here an elevator at the
south portal does that, and the stair stands in for the way down: a ramp of travertine from a door in the room's east wall,
round the stair hall and straight down west under the room to the middle portal, as the real stair runs from the room down to
the entrance. A snow chute takes the run on down the steps into Red Square. Lanes 5.8 m wide down each side of the room, the
reading tables between them, the doors 3.6 m wide and 2.85 m tall (under the corbels of the portals' figures), and the car 5.8 by 4.8 m.
"""
import json
import math
import sys

import numpy as np
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union

import campus
import secretkit
from config import OUT, ROOT, engine_y
from lidarkit import SNOW, Patch
from meshkit import export_glb, merge, oriented, triangulate
from secretkit import (ASSETS, FT, Frame, Ground, along_wall, arc, bookcases, crest_and_sag, cut, face, panel, quads,
                       ribbon, room, sphere)

GLB = "res://assets/suzzallo_interior.glb"
SHELL = "suzzallo_library"
PATCH = (551850, 5278200, 552050, 5278400)

# ---------------------------------------------------------------- figures ----
ROOM_L, ROOM_W, ROOM_H = 250 * FT, 52 * FT, 65 * FT
LINE_OVER_M = 1.0   # course.gd's LINE_OVER_M: the line's points sit this far over the floor (tools/check_copies.py)
GLASS_M = 35 * FT
STRING_M = campus.BUILDINGS[SHELL]["dress"]["strings"][0]    # 8.6 m: the facade's string course, the room's floor
VAULT_RISE = 20 * FT          # the vault's crown over its springing: no source
HIP_M = 4.0                   # the vault's hipped south end
SHELL_INSET = 1.0             # m of wall inside the shell's outline
COURT_A = -18.0               # the room's east face: 0.2 m inside where the shell's roof over the light court east of the wing
                              # ends, A -18.2 at B -31 to -10 (the lidar's courtyard returns), where the ridge would put it at -21.4

# ------------------------------------------------------------------- plan ----
ARCADE_M, BAYS = 3.0, 11      # campus.suzzallo_west: the portals are bays 4, 5 and 6 from the north end
ENTRY_BAY, EXIT_BAY = 6, 5    # in by the south portal, out by the middle one
DOOR_W, DOOR_H = 3.6, 2.85
HALF = 2.9                    # half a lane, as the library's aisle
LANE_GAP = 0.15               # m between a lane and the wall
VEST_HALF = 2.4               # half the entrance's width, and of the car along B
LIFT_H = 3.6
LIFT_MS = 5.0
DECK = 0.3
CLEAR = 4.0                   # the stair hall's headroom
RAMP_H = 4.5
STAIR_B = 12.0                # the stair door in the room's east wall
TURN_R = 5.0                  # the stair hall's two turns
TOP_A = -44.0                 # where the way down starts, east of the room
RAMP_R = (14.0, 18.0)         # its curves over at the top and out at the bottom (lip rule: autopilot.gd)
CHUTE_R = (20.0, 20.0)        # the chute's: at 13 m/s over the top, 0.86 g, so it stays on the snow
CHUTE_END_A = 25.0            # where the chute meets the square
START_A = 1.8                 # the run's start, on the landing
FINISH_A = 30.0               # its end, on the square, short of the Red Square run's line (A 33 to 37 here)

# ---------------------------------------------------------------- colours ----
ROOM_FLOOR = (104, 76, 54)
STONE = (214, 196, 182)       # campus.SUZ_CAST, the cast stone inside as out
OAK = (146, 104, 60)
FRIEZE = (112, 80, 46)
BOOKS = np.array([(120, 44, 40), (44, 66, 110), (58, 92, 66), (150, 118, 62), (92, 60, 96), (176, 170, 150), (82, 54, 40)])
GLASS = (206, 188, 132)       # leaded glass, amber in the light
LEAD = (70, 66, 60)
TIMBER = (90, 58, 36)
RIB = (160, 70, 44)
GILT = (196, 160, 72)
TABLE = (150, 108, 62)
SHADE = (44, 98, 62)
GLOBE = (64, 116, 140)
TRAVERTINE = (226, 214, 190)
LIMESTONE = (210, 200, 180)
CEILING = (222, 224, 222)
CAR = (150, 112, 64)
CAR_FLOOR = (60, 52, 46)


def frame():
    """The block frame and the front's length."""
    p, q = (np.array(v, float) for v in campus.SUZZALLO_FRONT)
    L = float(np.linalg.norm(q - p))
    d = (q - p) / L
    return Frame(p + d * L / 2, np.array([d[1], -d[0]]), -d), L


def portal_b(L, bay):
    """A portal's B: the middle of its bay in campus.suzzallo_west's arcade, counted from the north end."""
    return L / 2 - (ARCADE_M + (bay + 0.5) * (L - 2 * ARCADE_M) / BAYS)


class Levels(Ground):
    """The floors' Godot heights: the entrance on the landing's bare earth (campus.suzzallo_step_levels) and the Reading
    Room at true height over it."""

    def __init__(self, f, k, L):
        super().__init__(f, k)
        P = Patch(PATCH, pad=5)
        self.steps = campus.suzzallo_step_levels(P)
        p, q = (np.array(v, float) for v in campus.SUZZALLO_FRONT)
        en = p + np.outer(np.linspace(1, L - 1, 30), (q - p) / L)       # as campus.suzzallo_west finds the front's ground
        self.g = float(np.median(P.sample(P.dem, en[:, 0], en[:, 1])))
        self.z_floor = self.g + STRING_M
        self.rise = self.z_floor - self.steps["z_top"]
        self.y_land = float(engine_y(self.steps["z_top"], k))
        self.y0 = self.y_land + 0.1
        self.y3 = self.y0 + self.rise


class Plan:
    """Where everything goes, in the block frame."""

    def __init__(self, f, lv, L, outline_en):
        self.f, self.lv, self.L = f, lv, L
        self.b_in, self.b_out = portal_b(L, ENTRY_BAY), portal_b(L, EXIT_BAY)
        ring = np.asarray(outline_en.exterior.coords)
        a, b = f.ab_en(ring[:, 0], ring[:, 1])
        self.outline = Polygon(np.column_stack([a, b])).buffer(0)
        inset = self.outline.buffer(-SHELL_INSET, join_style=2)
        self.ridge = ridge_a(f)
        self.a_mid = max(self.ridge, COURT_A + ROOM_W / 2)     # A grows west
        self.a_w, self.a_e = self.a_mid + ROOM_W / 2, self.a_mid - ROOM_W / 2
        cross = inset.intersection(LineString([(self.a_mid, -200.0), (self.a_mid, 200.0)]))
        self.b_n = float(max(c[1] for g in getattr(cross, "geoms", [cross]) for c in g.coords))
        self.b_s = self.b_n - ROOM_L
        # Each end follows the shell where it cuts the corners (the oriel to the north, the angled corner to the south).
        self.room = box(self.a_e, self.b_s, self.a_w, self.b_n).intersection(inset)
        assert self.room.geom_type == "Polygon" and inset.contains(Point(self.a_mid, self.b_s + 0.5)), "the room is outside the shell"
        # Lanes down each side, a U-turn at each end round the tables between them, as far out as it fits.
        self.lane_w = self.a_w - LANE_GAP - HALF
        self.lane_e = self.a_e + LANE_GAP + HALF
        self.r = (self.lane_w - self.lane_e) / 2
        ro = self.r + HALF + LANE_GAP - 0.01               # the turn's outer edge and its gap, which just fit across

        def fit(bc, way):
            half = box(self.a_mid - ro, bc, self.a_mid + ro, bc + ro) if way > 0 else box(self.a_mid - ro, bc - ro, self.a_mid + ro, bc)
            return self.room.buffer(1e-3).contains(Point(self.a_mid, bc).buffer(ro, 64).intersection(half))
        self.bc_n, self.bc_s = self.b_n, self.b_s
        while not fit(self.bc_n, 1):
            self.bc_n -= 0.1
            assert self.bc_n > self.b_s + ROOM_L / 2, "no room for the turn at the north end"
        while not fit(self.bc_s, -1):
            self.bc_s += 0.1
            assert self.bc_s < self.b_n - ROOM_L / 2, "no room for the turn at the south end"
        # The car, at the end of the entrance and in the east lane at the top.
        self.car = (self.lane_e - HALF, self.lane_e + HALF, self.b_in - VEST_HALF, self.b_in + VEST_HALF)
        # The turn out through the stair door ends inside the room, so the way out crosses the wall square: its centre is
        # the door's north jamb.
        self.stair_r = self.lane_e - self.a_e - 0.05
        assert STAIR_B - HALF > self.car[3] + 1.0 and STAIR_B + self.stair_r < self.bc_n - 3.0
        self.stair_gap = (STAIR_B - HALF, STAIR_B + HALF)


def ridge(f):
    """The lidar's ridge over the west wing: the median A and height of the highest DSM cell across it, every 2 m along it."""
    import rasterio
    src = rasterio.open(OUT / "dsm_1m.tif")
    ts = np.arange(-30.0, 0.5, 0.5)
    at, top = [], []
    for b in np.arange(-36.0, 32.0, 2.0):
        e, n = f.en(ts, np.full(len(ts), b))
        z = np.array([v[0] for v in src.sample(list(zip(e, n)))])
        at.append(ts[int(np.argmax(z))])
        top.append(float(z.max()))
    return float(np.median(at)), float(np.median(top))


def ridge_a(f):
    return ridge(f)[0]


def ridge_z(pl):
    return ridge(pl.f)[1]


def door_boxes(pl):
    """Each door's prism in the block frame: wall A and half its thickness, B range, y range."""
    y0 = pl.lv.y0
    return {"door_south": (0.0, 0.4, pl.b_in - DOOR_W / 2, pl.b_in + DOOR_W / 2, y0 - 0.6, y0 + DOOR_H),
            "door_middle": (0.0, 0.4, pl.b_out - DOOR_W / 2, pl.b_out + DOOR_W / 2, y0 - 0.6, y0 + DOOR_H)}


def site(k):
    """The block frame, the levels and the plan, from the shell's outline in buildings.gpkg."""
    import geopandas as gpd
    f, L = frame()
    b = gpd.read_file(OUT / "buildings.gpkg", bbox=PATCH).reset_index(drop=True)
    area = unary_union([g.buffer(0) for g in b[campus.select(b, campus.BUILDINGS[SHELL])].geometry]).buffer(0)
    area = max(campus.polys(area), key=lambda p: p.area) if area.geom_type != "Polygon" else area
    lv = Levels(f, k, L)
    return Plan(f, lv, L, area.simplify(0.15))


def corbel_y(S, pl):
    """The engine height of the underside of the figure's corbel over a portal (campus.figure at the front's ground
    + 4.2 m, its corbel 0.35 m deep), which a door must stay under."""
    e, n = pl.f.en(0.0, pl.b_in)
    return float(S.y(e, n, pl.lv.g + 4.2 - 0.35))


def cut_doors(mesh, k, S=None):
    """The shell with its two doors cut out, and the panes: {node: mesh part}."""
    pl = site(k)
    if S is not None:
        assert pl.lv.y0 + DOOR_H < corbel_y(S, pl) - 0.1, "a door would cut the figure over its portal"
    panes = {}
    for name, bx in door_boxes(pl).items():
        kept, pane = cut(mesh, pl.f, bx)
        mesh = merge([kept])
        panes[name] = pane
    return mesh, panes


# ------------------------------------------------------------ mesh pieces ----

def flat_poly(f, poly, y, rgb, up=True):
    """A level polygon (block plan) at y, facing up or down."""
    T = triangulate(poly)
    if not len(T):
        return None
    V = f.xyz(T[..., 0].ravel(), T[..., 1].ravel(), np.full(T.shape[0] * 3, y))
    F = oriented(V, np.arange(len(V)).reshape(-1, 3), f.vec([0.0], [0.0], [1.0 if up else -1.0])[0])
    return V, F, np.tile(np.asarray(rgb, float), (len(V), 1))


def span(pl, a):
    """The B the room's wall at A = a runs over."""
    a_in = a - 0.01 if a > pl.a_mid else a + 0.01
    seg = pl.room.intersection(LineString([(a_in, -200.0), (a_in, 200.0)]))
    bs = [c[1] for g in getattr(seg, "geoms", [seg]) for c in g.coords]
    return min(bs), max(bs)


def vault_y(pl, a, b=None):
    """The vault's height at (A, B): a pointed vault, springing at the walls with vertical tangents and meeting at the crown,
    hipped down to its springing over its last HIP_M at the south end, where the shell's roof comes down to the south
    wing's."""
    y_s = pl.lv.y3 + ROOM_H - VAULT_RISE
    u = np.clip(np.abs(np.asarray(a, float) - pl.a_mid) / (ROOM_W / 2), 0.0, 1.0)
    hip = 1.0 if b is None else np.clip((np.asarray(b, float) - pl.b_s) / HIP_M, 0.0, 1.0)
    return y_s + VAULT_RISE * np.sqrt(1.0 - u) * hip


def vault(pl, rgb):
    """The vault over the room's plan, in strips along B narrow enough across A to be flat, cut in metre rows in the hip."""
    f = pl.f
    u = 1 - (np.arange(13) / 12) ** 2                   # closer together at the walls, where the vault is steep
    edges = np.unique(np.round(np.r_[pl.a_mid - ROOM_W / 2 * u, pl.a_mid + ROOM_W / 2 * u], 4))
    rows = np.r_[pl.b_s - 1.0, pl.b_s + np.arange(1.0, HIP_M + 0.5, 1.0), pl.b_n + 1.0]
    parts = []
    for a0, a1 in zip(edges[:-1], edges[1:]):
        for b0, b1 in zip(rows[:-1], rows[1:]):
            piece = pl.room.intersection(box(a0, b0, a1, b1))
            for g in getattr(piece, "geoms", [piece]):
                if g.geom_type != "Polygon" or g.area < 1e-4:
                    continue
                T = triangulate(g)
                A, B = T[..., 0].ravel(), T[..., 1].ravel()
                ya, yb = vault_y(pl, a0, B), vault_y(pl, a1, B)
                Y = ya + (yb - ya) * (A - a0) / (a1 - a0)
                V = f.xyz(A, B, Y)
                F = oriented(V, np.arange(len(V)).reshape(-1, 3), f.vec([0.0], [0.0], [-1.0])[0])
                parts.append((V, F, np.tile(np.asarray(rgb, float), (len(V), 1))))
    return parts


def ring_walls(pl, poly, y_lo, top, rgb, gaps=()):
    """Walls round a polygon's edges, facing in, from y_lo up to top(A, B) along each edge (split every metre so a wall's top
    follows the vault). gaps: [(a, b0, b1, height)], an opening from the floor in the wall along B at A = a."""
    f = pl.f
    ring = np.asarray(poly.exterior.coords)
    if not Polygon(ring).exterior.is_ccw:
        ring = ring[::-1]
    P, want = [], []
    for p0, p1 in zip(ring[:-1], ring[1:]):
        ln = float(np.hypot(*(p1 - p0)))
        if ln < 1e-6:
            continue
        t = (p1 - p0) / ln
        inward = np.array([-t[1], t[0]])                 # left of travel round an anticlockwise ring
        cuts = []
        for a, b0, b1, h in gaps:
            if abs(p0[0] - a) < 1e-6 and abs(p1[0] - a) < 1e-6:
                u = sorted(((b0 - p0[1]) / t[1], (b1 - p0[1]) / t[1]))
                cuts.append((u[0], u[1], h))
        us = np.unique(np.r_[np.linspace(0, ln, max(2, int(ln) + 1)), [c for u0, u1, _ in cuts for c in (u0, u1) if 0 < c < ln]])
        for u0, u1 in zip(us[:-1], us[1:]):
            q0, q1 = p0 + t * u0, p0 + t * u1
            lo = y_lo
            for c0, c1, h in cuts:
                if c0 <= (u0 + u1) / 2 <= c1:
                    lo = y_lo + DECK + h
            t0, t1 = float(top(*q0)), float(top(*q1))
            if t0 <= lo and t1 <= lo:
                continue
            P.append([(*q0, lo), (*q1, lo), (*q1, max(t1, lo)), (*q0, max(t0, lo))])
            want.append((*inward, 0.0))
    return quads(f, P, want, rgb)


def window(pl, b, y0, rgb, lead):
    """A tall pointed window of leaded glass on the west wall at B b, from y0 up GLASS_M, 3.3 m wide (the facade's)."""
    f = pl.f
    a = pl.a_w - 0.04
    w = 3.3
    out = []
    pts = [(b - w / 2, y0), (b + w / 2, y0), (b + w / 2, y0 + GLASS_M - w / 2), (b, y0 + GLASS_M), (b - w / 2, y0 + GLASS_M - w / 2)]
    tri = [[pts[0], pts[i], pts[i + 1]] for i in range(1, len(pts) - 1)]
    P = [[(a, q[0], q[1]) for q in t] + [(a, t[2][0], t[2][1])] for t in tri]
    out.append(quads(f, P, (-1, 0, 0), rgb))
    bars = []
    for h in np.arange(y0 + 1.2, y0 + GLASS_M - w / 2, 1.2):          # the leading
        bars.append([(a - 0.01, b - w / 2, h), (a - 0.01, b + w / 2, h), (a - 0.01, b + w / 2, h + 0.06), (a - 0.01, b - w / 2, h + 0.06)])
    bars.append([(a - 0.01, b - 0.04, y0), (a - 0.01, b + 0.04, y0), (a - 0.01, b + 0.04, y0 + GLASS_M), (a - 0.01, b - 0.04, y0 + GLASS_M)])
    out.append(quads(f, bars, (-1, 0, 0), lead))
    return out


def block(f, a0, a1, b0, b1, y0, y1, rgb, bottom=False):
    """A box seen from outside: its top and four sides (and its bottom)."""
    P = [flat_quad_up(a0, a1, b0, b1, y1)]
    want = [(0, 0, 1)]
    P += [[(a0, b0, y0), (a0, b1, y0), (a0, b1, y1), (a0, b0, y1)], [(a1, b0, y0), (a1, b1, y0), (a1, b1, y1), (a1, b0, y1)],
          [(a0, b0, y0), (a1, b0, y0), (a1, b0, y1), (a0, b0, y1)], [(a0, b1, y0), (a1, b1, y0), (a1, b1, y1), (a0, b1, y1)]]
    want += [(-1, 0, 0), (1, 0, 0), (0, -1, 0), (0, 1, 0)]
    if bottom:
        P.append(flat_quad_up(a0, a1, b0, b1, y0))
        want.append((0, 0, -1))
    return quads(f, P, want, rgb)


def flat_quad_up(a0, a1, b0, b1, y):
    return [(a0, b0, y), (a1, b0, y), (a1, b1, y), (a0, b1, y)]


# ---------------------------------------------------------------- the line ----

def line_plan(pl):
    """The run's plan and heights, (A, B, y) on the floor, and where its marks fall: in by the south portal, up in the
    car, down the east lane and back up the west one the room's length, round the north end and out of the stair door,
    round the stair hall, down the ramp under the room and out of the middle portal, down the chute to the square."""
    lv, r = pl.lv, pl.r
    y0, y3 = lv.y0, lv.y3
    pts, marks = [], {}

    def add(q, y):
        for a, b in q:
            pts.append((float(a), float(b), float(y)))
    add([(START_A, pl.b_in), (1.0, pl.b_in)], lv.y_land)
    add([(-0.1, pl.b_in)] + [(a, pl.b_in) for a in np.arange(-3.0, pl.lane_e + 1.0, -3.0)] + [(pl.lane_e, pl.b_in)], y0)
    marks["lift"] = len(pts) - 1
    add([(pl.lane_e, pl.b_in)] + [(pl.lane_e, b) for b in np.arange(pl.b_in - 3.0, pl.bc_s, -3.0)], y3)
    add(arc((pl.a_mid, pl.bc_s), r, 180, 360, n=16), y3)
    marks["room_south"] = len(pts) - 9
    add([(pl.lane_w, b) for b in np.arange(pl.bc_s + 3.0, pl.bc_n, 3.0)], y3)
    add(arc((pl.a_mid, pl.bc_n), r, 0, 180, n=16), y3)
    marks["room_north"] = len(pts) - 9
    sr = pl.stair_r
    add([(pl.lane_e, b) for b in np.arange(pl.bc_n - 3.0, STAIR_B + sr, -3.0)], y3)
    add(arc((pl.lane_e - sr, STAIR_B + sr), sr, 0, -90, n=8), y3)
    add([(pl.a_e, STAIR_B)], y3)                        # through the room's east wall, square
    marks["stair"] = len(pts) - 1
    a_t, R = TOP_A, TURN_R
    add([(a, STAIR_B) for a in np.arange(pl.a_e - 2.0, a_t, -2.0)], y3)
    add(arc((a_t, STAIR_B - R), R, 90, 180, n=8), y3)
    add(arc((a_t, R), R, 180, 270, n=8)[0 if STAIR_B - 2 * R > 1e-6 else 1:], y3)
    ramp_from = len(pts) - 1
    y_at, th = crest_and_sag(-1.0 - a_t, y3, y0, *RAMP_R)
    for a in np.r_[np.arange(a_t + 0.5, -1.0, 0.5), -1.0]:
        pts.append((float(a), pl.b_out, float(y_at(a - a_t))))
    add([(-0.1, pl.b_out)], y0)
    marks["door_out"] = len(pts) - 1
    chute, chute_deg = chute_profile(pl)
    pts += [tuple(q) for q in chute[1:]]
    a_end = float(chute[-1, 0])
    for a in np.r_[np.arange(a_end + 1.0, FINISH_A, 1.0), FINISH_A]:
        pts.append((float(a), pl.b_out, float(lv.ground(a, pl.b_out)[0])))
    return np.array(pts), marks, ramp_from, math.degrees(th), chute_deg


def chute_profile(pl):
    """Snow from the middle portal over the landing and down the steps to the square: flat to the top step's edge, then an
    arc of CHUTE_R over, a straight pitch and an arc out onto the square at CHUTE_END_A. (A, B, y), and its pitch."""
    lv, st = pl.lv, pl.lv.steps
    edge_a = st["land"] + st["run"]                     # the top step's front (campus.suzzallo_steps)
    bottom = float(lv.ground(CHUTE_END_A, pl.b_out)[0]) + 0.01
    y_at, th = crest_and_sag(CHUTE_END_A - edge_a, lv.y0, bottom, *CHUTE_R)
    out = [(-0.1, pl.b_out, lv.y0)] + [(a, pl.b_out, lv.y0) for a in np.arange(0.5, edge_a, 0.5)]
    out += [(a, pl.b_out, y_at(a - edge_a)) for a in np.r_[np.arange(edge_a, CHUTE_END_A, 0.5), CHUTE_END_A]]
    out = np.array(out)
    k = lv.k
    for i in range(st["risers"]):                       # every nosing stays under it
        t_front = st["foot"] - i * st["run"]
        nose = engine_y(st["z_bot"] + (i + 1) * (st["z_top"] - st["z_bot"]) / st["risers"], k)
        assert np.interp(t_front, out[:, 0], out[:, 2]) > nose + 0.05, f"the chute meets step {i}"
    return out, math.degrees(th)


# ------------------------------------------------------------------ build ----

def build(k, panes, S=None):
    """The inside's glb and Suzzallo's entry in game/secrets.json. Returns the manifest's note on it."""
    pl = site(k)
    f, lv = pl.f, pl.lv
    y0, y3 = lv.y0, lv.y3
    solid, seen, outside, car = [], [], [], []

    # The entrance from the south portal to the car, and the car's shaft up to the room.
    a0_car, a1_car, b0_car, b1_car = pl.car
    solid += room(f, a1_car, -0.1, b0_car, b1_car, y0, y0 + LIFT_H, STONE, LIMESTONE, CEILING,
                  gaps={"a1": [(pl.b_in - DOOR_W / 2, pl.b_in + DOOR_W / 2, DOOR_H)]}, skip=("a0",))
    top = y3 + LIFT_H
    solid.append(face(f, a0_car, a1_car, b0_car, b1_car, y0, CAR_FLOOR))
    solid.append(panel(f, "a", a0_car, b0_car, b1_car, y0, top, 1, CAR))
    solid.append(panel(f, "a", a1_car, b0_car, b1_car, y0 + LIFT_H, top, -1, CAR))
    solid.append(panel(f, "b", b1_car, a0_car, a1_car, y0, top, -1, CAR))
    solid.append(panel(f, "b", b0_car, a0_car, a1_car, y0, y3, 1, CAR))
    solid.append(face(f, a0_car, a1_car, b0_car, b1_car, top, CAR, up=False))
    car += room(f, a0_car + 0.05, a1_car - 0.05, b0_car + 0.05, b1_car - 0.05, y0 + 0.03, y0 + LIFT_H - 0.1,
                CAR, CAR_FLOOR, CAR, skip=("a1", "b0"))
    outside.append(ribbon(f, np.array([(1.0, pl.b_in, lv.y_land + 0.01), (-0.1, pl.b_in, y0)]), 2.2, SNOW))

    # The Reading Room: floor, walls to the springing and the vault over them.
    solid.append(flat_poly(f, pl.room, y3, ROOM_FLOOR))
    solid.append(ring_walls(pl, pl.room, y3 - DECK, lambda a, b: vault_y(pl, a, b), STONE, gaps=[(pl.a_e, *pl.stair_gap, CLEAR)]))
    solid += vault(pl, TIMBER)

    # What is only seen: bookcases with their friezes, the windows, the vault's ribs, the tables' lamps, the globes.
    y_win = y3 + 3.0
    shelves = dict(shelf_rgb=OAK, books=BOOKS, top=2.45, frieze=(0.45, FRIEZE), seed=1926)
    n_cases = 0
    w_lo, w_hi = span(pl, pl.a_w)
    e_lo, e_hi = span(pl, pl.a_e)
    wall_w = np.array([(pl.a_w, w_lo + 0.3, y3), (pl.a_w, w_hi - 0.3, y3)])
    parts, n = bookcases(f, wall_w, -0.001, wall_w[:, 2], **shelves)
    seen += parts
    n_cases += n
    for b0, b1 in ((e_lo + 0.3, b0_car - 0.2), (b1_car + 0.2, pl.stair_gap[0] - 0.2), (pl.stair_gap[1] + 0.2, e_hi - 0.3)):
        if b1 - b0 > 2.0:
            wall_e = np.array([(pl.a_e, b1, y3), (pl.a_e, b0, y3)])
            parts, n = bookcases(f, wall_e, -0.001, wall_e[:, 2], **shelves)
            seen += parts
            n_cases += n
    bays = [b for b in (portal_b(pl.L, i) for i in range(BAYS)) if w_lo + 2.0 < b < w_hi - 2.0]
    for b in bays:
        seen += window(pl, b, y_win, GLASS, LEAD)
    for b in np.arange(pl.b_s + 2.7, pl.b_n - 2.0, (pl.L - 2 * ARCADE_M) / BAYS):          # transverse ribs
        piece = pl.room.intersection(box(pl.a_e, b - 0.15, pl.a_w, b + 0.15))
        if piece.area < 1e-3 or piece.geom_type != "Polygon":
            continue
        a_s = np.linspace(piece.bounds[0] + 0.05, piece.bounds[2] - 0.05, 25)       # the room's width there
        P = [[(a_s[i], b - 0.15, vault_y(pl, a_s[i], b) - 0.03), (a_s[i + 1], b - 0.15, vault_y(pl, a_s[i + 1], b) - 0.03),
              (a_s[i + 1], b + 0.15, vault_y(pl, a_s[i + 1], b) - 0.03), (a_s[i], b + 0.15, vault_y(pl, a_s[i], b) - 0.03)] for i in range(24)]
        seen.append(quads(f, P, (0, 0, -1), np.array([RIB if i % 6 else GILT for i in range(24)], float)))
    tables, table_b = 0, []
    t_a0, t_a1 = pl.lane_e + HALF + 0.25, pl.lane_w - HALF - 0.25
    for b in np.arange(pl.bc_s + pl.r - HALF + 2.0, pl.bc_n - pl.r + HALF - 2.0, 2.6):
        solid.append(block(f, t_a0, t_a1, b - 0.55, b + 0.55, y3, y3 + 0.76, TABLE))
        for a in (t_a0 + 0.6, t_a1 - 0.6):
            seen.append(block(f, a - 0.12, a + 0.12, b - 0.12, b + 0.12, y3 + 0.76, y3 + 1.1, SHADE))
        tables += 1
        table_b.append(float(b))
    globes = [(pl.a_mid, pl.b_n - 1.0), (pl.a_e + 1.6, pl.b_s + 1.6)]                     # out of the turns' way
    for a, b in globes:
        assert pl.room.buffer(-0.8).contains(Point(a, b))
        seen.append(block(f, a - 0.15, a + 0.15, b - 0.15, b + 0.15, y3, y3 + 0.7, OAK))
        seen.append(sphere(f, (a, b, y3 + 1.3), 0.6, GLOBE))
    for b in np.arange(pl.b_s + 6.0, pl.b_n - 4.0, 10.9):                                       # chandeliers
        seen.append(block(f, pl.a_mid - 0.5, pl.a_mid + 0.5, b - 0.5, b + 0.5, y3 + 8.6, y3 + 9.4, GILT, bottom=True))

    # The Grand Staircase's stand-in: out of the stair door, round the stair hall and down under the room to the middle
    # portal, as the real one runs between the room and the entrance (UW Libraries).
    line, marks, ramp_from, ramp_deg, chute_deg = line_plan(pl)
    j = marks["door_out"]
    hall = line[marks["stair"]:j + 1]                   # from the room's east wall to the middle portal
    under = np.array([pl.room.buffer(1.2).contains(Point(a, b)) and y < y3 - 0.5 for a, b, y in hall])   # the ramp, not leg 1
    ceil = np.minimum(hall[:, 2] + RAMP_H, y3 + CLEAR)
    ceil = np.where(under, np.minimum(ceil, y3 - DECK - 0.05), ceil)
    headroom = float((ceil - hall[:, 2]).min())
    assert headroom > 3.0, f"the ramp's headroom under the room is {headroom:.2f} m"
    solid.append(ribbon(f, hall, HALF, TRAVERTINE))
    solid.append(ribbon(f, hall, HALF, CEILING, up=False, y_off=ceil - hall[:, 2]))
    solid.append(along_wall(f, hall, HALF, hall[:, 2] - DECK, ceil, LIMESTONE))
    solid.append(along_wall(f, hall, -HALF, hall[:, 2] - DECK, ceil, LIMESTONE))
    c_end = ceil[-1]                                    # the inside of the front round the middle portal
    for b0, b1, lo in ((pl.b_out - HALF, pl.b_out - DOOR_W / 2, y0), (pl.b_out + DOOR_W / 2, pl.b_out + HALF, y0),
                       (pl.b_out - DOOR_W / 2, pl.b_out + DOOR_W / 2, y0 + DOOR_H)):
        solid.append(panel(f, "a", -0.1, b0, b1, lo, c_end, -1, LIMESTONE))
    # The chute down the steps, with its sides down into them.
    chute = line[j:]
    chute = chute[chute[:, 0] <= CHUTE_END_A + 1e-6]
    outside.append(ribbon(f, chute, HALF, SNOW))
    base = np.full(len(chute), engine_y(lv.steps["z_min"], k) - 1.0)
    for side in (-HALF, HALF):                          # facing out, away from the line
        e_ = secretkit.edge(chute, side)
        P = [[(*e_[i], base[i]), (*e_[i + 1], base[i + 1]), (*e_[i + 1], chute[i + 1, 2]), (*e_[i], chute[i, 2])] for i in range(len(chute) - 1)]
        outside.append(quads(f, P, (0, np.sign(side), 0), SNOW))

    meshes = {"suzzallo_interior-col": merge(solid), "suzzallo_details": merge(seen), "lift_car": merge(car),
              "outside_suzzallo-col": merge(outside)}
    for name, pane in panes.items():
        meshes[name] = merge([pane]) if pane is not None else None
    export_glb(meshes, ASSETS / "suzzallo_interior.glb")

    # The line, each point LINE_OVER_M over its floor (pipeline/51_runs.py).
    xyz = f.xyz(line[:, 0], line[:, 1], line[:, 2] + LINE_OVER_M)
    s_line = np.r_[0.0, np.cumsum(np.hypot(*np.diff(xyz[:, [0, 2]], axis=0).T))]

    def g(a, b, y):
        return [round(float(v), 3) for v in f.xyz([a], [b], [y])[0]]

    def v3(da, db):
        return [round(float(v), 4) for v in f.vec([da], [db], [0.0])[0]]
    b_mid = (pl.b_s + pl.b_n) / 2
    gaps_b = [(p + q) / 2 for p, q in zip(table_b[:-1], table_b[1:]) if not b0_car - 1.0 < (p + q) / 2 < b1_car + 1.0]
    b_probe = min(gaps_b, key=lambda v: abs(v - b_mid))  # between two tables, near the middle
    lamps = [g(pl.a_mid, b + 5.0, y3 + 8.0) for b in np.arange(pl.b_s + 6.0, pl.b_n - 4.0, 10.9)]
    lamps += [g(-8.0, pl.b_in, y0 + 3.0), g(a1_car - 2.0, pl.b_in, y0 + 3.0), g(-30.0, STAIR_B, y3 + 3.0),
              g(TOP_A - TURN_R, STAIR_B / 2, y3 + 3.0), g(-30.0, pl.b_out, y3 - 1.0), g(-12.0, pl.b_out, y0 + 2.5)]
    lowered = [[x, z, round(y0 - 0.1, 3)] for x, z in secretkit.cells_over(f, [
        (a1_car - 0.1, 0.6, b0_car, b1_car),             # the entrance and the car's floor
        (a0_car, a1_car, b0_car, b1_car),
        (-14.0, 0.6, pl.b_out - HALF, pl.b_out + HALF),   # the ramp's foot, within a metre of the floor
    ])]
    figures = [
        {"what": "The Reading Room's length, m", "true": round(ROOM_L, 2), "source": "UW Libraries, Suzzallo and Allen Libraries History: 250 feet"},
        {"what": "The Reading Room's width, m", "true": round(ROOM_W, 2), "source": "UW Libraries: 52 feet"},
        {"what": "The Reading Room's height, m", "true": round(ROOM_H, 2), "source": "UW Libraries: 65 feet"},
        {"what": "The Reading Room's floor over the entrance, m", "true": round(lv.rise, 2),
         "source": "the facade: its string course 8.6 m over the front's ground (campus.py, photographs), less the landing"},
        {"what": "The stair's drop, the third floor to the first, m", "true": round(lv.rise, 2),
         "source": "UW Libraries: the Grand Staircase leads from the first to the third floors; the floor's height as above"},
    ]
    entry = {
        "id": "suzzallo",
        "name": "Suzzallo Library",
        "glb": GLB,
        "run": "Suzzallo Library: the Reading Room",
        "doors": [{"node": "door_south", "at": g(0.0, pl.b_in, y0 + 1.0), "find": g(-2.8, pl.b_in, y0 + 0.5)},
                  {"node": "door_middle", "at": g(0.0, pl.b_out, y0 + 1.0), "find": g(-2.8, pl.b_out, y0 + 0.5)}],
        "sign": {"at": g(1.1, pl.b_in, y0 + DOOR_H + 0.3), "facing": v3(1.0, 0.0)},
        "lift": {"node": "lift_car", "at": g(pl.lane_e, pl.b_in, y0), "top": g(pl.lane_e, pl.b_in, y3), "exit": v3(0.0, -1.0),
                 "speed_ms": LIFT_MS},
        "holes": [],
        "lowered": lowered,
        "lamps": lamps,
        "line": [[round(float(v), 3) for v in q] for q in xyz],
        "s": {key: round(float(s_line[i]), 2) for key, i in marks.items()} | {"length": round(float(s_line[-1]), 2)},
        "levels": {"entrance_y": round(y0, 3), "room_y": round(y3, 3), "landing_y": round(lv.y_land, 3),
                   "crown_y": round(y3 + ROOM_H, 3), "finish_y": round(float(line[-1, 2]), 3),
                   # The stretch, in life: the floor's true height and the lidar's ridge over the room's middle.
                   "floor_z": round(lv.z_floor, 2), "ridge_z": round(ridge_z(pl), 2), "shell_scale": round(float(S.s), 4) if S is not None else None},
        "probes": {"room": g(pl.a_mid, b_probe, y3 + 1.5), "a": v3(1.0, 0.0), "b": v3(0.0, 1.0),
                   "entrance": g(-8.0, pl.b_in, y0 + 1.0),
                   "ramp": [g(TOP_A + 0.3, pl.b_out, y3 + 1.0), g(-0.6, pl.b_out, y0 + 1.0)],
                   # The ground just outside the doors, which keeps its terrain under the landing.
                   "outside": [g(a, b, 0.0) for a in (1.2, 2.4) for b in np.arange(-8.0, 9.0, 2.0)],
                   # Rides straight at a wall: where from, which way (Godot), and how far off it stands.
                   "walls": [{"what": what, "at": g(a, b, y), "to": v3(da, db), "m": round(m_, 3)}
                             for what, a, b, y, da, db, m_ in (
                                 ("the Reading Room's west wall", pl.a_w - 4.0, 6.0, y3 + 0.2, 1.0, 0.0, 4.0),
                                 ("the Reading Room's east wall", pl.a_e + 4.0, 5.0, y3 + 0.2, -1.0, 0.0, 4.0),
                                 ("the stair hall's wall", -32.0, STAIR_B, y3 + 0.2, 0.0, 1.0, HALF),
                                 ("the entrance's wall", -8.0, pl.b_in, y0 + 0.2, 0.0, -1.0, VEST_HALF),
                             )]},
        "figures": figures,
    }
    secretkit.write_building(entry)
    faces = {k_: int(len(m.faces)) for k_, m in meshes.items() if m is not None}
    note = {
        "glb": GLB, "faces": faces, "bookcases": n_cases, "tables": tables, "windows": len(bays),
        "room_m": [round(pl.b_n - pl.b_s, 2), round(ROOM_W, 2), round(ROOM_H, 2)], "room_a": round(pl.a_mid, 2), "ridge_a": pl.ridge,
        "room_b": [round(pl.b_s, 2), round(pl.b_n, 2)], "rise_m": round(lv.rise, 2), "entrance_y": round(y0, 2),
        "room_y": round(y3, 2), "ramp_deg": round(ramp_deg, 1), "chute_deg": round(chute_deg, 1),
        "ramp_headroom_m": round(headroom, 2), "line_m": round(float(s_line[-1]), 1), "lowered": len(lowered),
    }
    if S is not None:
        e, n = f.en(pl.a_mid, b_mid)
        note["shell_scale"] = round(float(S.s), 4)
        note["attic_m"] = round(float(S.y(e, n, S.top)) - (y3 + ROOM_H), 1)
    return note


# ------------------------------------------------------------------ checks ----

def verify():
    """Every vertex of the inside lies inside the shell (secretkit.inside_shell; the chute and the step outside aside), and
    the shell with its doors cut still passes 64_verify_models' ray check. Exits 1 if not."""
    m = json.loads((ROOT / "game" / "manifest.json").read_text())
    pl = site(m["exaggeration"])
    boxes = list(door_boxes(pl).values())
    ok = secretkit.inside_shell(ASSETS / f"{SHELL}.glb", ASSETS / "suzzallo_interior.glb", pl.f, boxes, [1] * len(boxes),
                                skip=("door_", "outside_"))
    return ok and secretkit.shell_rays(SHELL, m)


def main():
    """Rebuild Suzzallo's shell, doors cut, and its inside alone on a built map. The manifest stays as it is."""
    import time

    import geopandas as gpd
    t0 = time.time()
    m = json.loads((ROOT / "game" / "manifest.json").read_text())
    b = gpd.read_file(OUT / "buildings.gpkg", bbox=PATCH).reset_index(drop=True)
    mesh, S, _ = campus.building(SHELL, campus.BUILDINGS[SHELL], b, m["exaggeration"], m["tower_scale"])
    mesh, panes = cut_doors(mesh, m["exaggeration"], S)
    export_glb({f"{SHELL}-col": mesh}, ASSETS / f"{SHELL}.glb")
    note = build(m["exaggeration"], panes, S)
    print(json.dumps(note, indent=1))
    print(f"Suzzallo rebuilt in {time.time() - t0:.1f}s")


if __name__ == "__main__":
    if "--verify" in sys.argv:
        sys.exit(0 if verify() else 1)
    main()
