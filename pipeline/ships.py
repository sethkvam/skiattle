"""The two vessels on the downtown waterfront: a Washington State Ferries Jumbo Mark II in
Colman Dock's south slip and Norwegian Bliss at Pier 66 (Bell Street Cruise Terminal).

wsf_ferry   The King County 2021 lidar caught a ferry in Colman Dock's south slip. Its
            own first returns over the water (the DEM there is seabed) give the heading
            (the hull's long edges), the midship (the mirror symmetry of the deck
            profile: the class is double-ended) and the height of every level. The DSM
            is a max of first returns within 1.4 m of each 1 m cell, so it reads every
            outline wider than it is: 144.5 x 31 m over the water (2 m on each side),
            about 0.75 m at steps between decks. Taking that off gives 140.4 x 27 m,
            the Jumbo Mark II class (460 ft 2 in x 90 ft; Seattle-Bainbridge's boats).
            The model is that class at its published size, its levels where the lidar
            has them: open car-deck ends, the car deck as a drive-through tunnel, the
            passenger cabin, three upper deckhouses, the central funnel, a pilothouse
            and radar mast at each end, rescue boats and liferaft canisters, and the
            WSF livery (white over a green stripe and a near-black hull, green
            pilothouse roofs, the funnel's green base, logo, louvres and black cap)
            and the vessel's name on the green stripe at each end, from photographs.
cruise_ship Norwegian Bliss sails 7-day Alaska round trips from Pier 66 every Saturday
            of the 2026 season (Port of Seattle preliminary schedule). It was not in the
            2021 lidar, so it is built from its published size (333.46 x 41.4 m, 8.7 m
            draft, 66 m air draft, 20 decks) and photographs of it at this berth: Wyland's
            whale hull art, nine balcony decks over the lifeboat recess, the forward
            face and bridge, the funnel, water slides, the go-kart deck and radomes. It
            lies starboard side to along Pier 66's west face, bow north-west, like the
            photographs, with a fender gap off the pier's OSM outline.

Heights. Below the adjacent dock's deck D (true NAVD88, from the lidar) a hull is
exaggerated like the ground and the piers, y = k z; above D it keeps its true size,
y = k D + (z - D), like the Great Wheel on its pier. The waterline sits on the Sound
(y = k MSL) and the car deck meets the slip. Both models report scale 1 and the ground
plane [e0, n0, 0, 0, D], which undoes that mapping for every upward face above D.

Frames: each ship is built in its own frame (x forward along `heading`, y to port, z true
NAVD88 metres) and turned into the Godot frame at the end. Every solid is closed and wound
counter-clockwise from outside; paint and lettering are single quads 4 cm proud of the
wall they sit on, facing out.
"""
import json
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
from shapely.geometry import Point, Polygon, box
from shapely.geometry.polygon import orient
from shapely.ops import unary_union

from config import CRS, ORIGIN_E, ORIGIN_N, OUT, PUGET_MSL, ROOT, WORK
from meshkit import export_glb, triangulate
from lidarkit import SNOW

ASSETS = ROOT / "game" / "assets"
NODATA = -9999.0


def msl():
    try:
        return json.loads((OUT / "water_levels.json").read_text())["Puget Sound (NOAA 9447130 MSL)"]["surface_m"]
    except (OSError, KeyError):
        return PUGET_MSL


# ---------------------------------------------------------------- mesh kit ---

def _unit(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


class Kit:
    """Triangles in a ship frame with one colour per face. `closed` marks the solids for
    the winding check (decals and rails' open faces are not solids)."""

    def __init__(self):
        self.V, self.C, self.solids, self.decals = [], [], [], []
        self.nf = 0

    def add(self, V, F, rgb, solid=True):
        """solid: True records a closed solid, False a decal, None a piece of a solid recorded by its caller."""
        V, F = np.asarray(V, float), np.asarray(F, int)
        if not len(F):
            return
        c = np.broadcast_to(np.asarray(rgb, float), (len(F), 3))
        self.V.append(V[F].reshape(-1, 3))
        self.C.append(np.repeat(c, 3, axis=0))
        if solid is not None:
            (self.solids if solid else self.decals).append((self.nf, self.nf + len(F)))
        self.nf += len(F)

    def convex(self, V, F, rgb):
        """A convex solid; faces are wound away from its centre."""
        V, F = np.asarray(V, float), np.asarray(F, int).copy()
        c = V.mean(0)
        n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
        flip = (n * (V[F].mean(1) - c)).sum(1) < 0
        F[flip] = F[flip][:, ::-1]
        self.add(V, F, rgb)

    def box(self, x0, x1, y0, y1, z0, z1, rgb, top=None):
        V = np.array([[x, y, z] for z in (z0, z1) for y in (y0, y1) for x in (x0, x1)], float)
        F = np.array([[0, 1, 3], [0, 3, 2], [4, 6, 7], [4, 7, 5], [0, 4, 5], [0, 5, 1],
                      [2, 3, 7], [2, 7, 6], [0, 2, 6], [0, 6, 4], [1, 5, 7], [1, 7, 3]])
        col = np.tile(np.asarray(rgb, float), (12, 1))
        if top is not None:
            col[2:4] = top
        self.convex(V, F, col)

    def beam(self, p0, p1, w, d=None, rgb=(200, 200, 200)):
        p0, p1 = np.asarray(p0, float), np.asarray(p1, float)
        a = _unit(p1 - p0)
        s = np.cross(a, [0, 0, 1.0]) if abs(a[2]) < 0.95 else np.array([1.0, 0, 0])
        s = _unit(s)
        u = np.cross(s, a)
        hw, hd = w / 2, (w if d is None else d) / 2
        ring = [s * hw + u * hd, -s * hw + u * hd, -s * hw - u * hd, s * hw - u * hd]
        V = np.array([p0 + r for r in ring] + [p1 + r for r in ring])
        F = []
        for i in range(4):
            j = (i + 1) % 4
            F += [[i, j, 4 + j], [i, 4 + j, 4 + i]]
        F += [[0, 2, 1], [0, 3, 2], [4, 5, 6], [4, 6, 7]]
        self.convex(V, F, rgb)

    def cyl(self, p0, p1, r0, r1=None, rgb=(200, 200, 200), seg=10):
        p0, p1 = np.asarray(p0, float), np.asarray(p1, float)
        r1 = r0 if r1 is None else r1
        a = _unit(p1 - p0)
        s = _unit(np.cross(a, [0, 0, 1.0]) if abs(a[2]) < 0.95 else np.cross(a, [1.0, 0, 0]))
        u = np.cross(a, s)
        t = np.linspace(0, 2 * math.pi, seg, endpoint=False)
        ring = np.outer(np.cos(t), s) + np.outer(np.sin(t), u)
        V = np.vstack([p0 + r0 * ring, p1 + r1 * ring, [p0, p1]])
        F = []
        for j in range(seg):
            k = (j + 1) % seg
            F += [[j, k, seg + k], [j, seg + k, seg + j], [2 * seg, k, j], [2 * seg + 1, seg + j, seg + k]]
        self.convex(V, F, rgb)

    def sphere(self, c, r, rgb, seg=12, rows=6):
        th = np.linspace(0, math.pi, rows + 1)[1:-1]
        ang = np.linspace(0, 2 * math.pi, seg, endpoint=False)
        V = [[0, 0, r]] + [[r * math.sin(t) * math.cos(a), r * math.sin(t) * math.sin(a), r * math.cos(t)]
                           for t in th for a in ang] + [[0, 0, -r]]
        V = np.array(V) + np.asarray(c, float)
        F = [[0, 1 + j, 1 + (j + 1) % seg] for j in range(seg)]
        for i in range(len(th) - 1):
            for j in range(seg):
                a, b = 1 + i * seg + j, 1 + i * seg + (j + 1) % seg
                F += [[a, b, b + seg], [a, b + seg, a + seg]]
        last = len(V) - 1
        F += [[last, 1 + (len(th) - 1) * seg + j, 1 + (len(th) - 1) * seg + (j + 1) % seg] for j in range(seg)]
        self.convex(V, F, rgb)

    def prism(self, poly, z0, z1, top, wall, bottom=None, cuts=()):
        """Polygon (x, y) extruded from z0 to z1, closed. wall: rgb, or f(zlo, zhi, mid_xy, normal_xy) -> rgb;
        the walls are split at the heights in `cuts`."""
        for p in getattr(poly, "geoms", [poly]):
            if p.is_empty or p.area < 1e-6 or not isinstance(p, Polygon):
                continue
            start = self.nf
            p = orient(p, sign=1.0)
            T = triangulate(p)
            a, b = T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]
            cw = a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0] < 0
            T[cw] = T[cw][:, ::-1]
            n = len(T)
            top_v = np.concatenate([T, np.full((n, 3, 1), z1)], -1).reshape(-1, 3)
            self.add(top_v, np.arange(3 * n).reshape(-1, 3), top, solid=None)
            bot_v = np.concatenate([T[:, ::-1], np.full((n, 3, 1), z0)], -1).reshape(-1, 3)
            under = bottom if bottom is not None else (wall if not callable(wall) else (90, 90, 90))
            self.add(bot_v, np.arange(3 * n).reshape(-1, 3), under, solid=None)
            levels = [z0] + sorted(c for c in cuts if z0 < c < z1) + [z1]
            for ring in [p.exterior] + list(p.interiors):
                r = np.asarray(ring.coords)[:, :2]
                A, B = r[:-1], r[1:]
                d = B - A
                ln = np.hypot(d[:, 0], d[:, 1])
                ok = ln > 1e-6
                A, B, d, ln = A[ok], B[ok], d[ok], ln[ok]
                nrm = np.column_stack([d[:, 1], -d[:, 0]]) / ln[:, None]
                mid = (A + B) / 2
                for lo, hi in zip(levels[:-1], levels[1:]):
                    m = len(A)
                    q = np.empty((m, 4, 3))
                    q[:, 0, :2], q[:, 1, :2], q[:, 2, :2], q[:, 3, :2] = A, B, B, A
                    q[:, :2, 2], q[:, 2:, 2] = lo, hi
                    F = np.arange(4 * m).reshape(-1, 4)
                    F = np.vstack([F[:, [0, 1, 2]], F[:, [0, 2, 3]]])
                    if callable(wall):
                        c = np.array([wall(lo, hi, mid[i], nrm[i]) for i in range(m)], float)
                    else:
                        c = np.tile(np.asarray(wall, float), (m, 1))
                    self.add(q.reshape(-1, 3), F, np.vstack([c, c]), solid=None)
            self.solids.append((start, self.nf))                    # one closed solid per polygon
        return self

    def loft(self, rings, colour, cap_bottom=None, cap_top=None):
        """Closed solid through rings (each (n, 3), counter-clockwise seen from above, bottom to top).
        colour(face_centre, normal) -> rgb per side face."""
        rings = [np.asarray(r, float) for r in rings]
        n = len(rings[0])
        Vs, Cs = [], []
        for r0, r1 in zip(rings[:-1], rings[1:]):
            j = np.arange(n)
            k = (j + 1) % n
            q = np.stack([r0[j], r0[k], r1[k], r1[j]], 1)                 # (n, 4, 3)
            qn = np.cross(q[:, 2] - q[:, 0], q[:, 3] - q[:, 1])
            cq = np.array([colour(cc, nn) for cc, nn in zip(q.mean(1), qn)], float)   # one colour per quad
            Vs.append(np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]]))
            Cs.append(np.concatenate([cq, cq]))
        T = np.concatenate(Vs)                                            # (m, 3, 3)
        nrm = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
        good = np.linalg.norm(nrm, axis=1) > 1e-9
        T, c = T[good], np.concatenate(Cs)[good]
        start = self.nf
        self.add(T.reshape(-1, 3), np.arange(3 * len(T)).reshape(-1, 3), c, solid=None)
        for ring, rgb, up in ((rings[0], cap_bottom, False), (rings[-1], cap_top, True)):
            p = Polygon(ring[:, :2]).buffer(0)
            if p.is_empty:
                continue
            Tc = triangulate(orient(max(getattr(p, "geoms", [p]), key=lambda g: g.area), sign=1.0))
            a, b = Tc[:, 1] - Tc[:, 0], Tc[:, 2] - Tc[:, 0]
            cw = a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0] < 0
            Tc[cw] = Tc[cw][:, ::-1]
            if not up:
                Tc = Tc[:, ::-1]
            zc = ring[:, 2].mean()
            Vc = np.concatenate([Tc, np.full((len(Tc), 3, 1), zc)], -1).reshape(-1, 3)
            self.add(Vc, np.arange(len(Vc)).reshape(-1, 3), rgb, solid=None)
        self.solids.append((start, self.nf))

    def quad(self, P, rgb, normal):
        """A single quad (4, 3), wound to face `normal` (a decal: not a solid)."""
        P = np.asarray(P, float)
        n = np.cross(P[1] - P[0], P[2] - P[0])
        if np.dot(n, normal) < 0:
            P = P[::-1]
        self.add(P, [[0, 1, 2], [0, 2, 3]], rgb, solid=False)

    def rail(self, pts, z_deck, rgb, height=1.1, post=2.5, w=0.1):
        """Deck railing along a polyline (x, y): a top rail, a mid rail and posts."""
        pts = np.asarray(pts, float)
        for a, b in zip(pts[:-1], pts[1:]):
            L = np.hypot(*(b - a))
            if L < 0.05:
                continue
            for zz in (z_deck + height, z_deck + height * 0.5):
                self.beam([a[0], a[1], zz], [b[0], b[1], zz], w, w, rgb)
            for t in np.arange(0, L, post):
                p = a + (b - a) * t / L
                self.beam([p[0], p[1], z_deck], [p[0], p[1], z_deck + height], w * 0.8, w * 0.8, rgb)

    def mesh(self, frame):
        V = np.concatenate(self.V)
        C = np.concatenate(self.C)
        return frame(V), C


