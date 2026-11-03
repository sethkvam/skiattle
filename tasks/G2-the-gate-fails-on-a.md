# G2: The gate fails on a scene older than its inputs

State: open
Status: ready-for-agent
Lane: City map
Needs: -
Branch: night/G2-the-gate-fails-on-a

## Task

`tools/validate.sh` rides whatever `game/seattle.tscn` and `game/resorts/<key>/<key>.tscn` are on
disk, and nothing checks that they were built from the data and the builders beside them. That has
cost real nights. J1 found "the main checkout's `seattle.tscn` predates S1's spots, so this is the first
rebuild with them" (`tasks/J1-built-features-kickers-berms-and.md`). K3, S7 and Z1 each met a main
checkout whose Baker had 38 courses "from before K2" against a baseline of 44, and each rebuilt Baker in
its worktree before the gate could pass (`tasks/K3-*.md`, `tasks/S7-*.md` and `tasks/Z1-*.md`,
2026-11-02). The README's ski-area limits tell of a Baker rebuilt on old tiles ("Move an area's tiles
aside before rebuilding it after its source changes"). A gate that passes on a stale scene proves
nothing about the change, and one that fails on it costs a worker an hour before it finds the cause.

Stamp and check:

- `build_scene.gd` and `build_resort_scene.gd` write a `built_from` metadata on the scene's root: a
  SHA-256 per input (`manifest.json`, `features.json`, `street_spots.json`, a resort's manifest, and
  the builder's own source with `spots.gd`'s and `features.gd`'s), and the build's date.
- A `tools/check_scenes.py` reads each `.tscn`'s stamp as text, hashes the inputs now, and fails
  naming the inputs that moved and the `make` target that rebuilds them; `validate.sh` runs it before
  the first Godot run, quick mode included.
- A run count: the `Courses` children in each `.tscn` against the manifest's, so a baseline that
  outruns the data fails with a sentence, not "rode 38/45".

Hashes, not times: `tools/link_main_data.sh` clones the files, and a clone's time isn't its content.
Keep the check under a second. A scene with no stamp fails, so the main checkout rebuilds its scenes
once after this merges (`make build`, 57 s on 2026-10-25); say so in the README and `AGENTS.md`.

## Touches

`tools/build_scene.gd`, `tools/build_resort_scene.gd` (the stamp; the Baker lane's file, so
coordinate), new `tools/check_scenes.py`, `tools/validate.sh`, `AGENTS.md`'s known issues (the data
note), the README's Running it.

## Done when

- [ ] On a fresh `make build` the check passes; after one byte of `features.json` changes it fails naming the file and `make city-scene`; after a resort's manifest changes it names that area's target.
- [ ] A `.tscn` with no stamp fails with "rebuild with make build", so no stale scene passes by being old.
- [ ] `tools/validate.sh quick` runs the check in under 1 s and passes on this branch's rebuilt data.

## Comments

- 2026-11-03: filed by the backlog audit (branch `backlog-audit-2026-11`).
- 2026-11-03: the audit's evidence, checked. The quotes hold (`tasks/J1-*.md`, `K3`, `S7`, `Z1`; README line 2093; 57 s in the
  README), with four corrections to the plan:
  - The 38-against-44 Baker was not a stale scene. Its scene and manifest agreed at 38, so counting `Courses` against the
    manifest passes it. The check also compares each baseline with its manifest, and rebuilding the scene wouldn't help, so that
    failure names a new target, `make resort-runs AREAS=baker`: r48, r40, r41, r50, import and scene. `make resorts` would fix it
    too, but streams Baker's lidar for 15.7 min and needs network that a worker's sandbox may not allow.
  - The README's Baker on old tiles is also upstream of the manifest, so a stamp can't see it. The README gives this as a limit.
  - Seattle's scene has 19 runs against 16 in its manifest: its 3 event courses come from `game/features.json`.
  - `features.gd` loads `course.gd`, and `Features.lift` runs through it, so `course.gd` is an input too. The ski areas'
    builder doesn't load `spots.gd`, so it isn't one of theirs, and an edit to it leaves their scenes alone.
