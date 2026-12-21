# Notes from inside the game

While playing, the owner presses F1, marks the picture, writes a line and presses Send to Claude or Send to Codex
(README, "Notes to an agent from inside the game"). Each note starts one agent, in a T3 thread and a worktree of its own.
The first section is for that agent, and the second for setting a computer up to start them.

## If a note started you

1. **Read it.** The message that started you names the note's folder. In `note.json` there, `text` is what the owner wrote
   and `game` is where the game was: the map, the run, the rider, the settings, and the camera (`view`: eye, target and
   horizontal field of view, as `game/tools/capture.gd` takes one). `marked.jpg` is the frame with the owner's marks, if
   they drew any, and `shot.jpg` is the frame without them. Your worktree starts from the commit the game ran from. The
   checkout it ran in (`game.checkout`) may hold changes that aren't committed: look with
   `git -C <checkout> status --short`, and change nothing there.
2. **Do what it asks.** A question gets an answer. For a fault, find the cause and fix it under the rules in `AGENTS.md`,
   with the checks "The gate" there asks for; at most four Godot processes at once, since the owner is playing on this
   computer. Neither the game nor its checks run without the maps, which `tools/link_main_data.sh` brings to your worktree
   (about 2 s). If the fault needs more than one session, write the task file instead (`tasks/README.md`).
3. **Commit** what you changed to your branch. Push nothing yet.
4. **End your turn with the reply.** The game shows its first paragraph alone, over the ride for 10 s and then in the
   window's list. Make that one or two short sentences in plain text without Markdown: what you changed or found and, if you
   changed the game, the command that plays it, `make -C <your worktree> play`. The fuller account goes below it. If you need
   to know something first, ask it the same way. The owner answers in the thread.
5. **Open the PR once the owner says it looks right**, as `tasks/README.md` describes. They merge it.

## Setting a computer up

The game runs `~/.local/bin/t3-feedback`, a program that the owner's apps share and that lives in a repository of its own.
Its README has how to install it. Its `agents.json` sets the model and the effort behind each button, knows this project as
`skiattle`, and has the agent run `tools/link_main_data.sh` first. `t3-feedback check` says what each button starts, and
whether T3 takes it. It runs on macOS, with T3 Code open.

A note stays on the computer, in `game_chat/` in the repository's `.git` folder. `t3-feedback` keeps what became of it in the
note's folder, in `Claude.json` or `Codex.json`: `state`, `message`, and the thread's `link`.
