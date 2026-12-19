# Tasks

The dispatcher reads [the queue](queue.md). Check a new brief with `tools/tracker.sh check`.

## A task file

```
# T1: Title
State: open
Status: ready-for-agent
Lane: Rider
Needs: -
Branch: -

## Task
What and why, including the owner's words.

## Touches
Files this changes.

## Done when
- [ ] Observable acceptance check

## Comments
```

## How to take a task

1. Choose the first `tools/tracker.sh ready` task whose **Touches** don't overlap
   an open PR. Read its brief and set `Branch:` in the first commit. Change only
   your own tasks. Split oversized work into a passing slice and a dependent task.
2. Run `make data` in a fresh worktree. Run `make check` and steps for affected
   callers. Skip checks for docs, comments and merge-only updates from main.
   Reserve the full gate for nightly runs or an explicit request.
3. When the gate flags ride review, use `ride-reviewer` or delegate its body with
   the branch and task using the reviewer in `queue.md`. Answer each finding in the PR.
4. Tick verified boxes only. Once all checks pass, document sources, measurements
   and limits in the README. Close the task in the PR, drop Status and add a dated
   note with commits and checks.
5. Leave human checks open with `Status: ready-for-human` and specific views or
   playtest instructions.
6. Open one PR per task with the ID in parentheses and the PR template's sections.
   Merge main into the branch when needed and update any affected measurements.
7. After opening or pushing, call `write_pull_request_guides` with the URL.
   If available while working, read the guide and flag inaccuracies to the owner.

## Needs a person

- **Blind recognition re-test.** The water tower needs testers who haven't seen round 2.
- **Ski area captures vs the trail maps.** The README says nobody has compared the
  rendered trail-map views with the resorts' maps and photos yet. K1 rebuilt Baker's
  trees from its lidar, so its trail-map view and the view from Chair 8 toward Shuksan
  have changed.
- **Grinds, played by hand** (S2, closed 2026-11-06). The lean on rail 266 (52 m, OSM 51480299
  and 48786854) and whether the balance rates feel right; whether locking only on contact feels
  fair, above all landing on a steep rail, since from 0.1 m up 12 of the 202 candidates missed;
  how the figure eases onto the bar; and whether the longer key legend fits on a display.
