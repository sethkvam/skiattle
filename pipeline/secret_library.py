"""The Seattle Central Library's inside: its two doors, the elevator and the Books Spiral (task E1).

Called from downtown.central_library, which cuts the doors out of the shell with cut_doors() and then
writes the rest with build(). `python secret_library.py` rebuilds this one model on a built map
(`make library`). `python secret_library.py --verify` checks that the inside stays inside the shell and that
the shell, doors cut, still passes 64_verify_models' ray check.

Everything is laid out in downtown's block frame: A toward 4th Avenue, B toward Spring Street, heights in
Godot metres. (A, y, B) has the handedness of Godot's (x, y, z). Unlike the shell, the inside does not go
through lidarkit.mapping: on a site this steep that mapping tilts a true-level floor by 11.3 degrees, the
ground plane's slope times (3 - s). Its floors are level, at true height from each other, inside a shell
1.83 times as tall.

Figures and where they come from:
  Level 3 (the Living Room, 5th Ave door)  58.3 m NAVD88, full-density returns (downtown.LIB_SIDES)
  Living Room height    "reaches 50 feet in height", The Seattle Public Library, Central Library Architecture
                        (https://www.spl.org/hours-and-locations/central-library/central-library-highlights/central-library-architecture)
  Spiral's foot         74.5 m, where the 5th Avenue skirt meets the spiral's face (downtown.LIB_SIDES); Level 3
                        plus 50 feet is 73.54 m, and the rest is the Spiral's floor over the room's ceiling
  Spiral's head         86.5 m, where the sloped roofs over the Reading Room start: 86 m on 4th Ave, 87 m on
                        Spring St (downtown.LIB_SIDES). Nothing published gives a floor-to-floor height, and
                        the lidar sees no floor inside, so 12.0 m over four levels, 3.0 m a level, is a
                        reading of the shell and not a published figure.
  Four levels           6 to 9, "connected by a gently sloping spiral walkway", SPL, Central Library Audio Tour
                        (https://www.spl.org/Seattle-Public-Library/documents/transcriptions/tours/Central-Library-Audio-Tour.pdf)
  Pitch                 "Aisles with a gradual slope of about 2 degrees connect the flat tiers of book stacks",
                        Seattle Times, Book Spiral
                        (https://special.seattletimes.com/o/news/local/library/architecture/bookspiral.html);
                        "a maximum slope of 2 degrees", Wikipedia, Seattle Central Library
  Length                "an 800m-long 'book spiral' on a four-storey ramp", Marcus Fairs, Icon
                        (https://www.iconeye.com/?p=2699)
  Plan                  "continuously around a square", M. Sullivan, Bluffton University
                        (https://homepages.bluffton.edu/~SULLIVANM/washington/seattle/library/mixing.html);
                        the ring fills the spiral's faces in downtown.LIB_SIDES
  Walkways              "shown in white on the black, rubber walkways", the SPL audio tour
  Doors, elevator       OSM entrance nodes 4361877548 (4th Ave) and 4361877546 (5th Ave), indoor elevator
                        node 4839184529; the 4th Avenue door stands in the street-level glass wall under
                        the cantilever, OSM's node being on the sidewalk 15.5 m out from that wall
  Ramp's colour         "bright chartreuse escalator", M. Sullivan (the page above)

The tower stretch. 4th Ave's door and 5th Ave's door are 9.8 m apart in true height and 29.1 m in the engine,
because the ground is tripled: that extra 19.3 m goes in the elevator's shaft, between Level 1 and Level 3.
Level 3 up to the Spiral's head keeps its true 28.2 m. The shell stands s = 1.83 times as tall over the same
ground, and the rest of that goes in the space above the Spiral, which nobody enters: Levels 10 and 11 are
not built.

Choices with no source, because a skier needs them. The aisle is 5.8 m wide (the autopilot keeps within
2.4 m of its line), its bookcases stand along it rather than in rows across it, and the doors are 5 m wide.
The real Level 6 goes on down by stairs and escalators; here a closed ramp goes from the Spiral's foot to
Level 3 and on out of the 5th Avenue door. The elevator's car is 6 x 5 m and rises at 5 m/s.
"""
import json
import math
import sys

import numpy as np
import rasterio

from config import ORIGIN_E, ORIGIN_N, OUT, ROOT, engine_y
from lidarkit import SNOW
from meshkit import export_glb, merge, oriented, triangulate

ASSETS = ROOT / "game" / "assets"
DATA = ROOT / "game" / "secrets.json"
GLB = "res://assets/central_library_interior.glb"
FT = 0.3048

# ---------------------------------------------------------------- figures ----
Z_L3 = 58.3
LIVING_ROOM_M = 50 * FT
Z_FOOT, Z_HEAD = 74.5, 86.5
LEVELS = 4
LEVEL_M = (Z_HEAD - Z_FOOT) / LEVELS
PITCH_DEG = 2.0
SPIRAL_M = 800.0
TOLERANCE = 0.05   # task E1's "within 5 %"

# ------------------------------------------------------------------- plan ----
DOOR_W, DOOR_H = 5.0, 3.3
DOOR_4TH = (22.5, 3.0)        # A: the street-level wall (downtown.LIB_SIDES); B: OSM node 4361877548
DOOR_5TH = (-35.5, -23.5)     # OSM node 4361877546
LIFT = (0.2, -10.5)           # OSM node 4839184529
LIFT_A = (-2.8, 3.2)
LIFT_B = (-13.0, -8.0)
LIFT_H = 3.6
LIFT_MS = 5.0
# The ring's centre line: it keeps the aisle and its walls inside the spiral's faces (A -27 to 34, B -20.5 to 34.5).
RING_A = (-23.7, 30.7)
RING_B = (-17.2, 31.2)
RING_R = 4.0
HALF = 2.9                    # half the aisle
WALL = 0.2                    # the outer wall's reach past it, for the check against the shell
DECK = 0.3                    # floor thickness
CLEAR = LEVEL_M - DECK        # aisle's headroom
START_A = 3.6                 # where the top tier starts, behind the elevator's door
FOOT_A = 18.0                 # where the last tier ends and the ramp down starts
LOBBY = dict(a0=LIFT_A[0], a1=18.0, b0=LIFT_B[1], b1=8.5, h=4.6)
HALL = dict(a0=-31.5, a1=-19.0, b0=-27.5, b1=8.0)
RAMP_H = 6.0                  # the ramp's headroom, which keeps it inside the Madison Street skirt lower down
RAMP_R = (14.0, 18.0)         # radii of the ramp's curve over at the top and out at the bottom (lip rule: autopilot.gd)
BAY_M = 3 * FT                # a bookcase's width
STREET_4TH_A = 48.0           # the run's start, in 4th Avenue's lanes (OSM centre line at A 51.5)
STREET_5TH_A = -50.0          # its end, in 5th Avenue's lanes (OSM centre line at A -45.5)

