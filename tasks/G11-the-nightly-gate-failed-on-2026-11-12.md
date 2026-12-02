# G11: The nightly gate failed on 2026-11-12

State: closed
Lane: Tools
Needs: -
Branch: -

## Task

The nightly gate on `main` at `4f026a0` (Merge pull request #128, I11) failed on 2026-11-12:
`tools/validate.sh --keep-going` ended `validate: FAILED: suzzallo_built secrets secrets_restart, in 1877 s, load 8.42`.
The worktree linked its data from the main checkout (`tools/link_main_data.sh`: 216 cloned, 1 linked, 0 missing; baker 45,
stevens 75 and crystal 139 courses, each at its baseline). Every other step passed, including all six ski-area run steps
(45/45, 75/75 and 139/139 on skis and on the board).

The failed steps, with the last lines of each log:

- `suzzallo_built`:

  ```
  validate: Suzzallo's Reading Room is not built (make suzzallo)
  ```

- `secrets` (`tools/test_secrets.gd`): every Central Library check passed; the one failure is near the top of its log,
  `Suzzallo Library's inside is built (res://assets/suzzallo_interior.glb): FAIL`. It ends:

  ```
    snowboard: out on the street (y 154.9, the line's end 155.7): ok
    Central Library: the find fired once (1), and is in the save file (/tmp/claude-501/skiattle-validate.9KMXOy/secrets_save.json): ok
    found: every run on offer (1) and every door open, named: ok
  secret buildings: FAIL
  ```

- `secrets_restart` (`tools/test_secrets.gd -- --after-restart`): the same one failure,
  `Suzzallo Library's inside is built (res://assets/suzzallo_interior.glb): FAIL`, with every other check ok. It ends:

  ```
    under the game's ride: no reset, no wall hit: ok
  secret buildings: FAIL
  WARNING: 8 ObjectDB instances were leaked at exit (run with `--verbose` for details).
     at: cleanup (core/object/object.cpp:2536)
  ```

`game/assets/suzzallo_interior.glb` is missing from both this worktree and the main checkout. E2's PR (#126, merged
2026-11-12 17:33 UTC) lists `make suzzallo` as the main checkout's rebuild after merging, and says that until it runs the
gate's `suzzallo_built` step fails on `main`, and that `tools/tick.sh built` checks only for the library's inside, so it
stays silent about Suzzallo's.

The merges into `main` in the 24 hours before this run (`git log --merges --since='24 hours ago' --format='%h %s' origin/main`):

- `4f026a0` Merge pull request #128 from sethkvam/night/I11-report-each-run-s-margins
- `965e2e3` Merge main into night/I11-report-each-run-s-margins
- `ff60fb1` Merge pull request #125 from sethkvam/night/I9-contract-tests-autopilot-and-rider
- `1283a49` Merge pull request #127 from sethkvam/night/Q2-progression-goals-that-open
- `860af54` Merge pull request #126 from sethkvam/night/E2-more-secret-buildings
- `7cec173` Merge remote-tracking branch 'origin/main' into night/E2-more-secret-buildings

## Touches

Whatever makes the gate pass on `main`: the main checkout's built data (`make suzzallo`), or `tools/validate.sh` and
`tools/tick.sh` if the fix belongs in the tools.

## Done when

- [ ] `tools/validate.sh` passes on `main`.

## Comments

- 2026-11-12: filed by the nightly gate (`night/gate-2026-11-12`) for its run on `4f026a0`, 22:40 to 23:11 local.
- 2026-11-13: the gate failed the same way on the same commit (`validate: FAILED: suzzallo_built secrets secrets_restart,
  in 1492 s, load 5.65`). It was filed as G12 (#134), a duplicate of this task, to close unmerged.
- 2026-11-14: `tools/tick.sh built` now checks for Suzzallo's and the Underground's insides as well as the Central
  Library's, and names `make suzzallo` and `make underground`. So a tick launches nothing, the nightly gate included,
  until they are built. In a worktree linked from main, it printed `... suzzallo_interior.glb is missing ...;
  ... underground_interior.glb is missing .... Fix it in this checkout with: make suzzallo && make underground`.
  Running that took 75 s. After it, `tick.sh built` passed, and so did
  `tools/validate.sh --only tools,suzzallo_built,underground_built,secrets,secrets_restart`
  (`validate: partial: 5 steps passed in 49 s`). Main's scenes are also stale since I10 (#131) changed `course.gd` and
  `features.gd`, so tonight's gate would fail at `scenes` too. **For the owner, in the main checkout:**
  `tools/tick.sh built`, then the command it names, expected to be
  `make city-scene resort-scenes AREAS="baker stevens crystal" && make suzzallo && make underground` (about 2 min).
  The box stays open until the next nightly gate passes on `main`.
- 2026-11-23: closed by the owner. The nightly gates of 2026-11-19 to 2026-11-22 (G12 to G15) all passed
  `suzzallo_built`, `underground_built`, `secrets` and `secrets_restart` on `main`; each failed only on `scenes`, which
  is G12's, now fixed. The box is G12's too: unticked until a whole gate passes on `main`.
