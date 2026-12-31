# G22: Enforce the Mac's ride job limit

State: closed
Lane: Tools
Needs: -
Branch: tools/mac-job-limits

## Task

Keep the launch limits from #16 alongside the shared Godot slots and the ride queue.
Prevent an accidental zero from asking xargs to start unlimited workers.

## Touches

`tools/ride_jobs.sh`, the ride, trace and order launchers, their tests, the board, AGENTS.md and README.md.

## Done when

- [x] The launcher tests cover Mac limits, smaller requests, other platforms and invalid counts.
- [x] The quick gate passes, including the ride queue and shared slot checks.

## Comments

- 2026-12-31. Closed by `df4893b`. The launcher fixture passed on simulated Darwin and Linux
  in 8.2 s. The Windows quick gate passed in 227 s and the offline board verified on Linux.
