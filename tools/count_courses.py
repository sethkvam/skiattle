#!/usr/bin/env python3
"""Each ski area's courses on disk against its baseline in tools/validate.sh.

  tools/count_courses.py [checkout]    default: the checkout this script is in

The gate rides an area last, so a checkout whose data lags a baseline (main's Baker did, K3, S7 and
Z1) only fails after a quarter of an hour. tools/link_main_data.sh runs this. Exit 1 when an area is
under its baseline. It counts files and reads no scene; tools/check_scenes.py, task G2, is the gate's
own check of a scene against its data.
"""
import json
import re
import sys
from pathlib import Path


def main(root):
    gate = (root / "tools/validate.sh").read_text()
    short = 0
    for key, want in re.findall(r"^baseline_(\w+)=(\d+)$", gate, re.M):
        path = root / f"game/resorts/{key}/manifest.json"
        have = len(json.loads(path.read_text()).get("courses", [])) if path.exists() else 0
        if have < int(want):
            short += 1
            print(f"warning: {key} has {have} courses here, under validate.sh's baseline of {want}, so the gate "
                  f"will fail. Rebuild it: make resorts AREAS={key} FROM=r48")
        else:
            print(f"{key}: {have} courses, baseline {want}")
    return 1 if short else 0


if __name__ == "__main__":
    here = Path(__file__).resolve().parent.parent
    sys.exit(main(Path(sys.argv[1]) if len(sys.argv) > 1 else here))
