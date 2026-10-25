# T3: The snowboard on steep ground

State: closed
Status: wontfix
Lane: Rider
Needs: D1
Branch: -

## Task

*From the K stack (K4, K7 and K6), merged with D1.* On Crystal's ground from its own point
cloud (K4, with the climb-aware reroute added for D1), the autopilot rides every run on skis,
and every run at Baker and Stevens on the snowboard, but the board fails two of Crystal's
double blacks, both on steep ground where the skis pass:

- **pickhandle ridge**: the board comes to a lip near 1,220 m at 18.8 m/s where the autopilot
  allows 9.6, flies 2.6 s, and lands 16 m off the line in the area's run (21 m ridden alone).
  The ride test allows 12 m; the skis stray 8.5 m. On K4's earlier line the board passed it in
  the area's run (9.2 m off) but failed it ridden alone (17.2 m off, a fall at 1,495 m), so it
  depends on what rode before it.
- **Northway Bowl**: down a 40–56° pitch into a traverse across 38–40° ground, both riders
  land hard near 70 m with a tree in the landing. The skis lose 6.1 m/s to it, the board
  16 m/s; the test fails a hit over 8 m/s. On K4's earlier line the board fell at a 52–56°
  ledge and then hit a trunk in the air at 9.95 m/s.
- **Traverses**: climbing across a side slope of about 45° on an earlier I-405 line, the board
  slid 18 m off the line where the skis held. That line is gone, but the weakness stands.

The owner (2026-10-24): "don't make it too too easy. it's realistic that some advanced routes
are easier on skis." The bar is the ride test's rules (finish, no hit over 8 m/s, within 12 m
of the line, never stalled), not the skis' times or falls: more falls and slower runs on the
board's double blacks are fine.

Where to look first: why the board can't brake to the autopilot's allowed speed before a lip
on steep ground (the profiles share `mu_brake`, so look at how the board's brake and sideslip
act in its sideways stance), and why it slides on steep traverses where the skis hold. Edge
grip isn't it: `grip_heel` raised to the skis' 10/s left I-405's slide and added falls on
other runs (10 on 8 runs, against 5 on 4).

Keep K4's lines and the ride test's limits as they are. K4's reroute is still being revised
after a ride review of `14cedad` (#21), so start once `.work/k4-crystal/README.txt` names a
build later than `14cedad`, and re-measure the two runs on it. Ride that copy of K4's built
Crystal: rebuilding it from nothing downloads 2.9 GB from rockyweb (about 2 h 20 min). Clone
`game/resorts/crystal` and `data/resorts/crystal` from it into your worktree with `cp -cpR`
after `tools/link_main_data.sh`, then run Godot's `--import`. `main`'s game code is the K
stack's, so nothing else needs merging.

## Touches

`game/scripts/rider.gd`, `game/scripts/autopilot.gd`, `game/riders/snowboard.tres`,
`game/tools/test_rider_physics.gd`.

## Done when

- [ ] `test_rider_physics.gd` checks what the fix changes on both profiles (for example,
  braking to a set speed down a 40° slope, holding a traverse across 45°), and passes.
- [ ] On K4's Crystal, `test_runs.gd` rides 139/139 on the snowboard in the area's full run,
  and every area keeps its baseline on both profiles, on `main`'s data and on K4's Crystal.
- [ ] The skis' ride traces on `main` are unchanged, or the PR names each run that changed
  and why (`docs/OVERNIGHT.md`, "Review"; ask the `ride-reviewer` subagent to read the diff).

## Comments

### 2026-10-24

Filed by the Main thread while bringing K4, K7 and K6 up to date with D1. The K stack waits
for this task: PR #21 (K4) can't merge while the board fails these runs. T2 is in the same
lane; this one goes first.

### 2026-10-25

The failures this task was filed for are gone. With K4's reroute revised after three ride reviews
(42d93ca, #21), the board rides every run at all three areas, Northway Bowl and pickhandle ridge
included, in the area's run and alone; it took no rider change. Two weaknesses seen on the earlier
lines are unmeasured on the current ones: the board slid 18 m off a line climbing across a 45° side
slope where the skis held, and could not slow to the autopilot's speed before a lip on steep ground.
The owner decides whether to keep this as a board task with new checks for those, or close it.

### 2026-10-25, closed

Closed as `wontfix` on the owner's word, with its boxes unticked: the two failures it was filed
for went away without a rider change, so nothing here was built. The notes above keep the two
unmeasured weaknesses, the slide across a 45° side slope and the speed before a lip on steep
ground, for a new task if a run shows them again. The text above predates K4's merge (#21):
Crystal's own point cloud is on `main` now, and `.work/k4-crystal` is no longer needed.
