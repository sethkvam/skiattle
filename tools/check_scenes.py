#!/usr/bin/env python3
"""Verify that built scenes match their input files and ski-area course baselines.

Usage:
    python3 tools/check_scenes.py

The scene builders (game/tools/build_scene.gd and build_resort_scene.gd) record a
built_from metadata block on each scene root containing the SHA-256 hash of every
tracked input file. This script re-hashes those files and checks manifest course counts
against the baselines in tools/validate.sh. It compares content hashes rather than
timestamps because clones and git checkouts reset file modification times.

Exits with status 0 when all scenes are up to date, or prints the single command needed
to rebuild out-of-date targets and exits with status 1.

It also checks that Godot has imported every asset with a .import file. A merge that adds a
texture leaves the main checkout's import cache behind, and every worktree clones that cache.
"""
import hashlib
import json
import os
import re
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# What each builder reads. The stamp may name more; a stamp that names less is out of date.
SHARED = ["game/tools/built_from.gd", "game/scripts/features.gd", "game/scripts/course.gd"]
CITY_INPUTS = ["game/manifest.json", "game/features.json", "data/out/street_spots.json",
               "game/tools/build_scene.gd", "game/scripts/spots.gd"] + SHARED
RESORT_INPUTS = ["game/resorts/{key}/manifest.json", "game/resorts/{key}/features.json",
                 "game/tools/build_resort_scene.gd"] + SHARED


def read_text(rel):
    """Return the UTF-8 contents of a repository-relative path, or None if missing."""
    try:
        with open(os.path.join(ROOT, rel), encoding="utf-8") as f:
            return f.read()
    except FileNotFoundError:
        return None


def sha256(rel):
    """Return the hex SHA-256 digest of a repository-relative path, or 'missing'."""
    try:
        with open(os.path.join(ROOT, rel), "rb") as f:
            return hashlib.sha256(f.read()).hexdigest()
    except FileNotFoundError:
        return "missing"


def stamp_of(scene_text):
    """Parse and return the root node's built_from metadata dictionary, or None."""
    start = scene_text.find("[node ")
    end = scene_text.find("\n[node ", start + 1)
    key = "metadata/built_from = "
    at = scene_text.find(key, start, end if end != -1 else len(scene_text))
    if start == -1 or at == -1:
        return None
    try:
        stamp, _ = json.JSONDecoder().raw_decode(scene_text, at + len(key))
    except ValueError:
        return None
    return stamp if isinstance(stamp, dict) and isinstance(stamp.get("inputs"), dict) else None


def areas_arg(keys):
    """Format one or more resort keys as a Make AREAS=... argument."""
    return "AREAS=" + (keys[0] if len(keys) == 1 else '"%s"' % " ".join(keys))


