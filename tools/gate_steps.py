#!/usr/bin/env python3
"""The gate steps a diff can reach, and the one command that runs them.

    tools/gate_steps.py                  this checkout (commits and uncommitted changes) against origin/main
    tools/gate_steps.py --base REF       against another base; the diff is from merge-base(REF, HEAD)
    tools/gate_steps.py --files A B ...  for named paths instead of a diff
    tools/gate_steps.py --only           just the answer: a comma list for --only, "all", or "none"

It prints each changed file and the steps it reaches, then the command: `tools/validate.sh --only <steps>`,
the whole `tools/validate.sh`, or nothing to run. It is deterministic: the same tree and diff give the same
steps, in 0.3 s. It reads tools/validate.sh for the steps and each step's entry file, then follows what
each entry reads, in code only (a comment or docstring that names a file doesn't read it):

  - GDScript, scenes and resources: every res:// path (one built from a literal prefix, such as
    "res://riders/%s.tres" or "res://" + name, takes the whole directory), plus project.godot, its
    autoloads and game/addons for every step that runs Godot.
  - Shell and Python: every tracked path written in the file, a tracked directory written bare or as a
    glob (tasks/[A-Z]* takes every task file), a sibling named by its file name, and a sibling module imported.
  - A step that loads a generated scene or asset (game/seattle.tscn, game/resorts/, game/assets/...)
    reads what builds it: the scene builders (game/tools/build_scene.gd, build_resort_scene.gd) and all
    they load, and pipeline/. The `scenes` step, which checks those scenes against their inputs, runs too.
  - Steps that hand a file to each other through the gate's log directory run together
    (career_quit and career_after_quit, secrets and secrets_restart, sound, sound_off and sound_same).

It errs toward running more. tools/validate.sh reaches every step, unless only its comments change, which
reaches `tools` (it tests the gate's usage text). A game/ file no Godot step's closure reads takes every
Godot step, since it may be loaded by a name the analysis can't see; a .uid file reaches what its script
does. Anything else no step reads (a doc, a task note, a tool no step runs) reaches none.
"""
import argparse
import ast
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GATE = "tools/validate.sh"
GENERATED = re.compile(r"^game/(seattle\.tscn|resorts/|terrain_data/|assets/|manifest\.json|checkpoints\.json|captures\.json)")
GODOT_ALWAYS_DIRS = ("game/addons/",)
TEXT_EXT = {".gd", ".tscn", ".tres", ".gdshader", ".godot", ".cfg", ".json", ".sh", ".py", ".import", ".yml", ""}


def git(*args):
    return subprocess.run(["git", "-C", ROOT, *args], capture_output=True, text=True, check=True).stdout


def read(path):
    try:
        with open(os.path.join(ROOT, path), encoding="utf-8", errors="replace") as f:
            return f.read()
    except (FileNotFoundError, IsADirectoryError):
        return ""


tracked = sorted(set(git("ls-files").split("\n")) - {""})
tracked_set = set(tracked)
tracked_dirs = sorted({p.rsplit("/", 1)[0] + "/" for p in tracked if "/" in p}, key=len, reverse=True)
by_dir = {}
for p in tracked:
    by_dir.setdefault(os.path.dirname(p), {})[os.path.basename(p)] = p


def under(prefix):
    return [p for p in tracked if p.startswith(prefix)]


# ---------- the steps, from validate.sh ----------
def gate_steps():
    names = subprocess.run(["sh", GATE, "--list", "all"], cwd=ROOT, capture_output=True, text=True, check=True).stdout.split()
    src = read(GATE)
    funcs = dict(re.findall(r"^(\w+)\(\) \{.*?\n(.*?)^\}", src, re.M | re.S))
    templates = []  # (regex over step names, the text of its line, godot?)
    for line in src.splitlines():
        s = line.strip()
        m = re.match(r'run_godot\s+"?([^"\s]+)"?\s+\d+\s+(.*)', s)
        if m:
            templates.append((m.group(1), s, True))
            continue
        m = re.match(r'run_step\s+(\S+)\s+(.*)', s)
        if m:
            body = s + "\n" + funcs.get(m.group(2).split()[0], "")
            templates.append((m.group(1), body, False))
            continue
        m = re.match(r"run_resort\s", s)
        if m:
            templates.append(("runs_${key}_$rider", "res://tools/test_runs.gd " + funcs.get("run_resort", ""), True))
    # The tree probe runs inside the tree_collision loop, outside run_godot's line.
    probe = re.search(r"^.*tree_probe\.py.*$", src, re.M)
    steps = {}
    for name in names:
        for tpl, body, godot in templates:
            rx = "^" + re.sub(r"\\\$(?:\\\{)?\w+(?:\\\})?", ".+", re.escape(tpl)) + "$"
            if re.match(rx, name):
                text = body + ("\n" + probe.group(0) if probe and tpl.startswith("tree_collision") else "")
                steps[name] = {"text": text, "godot": godot}
                break
        else:
            sys.exit(f"gate_steps: {GATE} --list names {name}, and no run_godot, run_step or run_resort line makes it")
    return names, steps


