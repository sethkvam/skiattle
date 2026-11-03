"""The city's streets as places to be put back on in free-ride -> game/streets.json (about 15 s).

    ../.tools/env/bin/python free_ride_streets.py

Task R2: falling off the map puts the rider back on the nearest street. The game has only its runs'
lines, which leave most of the city far from one, so this reads the OSM streets 51_runs.py routes on
(data/work/osm.gpkg), less footpaths, steps, tunnels and bridges, whose ground is not the street. It
walks each one every STEP_M and keeps the walked point nearest the middle of each CELL_M square of the
map. Rounded to the metre that's a small tracked file, like game/features.json. scripts/free_ride.gd
reads it and turns away any point that is under water or a roof on the ground the game built.
"""
import json
import time
from pathlib import Path

import geopandas as gpd
import numpy as np

ROOT = Path(__file__).resolve().parent.parent
WORK = ROOT / "data" / "work"
OUT = ROOT / "game" / "streets.json"
MANIFEST = ROOT / "game" / "manifest.json"
CRS = "EPSG:26910"
STREETS = ("motorway_link", "primary", "primary_link", "secondary", "secondary_link", "tertiary", "tertiary_link",
           "residential", "unclassified", "living_street", "service")
STEP_M = 10.0
CELL_M = 100.0


def main():
    t0 = time.time()
    m = json.loads(MANIFEST.read_text())
    e0, n0 = m["origin_utm10n"]
    x0, z0, x1, z1 = m["aoi_godot"]
    names = ",".join(f"'{h}'" for h in STREETS)
    g = gpd.read_file(WORK / "osm.gpkg", layer="lines", columns=["highway", "other_tags"],
                      where=f"highway IN ({names})").to_crs(CRS)
    tags = g.other_tags.fillna("")
    g = g[~tags.str.contains('"tunnel"=>"') & ~tags.str.contains('"bridge"=>"') & ~tags.str.contains('"indoor"=>"yes"')]
    print(f"{len(g)} street ways, {g.length.sum() / 1000.0:.0f} km")
    best = {}
    walked = 0
    for line in g.geometry:
        for d in np.arange(0.0, line.length + STEP_M / 2.0, STEP_M):
            p = line.interpolate(min(d, line.length))
            x, z = p.x - e0, n0 - p.y  # the Godot frame: x east, z south
            if not (x0 <= x <= x1 and z0 <= z <= z1):
                continue
            walked += 1
            cell = (int(x // CELL_M), int(z // CELL_M))
            off = np.hypot(x - (cell[0] + 0.5) * CELL_M, z - (cell[1] + 0.5) * CELL_M)
            if cell not in best or off < best[cell][0]:
                best[cell] = (off, round(x), round(z))
    xz = []
    for cell in sorted(best):
        xz += [best[cell][1], best[cell][2]]
    OUT.write_text(json.dumps({
        "about": "Places on the city's streets for free-ride to put a rider back on (task R2): one point per "
                 f"{CELL_M:.0f} m square, walked along the OSM streets every {STEP_M:.0f} m by "
                 "pipeline/free_ride_streets.py, less tunnels and bridges. xz is x0, z0, x1, z1, ... in metres in the "
                 "Godot frame (x east, z south).",
        "cell_m": CELL_M, "xz": xz}, separators=(",", ":")) + "\n")
    print(f"{walked} points walked, {len(xz) // 2} kept, {OUT.stat().st_size / 1000.0:.0f} kB in {time.time() - t0:.1f}s")


if __name__ == "__main__":
    main()