# ---------------------------------------------------------------- colours ----
WALKWAY = (38, 38, 40)
NUMBERS = (235, 235, 230)
SHELF = (128, 132, 136)
WALL_RGB = (196, 198, 196)
CHARTREUSE = (190, 214, 40)
LOBBY_FLOOR = (170, 132, 92)
HALL_FLOOR = (196, 190, 178)
HALL_WALL = (178, 186, 190)
CEILING = (222, 224, 222)
CAR = (232, 214, 48)
BOOKS = np.array([(120, 44, 40), (44, 66, 110), (58, 92, 66), (150, 118, 62), (92, 60, 96), (176, 170, 150), (60, 60, 64)])


class Frame:
    """Block frame (A, B, y) to Godot (x, y, z)."""

    def __init__(self, origin, ua, ub):
        self.o, self.ua, self.ub = np.asarray(origin, float), np.asarray(ua, float), np.asarray(ub, float)

    def en(self, a, b):
        return self.o[0] + np.asarray(a) * self.ua[0] + np.asarray(b) * self.ub[0], \
            self.o[1] + np.asarray(a) * self.ua[1] + np.asarray(b) * self.ub[1]

    def xyz(self, a, b, y):
        e, n = self.en(a, b)
        return np.column_stack([np.ravel(e) - ORIGIN_E, np.ravel(y), ORIGIN_N - np.ravel(n)])

    def ab(self, x, z):
        d = np.column_stack([np.asarray(x) + ORIGIN_E - self.o[0], ORIGIN_N - np.asarray(z) - self.o[1]])
        return d @ self.ua, d @ self.ub

    def vec(self, da, db, dy):
        e = np.asarray(da) * self.ua[0] + np.asarray(db) * self.ub[0]
        n = np.asarray(da) * self.ua[1] + np.asarray(db) * self.ub[1]
        return np.column_stack([np.ravel(e), np.ravel(dy), -np.ravel(n)])


class Levels:
    """The floors' Godot heights, from the bare earth at the doors (the terrain's own ground)."""

    def __init__(self, f, k):
        self.f, self.k = f, k
        self.src = rasterio.open(OUT / "dem_1m.tif")
        self.y1 = float(self.ground(*DOOR_4TH)[0]) + 0.1
        self.y3 = float(self.ground(*DOOR_5TH)[0]) + 0.15
        self.foot = self.y3 + (Z_FOOT - Z_L3)
        self.head = self.y3 + (Z_HEAD - Z_L3)

    def ground(self, a, b):
        """The engine's bare earth at block points, bilinear on the 1 m DEM."""
        e, n = self.f.en(np.atleast_1d(a), np.atleast_1d(b))
        col, row = ~self.src.transform * (e, n)
        col, row = np.asarray(col) - 0.5, np.asarray(row) - 0.5
        c0, r0 = np.floor(col).astype(int), np.floor(row).astype(int)
        win = rasterio.windows.Window(c0.min(), r0.min(), c0.max() - c0.min() + 2, r0.max() - r0.min() + 2)
        z = self.src.read(1, window=win, boundless=True)
        i, j = r0 - r0.min(), c0 - c0.min()
        fx, fy = col - c0, row - r0
        h = z[i, j] * (1 - fx) * (1 - fy) + z[i, j + 1] * fx * (1 - fy) + z[i + 1, j] * (1 - fx) * fy + z[i + 1, j + 1] * fx * fy
        return engine_y(h, self.k)


# ------------------------------------------------------------ mesh helpers ----

def quads(f, P, want, rgb):
    """Quads P (m, 4, 3) of (A, B, y) corners, facing the (A, B, y) directions want, as one mesh part."""
    P, want = np.asarray(P, float), np.asarray(want, float)
    m = len(P)
    if want.ndim == 1:
        want = np.tile(want, (m, 1))
    V = f.xyz(P[..., 0], P[..., 1], P[..., 2])
    idx = np.arange(m)[:, None] * 4
    F = np.vstack([np.hstack([idx, idx + 1, idx + 2]), np.hstack([idx, idx + 2, idx + 3])])
    w = f.vec(want[:, 0], want[:, 1], want[:, 2])
    F = oriented(V, F, np.vstack([w, w]))
    rgb = np.asarray(rgb, float)
    C = np.repeat(rgb, 4, axis=0) if rgb.ndim == 2 else np.tile(rgb, (len(V), 1))
    return V, F, C


def flat_quad(a0, a1, b0, b1, y):
    return [(a0, b0, y), (a1, b0, y), (a1, b1, y), (a0, b1, y)]


def face(f, a0, a1, b0, b1, y, rgb, up=True):
    """A level rectangle facing up or down."""
    return quads(f, [flat_quad(a0, a1, b0, b1, y)], (0, 0, 1 if up else -1), rgb)


def panel(f, axis, c, u0, u1, y0, y1, sign, rgb):
    """A vertical rectangle at A = c (axis "a") or B = c (axis "b"), facing along that axis by sign."""
    if axis == "a":
        P = [(c, u0, y0), (c, u1, y0), (c, u1, y1), (c, u0, y1)]
        want = (sign, 0, 0)
    else:
        P = [(u0, c, y0), (u1, c, y0), (u1, c, y1), (u0, c, y1)]
        want = (0, sign, 0)
    return quads(f, [P], want, rgb)


def room(f, a0, a1, b0, b1, y0, y1, wall, floor=None, ceiling=None, gaps=None, skip=()):
    """A box seen from inside. gaps: {"a0"|"a1"|"b0"|"b1": [(u0, u1, height), ...]} are the openings in
    each wall, from the floor up; skip: the walls left out."""
    gaps = gaps or {}
    parts = []
    if floor is not None:
        parts.append(face(f, a0, a1, b0, b1, y0, floor))
    if ceiling is not None:
        parts.append(face(f, a0, a1, b0, b1, y1, ceiling, up=False))
    for name, axis, c, sign, u0, u1 in (("a0", "a", a0, 1, b0, b1), ("a1", "a", a1, -1, b0, b1),
                                        ("b0", "b", b0, 1, a0, a1), ("b1", "b", b1, -1, a0, a1)):
        if name in skip:
            continue
        at = u0
        for g0, g1, h in sorted(gaps.get(name, [])):
            if g0 > at:
                parts.append(panel(f, axis, c, at, g0, y0, y1, sign, wall))
            if y0 + h < y1:
                parts.append(panel(f, axis, c, g0, g1, y0 + h, y1, sign, wall))
            at = g1
        if at < u1:
            parts.append(panel(f, axis, c, at, u1, y0, y1, sign, wall))
    return parts


