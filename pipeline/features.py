"""Built features: the Lumen Field big air, Kinnear Park's slopestyle kickers and jib, and Admiral Way's
cross berms, rollers and jumps -> game/features.json, which tools/build_scene.gd builds as collision
(scripts/features.gd).

    ../.tools/env/bin/python features.py      # ~30 s; after 51_runs.py (it reads the runs' lines)

A feature is a top surface swept across its width along a frame:
  - "straight": {"origin": [x, y, z], "heading_deg": h}: u runs from the origin along the bearing h (degrees
    clockwise from north, in plan), v across it to the right;
  - "run": {"run": name, "s0": s}: u runs along a hand-picked run's line from its arc length s0 (plan metres,
    as scripts/course.gd measures it), v across it to the right of the direction of travel, square to the
    line's direction over a 4 m chord (course.gd's direction_at).
Its "profile" [[u, y], ...] is the top's engine height on the frame's axis (v = 0). A "bank" [[u, deg], ...]
tilts the top across: y(u, v) = y(u) + v tan(bank(u)), positive rising to the right. A berm's "camber" lays its
ends on a street that isn't level across: {"across": [v, ...], "rows": [[u, [dy, ...]], ...]} adds dy at each v,
straight between them both ways, and 0 on the axis. The top reaches across from v = across[0] to across[1]
(metres, negative on the left). Every size is in engine metres: the 3x relief
is in the ground a feature sits on, not in the feature, so a kicker is as tall as a real one.

Jumps are sized by equivalent fall height (EFH, McNeil, Hubbard and Swedberg 2012): the speed into the
landing, normal to it, as the height of a fall that would give it, v_perp^2 / 2g. A landing shaped for a
constant EFH gives every takeoff speed in its range the same EFH. Here it is shaped with the game's air drag
and integrated the way game/scripts/rider.gd flies (60 Hz steps: gravity, then drag, then the move), so the
shape is the one the rider meets in the game. pipeline/game_loop_courses.py has the drag-free version.

The cross and slopestyle courses are stretches of hand-picked runs (game_loop_courses.py's fits), and their
features sit on those runs' lines, so the runs ride them too. Each feature is checked against the buildings,
the trunks left on the map, the street spots and the ground beside it, and the streets' open width is
measured against FIS's track widths (data/out/features_report.json).
"""
import importlib.util
import json
import math
import time
from pathlib import Path

import cv2
import geopandas as gpd
import numpy as np
from shapely import contains_xy
from shapely.geometry import LineString, Polygon

from config import CRS, OUT, ROOT, WORK

GAME = ROOT / "game"
ORIGIN = (550240.0, 5271616.0)   # the Godot frame's origin in UTM 10N (config.ORIGIN_E, ORIGIN_N)

# The game's physics (game/scripts/rider.gd).
G = 9.81
MASS, RHO, MU = 80.0, 1.25, 0.035          # kg with kit; air (kg/m³); waxed ski on packed snow
CDA_UP = 0.5                                 # m², the drag area in the air unless tucked
DT = 1.0 / 60.0                              # Godot's physics tick (project.godot's default)
EFH_CLEAN = 1.5                              # m: clean up to (McNeil et al. 2012; the US TPC's limit)
W_CLEAN = math.sqrt(2 * G * EFH_CLEAN)       # m/s into the snow at EFH_CLEAN

STEP = 0.25        # m between the points of a profile's curves
CAMBER_STEP = 0.5  # m across between the points a berm's ends are laid on the ground at: at 1 m, a bank across
                   # berm 4's end stands 0.17 m off it between two of them


