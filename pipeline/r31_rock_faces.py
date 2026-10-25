"""Rock faces among the lidar's trees: a labelled sample, each idea measured on it, and the rule.

usage: r31_rock_faces.py naip <key>       NAIP over the AOI from Planetary Computer -> raw/naip/naip_<year>.tif
       r31_rock_faces.py register <key>   the shift that best lines NAIP's NDVI up with the lidar canopy
       r31_rock_faces.py draw <key>       random tree tops on steep and on gentle ground -> work/rock_sample.json
       r31_rock_faces.py sheets <key>     NAIP crops of the sample, shuffled, 12 to a sheet -> work/rock_crops/
       r31_rock_faces.py label <key>      a person's labels (work/rock_labels.txt) into rock_sample.json
       r31_rock_faces.py measure <key>    every idea's measurement at each top (COPC returns, NAIP, rasters)
       r31_rock_faces.py evaluate <key>   each measurement's best rule on the labels -> work/rock_eval.json
       r31_rock_faces.py apply <key>      r30_trees.py's rule on the labels, and its count by slope -> work/rock_rule.json
       r31_rock_faces.py audit <key>      48 of the tops the rule takes out, drawn at random, with crops to label
                                          (work/rock_audit*); with work/rock_audit_labels.txt, its precision

The flight's classes are 1, 2, 7, 9 and 10 (Baker) with no vegetation class, so on a cliff the returns
off the rock stay unclassified and stand over a ground interpolated from the class-2 returns at its
foot and top; r30_trees.py then finds "trees" on them. The sample is drawn from the lidar trees as
r30_trees.py finds them before its rock rule (trees.npz of a build without first_returns_1m.tif) with
first returns under them: N_STEEP on ground over STEEP_DEG and N_GENTLE under GENTLE_DEG (slope over
SLOPE_M), each labelled tree, rock or unsure by a person looking at its NAIP crops (natural colour and
colour infrared, stretched so a cliff's shadow shows, the top ringed at TOP_RING_M). In a stretched
infrared crop, shaded vegetation reads dark red and shaded rock dark teal; a top in shadow that shows
neither was labelled unsure.
"""
import json
import sys
import time
from pathlib import Path

import numpy as np
import rasterio
from rasterio.windows import from_bounds
from scipy import ndimage

sys.path.insert(0, str(Path(__file__).resolve().parent))   # run as `python -I` (it reads downloads)
import pckit  # noqa: E402
from r30_trees import ROCK_SHARE, multi_share, slope_deg  # noqa: E402
from resorts import Resort  # noqa: E402

NODATA = -9999.0
SLOPE_M = 5.0
STEEP_DEG, GENTLE_DEG = 50.0, 30.0
N_STEEP, N_GENTLE = 180, 50
SEED = 20261024
CROP_M = 40.0
TOP_RING_M = 3.0
NAIP_YEARS = {"baker": 2023, "stevens": 2015}   # Stevens: 4 of its 6 quarter-quads of 2023 were flown on 29 October, under snow


# ------------------------------------------------------------------ grids ---


def load_grids(r):
    with rasterio.open(r.out / "dem_1m.tif") as d:
        dem = d.read(1)
    with rasterio.open(r.out / "dsm_1m.tif") as d:
        dsm = d.read(1)
    return dem, dsm


# ------------------------------------------------------------------ naip ----

def naip_items(r, year):
    from pyproj import Transformer
    from config import CRS
    x0, y0, x1, y1 = r.aoi
    lon, lat = Transformer.from_crs(CRS, "EPSG:4326", always_xy=True).transform([x0, x1, x0, x1], [y0, y0, y1, y1])
    items = pckit.search("naip", (min(lon), min(lat), max(lon), max(lat)))
    return [i for i in items if i["properties"].get("naip:year") == str(year)]


