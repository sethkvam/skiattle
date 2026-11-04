"""Write the probe tools/test_tree_collision.gd checks the streamed trunk and bough colliders against.

    python3 tools/tree_probe.py <probe.json> [city|baker|stevens|crystal]

Reads the trunk tiles pipeline/treekit.py writes and the bough tiles pipeline/boughs.py writes, as the
map's manifest.json trees.collision describes them (`col_<i>_<j>.bin` and `bough_<i>_<j>.bin`: 257 int32
cell offsets, then float32 [x, y_base, z, radius, height] per collider, Godot metres), and picks,
deterministically:

- hit: the trunk nearest the middle of the tile with the most trees that a ray along +x at 1 m above
  its base reaches across 8 m of clear ground, so the ray and an 8 m capsule slide (radius 0.35 m,
  1.7 m tall) meet it and nothing else; expect_x is its west surface;
- bough: likewise the small conifer nearest the middle of the tile with the most boughs: expect_x is
  its collider's west surface, and over_y a height just over the collider;
- trunk_only: the same ray at a conifer just over the 6 m limit and, in the city, a deciduous tree
  under it, which stop it at the trunk; their drawn crowns reach as far as the small conifer's;
- path: points every PATH_M across the bough tile, at chest height over the nearest tree's snow, that
  the test times riding through with the boughs and without;
- miss: the nearest pair of trunks to it, within 100 m, whose surfaces stand 1.5–4 m apart, with a 3 m
  ray at right angles through the middle of the gap that passes 0.3 m clear of every trunk;
- start: where the ray starts, so the camera's first fill holds both;
- teleport: the mean position of the trees in the tile with the most trees 3–5 km from start
  (else the nearest tile beyond 3 km).

Without bough tiles the probe fails and says what to rebuild: data from before R4 has none.

Stdlib only, so validate.sh can run it with any python3.
"""
import glob
import json
import math
import os
import struct
import sys

CLEAR_M, SLIDE_R = 8.0, 0.35           # the hit: clear ground west of the trunk, the sliding capsule
RAY_M, RAY_CLEAR_M, POOL_M = 3.0, 0.3, 100.0  # the miss: its ray, its clearance, how far from the hit
MAX_H = 6.0                            # pipeline/boughs.py MAX_H
JUST_OVER_M = 8.0                      # the tallest conifer trunk_only takes
SNOW_M, CHEST_M = 0.3, 1.0             # treekit.SINK: the snow over a base; the chest over the snow
PATH_M, PATH_LEN_M = 5.0, 1000.0       # the timed ride


def tiles(d, stem="col"):
    for p in sorted(glob.glob(os.path.join(d, f"{stem}_*.bin"))):
        data = open(p, "rb").read()
        offs = struct.unpack_from("<257i", data, 0)
        n = offs[256]
        recs = struct.unpack_from(f"<{5 * n}f", data, 257 * 4)
        yield p, [recs[5 * k:5 * k + 5] for k in range(n)]


class Grid:
    """Trunks by 8 m cell, for the neighbourhood queries."""

    def __init__(self, trunks, cell=8.0):
        self.cell, self.cells = cell, {}
        for t in trunks:
            self.cells.setdefault((math.floor(t[0] / cell), math.floor(t[2] / cell)), []).append(t)

    def near(self, x, z, r):
        c = self.cell
        out = []
        for i in range(math.floor((x - r) / c), math.floor((x + r) / c) + 1):
            for j in range(math.floor((z - r) / c), math.floor((z + r) / c) + 1):
                out += [t for t in self.cells.get((i, j), ()) if abs(t[0] - x) < r and abs(t[2] - z) < r]
        return out


def instances(path):
    """(x, y_base, z, crown radius, tree height) per instance of a treekit t_ or d_ buffer."""
    if not os.path.exists(path):
        return []
    data = open(path, "rb").read()
    n = len(data) // 48
    v = struct.unpack_from(f"<{12 * n}f", data, 0)
    return [(v[12 * k + 3], v[12 * k + 7], v[12 * k + 11], math.hypot(v[12 * k], v[12 * k + 2]), v[12 * k + 5])
            for k in range(n)]


