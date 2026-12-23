"""Mesh helpers shared by the engine export and the venue models.

Godot frame (metres): x = east, y = up, z = south, origin at config.ORIGIN_E/N.
Meshes are (vertices, faces[, colours]) arrays until merge() makes a trimesh;
glTF front faces are counter-clockwise.
"""
import math

import mapbox_earcut as earcut
import numpy as np
import shapely
import trimesh
from shapely.geometry import Polygon
from shapely.geometry.polygon import orient
from trimesh.visual import TextureVisuals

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


def godot_xyz(e, n, y):
    """Godot vertices of plan points (east, north) at Godot heights y."""
    e, n = np.asarray(e, float), np.asarray(n, float)
    return np.column_stack([gx(e), np.broadcast_to(np.asarray(y, float), e.shape), gz(n)])


def oriented(V, F, want):
    """Flip triangles whose normal points against `want` ((3,) or (m, 3) directions)."""
    F = np.array(F)
    nrm = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    flip = (nrm * np.broadcast_to(want, nrm.shape)).sum(-1) < 0
    F[flip] = F[flip][:, ::-1]
    return F


def prism(poly, bottom, top, wall, roof=None, floor=None, cuts=(), step=None, to3=godot_xyz):
    """Vertical prism over a plan polygon (holes allowed; each part of a multipolygon).

    bottom, top: heights, floats or functions (a, b) -> height at plan points.
    wall: a colour (rgb or rgba) or wall(out, mid, lo, hi) -> (m, 3|4) colours, one per wall
      segment, from the segments' outward unit normals and midpoints in plan and the band's
      heights (arrays of m).
    roof, floor: colours of the top and bottom faces; None leaves that side open.
    cuts: heights where the walls split into bands (each band gets its own wall() call).
    step: split ring edges to at most this length (for function heights).
    to3(a, b, h) -> (m, 3) vertices from plan coordinates and height; it must keep handedness
      (default godot_xyz: east/north plan, Godot y heights).
    Faces point outward, with separate vertices per face (flat shading). Returns mesh parts."""
    fb = bottom if callable(bottom) else (lambda a, b: np.full(np.shape(a), float(bottom)))
    ft = top if callable(top) else (lambda a, b: np.full(np.shape(a), float(top)))
    parts = []
    for p in polys(poly):
        p = orient(p, sign=1.0)                          # exterior CCW, holes CW: (dy, -dx) points out
        for colour, h, up in ((roof, ft, True), (floor, fb, False)):
            if colour is None:
                continue
            rings = [r for r in (np.asarray(q.coords)[:-1, :2] for q in [p.exterior] + list(p.interiors)) if len(r) >= 3]
            if not rings:
                continue
            flat = np.vstack(rings)
            tri = earcut.triangulate_float64(flat, np.cumsum([len(r) for r in rings]).astype(np.uint32))
            tri = tri.reshape(-1, 3).astype(np.int64)
            if not len(tri):
                continue
            d1, d2 = flat[tri[:, 1]] - flat[tri[:, 0]], flat[tri[:, 2]] - flat[tri[:, 0]]
            cw = (d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0] < 0) == up
            tri[cw] = tri[cw][:, ::-1]
            parts.append((to3(flat[:, 0], flat[:, 1], h(flat[:, 0], flat[:, 1])), tri, np.tile(colour, (len(flat), 1))))
        for ring in [p.exterior] + list(p.interiors):
            r = np.asarray((shapely.segmentize(ring, step) if step else ring).coords)[:, :2]
            A, B = r[:-1], r[1:]
            d = B - A
            ln = np.hypot(d[:, 0], d[:, 1])
            A, B, d, ln = A[ln > 1e-9], B[ln > 1e-9], d[ln > 1e-9], ln[ln > 1e-9]
            if not len(A):
                continue
            out, mid = np.column_stack([d[:, 1], -d[:, 0]]) / ln[:, None], (A + B) / 2
            la, lb, ha, hb = fb(A[:, 0], A[:, 1]), fb(B[:, 0], B[:, 1]), ft(A[:, 0], A[:, 1]), ft(B[:, 0], B[:, 1])
            levels = [None] + sorted(c for c in cuts) + [None]
            for c0, c1 in zip(levels[:-1], levels[1:]):
                lo_a, lo_b = (la, lb) if c0 is None else (np.maximum(la, c0), np.maximum(lb, c0))
                hi_a, hi_b = (ha, hb) if c1 is None else (np.minimum(ha, c1), np.minimum(hb, c1))
                ok = (hi_a > lo_a + 1e-3) | (hi_b > lo_b + 1e-3)
                if not ok.any():
                    continue
                m = int(ok.sum())
                a, b = A[ok], B[ok]
                q = np.stack([to3(a[:, 0], a[:, 1], lo_a[ok]), to3(b[:, 0], b[:, 1], lo_b[ok]),
                              to3(b[:, 0], b[:, 1], hi_b[ok]), to3(a[:, 0], a[:, 1], hi_a[ok])], 1)
                idx = np.arange(m)[:, None] * 4
                F = np.vstack([np.hstack([idx, idx + 1, idx + 2]), np.hstack([idx, idx + 2, idx + 3])])
                if callable(wall):
                    col = np.asarray(wall(out[ok], mid[ok], (lo_a[ok] + lo_b[ok]) / 2, (hi_a[ok] + hi_b[ok]) / 2), float)
                else:
                    col = np.tile(np.asarray(wall, float), (m, 1))
                parts.append((q.reshape(-1, 3), F, np.repeat(col, 4, axis=0)))
    return parts


