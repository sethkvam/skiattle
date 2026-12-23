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
