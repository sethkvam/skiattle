"""Compose the boughs and twigs the winter trees are built of (task V18): game/assets/textures/tree_sprays.webp and
tree_sprays_form.webp, for scripts/tree_crowns.gd, and the cherry blossom of scripts/blossoms.gd, tree_blossom.webp and
tree_blossom_form.webp.

Source: the needle twigs of Poly Haven's "Fir Sapling Medium" (CC0, https://polyhaven.com/license), seven scanned sprigs on
black, fetched into data/look/fir/ the first time. The bare broadleaf twigs are drawn here.

Both pictures are 2048 px square, eight cells of 512 x 1024. Each spray grows from the middle of its cell's foot up to its
head. The top four are fir boughs from above, a stem with side branches of sprigs down both sides; the bottom four are the
last metre or two of a bare tree, from beside.

  tree_sprays       colour and cover
  tree_sprays_form  R and G the normal (OpenGL's, y up), B how deep snow would lie: scripts pick how much of it shows

    ../.tools/env/bin/python 60_sprays.py [--src DIR]      about 20 s
"""

import argparse
import sys
import urllib.request
from pathlib import Path

import cv2
import numpy as np

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "game" / "assets" / "textures"
CELL_W, CELL_H = 512, 1024
URL = "https://dl.polyhaven.org/file/ph-assets/Models/jpg/2k/fir_sapling_medium/fir_sapling_medium_twigs_{}_2k.jpg"
# Each sprig's box in the 2048 px picture (left, top, right, bottom) and where its stem leaves the foot of the box, 0 to 1.
SPRIGS = [((384, 72, 884, 640), 0.50), ((1344, 72, 1932, 764), 0.53), ((624, 816, 1320, 1592), 0.52), ((1296, 916, 1968, 1704), 0.47)]
# The bare twigs are drawn this much wider than their cell and squeezed into it: scripts/tree_crowns.gd lays them out again.
BARE_WIDE = 1.6
IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://assets/textures/{name}"

[params]

compress/mode=2
compress/high_quality=true
compress/normal_map=2
mipmaps/generate=true
process/fix_alpha_border=false
"""


def fetch(src: Path, part: str) -> np.ndarray:
    path = src / f"fir_sapling_medium_twigs_{part}_2k.jpg"
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        ask = urllib.request.Request(URL.format(part), headers={"User-Agent": "Mozilla/5.0"})
        path.write_bytes(urllib.request.urlopen(ask, timeout=120).read())
    im = cv2.imread(str(path), cv2.IMREAD_COLOR)
    if im is None or im.shape[:2] != (2048, 2048):
        sys.exit(f"60_sprays: {path} isn't 2048 px square")
    return im.astype(np.float32) / 255.0


def linear(c: np.ndarray) -> np.ndarray:
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def coded(c: np.ndarray) -> np.ndarray:
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


class Sheet:
    """A cell being painted: linear colour, cover, normal and height, from the bottom of the pile up."""

    def __init__(self):
        self.colour = np.zeros((CELL_H, CELL_W, 3), np.float32)
        self.cover = np.zeros((CELL_H, CELL_W), np.float32)
        self.normal = np.zeros((CELL_H, CELL_W, 2), np.float32)

    def lay(self, colour, cover, normal, foot, angle, scale, stem, shade):
        """Lays a sprig with its stem's foot at `foot`, turned `angle` radians clockwise from straight up."""
        h, w = cover.shape
        c, s = np.cos(angle) * scale, np.sin(angle) * scale
        far = int(np.hypot(w, h) * scale) + 2
        x0, y0 = max(int(foot[0]) - far, 0), max(int(foot[1]) - far, 0)
        x1, y1 = min(int(foot[0]) + far, CELL_W), min(int(foot[1]) + far, CELL_H)
        if x1 <= x0 or y1 <= y0:
            return
        m = np.float32([[c, -s, foot[0] - x0 - c * stem * w + s * h], [s, c, foot[1] - y0 - s * stem * w - c * h]])
        put = lambda im: cv2.warpAffine(im, m, (x1 - x0, y1 - y0), flags=cv2.INTER_LINEAR)
        a = put(cover)[..., None]
        turned = put(normal)
        ca, sa = np.cos(angle), np.sin(angle)
        # The picture's y runs down and the normal's up.
        turned = np.dstack([ca * turned[..., 0] + sa * turned[..., 1], -sa * turned[..., 0] + ca * turned[..., 1]])
        here = np.s_[y0:y1, x0:x1]
        self.colour[here] = self.colour[here] * (1 - a) + put(colour * cover[..., None]) * shade
        self.normal[here] = self.normal[here] * (1 - a) + turned * a
        self.cover[here] = self.cover[here] * (1 - a[..., 0]) + a[..., 0]


