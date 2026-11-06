# G9: The sound check reads a stale mixer

State: closed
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

- [x] The cause is named with Godot's source and a measurement, and the PR says how often it reproduced.
- [x] Every bus read in `test_sound.gd` waits on the mixer, not on a fixed time, and `sound` passes.
- [x] With the mute broken on purpose, `sound` fails at the muted checks.
- [x] One strict, whole `tools/validate.sh` ends `validate: ok`.

## Comments

- 2026-11-05: filed for the 2026-11-04 failure.
- 2026-11-05: closed by `cdb3983`, on `main` at `15f001e`. The cause: Godot 4.7.2's Dummy driver mixes 4,096 frames and sleeps
  4,096 / 44,100 s (`servers/audio/audio_driver_dummy.cpp` at `ed1daf0bf`), and a probe of `get_time_since_last_mix` measured a mix
  every 97.9 ms at the median over 156 mixes on a quiet machine (load 3), so the 100 ms wait had 2 ms to spare. With 16 busy loops on
  the 12 cores the gaps reached 99.7 ms, and the old check passed 3 runs of 3 at loads of 34 to 53, so it didn't reproduce at
  44,100 Hz. What delayed the 2026-11-04 mix isn't known. Its log (`skiattle-validate.lN0ALX/sound.log`) shows a stale read: Effects
  at -10 dB, near its -8.8 dB one check earlier, while Wind, read after it, had already heard its unmute (-8.4 dB). With the mixer
  slowed to 22,050 Hz through a scratch `override.cfg`, so a mix every 186 ms, the old check failed 3 runs of 3 (`effects muted:
  Effects -10`, `-14` and `-15 dB`, with wind and master muted failing too) and the new one passed 3 of 3. With the Effects bus left
  unmuted in `settings.gd` on purpose, it failed at `effects muted: Effects -93 dB`. `settings.gd` and `sound.gd` are unchanged.
  The test alone, quiet: 20.6 s before and 20.3 s after; in the gate, 14.9 s inside the script (14.6 to 15.5 s in earlier gates),
  16 s for the step. No ride loads `test_sound.gd`, so no ride traces were recorded; `sound_same` matched over 1,381 frames. Strict
  whole `tools/validate.sh`: `validate: ok (all) in 1910 s`, at loads of 3.7 to 9.2.