def naip(r):
    """NAIP's four bands (red, green, blue, near-infrared) at their 0.6 m over the AOI, from the year's
    quarter-quads, read through an in-memory VRT so the signed URLs never reach a file. NAIP is NAD83 /
    UTM 10N, the numbers of the map's frame (config.py), so it is cut, not warped."""
    from osgeo import gdal
    gdal.UseExceptions()
    year = NAIP_YEARS[r.key]
    d = r.raw / "naip"
    d.mkdir(exist_ok=True)
    out = d / f"naip_{year}.tif"
    if out.exists():
        return out
    t = time.time()
    items = naip_items(r, year)
    hrefs = ["/vsicurl/" + pckit.sign(i["assets"]["image"]["href"], "naip") for i in items]
    gsd = min(float(i["properties"]["gsd"]) for i in items)
    gdal.SetConfigOption("GDAL_DISABLE_READDIR_ON_OPEN", "EMPTY_DIR")
    gdal.SetConfigOption("GDAL_HTTP_MAX_RETRY", "5")
    try:
        vrt = gdal.BuildVRT("/vsimem/naip.vrt", hrefs)
        x0, y0, x1, y1 = r.aoi
        gdal.Translate(str(out) + ".part", vrt, format="GTiff", projWin=[x0, y1, x1, y0], xRes=gsd, yRes=gsd,
                       creationOptions=["COMPRESS=DEFLATE", "PREDICTOR=2", "TILED=YES", "BIGTIFF=IF_SAFER"])
        vrt = None
        gdal.Unlink("/vsimem/naip.vrt")
    except Exception as e:      # noqa: BLE001 -- keep the token off the console
        raise SystemExit(f"naip: {pckit.scrub(repr(e))}")
    Path(str(out) + ".part").rename(out)
    rep = {"year": year, "items": [i["id"] for i in items], "gsd_m": gsd, "seconds": round(time.time() - t, 1),
           "mb": round(out.stat().st_size / 1e6, 1)}
    (d / f"naip_{year}.json").write_text(json.dumps(rep, indent=1))
    print(f"{r.key}: NAIP {year}, {len(items)} quarter-quads, {rep['mb']} MB in {rep['seconds']}s", flush=True)
    return out


def ndvi_1m(r):
    """NAIP's NDVI averaged onto the AOI's 1 m grid."""
    path = r.raw / "naip" / f"naip_{NAIP_YEARS[r.key]}.tif"
    with rasterio.open(path) as s:
        x0, y0, x1, y1 = r.aoi
        red = s.read(1, out_shape=(y1 - y0, x1 - x0), resampling=rasterio.enums.Resampling.average).astype(np.float32)
        nir = s.read(4, out_shape=(y1 - y0, x1 - x0), resampling=rasterio.enums.Resampling.average).astype(np.float32)
    return np.where(red + nir > 0, (nir - red) / np.maximum(red + nir, 1), 0).astype(np.float32)


def register(r, reach=8):
    """The whole-metre shift (east, north) of NAIP that best matches its NDVI to the lidar's canopy
    height (correlation over the cells with first returns, every 3rd row and column). Orthophotos are
    rectified to the ground, so tree tops lean away from each photo's centre and cliffs move with the
    DEM the vendor used; one shift is the best a single number can do."""
    dem, dsm = load_grids(r)
    chm = np.clip(dsm - dem, 0, 40)
    ndvi = ndvi_1m(r)
    ok = first_returns(r)
    k = reach
    c = chm[k:-k:3, k:-k:3]
    m = ok[k:-k:3, k:-k:3]
    best, grid = None, {}
    for dy in range(-reach, reach + 1):
        for dx in range(-reach, reach + 1):
            # NAIP shows what the lidar has at (e, n) at (e + dx, n + dy): row i - dy, column j + dx
            n = ndvi[k - dy:ndvi.shape[0] - k - dy:3, k + dx:ndvi.shape[1] - k + dx:3]
            v = float(np.corrcoef(c[m], n[m])[0, 1])
            grid[f"{dx},{dy}"] = round(v, 4)
            if best is None or v > best[0]:
                best = (v, dx, dy)
    rep = {"shift_east_north_m": [best[1], best[2]], "correlation": round(best[0], 4),
           "correlation_unshifted": grid["0,0"]}
    (r.work / "naip_register.json").write_text(json.dumps({**rep, "grid": grid}, indent=1))
    print(f"{r.key}: {rep}", flush=True)
    return rep


def naip_shift(r):
    """register()'s shift, (0, 0) before it has run."""
    p = r.work / "naip_register.json"
    return tuple(json.loads(p.read_text())["shift_east_north_m"]) if p.exists() else (0, 0)


# ------------------------------------------------------------------ sample --

def first_returns(r):
    """Cells with first returns (the merged per-tile surface r20_lidar.py gridded)."""
    with rasterio.open(r.work / "dsm.vrt") as s:
        return s.read(1) != NODATA


