# V2: Bench everything together, and write down when to worry

State: open
Status: ready-for-human
Lane: Look
Needs: -
Branch: -

## Task

The owner asked on 2026-11-03 whether Godot is still enough. The frame figures behind the answer are old
or partial. The README's table is the owner's bench of 2026-10-23 on an M3 Pro, where Ultra's slowest stop,
downtown, has 1.9 ms to spare at p95 (14.77 ms of the 16.7 ms at 60 fps). Everything merged in #73 came after
it: the jointed figure, rivals and ghosts, sound, the spot book, boughs, free ride. The Windows bring-up's
bench on an RTX 4070 SUPER ran before #73 as well.

Run `tools/bench.gd` on the owner's Mac and on the Windows desktop on one commit of `main`, and add the case
nobody has timed on a display: a 16-rider cross, since X1's README lists that frame rate as unmeasured. Report
the game logic's share of a frame beside the total, so a later reader can tell logic from drawing.

Then write the rules for what to do with the numbers into the README's Graphics settings section, so a tight
frame leads somewhere other than a rewrite:

1. Draw less: detail by distance, instancing, fewer shadow casters.
2. Move the specific slow code to C++ through GDExtension, as Terrain3D already is, and keep the rest in Godot.
3. Only then consider another engine.

And what to watch for, which would reopen the question: game logic costing more than a few ms a frame on a
display after profiling, a feature the engine can't do at all, or the look task (V3) finding that the engine
and not the content sets the limit.

## Touches

`game/tools/bench.gd`, README (Graphics settings).

## Done when

- [ ] `bench.gd` times a 16-rider cross, with the game logic's share of the frame reported.
- [ ] The README's bench table has every preset on the Mac and the desktop, on one named commit, with the old figures kept for comparison.
- [ ] The README states the three steps and what to watch for.

## Comments

### 2026-11-03

Filed from the owner's notes on the engine question. It is `ready-for-human` because the Mac's run needs the
owner at the display (`AGENTS.md`, "Headless means no pictures"), so the dispatcher won't launch it. An agent
can write the `bench.gd` change and run the desktop's half when the owner asks; the desktop is free by day.
