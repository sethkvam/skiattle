"""Seattle's central waterfront: the pier buildings from Colman Dock (Pier 52) to Pier 70.

Every building stands on its pier's deck slab, which stays as 50_export_engine.piers() makes
it (OSM man_made=pier at the median lidar deck height; deck_height() repeats that measure). The
ground plane of each model is flat at that deck: Godot y = s z + (k - s) z_deck, so the deck
itself lands at y = k z_deck like the slab. Walls start 5 cm under the deck top; where a
footprint leaves the slab a pile-coloured skirt reaches down to the water. One glb per model,
because neighbouring decks differ by up to 2.3 m.

Pier sheds (Piers 54-57, the Aquarium on 59, Pier 70, the Port of Seattle on 69, the cruise
terminal on 66): the 1900-1905 heavy-timber sheds are parallelograms in plan with a gabled
monitor roof over the central bay and shed roofs over the outer bays (Seattle Landmarks
Preservation Board, Report on Designation LPB 532, Central Waterfront Piers). Each roof is a
cross-section fitted to the 2021 lidar (segmented least squares over the median section across
the pier, a vertical step where the monitor's clerestory rises), extruded along the pier and
clipped to the OSM footprint; the walls follow the section, so the gable ends are the section
itself. Clerestory glazing, windows, arcades, false fronts, towers and signs are placed from
photographs. Lettering is real geometry: matplotlib TextPath outlines extruded into closed slabs.

Other buildings are cut from the lidar: flat terraces (each level a prism over the cells at or
above it, so regions nest without gaps or shared walls) or the lidar surface itself where the
roofs are irregular (Bell Harbor's pitched wings, the Aquarium's Pier 60 pools, Colman Dock's
walkways and canopies).

Colman Dock: the terminal (in the 2021 lidar at its full outline under a flat roof), the overhead
loading walkways, the walkway to the passenger-only ferry terminal and that terminal are lidar
models; the entry building, the elevated plaza and its canopy (2023) and Pier 58's jellyfish
climbing frame (2025) are built from OSM, published facts and photographs (lidar_check False).
The slips over the water stay clear for the ferry that ships.py docks there.
"""
import json
import math

import geopandas as gpd
import numpy as np
import shapely
import shapely.affinity
from scipy import ndimage
from shapely.geometry import LineString, Polygon, box
from shapely.geometry.polygon import orient
from shapely.ops import unary_union

from config import CRS, OUT, ROOT, WORK, structure_scale
from lidarkit import SNOW, Patch, fill_nearest, pier_deck
from meshkit import beam, export_glb, gx, gz, merge, polys, triangulate

ASSETS = ROOT / "game" / "assets"
MSL = json.loads((OUT / "water_levels.json").read_text())["Puget Sound (NOAA 9447130 MSL)"]["surface_m"]
ROOF_SNOW_DEG = 40.0          # venues.py: roofs flatter than this hold snow


# ---------------------------------------------------------------- frame ------

class Model:
    """Mesh parts of one glb on a flat ground plane at z0 (true m NAVD88): Godot y = s z + (k - s) z0."""

    def __init__(self, name, z0, top, k, tower_scale, centre):
        self.name, self.z0, self.k = name, float(z0), float(k)
        self.s = float(structure_scale(top - z0, tower_scale))
        self.plane = [float(centre[0]), float(centre[1]), 0.0, 0.0, float(z0)]
        self.paint, self.facade = [], []
        self.ybot = k * MSL - 1.0            # walls start in the water (models on the dock's terrain: under it)
        self.feet, self.pier = [], None

    def on_deck(self, pier):
        """Stand on a pier slab (50_export_engine.piers, y = k z_deck): walls start 5 cm under the deck
        top so they never share a plane with the slab's sides; skirt() fills under any overhang."""
        self.pier, self.ybot = pier, self.k * self.z0 - 0.05

    def skirt(self, rgb=(78, 70, 62)):
        """Piles-coloured walls from the water up to the deck under footprints that leave the slab."""
        if self.pier is None or not self.feet:
            return []
        over = unary_union(self.feet).buffer(0).difference(self.pier.buffer(0.05))
        out, yb = [], self.ybot
        self.ybot = self.k * MSL - 1.0
        for p in polys(over):
            if p.area > 1.0:
                out += prism(self, p, self.z0, rgb, SNOW)
        self.ybot = yb
        return out

    def y(self, z):
        return self.s * np.asarray(z, float) + (self.k - self.s) * self.z0

    def p3(self, e, n, z):
        return np.column_stack([gx(np.asarray(e, float)), self.y(z), gz(np.asarray(n, float))])

    def add(self, part, facade=False):
        if part is not None:
            (self.facade if facade else self.paint).append(part)

    def meshes(self):
        out = {}
        if self.paint:
            out[f"{self.name}-col"] = merge(self.paint)
        if self.facade:
            out[f"{self.name}_facade-col"] = merge(self.facade)
        return out

    def faces(self):
        return int(sum(len(p[1]) for p in self.paint + self.facade))


def oriented(V, F, want):
    """Flip triangles whose normal points against `want` ((3,) or (m, 3) Godot directions)."""
    F = np.asarray(F).copy()
    n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    flip = (n * np.broadcast_to(want, n.shape)).sum(1) < 0
    F[flip] = F[flip][:, ::-1]
    return F


def godot_dir(de, dn, dy=0.0):
    return np.array([de, dy, -dn], float)


def colours(rgb, n):
    return np.tile(np.asarray(rgb, float), (n, 1))


# ------------------------------------------------------------- primitives ----

def flat_poly(m, poly, z, rgb, down=False):
    """Horizontal polygon at true height z facing up (or down)."""
    T = triangulate(poly)
    if not len(T):
        return None
    V = m.p3(T[..., 0].ravel(), T[..., 1].ravel(), np.full(T.shape[0] * 3, z))
    F = np.arange(len(V)).reshape(-1, 3)
    return V, oriented(V, F, godot_dir(0, 0, -1.0 if down else 1.0)), colours(rgb, len(V))


def prism(m, poly, z1, wall, roof, z0=None, facade=False):
    """Flat-topped prism over a plan polygon from z0 (default: under the deck) to true z1."""
    out = []
    if z0 is None:
        m.feet.append(poly)
    for p in polys(poly):
        p = orient(p, 1.0)
        out.append(flat_poly(m, p, z1, roof))
        yb = m.ybot if z0 is None else float(m.y(z0))
        for ring in [p.exterior] + list(p.interiors):
            r = np.asarray(ring.coords)
            a, b = r[:-1], r[1:]
            k = len(a)
            q = np.empty((k, 4, 3))
            yt = float(m.y(z1))
            q[:, 0] = np.column_stack([gx(a[:, 0]), np.full(k, yb), gz(a[:, 1])])
            q[:, 1] = np.column_stack([gx(b[:, 0]), np.full(k, yb), gz(b[:, 1])])
            q[:, 2] = np.column_stack([gx(b[:, 0]), np.full(k, yt), gz(b[:, 1])])
            q[:, 3] = np.column_stack([gx(a[:, 0]), np.full(k, yt), gz(a[:, 1])])
            d = b - a
            want = np.repeat(np.column_stack([d[:, 1], np.zeros(k), d[:, 0]]), 2, axis=0)   # outward (dn, -de) in Godot
            idx = np.arange(k)[:, None] * 4
            F = np.hstack([np.hstack([idx, idx + 1, idx + 2]), np.hstack([idx, idx + 2, idx + 3])]).reshape(-1, 3)
            V = q.reshape(-1, 3)
            out.append((V, oriented(V, F, want), colours(wall, len(V))))
    return [o for o in out if o is not None]


class Plane:
    """A vertical plane on the wall line p0 -> along (unit, plan), facing `out` (unit, plan):
    local x along the wall from p0, h true metres above z_base, d metres out from the wall."""

    def __init__(self, m, p0, along, out, z_base):
        self.m, self.p0 = m, np.asarray(p0, float)
        self.a, self.o = np.asarray(along, float), np.asarray(out, float)
        self.zb = float(z_base)

    def pts(self, x, h, d):
        x, h, d = (np.broadcast_to(np.asarray(t, float), np.shape(x)) for t in (x, h, d))
        en = self.p0 + np.outer(x, self.a) + np.outer(d, self.o)
        return self.m.p3(en[:, 0], en[:, 1], self.zb + h)

    def slab(self, shape, d0, d1, rgb):
        """Closed slab of a 2D (x, h) polygon or MultiPolygon between d0 and d1 off the wall."""
        out = []
        n_out = godot_dir(*self.o)
        for p in polys(shape):
            p = orient(p, 1.0)
            T = triangulate(p)
            if not len(T):
                continue
            x, h = T[..., 0].ravel(), T[..., 1].ravel()
            for d, sgn in ((d1, 1.0), (d0, -1.0)):
                V = self.pts(x, h, np.full(len(x), d))
                F = np.arange(len(V)).reshape(-1, 3)
                out.append((V, oriented(V, F, n_out * sgn), colours(rgb, len(V))))
            for ring in [p.exterior] + list(p.interiors):
                r = np.asarray(ring.coords)
                a, b = r[:-1], r[1:]
                k = len(a)
                xs = np.column_stack([a[:, 0], b[:, 0], b[:, 0], a[:, 0]]).ravel()
                hs = np.column_stack([a[:, 1], b[:, 1], b[:, 1], a[:, 1]]).ravel()
                ds = np.tile([d0, d0, d1, d1], k)
                V = self.pts(xs, hs, ds)
                e2 = b - a                                     # outward 2D normal of a CCW ring: (dh, -dx)
                nx, nh = e2[:, 1], -e2[:, 0]
                want = np.outer(nx, godot_dir(*self.a)) + np.outer(nh, [0, 1.0, 0])
                idx = np.arange(k)[:, None] * 4
                F = np.hstack([np.hstack([idx, idx + 1, idx + 2]), np.hstack([idx, idx + 2, idx + 3])]).reshape(-1, 3)
                out.append((V, oriented(V, F, np.repeat(want, 2, axis=0)), colours(rgb, len(V))))
        return out

    def decal(self, shape, d, rgb):
        """Flat 2D shape d metres off the wall, facing out (its back is against the wall)."""
        out = []
        for p in polys(shape):
            T = triangulate(orient(p, 1.0))
            if not len(T):
                continue
            V = self.pts(T[..., 0].ravel(), T[..., 1].ravel(), np.full(T.shape[0] * 3, d))
            F = np.arange(len(V)).reshape(-1, 3)
            out.append((V, oriented(V, F, godot_dir(*self.o)), colours(rgb, len(V))))
        return out


def rect(x0, h0, x1, h1):
    return box(min(x0, x1), min(h0, h1), max(x0, x1), max(h0, h1))


def arch_shape(x0, x1, h0, h1, seg=10):
    """Round-headed opening from h0 up to the crown h1."""
    r = (x1 - x0) / 2
    c = (x0 + x1) / 2
    t = np.linspace(0, math.pi, seg + 1)
    pts = [(x0, h0), (x1, h0)] + [(c + r * math.cos(a), h1 - r + r * math.sin(a)) for a in t]
    return Polygon(pts)


def chamfer_rect(x0, x1, h0, h1, c):
    return Polygon([(x0, h0), (x1, h0), (x1, h1 - c), (x1 - c, h1), (x0 + c, h1), (x0, h1 - c)])


# ------------------------------------------------------------------ text -----

_FONTS = {}


def text_shape(s, height, family="DejaVu Sans", weight="bold", style="normal", tol=0.02):
    """Lettering as shapely polygons in metres, baseline at h = 0, starting at x = 0; returns (shape, width).
    Cap height is `height`."""
    from matplotlib.font_manager import FontProperties
    from matplotlib.textpath import TextPath
    key = (family, weight, style)
    if key not in _FONTS:
        _FONTS[key] = FontProperties(family=family, weight=weight, style=style)
    fp = _FONTS[key]
    cap = TextPath((0, 0), "H", size=1.0, prop=fp).get_extents().height
    path = TextPath((0, 0), s, size=height / cap, prop=fp)
    shape = Polygon()
    for ring in path.to_polygons(closed_only=True):
        if len(ring) < 4:
            continue
        p = Polygon(ring).buffer(0)
        if p.is_empty:
            continue
        shape = shape.symmetric_difference(p)
    shape = shape.simplify(tol * height).buffer(0)
    x0, _, x1, _ = shape.bounds
    return shapely.affinity.translate(shape, -x0, 0), x1 - x0



