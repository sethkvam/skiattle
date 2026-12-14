# V17: Tune daytime Ultra to hold 60 fps on Apple Silicon

State: open
Status: ready-for-agent
Lane: Look
Needs: -
Branch: -

## Task

V15 found that Ultra by day (with no optional lighting effect enabled) runs over the 16.7 ms
60 fps frame budget on an M3 Pro at 1920 × 1080: 17.2 ms median / 23.4 ms p95 on James Street
and 20.7 ms median / 27.0 ms p95 on Interlaken. Ultra at the blue hour already holds 60 fps
(13.1 / 15.5 ms on James Street and 13.7 / 16.5 ms on Interlaken in V8), because the blue hour
switches off the shadow-casting sun.

Measure where the daytime Ultra cost goes on M3 Pro (directional shadow atlas / cascades / soft
sun blur, full-resolution SSAO, SSIL, TAA, near-detail cell reach, or shader cost), trim the
least visible daytime cost on Ultra until both James Street and Interlaken hold p95 below
16.7 ms at 1920 × 1080 on M3 Pro (or document the exact visual tradeoff if a setting stays
above 16.7 ms), and keep High, Medium, Low, and all ride traces unchanged.

## Touches

`game/scripts/settings.gd`, `game/scripts/city_light.gd`, `game/scripts/winter_trees.gd` or
`game/scripts/street_detail.gd` (if near-detail reach is tuned), `README.md`, and preset/look
tests. No rider, pilot, terrain, course, or collision changes.

## Done when

- [ ] Isolate the daytime Ultra GPU/frame cost on M3 Pro at 1920 × 1080 on James Street and Interlaken using `tools/v3_compare.py --production --only-timing --preset ultra --light day` and `game/tools/capture_look.gd -- --layers`.
- [ ] Bring daytime Ultra p95 below 16.7 ms on both James Street and Interlaken on M3 Pro at 1920 × 1080 (or document the measured tradeoff), with paired before/after daytime Ultra stills and no regression to High, Medium, Low, or dusk Ultra.
- [ ] `tools/validate.sh quick` and the affected look/settings steps pass, and `tools/ride_trace.sh diff` stays byte-identical.
- [ ] Record before/after numbers and the exact reproduction commands in `README.md`.

## Comments

### 2026-12-14

Filed from the follow-up surfaced by [V15](V15-optional-lighting-trials.md): daytime Ultra on
M3 Pro at 1920 × 1080 measured 17.2 ms median / 23.4 ms p95 on James Street and 20.7 ms median /
27.0 ms p95 on Interlaken without any optional lighting effect. On `your-desktop` (RTX 4070
SUPER), `bench.gd` Ultra day at `crystal_base` is 4.49 ms p50 / 5.06 ms p95.
