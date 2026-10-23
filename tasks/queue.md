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
| reviewer | claude-opus-5-5 | model that reviews each finished PR |

## Order

The first task whose `Needs` have all closed and whose lane has no open PR is next.

1. T1 Traverse at low speed across steep slopes
2. G1 The game loop, SSX-style
3. S1 Street spots in the game
4. K1 Baker from its own point cloud
5. S6 Reference list of urban ski spots
6. B1 Biathlon: ski and shoot
7. V1 Graphics settings and a look pass
8. D1 Rider profiles (after T1)
9. R4 Tree runs in the city
10. K2 Baker's trail map, lifts and lodges (after K1)
11. R2 Free-ride and cross-country (after B1)
12. S2 Grinds (after S1, D1)
13. S3 Air tricks, landings and crashes (after D1)

Everything below the line waits for G1 to confirm it belongs in the loop: D3, S4, S5, C1,
R3, X1, M1, K3, E1, D2.