def tangents(p):
    """Unit plan tangents at the vertices of a polyline (n, 2+), and each one's mitre scale."""
    d = np.diff(p[:, :2], axis=0)
    ln = np.maximum(np.hypot(d[:, 0], d[:, 1]), 1e-9)
    u = d / ln[:, None]
    t = np.vstack([u[0], u[:-1] + u[1:], u[-1]])
    t /= np.maximum(np.hypot(t[:, 0], t[:, 1]), 1e-9)[:, None]
    both = np.vstack([u[0], u, u[-1]])
    scale = 1.0 / np.maximum(np.einsum("ij,ij->i", t, both[1:]), 0.5)
    return t, scale


def edge(p, off):
    """The polyline offset by off to the right of its travel, keeping its heights: (A, B) at each vertex."""
    t, s = tangents(p)
    return p[:, :2] + np.column_stack([-t[:, 1], t[:, 0]]) * (off * s)[:, None]


def ribbon(f, p, half, rgb, up=True, y_off=0.0):
    """A floor (or, up False, a ceiling) of half-width `half` along the polyline p (A, B, y)."""
    a, b = edge(p, -half), edge(p, half)
    y = p[:, 2] + y_off
    P = np.stack([np.column_stack([a[:-1], y[:-1]]), np.column_stack([b[:-1], y[:-1]]),
                  np.column_stack([b[1:], y[1:]]), np.column_stack([a[1:], y[1:]])], axis=1)
    return quads(f, P, (0, 0, 1 if up else -1), rgb)


def along_wall(f, p, off, y_lo, y_hi, rgb, mask=None):
    """A wall at offset off (+ right of travel) along p, facing the line, from y_lo to y_hi at each vertex."""
    e = edge(p, off)
    n = len(p) - 1
    keep = np.ones(n, bool) if mask is None else mask
    t, _ = tangents(p)
    nrm = np.column_stack([-t[:, 1], t[:, 0]]) * -np.sign(off)
    P = np.stack([np.column_stack([e[:-1], y_lo[:-1]]), np.column_stack([e[1:], y_lo[1:]]),
                  np.column_stack([e[1:], y_hi[1:]]), np.column_stack([e[:-1], y_hi[:-1]])], axis=1)[keep]
    want = np.column_stack([nrm[:-1], np.zeros(n)])[keep]
    return quads(f, P, want, rgb)


def arc(c, r, a0, a1, n=8):
    """Plan points on a circle from angle a0 to a1 (degrees), both ends included."""
    t = np.radians(np.linspace(a0, a1, n + 1))
    return np.column_stack([c[0] + r * np.cos(t), c[1] + r * np.sin(t)])


def arclen(p):
    return np.r_[0.0, np.cumsum(np.hypot(*np.diff(p[:, :2], axis=0).T))]


# -------------------------------------------------------------- the Spiral ----

def lap_plan():
    """One lap of the ring from the end of the Madison Street side's flat tier: pieces of plan and the drop of
    each. It runs round with Madison Street on its right: 5th Avenue's side, Spring Street's, 4th Avenue's and
    back along Madison's. The three long sides each hold one aisle, 28.6 m at 2 degrees, between flat tiers."""
    a0, a1, b0, b1, r = *RING_A, *RING_B, RING_R
    return [
        (arc((a0 + r, b0 + r), r, 270, 180), 0.0),
        (np.array([(a0, b0 + r), (a0, b1 - r)]), LEVEL_M / 3),
        (arc((a0 + r, b1 - r), r, 180, 90), 0.0),
        (np.array([(a0 + r, b1), (a1 - r, b1)]), LEVEL_M / 3),
        (arc((a1 - r, b1 - r), r, 90, 0), 0.0),
        (np.array([(a1, b1 - r), (a1, b0 + r)]), LEVEL_M / 3),
        (arc((a1 - r, b0 + r), r, 0, -90), 0.0),
    ]


def spiral_path(lv):
    """The ring's centre line, (A, B, y), from behind the top tier's elevator door to the foot of the last
    tier: four laps and the part of the fifth Madison Street tier to where the ramp starts."""
    a0, _, b0, _, r = *RING_A, *RING_B, RING_R
    aisle_len = LEVEL_M / 3 / math.tan(math.radians(PITCH_DEG))
    pts = [(START_A, b0, lv.head), (LIFT[0], b0, lv.head), (LIFT_A[0], b0, lv.head), (a0 + r, b0, lv.head)]
    y = lv.head
    for lap in range(LEVELS):
        for plan, drop in lap_plan():
            if drop == 0.0:
                pts += [(u, v, y) for u, v in plan[1:]]
                continue
            d = plan[1] - plan[0]
            ln = float(np.hypot(*d))
            f0 = (ln - aisle_len) / 2 / ln
            for fr, yy in ((f0, y), (1 - f0, y - drop), (1.0, y - drop)):
                q = plan[0] + d * fr
                pts.append((q[0], q[1], yy))
            y -= drop
        last = lap == LEVELS - 1
        pts += [(FOOT_A, b0, y)] if last else [(LIFT[0], b0, y), (a0 + r, b0, y)]
    return np.array(pts)


def ramp_path(lv):
    """From the last tier to Level 3: a plan bend to the 5th Avenue door's line and a vertical curve, a straight
    pitch between two arcs of RAMP_R, solved for the pitch that drops the height in the plan's length."""
    ctrl = np.array([(FOOT_A, RING_B[0]), (12.0, RING_B[0]), (-13.0, DOOR_5TH[1]), (HALL["a1"], DOOR_5TH[1])])
    plan = ctrl
    for _ in range(4):                                  # Chaikin, keeping the ends
        q = 0.75 * plan[:-1] + 0.25 * plan[1:]
        w = 0.25 * plan[:-1] + 0.75 * plan[1:]
        mid = np.empty((2 * len(q), 2))
        mid[0::2], mid[1::2] = q, w
        plan = np.vstack([plan[0], mid, plan[-1]])
    s = arclen(plan)
    h, drop = s[-1], lv.foot - lv.y3
    r0, r1 = RAMP_R

    def reach(th):
        ln = (drop - (r0 + r1) * (1 - math.cos(th))) / math.sin(th)
        return (r0 + r1) * math.sin(th) + ln * math.cos(th), ln
    lo, hi = math.radians(5.0), math.radians(60.0)
    for _ in range(60):
        th = (lo + hi) / 2
        lo, hi = (th, hi) if reach(th)[0] > h else (lo, th)
    th = (lo + hi) / 2
    ln = reach(th)[1]
    x0 = r0 * math.sin(th)
    x1 = x0 + ln * math.cos(th)

    def y_at(x):
        if x <= x0:
            return lv.foot - r0 * (1 - math.cos(math.asin(x / r0)))
        if x <= x1:
            return lv.foot - r0 * (1 - math.cos(th)) - (x - x0) * math.tan(th)
        return lv.y3 + r1 * (1 - math.cos(math.asin(min((h - x) / r1, 1.0))))
    xs = np.unique(np.r_[np.arange(0.0, h, 0.5), h])
    a = np.interp(xs, s, plan[:, 0])
    b = np.interp(xs, s, plan[:, 1])
    return np.column_stack([a, b, [y_at(x) for x in xs]]), math.degrees(th)