def draw(r):
    """N_STEEP tree tops on ground over STEEP_DEG and N_GENTLE under GENTLE_DEG, drawn at random from the
    lidar trees (first returns under them), shuffled together so the sheets don't show which is which."""
    dem, _ = load_grids(r)
    slope = slope_deg(dem)
    first = first_returns(r)
    t = np.load(r.out / "trees.npz")
    x0, y1 = r.aoi[0], r.aoi[3]
    i, j = (y1 - t["n"]).astype(int), (t["e"] - x0).astype(int)
    s = slope[i, j]
    lid = first[i, j]
    rng = np.random.default_rng(SEED)
    steep = rng.choice(np.flatnonzero(lid & (s > STEEP_DEG)), N_STEEP, replace=False)
    gentle = rng.choice(np.flatnonzero(lid & (s < GENTLE_DEG)), N_GENTLE, replace=False)
    pick = np.concatenate([steep, gentle])
    rng.shuffle(pick)
    rows = [{"id": k + 1, "tree": int(p), "e": round(float(t["e"][p]), 1), "n": round(float(t["n"][p]), 1),
             "height_m": round(float(t["height"][p]), 1), "slope_deg": round(float(s[p]), 1),
             "group": "steep" if s[p] > STEEP_DEG else "gentle", "label": None, "note": ""}
            for k, p in enumerate(pick)]
    path = r.work / "rock_sample.json"
    if path.exists():
        raise SystemExit(f"{path} exists (it holds the labels); move it aside to draw again")
    path.write_text(json.dumps({"seed": SEED, "slope": f"over {SLOPE_M:.0f} m", "trees": len(t["e"]),
                                "trees_over_steep": int((lid & (s > STEEP_DEG)).sum()),
                                "trees_under_gentle": int((lid & (s < GENTLE_DEG)).sum()),
                                "labels": "tree | rock | unsure, from the NAIP crops in work/rock_crops/",
                                "samples": rows}, indent=1))
    print(f"{r.key}: {len(rows)} tops drawn -> {path}", flush=True)


def stretch(img):
    """A crop's 1st-99th percentile (all bands together, so hues hold) stretched to 0-255: the detail in a
    cliff's shadow, which late-summer photos of north faces are full of."""
    lo, hi = np.percentile(img, (1, 99))
    return np.clip((img.astype(np.float32) - lo) * 255.0 / max(hi - lo, 1.0), 0, 255).astype(np.uint8)


def naip_reader(r, year):
    """read(e, n, half, px) -> (4, px, px) uint8 crop of that year's NAIP, from the remote quarter-quads
    through an in-memory VRT (the signed URLs stay in memory)."""
    from osgeo import gdal
    gdal.UseExceptions()
    gdal.SetConfigOption("GDAL_DISABLE_READDIR_ON_OPEN", "EMPTY_DIR")
    items = naip_items(r, year)
    vrt = gdal.BuildVRT(f"/vsimem/naip_{year}.vrt",
                        ["/vsicurl/" + pckit.sign(i["assets"]["image"]["href"], "naip") for i in items])
    g = vrt.GetGeoTransform()

    def read(e, n, half, px):
        x0, y0 = (e - half - g[0]) / g[1], (n + half - g[3]) / g[5]
        size = 2 * half / g[1]
        return vrt.ReadAsArray(xoff=int(round(x0)), yoff=int(round(y0)), xsize=int(round(size)),
                               ysize=int(round(size)), buf_xsize=px, buf_ysize=px,
                               resample_alg=gdal.GRIORA_Cubic)[:4]
    return read


def local_reader(path):
    """naip_reader's read() for the downloaded mosaic."""
    s = rasterio.open(path)

    def read(e, n, half, px):
        return s.read(window=from_bounds(e - half, n - half, e + half, n + half, s.transform), boundless=True,
                      fill_value=0, out_shape=(4, px, px), resampling=rasterio.enums.Resampling.cubic)
    return read


SHEET_YEARS = {"baker": (2023, 2013), "stevens": (2015, 2013)}


