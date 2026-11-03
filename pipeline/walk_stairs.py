"""The city's stairways as something to walk -> game/stairs.json (a few seconds).

    ../.tools/env/bin/python walk_stairs.py

Task C1: on foot in a free-ride the walker goes up and down OSM's steps at a stair-climbing rate, which
needs each stairway's line and its count of steps at run time. data/out/street_spots.json has them, but
data/ isn't in the game, and spots.scn has no counts. So this writes a small tracked file, like
game/streets.json: every rail and stair set of 56_street_spots.py with a count of steps, less those OSM
puts on a bridge or deck, whose ground is not the stairs, each line simplified in plan to SIMPLIFY_M and
rounded to 10 cm. scripts/walker.gd reads it.
"""
import json
import math
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SPOTS = ROOT / "data" / "out" / "street_spots.json"
OUT = ROOT / "game" / "stairs.json"
SIMPLIFY_M = 0.25


def simplify(pts):
    """Ramer-Douglas-Peucker in plan: the points to keep."""
    keep = {0, len(pts) - 1}
    stack = [(0, len(pts) - 1)]
    while stack:
        a, b = stack.pop()
        ax, az = pts[a]
        dx, dz = pts[b][0] - ax, pts[b][1] - az
        span = math.hypot(dx, dz)
        worst, at = 0.0, None
        for i in range(a + 1, b):
            px, pz = pts[i][0] - ax, pts[i][1] - az
            off = abs(px * dz - pz * dx) / span if span > 1e-6 else math.hypot(px, pz)
            if off > worst:
                worst, at = off, i
        if at is not None and worst > SIMPLIFY_M:
            keep.add(at)
            stack += [(a, at), (at, b)]
    return [pts[i] for i in sorted(keep)]


def main():
    t0 = time.time()
    spots = json.loads(SPOTS.read_text())["spots"]
    stairs = []
    left_out = 0
    for s in spots:
        if s["kind"] not in ("rail", "stairs") or not s.get("steps"):
            continue
        if s.get("on_structure") or not all(math.isfinite(c) for p in s["line"] for c in p):
            left_out += 1
            continue
        line = simplify([(p[0], p[2]) for p in s["line"]])
        stairs.append({"name": s.get("name") or "", "steps": s["steps"],
                       "xz": [round(c, 1) for p in line for c in p]})
    OUT.write_text(json.dumps({
        "about": "The city's stairways for walking them on foot (task C1), from data/out/street_spots.json by "
                 "pipeline/walk_stairs.py: each one's name, count of steps and line in plan, xz being x0, z0, x1, "
                 "z1, ... in metres in the Godot frame (x east, z south).",
        "stairs": stairs}, separators=(",", ":")) + "\n")
    points = sum(len(s["xz"]) // 2 for s in stairs)
    print(f"{len(stairs)} stairways, {left_out} on a structure left out, {points} points, "
          f"{OUT.stat().st_size / 1000.0:.0f} kB in {time.time() - t0:.1f}s")


if __name__ == "__main__":
    main()
