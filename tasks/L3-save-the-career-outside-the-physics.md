# L3: Save the career outside the physics tick

State: open
Status: ready-for-agent
Lane: Game mode
Needs: -
Branch: night/L3-save-the-career-outside-the-physics

## Task

`Career.save()` (`events.gd:248`) opens the file with `FileAccess.WRITE`, which truncates it, then writes the JSON and closes it. Before Q1 that ran at the end of an event. Now it also runs on every first find (`spot_book.gd:167`) and every knock (`ride.gd:1762`), and a grind's find runs inside the rider's physics tick (#62's review, finding 4; #69's, finding 7). The other callers are `ride.gd:1876`, `1890`, `1970` and `2002`.

A quit or crash between the truncate and the close leaves a cut file. `Career._init` (`events.gd:235`) then parses nothing, `d is Dictionary` is false, and every medal, best, find and grudge reads as empty. The next save writes that emptiness back, so **a crash mid-save can lose a career**. That is from reading: the window is milliseconds and nobody has seen it happen. The cost of the write itself isn't the concern (#62's review: under 1,300 entries).

- **Write to a temp file and rename** over the career file, in the same folder, so the file is always a whole save.
- **Deferred off the tick.** `save()` marks the career dirty and writes once after the physics step, so two finds in one frame write once. A `flush()` writes now, for a quit and for tests. Saves must still reach the disk on a quit from any state.
- **A cut file loads safely.** Don't take it for a new career: move it aside as `<file>.bad`, start empty, say so on the screen, and let no later save overwrite it. A leftover temp file is ignored.
- **Windows.** The Windows machine runs the game now (#72). Whether Godot's rename replaces an existing file atomically there isn't checked. Read the engine's source or test it, and say which.

`rider.json` and the best times (`ride.gd:776`, `:844`), ghosts (`ghost.gd:170`), secrets (`secrets.gd:292`) and settings (`settings.gd:189`) truncate the same way; whether any of them runs in a physics step hasn't been checked. Leave them unless the helper makes it one line each, and say which went in. Best times are the one a player would miss.

## Touches

`scripts/events.gd` (`Career`), `scripts/ride.gd` and `scripts/spot_book.gd` only if a caller needs it, a test on a scratch folder (`Scratch.saves()`, as P1's tripwire asks), and the tests that read the file straight after a save, such as `test_spot_book.gd`. `ride.gd` means a ride review, though nothing here should move a ride.

## Done when

- [ ] **A load test of a cut file.** A career file cut at half, at one byte and at nothing loads with no script error and reads empty; the cut file is kept as `<file>.bad`, a later save leaves that copy alone, and a message says what happened.
- [ ] A partial temp file beside a good career is ignored and the good one loads, and a save replaces the file by rename: a test checks the temp is gone and the whole file parses after each save.
- [ ] A save asked for inside a physics step writes nothing until it has returned, two finds in one frame write once, and `flush()` and a quit write at once.
- [ ] The PR says how a rename over an existing file behaves on Windows, and how it knows.
- [ ] `tools/ride_trace.sh diff` shows every trace byte for byte the same, and `tools/validate.sh` passes, including `test_spot_book.gd`, `test_rivals.gd`, `test_events.gd` and `test_secrets.gd`'s restart.
- [ ] The `ride-reviewer` read it and the PR answers each finding.

## Comments

### 2026-11-03

Filed from #62's and #69's reviews, and #73's list of findings left. No player's career has been reported lost.
