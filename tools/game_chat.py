#!/usr/bin/env python3
"""The agent's side of the notes the owner sends from inside the game (F1; game/scripts/dev_chat.gd, docs/GAME_NOTES.md).

    python3 -I tools/game_chat.py show ID           one note: its text, its pictures and where the game was
    python3 -I tools/game_chat.py list              the notes nobody has replied to (--all: every note)
    python3 -I tools/game_chat.py reply ID "text"   show the owner a reply, in the game within about a second
    python3 -I tools/game_chat.py launcher claude   make the secret this computer's game signs its requests with, and print it
    python3 -I tools/game_chat.py launcher claude --url https://...   where the game sends them

Notes live in game_chat/<id>/ in the repository's .git folder, which every worktree shares: note.json (the text, and where
the game was), shot.jpg (the frame), marked.jpg (the frame with the owner's marks, if they drew any) and sent (the agent it
went to). launchers.json beside them holds each launcher's address and secret. --inbox PATH reads another folder.
"""
import argparse
import datetime
import json
import os
import secrets
import subprocess
import sys
from pathlib import Path

LAUNCHERS = ("claude", "codex")  # as LAUNCHERS in game/scripts/dev_chat.gd


def shared_inbox():
    git = subprocess.run(["git", "rev-parse", "--path-format=absolute", "--git-common-dir"], cwd=Path(__file__).resolve().parent,
                         capture_output=True, text=True, check=True)
    return Path(git.stdout.strip()) / "game_chat"


def notes(inbox):
    """Every finished note, oldest first, as (its folder, its contents). The game writes note.json last."""
    return [(p.parent, json.loads(p.read_text(encoding="utf-8"))) for p in sorted(inbox.glob("*/note.json"))]


def replies(inbox):
    path = inbox / "replies.jsonl"
    return [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines()] if path.exists() else []


def describe(folder, note):
    game = note.get("game", {})
    place = [game.get("map"), game.get("event") or game.get("course"), game.get("state")]
    if game.get("course"):
        place.append(f"{game.get('course_m')} m along")
    sent = folder / "sent"
    lines = [f"note {note['id']} ({'to ' + sent.read_text(encoding='utf-8') if sent.exists() else 'not sent'}): {note['text']}"]
    for name, what in (("marked.jpg", "marked by the owner"), ("shot.jpg", "the frame")):
        if (folder / name).exists():
            lines.append(f"  {what}: {folder / name}")
    lines.append(f"  where: {', '.join(str(p) for p in place if p)}")
    lines.append(f"  played from: {game.get('checkout')} on {game.get('branch')} at {str(game.get('commit'))[:7]}, "
                 f"started {game.get('playing_since')}")
    lines.append(f"  the camera, the rider and the settings: {folder / 'note.json'}")
    return "\n".join(lines)


def set_launcher(inbox, name, url):
    """Keeps a launcher's secret, making it the first time, and its address. Only the owner's account can read the file."""
    path = inbox / "launchers.json"
    known = json.loads(path.read_text(encoding="utf-8")) if path.exists() else {}
    entry = known.setdefault(name, {"secret": secrets.token_hex(32)})
    if url:
        if not url.startswith("https://"):
            sys.exit("game_chat: a launcher's address starts with https://")
        entry["url"] = url
    inbox.mkdir(parents=True, exist_ok=True)
    temp = path.with_suffix(".tmp")
    with open(os.open(temp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w", encoding="utf-8") as f:
        json.dump(known, f, indent=2)
    temp.replace(path)
    print(f"{name} is set up in {path}" if url else entry["secret"])


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--inbox", type=Path)
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("show").add_argument("id")
    sub.add_parser("list").add_argument("--all", action="store_true")
    reply = sub.add_parser("reply")
    reply.add_argument("id")
    reply.add_argument("text")
    launcher = sub.add_parser("launcher")
    launcher.add_argument("name", choices=LAUNCHERS)
    launcher.add_argument("--url")
    args = ap.parse_args()
    sys.stdout.reconfigure(encoding="utf-8")  # Windows
    inbox = args.inbox or shared_inbox()

    if args.cmd == "launcher":
        set_launcher(inbox, args.name, args.url)
        return
    if args.cmd == "list":
        answered = {r["note"] for r in replies(inbox)}
        for folder, note in notes(inbox):
            if args.all or note["id"] not in answered:
                print(describe(folder, note))
        return
    found = [(folder, note) for folder, note in notes(inbox) if note["id"] == args.id]
    if not found:
        sys.exit(f"game_chat: no note {args.id} in {inbox}; `list --all` names them")
    if args.cmd == "show":
        print(describe(*found[0]))
    else:
        line = {"note": args.id, "at": datetime.datetime.now().isoformat(timespec="seconds"), "text": args.text}
        with open(inbox / "replies.jsonl", "a", encoding="utf-8", newline="\n") as f:
            f.write(json.dumps(line, ensure_ascii=False) + "\n")
        print(f"replied to {args.id}")


if __name__ == "__main__":
    main()
