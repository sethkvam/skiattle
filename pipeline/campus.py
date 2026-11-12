"""The heart of the University of Washington campus: Red Square and the Liberal Arts Quadrangle.

Buildings (one glb each, so each keeps the city's own stretch, config.structure_scale of its
height) replace their extruded OSM footprints. Each is cut from the King County 2021 lidar
(data/out/dsm_1m.tif, 3x3 median) on a grid turned to the building's long axis:

  roof    the lidar heights over the OSM outline, split into planes (RANSAC, 0.2 m) so flat
          decks, slate slopes and skylights come out as clean facets with sharp steps;
          small features off every plane (chimneys, dormers, lanterns) stay as lidar blocks.
  walls   the OSM outline from below the exaggerated ground up to the roof edge, in the
          photographed materials (brick, cast stone, concrete) with string courses, copings
          and plinths at the heights photographs show.
  detail  windows, buttresses, pinnacles, entrances and figures as thin solids on the walls,
          laid out per building from photographs (bay widths, floor heights, window shapes).

Red Square (OSM relation 7779519) is painted brick red on the terrain with its granite
bands; its three brick monoliths are lidar-measured solids, Barnett Newman's Broken Obelisk
is built to MoMA's published dimensions. The Quad's Yoshino cherries stand at their OSM and
lidar positions with lidar heights and crown widths, in bloom (the user's request; the rest of
the map is winter), replacing the lidar trees there.

Drumheller Fountain ("Frosh Pond", the 1909 exposition's Geyser Basin) at the head of Rainier
Vista is water a rider skims (rider.gd): its surface at the lidar's water level in its own glb
(drumheller_fountain_water, the dark lake material), the cast-stone capstone round it and a ring
of paving as drumheller_fountain-col, on the circle the full-density 2021 returns give, and
terrain_fills(k) lowering the terrain inside the wall to the floor (the published volume over the
water's area) and under the capstone and paving ring to just below the paving. The basin is a
structure on the paving: the water and the floor keep their true depth under it, so the capstone
stands 0.69 m over the water as it does. Its jets are off: the fountain runs from April to the last home football game.

Heights: Godot y = E(G(e, n)) + s (z - G(e, n)) per model (lidarkit.mapping), so
64_verify_models.ray_check can undo it with the model's "scale" and "ground_plane".
"""
import math

import geopandas as gpd
import numpy as np
import shapely
import shapely.affinity
from scipy import ndimage
from scipy.spatial import ConvexHull
from shapely.geometry import LineString, Point, Polygon, box
from shapely.geometry.polygon import orient
from shapely.ops import unary_union

from config import CRS, OUT, ROOT, WORK, engine_y, true_z
from lidarkit import SNOW, Patch, mapping
from meshkit import export_glb, flat_mesh, gx, gz, merge, polys, prism, triangulate
from meshkit import godot_xyz as godot

ASSETS = ROOT / "game" / "assets"


# ------------------------------------------------------------- geometry -----

class Frame:
    """Building-aligned coordinates: a along the outline's longest rectangle side, b across
    (a turned 90 degrees counter-clockwise, so the frame keeps the map's handedness)."""

    def __init__(self, area, angle=None):
        r = np.asarray(area.minimum_rotated_rectangle.exterior.coords)[:4]
        if angle is None:
            sides = [r[(i + 1) % 4] - r[i] for i in range(4)]
            d = max(sides, key=np.linalg.norm)
            angle = math.atan2(d[1], d[0])
        self.u = np.array([math.cos(angle), math.sin(angle)])
        self.v = np.array([-self.u[1], self.u[0]])
        self.o = r.mean(0)
        self.angle = angle

    def local(self, e, n):
        de, dn = np.asarray(e, float) - self.o[0], np.asarray(n, float) - self.o[1]
        return de * self.u[0] + dn * self.u[1], de * self.v[0] + dn * self.v[1]

    def world(self, a, b):
        a, b = np.asarray(a, float), np.asarray(b, float)
        return self.o[0] + a * self.u[0] + b * self.v[0], self.o[1] + a * self.u[1] + b * self.v[1]

    def to_local(self, g):
        return shapely.transform(g, lambda xy: np.column_stack(self.local(xy[:, 0], xy[:, 1])))

    def to_world(self, g):
        return shapely.transform(g, lambda xy: np.column_stack(self.world(xy[:, 0], xy[:, 1])))


def outward(V, F):
    """Wind each face of a closed convex solid away from its centre."""
    F = np.asarray(F).copy()
    c = V.mean(0)
    nrm = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    flip = (nrm * (V[F].mean(1) - c)).sum(1) < 0
    F[flip] = F[flip][:, ::-1]
    return F


def convex(points, rgb):
    """Closed convex solid (Godot coordinates) round `points`, wound outward."""
    P = np.asarray(points, float)
    keep, idx = np.unique(ConvexHull(P).simplices, return_inverse=True)
    V = P[keep]
    F = outward(V, idx.reshape(-1, 3))
    return V, F, np.tile(rgb, (len(V), 1))


def plate(p0, d, out, uv, yfun, rgb, off=0.06):
    """Flat convex polygon on a wall: uv = (along d from p0, true height z) pairs, set `off`
    metres out along the wall's outward normal `out`; faces outward. yfun(e, n, z) -> Godot y."""
    uv = np.asarray(uv, float)
    en = p0 + np.outer(uv[:, 0], d) + out * off
    V = godot(en[:, 0], en[:, 1], yfun(en[:, 0], en[:, 1], uv[:, 1]))
    F = np.array([[0, i, i + 1] for i in range(1, len(uv) - 1)])
    nrm = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    flip = nrm @ np.array([out[0], 0.0, -out[1]]) < 0
    F[flip] = F[flip][:, ::-1]
    return V, F, np.tile(rgb, (len(V), 1))


def block(p0, d, out, s0, s1, z0, z1, depth, yfun, rgb, back=0.0):
    """Box on a wall: from s0 to s1 along d, true heights z0..z1 (scalars or (s0, s1) pairs),
    standing `depth` metres proud of the wall (from `back` behind it)."""
    z0, z1 = np.broadcast_to(z0, 2), np.broadcast_to(z1, 2)
    pts = []
    for t, (za, zb) in ((s0, (z0[0], z1[0])), (s1, (z0[1], z1[1]))):
        for o in (-back, depth):
            p = p0 + d * t + out * o
            pts += [(p[0], p[1], za), (p[0], p[1], zb)]
    pts = np.array(pts)
    return convex(godot(pts[:, 0], pts[:, 1], yfun(pts[:, 0], pts[:, 1], pts[:, 2])), rgb)


# ------------------------------------------------------------ lidar roof -----

def fit_plane(a, b, z):
    A = np.column_stack([a, b, np.ones(len(a))])
    coef, *_ = np.linalg.lstsq(A, z, rcond=None)
    return coef


MAX_ROOF_SLOPE = math.tan(math.radians(65.0))     # steeper lidar "planes" are wall blur


def roof_planes(A, B, Z, valid, tol=0.2, min_cells=10, iters=400, max_planes=60, seed=3):
    """Split a gridded roof into planes. RANSAC on local triples (a seed cell and two free cells
    within 3 cells of it): the plane with most inliers among the unassigned cells wins; each of
    its connected inlier patches of at least min_cells gets its own least-squares plane
    (z = c0 a + c1 b + c2). Returns labels (-1 = no plane) and the plane coefficients."""
    rng = np.random.default_rng(seed)
    ni, nj = Z.shape
    labels = np.full(Z.shape, -1)
    planes = []
    free = valid.copy()
    tried = np.zeros(Z.shape, bool)
    for _ in range(3 * max_planes):
        if len(planes) >= max_planes:
            break
        idx = np.argwhere(free & ~tried)
        if len(idx) < min_cells:
            break
        s0 = idx[rng.integers(len(idx), size=iters)]
        T = np.stack([s0] + [s0 + rng.integers(-3, 4, size=(iters, 2)) for _k in range(2)], 1)
        ok = ((T >= 0) & (T < [ni, nj])).all((1, 2))
        T = np.clip(T, 0, [ni - 1, nj - 1])
        ok &= free[T[..., 0], T[..., 1]].all(1)
        M = np.stack([A[T[..., 0], T[..., 1]], B[T[..., 0], T[..., 1]], np.ones((iters, 3))], -1)
        ok &= np.abs(np.linalg.det(M)) > 0.5
        if not ok.any():
            tried[tuple(idx[rng.integers(len(idx), size=min(len(idx), 20))].T)] = True
            continue
        coef = np.linalg.solve(M[ok], Z[T[ok][..., 0], T[ok][..., 1]][..., None])[..., 0]
        coef = coef[np.hypot(coef[:, 0], coef[:, 1]) <= MAX_ROOF_SLOPE]
        if not len(coef):
            continue
        fa, fb, fz = A[free], B[free], Z[free]
        n_in = (np.abs(fa[None] * coef[:, :1] + fb[None] * coef[:, 1:2] + coef[:, 2:] - fz[None]) < tol).sum(1)
        best, best_n = coef[n_in.argmax()], int(n_in.max())
        if best_n < min_cells:
            break
        for _k in range(2):                                        # refine on all its inliers
            m = free & (np.abs(A * best[0] + B * best[1] + best[2] - Z) < tol)
            if m.sum() >= 3:
                best = fit_plane(A[m], B[m], Z[m])
        m = free & (np.abs(A * best[0] + B * best[1] + best[2] - Z) < tol)
        lab, n = ndimage.label(m)
        sizes = ndimage.sum(m, lab, range(1, n + 1))
        took = False
        for k_, sz in enumerate(sizes, 1):
            if sz < min_cells:
                continue
            sel = lab == k_
            c = fit_plane(A[sel], B[sel], Z[sel])
            if math.hypot(c[0], c[1]) > MAX_ROOF_SLOPE:
                continue
            labels[sel] = len(planes)
            planes.append(c)
            free &= ~sel
            took = True
        if not took:
            tried |= m                                             # scattered or too steep: no plane here
    return labels, planes


def grow(labels, planes, A, B, Z, valid, tol):
    """Unassigned cells next to a plane join it while within tol of it."""
    P = np.array(planes) if planes else np.zeros((0, 3))
    for _ in range(50):
        if not len(P):
            break
        free = valid & (labels < 0)
        if not free.any():
            break
        changed = False
        for di, dj in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            nl = np.full(labels.shape, -1)
            src = labels[max(di, 0):labels.shape[0] + min(di, 0), max(dj, 0):labels.shape[1] + min(dj, 0)]
            nl[max(-di, 0):labels.shape[0] + min(-di, 0), max(-dj, 0):labels.shape[1] + min(-dj, 0)] = src
            cand = free & (nl >= 0) & (labels < 0)
            if not cand.any():
                continue
            c = P[nl[cand]]
            ok = np.abs(c[:, 0] * A[cand] + c[:, 1] * B[cand] + c[:, 2] - Z[cand]) < tol
            ii = np.argwhere(cand)[ok]
            if len(ii):
                labels[tuple(ii.T)] = nl[cand][ok]
                changed = True
        if not changed:
            break
    return labels


def merge_planes(labels, planes, A, B, Z, tol=0.12):
    """Neighbouring planes that agree within tol over both their cells become one plane."""
    if len(planes) < 2:
        return labels, planes
    P = [np.asarray(p) for p in planes]
    parent = list(range(len(P)))

    def root(i):
        while parent[i] != i:
            i = parent[i]
        return i
    adj = set()
    for di, dj in ((0, 1), (1, 0)):
        a, b = labels[:labels.shape[0] - di, :labels.shape[1] - dj], labels[di:, dj:]
        m = (a >= 0) & (b >= 0) & (a != b)
        adj |= set(zip(a[m].tolist(), b[m].tolist()))
    for i, j in sorted(adj):
        ri, rj = root(i), root(j)
        if ri == rj:
            continue
        cells = (labels == i) | (labels == j)
        a, b = A[cells], B[cells]
        zi = P[ri][0] * a + P[ri][1] * b + P[ri][2]
        zj = P[rj][0] * a + P[rj][1] * b + P[rj][2]
        if np.abs(zi - zj).max() < tol:
            parent[rj] = ri
    roots = sorted({root(i) for i in range(len(P))})
    remap = {r: k for k, r in enumerate(roots)}
    new = np.where(labels >= 0, np.array([remap[root(i)] for i in range(len(P))] + [-1])[labels], -1)
    out = []
    for r in roots:
        sel = new == remap[r]
        out.append(fit_plane(A[sel], B[sel], Z[sel]) if sel.sum() >= 3 else P[r])
    return new, out


