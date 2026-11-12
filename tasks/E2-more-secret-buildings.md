# E2: More secret buildings

State: open
Status: ready-for-agent
Lane: City map
Needs: E1, R2
Branch: night/E2-more-secret-buildings

## Task

*Owner idea: "ability to enter some secret buildings".* E1 built the Central Library and the machinery:
`scripts/secrets.gd` reads each building from `game/secrets.json`, with its doors, terrain holes, elevator and
run, and `pipeline/secret_library.py` is the pattern for a building's inside. Each further building is a night
of its own, so take one:

- **Suzzallo's reading room.** The 250 ft Gothic hall on the top floor, in from Red Square.
- **The Seattle Underground.** The buried storefronts under Pioneer Square. Nothing here goes under the ground
  yet, and the terrain's holes are the way in.
- **The Space Needle's elevator to the top house.** Up the elevator, and out onto the deck.

As in E1, build from published plans, sections and photographs with each dimension cited, and say where the tower
stretch goes. Check `Needs` first: R2's free-ride is what lets a rider reach a door away from a run.

## Touches

A new `pipeline/` module per building, `game/secrets.json`, `scripts/secrets.gd` where a building needs what the library didn't. Move the generic parts of `secret_library.py` to a shared module as the second building needs them.

## Done when

- [ ] The building's floor heights and its route match their cited figures within 5 %, or the stretch's effect is reported.
- [ ] A headless test rides the autopilot in the door, along the route and out with no wall hit, and the find survives a restart.
- [ ] The building's outside still passes the `64_verify_models` ray checks, and the city rides 10/10.

## Comments

### 2026-11-03

Filed from E1, whose task named these three as nights of their own.