def numbers(f, p, s, spiral_m):
    """The Dewey numbers, white on the black walkway, every 25 m: 999 at the head to 000 at the foot."""
    from market import text_polys
    parts = []
    t, _ = tangents(p)
    for at in np.arange(10.0, spiral_m, 25.0):
        i = min(int(np.searchsorted(s, at)), len(p) - 2)
        ds = s[i + 1] - s[i]
        fr = (at - s[i]) / ds if ds > 0 else 0.0
        c = p[i] + (p[i + 1] - p[i]) * fr
        slope = (p[i + 1, 2] - p[i, 2]) / ds if ds > 0 else 0.0
        fwd, right = t[i], np.array([-t[i, 1], t[i, 0]])
        text = "%03d" % round(999 * (1 - at / spiral_m))
        for g in text_polys(text, 0.9, width=2.0):
            T = triangulate(g)
            if not len(T):
                continue
            u, v = T[..., 0] - 1.0, T[..., 1] - 0.45
            A = c[0] + u * right[0] + v * fwd[0]
            B = c[1] + u * right[1] + v * fwd[1]
            y = c[2] + v * slope + 0.02
            V = f.xyz(A, B, y)
            F = oriented(V, np.arange(len(V)).reshape(-1, 3), f.vec([0.0], [0.0], [1.0])[0])
            parts.append((V, F, np.tile(NUMBERS, (len(V), 1))))
    return parts


def bookcases(f, p, off, y_of, keep_from=None):
    """A bookcase every BAY_M along the wall at offset off of p: four shelves part filled, a little proud of the
    wall. The real shelves opened 54 % full, 780,000 books of 1,450,000 (M. Sullivan), so a shelf's books fill 28
    to 80 % of it. Returns mesh parts and the count."""
    e = edge(p, off)
    s = arclen(np.column_stack([e, y_of]))
    t, _ = tangents(p)
    inward = np.column_stack([-t[:, 1], t[:, 0]]) * -np.sign(off) * 0.03
    rng = np.random.default_rng(2004)
    P, C, n = [], [], 0
    start = 0.0 if keep_from is None else keep_from
    for at in np.arange(start, s[-1] - BAY_M, BAY_M):
        i = min(int(np.searchsorted(s, at, side="right")) - 1, len(p) - 2)
        j = min(int(np.searchsorted(s, at + BAY_M, side="right")) - 1, len(p) - 2)
        ds = max(s[i + 1] - s[i], 1e-6)
        fr = (at - s[i]) / ds
        q0 = e[i] + (e[i + 1] - e[i]) * fr + inward[i]
        y0 = y_of[i] + (y_of[i + 1] - y_of[i]) * fr
        ds = max(s[j + 1] - s[j], 1e-6)
        fr = (at + BAY_M - s[j]) / ds
        q1 = e[j] + (e[j + 1] - e[j]) * fr + inward[j]
        y1 = y_of[j] + (y_of[j + 1] - y_of[j]) * fr
        n += 1
        P.append([(*q0, y0 + 0.05), (*q1, y1 + 0.05), (*q1, y1 + 2.45), (*q0, y0 + 2.45)])
        C.append(SHELF)
        for shelf in range(4):
            full = rng.uniform(0.28, 0.8)
            q2 = q0 + (q1 - q0) * full + inward[i] * 0.3
            q3 = q0 + inward[i] * 0.3
            lo, hi = 0.12 + shelf * 0.58, 0.12 + shelf * 0.58 + 0.46
            y2 = y0 + (y1 - y0) * full
            P.append([(*q3, y0 + lo), (*q2, y2 + lo), (*q2, y2 + hi), (*q3, y0 + hi)])
            C.append(BOOKS[rng.integers(len(BOOKS))])
    if not P:
        return [], 0
    wants = []
    for q in P:                                          # towards the aisle, from the bay's own run
        seg = np.array(q[1][:2]) - np.array(q[0][:2])
        wants.append((seg[1] * np.sign(off), -seg[0] * np.sign(off), 0.0))
    return [quads(f, P, wants, np.array(C, float))], n


# --------------------------------------------------------------- the shell ----

def door_boxes(lv):
    """Each door's prism in the block frame: wall A and half its thickness, B range, y range."""
    return {
        "door_4th": (DOOR_4TH[0], 0.4, DOOR_4TH[1] - DOOR_W / 2, DOOR_4TH[1] + DOOR_W / 2, lv.y1 - 0.6, lv.y1 + DOOR_H),
        "door_5th": (DOOR_5TH[0], 0.4, DOOR_5TH[1] - DOOR_W / 2, DOOR_5TH[1] + DOOR_W / 2, lv.y3 - 0.6, lv.y3 + DOOR_H),
    }


def _clip(poly, n, d):
    """Split a polygon (m, 3+k) by n.p[:3] <= d: (inside part, outside part)."""
    p = poly[:, :3] @ n - d
    ins, out = [], []
    for i in range(len(poly)):
        a, b, pa, pb = poly[i], poly[(i + 1) % len(poly)], p[i], p[(i + 1) % len(poly)]
        (ins if pa <= 0 else out).append(a)
        if (pa < 0 < pb) or (pb < 0 < pa):
            c = a + (b - a) * (pa / (pa - pb))
            ins.append(c)
            out.append(c)
    return np.array(ins), np.array(out)


def _fan(poly):
    return [poly[[0, i, i + 1]] for i in range(1, len(poly) - 1)]


