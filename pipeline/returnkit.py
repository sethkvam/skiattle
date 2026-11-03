"""Full-density lidar returns from USGS's EPT copy of the King County 2021 flight, in 50 m tiles cached under
data/raw/ept_tiles (one .npz a tile, about 150 KB, fetched once). dsm_1m.tif is built from about one point
per 4 m2; this flight has about 20 first returns per m2, which is what tells a ledge from the fountain beside
it. 56_street_spots.py reads them over the plazas and 57_verify_street_spots.py over its samples.

A fetch needs s3-us-west-2.amazonaws.com allowed in the sandbox. Tiles already on disk need no network, so a
rebuild with the cache in place runs offline.
"""
from concurrent.futures import ThreadPoolExecutor
import json
import math
import os
import time

import numpy as np
from pyproj import Transformer

from config import CRS, EPT_URL, RAW

CACHE = RAW / "ept_tiles"
TILE = 50.0          # m
NOISE = (7, 18)      # ASPRS low and high noise
COLS = ("x", "y", "z", "cls", "rn", "nr")


def _tile_path(i, j):
    return CACHE / f"{i}_{j}.npz"


def _fetch(i, j):
    """Every return (not noise) of one tile, as cm off its south-west corner, written atomically."""
    if _tile_path(i, j).exists():
        return
    import pdal
    x0, y0 = i * TILE, j * TILE
    to3857 = Transformer.from_crs(CRS, "EPSG:3857", always_xy=True)
    xs, ys = zip(*(to3857.transform(x, y) for x in (x0 - 1, x0 + TILE + 1) for y in (y0 - 1, y0 + TILE + 1)))
    keep = " && ".join(f"Classification != {c}" for c in NOISE)
    pipe = pdal.Pipeline(json.dumps([
        {"type": "readers.ept", "filename": EPT_URL, "bounds": f"([{min(xs)},{max(xs)}],[{min(ys)},{max(ys)}])"},
        {"type": "filters.expression", "expression": keep},
        {"type": "filters.reprojection", "in_srs": "EPSG:3857", "out_srs": CRS}]))
    pipe.execute()
    a = pipe.arrays[0]
    a = a[(a["X"] >= x0) & (a["X"] < x0 + TILE) & (a["Y"] >= y0) & (a["Y"] < y0 + TILE)]
    CACHE.mkdir(parents=True, exist_ok=True)
    f = _tile_path(i, j)
    tmp = f.with_name(f"{f.stem}.{os.getpid()}.tmp.npz")
    z0 = float(a["Z"].min()) if len(a) else 0.0
    np.savez_compressed(tmp, z0=z0,
                        x=np.round((a["X"] - x0) * 100).astype(np.uint16), y=np.round((a["Y"] - y0) * 100).astype(np.uint16),
                        z=np.round((a["Z"] - z0) * 100).astype(np.int32), cls=a["Classification"].astype(np.uint8),
                        rn=a["ReturnNumber"].astype(np.uint8), nr=a["NumberOfReturns"].astype(np.uint8))
    tmp.replace(f)


def _load(i, j):
    f = _tile_path(i, j)
    if not f.exists():
        _fetch(i, j)
    d = np.load(f)
    return {"x": d["x"] / 100.0 + i * TILE, "y": d["y"] / 100.0 + j * TILE, "z": d["z"] / 100.0 + float(d["z0"]),
            "cls": d["cls"], "rn": d["rn"], "nr": d["nr"]}


def tiles_of(x0, y0, x1, y1):
    return [(i, j) for i in range(math.floor(x0 / TILE), math.floor(x1 / TILE) + 1)
            for j in range(math.floor(y0 / TILE), math.floor(y1 / TILE) + 1)]


def prefetch(boxes, workers=4):
    """Fetch the tiles the boxes touch that aren't on disk yet, four at a time: about 5 tiles a second."""
    todo = sorted({t for b in boxes for t in tiles_of(*b) if not _tile_path(*t).exists()})
    if not todo:
        return
    t0 = time.time()
    with ThreadPoolExecutor(workers) as ex:
        for n, _ in enumerate(ex.map(lambda t: _fetch(*t), todo), 1):
            if n % 100 == 0 or n == len(todo):
                print(f"  returns: {n}/{len(todo)} tiles in {time.time() - t0:.1f}s", flush=True)


def returns_in(x0, y0, x1, y1):
    """Every return in the box (UTM metres): {x, y, z, cls, rn, nr}, cached by tile."""
    parts = [_load(i, j) for i, j in tiles_of(x0, y0, x1, y1)]
    out = {c: np.concatenate([p[c] for p in parts]) for c in COLS}
    m = (out["x"] >= x0) & (out["x"] <= x1) & (out["y"] >= y0) & (out["y"] <= y1)
    return {c: v[m] for c, v in out.items()}
