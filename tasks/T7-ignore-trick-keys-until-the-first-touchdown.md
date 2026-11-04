# T7: Ignore trick keys until the first touchdown

State: open
Status: ready-for-agent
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

- [ ] A flip key held from before GO through the drop lands clean, scores nothing and leaves the rider up, on the first start, Restart, R, a free-ride put-back and a bus trip, and pressing it again after touchdown turns the rider. The check fails on `main`.
- [ ] `test_rider_physics.gd`, on all three profiles: every trick input the gate covers is dead through the drop and past touchdown, and counts once pressed again; a real air before any touchdown keeps its tricks.
- [ ] `tools/ride_trace.sh record` before and after, on all three profiles: `compare` shows no run moved, and `diff` reads the traces byte for byte equal.
- [ ] `tools/ride_order.sh` reads 12 of 12.
- [ ] `test_events.gd`'s scripted tricks keep their results.
- [ ] `_dirty()` fails on a variable type it doesn't know, shown by adding one.
- [ ] The strict, whole `tools/validate.sh` ends `validate: ok`, with no baseline lowered and no limit loosened.
- [ ] The `ride-reviewer` read it and the PR answers each finding.

## Comments

### 2026-11-04

Filed from the owner's decision on #81's review, decision 1.
