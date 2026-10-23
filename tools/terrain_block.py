"""Cut an 8 x 8 km block of Seattle's ground at the engine's 2 m and at the master 1 m spacing, to measure
what a 1 m Terrain3D would cost (game/tools/bench_terrain.gd) without exporting the whole map at 1 m.

    .tools/env/bin/python tools/terrain_block.py <out_dir>       # ~1 min, ~0.4 GB in out_dir

The block is x -4096..4096, z -6144..2048 in the Godot frame: 4 x 4 regions at 2 m, 8 x 8 at 1 m, with
downtown, the waterfront, Queen Anne (Kerry Park), Capitol Hill, Beacon Hill and part of Elliott Bay.

- 2 m: the game's own heights.exr and color.png (pipeline/50_export_engine.py), cropped.
- 1 m: each vertex is the mean of the four 1 m cells of data/out/dem_1m.tif touching it, as the export
  makes its 2 m vertices from four cells, through the same engine_y (k = 3) and sea-floor clamp. It
  skips the export's terrain fills, the levelling across runs and the painted landmarks, which change
  a few thousand vertices' values, not their count. The colour map is the 2 m one, each pixel doubled.
"""
import json
import sys
import time
from pathlib import Path

import cv2
import numpy as np
import rasterio

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "pipeline"))
from config import ORIGIN_E, ORIGIN_N, XMIN, YMAX, engine_y  # noqa: E402

SEAFLOOR_CLAMP = -30.0   # pipeline/50_export_engine.py
NODATA = -9999.0
X0, Z0, SIZE_M = -4096, -6144, 8192   # Godot frame: on the 2 m region grid (2048 m) and the 1 m one (1024 m)


def main() -> None:
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    t0 = time.time()
    manifest = json.loads((ROOT / "game" / "manifest.json").read_text())
    k = float(manifest["exaggeration"])
    e0, n0 = ORIGIN_E + X0, ORIGIN_N - Z0          # NW corner of the block, UTM 10N
    c0, r0 = int(e0 - XMIN), int(YMAX - n0)        # its 1 m column and row from the map's NW corner

    heights = cv2.imread(manifest["heights"], cv2.IMREAD_UNCHANGED)
    color = cv2.imread(manifest["color"], cv2.IMREAD_UNCHANGED)
    n2 = SIZE_M // 2
    h2 = np.ascontiguousarray(heights[r0 // 2:r0 // 2 + n2, c0 // 2:c0 // 2 + n2])
    col2 = np.ascontiguousarray(color[r0 // 2:r0 // 2 + n2, c0 // 2:c0 // 2 + n2])
    del heights, color
    cv2.imwrite(str(out / "heights_2m.exr"), h2, [cv2.IMWRITE_EXR_TYPE, cv2.IMWRITE_EXR_TYPE_FLOAT])
    cv2.imwrite(str(out / "color_2m.png"), col2)
    print(f"2 m: {h2.shape[1]} x {h2.shape[0]} vertices from the game's heights.exr, {time.time() - t0:.0f}s", flush=True)

    with rasterio.open(ROOT / "data" / "out" / "dem_1m.tif") as dem:
        a = dem.read(1, window=rasterio.windows.Window(c0 - 1, r0 - 1, SIZE_M + 1, SIZE_M + 1),
                     boundless=True, fill_value=NODATA)
    a[a == NODATA] = np.nan
    with np.errstate(invalid="ignore"):
        stack = np.stack([a[:-1, :-1], a[:-1, 1:], a[1:, :-1], a[1:, 1:]])
        z = np.nanmean(stack, axis=0)
    del stack, a
    z = np.maximum(np.nan_to_num(z, nan=SEAFLOOR_CLAMP), SEAFLOOR_CLAMP)
    h1 = engine_y(z, k).astype(np.float32)
    del z
    cv2.imwrite(str(out / "heights_1m.exr"), h1, [cv2.IMWRITE_EXR_TYPE, cv2.IMWRITE_EXR_TYPE_FLOAT])
    cv2.imwrite(str(out / "color_1m.png"), np.repeat(np.repeat(col2, 2, axis=0), 2, axis=1))
    # The two grids agree where they share vertices (every other 1 m vertex is a 2 m one).
    d = h1[::2, ::2] - h2
    print(f"1 m: {h1.shape[1]} x {h1.shape[0]} vertices from dem_1m.tif; on the shared vertices it differs from "
          f"the game's 2 m by median {np.median(np.abs(d)):.3f} m, p99 {np.percentile(np.abs(d), 99):.2f} m; "
          f"{time.time() - t0:.0f}s", flush=True)
    (out / "block.json").write_text(json.dumps({"import_position": [X0, 0.0, Z0], "size_m": SIZE_M,
                                                "exaggeration": k, "utm_nw": [e0, n0]}, indent=1))


if __name__ == "__main__":
    main()
