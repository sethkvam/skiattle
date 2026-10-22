"""The Aurora Bridge (George Washington Memorial Bridge, 1932) and the Fremont Troll (1990).

Aurora Bridge. SR 99 over the Lake Washington Ship Canal, Queen Anne to Fremont: a steel deck
cantilever (two 325 ft cantilever arms and a 150 ft Warren suspended span = the 800 ft main span),
anchor arms of 350 ft (north) and 300 ft (south), Warren deck truss spans of 200 ft (north) and 225 ft
(south), three 75 ft Warren deck trusses on steel bents at the south end, and reinforced concrete
girder approaches (12 spans north, 3 south) on two-column bents with arched caps. Panels are 25 ft,
the two trusses 40 ft apart; the deck is 70 ft wide (57 ft roadway, two sidewalks, the 2011 suicide
prevention fence) (NRHP nomination; Wikipedia; HistoryLink). Where each span sits along the deck:
the steel unit's two end joints are visible in the NAIP image (204.5 m and 776.0 m from the north
end; 1875 ft apart, as the span list says), the 75 ft spans end at the third joint (846.5 m), and
which anchor arm / Warren span is the longer one comes from a side photograph whose perspective is
fitted to the deck lamps (lidar positions). Truss depth (deck to bottom chord): 34 m over the main
piers, 9.5 m at the crown, 11 m at the anchor piers and on the Warren spans, measured from photos
against the lidar deck height.

Heights: the deck surface is a plane fitted to the 2021 lidar deck (G, the model's ground plane),
at Godot y = engine_y(G); everything on the bridge keeps its true size relative to the deck
(structure scale 1), so the truss is true depth and the piers and bents, which reach down to the
exaggerated ground and water, are taller than the real ones. The model is lidar-checked with
"scale" 1 and that plane.

Fremont Troll. 18 ft (5.5 m) ferro-cement troll under the bridge's north end at N 36th St, the left
eye a VW hubcap, the left hand on a real VW Beetle. Sculpted from photographs as a signed distance
field (smooth unions of ellipsoids and tapered capsules), polygonised with marching cubes and
decimated; it stands on the engine ground (its hands and the car follow the ground).
"""
import math

import geopandas as gpd
import numpy as np
import open3d as o3d
import rasterio
import shapely
from scipy import ndimage
from shapely.geometry import LineString, Polygon, box
from shapely.geometry.polygon import orient
from skimage import measure

from config import CRS, ENGINE_SPACING, OUT, ROOT, WORK, XMIN, YMAX, engine_y
from lidarkit import NODATA, SNOW
from meshkit import beam, export_glb, gx, gz, merge, triangulate

ASSETS = ROOT / "game" / "assets"
FT = 0.3048
CENTRELINE_WAY = "378090317"       # Aurora Avenue North on the bridge
OUTLINE_WAY = "370645739"          # man_made=bridge outline "Aurora Bridge"
TROLL_NODE = "2485251324"
CANAL_M = 5.63                     # Lake Washington Ship Canal surface, NAVD88 (data/out/water_levels.json)

STEEL = (150, 155, 153)            # "Bulkhead Machinery Gray" (WSDOT 2016-19 repaint)
CONCRETE = (172, 169, 161)
CONCRETE_PAINT = (192, 190, 184)   # the lighter painted band at the foot of the columns
FASCIA = (178, 176, 170)
BARRIER = (196, 194, 188)
ALUMINIUM = (200, 204, 208)
SOFFIT = (128, 128, 124)
FENCE = (118, 123, 126)
LAMP = (112, 116, 120)
TROLL_GREY = (146, 146, 141)
TROLL_DARK = (74, 74, 72)
TROLL_GRIME = (124, 119, 110)
HUBCAP = (206, 209, 213)
VW_PAINT = (128, 139, 155)
VW_GLASS = (78, 86, 96)
VW_TYRE = (44, 44, 46)
VW_CHROME = (186, 188, 190)
DIRT = (126, 117, 104)

HALF_W = 70 * FT / 2               # deck edge
ROAD_W = 57 * FT / 2               # barrier line
TRUSS_W = 40 * FT / 2              # truss lines
PANEL = 25 * FT
PARAPET_H = 1.1                    # the outer concrete railing the 2011 fence stands on

# Along the deck: metres from the north end of OSM way 378090317.
T_STEEL_N = 204.5                  # NAIP joint: north end of the steel unit
T_AN = T_STEEL_N + 200 * FT        # north anchor pier
T_MN = T_AN + 350 * FT             # north main pier
T_HN = T_MN + 325 * FT             # hinges of the suspended span
T_HS = T_HN + 150 * FT
T_MS = T_HS + 325 * FT             # south main pier
T_AS = T_MS + 300 * FT             # south anchor pier
T_WS = T_AS + 225 * FT             # south end of the 225 ft span (NAIP joint at 776.0)
T_75 = [T_WS + 75 * FT * i for i in (1, 2, 3)]
D_MAIN, D_CROWN, D_END, D_SHORT = 34.0, 9.5, 11.0, 5.0
N_VIADUCT = 12

# Lamp standards: DSM peaks 10.6 m above the deck, west (W) and east (E) edges.
LAMPS_W = [53, 119.5, 177.5, 228, 272.5, 318.5, 379.5, 439.5, 500.5, 561.5, 622.5, 683.5, 744.5, 799.5]
LAMPS_E = [19, 89, 145, 203, 249, 295, 350, 409, 470, 531, 592, 653, 714.5]
LAMP_H = 10.6

# Troll: body frame x = its left (east), y up, z forward (south); origin on the ground under the face.
TROLL_T, TROLL_W, TROLL_BEARING = 12.0, 1.0, 180.0


# ----------------------------------------------------------------- geometry ----

def signed_volume(V, F):
    a, b, c = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]
    return float(np.einsum("ij,ij->i", a, np.cross(b, c)).sum() / 6.0)


class Mesh:
    """Closed solids with flat per-face colours. add() winds each solid outward (positive signed
    volume, counter-clockwise from outside) and paints up-facing faces snow where `snow` allows."""

    def __init__(self):
        self.parts, self.solids = [], []

    def add(self, V, F, rgb, snow=False, face_rgb=None):
        V, F = np.asarray(V, float), np.asarray(F, int).copy()
        if signed_volume(V, F) < 0:
            F = F[:, ::-1]
        P = V[F]
        nrm = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0])
        nrm /= np.linalg.norm(nrm, axis=1, keepdims=True) + 1e-12
        col = np.tile(np.asarray(rgb, float), (len(F), 1)) if face_rgb is None else np.asarray(face_rgb, float)
        if snow is True:
            col[nrm[:, 1] > 0.6] = SNOW
        elif callable(snow):
            col[(nrm[:, 1] > 0.6) & snow(P.mean(1))] = SNOW
        self.solids.append((V, F))
        self.parts.append((P.reshape(-1, 3), np.arange(3 * len(F)).reshape(-1, 3), np.repeat(col, 3, axis=0)))

    def box(self, p0, p1, w, d, rgb, snow=False):
        V, F = beam(p0, p1, w, d)
        self.add(V, F, rgb, snow)

    def triangles(self):
        return sum(len(f) for _, f in self.solids)

    def trimesh(self):
        return merge(self.parts)


def ccw(T):
    """Earcut triangles (m, 3, 2) turned counter-clockwise."""
    T = np.array(T, float)
    a, b = T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]
    cw = a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0] < 0
    T[cw] = T[cw][:, ::-1]
    return T


