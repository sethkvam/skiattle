# K2: Baker's trail map, lifts and lodges

State: open
Status: ready-for-agent
Lane: Baker
Needs: K1
Branch: t3/416a0cb1

## Task

Twelve of Baker's 37 trail-map runs aren't found by name in OSM. Several are naming
splits (Upper and Lower Easy Money vs OSM's Easy Money, Honkers, Mitzi's Mother);
match those with an alias table. The rest (Bobcat, Roly Poly, 8 to 5, the cat tracks)
need lines: trace them from the trail map against the lidar's groomed surface, and mark
them as traced. Give Baker's lifts chairs on the haul rope at the published spacing.
Model the Heather Meadows and White Salmon lodges from the lidar and photos, not as
plain blocks.

## Done when

- [ ] At least 33/37 trail-map runs are found, and each remaining miss is explained.
- [ ] Baker rides 38/38 (or more with the traced runs).
- [ ] The lodges pass `64_verify_models`-style ray checks against the lidar.

## Comments
