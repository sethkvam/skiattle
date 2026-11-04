"""Lidar trees for the engine: a mesh per kind, per-tile MultiMesh buffers and trunk collision data.

build(k, cleared, ground_y) replaces 50_export_engine.trees(). Every lidar tree (data/out/trees.npz)
takes its kind from data/out/tree_kinds.npz (36_tree_kinds.py; every tree is a conifer if that file
is missing) and is drawn with that kind's unit mesh, 1 m tall with a 1 m crown radius, scaled by its
lidar height and crown radius and turned by a random yaw.

Kinds
  conifer    the snow-laden conifer (unchanged from 50_export_engine.tree_mesh): two cone tiers and a
             trunk, 36 triangles. Also the broadleaf evergreens of the city inventory.
  deciduous  a bare winter crown (a vase): a tapered 4-sided trunk closed by a short crotch, five
             primary limbs (one nearly upright) and ten secondary branches reaching the crown
             envelope, all 3-sided tapered prisms with a flat upper side dusted with snow, 57 triangles.

Writes into game/assets/ (or out_dir):
  tree.glb, tree_deciduous.glb            the unit meshes (painted material, vertex colours sRGB)
  trees/t_<i>_<j>.bin, trees/d_<i>_<j>.bin  per 1024 m tile and kind: 12 float32 per instance, the
                                          3x4 transform row-major (Godot MultiMesh TRANSFORM_3D)
  trees/col_<i>_<j>.bin                   trunk colliders per tile for game/scripts/tree_collision.gd:
                                          257 int32 offsets (16 x 16 cells of 64 m, row-major from the
                                          tile's north-west corner, cell c holds records off[c]..off[c+1])
                                          then float32 [x, y_base, z, radius, height] per trunk (Godot m)
  trees/bough_<i>_<j>.bin                 bough colliders of the small conifers, in the same layout (boughs.py)
Tile (i, j) covers E = XMIN + 1024 i .. + 1024, N = YMAX - 1024 j .. - 1024 (Godot x, z from
gx(XMIN) + 1024 i, gz(YMAX) + 1024 j).
"""
import math

import numpy as np
import shapely

import boughs
from config import OUT, ROOT, XMAX, XMIN, YMAX, YMIN
from meshkit import export_glb, gx, gz, merge