def extrude(profile, c0, c1, f):
    """Closed solid: a 2D profile (a, b) swept straight from c0 to c1; f(a, b, c) -> Godot (x, y, z)."""
    profile = orient(profile, sign=1.0)
    T = ccw(triangulate(profile))
    V, F = [], []

    def put(pts):
        V.extend(pts)
        return list(range(len(V) - len(pts), len(V)))

    for tri in T:
        i = put([f(a, b, c1) for a, b in tri])
        F.append(i)
        i = put([f(a, b, c0) for a, b in tri])
        F.append(i[::-1])
    for ring in [profile.exterior] + list(profile.interiors):
        r = np.asarray(ring.coords)
        for (a0, b0), (a1, b1) in zip(r[:-1], r[1:]):
            i = put([f(a0, b0, c0), f(a1, b1, c0), f(a1, b1, c1), f(a0, b0, c1)])
            F += [[i[0], i[1], i[2]], [i[0], i[2], i[3]]]
    return np.array(V, float), np.array(F)


def portal(a0, a1, y0, y1, ow, oh, yo=None, seg=10):
    """Pier face a0..a1 wide from y0 to y1 with a round-arched opening ow wide reaching oh above yo."""
    outer = box(a0, y0, a1, y1)
    yo = y0 if yo is None else yo
    if ow <= 0 or oh <= ow / 2 + 0.5 or yo + oh >= y1 - 1.0:
        return outer
    c, r = (a0 + a1) / 2, ow / 2
    arc = [(c + r * math.cos(t), yo + oh - r + r * math.sin(t)) for t in np.linspace(0, math.pi, seg)]
    hole = Polygon([(c + r, y0 - 1.0), *arc, (c - r, y0 - 1.0)])
    if yo > y0:
        hole = Polygon([(c + r, yo), *arc, (c - r, yo)])
    out = outer.difference(hole)
    return max(getattr(out, "geoms", [out]), key=lambda g: g.area) if out.geom_type != "Polygon" else out


# -------------------------------------------------------------------- frame ----

class Frame:
    """The bridge's own frame: t along the (smoothed) OSM centreline from the north end, w across
    (east positive), h above the deck surface. The deck surface is the plane G fitted to the lidar
    deck; Godot y = engine_y(G(e, n)) + h."""

    def __init__(self, line, k):
        self.k = k
        L = line.length
        s = np.arange(0.0, L, 1.0)
        pts = np.array([line.interpolate(v).coords[0] for v in np.append(s, L)])
        s = np.append(s, L)
        d0, d1 = pts[1] - pts[0], pts[-1] - pts[-2]
        d0, d1 = d0 / np.linalg.norm(d0), d1 / np.linalg.norm(d1)
        pad = np.arange(1, 61, 1.0)
        pts = np.vstack([pts[0] - d0 * pad[::-1, None], pts, pts[-1] + d1 * pad[:, None]])
        s = np.concatenate([-pad[::-1], s, L + pad])
        sm = np.column_stack([ndimage.gaussian_filter1d(pts[:, i], 10.0, mode="nearest") for i in (0, 1)])
        sm[:60] = pts[:60] + (sm[60] - pts[60])          # keep the padded ends straight
        sm[-60:] = pts[-60:] + (sm[-61] - pts[-61])
        tan = np.gradient(sm, axis=0)
        tan /= np.linalg.norm(tan, axis=1, keepdims=True)
        self.s, self.pts, self.tan, self.L = s, sm, tan, L
        self.plane = None

    def en(self, t, w=0.0):
        t, w = np.asarray(t, float), np.asarray(w, float)
        e = np.interp(t, self.s, self.pts[:, 0])
        n = np.interp(t, self.s, self.pts[:, 1])
        de = np.interp(t, self.s, self.tan[:, 0])
        dn = np.interp(t, self.s, self.tan[:, 1])
        m = np.hypot(de, dn)
        return e - w * dn / m, n + w * de / m

    def G(self, e, n):
        e0, n0, de, dn, z0 = self.plane
        return z0 + de * (np.asarray(e) - e0) + dn * (np.asarray(n) - n0)

    def y(self, t, w, h):
        e, n = self.en(t, w)
        return engine_y(self.G(e, n), self.k) + np.asarray(h, float)

    def p(self, t, w, h):
        e, n = self.en(t, w)
        return np.stack([gx(e), engine_y(self.G(e, n), self.k) + np.asarray(h, float), gz(n)], -1)

    def plan(self, t, w, y):
        e, n = self.en(t, w)
        return np.stack([gx(e), np.asarray(y, float) * np.ones_like(e), gz(n)], -1)


def osm_line(way):
    g = gpd.read_file(WORK / "osm.gpkg", layer="lines", columns=["osm_id"], where=f"osm_id = '{way}'").to_crs(CRS)
    return g.geometry.iloc[0]


def deck_plane(fr):
    """Plane through the lidar deck: raw DSM at five offsets across the roadway every 2 m, cars and
    lamps dropped against a 60 m running median of the station medians."""
    ts = np.arange(3.0, fr.L - 3.0, 2.0)
    ws = np.array([-7.0, -3.5, 0.0, 3.5, 7.0])
    T, W = np.meshgrid(ts, ws, indexing="ij")
    e, n = fr.en(T, W)
    with rasterio.open(OUT / "dsm_1m.tif") as dsm:
        z = np.array([v[0] for v in dsm.sample(list(zip(e.ravel(), n.ravel())))], float).reshape(T.shape)
    z[z == NODATA] = np.nan
    st = np.nanmedian(z, axis=1)
    run = ndimage.median_filter(np.nan_to_num(st, nan=np.nanmedian(st)), 31, mode="nearest")
    ok = np.isfinite(z) & (np.abs(z - run[:, None]) < 0.6)
    A = np.column_stack([e[ok] - e[ok].mean(), n[ok] - n[ok].mean(), np.ones(ok.sum())])
    coef, *_ = np.linalg.lstsq(A, z[ok], rcond=None)
    fr.plane = [float(e[ok].mean()), float(n[ok].mean()), float(coef[0]), float(coef[1]), float(coef[2])]
    good = np.isfinite(st) & (np.abs(st - run) < 0.6)
    ec, nc = fr.en(ts, 0.0)
    dz = st - fr.G(ec, nc)
    return {"stations": int(good.sum()), "spacing_m": 2.0,
            "lidar_minus_model_median_m": round(float(np.median(dz[good])), 3),
            "median_abs_dz_m": round(float(np.median(np.abs(dz[good]))), 3),
            "p95_abs_dz_m": round(float(np.percentile(np.abs(dz[good]), 95)), 3),
            "max_abs_dz_m": round(float(np.max(np.abs(dz[good]))), 3),
            "engine_median_abs_dy_m": round(float(np.median(np.abs(engine_y(st[good], fr.k)
                                                                     - engine_y(fr.G(ec, nc)[good], fr.k)))), 3),
            "lidar_deck_north_south_m": [round(float(np.nanmedian(st[:5])), 2), round(float(np.nanmedian(st[-5:])), 2)],
            "grade_pct_rising_south": round(float((fr.G(*fr.en(fr.L, 0.0)) - fr.G(*fr.en(0.0, 0.0))) / fr.L * 100), 3)}


class Ground:
    """Godot y of the Terrain3D surface like 50_export_engine.engine_ground: 2 m vertices, each the
    mean of the four 1 m DEM cells at its corner, through engine_y, bilinear in between."""

    def __init__(self, bounds, k):
        x0, y0, x1, y1 = bounds
        S = ENGINE_SPACING
        self.j0, self.i0 = int(math.floor((x0 - XMIN) / S)) - 2, int(math.floor((YMAX - y1) / S)) - 2
        nj, ni = int(math.ceil((x1 - x0) / S)) + 5, int(math.ceil((y1 - y0) / S)) + 5
        with rasterio.open(OUT / "dem_1m.tif") as dem:
            win = rasterio.windows.Window(2 * self.j0 - 1 - int(dem.transform.c - XMIN),
                                          2 * self.i0 - 1 - int(YMAX - dem.transform.f), 2 * nj, 2 * ni)
            a = dem.read(1, window=win, boundless=True, fill_value=NODATA).astype(float)
        a[a == NODATA] = np.nan
        self.z = np.nanmean(a.reshape(ni, 2, nj, 2), axis=(1, 3))
        self.y = engine_y(self.z, k)

    def _bil(self, A, e, n):
        j = (np.asarray(e, float) - XMIN) / ENGINE_SPACING - self.j0
        i = (YMAX - np.asarray(n, float)) / ENGINE_SPACING - self.i0
        return ndimage.map_coordinates(A, [np.ravel(i), np.ravel(j)], order=1, mode="nearest").reshape(np.shape(e))

    def __call__(self, e, n):
        return self._bil(self.y, e, n)

    def true(self, e, n):
        return self._bil(self.z, e, n)


