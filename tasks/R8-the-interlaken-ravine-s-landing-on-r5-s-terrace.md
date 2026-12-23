# R8: The Interlaken ravine's landing on R5's terrace

State: open
Status: ready-for-agent
Lane: City map
Needs: R7
Branch: fix/R8-interlaken-terrace-landing

## Task

R7 swept the start height (0.05 to 0.50 m by 0.05, and 1.15 m) on the Interlaken ravine on F3's ground, on skis and the
board. Every start reaches R5's terrace at 516 m and lands there one of two ways: hard, 2.80–3.30 m EFH at 7.7–8.2 m/s,
or soft, 1.54–1.73 m at 9.1–9.6 m/s. Nothing lands in between. 6 of the 22 starts fall there (over 3.0 m): the skis from
0.10, 0.35, 0.45 and 0.50 m, the board from 0.35 and 1.15 m. From the game's start, 0.15 m, neither falls (the skis land
at 2.86 m, 5 % short of a fall, and the board at 1.73 m), so R7 closed with the README saying why the fall stays possible.
The run passes the ride test from every start: a fall the rider gets up from is allowed.

What R7 found (its comments have the probes):

- The rider reaches the footway's last pitch, 509–512 m, at about 10.6 m/s, 1.6–2.2 m outside the line's bend. The
  pitch steepens there from 40° to 50° at 3×, as the returns do (R5 left it ungraded on purpose), and the rider leaves
  the snow.
- It lands on the terrace's kink below. About (552122.8, 5276059.0) the ground is 29°, and it lands soft; about 0.6 m on,
  at (552123.4, 5276059.5), it is 16.7°, and it lands hard. A few decimetres of flight decide which, and the start
  state is enough to move them.
- The autopilot reads no lip there: through the flight its probe shows none. Its cap over the pitch is 7.3–9.6 m/s
  against the 9.8–10.8 m/s the rider carries; it brakes only above the cap plus `BRAKE_SLACK` (1.5 m/s), and on 40° the
  brake can't hold anyway (34° at most: `mu_brake` and `mu_glide`, 0.685).
- The hard landing is what slows the rider for the steps down to East Interlaken Boulevard (R5). A grade over the landing
  zone, (552119.0, 5276059.8) to (552124.5, 5276061.0), took the hard landing away and moved the falls to the steps:
  529 m (tilted) and 543 m (3.3–4.2 m EFH) on 13 of 22 starts, and the skis from 0.40 m hit a trunk at 544 m at 7.7 m/s,
  which fails the ride test.
- The autopilot braking with no slack (rather than `BRAKE_SLACK`, 1.5 m/s) wherever the pitch is steeper than the brake
  holds left 4 of 22 starts falling, on hard landings of 2.71–3.13 m.

So the landing needs a ground that lands every start the same way and still slows the rider for the steps, or a line
that meets the pitch where the rider is (inside the bend), or an autopilot that reads the steepening as a lip at the
speed it reaches it. Each is a guess until a sweep shows it.

**The owner's call (2026-12-16): change the terrain.** Fix it in the ground: a grade over the footway's last pitch and
R5's terrace that lands every start the same way, and still slows the rider for the steps below. Leave the line and the
autopilot as they are. R7's one grade over the landing zone alone moved the falls to the steps, so sweep the grade's
extent and profile, from the pitch at 509 m to the steps at 529–544 m, with R7's start heights.

## Touches

`pipeline/51_runs.py` (the Interlaken ravine's grades), with the city rebuild its PR names. It moves a ride:
`make rides` and the ride review.

## Done when

- [ ] The Interlaken ravine rides with no fall on either profile from every start height of R7's sweep (0.05–0.50 m and
  1.15 m), or the README says which starts still fall and why.
- [ ] `tools/validate.sh quick`, `make rides` and the ride review pass.

## Comments

### 2026-12-09

Filed from R7. `needs-triage`, so the dispatcher waits for the owner. R7's sweep rode a copy of `test_runs.gd` made at
run time with two edits: `rider.place(course.start_at(0.0), …)` became
`rider.place(course.point_at(0.0) + Vector3.DOWN * (Course.LINE_OVER_M - h), …)` for the start height `h`, and the
results' `"falls": falls, "slides": slides}` gained every landing, `rider.landings` with `course.locate(l.pos).s`, `efh`,
`speed` and `result`. 11 heights on 2 profiles over 4 runs took 146 s at 4 jobs.

### 2026-12-16

Triaged by the owner: change the terrain, not the line or the autopilot. `ready-for-agent`, with **Touches** narrowed to
`51_runs.py`'s grades.

