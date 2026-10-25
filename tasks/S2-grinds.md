# S2: Grinds

State: open
Status: blocked
Lane: Rider
Needs: S1, D1
Branch: -

## Task

Land on or ride into a `rail` or `ledge` aligned within 30° and you lock onto its line.
You slide with rail friction (cite a figure for a ski or board base on steel), lean to
stay balanced, and leave at the end with your speed. Losing balance means you fall off,
not crash.

## Done when

- [ ] A headless test drops the rider onto a test rail at 8 m/s and it slides the length the friction predicts (±5 %).
- [ ] It grinds a real OSM rail from `street_spots.json` end to end, and at 45° off it misses the lock.

## Comments
