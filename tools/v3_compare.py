#!/usr/bin/env python3
"""Repeat the two V3 descents and compare them (task V9).

Runs game/v3/descent.gd, unchanged, on James Street and on Interlaken at stage 0 and stage 5, once uncaptured in
real time (timing) and once at a fixed 30 fps with 1,800 frames saved (video), then summarises the logs. The same
parser compares two saved passes offline, with no GPU and no Godot.

    tools/v3_compare.py [run] [--light dusk] [--out DIR] [--godot PATH] [--preset high] [--routes james,interlaken]
                        [--only-timing | --only-video | --skip-video] [--production] [--stages 0,5]
    tools/v3_compare.py report DIR                  # summarise one saved pass
    tools/v3_compare.py compare DIR_A DIR_B         # A is the baseline, B the candidate (also: --compare A B)

Raw logs and frames stay under --out (default: a timestamped folder under the temp directory), never in git.
Exit status: 0 ok, 1 a run or comparison failed (the reason is printed), 2 a bad invocation.
"""
from __future__ import annotations

import argparse
import datetime
import json
import math
import os
import platform
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TICKS = [600, 1200, 1800, 2400, 3000, 3600]  # descent.gd's CHECKPOINT_TICKS up to RIDE_TICKS
TICK_TOL = 1  # physics ticks two like-for-like samples may sit apart
SEGMENTS = len(TICKS)  # ten-second segments printed by a timing run
VIDEO_FRAMES = 1800  # descent.gd's VIDEO_FRAMES: a minute at 30 fps
FIXED_FPS = 30
LENGTH_TOL_M = 0.01  # the same route's course length, between two logs
DRIFT_M = 1.0  # position drift, per sample, past which a comparison flags DRIFT
PRESETS = ("low", "medium", "high", "ultra")
LIGHTS = ("day", "dusk", "morning", "overcast")  # docs/V3-ROLLOUT.md, "Light is a setting (V6)"
V3_LIGHTS = ("dusk", "morning", "overcast")  # what game/v3/winter.gd takes; "day" is the production look
IS_WINDOWS = os.name == "nt"
ROUTES = {"james": "James Street (First Hill to Smith Tower)", "interlaken": "Interlaken ravine (carve)"}
KINDS = ("timing", "video")
SCHEMA = 1

F = r"[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?"
LOAD_RE = re.compile(rf"^V3 load_ms=(\d+) length=({F}) adapter=(.*?)\s*$")
FN = rf"(?:{F}|[-+]?(?:inf|nan))"  # Godot prints a float that blew up as inf or nan
TICK_RE = re.compile(rf"^V3 tick=(\d+) s=({FN}) pos=\(({FN}), ({FN}), ({FN})\)\s*$", re.IGNORECASE)
SEG_RE = re.compile(rf"^segment median_ms=({F}) p95_ms=({F})\s*$")
FINAL_RE = re.compile(rf"^V3 median_ms=({F}) p95_ms=({F}) static_bytes=(\d+) video_bytes=(\d+)\s*$")
EDGE_RE = re.compile(r"^edge \d+ m=")
FATAL_RE = re.compile(r"SCRIPT ERROR:|Parse Error:|Compile Error:|Failed to load script")  # as tools/godot.sh
OWN_ERROR_RE = re.compile(r"^(?:USER )?ERROR: (Missing course|Can't save frame|Recorded \d+ of|No frame times|captures\.json)")
RECORDED_RE = re.compile(r"Recorded (\d+) of (\d+) frames")
FRAME_RE = re.compile(r"^(\d{4})\.jpg$")
RES_RE = re.compile(r"^(\d+)[xX](\d+)$")


class CompareError(Exception):
    """A run or a comparison that can't stand, with the reason in the message."""


# --- parsing one run ---------------------------------------------------------------------------------------------

def parse_log(text: str) -> dict:
    """Pull every V3 line out of a Godot log. Structure is checked later, by `check_run`."""
    raw = {"load": None, "ticks": [], "segments": [], "final": None, "edges": 0, "fatal": [], "own_errors": []}
    for line in text.splitlines():
        line = line.rstrip("\r")
        if FATAL_RE.search(line):
            raw["fatal"].append(line.strip())
        elif OWN_ERROR_RE.match(line):
            raw["own_errors"].append(line.strip())
        m = LOAD_RE.match(line)
        if m:
            raw["load"] = {"load_ms": int(m[1]), "length": float(m[2]), "adapter": m[3]}
        m = TICK_RE.match(line)
        if m:
            raw["ticks"].append({"tick": int(m[1]), "s": float(m[2]), "pos": [float(m[3]), float(m[4]), float(m[5])]})
        m = SEG_RE.match(line)
        if m:
            raw["segments"].append({"median_ms": float(m[1]), "p95_ms": float(m[2])})
        m = FINAL_RE.match(line)
        if m:
            raw["final"] = {"median_ms": float(m[1]), "p95_ms": float(m[2]), "static_bytes": int(m[3]), "video_bytes": int(m[4])}
        if EDGE_RE.match(line):
            raw["edges"] += 1
    return raw


