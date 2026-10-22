"""Seattle's two historic railroad stations: King Street Station (1906) and Union Station (1911).

Both replace their extruded OSM rows and are shaped by their own lidar (King County 2021:
data/out/dsm_1m.tif, 3x3 median; the full-density returns of the same survey, USGS EPT
WA_KingCo_1_2021, for the dimensions the 1 m surface cannot resolve). Roof planes are fitted to
the 1 m surface at build time (it reads every slope ~0.5 m high, and the ray check compares
with it); outlines are the surface's eave lines; walls, trim, windows and the tower's stages
come from photographs and published facts (sources in each manifest entry).

King Street Station (Reed and Stem, 1906)
    king_street_station: the L-shaped red-brick station under a green-glazed tile hip roof (two
    overlapping hip-roofed blocks of one pitch, the roof their upper envelope, faces cut as exact
    planes), granite-clad ground floor, cream terra-cotta cornice and string course, the low
    flat-roofed Jackson Street wing on the north and the canopy along the west front. Snow lies on
    the roofs; the hips and ridges show their green tile caps.
    king_street_station_tower: the 74 m (242 ft) clock tower modelled on the campanile of St Mark's
    in Venice, a separate model so that it stretches like a tower (config.structure_scale of its
    own height) while the station stretches like a low-rise building. Its stages were measured
    from the full-density returns: the brick shaft (9.6 m square) with its blind arcade and slit
    windows, the belt course and balustrade, the open arcade of three arches a side, the main
    cornice, the set-back clock stage with four clock faces (E. Howard & Co.), the upper cornice,
    the walkway behind its iron railing, the pyramid cap of glass tile with a dormer on each face,
    and the finial, whose tip stands on NGS intersection station SY4467 "KING STREET STATION
    TOWER" (data/raw/ngs/marks.json) at the lidar's highest return, 80.74 m NAVD88. The clock
    dials (and Union Station's round window and clock) are drawn round in the engine, their
    vertical offsets divided by the stretch.
    The tower's ledges are ~1 m wide and the 1 m surface spreads every level by about that much,
    so the tower cannot meet the 1 m ray check (a uniform 1 m widening of every ledge still scores
    69 %); against the full-density returns (the highest return within 0.3 m of each ray) the same
    4000 rays pass (median |dz| 0.09 m, 89 % within 2 m). The model keeps the returns' dimensions.
    The station's outline (OSM way 4725281) is not in buildings.gpkg: 30_buildings drops an
    outline that contains a building:part, and only the tower (part 442511850) is mapped. So the
    tiles carried the tower as a 75 m box and no station; this module claims only that row.

Union Station (D. J. Patterson, 1911)
    union_station: the Beaux-Arts head house on S Jackson Street. The lidar shows a gabled hall
    (outer roof over the barrel vault, which hangs from trusses inside) with a glazed strip along
    its west slope, hip-roofed side wings, the taller head block on Jackson Street with its
    pediment, and the flat-roofed annex on the track side. The great semicircular window lights
    the hall from its south gable over the annex; the clock, cornices, balustrade and the green
    entrance marquee are on the north front. Red brick over a granite base with cream terra cotta.
    The site falls 7 m from Jackson Street to the east plaza, so Union Station stands on a level
    ground plane at its uphill ground (level_mapping) rather than lidarkit's tilted fit, which on
    this slope would lean every cornice by 9 deg; the east side's extra wall goes down to the
    plaza as the real one does.

Heights map as Godot y = E(G) + s (z - G) on each model's own ground plane (lidarkit.mapping),
so 64_verify_models.ray_check can undo them.
"""
import json
import math

import geopandas as gpd
import mapbox_earcut as earcut
import numpy as np
from pyproj import Transformer
from scipy import ndimage
from shapely.geometry import Point, Polygon, box
from shapely.ops import unary_union

from config import CRS, ORIGIN_E, ORIGIN_N, RAW, ROOT, WORK, engine_y, structure_scale
from lidarkit import NODATA, SNOW, Patch, mapping, surface
from meshkit import arch, export_glb, gx, gz, lathe, merge, polys, triangulate

ASSETS = ROOT / "game" / "assets"

# ----------------------------------------------------------------- colours ----
KSS_BRICK = (140, 64, 50, 128)        # red-brown brick, punched windows (facade shader)
KSS_GRANITE = (168, 164, 156, 0)
KSS_TRIM = (224, 214, 192)            # cream terra cotta and cast stone (photos)
TOWER_BRICK = (128, 58, 46)
TOWER_BRICK_DARK = (104, 46, 38)      # the blind arcade's recesses
OPENING = (26, 28, 34)
GREEN_TILE = (62, 104, 78)            # green-glazed Ludowici clay tile (main roof)
GLASS_TILE = (72, 52, 62)             # the tower's glass Ludowici tile, turned purple by manganese
DIAL = (236, 234, 224)
IRON = (34, 36, 38)
CANOPY = (58, 62, 66)
UNION_BRICK = (154, 76, 58, 128)      # orange-red brick, punched windows
UNION_BRICK_BLANK = (154, 76, 58, 0)
UNION_GRANITE = (178, 174, 166, 0)
UNION_TRIM = (226, 216, 196)
UNION_TRIM_F = (226, 216, 196, 0)
MARQUEE = (46, 88, 70)
SKYLIGHT = (52, 64, 74)

FLAT = 1e9


# ------------------------------------------------------------ mesh helpers ----

def newell(V):
    V = np.asarray(V, float)
    c = V.mean(0)
    n = np.cross(V - c, np.roll(V, -1, 0) - c).sum(0)
    return n / (np.linalg.norm(n) + 1e-12)


def frame(nrm):
    U = np.cross([0.0, 1.0, 0.0], nrm)
    U = np.array([1.0, 0, 0]) if np.linalg.norm(U) < 1e-6 else U / np.linalg.norm(U)
    return U, np.cross(nrm, U)


def planar(V, rgb, out=None):
    """A planar polygon (Godot coordinates, any winding, may be concave) as triangles facing `out`."""
    V = np.asarray(V, float)
    keep = np.r_[True, np.linalg.norm(np.diff(V, axis=0), axis=1) > 1e-6]
    V = V[keep]
    if len(V) > 3 and np.linalg.norm(V[0] - V[-1]) < 1e-6:
        V = V[:-1]
    if len(V) < 3:
        return None
    n = newell(V)
    if out is not None and np.dot(n, out) < 0:
        V, n = V[::-1], -n
    U, W = frame(n)
    uv = np.column_stack([V @ U, V @ W])
    if abs(Polygon(uv).area) < 1e-6:
        return None
    tri = earcut.triangulate_float64(uv, np.array([len(uv)], np.uint32)).reshape(-1, 3).astype(np.int64)
    if not len(tri):
        return None
    a = uv[tri]
    ccw = (a[:, 1, 0] - a[:, 0, 0]) * (a[:, 2, 1] - a[:, 0, 1]) - (a[:, 1, 1] - a[:, 0, 1]) * (a[:, 2, 0] - a[:, 0, 0])
    tri[ccw < 0] = tri[ccw < 0][:, ::-1]
    return V, tri, np.tile(rgb, (len(V), 1))


def eng(P3, y):
    P3 = np.asarray(P3, float)
    return np.column_stack([gx(P3[:, 0]), y(P3[:, 0], P3[:, 1], P3[:, 2]), gz(P3[:, 1])])


def gdir(de, dn, dz=0.0):
    """A true-space direction (east, north, up) in Godot axes."""
    return np.array([de, dz, -dn], float)


def poly3(P3, y, rgb, out_true):
    """Planar polygon given in true metres (east, north, z), facing the true direction out_true."""
    return planar(eng(P3, y), rgb, gdir(*out_true))


def flat_up(poly, z, y, rgb, down=False):
    out = []
    for p in polys(poly):
        T = triangulate(p)
        if len(T):
            out.append(surface(T, np.full(T.shape[:2], z), y, lambda e, n, zz, sl, c=rgb: np.array(c, float), down=down))
    return out


