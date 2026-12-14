# Z1: Zombie survival: ride and shoot

State: open
Status: ready-for-human
Lane: Game mode
Needs: B1
Branch: night/Z1-zombie-survival-ride-and-shoot

## Task

*Owner: "extending B1 like a Vampire Survivors style spawning of zombies to shoot. Freeride/run
through courses during. Megabonk style."* Add a survival event on Seattle. Zombies spawn around the
rider in growing waves, the guns fire on their own, and the player's job is the riding: choose a
line, keep speed, freeride or take a course. Kills drop XP, and each level offers a choice of three
upgrades. B1 builds the rifle and the heart, and this event reuses them. Biathlon stops to shoot; this
never stops.

**What it borrows, and from where.** Weapons fire by themselves while the player moves and chooses
upgrades. Slots fill from level-ups, then level-ups only upgrade what is held (Vampire Survivors holds
six weapons and six passives, one wave a minute spawned just off screen; Megabonk's weapons and tomes
work the same way). A run has a timer of about 10 minutes, then a Final Swarm that gains power and
speed until it kills you (Megabonk guides). Vampire Survivors' clock runs 30 minutes, too long here.
Guide sites are the source for these, and they disagree in places, so the numbers below are game
values and say so. Cite what you use and check it against the game where you can.

**The run.**

- Format `survival` in `events.json`, entered from the picker like any L1 event. West Seattle is the
  first venue: it holds the High Point to Fauntleroy run (4.9 km, 612 s under the autopilot, about one
  whole timer), Admiral to Alki Beach, the Admiral Way cross, the West Seattle fall line and B1's
  Hiawatha Playfield, where the run starts.
- 10:00 on the clock, with elites at 3, 6 and 9 minutes that drop a chest. At 0:00 the Final Swarm
  starts and spawns speed up until the rider dies. Health 100, no healing except pickups. Death ends
  the run. The result is time survived and kills, kept in the career file. Medals: bronze for 6:00,
  silver for 10:00, gold for 2:00 inside the swarm (game values, from the Megabonk milestones in the
  guides).

**Riding during the run.** This is the owner's "freeride/run through courses during", and what makes
it this game.

- No line and no reset for leaving one, as L1's freeride. Off the map or sunk goes back to the last
  place on the ground, for 10 health.
- Every course on the map stays live. Riding through its start banner starts it with no count; each
  100 m checkpoint pays XP and its finish pays a chest. Leave it at any point and pick it up again at
  a later checkpoint. The HUD points at the nearest start, since R2's overlay comes later.
- **The way back up.** Gravity ends every line at the bottom, and pushing tops out at `skate_max`
  (6 m/s on skis), so a finish needs a way back. Each course finish has a shuttle: stop in its marker
  for 3 s and it drops you at the next course's start. The clock keeps running and the zombies around
  you are left behind. That stop is the risk, so it needs clearing first.
- Tricks pay XP on the rider's `landed` signal. A crash costs what it costs today: time on the ground
  while they catch up.

**Zombies.** Walkers at 2.5 m/s (a brisk walk), runners from 3:00 at 5 m/s, sprinters in the swarm
faster than `skate_max`, so that flat ground is unsafe late and the hill is the escape. They spawn on
a ring 40 to 70 m out, biased along the rider's velocity. A pure ring would let a rider at 20 m/s
outrun all of them, so at speed they have to appear ahead. Past 120 m behind they are recycled.
Touching one costs health per second of overlap, so a fast pass costs little. Above 15 m/s the rider
bowls a walker over, for a kill.

**Weapons (four slots) and passives (four slots).**

| Weapon | Does | Reads |
|---|---|---|
| Biathlon rifle (start) | one target, nearest; upgrades add pierce and rate | `Biathlon.Sway`, `Heart` |
| Sniper rifle | the owner's original ask: slow, targets the toughest in range, pierces a line | the same, longer range |
| Avalauncher | lobbed area shot at the thickest crowd (a real avalanche-control gun; cite one) | - |
| Rooster tail | a spray of snow off a carve that hits what is behind you, stronger with speed | rider speed and carve |

Passives: damage, fire rate, projectiles, pickup radius, max health. **No upgrade touches the rider.**
`docs/GAME_LOOP.md` says the physics is real and bought stats would break it, so speed, friction and
grip are not on the list. Upgrades last one run, so progression between runs stays as that doc has it.

**The heart still matters.** Aim error is B1's sway, so a hard push spoils the shot. B1's numbers are
for holding still: standing sway is 40 to 60 mm rms at 50 m, about 1 mrad, which never misses a
0.5 m wide zombie. Scale it up for shooting on the move by a game value set from a printed table, so
the rifle hits about 90 % at rest and about 60 % at maximum heart rate on a walker at 30 m.

**How to build it.**

- `survival.gd` holds the run as plain logic with a seed, as `biathlon.gd` does: clock, spawner, zombies,
  weapons, XP. No node per zombie, and no `CharacterBody3D`. Packed arrays, a 4 m spatial hash, one
  `MultiMeshInstance3D`, and a cap of 300 alive (a game value, raised if the check below has room).
- Zombies stand on `terrain.data.get_height()`, read every few ticks. Each one casts one ray ahead
  every 0.5 s against layer 1 to slide along buildings, about 10 rays a tick at the cap. Spawns reject
  water (layer 4) and anywhere a ray lands over 1 m above the ground, which is a roof.
