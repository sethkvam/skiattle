# A1: Sound

State: open
Status: ready-for-human
Lane: Look
Needs: -
Branch: night/A1-sound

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

- [x] A headless test under `--audio-driver Dummy` loads Seattle, rides 20 s on the autopilot and finds the snow and wind players playing, with a volume that rose with speed and fell in a tuck; a scripted `landed` at 1.0 m and at 3.5 m EFH plays the landing and the crash sounds at the loudness the rule gives; the count's beeps play on the three count frames.
- [x] The three volumes apply, save, read back from a scratch settings file and apply again, as `test_settings.gd` does for the presets, and muted gives silence on every bus.
- [x] Every sound either is generated in code or has its source and licence in the README.
- [x] `tools/validate.sh` passes with every ride trace unchanged: the sound layer reads the rider and writes nothing to it.
- [ ] A person listens to a run, the count, a landing, a crash and the bus, and says whether the mix reads.

## Comments

- 2026-11-03: filed by the backlog audit (branch `backlog-audit-2026-11`). The last box needs a person: the task closes `ready-for-human` with the rest ticked.
- 2026-11-03: the audit's evidence holds: `grep -rn AudioStream game/scripts game/tools` found nothing and no audio file was tracked. Built as `scripts/sound.gd` and `scripts/sound_synth.gd`, plus `default_bus_layout.tres`, `tools/test_sound.gd`, a check in `test_bus.gd` and a step in `tools/validate.sh`. Two departures from the task, for reasons in the README: the sounds render ahead as `AudioStreamWAV`, not through `AudioStreamGenerator`, and the buses are a layout file rather than `project.godot`, which only names the autoload. It needed no hook in `ride.gd`: it polls the count, gates and finish. The one line changed there is the settings button's label, so the volumes can be found.
- 2026-11-03, for the person listening: ride a run from the count to the finish, land something small and something big, crash, brake hard, and take a bus from a stop. Say whether the mix reads: the hiss against the wind at speed, whether the 25 m gate ticks grate, and whether the landing and the bus's engine carry on your speakers (the engine has 20 % of its energy over 200 Hz). `LEVEL` and `ENGINE_DB` in `sound.gd`, and each shape in `sound_synth.gd`, are the places to change it.
- 2026-11-03: `tools/validate.sh` has not passed, so its box stays open and so does the task. Survival's tick budget failed under load, a wall-clock limit on `Run.tick()`, which this layer isn't part of: 4.790 and 3.182 ms at the 99th percentile at a load of 33, then 2.028 ms at 0 m/s at a load of 30, against 2.0. As the parent asked, the steps after survival ran once each by hand, and all passed. Details are in the PR. The parent runs the strict gate per PR once the machine is quiet; tick the box when that passes, and the person's box still holds the task at `ready-for-human`.

### 2026-11-03: the gate

`tools/validate.sh` on `integration-2026-11-03` at `89b0d68`, merged with `main` at `ac05e57` (#70, docs only): `validate: ok (all)` in 1,783 s, at a load of 4 to 7.5, alone on the machine. The gate's box is ticked: the sound layer's trace with and without it is the same to the bit. It stays open for a person to listen, as the comment above says.