# ------------------------------------------------------------------- bridge ----

def depth(t):
    """Deck surface to the underside of the bottom chord, true metres."""
    scalar = np.ndim(t) == 0
    t = np.atleast_1d(np.asarray(t, float))
    D = np.full(t.shape, D_END)
    lam, U = 30.0, (T_MS - T_MN) / 2
    for a, m in ((T_AN, T_MN), (T_AS, T_MS)):
        lo, hi = min(a, m), max(a, m)
        sel = (t >= lo) & (t <= hi)
        f = np.abs(t[sel] - m) / abs(a - m)
        D[sel] = D_END + (D_MAIN - D_END) * (1 - f) ** 1.6
    sel = (t > T_MN) & (t < T_MS)
    u = np.minimum(t[sel] - T_MN, T_MS - t[sel])
    D[sel] = D_CROWN + (D_MAIN - D_CROWN) * (np.exp(-u / lam) - math.exp(-U / lam)) / (1 - math.exp(-U / lam))
    D[(t > T_WS + 1e-6) & (t <= T_75[-1] + 1e-6)] = D_SHORT        # the 225 ft span keeps 11 m at its south pier
    return float(D[0]) if scalar else D


def deck_stations(fr):
    """Sweep stations: the span ends plus the vertices of the smoothed centreline simplified to 3 cm."""
    s = np.arange(0.0, fr.L, 1.0)
    line = LineString(np.column_stack(fr.en(s, 0.0))).simplify(0.03)
    keep = [float(LineString(np.column_stack(fr.en(s, 0.0))).project(shapely.Point(c))) for c in line.coords]
    st = set(np.round(keep, 2)) | {0.0, round(fr.L, 2), T_STEEL_N, T_WS, T_75[-1]}
    st = np.array(sorted(st))
    out = [st[0]]
    for v in st[1:]:
        while v - out[-1] > 61.0:
            out.append(out[-1] + 61.0)
        out.append(v)
    return np.array(out)


def sweep(fr, profile, ts, colour_of_edge):
    """Profile (w, h) swept along the stations ts as one closed solid; colour per profile edge."""
    profile = orient(profile, sign=1.0)
    ring = np.asarray(profile.exterior.coords)[:-1]
    m = len(ring)
    P = np.stack([fr.p(np.full(m, t), ring[:, 0], ring[:, 1]) for t in ts])     # (stations, m, 3)
    V = P.reshape(-1, 3)
    F, cols = [], []
    ec = [colour_of_edge(ring[i], ring[(i + 1) % m]) for i in range(m)]
    for j in range(len(ts) - 1):
        for i in range(m):
            a, b = j * m + i, j * m + (i + 1) % m
            F += [[a, b, b + m], [a, b + m, a + m]]
            cols += [ec[i], ec[i]]
    T = ccw(triangulate(profile))
    idx = {tuple(np.round(r, 6)): i for i, r in enumerate(ring)}
    for tri in T:
        q = [idx[tuple(np.round(v, 6))] for v in tri]
        F.append([(len(ts) - 1) * m + q[0], (len(ts) - 1) * m + q[1], (len(ts) - 1) * m + q[2]])
        F.append([q[2], q[1], q[0]])
        cols += [FASCIA, FASCIA]
    return V, np.array(F), np.array(cols, float)


def deck_profile():
    hw, rw = HALF_W, ROAD_W
    half = [(rw, 0.0), (rw, 0.85), (rw + 0.08, 0.85), (rw + 0.08, 1.07), (rw + 0.25, 1.07), (rw + 0.25, 0.85),
            (rw + 0.36, 0.85), (rw + 0.36, 0.2), (hw - 0.3, 0.2), (hw - 0.3, PARAPET_H), (hw, PARAPET_H), (hw, -0.55)]
    right = half
    left = [(-w, h) for w, h in half[::-1]]
    return Polygon(left + right)


def deck_colour(a, b):
    (w0, h0), (w1, h1) = a, b
    if abs(h0 - h1) < 1e-6:
        if h0 < -0.5:
            return SOFFIT
        return SNOW
    if min(abs(w0), abs(w1)) > HALF_W - 0.01:
        return FASCIA
    if min(h0, h1) >= 0.85 - 1e-6:
        return ALUMINIUM
    return BARRIER


def truss(m, fr):
    """Both trusses, their bracing, the floor beams and stringers of the steel spans."""
    n = int(round((T_75[-1] - T_STEEL_N) / PANEL))
    tp = T_STEEL_N + PANEL * np.arange(n + 1)
    D = depth(tp)
    htc = -2.1
    hbc = -D + np.where(D > 20, 0.7, 0.5)
    supports = {int(round((t - T_STEEL_N) / PANEL)) for t in (T_STEEL_N, T_AN, T_MN, T_MS, T_AS, T_WS, *T_75)}
    deep = lambda h: (lambda c: np.full(len(c), h < -7.0))
    for w in (-TRUSS_W, TRUSS_W):
        for i in range(0, n, 4):                                  # top chord in 4-panel runs
            j = min(i + 4, n)
            m.box(fr.p(tp[i], w, htc), fr.p(tp[j], w, htc), 0.8, 0.9, STEEL)
        for i in range(n):
            big = max(D[i], D[i + 1]) > 20
            m.box(fr.p(tp[i], w, hbc[i]), fr.p(tp[i + 1], w, hbc[i + 1]), 1.2 if big else 0.9, 1.4 if big else 1.0,
                  STEEL, snow=deep(hbc[i]))
            a, b = (i, i + 1) if i % 2 == 0 else (i + 1, i)       # bottom at even nodes: Vs over every support
            m.box(fr.p(tp[a], w, hbc[a]), fr.p(tp[b], w, htc), 0.55, 0.55, STEEL, snow=deep(min(hbc[a], htc)))
            if D[i] > 16 and D[i + 1] > 16:                       # mid-depth struts of the deep panels
                m.box(fr.p(tp[i], w, (htc + hbc[i]) / 2), fr.p(tp[i + 1], w, (htc + hbc[i + 1]) / 2), 0.4, 0.4, STEEL,
                      snow=deep((htc + hbc[i]) / 2))
        for i in range(n + 1):
            sz = 0.95 if i in supports else 0.5
            m.box(fr.p(tp[i], w, hbc[i]), fr.p(tp[i], w, htc), sz, sz, STEEL)
    for i in range(n + 1):
        m.box(fr.p(tp[i], -TRUSS_W, hbc[i]), fr.p(tp[i], TRUSS_W, hbc[i]), 0.45, 0.45, STEEL, snow=deep(hbc[i]))
        m.box(fr.p(tp[i], -HALF_W + 0.4, -1.1), fr.p(tp[i], HALF_W - 0.4, -1.1), 0.45, 1.0, STEEL)
        if D[i] > 8:
            s = 1 if i % 2 else -1
            m.box(fr.p(tp[i], -s * TRUSS_W, htc - 0.4), fr.p(tp[i], s * TRUSS_W, hbc[i] + 0.4), 0.35, 0.35, STEEL,
                  snow=deep(hbc[i]))
    for i in range(n):
        s = 1 if i % 2 else -1
        m.box(fr.p(tp[i], -s * TRUSS_W, hbc[i]), fr.p(tp[i + 1], s * TRUSS_W, hbc[i + 1]), 0.35, 0.35, STEEL,
              snow=deep(hbc[i]))
    for i in range(0, n, 4):
        j = min(i + 4, n)
        for w in (-3.0, 3.0):
            m.box(fr.p(tp[i], w, -0.95), fr.p(tp[j], w, -0.95), 0.35, 0.8, STEEL)
    return tp, D


