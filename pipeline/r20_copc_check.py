"""Are Planetary Computer's COPC tiles of Baker's flight the same returns as USGS rockyweb's LAZ tiles?

usage: r20_copc_check.py baker <quad> [<quad> ...]     e.g. G5116 G6208 (tiles in raw/laz/)
       r20_copc_check.py baker --grid <dir>          K1's tiles gridded from COPC vs <dir>/dtm, <dir>/dsm

For each tile: both headers (point count, bounds, horizontal and vertical CRS and units) and the
class counts, then the points matched one to one by pulse (GPS time, return number and count, scan
channel, flight line). The LAZ points go through r20_lidar's own conversion (EPSG:2927 feet ->
EPSG:3740 on their datum, Z * 1200/3937); the COPC points are taken as they are (NAD83 / UTM 10N,
NAVD88 metres). Reports the coordinate differences of the matched points and what the unmatched
ones are: their classes, flags, extent, flight lines, and their height against the ground K1 gridded
(out/dem_1m.tif). -> work/copc_vs_laz.json.
"""
import json
import sys
import time
from pathlib import Path

import numpy as np
import pdal
import rasterio
from pyproj import CRS as ProjCRS, Transformer

sys.path.insert(0, str(Path(__file__).resolve().parent))   # run as `python -I` (it reads downloads)
import pckit  # noqa: E402
from resorts import Resort  # noqa: E402

FIELDS = ("X", "Y", "Z", "GpsTime", "ReturnNumber", "NumberOfReturns", "ScanChannel", "PointSourceId",
          "Classification", "Intensity", "ScanAngleRank", "Withheld", "Overlap")
KEY = ("GpsTime", "ReturnNumber", "NumberOfReturns", "ScanChannel", "PointSourceId")   # one pulse's one return
COPC_BBOX = (-121.7193, 48.8269, -121.6224, 48.8797)


def read(stage):
    p = pdal.Pipeline(json.dumps([stage]))
    p.execute()
    a = p.arrays[0]
    md = p.metadata["metadata"][stage["type"]]
    return a, md


def flags(a):
    """COPC (LAS 1.4 format 6) packs the flags into ClassFlags; readers.las splits them."""
    if "ClassFlags" in a.dtype.names:
        return (a["ClassFlags"] & 4) > 0, (a["ClassFlags"] & 8) > 0
    return a["Withheld"] > 0, a["Overlap"] > 0


def crs_summary(wkt):
    c = ProjCRS.from_wkt(wkt)
    subs = c.sub_crs_list if c.is_compound else [c]
    h = subs[0].source_crs if subs[0].is_bound else subs[0]
    out = {"name": c.name, "horizontal": f"EPSG:{h.to_epsg()} {h.name}", "horizontal_unit": h.axis_info[0].unit_name,
           "datum": h.datum.name}
    if len(subs) > 1:
        v = subs[1]
        out.update(vertical=f"EPSG:{v.to_epsg()} {v.name}", vertical_unit=v.axis_info[0].unit_name)
    return out


def summary(a, md):
    cls, n = np.unique(a["Classification"], return_counts=True)
    w, o = flags(a)
    return {"points": int(len(a)), "header_count": int(md.get("count", -1)),
            "bounds": [round(float(md[k]), 2) for k in ("minx", "miny", "minz", "maxx", "maxy", "maxz")],
            "crs": crs_summary(md["srs"]["compoundwkt"] or md["srs"]["wkt"]),
            "classes": {int(c): int(k) for c, k in zip(cls, n)},
            "withheld": int(w.sum()), "overlap": int(o.sum())}


def keyed(a):
    """The rows whose KEY is unique in the tile, sorted by it, and the number of rows that share a key."""
    o = np.lexsort([a[k] for k in reversed(KEY)])
    s = a[o]
    same = np.ones(len(s) - 1, bool)
    for k in KEY:
        same &= s[k][1:] == s[k][:-1]
    dup = np.zeros(len(s), bool)
    dup[1:] |= same
    dup[:-1] |= same
    return s[~dup], int(dup.sum())


def stats(d):
    return {"median": round(float(np.median(d)), 4), "p99_abs": round(float(np.percentile(np.abs(d), 99)), 4),
            "max_abs": round(float(np.abs(d).max()), 4)}


def describe(r, rows, w, o):
    """What a set of unmatched points is (UTM metres)."""
    if not len(rows):
        return {"points": 0}
    cls, k = np.unique(rows["Classification"], return_counts=True)
    out = {"points": int(len(rows)), "classes": {int(c): int(x) for c, x in zip(cls, k)},
           "withheld": int(w.sum()), "overlap": int(o.sum()),
           "bounds_utm": [round(float(rows[f].min()), 1) for f in "XYZ"] + [round(float(rows[f].max()), 1) for f in "XYZ"],
           "gps_time": [float(rows["GpsTime"].min()), float(rows["GpsTime"].max())],
           "flight_lines": {int(c): int(x) for c, x in zip(*np.unique(rows["PointSourceId"], return_counts=True))}}
    g = rows["Classification"] == 2
    if g.any():
        with rasterio.open(r.out / "dem_1m.tif") as d:
            dem = np.array([v[0] for v in d.sample(zip(rows["X"][g], rows["Y"][g]))])
        out["ground_points_minus_k1_dem_m"] = stats(rows["Z"][g] - dem)
    return out


