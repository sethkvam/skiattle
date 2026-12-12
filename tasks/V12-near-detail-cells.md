# V12: Stream nearby visual detail around the active camera

State: open
Status: blocked
Lane: Look
Needs: V3, V9
Branch: -

## Task

Build a reusable Seattle cell manager with a synthetic provider first. Replace V3's
route scan with stable world-space keys. Use the active camera, including free ride and
spectator changes. Bound resident cells, work per frame and pending requests. Prefetch
ahead of travel, use different load and unload distances and discard stale results after
a jump. Keep distant visuals until a replacement is ready. No assets or collision here.

## Touches

New game/scripts/ visual cell manager, Seattle visual setup, fixture provider and game/tools/ test.

## Done when

- [ ] A deterministic path crosses a corner, reverses, circles a boundary and teleports. Assert unique ownership, bounded queues, release on exit and no late stale insertions.
- [ ] Repeat with ten times as many far cells. Report touched cells, peak resident bytes and work per frame. No traversal of all city instances on each update.
- [ ] Publish the provider interface, coordinate convention, tested limits and counters for V13 and V7. Check camera changes and disabled mode.

## Comments

### 2026-12-12

Filed from the [V3 rollout plan](../docs/V3-ROLLOUT.md). Follow its checks for this slice.