def load(name):
    spec = importlib.util.spec_from_file_location(name, Path(__file__).with_name(name + ".py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


# ------------------------------------------------------------------ flight -----

def fly(v, deg, land, cda=CDA_UP, x_max=300.0):
    """Fly off a lip at (0, 0) at v m/s, deg above level, the way rider.gd does each physics tick (gravity,
    then drag, then the move at the new velocity), until the path comes down through land(x). Returns
    (x, y, vx, vy) at the crossing with the velocity of the step that crossed (the one the game measures
    the landing with), or None if it doesn't land within x_max."""
    a = math.radians(deg)
    vx, vy = v * math.cos(a), v * math.sin(a)
    x = y = 0.0
    k = 0.5 * RHO * cda / MASS
    d0 = y - land(x)
    while x < x_max:
        vy -= G * DT
        f = min(k * math.hypot(vx, vy) * DT, 1.0)
        vx, vy = vx - vx * f, vy - vy * f
        x1, y1 = x + vx * DT, y + vy * DT
        d1 = y1 - land(x1)
        if d1 <= 0.0 < d0:
            t = d0 / (d0 - d1)
            return x + t * (x1 - x), y + t * (y1 - y), vx, vy
        x, y, d0 = x1, y1, d1
    return None


def efh(vx, vy, slope_deg):
    """EFH (m) of a touchdown at velocity (vx, vy) on snow pitched slope_deg (negative: falling away)."""
    p = math.radians(slope_deg)
    return (vx * math.sin(p) - vy * math.cos(p)) ** 2 / (2 * G)


def efh_landing(theta, x0, y0, stop_deg, v_stop=None, fall_deg=0.0, min_fall=0.0, first=None, dv=0.005):
    """The landing from the knuckle (x0, y0) (metres from the lip) on which every rider off a lip at theta
    degrees lands at EFH_CLEAN: each next point is where the next faster flight (dv m/s faster) meets the
    landing built so far, carried on at its last pitch, and the pitch there is the flight's impact angle
    flattened by asin(W_CLEAN / v) (McNeil et al.'s construction, with the game's drag). It never falls
    less steeply than min_fall degrees: where that is already softer than EFH_CLEAN it keeps that pitch.
    It stops once it falls at stop_deg, or once the flight at v_stop has landed on it and it falls at
    fall_deg or more. first(x) is the surface the knuckle lies on (level by default).
    Returns [(x, y, pitch_deg, v_off_lip)] from the knuckle on, and the speed that reaches the knuckle."""
    first = first or (lambda x: y0)
    lo, hi = 1.0, 60.0
    for _ in range(50):                               # the speed that comes down to the knuckle at x0
        mid = (lo + hi) / 2
        c = fly(mid, theta, first)
        lo, hi = (mid, hi) if c[0] < x0 else (lo, mid)
    v = v_knuckle = hi
    c = fly(v, theta, first)
    out = []
    x, y = x0, y0
    while True:
        speed = math.hypot(c[2], c[3])
        pitch = min(math.degrees(math.atan2(c[3], c[2]) + math.asin(min(W_CLEAN / speed, 1.0))), -min_fall)
        out.append((x, y, pitch, v))
        if pitch <= -stop_deg or (v_stop is not None and v >= v_stop and pitch <= -fall_deg):
            return out, v_knuckle
        v += dv
        m = math.tan(math.radians(pitch))
        # The landing so far carried on at its last pitch, from a metre back so the crossing is interpolated.
        c = fly(v, theta, lambda q, x=x, y=y, m=m: y + (q - x) * m if q >= x - 1.0 else -1e9)
        x, y = c[0], c[1]


def at_u(prof, u):
    """The segment of the profile that holds u: (i, t) with u between prof[i] and prof[i + 1] (the later
    piece where the profile steps)."""
    P = np.asarray(prof, float)
    i = int(np.clip(np.searchsorted(P[:, 0], u, side="right") - 1, 0, len(P) - 2))
    while i + 2 < len(P) and P[i + 1, 0] - P[i, 0] < 1e-9:
        i += 1
    du = P[i + 1, 0] - P[i, 0]
    return i, (0.0 if du < 1e-9 else float(np.clip((u - P[i, 0]) / du, 0.0, 1.0)))


def profile_y(prof, u):
    i, t = at_u(prof, u)
    return float(prof[i][1] + t * (prof[i + 1][1] - prof[i][1]))


def profile_slope(prof, u):
    """The pitch (degrees, + rising) of the profile's segment at u."""
    i, _ = at_u(prof, u)
    return math.degrees(math.atan2(prof[i + 1][1] - prof[i][1], prof[i + 1][0] - prof[i][0]))


def jump_table(prof, theta, speeds, u_lip=0.0):
    """Each takeoff speed's touchdown on a profile [(u, y)] with its lip at u_lip: where it lands (m from
    the lip) and its EFH, with the game's drag and without."""
    y_lip = max(y for u, y in prof if abs(u - u_lip) < 1e-6)
    after = [(u - u_lip, y - y_lip) for u, y in prof if u > u_lip - 1e-6]
    if len(after) > 1 and after[1][0] < 1e-6:          # a deck under the lip: land on the deck, not the lip
        after = after[1:]

    def land(x):
        return profile_y(after, x) if x > 1e-3 else -1e9

    rows = []
    for v in speeds:
        r = {"v": round(float(v), 2)}
        for key, cda in (("", CDA_UP), ("_no_drag", 0.0)):
            c = fly(float(v), theta, land, cda=cda)
            if c is None:
                r["lands_m" + key], r["efh_m" + key] = None, None
                continue
            r["lands_m" + key] = round(c[0], 1)
            r["efh_m" + key] = round(efh(c[2], c[3], profile_slope(after, c[0])), 2)
        rows.append(r)
    return rows


# --------------------------------------------------------------- polylines -----

def fillet(P, i, R):
    """The polyline P [(u, y)] with its corner at vertex i rounded to radius R (in the u-y plane), sampled
    every STEP along the arc; R shrinks so the arc keeps to the inner 90 % of both neighbouring segments."""
    a, b, c = (np.asarray(P[j], float) for j in (i - 1, i, i + 1))
    d1, d2 = (b - a) / np.linalg.norm(b - a), (c - b) / np.linalg.norm(c - b)
    turn = math.acos(float(np.clip(d1 @ d2, -1.0, 1.0)))
    if turn < 1e-4:
        return list(P)
    R = min(R, 0.9 * min(np.linalg.norm(b - a), np.linalg.norm(c - b)) / math.tan(turn / 2))
    t = R * math.tan(turn / 2)
    p1, p2 = b - d1 * t, b + d2 * t
    n = np.array([-d1[1], d1[0]]) * (1.0 if d1[0] * d2[1] - d1[1] * d2[0] > 0 else -1.0)
    centre = p1 + n * R
    a1 = math.atan2(*(p1 - centre)[::-1])
    da = (math.atan2(*(p2 - centre)[::-1]) - a1 + math.pi) % (2 * math.pi) - math.pi
    k = max(int(abs(da) * R / STEP), 2)
    arc = [tuple(centre + R * np.array([math.cos(a1 + da * j / k), math.sin(a1 + da * j / k)])) for j in range(k + 1)]
    return list(P[:i]) + arc + list(P[i + 1:])


def clean(prof):
    """Rounded to the millimetre, without repeated points; a vertical step keeps both of its ends."""
    out = []
    for u, y in prof:
        p = [round(float(u), 3), round(float(y), 3)]
        if not out or abs(p[0] - out[-1][0]) >= 0.005 or abs(p[1] - out[-1][1]) >= 0.005:
            out.append(p)
    return out


# ----------------------------------------------------------------- the map -----

class Ground:
    """The engine's terrain (heights.exr holds engine y on Terrain3D's grid), read bilinearly as
    Terrain3D's get_height() does."""

    def __init__(self, m):
        self.h = cv2.imread(m["heights"], cv2.IMREAD_UNCHANGED).astype(np.float64)
        self.ip = np.array(m["import_position"], float)[[0, 2]]
        self.sp = float(m["vertex_spacing"])

    def at(self, x, z):
        fx, fz = (np.asarray(x, float) - self.ip[0]) / self.sp, (np.asarray(z, float) - self.ip[1]) / self.sp
        j, i = np.floor(fx).astype(int), np.floor(fz).astype(int)
        tx, tz = fx - j, fz - i
        h = self.h
        return (h[i, j] * (1 - tx) + h[i, j + 1] * tx) * (1 - tz) + (h[i + 1, j] * (1 - tx) + h[i + 1, j + 1] * tx) * tz


class Run:
    """A hand-picked run's line from the manifest, measured as scripts/course.gd measures it."""

    def __init__(self, c):
        self.name = c["name"]
        self.P = np.asarray(c["points"], float)
        self.s = np.concatenate([[0.0], np.cumsum(np.hypot(*np.diff(self.P[:, [0, 2]], axis=0).T))])
        self.length = float(self.s[-1])

    def at(self, t):
        t = np.clip(np.atleast_1d(np.asarray(t, float)), 0.0, self.length)
        return np.column_stack([np.interp(t, self.s, self.P[:, k]) for k in range(3)])

    def direction(self, t):
        """Plan unit direction of travel over a 4 m chord (course.gd's direction_at), as (x, z) rows."""
        t = np.atleast_1d(np.asarray(t, float))
        d = self.at(t + 2.0)[:, [0, 2]] - self.at(t - 2.0)[:, [0, 2]]
        return d / np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-9)

    def bearing(self, t):
        d = self.direction(t)
        return np.degrees(np.arctan2(d[:, 0], -d[:, 1]))


def right_of(d):
    """Plan unit vectors to the right of directions d (x, z), in Godot's frame (x east, z south)."""
    d = np.atleast_2d(d)
    return np.column_stack([-d[:, 1], d[:, 0]])


def heading_deg(d):
    """Bearing (degrees clockwise from north) of a plan direction (x, z)."""
    return math.degrees(math.atan2(d[0], -d[1])) % 360.0


def heading_dir(h):
    return np.array([math.sin(math.radians(h)), -math.cos(math.radians(h))])


def frame_xz(f, u, v, runs):
    """Plan positions (x, z) of the points (u, v) of a feature's frame."""
    u = np.atleast_1d(np.asarray(u, float))
    v = np.broadcast_to(np.asarray(v, float), u.shape)
    if "run" in f:
        r = runs[f["run"]]
        t = f["s0"] + u
        return r.at(t)[:, [0, 2]] + right_of(r.direction(t)) * v[:, None]
    d = heading_dir(f["heading_deg"])
    o = np.asarray(f["origin"], float)[[0, 2]]
    return o + np.outer(u, d) + np.outer(v, right_of(d)[0])


def utm(xz):
    xz = np.atleast_2d(xz)
    return np.column_stack([xz[:, 0] + ORIGIN[0], ORIGIN[1] - xz[:, 1]])


def outline(f, runs):
    """The feature's outline in plan (Godot x, z)."""
    P = np.asarray(f["profile"], float)
    u = np.unique(np.concatenate([np.arange(P[0, 0], P[-1, 0], 1.0), [P[-1, 0]]]))
    a, b = f["across"]
    return Polygon(np.vstack([frame_xz(f["frame"], u, a, runs), frame_xz(f["frame"], u[::-1], b, runs)]))


def top_y(f, u, v):
    """The top's engine height at (u, v) of the feature's frame."""
    y = profile_y(f["profile"], u)
    if "bank" in f:
        y += v * math.tan(math.radians(profile_y(f["bank"], u)))
    if "camber" in f:
        us, dy = zip(*f["camber"]["rows"])
        y += float(np.interp(v, f["camber"]["across"], [np.interp(u, us, d) for d in zip(*dy)]))
    return y


class Trunks:
    """The trunks left on the map (game/assets/trees/col_*.bin: x, y_base, z, radius, height per tree,
    after 51_runs.py cleared the runs' lines), in the tiles round the given points."""

    def __init__(self, m, xz, pad=100.0):
        col, tile = m["trees"]["collision"], m["trees"]["tile_m"]
        cells = col["cells_per_tile"]
        ox, oz = col["origin_xz"]
        lo, hi = np.min(xz, 0) - pad, np.max(xz, 0) + pad
        recs = [np.zeros((0, 5))]
        for i, j, n in col["tiles"]:
            if not n or ox + (i + 1) * tile < lo[0] or ox + i * tile > hi[0] or oz + (j + 1) * tile < lo[1] or oz + j * tile > hi[1]:
                continue
            raw = np.fromfile(GAME / col["dir"].replace("res://", "") / col["file"].format(i=i, j=j), np.uint8)
            recs.append(np.frombuffer(raw[(cells * cells + 1) * 4:].tobytes(), np.float32).reshape(-1, 5))
        self.r = np.vstack(recs).astype(np.float64)

    def inside(self, poly):
        return self.r[contains_xy(poly, self.r[:, 0], self.r[:, 2])]


class Obstacles:
    """What a feature must keep clear of: building footprints (OSM, buildings.gpkg), the trunks left on the
    map and the street spots' colliders (data/out/street_spots.json; stair sets and skateparks are only
    markers and don't count)."""

    def __init__(self, m, xz):
        self.trunks = Trunks(m, xz)
        lo, hi = utm(np.min(xz, 0) - 100.0)[0], utm(np.max(xz, 0) + 100.0)[0]
        b = gpd.read_file(OUT / "buildings.gpkg", bbox=(lo[0], hi[1], hi[0], lo[1]), columns=["osm_way_id"])
        self.buildings = [Polygon(np.column_stack([np.asarray(p.exterior.coords)[:, 0] - ORIGIN[0],
                                                   ORIGIN[1] - np.asarray(p.exterior.coords)[:, 1]]))
                          for g in b.geometry for p in getattr(g, "geoms", [g])]
        spots = json.loads((OUT / "street_spots.json").read_text())["spots"]
        self.spots = [(s["id"], s["kind"], LineString(np.asarray(s["line"])[:, [0, 2]])) for s in spots
                      if s["kind"] in ("rail", "ledge", "wall", "bank") and len(s["line"]) > 1]

    def hits(self, poly):
        return {"buildings": sum(1 for p in self.buildings if p.intersects(poly)),
                "trunks": [[round(float(t[0]), 1), round(float(t[2]), 1)] for t in self.trunks.inside(poly)],
                "spots": [f"{k} {i}" for i, k, ln in self.spots if ln.intersects(poly)]}


# ------------------------------------------------------------- the features -----

def ground_along(ground, frame, u, runs=None):
    xz = frame_xz(frame, u, 0.0, runs)
    return ground.at(xz[:, 0], xz[:, 1])


def lip_speed(v_toe, lip_h, theta, ground_deg):
    """The speed at the lip after riding up a kicker from its toe at v_toe: the climb (the lip's height
    over the toe, on ground falling at ground_deg before the lip) and the glide friction along the ramp."""
    t, a = math.tan(math.radians(theta)), math.tan(math.radians(ground_deg))
    rise = lip_h * t / (t + a)
    ramp = rise / math.sin(math.radians(theta))
    return math.sqrt(max(v_toe ** 2 - 2 * G * (rise + MU * math.cos(math.radians(theta)) * ramp), 1.0))


def thin(points, step=STEP):
    """Every point at least `step` apart in x from the last one kept, and the last."""
    out = [points[0]]
    for p in points[1:-1]:
        if p[0] - out[-1][0] >= step:
            out.append(p)
    return out + [points[-1]] if len(points) > 1 else out


def tabletop(name, event, run, s_lip, ground, *, v_toe, band, width, stop_deg, steeper_deg, r_toe, r_foot,
             thetas=(25.0, 20.0, 15.0, 10.0), lip_h=(1.0, 3.5)):
    """A step-down tabletop on a run's line, in a straight frame along the line's direction at the lip: a
    kicker rising from the ground (rounded into it at r_toe) to its lip, a deck d under the lip that falls as
    the ground beneath it does, and from the knuckle a constant-EFH landing down to the ground (rounded into
    it at r_foot).

    Sized the way the big air is, for the speed the course gives: v_toe at the kicker's toe (the speed there
    on the run without the feature), v_lip after the climb. Every speed from a standstill to v_hi = v_lip +
    band[1] lands at EFH_CLEAN or less. A rider at v_lo = v_lip - band[0] comes down on the deck at the
    knuckle at EFH_CLEAN (slower riders land sooner and softer); from the knuckle the landing holds EFH_CLEAN,
    never falling less steeply than the deck, until v_hi has landed on it and it falls steeper_deg more
    steeply than the ground (or at stop_deg); then it runs straight down to the ground. The takeoff is the
    steepest of thetas, and the lip the lowest from lip_h[0] (in 0.25 m steps up to lip_h[1]), whose landing
    stays over the ground until v_hi has landed; failing that, the last tried."""
    frame = straight_frame(run, s_lip)

    def g(u):
        return ground_along(ground, frame, u)

    def g1(u):
        return float(g(u)[0])

    fall = max(math.degrees(math.atan2(g1(0.0) - g1(30.0), 30.0)), 0.0)        # the ground's pitch after the lip
    before = math.degrees(math.atan2(g1(-10.0) - g1(0.0), 10.0))               # and before it
    m_deck = math.tan(math.radians(fall))

    def on_deck(v, d, theta):
        c = fly(v, theta, lambda x: -d - x * m_deck)
        return c, efh(c[2], c[3], -fall)

    def design(theta, h):
        v_lip = lip_speed(v_toe, h, theta, before)
        v_lo, v_hi = v_lip - band[0], v_lip + band[1]
        if on_deck(v_lo, 0.0, theta)[1] >= EFH_CLEAN:      # even a deck level with the lip is too hard at v_lo
            d, lo, hi = 0.0, 1.0, v_lo
            for _ in range(40):
                mid = (lo + hi) / 2
                lo, hi = (mid, hi) if on_deck(mid, 0.0, theta)[1] < EFH_CLEAN else (lo, mid)
            v_k = lo
        else:
            lo, hi = 0.0, h - 0.2
            for _ in range(40):
                mid = (lo + hi) / 2
                lo, hi = (mid, hi) if on_deck(v_lo, mid, theta)[1] < EFH_CLEAN else (lo, mid)
            d, v_k = lo, v_lo
        x_k = on_deck(v_k, d, theta)[0][0]
        land, _ = efh_landing(theta, x_k, -d - x_k * m_deck, stop_deg, v_stop=v_hi,
                              fall_deg=min(fall + steeper_deg, stop_deg), min_fall=fall,
                              first=lambda x: -d - x * m_deck)
        over = [q for q in land if h + q[1] - (g1(q[0]) - g1(0.0)) > 0.05]
        ok = bool(over) and over[-1][3] >= v_hi
        return ok, dict(theta=theta, h=float(h), v_lip=v_lip, v_lo=v_lo, v_hi=v_hi, d=d, v_k=v_k, x_k=x_k, land=land)

    for theta in thetas:
        for h in np.arange(lip_h[0], lip_h[1] + 1e-6, 0.25):
            ok, k = design(theta, h)
            if ok:
                break
        if ok:
            break
    theta, h, d, x_k, land = k["theta"], k["h"], k["d"], k["x_k"], k["land"]
    y_lip = g1(0.0) + h
    frame["origin"][1] = round(y_lip, 3)
    # The kicker's line back from the lip to the ground.
    us = np.arange(0.0, -30.0, -0.02)
    u_toe = float(us[int(np.argmax(g(us) >= y_lip + us * math.tan(math.radians(theta))))])
    # The landing until it meets the ground, then on at its last pitch.
    over = [p for p in land if y_lip + p[1] > g1(p[0])] or land[:1]
    xe, ye, pe, v_top = over[-1]
    us = np.arange(xe, xe + 200.0, 0.02)
    hit = g(us) >= y_lip + ye + (us - xe) * math.tan(math.radians(pe))
    assert hit.any(), f"{name}: the landing never meets the ground"
    u_foot = float(us[int(np.argmax(hit))])
    a_in, a_out = u_toe - 2.5 * r_toe, u_foot + 2.5 * r_foot
    P = ([(a_in, g1(a_in)), (u_toe, g1(u_toe)), (0.0, y_lip)] + ([(0.0, y_lip - d)] if d > 0.0 else [])
         + [(x, y_lip + y) for x, y, _, _ in thin(over)] + [(u_foot, g1(u_foot)), (a_out, g1(a_out))])
    P = fillet(P, len(P) - 2, r_foot)
    P = fillet(P, 1, r_toe)[1:-1]
    v_lip, v_lo, v_hi = k["v_lip"], k["v_lo"], k["v_hi"]
    speeds = sorted({*np.arange(max(round(v_lip) - 6.0, 3.0), v_hi + 4.01, 1.0), round(v_lo, 1), round(v_lip, 1),
                     round(v_hi, 1)})
    return {"id": name, "type": "jump" if event == "cross" else "kicker", "event": event, "run": run.name,
            "s_lip": round(s_lip, 1), "frame": frame, "across": [-width / 2, width / 2], "profile": clean(P),
            "parts": {"kicker": [round(P[0][0], 2), 0.0], "deck": [0.0, round(x_k, 2)],
                      "landing": [round(x_k, 2), round(P[-1][0], 2)]},
            "design": {"takeoff_deg": theta, "lip_over_ground_m": round(h, 2), "deck_drop_m": round(float(d), 2),
                       "deck_deg": round(fall, 1), "toe_ms": v_toe, "lip_ms": round(v_lip, 1),
                       "soft_ms": [0.0, round(min(v_hi, v_top), 1)], "knuckle_from_lip_m": round(float(x_k), 2),
                       "knuckle_ms": round(k["v_k"], 2), "landing_deg": [round(land[0][2], 1), round(pe, 1)],
                       "ground_before_deg": round(before, 1), "table": jump_table(P, theta, speeds)}}


def straight_frame(run, s):
    o, d = run.at(s)[0], run.direction(s)[0]
    return {"origin": [round(float(o[0]), 3), 0.0, round(float(o[2]), 3)], "heading_deg": round(heading_deg(d), 3)}


def line_fit(u, y):
    """The straight line through (u, y) by least squares, as a function of u."""
    a, b = np.polyfit(u, y, 1)
    return lambda q: a * np.asarray(q, float) + b


def berm(name, run, s0, s1, ground, *, v, inside, width, ramp):
    """A banked turn on a run's line from s0 to s1, in the run's frame. The bank is the angle at which a
    rider at v, the speed the course gives there, needs no sideways grip in the line's turn: tan(bank) =
    v² / (g R), R the turn's mean radius between the ramps. Its inner edge is `inside` m inside the line, on
    the ground, and it rises across `width` m to the outside of the turn, easing in and out over `ramp` m
    at each end. As the bank eases out, the street's own shape across the line (its height over the axis's)
    eases in, so each end lies on the ground across its whole width and the axis's heights stay as they are."""
    u = np.arange(0.0, s1 - s0 + 1e-6, 0.5)
    t = s0 + u
    br = np.unwrap(np.radians(run.bearing(t)))
    mid = (u >= ramp) & (u <= u[-1] - ramp)
    turn = float(br[mid][-1] - br[mid][0])          # + clockwise: a right turn
    R = float(u[mid][-1] - u[mid][0]) / abs(turn)
    bank = math.degrees(math.atan(v * v / (G * R)))
    side = 1.0 if turn < 0 else -1.0                 # the outside of the turn: right of a left turn
    ease = np.clip(u / ramp, 0, 1) ** 2 * (3 - 2 * np.clip(u / ramp, 0, 1))
    ease *= np.clip((u[-1] - u) / ramp, 0, 1) ** 2 * (3 - 2 * np.clip((u[-1] - u) / ramp, 0, 1))
    b = side * bank * ease
    xz = run.at(t)[:, [0, 2]]
    g = ground.at(xz[:, 0], xz[:, 1])
    y = g + inside * np.tan(np.radians(np.abs(b)))
    frame = {"run": run.name, "s0": s0}
    across = [-inside, width - inside] if side > 0 else [inside - width, inside]
    vs = np.arange(math.ceil(across[0] / CAMBER_STEP), math.floor(across[1] / CAMBER_STEP) + 1) * CAMBER_STEP
    vs = np.unique([across[0], *vs, across[1]])       # the axis among them
    # Each ramp's rows, and the row past it, where the bank is whole and this is 0.
    rows = np.convolve(ease < 1.0, [1, 1, 1], "same") > 0
    street = np.column_stack([ground.at(*frame_xz(frame, u, v, {run.name: run}).T) for v in vs]) - g[:, None]
    dy = np.round((1.0 - ease)[:, None] * street, 3) + 0.0
    camber = {"across": vs.tolist(), "rows": [[float(q), d.tolist()] for q, d in zip(u[rows], dy[rows])]}
    return {"id": name, "type": "berm", "event": "cross", "run": run.name, "frame": frame, "across": across,
            "profile": clean(zip(u, y)), "bank": clean(zip(u, b)), "camber": camber,
            "design": {"speed_ms": v, "turn_deg": round(math.degrees(turn), 1), "radius_m": round(R, 1),
                       "bank_deg": round(bank, 1), "outside": "right" if side > 0 else "left",
                       "line_over_ground_m": round(inside * math.tan(math.radians(bank)), 2),
                       "outer_edge_over_ground_m": round(width * math.tan(math.radians(bank)), 2)}}


def rollers(name, run, s0, ground, *, n, height, v, width):
    """n rollers `height` m tall on the ground along a straight frame from the run's line at s0. Each is as
    long as keeps a rider at v on the snow over its crest: a cosine roller's crest curves at (h / 2)(2 pi / L)²,
    and the snow holds the rider while v² times that stays under g cos(pitch)."""
    frame = straight_frame(run, s0)
    us = np.arange(0.0, 150.0, 0.5)
    pitch = math.atan(-np.polyfit(us, ground_along(ground, frame, us), 1)[0])
    L = 2 * math.pi * math.sqrt(height / 2 * v * v / (G * math.cos(pitch)))
    u = np.arange(0.0, n * L + 1e-6, STEP)
    u[-1] = n * L
    y = ground_along(ground, frame, u) + height / 2 * (1 - np.cos(2 * math.pi * u / L))
    frame["origin"][1] = round(float(y[0]), 3)
    return {"id": name, "type": "rollers", "event": "cross", "run": run.name, "s_start": s0, "frame": frame,
            "across": [-width / 2, width / 2], "profile": clean(zip(u, y)),
            "design": {"rollers": n, "height_m": height, "length_m": round(L, 1), "speed_ms": v,
                       "pitch_deg": round(math.degrees(pitch), 1)}}


def box(name, run, s0, ground, *, height, ramp, length, width):
    """A jib: a snow ramp `ramp` m long up to a box `height` m over the ground, `length` m long along the
    line that best fits the ground under it, ending in a drop to the ground."""
    frame = straight_frame(run, s0)
    us = np.arange(0.0, ramp + length + 0.01, 0.5)
    base = line_fit(us, ground_along(ground, frame, us))
    g0, g1 = (float(ground_along(ground, frame, q)[0]) for q in (0.0, ramp + length))
    P = [(0.0, g0), (ramp, float(base(ramp)) + height), (ramp + length, float(base(ramp + length)) + height),
         (ramp + length, g1)]
    frame["origin"][1] = round(g0, 3)
    return {"id": name, "type": "box", "event": "slopestyle", "run": run.name, "s_start": s0, "frame": frame,
            "across": [-width / 2, width / 2], "profile": clean(P),
            "parts": {"ramp": [0.0, ramp], "box": [ramp, ramp + length]},
            "design": {"height_m": height, "length_m": length, "width_m": width,
                       "pitch_deg": round(math.degrees(math.atan2(float(base(0.0) - base(ramp + length)), ramp + length)), 1)}}


# Lumen Field's big air (docs/GAME_LOOP.md, "Big air: Lumen Field"), on the pitch's north-south axis.
BIG_AIR = {"inrun_deg": 30.0,          # Big Air Shougang's in-run pitch (Olympedia)
           "inrun_drop_m": 22.0,       # tucked, 17.7 m/s off the lip (game_loop_courses.inrun_speed)
           "flat_m": 8.0,              # FIS ICR 3102.4.1: a 5-10 m flat before the kicker
           "kicker_m": 3.0,            # its rise over the flat (FIS: min. 2 m) ...
           "takeoff_deg": 25.0,        # ... at FIS's minimum take-off angle
           "lip_over_field_m": 20.0,
           "knuckle": (20.0, -3.0),    # m from the lip, m under it (FIS: take-off to landing min. 15 m)
           "landing_max_deg": 38.0,    # Big Air Shougang's landing pitch (Olympedia)
           "finish_m": 30.0,           # FIS: > 30 m recommended
           "width_m": 20.0,            # FIS: a landing min. 20 m wide
           "round_m": (12.0, 10.0, 12.0)}   # radii rounding the in-run's foot, the kicker's toe, the landing's foot
LUMEN_PITCH = "163840038"              # OSM way of Lumen Field's pitch (venues.py)
HEAD_M = 2.5                           # m of clear air a rider needs over the snow


def big_air(S):
    """The big air on Lumen Field's pitch: its finish ends at the pitch's south end, and it runs north to
    south on the pitch's long axis (OSM's outline, its minimum rotated rectangle), on the field's surface
    as the game has it (a ray onto lumen_field.glb)."""
    b = BIG_AIR
    mp = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["osm_way_id"]).to_crs(CRS)
    rect = np.asarray(mp[mp.osm_way_id == LUMEN_PITCH].geometry.iloc[0].minimum_rotated_rectangle.exterior.coords)[:4]
    sides = sorted(((rect[i], rect[(i + 1) % 4]) for i in range(4)), key=lambda e: np.hypot(*(e[1] - e[0])))
    ends = sorted(((a + c) / 2 for a, c in sides[:2]), key=lambda p: -p[1])         # north end first
    north, south = (np.array([p[0] - ORIGIN[0], ORIGIN[1] - p[1]]) for p in ends)
    d = (south - north) / np.linalg.norm(south - north)
    centre = (north + south) / 2
    y_field = S.down(centre[0], centre[1], 500.0)
    th, mx = math.radians(b["takeoff_deg"]), math.radians(b["landing_max_deg"])
    y_lip = y_field + b["lip_over_field_m"]
    land, v_k = efh_landing(b["takeoff_deg"], *b["knuckle"], b["landing_max_deg"])
    xe, ye = land[-1][:2]
    u_foot = xe + (b["lip_over_field_m"] + ye) / math.tan(mx)
    u_end = u_foot + b["finish_m"]
    u_kick = -b["kicker_m"] / math.tan(th)
    u_flat = u_kick - b["flat_m"]
    u_top = u_flat - b["inrun_drop_m"] / math.tan(math.radians(b["inrun_deg"]))
    y_flat = y_lip - b["kicker_m"]
    P = ([(u_top, y_flat + b["inrun_drop_m"]), (u_flat, y_flat), (u_kick, y_flat), (0.0, y_lip)]
         + [(x, y_lip + y) for x, y, _, _ in thin(land)] + [(u_foot, y_field), (u_end, y_field)])
    P.insert(4, (0.0, y_lip + b["knuckle"][1]))
    r_in, r_kick, r_land = b["round_m"]
    P = fillet(fillet(fillet(P, len(P) - 2, r_land), 2, r_kick), 1, r_in)
    o = south - d * u_end
    frame = {"origin": [round(float(o[0]), 3), round(y_lip, 3), round(float(o[1]), 3)],
             "heading_deg": round(heading_deg(d), 3)}
    x28 = next(p for p in land if p[2] <= -28.0)
    speeds = sorted({*np.arange(12.0, 21.01, 1.0), 13.0, 15.0, 16.5, 18.0})
    return {"id": "lumen_big_air", "type": "big air", "event": "big air", "frame": frame,
            "across": [-b["width_m"] / 2, b["width_m"] / 2], "profile": clean(P),
            "parts": {"in-run": [round(u_top, 2), round(u_flat, 2)], "flat": [round(u_flat, 2), round(u_kick, 2)],
                      "kicker": [round(u_kick, 2), 0.0], "deck": [0.0, b["knuckle"][0]],
                      "landing": [b["knuckle"][0], round(u_foot, 2)], "finish": [round(u_foot, 2), round(u_end, 2)]},
            "design": {**{k: v for k, v in b.items() if k != "round_m"}, "round_m": list(b["round_m"]),
                       "field_y": round(y_field, 2), "length_m": round(u_end - u_top, 1),
                       "start_over_field_m": round(y_flat + b["inrun_drop_m"] - y_field, 1),
                       "landing_start_deg": round(land[0][2], 1), "landing_28deg_from_lip_m": round(x28[0], 1),
                       "landing_38deg_from_lip_m": round(xe, 1), "landing_foot_from_lip_m": round(u_foot, 1),
                       "soft_ms": [round(v_k, 2), round(land[-1][3], 2)],
                       "table": jump_table(P, b["takeoff_deg"], speeds)}}