def sign(plane, text, x_mid, h_base, height, rgb, board=None, pad=0.35, depth=0.12, board_depth=0.25,
         family="DejaVu Sans", weight="bold", style="normal", d0=0.05, width=None):
    """Raised letters centred at x_mid on an optional board (rgb) standing d0 off the wall."""
    shape, w = text_shape(text, height, family, weight, style)
    if width is not None and w > width:
        shape = shapely.affinity.scale(shape, width / w, 1.0, origin=(0, 0))
        w = width
    shape = shapely.affinity.translate(shape, x_mid - w / 2, h_base)
    out = []
    dl = d0
    if board is not None:
        x0, h0, x1, h1 = shape.bounds
        out += plane.slab(rect(x0 - pad, h0 - pad, x1 + pad, h1 + pad), d0, d0 + board_depth, board)
        dl = d0 + board_depth
    out += plane.slab(shape, dl, dl + depth, rgb)
    return out, w


# ---------------------------------------------------------------- lidar ------

def deck_height(poly, b):
    """The deck the export's pier slab stands at (lidarkit.pier_deck, as 50_export_engine.piers())."""
    return pier_deck(poly, b)


def axis_of(poly):
    """Unit plan vector along the longest edge, pointing east."""
    c = np.asarray(poly.exterior.coords)
    d = np.diff(c, axis=0)
    L = np.hypot(*d.T)
    a = d[np.argmax(L)] / L.max()
    return -a if a[0] < 0 else a


def cross_profile(P, poly, c, u, t_range=None, bin_w=1.0, shrink=0.6, open_w=3):
    """Median lidar height in 1 m bins of v = (p - c).w across the building, w left of u, over t_range along u."""
    w = np.array([-u[1], u[0]])
    E, N = P.centres()
    m = P.mask(poly.buffer(-shrink))
    Z = ndimage.grey_opening(P.dsm, size=(open_w, open_w)) if open_w > 1 else P.dsm
    pts = np.column_stack([E[m] - c[0], N[m] - c[1]])
    z = Z[m]
    t, v = pts @ u, pts @ w
    if t_range is not None:
        k = (t >= t_range[0]) & (t <= t_range[1])
        v, z = v[k], z[k]
    bins = np.arange(np.floor(v.min()), v.max() + bin_w, bin_w)
    idx = np.digitize(v, bins) - 1
    vc, zc = [], []
    for i in range(len(bins) - 1):
        s = idx == i
        if s.sum() >= 3:
            vc.append(bins[i] + bin_w / 2)
            zc.append(float(np.median(z[s])))
    return np.array(vc), np.array(zc)


def segment_fit(v, z, lam=0.6, min_pts=3):
    """Segmented least squares (dynamic programming): lines minimising SSE + lam per segment."""
    n = len(v)
    cost = np.full((n, n), np.inf)
    for i in range(n):
        for j in range(i + min_pts - 1, n):
            A = np.column_stack([v[i:j + 1], np.ones(j - i + 1)])
            coef, *_ = np.linalg.lstsq(A, z[i:j + 1], rcond=None)
            r = z[i:j + 1] - A @ coef
            cost[i, j] = float(r @ r)
    best = np.full(n + 1, np.inf)
    best[0] = 0.0
    prev = np.zeros(n + 1, int)
    for j in range(1, n + 1):
        for i in range(j):
            cst = best[i] + cost[i, j - 1] + lam
            if cst < best[j]:
                best[j], prev[j] = cst, i
    segs, j = [], n
    while j > 0:
        segs.append((prev[j], j - 1))
        j = prev[j]
    out = []
    for i, j in segs[::-1]:
        A = np.column_stack([v[i:j + 1], np.ones(j - i + 1)])
        coef, *_ = np.linalg.lstsq(A, z[i:j + 1], rcond=None)
        out.append((float(v[i]), float(v[j]), float(coef[0]), float(coef[1])))
    return out


def profile_from_segments(segs, v_lo, v_hi, step_min=0.5):
    """Roof section [(v, z)] from fitted segments: neighbours meet at their lines' intersection
    when it lies between them, else a vertical step (clerestory) half way."""
    pts = [(v_lo, segs[0][2] * v_lo + segs[0][3])]
    for (a0, a1, sa, ia), (b0, b1, sb, ib) in zip(segs[:-1], segs[1:]):
        vm = (a1 + b0) / 2
        za, zb = sa * vm + ia, sb * vm + ib
        if abs(za - zb) > step_min:
            pts += [(vm, za), (vm, zb)]
            continue
        if abs(sa - sb) > 1e-6:
            vx = (ib - ia) / (sa - sb)
            if a1 - 0.5 <= vx <= b0 + 0.5:
                pts.append((vx, sa * vx + ia))
                continue
        pts.append((vm, (za + zb) / 2))
    pts.append((v_hi, segs[-1][2] * v_hi + segs[-1][3]))
    return pts


# ----------------------------------------------------------------- sheds -----

