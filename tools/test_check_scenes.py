#!/usr/bin/env python3
"""Verify tools/check_scenes.py and tools/tick.sh built on synthetic checkouts.

Creates temporary checkouts covering fresh scenes, stale inputs, missing stamps,
course count mismatches, outdated resort baselines, and missing interior GLB assets.
"""
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile

SRC = os.path.dirname(os.path.abspath(__file__))
CITY_FILES = ["game/features.json", "data/out/street_spots.json", "game/tools/build_scene.gd", "game/scripts/spots.gd"]
RESORT_FILES = ["game/resorts/baker/features.json", "game/tools/build_resort_scene.gd"]
SHARED = ["game/tools/built_from.gd", "game/scripts/features.gd", "game/scripts/course.gd"]
LIBRARY = "game/assets/central_library_interior.glb"
# The other insides tick.sh built looks for, each with the make target that builds it (G11, E5).
INSIDES = {"game/assets/suzzallo_interior.glb": "suzzallo", "game/assets/underground_interior.glb": "underground",
           "game/assets/needle_interior.glb": "needle"}
failures = []


def write(root, rel, text):
    """Write text to a path relative to root, creating parent directories as needed."""
    path = os.path.join(root, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write(text)


def scene(root, rel, name, inputs, children, stamped=True):
    """Write a minimal Godot .tscn scene with an optional built_from root stamp."""
    stamp = ""
    if stamped:
        hashes = {}
        for p in inputs:
            with open(os.path.join(root, p), "rb") as f:
                hashes[p] = hashlib.sha256(f.read()).hexdigest()
        stamp = 'metadata/built_from = %s\n' % json.dumps({"date": "2026-11-03T00:00:00", "inputs": hashes}, indent=0)
    runs = "".join(f'[node name="r{i}" type="Path3D" parent="Courses" unique_id={i}]\n\n'
                   f'[node name="s" type="Node" parent="Courses/r{i}"]\n\n' for i in range(children))
    write(root, rel, f'[gd_scene format=3]\n\n[node name="{name}" type="Node3D" unique_id=1]\n{stamp}\n'
                     f'[node name="Courses" type="Node3D" parent="." unique_id=2]\n\n{runs}')


def checkout(root, stamped=True, baker_runs=2, baker_scene_runs=2, baseline=2):
    """Populate a minimal synthetic repository with Seattle and Baker scenes and inputs."""
    write(root, "tools/validate.sh", f"baseline_baker={baseline}\n")
    shutil.copy(os.path.join(SRC, "check_scenes.py"), os.path.join(root, "tools/check_scenes.py"))
    shutil.copy(os.path.join(SRC, "tick.sh"), os.path.join(root, "tools/tick.sh"))
    for p in CITY_FILES + RESORT_FILES + SHARED:
        write(root, p, "x\n")
    write(root, "game/features.json", json.dumps({"courses": [{}]}))  # the event course: 1 + 1 under Courses
    write(root, "game/manifest.json", json.dumps({"courses": [{}]}))
    write(root, "game/resorts/baker/manifest.json", json.dumps({"courses": [{}] * baker_runs}))
    scene(root, "game/seattle.tscn", "Seattle", ["game/manifest.json"] + CITY_FILES + SHARED, 2, stamped)
    scene(root, "game/resorts/baker/baker.tscn", "Baker", ["game/resorts/baker/manifest.json"] + RESORT_FILES + SHARED,
          baker_scene_runs, stamped)


def expect(name, change, ok, *words, imported=None, **kwargs):
    """Run check_scenes.py on a synthetic checkout and verify exit status and output text.

    imported: whether Godot's cache holds the import of the checkout's one texture; None leaves both out.
    """
    with tempfile.TemporaryDirectory() as root:
        checkout(root, **kwargs)
        if imported is not None:
            write(root, "game/assets/snow.png.import", '[deps]\n\ndest_files=["res://.godot/imported/snow.ctex"]\n')
            write(root, f"game/.godot/imported/{'snow' if imported else 'other'}.ctex", "x")
        if change:
            with open(os.path.join(root, change), "a") as f:
                f.write(" ")
        r = subprocess.run([sys.executable, "-I", os.path.join(root, "tools/check_scenes.py")],
                           capture_output=True, text=True)
    out = r.stdout + r.stderr
    missing = [w for w in words if w not in out]
    if (r.returncode == 0) != ok or missing:
        failures.append(f"{name}: exit {r.returncode}, wanted {'pass' if ok else 'fail'}, without {missing}:\n{out}")


def expect_built(name, ok, *words, change=None, library=True, without=(), broken=False, **kwargs):
    """Run tick.sh built and verify single-line output, exit status, and expected text."""
    with tempfile.TemporaryDirectory() as root:
        checkout(root, **kwargs)
        if library:
            write(root, LIBRARY, "x\n")
        for p in INSIDES:
            if p not in without:
                write(root, p, "x\n")
        if change:
            with open(os.path.join(root, change), "a") as f:
                f.write(" ")
        if broken:
            write(root, "game/manifest.json", "{")
        # Through sh, as its #! asks: Windows runs no script by itself (WinError 193).
        r = subprocess.run(["sh", os.path.join(root, "tools/tick.sh"), "built"], capture_output=True, text=True)
    out = r.stdout + r.stderr
    missing = [w for w in words if w not in out]
    if (r.returncode == 0) != ok or missing or out.count("\n") != 1:
        failures.append(f"built, {name}: exit {r.returncode}, wanted {'pass' if ok else 'fail'}, without {missing}:\n{out}")


expect("fresh", None, True, "scenes: ok", "Seattle 2", "baker 2/2")
expect("city input", "game/features.json", False, "game/features.json", "this one command, from this checkout: make city-scene\n")
expect("resort input", "game/resorts/baker/manifest.json", False, "game/resorts/baker/manifest.json",
       "one command, from this checkout: make resort-scenes AREAS=baker\n")
expect("shared input", "game/scripts/features.gd", False, "command, from this checkout: make city-scene resort-scenes AREAS=baker\n")
expect("no stamp", None, False, "game/seattle.tscn has no built_from stamp", "game/resorts/baker/baker.tscn has no built_from stamp",
       "rebuild with make build", "from this checkout: make build\n", stamped=False)
expect("scene behind its manifest", None, False, "has 1 runs under Courses, and its data has 2",
       "from this checkout: make resort-scenes AREAS=baker\n", baker_scene_runs=1)
expect("baseline outruns the data", None, False, "has 2 runs, under the gate's baseline of 45",
       "from this checkout: make resort-runs AREAS=baker\n", baseline=45)
expect("baseline outruns the data, no stamp", None, False, "from this checkout: make resort-runs AREAS=baker && make build\n",
       baseline=45, stamped=False)

expect("imported", None, True, "scenes: ok", imported=True)
expect("not imported", None, False, "game/assets/snow.png not imported", "from this checkout: make import\n", imported=False)
expect("not imported, and a stale scene", "game/scripts/spots.gd", False,
       "from this checkout: make import && make city-scene\n", imported=False)

expect_built("a good checkout", True, "scenes: ok")
expect_built("a stale stamp on two scenes", False, "launch nothing", "game/seattle.tscn", "game/resorts/baker/baker.tscn",
             "doesn't match game/scripts/features.gd", "with: make city-scene resort-scenes AREAS=baker\n",
             change="game/scripts/features.gd")
expect_built("no stamp", False, "launch nothing", "has no built_from stamp", "with: make build\n", stamped=False)
expect_built("no library", False, "launch nothing", LIBRARY + " is missing", "with: make library\n", library=False)
expect_built("a stale stamp and no library", False, "doesn't match game/features.json", LIBRARY + " is missing",
             "with: make library && make city-scene\n", change="game/features.json", library=False)
expect_built("a check that crashes", False, "stopped with no command to run", broken=True)
needle = "game/assets/needle_interior.glb"
expect_built("no Needle deck", False, "launch nothing", needle + " is missing", "with: make needle\n", without=(needle,))
expect_built("no library and no Needle deck", False, LIBRARY + " is missing", needle + " is missing",
             "with: make library && make needle\n", library=False, without=(needle,))

if failures:
    print("check_scenes: FAIL\n" + "\n".join(failures), file=sys.stderr)
    sys.exit(1)
print("check_scenes: PASS")