def count_frames(frames_dir: str) -> int:
    """Count the 0000.jpg to 1799.jpg a recording saved; raise on a truncated, padded or gappy set."""
    if not os.path.isdir(frames_dir):
        raise CompareError(f"truncated recording: no frames folder at {frames_dir}")
    have = set()
    for name in os.listdir(frames_dir):
        m = FRAME_RE.match(name)
        if m:
            have.add(int(m[1]))
    n = len(have)
    if n < VIDEO_FRAMES:
        raise CompareError(f"truncated recording: {n:,} of {VIDEO_FRAMES:,} frames in {frames_dir}")
    if n > VIDEO_FRAMES or have != set(range(VIDEO_FRAMES)):
        raise CompareError(f"recording has {n:,} frames, not 0000 to {VIDEO_FRAMES - 1:04d} ({VIDEO_FRAMES:,}): "
                           f"old files in {frames_dir}?")
    return n


SOF_MARKERS = set(range(0xC0, 0xD0)) - {0xC4, 0xC8, 0xCC}  # start-of-frame markers, not DHT, JPG, DAC


def jpeg_size(path: str) -> tuple:
    """(width, height) from a JPEG's start-of-frame marker, with the standard library alone."""
    with open(path, "rb") as f:
        if f.read(2) != b"\xff\xd8":
            raise CompareError(f"truncated recording: {path} is not a JPEG")
        while True:
            b = f.read(1)
            while b and b != b"\xff":
                b = f.read(1)
            while b == b"\xff":
                b = f.read(1)  # fill bytes
            if not b:
                break
            marker = b[0]
            if marker in (0x01, 0xD8) or 0xD0 <= marker <= 0xD7:
                continue  # standalone markers carry no length
            if marker in (0xD9, 0xDA):
                break  # end of image, or the scan: no frame header came first
            head = f.read(2)
            if len(head) < 2:
                break
            length = int.from_bytes(head, "big")
            if marker in SOF_MARKERS:
                body = f.read(5)
                if len(body) < 5:
                    break
                return int.from_bytes(body[3:5], "big"), int.from_bytes(body[1:3], "big")
            f.seek(length - 2, 1)
    raise CompareError(f"truncated recording: no JPEG frame header in {path}")


def parse_resolution(text: str):
    m = RES_RE.match(text or "")
    return (int(m[1]), int(m[2])) if m else None


def video_facts(frames_dir: str | None, status: dict | None, resolution) -> dict:
    """What a recording holds. A frames folder is always recounted, strictly; when it is gone, the frame count and
    size the run itself verified (saved in its .run.json) stand in, so a logs-only copy of a pass still reports."""
    if frames_dir is None:
        raise CompareError("truncated recording: no frames folder recorded")
    if os.path.isdir(frames_dir):
        n = count_frames(frames_dir)
        size = jpeg_size(os.path.join(frames_dir, "0000.jpg"))
        source = "frames"
    else:
        saved = (status or {}).get("frame_count")
        if saved != VIDEO_FRAMES:
            raise CompareError(f"truncated recording: no frames folder at {frames_dir} and no verified frame count "
                               f"in its run metadata")
        n, source = saved, "metadata"
        size = (status or {}).get("frame_size")
        size = tuple(size) if isinstance(size, list) and len(size) == 2 else None
    if resolution and size and tuple(size) != tuple(resolution):
        raise CompareError(f"frame size mismatch: the frames are {size[0]}x{size[1]} but {resolution[0]}x{resolution[1]} "
                           f"was requested (a windowed run is clamped to the screen; set SKIATTLE_WINDOW=fullscreen)")
    return {"frames": n, "frames_dir": frames_dir, "frame_size": list(size) if size else None, "frames_source": source}


def finite(t: dict) -> bool:
    return math.isfinite(t["s"]) and all(math.isfinite(c) for c in t["pos"])


def check_run(raw: dict, kind: str, route: str, status: dict | None, frames_dir: str | None, resolution=None) -> dict:
    """Turn a parsed log into one validated run record, or raise CompareError with the reason."""
    timed_out = bool(status and status.get("timed_out"))
    timeout_s = status.get("timeout_s", "?") if status else "?"
    code = status.get("exit_code") if status else None
    after = f" (Godot exit code {code})" if code not in (0, None) else ""
    for line in raw["fatal"]:  # a script error says why the run stalled, so it comes before the timeout
        suffix = f" (killed after {timeout_s} s)" if timed_out else after
        raise CompareError(f"Godot script error: {line[:160]}{suffix}")
    if timed_out:
        raise CompareError(f"timed out after {timeout_s} s")
    if status and status.get("interrupted"):
        raise CompareError("interrupted: the run was stopped before it finished")
    for line in raw["own_errors"]:
        m = RECORDED_RE.search(line)
        if m:
            raise CompareError(f"truncated recording: Godot saved {int(m[1]):,} of {int(m[2]):,} frames{after}")
        raise CompareError(f"descent.gd failed: {line[:160]}{after}")
    if after:
        raise CompareError(f"Godot exited with code {code}")
    if raw["load"] is None:
        raise CompareError("no 'V3 load_ms=' line: the descent never started")
    ticks = []
    for want in TICKS:
        near = [t for t in raw["ticks"] if abs(t["tick"] - want) <= TICK_TOL]
        if not near:
            seen = ", ".join(str(t["tick"]) for t in raw["ticks"]) or "none"
            raise CompareError(f"missing checkpoint tick={want} (the log has {len(raw['ticks'])} of {len(TICKS)}: {seen})")
        for t in near:
            if not finite(t):
                raise CompareError(f"non-finite checkpoint tick={t['tick']}: s={t['s']} pos={tuple(t['pos'])}")
        if len(near) > 1:
            raise CompareError(f"checkpoint tick={want} logged {len(near)} times")
        ticks.append(near[0])
    carve = route == "interlaken"
    if carve and raw["edges"] == 0:
        raise CompareError("route mismatch: expected Interlaken's carve run but the log has no 'edge' samples")
    if not carve and raw["edges"] > 0:
        raise CompareError("route mismatch: expected James Street but the log has Interlaken's 'edge' samples")
    run = {"kind": kind, "route": route, **raw["load"], "ticks": ticks, "edge_samples": raw["edges"]}
    if kind == "timing":
        if len(raw["segments"]) < SEGMENTS:
            raise CompareError(f"missing segment {len(raw['segments']) + 1} of {SEGMENTS} "
                               f"(the log has {len(raw['segments'])} 'segment' lines)")
        if raw["final"] is None:
            raise CompareError("empty timing samples: the log has no final 'V3 median_ms=' line")
        fin = raw["final"]
        if not (fin["median_ms"] > 0 and fin["p95_ms"] > 0) or any(s["p95_ms"] <= 0 for s in raw["segments"]):
            raise CompareError("empty timing samples: a median or p95 is zero")
        run.update(median_ms=fin["median_ms"], p95_ms=fin["p95_ms"], segments=raw["segments"][:SEGMENTS],
                   worst_segment_p95_ms=max(s["p95_ms"] for s in raw["segments"][:SEGMENTS]),
                   static_mb=fin["static_bytes"] / 1e6, video_mb=fin["video_bytes"] / 1e6)
    else:
        run.update(video_facts(frames_dir, status, resolution))
    return run


