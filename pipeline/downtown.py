"""Downtown landmarks: Smith Tower, Columbia Center, the Seattle Central Library and the Pioneer
Square pergola.

Each replaces its extruded OSM rows in the building tiles and is shaped by its own lidar
(data/out/dsm_1m.tif, King County 2021, 3x3 median): positions, outlines, setbacks and
heights. Where the 1 m surface cannot resolve a form (the Smith Tower's shaft and crown, the
library's slanted faces and undersides), the dimensions were measured from the full-density
2021 returns of the same survey (USGS EPT WA_KingCo_1_2021, config.EPT_URL) and are the
constants below. Upward faces that the ray check sees (roofs, slopes) come from the 1 m
surface itself, which reads every slope ~1.3 m wide (each cell is the highest return within
~1.4 m). Details the lidar cannot see come from photographs and published facts (sources in
each model's manifest entry).

Flat roofs are terraces: polygons of the surface at height levels, traced on a 4x bilinear
upsample (smooth outlines, the Columbia Center's concave faces come out as arcs), each with
vertical walls and a flat roof at its median height, pulled back to where the surface is
still within 2.5 m of that roof (tighten) so no roof overhangs the surface's edge cells.

Smith Tower (1914)  The base block, its roof levels, light courts, rooftop units and the
    elevator penthouse behind the tower are terraces. The shaft, cornice, 35th-floor
    observatory and balcony railing, pyramid eave, pyramid (four planes fitted to the
    surface), lantern, glass globe and flagpole stand on the NGS intersection station SY4513
    (the flagpole). White terra cotta walls use the facade shader (punched windows) over a
    granite base; the cornices, pyramid, dormers and globe are painted.
Columbia Center (1985)  The three stepped, concave-sided sections are polygons of the
    surface at height levels (traced on a 4x bilinear upsample, so the concave faces come
    out as smooth arcs), terraced with vertical walls and flat roofs at each level's median
    height. Black-glass curtain wall over a red granite base. The podium and plaza round it
    are a separate model (columbia_center_plaza): the lidar surface itself, stretched like
    the low-rise buildings round it rather than like the 76-storey tower.
Central Library (2004, OMA)  A faceted solid: below 83 m the outline at every break height
    is an octagon (the four street sides, chamfered at three corners), lofted into planar
    faces; above 83 m the top block (the reading room under its sloped roof, the headquarters
    level overhanging Fifth Avenue and Madison Street) is an intersection of half-spaces.
    The diamond mullion lattice is painted as thin strips on every face. Its two doors, and all
    that is inside them, are secret_library.py's.
Pioneer Square pergola (1909, Julian F. Everett; rebuilt 2002)  The cast-iron and glass shelter at
    First Avenue and Yesler Way. Maples hide it from the 1 m surface, but the full-density
    returns under their crowns give its curved plan, length, width, flat top and cornice deck;
    photographs and published facts give the rest: twelve Corinthian columns in pairs, sixteen
    arches (ten along the sides, six across), the glass vault, the cresting and the globe lamps.
    Thin ironwork is closed solids (rings, bars, lathed columns), painted dark green.

Every model maps true heights as Godot y = E(G(e, n)) + s (z - G(e, n)) on its own ground plane
(lidarkit.mapping), so 64_verify_models.ray_check can undo it.
"""
import json
import math

import geopandas as gpd
import mapbox_earcut as earcut
import numpy as np
import shapely
from pyproj import Transformer
from rasterio.features import shapes
from rasterio.transform import from_origin
from scipy.spatial import ConvexHull, HalfspaceIntersection
from shapely.geometry import Polygon, shape
from shapely.geometry.polygon import orient
from shapely.ops import unary_union

from config import CRS, OUT, RAW, ROOT, WORK, engine_y, structure_scale
from lidarkit import (SNOW, SNOW_SLOPE, Band, Facade, Patch, cells_over, fill_nearest, flat, ground_plane, lidar_heights,
                      mapping, surface, walls)
from meshkit import export_glb, gx, gz, lathe, merge, oriented, polys, triangulate
import secret_library

ASSETS = ROOT / "game" / "assets"
FLAT = 1e9          # walls(): one quad per polygon edge

# ------------------------------------------------------------------ colours ----
TERRA = (232, 228, 216)            # Smith Tower glazed white terra cotta (photos)
TERRA_TRIM = (240, 237, 228)
PYRAMID = (212, 211, 204)
GRANITE_GREY = (178, 176, 170)
DORMER_GLASS = (42, 50, 62)
GLOBE = (150, 192, 206)
STEEL_LIGHT = (206, 208, 210)
ROOF_GREY = (150, 152, 154)
CC_GLASS = (54, 48, 44)            # Columbia Center black glass: photos/NAIP; OSM building:colour #594939
CC_GRANITE = (128, 80, 68)         # Rosa Purino Carnelian granite base
LIB_GLASS_DARK = (58, 74, 88)      # blue-grey glass (photos)
LIB_GLASS_LIGHT = (150, 164, 174)  # glass with the metal mesh interlayer, lit by the sky
LIB_MULLION = (206, 211, 215)      # silver
LIB_CLEAR = (70, 92, 106)          # clear storefront glass at street level


# ------------------------------------------------------------ mesh helpers ----

def eng(P3, y):
    """(m, 3) east/north/true-z -> Godot coordinates."""
    P3 = np.asarray(P3, float)
    return np.column_stack([gx(P3[:, 0]), y(P3[:, 0], P3[:, 1], P3[:, 2]), gz(P3[:, 1])])


def newell(V):
    V = np.asarray(V, float)
    c = V.mean(0)
    n = np.cross(V - c, np.roll(V, -1, 0) - c).sum(0)
    return n / (np.linalg.norm(n) + 1e-12)


def frame(nrm):
    """(U, W) completing a right-handed frame with the face normal: U horizontal along the face,
    W up the face (U x W = n)."""
    nrm = np.asarray(nrm, float)
    U = np.cross([0.0, 1.0, 0.0], nrm)
    U = np.array([1.0, 0, 0]) if np.linalg.norm(U) < 1e-6 else U / np.linalg.norm(U)
    return U, np.cross(nrm, U)


def planar(V, rgb, out=None):
    """A planar polygon (Godot coordinates, either winding) as triangles facing `out` (default:
    its own normal)."""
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


def solid(points, rgb):
    """Convex hull of Godot-space points, wound outward."""
    P = np.asarray(points, float)
    F = ConvexHull(P).simplices.copy()
    n = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
    flip = np.einsum("ij,ij->i", n, P[F].mean(1) - P.mean(0)) < 0
    F[flip] = F[flip][:, ::-1]
    return P, F, np.tile(rgb, (len(P), 1))


def lattice(V, n, w, h, m, rgb, off=0.05, kind="diag"):
    """Mullion strips m wide on the planar face V (Godot coordinates, outward normal n), lifted
    `off` off it. kind "diag": the diamond grid, diamonds w wide and h tall up the face; "grid":
    vertical mullions every w and transoms every h. Strips are clipped to the face."""
    U, W = frame(n)
    uv = np.column_stack([V @ U, V @ W])
    face = Polygon(uv).buffer(0)
    if face.is_empty or face.area < 1.0:
        return []
    d0 = float(np.mean(V @ n)) + off
    (u0, v0), (u1, v1) = uv.min(0) - 1.0, uv.max(0) + 1.0
    bands = []
    if kind == "diag":
        g = math.sqrt(1 / w ** 2 + 1 / h ** 2) * m / 2
        for sgn in (1, -1):
            phi = uv[:, 0] / w + sgn * uv[:, 1] / h
            for c in np.arange(math.floor(phi.min()), math.ceil(phi.max()) + 1):
                def ua(p, v):
                    return w * (p - sgn * v / h)
                bands.append(Polygon([(ua(c - g, v0), v0), (ua(c + g, v0), v0), (ua(c + g, v1), v1), (ua(c - g, v1), v1)]))
    else:
        for c in np.arange(math.floor(u0 / w), math.ceil(u1 / w) + 1) * w:
            bands.append(shapely.box(c - m / 2, v0, c + m / 2, v1))
        for c in np.arange(math.floor(v0 / h), math.ceil(v1 / h) + 1) * h:
            bands.append(shapely.box(u0, c - m / 2, u1, c + m / 2))
    parts = []
    for band in bands:
        for p in polys(face.intersection(band)):
            q = np.asarray(p.exterior.coords)[:-1]
            if len(q) < 3 or p.area < 1e-4:
                continue
            pm = planar(np.outer(q[:, 0], U) + np.outer(q[:, 1], W) + d0 * n, rgb, n)
            if pm is not None:
                parts.append(pm)
    return parts


def soffit(poly, z, y, rgb):
    """Flat downward faces over poly at true height z."""
    parts = []
    for p in polys(poly):
        T = triangulate(p)
        if len(T):
            parts.append(surface(T, np.full(T.shape[:2], z), y, lambda e, n, zz, sl: np.array(rgb, float), down=True))
    return parts


def disc(e, n, r, yy, rgb, seg=12, down=False):
    ang = np.linspace(0, 2 * math.pi, seg, endpoint=False)
    V = np.column_stack([gx(e + r * np.cos(ang)), np.full(seg, yy), gz(n + r * np.sin(ang))])
    return planar(V, rgb, np.array([0, -1.0 if down else 1.0, 0]))


def box_parts(poly, z0, z1, y, wall_rgb, roof_rgb=SNOW):
    parts = []
    for p in polys(poly):
        parts += walls(p, lambda e, n: y(e, n, z0), lambda e, n: y(e, n, z1), Band(wall_rgb), step=FLAT)
        parts.append(flat(p, y, z1, roof_rgb))
    return parts


