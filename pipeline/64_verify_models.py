"""The venue and landmark models against their own lidar, and Lumen Field's roofs against OSM.

1. Vertical rays from above onto each exported venue glb, and each landmark glb
   shaped from the lidar (manifest "landmarks" with lidar_check), at random points
   of its bounding box. Each hit is mapped back to true metres (undoing the model's
   stretch and ground plane from the manifest) and compared with the lidar surface
   (3x3 median DSM) there. Rebuilt trusses, opened-out poles and antennas, details
   added from photographs and 1 m slips at cliff edges are the expected misses.
   Pass: median |dz| <= 0.5 m and >= 85 % of hits within 2 m, for every model.
   Models the 2021 lidar does not show (built later, or a ship not there that
   day) are listed with the reason instead.
2. Lumen Field's two roofs, cut from the lidar, against the OSM building=roof
   polygons mappers traced from imagery (independent of the lidar).
   Pass: intersection over union >= 0.85 for each roof.
"""
import json
import zlib

import geopandas as gpd
import numpy as np
import open3d as o3d
import rasterio
import trimesh
from scipy import ndimage
from shapely.ops import unary_union

from config import CRS, ORIGIN_E, ORIGIN_N, OUT, ROOT, WORK, engine_y
from lidarkit import NODATA, fill_nearest
import venues

RAYS = 4000
LUMEN_ROOFS = ["635152550", "635152551"]


def seeded(name):
    """Each model's own ray sample, the same whatever other models are checked."""
    return np.random.default_rng(zlib.crc32(name.encode()))


def ray_check(glb, v, k, rng, rays=RAYS):
    """Vertical rays onto the glb at `glb` (a path, or res://...) mapped back with v["scale"] and
    v["ground_plane"], against the 3x3 median lidar."""
    glb = ROOT / "game" / str(glb).replace("res://", "") if str(glb).startswith("res://") else glb
    mesh = trimesh.load(glb, force="mesh")
    scene = o3d.t.geometry.RaycastingScene()
    scene.add_triangles(o3d.core.Tensor(np.asarray(mesh.vertices, np.float32)),
                        o3d.core.Tensor(np.asarray(mesh.faces, np.uint32)))
    lo, hi = mesh.bounds
    x = rng.uniform(lo[0], hi[0], rays)
    z = rng.uniform(lo[2], hi[2], rays)
    rays = np.column_stack([x, np.full(rays, hi[1] + 10), z, np.zeros(rays), -np.ones(rays), np.zeros(rays)])
    t = scene.cast_rays(o3d.core.Tensor(rays.astype(np.float32)))["t_hit"].numpy()
    hit = np.isfinite(t)
    e, n, y = x[hit] + ORIGIN_E, ORIGIN_N - z[hit], hi[1] + 10 - t[hit]
    e0, n0, de, dn, z0 = v["ground_plane"]
    G = de * (e - e0) + dn * (n - n0) + z0
    s = v["scale"]
    z_model = G + (y - engine_y(G, k)) / s
    with rasterio.open(OUT / "dsm_1m.tif") as dsm:
        win = rasterio.windows.from_bounds(e.min() - 5, n.min() - 5, e.max() + 5, n.max() + 5, dsm.transform)
        win = win.round_offsets().round_lengths()
        raw = dsm.read(1, window=win, boundless=True, fill_value=NODATA).astype(float)
        tr = dsm.window_transform(win)
    gap = raw == NODATA                         # no return (open water): no lidar to compare with
    a = ndimage.median_filter(fill_nearest(raw, ~gap) if gap.any() and (~gap).any() else raw, 3)
    i, j = tr.f - n - 0.5, e - tr.c - 0.5
    z_lidar = ndimage.map_coordinates(a, [i, j], order=1, mode="nearest")
    seen = ndimage.map_coordinates(ndimage.binary_dilation(gap, iterations=1).astype(float), [i, j], order=0) == 0
    z_model, z_lidar = z_model[seen], z_lidar[seen]
    d = z_model - z_lidar
    ad = np.abs(d)
    return {"rays_hit": int(hit.sum()), "rays_without_lidar": int((~seen).sum()),
            "median_abs_dz_m": round(float(np.median(ad)), 3),
            "within_2m_pct": round(float((ad <= 2).mean() * 100), 1), "p95_abs_dz_m": round(float(np.percentile(ad, 95)), 2),
            "pass": bool(np.median(ad) <= 0.5 and (ad <= 2).mean() >= 0.85)}


def lumen_roofs():
    mp = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons",
                       columns=["osm_id", "osm_way_id", "name", "leisure", "building"]).to_crs(CRS)
    cfg = venues.VENUES["lumen_field"]
    site = venues.osm_site(mp, *cfg["site"])
    P = venues.Patch(site.buffer(120).bounds)
    lidar = P.polygons(venues.roof_components(P, cfg, site), simplify=1.0, min_area=1000)
    out = {}
    for way in LUMEN_ROOFS:
        osm = mp[mp.osm_way_id == way].geometry.iloc[0]
        mine = unary_union([p for p in lidar if p.intersects(osm)])
        iou = mine.intersection(osm).area / mine.union(osm).area
        out[way] = {"osm_area_m2": round(osm.area), "lidar_area_m2": round(mine.area), "iou": round(float(iou), 3)}
    return out


def main():
    m = json.loads((ROOT / "game" / "manifest.json").read_text())
    k = m["exaggeration"]
    rep = {"rays": {name: ray_check(ROOT / "game" / "assets" / f"{name}.glb", v, k, seeded(name))
                    for name, v in m["venues"].items() if name != "statues"}}
    marks = m.get("landmarks", {})
    rep["rays"] |= {name: ray_check(v["glb"], v, k, seeded(name)) for name, v in marks.items() if v.get("lidar_check")}
    rep["not_in_lidar"] = {name: v.get("why_not_in_lidar", "") for name, v in marks.items() if not v.get("lidar_check")}
    rep["lumen_roofs_vs_osm"] = lumen_roofs()
    rep["pass"] = all(r["pass"] for r in rep["rays"].values()) and \
        all(r["iou"] >= 0.85 for r in rep["lumen_roofs_vs_osm"].values())
    (OUT / "verify_models.json").write_text(json.dumps(rep, indent=2))
    print(json.dumps(rep, indent=1))


if __name__ == "__main__":
    main()
