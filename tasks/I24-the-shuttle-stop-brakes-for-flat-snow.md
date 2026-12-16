# I24: The shuttle stop brakes for flat snow

State: closed
Lane: Game mode
Needs: I21
Branch: night/I24-the-shuttle-stop-brakes-for-flat-snow

## Task

Filed by I21 on 2026-12-14, from its ride review. In the zombie survival the autopilot stops for a course's shuttle with
`survival_ride.gd`'s `_stop_at_shuttle()`: it starts braking once the line has `spd² / (2 g μ) + 4` m left
(`μ = mu_brake + mu_glide`), the distance it stops in on flat snow. Down a pitch the brake takes off `g (μ cos θ − sin θ)`,
as `Autopilot.carry_back()` reckons it, so it stops further on. The Admiral Way cross's finish falls about 23°.

Until I21 the plan read a turn past the end of most lines (task I21), and on the cross that slowed the rider from 55 m
out, which hid most of the overshoot. I21 reads none, so the rider comes on at the plan's 26 m/s to the end. The review's
probe rode skis from 120 m before the cross's end, as `test_survival.gd`'s course mid-event does:

| | main before I21 | I21 |
|---|---|---|
| Speed 44–47 m before the end | 18.4 m/s | 22.7 m/s |
| Speed past the line's end | 10.1 m/s | 12.4 m/s |
| Overshoot past the end | 21.5 m | 31.0 m |
| From the respawn to the shuttle | 33.8 s | 44.5 s |

Both then climb back to the 12 m marker at about 1 m/s. `test_survival.gd`'s own line ("after 34.0 s of it and the 3 s
stop the shuttle took the rider to West Seattle fall line") reads 44.2 s since I21, against its 90 s limit. A person
riding brakes when they see the marker; this is the autopilot's stop, so it changes the survival's autopilot sweep
(README, Zombie survival) and nothing a player does.

Brake for the pitch: reckon the stop from the pitch between the rider and the line's end, as `carry_back()` does, so the
rider stops within the marker's 12 m (`Survival.SHUTTLE_R_M`), and say what a pitch the brake can't hold does.

## Touches

`game/scripts/survival_ride.gd` (`_stop_at_shuttle()`), `game/tools/test_survival.gd` (the course mid-event: how far
past the end the rider stops), the README's Zombie survival figures that move.

## Done when

- [x] `test_survival.gd`'s course mid-event stops the rider on the Admiral Way cross within `Survival.SHUTTLE_R_M` of
  its end, on skis and on the board, and prints the overshoot.
- [x] `tools/validate.sh --only survival` passes, with the README's survival figures that moved updated.

## Comments

### 2026-12-14

Filed by I21. The review's probe for these rides, `shuttle_end.gd`, was scratch and isn't kept.

### 2026-12-15

Closed by I24's PR. `survival_ride.gd`'s `stop_m()` reckons the stop down the pitch from the rider to the line's end,
g (μ cos θ − sin θ) as `Autopilot.carry_back()` has it, with the air's k v² from `Rider._drag()` standing (0097acf).
Where that pitch is steeper than atan μ (34° on skis and the board, 21° on the snowskate), the stop brakes as for flat
snow and the rider runs on past the end; the stop lets go only outside the marker, measured straight to the end
(5a0c37d, from the ride review). `test_survival.gd`'s course mid-event rides the cross from 120 m before its end: on
skis it brakes 64.1 m out at 19.9 m/s and first stands 7.0 m short of the end, on the board 62.4 m out at 19.5 m/s and
7.2 m short, never past it, and the shuttle comes after 14.5 and 14.6 s, where `main` stood 30.2 and 29.0 m past and
took 44.2 and 43.2 s. `tools/validate.sh --only survival` passes on 5a0c37d (288.0 s; seed 13 survives 11:30.2 on
skis and 11:30.9 on the board, silver both, the README's table), and `tools/validate.sh quick` (130 s). `make rides`
doesn't apply: `test_runs.gd` never rides a survival. The ride review rode each of the 21 city courses' ends on
skis, the board and the snowskate: skis and the board first stand 3.3 to 8.6 m from the end with one stop; its
snowskate finding is fixed as far as the chatter and the rest is task I25; the README is updated (6af2299, 5a0c37d).
