# I24: The shuttle stop brakes for flat snow

State: open
Status: blocked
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

- [ ] `test_survival.gd`'s course mid-event stops the rider on the Admiral Way cross within `Survival.SHUTTLE_R_M` of
  its end, on skis and on the board, and prints the overshoot.
- [ ] `tools/validate.sh --only survival` passes, with the README's survival figures that moved updated.

## Comments

### 2026-12-14

Filed by I21. The review's probe for these rides, `shuttle_end.gd`, was scratch and isn't kept.
