"""Pike Place Market, MarketFront, the Overlook Walk and the Aquarium's Ocean Pavilion.

The Market's historic buildings replace their extruded OSM footprints in three lidar-checked
models, one per ground plane:

  pike_place_market       the west side of Pike Place: the Main Arcade (the Fish Market corner,
                          the Leland Hotel, its covered sidewalk), the North Arcade, the Triangle
                          Building and Post Alley's canopies, the Soames-Dunn Building and
                          MarketFront; the rooftop sign, the FARMERS MARKET and MEET THE PRODUCER
                          boards and Rachel the Pig.
  pike_place_market_east  the east side, uphill on First Avenue: the Corner Market, the Sanitary
                          Market, the Economy Market and LaSalle wing, the First & Pine Building
                          and the sidewalk canopies.
  market_heritage_center  the small pavilion on Western Avenue.

The Market stands on a bluff that the exaggerated ground makes about 2.5 times as tall, and Pike
Place, First Avenue and Western Avenue are terraces at different heights; one tilted plane cannot
carry them all, so each model's ground plane follows its uphill street's bare-earth profile along
the street and is level across it (Godot y = E(G(e, n)) + s (z - G(e, n)), E = config.engine_y,
s = config.structure_scale of the model's height). Roofs keep their true height over that street,
as the city's tiles do over their uphill ground, and walls reach below the engine ground on the
downhill side.

Roofs are planar faces cut from the 2021 lidar (3x3 median DSM, rooftop units opened out):
sequential RANSAC with connectivity, faces meeting within 0.5 m merged, small ones folded in,
a 5 m majority filter, and the face outlines simplified as a coverage. Walls carry colour bands
measured from the exaggerated street (dark open stalls, painted or brick upper floors with the
facade shader's punched windows; steps between roof faces plain). OSM building=roof rows are
canopies: slabs at their lidar height on posts.

The 1927 sign (letters, clock, steel frame) is sized and placed from its own lidar returns (the
building:part of way 231357660) with the row layout measured on photographs; letters are
matplotlib TextPath outlines (DejaVu Sans Bold) extruded as closed slabs.

The Ocean Pavilion and the Overlook Walk opened in 2024, after the lidar: their own glbs, from
OSM footprints, published heights and photographs (lidar_check False). The walk's deck runs from
MarketFront's terrace to the pavilion's roof at an even true grade, at its true clearance over
the bare earth; the exaggerated bluff it crosses is about 75 m tall, so the deck is a steep ramp
where the real walk drops 100 ft.
"""
import math

import geopandas as gpd
import numpy as np
import shapely
import shapely.affinity
from scipy import ndimage
from shapely.geometry import LineString, Point, Polygon
from shapely.geometry.polygon import orient
from shapely.ops import linemerge, unary_union

from config import CRS, ROOT, WORK, engine_y, structure_scale
from lidarkit import SNOW, Patch, cells_over, fill_nearest, surface
from meshkit import beam, export_glb, gx, gz, merge, oriented, polys, prism, triangulate

ASSETS = ROOT / "game" / "assets"
NODATA = -9999.0
FLOOR_SNAP = 0.6  # m, rider.gd's: the tallest riser its floor snap holds the rider to; past a taller one it lets go (task I13)


# ------------------------------------------------------------ the buildings --
# Rows of data/out/buildings.gpkg rebuilt here, by model. Each model is one glb with one
# ground plane: the west side of Pike Place on Pike Place's street profile, the east side on
# First Avenue's (their uphill streets), the Heritage Center on Western Avenue.
WEST = {
    "231357660": "fish_corner",      # Main Arcade's south end (Pike Place Fish Market), sign on its roof
    "1271653800": "leland",          # Leland Hotel (1900), "MEET THE PRODUCER" on its parapet
    "1271653801": "main_arcade",     # Main Arcade (1907)
    "1275882970": "canopy",          # the Main Arcade's covered sidewalk along Pike Place
    "1275882967": "canopy",          # planter canopy at Pike Street / Post Alley
    "231357659": "north_arcade",     # North Arcade (1911, 1922)
    "1190291980": "triangle",        # Triangle Building (1908)
    "1275882973": "canopy",          # Post Alley canopies by the Triangle
    "1275882974": "canopy",
    "367894553": "soames_dunn",      # Soames-Dunn Building (c. 1918), the "original" Starbucks
    "367894554": "soames_dunn",
    "184870424": "marketfront",      # MarketFront (2017): plaza, pavilion and terraces at Pike Place level
}
HERITAGE = {
    "231359028": "heritage",         # Market Heritage Center (1999) on Western Avenue
}
EAST = {
    "206858876": "corner_market",    # Corner Market (1912)
    "206858888": "sanitary",         # Sanitary Market (1910, rebuilt 1942, 1981)
    "363197067": "economy",          # Economy Market (1900, remodelled 1916)
    "1275882966": "lasalle",         # LaSalle Hotel wing on Pike Street
    "231362204": "first_pine",       # First & Pine Building (1982, Post Alley)
    "368008771": "canopy",           # sidewalk canopies on Pike Place / Post Alley / Pike Street
    "1275882971": "canopy",
    "1275882981": "canopy",
    "363400648": "canopy",
}


def osm_lines(names, bbox):
    ln = gpd.read_file(WORK / "osm.gpkg", layer="lines", bbox=bbox, columns=["name", "highway", "other_tags"])
    ln = ln[ln["name"].isin(names) & ln.highway.notna() & ~ln.other_tags.fillna("").str.contains('tunnel|layer"=>"-')]
    return linemerge(unary_union(list(ln.geometry)))


def street_plane(P, line, clip):
    """Plane through a street's bare-earth profile (inside `clip`): its gradient along the street,
    level across it. Returns G(e, n) with G.plane = [e0, n0, de, dn, z0]."""
    line = line.intersection(clip)
    pts = np.array([p.coords[0] for g in getattr(line, "geoms", [line]) for p in
                    (g.interpolate(t) for t in np.arange(0, g.length, 2.0))])
    z = P.sample(P.dem, pts[:, 0], pts[:, 1])
    c = pts.mean(0)
    w, vec = np.linalg.eigh(np.cov((pts - c).T))
    u = vec[:, 1]
    t = (pts - c) @ u
    b, a = np.polyfit(t, z, 1)
    plane = [float(c[0]), float(c[1]), float(b * u[0]), float(b * u[1]), float(a)]

    def G(e, n):
        return plane[2] * (np.asarray(e) - plane[0]) + plane[3] * (np.asarray(n) - plane[1]) + plane[4]
    G.plane = plane
    G.resid = float(np.abs(z - (a + b * t)).max())
    return G


def flat_plane(e0, n0, z0):
    def G(e, n):
        return np.zeros(np.broadcast(np.asarray(e), np.asarray(n)).shape) + z0
    G.plane = [float(e0), float(n0), 0.0, 0.0, float(z0)]
    return G


class Mapping:
    """Godot heights for one model: y = E(G(e, n)) + s (z - G(e, n)), s from the model's height above G."""

    def __init__(self, P, area, G, k, tower_scale):
        self.P, self.G, self.k = P, G, k
        m = P.mask(area)
        self.top = float(np.percentile(P.dsm[m], 99.5))
        c = area.centroid
        self.s = float(structure_scale(self.top - float(G(c.x, c.y)), tower_scale))
        self.zmin = float(P.dem[P.mask(area.buffer(3)) & (P.dem != NODATA)].min())
        self.ybot = engine_y(self.zmin, k) - 2.0
        dem = np.where(P.dem == NODATA, np.nan, P.dem)
        dem = fill_nearest(np.nan_to_num(dem, nan=0.0), np.isfinite(dem))
        self.ground = ndimage.median_filter(dem, 5)

    def y(self, e, n, z):
        g = self.G(e, n)
        return engine_y(g, self.k) + self.s * (np.asarray(z) - g)

    def gy(self, e, n):
        """Godot height of the engine terrain (engine_y of the bare earth) at (e, n)."""
        return engine_y(self.P.sample(self.ground, e, n), self.k)


def roof_field(P, poly, open_w=3):
    """Lidar roof heights over a footprint: the 3x3 median DSM inside the footprint shrunk by 1 m
    (the edge cells see walls and street), carried out to the edge, rooftop units opened out."""
    m = P.mask(poly.buffer(-1.0))
    if m.sum() < 6:
        m = P.mask(poly)
    Z = fill_nearest(P.dsm, m)
    return ndimage.grey_opening(Z, size=(open_w, open_w)) if open_w > 1 else Z


