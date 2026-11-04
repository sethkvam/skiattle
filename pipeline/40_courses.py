"""Find Seattle's natural downhill courses by fall-line tracing on the real terrain.

Surface: 4 m bare-earth DEM with building footprints raised as walls, so the
steepest-descent paths have to follow streets, parks and greenbelts the way a
rider would. Depressions are breached (WhiteboxTools least-cost breaching) so
every path drains to water.

Seeds: every local summit (highest point within 1.2 km, at least 60 m NAVD88)
inside the city. From each seed the path follows the steepest D8 descent until
it reaches water. Writes data/out/courses.gpkg and courses.json with length,
drop, gradients and the slope a rider would feel at each vertical exaggeration.
"""
import json
import math
import os
import shutil
import subprocess
import time

import geopandas as gpd
import numpy as np
import rasterio
from rasterio.enums import Resampling
from rasterio.features import rasterize
from scipy import ndimage
from shapely.geometry import LineString, Point

from config import CRS, OUT, ROOT, WORK, engine_y

R = 4.0  # analysis grid, metres
# The environment puts it in bin/ on a Mac and in Library\bin on Windows.
WBT = shutil.which("whitebox_tools", path=os.pathsep.join(str(ROOT / ".tools/env" / d) for d in ("bin", "Library/bin")))
assert WBT, "no whitebox_tools in .tools/env: make env"
EXAGGERATIONS = (1, 2, 3, 4)


