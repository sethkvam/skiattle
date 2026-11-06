# G9: The sound check reads a stale mixer

State: open
Status: ready-for-agent
Lane: Tools
Needs: -
Branch: night/G9-the-sound-check-reads-a-stale-mixer

## Task

On 2026-11-04 a strict gate failed once at the `sound` step with `effects muted: Effects -10 dB`, where a muted bus reads
-200 dB. It didn't come back in 23 solo runs, quiet or under load, or in a second gate at the same commit.
`game/tools/test_sound.gd`'s `_settle_mixer()` waits a fixed 100 ms of wall clock after a volume change before `_peak()` reads
the bus, on the guess that the Dummy audio driver's mixer has run by then.

Find the cause, reproduce it if that's practical, and make the check wait for the mixer to have processed audio after the
change, with a generous timeout, so it can't read a stale peak. A broken mute must still fail it. Fix the same fixed wait
wherever a test reads the audio buses. What's checked stays as it is: a muted bus still reads under -150 dB.

## Touches

`game/tools/test_sound.gd`; the README's sound section if a number there moves.

## Done when

- [ ] The cause is named with Godot's source and a measurement, and the PR says how often it reproduced.
- [ ] Every bus read in `test_sound.gd` waits on the mixer, not on a fixed time, and `sound` passes.
- [ ] With the mute broken on purpose, `sound` fails at the muted checks.
- [ ] One strict, whole `tools/validate.sh` ends `validate: ok`.

## Comments

- 2026-11-05: filed for the 2026-11-04 failure.