def roof_planes(P, poly, Z, tol=0.4, min_cells=10, max_slope=40.0, seed=3):
    """Planar roof faces of a footprint from the lidar, by sequential RANSAC with connectivity:
    each round fits planes to 4 m neighbourhoods of random seed cells and keeps the plane whose
    connected inliers (|dz| < tol) cover most cells. Cells no plane takes join their nearest face.
    Returns [(piece polygon, (z0, dz/de, dz/dn, e0, n0))], the pieces covering the footprint."""
    from rasterio.features import shapes
    from shapely.geometry import shape
    rng = np.random.default_rng(seed)
    m = P.mask(poly)
    if m.sum() < 3:
        m = P.mask(poly.buffer(0.7))
    E, N = P.centres()
    e0, n0 = float(poly.centroid.x), float(poly.centroid.y)
    remaining = m.copy()
    label = np.zeros(m.shape, np.int32)
    planes = []
    st = np.ones((3, 3), bool)

    def fit(sel):
        A = np.column_stack([np.ones(sel.sum()), E[sel] - e0, N[sel] - n0])
        c, *_ = np.linalg.lstsq(A, Z[sel], rcond=None)
        return c

    def plane_z(c):
        return c[0] + c[1] * (E - e0) + c[2] * (N - n0)
    while remaining.sum() >= min_cells:
        idx = np.argwhere(remaining)
        best = None
        for _ in range(40):
            i, j = idx[rng.integers(len(idx))]
            near = remaining & (np.hypot(E - E[i, j], N - N[i, j]) <= 4.0)
            if near.sum() < 6:
                continue
            c = fit(near)
            if np.degrees(np.arctan(np.hypot(c[1], c[2]))) > max_slope:
                continue
            inl = remaining & (np.abs(Z - plane_z(c)) < tol)
            lab, _ = ndimage.label(inl, st)
            comp = lab == lab[i, j] if lab[i, j] else None
            if comp is not None and (best is None or comp.sum() > best[1].sum()):
                best = (c, comp)
        if best is None or best[1].sum() < min_cells:
            break
        c = fit(best[1])
        inl = remaining & (np.abs(Z - plane_z(c)) < tol)
        lab, _ = ndimage.label(inl, st)
        hits = np.unique(lab[best[1] & (lab > 0)])
        comp = np.isin(lab, hits) & (lab > 0)
        if comp.sum() < min_cells:
            comp = best[1]
        c = fit(comp)
        planes.append(c)
        label[comp] = len(planes)
        remaining &= ~comp
    if not planes:
        planes.append(fit(m))
        label[m] = 1
    # every cell of the footprint (and 2 m round it) takes its nearest face's label
    ext = P.mask(poly.buffer(2.0))

    def spread(lab):
        _, near = ndimage.distance_transform_edt(lab == 0, return_indices=True)
        return np.where(ext, lab[tuple(near)], 0)
    label = spread(label)
    # merge faces that meet within 0.5 m along their common edge; fold faces under 20 m2 into a neighbour
    for _ in range(3):
        changed = False
        ids = [i for i in np.unique(label[m]) if i > 0]
        for i in ids:
            mi = (label == i) & m
            if not mi.any():
                continue
            ring_ = ndimage.binary_dilation(mi, st) & ~mi & m
            for j in np.unique(label[ring_]):
                if j <= 0 or j == i:
                    continue
                edge = ring_ & (label == j)
                gap = np.abs(plane_z(planes[i - 1])[edge] - plane_z(planes[j - 1])[edge])
                if np.median(gap) < 0.5 or mi.sum() < 20:
                    both = ((label == i) | (label == j)) & m
                    label[label == i] = j
                    planes[j - 1] = fit(both)
                    changed = True
                    break
        if not changed:
            break
    # majority filter: the face covering most of each 5 x 5 m window
    ids = [i for i in np.unique(label) if i > 0]
    if len(ids) > 1:
        votes = np.stack([ndimage.uniform_filter((label == i).astype(float), 5) for i in ids])
        label = np.where(ext, np.asarray(ids)[np.argmax(votes, 0)], 0)
    pieces, pl = [], []
    for geom, v in shapes(label.astype(np.int32), mask=label > 0, transform=P.tr):
        pieces.append(shape(geom))
        pl.append(int(v))
    if len(pieces) > 1:
        pieces = list(shapely.coverage_simplify(pieces, 2.0))
    else:
        pieces = [poly]
    out = []
    for g, v in zip(pieces, pl):
        g = g.buffer(0).intersection(poly)
        for p in polys(g):
            if p.area > 0.5:
                c = planes[v - 1]
                out.append((p, (float(c[0]), float(c[1]), float(c[2]), e0, n0)))
    return out


def plane_at(pl, e, n):
    z0, de, dn, e0, n0 = pl
    return z0 + de * (np.asarray(e) - e0) + dn * (np.asarray(n) - n0)


def ring_walls(poly, bottom, top, colour, step=1.0):
    """Vertical walls round every ring of poly (faces outward). bottom/top(e, n) -> Godot y;
    colour(a, b, lo_a, lo_b, hi_a, hi_b) -> [(lo_a, lo_b, hi_a, hi_b, rgba (m, 4))] bands per segment."""
    parts = []
    poly = orient(poly, sign=1.0)
    for ring in [poly.exterior] + list(poly.interiors):
        r = np.asarray(shapely.segmentize(ring, step).coords)[:, :2]
        a, b = r[:-1], r[1:]
        la, lb = bottom(a[:, 0], a[:, 1]), bottom(b[:, 0], b[:, 1])
        ya, yb = top(a[:, 0], a[:, 1]), top(b[:, 0], b[:, 1])
        for lo_a, lo_b, hi_a, hi_b, c in colour(a, b, la, lb, ya, yb):
            ok = (hi_a > lo_a + 1e-3) | (hi_b > lo_b + 1e-3)
            if not ok.any():
                continue
            m = ok.sum()
            q = np.empty((m, 4, 3))
            q[:, 0] = np.column_stack([gx(a[ok, 0]), lo_a[ok], gz(a[ok, 1])])
            q[:, 1] = np.column_stack([gx(b[ok, 0]), lo_b[ok], gz(b[ok, 1])])
            q[:, 2] = np.column_stack([gx(b[ok, 0]), hi_b[ok], gz(b[ok, 1])])
            q[:, 3] = np.column_stack([gx(a[ok, 0]), hi_a[ok], gz(a[ok, 1])])
            idx = np.arange(m)[:, None] * 4
            F = np.vstack([np.hstack([idx, idx + 1, idx + 2]), np.hstack([idx, idx + 2, idx + 3])])
            c = np.broadcast_to(np.asarray(c, float), (len(a), 4))[ok]
            parts.append((q.reshape(-1, 3), F, np.repeat(c, 4, axis=0)))
    return parts


class Bands:
    """Wall colour bands in Godot metres above the engine street (engine_y of the DEM at the wall):
    spec [(top of band above the street, rgba), ...]; the last band runs to the roof."""

    def __init__(self, spec, M, outline=None):
        self.spec, self.M, self.outline = spec, M, outline

    def __call__(self, a, b, la, lb, ya, yb):
        ga, gb = self.M.gy(*a.T), self.M.gy(*b.T)
        if self.outline is not None:            # steps between roof faces: plain wall, no street bands
            mid = (a + b) / 2
            inner = shapely.distance(self.outline, shapely.points(mid)) > 0.6
            ga = np.where(inner, -1e4, ga)
            gb = np.where(inner, -1e4, gb)
            top = np.array(self.spec[-1][1], float)
            step = np.where(inner[:, None], np.array([*top[:3], 0.0]), top)
        out, lo = [], (la, lb)
        for i, (h, rgba) in enumerate(self.spec):
            hi = (ya, yb) if i == len(self.spec) - 1 else (np.clip(ga + h, lo[0], ya), np.clip(gb + h, lo[1], yb))
            out.append((lo[0], lo[1], hi[0], hi[1], step if (self.outline is not None and i == len(self.spec) - 1) else rgba))
            lo = hi
        return out


# Facade colours (sRGB, A = building.gdshader window style) from photographs and NAIP.
BRICK = (148, 74, 56, 128)
CREAM = (222, 212, 186, 128)
GREEN = (46, 92, 70, 0)
SHADE = (70, 62, 54, 0)      # the dark open fronts of the arcades and stalls
STYLE = {
    "fish_corner": [(4.2, SHADE), (99, (214, 206, 184, 0))],
    "leland": [(4.2, SHADE), (99, (212, 200, 170, 128))],
    "main_arcade": [(4.2, SHADE), (99, (216, 208, 188, 128))],
    "arcade_front": [(4.2, SHADE), (99, (216, 208, 188, 0))],
    "north_arcade": [(4.2, SHADE), (99, (216, 208, 188, 128))],
    "triangle": [(4.0, SHADE), (99, (140, 72, 58, 128))],
    "soames_dunn": [(4.0, (60, 52, 44, 0)), (99, (214, 204, 178, 128))],
    "corner_market": [(4.2, (58, 64, 52, 0)), (99, BRICK)],
    "sanitary": [(4.2, SHADE), (99, (228, 222, 204, 128))],
    "economy": [(4.2, (58, 56, 50, 0)), (99, CREAM)],
    "lasalle": [(4.2, (58, 56, 50, 0)), (99, (226, 220, 204, 128))],
    "first_pine": [(4.2, (58, 56, 50, 0)), (99, (150, 82, 62, 128))],
    "canopy": [(99, GREEN)],
    "marketfront": [(4.0, (150, 92, 62, 0)), (99, (204, 202, 196, 128))],
    "heritage": [(3.0, (168, 46, 40, 0)), (99, (58, 60, 62, 0))],
}


# --------------------------------------------------------------- solids ------

def godot(M, e, n, z):
    return np.column_stack([gx(np.asarray(e, float)), M.y(e, n, z), gz(np.asarray(n, float))])


def enu_dir(d):
    """Godot direction of an east/north/up vector (the mappings here are near-identity shears)."""
    d = np.asarray(d, float)
    return np.array([d[..., 0], d[..., 2], -d[..., 1]]).T if d.ndim > 1 else np.array([d[0], d[2], -d[1]])


class Frame:
    """A vertical plane in true metres: origin (e, n, z), U horizontal along it, W its normal
    (horizontal, toward the viewer), V up. Points are (u, v, w)."""

    def __init__(self, origin, U):
        self.o = np.asarray(origin, float)
        U = np.asarray(U, float)
        self.U = U / np.linalg.norm(U)
        self.W = np.array([-self.U[1], self.U[0]])     # U rotated +90: the viewer's side when U runs to their right
        self.W = -self.W

    def enu(self, u, v, w):
        u, v, w = (np.asarray(a, float) for a in (u, v, w))
        e = self.o[0] + u * self.U[0] + w * self.W[0]
        n = self.o[1] + u * self.U[1] + w * self.W[1]
        return e, n, self.o[2] + v


