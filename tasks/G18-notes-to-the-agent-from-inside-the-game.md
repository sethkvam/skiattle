# G18: Notes to an agent from inside the game

State: open
Status: ready-for-human
Lane: Tools
Needs: -
Branch: feat/in-game-chat-feedback

## Task

The owner found a post on r/ClaudeAI, "If you're building a game with Claude, put a chat window inside the game", and
asked to try it here (2026-12-16). Reporting something that looks wrong meant leaving the game, taking a picture, pasting
it into the session and describing the place. Instead: press a key in the game, write a line, and an agent gets the
picture, the words and where the ride was. The post's own advice is in: the picture is taken before the window opens, the
window is in development builds only, and from its comments, marks drawn on the picture and the game's state sent with the
note.

The first version needed an agent's session listening for notes. The owner asked how a session begins listening, and for
buttons that start T3 agents, as another of their apps has (2026-12-17). So the window has Send to Claude and Send to
Codex, and each note starts an agent of its own.

Left out, to add if it earns its place: voice notes, sending a batch at the end of a session, and rendering a note's
camera again after a fix.

## Touches

`game/scripts/dev_chat.gd`, `game/project.godot` (the autoload), `tools/game_chat.py`, `game/tools/test_dev_chat.gd`,
`docs/GAME_NOTES.md`, `tools/validate.sh` (the `dev_chat` step), `tools/board.py`, `AGENTS.md`, `README.md`.

## Done when

- [x] F1 on a ride opens the window on a picture without the window in it, and typing steers nothing (`test_dev_chat.gd`).
- [x] Send asks the launcher with the note's id and branch alone, signed; a refusal keeps the note and the next try sends the same one; the reply shows in the game (`test_dev_chat.gd`).
- [x] The window, the mark and the reply read on a display.
- [x] An agent on Claude and one on Codex, started on a note from the game in a worktree on the branch played from, read it and reply (`docs/GAME_NOTES.md`).
- [x] Each launcher starts its agent when its note is sent from the game.
- [x] `tools/validate.sh quick` and the steps that load the same autoloads or read the same keys pass (`dev_chat`, `settings`, `bus`, `sound`, `sound_off`, `sound_same`, `free_ride`, `map_labels`).
- [ ] The owner sends a note from a real session, and it comes back fixed.

## Comments

### 2026-12-16

Built on `feat/in-game-chat-feedback`. A scripted ride on the Mac's display at 1920 × 1080 drew the window, the mark and
the reply, and found two faults the headless check had passed: the reply's box sat above the top of the screen (the check
now tests where it is drawn), and sending froze the ride for 1.06 s while it wrote PNGs (28 ms as JPEGs).

### 2026-12-17

The session that had to listen is gone: the window's two buttons ask a launcher, and each note gets an agent of its own.

Checks: `validate: ok (quick) in 114 s` and `validate: partial: 8 steps passed in 192 s`. A note from a scripted ride on the
Mac's display, with a question in it, was given to one agent on Claude and one on Codex, each launched by hand the way a
launcher does it. Each read the note and its marked picture and replied within 35 s.

The owner then gave each launcher thread its line, and a scripted ride on the display sent one question through each
launcher. T3 took the notes in 0.3 s (Claude) and 0.6 s (Codex), each launcher started its agent in a worktree on this
branch, and the replies were in 20 s and 38 s after the notes were written.

For the owner: play from this branch (`make play`), press F1 on something that looks wrong, mark it, write a line and press
Send. Tick the last box once a note has come back fixed.
