# The overnight dispatcher

The owner's usage limit comes in five-hour windows. By day they fill a window with one
task and start the next when the window resets; by night the windows go unused. The
dispatcher does the same job unattended: a T3 scheduled task that wakes every 40 minutes,
reads [`tasks/queue.md`](../tasks/queue.md), starts workers while there is room, nudges
workers a rate limit paused, reviews finished PRs, and writes a morning report.

It is deliberately dumb. All judgment lives in the queue order and the task files; the
dispatcher only sequences them. The worker does the work, the gate decides, the reviewer
reads.

## Pieces

| Piece | What | Where |
|---|---|---|
| Queue | tonight's order and settings | `tasks/queue.md` |
| Tasks | one file each, with `Needs:` and `## Done when` | `tasks/*.md`, `tools/tracker.sh ready` |
| Gate | every headless check in one command; a PR runs `quick` and its own tests, `main` runs it all each night | `tools/validate.sh` |
| Dispatcher | the scheduled T3 task; every tick is a new turn in one thread in the project root | T3 scheduler, prompt below |
| Workers | one T3 thread per task, in its own worktree off `main` | `t3_thread_launch` with `workspaceStrategy: worktree` |
| Night log | what happened, for the morning | `tasks/night-log.md` in the main checkout (ignored by git), and each tick's reply |

State lives in three places the dispatcher can always read: the task files and queue
(what should happen), T3's thread list and this machine's branches (what is happening),
and the night log (what happened). No tick depends on remembering the previous one.

A tick never runs `gh`. The owner's Claude settings ask before any `gh` command, and an
unattended tick that asks waits until morning: on 2026-10-24 every tick from 01:09 sat on
`gh pr list` until 10:24. T3's thread list carries each worker's PR number and state, and
`tools/tracker.sh taken` reads the branches every worktree shares.

## A tick

0. **Start.** Run `tools/tick.sh start`, then `tools/tick.sh pull` in the main checkout,
   before anything reads `tasks/` or runs `tools/tracker.sh`. Nothing else updates that
   checkout, so without the pull a PR merged on GitHub keeps its task looking open and
   its lane busy, and new workers branch from an old `main`. If the pull fails (a dirty
   tree the fast-forward would overwrite, a `main` that has diverged, or a fetch that
   failed for any reason but another fetch running), log the error in
   `tasks/night-log.md` and end the tick without launching anything; the owner sorts out
   the checkout in the morning. The pull is `git fetch -q origin main` and then
   `git merge --ff-only origin/main`. `git pull --ff-only` failed on 4 of 15 ticks on the
   night of 2026-11-02 with `fatal: Cannot fast-forward to multiple branches.`; the likely
   cause, unconfirmed, is another process fetching in this checkout and leaving two merge
   candidates in `FETCH_HEAD`, which the merge never reads.
   Then run `tools/tick.sh built` in the same checkout (0.07 s). It fails when a scene
   doesn't match the files it was built from or the inside of the Central Library, Suzzallo or
   the Underground is missing, or when Godot hasn't imported an asset a merge added,
   which is what a merge that moves a hashed input leaves until someone rebuilds (see "The
   merge step"). Every gate on `main` fails in that state, and a worker launched from it
   clones the stale files and fails its first gate. On a failure, log the one line it
   prints, launch nothing this tick, and go on with the steps below. That line says what
   is stale and the command that fixes it, and it goes in the tick's reply with the rest,
   which is how the owner hears. A tick never runs that command: `make build` takes 150 s
   and 0.71 GB, #73's rebuild took 1,404 s and about 2 GB, and a tick stops at ten minutes.
   The owner, or an agent by day, runs it.
   Before every resume, review and launch below, run `tools/tick.sh fresh`; when it
   fails, the tick has waited on something for more than ten minutes and its inventory is
   stale, so log one line and stop.
1. **Window.** Read `hours` in `queue.md`. Outside it, the tick is a rehearsal: do the
   inventory and work out step 5's launches, log them as "would launch", and stop
   without resuming, reviewing or launching. When `tools/tick.sh built` failed there are
   no launches to work out, so the rehearsal logs its line and no "would launch" line.
2. **Inventory.** List this project's threads whose titles start with `Night:`. For each
   running one, note its task id. For each that stopped with a rate-limit error, parse the
   reset time from the error text. For each, note the PR number and state from the
   thread's `pullRequests`. Run `tools/tracker.sh taken` for the tasks agents hold. Note
   whether a thread titled `Night: gate <date>` exists for tonight's date (the date the night
   started); a running one counts towards `max_parallel`.
