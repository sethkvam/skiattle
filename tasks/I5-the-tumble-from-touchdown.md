# I5: The tumble from touchdown

State: closed
Lane: Rider
Needs: -
Branch: I4-tumble-from-touchdown

## Task

I4 (PR #96) made the get-up's 2 s cap (`SLIDE_MAX_S`) count only the time a downed rider spends on the snow, so a crash high
up lands down instead of getting up the frame it lands. The 0.5 s tumble before the edges dig in (`TUMBLE_S`) still counted
from the crash, so a rider that fell longer than 0.5 s landed with its edges already in. The owner, on PR #96 on 2026-11-06:
"Tumble from touchdown". A downed rider that falls longer than 0.5 s lands and then tumbles 0.5 s on the snow before the edges
dig in.

Count the tumble's clock as the cap's: the time down on the snow, `fall_s` less `_fall_air_s`. A fall that never leaves the
snow reads the same, to the bit. **Moves traces** of runs where a downed rider leaves the snow.

## Touches

`scripts/rider.gd` (`_slide_down`, `TUMBLE_S`), `tools/test_rider_physics.gd`; the README's "Tricks, landings and crashes" and
any figure the moved rides change. Rider lane: a ride review and traces before and after (`AGENTS.md`).

## Done when

- [x] Headless, a rider that crashes and falls 3 s tumbles for `TUMBLE_S` on the snow after touchdown before the edges dig
      in, and the check fails on `main` before this change.
- [x] `tools/ride_trace.sh` recorded before and after on `main`: the PR lists every run whose trace moved, why, and its result
      against the baselines (45/45, 75/75, 139/139 and the city's), which no change lowers.
- [x] The README figures the change moves, `test_rivals.gd`'s races included, match the branch's gate run.
- [x] The steps `tools/gate_steps.py` names pass.
- [x] The `ride-reviewer` read it and the PR answers each finding.

## Comments

2026-11-06, the owner on PR #96 (I4): "Tumble from touchdown". Filed after #96 merged, as its own task and branch.

2026-11-06, closed by the PR that takes it. The change and its check in e5ae7a1; the README in 09db930 and, after the ride
review, 5b68aec. `test_rider_physics.gd` 363 PASS, 0 FAIL: a wall crash 44 m over a 30° slope falls 3.00 s and slides 0.50 s
on its clothes from the touchdown on each profile, where `main` (1756806) has the edges in after 0.02 s. Traces on all four
maps and three profiles at 1756806 (byte for byte #96's last) and e5ae7a1: 10 runs moved, all where a downed rider was in the
air during its first half second down, every one keeping its pass; Baker, Stevens, Crystal and the city at 45/45, 75/75,
139/139 and 15/15 on skis and the board; the board's falls 12 → 11. Outside the traces, `test_rivals.gd`'s Pike Street race
and `test_events.gd`'s scripted slopestyle moved (88.4 → 88.2 s, the same score). The gate steps `tools/gate_steps.py` named,
46 of 48: `validate: partial, not the gate: 46 steps passed in 2125 s`.