class Roof:
    """A roof on a building-aligned grid: per cell either a plane (index into planes) or the
    cell's own lidar height. height(a, b, cell) evaluates the cell's surface."""

    def __init__(self, P, area, frame, cell=1.0, open_w=2, tol=0.2, edge=1.0, Zsrc=None):
        self.f, self.cell = frame, cell
        loc = frame.to_local(area)
        a0, b0, a1, b1 = loc.bounds
        self.a0, self.b0 = math.floor(a0 / cell) * cell, math.floor(b0 / cell) * cell
        nj, ni = int(math.ceil((a1 - self.a0) / cell)), int(math.ceil((b1 - self.b0) / cell))
        jj, ii = np.meshgrid(np.arange(nj), np.arange(ni))
        self.A = self.a0 + (jj + 0.5) * cell                    # cell centres, local
        self.B = self.b0 + (ii + 0.5) * cell
        X0, Y0 = self.a0 + jj * cell, self.b0 + ii * cell
        boxes = shapely.box(X0.ravel(), Y0.ravel(), X0.ravel() + cell, Y0.ravel() + cell)
        shapely.prepare(loc)
        self.inside = shapely.contains(loc, boxes).reshape(ni, nj)
        self.touch = shapely.intersects(loc, boxes).reshape(ni, nj)
        self.loc, self.boxes = loc, boxes.reshape(ni, nj)
        Zl = raw_heights(P, area, open_w) if Zsrc is None else Zsrc
        E, N = frame.world(self.A, self.B)
        self.Z = Z = P.sample(Zl, E, N)
        A, B = self.A, self.B
        # The lidar (1 m, 3x3 median) blurs the outer metre or so of every roof into its wall:
        # planes are found on the cells further in, and the edge cells extend the nearest plane.
        d_edge = shapely.distance(shapely.points(A.ravel(), B.ravel()), loc.boundary).reshape(ni, nj)
        core = self.touch & (d_edge >= edge)
        labels, planes = roof_planes(A, B, Z, core, tol=tol)
        labels = grow(labels, planes, A, B, Z, core, 1.5 * tol)
        labels, planes = merge_planes(labels, planes, A, B, Z)
        # Cells off every plane: connected blobs become blocks at their median height (chimneys,
        # dormers, lanterns) unless that is within 0.5 m of the plane round them.
        self.block_z = np.full(Z.shape, np.nan)
        if planes:
            Pc = np.array(planes)
            has = labels >= 0
            _, near = ndimage.distance_transform_edt(~has, return_indices=True)
            nl = labels[tuple(near)]
            blobs, nb = ndimage.label(core & ~has)
            for k_ in range(1, nb + 1):
                sel = blobs == k_
                zc = Pc[nl[sel]]
                res = np.median(Z[sel] - (zc[:, 0] * A[sel] + zc[:, 1] * B[sel] + zc[:, 2]))
                if abs(res) < 0.5 or sel.sum() < 2:
                    labels[sel] = nl[sel]
                else:
                    self.block_z[sel] = float(np.median(Z[sel]))
            edge_cells = self.touch & ~core
            has = labels >= 0
            _, near = ndimage.distance_transform_edt(~has, return_indices=True)
            labels[edge_cells] = labels[tuple(near)][edge_cells]
        else:
            self.block_z[self.touch] = float(np.median(Z[self.touch]))
        self.labels, self.planes = labels, planes

    def z(self, i, j, a, b):
        """True height of cell (i, j)'s surface at local (a, b)."""
        L = self.labels[i, j]
        if L < 0:
            zb = self.block_z[i, j]
            return np.full(np.shape(a), self.Z[i, j] if np.isnan(zb) else zb)
        c = self.planes[L]
        return c[0] * np.asarray(a) + c[1] * np.asarray(b) + c[2]

    def cell_of(self, a, b):
        j = np.clip(((np.asarray(a) - self.a0) / self.cell).astype(int), 0, self.A.shape[1] - 1)
        i = np.clip(((np.asarray(b) - self.b0) / self.cell).astype(int), 0, self.A.shape[0] - 1)
        return i, j

    def slope_deg(self, i, j):
        L = self.labels[i, j]
        if L < 0:
            return 0.0
        c = self.planes[L]
        return math.degrees(math.atan(math.hypot(c[0], c[1])))

    def mesh(self, yfun, roof_colour, step_rgb, feature_rgb=None):
        """Roof faces (up), runs of same-plane cells merged along a, plus vertical steps between
        neighbouring cells whose surfaces part by more than 2 cm."""
        f, cell = self.f, self.cell
        V, C = [], []
        ni, nj = self.A.shape

        def tri_up(pa, pb, pz, rgb):
            e, n = f.world(pa, pb)
            W = godot(e, n, yfun(e, n, pz))
            nrm = np.cross(W[1] - W[0], W[2] - W[0])
            if nrm[1] < 0:
                W = W[::-1]
            V.append(W)
            C.append(np.tile(rgb, (3, 1)))

        for i in range(ni):
            j = 0
            while j < nj:
                if not self.touch[i, j]:
                    j += 1
                    continue
                if self.inside[i, j]:
                    k_ = j
                    while (k_ + 1 < nj and self.inside[i, k_ + 1] and self.labels[i, k_ + 1] == self.labels[i, j]
                           and self.labels[i, j] >= 0):
                        k_ += 1
                    a_lo, a_hi = self.a0 + j * cell, self.a0 + (k_ + 1) * cell
                    b_lo, b_hi = self.b0 + i * cell, self.b0 + (i + 1) * cell
                    qa = np.array([a_lo, a_hi, a_hi, a_lo])
                    qb = np.array([b_lo, b_lo, b_hi, b_hi])
                    qz = self.z(i, j, qa, qb)
                    rgb = roof_colour(self.slope_deg(i, j), float(qz.mean()))
                    tri_up(qa[[0, 1, 2]], qb[[0, 1, 2]], qz[[0, 1, 2]], rgb)
                    tri_up(qa[[0, 2, 3]], qb[[0, 2, 3]], qz[[0, 2, 3]], rgb)
                    j = k_ + 1
                    continue
                piece = self.boxes[i, j].intersection(self.loc)
                rgb = None
                for p in polys(piece):
                    for t in triangulate(p):
                        tz = self.z(i, j, t[:, 0], t[:, 1])
                        rgb = rgb if rgb is not None else roof_colour(self.slope_deg(i, j), float(tz.mean()))
                        tri_up(t[:, 0], t[:, 1], tz, rgb)
                j += 1
        # Steps between neighbouring cells, facing the lower side.
        for di, dj in ((0, 1), (1, 0)):
            for i in range(ni - di):
                for j in range(nj - dj):
                    i2, j2 = i + di, j + dj
                    if not (self.touch[i, j] and self.touch[i2, j2]):
                        continue
                    if self.labels[i, j] == self.labels[i2, j2] and self.labels[i, j] >= 0:
                        continue
                    if dj:                                        # shared edge at a = a0 + (j+1) cell
                        ea = np.array([self.a0 + (j + 1) * cell] * 2)
                        eb = np.array([self.b0 + i * cell, self.b0 + (i + 1) * cell])
                    else:
                        ea = np.array([self.a0 + j * cell, self.a0 + (j + 1) * cell])
                        eb = np.array([self.b0 + (i + 1) * cell] * 2)
                    seg = LineString(np.column_stack([ea, eb])).intersection(self.loc)
                    if seg.is_empty or seg.length < 1e-3:
                        continue
                    sa, sb = np.asarray(seg.coords if seg.geom_type == "LineString" else
                                        max(seg.geoms, key=lambda g: g.length).coords).T[:, [0, -1]]
                    z1, z2 = self.z(i, j, sa, sb), self.z(i2, j2, sa, sb)
                    if np.abs(z1 - z2).max() < 0.02:
                        continue
                    hi_first = (z1 - z2).mean() > 0                # cell 1 higher: face toward cell 2
                    e, n = f.world(sa, sb)
                    yt, yb = (yfun(e, n, np.maximum(z1, z2)), yfun(e, n, np.minimum(z1, z2)))
                    W = np.array([godot(e[:1], n[:1], yb[:1])[0], godot(e[1:], n[1:], yb[1:])[0],
                                  godot(e[1:], n[1:], yt[1:])[0], godot(e[:1], n[:1], yt[:1])[0]])
                    toward = np.array([dj, di], float) * (1 if hi_first else -1)   # local direction to the lower cell
                    out = toward[0] * f.u + toward[1] * f.v
                    nrm = np.cross(W[1] - W[0], W[2] - W[0])
                    order = [0, 1, 2, 0, 2, 3]
                    if nrm @ np.array([out[0], 0.0, -out[1]]) < 0:
                        order = [0, 2, 1, 0, 3, 2]
                    V.append(W[order])
                    hi = (i, j) if hi_first else (i2, j2)
                    feat = self.labels[hi] < 0 and feature_rgb is not None
                    C.append(np.tile(feature_rgb if feat else step_rgb, (6, 1)))
        V = np.vstack(V)
        return V, np.arange(len(V)).reshape(-1, 3), np.vstack(C)

    def edge_heights(self, p, q, n_out):
        """Pieces of the outline edge p -> q (east/north) split where it crosses the grid, each with
        the true roof height at both ends from the cell just inside: [(p_i, q_i, z_p, z_q)]."""
        f = self.f
        pa, pb = f.local(*p)
        qa, qb = f.local(*q)
        ts = [0.0, 1.0]
        for c0, c1, o in ((pa, qa, self.a0), (pb, qb, self.b0)):
            if abs(c1 - c0) > 1e-9:
                k0, k1 = sorted(((c0 - o) / self.cell, (c1 - o) / self.cell))
                for k_ in range(math.ceil(k0), math.floor(k1) + 1):
                    t = (o + k_ * self.cell - c0) / (c1 - c0)
                    if 1e-6 < t < 1 - 1e-6:
                        ts.append(t)
        ts = np.unique(ts)
        out_l = np.array([n_out @ f.u, n_out @ f.v])
        res = []
        for t0, t1 in zip(ts[:-1], ts[1:]):
            tm = (t0 + t1) / 2
            ma, mb = pa + (qa - pa) * tm - out_l[0] * 0.05, pb + (qb - pb) * tm - out_l[1] * 0.05
            i, j = self.cell_of(ma, mb)
            sa = np.array([pa + (qa - pa) * t0, pa + (qa - pa) * t1])
            sb = np.array([pb + (qb - pb) * t0, pb + (qb - pb) * t1])
            zz = self.z(int(i), int(j), sa, sb)
            res.append((t0, t1, float(zz[0]), float(zz[1]), (int(i), int(j))))
        # merge runs on the same plane
        merged = []
        for r in res:
            if merged and merged[-1][4] is not None and self.labels[merged[-1][4]] == self.labels[r[4]] \
                    and self.labels[r[4]] >= 0:
                m = merged[-1]
                merged[-1] = (m[0], r[1], m[2], r[3], m[4])
            else:
                merged.append(r)
        return merged