def clearance(f, S, runs, step=2.0):
    """Over a feature's top, every `step` m along and across: anything within HEAD_M over the snow (it
    would stop a rider), and the highest surface under it."""
    P = np.asarray(f["profile"], float)
    a, b = f["across"]
    over, under = [], -1e9
    for u in np.arange(P[0, 0] + 0.1, P[-1, 0], step):
        for v in np.linspace(a + 0.1, b - 0.1, max(int((b - a) / step), 1) + 1):
            x, z = frame_xz(f["frame"], u, v, runs)[0]
            y = top_y(f, u, v)
            hit, gid = S.down_on(x, z, y + HEAD_M)
            if np.isfinite(hit) and hit > y + 0.05:
                over.append({"u": round(float(u), 1), "v": round(float(v), 1), "over_snow_m": round(hit - y, 2),
                             "what": S.names[gid]})
            h = S.down(x, z, y - 0.05)
            if np.isfinite(h) and u <= 0.0:
                under = max(under, h - y)
    return {"in_the_way": over, "highest_under_inrun_m": round(under, 2)}


def survey(m, ground, runs, course, s0, s1, step=10.0, reach=20.0):
    """The open width across a course every `step` m: from the line's snow out to each side, to the first
    of a wall or bank a level ray 1 m over the snow meets (terrain, buildings, models), a drop of 1.5 m
    under the snow, a trunk within 1 m of the cross line, or a street spot's collider; at most `reach`."""
    r51 = load("51_runs")
    run = runs[course]
    pts = run.at(np.arange(s0, s1 + 0.1, step))
    S = r51.Surface(m, utm(pts[:, [0, 2]]), pad=reach + 20.0)
    obs = Obstacles(m, pts[:, [0, 2]])
    import open3d as o3d
    rows = []
    for t in np.arange(s0, s1 + 0.1, step):
        p = run.at(t)[0]
        rt = right_of(run.direction(t))[0]
        y0 = S.down(p[0], p[2], p[1] + 0.5)
        row = {"s": round(float(t), 1)}
        for side, key in ((-1.0, "left"), (1.0, "right")):
            dirn = np.array([rt[0] * side, 0.0, rt[1] * side])
            ray = np.array([[p[0], y0 + 1.0, p[2], *dirn]], np.float32)
            hit = S.scene.cast_rays(o3d.core.Tensor(ray))
            d_wall = float(hit["t_hit"].numpy()[0])
            what = S.names[int(hit["geometry_ids"].numpy()[0])] if np.isfinite(d_wall) else ""
            free, why = min(d_wall, reach), (what.split("/")[-1].replace(".glb", "") if d_wall < reach else "")
            vs = np.arange(0.5, reach + 0.01, 0.5)
            q = p[[0, 2]] + np.outer(vs * side, rt)
            gy = ground.at(q[:, 0], q[:, 1])
            drop = np.nonzero(gy < y0 - 1.5)[0]
            if len(drop) and vs[drop[0]] < free:
                free, why = float(vs[drop[0]]), "drop"
            tr = obs.trunks.r
            if len(tr):
                rel = tr[:, [0, 2]] - p[[0, 2]]
                along = np.abs(rel @ run.direction(t)[0])
                across = rel @ rt * side
                k = (along < 1.0) & (across > 0.0)
                if k.any() and float(np.min(across[k] - tr[k, 3])) < free:
                    free, why = float(np.min(across[k] - tr[k, 3])), "trunk"
            cross = LineString([p[[0, 2]], p[[0, 2]] + rt * side * reach])
            for i, kind, ln in obs.spots:
                x = cross.intersection(ln)
                if not x.is_empty:
                    dd = min(float(np.hypot(*(np.asarray(g.coords[0]) - p[[0, 2]]))) for g in getattr(x, "geoms", [x]))
                    if dd < free:
                        free, why = dd, f"{kind} {i}"
            row[key], row[key + "_edge"] = round(free, 1), why
        row["width"] = round(row["left"] + row["right"], 1)
        rows.append(row)
    w = np.array([r["width"] for r in rows])
    return {"course": course, "s": [s0, s1], "step_m": step, "reach_m": reach,
            "width_m": {"p10": round(float(np.percentile(w, 10)), 1), "median": round(float(np.median(w)), 1),
                        "p90": round(float(np.percentile(w, 90)), 1), "min": round(float(w.min()), 1)},
            "share_at_least": {str(k): round(float((w >= k).mean()), 2) for k in (20, 30)},
            "stations": rows}


