# S8: Street spot rules for bars, gaps, wallrides and drops

State: open
Status: blocked
Lane: City map
Needs: S7
Branch: night/S8-street-spot-rules-for-bars-gaps

## Task

The second slice of S7. `docs/STREET_SPOT_REFERENCE.md`'s "Where the rules still miss" names a rule for
each spot kind the finder has none for; add them to `pipeline/56_street_spots.py`, one at a time, each
checked against full-density returns and with its count in the README:
- flat bars: `barrier=handrail` with a drop under about 0.3 m, split off from stair rails in `handrails()`;
- gaps: two walkable surfaces 3 to 10 m apart at a height step across a road;
- wallrides and banks to walls: a bank test that ends at a `walls()` or building line;
- roof drops: a low roof, 2 to 5 m up, with a walkway or open ground at its foot.

And S7's plaza ledges, which it left as candidates: 23 of its 66 aren't ledges, and the DSM can't separate
Westlake's long ledges from the fountain beside them. Read full-density returns over the plazas (344 areas,
27 ha, about 1 s each; cache them under `data/raw/`, as `64_verify_models.py` does) to confirm each line and
find those it misses. A share of low returns along the line of at least 0.25 keeps 25 of the 27 real ones and
8 of the 23 false, so it takes more than that one test. Sidewalks stay out unless the returns can tell a
ledge from a garden curb: S7's rule found 2,558 lines there.

## Touches

`pipeline/56_street_spots.py`, `docs/STREET_SPOT_REFERENCE.md`, the README's street spots row and section.
The spots feed `spots.gd` and the ten city runs, so a changed spot count can move a ride: run the city's ride
check and have the ride reviewer read it.

## Done when

- [ ] Each new kind has a count in `street_spots.json`, and a sample read against full-density returns, with its precision in the README.
- [ ] At least 20 of 23 sampled plaza ledges (`from: plaza`) follow a low structure on the returns, and Westlake's fountain ledges are found.
- [ ] The S6 table is re-run, and the city runs still ride 10/10.

## Comments
