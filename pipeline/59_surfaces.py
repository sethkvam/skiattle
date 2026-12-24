"""Pack photographed surfaces into the two texture arrays every wall, trunk and rock wears (task V19):
game/assets/textures/surface_colour.jpg and surface_form.jpg.

Source: Poly Haven's scanned materials (CC0, https://polyhaven.com/license) at 1024 px, fetched into data/look/surfaces/
the first time. Each is one square of LAYERS, stacked from the top down, and tiles:

  surface_colour  how much brighter or darker each point is than the material's mean, and how its colour leans, with its
                  ambient occlusion in it: sqrt(ratio / 4), so 0.5 is the mean. A material multiplies its own colour by
                  it, so one brick serves every brick building in its own red.
  surface_form    R and G the tangent-space normal (OpenGL's, y up), B the roughness. Under LAYERS come two of snow, made
                  here, with height in B: 14 m of it worked by the wind, and 1.4 m close to.

shaders/surface.gdshaderinc reads them and has each layer's size on a wall, which is LAYERS' second number here.

blue_noise.png is made here too: the thresholds that twigs, boughs and clouded peaks are cut out by
(shaders/dither.gdshaderinc), each value as far as can be from the values near it (void and cluster, Ulichney 1993).

    ../.tools/env/bin/python 59_surfaces.py [--src DIR]      about 9 s
"""

import argparse
import sys
import urllib.request
from pathlib import Path

import cv2
import numpy as np

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "game" / "assets" / "textures"
N = 1024
URL = "https://dl.polyhaven.org/file/ph-assets/Textures/png/1k/{0}/{0}_{1}_1k.png"
# name, metres across (Poly Haven's own figure for the scan, or its courses at 75 mm a brick), how much of its own hue it keeps
LAYERS = [
    ("red_brick_03", 1.05, 0.7),
    ("brick_4", 1.05, 0.35),
    ("concrete_wall_008", 3.0, 0.5),
    ("sandstone_blocks_08", 2.2, 0.6),
    ("painted_plaster_wall", 3.0, 0.4),
    ("weathered_plank_siding", 2.4, 0.2),
    ("rock_face_03", 4.0, 0.5),
    ("pine_bark", 1.0, 0.8),
    ("bark_willow", 1.0, 0.6),
]
IMPORT = """[remap]

importer="2d_array_texture"
type="CompressedTexture2DArray"

[deps]

source_file="res://assets/textures/{name}"

[params]

compress/mode=2
compress/high_quality=true
compress/channel_pack=1
mipmaps/generate=true
slices/horizontal=1
slices/vertical={layers}
"""
NOISE_N = 128
NOISE_IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://assets/textures/blue_noise.png"

[params]

compress/mode=0
mipmaps/generate=false
detect_3d/compress_to=0
"""


def fetch(src: Path, name: str, part: str) -> np.ndarray:
    path = src / name / f"{name}_{part}_1k.png"
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        ask = urllib.request.Request(URL.format(name, part), headers={"User-Agent": "Mozilla/5.0"})
        path.write_bytes(urllib.request.urlopen(ask, timeout=120).read())
    im = cv2.imread(str(path), cv2.IMREAD_UNCHANGED)
    if im is None or im.shape[:2] != (N, N):
        sys.exit(f"59_surfaces: {path} isn't {N} px square")
    im = im.astype(np.float32) / (65535.0 if im.dtype == np.uint16 else 255.0)
    return im if im.ndim == 2 else im[..., :3]


def linear(c: np.ndarray) -> np.ndarray:
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def grey(im: np.ndarray) -> np.ndarray:
    return im if im.ndim == 2 else im.mean(axis=2)


# ---- snow, which no scan has clean of footprints: made here, as heights in metres

def noise(rng, fx: float, fy: float, spread: float) -> np.ndarray:
    """Tiling noise whose power sits round fx, fy cycles a tile, `spread` e-folds either side."""
    kx = np.fft.fftfreq(N)[None, :] * N
    ky = np.fft.fftfreq(N)[:, None] * N
    k = np.sqrt((kx / fx) ** 2 + (ky / fy) ** 2) + 1e-6
    f = np.fft.ifft2(np.fft.fft2(rng.normal(size=(N, N))) * np.exp(-(np.log(k) / spread) ** 2)).real
    f -= f.mean()
    return f / f.std()


def moved(h: np.ndarray, dx: np.ndarray, dy: np.ndarray | float) -> np.ndarray:
    y, x = np.mgrid[0:N, 0:N].astype(np.float32)
    padded = np.pad(h, 4, mode="wrap").astype(np.float32)
    return cv2.remap(padded, (np.mod(x + dx, N) + 4).astype(np.float32), (np.mod(y + dy, N) + 4).astype(np.float32), cv2.INTER_CUBIC)


def drifted(h: np.ndarray, px: float) -> np.ndarray:
    """Carries the crests down wind, so that the lee side of each is the steep one, as wind packs snow."""
    out = h
    for _ in range(3):
        out = moved(h, -px * out, 0.0)
    return out


def wind_snow() -> tuple[np.ndarray, float]:
    """Snow the wind has worked, 14 m across: long low swells, broken crests between scoured floors, and ripples."""
    rng = np.random.default_rng(58)
    swell = noise(rng, 3, 5, 0.7) * 0.034
    wx, wy = noise(rng, 4, 4, 0.6) * 9, noise(rng, 4, 4, 0.6) * 9
    crest = drifted(moved(noise(rng, 11, 4.2, 0.5), wx, wy), 5.5)
    ripple = drifted(moved(noise(rng, 34, 15, 0.45), wx, wy), 1.6)
    loose = 1 / (1 + np.exp(-2.6 * (noise(rng, 4, 5, 0.6) - 0.1)))
    crest = np.log1p(np.exp(2.2 * (crest + 0.35))) / 2.2
    return (swell + crest * 0.021 * (0.3 + 0.7 * loose) + np.maximum(ripple, -0.5) * 0.003 * loose
            + noise(rng, 95, 60, 0.6) * 0.0011 * (0.5 + loose)), 14.0


def close_snow() -> tuple[np.ndarray, float]:
    """The same snow at arm's length, 1.4 m across: clumps of new flakes on a packed surface."""
    rng = np.random.default_rng(59)
    loose = 1 / (1 + np.exp(-3 * noise(rng, 6, 6, 0.6)))
    return (noise(rng, 7, 7, 0.7) * 0.0042 + np.maximum(noise(rng, 38, 38, 0.5), -0.3) * 0.0013 * (0.3 + 0.7 * loose)
            + noise(rng, 120, 120, 0.5) * 0.00042 * (0.5 + 0.5 * loose) + noise(rng, 300, 300, 0.4) * 0.00016), 1.4