def sheets(r, per_sheet=12, cols=2, sample="rock_sample.json", outdir="rock_crops"):
    """Each sample's NAIP crops, CROP_M across: SHEET_YEARS' first year in natural colour and colour
    infrared and its second (another summer, the sun higher) in colour infrared, each stretched, the top
    ringed at TOP_RING_M and its number above; per_sheet to a PNG."""
    import cv2
    smp = json.loads((r.work / sample).read_text())["samples"]
    year, older = SHEET_YEARS[r.key]
    path = r.raw / "naip" / f"naip_{year}.tif"
    d = r.work / outdir
    d.mkdir(exist_ok=True)
    px = 180
    dx, dy = naip_shift(r)
    main_ = local_reader(path) if path.exists() else naip_reader(r, year)
    old = naip_reader(r, older)
    h = CROP_M / 2
    tiles = []
    for row in smp:
        e, n = row["e"] + dx, row["n"] + dy
        try:
            a, b = main_(e, n, h, px), old(e, n, h, px)
        except RuntimeError as err:
            raise SystemExit(f"NAIP: {pckit.scrub(str(err))}")
        panels = []
        for img, label in ((np.dstack([a[2], a[1], a[0]]), f"{year}"),     # BGR for cv2
                           (np.dstack([a[1], a[0], a[3]]), f"{year} CIR"),  # NIR, red, green as RGB
                           (np.dstack([b[1], b[0], b[3]]), f"{older} CIR")):
            img = np.ascontiguousarray(stretch(img))
            c = px // 2
            rad = int(round(TOP_RING_M / CROP_M * px))
            cv2.circle(img, (c, c), rad, (0, 255, 255), 1, cv2.LINE_AA)
            cv2.line(img, (c - rad - 6, c), (c - rad - 2, c), (0, 255, 255), 1)
            cv2.line(img, (c + rad + 2, c), (c + rad + 6, c), (0, 255, 255), 1)
            cv2.putText(img, label, (3, px - 5), cv2.FONT_HERSHEY_SIMPLEX, 0.38, (255, 255, 255), 1, cv2.LINE_AA)
            panels.append(img)
        tile = np.full((px + 22, 3 * px + 8, 3), 255, np.uint8)
        for k, img in enumerate(panels):
            tile[22:, k * (px + 4):k * (px + 4) + px] = img
        cv2.putText(tile, f"#{row['id']}", (4, 16), cv2.FONT_HERSHEY_SIMPLEX, 0.55, (0, 0, 0), 1, cv2.LINE_AA)
        tiles.append(tile)
    th, tw = tiles[0].shape[:2]
    for k in range(0, len(tiles), per_sheet):
        grp = tiles[k:k + per_sheet]
        rows_n = (len(grp) + cols - 1) // cols
        sheet = np.full((rows_n * (th + 8), cols * (tw + 12), 3), 255, np.uint8)
        for m, tile in enumerate(grp):
            y, x = divmod(m, cols)
            sheet[y * (th + 8):y * (th + 8) + th, x * (tw + 12):x * (tw + 12) + tw] = tile
        cv2.imwrite(str(d / f"sheet_{k // per_sheet + 1:02d}.png"), sheet)
    print(f"{r.key}: {len(tiles)} crops on {(len(tiles) + per_sheet - 1) // per_sheet} sheets -> {d}", flush=True)


def label(r, path=None):
    """Merge a person's labels ("<id> tree|rock|unsure [note]" per line, # for comments; default
    work/rock_labels.txt) into rock_sample.json."""
    src = Path(path) if path else r.work / "rock_labels.txt"
    labels = {}
    for line in src.read_text().splitlines():
        if line.strip() and not line.startswith("#"):
            k, lab, *note = line.split(maxsplit=2)
            assert lab in ("tree", "rock", "unsure"), line
            labels[int(k)] = (lab, note[0] if note else "")
    doc = json.loads((r.work / "rock_sample.json").read_text())
    for s in doc["samples"]:
        s["label"], s["note"] = labels.get(s["id"], (None, ""))
    (r.work / "rock_sample.json").write_text(json.dumps(doc, indent=1))
    for g in ("steep", "gentle"):
        rows = [s for s in doc["samples"] if s["group"] == g]
        print(f"{r.key} {g}: " + ", ".join(f"{lab} {sum(s['label'] == lab for s in rows)}"
                                           for lab in ("tree", "rock", "unsure", None)), flush=True)


# ------------------------------------------------------------------ measure -

def points_near(r, e, n, half=6.0):
    """Every return but noise within `half` m of (e, n), from the COPC tiles (Planetary Computer)."""
    import pdal
    import r20_lidar
    out = []
    for stages, z in r20_lidar.tile_readers(r, "copc", e - half, n - half, e + half, n + half):
        p = pdal.Pipeline(json.dumps(stages + [{"type": "filters.expression", "expression": "Classification != 7"}]))
        try:
            if not p.execute():
                continue
        except RuntimeError as err:
            raise SystemExit(f"COPC read at {e:.0f}, {n:.0f}: {pckit.scrub(str(err))}")
        out.append(p.arrays[0][["X", "Y", "Z", "Classification", "ReturnNumber", "NumberOfReturns", "Intensity"]])
    return np.concatenate(out) if out else None