def pier_base(gr, fr, t, w0, w1, dt):
    """Godot y 2 m under the lowest engine ground (or seabed) round a pier footprint."""
    T, W = np.meshgrid(np.linspace(t - dt - 1, t + dt + 1, 7), np.linspace(w0 - 1, w1 + 1, 9), indexing="ij")
    e, n = fr.en(T, W)
    return float(gr(e, n).min()) - 2.0, float(gr.true(e, n).min())


def main_pier(m, fr, gr, t):
    top = float(fr.y(t, 0.0, -depth(t))) - 1.2
    base, zg = pier_base(gr, fr, t, -9.0, 9.0, 5.0)
    zr = float(fr.G(*fr.en(t, 0.0))) - float(depth(t)) - 1.2     # true pier top
    wet = zg < CANAL_M
    yo = engine_y(CANAL_M, fr.k) + 0.5 if wet else base + 2.0
    real_h = zr - max(zg, CANAL_M)
    prof = portal(-9.0, 9.0, base, top - 2.0, 6.2, 0.55 * real_h + (2.0 if not wet else 0.0), yo=yo if wet else None)
    f = lambda a, b, c: fr.plan(t + c, a, b)
    m.add(*extrude(prof, -5.0, 5.0, f), CONCRETE)
    m.add(*extrude(box(-9.5, top - 2.0, 9.5, top), -5.5, 5.5, f), CONCRETE, snow=True)
    for w in (-TRUSS_W, TRUSS_W):
        m.add(*extrude(box(w - 1.0, top, w + 1.0, top + 1.25), -1.2, 1.2, f), STEEL)
    return {"t_m": round(t, 1), "true_top_m": round(zr, 1), "true_ground_m": round(zg, 1),
            "engine_height_m": round(top - base - 2.0, 1), "true_height_m": round(real_h, 1)}


def portal_pier(m, fr, gr, t, bottom_h):
    """Concrete pier of two arched legs under the trusses and an arched cap beam between them."""
    top = float(fr.y(t, 0.0, bottom_h))
    base, zg = pier_base(gr, fr, t, -TRUSS_W - 1.6, TRUSS_W + 1.6, 2.6)
    zr = float(fr.G(*fr.en(t, 0.0))) + bottom_h
    real_h = zr - max(zg, CANAL_M)
    oh = float(np.clip(0.45 * real_h, 3.0, 14.0))
    for wl in (-TRUSS_W, TRUSS_W):
        f = lambda a, b, c, wl=wl: fr.plan(t + a, wl + c, b)
        m.add(*extrude(portal(-2.6, 2.6, base, top, 2.4, oh + 2.0), -1.6, 1.6, f), CONCRETE)
    arc = [(4.5 * math.cos(a), top - 3.0 + 1.6 * math.sin(a)) for a in np.linspace(0, math.pi, 9)]
    cap = Polygon([(-7.7, top - 3.0), (-7.7, top), (7.7, top), (7.7, top - 3.0)] + arc)
    m.add(*extrude(cap, -1.6, 1.6, lambda a, b, c: fr.plan(t + c, a, b)), CONCRETE, snow=True)
    H = top - base
    if H > 45:
        for fr_h in (1 / 3, 2 / 3):
            y = base + H * fr_h
            m.box(fr.plan(t, -TRUSS_W + 1.6, y), fr.plan(t, TRUSS_W - 1.6, y), 1.6, 1.4, CONCRETE, snow=True)
    return {"t_m": round(t, 1), "true_top_m": round(zr, 1), "true_ground_m": round(zg, 1),
            "engine_height_m": round(top - base - 2.0, 1), "true_height_m": round(real_h, 1)}


def steel_bent(m, fr, gr, t):
    top = float(fr.y(t, 0.0, -D_SHORT))
    base, zg = pier_base(gr, fr, t, -TRUSS_W, TRUSS_W, 0.5)
    for w in (-TRUSS_W, TRUSS_W):
        m.box(fr.plan(t, w, base), fr.plan(t, w, top), 0.9, 0.9, STEEL)
    levels = np.linspace(base + 2.0, top - 1.0, max(2, int((top - base) / 14) + 1))
    for i, (y0, y1) in enumerate(zip(levels[:-1], levels[1:])):
        s = 1 if i % 2 else -1
        m.box(fr.plan(t, -TRUSS_W, y1), fr.plan(t, TRUSS_W, y1), 0.5, 0.5, STEEL, snow=True)
        m.box(fr.plan(t, -s * TRUSS_W, y0), fr.plan(t, s * TRUSS_W, y1), 0.35, 0.35, STEEL)
    return round(top - base - 2.0, 1)


def concrete_bent(m, fr, gr, t):
    """Two cruciform columns (lighter paint at their feet), an arched cap and struts on tall bents."""
    cap_lo = float(fr.y(t, 0.0, -3.2))
    heights = []
    cross = Polygon([(-0.85, -0.38), (-0.38, -0.38), (-0.38, -0.85), (0.38, -0.85), (0.38, -0.38), (0.85, -0.38),
                     (0.85, 0.38), (0.38, 0.38), (0.38, 0.85), (-0.38, 0.85), (-0.38, 0.38), (-0.85, 0.38)])
    for w in (-TRUSS_W, TRUSS_W):
        base, _ = pier_base(gr, fr, t, w - 0.9, w + 0.9, 0.9)
        g = float(gr(*fr.en(t, w)))
        f = lambda a, b, c, w=w: fr.plan(t + a, w + b, c)
        band = min(g + 3.0, cap_lo - 0.5)
        m.add(*extrude(cross, base, band, f), CONCRETE_PAINT)
        m.add(*extrude(cross, band, cap_lo + 0.3, f), CONCRETE)
        heights.append(cap_lo - g)
    arc = [(5.3 * math.cos(a), -3.4 + 1.6 * math.sin(a)) for a in np.linspace(0, math.pi, 9)]
    cap = Polygon([(-7.3, -0.55), (-7.3, -1.7), (-6.9, -3.4)] + arc[::-1] + [(6.9, -3.4), (7.3, -1.7), (7.3, -0.55)])
    m.add(*extrude(cap, -0.8, 0.8, lambda a, b, c: fr.p(t + c, a, b)), CONCRETE)
    g = float(gr(*fr.en(t, 0.0)))
    k = 1
    while g + 24 * k < cap_lo - 8:
        y = g + 24 * k
        m.box(fr.plan(t, -TRUSS_W, y), fr.plan(t, TRUSS_W, y), 0.7, 1.0, CONCRETE, snow=True)
        k += 1
    return round(float(np.mean(heights)), 1)


def girders(m, fr, t0, t1):
    """One concrete span: two girders over the columns with arched haunches, two straight inner ones."""
    s = np.linspace(0, 1, 9)
    bot = -1.3 - 1.8 * (1 - np.sin(np.pi * s)) ** 2
    prof = Polygon([(t0, -0.5), (t1, -0.5)] + [(t0 + (t1 - t0) * v, b) for v, b in zip(s[::-1], bot[::-1])])
    for wg in (-TRUSS_W, TRUSS_W):
        m.add(*extrude(prof, wg - 0.45, wg + 0.45, lambda a, b, c: fr.p(a, c, b)), CONCRETE)
    for wg in (-2.2, 2.2):
        m.box(fr.p(t0, wg, -0.95), fr.p(t1, wg, -0.95), 0.4, 0.9, CONCRETE)


def abutment(m, fr, gr, t, sign):
    top = float(fr.y(t, 0.0, -0.5))
    base, _ = pier_base(gr, fr, t, -HALF_W, HALF_W, 3.0)
    prof = box(-HALF_W, base, HALF_W, top)
    m.add(*extrude(prof, -1.5 * sign, 2.0 * sign, lambda a, b, c: fr.plan(t + c, a, b)), CONCRETE)


