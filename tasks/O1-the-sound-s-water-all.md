# O1: The Sound's water all the way to Alki and Fauntleroy

State: open
Status: ready-for-agent
Lane: City map
Needs: -
Branch: night/O1-the-sound-s-water-all

## Task

A rider who rides off Alki Beach or the Fauntleroy ferry dock into Puget Sound falls through the water
to the seabed instead of skimming and sinking. The Sound's collider is a `WorldBoundaryShape3D`
(`tools/build_scene.gd:78`), which Jolt builds as a square 2000 m a side round the map's origin
(`physics/jolt_physics_3d/limits/world_boundary_shape_size`, 2000 m unless the project sets it), so it
stops about 1 km from the origin, short of West Seattle. The README's survival section lists it as a
known limit and says the fix "is left to the lane that owns it" (README, Zombie survival, Known
limits); the survival works round it by reading the Sound's level itself (`scripts/survival.gd:162`).
Two of the ten runs end at that water (Admiral to Alki Beach, High Point to the Fauntleroy ferry), and
the biathlon and the survival sit beside it.

Replace the boundary with a collider that covers the whole AOI (the scene's `aoi_godot` metadata): a
`BoxShape3D` a few metres thick with its top at `puget_sound_level`, or the same plane with the Jolt
limit raised in `project.godot` to the AOI's size, whichever rides the same inside the old square. The
water stays on layer 4 (`rider.gd` WATER_LAYER) and in the `water` group, and the survival's `sound_y`
reading then comes out, or stays with a note saying why.

## Touches

`tools/build_scene.gd` (the Sound's body), `project.godot` only if the Jolt limit is the fix
(coordinate with the Look lane), `scripts/survival.gd` (its own reading of the Sound's level),
`game/seattle.tscn` (rebuilt), the README's survival limits and its Playing section.

## Done when

- [ ] A headless test places the rider at 13 m/s onto the water 300 m off Alki Beach and 300 m off the Fauntleroy dock: it planes, slows, sinks (`rider.sunk`) and is put back at the checkpoint after `SUNK_S` (2 s), as it does inside the old square; and a rider dropped 1 km from the origin and one 4 km from it meet the water at the same height.
- [ ] The High Point run's skim of Colman Pool and its end at the ferry ride as before: the city rides 13/13 on both profiles, and the ride traces of the runs that never meet the Sound are unchanged.
- [ ] `test_survival.gd` passes with its own `sound_y` removed, or with a comment saying why it stays.

## Comments

- 2026-11-03: filed by the backlog audit (branch `backlog-audit-2026-11`).