def recess_parts(poly, z_floor, z_roof, y, wall_rgb, floor_rgb):
    """A light court cut into a roof: walls facing into the court and its floor."""
    parts = []
    for p in polys(poly):
        V = np.asarray(orient(Polygon(p.exterior), 1.0).exterior.coords)
        c = np.asarray(p.centroid.coords[0])
        for (e0, n0), (e1, n1) in zip(V[:-1], V[1:]):
            Q = eng([[e0, n0, z_floor], [e1, n1, z_floor], [e1, n1, z_roof], [e0, n0, z_roof]], y)
            mid = Q.mean(0)
            inward = np.array([gx(c[0]), mid[1], gz(c[1])]) - mid
            parts.append(planar(Q, wall_rgb, inward))
        parts.append(flat(p, y, z_floor, floor_rgb))
    return parts


# ---------------------------------------------------------- lidar levels ----

def level_polys(P, Z, thr, clip, up=4, tol=0.3, min_area=6.0):
    """Polygon of {Z > thr} inside `clip`, traced on a bilinear `up`x upsample of the 1 m grid
    (smooth outlines, no pixel stairs) and simplified to `tol` metres."""
    x0, y0, x1, y1 = clip.bounds
    j0, j1 = int((x0 - P.e0) * up) - 2, int((x1 - P.e0) * up) + 3
    i0, i1 = int((P.n0 - y1) * up) - 2, int((P.n0 - y0) * up) + 3
    jj, ii = np.meshgrid(np.arange(j0, j1), np.arange(i0, i1))
    m = (P.sample(Z, P.e0 + (jj + 0.5) / up, P.n0 - (ii + 0.5) / up) > thr).astype(np.uint8)
    tr = from_origin(P.e0 + j0 / up, P.n0 - i0 / up, 1 / up, 1 / up)
    out = []
    for g, _ in shapes(m, mask=m > 0, transform=tr):
        for q in polys(shape(g).buffer(0).intersection(clip)):
            out += polys(q.simplify(tol).buffer(0))
    out = [q for q in out if q.area >= min_area]
    return unary_union(out) if out else Polygon()


def level_tree(P, Z, clip, thresholds, delta=1.0, min_area=6.0, tol=0.3):
    """Nested level sets of the lidar surface Z inside `clip` as terraces [{poly, top, z, level,
    parent}], parents first. `top` is the part no higher level covers, z its median height.
    Slivers thinner than 2 delta along a higher level's wall join that level, so flush facades
    stay one wall."""
    R, prev = [], clip
    for t in thresholds:
        prev = level_polys(P, Z, t, prev, tol=tol, min_area=min_area)
        R.append(prev)
    for i in range(len(R) - 1):
        top = R[i].difference(R[i + 1])
        clean = top.buffer(-delta, join_style=2).buffer(delta, join_style=2).intersection(top)
        near = R[i + 1].buffer(0.05)
        up = [s for s in polys(top.difference(clean)) if s.intersects(near)]
        if up:
            R[i + 1] = unary_union([R[i + 1]] + up).buffer(0)
    nodes = []

    def add(level, region, parent):
        if level >= len(R):
            return
        higher = R[level + 1] if level + 1 < len(R) else Polygon()
        for c in polys(region.intersection(R[level])):
            if c.area < min_area:
                continue
            top = c.difference(higher).buffer(0)
            m = P.mask(top.buffer(-0.5)) if top.area > 4 else np.zeros(P.shape, bool)
            if m.sum() < 3:
                m = P.mask(top)
            node = {"poly": c, "top": top, "level": level, "parent": parent,
                    "z": float(np.median(Z[m])) if m.any() and top.area >= min_area / 2 else None}
            nodes.append(node)
            add(level + 1, c, node)
    add(0, clip, None)
    for nd in reversed(nodes):         # a level wholly covered by higher ones takes their lowest height
        if nd["z"] is None:
            kids = [c["z"] for c in nodes if c["parent"] is nd and c["z"] is not None]
            nd["z"] = min(kids) if kids else float(np.median(Z[P.mask(nd["poly"])]))
    return nodes


def tighten(P, Z, nodes, drop=2.5, edge_w=1.2):
    """Pull each terrace's roof back to where the surface is still within `drop` m of it, so no
    roof overhangs the surface's sloping edge cells. Strips cut from a higher terrace's foot fall
    to its parent's roof; strips on the outline are dropped. Polygons are rebuilt from the tops."""
    outline = unary_union([nd["poly"] for nd in nodes if nd["parent"] is None])
    edge = outline.boundary.buffer(edge_w)
    for nd in reversed(nodes):                       # children before parents
        top = nd["top"]
        if top.is_empty:
            continue
        keep = top.intersection(level_polys(P, Z, nd["z"] - drop, top.buffer(1.0), min_area=0.5)).buffer(0)
        inner = top.difference(keep).difference(edge)
        nd["top"] = keep
        if nd["parent"] is not None and inner.area > 0.05:
            nd["parent"]["top"] = unary_union([nd["parent"]["top"], inner]).buffer(0)
    for nd in reversed(nodes):
        kids = [c["poly"] for c in nodes if c["parent"] is nd]
        nd["poly"] = unary_union([nd["top"]] + kids).buffer(0)
    return [nd for nd in nodes if nd["poly"].area > 0.5]


def hole_walls(p, lo, hi, colour):
    """Walls round the holes of p only, facing into them."""
    out = []
    for r in p.interiors:
        for V, F, C in walls(Polygon(r), lo, hi, colour, step=FLAT):
            out.append((V, F[:, ::-1], C))
    return out


def terrace_parts(nodes, y, ybot, style, roof_rgb=SNOW, skip_outer=(), base_z=None):
    """Walls and flat roofs of a level_tree: each terrace's walls stand on its parent's roof, the
    lowest ones on ybot. style(node) -> (wall colouring for lidarkit.walls, "facade" or "paint").
    Levels in skip_outer get walls only round their holes (the caller builds their outer walls).
    Returns (facade parts, painted parts)."""
    fac, paint = [], []
    for nd in nodes:
        z, par = nd["z"], nd["parent"]
        if par is None and base_z is None:
            def lo(e, n):
                return np.full(np.shape(e), ybot)
        else:
            def lo(e, n, pz=par["z"] if par is not None else base_z):
                return y(e, n, pz)

        def hi(e, n, z=z):
            return y(e, n, z)
        colour, where = style(nd)
        dst = fac if where == "facade" else paint
        for p in polys(nd["poly"]):
            dst += hole_walls(p, lo, hi, colour) if nd["level"] in skip_outer else walls(p, lo, hi, colour, step=FLAT)
        for p in polys(nd["top"]):
            paint.append(flat(p, y, z, roof_rgb))
    return fac, paint


def tree_rings(geom, pad=1.0):
    return [[[round(x, 2), round(v, 2)] for x, v in np.asarray(p.exterior.coords)] for p in polys(geom.buffer(pad))]


def osm_rows(b, way):
    return (b.osm_way_id == way).to_numpy()


def ngs_point(pid):
    m = [x for x in json.loads((RAW / "ngs" / "marks.json").read_text()) if x["pid"] == pid][0]
    return Transformer.from_crs(4326, CRS, always_xy=True).transform(float(m["lon"]), float(m["lat"]))


def axes(bearing):
    t = math.radians(bearing)
    return np.array([math.sin(t), math.cos(t)]), np.array([math.sin(t + math.pi / 2), math.cos(t + math.pi / 2)])


# ------------------------------------------------------------- Smith Tower ----
# Frame: origin at NGS SY4513 "SEATTLE SMITH BUILDING FLAGPOLE"; a along 2nd Avenue (bearing
# 331.2 deg, NNW), b across it (61.2 deg, ENE). Shaft, cornice, eave, lantern and globe measured
# from the full-density 2021 returns; the pyramid planes are fitted to the 1 m surface at build
# time (it reads every slope ~1.3 m wider than the returns: each cell is the highest return
# within ~1.4 m, so the ray check needs the surface's own planes).
SMITH_WAY = "52781661"
SMITH_BEARING = 331.2
SMITH_SHAFT = (-8.60, 8.85, -7.08, 7.30)        # a0, a1, b0, b1 of the shaft walls (returns at 96-118 m)
SMITH_LEVELS = (60.0, 80.0, 85.9, 87.8, 90.5)   # base outline, roof, upper roof, rooftop units, penthouse
SMITH_CORNICE = (120.4, 122.0, 0.55)            # shaft cornice bottom, top (balcony floor), projection
SMITH_RAIL = 1.1                                # balcony railing height
SMITH_EAVE = (126.3, 127.2, 0.75)               # pyramid eave bottom, top, lip beyond the pyramid's foot
SMITH_PYRAMID_TOP = 147.8                       # the pyramid stops under the lantern
SMITH_LANTERN = (147.8, 148.7, 1.5)             # drum bottom, top, radius
SMITH_GLOBE = (150.0, 1.4)                      # centre, radius (returns 1.5 m; published 8 ft glass dome)
SMITH_TIP = 152.99                              # flagpole top (the lidar maximum, at NGS SY4513)
SMITH_DORMERS = [(131.6, (-0.48, 0.0, 0.48)), (136.4, (-0.27, 0.27)), (141.0, (0.0,))]  # rows: z, positions / half width


def half(c, z):
    return c[0] * z + c[1]