def load_surface():
    with rasterio.open(OUT / "dem_1m.tif") as src:
        f = int(R / src.res[0])
        dem = src.read(1, out_shape=(src.height // f, src.width // f), resampling=Resampling.average)
        tr = src.transform * src.transform.scale(f, f)
    dem[dem < -9000] = np.nan
    return dem, tr


def masks(shape, tr):
    b = gpd.read_file(OUT / "buildings.gpkg", columns=["height"])
    b = b[b.height >= 4]
    bmask = rasterize(((g, 1) for g in b.geometry), out_shape=shape, transform=tr, fill=0, dtype="uint8")
    w = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["natural"],
                      where="natural='water' OR landuse='reservoir'").to_crs(CRS)
    wmask = rasterize(((g, 1) for g in w.geometry if g is not None), out_shape=shape, transform=tr,
                      fill=0, dtype="uint8")
    city = gpd.read_file(WORK / "aoi.gpkg").to_crs(CRS).geometry.iloc[0]
    cmask = rasterize([(city, 1)], out_shape=shape, transform=tr, fill=0, dtype="uint8")
    return bmask.astype(bool), wmask.astype(bool), cmask.astype(bool), city


def breach(surface, tr):
    src, dst = WORK / "ski_surface.tif", WORK / "ski_breached.tif"
    prof = dict(driver="GTiff", width=surface.shape[1], height=surface.shape[0], count=1,
                dtype="float32", crs=CRS, transform=tr, nodata=-9999.0, compress="deflate")
    with rasterio.open(src, "w", **prof) as d:
        d.write(np.nan_to_num(surface, nan=-9999.0).astype("float32"), 1)
    subprocess.run([WBT, "-r=BreachDepressionsLeastCost", f"--dem={src}", f"--output={dst}",
                    "--dist=250", "--fill"], check=True, capture_output=True)
    with rasterio.open(dst) as d:
        out = d.read(1)
    out[out < -9000] = np.nan
    return out


NBR = [(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)]


def trace(z, start, stop):
    """Steepest-descent D8 walk from start until a stop cell or a flat dead end."""
    H, W = z.shape
    r, c = start
    path = [(r, c)]
    seen = {start}
    while not stop[r, c]:
        best, step = 0.0, None
        for dr, dc in NBR:
            rr, cc = r + dr, c + dc
            if not (0 <= rr < H and 0 <= cc < W) or np.isnan(z[rr, cc]):
                continue
            s = (z[r, c] - z[rr, cc]) / (R * math.hypot(dr, dc))
            if s > best or (stop[rr, cc] and step is None and s >= 0):
                best, step = s, (rr, cc)
        if step is None or step in seen:
            break
        r, c = step
        seen.add(step)
        path.append(step)
    return path


def window_gradient(dist, zt, span):
    best = 0.0
    j = 0
    for i in range(len(dist)):
        while j < len(dist) and dist[j] - dist[i] < span:
            j += 1
        if j < len(dist):
            best = max(best, (zt[i] - zt[j]) / (dist[j] - dist[i]))
    return best


def main():
    t0 = time.time()
    dem, tr = load_surface()
    bmask, wmask, cmask, city = masks(dem.shape, tr)
    water = wmask | (dem < 1.6)
    surface = dem.copy()
    surface[bmask & ~water] += 60.0  # buildings become walls the fall line must route around
    z = breach(surface, tr)
    print(f"surface + breach in {time.time()-t0:.1f}s", flush=True)

    smooth = ndimage.gaussian_filter(np.nan_to_num(dem, nan=0), 3)
    peaks = (ndimage.maximum_filter(smooth, size=int(1200 / R)) == smooth) & (smooth > 60) & cmask
    # Summits under a footprint (e.g. the covered Myrtle St reservoir at Seattle's
    # high point) start from the nearest open cell instead.
    _, (nr, nc) = ndimage.distance_transform_edt(bmask, return_indices=True)
    seeds = sorted({(int(nr[r, c]), int(nc[r, c])) for r, c in zip(*np.nonzero(peaks))})
    places = gpd.read_file(WORK / "osm.gpkg", layer="points", columns=["name", "place"],
                           where="place IN ('neighbourhood','suburb','quarter')").to_crs(CRS)

    courses = []
    for r, c in seeds:
        path = trace(z, (r, c), water)
        if len(path) < 50:
            continue
        rows, cols = np.array(path).T
        xs, ys = rasterio.transform.xy(tr, rows, cols)
        zt = dem[rows, cols]
        seg = np.hypot(np.diff(xs), np.diff(ys))
        dist = np.concatenate([[0], np.cumsum(seg)])
        drop = float(np.nanmax(zt[:5]) - zt[-1])
        length = float(dist[-1])
        top = Point(xs[0], ys[0])
        name = places.iloc[places.distance(top).argmin()]["name"] if len(places) else ""
        courses.append({
            "name": f"{name} fall line",
            "start_m": round(float(zt[0]), 1), "end_m": round(float(zt[-1]), 1),
            "drop_m": round(drop, 1), "length_m": round(length),
            "mean_gradient_pct": round(drop / length * 100, 1),
            "max_100m_gradient_pct": round(window_gradient(dist, zt, 100) * 100, 1),
            "max_400m_gradient_pct": round(window_gradient(dist, zt, 400) * 100, 1),
            "geometry": LineString(np.column_stack([xs, ys, zt])),
        })
    gdf = gpd.GeoDataFrame(courses, crs=CRS).sort_values("drop_m", ascending=False)
    # Keep courses that do not share most of their line with a better one.
    keep = []
    for i, row in gdf.iterrows():
        if all(row.geometry.buffer(20).intersection(gdf.loc[k].geometry).length < 0.5 * row.geometry.length
               for k in keep):
            keep.append(i)
    gdf = gdf.loc[keep]
    for k in EXAGGERATIONS:          # slopes as ridden on the engine ground (config.engine_y)
        mean, steep = [], []
        for g in gdf.geometry:
            c = np.asarray(g.coords)
            dist = np.concatenate([[0], np.cumsum(np.hypot(np.diff(c[:, 0]), np.diff(c[:, 1])))])
            ye = engine_y(c[:, 2], k)
            mean.append((ye[0] - ye[-1]) / dist[-1])
            steep.append(window_gradient(dist, ye, 400))
        gdf[f"mean_slope_deg_x{k}"] = np.degrees(np.arctan(mean)).round(1)
        gdf[f"max_400m_slope_deg_x{k}"] = np.degrees(np.arctan(steep)).round(1)
    gdf.to_file(OUT / "courses.gpkg", layer="courses", driver="GPKG")
    table = gdf.drop(columns="geometry").to_dict("records")
    (OUT / "courses.json").write_text(json.dumps(table, indent=2))
    for t in table[:8]:
        print(t)
    print(f"{len(seeds)} summits, {len(gdf)} distinct courses. Total runtime: {(time.time()-t0)/60:.1f} min")


if __name__ == "__main__":
    main()
