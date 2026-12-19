# G17: The nightly gate failed on 2026-12-15

State: closed
Lane: Tools
Needs: -
Branch: night/G17-the-nightly-gate-failed-on-2026-12-15

## Task

The nightly gate on `main` at `6028731` (Merge pull request #2 from sethkvam/night/I21-the-turn-read-past-a-line-s-end)
failed on 2026-12-15, and never finished. `tools/validate.sh --keep-going` started at 22:42:48. `survival` failed, and the
run stopped during `rivals`, the 34th of the 69 steps, when the machine went to sleep at 23:40:14. The agent harness
stopped the gate at its 2-hour background limit after the machine woke, so the log has no closing `validate:` line. Its
last line is `==> rivals`.

The worktree linked its data from the main checkout (`tools/link_main_data.sh`: 224 already present, 0 missing; baker 45,
stevens 75 and crystal 139 courses, each at its baseline; `scenes: ok`). Of the 33 steps before `rivals`, 32 passed,
including `secrets` and `secrets_restart`. Both city run steps passed (8 of 8 runs on skis and on the board). The six
ski-area run steps ran side by side with them and exited 0: 45 of 45, 75 of 75 and 139 of 139 runs on skis and on the board.
The gate prints those six steps' verdicts last, so they never reached the gate log.

The failed steps, with the last lines of their logs:

- `survival` (`tools/test_survival.gd`, 900 s limit): `validate: survival hung past 900s (a tool script that throws keeps
  Godot alive)`, at a load of 289.10. The log has no `SCRIPT ERROR`. Two checks of the tick budget at the zombie cap failed
  before the hang, and the step hung in `nothing writes to the rider`. The log's last lines, without the Terrain3D
  `free_editor_textures` warnings:

  ```
  the cost of a tick at the cap (budget 2.0 ms of 16.7 ms): each tick's least time of 3 passes of one run
      at  0 m/s, one pass alone: 2.918 ms a tick on average, 60.386 at the 99th percentile, 146.956 at most
    FAIL at  0 m/s, 300 alive on average, 438 shots in 20 s: a tick's least of 3 passes 0.906 ms on average, 5.492 at the 99th percentile and 11.123 at most
      at 15 m/s, one pass alone: 2.360 ms a tick on average, 45.488 at the 99th percentile, 133.567 at most
    FAIL at 15 m/s, 287 alive on average, 425 shots in 20 s: a tick's least of 3 passes 0.645 ms on average, 3.151 at the 99th percentile and 6.027 at most
    ok   with 90 more hash builds in each timed tick: 14.181 ms a tick on average and 28.849 at the 99th percentile, over the budget
    the city's rules in 248.2s
  nothing writes to the rider
    ok   146 fields of the rider and its profile, unchanged by 45 upgrades, 0 health of touching and 121 kills
    ok   no zombie is a body: no node added under the rider, and its mask is still 5
      among zombies: 564 kills, 300 alive at most, 393 shots, 24 health of touching, level 10
  ```

- `rivals` (`tools/test_rivals.gd`, 1500 s limit): no verdict. It started at about 23:32. The log was last written at
  23:39, after the third of the city's ten races, and the machine slept 7 minutes into the step, before the 1500 s
  limit. Every check it reached passed. The log's last lines:

  ```
  races
    Kai rides over the plain autopilot's limits: 10.0 m/s², 32.0 m/s, line 1.0: ok
    Ines rides over the plain autopilot's limits: 8.5 m/s², 30.0 m/s, line 1.0: ok
    Wren rides over the plain autopilot's limits: 6.5 m/s², 27.0 m/s, line 0.6: ok
    ten city runs have a race: 10: ok
    First Hill to Smith Tower in 1:31.38 (falls 0): Kai 81.9 s (6.0 off, falls 0, hits 0), Ines 85.4 s (6.0 off, falls 0, hits 0), Wren 92.0 s (4.3 off, falls 0, hits 0): ok
      finish order by the line: kai, ines, you, wren (9.2 ms a frame over 52 s, ridden 5a4dbcaf6d88413b): ok
      place 3 and time kept in the career file, medal 'bronze': ok
    Pike Street to the piers in 3:52.80 (falls 1): Kai 229.2 s (7.0 off, falls 1, hits 0), Ines 221.4 s (6.3 off, falls 2, hits 0), Wren 231.3 s (6.3 off, falls 2, hits 0): ok
      finish order by the line: ines, kai, wren, you (7.8 ms a frame over 111 s, ridden f4f0c22d5aadb8b7): ok
      place 4 and time kept in the career file, medal '': ok
    Queen Anne to the Needle in 3:13.48 (falls 0): Kai 181.5 s (5.5 off, falls 0, hits 0), Ines 184.1 s (5.6 off, falls 0, hits 0), Wren 188.8 s (4.2 off, falls 0, hits 0): ok
      finish order by the line: kai, ines, wren, you (7.2 ms a frame over 84 s, ridden 8ffe7c936f337dbe): ok
      place 4 and time kept in the career file, medal '': ok
  ```

The 29 steps after `rivals` never ran: `capture_riders`, `free_ride`, `map_labels`, `puget_sound`, `walker`, `facades`,
`winter_trees`, `street_detail`, `bus`, the four `tree_collision` steps, `settings`, `snow`, the three `snow_contact`
steps, `city_light`, `one_look`, the three `resort_winter` steps, the three `sound` steps, `banked_slalom`,
`resort_events` and `heli`.

The machine ran the gate on battery, and that most likely explains both failures. In the gate log the load was 4.85 at
`tools`, 18.72 while the eight ride steps ran side by side, then 74.32 at `progression`, 235.79 at `biathlon`, 289.10 at
`survival` and 358.04 at `secrets`. The power log (`pmset -g log`) shows the battery at 100 % at 20:00, at 1 % at
23:37:09, `Entering Sleep state due to 'Low Power Sleep' ... Using Batt (Charge:1%)` at 23:40:14, and `Wake from
Hibernate ... Using AC` at 10:02:52 on 2026-12-16. G5 (closed) made survival's budget survive ordinary machine load by
taking each tick's least of 3 passes. This load was about 15 times the load of the side-by-side ride steps. Nothing on
`main` changed `tools/test_survival.gd` or `tools/test_rivals.gd` in the merges below. Running the whole gate again on
AC power, with nothing else running, is the first check.

No merges reached `main` in the 24 hours before this run (`git log --merges --since='24 hours ago' --format='%h %s'
origin/main` lists none). The latest merges, all on 2026-12-14:

- `6028731` Merge pull request #2 from sethkvam/night/I21-the-turn-read-past-a-line-s-end (20:44)
- `54bcc16` Merge pull request #3 from sethkvam/night/U8-slopes-style-resort-map-and-compass (20:44)
- `d4d7e96` Merge pull request #1 from sethkvam/night/X3-no-grudge-knocks-off-the-start-line (18:44)

## Touches

Nothing, if the whole gate passes when run again on AC power. Otherwise whatever makes it pass on `main`:
`tools/test_survival.gd`'s tick budget or the step that hung, `tools/test_rivals.gd`, or the steps that never ran.

## Done when

- [x] `tools/validate.sh` passes on `main`.

## Comments

- 2026-12-16: filed by the nightly gate (`night/gate-2026-12-15`) for its run on `6028731`, which started at 22:42 local
  and stopped when the machine slept at 23:40. The harness stopped the gate's command after the 10:02 wake.
- 2026-12-19: closed. The nightly gate of 2026-12-18 passed on `main` at `0620d1f`, 22:41 to 23:38 local:
  `validate: ok (all) in 3465 s, load 16.04`, from `RIDE_JOBS=4 tools/validate.sh --keep-going`. Its log names all 69
  steps of `tools/validate.sh --list`, the 29 that never ran on 2026-12-15 included, and no step log has a
  `SCRIPT ERROR`. `main` was still at `0620d1f` when this closed, so the gate wasn't run again.
  - `survival` passed in 272 s. At the zombie cap a tick's least of 3 passes was 1.126 ms at the 99th percentile at
    rest and 0.796 ms at 15 m/s, against the 2.0 ms budget (5.492 and 3.151 ms on 2026-12-15).
  - `rivals` passed in 443 s, all ten city races ridden.
  - The ski areas rode 45 of 45, 75 of 75 and 139 of 139 on skis and on the board, and both city run steps passed.
  - The Mac was on AC power (`pmset -g log`: `Using AC` from 22:06) and didn't sleep during the run. It wasn't alone
    on the machine: T8's worker ran beside it, and the load at the steps' ends was 4.68 to 23.20, against up to 358.04
    on 2026-12-15.
  - Nothing here changed the game or the tests. The low battery and the load stay the likely cause rather than a
    proven one: `rider.gd`, `autopilot.gd` and `survival_ride.gd` also changed between `6028731` and `0620d1f`
    (I18, I19 and I24), and `6028731` wasn't run again.
