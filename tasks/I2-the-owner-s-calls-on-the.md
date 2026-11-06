# I2: The owner's calls on the trick clock, timed medals, the bus and the env preset

State: closed
Lane: Game mode
Needs: I1
Branch: I2-state-machine-calls

## Task

The state-machine audit of 2026-11-06 asked the owner five design questions about how modes hand over. The owner answered
each on 2026-11-06; this task builds the answers. None touches `rider.gd`, `autopilot.gd` or a profile.

1. **The trick chain's clock pauses during a manual and a wall ride**, as it does in the air and on a rail. Today
   `Session.tick()` runs it whenever `r.on_snow and not r.fallen` (`scoring.gd:225`), and a manual is ridden on the snow,
   so a 360 into a 4 s manual pays 1,000×1 + 2,500×1, not 3,500×2. Owner: "Manual + wall ride".
2. **A Trick run's finish waits for the landing.** The chain banks as the rider crosses the line (`_finish`, `_trick_finish`),
   so a trick landed past it opens a chain that is never banked while the HUD still shows "+N". If the rider is in the air
   at the line, bank on touchdown, or lose the chain on a crash, then show the result. Owner: "Wait for the landing".
3. **Timed events award one medal per category**, as judged events do. `_timed_run()` (`ride.gd:2118`) awards one medal,
   in the fastest run's category, so a clean gold-pace slalom run and a faster boosted one earn only the assisted gold.
   Award the clean medal by the best clean run and the assisted one by the best overall. Owner: "One per category".
4. **The bus boards only from the menu and a free-ride, holds the ride while it loads, and a failed load can be
   dismissed.** Today `maps.gd` boards on B whenever a stop is near and `held` is false (`:150`, `:159`): mid-event, in
   the count, at the mat, skipping the forfeit question. Boarding doesn't hold the ride, so Esc during a load pauses the
   tree, `Maps` with it, and the load stalls behind a panel the screen hides. A failed load writes "The bus broke down"
   and leaves the opaque screen up, since only success hides it (`:140`). An event entered from a free-ride gate is not a
   free-ride. Owner: "Menu + free-ride, held".
5. **Under `SKIATTLE_PRESET`, a change on the settings screen saves only the key that changed** over the file's own
   values. Today `set_value` and `use_preset` save `values` whole (`settings.gd:207`, `:220`), which under the env are the
   preset plus defaults, so one change writes the preset over `settings.json` (README:2430 says "without saving it").
   Owner: "Save only the changed key".

## Touches

`scripts/scoring.gd`, `scripts/ride.gd`, `scripts/maps.gd`, `scripts/settings.gd`; `tools/test_ride_mode.gd`,
`tools/test_banked_slalom.gd`, `tools/test_bus.gd`, `tools/test_settings.gd`; the README's "Trick runs, combos and boost",
"Events, heats and medals", "Buses" and graphics settings sections. `ride.gd` means a ride review (`AGENTS.md`).

## Done when

- [x] Headless, a trick, then a manual held 4 s, then a trick bank as one chain of three; the same with a wall ride; both
      fail on `main`. (The manual's fails there; the wall's passes there too, since `rider.gd:629` already keeps
      `on_snow` false on a wall. It stays as a guard.)
- [x] Headless, a Trick run crossed in the air banks the landing's trick in the run's total; a crash after the line loses
      the chain; a run that crosses on the snow finishes at the line as before.
- [x] Headless, a timed event with a clean gold-pace run and a faster boosted run awards both the clean and the assisted
      gold; fails on `main`.
- [x] Headless, B at a stop does nothing in a timed run, an event (including one entered from a free-ride gate), the
      count, the mat or DONE; boards from the menu and a free-ride; the rider is held while loading; a failed load can be
      dismissed and leaves the ride as it was.
- [x] Headless, under `SKIATTLE_PRESET`, one change on the screen leaves every other key in `settings.json` as it was.
- [x] `tools/ride_trace.sh diff` shows the traced rides unchanged, and the steps `tools/gate_steps.py` names pass.
- [x] The `ride-reviewer` read it and the PR answers each finding.

## Comments

- 2026-11-06: closed by this PR. `a5be6cb` builds the five calls and `35b125d` answers the ride review. Each check ran
  first on I1's code, before any script change, and failed there except where noted: `test_ride_mode.gd`'s chain clock
  (manual 1,000 banked alone, then +3,500 x2; the wall's half passed) and Trick finish (in the air and crashed past the
  line both finished at the line with 1,000); `test_banked_slalom.gd`'s medals (`["", "gold"]` and `["gold", ""]`);
  `test_bus.gd`'s six "B boards nothing" states, the hold, Esc and on foot; `test_settings.gd`'s two saves under
  `SKIATTLE_PRESET` (12 and 3 keys off). On `35b125d` all pass: 13,500 and 10,500 for the two chains, 6,000 banked on
  the landing past the line, 0 after the crash, in at 5.02 s when never down, clean and assisted gold, then clean gold
  beside assisted bronze. The wall rule was already there (the rider is off the snow on a wall), so only the manual
  changed. Under the cap a trick still going pays nothing (`Session.closed`), a README known limit.
  `tools/ride_trace.sh` recorded before the first script edit and on `35b125d`: `diff` finds all 12 traces (four areas,
  three riders, 548 rides) byte for byte the same. The 46 steps `tools/gate_steps.py` names passed on `35b125d` with
  this file closed in 2797 s (`validate: partial`): city 15/15 on both riders, Baker 45/45, Stevens 75/75, Crystal
  139/139 on both.
