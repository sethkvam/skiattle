#!/usr/bin/env python3
"""Fixture tests for tools/v3_compare.py (task V9). No GPU, no Godot, no map data.

Saved-pass tests build pass folders of synthetic logs. End-to-end tests run the real command line against a stub
Godot (a Python script, launched directly on POSIX and through a .cmd on Windows) that prints what
game/v3/descent.gd prints and saves frames, so the run path, the timeout and the no-overwrite guard are exercised
too. Run on macOS and on Windows: python3 -I tools/test_v3_compare.py
"""
import contextlib
import importlib.util
import io
import json
import os
import shutil
import stat
import sys
import tempfile
import subprocess
import time
import unittest
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("v3_compare", os.path.join(HERE, "v3_compare.py"))
vc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(vc)

GAME_FRAMES = vc.VIDEO_FRAMES
FRAMES = vc.VIDEO_FRAMES = 24  # short stand-in recordings: 1,800 files each took most of this suite's time

LENGTH = {"james": 1234.5, "interlaken": 987.25}
ADAPTER = "Apple M3 Pro"


def timing_log(route="james", stage=0, drop_segments=0, drop_tick=None, final=True, extra="", length=None,
               median=8.4, shift_m=0.0, tick_offset=0, adapter=ADAPTER):
    """The lines a timing run of game/v3/descent.gd prints, in its order."""
    lines = ["Godot Engine v4.7.2.stable.official", f"V3 load_ms=4200 length={length or LENGTH[route]} adapter={adapter}"]
    if route == "interlaken":
        lines += [f"edge {i} m={i * 9} kmh=30 L=20 R=18 B=2 down=0" for i in range(1, 4)]
    for i, tick in enumerate(vc.TICKS, 1):
        if tick != drop_tick:
            x = 100.0 + tick * 0.05 + shift_m
            lines.append(f"V3 tick={tick + tick_offset} s={tick / 6.0:.3f} pos=({x}, 12.5, -300)")
        if i <= vc.SEGMENTS - drop_segments:
            lines.append(f"segment median_ms={median} p95_ms={median + 2.0 + i / 10}")
    if final:
        lines.append(f"V3 median_ms={median} p95_ms={median + 3} static_bytes=212000000 video_bytes=1900000000")
    return "\n".join(lines) + "\n" + extra


def video_log(route="james", stage=0, **kw):
    kw.pop("final", None)
    text = timing_log(route, stage, final=False, **kw)
    return "\n".join(l for l in text.splitlines() if not l.startswith("segment ")) + "\n"


def jpeg_bytes(width=1920, height=1080):
    """The head of a baseline JPEG: SOI, a JFIF APP0, a quantisation table (so the parser must skip segments), SOF0, EOI."""
    app0 = b"\xff\xe0\x00\x10JFIF\x00\x01\x01\x00\x00\x01\x00\x01\x00\x00"
    dqt = b"\xff\xdb\x00\x43\x00" + bytes(64)
    sof = b"\xff\xc0\x00\x11\x08" + height.to_bytes(2, "big") + width.to_bytes(2, "big") + b"\x03\x01\x22\x00\x02\x11\x01\x03\x11\x01"
    return b"\xff\xd8" + app0 + dqt + sof + b"\xff\xd9"


class Frames:
    """One folder of FRAMES jpgs. A whole recording links to it (or, where symlinks need a privilege Windows without
    Developer Mode lacks, copies it); a short one is hard-linked, file by file."""
    root = None

    @classmethod
    def build(cls):
        cls.root = tempfile.mkdtemp(prefix="v3_frames_")
        for i in range(vc.VIDEO_FRAMES):
            with open(os.path.join(cls.root, f"{i:04d}.jpg"), "wb") as f:
                f.write(jpeg_bytes())

    @classmethod
    def copy_to(cls, dest, count=vc.VIDEO_FRAMES):
        if count == vc.VIDEO_FRAMES:  # a whole recording is a link to the one template folder
            os.makedirs(os.path.dirname(dest), exist_ok=True)
            try:
                os.symlink(cls.root, dest)
                return
            except OSError:  # Windows without Developer Mode, or a file system with no symlinks: link or copy each file
                pass
        os.makedirs(dest, exist_ok=True)
        for i in range(count):
            name = f"{i:04d}.jpg"
            try:
                os.link(os.path.join(cls.root, name), os.path.join(dest, name))
            except OSError:
                shutil.copy2(os.path.join(cls.root, name), os.path.join(dest, name))


def drop_frames(path):
    """Remove a recording's frames folder, whether it is a link or a copy."""
    if os.path.islink(path):
        os.unlink(path)
    else:
        shutil.rmtree(path)


def own_frames(pass_dir, kind, key):
    """Swap a recording's link to the template for a real folder, so a test can change its files."""
    dest = os.path.join(pass_dir, kind, key)
    drop_frames(dest)
    Frames.copy_to(dest, vc.VIDEO_FRAMES - 1)
    shutil.copy2(os.path.join(Frames.root, f"{vc.VIDEO_FRAMES - 1:04d}.jpg"), os.path.join(dest, f"{vc.VIDEO_FRAMES - 1:04d}.jpg"))
    return dest


def replace_frame(path, name, data):
    """Give one frame new bytes without touching the template's inode (a hard link would share it)."""
    target = os.path.join(path, name)
    os.remove(target)
    with open(target, "wb") as f:
        f.write(data)


