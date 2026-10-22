"""The Amazon Spheres (NBBJ, opened 2018): three intersecting glass-and-steel spheres.

Shape and size come from the 2021 lidar (King County, USGS EPT WA_KingCo_1_2021). Each sphere
was fitted to the full-density returns (the highest first return in every 1 m column on its
shell, soft-L1 least squares; RETURNS_FIT): the central sphere is 40.8 m across, the
north-east one 30.5 m and the south-west one 28.2 m, all three with their centres ~7.5 m above
the street, so the glass comes down to the ground just below the widest point. At build time
the height and radius of each cap are refitted to the 1 m surface (data/out/dsm_1m.tif, 3x3
median) where the survey saw the shell, with the centre kept at the returns' position: the
1 m surface reads every slope ~0.5 m high (each cell is the highest return within ~1.4 m),
and the ray check compares with that surface.

Glass is transparent to the survey's laser at oblique incidence: the returns follow the shell
only where it slopes less than ~52 deg; below that ring the lidar sees the planting and floors
inside. So the model is split at VISIBLE_SLOPE: the caps ("amazon_spheres", lidar-checked)
and the steep sides ("amazon_spheres_sides", the same spheres continued to the ground, reported
with lidar_check False and the reason). Together they are one closed set of spheres.

The frame follows the published geometry: each sphere's steel skeleton is the pentagonal
hexecontahedron (the Catalan solid dual to the snub dodecahedron, 60 congruent pentagons,
92 nodes, 150 edges) projected onto the sphere; heavy tube members run along its 150 edges.
Every pentagon (a "Catalan" in NBBJ's and MKA's terms) is filled with lighter members: a node
at the middle of each edge and an inner pentagon turned 36 deg with a centre node, all tied
together, which makes the web of irregular 2-4 m triangles seen in photographs (20 panes per
pentagon; the three spheres show ~105 pentagons, MKA's count of Catalans, and ~2,000 panes
against the published 2,643). The light members are flat strips on the glass (their sides are
never more than 0.18 m tall), the heavy ones boxes. The 2016-2018 photographs show white-painted
steel over clear glass; in this mid-winter world the glass reads dark (the planting inside, the
grey sky) and the members near the crowns carry a dusting of snow. Where two spheres meet, a
ring beam follows their intersection circle. Everything is painted geometry (node
"..-col"), no facade shader. Heights stretch like every other structure (lidarkit.mapping).
"""
import math

import numpy as np
from scipy.optimize import minimize
from scipy.spatial import ConvexHull
from shapely.geometry import Point
from shapely.ops import unary_union

from config import ROOT
from lidarkit import SNOW, Patch, mapping
from meshkit import export_glb, gx, gz, merge, polys

ASSETS = ROOT / "game" / "assets"
WAY = "868099742"                 # OSM "Amazon.com The Spheres" (the outline of all three)

# Full-density 2021 returns, the highest first return per 1 m column on each shell (soft-L1
# least squares, median |residual| 0.09 / 0.05 / 0.20 m): centre east, north, height (NAVD88)
# and radius, metres.
RETURNS_FIT = [
    ("central", 549635.02, 5273794.61, 37.34, 20.41),
    ("north-east", 549652.34, 5273807.71, 38.08, 15.23),
    ("south-west", 549627.75, 5273777.22, 36.72, 14.12),
]
VISIBLE_SLOPE = 50.0     # deg: the returns follow the glass up to ~52 deg, the split between the two models
PATTERN_TURN = (0.0, 23.0, 47.0)   # deg: each sphere's frame turned about its vertical axis (photos: unaligned)
INNER = 0.52             # inner pentagon nodes: this fraction of the way from a face's centre to its edge midpoints

STEEL = (206, 211, 213)            # white-painted steel under a grey sky (photos)
STEEL_SIDE = (172, 178, 182)
DUST = SNOW                        # snow on the members near the crowns
GLASS = (40, 52, 55)               # clear glass over dark planting, winter light
SEAM = (196, 201, 204)
HEAVY = (0.40, 0.32)               # width, depth (m) of the hexecontahedron edge members
LIGHT = (0.28, 0.18)               # the members inside each pentagon (flat strips)
RING = (0.70, 0.55)                # the beam where two spheres meet