def plane_faces(poly, abc, y, rgb):
    """Roof face over poly on the plane z = a e + b n + c, facing up."""
    a, b, c = abc
    out = []
    for p in polys(poly):
        T = triangulate(p)
        if len(T):
            z = a * T[..., 0] + b * T[..., 1] + c
            out.append(surface(T, z, y, lambda e, n, zz, sl, c=rgb: np.array(c, float)))
    return out


def wall(p0, p1, prof, z_bot, bands, y, out_en):
    """Vertical wall over p0-p1 (east, north) from true z_bot up to the profile prof [(s, z), ...]
    (s along the wall, 0..L), split into colour bands [(z_top, rgb/rgba), ...] (true z, the last
    band runs to the profile), facing the horizontal direction out_en."""
    p0, p1 = np.asarray(p0, float), np.asarray(p1, float)
    L = np.linalg.norm(p1 - p0)
    if L < 1e-3:
        return []
    u = (p1 - p0) / L
    shape = Polygon([(0, z_bot), (L, z_bot)] + [(s, z) for s, z in sorted(prof, reverse=True)])
    if not shape.is_valid:
        shape = shape.buffer(0)
    out, lo = [], -1e4
    for i, (zt, rgb) in enumerate(bands):
        hi = 1e4 if i == len(bands) - 1 else (float(zt(*((p0 + p1) / 2))) if callable(zt) else zt)
        for piece in polys(shape.intersection(box(-1, lo, L + 1, hi))):
            q = np.asarray(piece.exterior.coords)[:-1]
            en = p0 + np.outer(q[:, 0], u)
            pm = poly3(np.column_stack([en, q[:, 1]]), y, rgb, (out_en[0], out_en[1], 0.0))
            if pm is not None:
                out.append(pm)
        lo = hi
    return out


def rect_walls(r, z_top, z_bot, bands, y, prof=None, skip=()):
    """Walls round the rectangle r = (x0, y0, x1, y1): a flat top z_top, or prof(side, L) -> profile
    for sides 'S', 'E', 'N', 'W' (gable ends)."""
    x0, y0, x1, y1 = r
    sides = {"S": ((x0, y0), (x1, y0), (0, -1)), "E": ((x1, y0), (x1, y1), (1, 0)),
             "N": ((x1, y1), (x0, y1), (0, 1)), "W": ((x0, y1), (x0, y0), (-1, 0))}
    out = []
    for k, (a, b, o) in sides.items():
        if k in skip:
            continue
        L = math.dist(a, b)
        pr = prof(k, L) if prof is not None else None
        out += wall(a, b, pr or [(0, z_top), (L, z_top)], z_bot, bands, y, o)
    return out


def box_solid(poly, z0, z1, y, side_rgb, top_rgb, bottom=True):
    """A closed prism over poly from true z0 to z1: walls, top, and (bottom) underside."""
    out = []
    for p in polys(poly):
        ring = np.asarray(p.exterior.coords)[:-1]
        if Polygon(ring).exterior.is_ccw is False:
            ring = ring[::-1]
        for a, b in zip(ring, np.roll(ring, -1, 0)):
            d = b - a
            out += wall(a, b, [(0, z1), (np.hypot(*d), z1)], z0, [(z1, side_rgb)], y, (d[1], -d[0]))
        for r in p.interiors:
            rr = np.asarray(r.coords)[:-1]
            if Polygon(rr).exterior.is_ccw:
                rr = rr[::-1]
            for a, b in zip(rr, np.roll(rr, -1, 0)):
                d = b - a
                out += wall(a, b, [(0, z1), (np.hypot(*d), z1)], z0, [(z1, side_rgb)], y, (d[1], -d[0]))
        out += flat_up(p, z1, y, top_rgb)
        if bottom:
            out += flat_up(p, z0, y, side_rgb, down=True)
    return out


def halfplane(a, b, c, region):
    """region ∩ {a e + b n + c >= 0}."""
    x0, y0, x1, y1 = region.bounds
    P = np.array([[x0 - 1, y0 - 1], [x1 + 1, y0 - 1], [x1 + 1, y1 + 1], [x0 - 1, y1 + 1]])
    s = P @ np.array([a, b]) + c
    out = []
    for i in range(4):
        p, q, sp, sq = P[i], P[(i + 1) % 4], s[i], s[(i + 1) % 4]
        if sp >= 0:
            out.append(p)
        if (sp >= 0) != (sq >= 0):
            out.append(p + (q - p) * (sp / (sp - sq)))
    if len(out) < 3:
        return Polygon()
    return region.intersection(Polygon(out))


def hip_planes(r, ze, t):
    """The four planes (a, b, c) of a hip roof on rectangle r, eave height ze at its edges, pitch t."""
    x0, y0, x1, y1 = r
    return [(t, 0.0, ze - t * x0), (-t, 0.0, ze + t * x1), (0.0, t, ze - t * y0), (0.0, -t, ze + t * y1)]


def hip_faces(rects, ze, t):
    """Faces [(polygon, plane, rect index)] of overlapping hip-roofed rectangles of one eave height
    and pitch: the upper envelope of their roofs."""
    out = []
    for k, r in enumerate(rects):
        pl = hip_planes(r, ze, t)
        for i, p in enumerate(pl):
            reg = box(*r)
            for j, q in enumerate(pl):
                if j != i:
                    reg = halfplane(q[0] - p[0], q[1] - p[1], q[2] - p[2], reg)
            for m, o in enumerate(rects):
                if m == k:
                    continue
                higher = box(*o)
                for q in hip_planes(o, ze, t):
                    higher = halfplane(q[0] - p[0], q[1] - p[1], q[2] - p[2] - 1e-6, higher)
                reg = reg.difference(higher)
            out += [(g, p, k) for g in polys(reg) if g.area > 0.05]
    return out


def ridge_caps(faces, y, rgb, w=0.22, h=0.14):
    """Tile caps along the hips and ridges (edges shared by two faces of one hip roof)."""
    out = []
    for i in range(len(faces)):
        for j in range(i + 1, len(faces)):
            (gi, pi, ki), (gj, pj, kj) = faces[i], faces[j]
            if ki != kj:
                continue
            line = gi.boundary.intersection(gj.boundary)
            for seg in getattr(line, "geoms", [line]):
                if seg.geom_type != "LineString" or seg.length < 0.5:
                    continue
                a, b = np.asarray(seg.coords)[0], np.asarray(seg.coords)[-1]
                d = (b - a) / np.linalg.norm(b - a)
                lat = np.array([-d[1], d[0]])
                ci = np.asarray(gi.representative_point().coords[0])
                if (ci - a) @ lat < 0:
                    lat = -lat                              # lat points into face i

                def z(p, pl):
                    return pl[0] * p[0] + pl[1] * p[1] + pl[2]
                A0, A1 = (*a, z(a, pi) + h), (*b, z(b, pi) + h)
                for side, pl in ((1, pi), (-1, pj)):
                    L0, L1 = a + side * lat * w, b + side * lat * w
                    Q = [A0, A1, (*L1, z(L1, pl) + 0.02), (*L0, z(L0, pl) + 0.02)]
                    nrm = np.array([-pl[0], -pl[1], 1.0])
                    out.append(poly3(Q, y, rgb, nrm + np.array([*(side * lat), 0]) * 0.3))
    return [p for p in out if p is not None]


def ngs_point(pid):
    m = [x for x in json.loads((RAW / "ngs" / "marks.json").read_text()) if x["pid"] == pid][0]
    return Transformer.from_crs(4326, CRS, always_xy=True).transform(float(m["lon"]), float(m["lat"])), m


def osm_outline(way):
    g = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["osm_way_id"],
                      where=f"osm_way_id = '{way}'").to_crs(CRS)
    return unary_union(list(g.geometry))


def rings(geom, pad=1.0):
    return [[[round(x, 2), round(v, 2)] for x, v in np.asarray(p.exterior.coords)] for p in polys(geom.buffer(pad))]