def lane_clear(solid, x0, x1, z, skip_x):
    """Nothing but the tree at skip_x stands in the slide's lane along +x from x0 to x1 at z."""
    for o in solid.near((x0 + x1) / 2, z, (x1 - x0) / 2 + 3.0):
        if abs(o[0] - skip_x) > 1e-3 and x0 - o[3] - SLIDE_R < o[0] < x1 and abs(o[2] - z) < o[3] + SLIDE_R + 0.05:
            return False
    return True


def bough_probe(d, trunks, boughs, solid, grid):
    """The bough tile's probes: see the module's docstring."""
    tile, recs = max(boughs, key=lambda pt: len(pt[1]))
    cx, cz = sum(t[0] for t in recs) / len(recs), sum(t[2] for t in recs) / len(recs)
    for t in sorted(recs, key=lambda t: (round(math.hypot(t[0] - cx, t[2] - cz), 2), t[0], t[2])):
        x, y, z, r, h = t
        if lane_clear(solid, x - r - CLEAR_M, x + r + 1.0, z, x):
            break
    else:
        sys.exit("tree_probe: no small conifer with 8 m of clear ground to its west")
    y_ray = y + 1.0
    bough = {"from": [x - r - CLEAR_M, y_ray, z], "to": [x + r + 1.0, y_ray, z], "expect_x": x - r,
             "over_y": y + h + 0.2, "snow_y": y + SNOW_M, "tree": [x, y, z, r, h]}
    stem = os.path.basename(tile).removeprefix("bough_")
    only = []
    for kind, prefix, lo, hi in (("conifer just over the limit", "t_", MAX_H, JUST_OVER_M),
                                 ("deciduous under the limit", "d_", 0.0, MAX_H)):
        near = [q for q in instances(os.path.join(d, prefix + stem)) if lo <= q[4] < hi]
        near.sort(key=lambda q: (round(math.hypot(q[0] - cx, q[2] - cz), 2), q[0], q[2]))
        for q in near:
            trunk = [o for o in grid.near(q[0], q[2], 0.05)]
            if trunk and lane_clear(solid, q[0] - q[3] - CLEAR_M, q[0] + 1.0, q[2], q[0]):
                only.append({"kind": kind, "from": [q[0] - q[3] - CLEAR_M, q[1] + 1.0, q[2]], "to": [q[0] + 1.0, q[1] + 1.0, q[2]],
                             "expect_x": q[0] - trunk[0][3], "crown_m": round(q[3], 2)})
                break
    x0 = min(t[0] for t in recs)
    path = []
    for k in range(int(PATH_LEN_M / PATH_M)):
        px = x0 + k * PATH_M
        around = solid.near(px, cz, 40.0) or path[-1:] or [(px, recs[0][1], cz)]
        base = min(around, key=lambda o: (o[0] - px) ** 2 + (o[2] - cz) ** 2)[1]
        path.append([px, base + SNOW_M + CHEST_M, cz])
    return {"bough": bough, "trunk_only": only, "path": path, "bough_tile": [os.path.basename(tile), len(recs)]}


