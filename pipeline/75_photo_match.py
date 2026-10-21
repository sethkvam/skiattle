"""Photo-match from Kerry Park: real photo vs the engine geometry at true scale.

Photo: "Space Needle and Seattle skyline from Kerry Park with waxing gibbous
moon, 27 June 2026" by Guywelch2000, CC BY 4.0 (Wikimedia Commons), 3840 px.
Camera position and field of view come from its EXIF (GPS 47.629427,
-122.360143; 150 mm 35 mm-equivalent), eye 1.6 m above the lidar ground.

Resection: orientation (yaw, pitch, roll) and the horizontal camera position
(EXIF GPS as a prior, sigma 10 m) are fitted to hand-annotated control points
whose 3D positions come from the lidar: Space Needle spire tip and saucer rim
tips, Columbia Center's penthouse top and 1201 Third Avenue's crown lantern.
Validation is leave-one-out: each tower is predicted from a fit that excludes
it. Pass: every held-out point within 2 % of frame width.

Rendering: Open3D RaycastingScene (Embree, CPU) over the same meshes the engine
gets (50_export_engine.polygon_mesh / space_needle_mesh at k = 1) plus the 2 m
terrain. Writes data/out/photo_match_*.png and photo_match.json.
"""
import importlib.util
import json
import math
from pathlib import Path

import geopandas as gpd
import numpy as np
import open3d as o3d
import rasterio
import rasterio.features
from PIL import Image, ImageDraw
from pyproj import Transformer
from scipy.optimize import least_squares
from shapely.geometry import MultiPolygon

from config import CRS, ORIGIN_E, ORIGIN_N, OUT, RAW

spec = importlib.util.spec_from_file_location("export", Path(__file__).with_name("50_export_engine.py"))
ex = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ex)

PHOTO = RAW / "photo" / "kerry_2026.jpg"
W, H = 3840, 2560
CAM_LON, CAM_LAT, EYE = -122.360143, 47.629427, 1.6
HFOV = 2 * math.atan(18 / 150)  # 150 mm equivalent on a 36 mm wide frame
FX = (W / 2) / math.tan(HFOV / 2)
# Hand-annotated on the full-resolution photo (zoomed crops, +/- 2 px).
APEX_PX = (1882.5, 18.0)
RIM_L_PX, RIM_R_PX = (1594.0, 427.0), (2168.0, 429.0)
TOWER_PX = {"Columbia Center": (2133.0, 625.0),      # top edge of the rooftop penthouse
            "1201 Third Avenue": (2861.0, 801.0)}    # top of the crown lantern
GPS_SIGMA = 10.0
RENDER_SCALE = 0.5
VIEW_RANGE = 6000.0


def look(yaw, pitch, roll):
    """Camera basis in the Godot frame (x east, y up, z south). yaw from north, clockwise."""
    f = np.array([math.sin(yaw) * math.cos(pitch), math.sin(pitch), -math.cos(yaw) * math.cos(pitch)])
    r0 = np.array([math.cos(yaw), 0.0, math.sin(yaw)])
    u0 = np.cross(r0, f)
    r = r0 * math.cos(roll) + u0 * math.sin(roll)
    u = np.cross(r, f)
    return f, r, u


def project(p, cam, basis, fx=FX):
    f, r, u = basis
    d = p - cam
    z = d @ f
    return np.array([W / 2 + fx * (d @ r) / z, H / 2 - fx * (d @ u) / z])


def roof_plateau(b, name, dsm):
    """Highest flat lidar plateau (>= 30 cells, so not an antenna) on a named building."""
    geom = b[b["name"] == name].union_all()
    win = rasterio.windows.from_bounds(*geom.bounds, dsm.transform).round_offsets().round_lengths()
    a = dsm.read(1, window=win)
    tr = dsm.window_transform(win)
    inside = rasterio.features.rasterize([(geom, 1)], out_shape=a.shape, transform=tr).astype(bool)
    v = a[inside]
    hist, edges = np.histogram(v, bins=np.arange(v.min(), v.max() + 0.5, 0.5))
    top = edges[np.nonzero(hist >= 30)[0].max()]
    sel = inside & (a >= top - 0.5) & (a <= top + 1.0)
    rr, cc = np.nonzero(sel)
    xs, ys = rasterio.transform.xy(tr, rr, cc)
    return np.array([np.mean(xs) - ORIGIN_E, float(np.median(a[sel])), ORIGIN_N - np.mean(ys)])


