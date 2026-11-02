"""The lodges a ski area models from its lidar -> data/resorts/<key>/out/lodge_models.json. (K2)

usage: python -I r48_lodges.py [baker ...]     (after r20_lidar.py; before r40_runs.py and r50_export.py)

For each building in resort_spec.json's lodge_models. Its first returns (the flight's LAZ where they are on
disk, else COPC; cached in work/lodge_points_*.npz) go on a CELL_M grid, highest return per cell:

  Outline. Cells over MIN_H_M above the ground (dem_1m) in the one connected part that overlaps OSM's
  footprint, with TREE_SHARE or less of their returns splitting (a tree's first returns usually do, a roof's
  don't), opened by OPEN_M so a crown touching the eaves comes away. OSM's footprint only says which part;
  it doesn't shape the lodge: at both lodges it sits metres off the roof the lidar saw.

  Roof. Planes found one at a time by RANSAC over those cells (PLANE_M tolerance, the largest connected patch
  of inliers, MIN_FACET_M2 or more, no steeper than MAX_PITCH_DEG), refit by least squares. Each cell then
  belongs to the plane nearest it. A plane keeps only its cells that survive opening by FACET_OPEN_M, in parts
  of MIN_FACET_M2 or more: along a ridge a stray strip fits the wrong plane well. The rest take their nearest
  cell's plane. The roof is these cells and the returns over them; r50_export.py gives it one height per grid
  corner, so no gap or shard can open along a seam.

r50_export.py builds the mesh from these with the materials resort_spec.json takes from the resort's photos;
r62_verify_lodges.py checks it against the returns.
"""
import json
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))    # with -I, as r20_lidar.py: it reads downloaded tiles
import geopandas as gpd
import numpy as np
import pdal
import shapely
from numpy.lib.recfunctions import repack_fields
from rasterio.features import rasterize, shapes
from rasterio.transform import from_origin
from scipy import ndimage
from shapely.geometry import shape

from config import ROOT
from r20_lidar import laz_tiles, tile_readers
from resortkit import Grid
from resorts import Resort, keys

CELL_M = 0.5
MIN_H_M = 2.0
TREE_SHARE = 0.4
OPEN_M = 1.0
PAD_M = 15.0
PLANE_M = 0.2
MIN_FACET_M2 = 6.0
MAX_PITCH_DEG = 70.0
MAX_PLANES = 24
TRIES = 1500
SIMPLIFY_M = 0.8
FACET_OPEN_M = 1.0
SPEC = json.loads((ROOT / "pipeline" / "resort_spec.json").read_text())


def slug(name):
    return "".join(c if c.isalnum() else "_" for c in name.lower())


def returns(r, name, box):
    """First returns over the box (not noise): x, y, z (NAVD88 m) and whether each return split."""
    f = r.work / f"lodge_points_{slug(name)}.npz"
    if f.exists():
        d = np.load(f)
        if np.allclose(d["box"], box):
            return d["x"], d["y"], d["z"], d["multi"]
    on_disk = all((r.raw / "laz" / f"{t['name']}.laz").exists() for t in laz_tiles(r))
    keep = ["X", "Y", "Z", "Classification", "ReturnNumber", "NumberOfReturns"]
    parts = []
    for stages, z_to_m in tile_readers(r, "laz" if on_disk else "copc", *box):
        p = pdal.Pipeline(json.dumps(stages + [
            {"type": "filters.expression", "expression": "ReturnNumber == 1 && Classification != 7 && Classification != 18"},
            {"type": "filters.crop", "bounds": f"([{box[0]},{box[2]}],[{box[1]},{box[3]}])"}]))
        for a in p.iterator(chunk_size=1_000_000):
            if len(a):
                a = repack_fields(a[keep])
                a["Z"] *= z_to_m
                parts.append(a)
    a = np.concatenate(parts)
    out = {"x": a["X"], "y": a["Y"], "z": a["Z"], "multi": a["NumberOfReturns"] > 1}
    np.savez_compressed(f, box=box, **out)
    return out["x"], out["y"], out["z"], out["multi"]