def raw_heights(P, area, open_w=2):
    """The unfiltered 1 m lidar surface on P's window (sharper roof edges than the 3x3 median),
    cells off the area set to their nearest inside cell, features narrower than open_w opened out."""
    import rasterio
    from rasterio.windows import from_bounds
    with rasterio.open(OUT / "dsm_1m.tif") as src:
        w = from_bounds(P.e0, P.n0 - P.shape[0], P.e0 + P.shape[1], P.n0, src.transform).round_offsets().round_lengths()
        Z = src.read(1, window=w, boundless=True, fill_value=-9999.0).astype(float)
    Z[Z == -9999.0] = P.dsm[Z == -9999.0]
    from lidarkit import fill_nearest
    Z = fill_nearest(Z, P.mask(area))
    return ndimage.grey_opening(Z, size=(open_w, open_w)) if open_w > 1 else Z


def outline_edges(area):
    """(p, q, outward normal) for every edge of every ring of the area (exterior CCW, holes CW)."""
    out = []
    for poly in polys(orient(area, 1.0) if area.geom_type == "Polygon" else area):
        poly = orient(poly, 1.0)
        for ring in [poly.exterior] + list(poly.interiors):
            r = np.asarray(ring.coords)[:, :2]
            for p, q in zip(r[:-1], r[1:]):
                d = q - p
                L = np.linalg.norm(d)
                if L < 1e-6:
                    continue
                out.append((p, q, np.array([d[1], -d[0]]) / L))
    return out


def walls(roof, area, yfun, ybot, bands):
    """Outline walls from ybot up to the roof edge. bands: [(true height z, rgb)] ascending: the wall
    below z takes rgb; [(-1, rgb)] entries with negative z are measured down from the roof edge."""
    V, C = [], []
    for p, q, nrm in outline_edges(area):
        d = q - p
        for t0, t1, za, zb, _ in roof.edge_heights(p, q, nrm):
            e = np.array([p[0] + d[0] * t0, p[0] + d[0] * t1])
            n = np.array([p[1] + d[1] * t0, p[1] + d[1] * t1])
            top = yfun(e, n, np.array([za, zb]))
            lo = np.array([ybot, ybot], float)
            for zb_, rgb in bands:
                hi = yfun(e, n, np.array([za, zb]) + zb_) if zb_ < 0 else yfun(e, n, np.full(2, zb_))
                hi = np.minimum(np.maximum(hi, lo), top)
                if (hi - lo).max() > 1e-3:
                    W = np.array([[gx(e[0]), lo[0], gz(n[0])], [gx(e[1]), lo[1], gz(n[1])],
                                  [gx(e[1]), hi[1], gz(n[1])], [gx(e[0]), hi[0], gz(n[0])]])
                    V.append(W[[0, 1, 2, 0, 2, 3]])
                    C.append(np.tile(rgb, (6, 1)))
                lo = hi
    V = np.vstack(V)
    return V, np.arange(len(V)).reshape(-1, 3), np.vstack(C)


# ------------------------------------------------------------- facades ------

def pointed(s, w, z0, z1, seg=4):
    """Two-centred (equilateral) pointed window w wide, sill z0, apex z1: uv polygon, convex."""
    rise = 0.866 * w
    zs = max(z1 - rise, z0 + 0.2)
    r = w
    left = [(s + w / 2 + r * math.cos(t), zs + (z1 - zs) / rise * r * math.sin(t))
            for t in np.linspace(math.pi, 2 * math.pi / 3, seg + 1)]
    right = [(2 * s - x, z) for x, z in left]
    return [(s - w / 2, z0), (s + w / 2, z0)] + right + left[::-1][1:-1] + [left[0]]


def tudor(s, w, z0, z1):
    """Flattened (Tudor) pointed head: rectangle with a shallow point, convex."""
    h = min(0.25 * w, (z1 - z0) * 0.3)
    return [(s - w / 2, z0), (s + w / 2, z0), (s + w / 2, z1 - h), (s, z1), (s - w / 2, z1 - h)]


def rect(s, w, z0, z1):
    return [(s - w / 2, z0), (s + w / 2, z0), (s + w / 2, z1), (s - w / 2, z1)]


SHAPES = {"rect": rect, "pointed": pointed, "tudor": tudor}


def window(parts, p0, d, out, s, w, z0, z1, shape, yfun, glass, trim=None, frame=0.18, mullions=0, mrgb=None):
    """A window plate (glass) in a cast-stone surround (trim), optionally split by mullions."""
    f = SHAPES[shape]
    if trim is not None:
        parts.append(plate(p0, d, out, f(s, w + 2 * frame, z0 - frame, z1 + frame), yfun, trim, off=0.05))
    parts.append(plate(p0, d, out, f(s, w, z0, z1), yfun, glass, off=0.09))
    if mullions and trim is not None:
        for k in range(1, mullions + 1):
            sm = s - w / 2 + w * k / (mullions + 1)
            top = z1 - (0.866 * w if shape == "pointed" else 0.0) * 0.6
            parts.append(plate(p0, d, out, rect(sm, 0.12, z0, top), yfun, mrgb or trim, off=0.11))


def edge_runs(roof, p, q, nrm):
    """Lowest roof-edge height (true m) along an outline edge."""
    return min(min(za, zb) for _, _, za, zb, _ in roof.edge_heights(p, q, nrm))


def dress(parts, area, roof, yfun, ground, spec, skip=()):
    """Windows, buttresses, string courses and copings along every outline edge long enough for a
    bay. spec keys: bay, rows [(z0, z1, w, shape, mullions)], heights above the edge's ground
    (ground(e, n), true m); glass, trim, wall; plinth (z of a stone base course); strings [z];
    coping (depth of the stone band under the roof edge); buttress (w, d) at the bay lines;
    min_edge; margin."""
    bay, margin = spec.get("bay", 3.6), spec.get("margin", 1.2)
    for idx, (p, q, nrm) in enumerate(outline_edges(area)):
        d = q - p
        L = float(np.linalg.norm(d))
        d = d / L
        if L < spec.get("min_edge", 4.0) or any(f(p, q, nrm) for f in skip):
            continue
        s_mid = np.linspace(0.5, L - 0.5, max(2, int(L)))
        en = p + np.outer(s_mid, d)
        g = float(np.median(ground(en[:, 0], en[:, 1])))
        top = edge_runs(roof, p, q, nrm)
        h = top - g
        if h < 3.0:
            continue
        n = max(1, int(round((L - 2 * margin) / bay)))
        b_ = (L - 2 * margin) / n
        tr, gl = spec["trim"], spec["glass"]
        for k_ in range(n):
            s = margin + (k_ + 0.5) * b_
            for z0, z1, w, shape, mull in spec.get("rows", []):
                if g + z1 > top - spec.get("eave_gap", 0.8) or w > b_ - 0.5:
                    continue
                window(parts, p, d, nrm, s, w, g + z0, g + z1, shape, yfun, gl, tr, frame=spec.get("frame", 0.18),
                       mullions=mull)
        if spec.get("gables") and n >= 4:
            every, gw, rise = spec["gables"]
            off = (n % every) // 2 + every // 2
            for k_ in range(off, n, every):
                s = margin + (k_ + 0.5) * b_
                pts = []
                for o in (-1.4, 0.12):
                    for ss, zz in ((s - gw / 2, top - 0.6), (s + gw / 2, top - 0.6), (s, top + rise)):
                        en_ = p + d * ss + nrm * o
                        pts.append((en_[0], en_[1], zz))
                pts = np.array(pts)
                parts.append(convex(godot(pts[:, 0], pts[:, 1], yfun(pts[:, 0], pts[:, 1], pts[:, 2])), spec["wall"]))
                for side in (-1, 1):                                    # stone copings up the gable's edges
                    a0 = np.array([s + side * (gw / 2 + 0.1), top - 0.7])
                    a1 = np.array([s, top + rise + 0.25])
                    q_ = []
                    for o in (-1.4, 0.2):
                        for (ss, zz), dz in ((a0, 0.0), (a1, 0.0), (a0, -0.35), (a1, -0.35)):
                            en_ = p + d * ss + nrm * o
                            q_.append((en_[0], en_[1], zz + dz))
                    q_ = np.array(q_)
                    parts.append(convex(godot(q_[:, 0], q_[:, 1], yfun(q_[:, 0], q_[:, 1], q_[:, 2])), tr))
                parts.append(plate(p, d, nrm, tudor(s, 1.3, top - 0.2, top + rise - 1.1), yfun, gl, off=0.2))
        if spec.get("buttress") and L >= 2 * bay:
            bw, bd = spec["buttress"]
            for k_ in range(n + 1):
                s = margin + k_ * b_
                zt = top - spec.get("buttress_drop", 1.5)
                parts.append(block(p, d, nrm, s - bw / 2, s + bw / 2, g - 3.0, zt, bd, yfun, spec["wall"]))
                parts.append(block(p, d, nrm, s - bw / 2 - 0.05, s + bw / 2 + 0.05, zt - 0.35, zt, bd + 0.08, yfun, tr))
        bands = []
        if spec.get("plinth"):
            bands.append((g - 3.0, g + spec["plinth"], 0.10))
        for zs in spec.get("strings", []):
            if g + zs < top - 1.0:
                bands.append((g + zs - 0.15, g + zs + 0.15, 0.14))
        if spec.get("coping"):
            bands.append((top - spec["coping"], top + 0.05, 0.12))
        for z0, z1, dep in bands:
            parts.append(block(p, d, nrm, 0.0, L, z0, z1, dep, yfun, tr))


# ------------------------------------------------------------ buildings -----

def mix(a, b, t):
    return tuple(int(round(x + (y - x) * t)) for x, y in zip(a, b))


GLASS = (40, 48, 58)
DOOR = (52, 40, 34)
SUZ_CAST = (214, 196, 182)        # Suzzallo's pinkish terra cotta
SUZ_BRICK = (170, 116, 82)        # Suzzallo's tapestry brick between the Reading Room windows
SUZ_SLATE = (112, 132, 128)       # green-grey slate (MK03217, Martin Kraft)
QUAD_BRICK = (134, 84, 68)        # the Quad's red-brown tapestry brick (HMPinnsvinet, Joe Mabel, Cody Logan)
QUAD_CAST = (206, 196, 188)       # its pinkish-grey cast stone
QUAD_SLATE = (100, 122, 112)      # green-grey slate
GERB_STONE = (196, 188, 178)      # Gerberding Hall's cast stone (Ken Lund, Chetsford)
KANE_CONCRETE = (198, 188, 170)   # Kane Hall's board-formed concrete (Ikiwaner)
ODEGAARD_BRICK = (172, 114, 80)   # Odegaard and the Red Square monoliths (Joe Mabel)
MEANY_BRICK = (156, 84, 62)
ROOF_GREY = (118, 120, 122)

# Collegiate Gothic of the Quad (Raitt, Savery, Miller ...): grouped three-light windows in cast-stone
# surrounds, a stone base course and string course, a stone parapet, gabled wall dormers on the
# long fronts rising through the slate.
GOTHIC_ROWS = [(0.9, 3.3, 2.4, "rect", 2), (4.3, 7.1, 2.4, "rect", 2), (8.1, 10.9, 2.4, "rect", 2),
               (11.9, 14.2, 2.0, "tudor", 1)]
GOTHIC = dict(bay=4.4, rows=GOTHIC_ROWS, plinth=1.0, strings=[3.8], coping=0.7, eave_gap=0.9, frame=0.28,
              gables=(3, 3.4, 3.2))

