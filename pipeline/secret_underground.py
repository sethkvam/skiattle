"""The Seattle Underground (task E4): the old sidewalk one storey under First Avenue's, past the buried storefronts of
the Pioneer Building block, between Cherry Street and James Street.

`python secret_underground.py` builds it on a built map (`make underground`): game/assets/underground_interior.glb and its
entry in game/secrets.json, read by scripts/secrets.gd when the map loads. Nothing in the scene or the manifest changes,
so no scene needs building again; it reads the engine's heights (data/out/engine/heights.exr) and the buildings
(data/out/buildings.gpkg), so a city build that moves either needs it again (tools/pipeline.sh runs it after them).
`python secret_underground.py --verify` checks that the passage keeps clear of every building, tree, run, spot,
feature and stair round it.

Laid out in a block frame on the building line of the block's First Avenue fronts (OSM ways 184253480, the Lowman
Building, and 52782046, the Pioneer Building, which stand on one line): A along it from the Lowman Building's corner on
Cherry Street towards James Street, B out from the fronts into the street, heights in Godot metres; (A, y, B) has the
handedness of Godot's (x, y, z).

Figures and where they come from:
  Its depth            One storey. After the fire of 1889 the streets were raised, "making them one story higher than the
                       old sidewalks that still ran alongside them" (the Underground Tour, History,
                       https://undergroundtour.com/history/); "In different locations, the change in grade varied from
                       several feet to one story" (Wikipedia, Seattle Underground). No source measures it here. The
                       storey is the Pioneer Building's, whose basement "had a street entrance" (D. DeCoster, HistoryLink
                       8912): 94 ft over its six storeys (Wikipedia, Pioneer Building; the National Register nomination,
                       1977: "The six-story building"), 15.7 ft, 4.78 m
  Its route            Under First Avenue's east sidewalk "between Cherry and James Street", the tour's own place, which
                       "begins beneath Doc Maynard's Public House" (https://undergroundtour.com/; Doc Maynard's is OSM
                       node 2351695651, 610 First Avenue); SDOT's map of the areaways under assessment in 2019 marks
                       both curbs of First Avenue there (Pioneer Square Areaway Assessment and Repair, fact sheet,
                       December 2019). Its length is OSM's, along the four fronts: the Lowman, the Lowman & Hanford, the
                       Howard and the Pioneer buildings
  The areaway          "a space under a sidewalk, between the street and a building that fronts on it", with a "brick
                       street wall" along the curb (SDOT, fact sheets, 2019 and 2020)
  The vault lights     "small panes of clear glass which later became amethyst-colored" in the sidewalk over it
                       (Wikipedia, Seattle Underground)
  The storefronts      "their first floor display windows and lobbies soon would become basements" (the tour, History);
                       the Pioneer Building is "sandstone at the basement and first floor" (Wikipedia)

The stretch. The ground is tripled above the shore band (config.engine_y), so a depth true in life is not true under the
engine's street: at Doc Maynard's the street is 13.4 m up in the engine and 9.0 m in life, and the old sidewalk 4.78 m
under it in life would go through engine_y to 6.5 m under the engine's. The passage keeps the storey: its floor is 4.78 m
under the engine's street, so the storefronts stand their own height and the stretch stays in the ground over the
street.

Choices with no source, because a skier needs them: a ramp down from the sidewalk north of Cherry Street and one up to
James Street, where the tour has stairs; the passage 5.8 m wide, as the library's aisle, where an areaway is the
sidewalk's width; its inner wall 1.1 m off the fronts, clear of the Pioneer Building's corner bay; a sidewalk slab 0.3 m
thick; the ramps open to the sky where the passage is less than 3 m under the street.
"""
import json
import math
import os
import sys

import numpy as np
from shapely.geometry import Point, Polygon, box
from shapely.ops import unary_union

os.environ["OPENCV_IO_ENABLE_OPENEXR"] = "1"
import cv2  # noqa: E402

import secretkit  # noqa: E402
from config import OUT, ROOT, engine_y, true_z  # noqa: E402
from lidarkit import SNOW  # noqa: E402
from meshkit import export_glb, merge, oriented, triangulate  # noqa: E402
from secretkit import ASSETS, FT, Frame, along_wall, crest_and_sag, panel, quads, ribbon  # noqa: E402

GLB = "res://assets/underground_interior.glb"
ID = "underground"

# ------------------------------------------------------------------ figures ----
PIONEER_FT, PIONEER_STOREYS = 94.0, 6   # Wikipedia, Pioneer Building: 94 ft; the NRHP nomination: six storeys
DEPTH = PIONEER_FT * FT / PIONEER_STOREYS   # 4.78 m: the old sidewalk one storey under the street
# The block's First Avenue building line, from OSM's outlines (buildings.gpkg): the Lowman Building's corner on Cherry
# Street and the end of the Pioneer Building's straight front, before its corner bay on James Street.
FRONTS = {"184253177": "Scheuerman Block", "184253480": "Lowman Building", "184253615": "Lowman & Hanford Building",
          "184253774": "Howard Building", "52782046": "Pioneer Building"}
