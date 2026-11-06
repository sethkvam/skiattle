#!/usr/bin/env python3
"""Checks the retries in returnkit.py, with no network and no data. A stand-in for pdal fails on demand, with the wait
stubbed, because a real outage can't be called up. The retry matches PDAL's messages, which a stand-in can't vouch for,
so the last check asks PDAL itself, reading from a server on loopback, and fails if an upgrade rewords them."""
import http.server
import json
import math
import os
import pathlib
import socketserver
import subprocess
import sys
import tempfile
import threading
import time
from collections import Counter
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # -I leaves this folder off the path

import numpy as np
from pyproj import Transformer

import returnkit
from config import CRS

HOST = "s3-us-west-2.amazonaws.com/usgs-lidar-public/WA_KingCo_1_2021"
DOWN = f"readers.ept: Could not read from '{HOST}/ept.json'."
TILE_DOWN = f"readers.ept: Error reading tile 20-1-2-3: Could not read from '{HOST}/ept-data/20-1-2-3.laz'."
TILE_CUT = "readers.ept: Error reading tile 20-1-2-3: readers.las: Couldn't read LAS header. File size insufficient."
OTHER = "readers.ept: Invalid/unknown srs.wkt specification."
ROW = [(10848 + n, 105577) for n in range(12)]
POINTS = [("X", "f8"), ("Y", "f8"), ("Z", "f8"), ("Classification", "u1"), ("ReturnNumber", "u1"), ("NumberOfReturns", "u1")]
TO_UTM = Transformer.from_crs("EPSG:3857", CRS, always_xy=True)
failures = []
waits = []


def check(what, ok):
    if not ok:
        failures.append(what)


class Pipe:
    def __init__(self, stub, spec):
        self.stub, self.ran = stub, False
        (x0, x1), (y0, y1) = json.loads(f"[{json.loads(spec)[0]['bounds'][1:-1]}]")
        x, y = TO_UTM.transform((x0 + x1) / 2, (y0 + y1) / 2)
        self.tile = (math.floor(x / returnkit.TILE), math.floor(y / returnkit.TILE))

    def execute(self):
        assert not self.ran, "a pipeline was run twice"  # not a RuntimeError, so it stops the test
        self.ran = True
        with self.stub.lock:
            self.stub.attempts[self.tile] += 1
            n = self.stub.attempts[self.tile]
        e = self.stub.fail(self.tile, n)
        if e is not None:
            raise e
        a = np.zeros(4, dtype=POINTS)
        a["X"], a["Y"] = self.tile[0] * returnkit.TILE + np.arange(1, 5), self.tile[1] * returnkit.TILE + np.arange(1, 5)
        a["Z"], a["Classification"], a["ReturnNumber"], a["NumberOfReturns"] = 30.0, 2, 1, 1
        self.arrays = [a]


class Stub:
    """Stands in for the pdal module. fail(tile, the tile's try counting from 1) gives what to raise, or None for points."""

    def __init__(self, fail=lambda tile, n: None):
        self.fail, self.attempts, self.lock = fail, Counter(), threading.Lock()
        sys.modules["pdal"] = self

    def Pipeline(self, spec):
        return Pipe(self, spec)


def box(tiles):
    """A box inside the tiles' corners, which touches exactly those tiles."""
    t = returnkit.TILE
    return (min(i for i, _ in tiles) * t + 1, min(j for _, j in tiles) * t + 1,
            max(i for i, _ in tiles) * t + t - 1, max(j for _, j in tiles) * t + t - 1)


def on_disk():
    return sorted(p.name for p in returnkit.CACHE.iterdir())


def names(tiles):
    return sorted(f"{i}_{j}.npz" for i, j in tiles)


def cached(tiles):
    """The tiles written by a working read: {tile: its bytes}."""
    Stub()
    for t in tiles:
        returnkit._fetch(*t)
    return {t: returnkit._tile_path(*t).read_bytes() for t in tiles}


def same(kept):
    return all(returnkit._tile_path(*t).read_bytes() == b for t, b in kept.items())


def raised(call):
    try:
        call()
    except Exception as e:
        return e
    return None


def twice_then_points(tile, n):
    """Fails twice, in each of PDAL's wordings by turn along the row, then reads."""
    return RuntimeError((DOWN, TILE_DOWN, TILE_CUT)[tile[0] % 3]) if n <= 2 else None


