"""Lidar-shaped structures: the helpers behind venues.py and the landmark modules.

Each structure is cut from its own lidar window (Patch: data/out/dsm_1m.tif, King
County 2021, 3x3 median; and the bare-earth DEM). Heights stretch like every other
structure (config.structure_scale of the structure's height) on a ground plane fitted
to the bare earth under it: Godot y = E(G(e, n)) + s (z - G(e, n)), where E is
config.engine_y, the exaggerated ground. mapping() returns that
function; 64_verify_models.py undoes it to compare exported meshes with the lidar, so
every lidar-shaped model reports its "scale" and "ground_plane" in the manifest.

Colours are sRGB triples, or RGBA where A is the facade style of building.gdshader
(0 blank, 128 punched windows, 255 curtain wall); meshes exported under a node name
containing "_facade" get that shader in Godot (seattle.gd) and in 90_preview.py.
"""
import math

import numpy as np
import rasterio
import shapely
from rasterio.features import rasterize, shapes
from rasterio.windows import from_bounds
from scipy import ndimage
from shapely.geometry import shape
from shapely.geometry.polygon import orient
from shapely.ops import unary_union

from config import CRS, OUT, PUGET_MSL, WORK, engine_y, structure_scale
from meshkit import gx, gz, polys, triangulate

NODATA = -9999.0
SNOW = (236, 241, 248)
CELL = 2.0           # surface grid (m), the terrain's vertex spacing
SNOW_SLOPE = 22.0     # true slope (deg) below which an open surface holds snow
WALL_SLOPE = 55.0     # steeper surface faces are walls, not seating


# ---------------------------------------------------------------- rasters ----

class Patch:
    """1 m lidar window around a venue: median-filtered DSM, DEM and bilinear lookup."""

    def __init__(self, bounds, pad=25.0):
        x0, y0, x1, y1 = bounds
        with rasterio.open(OUT / "dsm_1m.tif") as dsm, rasterio.open(OUT / "dem_1m.tif") as dem:
            win = from_bounds(x0 - pad, y0 - pad, x1 + pad, y1 + pad, dsm.transform).round_offsets().round_lengths()
            s = dsm.read(1, window=win, boundless=True, fill_value=NODATA).astype(float)
            g = dem.read(1, window=win, boundless=True, fill_value=NODATA).astype(float)
            self.tr = dsm.window_transform(win)
        s[s == NODATA] = g[s == NODATA]
        self.dem = g
        self.dsm = ndimage.median_filter(s, 3)
        self.shape = s.shape
        self.e0, self.n0 = self.tr.c, self.tr.f

    def mask(self, geoms):
        geoms = [g for g in (geoms if isinstance(geoms, (list, tuple)) else [geoms]) if not g.is_empty]
        if not geoms:
            return np.zeros(self.shape, bool)
        return rasterize(((g, 1) for g in geoms), out_shape=self.shape, transform=self.tr, dtype="uint8") > 0

    def ij(self, e, n):
        return np.asarray(self.n0 - n - 0.5), np.asarray(e - self.e0 - 0.5)   # fractional row, col of pixel centres

    def sample(self, Z, e, n):
        i, j = self.ij(np.asarray(e, float), np.asarray(n, float))
        return ndimage.map_coordinates(Z, [i.ravel(), j.ravel()], order=1, mode="nearest").reshape(np.shape(e))

    def centres(self):
        i, j = np.mgrid[0:self.shape[0], 0:self.shape[1]]
        return self.e0 + j + 0.5, self.n0 - i - 0.5

    def polygons(self, m, simplify=1.0, min_area=0.0):
        out = []
        for geom, _ in shapes(m.astype("uint8"), mask=m, transform=self.tr):
            p = shape(geom).simplify(simplify).buffer(0)
            out += [q for q in getattr(p, "geoms", [p]) if q.area >= min_area]
        return out


