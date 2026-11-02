"""The modelled lodges against their own lidar -> data/resorts/<key>/out/lodges_check.json. (K2)

usage: python -I r62_verify_lodges.py [baker ...]    (after r50_export.py)

64_verify_models.py's check on Seattle's models, on the resort's frame: vertical rays from above onto
lodges.glb at random points of each lodge's roof outline, each hit against (1) the 1 m first-return surface
(dsm_1m, 3x3 median) and, as 64_verify_models.py does where the grid fails, (2) the highest full-density first
return within RAW_R m of the hit. Pass: median |dz| <= 0.5 m and >= 85 % of hits within 2 m, on either; both are
reported. The grid keeps a cell's highest return from a window wider than the cell, so on a pitched roof it reads
high: at 34 degrees, each metre of that reach is 0.67 m.

Rays that hit no model on the lidar's roof, or the model where the lidar saw no roof, are reported too; so
are the same rays on what the model replaced, a block over OSM's footprint (the old lodges() in r50_export.py).
"""
import json
import sys
import zlib
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))    # with -I: the cached returns come from downloaded tiles
import geopandas as gpd
import numpy as np
import open3d as o3d
import shapely
import trimesh
from scipy import ndimage
from scipy.spatial import cKDTree

from config import ROOT
from r48_lodges import slug
from resortkit import Grid
from resorts import Resort, keys

RAYS = 4000
RAW_R = 0.35
SPEC = json.loads((ROOT / "pipeline" / "resort_spec.json").read_text())


def score(ad):
    return {"median_abs_dz_m": round(float(np.median(ad)), 3), "within_2m_pct": round(float((ad <= 2).mean() * 100), 1),
            "p95_abs_dz_m": round(float(np.percentile(ad, 95)), 2),
            "pass": bool(np.median(ad) <= 0.5 and (ad <= 2).mean() >= 0.85)}


def caster(vertices, faces):
    scene = o3d.t.geometry.RaycastingScene()
    scene.add_triangles(o3d.core.Tensor(np.asarray(vertices, np.float32)), o3d.core.Tensor(np.asarray(faces, np.uint32)))
    return scene


def cast(scene, gx, gz, y):
    rays = np.column_stack([gx, np.full(len(gx), y), gz, np.zeros(len(gx)), -np.ones(len(gx)), np.zeros(len(gx))])
    t = scene.cast_rays(o3d.core.Tensor(rays.astype(np.float32)))["t_hit"].numpy()
    return y - t


def check(r, g, name, m, scene, y_top, foot):
    outline = shapely.Polygon(m["outline"])
    x0, y0, x1, y1 = outline.bounds
    rng = np.random.default_rng(zlib.crc32(name.encode()))
    e, n = rng.uniform(x0, x1, RAYS * 3), rng.uniform(y0, y1, RAYS * 3)
    ok = shapely.contains_xy(outline, e, n)
    e, n = e[ok][:RAYS], n[ok][:RAYS]
    y = cast(scene, r.gx(e), r.gz(n), y_top)
    hit = np.isfinite(y)
    a = ndimage.median_filter(g.dsm, 3) if not hasattr(g, "_dsm3") else g._dsm3
    g._dsm3 = a
    z_grid = g.sample(a, e, n)
    d = np.load(r.work / f"lodge_points_{slug(name)}.npz")
    near = cKDTree(np.column_stack([d["x"], d["y"]])).query_ball_point(np.column_stack([e, n]), RAW_R)
    top = np.array([d["z"][i].max() if len(i) else np.nan for i in near])
    have = hit & np.isfinite(top)
    # What it replaced: a block over OSM's footprint, its height the 90th percentile of the surface, as lodges() made it.
    fx0, fy0, fx1, fy1 = foot.bounds
    X, Y = [v.ravel() for v in np.meshgrid(np.linspace(fx0, fx1, 12), np.linspace(fy0, fy1, 12))]
    inside = shapely.contains_xy(foot, X, Y)
    X, Y = X[inside], Y[inside]
    block = float(np.max(g.ground(X, Y))) + float(np.percentile(g.sample(g.dsm, X, Y), 90) - np.percentile(g.sample(g.dem, X, Y), 2))
    on_block = shapely.contains_xy(foot, e, n)
    res = {"rays_hit": int(hit.sum()), "rays_missed_model": int((~hit).sum()), "against_1m_surface": score(np.abs(y[hit] - z_grid[hit])),
           "against_returns": {"radius_m": RAW_R, "rays_with_returns": int(have.sum()), **score(np.abs(y[have] - top[have]))},
           "block_it_replaced": {"rays_on_block": int(on_block.sum()), "rays_on_roof_off_block": int((~on_block).sum()),
                                 **score(np.abs(block - top[on_block & np.isfinite(top)]))}}
    res["passed_on"] = "grid" if res["against_1m_surface"]["pass"] else "raw points" if res["against_returns"]["pass"] else None
    res["pass"] = res["passed_on"] is not None
    return res


def main():
    for key in keys(sys.argv[1:]):
        r = Resort(key)
        f = r.out / "lodge_models.json"
        if not f.exists():
            continue
        models = json.loads(f.read_text())
        g = Grid(r)
        scene_all = trimesh.load(r.game / "lodges.glb")
        geo = next(v for k, v in scene_all.geometry.items() if k.startswith("lodges"))
        # Nodes export without a transform of their own: vertices are already in the map's Godot frame.
        scene = caster(geo.vertices, geo.faces)
        b = gpd.read_file(r.work / "osm.gpkg", layer="buildings")
        rep = {}
        y_top = float(geo.vertices[:, 1].max()) + 10.0
        for name, m in models.items():
            rep[name] = check(r, g, name, m, scene, y_top, b[b.name == name].geometry.iloc[0].buffer(0))
            print(key, name, json.dumps(rep[name]), flush=True)
        rep["pass"] = all(v["pass"] for v in rep.values())
        (r.out / "lodges_check.json").write_text(json.dumps(rep, indent=1))
        print(key, "pass" if rep["pass"] else "FAIL", flush=True)
        if not rep["pass"]:
            sys.exit(1)


if __name__ == "__main__":
    main()
