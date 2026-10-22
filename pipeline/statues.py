"""Statues outside Seattle's four big sports venues (see venues.py).

Each stands at its OSM point on the exaggerated ground, at true size, facing away
from its venue unless a source says otherwise: bronze figures (pose and proportions
from photographs and published descriptions) on plinths of the photographed style,
and the three abstract pieces (The Mitt, Vital Spirit, La Diab Pish) as thick cut-out
silhouettes at their published sizes. Godot culls back faces, so every part is a
closed solid wound outward. Body frame: x = the figure's right, y = up, z = forward.
"""
import math

import geopandas as gpd
import numpy as np
import rasterio
import shapely
import shapely.affinity
import shapely.ops
from scipy.spatial import ConvexHull
from shapely.geometry import LineString, Point, Polygon
from shapely.geometry.polygon import orient
from shapely.ops import unary_union

from config import CRS, OUT, ROOT, WORK, engine_y
from meshkit import export_glb, gx, gz, merge, polys, triangulate

ASSETS = ROOT / "game" / "assets"


BRONZE = (118, 84, 54)
DARK_BRONZE = (78, 58, 44)
PATINA = (30, 34, 44)              # Vital Spirit's blue-black
STEEL = (188, 192, 196)
RED_GLASS = (196, 36, 40)
GRANITE = (176, 172, 166)
DARK_GRANITE = (58, 58, 62)
CONCRETE = (186, 184, 178)
CAP_STONE = (206, 196, 176)
NAVY = (22, 38, 66)
BAT_ASH = (214, 206, 188)


def tube(p0, p1, r0, r1, seg=8):
    """Tapered round tube from p0 to p1 with flat caps (body frame)."""
    p0, p1 = np.asarray(p0, float), np.asarray(p1, float)
    d = p1 - p0
    L = np.linalg.norm(d)
    d = d / L if L > 1e-9 else np.array([0, 1.0, 0])
    a = np.cross(d, [0, 0, 1.0] if abs(d[2]) < 0.9 else [1.0, 0, 0])
    a /= np.linalg.norm(a)
    b = np.cross(d, a)
    ang = np.linspace(0, 2 * math.pi, seg, endpoint=False)
    ring_ = np.outer(np.cos(ang), a) + np.outer(np.sin(ang), b)
    V = np.vstack([p0 + r0 * ring_, p1 + r1 * ring_, [p0, p1]])
    F = []
    for j in range(seg):
        k = (j + 1) % seg
        F += [[j, k, seg + k], [j, seg + k, seg + j], [2 * seg, k, j], [2 * seg + 1, seg + j, seg + k]]
    return V, np.array(F)


def ball(c, r, seg=8, rows=5, stretch=(1.0, 1.0, 1.0)):
    """Low-poly ellipsoid at c (body frame)."""
    c = np.asarray(c, float)
    th = np.linspace(0, math.pi, rows + 1)[1:-1]
    ang = np.linspace(0, 2 * math.pi, seg, endpoint=False)
    V = [[0, r, 0]]
    for t in th:
        V += [[r * math.sin(t) * math.cos(a), r * math.cos(t), r * math.sin(t) * math.sin(a)] for a in ang]
    V.append([0, -r, 0])
    V = np.array(V) * np.asarray(stretch) + c
    F = [[0, 1 + (j + 1) % seg, 1 + j] for j in range(seg)]
    for i in range(len(th) - 1):
        for j in range(seg):
            a, b = 1 + i * seg + j, 1 + i * seg + (j + 1) % seg
            F += [[a, b, b + seg], [a, b + seg, a + seg]]
    last = len(V) - 1
    F += [[last, 1 + (len(th) - 1) * seg + j, 1 + (len(th) - 1) * seg + (j + 1) % seg] for j in range(seg)]
    return V, np.array(F)


