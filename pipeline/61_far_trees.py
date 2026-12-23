"""Pack the pictures of the far trees (task V18): game/assets/textures/tree_far.webp and tree_far_form.webp, for
shaders/tree_tile.gdshader.

Runs game/tools/bake_trees.gd, which photographs the six near crowns of scripts/tree_crowns.gd from 8 sides at 3 heights in
Godot, and packs its 144 frames of 128 x 256 px, 16 across: the crowns in order, each its heights in order, each its sides.

  tree_far       colour and cover
  tree_far_form  the normal in the frame the crowns are built in

    GODOT=<godot> ../.tools/env/bin/python 61_far_trees.py      about 40 s, and it needs a display

Run it again after changing tree_crowns.gd, tree_crown.gdshader or 60_sprays.py's pictures.
"""

import os
import subprocess
import sys
import tempfile
from pathlib import Path

import cv2
import numpy as np

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "game" / "assets" / "textures"
W, H, FINER = 128, 256, 4
ACROSS, DOWN = 16, 9
IMPORT = """[remap]

importer="2d_array_texture"
type="CompressedTexture2DArray"

[deps]

source_file="res://assets/textures/{name}"

[params]

compress/mode=2
compress/high_quality=true
compress/hdr_compression=1
compress/channel_pack={pack}
mipmaps/generate=true
mipmaps/limit=-1
slices/horizontal=16
slices/vertical=9
"""


def frame(path: Path) -> np.ndarray:
    im = np.fromfile(path, np.float32).reshape(H * FINER, W * FINER, 4)
    return im.reshape(H, FINER, W, FINER, 4).mean(axis=(1, 3))


def spread(colour: np.ndarray, cover: np.ndarray) -> np.ndarray:
    """What is seen of the tree, carried out over the pixels where nothing is, so that no filter mixes in black."""
    out, held = colour.copy(), cover.copy()
    c, a = colour, cover
    while max(a.shape) > 1:
        c, a = (cv2.resize(x, (max(a.shape[1] // 2, 1), max(a.shape[0] // 2, 1)), interpolation=cv2.INTER_AREA) for x in (c, a))
        big = lambda x: cv2.resize(x, (W, H), interpolation=cv2.INTER_LINEAR)
        more = (1 - np.clip(held * 8, 0, 1))
        out += big(c) * more[..., None]
        held += big(a) * more
    return out / np.maximum(held, 1e-5)[..., None]


def main() -> None:
    godot = os.environ.get("GODOT", "godot")
    with tempfile.TemporaryDirectory() as tmp:
        run = subprocess.run([godot, "--audio-driver", "Dummy", "--path", str(ROOT / "game"), "--script", "res://tools/bake_trees.gd",
                              "--", "--out", Path(tmp).as_posix()], timeout=180, capture_output=True, text=True)
        if run.returncode or "SCRIPT ERROR" in run.stdout + run.stderr or "144 pictures" not in run.stdout:
            sys.exit(f"61_far_trees: Godot failed\n{run.stdout[-2000:]}\n{run.stderr[-3000:]}")
        colours, forms = [], []
        for i in range(ACROSS * DOWN):
            c, n = (frame(Path(tmp) / f"{i:03d}_{bake}.f32") for bake in (1, 2))
            cover = c[..., 3]
            linear = np.clip(spread(c[..., :3], cover), 0, 1)
            srgb = np.where(linear <= 0.0031308, linear * 12.92, 1.055 * linear ** (1 / 2.4) - 0.055)
            colours.append(np.dstack([srgb[..., ::-1], cover]))
            way = spread(n[..., :3], n[..., 3]) * 2 - 1
            way /= np.maximum(np.linalg.norm(way, axis=2, keepdims=True), 1e-4)
            forms.append(way[..., ::-1] * 0.5 + 0.5)
    for name, frames, pack in (("tree_far.webp", colours, 0), ("tree_far_form.webp", forms, 1)):
        sheet = np.vstack([np.hstack(frames[r * ACROSS:(r + 1) * ACROSS]) for r in range(DOWN)])
        cv2.imwrite(str(OUT / name), np.rint(np.clip(sheet, 0, 1) * 255).astype(np.uint8), [cv2.IMWRITE_WEBP_QUALITY, 90])
        meta = OUT / f"{name}.import"
        if not meta.exists():
            meta.write_text(IMPORT.format(name=name, pack=pack), newline="\n")
        print(f"{name}: {(OUT / name).stat().st_size / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