LINE_EN = ((550055.6, 5272340.3), (550093.0, 5272282.0))   # (Lowman's corner, the Pioneer Building's front's end)
MAYNARD_EN = (550076.1, 5272313.2)                         # OSM node 2351695651, Doc Maynard's Public House
PATCH = (549940, 5272180, 550200, 5272480)

# --------------------------------------------------------------------- plan ----
B_IN = 1.1            # the passage's inner wall off the fronts: the Pioneer Building's corner bay stands 0.77 m out
HALF = 2.9            # half the passage, as the library's aisle: the autopilot keeps within 2.4 m of its line
B_LINE = B_IN + HALF
B_OUT = B_IN + 2 * HALF
SKIN = 0.3            # the walls' allowance in the plan the terrain clears
SLAB = 0.3            # the sidewalk over it
DECK = 0.3            # a floor's skirt under its edge
OPEN_D = 3.0          # m under the street, less than which a ramp is open to the sky
RAMP_R = (14.0, 14.0) # each ramp's curves (the lip rule, autopilot.gd, wants 10 m or more)
START_A = -75.0       # the run's start, on First Avenue's sidewalk at Columbia Street
DOWN_A = (-50.0, -24.0)   # the ramp down, crest to foot, north of Cherry Street
UP_A = (50.0, 78.0)       # the ramp up, foot to top, out at James Street
FINISH_A = 88.0       # the finish, on James Street short of Yesler Way (the First Hill run's line is at A 96)
STREET_SMOOTH_M = 15.0    # the floor follows the street, smoothed over this

# ------------------------------------------------------------------ colours ----
BRICK = (142, 70, 52)
STREET_WALL = (120, 62, 48)
SANDSTONE = (178, 152, 112)   # the Pioneer Building's basement and first floor
GLASS = (36, 42, 50)
FRAME = (70, 54, 40)
DOOR = (96, 64, 40)
PLANKS = (112, 92, 70)
CEILING = (82, 72, 62)
AMETHYST = (150, 116, 196)
LAMP = (240, 220, 160)


def frame():
    p, q = (np.array(v, float) for v in LINE_EN)
    ua = (q - p) / np.linalg.norm(q - p)
    return Frame(p, ua, np.array([ua[1], -ua[0]]))


class Terrain:
    """The engine's terrain, from heights.exr (engine y on Terrain3D's 2 m grid), read bilinearly as get_height() does
    (pipeline/features.py's Ground), and the true ground under it from the 1 m DEM."""

    def __init__(self, m):
        self.h = cv2.imread(m["heights"], cv2.IMREAD_UNCHANGED).astype(np.float64)
        self.ip = np.array(m["import_position"], float)[[0, 2]]
        self.sp = float(m["vertex_spacing"])
        self.k = float(m["exaggeration"])

    def at(self, x, z):
        fx, fz = (np.asarray(x, float) - self.ip[0]) / self.sp, (np.asarray(z, float) - self.ip[1]) / self.sp
        j, i = np.floor(fx).astype(int), np.floor(fz).astype(int)
        tx, tz = fx - j, fz - i
        h = self.h
        return (h[i, j] * (1 - tx) + h[i, j + 1] * tx) * (1 - tz) + (h[i + 1, j] * (1 - tx) + h[i + 1, j + 1] * tx) * tz

    def vertex(self, x, z):
        return self.h[int(round((z - self.ip[1]) / self.sp)), int(round((x - self.ip[0]) / self.sp))]


