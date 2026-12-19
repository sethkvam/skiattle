"""Data-free tests for the change gate."""
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
from change_gate import baselines, check_files, check_reviewer, select


class ChangeGate(unittest.TestCase):
    def test_risk(self):
        for path in ("game/riders/new.tres", "game/scripts/autopilot.gd", "pipeline/51_runs.py",
                     "game/tools/test_runs.gd", "pipeline/r40_runs.py"):
            self.assertEqual(select({path, "README.md"}, {}, {}), ("rides", True))
        self.assertEqual(select({"game/scripts/ride_keys.gd"}, {}, {}), ("quick", True))
        self.assertEqual(select({"game/scripts/hud.gd"}, {}, {}), ("quick", False))
        self.assertEqual(select({"docs/design.md"}, {}, {}), (None, False))

    def test_baseline(self):
        old = baselines("baseline_baker=45")
        self.assertEqual(select({"tools/validate.sh"}, old, {"baker": 46}), ("rides", True))
        for new in ({}, {"baker": 44}):
            with self.assertRaises(ValueError):
                select(set(), old, new)
        for text in ("", "baseline_baker=45\nbaseline_baker=5", "baseline_baker=0"):
            with self.assertRaises(ValueError):
                baselines(text)

    def test_reviewer(self):
        queue = "| reviewer | claude-fable-5-2, effort high |"
        agent = "---\nmodel: fable\neffort: high\n---"
        check_reviewer(queue, agent)
        for other in (agent.replace("high", "low"), agent.replace("fable", "opus")):
            with self.assertRaises(ValueError):
                check_reviewer(queue, other)

    def test_index_and_registration(self):
        for path in (".tools", "data/file", "tools/test_new.py", "game/tools/test_new.gd"):
            with self.assertRaises(ValueError):
                check_files([path], "res://tools/test_new.gd.disabled")
        check_files(["game/tools/test_new.gd", "pipeline/data/tools.py"], "run_godot x 1 --script res://tools/test_new.gd")


if __name__ == "__main__":
    unittest.main()
