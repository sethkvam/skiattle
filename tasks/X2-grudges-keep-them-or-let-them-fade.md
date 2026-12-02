# X2: Grudges: keep them, or let them fade

State: open
Status: needs-info
Lane: Game mode
Needs: -
Branch: -

## Task

**This one is for the owner to judge by playing.** X1 made grudges permanent, and #69's review (finding 7) asked whether to accept that or ask for decay or a reset. No headless check can say whether it's fun, so no agent should start until the owner has played it and written the answer under Comments.

What the code does, by reading on `main` at `470f743`:

- Each knock adds one (`ride.gd:1761`) and nothing takes one away. It's saved in the career file, the only reset.
- The extra speed stops at 3 knocks, +0.65 m/s² and +0.65 m/s each (`rivals.gd:43-45`, `:63`). The hunting starts at any count above 0 (`rivals.gd:407`).
- A rival hunts within 12 m, with the player within 3.5 m of its line, in clear sight, and ahead of it. The same pair can knock once in 3 s (`rivals.gd:46-47`, `:51`).
- X1's test rider takes bronze in the cross through its own knocks, so a player who rides in traffic may end up with every rival hunting them for good.
- No soft-lock, by #69's review: a hunting rival passes and is gone.

**The start line.** At the gun every speed is zero, so "ahead" passes (`to.dot(r.velocity)` is 0, `rivals.gd:414`), and a rival with a grudge in the next lane, `LANE_M` 2.5 m off, steers at the player. A knock then takes 2 m/s closing within 0.8 m (`rivals.gd:48`, `:50`), and only a rival with a grudge can knock the player. So it looks able to knock the player down at the start line. That is inferred: nobody has ridden it. `test_rivals.gd`'s grudge race checks for wall hits, not this.

**What to look for.** To skip the knocks, set `"grudges"` in the career file to `{"<rival id>": 3}`, with the ids from `race_rivals` in `game/events.json`, and make a copy of the file first.

1. At the gun, with a red-tagged rival in the next lane: over about ten starts, how often does it knock you, and does it read as a rival or a bug?
2. In a race: when one hunts you, can you see it coming and get away, and is that fun?
3. After about five races ridden in traffic, how many rivals are red? Does everyone hunting you feel earned, or like noise?
4. At 3 knocks a rival has about 2 m/s more: can you still win?

**Then choose:** keep them as they are; let one fade (say, a knock off for each race ridden with no new one); forgive at a medal or a new career only; and, on its own, a grace after the gun before any rival hunts.

## Touches

If anything changes: `scripts/rivals.gd`, `scripts/ride.gd` (`_touch`), `scripts/events.gd` (`Career`), `tools/test_rivals.gd`, the README's rivals section. `ride.gd` means a ride review.

## Done when

- [ ] The owner has played it and written the decision under Comments, then set `Status: ready-for-agent`, or closed this as `wontfix` if grudges stay as they are.
- [ ] If a fade or a reset is chosen: a headless test on a scratch career shows the count falling by the rule and reading back after a restart.
- [ ] `tools/ride_trace.sh diff` shows every plain run's trace unchanged, and `tools/validate.sh` passes.

## Comments

### 2026-11-03

Filed from #69's review, and #73's list for the owner (item 7). The last three boxes apply only once the first is answered.

### 2026-11-23

The owner split the start line out as X3, ready for an agent: it reads as a bug from the code (at the gun every speed
is zero, so "ahead" passes for any rival) and a headless race can check it. Keeping grudges, letting them fade or
forgiving them still waits on the owner playing it.