def smith_tower(b, k, tower_scale):
    rows = osm_rows(b, SMITH_WAY)
    fe, fn = ngs_point("SY4513")
    ax_a, ax_b = axes(SMITH_BEARING)
    a0, a1, b0, b1 = SMITH_SHAFT
    ac, bc = (a0 + a1) / 2, (b0 + b1) / 2

    def en(a, bb):
        a, bb = np.asarray(a, float) + ac, np.asarray(bb, float) + bc
        return fe + a * ax_a[0] + bb * ax_b[0], fn + a * ax_a[1] + bb * ax_b[1]

    def rect(ha_m, ha_p, hb_m, hb_p):
        e, n = en([-ha_m, ha_p, ha_p, -ha_m], [-hb_m, -hb_m, hb_p, hb_p])
        return orient(Polygon(np.column_stack([e, n])), 1.0)

    def p3(a, bb, z):
        e, n = en(a, bb)
        return [float(e), float(n), float(z)]

    osm = unary_union(list(b.geometry[rows]))
    P = Patch(osm.buffer(15).bounds, pad=10)
    E, N = P.centres()
    A = (E - fe) * ax_a[0] + (N - fn) * ax_a[1] - ac
    B = (E - fe) * ax_b[0] + (N - fn) * ax_b[1] - bc

    # Pyramid planes: outward half width against height on each face's cells.
    r = (a1 - a0) / (b1 - b0)
    pyr = (P.dsm > 130) & (P.dsm < 145) & (np.abs(A) < 14) & (np.abs(B) < 14)
    pl = {}
    for key, sel, u in (("a+", pyr & (A > np.abs(B) * r), A), ("a-", pyr & (-A > np.abs(B) * r), -A),
                        ("b+", pyr & (B * r > np.abs(A)), B), ("b-", pyr & (-B * r > np.abs(A)), -B)):
        pl[key] = np.linalg.lstsq(np.column_stack([P.dsm[sel], np.ones(sel.sum())]), u[sel], rcond=None)[0]

    def hw(z):
        return [half(pl[key], z) for key in ("a-", "a+", "b-", "b+")]
    ez0, ez1, lip = SMITH_EAVE
    crown = P.dsm > SMITH_CORNICE[0]                     # the eave's edge on each side, where the surface sees it
    edge = []
    for u, v, vmax in ((-A, B, 4.0), (A, B, 4.0), (-B, A, 5.0), (B, A, 5.0)):
        sel = crown & (np.abs(v) < vmax) & (u > 0) & (u < 16)
        edge.append(float(u[sel].max()) + 0.4 if sel.any() else 0.0)
    eave = rect(*[max(e_, h + lip) for e_, h in zip(edge, hw(ez1))])
    shaft = rect(-a0 + ac, a1 - ac, -b0 + bc, b1 - bc)

    # Base block: terraces of the surface with the tower's own cells filled from round it, inside
    # the outline traced 3 m under the roof (so the walls stand where the surface is still roof).
    Zf = fill_nearest(P.dsm, ~P.mask(eave.buffer(1.5)))
    clip = Polygon(max(polys(level_polys(P, Zf, SMITH_LEVELS[1] + 2.0, osm.buffer(4))), key=lambda p: p.area).exterior)
    nodes = tighten(P, Zf, level_tree(P, Zf, clip, SMITH_LEVELS, tol=0.9))
    base = max([q for nd in nodes if nd["level"] == 0 for q in polys(nd["poly"])], key=lambda p: p.area)
    G, s, y, ybot, top = mapping(P, base, k, tower_scale)
    main = max([nd for nd in nodes if nd["level"] == 1], key=lambda nd: nd["poly"].area)
    z_roof = main["z"]
    terra, gran = (*TERRA, 128), (*GRANITE_GREY, 128)

    def style(nd):
        if nd["level"] <= 1 or (nd["z"] > SMITH_LEVELS[-1] and nd["poly"].area > 30):
            return Band(terra), "facade"                      # light courts, the penthouse
        return Band(ROOF_GREY), "paint"                       # rooftop units
    fac, paint = terrace_parts(nodes, y, ybot, style, skip_outer=(0, 1))
    outline = Polygon(base.exterior)
    inset = outline.buffer(-0.6, join_style=2)
    cz0 = z_roof - 2.0                                         # the base cornice band
    fac += walls(inset, lambda e, n: np.full(np.shape(e), ybot), lambda e, n: y(e, n, cz0),
                 Facade([(8.5, gran), (999.0, terra)], y, G), step=FLAT)
    paint += walls(outline, lambda e, n: y(e, n, cz0), lambda e, n: y(e, n, z_roof), Band(TERRA_TRIM), step=FLAT)
    paint += soffit(outline.difference(inset), cz0, y, TERRA_TRIM)

    # Shaft, cornice, 35th-floor observatory behind its balcony railing, pyramid eave.
    c0, c1, proj = SMITH_CORNICE
    fac += walls(shaft, lambda e, n: y(e, n, cz0), lambda e, n: y(e, n, c0), Band(terra), step=FLAT)
    corn = shaft.buffer(proj, join_style=2)
    paint += walls(corn, lambda e, n: y(e, n, c0), lambda e, n: y(e, n, c1), Band(TERRA_TRIM), step=FLAT)
    paint += soffit(corn.difference(shaft), c0, y, TERRA_TRIM)
    paint.append(flat(corn.difference(shaft), y, c1, TERRA_TRIM))
    fac += walls(shaft, lambda e, n: y(e, n, c1), lambda e, n: y(e, n, ez0), Band(terra), step=FLAT)
    rail = corn.buffer(-0.05, join_style=2)
    paint += box_parts(rail.difference(rail.buffer(-0.18, join_style=2)), c1, c1 + SMITH_RAIL, y, TERRA_TRIM, TERRA_TRIM)
    paint += walls(eave, lambda e, n: y(e, n, ez0), lambda e, n: y(e, n, ez1), Band(TERRA_TRIM), step=FLAT)
    paint += soffit(eave.difference(shaft), ez0, y, TERRA_TRIM)
    paint.append(flat(eave.difference(rect(*hw(ez1))), y, ez1, TERRA_TRIM))

    # Pyramid: four planes from the eave to the lantern, with gabled dormers.
    zt = SMITH_PYRAMID_TOP
    sq = ((-1, -1), (1, -1), (1, 1), (-1, 1))

    def corner(z, sa, sb):
        h = hw(z)
        return p3(sa * h[0 if sa < 0 else 1], sb * h[2 if sb < 0 else 3], z)
    lo = [corner(ez1, sa, sb) for sa, sb in sq]
    hi = [corner(zt, sa, sb) for sa, sb in sq]
    ce, cn = (float(v) for v in en(0.0, 0.0))
    for i in range(4):
        j = (i + 1) % 4
        Q = eng([lo[i], lo[j], hi[j], hi[i]], y)
        mid = Q.mean(0)
        paint.append(planar(Q, PYRAMID, mid - np.array([gx(ce), mid[1], gz(cn)])))
    paint.append(planar(eng(hi, y), PYRAMID, np.array([0, 1.0, 0])))
    paint += smith_dormers(p3, pl, y, (ce, cn))
    lz0, lz1, lr = SMITH_LANTERN
    V, F = lathe(ce, cn, [(y(ce, cn, lz0), lr), (y(ce, cn, lz1), lr)], seg=8)
    paint.append((V, F, np.tile(TERRA_TRIM, (len(V), 1))))
    paint.append(disc(ce, cn, lr, y(ce, cn, lz1), TERRA_TRIM, seg=8))
    gzc, gr = SMITH_GLOBE
    prof = [(gzc + gr * math.cos(a), gr * math.sin(a)) for a in np.linspace(math.pi - 0.35, 0.3, 9)]
    V, F = lathe(ce, cn, [(y(ce, cn, zz), rr) for zz, rr in prof], apex=y(ce, cn, gzc + gr), seg=16)
    paint.append((V, F, np.tile(GLOBE, (len(V), 1))))
    paint.append(disc(ce, cn, prof[0][1], y(ce, cn, prof[0][0]), GLOBE, seg=16, down=True))
    V, F = lathe(ce, cn, [(y(ce, cn, gzc + gr - 0.05), 0.07), (y(ce, cn, SMITH_TIP - 0.05), 0.05)],
                 apex=y(ce, cn, SMITH_TIP), seg=6)
    paint.append((V, F, np.tile(STEEL_LIGHT, (len(V), 1))))

    mf, mp = merge(fac), merge(paint)
    export_glb({"smith_tower_facade-col": mf, "smith_tower-col": mp}, ASSETS / "smith_tower.glb")
    ground = float(b.base[rows].min())
    apex = float(np.mean([-pl[kk][1] / pl[kk][0] for kk in pl]))
    info = {
        "glb": "res://assets/smith_tower.glb", "lidar_check": True, "scale": s, "ground_plane": G.plane,
        "osm_way": SMITH_WAY, "replaced_rows": int(rows.sum()), "faces": int(len(mf.faces) + len(mp.faces)),
        "measured": {
            "ground_m": round(ground, 2), "base_roof_m": round(z_roof, 2),
            "roof_levels_m": sorted({round(nd["z"], 1) for nd in nodes}),
            "base_outline_m2": round(outline.area), "shaft_m": [round(a1 - a0, 2), round(b1 - b0, 2)],
            "shaft_cornice_m": c1, "pyramid_eave_m": ez1,
            "pyramid_foot_m": [round(hw(ez1)[0] + hw(ez1)[1], 2), round(hw(ez1)[2] + hw(ez1)[3], 2)],
            "pyramid_apex_extrapolated_m": round(apex, 2), "globe_top_m": round(gzc + gr, 2),
            "flagpole_tip_m": SMITH_TIP, "tip_above_ground_m": round(SMITH_TIP - ground, 1),
            "base_roof_above_ground_m": round(z_roof - ground, 1),
            "osm_rows_roof_m": [round(float(v), 2) for v in b.roof[rows]],
        },
        "published": {"height_m": 140.8, "height_ft": 462, "floors": 38, "observation_floor": 35, "dome_ft": 8},
        "sources": SOURCES["smith_tower"],
    }
    return rows, {"smith_tower": info}, [info["glb"]], [unary_union([outline, eave, osm])]


