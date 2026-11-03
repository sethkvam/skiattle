"""Bough colliders for the small conifers, streamed with the trunks by game/scripts/tree_collision.gd.

A conifer's drawn lower tier starts 0.16 of its height over a base sunk 0.3 m (treekit.conifer_mesh, SINK),
so a 5 m conifer's boughs reach down to shin height, 3 m out from a trunk collider a skier otherwise misses.

Each conifer under MAX_H gets one upright cylinder round its trunk, as tall as the trunk's collider:
  - a cylinder, not the drawn cone. The drawn tier rises about 44 deg on a 5 m tree with a 3.2 m crown,
    which rider.gd takes for snow (floor_max_angle 55 deg): the rider would ride up it and off the top. A
    cylinder's side is a wall from the snow up, met by the crash rule every other wall is.
  - CROWN_SHARE of the drawn radius. The rim of a bough is needles and twig and bends out of the way; a
    skier gets in among them before the thick inner limbs stop it. This share is a judgment, not a
    measurement.

The records are read back from the conifers' instance buffers (t_<i>_<j>.bin), so they hold exactly the
trees that are drawn, and every writer of those buffers calls write_tiles() after it.

Writes bough_<i>_<j>.bin beside the trunks' col_<i>_<j>.bin, in the same layout: 257 int32 cell offsets (16 x 16
cells of 64 m), then float32 [x, y_base, z, radius, height] per conifer, Godot metres. A tile without small
conifers has no file.
"""
import re

import numpy as np

MAX_H = 6.0                 # m: taller conifers keep trunk colliders only (their boughs start over 0.66 m up)
CROWN_SHARE = 0.5           # of the drawn crown radius
TRUNK_H = 0.5               # treekit.TRUNK_H: the fraction of the tree's height its collider stands
PISTE_M = 12.0              # m either side of a ski area's line kept clear of them: test_runs.gd's MAX_OFFSET, how far
                            # a rider may stray from a line. A piste is cut and brushed; a city street isn't.
TILE_RE = re.compile(r"t_(-?\d+)_(-?\d+)\.bin$")


def from_instances(buf):
    """Rows (x, y_base, z, crown radius, tree height) of the small conifers in one tile's instance buffer."""
    buf = np.asarray(buf, np.float32).reshape(-1, 12)
    h = buf[:, 5]
    small = buf[h < MAX_H]
    return np.column_stack([small[:, 3], small[:, 7], small[:, 11], np.hypot(small[:, 0], small[:, 2]), small[:, 5]])


def small_conifers(d):
    """(x, y_base, z, crown radius, tree height) of every small conifer drawn from the buffers in directory d."""
    rows = [from_instances(np.fromfile(p, np.float32)) for p in sorted(d.glob("t_*.bin"))]
    return np.vstack(rows) if rows else np.zeros((0, 5), np.float32)


def on_lines(xz, reach, line_tree):
    """Which small conifers (plan positions) stand within reach (m, or one per conifer) of a run's line, and so
    are cleared whole, as a run clears the trunks on its line. line_tree: a cKDTree of the lines' points in the same
    plan frame, 0.5 m apart. In the city the reach is the drawn crown, which keeps the line about 1.6 m from the
    collider; at a ski area it is PISTE_M."""
    if not len(xz):
        return np.zeros(0, bool)
    dist, _ = line_tree.query(xz)
    return dist < reach


def write_tiles(d, collision, tile_m):
    """Replaces the bough tiles in directory d from its conifer instance buffers. collision: the manifest's
    trees.collision (origin_xz, cell_m, cells_per_tile). Returns the manifest's trees.collision.boughs."""
    ox, oz = collision["origin_xz"]
    cm, cells = collision["cell_m"], collision["cells_per_tile"]
    for old in d.glob("bough_*.bin"):
        old.unlink()
    tiles = []
    for p in sorted(d.glob("t_*.bin")):
        i, j = (int(q) for q in TILE_RE.search(p.name).groups())
        row = from_instances(np.fromfile(p, np.float32))
        if not len(row):
            continue
        rec = np.column_stack([row[:, 0], row[:, 1], row[:, 2], CROWN_SHARE * row[:, 3], TRUNK_H * row[:, 4]])
        ci = np.clip(np.floor((rec[:, 0] - ox - i * tile_m) / cm), 0, cells - 1).astype(int)
        cj = np.clip(np.floor((rec[:, 2] - oz - j * tile_m) / cm), 0, cells - 1).astype(int)
        cell = cj * cells + ci
        order = np.argsort(cell, kind="stable")
        off = np.searchsorted(cell[order], np.arange(cells * cells + 1)).astype(np.int32)
        with open(d / f"bough_{i}_{j}.bin", "wb") as f:
            f.write(off.tobytes())
            f.write(rec[order].astype(np.float32).tobytes())
        tiles.append([i, j, int(len(rec))])
    return {"file": "bough_{i}_{j}.bin", "max_tree_m": MAX_H, "crown_share": CROWN_SHARE,
            "record": ["x", "y_base", "z", "radius", "height"], "count": int(sum(t[2] for t in tiles)), "tiles": tiles}
