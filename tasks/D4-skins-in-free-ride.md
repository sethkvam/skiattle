# D4: Skins in free-ride

State: open
Status: blocked
Lane: Game mode
Needs: D2, R2
Branch: -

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

`ride.gd` (the free-ride's start and end).

## Done when

- [ ] In a headless free-ride session, T changes over to skins and back, and a rider started by `tour_from()` at a bus stop walks uphill at the pace `test_rider_physics.gd` checks.

## Comments
