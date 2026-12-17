# Notes from inside the game

While playing, the owner presses F1, marks the picture, writes a line and presses Send to Claude or Send to Codex
(README, "Notes to an agent from inside the game"). Each note starts one agent, in a T3 thread and a worktree of its own.
The first section is for that agent, and the second for setting a computer up to start them.

## If a note started you

1. **Read it:** `python3 -I tools/game_chat.py show <id>`, then open the picture it names (`marked.jpg` has the owner's
   marks; `shot.jpg` is the frame without them). `note.json` has the camera (`game.view`: eye, target and horizontal field
   of view, as `game/tools/capture.gd` takes one), the rider, the run and the settings. Your worktree starts from the
   branch the game ran from, or from `origin/main` when that was `main`. The checkout the note names may hold changes that
   aren't committed: look with `git -C <checkout> status --short`, and change nothing there.
2. **Do what it asks.** A question gets an answer. For a fault, run `tools/link_main_data.sh` first (about 2 s): your
   worktree starts without the maps, and neither the game nor its checks run without them. Then find the cause and fix it
   under the rules in `AGENTS.md`, with the checks "The gate" there asks for; at most four Godot processes at once, since
   the owner is playing on this computer. If it needs more than one session, write the task file instead
   (`tasks/README.md`).
3. **Commit** what you changed to your branch. Push nothing yet.
4. **Reply in the game:** `python3 -I tools/game_chat.py reply <id> "..."`. It shows for 10 s over a ride, so two short
   sentences: what you changed or found and, if you changed the game, the command that plays it,
   `make -C <your worktree> play`. If you need to know something first, ask it the same way. Codex has to ask to write
   outside its sandbox here. End your turn with the fuller account in the thread, where the owner answers.
5. **Open the PR once the owner says it looks right**, as `tasks/README.md` describes. They merge it.

## Setting a computer up

The game sends a signed request to a T3 webhook. The webhook's prompt goes to a standing launcher thread, which starts the
agent's thread. There are two launchers, so a note can go where there is quota left. A launcher's agents get the model set
in the launcher's thread, so changing it there changes it for the next note.

The request holds the note's id and the branch, and nothing else. The words and the pictures stay on the computer, in
`game_chat/` in the repository's `.git` folder, so a request from anyone else could at most start an agent on a note that
the owner wrote. The addresses and the secrets are in `launchers.json` there, readable by the owner's account alone. Keep
both out of commits, PRs and issues: this repository is public.

For each launcher, the owner starts a T3 thread in the project's own checkout, with the model its agents should have, titled
"Game note launcher · Claude" (or Codex), and sends it this line. It has to come from the owner: the step reads a secret,
and Claude's auto mode refuses that when another agent asks for it.

> Set yourself up as the Claude launcher: follow "Setting a computer up" in docs/GAME_NOTES.md. You may read the
> launcher's signing secret and store the webhook's address.

The thread then does this, with its own name in the place of `claude` and `Claude`:

1. `python3 -I tools/game_chat.py launcher claude` makes the secret, or finds the one made before, and prints it. Leave it
   out of replies.
2. Create a scheduled task, "Skiattle: game note (Claude)", bound to this thread and with a fresh session for each run. Its
   schedule is a webhook, with the signature in the header `X-Skiattle-Signature`, as hex after `sha256=`, with that
   secret, and `maxDeliveryAgeMinutes` 60. Its prompt is the one below. If the thread made the task before, use that one.
3. `python3 -I tools/game_chat.py launcher claude --url <the webhook's address>`. T3 shows the address to this thread alone,
   when it makes the task; later it is in T3's settings.

```
Skiattle's game sent a signed request to start an agent on a note the owner wrote while playing.
Note: {{body.id}}
Base: {{body.base}}

You are the launcher. Use only T3 tools, and leave the note itself to the agent you start.
1. T3 wraps both values in webhook-data tags; check the text inside them. The note must match
   ^[0-9]{8}-[0-9]{6}(-[0-9]{1,3})?$ and the base ^[A-Za-z0-9][A-Za-z0-9._/-]{0,199}$ with no "..". If
   either check fails, reply "Refused: malformed request." and stop.
2. Call t3_thread_list with titleContains "Game note <note> (Claude)". If a thread exists, reply with its link and stop.
3. Call t3_thread_launch with title "Game note <note> (Claude)", workspaceStrategy {type: "worktree",
   baseRef: "<base>", branch: "note/claude-<note>", startFromOrigin: true if the base is main, otherwise false},
   and the message below with <note> filled in.
4. Reply with the new thread's link. If the launch fails, reply with its error text exactly.

Message:

The owner sent note <note> from inside the game and asked for an agent on it.
Follow "If a note started you" in docs/GAME_NOTES.md.
If that file is missing, say so and stop.
```
