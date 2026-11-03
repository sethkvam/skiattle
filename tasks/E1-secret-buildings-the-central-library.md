# E1: Secret buildings, the Central Library first

State: open
Status: blocked
Lane: City map
Needs: S1, J1, R4
Branch: night/E1-secret-buildings-the-central-library

## Task

*Owner idea: "ability to enter some secret buildings".* Every building is solid, and the
lidar sees only roofs. Make a few enterable, with their doorways unmarked until a skier
finds them. Start with the Central Library: in from Fourth Avenue and down the Books
Spiral, the sloping ramp that carries the nonfiction shelves up four floors. Build the
interior from published plans, sections and photographs with each dimension cited, and
say how the skier reaches the top of the Spiral. The tower stretch
(`config.structure_scale`) makes the library taller in the engine than in life: keep the
floors at true height and say where the extra goes, or stretch them and report the
Spiral's pitch. A found building is saved like best times and becomes a run start. Each
further building is a night of its own: Suzzallo's reading room, the Seattle Underground
under Pioneer Square, and the Space Needle's elevator to the top house.

## Touches

`pipeline/downtown.py` (the doorway), new `pipeline/secret_library.py` (the interior), new `game/secrets.json`, `scripts/seattle.gd` (attaches them, so `build_scene.gd` needs no change), new `scripts/secrets.gd`, one entry in the run picker (coordinate with the Game mode lane).

## Done when

- [ ] The floor heights and the Spiral's length and pitch match their cited figures within 5 %, or the stretch's effect is reported.
- [ ] A headless test rides the autopilot in the door, down the Spiral and out with no wall hit.
- [ ] A find is saved and survives a restart.
- [ ] The library's outside still passes the `64_verify_models` ray checks, and the city rides 10/10.

## Comments