def test_prefetch_recovers():
    tiles, kept = ROW[:6], cached(ROW[:2])
    new = tiles[2:]
    stub = Stub(twice_then_points)
    returnkit.prefetch([box(tiles)])
    check("prefetch: each new tile takes three tries", all(stub.attempts[t] == 3 for t in new))
    check("prefetch: a cached tile is never fetched", not any(stub.attempts[t] for t in kept))
    check("prefetch: the cached tiles keep their bytes", same(kept))
    check("prefetch: every tile written and no temp file left", on_disk() == names(tiles))
    check("prefetch: two waits a tile", len(waits) == 2 * len(new))
    check("prefetch: the new tiles read back", len(returnkit.returns_in(*box(new))["x"]) == 4 * len(new))


def test_load_recovers():
    (i, j) = ROW[0]
    stub = Stub(twice_then_points)
    r = returnkit._load(i, j)
    check("_load: three tries", stub.attempts[ROW[0]] == 3)
    check("_load: the tile's points come back", r["x"].tolist() == [i * returnkit.TILE + n for n in (1, 2, 3, 4)])
    check("_load: the tile written and no temp file left", on_disk() == names([ROW[0]]))


def test_always_fails():
    # Serially, for the waits: one tile, one set of them. 25% either way of 2, 4, 8 and 16 s.
    (i, j) = ROW[3]
    stub = Stub(lambda tile, n: RuntimeError(TILE_DOWN))
    e = raised(lambda: returnkit._load(i, j))
    check("gives up after the stated tries", stub.attempts[ROW[3]] == returnkit.TRIES == 5)
    check("the waits are about 2, 4, 8 and 16 s", len(waits) == 4 and all(0.75 * w <= got <= 1.25 * w for w, got in zip((2, 4, 8, 16), waits)))
    check("the waits have jitter", waits != [2, 4, 8, 16])
    for says in (f"{i}_{j}", "5 tries", TILE_DOWN, "re-run", "s3-us-west-2.amazonaws.com is allowed"):
        check(f"the last error says {says}", isinstance(e, RuntimeError) and says in str(e))
    check("a failed tile leaves no tile and no temp file", not returnkit.CACHE.exists() or on_disk() == [])

    # Through prefetch, one tile failing among others: what got fetched stays and a re-run fetches only the rest.
    tiles, kept = ROW[:6], cached(ROW[:2])
    stub = Stub(lambda tile, n: RuntimeError(DOWN) if tile == ROW[3] else None)
    e = raised(lambda: returnkit.prefetch([box(tiles)]))
    check("prefetch stops, naming the tile", isinstance(e, RuntimeError) and f"{ROW[3][0]}_{ROW[3][1]}" in str(e))
    check("the failed tile took all its tries", stub.attempts[ROW[3]] == 5)
    check("the cached tiles stay", same(kept))
    check("no tile or temp file for the failed one", names([ROW[3]])[0] not in on_disk() and not [n for n in on_disk() if "tmp" in n])
    written = {t: returnkit._tile_path(*t).read_bytes() for t in tiles if returnkit._tile_path(*t).exists()}
    stub = Stub()
    returnkit.prefetch([box(tiles)])
    check("a second prefetch fetches only what's missing", set(stub.attempts) == set(tiles) - set(written))
    check("a second prefetch finishes the tiles", on_disk() == names(tiles))
    check("a second prefetch leaves the others' bytes", same(written))


def test_other_errors():
    for e in (RuntimeError(OTHER), ValueError("no such thing")):
        waits.clear()
        stub = Stub(lambda tile, n, e=e: e)
        got = raised(lambda: returnkit._load(*ROW[0]))
        check(f"_load raises {e!r} as it was", got is e)
        check(f"_load: {e!r} on the first try", stub.attempts[ROW[0]] == 1 and not waits)
        stub = Stub(lambda tile, n, e=e: e)
        check(f"prefetch raises {e!r} as it was", raised(lambda: returnkit.prefetch([box(ROW[:1])])) is e)
        check(f"prefetch: {e!r} on the first try", stub.attempts[ROW[0]] == 1 and not waits)


