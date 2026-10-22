"""Distant terrain backdrop (Olympics, Cascades, Mount Rainier) -> game/assets/backdrop.glb

usage: 47_backdrop.py [exaggeration] [tower_scale]

USGS 3DEP 1 arc-second DEM (COG tiles streamed with GDAL /vsicurl/), warped to
UTM 10N at RES m over the BOX around Seattle. Outside the 1 m AOI only: the
mesh overlaps the AOI edge by OVERLAP m and sits SINK m lower there, so
Terrain3D always draws on top of it.

Engine height: y = config.engine_y(h, k_d), the city's ground mapping with an
exaggeration k_d that tapers from the map's k at the AOI edge (no step where the
backdrop meets the city) to the tower scale at TAPER m outside it. Mountains are stretched like the towers so
that, seen from the city, they keep their real order against the skyline and
clear the exaggerated near ridges: with true-height mountains, a 3x Capitol Hill
hides Rainier from the UW's Rainier Vista. Earth curvature with standard
refraction (R' = R / (1 - 0.13)) is applied in backdrop.gdshader relative to the
camera and stretched the same way; from downtown, Rainier's summit sits about
550 m (true) below where a flat world would put it.

Mesh: a triangulated irregular network. DEM samples are kept at 150 m within
NEAR m of the AOI, every 2nd beyond, every 4th past FAR m, plus every sample
whose curvature is in the top RIDGE_PCT % (ridges, peaks and cliff edges that
form the skyline). Delaunay triangulation in plan view makes one crack-free mesh.
Vertex colours: water on lakes (level patches of the hydro-flattened DEM), dark
forest with snow on gentle ground, full snow above the winter snowline, rock on
cliffs.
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

from config import CRS, ORIGIN_E, ORIGIN_N, OUT, RAW, ROOT, XMAX, XMIN, YMAX, YMIN, engine_y

gdal.UseExceptions()
TILE_URL = "/vsicurl/https://prd-tnm.s3.amazonaws.com/StagedProducts/Elevation/1/TIFF/current/{t}/USGS_1_{t}.tif"
LATS, LONS = (47, 48, 49), (121, 122, 123, 124)   # tile names nLAT wLON cover LAT-1..LAT, -LON..-LON+1
BOX = (390000, 5110000, 710000, 5430000)          # 320 x 320 km, UTM 10N
RES = 150.0
NEAR, FAR = 25000.0, 80000.0
RIDGE_PCT = 2.5
OVERLAP, SINK = 600.0, 4.0
TAPER = 15000.0
FOREST, SNOW, ROCK = np.array([46, 60, 52]), np.array([236, 241, 248]), np.array([104, 106, 112])
LAKE = np.array([71, 97, 112])    # the lakes.glb water colour
LAKE_CELLS = 20                    # 0.45 km2 at 150 m
PEAKS = {"Mount Rainier": (-121.7603, 46.8529), "Mount Baker": (-121.8144, 48.7768),
         "Mount Olympus": (-123.7108, 47.8013), "The Brothers": (-123.1317, 47.6496),
         "Glacier Peak": (-121.1139, 48.1125)}


def dem():
    out = RAW / "backdrop" / f"dem_{int(RES)}m.tif"
    if out.exists():
        return out
    out.parent.mkdir(parents=True, exist_ok=True)
    gdal.SetConfigOption("GDAL_HTTP_TIMEOUT", "60")
    gdal.SetConfigOption("GDAL_HTTP_MAX_RETRY", "5")
    gdal.SetConfigOption("GDAL_DISABLE_READDIR_ON_OPEN", "EMPTY_DIR")
    srcs = []
    for lat in LATS:
        for lon in LONS:
            u = TILE_URL.format(t=f"n{lat}w{lon}")
            try:
                gdal.Open(u)
                srcs.append(u)
            except RuntimeError:
                pass  # no tile (open ocean)
    print(f"{len(srcs)} 1 arc-second tiles", flush=True)
    gdal.Warp(str(out), srcs, dstSRS=CRS, outputBounds=BOX, xRes=RES, yRes=RES, resampleAlg="average",
              overviewLevel="AUTO", dstNodata=-9999, creationOptions=["COMPRESS=DEFLATE", "TILED=YES"])
    return out


def outside_distance(e, n):
    """Distance (m) from each point to the AOI rectangle; 0 inside."""
    dx = np.maximum(np.maximum(XMIN - e, e - XMAX), 0)
    dy = np.maximum(np.maximum(YMIN - n, n - YMAX), 0)
    return np.hypot(dx, dy)


def inside_depth(e, n):
    """How far (m) a point lies inside the AOI rectangle; <= 0 outside."""
    return np.minimum.reduce([e - XMIN, XMAX - e, n - YMIN, YMAX - n])


def main():
    k = float(sys.argv[1]) if len(sys.argv) > 1 else 1.0
    far = float(sys.argv[2]) if len(sys.argv) > 2 else 1.0
    t0 = time.time()
    ds = gdal.Open(str(dem()))
    h = ds.GetRasterBand(1).ReadAsArray().astype(np.float64)
    gt = ds.GetGeoTransform()
    h[h == -9999] = 0.0
    rows, cols = h.shape
    E = gt[0] + (np.arange(cols) + 0.5) * gt[1]
    N = gt[3] + (np.arange(rows) + 0.5) * gt[5]
    EE, NN = np.meshgrid(E, N)
    print(f"DEM {cols}x{rows} at {RES:.0f} m in {time.time() - t0:.0f}s", flush=True)

    # Sample selection for the TIN.
    d_out = outside_distance(EE, NN)
    depth = inside_depth(EE, NN)
    ii, jj = np.indices(h.shape)
    keep = (d_out <= NEAR) | ((d_out <= FAR) & (ii % 2 == 0) & (jj % 2 == 0)) | ((ii % 4 == 0) & (jj % 4 == 0))
    curv = np.abs(ndimage.laplace(h))
    keep |= (curv >= np.percentile(curv, 100 - RIDGE_PCT)) & (h > 50)
    keep &= depth < OVERLAP
    keep[[0, -1], :] = True  # box border, so the hull is the whole box
    keep[:, [0, -1]] = True
    e, n, hv = EE[keep], NN[keep], h[keep]
    tri = Delaunay(np.column_stack([e, n]))
    F = tri.simplices.astype(np.int64)
    # Drop triangles that lie wholly inside the AOI (Terrain3D draws there).
    cdepth = inside_depth(e[F].mean(1), n[F].mean(1))
    F = F[cdepth < OVERLAP]
    print(f"TIN: {len(e)} of {h.size} samples, {len(F)} triangles in {time.time() - t0:.0f}s", flush=True)

    kd = far + (k - far) * np.clip(1 - outside_distance(e, n) / TAPER, 0, 1)
    y = engine_y(hv, kd)
    y[hv <= 0.5] = -20.0                                # sea: under the Puget Sound plane
    y[inside_depth(e, n) > 0] -= SINK * k
    V = np.column_stack([e - ORIGIN_E, y, ORIGIN_N - n])
    # Faces must wind counter-clockwise seen from +y (glTF front faces).
    nrm = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    F[nrm[:, 1] < 0] = F[nrm[:, 1] < 0][:, ::-1]

    gy, gx_ = np.gradient(h, RES)
    slope = np.degrees(np.arctan(np.hypot(gx_, gy)))[keep]
    snow = 0.3 + 0.7 * np.clip((hv - 900) / 700, 0, 1)
    rock = np.clip((slope - 38) / 12, 0, 1) * np.clip((hv - 600) / 400, 0, 1)
    col = FOREST * (1 - snow[:, None]) + SNOW * snow[:, None]
    col = col * (1 - rock[:, None]) + ROCK * rock[:, None]
    col[hv <= 0.5] = (28, 51, 69)
    # Lakes: 3DEP DEMs are hydro-flattened, so a lake is a connected patch of exactly level
    # ground. Patches of at least LAKE_CELLS cells above the Sound take the lakes' water colour.
    lake = (ndimage.maximum_filter(h, 3) - ndimage.minimum_filter(h, 3) < 0.05) & (h > 2.0)
    lab, nlab = ndimage.label(lake)
    size = ndimage.sum(lake, lab, np.arange(1, nlab + 1))
    lake = np.isin(lab, 1 + np.nonzero(size >= LAKE_CELLS)[0])
    col[lake[keep]] = LAKE
    used = np.unique(F)
    remap = np.full(len(V), -1)
    remap[used] = np.arange(len(used))
    tm = trimesh.Trimesh(V[used], remap[F], process=False,
                         vertex_colors=np.column_stack([col[used], np.full(len(used), 255)]).astype(np.uint8))
    path = ROOT / "game" / "assets" / "backdrop.glb"
    scene = trimesh.Scene()
    scene.add_geometry(tm, node_name="backdrop", geom_name="backdrop")
    scene.export(path, include_normals=True)  # smooth, area-weighted: Godot makes none on import

    to_utm = Transformer.from_crs(4326, CRS, always_xy=True)
    peaks = {}
    for name, (lon, lat) in PEAKS.items():
        pe, pn = to_utm.transform(lon, lat)
        r, c = int((pn - gt[3]) / gt[5]), int((pe - gt[0]) / gt[1])
        if 0 <= r < rows and 0 <= c < cols:
            win = h[max(r - 3, 0):r + 4, max(c - 3, 0):c + 4]
            near = ((e - pe) ** 2 + (n - pn) ** 2) < (3 * RES) ** 2
            peaks[name] = {"dem_150m_max_m": round(float(win.max()), 0),
                           "mesh_max_m": round(float(hv[near].max()), 0) if near.any() else None,
                           "distance_km_from_origin": round(float(np.hypot(pe - ORIGIN_E, pn - ORIGIN_N)) / 1000, 1)}
    info = {"exaggeration_at_edge": k, "mountain_scale": far, "taper_m": TAPER, "res_m": RES, "vertices": int(len(used)),
            "lake_km2": round(float(lake.sum()) * RES * RES / 1e6, 1),
            "triangles": int(len(F)), "peaks": peaks}
    (OUT / "backdrop.json").write_text(json.dumps(info, indent=1))
    print(json.dumps(info, indent=1))
    print(f"Total runtime: {(time.time() - t0) / 60:.1f} min")


if __name__ == "__main__":
    main()
