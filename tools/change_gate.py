#!/usr/bin/env python3
"""Check repository invariants and select the minimum gate for a diff."""
import argparse
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
RIDES = {
    "game/scripts/rider.gd", "game/scripts/rider_profile.gd", "game/scripts/autopilot.gd",
    "game/tools/test_runs.gd", "pipeline/51_runs.py", "pipeline/r20_lidar.py",
    "pipeline/r30_trees.py", "pipeline/r40_runs.py", "pipeline/r50_export.py",
}
REVIEW = {f"game/scripts/{name}.gd" for name in (
    "ride", "ride_mode", "biathlon_ride", "survival_ride", "race_ride", "judged_ride",
    "freeride_ride", "free_ride_mode", "timed_ride", "net_ride", "ride_keys", "ride_pause", "ride_setup",
)}


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT).decode("utf-8", "surrogateescape")


def baselines(script):
    rows = re.findall(r"^baseline_(\w+)=([1-9][0-9]*)$", script, re.M)
    counts = {area: int(value) for area, value in rows}
    if not rows or len(counts) != len(re.findall(r"^[ \t]*baseline_\w+=", script, re.M)):
        raise ValueError("missing, duplicate or invalid resort baseline in tools/validate.sh")
    return counts


def select(paths, before, after):
    for area, count in before.items():
        if after.get(area, 0) < count:
            raise ValueError(f"{area} baseline must stay at least {count}")
    rides = before != after or bool(paths & RIDES) or any(
        Path(p).match("game/riders/*.tres") for p in paths)
    if rides:
        return "rides", True
    if all(p.endswith(".md") or p.startswith(("docs/", "tasks/")) for p in paths):
        return None, False
    return "quick", bool(paths & REVIEW)


# A step and the steps that consume its saved files must share one validate.sh run.
FAMILIES = {"career", "progression", "secrets", "survival", "sound", "snow_contact",
            "resort_winter", "tree_collision"}
RELATED = {
    "maps": {"bus"}, "sound_synth": {"sound"}, "settings_screen": {"settings", "sound"},
    "snow_surface": {"snow"}, "facade_layout": {"facades"}, "street_kits": {"street_detail"},
    "map_overlay": {"map_labels"}, "sun": {"settings"}, "goals": {"career", "progression"},
}


def focused_steps(paths, target):
    """Add tests edited directly, named for a script, or loading it explicitly."""
    names = set()
    resources = {"res://" + path[5:] for path in paths if path.startswith("game/")}
    for path in paths:
        if path.startswith("game/scripts/") and path.endswith(".gd"):
            name = Path(path).stem
            names.add(name)
            names.update(RELATED.get(name, ()))
    if "tools/ride_order.sh" in paths:
        names.add("ride_order")
    if "tools/tree_probe.py" in paths:
        names.add("tree_collision")
    if "game/tools/capture.gd" in paths:
        names.add("capture_riders")
    if resources:
        for test in (ROOT / "game/tools").glob("test_*.gd"):
            refs = set(re.findall(r"""["'](res://[^"'\n]+)["']""", test.read_text(encoding="utf-8")))
            if resources & refs or "res://tools/" + test.name in resources:
                names.add(test.stem[5:])

    def listed(*mode):
        return subprocess.check_output(["sh", "tools/validate.sh", "--list", *mode],
                                       cwd=ROOT, text=True).splitlines()

    covered = set(listed("quick"))
    if target == "rides":
        covered.update({"start_check", "ride_order"})
    return [step for step in listed() if step not in covered and
            (step in names or any(step.startswith(n + "_") for n in names & FAMILIES))]


def check_files(paths, runners):
    for path in paths:
        if path.partition("/")[0] in {".tools", "data"}:
            raise ValueError(f"local data in Git index: {path}")
        if re.fullmatch(r"(game/tools/test_.*\.gd|(?:tools|pipeline)/test_.*\.(py|sh))", path):
            target = path.replace("game/", "res://", 1)
            if not re.search(re.escape(target) + r"(?![\w.])", runners):
                raise ValueError(f"{path} has no gate invocation")


def check_reviewer(queue, agent):
    row = re.search(r"^\| reviewer \| (?:claude-)?([\w]+)[^,]*, effort (\w+)", queue, re.M)
    header = agent.split("---", 2)[1] if agent.startswith("---\n") else ""
    fields = dict(re.findall(r"^(model|effort): (\S+)$", header, re.M))
    if not row or row.groups() != (fields.get("model"), fields.get("effort")):
        raise ValueError("ride reviewer model family or effort differs from tasks/queue.md")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base", help="compare from the merge base with this ref")
    parser.add_argument("--run", action="store_true", help="run the selected Make target")
    args = parser.parse_args()
    refs = git("for-each-ref", "--format=%(refname)", "refs/heads/main", "refs/remotes/origin/main").splitlines()
    ref = args.base or ("origin/main" if "refs/remotes/origin/main" in refs else "main" if refs else None)
    if not ref:
        parser.error("no main ref; specify --base")
    base = git("merge-base", ref, "HEAD").strip()
    check_reviewer((ROOT / "tasks/queue.md").read_text(encoding="utf-8"),
                   (ROOT / ".claude/agents/ride-reviewer.md").read_text(encoding="utf-8"))
    gate = (ROOT / "tools/validate.sh").read_text(encoding="utf-8")
    scripts = gate + "\n" + (ROOT / "tools/test_tools.sh").read_text(encoding="utf-8")
    tracked = set(git("ls-files", "-z").split("\0")) - {""}
    untracked = set(git("ls-files", "-z", "--others", "--exclude-standard").split("\0")) - {""}
    check_files(tracked | untracked, "\n".join(
        line for line in scripts.splitlines() if not line.lstrip().startswith("#")))
    changed = set(git("diff", "--no-renames", "--name-only", "-z", base).split("\0")) - {""}
    paths = changed | untracked
    target, review = select(paths, baselines(git("show", base + ":tools/validate.sh")), baselines(gate))
    if not target:
        print(f"gate against {ref}: no code changes")
        return 0
    commands = [["make", target]]
    extra = focused_steps(paths, target)
    if extra:
        commands.append(["sh", "tools/validate.sh", "--only", ",".join(extra)])
    print(f"gate against {ref}: " + " && ".join(" ".join(cmd) for cmd in commands)
          + (" + ride review" if review else ""), flush=True)
    if args.run:
        for command in commands:
            rc = subprocess.call(command, cwd=ROOT)
            if rc:
                return rc
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except ValueError as error:
        sys.exit(str(error))