class Plan:
    """Where everything goes, in the block frame, and the heights of its floors."""

    def __init__(self, m):
        import geopandas as gpd
        self.f = f = frame()
        self.t = Terrain(m)
        self.k = self.t.k
        b = gpd.read_file(OUT / "buildings.gpkg", bbox=PATCH).reset_index(drop=True)
        self.buildings = []
        self.fronts = {}
        for _, r in b.iterrows():
            for g in getattr(r.geometry, "geoms", [r.geometry]):
                ring = np.asarray(g.exterior.coords)
                a, bb = f.ab_en(ring[:, 0], ring[:, 1])
                self.buildings.append((r["osm_way_id"], r["name"], Polygon(np.column_stack([a, bb])).buffer(0)))
                if r["osm_way_id"] in FRONTS:
                    on = np.abs(bb) < 1.0
                    self.fronts[r["osm_way_id"]] = (float(a[on].min()), float(a[on].max()))
        pio = self.fronts["52782046"]
        # The corner on James Street: where the Pioneer Building's front meets its James Street side (the ring's long
        # side at a bearing of 58 degrees), past the corner bay that rounds it.
        g = next(g for w, _, g in self.buildings if w == "52782046")
        ring = np.asarray(g.exterior.coords)
        seg = np.diff(ring, axis=0)
        ln = np.hypot(*seg.T)
        james = (np.abs(seg[:, 1]) > 0.8 * ln) & (ring[:-1, 0] > pio[1] - 10.0)   # across the fronts, at the south end
        i = int(np.argmax(np.where(james, ln, 0.0)))
        p, d = ring[i], seg[i] / ln[i]
        self.a_james = float(p[0] - p[1] * d[0] / d[1])
        self.a_cherry = self.fronts["184253480"][0]
        self.a_maynard = float(f.ab_en([MAYNARD_EN[0]], [MAYNARD_EN[1]])[0][0])
        assert abs(self.a_cherry) < 0.2 and self.a_james > pio[1] - 3.0, (self.a_cherry, self.a_james, pio)
        # The street over the line, smoothed, and the floor one storey under it.
        self.a_grid = np.arange(START_A - 10.0, FINISH_A + 10.0, 1.0)
        x, z = self.xz(self.a_grid, np.full(len(self.a_grid), B_LINE))
        street = self.t.at(x, z)
        w = int(STREET_SMOOTH_M)
        pad = np.r_[np.full(w, street[0]), street, np.full(w, street[-1])]
        self.street_s = np.convolve(pad, np.ones(w) / w, mode="same")[w:-w]
        self.street_raw = street
        # Across the passage, the lowest the street gets: the ceiling keeps under it.
        bs = np.linspace(B_IN, B_OUT, 7)
        lo = np.full(len(self.a_grid), np.inf)
        for bv in bs:
            x, z = self.xz(self.a_grid, np.full(len(self.a_grid), bv))
            lo = np.minimum(lo, self.t.at(x, z))
        self.street_lo = lo
        d0, d1 = DOWN_A
        u0, u1 = UP_A
        self.top_dn = float(self.street(d0, raw=True)) + 0.01
        self.top_up = float(self.street(u1, raw=True)) + 0.01
        self.y_dn, self.deg_dn = crest_and_sag(d1 - d0, self.top_dn, self.floor_flat(d1), *RAMP_R)
        self.y_up, self.deg_up = crest_and_sag(u1 - u0, self.top_up, self.floor_flat(u0), *RAMP_R)
        # Where the slab starts and ends: the passage OPEN_D under the street.
        a = np.arange(d0, u1 + 0.01, 0.1)
        dep = np.array([self.street(v) - self.floor(v) for v in a])
        cov = dep >= OPEN_D
        self.cov = (float(a[np.argmax(cov)]), float(a[len(a) - 1 - np.argmax(cov[::-1])]))

    def xz(self, a, b):
        V = self.f.xyz(np.atleast_1d(a), np.atleast_1d(b), np.zeros(np.size(a)))
        return V[:, 0], V[:, 2]

    def street(self, a, raw=False):
        return np.interp(a, self.a_grid, self.street_raw if raw else self.street_s)

    def floor_flat(self, a):
        return float(np.interp(a, self.a_grid, self.street_s)) - DEPTH

    def floor(self, a):
        """The floor along the line: the ramp down, the old sidewalk, the ramp up."""
        d0, d1 = DOWN_A
        u0, u1 = UP_A
        if a <= d1:
            return self.y_dn(min(max(a - d0, 0.0), d1 - d0))
        if a >= u0:
            return self.y_up(min(max(u1 - a, 0.0), u1 - u0))
        return self.floor_flat(a)

    def ceiling(self, a):
        return min(float(self.street(a)) - SLAB, float(np.interp(a, self.a_grid, self.street_lo)) - 0.1)

    def covered(self, a):
        return self.cov[0] <= a <= self.cov[1]

    def openings(self):
        """The two openings in the sidewalk, as block rectangles (a0, a1, b0, b1)."""
        return [(DOWN_A[0], self.cov[0], B_IN, B_OUT), (self.cov[1], UP_A[1], B_IN, B_OUT)]


# ------------------------------------------------------------- mesh pieces ----

def profile(pl, a0, a1, step=0.5):
    a = np.r_[np.arange(a0, a1, step), a1]
    return np.array([(v, B_LINE, pl.floor(v)) for v in a])