# Per building: OSM selection, materials (sRGB, from photographs and NAIP), facade layout.
# "wall_bands": walls() bands [(true z: >0 above the building's ground, <0 below the roof edge), rgb].
BUILDINGS = {
    "suzzallo_library": dict(
        select=("name", "Suzzallo Library"), wall=SUZ_BRICK, trim=SUZ_CAST, roof=SUZ_SLATE, feature=SUZ_SLATE,
        wall_bands=[(9.0, SUZ_CAST), (-1.2, SUZ_BRICK), (1e9, SUZ_CAST)],
        dress=dict(bay=4.2, rows=[(1.4, 6.0, 2.2, "pointed", 1), (9.6, 15.5, 2.2, "pointed", 1)], plinth=1.2,
                   strings=[8.6], coping=1.0, buttress=(0.8, 0.5), eave_gap=1.0)),
    "kane_hall": dict(
        select=("way", ["26447597"]), wall=(168, 106, 74), trim=KANE_CONCRETE, roof=ROOF_GREY, feature=KANE_CONCRETE,
        wall_bands=[(-2.2, (168, 106, 74)), (1e9, KANE_CONCRETE)],
        dress=dict(bay=5.0, rows=[(6.4, 12.2, 3.2, "rect", 1)], coping=2.2, eave_gap=2.0)),
    "odegaard_library": dict(
        select=("way", ["26447602"]), wall=ODEGAARD_BRICK, trim=(190, 182, 168), roof=ROOF_GREY, feature=(190, 182, 168),
        wall_bands=[(-1.4, ODEGAARD_BRICK), (1e9, (190, 182, 168))],
        dress=dict(bay=3.4, rows=[(0.4, 3.6, 2.4, "rect", 1), (5.0, 7.4, 2.4, "rect", 1), (9.0, 11.4, 2.4, "rect", 1),
                                  (13.0, 15.4, 2.4, "rect", 1)], strings=[4.3, 8.3, 12.3], coping=1.4,
                   buttress=(0.6, 0.45), buttress_drop=1.4, eave_gap=1.6)),
    "gerberding_hall": dict(
        select=("way", ["1491155050"]), wall=GERB_STONE, trim=mix(GERB_STONE, (255, 255, 255), 0.25), roof=QUAD_SLATE,
        feature=GERB_STONE, wall_bands=[(-0.8, GERB_STONE), (1e9, mix(GERB_STONE, (255, 255, 255), 0.25))],
        dress=dict(GOTHIC, bay=3.6), pinnacles=True),
    "meany_hall": dict(
        select=("way", ["26447608"]), wall=MEANY_BRICK, trim=(184, 176, 164), roof=ROOF_GREY, feature=(70, 112, 122),
        wall_bands=[(-0.8, MEANY_BRICK), (1e9, (184, 176, 164))],
        dress=dict(bay=6.0, rows=[(0.3, 4.2, 4.4, "rect", 2)], coping=0.8, min_edge=8.0)),
    "savery_hall": dict(select=("way", ["26447622"]), wall=QUAD_BRICK, trim=QUAD_CAST, roof=QUAD_SLATE, dress=GOTHIC),
    "raitt_hall": dict(select=("way", ["26447626"]), wall=QUAD_BRICK, trim=QUAD_CAST, roof=QUAD_SLATE, dress=GOTHIC),
    "miller_hall": dict(select=("way", ["160546650"]), wall=QUAD_BRICK, trim=QUAD_CAST, roof=QUAD_SLATE, dress=GOTHIC),
    "gowen_hall": dict(select=("way", ["118781382"]), wall=QUAD_BRICK, trim=QUAD_CAST, roof=QUAD_SLATE, dress=GOTHIC),
    "smith_hall": dict(select=("way", ["118781383"]), wall=QUAD_BRICK, trim=QUAD_CAST, roof=QUAD_SLATE, dress=GOTHIC),
    "music_building": dict(select=("way", ["26447631"]), wall=QUAD_BRICK, trim=QUAD_CAST, roof=QUAD_SLATE, dress=GOTHIC),
    "art_building": dict(select=("way", ["26447635"]), wall=QUAD_BRICK, trim=QUAD_CAST, roof=QUAD_SLATE, dress=GOTHIC),
    "thomson_hall": dict(select=("way", ["30896795"]), wall=QUAD_BRICK, trim=QUAD_CAST, roof=QUAD_SLATE, dress=GOTHIC),
}
STEEP = 35.0        # roofs steeper than this (true degrees) show their slate under a dusting of snow


def select(b, spec):
    kind, val = spec["select"]
    if kind == "name":
        return (b["name"] == val).to_numpy()
    return b.osm_way_id.isin(val).to_numpy()


class Site:
    """One building: its outline, lidar window, mapping (Godot y of true z), frame and roof."""

    def __init__(self, b, spec, k, tower_scale):
        self.hit = select(b, spec)
        rows = b[self.hit]
        self.area = unary_union([g.buffer(0) for g in rows.geometry]).buffer(0)
        self.area = max(polys(self.area), key=lambda p: p.area) if self.area.geom_type != "Polygon" else self.area
        self.area = orient(Polygon(self.area.exterior.coords, [r.coords for r in self.area.interiors
                                                                if Polygon(r).area > 20]).simplify(0.15), 1.0)
        self.P = Patch(self.area.bounds)
        self.G, self.s, self.y, self.ybot, self.top = mapping(self.P, self.area, k, tower_scale)
        self.frame = Frame(self.area, spec.get("angle"))
        self.roof = Roof(self.P, self.area, self.frame, cell=spec.get("cell", 1.0), open_w=spec.get("open_w", 2))
        ring = np.asarray(self.area.exterior.coords)
        self.g0 = float(np.median(self.P.sample(self.P.dem, ring[:, 0], ring[:, 1])))
        self.ids = sorted({str(i) for i in rows.osm_way_id.dropna()})

    def ground(self, e, n):
        return self.P.sample(self.P.dem, e, n)


def building(name, spec, b, k, tower_scale):
    S = Site(b, spec, k, tower_scale)
    snow, slate = np.array(SNOW, float), np.array(mix(spec["roof"], SNOW, 0.3), float)

    def roof_colour(slope, z):
        return snow if slope < STEEP else slate
    parts = [S.roof.mesh(S.y, roof_colour, spec.get("step", spec["trim"]), spec.get("feature", spec["roof"]))]
    bands = [((S.g0 + z) if z > 0 and z < 1e8 else z, rgb) for z, rgb in
             spec.get("wall_bands", [(-spec["dress"].get("coping", 0.7), spec["wall"]), (1e9, spec["trim"])])]
    parts.append(walls(S.roof, S.area, S.y, S.ybot, bands))
    d = dict(spec["dress"], wall=spec["wall"], trim=spec["trim"], glass=spec.get("glass", GLASS))
    skip = []
    extra = SPECIAL.get(name)
    if extra is not None:
        skip = extra(parts, S, spec)
    dress(parts, S.area, S.roof, S.y, S.ground, d, skip=skip)
    if spec.get("pinnacles"):
        parts += tower_pinnacles(S, spec)
    mesh = merge(parts)
    info = {"glb": f"res://assets/{name}.glb", "lidar_check": True, "scale": round(S.s, 4),
            "ground_plane": [round(float(v), 4) for v in S.G.plane], "osm_way_ids": S.ids,
            "osm_relation": "2955450" if spec["select"][0] == "name" else None,
            "replaced_rows": int(S.hit.sum()), "top_m": round(S.top, 2), "ground_m": round(S.g0, 2),
            "roof_planes": len(S.roof.planes), "faces": int(len(mesh.faces))}
    return mesh, S, info


def tower_pinnacles(S, spec):
    """Pinnacles at the corners of the highest lidar block (a Gothic tower's parapet)."""
    R = S.roof
    bz = np.where(np.isnan(R.block_z), -1e9, R.block_z)
    if bz.max() < S.g0 + 8:
        return []
    m = bz > bz.max() - 1.0
    lab, n = ndimage.label(m)
    big = np.argmax(ndimage.sum(m, lab, range(1, n + 1))) + 1
    cells = np.argwhere(lab == big)
    a = R.a0 + (cells[:, 1] + 0.5) * R.cell
    bb = R.b0 + (cells[:, 0] + 0.5) * R.cell
    zt = float(np.median(bz[lab == big]))
    out = []
    for ca, cb in ((a.min(), bb.min()), (a.min(), bb.max()), (a.max(), bb.min()), (a.max(), bb.max())):
        e, n_ = S.frame.world(ca, cb)
        base = S.y(e, n_, zt)
        tip = S.y(e, n_, zt + 3.2)
        r = 0.45
        pts = [godot([e + r * dx], [n_ + r * dy], [base])[0] for dx, dy in ((1, 1), (1, -1), (-1, -1), (-1, 1))]
        pts.append(godot([e], [n_], [tip])[0])
        out.append(convex(np.array(pts), spec["trim"]))
    return out


def facing(S, bearing, tol=25.0, min_len=10.0):
    """Outline edges whose outward normal points within tol degrees of `bearing` (from north)."""
    out = []
    for p, q, nrm in outline_edges(S.area):
        b_ = math.degrees(math.atan2(nrm[0], nrm[1])) % 360
        if abs((b_ - bearing + 180) % 360 - 180) <= tol and np.linalg.norm(q - p) >= min_len:
            out.append((p, q, nrm))
    return out


def same_edge(edges):
    keys = [(tuple(np.round(p, 3)), tuple(np.round(q, 3))) for p, q, _ in edges]
    return lambda p, q, nrm: (tuple(np.round(p, 3)), tuple(np.round(q, 3))) in keys


def figure(p, d, out, s, z0, yfun, rgb):
    """A simplified standing figure on a corbel, with a pointed canopy over it (Suzzallo's niches)."""
    parts = [block(p, d, out, s - 0.4, s + 0.4, z0 - 0.35, z0, 0.75, yfun, rgb)]
    body = []
    for zz, hw, dep in ((z0, 0.26, 0.45), (z0 + 1.3, 0.3, 0.5), (z0 + 1.55, 0.13, 0.45), (z0 + 1.9, 0.12, 0.42)):
        for sg in (-1, 1):
            for o in (0.15, dep):
                en = p + d * (s + sg * hw) + out * o
                body.append((en[0], en[1], zz))
    body = np.array(body)
    parts.append(convex(godot(body[:, 0], body[:, 1], yfun(body[:, 0], body[:, 1], body[:, 2])), rgb))
    can = []
    for sg in (-1, 1):
        for o in (0.0, 0.85):
            en = p + d * (s + sg * 0.5) + out * o
            can.append((en[0], en[1], z0 + 2.2))
    en = p + d * s + out * 0.4
    can.append((en[0], en[1], z0 + 3.4))
    can = np.array(can)
    parts.append(convex(godot(can[:, 0], can[:, 1], yfun(can[:, 0], can[:, 1], can[:, 2])), rgb))
    return parts


def gable_hood(p, d, out, s, w, z0, z1, depth, yfun, rgb):
    pts = []
    for o in (0.0, depth):
        for (ss, zz) in ((s - w / 2, z0), (s + w / 2, z0), (s, z1)):
            en = p + d * ss + out * o
            pts.append((en[0], en[1], zz))
    pts = np.array(pts)
    return convex(godot(pts[:, 0], pts[:, 1], yfun(pts[:, 0], pts[:, 1], pts[:, 2])), rgb)


def pinnacle(p, d, out, s, z0, z1, w, depth, yfun, rgb):
    pts = []
    for ss in (s - w / 2, s + w / 2):
        for o in (0.0, depth):
            en = p + d * ss + out * o
            pts.append((en[0], en[1], z0))
    en = p + d * s + out * depth / 2
    pts.append((en[0], en[1], z1))
    pts = np.array(pts)
    return convex(godot(pts[:, 0], pts[:, 1], yfun(pts[:, 0], pts[:, 1], pts[:, 2])), rgb)


