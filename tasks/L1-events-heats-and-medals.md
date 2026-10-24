# L1: Events, heats and medals

State: open
Status: ready-for-agent
Lane: Game mode
Needs: -
Branch: -

## Task

*From G1 ([docs/GAME_LOOP.md](docs/GAME_LOOP.md)).* Turn runs into events. An event is a
course on the map plus a format:
- **Timed run:** today's runs.
- **Cross:** one timed qualification run seeds a knockout. Heats are 4 riders, the top 2
  go through, and it ends in a big and a small final (FIS ICR 5501.1.1, 5502.1, 5702.1).
- **Judged run:** best of 2 (ICR 3502.1).
- **Big air:** best 2 of 3 jumps, and the two counting jumps must be different tricks
  (ICR 3502.3.1).
- **Freeride:** one run down a face from a start gate to a finish, with no line to follow
  and no reset for leaving one.

Cross medals go by place in the big final. Judged medals go by score thresholds, as in SSX
Tricky's Showoff (Garibaldi's gold, silver and bronze: 55,000, 40,000 and 25,000 points).
A career file keeps medals and best results, like best times, and the run menu lists events
by venue.

Place the doc's four events as data, from the stretches in
`data/out/game_loop_courses.json`:
- the Admiral Way cross (the run's first 1296 m);
- the Kinnear Park slopestyle (its first 696 m);
- the Lumen Field big air (J1 builds it);
- the Cowboy Cliffs freeride face at Stevens.

Until X1, a heat's other riders are the autopilot at three speed caps. Until S4, judged
events take their scores from a hook.

## Touches

`ride.gd` (events, the menu, the HUD's heat positions), new `scripts/events.gd`, new `game/events.json`.

## Done when

- [ ] A headless test runs the Admiral Way cross end to end under the autopilot: a qualification time, and a bracket seeded from it; heats where the top 2 go through, then a big and a small final; a medal saved to the career file and read back after a restart.
- [ ] Scripted score lists come out ranked by slopestyle's best-of-2 and big air's best 2 of 3 different tricks.
- [ ] The Cowboy Cliffs event starts at its gate and finishes at its arch with no line reset.
- [ ] Every existing ride test holds its count.

## Comments