def compare(r, quad):
    t0 = time.time()
    src = r.info["lidar"]
    name = next(p.stem for p in (r.raw / "laz").glob(f"*_q48121{quad}.laz"))
    item = next(i for i in pckit.search("3dep-lidar-copc", COPC_BBOX) if f"_q48121{quad}_" in i["id"])
    laz, md_l = read({"type": "readers.las", "filename": str(r.raw / "laz" / f"{name}.laz")})
    t_laz = time.time() - t0
    t = time.time()
    copc, md_c = read({"type": "readers.copc", "filename": pckit.sign(item["assets"]["data"]["href"],
                                                                       "3dep-lidar-copc"), "threads": 8})
    t_copc = time.time() - t
    rep = {"laz": {"file": name, **summary(laz, md_l), "read_s": round(t_laz, 1)},
           "copc": {"id": item["id"], "stac_pc_count": item["properties"]["pc:count"], **summary(copc, md_c),
                    "read_s": round(t_copc, 1)}}
    # LAZ through r20's conversion; COPC as it is
    e, n = Transformer.from_crs(src["srs"], src["utm"], always_xy=True).transform(laz["X"], laz["Y"])
    z = laz["Z"] * src["z_to_m"]
    rep["laz"]["bounds_converted"] = [round(float(v), 2) for v in (e.min(), n.min(), z.min(), e.max(), n.max(), z.max())]

    def table(a, x, y, z):
        w, o = flags(a)
        t = np.zeros(len(a), [("X", "f8"), ("Y", "f8"), ("Z", "f8")] + [(f, a.dtype[f]) for f in FIELDS[3:-2]]
                     + [("W", "?"), ("O", "?")])
        t["X"], t["Y"], t["Z"], t["W"], t["O"] = x, y, z, w, o
        for f in FIELDS[3:-2]:
            t[f] = a[f]
        return t
    a, dup_a = keyed(table(laz, e, n, laz["Z"] * src["z_to_m"]))
    b, dup_b = keyed(table(copc, copc["X"], copc["Y"], copc["Z"]))
    common, ia, ib = np.intersect1d(np.rec.fromarrays([a[k] for k in KEY]), np.rec.fromarrays([b[k] for k in KEY]),
                                    assume_unique=True, return_indices=True)
    ma, mb = a[ia], b[ib]
    dx, dy, dz = mb["X"] - ma["X"], mb["Y"] - ma["Y"], mb["Z"] - ma["Z"]
    rep["matched"] = {"rows_sharing_a_key_left_out": [dup_a, dup_b], "pairs": int(len(common)),
                      "dx_m": stats(dx), "dy_m": stats(dy), "dz_m": stats(dz),
                      "same_class": round(float((ma["Classification"] == mb["Classification"]).mean()), 6),
                      "same_intensity": round(float((ma["Intensity"] == mb["Intensity"]).mean()), 6),
                      "same_flags": round(float(((ma["W"] == mb["W"]) & (ma["O"] == mb["O"])).mean()), 6)}
    only_a = np.ones(len(a), bool)
    only_a[ia] = False
    only_b = np.ones(len(b), bool)
    only_b[ib] = False
    rep["only_in_laz"] = describe(r, a[only_a], a["W"][only_a], a["O"][only_a])
    rep["only_in_copc"] = describe(r, b[only_b], b["W"][only_b], b["O"][only_b])
    if rep["only_in_laz"]["points"] > 1000:
        # the share of the LAZ's points the COPC lacks, inside the box the missing ones span
        x0, y0, _, x1, y1, _ = rep["only_in_laz"]["bounds_utm"]
        inside = (a["X"] >= x0) & (a["X"] <= x1) & (a["Y"] >= y0) & (a["Y"] <= y1)
        lines = list(rep["only_in_laz"]["flight_lines"])
        on_lines = inside & np.isin(a["PointSourceId"], lines)
        rep["only_in_laz"]["share_of_laz_points_in_their_box"] = round(float(only_a[inside].mean()), 4)
        rep["only_in_laz"]["share_of_their_flight_lines_points_in_box"] = round(float(only_a[on_lines].mean()), 4)
    rep["seconds"] = round(time.time() - t0, 1)
    return rep


