# Tasks

One file per task, each sized for one agent session ending in one PR. They come from
`OWNER-TODO-THOUGHTS.md`, the owner's answers, and the README's known limits. The order
for tonight is in [`queue.md`](queue.md). `tools/tracker.sh open` lists them,
`tools/tracker.sh ready` lists the ones whose dependencies have merged in queue order, and
`tools/tracker.sh check` enforces the file rules (it runs inside `tools/validate.sh`).

## A task file

```
# T1: Title                      first line, the id from the file name
State: open | closed
Status: ready-for-agent          one of needs-triage, needs-info, ready-for-agent,
                                 ready-for-human, blocked; a closed task has no Status.
                                 "blocked" only means a task in Needs is still open;
                                 tracker.sh ready works that out from Needs, so nobody
                                 has to flip it when the dependency merges
Lane: Rider                      tasks in one lane share files and never run the same night
Needs: K1, D1                    tasks that must be closed first, or -
Branch: -                        your branch, set in the PR that takes the task
## Task                          what and why, with the owner's words where there are any
## Touches                       the files it changes; the lane rule follows from these
## Done when                     - [ ] one checkbox per headless check
## Comments                      dated notes, newest last
```

## How to take a task

1. Take the first line of `tools/tracker.sh ready` whose **Touches** doesn't overlap a task
   with an open PR. Set `Branch:` in your first commit so the next agent sees it taken.
2. If the task is too big, ship the first slice that passes its checks and add the rest
   as a new task file with its own `Needs:`.
3. Tick each **Done when** box as its check passes. The PR title names the task as
   `(T1)` so `tracker.sh open` shows it as `pr`.
4. A task is done when its boxes are all ticked, `tools/validate.sh` passes, and the
   README describes what was added in the same style (sources, numbers, known limits).
   Then set `State: closed`, drop the `Status:` line, and add a dated closing note under
   **Comments** naming the commits and checks.
5. A check that needs a person (a playtest, a visual check, a display) stays unticked;
   set `Status: ready-for-human` and say in a comment what they should look at.

Screenshots need a display and can't be taken headless. Leave `capture.gd` or
`capture_resorts.gd` views in the PR for the owner to render; use `90_preview.py` or
`r65_preview.py` if a CPU render is enough.

Data and generated assets (`data/`, `.tools/`, `game/seattle.tscn`, `game/terrain_data/`,
`game/assets/*.glb`, `game/resorts/`) live only in the main checkout,
`~/.t3/projects/skiattle`. In a new worktree, run `tools/link_main_data.sh` first (about
2 s): it links `.tools` and clones the rest. Lidar from the USGS Entwine tiles needs
`s3-us-west-2.amazonaws.com` allowed in the sandbox.

## Lanes

| Lane | Owns | Order |
|---|---|---|
| Rider | `game/scripts/rider.gd` | T1 → D1 → S2 → S3 → D3 → S5 → D2 |
| Game mode | `game/scripts/ride.gd`, HUD, menu | B1 → R2 → C1 → R3 → S4 → X1 → M1 |
| City map | Seattle `pipeline/*`, `build_scene.gd` | S1 → R4 → E1 |
| Baker | `pipeline/r*.py`, `resort_spec.json`, `build_resort_scene.gd` | K1 → K2 → K3 |
| Research | `docs/` only | S6 |
| Design | `docs/GAME_LOOP.md`, `queue.md` | G1 |
| Look | `project.godot` rendering, `environment.tres`, `shaders/`, settings | V1 |

One task per lane per night. G1 may reorder the Game mode and Rider lanes, so read
`docs/GAME_LOOP.md` once it merges.

## Done since the first draft

- Lincoln Park's pond skim over Colman Pool, the Fauntleroy ferry, and the High Point
  run onto its car deck (`4a3aa7b`, `0c4f3cd`). Skimming also works on Drumheller Fountain.
- Ten city runs, with eleven landmarks along them.
- Mt. Baker, Stevens Pass and Crystal Mountain as their own maps, with 252 runs from OSM,
  checks against what the resorts publish, and buses from Seattle (`5f35168`).
- P0, worktrees that can build and test: `environment.yml` rebuilt the main checkout's
  `.tools/env` (open3d from conda-forge, `5ae1a92`), `56_street_spots.py` wrote
  `street_spots.json`, and `tools/link_main_data.sh` gives a worktree the same
  environment and data (`0037564`).
- The backlog became this directory, with `tools/tracker.sh`, `tools/validate.sh` and the
  overnight dispatcher in `docs/OVERNIGHT.md` (2026-10-23).

## Needs a person

- **Blind recognition re-test.** The water tower needs testers who haven't seen round 2.
- **Ski area captures vs the trail maps.** The README says nobody has compared the
  rendered trail-map views with the resorts' maps and photos yet.
- **V1's frame times and before/after views.** `bench.gd` and `capture.gd` need a display.
