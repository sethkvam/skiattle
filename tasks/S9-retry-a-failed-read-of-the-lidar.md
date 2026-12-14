# S9: Retry a failed read of the lidar tiles

State: closed
Lane: City map
Needs: -
Branch: night/S9-retry-a-failed-read-of-the-lidar

## Task

One failed read stops the street spot finder. On 2026-11-03 the main checkout's rebuild stopped in `56_street_spots.py` at about 700 of 1,151 tiles, with `RuntimeError: readers.ept: Could not read from ...`, and the host answered fine seconds later (the parent agent's report of that run; its log isn't quoted here). #68's review predicted it: "a network error mid-fetch raises inside the rule and the finder dies, but tiles are written atomically so a re-run resumes."

What `pipeline/returnkit.py` does on `main` at `83b8a53`, by reading:

- `_fetch` builds a new PDAL pipeline for each tile, so each one reads `ept.json` again, and `pipe.execute()` raises on any failed read. Nothing catches it.
- `prefetch` runs `_fetch` on four threads through `ex.map`, and the first failure raises out of it.
- `_load` calls `_fetch` directly for a tile that isn't on disk, one at a time, inside the rules.

**Add the retries in `_fetch`, not only `prefetch`,** so that both ways in are covered, along with `57_verify_street_spots.py`, which reads through the same code. Each attempt builds a new pipeline. Back off with some jitter, as four threads meet the same outage together: this task suggests 5 tries at about 2, 4, 8 and 16 s, 30 s in all, as the outage seen was seconds long. Say what you chose. Retry only a read failure, by its message, and check PDAL's wording for a failed read of a data tile as well as of `ept.json`. Any other error raises at once. After the last try, raise naming the tile and the tries, and that a re-run resumes from the cache. A host the sandbox denies probably reads the same way (inferred, not tried), so that message should also name `s3-us-west-2.amazonaws.com`, as `AGENTS.md` does.

Cached tiles are safe today, as `tmp.replace(f)` writes each one whole. The retries must keep that: a failed try leaves no tile and no temp file.

**The serial fetches, if small.** #68's review (finding 6) names `gaps()`, `wallrides()` and `banks_to_walls()`, which read through `returnkit.returns_in` with no prefetch, about 485 tiles one at a time by its estimate, against 965 prefetched in 190 s. It calls that a two-line follow-up, and on `main` it's more than that. Their boxes are worked out in `flight_clear` (`56_street_spots.py:1087`), `wall_rise` (`:1158`) and `bank_wall` (`:1336`), deep in each rule's loop and after its cheap tests, so a box is only known once the tests before it have passed. Options: one pass that collects the boxes before the reads, which needs the loops split, or a prefetch over each rule's whole area, which fetches tiles no rule reads. Do it if it stays under about 20 lines and leaves `street_spots.json` byte for byte the same. Otherwise leave it and say why: it only costs time, the whole step took 637 s for 1,151 tiles in #73, and the retries cover the failure.

## Touches

`pipeline/returnkit.py`, a small test beside it (`pipeline/test_returnkit.py`), `pipeline/56_street_spots.py` only for the serial fetches, a line in the README's street spots section. `tools/validate.sh` for one line, if the test goes in the gate. No ride moves if `street_spots.json` doesn't, so no ride review is needed unless it does.

## Done when

- [x] **A simulated failed read recovers without losing cached tiles.** A test with no network and no data, with `CACHE` pointed at a scratch folder holding two cached tiles and a stand-in for `pdal` that raises `readers.ept: Could not read from ...` twice and then returns points: `prefetch` over those tiles and new ones finishes, each new tile is written, the two cached tiles keep their bytes and are never fetched, and no temp file is left. The wait is stubbed, so it takes under a second.
- [x] The same test through `_load`, the serial way in, recovers too.
- [x] A stand-in that always fails raises after the stated tries, naming the tile; the tiles already cached stay, a second `prefetch` fetches only what's missing, and an error of another kind raises on the first try.
- [x] `56_street_spots.py` on the main checkout's full cache writes `street_spots.json` byte for byte the same. It needs the data and no network.
- [x] The serial fetches are prefetched and the check above still holds, or the PR says why they stayed.

