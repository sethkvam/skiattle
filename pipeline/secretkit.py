"""What every secret building's inside is built with (tasks E1, E2): a block frame, the mesh pieces a room is made of,
the cut that opens a door in a shell, a ramp's vertical curve, and the checks against the shell. secret_library.py (the
Central Library) and secret_suzzallo.py (Suzzallo's Reading Room) build on it, and each writes its own entry in
game/secrets.json with write_building().

Everything is laid out in a building's block frame: A and B in the plan, heights in Godot metres. (A, y, B) has the
handedness of Godot's (x, y, z) when B is A turned 90 degrees clockwise seen from above, as Godot's z is its x.
"""
import json
import math

import numpy as np
import rasterio

from config import ORIGIN_E, ORIGIN_N, OUT, ROOT, engine_y
from meshkit import oriented

ASSETS = ROOT / "game" / "assets"
DATA = ROOT / "game" / "secrets.json"
ABOUT = ("Written by pipeline/secret_library.py (task E1) and pipeline/secret_suzzallo.py (task E2), each its own entry. "
         "The doors, elevator, line and terrain holes of each secret building; scripts/secrets.gd reads them, and README "
         "'Secret buildings' gives the figures' sources.")
FT = 0.3048
# The library's shelves: secret_library.bookcases()'s defaults.
BAY_M = 3 * FT
SHELF = (128, 132, 136)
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

    def ab_en(self, e, n):
        """Block (A, B) of UTM points."""
        d = np.column_stack([np.asarray(e) - self.o[0], np.asarray(n) - self.o[1]])
        return d @ self.ua, d @ self.ub

    def vec(self, da, db, dy):
        e = np.asarray(da) * self.ua[0] + np.asarray(db) * self.ub[0]
        n = np.asarray(da) * self.ua[1] + np.asarray(db) * self.ub[1]
        return np.column_stack([np.ravel(e), np.ravel(dy), -np.ravel(n)])


class Ground:
    """The engine's bare earth at block points, bilinear on the 1 m DEM (the terrain's own ground)."""

    def __init__(self, f, k):
        self.f, self.k = f, k
        self.src = rasterio.open(OUT / "dem_1m.tif")

    def ground(self, a, b):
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


def chaikin(ctrl, rounds=4):
    """A plan polyline rounded by Chaikin's corner cutting, keeping its ends."""
    plan = np.asarray(ctrl, float)
    for _ in range(rounds):
        q = 0.75 * plan[:-1] + 0.25 * plan[1:]
        w = 0.25 * plan[:-1] + 0.75 * plan[1:]
        mid = np.empty((2 * len(q), 2))
        mid[0::2], mid[1::2] = q, w
        plan = np.vstack([plan[0], mid, plan[-1]])
    return plan


def crest_and_sag(h, top, bottom, r0, r1, lo_deg=5.0):
    """A ramp's height along h m of plan from `top` down to `bottom`: an arc of r0 over the top, a straight pitch, an arc of
    r1 out at the bottom, solved for the pitch that makes the drop in h (the lip rule, autopilot.gd, wants the arcs).
    Returns (y(x), the pitch in radians)."""
    drop = top - bottom

    def reach(th):
        ln = (drop - (r0 + r1) * (1 - math.cos(th))) / math.sin(th)
        return (r0 + r1) * math.sin(th) + ln * math.cos(th), ln
    lo, hi = math.radians(lo_deg), math.radians(60.0)
    for _ in range(60):
        th = (lo + hi) / 2
        lo, hi = (th, hi) if reach(th)[0] > h else (lo, th)
    th = (lo + hi) / 2
    ln = reach(th)[1]
    x0 = r0 * math.sin(th)
    x1 = x0 + ln * math.cos(th)

    def y_at(x):
        if x <= x0:
            return top - r0 * (1 - math.cos(math.asin(x / r0)))
        if x <= x1:
            return top - r0 * (1 - math.cos(th)) - (x - x0) * math.tan(th)
        return bottom + r1 * (1 - math.cos(math.asin(min((h - x) / r1, 1.0))))
    return y_at, th


def sphere(f, c, r, rgb, seg=12, rows=8):
    """A UV sphere at block point c (A, B, y), facing out: seen-only detail (a globe)."""
    th = np.linspace(0, math.pi, rows + 1)
    ph = np.linspace(0, 2 * math.pi, seg + 1)
    P, want = [], []
    for i in range(rows):
        for j in range(seg):
            q = []
            for ti, pj in ((th[i], ph[j]), (th[i], ph[j + 1]), (th[i + 1], ph[j + 1]), (th[i + 1], ph[j])):
                q.append((c[0] + r * math.sin(ti) * math.cos(pj), c[1] + r * math.sin(ti) * math.sin(pj), c[2] + r * math.cos(ti)))
            P.append(q)
            m = np.mean(q, axis=0) - np.asarray(c, float)
            want.append(m)
    rgb = np.asarray(rgb, float)
    return quads(f, P, want, rgb if rgb.ndim == 2 else np.tile(rgb, (len(P), 1)))


