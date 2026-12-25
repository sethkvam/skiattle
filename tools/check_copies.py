#!/usr/bin/env python3
"""Verify that numeric constants copied into the pipeline and the shaders match the game's definitions.

Usage:
    python3 -I tools/check_copies.py [root]

Pipeline scripts cannot import GDScript directly, so shared physics and geometry
constants (such as course elevation offset, landing thresholds, climb pace, floor snap,
and elevator settle time) are copied by name. A shader cannot import it either, so
building.gdshader holds copies of the window grid and finishes in facade_layout.gd (V5).
This script parses both sides as text without launching Godot and exits with status 1
if any copy diverges from the game.
Pass an alternate checkout path as root when testing against modified copies.
"""
import ast
import glob
import os
import re
import sys

FACADE = "game/scripts/facade_layout.gd"

# (the copy's file, its name for the copy, the game's file or files, the game's name). A game glob of profiles means
# every riding profile (riders/*.tres but the skins), which all push and glide alike. A dotted name is a dict's entry.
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
    ("pipeline/57_street_sites.py", "STOP_M", "game/scripts/maps.gd", "STOP_RADIUS"),
    ("pipeline/57_street_sites.py", "DEPTH_M", "game/scripts/street_kits.gd", "DEPTH_M"),
    ("pipeline/r40_runs.py", "PUSH_MS2", "game/riders/*.tres", "skate"),
    ("pipeline/r40_runs.py", "MU_GLIDE", "game/riders/*.tres", "mu_glide"),
    ("pipeline/building_id.py", "CLASS_CODES.landmark", FACADE, "CLASS_LANDMARK"),
    ("pipeline/building_id.py", "CLASS_CODES.blank", FACADE, "CLASS_BLANK"),
    ("pipeline/building_id.py", "CLASS_CODES.house", FACADE, "CLASS_HOUSE"),
    ("pipeline/building_id.py", "CLASS_CODES.midrise", FACADE, "CLASS_MIDRISE"),
    ("pipeline/building_id.py", "CLASS_CODES.curtain", FACADE, "CLASS_CURTAIN"),
    ("pipeline/building_id.py", "CLASS_BITS", FACADE, "CLASS_BITS"),
    ("pipeline/building_id.py", "LOW_BITS", FACADE, "LOW_BITS"),
]
LAST_FLOOR = ["LAST_FLOOR_FROM", "LAST_FLOORS"]
COPIES += [("pipeline/building_id.py", name, FACADE, name) for name in LAST_FLOOR + [
    "ROOF_CLEAR_M", "FLOOR_M", "OPEN_H", "STONE_OPEN_H", "OPEN_MID", "STONE_OVER", "MIX_A", "MIX_B"]]
# The CPU preview draws the plain wall and the curtain wall; the shader draws every finish.
PREVIEW_FACADE = ["WINDOWS_OVER", "CURTAIN_OVER", "FLOOR_M", "CURTAIN_FLOOR_M", "BAY_M", "CURTAIN_BAY_M",
                  "OPEN_W", "CURTAIN_OPEN_W", "OPEN_H", "CURTAIN_OPEN_H", "OPEN_MID"]
SHADER_FACADE = PREVIEW_FACADE + [
    "CLASS_BLANK", "CLASS_HOUSE", "CLASS_MIDRISE", "CLASS_CURTAIN", "CLASS_BITS", "LOW_BITS",
    "FINISH_NEUTRAL", "FINISH_PAINTED", "FINISH_BRICK", "FINISH_STONE", "FINISH_GLASS", "BRICK_BELOW", "STONE_OVER",
    "BRICK_BAY_M", "STONE_BAY_M", "BRICK_OPEN_W", "STONE_OPEN_H", "ARCH_DROP", "ARCH_RED", "MIX_A", "MIX_B"] + LAST_FLOOR
COPIES += [("pipeline/90_preview.py", name, FACADE, name) for name in PREVIEW_FACADE]
COPIES += [("game/shaders/building.gdshader", name, FACADE, name) for name in SHADER_FACADE]


def python_numbers(path):
    """Return top-level numeric literal assignments in a Python file as a name-to-float map.

    A dict of them, such as CLASS_CODES = {"house": 2}, gives CLASS_CODES.house.
    """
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
                if not isinstance(t, ast.Name):
                    continue
                entries = [(t.id, v)]
                if isinstance(v, ast.Dict):
                    entries = [(f"{t.id}.{k.value}", e) for k, e in zip(v.keys, v.values) if isinstance(k, ast.Constant)]
                for name, e in entries:
                    if isinstance(e, ast.Constant) and isinstance(e.value, (int, float)):
                        out[name] = float(e.value)
    return out


def shader_numbers(path):
    """Return the numeric literal constants of a Godot shader, leaving expressions out as game_numbers() does."""
    with open(path, encoding="utf-8") as f:
        text = f.read()
    pattern = r"(?m)^const (?:float|int|uint) (\w+) = (-?[0-9.]+(?:e-?[0-9]+)?)u?;\s*(?://.*)?$"
    return {m.group(1): float(m.group(2)) for m in re.finditer(pattern, text)}


def game_numbers(path):
    """Return top-level numeric literal constants from a GDScript or .tres file.

    Only bare numeric literals are matched. Constants rewritten as expressions are
    treated as missing so derived values cannot silently pass as their first operand.
    """
    with open(path, encoding="utf-8") as f:
        text = f.read()
    pattern = r"(?m)^(\w+) = (-?[0-9.]+(?:e-?[0-9]+)?)$" if path.endswith(".tres") else \
        r"(?m)^const (\w+)\s*(?::\s*\w+\s*)?:?=\s*(-?[0-9.]+(?:e-?[0-9]+)?)\s*(?:#.*)?$"
    return {m.group(1): float(m.group(2)) for m in re.finditer(pattern, text)}


def game_files(root, spec):
    """Resolve a game file path or rider profile glob, excluding skins profiles."""
    if not spec.endswith(".tres"):
        return [spec]
    paths = sorted(glob.glob(os.path.join(root, spec)))
    return [os.path.relpath(p, root).replace(os.sep, "/") for p in paths if not os.path.basename(p).endswith("_skins.tres")]


def main():
    """Compare every configured copy against its game source and report mismatches."""
    root = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), ".."))
    bad = []
    seen = 0
    cache = {}

    def numbers(rel, reader):
        if rel not in cache:
            cache[rel] = reader(os.path.join(root, rel))
        return cache[rel]

    for py, py_name, game_spec, game_name in COPIES:
        mine = numbers(py, shader_numbers if py.endswith(".gdshader") else python_numbers).get(py_name)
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
        print(f"check_copies: {len(bad)} of the copies of the game's numbers are off")
        return 1
    print(f"check_copies: the pipeline's and the shaders' {len(COPIES)} copies of the game's numbers match it in {seen} places")
    return 0


if __name__ == "__main__":
    sys.exit(main())
