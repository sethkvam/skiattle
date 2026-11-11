# V8: One strong look across the game

State: open
Status: blocked
Lane: Look
Needs: V5, V6, V7
Branch: -

## Task

Pull V5, V6 and V7 into one look, the one V4 names. Godot should reach a strong stylised look, like SSX, or a good
mid-2010s open world (an agent's judgement from 2026-11-03, which V3 tests). Today the
hand-made landmarks, the plain city, the rider's figure, the trees and the ski areas were each built on their own, and
look it.

Give them one palette and one colour grade across the day and weather the game shows, and make the landmarks and the
ordinary buildings read as one place. Do the same for the three ski areas, which `build_resort_scene.gd` builds apart
from Seattle. Fix the HUD's legibility against the new image (U1 already stacked its lines, which ended the
survival's key legend cut off at "leave a rai").

No rider, autopilot or collider changes, so no ride may move.

## Touches

`game/assets/environment.tres`, `game/shaders/`, `game/scripts/rider_figure.gd`'s colours, the HUD's scripts, `tools/build_resort_scene.gd`.

## Done when

- [ ] Captures of the full `capture.gd` and `capture_resorts.gd` sets, before and after, for the owner to compare against V4's references.
- [ ] `tools/bench.gd` on the Mac and the desktop stays under 16.7 ms at p95 on the preset V4 names.
- [ ] A full `tools/ride_trace.sh` is byte-identical to `main`.
- [ ] The owner agrees it matches V4's answer, on a display.

## Comments

### 2026-11-03

Filed from the owner's notes.