def polygons(mask, tr, min_m2=0.0):
    """The cells of a mask as one (multi)polygon, plan metres."""
    geoms = [shape(g) for g, v in shapes(mask.astype(np.uint8), mask=mask, transform=tr) if v]
    u = shapely.union_all(geoms) if geoms else shapely.Polygon()
    if u.geom_type == "MultiPolygon" and min_m2:
        u = shapely.MultiPolygon([p for p in u.geoms if p.area >= min_m2])
    return u


def find_planes(X, Y, Z, ok, rng):
    """RANSAC planes over the grid's ok cells -> [(a, b, c)], z = a x + b y + c in metres from the grid's corner."""
    left, planes = ok.copy(), []
    min_cells = MIN_FACET_M2 / CELL_M ** 2
    while len(planes) < MAX_PLANES and left.sum() >= min_cells:
        i = np.flatnonzero(left.ravel())
        x, y, z = X.ravel()[i], Y.ravel()[i], Z.ravel()[i]
        tri = rng.integers(0, len(i), (TRIES, 3))
        A = np.stack([x[tri], y[tri], np.ones_like(x[tri])], 2)
        det = np.linalg.det(A)
        A, zz = A[np.abs(det) > 1e-3], z[tri][np.abs(det) > 1e-3]
        co = np.linalg.solve(A, zz[..., None])[..., 0]
        co = co[np.hypot(co[:, 0], co[:, 1]) < np.tan(np.radians(MAX_PITCH_DEG))]
        if not len(co):
            break
        co = co[rng.integers(0, len(co), min(400, len(co)))]
        n = (np.abs(x[None] * co[:, 0, None] + y[None] * co[:, 1, None] + co[:, 2, None] - z[None]) < PLANE_M).sum(1)
        a, b, c = co[int(np.argmax(n))]
        inl = left & (np.abs(a * X + b * Y + c - Z) < PLANE_M)
        lab, m = ndimage.label(inl)
        if not m:
            break
        size = ndimage.sum_labels(inl, lab, np.arange(1, m + 1))
        k = int(np.argmax(size)) + 1
        if size[k - 1] < min_cells:
            break
        patch = lab == k
        G = np.column_stack([X[patch], Y[patch], np.ones(patch.sum())])
        a, b, c = np.linalg.lstsq(G, Z[patch], rcond=None)[0]
        planes.append((float(a), float(b), float(c)))
        left &= ~ndimage.binary_dilation(patch, iterations=1)
    return planes


