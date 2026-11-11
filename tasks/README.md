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
                                 ready-for-human, blocked; a closed task has no Status,
                                 or wontfix when it closed without its work.
                                 "blocked" only means a task in Needs is still open;
                                 tracker.sh ready works that out from Needs, so nobody
                                 has to flip it when the dependency merges
Lane: Rider                      tasks in one lane share files and never run the same night
Needs: K1, D1                    tasks that must be closed first, or -
Branch: -                        your branch, set in the PR that takes the task
Model: claude-fable-5-2, effort high
                                 optional: the worker's model and effort, for a task
                                 that needs more or less than queue.md's worker_model
                                 (tools/tracker.sh model T1 prints the one to use);
                                 Opus or Fable, unless the owner names another model
## Task                          what and why, with the owner's words where there are any
## Touches                       the files it changes; the lane rule follows from these
## Done when                     - [ ] one checkbox per headless check
## Comments                      dated notes, newest last
```

A new task's id also goes in `tools/board.py`: in `BUGS`, with a line on what was wrong, when it fixes
something already on `main`, or else in `NOT_BUGS`. `tracker.sh check` fails until it is there.

## How to take a task

1. Take the first line of `tools/tracker.sh ready` whose **Touches** doesn't overlap a task
   with an open PR. Set `Branch:` in your first commit so the next agent sees it taken;
   `tracker.sh ready` leaves out any task whose `Branch:` is set on `main` or on any branch
   on this machine, and every task in that task's lane (`tracker.sh taken` lists them),
   unless that task's `Status:` is `ready-for-human` in the checkout that runs it (see Lanes).
2. If the task is too big, ship the first slice that passes its checks and add the rest
   as a new task file with its own `Needs:`.
3. Tick each **Done when** box as its check passes. The PR title names the task as
   `(T1)` so `tracker.sh open` shows it as `pr`.
4. A task is done when its boxes are all ticked, its gate passes (`tools/validate.sh quick` and
   the steps for what it touched, named in the PR; `AGENTS.md`, "The gate"), and the
   README describes what was added in the same style (sources, numbers, known limits).
   A change that can move a ride (the rider, the autopilot, a profile, `test_runs.gd`, the
   r20 to r50 pipeline steps, `51_runs.py`) also needs `make rides` to pass. If the diff touches a file in
   the `description` line of `.claude/agents/ride-reviewer.md`, it is also done only
   once a ride review has run (`AGENTS.md` says how) and the PR answers each finding:
   fixed, with the commit, or why not. Then, in the same PR, set `State: closed`, drop the
   `Status:` line, and add a dated closing note under **Comments** naming the commits and
   checks, so the task closes when the PR merges.
5. A check that needs a person (a playtest, a visual check, a display) stays unticked;
   set `Status: ready-for-human` and say in a comment what they should look at.
6. Write the PR description in the sections of `.github/pull_request_template.md`.
   GitHub's web form fills them in; `gh pr create --body-file` doesn't, so copy them.
7. If `main` moves while your PR is open, merge `main` into your branch and push. Don't
   rebase: a rebase needs a force push, and the agents' bash-guard hook blocks them.
   Don't run the checks again for the merge: the nightly gate on `main` covers it. Do update
   any numbers in the README and the PR description that the merge changed.
8. After you open your PR, and after each later push to it, start its T3 review guide:
   call `write_pull_request_guides` with the PR's URL. T3 writes the guide itself, in
   its own checkout, with the model chosen in T3, so don't hand it to a subagent. A push
   marks the old guide stale. If you're still working when the guide is written, read
   it with `read_pull_request_guide` and tell the owner about any stop that gets the
   change wrong.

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
| Rider | `game/scripts/rider.gd` | T1 → S3 → D1 → T2 → S2 → D3 → S5 → D2 |
| Game mode | `game/scripts/ride.gd`, HUD, menu | L1 → B1 → Z1 → X1 → R2 → S4 → M1 → C1 → R3 |
| City map | Seattle `pipeline/*`, `build_scene.gd` | S1 → J1 → S7 → S8 → R4 → E1 |
| Baker | `pipeline/r*.py`, `resort_spec.json`, `build_resort_scene.gd` | K1 → K7 → K6 → K5 → K4 → K2 → K3 |
| Research | `docs/` only | S6 |
| Design | `docs/GAME_LOOP.md`, `queue.md` | G1 |
| Look | `project.godot` rendering, `environment.tres`, `shaders/`, settings | V1 |
| Tools | `tools/`, `Makefile`, the gate | G3 → G6 → G9 → G5 → G7 → G8 |
| Windows | runs on the Windows desktop | N1 |

The Order column is the order each lane first ran in; `queue.md` holds today's.

One task per lane per night: tasks in a lane share files. A taken task with
`Status: ready-for-human` on `main` has merged and only waits on a person, so it stays
taken and is never launched again, but it no longer holds its lane. G1 set the order of the Game
mode and Rider lanes (`docs/GAME_LOOP.md`). On 2026-10-23 the owner asked for K4–K7
together, so the Baker lane ran two agents with two tasks each, in order (K7 then K6,
K5 then K4), and the parent agent merges their branches.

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
- G1, the game loop: `docs/GAME_LOOP.md` puts a cross, a slopestyle, a big air and a freeride
  event on the map, measured by `pipeline/game_loop_courses.py`, and set the order in
  `queue.md` (PR #5).
- S1, street spots as collidable features in the city (PR #4); T1, edges held on side
  slopes and rises stepped up (PR #6); V1, graphics settings, presets and a NOAA sun
  (PR #9); S3, air tricks, landings judged by EFH, and crashes (PR #10); K1, Baker from its
  own LAZ tiles (PR #11). On `main` at `9815b02` every run rides: the city 10/10, Baker
  38/38, Stevens 75/75, Crystal 139/139.
- The backlog became this directory, with `tools/tracker.sh`, `tools/validate.sh` and the
  overnight dispatcher in `docs/OVERNIGHT.md` (2026-10-23).

## Needs a person

- **Blind recognition re-test.** The water tower needs testers who haven't seen round 2.
- **Ski area captures vs the trail maps.** The README says nobody has compared the
  rendered trail-map views with the resorts' maps and photos yet. K1 rebuilt Baker's
  trees from its lidar, so its trail-map view and the view from Chair 8 toward Shuksan
  have changed.
- **The tasks that wait on a person.** Each `ready-for-human` task's comments say what to look at
  (`tools/tracker.sh open` lists them: A1, E3, G6, H1, H2, K3, L4, N1, R6, S8, U1, U2, V2, V4, W1 and Z1
  on 2026-11-11).
- **Grinds, played by hand** (S2, closed 2026-11-06). The lean on rail 266 (52 m, OSM 51480299
  and 48786854) and whether the balance rates feel right; whether locking only on contact feels
  fair, above all landing on a steep rail, since from 0.1 m up 12 of the 202 candidates missed;
  how the figure eases onto the bar; and whether the longer key legend fits on a display.
