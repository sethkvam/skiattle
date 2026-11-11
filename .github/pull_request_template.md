<!-- The backlog task and its branch, as in its `tasks/` file, e.g. "S1, `work-s1`". Delete this line if there is no task. -->
Task:

## What changed

<!-- One to three sentences: what the game, the pipeline, or the docs do now. If the change places or counts things, add a table. -->

## Why

<!-- The problem, why this solution, and what you rejected. -->

## How to verify

<!-- Numbered steps, one action each, with the result to expect. -->
1. In a new worktree, run `tools/link_main_data.sh`.
2.

The checks on this branch (AGENTS.md, "The gate"): `tools/validate.sh quick`, each step picked for what the
PR touched and why, and for a change that can move a ride `make rides` and the ride review. Each with its
run's last line. Docs, task files and comments run nothing: say so.

| Step | Result | Time |
|---|---|---|
| | | |

<!-- Screenshots need a display. Name the `capture.gd` or `capture_resorts.gd` views for the owner to render. -->

## Risk

<!-- What breaks if this is wrong, and how to roll it back. If the change is docs only, write "None: docs only." -->
<!-- A change to a pipeline input names the rebuild the main checkout needs after the merge, in order, with its time and disk, as #73 does (docs/OVERNIGHT.md, "The merge step"). -->