ADMIRAL, KINNEAR = "Admiral to Alki Beach", "Kinnear Park to Elliott Avenue"
# The event courses: the stretches of the runs game_loop_courses.py fits to FIS's Level A cross and
# slopestyle courses (docs/GAME_LOOP.md), and the big air from its in-run's top to its finish.
COURSES = [{"name": "Lumen Field big air", "event": "big air", "feature": "lumen_big_air"},
           {"name": "Admiral Way cross", "event": "cross", "run": ADMIRAL, "s0": 0.0, "s1": 1300.0,
            "track_m": 20.0},           # FIS ICR 5102.1.2.1: a 20 m track
           {"name": "Kinnear Park slopestyle", "event": "slopestyle", "run": KINNEAR, "s0": 0.0, "s1": 700.0,
            "track_m": 30.0}]           # FIS ICR 3102.3.1: 30 m wide
# The speeds the course gives: the autopilot's speed at each place on the run before these features
# (tools/test_runs.gd's trace of both runs, 2026-10-24, on main at 7baf861), m/s.
SLOPESTYLE = [
    ("kinnear_kicker_1", "kicker", dict(s=358.0, v_toe=11.3)),
    ("kinnear_kicker_2", "kicker", dict(s=405.0, v_toe=15.5)),
    ("kinnear_box", "box", dict(s=484.0)),
    ("kinnear_kicker_3", "kicker", dict(s=566.0, v_toe=12.2)),
]
# Berms: the bank starts 2 m inside the line and reaches `width` across to the outside of the turn, clear
# of the street trees and the street's edge (the open widths below).
CROSS = [
    ("admiral_berm_1", "berm", dict(s0=365.0, s1=465.0, v=15.5, width=8.5, ramp=10.0)),
    ("admiral_jump_1", "jump", dict(s=548.0, v_toe=18.6)),
    ("admiral_berm_2", "berm", dict(s0=638.0, s1=730.0, v=17.0, width=10.0, ramp=10.0)),
    ("admiral_jump_2", "jump", dict(s=748.0, v_toe=16.9)),
    ("admiral_rollers", "rollers", dict(s0=795.0, v=23.0)),
    ("admiral_berm_3", "berm", dict(s0=1055.0, s1=1140.0, v=19.0, width=10.0, ramp=10.0)),
    ("admiral_berm_4", "berm", dict(s0=1147.0, s1=1178.0, v=9.0, width=9.0, ramp=8.0)),
]
# Kickers and jumps are sized for the speed the course gives, +-2.5 m/s, taking off as steeply as the site
# allows under a 3.5 m lip, from FIS's big-air minimum of 25° (ICR 3102.4.1) down; their landings fall at
# most 35° (slopestyle) and 30° (cross, where racers stay near the snow).
KICKER = dict(band=(2.5, 2.5), width=8.0, stop_deg=35.0, steeper_deg=10.0, r_toe=8.0, r_foot=10.0)
JUMP = dict(band=(2.5, 2.5), width=10.0, stop_deg=30.0, steeper_deg=10.0, r_toe=12.0, r_foot=15.0)


