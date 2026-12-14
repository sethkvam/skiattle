# V9: Make both V3 descents repeatable from a fresh checkout

State: closed
Lane: Look
Needs: -
Branch: feat/v3-compare-descent-tool

## Task

Turn the README's V3 commands into a local comparison runner. Reuse game/v3/descent.gd,
its scratch saves and V3_FRAMES. Keep the launcher and shipped game unchanged. Run stage 0
and stage 5 at High on James Street and Interlaken (carve on both sides). Accept a light,
output directory and Godot path. Separate real-time timing from fixed 30 fps recording.
Summarise adapter, commit, settings, load, memory, median, p95, worst segment and route
samples. Support comparing saved logs without a GPU. Leave raw files outside git.
A complete log has six `V3 tick=` lines, at 600 to 3600, in timed and recorded runs alike.

## Touches

New tools/v3_compare.py and tools/test_v3_compare.py (run by tools/test_tools.sh), and the README reproduction section.

## Done when

- [x] A fixture pair passes and mismatched route, missing segment, script error, timeout and truncated recording fail with a reason. Never overwrite an earlier pass.
- [x] From linked data, one command produces a report and paired capture paths for both runs. Verify 1,800 frames per movie and compare like-for-like physics samples within one tick. Report drift separately from speed.
- [x] Document a Windows invocation for `your-desktop` (`D:\dev\skiattle`, output on `D:`) and mark unrun hardware explicitly. No owner decision or V3 closure is part of this task.

## Comments

### 2026-12-12

Filed from the [V3 rollout plan](../docs/V3-ROLLOUT.md). Follow its checks for this slice.

### 2026-12-12, implementation

`tools/v3_compare.py` (`run`, `report`, `compare` and `--compare A B`; README, "Repeating both descents (V9)") and
`tools/test_v3_compare.py` (54 tests, 15 s, wired into `tools/test_tools.sh`; the stub Godot and the frame fixtures also run on Windows). `game/v3/descent.gd`, the launcher and the
shipped game are unchanged. Checked headless: the fixture pair, mismatched route, missing segment and checkpoint,
script error, timeout (a stub Godot killed at its limit), non-zero exit, truncated recording (1,799 of 1,800 frames, a
gap, extra frames), empty timing samples, the no-overwrite guard, an offline `compare` with no Godot, and `--production`
against a saved baseline.

After review: a script error is reported before a timeout (`killed after N s`); a non-finite checkpoint says so; the
frame width and height are read from `0000.jpg` and must equal `--resolution` (Windowed Godot clamps 1920 x 1080 to
1920 x 1032 on a 1080p monitor, so the Windows invocation sets `SKIATTLE_WINDOW=fullscreen`, which `pass.json` records);
the run saves its verified `frame_count` and `frame_size` so `report` and `compare` work from logs alone; the process
tree is stopped on a timeout and on Ctrl-C (`taskkill /T /F` on Windows); an inherited `SKIATTLE_LIGHT` is dropped;
recorded pairs print their DRIFT line; the command line is checked before the pass folder is claimed; position drift
prints to 0.01 m. The Windows commands remain unrun.

The second box stays open: its words ask for one command from linked data on a real renderer, and no display ran
here (a Godot window can't open inside the agent's sandbox). The command line, the run order, the env vars (`V3_FRAMES`
only on recordings, `SKIATTLE_PRESET`, `SKIATTLE_LIGHT`) and the 1,800-frame, six-checkpoint and 1-tick checks are
tested against a stub that prints what `descent.gd` prints; the real log format is read from its source. For a person
with a display, from the checkout root after `tools/link_main_data.sh`:

```sh
python3 -I tools/v3_compare.py --out "$TMPDIR/v3/baseline"        # about 8 runs: 4 timing, 4 recordings; open report.md
python3 -I tools/v3_compare.py --production --only-timing --out "$TMPDIR/v3/prod-baseline"
```

Look at: every run `ok`, `1,800` frames in each recording, drift under 1 m in each stage 5 against stage 0 and each
timed against its recorded twin, and the adapter line. The Windows hardware (`your-desktop`, `D:\dev\skiattle`) is
unrun; its invocation is in the README and keeps output on `D:`. No V3 closure, owner decision or measurement is
claimed here. Not decided and left to the first live pass: the 1 m drift limit and the 300 s and 900 s timeouts are
this tool's own choices, to be tuned once a real pass exists.

### 2026-12-14 — Closed after live Windows pass on `your-desktop`

Ran `SKIATTLE_WINDOW=fullscreen python3 -I tools/v3_compare.py --production --out D:/tmp/v3_compare_prod_20261214_0953` on
`your-desktop` (`D:\dev\skiattle`, commit `54dc139`, RTX 4070 SUPER, Ryzen 7 5800X3D, Windows 11, Godot 4.7-stable Vulkan
Forward+, `.tools/windows.env` sourced, nothing written to `C:`). Exit 0 in 372.1 s:

- `james-s0`: load 19,076 ms, median 2.747 ms, p95 3.931 ms, worst 10 s p95 4.051 ms, static 2,845.4 MB, video 3,646.6 MB, 1,800 frames (`1920 × 1080`), 0.00 m drift.
- `interlaken-s0`: load 18,874 ms, median 3.124 ms, p95 4.427 ms, worst 10 s p95 4.526 ms, static 2,842.7 MB, video 3,645.7 MB, 1,800 frames (`1920 × 1080`), 0.00 m drift.

All three **Done when** boxes are verified; closing V9.
