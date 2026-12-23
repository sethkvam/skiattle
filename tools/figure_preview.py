#!/usr/bin/env python3
"""Render flat-shaded orthographic sheets of rider poses from a headless pose dump.

Usage:
    godot --headless --fixed-fps 60 --path game --script res://tools/test_rider_figure.gd -- --dump "$PWD/dump.json"
    .tools/env/bin/python tools/figure_preview.py dump.json out_dir

Writes one PNG sheet per rider profile (out_dir/figure_<profile>.png). Each pose is
drawn from three orthographic viewpoints (right side, front-right, and chase camera)
over a 0.5 m snow grid. Also prints standing and tucked frontal areas for each profile.
"""
import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

CELL = 300       # px of one view
VIEWS = 3        # views of each pose, one over another
CHASE_PITCH = math.atan2(2.3 - 1.2, 6.0)  # chase_camera.gd: 2.3 m up and 6 m back, aimed 1.2 m up over the rider
SCALE = 62.0     # px per metre
LIGHT = np.array([0.4, 0.8, 0.45])
LIGHT = LIGHT / np.linalg.norm(LIGHT)


def box(size):
    """Return vertices and quad indices for a box centered at the origin."""
    sx, sy, sz = (s / 2.0 for s in size)
    v = [(x * sx, y * sy, z * sz) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
    q = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    return np.array(v), q


def lathe(profile, segments=14):
    """Revolve a sequence of (radius, y) profile points around the y axis."""
    verts, quads = [], []
    for r, y in profile:
        for k in range(segments):
            a = 2.0 * math.pi * k / segments
            verts.append((r * math.cos(a), y, r * math.sin(a)))
    for i in range(len(profile) - 1):
        for k in range(segments):
            n = (k + 1) % segments
            quads.append((i * segments + k, i * segments + n, (i + 1) * segments + n, (i + 1) * segments + k))
    return np.array(verts), quads


def capsule(r, h):
    """Return vertices and quad indices for a vertical capsule of radius r and height h."""
    rows = []
    half = max(h / 2.0 - r, 0.0)
    for k in range(5):
        a = -math.pi / 2.0 + (math.pi / 2.0) * k / 4.0
        rows.append((r * math.cos(a), -half + r * math.sin(a)))
    for k in range(5):
        a = (math.pi / 2.0) * k / 4.0
        rows.append((r * math.cos(a), half + r * math.sin(a)))
    return lathe(rows)


def faces_of(part):
    """Return world-space (polygon, rgb_color) pairs for one serialized figure part."""
    if "box" in part:
        verts, quads = box(part["box"])
    elif "capsule" in part:
        verts, quads = capsule(*part["capsule"])
    elif "cylinder" in part:
        r, h = part["cylinder"]
        verts, quads = lathe([(0.0, -h / 2.0), (r, -h / 2.0), (r, h / 2.0), (0.0, h / 2.0)], 8)
    elif "sphere" in part:
        r = part["sphere"][0]
        verts, quads = lathe([(r * math.cos(a), r * math.sin(a)) for a in np.linspace(-math.pi / 2.0, math.pi / 2.0, 9)])
    else:
        return []
    x = part["xform"]
    basis = np.array([x[0:3], x[3:6], x[6:9]])  # Rows hold the node's local axes.
    world = verts @ basis + np.array(x[9:12])
    colour = np.array(part["color"])
    return [(world[list(q)], colour) for q in quads]


def view_basis(yaw, pitch):
    """Return a 3x3 view matrix whose rows are screen right, up, and toward the viewer."""
    cy, sy, cp, sp = math.cos(yaw), math.sin(yaw), math.cos(pitch), math.sin(pitch)
    towards = np.array([cy * cp, sp, sy * cp])
    right = np.cross(np.array([0.0, 1.0, 0.0]), towards)
    right = right / np.linalg.norm(right)
    up = np.cross(towards, right)
    return np.array([right, up, towards])


def draw_view(draw, faces, ox, oy, yaw, pitch):
    """Render one painter-sorted orthographic view with a 0.5 m ground grid."""
    v = view_basis(yaw, pitch)
    centre = (ox + CELL / 2.0, oy + CELL * 0.76)
    for i in range(-4, 5):  # the snow's squares
        for a, b in (((i * 0.5, -2.0), (i * 0.5, 2.0)), ((-2.0, i * 0.5), (2.0, i * 0.5))):
            p = v @ np.array([[a[0], 0.0, a[1]], [b[0], 0.0, b[1]]]).T
            draw.line([(centre[0] + p[0][0] * SCALE, centre[1] - p[1][0] * SCALE),
                       (centre[0] + p[0][1] * SCALE, centre[1] - p[1][1] * SCALE)], fill=(205, 212, 222))
    shaded = []
    for poly, colour in faces:
        p = poly @ v.T
        e1, e2 = poly[1] - poly[0], poly[2] - poly[0]
        n = np.cross(e1, e2)
        length = np.linalg.norm(n)
        if length < 1e-9:
            continue
        n = n / length
        light = 0.45 + 0.55 * abs(float(n @ LIGHT))
        shaded.append((float(p[:, 2].mean()), p, tuple(int(c * light * 255.0) for c in colour)))
    shaded.sort(key=lambda s: s[0])
    for _, p, fill in shaded:
        draw.polygon([(centre[0] + q[0] * SCALE, centre[1] - q[1] * SCALE) for q in p], fill=fill)


def sheet(profile, poses, out):
    """Render all poses for one rider profile into a contact-sheet PNG."""
    names = list(poses)
    cols = min(len(names), 7)
    rows = math.ceil(len(names) / cols)
    img = Image.new("RGB", (cols * CELL, rows * (VIEWS * CELL + 18)), (240, 243, 247))
    draw = ImageDraw.Draw(img)
    for i, name in enumerate(names):
        ox, oy = (i % cols) * CELL, (i // cols) * (VIEWS * CELL + 18)
        faces = [f for part in poses[name]["parts"] for f in faces_of(part)]
        draw.text((ox + 6, oy + 3), f"{profile}: {name}", fill=(20, 20, 20))
        h = poses[name]["heading"]
        along = math.atan2(h[2], h[0])
        draw_view(draw, faces, ox, oy + 18, along + math.pi / 2.0, 0.12)  # from its right
        draw_view(draw, faces, ox, oy + 18 + CELL, along + 0.65, 0.28)    # ahead of it and to its right
        draw_view(draw, faces, ox, oy + 18 + 2 * CELL, along + math.pi, CHASE_PITCH)  # behind it, as the chase camera
    img.save(out)
    print(f"{out}: {len(names)} poses, {img.size[0]} x {img.size[1]}")


def frontal_area(poses, name):
    """Estimate frontal silhouette area in square meters using a 1 cm raster, excluding poles."""
    b = poses[name]["basis"]
    x, y = np.array(b[0:3]), np.array(b[3:6])
    img = Image.new("1", (400, 400), 0)
    draw = ImageDraw.Draw(img)
    for part in poses[name]["parts"]:
        if "cylinder" in part:
            continue
        for poly, _ in faces_of(part):
            draw.polygon([(200 + float(q @ x) * 100.0, 300 - float(q @ y) * 100.0) for q in poly], fill=1)
    return float(np.asarray(img).sum()) / 10000.0


def main():
    """Load a pose dump JSON file, write contact sheets, and print frontal areas."""
    data = json.loads(Path(sys.argv[1]).read_text())
    out = Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    for profile, poses in data.items():
        sheet(profile, poses, out / f"figure_{profile}.png")
        stand, tuck = frontal_area(poses, "ride"), frontal_area(poses, "tuck")
        print(f"{profile}: seen from ahead, standing {stand:.2f} m², tucked {tuck:.2f} m², {tuck / stand:.2f} of it")


if __name__ == "__main__":
    main()
