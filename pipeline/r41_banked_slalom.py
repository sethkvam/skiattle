"""The Legendary Banked Slalom's course (K3) -> a run in data/resorts/<key>/out/runs.json, its banks in
game/resorts/<key>/features.json, and data/resorts/<key>/out/banked_slalom.json with its figures.

usage: r41_banked_slalom.py [baker]     (after r40_runs.py, which rewrites runs.json; before r50_export.py)

resort_spec.json's banked_slalom block holds what is published, each figure with its source, and what isn't.

  Axis. The gully's floor: the least-cost path on the 1 m ground from the start, near the top terminal of Chair 5,
  through a corridor round OSM's Natural Halfpipe, where a metre costs more the higher the cell stands over the lowest
  ground within FLOOR_WINDOW_M. It is smoothed over AXIS_SMOOTH_M, and it ends where the ground has fallen the block's
  vertical_m below the start.

  Line. turns apexes, evenly spaced along the axis after a run-in, swing to alternate sides. Each swings up to
  SWING_M, stopping short where the ground beside the axis rises over SWING_RISE_M, but at least SWING_MIN_M, up the
  wall if it must, as the race rides the walls.

  Bed. The summer lidar has the gully bare, with rock and a creek in it, and the race rides it under the winter's snow.
  So the course rides a bed of snow over the ground: the height the ground reaches along the line, carried down so it
  never rises, then smoothed. It stays BED_OVER_M or more over the ground under the line.

  Banks. tan(bank) = v² / (g R), as features.py's berms, for the speed the course gives (DESIGN_MS) and the line's radius
  at each point, at most BANK_MAX_DEG. Its inside reaches the bed INSIDE_M inside the line, so the line rides a little
  up the bank. One ribbon RIBBON_M wide (scripts/features.gd sweeps it) carries all the turns, with "only_course" naming
  this course: the banks are dug for the race, so they stand only while it is ridden and every other run keeps its
  ground.
"""
import json
import math
import sys
import time

import numpy as np
import shapely
from scipy import ndimage
from shapely.geometry import LineString

from config import ROOT
from r40_runs import CLEAR_M, least_cost, resample
from resortkit import Grid
from resorts import Resort, keys

G = 9.81
SPEC = json.loads((ROOT / "pipeline" / "resort_spec.json").read_text())

FLOOR_WINDOW_M = 25         # m: a cell's height over the lowest ground this wide round it
FLOOR_COST = 2.0            # what a metre over that adds to a metre of path
CORRIDOR_M = 30.0           # m either side of OSM's line, and of the drawn tail past its end, the floor is looked for in
AXIS_SMOOTH_M = 8.0         # m, sigma along the axis
RUN_IN_M = 25.0             # m of axis before the first apex and after the last
SWING_M = 7.0               # m an apex swings off the axis at most
SWING_MIN_M = 4.0           # m it swings at least, up the wall if it must, as the race rides the walls
SWING_RISE_M = 3.5          # m the ground may rise above the axis before the swing stops short
STEP_M = 2.0                # m between the course's points (a turn's radius is about 10 m; r40's 4 m would facet it)
BED_STEP_M = 0.5            # m between the ribbon's profile points, as features.py's berms
BED_SMOOTH_M = 5.0          # m, sigma of the bed along the line
BED_OVER_M = 0.15           # m the bed keeps over the ground under the line
LINE_OVER_M = 1.0           # course.gd's LINE_OVER_M: a course's points sit this far over the snow (a copy that
                            # tools/check_copies.py holds to the game's, task I10)
BED_FALL = 0.02             # the least it falls per metre along the line (1.1°; the glide takes about 2° to hold speed)
DESIGN_MS = 8.9             # m/s the banks are cut for: the mean of this 616 m line in the 2025 winner's 69.19 s
BANK_MAX_DEG = 35.0         # the steepest cut bank; real ones run steeper, near vertical (README)
BANK_SMOOTH_M = 2.0         # m, sigma of the bank along the line
INSIDE_M = 1.5              # m inside the line where the bank meets the bed
RIBBON_M = 5.0              # m either side of the line


