# I5: The tumble from touchdown

State: open
Status: ready-for-agent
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

- [ ] Headless, a rider that crashes and falls 3 s tumbles for `TUMBLE_S` on the snow after touchdown before the edges dig
      in, and the check fails on `main` before this change.
- [ ] `tools/ride_trace.sh` recorded before and after on `main`: the PR lists every run whose trace moved, why, and its result
      against the baselines (45/45, 75/75, 139/139 and the city's), which no change lowers.
- [ ] The README figures the change moves, `test_rivals.gd`'s races included, match the branch's gate run.
- [ ] The steps `tools/gate_steps.py` names pass.
- [ ] The `ride-reviewer` read it and the PR answers each finding.

## Comments

2026-11-06, the owner on PR #96 (I4): "Tumble from touchdown". Filed after #96 merged, as its own task and branch.