def draped(pl, poly, lift, rgb):
    """A surface over the block-plan polygon poly on the terrain's own heights + lift, cut on its 2 m cells so that each
    piece lies in one: the street over the passage."""
    t = pl.t
    parts = []

    def godot(ring):
        return np.column_stack(pl.xz(*np.asarray(ring.coords)[:, :2].T))
    xy = Polygon(godot(poly.exterior), [godot(r) for r in poly.interiors]).buffer(0)
    x0, z0, x1, z1 = xy.bounds
    sp = t.sp
    for x in np.arange(math.floor(x0 / sp) * sp, x1, sp):
        for z in np.arange(math.floor(z0 / sp) * sp, z1, sp):
            piece = xy.intersection(box(x, z, x + sp, z + sp))
            for g in getattr(piece, "geoms", [piece]):
                if g.geom_type != "Polygon" or g.area < 1e-5:
                    continue
                T = triangulate(g)
                if not len(T):
                    continue
                X, Z = T[..., 0].ravel(), T[..., 1].ravel()
                V = np.column_stack([X, t.at(X, Z) + lift, Z])
                F = oriented(V, np.arange(len(V)).reshape(-1, 3), np.array([0.0, 1.0, 0.0]))
                parts.append((V, F, np.tile(np.asarray(rgb, float), (len(V), 1))))
    return parts


def storefronts(pl, a0, a1, stone, seed):
    """The buried storefronts along the inner wall between A a0 and a1: piers, a bulkhead, display windows with a transom
    over them, and a door every third bay, a little proud of the wall."""
    rng = np.random.default_rng(seed)
    n = max(1, int(round((a1 - a0) / 4.6)))
    edges = np.linspace(a0, a1, n + 1)
    P, want, C = [], [], []
    b = B_IN + 0.02

    def rect(u0, u1, h0, h1, rgb, db=0.0):
        y0, y1 = pl.floor(u0), pl.floor(u1)
        P.append([(u0, b + db, y0 + h0), (u1, b + db, y1 + h0), (u1, b + db, y1 + h1), (u0, b + db, y0 + h1)])
        want.append((0, 1, 0))
        C.append(rgb)
    for i, (u0, u1) in enumerate(zip(edges[:-1], edges[1:])):
        rect(u0, u0 + 0.5, 0.0, 3.6, stone, 0.02)                      # the pier
        w0, w1 = u0 + 0.6, u1 - 0.1
        if i % 3 == 1 and w1 - w0 > 2.4:                                # a door and a narrower window
            rect(w0, w0 + 1.0, 0.0, 2.5, DOOR)
            rect(w0, w0 + 1.0, 2.5, 3.2, FRAME)
            w0 += 1.2
        rect(w0, w1, 0.0, 0.7, stone)                                   # the bulkhead
        rect(w0, w1, 0.7, 2.9, GLASS)                                   # the display window
        rect(w0, w1, 2.9, 3.05, FRAME)                                  # the transom bar
        rect(w0, w1, 3.05, 3.5, tuple(int(c * rng.uniform(0.8, 1.0)) for c in GLASS))
    rect(edges[-1] - 0.5, edges[-1], 0.0, 3.6, stone, 0.02)
    return quads(pl.f, P, want, np.array(C, float))


def vault_lights(pl, a0, a1):
    """Patches of amethyst prisms in the slab's underside by the fronts, one a bay."""
    P = []
    for u in np.arange(a0 + 1.5, a1 - 1.5, 4.6):
        y = pl.ceiling(u) - 0.01
        for i in range(6):
            for j in range(5):
                c0, c1 = u + i * 0.2, u + i * 0.2 + 0.14
                d0, d1 = B_IN + 0.3 + j * 0.2, B_IN + 0.3 + j * 0.2 + 0.14
                P.append([(c0, d0, y), (c1, d0, y), (c1, d1, y), (c0, d1, y)])
    if not P:
        return None
    return quads(pl.f, P, (0, 0, -1), AMETHYST)


def party_arch(pl, a, rgb):
    """A pier on each wall and a lintel under the slab where one building's areaway meets the next."""
    y0, top = pl.floor(a), pl.ceiling(a)
    P = [[(a - 0.3, B_IN + 0.2, y0), (a + 0.3, B_IN + 0.2, y0), (a + 0.3, B_IN + 0.2, top), (a - 0.3, B_IN + 0.2, top)],
         [(a - 0.3, B_OUT - 0.2, y0), (a + 0.3, B_OUT - 0.2, y0), (a + 0.3, B_OUT - 0.2, top), (a - 0.3, B_OUT - 0.2, top)],
         [(a - 0.3, B_IN, top - 0.35), (a - 0.3, B_OUT, top - 0.35), (a - 0.3, B_OUT, top - 0.02), (a - 0.3, B_IN, top - 0.02)],
         [(a + 0.3, B_IN, top - 0.35), (a + 0.3, B_OUT, top - 0.35), (a + 0.3, B_OUT, top - 0.02), (a + 0.3, B_IN, top - 0.02)],
         [(a - 0.3, B_IN, top - 0.35), (a + 0.3, B_IN, top - 0.35), (a + 0.3, B_OUT, top - 0.35), (a - 0.3, B_OUT, top - 0.35)]]
    want = [(0, 1, 0), (0, -1, 0), (-1, 0, 0), (1, 0, 0), (0, 0, -1)]
    return quads(pl.f, P, want, rgb)