## Comments

### 2026-11-03

Filed from the main checkout's rebuild today and #68's review. Nobody has re-run a real outage: the check is the stand-in, as a real one can't be called up on demand.

### 2026-11-03: closed

`6121b1e` adds the retries in `_read`, under `_fetch`, and `pipeline/test_returnkit.py`, the gate's `returnkit` step. `7d058cd` adds the README's paragraph.

**What I chose.** 5 tries, waits of about 2, 4, 8 and 16 s, 30 s in all, each 25% either way, as this task suggested. A wrong message raises at once.

**PDAL's wording**, from PDAL 2.10.2 against a server on loopback, one read at a time. `ept.json` or a hierarchy page: `readers.ept: Could not read from '...'.` for a 404, a dropped connection, a refused one or a 5xx. A data tile: `readers.ept: Error reading tile 0-0-0-0: Could not read from '...'.` A body cut off inside a tile's first bytes: `readers.ept: Error reading tile 0-0-0-0: readers.las: Couldn't read LAS header. File size insufficient.`, or `Invalid VLR offset`, because arbiter passes a short file on. So the match is `Could not read from` or `Error reading tile`. A proxy answering `CONNECT` with 403, a stand-in for the sandbox's denial, reads the first way at once. This session had the real host allowed, so the sandbox's own denial of it wasn't tried; `https://no-such-host.invalid/ept.json` through the sandbox's proxy read the same way at once.

**Found on the way, and left.** Both are in the README's known limits.

- A body cut off past the LAZ header hangs `pipe.execute()` with the CPU idle: at 30% and 95% of a 2,000-point tile for the 20 s I held them, at 60% for 300 s with 0.47 s of user time. It raises nothing, so no retry sees it. A timeout on a read would be a task of its own: Python can't kill a thread inside PDAL, so it needs a subprocess or a thread left behind.
- Arbiter retries a 5xx itself, 9 requests over 255 s. A host answering 503 for good stops the step after about 22 min at `ept.json` (5 x 255 s + 30 s), and 40 min or more at a data tile, which hadn't come back from one read in 500 s.

**The queue.** `ex.map` cancels what's queued when a result raises (CPython's `result_iterator`), so a long outage stops after the tiles in flight rather than waiting out 30 s on each of 1,151 tiles, 2.4 hours on four threads. The code didn't need changing, and the test holds that: with every future submitted and waited on instead, 12 of 12 tiles are tried.

**The serial fetches stayed.** On the current plazas the prefetch covers 1,151 tiles, and `gaps()`, `wallrides()` and `banks_to_walls()` read 47, 7 and 13 outside it, 67 in all, rather than the 485 #68's review estimated. At `prefetch`'s 5 tiles a second over four threads, that's about 54 s one at a time against 13 s, so about 40 s saved on an empty cache and nothing on a full one. Collecting the boxes means splitting three loops. A prefetch over each rule's whole area is a box of up to 240,000 tiles (`XMIN` to `XMAX`, `YMIN` to `YMAX` at 50 m). Running the rules twice with the reads stubbed would probably fit in about 20 lines, though I did not write it, and it adds their 97 s of tests to every rebuild to save that 40 s on the first.

**Checks.**

- `test_returnkit.py`: the stand-in's part in 0.09 s, PDAL's wording in about 1 s. Broken twelve ways on a copy (no retries, retrying everything, each half of the wording, one pipeline for all tries, no jitter, no doubling, the tile or the host gone from the error, the queue running on, a temp file before the read, refetching a cached tile), it fails on all twelve.
- `56_street_spots.py` on a clone of the main checkout's 1,288 tiles, with the proxy set to a port nothing listens on: 297 s at a load of about 7, `street_spots.json` the same bytes as the main checkout's (`5816c4e`), the tile cache's hash the same before and after.
- `57_verify_street_spots.py` the same way, 18 s, exit 0.
- `tools/validate.sh` at `a6e5ed1`, merged with `main` at `7c3613c`: `validate: ok (all)` in 2,167 s, at a load of 5 to 27, with the ski areas at 45/45, 75/75 and 139/139 on both profiles.
- No real outage has been re-run, as this task's first comment says.