def smith_dormers(p3, pl, y, centre):
    """Gabled dormers on the four pyramid faces, three rows of 3, 2 and 1 (photographs)."""
    parts = []
    w, hgt, gab, depth, proud = 1.0, 1.35, 0.5, 1.8, 0.25
    for key in ("a+", "a-", "b+", "b-"):
        sign = 1 if key[1] == "+" else -1
        across = ("b+", "b-") if key[0] == "a" else ("a+", "a-")
        for z0, xs in SMITH_DORMERS:
            r0 = half(pl[key], z0)
            side = min(half(pl[across[0]], z0), half(pl[across[1]], z0))
            for xf in xs:
                x = xf * side

                def at(rr, dx, dz):
                    aa, bb = (sign * rr, x + dx) if key[0] == "a" else (x + dx, sign * rr)
                    return p3(aa, bb, z0 + dz)
                outline = ((-w / 2, 0), (w / 2, 0), (w / 2, hgt), (0, hgt + gab), (-w / 2, hgt))
                parts.append(solid(eng([at(r0 + dd, dx, dz) for dd in (proud, -depth) for dx, dz in outline], y), PYRAMID))
                win = ((-0.32, 0.12), (0.32, 0.12), (0.32, hgt - 0.05), (0, hgt + gab - 0.22), (-0.32, hgt - 0.05))
                Wv = eng([at(r0 + proud + 0.02, dx, dz) for dx, dz in win], y)
                out = Wv.mean(0) - np.array([gx(centre[0]), Wv.mean(0)[1], gz(centre[1])])
                parts.append(planar(Wv, DORMER_GLASS, out))
    return parts


# --------------------------------------------------------- Columbia Center ----
CC_WAY = "107124288"
# Height levels (m NAVD88) between the surface's flat roofs: tower outline (over the podium), the
# low section's roof (197.8), the mid section (260.9 / 264-265), a step at 290, the top section
# (317), its raised centre (321) and the rooftop plant (323.5+).
CC_LEVELS = (150.0, 230.0, 262.5, 280.0, 300.0, 319.0, 323.5)
CC_BASE_BAND = 9.0      # granite to this height above the ground plane (photographs)


def columbia_center(b, k, tower_scale):
    rows = osm_rows(b, CC_WAY)
    sel = b[rows]
    osm = unary_union(list(sel.geometry))
    P = Patch(osm.buffer(12).bounds, pad=10)
    nodes = level_tree(P, P.dsm, osm.buffer(3), CC_LEVELS, delta=1.2, min_area=6.0, tol=0.5)
    surface_outline = max([q for nd in nodes if nd["level"] == 0 for q in polys(nd["poly"])], key=lambda p: p.area)
    nodes = tighten(P, P.dsm, nodes)
    tower = max([q for nd in nodes if nd["level"] == 0 for q in polys(nd["poly"])], key=lambda p: p.area)
    G, s, y, ybot, top = mapping(P, tower, k, tower_scale)
    glass = (*CC_GLASS, 255)
    facade = Facade([(CC_BASE_BAND, (*CC_GRANITE, 128)), (9999.0, glass)], y, G)

    def style(nd):
        if nd["level"] >= 5 and nd["poly"].area < 60:
            return Band((70, 70, 72)), "paint"                 # rooftop plant
        return facade, "facade"
    fac, paint = terrace_parts(nodes, y, ybot, style)
    mf, mp = merge(fac), merge(paint)
    export_glb({"columbia_center_facade-col": mf, "columbia_center-col": mp}, ASSETS / "columbia_center.glb")
    ground = float(sel.base.min())
    roofs = sorted({round(nd["z"], 1) for nd in nodes})
    sections = {}
    for name, (lo, hi) in {"low": (180, 230), "mid": (230, 300), "top": (300, 400)}.items():
        zs = [nd["z"] for nd in nodes if lo <= nd["z"] < hi and nd["top"].area > 50]
        sections[name] = round(min(zs), 1) if zs else None
    tower_info = {
        "glb": "res://assets/columbia_center.glb", "lidar_check": True, "scale": s, "ground_plane": G.plane,
        "osm_way": CC_WAY, "replaced_rows": int(rows.sum()), "faces": int(len(mf.faces) + len(mp.faces)),
        "measured": {
            "ground_4th_ave_m": round(ground, 2), "ground_5th_ave_m": round(float(sel.uphill.max()), 2),
            "roof_levels_m": roofs, "section_roofs_m": sections, "top_m": round(float(P.dsm[P.mask(tower)].max()), 2),
            "top_roof_above_4th_ave_m": round(sections["top"] - ground, 1) if sections["top"] else None,
            "highest_point_above_4th_ave_m": round(float(P.dsm[P.mask(tower)].max()) - ground, 1),
            "tower_outline_m2": round(tower.area), "terraces": len(nodes),
        },
        "published": {"roof_m": 286, "architectural_m": 284, "architectural_ft": 933, "floors": 76},
        "sources": SOURCES["columbia_center"],
    }
    plaza_info, plaza_path = columbia_plaza(b, k, tower_scale, sel, surface_outline.buffer(0.3, join_style=2))
    return rows, {"columbia_center": tower_info, "columbia_center_plaza": plaza_info}, \
        [tower_info["glb"], plaza_path], [tower, osm]


def columbia_plaza(b, k, tower_scale, sel, tower):
    """The podium and plaza round the tower: the lidar surface (grey-opened, street-tree crowns
    that overhang it flattened), walls round the outside, snow on the flats."""
    podium = max(polys(unary_union(list(sel.geometry)).difference(tower)), key=lambda p: p.area)
    area = unary_union(polys(podium))
    P = Patch(area.buffer(8).bounds, pad=10)
    G, s, y, ybot, top = mapping(P, area, k, tower_scale)
    Z = lidar_heights(P, area, open_w=3)
    t = np.load(OUT / "trees.npz")
    c = area.centroid
    near = np.hypot(t["e"] - c.x, t["n"] - c.y) < 120
    E, N = P.centres()
    crown = np.zeros(P.shape, bool)
    for e, n, r in zip(t["e"][near], t["n"][near], t["radius"][near]):
        crown |= np.hypot(E - e, N - n) < r
    inside = P.mask(area)
    Z = fill_nearest(Z, inside & ~crown)

    def colour(e, n, z, slope):
        return np.where((slope < SNOW_SLOPE)[:, None], np.array(SNOW, float), np.array(CC_GRANITE, float))
    parts = []
    for p in polys(area):
        T = cells_over(p, 1.0)
        parts.append(surface(T, P.sample(Z, T[..., 0], T[..., 1]), y, colour))
        parts += walls(p, lambda e, n: np.full(np.shape(e), ybot),
                       lambda e, n: y(e, n, P.sample(Z, e, n)), Band(CC_GRANITE), step=1.0)
    m = merge(parts)
    export_glb({"columbia_center_plaza-col": m}, ASSETS / "columbia_center_plaza.glb")
    zin = P.dsm[inside & ~crown]
    info = {
        "glb": "res://assets/columbia_center_plaza.glb", "lidar_check": True, "scale": s, "ground_plane": G.plane,
        "osm_way": CC_WAY, "faces": int(len(m.faces)),
        "measured": {"area_m2": round(area.area),
                     "surface_p5_p95_m": [round(float(np.percentile(zin, q)), 1) for q in (5, 95)],
                     "tree_crown_cells_flattened": int((inside & crown).sum())},
        "sources": SOURCES["columbia_center"][:2],
    }
    return info, info["glb"]


# --------------------------------------------------------- Central Library ----
# Block frame: origin at the OSM footprint's centroid, A toward 4th Avenue (bearing 237.7 deg),
# B toward Spring Street (327.7 deg). Each street side's skin is a piecewise-linear profile
# (outward distance from the origin against true height, m NAVD88), measured from the
# full-density 2021 returns (their points on each face, side-on and through the glass):
#   5th Ave  skirt leaning in from the Living Room floor (58.3) to 74.5, the book spiral's face,
#            then the headquarters' underside leaning out to its face (36.2) from 83 to 92.
#   4th Ave  the street-level glass wall under the cantilever, its soffit out to 37.5 at 67, a
#            short face back to the spiral (34), the reading room's sloped roof above 86.
#   Madison  skirt from 37.5 up to 20.5, the spiral, the headquarters' underside out to 28.
#   Spring   the street-level wall, a short soffit to the spiral (34.5), the sloped roof above 87.
# The two roof slopes, the Madison skirt and the flat roof are fitted to the 1 m surface at build
# time (it reads slopes ~1.3 m wide, see the Smith Tower note); the rest are these constants.
LIB_WAY = "37056442"
LIB_ORIGIN = (550157.45, 5272802.52)
LIB_BEARING = 237.675
LIB_ZBOT, LIB_ZCUT = 40.0, 83.0
LIB_SIDES = {
    "5th": [(58.3, 35.5), (74.5, 27.0), (83.0, 27.0), (92.0, 36.2)],
    "4th": [(57.5, 22.5), (67.0, 37.5), (73.0, 34.0)],
    "madison": [(58.0, 37.5), (73.0, 20.5), (81.0, 20.5), (91.0, 28.0)],
    "spring": [(60.0, 32.5), (66.0, 34.5)],
}
# Corner cuts (two A, B points on each cut line): the street-level footprint's chamfers below
# 83 m, the top block's own above.
LIB_CHAMFER_LOW = {"4m": ((25.0, -36.4), (34.3, -19.9)), "4s": ((33.8, 35.4), (37.9, 31.2)),
                   "5s": ((-36.1, 25.9), (-28.0, 35.3))}
