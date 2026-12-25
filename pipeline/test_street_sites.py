#!/usr/bin/env python3
"""Checks 57_street_sites.py (task V14) on made-up streets, with no city data. Each rule gets a fixture that breaks it on
one stretch of a wall that otherwise holds two sites, so a pass shows the rule rejects that stretch, names it, and leaves
the other alone. The exclusions go in as the files the game reads (secrets.json, features.json, ...), in their shape."""
import importlib.util
import json
import os
import pathlib
import sys
import tempfile
from types import SimpleNamespace

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))                       # -I leaves this folder off the path

import numpy as np
import shapely
import trimesh
from shapely.geometry import LineString, Polygon, box

spec = importlib.util.spec_from_file_location("street_sites", HERE / "57_street_sites.py")
S = importlib.util.module_from_spec(spec)
sys.modules["street_sites"] = S
spec.loader.exec_module(S)
from config import ORIGIN_E, ORIGIN_N

failures = []


def check(what, ok):
    if not ok:
        failures.append(what)
        print(f"FAIL: {what}")


# In plan x is east and n north, z = -n. A street runs along n = 0, 8 m wide; HOUSE stands north of it with one wall
# on it, 9 m from its middle, long enough for two stretches: x 10.4 to 20 and 20 to 29.6.
HOUSE = box(10, 9, 30, 20)


def flat(x, n):
    return np.full(np.broadcast(np.asarray(x, float), np.asarray(n, float)).shape, 50.0)


def rows(*geoms, **over):
    """Building rows with a 10 m wall over the flat ground, and `over` by column: {column: {row: value}}."""
    k = len(geoms)
    b = SimpleNamespace(geometry=np.array(geoms, object), bid=np.arange(101, 101 + k), code=np.full(k, 3),
                        rgba=np.tile([142, 86, 68, 128], (k, 1)), top=np.full(k, 60.0), bottom=np.full(k, 48.0),
                        kind=np.full(k, "retail", object), replaced=np.zeros(k, bool), hanging=np.zeros(k, bool),
                        skybridge=np.zeros(k, bool), is_part=np.zeros(k, bool))
    for column, values in over.items():
        for i, v in values.items():
            getattr(b, column)[i] = v
    return b


def ways(*lines, width=8.0, kind="residential"):
    return SimpleNamespace(lines=np.array(lines, object), width=np.full(len(lines), width), kind=np.full(len(lines), kind, object))


ROAD = ways(LineString([(-300, 0), (300, 0)]))


def lay(b, zones=None, ground=flat, streets=ROAD, roads=None, sea_y=-np.inf, **kw):
    return S.build(b, streets, roads or streets, zones or {}, ground, sea_y, **kw)


def rejects_one(what, reason, got, sites=1):
    """`got` turned down one stretch for `reason`, kept `sites`, and counted nothing else."""
    found = {k: v for k, v in got.reject_counts.items() if v}
    check(f"{what}: one {reason}, {sites} site(s) left (got {found}, {len(got.sites)} sites)",
          found == {reason: 1} and len(got.sites) == sites)


# --- a plain wall
got = lay(rows(HOUSE))
check("a plain wall takes two sites", len(got.sites) == 2 and not got.rejects)
q = min(got.sites, key=lambda q: q["at"][0])
check("a site stands on its wall, on the ground, in the Godot frame", q["at"] == [15.2, 50.0, -9.0] and q["normal"] == [0.0, 1.0])
check("its face is the wall's own normal", q["face"] == [0.0, 1.0])
# A wall that bends by 6 cm in its middle is one wall, whose sites look one way; each has the normal of its own edge.
bent = sorted(lay(rows(Polygon([(10, 9), (20, 8.94), (30, 9), (30, 20), (10, 20)]))).sites, key=lambda q: q["at"][0])
check("a site on a wall that bends has the normal of the edge it stands on, to 8 decimals",
      [q["normal"] for q in bent] == [[0.0, 1.0]] * 2 and [q["face"] for q in bent] == [[-0.00599989, 0.999982], [0.00599989, 0.999982]])
