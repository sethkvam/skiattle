# S4: Score, combos, boost and judging

State: closed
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

- [x] A scripted trick sequence produces a fixed score, boost is spent and refilled as specified, and best scores persist like best times (`test_ride_mode`).
- [x] A scripted big air final scores the same every time from a seed, with the high and low judges dropped, and a repeated trick counts once.
- [x] A scripted freeride run that stops for 3 s loses 3 points.

## Comments

- 2026-11-03: built on `night/S4-score-combos-and-boost`, commits `11c0c94` and `965f4aa`, merged with
  `main` at `8c01e07`. `test_ride_mode.gd` checks the first box, and `test_events.gd` the second and third;
  both pass. The ride review ran on `11c0c94`, and `965f4aa` answers its findings.
- 2026-11-03: **open, as the parent asked: the strict gate has not passed.** Survival's "the cost of a
  tick at the cap" failed from load alone: 25.6 and 18.2 ms at the 99th percentile against a 2 ms budget, at
  load 32 on 12 cores, and the same failure shows in other workers' gates. Its other checks pass, and
  `survival.gd` and what `_budget` calls are untouched. Every other step passes, those after survival run by
  hand once each. What's left: a strict `tools/validate.sh` on a quiet machine; then set `State: closed`, drop
  this `Status:` and add the closing note (`tasks/README.md`, step 4).
- 2026-11-03: the owner's decisions on the review of PR #53, and the owner accepted the other choices as they
  stand. `tools/validate.sh quick` and `test_events.gd` pass; the strict gate is still owed, so this stays open.
  - **Boosted best times keep a mark.** It is saved under `boosted: <run>` and shown on the result line and the
    run's button. The faster time stays the best, and the mark goes with it, because the mark stays true of the
    time it sits on. A boosted best does hide the unboosted one (README, known limits).
  - **Ground scores once.** After a rider goes back along the line, no hit counts until it takes off past the
    furthest point reached. It replaces "a kicker scores once" because it needs one number and also closes
    rails and flat jumps. Ridden forward down Kinnear Park's line, it reads 0.00 m back and voids no hit.
  - **A trick that crashed isn't landed.** It stays out of progression, the career's list and big air's earlier
    tricks.

### 2026-11-03: closed

Closed on `integration-2026-11-03`. `tools/validate.sh` on `integration-2026-11-03` at `475df7a`, merged with `main` at `e538640` (#70, docs only): `validate: ok (all)` in 1,783 s, at a load of 4 to 7.5, alone on the machine. The owner replaced S4's boosted mark with a clean best and an assisted best (`4b48d28`, `scripts/bests.gd`). Bear Pits' medals joined the judges' scale in `8dad21c`, and `test_events.gd` fails any judged event off it.
