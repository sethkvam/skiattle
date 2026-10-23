"""OpenStreetMap for each ski area, straight from Overpass -> data/resorts/<key>/.

usage: r10_osm.py [baker|stevens|crystal ...]

Writes
  raw/osm.json      the Overpass response (out geom), kept as fetched
  work/osm.gpkg     layers: boundary, pistes (downhill ways and route relations, as lines),
                    piste_areas (downhill pistes mapped as areas), lifts (aerialway ways), pylons,
                    stations (aerialway=station nodes), buildings, roads, water, peaks
  aoi.json          the map's area: boundary, downhill pistes and lifts, buffered
                    resorts.AOI_BUFFER_M and snapped out to whole kilometres (UTM 10N)

Pistes keep their OSM tags as columns: piste:type, piste:difficulty, piste:grooming,
piste:name (or name), and the way or relation id. A piste relation (type=route, route=piste)
becomes one multi-line row with the relation's tags; its member ways also appear on their own
if they carry piste tags themselves.
"""
import gzip
import http.client
import json
import math
import sys
import time
import urllib.parse
import urllib.request

import geopandas as gpd
from shapely.geometry import LineString, MultiLineString, Point, Polygon, box
from shapely.ops import linemerge, unary_union

from config import CRS
from resorts import AOI_BUFFER_M, Resort, keys

OVERPASS = ["https://overpass-api.de/api/interpreter", "https://overpass.kumi.systems/api/interpreter",
            "https://overpass.private.coffee/api/interpreter"]
UA = {"User-Agent": "skiattle-pipeline/1.0 (resort maps)", "Accept-Encoding": "gzip"}
SEARCH_M = 4000.0   # pistes and lifts are searched this far past the ski-area boundary
TAGS = ["name", "piste:type", "piste:difficulty", "piste:grooming", "piste:name", "piste:ref", "piste:lit",
        "aerialway", "aerialway:occupancy", "aerialway:capacity", "aerialway:duration", "aerialway:heating",
        "building", "highway", "surface", "natural", "water", "ele", "area", "oneway", "ref", "website"]


def overpass(q):
    for attempt in range(9):
        try:
            req = urllib.request.Request(OVERPASS[attempt % len(OVERPASS)], data=urllib.parse.urlencode({"data": q}).encode(), headers=UA)
            with urllib.request.urlopen(req, timeout=300) as r:
                body = r.read()
                return json.loads(gzip.decompress(body) if r.headers.get("Content-Encoding") == "gzip" else body)
        except (OSError, http.client.IncompleteRead, json.JSONDecodeError) as e:
            print(f"  overpass attempt {attempt + 1}: {e}", flush=True)
            time.sleep(10 * (attempt + 1))
    raise RuntimeError("overpass failed")


def way_line(el):
    return LineString([(p["lon"], p["lat"]) for p in el["geometry"]])


def closed(el):
    g = el["geometry"]
    return len(g) >= 4 and g[0] == g[-1]


def rows(d):
    """Overpass elements -> {layer: [(geometry lon/lat, tags dict)]}."""
    out = {k: [] for k in ("boundary", "pistes", "piste_areas", "lifts", "stations", "pylons", "buildings", "roads",
                           "water", "peaks")}
    for el in d["elements"]:
        t = el.get("tags", {})
        meta = {**{k: t.get(k) for k in TAGS}, "osm_type": el["type"], "osm_id": el["id"]}
        if el["type"] == "node":
            p = Point(el["lon"], el["lat"])
            if t.get("aerialway") == "pylon":
                out["pylons"].append((p, meta))
            elif t.get("aerialway") == "station":
                out["stations"].append((p, meta))
            elif t.get("natural") == "peak":
                out["peaks"].append((p, meta))
            continue
        if el["type"] == "way":
            if "geometry" not in el or len(el["geometry"]) < 2:
                continue
            line = way_line(el)
            if t.get("landuse") == "winter_sports" and closed(el):
                out["boundary"].append((Polygon(line.coords), meta))
            if t.get("piste:type"):
                if closed(el) and t.get("area") == "yes":
                    out["piste_areas"].append((Polygon(line.coords), meta))
                else:
                    out["pistes"].append((line, meta))
            if t.get("aerialway") and t["aerialway"] not in ("station", "pylon"):
                out["lifts"].append((line, meta))
            if t.get("building") and closed(el):
                out["buildings"].append((Polygon(line.coords), meta))
            if t.get("highway"):
                out["roads"].append((line, meta))
            if (t.get("natural") == "water" or t.get("water")) and closed(el):
                out["water"].append((Polygon(line.coords), meta))
            continue
        # relations: piste routes and multipolygon boundaries / water
        members = [m for m in el.get("members", []) if m["type"] == "way" and "geometry" in m]
        lines = [LineString([(p["lon"], p["lat"]) for p in m["geometry"]]) for m in members
                 if len(m["geometry"]) >= 2]
        if not lines:
            continue
        if t.get("piste:type") and t.get("type") == "route":
            merged = linemerge(MultiLineString(lines))
            out["pistes"].append((merged, meta))
        elif t.get("type") == "multipolygon" and (t.get("landuse") == "winter_sports" or t.get("natural") == "water"):
            outer = [ln for m, ln in zip(members, lines) if m.get("role", "outer") == "outer"]
            from shapely.ops import polygonize
            poly = unary_union(list(polygonize(linemerge(MultiLineString(outer)))))
            if not poly.is_empty:
                out["boundary" if t.get("landuse") == "winter_sports" else "water"].append((poly, meta))
    return out