check("its clearance runs to the kerb", q["clearance_m"] == 5.0 and not q["uncertain"])
check("it carries the building's identity",
      (q["building_id"], q["building_class"], q["facade_rgba"], q["building"], q["street"]) == (101, 3, [142, 86, 68, 128], "retail", "residential"))
check("what isn't known is null", q["sidewalk_m"] is None)
check("its roof is named, with the roof's cell", q["roof"] == got.roofs[0]["id"] and q["roof_cell"] == [0, -1])
check("a mapped sidewalk is measured", lay(rows(HOUSE), sidewalks=np.array([LineString([(-50, 6), (50, 6)])])).sites[0]["sidewalk_m"] == 3.0)
check("a wall behind another building is no candidate", len(lay(rows(HOUSE, box(5, 25, 35, 30))).sites) == 2)

# --- the rows that are left out. Their walls are still counted, both stretches of each.
for column in ("replaced", "hanging"):
    got = lay(rows(HOUSE, box(50, 9, 70, 20), **{column: {1: True}}))
    reason = {"replaced": "replaced_row"}.get(column, column)
    check(f"a {column} row loses its walls and no other", got.reject_counts[reason] == 2 and {q["building_id"] for q in got.sites} == {101})

# --- a stepped building: a podium and a tier set back on it, whose wall shows only above the podium's roof
TIER = box(16, 12, 26, 18)
b = rows(HOUSE, TIER, is_part={1: True}, top={1: 90.0})
got = lay(b)
check("a tier's wall is turned down, the podium's keeps its sites", got.reject_counts["upper_tier"] == 1 and len(got.sites) == 2)
podium, tier = [next(q for q in got.roofs if q["tier"] == t) for t in (False, True)]
check("both roofs are there, each at its own height", (podium["at"][1], tier["at"][1]) == (60.0, 90.0))
x, n, r = podium["at"][0], -podium["at"][2], podium["radius_m"]
check("the podium's free circle keeps off the tier", shapely.distance(shapely.Point(x, n), TIER) >= r + S.PARAPET_M - 0.02)
check("and inside its own edge", shapely.distance(shapely.Point(x, n), HOUSE.boundary) >= r + S.PARAPET_M - 0.02)
got = lay(rows(HOUSE, TIER, TIER, is_part={1: True, 2: True}, top={1: 90.0, 2: 90.0}, bid={2: 102}))
check("a tier cut twice is one roof", got.roof_reject_counts["duplicate"] == 1 and len(got.roofs) == 2)
check("a part beside a building is no tier", lay(rows(HOUSE, box(30, 9, 50, 20), is_part={1: True})).reject_counts["upper_tier"] == 0)
got = lay(rows(box(10, 9, 22, 20), top={0: 60.0}), ground=lambda x, n: np.where(np.asarray(n, float) > 14, 61.0, 50.0))
check("a roof the hill comes through is left out, the front is kept", got.roof_reject_counts["buried"] == 1 and len(got.sites) == 1
      and got.sites[0]["roof"] is None and got.sites[0]["roof_cell"] is None)
check("so is one too small", lay(rows(box(10, 9, 22, 11.5))).roof_reject_counts["small"] == 1)