class Side:
    """A wall's plan polyline with its outward side, for placing paint along it by arc length."""

    def __init__(self, pts, outward):
        self.p = np.asarray(pts, float)
        d = np.diff(self.p, axis=0)
        self.len = np.hypot(d[:, 0], d[:, 1])
        self.s = np.concatenate([[0], np.cumsum(self.len)])
        self.t = d / self.len[:, None]
        self.n = np.column_stack([self.t[:, 1], -self.t[:, 0]]) * outward   # outward +1: right of travel

    def at(self, s):
        i = int(np.clip(np.searchsorted(self.s, s) - 1, 0, len(self.t) - 1))
        return self.p[i] + self.t[i] * (s - self.s[i]), self.t[i], self.n[i]

    def s_of_x(self, x):
        """Arc length where the polyline (running along x) reaches x."""
        xs = self.p[:, 0]
        return float(np.interp(x, xs, self.s) if xs[-1] > xs[0] else np.interp(-x, -xs, self.s))

    def panel(self, kit, s0, s1, z0, z1, rgb, off=0.04):
        """Paint from arc length s0 to s1 between heights z0 and z1, split at polyline vertices."""
        cuts = [s0] + [s for s in self.s if s0 < s < s1] + [s1]
        for a, b in zip(cuts[:-1], cuts[1:]):
            pa, _, na = self.at(a + 1e-6)
            pb, _, nb = self.at(b - 1e-6)
            n = (na + nb) / 2
            P = [[*(pa + n * off), z0], [*(pb + n * off), z0], [*(pb + n * off), z1], [*(pa + n * off), z1]]
            kit.quad(P, rgb, [n[0], n[1], 0.0])

    def windows(self, kit, x0, x1, z0, z1, pitch, width, rgb, off=0.04):
        sa, sb = sorted((self.s_of_x(x0), self.s_of_x(x1)))
        k = int((sb - sa) // pitch)
        start = sa + (sb - sa - k * pitch) / 2 + pitch / 2
        for i in range(k):
            c = start + i * pitch
            self.panel(kit, c - width / 2, c + width / 2, z0, z1, rgb, off)

    def shape(self, kit, poly, rgb, off=0.05):
        """Paint a polygon given in (x, z) of the ship frame on this wall (the polyline runs along x)."""
        tris = []
        for i in range(len(self.t)):
            xa, xb = self.p[i, 0], self.p[i + 1, 0]
            if abs(xb - xa) < 1e-9:
                continue
            piece = poly.intersection(box(min(xa, xb), -1e4, max(xa, xb), 1e4))
            for g in getattr(piece, "geoms", [piece]):
                if not isinstance(g, Polygon) or g.area < 1e-6:
                    continue
                T = triangulate(g)
                f = (T[..., 0] - xa) / (xb - xa)
                P = self.p[i] + f[..., None] * (self.p[i + 1] - self.p[i]) + self.n[i] * off
                V = np.concatenate([P, T[..., 1:2]], -1)
                nrm = np.cross(V[:, 1] - V[:, 0], V[:, 2] - V[:, 0])
                keep = np.linalg.norm(nrm, axis=1) > 2e-4                 # no slivers from the clipping
                V, nrm = V[keep], nrm[keep]
                flip = nrm[:, 0] * self.n[i][0] + nrm[:, 1] * self.n[i][1] < 0
                V[flip] = V[flip][:, ::-1]
                tris.append(V)
        if tris:
            V = np.concatenate(tris).reshape(-1, 3)
            kit.add(V, np.arange(len(V)).reshape(-1, 3), rgb, solid=False)

    def text(self, kit, s_centre, z0, height, string, rgb, reverse=False, off=0.05):
        """Block letters (5 x 7 pixel font) centred at arc length s_centre, reading along +s (or -s)."""
        px = height / 7.0
        adv = 6 * px
        width = len(string) * adv - px
        for ci, ch in enumerate(string.upper()):
            g = FONT.get(ch)
            if g is None:
                continue
            for row, bits in enumerate(g):
                zr0 = z0 + (6 - row) * px
                col = 0
                while col < 5:
                    if bits[col] == "1":
                        c1 = col
                        while c1 < 5 and bits[c1] == "1":
                            c1 += 1
                        u0, u1 = ci * adv + col * px - width / 2, ci * adv + c1 * px - width / 2
                        if reverse:
                            u0, u1 = -u1, -u0
                        self.panel(kit, s_centre + u0, s_centre + u1, zr0, zr0 + px, rgb, off)
                        col = c1
                    else:
                        col += 1


class HullSide(Side):
    """One side of a hull whose half-width w(x, z) changes with height (a flared bow): paint is placed by
    arc length along the side at mid height, and every corner sits `off` outside the hull at its own height."""

    def __init__(self, xs, sgn, wfun, z_ref=None, z_cuts=()):
        xs = np.asarray(xs, float)
        xs = xs if sgn < 0 else xs[::-1]                              # walk with the hull on the left
        z_ref = 9.0 if z_ref is None else z_ref
        super().__init__(np.column_stack([xs, sgn * wfun(xs, z_ref)]), outward=1)
        self.sgn, self.w, self.z_cuts = sgn, wfun, tuple(z_cuts)

    def _v(self, x, z, off):
        x, z = np.asarray(x, float), np.asarray(z, float)
        return np.stack([x, self.sgn * (self.w(x, z) + off), z], -1)

    def panel(self, kit, s0, s1, z0, z1, rgb, off=0.04):
        cuts = [s0] + [s for s in self.s if s0 < s < s1] + [s1]
        for a, b in zip(cuts[:-1], cuts[1:]):
            (pa, _, na), (pb, _, nb) = self.at(a + 1e-6), self.at(b - 1e-6)
            P = self._v([pa[0], pb[0], pb[0], pa[0]], [z0, z0, z1, z1], off)
            kit.quad(P, rgb, [(na[0] + nb[0]) / 2, (na[1] + nb[1]) / 2, 0.0])

    def shape(self, kit, poly, rgb, off=0.05, dz=1.0):
        """Paint a polygon in (x, z), cut into station-by-band pieces that each follow the hull."""
        if poly.is_empty:
            return
        z_lo, z_hi = poly.bounds[1], poly.bounds[3]
        bands = np.unique(np.concatenate([np.arange(math.floor(z_lo / dz) * dz, z_hi + dz, dz), self.z_cuts]))
        bands = list(zip(bands[:-1], bands[1:]))
        tris = []
        for i in range(len(self.t)):
            xa, xb = self.p[i, 0], self.p[i + 1, 0]
            strip = poly.intersection(box(min(xa, xb), z_lo - 1, max(xa, xb), z_hi + 1))
            if strip.is_empty:
                continue
            for z0, z1 in bands:
                piece = strip.intersection(box(min(xa, xb), z0, max(xa, xb), z1))
                for g in getattr(piece, "geoms", [piece]):
                    if not isinstance(g, Polygon) or g.area < 1e-6:
                        continue
                    T = triangulate(g)
                    a2 = (T[:, 1, 0] - T[:, 0, 0]) * (T[:, 2, 1] - T[:, 0, 1]) - \
                        (T[:, 2, 0] - T[:, 0, 0]) * (T[:, 1, 1] - T[:, 0, 1])
                    T = T[np.abs(a2) > 2e-4]                                # no slivers from the clipping
                    V = self._v(T[..., 0], T[..., 1], off)
                    nrm = np.cross(V[:, 1] - V[:, 0], V[:, 2] - V[:, 0])
                    keep = np.linalg.norm(nrm, axis=1) > 2e-4
                    V, nrm = V[keep], nrm[keep]
                    flip = nrm[:, 0] * self.n[i][0] + nrm[:, 1] * self.n[i][1] < 0
                    V[flip] = V[flip][:, ::-1]
                    tris.append(V)
        if tris:
            V = np.concatenate(tris).reshape(-1, 3)
            kit.add(V, np.arange(len(V)).reshape(-1, 3), rgb, solid=False)


FONT = {
    "A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
    "B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
    "C": ["01111", "10000", "10000", "10000", "10000", "10000", "01111"],
    "D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
    "E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
    "G": ["01111", "10000", "10000", "10011", "10001", "10001", "01111"],
    "H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
    "I": ["11111", "00100", "00100", "00100", "00100", "00100", "11111"],
    "L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
    "N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
    "O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
    "R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
    "S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
    "T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
    "W": ["10001", "10001", "10001", "10101", "10101", "11011", "10001"],
    "Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
}


def ship_frame(e0, n0, heading_deg, k, D):
    """Ship frame (x forward, y port, z NAVD88) -> Godot, with the hull below the dock deck D
    exaggerated like the ground (y = k z) and everything above D at true size."""
    h = math.radians(heading_deg)
    u = np.array([math.sin(h), math.cos(h)])
    p = np.array([-math.cos(h), math.sin(h)])                    # port = left of the heading

    def to_godot(V):
        e = e0 + V[:, 0] * u[0] + V[:, 1] * p[0]
        n = n0 + V[:, 0] * u[1] + V[:, 1] * p[1]
        z = V[:, 2]
        y = np.where(z <= D, k * z, k * D + (z - D))
        return np.column_stack([e - ORIGIN_E, y, ORIGIN_N - n])

    def to_en(x, y):
        x, y = np.asarray(x, float), np.asarray(y, float)
        return e0 + x * u[0] + y * p[0], n0 + x * u[1] + y * p[1]
    to_godot.en = to_en
    return to_godot


def finish(kit, frame, name):
    """Export one painted node; returns (face count, winding report)."""
    import trimesh
    V, C = kit.mesh(frame)
    F = np.arange(len(V)).reshape(-1, 3)
    mesh = trimesh.Trimesh(V, F, vertex_colors=np.hstack([C, np.full((len(C), 1), 255)]).astype(np.uint8),
                           process=False)
    export_glb({f"{name}-col": mesh}, ASSETS / f"{name}.glb")
    return len(F), winding_report(kit, frame)


def winding_report(kit, frame):
    """Faces point outward: every closed solid's signed volume (about its own centre) is positive, and
    every paint decal has the wall it sits on behind it (a ray from just behind its face, against its
    normal, meets the model within 0.3 m)."""
    import open3d as o3d
    V, _ = kit.mesh(frame)
    T = V.reshape(-1, 3, 3)
    bad, vols = 0, []
    for a, b in kit.solids:
        t = T[a:b] - T[a:b].reshape(-1, 3).mean(0)
        vol = np.einsum("ij,ij->i", t[:, 0], np.cross(t[:, 1], t[:, 2])).sum() / 6.0
        vols.append(vol)
        bad += vol <= 0
    idx = np.concatenate([np.arange(a, b) for a, b in kit.decals]) if kit.decals else np.zeros(0, int)
    behind = None
    if len(idx):
        P = T[idx]
        n = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0])
        n /= np.linalg.norm(n, axis=1, keepdims=True)
        org = P.mean(1) - 0.005 * n
        scene = o3d.t.geometry.RaycastingScene()
        scene.add_triangles(o3d.core.Tensor(V.astype(np.float32)),
                            o3d.core.Tensor(np.arange(len(V)).reshape(-1, 3).astype(np.uint32)))
        back = scene.cast_rays(o3d.core.Tensor(np.hstack([org, -n]).astype(np.float32)))["t_hit"].numpy() < 0.3
        front = scene.cast_rays(o3d.core.Tensor(np.hstack([P.mean(1) + 0.005 * n, n]).astype(np.float32)))[
            "t_hit"].numpy() < 0.3
        behind = round(float(back.mean() * 100), 2)
        flipped = int((front & ~back).sum())                       # a wall in front and none behind: wound inward
    return {"solids": len(kit.solids), "solids_with_inward_faces": int(bad),
            "min_solid_volume_m3": round(float(min(vols)), 4) if vols else None,
            "decal_triangles": int(len(idx)), "decals_with_wall_behind_pct": behind,
            "decals_facing_their_wall": flipped if len(idx) else 0}