# ---------- what a file reads ----------
_refs = {}


def refs(path, text=None):
    if text is None:
        if path not in _refs:
            _refs[path] = _refs_of(path, read(path))
        return _refs[path]
    return _refs_of(path, text)


def strip_comments(line):
    """A shell or GDScript line without its comment: from a # outside quotes to the end."""
    quote = None
    for i, c in enumerate(line):
        if quote:
            if c == quote:
                quote = None
        elif c in "'\"":
            quote = c
        elif c == "#" and (i == 0 or line[i - 1] in " \t;"):
            return line[:i]
    return line


def code_of(path, text):
    """The part of a file that can read another: Python's strings and imports without docstrings, other
    scripts without comments. A doc or comment that names a tool doesn't make the file read it."""
    ext = os.path.splitext(path)[1]
    if ext == ".py":
        try:
            tree = ast.parse(text)
        except SyntaxError:
            return "\n".join(strip_comments(l) for l in text.splitlines())
        docs = set()
        for node in ast.walk(tree):
            body = getattr(node, "body", None)
            if isinstance(body, list) and body and isinstance(body[0], ast.Expr) and isinstance(getattr(body[0], "value", None), ast.Constant):
                docs.add(id(body[0].value))
        parts = []
        for node in ast.walk(tree):
            if isinstance(node, ast.Constant) and isinstance(node.value, str) and id(node) not in docs:
                parts.append(node.value)
            elif isinstance(node, ast.Import):
                parts += ["import " + a.name for a in node.names]
            elif isinstance(node, ast.ImportFrom) and node.module and not node.level:
                parts.append("from " + node.module + " import")
        return "\n".join(parts)
    if ext in (".sh", ".gd", "") or path == "Makefile":
        return "\n".join(strip_comments(l) for l in text.splitlines())
    return text


def _refs_of(path, text):
    """(tracked paths read, path strings named, paths Godot loads by res://) for one file."""
    found, named, loads = set(), set(), set()
    ext = os.path.splitext(path)[1]
    text = code_of(path, text)
    for m in re.finditer(r"res://([A-Za-z0-9_./%-]*)(\S?\s*\+)?", text):
        p, joined = m.group(1), m.group(2)
        if p == "" and not joined:
            continue  # the project's root, as in globalize_path("res://"): a place, not a load
        if "%" in p or p.endswith("/") or p == "" or joined:
            prefix = "game/" + p.split("%", 1)[0].rsplit("/", 1)[0]
            prefix = prefix.rstrip("/") + "/"
            named.add(prefix)
            loads.add(prefix)
            found.update(under(prefix))
        else:
            q = "game/" + p
            named.add(q)
            loads.add(q)
            if q in tracked_set:
                found.add(q)
    if ext in (".sh", ".py", "") or path in ("Makefile",):
        for p in tracked:
            if "/" in p and p in text:
                found.add(p)
        for d in tracked_dirs:
            if re.search(r"(^|[\s'\"(=])" + re.escape(d) + r"(?=$|[\s'\"*\[{$)])", text, re.M):
                named.add(d)
                found.update(under(d))
        here = by_dir.get(os.path.dirname(path), {})
        for base, p in here.items():
            if p != path and re.search(r"(?<![\w.-])" + re.escape(base) + r"(?![\w.-])", text):
                found.add(p)
        if ext == ".py":
            for mod in re.findall(r"^(?:from|import)\s+([A-Za-z_]\w*)", text, re.M):
                p = here.get(mod + ".py")
                if p:
                    found.add(p)
    return found, named, loads


def closure(entry_text, godot, follow_generated=True):
    seen, named, loads, data = set(), set(), set(), False
    start, more, loaded = refs(GATE, entry_text)
    named |= more
    loads |= loaded
    todo = list(start)

    def engine():
        project = read("game/project.godot")
        return (["game/project.godot"] + under(GODOT_ALWAYS_DIRS[0])
                + ["game/" + p for p in re.findall(r'="\*?res://([^"]+)"', project)])

    if godot or loads:
        godot = True
        todo += engine()
    while todo:
        p = todo.pop()
        if p in seen:
            continue
        seen.add(p)
        if os.path.splitext(p)[1] not in TEXT_EXT or p == GATE:
            continue  # a step that runs the gate (test_tools.sh, with a stub Godot) reads its script, not its tests
        found, more, loaded = refs(p)
        named |= more
        loads |= loaded
        todo += [q for q in found if q not in seen]
        if loaded and not godot:  # a shell step that runs Godot, as ride_order.sh does
            godot = True
            todo += engine()
    # Generated scenes and data loaded through res:// bring in what builds them. A plain path to one
    # (test_tools.sh's fake manifest, a probe reading data/) is a file it reads, not a scene it rides.
    if follow_generated and any(GENERATED.match(n) for n in loads):
        data = True
        built, built_named = builders()
        seen |= built
        named |= built_named
    return seen, named, data, godot