def extrude(M, fr, poly, w0, w1, front, back=None, side=None):
    """Closed slab of a (u, v) polygon (holes allowed) between w0 < w1 of frame fr: front face at w1
    (faces the viewer), back face at w0, side walls; every face outward."""
    back = front if back is None else back
    side = front if side is None else side
    poly = orient(poly, sign=1.0)
    T = triangulate(poly)
    if not len(T):
        return []
    parts = []
    Wd = enu_dir(np.array([fr.W[0], fr.W[1], 0.0]))
    for w, rgb, sgn in ((w1, front, 1.0), (w0, back, -1.0)):
        e, n, z = fr.enu(T[..., 0].ravel(), T[..., 1].ravel(), np.full(T.shape[0] * 3, w))
        V = godot(M, e, n, z)
        F = oriented(V, np.arange(len(V)).reshape(-1, 3), sgn * Wd)
        parts.append((V, F, np.tile(rgb, (len(V), 1))))
    for ring in [poly.exterior] + list(poly.interiors):
        r = np.asarray(ring.coords)
        a, b = r[:-1], r[1:]
        m = len(a)
        out2 = np.column_stack([b[:, 1] - a[:, 1], -(b[:, 0] - a[:, 0])])     # right of a->b: outward (CCW shell, CW holes)
        q = np.empty((m, 4, 3))
        for j, (p, w) in enumerate(((a, w0), (b, w0), (b, w1), (a, w1))):
            e, n, z = fr.enu(p[:, 0], p[:, 1], np.full(m, w))
            q[:, j] = godot(M, e, n, z)
        oe = out2[:, 0] * fr.U[0]
        on = out2[:, 0] * fr.U[1]
        want = np.column_stack([oe, out2[:, 1], -on])
        V = q.reshape(-1, 3)
        idx = np.arange(m)[:, None] * 4
        F = np.vstack([np.hstack([idx, idx + 1, idx + 2]), np.hstack([idx, idx + 2, idx + 3])])
        F = oriented(V, F, np.vstack([want, want]))
        parts.append((V, F, np.tile(side, (len(V), 1))))
    return parts


def bar(p0, p1, w, rgb, depth=None):
    V, F = beam(p0, p1, w, depth)
    return V, F, np.tile(rgb, (len(V), 1))


def text_polys(text, height, width=None, stretch=0.82):
    """Letters of `text` (DejaVu Sans Bold) as shapely polygons with holes, cap height `height` m,
    baseline at v = 0 from u = 0; squeezed to `width` m if given, else by `stretch`."""
    import os
    os.environ.setdefault("MPLCONFIGDIR", str(ROOT / ".tools" / "mpl"))
    from matplotlib.font_manager import FontProperties
    from matplotlib.textpath import TextPath
    fp = FontProperties(family="DejaVu Sans", weight="bold")
    cap = TextPath((0, 0), "H", size=1.0, prop=fp).vertices[:, 1].max()
    out = []
    tp = TextPath((0, 0), text, size=1.0, prop=fp)
    rings = [Polygon(p) for p in tp.to_polygons(closed_only=True) if len(p) >= 4]
    rings = [r.buffer(0) for r in rings if r.area > 1e-5]
    shells = []
    for i, r in enumerate(rings):
        depth = sum(1 for j, o in enumerate(rings) if j != i and o.area > r.area and o.contains(r.representative_point()))
        shells.append((depth, r))
    glyphs = []
    for d, r in shells:
        if d % 2 == 0:
            holes = [h for dd, h in shells if dd == d + 1 and r.contains(h.representative_point())]
            g = r
            for h in holes:
                g = g.difference(h)
            glyphs.append(g)
    allb = unary_union(glyphs).bounds
    sx = (width / (allb[2] - allb[0])) if width else stretch * height / cap
    sy = height / cap
    for g in glyphs:
        g = shapely.affinity.affine_transform(g, [sx, 0, 0, sy, -allb[0] * sx, 0])
        out += polys(g)
    return out


def building(M, poly, style, hole=None):
    """One rebuilt footprint: planar lidar roof faces (facade node: up faces render as snow, steps
    as blank wall) over walls from below the street. `hole`: lidar to ignore (the rooftop sign)."""
    P = Patch(poly.buffer(4).bounds, pad=4)                    # its own small lidar window (fast RANSAC)
    Z = roof_field(P, poly) if hole is None else roof_field(P, poly.difference(hole))
    spec = STYLE[style]
    wall_rgba = np.array(spec[-1][1], float)
    step_rgba = np.array([*wall_rgba[:3], 0.0])

    def roof_colour(e, n, z, slope):
        return np.broadcast_to(step_rgba, (len(e), 4))
    parts, faces = [], []
    for p in polys(poly):
        for piece, pl in roof_planes(P, p, Z):
            T = triangulate(piece)
            if not len(T):
                continue
            faces.append((piece, pl))
            c = piece.centroid
            if style in PAVILIONS and plane_at(pl, c.x, c.y) > M.G(c.x, c.y) + PAVILION_CLEAR:
                parts += pavilion(M, piece, pl, step_rgba)
                continue
            parts.append(surface(T, plane_at(pl, T[..., 0], T[..., 1]), M.y, roof_colour))
            parts += ring_walls(piece, lambda e, n: np.full(np.shape(e), M.ybot),
                                lambda e, n, pl=pl: M.y(e, n, plane_at(pl, e, n)), Bands(spec, M, p.exterior), step=4.0)
    return parts, faces


# Open at street level: MarketFront's covered pavilion and the North Arcade's market hall are roofs over
# stalls open to the plaza and Pike Place. Their roof faces this far over the street stand on posts.
PAVILIONS = {"marketfront", "north_arcade"}
PAVILION_CLEAR = 2.5
PAVILION_ROOF = 0.8             # m: the pavilion roof's depth
PAVILION_POST = (58, 60, 64, 0)
PAVILION_SOFFIT = (176, 170, 160, 0)
PLAZA_WALL = (150, 92, 62, 0)


DESIMONE = "415327716"           # OSM man_made=bridge: the Joe Desimone Bridge over Western Avenue


def desimone_bridge(M, bbox):
    """The Joe Desimone Bridge, the covered walkway from the North Arcade over Western Avenue to MarketFront's
    plaza (OSM has only its outline): a 1.2 m deck flush with Pike Place, under a roof at the lidar's
    height on posts, open to Western Avenue below."""
    mp = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["osm_way_id"], bbox=bbox).to_crs(CRS)
    poly = mp[mp.osm_way_id == DESIMONE].geometry
    if poly.empty:
        return []
    poly = poly.iloc[0]
    z = float(np.median(M.P.dsm[M.P.mask(poly.buffer(-0.5))]))
    deck = street_deck(M)

    def roof(e, n):
        return M.y(e, n, np.full(np.shape(e), z))

    def under(e, n):
        return M.y(e, n, np.full(np.shape(e), z - PAVILION_ROOF))
    parts = []
    for piece in polys(poly):
        parts += prism(piece, under, roof, PAVILION_SOFFIT, roof=(*SNOW, 0), floor=PAVILION_SOFFIT, step=4.0)
        parts += prism(piece, lambda e, n: deck(e, n) - 1.2, deck, PLAZA_WALL, roof=(*SNOW, 0),
                       floor=PAVILION_SOFFIT, step=4.0)
        ring = piece.buffer(-0.4).exterior if not piece.buffer(-0.4).is_empty else piece.exterior
        for t in np.arange(0.0, ring.length, 6.0):
            q = ring.interpolate(t)
            V, F = beam([gx(q.x), float(deck(q.x, q.y)), gz(q.y)], [gx(q.x), float(under(q.x, q.y)), gz(q.y)], 0.3)
            parts.append((V, F, np.tile(PAVILION_POST, (len(V), 1))))
    return parts


def street_deck(M):
    """Godot y of a deck flush with Pike Place: the street's bare earth at the nearest point on it, or
    the ground under the deck where that lies less than 1 m lower (the North Arcade's floor is up to
    0.7 m under the centreline, and a rider meets the deck's edge there); a deck over the lower
    levels (MarketFront's plaza, the Desimone Bridge over Western Avenue) keeps the street's level."""
    def deck(e, n):
        e, n = np.asarray(e, float), np.asarray(n, float)
        q = shapely.line_interpolate_point(M.street, shapely.line_locate_point(M.street, shapely.points(
            e.ravel(), n.ravel())))
        z = M.P.sample(M.ground, shapely.get_x(q), shapely.get_y(q))
        d = (engine_y(z, M.k) + 0.15).reshape(np.shape(e))
        g = engine_y(M.P.sample(M.ground, e, n), M.k) + 0.15
        return np.where(g > d - 1.0, np.minimum(d, g), d)
    return deck


