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
- [ ] A note sent from the game starts an agent through each launcher, in a worktree on the branch played from, and its reply shows in the game.
- [ ] `tools/validate.sh quick` and the steps that load the same autoloads or read the same keys pass (`dev_chat`, `settings`, `bus`, `sound`, `sound_off`, `sound_same`, `free_ride`, `map_labels`).
- [ ] The owner sends a note from a real session, and it comes back fixed.

## Comments

### 2026-12-16

Built on `feat/in-game-chat-feedback`. A scripted ride on the Mac's display at 1920 × 1080 drew the window, the mark and
the reply, and found two faults the headless check had passed: the reply's box sat above the top of the screen (the check
now tests where it is drawn), and sending froze the ride for 1.06 s while it wrote PNGs (28 ms as JPEGs).