_builders = None


def builders():
    """What makes the generated scenes and data: the scene builders and all they read, and pipeline/."""
    global _builders
    if _builders is None:
        _builders = (set(), set())
        entry = " ".join("res://tools/" + b for b in ("build_scene.gd", "build_resort_scene.gd"))
        seen, named, _, _ = closure(entry, True, follow_generated=False)
        _builders = (seen | set(under("pipeline/")), named)
    return _builders


# ---------- the diff ----------
def changed_files(base):
    mb = git("merge-base", base, "HEAD").strip()
    files = set(git("diff", "--name-only", mb).split()) | set(git("ls-files", "--others", "--exclude-standard").split())
    return mb, sorted(files)


def comments_only(path, mb):
    diff = git("diff", "-U0", mb, "--", path)
    lines = [l[1:] for l in diff.splitlines() if l[:1] in "+-" and not l.startswith(("+++", "---"))]
    return bool(lines) and all(l.strip() == "" or l.lstrip().startswith("#") for l in lines)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--base", default="origin/main")
    ap.add_argument("--files", nargs="+")
    ap.add_argument("--only", action="store_true", help="print only the answer")
    a = ap.parse_args()

    names, steps = gate_steps()
    if a.files:
        mb, files = None, sorted(set(a.files))
    else:
        mb, files = changed_files(a.base)

    for name, s in steps.items():
        s["reads"], s["named"], s["data"], s["godot"] = closure(s["text"], s["godot"])
    godot_steps = [n for n in names if steps[n]["godot"]]

    why = {}

    def reaches(f):
        if f == GATE:
            if mb and comments_only(f, mb):
                why[f] = "comments only: tools tests the gate's usage text"
                return {"tools"}
            why[f] = "the gate itself"
            return set(names)
        if f.endswith(".uid") and f.startswith("game/"):
            why[f] = "a uid:// reference resolves through it, so it reaches what " + os.path.basename(f[:-4]) + " does"
            return reaches_file(f[:-4])
        return reaches_file(f)

    def reaches_file(f):
        exact = {n for n in names if f in steps[n]["reads"] or f in steps[n]["named"]}
        hit = exact | {n for n in names if any(f.startswith(d) for d in steps[n]["named"] if d.endswith("/"))}
        if f.startswith("game/") and not f.endswith(".md") and not any(steps[n]["godot"] for n in exact):
            why.setdefault(f, "under game/, and no Godot step's closure reads it: it may be loaded by name")
            hit |= set(godot_steps)
        return hit

    reach = {f: reaches(f) for f in files}

    chosen = set().union(*reach.values()) if reach else set()
    # Steps that pass files through the log directory run together.
    tokens = {n: set(re.findall(r"\$logdir/(\w+)", steps[n]["text"])) for n in names}
    grew = True
    while grew:
        grew = False
        for n in names:
            if n not in chosen and any(tokens[n] & tokens[c] for c in chosen):
                chosen.add(n)
                grew = True
    if any(steps[n]["data"] for n in chosen) and "scenes" in names:
        chosen.add("scenes")
    ordered = [n for n in names if n in chosen]

    if len(ordered) == len(names):
        answer, cmd = "all", "tools/validate.sh"
    elif not ordered:
        answer, cmd = "none", "nothing: no gate step reads what changed"
    else:
        answer, cmd = ",".join(ordered), "tools/validate.sh --only " + ",".join(ordered)
    if a.only:
        print(answer)
        return
    base = f"merge-base {mb[:7]} with {a.base}" if mb else "named files"
    print(f"gate_steps: {len(files)} changed files ({base}) reach {len(ordered)} of {len(names)} steps")
    for f in files:
        hs = [n for n in names if n in reach[f]]
        label = "all steps" if len(hs) == len(names) else "every Godot step" if hs == godot_steps else ", ".join(hs) or "no step"
        print(f"  {f}: {label}" + (f" ({why[f]})" if f in why else ""))
    print(f"run: {cmd}")


if __name__ == "__main__":
    main()
