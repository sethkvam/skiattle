# W1: Web slinging

State: open
Status: ready-for-human
Lane: Rider
Needs: -
Branch: night/W1-web-slinging

## Task

*Owner idea: "spiderman web slinging"* (`OWNER-TODO-THOUGHTS.md`, the one line of that file no task
has taken). A web to a building, a swing under it, and a release that keeps the speed. The city's
towers are stretched up to 2× (README, Vertical exaggeration), so downtown has the height for it, and
the Space Needle, the Great Wheel and the stadium roofs are the anchors a player will try first.

- **The shot.** Hold a key (and a pad button) to shoot a web at the nearest building face in a cone
  30° wide, up to 60 m out and at least 10 m above the rider (game values; say so), by a ray against
  layer 1 that ignores the terrain; a miss does nothing. The web shows as a line.
- **The swing.** A rope: while the rope is taut it pulls the rider along its line and does no work, so
  the swing is a pendulum under gravity and the rider's own air drag (`rider.gd`), and the skis in the
  air take no steering. On the snow the web only pulls: a skier can be towed up a hill by a web to a
  roof, at the cost the rope's angle gives.
- **The release.** Let go and the rider flies with its velocity; the landing is measured like any
  other (S3's EFH), so a swing let go at its bottom is a fast, soft exit and one let go high is a
  crash. The autopilot never shoots.
- It is a rider state beside grinding and wall riding, so it leaves every ride trace unchanged while
  the key is never pressed, and it belongs to the Rider lane.

Cite the pendulum's energy balance and the drag used; the ranges are game values. The 2004 Spider-Man 2
game is credited with attaching webs to buildings rather than the sky, which is why this needs a
building.

## Touches

`scripts/rider.gd` (the web state, the rope), `scripts/ride.gd` (the key, the web's line, the HUD),
`tools/test_rider_physics.gd`, the README's Playing section. The rider means a ride review
(`AGENTS.md`).

## Done when

- [x] `test_rider_physics.gd` swings the rider on a 20 m rope under gravity alone: its speed at the bottom is the drop's within 2 %, the rope does no work (the speed along the rope is 0 within 0.01 m/s each frame while it is taut), and a release at the bottom keeps the speed within 0.1 m/s.
- [x] The same test shoots a web at a test wall 40 m out and 20 m up and tows a stopped rider up a 20° slope toward it; a shot into nothing changes nothing.
- [x] In the city, a scripted swing downtown onto a roof lands and the rider rides off the roof; every ride trace is identical to `main`'s on all three profiles.
- [ ] A person plays it and answers the feel questions below: the owner asked for fun as well as correct, and no headless check can say that.

## Comments

- 2026-11-03: filed by the backlog audit (branch `backlog-audit-2026-11`).
- 2026-11-03: boxes 1 and 2 are `test_rider_physics.gd`, in the gate, on all three profiles. Box 3 is `test_web.gd`, in the gate's city mode: from First Hill at 24 m/s it lands clean on a roof 12.4 m over the ground and rides 87 m and off its edge on skis, 85 m on the board and 80 m on the deck. Its other half is `tools/ride_trace.sh`: `main` recorded at `3d65d92` from a frozen copy, this branch's hooks from another, all 12 traces byte for byte the same (816 rides, 42,046 simulated seconds). `rider.gd`, `ride.gd`, `rider_figure.gd` and `autopilot.gd` are unchanged since that copy; `web.gd`'s later changes run only on a web.
- 2026-11-03: the box added above is the fourth. Open for two things. **The strict gate**: survival's tick budget failed under load 30 (3.195 ms at the 99th percentile against 2 ms), and every step after it passed by hand, so it needs a strict `tools/validate.sh` on a quiet machine. The figures are in the PR. **A person**, on these questions:
  1. A web held on usually ends against a wall: from the same starts on First Hill and Pike Street at 18 m/s, 116 of 168 against 24 of 168 with no web, since the anchor is on a wall and the arc reaches it after a quarter of a swing. Is letting go in time the game, or should the rule change (a wall ride taking the hit, or a higher anchor than the nearest)?
  2. T-Mobile Park's and Husky Stadium's roofs start 72 m and 90 m over the ground, so the task's 60 m can't reach them from the ground, though the task names them. Should the reach grow to about 90 m? Lumen Field's roof is reachable from only 9 of 1,088 places.
  3. Does the yellow dot show on screen at 15–45° up, and does the 30° aim feel right? The chase camera looks nearly level.
  4. Does the tow's pull (6 m/s² to 7 m/s) feel like a web or a ski lift?
  5. Is holding F comfortable while steering, and is a click of the right stick workable on a pad?
  6. Should a web work in events and on timed runs? It does now, and on a timed run going 60 m off the line still resets the rider, which cuts a long swing short. R2's free ride may be the place for it.
  7. Render `capture.gd -- --riders` for the `web` views: the hang and the arm are checked only by `test_rider_figure.gd` and a CPU drawing (`tools/figure_preview.py`).
- 2026-11-03: the ride review found no ride moved, and two defects in the new web, both fixed in `d49d695`. Its findings are answered in the PR.

### 2026-11-03: the owner's decisions, and the gate

`tools/validate.sh` on `integration-2026-11-03` at `475df7a`, merged with `main` at `e538640` (#70, docs only): `validate: ok (all)` in 1,783 s, at a load of 4 to 7.5, alone on the machine. The owner changed the held web and the reach, and kept webs in every keyed mode, with a clean and an assisted best (`87d9ccb`, `4b48d28`). Held along the line, a web now ends in a wall 47 times of 210 at 18 m/s and 93 of 210 at 24 m/s, where it was 116 of 168 and 156 of 168. At 95 m the stadium roofs stick from 5 m up, and from the ground still don't, as the cone tops out at 45°. It stays open for a person to play it.

### 2026-11-03: the reach

The owner has chosen a 130 m reach, up from the 95 m above. A separate PR makes that change, so nothing here does. By #73's figures a shot from the ground needs about 100 m for T-Mobile Park's roof and 126 m for Husky Stadium's at the cone's 45°, so 130 m should reach both; that PR's test is what shows it. This stays open for a person to play it.

### 2026-11-03: 130 m, measured

The reach is 130 m, a game value. `test_web.gd` now fails unless a shot from the ground sticks to both stadium roofs, which replaces the check from 5 m up. From the ground, T-Mobile Park's roof sticks 63 of 600 times (0 at 95 m), on ropes of 102–130 m, and Husky Stadium's 8 of 1,020 (0 at 95 m), on ropes of 109–129 m. Husky's is thin: all 8 start on ground 36–43 m up to the stadium's west, 4 of them under open sky, and none from under 36 m, since from its lowest ground 130 m at 45° clears the roof by about 2 m.

The held web barely moved, along the line from every 10 m of First Hill and Pike Street: 46 of 220 at 18 m/s and 95 of 220 at 24 m/s end in a wall, against 47 of 210 and 93 of 210 at 95 m. Turned 30° toward buildings it is still 241 of 276 and 253 of 276. A search at 95 m on the same code gave the old figures exactly, so the difference is the reach. `tools/ride_trace.sh` before and after: all 12 traces byte for byte the same (822 rides, 42,709 simulated seconds). This stays open for a person to play it, and question 2 above now reads: are 8 places enough for Husky's roof?
