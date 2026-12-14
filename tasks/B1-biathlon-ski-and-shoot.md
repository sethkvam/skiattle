# B1: Biathlon: ski and shoot

State: closed
Lane: Game mode
Needs: L1
Branch: t3/3e1c8e58

## Task

*Owner: "sniper rifles", as biathlon.* Add biathlon as an L1 event with its own format. Ski a loop, stop at a range,
and shoot five targets at 50 m, prone and standing. Each miss sends you round a penalty
loop. Use the IBU rules for distances, target sizes (prone 45 mm, standing 115 mm) and
the 150 m penalty loop, and cite them. Aim sways with the rider's heart rate, which rises
with recent effort (skating, climbing, speed) and falls while you hold still; breathing
steadies it for a moment. The rifle rides on the skier's back and comes off at the mat.
Choose the first range site and justify it: flat, open, a clear 50 m sight line, on or
next to an existing run. A park in the city or a flat at a ski area base both work.

## Touches

`ride.gd` (mode, HUD), `events.gd` (medals by time), `events.json`, new `biathlon.gd` (with the range and rifle models, built in code), new `test_biathlon.gd`, new `pipeline/biathlon_range.py`, `tools/validate.sh`, a heart-rate value read from the rider (read only; leave rider physics to the Rider lane).

## Done when

- [x] A headless test fires scripted shots and scores hits and misses against the target geometry.
- [x] Sway amplitude rises after a hard climb and settles at rest, at a rate set by a cited heart-rate recovery figure.
- [x] Each miss adds one penalty loop that the course enforces.
- [x] A biathlon run finishes under the autopilot with scripted shooting.

## Comments

- 2026-11-01: closed by this PR. `57a7cba` adds the event, `8e2f1d2` answers the ride review, and
  `tools/test_biathlon.gd` (in `tools/validate.sh` city and all) checks all four boxes: shots at 22 and
  23 mm off a centre prone, 57 and 58 mm standing; 86 % of maximum heart rate to 67.0 % in 27.9 s at rest,
  sway rms 23.8 to 18.6 mm prone and 63.0 to 40.5 mm standing; 2 misses owe 2 laps of 149.8 m that can't be
  skipped; the run finishes under the autopilot on skis in 460.1 s and on the board in 408.9 s. The full
  gate passed on the branch merged with `main` at `33d6acc` in 1194 s: city 10/10 and the event courses on
  both riders, Baker 38/38, Stevens 75/75, Crystal 139/139 on both. Nobody has seen the range, the rifle or
  the view down the sights, which need a display: the PR says what to look at. Range site: Hiawatha
  Playfield, justified in the README's Biathlon section.