def test_outage_stops_the_queue():
    """Waiting out five tries on every queued tile would hold a long outage's error back for hours: 1,151 tiles at 30 s
    on four threads is 2.4 hours. The other tiles wait until the failure has reached the pool, so load can't move this."""
    reached = threading.Event()
    shutdown = returnkit.ThreadPoolExecutor.shutdown

    def fail(tile, n):
        if tile == ROW[0]:
            return RuntimeError(DOWN)
        reached.wait(10)
        return None

    def shutting_down(pool, *args, **kwargs):
        reached.set()
        shutdown(pool, *args, **kwargs)

    stub = Stub(fail)
    with mock.patch.object(returnkit.ThreadPoolExecutor, "shutdown", shutting_down):
        e = raised(lambda: returnkit.prefetch([box(ROW)], workers=2))
    check("the first failure raises", isinstance(e, RuntimeError) and f"{ROW[0][0]}_{ROW[0][1]}" in str(e))
    check(f"the queue stops: {len(stub.attempts)} of {len(ROW)} tiles tried", len(stub.attempts) <= 3)


# ------------------------------------------------- APART: processes of their own, which outlast PDAL's crash ----

# A stand-in for _child's process. "one": writes its first tile and dies as abort() does on Windows, exit 3. "none":
# dies writing nothing. "raise": raises as _read does after its last try, so Python exits 1.
CHILD = """import os, pathlib, sys
mode, cache, tiles = sys.argv[1], pathlib.Path(sys.argv[2]), sys.argv[3:]
if mode == "raise":
    raise RuntimeError(f"tile {tiles[0].replace(',', '_')}: reading the lidar failed after 5 tries")
if mode == "one":
    cache.mkdir(parents=True, exist_ok=True)
    (cache / (tiles[0].replace(",", "_") + ".npz")).write_bytes(b"one")
os._exit(3)
"""


def apart(mode, call):
    """call() with APART on and _child's process the stand-in's: what it raised, and the batches it was given."""
    given = []

    def child(todo):
        given.append(list(todo))
        return [sys.executable, "-I", "-c", CHILD, mode, str(returnkit.CACHE), *(f"{i},{j}" for i, j in todo)]

    with mock.patch.object(returnkit, "APART", True), mock.patch.object(returnkit, "_child", child):
        return raised(call), given


def test_apart():
    tiles, kept = ROW[:6], cached(ROW[:2])
    new = tiles[2:]
    e, given = apart("one", lambda: returnkit.prefetch([box(tiles)]))
    check(f"apart: a process that dies goes round again with what it didn't write, got {e!r}", e is None)
    check("apart: one batch, then what was left of it", given == [new[k:] for k in range(len(new))])
    check("apart: every tile written, the cached ones untouched", on_disk() == names(tiles) and same(kept))
    check("apart: a second written tile resets the wait", waits == [1, 1, 1])

    waits.clear()
    e, given = apart("none", lambda: returnkit.prefetch([box(ROW[:9])]))
    check("apart: a process that dies writing nothing gives up after the stated tries",
          len(given) == returnkit.CRASHES == 6 and all(g == ROW[6:9] for g in given))
    check("apart: the waits double from 2 s", waits == [2, 4, 8, 16, 32])
    for says in ("6 processes", "none of 3 tiles", "exit 3", "re-run"):
        check(f"apart: the last error says {says}", isinstance(e, RuntimeError) and says in str(e))

    waits.clear()
    e, given = apart("raise", lambda: returnkit._load(*ROW[9]))
    check("apart: _load fetches a missing tile in a process too", given == [[ROW[9]]])
    check("apart: a Python error stops at once, as in one process", len(given) == 1 and not waits)
    check(f"apart: the error says what the process said, got {e!r}",
          isinstance(e, RuntimeError) and f"tile {ROW[9][0]}_{ROW[9][1]}: reading the lidar failed after 5 tries" in str(e))

    e, given = apart("none", lambda: returnkit._load(*ROW[0]))
    check(f"apart: a cached tile starts no process, got {e!r}", e is None and not given)

    # _child's own process, under -I, finds returnkit and reads the CACHE it was given. FAR, a tile far from the flight,
    # is only in this one, and every proxy points at a port nothing listens on: one that looked in data/raw would try
    # to fetch FAR, fail its five reads and exit 1, so this is quick only when it passes.
    far = (1, 1)
    returnkit._tile_path(*far).write_bytes(b"far")
    kept[far] = b"far"
    dead = {k: "http://127.0.0.1:9" for k in ("http_proxy", "https_proxy", "HTTP_PROXY", "HTTPS_PROXY")}
    env = {k: v for k, v in os.environ.items() if k.lower() != "no_proxy"} | dead
    r = subprocess.run(returnkit._child([far, *ROW[:2]]), capture_output=True, encoding="utf-8", errors="replace",
                       env=env, timeout=300)
    check(f"apart: _child's process finds its tiles in the CACHE it was given, got exit {r.returncode}: "
          f"{r.stderr.strip()[-300:]}", r.returncode == 0)
    check("apart: _child's process leaves the cached tiles' bytes", same(kept) and on_disk() == names(tiles + [far]))