SOURCES = [
    "King County 2021 lidar, full-density returns (USGS EPT WA_KingCo_1_2021, public domain): sphere centres "
    "and radii (RETURNS_FIT); 1 m DSM (data/out/dsm_1m.tif) for the cap heights",
    "OSM way 868099742 'Amazon.com The Spheres' (ODbL): the replaced building row",
    "Wikipedia, 'Amazon Spheres' (CC BY-SA 4.0): three intersecting domes 80-95 ft (24-29 m) tall, 620 short "
    "tons of steel, over 2,600 panes, five-sided panels in a pentagonal hexecontahedron (Catalan solid) pattern, "
    "steel painted white; opened 30 Jan 2018 https://en.wikipedia.org/wiki/Amazon_Spheres",
    "Dezeen, 30 Jan 2018, 'Amazon opens plant-filled Spheres': largest sphere about 90 ft (27 m) tall and 130 ft "
    "(39 m) across, 2,643 panes of clear glass, 620 tons of steel https://www.dezeen.com/2018/01/30/"
    "plant-filled-seattle-spheres-open-amazon-headquarters/",
    "Magnusson Klemencic Associates, 'Amazon in the Regrade, The Spheres': exterior skeleton of curved tube "
    "steel members and plate nodes derived from the 60-sided pentagonal hexecontahedron, the repeating "
    "pentagon called a 'Catalan' https://www.mka.com/projects/amazon-in-the-regrade-the-spheres/",
    "Photo: SounderBruce, 'Amazon Spheres from 6th Avenue, April 2020', CC BY-SA 4.0 "
    "https://commons.wikimedia.org/wiki/File:Amazon_Spheres_from_6th_Avenue,_April_2020.jpg (frame pattern, "
    "glass to the ground)",
    "Photo: Sea Cow, 'Amazon spheres W' and 'Amazon spheres top', 2022, CC BY-SA 4.0 "
    "https://commons.wikimedia.org/wiki/File:Amazon_spheres_W.jpg "
    "https://commons.wikimedia.org/wiki/File:Amazon_spheres_top.jpg (members, intersection rings)",
    "Photo: Onthewings, 'Amazon Spheres 2018', CC0 https://commons.wikimedia.org/wiki/File:Amazon_Spheres_2018.jpg",
]


# ------------------------------------------------------------ the polyhedron ----

def _rot(axis, ang):
    a = np.asarray(axis, float)
    a = a / np.linalg.norm(a)
    K = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]])
    return np.eye(3) + math.sin(ang) * K + (1 - math.cos(ang)) * K @ K


def _icosahedral_group():
    phi = (1 + 5 ** 0.5) / 2
    gens = [_rot((0, 1, phi), 2 * math.pi / 5), _rot((1, 1, 1), 2 * math.pi / 3)]
    G, frontier = [np.eye(3)], [np.eye(3)]
    while frontier:
        new = []
        for g in frontier:
            for h in gens:
                m = h @ g
                if not any(np.abs(m - x).max() < 1e-8 for x in G):
                    G.append(m)
                    new.append(m)
        frontier = new
    assert len(G) == 60
    return np.array(G)


def _faces(X):
    """Convex hull faces of points X with coplanar triangles merged: list of vertex-index cycles."""
    h = ConvexHull(X)
    groups = {}
    for s, eq in zip(h.simplices, h.equations):
        groups.setdefault(tuple(np.round(eq, 6)), set()).update(s.tolist())
    out = []
    for eq, vs in groups.items():
        vs = list(vs)
        n = np.array(eq[:3])
        c = X[vs].mean(0)
        u = X[vs[0]] - c
        u /= np.linalg.norm(u)
        w = np.cross(n, u)
        ang = [math.atan2((X[v] - c) @ w, (X[v] - c) @ u) for v in vs]
        out.append([vs[i] for i in np.argsort(ang)])
    return out


def _edges(faces):
    return {tuple(sorted((f[i], f[(i + 1) % len(f)]))) for f in faces for i in range(len(f))}


