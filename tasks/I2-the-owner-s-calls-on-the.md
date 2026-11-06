# I2: The owner's calls on the trick clock, timed medals, the bus and the env preset

State: open
Status: blocked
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

- [ ] Headless, a trick, then a manual held 4 s, then a trick bank as one chain of three; the same with a wall ride; both
      fail on `main`.
- [ ] Headless, a Trick run crossed in the air banks the landing's trick in the run's total; a crash after the line loses
      the chain; a run that crosses on the snow finishes at the line as before.
- [ ] Headless, a timed event with a clean gold-pace run and a faster boosted run awards both the clean and the assisted
      gold; fails on `main`.
- [ ] Headless, B at a stop does nothing in a timed run, an event (including one entered from a free-ride gate), the
      count, the mat or DONE; boards from the menu and a free-ride; the rider is held while loading; a failed load can be
      dismissed and leaves the ride as it was.
- [ ] Headless, under `SKIATTLE_PRESET`, one change on the screen leaves every other key in `settings.json` as it was.
- [ ] `tools/ride_trace.sh diff` shows the traced rides unchanged, and the steps `tools/gate_steps.py` names pass.
- [ ] The `ride-reviewer` read it and the PR answers each finding.

## Comments
