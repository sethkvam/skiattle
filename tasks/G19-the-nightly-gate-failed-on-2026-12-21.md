# G19: The nightly gate failed on 2026-12-21

State: open
Status: ready-for-agent
Lane: Tools
Needs: -
Branch: -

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

Nothing, if the whole gate passes when run again. Otherwise whatever makes `net` pass on `main`: `game/tools/test_net.gd`
or `game/scripts/net.gd`.

## Done when

- [ ] `tools/validate.sh` passes on `main`.

## Comments

- 2026-12-21: filed by the nightly gate (`night/gate-2026-12-21`) for its run on `2ef6437`, which started at 22:41 local.
