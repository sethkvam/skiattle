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

Headless results on this branch, merged with `main` at `<sha>`:

| Check | Result | Time |
|---|---|---|
| `test_rider_physics.gd` | | |
| `test_runs.gd`, city | | |
| `test_runs.gd`, ski areas | | |
| `test_ride_mode.gd` | | |
| `test_bus.gd` | | |
| `test_tree_collision.gd` | | |

<!-- Screenshots need a display. Name the `capture.gd` or `capture_resorts.gd` views for the owner to render. -->

## Risk

<!-- What breaks if this is wrong, and how to roll it back. If the change is docs only, write "None: docs only." -->
<!-- A change to a pipeline input names the rebuild the main checkout needs after the merge, in order, with its time and disk, as #73 does (docs/OVERNIGHT.md, "The merge step"). -->