def smooth(a, sigma_m, step_m):
    return ndimage.gaussian_filter1d(np.asarray(a, float), sigma_m / step_m, axis=0, mode="nearest")


def arc(xy):
    return np.concatenate([[0.0], np.cumsum(np.hypot(*np.diff(xy, axis=0).T))])


def at_arc(xy, s, t):
    return np.column_stack([np.interp(t, s, xy[:, k]) for k in range(xy.shape[1])])


def gully_axis(g, spec, osm_line):
    """The gully's floor from the start to where the ground has fallen vertical_m: (points every STEP_M, drop)."""
    start = osm_line[0]
    z0 = float(g.ground(start[:1], start[1:2])[0])
    low = ndimage.gaussian_filter(g.dem.astype(np.float64), 1.5)
    above = np.maximum(low - ndimage.minimum_filter(low, size=FLOOR_WINDOW_M), 0.0)
    tail = np.asarray(spec["tail_utm"], float)
    corridor = LineString(np.vstack([osm_line, tail])).buffer(CORRIDOR_M)
    path = least_cost(g, lambda rs, cs: 1.0 + FLOOR_COST * above[rs, cs], start, tail[-1], corridor)
    if path is None:
        raise SystemExit("banked slalom: no path down the gully")
    xy = resample(path, STEP_M)
    xy[1:-1] = smooth(xy, AXIS_SMOOTH_M, STEP_M)[1:-1]
    z = g.ground(xy[:, 0], xy[:, 1])
    want = z0 - spec["vertical_m"]
    below = np.nonzero(z <= want)[0]
    if len(below) == 0:
        raise SystemExit(f"banked slalom: the ground only falls {z0 - z.min():.1f} m by the tail's end, "
                         f"not {spec['vertical_m']} m; carry tail_utm further down")
    return resample(LineString(xy[: below[0] + 1]), STEP_M), z0


def normals(xy):
    t = np.gradient(xy, axis=0)
    t /= np.hypot(*t.T)[:, None]
    return np.column_stack([t[:, 1], -t[:, 0]])     # to the right of travel, in (east, north)


def swing_room(g, p, n, side):
    """How far from axis point p toward side (+1 right, -1 left) the ground stays within SWING_RISE_M of p's."""
    z = float(g.ground(p[:1], p[1:2])[0])
    for d in np.arange(0.5, SWING_M + 0.01, 0.5):
        q = p + n * side * d
        if float(g.ground(q[:1], q[1:2])[0]) - z > SWING_RISE_M:
            return max(float(d) - 0.5, SWING_MIN_M)
    return SWING_M


def slalom(g, axis, turns):
    """The line: turns apexes on alternate sides of the axis. -> (line every STEP_M, each apex's arc length along that
    line, the swings, signed + right)."""
    s = arc(axis)
    n = normals(axis)
    apex = np.linspace(RUN_IN_M, s[-1] - RUN_IN_M, turns)
    swings = []
    side = 1.0
    for k, u in enumerate(apex):
        i = int(np.searchsorted(s, u))
        sgn = side if k % 2 == 0 else -side
        swings.append(sgn * swing_room(g, axis[i], n[i], sgn))
    knots = np.concatenate([[0.0], apex, [s[-1]]])
    vals = np.concatenate([[0.0], swings, [0.0]])
    u = np.arange(0.0, s[-1] + 0.25, 0.25)
    k = np.clip(np.searchsorted(knots, u, side="right") - 1, 0, len(knots) - 2)
    f = (u - knots[k]) / (knots[k + 1] - knots[k])
    off = vals[k] + (vals[k + 1] - vals[k]) * (1.0 - np.cos(np.pi * f)) / 2.0
    ax = at_arc(axis, s, u)
    nn = at_arc(n, s, u)
    nn /= np.hypot(*nn.T)[:, None]
    fine = ax + nn * off[:, None]
    along = arc(fine)
    return resample(LineString(fine), STEP_M), np.interp(apex, u, along), swings


