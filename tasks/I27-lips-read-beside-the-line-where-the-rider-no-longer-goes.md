# I27: Lips read beside the line where the rider no longer goes

State: open
Status: blocked
Lane: Rider
Needs: I18
Branch: -

## Task

Filed by I18 on 2026-12-15, from its ride reviews (and PR #6's second, 2026-12-16). I18 reads the snow for lips on the line and every metre up to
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

It is the lips that slow them, not the steering: I18's lips alone ride Left Angle Trees in 33.0 s and Faith's Slide in
22.4 s, and `main`'s lips with I18's steering in 23.6 and 13.3 s. Over all 560 rides, 24 are more than 10 % slower than
on `main` and 28 more than 10 % faster. None is near its time limit. The skis also come down to Colman Pool slower: they meet it at 12.44 m/s (14.23 on
`main`) and leave at 8.33 (10.47), 2.33 m/s over their stall where they had 4.47.

The race rivals read the same lips (`rivals.gd`'s `prepare()`), so the caps beside the line slow them too. From
`test_rivals.gd` on `main` at 6028731 and in I18's gate:

| Race | Plain autopilot | Kai | Ines | Wren |
|---|---|---|---|---|
| First Hill to Smith Tower | 91.4 → 94.7 s | 81.9 → 90.4 s | 85.4 → 96.4 s | 92.0 → 98.2 s |
| Kinnear Park to Elliott Avenue | 153.9 → 173.2 s, now 1 fall | 139.0 → 152.8 s, now 1 fall | 142.5 → 153.6 s | 152.3 → 157.4 s |
| High Point to the Fauntleroy ferry | 621.9 → 651.0 s | 602.7 → 611.1 s | 601.7 → 612.2 s | 610.9 → 618.4 s |

On First Hill the plain autopilot now finishes 2nd, ahead of Ines and Wren, and takes silver; on `main` it beat only
Wren. I18's lips alone give the same rival times to within 1 s, so it is the readings, not the steering. The `rivals`
step checks finishes and wall hits, not pace, so it passes.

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
- [ ] In `test_rivals.gd` Kai, Ines and Wren ride First Hill to Smith Tower and Kinnear Park to Elliott Avenue within
  2 % of their times on `main` at 6028731 (First Hill 81.9, 85.4 and 92.0 s; Kinnear Park 139.0, 142.5 and 152.3 s),
  and First Hill's finish order is `main`'s again (Kai, Ines, the plain autopilot, Wren), or each time over is traced
  to a cap on ground the rival rides there.
- [ ] `make rides` passes with no more falls than `main` on either profile; `tools/ride_trace.sh compare` names each run
  that changed, and the ride review is answered.

## Comments
