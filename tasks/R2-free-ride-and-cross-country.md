# R2: Free-ride and cross-country

State: closed
Lane: Game mode
Needs: X1
Branch: night/R2-free-ride-and-cross-country

## Task

*Owner idea: "cross country skiing / pushing off course".* A mode with no course: start
anywhere on the city or a ski area map, with no reset for leaving a line (falling off
the map still resets you to the nearest street or piste). Tune skating and poling on
the flat to real cross-country speeds; cite the figure. B1's heart rate should rise
with the effort. Add a map overlay with your position, run starts and bus stops. R3
reuses it. Free-ride is the loop's hub (`docs/GAME_LOOP.md`). The overlay also marks L1's
event gates, and riding into one starts its event.

## Touches

`ride.gd` (mode, overlay). Hand the skate tuning to the Rider lane as a profile value if D1 has landed.

## Done when

- [x] A headless test pushes on a flat street for 60 s and reaches the cited speed ±10 %.
- [x] A 5-minute free-ride session with the autopilot steering randomly never resets except off the map.

## Comments

- 2026-11-03: the owner approved starting this from `main` ahead of X1, because neither check uses its ghosts or
  rivals. Nothing here needed a seam for them, so `Needs: X1` stands only as the queue's order. C1 and R3 can stack
  on this branch: `MapOverlay.pick()` and `Places.marks` are their seams.
- 2026-11-03: `tools/test_free_ride.gd` (in `tools/validate.sh` city and all) has run both boxes at `93dbcc0`. 60 s of
  pushing on skis along South Michigan Street ends at 6.80 m/s, against Staunton et al. (2022)'s 6.8 m/s ± 10 %. Three
  5-minute wanders (Georgetown and West Seattle on skis, Stevens Pass on the board) reset once, off the map at Stevens.
  The first try raised `skate_max` in every mode, and Crystal's Northway Bowl then strayed 12.7 m off its line against
  the limit of 12, so the pace is `xc_skate_max`, read only in a free-ride. All 272 ski runs at this head match the old
  push in every field the test prints. The PR answers the ride review's findings.
- 2026-11-03: open because the gate has not passed. Survival's tick budget failed on both runs under load 29 to 48
  (5.850 and 6.568 ms at the 99th percentile on the second, against 2 ms), and the first run also hit the step's 600 s
  limit. `survival.gd` is unchanged here, and every other step passes (the PR has the table). Once a strict
  `tools/validate.sh` passes on a quiet machine, set `State: closed`, drop `Status:` and add the closing note.
- 2026-11-03: nobody has seen the map, its labels, the gates' banners or the street signs, which need a display. Start
  a free-ride from the menu and press G. Is the map readable, do the labels clear each other downtown, and does a click
  land where it looks like it should?

### 2026-11-03: closed

Closed on `integration-2026-11-03`. `tools/validate.sh` on `integration-2026-11-03` at `475df7a`, merged with `main` at `e538640` (#70, docs only): `validate: ok (all)` in 1,783 s, at a load of 4 to 7.5, alone on the machine, with `free_ride` in it. `e618b45` decides Esc, Restart and the way out in a free-ride; `c80a105` keeps the 6.8 m/s push through a change-over and a put-back. Races have no gate of their own. The map, the gates' banners and the street signs still want a display.
