# T7: Ignore trick keys until the first touchdown

State: closed
Lane: Rider
Needs: T4
Branch: night/T7-ignore-trick-keys-until-the-first-touchdown

## Task

Since T4 every start has the 0.18 s drop a first start always had, so a flip key held at GO crashes the rider at the gate (README, "What
rode before a ride", known limits). A restart used to skip that by accident. T4's second reviewer offered a small gate in the rider
(#81, decision 1), and on 2026-11-04 the owner chose it: ignore trick input until the first touchdown, so a held key can't crash a rider at
GO. Keys held through the drop don't count, and don't start a trick on the first frame after touchdown because they were already held: a
player presses again.

This covers each kind of start: the first start, Restart under the pause, R, a free-ride put-back and a bus trip. The drop itself, its
0.18 s and T4's `place()` stay as they are.

Two small follow-ups from T4's review go in the same PR, as separate commits: `_dirty()` in `test_rider_physics.gd` fails on a variable type
it doesn't know, and `tools/ride_order.sh`'s header says what its before-runs don't cover.

## Touches

`scripts/rider.gd` (the gate, and `place()` to arm it), `scripts/ride.gd` (the heli's door), `tools/test_rider_physics.gd`, `tools/test_free_ride.gd`,
`tools/test_heli.gd`, `tools/test_events.gd` (`TrickDriver`), `tools/ride_order.sh` (its header), the README's sections on tricks and on what rode
before a ride. The rider means a ride review (`AGENTS.md`).

## Done when

- [x] A flip key held from before GO through the drop lands clean, scores nothing and leaves the rider up, on the first start, Restart, R, a free-ride put-back and a bus trip, and pressing it again after touchdown turns the rider. The check fails on `main`.
- [x] `test_rider_physics.gd`, on all three profiles: every trick input the gate covers is dead through the drop and past touchdown, and counts once pressed again; a real air before any touchdown keeps its tricks.
- [x] `tools/ride_trace.sh record` before and after, on all three profiles: `compare` shows no run moved, and `diff` reads the traces byte for byte equal.
- [x] `tools/ride_order.sh` reads 12 of 12.
- [x] `test_events.gd`'s scripted tricks keep their results.
- [x] `_dirty()` fails on a variable type it doesn't know, shown by adding one.
- [x] The strict, whole `tools/validate.sh` ends `validate: ok`, with no baseline lowered and no limit loosened.
- [x] The `ride-reviewer` read it and the PR answers each finding.

## Comments

### 2026-11-04

Filed from the owner's decision on #81's review, decision 1.

Closed by `14c1f32` (the gate, its checks and the README), `61a7fc7`, and the two follow-ups from T4's review, `1ea1bf1` and `30d3f50`. The strict, whole `tools/validate.sh`
ended `validate: ok (all)` in 1811 s at `61a7fc7`, begun at a load of 1.55 with nothing beside it; no baseline moved and no limit changed. All 822 rides on all three profiles read byte for
byte as on `main` (`tools/ride_trace.sh diff`, 603 s and 600 s to record), and `ride_order` read 12 of 12 in 108 s. On `main` the new checks fail on all six starts, each a crash at the
gate. `test_events.gd` reads the same as on `main` but for the log's name, its own line numbers and a frame's milliseconds. The `ride-reviewer` found no defect that fails a run or buys a
pass, and the PR answers each finding. A heli's door keeps what it did, so a flip held through it still crashes on landing: the PR puts that to the owner.

Later the same day, after #82 merged as `b98d0d2`, the owner decided on the heli's door: the same rule as a start. On `night/T7-heli-door-and-judges-row`, `79caf90` holds a key already
down when the door opens dead until it's let go, and the fall stays a real air, in which a new press counts and can still crash. `5efb5de` reads the Judges row's three jumps off a fresh log: 72.25,
47.25 and 65.5. All 822 rides read byte for byte as on `main`, and the strict, whole `tools/validate.sh` ended `validate: ok (all)` in 1902 s at `79caf90`. An earlier whole run at the same commit failed once
at `sound`'s "effects muted" and didn't repeat in 23 runs; the PR says what that does and doesn't show. The `ride-reviewer` found no defect.
