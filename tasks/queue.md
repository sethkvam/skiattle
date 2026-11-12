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
| reviewer | claude-fable-5-2, effort high | model and effort that review each finished PR; a different model from the workers', so it doesn't share their blind spots |

The dispatcher, workers and reviewers run on Opus or Fable. A task's `Model:` line names another
model only when the owner asks for it. Subagents they start can use what suits the job, such as
`sweep` on Haiku for a search.

## Order

The first task whose `Needs` have all closed, that nobody has taken, and whose lane holds no
taken task is next; a taken task that has merged and waits on a person with
`Status: ready-for-human` holds no lane (`tools/tracker.sh`). Each "after" names the tasks still
open. A task waiting on a person is not listed, because it is never launched again: A1, E3, G6, H1, H2,
K3, L4, R6, S8, U1, U2, W1 and Z1 today. Nor is X2, which waits on the owner playing it (`Status: needs-info`), N1,
which runs on the Windows desktop when the owner asks, or V2 and V4, which are the owner's to do
(both `Status: ready-for-human`).

The owner set this order on 2026-11-03 (#74), and tasks closed by then are gone from it. T4 comes
first because a run's result depends on what rode before it, and whatever measures a ride after it
should measure one that doesn't. G6, S9 and G5 stop the ticks, the rebuild and the gate failing for
reasons outside the work under test, and G4 makes F1's start check hard. L3 and L4 come ahead of Q2:
Q2 makes the career file matter more and builds on the picker. The rest keep the backlog audit's
ranking by what a player would notice (#51) and then G1's order (`docs/GAME_LOOP.md`, section 4), with
R5 just ahead of F2: both change `51_runs.py` and rebuild the city, and R5 is the smaller. A place here
orders launches, and only `Needs` holds a task back until another has merged.

On 2026-11-06 the owner placed the tasks filed from #72's first real-display renders (#89): U1, U2 and
U3 ahead of Q2, since every ride shows the HUD and Q2 builds on the picker; U4, U5, R6 and W2 ahead of
P3, so that P3 moves code their layout checks already cover; H2 after T5 and G7 in the Rider lane; and
E3 ahead of E2, which reuses the library's door. T4, S9, G5, G4, L3 and O1 have closed and left the
list; G6 and L4 have merged and wait on a person. The same day the owner closed E1 and S2, whose boxes were all
ticked (E1's look inside came with #72's renders; S2's playtest is under "Needs a person" in
`tasks/README.md`), and placed T6 after H2 in the Rider lane: it is T4's leftover, three snowskate rides
that part on a trunk-and-ground contact with no pass or fail changed, so it waits behind T5, which keeps
the gate's skim from flipping, and H2, which a player sees.

On 2026-11-11 the tasks that had closed (T5, G7, T6, D4, R5, F2, P3) or merged to wait on a person (H2,
U1, U2, R6, E3) left the list; the rest keep their order. The same day the owner filed G10, I9, I10 and I11 from
the coupling investigation and asked for them in that order, after the rest.
Then they moved G10 to the top: it cuts the ride runs of every change that can move a ride, from about 14
minutes to about 2½.

1. G10 Run the ride steps side by side
2. U3 The controls page's fold and its trick keys
3. Q2 Progression: goals that open the next map
4. U4 The free-ride map's labels print over each other
5. U5 Race name tags that don't pile up
6. W2 The web's views: a trunk in the capture, a wall in the chase camera
7. M1 Multiplayer: race a cross heat together
8. E2 More secret buildings
9. I9 Contract tests between the autopilot and the rider
10. I10 One home for each number the rider's files copy
11. I11 Report each run's margin to its limits, not only pass or fail
