"""Bake the photographed skies that light the game (task V18): game/assets/sky/<light>.jpg and skies.json.

Source: Poly Haven's "pure sky" HDRIs (CC0, https://polyhaven.com/license), 8192 x 4096 equirectangular, whose ground has
been painted out by their authors. They are fetched into data/look/hdri/ (about 65 MB each) the first time.

What each goes through, in order:
  1. The brightest spot is the photograph's sun. The picture turns until it stands at azimuth 0, so the game can turn the
     sky to wherever its own sun is (scripts/sun.gd).
  2. A light whose sun the game sets stretches or squeezes the elevations (a power curve that keeps the horizon and the
     zenith) until the photographed sun stands at the game's height.
  3. The sun's disk comes off: the glare within a few degrees is clamped to the ring round it. The game's own
     DirectionalLight3D is the sun, and a sun left in the picture would light everything a second time.
  4. A grade: white balance, saturation, contrast round the mean, and for the blue hour the clouds of a second photograph
     over the gradient of the first.
  5. Scaled so that a level white surface under it has a radiance of 1 (the cosine-weighted mean), which makes one energy
     mean the same light in every sky.
  6. Written as the cube root of radiance / `range` in 8 bits, from 6 degrees under the horizon up. The cube root spreads
     the steps about as the eye sees them: the step from one level to the next is under 2 % from a tenth of the range up.
     shaders/hdri_sky.gdshader undoes it.

skies.json holds, for each: `range`; `horizon`, the colour of the lowest 3 degrees at 32 azimuths from the sun's round
clockwise, which the haze takes (scripts/lens.gd); and `mean`, the colour of its light on a level surface.

    ../.tools/env/bin/python 58_skies.py [--src DIR] [--only dusk,day] [--preview DIR]      about 25 s for all five
"""

import argparse
import json
import sys
import urllib.request
from pathlib import Path

import cv2
import numpy as np

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "game" / "assets" / "sky"
WIDTH = 8192
LOWEST_DEG = -6.0
LUMA = np.array([0.0722, 0.7152, 0.2126], np.float32)  # BGR, as OpenCV has it
URL = "https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/8k/{}_8k.hdr"

# gains are R, G, B. `sun_deg` is the height the game's sun stands at in that light (sun.gd at 14:00 on 20 February for the
# day and the mean of the three ski areas; city_light.gd's MORNING_RAYS), None where the photograph's own is kept. `level` is the colour its light on
# level snow is balanced most of the way to, as a camera's white balance would. `mirror` swaps left and right: the morning's
# clouds stand over downtown as Kerry Park sees it, south of the sun, and not behind it.
SKIES = {
    "day": dict(photo="kloofendal_48d_partly_cloudy_puresky", sun_deg=27.81, gains=(0.93, 1.02, 0.98), saturation=1.12, contrast=1.06, exposure=0.42),
    "dusk": dict(photo="syferfontein_0d_clear_puresky", clouds="belfast_sunset_puresky", sun_deg=None, gains=(1.0, 0.97, 1.04),
                 saturation=1.02, contrast=0.72, exposure=0.2, level=(0.76, 0.98, 1.75)),
    "morning": dict(photo="table_mountain_1_puresky", mirror=True, sun_deg=19.7, gains=(1.02, 1.0, 0.95), saturation=1.1, contrast=1.05, exposure=0.36),
    "overcast": dict(photo="overcast_soil_puresky", sun_deg=None, gains=(0.95, 1.0, 1.07), saturation=0.42, contrast=0.9, exposure=0.5, level=(0.95, 1.0, 1.10)),
    "mountain": dict(photo="rustig_koppie_puresky", sun_deg=27.32, gains=(0.98, 1.0, 0.97), saturation=0.88, contrast=1.0, exposure=0.36, level=(0.80, 1.01, 1.45)),
}


def fetch(src: Path, name: str) -> np.ndarray:
    path = src / f"{name}_8k.hdr"
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        ask = urllib.request.Request(URL.format(name), headers={"User-Agent": "Mozilla/5.0"})
        part = path.with_suffix(".part")
        part.write_bytes(urllib.request.urlopen(ask, timeout=300).read())
        part.rename(path)
    im = cv2.imread(str(path), cv2.IMREAD_UNCHANGED)
    if im is None or im.shape[1] != WIDTH:
        sys.exit(f"58_skies: {path} isn't an {WIDTH} px wide HDRI")
    return im.astype(np.float32)


def sun_of(im: np.ndarray) -> tuple[float, float]:
    """The brightest spot's azimuth (degrees from the picture's left edge) and elevation."""
    small = cv2.resize(im, (2048, 1024), interpolation=cv2.INTER_AREA) @ LUMA
    small = cv2.GaussianBlur(np.minimum(small, np.percentile(small, 99.995)), (0, 0), 6)
    y, x = np.unravel_index(small.argmax(), small.shape)
    return (x + 0.5) / 2048 * 360.0, 90.0 - (y + 0.5) / 1024 * 180.0


