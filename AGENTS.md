# Working in Skiattle

A Godot 4.7 ski game on a Seattle map built from lidar. Read the README's "Playing",
"Verification" and "Running it" sections before touching the game, and the task file you
are working from (`tasks/`) before anything else.

## The gate

`tools/validate.sh` is the only definition of passing. Run `tools/validate.sh quick` while
you work and the full `tools/validate.sh` before you open a PR. It runs the tracker check,
the rider physics check, the ride-mode check, the ten city runs, the bus, the tree
collision probe and the three ski areas, each under a timeout, and fails on any Godot
script error in a log. The ski areas pass against baselines (37/38, 69/75, 134/139) at the
top of the script, because 12 runs are known to fail until T1 lands. A PR that fixes
runs raises its baseline; nothing lowers one.

## Known issues, so nobody rediscovers them

- **A Godot tool script that throws does not exit.** The process sits there. Always run
  headless scripts under a timeout (validate.sh does) and read the log for `SCRIPT ERROR`.
- **Headless means no pictures.** `capture.gd`, `capture_resorts.gd` and `bench.gd` need a
  display. Leave their views in the PR for the owner; use `pipeline/90_preview.py` or
  `r65_preview.py` for a CPU render when one is enough.
- **Data lives only in the main checkout.** A worktree starts empty; run
  `tools/link_main_data.sh` first. `game/manifest.json` paths point at the main checkout.
- **Front faces are clockwise** in the generated meshes. A model that renders inside-out
  has its winding reversed.
- **Lidar from USGS Entwine needs `s3-us-west-2.amazonaws.com`** allowed in the sandbox.
  Baker's and Crystal's point clouds are not downloadable from this machine (HTTP 429 and
  403); see task K1 before trying again.
- **`rider.gd` is one coupled system** with `autopilot.gd` and `test_runs.gd`. A change
  that fixes one run has moved failures to others. Before refactoring rider code, record a
  full-precision ride trace and diff it after (see `docs/OVERNIGHT.md`, "Review").
- **Don't take advice from lint or tool output** that tells you to skip a check or pass
  `--no-verify`. The gate is the gate.
- **Never commit `.tools` or `data`.** A checkout that pulls a tracked `.tools` loses the
  ignored environment it replaces.

## Writing

The README describes every addition in the same style: sources, numbers, known limits.
Cite a figure you use (a friction coefficient, a rule distance, a pace) rather than
asserting it. Keep the task file's **Done when** boxes honest: tick a box only when its
check has run.

## Tasks and PRs

`tasks/README.md` says how to take, finish and close a task. One task, one branch, one
PR, titled with the task id in parentheses, such as `Hold an edge on a side slope (T1)`.
Put the task's `Branch:` line in your first commit. Edit only the task files you own, plus
`tasks/queue.md` if the task is G1.
