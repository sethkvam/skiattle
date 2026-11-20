# U5: Race name tags that don't pile up

State: open
Status: ready-for-agent
Lane: Game mode
Needs: -
Branch: night/U5-race-name-tags-that-don-t

## Task

The first real-display renders of a race (#72, 1920 × 1080, Windows, `main` at 15f001e) show the rivals' name tags piled on
each other when they ride abreast: "Wren", "Kai" and "Ines" can't be told apart at 2, 5 and 10 s, and at the count "Your best"
joins them.

From the code on `main`: a rival's tag is a `Label3D` named `Tag` made in `race_ride.gd`'s `_add_other()` (`:118`), billboarded,
2.3 m over the rider, `font_size` 64 at `pixel_size` 0.008, so about 0.5 m tall in the world whatever the distance, its text
`rival.name` and its colour the grudge's. The ghost's is the same in `ghost.gd`'s `make_figure()` (`:90`), `font_size` 48,
"Your best" or "Your assisted best". `_add_lanes()` (`race_ride.gd:73`) starts the field side by side in lanes from
`rivals.gd`'s `lanes()`, so at the start every tag is in one row a lane apart, and seen from the chase camera behind they
cover each other. Nothing spreads them out.

Choose how: draw the tags on the HUD at each rider's `Camera3D.unproject_position()` and lay them out with a pass that moves a
tag up until it clears the ones already placed (nearest rider first); or keep the `Label3D`s and stack their heights by
screen overlap; or show only the nearest few with a count. Say which and why. A tag still names its rider, keeps the grudge's
colour, and the ghost's still reads as the ghost's.

Frames, on the Windows desktop (not reachable from the Mac), under `D:\dev\skiattle-tools\captures\merged-15f001e-1080\race\`:
`ride_race_count.png`, `ride_race_02s.png`, `ride_race_05s.png`, `ride_race_10s.png`; the same names under `merged-15f001e\`
at 3024 × 1898.

## Touches

`scripts/race_ride.gd` (`_add_other`, the tags' update each frame), `scripts/ghost.gd` (`make_figure`'s tag), `tools/test_rivals.gd`
(a layout check). `race_ride.gd` means a ride review (`AGENTS.md`); nothing here may change how a rival rides.

## Done when

- [ ] Headless, in a race at 1920 × 1080 and 1280 × 720 (`get_root().size`) with a ghost, at the count and at 2, 5 and 10 s of
      the race on the chase camera, every tag in front of the camera is either shown with a screen rect (from
      `unproject_position` and the text's measured size) that intersects no other shown tag's, or hidden by the rule the PR
      states, and the nearest rival's tag is always shown.
- [ ] The check fails on `main` as it stands at the count, and the PR shows that output.
- [ ] `test_rivals.gd` passes with no check dropped, `tools/ride_trace.sh diff` shows the race rides unchanged, and
      `tools/validate.sh` passes.
- [ ] The `ride-reviewer` read it and the PR answers each finding.
- [ ] A person looks at `capture_ride.gd`'s race frames at 1920 × 1080 on a display: every shown name reads, and the ghost's
      tag is told apart from the rivals'.

## Comments

### 2026-11-06

Filed from #72's renders.
