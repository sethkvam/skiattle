# I7: Biathlon's race order, the rivals' lines and the judges' fresh ground

State: open
Status: ready-for-agent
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

- [ ] Headless, `grep` finds no write to a `Race` field outside `biathlon.gd`, and `State.SHOOT` follows the race's phase.
- [ ] Headless, a biathlon with an R and an off-the-lap put-back after falls counts every fall, and the result shows them;
      fails on `main`.
- [ ] Headless, five starts of Queens cross keep one set of its lines, and a cached line reads through the ground strip
      laid for the start that reads it.
- [ ] Headless, a replayed rail, wall ride and manual each count in `replayed`, as a replayed landing does.
- [ ] `tools/ride_trace.sh diff` shows the traced rides unchanged; the PR lists every figure that moved in
      `test_rivals.gd`, `test_events.gd`, `test_resort_events.gd` and `test_biathlon.gd`, and why; the steps
      `tools/gate_steps.py` names pass.
- [ ] The `ride-reviewer` read it and the PR answers each finding.

## Comments