def unit(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


def hull(points):
    """Convex hull of body-frame points; place() winds it outward."""
    P = np.asarray(points, float)
    keep, idx = np.unique(ConvexHull(P).simplices, return_inverse=True)
    return P[keep], idx.reshape(-1, 3)


def ring(c, ax, az, hw, hd, n=8):
    """n points of an ellipse around c: half-width hw along ax, half-depth hd along az."""
    t = np.linspace(0, 2 * math.pi, n, endpoint=False)
    return np.asarray(c, float) + np.outer(np.cos(t) * hw, ax) + np.outer(np.sin(t) * hd, az)


def frame(fwd, up=(0, 1.0, 0)):
    """(side, up, fwd) axes around a forward direction."""
    f = unit(fwd)
    u = np.asarray(up, float) if abs(np.dot(unit(up), f)) < 0.95 else np.array([0, 0, 1.0])
    s = unit(np.cross(u, f))
    return s, np.cross(f, s), f


def ik(a, target, l1, l2, bend):
    """Middle joint of a two-bone limb from a towards target, bent towards `bend`."""
    a = np.asarray(a, float)
    d = np.asarray(target, float) - a
    L = min(np.linalg.norm(d), l1 + l2 - 1e-4)
    u = unit(d)
    x = (l1 * l1 - l2 * l2 + L * L) / (2 * L)
    b = np.asarray(bend, float)
    return a + u * x + unit(b - u * np.dot(b, u)) * math.sqrt(max(l1 * l1 - x * x, 0.0))


def shoe(ankle, direction, length=0.13):
    """Shoe hull from the ankle along `direction` (its toe), sole flat to the foot."""
    s, u, f = frame(direction)
    a = np.asarray(ankle, float)
    pts = []
    for d0, w, lo, hi in ((-0.035, 0.03, -0.045, 0.02), (0.05, 0.036, -0.045, -0.005), (length - 0.035, 0.03, -0.045, -0.02)):
        for sg in (-1, 1):
            pts += [a + f * d0 + s * w * sg + u * lo, a + f * d0 + s * w * sg + u * hi]
    return hull(pts)


class Body:
    """Statue figure, standing height 1. A limb is (upper, lower) direction vectors from fixed
    segment lengths, or dict(at=end joint, bend=direction of the elbow or knee) solved by ik().
    Torso and pelvis are hulls of elliptical rings, so a twist between them shows in the
    silhouette. Outfits set the bulk: baseball (baggy pants; cap or batting helmet), coach
    (jacket, slacks, cap), football (padded pants to the knee), basketball (shorts)."""
    SEG = dict(waist=0.12, spine=0.29, neck=0.05, upper=0.175, fore=0.15, hand=0.075, thigh=0.245, shin=0.245)
    DOWN = ((0, -1, 0), (0, -1, 0))

    def __init__(self, pelvis=(0, 0.53, 0), spine=(0, 1, 0), chest=None, turn=0.0, head=(0, 1, 0.05),
                 gaze=(0, 0, 1), arms=(DOWN, DOWN), hands=(None, None), legs=(DOWN, DOWN),
                 feet=((0, 0, 1), (0, 0, 1)), outfit="baseball", helmet=False):
        S = self.SEG
        self.outfit, self.helmet, self.feet = outfit, helmet, feet
        self.j = j = {}
        j["pelvis"] = np.asarray(pelvis, float)
        self.sp = sp = unit(spine)
        self.ch = ch = unit(chest) if chest is not None else sp
        j["waist"] = j["pelvis"] + sp * S["waist"]
        j["chest"] = j["waist"] + ch * (S["spine"] - S["waist"])      # shoulder level
        j["neck"] = j["chest"] + ch * S["neck"]
        j["head"] = j["neck"] + unit(head) * 0.07
        self.gaze = unit(gaze)

        def turned(t, ax):                                          # the body's right, turned by t about ax
            v = np.array([math.cos(t), 0, -math.sin(t)])
            return unit(v - ax * np.dot(v, ax))

        def limb(root, spec, l1, l2):
            if isinstance(spec, dict):
                m = ik(root, spec["at"], l1, l2, spec["bend"])
                d = unit(np.asarray(spec["at"], float) - m)
            else:
                m, d = root + unit(spec[0]) * l1, unit(spec[1])
            return m, m + d * l2, d
        self.right = turned(turn, ch)
        self.hip_r = turned(0.0, sp)
        self.hand = {}
        for s, sg, k in (("r", 1, 0), ("l", -1, 1)):
            j[f"sh_{s}"] = j["chest"] + self.right * 0.11 * sg - ch * 0.025
            j[f"el_{s}"], j[f"wr_{s}"], fore = limb(j[f"sh_{s}"], arms[k], S["upper"], S["fore"])
            self.hand[s] = unit(hands[k]) if hands[k] is not None else fore
            j[f"hd_{s}"] = j[f"wr_{s}"] + self.hand[s] * S["hand"] * 0.55     # grip point
            j[f"hip_{s}"] = j["pelvis"] + self.hip_r * 0.07 * sg
            j[f"kn_{s}"], j[f"an_{s}"], _ = limb(j[f"hip_{s}"], legs[k], S["thigh"], S["shin"])
        self.extra = []                                              # props: (V, F) in the body frame

    def lowest(self):
        return min(V[:, 1].min() for V, F in self.parts())

    def headgear(self):
        """Cap, or batting helmet, with the brim along the gaze."""
        j, out = self.j, []
        s, u, f = frame(self.gaze)
        c = j["head"] + u * 0.018 - f * 0.004
        if self.helmet:                                              # batting helmet: shell over the ears
            back = [p for p in ring(j["head"] - u * 0.035, s, f, 0.07, 0.072, 10) if np.dot(p - j["head"], f) < 0.03]
            out.append(hull(np.vstack([ring(c, s, f, 0.071, 0.075, 10), ring(c + u * 0.05 - f * 0.01, s, f, 0.05, 0.054), back])))
            brim = 0.035
        else:
            out.append(hull(np.vstack([ring(c, s, f, 0.064, 0.068), ring(c + u * 0.05 - f * 0.01, s, f, 0.045, 0.048)])))
            brim = 0.08
        b0 = c + f * 0.048 + u * 0.002
        out.append(hull([b0 + s * 0.055, b0 - s * 0.055, b0 + s * 0.055 + u * 0.012, b0 - s * 0.055 + u * 0.012,
                         b0 + f * brim + s * 0.04 - u * 0.012, b0 + f * brim - s * 0.04 - u * 0.012,
                         b0 + f * brim + s * 0.04 - u * 0.004, b0 + f * brim - s * 0.04 - u * 0.004]))
        return out

    def parts(self):
        j, o, out = self.j, self.outfit, []
        t = lambda a, b, r0, r1, seg=8: out.append(tube(j[a] if isinstance(a, str) else a,  # noqa: E731
                                                         j[b] if isinstance(b, str) else b, r0, r1, seg))
        ch, R, sp, hr = self.ch, self.right, self.sp, self.hip_r
        fw, hf = unit(np.cross(R, ch)), unit(np.cross(hr, sp))
        coat = o == "coach"
        bw = 1.1 if o == "football" else 1.0                         # Owens' heavy jersey
        chest = [ring(j["chest"] - ch * 0.005, R, fw, 0.1 * bw, 0.06 * bw, 10),
                 ring(j["chest"] - ch * 0.07, R, fw, 0.114 * bw, 0.077 * bw, 10),
                 ring(j["waist"], R, fw, (0.097 if coat else 0.09) * bw, (0.07 if coat else 0.064) * bw, 10)]
        if coat:                                                     # jacket hem below the belt
            chest.append(ring(j["pelvis"] - sp * 0.03, hr, hf, 0.11, 0.08, 10))
        out.append(hull(np.vstack(chest)))
        out.append(hull(np.vstack([ring(j["waist"], hr, hf, 0.09 * bw, 0.064 * bw, 10),
                                   ring(j["pelvis"], hr, hf, 0.104 * bw, 0.072 * bw, 10),
                                   ring(j["pelvis"] - sp * 0.06, hr, hf, 0.088 * bw, 0.062 * bw, 10)])))
        t(j["chest"] - ch * 0.03, "neck", 0.042, 0.036, 7)
        out.append(ball(j["head"], 0.062, 8, 6, (0.92, 1.08, 1.0)))
        if o in ("baseball", "coach"):
            out += self.headgear()
        thigh = dict(baseball=(0.078, 0.06), coach=(0.072, 0.06), football=(0.085, 0.062), basketball=(0.066, 0.05))[o]
        shin = dict(baseball=(0.056, 0.038), coach=(0.06, 0.052), football=(0.05, 0.036), basketball=(0.047, 0.033))[o]
        for s, k in (("r", 0), ("l", 1)):
            out.append(ball(j[f"sh_{s}"], 0.046, 7, 5))
            sleeve = 0.05 if o in ("coach", "football") else 0.045       # cloth over the upper arm
            t(f"sh_{s}", f"el_{s}", sleeve, sleeve - 0.01)
            out.append(ball(j[f"el_{s}"], sleeve - 0.01, 6, 4))
            t(f"el_{s}", f"wr_{s}", sleeve - 0.012 if o != "basketball" else 0.032, 0.026)
            hd = self.hand[s]
            t(j[f"wr_{s}"] - hd * 0.01, j[f"wr_{s}"] + hd * self.SEG["hand"], 0.027, 0.021, 6)
            t(f"hip_{s}", f"kn_{s}", *thigh, 9)
            if o == "basketball":                                    # shorts flare over the thigh
                t(j[f"hip_{s}"], j[f"hip_{s}"] + (j[f"kn_{s}"] - j[f"hip_{s}"]) * 0.6, 0.074, 0.07, 9)
            out.append(ball(j[f"kn_{s}"], shin[0] + 0.004, 7, 4))
            t(f"kn_{s}", f"an_{s}", *shin)
            out.append(shoe(j[f"an_{s}"], self.feet[k], 0.14 if o == "basketball" else 0.13))
        return out + self.extra


def place(parts, at, bearing, scale, base_y, rgb):
    """Body-frame parts -> Godot coordinates: scaled, turned to face `bearing` (deg from north)
    and standing at (e, n) with the frame's y = 0 at Godot base_y. A part may carry its own
    colour and a winding mode: "convex" (default) or "fixed" (wound by its builder)."""
    a = math.radians(bearing)
    fwd = np.array([math.sin(a), math.cos(a)])         # east, north
    rgt = np.array([math.cos(a), -math.sin(a)])
    out = []
    for part in parts:
        V, F = np.asarray(part[0], float) * scale, np.asarray(part[1])
        mode = next((p for p in part[2:] if isinstance(p, str)), "convex")
        col = next((p for p in part[2:] if not isinstance(p, str)), rgb)
        e = at[0] + V[:, 0] * rgt[0] + V[:, 2] * fwd[0]
        n = at[1] + V[:, 0] * rgt[1] + V[:, 2] * fwd[1]
        W = np.column_stack([gx(e), base_y + V[:, 1], gz(n)])
        # the body frame -> Godot map is a reflection, so builder-wound faces flip
        F = outward(W, F) if mode == "convex" else F[:, ::-1]
        out.append((W, F, np.tile(col, (len(W), 1))))
    return out


def outward(V, F):
    """Wind each face of a closed convex part away from the part's centre."""
    F = np.asarray(F).copy()
    c = V.mean(0)
    nrm = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    flip = (nrm * (V[F].mean(1) - c)).sum(1) < 0
    F[flip] = F[flip][:, ::-1]
    return F


def block(w, d, h, y0=0.0, z0=0.0, x0=0.0):
    """Box w (x) by d (z) by h (y) standing on y0, centred at (x0, z0), body frame."""
    xa, xb = x0 - w / 2, x0 + w / 2
    za, zb = z0 - d / 2, z0 + d / 2
    V = np.array([[xa, y0, za], [xb, y0, za], [xb, y0, zb], [xa, y0, zb],
                  [xa, y0 + h, za], [xb, y0 + h, za], [xb, y0 + h, zb], [xa, y0 + h, zb]])
    F = np.array([[0, 1, 2], [0, 2, 3], [4, 6, 5], [4, 7, 6], [0, 4, 5], [0, 5, 1],
                  [1, 5, 6], [1, 6, 2], [2, 6, 7], [2, 7, 3], [3, 7, 4], [3, 4, 0]])
    return V, F


def slab(poly, z0, z1):
    """Polygon (x, y, holes allowed) extruded from z0 to z1 as one closed solid: two caps
    and the walls, wound outward in the body frame (place() mode "fixed")."""
    poly = orient(poly, sign=1.0)                     # exterior CCW, holes CW: walls face out
    T = triangulate(poly)
    a, b = T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]
    cw = a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0] < 0
    T[cw] = T[cw][:, ::-1]
    V, F = [], []
    for zz, tri in ((z1, T), (z0, T[:, ::-1])):        # cap at z1 faces +z, cap at z0 faces -z
        F += (np.arange(len(tri) * 3).reshape(-1, 3) + len(V)).tolist()
        V += np.column_stack([tri.reshape(-1, 2), np.full(len(tri) * 3, zz)]).tolist()
    for r in [poly.exterior] + list(poly.interiors):
        r = np.asarray(r.coords)
        for (x0, y0), (x1, y1) in zip(r[:-1], r[1:]):
            i = len(V)
            V += [[x0, y0, z0], [x1, y1, z0], [x1, y1, z1], [x0, y0, z1]]
            F += [[i, i + 1, i + 2], [i, i + 2, i + 3]]
    return np.array(V), np.array(F), "fixed"


