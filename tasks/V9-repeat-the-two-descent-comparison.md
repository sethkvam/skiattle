# V9: Make both V3 descents repeatable from a fresh checkout

State: open
Status: ready-for-agent
Lane: Look
Needs: -
Branch: -

## Task

Turn the README's V3 commands into a local comparison runner. Reuse game/v3/descent.gd,
its scratch saves and V3_FRAMES. Keep the launcher and shipped game unchanged. Run stage 0
and stage 5 at High on James Street and Interlaken (carve on both sides). Accept a light,
output directory and Godot path. Separate real-time timing from fixed 30 fps recording.
Summarise adapter, commit, settings, load, memory, median, p95, worst segment and route
samples. Support comparing saved logs without a GPU. Leave raw files outside git.
A complete log has six `V3 tick=` lines, at 600 to 3600, in timed and recorded runs alike.

## Touches

New tools/v3_compare.py, its parser tests in tools/test_tools.sh and the README reproduction section.

## Done when

- [ ] A fixture pair passes and mismatched route, missing segment, script error, timeout and truncated recording fail with a reason. Never overwrite an earlier pass.
- [ ] From linked data, one command produces a report and paired capture paths for both runs. Verify 1,800 frames per movie and compare like-for-like physics samples within one tick. Report drift separately from speed.
- [ ] Document a Windows invocation for `your-desktop` (`D:\dev\skiattle`, output on `D:`) and mark unrun hardware explicitly. No owner decision or V3 closure is part of this task.

## Comments

### 2026-12-12

Filed from the [V3 rollout plan](../docs/V3-ROLLOUT.md). Follow its checks for this slice.