def level_mapping(P, area, k, tower_scale, top_pct=99.5):
    """lidarkit.mapping on a level ground plane at the 90th percentile of the bare earth under
    `area` (the building tiles' uphill rule) instead of the fitted tilted plane: on a steep site in
    the shore band a tilted plane shears every cornice (y = E(G) + s (z - G) moves by
    (E'(G) - s) per metre of G), so Union Station, on a 14 % slope, would lean 9 deg."""
    m = P.mask(area) & (P.dem != NODATA)
    E, N = P.centres()
    zg = float(np.percentile(P.dem[m], 90))

    def G(e, n):
        return zg + 0.0 * np.asarray(e, float)
    G.plane = [float(E[m].mean()), float(N[m].mean()), 0.0, 0.0, zg]
    top = float(np.percentile(P.dsm[P.mask(area)], top_pct))
    s = float(structure_scale(top - zg, tower_scale))

    def y(e, n, z):
        return engine_y(zg, k) + s * (np.asarray(z, float) - zg) + 0.0 * np.asarray(e, float)
    zmin = float(P.dem[P.mask(area.buffer(3)) & (P.dem != NODATA)].min())
    return G, s, y, engine_y(zmin, k) - 2.0, top


def z_floor(y, ybot, corners, G, s, k):
    """A true height whose engine y is at or under ybot at every corner (walls start there)."""
    return min(float(G(e, n)) + (ybot - engine_y(float(G(e, n)), k)) / s for e, n in corners) - 0.3


def traced(P, zone, lo, hi, min_area, simplify=0.8):
    m = (P.dsm > lo) & (P.dsm < hi) & P.mask(zone)
    m = ndimage.binary_opening(m, iterations=1)
    return [p for p in P.polygons(m, simplify=simplify, min_area=min_area)]


def fit_roof(P, region, fn, x0):
    """Least-squares parameters of the roof function fn(params, e, n) against the 1 m surface
    over region (its cells 1 m in from the edges)."""
    from scipy.optimize import least_squares
    m = P.mask(region.buffer(-1.0))
    E, N = P.centres()
    e, n, z = E[m], N[m], P.dsm[m]
    r = least_squares(lambda p: fn(p, e, n) - z, x0, loss="soft_l1", f_scale=0.3)
    res = fn(r.x, e, n) - z
    return r.x, float(np.median(np.abs(res))), int(m.sum())


# ----------------------------------------------------- King Street Station ----
KSS_WAY, KSS_TOWER_WAY, KSS_NGS = "4725281", "442511850", "SY4467"
# The hip-roofed blocks' eave lines: the rectangles whose union best matches the 1 m surface
# above 20 m (IoU 0.97), east/north metres.
KSS_RECTS = [(550365.0, 5271856.0, 550392.5, 5271915.5), (550346.0, 5271856.0, 550392.5, 5271883.5)]
KSS_EAVE_IN, KSS_WALL_IN = 0.35, 1.0          # roof edge and wall line inside the surface's eave line
KSS_CORNICE = 1.1                              # cream cornice band under the eave
KSS_COURSE = (6.0, 6.5)                        # string course over the ground floor, m above the ground
TOWER_TIP = 80.74                              # the lidar's highest return, 0.2 m from SY4467
# Tower stages, true NAVD88 m: (bottom, top, half width), from the full-density returns
SHAFT = (47.6, 4.78)                           # top, half width
BELT = (47.6, 48.9, 5.10)
BALUSTRADE = (48.9, 49.9, 4.80)
ARCADE = (49.9, 54.8, 4.65)
CORNICE = (54.8, 56.0, 5.45)
PEDESTAL = (56.0, 57.6, 4.50)
CLOCK_STAGE = (57.6, 63.6, 3.80)
CLOCK = (60.6, 1.75)                           # dial centre height, radius (photos: ~0.46 of the stage width)
UPPER = (63.6, 64.3, 4.45)
ATTIC = (64.3, 65.7, 3.90)
RAIL = 1.05
PLINTH_TOP = 67.4                              # the pyramid's foot
PYRAMID = (67.4, 2.85, 77.6, 0.35)             # foot z, foot half width, top z, top half width (returns)
SHAFT_ARCADE = (17.0, 45.6, 2.25, 3.05)        # blind arcade: springing bottom, crown, arch width, spacing