def sea() -> tuple[np.ndarray, float]:
    """A harbour's water under a light wind down x, 24 m across: Phillips' saturated spectrum (1958, height power over
    wavenumber to the fourth) from 6 m waves down to 6 cm ripples, spread cos^2 either side of the wind, with the crests
    drawn together as a choppy sea's are."""
    rng = np.random.default_rng(60)
    size = 24.0
    kx = np.fft.fftfreq(N)[None, :] * N * 2 * np.pi / size
    ky = np.fft.fftfreq(N)[:, None] * N * 2 * np.pi / size
    k = np.sqrt(kx ** 2 + ky ** 2) + 1e-9
    power = k ** -4.0 * (0.25 + 0.75 * (kx / k) ** 2) * np.exp(-(2 * np.pi / 6.0 / k) ** 2) * np.exp(-(k * 0.06 / (2 * np.pi)) ** 2)
    f = np.fft.fft2(rng.normal(size=(N, N))) * np.sqrt(power)
    h = np.fft.ifft2(f).real
    rms = np.sqrt((np.fft.ifft2(1j * kx * f).real ** 2 + np.fft.ifft2(1j * ky * f).real ** 2).mean())
    h *= 0.17 / rms  # a mean square slope of 0.029, what Cox and Munk (1954) measured in 5 m/s of wind
    dx, dy = (np.fft.ifft2(1j * a / k * np.fft.fft2(h)).real * N / size * 0.7 for a in (kx, ky))
    return moved(h, dx, dy).astype(np.float64), size


def peaks() -> tuple[np.ndarray, float]:
    """Mountainside, 6 km across: ridges and the gullies water and ice cut between them, by noise whose finer octaves fade
    where the coarser ones are already steep (Quilez, "Value noise derivatives", 2008)."""
    rng = np.random.default_rng(61)
    y, x = np.mgrid[0:N, 0:N].astype(np.float64) / N
    h, gx, gy = np.zeros((N, N)), np.zeros((N, N)), np.zeros((N, N))
    wx = noise(rng, 3, 3, 0.6) * 0.02
    wy = noise(rng, 3, 3, 0.6) * 0.02
    for octave in range(7):
        cells = 5 * 2 ** octave
        turn = rng.uniform(0, 2 * np.pi, (cells, cells))
        px, py = np.mod(x + wx, 1) * cells, np.mod(y + wy, 1) * cells
        ix, iy = np.floor(px).astype(int) % cells, np.floor(py).astype(int) % cells
        fx, fy = px % 1, py % 1
        ux, uy = (f * f * f * (f * (f * 6 - 15) + 10) for f in (fx, fy))
        at = lambda ax, ay: (np.cos(turn[(iy + ay) % cells, (ix + ax) % cells]) * (fx - ax)
                             + np.sin(turn[(iy + ay) % cells, (ix + ax) % cells]) * (fy - ay))
        n = (at(0, 0) * (1 - ux) + at(1, 0) * ux) * (1 - uy) + (at(0, 1) * (1 - ux) + at(1, 1) * ux) * uy
        ridge = 1 - 2.6 * np.abs(n)
        amp = 0.5 ** octave
        h += amp * ridge / (1 + 0.35 * (gx ** 2 + gy ** 2))
        gx += (np.roll(ridge, -1, 1) - np.roll(ridge, 1, 1)) * amp * N / 2 / 14
        gy += (np.roll(ridge, -1, 0) - np.roll(ridge, 1, 0)) * amp * N / 2 / 14
    h -= h.mean()
    return h / h.std() * 170.0, 6000.0


