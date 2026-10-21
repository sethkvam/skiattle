"""Procedural tileable snow textures in Terrain3D's packed layout.

albedo: RGB snow, A height   normal: RGB OpenGL normal, A roughness
The Godot .import files request VRAM compression with mipmaps, which Terrain3D
requires for all texture-array layers.
"""
import numpy as np
from PIL import Image

from config import ROOT

N = 1024
DST = ROOT / "game" / "assets" / "textures"
IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://assets/textures/{name}"

[params]

compress/mode=2
compress/normal_map=2
mipmaps/generate=true
"""


def tileable_noise(rng, octaves):
    out = np.zeros((N, N))
    for scale, amp in octaves:
        k = np.fft.fftfreq(N)[:, None] ** 2 + np.fft.fftfreq(N)[None, :] ** 2
        spec = np.exp(-k * (N / scale) ** 2) * (rng.normal(size=(N, N)) + 1j * rng.normal(size=(N, N)))
        f = np.real(np.fft.ifft2(spec))
        out += amp * (f - f.mean()) / (f.std() + 1e-9)
    return out


def main():
    rng = np.random.default_rng(42)
    h = tileable_noise(rng, [(8, 1.0), (32, 0.5), (128, 0.25)])
    h = (h - h.min()) / (h.max() - h.min())
    sparkle = rng.random((N, N)) > 0.9985
    alb = np.empty((N, N, 4), np.uint8)
    base = 236 + 14 * h
    alb[..., 0] = np.clip(base - 6, 0, 255)
    alb[..., 1] = np.clip(base - 2, 0, 255)
    alb[..., 2] = np.clip(base + 4, 0, 255)
    alb[sparkle, :3] = 255
    alb[..., 3] = (h * 255).astype(np.uint8)

    gy, gx = np.gradient(h * 6.0)
    nrm = np.dstack([-gx, gy, np.ones_like(h)])
    nrm /= np.linalg.norm(nrm, axis=2, keepdims=True)
    nm = np.empty((N, N, 4), np.uint8)
    nm[..., :3] = ((nrm * 0.5 + 0.5) * 255).astype(np.uint8)
    nm[..., 3] = (np.clip(0.55 + 0.2 * (1 - h), 0, 1) * 255).astype(np.uint8)

    DST.mkdir(parents=True, exist_ok=True)
    for name, arr in (("snow_albedo.png", alb), ("snow_normal.png", nm)):
        Image.fromarray(arr, "RGBA").save(DST / name)
        (DST / f"{name}.import").write_text(IMPORT.format(name=name))
    print("wrote", DST)


if __name__ == "__main__":
    main()
