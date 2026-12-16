# I27: Lips read beside the line where the rider no longer goes

State: open
Status: blocked
Lane: Rider
Needs: I18
Branch: -

## Task

Filed by I18 on 2026-12-15, from its ride review. I18 reads the snow for lips on the line and every metre up to
`BESIDE_M`, 4 m, either side of it (`_read_snow()`, `_read_beside()`), because `main`'s rider strayed up to 4 m off
the line on steep snow and was thrown by ground it read nothing of (High Point's bluff path, 1.1 m beside the line).
I18 also steers by the way the plank goes, which holds the rider nearer the line: 18–19 of the 280 rides stray more
than 2 m from it (107–109 on `main`), and 1–2 more than 4 m (15).

So most of what the readings beside the line cap is ground the rider no longer reaches. Of the 1,190 caps I18 reads,
798 have their nearest launch 3–4 m beside the line, and of the 409 at 8 m/s or under, 270 do. Runs got slower:

| Run, skis | `main` | I18 | What caps it |
|---|---|---|---|
| Left Angle Trees | 20.8 s | 32.9 s | 4 m/s at 126 m, from 2–4 m left; the rider at most 0.5 m off |
| Faith's Slide | 13.4 s | 22.3 s | 6 m/s at 113 m, from 2 m left |
| Bobby Chute | 21.7 s | 26.0 s | not traced |
| Elevator Shaft | 9.2 s | 11.8 s | not traced |
| Interlaken ravine | 58.6 s | 64.7 s | 3–6 m/s at 352–632 m, mostly 3–4 m beside |
| High Point to the Fauntleroy ferry | 621.8 s | 653.2 s | 18 stretches at 3–6 m/s over 2,548–3,210 m, mostly 3–4 m beside |

None is near its time limit. The skis also come down to Colman Pool slower: they meet it at 12.44 m/s (14.23 on
`main`) and leave at 8.33 (10.47), 2.33 m/s over their stall where they had 4.47.

The readings cost time too: `_read_snow()` takes 0.45–0.70 s for High Point's 4,895 m against 0.08–0.09 s on `main`
(at a load of about 20), once when the autopilot takes over, and once per line and drag in a rival race
(`rivals.gd`'s `prepare()`), which no one has timed in a race.

Read beside the line only as far as the rider goes there: for example as far as the rider's own offset from the line
has reached on that stretch, or out to 2 m, a ski area's cleared width (`r40_runs.py`'s `CLEAR_M`), with a reading
further out only where the line's pitch across has carried the rider off it before.

## Touches

`game/scripts/autopilot.gd` (`BESIDE_M`, `_read_snow()`, `_read_beside()`).

## Done when

- [ ] Left Angle Trees, Faith's Slide and the Interlaken ravine on skis ride within 10 % of their times on `main` at
  6028731, or their caps are each traced to ground the rider rides there.
- [ ] `make rides` passes with no more falls than `main` on either profile; `tools/ride_trace.sh compare` names each run
  that changed, and the ride review is answered.

## Comments