# --- one pass directory ------------------------------------------------------------------------------------------

def run_key(route: str, stage: int) -> str:
    return f"{route}-s{stage}"


def run_paths(pass_dir: str, kind: str, key: str) -> dict:
    return {"log": os.path.join(pass_dir, kind, f"{key}.log"), "status": os.path.join(pass_dir, kind, f"{key}.run.json"),
            "frames": os.path.join(pass_dir, kind, key)}


def read_json(path: str):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def load_pass(pass_dir: str) -> dict:
    """Parse a saved pass. Each run is {'ok': record} or {'error': reason}; only a missing pass.json raises."""
    meta_path = os.path.join(pass_dir, "pass.json")
    if not os.path.isfile(meta_path):
        raise CompareError(f"{pass_dir} is not a pass directory (no pass.json)")
    meta = read_json(meta_path)
    runs = {}
    for kind in meta["kinds"]:
        for route in meta["routes"]:
            for stage in meta["stages"]:
                key = run_key(route, stage)
                p = run_paths(pass_dir, kind, key)
                entry = {"kind": kind, "route": route, "stage": stage, "key": key, "paths": p}
                try:
                    if not os.path.isfile(p["log"]):
                        raise CompareError(f"missing run: no log at {p['log']}")
                    status = read_json(p["status"]) if os.path.isfile(p["status"]) else None
                    with open(p["log"], encoding="utf-8", errors="replace") as f:
                        raw = parse_log(f.read())
                    entry["ok"] = check_run(raw, kind, route, status, p["frames"] if kind == "video" else None,
                                            parse_resolution(meta.get("resolution", "")))
                    entry["ok"]["stage"] = stage
                    entry["wall_s"] = status.get("wall_s") if status else None
                except CompareError as e:
                    entry["error"] = str(e)
                runs[(kind, key)] = entry
    check_routes(runs)
    p = {"dir": pass_dir, "meta": meta, "runs": runs}
    p["adapter"] = pass_adapter(p)
    return p


def check_routes(runs: dict) -> None:
    """One route is one course: every good run of it, timed or recorded, at any stage, reports one length."""
    seen = {}
    for entry in runs.values():
        if "ok" not in entry:
            continue
        length = entry["ok"]["length"]
        first = seen.setdefault(entry["route"], (entry["key"], entry["kind"], length))
        if abs(first[2] - length) > LENGTH_TOL_M:
            entry.pop("ok")
            entry["error"] = (f"route mismatch: {entry['route']} is {length:.2f} m here but {first[2]:.2f} m in "
                              f"{first[1]}/{first[0]}")


def pass_errors(p: dict) -> list:
    return [f"{kind}/{key}: {e['error']}" for (kind, key), e in p["runs"].items() if "error" in e]


# --- comparing two runs ------------------------------------------------------------------------------------------

def delta(a: float, b: float) -> dict:
    return {"a": a, "b": b, "delta": b - a, "pct": (b - a) / a * 100 if a else None}