def form_of(h: np.ndarray, metres: float) -> np.ndarray:
    """R and G the normal, as a scan's, and B how high each point stands over its surroundings, 0.5 level with them."""
    step = 2 * metres / N
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / step
    gy = (np.roll(h, 1, 0) - np.roll(h, -1, 0)) / step
    over = np.zeros_like(h)
    for sigma, share in ((4, 0.3), (14, 0.4), (48, 0.3)):
        pad = 3 * sigma
        around = cv2.GaussianBlur(np.pad(h, pad, mode="wrap").astype(np.float32), (0, 0), sigma)[pad:-pad, pad:-pad]
        over += share * (h - around) / (h - around).std()
    long_ = np.sqrt(gx ** 2 + gy ** 2 + 1.0)
    return np.dstack([np.clip(0.5 + over * 0.17, 0, 1), 0.5 - 0.5 * gy / long_, 0.5 - 0.5 * gx / long_])


def blue_noise(n: int = NOISE_N, sigma: float = 1.9) -> np.ndarray:
    """Every rank from 0 to n * n - 1 once, tiling, so that the points under any threshold are evenly spread."""
    d = np.minimum(np.arange(n), n - np.arange(n)).astype(np.float64)
    bell = np.exp(-(d[:, None] ** 2 + d[None] ** 2) / (2 * sigma ** 2))
    around = lambda at: np.roll(bell, divmod(int(at), n), (0, 1)).ravel()
    on = np.zeros(n * n, bool)
    on[np.random.default_rng(18).choice(n * n, n * n // 10, replace=False)] = True
    crowd = np.real(np.fft.ifft2(np.fft.fft2(on.reshape(n, n)) * np.fft.fft2(bell))).ravel()
    while True:  # move the most crowded point into the widest gap until it is the same place
        tight = np.argmax(np.where(on, crowd, -np.inf))
        on[tight] = False
        crowd -= around(tight)
        gap = np.argmin(np.where(on, np.inf, crowd))
        on[gap] = True
        crowd += around(gap)
        if gap == tight:
            break
    rank = np.zeros(n * n, np.int64)
    left, thin = on.copy(), crowd.copy()
    for r in range(int(on.sum()) - 1, -1, -1):
        tight = np.argmax(np.where(left, thin, -np.inf))
        left[tight] = False
        thin -= around(tight)
        rank[tight] = r
    for r in range(int(on.sum()), n * n):
        gap = np.argmin(np.where(on, np.inf, crowd))
        on[gap] = True
        crowd += around(gap)
        rank[gap] = r
    return rank.reshape(n, n)


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--src", type=Path, default=ROOT / "data" / "look" / "surfaces")
    src = p.parse_args().src
    cv2.imwrite(str(OUT / "blue_noise.png"), (blue_noise() * 256 // NOISE_N ** 2).astype(np.uint8))
    if not (OUT / "blue_noise.png.import").exists():
        (OUT / "blue_noise.png.import").write_text(NOISE_IMPORT, newline="\n")
    colours, forms = [], []
    for name, _, hue in LAYERS:
        c = linear(fetch(src, name, "diff")) * (0.35 + 0.65 * grey(fetch(src, name, "ao")))[..., None]
        luma = c @ np.array([0.0722, 0.7152, 0.2126], np.float32)
        # Even out what is wider than a third of the square, which would show the tiling from across the street.
        wide = cv2.GaussianBlur(np.tile(luma, (3, 3)), (0, 0), N / 6)[N:2 * N, N:2 * N]
        ratio = luma / wide
        lean = (c / np.maximum(luma, 1e-4)[..., None]) / (c.mean((0, 1)) / luma.mean())
        out = ratio[..., None] * np.clip(lean, 0.3, 3.0) ** hue
        out /= out.mean()
        colours.append(np.sqrt(np.clip(out / 4.0, 0.0, 1.0)))
        normal = fetch(src, name, "nor_gl")  # B, G, R = z, y, x
        forms.append(np.dstack([grey(fetch(src, name, "rough")), normal[..., 1], normal[..., 2]]))
        print(f"{name}: luma ratio {np.percentile(out, 2):.2f} to {np.percentile(out, 98):.2f}, roughness {forms[-1][..., 0].mean():.2f}")
    forms += [form_of(*wind_snow()), form_of(*close_snow()), form_of(*sea()), form_of(*peaks())]
    for name, stack in (("surface_colour.jpg", colours), ("surface_form.jpg", forms)):
        cv2.imwrite(str(OUT / name), np.rint(np.vstack(stack) * 255).astype(np.uint8),
                    [cv2.IMWRITE_JPEG_QUALITY, 90, cv2.IMWRITE_JPEG_SAMPLING_FACTOR, cv2.IMWRITE_JPEG_SAMPLING_FACTOR_444])
        meta = OUT / f"{name}.import"
        if not meta.exists():
            meta.write_text(IMPORT.format(name=name, layers=len(stack)), newline="\n")
        print(f"{name}: {(OUT / name).stat().st_size / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
