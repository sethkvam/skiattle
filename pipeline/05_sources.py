"""The city's sources no other step fetches, so a checkout can build from nothing. Keeps what it has.

    ../.tools/env/bin/python -I 05_sources.py      # ~8 min from nothing, 1.2 GB under data/raw/

  work/osm.gpkg          OSM over the map, in UTM 10N: Geofabrik's Washington extract through GDAL's OSM driver,
                         with its default osmconf.ini, which has every column the steps read
  work/aoi.gpkg          the city limits (OSM relation 237385), checked against config's box
  work/bathy/cudem_1m.tif  NOAA NCEI's CUDEM 1/9" tiles (config.CUDEM_TILES), warped to the master grid
  raw/ngs/marks.json     NGS Data Explorer's marks over the map (the fields 65_checkpoints.py and
                         the landmarks read are its own)
  raw/photo/kerry_2026.jpg  Kerry Park photo for 75_photo_match.py alone; a failure here only warns
  work/sources.json      what came from where, when, with the extract's MD5 as a fingerprint (nothing compares it);
                         not written when every file above was already there, so it never reads as the record
                         of a checkout whose files came from elsewhere

The first build made these by hand and no script kept how, so this was written back from what the steps
read. Its result is not the first build's file for file: OSM moves, and Geofabrik's daily files don't go
back far, so OSM_EXTRACT is the oldest that was there on 2026-11-03 (README, Windows). The review of #72 read
what that build left on the Mac: raw/osm/seattle.osm.pbf, clipped from the extract before converting, and 31 NGS
tiles. A clip with complete ways (osmium) is the standard way round the relation trouble in build_osm(), and
would take its five passes to one; the Mac can rebuild its own osm.gpkg from its October extract to compare.
"""
import hashlib
import json
import statistics
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path

import geopandas as gpd
from osgeo import gdal
from pyproj import Transformer

sys.path.insert(0, str(Path(__file__).resolve().parent))   # run as `python -I` (it reads downloads), which drops it
from config import CRS, CUDEM_BASE, CUDEM_TILES, RAW, RES, WORK, XMAX, XMIN, YMAX, YMIN  # noqa: E402

OSM_BASE = "https://download.geofabrik.de/north-america/us"
OSM_EXTRACT = "washington-261101.osm.pbf"       # dated; pruned in time, then washington-latest.osm.pbf
OSM_LATEST = "washington-latest.osm.pbf"
OSM_LAYERS = ("points", "lines", "multilinestrings", "multipolygons", "other_relations")
CITY_RELATION = "237385"                        # Seattle, boundary=administrative, admin_level=8
MARGIN_DEG = 0.01                               # about 1 km round the map: lines and shores cross its edge
NGS_BOUNDS = "https://geodesy.noaa.gov/api/nde/bounds?minlat={s}&maxlat={n}&minlon={w}&maxlon={e}"
NGS_CAP = 500                                   # the most marks one bounds query answers
NGS_NEEDED = ("SY4314", "SY4513", "SY4467", "SY4621")  # the Needle, Smith Tower, King Street Station, a far tank
PHOTO_FILE = "Space Needle and Seattle skyline from Kerry Park with waxing gibbous moon, 27 June 2026.jpg"
PHOTO_URL = "https://commons.wikimedia.org/wiki/Special:FilePath/{f}?width=3840"
AGENT = {"User-Agent": "skiattle-pipeline/1.0"}
NODATA = -9999.0
CUDEM_MARK_M = 2.0                              # a 1/9" DEM's median against surveyed marks: well under this


def fetch(url, dest, tries=6):
    """url -> dest, through dest.part: a retry resumes it by a Range request. Returns dest."""
    if dest.exists():
        return dest
    dest.parent.mkdir(parents=True, exist_ok=True)
    part = dest.with_name(dest.name + ".part")
    for attempt in range(tries):
        have = part.stat().st_size if part.exists() else 0
        req = urllib.request.Request(url, headers={**AGENT, **({"Range": f"bytes={have}-"} if have else {})})
        try:
            with urllib.request.urlopen(req, timeout=120) as r, open(part, "ab" if r.status == 206 else "wb") as f:
                while b := r.read(1 << 20):
                    f.write(b)
            part.replace(dest)
            return dest
        except OSError as e:
            print(f"  {dest.name}: try {attempt + 1}: {e}", flush=True)
            time.sleep(5 * (attempt + 1))
    raise SystemExit(f"{url}: gave up after {tries} tries")