def kss_body(b, k, tower_scale, tower_sq):
    osm = osm_outline(KSS_WAY)
    P = Patch(osm.buffer(25).bounds, pad=5)
    rects_dsm = KSS_RECTS
    roof_area = unary_union([box(*r) for r in rects_dsm])
    tower_cut = tower_sq.buffer(0.05, join_style=2)

    # Hip roof: one eave height and pitch for both blocks, fitted to the surface (tower masked out).
    def fn(p, e, n):
        h = np.full(np.shape(e), -np.inf)
        for r in rects_dsm:
            d = np.minimum.reduce([e - r[0], r[2] - e, n - r[1], r[3] - n])
            h = np.maximum(h, np.where(d >= 0, p[0] + p[1] * d, -np.inf))
        return h
    (ze, t), med, cells = fit_roof(P, roof_area.difference(tower_sq.buffer(3.0)), fn, [22.0, 0.47])
    rects = [(r[0] + KSS_EAVE_IN, r[1] + KSS_EAVE_IN, r[2] - KSS_EAVE_IN, r[3] - KSS_EAVE_IN) for r in rects_dsm]
    z_eave = ze + t * KSS_EAVE_IN
    wall_rects = [(r[0] + KSS_WALL_IN, r[1] + KSS_WALL_IN, r[2] - KSS_WALL_IN, r[3] - KSS_WALL_IN) for r in rects_dsm]
    body = unary_union([box(*r) for r in rects])
    wall_area = unary_union([box(*r) for r in wall_rects])

    # The Jackson Street wing (flat roof ~16 m) and the canopy along the west front (~11 m).
    zone = osm.buffer(1.0).difference(roof_area.buffer(0.3)).difference(tower_sq.buffer(0.6))
    wing = [p for p in traced(P, zone, 14.0, 18.5, 10.0) if p.area > 10]
    wing = [p.buffer(-0.3, join_style=2) for p in wing]
    # the surface loses the wing under the station's eave: carry it on to the station's wall
    band = roof_area.buffer(0.65, join_style=2).difference(wall_area)
    wing = [q for p in wing for q in polys(unary_union([p, p.buffer(1.8, join_style=2).intersection(band)]).buffer(0))]
    cz = box(550338.0, 5271843.0, 550366.0, 5271914.0).difference(roof_area.buffer(0.3)) \
        .difference(tower_sq.buffer(0.6)).difference(unary_union(wing).buffer(0.4) if wing else Polygon())
    canopy = [p.buffer(-0.25, join_style=2) for p in traced(P, cz, 9.8, 12.3, 15.0)]
    canopy = [q for p in canopy for q in polys(p) if q.area > 6]
    area = unary_union([body] + wing + canopy).difference(tower_sq)
    # the 1 m surface spreads the tower ~1.5 m: keep it out of the ground plane and the stretch
    G, s, y, ybot, top = mapping(P, area.difference(tower_sq.buffer(2.5, join_style=2)), k, tower_scale)
    zb = z_floor(y, ybot, [(c[0], c[1]) for c in np.asarray(area.envelope.exterior.coords)], G, s, k)
    g0 = float(G(*np.asarray(wall_area.centroid.coords[0])))

    fac, paint = [], []
    # walls: granite ground floor, brick with punched windows, cream cornice band under the eave
    bands = [(g0 + 1.6, KSS_GRANITE), (z_eave - KSS_CORNICE, KSS_BRICK), (z_eave, (*KSS_TRIM, 0))]
    outer = wall_area.exterior
    ring = np.asarray(outer.coords)[:-1]
    if not Polygon(ring).exterior.is_ccw:
        ring = ring[::-1]
    z_wall_top = z_eave
    for a, bb in zip(ring, np.roll(ring, -1, 0)):
        d = bb - a
        L = float(np.hypot(*d))
        fac += wall(a, bb, [(0, z_wall_top), (L, z_wall_top)], zb, bands, y, (d[1], -d[0]))
    # eave soffit between the wall line and the roof edge, and the fascia
    paint += flat_up(body.difference(wall_area), z_wall_top, y, KSS_TRIM, down=True)
    # string course over the ground floor: a cream band 0.15 m proud of the wall
    course = wall_area.buffer(0.15, join_style=2).difference(wall_area)
    paint += box_solid(course, g0 + KSS_COURSE[0], g0 + KSS_COURSE[1], y, KSS_TRIM, KSS_TRIM)
    # roof: exact hip faces under snow, the tower's square cut out; tile caps on hips and ridges
    faces = hip_faces(rects, z_eave, t)
    for g, p, kk in faces:
        paint += plane_faces(g.difference(tower_cut), p, y, SNOW)
    paint += ridge_caps([(g.difference(tower_cut), p, kk) for g, p, kk in faces], y, GREEN_TILE)
    # fascia: the roof edge's vertical face from the soffit up to the eave
    er = np.asarray(body.exterior.coords)[:-1]
    if not Polygon(er).exterior.is_ccw:
        er = er[::-1]
    for a, bb in zip(er, np.roll(er, -1, 0)):
        d = bb - a
        L = float(np.hypot(*d))
        paint += wall(a, bb, [(0, z_eave), (L, z_eave)], z_wall_top - 0.35, [(z_eave, GREEN_TILE)], y, (d[1], -d[0]))
    # Jackson Street wing: brick, flat snowy roof at the surface's median
    wing_z = []
    for p in wing:
        zr = float(np.median(P.dsm[P.mask(p.buffer(-0.5))]))
        wing_z.append(round(zr, 2))
        rr = np.asarray(p.exterior.coords)[:-1]
        if not Polygon(rr).exterior.is_ccw:
            rr = rr[::-1]
        for a, bb in zip(rr, np.roll(rr, -1, 0)):
            d = bb - a
            L = float(np.hypot(*d))
            fac += wall(a, bb, [(0, zr), (L, zr)], zb, [(g0 + 1.6, KSS_GRANITE), (zr - 0.6, KSS_BRICK), (zr, (*KSS_TRIM, 0))],
                        y, (d[1], -d[0]))
        paint += flat_up(p, zr, y, SNOW)
    # west canopy: a 0.4 m slab on posts
    canopy_z = []
    for p in canopy:
        zr = float(np.median(P.dsm[P.mask(p.buffer(-0.4))])) if P.mask(p.buffer(-0.4)).any() else float(np.median(P.dsm[P.mask(p)]))
        canopy_z.append(round(zr, 2))
        paint += box_solid(p, zr - 0.4, zr, y, CANOPY, SNOW)
        mrr = p.minimum_rotated_rectangle
        c4 = np.asarray(mrr.exterior.coords)[:4]
        long = max(((c4[i], c4[(i + 1) % 4]) for i in range(4)), key=lambda q: np.linalg.norm(q[1] - q[0]))
        u = (long[1] - long[0]) / np.linalg.norm(long[1] - long[0])
        cen = np.asarray(p.centroid.coords[0])
        Lc = np.linalg.norm(long[1] - long[0])
        outer_side = np.array([-u[1], u[0]])
        if Point(*(cen + outer_side * 2)).distance(body) < Point(*(cen - outer_side * 2)).distance(body):
            outer_side = -outer_side
        w_half = p.area / Lc / 2
        for tt in np.arange(-Lc / 2 + 1.5, Lc / 2 - 1.0, 6.0):
            q = cen + u * tt + outer_side * (w_half - 0.5)
            if p.contains(Point(*q)):
                paint += box_solid(Point(*q).buffer(0.13, cap_style=3), float(G(*q)) - 1.0, zr - 0.4, y, CANOPY, CANOPY,
                                   bottom=False)
    mf, mp = merge(fac), merge(paint)
    export_glb({"king_street_station_facade-col": mf, "king_street_station-col": mp}, ASSETS / "king_street_station.glb")
    ridge = ze + t * (rects_dsm[0][2] - rects_dsm[0][0]) / 2
    info = {
        "glb": "res://assets/king_street_station.glb", "lidar_check": True, "scale": s, "ground_plane": G.plane,
        "osm_way": KSS_WAY, "replaced_rows": 0, "faces": int(len(mf.faces) + len(mp.faces)),
        "note": "OSM way 4725281 (the station outline) is not in buildings.gpkg: 30_buildings drops outlines "
                "that contain a building:part; the tiles had no station body",
        "measured": {
            "ground_m": round(g0, 2), "eave_m": round(z_eave, 2), "ridge_m": round(ridge, 2),
            "roof_pitch_deg": round(math.degrees(math.atan(t)), 1), "roof_fit_median_abs_m": round(med, 2),
            "roof_fit_cells": cells, "eave_rectangles_en": [list(r) for r in rects_dsm],
            "blocks_m": [[round(r[2] - r[0], 1), round(r[3] - r[1], 1)] for r in rects_dsm],
            "jackson_wing_roof_m": wing_z, "west_canopy_m": canopy_z, "footprint_m2": round(wall_area.area),
        },
        "published": {"opened": "1906-05-10", "architects": "Reed and Stem", "roof": "green-glazed Ludowici clay tile",
                      "restored": "2008-2013"},
        "tree_drop": rings(unary_union([body] + wing + canopy + [tower_sq]), 1.0),
        "sources": SOURCES_KSS,
    }
    return info, (mf, mp)


