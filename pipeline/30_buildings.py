"""Attach lidar-measured heights to OSM building footprints.

For every footprint (building:part polygons replace the outline they sit in; the part
of an outline its parts leave uncovered stays a footprint of its own):
  base = 2nd percentile of the bare-earth DEM inside the footprint
  uphill = 90th percentile of it (the export keeps roofs at their true height
           above this, so steeper exaggerated hills never bury a wall)
  roof = 90th percentile of the lidar DSM inside the footprint shrunk by 1 m
Stepped buildings are then split into lidar tiers (LOD1.5, see tiers()).
Writes data/out/buildings.gpkg and prints the agreement with OSM `height` tags,
which are independent of the lidar (mostly surveyed or from building records).
"""
import json
import re
import time

import geopandas as gpd
import numpy as np
import pandas as pd
import rasterio
from pyproj import Transformer
from rasterio.features import rasterize
from rasterio.features import shapes
from rasterio.windows import Window, from_bounds
from scipy import ndimage
from skimage.filters import threshold_multiotsu
from shapely.geometry import Point, box, shape

from config import CRS, NEEDLE_LON_LAT, OUT, WORK

BLOCK = 2000
NODATA = -9999.0
MIN_HEIGHT = 3.0


def tag(other, key):
    if not isinstance(other, str):
        return None
    m = re.search(r'"%s"=>"([^"]*)"' % re.escape(key), other)
    return m.group(1) if m else None


def parse_m(v):
    if v is None:
        return np.nan
    m = re.match(r"\s*([\d.]+)\s*(m|ft|')?", v)
    if not m:
        return np.nan
    x = float(m.group(1))
    return x * 0.3048 if m.group(2) in ("ft", "'") else x


def load_footprints():
    cols = ["osm_id", "osm_way_id", "name", "building", "other_tags"]
    g = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=cols,
                      where="building IS NOT NULL OR other_tags LIKE '%\"building:part\"%'")
    g = g[g.geometry.notna() & g.geometry.is_valid].to_crs(CRS)
    g["is_part"] = g["other_tags"].map(lambda t: tag(t, "building:part") is not None)
    parts = g[g.is_part]
    outlines = g[~g.is_part]
    # Outlines with parts inside them give way to the parts, which carry the 3D shape. Mappers
    # often draw parts for only a tower or a wing (King Street Station, the Mercer Street
    # Garage), so the rest of the outline stays as a footprint of its own.
    hit = gpd.sjoin(outlines[["geometry"]], parts[["geometry"]].set_geometry(parts.representative_point()),
                    predicate="contains", how="inner").index.unique()
    rest = outlines.loc[hit].copy()
    pidx = parts.sindex
    rest["geometry"] = [o.difference(parts.geometry.iloc[list(pidx.query(o, predicate="intersects"))].union_all())
                        .buffer(-0.5).buffer(0.5) for o in rest.geometry]
    rest = rest[rest.area >= np.maximum(20.0, 0.1 * outlines.loc[rest.index].area)]
    g = pd.concat([outlines.drop(index=hit), parts, rest])
    g = g[g.area >= 8].reset_index(drop=True)
    g["osm_height"] = g["other_tags"].map(lambda t: parse_m(tag(t, "height")))
    g["levels"] = pd.to_numeric(g["other_tags"].map(lambda t: tag(t, "building:levels")), errors="coerce")
    g["colour"] = g["other_tags"].map(lambda t: tag(t, "building:colour"))
    g["material"] = g["other_tags"].map(lambda t: tag(t, "building:material"))
    print(f"{len(g)} footprints ({len(parts)} parts, {len(hit)} outlines replaced by parts, "
          f"{len(rest)} of them kept where the parts leave them uncovered)")
    return g


def zonal(g):
    """Per-footprint base and roof from blockwise rasterised IDs."""
    base_vals, roof_vals = [], []
    with rasterio.open(OUT / "dem_1m.tif") as dem, rasterio.open(OUT / "dsm_1m.tif") as dsm:
        H, W = dem.height, dem.width
        shrunk = g.geometry.buffer(-1.0)
        shrunk = shrunk.where(~shrunk.is_empty & (shrunk.area > 4), g.geometry)
        sidx = g.sindex
        for by in range(0, H, BLOCK):
            for bx in range(0, W, BLOCK):
                win = Window(bx, by, min(BLOCK, W - bx), min(BLOCK, H - by))
                tr = dem.window_transform(win)
                bounds = rasterio.windows.bounds(win, dem.transform)
                ids = sidx.query(box(*bounds))
                if len(ids) == 0:
                    continue
                shape = (win.height, win.width)
                full = rasterize(((g.geometry.iloc[i], i + 1) for i in ids), out_shape=shape,
                                 transform=tr, fill=0, dtype="int32")
                inner = rasterize(((shrunk.iloc[i], i + 1) for i in ids), out_shape=shape,
                                  transform=tr, fill=0, dtype="int32")
                a_dem = dem.read(1, window=win)
                a_dsm = dsm.read(1, window=win)
                m = (full > 0) & (a_dem != NODATA)
                base_vals.append(pd.DataFrame({"id": full[m], "v": a_dem[m]}))
                m = (inner > 0) & (a_dsm != NODATA)
                roof_vals.append(pd.DataFrame({"id": inner[m], "v": a_dsm[m]}))
    base = pd.concat(base_vals).groupby("id")["v"].quantile([0.02, 0.9]).unstack()
    roof = pd.concat(roof_vals).groupby("id")["v"].quantile([0.5, 0.9, 0.95]).unstack()
    return base, roof


