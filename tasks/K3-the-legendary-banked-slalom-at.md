# K3: The Legendary Banked Slalom at Baker

State: open
Status: ready-for-human
Lane: Baker
Needs: K2, D1
Branch: night/K3-the-legendary-banked-slalom-at

## Task

Mt. Baker has held the Legendary Banked Slalom since 1985, a snowboard race down a
natural halfpipe gully. Build its course from published sources: location, length,
vertical and number of turns, with each figure cited. Cut the banked turns into the
gully. Score it the event's way, with the best of the timed runs. Snowboard by default
(D1); skis allowed.

## Done when

- [ ] The course's length and vertical on the map match the cited figures within 5 %.
- [x] The autopilot finishes it on the board and the skis, and best times keep per profile.

## Comments

### 2026-11-02

Built on `night/K3-the-legendary-banked-slalom-at`: 66024d3 and b6c63fe. Baker's race is an event with its own course
(README, The Legendary Banked Slalom): 616 m and 153.7 m down the Natural Halfpipe, 23 gates and banks that stand only
while it is ridden, the faster of two timed runs, on the board by default or on skis. `test_banked_slalom.gd` checks the
second box: the autopilot finishes on both (1:04.83 and 1:04.33 at best) and each keeps its own best, read back after a
restart. Baker rides 45/45 on each, and its other 44 runs ride as before (time, top speed, offset, hits, falls).
`tools/validate.sh`: ok (all) in 906 s, on `main` at 57ded9f, on Baker's data rebuilt in the worktree.

**For the owner: the first box stays open, because no published figures can tick it.** The only length published is
"500 feet" (152 m), and the course can't be that long: it is 152 m in the 2025 winner's 69.19 s, walking pace. The line is
4.0 times it. No source gives a vertical or a finish, so the 500 ft is read as the fall, and that reading sets the finish, so
the 0.9 % it comes to proves nothing. Either accept the reading and reword the box, or get a measured length and finish from
the resort. The 23 turns come from a search result quoting The Snowboarder's Journal: the page answered 429 to every fetch.

Nobody has seen the banks, the gates or the board in the gully: pictures need a display. Ride it from Baker's menu and look at
whether the poles stand on the snow and the banks read as banks.

The ride review found nothing blocking; the PR answers each finding. Main's Baker data has 38 runs, from before K2, under a
baseline already at 44, so it needs rebuilding before the gate can pass there (the PR has the steps).