LIB_CHAMFER_TOP = {"4m": ((22.0, -28.0), (34.0, -20.4)), "5s": ((-37.0, 22.5), (-28.5, 34.5))}
LIB_DIAMOND = (1.6, 2.8, 0.16)     # diamond width, height (Godot m, up the face), mullion width; published 4 x 7 ft
# Ring order: Madison side, 4m cut, 4th side, 4s cut, Spring side, 5s cut, 5th side, 5m cut. At
# each corner, the directions back along the side before and after it.
LIB_CORNERS = (("4m", (-1, 0), (0, 1)), ("4s", (0, -1), (-1, 0)), ("5s", (1, 0), (0, -1)), ("5m", (0, 1), (1, 0)))


def side_at(prof, z):
    zs, ds = zip(*prof)
    return float(np.interp(z, zs, ds))


def inward(p0, p1):
    """Unit normal of the cut line p0-p1 pointing toward the frame origin."""
    t = np.asarray(p1, float) - np.asarray(p0, float)
    nin = np.array([t[1], -t[0]]) / np.linalg.norm(t)
    return nin if np.dot(nin, -np.asarray(p0, float)) > 0 else -nin


def octagon(d, cuts):
    """The ring of 8 (A, B) vertices for side distances d, with corner cuts."""
    a5, a4, bm, bs = -d["5th"], d["4th"], -d["madison"], d["spring"]
    corner = {"4m": (a4, bm), "4s": (a4, bs), "5s": (a5, bs), "5m": (a5, bm)}
    ring = []
    for key, back0, back1 in LIB_CORNERS:
        c = np.array(corner[key], float)
        if key not in cuts:
            ring += [c, c]
            continue
        p0 = np.asarray(cuts[key][0], float)
        nin = inward(*cuts[key])
        f = np.dot(nin, c - p0)
        if f >= 0:
            ring += [c, c]
            continue
        for back in (back0, back1):
            back = np.array(back, float)
            ring.append(c + back * (-f / np.dot(nin, back)))
    return np.array(ring)


def central_library(b, k, tower_scale):
    rows = osm_rows(b, LIB_WAY)
    osm = unary_union(list(b.geometry[rows]))
    P = Patch(osm.buffer(15).bounds, pad=10)
    G, s, y, ybot, top = mapping(P, osm, k, tower_scale)
    ua, ub = axes(LIB_BEARING)
    o = np.array(LIB_ORIGIN)

    def to_en(ab):
        ab = np.atleast_2d(np.asarray(ab, float))
        return o + np.outer(ab[:, 0], ua) + np.outer(ab[:, 1], ub)

    def hint(n3):
        """Godot-space direction with the same sense as a true-space (A, B, z) normal."""
        d = n3[0] * ua + n3[1] * ub
        return np.array([d[0], n3[2], -d[1]])

    E, N = P.centres()
    A = (E - o[0]) * ua[0] + (N - o[1]) * ua[1]
    B = (E - o[0]) * ub[0] + (N - o[1]) * ub[1]
    z = P.dsm

    def fit(u, sel):
        return np.linalg.lstsq(np.column_stack([np.ones(sel.sum()), u[sel]]), z[sel], rcond=None)[0]
    flat_m = (A > -30) & (A < 14) & (B > -22) & (B < 12)
    z_top = float(np.median(z[flat_m & (np.abs(z - np.median(z[flat_m])) < 1.0)]))
    c4 = fit(A, (A > 23) & (A < 32) & (np.abs(B) < 20))                  # 4th Ave roof slope: z = c0 + c1 A
    cs = fit(B, (B > 19) & (B < 32) & (np.abs(A) < 20))                  # Spring St roof slope
    cm = fit(-B, (-B > 30.0) & (-B < 36.0) & (np.abs(A) < 20) & (z < 70))  # Madison skirt: z = c0 + c1 (-B)
    prof = {kk: list(v) for kk, v in LIB_SIDES.items()}
    prof["madison"] = [(cm[0] + cm[1] * 37.5, 37.5), (cm[0] + cm[1] * 20.5, 20.5)] + prof["madison"][2:]

    # Lower part: octagon rings at every break height, lofted into faces.
    zs = sorted({zz for p in prof.values() for zz, _ in p if zz < LIB_ZCUT} | {LIB_ZBOT})
    rings = []
    for zz in zs + [LIB_ZCUT]:
        d = {kk: side_at([(LIB_ZBOT - 1, p[0][1])] + p + [(200.0, p[-1][1])], zz) for kk, p in prof.items()}
        rings.append((zz, octagon(d, LIB_CHAMFER_TOP if zz >= LIB_ZCUT else LIB_CHAMFER_LOW)))
    faces = []                                        # (Godot polygon, outward hint, z0, z1)
    for (z0, r0), (z1, r1) in zip(rings[:-1], rings[1:]):
        for i in range(8):
            j = (i + 1) % 8
            ab = np.array([r0[i], r0[j], r1[j], r1[i]])
            T3 = np.column_stack([ab, [z0, z0, z1, z1]])
            n3 = newell(T3)
            if np.linalg.norm(n3[:2]) < 1e-9:
                continue
            if np.dot(n3[:2], ab.mean(0)) < 0:
                n3 = -n3
            Q = eng(np.column_stack([to_en(ab), [z0, z0, z1, z1]]), y)
            if z0 == LIB_ZBOT:
                Q[:2, 1] = ybot
            faces.append((Q, n3, z0, z1))

    # Top block above the cut: an intersection of half-spaces n.(A, B, z) + c <= 0.
    g5, gm = (36.2 - 27.0) / (92.0 - 83.0), (28.0 - 20.5) / (91.0 - 81.0)
    hs = [[0, 0, -1, LIB_ZCUT],                                             # 0: the cut (not drawn)
          [1, 0, 0, -prof["4th"][-1][1]], [0, 1, 0, -prof["spring"][-1][1]],
          [-1, 0, 0, -36.2], [0, -1, 0, -28.0],
          [-1, 0, -g5, -(27.0 - 83.0 * g5)], [0, -1, -gm, -(20.5 - 81.0 * gm)],
          [0, 0, 1, -z_top],                                                # 7: the flat roof
          [-c4[1], 0, 1, -c4[0]], [0, -cs[1], 1, -cs[0]]]
    for p0, p1 in LIB_CHAMFER_TOP.values():
        nin = inward(p0, p1)
        hs.append([-nin[0], -nin[1], 0, float(np.dot(nin, p0))])
    hs = np.array(hs, float)
    hs /= np.linalg.norm(hs[:, :3], axis=1, keepdims=True)
    V3 = HalfspaceIntersection(hs, np.array([0.0, 0.0, LIB_ZCUT + 6.0])).intersections
    roof_poly = None
    for idx, h in enumerate(hs):
        on = np.abs(V3 @ h[:3] + h[3]) < 1e-6
        if idx == 0 or on.sum() < 3:
            continue
        pts = np.unique(np.round(V3[on], 6), axis=0)
        if len(pts) < 3:
            continue
        U, W = frame(h[:3])
        c = pts.mean(0)
        pts = pts[np.argsort(np.arctan2((pts - c) @ W, (pts - c) @ U))]
        en = to_en(pts[:, :2])
        if idx == 7:
            roof_poly = Polygon(en).buffer(0)
        faces.append((eng(np.column_stack([en, pts[:, 2]]), y), h[:3], float(pts[:, 2].min()), float(pts[:, 2].max())))

    # Paint: glass by kind, the mullion lattice on every face but the flat roof.
    w, hgt, m = LIB_DIAMOND
    paint = []
    for Q, n3, z0, z1 in faces:
        pm = planar(Q, (0, 0, 0), hint(n3))
        if pm is None:
            continue
        V, F, _ = pm
        n = newell(V[F[0]])
        up = n3[2] / np.linalg.norm(n3)                                     # true-space slope of the face
        if up > 0.99:                                                       # the flat roof
            paint.append((V, F, np.tile(SNOW, (len(V), 1))))
            continue
        if abs(up) < 0.05 and z1 <= 60.5:
            rgb, kind, lw, lh = LIB_CLEAR, "grid", 1.6, 4.4                 # street-level storefront glass
        elif up > 0.05 or (abs(up) < 0.05 and z0 >= 85.0):
            rgb, kind, lw, lh = LIB_GLASS_LIGHT, "diag", w, hgt
        else:
            rgb, kind, lw, lh = LIB_GLASS_DARK, "diag", w, hgt
        paint.append((V, F, np.tile(rgb, (len(V), 1))))
        paint += lattice(V, n, lw, lh, m, LIB_MULLION, kind=kind)

    # Rooftop: the headquarters' roof structures as the surface shows them.
    nodes = []
    if roof_poly is not None:
        nodes = tighten(P, z, level_tree(P, z, roof_poly.buffer(-1.0), (z_top + 1.5, z_top + 5.0), min_area=4.0, tol=0.8))
        _, rp = terrace_parts(nodes, y, ybot, lambda nd: (Band(STEEL_LIGHT), "paint"), base_z=z_top)
        paint += rp
    mp = merge(paint)
    mp, door_panes = secret_library.cut_doors(mp, LIB_ORIGIN, ua, ub, k)
    export_glb({"central_library-col": mp}, ASSETS / "central_library.glb")
    outline = unary_union([Polygon(to_en(r)).buffer(0) for _, r in rings] + ([roof_poly] if roof_poly else []))
    ground = float(b.base[rows].min())
    zmax = float(np.percentile(z[P.mask(osm)], 99.9))
    info = {
        "glb": "res://assets/central_library.glb", "lidar_check": True, "scale": s, "ground_plane": G.plane,
        "osm_way": LIB_WAY, "replaced_rows": int(rows.sum()), "faces": int(len(mp.faces)),
        "measured": {
            "ground_4th_ave_m": round(ground, 2), "living_room_floor_5th_ave_m": 58.3, "roof_m": round(z_top, 2),
            "roof_above_4th_ave_m": round(z_top - ground, 1), "rooftop_m": round(zmax, 1),
            "rooftop_above_4th_ave_m": round(zmax - ground, 1),
            "roof_slope_4th_deg": round(math.degrees(math.atan(-c4[1])), 1),
            "roof_slope_spring_deg": round(math.degrees(math.atan(-cs[1])), 1),
            "madison_skirt_deg": round(math.degrees(math.atan(-cm[1])), 1),
            "overhang_4th_ave_m": round(prof["4th"][1][1] - prof["4th"][0][1], 1),
            "overhang_5th_ave_m": round(36.2 - 27.0, 1), "overhang_madison_m": round(28.0 - 20.5, 1),
            "top_down_outline_m2": round(outline.area), "osm_footprint_m2": round(osm.area),
            "street_level_footprint_m2": round(Polygon(to_en(rings[0][1])).buffer(0).area),
            "planar_faces": len(faces), "rooftop_structures": len(nodes),
        },
        "published": {"roof_m": 56.39, "architectural_m": 60, "floors": 11, "diamond_ft": [4, 7]},
        "sources": SOURCES["central_library"],
        "interior": secret_library.build(LIB_ORIGIN, ua, ub, k, door_panes),
    }
    return rows, {"central_library": info}, [info["glb"]], [outline]


