# R7: Kinnear Park's and the Interlaken ravine's falls from the game's start

State: closed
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

- [x] The start-height sweep's results for the three runs are in this task's comments.
- [x] Kinnear Park to Elliott Avenue and the Interlaken ravine ride with no fall on either profile from the game's start, or the README says why a fall stays.
- [x] `tools/validate.sh quick`, `make rides` and the ride review pass.

## Comments

### 2026-11-23

Filed from the ride review of the start change. `needs-triage`, so the dispatcher waits for the owner.

### 2026-12-06

Triaged by the owner: ready for an agent once F3 has merged. Both runs are in F3's table of shelves that `groom` leaves
at the ends of its levelled bands: Kinnear Park to Elliott Avenue has one at 794 m, 5 m before the board's new fall at
799 m, and the Interlaken ravine at 506 and 529 m, either side of R5's terrace at 516 m (R5 graded those four). F3 gives
the bands' ends a blend and re-rolls every banded run, so these landings move with it. Run the start-height sweep on
F3's merged ground, and fix only what is still unstable there.

### 2026-12-09: the sweep

On F3's ground (`main` at 4f24655; the main checkout's city data still lagged F3, so this worktree rebuilt it with
`make city FROM=50`), a copy of `test_runs.gd` started the rider at each height over the snow and kept every landing
(R8's first comment has the two edits). 11 heights on 2 profiles over the four runs took 146 s at 4 jobs. Each cell is
the hardest landing near the spot, in m EFH, with where it landed; a fall is over 3.0 m.

**The Interlaken ravine at R5's terrace, 516 m:**

| Start | Skis | Board |
|---|---|---|
| 0.05 m | 2.90 at 516 m | 2.85 at 516 m |
| 0.10 m | **3.05**, a fall | 1.68 at 515 m |
| 0.15 m (the game's) | 2.86 at 516 m | 1.73 at 515 m |
| 0.20 m | 2.82 at 516 m | 1.70 at 515 m |
| 0.25 m | 1.58 at 515 m | 2.82 at 516 m |
| 0.30 m | 3.00 at 516 m | 2.86 at 516 m |
| 0.35 m | **3.09**, a fall | **3.02**, a fall |
| 0.40 m | 1.69 at 515 m | 2.80 at 516 m |
| 0.45 m | **3.17**, a fall | 2.81 at 516 m |
| 0.50 m | **3.30**, a fall | 2.82 at 516 m |
| 1.15 m | 1.54 at 516 m | **3.03**, a fall |

Two landings and nothing between: hard, 2.80–3.30 m at 7.7–8.2 m/s, or soft, 1.54–1.73 m at 9.1–9.6 m/s. 6 of 22 fall.
Every ride passes (58.58–61.85 s); a fall the rider gets up from costs about 2.4 s.

**Kinnear Park to Elliott Avenue at 262–269 m** (the Kinnear Park slopestyle rides the same line and landed the same,
to the hundredth, from every start):

| Start | Skis | Board |
|---|---|---|
| 0.05 m | 1.90 at 267 m | 2.56 at 267 m |
| 0.10 m | 0.19 at 264 m | 0.00 at 265 m |
| 0.15 m (the game's) | 2.65 at 262 m | **3.19** at 269 m, a fall |
| 0.20 m | 0.70 at 263 m | 2.56 at 262 m |
| 0.25 m | 2.39 at 262 m | 2.40 at 262 m |
| 0.30 m | 1.92 at 267 m | 2.58 at 267 m |
| 0.35 m | 2.65 at 262 m | 2.40 at 262 m |
| 0.40 m | 2.39 at 262 m | 1.93 at 268 m |
| 0.45 m | 2.65 at 262 m | 2.40 at 262 m |
| 0.50 m | 0.68 at 263 m | 1.93 at 268 m |
| 1.15 m | 2.65 at 262 m | 1.93 at 268 m |

Anywhere from 0.00 to 3.19 m, and the board falls only from the game's start. The board's old fall at 799 m is gone on
F3's ground from every start (within 8 m of it only one landing, 2.50 m at 798 m on skis from 0.30 m). Times
153.97–155.95 s on skis and 159.68–164.93 s on the board.

**Pike Street to the piers** is steady: all 22 starts fall at 1,916–1,917 m off MarketFront's terrace (4.16–4.30 m, task
F4) and land 2.69–2.80 m at 2,029–2,030 m. On the Salish Steps at 2,061–2,068 m two starts fall where a nosing meets
the rider (task I19): skis from 0.50 m, tilted at 2,063 m (0.04 m), and the board from 0.20 m, 3.51 m at 2,066 m.
229.40–233.15 s on skis, 247.22–248.82 s on the board. Nothing here for R7.

### 2026-12-09: what's unstable, and the fix

**Kinnear Park: the ground.** Probed tick by tick from 0.10, 0.15 and 0.20 m, the board reaches the knee at 260.8 m (the
game's arc length, about 1.5 m behind `run_lines.json`'s) at 12.68–12.70 m/s every time, but on three different slopes of the
grid's triangles (the floor's normal 0.808, 0.887 and 0.669 up), so it leaves with vy -6.99, -4.83 and -9.29 m/s, and
that sets the landing. The line rides 7th Avenue West's east sidewalk (OSM 1125751412) at
195–285 m, and the lidar's ground there has no lip: between 255 and 277 m the 149 returns within 1 m of the line or 1–2 m
to its left lie a median 0.06 m under the chord between those two points of the line, at most 0.20 m off it (a
driveway's apron dips 0.16–0.18 m at 261.5–263 m). To its right the ground falls about 1 m in 4 m, not more than
`groom`'s 1 m, so the stretch was never levelled; the 2 m grid averages that bank in and stood up to 0.35 m under the
chord on the line (1.05 m at 3×). The autopilot's flight model along the line lands at about 0.5 m EFH; the board came
down 0.94 m to the line's right and 0.77 m under the snow beneath the line. So the hollow is the grid's, and the fix is
the ground's: a grade over line points 128–139 (255.2–277.2 m), 17.2 %, 27° at 3×, in `51_runs.py`. It moves 75
vertices within 5.9 m of the line, by a median 0.15 m and at most 1.35 m; `groom` levels 5,893 vertices with it (5,799
before).

Re-swept on that ground: from all 22 starts, Kinnear Park and the slopestyle ride with no fall and no landing within
10 m of 266 m on either profile. The hardest landing on the line is the steps' at 146 m, 2.05 m (2.06 m on the board
from 0.20 m), as before; times 153.90–155.68 s on skis and 159.53–160.32 s on the board. The Interlaken ravine and Pike
Street ride as they did, to the hundredth.

**The Interlaken ravine: neither, cleanly.** From 0.10, 0.15 and 0.25 m on skis and 0.15 and 0.35 m on the board, the
rider reaches about 511 m (the game's, 3.5 m behind `run_lines.json`'s) at about 10.6 m/s, 1.6–2.2 m outside the line's
bend. The footway's last pitch steepens from 40° to 50° at 3× there, as the returns do (R5 left it ungraded on purpose),
and the rider leaves the snow and lands on the terrace's kink: on 29° about (552122.8, 5276059.0) it lands soft, on 16.7°
about 0.6 m further, (552123.4, 5276059.5), hard. The autopilot reads no lip there; its cap over the pitch is 7.3–9.6 m/s
against the 9.8–10.8 m/s the rider carries, and on 40° the brake can't hold anyway (34° at most). Two fixes, each swept
from all 22 starts:

- A grade over the landing, (552119.0, 5276059.8) to (552124.5, 5276061.0): no landing at 516 m, but falls on the steps
  at 529 m (tilted) and 543 m (3.3–4.2 m) from 13 of 22 starts, and the skis from 0.40 m met a trunk at 544 m at 7.7 m/s
  and failed the ride test (442 s). The hard landing is what slows the rider for the steps (R5's finding). Reverted.
- The autopilot braking with no slack (rather than `BRAKE_SLACK`, 1.5 m/s) wherever the pitch is steeper than the brake
  holds: 4 of 22 still fall, on hard landings of 2.71–3.13 m. Reverted; it would also move every run with a steep pitch.

From the game's start neither profile falls on this ground (2.86 m on skis, 1.73 m on the board), so box 2 holds there,
and the README says why the fall stays possible from other starts (Known limits). R8 takes the landing.

### 2026-12-09: closed

Fixed on this branch: fc9f7a3 grades Kinnear Park's sidewalk on 7th Avenue West (`51_runs.py`, with `features.json`
from the rebuilt ground and the README), 51d373a files R8 for the Interlaken ravine's landing, 7362818 adds the sweep
above, and the PR's last commit answers the ride review. The worktree's city was rebuilt with `make city FROM=50` on the
grade (837 s, exit 0, 5,893 vertices levelled; `tools/check_scenes.py` ok). City traces on all three profiles against
F3's ground (`tools/ride_trace.sh compare` and `diff`): only Kinnear Park and the Kinnear Park slopestyle move, and the
other 19 courses ride as before on every tick; the board's falls in the city go from 8 to 6.

The checks, each run's last line:

- `tools/validate.sh quick`: `validate: ok (quick) in 89 s`.
- `make rides`: `validate: partial: 11 steps passed in 397 s` (the city 21/21 on skis and the board, the start check,
  every order the same, Baker 45/45, Stevens 75/75 and Crystal 139/139 on both); 486 s in all.
- `tools/validate.sh --only features,events,rivals`, for the slopestyle's built features, its event and the rivals'
  Kinnear Park race on the new ground: `validate: partial: 3 steps passed in 317 s`.
- The ride review (`ride-reviewer`): no ride defect, on skis or the board, alone or in sequence. It found nine figures
  in the README and the task files that no longer matched the branch's runs: the rivals' Kinnear race, the snowskate's
  Kinnear rows, the Interlaken landing grade's 13 (not 15) of 22, the board's 9 runs closest to a fall, 10 of 280 ski
  runs with a fall, the slopestyle's scripted trick run, the course widths' history, the snowboard sentence's 2 of 11,
  and this file's state. All are fixed in the PR's last commit.