- Contact is an overlap test only. **Nothing writes to the rider**: no knockback, no body in its
  collision mask. `rider.gd` is another lane, and this keeps every ride trace unchanged.
- Autofire leaves the right stick and J/L/I/K to air tricks. A level-up takes one key per choice and
  doesn't pause the world (a pause would break a jump in flight); it slows time to 30 % until chosen,
  or picks after 5 s. Check that this feels right; it is the first thing a playtest may change.

**Left for later, as their own tasks once this plays well:** Stevens, Crystal and Baker as venues with
their real vertical, gold and priced chests, charge shrines, characters, a boss gate, zombies in
multiplayer (M1), street spots and grinds paying XP (S2), and R3's heli as a way back up.

## Touches

New `survival.gd` and `tools/test_survival.gd`; `ride.gd` (mode, HUD, level-up choice); `events.json` and
`events.gd` (format, medals by time survived); `tools/validate.sh` (one more run); README. Reads
`biathlon.gd` and the rider; writes to neither. `ride.gd` means a ride review (`AGENTS.md`).

## Done when

- [x] One seed gives the same kills, level and time of death twice over; another seed gives different ones.
- [x] The spawner holds to its rules: at rest the ring is even, at 20 m/s most spawns are ahead, none land in water or on a roof, and the cap holds. A zombie walking at a building ends up round it or stuck beside it, never inside.
- [x] Scripted shots print the table of hit rate against heart rate and range, at about 90 % at rest and about 60 % at maximum. Each weapon's damage, pierce and area are checked against a fixed crowd.
- [x] Level-ups offer three choices, full slots offer only upgrades, and a scripted run has every rider field unchanged by any upgrade. A ride trace of a run with zombies matches one without, to full precision.
- [x] A course run mid-event pays its checkpoints and its chest, leaving it costs no reset, and a shuttle stop moves the rider to the next start with the clock still running.
- [x] Under the autopilot the event runs from its gate to death inside the swarm or to the 2:00 gold, on skis and the board, and the result reaches the career file. The test prints the time survived, kills and level.
- [x] 300 zombies cost at most 2 ms a tick of simulation in the headless test (of 16.7 ms at 60 fps), with the figure printed.
- [ ] A person plays three runs at a display: is the first minute readable, do the waves pressure the rider, does speed feel like the escape, and does the frame rate hold with 300 zombies (`bench.gd`)?

## Comments

- 2026-11-01: planned from the owner's request, on B1's open PR #41 (branch `build-b1`), so the names read
  from `biathlon.gd` are that branch's. Needs only B1, not R2: L1's freeride already rides with no line,
  so this needn't wait on X1 and R2.
- 2026-11-01: the owner confirmed three choices: Z1 runs right after B1, ahead of X1; the guns are fully
  automatic; a level-up slows time to 30 % until chosen, or picks after 5 s, rather than pausing.
- 2026-11-02: built on `night/Z1-zombie-survival-ride-and-shoot`. `tools/test_survival.gd` (in `tools/validate.sh` city and all) has
  run the first seven boxes; the numbers are in the README's Zombie survival section. The cost check holds the average (0.286 ms) and the
  99th percentile (1.247 ms) to 2 ms; the worst single tick in that gate was 2.189 ms. Ride trace caveat: the trace takes each level-up
  at once, because slow time changes the rider's step by design. The ride review's findings are answered in the PR.
- 2026-11-02: the last box needs a person at a display. Play three runs of West Seattle zombie survival from the picker, and judge: is
  the first minute readable, do the waves press you (the autopilot's health stays over 50 until the swarm, so they may press too little),
  does speed feel like the escape, and does the 30 % slow time at a level-up feel right? Then, for the frame rate,
  run `bench.gd -- --zombies 300` (README, Zombie survival). Nobody has seen the zombies, the shots or the HUD yet.
- 2026-11-02: `tools/validate.sh` passed in 1066 s at `ee102e6`, on `main` at `7bae9b6`. It needed Baker rebuilt in this worktree first:
  the main checkout's generated Baker still has 38 courses, from before K2, against the baseline of 44 (README, Running the ski areas).
- 2026-11-02: merged `main` at `9844582` (K3, S2, S5, S7) in `e2a8986`. The conflicts were additive: format comments and `_gates`' signature.
  S5's new stumble landing now pays half a trick's XP, as a hard landing does (`bdf0f96`). `tools/validate.sh` passed in 1036 s at `bdf0f96`, with
  Baker's 45 courses cloned from the main checkout, which has them again. At the cap: 0.254 ms on average, 1.056 ms at the 99th percentile, 1.794 ms
  at worst. Seed 13's results didn't change on either rider, and the upgrade check now covers 130 rider and profile fields.
- 2026-11-02: a second ride review read the merge at `54e3130` and found nothing that changes a ride outside a survival; the PR answers its findings.
  `96a8439` fixes two: XP after death, and the zombie view left behind the picker. `tools/validate.sh` passed in 1067 s at `96a8439`, on `main` at `9844582`.
  At the cap: 0.244 ms on average, 1.016 ms at the 99th percentile, 1.718 ms at worst.