# ------------------------------------------------------------------- the line ----

def line_plan(pl):
    """The run, (A, B, y) on the floor: along the sidewalk from Columbia Street, down the ramp, under Cherry Street and
    the four fronts to James Street, up the ramp and on to the finish on James Street. And where its marks fall."""
    pts = []
    for a in np.arange(START_A, DOWN_A[0], 3.0):
        pts.append((a, B_LINE, float(pl.street(a, raw=True))))
    for a in np.r_[np.arange(DOWN_A[0], DOWN_A[1], 0.5), DOWN_A[1]]:
        pts.append((a, B_LINE, pl.floor(a)))
    for a in np.arange(DOWN_A[1] + 3.0, UP_A[0], 3.0):
        pts.append((a, B_LINE, pl.floor(a)))
    for a in np.r_[np.arange(UP_A[0], UP_A[1], 0.5), UP_A[1]]:
        pts.append((a, B_LINE, pl.floor(a)))
    for a in np.r_[np.arange(UP_A[1] + 2.0, FINISH_A, 2.0), FINISH_A]:
        pts.append((a, B_LINE, float(pl.street(a, raw=True))))
    pts = np.array(pts)
    marks = {"under": pl.cov[0], "cherry": pl.a_cherry, "maynard": pl.a_maynard, "james": pl.a_james, "out": UP_A[1]}
    return pts, marks


# -------------------------------------------------------------- the terrain ----

def lowered(pl):
    """The terrain's vertices held under the passage, as [x, z, y]: every corner of a 2 m cell that reaches into its plan
    (secretkit.cells_over), no higher than the floor near it less 0.5 m, so that nothing of the terrain stands in it. The
    autopilot reads the snow under its line from the terrain's height where there is terrain there (autopilot.gd,
    _read_snow()), so the street left over the old sidewalk would read as the snow there, and the ramp up as a 4 m lip."""
    rect = (DOWN_A[0] - 0.5, UP_A[1] + 0.5, B_IN - SKIN, B_OUT + SKIN)
    out = []
    for x, z in secretkit.cells_over(pl.f, [rect]):
        a = float(pl.f.ab(np.array([x]), np.array([z]))[0][0])
        near = np.clip(np.arange(a - 3.0, a + 3.01, 0.5), DOWN_A[0], UP_A[1])
        y = min(min(pl.floor(v) for v in near) - 0.5, float(pl.t.vertex(x, z)))
        out.append([x, z, round(y, 3)])
    return out


def deck_plan(pl, low):
    """The street over the passage, in the block plan: every 2 m cell with a corner held down, less the openings and the
    buildings. Its edge with the terrain runs along cell edges, through vertices that keep their height."""
    sp = pl.t.sp
    cells = set()
    for x, z, _ in low:
        for dx in (-sp, 0.0):
            for dz in (-sp, 0.0):
                cells.add((x + dx, z + dz))
    f = pl.f
    polys = []
    for x, z in cells:
        a, b = f.ab(np.array([x, x + sp, x + sp, x]), np.array([z, z, z + sp, z + sp]))
        polys.append(Polygon(np.column_stack([a, b])))
    area = unary_union(polys)
    cut = unary_union([box(a0, b0, a1, b1) for a0, a1, b0, b1 in pl.openings()] +
                      [g for w, _, g in pl.buildings if g.intersects(area)])
    return area.difference(cut), area


# ------------------------------------------------------------------ build ----