class Check:
    """Accumulates scene freshness diagnostics and builds a single recovery command."""

    def __init__(self):
        self.lines = []
        self.no_data = False
        self.no_stamp = False
        self.city_stale = False
        self.stale_areas = []
        self.behind_areas = []
        self.summary = []
        self.unimported = False

    def scene(self, label, scene, manifest, inputs, target, area=None, baseline=None):
        """Validate one scene's manifest count, built_from hashes, and course node count."""
        def stale():
            if area:
                if area not in self.stale_areas:
                    self.stale_areas.append(area)
            else:
                self.city_stale = True

        text = read_text(manifest)
        if text is None:
            self.lines.append(f"{manifest} is missing, so this checkout has no data for {label}")
            self.no_data = True
            return
        data = json.loads(text)
        runs = len(data["courses"])
        if not area:  # the city's event courses come from features.json (tools/build_scene.gd)
            runs += len(json.loads(read_text("game/features.json") or "{}").get("courses", []))

        self.summary.append(f"{label} {runs}" + (f"/{baseline}" if baseline is not None else ""))
        if baseline is not None and runs < baseline:  # its fix rebuilds the scene too, so stop here
            self.lines.append(f"{manifest} has {runs} runs, under the gate's baseline of {baseline}: this "
                              f"checkout's {label} data is older than the PR that raised it, so leave the "
                              f"baseline and rebuild with make resort-runs {areas_arg([area])} (make resorts {areas_arg([area])} "
                              "if that PR also changed r20_lidar.py, r30_trees.py or r45_backdrop.py)")
            self.behind_areas.append(area)
            return

        scene_text = read_text(scene)
        stamp = stamp_of(scene_text) if scene_text is not None else None
        if stamp is None:
            why = "is missing" if scene_text is None else "has no built_from stamp"
            self.lines.append(f"{scene} {why}, so nothing says what it was built from: rebuild with make build")
            self.no_stamp = True
            return
        moved = [p for p in sorted(set(inputs) | set(stamp["inputs"])) if stamp["inputs"].get(p) != sha256(p)]
        if moved:
            self.lines.append(f"{scene}, built {stamp.get('date', 'at an unknown date')}, doesn't match "
                              f"{', '.join(moved)}: rebuild with make {target}")
            stale()
        children = scene_text.count('parent="Courses"')
        if children != runs:
            self.lines.append(f"{scene} has {children} runs under Courses, and its data has {runs}: "
                              f"rebuild with make {target}")
            stale()

    def imports(self):
        """Name the assets whose imported files Godot's cache lacks; a ride that loads one logs an error and fails."""
        game = os.path.join(ROOT, "game")
        if not os.path.isdir(os.path.join(game, ".godot/imported")):
            return  # never imported: make build, which the scene checks name, imports first
        missing = []
        for folder, dirs, files in os.walk(game):
            dirs[:] = [d for d in dirs if d != ".godot"]
            for name in files:
                if not name.endswith(".import"):
                    continue
                rel = os.path.relpath(os.path.join(folder, name), ROOT)
                dest = re.search(r"^dest_files=\[(.*)\]$", read_text(rel), re.M)
                made = re.findall(r'"res://([^"]+)"', dest.group(1)) if dest else []
                if not all(os.path.exists(os.path.join(game, p)) for p in made):
                    missing.append(rel.removesuffix(".import").replace(os.sep, "/"))
        if missing:
            more = f" and {len(missing) - 1} more" if len(missing) > 1 else ""
            self.lines.append(f"{min(missing)}{more} not imported by Godot: rebuild with make import")
            self.unimported = True

    def command(self):
        """Return a single shell command that fixes all reported issues, cheapest first."""
        if self.no_data:
            return "tools/link_main_data.sh" if os.path.isfile(os.path.join(ROOT, ".git")) else "make rebuild"
        parts = []
        if self.unimported and not self.behind_areas and not self.no_stamp:  # those two import first themselves
            parts.append("make import")
        if self.behind_areas:
            parts.append("make resort-runs " + areas_arg(self.behind_areas))
        if self.no_stamp:
            parts.append("make build")
        else:
            targets = ["city-scene"] if self.city_stale else []
            if self.stale_areas:
                targets += ["resort-scenes", areas_arg(self.stale_areas)]
            if targets:
                parts.append("make " + " ".join(targets))
        return " && ".join(parts)


def main():
    """Check Seattle and all configured ski-area scenes and report status."""
    t0 = time.perf_counter()
    baselines = re.findall(r"^baseline_(\w+)=(\d+)$", read_text("tools/validate.sh") or "", re.M)
    if not baselines:
        print("scenes: found no baseline_<area>= line in tools/validate.sh", file=sys.stderr)
        return 1
    check = Check()
    check.scene("Seattle", "game/seattle.tscn", "game/manifest.json", CITY_INPUTS, "city-scene")
    for key, baseline in baselines:
        check.scene(key, f"game/resorts/{key}/{key}.tscn", f"game/resorts/{key}/manifest.json",
                    [p.format(key=key) for p in RESORT_INPUTS], f"resort-scenes AREAS={key}", key, int(baseline))
    check.imports()
    secs = time.perf_counter() - t0
    if not check.lines:
        print(f"scenes: ok, each built from the files beside it ({', '.join(check.summary)} runs) in {secs:.2f} s")
        return 0
    for line in check.lines:
        print(f"scenes: {line}", file=sys.stderr)
    print(f"scenes: fix it with this one command, from this checkout: {check.command()}", file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main())
