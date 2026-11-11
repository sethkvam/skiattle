# D1: Rider profiles: ski and snowboard

State: closed
Lane: Rider
Needs: S3
Branch: night/D1-rider-profiles-ski-and-snowboard
Model: claude-fable-5-2, effort high

## Task

*Owner idea: "snowboard / split ski".* Move the rider's constants (drag areas, μ, edge
grip, brake, stance, planing area) into a profile resource, with a ski profile and a
snowboard profile. The board rides sideways: heelside and toeside edges with different
grip, a single plank's drag and wetted area, and a sideways-stance model. Add a rider
picker to the run menu. Every later rider task builds on these profiles. Give S3's tricks
the board's set: frontside and backside spins, and switch.

## Touches

`rider.gd`, new `rider_profile.gd` + two `.tres`, a board model, the picker in `ride.gd`. Coordinate with the Game mode lane on the menu.

## Done when

- [x] `test_rider_physics` passes for both profiles, including the check against free speed and the T1 check.
- [x] With each profile the city rides 10/10 and the ski areas hold T1's count.

## Comments

### 2026-10-24

Built on `night/D1-rider-profiles-ski-and-snowboard`. The rider's plank constants moved to
`scripts/rider_profile.gd` with `riders/ski.tres` and `riders/snowboard.tres`; the body stays in
`rider.gd`. The ski profile reproduces the pre-refactor ride traces exactly (`ride_test_out.json`
identical in every field for the city and the three ski areas, 262 runs). The board's numbers and
their sources are in the README ("Rider profiles"). Two of its first guesses failed the gate and
were revised with reasons: a wetted area of 0.25 m² sank the board 5 m short of Colman Pool's end
(Savitsky's lift law says a wider beam wets less, so it is the skis' 0.2), and a push cap of 5 m/s
cased the lip at 474 m on Tye Cliffs/Chutes (no source told it from the skis' 6, so it is 6); the
heelside grip is 8.5/s because 7/s put the board into a trunk on Out of Bounds Woods that the skis
graze. The board model is primitives, headless; the owner's `capture.gd` views are the visual check.
`tools/validate.sh`: ok (all) in 674 s on the branch merged with `main` at `53e1e3c` (J1's scene: the
city is 13 courses now, 13/13 on each profile; the ski areas 38/38, 75/75, 139/139 on each). The city
trace on skis is identical to main's rider on all 13 courses; the ski areas' traces were identical before
the merge, which left them untouched. Merged `main` again at `e9b4417` (L1's events, K5): a heat's other riders ride skis whatever the player
picked, set in `_add_other` and said in the README's Events limits; `validate.sh` keeps L1's events step
beside the two riders; `tools/validate.sh`: ok (all) in 775 s, and the ski traces are still identical to
main's rider on all 265 runs. Not done here: S4's scoring of the board's names (S4 is open), and the menu's picker shows only the
two profiles until D2 and D3 add theirs.

### 2026-10-24, closed

Closed by the Main thread: both boxes were ticked and `tools/validate.sh` passed when PR #22 merged
(`a948a46`). The look of the board is for the owner to ride: `capture.gd` takes its views with the rider
removed, so none shows the board. Merged into K4's Crystal, the board fails two double blacks on steep
ground that the skis pass; T3 is that work.