# ---------------------------------------------------------------- the ferry --

FERRY_SEED = (549560.0, 5272250.0)       # the hull in Colman Dock's south slip (2021 DSM)
FERRY_SLIP_E = 549610.0                  # east of this the slip's transfer span and towers join the hull
COLMAN_DECK_WAY = "669050031"            # Colman Dock's vehicle holding deck by the south slip (OSM)
DSM_OUTER = 2.0                          # DSM outline growth over open water (m, each side)
DSM_STEP = 0.75                          # DSM growth of a higher deck over a lower one (m)

# Jumbo Mark II class (MV Tacoma, Wenatchee, Puyallup): Wikipedia / WSDOT.
JMII = dict(length=140.26, beam=27.43, draft=5.26)
FERRY_NAME = "WENATCHEE"                 # the lidar cannot tell the three sisters apart: an estimate

# Half-width of the deck plan vs distance from midship (m), the DSM outline eroded by DSM_OUTER,
# both sides and both ends averaged, scaled to the published beam.
FERRY_PLAN = [(0, 13.71), (42, 13.71), (46, 12.9), (50, 11.85), (55, 10.4), (58, 9.3), (60, 8.5), (63, 7.1),
              (65, 6.1), (67, 5.15), (68.5, 4.0), (69.5, 2.7), (70.13, 1.2)]

# Plan of each level in the midship frame (x along the heading, y to port, metres): where the
# 3x3-median DSM steps from one level to the next along lines of the frame, moved DSM_STEP
# towards the higher level; both ends averaged where the ship is symmetric.
FERRY_X = dict(
    deck_end=64.25,                     # passenger deck slab (open end decks on top) to here; car deck beyond
    notch=(59.5, 1.8, 4.0),             # car deck open to the sky at each end's centre: |y| < 1.8 at |x| 59.5,
                                        # widening to |y| < 4 at the end deck's end
    cabin_end=52.6, cabin_chamfer=(49.0, 10.0),   # passenger cabin (sun deck on its roof), corners cut
    outer_house=[((23.45, 50.65), 8.0), ((23.95, 46.7), 10.6), ((40.75, 45.75), 13.4)],  # (x range, half-width)
    mid_house=[((0.0, 19.05), 8.0), ((0.0, 11.85), 10.7)],
    raised=(12.5, 8.2),                 # raised deckhouse under the funnel (half-length, half-width)
    funnel=(0.15, 0.25, 6.05, 4.0),      # centre x, y; semi-axes of its rounded plan
    pilot=(42.4, 52.9, 6.3, 50.0, 2.2),  # x from, x to, half-width, where the end face starts to narrow, its half-width
    mast=(43.4, 0.3),
    end_cab=((56.0, 58.0), 0.8),        # small cab on the centreline of each end deck
    west_box=(-35.4, 5.8, 1.2, 0.7))    # equipment on the west deckhouse roof (lidar only shows it there)


def ferry_half_width(x, scale=1.0):
    xs, ws = np.array(FERRY_PLAN).T
    return np.interp(np.abs(x) / scale, xs, ws)


def ferry_stations(xmax=None):
    """Plan stations (x, ship frame) shared by every level and its paint: 1 m apart, plus the plan's
    breakpoints and the levels' ends, so walls and the paint on them have the same vertices."""
    L = JMII["length"] / 2
    bp = [b for b, _ in FERRY_PLAN if b > 0] + [FERRY_X["deck_end"], FERRY_X["cabin_end"], FERRY_X["cabin_chamfer"][0]]
    x = np.unique(np.round(np.concatenate([np.linspace(-L, L, 141), bp, -np.asarray(bp)]), 4))
    if xmax is not None:
        x = np.unique(np.concatenate([x[np.abs(x) < xmax], [-xmax, xmax]]))
    return x


def ferry_plan(xmax=None, inset=0.0):
    """Deck plan polygon (ship frame), optionally cut at |x| <= xmax and inset."""
    t = ferry_stations()
    w = ferry_half_width(t)
    pts = np.vstack([np.column_stack([t, -w]), np.column_stack([t[::-1], w[::-1]])])
    p = Polygon(pts).buffer(0)
    if xmax is not None:
        p = p.intersection(box(-xmax, -30, xmax, 30))
    if inset:
        p = p.buffer(-inset, join_style="mitre")
    return p


def sym(poly):
    """A plan and its mirror image across midship (the ferry is double-ended)."""
    return unary_union([poly, shapely.affinity.scale(poly, -1.0, 1.0, origin=(0, 0))])


def rounded_rect(hl, hw, r):
    return box(-hl + r, -hw + r, hl - r, hw - r).buffer(r, quad_segs=4)


def fit_ferry():
    """Heading, midship and the level heights of the ferry from its own DSM returns."""
    e, n, r = FERRY_SEED[0], FERRY_SEED[1], 130
    with rasterio.open(OUT / "dsm_1m.tif") as dsm, rasterio.open(OUT / "dem_1m.tif") as dem:
        w = from_bounds(e - r, n - r, e + r, n + r, dsm.transform).round_offsets().round_lengths()
        s = dsm.read(1, window=w).astype(float)
        g = dem.read(1, window=w).astype(float)
        tr = dsm.window_transform(w)
    obj = (g < 0.0) & (s > 4.0)                                    # above the water, over the seabed
    lab, _ = ndimage.label(obj)
    i0, j0 = int(tr.f - FERRY_SEED[1]), int(FERRY_SEED[0] - tr.c)
    best = np.bincount(lab[max(i0 - 30, 0):i0 + 30, max(j0 - 30, 0):j0 + 30].ravel())
    best[0] = 0
    m = lab == np.argmax(best)
    I, J = np.nonzero(m)
    E, N = tr.c + J + 0.5, tr.f - I - 0.5
    west = E < FERRY_SLIP_E
    P = np.column_stack([E[west], N[west]])
    c = P.mean(0)
    u = np.linalg.eigh(np.cov((P - c).T))[1][:, 1]
    u = u if u[0] > 0 else -u
    brg = math.degrees(math.atan2(u[0], u[1]))
    S = np.where(s < -100, np.nan, s)

    def sample(brg, ce, cn, A, B):
        uu = np.array([math.sin(math.radians(brg)), math.cos(math.radians(brg))])
        pp = np.array([-uu[1], uu[0]])
        EE, NN = ce + A * uu[0] + B * pp[0], cn + A * uu[1] + B * pp[1]
        ii = np.clip(np.floor(tr.f - NN).astype(int), 0, S.shape[0] - 1)
        jj = np.clip(np.floor(EE - tr.c).astype(int), 0, S.shape[1] - 1)
        return S[ii, jj]
    ce, cn = c
    a, b = np.arange(-35, 45, 0.25), np.arange(-30, 30, 0.25)
    AA, BB = np.meshgrid(a, b)
    for _ in range(3):                                              # the hull's long edges (decks > 8 m)
        hull = np.nan_to_num(sample(brg, ce, cn, AA, BB), nan=-1) > 8.0
        lo, hi = [], []
        for k in range(len(a)):
            lb, _ = ndimage.label(hull[:, k])
            c0 = lb[np.argmin(np.abs(b))]
            idx = np.nonzero(lb == c0)[0] if c0 else []
            lo.append(b[idx[0]] if len(idx) else np.nan)
            hi.append(b[idx[-1]] if len(idx) else np.nan)
        lo, hi = np.array(lo), np.array(hi)
        ok = np.isfinite(lo) & np.isfinite(hi)
        pl, ph = np.polyfit(a[ok], lo[ok], 1), np.polyfit(a[ok], hi[ok], 1)
        brg -= math.degrees(math.atan((pl[0] + ph[0]) / 2))
        off = (pl[1] + ph[1]) / 2
        uu = np.array([math.sin(math.radians(brg)), math.cos(math.radians(brg))])
        ce, cn = ce - off * uu[1], cn + off * uu[0]
    width_dsm = float(np.median((hi - lo)[ok]))
    a = np.arange(-80, 80, 0.5)
    with warnings.catch_warnings():                                  # columns off the hull are all NaN
        warnings.simplefilter("ignore", RuntimeWarning)
        prof = np.nanmedian(sample(brg, ce, cn, *np.meshgrid(a, np.arange(-10, 10.1, 0.5))), axis=0)
    scores = []
    for ac in np.arange(-10, 10, 0.25):                            # double-ended: the profile's mirror centre
        sel = (a >= -62) & (a <= 55) & (2 * ac - a >= -62) & (2 * ac - a <= 55)
        scores.append((np.nanmean(np.abs(prof[sel] - np.interp(2 * ac - a[sel], a, prof))), ac))
    ac = min(scores)[1]
    uu = np.array([math.sin(math.radians(brg)), math.cos(math.radians(brg))])
    me, mn = ce + ac * uu[0], cn + ac * uu[1]
    tip = a[np.nonzero(np.any(np.nan_to_num(sample(brg, me, mn, *np.meshgrid(a, np.arange(-6, 6.1, 0.5))),
                                            nan=-1) > 3, axis=0))[0][0]]

    def med(x0, x1, y0, y1):                                        # median DSM over a box of the ship frame
        X, Y = np.meshgrid(np.arange(x0, x1, 0.5), np.arange(y0, y1, 0.5))
        v = sample(brg, me, mn, X, Y)
        return float(np.nanmedian(v))

    def med2(x0, x1, y0, y1):                                       # both ends of the double-ender
        return float(np.nanmedian([med(x0, x1, y0, y1), med(-x1, -x0, y0, y1)]))
    mx, my = FERRY_X["mast"]
    mast = np.concatenate([sample(brg, me, mn, *np.meshgrid(np.arange(s * mx - 1.5, s * mx + 1.5, 0.5),
                                                            np.arange(my - 1.5, my + 1.5, 0.5))).ravel() for s in (-1, 1)])
    lv = {"car_deck_m": med(-68.5, -65.5, -2.5, 2.5),                # west end (the east end lies under the slip)
          "end_deck_m": float(np.nanmedian([med(-63.0, -55.0, 3.0, 8.0), med(-63.0, -55.0, -8.0, -3.0)])),
          "sun_deck_m": med2(20.0, 22.5, -7.0, 7.0),
          "house_roof_m": med2(26.0, 38.0, -7.0, 7.0),
          "raised_roof_m": med2(8.0, 11.0, -6.0, 6.0),
          "funnel_top_m": med(-3.0, 3.0, -2.0, 2.0),
          "pilot_roof_m": med2(44.0, 50.0, 4.0, 5.5),
          "mast_top_m": float(np.nanpercentile(mast, 75)),
          "west_box_m": med(-36.0, -34.8, 5.3, 6.3)}
    fit = {"heading_deg": round(brg % 360, 2), "midship_en": [round(me, 2), round(mn, 2)],
           "dsm_half_length_m": round(-tip, 2), "dsm_width_m": round(width_dsm, 2),
           "true_length_m": round(-2 * tip - 2 * DSM_OUTER, 1), "true_beam_m": round(width_dsm - 2 * DSM_OUTER, 1),
           "mirror_misfit_m": round(min(scores)[0], 3)}
    return fit, {k_: round(v, 2) for k_, v in lv.items()}


