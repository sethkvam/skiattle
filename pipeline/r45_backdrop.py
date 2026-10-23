"""The mountains round each ski area -> game/resorts/<key>/backdrop.glb (47_backdrop.py's method).

usage: r45_backdrop.py [baker|stevens|crystal ...]

A ski area's map is only its own few kilometres; what a rider sees from the lifts is the range round
it: Mount Baker and Mount Shuksan from Baker, Glacier Peak and the Stuart Range from Stevens, Mount
Rainier from Crystal. As Seattle's backdrop: the USGS 3DEP 1 arc-second DEM, warped to UTM 10N at RES
m over BOX_M either side of the map, made a TIN that keeps every sample within NEAR_M of the map, every
2nd to FAR_M and every 4th beyond, plus the top RIDGE_PCT % by curvature (the skyline). It overlaps the
map by OVERLAP_M, SINK_M lower, so Terrain3D draws on top. True scale, like the maps; Earth curvature
with refraction is in backdrop.gdshader. Colours as Seattle's: forest, snow above the snowline, rock.
"""
import json
import sys
import time

import numpy as np
import trimesh
from osgeo import gdal
from pyproj import Transformer
from scipy import ndimage
from scipy.spatial import Delaunay

from config import CRS
from resorts import Resort, keys

gdal.UseExceptions()
TILE_URL = "/vsicurl/https://prd-tnm.s3.amazonaws.com/StagedProducts/Elevation/1/TIFF/current/{t}/USGS_1_{t}.tif"
BOX_M = 60000.0
RES = 40.0
NEAR_M, FAR_M = 6000.0, 20000.0
RIDGE_PCT = 2.0
OVERLAP_M, SINK_M = 300.0, 3.0
PEAK_SEARCH_M = 600.0       # a peak's height in the mesh: the highest vertex this close to its coordinates
FOREST, SNOW, ROCK = np.array([46, 60, 52]), np.array([236, 241, 248]), np.array([104, 106, 112])
PEAKS = {"baker": {"Mount Baker": (-121.8144, 48.7768), "Mount Shuksan": (-121.5965, 48.8312)},
         "stevens": {"Glacier Peak": (-121.1139, 48.1125), "Mount Stuart": (-120.9026, 47.4751),
                     "Mount Daniel": (-121.1784, 47.5653)},
         "crystal": {"Mount Rainier": (-121.7603, 46.8529)}}


def dem(r, box):
    out = r.raw / f"backdrop_{int(RES)}m.tif"
    if out.exists():
        return out
    gdal.SetConfigOption("GDAL_HTTP_TIMEOUT", "60")
    gdal.SetConfigOption("GDAL_HTTP_MAX_RETRY", "5")
    gdal.SetConfigOption("GDAL_DISABLE_READDIR_ON_OPEN", "EMPTY_DIR")
    to_ll = Transformer.from_crs(CRS, 4326, always_xy=True)
    lon, lat = to_ll.transform([box[0], box[2], box[0], box[2]], [box[1], box[1], box[3], box[3]])
    srcs = []
    for la in range(int(np.floor(min(lat))) + 1, int(np.floor(max(lat))) + 2):
        for lo in range(-int(np.floor(max(lon))), -int(np.floor(min(lon))) + 1):
            u = TILE_URL.format(t=f"n{la}w{lo:03d}")
            try:
                gdal.Open(u)
                srcs.append(u)
            except RuntimeError:
                pass
    gdal.Warp(str(out), srcs, dstSRS=CRS, outputBounds=box, xRes=RES, yRes=RES, resampleAlg="average",
              overviewLevel="AUTO", dstNodata=-9999, creationOptions=["COMPRESS=DEFLATE", "TILED=YES"])
    print(f"  {len(srcs)} 1 arc-second tiles", flush=True)
    return out


