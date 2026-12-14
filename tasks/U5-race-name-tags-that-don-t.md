# U5: Race name tags that don't pile up

State: closed
Lane: Game mode
Needs: -
Branch: night/U5-race-name-tags-that-don-t

## Task

The first real-display renders of a race (#72, 1920 × 1080, Windows, `main` at e321134) show the rivals' name tags piled on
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

- [x] Headless, in a race at 1920 × 1080 and 1280 × 720 (`get_root().size`) with a ghost, at the count and at 2, 5 and 10 s of
      the race on the chase camera, every tag in front of the camera is either shown with a screen rect (from
      `unproject_position` and the text's measured size) that intersects no other shown tag's, or hidden by the rule the PR
      states, and the nearest rival's tag is always shown.
- [x] The check fails on `main` as it stands at the count, and the PR shows that output.
- [x] `test_rivals.gd` passes with no check dropped, `tools/ride_trace.sh diff` shows the race rides unchanged, and
      `tools/validate.sh` passes.
- [x] The `ride-reviewer` read it and the PR answers each finding.
- [x] A person looks at `capture_ride.gd`'s race frames at 1920 × 1080 on a display: every shown name reads, and the ghost's
      tag is told apart from the rivals'.

## Comments

### 2026-11-06

Filed from #72's renders.

### 2026-11-19

The tags are drawn on the HUD now (`scripts/name_tags.gd`, built by `hud.gd`), laid out each frame: the rivals on the
screen nearest the camera first, then the ghost, each held on the screen sideways and moving up until it clears the tags
already placed; hidden behind the camera, off the screen, or, the first excepted, when it would go over the top. Commits
811797d (Branch:), cdbb1be (the check and the race hashes), feb30df (the layer), 37a1569, 5d3e5c6 and 9078ce3 (the README,
the ride review's fixes).

- Boxes 1 and 2: `test_rivals.gd`'s part 5, at 1920 × 1080, 1280 × 720 and 2560 × 1080, at the count, 2, 5 and 10 s and
  with the field crowded near the top of the screen: all 15 pass on the branch and all 15 fail on `main`'s scripts (667ba69),
  the count included. The PR shows both.
- Box 3, not ticked. `test_rivals.gd` passes with no check dropped (67 checks, against `main`'s 52 outside part 5, which
  read the same), and the eleven races of parts 3 and 4 hash the same on `main`'s scripts and the branch's.
  `tools/ride_trace.sh diff` of the city on skis is the same byte for byte (21 runs), though `test_runs.gd` takes the Ride
  node out and so rides no race; the hashes are the evidence for the races. The steps picked for this change pass:
  `rivals`, `events`, `resort_events`, `sound`, `progression` and `progression_restart`, and `quick`'s `tracker`, `tools`,
  `returnkit`, `physics`, `contracts`, `rider_figure` and `ride_mode`. `quick`'s `scenes` step fails, as it does on `main`:
  since 5f2aecc (G11) `tick.sh built` asks for Suzzallo's and the Underground's insides, but `tools/test_check_scenes.py`'s
  made-up checkouts write only the library's (`:77`), so all five of its cases fail. `check_scenes.py` itself passes here.
  Tick this box once that test is fixed and `tools/validate.sh quick` passes.
- Box 4: the ride review found nothing that moves a ride; the PR answers its five findings.
- Box 5, for a person: render `capture_ride.gd`'s `race` view at 1920 × 1080 (`ride_race_count.png`, `ride_race_02s.png`,
  `_05s`, `_10s`) and check that every shown name reads and the ghost's slanted pale blue tag is told apart from the rivals'.
  Watch too whether a tag jumping a whole row, when the one under it comes or goes while the field carves, reads badly.

### 2026-11-23

- Box 3: G12's fix reached `main` in `3ef685d` (E5, #138), and `tools/validate.sh quick` on `main` at `65b7c32` passed,
  `scenes` included: `validate: ok (quick) in 102 s, load 17.19`. With the steps already run on the branch (above), the
  box is ticked.
- Box 5: rendered on the Windows desktop at 1920 × 1080, fullscreen, the High preset, on `main` at `65b7c32` with its data
  rebuilt for that commit; `capture_ride.gd` exit 0, `capture_ride: PASS`. Judged by the desktop's agent and the owner's
  agent on the Mac at the owner's request (`U5_ride_race_count.png`, `U5_ride_race_02s.png` on the orphan branch
  `scratch/captures-0df0f55`, `f087764`): every shown tag reads, with no overlaps at the count, 2, 5 or 10 s; the ghost's
  "Your best" is italic, pale blue and smaller, the rivals' upright and white. No tag was seen jumping a row in these frames.

All boxes ticked, so this closes.