# --- the game's own files, each touching the first stretch only
COURSE = {"name": "Run", "points": [[14.0, 50.0, 60.0], [14.0, 50.0, -2.0]]}
DOOR = {"doors": [{"at": [12.0, 50.0, -6.0]}], "line": [[12.0, 50.0, 8.0], [12.0, 50.0, -6.0]]}
ZONES = {
    "secret_door": S.secret_zones({"buildings": [DOOR]}),
    "secret_hole": S.secret_zones({"buildings": [{"doors": [], "holes": [[12.0, -6.0], [14.0, -6.0]]}]}),
    "street_spot": S.spot_zones({"spots": [{"kind": "ledge", "line": [[12.0, 50.0, -6.0], [15.0, 50.0, -6.0]]}]}),
    "feature": S.feature_zones({"features": [{"frame": {"origin": [14.0, 50.0, 0.0], "heading_deg": 0.0}, "across": [-2.0, 2.0],
                                              "profile": [[0.0, 50.0], [6.0, 52.0]]}]}, []),
    "bus_stop": S.stop_zones({"routes": [{"seattle_xz": [12.0, 6.6]}]}),    # 14 m from the first front: maps.gd's STOP_RADIUS is 15
    "course": S.course_zones([COURSE]),
}
for reason, zone in ZONES.items():
    rejects_one(f"{reason} from its file", reason, lay(rows(HOUSE), zone))
got = lay(rows(HOUSE), S.stop_zones({"routes": [{"seattle_xz": [12.0, 8.6]}]}))     # 16 m from it
check("a bus stop 16 m from a front, past maps.gd's boarding radius, leaves it alone", got.reject_counts["bus_stop"] == 0 and len(got.sites) == 2)
rejects_one("a skatepark, a point with an area", "street_spot",
            lay(rows(HOUSE), S.spot_zones({"spots": [{"kind": "skatepark", "area_m2": 50.0, "line": [[12.0, 50.0, -2.5]]}]})))
rejects_one("the way up to a secret door, beyond the door's own ring", "secret_door",
            lay(rows(HOUSE), S.secret_zones({"buildings": [{"doors": [{"at": [0.0, 50.0, -4.0]}], "line": [[0, 50, -4], [12, 50, -6]]}]})))
rejects_one("lowered ground round a secret", "secret_hole",
            lay(rows(HOUSE), S.secret_zones({"buildings": [{"doors": [], "lowered": [[12.0, -6.0, 49.0]]}]})))
got = S.feature_zones({"features": [{"frame": {"run": "Run", "s0": 50.0}, "across": [-3.0, 1.0], "profile": [[0.0, 50.0], [12.0, 51.0]]}]}, [COURSE])
rejects_one("a feature on a run", "feature", lay(rows(HOUSE), {"feature": [shapely.buffer(got["feature"][0], 1.0)]}))
check("which reaches only along its own stretch of it", got["feature"][0].bounds[1] == -10 - 5)

# --- a landmark's model: its _facade node, then its painted one
with tempfile.TemporaryDirectory() as tmp:
    for node, reason in (("tower_facade-col", "facade_landmark"), ("tower-col", "landmark_model")):
        m = trimesh.creation.box((2, 8, 2), transform=trimesh.transformations.translation_matrix((12.0, 54.0, -6.0)))
        high = trimesh.creation.box((2, 8, 2), transform=trimesh.transformations.translation_matrix((26.0, 80.0, -6.0)))
        scene = trimesh.Scene()
        scene.add_geometry(trimesh.util.concatenate([m, high]), node_name=node, geom_name=node)
        scene.export(f"{tmp}/{node}.glb")
        zone = S.landmark_zones([pathlib.Path(f"{tmp}/{node}.glb")], flat)
        rejects_one(f"a landmark's {node}, whose part overhead bothers nobody", reason, lay(rows(HOUSE), zone))

# --- the streets' own: shapes as load_streets() makes them
for reason in ("gate", "entrance", "path", "barrier", "water"):
    rejects_one(f"a {reason}", reason, lay(rows(HOUSE), {reason: [shapely.Point(14, 8).buffer(1.0)]}))
cross = ways(LineString([(-300, 0), (300, 0)]), LineString([(4, 0), (4, 100)]), LineString([(4, 0), (4, -100)]))
cross.lines[0] = LineString([(-300, 0), (4, 0), (300, 0)])
corner = S.junction_zones(cross.lines, np.full(3, 14.0))
check("streets that cross make one junction, and a bend none", len(corner) == 1
      and not S.junction_zones([LineString([(0, 0), (5, 0), (9, 4)])], [8.0]))