def compare_runs(a: dict, b: dict) -> dict:
    """B against A, for two runs of one route. Frame times and route drift come out apart: a drifted route is
    a different ride, and its frame times answer another question."""
    if abs(a["length"] - b["length"]) > LENGTH_TOL_M:
        raise CompareError(f"route mismatch: course length {a['length']:.2f} m against {b['length']:.2f} m")
    samples = []
    for ta, tb in zip(a["ticks"], b["ticks"]):
        if abs(ta["tick"] - tb["tick"]) > TICK_TOL:
            raise CompareError(f"samples are not like for like: tick {ta['tick']} against {tb['tick']}")
        samples.append({"tick": ta["tick"], "tick_b": tb["tick"], "s_a": ta["s"], "s_b": tb["s"], "ds": tb["s"] - ta["s"],
                        "pos_a": ta["pos"], "pos_b": tb["pos"], "dpos": math.dist(ta["pos"], tb["pos"])})
    out = {"route": a["route"], "samples": samples,
           "drift": {"max_ds_m": max(abs(s["ds"]) for s in samples), "max_dpos_m": max(s["dpos"] for s in samples)}}
    if "median_ms" in a and "median_ms" in b:
        out["frame_time"] = {k: delta(a[k], b[k]) for k in
                             ("median_ms", "p95_ms", "worst_segment_p95_ms", "load_ms", "static_mb", "video_mb")}
    return out


def drift_flag(cmp: dict, max_drift: float) -> bool:
    return cmp["drift"]["max_dpos_m"] > max_drift


def stage_comparisons(p: dict) -> list:
    """Within one pass, each route's highest stage against its stage 0, timed and recorded."""
    out = []
    for kind in p["meta"]["kinds"]:
        for route in p["meta"]["routes"]:
            stages = sorted(p["meta"]["stages"])
            if len(stages) < 2:
                continue
            a, b = p["runs"][(kind, run_key(route, stages[0]))], p["runs"][(kind, run_key(route, stages[-1]))]
            if "ok" in a and "ok" in b:
                out.append({"kind": kind, "route": route, "a": a["key"], "b": b["key"], **compare_runs(a["ok"], b["ok"])})
    return out


def timed_vs_video(p: dict) -> list:
    """The same ride timed and recorded must be at the same place at each checkpoint, within one tick."""
    out = []
    if set(p["meta"]["kinds"]) != set(KINDS):
        return out
    for route in p["meta"]["routes"]:
        for stage in p["meta"]["stages"]:
            key = run_key(route, stage)
            t, v = p["runs"][("timing", key)], p["runs"][("video", key)]
            if "ok" in t and "ok" in v:
                out.append({"route": route, "key": key, **compare_runs(t["ok"], v["ok"])})
    return out


def compare_passes(a: dict, b: dict, allow_mixed: bool = False) -> dict:
    """Candidate pass B against baseline A, run for run. Raises CompareError when they can't be compared."""
    for label, p in (("A", a), ("B", b)):
        errs = pass_errors(p)
        if errs:
            raise CompareError(f"pass {label} ({p['dir']}) has failed runs: " + "; ".join(errs))
    ma, mb = a["meta"], b["meta"]
    if not allow_mixed:
        for field in ("production", "preset", "light", "resolution", "window"):
            if ma.get(field) != mb.get(field):
                raise CompareError(f"passes differ in {field}: {ma.get(field)!r} against {mb.get(field)!r} "
                                   f"(--allow-mixed compares them anyway)")
    if set(a["runs"]) != set(b["runs"]):
        only_a = sorted("/".join(k) for k in set(a["runs"]) - set(b["runs"]))
        only_b = sorted("/".join(k) for k in set(b["runs"]) - set(a["runs"]))
        raise CompareError(f"the passes ran different things: only in A: {only_a or '-'}; only in B: {only_b or '-'}")
    notes = []
    if a["adapter"] != b["adapter"]:
        notes.append(f"different adapters ({a['adapter']!r} against {b['adapter']!r}): frame times are not comparable")
    runs = []
    for (kind, key), ea in sorted(a["runs"].items()):
        eb = b["runs"][(kind, key)]
        sa, sb = ea["ok"].get("frame_size"), eb["ok"].get("frame_size")
        if sa and sb and sa != sb:
            what = f"{kind}/{key} frames are {sa[0]}x{sa[1]} in A and {sb[0]}x{sb[1]} in B"
            if not allow_mixed:
                raise CompareError(f"{what}: the views can't be set side by side (--allow-mixed compares them anyway)")
            notes.append(f"{what}: the views are not comparable")
        runs.append({"kind": kind, "key": key, **compare_runs(ea["ok"], eb["ok"])})
    return {"a": a["dir"], "b": b["dir"], "notes": notes, "runs": runs}


# --- report ------------------------------------------------------------------------------------------------------

def f3(x) -> str:
    return "-" if x is None else f"{x:.3f}"


def fd(d: dict, unit: str = "") -> str:
    pct = "" if d["pct"] is None else f" ({d['pct']:+.1f} %)"
    return f"{d['a']:.3f} -> {d['b']:.3f}{unit}, {d['delta']:+.3f}{pct}"


def pass_adapter(p: dict) -> str:
    for kind in ("timing", "video"):
        for entry in p["runs"].values():
            if entry["kind"] == kind and "ok" in entry:
                return entry["ok"]["adapter"]
    return "unknown"


def sample_table(cmp: dict, a_label: str, b_label: str) -> list:
    lines = [f"| tick | s {a_label} (m) | s {b_label} (m) | drift in s (m) | drift in position (m) | position {a_label} |",
             "|---:|---:|---:|---:|---:|---|"]
    for s in cmp["samples"]:
        tick = str(s["tick"]) if s["tick"] == s["tick_b"] else f"{s['tick']}/{s['tick_b']}"
        lines.append(f"| {tick} | {s['s_a']:.2f} | {s['s_b']:.2f} | {s['ds']:+.3f} | {s['dpos']:.2f} | "
                     f"({', '.join(f'{c:.2f}' for c in s['pos_a'])}) |")
    return lines