def kss_tower(b, k, tower_scale):
    (fe, fn), mark = ngs_point(KSS_NGS)
    c = np.array([fe, fn])
    sq = lambda h: box(fe - h, fn - h, fe + h, fn + h)  # noqa: E731
    P = Patch(sq(12).bounds, pad=4)

    # Pyramid: straight from its foot to the finial's base (full-density returns, 1 m bands).
    z_foot, h_foot, z_top, h_top = PYRAMID

    def hw(key, z):
        return h_foot + (h_top - h_foot) * (z - z_foot) / (z_top - z_foot)
    foot = {kk: hw(kk, PLINTH_TOP) for kk in "ewns"}
    area = sq(CORNICE[2])
    G, s, y, ybot, top = mapping(P, area, k, tower_scale)
    zb = z_floor(y, ybot, [(fe - 6, fn - 6), (fe + 6, fn + 6), (fe - 6, fn + 6), (fe + 6, fn - 6)], G, s, k)
    parts = []

    def stage(h, z0, z1, rgb, inner=None, below=None, top_rgb=SNOW):
        out = rect_walls((fe - h, fn - h, fe + h, fn + h), z1, z0, [(z1, rgb)], y)
        if inner is not None and inner < h:
            out += flat_up(sq(h).difference(sq(inner)), z1, y, top_rgb)
        if below is not None and below < h:
            out += flat_up(sq(h).difference(sq(below)), z0, y, rgb, down=True)
        return out
    parts += stage(SHAFT[1], zb, SHAFT[0], TOWER_BRICK)
    parts += stage(BELT[2], *BELT[:2], KSS_TRIM, inner=BALUSTRADE[2], below=SHAFT[1])
    parts += stage(BALUSTRADE[2], *BALUSTRADE[:2], KSS_TRIM, inner=ARCADE[2])
    parts += stage(ARCADE[2], *ARCADE[:2], TOWER_BRICK)
    parts += stage(CORNICE[2], *CORNICE[:2], KSS_TRIM, inner=PEDESTAL[2], below=ARCADE[2])
    parts += stage(PEDESTAL[2], *PEDESTAL[:2], TOWER_BRICK, inner=CLOCK_STAGE[2])
    parts += stage(CLOCK_STAGE[2], *CLOCK_STAGE[:2], TOWER_BRICK)
    parts += stage(UPPER[2], *UPPER[:2], KSS_TRIM, inner=ATTIC[2], below=CLOCK_STAGE[2])
    parts += stage(ATTIC[2], *ATTIC[:2], TOWER_BRICK)
    # the walkway (snow) round the pyramid's plinth
    plinth = max(foot.values()) + 0.05
    parts += flat_up(sq(ATTIC[2]).difference(sq(plinth)), ATTIC[1], y, SNOW)
    parts += stage(plinth, ATTIC[1], PLINTH_TOP, GLASS_TILE, inner=0.0, top_rgb=GLASS_TILE)

    # corner piers of the clock stage
    for sx in (-1, 1):
        for sy in (-1, 1):
            q = (fe + sx * (CLOCK_STAGE[2] - 0.35), fn + sy * (CLOCK_STAGE[2] - 0.35))
            parts += box_solid(Point(*q).buffer(0.55, cap_style=3), CLOCK_STAGE[0], CLOCK_STAGE[1], y, TOWER_BRICK,
                               KSS_TRIM, bottom=False)

    # face details: blind arcade and slit windows on the shaft, the open arcade, the clocks
    def on_face(side, h, uv, rgb, off):
        """Polygon uv = [(along, z)] on the tower face `side` at half width h, `off` proud of it."""
        d = {"e": (1, 0), "n": (0, 1), "w": (-1, 0), "s": (0, -1)}[side]
        al = np.array([-d[1], d[0]])
        uv = np.asarray(uv, float)
        en = c + np.array(d) * (h + off) + np.outer(uv[:, 0], al)
        return poly3(np.column_stack([en, uv[:, 1]]), y, rgb, (d[0], d[1], 0.0))
    z0a, z1a, wa, sp = SHAFT_ARCADE
    for side in "enws":
        for i in (-1, 0, 1):
            uv = [(x + i * sp, v) for x, v in arch(wa, z0a, z1a, seg=8)]
            parts.append(on_face(side, SHAFT[1], uv, TOWER_BRICK_DARK, 0.03))
        for zz in np.arange(21.0, 44.0, 4.6):
            parts.append(on_face(side, SHAFT[1], [(-0.28, zz), (0.28, zz), (0.28, zz + 1.4), (-0.28, zz + 1.4)], OPENING, 0.05))
        for i in (-1, 0, 1):
            uv = [(x + i * 2.7, v) for x, v in arch(1.75, ARCADE[0] + 0.05, ARCADE[1] - 0.45, seg=8)]
            parts.append(on_face(side, ARCADE[2], uv, OPENING, 0.03))
        for i in (-1.5, -0.5, 0.5, 1.5):
            parts.append(on_face(side, ARCADE[2], [(i * 2.7 - 0.2, ARCADE[0]), (i * 2.7 + 0.2, ARCADE[0]),
                                                   (i * 2.7 + 0.2, ARCADE[0] + 3.2), (i * 2.7 - 0.2, ARCADE[0] + 3.2)],
                                 KSS_TRIM, 0.06))
        # the dials stay round in the engine: vertical offsets shrink by the stretch s
        zc, rc = CLOCK
        rnd = lambda pts: [(dx, zc + dz / s) for dx, dz in pts]  # noqa: E731
        ang = np.linspace(0, 2 * math.pi, 28, endpoint=False)
        circ = lambda r: rnd([(r * math.cos(a), r * math.sin(a)) for a in ang])  # noqa: E731
        parts.append(on_face(side, CLOCK_STAGE[2], circ(rc + 0.25), KSS_TRIM, 0.04))
        parts.append(on_face(side, CLOCK_STAGE[2], circ(rc), DIAL, 0.07))
        for hr in range(12):                       # hour marks (the Roman numerals at this scale)
            a = math.radians(90 - hr * 30)
            r0, r1, wq = rc - 0.42, rc - 0.12, 0.07
            ca, sa = math.cos(a), math.sin(a)
            parts.append(on_face(side, CLOCK_STAGE[2], rnd([(r0 * ca - wq * sa, r0 * sa + wq * ca),
                                                            (r1 * ca - wq * sa, r1 * sa + wq * ca),
                                                            (r1 * ca + wq * sa, r1 * sa - wq * ca),
                                                            (r0 * ca + wq * sa, r0 * sa - wq * ca)]), OPENING, 0.09))
        for a_deg, L, wq in ((150.0, 0.95, 0.09), (30.0, 1.35, 0.06)):      # hands at ten past ten
            a = math.radians(a_deg)
            ca, sa = math.cos(a), math.sin(a)
            parts.append(on_face(side, CLOCK_STAGE[2], rnd([(-wq * sa, wq * ca), (L * ca - wq * sa, L * sa + wq * ca),
                                                            (L * ca + wq * sa, L * sa - wq * ca), (wq * sa, -wq * ca)]),
                                 OPENING, 0.11))
    # iron railing round the walkway: top rail and posts
    rh = ATTIC[2] - 0.12
    parts += box_solid(sq(rh).difference(sq(rh - 0.07)), ATTIC[1] + RAIL - 0.07, ATTIC[1] + RAIL, y, IRON, IRON)
    for side in range(4):
        for tt in np.linspace(-rh, rh, 7):
            q = {0: (fe + rh - 0.035, fn + tt), 1: (fe + tt, fn + rh - 0.035), 2: (fe - rh + 0.035, fn + tt),
                 3: (fe + tt, fn - rh + 0.035)}[side]
            parts += box_solid(Point(*q).buffer(0.035, cap_style=3), ATTIC[1], ATTIC[1] + RAIL - 0.07, y, IRON, IRON,
                               bottom=False)
    # pyramid: four planes from the plinth to the finial, cream trim on the hips, a dormer per face
    def corner(z, sx, sy):
        return [fe + sx * hw("e" if sx > 0 else "w", z), fn + sy * hw("n" if sy > 0 else "s", z), z]
    sqc = ((1, -1), (1, 1), (-1, 1), (-1, -1))
    lo = [corner(PLINTH_TOP, *q) for q in sqc]
    hi = [corner(z_top, *q) for q in sqc]
    outs = [(1, 0), (0, 1), (-1, 0), (0, -1)]
    for i in range(4):
        j = (i + 1) % 4
        o = outs[i]
        parts.append(poly3([lo[i], lo[j], hi[j], hi[i]], y, GLASS_TILE, (o[0], o[1], 0.25)))
    parts.append(poly3(hi, y, GLASS_TILE, (0, 0, 1)))
    for i in range(4):                             # hip trim: a narrow cream strip on each hip
        a, bb = np.array(lo[i]), np.array(hi[i])
        dvec = np.array([np.sign(a[0] - fe), np.sign(a[1] - fn)])
        for o in ((dvec[0], 0), (0, dvec[1])):
            o = np.array(o, float)
            lat = np.array([-o[1], o[0]]) if np.dot([-o[1], o[0]], dvec) < 0 else -np.array([-o[1], o[0]])
            w = 0.22
            a2, b2 = a.copy(), bb.copy()
            a2[:2] += lat * w
            b2[:2] += lat * w
            Q = [a + [*(o * 0.04), 0], a2 + [*(o * 0.04), 0], b2 + [*(o * 0.04), 0], bb + [*(o * 0.04), 0]]
            parts.append(poly3(Q, y, KSS_TRIM, (o[0], o[1], 0.25)))
    for side, o in zip("enws", outs):
        h0 = hw(side, PLINTH_TOP)
        o = np.array(o, float)
        al = np.array([-o[1], o[0]])
        fz0, fz1, fz2, wd, dep = PLINTH_TOP, PLINTH_TOP + 1.45, PLINTH_TOP + 2.05, 0.7, 0.75
        f = [c + o * (h0 + dep) + al * a_ for a_ in (-wd, wd)]
        back = [c + o * (hw(side, fz1) - 0.05) + al * a_ for a_ in (-wd, wd)]
        backr = c + o * (hw(side, fz2) - 0.05)
        front = [(*f[0], fz0), (*f[1], fz0), (*f[1], fz1), (*(c + o * (h0 + dep)), fz2), (*f[0], fz1)]
        parts.append(poly3(front, y, KSS_TRIM, (o[0], o[1], 0)))
        parts.append(on_face(side, h0 + dep, [(-0.32, fz0 + 0.2), (0.32, fz0 + 0.2), (0.32, fz1 - 0.15), (-0.32, fz1 - 0.15)],
                             OPENING, 0.03))
        for sgn in (-1, 1):
            fi = f[0] if sgn < 0 else f[1]
            bi = back[0] if sgn < 0 else back[1]
            parts.append(poly3([(*fi, fz0), (*fi, fz1), (*bi, fz1), (*(c + o * (h0 - 0.05) + al * sgn * wd), fz0)], y,
                               KSS_TRIM, (al[0] * sgn, al[1] * sgn, 0)))
            ridge_f, ridge_b = (*(c + o * (h0 + dep)), fz2), (*backr, fz2)
            parts.append(poly3([(*fi, fz1), (*bi, fz1), ridge_b, ridge_f], y, GLASS_TILE, (al[0] * sgn, al[1] * sgn, 1.0)))
    # finial: a cream ball and spike, the tip on SY4467 at the lidar's highest return
    zt = TOWER_TIP
    prof = [(z_top, h_top), (z_top + 0.5, 0.22), (z_top + 1.0, 0.15)] + \
        [(zt - 1.45 + 0.38 * math.cos(a), 0.38 * math.sin(a) + 0.02) for a in np.linspace(math.pi - 0.3, 0.35, 7)] + \
        [(zt - 0.75, 0.09), (zt - 0.4, 0.06)]
    V, F = lathe(fe, fn, [(y(fe, fn, zz), rr) for zz, rr in prof], apex=y(fe, fn, zt), seg=10)
    parts.append((V, F, np.tile(KSS_TRIM, (len(V), 1))))
    m = merge(parts)
    export_glb({"king_street_station_tower-col": m}, ASSETS / "king_street_station_tower.glb")
    apex_v = m.vertices[np.argmax(m.vertices[:, 1])]
    info = {
        "glb": "res://assets/king_street_station_tower.glb", "lidar_check": True, "scale": s, "ground_plane": G.plane,
        "osm_way": KSS_TOWER_WAY, "replaced_rows": int((b.osm_way_id == KSS_TOWER_WAY).sum()), "faces": int(len(m.faces)),
        "ngs": {"pid": KSS_NGS, "name": mark["name"], "en": [round(fe, 3), round(fn, 3)],
                "model_apex_en": [round(float(apex_v[0]) + ORIGIN_E, 3), round(ORIGIN_N - float(apex_v[2]), 3)]},
        "measured": {
            "ground_m": round(float(G(fe, fn)), 2), "tip_m": TOWER_TIP, "tip_above_ground_m": round(TOWER_TIP - float(G(fe, fn)), 1),
            "shaft_m": round(2 * SHAFT[1], 2), "belt_course_m": list(BELT), "arcade_m": list(ARCADE),
            "main_cornice_m": list(CORNICE), "clock_stage_m": list(CLOCK_STAGE), "clock_dial_diameter_m": 2 * CLOCK[1],
            "upper_cornice_m": list(UPPER), "walkway_m": ATTIC[1],
            "pyramid_foot_half_widths_m": {kk: round(v, 2) for kk, v in foot.items()},
            "pyramid_top_m": z_top,
            "pyramid_pitch_deg": round(math.degrees(math.atan((z_top - z_foot) / (h_foot - h_top))), 1),
        },
        "ray_check_note": "the ledges (~1 m) are below the 1 m surface's resolution, which spreads every level by "
                          "~1 m; against the full-density returns (highest return within 0.3 m) the 4000 rays give "
                          "median |dz| 0.09 m, 88.8 % within 2 m",
        "published": {"height_ft": 242, "height_m": 74, "model": "Campanile di San Marco, Venice", "clock_faces": 4,
                      "clockmaker": "E. Howard & Co., Boston"},
        "sources": SOURCES_KSS,
    }
    return info, m