got = lay(rows(HOUSE), {"intersection": corner})
rejects_one("a corner building", "intersection", got)
check("the stretch away from the junction stays", got.sites[0]["at"][0] > 20)

# --- the wall and the ground
FLUSH = box(16, 9, 26, 15)    # a tier standing on the wall, over its second stretch's middle (24.8) and not its first (15.2)
got = lay(rows(HOUSE, FLUSH, is_part={1: True}, top={1: 90.0}))
check("a taller tier flush on the wall lifts the wall's top where it stands, and only there",
      sorted((q["at"][0], q["wall_top_y"]) for q in got.sites) == [(15.2, 60.0), (24.8, 90.0)])
check("a tier set back from the wall does not", [q["wall_top_y"] for q in lay(rows(HOUSE, TIER, is_part={1: True}, top={1: 90.0})).sites] == [60.0, 60.0])
# The ground at 62 buries the footprint's own roof (60) while the tier flush on its second stretch (90) would lift wall_top_y to 90
# and let low_wall pass: both stretches are rejected as buried_wall. The test above shows the lift on the same wall over flat 50 ground.
got = lay(rows(HOUSE, FLUSH, is_part={1: True}, top={1: 90.0}), ground=lambda x, n: np.full(np.broadcast(np.asarray(x, float), np.asarray(n, float)).shape, 62.0))
found = {k: v for k, v in got.reject_counts.items() if v}
check(f"a wall whose own roof the ground buries is rejected under a taller flush tier, not lifted (got {found}, {len(got.sites)} sites)",
      found == {"upper_tier": 1, "buried_wall": 2} and not got.sites)
rejects_one("a short wall", "short_wall", lay(rows(HOUSE, box(40, 9, 44, 20))), sites=2)
rejects_one("a corner a neighbour's bay covers", "unsupported_corner", lay(rows(HOUSE, box(28.4, 5, 30, 8.9))))
rejects_one("a corner whose ground falls below the wall", "unsupported_corner",
            lay(rows(HOUSE), ground=lambda x, n: np.where(np.asarray(x, float) < 12, 47.0, 50.0) + 0 * np.asarray(n, float)))
got = lay(rows(HOUSE), roads=ways(ROAD.lines[0], LineString([(0, 3), (16, 3)])))
rejects_one("a narrow sidewalk", "narrow_sidewalk", got)
check("a clearance near the limit is uncertain", lay(rows(HOUSE), streets=ways(ROAD.lines[0], width=11.0)).sites[0]["uncertain"])


def hill(x, n):      # 45 % along the wall, from x = 20 west
    return 50.0 + 0.45 * np.maximum(20.0 - np.asarray(x, float), 0) + 0 * np.asarray(n, float)


got = lay(rows(HOUSE, top={0: 70.0}), ground=hill)
rejects_one("a steep street", "steep", got)
got = lay(rows(HOUSE, top={0: 70.0}), ground=lambda x, n: 50.0 + 0.2 * np.asarray(x, float) + 0 * np.asarray(n, float))
check("a gentler one keeps its sites, with the slope", [round(abs(q["slope_along"]), 2) for q in got.sites] == [0.2, 0.2])
rejects_one("a wall the hill leaves too low", "low_wall", lay(rows(box(10, 9, 22, 20), top={0: 52.5})), sites=0)
rejects_one("no ground under it", "missing_data", lay(rows(HOUSE), ground=lambda x, n: np.where(np.asarray(x, float) < 12, np.nan, 50.0)))
rejects_one("the Sound under it", "water", lay(rows(HOUSE), ground=lambda x, n: np.where(np.asarray(x, float) < 20, 48.5, 50.0), sea_y=48.2))
got = lay(rows(HOUSE, box(10, 9.5, 30, 19)))
check("a wall drawn twice, the second behind the first, gives one set of sites", len(got.sites) == 2)
got = lay(rows(box(10, 9, 22, 20), box(10.4, 9, 22.4, 20)))
check("overlapping outlines leave no two sites in one place", len({tuple(q["at"]) for q in got.sites}) == len(got.sites) <= 1)

