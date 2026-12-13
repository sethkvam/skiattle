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

**64 m cells from the world origin.** A cell's key is `(floor(x / cell_m), floor(z / cell_m))` on world metres, with
`cell_m` = 64. The 1,024 m tree tiles start on a multiple of 1,024 m, so 16 cells span a tile exactly and the keys match
`TreeCollision`'s 64 m grid. 128 m is the one allowed alternative, if it measures faster. Put `cell_m` in the metadata V13
and V14 check. V3's 96 m stands cross tile edges, so don't carry that size over.

## Touches

New game/scripts/ visual cell manager, Seattle visual setup, fixture provider, game/tools/ test and tools/validate.sh.

## Done when

- [ ] A deterministic path crosses a corner, reverses, circles a boundary and teleports. Assert unique ownership, bounded queues, release on exit and no late stale insertions. The test is a step of `tools/validate.sh`.
- [ ] Check the key on both sides of zero, on a cell edge and on a tile edge. Every cell lies in exactly one 1,024 m tile.
- [ ] Repeat with ten times as many far cells. Report touched cells, peak resident bytes and work per frame. No traversal of all city instances on each update.
- [ ] Publish the provider interface, coordinate convention, tested limits and counters for V13 and V7. Check camera changes and disabled mode.

## Comments

### 2026-12-12

Filed from the [V3 rollout plan](../docs/V3-ROLLOUT.md). Follow its checks for this slice.

### 2026-12-12 — Contract locked

The cell is 64 m, with 128 m as the fallback, counted from the world origin.