ASSETS = ROOT / "game" / "assets"
TREE_TILE = 1024.0
CELL = 64.0
CELLS = int(TREE_TILE // CELL)          # 16 x 16 collision cells per tile
KINDS = ("conifer", "deciduous")        # tree_kinds.npz "kind" codes 0, 1
PREFIX = {"conifer": "t", "deciduous": "d"}
MESH_FILE = {"conifer": "tree.glb", "deciduous": "tree_deciduous.glb"}
SINK = 0.3                              # metres the trunk base goes below the ground under it
# Trunk colliders: cylinders of the unit mesh's trunk radius (between the square trunk's inscribed
# and corner radius near the ground) times the crown radius, clamped, metres.
TRUNK_R = {"conifer": 0.07, "deciduous": 0.05}
TRUNK_R_MIN, TRUNK_R_MAX = 0.12, 0.9
TRUNK_H = 0.5                           # collider height as a fraction of tree height


# ---------------------------------------------------------------- meshes -----

def conifer_mesh():
    """Unit snow-laden conifer: 1 m tall, crown radius 1 m, two cone tiers and a trunk.
    Vertex colours grade from dark needles at each tier's rim to snow at its tip.
    (Verbatim 50_export_engine.tree_mesh.)"""
    seg = 7
    ang = np.linspace(0, 2 * math.pi, seg, endpoint=False)
    parts = []
    for r, y0, y1, rim, tip in ((1.0, 0.16, 0.78, (30, 50, 38), (176, 190, 186)),
                                (0.66, 0.46, 1.0, (34, 56, 42), (226, 234, 236))):
        ring = np.column_stack([r * np.cos(ang), np.full(seg, y0), r * np.sin(ang)])
        V = np.vstack([ring, [[0, y1, 0]], [[0, y0, 0]]])
        F = [[i, seg, (i + 1) % seg] for i in range(seg)] + [[i, (i + 1) % seg, seg + 1] for i in range(seg)]
        parts.append((V, np.array(F), np.array([rim] * seg + [tip, rim])))
    tr = 0.06
    trunk = np.array([[-tr, 0, -tr], [tr, 0, -tr], [tr, 0, tr], [-tr, 0, tr]])
    V = np.vstack([trunk, trunk + [0, 0.2, 0]])
    F = [[0, 1, 5], [0, 5, 4], [1, 2, 6], [1, 6, 5], [2, 3, 7], [2, 7, 6], [3, 0, 4], [3, 4, 7]]
    parts.append((V, np.array(F), np.tile((70, 56, 46), (8, 1))))
    m = merge(parts)
    # Wind every face outward from the trunk axis (bottom caps face down).
    v, f = m.vertices, m.faces.copy()
    c = v[f].mean(1)
    nrm = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    out = np.column_stack([c[:, 0], np.zeros(len(c)), c[:, 2]])
    cap = np.abs(nrm[:, 1]) > np.linalg.norm(nrm[:, [0, 2]], axis=1) * 3
    flip = np.where(cap, nrm[:, 1] > 0, (nrm * out).sum(1) < 0)
    f[flip] = f[flip][:, ::-1]
    m.faces = f
    return m


# The deciduous tree is designed in metres for a typical Seattle street tree (lidar medians of
# deciduous trees: about 12 m tall, 5 m crown radius) and normalised to the unit tree, so limb
# cross-sections stay round after the per-instance scaling by (r, h, r).
H0, R0 = 12.0, 5.0
BARK = (74, 66, 60)
BARK_DARK = (58, 52, 48)
DUST = (226, 231, 238)      # snow along the upper side of the limbs
TWIG = (128, 118, 114)      # limb tips: the grey-violet of a bare twig crown


def _frame(d):
    """Unit vectors (top, side) across axis d: top is the most upward direction across d."""
    d = d / np.linalg.norm(d)
    up = np.array([0.0, 1.0, 0.0])
    top = up - d * (up @ d)
    if np.linalg.norm(top) < 1e-6:
        top = np.array([1.0, 0.0, 0.0]) - d * d[0]
    top /= np.linalg.norm(top)
    return top, np.cross(d, top)


def _limb(p0, p1, r0):
    """3-sided tapered limb (a long pyramid) from p0 (base radius r0, metres) to its tip p1.
    The base is open: it lies inside the parent trunk or limb. One flat side faces up and carries
    the snow dusting (its two base vertices are snow, the lower one bark, the tip twig grey)."""
    p0, p1 = np.asarray(p0, float), np.asarray(p1, float)
    top, side = _frame(p1 - p0)
    th = np.radians([60.0, 180.0, 300.0])
    base = p0 + r0 * (np.cos(th)[:, None] * top + np.sin(th)[:, None] * side)
    V = np.vstack([base, p1])
    # Upper side first (vertices 2, 0: both snow), then the two lower sides led by the bark vertex 1.
    F = np.array([[2, 0, 3], [1, 2, 3], [1, 3, 0]])
    C = np.array([DUST, BARK, DUST, TWIG])
    return V, F, C, (p0, p1)


def _trunk(h_fork, r_base, r_fork, crotch, sides=4):
    """Tapered trunk up to the fork, closed above by a short pyramid (the crotch) at `crotch`."""
    a = np.radians(45.0) + np.arange(sides) * 2 * np.pi / sides
    ring0 = np.column_stack([r_base * np.cos(a), np.zeros(sides), r_base * np.sin(a)])
    ring1 = np.column_stack([r_fork * np.cos(a), np.full(sides, h_fork), r_fork * np.sin(a)])
    V = np.vstack([ring0, ring1, [crotch]])
    F = []
    for i in range(sides):
        j = (i + 1) % sides
        F += [[i, j, sides + j], [i, sides + j, sides + i], [sides + i, sides + j, 2 * sides]]
    C = np.array([BARK_DARK] * sides + [BARK] * sides + [BARK])
    return V, np.array(F), C, (np.zeros(3), np.asarray(crotch, float))


def _outward(part):
    """Flip faces of a part so each normal points away from the part's axis segment."""
    V, F, C, (a, b) = part
    F = F.copy()
    c = V[F].mean(1)
    d = (b - a) / np.linalg.norm(b - a)
    q = a + np.clip((c - a) @ d, 0, np.linalg.norm(b - a))[:, None] * d
    nrm = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    flip = ((c - q) * nrm).sum(1) < 0
    F[flip] = F[flip][:, ::-1]
    return V, F, C, (a, b)


def deciduous_parts():
    """The bare tree's parts in metres (H0 tall, R0 crown radius): [(V, F, C, axis)]."""
    rng = np.random.default_rng(7)
    fork = 0.36 * H0
    parts = [_trunk(fork, 0.30, 0.25, (0.0, 0.45 * H0, 0.0))]
    # Five primary limbs leave the trunk around the fork (a vase): four rise out to about
    # 0.6 R0, the fifth stands nearly upright like a leader.
    R1 = 0.18
    prim = []
    for az, rad, top, y0 in ((15, 0.62, 0.70, 0.33), (100, 0.66, 0.64, 0.36), (178, 0.58, 0.74, 0.31),
                             (262, 0.64, 0.68, 0.37), (320, 0.20, 0.86, 0.38)):
        u = np.array([math.cos(math.radians(az)), 0.0, math.sin(math.radians(az))])
        p0 = np.array([0.0, y0 * H0, 0.0])
        p1 = rad * R0 * u + np.array([0.0, top * H0, 0.0])
        parts.append(_limb(p0, p1, R1))
        prim.append((p0, p1, az))
    # Secondary branches from 40-75 % along each limb out to the crown envelope (an ellipsoid:
    # centre 0.64 H0, half-height 0.35 H0, horizontal radius R0).
    yc, b = 0.64 * H0, 0.35 * H0

    def envelope(az, elev):
        u = np.array([math.cos(math.radians(az)), 0.0, math.sin(math.radians(az))])
        t = math.radians(elev)
        return u * R0 * math.cos(t) + np.array([0.0, yc + b * math.sin(t), 0.0])

    for k, (p0, p1, az) in enumerate(prim):
        if k < 4:
            sec = ((0.42, -34, 40), (0.72, 30, 12))
        else:
            sec = ((0.50, 70, 62), (0.75, -150, 70))
        for t, daz, elev in sec:
            s = p0 + t * (p1 - p0)
            parts.append(_limb(s, envelope(az + daz + rng.uniform(-6, 6), elev + rng.uniform(-8, 8)),
                               R1 * (1 - t) * 0.65))
    return [_outward(p) for p in parts]


def deciduous_mesh():
    """Unit winter deciduous tree: 1 m tall, crown radius 1 m."""
    scale = np.array([1 / R0, 1 / H0, 1 / R0])
    return merge([(V * scale, F, C) for V, F, C, _ in deciduous_parts()])


def winding_check():
    """Numeric outward test of every face of both meshes -> {kind: (faces, faces pointing outward)}.
    Deciduous: the face normal (after the unit scaling, which flips nothing) points away from its
    limb's axis. Conifer: away from the trunk axis, or down for the cone tiers' bottom caps."""
    out = {}
    scale = np.array([1 / R0, 1 / H0, 1 / R0])
    ok = n = 0
    for V, F, C, (a, b) in deciduous_parts():
        Vs, a_s, b_s = V * scale, a * scale, b * scale
        c = Vs[F].mean(1)
        d = (b_s - a_s) / np.linalg.norm(b_s - a_s)
        q = a_s + np.clip((c - a_s) @ d, 0, np.linalg.norm(b_s - a_s))[:, None] * d
        nrm = np.cross(Vs[F[:, 1]] - Vs[F[:, 0]], Vs[F[:, 2]] - Vs[F[:, 0]])
        ok += int((((c - q) * nrm).sum(1) > 0).sum())
        n += len(F)
    out["deciduous"] = (n, ok)
    m = conifer_mesh()
    v, f = np.asarray(m.vertices), np.asarray(m.faces)
    c = v[f].mean(1)
    nrm = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    cap = np.abs(nrm[:, 1]) > np.linalg.norm(nrm[:, [0, 2]], axis=1) * 3
    good = np.where(cap, nrm[:, 1] < 0, (nrm[:, 0] * c[:, 0] + nrm[:, 2] * c[:, 2]) > 0)
    out["conifer"] = (len(f), int(good.sum()))
    return out


# ---------------------------------------------------------------- build ------

def load_kinds(n_trees):
    """Kind code per lidar tree (0 conifer, 1 deciduous) from tree_kinds.npz, all conifers if absent."""
    p = OUT / "tree_kinds.npz"
    if not p.exists():
        print("treekit: no tree_kinds.npz (run 36_tree_kinds.py); every tree is a conifer", flush=True)
        return np.zeros(n_trees, np.uint8)
    t = np.load(p)
    assert int(t["n_trees"]) == n_trees, "tree_kinds.npz is not aligned with trees.npz: rerun 36_tree_kinds.py"
    return t["kind"].astype(np.uint8)


def build(k, cleared, ground_y, out_dir=None, deciduous=None):
    """Write the meshes, the per-tile instance buffers per kind and the trunk collision tiles.

    k: vertical exaggeration (kept for the call signature; tree heights stay true, the ground_y
       function carries the exaggeration). cleared: shapely geometry (or None); the lidar trees inside
       it are left out (a landmark's own trees stand there). ground_y(e, n): Godot y of the engine
       terrain (50_export_engine.engine_ground). deciduous: shapely geometry (or None); the lidar trees
       inside it are deciduous whatever tree_kinds.npz says (a landmark's sources give their kind).
       Returns the manifest "trees" dict."""
    assets = ASSETS if out_dir is None else out_dir
    t = np.load(OUT / "trees.npz")
    e, n = t["e"], t["n"]
    h, r = t["height"].astype(float), t["radius"].astype(float)
    kind = load_kinds(len(e))
    if deciduous is not None and not deciduous.is_empty:
        kind[shapely.contains_xy(deciduous, e, n)] = KINDS.index("deciduous")
    keep = np.ones(len(e), bool)
    if cleared is not None and not cleared.is_empty:
        keep &= ~shapely.contains_xy(cleared, e, n)
    e, n, h, r, kind = e[keep], n[keep], h[keep], r[keep], kind[keep]
    yaw = np.random.default_rng(11).uniform(0, 2 * math.pi, len(e))
    # Base: the lowest terrain under the trunk (centre and four points on the trunk's rim), sunk SINK.
    tr = np.clip(np.where(kind == 0, TRUNK_R["conifer"], TRUNK_R["deciduous"]) * r, TRUNK_R_MIN, TRUNK_R_MAX)
    base = np.asarray(ground_y(e, n), float)
    for de, dn in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        base = np.minimum(base, np.asarray(ground_y(np.clip(e + de * tr, XMIN, XMAX - 0.01),
                                                    np.clip(n + dn * tr, YMIN + 0.01, YMAX)), float))
    base -= SINK
    c, s = np.cos(yaw), np.sin(yaw)
    z0 = np.zeros_like(r)
    buf = np.column_stack([c * r, z0, s * r, gx(e),
                           z0, h, z0, base,
                           -s * r, z0, c * r, gz(n)]).astype(np.float32)
    ti = np.floor((e - XMIN) / TREE_TILE).astype(int)
    tj = np.floor((YMAX - n) / TREE_TILE).astype(int)
    d = assets / "trees"
    d.mkdir(parents=True, exist_ok=True)
    export_glb({"tree": conifer_mesh()}, assets / MESH_FILE["conifer"])
    export_glb({"tree_deciduous": deciduous_mesh()}, assets / MESH_FILE["deciduous"])
    info = {"count": int(len(e)), "tile_m": TREE_TILE, "kinds": {}}
    for code, name in enumerate(KINDS):
        sel = np.nonzero(kind == code)[0]
        tiles = []
        for (i, j), grp in _groups(ti[sel], tj[sel], sel):
            stem = f"{PREFIX[name]}_{i}_{j}"
            buf[grp].tofile(d / f"{stem}.bin")
            cx, cz = gx(XMIN + (i + 0.5) * TREE_TILE), gz(YMAX - (j + 0.5) * TREE_TILE)
            tiles.append({"buffer": f"res://assets/trees/{stem}.res", "center": [cx, 0.0, cz], "count": int(len(grp))})
        info["kinds"][name] = {"mesh": f"res://assets/{MESH_FILE[name]}", "tiles": tiles, "count": int(len(sel))}
    # Trunk colliders: one file per tile, records sorted by 64 m cell.
    ch = TRUNK_H * h
    rec = np.column_stack([gx(e), base, gz(n), tr, ch]).astype(np.float32)
    ci = np.floor((e - XMIN - ti * TREE_TILE) / CELL).clip(0, CELLS - 1).astype(int)
    cj = np.floor((YMAX - n - tj * TREE_TILE) / CELL).clip(0, CELLS - 1).astype(int)
    cell = cj * CELLS + ci
    col_tiles = []
    for (i, j), grp in _groups(ti, tj, np.arange(len(e))):
        grp = grp[np.argsort(cell[grp], kind="stable")]
        off = np.searchsorted(cell[grp], np.arange(CELLS * CELLS + 1)).astype(np.int32)
        with open(d / f"col_{i}_{j}.bin", "wb") as f:
            f.write(off.tobytes())
            f.write(rec[grp].tobytes())
        col_tiles.append([int(i), int(j), int(len(grp))])
    info["collision"] = {"dir": "res://assets/trees", "file": "col_{i}_{j}.bin", "cell_m": CELL,
                         "cells_per_tile": CELLS, "origin_xz": [gx(XMIN), gz(YMAX)], "record": ["x", "y_base", "z",
                                                                                             "radius", "height"],
                         "tiles": col_tiles}
    info["collision"]["boughs"] = boughs.write_tiles(d, info["collision"], TREE_TILE)
    return info


def crown_mask(kind, shape, spacing=2.0):
    """Bool mask on the terrain's vertex grid (vertex (i, j) at E = XMIN + spacing j, N = YMAX - spacing i)
    of the vertices under the crowns (discs of the lidar crown radius) of every tree of `kind`.
    For the terrain colour map: a bare deciduous crown leaves snow on the ground under it, so
    50_export_engine can keep the CANOPY colour to `canopy & ~crown_mask("deciduous", shape)`."""
    t = np.load(OUT / "trees.npz")
    sel = load_kinds(len(t["e"])) == KINDS.index(kind)
    ci = np.round((YMAX - t["n"][sel]) / spacing).astype(int)
    cj = np.round((t["e"][sel] - XMIN) / spacing).astype(int)
    rc = np.round(t["radius"][sel] / spacing).astype(int).clip(0, 12)
    mask = np.zeros(shape, bool)
    for rr in np.unique(rc):
        di, dj = np.mgrid[-rr:rr + 1, -rr:rr + 1]
        disc = di ** 2 + dj ** 2 <= rr * rr + rr
        di, dj = di[disc], dj[disc]
        g = rc == rr
        ii = (ci[g, None] + di[None]).ravel()
        jj = (cj[g, None] + dj[None]).ravel()
        ok = (ii >= 0) & (ii < shape[0]) & (jj >= 0) & (jj < shape[1])
        mask[ii[ok], jj[ok]] = True
    return mask


def _groups(ti, tj, idx):
    """Yield ((i, j), indices) per tile, for idx with tile indices ti, tj (same length as idx)."""
    if not len(idx):
        return
    order = np.lexsort((tj, ti))
    keys = np.column_stack([ti, tj])[order]
    cuts = np.nonzero(np.any(np.diff(keys, axis=0) != 0, axis=1))[0] + 1
    for grp in np.split(order, cuts):
        yield (int(ti[grp[0]]), int(tj[grp[0]])), idx[grp]