def bilinear(a, x0, y1, e, n):
    """The 1 m raster a (cell centres at x0 + j + 0.5, y1 - i - 0.5) at points (e, n)."""
    fx, fy = np.asarray(e) - x0 - 0.5, y1 - np.asarray(n) - 0.5
    j, i = np.floor(fx).astype(int), np.floor(fy).astype(int)
    tx, ty = fx - j, fy - i
    return ((a[i, j] * (1 - tx) + a[i, j + 1] * tx) * (1 - ty) + (a[i + 1, j] * (1 - tx) + a[i + 1, j + 1] * tx) * ty)


def point_features(a, e, n, dem, x0, y1):
    """Measurements of the returns round one top."""
    d = np.hypot(a["X"] - e, a["Y"] - n)
    ground = bilinear(dem, x0, y1, a["X"], a["Y"])
    hag = a["Z"] - ground
    first = a["ReturnNumber"] == 1
    f = {}
    f["class2_within_3m"] = int(((a["Classification"] == 2) & (d < 3)).sum())
    f["class2_within_6m"] = int(((a["Classification"] == 2) & (d < 6)).sum())
    near = d < 1.5
    f["lowest_return_above_ground_1p5m"] = round(float(hag[near].min()), 2) if near.any() else None
    near3 = d < 3
    f["lowest_return_above_ground_3m"] = round(float(hag[near3].min()), 2) if near3.any() else None
    f["share_below_2m_3m"] = round(float((hag[near3] < 2).mean()), 3) if near3.any() else None
    f1 = first & (d < 2)
    f["first_multi_share_2m"] = round(float((a["NumberOfReturns"][f1] > 1).mean()), 3) if f1.any() else None
    f["first_intensity_1p5m"] = float(np.median(a["Intensity"][first & near])) if (first & near).any() else None
    f["returns_per_pulse_3m"] = round(float(len(a[near3]) / max((first & near3).sum(), 1)), 2)
    # the shape of the first-return surface within 3 m: a crown scatters in depth, a rock face is a plane
    q = first & near3
    if q.sum() >= 10:
        xyz = np.column_stack([a["X"][q] - e, a["Y"][q] - n, a["Z"][q]])
        xyz -= xyz.mean(0)
        w, v = np.linalg.eigh(np.cov(xyz.T))
        l3, l2, l1 = w
        f["scatter"] = round(float(l3 / l1), 4)
        f["planarity"] = round(float((l2 - l3) / l1), 4)
        f["plane_rms_m"] = round(float(np.sqrt(max(l3, 0))), 3)
        f["normal_tilt_deg"] = round(float(np.degrees(np.arccos(abs(v[2, 0])))), 1)
    # the top against a plane through the first returns 2-5 m away
    ring = first & (d > 2) & (d < 5)
    if ring.sum() >= 10:
        A = np.column_stack([a["X"][ring] - e, a["Y"][ring] - n, np.ones(ring.sum())])
        coef, *_ = np.linalg.lstsq(A, a["Z"][ring], rcond=None)
        top = a["Z"][first & (d < 1)].max() if (first & (d < 1)).any() else np.nan
        f["top_over_ring_plane_m"] = round(float(top - coef[2]), 2)
    return f


def raster_features(rows, r, dem, dsm, ndvi, canopy, shift):
    x0, y1 = r.aoi[0], r.aoi[3]
    yy, xx = np.mgrid[-4:5, -4:5]
    dist = np.hypot(yy, xx)
    for row in rows:
        i, j = int(y1 - row["n"]), int(row["e"] - x0)
        ni, nj = int(y1 - row["n"] - shift[1]), int(row["e"] + shift[0] - x0)
        w = ndvi[ni - 4:ni + 5, nj - 4:nj + 5]
        row["ndvi_max_3m"] = round(float(w[dist <= 3].max()), 3)
        row["ndvi_mean_1p5m"] = round(float(w[dist <= 1.5].mean()), 3)
        row["canopy_map_max_3m"] = round(float(canopy[i - 3:i + 4, j - 3:j + 4].max()), 1)
        s = dsm[i - 4:i + 5, j - 4:j + 5]
        row["dsm_prominence_m"] = round(float(dsm[i, j] - s[(dist >= 2) & (dist <= 4)].max()), 2)