# --- cells: both sides of zero, on a seam, and one owner each
row = [box(x, 9, x + 12, 20) for x in (-70, -6, 58, 122)]
got = lay(rows(*row))
cells = S.cells_of(got)
tiles = S.shards(got)
check("a site on a seam belongs to the cell it starts", S.cell_of(64.0, 0.0) == (1, 0) and S.cell_of(-0.01, -64.0) == (-1, -1)
      and S.cell_of(0.0, -0.01) == (0, -1))
check("the middles on x = -64, 0, 64 and 128 fall in cells -1, 0, 1 and 2",
      sorted(c for c, v in cells.items() if v["sites"]) == [(-1, -1), (0, -1), (1, -1), (2, -1)])
names = [q["id"] for v in cells.values() for kind in ("sites", "roofs") for q in v[kind]]
check("each site and roof is in one file", len(names) == len(set(names)) == len(got.sites) + len(got.roofs) == 8)
check("a roof over a seam names both cells and is owned by the one its middle is in",
      all(len(q["cells"]) == 2 and list(S.cell_of(q["at"][0], q["at"][2])) in q["cells"] for q in got.roofs))
check("a site finds its roof where it says", all(q["roof"] in {r["id"] for r in cells[tuple(q["roof_cell"])]["roofs"]} for q in got.sites))
check("tiles are 16 cells square, on both sides of zero", S.tile_of((15, 15)) == (0, 0) and S.tile_of((16, -16)) == (1, -1)
      and S.tile_of((-1, -17)) == (-1, -2))
check("these cells are in two tiles, each cell keyed cx,cz with all its sites and roofs",
      sorted(tiles) == [(-1, -1), (0, -1)] and tiles[(-1, -1)]["cells"].keys() == {"-1,-1"}
      and tiles[(0, -1)]["cells"].keys() == {"0,-1", "1,-1", "2,-1"}
      and sum(len(c["sites"]) + len(c["roofs"]) for t in tiles.values() for c in t["cells"].values()) == 8)
check("a tile carries V12's grid contract whole, and its own format version apart",
      all(t["grid"] == {"schema_version": 1, "cell_m": 64.0, "origin_xz": [0.0, 0.0], "units": "m"} and t["format_version"] == 2
          and "schema_version" not in t and "cell_m" not in t for t in tiles.values()))

# --- the same input in another order, its rings begun at another corner
many = [HOUSE, TIER, *row[:2], box(50, 9, 56, 20), box(80, 9, 100, 20), box(80.5, 9, 100.5, 20)]
zones = ZONES["course"] | ZONES["street_spot"]
one = lay(rows(*many, is_part={1: True}, top={1: 90.0}), zones, streets=cross)
order = np.random.default_rng(3).permutation(len(many))
b = rows(*many, is_part={1: True}, top={1: 90.0})
for k, v in vars(b).items():
    setattr(b, k, v[order])
b.geometry = np.array([Polygon(np.roll(np.array(g.exterior.coords)[:-1], 2, axis=0)) for g in b.geometry], object)
back = [2, 0, 1]
two = lay(b, {k: v[::-1] for k, v in zones.items()}, streets=SimpleNamespace(lines=cross.lines[back], width=cross.width[back], kind=cross.kind[back]))


def files_of(got):
    tiles = S.shards(got)
    return {c: S.dump(v) for c, v in tiles.items()} | {"index": S.dump(S.index_of(got, tiles, {"b": "2", "a": "1"})), "bad": S.dump(got.rejects)}


