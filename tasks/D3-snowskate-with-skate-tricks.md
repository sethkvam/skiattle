# D3: Snowskate with skate tricks

State: open
Status: blocked
Lane: Rider
Needs: D1, S3
Branch: build-d3
Model: claude-fable-5-1, effort high

## Task

*Owner idea: "snow skate with skate tricks".* A snowskate is a skateboard-sized deck on a
ski base, ridden without bindings; a bi-deck stands the deck on a short ski. Add it as a
third D1 profile, sized from the makers' published specs: one short plank, little edge
grip, pushed like a skateboard. Then skate tricks on top of S3's air: ollie, kickflip,
heelflip, pop shove-it, 360 flip and manuals, and grinds through S2 if it has landed.
With no bindings the deck turns under the rider: a landing is clean when the deck has
come round base down within about 20° and under the feet, and otherwise the rider lands
off it and S3's crash follows.

## Touches

a snowskate profile `.tres` and deck model; `rider.gd` (the deck's rotation apart from the rider's, the catch); S3's trick list, and S4's names if it has landed.

## Done when

- [ ] `test_rider_physics` passes for the snowskate.
- [ ] Headless tests land a kickflip clean (one turn about the deck's long axis, caught base down), count a kickflip that hasn't come round as a bail, and turn the deck 180° under a pop shove-it while the rider's heading holds.
- [ ] The autopilot rides the city's runs on it; report the count and the pitches it slides out on.

## Comments
