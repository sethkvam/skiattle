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
open. A task waiting on a person is not listed, because it is never launched again: Z1, K3 and S2
today. Tasks 1 to 12 are the backlog audit's, in its ranking by what a player would notice (#51,
2026-11-03). The rest keep G1's order (`docs/GAME_LOOP.md`, section 4), with S8 ahead of the other
City map tasks because its rules come from S6.

1. F1 Starts on the snow: Red Square, High Point and James Street
2. P1 Pause, a results line and the controls on screen
3. A1 Sound
4. H1 The rider as a jointed figure
5. O1 The Sound's water all the way to Alki and Fauntleroy
6. L2 Events at the ski areas: the crosses, Bear Pits and the Exterminator
7. Q1 The spot book: street spots as things to find
8. Q2 Progression: goals that open the next map (after S4)
9. F2 Ride the fall lines in the gate
10. G2 The gate fails on a scene older than its inputs
11. W1 Web slinging
12. P3 Split ride.gd: the modes out of the ride (after S4, X1, R2)
13. X1 Ghosts and rivals
14. R2 Free-ride and cross-country (after X1)
15. S4 Score, combos, boost and judging
16. D2 Splitboard and skinning uphill (after R2)
17. M1 Multiplayer: race a cross heat together (after X1)
18. C1 Off the skis: walk and climb buildings (after R2)
19. R3 Phone a heli (after R2)
20. S8 Street spot rules for bars, gaps, wallrides and drops
21. R4 Tree runs in the city
22. E1 Secret buildings, the Central Library first (after R4)
