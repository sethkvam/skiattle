# Queue

What the overnight dispatcher (`docs/OVERNIGHT.md`) works through, in order. Edit this
file by day; the dispatcher reads it at every tick and never edits it.

## Settings

| Setting | Value | Meaning |
|---|---|---|
| hours | 22:00–08:00 | local time when the dispatcher may launch work; outside it, it only reports |
| max_parallel | 3 | worker threads running at once |
| max_launches_per_night | 6 | new workers per night, so two usage windows at most are spent |
| auto_merge | off | `on` merges a PR whose gate and review both pass; `off` leaves every PR open with a verdict comment |
| worker_provider | claude | `claude`, `codex`, or `alternate` (switch after each rate limit) |
| dispatcher_model | claude-opus-5-5, effort low, fast mode off | what each tick runs on; set by the thread that registers the scheduled task (`docs/OVERNIGHT.md`, "Scheduling") |
| worker_model | claude-opus-5-5, effort xhigh, fast mode off | what a worker is launched with when its task has no `Model:` line; passed explicitly, because a launched thread otherwise inherits the dispatcher's model |
| reviewer | claude-fable-5-1, effort high | model and effort that review each finished PR; a different model from the workers', so it doesn't share their blind spots |

The dispatcher, workers and reviewers run on Opus or Fable. A task's `Model:` line names another
model only when the owner asks for it. Subagents they start can use what suits the job, such as
`sweep` on Haiku for a search.

## Order

The first task whose `Needs` have all closed, that nobody has taken, and whose lane holds no
taken task is next; a taken task that has merged and waits on a person with
`Status: ready-for-human` holds no lane (`tools/tracker.sh`). Each "after" names the tasks still
open. A task waiting on a person is not listed, because it is never launched again: A1, E1, H1, K3,
S2, S8, W1 and Z1 today. Nor is X2, which waits on the owner playing it (`Status: needs-info`).

The owner set this order on 2026-11-03 (#74), and tasks closed by then are gone from it. T4 comes
first because a run's result depends on what rode before it, and whatever measures a ride after it
should measure one that doesn't. G6, S9 and G5 stop the ticks, the rebuild and the gate failing for
reasons outside the work under test, and G4 makes F1's start check hard. L3 and L4 come ahead of Q2:
Q2 makes the career file matter more and builds on the picker. The rest keep the backlog audit's
ranking by what a player would notice (#51) and then G1's order (`docs/GAME_LOOP.md`, section 4), with
R5 just ahead of F2: both change `51_runs.py` and rebuild the city, and R5 is the smaller. A place here
orders launches, and only `Needs` holds a task back until another has merged.

1. T4 Reset the rider fully in place()
2. G6 Say so when the main checkout needs a rebuild
3. S9 Retry a failed read of the lidar tiles
4. G5 Survival's tick budget by a reference workload
5. G4 A hard start check in test_runs.gd
6. T5 The board's Colman Pool margin (after T4)
7. G7 Stable test sorts and two unexplained drifts (after T4)
8. L3 Save the career outside the physics tick
9. L4 Fold the races, and other maps' events behind their bus entries
10. D4 Skins in free-ride
11. O1 The Sound's water all the way to Alki and Fauntleroy
12. Q2 Progression: goals that open the next map
13. R5 Ease the Interlaken ravine's falls
14. F2 Ride the fall lines in the gate
15. P3 Split ride.gd: the modes out of the ride
16. M1 Multiplayer: race a cross heat together
17. E2 More secret buildings (after E1)
