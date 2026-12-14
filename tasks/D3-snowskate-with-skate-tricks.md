# D3: Snowskate with skate tricks

State: closed
Lane: Rider
Needs: D1, S3
Branch: build-d3
Model: claude-fable-5-2, effort high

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

- [x] `test_rider_physics` passes for the snowskate.
- [x] Headless tests land a kickflip clean (one turn about the deck's long axis, caught base down), count a kickflip that hasn't come round as a bail, and turn the deck 180° under a pop shove-it while the rider's heading holds.
- [x] The autopilot rides the city's runs on it; report the count and the pitches it slides out on.

## Comments

### 2026-11-01

The autopilot rides 6/13 of the city's courses on the snowskate; the README ("The snowskate") lists each failure. It
slides out 144 times: 82 with the slope taking the edge, on pitches of 19.8–52.9° (median 36°), and 62 in turns. The box
asks for the report, so no limit was loosened and no baseline added. Grinds wait for S2 and the scoring for S4: neither has
landed. The deck's look is for the owner to ride: it is primitives, built headless, and `capture.gd` removes the rider.

### 2026-11-01, closed

Commits `5a2aded` (the deck, the profile and the tests), `ffaab80` (the ride review's findings) and the merge of `main` at `33d6acc` (T2). `test_rider_physics` passes on all three profiles; `tools/validate.sh`: ok (all) on `e32238f`. Before the merge, skis and the board were identical to `main`'s rider on all 13 city courses, 13 runs each, in every field of the ride JSON. All three boxes were ticked when their checks had run.
