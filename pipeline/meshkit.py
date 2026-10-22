"""Mesh helpers shared by the engine export and the venue models.

Godot frame (metres): x = east, y = up, z = south, origin at config.ORIGIN_E/N.
Meshes are (vertices, faces[, colours]) arrays until merge() makes a trimesh;
glTF front faces are counter-clockwise.
"""
import math

import mapbox_earcut as earcut
import numpy as np
import trimesh
from shapely.geometry import Polygon
from shapely.geometry.polygon import orient

from config import ORIGIN_E, ORIGIN_N


def gx(e):
    return e - ORIGIN_E


def gz(n):
    return ORIGIN_N - n


def flat_mesh(poly, y, rgb):
    """Horizontal polygon at height y, triangles wound to face +y (glTF front = CCW)."""
    rings = [np.asarray(poly.exterior.coords)[:-1, :2]] + [np.asarray(r.coords)[:-1, :2] for r in poly.interiors]
    rings = [r for r in rings if len(r) >= 3]
    if not rings:
        return None
    flat = np.vstack(rings)
    ends = np.cumsum([len(r) for r in rings]).astype(np.uint32)
    tri = earcut.triangulate_float64(flat, ends).reshape(-1, 3).astype(np.int64)
    if not len(tri):
        return None
    v = np.column_stack([gx(flat[:, 0]), np.full(len(flat), y), gz(flat[:, 1])])
    n = np.cross(v[tri[:, 1]] - v[tri[:, 0]], v[tri[:, 2]] - v[tri[:, 0]])
    tri[n[:, 1] < 0] = tri[n[:, 1] < 0][:, ::-1]
    return v, tri, np.tile(rgb, (len(v), 1))


def polygon_mesh(poly, z_bottom, z_top, wall_rgb, roof_rgb):
    """Flat-roofed prism in Godot coordinates; separate vertices per face for flat shading."""
    poly = orient(poly, sign=1.0)  # exterior CCW, holes CW -> wall normals point outward
    roof = flat_mesh(poly, z_top, roof_rgb)
    if roof is None:
        return None
    verts, faces, cols = [roof[0]], [roof[1]], [roof[2]]
    n0 = len(roof[0])
    rings = [np.asarray(poly.exterior.coords)[:-1, :2]] + [np.asarray(r.coords)[:-1, :2] for r in poly.interiors]
    for r in rings:
        if len(r) < 3:
            continue
        nxt = np.roll(r, -1, axis=0)
        m = len(r)
        quad = np.empty((m * 4, 3))
        quad[0::4] = np.column_stack([gx(r[:, 0]), np.full(m, z_bottom), gz(r[:, 1])])
        quad[1::4] = np.column_stack([gx(nxt[:, 0]), np.full(m, z_bottom), gz(nxt[:, 1])])
        quad[2::4] = np.column_stack([gx(nxt[:, 0]), np.full(m, z_top), gz(nxt[:, 1])])
        quad[3::4] = np.column_stack([gx(r[:, 0]), np.full(m, z_top), gz(r[:, 1])])
        idx = n0 + np.arange(m)[:, None] * 4
        f = np.vstack([np.hstack([idx, idx + 1, idx + 2]), np.hstack([idx, idx + 2, idx + 3])])
        verts.append(quad)
        faces.append(f)
        cols.append(np.tile(wall_rgb, (len(quad), 1)))
        n0 += len(quad)
    return np.vstack(verts), np.vstack(faces), np.vstack(cols)


def merge(parts):
    parts = [p for p in parts if p is not None]
    if not parts:
        return None
    vs, fs, cs, n = [], [], [], 0
    for v, f, c in parts:
        vs.append(v)
        fs.append(f + n)
        c = np.asarray(c)
        cs.append(c if c.shape[1] == 4 else np.hstack([c, np.full((len(c), 1), 255)]))
        n += len(v)
    return trimesh.Trimesh(np.vstack(vs), np.vstack(fs), vertex_colors=np.vstack(cs).astype(np.uint8), process=False)


def export_glb(meshes, path):
    """meshes: dict node_name -> Trimesh. A '-col' suffix makes Godot build trimesh collision."""
    scene = trimesh.Scene()
    for name, m in meshes.items():
        if m is not None and len(m.faces):
            scene.add_geometry(m, node_name=name, geom_name=name)
    if scene.geometry:
        path.parent.mkdir(parents=True, exist_ok=True)
        scene.export(path)
        return True
    return False