def cut(mesh, f, box):
    """The mesh with the door's prism cut out, and what was cut, each as a (vertices, faces, colours) part. The
    pane keeps the wall's own paint and lattice, so a shut door shows nothing."""
    a_wall, thick, b0, b1, y0, y1 = box
    V, F = np.asarray(mesh.vertices), np.asarray(mesh.faces)
    C = np.asarray(mesh.visual.vertex_colors, float)
    A, B = f.ab(V[:, 0], V[:, 2])
    # In Godot space each plane is n.p <= d. A and B are affine in x and z.
    ea = f.vec([1.0], [0.0], [0.0])[0]
    eb = f.vec([0.0], [1.0], [0.0])[0]
    oa = f.xyz([0.0], [0.0], [0.0])[0]
    planes = [(ea, ea @ oa + a_wall + thick), (-ea, -(ea @ oa) - (a_wall - thick)),
              (eb, eb @ oa + b1), (-eb, -(eb @ oa) - b0),
              (np.array([0, 1.0, 0]), y1), (np.array([0, -1.0, 0]), -y0)]
    W = np.hstack([V, C])
    tri = W[F]
    near = np.ones(len(F), bool)
    for n, d in planes:
        near &= (tri[..., :3] @ n - d).min(axis=1) < 0
    kept, pane = [tri[~near]], []
    for t in tri[near]:
        poly = t
        for n, d in planes:
            ins, out = _clip(poly, n, d)
            if len(out) >= 3:
                kept.append(np.array(_fan(out)))
            poly = ins
            if len(poly) < 3:
                break
        if len(poly) >= 3:
            pane += _fan(poly)

    def part(ts):
        ts = np.asarray(ts).reshape(-1, 7)
        return ts[:, :3], np.arange(len(ts)).reshape(-1, 3), ts[:, 3:]
    return part(np.vstack(kept)), part(pane) if pane else None


def cut_doors(mesh, origin, ua, ub, k):
    """The shell with its two doors cut out, and the panes: {node: mesh part}."""
    f = Frame(origin, ua, ub)
    lv = Levels(f, k)
    panes = {}
    for name, box in door_boxes(lv).items():
        kept, pane = cut(mesh, f, box)
        mesh = merge([kept])
        panes[name] = pane
    return mesh, panes


# ---------------------------------------------------------------- the rest ----

def street(lv, a, b):
    return float(lv.ground(a, b)[0])