# ---------------------------------------------------------- Union Station ----
UNION_WAY = "45569666"
# Parts read off the 1 m surface (east/north metres of the eave lines): hip-roofed side wings, the
# gabled hall, the head block on Jackson Street (flat shoulders, a gable over its middle with the
# pediment on the north), two raised strips between hall and wings, the flat annex and its
# taller south bar on the track side.
U_WINGS = [(550452.3, 5271884.3, 550464.0, 5271943.6), (550487.0, 5271884.3, 550498.6, 5271943.6)]
U_HALL = (550464.0, 5271884.3, 550487.0, 5271931.3)
U_HEAD = (550461.0, 5271931.3, 550489.4, 5271944.4)
U_HEAD_GABLE = (550466.0, 550485.0)
U_STRIPS = [(550461.3, 5271914.6, 550466.0, 5271931.3), (550485.4, 5271914.6, 550489.4, 5271931.3)]
U_ANNEX = (550452.6, 5271867.4, 550496.6, 5271884.3)
U_ANNEX_BAR = (550452.8, 5271867.4, 550490.6, 5271872.6)
U_SKYLIGHT = (550471.6, 550474.6, 5271887.0, 5271930.5)      # no returns: the glazed strip on the hall's west slope
U_WINDOW = (550475.5, 22.6, 5.4)                             # the semicircular window: centre east, springing z, radius
U_CLOCK = (550475.5, 31.4, 1.25)
U_BALUSTRADE = (27.7, 28.7, 0.35)
U_MARQUEE = (550466.5, 550484.5, 3.6, 2.6, 0.45)             # x0, x1, height above the street, depth, thickness