def elevations() -> np.ndarray:
    rows = round(WIDTH * (90.0 - LOWEST_DEG) / 360.0)
    return 90.0 - (np.arange(rows) + 0.5) / rows * (90.0 - LOWEST_DEG)


def upright(im: np.ndarray, sun_az: float, sun_el: float, target: float | None) -> np.ndarray:
    """The sky from LOWEST_DEG up with the sun at azimuth 0 and, where one is given, at the elevation `target`."""
    im = np.roll(im, -round(sun_az / 360.0 * WIDTH), axis=1)
    el = elevations()
    if target is not None:
        power = np.log(sun_el / 90.0) / np.log(target / 90.0)
        # The curve is linear below 4 degrees, where a power of its own would stretch or drop the clouds on the horizon.
        knee = 4.0
        slope = (knee / 90.0) ** power * 90.0 / knee
        el = np.where(el > knee, 90.0 * (np.maximum(el, 1e-3) / 90.0) ** power, el * slope)
    rows = ((90.0 - el) / 180.0 * im.shape[0] - 0.5).astype(np.float32)
    x = np.arange(WIDTH, dtype=np.float32)
    return cv2.remap(im, np.broadcast_to(x, (len(rows), WIDTH)).copy(), np.broadcast_to(rows[:, None], (len(rows), WIDTH)).copy(),
                     cv2.INTER_CUBIC, borderMode=cv2.BORDER_WRAP).clip(0)


def off_sun(shape: tuple[int, int], sun_el: float) -> np.ndarray:
    """Degrees between each pixel and the sun, which stands at azimuth 0."""
    el = np.radians(elevations())[:, None]
    az = (np.arange(shape[1]) + 0.5) / shape[1] * 2.0 * np.pi
    c = np.sin(el) * np.sin(np.radians(sun_el)) + np.cos(el) * np.cos(np.radians(sun_el)) * np.cos(az)[None]
    return np.degrees(np.arccos(np.clip(c, -1.0, 1.0))).astype(np.float32)


def without_sun(im: np.ndarray, sun_el: float) -> np.ndarray:
    """Clamps the disk and its lens glare to a glow that rises by half from 7 degrees out to the middle."""
    far = off_sun(im.shape[:2], sun_el)
    luma = im @ LUMA
    ring = float(np.median(luma[(far > 6.0) & (far < 8.0)]))
    cap = ring * (1.0 + 1.6 * np.exp(-(far / 3.2) ** 2))
    # The clamp lets go between 9 and 16 degrees out, so it leaves no edge.
    hold = np.clip((16.0 - far) / 7.0, 0.0, 1.0)
    over = np.maximum(luma / cap, 1.0) ** (hold * hold * (3.0 - 2.0 * hold))
    return im / over[..., None]


