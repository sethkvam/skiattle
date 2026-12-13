"""CPU preview of the Godot scene for the views in game/captures.json.

Godot cannot open a window inside the build sandbox, so this ray-casts the
geometry the engine loads (heights.exr, engine y on Terrain3D's vertex grid, the
exported glb meshes and the tree instances) with Open3D/Embree and shades it
with the rules of the Godot materials: sun with a shadow ray, sky ambient, the
roof/facade split of building.gdshader, exponential fog, the procedural sky and
Godot's filmic tonemap. The look is approximate. The camera and geometry are
exact, so this is the check that every view is clear before anyone renders it.

usage: 90_preview.py [scale] [file ...]   -> data/out/preview/<file>
       90_preview.py --sites x,z,radius[,name] ...   -> data/out/preview/sites_<name>.png: the street sites
           (57_street_sites.py) round a Godot point, over the same geometry seen from above, and their counts
"""
import json
import math
import os
import sys
import time

os.environ["OPENCV_IO_ENABLE_OPENEXR"] = "1"
import cv2  # noqa: E402
import numpy as np  # noqa: E402
import open3d as o3d  # noqa: E402
import trimesh  # noqa: E402
from PIL import Image  # noqa: E402

Image.MAX_IMAGE_PIXELS = None  # the 2 m colour map is 150 Mpx

from config import OUT, ROOT  # noqa: E402

GAME = ROOT / "game"
PREVIEW = OUT / "preview"
W, H = 1920, 1080
LOW_RANGE = 3500.0 + 300.0          # seattle.gd visibility range for low building tiles
TREE_RANGE = 2600.0                  # seattle.gd visibility range for tree tiles (conifers)
DECIDUOUS_RANGE = 1600.0             # and for the bare deciduous ones
SHADOW_RANGE = 3000.0                # build_scene.gd directional_shadow_max_distance
TERRAIN, SOUND, LAKE, BUILDING, BRIDGE, LANDMARK, TREE, BACKDROP = range(8)
R_EFF = 6371000.0 / (1 - 0.13)       # Earth radius with standard refraction (backdrop.gdshader)
# The window grid, by the names in game/scripts/facade_layout.gd (tools/check_copies.py keeps them equal).
WINDOWS_OVER, CURTAIN_OVER = 0.2, 0.75
FLOOR_M, CURTAIN_FLOOR_M = 3.4, 4.0
BAY_M, CURTAIN_BAY_M = 3.2, 1.6
OPEN_W, CURTAIN_OPEN_W = 0.45, 0.88
OPEN_H, CURTAIN_OPEN_H = 0.5, 0.72
OPEN_MID = 0.55


def srgb_to_linear(c):
    c = np.asarray(c, float)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def linear_to_srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def filmic(c, white=1.0):
    """Godot 4 tonemap_filmic (exposure bias 2 folded into A and B)."""
    A, B, C, D, E, F = 0.22 * 4.0, 0.30 * 2.0, 0.10, 0.20, 0.01, 0.30

    def f(x):
        return (x * (A * x + C * B) + D * E) / (x * (A * x + B) + D * F) - E / F
    return f(np.maximum(c, 0)) / f(white)


def tres_color(text, key):
    import re
    m = re.search(key + r" = Color\(([^)]*)\)", text)
    return np.array([float(v) for v in m.group(1).split(",")[:3]])


def tres_float(text, key, default):
    import re
    m = re.search(r"\n" + key + r" = ([\d.e-]+)", text)
    return float(m.group(1)) if m else default