def measure(r):
    """Each idea's measurement at every sample (written back into rock_sample.json under "m")."""
    from rasterio.errors import RasterioIOError
    path = r.work / "rock_sample.json"
    doc = json.loads(path.read_text())
    dem, dsm = load_grids(r)
    x0, y1 = r.aoi[0], r.aoi[3]
    try:
        ndvi = ndvi_1m(r)
    except RasterioIOError:
        ndvi = np.zeros_like(dem)
    with rasterio.open(r.out / "canopy_map_1m.tif") as c:
        canopy = c.read(1)
    rows = doc["samples"]
    feats = [{"e": s["e"], "n": s["n"]} for s in rows]
    raster_features(feats, r, dem, dsm, ndvi, canopy, naip_shift(r))
    t = time.time()
    for k, (s, f) in enumerate(zip(rows, feats)):
        old = s.get("m", {})
        if "class2_within_6m" in old:             # the returns were read on an earlier run
            f.update({key: v for key, v in old.items() if key not in f})
        else:
            a = points_near(r, s["e"], s["n"])
            f.update(point_features(a, s["e"], s["n"], dem, x0, y1) if a is not None and len(a) else {})
        s["m"] = {key: v for key, v in f.items() if key not in ("e", "n")}
        if k % 20 == 19:
            path.write_text(json.dumps(doc, indent=1))
            print(f"  {k + 1}/{len(rows)} in {time.time() - t:.0f}s", flush=True)
    doc["measured_s"] = round(time.time() - t, 1)
    path.write_text(json.dumps(doc, indent=1))
    print(f"{r.key}: {len(rows)} samples measured in {doc['measured_s']}s", flush=True)


FEATURES = {   # name: (direction that means rock, what it is)
    "ndvi_max_3m": ("<", "NAIP NDVI, the highest within 3 m of the top"),
    "ndvi_mean_1p5m": ("<", "NAIP NDVI, the mean within 1.5 m"),
    "canopy_map_max_3m": ("<", "the canopy map's tallest within 3 m (m)"),
    "dsm_prominence_m": ("<", "the surface at the top over the highest surface 2-4 m away (m)"),
    "class2_within_3m": ("<", "ground returns within 3 m"),
    "class2_within_6m": ("<", "ground returns within 6 m"),
    "lowest_return_above_ground_1p5m": (">", "the lowest return within 1.5 m, over the ground (m)"),
    "lowest_return_above_ground_3m": (">", "the lowest return within 3 m, over the ground (m)"),
    "share_below_2m_3m": ("<", "share of returns within 3 m under 2 m over the ground"),
    "first_multi_share_2m": ("<", "share of first returns within 2 m with more returns behind them"),
    "first_intensity_1p5m": (">", "first-return intensity within 1.5 m (median)"),
    "returns_per_pulse_3m": ("<", "returns per first return within 3 m"),
    "scatter": ("<", "first returns within 3 m: smallest eigenvalue over largest"),
    "plane_rms_m": ("<", "first returns within 3 m: spread off their best plane (m)"),
    "top_over_ring_plane_m": ("<", "the top over a plane through the first returns 2-5 m away (m)"),
}


def _rule_scores(x, rock, sign, thr):
    removed = (x < thr) if sign == "<" else (x > thr)
    tp = int((removed & rock).sum())
    return removed, tp, int(removed.sum()), int(rock.sum())


def best_threshold(x, rock, sign, min_precision=0.9):
    """The threshold removing the most rock with precision >= min_precision (None if none does)."""
    best = None
    for thr in np.unique(x):
        t = thr + (1e-9 if sign == "<" else -1e-9)
        _, tp, n, nr = _rule_scores(x, rock, sign, t)
        if n and tp / n >= min_precision and (best is None or tp > best[1]):
            best = (float(thr), tp, n)
    return best