def pavilion(M, piece, pl, roof_rgba):
    """MarketFront's covered market pavilion: the lidar roof face as a roof on posts every 8 m round its
    edge, over the plaza deck flush with Pike Place, so the plaza runs on under it as it does in
    reality."""
    def roof(e, n):
        return M.y(e, n, plane_at(pl, e, n))

    def under(e, n):
        return M.y(e, n, plane_at(pl, e, n) - PAVILION_ROOF)

    deck = street_deck(M)
    parts = prism(piece, under, roof, (*roof_rgba[:3], 0), roof=roof_rgba, floor=PAVILION_SOFFIT, step=4.0)
    parts += prism(piece, M.ybot, deck, PLAZA_WALL, roof=(*SNOW, 0), step=4.0)
    ring = piece.buffer(-0.6).exterior if not piece.buffer(-0.6).is_empty else piece.exterior
    for t in np.arange(0.0, ring.length, 8.0):
        q = ring.interpolate(t)
        V, F = beam([gx(q.x), float(deck(q.x, q.y)), gz(q.y)], [gx(q.x), float(under(q.x, q.y)), gz(q.y)], 0.35)
        parts.append((V, F, np.tile(PAVILION_POST, (len(V), 1))))
    return parts


CANOPY_FASCIA = (226, 220, 200, 0)
CANOPY_UNDER = (44, 84, 66, 0)
POST = (40, 78, 60)


def canopy(M, poly, others, depth=0.35):
    """A sidewalk canopy (OSM building=roof): a slab at the lidar's height, posts every 6 m along
    its free edges where it stands under 7 m."""
    P = M.P
    m = P.mask(poly)
    z0 = float(np.median(P.dsm[m])) if m.sum() else float(np.median(P.dsm[P.mask(poly.buffer(0.7))]))
    c = poly.centroid
    parts, posts = [], []
    for piece, pl in [(p, (z0, 0.0, 0.0, c.x, c.y)) for p in polys(poly)]:
        T = triangulate(piece)
        if not len(T):
            continue
        top = plane_at(pl, T[..., 0], T[..., 1])
        parts.append(surface(T, top, M.y, lambda e, n, z, s: np.broadcast_to(np.array(CANOPY_FASCIA, float), (len(e), 4))))
        parts.append(surface(T, top - depth, M.y, lambda e, n, z, s: np.broadcast_to(np.array(CANOPY_UNDER, float), (len(e), 4)),
                             down=True))
        parts += ring_walls(piece, lambda e, n, pl=pl: M.y(e, n, plane_at(pl, e, n) - depth),
                            lambda e, n, pl=pl: M.y(e, n, plane_at(pl, e, n)), lambda *a: [(*a[2:], CANOPY_FASCIA)], step=50)
        ring = piece.exterior
        for t in np.arange(2.0, ring.length - 1.0, 6.0):
            q = ring.interpolate(t)
            if others is not None and others.distance(q) < 1.2:
                continue
            q = Point(*(np.asarray(q.coords[0]) + 0.35 * (np.asarray(piece.centroid.coords[0]) - q.coords[0])
                        / max(piece.centroid.distance(q), 1e-6)))
            zt = float(plane_at(pl, q.x, q.y)) - depth
            g = float(M.gy(q.x, q.y))
            yt = float(M.y(q.x, q.y, zt))
            if yt - g < 7.0:
                posts.append(bar([gx(q.x), g - 0.5, gz(q.y)], [gx(q.x), yt, gz(q.y)], 0.2, POST))
    return parts, posts


# ----------------------------------------------------------------- signs -----
# The 1927 "PUBLIC MARKET CENTER" sign and clock on the Main Arcade's south end, facing up Pike
# Street. Its place, height and width come from its own lidar returns (OSM building:part on
# way 231357660); the layout of the rows and the clock from photographs (Commons: "Public Market
# Center sign at Pike Place", the 1975 view through the sign, the back of the sign), in fractions
# of a 14.7 m x 9.5 m frame: (text, cap height, baseline, left, right) in metres of that frame.
SIGN_REF = (14.7, 9.5)
SIGN_ROWS = [("CENTER", 2.2, 0.15, 2.0, 12.4), ("MARKET", 2.75, 3.1, 0.0, 10.6), ("PUBLIC", 2.45, 7.0, 2.6, 12.0)]
SIGN_CLOCK = (12.6, 4.9, 2.1)          # centre u, v and radius
SIGN_POSTS = (0.7, 8.0, 13.5)
SIGN_RED, SIGN_RED_SIDE = (200, 36, 38), (150, 26, 30)
STEEL = (38, 40, 44)
CLOCK_FACE, CLOCK_RIM = (240, 238, 230), (34, 46, 96)


def sign_frame(M, b, outline_faces):
    """Frame of the rooftop sign from its lidar band: axis (PCA of the cells within 2 m of the
    top), centre, length, top; the base is the roof under it."""
    P = M.P
    part = b[(b.osm_way_id == "231357660") & b.is_part].geometry.iloc[0]
    m = P.mask(part.buffer(1.5))
    top = float(np.percentile(P.dsm[m], 98))
    E, N = P.centres()
    band = m & (P.dsm > top - 2.0)
    pts = np.column_stack([E[band], N[band]])
    c = pts.mean(0)
    w, vec = np.linalg.eigh(np.cov((pts - c).T))
    U = vec[:, 1]
    t = (pts - c) @ U
    length = float(t.max() - t.min() + 1.0)
    c = c + U * (t.max() + t.min()) / 2
    toward = np.array([549604.0, 5273037.0]) - c                  # Pike Street at First Avenue
    Wn = np.array([U[1], -U[0]])
    if Wn @ toward < 0:
        U = -U
    # the roof the sign stands on: the lidar 1.5-4 m behind it, along its length
    Wn = np.array([U[1], -U[0]])
    du, dw = (E - c[0]) * U[0] + (N - c[1]) * U[1], (E - c[0]) * Wn[0] + (N - c[1]) * Wn[1]
    behind = (np.abs(du) < length / 2 - 1.0) & (dw < -1.5) & (dw > -4.0)
    base = float(np.median(P.dsm[behind]))
    fr = Frame((c[0] - U[0] * length / 2, c[1] - U[1] * length / 2, base), U)
    return fr, length, top - base, part


def clock(M, fr, uc, vc, r, w0, hour=2.0, minute=0.0):
    """The sign's clock: a disc with a dark rim, red numerals and hands (set to 2:00, the renders' sun time)."""
    parts = []
    disc = Point(uc, vc).buffer(r, quad_segs=12)
    parts += extrude(M, fr, disc, w0, w0 + 0.5, CLOCK_FACE, STEEL, CLOCK_RIM)
    rim = disc.difference(Point(uc, vc).buffer(r - 0.22, quad_segs=12))
    parts += extrude(M, fr, rim, w0 + 0.5, w0 + 0.58, CLOCK_RIM)
    for i in range(1, 13):
        a = math.radians(90 - 30 * i)
        for g in text_polys(str(i), 0.42, stretch=0.9):
            gb = g.bounds
            g = shapely.affinity.translate(g, uc + (r - 0.62) * math.cos(a) - (gb[0] + gb[2]) / 2,
                                           vc + (r - 0.62) * math.sin(a) - (gb[1] + gb[3]) / 2)
            parts += extrude(M, fr, g, w0 + 0.5, w0 + 0.56, SIGN_RED)
    for ang, L, wd, dw in ((90 - 30 * (hour + minute / 60), 1.15, 0.2, 0.58), (90 - 6 * minute, 1.6, 0.13, 0.62)):
        a = math.radians(ang)
        d = np.array([math.cos(a), math.sin(a)])
        nrm = np.array([-d[1], d[0]]) * wd / 2
        p0, p1 = np.array([uc, vc]) - d * 0.25, np.array([uc, vc]) + d * L
        hand = Polygon([p0 - nrm, p1 - nrm * 0.4, p1 + nrm * 0.4, p0 + nrm])
        parts += extrude(M, fr, hand, w0 + 0.5, w0 + dw + 0.04, SIGN_RED)
    return parts


def market_sign(M, b, outline_faces):
    fr, L, H, part = sign_frame(M, b, outline_faces)
    su, sv = L / SIGN_REF[0], H / SIGN_REF[1]
    parts = []
    for text, h, base, u0, u1 in SIGN_ROWS:
        for g in text_polys(text, h * sv, (u1 - u0) * su):
            g = shapely.affinity.translate(g, u0 * su, base * sv)
            parts += extrude(M, fr, g, 0.0, 0.4, SIGN_RED, SIGN_RED_SIDE, SIGN_RED_SIDE)
    uc, vc, r = SIGN_CLOCK
    parts += clock(M, fr, uc * su, vc * sv, r * min(su, sv), 0.0)

    def P3(u, v, w):
        e, n, z = fr.enu(u, v, w)
        return godot(M, [e], [n], [z])[0]
    beams = []
    for v in (0.0, 2.55 * sv, 3.0 * sv, 5.95 * sv, 6.9 * sv, H - 0.1):
        beams.append(bar(P3(0.2, v, -0.25), P3(L - 0.2, v, -0.25), 0.22, STEEL))
    for u in SIGN_POSTS:
        u = u * su
        beams.append(bar(P3(u, -0.3, -0.25), P3(u, H, -0.25), 0.3, STEEL))
        beams.append(bar(P3(u, H * 0.8, -0.35), P3(u, -0.3, -3.0), 0.25, STEEL))      # back strut to the roof
        beams.append(bar(P3(u, -0.2, -0.25), P3(u, -0.2, -3.0), 0.25, STEEL))
    us = [p * su for p in SIGN_POSTS]
    for ua, ub in zip(us[:-1], us[1:]):
        for v0, v1 in ((0.0, 3.0 * sv), (3.0 * sv, 6.9 * sv), (6.9 * sv, H - 0.1)):
            beams.append(bar(P3(ua, v0, -0.3), P3(ub, v1, -0.3), 0.14, STEEL))
    return parts + beams, fr, L, H


