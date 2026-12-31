#!/usr/bin/env python3
"""Build and verify the read-only task board HTML page from repository state.

Usage:
    tools/board.py build [--prs FILE] [--out DIR]
    tools/board.py verify [--out DIR] [--seed N]

Reads task files, tasks/queue.md, and tools/tracker.sh at HEAD alongside local git
branches, worktrees, and GitHub pull requests (via `gh pr list` unless --prs is given).
Writes board.json and a self-contained board.html into DIR (default $TMPDIR/skiattle-board).

Workflow columns: Triage, Blocked, Ready (matches tracker.sh ready), In progress,
In review, Needs you (ready-for-human), and Done. Every task must be classified in
BUGS or NOT_BUGS below so verify can confirm complete coverage.
"""
import argparse
import glob
import json
import os
import random
import re
import subprocess
import sys
from datetime import datetime, timezone

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEMPLATE = os.path.join(ROOT, "tools", "board.html")

# What was wrong, for each task that is a bug; None for one that adds something new. Read off each
# task's ## Task section; a keyword rule tagged features (F2, L1, S6, X2) and missed T5.
BUGS = {
    "E3": "the library's 4th Avenue door fills with snow to the ceiling",
    "F1": "two runs crash in their first ten metres",
    "F3": "groom caps its levelled bands with a shelf",
    "F4": "Pike Street falls off MarketFront's terrace onto the Overlook Walk",
    "F5": "the Salish Steps end 1.3 m over the plaza's snow",
    "G2": "the gate rode scenes older than their inputs",
    "G5": "survival's budget fails gates from machine load alone",
    "G7": "unstable test sorts and two unexplained drifts",
    "G9": "the sound check read the mixer before it ran",
    "G11": "the nightly gate failed on 2026-11-12",
    "G12": "the nightly gate failed on 2026-11-19",
    "G16": "the capture's secret-building views miss what they name",
    "G17": "the nightly gate failed on 2026-12-15",
    "G19": "the nightly gate failed on 2026-12-21",
    "G22": "ride launchers can exceed the Mac limit or pass zero to xargs",
    "H2": "three poses hide the rider's figure",
    "I1": "mode hand-overs forget a side effect: a restart keeps a stage's assists",
    "I4": "faults where the rider hands over between its modes",
    "I5": "a long fall lands with the edges already dug in",
    "I8": "the walker's, the skins' and the spot book's entries and exits drift apart",
    "I12": "the autopilot brakes for lips the rider rides down, and misses one it crashes off",
    "I13": "a ledge's corner turns the rider's speed down its face",
    "I14": "the rivals' plan and the autopilot's part on a pitch the brake can't hold",
    "I15": "the autopilot's hop lands back below the step",
    "I16": "the pipeline's climb costs don't match how the rider climbs",
    "I17": "the snowskate's turns are planned at all of its edge",
    "I18": "the autopilot brakes for terrain rollovers the floor snap holds the rider down",
    "I19": "down a flight of steps, which frame meets each nosing decides the speed and a fall",
    "I20": "the plan's braking leaves out drag, so it brakes for steep pitches the rider holds",
    "I21": "the autopilot reads a turn past each line's end that isn't there",
    "I22": "at a face met at a slant the rider jitters along it and never counts as stuck",
    "I23": "the brake's slack brings the snowskate into tight turns over its plan, and it runs wide",
    "I24": "the survival's shuttle stop brakes for flat snow and overshoots a steep finish",
    "I25": "the snowskate's shuttle stop runs 60 m past the Admiral Way cross's end",
    "I26": "held on the line, the rider meets lips that land harder than the autopilot reads, and four runs fall there since I18",
    "I27": "the autopilot reads lips 4 m beside a line it now holds the rider to, and caps rides for them",
    "I28": "the autopilot's steer flips at facet edges and its dodge changes sides on one trunk",
    "I29": "the autopilot reads a landing at the foot of a face at the face's pitch",
    "I30": "the brake's slack brings the rider to a lip up to 2.4 m/s over its speed",
    "J2": "a berm's ends stand over a cambered street off its axis, and two cross rivals fall at one since I18",
    "J3": "kicker, jump and roller ends stand over a cambered street off the axis",
    "K5": "Stevens' ground sat 1 m off its DEM",
    "K6": "lidar trees standing on rock faces",
    "L3": "a career save truncates the file mid-write",
    "N1": "two gate checks fail on Windows and pass on the Mac",
    "O1": "riders fall through the Sound to the seabed",
    "R5": "the Interlaken ravine run ships with falls",
    "R6": "the heli flight's first view is mostly a wall",
    "R7": "two city runs fall on unstable lips from the game's start",
    "R8": "the Interlaken ravine's landing on R5's terrace falls from 6 of 22 start heights",
    "S7": "the spot finder got 2 of 23 spots' sizes wrong and missed 1",
    "S9": "one failed lidar read stops the spot finder",
    "T1": "the ride test failed 12 of 252 ski-area runs",
    "T2": "a rider can't leave a kicker's lip",
    "T3": "the board failed runs on Crystal's lidar ground",
    "T4": "what rode before leaked into the next ride",
    "T5": "the board skims Colman Pool with tenths of a m/s to spare",
    "T6": "three snowskate rides part on a trunk-and-ground contact",
    "T7": "a held trick key crashed the rider at the gate",
    "T8": "a ride parts by what rode before it where the ground and a feature touch",
    "T9": "a face of 56 to 60 degrees the rider can't step up pins it with its speed kept",
    "U1": "the ride HUD's lines print over each other",
    "U2": "the run picker's rows run past its panel",
    "U3": "the controls page's fold and trick keys",
    "U4": "the free-ride map's labels print over each other",
    "U5": "race name tags pile up",
    "U6": "the bus prompt prints over the trick line",
    "U7": "the HUD shows through the Controls page and under the map's key",
    "W2": "a trunk and a wall block the web's views",
    "W3": "the chase camera cuts up to 4.5 m in a frame on steep snow",
    "X3": "a rival with a grudge can knock the player at the gun",
}
NOT_BUGS = set("A1 B1 C1 D1 D2 D3 D4 E1 E2 E4 E5 F2 G1 G3 G4 G6 G8 G10 G18 G20 G21 H1 I2 I3 I6 I7 I9 I10 I11 J1 K1 K2 K3 K4 K7 L1 L2 L4 M1 P1 P3 P4 "
               "Q1 Q2 R2 R3 R4 S1 S2 S3 S4 S5 S6 S8 U8 U9 V1 V2 V3 V4 V5 V6 V7 V8 V9 V10 V11 V12 V13 V14 V15 V16 V17 V19 W1 X1 X2 Z1".split())