def render_pass(p: dict, max_drift: float) -> str:
    m = p["meta"]
    lines = ["# V3 descent pass", "",
             f"- commit `{m['commit']}`{' (dirty tree)' if m.get('dirty') else ''}; Godot {m.get('godot_version', '?')}",
             f"- adapter: {p['adapter']}; {m.get('platform', '')}",
             f"- preset {m['preset']}, light {m['light']}, {m['resolution']}"
             f"{', SKIATTLE_WINDOW=' + m['window'] if m.get('window') else ''}, "
             f"{'production (stage 0, no V3 layers)' if m.get('production') else 'V3 stages ' + ', '.join(map(str, m['stages']))}",
             f"- routes: {', '.join(ROUTES[r] for r in m['routes'])}", f"- pass folder: `{p['dir']}`", ""]
    errs = pass_errors(p)
    if errs:
        lines += ["## FAILED runs", ""] + [f"- {e}" for e in errs] + [""]
    timed = [e for (k, _), e in sorted(p["runs"].items()) if k == "timing" and "ok" in e]
    if timed:
        lines += ["## Timing (uncaptured, real time)", "",
                  "| run | load ms | median ms | p95 ms | worst 10 s p95 ms | static MB | video MB |", "|---|---:|---:|---:|---:|---:|---:|"]
        for e in timed:
            r = e["ok"]
            lines.append(f"| {e['key']} | {r['load_ms']} | {f3(r['median_ms'])} | {f3(r['p95_ms'])} | "
                         f"{f3(r['worst_segment_p95_ms'])} | {r['static_mb']:.1f} | {r['video_mb']:.1f} |")
        lines.append("")
    vids = [e for (k, _), e in sorted(p["runs"].items()) if k == "video" and "ok" in e]
    if vids:
        lines += [f"## Recording (fixed {FIXED_FPS} fps)", "", "| run | frames | frame size | folder |", "|---|---:|---|---|"]
        for e in vids:
            r = e["ok"]
            size = "x".join(map(str, r["frame_size"])) if r.get("frame_size") else "unknown"
            n = f"{r['frames']:,}" + (" (from run metadata, frames folder absent)" if r.get("frames_source") == "metadata" else "")
            lines.append(f"| {e['key']} | {n} | {size} | `{r['frames_dir']}` |")
        lines.append("")
    for c in stage_comparisons(p):
        if c["kind"] == "timing":
            ft = c["frame_time"]
            lines += [f"## {ROUTES[c['route']]}: {c['b']} against {c['a']} (timing)", "",
                      f"- median ms {fd(ft['median_ms'])}", f"- p95 ms {fd(ft['p95_ms'])}",
                      f"- worst 10 s p95 ms {fd(ft['worst_segment_p95_ms'])}", f"- static MB {fd(ft['static_mb'])}; "
                      f"video MB {fd(ft['video_mb'])}", f"- route drift (kept apart from the frame times): "
                      f"{drift_text(c, max_drift)}", ""]
        else:
            lines += [f"## {ROUTES[c['route']]}: {c['b']} against {c['a']} (recorded)", "",
                      f"- route drift: {drift_text(c, max_drift)}", ""]
        lines += sample_table(c, c["a"], c["b"]) + [""]
    for c in timed_vs_video(p):
        lines += [f"## {ROUTES[c['route']]}: {c['key']} timed against recorded", "", f"- route drift: {drift_text(c, max_drift)}", ""]
        lines += sample_table(c, "timed", "recorded") + [""]
    if p["runs"]:
        lines += ["## Capture paths", ""]
        for (kind, key), e in sorted(p["runs"].items()):
            lines.append(f"- {kind} {key}: log `{e['paths']['log']}`" + (f", frames `{e['paths']['frames']}`" if kind == "video" else ""))
        lines.append("")
    return "\n".join(lines)


def drift_text(c: dict, max_drift: float) -> str:
    d = c["drift"]
    flag = "DRIFT: " if drift_flag(c, max_drift) else "none past the limit: "
    return f"{flag}at most {d['max_dpos_m']:.2f} m in position and {d['max_ds_m']:.3f} m along the line over {len(c['samples'])} samples (limit {max_drift:g} m)"


def render_compare(c: dict, max_drift: float) -> str:
    lines = ["# V3 pass comparison", "", f"- A (baseline): `{c['a']}`", f"- B (candidate): `{c['b']}`", ""]
    lines += [f"- NOTE: {n}" for n in c["notes"]] + ([""] if c["notes"] else [])
    for r in c["runs"]:
        lines += [f"## {r['kind']} {r['key']}", ""]
        if "frame_time" in r:
            ft = r["frame_time"]
            lines += [f"- median ms {fd(ft['median_ms'])}", f"- p95 ms {fd(ft['p95_ms'])}", f"- worst 10 s p95 ms {fd(ft['worst_segment_p95_ms'])}",
                      f"- load ms {fd(ft['load_ms'])}", f"- static MB {fd(ft['static_mb'])}; video MB {fd(ft['video_mb'])}"]
        lines += [f"- route drift (separate from the frame times): {drift_text(r, max_drift)}", ""]
        lines += sample_table(r, "A", "B") + [""]
    return "\n".join(lines)


# --- running -----------------------------------------------------------------------------------------------------

