"""Horizontal alignment check: lidar vs NAIP imagery, OSM vs lidar.

Ten 600 m windows in low-rise neighbourhoods (little relief displacement in
NAIP). In each window, sub-pixel phase correlation (scikit-image) measures:
  A. lidar ground-return intensity vs NAIP luminance (edge images)
  B. OSM building footprints vs lidar building mask (nDSM > 2.5 m, no canopy)
  C. OSM road surfaces vs lidar ground intensity (asphalt is dark in lidar)
A self-test first shifts the OSM mask by a known 3 m and checks it is recovered.
Pass: median |offset| <= 2 m for each pair and no window beyond 3 m.
"""
import json
import time
import urllib.error
import urllib.request

import geopandas as gpd
import numpy as np
import pdal
import rasterio
from PIL import Image
from pyproj import Transformer
from rasterio.features import rasterize
from scipy import ndimage
from skimage.registration import phase_cross_correlation

from config import CRS, EPT_URL, OUT, RAW, WORK

PX = 0.6
SIZE = 600
WINDOWS = {
    "Ballard": (-122.3840, 47.6680), "Wallingford": (-122.3340, 47.6610),
    "Capitol Hill": (-122.3130, 47.6200), "Beacon Hill": (-122.3080, 47.5680),
    "Alaska Junction": (-122.3870, 47.5610), "Columbia City": (-122.2860, 47.5590),
    "Maple Leaf": (-122.3180, 47.6930), "Lake City": (-122.2950, 47.7190),
    "Magnolia": (-122.3990, 47.6440), "Greenwood": (-122.3550, 47.6900),
}
NAIP = ("https://imagery.nationalmap.gov/arcgis/rest/services/USGSNAIPImagery/ImageServer/exportImage"
        "?bbox={x0},{y0},{x1},{y1}&bboxSR=32610&imageSR=32610&size={n},{n}&format=png&f=image")


def naip(x0, y0, x1, y1, n, path):
    for attempt in range(5):
        try:
            if not path.exists():
                urllib.request.urlretrieve(NAIP.format(x0=x0, y0=y0, x1=x1, y1=y1, n=n), path)
            a = np.asarray(Image.open(path).convert("RGB"), float)
            break
        except (urllib.error.URLError, OSError):  # dropped connection or truncated PNG
            path.unlink(missing_ok=True)
            time.sleep(3 * (attempt + 1))
    return a.mean(axis=2)


def lidar_intensity(x0, y0, n):
    to3857 = Transformer.from_crs(CRS, "EPSG:3857", always_xy=True)
    xs, ys = zip(*(to3857.transform(x, y) for x in (x0, x0 + SIZE) for y in (y0, y0 + SIZE)))
    p = pdal.Pipeline(json.dumps([
        {"type": "readers.ept", "filename": EPT_URL,
         "bounds": f"([{min(xs)},{max(xs)}],[{min(ys)},{max(ys)}])", "resolution": 1.0},
        {"type": "filters.expression", "expression": "Classification == 2"},
        {"type": "filters.reprojection", "in_srs": "EPSG:3857", "out_srs": CRS},
    ]))
    p.execute()
    a = p.arrays[0]
    col = ((a["X"] - x0) / PX).astype(int)
    row = ((y0 + SIZE - a["Y"]) / PX).astype(int)
    ok = (col >= 0) & (col < n) & (row >= 0) & (row < n)
    s = np.zeros((n, n))
    c = np.zeros((n, n))
    np.add.at(s, (row[ok], col[ok]), a["Intensity"][ok].astype(float))
    np.add.at(c, (row[ok], col[ok]), 1)
    img = np.where(c > 0, s / np.maximum(c, 1), np.nan)
    # Fill gaps (under buildings) with the nearest sample so edges are not invented.
    idx = ndimage.distance_transform_edt(np.isnan(img), return_distances=False, return_indices=True)
    return img[tuple(idx)]


def edges(a, sigma=1.5):
    a = (a - np.nanmean(a)) / (np.nanstd(a) + 1e-9)
    return ndimage.gaussian_gradient_magnitude(a, sigma)


def offset(ref, mov, search_m=8.0):
    """Metres east/north that `mov` must move to line up with `ref`.

    Cross-correlation peak searched only within +/- search_m: Seattle's street
    grid repeats every ~70-100 m, so an unbounded search can lock onto the
    wrong block. Sub-pixel refinement by scikit-image on the winning peak.
    """
    hann = np.outer(np.hanning(ref.shape[0]), np.hanning(ref.shape[1]))
    a = (ref - ref.mean()) * hann
    b = (mov - mov.mean()) * hann
    xc = np.fft.fftshift(np.real(np.fft.ifft2(np.fft.fft2(a) * np.conj(np.fft.fft2(b)))))
    cy, cx = np.array(xc.shape) // 2
    r = int(search_m / PX)
    sub = xc[cy - r:cy + r + 1, cx - r:cx + r + 1]
    py, px = np.unravel_index(sub.argmax(), sub.shape)
    coarse = np.array([py - r, px - r], float)
    # Refine: re-centre the moving image on the coarse peak, then sub-pixel phase correlation.
    b2 = ndimage.shift(mov, coarse, order=1, mode="nearest")
    fine, _, _ = phase_cross_correlation(a, (b2 - b2.mean()) * hann, upsample_factor=20, normalization=None)
    shift = coarse + (fine if np.all(np.abs(fine) < 2) else 0)
    return float(shift[1] * PX), float(-shift[0] * PX), float(sub.max() / (np.abs(xc).max() + 1e-12))