def evaluate(r):
    """Each measurement against the labels (steep tops labelled tree or rock), single thresholds and
    pairs, with 5-fold cross-validated precision and recall of the threshold choice -> work/rock_eval.json."""
    doc = json.loads((r.work / "rock_sample.json").read_text())
    rows = [s for s in doc["samples"] if s["group"] == "steep" and s["label"] in ("tree", "rock")]
    gentle = [s for s in doc["samples"] if s["group"] == "gentle" and s["label"] == "tree"]
    rock = np.array([s["label"] == "rock" for s in rows])
    out = {"steep_labelled": len(rows), "rock": int(rock.sum()), "tree": int((~rock).sum()), "features": {}}
    rng = np.random.default_rng(SEED)
    folds = rng.permutation(len(rows)) % 5
    cols = {}
    for name, (sign, what) in FEATURES.items():
        x = np.array([s["m"].get(name) if s["m"].get(name) is not None else np.nan for s in rows], float)
        g = np.array([s["m"].get(name) if s["m"].get(name) is not None else np.nan for s in gentle], float)
        ok = np.isfinite(x)
        fill = np.nanmax(x) + 1 if sign == "<" else np.nanmin(x) - 1   # a missing value never removes
        x = np.where(ok, x, fill)
        cols[name] = (x, sign, np.where(np.isfinite(g), g, fill))
        rec = {"what": what, "rock_if": sign, "missing": int((~ok).sum()),
               "tree_quartiles": [round(float(v), 3) for v in np.percentile(x[~rock & ok], (25, 50, 75))],
               "rock_quartiles": [round(float(v), 3) for v in np.percentile(x[rock & ok], (25, 50, 75))]}
        b = best_threshold(x, rock, sign)
        if b:
            rec["best_at_90pc_precision"] = {"threshold": b[0], "precision": round(b[1] / b[2], 3),
                                             "recall": round(b[1] / rock.sum(), 3), "removed": b[2]}
            rec["gentle_removed"] = int(_rule_scores(cols[name][2], np.zeros(len(gentle), bool), sign,
                                                     b[0] + (1e-9 if sign == "<" else -1e-9))[2])
            # cross-validated: choose the threshold on four folds, score it on the fifth
            tp = n = 0
            for k in range(5):
                tr, te = folds != k, folds == k
                bk = best_threshold(x[tr], rock[tr], sign)
                if bk:
                    rm, tpk, nk, _ = _rule_scores(x[te], rock[te], sign, bk[0] + (1e-9 if sign == "<" else -1e-9))
                    tp, n = tp + tpk, n + nk
            rec["cross_validated"] = {"precision": round(tp / n, 3) if n else None, "recall": round(tp / rock.sum(), 3)}
        out["features"][name] = rec
    # pairs: both conditions (AND), each at its own threshold, over a grid of quantiles
    pairs = []
    names = list(cols)
    for a in range(len(names)):
        for b in range(a + 1, len(names)):
            xa, sa, _ = cols[names[a]]
            xb, sb, _ = cols[names[b]]
            qa = np.unique(np.quantile(xa, np.linspace(0.05, 0.95, 19)))
            qb = np.unique(np.quantile(xb, np.linspace(0.05, 0.95, 19)))
            best = None
            for ta in qa:
                ra = (xa <= ta) if sa == "<" else (xa >= ta)
                for tb in qb:
                    rm = ra & ((xb <= tb) if sb == "<" else (xb >= tb))
                    n, tp = int(rm.sum()), int((rm & rock).sum())
                    if n and tp / n >= 0.9 and (best is None or tp > best[0]):
                        best = (tp, n, float(ta), float(tb))
            if best:
                pairs.append({"rule": f"{names[a]} {sa}= {best[2]:.3g} and {names[b]} {sb}= {best[3]:.3g}",
                              "precision": round(best[0] / best[1], 3), "recall": round(best[0] / rock.sum(), 3)})
    out["pairs_best"] = sorted(pairs, key=lambda p: -p["recall"])[:15]
    (r.work / "rock_eval.json").write_text(json.dumps(out, indent=1))
    for name, rec in out["features"].items():
        b = rec.get("best_at_90pc_precision")
        print(f"{name:34s} tree {rec['tree_quartiles']}  rock {rec['rock_quartiles']}  " +
              (f"best {rec['rock_if']} {b['threshold']:.3g}: P {b['precision']:.2f} R {b['recall']:.2f} "
               f"(CV P {rec['cross_validated']['precision']} R {rec['cross_validated']['recall']}); gentle removed "
               f"{rec['gentle_removed']}" if b else "no threshold reaches 90 %"), flush=True)
    for p in out["pairs_best"][:8]:
        print("pair:", p, flush=True)