check("reordered input gives the same files, byte for byte", files_of(one) == files_of(two) and len(one.sites) > 4 and len(one.rejects) > 2)
index = json.loads(files_of(one)["index"])
check("the index accounts for every candidate", index["candidates"] == index["sites"] + sum(index["reject_counts"].values())
      and set(index["reject_counts"]) == set(S.REASONS) and set(index["roof_reject_counts"]) == set(S.ROOF_REASONS))
check("and carries V12's grid contract under `grid`, the UTM origin apart, and its own format version",
      (index["grid"], index["origin"]["crs"], index["origin"]["easting"], index["origin"]["northing"], index["format_version"], index["shard_m"], index["tile_cells"])
      == ({"schema_version": 1, "cell_m": 64.0, "origin_xz": [0.0, 0.0], "units": "m"}, "EPSG:32610", ORIGIN_E, ORIGIN_N, 2, 1024, 16)
      and "schema_version" not in index and "cell_m" not in index and list(index["sources"]) == ["a", "b"]
      and sum(index["class_counts"].values()) == index["sites"])
check("the index lists each tile with its cells, sites and roofs", index["cells"] == sum(t[2] for t in index["tiles"])
      and sum(t[3] for t in index["tiles"]) == index["sites"] and sum(t[4] for t in index["tiles"]) == index["roofs"]
      and [t[:2] for t in index["tiles"]] == sorted(t[:2] for t in index["tiles"]))

