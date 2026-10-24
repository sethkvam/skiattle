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
no open PR or taken task is next. The order is G1's (`docs/GAME_LOOP.md`, section 4);
T1, S1, S3, K1 and G1 itself have closed.

1. L1 Events, heats and medals
2. B1 Biathlon: ski and shoot (after L1)
3. X1 Ghosts and rivals (after B1, L1)
4. R2 Free-ride and cross-country (after X1)
5. J1 Built features: kickers, berms and the Lumen Field big air
6. D1 Rider profiles: ski and snowboard
7. S4 Score, combos, boost and judging (after L1)
8. S2 Grinds (after D1)
9. D3 Snowskate with skate tricks (after D1)
10. S5 Wallrides and banks up buildings
11. D2 Splitboard and skinning uphill (after D1, R2)
12. M1 Multiplayer: race a cross heat together (after X1)
13. C1 Off the skis: walk and climb buildings (after R2)
14. R3 Phone a heli (after R2)
15. K7 All 44 of Baker's tiles, from Planetary Computer (taken 2026-10-23)
16. K6 Rock faces among Baker's trees (taken, after K7)
17. K5 Stevens' ground on its DEM's frame (taken)
18. K4 Crystal from its own point cloud (taken)
19. K2 Baker's trail map, lifts and lodges
20. K3 The Legendary Banked Slalom at Baker (after K2, D1)
21. S6 Reference list of urban ski spots
22. R4 Tree runs in the city
23. E1 Secret buildings, the Central Library first (after J1, R4)

V1 waits for the owner's display (`ready-for-human`), so the dispatcher skips it.