def fill_nearest(Z, valid):
    """Z with every invalid cell set to its nearest valid cell (keeps bilinear lookups off the ground at edges)."""
    idx = ndimage.distance_transform_edt(~valid, return_distances=False, return_indices=True)
    return Z[tuple(idx)]


# ---------------------------------------------------------------- meshes -----

def cells_over(area, cell=CELL):
    """Triangles covering `area`: a grid of cell-sized squares, clipped to it at the edges."""
    x0, y0, x1, y1 = area.bounds
    xs = np.arange(math.floor(x0 / cell) * cell, x1, cell)
    ys = np.arange(math.floor(y0 / cell) * cell, y1, cell)
    X, Y = [a.ravel() for a in np.meshgrid(xs, ys)]
    cells = shapely.box(X, Y, X + cell, Y + cell)
    shapely.prepare(area)
    inside = shapely.contains(area, cells)
    edge = shapely.intersects(area, cells) & ~inside
    a, b = np.column_stack([X[inside], Y[inside]]), np.column_stack([X[inside] + cell, Y[inside] + cell])
    ab, ba = np.column_stack([b[:, 0], a[:, 1]]), np.column_stack([a[:, 0], b[:, 1]])
    T = [np.stack([a, ab, b], 1), np.stack([a, b, ba], 1)]
    for g in shapely.intersection(cells[edge], area):
        for p in polys(g):
            T.append(triangulate(p))
    return np.concatenate([t for t in T if len(t)])


def surface(T, z, y, colour, down=False):
    """Mesh of east/north triangles T (m, 3, 2) at true heights z (m, 3). y(e, n, z) gives
    Godot y; colour(e, n, z, slope_deg) one colour per face (m, 3). Faces point up, or down."""
    e, n = T[..., 0], T[..., 1]
    V = np.stack([gx(e), y(e, n, z), gz(n)], -1)
    P = np.stack([e, n, z], -1)                      # true metres, for the slope
    nt = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0])
    slope = np.degrees(np.arctan2(np.hypot(nt[:, 0], nt[:, 1]), np.abs(nt[:, 2])))
    ng = np.cross(V[:, 1] - V[:, 0], V[:, 2] - V[:, 0])
    flip = ng[:, 1] > 0 if down else ng[:, 1] < 0
    V[flip] = V[flip][:, ::-1]
    c = np.asarray(colour(e.mean(1), n.mean(1), z.mean(1), slope), float)
    c = np.broadcast_to(c, (len(T), c.shape[-1]))
    return V.reshape(-1, 3), np.arange(3 * len(T)).reshape(-1, 3), np.repeat(c, 3, axis=0)


def walls(area, bottom, top, colour, step=CELL):
    """Vertical walls round every ring of `area` (outward faces). bottom/top(e, n) give Godot y
    arrays; colour(level, s) -> rgb for the band between levels; levels(e, n) is a list of
    Godot y arrays splitting the wall into bands (first = bottom, last = top)."""
    parts = []
    area = orient(area, sign=1.0)
    for ring in [area.exterior] + list(area.interiors):
        r = np.asarray(shapely.segmentize(ring, step).coords)[:, :2]
        a, b = r[:-1], r[1:]
        s = np.concatenate([[0], np.cumsum(np.hypot(*(b - a).T))])[:-1] + np.hypot(*(b - a).T) / 2
        ya, yb = top(a[:, 0], a[:, 1]), top(b[:, 0], b[:, 1])
        la, lb = bottom(a[:, 0], a[:, 1]), bottom(b[:, 0], b[:, 1])
        for band, (lo, hi) in enumerate(colour.bands(a, b, la, lb, ya, yb)):
            (la0, lb0), (ya0, yb0) = lo, hi
            ok = (ya0 > la0 + 1e-3) | (yb0 > lb0 + 1e-3)
            if not ok.any():
                continue
            m = ok.sum()
            q = np.empty((m, 4, 3))
            q[:, 0] = np.column_stack([gx(a[ok, 0]), la0[ok], gz(a[ok, 1])])
            q[:, 1] = np.column_stack([gx(b[ok, 0]), lb0[ok], gz(b[ok, 1])])
            q[:, 2] = np.column_stack([gx(b[ok, 0]), yb0[ok], gz(b[ok, 1])])
            q[:, 3] = np.column_stack([gx(a[ok, 0]), ya0[ok], gz(a[ok, 1])])
            idx = np.arange(m)[:, None] * 4
            F = np.vstack([np.hstack([idx, idx + 1, idx + 2]), np.hstack([idx, idx + 2, idx + 3])])
            c = np.asarray(colour(band, s[ok]), float)
            parts.append((q.reshape(-1, 3), F, np.repeat(np.broadcast_to(c, (m, c.shape[-1])), 4, axis=0)))
    return parts


