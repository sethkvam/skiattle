# G12: The nightly gate failed on 2026-11-19

State: closed
Lane: Tools
Needs: -
Branch: -

## Task

The nightly gate on `main` at `667ba69` (add gd.uids) failed on 2026-11-19:
`tools/validate.sh --keep-going` ended `validate: FAILED: scenes, in 1574 s, load 7.22`.
The worktree linked its data from the main checkout (`tools/link_main_data.sh`: 220 cloned, 1 linked, 0 missing; baker 45,
stevens 75 and crystal 139 courses, each at its baseline). The other 53 of the 54 steps passed, including `suzzallo_built`,
`underground_built`, `secrets`, `secrets_restart`, both city run steps and all six ski-area run steps (45/45, 75/75 and
139/139 on skis and on the board).

The failed step, with the last lines of its log:

- `scenes` (`python3 -I tools/test_check_scenes.py && python3 -I tools/check_scenes.py`): `test_check_scenes.py` failed, so
  `check_scenes.py` never ran in the step. Every case of the test's made-up checkout fails because `tools/tick.sh built` also
  reports `game/assets/suzzallo_interior.glb` and `game/assets/underground_interior.glb` missing. The log starts
  `check_scenes: FAIL` and `built, a good checkout: exit 1, wanted pass, without ['scenes: ok']:`, and ends:

  ```
  built, no library: exit 1, wanted fail, without ['with: make library\n']:
  tick: needs a rebuild, so launch nothing: game/assets/central_library_interior.glb is missing, so the gate's secrets steps fail; game/assets/suzzallo_interior.glb is missing, so the gate's suzzallo_built step fails; game/assets/underground_interior.glb is missing, so the gate's underground_built step fails. Fix it in this checkout with: make library && make suzzallo && make underground

  built, a stale stamp and no library: exit 1, wanted fail, without ['with: make library && make city-scene\n']:
  tick: needs a rebuild, so launch nothing: game/seattle.tscn, built 2026-11-03T00:00:00, doesn't match game/features.json; game/assets/central_library_interior.glb is missing, so the gate's secrets steps fail; game/assets/suzzallo_interior.glb is missing, so the gate's suzzallo_built step fails; game/assets/underground_interior.glb is missing, so the gate's underground_built step fails. Fix it in this checkout with: make library && make city-scene && make suzzallo && make underground

  validate: scenes failed, load 2.91
  ```

The test's made-up checkout writes the Central Library's inside (`LIBRARY` in `tools/test_check_scenes.py`) but not
Suzzallo's or the Underground's. `5f2aecc` (Make tick.sh built look for Suzzallo's and the Underground's insides, G11)
changed `tools/tick.sh` and not the test; it reached `main` in #130 (`d73f5c6`) on 2026-11-14. Run alone on this checkout
after the gate, `python3 -I tools/check_scenes.py` passed: `scenes: ok, each built from the files beside it (Seattle 21,
baker 45/45, stevens 75/75, crystal 139/139 runs) in 0.03 s`.

The merges into `main` in the 24 hours before this run (`git log --merges --since='24 hours ago' --format='%h %s' origin/main`):

- `e5bbb71` Merge pull request #135 from sethkvam/prune-tests

`667ba69` (add gd.uids), the commit the gate ran on, is a direct commit to `main` after that merge that adds 18 `.gd.uid`
files.

## Touches

Whatever makes the gate pass on `main`: `tools/test_check_scenes.py`'s made-up checkout, or `tools/tick.sh built` if the
fix belongs there.

## Done when

- [ ] `tools/validate.sh` passes on `main`.

## Comments

- 2026-11-19: filed by the nightly gate (`night/gate-2026-11-19`) for its run on `667ba69`, 22:40 to 23:06 local.
- 2026-11-23: closed by the owner. `3ef685d` (E5, #138) gave `tools/test_check_scenes.py`'s made-up checkout
  Suzzallo's and the Underground's insides (`INSIDES`), and on `main` at `65b7c32` `python3 -I tools/test_check_scenes.py`
  prints `check_scenes: PASS`. The four gates that filed this (G12 here, G13 to G15 in #140 to #142, closed unmerged)
  passed the other 53 steps. The box stays unticked: the whole gate hasn't run on `main` since, and tonight's does.