SOURCES = {
    "smith_tower": [
        "King County 2021 lidar (USGS 3DEP WA_KingCo_1_2021): data/out/dsm_1m.tif and the full-density EPT returns (crown)",
        "NGS intersection station SY4513 'SEATTLE SMITH BUILDING FLAGPOLE' (data/raw/ngs/marks.json): the tower axis",
        "OSM way 52781661 (outline and building:part)",
        "Wikipedia, 'Smith Tower' (https://en.wikipedia.org/wiki/Smith_Tower): 38 storeys, 462 ft (141 m), "
        "35th-floor observation deck, 8 ft (2.4 m) glass dome, white terra cotta above a granite base",
        "Photo: 'Seattle - Smith Tower 01.jpg', Joe Mabel, CC BY-SA 3.0, https://commons.wikimedia.org/wiki/File:Seattle_-_Smith_Tower_01.jpg",
        "Photo: 'Seattle - Smith Tower detail 01.jpg', Joe Mabel, CC BY-SA 4.0, https://commons.wikimedia.org/wiki/File:Seattle_-_Smith_Tower_detail_01.jpg",
        "Photo: 'Seattle-Smith-Tower-seen-from-Columbia-Center-2336.jpg', Vmenkov, CC BY-SA 3.0, "
        "https://commons.wikimedia.org/wiki/File:Seattle-Smith-Tower-seen-from-Columbia-Center-2336.jpg",
        "Photo: 'Torre Smith, Seattle, Washington, Estados Unidos, 2017-09-02, DD 11.jpg', Diego Delso, CC BY-SA 4.0, "
        "https://commons.wikimedia.org/wiki/File:Torre_Smith,_Seattle,_Washington,_Estados_Unidos,_2017-09-02,_DD_11.jpg",
    ],
    "columbia_center": [
        "King County 2021 lidar (USGS 3DEP WA_KingCo_1_2021): data/out/dsm_1m.tif",
        "OSM way 107124288 (two building:part rows; building:colour #594939)",
        "Wikipedia, 'Columbia Center' (https://en.wikipedia.org/wiki/Columbia_Center): 76 storeys, 933 ft (284 m) "
        "architectural, roof 937 ft (286 m), three concave facades with two setbacks, Rosa Purino Carnelian granite base",
        "NAIP 0.6 m aerial (USGS ImageServer USGSNAIPImagery): roof and glass colour",
        "Photo: 'Columbia Center from Smith Tower (2026).jpg', SounderBruce, CC BY-SA 4.0, "
        "https://commons.wikimedia.org/wiki/File:Columbia_Center_from_Smith_Tower_(2026).jpg",
        "Photo: 'Columbia Center, by Ww7021.jpg', Ww7021, public domain, https://commons.wikimedia.org/wiki/File:Columbia_Center,_by_Ww7021.jpg",
    ],
    "central_library": [
        "King County 2021 lidar (USGS 3DEP WA_KingCo_1_2021): data/out/dsm_1m.tif and the full-density EPT returns (side profiles)",
        "OSM way 37056442 (footprint, the block frame)",
        "Wikipedia, 'Seattle Central Library' (https://en.wikipedia.org/wiki/Seattle_Central_Library): 11 storeys, roof "
        "185 ft (56.39 m), 4th Ave entrance at level 1, 5th Ave entrance at level 3 (Living Room), Books Spiral levels 6-9, "
        "Reading Room level 10",
        "M. Sullivan, Bluffton University, 'Seattle Central Library: the north and west sides' "
        "(https://homepages.bluffton.edu/~SULLIVANM/washington/seattle/library/northandwest.html): diamonds 7 ft tall, "
        "4 ft wide; the 4th Ave entrance under a giant cantilevered section",
        "Diagram: 'SPL platforms.jpg', Oikema 0, CC BY-SA 4.0, https://commons.wikimedia.org/wiki/File:SPL_platforms.jpg",
        "Photo: 'Seattle (WA, USA), Seattle Central Library -- 2022 -- 200930.jpg', Dietmar Rabich, CC BY-SA 4.0, "
        "https://commons.wikimedia.org/wiki/File:Seattle_(WA,_USA),_Seattle_Central_Library_--_2022_--_200930.jpg",
        "Photo: 'Seattle (6252667460).jpg', Guilhem Vellut, CC BY 2.0, https://commons.wikimedia.org/wiki/File:Seattle_(6252667460).jpg",
        "Photo: 'Seattle Central Library 01.jpg', Joe Mabel, CC BY-SA 3.0, https://commons.wikimedia.org/wiki/File:Seattle_Central_Library_01.jpg",
        "Photo: 'Seattle Central Library by architect Rem Koolhaas, view from 5th Ave.jpg', DVD R W, CC BY-SA 3.0, "
        "https://commons.wikimedia.org/wiki/File:Seattle_Central_Library_by_architect_Rem_Koolhaas,_view_from_5th_Ave.jpg",
        "Photo: 'Seattle Central Library 02.jpg', Ɱ, CC BY-SA 4.0, https://commons.wikimedia.org/wiki/File:Seattle_Central_Library_02.jpg",
        "NAIP 0.6 m aerial (USGS ImageServer USGSNAIPImagery): roof colour",
    ],
}


# --------------------------------------------------- Pioneer Square pergola ----
# Julian F. Everett's cast-iron and glass pergola (1909) at First Avenue and Yesler Way, rebuilt from its own
# ironwork on a steel core by Seidelhuber Iron & Bronze Works after a truck knocked it down on 15 January 2001.
# The maples over it are the first-return surface there (the DSM stands 21-26 m over the ground), but the
# full-density 2021 returns under their crowns show its roof, level along an arc: a flat top and a cornice deck
# round it. Frame: u along the arc's centre line (the ridge) from its west end, v across it toward the arc's
# centre (north); heights z are true metres NAVD88.
PERGOLA_WAY = "52782041"
PIONEER_PLACE_WAY = "52781879"                  # OSM Pioneer Square (the place round the pergola): its trees are Acer
PERGOLA_ARC = (550062.26, 5272286.68, 22.87)    # the ridge line's centre of curvature (E, N) and radius
PERGOLA_ENDS = (-103.54, -52.46)                # its ends, deg from east (the roof returns' 0.5 and 99.5 percentiles)
PERGOLA_W = 2.33                                # the cornice's face either side of the ridge line (returns: 2.32, 2.33)
PERGOLA_TOP = (13.21, 0.90)                     # the flat top: height (median of 416 returns), half width
PERGOLA_DECK = (12.29, 1.50)                    # the cornice deck: height (364 returns) and inner edge, where the glass
                                                # hips rise to the top's edge
PERGOLA_FASCIA = 11.70                          # the entablature's foot, 0.6 m under the deck (photographs, estimate)
PERGOLA_VAULT = (1.75, 12.85)                   # the glass vault: springing half width, crown (estimates)
PERGOLA_COLS = (6, 1.88, 10.80, 0.45)           # columns a row; rows at v = +-1.88; capital tops; the end columns' inset
                                                # (12 columns: Seattle Times; the rest photographs, estimates)