def scene_meshes(cam):
    b = gpd.read_file(OUT / "buildings.gpkg")
    cx, cz = cam[0] + ORIGIN_E, ORIGIN_N - cam[2]
    b = b[b.distance(gpd.points_from_xy([cx], [cz])[0]) < VIEW_RANGE].reset_index(drop=True)
    verts, faces, owner = [], [], []
    n = 0
    for i, (geom, base, h) in enumerate(zip(b.geometry, b.base, b.height)):
        for p in (geom.geoms if isinstance(geom, MultiPolygon) else [geom]):
            m = ex.polygon_mesh(p, base - 2.0, base + h, (0, 0, 0), (0, 0, 0))
            if m is None:
                continue
            verts.append(m[0])
            faces.append(m[1] + n)
            owner.append(np.full(len(m[1]), i))
            n += len(m[0])
    needle = ex.space_needle_mesh(1.0)
    verts.append(np.asarray(needle.vertices))
    faces.append(np.asarray(needle.faces) + n)
    owner.append(np.full(len(needle.faces), -2))
    n += len(needle.vertices)

    with rasterio.open(OUT / "dem_1m.tif") as dem:
        x0, y0 = cx - VIEW_RANGE, cz - VIEW_RANGE
        win = rasterio.windows.from_bounds(x0, y0, cx + VIEW_RANGE, cz + VIEW_RANGE, dem.transform)
        step = 4
        a = dem.read(1, window=win, out_shape=(int(2 * VIEW_RANGE / step), int(2 * VIEW_RANGE / step)))
    rows, cols = a.shape
    jj, ii = np.meshgrid(np.arange(cols), np.arange(rows))
    tv = np.column_stack([(x0 + (jj.ravel() + 0.5) * step) - ORIGIN_E, np.maximum(a.ravel(), 1.31),
                          ORIGIN_N - (y0 + 2 * VIEW_RANGE - (ii.ravel() + 0.5) * step)])
    idx = ii * cols + jj
    q = np.column_stack([idx[:-1, :-1].ravel(), idx[1:, :-1].ravel(), idx[1:, 1:].ravel(), idx[:-1, 1:].ravel()])
    tf = np.vstack([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])
    verts.append(tv)
    faces.append(tf + n)
    owner.append(np.full(len(tf), -1))
    return np.vstack(verts), np.vstack(faces), np.concatenate(owner), b