def build(name, kind, p, run, ground):
    if kind in ("kicker", "jump"):
        return tabletop(name, "slopestyle" if kind == "kicker" else "cross", run, p["s"], ground, v_toe=p["v_toe"],
                        **(KICKER if kind == "kicker" else JUMP))
    if kind == "berm":
        return berm(name, run, p["s0"], p["s1"], ground, v=p["v"], inside=2.0, width=p["width"], ramp=p["ramp"])
    if kind == "rollers":
        return rollers(name, run, p["s0"], ground, n=4, height=1.0, v=p["v"] + 2.0, width=10.0)
    return box(name, run, p["s"], ground, height=0.5, ramp=3.0, length=10.0, width=1.0)


def main():
    t0 = time.time()
    m = json.loads((GAME / "manifest.json").read_text())
    ground = Ground(m)
    runs = {c["name"]: Run(c) for c in m["courses"] if c.get("kind") == "hand-picked"}
    r51 = load("51_runs")
    report = {"features": {}, "streets": {}}
    feats = []
    for course, specs in ((KINNEAR, SLOPESTYLE), (ADMIRAL, CROSS)):
        run = runs[course]
        for name, kind, p in specs:
            f = build(name, kind, p, run, ground)
            feats.append(f)
        print(f"{course}: {len(specs)} features in {time.time() - t0:.1f}s", flush=True)
    lumen = None
    for f in feats:
        f["outline"] = outline(f, runs)
    xz = np.vstack([np.asarray(f["outline"].exterior.coords) for f in feats])
    obstacles = Obstacles(m, xz)
    for f in feats:
        report["features"][f["id"]] = {"in_footprint": obstacles.hits(f.pop("outline"))}
    # The big air, in Lumen Field.
    m_lumen = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["osm_way_id"]).to_crs(CRS)
    pitch = m_lumen[m_lumen.osm_way_id == LUMEN_PITCH].geometry.iloc[0]
    S = r51.Surface(m, np.asarray(pitch.envelope.exterior.coords), pad=120.0)
    lumen = big_air(S)
    report["features"][lumen["id"]] = {"clearance": clearance(lumen, S, runs)}
    feats.insert(0, lumen)
    print(f"big air in {time.time() - t0:.1f}s", flush=True)
    for c in COURSES:
        if "run" in c:
            report["streets"][c["name"]] = survey(m, ground, runs, c["run"], c["s0"], min(c["s1"], runs[c["run"]].length))
            print(f"{c['name']}: open width {report['streets'][c['name']]['width_m']} in {time.time() - t0:.1f}s", flush=True)
    out = {"about": "Built features (pipeline/features.py): the frames, profiles and banks tools/build_scene.gd "
                    "builds as collision (scripts/features.gd), and the event courses on them.",
           "physics": {"g": G, "mass_kg": MASS, "rho": RHO, "cda_air_m2": CDA_UP, "mu": MU, "dt_s": DT,
                       "efh_clean_m": EFH_CLEAN},
           "courses": COURSES,
           "streets": {k: {key: v[key] for key in ("width_m", "share_at_least", "step_m", "reach_m")}
                       for k, v in report["streets"].items()},
           "features": feats}
    (GAME / "features.json").write_text(json.dumps(out, indent=1))
    (OUT / "features_report.json").write_text(json.dumps(report, indent=1))
    for f in feats:
        d = {k: v for k, v in f.get("design", {}).items() if k != "table"}
        print(f"{f['id']:18} {f['type']:8} {len(f['profile']):4} pts  {d}")
        for r in f.get("design", {}).get("table", []):
            print("     ", r)
        print("     ", report["features"][f["id"]])
    print(f"wrote {GAME / 'features.json'} in {time.time() - t0:.1f}s")


if __name__ == "__main__":
    main()
