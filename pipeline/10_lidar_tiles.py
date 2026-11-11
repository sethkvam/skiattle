"""Stream King County 2021 lidar from the USGS EPT and grid 1 km tiles.

Per tile writes:
  dtm/<x>_<y>.tif  IDW of ground returns (class 2), 1 m
  dsm/<x>_<y>.tif  max of first returns from classes 1, 2, 17 (bridges), 1 m
Tiles that already exist are skipped, so the script can be re-run to resume.
"""
import json
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor, as_completed

import numpy as np
import pdal
from pyproj import Transformer

from config import CRS, EPT_RESOLUTION, EPT_URL, RES, TILE, WORK, XMAX, XMIN, YMAX, YMIN

BUFFER = 20  # metres of overlap so IDW is continuous across tile edges
to3857 = Transformer.from_crs(CRS, "EPSG:3857", always_xy=True)


def ept_bounds(x0, y0):
    xs, ys = [], []
    for x in (x0 - BUFFER, x0 + TILE + BUFFER):
        for y in (y0 - BUFFER, y0 + TILE + BUFFER):
            X, Y = to3857.transform(x, y)
            xs.append(X)
            ys.append(Y)
    return f"([{min(xs):.1f},{max(xs):.1f}],[{min(ys):.1f},{max(ys):.1f}])"


def grid_writer(path, x0, y0, output_type, window):
    n = int(TILE / RES)
    return {
        "type": "writers.gdal",
        "filename": str(path),
        "resolution": RES,
        "origin_x": x0,
        "origin_y": y0,
        "width": n,
        "height": n,
        "output_type": output_type,
        "window_size": window,
        "data_type": "float32",
        "nodata": -9999,
        "gdalopts": "COMPRESS=DEFLATE,PREDICTOR=3,TILED=YES",
    }


def run_tile(x0, y0):
    dtm = WORK / "dtm" / f"{x0}_{y0}.tif"
    dsm = WORK / "dsm" / f"{x0}_{y0}.tif"
    empty = WORK / "empty" / f"{x0}_{y0}"
    if (dtm.exists() and dsm.exists()) or empty.exists():
        return x0, y0, 0, 0.0
    t = time.time()
    fetch = [
        {"type": "readers.ept", "filename": EPT_URL, "bounds": ept_bounds(x0, y0),
         "resolution": EPT_RESOLUTION, "threads": 4},
        {"type": "filters.expression", "expression": "Classification != 7 && Classification != 18"},
        {"type": "filters.reprojection", "in_srs": "EPSG:3857", "out_srs": CRS},
    ]
    grids = [
        ("Classification == 2", grid_writer(dtm, x0, y0, "idw", 4)),
        ("ReturnNumber == 1 && (Classification == 1 || Classification == 2 || Classification == 17)",
         grid_writer(dsm, x0, y0, "max", 1)),
    ]
    for attempt in range(4):
        try:
            p = pdal.Pipeline(json.dumps(fetch))
            count = p.execute()
            if count == 0:  # open water outside the lidar footprint
                empty.parent.mkdir(exist_ok=True)
                empty.touch()
                return x0, y0, 0, time.time() - t
            arr = p.arrays[0]
            selected = [arr["Classification"] == 2,
                        (arr["ReturnNumber"] == 1) & np.isin(arr["Classification"], (1, 2, 17))]
            for (expr, writer), sel in zip(grids, selected):
                if not sel.any():
                    continue
                stages = [{"type": "filters.expression", "expression": expr}, writer]
                pdal.Pipeline(json.dumps(stages), arrays=p.arrays).execute()
            return x0, y0, count, time.time() - t
        except RuntimeError as e:
            err = e
            for f in (dtm, dsm):
                f.unlink(missing_ok=True)
            time.sleep(2 + 4 * attempt)
    raise RuntimeError(f"tile {x0},{y0}: {err}")


def run_tile_subprocess(x0, y0):
    # One interpreter per tile: the macOS sandbox blocks the semaphore probe
    # ProcessPoolExecutor needs, and PDAL holds the GIL while it executes.
    # PDAL aborts the process on transient HTTP errors, so retry out here.
    for attempt in range(4):
        r = subprocess.run([sys.executable, __file__, "--tile", str(x0), str(y0)],
                           capture_output=True, text=True)
        if r.returncode == 0:
            break
        time.sleep(3 + 5 * attempt)
    if r.returncode != 0:
        raise RuntimeError(f"tile {x0},{y0}: {r.stderr.strip().splitlines()[-1:]}")
    return int(r.stdout.strip().split()[-1])


def main():
    if sys.argv[1:2] == ["--tile"]:
        print(run_tile(int(sys.argv[2]), int(sys.argv[3]))[2])
        return
    workers = int(sys.argv[1]) if len(sys.argv) > 1 else 6
    (WORK / "dtm").mkdir(parents=True, exist_ok=True)
    (WORK / "dsm").mkdir(parents=True, exist_ok=True)
    tiles = [(x, y) for y in range(YMIN, YMAX, TILE) for x in range(XMIN, XMAX, TILE)]
    t0 = time.time()
    done = failed = pts = 0
    with ThreadPoolExecutor(workers) as ex:
        futs = [ex.submit(run_tile_subprocess, x, y) for x, y in tiles]
        for f in as_completed(futs):
            try:
                pts += f.result()
            except Exception as e:  # noqa: BLE001 - report and continue
                failed += 1
                print("FAIL", e, flush=True)
            done += 1
            if done % 25 == 0 or done == len(tiles):
                el = time.time() - t0
                print(f"{done}/{len(tiles)} tiles, {pts/1e6:.0f}M pts, {failed} failed, "
                      f"{el/60:.1f} min elapsed, ETA {el/done*(len(tiles)-done)/60:.1f} min", flush=True)
    print(f"Total runtime: {(time.time()-t0)/60:.1f} min")
    if failed:  # the tiles on disk are kept, so running it again fetches only these
        sys.exit(f"{failed} of {len(tiles)} tiles failed; run it again before 20_merge_dem.py fills them in")


if __name__ == "__main__":
    main()