def lathe(ax_e, ax_n, rows, apex=None, seg=48):
    """Surface of revolution about the vertical axis at (ax_e, ax_n): rows of (Godot y,
    radius) from bottom to top, optionally closed by an apex at Godot y. Faces point to
    the outside of the profile: outward on a wall, down under a step out, up on a step in."""
    ang = np.linspace(0, 2 * math.pi, seg, endpoint=False)
    V = [np.column_stack([gx(ax_e + r * np.cos(ang)), np.full(seg, yy), gz(ax_n + r * np.sin(ang))])
         for yy, r in rows]
    F = []
    for i in range(len(rows) - 1):
        for j in range(seg):
            a, b = i * seg + j, i * seg + (j + 1) % seg
            F += [[a, b, a + seg], [b, b + seg, a + seg]]  # counter-clockwise seen from outside
    V = np.vstack(V)
    if apex is not None:
        V = np.vstack([V, [[gx(ax_e), apex, gz(ax_n)]]])
        last = (len(rows) - 1) * seg
        F += [[last + j, last + (j + 1) % seg, len(V) - 1] for j in range(seg)]
    return V, np.array(F)


def wall_panel(c, bearing, r, uv, y, rgb):
    """Flat convex polygon on the outside of a round wall, centred at `bearing` (degrees
    from north) and radius r from the axis c = (e, n). uv: (along the wall, height) in
    metres; y maps height to Godot y. Faces away from the axis."""
    a = math.radians(bearing)
    out, along = np.array([math.sin(a), math.cos(a)]), np.array([math.cos(a), -math.sin(a)])
    uv = np.asarray(uv, float)
    en = c + r * out + uv[:, :1] * along
    V = np.column_stack([gx(en[:, 0]), y(uv[:, 1]), gz(en[:, 1])])
    F = np.array([[0, i, i + 1] for i in range(1, len(uv) - 1)])
    n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    flip = n @ np.array([out[0], 0.0, -out[1]]) < 0  # Godot z points south
    F[flip] = F[flip][:, ::-1]
    return V, F, np.tile(rgb, (len(V), 1))


def arch(w, v0, v1, seg=8):
    """Round-arched opening w wide from height v0 to the crown at v1, as a uv polygon."""
    rr = w / 2
    t = np.linspace(0, math.pi, seg + 1)
    return [(-rr, v0), (rr, v0)] + [(rr * math.cos(a), v1 - rr + rr * math.sin(a)) for a in t]


def beam(p0, p1, w, depth=None):
    """Box from p0 to p1 (Godot coordinates), w wide across and `depth` (default w) deep; for a
    beam that is not vertical, the width is horizontal."""
    p0, p1 = np.asarray(p0, float), np.asarray(p1, float)
    d = p1 - p0
    d /= np.linalg.norm(d)
    a = np.cross(d, [0, 1, 0] if abs(d[1]) < 0.9 else [1, 0, 0])
    a /= np.linalg.norm(a)
    b = np.cross(d, a)
    h, v = w / 2, (w if depth is None else depth) / 2
    ring = [a * h + b * v, -a * h + b * v, -a * h - b * v, a * h - b * v]
    V = np.array([p0 + r for r in ring] + [p1 + r for r in ring])
    F = []
    for i in range(4):
        j = (i + 1) % 4
        F += [[i, j, 4 + j], [i, 4 + j, 4 + i]]
    F += [[0, 2, 1], [0, 3, 2], [4, 5, 6], [4, 6, 7]]
    return V, np.array(F)


def polys(g):
    return [p for p in getattr(g, "geoms", [g]) if isinstance(p, Polygon) and not p.is_empty]


def triangulate(poly):
    """Earcut triangles of a polygon with holes -> (m, 3, 2) east/north."""
    rings = [np.asarray(poly.exterior.coords)[:-1, :2]] + [np.asarray(r.coords)[:-1, :2] for r in poly.interiors]
    rings = [r for r in rings if len(r) >= 3]
    if not rings:
        return np.zeros((0, 3, 2))
    flat = np.vstack(rings)
    tri = earcut.triangulate_float64(flat, np.cumsum([len(r) for r in rings]).astype(np.uint32))
    return flat[tri.reshape(-1, 3)]