def turn_y(part, ang):
    """Part rotated by ang (rad) about the body's vertical axis; a rotation keeps winding."""
    c, s = math.cos(ang), math.sin(ang)
    V = np.asarray(part[0], float) @ np.array([[c, 0, -s], [0, 1, 0], [s, 0, c]])
    return (V,) + tuple(part[1:])


def bat(hand, direction, length=0.46):
    """Baseball bat (body units) through the grip point along `direction`, knob first."""
    d = unit(direction)
    return tube(np.asarray(hand) - d * 0.05, np.asarray(hand) + d * length, 0.01, 0.02, 6)


def hoop_ball(c):
    return ball(c, 0.066, 8, 6)


def pose(kind):
    """Bodies for each statue, posed from photographs and published descriptions."""
    if kind == "don_james":          # standing, arms folded right over left, cap, looking out (photo, Sept 2025)
        b = Body(outfit="coach", head=(0.04, 1, 0.06), gaze=(0.12, -0.1, 1),
                 arms=(dict(at=(-0.035, 0.72, 0.13), bend=(1, -0.6, 0.3)), dict(at=(0.05, 0.7, 0.12), bend=(-1, -0.6, 0.3))),
                 hands=((-1, 0.05, -0.25), (1, 0.15, -0.4)),
                 legs=(dict(at=(0.1, 0.045, 0.0), bend=(0, 0, 1)), dict(at=(-0.1, 0.045, 0.01), bend=(0, 0, 1))),
                 feet=((0.2, 0, 1), (-0.2, 0, 1)))
        return b
    if kind == "jim_owens":          # kneeling on the left knee, forearms crossed on the raised right knee, football (photo)
        b = Body(outfit="football", pelvis=(0, 0.31, -0.03), spine=(0, 1, 0.3), chest=(0, 1, 0.45), head=(0, 1, 0.1),
                 gaze=(-0.05, 0.05, 1),
                 legs=(dict(at=(0.1, 0.045, 0.235), bend=(0, 1, 0.6)), dict(at=(-0.085, 0.06, -0.215), bend=(0, -0.5, 1))),
                 feet=((0.05, 0, 1), (0, -0.55, -0.8)),
                 arms=(((0.15, -0.85, 0.5), (-0.85, -0.2, 0.45)), ((0.2, -0.8, 0.6), (0.9, -0.05, 0.42))),
                 hands=((-0.3, -0.9, 0.3), (0.6, -0.75, 0.2)))
        b.extra.append(ball(b.j["hd_r"] + [0.035, -0.05, -0.03], 0.045, 8, 5, (1.65, 1.0, 1.0)))   # ball against the knee
        return b
    if kind == "griffey":            # left-handed follow-through, eyes up the right-field line: left arm across the
        # body, bat low in the right hand pointing down past the right foot (photos, 2017 and 2021)
        b = Body(pelvis=(0, 0.51, 0), spine=(0.02, 1, -0.03), turn=0.35, head=(0.08, 1, -0.05), gaze=(0.6, 0.6, 0.55),
                 arms=(((0.3, -1, 0.2), (0.25, -0.75, 0.6)), ((0.85, 0.02, 0.5), (1, 0.15, 0.1))),
                 hands=(None, (1, 0.2, 0.0)),
                 legs=(dict(at=(0.22, 0.045, 0.14), bend=(0.4, 0, 1)), dict(at=(-0.08, 0.045, -0.1), bend=(0, 0, 1))),
                 feet=((0.5, 0, 1), (-0.15, 0, 1)))
        b.extra.append(bat(b.j["hd_r"], (0.5, -0.75, 0.45)))
        return b
    if kind == "edgar":              # right-handed follow-through of "The Double": both hands high by the left
        # shoulder, bat standing up behind the helmet, eyes down the left-field line (photo, 2021)
        b = Body(spine=(-0.03, 1, -0.02), turn=-0.35, head=(-0.05, 1, 0.02), gaze=(-0.55, 0.12, 0.85), helmet=True,
                 arms=(dict(at=(-0.1, 0.9, 0.07), bend=(0.2, -1, 0.8)), dict(at=(-0.15, 0.875, 0.02), bend=(-1, -0.6, 0))),
                 hands=((-0.1, 1, -0.1), (-0.1, 1, -0.1)),
                 legs=(dict(at=(0.12, 0.075, -0.12), bend=(0.1, 0, 1)), dict(at=(-0.1, 0.045, 0.12), bend=(0, 0, 1))),
                 feet=((-0.15, -0.6, 0.8), (-0.35, 0, 1)))
        b.extra.append(bat((b.j["hd_r"] + b.j["hd_l"]) / 2, (-0.08, 1, -0.22)))
        return b
    if kind == "ichiro":             # pre-pitch ritual: right arm straight out at the pitcher, bat upright in the fist,
        # left hand across the chest tugging the right sleeve (photos, April 2026)
        b = Body(turn=0.15, head=(0.03, 1, 0.05), gaze=(0.5, 0.15, 0.85), helmet=True,
                 arms=(((0.45, 0.4, 0.8), (0.45, 0.42, 0.8)), dict(at=(0.06, 0.73, 0.1), bend=(-0.3, -1, 0.3))),
                 hands=((0.45, 0.42, 0.8), (1, 0.5, -0.3)),
                 legs=(dict(at=(0.1, 0.045, 0.02), bend=(0.1, 0, 1)), dict(at=(-0.1, 0.045, -0.02), bend=(0, 0, 1))),
                 feet=((0.25, 0, 1), (-0.15, 0, 1)))
        b.extra.append(bat(b.j["hd_r"], (0.02, 1, -0.05)))
        return b
    if kind == "wilkens":            # driving right, low dribble in the right hand, left arm up guarding, head up to pass (photo)
        b = Body(outfit="basketball", pelvis=(0, 0.45, 0), spine=(0.05, 1, 0.45), chest=(0.02, 1, 0.3), turn=0.1,
                 head=(0, 1, 0.15), gaze=(0.1, 0.12, 1),
                 arms=(dict(at=(0.25, 0.3, 0.16), bend=(0.6, 0, -0.6)), dict(at=(-0.04, 0.5, 0.33), bend=(-1, 0.5, 0.2))),
                 hands=((0.1, -0.7, 0.4), (0.5, -0.8, 0.3)),
                 legs=(dict(at=(0.18, 0.05, 0.3), bend=(0.1, 0.4, 1)), dict(at=(-0.05, 0.05, -0.2), bend=(0, 0, 1))),
                 feet=((0.25, 0, 1), (0, -0.2, 1)))
        b.extra.append(hoop_ball(b.j["hd_r"] + [0.02, -0.08, 0.02]))
        return b
    if kind == "sue_bird":           # airborne right-handed lay-in off the left foot: right knee up, ball on the right
        # palm above her head, left hand at the waist, ponytail flying (photo, 2025)
        b = Body(outfit="basketball", pelvis=(0, 0.62, 0), spine=(0, 1, 0.3), chest=(-0.08, 1, 0.3), turn=-0.2,
                 head=(0, 1, 0.12), gaze=(0.05, 0.45, 1),
                 arms=(((0.15, 0.85, 0.5), (0.08, 1, 0.4)), dict(at=(0.0, 0.62, 0.13), bend=(-0.6, -0.3, -0.3))),
                 hands=((0, 1, 0.3), (1, -0.3, 0.2)),
                 legs=(dict(at=(0.09, 0.42, 0.11), bend=(0, 0.4, 1)), dict(at=(-0.07, 0.26, -0.31), bend=(0, -0.2, 1))),
                 feet=((0, -0.6, 0.8), (0, -0.9, -0.35)))
        b.extra.append(hoop_ball(b.j["hd_r"] + [0, 0.075, 0.02]))
        h = b.j["head"]
        b.extra.append(tube(h + [0, 0.03, -0.05], h + [0.01, -0.03, -0.17], 0.028, 0.018, 6))      # ponytail
        return b
    raise KeyError(kind)


