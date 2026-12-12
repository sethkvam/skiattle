# V11: Give the active rider tracks and powder across Seattle

State: open
Status: blocked
Lane: Look
Needs: V10
Branch: -

## Task

Extract the V3 track ring and plume emitters into a visual follower of the active rider.
Use existing contact, speed, slip and brake state. Keep twin cuts on skis and one wider cut
on a board. Read the equipped profile for other planks and document unsupported modes.
Exclude ghosts and rivals in this pass. Clear previous contact on respawn, teleport, replay
seek, rider change and map exit. Keep history bounded. Never feed rendering back into physics.

## Touches

New game/scripts/ snow follower, groove shader, game/v3/winter.gd, visual setup and a focused test.

## Done when

- [ ] Run a synthetic contact sequence through turns, braking, airtime, water and respawn. Prove no bridging segments, stale spray or growth after two buffer wraps.
- [ ] Compare skis and board on Interlaken and a second Seattle descent. Check close chase and distant views, including a pause and restart. Record peak instances and timing.
- [ ] Verify ride_mode and compare the same seeded ride with effects enabled and disabled.

## Comments

### 2026-12-12

Filed from the [V3 rollout plan](../docs/V3-ROLLOUT.md). Follow its checks for this slice.