def find_godot(explicit: str | None) -> str:
    """--godot, else $GODOT, else what tools/godot.sh looks for."""
    for c in (explicit, os.environ.get("GODOT")):
        if c:
            return c
    for c in ("godot", "/Applications/Godot_mono.app/Contents/MacOS/Godot", "/Applications/Godot.app/Contents/MacOS/Godot"):
        found = shutil.which(c) or (c if os.path.isfile(c) and os.access(c, os.X_OK) else None)
        if found:
            return found
    raise CompareError("no Godot found: pass --godot PATH or set GODOT")


def git(*args: str) -> str:
    try:
        return subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, check=True).stdout.strip()
    except (OSError, subprocess.CalledProcessError):
        return ""


def inside(path: str, folder: str) -> bool:
    try:
        return os.path.commonpath([os.path.realpath(path), os.path.realpath(folder)]) == os.path.realpath(folder)
    except ValueError:  # another drive on Windows
        return False


def claim_out_dir(out: str) -> None:
    """A pass directory is written once. Refuse one that exists with anything in it, and a spot inside git."""
    if os.path.exists(out) and (not os.path.isdir(out) or os.listdir(out)):
        raise CompareError(f"refusing to overwrite {out}: it exists and is not empty (give --out a new folder)")
    if inside(out, ROOT):
        ignored = subprocess.run(["git", "check-ignore", "-q", os.path.relpath(os.path.realpath(out), ROOT)], cwd=ROOT).returncode == 0
        if not ignored:
            raise CompareError(f"{out} is inside the checkout and not ignored by git: keep raw captures outside it")
    os.makedirs(out, exist_ok=True)


def godot_version(godot: str) -> str:
    try:
        return subprocess.run([godot, "--version"], capture_output=True, text=True, timeout=30).stdout.strip() or "unknown"
    except (OSError, subprocess.SubprocessError):
        return "unknown"


def descent_command(godot: str, kind: str, route: str, stage: int, light: str | None, resolution: str) -> list:
    cmd = [godot, "--path", os.path.join(ROOT, "game"), "--resolution", resolution]
    if kind == "video":
        cmd += ["--fixed-fps", str(FIXED_FPS)]
    cmd += ["-s", "res://v3/descent.gd", "--", f"stage={stage}"]
    if route == "interlaken":
        cmd.append("carve")
    if light in ("morning", "overcast"):
        cmd.append(light)
    return cmd


def stop_tree(proc: subprocess.Popen, force: bool) -> None:
    """Stop Godot and everything it started. POSIX: the process group (SIGTERM first unless force, SIGKILL after 5 s).
    Windows: taskkill /T /F on the process tree, and proc.kill() if taskkill is missing or fails."""
    if IS_WINDOWS:
        try:
            done = subprocess.run(["taskkill", "/T", "/F", "/PID", str(proc.pid)], capture_output=True, timeout=30)
            if done.returncode == 0:
                return
        except (OSError, subprocess.SubprocessError):
            pass
        try:
            proc.kill()
        except OSError:
            pass
        return
    try:
        os.killpg(proc.pid, signal.SIGKILL if force else signal.SIGTERM)
        if not force:
            try:
                proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                os.killpg(proc.pid, signal.SIGKILL)
    except OSError:
        pass


def write_status(path: str, status: dict) -> None:
    with open(path, "w", encoding="utf-8") as f:
        json.dump(status, f, indent=1)


def run_one(cmd: list, env: dict, log_path: str, status_path: str, timeout: float) -> dict:
    """Run Godot in its own process group, log everything, and stop the whole tree on a timeout or a Ctrl-C."""
    t0 = time.monotonic()
    timed_out = interrupted = False
    kwargs = {"creationflags": getattr(subprocess, "CREATE_NEW_PROCESS_GROUP", 0)} if IS_WINDOWS else {"start_new_session": True}
    with open(log_path, "wb") as log:
        proc = subprocess.Popen(cmd, cwd=ROOT, env=env, stdout=log, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, **kwargs)
        try:
            code = proc.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            timed_out = True
            stop_tree(proc, force=True)
            code = proc.wait()
        except KeyboardInterrupt:  # the child has its own group, so Ctrl-C never reaches it: stop it, then go on up
            interrupted = True
            stop_tree(proc, force=False)
            code = proc.wait()
    status = {"cmd": cmd, "exit_code": code, "timed_out": timed_out, "timeout_s": timeout, "wall_s": round(time.monotonic() - t0, 1)}
    if interrupted:
        status["interrupted"] = True
    write_status(status_path, status)
    if interrupted:
        raise KeyboardInterrupt
    return status


def parse_stages(text: str) -> list:
    try:
        stages = sorted({int(s) for s in text.split(",") if s.strip()})
    except ValueError:
        raise CompareError(f"--stages {text!r} is not a comma-separated list of numbers from 0 to 5") from None
    if not stages or any(not 0 <= s <= 5 for s in stages):
        raise CompareError(f"--stages {text!r} needs numbers from 0 to 5")
    return stages


def check_godot(godot: str) -> str:
    """The Godot to run must exist and run, checked before a pass folder is claimed."""
    found = shutil.which(godot)
    if not found or os.path.isdir(found):
        raise CompareError(f"--godot {godot!r} is not an executable file (pass --godot PATH or set GODOT)")
    return godot