def suzzallo_west(parts, S, spec):
    """The Reading Room front on Red Square (Bebb and Gould, 1926), from photographs: a cast-stone
    arcade of eleven pointed bays, the middle three the entrance portals under gabled hoods; above
    it the Reading Room's tall two-light pointed windows between buttresses that rise into
    pinnacles over the parapet; terra cotta figures in canopied niches on the buttresses."""
    edges = facing(S, 280.0, tol=15.0, min_len=40.0)
    tr = SUZ_CAST
    for p, q, nrm in edges:
        d = q - p
        L = float(np.linalg.norm(d))
        d /= L
        en = p + np.outer(np.linspace(1, L - 1, 30), d)
        g = float(np.median(S.ground(en[:, 0], en[:, 1])))
        top = edge_runs(S.roof, p, q, nrm)
        y = S.y
        m, nb = 3.0, 11
        bw = (L - 2 * m) / nb
        parts.append(plate(p, d, nrm, rect(L / 2, L, g - 2.0, g + 8.8), y, tr, off=0.03))   # cast-stone base storey
        for kk in range(nb):
            s = m + (kk + 0.5) * bw
            portal = kk in (4, 5, 6)
            if portal:
                parts.append(plate(p, d, nrm, pointed(s, 3.8, g, g + 7.4), y, tr, off=0.06))
                parts.append(plate(p, d, nrm, pointed(s, 3.2, g, g + 6.9), y, DOOR, off=0.1))
                parts.append(gable_hood(p, d, nrm, s, bw - 0.5, g + 7.4, g + 11.2, 0.9, y, tr))
                parts += figure(p, d, nrm + 0.0, s, g + 4.2, y, tr)
            else:
                window(parts, p, d, nrm, s, 3.2, g + 1.4, g + 7.2, "pointed", y, (70, 78, 86), tr, frame=0.25,
                       mullions=1, mrgb=tr)
            window(parts, p, d, nrm, s, 3.3, g + 9.8, top - 2.2, "pointed", y, GLASS, tr, frame=0.3, mullions=1)
            parts.append(plate(p, d, nrm, rect(s, 3.3, g + 14.6, g + 14.9), y, tr, off=0.12))    # transom
        for kk in range(nb + 1):
            s = m + kk * bw
            wide = kk in (0, nb)
            w_ = 1.6 if wide else 0.9
            parts.append(block(p, d, nrm, s - w_ / 2, s + w_ / 2, g - 2.0, top + 1.6, 0.8 if wide else 0.6, y, tr))
            parts.append(pinnacle(p, d, nrm, s, top + 1.6, top + (6.5 if wide else 4.6), w_, 0.8 if wide else 0.6, y, tr))
            if 0 < kk < nb:
                parts += figure(p, d, nrm, s, g + 15.6, y, tr)
        parts.append(block(p, d, nrm, 0.0, L, top - 1.0, top + 0.9, 0.35, y, tr))           # pierced parapet
        parts.append(block(p, d, nrm, 0.0, L, g + 8.4, g + 9.0, 0.25, y, tr))               # string course
    return [same_edge(edges)]


def kane_portico(parts, S, spec):
    """Kane Hall's front on Red Square (Walker McGough Foltz Lyerla, 1971): a concrete portico of
    full-height piers in front of a dark ground-floor colonnade and the tall glazing of the
    lecture-hall lobbies, under a deep concrete attic (Ikiwaner, Cody Logan)."""
    edges = facing(S, 207.0, tol=12.0, min_len=15.0)
    c = KANE_CONCRETE
    for p, q, nrm in edges:
        d = q - p
        L = float(np.linalg.norm(d))
        d /= L
        en = p + np.outer(np.linspace(1, L - 1, 20), d)
        g = float(np.median(S.ground(en[:, 0], en[:, 1])))
        top = edge_runs(S.roof, p, q, nrm)
        y = S.y
        n = max(1, int(round(L / 6.0)))
        bw = L / n
        parts.append(plate(p, d, nrm, rect(L / 2, L, g - 2.0, g + 5.6), y, (40, 38, 38), off=0.03))
        for kk in range(n):
            s = (kk + 0.5) * bw
            window(parts, p, d, nrm, s, bw - 1.8, g + 6.6, top - 2.6, "rect", y, GLASS, c, frame=0.15, mullions=1)
        for kk in range(n + 1):
            s = min(max(kk * bw, 0.5), L - 0.5)
            parts.append(block(p, d, nrm, s - 0.5, s + 0.5, g - 2.0, top - 0.1, 1.5, y, c))
        parts.append(block(p, d, nrm, 0.0, L, top - 2.3, top + 0.05, 1.7, y, c))
        parts.append(block(p, d, nrm, 0.0, L, g + 5.6, g + 6.4, 0.9, y, c))
    return [same_edge(edges)]


SPECIAL = {"suzzallo_library": suzzallo_west, "kane_hall": kane_portico}


# ------------------------------------------------------------ Red Square ----

RS_BRICK = (146, 84, 70)          # Red Square's brick (photographs; NAIP shows its granite bands)
RS_BAND = (172, 168, 160)
RS_STEPS = (160, 158, 152)        # granite steps and landings
MONOLITH_BRICK = (156, 96, 70)
CORTEN = (98, 54, 36)             # weathered Cor-ten steel
CONCRETE = (186, 182, 174)
MONOLITH_WAYS = ["445398675", "445398676", "445398677"]
MONO_SHRINK = 1.0   # the first-return lidar spreads a tower top over the cells its walls partly cover
# Granite bands across the square, traced from NAIP (Hough lines on the bright paving): spokes from
# the bench square at its centre to the monoliths, Kane Hall, Suzzallo's steps, Rainier Vista and
# the west steps, and the edges of the east and west steps.
RS_BANDS = [[(551838, 5278282), (551893, 5278325)], [(551840, 5278281), (551892, 5278292)],
            [(551842, 5278274), (551896, 5278252)], [(551834, 5278283), (551802, 5278294)],
            [(551832, 5278286), (551827, 5278318)], [(551878, 5278308), (551896, 5278298)],
            [(551801.5, 5278247), (551803.5, 5278290)], [(551895, 5278246), (551899.5, 5278268)]]
BENCH_WAYS = ["932429007", "932429008", "932429009", "932429010"]
# Broken Obelisk (Barnett Newman, designed 1963, this cast 1967, installed 1971): MoMA's cast is
# 749.9 x 318.8 x 318.8 cm; its audio guide gives a pyramid 10 1/2 ft high on a 10 1/2 ft square
# base and an obelisk rising 15 ft more, the two meeting at a point just over 2 in square.
OBELISK = dict(base=3.188, pyramid_h=3.20, total_h=7.75, shaft_top=1.00, shaft_bottom=0.80, tip_h=0.80,
               pad=7.0, pad_h=0.40)


def ring_list(g):
    return [[[round(float(x), 2), round(float(y), 2)] for x, y in np.asarray(p.exterior.coords)[:-1]]
            for p in polys(g) if p.area > 0.5]


def red_square_paint(mp):
    """Brick paving, granite bands and the stone steps (Suzzallo's front, Kane's front, the west
    stairs down to the George Washington statue), cleared of snow."""
    rs = mp[mp.osm_id == "7779519"].geometry.iloc[0]
    bands = unary_union([LineString(l).buffer(0.9, cap_style="flat") for l in RS_BANDS]).intersection(rs.buffer(1))
    steps = unary_union([
        Polygon([(551904.8, 5278250.6), (551915.6, 5278315.9), (551903.5, 5278317.5), (551893.6, 5278252.3)]),  # Suzzallo
        Polygon([(551836.5, 5278344.7), (551879.1, 5278323.2), (551877.5, 5278320.0), (551834.9, 5278341.6)]),  # Kane
        Polygon([(551796.0, 5278246.0), (551806.5, 5278246.0), (551806.5, 5278302.0), (551796.0, 5278302.0)]),  # west
    ])
    return [[list(RS_BRICK), ring_list(rs.buffer(0.5))], [list(RS_STEPS), ring_list(steps)],
            [list(RS_BAND), ring_list(bands.difference(steps))]], rs


def monoliths(b, k, tower_scale):
    """The three brick monoliths in the square's north-west corner (1969-71, one the garage's
    ventilation shaft, two for symmetry): each shaft is the lidar cells at its own top level (the
    unfiltered 1 m surface shows three flat tops, about 42, 39 and 36 m over the square), less 1 m
    a side for the cells its walls only partly cover. The OSM footprints (ways 445398675-7) are smaller
    than the lidar shows and are only used to find them."""
    hit = b.osm_way_id.isin(MONOLITH_WAYS).to_numpy()
    rows = b[hit]
    area = unary_union(list(rows.geometry)).buffer(3.0)
    P = Patch(area.bounds)
    Zr = raw_heights(P, area, 1)
    E, N = P.centres()
    m = P.mask(area) & (Zr > P.dem + 15.0)
    z = Zr[m]
    hist, edges = np.histogram(z, bins=np.arange(z.min(), z.max() + 1.0, 0.5))
    peaks = []
    for i in np.argsort(-hist):                      # the three most common top levels, 2 m apart or more
        c = edges[i] + 0.25
        if hist[i] >= 4 and all(abs(c - q) > 2.0 for q in peaks):
            peaks.append(c)
        if len(peaks) == 3:
            break
    peaks = sorted(peaks, reverse=True)
    lev = np.full(Zr.shape, -1)
    lev[m] = np.argmin(np.abs(Zr[m][:, None] - np.array(peaks)[None]), 1)
    shafts = []
    for i, zp in enumerate(peaks):
        sel = lev == i
        lab, n = ndimage.label(sel)
        big = np.argmax(ndimage.sum(sel, lab, range(1, n + 1))) + 1
        cells = lab == big
        zt = float(np.median(Zr[cells]))
        e0, e1 = E[cells].min() - 0.5 + MONO_SHRINK, E[cells].max() + 0.5 - MONO_SHRINK
        n0, n1 = N[cells].min() - 0.5 + MONO_SHRINK, N[cells].max() + 0.5 - MONO_SHRINK
        shafts.append((box(e0, n0, e1, n1), zt))
    foot = unary_union([sh for sh, _ in shafts])
    G, s, y, ybot, top = mapping(P, foot, k, tower_scale)
    parts, tops = [], []
    for poly, zt in shafts:
        tops.append({"top_m": round(zt, 2), "height_m": round(zt - float(G(*poly.centroid.coords[0])), 1),
                     "size_m": [round(poly.bounds[2] - poly.bounds[0], 1), round(poly.bounds[3] - poly.bounds[1], 1)]})
        ring = np.asarray(orient(poly, 1.0).exterior.coords)[:-1]
        V = godot(ring[:, 0], ring[:, 1], y(ring[:, 0], ring[:, 1], zt))
        Vb = godot(ring[:, 0], ring[:, 1], np.full(len(ring), ybot))
        nr = len(ring)
        verts, cols = [], []
        for i in range(nr):
            j = (i + 1) % nr
            q = np.array([Vb[i], Vb[j], V[j], V[i]])
            verts.append(q[[0, 1, 2, 0, 2, 3]])
            cols.append(np.tile(MONOLITH_BRICK, (6, 1)))
        for t in triangulate(poly):
            W = godot(t[:, 0], t[:, 1], y(t[:, 0], t[:, 1], np.full(3, zt)))
            if np.cross(W[1] - W[0], W[2] - W[0])[1] < 0:
                W = W[::-1]
            verts.append(W)
            cols.append(np.tile(SNOW, (3, 1)))
        Vv = np.vstack(verts)
        parts.append((Vv, np.arange(len(Vv)).reshape(-1, 3), np.vstack(cols)))
        for p_, q_, nrm in outline_edges(poly):          # a stone coping round each top
            d = q_ - p_
            L = float(np.linalg.norm(d))
            parts.append(block(p_, d / L, nrm, 0.0, L, zt - 0.35, zt, 0.06, y, (172, 166, 156)))
    mesh = merge(parts)
    info = {"glb": "res://assets/red_square_monoliths.glb", "lidar_check": True, "scale": round(s, 4),
            "ground_plane": [round(float(v), 4) for v in G.plane], "osm_way_ids": MONOLITH_WAYS,
            "shafts": tops, "faces": int(len(mesh.faces))}
    return mesh, hit, info


