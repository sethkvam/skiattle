# O1: The Sound's water all the way to Alki and Fauntleroy

State: closed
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

- [x] A headless test places the rider at 13 m/s onto the water 300 m off Alki Beach and 300 m off the Fauntleroy dock: it planes, slows, sinks (`rider.sunk`) and is put back at the checkpoint after `SUNK_S` (2 s), as it does inside the old square; and a rider dropped 1 km from the origin and one 4 km from it meet the water at the same height.
- [x] The High Point run's skim of Colman Pool and its end at the ferry ride as before: the city rides 13/13 on both profiles, and the ride traces of the runs that never meet the Sound are unchanged.
- [x] `test_survival.gd` passes with its own `sound_y` removed, or with a comment saying why it stays.

## Comments

- 2026-11-03: filed by the backlog audit (branch `backlog-audit-2026-11`).
- 2026-11-06: the fix is the plane with the Jolt limit raised: `project.godot` sets
  `jolt_physics_3d/limits/world_boundary_shape_size=40000.0`, past the AOI's farthest edge (16,384 m south of the origin).
  In the Jolt Godot 4.7.2 ships (`ed1daf0bf`, `PlaneShape.cpp`) a plane meets a shape, a cast and a ray by its equation
  alone; the half extent sets only its bounds, and a contact's face is sized to the other shape. A 30 km box would go
  through GJK against corners 15 km away. So `build_scene.gd` and `seattle.tscn` are unchanged, and no scene needs a
  rebuild. The setting is read once at startup (`GLOBAL_DEF_RST`). The Look lane has no open branch on `project.godot`
  (A1 merged; `tools/merge_check.sh` clean). The Sound's body stays on layer 4. It was never in the `water` group, which
  marks the water glbs for their material (`seattle.gd`), and still isn't.
- 2026-11-06: box 1 is `test_puget_sound.gd`, a new gate step. A timed run puts a rider back at 60 m off its line before
  a skim 300 m out could sink, so the spots 300 m off Alki Beach (−6321, 1912) and 300 m past the Fauntleroy dock's end
  (−5206, 8140) are ridden in a free-ride, which puts back after its own `SUNK_S` of 2 s. "At the checkpoint" is checked
  on the High Point run beside the dock (s 4695, 15 m off the line), the only open water within 40 m of either run's line
  in its last 300 m. Every spot planes, slows every tick, sinks after 38.24 m in 3.98 s (239 ticks), and is back 2.02 s
  later, the same as Elliott Bay 900 m from the origin inside the old square, and that spot skims the same under the old
  limit. Drops 1 km and 4 km out on a bearing 10° north of west meet the water at 3.9270 m, 0.000000 m apart. Under the
  2000 m limit the test fails: the 4 km drop meets the sea bed at −27.38 m, and the West Seattle spots never plane.
- 2026-11-06: box 2: city ride traces (`tools/ride_trace.sh`, city, three planks) on `e321134` against `47182fd`: the same
  byte for byte, 15 runs each, 10,953 s ridden. That includes the High Point run's Colman Pool skim and its end on the
  dock's deck, and Admiral to Alki Beach, which ends on the beach: no run meets the Sound. The gate rides the city 15/15 on
  skis and on the board (the task's 13/13 predates two runs). The Uptown fall line's last point is 1.26 m under the level.
  Set down 40 m or 20 m from its end, it finishes 0.26 m over the water at its lowest.
- 2026-11-06: box 3: `test_survival.gd` passes in the gate. The test's own reading of the level is gone: it reads the
  water's height off the collider (`_water_y`) and counts a spawn wet only under water over its feet. It still builds the
  game's `CityWorld` with `Survival.sound_y`, as `ride.gd` does. `Survival.sound_y` stays, with a comment saying why: the
  map overlay, the heli, a zombie's leg and `spot()` read the level without a ray. The survival's and the free-ride's
  "1 m under the level is sunk" fallbacks in `ride.gd` and `free_ride.gd` are gone, and both go by the body's own `sunk`.
  A rider set down off Alki sinks 0.22 s in. On foot that took a fix to the walker's look for water, which the PR's
  review found (below).
- 2026-11-06: beyond the touches. The plane lies under all the land, and Terrain3D builds its collider only round the
  camera, so elsewhere a ray down meets the plane under the ground. Left alone, that closed the rivals' corridors along
  the low ends of 8 of the 12 hand-picked runs, cost Alki 52 of 1,500 spawns, and refused heli landings on 1.56 km² of
  shore. `Survival.CityWorld.sound_under` reads a water hit at the Sound's level under higher ground as the ground, in
  `rivals.gd`, `survival.gd` and `heli.gd`. The 10 hand-picked runs outside the old square read corridors and lines
  identical to `main`'s. The two inside it, First Hill to Smith Tower and Beacon Hill to the stadiums, whose corridors
  the old plane had closed, now open: their rivals finish 1.5 to 4.7 s sooner, with no falls or hits. `test_grinds.gd`:
  rail 128 lies 0.6 to 11.2 m under the Sound's level in `street_spots.json`, so the water now takes a rider dropped over
  it, and the test checks that it sinks there (201 candidates, all lock, 183 slid whole).
- 2026-11-06: ride review by the `ride-reviewer` subagent on `b62b504`, then on `b62b504..47182fd`. Its findings:
  1. the README's rivals table: fixed in this commit;
  2. the first rule turned Green Lake to ground: fixed in `87ad046`, with checks in `test_puget_sound.gd`;
  3. an uncommitted README row and a probe: fixed in `87ad046`.
  The second pass found no defect, and judged the `test_grinds.gd` change fair.
- 2026-11-06: closed by `b62b504`, `87ad046`, `47182fd` and this commit. On `47182fd`, `tools/validate.sh` passed every
  step to `sound`, which failed once at `wind muted`: the stale mixer read G9 fixes (unmerged; its cause is the Dummy
  driver's 98 ms mix). On `53aa04c`, the whole `tools/validate.sh`: `validate: ok (all)` in 1,827 s, at a load of 4 to 12.
- 2026-11-06: the PR's ride review (#87, comment 6682452461) found a regression. With the free-ride's level check gone, a
  walker who steps off a dock's end reads `sunk` only while the water lies 0.5 to 1.7 m over its soles, since
  `_look_for_water()` cast from its head and a ray that starts under a surface doesn't meet it. Once deeper it read
  dry, and nothing put it back. The fix is in `walker.gd`: the look comes down from `SKY_M` (800 m) over the soles. I
  chose that over keeping a level check in `free_ride.gd` because it fixes the reading where `sunk` is defined, and it
  holds for a walker deep in a lake too, which `main`'s level check never covered. `test_walker.gd` gains a section
  that walks off the end of the Fauntleroy dock. On `16bdc62`, before the fix: under 44.0 s in, 21.0 m under the water
  at the lowest, not put back in 90 s. With it: put back for "sunk" 2.0 s after going under, on foot (2.1 s in the gate, which looks every sixth frame). The README's
  free-ride table and its "by the rider's `sunk` alone" are corrected. On `87b2859`, one strict, whole `tools/validate.sh` with nothing else running: `validate: ok (all)` in 1,866 s, at a load of 4.2 to 14.6. City traces on `87b2859`, three planks: the same as `main`'s byte for byte.