def build(m):
    """The glb and the underground's entry in game/secrets.json. Returns a note on it."""
    pl = Plan(m)
    f = pl.f
    solid, seen, deck = [], [], []
    d0, d1 = DOWN_A
    u0, u1 = UP_A
    c0, c1 = pl.cov

    # The floor: snow where it is open to the sky, the old sidewalk under the slab.
    for a0, a1, rgb in ((d0, c0, SNOW), (c0, c1, PLANKS), (c1, u1, SNOW)):
        solid.append(ribbon(f, profile(pl, a0, a1), HALF, rgb))
    # The walls: brick along the curb, the fronts' own along the fronts, up to the street where it is open and to the
    # slab's underside where it isn't.
    for a0, a1, covered in ((d0, c0, False), (c0, c1, True), (c1, u1, False)):
        p = profile(pl, a0, a1)
        lo = p[:, 2] - DECK
        for off, rgb in ((HALF, STREET_WALL), (-HALF, BRICK)):
            bw = B_LINE + off
            if covered:
                hi = np.array([pl.ceiling(a) for a in p[:, 0]])
            else:
                hi = pl.t.at(*pl.xz(p[:, 0], np.full(len(p), bw))) + 0.01
            solid.append(along_wall(f, p, off, lo, hi, rgb))
    # The slab's underside and its two edges at the openings.
    pc = profile(pl, c0, c1, 1.0)
    pc[:, 2] = [pl.ceiling(a) for a in pc[:, 0]]
    solid.append(ribbon(f, pc, HALF, CEILING, up=False))
    for a, sign in ((c0, -1), (c1, 1)):
        top = float(pl.street(a, raw=True)) + 0.01
        solid.append(panel(f, "a", a, B_IN, B_OUT, pl.ceiling(a), top + 0.05, sign, CEILING))

    # The street over it: the terrain's own heights, a centimetre up, with the openings left out.
    low = lowered(pl)
    deck_poly, deck_area = deck_plan(pl, low)
    for g in getattr(deck_poly, "geoms", [deck_poly]):
        if g.geom_type == "Polygon" and g.area > 1e-4:
            deck += draped(pl, g, 0.01, SNOW)
    # Each opening's pane of the street's own snow, which slides away as someone comes near.
    panes = {}
    for name, (a0, a1, b0, b1) in zip(("door_north", "door_south"), pl.openings()):
        panes[name] = merge(draped(pl, box(a0, b0, a1, b1), 0.02, SNOW))

    # What is only seen: the storefronts, the vault lights, the arches at the party walls.
    stones = {"52782046": SANDSTONE}
    n_fronts = 0
    for i, (way, (a0, a1)) in enumerate(sorted(pl.fronts.items(), key=lambda kv: kv[1][0])):
        a0, a1 = max(a0, c0 + 0.5), min(a1 if way != "52782046" else pl.a_james, c1 - 0.5)
        if a1 - a0 > 3.0:
            seen.append(storefronts(pl, a0, a1, stones.get(way, BRICK), seed=1889 + i))
            n_fronts += 1
    seen.append(vault_lights(pl, c0 + 1.0, c1 - 1.0))
    walls = sorted({round(v, 2) for a0, a1 in pl.fronts.values() for v in (a0, a1) if c0 + 1.0 < v < c1 - 1.0})
    for a in walls:
        seen.append(party_arch(pl, a, BRICK))
    lamp_a = np.arange(c0 + 4.0, c1 - 2.0, 11.0)
    for a in lamp_a:                                     # a lamp's fitting under the slab
        y = pl.ceiling(a) - 0.02
        seen.append(quads(f, [[(a - 0.25, B_LINE - 0.25, y), (a + 0.25, B_LINE - 0.25, y), (a + 0.25, B_LINE + 0.25, y),
                               (a - 0.25, B_LINE + 0.25, y)]], (0, 0, -1), LAMP))

    meshes = {"underground_interior-col": merge(solid), "underground_details": merge(seen),
              "outside_underground_street-col": merge(deck)}
    meshes.update(panes)
    export_glb(meshes, ASSETS / "underground_interior.glb")

    # The line, each point 1 m over its floor (pipeline/51_runs.py).
    pts, marks = line_plan(pl)
    xyz = f.xyz(pts[:, 0], pts[:, 1], pts[:, 2] + 1.0)
    s_line = np.r_[0.0, np.cumsum(np.hypot(*np.diff(xyz[:, [0, 2]], axis=0).T))]
    s_of = {k_: float(np.interp(a, pts[:, 0], s_line)) for k_, a in marks.items()}

    def g(a, b, y):
        return [round(float(v), 3) for v in f.xyz([a], [b], [y])[0]]

    def v3(da, db):
        return [round(float(v), 4) for v in f.vec([da], [db], [0.0])[0]]

    # The figures' probes: the street and the floor read with rays at three points under the four fronts.
    depth_a = [12.0, pl.a_maynard, u0 - 5.0]           # the Lowman, Doc Maynard's, the Pioneer Building
    probes_depth = []
    for a in depth_a:
        assert pl.covered(a) and d1 <= a <= u0, f"A {a} isn't on the old sidewalk under the street"
        probes_depth.append({"at": g(a, B_LINE, pl.floor(a) + 1.5), "street_y": round(float(pl.street(a, raw=True)) + 0.01, 3),
                             "floor_y": round(pl.floor(a), 3), "ceiling_y": round(pl.ceiling(a), 3)})
    # The stretch, at Doc Maynard's: the street's true height under the engine's, and the old sidewalk through engine_y.
    a_m = pl.a_maynard
    y_street = float(pl.street(a_m, raw=True))
    z_street = float(true_z(y_street, pl.k))
    stretched = float(engine_y(z_street - DEPTH, pl.k))
    # The street just outside the deck's edge, which keeps its terrain, and on the deck, which stands on its heights.
    _, outer = deck_plan(pl, low)
    ring = outer.buffer(1.0, join_style=2)
    outside = []
    for p in np.asarray(ring.exterior.coords)[::3]:
        if not any(gg.buffer(0.5).contains(Point(p)) for _, _, gg in pl.buildings):
            outside.append(g(p[0], p[1], 0.0))
    on_street = [g(a, b, float(pl.t.at(*pl.xz(a, b))[0]) + 0.01) for a in np.arange(c0 + 2.0, c1 - 1.0, 8.0) for b in (B_IN + 0.5, B_LINE, B_OUT - 0.5)]
    figures = [
        {"what": "The passage's depth under the street, m", "true": round(DEPTH, 2),
         "source": "one storey: the tour, the streets 'one story higher than the old sidewalks'; the Pioneer Building, 94 ft over six storeys (Wikipedia; NRHP)"},
        {"what": "Its route along First Avenue, Cherry Street to James Street, m", "true": round(pl.a_james - pl.a_cherry, 2),
         "source": "the tour: 'between Cherry and James Street'; OSM's outlines of the four fronts (ways 184253480, 184253615, 184253774, 52782046)"},
    ]
    entry = {
        "id": ID,
        "name": "Seattle Underground",
        "glb": GLB,
        "run": "Seattle Underground: First Avenue",
        "doors": [{"node": "door_north", "at": g((d0 + c0) / 2, B_LINE, pl.top_dn + 1.0), "find": g(c0 - 1.5, B_LINE, pl.floor(c0 - 1.5) + 0.5)},
                  {"node": "door_south", "at": g((c1 + u1) / 2, B_LINE, pl.top_up + 1.0), "find": g(c1 + 1.5, B_LINE, pl.floor(c1 + 1.5) + 0.5)}],
        "sign": {"at": g(d0 - 0.5, B_LINE, pl.top_dn + 2.6), "facing": v3(-1.0, 0.0)},
        "holes": [],
        "lowered": low,
        "lamps": [g(a, B_LINE, pl.ceiling(a) - 0.4) for a in lamp_a] + [g((d0 + c0) / 2, B_LINE, pl.top_dn - 1.0), g((c1 + u1) / 2, B_LINE, pl.top_up - 1.0)],
        "line": [[round(float(v), 3) for v in q] for q in xyz],
        "s": {k_: round(v, 2) for k_, v in s_of.items()} | {"length": round(float(s_line[-1]), 2)},
        "levels": {"maynard_street_y": round(y_street, 3), "maynard_street_z": round(z_street, 2), "maynard_floor_y": round(pl.floor(a_m), 3),
                   "stretched_floor_y": round(stretched, 3), "depth_m": round(DEPTH, 3), "slab_m": SLAB},
        "probes": {"center": g(pl.a_maynard, B_LINE, pl.floor(pl.a_maynard) + 1.0), "depth": probes_depth,
                   "street": on_street, "outside": outside,
                   # Rides straight at a wall: where from, which way (Godot), and how far off it stands.
                   "walls": [{"what": what, "at": g(a, b, pl.floor(a) + 0.2), "to": v3(da, db), "m": round(m_, 3)}
                             for what, a, b, da, db, m_ in (
                                 ("the Howard Building's buried front", 31.0, B_LINE, 0.0, -1.0, HALF),
                                 ("the brick street wall", 20.0, B_LINE, 0.0, 1.0, HALF),
                                 ("the street wall under Cherry Street", -10.0, B_LINE, 0.0, 1.0, HALF),
                             )]},
        "figures": figures,
    }
    secretkit.write_building(entry)
    faces = {k_: int(len(mm.faces)) for k_, mm in meshes.items() if mm is not None}
    return {
        "glb": GLB, "faces": faces, "storefront_runs": n_fronts, "party_walls": len(walls), "lowered": len(low),
        "deck_m2": round(float(deck_poly.area), 1), "covered_a": [round(c0, 1), round(c1, 1)],
        "ramp_down_deg": round(math.degrees(pl.deg_dn), 1), "ramp_up_deg": round(math.degrees(pl.deg_up), 1),
        "route_m": round(pl.a_james - pl.a_cherry, 2), "maynard_a": round(pl.a_maynard, 2), "line_m": round(float(s_line[-1]), 1),
        "depth_m": round(DEPTH, 3), "maynard": {"street_y": round(y_street, 2), "street_z": round(z_street, 2),
                                                "floor_y": round(pl.floor(a_m), 2), "stretched_floor_y": round(stretched, 2),
                                                "stretched_depth_m": round(y_street - stretched, 2)},
        "fronts": {FRONTS[w]: [round(a0, 2), round(a1, 2)] for w, (a0, a1) in pl.fronts.items()},
        "pioneer_front_m": round(pl.a_james - pl.fronts["52782046"][0], 2),
    }


