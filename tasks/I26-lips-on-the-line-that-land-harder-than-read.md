# I26: Lips on the line that land harder than the autopilot reads

State: open
Status: blocked
Lane: Rider
Needs: I18
Branch: -

## Task

Filed by I18 on 2026-12-15, from its traced rides against `main` at 6028731 and the two reviews of its PR (#6). I18
reads a lip only where the rider leaves the snow, on the line and up to 4 m beside it. It also steers by the way the
plank goes, which holds the rider within about 0.5 m of the line where `main`'s strayed 1–4 m, and passes a trunk on
the side the line lies. Falls went from 14 to 10 on each profile, but four runs began to fall:

| Run | Profile | `main` | I18 |
|---|---|---|---|
| Queens (Crystal) | skis | 0.51 m EFH, no fall | falls at 1,418 m, 10.58 m EFH |
| Queens (Crystal) | board | 0.00 m | falls at 1,417 m, 5.00 m |
| Kinnear Park slopestyle, and Kinnear Park to Elliott Avenue | skis | 2.05 m | fall at 145 m, 3.44 m |
| Kinnear Park slopestyle, and Kinnear Park to Elliott Avenue | board | 2.05 m | fall at 145 m, 3.34 m |
| Lower Canuck's (Baker) | board | 2.13 m | falls at 195 m, 3.01 m |

Which of I18's changes each fall needs, from the second review's rides (single runs alone, except where it says a
full trace):

| Variant | Queens, skis | Queens, board | Kinnear Park, both | Lower Canuck's, board |
|---|---|---|---|---|
| I18's lips alone (its first commit) | clean (full trace) | clean (full trace) | clean (full trace) | clean (full trace) |
| I18's lips and dodge, steering by the heading | clean | clean | clean | not ridden |
| `main`'s lips, with I18's steering by the track and its dodge | **falls** | clean | **falls**, 3.4 m EFH | clean |
| I18 | falls | falls | falls | falls |

So Kinnear Park on both profiles and Queens on skis fall with I18's steering alone. That includes `main`'s lips and
the old 8° rule's 3 m/s lip at 139 m before Kinnear Park's, so that lip isn't what kept `main`'s rider up there.
Queens and Lower Canuck's on the board fall only with the lips and the steering together. Held on the line, the rider
meets harder ground than `main`'s did, and the autopilot's flights read it softer than the rider lands:

- **Queens, 1,404 m.** The line crosses three readings of triangles past 55° at 1,404.5–1,405.5 m. `main`'s rider passed
  0.6–0.8 m beside them on 52° snow at 20.4 m/s and never left it. I18's, 0.3 m off the line, leaves at 18.8 m/s, under
  the lip's 19 m/s cap (its flight lands at 1.9 m at 19 m/s and 5.9 m at 21), flies 0.85 s onto 11° snow, past where
  the 34° below eases to 20°, and lands at 10.58 m. The flight is launched at the pitch of the 2 m before the lip,
  33.2°; the rider's floor there was 29°. Launched 2° flatter the same flight lands at 5.4 m at 19 m/s, 4° flatter 6.5 m.
- **Kinnear Park, 141 m.** A face past 50° snow, read at 7 m/s. At the 9.0 m/s the rider left at, the line's flight
  predicts 1.0 m; it landed at 3.44 m, on a 33° facet 0.1 m off the line at 145.5 m, where `main`'s rider, 0.7 m off,
  landed on 43°.
- **Lower Canuck's, 190 m.** Capped at 10–11 m/s; the board was at 14.0 m/s at 182 m, braking.

Two tries I18 rode and left out: flying each lip from the reading before it too took Queens' cap to 17 m/s, and
covering the brake's slack in a lip's speed (2 m/s over it) to 16; the board then rode Queens clean, but skis still fell
there at 17.5 m/s (5.1 m EFH) and Highland Park's fall line began to fall at 815 m.

Also from the reviews, for the same reading:

- **The contract doesn't cover the readings beside the line.** `test_contracts.gd`'s lip claims run on a
  `HeightMapShape3D`, with no Terrain3D, so `_read_beside()` and `_facet_y()` never run there, and its flights are flown
  from the line's own readings. On the maps 111 of the 1,190 caps I18 reads have their launch on the line itself.
- **A takeoff ridden down isn't read.** `_leaves()` asks a takeoff (`Rider.is_takeoff()`) to be ridden up
  (`before < 0.0`), where `rider.gd` lets go on any takeoff body. The Lumen Field big air's knuckle at 72.5–73.5 m was
  capped at 13–14 m/s on `main` and has no reading under I18. The gate's rides fly over it and land at 81–85 m, so no
  ride shows it.

Read the lip the rider meets as hard as it lands there: for example fly a lip over the range of launch pitches the
rider's floor shows round it rather than the 2 m before it, or from the facets beside the line the rider can land on.
Then give the contract a lip on Terrain3D, met off the line.

## Touches

`game/scripts/autopilot.gd` (`_launch()`, `_leaves()`, `_flight_efh()`), `game/tools/test_contracts.gd` (a lip on
Terrain3D, met beside the line).

## Done when

- [ ] Queens, Kinnear Park's two lines and Lower Canuck's ride without a fall at those lips on skis and the board.
- [ ] `test_contracts.gd` has a lip claim on Terrain3D met off the line, and it holds on every profile.
- [ ] `make rides` passes with no more falls than `main` on either profile; `tools/ride_trace.sh compare` names each run
  that changed, and the ride review is answered.

## Comments