def walker(side):
    """Cameron (side = 1, on the right) or McLemore (-1): walking the flag forward, inner
    hand high on the top corner, outer hand across the chest on the edge below it."""
    m = lambda v: (v[0] * side, v[1], v[2])   # noqa: E731
    inner = dict(at=m((-0.2, 0.93, 0.12)), bend=m((-0.2, -1, -0.3)))
    outer = dict(at=m((-0.16, 0.72, 0.15)), bend=m((0.7, -0.6, 0)))
    ahead = dict(at=m((0.09, 0.045, 0.15)), bend=(0, 0, 1))
    behind = dict(at=m((-0.07, 0.075, -0.15)), bend=(0, 0, 1))
    hi, lo = m((-0.5, 0.8, 0.3)), m((-0.8, -0.2, 0.5))
    if side > 0:                     # Cameron: right arm on the outside, right foot ahead
        arms, hands, legs, feet = (outer, inner), (lo, hi), (ahead, behind), ((0.1, 0, 1), (0, -0.45, 1))
    else:
        arms, hands, legs, feet = (inner, outer), (hi, lo), (behind, ahead), ((0, -0.45, 1), (-0.1, 0, 1))
    return Body(turn=-0.15 * side, head=(0, 1, 0.08), gaze=m((-0.15, 0.15, 1)), arms=arms, hands=hands,
                legs=legs, feet=feet)


