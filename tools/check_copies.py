#!/usr/bin/env python3
"""Fail when a number the pipeline copies from the game no longer matches the game's own (task I10).

    python3 -I tools/check_copies.py [root]

The pipeline's line planning (pipeline/51_runs.py for the city, r40_runs.py and r41_banked_slalom.py for the ski areas,
secret_library.py, secret_suzzallo.py and secret_needle.py for the lines through three buildings) lays its lines on a model
of the rider: how far over the snow a course's points sit, the landings the rider rides away from, the first metres the
city's start check reads, the push and the step up its climb costs rest on, and how long an elevator takes to stand the
rider in its car, which the Needle's speed is set from (secrets.gd's LIFT_SETTLE_S). The Salish Steps (market.py) keep
each riser within the floor snap (rider.gd's FLOOR_SNAP), which holds the rider to them; past a taller one it lets go
(task I13). Python doesn't read GDScript, so each file names its copy as the game names it, and this holds every copy
to the game's number: a change on either side fails the gate's tools step (tools/test_tools.sh) until the other
follows. It reads both sides as text, with no Godot and no data. root is the checkout to read (default this one), so a
test can point it at an edited copy.
"""
import ast
import glob
import os
import re
import sys

# (pipeline file, its name for the copy, the game's file or files, the game's name). A game glob of profiles means
# every riding profile (riders/*.tres but the skins), which all push and glide alike.
COPIES = [
    ("pipeline/51_runs.py", "LINE_OVER_M", "game/scripts/course.gd", "LINE_OVER_M"),
    ("pipeline/r40_runs.py", "LINE_OVER_M", "game/scripts/course.gd", "LINE_OVER_M"),
    ("pipeline/r41_banked_slalom.py", "LINE_OVER_M", "game/scripts/course.gd", "LINE_OVER_M"),
    ("pipeline/secret_library.py", "LINE_OVER_M", "game/scripts/course.gd", "LINE_OVER_M"),
    ("pipeline/secret_suzzallo.py", "LINE_OVER_M", "game/scripts/course.gd", "LINE_OVER_M"),
    ("pipeline/secret_needle.py", "LINE_OVER_M", "game/scripts/course.gd", "LINE_OVER_M"),
    ("pipeline/secret_needle.py", "LIFT_SETTLE_S", "game/scripts/secrets.gd", "LIFT_SETTLE_S"),
    ("pipeline/market.py", "FLOOR_SNAP", "game/scripts/rider.gd", "FLOOR_SNAP"),
    ("pipeline/51_runs.py", "EFH_CLEAN", "game/scripts/rider.gd", "EFH_CLEAN"),
    ("pipeline/51_runs.py", "EFH_CRASH", "game/scripts/rider.gd", "EFH_CRASH"),
    ("pipeline/51_runs.py", "CLIMB_V", "game/scripts/rider.gd", "CLIMB_V"),
    ("pipeline/r40_runs.py", "CLIMB_V", "game/scripts/rider.gd", "CLIMB_V"),
    ("pipeline/51_runs.py", "START_M", "game/tools/test_runs.gd", "START_M"),
    ("pipeline/r40_runs.py", "PUSH_MS2", "game/riders/*.tres", "skate"),
    ("pipeline/r40_runs.py", "MU_GLIDE", "game/riders/*.tres", "mu_glide"),
]


def python_numbers(path):
    """The module's top-level names bound to a number literal, as `X = 1.0` or `A, B = 1.0, 2.0`."""
    with open(path, encoding="utf-8") as f:
        tree = ast.parse(f.read(), path)
    out = {}
    for node in tree.body:
        if not isinstance(node, ast.Assign):
            continue
        for target in node.targets:
            pairs = [(target, node.value)]
            if isinstance(target, ast.Tuple) and isinstance(node.value, ast.Tuple):
                pairs = list(zip(target.elts, node.value.elts))
            for t, v in pairs:
                if isinstance(t, ast.Name) and isinstance(v, ast.Constant) and isinstance(v.value, (int, float)):
                    out[t.id] = float(v.value)
    return out


def game_numbers(path):
    """A GDScript file's top-level `const X := 1.0`, or a resource's `x = 1.0`, by name: a bare number only, so that a
    constant turned into an expression (`3.0 + 0.5`) reads as missing rather than as its first literal."""
    with open(path, encoding="utf-8") as f:
        text = f.read()
    pattern = r"(?m)^(\w+) = (-?[0-9.]+(?:e-?[0-9]+)?)$" if path.endswith(".tres") else \
        r"(?m)^const (\w+)\s*(?::\s*\w+\s*)?:?=\s*(-?[0-9.]+(?:e-?[0-9]+)?)\s*(?:#.*)?$"
    return {m.group(1): float(m.group(2)) for m in re.finditer(pattern, text)}


def game_files(root, spec):
    if not spec.endswith(".tres"):
        return [spec]
    paths = sorted(glob.glob(os.path.join(root, spec)))
    return [os.path.relpath(p, root) for p in paths if not os.path.basename(p).endswith("_skins.tres")]


def main():
    root = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), ".."))
    bad = []
    seen = 0
    cache = {}

    def numbers(rel, reader):
        if rel not in cache:
            cache[rel] = reader(os.path.join(root, rel))
        return cache[rel]

    for py, py_name, game_spec, game_name in COPIES:
        mine = numbers(py, python_numbers).get(py_name)
        if mine is None:
            bad.append(f"{py} has no number {py_name}: its copy of {game_name} ({game_spec}) is gone or not a literal")
            continue
        files = game_files(root, game_spec)
        if not files:
            bad.append(f"{game_spec} matches no file, so {py}'s {py_name} can't be checked")
        for gd in files:
            theirs = numbers(gd, game_numbers).get(game_name)
            seen += 1
            if theirs is None:
                bad.append(f"{gd} has no number {game_name} for {py}'s {py_name} to copy (keep it a literal)")
            elif theirs != mine:
                bad.append(f"{py}'s {py_name} is {mine:g} but {gd}'s {game_name} is {theirs:g}: change the one that"
                           f" is behind, and what the pipeline built from it (task I10)")
    for line in bad:
        print("check_copies: " + line)
    if bad:
        print(f"check_copies: {len(bad)} of the pipeline's copies of the game's numbers are off")
        return 1
    print(f"check_copies: the pipeline's {len(COPIES)} copies of the game's numbers match it in {seen} places")
    return 0


if __name__ == "__main__":
    sys.exit(main())
