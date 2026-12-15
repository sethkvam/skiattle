# X3: No grudge knocks off the start line

State: closed
Lane: Game mode
Needs: -
Branch: night/X3-no-grudge-knocks-off-the-start-line

## Task

Split from X2 by the owner on 2026-11-23. A rival with a grudge looks able to knock the player down at the gun, by
reading the code on `main` at `65b7c32` (X2 has the line numbers at `83b8a53`; find them again in `scripts/rivals.gd`):
at the gun every speed is zero, so the hunt's "ahead" test (`to.dot(r.velocity)`) is 0 and passes, a rival in the next
lane, `LANE_M` 2.5 m off, steers at the player, and a knock needs only 2 m/s closing within 0.8 m. That is inferred:
nobody has ridden it, and `test_rivals.gd`'s grudge race checks wall hits, not knocks at the start.

Measure it first: race with a 3-knock grudge (`"grudges": {"<rival id>": 3}` in a scratch career, ids from
`race_rivals` in `game/events.json`) in the next lane over at least ten starts, and count the knocks in the first
seconds. Then give the hunt a grace after the gun, a time or a distance, chosen from what the measurement shows and
cited in the README, so no rival hunts before it. Leave grudges themselves (how many, whether they fade) to X2.

## Touches

`scripts/rivals.gd` (the hunt), `tools/test_rivals.gd`, the README's rivals section. If the fix lands in `ride.gd` or a
`*_ride.gd`, it needs a ride review (`AGENTS.md`).

## Done when

- [x] Before the change, the knocks at the start over at least ten races with a 3-knock grudge in the next lane are in
      the PR (none is a result too: then say so here and close this as wontfix).
- [x] `test_rivals.gd` races with a 3-knock grudge in the next lane and no knock lands inside the grace, on at least
      ten races' starts, and a hunt still starts after it.
- [x] `tools/ride_trace.sh diff` shows every plain run's trace unchanged, and `tools/validate.sh` passes.

## Comments

### 2026-11-23

Filed from X2 at the owner's call: the start line can be fixed and checked headlessly, apart from the question of how
long grudges last.

### 2026-12-14

Taken in `7991640`, closed by `94f7426`. On `536c3ac`, with Kai holding 3 knocks in the next lane in a scratch
career, the first 6 s of the ten races gave one knock with no key pressed (Red Square, 1.73 s) and none on the
plain autopilot. With the hunt held off for 2 s, `test_rivals.gd` saw no hunt or knock in those 2 s on all 20
starts. Kai came for the autopilot at 2.03 s on Red Square and 2.22 s on Kinnear Park. Grudges stay with X2.

`tools/ride_trace.sh diff` matched all 12 traces byte for byte (840 rides across four maps and three profiles).
`tools/validate.sh quick` passed in 403 s, `--only rivals` in 1,076 s and `--only events,resort_events --keep-going`
in 272 s. The same cross heats and places on `536c3ac` took 227 s to check.
