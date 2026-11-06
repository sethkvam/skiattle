"""Full-density lidar returns from USGS's EPT copy of the King County 2021 flight, in 50 m tiles cached under
data/raw/ept_tiles (one .npz a tile, about 150 KB, fetched once). dsm_1m.tif is built from about one point
per 4 m2; this flight has about 20 first returns per m2, which is what tells a ledge from the fountain beside
it. 56_street_spots.py reads them over the plazas and 57_verify_street_spots.py over its samples.

A fetch needs s3-us-west-2.amazonaws.com allowed in the sandbox. Tiles already on disk need no network, so a
rebuild with the cache in place runs offline. A failed read is tried again (TRIES); a tile that still fails stops
the run, and a re-run resumes from the tiles on disk. With APART, which both steps set, the fetches run BATCH tiles
to a Python of their own, which goes round again when PDAL takes its process down (_batch).
"""
from concurrent.futures import ThreadPoolExecutor
import json
import math
import os
import random
import subprocess
import sys
import time

import numpy as np
from pyproj import Transformer

from config import CRS, EPT_URL, RAW

CACHE = RAW / "ept_tiles"
TILE = 50.0          # m
NOISE = (7, 18)      # ASPRS low and high noise
COLS = ("x", "y", "z", "cls", "rn", "nr")
# One outage stopped a rebuild at about 700 of 1,151 tiles on 2026-11-03, with the host back seconds later. Waits of
# about 2, 4, 8 and 16 s, 30 s in all, each 25% either way so that four threads don't all come back at once.
TRIES = 5
WAIT = 2.0           # s, before the second try; doubles each try
# PDAL's words for a failed read, which test_returnkit.py asks PDAL for. ept.json or a hierarchy page: "Could not read
# from '...'". A data tile: "Error reading tile <key>: Could not read from '...'", or, as arbiter passes on a body cut
# off part way, "Error reading tile <key>: readers.las: Couldn't read LAS header...".
READ_FAILED = ("Could not read from", "Error reading tile")
# PDAL also takes its process down now and then, as 10_lidar_tiles.py says, with no exception for _read to see: on a
# home link on Windows, a crash with no message after about 100 tiles (README, Windows). So with APART a step's fetches
# run in processes of their own.
APART = False        # 56_street_spots.py and 57_verify_street_spots.py set it; test_returnkit.py's stand-in needs it off
BATCH = 25           # tiles a process fetches
CRASHES = 6          # processes in a row that die writing none of their tiles, before _batch gives up


def _tile_path(i, j):
    return CACHE / f"{i}_{j}.npz"


def _read(i, j, spec):
    """Run the pipeline, a new one each try since a failed one can't be run again. Only a failed read is tried again."""
    import pdal
    for attempt in range(1, TRIES + 1):
        try:
            pipe = pdal.Pipeline(spec)
            pipe.execute()
            return pipe.arrays[0]
        except RuntimeError as e:
            if not any(words in str(e) for words in READ_FAILED):
                raise
            if attempt == TRIES:
                raise RuntimeError(f"tile {i}_{j}: reading the lidar failed after {TRIES} tries: {e} The tiles on disk "
                                   "stay, so a re-run resumes from the cache. A host the sandbox denies fails the same "
                                   "way, so check that s3-us-west-2.amazonaws.com is allowed.") from e
            time.sleep(WAIT * 2 ** (attempt - 1) * random.uniform(0.75, 1.25))


def _fetch(i, j):
    """Every return (not noise) of one tile, as cm off its south-west corner, written atomically."""
    if _tile_path(i, j).exists():
        return
    x0, y0 = i * TILE, j * TILE
    to3857 = Transformer.from_crs(CRS, "EPSG:3857", always_xy=True)
    xs, ys = zip(*(to3857.transform(x, y) for x in (x0 - 1, x0 + TILE + 1) for y in (y0 - 1, y0 + TILE + 1)))
    keep = " && ".join(f"Classification != {c}" for c in NOISE)
    a = _read(i, j, json.dumps([
        {"type": "readers.ept", "filename": EPT_URL, "bounds": f"([{min(xs)},{max(xs)}],[{min(ys)},{max(ys)}])"},
        {"type": "filters.expression", "expression": keep},
        {"type": "filters.reprojection", "in_srs": "EPSG:3857", "out_srs": CRS}]))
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