# ------------------------------------------------------------- the shelves ----

def bookcases(f, p, off, y_of, keep_from=None, bay=BAY_M, shelf_rgb=SHELF, books=BOOKS, seed=2004, top=2.45, shelves=4,
              pitch=0.58, book_h=0.46, fill=(0.28, 0.8), frieze=None):
    """A bookcase every `bay` along the wall at offset off of p: `shelves` shelves part filled, a little proud of the wall,
    and over them, if frieze (height, rgb), a carved band. Returns mesh parts and the count."""
    e = edge(p, off)
    s = arclen(np.column_stack([e, y_of]))
    t, _ = tangents(p)
    inward = np.column_stack([-t[:, 1], t[:, 0]]) * -np.sign(off) * 0.03
    rng = np.random.default_rng(seed)
    P, C, n = [], [], 0
    start = 0.0 if keep_from is None else keep_from
    for at in np.arange(start, s[-1] - bay, bay):
        i = min(int(np.searchsorted(s, at, side="right")) - 1, len(p) - 2)
        j = min(int(np.searchsorted(s, at + bay, side="right")) - 1, len(p) - 2)
        ds = max(s[i + 1] - s[i], 1e-6)
        fr = (at - s[i]) / ds
        q0 = e[i] + (e[i + 1] - e[i]) * fr + inward[i]
        y0 = y_of[i] + (y_of[i + 1] - y_of[i]) * fr
        ds = max(s[j + 1] - s[j], 1e-6)
        fr = (at + bay - s[j]) / ds
        q1 = e[j] + (e[j + 1] - e[j]) * fr + inward[j]
        y1 = y_of[j] + (y_of[j + 1] - y_of[j]) * fr
        n += 1
        P.append([(*q0, y0 + 0.05), (*q1, y1 + 0.05), (*q1, y1 + top), (*q0, y0 + top)])
        C.append(shelf_rgb)
        for shelf in range(shelves):
            full = rng.uniform(*fill)
            q2 = q0 + (q1 - q0) * full + inward[i] * 0.3
            q3 = q0 + inward[i] * 0.3
            lo, hi = 0.12 + shelf * pitch, 0.12 + shelf * pitch + book_h
            y2 = y0 + (y1 - y0) * full
            P.append([(*q3, y0 + lo), (*q2, y2 + lo), (*q2, y2 + hi), (*q3, y0 + hi)])
            C.append(books[rng.integers(len(books))])
        if frieze is not None:
            fh, frgb = frieze
            q4, q5 = q0 + inward[i] * 0.2, q1 + inward[j] * 0.2
            P.append([(*q4, y0 + top), (*q5, y1 + top), (*q5, y1 + top + fh), (*q4, y0 + top + fh)])
            C.append(frgb)
    if not P:
        return [], 0
    wants = []
    for q in P:                                          # towards the aisle, from the bay's own run
        seg = np.array(q[1][:2]) - np.array(q[0][:2])
        wants.append((seg[1] * np.sign(off), -seg[0] * np.sign(off), 0.0))
    return [quads(f, P, wants, np.array(C, float))], n


# ---------------------------------------------------------------- the doors ----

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
    """The mesh with the door's prism cut out, and what was cut, each as a (vertices, faces, colours) part. box: the wall's
    A, half its thickness, the B range and the y range. The pane keeps the wall's own paint, so a shut door shows nothing."""
    a_wall, thick, b0, b1, y0, y1 = box
    V, F = np.asarray(mesh.vertices), np.asarray(mesh.faces)
    C = np.asarray(mesh.visual.vertex_colors, float)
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