COLUMNS = [("triage", "Triage"), ("blocked", "Blocked"), ("ready", "Ready"), ("progress", "In progress"),
           ("review", "In review"), ("human", "Needs you"), ("done", "Done")]
FIELD = re.compile(r"^(State|Status|Lane|Needs|Branch|Model): *(.*)$", re.M)


def git(*args):
    """Run a git subcommand in ROOT and return stdout."""
    return subprocess.run(["git", "-C", ROOT, *args], capture_output=True, text=True, check=True).stdout


def sh(*args):
    """Run an external command in ROOT and return stdout."""
    return subprocess.run(list(args), cwd=ROOT, capture_output=True, text=True, check=True).stdout


def section(text, name):
    """Extract the body of a level-2 Markdown heading, or return an empty string."""
    m = re.search(rf"^## {re.escape(name)}\s*\n(.*?)(?=^## |\Z)", text, re.M | re.S)
    return m.group(1) if m else ""


def plain(md):
    """Strip inline Markdown code, bold, and link markup and normalize whitespace."""
    md = re.sub(r"`([^`]*)`", r"\1", md)
    md = re.sub(r"\*\*([^*]*)\*\*", r"\1", md)
    md = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", md)
    return re.sub(r"\s+", " ", md).strip()


def first_para(md):
    """Return the first plain-text paragraph of a Markdown section, skipping tables and code."""
    for para in re.split(r"\n\s*\n", md.strip()):
        p = para.strip()
        if p and not p.startswith(("|", "```")):
            return plain(p)
    return ""


def github_url():
    """Return the HTTPS GitHub repository URL derived from origin."""
    url = git("remote", "get-url", "origin").strip()
    m = re.match(r"(?:git@github\.com:|https://github\.com/)(.+?)(?:\.git)?$", url)
    return "https://github.com/" + m.group(1) if m else url