def dock_deck(way):
    """Median lidar deck of an OSM dock polygon (as 50_export_engine.piers): the hull's D."""
    mp = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["osm_id", "osm_way_id"]).to_crs(CRS)
    poly = mp[(mp.osm_way_id == way) | (mp.osm_id == way)].geometry.iloc[0]
    b = gpd.read_file(OUT / "buildings.gpkg", bbox=poly.bounds)
    level = msl()
    with rasterio.open(OUT / "dsm_1m.tif") as dsm:
        win = from_bounds(*poly.bounds, dsm.transform).round_offsets().round_lengths()
        a = dsm.read(1, window=win, boundless=True, fill_value=NODATA)
        tr = dsm.window_transform(win)
    inside = rasterize([(poly, 1)], out_shape=a.shape, transform=tr, dtype="uint8") > 0
    if len(b):
        inside &= ~(rasterize(((g, 1) for g in b.geometry), out_shape=a.shape, transform=tr, dtype="uint8") > 0)
    v = a[inside & (a > level + 1) & (a < level + 10)]
    return float(np.median(v)), poly


def dock_clearance(hull):
    """The ferry's deck plan against the OSM pier polygons round the slip (the export's pier slabs): the
    transfer span's apron rests on the car deck end, the berthing dolphins touch the hull side."""
    mp = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["osm_id", "osm_way_id", "name", "man_made"],
                       bbox=hull.buffer(30).bounds).to_crs(CRS)
    mp = mp[(mp.man_made == "pier") & mp.intersects(hull.buffer(15))]
    out = []
    for _, r in mp.iterrows():
        out.append({"osm": str(r.osm_way_id if isinstance(r.osm_way_id, str) else r.osm_id),
                    "name": r["name"] if isinstance(r["name"], str) else None,
                    "overlap_m2": round(float(hull.intersection(r.geometry).area), 1),
                    "distance_m": round(float(hull.distance(r.geometry)), 2)})
    return out


# WSF livery (sRGB albedo), from photographs (sources in the info).
WSF = dict(white=(236, 238, 236), hull=(28, 36, 36), green=(18, 118, 88), roof=(36, 128, 104),
           glass=(40, 52, 62), inner=(112, 116, 120), ceiling=(96, 100, 104), asphalt=(70, 72, 76),
           black=(26, 26, 28), orange=(232, 96, 32), rail_green=(44, 100, 86), steel=(150, 154, 158))