def flag_pair():
    """Cameron (right) and McLemore (left) carrying the flag between them, in front of a low
    wall of bats (two rows standing for the 116); body units of the figures' height."""
    out, top = [], {}
    for side, dx in ((1, 0.6), (-1, -0.6)):
        b = walker(side)
        off = np.array([dx, -b.lowest(), 0])
        out += [(V + off, F) for V, F in b.parts()]
        top[side] = b.j["hd_l" if side > 0 else "hd_r"] + off
    tl, tr = top[-1] + [0, 0.02, 0], top[1] + [0, 0.02, 0]
    n = 10
    for i in range(n):                      # strips of a rippling cloth slab, each a thin convex hull
        pts = []
        for f in (i / n, (i + 1) / n):
            w = np.array([0, 0, 0.035 * math.sin(f * 2 * math.pi)])
            t_ = tl + (tr - tl) * f + w
            b_ = t_ + [0, -0.55 + 0.06 * math.sin(f * math.pi), 0.04]
            for p in (t_, b_):
                pts += [p + [0, 0, 0.006], p - [0, 0, 0.006]]
        out.append(hull(pts))
    wall = 2.6
    out.append(block(wall, 0.12, 1.0, 0.0, -0.75) + (NAVY,))
    for y in (0.08, 0.54):
        for i in range(29):
            out.append(block(0.024, 0.03, 0.38, y, -0.675, (i - 14) * wall / 30) + (BAT_ASH,))
    return out


