# U4: The free-ride map's labels print over each other

State: open
Status: ready-for-agent
Lane: Game mode
Needs: -
Branch: night/U4-the-free-ride-map-s-labels

## Task

The first real-display render of the free-ride map (#72, 1920 × 1080, Windows, `main` at 15f001e) shows its names printed
over each other: Kinnear Park's slopestyle over "Kinnear Park to Elliott Avenue" and Volunteer Park's run; the two buses over
Pike Street and First Hill; Lumen Field's big air over Beacon Hill's, and doubled; Admiral Way's cross over "Admiral to Alki
Beach", with West Seattle's survival beside it.

From the code on `main`: `map_overlay.gd`'s `_draw_mark()` (`:264`) writes every major mark's name at a fixed 11, 5 px from
its mark (`_label()`, `:279`, 14 px, outlined), runs first and then the rest, with nothing that checks what is already drawn.
The marks come from `free_ride.gd`'s `Places`:

- **An event's name is written twice.** `_add_run()` (`:74`) marks every course of kind `event` as major under its course
  name, and `_add_gates()` (`:135`) adds a gate mark with the event's name, which for Admiral Way's cross, Kinnear Park's
  slopestyle and Lumen Field's big air is the same string. Kinnear's and Admiral's events have no `ride_in` or `gate_s_m`
  (`events.json`), so `gate_of()` (`:125`) puts the gate on the course's start and the two labels print on the same spot.
  Lumen Field's gate is at its `ride_in`, apart from the in-run's top, so the name shows twice a little apart.
- **Starts that share a spot.** Kinnear's slopestyle starts where "Kinnear Park to Elliott Avenue" does, and Admiral Way's
  cross where "Admiral to Alki Beach" does.
- **Bus stops.** `_add_stops()` (`:99`) merges stops under `STOP_SAME_M`; stops a little further apart each get "Bus to …",
  which at the map's scale (`BAKE_M` 25 m a pixel at least) are a few pixels apart.

Choose how: one label per place (an event gate and its course's start under one name; marks within a few pixels of each other
under one label that lists them), and a placement pass that tries the label's other sides and leaves out, or leaders off, a
label with nowhere to go, in a fixed order so the same map draws the same. Say which and why, and what a player loses: a label
left out still shows on hover while picking (`mark_at`, `_draw`).

Frames, on the Windows desktop (not reachable from the Mac): `D:\dev\skiattle-tools\captures\merged-15f001e-1080\map\ride_map.png`;
the same name under `merged-15f001e\` at 3024 × 1898.

## Touches

`scripts/map_overlay.gd` (`_draw`, `_draw_mark`, the label placement), `scripts/free_ride.gd` (`_add_run`, `_add_gates`,
`_add_stops`) only if marks merge, `tools/test_free_ride.gd` (its map checks, `:216`). `free_ride.gd` drives the heli's and the
menu's picks too, so `test_heli.gd` and `test_free_ride.gd` must keep passing.

## Done when

- [ ] The label placement is a function a test can call without drawing, returning each label's text and `Rect2` (measured
      with the theme's default font at its size).
- [ ] Headless, on Seattle and on each ski area, at the map's size in a 1920 × 1080 and a 1280 × 720 root, no two placed label
      rects intersect, none crosses the map's rect, and no name is placed twice.
- [ ] Headless, every major mark is either labelled or listed in a label it shares, or the PR lists the marks left unlabelled
      at 1920 × 1080 on Seattle and why.
- [ ] The check fails on `main` as it stands for the overlaps above, and the PR shows that output.
- [ ] `test_free_ride.gd` and `test_heli.gd` pass with no check dropped, and `tools/validate.sh` passes.
- [ ] A person looks at `capture_ride.gd`'s map frame at 1920 × 1080 on a display: every name reads, and no event is named twice.

## Comments

### 2026-11-06

Filed from #72's renders.