class Facade:
    """Wall colour bands: [(true height above ground where the band ends, rgb or (pattern, a, b))].
    Patterns alternate a pier colour a with an opening colour b along the wall."""
    PITCH = {"salmon": (9.0, 3.0), "brick": (7.0, 2.5), "panels": (6.0, 1.0), "glass": (3.0, 0.4), "steel": (6.0, 2.0)}

    def __init__(self, spec, y, ground):
        self.spec, self.y, self.ground = spec, y, ground

    def bands(self, a, b, la, lb, ya, yb):
        out, lo = [], (la, lb)
        ga, gb = self.ground(*a.T), self.ground(*b.T)
        for h, _ in self.spec:
            hi_a = np.minimum(self.y(a[:, 0], a[:, 1], ga + h), ya)
            hi_b = np.minimum(self.y(b[:, 0], b[:, 1], gb + h), yb)
            hi = (np.maximum(hi_a, lo[0]), np.maximum(hi_b, lo[1]))
            out.append((lo, hi))
            lo = hi
        out[-1] = (out[-1][0], (np.maximum(ya, out[-1][0][0]), np.maximum(yb, out[-1][0][1])))
        return out

    def __call__(self, band, s):
        c = self.spec[band][1]
        if isinstance(c[0], str):
            period, pier = self.PITCH[c[0]]
            return np.where(((s % period) < pier)[:, None], np.array(c[1], float), np.array(c[2], float))
        return np.array(c, float)


def const(rgb):
    return lambda e, n, z, slope: np.array(rgb, float)


class Band:
    """Single-colour wall."""

    def __init__(self, rgb):
        self.rgb = rgb

    def bands(self, a, b, la, lb, ya, yb):
        return [((la, lb), (ya, yb))]

    def __call__(self, band, s):
        return np.array(self.rgb, float)


def flat(poly, yfun, z, rgb):
    """Flat polygon at true height z, faces up."""
    T = triangulate(poly)
    if not len(T):
        return None
    return surface(T, np.full(T.shape[:2], z), yfun, const(rgb))


# ---------------------------------------------------------------- sites ------

def ground_plane(P, area):
    """Plane fitted to the bare earth inside `area`, raised to its 90th-percentile residual:
    the same rule as structure_top's uphill height, tilted with the site."""
    m = P.mask(area) & (P.dem != NODATA)
    E, N = P.centres()
    A = np.column_stack([E[m] - E[m].mean(), N[m] - N[m].mean(), np.ones(m.sum())])
    coef, *_ = np.linalg.lstsq(A, P.dem[m], rcond=None)
    off = np.percentile(P.dem[m] - A @ coef, 90)
    e0, n0 = E[m].mean(), N[m].mean()
    plane = [float(e0), float(n0), float(coef[0]), float(coef[1]), float(coef[2] + off)]

    def G(e, n):
        return plane[2] * (np.asarray(e) - plane[0]) + plane[3] * (np.asarray(n) - plane[1]) + plane[4]
    G.plane = plane                                   # [e0, n0, de, dn, z0], for checks that undo the mapping
    return G


def osm_site(mp, key, val):
    return mp[mp[key] == val].geometry.iloc[0]


