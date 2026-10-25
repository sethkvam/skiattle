# S6: Reference list of urban ski spots

State: open
Status: ready-for-agent
Lane: Research
Needs: -
Branch: night/S6-reference-list-of-urban-ski
Model: claude-sonnet-5-5, effort medium

## Task

*Owner idea: "feed newschoolers city vids for inspo (rails, banks up buildings)".*
Agents can't watch video, so work from written sources: urban segments in Newschoolers
and ski films (titles, descriptions, forum threads, stills), skate spot databases, and
photos. Write `docs/STREET_SPOT_REFERENCE.md` with:
- the feature types (down rail, kinked rail, flat bar, gap, drop, wallride, bank to
  wall, roof drop, stair set), their typical dimensions and the speeds they're hit at;
- at least 20 known Seattle spots with coordinates, each checked against
  `street_spots.json`: found, found with the wrong dimensions, or missed.

## Touches

`docs/` only. Needs `street_spots.json`, or run `56_street_spots.py` into `$TMPDIR`.

## Done when

- [x] The recall table is filled in, and each miss names the detection rule in `56_street_spots.py` that would find it.
- [x] Fixing those rules is a follow-up task.

## Comments
