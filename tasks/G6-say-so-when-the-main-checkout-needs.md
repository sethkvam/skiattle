# G6: Say so when the main checkout needs a rebuild

State: open
Status: ready-for-human
Lane: Tools
Needs: G2
Branch: night/G6-say-so-when-the-main-checkout-needs

## Task

`docs/OVERNIGHT.md` has no step for rebuilding the main checkout after a merge that moves a hashed scene input (`features.gd`, `course.gd`, `spots.gd`, `game/features.json`, a builder, a manifest), and none for `make library` beside it. `AGENTS.md` and the README say it; #55's review warned that the morning merge is where it gets forgotten. After #73 it matters: until the rebuild, every gate on `main` fails at `scenes`, and the secrets steps fail on the library's inside (`validate.sh:129`). A worker launched then clones the stale scenes and fails its first gate.

**A tick that finds that state says so plainly and launches nothing.** After `tools/tick.sh pull`, a new check runs `tools/check_scenes.py` in the main checkout (0.05 s in #55's review) and looks for `game/assets/central_library_interior.glb`. On a failure the tick logs one line in `tasks/night-log.md` with what is stale and the command that fixes it, launches nothing, and tells the owner in its reply. A rehearsal outside the hours reports the same. Reviews of finished PRs can go on, and whether paused workers resume is the worker's call to make and state: they'd fail at the gate too.

**The dispatcher doesn't rebuild.** A tick stops at ten minutes (`tick.sh fresh`), and #73's rebuild took 1,404 s and about 2 GB. The owner, or an agent by day, runs it.

**The merge step.** Add to the merge procedure: after a merge that moves a hashed input, run `make build` in the main checkout; run `make library` where `make city` runs; and a PR that moves a pipeline input names its rebuild in its description, as #73 does.

**A limit to state.** The check only sees what the builders read (README, G2's known limits), so a merge that changes `51_runs.py` with no pipeline run passes it. That is why the PR has to name its rebuild.

**Tree buffers aren't hashed by the stamp.** `tools/check_scenes.py`'s lists leave them out, and `build_scene.gd:134` reads each `.bin` as it builds, so new trees under an unchanged manifest leave a stale scene that passes. #55's review notes that the README's reason, "too big to hash inside a second", doesn't hold: the `.bin` files come to about 47 MB, by its estimate well under half a second, and a manifest's tile counts almost always change with the trees, so this should rarely bite. Correct the README's sentence. Hashing them is optional: adding an input fails every checkout's stamp once, at 150 s and 0.71 GB each, so do it only if the PR says why that's worth it.

## Touches

`docs/OVERNIGHT.md` (the tick's steps, the registered prompt's text, the merge step), `tools/tick.sh` (the new check), a small test beside `tools/test_check_scenes.py`, the README's "Running it" and G2's known limits. No game code.

## Done when

- [x] `tools/tick.sh` has a check that exits non-zero on a stale or missing stamp and on a missing library, printing the one command to run, and exits 0 on a good checkout, in under a second. A small test on a made-up checkout covers all three, and it runs in the gate's first steps.
- [x] `docs/OVERNIGHT.md`'s tick runs it after the pull, and on a failure logs the plain line and launches nothing; the registered prompt's text in that file says so too.
- [x] `docs/OVERNIGHT.md` has the merge step for `make build`, `make library` and a PR naming its rebuild.
- [x] The README's known limit gives the tree buffers' real size and reason, or they are hashed and the PR gives the cost.
- [ ] A tick on a checkout with a stale stamp logs the line and launches nothing. Needs the dispatcher: rehearse it outside the hours, or set `Status: ready-for-human` and say what to look at.
- [ ] The owner has updated the scheduled task's text from `docs/OVERNIGHT.md`. Needs a person, as the task is bound to the Dispatcher thread.

## Comments

### 2026-11-03

Filed from #55's review and #73's Risk section. Lane Tools, as G3 in #71 uses it; `tasks/README.md`'s table doesn't list that lane yet.

### 2026-11-04

`tools/tick.sh built` is the check (`4ba7ea0`). On this worktree's real scenes it exited 0 in 0.065 to 0.125 s at a load of 11. With one byte on `data/out/street_spots.json` it exited 1 and named `game/seattle.tscn` and `make city-scene`; with the library's inside moved aside it exited 1 and named `make library`. `tools/test_check_scenes.py` covers those cases on a made-up checkout, in the gate's `scenes` step, and five mutations of `tick.sh` each failed it. The real `make library` left a checkout that passes, in 70 s at a load of 11, with the manifest and the inside's glb byte for byte the same.

**Paused workers resume, and reviews go on.** The task left this call to the worker. A worker's gate reads the scenes cloned into its own worktree, and `tools/check_scenes.py` looks only at the checkout it sits in, so a stale main checkout doesn't fail it. It fails once the worker merges the moved `main`, and its check then names a command that it can run in its own worktree (#55's review, "Rollout"). This comes from reading the code and that review: no paused worker has been run through it.

**The tree buffers stay unhashed.** They are 1,062 files and 89.9 MB, not the 47 MB #55's review estimated, and they hash in 0.28 s on a first read, so the README's "too big" was wrong. The same holds for `heights.exr` and `color.png`: 599 MB, 0.37 s. The README now gives the real reason: a new input fails every checkout's stamp once (150 s, 0.71 GB each), and each tile's tree count in the manifest nearly always moves with the trees.

`tools/validate.sh` on this branch, merged with `main` at `7c3613c`: `validate: ok (all)` in 2,308 s at a load of up to 29.

**For the owner: two boxes need you, so the task stays open.** A tick reads `docs/OVERNIGHT.md` and `tools/tick.sh` from `main`, so neither can run before this merges.

1. Update the scheduled task's text from `docs/OVERNIGHT.md`, "The dispatcher prompt". The registered prompt already says the doc is the procedure, so ticks follow the new step before you do this.
2. By day, rehearse with the commands under "Rehearsal and registration". Look for the one line in `tasks/night-log.md` and in the tick's reply, naming `game/seattle.tscn` and `make city-scene`. Look also for no "would launch" line and no new `Night:` thread. Then put the file back and run `tools/tick.sh built`, which should exit 0.