def blurred(im: np.ndarray, sigma_deg: float) -> np.ndarray:
    """A wide blur that joins up round the back, done small."""
    small = cv2.resize(im, (1024, im.shape[0] // 8), interpolation=cv2.INTER_AREA)
    pad = 256
    small = cv2.copyMakeBorder(small, 0, 0, pad, pad, cv2.BORDER_WRAP)
    small = cv2.GaussianBlur(small, (0, 0), sigma_deg / 360.0 * 1024, borderType=cv2.BORDER_REPLICATE)[:, pad:-pad]
    return cv2.resize(small, (im.shape[1], im.shape[0]), interpolation=cv2.INTER_CUBIC)


def clouded(base: np.ndarray, clouds: np.ndarray) -> np.ndarray:
    """The clouds of one sky over the gradient of another: how much brighter or darker, and what colour, each is than its
    own surroundings, with the lit undersides toward the sunset warmer."""
    luma = clouds @ LUMA
    around = blurred(clouds, 9.0) @ LUMA
    relief = np.log(np.maximum(luma, 1e-4) / np.maximum(around, 1e-4)).clip(-0.9, 0.9)
    el = elevations()[:, None].astype(np.float32)
    az = np.abs((np.arange(WIDTH) + 0.5) / WIDTH * 2.0 - 1.0).astype(np.float32)[None]   # 1 toward the sun, 0 away
    fade = np.clip((el - 1.0) / 6.0, 0.0, 1.0)
    relief *= fade
    out = base * np.exp(relief * 0.85)[..., None]
    lit = np.clip(relief, 0.0, 0.5) * (0.35 + 0.65 * az ** 2) * np.exp(-np.maximum(el, 0.0) / 40.0)
    ember = np.array([0.42, 0.55, 1.0], np.float32)  # BGR
    return out + lit[..., None] * ember * (base @ LUMA)[..., None] * 1.5


def graded(im: np.ndarray, gains, saturation: float, contrast: float) -> np.ndarray:
    im = im * np.array(gains[::-1], np.float32)
    luma = (im @ LUMA)[..., None]
    im = luma * (np.maximum(im, luma * 0.02) / np.maximum(luma, 1e-6)) ** saturation
    mean = float(np.exp(np.log(np.maximum(luma, 1e-5)).mean()))
    return im * (np.maximum(luma, 1e-5) / mean) ** (contrast - 1.0)


def level_light(im: np.ndarray) -> np.ndarray:
    """The radiance of a level white surface under the sky (its irradiance / pi), B, G, R."""
    el = np.radians(elevations())
    w = np.where(el > 0, np.cos(el) * np.sin(el), 0.0).astype(np.float32)
    return (im.mean(axis=1) * w[:, None]).sum(axis=0) / w.sum()


def bake(name: str, src: Path) -> tuple[np.ndarray, dict]:
    sky = SKIES[name]
    im = fetch(src, sky["photo"])
    if sky.get("mirror"):
        im = im[:, ::-1].copy()
    az, el = sun_of(im)
    im = upright(im, az, el, sky["sun_deg"])
    stands = sky["sun_deg"] or el
    im = without_sun(im, stands)
    if "clouds" in sky:
        other = fetch(src, sky["clouds"])
        caz, cel = sun_of(other)
        im = clouded(im, without_sun(upright(other, caz, cel, None), cel))
    im = graded(im, sky["gains"], sky["saturation"], sky["contrast"])
    if "level" in sky:
        im *= (np.array(sky["level"][::-1], np.float32) / level_light(im)) ** 0.8
    im /= float(level_light(im) @ LUMA)
    top = float(np.percentile((im.max(axis=2))[::4, ::4], 99.98))
    ring_rows = (elevations() > 0.3) & (elevations() < 3.0)
    ring = np.roll(im[ring_rows].mean(axis=0), WIDTH // 64, axis=0).reshape(32, WIDTH // 32, 3).mean(axis=1)[:, ::-1]
    facts = {"range": round(top, 4), "photo": sky["photo"], "photo_sun_deg": round(el, 2), "sun_deg": round(stands, 2),
             "mean": [round(float(c), 4) for c in level_light(im)[::-1]],
             "horizon": [[round(float(c), 4) for c in rgb] for rgb in ring]}
    if "clouds" in sky:
        facts["clouds"] = sky["clouds"]
    return np.cbrt(np.minimum(im / top, 1.0)), facts


def preview(coded: np.ndarray, facts: dict, path: Path, exposure: float) -> None:
    """Six 75 degree views round the horizon through a plain shoulder, to look at the bake without the game."""
    im = coded ** 3 * facts["range"]
    h, w = im.shape[:2]
    views = []
    for turn in range(0, 360, 60):
        f = 320 / np.tan(np.radians(37.5))
        x, y = np.meshgrid(np.arange(640) - 319.5, 179.5 - np.arange(360))
        up = np.radians(14.0)
        d = np.stack([x / f, y / f, np.ones_like(x)], -1)
        d /= np.linalg.norm(d, axis=-1, keepdims=True)
        dy = d[..., 1] * np.cos(up) + d[..., 2] * np.sin(up)
        dz = d[..., 2] * np.cos(up) - d[..., 1] * np.sin(up)
        az = (np.degrees(np.arctan2(d[..., 0], dz)) + turn) % 360.0
        el = np.degrees(np.arcsin(np.clip(dy, -1, 1)))
        v = cv2.remap(im, (az / 360 * w).astype(np.float32), ((90 - el) / (90 - LOWEST_DEG) * h).astype(np.float32), cv2.INTER_LINEAR,
                      borderMode=cv2.BORDER_REPLICATE) * exposure
        v = (v * (2.51 * v + 0.03)) / (v * (2.43 * v + 0.59) + 0.14)
        views.append((np.clip(v, 0, 1) ** (1 / 2.2) * 255).astype(np.uint8))
    path.mkdir(parents=True, exist_ok=True)
    cv2.imwrite(str(path / f"{facts['name']}.jpg"), np.vstack([np.hstack(views[:3]), np.hstack(views[3:])]), [1, 90])


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--src", type=Path, default=ROOT / "data" / "look" / "hdri")
    p.add_argument("--only", default=",".join(SKIES))
    p.add_argument("--preview", type=Path)
    a = p.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    listed = OUT / "skies.json"
    facts = json.loads(listed.read_text()) if listed.exists() else {}
    for name in a.only.split(","):
        coded, facts[name] = bake(name, a.src)
        picture = np.rint(coded * 255.0).astype(np.uint8)
        cv2.imwrite(str(OUT / f"{name}.jpg"), picture, [cv2.IMWRITE_JPEG_QUALITY, 94, cv2.IMWRITE_JPEG_SAMPLING_FACTOR,
                                                        cv2.IMWRITE_JPEG_SAMPLING_FACTOR_444])
        print(f"{name}: {(OUT / f'{name}.jpg').stat().st_size / 1e6:.1f} MB, range {facts[name]['range']}, photo's sun {facts[name]['photo_sun_deg']} deg")
        if a.preview:
            preview(picture.astype(np.float32) / 255.0, facts[name] | {"name": name}, a.preview, SKIES[name]["exposure"])
    listed.write_text(json.dumps({k: facts[k] for k in SKIES if k in facts}, indent=1) + "\n", newline="\n")


if __name__ == "__main__":
    main()