def curvature(xy, step):
    """Signed curvature (1/m) of a plan line with even steps, + turning right, smoothed over a 6 m chord as the rider
    sees a turn."""
    head = np.unwrap(np.arctan2(*np.gradient(xy, axis=0).T))    # bearing, + clockwise
    return ndimage.gaussian_filter1d(np.gradient(head, step), 3.0 / step, mode="nearest")


def bed_and_bank(g, line):
    """Along the line every BED_STEP_M: arc length, plan points, the ground, the bed and the bank (deg, + rising to the
    right of travel)."""
    s = arc(line)
    u = np.arange(0.0, s[-1], BED_STEP_M)
    u = np.append(u, s[-1])
    pts = at_arc(line, s, u)
    ground = g.ground(pts[:, 0], pts[:, 1])
    # The bed: over the ground and always falling, so a rise in the ground fills the stretch above it with snow.
    # Smoothing can dip it under a sharp rise, so each pass lifts what's short and makes it fall again.
    high = ground + BED_OVER_M

    def falling(a):
        a = np.maximum(a, high)
        for i in range(len(a) - 2, -1, -1):
            a[i] = max(a[i], a[i + 1] + BED_FALL * BED_STEP_M)
        return a

    bed = smooth(falling(high.copy()), BED_SMOOTH_M, BED_STEP_M)
    for _ in range(4):
        bed = smooth(falling(bed), BED_SMOOTH_M / 2, BED_STEP_M)
    bed = falling(bed)
    # The turns' radii on the 2 m line, up to the fine steps.
    k = np.interp(u, s, curvature(line, STEP_M))
    # A right turn (k > 0) has its outside on the left: the bank rises to the left, so it is negative.
    bank = -np.sign(k) * np.minimum(np.degrees(np.arctan(DESIGN_MS ** 2 * np.abs(k) / G)), BANK_MAX_DEG)
    bank = smooth(bank, BANK_SMOOTH_M, BED_STEP_M)
    return u, pts, ground, bed, bank, k


def rounded(u, y, digits=3):
    return [[round(float(a), 3), round(float(b), digits)] for a, b in zip(u, y)]


