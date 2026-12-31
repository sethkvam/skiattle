#!/usr/bin/env python3
"""Print a key for everything a recorded ride reads, so that ride_trace.sh can reuse a recording.

Usage:
    python3 tools/ride_key.py [--godot <version>] [<checkout>]
    python3 tools/ride_key.py --prune <recordings> <keep>

The key is a SHA-256 over the content of every file under game/, with Godot's version and the
machine. That takes in the scripts, the profiles, the scenes, the terrain and Godot's imported
meshes, whether or not git tracks them, so an edit nobody committed gets a key of its own. It
leaves out only what a run writes: result files, captures, bench output, the editor's own state and
the worker cap tools/headless.sh puts in override.cfg. An override.cfg of your own counts.

--prune keeps the <keep> newest folders under <recordings> and removes the others.
"""
import hashlib
import os
import platform
import re
import shutil
import sys
from concurrent.futures import ThreadPoolExecutor

SKIP_DIRS = {"captures", "bench"}
SKIP_FILES = re.compile(r"(_out(_\w+)?\.json|\.uid|override\.cfg\.\w+|\.DS_Store)$")
CAP_MARK = b"; tools/headless.sh wrote this"


def is_cap(path):
    """Tell whether an override.cfg is the launcher's, which it takes away again within seconds."""
    try:
        with open(path, "rb") as f:
            return f.read(len(CAP_MARK)) == CAP_MARK
    except FileNotFoundError:
        return True


def files_of(game):
    """Yield every file under game/ a ride could read, relative to it, in a fixed order."""
    found = []
    for folder, dirs, files in os.walk(game):
        rel = os.path.relpath(folder, game)
        if rel == ".godot":
            dirs[:], files = ["imported"], []
        if rel == "." and "override.cfg" in files and is_cap(os.path.join(game, "override.cfg")):
            files.remove("override.cfg")
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
        found += [os.path.normpath(os.path.join(rel, f)) for f in files if not SKIP_FILES.search(f)]
    return sorted(found)


def digest(path):
    """Return the SHA-256 of one file."""
    with open(path, "rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def key(root, godot):
    """Return the key of a checkout."""
    game = os.path.join(root, "game")
    names = files_of(game)
    whole = hashlib.sha256(f"{godot}\n{platform.system()} {platform.machine()}\n".encode())
    with ThreadPoolExecutor(4) as pool:  # hashlib lets go of the interpreter, so four files go at once
        for name, value in zip(names, pool.map(lambda n: digest(os.path.join(game, n)), names)):
            whole.update(f"{name}\0{value}\n".encode())
    return whole.hexdigest()


def prune(folder, keep):
    """Remove all but the newest recordings."""
    kept = [e.path for e in os.scandir(folder) if e.is_dir() and re.fullmatch(r"[0-9a-f]{64}", e.name)]
    for path in sorted(kept, key=os.path.getmtime, reverse=True)[keep:]:
        shutil.rmtree(path, ignore_errors=True)


def main(args):
    """Print the key, or prune."""
    if args[:1] == ["--prune"]:
        prune(args[1], int(args[2]))
        return
    godot = ""
    if args[:1] == ["--godot"]:
        godot, args = args[1], args[2:]
    print(key(args[0] if args else os.path.dirname(os.path.dirname(os.path.abspath(__file__))), godot))


if __name__ == "__main__":
    main(sys.argv[1:])
