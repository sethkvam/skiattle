# R2: Free-ride and cross-country

State: open
Status: blocked
Lane: Game mode
Needs: X1
Branch: night/R2-free-ride-and-cross-country

## Task

*Owner idea: "cross country skiing / pushing off course".* A mode with no course: start
anywhere on the city or a ski area map, with no reset for leaving a line (falling off
the map still resets you to the nearest street or piste). Tune skating and poling on
the flat to real cross-country speeds; cite the figure. B1's heart rate should rise
with the effort. Add a map overlay with your position, run starts and bus stops. R3
reuses it. Free-ride is the loop's hub (`docs/GAME_LOOP.md`). The overlay also marks L1's
event gates, and riding into one starts its event.

## Touches

`ride.gd` (mode, overlay). Hand the skate tuning to the Rider lane as a profile value if D1 has landed.

## Done when

- [ ] A headless test pushes on a flat street for 60 s and reaches the cited speed ±10 %.
- [ ] A 5-minute free-ride session with the autopilot steering randomly never resets except off the map.

## Comments
