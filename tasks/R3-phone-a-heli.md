# R3: Phone a heli

State: open
Status: blocked
Lane: Game mode
Needs: R2
Branch: night/R3-phone-a-heli

## Task

*Owner idea: "phone a heli to elevate and fast travel".* From the map overlay, pick a
point and a helicopter takes you there: a short flight, then a drop onto the highest
safe collidable surface nearby (a hilltop, a roof, a run start or a ski area summit).
Shot as a scripted camera move, not a flight sim. It is the reward for meeting the city's
goal in `docs/GAME_LOOP.md`.

## Done when

- [x] A headless test heli-drops to each city run start, each ski area's top lift, and 50 random points.
- [x] Every drop lands on a collidable surface, with nothing inside a mesh or under the terrain, and no drop higher than a cited safe cap.

## Comments
