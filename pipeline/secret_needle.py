"""The Space Needle (task E5): up an elevator on the outside of its core, round the outer observation deck at 520 ft,
and down another elevator to the ground.

`python secret_needle.py` builds it on a built map (`make needle`): the Needle's shell with the deck's band and the two
shafts cut (game/assets/space_needle.glb, as 50_export_engine.space_needle() writes it in a city build), its inside
(game/assets/needle_interior.glb) and its entry in game/secrets.json, read by scripts/secrets.gd when the map loads.
Nothing in the scene or the manifest changes, so no scene needs building again. It reads the Needle's lidar fit
(data/out/space_needle_profile.json) and the engine's heights (data/out/engine/heights.exr), so a city build that moves
either needs it again (tools/pipeline.sh runs it after them). `python secret_needle.py --verify` checks that the deck
keeps inside the shell's top house, that the shell with its cuts gets the same 64_verify_models ray check as before
them, that nothing round the base stands in the way in or out, and that course.locate() can't mistake one stretch of the
line for another where it passes over itself.

Laid out round the Needle's axis (45_space_needle.py's fit to its own returns): bearings clockwise from north and radii
out from the axis. Each car has its own block frame (secretkit.Frame): A out from the axis along the car's bearing, B
clockwise round it, heights in Godot metres; the deck is drawn in the axis frame, A east and B south.

Figures and where they come from:
  The deck's height      520 ft above the ground: "48 open-air, all-glass panels on the outer observation deck 520 feet
                         above ground" (Space Needle, Fact Sheet: The New Experiences, 2018,
                         https://www.spaceneedle.com/wp-content/uploads/2018/07/Fact-Sheet-New-Experiences.pdf); "an
                         observation deck 520 ft (160 m) above ground" (Wikipedia, Space Needle)
  The ride               "taking guests from the ground to the Observation Level in about 41 seconds" at "up to 10 miles
                         per hour" (Space Needle, FAQ, https://www.spaceneedle.com/faq); "Elevators take visitors to an
                         observation deck 520 ft (160 m) above ground in 41 seconds" (Wikipedia); 800 ft a minute and 43 s
                         (Space Needle, Facts, https://spaceneedle.com/facts-1)
  The elevators          "the landmark's three elevators" (Space Needle, Renovation Facts, 2018,
                         https://www.spaceneedle.com/wp-content/uploads/2018/08/Space-Needle-Renovation-Factsv3.pdf);
                         "double deck, all-glass, outdoor elevators" on "the tower's open-air core" (Space Needle, Elevator
                         Fact Sheet, https://www.spaceneedle.com/elevator-fact-sheet)
  The outer deck's glass "48 Panels of glass around the outer observation deck", each "11 Feet of glass ... measured
                         vertically", "7 Feet of glass ... measured horizontally", "2.5 Inch thickness" (Renovation Facts);
                         "tilted open-air glass walls" (Fact Sheet: The New Experiences). 48 panels of 7 ft close round a
                         ring 16.31 m from the axis to their corners
  The Skyrisers          "24 glass benches called Skyrisers", "seven foot-long", "Affixed to every other slanted glass
                         wall" (Fact Sheet: The New Experiences)
  The top house's width  "The tower is 138 ft (42 m) wide" (Wikipedia), against the lidar's lathe, 43.8 m at its widest

The tower stretch. The shell stands twice as tall as in life (config.structure_scale at the tower scale, 2), so the
deck, 520 ft over the ground in life, is 317 m over the engine's ground at the Needle's foot, where the top house is. Its
height and the ride's time are kept, and the stretch goes into the elevators' speed: 317 m in 41 s is 7.8 m/s, where
800 ft a minute is 4.06 m/s and 10 mph 4.47 m/s. The deck's own heights (its glass, its ceiling) are true, as each
secret building's floors are.

The way down. A run has to end on the ground, and a visitor comes down as they went up, by elevator: a second car, on
the core's next face, takes the rider down from the deck and lets it out at the foot of the core, and the run ends
19 m out on the snow.

The line. Each car is ridden straight through along the core's face, clockwise, in by one side and out by the other:
the autopilot looks 4 m and more ahead of itself (autopilot.gd), so past a car's middle the line has to go on the way
the rider comes in, or it steers off before the car takes it. Every stretch of the line on the snow stays inside the
deck's ring in plan, and where the ring passes over it, the two are more than 60 m apart along the run, which is how far
course.locate() looks either side of where the rider was; nearer, a rider a metre or two off the ring was found on the
snow below and the autopilot turned back (the second try at this run).

Choices with no source, because a skier needs them: which of the core's three faces each car runs on (the up car on the
face nearest north, towards the Queen Anne run, and the down car on the next face round anticlockwise; the third car is
not built); the cars 4.8 by 5.0 m and 3.0 m tall, with no glass (the game's paint is opaque, so the walls are left out
and only the frame is drawn); a slab at each car's foot and a ramp of snow onto it; the run's start 7 m along the core's
face from the up car, short of the leg beyond it, and its end a left turn out between the down car and the next leg;
the deck one floor from the core out to the glass, with the indoor observation level's own glass wall left out, so that
a lane 5.8 m wide (the autopilot's) fits on it; a lap and a fifth round it on a line 13 m from the axis, with turns of
5 m onto it and off it; a ceiling 0.1 m over the glass; the glass's tilt, 14 degrees as press reports give it, though no
Space Needle document does.
"""
import json
import math
import os
import sys
import time
from pathlib import Path

import numpy as np

os.environ["OPENCV_IO_ENABLE_OPENEXR"] = "1"
import cv2  # noqa: E402

import secretkit  # noqa: E402
from config import ROOT, structure_scale  # noqa: E402
from lidarkit import SNOW  # noqa: E402
from meshkit import export_glb, merge  # noqa: E402
from secretkit import ASSETS, FT, Frame, quads  # noqa: E402

GLB = "res://assets/needle_interior.glb"
SHELL = ASSETS / "space_needle.glb"
ID = "space_needle"