def build(origin, ua, ub, k, panes):
    """The inside's glb and game/secrets.json. Returns the manifest's note on it."""
    f = Frame(origin, ua, ub)
    lv = Levels(f, k)
    solid, seen = [], []

    # Level 1: the 4th Avenue door, a passage in from it, the lobby and the elevator's car.
    door_a, door_b = DOOR_4TH
    passage = dict(a0=LOBBY["a1"], a1=door_a - 0.1, b0=door_b - 3.2, b1=door_b + 3.2)
    y1 = lv.y1
    solid += room(f, LOBBY["a0"], LOBBY["a1"], LOBBY["b0"], LOBBY["b1"], y1, y1 + LOBBY["h"], WALL_RGB, LOBBY_FLOOR, CEILING,
                  gaps={"b0": [(*LIFT_A, LIFT_H)], "a1": [(passage["b0"], passage["b1"], LIFT_H)]})
    solid += room(f, passage["a0"], passage["a1"], passage["b0"], passage["b1"], y1, y1 + LIFT_H, WALL_RGB, LOBBY_FLOOR, CEILING,
                  gaps={"a1": [(door_b - DOOR_W / 2, door_b + DOOR_W / 2, DOOR_H)]}, skip=("a0",))
    # A step of snow from the terrain up to the floor, so that a skier goes in on one surface.
    step = np.array([(door_a + 1.0, door_b, street(lv, door_a + 1.0, door_b) + 0.01), (door_a - 0.1, door_b, y1)])
    solid.append(ribbon(f, step, 3.2, SNOW))

    # The elevator: floor of the car on the lobby's level, a landing at the top, a shaft between.
    solid.append(face(f, *LIFT_A, *LIFT_B, y1, LOBBY_FLOOR))
    head = lv.head
    top = head + CLEAR
    b_door = RING_B[0] + HALF
    solid.append(face(f, *LIFT_A, b_door, LIFT_B[1], head, LOBBY_FLOOR))
    solid.append(panel(f, "a", LIFT_A[0], b_door, LIFT_B[1], y1, top, 1, CAR))
    solid.append(panel(f, "a", LIFT_A[1], b_door, LIFT_B[1], y1, top, -1, CAR))
    solid.append(panel(f, "b", LIFT_B[0], *LIFT_A, y1, head, 1, CAR))
    solid.append(panel(f, "b", LIFT_B[1], *LIFT_A, y1 + LIFT_H, top, -1, CAR))
    car = room(f, LIFT_A[0] + 0.05, LIFT_A[1] - 0.05, LIFT_B[0] + 0.05, LIFT_B[1] - 0.05, y1 + 0.03, y1 + LIFT_H - 0.1,
               CAR, CHARTREUSE, CAR, skip=("b0", "b1"))

    # The Spiral: decks, walls, bookcases and numbers along the ring's centre line.
    ring = spiral_path(lv)
    s_ring = arclen(ring)
    lap_m = float(s_ring[-1] + FOOT_A - LIFT[0] - (START_A - LIFT[0])) / LEVELS   # four laps less the last tier's end
    spiral_from = float(np.interp(LIFT[0], ring[:2, 0][::-1], s_ring[:2][::-1]))
    solid.append(ribbon(f, ring, HALF, WALKWAY))
    solid.append(ribbon(f, ring, HALF, CEILING, up=False, y_off=-DECK))
    first = s_ring < spiral_from + lap_m                  # the first lap has only the cap above it
    wall_top = np.where(first, head + CLEAR, ring[:, 2] + CLEAR)
    wall_lo = ring[:, 2] - DECK
    door_gap = (ring[:-1, 0] <= LIFT_A[1] + 1e-6) & (ring[1:, 0] >= LIFT_A[1] - 1e-6) & (s_ring[:-1] < spiral_from + 1.0)
    door_gap |= (s_ring[:-1] < 1e-6) | ((s_ring[1:] <= spiral_from + 3.1) & (ring[:-1, 2] == head) & (ring[:-1, 0] > LIFT_A[0] - 1e-6))
    solid.append(along_wall(f, ring, HALF, wall_lo, wall_top, WALL_RGB))
    solid.append(along_wall(f, ring, -HALF, wall_lo, wall_top, WALL_RGB, mask=~door_gap))
    # The head of the top tier, a wall behind the elevator's door.
    solid.append(panel(f, "a", START_A, RING_B[0] - HALF, RING_B[0] + HALF, head - DECK, top, -1, WALL_RGB))
    solid.append(panel(f, "a", START_A + 0.2, RING_B[0] - HALF, RING_B[0] + HALF, head - DECK, top, 1, WALL_RGB))
    solid.append(face(f, RING_A[0] - HALF - WALL, RING_A[1] + HALF + WALL, RING_B[0] - HALF - WALL, RING_B[1] + HALF + WALL,
                      top, CEILING, up=False))

    # The ramp, chartreuse like the escalators it stands in for, closed all the way down to Level 3.
    ramp, ramp_deg = ramp_path(lv)
    solid.append(ribbon(f, ramp, HALF, CHARTREUSE))
    r_top = np.minimum(lv.foot + CLEAR, ramp[:, 2] + RAMP_H)
    solid.append(ribbon(f, ramp, HALF, CEILING, up=False, y_off=r_top - 0.05 - ramp[:, 2]))
    solid.append(along_wall(f, ramp, HALF, ramp[:, 2] - DECK, r_top, WALL_RGB))
    solid.append(along_wall(f, ramp, -HALF, ramp[:, 2] - DECK, r_top, WALL_RGB))

    # Level 3: the Living Room along 5th Avenue, its 50 feet, and a low passage out to the door.
    y3 = lv.y3
    door5_a, door5_b = DOOR_5TH
    solid += room(f, HALL["a0"], HALL["a1"], HALL["b0"], HALL["b1"], y3, y3 + LIVING_ROOM_M, HALL_WALL, HALL_FLOOR, CEILING,
                  gaps={"a1": [(door5_b - HALF, door5_b + HALF, RAMP_H)],
                        "a0": [(door5_b - DOOR_W / 2, door5_b + DOOR_W / 2, DOOR_H)]})
    v0, v1 = door5_a + 0.2, HALL["a0"]
    solid += room(f, v0, v1, door5_b - 2.7, door5_b + 2.7, y3, y3 + DOOR_H + 0.1, HALL_WALL, HALL_FLOOR, CEILING,
                  gaps={"a0": [(door5_b - DOOR_W / 2, door5_b + DOOR_W / 2, DOOR_H)]}, skip=("a1",))
    out = door5_a - 3.5
    apron = np.array([(out, door5_b, street(lv, out, door5_b) + 0.01), (door5_a + 0.2, door5_b, y3)])
    solid.append(ribbon(f, apron, 3.5, SNOW))

    # What is only seen.
    seen += numbers(f, ring, s_ring - spiral_from, float(s_ring[-1] - spiral_from))
    books_o, n_o = bookcases(f, ring, HALF, ring[:, 2])
    books_i, n_i = bookcases(f, ring, -HALF, ring[:, 2], keep_from=spiral_from + 3.2)
    seen += books_o + books_i

    meshes = {"central_library_interior-col": merge(solid), "central_library_books": merge(seen), "lift_car": merge(car)}
    for name, pane in panes.items():
        meshes[name] = merge([pane]) if pane is not None else None
    export_glb(meshes, ASSETS / "central_library_interior.glb")

    # The line, each point 1 m over its floor (pipeline/51_runs.py).
    def on_street(a0, a1, b):
        a = np.arange(a0, a1, 3.0 if a1 > a0 else -3.0)
        return [(u, b, street(lv, u, b)) for u in a]
    lobby = [(door_a - 0.1, door_b, y1), (LIFT[0] + 6.0, door_b, y1)]
    lobby += [(u, v, y1) for u, v in arc((LIFT[0] + 6.0, door_b - 6.0), 6.0, 90, 180)[1:]]
    lobby += [(LIFT[0], LIFT[1], y1)]
    up = [(LIFT[0], LIFT[1], head), (LIFT[0], RING_B[0] + 3.0, head)]
    up += [(u, v, head) for u, v in arc((LIFT[0] - 3.0, RING_B[0] + 3.0), 3.0, 0, -90)[1:]]
    from_a = LIFT[0] - 3.0
    i0 = int(np.argmax(ring[:, 0] < from_a - 1e-6))        # the first ring point past the turn
    tail = [tuple(q) for q in ring[i0:]]
    hall_in = [tuple(q) for q in ramp[1:]]
    out_pts = [(door5_a + 0.2, door5_b, y3), (door5_a - 0.3, door5_b, y3), tuple(apron[0])]
    out_pts += on_street(door5_a - 6.5, STREET_5TH_A - 0.1, door5_b)
    start = on_street(STREET_4TH_A, door_a + 1.0, door_b)
    pts = start + lobby + up + tail + hall_in + out_pts
    pts = np.array(pts)
    line = f.xyz(pts[:, 0], pts[:, 1], pts[:, 2] + 1.0)
    s_line = np.r_[0.0, np.cumsum(np.hypot(*np.diff(line[:, [0, 2]], axis=0).T))]

    n_start, n_lobby, n_up = len(start), len(lobby), len(up)
    s_lift = float(s_line[n_start + n_lobby - 1])
    s_head = float(s_line[n_start + n_lobby])              # the car's top stop
    i_foot = n_start + n_lobby + n_up + len(tail) - 1
    s_foot = float(s_line[i_foot])
    s_door_out = float(s_line[i_foot + len(hall_in) + 1])
    spiral_m = s_foot - s_head

    holes = terrain_holes(f, lv, passage)
    lowered = terrain_lowered(f, lv, passage)

    def g(a, b, y):
        return [round(float(v), 3) for v in f.xyz([a], [b], [y])[0]]

    # A lamp in each long side of each lap, and in the rooms; none casts a shadow.
    lamps = []
    for i in range(LEVELS):
        yy = head - i * LEVEL_M - 0.5
        lamps += [g(RING_A[0], 7.0, yy), g(3.5, RING_B[1], yy - 1.0), g(RING_A[1], 7.0, yy - 2.0), g(3.5, RING_B[0], yy - 3.0)]
    lamps += [g(10.0, 2.0, y1 + 3.8), g(0.2, -10.5, y1 + 3.0), g(-25.0, -10.0, y3 + 8.0), g(-25.0, -23.0, y3 + 5.0),
              g(6.0, -19.0, lv.foot - 2.0), g(-10.0, -22.0, y3 + 6.0)]

    tiers = [{"level": 6 + i, "z_m": round(Z_FOOT + i * LEVEL_M, 2), "y": round(lv.foot + i * LEVEL_M, 3)} for i in range(LEVELS + 1)]
    figures = [
        {"what": "Level 3 to the Spiral's foot, m", "true": round(Z_FOOT - Z_L3, 2), "source": "lidar, downtown.LIB_SIDES"},
        {"what": "A level of the Spiral, m", "true": LEVEL_M, "source": "lidar: 12.0 m between the shell's breaks over the four published levels"},
        {"what": "The Living Room's height, m", "true": round(LIVING_ROOM_M, 2), "source": "SPL, Central Library Architecture: 50 feet"},
        {"what": "The Spiral's length, m", "true": SPIRAL_M, "source": "M. Fairs, Icon: 800 m"},
        {"what": "The Spiral's pitch on its aisles, degrees", "true": PITCH_DEG, "source": "Seattle Times, Book Spiral: about 2 degrees"},
    ]
    data = {
        "about": "Written by pipeline/secret_library.py (task E1). The doors, elevator, line and terrain holes of each secret "
                 "building; scripts/secrets.gd reads them, and README 'Secret buildings' gives the figures' sources.",
        "buildings": [{
            "id": "central_library",
            "name": "Central Library",
            "glb": GLB,
            "run": "Central Library: the Books Spiral",
            "doors": [{"node": "door_4th", "at": g(door_a, door_b, y1 + 1.0), "find": g(door_a - 2.8, door_b, y1 + 0.5)},
                      {"node": "door_5th", "at": g(door5_a, door5_b, y3 + 1.0), "find": g(door5_a + 2.8, door5_b, y3 + 0.5)}],
            "sign": {"at": g(door_a + 0.3, door_b, y1 + DOOR_H + 0.45), "facing": [round(float(v), 4) for v in f.vec([1.0], [0.0], [0.0])[0]]},
            "lift": {"node": "lift_car", "at": g(LIFT[0], LIFT[1], y1), "top": g(LIFT[0], LIFT[1], head),
                     "exit": [round(float(v), 4) for v in f.vec([0.0], [-1.0], [0.0])[0]], "speed_ms": LIFT_MS},
            "holes": holes,
            "lowered": lowered,
            "lamps": lamps,
            "line": [[round(float(v), 3) for v in q] for q in line],
            "s": {"lift": round(s_lift, 2), "spiral_head": round(s_head, 2), "spiral_foot": round(s_foot, 2),
                  "door_out": round(s_door_out, 2), "length": round(float(s_line[-1]), 2)},
            "levels": {"l1_y": round(y1, 3), "l1_z": round(float(np.interp(y1 - 0.1, [engine_y(48.0, k), engine_y(49.0, k)], [48.0, 49.0])), 2),
                       "l3_y": round(y3, 3), "foot_y": round(lv.foot, 3), "head_y": round(head, 3), "tiers": tiers},
            "probes": {"tiers": g(22.0, RING_B[0], head + 2.0), "living_room": g(-25.0, -5.0, y3 + 1.0),
                       # The 4th Avenue passage's plan, from its corner by the lobby along A and B (Godot), and its ceiling.
                       "passage": {"from": g(passage["a0"], passage["b0"], y1),
                                   "a": [round(float(v), 4) for v in f.vec([1.0], [0.0], [0.0])[0]],
                                   "b": [round(float(v), 4) for v in f.vec([0.0], [1.0], [0.0])[0]],
                                   "m": [round(passage["a1"] - passage["a0"], 3), round(passage["b1"] - passage["b0"], 3)],
                                   "ceiling_y": round(y1 + LIFT_H, 3)},
                       # The ground just outside each street-level wall (downtown.LIB_SIDES), which keeps its terrain.
                       "outside": [g(door_a + 1.2, v, 0.0) for v in np.arange(-18.0, 30.0, 2.0)]
                       + [g(door5_a - 0.8, v, 0.0) for v in np.arange(-34.0, 24.0, 2.0)]
                       + [g(u, -38.5, 0.0) for u in np.arange(-34.0, 24.0, 2.0)]
                       + [g(u, 33.5, 0.0) for u in np.arange(-26.0, 32.0, 2.0)],
                       # Rides straight at a wall: where from, which way (Godot), and how far off it stands.
                       "walls": [{"what": what, "at": g(a, b, y), "to": [round(float(v), 4) for v in f.vec([da], [db], [0.0])[0]], "m": m_}
                                 for what, a, b, y, da, db, m_ in (
                                     ("the Spiral's outer wall", RING_A[0], 7.0, lv.foot + 3.3, -1.0, 0.0, HALF),
                                     ("the Spiral's inner wall", RING_A[0], 7.0, lv.foot + 3.3, 1.0, 0.0, HALF),
                                     ("the lobby's wall", 10.0, 2.0, y1 + 0.2, 0.0, 1.0, LOBBY["b1"] - 2.0),
                                     ("the Living Room's wall", -25.0, 0.0, y3 + 0.2, 0.0, 1.0, HALL["b1"]),
                                 )]},
            "figures": figures,
        }],
    }
    DATA.write_text(json.dumps(data, indent=1) + "\n")
    faces = {k_: int(len(m.faces)) for k_, m in meshes.items() if m is not None}
    return {
        "glb": GLB, "faces": faces, "bookcases": n_o + n_i, "spiral_m": round(spiral_m, 1), "lap_m": round(lap_m, 1),
        "ramp_deg": round(ramp_deg, 1), "l1_y": round(y1, 2), "l3_y": round(y3, 2), "foot_y": round(lv.foot, 2),
        "head_y": round(head, 2), "terrain_holes": len(holes), "terrain_lowered": len(lowered),
    }


