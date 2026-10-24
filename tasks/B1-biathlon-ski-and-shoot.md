# B1: Biathlon: ski and shoot

State: open
Status: blocked
Lane: Game mode
Needs: L1
Branch: -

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

`ride.gd` (mode, HUD), new `biathlon.gd`, new range and rifle models, a heart-rate value read from the rider (read only; leave rider physics to the Rider lane).

## Done when

- [ ] A headless test fires scripted shots and scores hits and misses against the target geometry.
- [ ] Sway amplitude rises after a hard climb and settles at rest, at a rate set by a cited heart-rate recovery figure.
- [ ] Each miss adds one penalty loop that the course enforces.
- [ ] A biathlon run finishes under the autopilot with scripted shooting.

## Comments