def obelisk_parts(mp_points, P, k):
    """Broken Obelisk at its OSM point, square to Suzzallo's front (an estimate), on its concrete pad,
    true size (it is under 15 m) on the exaggerated ground: a Cor-ten pyramid, the inverted obelisk
    balanced on its apex and broken off at the top."""
    o = OBELISK
    pt = mp_points
    c = np.array([pt.x, pt.y])
    ang = math.radians(-9.4)
    u = np.array([math.cos(ang), math.sin(ang)])
    v = np.array([-u[1], u[0]])
    m = np.hypot(*(np.stack(P.centres(), -1) - c).transpose(2, 0, 1)) < o["base"] / 2
    z_pad = float(np.median(P.dem[m]))
    y0 = engine_y(z_pad, k) + o["pad_h"] * 0.25   # pad top on the engine mound the lidar's pad makes

    def sq(cc, half, yy):
        return [godot([cc[0] + half * (sa * u[0] + sb * v[0])], [cc[1] + half * (sa * u[1] + sb * v[1])], [yy])[0]
                for sa, sb in ((1, 1), (1, -1), (-1, -1), (-1, 1))]
    parts = [convex(np.array(sq(c, o["pad"] / 2, y0) + sq(c, o["pad"] / 2, engine_y(z_pad, k) - 2.5)), CONCRETE)]
    apex = y0 + o["pyramid_h"]
    parts.append(convex(np.array(sq(c, o["base"] / 2, y0) + [godot([c[0]], [c[1]], [apex])[0]]), CORTEN))
    tip_top = apex + o["tip_h"]
    parts.append(convex(np.array([godot([c[0]], [c[1]], [apex])[0]] + sq(c, o["shaft_bottom"] / 2, tip_top)), CORTEN))
    top = y0 + o["total_h"]
    shaft = sq(c, o["shaft_bottom"] / 2, tip_top) + sq(c, o["shaft_top"] / 2, top - 0.35)
    parts.append(convex(np.array(shaft), CORTEN))
    # the broken top: a ragged cap, highest at one corner
    brk = sq(c, o["shaft_top"] / 2, top - 0.35)
    jag = [p + np.array([0, h, 0]) for p, h in zip(sq(c, o["shaft_top"] / 2 - 0.02, top - 0.35), (0.35, 0.05, 0.2, 0.0))]
    parts.append(convex(np.array(brk + jag), CORTEN))
    return parts, {"center_en": [round(float(c[0]), 2), round(float(c[1]), 2)], "pad_m": round(z_pad, 2),
                   "height_m": o["total_h"], "base_m": o["base"], "pyramid_m": o["pyramid_h"]}


def benches(mp, P, k):
    """The four low brick benches with concrete caps round the square's centre (OSM, 0.45 m)."""
    parts = []
    for way in BENCH_WAYS:
        sel = mp[mp.osm_way_id == way]
        if not len(sel):
            continue
        poly = sel.geometry.iloc[0]
        m = P.mask(poly.buffer(0.5))
        z = float(np.median(P.dem[m]))
        r = np.asarray(poly.minimum_rotated_rectangle.exterior.coords)[:4]
        top = engine_y(z, k) + 0.45
        parts.append(convex(np.vstack([godot(r[:, 0], r[:, 1], np.full(4, top - 0.12)),
                                       godot(r[:, 0], r[:, 1], np.full(4, engine_y(float(P.dem[m].min()), k) - 1.0))]),
                            (112, 66, 54)))
        cap = np.asarray(Polygon(r).buffer(0.06, join_style="mitre").exterior.coords)[:4]
        parts.append(convex(np.vstack([godot(cap[:, 0], cap[:, 1], np.full(4, top)),
                                       godot(cap[:, 0], cap[:, 1], np.full(4, top - 0.12))]), CONCRETE))
    return parts


# ---------------------------------------------------------------- the Quad --

BLOSSOM = (240, 178, 204)          # Yoshino blossom, white with a pink flush (Joe Mabel, Dennis Bratland), a step pinker so it reads against the snow
BLOSSOM_DEEP = (228, 152, 184)     # the underside, light: the petals are translucent
BLOSSOM_LIGHT = (248, 210, 226)    # sunlit tops (and a hint of snow)
BARK = (58, 50, 48)
PETALS = (238, 200, 214)
QUAD_PATH = (150, 112, 96)         # the Quad's brick paths (NAIP)


def cherry(c, ground_y, h, r, rng):
    """A Yoshino cherry as photographed in the Quad: a short, thick dark trunk forking low into
    4-6 heavy limbs that spread wide and only gently up, each running on into a thinner branch,
    under a broad, flat-topped crown of blossom clouds (flattened ellipsoids: a centre, a ring over
    the limbs and a lower outer ring where the branch ends droop), true size."""
    parts = []
    trunk_h = float(np.clip(0.2 * h, 1.4, 2.4))
    tr = float(np.clip(0.04 * h, 0.28, 0.48))
    yaw = rng.uniform(0, 2 * math.pi)

    def tube(p0, p1, r0, r1, seg=6):
        p0, p1 = np.asarray(p0, float), np.asarray(p1, float)
        dd = p1 - p0
        dd /= np.linalg.norm(dd)
        a = np.cross(dd, [0, 0, 1.0] if abs(dd[2]) < 0.9 else [1.0, 0, 0])
        a /= np.linalg.norm(a)
        bb = np.cross(dd, a)
        ang = np.linspace(0, 2 * math.pi, seg, endpoint=False)
        ring_ = np.outer(np.cos(ang), a) + np.outer(np.sin(ang), bb)
        return convex(np.vstack([p0 + r0 * ring_, p1 + r1 * ring_]), BARK)

    def at(dx, dy, yy):
        return np.array([gx(c[0] + dx), yy, gz(c[1] + dy)])

    base = at(0, 0, ground_y - 0.3)
    fork = at(0, 0, ground_y + trunk_h)
    parts.append(tube(base, fork, tr * 1.3, tr))
    crown_y = ground_y + 0.56 * h                   # middle of the blossom layer
    nl = int(rng.integers(4, 7))
    for i in range(nl):
        a = yaw + 2 * math.pi * i / nl + rng.uniform(-0.25, 0.25)
        reach = r * rng.uniform(0.5, 0.65)
        mid = at(reach * math.cos(a), reach * math.sin(a), crown_y - 0.18 * h + rng.uniform(-0.3, 0.3))
        parts.append(tube(fork, mid, tr * 0.62, tr * 0.36))
        end = at(0.9 * r * math.cos(a + 0.15), 0.9 * r * math.sin(a + 0.15), crown_y - 0.1 * h)
        parts.append(tube(mid, end, tr * 0.36, tr * 0.16, seg=5))
    blobs = [(0.0, 0.0, 0.45 * r, crown_y + 0.2 * h)]
    for ring_r, n_lo, n_hi, rb_lo, rb_hi, dz_lo, dz_hi in ((0.3, 4, 6, 0.32, 0.38, 0.1, 0.18),
                                                           (0.6, 9, 12, 0.3, 0.38, 0.0, 0.1),
                                                           (0.86, 8, 11, 0.22, 0.28, -0.12, -0.04)):
        nb = int(rng.integers(n_lo, n_hi))
        for i in range(nb):
            a = yaw + 2 * math.pi * (i + rng.uniform(-0.3, 0.3)) / nb
            rr = r * ring_r * rng.uniform(0.9, 1.1)
            blobs.append((rr * math.cos(a), rr * math.sin(a), r * rng.uniform(rb_lo, rb_hi),
                          crown_y + rng.uniform(dz_lo, dz_hi) * h))
    top_y = ground_y + h
    for dx, dy, rb, cy in blobs:
        vr = min(0.62 * rb, max(0.5, top_y - cy))     # flattened, and never above the lidar's height
        V, F = ellipsoid((gx(c[0] + dx), cy, gz(c[1] + dy)), rb, vr, seg=8, rows=4)
        t = np.clip((V[:, 1] - (cy - vr)) / (2 * vr), 0, 1)[:, None]
        tint = rng.uniform(-6, 6)
        col = np.where(t < 0.5, np.array(BLOSSOM_DEEP, float) * (1 - 2 * t) + np.array(BLOSSOM, float) * 2 * t,
                       np.array(BLOSSOM, float) * (2 - 2 * t) + np.array(BLOSSOM_LIGHT, float) * (2 * t - 1))
        col = np.clip(col + tint, 0, 255)
        parts.append((V, outward(V, F), col))
    return parts


def ellipsoid(c, rh, rv, seg=8, rows=4):
    th = np.linspace(0, math.pi, rows + 1)[1:-1]
    ang = np.linspace(0, 2 * math.pi, seg, endpoint=False)
    V = [[0, rv, 0]]
    for t in th:
        V += [[rh * math.sin(t) * math.cos(a), rv * math.cos(t), rh * math.sin(t) * math.sin(a)] for a in ang]
    V.append([0, -rv, 0])
    V = np.array(V) + np.asarray(c, float)
    F = [[0, 1 + (j + 1) % seg, 1 + j] for j in range(seg)]
    for i in range(len(th) - 1):
        for j in range(seg):
            a, b_ = 1 + i * seg + j, 1 + i * seg + (j + 1) % seg
            F += [[a, b_, b_ + seg], [a, b_ + seg, a + seg]]
    last = len(V) - 1
    F += [[last, 1 + (len(th) - 1) * seg + j, 1 + (len(th) - 1) * seg + (j + 1) % seg] for j in range(seg)]
    return V, np.array(F)


def quad_cherries(k):
    """The Quad's Yoshino cherries (Prunus x yedoensis; bought in 1939, moved from the Arboretum in
    1962): every OSM natural=tree node tagged Prunus x yedoensis in the Quad (28; the UW counts 29),
    heights from the lidar canopy round each trunk, crowns as wide as the spacing in their rows."""
    mp = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons",
                       where="osm_way_id = '253552729'").to_crs(CRS)
    quad = mp.geometry.iloc[0]
    pts = gpd.read_file(WORK / "osm.gpkg", layer="points", bbox=quad.buffer(30).bounds).to_crs(CRS)
    pts = pts[pts.other_tags.fillna("").str.contains("yedoensis") & pts.within(quad.buffer(3))]
    xy = np.column_stack([pts.geometry.x, pts.geometry.y])
    P = Patch(quad.buffer(15).bounds)
    E, N = P.centres()
    chm = P.dsm - P.dem
    from scipy.spatial import cKDTree
    nn = cKDTree(xy).query(xy, 2)[0][:, 1]
    rng = np.random.default_rng(29)
    trunks, parts, trees = [], [], []
    for (x, y_), d, osm in zip(xy, nn, pts.osm_id):
        m = np.hypot(E - x, N - y_) < 2.5
        h = float(np.clip(np.percentile(chm[m], 95), 4.0, 14.0))
        r = float(np.clip(0.62 * d, 3.2, 6.8)) if h >= 8 else float(np.clip(0.55 * h, 2.8, 4.5))
        g = float(P.sample(P.dem, x, y_))
        tree = cherry((x, y_), engine_y(g, k), h, r, rng)
        trunks.append(tree[0])
        parts += tree[1:]
        trees.append({"osm_id": str(osm), "e": round(float(x), 1), "n": round(float(y_), 1),
                      "height_m": round(h, 1), "crown_r_m": round(r, 1)})
    return merge(trunks), merge(parts), trees, quad


def quad_paint(quad, trees):
    """The Quad's paths (the park minus its OSM lawns) cleared to their brick paving, and fallen
    petals on the snow of the lawns under each cherry."""
    mp = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", bbox=quad.bounds,
                       columns=["osm_way_id", "landuse"]).to_crs(CRS)
    lawns = [g for g, lu in zip(mp.geometry, mp.landuse) if lu == "grass" and g.intersects(quad)]
    grass = unary_union(lawns).intersection(quad)
    petals = unary_union([Point(t["e"], t["n"]).buffer(0.85 * t["crown_r_m"], 12) for t in trees]).intersection(grass)
    # painted in order: the whole park as paving, its lawns back to snow, petals on the lawns
    return [[list(QUAD_PATH), ring_list(quad)], [list(SNOW), ring_list(grass)], [list(PETALS), ring_list(petals)]]


# ---------------------------------------------------------------- entry -----