def cells_over(f, rects, spacing=2.0):
    """The terrain's vertices (x, z) at the corners of every cell of `spacing` that reaches into any of the block rectangles
    rects [(a0, a1, b0, b1)]: what a floor over those rectangles needs held under it (secrets.gd lowers each)."""
    keep = set()
    for a0, a1, b0, b1 in rects:
        corners = f.xyz(np.array([a0, a1, a1, a0]), np.array([b0, b0, b1, b1]), np.zeros(4))[:, [0, 2]]
        (x0, z0), (x1, z1) = corners.min(0), corners.max(0)
        for x in np.arange(math.floor(x0 / spacing) * spacing, x1, spacing):
            for z in np.arange(math.floor(z0 / spacing) * spacing, z1, spacing):
                ca, cb = f.ab(np.array([x, x + spacing, x, x + spacing]), np.array([z, z, z + spacing, z + spacing]))
                if ca.max() > a0 and ca.min() < a1 and cb.max() > b0 and cb.min() < b1:
                    keep |= {(float(x + dx), float(z + dz)) for dx in (0, spacing) for dz in (0, spacing)}
    return sorted(keep)


# ------------------------------------------------------------------ output ----

def write_building(entry):
    """Put one building's entry in game/secrets.json, in place of its old one or after the others."""
    data = json.loads(DATA.read_text()) if DATA.exists() else {}
    out = [b for b in data.get("buildings", []) if b.get("id") != entry["id"]]
    at = next((i for i, b in enumerate(data.get("buildings", [])) if b.get("id") == entry["id"]), len(out))
    out.insert(min(at, len(out)), entry)
    DATA.write_text(json.dumps({"about": ABOUT, "buildings": out}, indent=1) + "\n")


# ------------------------------------------------------------------ checks ----

def inside_shell(shell_glb, interior_glb, f, boxes, outs, pad=7.0, skip=("door_",)):
    """Every vertex of the inside (but its doors' panes, and any node named with a prefix in skip) lies inside the shell: a
    ray from it each way along A and B and up meets the shell, but where a door's hole lets it out. boxes: the doors' prisms
    (cut()'s box), each in a wall along B, and outs each one's way out along A, +1 or -1; vertices within pad of a door, low
    enough to be its threshold or mat, aren't checked. Prints the count and returns whether none stray."""
    import open3d as o3d
    import trimesh
    shell = trimesh.load(shell_glb, force="mesh")
    scene = o3d.t.geometry.RaycastingScene()
    scene.add_triangles(o3d.core.Tensor(np.asarray(shell.vertices, np.float32)), o3d.core.Tensor(np.asarray(shell.faces, np.uint32)))
    glb = trimesh.load(interior_glb)
    V = np.vstack([g.vertices for name, g in glb.geometry.items() if not name.startswith(tuple(skip))])
    A, B = f.ab(V[:, 0], V[:, 2])
    outside = np.zeros(len(V), bool)
    for wall, _, b0, b1, y0, y1 in boxes:
        outside |= (np.abs(A - wall) < pad) & (B > b0 - pad) & (B < b1 + pad) & (V[:, 1] < y1 + 0.5)
    dirs = np.vstack([f.vec([1.0], [0.0], [0.0]), f.vec([-1.0], [0.0], [0.0]), f.vec([0.0], [1.0], [0.0]),
                      f.vec([0.0], [-1.0], [0.0]), [[0.0, 1.0, 0.0]]])
    stray = np.zeros(len(V), bool)
    through = np.zeros((len(dirs), len(V)), bool)        # a ray that a door's hole lets out is no stray
    for (wall, _, b0, b1, y0, y1), out in zip(boxes, outs):
        i = 0 if out > 0 else 1                          # the ray along A that leaves through this wall
        through[i] |= (B >= b0 - 0.1) & (B <= b1 + 0.1) & (V[:, 1] >= y0 - 0.1) & (V[:, 1] <= y1 + 0.1)
    for i, d in enumerate(dirs):
        rays = np.column_stack([V, np.tile(d, (len(V), 1))]).astype(np.float32)
        hit = np.isfinite(scene.cast_rays(o3d.core.Tensor(rays))["t_hit"].numpy())
        stray |= ~hit & ~through[i]
    stray &= ~outside
    print(f"inside the shell: {int((~stray).sum())} of {len(V)} vertices; {int(outside.sum())} at the doors not checked")
    if stray.any():
        print("  strays (A, B, y):", [(round(float(a), 1), round(float(b), 1), round(float(y), 1)) for a, b, y in
                                      zip(A[stray][:20], B[stray][:20], V[stray][:20, 1])])
    return not stray.any()


def shell_rays(name, m):
    """64_verify_models' ray check, on one landmark alone."""
    import importlib.util
    spec = importlib.util.spec_from_file_location("verify_models", ROOT / "pipeline" / "64_verify_models.py")
    vm = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(vm)
    v = m["landmarks"][name]
    res = vm.check(name, v["glb"], v, m["exaggeration"])
    print("the shell's ray check:", json.dumps(res))
    return res["pass"]
