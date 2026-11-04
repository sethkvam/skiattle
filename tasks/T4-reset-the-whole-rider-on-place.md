# T4: Reset the whole rider on place(), so a ride doesn't depend on the one before

State: open
Status: needs-triage
Lane: Rider
Needs: -
Branch: -

## Task

The review of F1 (#65, 2026-11-03) found that `place()` in `rider.gd` leaves 38 of the rider's 80 fields alone,
the touchdown velocity among them, so what rode before can reach the next ride. That is the likely cause of
results that today depend on ride order:

- the board sinks at Colman Pool in one of five ride orders, and on Windows after the other runs but not alone;
- Interlaken's falls move with the run before it (R4, task R5);
- Pike Street and Volunteer Park differ by float noise straight after a changed run (F1);
- Kai rides Kinnear Park in 140.5 s alone and 151–154 s in sequence (X1).

None of these has been shown to come from `place()`, so the first step is to test that. A gate whose result
depends on ride order can flip on an unrelated change, and the rivals step allows no wall hit at all.

Resetting everything will move rides, on purpose, in many runs at once. `AGENTS.md` warns that `rider.gd` is one
coupled system, so record a full trace with `tools/ride_trace.sh` first, and expect to re-tune.

## Touches

`game/scripts/rider.gd`, and a run's line or a figure in the README wherever a ride moves.

## Done when

- [ ] Each of the four cases above is shown to come from carried-over state, or shown not to, with a trace.
- [ ] A run rides byte-identically alone and after any other run, on every profile, in a new check in the gate.
- [ ] The ski areas hold their baselines and the city rides every run, with no threshold raised.

## Comments

### 2026-11-03

The owner marked this one to consider. `needs-triage` keeps it off the dispatcher's list until they choose.
Run the ride reviewer on it.