def build_ferry(k):
    fit, lv = fit_ferry()
    D, dock = dock_deck(COLMAN_DECK_WAY)
    wl = msl()
    X = FERRY_X
    c = WSF
    L2, B2 = JMII["length"] / 2, JMII["beam"] / 2
    z_keel = wl - JMII["draft"]
    z_car = lv["car_deck_m"]
    z_band = z_car - 0.9                                            # top of the near-black hull: the green stripe's foot
    z_band_top = z_car + 0.4
    z_end = lv["end_deck_m"]                                        # passenger deck's open end decks
    z_ceil = z_end - 1.2                                            # car deck tunnel ceiling
    z_sun = lv["sun_deck_m"]
    z_house = lv["house_roof_m"]
    z_raised = lv["raised_roof_m"]
    z_funnel = lv["funnel_top_m"]
    z_pilot = lv["pilot_roof_m"]
    kit = Kit()

    # Hull: keel to car deck, rings at the waterline and the stripe. The ends rise below the water.
    levels = [(z_keel, 57.0, 10.6), (z_keel + 1.4, 63.5, 12.7), (wl, 68.3, 13.5), (z_band, 69.9, B2), (z_car, L2, B2)]
    t = ferry_stations() / L2
    rings = []
    for z, xe, we in levels:
        x = t * xe
        w = ferry_half_width(x, xe / L2) * we / B2
        w = np.maximum(w, 0.6)
        rings.append(np.vstack([np.column_stack([x, -w, np.full_like(x, z)]),
                                np.column_stack([x[::-1], w[::-1], np.full_like(x, z)])]))

    def hull_colour(p, nrm):
        return c["hull"] if p[2] < z_band else c["green"]
    kit.loft(rings, hull_colour, cap_bottom=c["hull"], cap_top=c["asphalt"])

    # Car deck level: two side blocks round a drive-through tunnel, the passenger deck slab over it
    # (its ends are the open end decks, with the car deck open to the sky at the centre).
    de = X["deck_end"]
    xs = ferry_stations(de)
    w = ferry_half_width(xs)
    w_in = np.minimum(7.6, w - 0.6)

    def side_wall(lo, hi, mid, nrm):
        if abs(nrm[1]) > 0.3 and np.sign(nrm[1]) == np.sign(mid[1]):
            return c["green"] if hi <= z_band_top + 1e-6 else c["white"]
        return c["white"] if abs(nrm[0]) > 0.9 else c["inner"]
    for sgn in (-1, 1):
        pts = np.vstack([np.column_stack([xs, sgn * w]), np.column_stack([xs[::-1], sgn * w_in[::-1]])])
        kit.prism(Polygon(pts).buffer(0), z_car, z_ceil, c["inner"], side_wall, cuts=(z_band_top,))
    nx, ny, ny_end = X["notch"]
    notch = sym(Polygon([(nx, -ny), (de, -ny_end), (de + 1, -ny_end), (de + 1, ny_end), (de, ny_end), (nx, ny)]))
    slab = ferry_plan(de).difference(notch)
    kit.prism(slab, z_ceil, z_end, SNOW, lambda lo, hi, mid, nrm: c["inner"] if abs(mid[1]) < ny + 0.01 and
              abs(mid[0]) > nx - 0.01 else c["white"], bottom=c["ceiling"])
    ce, (chx, chy) = X["cabin_end"], X["cabin_chamfer"]
    cut = Polygon([(-ce, -chy), (-chx, -15), (chx, -15), (ce, -chy), (ce, chy), (chx, 15), (-chx, 15), (-ce, chy)])
    cabin = ferry_plan().intersection(cut)
    kit.prism(cabin, z_end, z_sun, SNOW, c["white"])
    (cx0, cx1), chw = X["end_cab"]
    kit.prism(sym(box(cx0, -chw, cx1, chw)), z_end, z_house - 0.3, SNOW, c["white"])

    # Upper deckhouses (three blocks), the raised deckhouse and the funnel.
    inner = ferry_plan(inset=0.3)
    houses = unary_union([sym(box(x0, -hw, x1, hw)) for (x0, x1), hw in X["outer_house"]] +
                         [sym(box(x0, -hw, x1, hw)) for (x0, x1), hw in X["mid_house"]]).intersection(inner)
    kit.prism(houses, z_sun, z_house, SNOW, c["white"])
    rl, rw = X["raised"]
    kit.prism(rounded_rect(rl, rw, 2.0), z_house, z_raised, SNOW, c["white"])
    fx, fy, fa, fb = X["funnel"]
    z_cap = z_funnel - 0.9                                          # black cap; exhaust pipes reach the lidar top
    oval = shapely.affinity.translate(rounded_rect(fa, fb, 2.4), fx, fy)     # rounded ends, flat sides
    kit.prism(oval, z_raised, z_raised + 0.6, c["green"], c["green"])
    kit.prism(oval, z_raised + 0.6, z_cap, c["black"], c["white"])
    kit.prism(shapely.affinity.translate(rounded_rect(fa - 0.25, fb - 0.25, 2.2), fx, fy), z_cap, z_cap + 0.25,
              c["black"], c["black"])
    for px in (-3.6, -1.2, 1.2, 3.6):
        for py in (-1.6, 1.6):
            kit.cyl([fx + px, fy + py, z_cap], [fx + px, fy + py, z_funnel], 0.45, rgb=c["black"])
    for sgn in (-1, 1):                                             # WSF logo disc and louvres on each side
        yy = fy + sgn * (fb + 0.05)
        cx, cz, rr = fx - 2.6, (z_raised + z_cap) / 2 + 0.3, 1.0
        ang = np.linspace(0, 2 * math.pi, 16, endpoint=False)
        V = np.vstack([[cx, yy, cz], np.column_stack([cx + rr * np.cos(ang), np.full(16, yy), cz + rr * np.sin(ang)])])
        F = np.array([[0, 1 + i, 1 + (i + 1) % 16] for i in range(16)])
        n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
        F[n[:, 1] * sgn < 0] = F[n[:, 1] * sgn < 0][:, ::-1]
        kit.add(V, F, c["green"], solid=False)
        for i in range(5):
            zz = z_raised + 1.2 + i * 0.6
            kit.quad([[fx + 0.4, yy, zz], [fx + 3.6, yy, zz], [fx + 3.6, yy, zz + 0.3], [fx + 0.4, yy, zz + 0.3]],
                     c["black"], [0, sgn, 0])
    bx_, by_, bl, bw = X["west_box"]
    kit.box(bx_ - bl, bx_ + bl, by_ - bw, by_ + bw, z_house, lv["west_box_m"], c["steel"], top=SNOW)

    # Pilothouses (trapezoid plan, narrowing to the end) with green roofs; radar masts behind them.
    p0, p1, ph, pn, pe = X["pilot"]
    z_win0, z_win1 = z_house + 0.9, z_pilot - 0.7
    mx, my = X["mast"]
    zm = lv["mast_top_m"]
    for sgn in (-1, 1):
        hb = Polygon([(sgn * p0, -ph), (sgn * pn, -ph), (sgn * p1, -pe), (sgn * p1, pe), (sgn * pn, ph), (sgn * p0, ph)])
        kit.prism(hb, z_house, z_pilot - 0.35, c["white"],
                  lambda lo, hi, mid, nrm: c["glass"] if z_win0 - 1e-6 <= lo and hi <= z_win1 + 1e-6 else c["white"],
                  cuts=(z_win0, z_win1))
        kit.prism(orient(hb, 1.0).buffer(0.35, join_style="mitre"), z_pilot - 0.35, z_pilot, SNOW, c["roof"],
                  bottom=c["roof"])
        m = sgn * mx
        kit.beam([m, my, z_pilot], [m, my, zm - 2.0], 1.8, 1.5, c["white"])                   # mast tower
        kit.box(m - 3.0, m + 3.0, my - 2.2, my + 2.2, zm - 5.6, zm - 5.3, c["white"])          # radar deck
        kit.box(m - 0.6, m + 0.6, my - 1.9, my + 1.9, zm - 5.3, zm - 4.2, c["white"])          # its rails' frame
        kit.box(m - 2.6, m + 2.6, my - 0.2, my + 0.2, zm - 4.6, zm - 4.3, c["black"])          # scanner
        kit.box(m - 1.6, m + 1.6, my - 1.3, my + 1.3, zm - 2.3, zm - 2.0, c["white"])          # upper platform
        kit.box(m - 2.0, m + 2.0, my - 0.2, my + 0.2, zm - 1.7, zm - 1.45, c["black"])         # upper scanner
        kit.beam([m, my, zm - 2.0], [m, my, zm], 0.22, 0.22, c["white"])                       # top pole
        kit.beam([m, my - 1.8, zm - 1.0], [m, my + 1.8, zm - 1.0], 0.12, 0.12, c["white"])    # yard arm

    # Railings: the sun deck edge (white), the open end decks and round the car deck's open centre (green).
    ring = np.asarray(orient(cabin.buffer(-0.12, join_style="mitre"), 1.0).exterior.coords)[:, :2]
    kit.rail(ring, z_sun, c["white"])
    for sgn in (-1, 1):
        xe = np.linspace(sgn * ce, sgn * (de - 0.12), 6)
        for side in (-1, 1):
            kit.rail(np.column_stack([xe, side * (ferry_half_width(xe) - 0.12)]), z_end, c["rail_green"])
        x_end = sgn * (de - 0.12)
        w_end = ferry_half_width(x_end) - 0.12
        for side in (-1, 1):
            kit.rail([[x_end, side * w_end], [x_end, side * (ny_end + 0.12)], [sgn * (nx - 0.12), side * (ny + 0.12)]],
                     z_end, c["rail_green"])
        kit.rail([[sgn * (nx - 0.12), -ny - 0.12], [sgn * (nx - 0.12), ny + 0.12]], z_end, c["rail_green"])

    # Rescue boats (orange) beside the car deck at the west end, where the lidar has them; liferaft canisters.
    for sgn in (-1, 1):
        bxr = -54.5
        wr = ferry_half_width(bxr)
        byr = sgn * (wr + 1.3)
        kit.box(bxr - 3.0, bxr + 3.0, byr - 1.1, byr + 1.1, z_car + 0.4, z_car + 1.3, c["orange"])
        kit.box(bxr - 2.0, bxr + 1.6, byr - 0.75, byr + 0.75, z_car + 1.3, z_car + 1.9, c["white"])
        for dx in (-2.4, 2.4):
            kit.beam([bxr + dx, sgn * (wr - 0.2), z_car + 3.4], [bxr + dx, byr, z_car + 3.4], 0.25, 0.25, c["steel"])
            kit.beam([bxr + dx, byr, z_car + 3.4], [bxr + dx, byr, z_car + 2.0], 0.15, 0.15, c["steel"])
        for xc in (-21.2, 21.2):                                    # canister racks on the sun deck at the gaps
            yc = sgn * 11.6
            kit.box(xc - 1.6, xc + 1.6, yc - 0.45, yc + 0.45, z_sun, z_sun + 0.3, c["steel"])
            for i in range(3):
                xx = xc - 1.05 + i * 1.05
                kit.cyl([xx, yc - 0.55, z_sun + 0.75], [xx, yc + 0.55, z_sun + 0.75], 0.42, rgb=c["white"], seg=8)

    # Paint: windows (three rows on the sides, a row on the deckhouses), the name on the stripe at each end.
    for sgn in (-1, 1):
        xs_s = ferry_stations(de) if sgn < 0 else ferry_stations(de)[::-1]
        side = Side(np.column_stack([xs_s, sgn * ferry_half_width(xs_s)]), outward=1)
        for z0, z1, pitch, wdt, lim in ((z_car + 0.45, z_car + 1.6, 2.2, 1.6, 56.0),
                                        (z_car + 3.0, z_ceil - 0.4, 4.4, 3.4, 56.0),
                                        (z_end + 0.35, z_sun - 1.5, 2.3, 1.75, 51.0)):
            side.windows(kit, -lim, lim, z0, z1, pitch, wdt, c["glass"])
        for (x0, x1), hw in X["outer_house"][1:2] + X["mid_house"][1:]:
            for e in ((-1, 1) if x0 > 0 else (1,)):
                a0, a1 = sorted((e * x0, e * x1)) if x0 > 0 else (-x1, x1)
                stair = X["outer_house"][2][0]                      # the full-width stair sections hide the side
                if x0 > 0:
                    a0, a1 = (a0, min(a1, stair[0] - 0.5)) if e > 0 else (max(a0, -stair[0] + 0.5), a1)
                pts = [[a0 + 1.0, sgn * hw], [a1 - 1.0, sgn * hw]]
                hs = Side(pts if sgn < 0 else pts[::-1], outward=1)
                hs.windows(kit, a0 + 1.5, a1 - 1.5, z_sun + 0.9, z_house - 0.6, 2.6, 1.2, c["glass"])
        for e in (-1, 1):
            s_c = side.s_of_x(e * 47.0)
            side.text(kit, s_c, z_band + 0.36, 0.56, FERRY_NAME, (246, 248, 246))
            side.text(kit, s_c, z_band + 0.03, 0.28, "SEATTLE WA", (246, 248, 246))

    e0, n0 = fit["midship_en"]
    frame = ship_frame(e0, n0, fit["heading_deg"], k, D)
    faces, wind = finish(kit, frame, "wsf_ferry")
    ring = np.asarray(ferry_plan().exterior.coords)
    hull = Polygon(np.column_stack(frame.en(ring[:, 0], ring[:, 1])))
    hull_en = [list(map(float, p)) for p in np.asarray(hull.exterior.coords)[::4]]
    clearance = dock_clearance(hull)
    info = {
        "glb": "res://assets/wsf_ferry.glb", "lidar_check": True, "scale": 1.0,
        "ground_plane": [round(e0, 2), round(n0, 2), 0.0, 0.0, round(D, 3)],
        "vessel": f"Washington State Ferries Jumbo Mark II class (painted as MV {FERRY_NAME.title()}, an estimate)",
        "length_m": JMII["length"], "beam_m": JMII["beam"], "draft_m": JMII["draft"],
        "heading_deg": fit["heading_deg"], "midship_en": fit["midship_en"],
        "waterline_m": round(wl, 3), "waterline_y": round(k * wl, 3), "keel_m": round(z_keel, 2),
        "dock_deck_m": round(D, 3), "dock_deck_y": round(k * D, 3), "dock_osm_way": COLMAN_DECK_WAY,
        "car_deck_m": z_car, "car_deck_y": round(k * z_car if z_car <= D else k * D + z_car - D, 3),
        "levels_m": lv, "lidar_fit": fit, "faces": faces, "winding": wind, "dock_clearance": clearance,
        "plan_ring_en": [[round(a, 1), round(b, 1)] for a, b in hull_en],
        "sources": [
            "King County 2021 lidar (USGS 3DEP WA_KingCo_1_2021, public domain): data/out/dsm_1m.tif first returns of "
            "the vessel in Colman Dock's south slip; heading, midship and every level height fitted from them "
            f"(lidar_fit, levels_m); DSM outline {fit['dsm_half_length_m'] * 2:.1f} x {fit['dsm_width_m']:.1f} m less "
            f"{DSM_OUTER} m a side = {fit['true_length_m']} x {fit['true_beam_m']} m: Jumbo Mark II",
            "Jumbo Mark II class: 460 ft 2 in (140.26 m) x 90 ft (27.43 m), draft 17 ft 3 in (5.26 m), two vehicle "
            "decks, passenger deck, sun deck, navigation bridge deck: https://en.wikipedia.org/wiki/Jumbo_Mark_II-class_ferry, "
            "https://en.wikipedia.org/wiki/MV_Wenatchee",
            "Colman Dock deck D: median lidar over OSM way 669050031 (vehicle holding deck by the south slip)",
            "Livery and layout: 'MV Wenatchee on Puget Sound, Apr. 2014 (NTSB)', NTSB, CC0, "
            "https://commons.wikimedia.org/wiki/File:MV_Wenatchee_on_Puget_Sound,_Apr._2014_(NTSB).jpg",
            "End view, stripe, name lettering: 'Ferry MV Wenatchee and Mount Pershing (cropped)', Ron Clausen, CC BY-SA 4.0, "
            "https://commons.wikimedia.org/wiki/File:Ferry_MV_Wenatchee_and_Mount_Pershing_(cropped).jpg",
            "'MV Wenatchee leaving Seattle', Compdude123, CC BY-SA 3.0, "
            "https://commons.wikimedia.org/wiki/File:MV_Wenatchee_leaving_Seattle.JPG",
            "Plan colours (green pilothouse roofs, funnel top): USGS NAIP 0.6 m imagery of Colman Dock (public domain)",
        ],
    }
    return info, dock


# ---------------------------------------------------------------- the cruise ship