def map_box():
    """The map's box in lon/lat, with its margin: (west, south, east, north)."""
    to_ll = Transformer.from_crs(CRS, 4326, always_xy=True)
    lon, lat = zip(*(to_ll.transform(x, y) for x in (XMIN, XMAX) for y in (YMIN, YMAX)))
    return min(lon) - MARGIN_DEG, min(lat) - MARGIN_DEG, max(lon) + MARGIN_DEG, max(lat) + MARGIN_DEG


def osm_extract():
    """The dated extract, or the latest once Geofabrik has pruned it; (path, url, md5)."""
    for name in (OSM_EXTRACT, OSM_LATEST):
        url = f"{OSM_BASE}/{name}"
        try:
            pbf = fetch(url, RAW / "osm" / name, tries=1 if name == OSM_EXTRACT else 6)
            break
        except SystemExit as e:
            print(f"  {e}", flush=True)
    else:
        raise SystemExit("no OSM extract")
    h = hashlib.md5()
    with open(pbf, "rb") as f:
        while b := f.read(1 << 24):
            h.update(b)
    return pbf, url, h.hexdigest()


def build_osm(pbf):
    """One read of the extract for each layer. Read in one pass, as ogr2ogr does by default, the driver's
    relations lose ways: on the 2026-11-01 extract Lake Washington and Puget Sound came out as rings of two
    points, and 515 other multipolygons with the wrong area, by up to 75 km²."""
    dest = WORK / "osm.gpkg"
    if dest.exists():
        return
    t0 = time.time()
    part = WORK / "osm.part.gpkg"
    part.unlink(missing_ok=True)
    gdal.SetConfigOption("CPL_TMPDIR", str(WORK))      # the OSM driver's index, a few GB of it
    gdal.SetConfigOption("OSM_MAX_TMPFILE_SIZE", "4096")
    for i, layer in enumerate(OSM_LAYERS):
        ds = gdal.VectorTranslate(str(part), str(pbf), options=gdal.VectorTranslateOptions(
            format="GPKG", spatFilter=list(map_box()), dstSRS=CRS,     # the steps ask for bbox= in UTM metres
            layers=[layer], accessMode="update" if i else None))
        if ds is None:
            raise SystemExit(f"{pbf}: VectorTranslate failed on {layer}")
        ds = None
    part.replace(dest)
    print(f"osm.gpkg: {dest.stat().st_size / 1e6:.0f} MB in {time.time() - t0:.0f} s", flush=True)


def build_aoi():
    dest = WORK / "aoi.gpkg"
    if dest.exists():
        return
    city = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", where=f"osm_id = '{CITY_RELATION}'", columns=["name", "admin_level"])
    if len(city) != 1 or city.name.iloc[0] != "Seattle":
        raise SystemExit(f"relation {CITY_RELATION} in osm.gpkg: {city.drop(columns='geometry').to_dict('records')}, not Seattle")
    # config's box was snapped outward from the city, so the city lies inside it and nearly fills it:
    # 0.6-1.6 km from each side on the 2026-11-01 extract.
    x0, y0, x1, y1 = (float(v) for v in city.to_crs(CRS).total_bounds)
    if not (XMIN <= x0 < XMIN + 2000 and XMAX - 2000 < x1 <= XMAX and YMIN <= y0 < YMIN + 2000 and YMAX - 2000 < y1 <= YMAX):
        raise SystemExit(f"the city's bounds {x0, y0, x1, y1} don't fit config's box")
    city.to_file(dest, driver="GPKG")
    print(f"aoi.gpkg: {city.name.iloc[0]}, {city.to_crs(CRS).area.iloc[0] / 1e6:.1f} km²", flush=True)


def build_cudem():
    dest = WORK / "bathy" / "cudem_1m.tif"
    if dest.exists():
        return
    tiles = [str(fetch(f"{CUDEM_BASE}/{t}", RAW / "cudem" / t)) for t in CUDEM_TILES]
    # -novshift: the tiles declare NAVD88, and to a target with no vertical datum GDAL would otherwise shift
    # them to ellipsoidal heights, 23.7 m lower here, the geoid's height. Every step reads NAVD88.
    t0 = time.time()
    dest.parent.mkdir(parents=True, exist_ok=True)
    part = dest.with_name("cudem_1m.part.tif")
    ds = gdal.Warp(str(part), tiles, options=gdal.WarpOptions(
        dstSRS=CRS, outputBounds=(XMIN, YMIN, XMAX, YMAX), xRes=RES, yRes=RES, resampleAlg="bilinear", dstNodata=NODATA,
        outputType=gdal.GDT_Float32, multithread=True, warpOptions=["NUM_THREADS=ALL_CPUS"],
        creationOptions=["COMPRESS=DEFLATE", "PREDICTOR=3", "TILED=YES", "BIGTIFF=YES"], options=["-novshift"]))
    if ds is None:
        raise SystemExit("cudem: Warp failed")
    ds = None
    off = cudem_off_marks(part)
    if abs(off[0]) > CUDEM_MARK_M:
        raise SystemExit(f"cudem: median {off[0]:+.2f} m from {off[1]} NGS marks, over {CUDEM_MARK_M} m: a vertical datum shift?")
    part.replace(dest)
    print(f"cudem_1m.tif: {dest.stat().st_size / 1e6:.0f} MB in {time.time() - t0:.0f} s, "
          f"median {off[0]:+.2f} m from {off[1]} NGS marks", flush=True)