def union_station(b, k, tower_scale):
    rows = (b.osm_way_id == UNION_WAY).to_numpy()
    osm = unary_union(list(b.geometry[rows]))
    P = Patch(osm.buffer(20).bounds, pad=5)
    parts_area = unary_union([box(*r) for r in U_WINGS + [U_HALL, U_HEAD, U_ANNEX]])
    G, s, y, ybot, top = level_mapping(P, parts_area, k, tower_scale)
    zb = z_floor(y, ybot, [tuple(c) for c in np.asarray(parts_area.envelope.exterior.coords)[:4]], G, s, k)
    fac, paint = [], []
    fit = {}

    def hip_fn(r):
        def f(p, e, n):
            d = np.minimum.reduce([e - r[0], r[2] - e, n - r[1], r[3] - n])
            return p[0] + p[1] * d
        return f

    def gable_fn(x0, x1):
        def f(p, e, n):
            return p[0] + p[1] * np.minimum(e - x0, x1 - e)
        return f

    def granite(e, n):                              # granite base: 1.5 m over the bare earth at the wall
        return float(P.sample(P.dem, e, n)) + 1.5

    # side wings: hip roofs
    for i, r in enumerate(U_WINGS):
        (ze, t), med, cells = fit_roof(P, box(*r), hip_fn(r), [28.6, 0.3])
        fit[f"wing_{'we'[i]}"] = {"eave_m": round(ze, 2), "pitch_deg": round(math.degrees(math.atan(t)), 1),
                                  "ridge_m": round(ze + t * (r[2] - r[0]) / 2, 2), "median_abs_m": round(med, 2)}
        for g, p, kk in hip_faces([r], ze, t):
            paint += plane_faces(g, p, y, SNOW)
        fac += rect_walls(r, ze, zb, [(granite, UNION_GRANITE), (ze - 1.3, UNION_BRICK), (ze, UNION_TRIM_F)], y,
                          skip=("E",) if i == 0 else ("W",))
    # hall: a gable along its length; south gable end over the annex
    x0, y0, x1, y1 = U_HALL
    (ze, t), med, cells = fit_roof(P, box(*U_HALL).difference(box(*U_SKYLIGHT[:1], U_SKYLIGHT[2], U_SKYLIGHT[1],
                                                                   U_SKYLIGHT[3]).buffer(1.0)),
                                   gable_fn(x0, x1), [29.3, 0.4])
    zr = ze + t * (x1 - x0) / 2
    xr = (x0 + x1) / 2
    fit["hall"] = {"eave_m": round(ze, 2), "ridge_m": round(zr, 2), "pitch_deg": round(math.degrees(math.atan(t)), 1),
                   "median_abs_m": round(med, 2), "ridge_e": round(xr, 2)}
    west, east = box(x0, y0, xr, y1), box(xr, y0, x1, y1)
    sky = box(U_SKYLIGHT[0], U_SKYLIGHT[2], U_SKYLIGHT[1], U_SKYLIGHT[3])
    paint += plane_faces(west.difference(sky), (t, 0.0, ze - t * x0), y, SNOW)
    paint += plane_faces(west.intersection(sky), (t, 0.0, ze - t * x0 + 0.03), y, SKYLIGHT)
    paint += plane_faces(east, (-t, 0.0, ze + t * x1), y, SNOW)
    annex_z = float(np.median(P.dsm[P.mask(box(*U_ANNEX).difference(box(*U_ANNEX_BAR)).buffer(-1.0))]))
    bar_z = float(np.median(P.dsm[P.mask(box(*U_ANNEX_BAR).buffer(-0.8))]))
    hall_bands = [(ze - 1.3, UNION_BRICK_BLANK), (ze, UNION_TRIM_F), (99, UNION_BRICK_BLANK)]   # the gable holds the window

    def hall_prof(side, L):
        if side in ("S", "N"):
            return [(0, ze), (L / 2, zr), (L, ze)]
        return None
    fac += rect_walls(U_HALL, ze, zb, hall_bands, y, prof=hall_prof, skip=("N",))
    # head block: flat shoulders, a gable over the middle, the pediment on Jackson Street
    hx0, hy0, hx1, hy1 = U_HEAD
    gx0, gx1 = U_HEAD_GABLE
    (hze, ht), hmed, _ = fit_roof(P, box(gx0, hy0, gx1, hy1), gable_fn(gx0, gx1), [33.4, 0.36])
    shoulder = float(np.median(P.dsm[P.mask(box(hx0, hy0, gx0, hy1).union(box(gx1, hy0, hx1, hy1)).buffer(-0.6))]))
    hzr = hze + ht * (gx1 - gx0) / 2
    hxr = (gx0 + gx1) / 2
    fit["head"] = {"shoulders_m": round(shoulder, 2), "gable_eave_m": round(hze, 2), "pediment_apex_m": round(hzr, 2),
                   "pitch_deg": round(math.degrees(math.atan(ht)), 1), "median_abs_m": round(hmed, 2)}
    base_top = max(shoulder, hze)
    paint += flat_up(box(hx0, hy0, gx0, hy1).union(box(gx1, hy0, hx1, hy1)), base_top, y, SNOW)
    paint += plane_faces(box(gx0, hy0, hxr, hy1), (ht, 0.0, base_top - ht * gx0), y, SNOW)
    paint += plane_faces(box(hxr, hy0, gx1, hy1), (-ht, 0.0, base_top + ht * gx1), y, SNOW)
    hzr = base_top + ht * (gx1 - gx0) / 2
    g_n = float(P.sample(P.dem, hxr, hy1 + 2.0))

    def head_prof(side, L):
        if side in ("N", "S"):
            a, c_ = (gx0 - hx0, gx1 - hx0) if side == "S" else (hx1 - gx1, hx1 - gx0)
            return [(0, base_top), (a, base_top), ((a + c_) / 2, hzr), (c_, base_top), (L, base_top)]
        return None
    fac += rect_walls(U_HEAD, base_top, zb, [(granite, UNION_GRANITE), (base_top - 1.4, UNION_BRICK),
                                              (base_top, UNION_TRIM_F), (99, UNION_BRICK_BLANK)], y, prof=head_prof)
    # pediment: cream raking cornices and the horizontal cornice across the gable's foot
    for sgn in (-1, 1):
        xa, xb = (gx0, hxr) if sgn < 0 else (hxr, gx1)
        za, zz = (base_top, hzr) if sgn < 0 else (hzr, base_top)
        Q = [(xa, hy1 + 0.02, za + 0.05), (xb, hy1 + 0.02, zz + 0.05), (xb, hy1 + 0.02, zz - 0.55), (xa, hy1 + 0.02, za - 0.55)]
        paint.append(poly3(Q, y, UNION_TRIM, (0, 1, 0)))
    paint += box_solid(box(gx0 - 0.4, hy1, gx1 + 0.4, hy1 + 0.45), base_top - 1.4, base_top - 0.9, y, UNION_TRIM, SNOW)
    # clock under the pediment, balustrade across the head block, the entrance marquee
    cxe, czc, crr = U_CLOCK
    ang = np.linspace(0, 2 * math.pi, 24, endpoint=False)
    for rr, off, col in ((crr + 0.22, 0.05, UNION_TRIM), (crr, 0.08, DIAL)):      # round in the engine (z / s)
        paint.append(poly3([(cxe + rr * math.cos(a), hy1 + off, czc + rr * math.sin(a) / s) for a in ang], y, col, (0, 1, 0)))
    for a_deg, L, wq in ((150.0, 0.65, 0.07), (30.0, 0.95, 0.05)):
        a = math.radians(a_deg)
        ca, sa = math.cos(a), math.sin(a)
        Q = [(cxe - wq * sa, wq * ca), (cxe + L * ca - wq * sa, L * sa + wq * ca),
             (cxe + L * ca + wq * sa, L * sa - wq * ca), (cxe + wq * sa, -wq * ca)]
        paint.append(poly3([(e_, hy1 + 0.11, czc + z_ / s) for e_, z_ in Q], y, OPENING, (0, 1, 0)))
    bz0, bz1, bp = U_BALUSTRADE
    paint += box_solid(box(hx0 - 0.1, hy1, hx1 + 0.1, hy1 + bp), bz0, bz1, y, UNION_TRIM, SNOW)
    mx0, mx1, mh, mdep, mth = U_MARQUEE
    zm = g_n + mh
    paint += box_solid(box(mx0, hy1, mx1, hy1 + mdep), zm, zm + mth, y, MARQUEE, SNOW)
    # raised strips between hall and wings
    strips_z = []
    for r in U_STRIPS:
        zs = float(np.median(P.dsm[P.mask(box(*r).buffer(-0.7))]))
        strips_z.append(round(zs, 2))
        paint += flat_up(box(*r), zs, y, SNOW)
        fac += rect_walls(r, zs, zb + 5.0, [(zs - 0.8, UNION_BRICK_BLANK), (zs, UNION_TRIM_F)], y)
    # annex and its south bar: flat roofs with snow
    fac += rect_walls(U_ANNEX, annex_z, zb, [(granite, UNION_GRANITE),
                                             (annex_z - 1.0, UNION_BRICK), (annex_z, UNION_TRIM_F)], y, skip=("N",))
    paint += flat_up(box(*U_ANNEX).difference(box(*U_ANNEX_BAR)), annex_z, y, SNOW)
    fac += rect_walls(U_ANNEX_BAR, bar_z, annex_z, [(bar_z - 0.9, UNION_BRICK_BLANK), (bar_z, UNION_TRIM_F)], y)
    paint += flat_up(box(*U_ANNEX_BAR), bar_z, y, SNOW)
    # the great semicircular window in the hall's south gable, facing the tracks
    we, wz, wr = U_WINDOW
    wy = y0 - 0.05
    arc = np.linspace(0, math.pi, 25)          # a true semicircle in the engine: vertical offsets / s
    frame_ = [(we + (wr + 0.55) * math.cos(a), wy, wz + (wr + 0.55) * math.sin(a) / s) for a in arc]
    paint.append(poly3([(we + wr + 0.55, wy, wz - 0.5), *frame_, (we - wr - 0.55, wy, wz - 0.5)], y, UNION_TRIM, (0, -1, 0)))
    glass = [(we + wr * math.cos(a), wy - 0.04, wz + wr * math.sin(a) / s) for a in arc]
    paint.append(poly3([(we + wr, wy - 0.04, wz - 0.2), *glass, (we - wr, wy - 0.04, wz - 0.2)], y, SKYLIGHT, (0, -1, 0)))
    for a in np.linspace(0, math.pi, 7)[1:-1]:          # radiating mullions
        ca, sa = math.cos(a), math.sin(a)
        r0, r1, wq = 1.2, wr - 0.05, 0.09
        Q = [(we + r0 * ca - wq * sa, r0 * sa + wq * ca), (we + r1 * ca - wq * sa, r1 * sa + wq * ca),
             (we + r1 * ca + wq * sa, r1 * sa - wq * ca), (we + r0 * ca + wq * sa, r0 * sa - wq * ca)]
        paint.append(poly3([(e_, wy - 0.08, wz + z_ / s) for e_, z_ in Q], y, UNION_TRIM, (0, -1, 0)))
    for rr in (1.2, 3.3):                                # concentric glazing bars
        band = [(we + (rr + 0.08) * math.cos(a), wy - 0.08, wz + (rr + 0.08) * math.sin(a) / s) for a in arc] + \
               [(we + (rr - 0.08) * math.cos(a), wy - 0.08, wz + (rr - 0.08) * math.sin(a) / s) for a in arc[::-1]]
        paint.append(poly3(band, y, UNION_TRIM, (0, -1, 0)))
    paint.append(poly3([(we - wr - 0.5, wy - 0.1, wz - 0.5), (we + wr + 0.5, wy - 0.1, wz - 0.5),
                        (we + wr + 0.5, wy - 0.1, wz + 0.05), (we - wr - 0.5, wy - 0.1, wz + 0.05)], y, UNION_TRIM, (0, -1, 0)))
    mf, mp = merge(fac), merge(paint)
    export_glb({"union_station_facade-col": mf, "union_station-col": mp}, ASSETS / "union_station.glb")
    ground = float(b.base[rows].min())
    info = {
        "glb": "res://assets/union_station.glb", "lidar_check": True, "scale": s, "ground_plane": G.plane,
        "osm_way": UNION_WAY, "replaced_rows": int(rows.sum()), "faces": int(len(mf.faces) + len(mp.faces)),
        "measured": {
            "lowest_ground_m": round(ground, 2), "jackson_st_ground_m": round(g_n, 2), "roofs": fit,
            "annex_roof_m": round(annex_z, 2), "annex_south_bar_m": round(bar_z, 2), "raised_strips_m": strips_z,
            "hall_outer_m": [round(U_HALL[2] - U_HALL[0], 1), round(U_HALL[3] - U_HALL[1], 1)],
            "building_m": [round(U_WINGS[1][2] - U_WINGS[0][0], 1), round(U_HEAD[3] - U_ANNEX[1], 1)],
            "skylight_en": list(U_SKYLIGHT), "semicircular_window": {"centre_e": we, "springing_m": wz, "radius_m": wr},
            "head_top_above_jackson_st_m": round(hzr - g_n, 1),
        },
        "published": {"opened": "1911-05-20", "architect": "Daniel J. Patterson", "style": "Beaux-Arts",
                      "hall_ft": [60, 160], "vault_height_ft": 55},
        "tree_drop": rings(parts_area, 0.5),
        "sources": SOURCES_UNION,
    }
    return rows, info, (mf, mp)


