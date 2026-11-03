# F1: Starts on the snow: Red Square, High Point and James Street

State: open
Status: ready-for-agent
Lane: City map
Needs: -
Branch: night/F1-starts-on-the-snow-red

## Task

Two of the ten hand-picked runs crash the rider in their first ten metres, and a third twice on
James Street, and the README's falls table hands all three to this lane (README, "Falls the autopilot
still takes", the rows whose "Fixed by" says City map):

- **Red Square to Husky Stadium** starts about 20 m over the snow and lands at 9.2 m EFH at 4 m.
- **High Point to the Fauntleroy ferry** starts on the High Point library's roof, 5.5 m over the
  ground, and lands at 5.7 m EFH at 9 m.
- **First Hill to Smith Tower** has two drops of 6 m in 4 m on James Street, at 593 m and 630 m, that
  land at 5.8 and 6.5 m EFH "at any speed".

A crash is anything over 3 m EFH and a clean landing 1.5 m or less (`rider.gd` EFH_CRASH and EFH_CLEAN;
McNeil, Hubbard and Swedberg 2012, cited in `docs/GAME_LOOP.md`). A first-time player who presses the
Red Square run's key is on the ground before the count's "GO" has faded. Move the two starts onto the
snow in `51_runs.py` (the start waypoint, or the first point's height), or keep High Point's as a drop
only if it lands under 1.5 m EFH; ease James Street's two drops by moving the line or by levelling the
ground across them the way `groom` in `50_export_engine.py` levels a line, and say which. The fall at
192 m on Volunteer Park is the rider's (the body's tilt), not this lane's.

## Touches

`pipeline/51_runs.py` (the three runs' waypoints), `pipeline/50_export_engine.py` only if the grooming
changes, `game/seattle.tscn` (rebuilt), the README's falls table and its Playing section.

## Done when

- [ ] `test_runs.gd` on skis and on the snowboard reports no fall in the first 50 m of Red Square and of High Point, and the hardest landing in each run's first 50 m is at or under 1.5 m EFH.
- [ ] First Hill to Smith Tower rides with no fall between 580 and 640 m on either profile, and no new fall anywhere on the run.
- [ ] The city still rides 13/13 on both profiles, the other ten courses' ride traces are unchanged (`docs/OVERNIGHT.md`, "Review"), and the `ride-reviewer` has read the diff.

## Comments

- 2026-11-03: filed by the backlog audit (branch `backlog-audit-2026-11`) from the README's falls table, which names this lane as the fix for all three.