# The mask: each tile's 256 cells, every bit against the cells its file has, read the way README tells V7 to.
packed = S.shards(one)
wrong = []
for tx, tz, *_, mask in index["tiles"]:
    for cz in range(tz * 16, tz * 16 + 16):
        for cx in range(tx * 16, tx * 16 + 16):
            bit = (cz - tz * 16) * 16 + (cx - tx * 16)
            if bool(int(mask[63 - bit // 4], 16) >> bit % 4 & 1) != (f"{cx},{cz}" in packed[tx, tz]["cells"]):
                wrong.append((cx, cz))
check("each tile's mask is 64 lowercase hex digits, every one of its 256 bits right", not wrong and len(index["tiles"]) > 1 and all(
    len(t) == 6 and len(t[5]) == 64 and set(t[5]) <= set("0123456789abcdef") and int(t[5], 16).bit_count() == t[2] for t in index["tiles"]))
check("the mask's corners, worked by hand, on both sides of zero", S.cell_mask((0, 0), ["0,0"]) == "0" * 63 + "1"
      and S.cell_mask((0, 0), ["15,0", "0,1"]) == "0" * 59 + "18000" and S.cell_mask((-1, -1), ["-1,-1"]) == "8" + "0" * 63
      and S.cell_mask((-1, 0), ["-16,0", "-13,0"]) == "0" * 63 + "9" and S.cell_mask((2, -3), []) == "0" * 64)

def link(at, to):
    """Links folder `at` to `to` and says whether it is a symlink: Windows without Developer Mode makes only junctions."""
    try:
        at.symlink_to(to, target_is_directory=True)
        return True
    except OSError:
        if os.name != "nt":
            raise
        import _winapi
        _winapi.CreateJunction(str(to), str(at))
        return False


# --- writing: never through a link into another checkout
with tempfile.TemporaryDirectory() as tmp:
    tmp = pathlib.Path(tmp).resolve()
    main, mine = tmp / "main", tmp / "mine"
    (main / "assets" / "street_sites").mkdir(parents=True)
    (main / "assets" / "street_sites" / "index.json").write_text("main's")
    (mine / "assets").mkdir(parents=True)
    out = mine / "assets" / "street_sites"
    if not link(out, main / "assets" / "street_sites"):
        out.rmdir()  # S.write() unlinks a symlink, the one kind link_main_data.sh makes of this folder
    done = S.write(one, {"a": "1"}, out, mine)
    check("a linked folder becomes this checkout's own", not out.is_symlink() and (out / "index.json").exists())
    check("and the main checkout's is untouched", [p.name for p in (main / "assets" / "street_sites").iterdir()] == ["index.json"]
          and (main / "assets" / "street_sites" / "index.json").read_text() == "main's")
    names = sorted(p.name for p in out.iterdir())
    check("it holds tile files, the index and a .gdignore so Godot imports none of it",
          names == sorted([".gdignore", "index.json", *(f"tile_{x}_{z}.json" for x, z in S.shards(one))]) and (out / ".gdignore").read_bytes() == b""
          and done.tiles == done.written == len(S.shards(one)) > 1 and done.kept == done.removed == 0)
    check("its tile files are the bytes dump() makes, with no carriage returns", all(
        (out / f"tile_{x}_{z}.json").read_bytes() == S.dump(v).encode() and b"\r" not in (out / f"tile_{x}_{z}.json").read_bytes() for (x, z), v in S.shards(one).items()))
    check("the files read back as the grid the game checks", json.loads((out / "index.json").read_text())["grid"]
          == json.loads((out / f"tile_{next(iter(S.shards(one)))[0]}_{next(iter(S.shards(one)))[1]}.json").read_text())["grid"])
    before = {p.name: p.read_bytes() for p in out.iterdir()}
    stamp = {p.name: p.stat().st_mtime_ns for p in out.glob("tile_*.json")}
    (out / "cell_99_99.json").write_text("stale")
    (out / "tile_99_99.json").write_text("stale")
    again = S.write(one, {"a": "1"}, out, mine)
    check("a second write gives the same files and clears the stale ones", {p.name: p.read_bytes() for p in out.iterdir()} == before
          and (again.written, again.kept, again.removed) == (0, done.tiles, 2))
    check("and leaves a tile whose bytes are unchanged unwritten", {p.name: p.stat().st_mtime_ns for p in out.glob("tile_*.json")} == stamp)
    first = next(iter(S.shards(one)))
    (out / f"tile_{first[0]}_{first[1]}.json").write_text("changed")
    check("a tile that differs is written again", S.write(one, {"a": "1"}, out, mine).written == 1
          and {p.name: p.read_bytes() for p in out.iterdir()} == before)
    (tmp / "linked").mkdir()
    link(tmp / "linked" / "assets", main / "assets")
    try:
        S.write(one, {}, tmp / "linked" / "assets" / "street_sites", tmp / "linked")
        check("a linked parent folder stops the write", False)
    except SystemExit:
        check("and leaves the main checkout alone", (main / "assets" / "street_sites" / "index.json").read_text() == "main's")

# --- a source path under a data/ that is a link or junction to another disk (a worktree's, or the symlink fallback)
with tempfile.TemporaryDirectory() as tmp:
    tmp = pathlib.Path(tmp).resolve()
    (tmp / "main" / "data" / "out").mkdir(parents=True)
    (tmp / "main" / "data" / "out" / "buildings.gpkg").write_text("x")
    (tmp / "mine").mkdir()
    link(tmp / "mine" / "data", tmp / "main" / "data")
    (tmp / "mine" / "pipeline").mkdir()
    (tmp / "mine" / "pipeline" / "57.py").write_text("x")
    check("a file under a linked data/ is named from the checkout's root, not from where the link leads",
          S.rel(tmp / "mine" / "data" / "out" / "buildings.gpkg", tmp / "mine") == "data/out/buildings.gpkg")
    check("a file whose folder is a link to elsewhere, and a plain one, likewise",
          S.rel(tmp / "mine" / "pipeline" / "57.py", tmp / "mine") == "pipeline/57.py"
          and S.rel(tmp / "mine" / "data" / "out" / "buildings.gpkg", tmp / "main") == "data/out/buildings.gpkg")
    check("one outside the checkout is named by where it is", S.rel(tmp / "elsewhere.txt", tmp / "mine") == (tmp / "elsewhere.txt").as_posix())

print(f"test_street_sites: {'all pass' if not failures else f'{len(failures)} failed'}")
sys.exit(1 if failures else 0)
