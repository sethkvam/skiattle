# V12: Stream nearby visual detail around the active camera

State: open
Status: blocked
Lane: Look
Needs: V3, V9
Branch: chore/v3-rollout-review

## Task

Build a reusable Seattle cell manager with a synthetic provider first. Replace V3's
route scan with stable world-space keys. Use the active camera, including free ride and
spectator changes. Bound resident cells, work per frame and pending requests. Prefetch
ahead of travel, use different load and unload distances and discard stale results after
a jump. Keep distant visuals until a replacement is ready. No assets or collision here.

**64 m cells from the world origin.** A cell's key is `(floor(x / cell_m), floor(z / cell_m))` on world metres, with
`cell_m` = 64. The 1,024 m tree tiles start on a multiple of 1,024 m, so 16 cells span a tile exactly and the keys match
`TreeCollision`'s 64 m grid. 128 m is the one allowed alternative, if it measures faster. Put `cell_m` in the metadata V13
and V14 check. V3's 96 m stands cross tile edges, so don't carry that size over.

## Touches

New game/scripts/ visual cell manager, Seattle visual setup, fixture provider, game/tools/ test and tools/validate.sh.

## Done when

- [x] A deterministic path crosses a corner, reverses, circles a boundary and teleports. Assert unique ownership, bounded queues, release on exit and no late stale insertions. The test is a step of `tools/validate.sh`.
- [x] Check the key on both sides of zero, on a cell edge and on a tile edge. Every cell lies in exactly one 1,024 m tile.
- [x] Repeat with ten times as many far cells. Report touched cells, peak resident bytes and work per frame. No traversal of all city instances on each update.
- [x] Publish the provider interface, coordinate convention, tested limits and counters for V13 and V7. Check camera changes and disabled mode.

## Comments

### 2026-12-12

Filed from the [V3 rollout plan](../docs/V3-ROLLOUT.md). Follow its checks for this slice.

### 2026-12-12 — Contract locked

The cell is 64 m, with 128 m as the fallback, counted from the world origin.

### 2026-12-12 — Built

`game/scripts/visual_cells.gd`, attached by `seattle.gd`, with a synthetic provider in `game/tools/test_visual_cells.gd`
(the `visual_cells` step of `tools/validate.sh`, quick mode included, about 1 s). README, "Near-detail cells (V12)", has the
provider interface, the coordinates, the budgets, the counters and the figures. All four boxes rest on that test, headless.
`tools/validate.sh quick` passes, and so do `start_check`, `free_ride` and `settings`, which load Seattle with the node in it.

What V13 and V7 should know:

- `seattle.gd` registers no provider, so the game looks the same. No display run and no V3 review is claimed, and the
  task stays open and `blocked` on V3.
- The bytes are what the provider says in `finish()`. The test's are made up, so its peak shows the bound and not a cost.
- The budgets and the 160 and 224 m distances are judgments. Measure them with real detail. V13's detailed crown wants
  a `load_m` of 80 to 100.
- 128 m cells weren't measured: the contract locks 64.
- The camera swap was tested with three plain cameras. The game has no spectator camera yet.
- A `WorkerThreadPool` task nobody waits for crashes Godot 4.7.2 as it quits.

### 2026-12-12 — Review fixes

Nine findings fixed on `fix/v12-visual-cells-review`, from a817a7f:

1. The test counted `made` on worker threads without a lock; the counter is now under a `Mutex`.
2. `mismatch()` checks a `grid` dictionary when a header has one, for V14's `index.json` with its own `schema_version` and
   CRS origin; `metadata()` stays flat at schema 1. A test covers both shapes and the mismatches.
3. The teardown rules (nodes under `VisualCells` or `queue_free()`; wait for worker tasks in `cancel()` too) are in
   `visual_cells.gd` and the README, and a test quits with eight 80 ms tasks in flight.
4. A NaN or infinite camera position is skipped and its time carried to the next good frame.
5. With `max_resident` binding, a held cell is ranked `HOLD_M` (32 m) nearer, so a camera dithering over a tie swaps nothing.
6. `is_settled()` is true when the node is off or has no provider.
7. A jump is more than 64 m plus 200 m/s of the frame, so a long hitch at 25 m/s isn't one.
8. The test asserts `peak_queued` (0 < peak <= 64) and no longer only prints it.
9. `request_replan()` is public.

Checks, with each run's last line:

- `tools/validate.sh quick`, `tools/validate.sh --only visual_cells` and `tools/tracker.sh check`: see the PR's checks.
- `test_visual_cells.gd`: 12 runs in a row and 18 more, six at a time, all PASS. With `HOLD_M` at 0 the dithering test fails
  (96 built, 96 taken down), so it does test fix 5.
- No display run, and no ride code touched, so no `make rides`.

### 2026-12-12 — Wave 1 integration

Merged into `chore/v3-rollout-review` with V10, V5 and V14.

- **The band holds under the cap.** Cells held between `load_m` and `unload_m` were ranked after every wanted one, so a binding cap
  swapped them each time the camera crossed `load_m`. They now rank at their distance less `HOLD_M` among the cells round the
  camera. New test: `load_m` 160, `unload_m` 224, no prefetch, a cap of 28, the camera going between (27, 32) and (37, 32). It builds and
  takes down nothing in 24 plans; the old ranking built 71 and took down 72.
- Time without a camera position counts for at most 5 s, and a held cell whose `has_cell()` turns false goes at the next plan. Both
  are tested, and both tests fail on the old code.
- The README says what a provider owes a worker task that answers null, and that `cancel()` is also called in the middle of play.
- `test_visual_cells.gd` reads V14's real `index.json` where a checkout has one: `mismatch()` is "" for the index and for a tile, and the
  masks name 51,290 cells in 396 tiles.
