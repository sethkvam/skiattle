"""The part of a remote LAZ flight line over an area, downloaded by HTTP Range requests -> a LAZ file.

usage: lazrange.py crystal      fetch the parts the resort's swath index names (raw/laz_index.json, written
                                by r20_lidar.py) into raw/laz/; resumable; every request -> work/laz_fetch.jsonl

Needs lazrs (conda-forge lazrs-python) to read and write LAZ chunk tables; it doesn't import PDAL, so it
runs in any environment that has lazrs and numpy.

A swath file is one flight line, its points in the order they were flown, compressed in chunks of 50,000
points that each decode on their own; the chunk table at the end of the file gives their sizes. So the
points over a stretch of the line are one run of chunks, and one byte range of the file. The first point
of each chunk is stored uncompressed (LAZ point format 1), so its position costs a 12-byte read: a binary
search over them finds the chunks whose first points lie between y_lo and y_hi (plus one each side, as a
chunk's points run past its first). The part is written as a valid LAZ: the file's own header (the point
count and y bounds set to the part's), its VLRs, the chunks as they came, and a new chunk table. PDAL
reads it like any LAZ.
"""
import http.client
import io
import json
import struct
import sys
import threading
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

import lazrs

sys.path.insert(0, str(Path(__file__).resolve().parent))   # run as `python -I` (it reads downloads), which drops it
from resorts import RESORTS, Resort, keys  # noqa: E402

UA = {"User-Agent": "skiattle-pipeline (lidar for a ski game)"}
CONNECTIONS = 4
LAZ_VLR = ("laszip encoded", 22204)


class Remote:
    """Range reads of one URL. rockyweb answers HTTP 429 ("queuing requirements ... please re-try") to many
    requests, small ones too: wait and ask again, longer each time. Every request goes into the log."""

    def __init__(self, url, log):
        self.url, self.log, self.size = url, log, None

    def get(self, a, b, out=None, wait0=10.0, wait_max=300.0, tries=200):
        """Bytes a..b (inclusive). With `out` (a path), append to it and resume from what it holds."""
        wait = wait0
        for attempt in range(1, tries + 1):
            have = out.stat().st_size if out is not None and out.exists() else 0
            if out is not None and have == b - a + 1:
                return None
            rec = {"utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "file": self.url.rsplit("/", 1)[1],
                   "range": [a + have, b], "attempt": attempt}
            t = time.time()
            req = urllib.request.Request(self.url, headers={**UA, "Range": f"bytes={a + have}-{b}"})
            try:
                with urllib.request.urlopen(req, timeout=180) as res:
                    if res.status != 206:
                        raise RuntimeError(f"{self.url}: HTTP {res.status} to a Range request")
                    self.size = int(res.headers["Content-Range"].split("/")[1])
                    if out is None:
                        data = res.read()
                        rec.update(status=206, bytes=len(data), s=round(time.time() - t, 1))
                        if len(data) == b - a + 1:
                            if b - a > 1 << 16:
                                self.log(rec)
                            return data
                        rec["status"] = f"short: {len(data)} of {b - a + 1}"
                    else:
                        with open(out, "ab") as f:
                            while chunk := res.read(1 << 20):
                                f.write(chunk)
                        got = out.stat().st_size - have
                        rec.update(status=206, bytes=got, s=round(time.time() - t, 1))
                        if have + got == b - a + 1:
                            self.log(rec)
                            return None
                        rec["status"] = f"short: {have + got} of {b - a + 1}"
            except urllib.error.HTTPError as e:
                rec.update(status=e.code, s=round(time.time() - t, 1))
                if e.code not in (408, 429, 500, 502, 503, 504):
                    self.log(rec)
                    raise
            except (OSError, ValueError, http.client.HTTPException) as e:   # resets, timeouts, cut-off replies
                rec.update(status=f"{type(e).__name__}: {e}", s=round(time.time() - t, 1))
            self.log(rec)
            if out is not None and out.exists() and out.stat().st_size > have:
                wait = wait0                       # it was moving: ask again soon
            time.sleep(wait)
            wait = min(wait * 1.5, wait_max)
        raise RuntimeError(f"{self.url}: bytes {a}-{b} not downloaded after {tries} attempts")


