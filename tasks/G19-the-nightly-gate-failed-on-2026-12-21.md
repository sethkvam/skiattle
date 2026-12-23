# G19: The nightly gate failed on 2026-12-21

State: open
Status: ready-for-human
Lane: Tools
Needs: -
Branch: fix/G19-net-gate-flake

## Task

The nightly gate on `main` at `2ef6437` (Merge pull request #10 from sethkvam/feat/in-game-chat-feedback) failed on
2026-12-21. `RIDE_JOBS=4 tools/validate.sh --keep-going` ran all 70 steps and ended
`validate: FAILED: net, in 3354 s, load 4.60`. `net` is the one step that failed.

The worktree linked its data from the main checkout (`tools/link_main_data.sh`: 224 already present, 0 missing; baker 45,
stevens 75 and crystal 139 courses, each at its baseline; `scenes: ok`).

The failed step, with the last lines of its log:

- `net` (`game/tools/test_net.gd`, 900 s limit): exit 1 after 262.2 s, with no `SCRIPT ERROR`. In heat 1, four of the six
  pairs drew another rider more than 0.5 m (`DRAW_LIMIT_M`) from where it was 100 ms before. Heat 2 passed all six
  pairs, 0.154 m at worst, and every other check passed. The four failures and both heats' summaries:

  ```
  heat 1: all three to the line
    FAIL Ana draws Ben within 0.5 m of where it was 100 ms before: 6993 frames, median 0.028 m, 99th 0.132 m, worst 0.736 m
    FAIL Ben draws Ana within 0.5 m of where it was 100 ms before: 7000 frames, median 0.015 m, 99th 0.146 m, worst 0.883 m
    FAIL Ben draws Cy within 0.5 m of where it was 100 ms before: 6994 frames, median 0.021 m, 99th 0.220 m, worst 0.768 m
    FAIL Cy draws Ben within 0.5 m of where it was 100 ms before: 6993 frames, median 0.065 m, 99th 0.215 m, worst 0.815 m
      heat 1, all pairs: 41974 frames, median 0.024 m, 99th 0.199 m, worst 0.883 m; a frame run behind its beat at worst: Ana 82 ms, Ben 118 ms, Cy 97 ms
  heat 2: Cy quits 30 s in
      heat 2, all pairs: 21194 frames, median 0.022 m, 99th 0.090 m, worst 0.154 m; a frame run behind its beat at worst: Ana 87 ms, Ben 75 ms, Cy 75 ms
  net: FAIL in 262.2s
  ```

What the numbers say so far; nobody has looked for the cause:

- All four failed pairs have Ben in them, as the one drawing or the one drawn. The two pairs without Ben passed, at 0.174 m
  and 0.268 m at worst.
- No state was lost, and the 99th percentile (0.199 m) is near the README's gate run (0.190 m), whose worst was 0.281 m.
- That gate run had frames up to 18 ms behind their beats. This one had 82 to 118 ms in heat 1, and 75 to 87 ms in
  heat 2, which passed.
- The machine was busy: the load was 21.64 when `events`, the step before, ended and 18.71 when `net` did. The step
  runs in real time. Whether the load caused the failure is untested, and the step hasn't been run again.

The merges into `main` in the 24 hours before the run:

- `2ef6437` Merge pull request #10 from sethkvam/feat/in-game-chat-feedback (G18). It adds `game/scripts/dev_chat.gd`, its
  test and its gate step. It doesn't touch `test_net.gd` or `net.gd`, but its line in `game/project.godot` makes
  `DevChat` an autoload, so the node is in each of the `net` step's processes too. Whether it matters here is untested.

## Touches

`game/scripts/net.gd`, `game/tools/test_net.gd` and the README's Multiplayer section.

## Done when

- [ ] `tools/validate.sh` passes on `main`.

## Comments

- 2026-12-21: filed by the nightly gate (`night/gate-2026-12-21`) for its run on `2ef6437`, which started at 22:41 local.
- 2026-12-22: found and fixed on `fix/G19-net-gate-flake`. The fault was in the game: `net.gd` drew the other riders in
  the wrong place around any stall of a player's machine of 100 ms or so, and the gate's load stalled Ben's.
  - **What went wrong.** States leave every 50 ms and figures are drawn 100 ms behind, so a stall soon leaves the
    others with nothing new to draw towards. The figure then stood on its last snapshot, which the README gave as a
    known limit. The stalled machine's own frames, catching up, drew the others from the states read before the stall,
    because Godot reads the network after a process frame's physics. And past 8 frames (133 ms) Godot drops the rest of
    the time, which the others followed at only 2 ms a second.
  - **It fits the gate's numbers.** All four failures have Ben in them, and Ben ran up to 118 ms late. On an idle
    machine, in a copy of the test without the map, stopping Ben for 120 ms eight times at 14–17 m/s failed the same
    four pairs in one run (0.549 to 0.893 m) and two of them in another (1.178 and 1.269 m), and never the pairs
    without Ben. The new `net.gd` stayed within 0.215 m through the same stops.
  - **`DevChat` isn't part of it.** In these processes it builds no window and polls nothing, and its `_process()`
    costs under 0.5 µs a call.
  - **The fix** (`net.gd`). Past its rider's newest state a figure rides straight on at its last speed for up to
    0.25 s. The network is read before every physics frame. Every time that is sent is on the sender's OS clock since
    its GO, and each physics frame reads off Godot's own count how far the race time is behind that, so dropped time counts
    at once. This changes what is sent, so `VERSION` is 2 and a game from before it can't join one from after.
  - **The test** (`test_net.gd`). `DRAW_LIMIT_M` is still 0.5 m. Heat 1 now stops Ben for 300 ms just after the GO and
    each process for 120 ms at speed, so the old `net.gd` fails on an idle machine too. Three readings that load threw
    off are put right. A frame's due time comes from Godot's own count. Delta smoothing is off: in a headless process
    it ran the race clock up to 233 ms ahead of the wall clock. And time a machine has just dropped doesn't count
    against its figure until its next state, since nothing can tell the others of it sooner. That last one touched 46
    of a heat's 41,000 frames at most, up to 0.536 m from where the rider was. Without it, one of the three loaded runs
    below would have failed on one frame; none of the old `net.gd`'s failures changed.
  - **Measured** on the Windows desktop (16 threads). The last run of each three is the finished test, end to end. The
    others were recorded before its last change to the judge, and their files judged again by it:

    | `net.gd`, and the machine | Result | Heat 1: worst, 99th percentile, median | Heat 2: the same |
    |---|---|---|---|
    | Before, idle | fail, 6 of 12 pairs over 0.5 m | 1.179, 1.139, 0.275 m | 0.187, 0.163, 0.040 m |
    | After, idle | pass | 0.240, 0.199, 0.039 m | 0.155, 0.117, 0.034 m |
    | After, idle | pass | 0.309, 0.239, 0.041 m | 0.223, 0.190, 0.029 m |
    | After, idle | pass | 0.270, 0.229, 0.051 m | 0.198, 0.139, 0.010 m |
    | Before, 24 busy loops beside it | fail, 12 of 12 pairs over 0.5 m | 5.785, 5.153, 0.669 m | 4.540, 4.049, 0.625 m |
    | After, 24 busy loops beside it | pass | 0.305, 0.124, 0.019 m | 0.175, 0.067, 0.012 m |
    | After, 24 busy loops beside it | pass | 0.299, 0.116, 0.017 m | 0.165, 0.050, 0.012 m |
    | After, 24 busy loops beside it | pass | 0.305, 0.125, 0.018 m | 0.205, 0.054, 0.012 m |

    As it was, the test passed the old `net.gd` on the idle machine (0.348 m at worst) and failed it under the same
    load (2.001 m, nine pairs of twelve). The finish order and frames are the same in every run: Ana 6,611, Cy 6,700,
    Ben 6,889. No log has a `SCRIPT ERROR`.
  - **What still shows.** A machine that stops for more than 133 ms drops time, so its rider stands still while the
    others draw it riding on. At 14–17 m/s, stops of 240 ms put Ben's figure 0.41 m from where Ben was at worst, 270 ms
    0.97 m and 300 ms 1.44 m, until the next state came.
  - **Not run here: the `net` step on the whole map.** Three Seattles don't fit this desktop's 24 GB. They grew the
    page file until `C:` had 0.5 GB left, and the run was stopped. These runs used a copy of the map with the ground
    and buildings within 400 m of the cross, on which each rider rides the same line, 0.000000 m apart.
  - **The other checks here:** `dev_chat` passed in 31 s and seven steps of the quick gate in 161 s. Its `tools` step
    fails on this desktop for reasons `main` shares: `check_copies.py` prints a path with backslashes where
    `test_tools.sh` looks for `/`, and `test_street_sites.py` isn't allowed to make a symlink.
  - **What to look at:** `net` in the next nightly gate on `main` after this merges. If the gate passes, tick the box
    and close this.
