# Q1: The spot book: street spots as things to find

State: open
Status: ready-for-agent
Lane: Game mode
Needs: -
Branch: -

## Task

`docs/GAME_LOOP.md` makes the city's street spots the game's collectibles, "S1's spot book; SSX 3's
crystals" (section 3, the "Ten hours" table: "find half of the city's street spots" is one of the three
goals that open Stevens), as SSX 3 opens a peak at 30 % of its crystals [MAN-3]. S1 placed the spots as
colliders with their id and line as metadata (`scripts/spots.gd`); S2 and S5 report a grind's and a wall
ride's spot (`rider.gd`'s `grinded` carries `spot_id`, `wall_rode` its collider); and nothing records any
of it. There is no "found" anywhere: `grep -rn 'spot book' tasks docs game` finds only GAME_LOOP.

Build the book:

- A spot is **found** when the rider grinds it, rides its wall, or passes over its line on the snow
  within 3 m (the autopilot keeps within 2.4 m of a line: README, Street spots), on any run, event or
  free ride. The first find shows a line on the HUD with the spot's kind and its OSM name where it has
  one, and the running count.
- The book lives in the career file (`Events.Career`, `user://career.json`): the set of ids found and
  when. The run picker shows "spots found 12 of 1,858" and, on each run's line, how many of the spots
  within 25 m of it are found, so a player knows where to look.
- Only placed, rideable spots count (`rideable` true in the metadata; the README counts 1,193 of
  1,323 within the pitch limits), and a spot cut back from a run's line counts when its remnant is
  ridden.

The find is Q2's goal; this task only records it.

## Touches

`scripts/ride.gd` (the find, the HUD line, the picker's counts), `scripts/events.gd` (the career
file's `found` set), `scripts/spots.gd` (a lookup from a collider to its spot, if S2's doesn't serve),
the README's Street spots section. `ride.gd` means a ride review (`AGENTS.md`).

## Done when

- [ ] A headless test rides the autopilot down the Blaine Street Stairs' rail and the Admiral Way cross: the rail is found by the grind, every spot within 3 m of the cross's line is found by passing, the counts match a ray-cast count of the spots on those lines, and a spot found twice counts once.
- [ ] The found set is in the career file after the run and read back after a restart, and the picker's count shows it.
- [ ] `tools/validate.sh` passes with the ride traces unchanged on all three profiles: the book reads the rider and writes nothing to it.

## Comments

- 2026-11-03: filed by the backlog audit (branch `backlog-audit-2026-11`).