def pentagonal_hexecontahedron():
    """Unit-sphere nodes (92) and faces (60 pentagons, node indices counter-clockwise seen from
    outside) of the pentagonal hexecontahedron, one 5-fold axis vertical. Built as the dual of the
    snub dodecahedron: the orbit of one point under the 60 rotations of the icosahedron, the point
    chosen so that every edge of the orbit's hull has the same length."""
    G = _icosahedral_group()

    def orbit(a):
        p = np.array([math.sin(a[0]) * math.cos(a[1]), math.sin(a[0]) * math.sin(a[1]), math.cos(a[0])])
        return G @ p

    def spread(a):
        X = orbit(a)
        L = np.array([np.linalg.norm(X[i] - X[j]) for i, j in _edges(_faces(X))])
        return float(np.std(L) / np.mean(L)) if len(L) == 150 else 1.0
    best = None
    rng = np.random.default_rng(7)
    for _ in range(12):
        r = minimize(spread, rng.uniform([0.2, 0.0], [1.4, 2 * math.pi]), method="Nelder-Mead",
                     options={"xatol": 1e-10, "fatol": 1e-12, "maxiter": 4000})
        if best is None or r.fun < best.fun:
            best = r
    X = orbit(best.x)
    snub = _faces(X)
    assert len(snub) == 92 and best.fun < 1e-6, (len(snub), best.fun)
    nodes = np.array([X[f].mean(0) / np.linalg.norm(X[f].mean(0)) for f in snub])
    faces = []
    for v in range(len(X)):
        around = [i for i, f in enumerate(snub) if v in f]
        c = X[v] / np.linalg.norm(X[v])
        u = nodes[around[0]] - c * (nodes[around[0]] @ c)
        u /= np.linalg.norm(u)
        w = np.cross(c, u)
        ang = [math.atan2(nodes[i] @ w, nodes[i] @ u) for i in around]
        faces.append([around[i] for i in np.argsort(ang)])         # counter-clockwise about the outward c
    deg5 = [i for i in range(len(nodes)) if sum(i in f for f in faces) == 5]
    up = nodes[deg5[0]]
    R = _align(up, np.array([0.0, 0.0, 1.0]))
    return nodes @ R.T, faces


def _align(a, b):
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    v, c = np.cross(a, b), float(a @ b)
    if np.linalg.norm(v) < 1e-12:
        return np.eye(3) if c > 0 else _rot((1, 0, 0), math.pi)
    return _rot(v, math.acos(np.clip(c, -1, 1)))


def subdivide(nodes, faces, f=INNER):
    """Panes and members of every pentagon (20 triangular panes): a node at the middle of each edge,
    an inner pentagon turned 36 deg (its nodes a fraction f toward the edge midpoints) with a node
    at its centre, each inner node tied to its edge's two ends and middle and to the centre.
    Returns (points on the unit sphere, panes as index triples, heavy edges (the hexecontahedron's
    edges, each in two halves), light edges)."""
    pts = [p for p in nodes]
    mid = {}

    def node(p):
        pts.append(p / np.linalg.norm(p))
        return len(pts) - 1
    panes, light, heavy = [], [], set()
    for F in faces:
        O = [pts[i] for i in F]
        c = np.sum(O, 0)
        c /= np.linalg.norm(c)
        inner, mids = [], []
        for i in range(5):
            a, b = F[i], F[(i + 1) % 5]
            key = (min(a, b), max(a, b))
            if key not in mid:
                mid[key] = node(pts[a] + pts[b])
            mids.append(mid[key])
            heavy |= {tuple(sorted((a, mid[key]))), tuple(sorted((mid[key], b)))}
            inner.append(node(c + f * ((O[i] + O[(i + 1) % 5]) / 2 - c)))
        centre = node(c)
        for i in range(5):
            a, b, m, j, jp = F[i], F[(i + 1) % 5], mids[i], inner[i], inner[i - 1]
            panes += [(a, m, j), (m, b, j), (jp, a, j), (jp, j, centre)]
            light += [(a, j), (b, j), (m, j), (jp, j), (centre, j)]
    return np.array(pts), panes, sorted(heavy), light


# ------------------------------------------------------------ clipping ----

def clip_poly(P, planes):
    """Sutherland-Hodgman: convex polygon P (m, 3) against half-spaces n.x >= d."""
    for n, d in planes:
        if len(P) == 0:
            break
        s = P @ n - d
        out = []
        for i in range(len(P)):
            a, b, sa, sb = P[i], P[(i + 1) % len(P)], s[i], s[(i + 1) % len(P)]
            if sa >= 0:
                out.append(a)
            if (sa >= 0) != (sb >= 0):
                out.append(a + (b - a) * (sa / (sa - sb)))
        P = np.array(out)
    return P


