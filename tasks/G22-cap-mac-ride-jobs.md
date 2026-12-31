# G22: Enforce the Mac's ride job limit

State: open
Status: ready-for-agent
Lane: Tools
Needs: -
Branch: tools/mac-job-limits

## Task

Keep the launch limits from #16 alongside the shared Godot slots and the ride queue.
Prevent an accidental zero from asking xargs to start unlimited workers.

## Touches

`tools/ride_jobs.sh`, the ride, trace and order launchers, their tests, the board, AGENTS.md and README.md.

## Done when

- [ ] The launcher tests cover Mac limits, smaller requests, other platforms and invalid counts.
- [ ] The quick gate passes, including the ride queue and shared slot checks.

## Comments
