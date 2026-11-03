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
| dispatcher_model | claude-sonnet-5-5, effort low | what each tick runs on; set by the thread that registers the scheduled task (`docs/OVERNIGHT.md`, "Scheduling") |
| worker_model | claude-opus-5-5, effort xhigh, fast mode off | what a worker is launched with when its task has no `Model:` line; passed explicitly, because a launched thread otherwise inherits the dispatcher's model |
| reviewer | claude-fable-5-1, effort high | model and effort that review each finished PR; a different model from the workers', so it doesn't share their blind spots |

## Order

The first task whose `Needs` have all closed, that nobody has taken, and whose lane has
no open PR or taken task is next. Each "after" names the tasks still open. The order is
G1's (`docs/GAME_LOOP.md`, section 4), with T2 first because it is the one open bug in the
Rider lane, with S7 and S8 ahead of the other City map tasks because their rules come from S6,
and with Z1 ahead of X1 at the owner's word (2026-11-01).

1. T2 Leave the snow at a lip
2. B1 Biathlon: ski and shoot
3. Z1 Zombie survival: ride and shoot (after B1)
4. X1 Ghosts and rivals (after B1)
5. R2 Free-ride and cross-country (after X1)
6. S4 Score, combos, boost and judging
7. S2 Grinds
8. D3 Snowskate with skate tricks
9. S5 Wallrides and banks up buildings
10. D2 Splitboard and skinning uphill (after R2)
11. M1 Multiplayer: race a cross heat together (after X1)
12. C1 Off the skis: walk and climb buildings (after R2)
13. R3 Phone a heli (after R2)
14. K2 Baker's trail map, lifts and lodges
15. K3 The Legendary Banked Slalom at Baker (after K2)
16. S7 Street spot finder rules from the S6 recall table
17. S8 Street spot rules for bars, gaps, wallrides and drops (after S7)
18. R4 Tree runs in the city
19. E1 Secret buildings, the Central Library first (after R4)