# ------------------------------------------------------------------ figures ----
DECK_M = 520 * FT                   # the outer observation deck over the ground (Fact Sheet: The New Experiences)
LIFT_S = 41.0                       # the ride, the ground to the observation level (Space Needle, FAQ; Wikipedia)
LIFT_FPM_MS = 800 * FT / 60         # 800 ft a minute (Space Needle, Facts): 4.06 m/s
LIFT_MPH_MS = 10 * 1609.344 / 3600  # "up to 10 miles per hour" (FAQ): 4.47 m/s
GLASS_N = 48                        # panels round the outer deck (Renovation Facts)
GLASS_W = 7 * FT                    # each panel, measured horizontally
GLASS_H = 11 * FT                   # and vertically
GLASS_T = 2.5 * 0.0254              # thick
SKYRISERS = 24                      # glass benches, one on every other panel (Fact Sheet: The New Experiences) ...
SKYRISER_L = 7 * FT                 # ... seven feet long
TOP_HOUSE_W = 138 * FT              # the Needle's width (Wikipedia)
LINE_OVER_M = 1.0   # course.gd's LINE_OVER_M: the line's points sit this far over the floor (tools/check_copies.py)
LIFT_SETTLE_S = 0.6                 # secrets.gd's LIFT_SETTLE_S: the car stands the rider in its middle first

# --------------------------------------------------------------------- plan ----
GLASS_R = GLASS_W / (2 * math.sin(math.pi / GLASS_N))   # 16.31 m: the ring the 48 panels close round, to their corners
GLASS_TILT = math.radians(14.0)     # outwards at the top: press reports, no Space Needle document
SEG = 96                            # the deck's rings
CAR_GAP = 0.06                      # m between the core and a car's back
CAR_D, CAR_W, CAR_H = 4.8, 5.0, 3.0  # a car: out from the core, across, tall
CAR_FLOOR = 0.03                    # its floor over the landing's (as the library's)
SLAB = 0.5                          # the deck's floor
CEIL_OVER = 0.1                     # the ceiling over the glass's top
LINE_R = 13.0                       # the line round the deck: 2.9 m either side of it clears the cars' landings and the glass
TURN_R = 5.0                        # the turns onto it and off it
START_B = 7.0                       # the run starts this far along the core's face from the up car's middle, short of the leg
EXIT_B, EXIT_R = 3.0, 5.0           # out of the down car's far side, then a left turn out from the core ...
FINISH_A = 19.0                     # ... to the finish this far out, short of a street tree (verify())
RAMP_L = 3.0                        # the snow up onto a car's slab
DOOR_H = 2.6                        # the landing door at the up car's foot
LAMP_R = 9.5

# ---------------------------------------------------------------- colours ----
WHITE = (232, 234, 236)             # 50_export_engine.space_needle_mesh's
DECK = (132, 132, 128)
CEILING = (226, 226, 220)
GLASS_EDGE = (168, 204, 196)
SHOE = (70, 72, 74)
SKYRISER = (150, 190, 186)
CAR_FRAME = (196, 160, 72)
CAR_DECK = (60, 52, 46)
RAIL = (120, 122, 120)
LANDING = (92, 92, 90)
DOOR = (184, 150, 80)