def run_pass(args) -> int:
    # Everything that can be wrong with the command line is checked before the pass folder is claimed.
    routes = [r.strip() for r in args.routes.split(",") if r.strip()]
    for r in routes:
        if r not in ROUTES:
            raise CompareError(f"unknown route {r!r}: choose from {', '.join(ROUTES)}")
    if not routes:
        raise CompareError("--routes needs a route: " + ", ".join(ROUTES))
    stages = [0] if args.production else parse_stages(args.stages)
    if args.preset not in PRESETS:
        raise CompareError(f"unknown preset {args.preset!r}: choose from {', '.join(PRESETS)}")
    resolution = parse_resolution(args.resolution)
    if resolution is None:
        raise CompareError(f"--resolution {args.resolution!r} is not WIDTHxHEIGHT")
    light = args.light or (None if args.production else "dusk")
    if light == "day" and not args.production:
        raise CompareError("--light day is the production look: game/v3/winter.gd takes dusk, morning or overcast "
                           "(use --production for day)")
    kinds = [k for k in KINDS if not ((k == "video" and (args.only_timing or args.skip_video)) or (k == "timing" and args.only_video))]
    godot = check_godot(find_godot(args.godot))
    commit = git("rev-parse", "HEAD")
    out = os.path.abspath(args.out or os.path.join(
        tempfile.gettempdir(), "v3_compare", f"{datetime.datetime.now():%Y%m%d-%H%M%S}-{commit[:7] or 'nogit'}"))
    claim_out_dir(out)
    window = os.environ.get("SKIATTLE_WINDOW") or None
    meta = {"schema": SCHEMA, "created": datetime.datetime.now().isoformat(timespec="seconds"), "commit": commit or "unknown",
            "dirty": bool(git("status", "--porcelain", "--untracked-files=no")), "preset": args.preset,
            "light": light or "preset default", "resolution": args.resolution, "window": window,
            "production": bool(args.production),
            "godot": godot, "godot_version": godot_version(godot), "platform": platform.platform(), "routes": routes,
            "stages": stages, "kinds": kinds, "fixed_fps": FIXED_FPS}
    with open(os.path.join(out, "pass.json"), "w", encoding="utf-8") as f:
        json.dump(meta, f, indent=1)
    for kind in kinds:
        os.makedirs(os.path.join(out, kind))
    plan = [(k, r, s) for k in kinds for r in routes for s in stages]
    print(f"v3_compare: {len(plan)} runs into {out} (commit {meta['commit'][:9]}, {args.preset}, light {meta['light']})", flush=True)
    if os.environ.get("SKIATTLE_LIGHT") and not light:
        print(f"v3_compare: ignoring SKIATTLE_LIGHT={os.environ['SKIATTLE_LIGHT']} from the environment; "
              f"pass --light to set one", flush=True)
    t_all = time.monotonic()
    failed = False
    for i, (kind, route, stage) in enumerate(plan, 1):
        key = run_key(route, stage)
        p = run_paths(out, kind, key)
        env = dict(os.environ, SKIATTLE_PRESET=args.preset)
        env.pop("V3_FRAMES", None)
        env.pop("SKIATTLE_LIGHT", None)  # only --light (or a V3 stage's dusk) sets the light, never the caller's shell
        if light:
            env["SKIATTLE_LIGHT"] = light
        if kind == "video":
            env["V3_FRAMES"] = p["frames"]
        timeout = args.timeout if args.timeout else (900 if kind == "video" else 300)
        print(f"[{i}/{len(plan)}] {kind} {key} ...", flush=True)
        status = run_one(descent_command(godot, kind, route, stage, light, args.resolution), env, p["log"], p["status"], timeout)
        try:
            with open(p["log"], encoding="utf-8", errors="replace") as f:
                run = check_run(parse_log(f.read()), kind, route, status, p["frames"] if kind == "video" else None, resolution)
            if kind == "video":  # keep what was verified here, for a copy of the pass that leaves the frames behind
                status.update(frame_count=run["frames"], frame_size=run["frame_size"])
                write_status(p["status"], status)
            print(f"[{i}/{len(plan)}] {kind} {key} ok in {status['wall_s']:.1f} s", flush=True)
        except CompareError as e:
            failed = True
            print(f"[{i}/{len(plan)}] {kind} {key} FAILED in {status['wall_s']:.1f} s: {e} (log {p['log']})", file=sys.stderr, flush=True)
            if not args.keep_going:
                break
    print(f"v3_compare: total runtime {time.monotonic() - t_all:.1f} s", flush=True)
    return finish_report(out, args.max_drift, failed, args.fail_on_drift)


def finish_report(pass_dir: str, max_drift: float, failed: bool, fail_on_drift: bool) -> int:
    p = load_pass(pass_dir)
    text = render_pass(p, max_drift)
    for name, content in (("report.md", text + "\n"), ("report.json", json.dumps(summary_json(p, max_drift), indent=1) + "\n")):
        with open(os.path.join(pass_dir, name), "w", encoding="utf-8") as f:
            f.write(content)
    print(text)
    print(f"v3_compare: report in {os.path.join(pass_dir, 'report.md')}")
    drifted = any(drift_flag(c, max_drift) for c in stage_comparisons(p) + timed_vs_video(p))
    if drifted:
        print("v3_compare: route drift past the limit (see DRIFT above)", file=sys.stderr)
    return 1 if (failed or pass_errors(p) or (drifted and fail_on_drift)) else 0


