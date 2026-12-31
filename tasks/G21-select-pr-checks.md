# G21: Choose PR checks from the diff

State: closed
Lane: Tools
Needs: -
Branch: tools/pr-checks

## Task

Keep the local check selector and the lightweight pull request workflow from #16.
Include affected tests beyond quick and preserve the checks that depend on each other's output.

## Touches

`Makefile`, `tools/change_gate.py`, its tests, the task board, the PR workflow, README.md and AGENTS.md.

## Done when

- [x] Selection covers docs, quick, rides, review, affected tests and baseline changes.
- [x] The CI commands pass without map data or Godot.
- [x] `make check` runs this branch's quick gate successfully.

## Comments

- 2026-12-31. Closed by `ec3f4a8`. The selector's five tests and the tracker passed on Linux
  without game data, alone and with G22. On Windows `make check` ran quick in 217 s.