def _export():
    """50_export_engine, whose name a plain import can't take."""
    import importlib.util
    spec = importlib.util.spec_from_file_location("export_engine", ROOT / "pipeline" / "50_export_engine.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def axis_frame(nd):
    """A east and B south from the Needle's axis: (A, y, B) is Godot's (x, y, z) less the axis."""
    return Frame(nd["axis_en"], (1.0, 0.0), (0.0, -1.0))


def car_frame(nd, bearing):
    """A out from the axis along the bearing, B clockwise round it."""
    b = math.radians(bearing)
    return Frame(nd["axis_en"], (math.sin(b), math.cos(b)), (math.sin(b + math.pi / 2), math.cos(b + math.pi / 2)))


def polar(r, bearing):
    """The axis frame's (A, B) at radius r and bearing (degrees)."""
    t = np.radians(bearing)
    return np.asarray(r) * np.sin(t), -np.asarray(r) * np.cos(t)


def shell_r(nd, y):
    """The shell's radius at Godot height y over the top house's underside: its lathe rows, read up from the waist."""
    rows = np.array(nd["rows"][1:])
    return np.interp(y, rows[:, 0], rows[:, 1], left=np.nan, right=0.0)


def core_at(core, bearing):
    """How far from the axis the shell's core (meshkit.lathe, 48 sides, its corners at bearings k 7.5) stands at a bearing."""
    off = math.radians(bearing % 7.5 - 3.75)
    return core * math.cos(math.radians(3.75)) / math.cos(off)


def cone_y(nd, r):
    """The top house's underside at radius r (out from the waist): where a shaft goes in."""
    rows = np.array(nd["rows"][1:3])
    return np.interp(r, rows[:, 1], rows[:, 0])


class Terrain:
    """The engine's terrain, from heights.exr (engine y on Terrain3D's 2 m grid), read bilinearly as get_height() does,
    as secret_underground.Terrain."""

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


class Plan:
    """Where everything goes and how high. Without the manifest m (a city build's export cuts the shell before it writes
    one), the cars' landings, which stand on the terrain, are left out."""

    def __init__(self, nd, m=None):
        self.nd, self.m = nd, m
        self.f0 = axis_frame(nd)
        self.core = nd["core"]
        self.a0, self.a1 = self.core + CAR_GAP, self.core + CAR_GAP + CAR_D
        self.ac = (self.a0 + self.a1) / 2
        # The cars in the gaps between the leg pairs: up on the face nearest north, down on the next one anticlockwise,
        # so the deck's line, which goes clockwise, rides two thirds of the way round to it before its extra lap.
        gaps = sorted((b + 60.0) % 360.0 for b in nd["leg_bearings_deg"])
        self.up = min(gaps, key=lambda g: min(g, 360.0 - g))
        self.down = (self.up - 120.0) % 360.0
        self.fu, self.fd = car_frame(nd, self.up), car_frame(nd, self.down)
        self.y_deck = nd["ground_y"] + nd["s"] * DECK_M
        self.y_ceil = self.y_deck + GLASS_H + CEIL_OVER
        rows = np.array(nd["rows"][1:])
        above = rows[(rows[:, 0] > self.y_deck) & (rows[:, 0] < self.y_deck + 4.0)]
        self.y_halo = float(above[np.argmin(above[:, 1]), 0])     # the halo's inner edge over the deck: the band's top
        self.y_band = self.y_deck - SLAB                            # and its foot
        self.r_ceil = float(shell_r(nd, self.y_ceil)) * math.cos(math.pi / 48) - 0.2
        self.r_floor = GLASS_R + 0.25
        assert self.r_ceil > GLASS_R + GLASS_H * math.tan(GLASS_TILT) + 0.2, "the glass's top meets the shell"
        assert self.y_halo > self.y_deck + 1.8, "no headroom under the halo"
        # Each car's landing at its foot: a slab level with the highest snow under it, a little proud.
        self.y_base = {}
        if m is None:
            return
        self.t = Terrain(m)
        for key, f in (("up", self.fu), ("down", self.fd)):
            a, b = np.meshgrid(np.linspace(self.a0, self.a1, 25), np.linspace(-CAR_W / 2, CAR_W / 2, 26))
            V = f.xyz(a.ravel(), b.ravel(), np.zeros(a.size))
            self.y_base[key] = float(self.t.at(V[:, 0], V[:, 2]).max()) + 0.05

    def ground(self, f, a, b):
        V = f.xyz(np.atleast_1d(a), np.atleast_1d(b), np.zeros(np.size(a)))
        return self.t.at(V[:, 0], V[:, 2])

    def ramp_side(self, key):
        """Which side of a car's slab its ramp of snow runs off: the side the rider comes in by at the up car's foot (-B)
        and goes out by at the down car's (+B)."""
        return -1.0 if key == "up" else 1.0

    def floor_at(self, key, a, b):
        """The floor at (a, b) in a car's frame at its foot: its slab, the ramp of snow onto it, or the snow."""
        f = self.fu if key == "up" else self.fd
        y = self.y_base[key]
        g = float(self.ground(f, a, b)[0]) + 0.01
        if not self.a0 <= a <= self.a1:
            return g - 0.01
        side = self.ramp_side(key)
        u = b * side - CAR_W / 2                  # metres out from the slab's edge on the ramp's side
        if u <= 0.0 and abs(b) <= CAR_W / 2:
            return y
        if 0.0 < u < RAMP_L:
            g_end = float(self.ground(f, a, side * (CAR_W / 2 + RAMP_L))[0]) + 0.01
            return max(y + (g_end - y) * u / RAMP_L, g)
        return g - 0.01


# ----------------------------------------------------------- the shell's cuts ----

def band_cut(mesh, y_lo, y_hi, r_min, axis_xz):
    """The mesh with the band y_lo..y_hi taken out of its wall where that stands more than r_min from the axis: the deck's
    view out under the halo. Faces across the band are clipped at its edges."""
    V, F = np.asarray(mesh.vertices), np.asarray(mesh.faces)
    C = np.asarray(mesh.visual.vertex_colors, float)
    W = np.hstack([V, C])
    tri = W[F]
    r = np.hypot(tri[..., 0] - axis_xz[0], tri[..., 2] - axis_xz[1])
    y = tri[..., 1]
    near = (r.min(axis=1) > r_min) & (y.max(axis=1) > y_lo) & (y.min(axis=1) < y_hi)
    kept = [tri[~near]]
    for t in tri[near]:
        for n, d in ((np.array([0.0, 1.0, 0.0]), y_lo), (np.array([0.0, -1.0, 0.0]), -y_hi)):
            ins, _ = secretkit._clip(t, n, d)
            if len(ins) >= 3:
                kept.append(np.array(secretkit._fan(ins)))
    ts = np.vstack(kept).reshape(-1, W.shape[1])
    return ts[:, :3], np.arange(len(ts)).reshape(-1, 3), ts[:, 3:]


def shaft_boxes(pl):
    """Each car's shaft through the top house's underside, as a secretkit.cut box in its frame: the box from just off the
    core (so the core keeps its wall) out past the car."""
    a_in, a_out = pl.core + 0.01, pl.a1 + 0.1
    y0 = pl.nd["house_y"] - 0.5
    y1 = float(cone_y(pl.nd, math.hypot(a_out, CAR_W / 2 + 0.1))) + 0.5
    return [(f, ((a_in + a_out) / 2, (a_out - a_in) / 2, -CAR_W / 2 - 0.1, CAR_W / 2 + 0.1, y0, y1)) for f in (pl.fu, pl.fd)]


def cut_shell(mesh, nd):
    """The Needle's shell (50_export_engine.space_needle_mesh) with the deck's band and the two shafts cut out."""
    pl = Plan(nd)
    x, _, z = pl.f0.xyz([0.0], [0.0], [0.0])[0]
    mesh = merge([band_cut(mesh, pl.y_band, pl.y_halo, pl.r_floor, (x, z))])
    for f, bx in shaft_boxes(pl):
        kept, _ = secretkit.cut(mesh, f, bx)
        mesh = merge([kept])
    return mesh


# ------------------------------------------------------------ mesh pieces ----

def ring(f, r0, r1, y, rgb, up=True, seg=SEG):
    """An annulus at y between radii r0 and r1 round the axis (f the axis frame), facing up or down."""
    t = np.linspace(0.0, 360.0, seg + 1)
    a0, b0 = polar(r0, t)
    a1, b1 = polar(r1, t)
    P = [[(a0[i], b0[i], y), (a1[i], b1[i], y), (a1[i + 1], b1[i + 1], y), (a0[i + 1], b0[i + 1], y)] for i in range(seg)]
    return quads(f, P, (0, 0, 1 if up else -1), rgb)


def drum(f, r, y0, y1, rgb, out=True, seg=48, offset=0.0):
    """A cylinder of radius r from y0 to y1, facing out (or in), its corners at bearings offset + k 360/seg."""
    t = np.linspace(0.0, 360.0, seg + 1) + offset
    a, b = polar(r, t)
    mid = np.radians((t[:-1] + t[1:]) / 2)
    P = [[(a[i], b[i], y0), (a[i + 1], b[i + 1], y0), (a[i + 1], b[i + 1], y1), (a[i], b[i], y1)] for i in range(seg)]
    s = 1.0 if out else -1.0
    want = np.column_stack([s * np.sin(mid), -s * np.cos(mid), np.zeros(seg)])
    return quads(f, P, want, rgb)


def block(f, a0, a1, b0, b1, y0, y1, rgb, bottom=True):
    """A box seen from outside (secret_suzzallo.block's)."""
    P = [[(a0, b0, y1), (a1, b0, y1), (a1, b1, y1), (a0, b1, y1)],
         [(a0, b0, y0), (a0, b1, y0), (a0, b1, y1), (a0, b0, y1)], [(a1, b0, y0), (a1, b1, y0), (a1, b1, y1), (a1, b0, y1)],
         [(a0, b0, y0), (a1, b0, y0), (a1, b0, y1), (a0, b0, y1)], [(a0, b1, y0), (a1, b1, y0), (a1, b1, y1), (a0, b1, y1)]]
    want = [(0, 0, 1), (-1, 0, 0), (1, 0, 0), (0, -1, 0), (0, 1, 0)]
    if bottom:
        P.append([(a0, b0, y0), (a1, b0, y0), (a1, b1, y0), (a0, b1, y0)])
        want.append((0, 0, -1))
    return quads(f, P, want, rgb)


def glass(pl):
    """The 48 panels: their faces, for collision only (facing the deck), and what is drawn of them, their edges and feet,
    since the game's paint is opaque; and the 24 Skyrisers on every other one. Returns (panes, edges)."""
    f, y0, y1 = pl.f0, pl.y_deck, pl.y_deck + GLASS_H
    lean = GLASS_H * math.tan(GLASS_TILT)
    t = np.arange(GLASS_N + 1) * 360.0 / GLASS_N
    panes, edges, seats = [], [], []
    for i in range(GLASS_N):
        mid = math.radians((t[i] + t[i + 1]) / 2)
        out = np.array([math.sin(mid), -math.cos(mid)])
        foot = [np.array(polar(GLASS_R, t[i])), np.array(polar(GLASS_R, t[i + 1]))]
        top = [q + out * lean for q in foot]
        inward = (-out[0], -out[1], 0.0)
        panes.append(([(*foot[0], y0), (*foot[1], y0), (*top[1], y1), (*top[0], y1)], inward))
        u = (foot[1] - foot[0]) / np.linalg.norm(foot[1] - foot[0])
        k = 0.012                                                   # the drawn edges stand this far in from the face
        e0, e1 = foot[0] - out * k, foot[1] - out * k
        t0, t1 = top[0] - out * k, top[1] - out * k
        edges.append(([(*(t0 + (e0 - t0) * 0.02), y1 - GLASS_H * 0.02), (*(t1 + (e1 - t1) * 0.02), y1 - GLASS_H * 0.02),
                       (*t1, y1), (*t0, y1)], inward, GLASS_EDGE))          # the top edge
        edges.append(([(*e0, y0), (*e1, y0), (*(e1 + (t1 - e1) * 0.03), y0 + GLASS_H * 0.03),
                       (*(e0 + (t0 - e0) * 0.03), y0 + GLASS_H * 0.03)], inward, SHOE))   # the shoe it stands in
        w = GLASS_T / 2
        edges.append(([(*(e0 + u * w), y0), (*(e0 - u * w), y0), (*(t0 - u * w), y1), (*(t0 + u * w), y1)], inward, GLASS_EDGE))
        if i % 2 == 0:                                              # a Skyriser, 7 ft along the panel, leaning on it
            c = (foot[0] + foot[1]) / 2 - out * 0.3
            half = SKYRISER_L / 2
            q = [c - u * half - out * 0.25, c + u * half - out * 0.25, c + u * half + out * 0.25, c - u * half + out * 0.25]
            seats.append(([(*q[0], y0 + 0.45), (*q[1], y0 + 0.45), (*q[2], y0 + 0.45), (*q[3], y0 + 0.45)], (0, 0, 1)))
            seats.append(([(*q[0], y0), (*q[1], y0), (*q[1], y0 + 0.45), (*q[0], y0 + 0.45)], inward))
    pane_part = quads(f, [p for p, _ in panes], [w_ for _, w_ in panes], (200, 220, 216))
    edge_part = quads(f, [p for p, _, _ in edges], [w_ for _, w_, _ in edges], np.array([c for _, _, c in edges], float))
    seat_part = quads(f, [p for p, _ in seats], [w_ for _, w_ in seats], SKYRISER)
    return pane_part, [edge_part, seat_part], len(seats) // 2


def car(f, a0, a1, y, open_sides):
    """A car's frame, standing at y: floor, roof, corner posts and, on its closed sides, a rail and mullions. open_sides:
    which of "a0", "a1", "b0", "b1" it is ridden through."""
    b0, b1 = -CAR_W / 2, CAR_W / 2
    yf, yr = y + CAR_FLOOR, y + CAR_FLOOR + CAR_H
    p = 0.07
    parts = [block(f, a0, a1, b0, b1, yf - 0.18, yf, CAR_DECK), block(f, a0, a1, b0, b1, yr, yr + 0.25, CAR_FRAME)]
    for a in (a0 + p, a1 - p):
        for b in (b0 + p, b1 - p):
            parts.append(block(f, a - p, a + p, b - p, b + p, yf, yr, CAR_FRAME, bottom=False))
    for side in ("a0", "a1", "b0", "b1"):
        if side in open_sides:
            continue
        if side[0] == "a":
            a = a0 + p if side == "a0" else a1 - p
            parts.append(block(f, a - 0.03, a + 0.03, b0, b1, yf + 0.95, yf + 1.05, CAR_FRAME))
            for b in np.linspace(b0, b1, 5)[1:-1]:
                parts.append(block(f, a - 0.025, a + 0.025, b - 0.025, b + 0.025, yf, yr, CAR_FRAME, bottom=False))
        else:
            b = b0 + p if side == "b0" else b1 - p
            parts.append(block(f, a0, a1, b - 0.03, b + 0.03, yf + 0.95, yf + 1.05, CAR_FRAME))
            for a in np.linspace(a0, a1, 5)[1:-1]:
                parts.append(block(f, a - 0.025, a + 0.025, b - 0.025, b + 0.025, yf, yr, CAR_FRAME, bottom=False))
    return parts


def shaft_tube(pl, f):
    """A car's shaft inside the top house, from the underside up to the deck's slab, facing into the shaft: what shows up
    the hole from below."""
    a0, a1, b0, b1 = pl.a0 - 0.02, pl.a1 + 0.02, -CAR_W / 2 - 0.02, CAR_W / 2 + 0.02
    top = pl.y_band

    def foot(a, b):
        return float(cone_y(pl.nd, math.hypot(a, b))) + 0.05
    P, want = [], []
    for (pa, pb), (qa, qb), w in (((a0, b0), (a0, b1), (1, 0, 0)), ((a1, b0), (a1, b1), (-1, 0, 0)),
                                  ((a0, b0), (a1, b0), (0, 1, 0)), ((a0, b1), (a1, b1), (0, -1, 0))):
        P.append([(pa, pb, foot(pa, pb)), (qa, qb, foot(qa, qb)), (qa, qb, top), (pa, pb, top)])
        want.append(w)
    return quads(f, P, want, WHITE)


def rails(pl):
    """The cars' rails up the core's three faces, from the foot to the top house: the two cars' and the third's."""
    parts = []
    nd = pl.nd
    for bearing in [(b + 60.0) % 360.0 for b in nd["leg_bearings_deg"]]:
        f = car_frame(nd, bearing)
        a = pl.core + 0.02
        for b in (-1.7, 1.7):
            parts.append(quads(f, [[(a, b - 0.08, nd["base_y"] + 1.0), (a, b + 0.08, nd["base_y"] + 1.0),
                                    (a, b + 0.08, nd["house_y"]), (a, b - 0.08, nd["house_y"])]], (1, 0, 0), RAIL))
    return parts


def landing(pl, key):
    """A car's slab at its foot (collision), the ramp of snow onto it on the side it is ridden in or out by, and their
    sides down into the snow. Returns (solid, seen)."""
    f = pl.fu if key == "up" else pl.fd
    y = pl.y_base[key]
    a0, a1, b0, b1 = pl.a0, pl.a1, -CAR_W / 2, CAR_W / 2
    side = pl.ramp_side(key)
    solid, seen = [], []
    solid.append(quads(f, [[(a0, b0, y), (a1, b0, y), (a1, b1, y), (a0, b1, y)]], (0, 0, 1), LANDING))
    base = float(pl.ground(f, np.array([a1, a1]), np.array([b0, b1])).min()) - 0.4
    seen.append(quads(f, [[(a1, b0, base), (a1, b1, base), (a1, b1, y), (a1, b0, y)]], (1, 0, 0), LANDING))   # its outer face
    far = b1 if side < 0 else b0                  # the slab's side away from the ramp
    seen.append(quads(f, [[(a0, far, base), (a1, far, base), (a1, far, y), (a0, far, y)]], (0, -side, 0), LANDING))
    # The ramp: from the slab's edge down to the snow RAMP_L out along B, as a grid over the terrain.
    na, nb = 11, 7
    A = np.linspace(a0, a1, na)
    U = np.linspace(0.0, RAMP_L, nb)                          # out from the slab's edge
    B = side * (CAR_W / 2 + U)
    G = np.array([pl.ground(f, A, np.full(na, bv)) for bv in B])          # (nb, na)
    g_end = G[-1] + 0.01
    Y = np.maximum(y + (g_end[None, :] - y) * (U[:, None] / RAMP_L), G + 0.01)
    P = [[(A[i], B[j], Y[j, i]), (A[i + 1], B[j], Y[j, i + 1]), (A[i + 1], B[j + 1], Y[j + 1, i + 1]), (A[i], B[j + 1], Y[j + 1, i])]
         for j in range(nb - 1) for i in range(na - 1)]
    solid.append(quads(f, P, (0, 0, 1), SNOW))
    for i, w in ((0, (-1, 0, 0)), (na - 1, (1, 0, 0))):
        Ps = [[(A[i], B[j], G[j, i] - 0.2), (A[i], B[j + 1], G[j + 1, i] - 0.2), (A[i], B[j + 1], Y[j + 1, i]), (A[i], B[j], Y[j, i])]
              for j in range(nb - 1)]
        seen.append(quads(f, Ps, w, SNOW))
    return solid, seen


# ---------------------------------------------------------------- the line ----

def unit(bearing):
    """(east, north) of a bearing in degrees."""
    t = math.radians(bearing)
    return np.array([math.sin(t), math.cos(t)])


def deck_path(pl):
    """The line on the deck, as (east, north) from the axis, and where the ring starts and has gone a lap: on out of the up
    car's far side along the core's face, a right turn of TURN_R onto the ring, a lap and a fifth round it clockwise, a
    right turn off it onto the down car's side line, and along that into the down car. Each car is ridden straight
    through, so past a car's middle, where the autopilot looks ahead, the line goes on the way it came; and the line on
    the snow at each car's foot runs along the core's face too, inside the ring, so the deck's lap passes over it only
    where the two are more than course.locate()'s 60 m apart along the run."""
    R, rt = LINE_R, TURN_R
    sc = math.sqrt((R - rt) ** 2 - (pl.ac - rt) ** 2)    # m along a car's side line to where the turn onto the ring starts
    pu, tu, nu = pl.ac * unit(pl.up), unit(pl.up + 90.0), -unit(pl.up)
    pd, td, nd_ = pl.ac * unit(pl.down), unit(pl.down + 90.0), -unit(pl.down)
    out = [pu + tu * s for s in np.r_[np.arange(0.0, sc, 0.5), sc]]

    def turn(c, d0, d1):
        """Clockwise (a right turn) round c from the direction d0 to d1, both unit vectors, TURN_R out."""
        a0, a1 = math.atan2(d0[1], d0[0]), math.atan2(d1[1], d1[0])
        sweep = (a0 - a1) % (2 * math.pi)
        n = max(int(rt * sweep / 0.4), 2)
        return [c + rt * np.array([math.cos(a0 - sweep * k / n), math.sin(a0 - sweep * k / n)]) for k in range(1, n + 1)]
    cu = pu + sc * tu + rt * nu
    out += turn(cu, -nu, cu / np.linalg.norm(cu))
    ring_from = len(out) - 1
    cd = pd - sc * td + rt * nd_
    b0 = math.degrees(math.atan2(cu[0], cu[1]))
    b1 = math.degrees(math.atan2(cd[0], cd[1]))
    b1 = b0 + ((b1 - b0) % 360.0) + 360.0                 # on round to the down car's turn, and a lap more
    lap = None
    for b in np.r_[np.arange(b0 + 2.0, b1, 2.0), b1]:
        out.append(R * unit(b))
        if lap is None and b >= b0 + 360.0:
            lap = len(out) - 1
    out += turn(cd, cd / np.linalg.norm(cd), -nd_)
    out += [pd + td * s for s in np.r_[np.arange(-sc + 0.5, 0.0, 0.5), 0.0]]
    return np.array(out), ring_from, lap


def line_plan(pl):
    """The run's points, (Godot x, floor y, z), and where its marks fall: along the core's face on the snow into the up
    car's near side, up, round the deck, into the down car's near side, down, out of its far side, and a left turn out
    between the car and the leg beyond it to the finish."""
    f0, fu, fd = pl.f0, pl.fu, pl.fd
    pts, marks = [], {}

    def add(f, key, a, b):
        x, _, z = f.xyz([a], [b], [0.0])[0]
        pts.append((x, pl.floor_at(key, a, b), z))
    for b in np.r_[np.arange(-START_B, 0.0, 0.5), 0.0]:
        add(fu, "up", pl.ac, float(b))
    marks["lift"] = len(pts) - 1
    path, ring_from, lap = deck_path(pl)
    n0 = len(pts)
    for e, n in path:
        x, _, z = f0.xyz([e], [-n], [0.0])[0]       # the axis frame's B is south
        pts.append((x, pl.y_deck, z))
    marks["deck_ring"] = n0 + ring_from
    marks["deck_lap"] = n0 + lap
    marks["lift_down"] = len(pts) - 1
    for b in np.r_[np.arange(0.0, EXIT_B, 0.5), EXIT_B]:
        add(fd, "down", pl.ac, float(b))
        if b == CAR_W / 2:
            marks["out"] = len(pts) - 1
    for th in np.radians(np.r_[np.arange(5.0, 90.0, 5.0), 90.0]):
        add(fd, "down", pl.ac + EXIT_R - EXIT_R * math.cos(th), EXIT_B + EXIT_R * math.sin(th))
    for a in np.r_[np.arange(pl.ac + EXIT_R + 1.0, FINISH_A, 1.0), FINISH_A]:
        add(fd, "down", float(a), EXIT_B + EXIT_R)
    return np.array(pts), marks


# ------------------------------------------------------------------ build ----

def build(m, nd):
    """The inside's glb and the Needle's entry in game/secrets.json. Returns a note of what was built."""
    pl = Plan(nd, m)
    f0, fu, fd = pl.f0, pl.fu, pl.fd
    yd, yc = pl.y_deck, pl.y_ceil
    deck, seen, base, base_seen = [], [], [], []

    # The deck: its floor and slab, the core up through it as below (48 sides, as the shell's), the ceiling, the glass and
    # the Skyrisers.
    deck.append(ring(f0, pl.core, pl.r_floor, yd, DECK))
    seen.append(ring(f0, pl.core, pl.r_floor, yd - SLAB, DECK, up=False))
    seen.append(drum(f0, pl.r_floor, yd - SLAB, yd, DECK, seg=SEG))
    deck.append(drum(f0, pl.core, yd, yc, WHITE))
    deck.append(ring(f0, pl.core, pl.r_ceil, yc, CEILING, up=False))
    panes, edges, n_seats = glass(pl)
    seen += edges
    for f in (fu, fd):
        seen.append(shaft_tube(pl, f))
    seen += rails(pl)

    # The cars' landings at their feet, and the landing door the up car is found by.
    for key in ("up", "down"):
        s_, v_ = landing(pl, key)
        base += s_
        base_seen += v_
    yb = pl.y_base["up"]
    da0, da1, db = pl.a0 + 0.25, pl.a1 - 0.25, -CAR_W / 2    # the door across the up car's near side
    door = quads(fu, [[(da0, db - 0.03, yb), (da1, db - 0.03, yb), (da1, db - 0.03, yb + DOOR_H), (da0, db - 0.03, yb + DOOR_H)],
                      [(da0, db - 0.01, yb), (da1, db - 0.01, yb), (da1, db - 0.01, yb + DOOR_H), (da0, db - 0.01, yb + DOOR_H)]],
                 [(0, -1, 0), (0, 1, 0)], DOOR)
    for a in (da0 - 0.12, da1):                             # its frame: two posts and a lintel
        base_seen.append(block(fu, a, a + 0.12, db - 0.12, db, yb, yb + DOOR_H + 0.12, CAR_FRAME))
    base_seen.append(block(fu, da0, da1, db - 0.12, db, yb + DOOR_H, yb + DOOR_H + 0.12, CAR_FRAME))

    # The cars, each built where it is boarded, the up car at its foot and the down car at the deck, and each ridden
    # straight through along the core's face, clockwise: in by one side and out by the other.
    car_up = car(fu, pl.a0, pl.a1, yb, ("b0", "b1"))
    car_down = car(fd, pl.a0, pl.a1, yd, ("b0", "b1"))

    meshes = {"outside_needle_deck-col": merge(deck), "outside_needle_glass-colonly": merge([panes]),
              "outside_needle_details": merge(seen), "needle_landings-col": merge(base), "needle_landings": merge(base_seen),
              "lift_up": merge(car_up), "lift_down": merge(car_down), "door_needle": merge([door])}
    export_glb(meshes, ASSETS / "needle_interior.glb")

    line, marks = line_plan(pl)
    xyz = line + np.array([0.0, LINE_OVER_M, 0.0])
    s_line = np.r_[0.0, np.cumsum(np.hypot(*np.diff(xyz[:, [0, 2]], axis=0).T))]

    def g(f, a, b, y):
        return [round(float(v), 3) for v in f.xyz([a], [b], [y])[0]]

    def v3(f, da, db):
        return [round(float(v), 4) for v in f.vec([da], [db], [0.0])[0]]
    shaft_up = yd - yb
    shaft_down = yd - pl.y_base["down"]
    speed = shaft_up / (LIFT_S - LIFT_SETTLE_S)
    speed_down = shaft_down / (LIFT_S - LIFT_SETTLE_S)
    # A panel's middle between the cars, for the rays across the deck, and the top house's widest row.
    panel = 360.0 / GLASS_N                                 # the panels' corners stand at bearings k 7.5, as the core's
    th_probe = panel * round((pl.up + 120.0) / panel) + panel / 2
    th_core = panel * round((pl.up + 180.0) / panel) + panel / 2  # across the core from the up car, clear of both cars
    rows = np.array(nd["rows"][1:])
    widest = rows[np.argmax(rows[:, 1])]
    lamps = [g(f0, *polar(LAMP_R, pl.up + 30.0 + 60.0 * i), yd + 3.0) for i in range(6)]
    figures = [
        {"what": "The deck's height over the ground, in life, m", "true": round(DECK_M, 2),
         "source": "Space Needle, Fact Sheet: The New Experiences: the outer observation deck 520 feet above ground; Wikipedia: 520 ft"},
        {"what": "The ride up, s", "true": LIFT_S,
         "source": "Space Needle, FAQ: from the ground to the Observation Level in about 41 seconds; Wikipedia: 41 seconds"},
        {"what": "The ride down, s", "true": LIFT_S, "source": "the same elevators, the other way"},
        {"what": "A glass panel of the outer deck, wide, m", "true": round(GLASS_W, 3),
         "source": "Space Needle, Renovation Facts: 48 panels round the outer deck, 7 feet measured horizontally"},
        {"what": "A glass panel of the outer deck, tall, m", "true": round(GLASS_H, 3),
         "source": "Space Needle, Renovation Facts: 11 feet measured vertically"},
        {"what": "The top house's width, m", "true": round(TOP_HOUSE_W, 2), "source": "Wikipedia, Space Needle: 138 ft (42 m) wide"},
    ]
    probe_far = 30.0
    entry = {
        "id": ID,
        "name": "Space Needle",
        "glb": GLB,
        "run": "Space Needle: the Observation Deck",
        "doors": [{"node": "door_needle", "at": g(fu, pl.ac, db, yb + 1.0), "find": g(fu, pl.ac, 0.0, yb + 0.5)}],
        "sign": {"at": g(fu, pl.ac, db - 0.3, yb + DOOR_H + 0.5), "facing": v3(fu, 0.0, -1.0)},
        "lifts": [{"node": "lift_up", "at": g(fu, pl.ac, 0.0, yb), "to": g(fu, pl.ac, 0.0, yd), "exit": v3(fu, 0.0, 1.0),
                   "speed_ms": round(speed, 4)},
                  {"node": "lift_down", "at": g(fd, pl.ac, 0.0, yd), "to": g(fd, pl.ac, 0.0, pl.y_base["down"]),
                   "exit": v3(fd, 0.0, 1.0), "speed_ms": round(speed_down, 4)}],
        "holes": [],
        "lowered": [],
        "lamps": lamps,
        "line": [[round(float(v), 3) for v in q] for q in xyz],
        "s": {key: round(float(s_line[i]), 2) for key, i in marks.items()} | {"length": round(float(s_line[-1]), 2)},
        "levels": {"ground_y": round(nd["ground_y"], 3), "ground_z": round(nd["ground_m"], 2), "shell_scale": nd["s"],
                   "deck_y": round(yd, 3), "ceiling_y": round(yc, 3), "halo_y": round(pl.y_halo, 3),
                   "base_up_y": round(yb, 3), "base_down_y": round(pl.y_base["down"], 3),
                   "lift_fpm_ms": round(LIFT_FPM_MS, 3), "lift_mph_ms": round(LIFT_MPH_MS, 3)},
        "probes": {"center": g(f0, 0.0, 0.0, nd["ground_y"]),
                   "deck": g(f0, *polar(LINE_R, th_probe), yd + 1.5),
                   "glass": {"from": g(f0, *polar(LINE_R, th_probe), yd), "to": v3(f0, *polar(1.0, th_probe)),
                             "heights": [0.3, 1.5], "panels": GLASS_N},
                   "top_house": {"y": round(float(widest[0]), 3), "from": [g(f0, *polar(probe_far, th_probe), float(widest[0])),
                                                                          g(f0, *polar(probe_far, th_probe + 180.0), float(widest[0]))]},
                   # The snow just outside each car's landing, which keeps its terrain.
                   "outside": [g(f, a, b, 0.0) for f, sd in ((fu, -1.0), (fd, 1.0)) for a, b in
                               ((pl.a1 + 1.0, -2.0), (pl.a1 + 1.0, 2.0), (pl.a1 + 1.0, sd * (CAR_W / 2 + 1.0)),
                                (pl.ac, -sd * (CAR_W / 2 + 1.0)), (pl.ac, sd * (CAR_W / 2 + RAMP_L + 1.0)))],
                   # Rides straight at a wall: where from, which way (Godot), and how far off it stands.
                   "walls": [{"what": what, "at": g(f0, *polar(r0, th), yd + 0.2), "to": v3(f0, *polar(sgn, th)), "m": round(m_, 3)}
                             for what, r0, th, sgn, m_ in (
                                 ("the outer deck's glass", 12.5, th_probe, 1.0, GLASS_R * math.cos(math.pi / GLASS_N) - 12.5),
                                 ("the core on the deck", 8.0, th_core, -1.0, 8.0 - core_at(pl.core, th_core)),
                             )] + [
                       # The core's foot, from inside the down car's landing (the up car's would take the rider up).
                       {"what": "the core at the down car's foot", "at": g(fd, pl.a1 - 0.5, 0.0, pl.y_base["down"] + 0.2),
                        "to": v3(fd, -1.0, 0.0), "m": round(pl.a1 - 0.5 - core_at(pl.core, pl.down), 3)}]},
        "figures": figures,
    }
    secretkit.write_building(entry)
    faces = {k_: int(len(v.faces)) for k_, v in meshes.items() if v is not None}
    return {
        "glb": GLB, "faces": faces, "skyrisers": n_seats, "cars_deg": [pl.up, pl.down], "glass_r": round(GLASS_R, 3),
        "deck_y": round(yd, 2), "ceiling_y": round(yc, 2), "halo_y": round(pl.y_halo, 2), "ground_y": round(nd["ground_y"], 2),
        "deck_over_ground_m": round(yd - nd["ground_y"], 1), "base_y": {k_: round(v, 2) for k_, v in pl.y_base.items()},
        "shaft_m": [round(shaft_up, 1), round(shaft_down, 1)], "speed_ms": [round(speed, 2), round(speed_down, 2)],
        "line_m": round(float(s_line[-1]), 1), "marks": {key: round(float(s_line[i]), 1) for key, i in marks.items()},
    }


# ------------------------------------------------------------------ checks ----

def verify():
    """The deck keeps inside the shell's top house; the shell with its cuts gets 64_verify_models' ray check, the same as
    before them; and nothing round the base stands in the line's way. Exits 1 if not."""
    import trimesh
    m = json.loads((ROOT / "game" / "manifest.json").read_text())
    ex = _export()
    nd = ex.space_needle_rows(m["exaggeration"], m["tower_scale"])
    pl = Plan(nd, m)
    ok = True
    # 1. Every vertex of what stands in the top house within the shell's lathe there: less than its radius at that height,
    # less its facets' sag between two of the lathe's 48 corners.
    glb = trimesh.load(ASSETS / "needle_interior.glb")
    x0, _, z0 = pl.f0.xyz([0.0], [0.0], [0.0])[0]
    worst, n, out = np.inf, 0, 0
    for name, gm in glb.geometry.items():
        if not name.startswith("outside_needle"):
            continue
        V = np.asarray(gm.vertices)
        V = V[V[:, 1] > nd["house_y"] - 0.01]                # the rails up the core stand under it
        r = np.hypot(V[:, 0] - x0, V[:, 2] - z0)
        room = shell_r(nd, V[:, 1]) * math.cos(math.pi / 48) - r
        n += len(V)
        out += int((room < 0).sum())
        worst = min(worst, float(np.nanmin(room)))
    print(f"inside the shell's top house: {n - out} of {n} vertices; the closest {worst:.3f} m inside it")
    ok &= out == 0
    # 2. The shell's ray check, against the uncut shell's.
    import tempfile
    v = {"scale": nd["s"], "ground_plane": [*nd["axis_en"], 0.0, 0.0, nd["ground_m"]]}
    import importlib.util
    spec = importlib.util.spec_from_file_location("verify_models", ROOT / "pipeline" / "64_verify_models.py")
    vm = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(vm)
    with tempfile.TemporaryDirectory() as tmp:
        uncut = os.path.join(tmp, "space_needle_uncut.glb")
        export_glb({"space_needle-col": ex.space_needle_mesh(m["exaggeration"], m["tower_scale"])}, Path(uncut))
        before = vm.check("space_needle", uncut, v, m["exaggeration"])
    after = vm.check("space_needle", SHELL, v, m["exaggeration"])
    print("the shell's ray check, cut:", json.dumps(after))
    print("                    uncut:", json.dumps(before))
    same = all(after[k_] == before[k_] for k_ in ("rays_hit", "median_abs_dz_m", "within_2m_pct"))
    print(f"  the same as before the cuts: {same}")
    ok &= bool(after["pass"]) and same
    # 3. The trees, buildings, runs, spots and features round the base, against the line in and out on the snow.
    from shapely.geometry import LineString, Point
    data = json.loads((ROOT / "game" / "secrets.json").read_text())
    entry = next(b for b in data["buildings"] if b["id"] == ID)
    line = np.asarray(entry["line"], float)
    on_snow = line[:, 1] < pl.y_deck - 10.0
    lanes = []
    for part in np.split(line, np.nonzero(np.diff(on_snow.astype(int)))[0] + 1):
        if part[0, 1] < pl.y_deck - 10.0 and len(part) > 1:
            lanes.append(LineString(part[:, [0, 2]]).buffer(2.9))
    col = m["trees"]["collision"]
    ox, oz = col["origin_xz"]
    tile = col["cells_per_tile"] * col["cell_m"]
    near_trees = []
    for i, j in {(int((x0 + dx - ox) // tile), int((z0 + dz - oz) // tile)) for dx in (-40, 40) for dz in (-40, 40)}:
        fn = ROOT / "game" / "assets" / "trees" / f"col_{i}_{j}.bin"
        if not fn.exists():
            continue
        rec = np.frombuffer(fn.read_bytes()[(col["cells_per_tile"] ** 2 + 1) * 4:], dtype=np.float32).reshape(-1, 5)
        for t in rec:
            p = Point(t[0], t[2]).buffer(float(t[3]) + 0.3)
            if any(p.intersects(ln) for ln in lanes):
                near_trees.append((round(float(t[0]), 1), round(float(t[2]), 1)))
    print(f"trees within 3.2 m of the line on the snow: {near_trees}")
    ok &= not near_trees
    import geopandas as gpd
    from config import ORIGIN_E, ORIGIN_N, OUT
    e0, n0 = nd["axis_en"]
    bl = gpd.read_file(OUT / "buildings.gpkg", bbox=(e0 - 60, n0 - 60, e0 + 60, n0 + 60))
    hit = []
    for _, row in bl.iterrows():
        for gpoly in getattr(row.geometry, "geoms", [row.geometry]):
            ringxz = np.column_stack([np.asarray(gpoly.exterior.coords)[:, 0] - ORIGIN_E, ORIGIN_N - np.asarray(gpoly.exterior.coords)[:, 1]])
            from shapely.geometry import Polygon
            if any(Polygon(ringxz).buffer(0).intersects(ln) for ln in lanes):
                hit.append(row["osm_way_id"])
    print(f"buildings in the lanes on the snow: {hit}")
    ok &= not hit
    near_runs = [c["name"] for c in m["courses"]
                 if any(any(ln.contains(Point(p[0], p[2])) for ln in lanes) for p in c["points"]
                        if abs(p[0] - x0) < 60 and abs(p[2] - z0) < 60)]
    print(f"runs through the lanes on the snow: {near_runs}")
    ok &= not near_runs
    spots = json.loads((OUT / "street_spots.json").read_text())["spots"]
    n_spots = 0
    for s in spots:
        q = np.asarray(s["utm"], float).reshape(-1, np.asarray(s["utm"]).shape[-1])[:, :2]
        n_spots += any(any(ln.contains(Point(e - ORIGIN_E, ORIGIN_N - n_)) for ln in lanes) for e, n_ in q
                       if abs(e - e0) < 60 and abs(n_ - n0) < 60)
    print(f"street spots in the lanes on the snow: {n_spots}")
    ok &= n_spots == 0
    # 4. The line passes over itself in plan (the deck over the snow at the cars' feet, the lap over its own start), and
    # course.locate() finds a rider by plan alone, within LOCATE_WINDOW m of where it was along the run. Within OFF_LINE m
    # of any point of the line, the nearest stretch inside that window is the point's own.
    wrong = locate_strays(line)
    print(f"points within {OFF_LINE} m of the line that course.locate() would put on another stretch of it: {len(wrong)}"
          + (f", the first at s {wrong[0][0]:.1f} m found at {wrong[0][1]:.1f} m" if wrong else ""))
    ok &= not wrong
    return ok


LOCATE_WINDOW = 60.0   # course.gd's locate(): the m either side of the hint it looks in
OFF_LINE = 2.5         # m off the line the check reaches: the autopilot keeps within 2.4 m of it


def locate_strays(line, step=0.5):
    """The (s, s found) of points beside the line, OFF_LINE m either side of it and on it, that course.locate()'s search
    would put on a stretch of the line more than 4 m along from their own, given their own s as the hint."""
    p = line[:, [0, 2]]
    seg = np.diff(p, axis=0)
    ln = np.hypot(seg[:, 0], seg[:, 1])
    s = np.r_[0.0, np.cumsum(ln)]
    out = []
    for t in np.arange(0.0, s[-1], step):
        i = min(int(np.searchsorted(s, t, side="right")) - 1, len(seg) - 1)
        while ln[i] < 1e-9:                                    # a shaft: no plan length
            i += 1
        q = p[i] + seg[i] * (t - s[i]) / ln[i]
        nrm = np.array([-seg[i, 1], seg[i, 0]]) / ln[i]
        near = np.nonzero((s[1:] >= t - LOCATE_WINDOW) & (s[:-1] <= t + LOCATE_WINDOW) & (ln > 1e-9))[0]
        for d in (-OFF_LINE, -OFF_LINE / 2, 0.0, OFF_LINE / 2, OFF_LINE):
            x = q + nrm * d
            u = np.clip(np.einsum("ij,ij->i", x - p[near], seg[near]) / ln[near] ** 2, 0.0, 1.0)
            dist = np.hypot(*(p[near] + seg[near] * u[:, None] - x).T)
            k = int(np.argmin(dist))
            found = s[near[k]] + u[k] * ln[near[k]]
            if abs(found - t) > 4.0:
                out.append((float(t), float(found)))
    return out


def main():
    t0 = time.time()
    m = json.loads((ROOT / "game" / "manifest.json").read_text())
    ex = _export()
    k, ts = m["exaggeration"], m["tower_scale"]
    assert abs(float(structure_scale(200.0, ts)) - ts) < 1e-9
    nd = ex.space_needle_rows(k, ts)
    export_glb({"space_needle-col": cut_shell(ex.space_needle_mesh(k, ts), nd)}, SHELL)
    note = build(m, nd)
    print(json.dumps(note, indent=1))
    print(f"the Space Needle built in {time.time() - t0:.1f}s")


if __name__ == "__main__":
    if "--verify" in sys.argv:
        sys.exit(0 if verify() else 1)
    main()
