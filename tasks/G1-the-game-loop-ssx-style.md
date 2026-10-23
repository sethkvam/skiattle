# G1: The game loop, SSX-style

State: open
Status: ready-for-agent
Lane: Design
Needs: -
Branch: -

## Task

*Owner idea: "ideate on game loop - ssx style (races + slopestyle + big air + freeride)".*
The map has ten city runs, 252 ski-area runs and a clock, and this file plans biathlon,
tricks, scoring and rivals, but nothing yet ties them into a game. Write
`docs/GAME_LOOP.md` with:

- how SSX Tricky and SSX 3 structure play (race heats, showoff events, medals, unlocks,
SSX 3's open mountain), and the real formats behind the four the owner named: ski and
snowboard cross heats, slopestyle and big air (run formats and judging criteria from
the FIS rules), and freeride (the Freeride World Tour's judging). Cite each.
- one event of each kind on the map, built from existing runs, street spots and pistes
where they fit, with its length, vertical and pitch measured on the engine ground. Big
air needs a jump: say where it goes, and size it by its equivalent fall height
(McNeil, Hubbard and Swedberg, 2012).
- the loop: what a player does in a 20-minute session and over ten hours, what earns
what, and where the bus to the ski areas fits.
- the tasks in this file the loop needs, in order, and what it changes in each (S4, X1
and M1 most).

## Touches

new `docs/GAME_LOOP.md`; this file (order and task text). Tasks with an open PR stay as they are.

## Done when

- [ ] Every format and figure is cited.
- [ ] Each of the four event kinds has a course on the map whose measured numbers fit its format, or the doc names what's missing and the task that supplies it.
- [ ] Ready and Next follow the doc's order, and each task it changes is edited to match.

## Comments