def load_prs(path):
    """Load pull request metadata from a JSON/TSV file or live `gh pr list` output."""
    if path:
        with open(path, encoding="utf-8") as f:
            text = f.read()
    else:
        text = sh("gh", "pr", "list", "--state", "all", "--limit", "500", "--json", "number,state,headRefName,mergedAt,title")
    if text.lstrip().startswith("["):
        return [{"n": p["number"], "state": p["state"], "head": p["headRefName"],
                 "merged": (p.get("mergedAt") or "")[:10] or None, "title": p["title"]} for p in json.loads(text)]
    prs = []
    for line in text.splitlines():
        if line.strip():
            n, state, head, merged, title = line.split("\t", 4)
            prs.append({"n": int(n), "state": state, "head": head, "merged": merged or None, "title": title})
    return prs


def pr_task(pr):
    """Extract the task ID from a PR title suffix `(ID)` or branch name, or return None."""
    m = re.search(r"\(([A-Z][0-9]+)\)$", pr["title"])
    if m:
        return m.group(1)
    m = re.match(r"(?:night/([A-Z][0-9]+)-|(?:build|work)-([a-z][0-9]+)$)", pr["head"])
    return (m.group(1) or m.group(2)).upper() if m else None


def build(a):
    """Collect tasks, PRs, branches, and findings, then write board.json and board.html."""
    head = git("rev-parse", "HEAD").strip()
    files = [p for p in git("ls-tree", "--name-only", "HEAD:tasks").split() if re.match(r"[A-Z][0-9]+-.*\.md$", p)]
    tasks = {}
    for fn in files:
        text = git("show", f"HEAD:tasks/{fn}")
        tid = fn.split("-", 1)[0]
        fields = {k: v.strip() for k, v in FIELD.findall(text.split("\n## ", 1)[0])}
        boxes = re.findall(r"^- \[([ x])\] ", section(text, "Done when"), re.M)
        dates = re.findall(r"^### (\d{4}-\d{2}-\d{2})", section(text, "Comments"), re.M)
        tasks[tid] = {
            "id": tid, "file": f"tasks/{fn}",
            "title": re.sub(r"^# [A-Z][0-9]+: *", "", text.splitlines()[0]),
            "desc": first_para(section(text, "Task")),
            "state": fields.get("State", "-"), "status": fields.get("Status", "-"), "lane": fields.get("Lane", "-"),
            "needs": [n.strip() for n in fields.get("Needs", "-").split(",") if n.strip() not in ("", "-")],
            "branch": fields.get("Branch", "-"), "model": fields.get("Model", "-"),
            "ticked": sum(b == "x" for b in boxes), "total": len(boxes),
            "lastComment": dates[-1] if dates else None,
            "fileChanged": git("log", "-1", "--format=%cs", "HEAD", "--", f"tasks/{fn}").strip(),
            "bug": BUGS.get(tid), "prs": [],
        }

    queue_md = git("show", "HEAD:tasks/queue.md")
    order = re.findall(r"^\d+\. *([A-Z][0-9]+)\b", queue_md, re.M)
    # Every task the Order's opening paragraph names from "A task waiting on a person is not listed" on.
    waits = re.search(r"A task waiting on a person is not listed(.*?)(?:\n\s*\n|\Z)", queue_md, re.S)
    queue_waits = list(dict.fromkeys(re.findall(r"\b([A-Z][0-9]+)\b", waits.group(1)))) if waits else []

    ready = sh("tools/tracker.sh", "ready").split()
    taken = {}
    for line in sh("tools/tracker.sh", "taken").splitlines():
        tid, _lane, ref = line.split()
        taken.setdefault(tid, []).append(ref)

    prs = load_prs(a.prs)
    for pr in prs:
        pr["task"] = pr_task(pr)
        if pr["task"] in tasks:
            tasks[pr["task"]]["prs"].append({"n": pr["n"], "state": pr["state"], "merged": pr["merged"]})
    for t in tasks.values():
        t["prs"].sort(key=lambda p: p["n"])

    worktrees, cur = [], {}
    for line in git("worktree", "list", "--porcelain").splitlines() + [""]:
        if not line:
            if cur:
                worktrees.append(cur)
            cur = {}
            continue
        k, _, v = line.partition(" ")
        cur[k] = v or True
    n_branches = len(git("for-each-ref", "--format=%(refname:short)", "refs/heads").split())

    closed = {i for i, t in tasks.items() if t["state"] == "closed"}
    open_ids = sorted(i for i, t in tasks.items() if t["state"] == "open")
    busy = {}
    for tid in taken:
        if tid in tasks and tasks[tid]["status"] != "ready-for-human":
            busy.setdefault(tasks[tid]["lane"], []).append(tid)

    for tid, t in tasks.items():
        open_prs = [p for p in t["prs"] if p["state"] == "OPEN"]
        t["openNeeds"] = [n for n in t["needs"] if n not in closed]
        t["takenBy"] = taken.get(tid, [])
        reason = None
        if t["state"] == "closed":
            col, reason = "done", ("wontfix" if t["status"] == "wontfix" else None)
        elif open_prs:
            col, reason = "review", "PR " + ", ".join(f"#{p['n']}" for p in open_prs) + " open"
        elif t["status"] == "ready-for-human":
            col = "human"
        elif t["takenBy"]:
            col, reason = "progress", "on " + ", ".join(t["takenBy"])
        elif t["status"] in ("needs-triage", "needs-info"):
            col, reason = "triage", t["status"]
        elif tid in ready:
            col = "ready"
        elif t["openNeeds"]:
            col, reason = "blocked", "waits on " + ", ".join(t["openNeeds"])
        elif busy.get(t["lane"]):
            col, reason = "blocked", f"{t['lane']} lane held by " + ", ".join(busy[t["lane"]])
        else:
            col, reason = "blocked", "not in tracker.sh ready (unexplained)"
        t["column"], t["reason"] = col, reason
        t["queuePos"] = order.index(tid) + 1 if tid in order else None
        merged = [p["merged"] for p in t["prs"] if p["merged"]]
        t["closedOn"] = (max(merged) if merged else t["fileChanged"]) if col == "done" else None

    depth = {}

    def d(tid, seen=()):
        if tid not in depth:
            if tid in seen:
                sys.exit(f"board: a Needs cycle through {tid}")
            ns = tasks[tid]["openNeeds"]
            depth[tid] = 0 if not ns else 1 + max(d(n, seen + (tid,)) for n in ns)
        return depth[tid]

    unblocks = {}
    for tid in open_ids:
        tasks[tid]["depth"] = d(tid)
        for n in tasks[tid]["openNeeds"]:
            unblocks.setdefault(n, []).append(tid)
    for tid, t in tasks.items():
        t["unblocks"] = sorted(unblocks.get(tid, []))

    findings = []

    def add(kind, ids, text):
        findings.append({"kind": kind, "ids": ids, "text": text})

    for pr in prs:
        if pr["state"] == "OPEN" and not pr["task"]:
            add("pr-no-task", [], f"PR #{pr['n']} “{pr['title']}” is open with no task id in its title or branch.")
    for tid in open_ids:
        t = tasks[tid]
        if t["status"] == "ready-for-agent" and t["openNeeds"]:
            add("status", [tid], f"{tid} says ready-for-agent, but its Needs {', '.join(t['openNeeds'])} are still open.")
        if t["branch"] != "-" and not t["prs"] and t["status"] != "ready-for-human":
            add("branch-no-pr", [tid], f"{tid} has Branch: {t['branch']} and no PR.")
        if t["status"] == "ready-for-human" and t["total"] and t["ticked"] == t["total"]:
            add("all-ticked", [tid], f"{tid} has all {t['total']} Done-when boxes ticked but is still open as ready-for-human. "
                "Close it, or say what the person still has to check.")
        if t["column"] == "blocked" and "unexplained" in (t["reason"] or ""):
            add("unexplained", [tid], f"{tid} is open and unblocked but tracker.sh ready leaves it out.")
    rfh = [i for i in open_ids if tasks[i]["status"] == "ready-for-human"]
    missing = [i for i in rfh if i not in queue_waits]
    if missing:
        add("queue-stale", missing, "queue.md's list of tasks waiting on a person names " + ", ".join(queue_waits)
            + "; the task files also have " + ", ".join(missing) + " as ready-for-human.")
    gone = [i for i in order if i in closed]
    if gone:
        add("queue-stale", gone, "queue.md's Order still lists " + ", ".join(gone) + ", which have closed.")
    unordered = [i for i in ready if i not in order]
    if unordered:
        one = len(unordered) == 1
        add("queue-gap", unordered, ", ".join(unordered) + (" is" if one else " are") + " ready but not in queue.md's Order, "
            "so the dispatcher reaches " + ("it" if one else "them") + " only after every listed task.")
    for tid in sorted(closed):
        t = tasks[tid]
        if t["status"] != "wontfix" and t["total"] and t["ticked"] < t["total"]:
            add("closed-unticked", [tid], f"{tid} closed with {t['ticked']}/{t['total']} Done-when boxes ticked.")
        if not t["prs"]:
            add("closed-no-pr", [tid], f"{tid} is closed, and no PR names it in its title or branch.")
    unlabelled = sorted(i for i in tasks if i not in BUGS and i not in NOT_BUGS)
    if unlabelled:
        add("unlabelled", unlabelled, ", ".join(unlabelled) + " " + ("has" if len(unlabelled) == 1 else "have")
            + " no bug label in tools/board.py's BUGS or NOT_BUGS.")
    merged_heads = {p["head"] for p in prs if p["state"] == "MERGED"}
    open_heads = {p["head"] for p in prs if p["state"] == "OPEN"}
    stale = []
    for w in worktrees:
        br = str(w.get("branch") or "").replace("refs/heads/", "")
        if w.get("worktree") == ROOT or br == "main":
            continue
        if w.get("detached"):
            stale.append(f"{w['worktree']} (detached HEAD)")
        elif br in merged_heads and br not in open_heads:
            stale.append(f"{w['worktree']} [{br}]")
    if stale:
        add("stale-worktree", [], f"{len(stale)} worktrees hold a branch whose PR has merged, or a detached HEAD; AGENTS.md "
            "says to remove them (10–20 GB each once data/ rebuilds): " + "; ".join(stale) + ".")

    agents = git("show", "HEAD:AGENTS.md")
    known = re.findall(r"^- \*\*(.+?)\*\*", section(agents, "Known issues, so nobody rediscovers them"), re.M)
    board = {
        "generatedAt": datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC"),
        "sources": {"main": head[:7], "mainDate": git("log", "-1", "--format=%cs", "HEAD").strip(), "taskFiles": len(tasks),
                    "prs": len(prs), "branches": n_branches, "worktrees": len(worktrees)},
        "columns": [{"id": c, "title": t} for c, t in COLUMNS],
        "lanes": sorted({t["lane"] for t in tasks.values()}),
        "order": order, "queueWaits": queue_waits, "ready": ready, "taken": taken,
        "openPrs": [p for p in prs if p["state"] == "OPEN"],
        "findings": findings, "known": known,
        "bugRule": "A task is a bug when it fixes something already on main that fails, misbehaves, or makes a check "
                   "unreliable, rather than adding something new. Each label is a reading of the task's Task section "
                   "(tools/board.py, BUGS), and its card says what was wrong. The repo keeps no issue tracker, so bugs live as tasks.",
        "tasks": [tasks[i] for i in sorted(tasks)],
        "gh": github_url(),
    }
    os.makedirs(a.out, exist_ok=True)
    with open(os.path.join(a.out, "board.json"), "w") as f:
        json.dump(board, f, indent=1)
    with open(TEMPLATE, encoding="utf-8") as f:
        page = f.read().replace(
            "/*__BOARD__*/null", json.dumps(board, separators=(",", ":")).replace("</", "<\\/"))
    with open(os.path.join(a.out, "board.html"), "w") as f:
        f.write(page)
    cols = {c: sum(t["column"] == c for t in tasks.values()) for c, _ in COLUMNS}
    print(f"board: {len(tasks)} tasks at {head[:7]}: " + ", ".join(f"{t} {cols[c]}" for c, t in COLUMNS))
    for x in findings:
        print(f"  {x['kind']}: {x['text'][:200]}")
    print(f"board: {os.path.join(a.out, 'board.html')}")