def terrain_holes(f, lv, passage):
    """The terrain's holes, as vertices. A hole at a vertex takes the cell east and south of it from get_height, and
    every cell touching it from the collision, so a vertex stays far enough in that nothing outside the walls goes.
    Level 1 stands under the hill, so all its plan goes. Level 3 stands on the hill's top, so only where the bare
    earth comes up through its floor."""
    keep_in = 2.9                                       # m, a cell's diagonal and a little
    level_1 = [(LOBBY["a0"], LOBBY["a1"], LOBBY["b0"], LOBBY["b1"]), (*LIFT_A, *LIFT_B)]
    hall = (HALL["a0"], HALL["a1"], HALL["b0"], HALL["b1"])
    corners = f.xyz(*zip(*[(u, v) for p in level_1 + [hall] for u in p[:2] for v in p[2:]]), np.zeros(12))
    (x0, z0), (x1, z1) = corners[:, [0, 2]].min(0), corners[:, [0, 2]].max(0)
    holes = []
    for x in np.arange(math.floor(x0 / 2) * 2 - 2, x1 + 2, 2.0):
        for z in np.arange(math.floor(z0 / 2) * 2 - 2, z1 + 2, 2.0):
            ca, cb = f.ab(np.array([x, x + 2, x, x + 2]), np.array([z, z, z + 2, z + 2]))
            va, vb = f.ab(np.array([x]), np.array([z]))
            in_1 = any(ca.max() > a0 and ca.min() < a1 and cb.max() > b0 and cb.min() < b1 for a0, a1, b0, b1 in level_1)
            if in_1 and va[0] < DOOR_4TH[0] - keep_in:
                holes.append([float(x), float(z)])
                continue
            a0, a1, b0, b1 = hall
            if ca.max() > a0 and ca.min() < a1 and cb.max() > b0 and cb.min() < b1 and va[0] > DOOR_5TH[0] + keep_in \
                    and float(lv.ground(ca, cb).max()) > lv.y3 - 0.05:
                holes.append([float(x), float(z)])
    return holes


