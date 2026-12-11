"""Update ~/.claude/settings.json so unattended overnight workers can push and open PRs.

Usage:
    python3 tools/overnight_permissions.py          Preview changes without writing.
    python3 tools/overnight_permissions.py --apply  Back up settings.json, then apply changes.

Claude Code evaluates deny rules first, then ask rules, then allow rules. Blanket
Bash(gh *) and Bash(git push *) ask rules block overnight workers on their first push
or PR command. This script removes those blanket asks, allows pushing to night/*
branches and creating or commenting on PRs, denies pushes targeting main, and keeps
explicit asks on other write-capable gh commands. Existing deny rules stay intact.
Run this manually outside the sandbox so the script can write ~/.claude/settings.json.
"""
import json
import os
import shutil
import sys
import time

PATH = os.path.expanduser("~/.claude/settings.json")

UNASK = {
    "Bash(gh *)",
    "Bash(gh pr create *)",
    "Bash(gh pr comment *)",
    "Bash(git push *)",
    "Bash(git * push *)",
    "Bash(git push origin *)",
    "Bash(git push -u origin *)",
}
ALLOW = [
    "Bash(gh pr create *)",
    "Bash(gh pr comment *)",
    "Bash(git push origin night/*)",
    "Bash(git push -u origin night/*)",
]
# A push that names main, whether or not git -C <dir> comes first, and whether main ends the
# command or a flag follows it. *main also denies a branch whose name ends in "main".
DENY = [
    "Bash(git push *main)",  # git push origin main, git push origin HEAD:refs/heads/main
    "Bash(git push *:main *)",  # git push origin HEAD:main --no-verify
    "Bash(git push * main *)",  # git push origin main --no-verify
    "Bash(git * push *main)",  # git -C <dir> push origin main
    "Bash(git * push *:main *)",
    "Bash(git * push * main *)",
    "Bash(git push */main *)",  # git push origin HEAD:refs/heads/main --no-verify
    "Bash(git * push */main *)",
    # The existing force-push and delete denies start with git push; these cover git -C <dir>,
    # and -f straight after push, which Bash(git push * -f*) misses.
    "Bash(git push -f*)",
    "Bash(git * push *--force*)",
    "Bash(git * push -f*)",
    "Bash(git * push * -f*)",
    "Bash(git * push * +*)",
    "Bash(git * push *--delete*)",
]
ASK = [
    "Bash(gh issue *)", "Bash(gh release *)", "Bash(gh workflow *)", "Bash(gh gist *)",
    "Bash(gh label *)", "Bash(gh pr review *)", "Bash(gh pr ready *)", "Bash(gh pr reopen *)",
    "Bash(gh run cancel *)", "Bash(gh run rerun *)", "Bash(gh run delete *)",
    "Bash(gh secret set *)", "Bash(gh secret delete *)",
    "Bash(gh variable set *)", "Bash(gh variable delete *)",
    "Bash(gh auth login*)", "Bash(gh auth logout*)", "Bash(gh auth refresh*)", "Bash(gh auth token*)",
    "Bash(gh ssh-key *)", "Bash(gh gpg-key *)", "Bash(gh extension *)", "Bash(gh codespace *)",
    "Bash(gh project *)", "Bash(gh cache *)",
]


def main():
    """Preview or apply the permission rule updates to ~/.claude/settings.json."""
    apply = "--apply" in sys.argv[1:]
    with open(PATH) as f:
        settings = json.load(f)
    p = settings.setdefault("permissions", {})
    before = {k: list(p.get(k, [])) for k in ("allow", "ask", "deny")}

    p["ask"] = [r for r in before["ask"] if r not in UNASK] + [r for r in ASK if r not in before["ask"]]
    p["allow"] = before["allow"] + [r for r in ALLOW if r not in before["allow"]]
    p["deny"] = before["deny"] + [r for r in DENY if r not in before["deny"]]

    changed = False
    for k in ("allow", "ask", "deny"):
        added = [r for r in p[k] if r not in before[k]]
        removed = [r for r in before[k] if r not in p[k]]
        for r in removed:
            print(f"{k:5}  - {r}")
        for r in added:
            print(f"{k:5}  + {r}")
        changed = changed or bool(added or removed)
    if not changed:
        print(f"{PATH}: already set")
        return
    if not apply:
        print(f"\nNothing written. Run again with --apply to change {PATH}.")
        return
    backup = f"{PATH}.bak-{time.strftime('%Y%m%d-%H%M%S')}"
    shutil.copy2(PATH, backup)
    with open(PATH, "w") as f:
        json.dump(settings, f, indent=2, ensure_ascii=False)
        f.write("\n")
    print(f"\nWrote {PATH}; the old file is {backup}. New Claude sessions read it at start.")


if __name__ == "__main__":
    main()