PIER66 = "812611"                       # OSM Pier 66 (Bell Street Pier)
# The pier's west (berth) face: the OSM outline's straight south-west side.
PIER66_FACE = ((548726.2, 5273378.2), (549082.9, 5273075.2))
BLISS = dict(length=333.46, beam=41.4, draft=8.7, air_draft=66.0, decks=20)
BLISS_GAP = 2.5                         # fender gap, hull side to the pier's OSM face (m)
BLISS_HULL_TOP = 1.7 + 2.9 * 4          # deck 7, metres above the waterline: the hull's flare and stem rake end here
BLISS_FLARE_FROM = 4.5                  # ... and start here; below it the hull is wall-sided, so the mapping's
                                        # kink at the pier deck (4.0 m above the water) bends no face off the hull
BLISS_BOW_PAST = 15.0                   # bow beyond the pier's north-west corner (photographs)

NCL = dict(white=(240, 242, 244), navy=(18, 32, 72), deep=(22, 64, 150), mid=(48, 120, 196), light=(118, 182, 226),
           pale=(176, 214, 238), glass=(46, 58, 72), rail=(150, 170, 186), red=(214, 70, 46), orange=(232, 96, 40),
           grey=(150, 154, 160), dark=(52, 56, 62), teak=(150, 120, 90), pool=(44, 116, 176),
           slide=(40, 112, 200), clear=(214, 228, 236), funnel=(24, 34, 70), yellow=(238, 196, 40),
           boot=(24, 38, 90))


def bliss_half_width(x, h):
    """Hull half-width at x (from midship, + forward) and height h above the waterline."""
    B2 = BLISS["beam"] / 2
    x, h = np.asarray(x, float), np.asarray(h, float)
    stern, bow = bliss_ends(h)                                      # each height's plan tapers to its own ends:
    bow0 = 52.0                                                     # the bow flares out above the water
    u = np.clip((x - bow0) / (bow - bow0), 0, 1)
    full = np.clip((h - BLISS_FLARE_FROM) / (BLISS_HULL_TOP - BLISS_FLARE_FROM), 0, 1)   # fine at the water, full at deck 7
    f = (1 - u ** (1.3 + 0.6 * full)) ** (0.9 - 0.15 * full)
    s = np.clip((-x - 138.0) / (-stern - 138.0), 0, 1)
    f = f * (1 - 0.12 * s ** 2)
    below = np.clip(-h / BLISS["draft"], 0, 1)                    # bilge and fine entrance under water
    return B2 * f * (1 - 0.06 * below ** 2)


def bliss_ends(h):
    """(stern x, bow x) of the hull at height h above the waterline: raked stem, transom overhang."""
    L2 = BLISS["length"] / 2
    bow = np.interp(h, [-BLISS["draft"], -4.0, 0.0, BLISS_FLARE_FROM, BLISS_HULL_TOP],
                    [L2 - 22.0, L2 - 14.0, L2 - 9.0, L2 - 9.0, L2])
    stern = np.interp(h, [-BLISS["draft"], 0.0, 2.5, 3.0], [-L2 + 20.0, -L2 + 9.0, -L2 + 0.5, -L2])
    return stern, bow


def wyland(x, h):
    """Hull colour of Norwegian Bliss at x (from midship) and h above the waterline: Wyland's ocean on the
    bow (deep blue at the waterline to sky blue at its crest), a blue boot top aft, white above. The
    whales and dolphins are painted over it (WHALES)."""
    c = NCL
    d = BLISS["length"] / 2 - x                                     # metres aft of the stem head
    if h < 0.0:
        return c["boot"]
    top = art_top(d)
    if h > top:
        return c["white"]
    if h > top - 0.6 and d > 70:                                   # wave crest along the boot top
        return c["mid"]
    f = h / max(top, 1e-6)
    return tuple(np.array(c["deep"]) * (1 - f) + np.array(c["light"]) * f)


def art_top(d):
    """Top of the hull art, metres above the waterline, at d metres aft of the stem (photographs)."""
    return np.interp(d, [0, 25, 45, 70, 95, 120, 290, 312, 333.5], [15.5, 14.5, 11.5, 7.0, 3.8, 2.6, 2.6, 4.5, 3.0])


def silhouette(kind):
    """Side-view outline of a humpback, an orca or a dolphin, length 1 from tail (u = 0) to snout (u = 1),
    and its light markings."""
    if kind == "humpback":
        body = [(0.12, 0.02), (0.25, 0.06), (0.45, 0.09), (0.65, 0.10), (0.85, 0.08), (0.97, 0.04), (1.0, 0.0),
                (0.95, -0.05), (0.8, -0.09), (0.6, -0.10), (0.4, -0.08), (0.2, -0.04), (0.12, -0.02)]
        parts = [body, [(0.13, 0.02), (0.04, 0.10), (0.0, 0.14), (0.03, 0.0), (0.0, -0.14), (0.04, -0.10), (0.13, -0.02)],
                 [(0.74, -0.06), (0.56, -0.30), (0.50, -0.34), (0.57, -0.24), (0.67, -0.08)]]
        marks = [[(0.97, -0.03), (0.8, -0.07), (0.6, -0.08), (0.75, -0.045)]]
    else:
        fin = 0.22 if kind == "orca" else 0.12
        body = [(0.1, 0.02), (0.3, 0.07), (0.55, 0.095), (0.8, 0.08), (0.95, 0.04), (1.0, 0.0), (0.97, -0.04),
                (0.8, -0.08), (0.5, -0.085), (0.25, -0.05), (0.1, -0.02)]
        parts = [body, [(0.11, 0.02), (0.03, 0.08), (0.0, 0.11), (0.03, 0.0), (0.0, -0.11), (0.03, -0.08), (0.11, -0.02)],
                 [(0.48, 0.08), (0.44, 0.08 + fin), (0.58, 0.09)], [(0.76, -0.07), (0.68, -0.17), (0.73, -0.07)]]
        marks = ([[(0.80, 0.035), (0.86, 0.045), (0.90, 0.03), (0.84, 0.02)],
                  [(0.95, -0.03), (0.75, -0.07), (0.5, -0.07), (0.65, -0.035)]] if kind == "orca" else [])
    return unary_union([Polygon(p) for p in parts]), [Polygon(m) for m in marks]


# Wyland's bow art as painted: (kind, d of the snout aft of the stem, h of the snout, length, pitch deg, colour)
WHALES = [("humpback", 22.0, 8.6, 30.0, -8.0, "navy"), ("humpback", 52.0, 4.6, 22.0, 6.0, "navy"),
          ("orca", 66.0, 2.4, 9.0, 3.0, "navy"), ("orca", 77.0, 1.6, 8.0, -4.0, "navy"),
          ("orca", 86.0, 1.2, 7.0, 2.0, "navy"),
          ("dolphin", 14.0, 12.4, 4.0, 18.0, "mid"), ("dolphin", 19.0, 13.0, 3.6, 10.0, "mid"),
          ("dolphin", 104.0, 1.3, 3.2, 8.0, "deep")]


