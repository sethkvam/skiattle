# S7: Street spot finder rules from the S6 recall table

State: open
Status: ready-for-agent
Lane: City map
Needs: S6
Branch: night/S7-street-spot-finder-rules-from-the

## Task

`docs/STREET_SPOT_REFERENCE.md` (S6) checked 23 Seattle spots against `street_spots.json`:
20 found, 2 with the wrong dimensions, 1 missed. Fix the rules it names in
`pipeline/56_street_spots.py`, one at a time, and re-run the table:
- plaza ledges (Westlake Plaza): lidar surface minus ground on hard ground inside the
  walkway and plaza footprint, emitted as `ledge`;
- free-standing wall height (Freeway Park's 15.7 m): cap or replace the lidar median where
  a wall has no `height` tag and sits on a structure or under canopy;
- Howe Street's step count (257 against 388 published): compare the chain with OSM's
  flights before touching `LANDING`.
The flat bar, gap, wallride, bank to wall and roof drop rules in that document's last
section are the second slice, if this one passes.

## Touches

`pipeline/56_street_spots.py`, `docs/STREET_SPOT_REFERENCE.md`, the README's street spots row.
The spots feed `spots.gd` and the ten city runs, so a changed spot count can move a ride:
run the city's ride check and have the ride reviewer read it.

## Done when

- [x] Westlake Plaza's ledges are found within 80 m, as a `ledge` of 0.25 to 1.2 m.
- [x] Freeway Park's biggest wall is under 3 m, or flagged unverified.
- [ ] The S6 table is re-run with the new counts, and the city runs still ride 10/10.

## Comments
