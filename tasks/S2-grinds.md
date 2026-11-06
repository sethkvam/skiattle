# S2: Grinds

State: closed
Lane: Rider
Needs: S1, D1
Branch: build-s2

## Task

Land on or ride into a `rail` or `ledge` aligned within 30° and you lock onto its line.
You slide with rail friction (cite a figure for a ski or board base on steel), lean to
stay balanced, and leave at the end with your speed. Losing balance means you fall off,
not crash.

## Done when

- [x] A headless test drops the rider onto a test rail at 8 m/s and it slides the length the friction predicts (±5 %).
- [x] It grinds a real OSM rail from `street_spots.json` end to end, and at 45° off it misses the lock.

## Comments

2026-11-01: Done on `build-s2`, with main (T2) merged in. `test_rider_physics.gd`: dropped on a level
rail at 8 m/s, it slid 15.02 m against 15.08 m predicted (-0.4 %), on both planks. `test_grinds.gd`: of
202 candidate rails all lock and 182 are slid end to end (rail 266, 52 m, OSM 51480299 and 48786854),
and on the longest rail 25° off locks and 45° off misses. Friction on steel (0.2) is an uncited handbook
figure and on concrete (0.3) a choice, as the README says. The ride review of the first commit found no
run that rides differently; its findings are answered in the PR. Nobody has played it: the balance
rates want a person's hands.

2026-11-02: At the owner's word the lock now fires only when the body touches the spot; it used to reach 0.5 m. `test_grinds.gd` starts on the bar: all 202 candidates lock and 183 are slid end to end. A 10° drift into a rail's side stays free to 0.371 m off the line, and 45° into it stays a wall.

2026-11-02: Ready for the owner to play. Nobody has ridden it by hand, so look at: the lean on rail 266 (52 m, OSM 51480299 and 48786854) and whether the balance rates feel right; whether locking only on contact feels fair, above all landing on a steep rail, since from 0.1 m up 12 of the 202 candidates missed; how the figure eases onto the bar; and whether the longer key legend fits on a display.

2026-11-06: Closed at the owner's word (repo-kanban-roadmap), with both boxes ticked. Nobody has played it yet: the list in the
note above moves to `tasks/README.md`, "Needs a person", so it stays in view without the task staying open.
