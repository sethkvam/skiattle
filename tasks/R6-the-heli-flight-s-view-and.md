# R6: The heli flight's view and its line

State: closed
Lane: Game mode
Needs: -
Branch: R6-heli-view-and-phases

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

- [x] Headless, through a heli flight from a street start, the `Riding` layer is hidden from the pickup to the drop and shown
      once the rider lands, and the HUD's riding keys show again after `_heli_back`.
- [x] Headless, the status line's seconds fall during the cruise, by the distance left over `CRUISE_MS` within 1 s, and read 0
      or give way to another line by the hover.
- [x] Headless, at each pickup frame, a ray from the camera to the machine meets nothing, and the machine's on-screen size at
      the end of the pickup (from `unproject_position` of its bounds at 1920 × 1080) is at least the figure the PR states.
- [x] Headless, `phase` is written only in `_enter_phase()`, and `grep` finds no string phase compared in `scripts` or
      `tools` (the owner's addition of 2026-11-08).
- [x] Each check fails on `main` as it stands, and the PR shows that output.
- [x] `test_heli.gd` passes with no check dropped, and `tools/validate.sh` passes.
- [x] The `ride-reviewer` read it and the PR answers each finding.
- [x] A person looks at `capture_ride.gd`'s heli frames at 1920 × 1080 on a display: the first view shows the heli coming in,
      no riding keys show in flight, and the line counts down.

## Comments

### 2026-11-06

Filed from #72's renders. `heli.gd` changed after 15f001e (O1's Sound under the ground, #87), but not the camera or the line.

### 2026-11-06: from the implicit-state-machine audit

The three `ride.gd` functions this task opens (`phone_heli`, `fly_heli`, `_heli_back`) hold two faults in the heli's state
that a ride review will see in the same diff. Fold them in, or say in the PR that they stay.

1. **A failed call on foot leaves the rider on skis wherever the walker stood.** Checked in the code: `fly_heli()`
   (`ride.gd:2318`) runs `rider.place(walker.global_position, …)` and `_end_foot()` before the flight has a drop. When
   `Flight.go()` finds none ("No safe place to drop there"; pick the water) it calls `_heli_failed()`, which reaches
   `_heli_back()` and sets `State.RIDE` with the rider live at the walker's spot: on a facade mid-climb, mid-mantle, or on a
   stair steeper than 55°. That skips `click_in`'s checks, the rider's floor find and `free_ride.settle()`, so a gate the
   walker stood in can fire on the next frame. End the walker only once a drop is found (in `_heli_dropped`, or after
   `sky.find` returns one), or put it back in `_heli_failed`. `test_heli.gd` and `test_walker.gd` have no failed call on foot.
2. **H during a put-back's wait leaves the rider hanging.** `phone_heli()` (`:2305`) doesn't check `_free_pause`, while F
   does (`_toggle_foot`, `:2366`). The wait only counts down in `_follow_free_ride`, which doesn't run in `State.HELI`, so it
   freezes; after the drop `_heli_back()` holds the rider (`_pause_rider(_free_pause > 0.0)`, `:2338`) for up to 0.5 s in the
   air at the door. Refuse H during the wait, or clear it.

Also seen, smaller: a second `fly_heli()` overwrites `_heli` without stopping the first flight (only tests and
`capture_ride.gd` can do it), and `Flight.phase` is a string compared in `heli.gd`, `test_heli.gd` and `capture_ride.gd`. This
task's point 2 has the same shape as both faults: each way into or out of `State.HELI` has to remember its own side effect
(the `Riding` layer, the walker, the wait). One function that enters the heli and one that leaves it would hold all three.

### 2026-11-06: I1 takes the two faults above

I1 (`tasks/I1-trace-neutral-fixes-from-the-state.md`) fixes both, with a second `fly_heli()` stopping the first: the walker
now waits on foot while the heli looks and boards from where it stands, and `heli.gd` reads `ride._free_body()` for the
pickup. R6 builds on that; its camera, `Riding` layer and status line are untouched by I1.
One correction to item 1 above: a pick on the water doesn't fail. `Finder.find()` falls back to the nearest street or
piste and then to the map's first run, so a search comes back empty only if both have no safe surface; the failure path
is a guard rather than something a player meets.

### 2026-11-08: the flight's phases as an enum, folded in at the owner's word

The owner asked on 2026-11-08 for the state-machine audit's last items to be built, and for R6 to take the heli's
(machine 11) with it ("Yes, with the enum"). Besides the three items above:

- `Flight.phase` is a string (`"search"`, `"pickup"`, `"cruise"`, `"hover"`) set in four places in `heli.gd`, and read
  by `test_heli.gd` and `capture_ride.gd`. Make it an enum with one `_enter_phase()` that does each phase's entry
  (hiding the body, the camera, the status line), so the body is hidden in one place rather than in `skip()` and
  `_pickup()`.
- In `ride.gd`, picking on the map and flying are both `State.HELI`, told apart by `_heli == null`. Name the picking
  step (in I3's `_enter()` table, or as the flight's first phase) so the HUD's `Riding` layer (item 2 above) can be set
  from it.

Add to Done when: headless, `phase` is written only in `_enter_phase()`, and `grep` finds no string phase compared in
`scripts` or `tools`.

### 2026-11-08: built, waiting on a display

Built on `R6-heli-view-and-phases` (PR below). What each item became, and why, is in the PR and the README's "Phone a
heli" ("The pickup's shot", "The flight's line", "The phases"):

1. The pickup's camera searches for a spot on the rider's side of the heli that sees the cabin at every physics frame of
   the pickup, over ways in from behind, turned and steeper over the same 190 m, so the path's timing and the drop don't
   change. The figure the Done when asks for: the heli's bounds at least 480 px across at 1920 × 1080 at the pickup's end
   (`MACHINE_PX`). `test_heli.gd`'s flight from First Hill reads 712 px and the street downtown 619 px, in sight in all 120
   frames of each; `main` hid the heli in 51 and 59 of them.
2. `ENTER[State.HELI]` puts the `Riding` layer down from H (the map pick too) to the drop, and `_heli_back()` puts it up;
   the flight shows its own line and key (`HeliHud`).
3. `_say()` runs from `tick()` with the distance left: 136 to 0 s over the 9.5 km cruise, within 0.5 s.
4. `Heli.Phase`, written only in `_enter_phase()`; the pick is the flight's first phase, so `_heli` is set from the phone
   and `_board_heli()` and `_heli_back()` are the one way on and off.

For a person, the last box: render `capture_ride.gd heli` at 1920 × 1080 on a display (the Windows desktop has the
setup #72 used) and look at `ride_heli_10_pickup.png`, which should show the heli coming in rather than a wall; every
`ride_heli_*.png` in flight, which should have no riding keys or legend, only the heli's line at the top and "Space: skip
the flight" on the bottom line; and the line's seconds across them, which should fall, and in the hover read "over ...,
the door opens". Tick it if so; the task closes then.

Checks: `test_heli.gd` 132 of 132 (125 as before, the 7 new ones failing on `main`); the 46 steps `gate_steps.py` names
pass, survival on a rerun at load 12.7 (1.10 ms at the 99th percentile against its 2.0 ms budget) after that budget
failed at load 108 (3.46 ms), as it fails on `main` at that load (the parent's note); `tools/ride_trace.sh diff` reads all 12 traces the
same. The ride review found nothing that moves a ride; its one code note, setting the heli's camera through
`_use_camera()`, is in 2426fbc.

### 2026-11-23

The display check, rendered on the Windows desktop at 1920 × 1080, fullscreen, the High preset, on `main` at `0df0f55` with its data rebuilt for that commit (`make city-scene resort-scenes`, `suzzallo`, `underground`, `needle`, `library`); `capture_ride.gd` (all views) exit 0, `capture_ride: PASS`, and `capture.gd -- --riders` exit 0, no SCRIPT ERROR in either log. The deciding frames are on the orphan branch `scratch/captures-0df0f55` (`f087764`), named by task; all 231 are in `D:\dev\skiattle\game\captures\` on the desktop. Judged by the desktop's agent and the owner's agent at the owner's
request (`R6_*.png`): the first frame shows the red heli small in the sky between towers, coming in; in flight only
"Space: skip the flight" shows; the line counts down, 9.5 km / 136 s at 10, 25 and 40 %, 3.4 km / 49 s, then 0.0 km / 0 s
and "over a run's start, the door opens". The 0 s frame still shows the heli in the air. All boxes ticked, so this closes.
