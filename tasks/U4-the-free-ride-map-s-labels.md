# U4: The free-ride map's labels print over each other

State: closed
Lane: Game mode
Needs: -
Branch: night/U4-the-free-ride-map-s-labels

## Task

The first real-display render of the free-ride map (#72, 1920 × 1080, Windows, `main` at e321134) shows its names printed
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

- [x] The label placement is a function a test can call without drawing, returning each label's text and `Rect2` (measured
      with the theme's default font at its size).
- [x] Headless, on Seattle and on each ski area, at the map's size in a 1920 × 1080 and a 1280 × 720 root, no two placed label
      rects intersect, none crosses the map's rect, and no name is placed twice.
- [x] Headless, every major mark is either labelled or listed in a label it shares, or the PR lists the marks left unlabelled
      at 1920 × 1080 on Seattle and why.
- [x] The check fails on `main` as it stands for the overlaps above, and the PR shows that output.
- [x] `test_free_ride.gd` and `test_heli.gd` pass with no check dropped, and `tools/validate.sh` passes.
- [x] A person looks at `capture_ride.gd`'s map frame at 1920 × 1080 on a display: every name reads, and no event is named twice.

## Comments

### 2026-11-06

Filed from #72's renders.

### 2026-11-12

Done in `game/scripts/map_overlay.gd`'s `labels()`, checked by the new `game/tools/test_map_labels.gd` (gate step
`map_labels`, city mode). `free_ride.gd` is untouched: the marks stay as they are for the heli and the menu's pick, and only
the names group.

**Which and why.** Both of the ways the task named, in turn:

- One label to a place: named marks within 10 px of each other (a gate's diamond reaches 9) share one label, a name a line,
  and a name already listed isn't listed again. That puts each event gate and its course's start under one name, and on
  Seattle makes 16 labels of 22 named marks.
- A placement pass: the 8 places round a point (Christensen, Marks and Shieber 1995), right first (Imhof 1975), then the
  same 16 px further out on a leader. A place lies inside the map, keeps 6 px from every other mark's symbol so that the
  nearest mark to a name is its own, and clears the labels and leaders placed before it. The fixed order is events,
  buses, runs, lift tops. Each label takes the first place that leaves every later label one, and if some are still left
  out they go first and the pass runs again, keeping the pass that leaves fewest out. Plain greedy left Queen Anne, then
  Volunteer Park, then Interlaken out by turns; without the 6 px rule, Volunteer Park's name sat 1 px from Interlaken's
  dot and read as its name.

**What a player loses.** Nothing at 1920 × 1080: every name is placed on every map, two of Seattle's on 18 px leaders (Queen
Anne to the Needle; the bus to Mt. Baker and Stevens Pass) and one of Stevens Pass's (Brennan's Trail cross). A label left
out would still show its names on hover while picking. 1280 × 720 is the same 1920 × 1080 canvas under canvas_items
stretching, drawn at two thirds.

**Checks** (load 13 to 23): `tools/validate.sh quick` ok in 110 s; `--only free_ride,map_labels,heli` passed in 141 s:
`free_ride` 141 checks ok in 100 s, `map_labels` 97 in 14 s, `heli` 132 in 27 s, none failing.

**For a person** (the last box): run `capture_ride.gd -- map` on a display, or start a free-ride and press G. In
`ride_map.png` at 1920 × 1080, does every name read, does each sit by its own mark (downtown, Kinnear Park and Queen Anne,
Admiral and Hiawatha above all), does a leader read as pointing at its mark, and is no event named twice?
`ride_map_baker.png` shows the Legendary Banked Slalom, named once now.

### 2026-11-23

The display check, rendered on the Windows desktop at 1920 × 1080, fullscreen, the High preset, on `main` at `65b7c32` with its data rebuilt for that commit (`make city-scene resort-scenes`, `suzzallo`, `underground`, `needle`, `library`); `capture_ride.gd` (all views) exit 0, `capture_ride: PASS`, and `capture.gd -- --riders` exit 0, no SCRIPT ERROR in either log. The deciding frames are on the orphan branch `scratch/captures-0df0f55` (`f087764`), named by task; all 231 are in `D:\dev\skiattle\game\captures\` on the desktop. Judged by the desktop's agent and the owner's agent at the owner's
request (`U4_ride_map.png`): every label reads, and each of the 5 events is named once, those that share a place grouped
("Admiral Way cross / Admiral to Alki Beach", "Hiawatha Playfield biathlon / West Seattle zombie survival"). Seen as well,
and filed as U7: the map's key line ("You: pink … G: close") prints over the HUD legend's last line, and the pink
you-are-here triangle touches the "F" of "First Hill to Smith Tower". All boxes ticked, so this closes.
