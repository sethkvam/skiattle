#!/usr/bin/env python3
"""Compare each ski area's course count on disk against its baseline in validate.sh.

Usage:
    tools/count_courses.py [checkout]

The checkout path defaults to the repository containing this script.
Exits with status 1 if any ski area has fewer courses than its baseline.
Called by tools/link_main_data.sh to catch stale data before running the gate.
"""
import json
import re
import sys
from pathlib import Path


def main(root: Path) -> int:
    """Check every ski area manifest against the baselines in tools/validate.sh."""
    gate = (root / "tools/validate.sh").read_text()
    short = 0
    for key, want in re.findall(r"^baseline_(\w+)=(\d+)$", gate, re.M):
        path = root / f"game/resorts/{key}/manifest.json"
        have = len(json.loads(path.read_text()).get("courses", [])) if path.exists() else 0
        if have < int(want):
            short += 1
            print(f"warning: {key} has {have} courses here, under validate.sh's baseline of {want}, so the gate "
                  f"will fail. Rebuild it: make resort-runs AREAS={key}")
        else:
            print(f"{key}: {have} courses, baseline {want}")
    return 1 if short else 0


if __name__ == "__main__":
    here = Path(__file__).resolve().parent.parent
    sys.exit(main(Path(sys.argv[1]) if len(sys.argv) > 1 else here))