def cudem_off_marks(path):
    """(median CUDEM - NGS height, marks compared) over the marks with an adjusted NAVD88 height."""
    marks = json.loads((RAW / "ngs" / "marks.json").read_text(encoding="utf-8"))
    to_utm = Transformer.from_crs(4326, CRS, always_xy=True)
    at, want = [], []
    for m in marks:
        if m["vertSource"].strip() == "ADJUSTED" and m["orthoHt"].strip():
            x, y = to_utm.transform(float(m["lon"]), float(m["lat"]))
            if XMIN < x < XMAX and YMIN < y < YMAX:
                at.append((x, y))
                want.append(float(m["orthoHt"]))
    ds = gdal.Open(str(path))
    x0, dx, _, y1, _, dy = ds.GetGeoTransform()
    band = ds.GetRasterBand(1)
    off = []
    for (x, y), h in zip(at, want):
        v = float(band.ReadAsArray(int((x - x0) / dx), int((y - y1) / dy), 1, 1)[0, 0])
        if v != NODATA:
            off.append(v - h)
    ds = None
    return statistics.median(off), len(off)


def fetch_marks():
    dest = RAW / "ngs" / "marks.json"
    if dest.exists():
        return
    found = {}

    def ask(w, s, e, n):
        req = urllib.request.Request(NGS_BOUNDS.format(w=w, s=s, e=e, n=n), headers=AGENT)
        with urllib.request.urlopen(req, timeout=300) as r:
            marks = json.load(r)     # parsed as JSON only: a download is data
        if len(marks) >= NGS_CAP:    # it stops there with no word of it, so ask for the quarters instead
            mx, my = (w + e) / 2.0, (s + n) / 2.0
            for box in ((w, s, mx, my), (mx, s, e, my), (w, my, mx, n), (mx, my, e, n)):
                ask(*box)
            return
        found.update((m["pid"], m) for m in marks)

    ask(*map_box())
    marks = [found[p] for p in sorted(found)]
    missing = [p for p in NGS_NEEDED if p not in found]
    if missing:
        raise SystemExit(f"NGS answered {len(marks)} marks without {missing}")
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_text(json.dumps(marks, indent=1), encoding="utf-8")
    print(f"marks.json: {len(marks)} marks", flush=True)


def fetch_photo():
    try:
        fetch(PHOTO_URL.format(f=urllib.parse.quote(PHOTO_FILE.replace(" ", "_"))), RAW / "photo" / "kerry_2026.jpg", tries=2)
    except (SystemExit, OSError) as e:
        print(f"warning: the Kerry Park photo didn't download, so 75_photo_match.py can't run: {e}", flush=True)


def main():
    t0 = time.time()
    gdal.UseExceptions()
    WORK.mkdir(parents=True, exist_ok=True)
    report = WORK / "sources.json"
    if all(f.exists() for f in (WORK / "osm.gpkg", WORK / "aoi.gpkg", WORK / "bathy" / "cudem_1m.tif",
                                RAW / "ngs" / "marks.json", RAW / "photo" / "kerry_2026.jpg")):
        print(f"sources: all there, nothing fetched, in {time.time() - t0:.1f} s", flush=True)
        return
    sources = json.loads(report.read_text(encoding="utf-8")) if report.exists() else {}
    if not (WORK / "osm.gpkg").exists():            # a checkout that has it needs no 365 MB extract
        pbf, url, md5 = osm_extract()
        build_osm(pbf)
        sources["osm"] = {"url": url, "md5": md5, "bytes": pbf.stat().st_size, "written": time.strftime("%Y-%m-%d %H:%M:%S %z")}
    build_aoi()
    fetch_marks()
    build_cudem()     # checked against the marks
    fetch_photo()
    sources.update(cudem=[f"{CUDEM_BASE}/{t}" for t in CUDEM_TILES], ngs=NGS_BOUNDS, photo=PHOTO_FILE)
    report.write_text(json.dumps(sources, indent=1), encoding="utf-8")
    print(f"sources in {time.time() - t0:.0f} s", flush=True)


if __name__ == "__main__":
    main()