def summary_json(p: dict, max_drift: float) -> dict:
    return {"meta": p["meta"], "dir": p["dir"],
            "runs": {f"{k}/{key}": ({"error": e["error"]} if "error" in e else e["ok"]) for (k, key), e in sorted(p["runs"].items())},
            "stage_comparisons": stage_comparisons(p), "timed_vs_video": timed_vs_video(p), "max_drift_m": max_drift}


# --- command line ------------------------------------------------------------------------------------------------

def build_parser() -> argparse.ArgumentParser:
    ap = argparse.ArgumentParser(prog="v3_compare.py", description=__doc__.split("\n\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    r = sub.add_parser("run", help="run the descents and report (default)")
    r.add_argument("--light", choices=LIGHTS, help="V3 stages: dusk (default), morning, overcast; --production: also day, "
                   "sent as SKIATTLE_LIGHT (an inherited SKIATTLE_LIGHT is dropped)")
    r.add_argument("--out", help="a new pass folder (default: timestamped under the temp directory)")
    r.add_argument("--godot", help="Godot binary (default: $GODOT, then what tools/godot.sh finds)")
    r.add_argument("--preset", default="high", help="SKIATTLE_PRESET: low, medium, high (default) or ultra")
    r.add_argument("--routes", default="james,interlaken", help="james, interlaken or both (default)")
    r.add_argument("--stages", default="0,5", help="V3 stages to run (default 0,5)")
    r.add_argument("--resolution", default="1920x1080")
    r.add_argument("--production", action="store_true",
                   help="stage 0 only: production seattle.tscn without v3/winter.gd, for before-and-after benchmarks")
    g = r.add_mutually_exclusive_group()
    g.add_argument("--only-timing", action="store_true", help="uncaptured real-time runs only")
    g.add_argument("--only-video", action="store_true", help="fixed 30 fps recordings only")
    g.add_argument("--skip-video", action="store_true", help="same as --only-timing")
    r.add_argument("--timeout", type=float, help="seconds per run (default 300 timing, 900 video)")
    r.add_argument("--keep-going", action="store_true", help="run on past a failed run")
    r.add_argument("--max-drift", type=float, default=DRIFT_M, help=f"metres of position drift flagged as DRIFT (default {DRIFT_M:g})")
    r.add_argument("--fail-on-drift", action="store_true", help="exit 1 when a comparison drifts past --max-drift")
    s = sub.add_parser("report", help="summarise one saved pass, offline")
    s.add_argument("dir")
    s.add_argument("--max-drift", type=float, default=DRIFT_M)
    s.add_argument("--fail-on-drift", action="store_true")
    c = sub.add_parser("compare", help="compare a candidate pass B against a baseline pass A, offline")
    c.add_argument("a", metavar="DIR_A")
    c.add_argument("b", metavar="DIR_B")
    c.add_argument("--max-drift", type=float, default=DRIFT_M)
    c.add_argument("--fail-on-drift", action="store_true")
    c.add_argument("--allow-mixed", action="store_true", help="compare passes of different preset, light, resolution or production")
    c.add_argument("--report", help="also write the comparison to this new file")
    return ap


def normalise(argv: list) -> list:
    if "--compare" in argv:  # the flag form of the subcommand
        argv = ["compare"] + [a for a in argv if a != "--compare"]
    if argv and argv[0] not in ("run", "report", "compare", "-h", "--help"):
        argv = ["run"] + argv
    return argv or ["run"]


def main(argv: list | None = None) -> int:
    args = build_parser().parse_args(normalise(list(sys.argv[1:] if argv is None else argv)))
    try:
        if args.cmd == "run":
            return run_pass(args)
        if args.cmd == "report":
            return finish_existing(args)
        a, b = load_pass(args.a), load_pass(args.b)
        cmp = compare_passes(a, b, args.allow_mixed)
        text = render_compare(cmp, args.max_drift)
        if args.report:
            if os.path.exists(args.report):
                raise CompareError(f"refusing to overwrite {args.report}")
            with open(args.report, "w", encoding="utf-8") as f:
                f.write(text + "\n")
        print(text)
        drifted = any(drift_flag(r, args.max_drift) for r in cmp["runs"])
        if drifted:
            print("v3_compare: route drift past the limit (see DRIFT above)", file=sys.stderr)
        return 1 if args.fail_on_drift and drifted else 0
    except CompareError as e:
        print(f"v3_compare: FAILED: {e}", file=sys.stderr)
        return 1
    except KeyboardInterrupt:
        print("v3_compare: interrupted; Godot was stopped (the pass folder keeps what ran)", file=sys.stderr)
        return 130
    except (OSError, ValueError, KeyError) as e:
        print(f"v3_compare: cannot {'run' if args.cmd == 'run' else 'read the pass'}: {e}", file=sys.stderr)
        return 1


def finish_existing(args) -> int:
    p = load_pass(args.dir)
    print(render_pass(p, args.max_drift))
    drifted = any(drift_flag(c, args.max_drift) for c in stage_comparisons(p) + timed_vs_video(p))
    if drifted:
        print("v3_compare: route drift past the limit (see DRIFT above)", file=sys.stderr)
    return 1 if (pass_errors(p) or (drifted and args.fail_on_drift)) else 0


if __name__ == "__main__":
    sys.exit(main())
