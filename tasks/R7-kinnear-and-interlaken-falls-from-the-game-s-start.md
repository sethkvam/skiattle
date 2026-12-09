# R7: Kinnear Park's and the Interlaken ravine's falls from the game's start

State: open
Status: ready-for-agent
Lane: City map
Needs: F3
Branch: night/R7-kinnear-and-interlaken-falls-from-the-game-s-start

## Task

On 2026-11-23 `test_runs.gd` started its rider where the game does, 0.15 m over the snow (`Course.start_at()`), instead
of 1.15 m (branch `start-at-the-games-height`). Every ride moved and none failed. But two city runs now fall where they
didn't, on landings whose EFH swings by 1.5 m with the start state:

- **Kinnear Park to Elliott Avenue, at 269 m, on skis:** 3.2 m EFH, and the Kinnear Park slopestyle, which starts on the
  same line, falls there too. From the old start the landing nearest 269 m was 1.63 m at 263 m; the board now lands there
  at 0.40 m. The board instead falls at 799 m (3.3 m), where its landing went from 2.68 m to 3.34 m and the skis' from
  1.18 m to 2.88 m.
- **The Interlaken ravine, at 516 m, on the board:** 3.2 m against 1.7 m from the old start. This is R5's terrace, where
  the skis' landing went the other way, 2.9 m to 1.7 m. R5 closed with no fall on either profile from the old start; that
  doesn't hold on the board from the game's.

The ride review of the start change read these as the start state re-rolling lips whose landing is unstable, not
landings that sat near the 3 m of a fall. A sweep of start heights (0.05 to 0.50 m, and 1.15 m) on Kinnear Park,
Interlaken and Pike Street, on both profiles, would show how far each landing swings. The reviewer's script for it is in
the review's thread; it wasn't run.

Find out, for each, whether the line or `groom` leaves a lip the autopilot can't hold steadily (as R5's shelves were), or
the autopilot's lip handling is the unstable part (tasks I12 and I18). Then fix the one that is wrong.

## Touches

`pipeline/51_runs.py` (the lines and `groom`) for a line or a grade, with the city rebuild its PR names; or
`game/scripts/autopilot.gd` for the lip handling. Either can move a ride: `make rides` and the ride review.

## Done when

- [ ] The start-height sweep's results for the three runs are in this task's comments.
- [ ] Kinnear Park to Elliott Avenue and the Interlaken ravine ride with no fall on either profile from the game's start, or the README says why a fall stays.
- [ ] `tools/validate.sh quick`, `make rides` and the ride review pass.

## Comments

### 2026-11-23

Filed from the ride review of the start change. `needs-triage`, so the dispatcher waits for the owner.

### 2026-12-06

Triaged by the owner: ready for an agent once F3 has merged. Both runs are in F3's table of shelves that `groom` leaves
at the ends of its levelled bands: Kinnear Park to Elliott Avenue has one at 794 m, 5 m before the board's new fall at
799 m, and the Interlaken ravine at 506 and 529 m, either side of R5's terrace at 516 m (R5 graded those four). F3 gives
the bands' ends a blend and re-rolls every banded run, so these landings move with it. Run the start-height sweep on
F3's merged ground, and fix only what is still unstable there.
