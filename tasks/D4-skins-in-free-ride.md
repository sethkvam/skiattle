# D4: Skins in free-ride

State: closed
Lane: Game mode
Needs: D2, R2
Branch: night/D4-skins-in-free-ride

## Task

D2 built skins and the change-over ahead of R2, at the owner's word, and left free-ride's end of it
to wire. A plain run allows T today; a free-ride should, and should be able to start on skins at a
bus stop, "from the bus stop up to runs no lift reaches".

1. R2's mode sets `ride.tour_allowed = true` as it starts and `false` as it ends, unless it runs with
   `active_event` empty, which a plain run does and which already allows T.
2. If R2 doesn't ride in `State.RIDE`, add its state to the `ride_skins` line in `_unhandled_input`.
3. Starting from a bus stop (`maps.gd`) or the overlay, call `ride.tour_from(pos, facing)`. It places
   the rider on skins, and returns false and leaves it riding on a plank with none.
4. R2's reset off the map goes through `rider.place()`, which puts the rider back on its riding
   plank. Say so on the HUD, or put the skins back on after it.

**Two questions for the owner, from D2's numbers** (README, "Skins and the splitboard"):

- A rider stepping up on W gains 1,231 m/h on a 20° slope, and skins 314. Should the step-up be limited
  to short rises, so skins are the way up a long climb? That moves rides, so it belongs in the Rider
  lane with a ride review.
- At the cited pace 100 m of height takes 19 minutes of holding W. Should a free-ride skip the climb
  (a time lapse, or a faster `skin_rate`), or leave it real?

## Touches

`ride.gd` (the free-ride's start and end, the time on skins), `rider.gd` (the step-up's budget, off by default), `tools/test_free_ride.gd`, the README's
"Skins and the splitboard" limits. `rider.gd` and `ride.gd` mean a ride review (`AGENTS.md`).

## Done when

- [x] In a headless free-ride session, T changes over to skins and back, and a rider started by `tour_from()` at a bus stop walks uphill at the pace `test_rider_physics.gd` checks.
- [x] **The step-up budget.** In a headless free-ride with `tour_allowed` true, W steps up a 20° plane at T1's 1,231 m/h until the budget's height is spent, and past it the step-up gains no more height while skins still climb at 314 m/h; the PR states how the budget comes back. An event ridden into from the free-ride has no budget. `tools/ride_trace.sh diff` shows every gate ride's trace byte for byte the same.
- [x] **The time on skins.** In a headless free-ride, 100 m of height at 20° on skins takes much less real time than the 19 minutes of holding W, the PR gives the figure, the pace in simulated seconds still reads 314 m/h within `test_rider_physics.gd`'s 5 %, and the in-game clock counts the simulated time. Off skins, and in every gate ride, time runs as it did.

## Comments

### 2026-11-03

From the integration of today's PRs (`integration-2026-11-03`). Items 1 and 2 need no wiring: a free-ride rides in `State.RIDE` with `active_event`
empty, which already allows T. `rider.riding_profile()` now keeps a free-ride's own push through a change-over and a put-back, so item 4 is only what
the HUD says. T on foot does nothing, and F waits out a change-over (C1). Item 3, a start on skins from a bus stop or the map, still needs a way
to ask for it, and the owner's two questions stand, so this stays open.

### 2026-11-03: the owner's two answers

The owner decided both questions above, and the two new boxes check them.

1. **Step-up:** give free-ride a step-up budget behind `tour_allowed`, so skins matter without moving any gate ride. Stepping up at 1,231 m/h is T1's behaviour (`rider.gd:1067`, `CLIMB_V`), and gate rides stay untouched.
2. **The climb:** compress time on skins in free-ride while keeping the cited 314 m/h pace. So `skin_rate` stays, and the climb passes faster to the player.

What that means for the items above. Nothing but a test sets `tour_allowed` on `main`, because T didn't need it. The budget does, so item 1 comes back: the free-ride sets it as it starts and clears it as it ends, and an event ridden into from a free-ride clears it too. `test_runs.gd` frees the Ride node and rides the rider alone, so the rider's default must be no budget.

How to compress the time is the worker's to propose, and my reading of the owner's words is that the simulated pace and the physics stay and only the real seconds shrink. `Engine.time_scale` would do that by running more physics ticks a real second, at a cost nobody has measured, and it would also speed anything else running in the free-ride. The README's two known limits on this go when it lands.

### 2026-11-03: "compress time", confirmed