def main():
    t0 = time.time()
    to_utm = Transformer.from_crs(4326, CRS, always_xy=True)
    bld = gpd.read_file(OUT / "buildings.gpkg", columns=["height"])
    roads = gpd.read_file(WORK / "osm.gpkg", layer="lines", columns=["highway"],
                          where="highway IN ('primary','secondary','tertiary','residential','unclassified')").to_crs(CRS)
    width = {"primary": 13, "secondary": 11, "tertiary": 10, "residential": 8, "unclassified": 8}
    (RAW / "naip").mkdir(parents=True, exist_ok=True)
    n = int(SIZE / PX)
    rows, self_test = [], None
    with rasterio.open(OUT / "dsm_1m.tif") as dsm, rasterio.open(OUT / "dem_1m.tif") as dem:
        for name, (lon, lat) in WINDOWS.items():
            cx, cy = to_utm.transform(lon, lat)
            x0, y0 = round(cx - SIZE / 2), round(cy - SIZE / 2)
            tr = rasterio.transform.from_origin(x0, y0 + SIZE, PX, PX)
            gray = naip(x0, y0, x0 + SIZE, y0 + SIZE, n, RAW / "naip" / f"{name.replace(' ', '_')}.png")
            inten = lidar_intensity(x0, y0, n)
            win = rasterio.windows.from_bounds(x0, y0, x0 + SIZE, y0 + SIZE, dsm.transform)
            ndsm = (dsm.read(1, window=win, out_shape=(n, n), resampling=rasterio.enums.Resampling.bilinear)
                    - dem.read(1, window=win, out_shape=(n, n), resampling=rasterio.enums.Resampling.bilinear))
            # Buildings are tall *and* flat-topped; canopy is tall but rough.
            rough = ndimage.generic_filter(ndsm, np.std, size=5)
            lidar_b = ((ndsm > 2.5) & (rough < 1.0)).astype(float)
            sel = bld.cx[x0:x0 + SIZE, y0:y0 + SIZE]
            osm_b = rasterize(((g, 1) for g in sel.geometry), out_shape=(n, n), transform=tr, dtype="uint8").astype(float)
            rs = roads.cx[x0:x0 + SIZE, y0:y0 + SIZE]
            osm_r = rasterize(((g.buffer(width[h] / 2), 1) for g, h in zip(rs.geometry, rs.highway)),
                              out_shape=(n, n), transform=tr, dtype="uint8").astype(float)

            if self_test is None:
                shifted = ndimage.shift(osm_b, (0, 3.0 / PX), order=0)  # 3 m east
                self_test = offset(osm_b, shifted)[:2]

            a = offset(edges(gray), edges(inten))
            b = offset(ndimage.gaussian_filter(lidar_b, 1), ndimage.gaussian_filter(osm_b, 1))
            c = offset(ndimage.gaussian_filter(-inten, 2), ndimage.gaussian_filter(osm_r, 2))
            row = {"window": name,
                   "lidar_vs_naip_m": [round(a[0], 2), round(a[1], 2)],
                   "osm_buildings_vs_lidar_m": [round(b[0], 2), round(b[1], 2)],
                   "osm_roads_vs_lidar_m": [round(c[0], 2), round(c[1], 2)]}
            rows.append(row)
            print(row, f"{time.time()-t0:.0f}s", flush=True)
            if name == "Wallingford":
                Image.fromarray(np.dstack([np.clip(gray, 0, 255).astype(np.uint8),
                                           (osm_r * 160).astype(np.uint8),
                                           (lidar_b * 255).astype(np.uint8)])).save(OUT / "alignment_wallingford.png")

    summary = {}
    for key in ("lidar_vs_naip_m", "osm_buildings_vs_lidar_m", "osm_roads_vs_lidar_m"):
        mags = [float(np.hypot(*r[key])) for r in rows]
        summary[key] = {"median_m": round(float(np.median(mags)), 2), "max_m": round(max(mags), 2),
                        "mean_vector_m": np.round(np.mean([r[key] for r in rows], axis=0), 2).tolist(),
                        "pass": bool(np.median(mags) <= 2.0 and max(mags) <= 3.0)}
    report = {"self_test_injected_3m_east": [round(v, 2) for v in self_test], "windows": rows, "summary": summary}
    (OUT / "verify_alignment.json").write_text(json.dumps(report, indent=2))
    print(json.dumps(report["summary"], indent=1), "\nself-test:", report["self_test_injected_3m_east"])
    print(f"Total runtime: {(time.time()-t0)/60:.1f} min")


if __name__ == "__main__":
    main()