def husky_dog():
    """Husky Spirit: a proud standing husky, head up, ears pricked, tail curled over the
    back (photo; body frame in metres, larger than life)."""
    X, Y, Z = np.eye(3)
    P = [hull(np.vstack([ring((0, y, z), X, Y, hw, hh, 10) for z, y, hw, hh in                    # deep chest, tucked belly
                         ((-0.5, 0.64, 0.14, 0.13), (-0.4, 0.66, 0.17, 0.16), (-0.12, 0.65, 0.17, 0.15),
                          (0.16, 0.6, 0.2, 0.23), (0.36, 0.63, 0.17, 0.19))]))]
    P.append(hull(np.vstack([ring((0, 0.7, 0.33), X, unit((0, 0.5, -1)), 0.15, 0.17, 10),               # neck and ruff
                             ring((0, 0.96, 0.44), X, unit((0, 0.3, -1)), 0.1, 0.1, 10)])))
    P.append(hull(np.vstack([ring((0, 1.03, 0.45), X, Y, 0.13, 0.11, 10), ring((0, 1.01, 0.56), X, Y, 0.1, 0.085),
                             ring((0, 0.97, 0.7), X, Y, 0.05, 0.045, 6)])))                           # broad skull, muzzle
    for s in (-1, 1):
        P.append(hull([(0.035 * s, 1.09, 0.44), (0.115 * s, 1.07, 0.44), (0.078 * s, 1.07, 0.5),
                       (0.085 * s, 1.22, 0.45), (0.075 * s, 1.09, 0.41)]))                            # pricked ears
        P.append(tube((0.085 * s, 0.6, 0.32), (0.08 * s, 0.03, 0.35), 0.065, 0.045, 8))              # forelegs
        P.append(tube((0.11 * s, 0.66, -0.42), (0.1 * s, 0.3, -0.53), 0.12, 0.065, 8))               # thigh to hock
        P.append(tube((0.1 * s, 0.3, -0.53), (0.1 * s, 0.03, -0.47), 0.055, 0.05, 7))
        for z in (0.39, -0.43):
            P.append(ball(((0.08 if z > 0 else 0.1) * s, 0.03, z), 0.055, 6, 4, (1, 0.6, 1.3)))      # paws
    P.append(hull(np.vstack([ring((0, 0.72, -0.56), X, Z, 0.065, 0.065, 6),
                             ring((0.04, 0.86, -0.42), X, Y, 0.1, 0.07, 8)])))                         # plume curled onto the back
    return P


def mitt():
    """The Mitt (1999): a 9 ft tall, 12 ft wide glove cut-out about 0.75 m thick, fingers
    fanned up, thumb low on the viewer's right as photographed, rocking on its heel, with the
    ball hole through the palm 3.5 ft up that children climb into (studio photo; metres)."""
    caps = lambda a, b, r: LineString([a, b]).buffer(r, quad_segs=4)   # noqa: E731
    g = unary_union([shapely.affinity.scale(Point(0.15, 1.12).buffer(1.0, quad_segs=6), 1.42, 1.12),
                     caps((1.2, 1.45), (1.45, 1.95), 0.36), caps((0.62, 1.8), (0.68, 2.36), 0.4),
                     caps((-0.02, 1.85), (-0.06, 2.36), 0.4), caps((-0.6, 1.6), (-0.72, 2.1), 0.38),
                     caps((-1.0, 0.95), (-1.45, 1.45), 0.44)])
    g = g.difference(Point(0.3, 1.12).buffer(0.52, quad_segs=5)).simplify(0.02)
    g = shapely.affinity.translate(g, 0, -g.bounds[1])
    return [slab(max(polys(g), key=lambda p: p.area), -0.38, 0.38)]


