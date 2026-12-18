# I29: A landing's pitch read past the face it falls down

State: open
Status: blocked
Lane: Rider
Needs: I19
Branch: -

## Task

Filed by I19 (2026-12-17). The autopilot predicts how hard a lip lands in `_flight_efh()`. It flies the rider off the lip
until the flight meets the snow under the line, then reads the landing's pitch from the two readings behind that place and
the one ahead, 1 m in all. Where the flight comes down at the foot of a face, the reading behind is still on top of the
face, so the pitch is the face's, and the snow the rider lands on reads far steeper than it is. At the foot of the Salish
Steps, 1.32 m down onto level snow, it read 53°, and a landing the rider took at 4.3–4.9 m EFH read as a soft one.

I19 reads the pitch past the face where the lip is a model's (`_model`), which moved one lip of the game's 280 courses,
Pike Street's at 2,074 m (8 to 4 m/s), and left the terrain's as they were. Read that way everywhere, the lips of 37 more
courses move, on skis (from I19's comparison of both readings' `_lips`, distance: old > new cap in m/s):

| Map | Courses | The most moved |
|---|---|---|
| Baker | 9 of 45 | Gunners Bowl (22 m: 9 > none, 38 m: none > 16, 47 m: 6 > none, 63 m: 3 > none), The Chute (225 m: 7 > 3), Pan Face (427 m: 6 > 5) |
| Crystal | 11 of 139 | Bear Pits (163 m: 7 > 24), Snorting Elk Bowl (31 m: 10 > 4), Northway Bowl (32 m: 6 > none, 54 m: 5 > 11), Penny Dawgs (161 m: 4 > 13) |
| Stevens | 12 of 75 | Out of Bounds Woods (564 m: 8 > 4), Meadows (45 m: 7 > 4), Tye Bowl (6 m: 12 > none, 196 m: none > 5) |
| Seattle | 5 of 21 | Kinnear Park's two lines (139 m: 7 > 3), Capitol Hill's fall line (five lips, 1,184–1,428 m), Interlaken ravine (541–569 m) |

Kinnear Park's two lines fall at 145 m on both profiles (task I26), off this lip, and Pan Face and Gunners Bowl fall too
(the README's falls table), so some of those falls may be this reading. It moves lips up as well as down, so it can trade
a fall for another: ride it before keeping it.

## Touches

`game/scripts/autopilot.gd` (`_flight_efh()`).

## Done when

- [ ] In `test_contracts.gd` the EFH the autopilot predicts off a drop in the terrain onto level snow is within 0.3 m of
  the rider's.
- [ ] `make rides` passes with no more falls than `main` on either profile; `tools/ride_trace.sh compare` names each run
  that changed, and the ride review is answered.

## Comments
