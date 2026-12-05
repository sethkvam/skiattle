# M1: Multiplayer: race a cross heat together

State: open
Status: ready-for-agent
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

- [ ] A headless test runs a host and two clients under the autopilot on the Admiral Way cross, as three processes on 127.0.0.1, or as three `MultiplayerAPI` branches in one process if the sandbox blocks local UDP.
- [ ] Each client draws every remote rider within 0.5 m of where that rider was 100 ms earlier.
- [ ] All three agree on the finish order and times to the frame.
- [ ] A client that quits mid-run leaves the others racing.
- [ ] Report the bandwidth per rider.

## Comments
