# F4: Pike Street's drop off MarketFront's terrace

State: closed
Status: wontfix
Lane: City map
Needs: F3
Branch: -

## Task

Since F3, Pike Street to the piers falls on both profiles at 1,916-1,917 m. The line leaves MarketFront's terraces at
1,909-1,911 m and its surface drops 4.7 m (engine) in 6 m onto the Overlook Walk's deck, and the rider lands there at
4.2 m EFH on skis and on the board, gets up and finishes. On `main` before F3 it flew the same drop and landed at 2.67 m
(skis) and 2.71 m (board), within 10 % of a fall, sliding down ground that `groom`'s shelf had raised under the terrace's
edge: the line touches the snow there for 2 m between two of `market.py`'s decks, and that 2 m band ended in a 4 m
shelf that stood up to 15.5 m (true) over the 2 m grid's drop below the terrace. F3 ended the shelves and leaves a band
that short unlevelled (README, Vertical exaggeration), so the drop is the models' own: MarketFront's terrace and the
walk meet 4.7 m apart at the line, 77.2 m and 72.5 m in the engine.

Find what the real MarketFront and Overlook Walk do there (a stair, a ramp, a level join, a route the run should take
instead) and build or route that, so the run rides down it without a fall.

## Touches

`pipeline/market.py` (the terraces or the walk's profile), or `pipeline/51_runs.py` (the run's waypoints over
MarketFront), with the city rebuild its PR names. Either moves a ride: `make rides` and the ride review.

## Done when

- [ ] Pike Street to the piers rides on skis and on the board with no landing over 3.0 m EFH between 1,900 and 1,930 m.
- [ ] `tools/validate.sh quick`, `make rides` and the ride review pass.

## Comments

### 2026-12-06

Filed from F3 (`night/F3-end-groom-s-levelled-bands`), whose rides found it. `needs-triage`, so the dispatcher waits for
the owner.

### 2026-12-16

The owner's call: keep the drop. MarketFront's terrace and the Overlook Walk stay 4.7 m apart at the line, as the models
build them, and the fall at 1,916–1,918 m stays: the rider gets up and finishes, which the ride test allows. Closed as
`wontfix` with its boxes unticked; the README says the drop stays on purpose.