def main():
    out = sys.argv[1]
    area = sys.argv[2] if len(sys.argv) > 2 else "city"
    root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "game")
    game = root if area == "city" else os.path.join(root, "resorts", area)
    trees = json.load(open(os.path.join(game, "manifest.json")))["trees"]
    col = trees["collision"]
    game = root
    d = os.path.join(game, col["dir"].removeprefix("res://"))
    all_tiles = list(tiles(d))
    if not all_tiles:
        sys.exit(f"tree_probe: no col_*.bin in {d}")
    all_tiles.sort(key=lambda pt: -len(pt[1]))
    dense = all_tiles[0][1]
    trunks = [t for _, ts in all_tiles for t in ts]
    grid = Grid(trunks)
    boughs = list(tiles(d, "bough"))
    if not boughs:
        sys.exit(f"tree_probe: no bough_*.bin in {d}: this data predates R4. For the city rerun "
                 f"pipeline/51_runs.py, for a ski area pipeline/r50_export.py <area>, then make build.")
    solid = Grid(trunks + [t for _, ts in boughs for t in ts])
    hit = None
    cx, cz = sum(t[0] for t in dense) / len(dense), sum(t[2] for t in dense) / len(dense)
    for t in sorted(dense, key=lambda t: (round(math.hypot(t[0] - cx, t[2] - cz), 2), t[0], t[2])):
        x, y, z, r, h = t
        if h < 2.5 or r < 0.1:
            continue
        x0 = x - r - CLEAR_M
        blocked = [o for o in solid.near(x, z, CLEAR_M + 3) if o is not t
                   and x0 - o[3] - SLIDE_R < o[0] < x + r + 1.0 and abs(o[2] - z) < o[3] + SLIDE_R + 0.05]
        if not blocked:
            hit = t
            break
    if hit is None:
        sys.exit("tree_probe: no trunk with 8 m of clear ground to its west")
    x, y, z, r, h = hit
    y_ray = y + 1.0
    probe_hit = {"from": [x - r - CLEAR_M, y_ray, z], "to": [x + 1.0, y_ray, z], "expect_x": x - r,
                 "trunk": [x, y, z, r]}
    best = None
    for a in grid.near(x, z, POOL_M):
        for b in grid.near(a[0], a[2], 6.0):
            if (b[0], b[2]) <= (a[0], a[2]):
                continue
            dx, dz = b[0] - a[0], b[2] - a[2]
            dist = math.hypot(dx, dz)
            gap = dist - a[3] - b[3]
            if not 1.5 <= gap <= 4.0 or min(a[4], b[4]) < 2.5:
                continue
            ux, uz = dx / dist, dz / dist
            mx = a[0] + ux * (a[3] + gap / 2)
            mz = a[2] + uz * (a[3] + gap / 2)
            nx, nz = -uz, ux
            p0, p1 = (mx - nx * RAY_M / 2, mz - nz * RAY_M / 2), (mx + nx * RAY_M / 2, mz + nz * RAY_M / 2)
            clear = True
            for o in solid.near(mx, mz, RAY_M + 2.0):
                vx, vz = p1[0] - p0[0], p1[1] - p0[1]
                s = max(0.0, min(1.0, ((o[0] - p0[0]) * vx + (o[2] - p0[1]) * vz) / (vx * vx + vz * vz)))
                if math.hypot(o[0] - (p0[0] + s * vx), o[2] - (p0[1] + s * vz)) < o[3] + RAY_CLEAR_M:
                    clear = False
                    break
            if not clear:
                continue
            key = math.hypot(mx - x, mz - z)
            if best is None or key < best[0]:
                yb = max(a[1], b[1]) + 1.0
                best = (key, {"from": [p0[0], yb, p0[1]], "to": [p1[0], yb, p1[1]], "gap_m": round(gap, 2)})
    if best is None:
        sys.exit("tree_probe: no clear gap of 1.5-4 m between two trunks within 100 m")
    start = probe_hit["from"]
    centres = []    # densest first, as all_tiles is sorted
    for _, ts in all_tiles:
        mx, mz = sum(t[0] for t in ts) / len(ts), sum(t[2] for t in ts) / len(ts)
        centres.append((math.hypot(mx - start[0], mz - start[2]), [mx, sum(t[1] for t in ts) / len(ts) + 2.0, mz]))
    beyond = [c for c in centres if c[0] >= 3000.0]
    far = next((p for dist, p in beyond if dist <= 5000.0), None) or min(beyond, key=lambda c: c[0])[1]
    probe = {"area": area, "data_dir": col["dir"], "origin_xz": col["origin_xz"], "cell_m": col["cell_m"],
             "tile_m": col["cell_m"] * col["cells_per_tile"],
             "start": start, "hit": probe_hit, "miss": best[1], "teleport": far}
    probe.update(bough_probe(d, trunks, boughs, solid, grid))
    with open(out, "w") as f:
        json.dump(probe, f, indent=1)
    print(f"tree_probe: {area}: {len(trunks)} trunks in {len(all_tiles)} tiles; hit trunk r {r:.2f} m at x {x:.1f} "
          f"z {z:.1f}; gap {best[1]['gap_m']} m, {best[0]:.0f} m away; "
          f"{sum(len(b[1]) for b in boughs)} boughs in {len(boughs)} tiles -> {out}")


if __name__ == "__main__":
    main()