def build_cruise(k, tower_scale, b):
    c = NCL
    wl = msl()
    D, pier = dock_deck(PIER66)
    L2, B2 = BLISS["length"] / 2, BLISS["beam"] / 2
    T = BLISS["draft"]
    (ax, ay), (bx, by) = PIER66_FACE
    d = np.array([bx - ax, by - ay])
    d /= np.linalg.norm(d)                                          # along the face, south-east
    out = np.array([d[1], -d[0]])                                   # off the face, into the bay (south-west)
    heading = math.degrees(math.atan2(-d[0], -d[1])) % 360         # bow north-west
    mid = np.array([ax, ay]) + d * (L2 - BLISS_BOW_PAST) + out * (B2 + BLISS_GAP)

    def H(h):
        return wl + h                                               # height above the waterline -> NAVD88

    kit = Kit()
    hD = D - wl
    assert hD < BLISS_FLARE_FROM, "the hull must be wall-sided up to the pier deck"

    def deck(n):
        return 1.7 + 2.9 * (n - 3)                                  # deck n floor, metres above the waterline

    # Hull: keel to deck 7 (h 13.3). Rows are fixed under the water; above it they follow the art (fractions
    # of its local height, its wave crest, then on up to deck 7), so the paint's edges run along rows. The
    # walls above the water are vertical, so the mapping's kink at D needs no row of its own.
    t = np.concatenate([np.linspace(0, 0.06, 6), np.linspace(0.06, 0.62, 76)[1:], np.linspace(0.62, 1.0, 70)[1:]])
    s8, b8 = bliss_ends(8.0)
    d = L2 - (s8 + t * (b8 - s8))
    top = np.clip(art_top(d), 0.8, deck(7) - 0.4)
    crest = top - np.where(d > 70, 0.6, 0.3)
    rows = [np.full_like(t, h) for h in (-T, -T + 2.0, -4.0, -1.0)]
    rows += [crest * f for f in (0.0, 0.2, 0.4, 0.6, 0.8, 1.0)] + [top]
    rows += [top + (deck(7) - top) * f for f in (0.25, 0.5, 0.75, 1.0)]
    above = np.sort(np.column_stack(rows[4:] + [np.full_like(t, BLISS_FLARE_FROM)]), axis=1)   # + where the flare starts
    rows = rows[:4] + list(above.T)
    rings = []
    for h in rows:
        s, bw = bliss_ends(h)
        # above the water the stations stand still (vertical grid lines, so the mapping's kink at D cannot
        # bend a face off its wall); under it they follow the shorter keel
        x = np.clip(s8 + t * (b8 - s8), s, bw) if np.all(h >= 0) else s + t * (bw - s)
        w = np.maximum(bliss_half_width(x, h), 0.02)
        rings.append(np.vstack([np.column_stack([x, -w, H(h)]), np.column_stack([x[::-1], w[::-1], H(h)[::-1]])]))
    kit.loft(rings, lambda p, nrm: wyland(p[0], p[2] - wl), cap_bottom=c["boot"], cap_top=c["teak"])

    def plan(h, xmin=None, xmax=None, inset=0.0, n=150):
        s, bw = bliss_ends(h)
        x = np.linspace(s, bw, n)
        w = np.maximum(bliss_half_width(x, h), 0.2)
        p = Polygon(np.vstack([np.column_stack([x, -w]), np.column_stack([x[::-1], w[::-1]])])).buffer(0)
        if xmin is not None or xmax is not None:
            p = p.intersection(box(-L2 - 5 if xmin is None else xmin, -30, L2 + 5 if xmax is None else xmax, 30))
        return p.buffer(-inset, join_style="mitre") if inset else p

    def front_ellipse(x_front, depth, inset=0.0):
        w0 = float(bliss_half_width(x_front - depth, 20.0)) - inset
        return shapely.affinity.scale(Point(x_front - depth, 0).buffer(1.0, quad_segs=16), depth, w0)

    def rounded_front(p, x_front, depth, inset=0.0):
        """Cut a plan at x_front with an elliptical front `depth` deep."""
        return p.intersection(unary_union([box(-L2 - 5, -30, x_front - depth, 30), front_ellipse(x_front, depth, inset)]))

    x_face = L2 - 46.0                                              # front of the superstructure (photographs)
    boats = [(-118.0 + i * 14.5) for i in range(4)] + [(-36.0 + i * 15.0) for i in range(5)]
    recess = unary_union([box(-126.0, -B2 - 1, -59.0, -B2 + 4.6), box(-126.0, B2 - 4.6, -59.0, B2 + 1),
                          box(-44.0, -B2 - 1, 37.0, -B2 + 4.6), box(-44.0, B2 - 4.6, 37.0, B2 + 1)])

    def art_wall(lo, hi, mid, nrm):
        return wyland(mid[0], (lo + hi) / 2 - wl) if abs(nrm[1]) > 0.2 else c["white"]
    # Deck 7: the forecastle forward (Wyland's art runs up to it), the lifeboat recess aft.
    p7 = plan(deck(7)).difference(recess)
    kit.prism(p7.intersection(box(x_face - 10, -30, L2 + 5, 30)), H(deck(7)), H(deck(8)), SNOW, art_wall,
              cuts=(H(14.2), H(15.2)))
    kit.prism(p7.intersection(box(-L2 - 5, -30, x_face - 10, 30)), H(deck(7)), H(deck(9)), SNOW, c["white"])
    # Superstructure: the forward face, balcony decks 9-15, the bridge, decks 16-17 with the observation lounge.
    kit.prism(rounded_front(plan(deck(8), xmin=-L2 + 3.0), x_face, 9.0).intersection(box(x_face - 10, -30, L2, 30)),
              H(deck(8)), H(deck(9)), SNOW, c["white"])
    def x_aft(n):                                                   # the stern's terraces step forward a deck at a time
        return -L2 + 2.0 + 1.2 * (n - 9)
    sup = rounded_front(plan(deck(9), xmin=x_aft(14)), x_face, 9.0)
    kit.prism(sup, H(deck(9)), H(deck(15)), SNOW, c["white"])
    for n_ in range(9, 14):
        kit.prism(plan(deck(9), xmin=x_aft(n_), xmax=x_aft(14)), H(deck(n_)), H(deck(n_ + 1)), SNOW, c["white"])
    bridge = rounded_front(plan(deck(9), xmin=x_aft(15)), x_face - 5.0, 8.0)
    kit.prism(bridge, H(deck(15)), H(deck(16)), SNOW,
              lambda lo, hi, mid, nrm: c["glass"] if nrm[0] > 0.3 and mid[0] > 0 else c["white"])
    wing = box(x_face - 14.0, -B2 - 1.2, x_face - 9.0, B2 + 1.2)   # bridge wings out past the hull side
    kit.prism(wing, H(deck(15)) + 0.4, H(deck(16)) - 0.2, SNOW,
              lambda lo, hi, mid, nrm: c["glass"] if abs(nrm[1]) > 0.5 else c["white"])
    upper = rounded_front(plan(deck(9), xmin=x_aft(16), inset=1.0), x_face - 9.0, 10.0, inset=1.0)
    kit.prism(upper, H(deck(16)), H(deck(18)), SNOW,
              lambda lo, hi, mid, nrm: c["glass"] if lo >= H(deck(17)) - 1e-6 or (nrm[0] > 0.3 and mid[0] > 60)
              else c["white"], cuts=(H(deck(17)),))
    # Top decks: deck 18 open between the Haven forward and the sports deck, funnel and go-karts aft.
    top18 = H(deck(18))
    kit.prism(box(x_face - 62.0, -14.0, x_face - 20.0, 14.0), top18, H(deck(20)), SNOW,
              lambda lo, hi, mid, nrm: c["glass"] if abs(nrm[1]) > 0.5 else c["white"], cuts=(H(deck(19)),))
    kit.prism(box(-L2 + 14.0, -17.5, -70.0, 17.5), top18, H(deck(19)), c["dark"], c["white"])    # go-kart track
    kit.prism(box(-L2 + 26.0, -11.0, -80.0, 11.0), H(deck(19)), H(deck(19)) + 0.8, SNOW,
              lambda lo, hi, mid, nrm: c["red"])                                                   # infield, kerbs
    kit.prism(box(-70.0, -9.0, -30.0, 9.0), top18, H(deck(19)), SNOW, c["white"])                 # funnel casing
    fx0, fx1 = -60.0, -42.0
    zf0, zf1 = H(deck(19)), H(BLISS["air_draft"] - 6.0)
    fb = np.array([[fx0, -5.5, zf0], [fx1, -5.5, zf0], [fx1, 5.5, zf0], [fx0, 5.5, zf0]])
    ft = np.array([[fx0 - 1.5, -4.6, zf1], [fx1 - 3.0, -4.6, zf1], [fx1 - 3.0, 4.6, zf1], [fx0 - 1.5, 4.6, zf1]])
    kit.loft([fb, ft], lambda p, n: c["funnel"], cap_bottom=c["funnel"], cap_top=c["dark"])
    for px in (-57.5, -54.0, -50.5, -47.0):
        for py in (-2.2, 2.2):
            kit.cyl([px, py, zf1 - 1.0], [px - 0.4, py, zf1 + 2.0], 0.85, rgb=c["dark"])
    for sgn in (-1, 1):                                             # NCL logo panel on each side of the funnel
        y0, y1 = 5.5, 4.6
        za, zb = H(51.5), H(56.5)
        ya = sgn * (y0 + (y1 - y0) * (za - zf0) / (zf1 - zf0) + 0.05)
        yb = sgn * (y0 + (y1 - y0) * (zb - zf0) / (zf1 - zf0) + 0.05)
        kit.quad([[fx0 + 4.0, ya, za], [fx1 - 4.0, ya, za], [fx1 - 5.0, yb, zb], [fx0 + 3.0, yb, zb]],
                 c["mid"], [0, sgn, 0])
    # Pools, the water slides, the forward mast with radomes, the aft radome.
    kit.prism(box(-24.0, -9.0, 4.0, 9.0), top18, top18 + 0.25, c["pool"], c["white"])
    kit.prism(box(14.0, -6.0, 30.0, 6.0), top18, top18 + 0.25, c["pool"], c["white"])
    for cx, cy, r, z0, z1, turns, col in ((-14.0, 8.0, 5.0, top18 + 1.0, H(57.0), 2.2, c["slide"]),
                                          (-6.0, -6.0, 4.0, top18 + 1.0, H(55.0), 1.7, c["clear"]),
                                          (-30.0, 14.5, 4.5, top18 + 4.0, H(54.0), 1.0, c["slide"])):
        a = np.linspace(0, 2 * math.pi * turns, int(18 * turns) + 1)
        pts = np.column_stack([cx + r * np.cos(a), cy + r * np.sin(a), np.linspace(z1, z0, len(a))])
        for p0, p1 in zip(pts[:-1], pts[1:]):
            kit.cyl(p0, p1, 0.75, rgb=col, seg=8)
        kit.cyl([cx, cy, top18], [cx, cy, z1 + 1.0], 0.5, rgb=c["white"], seg=8)
        kit.prism(box(cx - 1.6, cy - 1.6, cx + 1.6, cy + 1.6), z1 - 0.2, z1 + 0.3, SNOW, c["white"])
    mxf = x_face - 34.0
    kit.prism(box(mxf - 3.0, -2.0, mxf + 3.0, 2.0), H(deck(20)), H(57.0), SNOW, c["white"])
    kit.beam([mxf, 0, H(57.0)], [mxf, 0, H(BLISS["air_draft"])], 0.5, 0.5, c["white"])
    kit.beam([mxf, -7.0, H(58.5)], [mxf, 7.0, H(58.5)], 0.6, 0.6, c["white"])
    for sgn in (-1, 1):
        kit.cyl([mxf, sgn * 6.0, H(57.0)], [mxf, sgn * 6.0, H(59.0)], 0.6, rgb=c["white"], seg=8)
        kit.sphere([mxf, sgn * 6.0, H(61.0)], 2.4, c["white"])
    for sgn, zt in ((-1, 54.5), (1, 56.5)):                            # two radomes over the stern
        kit.cyl([-L2 + 24.0, sgn * 9.0, top18], [-L2 + 24.0, sgn * 9.0, H(zt)], 0.7, rgb=c["white"], seg=8)
        kit.sphere([-L2 + 24.0, sgn * 9.0, H(zt + 2.2)], 2.4, c["white"])
    # Lifeboats in the recess (orange canopies, white hulls) on davits.
    for sgn in (-1, 1):
        for bx_ in boats:
            yy = sgn * (B2 - 2.4)
            kit.box(bx_ - 6.0, bx_ + 6.0, yy - 2.1, yy + 2.1, H(deck(7)) + 1.4, H(deck(7)) + 3.0, c["white"])
            kit.box(bx_ - 5.3, bx_ + 5.3, yy - 1.8, yy + 1.8, H(deck(7)) + 3.0, H(deck(7)) + 4.2, c["orange"])
            for dx in (-4.5, 4.5):
                kit.beam([bx_ + dx, sgn * (B2 - 4.6), H(deck(9)) - 0.4], [bx_ + dx, yy, H(deck(9)) - 0.4], 0.35, 0.35,
                         c["grey"])
    # Railings: forecastle, deck 15's ledge, deck 18.
    fc = plan(deck(7), xmin=x_face - 1.0).buffer(-0.3, join_style="mitre")
    kit.rail(np.asarray(fc.exterior.coords)[:, :2], H(deck(8)), c["white"], post=3.0)
    kit.rail(np.asarray(upper.buffer(-0.3, join_style="mitre").exterior.coords)[::2, :2], top18, c["white"], post=4.0)
    # Paint: the helipad, portholes, balconies, forward-face windows, the names.
    hp = Point(L2 - 22.0, 0).buffer(4.5, quad_segs=8).difference(Point(L2 - 22.0, 0).buffer(3.8, quad_segs=8))
    for tri in triangulate(hp):
        V = np.column_stack([tri, np.full(3, H(deck(8)) + 0.03)])
        kit.add(V if np.cross(V[1] - V[0], V[2] - V[0])[2] > 0 else V[::-1], [[0, 1, 2]], c["yellow"], solid=False)
    for sgn in (-1, 1):
        order = (lambda a: a[::-1]) if sgn > 0 else (lambda a: a)   # walk each side with the hull on the left
        xs_s = order(np.linspace(-L2 + 3.0, x_face - 9.0, 120))
        side9 = Side(np.column_stack([xs_s, sgn * bliss_half_width(xs_s, 20.0)]), outward=1)
        xs_u = order(np.linspace(-L2 + 6.0, x_face - 19.0, 120))
        side16 = Side(np.column_stack([xs_u, sgn * (bliss_half_width(xs_u, 20.0) - 1.0)]), outward=1)
        sideh = HullSide(np.linspace(-L2 + 6.0, L2 - 3.0, 160), sgn, lambda x_, z_: bliss_half_width(x_, z_ - wl),
                         z_cuts=(D,))
        for n_ in (4, 5, 6):                                         # portholes, decks 4-6
            sideh.windows(kit, -L2 + 12.0, L2 - 70.0, H(deck(n_) + 1.0), H(deck(n_) + 1.9), 2.8, 1.0, c["glass"])
        for sd, n_, xe in [(side9, n, x_face - 22.0) for n in range(9, 15)] + [(side16, 16, x_face - 30.0)]:
            z0 = H(deck(n_))                                         # balconies: glass doors over glass railings
            x0_ = x_aft(n_) + 0.6 + (1.0 if n_ == 16 else 0.0)       # from the aft end of that deck's terrace
            sd.windows(kit, x0_, xe, z0 + 1.05, z0 + 2.6, 3.4, 3.0, c["glass"])
            sd.windows(kit, x0_, xe, z0 + 0.1, z0 + 1.05, 3.4, 3.0, c["rail"])
        for n_ in range(8, 15):                                      # small windows on the forward face's sides
            side9.windows(kit, x_face - 20.0, x_face - 10.0, H(deck(n_) + 1.0), H(deck(n_) + 2.0), 2.4, 1.0,
                          c["glass"])
        sideh.text(kit, sideh.s_of_x(62.0), H(9.4), 2.3, "NORWEGIAN BLISS", c["navy"])
        sideh.text(kit, sideh.s_of_x(L2 - 28.0), H(13.9), 1.2, "WYLAND", (250, 250, 250), off=0.06)
        for kind, dd, hh, ln, pitch, col in WHALES:                  # Wyland's whales and dolphins
            sil, marks = silhouette(kind)
            for g, rgb, off in [(sil, c[col], 0.06)] + [(m_, c["pale"], 0.09) for m_ in marks]:
                g = shapely.affinity.translate(g, -1.0, 0.0)          # snout at the origin, tail to -x
                g = shapely.affinity.scale(g, ln, ln, origin=(0, 0))
                g = shapely.affinity.rotate(g, pitch, origin=(0, 0))
                g = shapely.affinity.translate(g, L2 - dd, H(hh))
                sideh.shape(kit, g.intersection(box(-L2, H(0.15), L2 - 6.0, H(15.0))), rgb, off)
    ang = np.linspace(-math.pi / 2, math.pi / 2, 33)                 # the rounded forward face
    w0 = float(bliss_half_width(x_face - 9.0, 20.0))
    face = Side(np.column_stack([x_face - 9.0 + 9.0 * np.cos(ang), w0 * np.sin(ang)]), outward=1)
    for n_ in range(9, 15):
        for s0 in np.arange(1.5, face.s[-1] - 2.6, 2.4):
            face.panel(kit, s0, s0 + 1.1, H(deck(n_) + 1.0), H(deck(n_) + 2.0), c["glass"], off=0.08)
    for n_ in range(9, 16):                                          # aft-facing balconies on each terrace
        xa = x_aft(n_) - 0.0
        wt = float(bliss_half_width(xa, 20.0))
        stern = Side([[xa, wt - 1.0], [xa, -wt + 1.0]], outward=1)
        z0 = H(deck(n_))
        for s0 in np.arange(0.6, stern.s[-1] - 3.0, 3.4):
            stern.panel(kit, s0, s0 + 3.0, z0 + 1.05, z0 + 2.6, c["glass"])
            stern.panel(kit, s0, s0 + 3.0, z0 + 0.1, z0 + 1.05, c["rail"])
    wt = float(bliss_half_width(-L2, 8.0))                           # the transom: restaurant windows, the name
    transom = Side([[-L2, wt - 2.0], [-L2, -wt + 2.0]], outward=1)
    transom.panel(kit, 3.0, transom.s[-1] - 3.0, H(deck(7) + 0.4), H(deck(8) + 0.2), c["glass"])
    transom.text(kit, transom.s[-1] / 2, H(10.0), 2.0, "NORWEGIAN BLISS", c["navy"])
    for s0 in np.arange(2.0, transom.s[-1] - 3.0, 2.8):
        transom.panel(kit, s0, s0 + 1.2, H(deck(5) + 1.0), H(deck(5) + 1.9), c["glass"])
    for sgn in (-1, 1):                                              # NCL's whale-tail logo on each stern quarter
        order = (lambda a: a[::-1]) if sgn > 0 else (lambda a: a)
        quarter = HullSide(np.linspace(-L2 + 4.0, -L2 + 60.0, 40), sgn, lambda x_, z_: bliss_half_width(x_, z_ - wl),
                           z_cuts=(D,))
        tail = Polygon([(0.0, 0.0), (-0.35, 0.55), (-0.15, 0.62), (0.05, 0.25), (0.25, 0.62), (0.45, 0.55), (0.1, 0.0),
                        (0.06, -0.9), (-0.02, -0.9)])
        tail = shapely.affinity.translate(shapely.affinity.scale(tail, 4.0, 4.0, origin=(0, 0)), -L2 + 22.0, H(10.0))
        quarter.shape(kit, tail, c["navy"], off=0.06)
        quarter.text(kit, quarter.s_of_x(-L2 + 36.0), H(8.6), 1.4, "NORWEGIAN", c["navy"])

    frame = ship_frame(mid[0], mid[1], heading, k, D)
    faces, wind = finish(kit, frame, "cruise_ship")
    check = placement_check(frame, pier, b)
    info = {
        "glb": "res://assets/cruise_ship.glb", "lidar_check": False,
        "why_not_in_lidar": "no cruise ship was at Pier 66 when the 2021 lidar was flown",
        "scale": 1.0, "ground_plane": [round(float(mid[0]), 2), round(float(mid[1]), 2), 0.0, 0.0, round(D, 3)],
        "vessel": "Norwegian Bliss (Norwegian Cruise Line, Breakaway Plus class, Meyer Werft 2018)",
        "length_m": BLISS["length"], "beam_m": BLISS["beam"], "draft_m": BLISS["draft"],
        "air_draft_m": BLISS["air_draft"], "decks": BLISS["decks"], "deck_height_m": 2.9,
        "heading_deg": round(heading, 2), "midship_en": [round(float(mid[0]), 2), round(float(mid[1]), 2)],
        "berth": "Pier 66 west face, starboard side to, bow north-west",
        "fender_gap_m": BLISS_GAP, "bow_past_pier_corner_m": BLISS_BOW_PAST,
        "waterline_m": round(wl, 3), "waterline_y": round(k * wl, 3), "keel_m": round(wl - T, 2),
        "dock_deck_m": round(D, 3), "dock_deck_y": round(k * D, 3), "dock_osm_id": PIER66,
        "placement_check": check, "faces": faces, "winding": wind,
        "estimates": "deck heights (2.9 m a deck), the plan of the bow and stern, the superstructure's steps, "
                     "the hull art's outline and whales, lifeboat count and spacing, slides and radomes are "
                     "drawn from photographs, not drawings",
        "sources": [
            "Norwegian Bliss: 333.46 m x 41.4 m (moulded 41.5), draft 8.7 m, air draft 66 m, 20 decks, 168,028 GT, "
            "hull art by Wyland: https://en.wikipedia.org/wiki/Norwegian_Bliss",
            "Homeport, 2026 season: Port of Seattle, 2026 Preliminary Cruise Schedule (draft 06.28.2025), Norwegian Bliss "
            "berth 66, 7-day Alaska round trips every Saturday 25 Apr - 3 Oct 2026: "
            "https://www.portseattle.org/sites/default/files/2025-07/2026%20Preliminary%20Schedule%206.28.25.pdf",
            "Berth, orientation and hull art: 'Norwegian Bliss S', 'Norwegian Bliss SE', 'Norwegian Bliss SW', Sea Cow, "
            "CC BY-SA 4.0, 2022-05-28, https://commons.wikimedia.org/wiki/File:Norwegian_Bliss_SE.jpg",
            "'Seattle (WA, USA), Pier 66, Norwegian Bliss -- 2022 -- 1802' and '-- 1794', Dietmar Rabich, CC BY-SA 4.0, "
            "https://commons.wikimedia.org/wiki/File:Seattle_(WA,_USA),_Pier_66,_Norwegian_Bliss_--_2022_--_1802.jpg",
            "Pier 66 deck D: median lidar over OSM Pier 66 (relation 812611); berth face: the OSM outline's south-west side",
        ],
    }
    return info