def shrunk(sprig, by):
    """Halves a sprig until it is no more than twice its size on the sheet, so that no needle is skipped."""
    colour, cover, normal, stem = sprig
    while by < 0.5:
        size = (cover.shape[1] // 2, cover.shape[0] // 2)
        weight = cv2.resize(cover, size, interpolation=cv2.INTER_AREA)
        colour = cv2.resize(colour * cover[..., None], size, interpolation=cv2.INTER_AREA) / np.maximum(weight, 1e-3)[..., None]
        normal = cv2.resize(normal, size, interpolation=cv2.INTER_AREA)
        cover = weight
        by *= 2
    return colour, cover, normal, stem, by


def noise(rng, shape, cycles: float) -> np.ndarray:
    small = rng.normal(size=(max(int(shape[0] * cycles / shape[1]), 2) + 3, int(cycles) + 3)).astype(np.float32)
    f = cv2.resize(small, (shape[1], shape[0]), interpolation=cv2.INTER_CUBIC)
    return (f - f.mean()) / f.std()


def bough(rng, sprigs, full: float) -> tuple[np.ndarray, np.ndarray]:
    sheet = Sheet()
    foot = np.array([CELL_W / 2, CELL_H - 6.0])
    bend = rng.uniform(-0.05, 0.05)
    stem_at = lambda s: foot + np.array([np.sin(s * np.pi) * bend * CELL_W, -s * (CELL_H - 70)])
    order, fingers = [], []
    stations = 19
    for i in range(stations):
        s = 0.05 + 0.93 * (i / (stations - 1)) ** 0.92
        reach = 218 * full * np.sin(np.pi * min(0.16 + 0.95 * s, 1.0)) ** 0.75 * (1.06 - 0.72 * s)
        for side in (-1, 1):
            lean = side * (1.02 - 0.42 * s + rng.uniform(-0.10, 0.10))
            out = np.array([np.sin(lean), -np.cos(lean)])
            long_ = reach * rng.uniform(0.78, 1.06)
            n = max(int(long_ / 34), 1)
            if rng.random() < 0.9:
                start = rng.uniform(0.0, 0.22)
                fingers.append((stem_at(s) + out * long_ * start, out, long_ * rng.uniform(0.62, 0.92) * (1 - start), rng.uniform(15, 27) * (1.1 - 0.35 * s)))
            for k in range(n):
                at = stem_at(s) + out * long_ * k / n + np.array([0, (k / n) ** 2 * -10])
                size = (118 - 34 * s) * (1.05 - 0.3 * k / n) * rng.uniform(0.85, 1.15)
                for turn in ((0.0,) if k == n - 1 else (-0.55, 0.55)):
                    order.append((s * 0.4 + rng.uniform(0, 0.5) + k / n * 0.25, at, lean + turn * rng.uniform(0.6, 1.2), size))
    order.append((2.0, stem_at(0.90), 0.0, 120))
    for s in np.arange(0.06, 0.9, 0.09):
        fingers.append((stem_at(s), np.array([0.0, -1.0]), rng.uniform(40, 95), rng.uniform(15, 26) * (1.15 - 0.5 * s)))
    order.sort(key=lambda o: o[0])
    for depth, at, angle, size in order:
        sprig = sprigs[rng.integers(len(sprigs))]
        colour, cover, normal, stem, by = shrunk(sprig, size / sprig[1].shape[0])
        # What lies lower in the pile is in the shade of what lies over it.
        sheet.lay(colour, cover, normal, at, angle, by, stem, 0.42 + 0.58 * min(depth / 0.9, 1.0) * rng.uniform(0.85, 1.15))
    stem = np.zeros((CELL_H, CELL_W), np.float32)
    points = np.array([stem_at(s) for s in np.linspace(0, 0.75, 24)], np.int32)
    for a, b, i in zip(points[:-1], points[1:], range(99)):
        cv2.line(stem, a.tolist(), b.tolist(), 1.0, max(7 - i // 4, 2), cv2.LINE_AA)
    under = stem[..., None] * (1 - sheet.cover[..., None])
    sheet.colour += under * np.array([0.028, 0.040, 0.060], np.float32)
    sheet.cover = np.maximum(sheet.cover, stem)
    # Snow lies along each side branch in a finger of its own, broken where it has slid off, and runs together over the stem.
    y, x = np.mgrid[0:CELL_H, 0:CELL_W].astype(np.float32)
    lumps = 0.6 * noise(rng, sheet.cover.shape, 16) + 0.4 * noise(rng, sheet.cover.shape, 40)
    grain = noise(rng, sheet.cover.shape, 120)
    snow = np.zeros_like(x)
    for foot_, out, long_, wide in fingers:
        to = np.array([x - foot_[0], y - foot_[1]])
        along = to[0] * out[0] + to[1] * out[1]
        off = np.hypot(along - np.clip(along, 0, long_), to[0] * out[1] - to[1] * out[0]) + lumps * 3.4 + grain * 1.1
        tall = np.sqrt(np.clip(1 - (off / (wide * (1.12 - 0.5 * np.clip(along / long_, 0, 1)))) ** 2, 0, 1))
        snow = np.maximum(snow, tall * (0.62 + 0.38 * min(wide / 24, 1)))
    slid = np.clip(noise(rng, sheet.cover.shape, 9) * 0.55 + 0.80, 0, 1)
    snow = cv2.GaussianBlur(np.clip(snow * slid + 0.05 * lumps * (snow > 0) + 0.015 * grain * (snow > 0), 0, 1), (0, 0), 1.6)
    # Between the fingers the needles wear a dusting.
    dust = np.clip(0.17 + 0.09 * noise(rng, sheet.cover.shape, 22) + 0.07 * noise(rng, sheet.cover.shape, 170), 0, 0.36)
    snow = np.maximum(snow, dust * np.clip(cv2.GaussianBlur(sheet.cover, (0, 0), 9) * 1.6 - 0.5, 0, 1))
    # Where it lies deepest it bridges the gaps between the needles.
    bridge = np.clip((snow - 0.42) * 7, 0, 1)
    sheet.colour += ((1 - sheet.cover) * bridge)[..., None] * np.array([0.02, 0.05, 0.03], np.float32)
    sheet.cover = np.maximum(sheet.cover, bridge)
    # The snow's own relief, over the needles' where it covers them.
    round_ = cv2.GaussianBlur(snow.astype(np.float32), (0, 0), 2.5) * 20
    lean = np.dstack([-cv2.Sobel(round_, cv2.CV_32F, 1, 0, scale=1 / 8), cv2.Sobel(round_, cv2.CV_32F, 0, 1, scale=1 / 8)])
    lean /= np.sqrt(1 + (lean ** 2).sum(axis=2))[..., None]
    over = np.clip((snow - 0.22) * 6, 0, 1)[..., None]
    sheet.normal = sheet.normal * (1 - over) + lean * over
    return finish(sheet, snow)


def finish(sheet: Sheet, snow: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    cover = np.clip(sheet.cover, 0, 1)
    solid = sheet.colour / np.maximum(cover, 1e-3)[..., None]
    # The colour runs on past the edge, so that no mip draws a dark fringe.
    weight = (cover > 0.5).astype(np.float32)
    spread, total = solid * weight[..., None], weight.copy()
    for sigma in (2, 6, 18, 60):
        wide, share = cv2.GaussianBlur(solid * weight[..., None], (0, 0), sigma), cv2.GaussianBlur(weight, (0, 0), sigma)
        empty = total < 0.02
        spread[empty] = (wide / np.maximum(share, 1e-5)[..., None])[empty]
        total[empty & (share > 1e-4)] = 1.0
    return np.dstack([coded(spread), cover]), np.dstack([snow, sheet.normal[..., 1] * 0.5 + 0.5, sheet.normal[..., 0] * 0.5 + 0.5])


def bare(rng) -> tuple[np.ndarray, np.ndarray]:
    """The end of a leafless branch: it forks and forks again, each twig curving up toward the light."""
    k = 2
    h, w = CELL_H * k, int(CELL_W * k * BARE_WIDE)
    wood, shade, snow = (np.zeros((h, w), np.float32) for _ in range(3))
    fine = lambda p: tuple(int(round(v * 16)) for v in p)

    def grow(at, angle, long_, thick, depth):
        steps = max(int(long_ / (14 * k)), 3)
        curl = rng.uniform(-0.05, 0.05)
        for i in range(steps):
            angle += curl + rng.uniform(-0.05, 0.05) - angle * 0.035
            to = at + np.array([np.sin(angle), -np.cos(angle)]) * long_ / steps
            t = max(thick * (1 - 0.6 * i / steps), 1.0)
            wide = max(int(round(t)), 1)
            cv2.line(wood, fine(at), fine(to), min(t / wide, 1.0), wide, cv2.LINE_AA, 4)
            cv2.line(shade, fine(at), fine(to), float(rng.uniform(0.7, 1.2)), wide, cv2.LINE_AA, 4)
            lies = min(abs(np.sin(angle)) * 1.5, 1.0)
            if lies > 0.4 and rng.random() < 0.8:
                lift = np.array([0, t * 0.5])
                cv2.line(snow, fine(at - lift), fine(to - lift), float(lies), max(int(round(t * 0.8)), 1), cv2.LINE_AA, 4)
            at = to
            if depth < 5 and i >= 1 and rng.random() < (0.55, 0.50, 0.42, 0.36, 0.30)[depth]:
                off = (1 if (i + depth) % 2 else -1) * rng.uniform(0.40, 0.85)
                room = 1.0 - 0.75 * i / steps
                grow(at, np.clip(angle + off, -1.35, 1.35), long_ * rng.uniform(0.34, 0.52) * room + 16 * k, t * 0.58, depth + 1)

    grow(np.array([w / 2, h - 4.0]), 0.0, h * 0.93, 5.5 * k, 0)
    small = lambda im: cv2.resize(im, (CELL_W, CELL_H), interpolation=cv2.INTER_AREA)
    sheet = Sheet()
    sheet.cover = np.clip(small(np.maximum(wood, snow)) * 1.5, 0, 1)
    bark = np.array([0.034, 0.042, 0.055], np.float32)
    sheet.colour = bark * (small(shade) / np.maximum(small(np.maximum(wood, snow)), 1e-3))[..., None] * sheet.cover[..., None]
    return finish(sheet, np.clip(small(snow) * 1.3, 0, 1))


def flower(rng, size: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """One Yoshino blossom seen from a chance side, `size` px wide: linear BGR, cover, and the way its surface leans.

    Five notched petals, nearly white with a pink flush that deepens to the eye, and the stamens over it."""
    y, x = np.mgrid[0:size, 0:size].astype(np.float32) / (size - 1) * 2 - 1
    tilt, turn, spin = rng.uniform(0.0, 1.05), rng.uniform(0, 2 * np.pi), rng.uniform(0, 2 * np.pi)
    # Back from the picture onto the flower's own face, which leans `tilt` away toward `turn`.
    along, across = x * np.cos(turn) + y * np.sin(turn), -x * np.sin(turn) + y * np.cos(turn)
    along /= np.cos(tilt)
    r, a = np.hypot(along, across), np.arctan2(across, along) + spin
    lobe = np.abs(((a / (2 * np.pi) * 5) % 1) - 0.5) * 2          # 0 down the middle of a petal, 1 between two
    edge = 0.93 * (1 - 0.55 * lobe ** 3.2) * (1 - 0.16 * np.clip(1 - lobe * 5, 0, 1))
    soft = 2.2 / size
    cover = np.clip((edge - r) / soft + 0.5, 0, 1)
    flush = np.clip(1 - r / 0.62, 0, 1) ** 1.3
    vein = 0.5 + 0.5 * np.cos(a * 5 * 7)
    petal = np.array([0.84, 0.74, 0.93], np.float32) * (1 - flush[..., None]) + np.array([0.42, 0.20, 0.72], np.float32) * flush[..., None]
    petal = petal * (1 - 0.10 * lobe ** 4 - 0.05 * vein)[..., None] * rng.uniform(0.86, 1.06)
    stamens = (np.abs(np.sin(a * 9 + 1.0)) > 0.93) & (r < 0.42) | (r < 0.09)
    petal[stamens] = np.array([0.16, 0.42, 0.62], np.float32) * rng.uniform(0.7, 1.2)
    # A shallow cup: each petal leans in toward the eye.
    lean = np.dstack([-x * 0.55 + np.sin(tilt) * np.cos(turn), y * 0.55 - np.sin(tilt) * np.sin(turn)])
    return petal, cover, lean


def blossom(rng) -> tuple[np.ndarray, np.ndarray]:
    """The end of a cherry branch in full bloom: twigs that fork twice, with an umbel of four to six flowers every few
    centimetres and buds at the tips. A cell stands for some 3 m, so a flower of 35 mm is drawn a little over its size."""
    k = 2
    h, w = CELL_H * k, int(CELL_W * k * BARE_WIDE)
    wood = np.zeros((h, w), np.float32)
    fine = lambda p: tuple(int(round(v * 16)) for v in p)
    seats = []

    def grow(at, angle, long_, thick, depth):
        steps = max(int(long_ / (18 * k)), 3)
        curl = rng.uniform(-0.04, 0.04)
        for i in range(steps):
            angle += curl + rng.uniform(-0.07, 0.07) - angle * 0.03
            to = at + np.array([np.sin(angle), -np.cos(angle)]) * long_ / steps
            wide = max(int(round(thick * (1 - 0.6 * i / steps))), 1)
            cv2.line(wood, fine(at), fine(to), 1.0, wide, cv2.LINE_AA, 4)
            if depth > 0 or i > steps * 0.25:
                seats.append(to)
            at = to
            if depth < 3 and i >= 1 and rng.random() < (0.50, 0.30, 0.15)[depth]:
                off = (1 if (i + depth) % 2 else -1) * rng.uniform(0.45, 1.0)
                grow(at, np.clip(angle + off, -1.5, 1.5), long_ * rng.uniform(0.30, 0.48) * (1 - 0.7 * i / steps) + 18 * k, thick * 0.55, depth + 1)

    grow(np.array([w / 2, h - 4.0]), 0.0, h * 0.90, 7 * k, 0)
    colour = np.repeat(wood[..., None], 3, axis=2) * np.array([0.030, 0.034, 0.045], np.float32)
    cover, normal = wood.copy(), np.zeros((h, w, 2), np.float32)
    kinds = [flower(rng, int(rng.uniform(17, 26)) * k) for _ in range(72)]
    laid = []
    for seat in seats:
        if rng.random() < 0.42:
            continue
        whole = rng.random()  # how far up the pile this umbel sits
        for _ in range(int(rng.integers(5, 10))):
            away = rng.normal(0, 8.5 * k, 2) + np.array([0, 3 * k])
            laid.append((0.65 * whole + 0.35 * rng.random(), seat + away))
    # The lowest of a cluster lie in the shade of the ones over them.
    for depth, at in sorted(laid, key=lambda e: e[0]):
        petal, over, lean = kinds[int(rng.integers(len(kinds)))]
        n = len(over)
        x0, y0 = int(at[0] - n / 2), int(at[1] - n / 2)
        if x0 < 0 or y0 < 0 or x0 + n > w or y0 + n > h:
            continue
        here = np.s_[y0:y0 + n, x0:x0 + n]
        a = over[..., None]
        colour[here] = colour[here] * (1 - a) + petal * a * (0.40 + 0.60 * depth)
        normal[here] = normal[here] * (1 - a) + lean * a
        cover[here] = np.maximum(cover[here], over)
    small = lambda im: cv2.resize(im, (CELL_W, CELL_H), interpolation=cv2.INTER_AREA)
    sheet = Sheet()
    sheet.cover = np.clip(small(cover) * 1.15, 0, 1)
    sheet.colour = small(colour)
    sheet.normal = np.clip(small(normal), -0.95, 0.95)
    return finish(sheet, np.zeros((CELL_H, CELL_W), np.float32))


def save(name: str, sheet: np.ndarray) -> None:
    cv2.imwrite(str(OUT / name), np.rint(np.clip(sheet, 0, 1) * 255).astype(np.uint8), [cv2.IMWRITE_WEBP_QUALITY, 92])
    meta = OUT / f"{name}.import"
    if not meta.exists():
        meta.write_text(IMPORT.format(name=name), newline="\n")
    print(f"{name}: {(OUT / name).stat().st_size / 1e6:.1f} MB")


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--src", type=Path, default=ROOT / "data" / "look" / "fir")
    src = p.parse_args().src
    colour, normal = linear(fetch(src, "diff")), fetch(src, "nor_gl")
    sprigs = []
    for (x0, y0, x1, y1), stem in SPRIGS:
        c, n = colour[y0:y1, x0:x1], normal[y0:y1, x0:x1]
        cover = np.clip((c.max(axis=2) - 0.004) / 0.012, 0, 1)
        # Only the sprig itself: its neighbours reach into the box.
        parts, at, stats, _ = cv2.connectedComponentsWithStats((cover > 0.3).astype(np.uint8), connectivity=8)
        cover = cover * cv2.dilate((at == 1 + stats[1:, cv2.CC_STAT_AREA].argmax()).astype(np.float32), np.ones((5, 5)))
        # The scan is a sapling's yellow-green; the city's Douglas firs are darker and bluer (Jacobson, "Trees of Seattle").
        c = c * np.array([1.05, 0.62, 0.55], np.float32)
        sprigs.append((c, cover, np.dstack([n[..., 2] * 2 - 1, n[..., 1] * 2 - 1]) * cover[..., None], stem))
    rng = np.random.default_rng(60)
    rows = [[bough(rng, sprigs, full) for full in (1.0, 0.9, 1.05, 0.8)], [bare(rng) for _ in range(4)]]
    for name, i in (("tree_sprays.webp", 0), ("tree_sprays_form.webp", 1)):
        save(name, np.vstack([np.hstack([cell[i] for cell in row]) for row in rows]))
    blooms = [blossom(rng) for _ in range(4)]
    for name, i in (("tree_blossom.webp", 0), ("tree_blossom_form.webp", 1)):
        save(name, np.hstack([cell[i] for cell in blooms]))


if __name__ == "__main__":
    main()