def clip_segment(a, b, planes):
    t0, t1 = 0.0, 1.0
    for n, d in planes:
        sa, sb = a @ n - d, b @ n - d
        if sa < 0 and sb < 0:
            return None
        if sa < 0:
            t0 = max(t0, sa / (sa - sb))
        elif sb < 0:
            t1 = min(t1, sa / (sa - sb))
    if t1 - t0 < 1e-3:
        return None
    return a + (b - a) * t0, a + (b - a) * t1


# ------------------------------------------------------------ mesh building ----

class Mesh:
    """Painted triangles in Godot coordinates from true-metre polygons (local east, north, z
    about `origin`), each wound counter-clockwise seen from its outward side."""

    def __init__(self, y, origin):
        self.y, self.o = y, np.asarray(origin, float)
        self.parts = []

    def godot(self, P):
        P = np.asarray(P, float) + self.o
        return np.column_stack([gx(P[:, 0]), self.y(P[:, 0], P[:, 1], P[:, 2]), gz(P[:, 1])])

    def poly(self, P, out, rgb):
        """Convex planar polygon P (true local metres), facing the true direction `out`."""
        P = np.asarray(P, float)
        if len(P) < 3:
            return
        V = self.godot(P)
        c = P.mean(0)
        og = (self.godot([c + 0.05 * out / np.linalg.norm(out)]) - self.godot([c]))[0]
        tri = np.array([[0, i, i + 1] for i in range(1, len(P) - 1)])
        nrm = np.cross(V[tri[:, 1]] - V[tri[:, 0]], V[tri[:, 2]] - V[tri[:, 0]])
        keep = np.linalg.norm(nrm, axis=1) > 1e-9
        tri, nrm = tri[keep], nrm[keep]
        if not len(tri):
            return
        flip = nrm @ og < 0
        tri[flip] = tri[flip][:, ::-1]
        self.parts.append((V, tri, np.tile(np.asarray(rgb, float), (len(V), 1))))

    def beam(self, a, b, out, w, d, top_rgb, side_rgb, sides=True):
        """A member from a to b lying on the glass: an outer face d above it and two sides (the face
        against the glass and the ends are never seen); sides=False: the outer face alone, a strip.
        out: the glass's outward normal."""
        ax = b - a
        L = np.linalg.norm(ax)
        if L < 0.05:
            return
        ax /= L
        u = out - ax * (out @ ax)
        u /= np.linalg.norm(u)
        v = np.cross(u, ax)
        h = w / 2
        a0, a1, b0, b1 = a - v * h, a + v * h, b - v * h, b + v * h
        self.poly([a0 + u * d, a1 + u * d, b1 + u * d, b0 + u * d], u, top_rgb)
        if sides:
            self.poly([a1, b1, b1 + u * d, a1 + u * d], v, side_rgb)
            self.poly([a0, a0 + u * d, b0 + u * d, b0], -v, side_rgb)

    def mesh(self):
        return merge(self.parts)


def dust(rgb, up):
    """Steel with snow on members whose outer face looks up (up = its normal's vertical part)."""
    t = float(np.clip((up - 0.45) / 0.35, 0.0, 1.0))
    return tuple(np.array(rgb, float) * (1 - t) + np.array(DUST, float) * t)


def pane_colour(p, up, rng):
    g = np.array(GLASS, float) + rng.normal(0, 3.0) + np.array([4.0, 6.0, 8.0]) * up
    return tuple(np.clip(g, 0, 255))


# ------------------------------------------------------------ the model ----

def fit_caps(P, fits, others_pad=1.0):
    """Each sphere raised to the 1 m surface where the survey sees its shell (slope under
    VISIBLE_SLOPE - 5 deg, away from the other spheres): the size and centre stay those of the
    returns, the height takes the surface's median offset (its slope bias, ~0.5 m)."""
    E, N = P.centres()
    out = []
    for k, (_, e, n, z, R) in enumerate(fits):
        r = np.hypot(E - e, N - n)
        sel = r < R * math.sin(math.radians(VISIBLE_SLOPE - 5))
        for j, (_, e2, n2, z2, R2) in enumerate(fits):
            if j != k:
                sel &= np.hypot(E - e2, N - n2) > R2 + others_pad
        res = P.dsm[sel] - (z + np.sqrt(R * R - r[sel] ** 2))
        dz = float(np.median(res))
        out.append((e, n, z + dz, R, int(sel.sum()), float(np.median(np.abs(res - dz)))))
    return out