def build(r):
    t0 = time.time()
    x0, y0, x1, y1 = r.aoi
    box = (x0 - BOX_M, y0 - BOX_M, x1 + BOX_M, y1 + BOX_M)
    ds = gdal.Open(str(dem(r, box)))
    h = ds.GetRasterBand(1).ReadAsArray().astype(np.float64)
    gt = ds.GetGeoTransform()
    h[h == -9999] = 0.0
    E = gt[0] + (np.arange(h.shape[1]) + 0.5) * gt[1]
    N = gt[3] + (np.arange(h.shape[0]) + 0.5) * gt[5]
    EE, NN = np.meshgrid(E, N)
    out_d = np.hypot(np.maximum(np.maximum(x0 - EE, EE - x1), 0), np.maximum(np.maximum(y0 - NN, NN - y1), 0))
    depth = np.minimum.reduce([EE - x0, x1 - EE, NN - y0, y1 - NN])
    ii, jj = np.indices(h.shape)
    keep = (out_d <= NEAR_M) | ((out_d <= FAR_M) & (ii % 2 == 0) & (jj % 2 == 0)) | ((ii % 4 == 0) & (jj % 4 == 0))
    curv = np.abs(ndimage.laplace(h))
    keep |= curv >= np.percentile(curv, 100 - RIDGE_PCT)
    keep &= depth < OVERLAP_M
    keep[[0, -1], :] = True
    keep[:, [0, -1]] = True
    e, n, hv = EE[keep], NN[keep], h[keep]
    F = Delaunay(np.column_stack([e, n])).simplices.astype(np.int64)
    cdepth = np.minimum.reduce([e[F].mean(1) - x0, x1 - e[F].mean(1), n[F].mean(1) - y0, y1 - n[F].mean(1)])
    F = F[cdepth < OVERLAP_M]
    y = hv - np.where(depth[keep] > 0, SINK_M, 0.0)
    V = np.column_stack([r.gx(e), y, r.gz(n)])
    nrm = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    F[nrm[:, 1] < 0] = F[nrm[:, 1] < 0][:, ::-1]
    gy, gx_ = np.gradient(h, RES)
    slope = np.degrees(np.arctan(np.hypot(gx_, gy)))[keep]
    snow = 0.3 + 0.7 * np.clip((hv - 900) / 700, 0, 1)
    rock = np.clip((slope - 38) / 12, 0, 1) * np.clip((hv - 600) / 400, 0, 1)
    col = FOREST * (1 - snow[:, None]) + SNOW * snow[:, None]
    col = col * (1 - rock[:, None]) + ROCK * rock[:, None]
    used = np.unique(F)
    remap = np.full(len(V), -1)
    remap[used] = np.arange(len(used))
    tm = trimesh.Trimesh(V[used], remap[F], process=False,
                         vertex_colors=np.column_stack([col[used], np.full(len(used), 255)]).astype(np.uint8))
    scene = trimesh.Scene()
    scene.add_geometry(tm, node_name="backdrop", geom_name="backdrop")
    r.game.mkdir(parents=True, exist_ok=True)
    scene.export(r.game / "backdrop.glb", include_normals=True)
    to_utm = Transformer.from_crs(4326, CRS, always_xy=True)
    peaks = {}
    for name, (lon, lat) in PEAKS[r.key].items():
        pe, pn = to_utm.transform(lon, lat)
        near = (e - pe) ** 2 + (n - pn) ** 2 < PEAK_SEARCH_M ** 2
        peaks[name] = {"mesh_max_m": round(float(hv[near].max()), 0) if near.any() else None,
                       "distance_km": round(float(np.hypot(pe - (x0 + x1) / 2, pn - (y0 + y1) / 2)) / 1000, 1)}
    info = {"res_m": RES, "box_m": BOX_M, "vertices": int(len(used)), "triangles": int(len(F)), "peaks": peaks,
            "seconds": round(time.time() - t0, 1)}
    (r.out / "backdrop.json").write_text(json.dumps(info, indent=1))
    print(f"{r.key}: {info}", flush=True)


def main():
    for key in keys(sys.argv[1:]):
        build(Resort(key))


if __name__ == "__main__":
    main()