SOURCES_KSS = [
    "King County 2021 lidar: 1 m DSM/DEM (data/out/dsm_1m.tif, dem_1m.tif) and full-density returns (USGS EPT "
    "WA_KingCo_1_2021), public domain: outline, roof planes, tower stages (half widths and heights), pyramid",
    "NGS intersection station SY4467 'KING STREET STATION TOWER', NAD 83(1991), data/raw/ngs/marks.json: the "
    "finial's axis; the lidar's highest return (80.74 m NAVD88) lies 0.2 m from it",
    "OSM way 4725281 'King Street Station' (outline, start_date 1906, brick) and building:part 442511850 (the "
    "tower: height 64, 11 levels, slate roof, four analog clock faces), ODbL",
    "Wikipedia, 'King Street Station' (CC BY-SA 4.0): 242 ft (74 m) clock tower modelled on the Campanile di San "
    "Marco, four E. Howard & Co. clock faces, red brick with terra cotta and cast stone, granite-clad first floor, "
    "L-shaped plan with the tower at the west entrance, green-glazed Ludowici clay tile roof, the tower's glass "
    "Ludowici tile turned purple, Reed and Stem, opened 10 May 1906, restored 2008-2013 "
    "https://en.wikipedia.org/wiki/King_Street_Station",
    "HistoryLink essay 1697, 'Railroad Stations in Seattle': campanile with its clock, 'Railroad Italianate', "
    "extended projecting awning https://www.historylink.org/file/1697",
    "Photo: Joe Mabel, 'Seattle - King Street Station tower 01' (2007) and 'tower 2009', CC BY-SA 3.0 "
    "https://commons.wikimedia.org/wiki/File:Seattle_-_King_Street_Station_tower_01.jpg "
    "https://commons.wikimedia.org/wiki/File:Seattle_-_King_Street_Station_tower_2009.jpg (stages, arcade, clock, "
    "railing, pyramid, dormers, finial)",
    "Photo: Joe Mabel, 'Seattle - King Street Station 07B' (2007), CC BY-SA 3.0 "
    "https://commons.wikimedia.org/wiki/File:Seattle_-_King_Street_Station_07B.jpg (hip roof, cream trim)",
    "Photo: Loco Steve, 'KING STREET STATION SEATTLE WA - panoramio' (2012), CC BY 3.0 "
    "https://commons.wikimedia.org/wiki/File:KING_STREET_STATION_SEATTLE_WA_-_panoramio.jpg (green tile roof, tower)",
    "Photo: Asahel Curtis, 'King Street Station and Union Station, ca 1913', public domain "
    "https://commons.wikimedia.org/wiki/File:King_Street_Station_and_Union_Station,_ca_1913_(SEATTLE_3166).jpg",
]
SOURCES_UNION = [
    "King County 2021 lidar: 1 m DSM/DEM and full-density returns (USGS EPT WA_KingCo_1_2021), public domain: "
    "parts, eave lines, roof planes, the unreturned glazed strip on the hall roof",
    "OSM way 45569666 'Union Station' (start_date 1911, 3 levels), ODbL",
    "Wikipedia, 'Union Station (Seattle)' (CC BY-SA 4.0): Daniel J. Patterson, Beaux-Arts, built 1910-11, opened "
    "20 May 1911 as the Oregon and Washington Station, Sound Transit headquarters since 1999 "
    "https://en.wikipedia.org/wiki/Union_Station_(Seattle)",
    "HistoryLink essay 1697: a central barrel-vaulted waiting space lit by a semicircular window facing trackside, "
    "the vaulted ceiling suspended by trusses https://www.historylink.org/file/1697",
    "NRHP nomination 74001960 (as summarised in a web search; the scan has no text layer): the vaulted hall "
    "about 60 ft across and 160 ft long with the lobby on the north https://npgallery.nps.gov/AssetDetail/NRIS/74001960",
    "American-Rails, 'Seattle Union Station': the grand hall's vault 55 ft above the floor "
    "https://www.american-rails.com/unst.html",
    "Photo: Steve Morgan, 'Seattle Union Station in 2016', CC BY-SA 4.0 "
    "https://commons.wikimedia.org/wiki/File:Seattle_Union_Station_in_2016.jpg (north front: pediment, clock, "
    "balustrade, cornices, green marquee, brick over granite)",
    "Photo: Joe Mabel, 'Seattle - Union Station interior pano 01' (2009), CC BY-SA 3.0 "
    "https://commons.wikimedia.org/wiki/File:Seattle_-_Union_Station_interior_pano_01.jpg (vault, skylights, the "
    "semicircular window and its mullions)",
    "Postcard, 'Union Station railroad depot exterior, ca 1911', public domain "
    "https://commons.wikimedia.org/wiki/File:Union_Station_railroad_depot_exterior,_ca_1911_(SEATTLE_3161).jpg",
]


def build(b, k, tower_scale):
    """King Street Station (body and tower) and Union Station. Returns (drop, info, paths)."""
    drop = np.zeros(len(b), bool)
    tower_info, _ = kss_tower(b, k, tower_scale)
    (fe, fn), _ = ngs_point(KSS_NGS)
    tower_sq = box(fe - SHAFT[1], fn - SHAFT[1], fe + SHAFT[1], fn + SHAFT[1])
    body_info, _ = kss_body(b, k, tower_scale, tower_sq)
    drop |= (b.osm_way_id == KSS_TOWER_WAY).to_numpy()
    rows, union_info, _ = union_station(b, k, tower_scale)
    drop |= rows
    info = {"king_street_station": body_info, "king_street_station_tower": tower_info, "union_station": union_info}
    return drop, info, [v["glb"] for v in info.values()]