def tiers(g):
    """LOD1.5: split stepped buildings into stacked flat tiers from the lidar roof.

    Roof heights inside the footprint are split into three classes with
    multi-Otsu thresholds. A class becomes its own extruded tier when it sits at
    least 5 m above the class below and is flat (std < max(3 m, 10% of its height):
    tree canopy is rough and low, tower crowns are rough but tall).
    The footprint itself keeps the lowest class's height.
    """
    cand = g[(g.area > 300) & (g.p95 - g.p50 > 6)]
    new = []
    with rasterio.open(OUT / "dsm_1m.tif") as dsm:
        for idx, b in cand.iterrows():
            x0, y0, x1, y1 = b.geometry.bounds
            win = from_bounds(x0 - 2, y0 - 2, x1 + 2, y1 + 2, dsm.transform).round_offsets().round_lengths()
            a = dsm.read(1, window=win, boundless=True, fill_value=NODATA)
            tr = dsm.window_transform(win)
            inside = rasterize([(b.geometry, 1)], out_shape=a.shape, transform=tr, dtype="uint8").astype(bool)
            inside &= a != NODATA
            h = a - b.base
            v = h[inside]
            if v.size < 200 or np.ptp(v) < 6:
                continue
            t = threshold_multiotsu(v, classes=3)
            cls = [v[v <= t[0]], v[(v > t[0]) & (v <= t[1])], v[v > t[1]]]
            med = [float(np.median(c)) if c.size else np.nan for c in cls]
            added = False
            for level in (1, 2):
                if not med[level] - med[level - 1] > 5:
                    continue
                m = ndimage.binary_opening(inside & (h > t[level - 1]), iterations=2)
                for geom, _ in shapes(m.astype("uint8"), mask=m, transform=tr):
                    poly = shape(geom).simplify(0.75).buffer(0)
                    if poly.area < 40:
                        continue
                    sel = rasterize([(poly, 1)], out_shape=a.shape, transform=tr, dtype="uint8").astype(bool) & inside
                    hv = h[sel]
                    if hv.size < 30 or np.std(hv) > max(3.0, 0.1 * np.median(hv)):
                        continue
                    new.append({"osm_way_id": b.osm_way_id, "name": b["name"], "building": b.building,
                                "colour": b.colour, "material": b.material,
                                "is_part": True, "osm_height": np.nan, "levels": np.nan, "base": b.base,
                                "uphill": b.uphill,
                                "height": float(np.median(hv)), "geometry": poly})
                    added = True
            if added:
                g.at[idx, "height"] = max(med[0], MIN_HEIGHT)
    tiers_df = gpd.GeoDataFrame(new, crs=g.crs)
    print(f"{len(cand)} stepped candidates -> {len(tiers_df)} lidar tiers", flush=True)
    return tiers_df


def main():
    t0 = time.time()
    g = load_footprints()
    base, roof = zonal(g)
    g["base"] = base[0.02].reindex(g.index + 1).values
    g["uphill"] = base[0.9].reindex(g.index + 1).values
    for q, col in ((0.5, "p50"), (0.9, "roof"), (0.95, "p95")):
        g[col] = roof[q].reindex(g.index + 1).values - g["base"]
    g = g[g.base.notna()].copy()
    g["height"] = g.roof.clip(lower=MIN_HEIGHT).fillna(MIN_HEIGHT)
    g["osm_height_check"] = g.height  # single-prism height, compared against OSM below
    g = pd.concat([g, tiers(g)], ignore_index=True)
    g["roof"] = g.base + g.height
    # The Space Needle is rebuilt as a lathe from its own point cloud (45_space_needle.py).
    # Drop every structure over 20 m near its axis, including lidar tiers cut from
    # neighbouring footprints that caught the saucer.
    axis = Point(*Transformer.from_crs(4326, CRS, always_xy=True).transform(*NEEDLE_LON_LAT))
    g = g[(g.osm_way_id != "12903132") & ~((g.distance(axis) < 30) & (g.height > 20))]
    g[["osm_way_id", "name", "building", "colour", "material", "is_part", "osm_height", "levels", "base", "uphill", "roof",
       "height", "geometry"]] \
        .to_file(OUT / "buildings.gpkg", layer="buildings", driver="GPKG")

    chk = g[g.osm_height.notna() & (g.osm_height > 3)]
    d = chk.osm_height_check - chk.osm_height
    tall = chk.osm_height >= 60
    report = {
        "footprints": int(len(g)),
        "with_osm_height": int(len(chk)),
        "median_diff_m": round(float(d.median()), 2),
        "median_abs_diff_m": round(float(d.abs().median()), 2),
        "within_3m_pct": round(float((d.abs() <= 3).mean() * 100), 1),
        "towers_60m_plus": int(tall.sum()),
        "towers_median_abs_diff_m": round(float(d[tall].abs().median()), 2),
        "towers_within_5pct": round(float(((d[tall].abs() / chk.osm_height[tall]) <= 0.05).mean() * 100), 1),
        "tall_towers": chk.sort_values("osm_height", ascending=False).head(10)[
            ["name", "osm_height", "osm_height_check"]].round(1).to_dict("records"),
    }
    (OUT / "buildings_check.json").write_text(json.dumps(report, indent=2, default=str))
    print(json.dumps(report, indent=1, default=str))
    print(f"Total runtime: {(time.time()-t0)/60:.1f} min")


if __name__ == "__main__":
    main()