class Look:
    """Lighting parameters read from the files Godot uses."""

    def __init__(self, manifest):
        env = (GAME / "assets" / "environment.tres").read_text()
        self.sky_top = srgb_to_linear(tres_color(env, "sky_top_color"))
        self.sky_horizon = srgb_to_linear(tres_color(env, "sky_horizon_color"))
        self.ground_bottom = srgb_to_linear(tres_color(env, "ground_bottom_color"))
        self.ground_horizon = srgb_to_linear(tres_color(env, "ground_horizon_color"))
        self.fog_color = srgb_to_linear(tres_color(env, "fog_light_color"))
        self.fog_density = tres_float(env, "fog_density", 0.01)
        self.fog_sky = tres_float(env, "fog_sky_affect", 1.0)
        self.fog_aerial = tres_float(env, "fog_aerial_perspective", 0.0)
        self.ambient = tres_float(env, "ambient_light_energy", 1.0)
        alt, az = manifest.get("sun_altitude_azimuth_deg", (38.0, 320.0))
        a, z = math.radians(alt), math.radians(az)
        # Direction the light travels (Godot frame: x east, y up, z south).
        self.sun = -np.array([math.sin(z) * math.cos(a), math.sin(a), -math.cos(z) * math.cos(a)])

    def sky(self, d):
        y = np.clip(d[:, 1], -1, 1)
        ang = np.arccos(y)
        c_up = np.clip(1 - ang / (math.pi / 2), 0, 1)
        up = self.sky_horizon + (self.sky_top - self.sky_horizon) * np.clip(1 - (1 - c_up) ** (1 / 0.15), 0, 1)[:, None]
        c_dn = np.clip((ang - math.pi / 2) / (math.pi / 2), 0, 1)
        dn = self.ground_horizon + (self.ground_bottom - self.ground_horizon) * np.clip(1 - (1 - c_dn) ** (1 / 0.02), 0, 1)[:, None]
        s = np.where((y >= 0)[:, None], up, dn)
        sun_disk = np.clip((d @ -self.sun - 0.9995) / 0.0005, 0, 1)[:, None] * 4.0
        return s * (1 - self.fog_sky) + self.fog_color * self.fog_sky + sun_disk

    def irradiance(self, n):
        """Cosine-weighted sky light for normal n, sampled on a fixed hemisphere set."""
        if not hasattr(self, "_dirs"):
            rng = np.random.default_rng(1)
            v = rng.normal(size=(256, 3))
            self._dirs = v / np.linalg.norm(v, axis=1, keepdims=True)
            self._rad = self.sky(self._dirs)
        w = np.clip(n @ self._dirs.T, 0, None)
        return (w @ self._rad) / (w.sum(1, keepdims=True) + 1e-9)


# ---------------------------------------------------------------- scene ------

