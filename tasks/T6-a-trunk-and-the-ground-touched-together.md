# T6: A trunk and the ground touched together

State: closed
Lane: Rider
Needs: T4
Branch: night/T6-a-trunk-and-the-ground-touched-together

## Task

T4 made a ride independent of what rode before it, on every run on skis and on the board. Three rides on the snowskate, which isn't in
the gate, still part: all of them at Stevens, by at most 1.4 m and 0.07 s, with no pass or fail changed. Ridden in the reverse of the
map's order, 819 of 822 rides on all three profiles keep their tick hash, and these are the other three:

| Run | Parts at | Most apart | Time | Alone against what |
|---|---|---|---|---|
| Orion | tick 131 | 1.36 m | 47.95 and 48.02 s | the same after Nancy's Backside; parts after Orion Chules |
| Parachute 2 | tick 676 | 0.05 m | 12.50 s | the same after Pegasus; parts after Parachute 1 |
| Winnie Chute 1 | tick 330 | 0.63 m | 18.25 and 18.27 s | parts after both Wild Katz and Winnie Chute 3 |

**What is shown.** Orion and Parachute 2 have the same position and velocity to the last bit on the tick before, and part by about
0.5 mm on the tick the capsule touches a tree trunk and the ground at once (`TreeCollision` and `Terrain3D` in one slide). The contact
normals differ by about 3e-5, and on the next tick the list of contacts can differ. Winnie Chute 1 parts on a tick of the same shape,
read from its velocity jump; its contacts were not printed. With the trees' colliders freed (`trees.clear()`) before each ride, Orion
and Parachute 2 read the same in all three orders. Winnie Chute 1 then matches alone after Winnie Chute 3, and still parts after Wild Katz.

**What is inferred.** The rider has nothing left to carry (T4's reset test), so the difference comes from the order Jolt meets two contacts
in. That order would follow the bodies' history: which tree cells `fill_now()` left standing and which it built. Nobody has read Jolt's
code for this, and Winnie Chute 1 after Wild Katz says the trees' cells are not all of it.

T4's one slide in `place()` moves a tie of the same shape. High Point alone comes down on the ferry's deck with two contacts on one mesh at
tick 38469 on the board. From there it parts from its ride on `main` by 1.6 mm at most, and on skis from tick 36720 by about a micrometre, with the
same time and falls. With `_forget_contacts()` empty, it keeps `main`'s hash on both; with the slide alone, with or without the mask of 0, it
doesn't. Nothing else differs in a first ride, so this is a clean case to read Jolt's order from.

Skis and the board have ridden no such contact in a way that shows, which is luck rather than a rule: a rider leaning on a trunk beside a
slope could part the same way on any run. So find the cause and decide. Rebuilding the cells at each `place()` costs a frame at each R,
so measure that first (`test_tree_collision.gd` times `fill_now()`). If nothing small makes the tie repeatable, say so in the README's
"What rode before a ride" and close this.

## Touches

`game/scripts/tree_collision.gd`, perhaps `game/scripts/ride.gd` (its `fill_now()` calls), `game/tools/test_tree_collision.gd`, the README's
"What rode before a ride". A change that can move a ride needs a ride review (`AGENTS.md`).

## Done when

- [x] Orion, Parachute 2 and Winnie Chute 1 on the snowskate keep their tick hash alone, in the map's order and in its reverse, or the README says why they can't and what it would cost.
- [x] `tools/ride_order.sh` still passes, and `tools/ride_trace.sh diff` shows every other ride unchanged or explained.
- [x] `tools/validate.sh` passes.
- [x] The `ride-reviewer` read it, if a ride moved, and the PR answers each finding.

## Comments

### 2026-11-03

Filed from T4. Its traces and the rides above are on T4's PR.

### 2026-11-09

Closed by the PR from `night/T6-a-trunk-and-the-ground-touched-together`. The cause is Godot's Jolt motion recovery, which pushes a
body out of each contact in the order its query meets them, and that order followed the static cells' history in the ground's
broadphase layer. `c5ed460` makes the cells kinematic and adds them asleep, and adds the tie check to `test_tree_collision.gd`;
`09d93b5`, `ce7aa65` and `1f67e28` give the README the cause, the costs and every ride that moved, and file T8. Rebuilding the cells
at each start costs about 1 ms and doesn't fix Winnie Chute 1 after Wild Katz, so it wasn't taken.

Checks, on the branch at `fcb7ad8` plus these commits: Orion, Parachute 2 and Winnie Chute 1 on the snowskate keep their tick hash
alone, in Stevens's order and in its reverse; each map in reverse keeps 821 of 822 rides (819 on `main`); `tools/ride_order.sh` 12 of
12; every ride against `main` in each map's order, 29 of 822 moved, 27 on a trunk-and-ground tick and Baker's banked slalom on skis and
on the snowskate on a ground-and-feature tick, no pass or fail changed; the gate `tools/gate_steps.py` names, 46 steps passed in
3714 s, `validate: partial`. The ride review found the banked slalom on skis now parts by order (64.62 s alone, 64.83 s last in Baker's
order; the same every way on `main`) and Silver Basin on skis gains a fall; both are in the README and the PR, and the first is T8's.