PERG_IRON = (44, 56, 50)                        # dark green paint (photographs)
PERG_GLASS = (150, 168, 172)                    # the glass hips from outside, the sky in them
PERG_VAULT_RGB = (214, 220, 212)                # the glass vault from below, lit through it
PERG_GLOBE = (240, 236, 222)
PERGOLA_SOURCES = [
    "Full-density 2021 returns (USGS 3DEP WA_KingCo_1_2021, public domain) under the trees' crowns: the roof's arc "
    "(centre E 550062.26 N 5272286.68, ridge radius 22.87 m, 51.1 deg, 20.4 m), cornice face +-2.33 m (4.66 m wide), "
    "flat top 13.21 m (1.8 m wide), cornice deck 12.29 m; bare earth 8.05-8.52 m under it (dem_1m.tif)",
    "OSM way 52782041 (amenity=shelter, historic, start_date 1909, NRHP 71000875; its outline agrees within 0.2 m)",
    "Wikipedia, 'Pioneer Square pergola' (https://en.wikipedia.org/wiki/Pioneer_Square_pergola): Julian F. Everett, "
    "opened 23 September 1909; 60 ft (18 m) long, 16 ft (4.9 m) high; cast iron and glass; destroyed by a semi-truck "
    "15 January 2001, reopened 17 August 2002 with twelve Corinthian columns and sixteen arches on a steel skeleton",
    "Seattle Times, 15 Aug 2002 (https://archive.seattletimes.com/archive/20020815/pergola15m/pergola-gets-finishing-"
    "touches-before-its-restoration-party): 12 ornate Corinthian-style columns, 16 arches, a 60-foot glass-paned "
    "canopy, light globes; column lengths varied",
    "Seattle Times, 18 Aug 2002 (https://archive.seattletimes.com/archive/20020818/pergola18m/rebuilt-pergola-a-gift-"
    "to-history-and-civic-pride): cast- and wrought-iron, copper rosettes, a 40,000-pound steel skeleton",
    "HistoryLink (https://historylink.org/File/3920): rebuilt by Seidelhuber Iron & Bronze Works from the wreckage",
    "Photo: 'Pioneer Square Pergola 01.jpg', Joe Mabel, CC BY-SA 3.0, "
    "https://commons.wikimedia.org/wiki/File:Pioneer_Square_Pergola_01.jpg (end arch, vault, cresting, finials, globes)",
    "Photo: 'Pioneer Square Pergola 03.jpg', Joe Mabel, CC BY-SA 3.0, "
    "https://commons.wikimedia.org/wiki/File:Pioneer_Square_Pergola_03.jpg (columns, side arches, paint)",
    "Photo: 'Pioneer Square pergola, 1910 (3441568843).gif', Seattle Municipal Archives, CC BY 2.0, "
    "https://commons.wikimedia.org/wiki/File:Pioneer_Square_pergola,_1910_(3441568843).gif (plan, end arches)",
]


def hull_painted(P, paint):
    """Closed convex solid round Godot points P, wound outward; paint(unit normal) -> rgb, one per face."""
    P = np.asarray(P, float)
    F = ConvexHull(P).simplices.copy()
    n = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
    flip = np.einsum("ij,ij->i", n, P[F].mean(1) - P.mean(0)) < 0
    F[flip] = F[flip][:, ::-1]
    n[flip] *= -1
    n /= np.linalg.norm(n, axis=1, keepdims=True)
    return P[F].reshape(-1, 3), np.arange(3 * len(F)).reshape(-1, 3), np.repeat([paint(m) for m in n], 3, axis=0)


def iron_ring(c, along, r_out, r_in, thick, rgb, seg=8):
    """An upright ring (cresting, scrollwork): centre c (Godot), in the plane of the horizontal `along` and up."""
    along = np.asarray(along, float) / np.linalg.norm(along)
    nrm = np.cross(along, [0.0, 1.0, 0.0])
    a = np.linspace(0, 2 * math.pi, seg, endpoint=False)
    d = np.outer(np.cos(a), along) + np.outer(np.sin(a), [0.0, 1.0, 0.0])
    V = np.vstack([c + r * d + side * thick / 2 * nrm for side in (1, -1) for r in (r_out, r_in)])
    F, want = [], []
    for j in range(seg):
        j2 = (j + 1) % seg
        mid = d[j] + d[j2]
        for a0, b0, w in ((0, 1, nrm), (2, 3, -nrm), (0, 2, mid), (1, 3, -mid)):   # front, back, outside, inside
            F += [[a0 * seg + j, a0 * seg + j2, b0 * seg + j2], [a0 * seg + j, b0 * seg + j2, b0 * seg + j]]
            want += [w, w]
    return V, oriented(V, F, np.array(want)), np.tile(rgb, (len(V), 1))


