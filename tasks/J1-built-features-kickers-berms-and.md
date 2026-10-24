# J1: Built features: kickers, berms and the Lumen Field big air

State: open
Status: ready-for-agent
Lane: City map
Needs: S1
Branch: night/J1-built-features-kickers-berms

## Task

*From G1.* Build the features the terrain doesn't give, as data: a `features.json` gives
each feature's type, frame and profile, and `build_scene.gd` builds them as collision.
- **The Lumen Field big air.** Build it to `docs/GAME_LOOP.md`'s design, on the field's
  north–south axis:
  - **In-run:** a 30° in-run with 22 m of vertical, starting 39 m over the field.
  - **Kicker:** an 8 m flat, then a 3 m kicker at 25°.
  - **Deck:** the lip stands 20 m over the field, with the knuckle 20 m out and 3 m down.
  - **Landing:** a constant-EFH landing (1.5 m) from 17.5° to 38°, then straight at 38° to
    the field.
  - **Finish:** a 30 m flat finish.
  - **Overall:** 131 m long and at least 20 m wide.

  Shape the landing with the game's air drag. `pipeline/game_loop_courses.py` has the
  method and the drag-free version.
- **Kinnear Park slopestyle.** FIS Level A asks for three jump sections and six judged
  hits. S1 gives the course one rail and one stair set, so build three kickers sized the
  same way for the speeds the course gives there, and one more jib.
- **Admiral Way cross.** Build berms, rollers and two jumps (ICR 5102.1.2.1). Measure the
  street's width against the 20 m track.

## Touches

`build_scene.gd`, new `pipeline/features.py` and `game/features.json`. `build_resort_scene.gd` comes later, for ski-area features.

## Done when

- [ ] A headless test sends the rider off the big air lip at 15, 16.5 and 18 m/s. It reads each touchdown's EFH from the contact normal and the velocity: all ≤ 1.8 m. It reports the EFH of a 13 m/s knuckle landing.
- [ ] Every feature's built profile matches `features.json` within 0.1 m.
- [ ] The autopilot rides the cross and slopestyle courses with no wall hit, and the city still rides 10/10.

## Comments