# ---------------------------------------------------------------------- PDAL's own words ----

EPT = {"bounds": [0, 0, 0, 100, 100, 100], "boundsConforming": [0, 0, 0, 100, 100, 100], "dataType": "laszip",
       "hierarchyType": "json", "points": 10, "span": 128, "version": "1.0.0",
       "schema": [{"name": n, "type": "signed", "size": 4, "scale": 0.01, "offset": 0} for n in "XYZ"],
       "srs": {"authority": "EPSG", "horizontal": "3857"}}


class Server(http.server.BaseHTTPRequestHandler):
    """A little EPT with no data tile: "gone" names the path to answer 404, "cut" sends a tile's first 100 bytes of
    the 100,000 it promised and hangs up, "bad_srs" serves an ept.json PDAL refuses. A 5xx would work too, but arbiter
    retries one for 255 s (README, Street spots) before PDAL says the same words."""
    mode, reads = None, None

    def log_message(self, *a):
        pass

    def answer(self, body):
        path = self.path.split("?")[0]
        Server.reads[path] += 1
        if Server.mode == "gone:" + path or (path.endswith(".laz") and Server.mode == "gone:tile"):
            self.send_response(404)
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        d = b"x" * 100
        if path.endswith("ept.json"):
            d = json.dumps({**EPT, "srs": {"wkt": ""}} if Server.mode == "bad_srs" else EPT).encode()
        elif "ept-hierarchy" in path:
            d = json.dumps({"0-0-0-0": 10}).encode()
        self.send_response(200)
        self.send_header("Content-Length", "100000" if path.endswith(".laz") else str(len(d)))
        self.end_headers()
        if body:
            self.wfile.write(d)

    def do_GET(self):
        self.answer(True)

    def do_HEAD(self):
        self.answer(False)


class Threads(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True


def test_pdal_says_so():
    sys.modules.pop("pdal", None)
    os.environ["no_proxy"] = os.environ["NO_PROXY"] = "127.0.0.1"
    srv = Threads(("127.0.0.1", 0), Server)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    url = f"http://127.0.0.1:{srv.server_port}/ept.json"
    spec = json.dumps([{"type": "readers.ept", "filename": url}])
    cases = (("gone:/ept.json", "Could not read from"), ("gone:/ept-hierarchy/0-0-0-0.json", "Could not read from"),
             ("gone:tile", "Error reading tile 0-0-0-0: Could not read from"), ("cut", "Error reading tile 0-0-0-0: "))
    for mode, says in cases:
        Server.mode, Server.reads = mode, Counter()
        waits.clear()
        e = raised(lambda: returnkit._read(1, 2, spec))
        check(f"PDAL, {mode}: says \"{says}\", got {e}", says in str(e))
        check(f"PDAL, {mode}: retried", "after 5 tries" in str(e) and len(waits) == 4)
    Server.mode, Server.reads = "bad_srs", Counter()
    waits.clear()
    e = raised(lambda: returnkit._read(1, 2, spec))
    check(f"PDAL, a refused ept.json raises at once, got {e}", e is not None and not waits and Server.reads["/ept.json"] == 1)
    srv.shutdown()
    srv.server_close()


def main():
    t0 = time.time()
    with mock.patch.object(returnkit.time, "sleep", waits.append):
        for test in (test_prefetch_recovers, test_load_recovers, test_always_fails, test_other_errors, test_outage_stops_the_queue,
                     test_apart):
            waits.clear()
            with tempfile.TemporaryDirectory() as d:
                returnkit.CACHE = pathlib.Path(d) / "ept_tiles"
                test()
        stand_in = time.time() - t0
        t0 = time.time()
        test_pdal_says_so()
    if failures:
        print("returnkit: FAIL\n" + "\n".join(failures), file=sys.stderr)
        sys.exit(1)
    # PDAL's complaints about its plugins, at import, end with no newline.
    print(f"\nreturnkit: PASS, stand-in {stand_in:.2f} s, PDAL's wording {time.time() - t0:.2f} s", flush=True)


if __name__ == "__main__":
    main()