def pergola(b, k, tower_scale):
    ce, cn, R = PERGOLA_ARC
    t0, t1 = np.radians(PERGOLA_ENDS)
    L = R * (t1 - t0)
    W = PERGOLA_W
    zt, half_t = PERGOLA_TOP
    zd, foot = PERGOLA_DECK
    zf = PERGOLA_FASCIA
    vs, crown = PERGOLA_VAULT
    n_col, v_row, zk, inset = PERGOLA_COLS

    def en(u, v):
        th = t0 + np.asarray(u, float) / R
        rho = R - np.asarray(v, float)
        return ce + rho * np.cos(th), cn + rho * np.sin(th)

    def along(u):                                          # Godot direction of +u
        th = t0 + u / R
        return np.array([-math.sin(th), 0.0, -math.cos(th)])

    def across(u):                                         # Godot direction of +v
        th = t0 + u / R
        return np.array([-math.cos(th), 0.0, math.sin(th)])
    us = np.linspace(0, L, 81)
    (eo, no), (ei, ni) = en(us, -W), en(us[::-1], W)
    plan = Polygon(np.column_stack([np.r_[eo, ei], np.r_[no, ni]]))
    P = Patch(plan.bounds, pad=10)
    G = ground_plane(P, plan)
    s = float(structure_scale(zt - float(G(*plan.centroid.coords[0])), tower_scale))   # its own height, not the trees'

    def y(e, n, z):
        g = G(e, n)
        return engine_y(g, k) + s * (np.asarray(z, float) - g)
    ybot = engine_y(float(P.dem[P.mask(plan.buffer(3)) & (P.dem > -1000)].min()), k) - 2.0

    def p3(u, v, z):
        u, v, z = np.broadcast_arrays(*(np.atleast_1d(np.asarray(q, float)) for q in (u, v, z)))
        e, n = en(u, v)
        return np.column_stack([gx(e), y(e, n, z), gz(n)])

    def iron(_):
        return PERG_IRON

    def edge(u, v):
        return np.minimum(W - np.abs(v), np.minimum(u, L - u))

    def z_top(u, v):                                       # flat top, glass hips (ends too), cornice deck
        return zd + (zt - zd) * np.clip((edge(u, v) - (W - foot)) / (foot - half_t), 0, 1)

    def z_under(u, v):                                     # the vault, easing to the cornice at the ends
        ramp = np.clip((np.minimum(u, L - u) - (W - vs)) / 1.32, 0, 1)
        return zf + (crown - zf) * np.clip(1 - (np.asarray(v) / vs) ** 2, 0, 1) * ramp

    # The roof: convex pieces between the breaklines of its top and underside.
    ends = np.array([0.0, W - vs, W - foot, W - half_t])
    ub = np.unique(np.round(np.r_[ends, np.linspace(W - half_t, L - W + half_t, 30), L - ends], 6))
    vb = np.array([-W, -vs, -foot, -1.2, -half_t, -0.45, 0.0, 0.45, half_t, 1.2, foot, vs, W])
    parts = []
    for ua, ub_ in zip(ub[:-1], ub[1:]):
        for va, vb_ in zip(vb[:-1], vb[1:]):
            U, V = np.array([ua, ub_, ub_, ua]), np.array([va, va, vb_, vb_])
            vault = max(abs(va), abs(vb_)) <= vs + 1e-6 and W - vs - 1e-6 <= ua and ub_ <= L - W + vs + 1e-6
            under = PERG_VAULT_RGB if vault else PERG_IRON

            def paint(m, under=under):
                return SNOW if m[1] > 0.75 else PERG_GLASS if m[1] > 0.2 else under if m[1] < -0.2 else PERG_IRON
            parts.append(hull_painted(np.vstack([p3(U, V, z_top(U, V)), p3(U, V, z_under(U, V))]), paint))
    for u in ub[(ub > W - vs + 0.3) & (ub < L - W + vs - 0.3)]:      # glazing bars under the vault
        for va, vb_ in zip(vb[1:-2], vb[2:-1]):
            U, V = np.array([u - 0.025, u + 0.025] * 2), np.array([va, va, vb_, vb_])
            zu = z_under(U, V)
            parts.append(hull_painted(np.vstack([p3(U, V, zu + 0.01), p3(U, V, zu - 0.05)]), iron))

    # Columns: an octagonal plinth, a fluted shaft with an acanthus collar and a bell capital under its abacus.
    u_cols = np.linspace(inset, L - inset, n_col)
    oct_a = np.pi / 8 + np.arange(8) * np.pi / 4
    for u_c in u_cols:
        for side in (-1, 1):
            e, n = (float(q[0]) for q in en([u_c], [side * v_row]))
            g = float(P.sample(P.dem, e, n))
            for r_, z0, z1 in ((0.336, None, g + 0.50), (0.38, g + 0.50, g + 0.58)):
                y0 = ybot if z0 is None else float(y(e, n, z0))
                ring = np.column_stack([gx(e + r_ * np.cos(oct_a)), np.zeros(8), gz(n + r_ * np.sin(oct_a))])
                parts.append(hull_painted(np.vstack([ring + [0, y0, 0], ring + [0, float(y(e, n, z1)), 0]]), iron))
            rows = [(g + 0.58, 0.0), (g + 0.58, 0.19), (g + 1.25, 0.19), (g + 1.25, 0.23), (g + 1.42, 0.23),
                    (g + 1.42, 0.155), (zk - 0.40, 0.135), (zk - 0.40, 0.17), (zk - 0.35, 0.17), (zk - 0.35, 0.15),
                    (zk - 0.10, 0.29)]
            Vl, Fl = lathe(e, n, [(float(y(e, n, z_)), r_) for z_, r_ in rows], apex=float(y(e, n, zk - 0.10)), seg=12)
            parts.append((Vl, Fl, np.tile(PERG_IRON, (len(Vl), 1))))
            c0 = p3(u_c, side * v_row, zk)[0]
            box = [c0 + du * 0.3 * along(u_c) + dv * 0.3 * across(u_c) + [0, dz, 0]
                   for du in (-1, 1) for dv in (-1, 1) for dz in (-0.10, 0.0)]
            parts.append(hull_painted(box, iron))                       # abacus
            parts.append(iron_ring(p3(u_c, side * v_row, zk + 0.5)[0], along(u_c), 0.2, 0.16, 0.04, PERG_IRON))

    def arch_band(pts_at, n_seg):
        """Convex pieces of an arch: pts_at(t) -> its section's 4 Godot points at t in [0, 1]."""
        ts = np.linspace(0, 1, n_seg + 1)
        return [hull_painted(np.vstack([pts_at(a), pts_at(b_)]), iron) for a, b_ in zip(ts[:-1], ts[1:])]

    # Arches: ten along the sides (column to column, crown at the entablature's foot) and six across, under the
    # vault (the end ones under the end cornice).
    for side in (-1, 1):
        for ua, ub_ in zip(u_cols[:-1], u_cols[1:]):
            def side_pts(t, ua=ua, ub_=ub_, side=side):
                zi = zk + (zf - zk) * math.sqrt(max(0.0, 1 - (2 * t - 1) ** 2))
                u = ua + t * (ub_ - ua)
                return np.vstack([p3(u, side * v_row + dv, z_) for dv in (-0.06, 0.06) for z_ in (zi, zi + 0.14)])
            parts += arch_band(side_pts, 10)
    for i, u_c in enumerate(u_cols):
        top_ = zf if i in (0, n_col - 1) else crown - 0.2

        def cross_pts(t, u_c=u_c, top_=top_):
            phi = math.pi * t
            v, zi = -v_row * math.cos(phi), zk + (top_ - zk) * math.sin(phi)
            return np.vstack([p3(u_c + du, v, z_) for du in (-0.06, 0.06) for z_ in (zi, zi + 0.15)])
        parts += arch_band(cross_pts, 14)

    # Globe lamps: one under the vault in each bay, one under each side arch's crown.
    def globe(u, v, zc, r, z_hang):
        e, n = (float(q[0]) for q in en([u], [v]))
        prof = [(float(y(e, n, zc + r * math.sin(a))), r * math.cos(a)) for a in np.linspace(-math.pi / 2, math.pi / 3, 6)]
        Vg, Fg = lathe(e, n, [(prof[0][0], 0.0)] + prof[1:], apex=float(y(e, n, zc + r)), seg=8)
        rod = [p3(u, v, z_)[0] + dx * 0.02 * along(u) + dz_ * 0.02 * across(u)
               for z_ in (zc + r * 0.8, z_hang + 0.05) for dx in (-1, 1) for dz_ in (-1, 1)]
        return [(Vg, Fg, np.tile(PERG_GLOBE, (len(Vg), 1))), hull_painted(rod, iron)]
    for ua, ub_ in zip(u_cols[:-1], u_cols[1:]):
        um = (ua + ub_) / 2
        parts += globe(um, 0.0, 12.0, 0.2, float(z_under(np.array([um]), np.array([0.0]))[0]))
        for side in (-1, 1):
            parts += globe(um, side * v_row, 11.39, 0.16, zf)

    # Urn finials on the deck's corners; cresting: rings on a rail round the deck's edge and the top's edge.
    for u in (0.22, L - 0.22):
        for side in (-1, 1):
            e, n = (float(q[0]) for q in en([u], [side * (W - 0.22)]))
            Vu, Fu = lathe(e, n, [(float(y(e, n, zd + dz)), r_) for dz, r_ in
                                  ((0, 0.0), (0, 0.10), (0.10, 0.10), (0.16, 0.15), (0.30, 0.07), (0.40, 0.12), (0.50, 0.05))],
                           apex=float(y(e, n, zd + 0.66)), seg=8)
            parts.append((Vu, Fu, np.tile(PERG_IRON, (len(Vu), 1))))

    def cresting(v_edge, u0, u1, z0, r, pitch, top_rail):
        """Rings standing on a rail round the rectangle u0..u1 x -v_edge..v_edge (in the frame) at height z0."""
        out = []
        for side in (-1, 1):                               # the long sides, rings spaced `pitch` along each arc
            v = side * v_edge
            du = pitch * R / (R - v)
            for u in np.arange(u0 + du / 2, u1, du):
                out.append(iron_ring(p3(u, v, z0 + 0.03 + r)[0], along(u), r, r - 0.03, 0.03, PERG_IRON))
        for u in (u0, u1):                                 # the ends
            for v in np.arange(-v_edge + pitch / 2, v_edge, pitch):
                out.append(iron_ring(p3(u, v, z0 + 0.03 + r)[0], across(u), r, r - 0.03, 0.03, PERG_IRON))
        for zr in (z0, z0 + 2 * r + 0.03) if top_rail else (z0,):
            cu = np.linspace(u0, u1, max(2, int((u1 - u0) / 1.0) + 1))
            for side in (-1, 1):
                for a, b_ in zip(cu[:-1], cu[1:]):
                    out.append(hull_painted(p3([a, b_, a, b_] * 2, [side * v_edge + dv for dv in (-0.02, -0.02, 0.02, 0.02)] * 2,
                                               [zr] * 4 + [zr + 0.03] * 4), iron))
            for u in (u0, u1):
                out.append(hull_painted(p3([u - 0.02, u + 0.02] * 4, [-v_edge, -v_edge, v_edge, v_edge] * 2,
                                           [zr] * 4 + [zr + 0.03] * 4), iron))
        return out
    parts += cresting(W - 0.06, 0.06, L - 0.06, zd, 0.13, 0.28, True)
    parts += cresting(half_t - 0.03, W - half_t + 0.03, L - W + half_t - 0.03, zt, 0.085, 0.2, False)

    mesh = merge(parts)
    export_glb({"pioneer_square_pergola-col": mesh}, ASSETS / "pioneer_square_pergola.glb")
    rows = b.intersects(plan).to_numpy() & b.osm_way_id.eq(PERGOLA_WAY).to_numpy()   # no building row stands for it
    place = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["osm_way_id"],
                          where=f"osm_way_id = '{PIONEER_PLACE_WAY}'").to_crs(CRS).geometry.iloc[0]
    place = max(polys(place), key=lambda p: p.area)
    g_mid = float(P.sample(P.dem, *plan.centroid.coords[0]))
    bay = (u_cols[1] - u_cols[0])
    info = {
        "glb": "res://assets/pioneer_square_pergola.glb", "lidar_check": False,
        "why_not_in_lidar": "the maples' crowns over it are the 1 m surface (21-26 m over the ground); its roof, "
                            "under them, is in the full-density returns, which set its plan, size and heights",
        "scale": s, "ground_plane": G.plane, "osm_way": PERGOLA_WAY, "replaced_rows": int(rows.sum()),
        "faces": int(len(mesh.faces)),
        "plan_ring_en": [[round(float(e), 2), round(float(n), 2)] for e, n in np.asarray(plan.exterior.coords)[::8]],
        "measured": {
            "length_along_ridge_m": round(L, 2), "width_m": 2 * W, "arc_radius_m": R, "arc_deg": round(PERGOLA_ENDS[1] - PERGOLA_ENDS[0], 1),
            "top_m": zt, "top_width_m": 2 * half_t, "cornice_deck_m": zd, "ground_mid_m": round(g_mid, 2),
            "top_over_ground_m": round(zt - g_mid, 2), "deck_over_ground_m": round(zd - g_mid, 2),
            "osm_outline_m2": 92.4, "plan_m2": round(plan.area, 1)},
        "built": {"columns": 2 * n_col, "arches": 2 * (n_col - 1) + n_col, "bay_on_ridge_line_m": round(bay, 2),
                  "column_rows_apart_m": 2 * v_row, "capital_top_m": zk, "entablature_foot_m": zf,
                  "vault_crown_m": crown, "globes": 3 * (n_col - 1), "finials": 4},
        "published": {"length_ft": 60, "height_ft": 16, "columns": 12, "arches": 16, "built": 1909, "rebuilt": 2002},
        "estimates": "column spacing and rows, capital and entablature heights, vault, arch rises, cresting and finials "
                     "from photographs",
        "colours": {"iron": list(PERG_IRON), "glass": list(PERG_GLASS), "vault": list(PERG_VAULT_RGB)},
        # The city's inventories leave out the place's trees, so the classifier guessed their kind and made four of
        # its eight crowns conifers, one of them through the pergola's roof. OSM maps them all as deciduous maples.
        "tree_deciduous": [[[round(float(e), 2), round(float(n), 2)] for e, n in place.exterior.coords]],
        "sources": PERGOLA_SOURCES + [
            "OSM way 52781879 (Pioneer Square): its natural=tree nodes are genus Acer, leaf_cycle deciduous"],
    }
    return rows, {"pioneer_square_pergola": info}, [info["glb"]]


# ------------------------------------------------------------------- entry ----

def build(b, k, tower_scale):
    """Smith Tower, Columbia Center (+ plaza), Central Library and pergola glbs; returns (drop, info, paths)."""
    drop = np.zeros(len(b), bool)
    info, paths = {}, []
    for fn in (smith_tower, columbia_center, central_library):
        rows, mi, mpaths, outlines = fn(b, k, tower_scale)
        for v, outline in zip(mi.values(), outlines):     # lidar "trees" on these roofs go with the rows
            v["tree_drop"] = tree_rings(outline, pad=0.5)
        drop |= rows
        info.update(mi)
        paths += mpaths
    rows, mi, mpaths = pergola(b, k, tower_scale)           # no tree_drop: the maples stand over it
    drop |= rows
    info.update(mi)
    paths += mpaths
    return drop, info, paths
