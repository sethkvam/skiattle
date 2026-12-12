# V7: Dress nearby Seattle streets from validated sites

State: open
Status: blocked
Lane: Look
Needs: V12, V14, V5
Branch: -

## Task

Consume V14 anchors through V12. Port the V3 first-floor kit, drifts, signs and lamps
to seeded local batches with slope-aware foundations. Start with one commercial and one
residential kit. Skip unsuitable sites. Retain distant facade shading. Exclude the V3
route-wide ray loop and tree replacement. Keep solid-looking cars and benches out of
rideable space pending owner review of pass-through props. Add no colliders.

Use the [James Street reference](../docs/V3-ROLLOUT.md#architecture-handoff). First adapt
the café, bookshop and hotel fronts with recessed doors, lit soffits and distinct displays.
Then use V5 openings and V14 support data for open steel stairs, braced balconies and snow
caps. A single level gets a balcony. Place chimneys, vents and aerials per supported roof.
Keep the wall intact and omit any detail whose clearance or support is unknown.

## Touches

game/v3/street.gd, street provider, game/assets/ kits and visual scene setup.

## Done when

- [ ] Check opposite and adjacent shops, tree-obscured signs, door clearance, landing alignment and duplicate roof fixtures across a seam. Inspect from above and at skiing speed.
- [ ] Test cell re-entry and seams for stable placement, no duplicate instances and no dressing of excluded sites. Missing data falls back to plain facades.
- [ ] Compare three streets close up and at 300 m. Record a fast approach, reversal and a free ride across a junction. Check doors, drift clipping, sightlines and popping.
- [ ] Report peak active instances, shared performance and trace checks. Obtain owner review on a ride.

## Comments

### 2026-11-03

Filed from the owner's notes. It waits on V3, so it runs only after the owner has chosen to stay in Godot.

### 2026-12-12

Rescoped after the two V3 rides. Follow the [shared rollout checks](../docs/V3-ROLLOUT.md).