LIDAR = "King County 2021 lidar (USGS WA_KingCo_1_2021), data/out/dsm_1m.tif and dem_1m.tif"
OSM = "OpenStreetMap contributors, ODbL (data/work/osm.gpkg)"
NAIP = "USDA NAIP 0.6 m imagery via USGS imagery.nationalmap.gov (public domain): roof and paving colours"
PHOTOS = {
    "red_square": [
        "File:Red Square, University of Washington panorama.jpg, Jean-Etienne Minh-Duy Poirrier, CC BY-SA 2.0",
        "File:UW Red Square (37391493934).jpg, Atomic Taco, CC BY-SA 2.0",
        "File:UW kanehall.jpg, Cody Logan (clpo13), CC BY-SA 3.0",
        "File:Barnett Newman, Broken Obelisk (designed 1963, cast 1967), Quadrangle, Suzzallo Library, "
        "University of Washington, Seattle, Washington - 20060328.jpg, public domain (Commons)",
        "File:Red Square (4048069752).jpg, ericnvntr, CC BY 2.0",
        "File:University of Washington - Red Square - exhaust stacks 01.jpg, Joe Mabel, CC BY-SA 3.0",
        "File:University of Washington Red Square golden hour Seattle Washington.jpg, Guywelch2000, CC BY 4.0"],
    "suzzallo_library": [
        "File:UW Red Square Suzzallo Library.JPG, A.Schneider83, CC BY-SA 4.0",
        "File:MK03217 University of Washington Suzzallo Library.jpg, Martin Kraft, CC BY-SA 3.0",
        "File:Entrance of Suzzallo Library.jpg, Joe Mabel, CC BY-SA 3.0"],
    "kane_hall": ["File:Seattle UW Kane Hall I.jpg, Ikiwaner, CC BY-SA 3.0", "File:UW kanehall.jpg, Cody Logan, CC BY-SA 3.0"],
    "odegaard_library": ["File:University of Washington - Odegaard Undergraduate Library 01.jpg, Joe Mabel, CC BY-SA 3.0"],
    "gerberding_hall": ["File:Gerberding Hall, University of Washington, Seattle, Washington.jpg, Ken Lund, CC BY-SA 2.0",
                        "File:Gerberding Hall.jpg, Chetsford, CC BY-SA 4.0"],
    "meany_hall": ["File:UW Red Square (37391493934).jpg, Atomic Taco, CC BY-SA 2.0"],
}
QUAD_SOURCES = ["https://en.wikipedia.org/wiki/University_of_Washington_Quad (buildings, dates, 30 cherries, 1962 move)",
                "File:UDub Raitt Hall.jpg, HMPinnsvinet, CC BY-SA 3.0",
                "File:University of Washington - Savery Hall seen from diagonally across the Quad.jpg, Joe Mabel, CC BY-SA 4.0",
                "File:Smith Hall, University of Washington.jpg, Cody Logan, CC BY-SA 2.0",
                "File:U. of Wash Miller Hall 02.jpg, Joe Mabel, CC BY-SA 3.0"]
CHERRY_SOURCES = [
    "https://en.wikipedia.org/wiki/University_of_Washington_Quad",
    "https://www.washington.edu/cherryblossoms/behind-the-blossoms (29 Yoshino cherries in the Quad, UW urban "
    "forest specialist Sara Shores)",
    "https://facilities.uw.edu/blog/posts/2026/03/17/digging-deeper-find-roots-quad-cherry-trees",
    "File:University of Washington Quad cherry blossoms 2012.jpg, Dennis Bratland, CC BY-SA 3.0",
    "File:University of Washington Quad cherry blossoms 2017 - 03.jpg, Joe Mabel, CC BY-SA 4.0"]
OBELISK_SOURCES = [
    "https://www.moma.org/collection/works/81555 (749.9 x 318.8 x 318.8 cm, Cor-Ten steel, 6,000 lb)",
    "https://www.moma.org/audio/playlist/3/180 (pyramid 10 1/2 ft high, obelisk 15 ft more, a 2 in contact)",
    "https://en.wikipedia.org/wiki/Broken_Obelisk (UW cast installed 1971 in Red Square)"]


def build(b, k, tower_scale):
    """b: buildings.gpkg rows. Returns (drop, info, paths): see the landmark-module contract."""
    drop = np.zeros(len(b), bool)
    info, paths = {}, []
    for name, spec in BUILDINGS.items():
        mesh, S, bi = building(name, spec, b, k, tower_scale)
        if name == "suzzallo_library":                  # its Reading Room, in by the portals (task E2)
            import secret_suzzallo
            mesh, panes = secret_suzzallo.cut_doors(mesh, k, S)
            bi["faces"] = int(len(mesh.faces))
            bi["interior"] = secret_suzzallo.build(k, panes, S)
        export_glb({f"{name}-col": mesh}, ASSETS / f"{name}.glb")
        drop |= S.hit
        bi["sources"] = [LIDAR, OSM, NAIP] + PHOTOS.get(name, QUAD_SOURCES) + (
            ["https://en.wikipedia.org/wiki/Suzzallo_Library"] if name == "suzzallo_library" else [])
        bi["materials"] = {"wall": list(spec["wall"]), "trim": list(spec["trim"]), "roof_slopes": list(spec["roof"])}
        info[name] = bi
        paths.append(bi["glb"])

    mono, hit, mi = monoliths(b, k, tower_scale)
    export_glb({"red_square_monoliths-col": mono}, ASSETS / "red_square_monoliths.glb")
    drop |= hit
    mi["sources"] = [LIDAR, OSM] + PHOTOS["red_square"] + ["https://en.wikipedia.org/wiki/Red_Square_(University_of_Washington)"]
    info["red_square_monoliths"] = mi
    paths.append(mi["glb"])

    mp = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", bbox=(551700, 5278150, 552000, 5278420),
                       columns=["osm_id", "osm_way_id"]).to_crs(CRS)
    paint, rs = red_square_paint(mp)
    pt = gpd.read_file(WORK / "osm.gpkg", layer="points", bbox=rs.bounds,
                       columns=["osm_id", "name"]).to_crs(CRS)
    ob_pt = pt[pt["name"] == "Broken Obelisk"].geometry.iloc[0]
    P = Patch(rs.bounds, pad=5)
    ob_parts, ob = obelisk_parts(ob_pt, P, k)
    st_parts, st = suzzallo_steps(P, k)
    rs_mesh = merge(ob_parts + benches(mp, P, k) + st_parts)
    export_glb({"red_square-col": rs_mesh}, ASSETS / "red_square.glb")
    info["red_square"] = {
        "glb": "res://assets/red_square.glb", "lidar_check": False,
        "why_not_in_lidar": "the Broken Obelisk's 1 m shaft and steep 3.2 m pyramid are below the 1 m lidar's "
                            "resolution, so it is built to MoMA's published dimensions (its top, 7.9 m over the pad, "
                            "matches the lidar's return); the benches, Suzzallo's steps and terraces stand on the "
                            "engine ground (Godot y = config.engine_y(z)), not on a stretched lidar mapping",
        "broken_obelisk": ob, "suzzallo_steps": st, "faces": int(len(rs_mesh.faces)), "ground_paint": paint,
        "paving": {"brick": list(RS_BRICK), "bands": list(RS_BAND), "steps": list(RS_STEPS)},
        "sources": [LIDAR, OSM, NAIP] + OBELISK_SOURCES + PHOTOS["red_square"]}
    paths.append("res://assets/red_square.glb")

    # Only the trunks collide, as with the lidar trees: a rider passes under the limbs and blossom.
    trunks_mesh, trees_mesh, trees, quad = quad_cherries(k)
    export_glb({"cherry_trees": trees_mesh, "cherry_trunks-col": trunks_mesh}, ASSETS / "cherry_trees.glb")
    info["cherry_trees"] = {
        "glb": "res://assets/cherry_trees.glb", "lidar_check": False,
        "why_not_in_lidar": "the cherry crowns in bloom are invented (the user asked for spring blossom in the "
                            "winter map); the lidar gives only their positions' canopy heights",
        "count": len(trees), "published_count": 29, "trees": trees, "faces": int(len(trees_mesh.faces)),
        "tree_drop": [ring_list(Point(t["e"], t["n"]).buffer(max(2.5, 0.9 * t["crown_r_m"]), 12))[0] for t in trees],
        "ground_paint": quad_paint(quad, trees),
        "colours": {"blossom": list(BLOSSOM), "blossom_shade": list(BLOSSOM_DEEP), "bark": list(BARK)},
        "sources": [LIDAR, OSM] + CHERRY_SOURCES}
    paths.append("res://assets/cherry_trees.glb")

    fh, hit, fi = founders_hall(b, k, tower_scale)
    export_glb({"founders_hall_facade-col": fh}, ASSETS / "founders_hall.glb")
    drop |= hit
    info["founders_hall"] = fi
    paths.append(fi["glb"])

    di = drumheller_fountain(k)
    info["drumheller_fountain"] = di
    paths += [di["glb"], di["water_glb"]]
    return drop, info, paths


FOUNDERS_WAY = "222831279"
FOUNDERS_STOREYS, FOUNDERS_STOREY_M = 5, 4.3     # five storeys (AIA, LMN); 4.3 m per storey is an estimate
FOUNDERS_BRICK = (128, 82, 66)                    # its masonry north front on Stevens Way (LMN); colour estimated


def founders_hall(b, k, tower_scale):
    """Founders Hall (Foster School of Business, LMN Architects, opened September 2022). The 2021
    lidar caught it under construction, a crane over it, so buildings.gpkg has a 3 m slab with a 24 m
    core and a 48 m crane tier. Five storeys on its OSM footprint instead, brick with punched windows
    (the facade shader), its roof under snow."""
    from config import structure_top
    from meshkit import polygon_mesh
    hit = (b.osm_way_id == FOUNDERS_WAY).to_numpy()
    rows = b[hit]
    outline = rows[~rows.is_part].iloc[0]
    h = FOUNDERS_STOREYS * FOUNDERS_STOREY_M + 0.8   # parapet
    top = float(structure_top(outline.base, outline.uphill, h, k, tower_scale))
    mesh = merge([polygon_mesh(q, engine_y(outline.base, k) - 2.0, top, (*FOUNDERS_BRICK, 128), (*SNOW, 255))
                  for q in polys(outline.geometry)])
    return mesh, hit, {
        "glb": "res://assets/founders_hall.glb", "lidar_check": False,
        "why_not_in_lidar": "under construction, with a crane over it, when the 2021 lidar was flown; opened September 2022",
        "storeys": FOUNDERS_STOREYS, "height_m": round(h, 1), "height_source": "5 storeys (AIA, LMN) x 4.3 m (estimate)",
        "osm_way_ids": [FOUNDERS_WAY], "replaced_rows": int(hit.sum()), "faces": int(len(mesh.faces)),
        "sources": [OSM, "https://lmnarchitects.com/?p=6419",
                    "https://www.aia.org/design-excellence/award-winners/founders-hall-foster-school-business",
                    "https://www.archpaper.com/?p=328285"]}


SUZZALLO_FRONT = ((551915.6, 5278315.9), (551904.8, 5278250.6))   # OSM: Suzzallo's west wall, north to south
SUZZALLO_STAIR_N = (5278275.0, 5278293.0)    # where the lidar's ground climbs to the portals (between, terraces)