def build(r):
    t0 = time.time()
    spec = SPEC[r.key].get("banked_slalom")
    if not spec:
        return
    g = Grid(r)
    report = json.loads((r.out / "runs.json").read_text())
    runs = report["runs"]
    osm = next(d for d in runs if d["name"] == spec["osm_run"])
    osm_line = np.asarray(osm["points_utm"], float)[:, :2]
    axis, z0 = gully_axis(g, spec, osm_line)
    line, apex, swings = slalom(g, axis, spec["turns"])
    u, pts, ground, bed, bank, k = bed_and_bank(g, line)
    y = bed + INSIDE_M * np.tan(np.radians(np.abs(bank)))   # the line rides up the bank from where it meets the bed
    # The course's points: on the ribbon, LINE_OVER_M over the snow as every course's are.
    s_line = arc(line)
    yy = np.interp(s_line, u, y) + LINE_OVER_M
    # A gate at each apex. Between the first and the last, the line must turn once per gate: the axis's own bends could
    # add a turn or take one away.
    gates = [round(float(v), 2) for v in apex]
    half = (gates[1] - gates[0]) / 2.0
    span = (u >= gates[0] - half) & (u <= gates[-1] + half)
    signs = np.sign(k[span])
    edges = np.concatenate([[0], np.nonzero(np.diff(signs))[0] + 1, [len(signs)]])
    lobes = sum(1 for a, b in zip(edges[:-1], edges[1:]) if np.max(np.abs(k[span][a:b])) > 1.0 / 60.0)
    if lobes != spec["turns"]:
        raise SystemExit(f"banked slalom: {lobes} turns on the line between its gates, not {spec['turns']}")
    # Trees on the ribbon go, as trees on a run's line do.
    t = np.load(r.out / "trees.npz")
    tree_xy = np.column_stack([t["e"], t["n"]])
    tree_tree = shapely.STRtree(shapely.points(tree_xy))
    hit = tree_tree.query(LineString(line), predicate="dwithin", distance=max(CLEAR_M, RIBBON_M))
    cleared = set(report["cleared_tree_ids"]) | {int(i) for i in hit}
    drop = float(g.ground(line[:1, 0], line[:1, 1])[0] - g.ground(line[-1:, 0], line[-1:, 1])[0])
    length = float(s_line[-1])
    radii = 1.0 / np.maximum(np.abs(k), 1e-6)
    rec = {"name": spec["name"], "kind": "event", "event": True, "rating": spec["rating"], "osm_ids": [],
           "osm_rating": None, "trail_map_name": None, "trail_map_names": [], "glade": False, "action": "banked slalom",
           "length_m": round(length, 1), "drop_m": round(drop, 1), "gates_m": gates, "trees_cleared": len(hit),
           "points_utm": [[round(float(e), 2), round(float(n), 2), round(float(h), 2)]
                          for (e, n), h in zip(line, yy)]}
    runs[:] = [d for d in runs if d["name"] != spec["name"]] + [rec]
    report["cleared_tree_ids"] = sorted(cleared)
    report["log"] = [d for d in report["log"] if d["name"] != spec["name"]] + \
        [{k_: v for k_, v in rec.items() if k_ != "points_utm"}]
    (r.out / "runs.json").write_text(json.dumps(report))
    feature = {"id": "lbs_banks", "type": "banked slalom", "event": "banked_slalom", "run": spec["name"],
               "only_course": spec["name"], "frame": {"run": spec["name"], "s0": 0.0},
               "across": [-RIBBON_M, RIBBON_M], "profile": rounded(u, y), "bank": rounded(u, bank, 2),
               "design": {"speed_ms": DESIGN_MS, "bank_max_deg": BANK_MAX_DEG, "inside_m": INSIDE_M, "turns": len(gates)}}
    r.game.mkdir(parents=True, exist_ok=True)      # r50_export.py comes later; on a fresh checkout nothing has made it
    (r.game / "features.json").write_text(json.dumps({
        "about": "The Legendary Banked Slalom's banks (pipeline/r41_banked_slalom.py): a ribbon of snow scripts/features.gd "
                 "sweeps over the gully, standing only while its course is ridden.",
        "courses": [], "features": [feature]}))
    figures = {"length_m": round(length, 1), "axis_length_m": round(float(arc(axis)[-1]), 1), "drop_m": round(drop, 1),
               "turns": lobes, "gates_m": gates, "swings_m": [round(float(v), 1) for v in swings],
               "radius_median_m": round(float(np.median(radii[np.abs(k) > 1.0 / 60.0])), 1),
               "radius_min_m": round(float(radii.min()), 1),
               "bank_deg_max": round(float(np.abs(bank).max()), 1),
               "bed_over_ground_m": {"median": round(float(np.median(bed - ground)), 2),
                                     "p95": round(float(np.percentile(bed - ground, 95)), 2),
                                     "max": round(float((bed - ground).max()), 2)},
               "bed_rises_m": round(float(np.max(np.diff(bed), initial=0.0)), 3),
               "fall_deg_mean": round(math.degrees(math.atan2(drop, length)), 1),
               "trees_cleared": len(hit), "start_utm": [round(float(v), 1) for v in line[0]],
               "finish_utm": [round(float(v), 1) for v in line[-1]], "start_z": round(z0, 1),
               "finish_z": round(float(g.ground(line[-1:, 0], line[-1:, 1])[0]), 1)}
    (r.out / "banked_slalom.json").write_text(json.dumps(figures, indent=1))
    print(f"{r.key}: {spec['name']}: {length:.0f} m on {figures['axis_length_m']:.0f} m of gully, {drop:.1f} m down, "
          f"{len(gates)} turns, median radius {figures['radius_median_m']} m, banks to {figures['bank_deg_max']}°, bed "
          f"{figures['bed_over_ground_m']} over the ground, {len(hit)} trees cleared, {time.time() - t0:.1f}s", flush=True)


def main():
    for key in keys(sys.argv[1:]):
        build(Resort(key))


if __name__ == "__main__":
    main()
