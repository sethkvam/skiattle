# M1: Multiplayer: race a cross heat together

State: closed
Lane: Game mode
Needs: X1
Branch: night/M1-multiplayer-race-a-cross-heat

## Task

*Owner idea: "multiplayer".* First slice: a heat of two to six riders on L1's Admiral Way
cross course (FIS snowboard cross runs heats of 4 or 6), on a LAN or by IP address,
with Godot's high-level multiplayer over ENet. The host owns the course, the countdown,
the checkpoints and the finish order. Each player simulates their own rider and sends
its state at 20 Hz, and the others draw it about 100 ms behind, interpolated like X1's
ghosts. Riders pass through each other, as ghosts do. A lobby screen hosts or joins by
address, with a name and a rider profile (D1). Internet play through NAT (a relay or
Steam), rider collisions and the other modes follow as tasks of their own.

## Touches

new `scripts/net.gd` and the lobby; `ride.gd` (shared start, results); X1's snapshot format.

## Done when

- [x] A headless test runs a host and two clients under the autopilot on the Admiral Way cross, as three processes on 127.0.0.1, or as three `MultiplayerAPI` branches in one process if the sandbox blocks local UDP.
- [x] Each client draws every remote rider within 0.5 m of where that rider was 100 ms earlier.
- [x] All three agree on the finish order and times to the frame.
- [x] A client that quits mid-run leaves the others racing.
- [x] Report the bandwidth per rider.

## Comments

- 2026-12-05: closed by its PR (`night/M1-multiplayer-race-a-cross-heat`, `eae34bd`). `test_net.gd` (the gate's `net`
  step) races a host and two clients as three Godot processes on 127.0.0.1, the sandbox letting local UDP through, each
  working the lobby's own controls, two heats under the autopilot in real time. Each draws every other rider 0.281 m at
  worst from where it was 100 ms before in heat 1 (0.190 m at the 99th percentile, 41,955 frames) and 0.215 m in heat 2,
  with no state lost. All three hold Ana 1:51.750 (6,705 frames), Cy 1:52.900 and Ben 1:56.567 to the frame. Cy quits 30 s
  into heat 2, and Ana and Ben ride on to the line in the same frames with Cy out and last. A client sends 1,475 B/s
  (2,140 B/s with UDP and IP), the host 8,443 B/s (README, Multiplayer). Getting under the 0.5 m took three changes the
  test found: each frame judged at its beat rather than the wall time it ran, states stamped off the OS clock as they
  leave and sent at once, and ENet's throttle off. The ride review found that a digit key started a run under the lobby
  and that the new button pushed Controls under a 1080-pixel screen's edge; both fixed in `eae34bd`. Gate: `validate: ok
  (quick) in 89 s, load 5.69`, then `validate: partial: 10 steps passed in 1217 s, load 8.48` (`events`, `net`,
  `progression`, `progression_restart`, `biathlon`, `survival`, `rivals`, `free_ride`, `settings`, `resort_events`), and
  `net` again on the final test, `validate: partial: 1 steps passed in 257 s, load 7.12`. Internet play through NAT, rider
  collisions and the other modes are their own tasks, as the task says; none is filed yet. For a person on a display:
  open the lobby (Multiplayer, beside Settings in Seattle's picker), host on one machine and join from another on the
  same network, ride a heat, and say whether the lobby reads well and the others' figures move smoothly.