def parse_header(b):
    """What the part needs from a LAS 1.2 header and its VLRs (all within `b`)."""
    assert b[:4] == b"LASF", "not a LAS file"
    hsize, = struct.unpack_from("<H", b, 94)
    off_pts, n_vlr = struct.unpack_from("<II", b, 96)
    fmt, reclen = struct.unpack_from("<BH", b, 104)
    points, = struct.unpack_from("<I", b, 107)
    scale = struct.unpack_from("<3d", b, 131)
    offset = struct.unpack_from("<3d", b, 155)
    assert fmt & 0x80 and fmt & 0x3f == 1, f"point format {fmt & 0x3f}, compressed {bool(fmt & 0x80)}: expected LAZ 1"
    p, vlr = hsize, None
    for _ in range(n_vlr):
        user = b[p + 2:p + 18].rstrip(b"\0").decode(errors="replace")
        rec, length = struct.unpack_from("<HH", b, p + 18)
        if (user, rec) == LAZ_VLR:
            vlr = bytes(b[p + 54:p + 54 + length])
        p += 54 + length
    assert vlr is not None, "no laszip VLR"
    return {"off_pts": off_pts, "points": points, "scale": scale, "offset": offset, "laz_vlr": vlr}


def chunk_layout(remote):
    """Header (with its VLRs), what parse_header reads, and (byte start, bytes, points) of every chunk."""
    head = remote.get(0, 65535)
    h = parse_header(head)
    table_at, = struct.unpack_from("<q", head, h["off_pts"])
    table = remote.get(table_at, remote.size - 1)
    vlr = lazrs.LazVlr(h["laz_vlr"])
    chunks = lazrs.read_chunk_table_only(io.BytesIO(table), vlr)   # [(points, bytes)]
    if not vlr.uses_variable_size_chunks():   # the table holds only sizes: every chunk but the last is full
        n = vlr.chunk_size()
        chunks = [(n if i < len(chunks) - 1 else h["points"] - n * (len(chunks) - 1), b)
                  for i, (_, b) in enumerate(chunks)]
    starts, p = [], h["off_pts"] + 8
    for _, nbytes in chunks:
        starts.append(p)
        p += nbytes
    assert p == table_at, f"chunks end at {p}, table at {table_at}"
    return head[:h["off_pts"]], h, [(s, n, c) for s, (c, n) in zip(starts, chunks)]


def first_y(remote, h, start):
    _, y = struct.unpack("<ii", remote.get(start, start + 7))
    return y * h["scale"][1] + h["offset"][1]


def chunk_range(remote, h, chunks, y_lo, y_hi, ys):
    """The chunks whose points can fall between y_lo and y_hi: a search on their first points' y (the line runs
    straight at an even pace, north to south or south to north, so y is close to linear in the chunk number and
    an interpolation search takes a few reads), widened by one chunk each side. `ys` keeps the reads, per line."""
    n = len(chunks)

    def y(k):
        if k not in ys:
            ys[k] = first_y(remote, h, chunks[k][0])
        return ys[k]

    south_first = y(0) < y(n - 1)

    def past(k, v):
        return y(k) > v if south_first else y(k) < v

    def first_past(v):
        """The first chunk k whose first point is past v in flying order (n if none)."""
        if past(0, v):
            return 0
        if not past(n - 1, v):
            return n
        lo, hi = 0, n - 1                    # not past at lo, past at hi
        for step in range(64):
            if hi - lo <= 1:
                return hi
            if step < 8 and y(hi) != y(lo):
                m = lo + int(round((v - y(lo)) / (y(hi) - y(lo)) * (hi - lo)))
                m = min(max(m, lo + 1), hi - 1)
            else:
                m = (lo + hi) // 2
            if past(m, v):
                hi = m
            else:
                lo = m
        return hi

    a, b = (first_past(y_lo), first_past(y_hi)) if south_first else (first_past(y_hi), first_past(y_lo))
    return max(a - 1, 0), min(b, n - 1)


_LINES, _LOCK = {}, threading.Lock()