def vital_spirit():
    """Vital Spirit (2026): 9 ft cut-out profile in 0.15 m plate on a low block, two legs,
    11 angular facets on the figure's right, gentle curves on its left, a ring for a head
    (photos; metres)."""
    zig = [(0.33, 0.0), (0.42, 0.22), (0.3, 0.45), (0.44, 0.7), (0.3, 0.92), (0.45, 1.15), (0.31, 1.38),
           (0.46, 1.6), (0.33, 1.8), (0.45, 1.95), (0.16, 2.08), (0.13, 2.04)]
    curve = [(-0.13, 2.04), (-0.16, 2.08)] + [(-(0.36 + 0.06 * math.sin(y * 4.2)), y) for y in np.linspace(1.98, 0.0, 14)]
    body = Polygon(zig + curve)
    head = Point(0, 2.34).buffer(0.36, quad_segs=6).difference(Point(0, 2.36).buffer(0.2, quad_segs=5))
    legs = LineString([(0, -0.1), (0, 0.62)]).buffer(0.07, quad_segs=3)
    g = unary_union([body, head]).difference(legs)
    out = [slab(p, -0.075, 0.075) for p in polys(g)]
    out = [(V + [0, 0.22, 0], F, m) for V, F, m in out]
    out.append(block(0.95, 0.34, 0.22) + (DARK_BRONZE,))
    return out


def octopus():
    """La Diab Pish (2021): a symmetrical eight-armed octopus cut from stainless steel with red
    glass suckers, its face at the bottom and its arms fanning up and out in lobes, the top pair
    curling into a heart; the two halves fold back like an open book. 8 ft tall, 10.5 ft wide,
    3.5 ft deep (photo; metres)."""
    lobes = [(0.42, 2.02, 0.38), (1.05, 1.74, 0.28), (1.26, 1.2, 0.27), (1.12, 0.62, 0.27)]   # (x, y, r), right half
    arms = [LineString([(0.12, 0.55), (0.35, 1.3), (x, y)]).buffer(0.17) for x, y, r in lobes[:1]]
    arms += [LineString([(0.15, 0.45 + 0.1 * i), (x, y)]).buffer(0.13) for i, (x, y, r) in enumerate(lobes[1:])]
    half = unary_union([Point(x, y).buffer(r, quad_segs=5) for x, y, r in lobes] + arms
                       + [Polygon([(0, 0), (0.22, 0.0), (0.62, 0.55), (0.6, 1.2), (0, 1.5)])])
    half = half.intersection(shapely.geometry.box(0, 0, 2, 3)).simplify(0.015)
    sx, sy = 1.6 / half.bounds[2], 2.44 / half.bounds[3]      # to 10.5 ft wide, 8 ft tall
    half = shapely.affinity.scale(half, sx, sy, origin=(0, 0))
    fold = math.radians(40)                                   # 1.6 m half x sin 40 deg ~ the 3.5 ft depth
    out = []
    for s in (1, -1):
        h = half if s > 0 else shapely.affinity.scale(half, -1, 1, origin=(0, 0))
        parts = [slab(p, -0.05, 0.05) + (STEEL,) for p in polys(h)]
        for x, y, r in lobes:                                 # suckers: red glass discs through the plate
            for k in range(5):
                a = k * 2 * math.pi / 5 + 0.3
                c = (s * sx * (x + r * 0.5 * math.cos(a)), sy * (y + r * 0.5 * math.sin(a)))
                parts.append(tube((c[0], c[1], -0.065), (c[0], c[1], 0.065), r * 0.2, r * 0.2, 7) + (RED_GLASS,))
        out += [turn_y(p, s * fold) for p in parts]
    for s in (-1, 1):                                           # eyes low in the middle
        out.append(turn_y(tube((s * 0.22, 0.6, -0.065), (s * 0.22, 0.6, 0.065), 0.09, 0.09, 8) + (RED_GLASS,), s * fold))
    out.append(block(0.3, 0.3, 0.2) + (STEEL,))
    return out


# Statues outside the venues, by OSM node: (kind, figure height in metres (1 for pieces built in
# metres), plinth steps [(w, d, h, colour[, "round"])] bottom up, material).
STATUES = {
    "13083289888": ("sue_bird", 1.92, [(1.8, 1.8, 0.25, DARK_GRANITE)], BRONZE),  # Julie Rotblatt-Amrany, 2025, ~8 ft
    "14190008025": ("wilkens", 2.1, [(1.8, 1.8, 0.25, DARK_GRANITE)], BRONZE),    # Lou Cella, 2025, 6 ft (AP) to 7 ft (studio)
    "10765295516": ("octopus", 1.0, [(1.4, 0.9, 0.15, DARK_GRANITE)], STEEL),     # Preston Singletary & David Franklin, 2021
    "5087780032": ("griffey", 2.2, [(1.1, 1.1, 1.22, GRANITE)], BRONZE),         # Lou Cella, 2017: 7 ft on 4 ft of granite
    "8999494761": ("edgar", 2.2, [(1.1, 1.1, 1.22, GRANITE)], BRONZE),           # Lou Cella, 2021
    "13722479940": ("ichiro", 2.2, [(1.1, 1.1, 1.22, GRANITE)], BRONZE),         # Lou Cella, 2026
    "2984031634": ("mitt", 1.0, [], BRONZE),                                     # Gerard Tsutakawa, 1999
    "14147192791": ("flag", 2.2, [(6.0, 2.6, 0.2, GRANITE)], BRONZE),            # Lou Cella, 2026: Cameron and McLemore
    "5739816652": ("don_james", 2.59, [(0.8, 0.8, 0.06, DARK_BRONZE, "round")], BRONZE),  # Lou Cella, 2017, 8 ft 6 in
    "4401582483": ("jim_owens", 2.4, [(2.5, 2.5, 0.85, CONCRETE), (2.65, 2.65, 0.25, CAP_STONE)], DARK_BRONZE),  # Ken Bjorge, 2003
    "3830983958": ("husky", 1.0, [], BRONZE),                                    # Georgia Gerber, 1995, "Husky Spirit"
    "13770816323": ("vital_spirit", 1.0, [(1.83, 1.83, 0.15, CONCRETE)], PATINA),  # Gerard Tsutakawa, 2026
}
FACING = {
    "5739816652": 350.0,     # Don James faces the Northwest Plaza rose garden, 19 m north (KIRO 7, 2017; OSM garden)
    "4401582483": 293.0,     # Jim Owens faces Montlake Boulevard (Seattle Times, 2003)
}
SINK = {"mitt": 0.12, "husky": 0.02}   # unplinthed pieces settle into the plaza rather than float on it


