# N1: Windows-only gate results: High Point on the board and Crystal's events

State: open
Status: ready-for-human
Lane: Windows
Needs: -
Branch: -

## Task

#72's gate on the Windows desktop (`your-desktop`, 2026-11-05, that branch merged with `main` at e321134) failed two checks
that pass on the Mac. Neither was loosened and no baseline was lowered. Find out why each differs, on that machine, and say so.

1. **The board sinks on High Point at Colman Pool, in every order.** It sinks at 3,368 m and 396.6 s in every order
   `ride_order.sh` rode there: alone in a new scene, after Lumen Field's big air, after Red Square, and 13th in the gate's set.
   By the trace it is on the pool's water from 394 s at 9.55 m/s, down to 6.53 at 396 s, and sinks under the board's 5.3 m/s
   stall before the far side. The Mac's board meets the water at 10.84 m/s and leaves at 5.94, 0.64 m/s to spare (README, What
   rode before a ride). Godot 4.7.2 (`ed1daf0bf`, checked against its SHA-512) gives the same to the tick, so it isn't the
   engine build. Before T4 that machine's board finished it in the set, at 648.6 s.
   **The likely difference is the data, unconfirmed:** that machine rebuilt everything from `05_sources.py` on Geofabrik's
   2026-11-01 OSM extract (282,119 footprints against the Mac's 276k), and the two haven't been told apart.
2. **`resort_events` fails at Crystal, twice:** the Exterminator rides 83.5 s against limits set for about 95 s, and the 100 m
   off-line check reads 18 m. Crystal's ground there is partial: rockyweb answered 217 of 220 requests with 429, 3 of 134
   parts arrived in 86 min, and the fetch wasn't restarted. Its OSM is newer too.

The nightly gate of 2026-12-22 ran on the desktop, on `main` at abe0369, and failed two more that pass on the Mac (the
checks in #20). Each fails the same way when run again:

3. **`resort_winter` finds too few crowned trees at Crystal.** Halfway down I-5 it counts 540 trees in 300 m and 124 with
   crowns, and `test_resort_winter.gd:355` wants more than 200. The rest of that check holds: none drawn other than once,
   1 of 88 tiles marked. **The likely cause is Crystal's partial point cloud (2, above), unconfirmed.**
4. **`bus` looks for "The bus broke down" one frame too early.** `test_bus.gd` boards a bus to a map that doesn't exist, waits
   10 physics frames (line 181) and wants the message up (line 185). The load runs on a thread, so when it reports its failure
   depends on the machine. Here the message came 1 frame and 0.7 to 0.8 ms after the check, in 2 of 2 probes, so the game is
   right and the test races it. A wait until `maps._loading` is empty, with a limit, would hold on any machine.

**This doesn't duplicate T5.** T5 gives the board a measured margin over `v_plane` at Colman Pool, on the Mac, in every order.
This task finds why the Windows ride arrives 1.3 m/s slower, so T5's margin is set against a known cause and not a guess. If
the cause is a real difference in the ground, T5's margin has to cover it, and the PR says by how much.

Since e321134, `main` has taken O1 (#87, the Sound's collider over the whole map), which is near Colman Pool, and G4 and L4.
Ride it again on `main` first.

## Touches

Nothing the game runs, and one test, `game/tools/test_bus.gd` (4). The README's Windows section ("Differences from the Mac"
and known limits), and what the findings ask: for the board, a comment the owner moves into T5; for Crystal,
`make fetch-crystal` and a rebuild of Crystal on that machine.

## Done when

- [ ] On the Windows desktop, on a named commit of `main`, the board rides High Point alone (`test_runs.gd`, as the gate's
      `city_runs_snowboard` does), and the PR gives the result and its speeds onto and off Colman Pool.
- [ ] The Mac and the desktop record `tools/ride_trace.sh record` for the city with `TRACE_RIDERS=snowboard` on that commit,
      and `diff` names the tick and the distance along High Point where the two first part.
- [ ] The PR gives the SHA-256 of the files that feed High Point's ride on each machine (the city's generated `game/` files the
      course, its terrain and Colman Pool are read from, and `data/work/osm.gpkg`'s extract date) and names which differ.
- [ ] The desktop rides High Point on the board with the Mac's inputs for it, and either it then matches the Mac's trace,
      which confirms the data, or the PR names what else differs.
- [ ] Crystal's point cloud finishes on the desktop (`make fetch-crystal`, then `make resorts AREAS=crystal`, README "Windows"),
      `test_resort_events.gd` runs again there, and it passes, or the PR gives the Exterminator's time and the off-line distance
      with the cause.
- [ ] On that finished Crystal, `tools/validate.sh --only resort_winter` passes on the desktop, or the PR gives the count of
      crowned trees halfway down I-5 with the cause.
- [ ] `test_bus.gd` waits for the load to report its failure, within a limit, before it looks for the message, and
      `tools/validate.sh --only bus` passes on the desktop and on the Mac.
- [ ] The README's Windows section says what was found, with the figures, and no baseline or limit is lowered.

## Comments

### 2026-11-06

Filed from #72's Windows gate. It is `ready-for-human`, as V2 is, because it runs on the Windows desktop, and the overnight
dispatcher launches workers on the Mac; an agent can do all of it there by day when the owner asks. Create the matching
branch on the Mac when launching it there, or the dispatcher can launch it again (`tools/tracker.sh taken` reads the Mac's
branches). The desktop is free by day; its checkout is `D:\dev\skiattle`, and the owner asked that nothing be written to `C:`.

### 2026-12-23

Added 3 and 4, from the nightly gate of 2026-12-22, which moved to the desktop and started over there. It ran 69 of the 70 steps on abe0369
(not `net`, which the README leaves to the Mac), in groups of `tools/validate.sh --only`, two maps at a time. Four failed:
`resort_winter`, `bus`, `resort_events` (2) and `tools`. What it says about the rest of this task:

- **1 may be settled.** The board finished High Point to the Fauntleroy ferry in 683.5 s with 0 falls, among 21 of 21 city
  runs, and `ride_order` had 12 of 12 orders ride as the run does alone. Its speeds onto and off Colman Pool weren't recorded,
  so the first box stays open.
- **2 still fails,** with new figures: the Exterminator rides 78.6 s on skis against limits set for the Mac's ground, and the
  100 m off-line check reads 19 m. I20 changed the autopilot's braking since the 83.5 s above.
- **`tools` can't pass on Windows as it stands:** `test_tools.sh` looks for `game/riders/snowboard.tres` where
  `check_copies.py` prints backslashes, and `test_street_sites.py` makes a symbolic link, which the account may not (#23 found
  both). Its check that two rides ride at once also failed beside other steps, 6 s against a limit of 4, and passed 3 of 3
  with the machine quiet, at 3 s.