def lamps(m, fr):
    for ts, side in ((LAMPS_W, -1), (LAMPS_E, 1)):
        for t in ts:
            wp = side * (ROAD_W + 0.16)
            m.box(fr.p(t, wp, 1.07), fr.p(t, wp, LAMP_H - 0.3), 0.26, 0.26, LAMP)
            m.box(fr.p(t, wp, LAMP_H - 0.45), fr.p(t, wp - side * 2.3, LAMP_H - 0.1), 0.14, 0.14, LAMP)
            m.box(fr.p(t, wp - side * 2.0, LAMP_H - 0.12), fr.p(t, wp - side * 2.9, LAMP_H - 0.12), 0.38, 0.28, LAMP,
                  snow=True)


def fence(m, fr, ts):
    """The 2011 suicide-prevention fence on the outer parapet: posts every 12.5 ft, a top and a middle rail."""
    for side in (-1, 1):
        for h0, h1 in ((2.75, 2.87), (1.95, 2.03)):
            prof = box(side * (HALF_W - 0.2), h0, side * (HALF_W - 0.08), h1) if side > 0 else \
                box(-(HALF_W - 0.08), h0, -(HALF_W - 0.2), h1)
            V, F, c = sweep(fr, prof, ts, lambda a, b: SNOW if abs(a[1] - b[1]) < 1e-6 and a[1] > h0 + 0.01 else FENCE)
            m.add(V, F, FENCE, face_rgb=c)
        for t in np.arange(1.0, fr.L - 0.5, PANEL / 2):
            w = side * (HALF_W - 0.14)
            q = [fr.p(t, w + side * 0.06, PARAPET_H - 0.05), fr.p(t - 0.06, w - side * 0.04, PARAPET_H - 0.05),
                 fr.p(t + 0.06, w - side * 0.04, PARAPET_H - 0.05)]
            top = [p + np.array([0, 2.87 - PARAPET_H + 0.05, 0]) for p in q]
            V = np.array(q + top)
            F = np.array([[0, 1, 2], [3, 5, 4], [0, 3, 4], [0, 4, 1], [1, 4, 5], [1, 5, 2], [2, 5, 3], [2, 3, 0]])
            m.add(V, F, FENCE)


def ring(poly):
    return [[[round(x, 2), round(y, 2)] for x, y in np.asarray(p.exterior.coords)] for p in getattr(poly, "geoms", [poly])]


def aurora_bridge(k):
    line = osm_line(CENTRELINE_WAY)
    fr = Frame(line, k)
    check = deck_plane(fr)
    outline = Polygon(np.asarray(osm_line(OUTLINE_WAY).coords)).buffer(0)
    gr = Ground(outline.buffer(40).bounds, k)
    m = Mesh()
    ts = deck_stations(fr)
    V, F, c = sweep(fr, deck_profile(), ts, deck_colour)
    m.add(V, F, FASCIA, face_rgb=c)
    fence(m, fr, ts)
    lamps(m, fr)
    tp, D = truss(m, fr)
    piers = {"north_main": main_pier(m, fr, gr, T_MN), "south_main": main_pier(m, fr, gr, T_MS)}
    for name, t in (("north_warren", T_STEEL_N), ("north_anchor", T_AN), ("south_anchor", T_AS),
                    ("south_warren", T_WS), ("south_steel_end", T_75[-1])):
        piers[name] = portal_pier(m, fr, gr, t, -float(depth(t)) - 1.0)
    for t in (T_STEEL_N, T_AN, T_AS, T_WS, T_75[-1]):                         # bearings on the portal piers
        for w in (-TRUSS_W, TRUSS_W):
            m.add(*extrude(box(w - 0.9, -depth(t) - 1.0, w + 0.9, -depth(t) + 0.05), -0.9, 0.9,
                           lambda a, b, c, t=t: fr.p(t + c, a, b)), STEEL)
    steel_bents = [steel_bent(m, fr, gr, t) for t in T_75[:2]]
    north = [T_STEEL_N * i / N_VIADUCT for i in range(1, N_VIADUCT)]
    south = [T_75[-1] + (fr.L - T_75[-1]) * i / 3 for i in (1, 2)]
    bents = [concrete_bent(m, fr, gr, t) for t in north + south]
    for a, b in zip([0.0] + north, north + [T_STEEL_N]):
        girders(m, fr, a, b)
    for a, b in zip([T_75[-1]] + south, south + [fr.L]):
        girders(m, fr, a, b)
    abutment(m, fr, gr, 0.0, 1)
    abutment(m, fr, gr, fr.L, -1)
    mesh = m.trimesh()
    path = ASSETS / "aurora_bridge.glb"
    export_glb({"aurora_bridge-col": mesh}, path)
    stations = {"north_viaduct_bents": [round(v, 1) for v in north], "north_warren_pier": T_STEEL_N,
                "north_anchor_pier": round(T_AN, 1), "north_main_pier": round(T_MN, 1),
                "hinges": [round(T_HN, 1), round(T_HS, 1)], "south_main_pier": round(T_MS, 1),
                "south_anchor_pier": round(T_AS, 1), "south_warren_pier": round(T_WS, 1),
                "steel_bents": [round(v, 1) for v in T_75[:2]], "south_steel_end_pier": round(T_75[-1], 1),
                "south_viaduct_bents": [round(v, 1) for v in south], "length_m": round(fr.L, 1)}
    info = {
        "glb": "res://assets/aurora_bridge.glb",
        "lidar_check": True,
        "scale": 1.0,
        "ground_plane": [round(v, 6) for v in fr.plane],
        "deck_y": "engine_y(ground_plane(e, n)): the lidar deck plane; the bridge keeps true size relative to it",
        "deck_check": check,
        "bridge_drop": ring(outline.buffer(3.0)),
        "tree_drop": ring(outline.buffer(2.0)),
        "ground_paint": [[list(DIRT), ring(Polygon(np.column_stack(fr.en(
            np.r_[np.linspace(1.5, 24.0, 10), np.linspace(24.0, 1.5, 10)],
            np.r_[np.full(10, -9.5), np.full(10, 9.5)]))))]],
        "stations_m_from_north_end": stations,
        "piers": piers,
        "bent_engine_heights_m": bents,
        "steel_bent_engine_heights_m": steel_bents,
        "truss_depth_m": {"main_piers": D_MAIN, "crown": D_CROWN, "anchor_piers_and_warren_spans": D_END,
                          "75ft_spans": D_SHORT, "panels": len(tp) - 1, "panel_m": round(PANEL, 3),
                          "truss_spacing_m": round(2 * TRUSS_W, 2)},
        "deck": {"width_m": round(2 * HALF_W, 2), "roadway_m": round(2 * ROAD_W, 2), "fence_m": 2.67,
                 "barrier_m": 1.07, "lamp_m": LAMP_H, "lamps": len(LAMPS_W) + len(LAMPS_E)},
        "colours": {"steel": STEEL, "concrete": CONCRETE, "column_feet": CONCRETE_PAINT, "fence": FENCE},
        "triangles": int(len(mesh.faces)),
        "sources": SOURCES["aurora_bridge"],
    }
    return info, path, m, fr, gr


# -------------------------------------------------------------------- troll ----

def _ell(P, c, r):
    q = (P - np.asarray(c, float)) / np.asarray(r, float)
    k0 = np.linalg.norm(q, axis=-1)
    k1 = np.linalg.norm(q / np.asarray(r, float), axis=-1)
    return k0 * (k0 - 1.0) / np.maximum(k1, 1e-9)


def _cap(P, a, b, r0, r1):
    a, b = np.asarray(a, float), np.asarray(b, float)
    pa, ba = P - a, b - a
    h = np.clip((pa @ ba) / (ba @ ba), 0.0, 1.0)
    return np.linalg.norm(pa - h[..., None] * ba, axis=-1) - (r0 + (r1 - r0) * h)


