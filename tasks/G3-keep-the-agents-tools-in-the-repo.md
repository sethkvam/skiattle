# G3: Keep the agents' repeated tools in the repo

State: closed
Lane: Tools
Needs: -
Branch: preserve-reusable-agent-tools

## Task

The owner asked which scripts agents keep writing and throwing away (2026-11-03). Eight days of
transcripts held 768 throwaway scripts across 38 threads, counted by pattern matching, so these are
approximate. Most are one-off edits, but five jobs came back again and again:

| Job | Evidence | Now |
|---|---|---|
| Finish the gate after a failure | 10 scripts in 8 threads copied `run_godot` and `run_resort`, because the gate stops at its first failure and survival's tick budget can fail from load alone | `tools/validate.sh --keep-going`, `--from`, `--only`, `--list`, and the load on each step's line |
| Compare two rides | About 23 scripts in 10 threads, because each ride overwrites `ride_test_out.json` | `tools/ride_trace.sh` keeps each ride's results; `tools/ride_compare.py` and `ride_trace.sh compare` |
| Find which open branches conflict | 83 `git merge-tree` commands in 21 threads | `tools/merge_check.sh` |
| Rebuild from a step | 7 scripts in 4 threads copied the end of a recipe | `make city FROM=51`, `make resorts AREAS=baker FROM=r48`, through `tools/pipeline.sh` |
| Notice that a checkout's data lags a baseline | Up to 19 scripts in 11 threads, a loose match | `tools/count_courses.py`, which `tools/link_main_data.sh` runs |

`tools/validate.sh` also conflicted in 23 threads, at least partly over its header's list of steps.
The list is gone from the header, since `--list` gives it.

Left out on purpose: a patch helper (108 scripts, but only a 4-line replace repeats), a `gh` wrapper
(`gh` leaves the sandbox only as a bare call), and task-specific measurements.

## Touches

`tools/validate.sh`, `tools/ride_trace.sh`, `tools/link_main_data.sh`, `Makefile`, `AGENTS.md`, the
README's Running it; new `tools/ride_compare.py`, `tools/merge_check.sh`, `tools/pipeline.sh`,
`tools/count_courses.py`, `tools/test_tools.sh`.

## Done when

- [x] `tools/test_tools.sh` passes, as the gate's `tools` step: a failed or partial run never reads
      `validate: ok`, an unknown step runs nothing, and each new tool says what it is relied on to say
- [x] `tools/validate.sh --keep-going --only` runs on past a real Godot failure and names it
- [x] `tools/pipeline.sh --dry-run` prints the same commands as `make -n` did for the old `city` and `resorts` recipes
- [x] A real `make resorts AREAS=baker FROM=scene` rebuilds Baker's scene
- [x] Two real `tools/ride_trace.sh record` rides compare as alike, and one with a changed result shows the change
- [x] `tools/merge_check.sh` runs against the open branches on origin
- [x] `tools/validate.sh` passes

## Comments

- 2026-11-03: The owner chose to open the PR without a whole gate, because the change is agent
  tooling and can't move a ride. A run on `93f212d` passed 17 steps through `settings` and stopped
  during `banked_slalom` when the session ended, so the banked slalom and the ski areas' rides did not run.
- 2026-11-03: Merged `main` at `83b8a53`, which brought 140 commits. Its new steps that aren't Godot
  (`scenes`, `library_built`, `sound_same`, and the tree probes) now go through `run_step` or `fail`, so
  `--list` runs none of them and `--keep-going` passes them. `tools/pipeline.sh` gains its
  `free_ride_streets.py` and `walk_stairs.py`, and `make resort-runs` stays in the `Makefile`. On the
  merge, with the main checkout's data: `make build`, `tools/validate.sh quick`, `scenes`,
  `library_built`, the four `tree_collision` steps, and `settings`, `sound`, `sound_off` and
  `sound_same`. The whole gate has still not run on this branch, as the owner chose.
- 2026-11-06: The last box ticked, at the owner's word (repo-kanban-roadmap), from a gate already run: G4's strict, whole
  `tools/validate.sh` at `cae3df2` read `validate: ok (all) in 2145 s` (`tasks/G4-a-hard-start-check-in-test-runs.md`, Box 4),
  and `cae3df2` contains G3's merge, `52c0450` (`git merge-base --is-ancestor`). Its `tools` step is this task's `tools/test_tools.sh`.
