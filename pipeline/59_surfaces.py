"""Pack photographed surfaces into the two texture arrays every wall, trunk and rock wears (task V18):
game/assets/textures/surface_colour.jpg and surface_form.jpg.

Source: Poly Haven's scanned materials (CC0, https://polyhaven.com/license) at 1024 px, fetched into data/look/surfaces/
the first time. Each is one square of LAYERS, stacked from the top down, and tiles:

  surface_colour  how much brighter or darker each point is than the material's mean, and how its colour leans, with its
                  ambient occlusion in it: sqrt(ratio / 4), so 0.5 is the mean. A material multiplies its own colour by
                  it, so one brick serves every brick building in its own red.
  surface_form    R and G the tangent-space normal (OpenGL's, y up), B the roughness.

shaders/surface.gdshaderinc reads them and has each layer's size on a wall, which is LAYERS' second number here.

    ../.tools/env/bin/python 59_surfaces.py [--src DIR]      about 6 s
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


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--src", type=Path, default=ROOT / "data" / "look" / "surfaces")
    src = p.parse_args().src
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
    for name, stack in (("surface_colour.jpg", colours), ("surface_form.jpg", forms)):
        cv2.imwrite(str(OUT / name), np.rint(np.vstack(stack) * 255).astype(np.uint8),
                    [cv2.IMWRITE_JPEG_QUALITY, 90, cv2.IMWRITE_JPEG_SAMPLING_FACTOR, cv2.IMWRITE_JPEG_SAMPLING_FACTOR_444])
        meta = OUT / f"{name}.import"
        if not meta.exists():
            meta.write_text(IMPORT.format(name=name, layers=len(LAYERS)), newline="\n")
        print(f"{name}: {(OUT / name).stat().st_size / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