def board(M, fr, u0, width, v0, height, text, face, letters, text_h, depth=0.3):
    """A flat signboard on frame fr with raised letters on its front."""
    parts = extrude(M, fr, Polygon([(u0, v0), (u0 + width, v0), (u0 + width, v0 + height), (u0, v0 + height)]),
                    0.0, depth, face, (60, 64, 58), face)
    tw = min(width - 0.8, len(text) * text_h * 0.62)
    for g in text_polys(text, text_h, tw):
        g = shapely.affinity.translate(g, u0 + (width - tw) / 2, v0 + (height - text_h) / 2)
        parts += extrude(M, fr, g, depth, depth + 0.06, letters)
    return parts


def facing_edge(poly, direction, min_len=5.0, cos_min=0.8):
    """The longest exterior edge of poly whose outward normal is within ~37 deg of `direction` (e, n)."""
    poly = orient(poly.simplify(0.5), sign=1.0)
    r = np.asarray(poly.exterior.coords)
    direction = np.asarray(direction, float) / np.linalg.norm(direction)
    best = None
    for a, b_ in zip(r[:-1], r[1:]):
        d = b_ - a
        L = np.linalg.norm(d)
        if L < min_len:
            continue
        out = np.array([d[1], -d[0]]) / L
        if out @ direction > cos_min and (best is None or L > best[2]):
            best = (a, b_, L)
    return best


RACHEL = (126, 92, 60)


def rachel(M, e, n):
    """Rachel, Georgia Gerber's 1986 bronze piggy bank (550 lb), at her OSM point: about 1.2 m long and
    0.75 m tall on a low brick plinth; body, head, snout, ears and legs as closed low-poly solids."""
    import statues
    g = float(M.P.sample(M.ground, e, n))
    yg = engine_y(g, M.k)
    fwd = np.array([math.sin(math.radians(63.0)), math.cos(math.radians(63.0))])   # she faces up Pike Street

    def place(V):
        V = np.asarray(V, float)
        x, y, z = V[:, 0], V[:, 1], V[:, 2]                      # body frame: x right, y up, z forward
        right = np.array([fwd[1], -fwd[0]])
        en = np.array([e, n]) + np.outer(z, fwd) + np.outer(x, right)
        return np.column_stack([gx(en[:, 0]), yg + y, gz(en[:, 1])])
    parts = []
    plinth = Point(e, n).buffer(0.9, quad_segs=3)
    T = triangulate(plinth)
    parts.append(surface(T, np.full(T.shape[:2], 0.0), lambda ee, nn, z: yg + 0.35 + z, lambda *a: np.array([150, 80, 62])))
    parts += ring_walls(plinth, lambda ee, nn: np.full(np.shape(ee), yg - 0.4), lambda ee, nn: np.full(np.shape(ee), yg + 0.35),
                        lambda *a: [(*a[2:], (150, 80, 62, 255))], step=50)
    for c, r, st in (((0, 0.75, 0.0), 0.36, (1.0, 0.95, 1.55)), ((0, 0.86, 0.55), 0.24, (1.0, 1.0, 1.0)),
                     ((0, 0.83, 0.8), 0.1, (1.0, 0.9, 0.6))):
        V, F = statues.ball(c, r, seg=10, rows=6, stretch=st)
        parts.append((place(V), F, np.tile(RACHEL, (len(V), 1))))
    for sx in (-1, 1):
        V, F = statues.ball((0.13 * sx, 1.08, 0.5), 0.07, seg=6, rows=3, stretch=(1.0, 1.4, 0.6))
        parts.append((place(V), F, np.tile(RACHEL, (len(V), 1))))
        for sz in (-0.33, 0.33):
            V, F = statues.tube((0.18 * sx, 0.35, sz), (0.18 * sx, 0.62, sz), 0.08, 0.09, seg=6)
            parts.append((place(V), F, np.tile(RACHEL, (len(V), 1))))
    return parts


# ----------------------------------------------------------------- models ----

def model(b, ids, line, k, tower_scale, G=None):
    rows = b[b.osm_way_id.isin(list(ids))]
    area = unary_union(list(rows.geometry))
    P = Patch(area.buffer(30).bounds)
    if G is None:
        G = street_plane(P, line, area.buffer(25))
    M = Mapping(P, area, G, k, tower_scale)
    M.street = line
    solid = unary_union([g for wid, g in zip(rows.osm_way_id, rows.geometry) if ids[wid] != "canopy"])
    fac, paint, faces = [], [], {}
    sign_hole = None
    if "231357660" in ids:
        sign_hole = rows[(rows.osm_way_id == "231357660") & rows.is_part].geometry.iloc[0].buffer(1.5)
    for wid, geom, part in zip(rows.osm_way_id, rows.geometry, rows.is_part):
        if part and wid == "231357660":
            continue                                    # the sign's lidar band: rebuilt as the sign
        if ids[wid] == "canopy":
            p, posts = canopy(M, geom, solid)
            fac += p
            paint += posts
        else:
            p, f = building(M, geom, ids[wid], hole=sign_hole if wid == "231357660" else None)
            fac += p
            faces[wid] = f
    return M, area, rows, fac, paint, faces


def street_canopy(M, poly, street, depth=2.4, h=3.7):
    """A sidewalk canopy along the edges of poly that face `street` (within 10 m): slab h m over the
    street, `depth` m deep, cream fascia, green underside and posts at its outer edge every 4 m."""
    fac, posts = [], []
    poly = orient(poly.simplify(0.5), sign=1.0)
    r = np.asarray(poly.exterior.coords)
    for a, b_ in zip(r[:-1], r[1:]):
        d = b_ - a
        L = np.linalg.norm(d)
        if L < 4.0:
            continue
        out = np.array([d[1], -d[0]]) / L
        mid = Point(*(a + b_) / 2)
        q = street.interpolate(street.project(mid))
        to = np.array([q.x - mid.x, q.y - mid.y])
        if mid.distance(q) > 10.0 or to @ out < 0.6 * np.linalg.norm(to):
            continue
        slab = Polygon([a, b_, b_ + out * depth, a + out * depth])
        g = float(np.median(M.gy(*np.column_stack([a, b_, (a + b_) / 2 + out * depth]))))
        fac += prism(slab, g + h, g + h + 0.4, CANOPY_FASCIA, roof=CANOPY_FASCIA, step=50.0)
        T = triangulate(slab)
        V = np.stack([gx(T[..., 0]), np.full(T.shape[:2], g + h), gz(T[..., 1])], -1).reshape(-1, 3)
        fac.append((V, oriented(V, np.arange(len(V)).reshape(-1, 3), np.array([0, -1.0, 0])),
                    np.tile(CANOPY_UNDER, (len(V), 1))))
        for t in np.arange(1.0, L - 0.5, 4.0):
            pt = a + d / L * t + out * (depth - 0.3)
            gp = float(M.gy(pt[0], pt[1]))
            posts.append(bar([gx(pt[0]), gp - 0.5, gz(pt[1])], [gx(pt[0]), g + h, gz(pt[1])], 0.28, POST))
    return fac, posts


def west_details(M, b, faces):
    """The rooftop sign, the FARMERS MARKET board under it on the arcade front, MEET THE PRODUCER on
    the Leland Hotel's parapet and Rachel."""
    parts, fr, L, H = market_sign(M, b, faces["231357660"])
    out = {"sign_width_m": round(L, 2), "sign_height_m": round(H, 2), "sign_base_m": round(float(fr.o[2]), 2),
           "sign_facing_deg": round(float(np.degrees(np.arctan2(fr.W[0], fr.W[1]))) % 360, 1)}
    ne = np.array([math.sin(math.radians(45.0)), math.cos(math.radians(45.0))])
    # FARMERS MARKET: on the parapet of the arcade front (way 1275882970) facing Pike Place, from
    # the sign's north end; 11 m x 1.7 m, red letters on cream in a green frame (photographs)
    front = b[b.osm_way_id == "1275882970"].geometry.iloc[0]
    rr = np.asarray(front.minimum_rotated_rectangle.exterior.coords)[:4]
    sides = sorted([(rr[i], rr[(i + 1) % 4]) for i in range(4)], key=lambda s_: -np.linalg.norm(s_[1] - s_[0]))[:2]
    a, bb = max(sides, key=lambda s_: ((s_[0] + s_[1]) / 2) @ ne)        # the long side toward Pike Place
    d = (bb - a) / np.linalg.norm(bb - a)
    if np.array([d[1], -d[0]]) @ ne < 0:
        a, bb, d = bb, a, -d
    start = np.asarray(fr.o[:2]) + fr.U * L                           # the sign's north end
    p0 = a + d * float((start - a) @ d)
    g = float(M.P.sample(M.ground, p0[0], p0[1]))
    fm = Frame((p0[0], p0[1], g), d)
    fm.o[:2] = fm.o[:2] + fm.W * 0.15
    parts += board(M, fm, 0.4, 11.0, 4.0, 1.7, "FARMERS MARKET", (236, 230, 214), (196, 34, 36), 0.95)
    parts += extrude(M, fm, Polygon([(0.25, 3.85), (11.55, 3.85), (11.55, 5.85), (0.25, 5.85)]), -0.05, 0.25,
                     (46, 90, 70))
    out["farmers_market_board_m"] = [11.0, 1.7]
    # MEET THE PRODUCER on the Leland Hotel's parapet, facing up Pike Street like the big sign
    leland = b[b.osm_way_id == "1271653800"].geometry.iloc[0]
    edge = facing_edge(leland, fr.W, cos_min=0.6)
    if edge is not None:
        a, bb, Le = edge
        d = (bb - a) / Le
        if np.array([d[1], -d[0]]) @ fr.W < 0:
            a, bb, d = bb, a, -d
        strip = LineString([a, bb]).buffer(2.0)
        zs = [float(plane_at(pl, *np.asarray(piece.intersection(strip).centroid.coords[0])))
              for piece, pl in faces["1271653800"] if piece.intersection(strip).area > 4.0]
        zr = max(zs) if zs else float(np.percentile(M.P.dsm[M.P.mask(leland)], 90))
        mp = Frame((a[0], a[1], zr - 0.2), d)
        mp.o[:2] = mp.o[:2] + mp.W * 0.1
        wdt = min(Le - 1.0, 17.0)
        parts += board(M, mp, (Le - wdt) / 2, wdt, 0.0, 1.7, "MEET THE PRODUCER", (42, 92, 74), (236, 232, 214), 1.0)
        out["meet_the_producer_board_m"] = [round(float(wdt), 1), 1.7]
    parts += rachel(M, 549558.6, 5273013.0)
    fac = []
    na = b[b.osm_way_id == "231357659"].geometry.iloc[0]
    for p in polys(na):
        f_, posts = street_canopy(M, p, M.street)
        fac += f_
        parts += posts
    return parts, out, fac


