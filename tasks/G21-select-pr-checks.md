# G21: Choose PR checks from the diff

State: open
Status: ready-for-agent
Lane: Tools
Needs: -
Branch: tools/pr-checks

## Task

Keep the local check selector and the lightweight pull request workflow from #16.
Include affected tests beyond quick and preserve the checks that depend on each other's output.

## Touches

`Makefile`, `tools/change_gate.py`, its tests, the task board, the PR workflow, README.md and AGENTS.md.

## Done when

- [ ] Selection covers docs, quick, rides, review, affected tests and baseline changes.
- [ ] The CI commands pass without map data or Godot.
- [ ] `make check` runs this branch's quick gate successfully.

## Comments
