#!/usr/bin/env python3
"""Compare headless ride results and full-precision traces across runs.

Usage:
    tools/ride_compare.py <dir-a> <dir-b>            Compare matching <area>_<rider>.json files.
    tools/ride_compare.py <a.json> <b.json>          Compare two ride_test_out JSON files.
    tools/ride_compare.py --trace <a.trace> <b.trace>
                                                     Find each run's first differing trace tick.
    tools/ride_compare.py --orders <dir>             Compare standalone runs against ordered runs.
    tools/ride_compare.py --margins <path> ...       List runs within 10% of any test limit.

Exit codes:
    0  Nothing changed (or --margins found readable results).
    1  At least one run or limit changed.
    2  Missing input file or invalid arguments.

Wall-clock time (wall_s) is ignored because it varies with machine load. Trace files
store one row per second plus a SHA-256 over every tick, so two runs can differ in the
tick hash alone when they diverge and reconverge between sampled rows.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
IGNORED = {"wall_s"}
# Fields test_runs.gd added later, compared only when both files have them, so a run that rode the same reads the same
# against a file written before them: each skim's speeds (task T5).
ADDED = {"skims"}
# Fields made from the others (test_runs.gd's _report_margins), so they are compared as margins, not field by field.
DERIVED = {"margins", "closest"}
CLOSE = 0.1  # a margin under this share of its limit is close to it (task I11)
# Each margin's name in a line, and its unit (test_runs.gd's _report_margins); a key not here reads as itself.
MARGINS = {"time_s": ("time", "s"), "offset_m": ("off the line", "m"), "stuck_s": ("stuck", "s"),
           "hit_ms": ("worst hit", "m/s"), "efh_m": ("landing", "m EFH"), "start_efh_m": ("first 50 m's landing", "m EFH")}


def load_results(path):
    """Load a ride_test_out JSON array and index it by course name."""
    with open(path) as f:
        return {r["name"]: r for r in json.load(f)}


def describe(key, old, new):
    """Format a single changed result field as an old -> new summary."""
    if isinstance(old, list) and isinstance(new, list):
        return f"{key} {len(old)} -> {len(new)}" if len(old) != len(new) else f"{key} changed"
    if isinstance(old, (int, float)) and isinstance(new, (int, float)) and (isinstance(old, float) or isinstance(new, float)):
        return f"{key} {old:.2f} -> {new:.2f}"
    return f"{key} {old} -> {new}"


def margin_name(key):
    """Return the display label and unit string for a margin key."""
    return MARGINS.get(key, (key, ""))


def close_margins(results):
    """Return (run_name, key, margin) tuples within CLOSE of their limit without exceeding it."""
    return [(name, key, m) for name, r in results.items() for key, m in r.get("margins", {}).items()
            if 0.0 <= m["margin"] < CLOSE * m["limit"]]


def close_line(name, key, m):
    """Format a single close-margin entry for terminal output."""
    what, unit = margin_name(key)
    at = f" at {m['at_m']:.0f} m" if "at_m" in m else ""
    return f"{name}, {what} {m['value']:.2f} of {m['limit']:.1f} {unit}{at} ({m['margin']:.2f} left, {100 * m['margin'] / m['limit']:.0f} %)"


def halved_margins(a, b):
    """Return formatted lines for positive margins in a that shrank by more than half in b."""
    lines = []
    for name, old in a.items():
        new_margins = b.get(name, {}).get("margins", {})
        for key, m in old.get("margins", {}).items():
            n = new_margins.get(key)
            if n is not None and m["margin"] > 0.0 and n["margin"] < m["margin"] / 2.0:
                what, unit = margin_name(key)
                at = f" at {n['at_m']:.0f} m" if "at_m" in n else ""
                lines.append(f"{name}, {what} {m['value']:.2f} -> {n['value']:.2f} of {n['limit']:.1f} {unit}{at} "
                             f"({m['margin']:.2f} -> {n['margin']:.2f} left)")
    return lines


def limits_moved(old, new):
    """Return formatted descriptions for any margin limit whose threshold changed between runs."""
    a, b = old.get("margins", {}), new.get("margins", {})
    return [f"{margin_name(k)[0]} limit {a[k]['limit']:.2f} -> {b[k]['limit']:.2f}"
            for k in a if k in b and a[k]["limit"] != b[k]["limit"]]


def compare_results(label, path_a, path_b):
    """Compare two result files, print summary and diffs, and return the count of changed runs."""
    a, b = load_results(path_a), load_results(path_b)
    moved, same = [], 0
    for name, old in a.items():
        new = b.get(name)
        if new is None:
            moved.append(f"{name}: gone")
            continue
        keys = [k for k in sorted(set(old) | set(new)) if k not in IGNORED | DERIVED and old.get(k) != new.get(k)
                and not (k in ADDED and (k not in old or k not in new))]
        limits = limits_moved(old, new)
        if not keys and not limits:
            same += 1
            continue
        flip = ""
        if old.get("pass") != new.get("pass"):
            flip = "NOW PASSES, " if new.get("pass") else "NOW FAILS, "
        moved.append(f"{name}: {flip}" + ", ".join([describe(k, old.get(k), new.get(k)) for k in keys if k != "pass"]
                                                   + limits))
    moved += [f"{name}: new" for name in b if name not in a]
    pass_a = sum(bool(r.get("pass")) for r in a.values())
    pass_b = sum(bool(r.get("pass")) for r in b.values())
    falls_a = sum(len(r.get("falls", [])) for r in a.values())
    falls_b = sum(len(r.get("falls", [])) for r in b.values())
    print(f"{label}: {pass_a}/{len(a)} pass -> {pass_b}/{len(b)}, falls {falls_a} -> {falls_b}; "
          f"{same} same, {len(moved)} moved")
    for line in moved:
        print("  " + line)
    for line in [close_line(*c) for c in close_margins(b)]:
        print(f"  within {100 * CLOSE:.0f} % of a limit: {line}")
    for line in halved_margins(a, b):
        print(f"  margin halved: {line}")
    return len(moved)


def is_results(path):
    """Return True if path contains a JSON list of named ride results."""
    try:
        with open(path) as f:
            data = json.load(f)
    except (OSError, ValueError):
        return False
    return isinstance(data, list) and all(isinstance(r, dict) and "name" in r for r in data)


def list_margins(paths):
    """Print runs within CLOSE of any limit across the given result files or directories."""
    missing = [p for p in paths if not Path(p).exists()]
    files = [f for p in map(Path, paths) for f in (sorted(p.glob("*.json")) if p.is_dir() else [p])]
    files = [f for f in files if is_results(f)]
    if missing or not files:
        print(f"ride_compare: no {missing[0] if missing else 'results files in ' + ' '.join(paths)}", file=sys.stderr)
        return 2
    read = 0
    for path in files:
        results = load_results(path)
        if not any("margins" in r for r in results.values()):
            print(f"{path}: no margins (written before test_runs.gd reported them, task I11)")
            continue
        read += 1
        close = close_margins(results)
        print(f"{path}: {len({name for name, _, _ in close})} of {len(results)} runs within {100 * CLOSE:.0f} % of a limit")
        for c in close:
            print("  " + close_line(*c))
    return 0 if read else 2


def trace_fields():
    """Read trace column names directly from game/tools/test_runs.gd so they stay in sync."""
    src = (ROOT / "game/tools/test_runs.gd").read_text()
    names = []
    for const in ("TRACE_FIELDS", "TRACE_LOGS"):
        names += re.findall(r'"(\w+)"', re.search(const + r" := \[(.*?)\]", src, re.S).group(1))
    return names


def read_trace(path):
    """Parse a .trace file into a dict mapping run name to rows, sha256, and result JSON."""
    runs, name = {}, None
    with open(path) as f:
        for line in f:
            line = line.rstrip("\n")
            if line.startswith("run "):
                name = line[4:]
                runs[name] = {"rows": [], "sha": None, "result": None}
            elif name is None or line.startswith("done "):
                continue
            elif line.startswith("result "):
                runs[name]["result"] = line[7:]
            elif line.startswith("sha256 "):
                runs[name]["sha"] = line[7:]
            else:
                tick, row = line.split(" ", 1)
                runs[name]["rows"].append((int(tick), row))
    return runs


def first_parting(rows_a, rows_b, fields):
    """Describe the first tick where two trace row sequences diverge."""
    for (tick_a, a), (tick_b, b) in zip(rows_a, rows_b):
        if tick_a == tick_b and a == b:
            continue
        if tick_a != tick_b:
            return f"second rows at ticks {tick_a} and {tick_b}"
        row_a, row_b = json.loads(a), json.loads(b)
        if len(row_a) != len(fields) or len(row_b) != len(fields):
            return f"tick {tick_a}: rows of {len(row_a)} and {len(row_b)} columns, against {len(fields)} named in test_runs.gd"
        changed = [f"{n} {x} -> {y}" for n, x, y in zip(fields, row_a, row_b) if x != y]
        return f"tick {tick_a} ({tick_a / 60:.0f} s): " + "; ".join(changed)
    if len(rows_a) != len(rows_b):
        return f"one ride goes on: {len(rows_a)} and {len(rows_b)} rows"
    return "the seconds match, the tick hash doesn't: they differ between the rows"


def compare_traces(label, path_a, path_b):
    """Compare two trace files, print differing runs, and return the count of differences."""
    a, b = read_trace(path_a), read_trace(path_b)
    fields = trace_fields()
    moved = 0
    for name, run in a.items():
        other = b.get(name)
        if other is None:
            print(f"  {name}: gone")
            moved += 1
        elif run != other:
            print(f"  {name}: {first_parting(run['rows'], other['rows'], fields)}")
            moved += 1
    for name in b:
        if name not in a:
            print(f"  {name}: new")
            moved += 1
    print(f"{label}: {sum(run == b.get(name) for name, run in a.items())} of {len(a)} runs alike by trace")
    return moved


def result_line(run):
    """Format a run's outcome, elapsed time, and fall count for order-check reporting."""
    res = json.loads(run.get("result") or "{}")
    return f"{res.get('result', '?')} in {res.get('time_s', 0.0):.2f} s, {len(res.get('falls', []))} falls"


