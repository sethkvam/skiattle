# X1: Ghosts and rivals

State: closed
Lane: Game mode
Needs: B1, L1
Branch: night/X1-ghosts-and-rivals

## Task

Record every run and race your best as a ghost. Then add rivals: autopilot riders on
racing lines faster than the autopilot's current limits (6 m/s² and 26 m/s), with an
SSX race finish order. Rivals take the plain autopilot's place in L1's cross heats of 4
(FIS ICR 5102.1.2.1). As in SSX Tricky, a rival you knock down rides harder against you in
later events.

## Done when

- [x] A recorded run replays deterministically within 0.1 m at `--fixed-fps 60`, and three rivals finish each city run without a wall hit.
- [x] A 16-rider cross on Admiral Way runs from qualification to its final with rivals and no wall hit.

## Comments

- 2026-11-03: closed by this PR. `b61a9c8` adds ghosts and rivals, `9063c27` keeps a rival's run-in to water on the plain
  autopilot's plan, and `a6a68e1` answers the ride review. The strict `tools/validate.sh` passed at `a6a68e1`, merged with
  `main` at `3d65d92`, in 1507 s at a load of 7 to 10: city 13/13 on both riders, Baker 45/45, Stevens 75/75, Crystal
  139/139 on both. Later commits change only the README, this file and two comments' timings.
  - First box, `tools/test_rivals.gd`: replayed from its file 0.0000 m off the ride it recorded, drawn on a second ride
    0.0001 m off, and the same inputs through the physics on a newly loaded map 0.0000 m off, over 6,634 frames. Kai, Ines
    and Wren finish all ten city runs with no wall hit. That is with the rider passing through them. With touches on,
    nine runs have no knock and no hit, and on First Hill the rider knocks Wren down at 622 m and Wren then loses 4.8 m/s
    on the face at 629 m (README, Known limits). The owner may want the box read either way.
  - Second box, `tools/test_events.gd`: all 15 rivals ride the qualification, and the rider rides its quarterfinal,
    semifinal and big final against three rivals each, with touches on and no wall hit by anyone. Heats the rider isn't in
    go by qualification time and form, so they aren't ridden.
  - Nobody has played against the rivals or seen a ghost's see-through figure: the PR says what to look at.

### 2026-11-03, the owner's decision

**Box 1 is accepted as ticked, from races where the rider passes through the rivals.** The box measures how the rivals ride, which
the touches-off races isolate; with touches on, Wren took a 4.8 m/s hit on First Hill after the rider knocked it down. The rivals
step keeps its zero tolerance for hits as it stands. A ghost now races the fastest of the matching category (`scripts/bests.gd`).

### 2026-11-03: the integration's gate

`tools/validate.sh` on `integration-2026-11-03` at `475df7a`, merged with `main` at `e538640` (#70, docs only): `validate: ok (all)` in 1,783 s, at a load of 4 to 7.5, alone on the machine, on the rebuilt data, F1's James Street among it, with no rival hitting a wall in the ten races or the cross.