def apply(r):
    """The rule as r30_trees.py applies it (from the 1 m return counts) on the labelled sample, beside what
    it did to the whole map (trees_check.json) -> work/rock_rule.json."""
    doc = json.loads((r.work / "rock_sample.json").read_text())
    rows = doc["samples"]
    share = multi_share(r, [s["e"] for s in rows], [s["n"] for s in rows])
    removed = share < ROCK_SHARE.get(r.key, 0.2)
    out = {"rule": f"multi-return share of first returns within 2 m under {ROCK_SHARE.get(r.key, 0.2)}"}
    for g in ("steep", "gentle"):
        m = np.array([s["group"] == g for s in rows])
        lab = np.array([s["label"] for s in rows])
        rk, tr = m & (lab == "rock"), m & (lab == "tree")
        n_rm = int((removed & (rk | tr)).sum())
        out[g] = {"rock": int(rk.sum()), "tree": int(tr.sum()), "unsure": int((m & (lab == "unsure")).sum()),
                  "removed_rock": int((removed & rk).sum()), "removed_tree": int((removed & tr).sum()),
                  "removed_unsure": int((removed & m & (lab == "unsure")).sum()),
                  "precision": round(float((removed & rk).sum() / n_rm), 3) if n_rm else None,
                  "recall": round(float((removed & rk).sum() / rk.sum()), 3) if rk.any() else None}
    tc = json.loads((r.out / "trees_check.json").read_text())
    out["map"] = tc.get("rock_faces")
    (r.work / "rock_rule.json").write_text(json.dumps(out, indent=1))
    print(json.dumps(out, indent=1), flush=True)


def audit(r, n=48):
    """n of the tops r30_trees.py took out as rock, drawn at random, for a person to label from their NAIP
    crops (the rule's precision where there is no labelled sample) -> work/rock_audit.json and
    work/rock_audit_crops/; labels from work/rock_audit_labels.txt when it exists."""
    path = r.work / "rock_audit.json"
    if not path.exists():
        t = np.load(r.out / "rock_tops.npz")
        dem, _ = load_grids(r)
        s = slope_deg(dem)
        x0, y1 = r.aoi[0], r.aoi[3]
        pick = np.random.default_rng(SEED).choice(len(t["e"]), min(n, len(t["e"])), replace=False)
        rows = [{"id": k + 1, "e": round(float(t["e"][p]), 1), "n": round(float(t["n"][p]), 1),
                 "height_m": round(float(t["height"][p]), 1), "multi_share": round(float(t["multi_share"][p]), 3),
                 "slope_deg": round(float(s[int(y1 - t["n"][p]), int(t["e"][p] - x0)]), 1),
                 "group": "removed", "label": None, "note": ""} for k, p in enumerate(pick)]
        path.write_text(json.dumps({"seed": SEED, "of": int(len(t["e"])), "samples": rows}, indent=1))
        sheets(r, sample="rock_audit.json", outdir="rock_audit_crops")
    labels = r.work / "rock_audit_labels.txt"
    if labels.exists():
        doc = json.loads(path.read_text())
        lab = {int(line.split()[0]): line.split(maxsplit=2)[1:] for line in labels.read_text().splitlines()
               if line.strip() and not line.startswith("#")}
        for s_ in doc["samples"]:
            s_["label"], s_["note"] = (lab.get(s_["id"], [None]) + [""])[:2]
        path.write_text(json.dumps(doc, indent=1))
        rows = doc["samples"]
        rock = sum(x["label"] == "rock" for x in rows)
        tree = sum(x["label"] == "tree" for x in rows)
        doc["precision"] = round(rock / max(rock + tree, 1), 3)
        path.write_text(json.dumps(doc, indent=1))
        for band, lo, hi in (("under 40", 0, 40), ("40 and over", 40, 90)):
            b = [x for x in rows if lo <= x["slope_deg"] < hi]
            print(f"{r.key} removed, ground {band}: rock {sum(x['label'] == 'rock' for x in b)}, tree "
                  f"{sum(x['label'] == 'tree' for x in b)}, unsure {sum(x['label'] == 'unsure' for x in b)}", flush=True)
        print(f"{r.key}: rock {rock}, tree {tree}, unsure {len(rows) - rock - tree}; precision {doc['precision']}", flush=True)


def main():
    cmd, key = sys.argv[1], sys.argv[2]
    r = Resort(key)
    {"naip": naip, "register": register, "draw": draw, "sheets": sheets, "label": label, "measure": measure,
     "evaluate": evaluate, "apply": apply, "audit": audit}[cmd](r)


if __name__ == "__main__":
    main()