3. **Resume.** If the current time is past a paused worker's reset time, send it
   "continue from where you stopped" with `t3_thread_send`. Count it as running. Never
   launch a replacement for a paused worker. A failed `tools/tick.sh built` doesn't hold a
   resume: a worker's gate reads the scenes cloned into its own worktree, which the main
   checkout's state doesn't touch. It fails only once the worker merges the moved `main`,
   and then its check names the command to run in that worktree, as for any worker since G2.
4. **Review.** For each worker whose PR is open and whose thread has finished: start the
   review (below) with `delegate_task` and `clientRequestId` `review-pr<N>`, so a later
   tick that sees the same PR doesn't start a second review. A failed `tools/tick.sh built`
   doesn't hold a review either. Never merge: the owner's
   settings deny `gh pr merge`, so `auto_merge: on` has nothing to run yet. Close the
   worker's task file only through the PR, never from the dispatcher.
5. **Launch.** Skip this step when `tools/tick.sh built` failed in step 0.
   First, if tonight has no `Night: gate <date>` thread, run `tools/tick.sh gate`. When it
   prints `tick: no gate tonight` and exits 1, log its line once and go on to the tasks.
   Otherwise launch the nightly gate (below) before any task. It takes a slot of `max_parallel` and doesn't count against
   `max_launches_per_night`.
   While running workers are fewer than `max_parallel` and tonight's launches
   are fewer than `max_launches_per_night`, launch the first task in
   `tools/tracker.sh ready`. That list already leaves out tasks an agent has taken (a
   `night/<id>-*` branch, or a `Branch:` line set on `main` or on the agent's own branch)
   and every task in a lane that has one, unless that task's `Status:` on `main` is
   `ready-for-human`: its PR has merged and it waits on a person, so it stays taken and is
   never launched again, but its lane is free. Title `Night: <id> <title>`, a new worktree on
   the branch `tools/tracker.sh branch <id>` prints, from `main`, `modelSelection` from
   `tools/tracker.sh model <id>`, and the message below. That prints the task's `Model:`
   line, or `worker_model` when it has none; without `modelSelection` the worker inherits
   the dispatcher's own model. A `claude-` model runs on Claude and a `gpt-` model on
   Codex. `opus`, `sonnet`, `haiku` and `fable` run on Claude too: pass the name as it is,
   and T3 picks the newest model of that family. Pass `fastMode` only when the value names
   a fast mode, because T3 refuses an option the model lacks. A task with no `Model:` line takes its provider from `worker_provider`. If the
   launch fails because the branch exists, another tick launched that task: log it and
   launch nothing more this tick. Run `tools/tracker.sh ready` again before each launch.
   Launch on the Windows desktop when it is online, as "Where a thread runs" (below) says.
6. **Log.** Append one line per action to `tasks/night-log.md` in the main checkout:
   time, action, task id, thread or PR link, and the reset time if a limit was hit. Reply
   with the same lines, so the dispatcher thread holds the log even where the file can't
   be written.

7. **Stop for the night.** When nothing is left that a later tick could do, switch the
   dispatcher off as the 08:01 task does (`schedule_task` with the dispatcher's id and
   `enabled: false`; "Night only", below), log "done for the night" with the reason, and reply
   with it. The 21:59 task switches it on again. Nothing is left when all of these hold:
   - no `Night:` thread is running, or paused on a rate limit;
   - no review is running or owed;
   - tonight's gate has run, or the tick can't launch it;
   - no task can launch: `tools/tracker.sh ready` is empty, tonight's launches are used up, or
     `tools/tick.sh built` failed, which only a person's rebuild mends.

   A thread that waits on the owner's approval isn't running: name it in the reply. A tick that
   can't tell leaves the dispatcher on. An owner who rebuilds or adds a task at night enables it
   by hand.

A tick that hits the rate limit itself writes the reset time to the log and stops. The
next tick is 40 minutes away; nothing is lost.

## Where a thread runs

The owner works on the Mac, and on 2026-12-16 asked that the threads that ride run on the Windows desktop
(`your-desktop`) instead: workers and reviews. Before each launch or review, check `t3_environment_links`; when
the desktop is linked and online, pass its `environmentId` to `t3_thread_launch`, or in `delegate_task`'s
`target`. Its checkout and setup are in the README's "Running it" (everything on D:). `tools/tracker.sh taken`
reads only the Mac's branches, so after launching a task there, make the same branch on the Mac
(`git branch <branch> origin/main`), or a later tick launches the task again.

When the desktop is offline, the thread runs on the Mac, capped: `RIDE_JOBS=4` for `tools/validate.sh` and
`make rides`, at most `TRACE_JOBS=4` for `tools/ride_trace.sh` (AGENTS.md, "Where the heavy runs go"). The
worker's message and the review brief below carry the cap, so a thread that ends up on the Mac follows it. The
nightly gate stays on the Mac, since it tests the main checkout every PR's gate is cloned from, and runs with
`GATE_JOBS=4`.

## The worker's message

> You are working on task `<id>` in this worktree. Run `tools/link_main_data.sh`, then
> read `AGENTS.md` and `tasks/<file>`. Set the task's `Branch:` line in your first commit.
> Do the task. Tick a **Done when** box only when its check has run. Before opening the PR,
> run its gate as `AGENTS.md`'s "The gate" says (`tools/validate.sh quick`, the steps for what
> you touched, and `make rides` for a change that can move a ride), and name each step and its
> result in the PR. Open the PR against `main` with the task id in
> the title and the description in `.github/pull_request_template.md`'s sections, link it
> to this thread, start its review guide with `write_pull_request_guides`, and stop. Close
> the task in the same PR once every box is ticked and the gate has passed
> (`tasks/README.md`, step 4); a box only a person can check stays unticked and the task
> stays open as `ready-for-human` (step 5). If the task is too big, ship the first slice
> that passes and add the rest as a new task file. If you hit a usage limit, stop; you
> will be resumed. On the Mac, run Godot capped: `RIDE_JOBS=4` for `tools/validate.sh` and
> `make rides`, at most `TRACE_JOBS=4` for `tools/ride_trace.sh` (`AGENTS.md`, "Where the
> heavy runs go").

## The nightly gate

A PR runs `tools/validate.sh quick` and the tests for what it touched, and the full ride runs only when it
can move a ride (AGENTS.md, "The gate"); since 2026-11-11 nobody runs the whole gate on a PR, or again after
merging `main`. The first tick inside `hours` whose `tools/tick.sh built` passes checks whether a gate is due
on `main` (step 5). On 2026-11-13 and 2026-11-22 the gate repeated the previous night's work.

`tools/gate.sh` runs the steps of `tools/validate.sh` side by side. After a full run on a clean checkout it
records the commit, start time and result in `last-full-gate` in the shared Git directory. Plans and runs with
`--only` or `--skip` leave that record alone. A completed failure counts too, so intermittent failures
may wait until the next change or the weekly run for another try. `tools/tick.sh gate` skips a run only
when the record is less than seven days old and it finds no code changes or newer built files.

When due, launch `Night: gate <date>` in a new worktree from
`main` on the branch `night/gate-<date>`, `modelSelection` from `worker_model`, and this message:

> You run tonight's full gate on `main` in this worktree. Run `tools/link_main_data.sh`, then
> `GATE_JOBS=4 tools/gate.sh` in the background and wait for it with `t3_background_wait`. If it ends
> `gate: ok`, reply with that line and stop. If it fails, look first for a task already filed for it:
> an open `tasks/G*-the-nightly-gate-failed-on-*.md` on `main`, or one in an open PR titled `File G<n>: the
> nightly gate failed on <date>` (`pull_request_list`, state open; read its file with `git show
> origin/<branch>:tasks/<file>`), whose **Task** names the same failed steps. Only open PRs count, not branches.
> If there is one, file nothing: reply with one line naming it, the commit and the failed steps, and stop. If the
> PR list can't be read, file it. Otherwise file a task for it: list the merges into
> `main` in the 24 hours before this run (`git log --merges --since='24 hours ago' --format='%h %s'
> origin/main`); take the next free `G` id (`ls tasks/G*`); write `tasks/G<n>-the-nightly-gate-failed-on-<date>.md`
> by the template in `tasks/README.md` (`State: open`, `Status: ready-for-agent`, `Lane: Tools`, `Needs: -`,
> `Branch: -`), its **Task** naming the commit, each failed step with the last lines of its log, and those
> merges, and its one **Done when** box "`tools/validate.sh` passes on `main`"; add the id to `tools/board.py`'s
> `BUGS` with "the nightly gate failed on <date>"; run `tools/tracker.sh check`; commit on this branch,
> push it, and open a PR titled `File G<n>: the nightly gate failed on <date>` with the PR template's
> sections. Link the PR to this thread and stop. Never fix the failure yourself, and never merge.

From 2026-11-19 to 2026-11-22 the same failure on the same commit filed G12, G13, G14 and G15 (#136, #140 to #142),
and the owner closed three by hand; the check above files a failure once. It reads open PRs rather than branches
because a PR closed unmerged leaves its branch on `origin`. On 2026-12-04 four did (`night/gate-2026-11-13` and
`night/gate-2026-11-20` to `-22`), with their task files still `State: open`. A check of branches would have read a
new `scenes` or `secrets` failure as already filed and filed nothing. A missed failure costs more than a duplicate,
so a worker that can't read the PR list files. The gate's PR gets no review: it adds a
task file and changes no code. The owner merges it in the morning,
and the task goes through the queue like any other. The gate rides the scenes the main checkout last
built, which is why it waits for `tools/tick.sh built` to pass.

Until 2026-10-25 the message told workers to leave the task open for the review to close,
and the review never did. L1, D1 and S6 merged with every box ticked and stayed open until
a later PR closed them (#32, #29 and #35); open, S6 kept the Research lane busy and S7 off
the ready list. Closing with the PR means the task closes when the PR merges.

A worker pushes its `night/` branch and opens its PR without asking, because the owner's
settings allow those commands (see "Permissions"). With the settings missing, it waits for
approval at `git push` instead, with its work committed, and its branch keeps the task
taken, so no tick launches it again.

## Review

The reviewer reads the diff (`git diff main...<branch>`; the branch is on this machine,
so no `gh`), the task file, and the worker's thread (`t3_thread_read`), then answers four
questions: does every ticked box have a check in the diff or the log that ran it, did the
worker's gate cover what the diff touched (quick, the tests that read the changed code, and `make rides`
for a change that can move a ride), and pass, does the change touch `rider.gd`,
`autopilot.gd`, `ride.gd` or a format's file without a before-and-after trace, and does the task file close
with the PR (`State: closed` and a dated note when every box is ticked, or
`Status: ready-for-human` and what a person should look at). A change to the rider is one
coupled system with the autopilot and the ride tests, so the reviewer traces the knock-on
effects the way Windfall's `sim-reviewer` does: a rule that chatters at a boundary, a fix that moves a failure to
another run, a test that passes by loosening its own threshold.

When the diff touches a file that can move a ride, the brief is the body of
`.claude/agents/ride-reviewer.md` (everything below its front matter), followed by the
four questions, the PR number, the branch, the worker's worktree path, the task file, and on the Mac the cap
from AGENTS.md's "Where the heavy runs go".
Those files are `rider.gd`, `autopilot.gd`, `ride.gd` and the formats' files it hands a
ride to (`ride_mode.gd`, `biathlon_ride.gd`, `survival_ride.gd`, task P3; `race_ride.gd`, `judged_ride.gd`,
`freeride_ride.gd`, `free_ride_mode.gd`, `timed_ride.gd`, task P4; `net_ride.gd`, task M1), `ride_keys.gd` (input dispatch and the keys as the
 rider's driver), `ride_pause.gd` (pause transitions), `ride_setup.gd` (node insertion and signal order), `rider_profile.gd`,
`game/riders/*.tres`, `test_runs.gd`, `pipeline/r20_lidar.py`, `r30_trees.py`,
`r40_runs.py`, `r50_export.py`, `51_runs.py`, and a baseline in `tools/validate.sh`; the agent's
`description` line is the list to keep in step with. The HUD (`hud.gd`), the run picker
(`run_picker.gd`) and the markers (`markers.gd`), which P3 took out of `ride.gd`, and the riders'
name tags (`name_tags.gd`, U5) write labels, buttons and poles and move no rider, so a change to them
alone needs no ride review. That brief traces the change through
the pipeline, rider, autopilot and ride test, and rides the changed runs in the worker's
worktree. For any other diff the brief is the four questions alone.

With pstack installed, `interrogate` runs here as a second reviewer on a different model.
Until then it is one `delegate_task` with the `reviewer` model from `queue.md`, its effort
in `target.options` and `clientRequestId` `review-pr<N>`, whichever brief it gets. It
posts its verdict on the PR with `gh pr comment`, and the verdict also stays in its own
thread.

## Budget

- Each tick costs a small call; the dispatcher runs on `dispatcher_model`, the newest Opus at low
  effort. A tick is about ten tool calls with a few conditions, and a wrong one (a duplicate
  worker) costs a usage window. Sonnet 5.5 ran 88 ticks without trouble at half the per-token
  price (`$2/$10` against `$4/$20` per million tokens in and out, Anthropic's API list prices
  on 2026-10-06); the owner moved it to Opus on 2026-11-03, when usage stopped being the limit
  on their plan. Workers and the reviewer are where the budget goes, and they run on Opus or
  Fable unless the owner names another model in a task's `Model:` line.
- The reviewer runs on Fable 5.2, at twice Opus 5.6's per-token price. A review
  reads one diff and one task file, so the price lands on a short job, and it is the
  call the owner's morning, and later `auto_merge`, rests on. A task that needs Fable
  for the work itself says so in its `Model:` line.
- `max_launches_per_night` caps the spend. Six workers is about two windows. Filling every
  window every night would exhaust the weekly limit mid-week and lock the owner out by
  day, which is worse than idle windows.
- `worker_provider: alternate` sends the next task to Codex after Claude's limit hits,
  and back after Codex's. The two budgets are independent, so this nearly doubles the
  night.
- A paused worker is resumed, never replaced: its context and worktree are paid for.

## The first night

`auto_merge` is `off`. The dispatcher launches, resumes, reviews and reports, and the
owner merges by hand in the morning after reading the verdicts. Turn it on in `queue.md`
once a week of verdicts has matched the owner's own.

## The merge step

A tick never rebuilds, so the main checkout stays stale from a merge until someone rebuilds
it, and every tick in between launches nothing. No gate runs after a merge: the nightly gate
covers the day's merges. After a merge, in the main checkout:

1. Run `tools/tick.sh pull`, then `tools/tick.sh built`. Its line names what is out of date
   and one command that fixes it. A merge that moves no input passes here, and the rest of
   this list applies only if the PR named a rebuild (step 4).
2. After a merge that moves a hashed input (`features.gd`, `course.gd`, `spots.gd`,
   `built_from.gd`, `build_scene.gd`, `build_resort_scene.gd`, `game/features.json`, a ski
   area's `features.json`, `street_spots.json`, a manifest), run `make build` (150 s and
   0.71 GB at a load of 25), so that new worktrees clone stamped scenes.
   `tools/tick.sh built` can name a narrower target, such as `make city-scene`, and either
   one passes. After a merge that adds or changes a texture or model in git, it names
   `make import`: run here once, no worktree cloned later pays for it again.
3. Where `make city` runs, run `make library` as well (45 s to 2 min): it builds the library's
   shell and inside on their own and runs `secret_library.py --verify`, while `make city`
   writes them only when it runs `50_export_engine.py`, so not with `FROM=55`. It rewrites
   `game/manifest.json`, which Seattle's scene hashes, so it goes ahead of the last
   `make build`, as in #73's list. `make suzzallo` (1 min) does the same for Suzzallo's
   Reading Room (E2) and leaves the manifest as it is, so it can go anywhere in the list.
   `tools/tick.sh built` looks for its inside, as does the gate's `suzzallo_built` step.
   `make underground` (40 s) does the same for the Seattle Underground (E4); `make city` builds it
   too, after the city's last export, since its street stands on `heights.exr` and
   `buildings.gpkg`. The gate's `underground_built` step looks for it, and so does `tools/tick.sh built`.
4. A PR that moves a pipeline input names its rebuild in its description, as #73 does under
   "The rebuild, for the main checkout after merging": the steps in order, with their time
   and disk. Run that list. Nothing else asks for it. The check sees only what the builders read
   (README, "Running it", Known limits), so a merge that changes `51_runs.py` with no
   pipeline run passes it, and the scene goes on matching the manifest the old step made.
5. Run `tools/tick.sh built` again. Exit 0 means the next tick can launch.

## Scheduling

A T3 scheduled task, interval 40 minutes, bound to one dispatcher thread in the project
root, so every tick is a new turn in that thread.
Every tick reads this file, `tasks/queue.md` and `tools/` from `main`, so it waited,
disabled, for the PRs that add them (#8 and #13). The owner registered it from a Sonnet
5.5 thread at low effort and full access, and enabled it on 2026-10-23; the first tick was
due at 00:29 on the 24th. `list_scheduled_tasks` shows it; `update_scheduled_task` changes the interval,
the prompt, or the enabled flag. The two older resume tasks are under "The resume tasks" below.

### Night only

T3 can repeat a task on an interval or run it at a time of day, but it can't hold an interval
to a window. Until 2026-11-06 the dispatcher ticked all day, and each tick outside `hours`
added a report-only line to the log. Two fixed-time tasks, bound to the dispatcher's thread,
now switch it on and off:

| Task | Time | Does |
|---|---|---|
| Dispatcher on (21:59) | 21:59 daily | `schedule_task` with the dispatcher's id and `enabled: true` |
| Dispatcher off (08:01) | 08:01 daily | the same with `enabled: false` |

The dispatcher also switches itself off once a night's work is done (step 7). From 2026-10-25 to 2026-12-24, 239 of
its 607 ticks at night came after that point and found nothing to do, each a turn on `dispatcher_model` in a long
thread.

Each switch adds one line to `tasks/night-log.md` and doesn't run a tick. A paused
dispatcher by day is the normal state, not a fault. The window check stays in every tick, so a
dispatcher the owner enables by hand outside `hours` still only reports. When `hours` changes in
`tasks/queue.md`, move the two switches' times with it.

### One thread, not a thread per tick

The first night registered the task unbound, and T3 gave each tick a new thread in a new
worktree (branch `overnight-dispatch-tick-N`, about 158 MB, 5.7 GB a day at one tick per
40 minutes). A tick's sandbox couldn't write the main checkout, so each tick's night log
stayed in its own worktree, and ten blocked ticks ran side by side. A task bound to one
thread in the project root fixes all three: ticks run in the main checkout, so they make
no worktree and can write `tasks/night-log.md`, and they queue in one thread, one after
another. The thread's context grows by one tick's worth each turn and compacts on its own;
at a few thousand tokens a tick that is cheaper than the worktrees.

To set it up, the owner opens a new thread in the project root on `dispatcher_model` at
full access, titled `Dispatcher`, and from it deletes the old task and registers the
prompt below with `schedule_task` and `bindToCurrentThread: true`. Two rehearsals in a row
check that the second tick runs after the first, in the same thread, not alongside it.

### The resume tasks

Two older tasks resume every rate-limited thread in the project: "Resume limited threads
Skiattle 4hs" every seven hours and "Resume claude threads" at 01:45. The dispatcher
resumes `Night:` workers itself, so a worker could get "continue" from both. Their prompt
leaves `Night:` threads to the dispatcher:

```
Resume all limited Claude T3 threads in this project, if there are any, except threads
whose titles start with "Night:"; the overnight dispatcher resumes those.
```

They have the same prompt, so one of them is enough.

### Rehearsal and registration

Rehearse before enabling it, and again after any change to this procedure, the registered
prompt or the owner's `~/.claude/settings.json`: by day, with someone watching, call
`run_scheduled_task_now`. Outside `hours` the tick only pulls `main` and reads, so a
rehearsal launches nothing. It passes when the tick finishes within a few minutes, asks for no approval, and
replies with a "would launch" line that matches `tools/tracker.sh ready`. A tick that
stops at an approval prompt by day stops at the same prompt at 01:00. The first night
skipped this, and found the `gh` prompt nine hours late.

To rehearse a tick that finds the main checkout stale, stale it on purpose, in that
checkout, with a file git ignores, so the pull goes on:

```sh
cp data/out/street_spots.json data/out/street_spots.json.aside
printf ' ' >>data/out/street_spots.json        # an input of Seattle's scene
# run_scheduled_task_now: the log and the reply hold the one line, naming game/seattle.tscn
# and make city-scene, with no "would launch" line and no new Night: thread
mv data/out/street_spots.json.aside data/out/street_spots.json
tools/tick.sh built                            # exit 0 again
```

A scheduled task takes its model, effort and runtime mode from the thread that registers
it, and `update_scheduled_task` changes none of them. A first registration, from a Fable
5.1 thread, would have run every tick on the most expensive model and was replaced. To
change `dispatcher_model` or the runtime mode, delete the task and register it again from
a thread set to the new model, at the runtime mode the workers need (full access today),
because a launched thread can't run with broader modes than the thread that launches it.

## The dispatcher prompt

The text registered with the scheduler. It is reproduced here so the repo is the source
of truth; change it here first, then update the scheduled task.

```
You are the overnight dispatcher for Skiattle. Follow docs/OVERNIGHT.md in the project
root exactly; it is the procedure, this message is only the trigger. Run
tools/tick.sh start first, then tools/tick.sh pull in the main checkout; if the pull
fails, log the error to tasks/night-log.md and end the tick without launching. Then run
tools/tick.sh built; if it fails, log the line it prints, launch nothing this tick, and go
on with the other steps. Never rebuild. Run
tools/tick.sh fresh before every resume, review and launch; stop when it fails. Never run
gh. Read tasks/queue.md for settings and order. Do
one tick: window, inventory, resume, review, launch, log. Once a night, before any task,
launch the nightly gate as the doc's "The nightly gate" says. Launch the first task in
tools/tracker.sh ready with t3_thread_launch (title "Night: <id> <title>",
workspaceStrategy worktree from main on the branch tools/tracker.sh branch <id> prints,
modelSelection from tools/tracker.sh model <id>, the worker message from the doc). Resume
paused workers with t3_thread_send. Never merge. Append every action to tasks/night-log.md.
Reply with the log lines you added and nothing else. If you hit a usage limit, write the
reset time to the log and stop.
```

## Permissions

The tick runs no `gh` and needs nothing beyond full access. A worker needs three commands
that the owner's `~/.claude/settings.json` asked about before 2026-10-24: a push of its
branch, `gh pr create`, and, for the reviewer, `gh pr comment`. Claude Code checks deny
rules, then ask rules, then allow rules, so an ask rule like `Bash(gh *)` beats every allow
rule and has to go before any allow can work. The owner runs

```sh
python3 tools/overnight_permissions.py           # prints the change
python3 tools/overnight_permissions.py --apply   # backs up the file, then writes it
```

It removes the blanket `gh` and `git push` asks, allows `git push origin night/*`,
`gh pr create` and `gh pr comment`, denies a push whose command names `main` (also after
`git -C <dir>`, which is how J1's worker pushed to `main`), and asks for
the `gh` commands that write elsewhere (issues, releases, workflows, secrets, auth and
others). The denies for force pushes, branch deletes, `gh pr merge`, `gh pr close` and `gh repo`
stay, and the force-push and delete denies gain `git * push` twins for `git -C <dir>`. A
push to any other branch is no longer asked about; in auto mode the classifier decides it.

The deny rules match `main` at the end of the command, or as a word, `:main` or `/main`
before a flag, so they also deny a branch whose name ends in "main" (`night/x-domain`);
name branches otherwise. They are the only fence on `main` today, and a pattern on the
command line is a weak one: a push from inside a script or a git alias gets through.

**Branch protection is tabled (2026-10-24).** GitHub's branch protection is checked on
the server whatever the command looked like, but on a private repo it needs GitHub Pro
(the API answers 403, "Upgrade to GitHub Pro or make this repository public"). The owner
has chosen neither for now. If that changes, the owner runs this from a Terminal:

```sh
gh api -X PUT repos/sethkvam/skiattle/branches/main/protection --input - <<'JSON'
{"required_status_checks": null, "enforce_admins": true,
 "required_pull_request_reviews": {"required_approving_review_count": 0},
 "restrictions": null, "allow_force_pushes": false, "allow_deletions": false}
JSON
```

With it, every change reaches `main` through a PR, the owner's included.
