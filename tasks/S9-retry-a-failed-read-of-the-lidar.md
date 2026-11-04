# S9: Retry a failed read of the lidar tiles

State: open
Status: ready-for-agent
Lane: City map
Needs: -
Branch: night/S9-retry-a-failed-read-of-the-lidar

## Task

One failed read stops the street spot finder. On 2026-11-03 the main checkout's rebuild stopped in `56_street_spots.py` at about 700 of 1,151 tiles, with `RuntimeError: readers.ept: Could not read from ...`, and the host answered fine seconds later (the parent agent's report of that run; its log isn't quoted here). #68's review predicted it: "a network error mid-fetch raises inside the rule and the finder dies, but tiles are written atomically so a re-run resumes."

What `pipeline/returnkit.py` does on `main` at `470f743`, by reading:

- `_fetch` builds a new PDAL pipeline for each tile, so each one reads `ept.json` again, and `pipe.execute()` raises on any failed read. Nothing catches it.
- `prefetch` runs `_fetch` on four threads through `ex.map`, and the first failure raises out of it.
- `_load` calls `_fetch` directly for a tile that isn't on disk, one at a time, inside the rules.

**Add the retries in `_fetch`, not only `prefetch`,** so that both ways in are covered, along with `57_verify_street_spots.py`, which reads through the same code. Each attempt builds a new pipeline. Back off with some jitter, as four threads meet the same outage together: this task suggests 5 tries at about 2, 4, 8 and 16 s, 30 s in all, as the outage seen was seconds long. Say what you chose. Retry only a read failure, by its message, and check PDAL's wording for a failed read of a data tile as well as of `ept.json`. Any other error raises at once. After the last try, raise naming the tile and the tries, and that a re-run resumes from the cache. A host the sandbox denies probably reads the same way (inferred, not tried), so that message should also name `s3-us-west-2.amazonaws.com`, as `AGENTS.md` does.

Cached tiles are safe today, as `tmp.replace(f)` writes each one whole. The retries must keep that: a failed try leaves no tile and no temp file.

**The serial fetches, if small.** #68's review (finding 6) names `gaps()`, `wallrides()` and `banks_to_walls()`, which read through `returnkit.returns_in` with no prefetch, about 485 tiles one at a time by its estimate, against 965 prefetched in 190 s. It calls that a two-line follow-up, and on `main` it's more than that. Their boxes are worked out in `flight_clear` (`56_street_spots.py:1087`), `wall_rise` (`:1158`) and `bank_wall` (`:1336`), deep in each rule's loop and after its cheap tests, so a box is only known once the tests before it have passed. Options: one pass that collects the boxes before the reads, which needs the loops split, or a prefetch over each rule's whole area, which fetches tiles no rule reads. Do it if it stays under about 20 lines and leaves `street_spots.json` byte for byte the same. Otherwise leave it and say why: it only costs time, the whole step took 637 s for 1,151 tiles in #73, and the retries cover the failure.

## Touches

`pipeline/returnkit.py`, a small test beside it (`pipeline/test_returnkit.py`), `pipeline/56_street_spots.py` only for the serial fetches, a line in the README's street spots section. `tools/validate.sh` for one line, if the test goes in the gate. No ride moves if `street_spots.json` doesn't, so no ride review is needed unless it does.

## Done when

- [ ] **A simulated failed read recovers without losing cached tiles.** A test with no network and no data, with `CACHE` pointed at a scratch folder holding two cached tiles and a stand-in for `pdal` that raises `readers.ept: Could not read from ...` twice and then returns points: `prefetch` over those tiles and new ones finishes, each new tile is written, the two cached tiles keep their bytes and are never fetched, and no temp file is left. The wait is stubbed, so it takes under a second.
- [ ] The same test through `_load`, the serial way in, recovers too.
- [ ] A stand-in that always fails raises after the stated tries, naming the tile; the tiles already cached stay, a second `prefetch` fetches only what's missing, and an error of another kind raises on the first try.
- [ ] `56_street_spots.py` on the main checkout's full cache writes `street_spots.json` byte for byte the same. It needs the data and no network.
- [ ] The serial fetches are prefetched and the check above still holds, or the PR says why they stayed.

## Comments

### 2026-11-03

Filed from the main checkout's rebuild today and #68's review. Nobody has re-run a real outage: the check is the stand-in, as a real one can't be called up on demand.
