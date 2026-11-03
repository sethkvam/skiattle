# S7: Street spot finder rules from the S6 recall table

State: closed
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
- [x] The S6 table is re-run with the new counts, and the city runs still ride 10/10.

## Comments

### 2026-11-02

First slice on `night/S7-street-spot-finder-rules-from-the`, with `da21b1d`. The table reads 23 found (S6: 20, 2
wrong dimensions, 1 missed), but row 13 finds one of Westlake's ledges and row 22 passes on its flag, not on a
measured height. The 66 plaza ledges are candidates: 27 follow a low structure on full-density returns, read by
eye, 16 are arguable and 23 aren't. The rule keeps to plazas, not S6's walkways (2,558 more lines; a sample showed
garden curbs, hedges and parked vehicles). S8 holds the second slice.

`ride-reviewer` read `da21b1d` and found no ride defect. The city rides 13/13 on both profiles with no new falls or
hits. The main checkout's Baker predated K2, at 38 courses against a baseline of 44, so this worktree rebuilt it
with PR #44's recipe to pass the gate. The main checkout has since rebuilt Baker, at 45 courses with K3. It still
needs this branch's spots.

What a person should look at: `capture.gd -- --spots` for Westlake's ledge, and the plaza ledges beside photographs.

### 2026-11-03

Closed. PR #48 merged this work (`da21b1d`, `b7a6238`, `109e4c1`; merge `5862f2f`) with all 3 boxes ticked, on the
checks in the note above, but the closing edit was left out of it, so the task stayed open as `ready-for-agent`. The
`dispatcher-lanes` PR makes that edit.