def read_json(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def make_pass(base, name="a", routes=("james", "interlaken"), stages=(0, 5), kinds=("timing", "video"), production=False,
              preset="high", light="dusk", median=8.4, overrides=None, shift_m=0.0, frames=None, statuses=None, adapter=ADAPTER,
              resolution="1920x1080", window=None, shifts=None):
    """Write a pass folder as `v3_compare.py run` would. overrides: {(kind, key): log text}; frames: {key: count}."""
    root = os.path.join(base, name)
    meta = {"schema": 1, "commit": "abc1234def", "dirty": False, "preset": preset, "light": light, "resolution": resolution, "window": window,
            "production": production, "godot": "godot", "godot_version": "4.7.2.stable", "platform": "test",
            "routes": list(routes), "stages": list(stages), "kinds": list(kinds), "fixed_fps": 30}
    write(os.path.join(root, "pass.json"), json.dumps(meta))
    overrides = overrides or {}
    for kind in kinds:
        for route in routes:
            for stage in stages:
                key = vc.run_key(route, stage)
                make = timing_log if kind == "timing" else video_log
                shift = (shifts or {}).get((kind, key), shift_m)
                text = overrides.get((kind, key)) or make(route, stage, median=median + stage * 0.1, shift_m=shift, adapter=adapter)
                write(os.path.join(root, kind, f"{key}.log"), text)
                status = {"exit_code": 0, "timed_out": False, "wall_s": 70.0}
                if kind == "video":  # what the run saved after it verified its recording
                    w, h = vc.parse_resolution(resolution)
                    status.update(frame_count=vc.VIDEO_FRAMES, frame_size=[w, h])
                write(os.path.join(root, kind, f"{key}.run.json"), json.dumps((statuses or {}).get((kind, key), status)))
                if kind == "video":
                    Frames.copy_to(os.path.join(root, kind, key), (frames or {}).get(key, vc.VIDEO_FRAMES))
    return root


def cli(*argv, env=None):
    """Run v3_compare's main() and return (exit code, stdout, stderr)."""
    out, err = io.StringIO(), io.StringIO()
    saved = dict(os.environ)
    os.environ.update(env or {})
    try:
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            try:
                code = vc.main(list(argv))
            except SystemExit as e:  # argparse
                code = e.code
    finally:
        os.environ.clear()
        os.environ.update(saved)
    return code, out.getvalue(), err.getvalue()


class SavedPass(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        Frames.build()

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(Frames.root)

    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="v3_test_")
        self.addCleanup(shutil.rmtree, self.tmp)

    def failure(self, p, kind, key):
        entry = vc.load_pass(p)["runs"][(kind, key)]
        self.assertIn("error", entry, f"{kind}/{key} should have failed")
        return entry["error"]

    def test_a_whole_recording_is_as_long_as_the_game_makes_it(self):
        with open(os.path.join(HERE, "..", "game", "v3", "descent.gd"), encoding="utf-8") as f:
            self.assertIn(f"const VIDEO_FRAMES := {GAME_FRAMES}\n", f.read())

    # a passing pair

    def test_fixture_pair_passes_and_reports_both(self):
        a = make_pass(self.tmp, "a", median=8.4)
        b = make_pass(self.tmp, "b", median=9.0)
        code, out, err = cli("compare", a, b)
        self.assertEqual(code, 0, err)
        self.assertIn("## timing james-s5", out)
        self.assertIn("median ms 8.400 -> 9.000, +0.600", out)
        self.assertIn("route drift (separate from the frame times): none past the limit", out)
        self.assertEqual(err, "")

    def test_report_summarises_every_figure(self):
        p = make_pass(self.tmp)
        code, out, err = cli("report", p)
        self.assertEqual(code, 0, err)
        for text in ("commit `abc1234def`", f"adapter: {ADAPTER}", "preset high, light dusk, 1920x1080", "| james-s0 | 4200 | 8.400 |",
                     "212.0 | 1900.0 |", f"| james-s0 | {FRAMES} |", "worst 10 s p95", "James Street", "Interlaken ravine",
                     "3600", "timed against recorded", "Capture paths"):
            self.assertIn(text, out)
        run = vc.load_pass(p)["runs"][("timing", "james-s0")]["ok"]
        self.assertEqual([t["tick"] for t in run["ticks"]], vc.TICKS)
        self.assertAlmostEqual(run["worst_segment_p95_ms"], 8.4 + 2.0 + 0.6)  # the sixth segment is the slowest

    def test_stage_five_against_stage_zero_keeps_drift_apart_from_speed(self):
        p = make_pass(self.tmp, median=8.0)
        text = vc.render_pass(vc.load_pass(p), vc.DRIFT_M)
        self.assertIn("james-s5 against james-s0 (timing)", text)
        self.assertIn("median ms 8.000 -> 8.500, +0.500", text)
        self.assertIn("route drift (kept apart from the frame times): none past the limit: at most 0.00 m in position", text)

    # runs that must fail, each with its reason

    def test_mismatched_route_length(self):
        p = make_pass(self.tmp, overrides={("timing", "james-s5"): timing_log("james", 5, length=1500.0)})
        self.assertIn("route mismatch: james is 1500.00 m here but 1234.50 m in timing/james-s0", self.failure(p, "timing", "james-s5"))

    def test_mismatched_route_carve_log_under_james(self):
        p = make_pass(self.tmp, overrides={("timing", "james-s0"): timing_log("interlaken", 0, length=LENGTH["james"])})
        self.assertIn("route mismatch: expected James Street", self.failure(p, "timing", "james-s0"))

    def test_mismatched_route_missing_carve_samples(self):
        p = make_pass(self.tmp, overrides={("timing", "interlaken-s0"): timing_log("james", 0, length=LENGTH["interlaken"])})
        self.assertIn("route mismatch: expected Interlaken", self.failure(p, "timing", "interlaken-s0"))

    def test_comparing_passes_of_different_routes_fails(self):
        a = make_pass(self.tmp, "a", routes=("james",), stages=(0,), kinds=("timing",))
        b = make_pass(self.tmp, "b", routes=("james",), stages=(0,), kinds=("timing",),
                      overrides={("timing", "james-s0"): timing_log("james", 0, length=2000.0)})
        with self.assertRaisesRegex(vc.CompareError, "route mismatch: course length 1234.50 m against 2000.00 m"):
            vc.compare_passes(vc.load_pass(a), vc.load_pass(b))

    def test_missing_segment(self):
        p = make_pass(self.tmp, overrides={("timing", "james-s0"): timing_log(drop_segments=1)})
        self.assertIn("missing segment 6 of 6", self.failure(p, "timing", "james-s0"))

    def test_missing_checkpoint(self):
        for kind, make in (("timing", timing_log), ("video", video_log)):
            p = make_pass(self.tmp, f"p_{kind}", overrides={(kind, "james-s0"): make(drop_tick=1800)})
            self.assertIn("missing checkpoint tick=1800", self.failure(p, kind, "james-s0"))

    def test_checkpoint_within_one_tick_is_the_same_checkpoint(self):
        p = make_pass(self.tmp, overrides={("timing", "james-s0"): timing_log(tick_offset=1)})
        self.assertIn("ok", vc.load_pass(p)["runs"][("timing", "james-s0")])
        far = make_pass(self.tmp, "far", overrides={("timing", "james-s0"): timing_log(tick_offset=5)})
        self.assertIn("missing checkpoint tick=600", self.failure(far, "timing", "james-s0"))

    def test_script_errors(self):
        for marker in ("SCRIPT ERROR: Parse Error: x", "Parse Error: Identifier not declared", "Compile Error: bad", "Failed to load script res://v3/descent.gd"):
            p = make_pass(self.tmp, f"e{abs(hash(marker))}", overrides={("timing", "james-s0"): timing_log(extra=marker + "\n")})
            self.assertIn("Godot script error", self.failure(p, "timing", "james-s0"))
        own = make_pass(self.tmp, "own", overrides={("timing", "james-s0"): timing_log(extra="ERROR: Missing course: First Hill to Smith Tower\n")})
        self.assertIn("descent.gd failed: ERROR: Missing course", self.failure(own, "timing", "james-s0"))

    def test_timeout_and_nonzero_exit(self):
        p = make_pass(self.tmp, "t", statuses={("timing", "james-s0"): {"exit_code": -9, "timed_out": True, "timeout_s": 300}})
        self.assertEqual(self.failure(p, "timing", "james-s0"), "timed out after 300 s")
        q = make_pass(self.tmp, "x", statuses={("video", "james-s5"): {"exit_code": 3, "timed_out": False}})
        self.assertEqual(self.failure(q, "video", "james-s5"), "Godot exited with code 3")

    def test_truncated_recording(self):
        p = make_pass(self.tmp, frames={"james-s0": FRAMES - 1})  # its .run.json still claims a whole one
        self.assertIn(f"truncated recording: {FRAMES - 1} of {FRAMES} frames", self.failure(p, "video", "james-s0"))
        godot_said = make_pass(self.tmp, "g", overrides={("video", "james-s0"): video_log(extra="ERROR: Recorded 9 of 1800 frames\n")})
        self.assertIn("truncated recording: Godot saved 9 of 1,800 frames", self.failure(godot_said, "video", "james-s0"))
        os.remove(os.path.join(own_frames(p, "video", "james-s5"), "0012.jpg"))  # a gap, count still short
        self.assertIn("truncated recording", self.failure(p, "video", "james-s5"))

    def test_extra_old_frames_fail(self):
        p = make_pass(self.tmp)
        write(os.path.join(own_frames(p, "video", "james-s0"), f"{FRAMES:04d}.jpg"), "x")
        self.assertIn(f"{FRAMES + 1} frames", self.failure(p, "video", "james-s0"))

    def test_empty_timing_samples(self):
        p = make_pass(self.tmp, overrides={("timing", "james-s0"): timing_log(final=False, extra="ERROR: No frame times after the first three seconds\n")})
        self.assertIn("No frame times", self.failure(p, "timing", "james-s0"))
        q = make_pass(self.tmp, "q", overrides={("timing", "james-s0"): timing_log(final=False)})
        self.assertIn("empty timing samples", self.failure(q, "timing", "james-s0"))

    def test_a_failed_run_stops_a_comparison_and_fails_the_report(self):
        a = make_pass(self.tmp, "a")
        b = make_pass(self.tmp, "b", frames={"interlaken-s5": 10})
        code, out, err = cli("compare", a, b)
        self.assertEqual(code, 1)
        self.assertIn("pass B", err)
        self.assertIn(f"video/interlaken-s5: truncated recording: 10 of {FRAMES}", err)
        code, out, err = cli("report", b)
        self.assertEqual(code, 1)
        self.assertIn("FAILED runs", out)

    def test_missing_log_is_a_missing_run(self):
        p = make_pass(self.tmp)
        os.remove(os.path.join(p, "timing", "james-s5.log"))
        self.assertIn("missing run", self.failure(p, "timing", "james-s5"))

    def test_not_a_pass_directory(self):
        code, _, err = cli("report", self.tmp)
        self.assertEqual(code, 1)
        self.assertIn("not a pass directory", err)

    def test_script_error_comes_before_the_timeout(self):
        log = timing_log(final=False, extra="SCRIPT ERROR: Parse Error: Identifier not found\n")
        p = make_pass(self.tmp, overrides={("timing", "james-s0"): log},
                      statuses={("timing", "james-s0"): {"exit_code": -9, "timed_out": True, "timeout_s": 300}})
        err = self.failure(p, "timing", "james-s0")
        self.assertIn("Godot script error: SCRIPT ERROR: Parse Error", err)
        self.assertIn("(killed after 300 s)", err)
        self.assertNotIn("timed out", err)

    def test_non_finite_checkpoint_is_not_a_missing_one(self):
        bad = timing_log().replace("s=100.000 pos=(130.0, 12.5, -300)", "s=nan pos=(130.0, 12.5, -300)")
        self.assertNotEqual(bad, timing_log())
        for text in (bad, timing_log().replace("pos=(220.0, 12.5, -300)", "pos=(inf, -nan, -300)")):
            p = make_pass(self.tmp, f"nf{abs(hash(text))}", overrides={("timing", "james-s0"): text})
            err = self.failure(p, "timing", "james-s0")
            self.assertIn("non-finite checkpoint tick=", err)
            self.assertNotIn("missing checkpoint", err)

    def test_frame_size_comes_from_the_jpeg_and_must_match_the_request(self):
        self.assertEqual(vc.jpeg_size(os.path.join(Frames.root, "0000.jpg")), (1920, 1080))
        p = make_pass(self.tmp)
        run = vc.load_pass(p)["runs"][("video", "james-s0")]["ok"]
        self.assertEqual(run["frame_size"], [1920, 1080])
        self.assertEqual(run["frames_source"], "frames")
        dest = own_frames(p, "video", "james-s5")
        replace_frame(dest, "0000.jpg", jpeg_bytes(1920, 1032))  # a windowed run clamped to the usable screen
        err = self.failure(p, "video", "james-s5")
        self.assertIn("frame size mismatch: the frames are 1920x1032 but 1920x1080 was requested", err)
        self.assertIn("SKIATTLE_WINDOW=fullscreen", err)
        replace_frame(dest, "0000.jpg", b"not a jpeg")
        self.assertIn("not a JPEG", self.failure(p, "video", "james-s5"))
        replace_frame(dest, "0000.jpg", jpeg_bytes()[:20])  # cut off before its frame header
        self.assertIn("no JPEG frame header", self.failure(p, "video", "james-s5"))

    def test_window_is_recorded_and_must_match_between_passes(self):
        a = make_pass(self.tmp, "a", window="fullscreen")
        self.assertIn("SKIATTLE_WINDOW=fullscreen", vc.render_pass(vc.load_pass(a), vc.DRIFT_M))
        b = make_pass(self.tmp, "b")
        code, _, err = cli("compare", a, b)
        self.assertEqual(code, 1)
        self.assertIn("passes differ in window: 'fullscreen' against None", err)
        self.assertEqual(cli("compare", a, b, "--allow-mixed")[0], 0)

    def test_logs_only_pass_reports_from_the_run_metadata(self):
        a, b = make_pass(self.tmp, "a"), make_pass(self.tmp, "b", median=9.0)
        for p in (a, b):  # keep the logs and the .run.json files, leave the frames behind
            for key in ("james-s0", "james-s5", "interlaken-s0", "interlaken-s5"):
                drop_frames(os.path.join(p, "video", key))
        run = vc.load_pass(a)["runs"][("video", "james-s0")]["ok"]
        self.assertEqual((run["frames"], run["frames_source"], run["frame_size"]), (FRAMES, "metadata", [1920, 1080]))
        code, out, err = cli("report", a)
        self.assertEqual(code, 0, err)
        self.assertIn(f"| james-s0 | {FRAMES} (from run metadata, frames folder absent) | 1920x1080 |", out)
        code, out, err = cli("compare", a, b)
        self.assertEqual(code, 0, err)
        self.assertIn("## video james-s0", out)

    def test_logs_only_pass_needs_a_verified_count_and_a_matching_size(self):
        p = make_pass(self.tmp, statuses={("video", "james-s0"): {"exit_code": 0, "timed_out": False}})  # an older .run.json
        drop_frames(os.path.join(p, "video", "james-s0"))
        self.assertIn("no frames folder", self.failure(p, "video", "james-s0"))
        q = make_pass(self.tmp, "q", statuses={("video", "james-s0"): {"exit_code": 0, "timed_out": False, "frame_count": 1799}})
        drop_frames(os.path.join(q, "video", "james-s0"))
        self.assertIn("no frames folder", self.failure(q, "video", "james-s0"))
        r = make_pass(self.tmp, "r", statuses={("video", "james-s0"): {"exit_code": 0, "timed_out": False, "frame_count": FRAMES,
                                                                     "frame_size": [1920, 1032]}})
        drop_frames(os.path.join(r, "video", "james-s0"))
        self.assertIn("frame size mismatch", self.failure(r, "video", "james-s0"))

    def test_frame_sizes_that_differ_between_passes_are_flagged(self):
        a = make_pass(self.tmp, "a", routes=("james",), stages=(0,))
        b = make_pass(self.tmp, "b", routes=("james",), stages=(0,), resolution="1280x720")
        drop_frames(os.path.join(b, "video", "james-s0"))  # its metadata holds the 1280x720 it verified
        code, _, err = cli("compare", a, b)
        self.assertEqual(code, 1)
        self.assertIn("passes differ in resolution", err)
        code, out, err = cli("compare", a, b, "--allow-mixed")
        self.assertEqual(code, 0, err)
        self.assertIn("NOTE: video/james-s0 frames are 1920x1080 in A and 1280x720 in B", out)

    def test_recording_only_drift_is_printed_wherever_it_is_counted(self):
        # stage 5 drifts the same 2.5 m in the timed and in the recorded run: timed and recorded twins agree, but each
        # stage 5 parts from its stage 0, and the recorded pair must show its DRIFT line, not only fail the exit code
        shifts = {("timing", "james-s5"): 2.5, ("video", "james-s5"): 2.5}
        p = make_pass(self.tmp, "p", routes=("james",), shifts=shifts)
        code, out, err = cli("report", p, "--fail-on-drift")
        self.assertEqual(code, 1)
        section = out.split("james-s5 against james-s0 (recorded)")[1].split("##")[0]
        self.assertIn("DRIFT: at most 2.50 m in position", section)
        self.assertEqual(out.count("DRIFT:"), 2)  # the timing pair and the recording pair
        self.assertIn("see DRIFT above", err)
        quiet = make_pass(self.tmp, "quiet", routes=("james",))
        code, out, err = cli("report", quiet, "--fail-on-drift")
        self.assertEqual((code, out.count("DRIFT:")), (0, 0))
        a = make_pass(self.tmp, "a", routes=("james",))
        code, out, err = cli("compare", a, p, "--fail-on-drift")
        self.assertEqual(code, 1)
        self.assertIn("DRIFT:", out)

    def test_position_drift_prints_to_a_centimetre_and_s_to_a_millimetre(self):
        a, b = make_pass(self.tmp, "a", routes=("james",), kinds=("timing",)), make_pass(self.tmp, "b", routes=("james",), kinds=("timing",), shift_m=0.126)
        code, out, err = cli("compare", a, b)
        self.assertEqual(code, 0, err)
        self.assertIn("at most 0.13 m in position and 0.000 m along the line", out)
        self.assertRegex(out, r"\| 0\.13 \| \(")

    # comparison rules

    def test_offline_compare_needs_no_godot_and_writes_nothing(self):
        a, b = make_pass(self.tmp, "a"), make_pass(self.tmp, "b", median=9.5)
        before = sorted(os.listdir(a)), sorted(os.listdir(b))
        code, out, err = cli("--compare", a, b, env={"GODOT": "/no/such/godot", "PATH": "/nonexistent"})
        self.assertEqual(code, 0, err)
        self.assertIn("# V3 pass comparison", out)
        self.assertEqual(before, (sorted(os.listdir(a)), sorted(os.listdir(b))))
        report = os.path.join(self.tmp, "cmp.md")
        self.assertEqual(cli("compare", a, b, "--report", report)[0], 0)
        code, _, err = cli("compare", a, b, "--report", report)
        self.assertEqual(code, 1)
        self.assertIn("refusing to overwrite", err)

    def test_different_settings_need_allow_mixed(self):
        a, b = make_pass(self.tmp, "a"), make_pass(self.tmp, "b", preset="medium")
        code, _, err = cli("compare", a, b)
        self.assertEqual(code, 1)
        self.assertIn("passes differ in preset: 'high' against 'medium'", err)
        self.assertEqual(cli("compare", a, b, "--allow-mixed")[0], 0)

    def test_different_runs_fail(self):
        a = make_pass(self.tmp, "a")
        b = make_pass(self.tmp, "b", routes=("james",))
        code, _, err = cli("compare", a, b)
        self.assertEqual(code, 1)
        self.assertIn("the passes ran different things: only in A:", err)

    def test_different_adapters_are_noted(self):
        a, b = make_pass(self.tmp, "a"), make_pass(self.tmp, "b", adapter="NVIDIA GeForce RTX 4070 SUPER")
        code, out, _ = cli("compare", a, b)
        self.assertEqual(code, 0)
        self.assertIn("NOTE: different adapters", out)

    def test_samples_within_one_tick_compare_and_beyond_do_not(self):
        a = make_pass(self.tmp, "a", routes=("james",), stages=(0,), kinds=("timing",))
        b = make_pass(self.tmp, "b", routes=("james",), stages=(0,), kinds=("timing",),
                      overrides={("timing", "james-s0"): timing_log(tick_offset=1)})
        code, out, err = cli("compare", a, b)
        self.assertEqual(code, 0, err)
        self.assertIn("| 600/601 |", out)
        run = vc.load_pass(a)["runs"][("timing", "james-s0")]["ok"]
        late = json.loads(json.dumps(run))
        late["ticks"][2]["tick"] += 2
        with self.assertRaisesRegex(vc.CompareError, "not like for like: tick 1800 against 1802"):
            vc.compare_runs(run, late)

    def test_route_drift_is_reported_apart_from_speed(self):
        a = make_pass(self.tmp, "a")
        b = make_pass(self.tmp, "b", shift_m=2.5)
        code, out, err = cli("compare", a, b)
        self.assertEqual(code, 0, err)
        self.assertIn("DRIFT: at most 2.50 m in position", out)
        self.assertIn("median ms 8.400 -> 8.400, +0.000", out)  # the same speed
        self.assertEqual(cli("compare", a, b, "--fail-on-drift")[0], 1)
        self.assertEqual(cli("compare", a, b, "--max-drift", "3")[0], 0)

    def test_production_pass_against_a_saved_baseline(self):
        kw = dict(routes=("james", "interlaken"), stages=(0,), kinds=("timing",), production=True, light="preset default")
        base = make_pass(self.tmp, "baseline", median=8.0, **kw)
        cand = make_pass(self.tmp, "candidate", median=8.9, **kw)
        code, out, err = cli("compare", base, cand)
        self.assertEqual(code, 0, err)
        self.assertIn("## timing james-s0", out)
        self.assertIn("## timing interlaken-s0", out)
        self.assertIn("median ms 8.000 -> 8.900, +0.900 (+11.3 %)", out)
        report = vc.render_pass(vc.load_pass(cand), vc.DRIFT_M)
        self.assertIn("production (stage 0, no V3 layers)", report)
        self.assertNotIn("against james-s0 (timing)", report)  # one stage: nothing to compare inside the pass
        v3 = make_pass(self.tmp, "v3", routes=("james", "interlaken"), stages=(0,), kinds=("timing",))
        code, _, err = cli("compare", base, v3)
        self.assertEqual(code, 1)
        self.assertIn("passes differ in production", err)

    def test_flag_form_and_default_subcommand(self):
        self.assertEqual(vc.normalise(["--light", "dusk"]), ["run", "--light", "dusk"])
        self.assertEqual(vc.normalise([]), ["run"])
        code, _, err = cli("run", "--preset", "bogus", "--godot", "x", "--out", os.path.join(self.tmp, "o"))
        self.assertEqual(code, 1)
        self.assertIn("unknown preset", err)
        self.assertEqual(cli("run", "--only-timing", "--only-video")[0], 2)


STUB = r'''
import json, os, sys, time
sys.stdout.reconfigure(line_buffering=True)  # what it printed must reach the log when it is killed
args = sys.argv[1:]
scenario = os.environ.get("STUB_SCENARIO", "ok")
if "--version" in args:
    print("4.7.2.stub.official"); sys.exit(0)
user = args[args.index("--") + 1:]
stage = int([a for a in user if a.startswith("stage=")][0].split("=")[1])
route = "interlaken" if "carve" in user else "james"
frames = os.environ.get("V3_FRAMES", "")
with open(os.environ["STUB_CALLS"], "a") as f:
    f.write(json.dumps({"args": args, "env_frames": frames, "preset": os.environ.get("SKIATTLE_PRESET"),
                        "light": os.environ.get("SKIATTLE_LIGHT"), "window": os.environ.get("SKIATTLE_WINDOW"),
                        "route": route, "stage": stage}) + "\n")
if os.environ.get("STUB_PIDFILE"):
    with open(os.environ["STUB_PIDFILE"], "w") as f:
        f.write(str(os.getpid()))
if scenario == "hang":
    time.sleep(60)
if scenario == "hang_after_error":
    print("SCRIPT ERROR: Parse Error: Identifier not found")
    time.sleep(60)
length = {"james": 1234.5, "interlaken": 987.25}[route]
print("Godot Engine stub")
if scenario == "script_error":
    print("SCRIPT ERROR: Parse Error: Identifier not found"); sys.exit(0)
print("V3 load_ms=4100 length=%s adapter=Stub GPU" % length)
if route == "interlaken":
    for i in range(1, 4): print("edge %d m=%d kmh=30 L=1 R=1 B=0 down=0" % (i, i * 9))
for i, tick in enumerate(range(600, 3601, 600), 1):
    print("V3 tick=%d s=%.3f pos=(%.2f, 12.5, -300)" % (tick, tick / 6.0, 100 + tick * 0.05))
    if not frames:
        print("segment median_ms=%.3f p95_ms=%.3f" % (8 + stage * 0.1, 10 + stage * 0.1))
if frames:
    os.makedirs(frames, exist_ok=True)
    want = int(os.environ["STUB_FRAMES"])
    n = want - 4 if scenario == "short_frames" else want
    w, h = [int(v) for v in args[args.index("--resolution") + 1].split("x")]
    if scenario == "clamped":
        h -= 48
    jpeg = (b"\xff\xd8\xff\xdb\x00\x43\x00" + bytes(64) + b"\xff\xc0\x00\x11\x08" + h.to_bytes(2, "big") + w.to_bytes(2, "big")
            + b"\x03\x01\x22\x00\x02\x11\x01\x03\x11\x01\xff\xd9")
    for i in range(n):
        open(os.path.join(frames, "%04d.jpg" % i), "wb").write(jpeg)
    if n != want: print("ERROR: Recorded %d of %d frames" % (n, want)); sys.exit(1)
elif scenario == "exit3":
    sys.exit(3)
else:
    print("V3 median_ms=%.3f p95_ms=%.3f static_bytes=200000000 video_bytes=1000000000" % (8 + stage * 0.1, 11 + stage * 0.1))
'''


def make_launcher(folder):
    """A stand-in `godot` that runs the stub with this Python, no shell: on POSIX the script itself is the executable
    (its #! line names this interpreter); on Windows, where native python.exe can't run a #! line, a .cmd runs it."""
    stub = os.path.join(folder, "stub.py")
    if os.name == "nt":
        write(stub, STUB)
        launcher = os.path.join(folder, "godot.cmd")
        write(launcher, f'@echo off\n"{sys.executable}" "{stub}" %*\n')  # text mode writes the CRLFs
    else:
        write(stub, f"#!{sys.executable}\n{STUB}")
        os.chmod(stub, os.stat(stub).st_mode | stat.S_IXUSR | stat.S_IRUSR)
        launcher = stub
    return launcher


class EndToEnd(unittest.TestCase):
    """The real command line, against a stub Godot."""

    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="v3_e2e_")
        self.addCleanup(shutil.rmtree, self.tmp)
        self.calls = os.path.join(self.tmp, "calls.jsonl")
        self.godot = make_launcher(self.tmp)
        self.env = {"STUB_CALLS": self.calls, "STUB_SCENARIO": "ok", "STUB_FRAMES": str(FRAMES)}

    def run_cli(self, *argv, scenario="ok"):
        self.env["STUB_SCENARIO"] = scenario
        return cli(*argv, "--godot", self.godot, "--out", os.path.join(self.tmp, "pass"), env=self.env)

    def recorded(self):
        with open(self.calls) as f:
            return [json.loads(l) for l in f]

    def test_full_pass_runs_timing_then_video_and_reports(self):
        code, out, err = self.run_cli("run")
        self.assertEqual(code, 0, err + out)
        calls = self.recorded()
        self.assertEqual([(c["route"], c["stage"], bool(c["env_frames"])) for c in calls],
                         [(r, s, False) for r in ("james", "interlaken") for s in (0, 5)] +
                         [(r, s, True) for r in ("james", "interlaken") for s in (0, 5)])
        for c in calls:
            self.assertEqual(c["preset"], "high")
            self.assertEqual(c["light"], "dusk")
            self.assertEqual("--fixed-fps" in c["args"], bool(c["env_frames"]))
            self.assertEqual("carve" in c["args"], c["route"] == "interlaken")
            self.assertIn("1920x1080", c["args"])
            self.assertIn("res://v3/descent.gd", c["args"])
        passdir = os.path.join(self.tmp, "pass")
        for name in ("pass.json", "report.md", "report.json", os.path.join("timing", "james-s5.log"), os.path.join("video", "interlaken-s0", f"{FRAMES - 1:04d}.jpg")):
            self.assertTrue(os.path.exists(os.path.join(passdir, name)), name)
        self.assertIn("total runtime", out)
        self.assertEqual(read_json(os.path.join(passdir, "pass.json"))["godot_version"], "4.7.2.stub.official")
        # the run saved what it verified, so the report outlives the frames
        saved = read_json(os.path.join(passdir, "video", "james-s0.run.json"))
        self.assertEqual((saved["frame_count"], saved["frame_size"]), (FRAMES, [1920, 1080]))
        self.assertIn(f"| james-s0 | {FRAMES} | 1920x1080 |", out)
        # the saved folder compares with itself offline
        self.assertEqual(cli("compare", passdir, passdir)[0], 0)
        for key in ("james-s0", "james-s5", "interlaken-s0", "interlaken-s5"):
            shutil.rmtree(os.path.join(passdir, "video", key))
        code, out, err = cli("report", passdir)
        self.assertEqual(code, 0, err)
        self.assertIn("from run metadata, frames folder absent", out)

    def test_light_routes_and_timing_only(self):
        code, out, err = self.run_cli("run", "--only-timing", "--routes", "james", "--light", "morning")
        self.assertEqual(code, 0, err)
        calls = self.recorded()
        self.assertEqual(len(calls), 2)
        self.assertTrue(all("morning" in c["args"] and c["light"] == "morning" and not c["env_frames"] for c in calls))
        self.assertFalse(os.path.exists(os.path.join(self.tmp, "pass", "video")))

    def test_only_video_and_skip_video(self):
        code, _, err = self.run_cli("run", "--only-video", "--routes", "james", "--stages", "0")
        self.assertEqual(code, 0, err)
        self.assertEqual([bool(c["env_frames"]) for c in self.recorded()], [True])
        shutil.rmtree(os.path.join(self.tmp, "pass"))
        os.remove(self.calls)
        self.assertEqual(self.run_cli("run", "--skip-video", "--routes", "james", "--stages", "0")[0], 0)
        self.assertEqual([bool(c["env_frames"]) for c in self.recorded()], [False])

    def test_production_runs_stage_zero_only(self):
        code, out, err = self.run_cli("run", "--production", "--only-timing")
        self.assertEqual(code, 0, err)
        self.assertEqual([(c["route"], c["stage"]) for c in self.recorded()], [("james", 0), ("interlaken", 0)])
        meta = read_json(os.path.join(self.tmp, "pass", "pass.json"))
        self.assertTrue(meta["production"])
        self.assertEqual(meta["light"], "preset default")
        self.assertIsNone(self.recorded()[0]["light"])
        self.assertIn("production (stage 0, no V3 layers)", out)

    def test_never_overwrites_an_earlier_pass(self):
        passdir = os.path.join(self.tmp, "pass")
        write(os.path.join(passdir, "earlier.log"), "keep me")
        code, out, err = self.run_cli("run", "--only-timing")
        self.assertEqual(code, 1)
        self.assertIn("refusing to overwrite", err)
        self.assertFalse(os.path.exists(self.calls), "Godot must not start")
        self.assertEqual(os.listdir(passdir), ["earlier.log"])
        # a second run into a finished pass is refused too
        shutil.rmtree(passdir)
        self.assertEqual(self.run_cli("run", "--only-timing", "--routes", "james")[0], 0)
        log = os.path.join(passdir, "timing", "james-s0.log")
        with open(log) as f:
            before = f.read()
        self.assertEqual(self.run_cli("run", "--only-timing", "--routes", "james")[0], 1)
        with open(log) as f:
            self.assertEqual(before, f.read())
        # an empty folder is fine
        empty = os.path.join(self.tmp, "empty")
        os.mkdir(empty)
        self.assertEqual(cli("run", "--godot", self.godot, "--out", empty, "--only-timing", "--routes", "james", "--stages", "0", env=self.env)[0], 0)

    def test_a_bad_command_line_stops_before_the_pass_folder_exists(self):
        passdir = os.path.join(self.tmp, "pass")
        cases = [(("--godot", os.path.join(self.tmp, "no-such-godot")), "--godot"),
                 (("--godot", self.tmp), "--godot"),
                 (("--stages", "0,five"), "--stages"), (("--stages", "0,9"), "--stages"), (("--stages", ","), "--stages"),
                 (("--resolution", "big"), "--resolution")]
        for extra, word in cases:
            argv = ["run", "--out", passdir, "--only-timing", "--godot", self.godot, *extra]
            code, out, err = cli(*argv, env=self.env)
            self.assertEqual(code, 1, extra)
            self.assertIn(word, err)
            self.assertNotIn("cannot read the pass", err)
            self.assertFalse(os.path.exists(passdir), f"{extra} must not create the pass folder")
        self.assertFalse(os.path.exists(self.calls), "Godot must not start")

    def test_light_day_is_the_production_look(self):
        code, _, err = self.run_cli("run", "--only-timing", "--light", "day")
        self.assertEqual(code, 1)
        self.assertIn("--light day is the production look", err)
        self.assertFalse(os.path.exists(os.path.join(self.tmp, "pass")))
        code, _, err = self.run_cli("run", "--production", "--only-timing", "--routes", "james", "--light", "day")
        self.assertEqual(code, 0, err)
        self.assertEqual([c["light"] for c in self.recorded()], ["day"])
        self.assertEqual(read_json(os.path.join(self.tmp, "pass", "pass.json"))["light"], "day")

    def test_an_inherited_skiattle_light_never_reaches_a_default_pass(self):
        self.env["SKIATTLE_LIGHT"] = "overcast"
        code, out, err = self.run_cli("run", "--production", "--only-timing", "--routes", "james")
        self.assertEqual(code, 0, err)
        self.assertEqual([c["light"] for c in self.recorded()], [None])
        self.assertIn("ignoring SKIATTLE_LIGHT=overcast", out)
        self.assertEqual(read_json(os.path.join(self.tmp, "pass", "pass.json"))["light"], "preset default")
        shutil.rmtree(os.path.join(self.tmp, "pass"))
        os.remove(self.calls)
        code, _, err = self.run_cli("run", "--only-timing", "--routes", "james")  # a V3 pass sets its own: dusk
        self.assertEqual((code, [c["light"] for c in self.recorded()]), (0, ["dusk", "dusk"]))

    def test_window_mode_is_recorded_and_a_clamped_frame_fails(self):
        self.env["SKIATTLE_WINDOW"] = "fullscreen"
        code, out, err = self.run_cli("run", "--only-video", "--routes", "james", "--stages", "0")
        self.assertEqual(code, 0, err)
        self.assertEqual([c["window"] for c in self.recorded()], ["fullscreen"])
        self.assertEqual(read_json(os.path.join(self.tmp, "pass", "pass.json"))["window"], "fullscreen")
        self.assertIn("SKIATTLE_WINDOW=fullscreen", out)
        shutil.rmtree(os.path.join(self.tmp, "pass"))
        del self.env["SKIATTLE_WINDOW"]
        code, _, err = self.run_cli("run", "--only-video", "--routes", "james", "--stages", "0", scenario="clamped")
        self.assertEqual(code, 1)
        self.assertIn("frame size mismatch: the frames are 1920x1032 but 1920x1080 was requested", err)
        self.assertIsNone(read_json(os.path.join(self.tmp, "pass", "pass.json"))["window"])
        saved = read_json(os.path.join(self.tmp, "pass", "video", "james-s0.run.json"))
        self.assertNotIn("frame_count", saved)  # nothing is saved as verified for a recording that failed

    def test_raw_output_inside_the_checkout_is_refused_unless_ignored(self):
        inside = os.path.join(vc.ROOT, "tools", "v3_compare_would_be_tracked")
        code, _, err = cli("run", "--godot", self.godot, "--out", inside, env=self.env)
        self.assertEqual(code, 1)
        self.assertIn("inside the checkout and not ignored by git", err)
        self.assertFalse(os.path.exists(inside))

    def test_script_error_stops_the_pass_with_a_reason(self):
        code, out, err = self.run_cli("run", "--only-timing", scenario="script_error")
        self.assertEqual(code, 1)
        self.assertIn("timing james-s0 FAILED", err)
        self.assertIn("Godot script error: SCRIPT ERROR: Parse Error", err)
        self.assertEqual(len(self.recorded()), 1, "fail fast")
        shutil.rmtree(os.path.join(self.tmp, "pass"))
        os.remove(self.calls)
        code, _, err = self.run_cli("run", "--only-timing", "--keep-going", scenario="script_error")
        self.assertEqual(code, 1)
        self.assertEqual(len(self.recorded()), 4)

    def test_nonzero_exit(self):
        code, _, err = self.run_cli("run", "--only-timing", "--routes", "james", scenario="exit3")
        self.assertEqual(code, 1)
        self.assertIn("Godot exited with code 3", err)

    def test_timeout_kills_godot_and_fails(self):
        code, _, err = self.run_cli("run", "--only-timing", "--routes", "james", "--stages", "0", "--timeout", "1.5", scenario="hang")
        self.assertEqual(code, 1)
        self.assertIn("timed out after 1.5 s", err)
        status = read_json(os.path.join(self.tmp, "pass", "timing", "james-s0.run.json"))
        self.assertTrue(status["timed_out"])
        self.assertLess(status["wall_s"], 10)

    def test_script_error_then_hang_reports_the_error_first(self):
        code, _, err = self.run_cli("run", "--only-timing", "--routes", "james", "--stages", "0", "--timeout", "1.5",
                                    scenario="hang_after_error")
        self.assertEqual(code, 1)
        self.assertIn("Godot script error: SCRIPT ERROR: Parse Error", err)
        self.assertIn("(killed after 1.5 s)", err)
        self.assertNotIn("timed out", err)
        status = read_json(os.path.join(self.tmp, "pass", "timing", "james-s0.run.json"))
        self.assertTrue(status["timed_out"])

    def test_ctrl_c_stops_godot_before_it_goes_up(self):
        pidfile = os.path.join(self.tmp, "pid")
        self.env.update(STUB_SCENARIO="hang", STUB_PIDFILE=pidfile)
        passdir = os.path.join(self.tmp, "pass")
        os.makedirs(os.path.join(passdir, "timing"))
        real_popen = subprocess.Popen

        class CtrlC(real_popen):  # the first wait() with a timeout is where a Ctrl-C lands
            pending = True

            def wait(self, timeout=None):
                if timeout is not None and CtrlC.pending:
                    CtrlC.pending = False
                    time.sleep(1.5)  # let the stub start and write its pid
                    raise KeyboardInterrupt
                return super().wait(timeout)

        saved = dict(os.environ)
        os.environ.update(self.env)
        t0 = time.monotonic()
        try:
            with mock.patch.object(vc.subprocess, "Popen", CtrlC), self.assertRaises(KeyboardInterrupt):
                vc.run_one([self.godot, "--", "stage=0"], dict(os.environ), os.path.join(passdir, "timing", "x.log"),
                           os.path.join(passdir, "timing", "x.run.json"), 60)
        finally:
            os.environ.clear()
            os.environ.update(saved)
        self.assertLess(time.monotonic() - t0, 20)
        status = read_json(os.path.join(passdir, "timing", "x.run.json"))
        self.assertTrue(status["interrupted"])
        if os.name != "nt":
            with open(pidfile) as f:
                pid = int(f.read())
            with self.assertRaises(ProcessLookupError):
                os.kill(pid, 0)  # the stub (the group's one process) is gone
        with self.assertRaisesRegex(vc.CompareError, "interrupted"):
            vc.check_run(vc.parse_log(""), "timing", "james", status, None)

    def test_windows_stops_the_whole_tree_with_taskkill(self):
        proc = mock.Mock(pid=4242)
        with mock.patch.object(vc, "IS_WINDOWS", True), mock.patch.object(vc.subprocess, "run") as run:
            run.return_value = mock.Mock(returncode=0)
            vc.stop_tree(proc, force=True)
            self.assertEqual(run.call_args[0][0], ["taskkill", "/T", "/F", "/PID", "4242"])
            proc.kill.assert_not_called()
            run.return_value = mock.Mock(returncode=128)  # taskkill couldn't find or stop it
            vc.stop_tree(proc, force=True)
            proc.kill.assert_called_once()
            proc.kill.reset_mock()
            run.side_effect = FileNotFoundError("no taskkill")
            vc.stop_tree(proc, force=False)
            proc.kill.assert_called_once()

    def test_truncated_recording_from_godot(self):
        code, _, err = self.run_cli("run", "--only-video", "--routes", "james", "--stages", "0", scenario="short_frames")
        self.assertEqual(code, 1)
        self.assertIn("truncated recording", err)

    def test_godot_not_found(self):
        # Never launch a real Godot from a test: patch the search itself.
        from unittest import mock
        with mock.patch.dict(os.environ, {"GODOT": ""}), mock.patch.object(vc.shutil, "which", return_value=None), \
                mock.patch.object(vc.os.path, "isfile", return_value=False):
            with self.assertRaisesRegex(vc.CompareError, "no Godot found: pass --godot PATH or set GODOT"):
                vc.find_godot(None)
        self.assertEqual(vc.find_godot("/x/godot"), "/x/godot")
        with mock.patch.dict(os.environ, {"GODOT": "/y/godot"}):
            self.assertEqual(vc.find_godot(None), "/y/godot")


if __name__ == "__main__":
    unittest.main(verbosity=1)