# ------------------------------------------------- Overlook Walk, Ocean Pavilion --
# Both opened in 2024, after the 2021 lidar (which shows the cleared Elliott Way / Alaskan Way
# work site there), so they are built from OSM footprints, published facts and photographs.
PAVILION_H = 15.24          # 50 ft, LMN Architects' project data
CEDAR = (178, 120, 82, 0)    # Alaskan yellow cedar slats (weathered, from photographs)
METAL = (74, 76, 78, 0)      # dark corrugated metal panels on the land side
GLASS = (62, 82, 98, 255)
CONCRETE = (212, 212, 206)
WALK_DECK = SNOW
RAIL = (186, 192, 196)
SHRUB = (52, 74, 56)
BENCH = (196, 160, 116)
OSM_PAVILION = "Seattle Aquarium relation 16051213, its third part (the Ocean Pavilion; the others are Piers 59 and 60)"


def osm_polys(bbox):
    mp = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", bbox=bbox,
                       columns=["osm_id", "osm_way_id", "name", "man_made", "tourism"]).to_crs(CRS)
    walk = mp[mp.osm_way_id == "1256939020"].geometry.iloc[0]
    aq = mp[mp.osm_id == "16051213"].geometry.iloc[0]
    pav = max((p for p in aq.geoms if p.centroid.y > 5272920 and p.centroid.x > 549370), key=lambda p: p.area)
    canopy_ = mp[mp.osm_way_id == "1256939000"].geometry.iloc[0]
    kiosk = mp[mp.osm_way_id == "1256939013"].geometry.iloc[0]
    return max(polys(walk), key=lambda p: p.area), pav, max(polys(canopy_), key=lambda p: p.area), \
        max(polys(kiosk), key=lambda p: p.area)


def dem_patch(poly):
    P = Patch(poly.buffer(15).bounds, pad=10)
    dem = np.where(P.dem == NODATA, np.nan, P.dem)
    return P, fill_nearest(np.nan_to_num(dem, nan=0.0), np.isfinite(dem))


def ocean_pavilion(pav, k):
    """The Ocean Pavilion (LMN Architects, opened 29 Aug 2024): its OSM footprint at 50 ft on the
    engine ground; cedar on the curved water side, dark metal on the land side, the glass
    south end with the white SEATTLE AQUARIUM letters, the glass lift tower, a railed roof (the
    Overlook Walk's last terrace), snow on top."""
    P, dem = dem_patch(pav)
    g = float(np.median(P.sample(dem, *np.asarray(pav.exterior.coords).T)))
    yb = engine_y(g, k)
    yt = yb + PAVILION_H

    def skin(out, *_):
        brg = (np.degrees(np.arctan2(out[:, 0], out[:, 1])) + 360) % 360
        c = np.where(((brg > 135) & (brg < 215))[:, None], np.array(GLASS, float),
                     np.where(((brg >= 215) | (brg < 10))[:, None], np.array(CEDAR, float), np.array(METAL, float)))
        return c
    # the glass box cantilevers 2.5 m over a dark, recessed entrance 5 m tall at the south end
    south_box = shapely.box(549380.0, 5272900.0, 549432.0, 5272937.0)
    lower = unary_union([pav.difference(south_box), pav.intersection(south_box).buffer(-2.5)])
    fac = []
    for p in polys(lower):
        fac += prism(p, yb - 2.0, yb + 5.0, skin, roof=None, step=50.0)
    fac += prism(pav, yb + 5.0, yt, skin, roof=(*SNOW, 0), step=50.0)
    over = pav.difference(lower)
    T = triangulate(over) if not over.is_empty and over.geom_type == "Polygon" else \
        np.concatenate([triangulate(q) for q in polys(over)]) if not over.is_empty else np.zeros((0, 3, 2))
    if len(T):
        V = np.stack([gx(T[..., 0]), np.full(T.shape[:2], yb + 5.0), gz(T[..., 1])], -1).reshape(-1, 3)
        fac.append((V, oriented(V, np.arange(len(V)).reshape(-1, 3), np.array([0, -1.0, 0])),
                    np.tile((44, 46, 50, 0), (len(V), 1))))
    paint = []
    # the cantilevered glass box's dark undercroft at the south end: a recessed band 5 m tall
    south = Point(549405.0, 5272923.0)
    # lift tower at the south-east corner, 5 m over the roof
    tower = Point(549414.0, 5272934.0).buffer(2.6, cap_style="square")
    fac += prism(tower, yb - 1.0, yt + 5.0, GLASS, roof=(*SNOW, 0), step=50.0)
    # roof railing
    ring = np.asarray(pav.exterior.coords)
    for a, b_ in zip(ring[:-1], ring[1:]):
        paint.append(bar([gx(a[0]), yt + 0.55, gz(a[1])], [gx(b_[0]), yt + 0.55, gz(b_[1])], 0.08, RAIL, 1.1))
    # SEATTLE AQUARIUM on the south glass (white letters, from photographs)
    sides = [(a, b_) for a, b_ in zip(ring[:-1], ring[1:])]
    a, b_ = min(sides, key=lambda s_: Point(*(s_[0] + s_[1]) / 2).distance(south) - 0.01 * np.linalg.norm(s_[1] - s_[0]))
    d = (b_ - a) / np.linalg.norm(b_ - a)
    out = np.array([d[1], -d[0]])
    if out @ (np.array([south.x, south.y]) - np.asarray(pav.centroid.coords[0])) < 0:
        a, b_, d = b_, a, -d
    Lf = float(np.linalg.norm(b_ - a))

    class _M:                                       # a flat mapping for the letters: y = k g + height
        def y(self, e, n, z):
            return yb + np.asarray(z)
    fr = Frame((a[0], a[1], 0.0), d)
    fr.o[:2] = fr.o[:2] + fr.W * 0.05
    tw = min(Lf - 2.0, 13.0)
    for gl in text_polys("SEATTLE AQUARIUM", 0.75, tw, stretch=1.0):
        gl = shapely.affinity.translate(gl, (Lf - tw) / 2, 6.0)
        paint += extrude(_M(), fr, gl, 0.0, 0.08, (238, 240, 242))
    info = {"ground_m": round(g, 2), "height_m": PAVILION_H, "footprint_m2": round(pav.area),
            "length_m": round(float(max(np.linalg.norm(np.diff(np.asarray(pav.minimum_rotated_rectangle.exterior.coords)[:3], axis=0), axis=1))), 1)}
    return fac, paint, yt, info


def walk_profile(walk, y_north, y_south, z_north, ground, k):
    """Deck height along the walk: from MarketFront's terrace (north tip, true z_north) down to the
    Ocean Pavilion's roof (south bulb) at an even true grade, with 8 m landings at both ends. Like
    every structure the deck keeps its true clearance over the bare earth under its centreline
    (ground(e, n)), level across: y = E(g) + (z - g), plus a correction blending linearly to meet
    MarketFront and the pavilion roof (y_north, y_south) exactly."""
    guide = LineString([(549373.0, 5273090.0), (549384.0, 5273064.0), (549397.0, 5273038.0), (549411.0, 5273012.0),
                        (549402.0, 5272996.0)])
    T = guide.length
    (en, nn), (es, ns) = guide.coords[0], guide.coords[-1]
    gn, gs = float(ground(en, nn)), float(ground(es, ns))
    z_south = gs + (y_south - engine_y(gs, k))                       # the pavilion roof's true height
    d_north = y_north - (engine_y(gn, k) + z_north - gn)
    d_south = 0.0

    def y(e, n):
        t = shapely.line_locate_point(guide, shapely.points(np.asarray(e).ravel(), np.asarray(n).ravel()))
        f = np.clip((t - 8.0) / (T - 20.0), 0.0, 1.0)
        z = z_north + (z_south - z_north) * f
        q = shapely.line_interpolate_point(guide, t)          # the ground under the centreline: level across
        g = np.asarray(ground(shapely.get_x(q), shapely.get_y(q)), float)
        return (engine_y(g, k) + (z - g) + d_north * (1 - f) + d_south * f).reshape(np.shape(e))
    return y, guide


WALK_WALL = (150, 150, 144)       # the landform's board-formed concrete, in shade most of the day
WALK_PLANT = (70, 92, 72)         # the planted edge under the deck rail


