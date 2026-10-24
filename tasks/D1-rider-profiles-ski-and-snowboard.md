# D1: Rider profiles: ski and snowboard

State: open
Status: ready-for-agent
Lane: Rider
Needs: S3
Branch: night/D1-rider-profiles-ski-and-snowboard
Model: claude-fable-5-1, effort high

## Task

*Owner idea: "snowboard / split ski".* Move the rider's constants (drag areas, μ, edge
grip, brake, stance, planing area) into a profile resource, with a ski profile and a
snowboard profile. The board rides sideways: heelside and toeside edges with different
grip, a single plank's drag and wetted area, and a sideways-stance model. Add a rider
picker to the run menu. Every later rider task builds on these profiles. Give S3's tricks
the board's set: frontside and backside spins, and switch.

## Touches

`rider.gd`, new `rider_profile.gd` + two `.tres`, a board model, the picker in `ride.gd`. Coordinate with the Game mode lane on the menu.

## Done when

- [ ] `test_rider_physics` passes for both profiles, including the check against free speed and the T1 check.
- [ ] With each profile the city rides 10/10 and the ski areas hold T1's count.

## Comments