### 2026-12-22: the sweep on today's `main`

On `main` at 80b4593, on the Windows desktop, whose city was rebuilt from it first. The sweep rode R7's 11 heights on
both riders with R7's two edits to `test_runs.gd`, in a scene cut to 200 m round the run; from the game's start it gives
the full city's ride, tick for tick, on skis and on the board. Each cell is the hardest landing at 505–522 m, in m EFH.

| Start | Skis on `main` | Skis now | Board on `main` | Board now |
|---|---|---|---|---|
| 0.05 m | 2.74 at 516 m | none | 2.72 at 516 m | none |
| 0.10 m | 2.69 at 516 m | none | 2.75 at 516 m | none |
| 0.15 m (the game's) | 2.64 at 515 m | none | 2.66 at 516 m | none |
| 0.20 m | 2.73 at 516 m | none | 2.73 at 516 m | none |
| 0.25 m | 2.80 at 516 m | none | 2.93 at 516 m | none |
| 0.30 m | **3.21**, a fall | none | **3.10**, a fall | none |
| 0.35 m | 2.80 at 516 m | none | 2.67 at 515 m | none |
| 0.40 m | **3.15**, a fall | none | 2.73 at 516 m | none |
| 0.45 m | 2.84 at 516 m | none | 1.50 at 515 m | none |
| 0.50 m | 2.74 at 516 m | none | 2.81 at 516 m | none |
| 1.15 m | 2.72 at 516 m | none | **3.10**, a fall | none |

On `main` 4 of 22 fell and all but one landed hard. Now none falls and none lands there: the riders cross 516 m at
11.0–11.2 m/s on the snow and brake along the terrace to 7.9–8.1 m/s at 523 m. Their hardest landing on the steps is
0.71 m (0.68 m on `main`), and they finish in 64.45–64.68 s on skis and 65.20–65.50 s on the board, a spread of 0.3 s
against 2.4 s.

### 2026-12-22: what was wrong, and the fix

**The ledge was ours, not the lidar's.** R7 read the steepening at 509–512 m as the returns' own. Along the line it is,
but the riders come round the bend 1.3–1.6 m inside it, and there the ground was `groom`'s. The pitch's grade ended at line
point 256, 509 m, and the terrace beyond is a stretch `groom` levels, since the bank inside the bend stands over 1 m above it
4 m from the line. Between the grade's square end and that levelled band the grid stepped from 50.07 m at (552120, 5276058)
to 49.21 m at (552122, 5276058), where the ungroomed grid has 50.11 m and the returns 50.13–50.32 m. At 3× the skis went
from a 32° face to a 60° one there, at (552120.2, 5276058.2), and left the snow. Those two vertices are now 49.76 and
49.47 m.

The findings this started from hold. Of the returns within 2 m of the line only 8 lie at 510–516 m. A grade to 513 m fits
its returns about as well as the old one (a median 0.20 m off, 0.50 m at most, against 0.20 and 0.44 m). And R7's grade over
the landing no longer moves the falls to the steps: 0 of 22 on today's autopilot.

**So the pitch's grade now ends at line point 257, 511 m, where the terrace starts.** Its end was swept from 509 to 519 m
from the 22 starts, with R7's grade over the landing beside it; the README has the table (Vertical exaggeration). Ends at 509
and 515 m fall (4 and 5 of 22). Ends at 513, 517 and 519 m don't, but the riders land on the terrace, at up to 0.98, 1.17
and 0.78 m EFH. Only 511 m and R7's second grade leave no landing there, and 511 m has the gentler steepest face at the bend,
44° against 55°. Its top doesn't matter: from 2 m higher and from 2 and 4 m lower (points 248, 250 and 251) no start falls or
lands on the terrace either, so R5's stays. The change moves 51 vertices, by at most 0.31 m.

**How far it holds.** 96 more starts from 0.02 to 1.26 m: none falls (17 on `main`, up to 3.28 m). The autopilot's cornering
limit set to 4, 5, 7, 8 and 10 m/s², which brings the riders to 509 m at 9.4–11.8 m/s: none of 50 rides falls or lands on
the terrace, and none is over 2.1 m off the line (10 fall on `main`, 5 of 5 on the board at 10 m/s²). The snowskate, which
the gate doesn't ride, falls there either way: from all 11 starts on `main`, 4 of them failing the ride test, and from 10 of 11
now, 6 of them failing. It reaches the pitch at 15 m/s, past what its brake holds, and leaves the terrace's edge at 543–548 m.