def _chain(P, pts, r0, r1):
    pts = [np.asarray(p, float) for p in pts]
    n = len(pts) - 1
    d = None
    for i in range(n):
        ra, rb = r0 + (r1 - r0) * i / n, r0 + (r1 - r0) * (i + 1) / n
        di = _cap(P, pts[i], pts[i + 1], ra, rb)
        d = di if d is None else np.minimum(d, di)
    return d


def _smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
    return b * (1 - h) + a * h - k * h * (1 - h)


def troll_sdf(P):
    """Body frame (x = the troll's left, y up, z forward), metres; ground at y = 0."""
    hx = 0.15
    d = _ell(P, (0, 2.0, -1.9), (3.5, 2.3, 2.6))                                  # shoulders and back
    for part, k in ((_ell(P, (0.1, 1.55, 0.2), (2.0, 1.6, 1.2)), 0.5),                # chest
                    (_ell(P, (0, -0.2, -1.4), (4.1, 1.3, 3.3)), 0.6),                 # skirt into the ground
                    (_ell(P, (-2.55, 2.9, -0.5), (0.95, 0.9, 1.0)), 0.3),
                    (_ell(P, (2.55, 2.9, -0.5), (0.95, 0.9, 1.0)), 0.3),
                    (_ell(P, (hx, 4.25, -0.15), (1.3, 1.25, 1.25)), 0.35),            # cranium
                    (_ell(P, (hx, 3.75, 0.55), (1.05, 1.1, 0.75)), 0.3),              # face
                    (_ell(P, (hx, 2.65, 0.75), (0.85, 0.95, 0.6)), 0.3),              # jaw and beard
                    (_ell(P, (hx, 1.95, 1.0), (0.55, 0.6, 0.4)), 0.25),               # beard tip
                    (_ell(P, (hx, 4.38, 1.02), (1.0, 0.28, 0.36)), 0.15),             # brow
                    (_cap(P, (hx, 4.15, 1.15), (hx, 3.62, 1.85), 0.22, 0.34), 0.12),  # nose
                    (_ell(P, (hx, 3.48, 1.88), (0.5, 0.42, 0.46)), 0.12),
                    (_ell(P, (hx - 0.6, 3.55, 1.05), (0.42, 0.38, 0.35)), 0.15),      # cheeks
                    (_ell(P, (hx + 0.6, 3.55, 1.05), (0.42, 0.38, 0.35)), 0.15),
                    (_ell(P, (hx, 3.14, 1.24), (0.66, 0.17, 0.3)), 0.1),              # moustache
                    (_ell(P, (hx, 4.27, -0.45), (1.55, 1.25, 1.45)), 0.3),            # hair mass
                    (_chain(P, [(hx - 1.2, 4.5, 0.3), (hx - 1.5, 3.5, 0.15), (hx - 1.55, 2.6, -0.1)], 0.5, 0.3), 0.2),
                    (_chain(P, [(hx + 1.2, 4.5, 0.3), (hx + 1.5, 3.5, 0.15), (hx + 1.55, 2.6, -0.1)], 0.5, 0.3), 0.2),
                    (_chain(P, [(hx - 0.2, 5.25, 0.55), (hx - 0.45, 4.75, 1.05), (hx - 0.8, 4.0, 1.3)], 0.24, 0.13), 0.1),
                    (_chain(P, [(hx + 0.35, 5.3, 0.4), (hx + 0.2, 4.95, 0.95), (hx + 0.1, 4.6, 1.12)], 0.22, 0.12), 0.08),
                    ):
        d = _smin(d, part, k)
    for i, a in enumerate(np.linspace(-2.4, 2.4, 9)):                             # shaggy strands
        x = hx + 1.25 * math.sin(a / 2.6 * 1.4)
        z0 = -0.2 + 0.9 * math.cos(a / 2.4 * 1.5)
        d = _smin(d, _chain(P, [(x * 0.6, 5.25, z0 - 0.6), (x, 4.8, z0 - 1.1), (x * 1.1, 3.6, z0 - 1.5)], 0.26, 0.18), 0.12)
    # right arm (x < 0) flat on the ground, fingers spread
    d = _smin(d, _cap(P, (-2.6, 2.8, -0.4), (-3.35, 1.1, 0.5), 0.75, 0.6), 0.35)
    d = _smin(d, _cap(P, (-3.35, 1.0, 0.5), (-3.0, 0.45, 2.1), 0.56, 0.45), 0.3)
    d = _smin(d, _ell(P, (-2.95, 0.36, 2.55), (0.8, 0.32, 0.66)), 0.25)
    for j, ang in enumerate((-38, -15, 5, 22)):
        k0 = np.array([-3.55 + 0.38 * j, 0.42, 2.95])
        u = np.array([math.sin(math.radians(ang)), 0, math.cos(math.radians(ang))])
        mid = k0 + u * 0.72 + np.array([0, 0.16, 0])
        tip = mid + u * 0.72 + np.array([0, -0.4, 0])
        d = _smin(d, _chain(P, [k0, mid, tip], 0.21, 0.15), 0.1)
    d = _smin(d, _chain(P, [(-2.25, 0.45, 2.3), (-1.8, 0.4, 2.75), (-1.6, 0.14, 3.15)], 0.22, 0.16), 0.1)
    # left arm (x > 0) over the Beetle, fingers hanging in front of it
    d = _smin(d, _cap(P, (2.6, 2.8, -0.4), (3.2, 1.6, 0.0), 0.75, 0.6), 0.35)
    d = _smin(d, _cap(P, (3.2, 1.6, 0.0), (2.25, 2.0, 1.1), 0.56, 0.48), 0.3)
    d = _smin(d, _ell(P, (1.65, 1.95, 1.45), (0.9, 0.3, 0.62)), 0.25)
    for j in range(4):
        x = 0.78 + 0.44 * j
        d = _smin(d, _chain(P, [(x, 1.95, 1.95), (x + 0.03 * j, 1.45, 2.4), (x + 0.06 * j, 0.6, 2.5),
                                (x + 0.06 * j, 0.25, 2.3)], 0.21, 0.16), 0.06)
    d = _smin(d, _chain(P, [(2.45, 1.9, 1.5), (2.9, 1.65, 1.85), (3.0, 1.25, 1.95)], 0.22, 0.17), 0.1)
    # carve the mouth and the eye sockets
    d = np.maximum(d, -_ell(P, (hx, 3.0, 1.38), (0.5, 0.06, 0.28)))
    d = np.maximum(d, -_ell(P, (hx - 0.5, 4.02, 1.28), (0.27, 0.2, 0.2)))
    d = np.maximum(d, -_ell(P, (hx + 0.5, 4.02, 1.3), (0.26, 0.24, 0.16)))
    return d


def beetle_sdf(P):
    """VW Beetle (4.07 x 1.54 x 1.50 m), car frame: x across, y up from the ground, z to the rear."""
    d = _ell(P, (0, 0.72, 0.0), (0.78, 0.42, 1.98))
    for part, k in ((_ell(P, (0, 1.08, -0.05), (0.66, 0.44, 1.2)), 0.15),
                    (_ell(P, (0, 0.78, -1.35), (0.62, 0.32, 0.7)), 0.1),
                    (_ell(P, (0, 0.85, 1.35), (0.62, 0.4, 0.75)), 0.1),
                    (_ell(P, (-0.62, 0.62, -1.2), (0.24, 0.32, 0.55)), 0.06),
                    (_ell(P, (0.62, 0.62, -1.2), (0.24, 0.32, 0.55)), 0.06),
                    (_ell(P, (-0.62, 0.64, 1.25), (0.26, 0.34, 0.58)), 0.06),
                    (_ell(P, (0.62, 0.64, 1.25), (0.26, 0.34, 0.58)), 0.06),
                    (_cap(P, (-0.76, 0.42, 2.02), (0.76, 0.42, 2.02), 0.055, 0.055), 0.03),
                    (_cap(P, (-0.76, 0.42, -2.02), (0.76, 0.42, -2.02), 0.055, 0.055), 0.03)):
        d = _smin(d, part, k)
    for sx in (-1, 1):
        for zc in (-1.2, 1.25):
            q = P - np.array([sx * 0.66, 0.33, zc])
            radial = np.hypot(q[..., 1], q[..., 2]) - 0.33
            d = np.minimum(d, np.maximum(radial, np.abs(q[..., 0]) - 0.1))
    return np.maximum(d, -P[..., 1] + 0.0)                                       # flat underside at the ground