def join(parts):
    """Mesh parts -> one (V, F, C) part (None if empty)."""
    parts = [p for p in parts if p is not None and len(p[1])]
    if not parts:
        return None
    n = np.cumsum([0] + [len(p[0]) for p in parts[:-1]])
    width = max(np.asarray(p[2]).shape[1] for p in parts)
    cs = [np.asarray(p[2], float) if np.asarray(p[2]).shape[1] == width
          else np.hstack([np.asarray(p[2], float), np.full((len(p[2]), 1), 255.0)]) for p in parts]
    return np.vstack([p[0] for p in parts]), np.vstack([p[1] + o for p, o in zip(parts, n)]), np.vstack(cs)


def polygon_mesh(poly, z_bottom, z_top, wall_rgb, roof_rgb):
    """Flat-roofed prism in Godot coordinates (walls from z_bottom, roof at z_top)."""
    return join(prism(poly, z_bottom, z_top, wall_rgb, roof_rgb)) if poly.area > 1e-9 else None


STRAIGHT_DEG = 4.0  # walls that turn less than this at a corner are one wall
WALL_STEP = 512.0   # over the longest wall (m): UV2.y counts walls in it


def wall_spans(parts):
    """Where each vertex of prism()'s parts is on its wall, (n, 2) for Godot's UV2: metres from the wall's right-hand end
    seen from outside, and the wall's width to 1/64 m plus WALL_STEP times its number (mod 512, so that a float32 holds
    it exactly). A roof or a floor has (0, 0), which no wall has."""
    out, number = [], 0
    for v, _, _ in parts:
        if np.ptp(v[:, 1]) < 1e-9:
            out.append(np.zeros((len(v), 2)))
            continue
        a, b = v[0::4][:, [0, 2]], v[1::4][:, [0, 2]]  # prism()'s quads: near end, far end, and the same again on top
        d = b - a
        ln = np.hypot(d[:, 0], d[:, 1])
        d /= ln[:, None]
        before = np.roll(d, 1, axis=0)
        corner = (d * before).sum(1) < math.cos(math.radians(STRAIGHT_DEG))
        corner |= np.abs(a - np.roll(b, 1, axis=0)).max(1) > 1e-3
        first = int(np.argmax(corner))  # a ring starts anywhere: count its walls from a corner
        order = np.roll(np.arange(len(ln)), -first)
        wall = np.cumsum(corner[order]) - (1 if corner.any() else 0)
        width = np.bincount(wall, ln[order])
        to_far = width[wall] - (np.cumsum(ln[order]) - np.concatenate([[0.0], np.cumsum(width)[:-1]])[wall])
        far = np.empty(len(ln))
        far[order] = to_far
        code = np.empty(len(ln))
        code[order] = np.round(np.minimum(width[wall], WALL_STEP - 1) * 64) / 64 + (number + wall) % 512 * WALL_STEP
        number += len(width)
        out.append(np.column_stack([np.column_stack([far + ln, far, far, far + ln]).ravel(), np.repeat(code, 4)]))
    return np.vstack(out)


def merge(parts, uvs=None, spans=None):
    """Mesh parts -> one Trimesh (None if empty). uvs: one (u, v) per part, which every vertex of it
    carries as Godot's UV (a building's identity, building_id.encode). spans: wall_spans() of each part, for UV2."""
    keep = [i for i, p in enumerate(parts) if p is not None]
    if not keep:
        return None
    vs, fs, cs, n = [], [], [], 0
    for i in keep:
        v, f, c = parts[i]
        vs.append(v)
        fs.append(f + n)
        c = np.asarray(c)
        cs.append(c if c.shape[1] == 4 else np.hstack([c, np.full((len(c), 1), 255)]))
        n += len(v)
    uv = None if uvs is None else np.repeat(np.asarray([uvs[i] for i in keep], float), [len(v) for v in vs], axis=0)
    out = trimesh.Trimesh(np.vstack(vs), np.vstack(fs), process=False, **painted(np.vstack(cs).astype(np.uint8), uv))
    if spans is not None:
        out.vertex_attributes[UV2] = np.vstack([spans[i] for i in keep]).astype(np.float32)
    return out