def terrain_lowered(f, lv, passage):
    """The terrain's vertices held under the 4th Avenue passage's floor, as [x, z, y]: secrets.gd lowers each that stands
    higher than y to y. terrain_holes keeps its holes 2.9 m in from the glass wall, so from A 19.6 to the door the passage
    stands on the terrain, and Level 1 stands under the hill: where the ground there is over the floor, its snow comes up
    through it (task E3). A hole can't reach the door. It takes every cell touching its vertex from the collision, a 4 m
    square turned 32 degrees to the passage, so a hole within 2.8 m of the wall opens the street outside it too. So every
    vertex of a cell that reaches into the passage goes no higher than the bare earth at the door, the floor less 0.1 m: the
    terrain is a mesh of those cells, so nothing in them stands higher than their vertices. The street just outside the
    door, which shares those cells, goes down by as much, under the step of snow."""
    a0, a1, b0, b1 = passage["a0"], passage["a1"], passage["b0"], passage["b1"]
    corners = f.xyz(np.array([a0, a1, a1, a0]), np.array([b0, b0, b1, b1]), np.zeros(4))[:, [0, 2]]
    (x0, z0), (x1, z1) = corners.min(0), corners.max(0)
    keep = set()
    for x in np.arange(math.floor(x0 / 2) * 2, x1, 2.0):    # each cell overlaps the passage along x and z
        for z in np.arange(math.floor(z0 / 2) * 2, z1, 2.0):
            ca, cb = f.ab(np.array([x, x + 2, x, x + 2]), np.array([z, z, z + 2, z + 2]))
            if ca.max() > a0 and ca.min() < a1 and cb.max() > b0 and cb.min() < b1:   # and along A and B
                keep |= {(float(x + dx), float(z + dz)) for dx in (0, 2) for dz in (0, 2)}
    y = round(lv.y1 - 0.1, 3)
    return [[x, z, y] for x, z in sorted(keep)]


# ------------------------------------------------------------------ checks ----

def verify():
    """Every vertex of the inside lies inside the shell: a ray from it each way along A and B and up meets the shell,
    but where a door lets it out. Prints the count and exits 1 if any stray."""
    import open3d as o3d
    import trimesh
    from downtown import LIB_BEARING, LIB_ORIGIN, axes
    m = json.loads((ROOT / "game" / "manifest.json").read_text())
    f = Frame(LIB_ORIGIN, *axes(LIB_BEARING))
    lv = Levels(f, m["exaggeration"])
    shell = trimesh.load(ASSETS / "central_library.glb", force="mesh")
    scene = o3d.t.geometry.RaycastingScene()
    scene.add_triangles(o3d.core.Tensor(np.asarray(shell.vertices, np.float32)), o3d.core.Tensor(np.asarray(shell.faces, np.uint32)))
    glb = trimesh.load(ASSETS / "central_library_interior.glb")
    V = np.vstack([g.vertices for name, g in glb.geometry.items() if not name.startswith("door_")])
    A, B = f.ab(V[:, 0], V[:, 2])
    boxes = door_boxes(lv)
    outside = np.zeros(len(V), bool)
    for wall, _, b0, b1, y0, y1 in boxes.values():      # the door's threshold and mat stand in or past the wall
        pad = 7.0
        outside |= (np.abs(A - wall) < pad) & (B > b0 - pad) & (B < b1 + pad) & (V[:, 1] < y1 + 0.5)
    dirs = np.vstack([f.vec([1.0], [0.0], [0.0]), f.vec([-1.0], [0.0], [0.0]), f.vec([0.0], [1.0], [0.0]),
                      f.vec([0.0], [-1.0], [0.0]), [[0.0, 1.0, 0.0]]])
    stray = np.zeros(len(V), bool)
    through = np.zeros((len(dirs), len(V)), bool)        # a ray that a door's hole lets out is no stray
    for i, (wall, _, b0, b1, y0, y1) in zip((0, 1), boxes.values()):
        through[i] = (B >= b0 - 0.1) & (B <= b1 + 0.1) & (V[:, 1] >= y0 - 0.1) & (V[:, 1] <= y1 + 0.1)
    for i, d in enumerate(dirs):
        rays = np.column_stack([V, np.tile(d, (len(V), 1))]).astype(np.float32)
        hit = np.isfinite(scene.cast_rays(o3d.core.Tensor(rays))["t_hit"].numpy())
        stray |= ~hit & ~through[i]
    stray &= ~outside
    print(f"inside the shell: {int((~stray).sum())} of {len(V)} vertices; {int(outside.sum())} at the doors not checked")
    if stray.any():
        print("  strays (A, B, y):", [(round(float(a), 1), round(float(b), 1), round(float(y), 1)) for a, b, y in
                                      zip(A[stray][:20], B[stray][:20], V[stray][:20, 1])])
    return not stray.any() and shell_rays(m)


def shell_rays(m):
    """64_verify_models' ray check, on the library alone."""
    import importlib.util
    spec = importlib.util.spec_from_file_location("verify_models", ROOT / "pipeline" / "64_verify_models.py")
    vm = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(vm)
    v = m["landmarks"]["central_library"]
    res = vm.check("central_library", v["glb"], v, m["exaggeration"])
    print("the shell's ray check:", json.dumps(res))
    return res["pass"]


def main():
    """Rebuild the library alone on a built map: its shell and inside, and its manifest entry."""
    import time

    import geopandas as gpd

    import downtown
    t0 = time.time()
    m = json.loads((ROOT / "game" / "manifest.json").read_text())
    b = gpd.read_file(OUT / "buildings.gpkg", where=f"osm_way_id = '{downtown.LIB_WAY}'").reset_index(drop=True)
    _, info, _, _ = downtown.central_library(b, m["exaggeration"], m["tower_scale"])
    v = info["central_library"]
    keep = m["landmarks"]["central_library"].get("tree_drop")
    m["landmarks"]["central_library"].update(v)
    if keep is not None:
        m["landmarks"]["central_library"]["tree_drop"] = keep
    for path in (ROOT / "game" / "manifest.json", OUT / "engine" / "manifest.json"):
        path.write_text(json.dumps(m))
    print(json.dumps(v["interior"], indent=1))
    print(f"Library rebuilt in {time.time() - t0:.1f}s")


if __name__ == "__main__":
    if "--verify" in sys.argv:
        sys.exit(0 if verify() else 1)
    main()
