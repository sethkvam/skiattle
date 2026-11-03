# A1: Sound

State: open
Status: ready-for-agent
Lane: Look
Needs: -
Branch: -

## Task

The game is silent. No script makes an `AudioStreamPlayer`, no audio asset is in `game/`, and the only
mention of audio is the gate's `--audio-driver Dummy` (`grep -rn AudioStream game/scripts game/tools`
finds nothing; `tools/validate.sh:51`). A player hears nothing for the whole first ten minutes: not
the count, the snow, a landing or the finish. Add a sound layer that reads the rider and the ride and
writes to neither:

- **The snow.** A running hiss whose loudness follows the base's speed over the snow and the skid
  (`rider.gd`'s edges read the plank's sideways speed: a carve hisses, a skid scrapes, the brake
  scrapes loudest), silent in the air, and a planing rush on water instead.
- **The wind.** Loudness by the rider's drag power, ½ ρ C_dA v³ with the README's figures (0.5 m²
  standing, 0.22 m² tucked, ρ 1.25 kg/m³, `rider.gd` RHO), so a tuck is quieter than standing at the
  same speed.
- **The rider's signals.** `landed` (a thump whose loudness goes with EFH, another sound for a crash),
  `crashed` into a wall, `wall_rode`, `grinded` (a rail's steel, a ledge's concrete, held while
  `grinding`), `manualled`.
- **The ride.** The count's three beeps and the go, a gate passing, the checkpoint, the finish and a best
  time, the bus's door and its engine on the loading screen, the biathlon's shot and a target falling,
  the survival's rifle and a zombie's groan at its distance (one player for the nearest few).
- **Volume.** Master, effects and wind in `settings.gd` and the settings screen, saved in
  `settings.json` with the rest; muted is a choice.

Make the sounds in code with `AudioStreamGenerator` (filtered noise for snow and wind, short envelopes
for the hits), or take CC0 files and cite each one's source and licence in the README, as the README
does for every other source. No file whose licence needs an attribution the game can't show. The
rider's own sounds need no position; the zombies' and the other riders' are positional.

## Touches

new `scripts/sound.gd` (an autoload, or a node `ride.gd` adds, that finds the Rider and Ride nodes and
connects to their signals), `scripts/settings.gd` and `settings_screen.gd` (the volumes),
`project.godot` (the autoload and the audio buses), `assets/` if files are used, the README (a Sound
section with sources). One hook in `ride.gd` for the count, the gates and the finish if no signal
carries them (coordinate with the Game mode lane).

## Done when

- [ ] A headless test under `--audio-driver Dummy` loads Seattle, rides 20 s on the autopilot and finds the snow and wind players playing, with a volume that rose with speed and fell in a tuck; a scripted `landed` at 1.0 m and at 3.5 m EFH plays the landing and the crash sounds at the loudness the rule gives; the count's beeps play on the three count frames.
- [ ] The three volumes apply, save, read back from a scratch settings file and apply again, as `test_settings.gd` does for the presets, and muted gives silence on every bus.
- [ ] Every sound either is generated in code or has its source and licence in the README.
- [ ] `tools/validate.sh` passes with every ride trace unchanged: the sound layer reads the rider and writes nothing to it.
- [ ] A person listens to a run, the count, a landing, a crash and the bus, and says whether the mix reads.

## Comments

- 2026-11-03: filed by the backlog audit (branch `backlog-audit-2026-11`). The last box needs a person: the task closes `ready-for-human` with the rest ticked.