def fetch(r):
    kind, oid = r.info["osm"]
    t0 = time.time()
    b = overpass(f"[out:json][timeout:120];{kind}({oid});out geom;")
    el = b["elements"][0]
    if kind == "way":
        poly = Polygon([(p["lon"], p["lat"]) for p in el["geometry"]])
    else:
        poly = rows(b)["boundary"][0][0]
    lon0, lat0, lon1, lat1 = poly.bounds
    dlat = SEARCH_M / 111_320.0
    dlon = SEARCH_M / (111_320.0 * math.cos(math.radians((lat0 + lat1) / 2)))
    bb = f"{lat0 - dlat:.5f},{lon0 - dlon:.5f},{lat1 + dlat:.5f},{lon1 + dlon:.5f}"
    # Asked in parts: one large response is cut off in transit.
    parts = [f'{kind}({oid}); way["piste:type"]({bb}); relation["piste:type"]({bb});',
             f'way["aerialway"]({bb}); node["aerialway"~"^(station|pylon)$"]({bb}); node["natural"="peak"]({bb});'
             f'way["landuse"="winter_sports"]({bb}); relation["landuse"="winter_sports"]({bb});',
             f'way["building"]({bb}); way["natural"="water"]({bb}); relation["natural"="water"]({bb});',
             f'way["highway"]({bb});']
    seen, elements, base = set(), [], None
    for part in parts:
        res = overpass(f"[out:json][timeout:240];({part});out geom;")
        base = res.get("osm3s", {}).get("timestamp_osm_base", base)
        for el in res["elements"]:
            if (el["type"], el["id"]) not in seen:
                seen.add((el["type"], el["id"]))
                elements.append(el)
    d = {"osm3s": {"timestamp_osm_base": base}, "elements": elements}
    (r.raw / "osm.json").write_text(json.dumps(d))
    print(f"{r.key}: {len(d['elements'])} OSM elements in {time.time() - t0:.1f}s "
          f"(osm_base {d.get('osm3s', {}).get('timestamp_osm_base')})", flush=True)
    return d, poly


def main():
    for key in keys(sys.argv[1:]):
        r = Resort(key)
        d, boundary = fetch(r)
        layers = rows(d)
        gpkg = r.work / "osm.gpkg"
        gpkg.unlink(missing_ok=True)
        frames = {}
        for name, items in layers.items():
            if not items:
                continue
            g = gpd.GeoDataFrame([m for _, m in items], geometry=[g for g, _ in items], crs="EPSG:4326").to_crs(CRS)
            g.to_file(gpkg, layer=name, driver="GPKG")
            frames[name] = g
        # The map's area: the resort's own boundary, its downhill pistes and its lifts.
        own = gpd.GeoSeries([boundary], crs="EPSG:4326").to_crs(CRS).iloc[0]
        pist = frames["pistes"]
        downhill = pist[pist["piste:type"] == "downhill"]
        near = own.buffer(1500.0)
        parts = [own] + [g for g in downhill.geometry if g.intersects(near)] \
            + [g for g in frames["lifts"].geometry if g.intersects(near)]
        x0, y0, x1, y1 = unary_union(parts).buffer(AOI_BUFFER_M).bounds
        aoi = [math.floor(x0 / 1000) * 1000, math.floor(y0 / 1000) * 1000,
               math.ceil(x1 / 1000) * 1000, math.ceil(y1 / 1000) * 1000]
        (r.data / "aoi.json").write_text(json.dumps({"utm": aoi, "crs": CRS, "buffer_m": AOI_BUFFER_M}))
        inside = box(*aoi)
        counts = {k: int(v.intersects(inside).sum()) for k, v in frames.items()}
        print(f"  aoi {aoi} ({(aoi[2] - aoi[0]) / 1000:.0f} x {(aoi[3] - aoi[1]) / 1000:.0f} km); in it: {counts}",
              flush=True)
        n_named = downhill[downhill.intersects(inside)].assign(
            nm=lambda f: f["piste:name"].fillna(f["name"])).nm.dropna().nunique()
        print(f"  {n_named} distinct named downhill pistes", flush=True)


if __name__ == "__main__":
    main()