def model(r, g, name, foot):
    x0, y0, x1, y1 = [float(v) for v in foot.buffer(PAD_M).bounds]
    x0, y0, x1, y1 = np.floor(x0), np.floor(y0), np.ceil(x1), np.ceil(y1)
    x, y, z, multi = returns(r, name, (x0, y0, x1, y1))
    H, W = int((y1 - y0) / CELL_M), int((x1 - x0) / CELL_M)
    tr = from_origin(x0, y1, CELL_M, CELL_M)
    i = np.clip(((y1 - y) / CELL_M).astype(int), 0, H - 1)
    j = np.clip(((x - x0) / CELL_M).astype(int), 0, W - 1)
    top = np.full((H, W), -np.inf)
    np.maximum.at(top, (i, j), z)
    n_all, n_multi = np.zeros((H, W)), np.zeros((H, W))
    np.add.at(n_all, (i, j), 1.0)
    np.add.at(n_multi, (i, j), multi.astype(float))
    size = int(3.0 / CELL_M) | 1
    share = ndimage.uniform_filter(n_multi, size) / np.maximum(ndimage.uniform_filter(n_all, size), 1e-6)
    seen = np.isfinite(top)
    idx = ndimage.distance_transform_edt(~seen, return_distances=False, return_indices=True)
    top = top[tuple(idx)]                               # a cell no return fell in takes its nearest neighbour's
    E, N = np.meshgrid(x0 + (np.arange(W) + 0.5) * CELL_M, y1 - (np.arange(H) + 0.5) * CELL_M)
    ground = g.sample(g.dem, E, N)
    tall = (top - ground > MIN_H_M) & (share <= TREE_SHARE)
    disk = ndimage.generate_binary_structure(2, 1)
    tall = ndimage.binary_opening(tall, disk, iterations=int(OPEN_M / CELL_M))
    lab, m = ndimage.label(tall)
    inside = rasterize([(foot, 1)], out_shape=(H, W), transform=tr) > 0
    over = ndimage.sum_labels(inside, lab, np.arange(1, m + 1))
    part = lab == int(np.argmax(over)) + 1
    part = ndimage.binary_fill_holes(part)
    rng = np.random.default_rng(48)
    X, Y = E - x0, N - y0
    planes = find_planes(X, Y, top, part, rng)
    res = np.stack([np.abs(a * X + b * Y + c - top) for a, b, c in planes])
    which = np.argmin(res, 0)
    outline = polygons(part, tr).buffer(CELL_M).buffer(-CELL_M).simplify(SIMPLIFY_M)
    if outline.geom_type == "MultiPolygon":
        outline = max(outline.geoms, key=lambda p: p.area)
    outline = shapely.Polygon(outline.exterior)
    roof = rasterize([(outline, 1)], out_shape=(H, W), transform=tr) > 0
    labels = np.full((H, W), -1, np.int16)
    for k in range(len(planes)):
        cells = ndimage.binary_opening((which == k) & part, disk, iterations=int(FACET_OPEN_M / CELL_M))
        lab_k, m_k = ndimage.label(cells)
        if m_k:
            sizes = ndimage.sum_labels(cells, lab_k, np.arange(1, m_k + 1))
            big = np.flatnonzero(sizes * CELL_M ** 2 >= MIN_FACET_M2) + 1
            labels[np.isin(lab_k, big)] = k
    near = ndimage.distance_transform_edt(labels < 0, return_distances=False, return_indices=True)
    labels = np.where(roof, labels[tuple(near)], -1)
    used = sorted(int(k) for k in np.unique(labels) if k >= 0)
    remap = {k: i for i, k in enumerate(used)}
    labels = np.vectorize(lambda v: remap.get(int(v), -1))(labels).astype(int)
    planes = [planes[k] for k in used]
    model_z = np.choose(np.clip(labels, 0, None), [a * X + b * Y + c for a, b, c in planes])
    fit = np.abs(model_z - top)[roof & seen]
    return {"origin": [x0, y0], "north": y1, "cell_m": CELL_M, "outline": np.round(np.asarray(outline.exterior.coords)[:, :2], 2).tolist(),
            "planes": [{"z": [round(a, 5), round(b, 5), round(c, 3)], "pitch_deg": round(float(np.degrees(np.arctan(np.hypot(a, b)))), 1),
                        "area_m2": round(float((labels == k).sum() * CELL_M ** 2), 1)} for k, (a, b, c) in enumerate(planes)],
            "labels": labels.tolist(), "top": np.round(top, 2).tolist(), "area_m2": round(outline.area, 1),
            "osm_area_m2": round(foot.area, 1),
            "osm_iou": round(outline.intersection(foot).area / outline.union(foot).area, 3),
            "osm_offset_m": round(outline.centroid.distance(foot.centroid), 1),
            "top_m": round(float(top[part].max()), 2),
            "first_returns": int(len(x)), "returns_per_m2_on_roof": round(float(n_all[part].sum() / (part.sum() * CELL_M ** 2)), 1),
            "fit_median_m": round(float(np.median(fit)), 3), "fit_p95_m": round(float(np.percentile(fit, 95)), 3)}


def main():
    for key in keys(sys.argv[1:]):
        names = SPEC[key].get("lodge_models")
        if not names:
            continue
        r = Resort(key)
        t0 = time.time()
        g = Grid(r)
        b = gpd.read_file(r.work / "osm.gpkg", layer="buildings")
        out = {}
        for name in [n for n in names if not n.startswith("_")]:
            t1 = time.time()
            out[name] = model(r, g, name, b[b.name == name].geometry.iloc[0].buffer(0))
            d = out[name]
            print(f"{key}: {name}: {d['area_m2']} m2 (OSM {d['osm_area_m2']} m2, IoU {d['osm_iou']}, {d['osm_offset_m']} m off), "
                  f"{len(d['planes'])} planes, pitches {sorted(f['pitch_deg'] for f in d['planes'])}, fit median "
                  f"{d['fit_median_m']} m, in {time.time() - t1:.1f}s", flush=True)
        (r.out / "lodge_models.json").write_text(json.dumps(out))
        print(f"{key}: total {time.time() - t0:.1f}s", flush=True)


if __name__ == "__main__":
    main()