# ------------------------------------------------------------------ checks ----

def verify():
    """The passage keeps clear of every building's outline, no tree stands over an opening (a tree over the slab stands
    on the street, as before), and no run's line, street spot, feature or stair stands on the street it holds down.
    Exits 1 if not."""
    m = json.loads((ROOT / "game" / "manifest.json").read_text())
    pl = Plan(m)
    f = pl.f
    ok = True
    plan = box(DOWN_A[0] - 0.5, B_IN - SKIN, UP_A[1] + 0.5, B_OUT + SKIN)
    worst = max(((g.intersection(plan).area, str(nm or w)) for w, nm, g in pl.buildings), key=lambda v: v[0], default=(0.0, ""))
    print(f"buildings: the passage's plan overlaps {worst[1]!r} by {worst[0]:.3f} m2 at most")
    ok &= worst[0] < 0.01
    low = lowered(pl)
    _, area = deck_plan(pl, low)
    opens = unary_union([box(a0, b0, a1, b1) for a0, a1, b0, b1 in pl.openings()])
    col = m["trees"]["collision"]
    ox, oz = col["origin_xz"]
    tile = col["cells_per_tile"] * col["cell_m"]
    trees_on, trees_open = 0, []
    xs, zs = pl.xz(np.array([DOWN_A[0] - 30.0, UP_A[1] + 30.0]), np.array([B_LINE, B_LINE]))
    for i, j in {(int((x - ox) // tile), int((z - oz) // tile)) for x in xs for z in zs}:
        fn = ROOT / "game" / "assets" / "trees" / f"col_{i}_{j}.bin"
        if not fn.exists():
            continue
        rec = np.frombuffer(fn.read_bytes()[(col["cells_per_tile"] ** 2 + 1) * 4:], dtype=np.float32).reshape(-1, 5)
        a, b = f.ab(rec[:, 0], rec[:, 2])
        for k_ in np.nonzero((a > DOWN_A[0] - 20) & (a < UP_A[1] + 20) & (b > -10) & (b < 20))[0]:
            p = Point(a[k_], b[k_]).buffer(float(rec[k_, 3]) + 0.2)
            if p.intersects(opens):
                trees_open.append((round(float(a[k_]), 1), round(float(b[k_]), 1)))
            elif p.intersects(area):
                trees_on += 1
    print(f"trees: {trees_on} stand on the street over the passage, {len(trees_open)} over an opening {trees_open}")
    ok &= not trees_open
    near_runs = []
    for c in m["courses"]:
        P = np.asarray(c["points"], float)
        a, b = f.ab(P[:, 0], P[:, 2])
        if any(area.buffer(3.0).contains(Point(u, v)) for u, v in zip(a, b) if -120 < u < 140 and -40 < v < 50):
            near_runs.append(c["name"])
    print(f"runs within 3 m of the street held down: {near_runs}")
    ok &= not near_runs
    spots = json.loads((OUT / "street_spots.json").read_text())["spots"]
    n_spots = 0
    for s in spots:
        q = np.asarray(s["utm"], float).reshape(-1, np.asarray(s["utm"]).shape[-1])[:, :2]
        a, b = f.ab_en(q[:, 0], q[:, 1])
        n_spots += any(area.buffer(2.0).contains(Point(u, v)) for u, v in zip(a, b) if -120 < u < 140 and -40 < v < 50)
    feats = json.loads((ROOT / "game" / "features.json").read_text())
    stairs = json.loads((ROOT / "game" / "stairs.json").read_text())
    n_other = 0
    for it in (feats if isinstance(feats, list) else feats.get("features", [])) + (stairs if isinstance(stairs, list) else stairs.get("stairs", [])):
        for v in it.values() if isinstance(it, dict) else []:
            try:
                arr = np.asarray(v, float)
            except (TypeError, ValueError):
                continue
            if arr.ndim == 0 or arr.shape[-1] not in (2, 3) or arr.size < 2:
                continue
            arr = arr.reshape(-1, arr.shape[-1])
            xs, zs = arr[:, 0], arr[:, -1]
            a, b = f.ab(xs, zs)
            n_other += any(area.buffer(2.0).contains(Point(u, v)) for u, v in zip(a, b) if -120 < u < 140 and -40 < v < 50)
    print(f"street spots on it: {n_spots}; features and stairs on it: {n_other}")
    ok &= n_spots == 0 and n_other == 0
    return ok


def main():
    import time
    t0 = time.time()
    m = json.loads((ROOT / "game" / "manifest.json").read_text())
    note = build(m)
    print(json.dumps(note, indent=1))
    print(f"the Seattle Underground built in {time.time() - t0:.1f}s")


if __name__ == "__main__":
    if "--verify" in sys.argv:
        sys.exit(0 if verify() else 1)
    main()
