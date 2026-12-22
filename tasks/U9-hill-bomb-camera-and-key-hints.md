# U9: A hill-bomb camera, and key hints that follow the rider

State: open
Status: ready-for-human
Lane: Game mode
Needs: -
Branch: feat/hill-bomb-camera-and-key-hints

## Task

The owner saved a post praising the "dynamic camera" of another ski game, which pointed at Skate 2's hill bombing, asked for
inspiration from it here, and approved building two things together (2026-12-21). Nothing found describes how either camera
moves, so the behaviour is our own.

1. **A hill-bomb camera.** In a fast tuck the chase camera drops lower and closer and the view widens more than today, so bombing a
   Seattle hill feels fast. At a takeoff it pulls back so the trick and the landing are both in view. A hard landing dips it, and it
   settles. Small hops, curbs and brief loss of the snow must not make it pump, W3's swaps on steep snow must not come back, and a moved
   camera must not move a ride.
2. **Key hints that follow the rider.** The HUD lists the keys that work now, not the snow's and the air's all the time,
   without flicker on short airs or the rest of the HUD jumping, and with a way to learn the air's keys before the first jump.

Out of scope, seen by the owner as later ideas and not approved: motion blur, named jumps, a repeated-trick penalty, a new results
screen, rewind, off-axis corks and new grabs.

## Touches

`game/scripts/chase_camera.gd`, `game/scripts/hud.gd`, `game/tools/probe_chase_camera.gd`, `game/tools/test_ride_mode.gd`,
`tools/board.py`, `README.md`.

## Done when

- [x] Down W3's six runs the swaps within 0.5 s of the last are no more than on `main`, the ray to the head is blocked in no
  frame and the eye never comes under 3 m, and the same two hold with the tuck held down five runs (`probe_chase_camera.gd`).
- [x] The rider's place and speed on every tick of those 11 rides are the same to the bit behind the old camera and the new.
- [x] In a tuck the camera is closer, lower over the snow and wider than on `main` down James Street, and an air under 0.7 s doesn't pull it back.
- [x] Each state's keys fit the screen on every rider, mode and size without moving the bars, and the line ignores a hop (`test_ride_mode.gd`).
- [x] `tools/validate.sh quick` passes, and so do the steps that ride behind the chase camera or read the HUD.
- [ ] The owner plays it and says it looks right.

## Comments

- 2026-12-21: built, for the owner to play (`make play` in this branch's worktree). The camera reads the rider's state in
  `_read_rider()`; its numbers are exported at the top of `chase_camera.gd`. Two things the measurements changed: a tuck's
  camera tilts its way back by half the slope, since following all of it stood it higher over James Street's snow than `main`
  does and following none of it risks W3's swaps; and a hard landing dips the aim as well as the eye, since on a
  steep street the snow behind the rider left the eye no room. The README's "The camera down a hill" and "The keys that work now" have the
  figures. Gate: `validate: ok (quick) in 135 s, load 9.66`; then `web`, `walker`, `free_ride`, `heli`, `bus`,
  `biathlon`, `survival`, `secrets`, `city_light`, `capture_riders`, `rivals`, `events` and `resort_events`, which ride behind this camera or
  read the HUD, all passed. No `make rides` or ride review: nothing that can move a ride changed, and `test_runs.gd` takes the Ride node and its
  camera out. For the owner, on a display: James Street (First Hill to Smith Tower) with W held, for the speed; the Kinnear
  Park slopestyle, for the takeoffs and the landings; and whether the keys' line changes when it should and can be read in time.
