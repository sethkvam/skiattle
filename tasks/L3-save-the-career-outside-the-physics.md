# L3: Save the career outside the physics tick

State: closed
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

- [x] **A load test of a cut file.** A career file cut at half, at one byte and at nothing loads with no script error and reads empty; the cut file is kept as `<file>.bad`, a later save leaves that copy alone, and a message says what happened.
- [x] A partial temp file beside a good career is ignored and the good one loads, and a save replaces the file by rename: a test checks the temp is gone and the whole file parses after each save.
- [x] A save asked for inside a physics step writes nothing until it has returned, two finds in one frame write once, and `flush()` and a quit write at once.
- [x] The PR says how a rename over an existing file behaves on Windows, and how it knows.
- [x] `tools/ride_trace.sh diff` shows every trace byte for byte the same, and `tools/validate.sh` passes, including `test_spot_book.gd`, `test_rivals.gd`, `test_events.gd` and `test_secrets.gd`'s restart.
- [x] The `ride-reviewer` read it and the PR answers each finding.

## Comments

### 2026-11-03

Filed from #62's and #69's reviews, and #73's list of findings left. No player's career has been reported lost.

### 2026-11-04

Closed in the PR for `night/L3-save-the-career-outside-the-physics`, commits `5eba1fd`, `5a7649c`, `c72203e`, `3dadc82` and this note.

- **Boxes 1 to 3** are `test_career.gd`, the gate's `career`, `career_quit` and `career_after_quit` steps, and a real grind's find in `test_spot_book.gd`. Breaking each guarantee in turn failed its check: `save()` writing straight away, `_exit_tree` not flushing, a write in place, a whole temp not taken back, a second `.bad` replacing the first, a queued write holding no reference.
- **The read-back has no gate check.** It ran once by hand under `ulimit -f 40`: a 214 kB save returned false and left the career as it was. Without the read-back the same save returned true and cut the career.
- **Box 4:** a rename over an existing file isn't atomic on Windows, from reading `DirAccessWindows::rename` at the engine commit the game runs, `ed1daf0bf`: it deletes the target, then calls `MoveFileW`. Nobody has run this on Windows. A load takes a whole temp back when the file is gone, which covers the gap.
- **Box 5:** `tools/ride_trace.sh diff` on main's frozen copy (`308ada2`) and this branch's (`5a7649c`, with no script or `test_runs.gd` change since): all 12 traces the same, 822 rides, 42,709 simulated seconds. `trace_game_mode.gd`, which goes through `ride.gd`: 87,119 ticks, byte for byte the same (SHA-1 `7731f07`). `tools/validate.sh` on `3dadc82`: `validate: ok (all)` in 1,709 s, at a load of 3.5 to 8.3. An earlier run on `c72203e` failed at `events`, from a test bug `3dadc82` fixes.
- **Box 6:** the `ride-reviewer` read `5eba1fd`. The PR answers its five findings.

Went into the helper: the best times, `rider.json`, the secret buildings and the settings. Stayed out: ghosts, since `store_var` isn't one line. Best times, secret buildings and ghosts all save inside a physics step; rider and settings save from the menu.