def main():
    to_utm = Transformer.from_crs(4326, CRS, always_xy=True)
    e, n = to_utm.transform(CAM_LON, CAM_LAT)
    with rasterio.open(OUT / "dem_1m.tif") as dem:
        ground = float(next(dem.sample([(e, n)]))[0])
    cam = np.array([e - ORIGIN_E, ground + EYE, ORIGIN_N - n])

    prof = json.loads((OUT / "space_needle_profile.json").read_text())
    zr = np.array(prof["profile"])
    upper = zr[zr[:, 0] > prof["ground_m"] + 120]
    z_rim, r_rim = upper[upper[:, 1].argmax()]
    axis = np.array([prof["axis_e"] - ORIGIN_E, 0.0, ORIGIN_N - prof["axis_n"]])
    apex3 = axis + [0, prof["top_m"], 0]
    rim3 = axis + [0, z_rim, 0]

    allb = gpd.read_file(OUT / "buildings.gpkg", columns=["name"])
    with rasterio.open(OUT / "dsm_1m.tif") as dsm:
        towers3 = {k: roof_plateau(allb, k, dsm) for k in TOWER_PX}

    d = apex3 - cam
    p0 = [math.atan2(d[0], -d[2]), math.atan2(d[1], math.hypot(d[0], d[2])), 0.0, 0.0, 0.0, 0.0]

    def camera(p):
        """p = yaw, pitch, roll, shift east, shift north, log(fx / fx_exif)."""
        return cam + np.array([p[3], 0.0, -p[4]]), look(*p[:3]), FX * math.exp(p[5])

    def resid(p, use, free_fx):
        c, bs, fx = camera(p if free_fx else [*p[:5], 0.0])
        side = bs[1] * r_rim  # rim silhouette tips sit perpendicular to the view
        r = [project(apex3, c, bs, fx) - APEX_PX,
             project(rim3 - side, c, bs, fx) - RIM_L_PX, project(rim3 + side, c, bs, fx) - RIM_R_PX]
        r += [project(towers3[k], c, bs, fx) - TOWER_PX[k] for k in use]
        return np.concatenate(r + [np.array(p[3:5]) / GPS_SIGMA * 2.0])  # GPS prior, ~2 px per sigma

    variants = {}
    for label, free_fx in (("exif_focal", False), ("self_calibrated_focal", True)):
        loo = {}
        for held in TOWER_PX:
            use = [k for k in TOWER_PX if k != held]
            f_ = least_squares(resid, p0, args=(use, free_fx))
            c, bs, fx = camera(f_.x if free_fx else [*f_.x[:5], 0.0])
            err = project(towers3[held], c, bs, fx) - TOWER_PX[held]
            loo[held] = {"error_px": np.round(err, 1).tolist(),
                         "error_pct_of_frame_width": round(float(np.hypot(*err) / W * 100), 2),
                         "camera_shift_m": np.round(f_.x[3:5], 1).tolist(), "fx_px": round(fx)}
        fit = least_squares(resid, p0, args=(list(TOWER_PX), free_fx))
        variants[label] = {"fit": fit, "free_fx": free_fx, "leave_one_out": loo,
                           "pass": all(v["error_pct_of_frame_width"] <= 2.0 for v in loo.values())}
    best = variants["self_calibrated_focal"]
    cam, basis, fx_fit = camera(best["fit"].x)

    # Saucer width implied by the final camera and the lidar lathe radius.
    side = basis[1] * r_rim
    pred_w = project(rim3 + side, cam, basis, fx_fit)[0] - project(rim3 - side, cam, basis, fx_fit)[0]
    photo_w = RIM_R_PX[0] - RIM_L_PX[0]

    # Render.
    V, F, owner, b = scene_meshes(cam)
    mesh = o3d.t.geometry.TriangleMesh(o3d.core.Tensor(V.astype(np.float32)), o3d.core.Tensor(F.astype(np.int32)))
    rc = o3d.t.geometry.RaycastingScene()
    rc.add_triangles(mesh)
    w, h = int(W * RENDER_SCALE), int(H * RENDER_SCALE)
    px, py = np.meshgrid((np.arange(w) + 0.5) / RENDER_SCALE, (np.arange(h) + 0.5) / RENDER_SCALE)
    f, r, u = basis
    dirs = f[None] + ((px.ravel() - W / 2) / fx_fit)[:, None] * r[None] - ((py.ravel() - H / 2) / fx_fit)[:, None] * u[None]
    dirs /= np.linalg.norm(dirs, axis=1, keepdims=True)
    rays = np.hstack([np.repeat(cam[None], len(dirs), 0), dirs]).astype(np.float32)
    hit = rc.cast_rays(o3d.core.Tensor(rays))
    tri = hit["primitive_ids"].numpy().astype(np.int64)
    t_hit = hit["t_hit"].numpy()
    nrm = hit["primitive_normals"].numpy()
    valid = np.isfinite(t_hit)
    who = np.where(valid, owner[np.clip(tri, 0, len(owner) - 1)], -9).reshape(h, w)

    sun = np.array([0.55, 0.45, 0.7])
    sun /= np.linalg.norm(sun)
    shade = np.clip(np.abs(nrm @ sun), 0, 1) * 0.75 + 0.2
    img = np.full((h * w, 3), (120, 140, 170), float)
    img[valid] = (shade[valid, None] * np.array([235, 225, 205]))
    img[(who.ravel() == -1)] = (shade[who.ravel() == -1, None] * np.array([140, 150, 130]))
    img[(who.ravel() == -2)] = (shade[who.ravel() == -2, None] * np.array([250, 190, 120]))
    render = Image.fromarray(img.reshape(h, w, 3).astype(np.uint8))
    render.save(OUT / "photo_match_render.png")

    # Held-out 2: tallest named towers visible in the render -> predicted top pixel.
    towers = []
    names = b["name"].fillna("")
    for i in np.unique(who[who >= 0]):
        if b.height[i] < 120 or not names[i]:
            continue
        ys, xs = np.nonzero(who == i)
        top = ys.min()
        towers.append({"name": names[i], "roof_m": round(float(b.base[i] + b.height[i]), 1),
                       "pred_top_px": [round(float(xs[ys == top].mean() / RENDER_SCALE), 1),
                                       round(float(top / RENDER_SCALE), 1)]})
    towers.sort(key=lambda t: t["pred_top_px"][0])

    # Overlay: photo with the render's silhouette edges.
    photo = Image.open(PHOTO).convert("RGB").resize((w, h))
    edge = np.zeros((h, w), bool)
    edge[:-1] |= who[:-1] != who[1:]
    edge[:, :-1] |= who[:, :-1] != who[:, 1:]
    ov = np.asarray(photo).copy()
    ov[edge] = (0, 255, 255)
    over = Image.fromarray(ov)
    dr = ImageDraw.Draw(over)
    for t in towers:
        x, y = (np.array(t["pred_top_px"]) * RENDER_SCALE)
        dr.ellipse([x - 4, y - 4, x + 4, y + 4], outline=(255, 0, 255), width=2)
        dr.text((x + 6, y - 14), t["name"][:22], fill=(255, 0, 255))
    over.save(OUT / "photo_match_overlay.png")

    out = {"camera_exif_utm": [e, n, ground + EYE], "exif_hfov_deg": round(math.degrees(HFOV), 3),
           "exif_fx_px": round(FX, 1),
           "variants": {k: {"fx_px": round(camera(v["fit"].x if v["free_fx"] else [*v["fit"].x[:5], 0.0])[2]),
                            "yaw_pitch_roll_deg": np.degrees(v["fit"].x[:3]).round(3).tolist(),
                            "camera_shift_east_north_m": np.round(v["fit"].x[3:5], 1).tolist(),
                            "control_residual_px": np.round(v["fit"].fun[:-2], 1).tolist(),
                            "leave_one_out": v["leave_one_out"], "pass": v["pass"]}
                        for k, v in variants.items()},
           "saucer": {"lidar_rim_height_m": z_rim, "lidar_rim_radius_m": r_rim,
                      "pred_width_px": round(float(pred_w), 1), "photo_width_px": photo_w,
                      "error_pct_of_frame": round(float((pred_w - photo_w) / W * 100), 2)},
           "towers_pred": towers}
    (OUT / "photo_match.json").write_text(json.dumps(out, indent=2))
    print(json.dumps(out, indent=1))


if __name__ == "__main__":
    main()