def verify(a):
    """Independently cross-check board.json against task files, queue.md, and tracker.sh."""
    with open(os.path.join(a.out, "board.json"), encoding="utf-8") as f:
        B = json.load(f)
    cards = {t["id"]: t for t in B["tasks"]}
    ok = True

    def check(name, cond, detail=""):
        nonlocal ok
        ok &= bool(cond)
        print(("PASS " if cond else "FAIL ") + name + (f"  [{detail}]" if detail else ""))

    paths = sorted(glob.glob(os.path.join(ROOT, "tasks", "[A-Z][0-9]*-*.md")))
    text = {}
    for p in paths:
        with open(p, encoding="utf-8") as f:
            text[os.path.basename(p).split("-", 1)[0]] = f.read()
    state = {i: re.search(r"^State: *(\S+)", t, re.M).group(1) for i, t in text.items()}
    n_open = sum(v == "open" for v in state.values())
    cols = {}
    for t in B["tasks"]:
        cols[t["column"]] = cols.get(t["column"], 0) + 1
    check("one card per task file", sorted(cards) == sorted(text) and len(B["tasks"]) == len(text),
          f"{len(B['tasks'])} cards, {len(text)} files")
    check("every card in one known column", all(t["column"] in {c["id"] for c in B["columns"]} for t in B["tasks"]), str(cols))
    check("open and closed match the files' State lines", cols.get("done", 0) == len(text) - n_open,
          f"files: {n_open} open, {len(text) - n_open} closed; board: {len(B['tasks']) - cols.get('done', 0)} open")
    ready = sh("tools/tracker.sh", "ready").split()
    taken = sorted({l.split()[0] for l in sh("tools/tracker.sh", "taken").splitlines()})
    check("Ready column == tracker.sh ready", sorted(t["id"] for t in B["tasks"] if t["column"] == "ready") == sorted(ready), str(ready))
    check("taken cards == tracker.sh taken", sorted(t["id"] for t in B["tasks"] if t["takenBy"]) == taken, str(taken))
    for p in B["openPrs"]:
        on_card = any(any(q["n"] == p["n"] and q["state"] == "OPEN" for q in t["prs"]) for t in B["tasks"])
        listed = any(f["kind"] == "pr-no-task" and f"#{p['n']} " in f["text"] for f in B["findings"])
        check(f"open PR #{p['n']} is on a card or listed as having no task", on_card or listed)
    rng = random.Random(a.seed)
    for tid in rng.sample(sorted(text), min(5, len(text))):
        t, src = cards[tid], text[tid]
        head = src.split("\n## ", 1)[0]

        def get_field(key):
            m = re.search(rf"^{key}: *(.*)$", head, re.M)
            return m.group(1).strip() if m else "-"

        done = re.search(r"^## Done when\s*\n(.*?)(?=^## |\Z)", src, re.M | re.S).group(1)
        want = {"State": get_field("State"), "Status": get_field("Status"), "Lane": get_field("Lane"),
                "Branch": get_field("Branch"),
                "Needs": [n.strip() for n in get_field("Needs").split(",") if n.strip() not in ("", "-")],
                "ticked": len(re.findall(r"^- \[x\] ", done, re.M)), "total": len(re.findall(r"^- \[[ x]\] ", done, re.M))}
        got = {"State": t["state"], "Status": t["status"], "Lane": t["lane"], "Branch": t["branch"], "Needs": t["needs"],
               "ticked": t["ticked"], "total": t["total"]}
        diffs = [f"{k}: board {got[k]!r}, file {want[k]!r}" for k in want if got[k] != want[k]]
        check(f"card {tid} matches its file", not diffs, "; ".join(diffs) or f"{t['column']}")
    with open(os.path.join(ROOT, "tasks", "queue.md"), encoding="utf-8") as f:
        order = re.findall(r"^\d+\. *([A-Z][0-9]+)\b", f.read(), re.M)
    nxt = next((i for i in order if i in ready), ready[0] if ready else None)
    check("next launch == the first queue.md entry tracker.sh calls ready", (B["ready"] or [None])[0] == nxt, str(nxt))
    rfh = sorted(i for i, s in text.items() if re.search(r"^Status: *ready-for-human", s, re.M))
    check("Needs you == every ready-for-human file", sorted(t["id"] for t in B["tasks"] if t["column"] == "human") == rfh, str(rfh))
    check("every task has a bug label", not [f for f in B["findings"] if f["kind"] == "unlabelled"])
    print("board verify: " + ("ok" if ok else "FAILED"))
    return 0 if ok else 1


def main():
    """Parse CLI arguments and run either build or verify."""
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    out = os.path.join(os.environ.get("TMPDIR", "/tmp"), "skiattle-board")
    b = sub.add_parser("build")
    b.add_argument("--prs", help="gh's PR list, as JSON or TSV; with none, runs gh pr list")
    b.add_argument("--out", default=out)
    v = sub.add_parser("verify")
    v.add_argument("--out", default=out)
    v.add_argument("--seed", type=int, default=20261106, help="which five cards to check field by field")
    a = ap.parse_args()
    if a.cmd == "build":
        build(a)
    else:
        sys.exit(verify(a))


if __name__ == "__main__":
    main()