def build(b, k, tower_scale):
    rows = (b.osm_way_id == WAY).to_numpy()
    osm = unary_union(list(b.geometry[rows]))
    P = Patch(osm.buffer(12).bounds, pad=8)
    caps = fit_caps(P, RETURNS_FIT)
    S = [(e, n, z, R) for e, n, z, R, _, _ in caps]
    # ground footprint: each sphere's circle where it meets the bare earth under it
    discs = []
    for e, n, z, R in S:
        g = float(np.median(P.dem[P.mask(Point(e, n).buffer(R))]))
        rg = math.sqrt(max(R * R - (g - z) ** 2, 1.0))
        discs.append(Point(e, n).buffer(rg, 64))
    area = unary_union(discs)
    G, s, y, ybot, top = mapping(P, area, k, tower_scale)
    origin = np.array([S[0][0], S[0][1], 0.0])
    C = [np.array([e, n, z]) - origin for e, n, z, R in S]
    Rs = [R for _, _, _, R in S]
    e0, n0, de, dn, z0 = G.plane
    ground_plane = (np.array([-de, -dn, 1.0]), z0 - de * (e0 - origin[0]) - dn * (n0 - origin[1]) - 2.0)

    unit, faces = pentagonal_hexecontahedron()
    pts, panes, heavy, light = subdivide(unit, faces)
    caps_m, sides_m = Mesh(y, origin), Mesh(y, origin)
    rng = np.random.default_rng(11)
    counts = []
    for i, (c, R) in enumerate(zip(C, Rs)):
        Rz = _rot((0, 0, 1), math.radians(PATTERN_TURN[i]))
        X = c + R * (pts @ Rz.T)
        planes = [ground_plane]
        for j, (c2, R2) in enumerate(zip(C, Rs)):
            D = np.linalg.norm(c2 - c)
            if j != i and D < R + R2:
                # keep this sphere's side of the radical plane of the two spheres
                nrm = c - c2
                planes.append((nrm, (c @ c - c2 @ c2 - R * R + R2 * R2) / 2))
        z_split = c[2] + R * math.cos(math.radians(VISIBLE_SLOPE))
        halves = [(caps_m, planes + [(np.array([0, 0, 1.0]), z_split)]),
                  (sides_m, planes + [(np.array([0, 0, -1.0]), -z_split)])]
        n_panes = 0
        for mesh, pl in halves:
            for t in panes:
                Q = clip_poly(X[list(t)], pl)
                if len(Q) >= 3:
                    out = Q.mean(0) - c
                    mesh.poly(Q, out, pane_colour(Q.mean(0), out[2] / np.linalg.norm(out), rng))
                    n_panes += mesh is caps_m
            for edges, (w, d), full in ((heavy, HEAVY, True), (light, LIGHT, False)):
                for a, bb in edges:
                    seg = clip_segment(X[a], X[bb], pl)
                    if seg is None:
                        continue
                    pa, pb = seg
                    out = (pa + pb) / 2 - c
                    out /= np.linalg.norm(out)
                    mesh.beam(pa, pb, out, w, d, dust(STEEL, out[2]), STEEL_SIDE, sides=full)
        counts.append(n_panes)
    # ring beams where two spheres meet: their intersection circle, split like the shells
    rings = []
    for i in range(len(C)):
        for j in range(i + 1, len(C)):
            D = np.linalg.norm(C[j] - C[i])
            if D >= Rs[i] + Rs[j]:
                continue
            ax = (C[j] - C[i]) / D
            a = (D * D + Rs[i] ** 2 - Rs[j] ** 2) / (2 * D)
            r = math.sqrt(Rs[i] ** 2 - a * a)
            cc = C[i] + ax * a
            u = np.cross(ax, [0, 0, 1.0])
            u /= np.linalg.norm(u)
            v = np.cross(ax, u)
            ang = np.linspace(0, 2 * math.pi, 49)
            ring = [cc + r * (math.cos(t) * u + math.sin(t) * v) for t in ang]
            rings.append((i, j, float(r)))
            for p0, p1 in zip(ring[:-1], ring[1:]):
                for mesh, half in ((caps_m, (np.array([0, 0, 1.0]), None)), (sides_m, (np.array([0, 0, -1.0]), None))):
                    zs = max(C[i][2] + Rs[i] * math.cos(math.radians(VISIBLE_SLOPE)),
                             C[j][2] + Rs[j] * math.cos(math.radians(VISIBLE_SLOPE)))
                    pl = [ground_plane, (half[0], zs if half[0][2] > 0 else -zs)]
                    seg = clip_segment(p0, p1, pl)
                    if seg is None:
                        continue
                    pa, pb = seg
                    out = (pa + pb) / 2 - cc
                    out -= ax * (out @ ax)
                    out /= np.linalg.norm(out)
                    mesh.beam(pa - out * 0.25, pb - out * 0.25, out, *RING, dust(SEAM, out[2]), STEEL_SIDE)

    mc, ms = caps_m.mesh(), sides_m.mesh()
    f_caps, f_sides = ASSETS / "amazon_spheres.glb", ASSETS / "amazon_spheres_sides.glb"
    export_glb({"amazon_spheres-col": mc}, f_caps)
    export_glb({"amazon_spheres_sides-col": ms}, f_sides)
    rings_out = [[[round(x, 2), round(v, 2)] for x, v in np.asarray(p.exterior.coords)] for p in polys(area.buffer(0.5))]
    ground = float(b.base[rows].min())
    measured = {
        "spheres": [{"name": nm, "centre_en": [round(e, 2), round(n, 2)],
                     "returns_fit": {"centre_z_m": rz, "radius_m": rR, "diameter_m": round(2 * rR, 2),
                                     "diameter_ft": round(2 * rR / 0.3048)},
                     "dsm_cap_fit": {"centre_z_m": round(z, 2), "raised_m": round(z - rz, 2), "cells": cells,
                                     "median_abs_residual_m": round(med, 2)},
                     "top_m": round(z + R, 2), "top_above_lowest_ground_m": round(z + R - ground, 1),
                     "pattern_turn_deg": PATTERN_TURN[i], "cap_panes": counts[i]}
                    for i, ((nm, _, _, rz, rR), (e, n, z, R, cells, med)) in enumerate(zip(RETURNS_FIT, caps))],
        "intersections": [{"spheres": [RETURNS_FIT[i][0], RETURNS_FIT[j][0]], "ring_radius_m": round(r, 2)}
                          for i, j, r in rings],
        "lowest_ground_m": round(ground, 2), "footprint_m2": round(area.area),
        "lidar_sees_shell_below_slope_deg": 52, "split_slope_deg": VISIBLE_SLOPE,
        "frame": {"nodes": int(len(unit)), "pentagons": len(faces), "edges": len(heavy),
                  "panes_per_pentagon": 20, "inner_fraction": INNER},
    }
    caps_info = {
        "glb": "res://assets/amazon_spheres.glb", "lidar_check": True, "scale": s, "ground_plane": G.plane,
        "osm_way": WAY, "replaced_rows": int(rows.sum()), "faces": int(len(mc.faces)),
        "measured": measured,
        "published": {"largest_height_ft": 90, "largest_diameter_ft": 130, "heights_ft": [80, 95],
                      "steel_short_tons": 620, "panes": 2643, "opened": "2018-01-30"},
        "tree_drop": rings_out,
        "sources": SOURCES,
    }
    sides_info = {
        "glb": "res://assets/amazon_spheres_sides.glb", "lidar_check": False, "scale": s,
        "ground_plane": G.plane, "faces": int(len(ms.faces)),
        "why_not_in_lidar": f"the survey's laser passes through glass steeper than ~52 deg (no shell returns there), "
                            f"so the spheres below the {VISIBLE_SLOPE:.0f} deg ring continue the lidar-fitted caps",
        "dimensions": {"spheres_m": [{"name": nm, "radius_m": round(R, 2), "centre_z_m": round(z, 2)}
                                     for (nm, *_), (e, n, z, R, _, _) in zip(RETURNS_FIT, caps)],
                       "from": "the cap fits of amazon_spheres (same spheres), cut by the ground plane"},
        "sources": SOURCES[:1] + SOURCES[2:],
    }
    info = {"amazon_spheres": caps_info, "amazon_spheres_sides": sides_info}
    return rows, info, [caps_info["glb"], sides_info["glb"]]
