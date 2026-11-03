# W1: Web slinging

State: open
Status: ready-for-agent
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

- [ ] `test_rider_physics.gd` swings the rider on a 20 m rope under gravity alone: its speed at the bottom is the drop's within 2 %, the rope does no work (the speed along the rope is 0 within 0.01 m/s each frame while it is taut), and a release at the bottom keeps the speed within 0.1 m/s.
- [ ] The same test shoots a web at a test wall 40 m out and 20 m up and tows a stopped rider up a 20° slope toward it; a shot into nothing changes nothing.
- [ ] In the city, a scripted swing downtown onto a roof lands and the rider rides off the roof; every ride trace is identical to `main`'s on all three profiles.

## Comments

- 2026-11-03: filed by the backlog audit (branch `backlog-audit-2026-11`).
