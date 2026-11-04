# S8: Street spot rules for bars, gaps, wallrides and drops

State: open
Status: ready-for-human
Lane: City map
Needs: S7
Branch: night/S8-street-spot-rules-for-bars-gaps

## Task

The second slice of S7. `docs/STREET_SPOT_REFERENCE.md`'s "Where the rules still miss" names a rule for
each spot kind the finder has none for; add them to `pipeline/56_street_spots.py`, one at a time, each
checked against full-density returns and with its count in the README:
- ~~flat bars~~: out of scope, the owner's decision of 2026-11-03 (Comments);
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

- [x] Each new kind has a count in `street_spots.json`, and a sample read against full-density returns, with its precision in the README.
- [ ] At least 20 of 23 sampled plaza ledges (`from: plaza`) follow a low structure on the returns, and Westlake's fountain ledges are found.
- [x] The S6 table is re-run, and the city runs still ride 10/10.

## Comments

### 2026-11-03

Every new kind has a rule, a count and a sample in the README, the S6 table reads 23 found, and the city rides 13/13
on skis and on the board. The second box stays unticked because its check ran and missed:

- **18 of 23 sampled plaza ledges hold one level top, under the bar of 20.** Two more are arguable and counted false,
  as the script's stated test says, so counting them is a choice for a person to make, not a reading. The rule was
  tuned on earlier draws that held at least 18 of the 23, so the figure is more likely high than low.
- **Westlake's fountain row is found, 14.2 m at 0.57 m, as S7 described, but on the returns it's blocks about 0.7 m
  long every 2 m, not one ledge.** The sample counts it false, and the other side of the fountain isn't found. So
  the second half of the box is true only of what S7 could see. The rule also loses S7's curved seat wall there.

What a person should look at: photographs of Westlake's fountain, to say whether that row is what the listings mean by
long granite ledges, and whether 18 of 23 will do or the rule needs another pass. The misses left are terrace
edges, half lines and rows. Flat bars read 0 of 5, for reasons in the reference document, and may not be worth a rule.

**The gate passes:** `tools/validate.sh` at `21dd526`, merged with `main` at `617ba28`, in 1,274 s at load 6 to 10. On the
way it first failed at `wall_rides`, 31 wall sites set aside against a limit of 25, on S7's spots as on S8's. The cause
was the test, not the wall rule, and `87db45d` and `21dd526` fix it with no limit changed (README, Wall rides). The test
read `on_snow` a frame before a rider on the flat is on snow, and it took walls in order of height, so the count
followed which walls came first. It now reads 3 and 6 sites set aside on S8's spots, and 0 and 6 on the pre-S7 spots that
main's checkout still holds.

The ride reviewer read `d536c38` and `87db45d`, found no ride defect and no weakening of the gate, and its smaller
findings are answered in the PR.

For the owner: the limit of 25 is now 4 to 8 times what the test reads, and is unchanged. The Windows build's 28 sites
isn't checked here. Spot ids are places in a list, and this task moves them, which matters to saved finds (Q1).

### 2026-11-03, the owner's decisions, on `integration-2026-11-03`

**Flat bars are out of this task.** The rule is gone from `56_street_spots.py`, and the 5 it found stay the ordinary rails
they were, so no rider sees a change. Box 1 is judged on the kinds that remain: plaza ledges, gaps, wallrides, banks to walls and
roof drops. **The plaza ledges ship.** Box 2 stays unticked at 18 of 23, and the task stays open as `ready-for-human` until someone
checks photographs of Westlake.

### 2026-11-03: the gate

`tools/validate.sh` on `integration-2026-11-03` at `89b0d68`, merged with `main` at `ac05e57` (#70, docs only): `validate: ok (all)` in 1,783 s, at a load of 4 to 7.5, alone on the machine. `test_wall_rides.gd` read 3 and 5 sites set aside with F1's fix beside S8's, so the limit came down to 12 after the gate (`9f57aef`). Box 2 stays unticked at 18 of 23.