def polygonise(sdf, lo, hi, step, target):
    xs = [np.arange(lo[i], hi[i] + step, step) for i in range(3)]
    X, Y, Z = np.meshgrid(*xs, indexing="ij")
    vol = sdf(np.stack([X, Y, Z], -1))
    vol[:, 0, :] = vol[0, :, :] = vol[-1, :, :] = vol[:, -1, :] = vol[:, :, 0] = vol[:, :, -1] = 1.0
    V, F, _, _ = measure.marching_cubes(vol, 0.0, spacing=(step, step, step))
    V += np.asarray(lo, float)
    om = o3d.geometry.TriangleMesh(o3d.utility.Vector3dVector(V), o3d.utility.Vector3iVector(F))
    om = om.simplify_quadric_decimation(target_number_of_triangles=target)
    om.remove_degenerate_triangles()
    om.remove_duplicated_triangles()
    om.remove_unreferenced_vertices()
    V, F = np.asarray(om.vertices), np.asarray(om.triangles)
    if signed_volume(V, F) < 0:
        F = F[:, ::-1]
    return V, F


def surface_z(sdf, x, y, z0=0.0, z1=3.0):
    zs = np.linspace(z1, z0, 601)
    d = sdf(np.column_stack([np.full_like(zs, x), np.full_like(zs, y), zs]))
    i = int(np.argmax(d < 0))
    return float(zs[i])


def fremont_troll(k, fr):
    """The troll in its body frame, placed under the bridge's first span facing N 36th St."""
    V, F = polygonise(troll_sdf, (-5.0, -0.9, -4.7), (4.5, 5.9, 4.7), 0.075, 4500)
    C = V[F].mean(1)
    col = np.tile(np.array(TROLL_GREY, float), (len(F), 1))
    col[C[:, 1] < 0.25] = TROLL_GRIME
    hx = 0.15
    col[np.linalg.norm((C - (hx - 0.5, 4.02, 1.2)) / (0.32, 0.26, 0.3), axis=1) < 1] = TROLL_DARK
    col[np.linalg.norm((C - (hx, 3.0, 1.38)) / (0.52, 0.1, 0.32), axis=1) < 1] = TROLL_DARK
    # the Beetle under the left hand, rear out
    cv, cf = polygonise(beetle_sdf, (-1.0, -0.1, -2.25), (1.0, 1.7, 2.25), 0.05, 900)
    cc = cv[cf].mean(1)
    ccol = np.tile(np.array(VW_PAINT, float), (len(cf), 1))
    pn = np.cross(cv[cf[:, 1]] - cv[cf[:, 0]], cv[cf[:, 2]] - cv[cf[:, 0]])
    pn /= np.linalg.norm(pn, axis=1, keepdims=True) + 1e-12
    ccol[(cc[:, 1] > 1.05) & (cc[:, 1] < 1.42) & (np.abs(pn[:, 1]) < 0.75)] = VW_GLASS
    for sx in (-1, 1):
        for zc in (-1.2, 1.25):
            q = cc - (sx * 0.66, 0.33, zc)
            ccol[(np.hypot(q[:, 1], q[:, 2]) < 0.36) & (np.abs(q[:, 0]) < 0.13)] = VW_TYRE
    ccol[(np.abs(np.abs(cc[:, 2]) - 2.02) < 0.08) & (np.abs(cc[:, 1] - 0.42) < 0.08)] = VW_CHROME
    yaw = math.radians(8.0)
    R = np.array([[math.cos(yaw), 0, math.sin(yaw)], [0, 1, 0], [-math.sin(yaw), 0, math.cos(yaw)]])
    cv = cv @ R.T + np.array([2.55, -0.05, 0.6])
    # the hubcap in the left eye socket, facing forward
    ez = surface_z(troll_sdf, hx + 0.5, 4.02, 0.6, 2.2)
    ang = np.linspace(0, 2 * math.pi, 16, endpoint=False)
    rim = np.column_stack([hx + 0.5 + 0.2 * np.cos(ang), 4.02 + 0.2 * np.sin(ang)])
    hv = np.vstack([np.column_stack([rim, np.full(16, ez - 0.08)]), np.column_stack([rim, np.full(16, ez + 0.05)]),
                    [[hx + 0.5, 4.02, ez - 0.08], [hx + 0.5, 4.02, ez + 0.09]]])
    hf = []
    for j in range(16):
        a, b = j, (j + 1) % 16
        hf += [[a, b, 16 + b], [a, 16 + b, 16 + a], [32, b, a], [33, 16 + a, 16 + b]]
    hf = np.array(hf)
    # place: body frame -> world, the low front parts (hands, car) follow the engine ground
    e0, n0 = fr.en(TROLL_T, TROLL_W)
    a = math.radians(TROLL_BEARING)
    fwd = np.array([math.sin(a), math.cos(a)])
    left = np.array([-fwd[1], fwd[0]])
    gr = Ground((e0 - 15, n0 - 15, e0 + 15, n0 + 15), k)
    base_y = float(gr(e0, n0))

    def world(P):
        e = e0 + P[:, 0] * left[0] + P[:, 2] * fwd[0]
        n = n0 + P[:, 0] * left[1] + P[:, 2] * fwd[1]
        wgt = np.clip(1 - (P[:, 1] - 0.15) / 1.1, 0, 1) * np.clip((P[:, 2] - 0.5) / 1.2, 0, 1)
        y = base_y + P[:, 1] + wgt * (gr(e, n) - 0.05 - base_y)
        return np.column_stack([gx(e), y, gz(n)])

    m = Mesh()
    m.add(world(V), F, TROLL_GREY, face_rgb=col)
    m.add(world(cv), cf, VW_PAINT, face_rgb=ccol)
    m.add(world(hv), hf, HUBCAP)
    mesh = m.trimesh()
    path = ASSETS / "fremont_troll.glb"
    export_glb({"fremont_troll-col": mesh}, path)
    lo, hi = mesh.bounds
    pts = gpd.read_file(WORK / "osm.gpkg", layer="points", columns=["osm_id"], where=f"osm_id = '{TROLL_NODE}'").to_crs(CRS)
    osm_pt = pts.geometry.iloc[0]
    info = {
        "glb": "res://assets/fremont_troll.glb",
        "lidar_check": False,
        "why_not_in_lidar": "It sits under the bridge's north deck, which hides it from the airborne lidar.",
        "position_utm": [round(float(e0), 2), round(float(n0), 2)],
        "osm_node_utm": [round(osm_pt.x, 2), round(osm_pt.y, 2)],
        "facing_bearing_deg": TROLL_BEARING,
        "ground_y": round(base_y, 3),
        "ground_true_m": round(float(gr.true(e0, n0)), 2),
        "dimensions_m": {"height": round(float(hi[1] - base_y), 2), "width": 8.2, "depth": 8.8,
                         "head_height": 3.3, "beetle": [4.07, 1.54, 1.5], "hubcap_diameter": 0.4},
        "triangles": int(len(mesh.faces)),
        "colours": {"ferro_cement": TROLL_GREY, "beetle": VW_PAINT, "hubcap": HUBCAP},
        "snow": "none: the bridge deck shelters it",
        "sources": SOURCES["fremont_troll"],
    }
    return info, path, m


# ---------------------------------------------------------------- sources ----

