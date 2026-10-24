# S3: Air tricks, landings and crashes

State: closed
Lane: Rider
Needs: T1
Branch: build-s3

## Task

*Owner ideas: "Tony Hawk / skate style", "SSX Tricky".* Spins, flips and grabs on input
while airborne. A landing within about 30° of the travel direction and the slope normal
is clean. Outside that you crash, which adds the fall state the rider lacks today ("Nothing
makes it fall"), with a recovery. A wall hit over a speed threshold crashes too. Every
judged event and freeride needs this, so it comes before D1, and D1 gives the board its own
tricks.

Measure each landing's equivalent fall height (EFH): v⊥²/2g, where v⊥ is the speed into
the landing surface (McNeil, Hubbard and Swedberg 2012). Up to 1.5 m is clean, and over 3 m
is a crash (`docs/GAME_LOOP.md`). The charged jump adds up to 7 m/s off the snow. Off J1's
big air kicker, that lands every speed at 5.4–7.6 m EFH, so cap the pop off a lip near the
1.2 m/s McNeil et al. measured.

## Done when

- [x] Headless tests land a 360 clean, land a 270 (sideways) as a crash, and crash a 20 m/s wall hit but not a 3 m/s one.
- [x] A drop onto flat snow from 1.5 m reads an EFH of 1.5 m (±0.1) and lands clean, and a drop from 4 m crashes.
- [x] Every ride test holds its count.

## Comments

### 2026-10-23

Closed by PR #10 (`build-s3`), with G1's EFH bounds. On `main` at `9815b02` the city
and the three ski areas ride 10/10, 38/38, 75/75 and 139/139 with 6, 7, 4 and 1 falls;
the README's "Falls the autopilot still takes" gives each a cause.