The owner confirmed the reading above: the simulated pace, the physics and the in-game clock stay the honest ones, and only the real seconds shrink. A climb of 100 m at 20° still reads 19 minutes on the in-game clock.

### 2026-11-06: from the implicit-state-machine audit

Two things for `tour_from()` and the free-ride's reset, from a read of how the free-ride places the rider.

1. **`tour_from()` must call `free_ride.settle(pos)`.** A gate counts as armed until the rider has been placed in it and
   left it (`free_ride.gd`'s `settle()` and `gate_entered()`; a gate missing from `_armed` is armed). The start
   (`ride.gd:2236`), the heli drop (`:2355`) and clicking back in (`:2402`) settle. The put-back after the map's edge, a
   sinking or R (`_free_ride_back()`, `:2284`) doesn't, which is a bug of its own: 8 of the 11 gated events have their gate
   at the run's start, where a put-back can land, so R there starts the event. A start on skins at a bus stop near a gate
   would do the same. Placing through one function that always finds the floor and settles would close both.
2. **A put-back mid change-over ends it too.** `rider.place()` takes the skins off and clears the change-over
   (`rider.gd:358-362`), so item 4's HUD line should also cover a rider put back while changing over, not only one on skins.

### 2026-11-07: closed

Closed by `48ccae2`, `615ee33` and `0fa788d`, with this note. Each box is checked headless in `test_free_ride.gd`'s Skins section.

1. **T and a start at a bus stop.** T on South Michigan Street changes over in 2 s and back, onto the free-ride's own 6.8 m/s push. The menu's
   **On skins**, picked at the Spring Street stop's mark, starts there on skins and offered the bus. Walking 20 s up the steepest clear way
   (3–8° along the plank) it covered 11.59 m against Munter's 11.58 for each frame's pitch. A rider who boarded the bus from Stevens on skins
   arrived on them and walked 11.60 m against 11.59. Both starts go through `tour_from()`, which now settles the gates: on skins in the Admiral
   Way cross's gate, nothing starts.
2. **The step-up budget**, `STEP_UP_M` = 10 m, a choice, on a 20° plane over the map's origin. W steps up at 1,229 m/h against T1's 1,231 for
   9.99 m, then gains 0.099 m (the coast) in the next 10 s and nothing in the last 8, and the HUD says "No step-up left: T for skins". T there and
   skins climb at 314 m/h. **How it comes back:** riding down gives it back metre for metre, up to 10 m, and a new free-ride, the bus to another
   map and the ride on after an event start it full. A put-back, clicking back in, a change-over and the heli leave it as it is, and resting
   doesn't. An event ridden into from the ride clears `tour_allowed` and has no budget (`INF`): W stepped up 15.4 m in 45 s there.
   `tools/ride_trace.sh diff` between `3dad807` and `48ccae2`: all 12 traces (822 runs on the three planks, 42,950 s ridden) the same byte for
   byte. The later commits change `ride.gd` and the tests, and `test_runs.gd` frees the Ride node before it enters the tree.
3. **The time on skins.** 100 m of height at 20° on skins: 19:06.0 on the clock and of simulated time (Munter's 19:07.3), in 72.2 s of real
   time at up to 16 times, 314 m/h; the clock within 10⁻⁶ s of the ticks. `Engine.time_scale` alone lengthens the step (0.1333 s at 8,
   measured), so the lapse raises the ticks a second with it and each step stays 1/60 s. Stepping up, steering, the pause, the air and W let go
   ran at real time. Cost: 0.375 to 0.722 ms a tick headless at loads of 12 and 26.

The ride review (the `ride-reviewer` subagent) found the lapse kept up through a fall off a ledge and a put-back's HUD line lasting 40 real s at 16 times; both
fixed in `0fa788d` and checked. It also found that the walker (F) and the push up slopes under 9.8° climb unbudgeted. The walker is faster
than skins in simulated time on Seattle's 3× relief (900 m/h on a 20° slope), though slower in real time than skins in the lapse. Both stand in
the README's known limits as the owner's call. The gate: `tools/validate.sh --only` the 46 steps `tools/gate_steps.py` named for the branch at
`0fa788d`, merged with `main` at `3dad807`: `validate: partial, not the gate: 46 steps passed in 2413 s, load 20.33`. This note and the README's
figures reach only `tracker`, run again after them. Nobody has seen the On skins button, the HUD's `x16` or the lapse's feel at a display; none
of the boxes asks for it.