def _child(todo):
    """The command that runs _fetch over the tiles into CACHE in a Python of its own, under -I like every step."""
    run = ("import pathlib, sys; sys.path.insert(0, sys.argv[1]); import returnkit; "
           "returnkit.CACHE = pathlib.Path(sys.argv[2]); [returnkit._fetch(*map(int, t.split(','))) for t in sys.argv[3:]]")
    return [sys.executable, "-I", "-X", "utf8", "-c", run, os.path.dirname(os.path.abspath(__file__)), str(CACHE),
            *(f"{i},{j}" for i, j in todo)]


def _batch(todo):
    """Fetch the tiles in a process of its own, and go round again with those it didn't write if the process died.
    A Python error there, a read _read has already tried again or any other, stops the run as it does in one process,
    since Python exits 1 on an error it raises. What a process wrote stays."""
    crashes = 0
    while todo:
        r = subprocess.run(_child(todo), capture_output=True, encoding="utf-8", errors="replace")
        said = r.stderr.strip().splitlines()[-1:]
        if r.returncode == 1:
            raise RuntimeError(f"returns: {said[0] if said else 'a fetch exited 1 and said nothing'}")
        left = [t for t in todo if not _tile_path(*t).exists()]
        crashes = 0 if len(left) < len(todo) else crashes + 1
        todo = left
        if todo and crashes >= CRASHES:
            raise RuntimeError(f"returns: {CRASHES} processes in a row died with none of {len(todo)} tiles written, the "
                               f"last with exit {r.returncode}: {said}. The tiles on disk stay, so a re-run resumes.")
        if todo:
            time.sleep(2 ** crashes)


def _load(i, j):
    f = _tile_path(i, j)
    if not f.exists():
        _batch([(i, j)]) if APART else _fetch(i, j)
    with np.load(f) as d:  # closed here, not at a collection: Windows can't remove a file that's open
        return {"x": d["x"] / 100.0 + i * TILE, "y": d["y"] / 100.0 + j * TILE, "z": d["z"] / 100.0 + float(d["z0"]),
                "cls": d["cls"], "rn": d["rn"], "nr": d["nr"]}


def tiles_of(x0, y0, x1, y1):
    return [(i, j) for i in range(math.floor(x0 / TILE), math.floor(x1 / TILE) + 1)
            for j in range(math.floor(y0 / TILE), math.floor(y1 / TILE) + 1)]


def prefetch(boxes, workers=4):
    """Fetch the tiles the boxes touch that aren't on disk yet, four at a time: about 5 tiles a second. With APART,
    four processes at a time, each BATCH tiles in turn."""
    todo = sorted({t for b in boxes for t in tiles_of(*b) if not _tile_path(*t).exists()})
    if not todo:
        return
    t0 = time.time()
    size = BATCH if APART else 1
    jobs = [todo[k:k + size] for k in range(0, len(todo), size)]
    with ThreadPoolExecutor(workers) as ex:
        for n, _ in enumerate(ex.map(_batch if APART else lambda t: _fetch(*t[0]), jobs), 1):
            if n * size % 100 == 0 or n == len(jobs):
                print(f"  returns: {min(n * size, len(todo))}/{len(todo)} tiles in {time.time() - t0:.1f}s", flush=True)


def returns_in(x0, y0, x1, y1):
    """Every return in the box (UTM metres): {x, y, z, cls, rn, nr}, cached by tile."""
    parts = [_load(i, j) for i, j in tiles_of(x0, y0, x1, y1)]
    out = {c: np.concatenate([p[c] for p in parts]) for c in COLS}
    m = (out["x"] >= x0) & (out["x"] <= x1) & (out["y"] >= y0) & (out["y"] <= y1)
    return {c: v[m] for c, v in out.items()}