def walk_sides(a, b_, la, lb, ya, yb):
    """The landform's sides: concrete, with the planting that spills over the deck edge in its top 4 m."""
    ma, mb = np.maximum(ya - 4.0, la), np.maximum(yb - 4.0, lb)
    return [(la, lb, ma, mb, (*WALK_WALL, 255)), (ma, mb, ya, yb, (*WALK_PLANT, 255))]


def overlook_walk(walk, pav, canopy_poly, kiosk, roads, y_north, y_south, z_north, k, marketfront=None):
    """The Overlook Walk (James Corner Field Operations / LMN, opened 4 Oct 2024): the OSM bridge
    polygon as a deck from MarketFront down to the Ocean Pavilion's roof; a solid planted landform
    over the bluff and a 1.5 m slab bridge over Elliott Way / Alaskan Way; glass rails, planting
    beds, the glass-roofed pavilion on white columns, the cafe kiosk, and the Salish Steps down
    to the Alaskan Way plaza."""
    if marketfront is not None:              # the deck laps 1 m onto MarketFront's terrace: no crack between them
        lap = walk.union(walk.buffer(1.0).intersection(marketfront)).buffer(0.6, join_style="mitre")
        walk = max(polys(lap.buffer(-0.6, join_style="mitre")), key=lambda q: q.area)
    P, dem = dem_patch(walk)
    yd, guide = walk_profile(walk, y_north, y_south, z_north, lambda e, n: P.sample(dem, e, n), k)

    def terrain(e, n):
        return engine_y(P.sample(dem, e, n), k)
    steps_zone = shapely.box(549355.0, 5272990.0, 549379.5, 5273012.0)
    steps = walk.intersection(steps_zone)
    deck_poly = walk.difference(steps_zone)
    bridge = deck_poly.intersection(roads)
    solid = deck_poly.difference(roads)
    paint = []
    for p in polys(solid):
        T = cells_over(p, 2.0)
        V = np.stack([gx(T[..., 0]), yd(T[..., 0], T[..., 1]), gz(T[..., 1])], -1).reshape(-1, 3)
        F = oriented(V, np.arange(len(V)).reshape(-1, 3), np.array([0, 1.0, 0]))
        paint.append((V, F, np.tile(WALK_DECK, (len(V), 1))))
        paint += ring_walls(p, lambda e, n: terrain(e, n) - 2.0, yd, walk_sides, step=3.0)
    for p in polys(bridge):
        T = cells_over(p, 2.0)
        V = np.stack([gx(T[..., 0]), yd(T[..., 0], T[..., 1]), gz(T[..., 1])], -1).reshape(-1, 3)
        F = oriented(V, np.arange(len(V)).reshape(-1, 3), np.array([0, 1.0, 0]))
        paint.append((V, F, np.tile(WALK_DECK, (len(V), 1))))
        V2 = V.copy()
        V2[:, 1] -= 1.5
        paint.append((V2, oriented(V2, np.arange(len(V2)).reshape(-1, 3), np.array([0, -1.0, 0])), np.tile(CONCRETE, (len(V2), 1))))
        paint += ring_walls(p, lambda e, n: yd(e, n) - 1.5, yd, lambda a, b_, la, lb, ya, yb: [(la, lb, ya, yb, (*CONCRETE, 255))],
                            step=3.0)
    # rails along the free edges (not against MarketFront, the garage or the pavilion)
    neighbours = unary_union([pav, canopy_poly, kiosk] + ([marketfront] if marketfront is not None else []))
    ring = np.asarray(shapely.segmentize(walk.exterior, 3.0).coords)
    for a, b_ in zip(ring[:-1], ring[1:]):
        mid = Point(*(a + b_) / 2)
        if neighbours.distance(mid) < 1.0 or steps_zone.contains(mid):
            continue
        ya, yb_ = float(yd(a[0], a[1])), float(yd(b_[0], b_[1]))
        paint.append(bar([gx(a[0]), ya + 0.55, gz(a[1])], [gx(b_[0]), yb_ + 0.55, gz(b_[1])], 0.08, RAIL, 1.1))
    # planting beds down the landform: snow-capped shrubs in raised beds (photographs)
    rng = np.random.default_rng(11)
    core = solid.buffer(-3.0)
    for t in np.arange(14.0, guide.length - 14.0, 9.0):
        c = guide.interpolate(t)
        for side in (-1, 1):
            q = Point(c.x + side * 4.0, c.y + side * 2.0)
            if not core.contains(q):
                continue
            bed = q.buffer(2.2 + rng.uniform(0, 0.8), quad_segs=3)
            y0 = float(yd(q.x, q.y))
            paint += prism(bed, y0 - 0.2, y0 + 0.5, (110, 112, 108), roof=SNOW, step=50.0)
            for j in range(3):
                s_ = Point(q.x + rng.uniform(-1.2, 1.2), q.y + rng.uniform(-1.2, 1.2))
                import statues
                V, F = statues.ball((0, 0, 0), 0.7, seg=6, rows=3, stretch=(1.0, 0.8, 1.0))
                V = V + np.array([gx(s_.x), y0 + 0.9, gz(s_.y)])
                col = np.where((V[:, 1] > y0 + 1.1)[:, None], np.array(SNOW, float), np.array(SHRUB, float))
                paint.append((V, F, col))
    # the pavilion: glass roof on white columns, 4.5 m over the deck
    yc = float(np.mean(yd(*np.asarray(canopy_poly.exterior.coords).T)))
    paint += prism(canopy_poly, yc + 4.3, yc + 4.7, (238, 240, 240), roof=SNOW, step=50.0)
    T = triangulate(canopy_poly)
    V = np.stack([gx(T[..., 0]), np.full(T.shape[:2], yc + 4.3), gz(T[..., 1])], -1).reshape(-1, 3)
    paint.append((V, oriented(V, np.arange(len(V)).reshape(-1, 3), np.array([0, -1.0, 0])), np.tile((200, 216, 222), (len(V), 1))))
    cr = canopy_poly.buffer(-1.0).exterior
    for t in np.arange(0, cr.length, 6.0):
        q = cr.interpolate(t)
        y0 = float(yd(q.x, q.y))
        paint.append(bar([gx(q.x), y0 - 0.1, gz(q.y)], [gx(q.x), yc + 4.35, gz(q.y)], 0.4, (240, 240, 238)))
    # the cafe kiosk
    yk = float(np.mean(yd(*np.asarray(kiosk.exterior.coords).T)))
    paint += prism(kiosk.buffer(-1.5), yk - 0.2, yk + 3.4, (60, 62, 66), roof=SNOW, step=50.0)
    # Salish Steps: timber seating steps down from the deck to the Alaskan Way plaza, descending west
    if not steps.is_empty:
        x0, x1 = steps.bounds[0], steps.bounds[2]
        top_y = float(np.max(yd(np.array([x1]), np.array([steps.centroid.y]))))
        bot_y = float(np.min(terrain(*np.asarray(steps.exterior.coords if hasattr(steps, "exterior") else
                                                 max(polys(steps), key=lambda p: p.area).exterior.coords).T)))
        n = max(2, int(math.ceil((top_y - bot_y) / FLOOR_SNAP)))
        # The outline's west end lies 20 degrees off the treads and would cut the lowest ones away, so that the flight ended
        # up to 2.4 m over the plaza. The real steps run on past it (OSM ways 1320933922 and 1320933923): carry those treads
        # whole to the foot, out to the outline's westmost corner (task F5). Its end runs south from there until it turns back.
        ring = np.asarray(max(polys(steps), key=lambda p: p.area).exterior.coords)[:-1]
        ring = np.roll(ring, -int(ring[:, 0].argmin()), axis=0)
        if ring[1, 1] > ring[0, 1]:
            ring = np.roll(ring[::-1], 1, axis=0)
        end = ring[:int(np.argmax(np.diff(ring[:, 1]) > 0)) + 1][::-1]
        steps = steps.union(Polygon([*end, (x0, end[0, 1])]))
        foot = terrain(np.full(50, x0), np.linspace(end[0, 1], end[-1, 1], 50))
        last = bot_y + (top_y - bot_y) / n - float(foot.min())
        assert last <= FLOOR_SNAP, f"the Salish Steps end {last:.2f} m over the plaza"
        for i in range(n):
            xa = x0 + (x1 - x0) * i / n
            strip = steps.intersection(shapely.box(xa, steps.bounds[1] - 1, xa + (x1 - x0) / n + 0.01, steps.bounds[3] + 1))
            for p in polys(strip):
                h = bot_y + (top_y - bot_y) * (i + 1) / n
                paint += prism(p, bot_y - 2.0, h, BENCH, roof=SNOW, step=50.0)
    info = {"deck_north_y": round(float(y_north), 1), "deck_south_y": round(float(y_south), 1),
            "length_m": round(guide.length, 1), "footprint_m2": round(walk.area), "bridge_m2": round(bridge.area),
            "salish_steps_m2": round(steps.area)}
    return paint, info


