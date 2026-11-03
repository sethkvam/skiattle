# D2: Splitboard and skinning uphill

State: open
Status: blocked
Lane: Rider
Needs: D1, R2
Branch: night/D2-splitboard-and-skinning-uphill

## Task

Skin uphill at walking pace (cite a touring figure for a 20° slope), then a transition
that turns a splitboard into a board or puts skis back into ride mode. Useful in
free-ride and at the ski areas, from the bus stop up to runs no lift reaches.

## Done when

- [x] A headless test skins a 20° plane at the cited pace, and the transition switches profile without a speed jump.

## Comments

### 2026-11-03

Started from `main` at the owner's word while R2 is still open, because this check doesn't use free-ride. The box is
`test_rider_physics.gd`: 314 m/h up a 20° plane against the 314 Munter's sum gives, on a box and on a heightmap, and the
speed 0.000 m/s either side of the change-over with W held through it. README, "Skins and the splitboard".

Free-ride's end is a seam, `ride.tour_allowed` and `ride.tour_from()`. What is left to wire once R2 lands is in task D4,
with two questions for the owner: a rider stepping up on W climbs four times as fast as skins, and at the cited pace
100 m of height takes 19 minutes.

The ride review found a walker pinned on a 26° cell of First Hill, which no plane shows. It is fixed in `64834fe` with a
smaller safe margin on skins, and `test_ride_mode.gd` walks that spot.

Left open: the gate has not passed. Survival's tick budget failed under load, and the steps after it were run by hand, as
the parent's note of today asks. The parent runs a strict `tools/validate.sh` on a quiet machine. When that passes, set
`State: closed`, drop `Status:` and add a closing note here. Nobody has looked at the figure on skins at a display.
