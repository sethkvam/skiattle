# S4: Score, combos, boost and judging

State: open
Status: blocked
Lane: Game mode
Needs: S3, L1
Branch: night/S4-score-combos-and-boost

## Task

SSX-style. Each trick is named and scored, a chain lands as a combo multiplier, and the
boost meter fills from tricks and spends as extra tuck thrust in races. Add a **Trick**
variant of each run, scored instead of timed, with its best score kept next to the best
time. This is SSX Tricky's Showoff, with gold, silver and bronze at score thresholds.

Then judge L1's events the way `docs/GAME_LOOP.md` sets out.
- **Slopestyle and big air.** Six simulated judges each give a 0–100 overall impression
  (FIS ICR 3403). Drop the high and low scores (3403.2). Judges weigh difficulty,
  execution (S3's landing angle and EFH), amplitude (height, and landing in the sweet
  spot), variety and progression equally. Big air counts the best 2 of 3 jumps, and those
  two must be different tricks (ICR 3502.3.1).
- **Freeride.** Score it the Freeride World Tour's way.
  - Start each judge at 50.
  - Judge line, control, technique (carve against skid), fluidity, and air & style.
  - Apply the FWT's deductions: −1 a second stopped or side-slipping, −1 to −3 for a hand
    drag, −15 to −20 for a crash.

## Done when

- [ ] A scripted trick sequence produces a fixed score, boost is spent and refilled as specified, and best scores persist like best times (`test_ride_mode`).
- [ ] A scripted big air final scores the same every time from a seed, with the high and low judges dropped, and a repeated trick counts once.
- [ ] A scripted freeride run that stops for 3 s loses 3 points.

## Comments