def venue_area(b, site, extra=()):
    """Building rows the venue replaces (representative point inside the site or its roofs) and their union."""
    rep = b.geometry.representative_point()
    zone = unary_union([site, *extra])
    hit = rep.within(zone)
    return hit, unary_union(list(b.geometry[hit]))



def mapping(P, area, k, tower_scale, top_pct=99.5):
    """Engine heights for a structure on `area`: (G, s, y, ybot, top). G is the ground plane,
    s the stretch for the structure's height (its top: the `top_pct` percentile of the lidar
    over `area`, above G at the centroid), y(e, n, z) Godot y of true height z, ybot a floor
    2 m under the engine's lowest bare earth round it (walls start there)."""
    G = ground_plane(P, area)
    top = float(np.percentile(P.dsm[P.mask(area)], top_pct))
    s = float(structure_scale(top - float(G(*np.asarray(area.centroid.coords[0]))), tower_scale))

    def y(e, n, z):
        g = G(e, n)
        return engine_y(g, k) + s * (np.asarray(z) - g)
    zmin = float(P.dem[P.mask(area.buffer(3)) & (P.dem != NODATA)].min())
    return G, s, y, engine_y(zmin, k) - 2.0, top


def lidar_heights(P, area, open_w=3):
    """Roof heights over `area`: the lidar with features narrower than open_w cells (antennas,
    rails, rooftop units) opened out, cells off the area set to their nearest inside cell."""
    m = P.mask(area)
    Z = fill_nearest(P.dsm, m)
    if open_w > 1:
        Z = ndimage.grey_opening(Z, size=(open_w, open_w))
    return Z


def massing(P, area, y, ybot, roof_colour, facade, Z=None, cell=1.0, open_w=3):
    """A building as the lidar sees it: a height surface over `area` (Z, default lidar_heights)
    coloured by roof_colour(e, n, z, slope) and walls round every ring from ybot up to that
    surface, coloured by `facade` (Facade or Band). Returns mesh parts for meshkit.merge."""
    if Z is None:
        Z = lidar_heights(P, area, open_w)
    parts = []
    for p in polys(area):
        T = cells_over(p, cell)
        parts.append(surface(T, P.sample(Z, T[..., 0], T[..., 1]), y, roof_colour))
        parts += walls(p, lambda e, n: np.full(np.shape(e), ybot), lambda e, n: y(e, n, P.sample(Z, e, n)), facade,
                       step=cell)
    return parts


_AQUARIUM = None


def pier_deck(poly, b):
    """True height of an OSM pier's deck: the median lidar surface on it 1-10 m above MSL, outside
    every OSM building and the Seattle Aquarium (its exhibits on Piers 59/60 are mapped only as
    tourism=aquarium). None when fewer than 20 cells are left. b: buildings.gpkg rows."""
    global _AQUARIUM
    import geopandas as gpd
    if _AQUARIUM is None:
        aq = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["tourism"],
                           where="tourism = 'aquarium'").to_crs(CRS)
        _AQUARIUM = list(aq.geometry)
    with rasterio.open(OUT / "dsm_1m.tif") as dsm:
        win = from_bounds(*poly.bounds, dsm.transform).round_offsets().round_lengths()
        a = dsm.read(1, window=win, boundless=True, fill_value=NODATA)
        tr = dsm.window_transform(win)
    inside = rasterize([(poly, 1)], out_shape=a.shape, transform=tr, dtype="uint8") > 0
    masks = list(b.geometry.iloc[b.sindex.query(poly)]) + [g for g in _AQUARIUM if g.intersects(poly)]
    if masks:
        inside &= ~(rasterize(((g, 1) for g in masks), out_shape=a.shape, transform=tr, dtype="uint8") > 0)
    v = a[inside & (a != NODATA) & (a > PUGET_MSL + 1) & (a < PUGET_MSL + 10)]
    return float(np.median(v)) if v.size >= 20 else None