class Shed:
    """A roof section `prof` [(v, z)] (v across, increasing to the left of u) extruded along u
    over the plan polygon `foot` (origin c), clipped to it; walls follow the section."""

    def __init__(self, m, foot, c, u, prof):
        self.m, self.foot, self.c, self.u = m, orient(foot, 1.0), np.asarray(c, float), np.asarray(u, float)
        self.w = np.array([-u[1], u[0]])
        self.prof = [(float(v), float(z)) for v, z in prof]

    def v_of(self, p):
        return (np.asarray(p, float) - self.c) @ self.w

    def z_at(self, v):
        return self._line(v, v)

    def band(self, v0, v1, L=2000.0):
        a, b = self.c + v0 * self.w, self.c + v1 * self.w
        return Polygon([a - L * self.u, a + L * self.u, b + L * self.u, b - L * self.u])

    def roof(self, colour):
        out = []
        pr = self.prof
        for (v0, z0), (v1, z1) in zip(pr[:-1], pr[1:]):
            if v1 - v0 < 1e-6:
                continue
            strip = self.foot.intersection(self.band(v0, v1))
            slope = math.degrees(math.atan(abs(z1 - z0) / (v1 - v0)))
            for p in polys(strip):
                T = triangulate(p)
                if not len(T):
                    continue
                e, n = T[..., 0].ravel(), T[..., 1].ravel()
                vv = self.v_of(np.column_stack([e, n]))
                z = z0 + (vv - v0) / (v1 - v0) * (z1 - z0)
                V = self.m.p3(e, n, z)
                F = np.arange(len(V)).reshape(-1, 3)
                out.append((V, oriented(V, F, [0, 1.0, 0]), colours(colour(slope), len(V))))
        return out

    def walls(self, bands, trim=None, trim_w=0.35, z_floor=None):
        """Walls round the footprint from under the deck up to the section. bands: [(h_top, rgb)]
        true metres above the deck, bottom up (the last reaches the roof); trim: rgb of a band
        trim_w deep under the eaves and rakes. Records self.pieces [(p0, p1, z_top0, z_top1, out)]."""
        out = []
        self.pieces = []
        if z_floor is None:
            self.m.feet.append(self.foot)
        cuts = sorted({v for v, _ in self.prof})
        yb = self.m.ybot if z_floor is None else float(self.m.y(z_floor))
        for ring in [self.foot.exterior] + list(self.foot.interiors):
            r = np.asarray(ring.coords)
            for a, b in zip(r[:-1], r[1:]):
                va, vb = self.v_of(a), self.v_of(b)
                ts = [0.0, 1.0] + [(vc - va) / (vb - va) for vc in cuts if abs(vb - va) > 1e-9 and
                                   min(va, vb) < vc < max(va, vb)]
                ts = sorted(ts)
                nrm = np.array([b[1] - a[1], -(b[0] - a[0])])
                nrm /= np.linalg.norm(nrm) + 1e-12
                for t0, t1 in zip(ts[:-1], ts[1:]):
                    if t1 - t0 < 1e-9:
                        continue
                    p0, p1 = a + (b - a) * t0, a + (b - a) * t1
                    vm = self.v_of((p0 + p1) / 2)
                    za, zb = self._line(vm, self.v_of(p0)), self._line(vm, self.v_of(p1))
                    self.pieces.append((p0, p1, za, zb, nrm))
                    out += wall_quad(self.m, p0, p1, yb, za, zb, nrm, bands)
                    if trim is not None and np.linalg.norm(p1 - p0) > 0.2:
                        L = float(np.linalg.norm(p1 - p0))
                        pl = Plane(self.m, p0, (p1 - p0) / L, nrm, self.m.z0)
                        ha, hb = za - self.m.z0, zb - self.m.z0
                        out += pl.decal(Polygon([(0, ha - trim_w), (L, hb - trim_w), (L, hb), (0, ha)]), 0.03, trim)
        return out

    def _line(self, vm, v):
        pr = self.prof
        for (v0, z0), (v1, z1) in zip(pr[:-1], pr[1:]):
            if v1 > v0 and v0 <= vm <= v1:
                return z0 + (v - v0) / (v1 - v0) * (z1 - z0)
        return pr[0][1] if vm < pr[0][0] else pr[-1][1]

    def steps(self):
        """Vertical steps of the section: [(v, z_low, z_high, facing_sign)] (facing +w if the low side is at larger v)."""
        out = []
        pr = self.prof
        for (v0, z0), (v1, z1) in zip(pr[:-1], pr[1:]):
            if abs(v1 - v0) < 1e-6 and abs(z1 - z0) > 1e-3:
                out.append((v0, min(z0, z1), max(z0, z1), -1.0 if z0 < z1 else 1.0))
        return out

    def step_lines(self, v):
        """Plan segments of the line v = const inside the footprint."""
        a = self.c + v * self.w
        ln = LineString([a - 2000 * self.u, a + 2000 * self.u]).intersection(self.foot)
        segs = []
        for g in getattr(ln, "geoms", [ln]):
            if isinstance(g, LineString) and g.length > 0.5:
                p = np.asarray(g.coords)
                segs.append((p[0], p[-1]))
        return segs

    def clerestories(self, frame_rgb, glass_rgb, pane=1.6, mull=0.35, sill=0.3):
        """The monitor's clerestory: a wall on each step, glazed in panes."""
        out = []
        for v, lo, hi, face in self.steps():
            for p0, p1 in self.step_lines(v):
                along = (p1 - p0) / np.linalg.norm(p1 - p0)
                outd = self.w * face
                L = float(np.linalg.norm(p1 - p0))
                pl = Plane(self.m, p0, along, outd, self.m.z0)
                h0, h1 = lo - self.m.z0, hi - self.m.z0
                V = pl.pts([0, L, L, 0], [h0 - 0.3, h0 - 0.3, h1, h1], [0, 0, 0, 0])
                out.append((V, oriented(V, [[0, 1, 2], [0, 2, 3]], godot_dir(*outd)), colours(frame_rgb, 4)))
                if h1 - h0 > 0.8:
                    n = max(1, int((L - mull) // (pane + mull)))
                    x0 = (L - n * (pane + mull) + mull) / 2
                    panes = [rect(x0 + i * (pane + mull), h0 + sill, x0 + i * (pane + mull) + pane, h1 - 0.25)
                             for i in range(n)]
                    out += pl.decal(unary_union(panes), 0.04, glass_rgb)
        return out


def wall_planes(m, foot, min_len=3.0):
    """Plan wall lines of a footprint: [(p0, p1, along, out, length)] for edges >= min_len (outward normals)."""
    out = []
    r = np.asarray(orient(foot, 1.0).exterior.coords)
    for a, b in zip(r[:-1], r[1:]):
        L = float(np.hypot(*(b - a)))
        if L < min_len:
            continue
        al = (b - a) / L
        out.append((a, b, al, np.array([al[1], -al[0]]), L))
    return out


def window_row(pl, L, h0, h1, w, gap, rgb, frame=None, margin=1.0, d=0.04, frame_w=0.15):
    """A row of rectangular windows across a wall plane of length L, centred."""
    n = int((L - 2 * margin + gap) // (w + gap))
    if n < 1:
        return []
    x0 = (L - (n * w + (n - 1) * gap)) / 2
    shapes = [rect(x0 + i * (w + gap), h0, x0 + i * (w + gap) + w, h1) for i in range(n)]
    out = []
    if frame is not None:
        out += pl.decal(unary_union([s.buffer(frame_w, join_style="mitre") for s in shapes]), d * 0.5, frame)
    out += pl.decal(unary_union(shapes), d, rgb)
    return out


def fit_shed(m, P, foot, lam=0.6, t_range=None, v_clip=None, c=None, u=None):
    """Shed over `foot` with its section fitted to the lidar (t_range: along-axis window, relative to c)."""
    u = axis_of(foot) if u is None else np.asarray(u, float)
    c = np.asarray(foot.centroid.coords[0]) if c is None else np.asarray(c, float)
    w = np.array([-u[1], u[0]])
    v, z = cross_profile(P, foot, c, u, t_range)
    if v_clip is not None:
        k = (v >= v_clip[0]) & (v <= v_clip[1])
        v, z = v[k], z[k]
    segs = segment_fit(v, z, lam)
    vv = (np.asarray(foot.exterior.coords) - c) @ w
    lo, hi = float(vv.min()), float(vv.max())
    if v_clip is not None:
        lo, hi = max(lo, v_clip[0] - 0.5), min(hi, v_clip[1] + 0.5)
    return Shed(m, foot, c, u, profile_from_segments(segs, lo, hi)), segs


def roof_paint(roof_rgb):
    return lambda slope: SNOW if slope < ROOF_SNOW_DEG else roof_rgb


def main_poly(g):
    """Largest polygon of a (Multi)Polygon."""
    return max(polys(g), key=lambda p: p.area)


def rows(b, ids):
    return b.osm_way_id.isin(ids).to_numpy()


# --------------------------------------------------------------- terraces ----

def terrace_levels(Z, mask, bw=0.6, min_cells=25, min_gap=1.2):
    """Flat roof levels in the lidar heights Z over mask: kernel-density peaks at least min_gap apart."""
    z = Z[mask]
    grid = np.arange(z.min() - 1, z.max() + 1, 0.1)
    dens = np.exp(-0.5 * ((grid[:, None] - z[None, :]) / bw) ** 2).sum(1)
    peaks = [i for i in range(1, len(grid) - 1) if dens[i] >= dens[i - 1] and dens[i] > dens[i + 1]]
    peaks.sort(key=lambda i: -dens[i])
    lv = []
    for i in peaks:
        if all(abs(grid[i] - g) >= min_gap for g in lv):
            lv.append(grid[i])
    lv = np.array(sorted(lv))
    lab = np.argmin(np.abs(z[:, None] - lv[None, :]), 1)
    keep = np.bincount(lab, minlength=len(lv)) >= min_cells
    return lv[keep]


def terraces(m, P, foot, wall, roof, levels=None, open_w=3, simplify=0.8, min_area=12.0, facade=False, mode=5):
    """A building as stacked flat terraces cut from the lidar: the cells of each level and every
    higher one form a region (so regions nest and leave no gaps); each region is a prism to its
    level's median lidar height. wall/roof: rgb(a) or callables of the level height above the deck."""
    mask = P.mask(foot)
    Z = fill_nearest(P.dsm, mask)
    if open_w > 1:
        Z = ndimage.grey_opening(Z, size=(open_w, open_w))
    lv = terrace_levels(Z, mask) if levels is None else np.asarray(levels, float)
    lab = np.argmin(np.abs(Z[..., None] - lv[None, None, :]), -1)
    lab = ndimage.median_filter(lab, size=mode)
    out, used, z_prev = [], [], None
    for i, zl in enumerate(lv):
        cells = mask & (lab >= i)
        if cells.sum() < min_area:
            continue
        zi = float(np.median(Z[mask & (lab == i)])) if (mask & (lab == i)).any() else float(zl)
        if i == 0:
            region = foot
        else:
            region = unary_union(P.polygons(cells, simplify=simplify, min_area=min_area)).intersection(foot)
        region = region.buffer(0)
        if region.is_empty:
            continue
        w_ = wall(zi - m.z0) if callable(wall) else wall
        r_ = roof(zi - m.z0) if callable(roof) else roof
        out += prism(m, region, zi, w_, r_, z0=z_prev)     # walls from the level below: none coincide
        used.append((round(zi, 2), round(region.area)))
        z_prev = zi
    return out, used


def wall_quad(m, p0, p1, yb, za, zb, nrm, bands):
    """A vertical wall piece from Godot y yb up to true heights za (at p0) and zb (at p1), split into
    colour bands [(h_top above the deck, rgb)]."""
    out = []
    lo_a = lo_b = yb
    ta, tb = float(m.y(za)), float(m.y(zb))
    for i, (h, rgb) in enumerate(bands):
        last = i == len(bands) - 1
        ha = ta if last else min(ta, float(m.y(m.z0 + h)))
        hb = tb if last else min(tb, float(m.y(m.z0 + h)))
        if ha > lo_a + 1e-3 or hb > lo_b + 1e-3:
            V = np.array([[gx(p0[0]), lo_a, gz(p0[1])], [gx(p1[0]), lo_b, gz(p1[1])],
                          [gx(p1[0]), max(hb, lo_b), gz(p1[1])], [gx(p0[0]), max(ha, lo_a), gz(p0[1])]])
            out.append((V, oriented(V, [[0, 1, 2], [0, 2, 3]], godot_dir(*nrm)), colours(rgb, 4)))
        lo_a, lo_b = max(ha, lo_a), max(hb, lo_b)
    return out


def edges(foot, u, min_len=4.0):
    """Long footprint edges by side: {"N","S","E","W"} -> [(p0, p1, along, out, L)], ends by the outward normal."""
    out = {"N": [], "S": [], "E": [], "W": []}
    w = np.array([-u[1], u[0]])
    for a, b, al, o, L in wall_planes(None, foot, min_len):
        if abs(al @ u) > 0.95:
            out["N" if o @ w > 0 else "S"].append((a, b, al, o, L))
        else:
            out["E" if o @ u > 0 else "W"].append((a, b, al, o, L))
    return out


def long_windows(m, sh, side, rows, glass, frame, margin=2.0, min_len=6.0):
    """Rows of windows on the long walls of a shed. rows: [(h0, h1, width, gap)] above the deck."""
    out = []
    for a, b, al, o, L in edges(sh.foot, sh.u, min_len)[side]:
        top = min(sh._line(sh.v_of((a + b) / 2), sh.v_of(a)), sh._line(sh.v_of((a + b) / 2), sh.v_of(b))) - m.z0
        pl = Plane(m, a, al, o, m.z0)
        for h0, h1, wd, gap in rows:
            if h1 < top - 0.4:
                out += window_row(pl, L, h0, h1, wd, gap, glass, frame, margin)
    return out


def end_plane(m, sh, side):
    """The longest wall on an end (E or W) as a Plane, its length, and x of the ridge along it."""
    a, b, al, o, L = max(edges(sh.foot, sh.u)[side], key=lambda e: e[4])
    pl = Plane(m, a, al, o, m.z0)
    ridge_v = max(sh.prof, key=lambda p: p[1])[0]
    # x along the wall where v = ridge_v
    va, vb = sh.v_of(a), sh.v_of(b)
    xr = (ridge_v - va) / (vb - va) * L if abs(vb - va) > 1e-6 else L / 2
    return pl, L, xr, (a, b)


def gable_h(sh, pl, x):
    """Height above the deck of the section at distance x along an end wall plane."""
    p = pl.p0 + x * pl.a
    return sh.z_at(sh.v_of(p)) - sh.m.z0


# ------------------------------------------------------------ pier sheds -----

def x_at_v(sh, pl, v):
    """Distance along an end-wall plane to where the section coordinate is v."""
    va = sh.v_of(pl.p0)
    dv = float(pl.a @ sh.w)
    return (v - va) / dv


def hip_roof(m, poly, z_eave, z_ridge, rgb):
    """Hipped roof over a convex plan rectangle (pyramid if square): faces up."""
    r = np.asarray(orient(poly.minimum_rotated_rectangle, 1.0).exterior.coords)[:4]
    c = r.mean(0)
    e1, e2 = r[1] - r[0], r[2] - r[1]
    if np.linalg.norm(e1) >= np.linalg.norm(e2):
        ax, half = e1 / np.linalg.norm(e1), (np.linalg.norm(e1) - np.linalg.norm(e2)) / 2
    else:
        ax, half = e2 / np.linalg.norm(e2), (np.linalg.norm(e2) - np.linalg.norm(e1)) / 2
    a, b = c - ax * half, c + ax * half
    V = np.vstack([m.p3(r[:, 0], r[:, 1], np.full(4, z_eave)), m.p3([a[0], b[0]], [a[1], b[1]], [z_ridge, z_ridge])])
    # connect each eave edge to the nearer ridge end(s)
    F = []
    for i in range(4):
        j = (i + 1) % 4
        mid = (r[i] + r[j]) / 2
        da, db = np.linalg.norm(mid - a), np.linalg.norm(mid - b)
        if abs(da - db) < 1e-6 or half < 1e-6:
            F.append([i, j, 4 if da <= db else 5])
        else:
            ia, ib = (4, 5) if np.linalg.norm(r[i] - a) < np.linalg.norm(r[i] - b) else (5, 4)
            F += [[i, j, ib], [i, ib, ia]]
    F = np.array(F)
    cen = np.array([gx(c[0]), float(m.y(z_eave)), gz(c[1])])
    want = (V[F].mean(1) - cen) * np.array([1, 0, 1]) + np.array([0, 1.0, 0]) * 3.0
    return V, oriented(V, F, want), colours(rgb, len(V))


def pier_polys():
    mp = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["osm_id", "osm_way_id", "name", "man_made"],
                       where="man_made = 'pier'").to_crs(CRS)
    out = {}
    for oid, wid, g in zip(mp.osm_id, mp.osm_way_id, mp.geometry):
        out[oid if isinstance(oid, str) else wid] = g
    return out


def build_shed(name, b, pier, foot, k, tower_scale, fit, top=None, centre=None, rise=4.0):
    """Model + fitted shed (section from the lidar) for a footprint on a pier. The shed covers the
    part of the footprint where the lidar section stands `rise` m above the deck; the rest of the
    footprint (awnings, low annexes) becomes flat prisms at their lidar height (sh.annex)."""
    z0 = deck_height(pier, b)
    P = Patch(foot.bounds, pad=12)
    u = axis_of(foot) if fit.get("u") is None else np.asarray(fit["u"], float)
    c = np.asarray(foot.centroid.coords[0]) if fit.get("c") is None else np.asarray(fit["c"], float)
    v, z = cross_profile(P, foot, c, u, fit.get("t_range"))
    hi = np.nonzero(z > z0 + rise)[0]
    annex = []
    if len(hi):
        core = clip_tv(foot, c, u, v0=v[hi[0]] - 0.5, v1=v[hi[-1]] + 0.5)
        if core.area < foot.area - 5.0:
            for p in polys(foot.difference(core.buffer(0.01))):
                if p.area > 8.0 and P.mask(p.buffer(-0.5)).any():
                    zp = float(np.percentile(P.dsm[P.mask(p.buffer(-0.5))], 60))
                    if zp > z0 + 1.2:
                        annex.append((p, zp))
            foot = core
    sh, segs = fit_shed(None, P, foot, **fit)
    sh.annex = annex
    top = max(z for _, z in sh.prof) if top is None else top
    m = Model(name, z0, top, k, tower_scale, centre if centre is not None else foot.centroid.coords[0])
    m.on_deck(pier)
    sh.m = m
    return m, sh, P


def shed_body(m, sh, bands, roof_rgb, trim, glass, frame, clerestory=True, annex_rgb=None):
    m.paint += sh.roof(roof_paint(roof_rgb))
    m.paint += sh.walls(bands, trim)
    for p, zp in getattr(sh, "annex", []):
        m.paint += prism(m, p, zp, annex_rgb or bands[-1][1], SNOW)
    if clerestory:
        m.paint += sh.clerestories(frame, glass)


def section_info(sh):
    return [[round(v, 2), round(z, 2)] for v, z in sh.prof]


SIGN_FONT = "DejaVu Sans"
SERIF = "DejaVu Serif"
GLASS = (40, 52, 62)
DARK = (30, 32, 36)


def pier54(b, piers, k, ts):
    """Pier 54 (1900): Ivar's Acres of Clams and Ye Olde Curiosity Shop. Taupe siding, navy trim
    (photos: Joe Mabel 2009, 2021). East gable: four chamfered arcade openings (LPB 532), the
    'Ivar's' script and 'PIER 54' in the monitor gable, the Curiosity Shop's sign on the north
    bay; Ivar's restaurant marquee on the south addition; Ivar's Fish Bar at the SE corner."""
    ids = ["232088564", "232088573"]
    foot = main_poly(b[b.osm_way_id == "232088564"].geometry.iloc[0])
    m, sh, P = build_shed("pier54", b, piers["812602"], foot, k, ts, dict(lam=0.6, t_range=(-40, 40)))
    taupe, navy, teal = (178, 162, 140), (40, 50, 82), (40, 132, 140)
    shed_body(m, sh, [(0.6, navy), (99, taupe)], (78, 80, 86), navy, GLASS, (232, 230, 222))
    m.paint += long_windows(m, sh, "N", [(4.6, 6.0, 1.3, 1.1)], GLASS, (232, 230, 222))
    m.paint += long_windows(m, sh, "S", [(1.2, 3.0, 2.4, 1.2)], GLASS, navy)
    pl, L, xr, _ = end_plane(m, sh, "E")
    # four chamfered arcade openings across the main shed (south shoulder to the north bay)
    for xc in np.linspace(xr - 15.0, xr + 9.0, 4):
        m.paint += pl.decal(chamfer_rect(xc - 2.3, xc + 2.3, 0.0, 3.8, 0.8), 0.05, (52, 46, 44))
        m.paint += pl.decal(chamfer_rect(xc - 2.6, xc + 2.6, 0.0, 4.1, 0.9), 0.03, navy)
    # second level: paired square windows
    for xc in (xr - 12.0, xr - 6.5, xr - 1.5, xr + 1.5, xr + 6.5):
        m.paint += window_row(Plane(m, pl.p0 + pl.a * (xc - 1.6), pl.a, pl.o, m.z0), 3.2, 5.0, 6.4, 1.3, 0.3, GLASS,
                              (232, 230, 222), margin=0.0, d=0.05)
    hg = gable_h(sh, pl, xr)
    parts, _ = sign(pl, "Ivar's", xr, hg - 4.4, 1.8, navy, family=SERIF, style="italic", d0=0.06)
    m.paint += parts
    parts, _ = sign(pl, "PIER 54", xr, hg - 6.4, 1.3, teal, d0=0.06)
    m.paint += parts
    # Ye Olde Curiosity Shop on the north bay
    xn = x_at_v(sh, pl, sh.prof[-1][0] - 5.5)
    parts, _ = sign(pl, "Ye Olde Curiosity Shop", xn, 3.7, 0.6, (244, 236, 214), board=(146, 66, 40), pad=0.3,
                    family=SERIF, d0=0.06, width=8.0)
    m.paint += parts
    # Ivar's Acres of Clams marquee on the south addition
    xs = x_at_v(sh, pl, sh.prof[0][0] + 6.0)
    m.paint += pl.slab(rect(xs - 5.0, 3.0, xs + 5.0, 3.7), 0.05, 1.4, navy)
    parts, _ = sign(Plane(m, pl.p0, pl.a, pl.o, m.z0), "ACRES OF CLAMS", xs, 3.1, 0.42, (236, 240, 244), d0=1.4, depth=0.06)
    m.paint += parts
    parts, _ = sign(pl, "Ivar's", xs, 3.9, 1.3, (238, 120, 140), family=SERIF, style="italic", d0=1.0, depth=0.12)
    m.paint += parts
    # Ivar's Fish Bar: one storey with a stepped parapet, navy cap
    fb = main_poly(b[b.osm_way_id == "232088573"].geometry.iloc[0])
    h = float(np.percentile(P.dsm[P.mask(fb.buffer(-0.8))], 75)) if P.mask(fb.buffer(-0.8)).any() else m.z0 + 5.0
    m.paint += prism(m, fb, h, taupe, SNOW)
    for a, bb, al, o, Lf in wall_planes(m, fb, 6.0):
        if o @ np.array([1.0, 0.0]) > 0.3 or o @ np.array([0.0, -1.0]) > 0.6:
            fp = Plane(m, a, al, o, m.z0)
            hh = h - m.z0
            m.paint += fp.slab(Polygon([(0, hh - 0.5), (Lf, hh - 0.5), (Lf, hh + 0.3), (Lf * 0.65, hh + 0.3),
                                        (Lf * 0.6, hh + 0.9), (Lf * 0.4, hh + 0.9), (Lf * 0.35, hh + 0.3), (0, hh + 0.3)]),
                                0.0, 0.3, navy)
            if o @ np.array([1.0, 0.0]) > 0.3:
                parts, _ = sign(fp, "FISH BAR", Lf / 2, hh - 2.2, 0.7, (236, 240, 244), board=(32, 72, 150), d0=0.3)
                m.paint += parts
                m.paint += fp.decal(rect(1.0, 0.0, Lf - 1.0, 2.6), 0.04, (60, 54, 50))
    info = {"section_m": section_info(sh), "deck_m": round(m.z0, 2)}
    return m, ids, info


def lidar_box(P, rect_en, pct=75):
    """Lidar height (percentile) inside a plan rectangle (e0, n0, e1, n1)."""
    return float(np.percentile(P.dsm[P.mask(box(*rect_en))], pct))


def tower(m, sh, P, plan, rgb, roof_rgb, band_rgb, text, text_rgb, hip=1.8):
    """A small square tower rising through the shed roof, hipped on top, a lettered band on each face."""
    out = []
    zt = lidar_box(P, plan.bounds, 60) - 0.4
    out += prism(m, plan, zt, rgb, roof_rgb, z0=min(sh.z_at(sh.v_of(np.asarray(c))) for c in plan.exterior.coords) - 0.5)
    out.append(hip_roof(m, plan, zt, zt + hip, roof_rgb))
    for a, bb, al, o, L in wall_planes(m, plan, 2.0):
        pl = Plane(m, a, al, o, m.z0)
        h = zt - m.z0
        out += pl.decal(rect(0.0, h - 1.3, L, h - 0.2), 0.03, band_rgb)
        if text:
            parts, _ = sign(pl, text, L / 2, h - 1.1, 0.7, text_rgb, d0=0.03, depth=0.06, width=L - 0.6)
            out += parts
    return out


def pier55(b, piers, k, ts):
    """Pier 55 (1902): Argosy Cruises. Red siding with cream trim (photos: Joe Mabel 2009, 2016),
    an arched window in the east gable, 'PIER 55' in the apex, and the short hipped-roof tower on
    the south side of the central roof two thirds of the way from the east (LPB 532), sized from
    the lidar. The Argosy ticket office stands on the pier's north apron."""
    ids = ["166910704", "234810726"]
    foot = main_poly(b[b.osm_way_id == "166910704"].geometry.iloc[0])
    m, sh, P = build_shed("pier55", b, piers["812606"], foot, k, ts, dict(lam=0.6, t_range=(-20, 25)))
    red, cream, roof = (172, 62, 58), (222, 204, 160), (104, 88, 80)
    shed_body(m, sh, [(0.5, cream), (99, red)], roof, cream, (182, 206, 214), cream)
    m.paint += long_windows(m, sh, "S", [(4.4, 5.8, 1.4, 2.6), (0.9, 2.4, 1.6, 3.0)], GLASS, cream)
    m.paint += long_windows(m, sh, "N", [(4.4, 5.8, 1.4, 2.6)], GLASS, cream)
    pl, L, xr, _ = end_plane(m, sh, "E")
    hg = gable_h(sh, pl, xr)
    m.paint += pl.decal(arch_shape(xr - 2.0, xr + 2.0, 4.6, 8.6).buffer(0.25, join_style="mitre"), 0.03, cream)
    m.paint += pl.decal(arch_shape(xr - 2.0, xr + 2.0, 4.6, 8.6), 0.05, GLASS)
    for xc in (xr - 9.5, xr - 4.5, xr + 4.5, xr + 9.5):
        m.paint += pl.decal(rect(xc - 2.0, 0.6, xc + 2.0, 3.6).buffer(0.2, join_style="mitre"), 0.03, cream)
        m.paint += pl.decal(rect(xc - 2.0, 0.6, xc + 2.0, 3.6), 0.05, GLASS)
    m.paint += pl.decal(rect(xr - 1.6, 0.0, xr + 1.6, 3.2), 0.05, (60, 50, 46))
    parts, _ = sign(pl, "PIER", xr, hg - 2.0, 0.45, (236, 238, 240), d0=0.06, depth=0.06)
    m.paint += parts
    parts, _ = sign(pl, "55", xr, hg - 3.6, 1.2, (44, 62, 150), d0=0.06)
    m.paint += parts
    t = Polygon([(549600.6, 5272578.6), (549606.6, 5272578.6), (549606.6, 5272585.4), (549600.6, 5272585.4)])
    m.paint += tower(m, sh, P, t, red, roof, (40, 46, 70), "PIER 55", (236, 238, 240))
    arg = main_poly(b[b.osm_way_id == "234810726"].geometry.iloc[0])
    za = lidar_box(P, arg.buffer(-1.0).bounds, 60) if P.mask(arg.buffer(-1.0)).any() else m.z0 + 4.5
    m.paint += prism(m, arg, za, (236, 236, 232), SNOW)
    for a, bb, al, o, L2 in wall_planes(m, arg, 8.0):
        if o @ np.array([0.0, 1.0]) > 0.6 or o @ np.array([1.0, 0.0]) > 0.6:
            ap = Plane(m, a, al, o, m.z0)
            m.paint += ap.decal(rect(0, za - m.z0 - 0.8, L2, za - m.z0), 0.03, (24, 52, 110))
            parts, _ = sign(ap, "ARGOSY", L2 / 2, za - m.z0 - 0.7, 0.55, (236, 238, 240), d0=0.04, depth=0.06,
                            width=L2 - 1.0)
            m.paint += parts
            m.paint += window_row(ap, L2, 0.8, 2.6, 1.6, 0.8, GLASS, None, 1.0)
    return m, ids, {"section_m": section_info(sh), "deck_m": round(m.z0, 2)}


def pier56(b, piers, k, ts):
    """Pier 56 (1900): Elliott's Oyster House. Pale yellow ground storey, sea-green upper walls,
    white trim, yellow monitor gables (photos: Joe Mabel 2014, Ron Clausen 2017). West gable: the
    glazed bay and balcony of the second floor, 'PIER 56' in the apex. The south side's glazed
    restaurant front under red awnings (OSM roof ways 396815282/3)."""
    ids = ["166910697", "396815282", "396815283"]
    foot = main_poly(b[b.osm_way_id == "166910697"].geometry.iloc[0])
    m, sh, P = build_shed("pier56", b, piers["812613"], foot, k, ts, dict(lam=0.6, t_range=(-40, 40)))
    yellow, green, white, roof = (232, 214, 142), (88, 160, 150), (238, 238, 230), (78, 80, 86)
    lower = sh.steps()[0][1] - m.z0 if sh.steps() else 99.0
    # the south apron's awnings (OSM roof ways, 2 m above the deck in the lidar) are the annex
    shed_body(m, sh, [(4.4, yellow), (lower, green), (99, yellow)], roof, white, GLASS, white, annex_rgb=(188, 40, 46))
    m.paint += long_windows(m, sh, "N", [(5.0, 6.5, 1.5, 2.5), (1.0, 3.0, 1.8, 2.2)], GLASS, white)
    m.paint += long_windows(m, sh, "S", [(5.0, 6.5, 1.5, 2.5), (0.6, 1.9, 2.2, 0.6)], GLASS, white)
    # east (Alaskan Way): takeout counters to the south, windows with transoms to the north
    pl, L, xr, _ = end_plane(m, sh, "E")
    for xc in (xr - 9.0, xr - 4.0):
        m.paint += pl.decal(rect(xc - 2.0, 0.0, xc + 2.0, 3.2), 0.05, (58, 52, 48))
    m.paint += window_row(Plane(m, pl.p0 + pl.a * (xr + 1.0), pl.a, pl.o, m.z0), 13.0, 0.8, 3.0, 1.4, 0.5, GLASS,
                          white, 0.5)
    m.paint += pl.decal(rect(xr - 2.4, 5.0, xr + 2.4, 7.0).buffer(0.2, join_style="mitre"), 0.03, white)
    m.paint += pl.decal(rect(xr - 2.4, 5.0, xr + 2.4, 7.0), 0.05, GLASS)
    # west: second-floor glazed bay with a balcony, PIER 56 in the apex
    pw, Lw, xw, _ = end_plane(m, sh, "W")
    hw = gable_h(sh, pw, xw)
    m.paint += pw.slab(rect(xw - 4.5, 4.6, xw + 4.5, 8.6), 0.0, 0.6, white)
    m.paint += pw.decal(rect(xw - 4.2, 4.9, xw + 4.2, 8.3), 0.62, GLASS)
    m.paint += pw.slab(rect(xw - 4.8, 4.3, xw + 4.8, 4.6), 0.0, 1.8, (60, 62, 66))
    m.paint += pw.slab(rect(xw - 4.8, 4.6, xw + 4.8, 5.6), 1.7, 1.8, (40, 42, 46))
    for xc in (xw - 9.0, xw + 9.0):
        m.paint += pw.decal(rect(xc - 0.8, 5.2, xc + 0.8, 6.6), 0.05, GLASS)
    parts, _ = sign(pw, "PIER 56", xw, hw - 3.0, 1.0, (24, 26, 30), d0=0.06)
    m.paint += parts
    return m, ids, {"section_m": section_info(sh), "deck_m": round(m.z0, 2)}


def clip_tv(foot, c, u, t0=-1e4, t1=1e4, v0=-1e4, v1=1e4):
    """Part of a footprint inside along-axis [t0, t1] and across [v0, v1] (relative to c)."""
    w = np.array([-u[1], u[0]])
    q = [c + u * t + w * v for t, v in ((t0, v0), (t1, v0), (t1, v1), (t0, v1))]
    return main_poly(foot.intersection(Polygon(q)).buffer(0))


def brackets(pl, x0, x1, h, rgb, pitch=1.6, size=0.45, d0=0.0):
    """A row of small cornice brackets under h along a wall plane."""
    out = []
    for x in np.arange(x0 + pitch / 2, x1, pitch):
        out += pl.slab(Polygon([(x - 0.12, h - size), (x + 0.12, h - size), (x + 0.12, h), (x - 0.12, h)]), d0, d0 + 0.45, rgb)
    return out


def pier57(b, piers, k, ts):
    """Pier 57 (1902): Miner's Landing. The 1902-1911 two-storey box on Alaskan Way with a flat
    roof and a bracketed cornice, 'MINERS LANDING' in gold serif letters across it, yellow awnings
    over the storefronts (photos: Chris Light 2023); behind it the shed (monitor roof, lidar) masked
    from the east by a curved false front (LPB 532). Barn-red siding. The Great Wheel (its own
    model) stands off the west end: the shed is cut back to 7 m east of the wheel's legs."""
    ids = ["166910699", "396606878"]      # 396606878: the wheel's lidar footprint, extruded 53 m tall in the tiles
    raw = main_poly(b[(b.osm_way_id == "166910699")].geometry.iloc[0])
    u = axis_of(raw)
    c = np.asarray(raw.centroid.coords[0])
    t_box, v_south = 44.0, -15.2
    main = clip_tv(raw, c, u, t0=-48.0, t1=t_box, v0=v_south)
    m, sh, P = build_shed("pier57", b, piers["812609"], main, k, ts,
                          dict(lam=0.6, t_range=(-40, 30), c=c, u=u, v_clip=(v_south + 0.6, 30)), centre=c)
    red, gold, dark, yellow = (138, 46, 40), (220, 182, 84), (70, 30, 28), (234, 198, 48)
    roof = (84, 70, 66)
    shed_body(m, sh, [(0.5, dark), (99, red)], roof, (226, 220, 206), GLASS, (226, 220, 206))
    m.paint += long_windows(m, sh, "N", [(4.4, 5.6, 1.1, 0.5)], GLASS, (226, 220, 206))
    # the low south addition (storefronts) and the east box, both flat, heights from the lidar
    south = clip_tv(raw, c, u, t0=-48.0, t1=1e4, v1=v_south)
    zs = float(np.percentile(P.dsm[P.mask(south.buffer(-0.8))], 60))
    m.paint += prism(m, south, zs, red, SNOW)
    boxp = clip_tv(raw, c, u, t0=t_box, v0=v_south)
    zb = float(np.percentile(P.dsm[P.mask(boxp.buffer(-1.0))], 70))
    m.paint += prism(m, boxp, zb, red, SNOW)
    # false front with a curved top on the shed's east end, behind the box
    w = sh.w
    v_lo, v_hi = v_south + 0.6, max(v for v, _ in sh.prof)
    zr = max(z for _, z in sh.prof)
    ff = Plane(m, c + u * t_box + w * v_lo, w, u, m.z0)
    span = v_hi - v_lo
    he = sh.prof[-1][1] - m.z0
    arc = [(x, he + (zr + 0.6 - m.z0 - he) * math.sin(math.pi * x / span)) for x in np.linspace(0, span, 13)]
    gab = [(v - v_lo, z - m.z0 + 0.4) for v, z in sh.prof if v_lo <= v <= v_hi]
    front = Polygon([(0, 0)] + arc + [(span, 0)]).union(Polygon([(0, 0)] + gab + [(span, 0)]).buffer(0)).buffer(0)
    m.paint += ff.slab(front, -0.2, 0.25, red)
    # east facade of the box: cornice, windows, awnings, the lettering
    ea = [e for e in edges(boxp, u)["E"]]
    a, bb, al, o, L = max(ea, key=lambda e: e[4])
    pl = Plane(m, a, al, o, m.z0)
    h = zb - m.z0
    m.paint += pl.slab(rect(-0.3, h - 0.9, L + 0.3, h + 0.5), 0.0, 0.5, dark)
    m.paint += brackets(pl, 0.0, L, h - 0.9, dark)
    m.paint += window_row(Plane(m, a + al * 0.0, al, o, m.z0), L, 4.6, 6.2, 1.2, 1.6, GLASS, dark, 1.5)
    m.paint += pl.slab(Polygon([(1.0, 3.2), (L - 1.0, 3.2), (L - 1.0, 3.5), (1.0, 3.5)]), 0.0, 1.6, yellow)
    m.paint += pl.decal(rect(1.5, 0.4, L - 1.5, 3.0), 0.04, (52, 50, 54))
    parts, _ = sign(pl, "MINERS LANDING", L / 2, h - 2.4, 1.25, gold, family=SERIF, d0=0.04, depth=0.08, width=L - 4)
    m.paint += parts
    # the north side: PIER 57 on the box, red awning-free walls
    na = edges(boxp, u)["N"]
    if na:
        a2, b2, al2, o2, L2 = max(na, key=lambda e: e[4])
        p2 = Plane(m, a2, al2, o2, m.z0)
        parts, _ = sign(p2, "PIER 57", L2 / 2, h - 2.2, 1.1, gold, family=SERIF, d0=0.04, depth=0.08, width=L2 - 2)
        m.paint += parts
        m.paint += window_row(p2, L2, 4.6, 6.0, 1.2, 1.4, GLASS, dark, 1.0)
    return m, ids, {"section_m": section_info(sh), "deck_m": round(m.z0, 2), "east_box_top_m": round(zb, 2),
                    "west_end_cut_m_from_wheel": 7.0}


def osm_poly(osm_id=None, way=None):
    col, val = ("osm_id", osm_id) if osm_id else ("osm_way_id", way)
    g = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["osm_id", "osm_way_id"],
                      where=f"{col} = '{val}'").to_crs(CRS)
    return g.geometry.iloc[0]


def lidar_outline(P, zone, z_min, simplify=1.0, min_area=200.0, close=1.0):
    """Largest lidar region above z_min inside zone, as a simplified polygon with squared-off stairs."""
    m = ndimage.binary_opening((P.dsm > z_min) & P.mask(zone), iterations=2)
    p = max(P.polygons(m, simplify=simplify, min_area=min_area), key=lambda q: q.area)
    p = p.buffer(close, join_style="mitre").buffer(-close, join_style="mitre").simplify(0.6)
    return main_poly(p.intersection(zone).buffer(0))


def false_front(L, h_eave, h_top, steps=((0.18, 0.9), (0.3, 1.7)), seg=12):
    """A stepped parapet with a raised curved centre, as a 2D (x, h) polygon across an end wall of
    length L: shoulders at the eave, steps up (fraction of L in from each end, rise), an arc to h_top."""
    right, prev = [(L, 0.0), (L, h_eave)], 0.0
    for f, r in steps:
        right += [(L * (1 - f), h_eave + prev), (L * (1 - f), h_eave + r)]
        prev = r
    x0, x1 = L * steps[-1][0], L * (1 - steps[-1][0])
    cx, rx = (x0 + x1) / 2, (x1 - x0) / 2
    arc = [(cx + rx * math.cos(t), h_eave + prev + (h_top - h_eave - prev) * math.sin(t))
           for t in np.linspace(0, math.pi, seg)][1:-1]
    left = [(L - x, h) for x, h in reversed(right)]
    return Polygon(right + arc + left).buffer(0)


def aquarium_pier59(b, piers, k, ts):
    """Seattle Aquarium (opened 1977) in the Pier 59 shed (1905): no OSM building outline, so the
    shed is the lidar outline on the pier and its section is fitted like the other sheds. Slate
    siding, white windows, lime trim (photo: Cody Logan 2018). East end: the stepped parapet with
    its raised curved centre, crown moulding on brackets and six pairs of second-floor windows
    (LPB 532); the SEATTLE AQUARIUM sign over the entrance; the south deck at the second level."""
    pier = piers["812612"]
    z0 = deck_height(pier, b)
    P0 = Patch(pier.bounds, pad=10)
    foot = lidar_outline(P0, pier.buffer(0.5), z0 + 3.0)
    m, sh, P = build_shed("aquarium_pier59", b, pier, foot, k, ts, dict(lam=0.6, t_range=(-40, 40), v_clip=(-20, 12.6)))
    slate, white, lime, roof = (64, 76, 80), (236, 238, 236), (172, 204, 70), (72, 76, 82)
    shed_body(m, sh, [(0.5, (90, 96, 98)), (99, slate)], roof, lime, GLASS, white)
    m.paint += long_windows(m, sh, "S", [(4.6, 6.2, 1.4, 0.4), (0.4, 2.8, 1.6, 0.4)], GLASS, white, margin=6.0)
    m.paint += long_windows(m, sh, "N", [(4.6, 6.2, 1.4, 0.8)], GLASS, white, margin=6.0)
    pl, L, xr, _ = end_plane(m, sh, "E")
    he = min(sh.prof[0][1], sh.prof[-1][1]) - m.z0
    htop = max(z for _, z in sh.prof) - m.z0 + 0.9
    m.paint += pl.slab(false_front(L, he, htop), -0.3, 0.35, slate)
    m.paint += pl.slab(rect(-0.2, he - 0.5, L + 0.2, he), 0.35, 0.75, white)
    m.paint += brackets(pl, 0.5, L - 0.5, he - 0.5, white, pitch=1.4, d0=0.35)
    m.paint += pl.decal(Polygon([(xr + 1.1 * math.cos(t), htop - 3.0 + 1.1 * math.sin(t)) for t in np.linspace(0, math.pi, 9)]),
                        0.38, (40, 44, 48))
    for i in range(6):
        xc = xr + (i - 2.5) * 3.4
        m.paint += window_row(Plane(m, pl.p0 + pl.a * (xc - 1.3), pl.a, pl.o, m.z0), 2.6, 4.8, 6.4, 1.0, 0.4, GLASS,
                              white, 0.0, d=0.4)
    for xc in (xr - 7.0, xr, xr + 7.0):
        m.paint += pl.decal(rect(xc - 2.0, 0.0, xc + 2.0, 3.4), 0.38, GLASS)
    # south side: the entrance portal and its sign, the second-floor deck
    (a, bb, al, o, Ls) = max(edges(sh.foot, sh.u)["S"], key=lambda e: e[4])
    if al @ sh.u > 0:
        a, bb, al = bb, a, -al                         # run from the east end westwards
    sp = Plane(m, a, al, o, m.z0)
    m.paint += sp.slab(rect(1.0, 0.0, 13.0, 4.2), 0.0, 1.2, (44, 50, 54))
    m.paint += sp.decal(rect(3.0, 0.0, 9.0, 2.6), 1.22, GLASS)
    parts, _ = sign(sp, "SEATTLE AQUARIUM", 7.0, 3.0, 0.6, white, d0=1.2, depth=0.08, width=11.0)
    m.paint += parts
    m.paint += sp.slab(rect(16.0, 3.9, 46.0, 4.3), 0.0, 3.6, (120, 118, 112))
    m.paint += sp.slab(rect(16.0, 4.3, 46.0, 5.3), 3.45, 3.6, (90, 84, 76))
    return m, [], {"section_m": section_info(sh), "deck_m": round(m.z0, 2), "outline": "lidar (no OSM building)",
                   "outline_area_m2": round(foot.area)}


def aquarium_pier60(b, piers, k, ts):
    """The Aquarium's Pier 60 exhibits (the 1970s addition north of the shed, round pools): the lidar surface on the
    Pier 60 deck, whose slab stands 2.3 m above Pier 59's (50_export_engine.piers measures it there)."""
    pier = piers["15610966"]
    z0 = deck_height(pier, b)
    aq = osm_poly(osm_id="16051213")
    p59 = piers["812612"]
    zone = aq.difference(p59.buffer(0.3)).intersection(pier.buffer(3.0)).buffer(0)
    P = Patch(zone.bounds, pad=10)
    foot = lidar_outline(P, zone, z0 + 1.5, min_area=60.0)
    m = Model("aquarium_pier60", z0, float(np.percentile(P.dsm[P.mask(foot)], 99)), k, ts, foot.centroid.coords[0])
    m.on_deck(pier)
    m.paint += lidar_massing(m, P, foot, (204, 202, 194), (150, 156, 160), cell=1.5)
    used = "lidar surface, 1.5 m cells"
    for a, bb, al, o, L in wall_planes(m, foot, 6.0):
        pl = Plane(m, a, al, o, m.z0)
        m.paint += pl.decal(rect(0, 1.6, L, 1.9), 0.03, (172, 204, 70))
    return m, [], {"deck_m": round(m.z0, 2), "terraces_m": used, "outline": "lidar (no OSM building)"}


def rgba(rgb, a):
    return (*rgb[:3], a)


def terrace_model(m, P, foot, wall, roof, facade_alpha=None, **kw):
    """Terraces of one footprint into m (on the facade shader when facade_alpha is given)."""
    w = rgba(wall, facade_alpha) if facade_alpha is not None else wall
    r = rgba(roof, 255) if facade_alpha is not None else roof
    parts, used = terraces(m, P, foot, w, r, **kw)
    (m.facade if facade_alpha is not None else m.paint).extend(parts)
    return used


def pier66(b, piers, k, ts):
    """Pier 66, the Bell Street Pier (rebuilt 1996): Bell Street Cruise Terminal, Bell Harbor
    International Conference Center with the public rooftop plaza on its east roof, the marina
    office and the pier-head building (OSM 223926972). Lidar terraces; glass and concrete walls on
    the city's facade shader."""
    ids = ["520369342", "234436233", "234436232", "935295043", "223926972"]
    pier = piers["812611"]
    z0 = deck_height(pier, b)
    feet = {i: main_poly(b[(b.osm_way_id == i) & ~b.is_part].geometry.iloc[0]) for i in ids if i != "935295043"}
    zone = unary_union(list(feet.values()))
    P = Patch(zone.bounds, pad=10)
    top = float(np.percentile(P.dsm[P.mask(zone)], 99))
    m = Model("pier66", z0, top, k, ts, zone.centroid.coords[0])
    m.on_deck(pier)
    info = {"deck_m": round(z0, 2)}
    # the cruise terminal's roof is a row of parallel ridges: a fitted section like the sheds
    sh, _ = fit_shed(None, P, feet["520369342"], lam=0.4)
    sh.m = m
    m.paint += sh.roof(roof_paint((178, 180, 182)))
    m.facade += sh.walls([(99, (196, 198, 196, 255))])
    info["cruise_terminal_section_m"] = section_info(sh)
    # the conference centre's pitched wings and flat blocks: the lidar surface itself
    m.facade += lidar_massing(m, P, feet["234436233"], (198, 200, 202, 128), (186, 188, 190, 255), cell=1.5)
    info["bell_harbor_tower"] = bell_harbor_66(m, P, feet["234436233"])
    info["marina_office_terraces_m"] = terrace_model(m, P, feet["234436232"], (214, 210, 198), (150, 60, 50), 128)
    info["pier_head_terraces_m"] = terrace_model(m, P, feet["223926972"], (190, 176, 150), (170, 160, 150), 128)
    for fid, text, side in (("520369342", "BELL STREET CRUISE TERMINAL", "N"),):
        f = feet[fid]
        es = edges(f, axis_of(f), 8.0)[side]
        if es:
            a, bb, al, o, L = max(es, key=lambda e: e[4])
            zt = float(np.percentile(P.dsm[P.mask(f.buffer(-1))], 60)) - z0
            pl = Plane(m, a, al, o, z0)
            parts, _ = sign(pl, text, L / 2, zt - 1.6, 0.9, (30, 60, 110), d0=0.05, depth=0.1, width=L - 4)
            m.paint += parts
    return m, ids, info


def bell_harbor_66(m, P, foot):
    """The grey stair tower at the head of the grand staircase with the red '66' near its top
    (photo: Joe Mabel 2025): the highest lidar cluster in the conference centre's east half."""
    c = np.asarray(foot.centroid.coords[0])
    east = foot.intersection(box(c[0], foot.bounds[1], foot.bounds[2], foot.bounds[3]))
    mk = P.mask(east)
    Z = np.where(mk, P.dsm, -99.0)
    i, j = np.unravel_index(np.argmax(Z), Z.shape)
    E, N = P.centres()
    pe, pn, zt = float(E[i, j]), float(N[i, j]), float(Z[i, j])
    t = box(pe - 3.0, pn - 3.0, pe + 3.0, pn + 3.0)
    m.paint += prism(m, t, zt, (176, 178, 180), (150, 152, 154))
    for a, bb, al, o, L in wall_planes(m, t, 2.0):
        if o @ np.array([1.0, 0.0]) > 0.6 or o @ np.array([0.0, -1.0]) > 0.6:
            parts, _ = sign(Plane(m, a, al, o, m.z0), "66", L / 2, zt - m.z0 - 2.6, 1.8, (204, 30, 40), d0=0.04,
                            depth=0.15, width=L - 1.0)
            m.paint += parts
    return {"top_m": round(zt, 2), "at_en": [round(pe, 1), round(pn, 1)]}


def edgewater(b, piers, k, ts):
    """The Edgewater (1962, John Graham & Co., four storeys) on Pier 67: lidar terraces of the OSM
    relation outline, pale grey siding and brown eaves (photo: Joe Mabel 2008), punched windows on the
    facade shader, the red EDGEWATER on the north wall (HistoryLink: 'left featureless except for a sign')."""
    pier = piers["3156099"]
    z0 = deck_height(pier, b)
    sel = (b["name"] == "The Edgewater Hotel") & b.osm_way_id.isna()
    foot = main_poly(b[sel].geometry.iloc[0])
    P = Patch(foot.bounds, pad=10)
    m = Model("edgewater", z0, float(np.percentile(P.dsm[P.mask(foot)], 95)), k, ts, foot.centroid.coords[0])
    m.on_deck(pier)
    info = {"deck_m": round(z0, 2)}
    info["terraces_m"] = terrace_model(m, P, foot, (196, 192, 182), (120, 96, 72), 128)
    es = edges(foot, axis_of(foot), 8.0)["N"]
    a, bb, al, o, L = max(es, key=lambda e: e[4])
    zt = float(np.percentile(P.dsm[P.mask(foot.buffer(-1))], 90)) - z0
    parts, _ = sign(Plane(m, a, al, o, z0), "EDGEWATER", L * 0.75, zt - 2.6, 1.4, (190, 40, 40), family=SERIF,
                    d0=0.05, depth=0.12, width=L * 0.4)
    m.paint += parts
    return m, sel.to_numpy(), dict(info, dropped_relation="3156102 (The Edgewater Hotel, matched by name)")


def port_hq(b, piers, k, ts):
    """Port of Seattle headquarters on Pier 69 (converted 1993 inside the American Can Co. shell,
    Hewitt-Isley): the long white building; its several parallel ridges are the lidar section,
    extruded along the pier."""
    ids = ["166911088"]
    foot = main_poly(b[b.osm_way_id == "166911088"].geometry.iloc[0])
    pier = piers["3156100"]
    z0 = deck_height(pier, b)
    P = Patch(foot.bounds, pad=12)
    u, c = axis_of(foot), np.asarray(foot.centroid.coords[0])
    m = Model("port_hq", z0, float(np.percentile(P.dsm[P.mask(foot)], 99)), k, ts, c)
    m.on_deck(pier)
    white, roof, green = (228, 230, 230), (52, 100, 168), (48, 108, 80)
    secs = []
    # three sections along the pier (lidar): the lower west end, the sawtooth of five monopitch
    # bays glazed on their steps, the low east end. White metal panels over a green base, blue
    # standing-seam roof (photo: Chris Light 2024).
    for t0, t1 in ((-200.0, -16.5), (-16.5, 83.5), (83.5, 200.0)):
        part = clip_tv(foot, c, u, t0=t0, t1=t1)
        sh, _ = fit_shed(None, P, part, lam=0.5, c=c, u=u)
        sh.m = m
        m.paint += sh.roof(roof_paint(roof))
        m.facade += sh.walls([(4.2, rgba(green, 0)), (99, rgba(white, 128))])
        m.paint += sh.clerestories((224, 226, 226), (60, 120, 124), pane=2.2, mull=0.3)
        secs.append(section_info(sh))
        if t1 > 100:
            pl, L, xr, _ = end_plane(m, sh, "E")
            parts, _ = sign(pl, "PORT OF SEATTLE", L / 2, 2.6, 0.8, (240, 242, 240), d0=0.05, width=L - 6)
            m.paint += parts
    return m, ids, {"sections_m": secs, "deck_m": round(m.z0, 2)}


def pier70(b, piers, k, ts):
    """Pier 70 (1902; rebuilt after the 1916 fire; retail 1970, renovated 1995): the monitor-roofed
    shed from the lidar, ochre siding with white trim (photo: Joe Mabel, 'Port of Seattle HQ at Pier 69
    from Elliott Bay 01'), 'PIER 70' on the street gable."""
    ids = ["166911084"]
    foot = main_poly(b[b.osm_way_id == "166911084"].geometry.iloc[0])
    m, sh, P = build_shed("pier70", b, piers["3156101"], foot, k, ts, dict(lam=0.6, t_range=(-80, 80)))
    ochre, white, roof = (212, 168, 86), (238, 236, 228), (90, 92, 96)
    shed_body(m, sh, [(0.5, (110, 90, 60)), (99, ochre)], roof, white, GLASS, white)
    m.paint += long_windows(m, sh, "N", [(4.4, 5.8, 1.4, 2.0), (0.8, 2.8, 2.2, 1.2)], GLASS, white)
    m.paint += long_windows(m, sh, "S", [(4.4, 5.8, 1.4, 2.0), (0.8, 2.8, 2.2, 1.2)], GLASS, white)
    # street front: a false front with a curved raised centre over the gable, 'PIER' over a big '70'
    # (photo: Joe Mabel 2008, when it was painted red; the 2014 view from the bay shows ochre)
    pl, L, xr, _ = end_plane(m, sh, "E")
    he = min(sh.prof[0][1], sh.prof[-1][1]) - m.z0
    htop = max(z for _, z in sh.prof) - m.z0 + 1.5
    m.paint += pl.slab(false_front(L, he + 0.6, htop, steps=((0.12, 1.2),), seg=14), -0.3, 0.35, ochre)
    m.paint += pl.slab(rect(-0.2, 3.6, L + 0.2, 4.0), 0.35, 1.6, white)
    parts, _ = sign(pl, "70", xr, htop - 4.4, 2.4, white, d0=0.36, depth=0.12)
    m.paint += parts
    parts, _ = sign(pl, "PIER", xr, htop - 1.6, 0.7, white, d0=0.36, depth=0.1)
    m.paint += parts
    return m, ids, {"section_m": section_info(sh), "deck_m": round(m.z0, 2)}


def lidar_massing(m, P, foot, wall, roof, cell=1.5, open_w=3):
    """A building as the lidar sees it (lidarkit.massing): the opened lidar surface over the
    footprint on cells, snow where flatter than ROOF_SNOW_DEG, walls from under the deck."""
    from lidarkit import Band, massing
    snow = (*SNOW, 255) if len(roof) == 4 else SNOW

    def colour(e, n, z, slope):
        return np.where((slope < ROOF_SNOW_DEG)[:, None], np.array(snow, float), np.array(roof, float))
    m.feet.append(foot)
    return massing(P, foot, lambda e, n, z: m.y(z), m.ybot, colour, Band(wall), cell=cell, open_w=open_w)


# ------------------------------------------------------------ Colman Dock ----

COLMAN_DOCK = box(549705, 5272232, 549850, 5272330)       # vehicle holding lanes (DEM ground, for the deck height)
WSF_TERMINAL = "Washington State Ferries Terminal"


# Colman Dock palette (photos: Joe Mabel, Aug and Dec 2023): dark grey upper storeys over a glass
# ground storey, white fin screens, orange accent panels, thin dark roof fascias over pale soffits.
WSF = {"glass": (70, 96, 110), "upper": (68, 72, 78), "fin": (234, 234, 230), "orange": (222, 138, 40),
       "fascia": (58, 62, 68), "soffit": (214, 206, 190)}


def wsf_box(m, core, z0, h_top, h_floor, screens=()):
    """A WSF two-storey box: glazed ground storey (curtain wall shader) to h_floor, dark upper storey,
    white vertical fins over the middle of the faces facing `screens` (plan directions), orange panels at their ends, a
    dark canopy band over the ground storey. Heights in true metres above z0."""
    m.facade += prism(m, core, z0 + h_floor, (*WSF["glass"], 255), (*SNOW, 255))
    m.facade += prism(m, core, z0 + h_top, (*WSF["upper"], 255), (*SNOW, 255), z0=z0 + h_floor)
    for a, bb, al, o, L in wall_planes(m, core, 6.0):
        pl = Plane(m, a, al, o, z0)
        m.paint += pl.slab(rect(0.0, h_floor - 0.6, L, h_floor), 0.0, 1.2, WSF["fascia"])
        if any(o @ np.asarray(d, float) > 0.6 for d in screens) and L > 10:
            if True:
                x0, x1 = L * 0.2, L * 0.8
                for x in np.arange(x0, x1, 1.1):
                    m.paint += pl.slab(rect(x - 0.18, h_floor + 0.4, x + 0.18, h_top - 1.5), 0.15, 0.7, WSF["fin"])
                for x in (x0 - 1.6, x1 + 0.4):
                    m.paint += pl.decal(rect(x, h_floor + 0.2, x + 1.2, h_top - 0.2), 0.05, WSF["orange"])


def colman_ground(P):
    m = P.mask(COLMAN_DOCK) & (P.dem > 0)
    return float(np.median(P.dem[m]))


WALKWAYS = ("389138749", "448857947", "1251063435")       # overhead loading to slips 3 and 2, walkway to Pier 50


def walkway(m, P, g, wall, roof, depth=3.4, pitch=10.0):
    """An elevated covered walkway from the lidar: the footprint's lidar roof (flat, median) over a
    box `depth` deep with a soffit, on columns down to the water or dock; cells standing 3 m above
    the walkway roof (stair and lift towers) are built full height from their lidar tops."""
    zr = float(np.median(P.dsm[P.mask(g.buffer(-0.5))]))
    out = []
    hi = ndimage.binary_opening((P.dsm > zr + 3.0) & P.mask(g), iterations=1)
    towers = [t.buffer(0.5, join_style="mitre") for t in P.polygons(hi, simplify=0.5, min_area=6.0)]
    for t in towers:
        out += prism(m, t, float(np.percentile(P.dsm[P.mask(t)], 70)), wall, roof)
    out += prism(m, g, zr, wall, roof, z0=zr - depth)
    out.append(flat_poly(m, g, zr - depth, (150, 156, 162), down=True))
    line = g.minimum_rotated_rectangle
    r = np.asarray(line.exterior.coords)[:4]
    e1, e2 = r[1] - r[0], r[2] - r[1]
    a, d = (r[0] + r[3]) / 2, e1 if np.linalg.norm(e1) > np.linalg.norm(e2) else e2
    if np.linalg.norm(e1) <= np.linalg.norm(e2):
        a = (r[0] + r[1]) / 2
    L = float(np.linalg.norm(d))
    for t in np.arange(pitch / 2, L, pitch):
        p = a + d / L * t
        if g.buffer(-0.3).contains(shapely.Point(*p)):
            V, F = beam([gx(p[0]), m.ybot, gz(p[1])], [gx(p[0]), float(m.y(zr - depth)), gz(p[1])], 0.7)
            out.append((V, F, colours((120, 124, 128), len(V))))
    return out


def colman_dock(b, piers, k, ts):
    """Colman Dock (Pier 52) as the 2021 lidar shows it. The terminal building (OSM relation
    20128247; first third opened Sept 2019, the rest Nov 2022, WSDOT/NBBJ) already stands at its
    full outline under a flat roof 13 m over the dock, with construction stock on top: the roof is
    the lidar's median plane, its deep overhangs over a glass box set 3 m in (Architectural Record:
    glass-and-steel volumes, phenolic soffits 'extending out into generous overhangs'). Also from the
    lidar: the overhead loading walkways to slips 2 and 3, the covered walkway south to the King
    County passenger-only ferry terminal (2019), that terminal, the toll-plaza canopies, the
    Pier 50 float shelters. The slips over the water stay clear for the docked ferry (ships.py)."""
    zone = box(549590, 5272110, 549850, 5272380)
    P = Patch(zone.bounds, pad=10)
    z0 = colman_ground(P)
    sel = (b["name"] == WSF_TERMINAL) & b.osm_way_id.isna()
    term = main_poly(b[sel].geometry.iloc[0])
    zr = float(np.median(P.dsm[P.mask(term.buffer(-2.0))]))
    m = Model("colman_dock", z0, zr, k, ts, term.centroid.coords[0])
    ids = ["389138749", "448857947", "1251063435", "226321140", "51817337", "389138750", "1334470270", "1334470271"]
    glass = WSF["glass"]
    # terminal: roof slab over the lidar outline, the box 3 m in, dressed like the 2023 buildings
    m.paint += prism(m, term, zr, WSF["fascia"], SNOW, z0=zr - 1.0)
    m.paint.append(flat_poly(m, term, zr - 1.0, WSF["soffit"], down=True))
    core = term.buffer(-3.0, join_style="mitre")
    wsf_box(m, core, z0, zr - z0 - 1.0, 6.0, screens=((0, -1), (1, 0), (-1, 0)))
    for a, bb, al, o, L in wall_planes(m, core, 20.0):
        if o @ np.array([0.0, -1.0]) > 0.7:
            parts, _ = sign(Plane(m, a, al, o, z0), "SEATTLE FERRY TERMINAL", L / 2, zr - z0 - 2.3, 0.8, (244, 244, 240),
                            d0=0.05, depth=0.1, width=L * 0.55)
            m.paint += parts
    # the lidar-shaped walkways, slips' overhead loading, the passenger-only terminal, toll canopies
    info = {"ground_m": round(z0, 2), "terminal_roof_m": round(zr, 2), "terminal_outline_m2": round(term.area)}
    for i, wall, roof in (("389138749", (176, 182, 188), (150, 156, 162)), ("448857947", (176, 182, 188), (150, 156, 162)),
                          ("1251063435", (186, 192, 198), (160, 166, 172)), ("226321140", (196, 200, 200), (170, 176, 182)),
                          ("51817337", (200, 204, 206), (180, 184, 188)), ("389138750", (196, 196, 190), (170, 170, 166)),
                          ("1334470270", (200, 204, 206), (180, 184, 188)), ("1334470271", (200, 204, 206), (180, 184, 188))):
        g = main_poly(b[b.osm_way_id == i].geometry.iloc[0])
        if i in WALKWAYS:
            m.paint += walkway(m, P, g, wall, roof)
        else:
            m.paint += lidar_massing(m, P, g, wall, roof, cell=1.0)
    # glazing bands along the covered walkways
    for i in ("389138749", "448857947", "1251063435"):
        g = main_poly(b[b.osm_way_id == i].geometry.iloc[0])
        h = float(np.percentile(P.dsm[P.mask(g.buffer(-0.5))], 50)) - z0
        for a, bb, al, o, L in wall_planes(m, g, 8.0):
            m.paint += Plane(m, a, al, o, z0).decal(rect(0.5, h - 2.6, L - 0.5, h - 0.6), 0.04, glass)
    paint = [[[150, 156, 166], [[[round(x, 1), round(y, 1)] for x, y in COLMAN_DOCK.exterior.coords]]]]
    return m, rows(b, ids) | sel.to_numpy(), dict(info, ground_paint=paint, dropped_relation="20128247 (WSF terminal, matched by name)")


def colman_2023(b, piers, k, ts):
    """Colman Dock's parts built after the 2021 lidar: the entry building on Alaskan Way at Marion
    Street (OSM 1154870285, two levels, opened 3 Aug 2023), the elevated plaza between it and the
    terminal under its aluminium canopy (OSM 1251064470, layer 3) and the ticket booth on it
    (1228550565). Glass and steel; the entry pavilion's vertical steel fins with lantern-like lights
    (Architectural Record); yellow wayfinding portals. Heights are estimates: plaza at the terminal's
    passenger floor (+6 m), canopy at +11 m, entry building 2 levels to +10.5 m (photos: Joe Mabel
    Aug and Dec 2023: the canopy and the entry roof line up)."""
    zone = box(549590, 5272110, 549850, 5272420)
    P = Patch(zone.bounds, pad=10)
    z0 = colman_ground(P)
    entry = main_poly(b[b.osm_way_id == "1154870285"].geometry.iloc[0])
    canopy = main_poly(b[b.osm_way_id == "1251064470"].geometry.iloc[0])
    booth = main_poly(b[b.osm_way_id == "1228550565"].geometry.iloc[0])
    h_plaza, h_canopy, h_entry = 6.0, 11.0, 10.5
    m = Model("colman_2023", z0, z0 + h_canopy, k, ts, canopy.centroid.coords[0])
    # entry building: thin flat roof overhanging a two-storey box, white fin screens, the sign on Alaskan Way
    m.paint += prism(m, entry, z0 + h_entry, WSF["fascia"], SNOW, z0=z0 + h_entry - 0.7)
    m.paint.append(flat_poly(m, entry, z0 + h_entry - 0.7, WSF["soffit"], down=True))
    core = entry.buffer(-1.5, join_style="mitre")
    wsf_box(m, core, z0, h_entry - 0.7, 5.0, screens=((1, 0), (0, -1)))
    for a, bb, al, o, L in wall_planes(m, core, 20.0):
        if o @ np.array([1.0, 0.0]) > 0.5:
            parts, _ = sign(Plane(m, a, al, o, z0), "SEATTLE FERRY TERMINAL", L / 2, h_entry - 2.0, 0.75, (244, 244, 240),
                            d0=0.05, depth=0.1, width=L * 0.55)
            m.paint += parts
    glass, steel = WSF["glass"], WSF["fascia"]
    # the elevated plaza (deck on columns) and its canopy on slender columns
    deck = canopy.union(booth).buffer(0)
    m.paint += prism(m, deck, z0 + h_plaza, (170, 174, 178), (176, 178, 180), z0=z0 + h_plaza - 1.0)
    m.paint.append(flat_poly(m, deck, z0 + h_plaza - 1.0, (150, 154, 158), down=True))
    m.paint += prism(m, canopy, z0 + h_canopy, (176, 182, 188), SNOW, z0=z0 + h_canopy - 0.6)
    m.paint.append(flat_poly(m, canopy, z0 + h_canopy - 0.6, (210, 212, 214), down=True))
    inner = canopy.buffer(-2.0)
    pts = [inner.exterior.interpolate(d) for d in np.arange(0, inner.exterior.length, 9.0)] if not inner.is_empty else []
    for p in pts:
        V, F = beam([gx(p.x), m.ybot, gz(p.y)], [gx(p.x), float(m.y(z0 + h_canopy - 0.6)), gz(p.y)], 0.45)
        m.paint.append((V, F, colours((70, 74, 80), len(V))))
    m.facade += prism(m, booth, z0 + h_plaza + 3.0, (*glass, 255), (*steel, 255), z0=z0 + h_plaza)
    info = {"ground_m": round(z0, 2), "plaza_m_above_dock": h_plaza, "canopy_m_above_dock": h_canopy,
            "entry_building_m_above_dock": h_entry, "entry_outline_m2": round(entry.area),
            "canopy_outline_m2": round(canopy.area)}
    return m, rows(b, ["1154870285", "1251064470", "1228550565"]), info


# ------------------------------------------------------------- Pier 58 ------

def pier58_jellyfish(b, piers, k, ts):
    """Waterfront Park's Pier 58 (rebuilt, reopened 25 July 2025; not in the 2021 lidar, when the
    old pier was being demolished): its defining structure, the 25 ft (7.6 m) jellyfish climbing
    frame with its slide (The Urbanist, 2025), placed on the OSM playground (way 1417461575). Bell
    and tentacles are estimates from the published height."""
    pier = piers["1155067802"]
    z0 = deck_height(pier, b)
    play = osm_poly(way="1417461575")
    c = np.asarray(play.centroid.coords[0])
    m = Model("pier58_jellyfish", z0, z0 + 7.6, k, ts, c)
    m.on_deck(pier)
    bell, rope, slide = (236, 120, 160), (250, 214, 90), (200, 206, 212)
    H, R = 7.6, 4.2
    rows = [(float(m.y(z0 + H - 2.6 + 2.6 * math.sin(a))), R * math.cos(a)) for a in np.linspace(0.0, math.pi / 2 - 0.05, 7)]
    rows = [(float(m.y(z0 + H - 2.6)), R * 0.92)] + rows
    from meshkit import lathe
    V, F = lathe(c[0], c[1], rows, apex=float(m.y(z0 + H)), seg=24)
    m.paint.append((V, F, colours(bell, len(V))))
    V, F = lathe(c[0], c[1], [(float(m.y(z0 + H - 2.62)), R * 0.92), (float(m.y(z0 + H - 2.62)), 0.3)], seg=24)
    m.paint.append((V, F, colours((214, 96, 140), len(V))))
    for i in range(12):                                   # tentacles: climbing ropes from the bell rim to the deck
        a = 2 * math.pi * i / 12
        top = c + R * 0.85 * np.array([math.cos(a), math.sin(a)])
        foot = c + (R + 1.2) * np.array([math.cos(a + 0.25), math.sin(a + 0.25)])
        mid = (top + foot) / 2 + 0.6 * np.array([math.cos(a + 1.2), math.sin(a + 1.2)])
        pts = [(top, H - 2.6), (mid, (H - 2.6) / 2), (foot, 0.0)]
        for (p0, h0), (p1, h1) in zip(pts[:-1], pts[1:]):
            V, F = beam([gx(p0[0]), float(m.y(z0 + h0)), gz(p0[1])], [gx(p1[0]), float(m.y(z0 + h1)), gz(p1[1])], 0.25)
            m.paint.append((V, F, colours(rope, len(V))))
    s0 = c + np.array([R * 0.7, 0.0])
    s1 = c + np.array([R + 6.0, -2.0])
    V, F = beam([gx(s0[0]), float(m.y(z0 + 3.2)), gz(s0[1])], [gx(s1[0]), float(m.y(z0 + 0.4)), gz(s1[1])], 1.0, 0.25)
    m.paint.append((V, F, colours(slide, len(V))))
    return m, np.zeros(len(b), bool), {"height_m": H, "bell_radius_m": R, "deck_m": round(z0, 2),
                                       "playground_osm_way": "1417461575"}


# --------------------------------------------------------------- checks -----

# ---------------------------------------------------------------- entry ------

MODELS = [  # name, builder, lidar_check
    ("pier54", pier54, True), ("pier55", pier55, True), ("pier56", pier56, True), ("pier57", pier57, True),
    ("aquarium_pier59", aquarium_pier59, True), ("aquarium_pier60", aquarium_pier60, True),
    ("pier66", pier66, True), ("edgewater", edgewater, True), ("port_hq", port_hq, True), ("pier70", pier70, True),
    ("colman_dock", colman_dock, True), ("colman_2023", colman_2023, False), ("pier58_jellyfish", pier58_jellyfish, False),
]

NOT_IN_LIDAR = {
    "colman_2023": "built after the 2021 lidar: the entry building opened on 3 Aug 2023, the plaza and its canopy with it",
    "pier58_jellyfish": "Pier 58 was demolished in 2020-2021 and reopened on 25 Jul 2025, after the 2021 lidar",
}

SOURCES = {
    "common": [
        "King County 2021 lidar (data/out/dsm_1m.tif, dem_1m.tif): roof sections, heights, deck heights",
        "OpenStreetMap contributors (ODbL): building outlines, pier decks, aquarium polygon 16051213",
        "Seattle Landmarks Preservation Board, Report on Designation LPB 532, Central Waterfront Piers "
        "(Piers 54, 55, 56, 57, 59): https://www.seattle.gov/documents/departments/neighborhoods/historicpreservation/"
        "landmarks/relateddocuments/desrptcentral%20waterfront%20piers.pdf",
        "USGS NAIP 0.6 m imagery (imagery.nationalmap.gov), roof colours",
    ],
    "pier54": ["Photo: Joe Mabel, 'Seattle - Pier 54 - 01' (2009), CC BY-SA 3.0, https://commons.wikimedia.org/wiki/File:Seattle_-_Pier_54_-_01.jpg",
               "Photo: Joe Mabel, 'Seatttle - Ivar's Acres of Clams 01' (2021), CC BY-SA 4.0, https://commons.wikimedia.org/wiki/File:Seatttle_-_Ivar%27s_Acres_of_Clams_01.jpg",
               "Photo: Joe Mabel, 'Seatttle - Ivar's Fish Bar 01' (2021), CC BY-SA 4.0, https://commons.wikimedia.org/wiki/File:Seatttle_-_Ivar%27s_Fish_Bar_01.jpg",
               "Photo: Joe Mabel, 'Seattle - Ye Olde Curiosity Shop 2019-09', CC BY-SA 4.0, https://commons.wikimedia.org/wiki/File:Seattle_-_Ye_Olde_Curiosity_Shop_2019-09.jpg",
               "HistoryLink 22727 (Pier 54, built 1900): https://historylink.org/File/22727",
               "Mithun, Pier 54 renovation (2016): https://mithun.com/?p=13540"],
    "pier55": ["Photo: Joe Mabel, 'Seattle - Pier 55 - 01' (2009), CC BY-SA 3.0, https://commons.wikimedia.org/wiki/File:Seattle_-_Pier_55_-_01.jpg",
               "Photo: Joe Mabel, 'Seattle - Pier 55 from Pier 54 - 01', CC BY-SA 4.0, https://commons.wikimedia.org/wiki/File:Seattle_-_Pier_55_from_Pier_54_-_01.jpg",
               "HistoryLink 2475: https://historylink.org/File/2475"],
    "pier56": ["Photo: Joe Mabel, 'Seattle - Pier 56 from Elliott Bay 01/03', CC BY-SA 4.0, https://commons.wikimedia.org/wiki/File:Seattle_-_Pier_56_from_Elliott_Bay_01.jpg",
               "Photo: Ron Clausen, 'Seattle Pier 55, 56, 57' (2017), CC BY-SA 4.0, https://commons.wikimedia.org/wiki/File:Seattle_Pier_55,_56,_57.jpg"],
    "pier57": ["Photo: Chris Light, 'Miners Landing 8755' and '8773' (2023), CC BY-SA 4.0, https://commons.wikimedia.org/wiki/File:Miners_Landing_8755.jpg",
               "Photo: Kingofthedead, 'Miners Landing at Pier 57' (2016), CC BY-SA 4.0, https://commons.wikimedia.org/wiki/File:Miners_Landing_at_Pier_57.jpg",
               "HistoryLink 22753 (Pier 57, 1902; shed 400 x 140 ft): https://www.historylink.org/File/22753"],
    "aquarium_pier59": ["Photo: Cody Logan, 'Seattle Aquarium exterior, May 2018', CC BY-SA 4.0, https://commons.wikimedia.org/wiki/File:Seattle_Aquarium_exterior,_May_2018.jpg",
                        "HistoryLink 2203 (2006-07 renovation, restored east facade): https://historylink.org/File/2203",
                        "Wikipedia, Seattle Aquarium (opened 20 May 1977): https://en.wikipedia.org/wiki/Seattle_Aquarium"],
    "aquarium_pier60": ["Wikipedia, Seattle Aquarium: https://en.wikipedia.org/wiki/Seattle_Aquarium"],
    "pier66": ["Photo: Joe Mabel, 'Seattle - Bell Harbor International Conference Center, Pier 66 - 01' (2025), CC BY-SA 4.0, https://commons.wikimedia.org/wiki/File:Seattle_-_Bell_Harbor_International_Conference_Center,_Pier_66_-_01.jpg",
               "Port of Seattle, Pier 66 grand staircase (1996, rooftop plaza): https://www.portseattle.org/projects/pier-66-grand-staircase-maintenance-and-repair-project",
               "HistoryLink 2479: https://historylink.org/File/2479"],
    "edgewater": ["Photo: Joe Mabel, 'Seattle - The Edgewater 01' (2008), CC BY-SA 3.0, https://commons.wikimedia.org/wiki/File:Seattle_-_The_Edgewater_01.jpg",
                  "Wikipedia, The Edgewater (1962, four storeys, John Graham & Co.): https://en.wikipedia.org/wiki/The_Edgewater_(Seattle)",
                  "HistoryLink 2480: https://historylink.org/file/2480"],
    "port_hq": ["Photo: Chris Light, 'Pier 69 (Port of Seattle) 3061' (2024), CC BY-SA 4.0, https://commons.wikimedia.org/wiki/File:Pier_69_(Port_of_Seattle)_3061.jpg",
                "Photo: Joe Mabel, 'Port of Seattle HQ at Pier 69 from Elliott Bay 01', CC BY-SA 4.0, https://commons.wikimedia.org/wiki/File:Port_of_Seattle_HQ_at_Pier_69_from_Elliott_Bay_01.jpg",
                "Seattle Times, 15 Mar 1993 (Hewitt-Isley conversion of the American Can Co. building): https://archive.seattletimes.com/archive/19930315/1690513/port-side----pier-69-project-a-beautiful-building-or-a-waste-of-space-and-money"],
    "pier70": ["HistoryLink 2480 (Pier 70, 1902; 1916 fire; 1970 and 1995 renovations): https://historylink.org/File/2480",
               "Photo: Joe Mabel, 'Port of Seattle HQ at Pier 69 from Elliott Bay 01', CC BY-SA 4.0, https://commons.wikimedia.org/wiki/File:Port_of_Seattle_HQ_at_Pier_69_from_Elliott_Bay_01.jpg"],
    "colman_dock": ["Wikipedia, Colman Dock (terminal phases: Sept 2019, Nov 2022; entry building 3 Aug 2023): https://en.wikipedia.org/wiki/Colman_Dock",
                    "Architectural Record, Colman Dock (NBBJ): https://www.architecturalrecord.com/articles/17634-seattles-evolving-downtown-waterfront-gets-a-new-and-improved-maritime-transit-hub-at-colman-dock",
                    "KPFF, Seattle Multimodal Terminal (overhead loading): https://www.kpff.com/?p=17725",
                    "CannonDesign, Colman Dock water taxi facility (2019): https://www.cannondesign.com/project/colman-dock-water-taxi-and-passenger-only-ferry-facility",
                    "Photo: Joe Mabel, 'New Seattle ferry terminal 2023 - 01', CC BY-SA 4.0, https://commons.wikimedia.org/wiki/File:New_Seattle_ferry_terminal_2023_-_01.jpg"],
    "colman_2023": ["Photo: Joe Mabel, 'New Seattle ferry terminal 2023 - 01' (Aug 2023), CC BY-SA 4.0, https://commons.wikimedia.org/wiki/File:New_Seattle_ferry_terminal_2023_-_01.jpg",
                    "Photo: Joe Mabel, 'Seattle - ferry terminal from Marion Street Pedestrian Bridge 01' (Dec 2023), CC BY-SA 4.0, https://commons.wikimedia.org/wiki/File:Seattle_-_ferry_terminal_from_Marion_Street_Pedestrian_Bridge_01.jpg",
                    "Architectural Record (glass-and-steel volumes, elevated plaza, aluminium canopy, fins): https://www.architecturalrecord.com/articles/17634-seattles-evolving-downtown-waterfront-gets-a-new-and-improved-maritime-transit-hub-at-colman-dock",
                    "WSDOT, Seattle Multimodal Terminal project: https://wsdot.wa.gov/construction-planning/search-projects/ferries-seattle-multimodal-terminal-colman-dock-project",
                    "OSM way 1154870285 (start_date 2023-08-03, building:levels 2), 1251064470 (roof, metal)"],
    "pier58_jellyfish": ["The Urbanist, 25 Jul 2025 ('a 25-foot-tall climbing structure intended to mimic a jellyfish'): https://www.theurbanist.org/2025/07/25/seattles-pier-58-reopens-as-final-piece-of-waterfront-park-puzzle",
                         "OSM way 1417461575 (leisure=playground), 1155067802 (Pier 58, start_date 2025-07-25)"],
}


def build(b, k, tower_scale, only=None, assets=ASSETS, winding=False):
    """The waterfront glbs; returns (rows to drop, manifest info, glb paths). See the module docstring."""
    piers = pier_polys()
    drop = np.zeros(len(b), bool)
    info, paths = {}, []
    for name, fn, checked in MODELS:
        if only is not None and name not in only:
            continue
        m, sel, mi = fn(b, piers, k, tower_scale)
        m.paint += m.skirt()
        sel = sel if isinstance(sel, np.ndarray) else rows(b, sel)
        drop |= sel
        f = assets / f"{name}.glb"
        export_glb(m.meshes(), f)
        paths.append(f"res://assets/{name}.glb")
        rec = {"glb": f"res://assets/{name}.glb", "lidar_check": checked, "faces": m.faces(),
               "dropped_rows": int(sel.sum()),
               "dropped_osm_ids": sorted({str(x) for x in b.osm_way_id[sel] if isinstance(x, str)}),
               "sources": SOURCES["common"] + SOURCES.get(name, [])}
        paint = mi.pop("ground_paint", None)
        if paint:
            rec["ground_paint"] = paint
        # lidar 'trees' on the decks and roofs (masts, poles, roof edges): no conifers grow on a pier
        zone = unary_union(([m.pier.buffer(1.0)] if m.pier is not None else []) + [f.buffer(1.0) for f in m.feet])
        rec["tree_drop"] = [[[round(x, 1), round(y, 1)] for x, y in p.exterior.coords]
                            for p in polys(zone.simplify(0.5)) if p.area > 4.0]
        if winding:
            rec["winding"] = winding_check(m)
        if checked:
            rec["scale"], rec["ground_plane"] = m.s, m.plane
        else:
            rec["why_not_in_lidar"] = NOT_IN_LIDAR[name]
            rec["ground_plane"] = m.plane
        rec["facts"] = mi
        info[name] = rec
    return drop, info, paths


def winding_check(m):
    """Winding test per mesh part (each prism, slab, wall run, roof): a ray cast 5 cm off every face
    along its normal must not meet the same part from behind. A face wound inward points into its own
    solid, so its ray hits the solid's far side with the hit face's normal along the ray. Parts are
    tested alone, so solids that overlap on purpose (terraces, walls under the deck) do not count.
    Returns faces tested, back hits and their share."""
    import open3d as o3d
    tested = back = 0
    for V, F, _ in m.paint + m.facade:
        V, F = np.asarray(V, np.float64), np.asarray(F)
        if len(F) < 2:
            continue
        n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
        ln = np.linalg.norm(n, axis=1)
        ok = ln > 1e-9
        if not ok.any():
            continue
        n, Fk = n[ok] / ln[ok, None], F[ok]
        sc = o3d.t.geometry.RaycastingScene()
        sc.add_triangles(o3d.core.Tensor(V.astype(np.float32)), o3d.core.Tensor(Fk.astype(np.uint32)))
        c = V[Fk].mean(1)
        r = sc.cast_rays(o3d.core.Tensor(np.hstack([c + n * 0.05, n]).astype(np.float32)))
        hit = np.isfinite(r["t_hit"].numpy())
        hn = r["primitive_normals"].numpy()
        back += int((hit & ((hn * n).sum(1) > 0.05)).sum())
        tested += len(Fk)
    return {"faces_tested": tested, "back_hits": back, "back_hit_pct": round(100.0 * back / max(tested, 1), 3)}