def grid_one(key, x, y, d, only):
    """One tile in its own interpreter (as r20_lidar's tiles are: PDAL holds the GIL), the token in its
    environment."""
    import subprocess
    import r20_lidar
    for attempt in range(4):
        try:
            res = subprocess.run([sys.executable, "-I", "-X", "utf8", __file__, key, "--grid-tile", str(x), str(y), str(d),
                                  ",".join(only)], capture_output=True, text=True, timeout=r20_lidar.COPC_TILE_S)
            if res.returncode == 0:
                return
            err = res.stderr.strip().splitlines()[-1:]
        except subprocess.TimeoutExpired:
            err = f"no answer in {r20_lidar.COPC_TILE_S} s"
        time.sleep(5)
    raise RuntimeError(pckit.scrub(f"tile {x},{y}: {err}"))


def grids(r, k1):
    """Every 1 km tile gridded by r20_lidar.laz_tile from the COPC copies of the LAZ tiles K1 used (the
    ones in raw/laz/) into work/copc_k1/, compared cell by cell with K1's grids from rockyweb (`k1`: a
    directory with its dtm/ and dsm/)."""
    from concurrent.futures import ThreadPoolExecutor
    import os
    import r20_lidar
    d = r.work / "copc_k1"
    for kind in ("dtm", "dsm"):
        (d / kind).mkdir(parents=True, exist_ok=True)
    only = sorted({p.stem.rsplit("_", 1)[1] for p in (r.raw / "laz").glob("*.laz")})
    os.environ.update(pckit.env(r.info["lidar"]["copc"]["collection"]))   # the workers inherit the token
    x0, y0, x1, y1 = r.aoi
    tiles = [(x, y) for y in range(y0, y1, r20_lidar.TILE) for x in range(x0, x1, r20_lidar.TILE)]
    t0 = time.time()
    with ThreadPoolExecutor(r20_lidar.LAZ_WORKERS) as ex:
        list(ex.map(grid_one, *zip(*[(r.key, x, y, d, only) for x, y in tiles])))
    rep = {"source_tiles": len(only), "grid_s": round(time.time() - t0, 1), "per_kind": {}}
    for kind in ("dtm", "dsm"):
        cells = {"both": 0, "k1_only": 0, "copc_only": 0, "differ_over_1cm": 0, "differ_over_10cm": 0}
        diffs, tiles_differing = [], {}
        for x, y in tiles:
            pa, pb = k1 / kind / f"{x}_{y}.tif", d / kind / f"{x}_{y}.tif"
            if not pa.exists() and not pb.exists():
                continue
            a = rasterio.open(pa).read(1) if pa.exists() else np.full((1000, 1000), r20_lidar.NODATA, np.float32)
            b = rasterio.open(pb).read(1) if pb.exists() else np.full((1000, 1000), r20_lidar.NODATA, np.float32)
            va, vb = a != r20_lidar.NODATA, b != r20_lidar.NODATA
            both = va & vb
            dz = (b - a)[both]
            cells["both"] += int(both.sum())
            cells["k1_only"] += int((va & ~vb).sum())
            cells["copc_only"] += int((vb & ~va).sum())
            cells["differ_over_1cm"] += int((np.abs(dz) > 0.01).sum())
            cells["differ_over_10cm"] += int((np.abs(dz) > 0.1).sum())
            diffs.append(dz)
            n = int((np.abs(dz) > 0.01).sum() + (va ^ vb).sum())
            if n:
                tiles_differing[f"{x}_{y}"] = {"over_1cm": int((np.abs(dz) > 0.01).sum()), "one_side_only": int((va ^ vb).sum()),
                                               "max_abs_m": round(float(np.abs(dz).max()), 3) if len(dz) else None}
        dz = np.concatenate(diffs)
        rep["per_kind"][kind] = {**cells, "dz_m": stats(dz), "tiles_differing": tiles_differing}
    return rep


def main():
    r = Resort(sys.argv[1])
    path = r.work / "copc_vs_laz.json"
    if sys.argv[2:3] == ["--grid-tile"]:
        import r20_lidar
        r20_lidar.laz_tile(r, int(sys.argv[3]), int(sys.argv[4]), Path(sys.argv[5]), "copc", sys.argv[6].split(","))
        return
    out = json.loads(path.read_text()) if path.exists() else {}
    if sys.argv[2:3] == ["--grid"]:
        try:
            out["grids_from_k1_tiles"] = grids(r, Path(sys.argv[3]))
        except Exception as e:      # noqa: BLE001
            raise SystemExit(f"grid: {pckit.scrub(repr(e))}")
        print(json.dumps(out["grids_from_k1_tiles"]), flush=True)
        path.write_text(json.dumps(out, indent=1))
        return
    for quad in sys.argv[2:]:
        try:
            out[quad] = compare(r, quad)
        except Exception as e:      # noqa: BLE001 -- the token must not reach the console in a traceback
            raise SystemExit(f"{quad}: {pckit.scrub(repr(e))}")
        print(quad, json.dumps(out[quad]), flush=True)
        path.write_text(json.dumps(out, indent=1))


if __name__ == "__main__":
    main()
