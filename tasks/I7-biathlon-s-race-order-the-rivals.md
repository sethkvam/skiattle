# I7: Biathlon's race order, the rivals' lines and the judges' fresh ground

State: closed
Lane: Game mode
Needs: -
Branch: I7-race-order-lines-and-fresh-ground

## Task

The state-machine audit of 2026-11-06 (machines 10 and 18, and its "Also noted" on the rivals' lines) found three
machines whose state is written from outside their owner. I1 fixed the biathlon's carried breath; the rest is here. The
owner asked on 2026-11-08 for every remaining audit item to be built.

1. **The biathlon race owns its order.** `Biathlon.Race.phase` is a string (`"loop"`, `"shoot"`, `"penalty"`) written in
   `biathlon.gd` and by `ride.gd` (`_next_loop` writes `phase = "loop"`), and `ride.gd` also writes `falls`,
   `stopped_m` and `penalty_done`; `State.SHOOT` mirrors `phase == "shoot"`. Give `Race` an enum and methods for each
   step (on the mat, a shot, the bout's end, a penalty lap done, the next loop, the finish), so `ride.gd` calls them and
   writes none of its fields. `stance()` indexes `BOUTS[bout]`, out of range past the second bout; guard it by the phase.
2. **`race.falls` counts every fall.** It adds `rider.crashes` at four places, but `rider.place()` clears `crashes`, so
   R and the off-the-lap put-back lose the falls before them; and nothing reads it. Count each fall as it happens
   (the rider's `crashed` signal, or before each `place()`), and show it in the biathlon's result, as the README's table
   says "with no falls".
3. **The rivals' racing lines are cached by course object and never cleared.** `ride.gd`'s `_lines` builds
   `Rivals.Lines` per course and keeps them for the session. Queens cross slices a fresh course on every start, so each
   "Enter: again" builds 15 more and keeps the old. The cached readers also keep the exclude RID of a ground strip that
   `_end_event()` frees, a ride-order dependence that is probably invisible. Key the cache by the course's name and range
   (or clear it in `_end_event()`), and build the reader's exclude list when a line is read, not when it was cached. Any
   change to `Lines` or `Bot` can move race times: record `test_rivals.gd`'s and the events tests' figures before and after.
4. **The judges' fresh-ground check in one class.** `Judging.Watch.landed()` checks fresh ground itself, while
   `Scoring.Session` checks it for grinds, wall rides and manuals and appends to the Watch's lists directly
   (`scoring.gd:252-268`). So `replayed` counts landings only. Move the check into `Watch.grinded`, `wall_rode` and
   `manualled`, so one class owns it and `replayed` counts every kind of hit; `test_events.gd` has a check that relies on
   today's count, which changes with it.

## Touches

`scripts/biathlon.gd`, `scripts/ride.gd` (the biathlon's side, `_lines`), `scripts/rivals.gd`, `scripts/judging.gd`,
`scripts/scoring.gd`; `tools/test_biathlon.gd`, `tools/test_rivals.gd`, `tools/test_events.gd`,
`tools/test_resort_events.gd`; the README's Biathlon, Ghosts and rivals, and The judges sections. `ride.gd` means a ride
review (`AGENTS.md`).

## Done when

- [x] Headless, `grep` finds no write to a `Race` field outside `biathlon.gd`, and `State.SHOOT` follows the race's phase.
- [x] Headless, a biathlon with an R and an off-the-lap put-back after falls counts every fall, and the result shows them;
      fails on `main`.
- [x] Headless, five starts of Queens cross keep one set of its lines, and a cached line reads through the ground strip
      laid for the start that reads it.
- [x] Headless, a replayed rail, wall ride and manual each count in `replayed`, as a replayed landing does.
- [x] `tools/ride_trace.sh diff` shows the traced rides unchanged; the PR lists every figure that moved in
      `test_rivals.gd`, `test_events.gd`, `test_resort_events.gd` and `test_biathlon.gd`, and why; the steps
      `tools/gate_steps.py` names pass.
- [x] The `ride-reviewer` read it and the PR answers each finding.

## Comments

### 2026-11-09: closed

Closed by the PR from `I7-race-order-lines-and-fresh-ground` (commits 64fc89c and 31fc455, the review's follow-up, and
this note). Each new check fails on `main`'s five scripts and passes on the branch's: on a copy of the game with
`main`'s `biathlon.gd`, `ride.gd`, `rivals.gd`, `judging.gd` and `scoring.gd`, `test_biathlon.gd` finds 7 writes to the
race's fields in `ride.gd` (the branch's `git grep` finds none in `scripts` or `tools`) and counts 0 falls of 2,
`test_events.gd` counts 1 replayed hit of 4, and `test_resort_events.gd` keeps 7 sets of Queens' lines after five starts
and reads Brennan's through a freed strip, its rays meeting the new one 3 times of 3; `main`'s `stance()` past the
second bout is an out-of-bounds read. The per-frame check that the ride is on the mat exactly while the race is (84,028
frames) passes on `main` too: the mirror held by convention, and the check now keeps it. `tools/ride_trace.sh diff`
reads all 12 traces the same, recorded before the first script edit and again on 64fc89c and on 31fc455, and the 46
steps `gate_steps.py` names passed on 31fc455 in 3,730 s. The figures that moved: each biathlon result now names its
falls ("no falls"), and the Queens cross on the board in `test_resort_events.gd`, which now rides the lines read for the
ski run before it (13th, knocked down in its quarterfinal, for 9th); none moved in `test_rivals.gd` or `test_events.gd`.
The ride review's findings are answered in the PR.