class Scene:
    def __init__(self):
        t0 = time.time()
        self.m = json.loads((GAME / "manifest.json").read_text())
        self.k = self.m["exaggeration"]
        self.h = cv2.imread(self.m["heights"], cv2.IMREAD_UNCHANGED)
        self.color = np.asarray(Image.open(self.m["color"]).convert("RGB"))
        self.ip = np.array(self.m["import_position"])[[0, 2]]
        self.sp = self.m["vertex_spacing"]
        self.tiles = {}
        for b in self.m["buildings"]:
            p = GAME / b["path"].replace("res://", "")
            mesh = trimesh.load(p, force="mesh")
            c = mesh.bounds.mean(0)
            self.tiles[p.name] = (b["kind"], mesh, c)
        self.extras = {}
        for path in self.m["extras"]:
            p = GAME / path.replace("res://", "")
            sc = trimesh.load(p, force="scene")
            for node in sc.graph.nodes_geometry:       # one entry per node: "_facade" nodes get the building shader
                tf, geom = sc.graph[node]
                self.extras[f"{p.stem}/{node}"] = sc.geometry[geom].copy().apply_transform(tf)
        self.trees = self.load_trees()
        print(f"scene loaded in {time.time() - t0:.1f}s", flush=True)

    def load_trees(self):
        """[(mesh, [(tile centre, instance buffer)], draw range)] per tree kind (pipeline/treekit.py)."""
        info = self.m.get("trees")
        if not info:
            return []
        out = []
        for name, kd in (info.get("kinds") or {"conifer": info}).items():
            mesh = trimesh.load(GAME / kd["mesh"].replace("res://", ""), force="mesh")
            tiles = []
            for t in kd["tiles"]:
                buf = np.fromfile(GAME / t["buffer"].replace("res://", "").replace(".res", ".bin"), np.float32)
                tiles.append((np.array(t["center"]), buf.reshape(-1, 12)))
            out.append((mesh, tiles, DECIDUOUS_RANGE if name == "deciduous" else TREE_RANGE))
        return out

    def ground(self, x, z):
        """Bilinear terrain height (engine units) at Godot x, z, like Terrain3D get_height."""
        j, i = (x - self.ip[0]) / self.sp, (z - self.ip[1]) / self.sp
        j0, i0 = int(math.floor(j)), int(math.floor(i))
        fj, fi = j - j0, i - i0
        a = self.h[i0:i0 + 2, j0:j0 + 2].astype(float)
        return a[0, 0] * (1 - fi) * (1 - fj) + a[0, 1] * (1 - fi) * fj + a[1, 0] * fi * (1 - fj) + a[1, 1] * fi * fj

    def grid(self, cx, cz, radius, step, lower=0.0):
        """Terrain triangles within a square of `radius` around (cx, cz), every `step` vertices."""
        Hh, Ww = self.h.shape
        j0 = max(int((cx - radius - self.ip[0]) / self.sp) // step * step, 0)
        j1 = min(int((cx + radius - self.ip[0]) / self.sp) // step * step + step, (Ww - 1) // step * step)
        i0 = max(int((cz - radius - self.ip[1]) / self.sp) // step * step, 0)
        i1 = min(int((cz + radius - self.ip[1]) / self.sp) // step * step + step, (Hh - 1) // step * step)
        ii, jj = np.arange(i0, i1 + 1, step), np.arange(j0, j1 + 1, step)
        sub = self.h[np.ix_(ii, jj)].astype(np.float32)
        X, Z = self.ip[0] + self.sp * jj, self.ip[1] + self.sp * ii
        V = np.column_stack([np.tile(X, len(ii)), (sub - lower).ravel(), np.repeat(Z, len(jj))])
        r, c = len(ii), len(jj)
        idx = np.arange(r * c).reshape(r, c)
        a, b, cc, d = idx[:-1, :-1].ravel(), idx[:-1, 1:].ravel(), idx[1:, :-1].ravel(), idx[1:, 1:].ravel()
        F = np.vstack([np.column_stack([a, cc, b]), np.column_stack([b, cc, d])])
        return V, F

    def build(self, cam):
        cx, cz = cam[0], cam[2]
        parts = []  # (V, F, group, per-face rgba)

        def add(V, F, group, rgba):
            parts.append((np.asarray(V, np.float32), np.asarray(F, np.int64), group, rgba))

        for radius, step, lower in ((1200, 1, 0.0), (6000, 4, 0.4), (40000, 16, 1.5)):
            V, F = self.grid(cx, cz, radius, step, lower)
            add(V, F, TERRAIN, None)
        s = 400000.0
        lvl = self.m["puget_sound_level"]
        add([[-s, lvl, -s], [s, lvl, -s], [s, lvl, s], [-s, lvl, s]], [[0, 2, 1], [0, 3, 2]], SOUND,
            np.tile([71, 97, 112, 255], (2, 1)))
        for name, (kind, mesh, c) in self.tiles.items():
            if kind == "low" and math.hypot(c[0] - cx, c[2] - cz) > LOW_RANGE:
                continue
            fc = mesh.visual.vertex_colors[mesh.faces[:, 0]]
            add(mesh.vertices, mesh.faces, BUILDING, fc)
        for name, mesh in self.extras.items():
            g = LAKE if "lake" in name else BRIDGE if "bridge" in name else BACKDROP if "backdrop" in name else \
                BUILDING if "_facade" in name else LANDMARK
            V = np.array(mesh.vertices)
            if g == BACKDROP:  # backdrop.gdshader: stretched curvature relative to the camera
                x0, z0, x1, z1 = self.m["aoi_godot"]
                o = np.hypot(np.maximum(np.maximum(x0 - V[:, 0], V[:, 0] - x1), 0),
                             np.maximum(np.maximum(z0 - V[:, 2], V[:, 2] - z1), 0))
                s_ = np.clip(o / 5000.0, 0, 1)
                V[:, 1] -= s_ * self.m["tower_scale"] * ((V[:, 0] - cx) ** 2 + (V[:, 2] - cz) ** 2) / (2 * R_EFF)
            add(V, mesh.faces, g, mesh.visual.vertex_colors[mesh.faces[:, 0]])
        for tm, tiles, reach in self.trees or []:
            tv, tf = np.asarray(tm.vertices), np.asarray(tm.faces)
            tc = tm.visual.vertex_colors[tm.faces[:, 0]]
            for c, buf in tiles:
                if math.hypot(c[0] - cx, c[2] - cz) > reach:
                    continue
                B = buf[:, [0, 1, 2, 4, 5, 6, 8, 9, 10]].reshape(-1, 3, 3)
                o = buf[:, [3, 7, 11]]
                V = np.einsum("nij,vj->nvi", B, tv) + o[:, None]
                F = (tf[None] + (np.arange(len(buf)) * len(tv))[:, None, None]).reshape(-1, 3)
                add(V.reshape(-1, 3), F, TREE, np.tile(tc, (len(buf), 1)))

        n = 0
        Vs, Fs, G, C = [], [], [], []
        for V, F, g, rgba in parts:
            Vs.append(V)
            Fs.append(F + n)
            G.append(np.full(len(F), g, np.int8))
            C.append(np.zeros((len(F), 4), np.uint8) if rgba is None else np.asarray(rgba, np.uint8))
            n += len(V)
        self.V = np.vstack(Vs).astype(np.float32)
        self.F = np.vstack(Fs).astype(np.uint32)
        self.G = np.concatenate(G)
        self.C = np.vstack(C)
        rc = o3d.t.geometry.RaycastingScene()
        rc.add_triangles(o3d.core.Tensor(self.V), o3d.core.Tensor(self.F))
        self.rc = rc
        return len(self.F)

    def cast(self, origins, dirs, cull=True):
        """Nearest hit per ray. With cull, back faces of single-sided materials are
        skipped as Godot does (water and bridges are two-sided)."""
        origins = np.asarray(origins, np.float32)
        t = np.full(len(dirs), np.inf, np.float32)
        prim = np.full(len(dirs), -1, np.int64)
        nrm = np.zeros((len(dirs), 3), np.float32)
        todo = np.arange(len(dirs))
        start = np.zeros(len(dirs), np.float32)
        for _ in range(4 if cull else 1):
            rays = np.hstack([origins[todo] + dirs[todo] * start[todo, None], dirs[todo]]).astype(np.float32)
            hit = self.rc.cast_rays(o3d.core.Tensor(rays))
            th, pr, nm = hit["t_hit"].numpy(), hit["primitive_ids"].numpy().astype(np.int64), hit["primitive_normals"].numpy()
            ok = np.isfinite(th)
            back = np.zeros(len(todo), bool)
            if cull:
                g = self.G[np.where(ok, pr, 0)]
                back = ok & ((nm * dirs[todo]).sum(1) > 0) & ~np.isin(g, [SOUND, LAKE, BRIDGE])
            done = ok & ~back
            t[todo[done]] = start[todo[done]] + th[done]
            prim[todo[done]] = pr[done]
            nrm[todo[done]] = nm[done]
            start[todo[back]] += th[back] + 0.01
            todo = todo[back]
            if not len(todo):
                break
        return t, prim, nrm


# ---------------------------------------------------------------- camera -----

def camera(shot, scene):
    """(eye, forward, right, up, tan_half_w, tan_half_h) in the Godot frame."""
    if "eye_up" in shot:  # legacy format: heights from the terrain, vertical fov
        e, t = shot["eye"], shot["target"]
        eye = np.array([e[0], scene.ground(e[0], e[1]) + shot["eye_up"], e[1]])
        tgt = np.array([t[0], scene.ground(t[0], t[1]) + shot["target_up"], t[1]])
        th = math.tan(math.radians(shot["fov"]) / 2)
        tw = th * W / H
    else:
        eye, tgt = np.array(shot["eye"], float), np.array(shot["target"], float)
        tw = math.tan(math.radians(shot["hfov"]) / 2)
        th = tw * H / W
    f = tgt - eye
    f /= np.linalg.norm(f)
    r = np.cross(f, [0, 1, 0])
    r /= np.linalg.norm(r)
    u = np.cross(r, f)
    return eye, f, r, u, tw, th


# ---------------------------------------------------------------- shading ----

def pulse_coverage(x, a, b, w):
    """Box-filtered fraction of [x - w/2, x + w/2] covered by the repeating pulse [a, b) of period 1."""
    def F(t):
        return np.floor(t) * (b - a) + np.clip(t - np.floor(t), a, b) - a
    w = np.maximum(w, 1e-4)
    return (F(x + w / 2) - F(x - w / 2)) / w


def facade(pos, n, rgba, footprint):
    """Wall albedo and window share per hit: the far tone of building.gdshader's plain wall and curtain wall.

    The finishes of a building's class and ID (brick, stone, their bays, coated glass: task V5) aren't drawn: every
    wall keeps its facade colour, with the landmarks' window grid and panes."""
    style = rgba[:, 3] / 255.0
    curtain = style > CURTAIN_OVER
    wall = srgb_to_linear(rgba[:, :3] / 255.0)
    t = np.column_stack([-n[:, 2], n[:, 0]])
    t /= np.linalg.norm(t, axis=1, keepdims=True) + 1e-9
    bay = np.where(curtain, CURTAIN_BAY_M, BAY_M)
    floor_h = np.where(curtain, CURTAIN_FLOOR_M, FLOOR_M)
    u = (pos[:, 0] * t[:, 0] + pos[:, 2] * t[:, 1]) / bay
    v = pos[:, 1] / floor_h
    wx = np.where(curtain, CURTAIN_OPEN_W, OPEN_W)
    wy = np.where(curtain, CURTAIN_OPEN_H, OPEN_H)
    cu = pulse_coverage(u, 0.5 - wx / 2, 0.5 + wx / 2, footprint / bay)
    cv = pulse_coverage(v, OPEN_MID - wy / 2, OPEN_MID + wy / 2, footprint / floor_h)
    win = np.where(style > WINDOWS_OVER, cu * cv, 0.0)
    glass = srgb_to_linear(np.array([0.13, 0.17, 0.22]))
    alb = wall * (1 - win[:, None]) + glass * win[:, None]
    return alb, win


def render(scene, look, shot, scale):
    w, h = int(W * scale), int(H * scale)
    eye, f, r, u, tw, th = camera(shot, scene)
    ntri = scene.build(eye)
    px, py = np.meshgrid((np.arange(w) + 0.5) / w * 2 - 1, (np.arange(h) + 0.5) / h * 2 - 1)
    d = f[None] + (px.ravel() * tw)[:, None] * r[None] - (py.ravel() * th)[:, None] * u[None]
    d /= np.linalg.norm(d, axis=1, keepdims=True)
    o = np.repeat(eye[None], len(d), 0)
    t, prim, nrm = scene.cast(o, d)
    hit = np.isfinite(t)
    out = look.sky(d)
    hp = o[hit] + d[hit] * t[hit, None]
    tri = prim[hit]
    g = scene.G[tri]
    n = nrm[hit]
    n = np.where(((n * d[hit]).sum(1) > 0)[:, None] & np.isin(g, [SOUND, LAKE, BRIDGE])[:, None], -n, n)
    rgba = scene.C[tri].astype(float)
    alb = srgb_to_linear(rgba[:, :3] / 255.0)
    rough = np.full(len(tri), 0.85)

    # Terrain colour from the Terrain3D colour map.
    m = g == TERRAIN
    j = np.clip(((hp[m, 0] - scene.ip[0]) / scene.sp).round().astype(int), 0, scene.color.shape[1] - 1)
    i = np.clip(((hp[m, 2] - scene.ip[1]) / scene.sp).round().astype(int), 0, scene.color.shape[0] - 1)
    alb[m] = srgb_to_linear(scene.color[i, j] / 255.0) * 0.92
    # Buildings: snow on roofs, facades with windows.
    m = g == BUILDING
    roof = m & (n[:, 1] > 0.6)
    wallm = m & ~roof
    alb[roof] = srgb_to_linear(np.array([0.93, 0.95, 0.98]))
    pix = 2 * tw / w
    footprint = t[hit][wallm] * pix / np.maximum(np.abs((n[wallm] * d[hit][wallm]).sum(1)), 0.15)
    if scene.m.get("building_shader"):
        fa, win = facade(hp[wallm], n[wallm], rgba[wallm], footprint)
        alb[wallm] = fa
    else:
        win = np.zeros(int(wallm.sum()))
    rough[wallm] = 0.85 - 0.7 * win
    water = np.isin(g, [SOUND, LAKE])
    rough[water] = 0.06

    # Direct sun with a shadow ray, plus sky ambient.
    ndl = np.clip(n @ -look.sun, 0, None)
    lit = ndl > 0
    near = t[hit] < SHADOW_RANGE
    test = np.nonzero(lit & near)[0]
    if len(test):
        so = hp[test] + n[test] * 0.3
        st, _, _ = scene.cast(so, np.repeat(-look.sun[None], len(test), 0))
        ndl[test[np.isfinite(st)]] = 0.0
    amb = look.irradiance(n) * look.ambient
    col = alb * (ndl[:, None] * 1.0 + amb)
    # Mirror-ish sky reflection for water and glass (Fresnel, Schlick).
    refl_w = np.zeros(len(tri))
    cosv = np.clip(-(n * d[hit]).sum(1), 0, 1)
    fres = 0.04 + 0.96 * (1 - cosv) ** 5
    refl_w[water] = np.minimum(fres[water], 0.3)  # wave normals in seattle.gd break up the grazing mirror
    refl_w[wallm] = (fres[wallm] * 0.8 + 0.1) * (0.85 - rough[wallm]) / 0.7
    rd = d[hit] - 2 * (d[hit] * n).sum(1, keepdims=True) * n
    col = col * (1 - refl_w[:, None]) + look.sky(rd) * refl_w[:, None]
    fog = 1 - np.exp(-look.fog_density * t[hit])
    fog_col = look.fog_color * (1 - look.fog_aerial) + look.sky(d[hit]) * look.fog_aerial
    col = col * (1 - fog[:, None]) + fog_col * fog[:, None]
    out[hit] = col
    img = (linear_to_srgb(filmic(out)) * 255).round().astype(np.uint8).reshape(h, w, 3)

    tt = np.where(hit, t, np.inf).reshape(h, w)
    gg = np.full(len(d), -1, np.int8)
    gg[hit] = g
    stats = {"triangles": ntri, "eye": np.round(eye, 2).tolist(),
             "frac_closer_30m": round(float((tt < 30).mean()), 3),
             "frac_closer_100m": round(float((tt < 100).mean()), 3),
             "frac_sky": round(float((~hit).mean()), 3),
             "frac_building": round(float((gg == BUILDING).mean()), 3),
             "eye_clearance_m": round(float(scene.clearance(eye)), 1) if hasattr(scene, "clearance") else None}
    return img, stats


# ---------------------------------------------------------------- sites ------

def site_plan(scene, x, z, r, px=1400):
    """A square of the city from straight above, north up, with the street sites drawn on it: green walls took a
    site (yellow where its clearance is uncertain), red ones were turned down, blue rings are the roofs' free
    circles, and the grey grid is the cells. Returns the image and {what: count} over the square."""
    from collections import Counter
    from PIL import ImageDraw
    folder = GAME / "assets" / "street_sites"
    index = json.loads((folder / "index.json").read_text())
    cell, per_tile, tiles = index["grid"]["cell_m"], index["tile_cells"], {}
    scene.build(np.array([x, 0.0, z]))
    u = (np.arange(px) + 0.5) / px * 2 - 1
    X, Z = np.meshgrid(x + r * u, z + r * u)
    d = np.tile(np.array([[0.0, -1.0, 0.0]]), (px * px, 1))
    t, prim, n = scene.cast(np.column_stack([X.ravel(), np.full(px * px, 3000.0), Z.ravel()]), d)
    g = np.where(np.isfinite(t), scene.G[prim], SOUND)
    j = np.clip(((X.ravel() - scene.ip[0]) / scene.sp).round().astype(int), 0, scene.color.shape[1] - 1)
    i = np.clip(((Z.ravel() - scene.ip[1]) / scene.sp).round().astype(int), 0, scene.color.shape[0] - 1)
    rgb = scene.color[i, j].astype(float)
    rgb[g == BUILDING] = (150, 152, 158)
    rgb[np.isin(g, [LANDMARK, BRIDGE])] = (186, 160, 130)
    rgb[np.isin(g, [SOUND, LAKE])] = (71, 97, 112)
    rgb *= np.clip(0.62 + 0.45 * (n @ np.array([-0.45, 0.77, -0.45])), 0.45, 1.0)[:, None]
    img = Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8).reshape(px, px, 3))
    draw, s = ImageDraw.Draw(img), px / (2 * r)

    def at(a, b):
        return (a - x + r) * s, (b - z + r) * s

    def wall(a, b, nx, nz, w, colour):
        h = w / 2 - 0.3
        draw.line([at(a - nz * h, b + nx * h), at(a + nz * h, b - nx * h)], fill=colour, width=4)
        draw.line([at(a, b), at(a + 3 * nx, b + 3 * nz)], fill=colour, width=2)

    lo = [int((c - r) // cell) for c in (x, z)]
    hi = [int((c + r) // cell) for c in (x, z)]
    for k in range(lo[0], hi[0] + 1):
        draw.line([at(k * cell, z - r), at(k * cell, z + r)], fill=(120, 124, 132))
    for k in range(lo[1], hi[1] + 1):
        draw.line([at(x - r, k * cell), at(x + r, k * cell)], fill=(120, 124, 132))

    def inside(a, b):
        return abs(a - x) <= r and abs(b - z) <= r

    count, rejects = Counter(), PREVIEW / "street_sites_rejects.json"
    if rejects.exists():
        for a, b, why, w, nx, nz in json.loads(rejects.read_text()):
            if inside(a, b):
                count[why] += 1
                wall(a, b, nx, nz, w, (214, 48, 49))
    else:
        print("no street_sites_rejects.json: run 57_street_sites.py --rejects ../data/out/preview/street_sites_rejects.json", flush=True)
    for cx in range(lo[0], hi[0] + 1):
        for cz in range(lo[1], hi[1] + 1):
            t = (cx // per_tile, cz // per_tile)
            if t not in tiles:
                f = folder / f"tile_{t[0]}_{t[1]}.json"
                tiles[t] = json.loads(f.read_text())["cells"] if f.exists() else {}
            got = tiles[t].get(f"{cx},{cz}", {"sites": [], "roofs": []})
            for q in got["roofs"]:
                if inside(q["at"][0], q["at"][2]):
                    count["roofs"] += 1
                    (a, b), w = at(q["at"][0], q["at"][2]), q["radius_m"] * s
                    draw.ellipse([a - w, b - w, a + w, b + w], outline=(40, 110, 200), width=2)
            for q in got["sites"]:
                if inside(q["at"][0], q["at"][2]):
                    count["sites"] += 1
                    count["uncertain"] += q["uncertain"]
                    wall(q["at"][0], q["at"][2], *q["normal"], q["width_m"], (214, 170, 20) if q["uncertain"] else (20, 140, 60))
    return img, dict(count.most_common())


def main():
    args = sys.argv[1:]
    if args[:1] == ["--sites"]:
        scene = Scene()
        scene.trees = []            # their crowns would hide the walls
        PREVIEW.mkdir(parents=True, exist_ok=True)
        for k, spot in enumerate(args[1:]):
            x, z, r, *name = spot.split(",")
            f = PREVIEW / f"sites_{name[0] if name else k}.png"
            img, count = site_plan(scene, float(x), float(z), float(r))
            img.save(f)
            print(f"{f.name}: {count}", flush=True)
        return
    scale = float(args.pop(0)) if args and args[0].replace(".", "").isdigit() else 0.5
    shots = json.loads((GAME / "captures.json").read_text())
    if args:
        shots = [s for s in shots if s["file"] in args]
    shots = [s for s in shots if "ortho_center" not in s]
    scene = Scene()
    look = Look(scene.m)
    PREVIEW.mkdir(parents=True, exist_ok=True)
    report = {}
    for s in shots:
        t0 = time.time()
        img, st = render(scene, look, s, scale)
        Image.fromarray(img).save(PREVIEW / s["file"])
        report[s["file"]] = st
        print(f'{s["file"]}: {st} in {time.time() - t0:.1f}s', flush=True)
    (PREVIEW / "preview_report.json").write_text(json.dumps(report, indent=1))


if __name__ == "__main__":
    main()