SOURCES = {
    "aurora_bridge": [
        "King County 2021 lidar (USGS 3DEP WA_KingCo_1_2021): data/out/dsm_1m.tif (deck plane, lamp standards: 27 "
        "DSM peaks 10.6 m above the deck at 61 m spacing on the cantilever unit; fence +2.8 m at the deck edges), "
        "data/out/dem_1m.tif (ground and canal bed under the piers)",
        "OSM way 378090317 (Aurora Avenue North on the bridge: centreline, 894 m), way 370645739 (bridge outline, "
        "70 ft wide), node 2485251324 (Fremont Troll)",
        "NRHP nomination 'Aurora Avenue (George Washington Memorial) Bridge', ref 82004230, accepted 16 July 1982 "
        "(Lisa Soderberg, Washington State Bridge Inventory; Elizabeth Atly), public domain, "
        "https://commons.wikimedia.org/wiki/File:George_Washington_Memorial_Bridge_Nomination_Form.PDF: 800 ft deck "
        "cantilever = two 325 ft cantilever arms + 150 ft Warren suspended span; anchor arms 300 and 350 ft; Warren deck "
        "truss spans 200 and 225 ft; 25 ft panels; trusses 40 ft apart; 12 concrete girder spans north and 3 south "
        "(41-63 ft); three 75 ft Warren deck truss spans at the south end; 57 ft roadway; 2955 ft; 135 ft clearance",
        "Wikipedia, 'Aurora Bridge' (https://en.wikipedia.org/wiki/Aurora_Bridge): 2,945 ft long, 70 ft wide, 167 ft "
        "above the water, 8 ft suicide-prevention fence completed February 2011",
        "HistoryLink essay 5418 (https://www.historylink.org/file/5418): deck truss under the roadway, reinforced "
        "concrete piers, fence 8 ft 9 in tall, concrete barriers with an aluminium rail between road and sidewalk",
        "WSDOT seismic retrofit summary (via search): north approach on cruciform columns and continuous frames, "
        "south approach steel bents pinned top and bottom",
        "Queen Anne News, 'Open house on Aurora Bridge repainting' (2017) and fremocentrist.com (2014-2019): WSDOT "
        "repainted the steel grey ('Bulkhead Machinery Gray') after consulting the Landmarks Preservation Board",
        "NAIP 0.6 m aerial (USGS ImageServer USGSNAIPImagery): deck expansion joints at 204.5 m, 776.0 m and "
        "846.5 m from the north end (span positions)",
        "Photo (span positions, truss depth and curve): 'George Washington Memorial Bridge.JPG', Dllu, CC BY-SA 4.0, "
        "https://commons.wikimedia.org/wiki/File:George_Washington_Memorial_Bridge.JPG",
        "Photos (piers, bents): HAER WA-107-3, -5, -6, -9, -11, Jet Lowe 1993, public domain: "
        "https://commons.wikimedia.org/wiki/File:NORTH_CANTILEVER_WITH_CONCRETE_PIERS_AND_APPROACH_VIADUCT_LOOKING_010_DEGREES_NORTH_-_Aurora_Avenue_Bridge,_Spanning_Lake_Washington_Ship_Channel,_Seattle,_King_County,_WA_HAER_WASH,17-SEAT,7-3.tif "
        "(and the 'SOUTH CANTILEVER LOOKING SE', 'COMPLETE SPAN FROM NW LOOKING SE', 'DETAIL OF NORTH CANTILEVER PIER "
        "AND APPROACH VIADUCT PIERS', 'BELOW NORTH APPROACH VIADUCT LOOKING SOUTH' files of the same record)",
        "Photo: 'Seattle — Aurora Bridge (George Washington Memorial Bridge).jpg', Steven Pavlov (Senapa), CC BY-SA 4.0, "
        "https://commons.wikimedia.org/wiki/File:Seattle_%E2%80%94_Aurora_Bridge_(George_Washington_Memorial_Bridge).jpg",
        "Photo: 'Aurora Bridge in Fremont, Seattle - panorama.jpg', Runner1928, CC BY-SA 4.0, "
        "https://commons.wikimedia.org/wiki/File:Aurora_Bridge_in_Fremont,_Seattle_-_panorama.jpg",
        "Photo: 'Under the Aurora Bridge (Seattle, Washington).jpg', Visitor7, CC BY-SA 3.0, "
        "https://commons.wikimedia.org/wiki/File:Under_the_Aurora_Bridge_(Seattle,_Washington).jpg",
        "Photo: 'Seattle - Aurora Bridge under construction - 1931.jpg', Seattle City Engineering Department, CC BY 2.0, "
        "https://commons.wikimedia.org/wiki/File:Seattle_-_Aurora_Bridge_under_construction_-_1931.jpg",
        "Photo: 'Lake Union, Lake Washington Ship Canal, the Fremont Bridge, and the George Washington Memorial Bridge "
        "(Aurora Bridge), Seattle, Washington (4860576629).jpg', c. 1932, no known restrictions, "
        "https://commons.wikimedia.org/wiki/File:Lake_Union,_Lake_Washington_Ship_Canal,_the_Fremont_Bridge,_and_the_George_Washington_Memorial_Bridge_(Aurora_Bridge),_Seattle,_Washington_(4860576629).jpg",
        "Estimates: truss depths (34 m at the main piers, 9.5 m crown, 11 m anchor ends and Warren spans, 5 m on the "
        "75 ft spans) and the bottom-chord curves measured on the Dllu and 1931 photos (about +/-2 m); which anchor arm "
        "is 350 ft from a lamp-post perspective fit of the Dllu photo (+/-8 m); viaduct bents evenly spaced; pier "
        "openings, struts on the stretched piers and bents, and member sizes are drawn, not measured",
    ],
    "fremont_troll": [
        "OSM node 2485251324 'Fremont Troll' (artists Steve Badanes; Will Martin; Donna Walter; Ross Whitehead; "
        "ferro-cement; 1990)",
        "Wikipedia, 'Fremont Troll' (https://en.wikipedia.org/wiki/Fremont_Troll): 18 ft (5.5 m) tall, 13,000 lb, "
        "steel rebar, wire and concrete, clutching a real Volkswagen Beetle with a California licence plate, under the "
        "north end of the Aurora Bridge at N 36th St and Troll Ave N",
        "HistoryLink essay 5418 (https://www.historylink.org/file/5418): 18 ft, rebar, wire and two tons of "
        "ferroconcrete, 1990",
        "Photo (pose, proportions, hubcap left eye, left hand on the Beetle, colour): 'Fremont troll.jpg', Sambusak74, "
        "CC BY-SA 4.0, 2026, https://commons.wikimedia.org/wiki/File:Fremont_troll.jpg",
        "Photo (the Beetle's rear under the hand): 'Fremont randoms - Flickr - eliduke (1).jpg', Eli Duke, CC BY-SA 2.0, "
        "https://commons.wikimedia.org/wiki/File:Fremont_randoms_-_Flickr_-_eliduke_(1).jpg",
        "Photo (plaque): 'Fremont Troll plaque.jpg', Kingofthedead, CC BY-SA 4.0, "
        "https://commons.wikimedia.org/wiki/File:Fremont_Troll_plaque.jpg",
        "VW Beetle (Type 1) 4.07 x 1.54 x 1.50 m, 2.40 m wheelbase (manufacturer data)",
        "Estimates: head, hands and body proportions scaled from the photo to the published 5.5 m height; position "
        "centred under the first viaduct span between the bent columns and the two stairways (OSM ways 50612754, "
        "50612756), 4-6 m west of the OSM node",
    ],
}


# -------------------------------------------------------------------- entry ----

def build(b, k, tower_scale):
    """Aurora Bridge and Fremont Troll glbs; returns (drop, info, paths). No OSM building is replaced."""
    drop = np.zeros(len(b), bool)
    binfo, bpath, _, fr, _ = aurora_bridge(k)
    tinfo, tpath, _ = fremont_troll(k, fr)
    return drop, {"aurora_bridge": binfo, "fremont_troll": tinfo}, [binfo["glb"], tinfo["glb"]]