def compare_orders(folder):
    """Verify the run each *_from_*.trace rides first, in a fresh scene, rides the same in the rider's other traces."""
    fields = trace_fields()
    same, parted = 0, 0
    riders = {}
    for path in sorted(Path(folder).glob("*_from_*.trace")):
        riders.setdefault(path.name.split("_from_")[0], {})[path] = read_trace(path)
    if not riders:
        print(f"ride_compare: no *_from_*.trace in {folder}", file=sys.stderr)
        return 2
    for rider, traces in riders.items():
        if len(traces) < 2:
            print(f"ride_compare: only one {rider}_from_*.trace in {folder}", file=sys.stderr)
            return 2
        for path, runs in traces.items():
            name, alone = next(iter(runs.items()))
            parts = []
            for other, others in traces.items():
                if other == path:
                    continue
                after = others.get(name)
                if after is None or name == next(iter(others)):
                    print(f"ride_compare: {other.name} doesn't ride {name} after another run", file=sys.stderr)
                    return 2
                if after["sha"] == alone["sha"] and after["result"] == alone["result"]:
                    same += 1
                    continue
                parted += 1
                parts.append(f"  {other.stem}: {result_line(after)}; {first_parting(alone['rows'], after['rows'], fields)}")
            print(f"{rider} {name}: {result_line(alone)} alone, {'PARTS' if parts else 'the same'} after others in {len(traces) - 1} scenes")
            for line in parts:
                print(line[:600])
    print(f"ride_order: {same} of {same + parted} orders ride as the run does alone")
    return 1 if parted else 0


def main(args):
    """Dispatch CLI flags and return an exit status (0 ok, 1 diff, 2 usage/missing)."""
    if args[:1] == ["--orders"]:
        return compare_orders(args[1]) if len(args) == 2 else 2
    if args[:1] == ["--margins"]:
        return list_margins(args[1:]) if len(args) > 1 else 2
    trace = args[:1] == ["--trace"]
    args = args[1:] if trace else args
    if len(args) != 2:
        print(__doc__, file=sys.stderr)
        return 2
    a, b = map(Path, args)
    for p in (a, b):
        if not p.exists():
            print(f"ride_compare: no {p}", file=sys.stderr)
            return 2
    compare = compare_traces if trace else compare_results
    if a.is_file():
        return 1 if compare(a.stem, a, b) else 0
    moved, seen = 0, 0
    for path in sorted(a.glob("*.trace" if trace else "*.json")):
        other = b / path.name
        if not other.exists():
            print(f"{path.stem}: only in {a}")
            moved += 1
            continue
        seen += 1
        moved += compare(path.stem, path, other)
    if not seen:
        print(f"ride_compare: nothing to compare in {a}", file=sys.stderr)
        return 2
    return 1 if moved else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