def line(remote):
    """chunk_layout once per line (its stretches share it), with the line's first-point reads."""
    with _LOCK:
        lk = _LINES.setdefault(remote.url, {"lock": threading.Lock()})["lock"]
    with lk:
        rec = _LINES[remote.url]
        if "chunks" not in rec:
            rec["header"], rec["h"], rec["chunks"] = chunk_layout(remote)
            rec["size"], rec["ys"] = remote.size, {}
        remote.size = rec["size"]
        return rec


def fetch_part(item, url, dest, log):
    """One swath's chunks over [y_lo, y_hi] -> dest (a LAZ). Returns its summary."""
    remote = Remote(url, log)
    ln = line(remote)
    header, h, chunks = ln["header"], ln["h"], ln["chunks"]
    with ln["lock"]:
        a, b = chunk_range(remote, h, chunks, *item["y_range"], ln["ys"])
        probes = len(ln["ys"])
    raw = dest.with_suffix(".chunks.part")
    t = time.time()
    remote.get(chunks[a][0], chunks[b][0] + chunks[b][1] - 1, out=raw)
    s = round(time.time() - t, 1)
    part = [(c[2], c[1]) for c in chunks[a:b + 1]]
    npts = sum(c for c, _ in part)
    hdr = bytearray(header)
    struct.pack_into("<I", hdr, 107, npts)
    struct.pack_into("<5I", hdr, 111, 0, 0, 0, 0, 0)        # by return: not known for the part
    struct.pack_into("<2d", hdr, 195, *item["y_range"][::-1])  # max y, min y: roughly the part's
    tmp = dest.with_suffix(".laz.tmp")
    with open(tmp, "wb") as f:
        f.write(hdr)
        f.write(struct.pack("<q", len(hdr) + 8 + sum(n for _, n in part)))
        with open(raw, "rb") as r:
            while blk := r.read(1 << 24):
                f.write(blk)
        lazrs.write_chunk_table(f, part, lazrs.LazVlr(h["laz_vlr"]))
    tmp.rename(dest)
    raw.unlink()
    return {"name": item["name"], "chunks": [a, b, len(chunks)], "points": npts, "bytes": dest.stat().st_size,
            "of_bytes": remote.size, "probes": probes, "s": s}


def fetch(r):
    """Every part the resort's swath index names, CONNECTIONS at a time."""
    src = r.info["lidar"]
    items = json.loads((r.raw / "laz_index.json").read_text())
    d = r.raw / "laz"
    d.mkdir(exist_ok=True)
    todo = [t for t in items if not (d / f"{t['name']}.laz").exists()]
    lock = threading.Lock()
    logf = open(r.work / "laz_fetch.jsonl", "a")

    def log(rec):
        with lock:
            logf.write(json.dumps(rec) + "\n")
            logf.flush()

    t0 = time.time()
    done = len(items) - len(todo)
    print(f"{r.key}: {len(items)} swath parts, {done} already here, fetching {len(todo)}", flush=True)
    parts = []
    with ThreadPoolExecutor(CONNECTIONS) as ex:
        futs = {ex.submit(fetch_part, t, src["url"] + t["href"], d / f"{t['name']}.laz", log): t for t in todo}
        for f in as_completed(futs):
            p = f.result()
            parts.append(p)
            log({"part": p})
            done += 1
            print(f"  {done}/{len(items)} {p['name']}: chunks {p['chunks'][0]}-{p['chunks'][1]} of {p['chunks'][2]}, "
                  f"{p['points'] / 1e6:.1f} M points, {p['bytes'] / 1e6:.0f} of {p['of_bytes'] / 1e6:.0f} MB in "
                  f"{p['s']:.0f} s; {(time.time() - t0) / 60:.1f} min", flush=True)
    logf.close()
    gb = sum(p.stat().st_size for p in d.glob("*.laz")) / 1e9
    print(f"{r.key}: {gb:.2f} GB in raw/laz/, {(time.time() - t0) / 60:.1f} min", flush=True)


def main():
    for key in keys(sys.argv[1:]):
        if RESORTS[key]["lidar"]["kind"] == "swath":
            fetch(Resort(key))


if __name__ == "__main__":
    main()
