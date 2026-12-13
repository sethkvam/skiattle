# V4: Say what the look should be

State: closed
Lane: Look
Needs: -
Branch: -

## Task

This one is the owner's. On 2026-11-03 they said the current look is "a bit far below my hopes and visions".
V3 and everything after it depends on what the vision is, and only the owner can say.

Answer, in this file's comments:

- Stylised, like SSX, or photoreal? Or somewhere between, such as a good mid-2010s open world?
- A few reference images or games, and what each is for: the snow, the city close up, the skyline, the light.
- What matters most if it can't all be had: how close the streets look at speed, the view from a hill, or the snow?
- Does the look have to hold on the owner's M3 Pro at 60 fps, or can it target a PC with a stronger GPU?

## Touches

This file only.

## Done when

- [x] The owner has answered the questions above in the comments.

## Comments

### 2026-11-03

Closing this task is what lets V3 run, since V3 lists it in `Needs`. Close it with the answers in the comments.

### 2026-12-12

The owner approved the following direction after the four [Godot prototypes](https://claude.ai/artifact/6Szu1yMZHMu6bGCkepdpLs). This closes V4.

- **Stylised realism.** Keep Seattle's real slopes, skyline and neighbourhood character under an extraordinary
  snowfall. Combine graphic tier 1's Kerry Park dusk palette with photoreal tier 1's Pike Street materials
  and pools of light. Picture a skier passing warm storefronts and half-buried cars in blue shadow, then
  cresting a drop where the Sound, downtown or Rainier comes into view. Blue hour is the signature light.
- **References.** Use The Division (2016) for street clutter and accumulated snow, inFAMOUS Second Son for
  Seattle architecture, Steep for tracks and powder in motion, and Forza Horizon 4's winter for roadside
  detail at speed. Use Firewatch for layers of colour in the distant skyline and The Long Dark for warm
  interiors against cold outdoor light.
- **Priorities.** First, a street the skier can read at speed. Then snow that shows the grade, speed and
  turns. Then the view from the hill. Spend detail on the ground and the first floors before distant facades.
- **Hardware.** Stay in Godot Forward+. Target 60 fps at 1920×1080 on the M3 Pro, aiming for 14 ms per
  frame to leave headroom. Reserve costlier extras for an optional stronger PC preset. The trials timed
  separate looks from fixed cameras. V3 must test the combination in motion before any citywide rollout.