UV2 = "_UV2"  # trimesh writes attributes of its own names only: export_glb() gives this one glTF's


def painted(rgba, uv=None):
    """Trimesh arguments for vertices with colours (uint8) and, where there are any, Godot UVs. trimesh
    writes both only from a texture visual that holds the colours as an attribute, and it writes 1 - v."""
    if uv is None:
        return {"vertex_colors": rgba}
    visual = TextureVisuals(uv=np.column_stack([uv[:, 0], 1.0 - uv[:, 1]]))
    visual.vertex_attributes["color"] = rgba
    return {"visual": visual}


def paint_of(m):
    """(colours, Godot UVs or None) of a mesh made with painted()."""
    if not isinstance(m.visual, TextureVisuals):
        return m.visual.vertex_colors, None
    uv = m.visual.uv
    return m.visual.vertex_attributes["color"], np.column_stack([uv[:, 0], 1.0 - uv[:, 1]])


def flat_shaded(m):
    """The mesh with flat normals: a vertex is shared only by faces in one plane (normals equal to
    1e-3), and zero-area faces are dropped. Godot's glTF import makes no normals of its own, so a
    glb without them is lit and dressed by one default normal on every face."""
    fn = m.face_normals
    ok = m.area_faces > 1e-10
    faces, fn = m.faces[ok], fn[ok]
    q = np.round(fn * 1000).astype(np.int64)
    corners = np.column_stack([faces.reshape(-1), np.repeat(q, 3, axis=0)])
    key, first, inv = np.unique(corners, axis=0, return_index=True, return_inverse=True)
    vi = key[:, 0]
    rgba, uv = paint_of(m)
    out = trimesh.Trimesh(m.vertices[vi], inv.reshape(-1, 3), vertex_normals=np.repeat(fn, 3, axis=0)[first],
                          process=False, **painted(rgba[vi], None if uv is None else uv[vi]))
    if UV2 in m.vertex_attributes:
        out.vertex_attributes[UV2] = m.vertex_attributes[UV2][vi]
    return out


def strip_materials(tree):
    """Name the second UVs as glTF does, and take the placeholder material off a tree whose meshes carry UVs: the game dresses them itself, and
    with a material trimesh would read the glb back without the vertex colours that 90_preview.py reads."""
    for key in ("materials", "textures", "images", "samplers"):
        tree.pop(key, None)
    for mesh in tree["meshes"]:
        for primitive in mesh["primitives"]:
            primitive.pop("material", None)
            if UV2 in primitive["attributes"]:
                primitive["attributes"]["TEXCOORD_1"] = primitive["attributes"].pop(UV2)


def export_glb(meshes, path):
    """meshes: dict node_name -> Trimesh, written with flat normals. A '-col' suffix makes Godot
    build trimesh collision."""
    scene = trimesh.Scene()
    for name, m in meshes.items():
        if m is not None and len(m.faces):
            scene.add_geometry(flat_shaded(m), node_name=name, geom_name=name)
    if scene.geometry:
        path.parent.mkdir(parents=True, exist_ok=True)
        with_uv = any(isinstance(m.visual, TextureVisuals) for m in scene.geometry.values())
        scene.export(path, include_normals=True, **({"tree_postprocessor": strip_materials} if with_uv else {}))
        return True
    return False


def pin_import(glb, params):
    """Make Godot import `glb` with `params` ({"meshes/force_disable_compression": "true"}), whatever the importer's
    defaults say and whether or not the file has an .import yet. Godot fills in every option the file leaves out, and
    reimports a glb whose .import changed. An existing file keeps its other lines. Returns whether anything changed."""
    path = glb.with_name(glb.name + ".import")
    lines = path.read_text().splitlines() if path.exists() else ['[remap]', '', 'importer="scene"', 'type="PackedScene"']
    if "[params]" not in lines:
        lines += ["", "[params]", ""]
    changed = False
    for key, value in params.items():
        want = f"{key}={value}"
        at = lines.index("[params]") + 1
        end = next((i for i in range(at, len(lines)) if lines[i].startswith("[")), len(lines))
        have = [i for i in range(at, end) if lines[i].startswith(key + "=")]
        if have and lines[have[0]] != want:
            lines[have[0]] = want
            changed = True
        elif not have:
            while end > at and lines[end - 1] == "":
                end -= 1
            lines.insert(end, want)
            changed = True
    if changed or not path.exists():
        path.write_text("\n".join(lines) + "\n")
    return changed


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
