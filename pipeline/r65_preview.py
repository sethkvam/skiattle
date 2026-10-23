"""CPU previews of each ski area's capture views -> data/resorts/<key>/preview/*.png.

usage: r65_preview.py [baker|stevens|crystal ...]

The Godot captures (game/tools/capture_resorts.gd) need a display. These previews come from the same
ground the engine uses: the map's 2 m terrain and its colour (data/resorts/<key>/out/) inside the map,
the backdrop DEM (r45_backdrop.py) outside it, Earth curvature with refraction as backdrop.gdshader.
It is a heightfield render ("voxel space"): for each image column, march out along the ray in plan and
draw each ground sample from where the column was last filled up to its projected height, nearest
first. The lifts, lodges and trees are left out; the shapes the views are for (ridgelines, the peak
over them, where the runs fall) are the ground's.

Also writes overview.png per resort: the map from above, hillshaded, with the runs coloured by their
trail-map rating and the lifts drawn, to hold against the trail map.
"""
import json
import math
import os
import sys

os.environ["OPENCV_IO_ENABLE_OPENEXR"] = "1"
import cv2  # noqa: E402
import numpy as np  # noqa: E402
import rasterio  # noqa: E402

from resorts import Resort, keys  # noqa: E402

W, H = 1280, 640
R_EFF = 6371000.0 / (1.0 - 0.13)
SKY_TOP, SKY_LOW = np.array([92, 140, 200]), np.array([196, 214, 232])
RATING_BGR = {"green": (60, 160, 40), "blue": (200, 90, 20), "black": (20, 20, 20), "double": (20, 20, 20)}


def ground(r):
    """Height and colour fields: the map (2 m) and the backdrop DEM (coarser), as plan lookups."""
    hts = cv2.imread(str(r.out / "heights.exr"), cv2.IMREAD_UNCHANGED).astype(np.float32)
    col = cv2.imread(str(r.out / "color.png"), cv2.IMREAD_UNCHANGED)[..., :3][..., ::-1].astype(np.float32)
    bd = sorted(r.raw.glob("backdrop_*m.tif"), key=lambda p: int(p.stem.split("_")[1][:-1]))[-1]
    with rasterio.open(bd) as s:
        bh = s.read(1).astype(np.float32)
        btr = s.transform
    bh[bh < -1000] = 0
    return hts, col, bh, btr


def render(r, eye, target, hfov):
    x0, y0, x1, y1 = r.aoi
    hts, col, bh, btr = ground(r)
    ee, en, ey = eye
    te, tn, ty = target
    yaw = math.atan2(te - ee, tn - en)                       # azimuth from north
    pitch = math.atan2(ty - ey, math.hypot(te - ee, tn - en))
    f = (W / 2) / math.tan(math.radians(hfov) / 2)
    img = np.zeros((H, W, 3), np.float32)
    v = np.linspace(0, 1, H)[:, None, None]
    img[:] = SKY_TOP * (1 - v) + SKY_LOW * v
    ybuf = np.full(W, H, np.int32)                            # rows above this are filled per column
    az = yaw + np.arctan((np.arange(W) - W / 2 + 0.5) / f)
    ce, cn = np.sin(az), np.cos(az)
    d = 2.0
    hor = H / 2 + f * math.tan(pitch)                        # screen row of the eye's level
    while d < 70000.0:
        pe, pn = ee + ce * d, en + cn * d
        inside = (pe > x0 + 2) & (pe < x1 - 2) & (pn > y0 + 2) & (pn < y1 - 2)
        z = np.empty(W, np.float32)
        c = np.empty((W, 3), np.float32)
        if inside.any():
            i = ((y1 - pn[inside]) / 2.0).astype(int).clip(0, hts.shape[0] - 1)
            j = ((pe[inside] - x0) / 2.0).astype(int).clip(0, hts.shape[1] - 1)
            z[inside] = hts[i, j]
            c[inside] = col[i, j]
        out = ~inside
        if out.any():
            bi = ((pn[out] - btr.f) / btr.e).astype(int).clip(0, bh.shape[0] - 1)
            bj = ((pe[out] - btr.c) / btr.a).astype(int).clip(0, bh.shape[1] - 1)
            zb = bh[bi, bj]
            z[out] = zb
            snow = (0.3 + 0.7 * np.clip((zb - 900) / 700, 0, 1))[:, None]
            c[out] = np.array([46, 60, 52]) * (1 - snow) + np.array([236, 241, 248]) * snow
        z = z - d * d / (2 * R_EFF)                           # curvature with refraction
        # Simple light: darker with distance (haze), by slope toward the sun not modelled.
        haze = min(d / 60000.0, 1.0) * 0.6
        c = c * (1 - haze) + SKY_LOW * haze
        row = np.floor(hor - f * (z - ey) / d / np.cos(az - yaw)).astype(np.int32)
        row = np.clip(row, 0, H)
        for x in np.nonzero(row < ybuf)[0]:
            img[row[x]:ybuf[x], x] = c[x]
            ybuf[x] = row[x]
        d *= 1.004 if d > 200 else 1.0
        d += 1.0 if d < 2000 else 0.0
    return img.clip(0, 255).astype(np.uint8)


def overview(r, runs, lifts):
    with rasterio.open(r.out / "dem_1m.tif") as s:
        z = s.read(1, out_shape=(s.height // 4, s.width // 4)).astype(np.float32)
    gy, gx = np.gradient(z, 4.0)
    shade = np.clip(0.55 + 0.45 * (-gx * 0.7 + gy * 0.7) / np.sqrt(1 + gx ** 2 + gy ** 2), 0, 1)
    img = (np.dstack([shade] * 3) * 235).astype(np.uint8)
    x0, y0, x1, y1 = r.aoi

    def px(e, n):
        return np.column_stack([(np.asarray(e) - x0) / 4.0, (y1 - np.asarray(n)) / 4.0]).astype(np.int32)
    for d in runs:
        p = np.array(d["points_utm"])
        cv2.polylines(img, [px(p[:, 0], p[:, 1])], False, RATING_BGR.get(d["rating"], (120, 120, 120))[::-1], 3,
                      cv2.LINE_AA)
    for l in lifts:
        cv2.line(img, tuple(px(*l["bottom_utm"])[0]), tuple(px(*l["top_utm"])[0]), (200, 30, 30), 2, cv2.LINE_AA)
    return img


def main():
    for key in keys(sys.argv[1:]):
        r = Resort(key)
        man = json.loads((r.game / "manifest.json").read_text())
        out = r.data / "preview"
        out.mkdir(exist_ok=True)
        ox, on = r.origin
        for v in man["views"]:
            eye = (v["eye"][0] + ox, on - v["eye"][2], v["eye"][1])
            tgt = (v["target"][0] + ox, on - v["target"][2], v["target"][1])
            img = render(r, eye, tgt, v["hfov"])
            cv2.imwrite(str(out / v["file"]), img[..., ::-1])
            print(f"{key}: {v['file']} ({v.get('about', 'trail map view')})", flush=True)
        runs = json.loads((r.out / "runs.json").read_text())["runs"]
        cv2.imwrite(str(out / "overview.png"), overview(r, runs, man["lifts"])[..., ::-1])
        print(f"{key}: overview.png", flush=True)


if __name__ == "__main__":
    main()