def suzzallo_step_levels(P):
    """The flight's true heights and plan from the lidar's bare earth: the landing's and the square's heights, how far out
    the foot is, the risers and their run, and the flight's ends along the front (s0, s1, from its north end). Also what
    secret_suzzallo.py builds the portals' floors and its chute over the steps from."""
    p, q = (np.array(v, float) for v in SUZZALLO_FRONT)
    d = q - p
    L = float(np.linalg.norm(d))
    d /= L
    nrm = np.array([d[1], -d[0]])                       # outward, into the square
    s_of = lambda n_: (n_ - p[1]) / d[1]                # along-front position at a northing  # noqa: E731
    s0, s1 = sorted((s_of(SUZZALLO_STAIR_N[1]), s_of(SUZZALLO_STAIR_N[0])))
    ss = np.linspace(s0 + 1, s1 - 1, 9)
    prof = []
    for t in np.arange(0.5, 16.0, 0.5):
        en = p + np.outer(ss, d) + nrm * t
        prof.append((t, float(np.median(P.sample(P.dem, en[:, 0], en[:, 1])))))
    prof = np.array(prof)
    z_top = float(prof[prof[:, 0] <= 1.5, 1].mean())
    z_bot = float(prof[-4:, 1].mean())
    foot = float(prof[np.nonzero(prof[:, 1] < z_bot + 0.08)[0][0], 0])
    n = max(3, int(round((z_top - z_bot) / 0.17)))
    land = 2.0
    return dict(z_top=z_top, z_bot=z_bot, z_min=float(prof[:, 1].min()), foot=foot, risers=n, land=land,
                run=(foot - land) / n, s0=s0, s1=s1, length=L)


def suzzallo_steps(P, k):
    """The granite flight up to Suzzallo's three portals and the balustraded terraces either side,
    on the exaggerated ground: the lidar's bare earth climbs 1.7 m over about 11 m in front of the
    portals (ten 0.17 m risers here, each k times taller in the game), and stands 2-3 m above the
    square beside them (the terraces, which the bare earth leaves out)."""
    p, q = (np.array(v, float) for v in SUZZALLO_FRONT)
    d = q - p
    L = float(np.linalg.norm(d))
    d /= L
    nrm = np.array([d[1], -d[0]])                       # outward, into the square
    lv = suzzallo_step_levels(P)
    s0, s1, z_top, z_bot, foot, n, run = lv["s0"], lv["s1"], lv["z_top"], lv["z_bot"], lv["foot"], lv["risers"], lv["run"]
    rise_true = z_top - z_bot

    def quad_box(sa, sb, ta, tb, y0, y1, rgb):
        pts = []
        for s_ in (sa, sb):
            for t_ in (ta, tb):
                en = p + d * s_ + nrm * t_
                pts += [(en[0], en[1], y0), (en[0], en[1], y1)]
        pts = np.array(pts)
        return convex(godot(pts[:, 0], pts[:, 1], pts[:, 2]), rgb)
    base = engine_y(min(z_bot, lv["z_min"]), k) - 1.5
    parts = []
    for i in range(n):                                   # nested boxes, highest nearest the doors
        t_front = foot - i * run
        y_top = engine_y(z_bot + (i + 1) * rise_true / n, k)
        e = 0.004 * i
        parts.append(quad_box(s0 + e, s1 - e, -0.3, t_front, base, y_top, RS_STEPS))
    y_land = engine_y(z_top, k)
    for sa, sb in ((0.6, s0 - 0.01), (s1 + 0.01, L - 0.6)):
        if sb - sa < 1.0:
            continue
        parts.append(quad_box(sa, sb, -0.3, 3.8, base, y_land, (176, 172, 164)))
        parts.append(quad_box(sa, sb, 3.45, 3.85, y_land, y_land + 1.0, SUZ_CAST))   # balustrade
        for s_ in (sa + 0.2, sb - 0.2):                  # stone newels at the ends
            parts.append(quad_box(s_ - 0.3, s_ + 0.3, 3.35, 3.95, y_land, y_land + 1.35, SUZ_CAST))
    return parts, {"risers": n, "rise_m": round(rise_true, 2), "run_m": round(run, 2), "width_m": round(s1 - s0, 1),
                   "landing_m": round(z_top, 2), "square_m": round(z_bot, 2)}


# ------------------------------------------------------ Drumheller Fountain --

DRUM_WAY = "8097377"                     # OSM natural=water, amenity=fountain, alt_name Frosh Pond, kerb:height 0.4
# The circle is the full-density 2021 returns' (USGS EPT WA_KingCo_1_2021): fitted to the 2,183 returns off the
# capstone's top (37.5-37.85 m), 1.5 m east of the OSM outline's centroid (OSM traces the same circle, r 29.6 m).
DRUM_CENTRE = (551980.57, 5278055.61)
DRUM_R = (28.95, 30.10)                  # m: the wall's water face (the returns off the water reach r 28.8-29.0) and
                                         # the capstone's outer edge (its top's returns span r 29.0-30.1)
DRUM_CAP_TOP = 37.64                     # m NAVD88: the capstone's top, the median of those returns
DRUM_CAP = (0.25, 0.06)                  # m: the capstone's depth and its nose over the water (photographs, estimates)
DRUM_VOLUME = 3785.0                     # m3: "approximately one million gallons" (UW Facilities, UW News)
DRUM_PAVE_W = 2.1                        # m of paving slab round the capstone, over the terrain cells that fall to the
                                         # floor inside the wall (a 2 m cell's diagonal reaches 1.7 m past the capstone)
DRUM_SEG = 128
DRUM_WATER_RGB = (52, 66, 70)            # dark water over the black liner (photographs)
DRUM_LINER = (34, 36, 40)                # black polypropylene liner, up to the capstone's underside (UW News, 2005)
DRUM_STONE = (204, 194, 180)             # the buff cast-stone capstone (photographs)
DRUM_SOURCES = [
    "Full-density 2021 returns (USGS EPT WA_KingCo_1_2021, public domain): circle fitted to 2,183 returns off the "
    "capstone, centre E 551980.57 N 5278055.61, water to r 28.9, capstone top 37.64 m over r 29.0-30.1, paving "
    "37.27 m; no return within 8 m of the centre stands more than 0.12 m over the water (no island)",
    "https://facilities.uw.edu/blog/node/174 (UW Facilities, 'Draining Drumheller Fountain', 2019): about one million "
    "gallons; three banks of jets, the centre jet up to 100 ft, the others outward 10-30 ft; on April 1, off after the "
    "last home football game; steel infrastructure last replaced 1962",
    "https://washington.edu/news/2005/12/08/drumheller-fountain-off-frosh-pond-drained-in-preparation-for-repairs "
    "(1 million gallons; a polypropylene liner, black, up to the underside of the decorative capstone)",
    "https://www.washington.edu/news/2006/03/09/all-those-concrete-trucks-will-spell-a-new-life-for-frosh-pond/",
    "https://en.wikipedia.org/wiki/Drumheller_Fountain (Geyser Basin, 1909 AYP Exposition; named 1961 for Regent "
    "Joseph Drumheller, who gave the central fountain machinery)",
    "File:MK03244 University of Washington Drumheller Fountain.jpg, Martin Kraft, CC BY-SA 3.0 (capstone, water, jets)",
]


def drum_circle(r):
    a = np.linspace(0, 2 * math.pi, DRUM_SEG, endpoint=False)
    return Polygon(np.column_stack([DRUM_CENTRE[0] + r * np.cos(a), DRUM_CENTRE[1] + r * np.sin(a)]))


def drum_levels():
    """(water, paving) true heights: the median bare earth 3 m and more inside the wall (the lidar's returns off
    the water) and 1.5-5 m outside the capstone."""
    P = Patch(drum_circle(DRUM_R[1] + 6).bounds, pad=2)
    E, N = P.centres()
    r = np.hypot(E - DRUM_CENTRE[0], N - DRUM_CENTRE[1])
    ok = P.dem > -1000
    water = float(np.median(P.dem[ok & (r < DRUM_R[0] - 3)]))
    paving = float(np.median(P.dem[ok & (r > DRUM_R[1] + 1.5) & (r < DRUM_R[1] + 5)]))
    return water, paving


def drum_depth():
    """Mean depth (m): the published volume over the water's area (no published depth)."""
    return DRUM_VOLUME / (math.pi * DRUM_R[0] ** 2)


def terrain_fills(k):
    """[(polygon, true height m)] where the export lowers the terrain: Drumheller Fountain's floor, at the height
    whose engine ground meets the model's true-depth floor, and the ring under the capstone and the paving slab, 2 cm
    under the paving (the bare earth has the capstone in it, 0.4 m over the paving: tripled, it would stand through
    the model's true-height capstone)."""
    water, paving = drum_levels()
    r0, r1 = DRUM_R
    floor_y = engine_y(paving, k) + (water - drum_depth() - paving)
    return [(drum_circle(r0), true_z(floor_y, k)),
            (drum_circle(r1 + DRUM_PAVE_W).difference(drum_circle(r0)), paving - 0.02)]


def drumheller_fountain(k):
    """The water (its own glb, the lidar's level) and the rim: the basin wall from the floor, under the black liner,
    to the capstone, and a slab of paving round it at the paving's height. The basin keeps its true size under and
    over the paving (y = E(paving) + z - paving), the water included."""
    water, paving = drum_levels()
    floor = water - drum_depth()

    def y(z):
        return engine_y(paving, k) + (z - paving)
    yw = y(water)
    r0, r1 = DRUM_R
    c = np.asarray(DRUM_CENTRE)
    cap0 = DRUM_CAP_TOP - DRUM_CAP[0]

    def wall(out, mid, lo, hi):                        # the face toward the water is the liner, the outer one stone
        inner = ((mid - c) * out).sum(1) < 0
        return np.where(inner[:, None], np.array(DRUM_LINER, float), np.array(DRUM_STONE, float))
    parts = prism(drum_circle(r1).difference(drum_circle(r0)), y(floor) - 0.3, y(cap0), wall,
                  roof=DRUM_STONE, floor=DRUM_LINER)
    parts += prism(drum_circle(r1).difference(drum_circle(r0 - DRUM_CAP[1])), y(cap0), y(DRUM_CAP_TOP), DRUM_STONE,
                   roof=SNOW, floor=DRUM_STONE)
    parts += prism(drum_circle(r1 + DRUM_PAVE_W).difference(drum_circle(r1)), y(paving) - 1.0, y(paving + 0.03),
                   SNOW, roof=SNOW, floor=SNOW)
    rim = merge(parts)
    export_glb({"drumheller_fountain-col": rim}, ASSETS / "drumheller_fountain.glb")
    surface_ = merge([flat_mesh(drum_circle(r0 + 0.1), yw, DRUM_WATER_RGB)])
    export_glb({"drumheller_fountain_water": surface_}, ASSETS / "drumheller_fountain_water.glb")
    return {
        "glb": "res://assets/drumheller_fountain.glb", "lidar_check": True, "scale": 1.0,
        "ground_plane": [DRUM_CENTRE[0], DRUM_CENTRE[1], 0.0, 0.0, round(paving, 3)],
        "water_glb": "res://assets/drumheller_fountain_water.glb", "osm_way": DRUM_WAY,
        "centre_en": list(DRUM_CENTRE), "water_radius_m": r0, "capstone_radii_m": [round(r0 - DRUM_CAP[1], 2), r1],
        "paving_slab_radii_m": [r1, round(r1 + DRUM_PAVE_W, 2)],
        "water_m": round(water, 3), "water_y": round(float(yw), 3),
        "rim_m": DRUM_CAP_TOP, "rim_y": round(float(y(DRUM_CAP_TOP)), 3),
        "paving_m": round(paving, 3), "paving_y": round(float(engine_y(paving, k)), 3),
        "rim_over_water_m": round(DRUM_CAP_TOP - water, 2), "rim_over_water_y": round(float(y(DRUM_CAP_TOP) - yw), 2),
        "rim_over_paving_m": round(DRUM_CAP_TOP - paving, 2),
        "floor_m": round(floor, 3), "floor_y": round(float(y(floor)), 3), "depth_m": round(drum_depth(), 2),
        "depth_source": "an estimate: the published volume (one million gallons, 3,785 m3) over the water's area",
        "jets": "off (winter); three banks, the centre jet up to 100 ft (30 m); nothing stands above the water",
        "faces": int(len(rim.faces) + len(surface_.faces)),
        "ground_paint": [[list(DRUM_LINER), ring_list(drum_circle(r0))]],
        "sources": [LIDAR, OSM] + DRUM_SOURCES}