def base_plate(parts, rgb, margin=0.07, h=0.035):
    """Cast base under a figure: an elliptical slab around what touches the ground."""
    V = np.vstack([p[0] for p in parts])
    low = V[V[:, 1] < V[:, 1].min() + 0.06]
    c = (low.min(0) + low.max(0)) / 2
    hw, hd = np.maximum((low.max(0) - low.min(0))[[0, 2]] / 2 + margin, 0.2)
    return hull(np.vstack([ring((c[0], -h, c[2]), (1, 0, 0), (0, 0, 1), hw, hd, 12),
                           ring((c[0], 0.0, c[2]), (1, 0, 0), (0, 0, 1), hw * 0.97, hd * 0.97, 12)])) + (rgb,)


def statue_parts(kind, rgb):
    """Body-frame parts of one statue, standing on y = 0 (figures in units of their height)."""
    if kind == "husky":
        return husky_dog()
    if kind == "mitt":
        return mitt()
    if kind == "vital_spirit":
        return vital_spirit()
    if kind == "octopus":
        return octopus()
    if kind == "flag":
        P = flag_pair()
        P = [base_plate([p for p in P if len(p) == 2], DARK_BRONZE, 0.1)] + P
    else:
        b = pose(kind)
        P = [(V - [0, b.lowest(), 0], F) for V, F in b.parts()]
        if kind == "don_james":      # his plinth is the cast base
            return P
        P = [base_plate(P, rgb)] + P
    lift = -P[0][0][:, 1].min()
    return [(p[0] + [0, lift, 0],) + tuple(p[1:]) for p in P]


def build(k, venue_areas, ground_y=None):
    """ground_y(e, n): Godot y of the terrain (the export passes the engine heightmap); default engine_y of the DEM."""
    pts = gpd.read_file(WORK / "osm.gpkg", layer="points", columns=["osm_id", "name"]).to_crs(CRS)
    pts = pts[pts.osm_id.isin(list(STATUES))]
    outlines = unary_union(venue_areas)
    dem = rasterio.open(OUT / "dem_1m.tif")
    if ground_y is None:
        def ground_y(e, n):
            return engine_y(np.array([float(v[0]) for v in dem.sample(list(zip(np.atleast_1d(e), np.atleast_1d(n))))]), k)
    parts, info = [], []
    for oid, name, p in zip(pts.osm_id, pts["name"], pts.geometry):
        kind, scale, plinth, rgb = STATUES[oid]
        near = shapely.ops.nearest_points(outlines.boundary, p)[0]
        bearing = FACING.get(oid, math.degrees(math.atan2(p.x - near.x, p.y - near.y)) % 360)   # away from the venue
        ground = float(ground_y(p.x, p.y)[0])
        top = ground - SINK.get(kind, 0.0)
        if plinth:                   # exaggerated slopes: the plinth spans its lowest to its highest corner
            a = math.radians(bearing)
            w, d = plinth[0][:2]
            fp = np.array([(p.x + (x * math.cos(a) + z * math.sin(a)) * w / 2, p.y + (-x * math.sin(a) + z * math.cos(a)) * d / 2)
                           for x in (-1, 0, 1) for z in (-1, 0, 1)])
            fh = ground_y(fp[:, 0], fp[:, 1])
            top = float(fh.min()) - 0.2
            ground = float(fh.max())
        for i, (w, d, h, stone, *shape) in enumerate(plinth):
            hh = h + (ground - top if i == 0 else 0.0)
            step = hull(np.vstack([ring((0, y, 0), (1, 0, 0), (0, 0, 1), w / 2, d / 2, 14) for y in (0, hh)])) \
                if shape == ["round"] else block(w, d, hh)
            parts += place([step], (p.x, p.y), bearing, 1.0, top, stone)
            top += hh
        body = statue_parts(kind, rgb)
        parts += place(body, (p.x, p.y), bearing, scale, top, rgb)
        tall = max(V[:, 1].max() for V, *_ in body) * scale
        info.append({"osm_id": oid, "name": name if isinstance(name, str) else "Cameron and McLemore 2001 flag",
                     "kind": kind, "e": round(p.x, 1), "n": round(p.y, 1), "facing_deg": round(bearing, 1),
                     "height_m": scale, "statue_m": round(float(tall), 2), "plinth_m": round(top - ground, 2)})
    dem.close()
    export_glb({"statues-col": merge(parts)}, ASSETS / "statues.glb")
    return info
