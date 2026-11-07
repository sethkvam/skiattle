# G7: Stable test sorts and two unexplained drifts

State: open
Status: blocked
Lane: Tools
Needs: T4
Branch: night/G7-stable-test-sorts-and-two-unexplained

## Task

Three small leftovers from #68's review and #73. Keep it small: this is tidying, and a drift that won't explain itself cheaply gets a plain sentence, not a hunt.

1. **Sorts.** `wall_rides`' sort, the one #68's review named, is already fixed on `main`: `test_wall_rides.gd:87` breaks a tie on `spot_id` (`f84b0d8`). The same shape remains at `test_grinds.gd:66` and `test_spot_book.gd:149`, which sort rails by length alone. Godot's sort isn't stable, by that review, so two rails of one length could swap between builds. No failure has been traced to it. Break those ties on `Spots.key_of` or the OSM id, which survive a rebuild.
2. **The Admiral Way cross's 0.95 s.** On the board it gains a 4th landing and 0.95 s between S7's spots and S8's, with the nearest changed collider 2.3 km away and only Lumen Field before it in the sequence (README, "S8's colliders"; #68's finding 3). The review's guess, inferred, is the physics server visiting a different set of bodies. It asked for one ride alone. Ride it alone on the current spots, and state in the README what that shows.
3. **Admiral to Alki's 1.45 m.** On skis it parts by 1.45 m from 76 s in, between #73's rebuilt data and main's old data, and not on the board. #73 rules out code, by a control, and infers R4's or S8's data without finding which. If pre-S8 spots or pre-R4 tiles survive in a worktree, swap one in and ride it. If it takes more than one rebuild, stop: say it's unattributed, and what was tried.

T4 comes first, since both drifts were read in sequence and T4 may remove them or move them.

## Touches

`game/tools/test_grinds.gd`, `game/tools/test_spot_book.gd`, the README's lines on these two rides. No game code and no pipeline step.

## Done when

- [ ] `test_grinds.gd` and `test_spot_book.gd` sort with a tie-break that survives a rebuild, and both pass.
- [ ] The README says what the Admiral Way cross does ridden alone on the current spots, in place of or beside the 0.95 s.
- [ ] Admiral to Alki's 1.45 m is attributed to R4's or S8's data with the ride that shows it, or stated as unattributed with what was tried.
- [ ] `tools/validate.sh` passes, with `wall_rides`' limit of 12 as it is.

## Comments

### 2026-11-03

Filed from #68's review and #73's table of what moved. `wall_rides`' limit, also in that review, is done (`9f57aef`), so it isn't here.
