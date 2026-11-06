# R6: The heli flight's view and its line

State: open
Status: ready-for-agent
Lane: Game mode
Needs: -
Branch: -

## Task

The first real-display renders of a heli flight (R3, #72, 1920 × 1080, Windows, `main` at 15f001e) show three problems.

1. **The first view is mostly a wall, with the heli a speck.** `heli.gd`'s `HeliCamera` (`go()`, `:364`) starts at the chase
   camera's spot and, over `PICKUP_S` (2 s), eases to `_from + _cruise_cam()` (40 m back, 16 up, 10 aside, `:45`) while the
   machine flies in from `FROM_AWAY_M` 180 m and `FROM_UP_M` 60 m off (`_pickup()`, `:455`). `_shoot()` (`:529`) casts one ray
   from what it looks at to where it wants to be and pulls the camera 0.4 m in front of the first hit, so in a street the
   camera ends against a building with the machine far off behind it.
2. **The riding keys stay up all flight.** The trick keys and the legend live on the HUD's `Riding` layer; `phone_heli()` and
   `fly_heli()` (`ride.gd:2305`, `:2318`) never hide it, and `_update_hud()` runs only in `COUNT`, `RIDE`, `DONE` and `SHOOT`
   (`ride.gd:364`), so nothing changes it in `State.HELI`.
3. **The status line never counts down.** `_say()` (`heli.gd:419`) writes "Heli: %.1f km to %s, %d s at 252 km/h" from
   `flight_m`, the straight distance set once in `go()`, over `CRUISE_MS` 70 m/s, and it is written once (`:409`), so it reads
   "136 s" from the pickup to the hover.

Choose how: a pickup shot that starts from where the machine can be seen (from the rider's side of it, or above the street,
with a sweep or shape cast rather than one ray), the `Riding` layer hidden from `phone_heli()` to the drop and shown again
after it (or a heli-only legend in its place), and `_say()` called from `tick()` with the distance left. Say which and why.
The flight's path, timing and drop stay as `test_heli.gd` checks them.

Frames, on the Windows desktop (not reachable from the Mac), under `D:\dev\skiattle-tools\captures\merged-15f001e-1080\heli\`:
`ride_heli_10_pickup.png` and every `ride_heli_*.png`; the same names under `merged-15f001e\` at 3024 × 1898.

## Touches

`scripts/heli.gd` (`go`, `_pickup`, `_shoot`, `_say`, `tick`), `scripts/ride.gd` (`phone_heli`, `fly_heli`, `_heli_back`: the
`Riding` layer), `tools/test_heli.gd`. `ride.gd` means a ride review (`AGENTS.md`).

## Done when

- [ ] Headless, through a heli flight from a street start, the `Riding` layer is hidden from the pickup to the drop and shown
      once the rider lands, and the HUD's riding keys show again after `_heli_back`.
- [ ] Headless, the status line's seconds fall during the cruise, by the distance left over `CRUISE_MS` within 1 s, and read 0
      or give way to another line by the hover.
- [ ] Headless, at each pickup frame, a ray from the camera to the machine meets nothing, and the machine's on-screen size at
      the end of the pickup (from `unproject_position` of its bounds at 1920 × 1080) is at least the figure the PR states.
- [ ] Each check fails on `main` as it stands, and the PR shows that output.
- [ ] `test_heli.gd` passes with no check dropped, and `tools/validate.sh` passes.
- [ ] The `ride-reviewer` read it and the PR answers each finding.
- [ ] A person looks at `capture_ride.gd`'s heli frames at 1920 × 1080 on a display: the first view shows the heli coming in,
      no riding keys show in flight, and the line counts down.

## Comments

### 2026-11-06

Filed from #72's renders. `heli.gd` changed after 15f001e (O1's Sound under the ground, #87), but not the camera or the line.