# ------------------------------------------------------------------ entry ----
SOURCES_COMMON = [
    "King County 2021 lidar (data/out/dsm_1m.tif, dem_1m.tif): roof faces, heights, the sign's place and size",
    "OpenStreetMap footprints (data/out/buildings.gpkg, data/work/osm.gpkg), (c) OpenStreetMap contributors, ODbL",
    "USGS NAIP 0.6 m imagery (imagery.nationalmap.gov USGSNAIPImagery): roof, canopy and street layout (roofs render as snow)",
]
PHOTOS = [
    "Commons: Public_Market_Center_sign_at_Pike_Place.jpg, Kissmykumbaya, CC0 (sign layout and colours, FARMERS MARKET, MEET THE PRODUCER)",
    "Commons: Back_of_Pike_Place_'Public_Market_Center'_sign_01.jpg, Joe Mabel, CC BY-SA 4.0 (steel frame, channel letters)",
    "Commons: Seattle - View through Public Market Center sign, circa 1975 (52691077589), Seattle Municipal Archives, "
    "CC BY 2.0 (channel letters on beams)",
    "Commons: Pike_Place_Farmers_Market_(21842335).jpg, Mack Male, CC BY-SA 2.0 (FARMERS MARKET board, MEET THE PRODUCER on the Leland)",
    "Commons: Pike_Place_Market,_Seattle,_WA_-_panoramio.jpg, James Hertan, CC BY 3.0 (Pike Street view west)",
    "Commons: Corner_Market_panorama.jpg, Chris Light, CC BY-SA 4.0; Pike_Place_Market_-_First_Ave_side_of_Corner_Market_01.jpg, "
    "Joe Mabel, CC BY-SA 3.0 (brick and stucco, green canopy)",
    "Commons: Pike_Place_Market_-_First_Ave_side_of_Sanitary_Market_01.jpg, Joe Mabel, CC BY-SA 3.0 (stucco, teal trim)",
    "Commons: Sanitary_Public_Market_and_Triangle_Building_(2026).jpeg, Iiii I I I, CC BY-SA 4.0 (cream Sanitary Market, brick Triangle)",
    "Commons: 29_Pike_Place_Market_rear_as_seen_from_Western_Avenue_facing_east.jpg, Rootology, CC BY-SA 3.0 (cream concrete rear)",
    "Commons: Pike_Place_Market_-_MarketFront_and_skyline_01.jpg, Pike_Place_Market_-_MarketFront_01.jpg, Joe Mabel, CC BY-SA 4.0",
    "Commons: Pike_Place_Market_-_Market_Heritage_Center_01.jpg, Joe Mabel, CC BY-SA 3.0",
    "Wikipedia, Pike Place Market (building dates and architects; Rachel 550 lb, Georgia Gerber, 1986)",
]


def build(b, k, tower_scale):
    """Pike Place Market (west and east of Pike Place), the Market Heritage Center, the Overlook Walk and
    the Ocean Pavilion. Returns (drop, info, paths) for 50_export_engine (see the landmark brief)."""
    drop = np.zeros(len(b), bool)
    info, paths = {}, []
    bbox = (549250, 5272850, 549750, 5273350)
    lines = {"west": osm_lines(["Pike Place"], bbox), "east": osm_lines(["1st Avenue"], bbox)}
    west_faces = None
    west_M = None
    for name, ids, key in (("pike_place_market", WEST, "west"), ("pike_place_market_east", EAST, "east"),
                           ("market_heritage_center", HERITAGE, None)):
        if key is None:
            row = b[b.osm_way_id.isin(list(ids))]
            G = flat_plane(row.geometry.iloc[0].centroid.x, row.geometry.iloc[0].centroid.y, float(row.uphill.iloc[0]))
            M, area, rows, fac, paint, faces = model(b, ids, None, k, tower_scale, G=G)
        else:
            M, area, rows, fac, paint, faces = model(b, ids, lines[key], k, tower_scale)
        extra = {}
        if name == "pike_place_market":
            p, extra, f_ = west_details(M, b, faces)
            paint += p
            fac += f_ + desimone_bridge(M, bbox)
            west_faces, west_M = faces, M
        hit = b.osm_way_id.isin(list(ids)).to_numpy()
        drop |= hit
        mf, mp = merge(fac), merge(paint)
        f = ASSETS / f"{name}.glb"
        export_glb({f"{name}_facade-col": mf, f"{name}-col": mp}, f)
        paths.append(f"res://assets/{name}.glb")
        info[name] = {"glb": f"res://assets/{name}.glb", "lidar_check": True, "scale": M.s, "ground_plane": M.G.plane,
                      "top_m": round(M.top, 1), "faces": int(len(mf.faces) + (len(mp.faces) if mp is not None else 0)),
                      "ground_rule": "plane along the uphill street's bare-earth profile, level across it"
                      if key else "level at the building's uphill ground (Western Avenue)",
                      "replaced_osm_ways": sorted(set(b.osm_way_id[hit])), "replaced_rows": int(hit.sum()),
                      "sources": SOURCES_COMMON + PHOTOS, **extra}

    # Ocean Pavilion and Overlook Walk (after the 2021 lidar)
    walk, pav, canopy_poly, kiosk, = osm_polys(bbox)
    roads = osm_lines(["Elliott Way", "Alaskan Way"], bbox).buffer(7.0)
    pfac, ppaint, y_roof, pinfo = ocean_pavilion(pav, k)
    export_glb({"ocean_pavilion_facade-col": merge(pfac), "ocean_pavilion-col": merge(ppaint)}, ASSETS / "ocean_pavilion.glb")
    paths.append("res://assets/ocean_pavilion.glb")
    # the walk's top meets MarketFront's lowest roof face along their shared edge
    tip = walk.intersection(b[b.osm_way_id == "184870424"].geometry.iloc[0].buffer(1.5))
    zs = [(piece.intersection(tip.buffer(2)).area, float(plane_at(pl, *np.asarray(piece.intersection(tip.buffer(2)).centroid.coords[0]))))
          for piece, pl in west_faces["184870424"] if piece.intersection(tip.buffer(2)).area > 2.0]
    z_top = max(zs)[1] if zs else 30.0
    c = tip.centroid
    y_north = float(west_M.y(c.x, c.y, z_top))
    wpaint, winfo = overlook_walk(walk, pav, canopy_poly, kiosk, roads, y_north, y_roof + 0.05, z_top, k,
                                  b[b.osm_way_id == "184870424"].geometry.iloc[0])
    export_glb({"overlook_walk-col": merge(wpaint)}, ASSETS / "overlook_walk.glb")
    paths.append("res://assets/overlook_walk.glb")
    gone = b.osm_way_id.isin(["1256939000", "1256939013"]).to_numpy()
    drop |= gone
    ring = lambda p: [[round(float(x), 1), round(float(y), 1)] for x, y in np.asarray(p.simplify(0.3).exterior.coords)]   # noqa: E731
    info["ocean_pavilion"] = {
        "glb": "res://assets/ocean_pavilion.glb", "lidar_check": False,
        "why_not_in_lidar": "opened 29 August 2024; the 2021 lidar shows its cleared site beside Alaskan Way",
        "faces": int(len(merge(pfac).faces) + len(merge(ppaint).faces)), **pinfo,
        "built_to": {"height_m": PAVILION_H, "footprint": "OSM " + OSM_PAVILION, "floor_area_ft2": 50000},
        "tree_drop": [ring(pav.buffer(2.0))],
        "sources": ["OpenStreetMap, Seattle Aquarium relation 16051213 (Ocean Pavilion footprint), ODbL",
                    "LMN Architects project data: 50 ft building height, 2 stories + mezzanine and roof, accessible roof "
                    "as an extension of the Overlook Walk",
                    "Wikipedia, Ocean Pavilion: 50,000 sq ft, LMN Architects, yellow cedar cladding, opened 29 Aug 2024",
                    "Commons: Seattle_Aquarium_Ocean_Pavilion_view_from_the_south,_Sept._2024.jpg, SounderBruce, CC BY-SA 4.0",
                    "Commons: Seattle_Aquarium_Ocean_Pavilion_01.jpg / _02.jpg, Land_side_of_Seattle_Aquarium_Ocean_Pavilion.jpg, "
                    "Joe Mabel, CC BY-SA 4.0"]}
    info["overlook_walk"] = {
        "glb": "res://assets/overlook_walk.glb", "lidar_check": False,
        "why_not_in_lidar": "built June 2022 to October 2024 (opened 4 Oct 2024), after the 2021 lidar",
        "faces": int(len(merge(wpaint).faces)), **winfo,
        "built_to": {"footprint": "OSM way 1256939020 (man_made=bridge), 2,962 m2", "rise_ft": 100,
                     "deck": "MarketFront's lower terrace (lidar) to the Ocean Pavilion roof at an even grade",
                     "pavilion": "OSM way 1256939000 (layer 2), glass roof on white columns 4.5 m over the deck",
                     "kiosk": "OSM way 1256939013 (Boon Boona Coffee)"},
        "replaced_osm_ways": ["1256939000", "1256939013"],
        "replaced_why": "pavilion roof and cafe on the 2024 walk; buildings.gpkg extruded them from the 2021 ground",
        "tree_drop": [ring(walk.buffer(1.0))],
        "bridge_drop": [ring(walk.buffer(1.5)), ring(pav.buffer(1.0))],
        "sources": ["OpenStreetMap way 1256939020 Overlook Walk (bridge), 1256939000, 1256939013, ODbL",
                    "Seattle Office of the Waterfront: Overlook Walk, about 60,000 sq ft of elevated park, 100 ft of "
                    "vertical change, opened 4 Oct 2024 (seattle.gov/waterfront/projects/overlook-walk; SDOT blog 2024-10-03)",
                    "Wikipedia, Overlook Walk: construction from June 2022, completed 2024",
                    "Commons: Seattle_-_Overlook_Walk_01/05/07/08.jpg, Joe Mabel, CC BY-SA 4.0; Seattle,_Sept_1,_2024_-_4.jpg, "
                    "Another Believer, CC BY-SA 4.0 (deck, rails, planting, pavilion, Salish Steps)"]}
    return drop, info, paths