def placement_check(frame, pier, b):
    """The cruise ship's widest plan (hull, bridge wings) against the pier slab and the buildings near it."""
    L2, B2 = BLISS["length"] / 2, BLISS["beam"] / 2
    x = np.linspace(-L2, L2, 200)
    w = bliss_half_width(x, 20.0) + 0.0
    ring = np.vstack([np.column_stack([x, -w]), np.column_stack([x[::-1], w[::-1]])])
    wing = np.array([[L2 - 60.0, -B2 - 1.2], [L2 - 55.0, -B2 - 1.2], [L2 - 55.0, B2 + 1.2], [L2 - 60.0, B2 + 1.2]])
    hull = Polygon(np.column_stack(frame.en(ring[:, 0], ring[:, 1])))
    wings = Polygon(np.column_stack(frame.en(wing[:, 0], wing[:, 1])))
    ship = unary_union([hull, wings])
    near = b.iloc[b.sindex.query(ship.buffer(60), predicate="intersects")]
    return {"pier_overlap_m2": round(float(ship.intersection(pier).area), 3),
            "hull_to_pier_m": round(float(hull.distance(pier)), 2),
            "bridge_wing_to_pier_m": round(float(wings.distance(pier)), 2),
            "buildings_within_60m": int(len(near)),
            "building_overlap_m2": round(float(sum(ship.intersection(g).area for g in near.geometry)), 3),
            "nearest_building_m": round(float(min((ship.distance(g) for g in near.geometry), default=-1)), 2),
            "seabed": seabed_clearance(hull, pier)}


def seabed_clearance(hull, pier):
    """The bare earth under the hull (1 m DEM; the engine terrain is k times it): the seabed clear of the
    keel, and the cells that are not seabed. The lidar's ground class takes in the pier deck's edge, and
    the DEM's interpolation carries it a few metres past the OSM face, so a strip along the pier side reads
    at deck height there; its width past the face is reported."""
    with rasterio.open(OUT / "dem_1m.tif") as dem:
        win = from_bounds(*hull.bounds, dem.transform).round_offsets().round_lengths()
        a = dem.read(1, window=win, boundless=True, fill_value=NODATA).astype(float)
        tr = dem.window_transform(win)
    m = (rasterize([(hull, 1)], out_shape=a.shape, transform=tr, dtype="uint8") > 0) & (a != NODATA)
    keel, level = msl() - BLISS["draft"], msl()
    high = m & (a > keel)
    I, J = np.nonzero(high)
    E, N = tr.c + J + 0.5, tr.f - I - 0.5
    off = np.array([pier.distance(Point(e, n)) for e, n in zip(E, N)]) if len(I) else np.zeros(0)
    sea = a[m & ~high]
    return {"keel_m": round(keel, 2), "seabed_median_m": round(float(np.median(a[m])), 2),
            "footprint_over_seabed_deeper_than_keel_pct": round(float((~high[m]).mean() * 100), 2),
            "seabed_highest_clear_m": round(float(sea.max()), 2) if sea.size else None,
            "cells_above_keel": int(high.sum()), "of_them_above_water": int((a[high] > level).sum()),
            "their_distance_past_pier_face_m": [round(float(off.min()), 1), round(float(off.max()), 1)] if len(off)
            else None,
            "note": "the cells above the keel are the DEM's deck-height lip past the pier's OSM face (a strip "
                    "along the starboard side, inside the hull); the lidar DSM puts the real deck edge 0-2 m "
                    "past the OSM face, so the 2.5 m fender gap is kept to the real edge"}


# ---------------------------------------------------------------- entry ------

def build(b, k, tower_scale):
    """Ferry and cruise ship glbs; returns (drop, info, paths). No buildings are replaced."""
    drop = np.zeros(len(b), bool)
    ferry, _ = build_ferry(k)
    cruise = build_cruise(k, tower_scale, b)
    info = {"wsf_ferry": ferry, "cruise_ship": cruise}
    return drop, info, ["res://assets/wsf_ferry.glb", "res://assets/cruise_ship.glb"]
