"""Gas Works Park (Richard Haag, opened 1975) on the north shore of Lake Union.

The park keeps the Seattle Gas Light Company's oil-gasification plant (1906-1956). Kite Hill is
in the terrain already; this module rebuilds the plant remnants that OSM maps as building rows:

  gasworks_towers     the fenced tower complex: the two 1937 Semet-Solvay generators with their
                      stacks (south pair), generator towers 3-6 (1947, 22 ft across, 50 ft tall),
                      their primary and secondary scrubbers and the two original secondary
                      scrubber tanks, the operating platforms between them and the elevated pipe
                      racks west of the towers. Lidar-checked.
  gasworks_piping     what the 1 m lidar cannot resolve: the goose-neck pipes and headers, the
                      tower-top railings, the spiral stair on the south generator, ladders and
                      the posts under the platforms (lidar_check False).
  gasworks_fence      the 2 m chain-link fence (OSM way 4835090, with barbed wire on top)
                      round the towers (lidar_check False: posts and wire are below lidar size).
  gasworks_play_barn  the exhauster-compressor building ("Play Barn") and the boiler house (the
                      Picnic Shelter): roofs are the lidar's median cross-section fitted with
                      planar faces and extruded along each building; the lower walls are open
                      on posts over the painted compressors. Lidar-checked.
  gasworks_absorbers  the free-standing columns east of the towers (the 80 ft oil absorber, the
                      pair joined by a pipe arch, the tower and pipe beside them). Lidar-checked.

Every lidar-checked model stands on lidarkit.mapping's ground plane (Godot y = E(G) + s (z - G),
E = config.engine_y); positions are OSM footprints refined to the lidar's top cells, heights are
the 2021 DSM (King County, 3x3 median). Colours: rust, dark rust and black steel from Joe Mabel's
2009 photographs; the barns' weathered grey boards and corrugated roofs and the bright paint of
the compressors from the same set. Every up-facing roof, cap and platform holds snow.
"""
import math

import geopandas as gpd
import numpy as np
from scipy import ndimage
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union

from config import CRS, ROOT, WORK, engine_y
from lidarkit import SNOW, Patch, mapping
from meshkit import beam, export_glb, gx, gz, lathe, merge, oriented, polys, prism

ASSETS = ROOT / "game" / "assets"

FENCE_WAY = "4835090"                      # "Gas Works Structure": barrier=fence, chain_link, height 2
BARN_WAYS = {"play_barn": "52137309", "picnic_shelter": "52137316"}     # both designation=Play Barn
ABSORBER_WAYS = ["406480498", "406480499", "406480500", "406480501", "406480502", "406480503", "406480507"]

RUST = (110, 60, 42)
RUST_LIGHT = (128, 72, 48)
RUST_DARK = (80, 50, 40)
BLACK = (48, 44, 42)
GRATING = (192, 196, 202)                  # snow-dusted steel grating seen from above
STEEL = (78, 74, 72)
FENCE = (150, 154, 156)
WIRE = (112, 114, 116)
BOARDS = (156, 158, 152)                   # weathered grey board and batten
BOARDS_GREEN = (128, 140, 132)
ROOF_GREY = (168, 170, 166)                # corrugated roofing on the steep faces and edges
GLAZING = (64, 76, 84)
POST = (118, 116, 110)
CONCRETE = (176, 172, 164)
PAINT = {"red": (176, 50, 40), "orange": (214, 98, 40), "yellow": (226, 186, 52), "purple": (118, 84, 148),
         "blue": (58, 104, 160), "white": (226, 226, 222), "grey": (150, 152, 152)}

# Tower complex elements: (name, east, north, radius m, kind). Centres are the OSM building
# circles (ways 191328724-736, 449626306-315, 986412515), refined to the lidar's top cells;
# radii from published sizes (towers 3-6: 22 ft outside diameter; primary scrubbers 11.5 ft;
# secondary scrubber 12 ft) or the OSM circles.
ELEMENTS = [
    ("tower_3", 549962.5, 5277106.0, 3.35, "generator"),
    ("tower_4", 549962.5, 5277097.0, 3.35, "generator"),
    ("tower_5", 549962.5, 5277083.5, 3.35, "generator"),
    ("tower_6", 549963.0, 5277073.5, 3.35, "generator"),
    ("semet_solvay_s", 549959.5, 5277041.0, 3.6, "semet"),
    ("semet_solvay_n", 549959.5, 5277049.5, 3.6, "semet"),
    ("stack_s", 549965.8, 5277041.5, 1.1, "stack"),
    ("stack_n", 549965.8, 5277049.5, 1.1, "stack"),
    ("primary_scrubber_n", 549953.0, 5277101.5, 1.75, "scrubber"),
    ("primary_scrubber_s", 549953.0, 5277078.5, 1.75, "scrubber"),
    ("secondary_scrubber", 549940.0, 5277090.0, 1.83, "scrubber"),
    ("old_scrubber_n", 549932.5, 5277099.0, 1.5, "tank"),
    ("old_scrubber_s", 549932.5, 5277094.5, 1.5, "tank"),
    ("scrubber_1937", 549950.5, 5277050.0, 2.0, "scrubber"),
    ("wash_box_1937", 549949.5, 5277041.5, 1.8, "tank"),
]
# Elevated pipe racks traced from the 2021 DSM (true metres east, north): 4-6 m above the ground.
RACKS = [
    [(549925.5, 5277110.0), (549927.5, 5277106.5), (549939.0, 5277106.5)],
    [(549932.0, 5277106.5), (549932.0, 5277068.0), (549946.5, 5277053.0)],
    [(549935.5, 5277094.0), (549948.5, 5277094.0)],
    [(549949.5, 5277106.0), (549949.5, 5277076.0)],
    [(549964.0, 5277068.0), (549964.0, 5277054.0)],
]

SOURCES = [
    "King County 2021 lidar (data/out/dsm_1m.tif, dem_1m.tif): tower tops, platform levels, pipe racks, barn roofs",
    "OpenStreetMap ways 4835090 (fence, chain_link, height 2), 191328724-191328736 (gas_generator towers), "
    "449626306-449626315, 986412515, 52137309 and 52137316 (Play Barn), 406480498-406480507; ODbL",
    "Wikipedia, Gas Works Park (Towers 1-2 Semet-Solvay 1937-38, 80 ft and 75 ft; towers 3-6 1947, 22 ft "
    "outside diameter, 50 ft tall; primary scrubbers 48 ft x 11.5 ft; secondary scrubber 68 ft x 12 ft; original "
    "secondary scrubbers about 20 ft; oil absorber 80 ft; exhauster-compressor building 7,340 sq ft, boiler house "
    "5,720 sq ft, wood frame on concrete slabs): https://en.wikipedia.org/wiki/Gas_Works_Park",
    "Seattle Landmarks Preservation Board, Gas Works Park staff report (Oct 2025; platforms, stairs, ladders and "
    "the elevated pipe west of the towers): https://seattle.gov/documents/Departments/Neighborhoods/"
    "HistoricPreservation/Landmarks/2025/LPB100125GasWorksParkSRrev.pdf",
    "Photo: Joe Mabel, 'Gasworks Park play barn 01/02/03', 'Gasworks Park play barn corner 01', 'Gasworks Park "
    "detail 01/16' (2009), CC BY-SA 3.0, https://commons.wikimedia.org/wiki/File:Gasworks_Park_play_barn_02.jpg",
    "Photo: Almdudler26, 'Gas Works Park.JPG', CC BY-SA 3.0, https://commons.wikimedia.org/wiki/File:Gas_Works_Park.JPG",
    "Photo: Ciar, 'Gasworks Park.JPG' (2008), public domain, https://commons.wikimedia.org/wiki/File:Gasworks_Park.JPG",
    "USGS NAIP 0.6 m orthoimage (fence line, roof outlines, paths)",
]


# ---------------------------------------------------------------- frame ------

class Model:
    """Mesh parts of one glb on lidarkit.mapping's ground plane over `area`."""

    def __init__(self, name, P, area, k, tower_scale):
        self.name, self.P, self.k = name, P, k
        self.G, self.s, self.yf, self.ybot, self.top = mapping(P, area, k, tower_scale)
        self.parts = []

    def y(self, e, n, z):
        return np.asarray(self.yf(np.asarray(e, float), np.asarray(n, float), np.asarray(z, float)), float)

    def ground(self, e, n):
        return float(self.G(e, n))

    def add(self, part):
        if part is not None and len(part[1]):
            self.parts.append(part)

    def extend(self, parts):
        for p in parts:
            self.add(p)

    def faces(self):
        return int(sum(len(p[1]) for p in self.parts))

    def mesh(self):
        return merge(self.parts)


def colours(rgb, n):
    return np.tile(np.asarray(rgb, float), (n, 1))


def outward(V, F):
    """Wind each face of a closed convex part away from its centre."""
    F = np.asarray(F).copy()
    c = V.mean(0)
    nrm = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    flip = (nrm * (V[F].mean(1) - c)).sum(1) < 0
    F[flip] = F[flip][:, ::-1]
    return F


def box(p0, p1, w, rgb, depth=None):
    """Closed beam between Godot points p0 and p1."""
    if np.linalg.norm(np.asarray(p1, float) - np.asarray(p0, float)) < 0.05:
        return None
    V, F = beam(p0, p1, w, depth)
    return V, outward(V, F), colours(rgb, len(V))


def tube(p0, p1, r, rgb, seg=8):
    """Closed round pipe between Godot points p0 and p1."""
    p0, p1 = np.asarray(p0, float), np.asarray(p1, float)
    d = p1 - p0
    L = np.linalg.norm(d)
    if L < 0.05:
        return None
    d /= L
    a = np.cross(d, [0, 1.0, 0] if abs(d[1]) < 0.9 else [1.0, 0, 0])
    a /= np.linalg.norm(a)
    b = np.cross(d, a)
    ang = np.linspace(0, 2 * math.pi, seg, endpoint=False)
    ring = np.outer(np.cos(ang), a) + np.outer(np.sin(ang), b)
    V = np.vstack([p0 + r * ring, p1 + r * ring, [p0, p1]])
    F = []
    for j in range(seg):
        k = (j + 1) % seg
        F += [[j, k, seg + k], [j, seg + k, seg + j], [2 * seg, k, j], [2 * seg + 1, seg + j, seg + k]]
    return V, outward(V, np.array(F)), colours(rgb, len(V))


def thin(p0, p1, w, rgb):
    """Slender member (post, rail, wire): a closed triangular prism w across."""
    return tube(p0, p1, w * 0.6, rgb, seg=3)


def pipe_run(pts, r, rgb, seg=8):
    """A pipe along Godot points, one closed tube per leg, each overlapping the next by r."""
    pts = [np.asarray(p, float) for p in pts]
    out = []
    for i, (a, b) in enumerate(zip(pts[:-1], pts[1:])):
        d = b - a
        L = np.linalg.norm(d)
        if L < 0.05:
            continue
        u = d / L
        out.append(tube(a - u * (r * 0.9 if i else 0), b + u * (r * 0.9 if i < len(pts) - 2 else 0), r, rgb, seg))
    return out


def drum(m, e, n, prof, seg=14, cap=SNOW, cap_rise=0.0):
    """Vertical round body at (e, n): prof = [(true z, radius, colour of the section above)], the last
    row's colour unused; a flat (or low conical, cap_rise m) top in `cap`. A z of None means ybot."""
    parts = []
    ys = [m.ybot if z is None else float(m.y(e, n, z)) for z, _, _ in prof]
    for (y0, (_, r0, rgb)), (y1, (_, r1, _)) in zip(zip(ys[:-1], prof[:-1]), zip(ys[1:], prof[1:])):
        V, F = lathe(e, n, [(y0, r0), (y1, r1)], seg=seg)
        parts.append((V, F, colours(rgb, len(V))))
    if cap is not None:
        V, F = lathe(e, n, [(ys[-1], prof[-1][1])], apex=ys[-1] + cap_rise * m.s, seg=seg)
        parts.append((V, F, colours(cap, len(V))))
    return parts


def annulus(m, e, n, r0, r1, z, th, top, side, seg=12):
    """Flat ring platform (grating) from radius r0 to r1 with its top at true z, th m thick."""
    ring = Point(e, n).buffer(r1, quad_segs=seg // 4).difference(Point(e, n).buffer(r0, quad_segs=seg // 4))
    return prism(ring, lambda a, b: m.y(a, b, z - th), lambda a, b: m.y(a, b, z), side, top, side)


def slab(m, poly, z, th, top, side):
    return prism(poly, lambda a, b: m.y(a, b, z - th), lambda a, b: m.y(a, b, z), side, top, side)


def railing(m, pts_en, z, rgb, h=1.1, pitch=3.0, closed=False, w=0.07):
    """Posts about every `pitch` m and a top rail along plan points at true deck height z."""
    pts = [np.asarray(p, float) for p in pts_en] + ([np.asarray(pts_en[0], float)] if closed else [])
    out, run = [], pitch
    for a, b in zip(pts[:-1], pts[1:]):
        L = float(np.hypot(*(b - a)))
        if L < 0.1:
            continue
        ya, yb = float(m.y(*a, z)), float(m.y(*b, z))
        out.append(thin([gx(a[0]), ya + h, gz(a[1])], [gx(b[0]), yb + h, gz(b[1])], w, rgb))
        run += L
        if run >= pitch:
            run = 0.0
            out.append(thin([gx(a[0]), ya, gz(a[1])], [gx(a[0]), ya + h, gz(a[1])], w, rgb))
    return out


def circle(e, n, r, seg=16):
    a = np.linspace(0, 2 * math.pi, seg, endpoint=False)
    return [(e + r * math.cos(t), n + r * math.sin(t)) for t in a]


def P3(m, e, n, z):
    return [gx(e), float(m.y(e, n, z)), gz(n)]


# ------------------------------------------------------------- the towers ----

def measure(P, e, n, r, max_shift=1.5):
    """Lidar top (70th percentile within 0.7 r) and the centre of the cells within 1.5 m of it."""
    E, N = P.centres()
    d = np.hypot(E - e, N - n)
    near = d <= max(0.7 * r, 1.0)
    z = float(np.percentile(P.dsm[near], 70))
    sel = (d <= r + 1.0) & (P.dsm > z - 1.5)
    ce, cn = (float(E[sel].mean()), float(N[sel].mean())) if sel.sum() >= 3 else (e, n)
    sh = math.hypot(ce - e, cn - n)
    if sh > max_shift:
        ce, cn = e + (ce - e) * max_shift / sh, n + (cn - n) * max_shift / sh
    near = np.hypot(E - ce, N - cn) <= max(0.7 * r, 1.0)
    return ce, cn, float(np.percentile(P.dsm[near], 70))


def banded(z0, z1, r, rgb, band_rgb, pitch=4.5, flange=0.07):
    """Lathe profile of a riveted shell with a flange every `pitch` m."""
    prof = [(z0, r, rgb)]
    for zb in np.arange(z0 + pitch, z1 - 0.8, pitch):
        prof += [(zb - 0.12, r, band_rgb), (zb - 0.12, r + flange, band_rgb), (zb + 0.12, r + flange, band_rgb),
                 (zb + 0.12, r, rgb)]
    return prof + [(z1, r, rgb)]


def towers(b, k, tower_scale):
    mp = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["osm_way_id", "barrier"],
                       where=f"osm_way_id = '{FENCE_WAY}'").to_crs(CRS)
    fence = max(polys(mp.geometry.iloc[0]), key=lambda p: p.area)
    P = Patch(fence.buffer(6).bounds, pad=8)
    m = Model("gasworks_towers", P, fence, k, tower_scale)
    pipes = Model("gasworks_piping", P, fence, k, tower_scale)
    pipes.G, pipes.s, pipes.yf, pipes.ybot = m.G, m.s, m.yf, m.ybot
    facts, el = {}, {}
    for name, e, n, r, kind in ELEMENTS:
        ce, cn, zt = measure(P, e, n, r)
        g = m.ground(ce, cn)
        el[name] = (ce, cn, r, zt, kind)
        facts[name] = {"centre_en": [round(ce, 1), round(cn, 1)], "radius_m": r, "top_m": round(zt, 2),
                       "height_above_ground_m": round(zt - g, 1)}
        if kind == "generator":
            # shell with riveted flanges, a black hood and the top catwalk (grating) flush with it
            m.extend(drum(m, ce, cn, [(None, r, RUST)] + banded(g, zt - 0.6, r, RUST, RUST_DARK)[1:], cap=None))
            m.extend(drum(m, ce, cn, [(zt - 0.6, r, BLACK), (zt - 0.3, r * 0.55, BLACK), (zt + 0.2, r * 0.55, BLACK)],
                          cap=SNOW))
            m.extend(annulus(m, ce, cn, r - 0.05, r + 1.0, zt - 0.6, 0.25, GRATING, STEEL))
            pipes.extend(railing(pipes, circle(ce, cn, r + 0.95, 12), zt - 0.6, BLACK, closed=True, pitch=2.2))
        elif kind == "semet":
            mid = g + 0.55 * (zt - g)
            m.extend(drum(m, ce, cn, [(None, r, RUST)] + banded(g, mid, r, RUST, RUST_DARK)[1:]
                          + [(mid, r * 0.85, RUST_LIGHT)] + banded(mid, zt - 0.5, r * 0.85, RUST_LIGHT, RUST_DARK)[1:],
                          cap=None))
            m.extend(drum(m, ce, cn, [(zt - 0.5, r * 0.85, BLACK), (zt - 0.1, r * 0.5, BLACK), (zt + 0.3, r * 0.5, BLACK)],
                          cap=SNOW))
            m.extend(annulus(m, ce, cn, r - 0.05, r + 1.6, mid, 0.3, GRATING, STEEL))
            m.extend(annulus(m, ce, cn, r * 0.85 - 0.05, r + 0.6, zt - 0.5, 0.25, GRATING, STEEL))
            pipes.extend(railing(pipes, circle(ce, cn, r + 1.55, 14), mid, BLACK, closed=True, pitch=2.4))
            pipes.extend(railing(pipes, circle(ce, cn, r + 0.55, 12), zt - 0.5, BLACK, closed=True, pitch=2.4))
        elif kind == "stack":
            m.extend(drum(m, ce, cn, [(None, r, RUST_DARK)] + banded(g, zt - 0.4, r, RUST, RUST_DARK, pitch=6.0)[1:]
                          + [(zt - 0.4, r + 0.12, BLACK), (zt, r + 0.12, BLACK)], cap=BLACK, seg=10))
        elif kind == "scrubber":
            m.extend(drum(m, ce, cn, [(None, r, RUST_DARK)] + banded(g, zt - 0.5, r, RUST_DARK, BLACK, pitch=5.0)[1:]
                          + [(zt - 0.5, r, BLACK)], cap=SNOW, cap_rise=0.5, seg=10))
            # ladder up the west side
            le = ce - r - 0.25
            for dn in (-0.25, 0.25):
                pipes.add(thin(P3(m, le, cn + dn, g), P3(m, le, cn + dn, zt - 0.3), 0.06, BLACK))
        else:   # tank
            m.extend(drum(m, ce, cn, [(None, r, RUST)] + banded(g, zt - 0.4, r, RUST, RUST_DARK, pitch=3.5)[1:]
                          + [(zt - 0.4, r, RUST_DARK)], cap=SNOW, cap_rise=0.4, seg=12))

    # pipe racks: two pipes side by side, their tops at the lidar's rack height, on T-frames
    rack_cover = []
    for line in RACKS:
        ls = LineString(line)
        rack_cover.append(ls.buffer(1.8))
        pts = [ls.interpolate(t) for t in np.arange(0, ls.length + 0.01, 1.0)]
        zs = [float(np.median(P.dsm[np.hypot(*(np.array(P.centres()) - np.array([[[q.x]], [[q.y]]]))) <= 1.2]))
              for q in pts]
        z_rack = float(np.median(zs))
        facts.setdefault("pipe_racks_top_m", []).append(round(z_rack, 2))
        c = np.asarray(line, float)
        for off in (-0.65, 0.65):
            off_pts = []
            for i in range(len(c)):
                d = c[min(i + 1, len(c) - 1)] - c[max(i - 1, 0)]
                d /= np.linalg.norm(d)
                q = c[i] + np.array([-d[1], d[0]]) * off
                off_pts.append(P3(m, q[0], q[1], z_rack - 0.6))
            m.extend(pipe_run(off_pts, 0.6, BLACK if off < 0 else RUST_DARK, seg=8))
        for t in np.arange(1.0, ls.length, 8.0):
            p = ls.interpolate(t)
            q = ls.interpolate(min(t + 0.1, ls.length))
            d = np.array([q.x - p.x, q.y - p.y])
            d = d / (np.linalg.norm(d) + 1e-9)
            v = np.array([-d[1], d[0]])
            ytop = float(m.y(p.x, p.y, z_rack - 1.2))
            for sgn in (-1, 1):
                a = np.array([p.x, p.y]) + v * 1.2 * sgn
                m.add(box([gx(a[0]), m.ybot, gz(a[1])], [gx(a[0]), ytop, gz(a[1])], 0.3, STEEL))
            a0, a1 = np.array([p.x, p.y]) - v * 1.4, np.array([p.x, p.y]) + v * 1.4
            m.add(box([gx(a0[0]), ytop, gz(a0[1])], [gx(a1[0]), ytop, gz(a1[1])], 0.35, STEEL))

    # operating platforms: lidar cells over 2.5 m left after the drums and racks, at 1 m levels
    E, N = P.centres()
    H = P.dsm - m.G(E, N)
    cover = unary_union([Point(ce, cn).buffer(r + 0.8) for ce, cn, r, _, _ in el.values()] + rack_cover)
    resid = P.mask(fence.buffer(-0.5)) & (H > 2.5) & ~P.mask(cover)
    resid = ndimage.binary_opening(resid, iterations=1)
    lev = np.round(P.dsm)
    decks = 0
    for L in np.unique(lev[resid]):
        mk = resid & (lev == L)
        for poly in P.polygons(mk, simplify=0.8, min_area=6.0):
            cells = P.mask(poly) & mk
            if cells.sum() < 6:
                continue
            z = float(np.median(P.dsm[cells]))
            m.extend(slab(m, poly, z, 0.3, GRATING, STEEL))
            decks += 1
            r_ = poly.minimum_rotated_rectangle
            c = np.asarray(r_.centroid.coords[0])
            for q in np.asarray(r_.exterior.coords)[[0, 2]]:        # two posts on the deck's diagonal
                q = q + (c - q) * min(1.0, 0.6 / max(np.linalg.norm(c - q), 1e-6))
                if poly.buffer(-0.1).contains(Point(*q)):
                    pipes.add(thin([gx(q[0]), m.ybot, gz(q[1])], [gx(q[0]), float(m.y(*q, z - 0.3)), gz(q[1])],
                                   0.25, STEEL))
    facts["platform_decks"] = decks
    return m, pipes, el, fence, facts


def piping(pipes, el):
    """Goose-neck pipes from the generators to their scrubbers, the header between the groups,
    downcomers on the stacks and the spiral stair round the south generator (photographs)."""
    m = pipes
    R = 0.45
    for t, sc in (("tower_3", "primary_scrubber_n"), ("tower_4", "primary_scrubber_n"),
                  ("tower_5", "primary_scrubber_s"), ("tower_6", "primary_scrubber_s")):
        te, tn, tr, tz, _ = el[t]
        se, sn, sr, sz, _ = el[sc]
        zh = tz - 1.6
        m.extend(pipe_run([P3(m, te - tr - 0.1, tn, zh), P3(m, se + 0.6, tn, zh), P3(m, se + 0.6, (tn + sn) / 2, zh),
                           P3(m, se + 0.6, sn, sz + 0.6), P3(m, se + 0.6, sn, sz - 0.2)], R, RUST_DARK))
    se, sn, _, sz, _ = el["secondary_scrubber"]
    for nm in ("primary_scrubber_n", "primary_scrubber_s"):
        pe, pn, pr, pz, _ = el[nm]
        m.extend(pipe_run([P3(m, pe - pr - 0.1, pn, pz - 2.0), P3(m, se + 2.4, pn, pz - 2.0),
                           P3(m, se + 2.4, sn, pz - 2.0), P3(m, se + 1.9, sn, pz - 2.0)], 0.4, BLACK))
    # header along the west face of towers 3-6 and on to the 1937 generators, 8 m up
    g = m.ground(549957.0, 5277075.0)
    m.extend(pipe_run([P3(m, 549957.2, 5277110.0, g + 8.0), P3(m, 549957.2, 5277058.0, g + 8.0),
                       P3(m, 549955.0, 5277054.5, g + 8.0), P3(m, 549955.0, 5277052.0, g + 4.0)], 0.55, RUST))
    for nm in ("stack_s", "stack_n"):
        ce, cn, r, zt, _ = el[nm]
        ge, gn, gr, gzt, _ = el["semet_solvay_" + nm[-1]]
        m.extend(pipe_run([P3(m, ge + gr * 0.8, gn, gzt - 1.0), P3(m, ce - r - 0.5, cn, gzt - 1.0),
                           P3(m, ce - r - 0.5, cn, m.ground(ce, cn) + 2.0)], 0.4, RUST_DARK))
    # scrubber 1937 goose neck to the south generator group
    ce, cn, r, zt, _ = el["scrubber_1937"]
    ge, gn, gr, gzt, _ = el["semet_solvay_n"]
    m.extend(pipe_run([P3(m, ce, cn, zt + 0.2), P3(m, ce, cn, zt + 1.2), P3(m, ge - gr * 0.85, gn, zt + 1.2),
                       P3(m, ge - gr * 0.85, gn, zt - 0.5)], 0.5, RUST))
    # spiral stair: stringer and treads round the south generator up to its mid platform
    ge, gn, gr, gzt, _ = el["semet_solvay_s"]
    g = m.ground(ge, gn)
    mid = g + 0.55 * (gzt - g)
    turns, steps = 1.25, 24
    prev = None
    for i in range(steps + 1):
        a = math.radians(200) + 2 * math.pi * turns * i / steps
        z = g + (mid - g) * i / steps
        p_in = (ge + (gr + 0.15) * math.cos(a), gn + (gr + 0.15) * math.sin(a))
        p_out = (ge + (gr + 1.25) * math.cos(a), gn + (gr + 1.25) * math.sin(a))
        cur = P3(m, *p_out, z + 1.0)
        if prev is not None:
            m.add(thin(prev, cur, 0.08, BLACK))
        prev = cur
        if i % 2 == 0:
            m.add(box(P3(m, *p_in, z), P3(m, *p_out, z), 0.28, STEEL, depth=0.06))
    return m


# ------------------------------------------------------------------ fence ----

def fence_model(fence, k):
    """Chain-link fence 2 m tall on the engine ground: posts at most 3.5 m apart, top, middle and
    bottom rails and three strands of barbed wire on top (photograph), all closed slender prisms."""
    ring = np.asarray(fence.exterior.coords)
    P = Patch(fence.buffer(4).bounds, pad=4)

    def yg(e, n):
        return float(engine_y(P.sample(P.dem, np.array([e]), np.array([n]))[0], k))
    parts = []
    for a, b in zip(ring[:-1], ring[1:]):
        L = float(np.hypot(*(b - a)))
        if L < 0.2:
            continue
        nseg = max(1, int(math.ceil(L / 3.5)))
        pts = [a + (b - a) * i / nseg for i in range(nseg + 1)]
        ys = [yg(*p) for p in pts]
        for p, y in zip(pts, ys):                                  # posts run on up to carry the wire
            parts.append(thin([gx(p[0]), y - 0.4, gz(p[1])], [gx(p[0]), y + 2.4, gz(p[1])], 0.08, FENCE))
        rails = list(range(0, len(pts), 6)) + ([len(pts) - 1] if (len(pts) - 1) % 6 else [])
        for i0, i1 in zip(rails[:-1], rails[1:]):                 # rails and wires in runs of up to six bays
            p0, p1, y0, y1 = pts[i0], pts[i1], ys[i0], ys[i1]
            for h, w in ((2.0, 0.05), (0.12, 0.04), (1.05, 0.03)):
                parts.append(thin([gx(p0[0]), y0 + h, gz(p0[1])], [gx(p1[0]), y1 + h, gz(p1[1])], w, FENCE))
            for h in (2.15, 2.28, 2.4):
                parts.append(thin([gx(p0[0]), y0 + h, gz(p0[1])], [gx(p1[0]), y1 + h, gz(p1[1])], 0.03, WIRE))
    return [p for p in parts if p is not None], round(fence.length, 1)


# -------------------------------------------------------------- the barns ----

def axis_of(poly):
    r = np.asarray(poly.minimum_rotated_rectangle.exterior.coords)[:4]
    e1, e2 = r[1] - r[0], r[2] - r[1]
    u = e1 if np.linalg.norm(e1) > np.linalg.norm(e2) else e2
    u = u / np.linalg.norm(u)
    if u[0] < 0:
        u = -u
    return np.asarray(poly.centroid.coords[0]), u, np.array([-u[1], u[0]])


def dp(pts, tol):
    """Douglas-Peucker on a polyline of (w, z) points."""
    pts = np.asarray(pts, float)
    if len(pts) < 3:
        return pts
    a, b = pts[0], pts[-1]
    ab = b - a
    d = np.abs(ab[0] * (pts[:, 1] - a[1]) - ab[1] * (pts[:, 0] - a[0])) / (np.linalg.norm(ab) + 1e-9)
    i = int(np.argmax(d))
    if d[i] <= tol:
        return np.array([a, b])
    return np.vstack([dp(pts[:i + 1], tol)[:-1], dp(pts[i:], tol)])


def section(P, sel, w, w0, w1):
    """Median lidar section across a building (1 m bins over `sel`), walked out from the ridge: a roof
    only falls, so where the lidar rises again toward an edge (a tree in the gap between the barns)
    the slope runs on at the gradient of its last 3 m; extended to the footprint's edges, fitted with
    planar faces (Douglas-Peucker 0.35 m) and made concave (upper hull) so the faces meet in ridges."""
    bins = np.arange(np.floor(w0), np.ceil(w1) + 1.0, 1.0)
    sec = []
    for a in bins[:-1]:
        s = sel & (w >= a) & (w < a + 1)
        if s.sum() >= 3:
            sec.append((a + 0.5, float(np.median(P.dsm[s]))))
    sec = np.array(sec)
    n = len(sec)
    ir = n // 5 + int(np.argmax(sec[n // 5:n - n // 5, 1]))
    lo, hi = 0, n - 1
    for i in range(ir - 1, -1, -1):
        if sec[i, 1] > sec[i + 1, 1] + 0.4:
            lo = i + 1
            break
    for i in range(ir + 1, n):
        if sec[i, 1] > sec[i - 1, 1] + 0.4:
            hi = i - 1
            break
    keep = sec[lo:hi + 1]

    def extend(pts, w_end):
        a, b = pts[0], pts[min(3, len(pts) - 1)]
        g = (b[1] - a[1]) / (b[0] - a[0]) if abs(b[0] - a[0]) > 1e-6 else 0.0
        return np.array([w_end, a[1] + g * (w_end - a[0])])
    keep = np.vstack([extend(keep, w0), keep, extend(keep[::-1], w1)])
    fit = dp(keep, 0.35)
    hull = [fit[0]]
    for p in fit[1:]:                                   # upper hull (monotone chain)
        while len(hull) >= 2 and ((hull[-1][0] - hull[-2][0]) * (p[1] - hull[-2][1])
                                  - (hull[-1][1] - hull[-2][1]) * (p[0] - hull[-2][0])) >= 0:
            hull.pop()
        hull.append(p)
    return np.array(hull)


def clip_convex(pts, A, B, C):
    """Convex polygon (list of (t, w)) clipped to A + B t + C w <= 0 (Sutherland-Hodgman)."""
    out = []
    for i in range(len(pts)):
        p, q = pts[i], pts[(i + 1) % len(pts)]
        fp, fq = A + B * p[0] + C * p[1], A + B * q[0] + C * q[1]
        if fp <= 0:
            out.append(p)
        if (fp < 0 < fq) or (fq < 0 < fp):
            s = fp / (fp - fq)
            out.append((p[0] + s * (q[0] - p[0]), p[1] + s * (q[1] - p[1])))
    return out


def envelope(planes, rect):
    """Lower envelope of planes z = a + b t + c w over a convex (t, w) polygon: [(plane index, polygon)]."""
    out = []
    for k, (ak, bk, ck) in enumerate(planes):
        reg = list(rect)
        for j, (aj, bj, cj) in enumerate(planes):
            if j != k and reg:
                reg = clip_convex(reg, ak - aj, bk - bj, ck - cj)
        if len(reg) >= 3 and Polygon(reg).area > 0.05:
            out.append((k, reg))
    return out


def ridge_runs(P, inside, t, w, t0, t1, w_ridge, jump=1.5, min_len=4.0):
    """Along the building, the ridge's lidar height (90th percentile within 1.5 m of the ridge, 1 m
    bins) split where it steps by more than `jump` for at least `min_len`: [(ta, tb)], and per end
    a hip (end height, gradient inward) where the ridge falls toward that end over its last 8 m."""
    band = inside & (np.abs(w - w_ridge) <= 1.5)
    tb_ = np.arange(np.floor(t0), np.ceil(t1), 1.0)
    R = np.array([np.percentile(P.dsm[band & (t >= a) & (t < a + 1)], 90) if (band & (t >= a) & (t < a + 1)).sum() >= 2
                  else np.nan for a in tb_])
    ok = ~np.isnan(R)
    R = np.interp(tb_, tb_[ok], R[ok])
    R = ndimage.median_filter(R, 3)
    cuts, start = [], 0
    level = np.median(R[:int(min_len)])
    i = 0
    while i < len(R):
        j = i
        while j < len(R) and abs(R[j] - level) > jump:
            j += 1
        if j - i >= min_len and i > start + min_len / 2 and 6 <= i <= len(R) - 6:   # the last 6 m are hips
            cuts.append(i)
            start, level = i, np.median(R[i:j])
            i = j
        else:
            level = np.median(R[start:i + 1])
            i = max(j, i + 1)
    edges = [t0] + [float(tb_[c]) for c in cuts] + [t1]
    runs = list(zip(edges[:-1], edges[1:]))
    hips = {}
    for end in (0, 1):
        idx = np.arange(0, min(8, len(R))) if end == 0 else np.arange(len(R) - 1, max(len(R) - 9, -1), -1)
        d = np.abs(tb_[idx] + 0.5 - (t0 if end == 0 else t1))
        inner = np.median(R[idx[-3:]])
        low = R[idx] < inner - 0.8
        if low.sum() >= 3:
            g, a = np.polyfit(d[low], R[idx][low], 1)
            if g > 0.25:
                hips[end] = (float(a), float(g))
    return runs, hips


def barn(m, poly, name, machinery):
    """One barn: roof faces from the lidar (per run along the ridge: the median section's planar
    faces, and hips where the ridge falls to an end), boarded upper walls set in from the eaves, an
    open ground storey on posts, the floor slab and the machinery inside."""
    P = m.P
    c, u, v = axis_of(poly)
    E, N = P.centres()
    t = (E - c[0]) * u[0] + (N - c[1]) * u[1]
    w = (E - c[0]) * v[0] + (N - c[1]) * v[1]
    inside = P.mask(poly)
    t0, t1, w0, w1 = t[inside].min() - 0.5, t[inside].max() + 0.5, w[inside].min() - 0.5, w[inside].max() + 0.5
    g = m.ground(*c)
    base = section(P, inside & (t > t0 + 4) & (t < t1 - 4), w, w0, w1)
    w_ridge = float(base[np.argmax(base[:, 1]), 0])
    runs, hips = ridge_runs(P, inside, t, w, t0, t1, w_ridge)
    run_planes = []
    for k_, (ta_, tb_) in enumerate(runs):
        trim = min(2.0, (tb_ - ta_) / 4)
        sel_run = inside & (t > ta_ + trim) & (t < tb_ - trim)
        fit = section(P, sel_run, w, w0, w1) if sel_run.sum() > 40 else base
        planes = [(za - (zb - za) / (wb - wa) * wa, 0.0, (zb - za) / (wb - wa))
                  for (wa, za), (wb, zb) in zip(fit[:-1], fit[1:]) if wb - wa > 1e-6]
        if k_ == 0 and 0 in hips:
            a, gg = hips[0]
            planes.append((a - gg * t0, gg, 0.0))
        if k_ == len(runs) - 1 and 1 in hips:
            a, gg = hips[1]
            planes.append((a + gg * t1, -gg, 0.0))
        run_planes.append((ta_, tb_, planes, fit))

    def zroof(tq, wq):
        for ta_, tb_, planes, _ in run_planes:
            if tq <= tb_ + 1e-6:
                break
        return min(a + b * tq + cc * wq for a, b, cc in planes)

    def en(tq, wq):
        return c + u * tq + v * wq

    def gv(tq, wq, z):
        p = en(tq, wq)
        return [gx(p[0]), float(m.y(p[0], p[1], z)), gz(p[1])]

    def quad(p0, p1, p2, p3, want, rgb, both=False):
        V = np.array([p0, p1, p2, p3])
        out = [(V, oriented(V, np.array([[0, 1, 2], [0, 2, 3]]), want), colours(rgb, 4))]
        if both:
            out.append((V.copy(), oriented(V, np.array([[0, 1, 2], [0, 2, 3]]), -np.asarray(want)), colours(rgb, 4)))
        return out
    U3, V3 = np.array([u[0], 0, -u[1]]), np.array([v[0], 0, -v[1]])
    parts = []
    th = 0.25
    for ta_, tb_, planes, _ in run_planes:                     # roof faces, top (snow) and underside
        rect = [(ta_, w0), (tb_, w0), (tb_, w1), (ta_, w1)]
        for k_, reg in envelope(planes, rect):
            a, b, cc = planes[k_]
            slope = math.degrees(math.atan(math.hypot(b, cc)))
            for dz, rgb, want in ((0.0, SNOW if slope < 40 else ROOF_GREY, 1.0), (-th, ROOF_GREY, -1.0)):
                V = np.array([gv(tq, wq, a + b * tq + cc * wq + dz) for tq, wq in reg])
                F = np.array([[0, i, i + 1] for i in range(1, len(reg) - 1)])
                parts.append((V, oriented(V, F, np.array([0, want, 0])), colours(rgb, len(V))))

    def strip(samples, top, bot, want, rgb, both=False):
        out = []
        for (ta_, wa_), (tb_, wb_) in zip(samples[:-1], samples[1:]):
            za, zb = top(ta_, wa_), top(tb_, wb_)
            ya, yb = bot(ta_, wa_), bot(tb_, wb_)
            if za - ya < 0.05 and zb - yb < 0.05:
                continue
            out += quad(gv(ta_, wa_, ya), gv(tb_, wb_, yb), gv(tb_, wb_, za), gv(ta_, wa_, za), want, rgb, both)
        return out

    def along_t(wq, ta_=t0, tb_=t1):
        ts = sorted(set([ta_, tb_] + [r[0] for r in run_planes if ta_ < r[0] < tb_] +
                        list(np.arange(ta_, tb_, 2.0))))
        return [(tq, wq) for tq in ts]

    def along_w(tq, wa_=w0, wb_=w1):
        _, _, _, fit = run_planes[0] if tq <= run_planes[0][1] else run_planes[-1]
        ws = sorted(set([wa_, wb_] + [float(x) for x in fit[:, 0] if wa_ < x < wb_] + list(np.arange(wa_, wb_, 2.0))))
        return [(tq, wq) for wq in ws]
    # fascia round the roof's edge
    parts += strip(along_t(w0), zroof, lambda a, b: zroof(a, b) - th, -V3, ROOF_GREY)
    parts += strip(along_t(w1)[::-1], zroof, lambda a, b: zroof(a, b) - th, V3, ROOF_GREY)
    parts += strip(along_w(t0), zroof, lambda a, b: zroof(a, b) - th, -U3, ROOF_GREY)
    parts += strip(along_w(t1), zroof, lambda a, b: zroof(a, b) - th, U3, ROOF_GREY)
    # steps between runs of different ridge heights, both faces (seen from inside the open barn)
    for (ta_, tb_, pl_a, fa), (tc_, td_, pl_b, fb) in zip(run_planes[:-1], run_planes[1:]):
        ws = sorted(set([w0, w1] + list(fa[:, 0]) + list(fb[:, 0]) + list(np.arange(w0, w1, 2.0))))
        za = [min(a + b * tb_ + cc * wq for a, b, cc in pl_a) for wq in ws]
        zb = [min(a + b * tb_ + cc * wq for a, b, cc in pl_b) for wq in ws]
        for i in range(len(ws) - 1):
            lo0, lo1 = min(za[i], zb[i]) - th, min(za[i + 1], zb[i + 1]) - th
            hi0, hi1 = max(za[i], zb[i]), max(za[i + 1], zb[i + 1])
            if hi0 - lo0 > th + 0.1 or hi1 - lo1 > th + 0.1:
                parts += quad(gv(tb_, ws[i], lo0), gv(tb_, ws[i + 1], lo1), gv(tb_, ws[i + 1], hi1), gv(tb_, ws[i], hi0),
                              U3 if np.mean(za) > np.mean(zb) else -U3, BOARDS, both=True)
    # walls set in from the eaves: boards from 3 m above the floor to the roof's underside, open below
    inset = 0.8
    wa, wb, ta, tb = w0 + inset, w1 - inset, t0 + inset, t1 - inset
    zfl = g + 0.4
    band0 = zfl + 3.0

    def under(a, b):
        return max(zroof(a, b) - th - 0.05, band0)
    wall_rgb = BOARDS_GREEN if name == "play_barn" else BOARDS
    parts += strip(along_t(wa, ta, tb), under, lambda a, b: band0, -V3, BOARDS, both=True)
    parts += strip(along_t(wb, ta, tb), under, lambda a, b: band0, V3, BOARDS, both=True)
    parts += strip(along_w(ta, wa, wb), under, lambda a, b: band0, -U3, wall_rgb, both=True)
    parts += strip(along_w(tb, wa, wb), under, lambda a, b: band0, U3, wall_rgb, both=True)
    # floor slab and posts round the open ground storey, a beam under the boards
    floor = Polygon([en(ta - 0.6, wa - 0.6), en(tb + 0.6, wa - 0.6), en(tb + 0.6, wb + 0.6), en(ta - 0.6, wb + 0.6)])
    parts += prism(floor, m.ybot, float(m.y(*c, zfl)), CONCRETE, CONCRETE)
    for (p, q) in ((en(ta, wa), en(tb, wa)), (en(tb, wa), en(tb, wb)), (en(tb, wb), en(ta, wb)), (en(ta, wb), en(ta, wa))):
        L = float(np.hypot(*(q - p)))
        for i in range(int(math.ceil(L / 3.6)) + 1):
            s = p + (q - p) * min(i * 3.6, L) / L
            parts.append(box([gx(s[0]), float(m.y(*s, zfl)), gz(s[1])], [gx(s[0]), float(m.y(*s, band0 + 0.2)), gz(s[1])],
                             0.3, POST))
        parts.append(box([gx(p[0]), float(m.y(*p, band0)), gz(p[1])], [gx(q[0]), float(m.y(*q, band0)), gz(q[1])],
                         0.3, POST, depth=0.4))
    parts += machinery(m, c, u, v, ta, tb, wa, wb, zfl)
    for p in parts:
        m.add(p)
    return {"axis_bearing_deg": round(float(np.degrees(np.arctan2(u[0], u[1]))) % 180, 1),
            "length_m": round(float(t1 - t0), 1), "width_m": round(float(w1 - w0), 1), "ground_m": round(g, 2),
            "runs": [{"t_m": [round(float(a), 1), round(float(b_), 1)],
                      "section_wz": [[round(float(x), 1), round(float(z_), 2)] for x, z_ in fit]}
                     for a, b_, _, fit in run_planes],
            "hips": {("west" if k_ == 0 else "east"): {"end_m": round(a, 2), "gradient": round(gg, 2)}
                     for k_, (a, gg) in hips.items()}}


def compressors(m, c, u, v, ta, tb, wa, wb, zfl):
    """The exhauster-compressor trains as the park painted them: grey bases, red and orange
    cylinder housings, purple flywheels and yellow rails (photographs)."""
    parts = []
    L = tb - ta
    wc = (wa + wb) / 2
    for i, f in enumerate((0.2, 0.45, 0.7)):
        t = ta + L * f
        p0, p1 = c + u * t + v * (wc - 4.0), c + u * t + v * (wc + 3.0)
        base_y, h = float(m.y(*p0, zfl)), 1.0
        parts.append(box([gx(p0[0]), base_y + h / 2, gz(p0[1])], [gx(p1[0]), base_y + h / 2, gz(p1[1])], 2.4,
                         PAINT["grey"], depth=h))
        for j, (wq, col) in enumerate(((wc - 3.0, "red"), (wc - 0.6, "orange"), (wc + 1.8, "red" if i % 2 else "orange"))):
            q = c + u * t + v * wq
            a, b_ = q - u * 1.2, q + u * 1.2
            parts.append(tube([gx(a[0]), base_y + h + 0.9, gz(a[1])], [gx(b_[0]), base_y + h + 0.9, gz(b_[1])], 0.9,
                              PAINT[col], seg=12))
        fw = c + u * (t + 2.2) + v * (wc + 0.6)
        a, b_ = fw - v * 0.25, fw + v * 0.25
        parts.append(tube([gx(a[0]), base_y + 2.4, gz(a[1])], [gx(b_[0]), base_y + 2.4, gz(b_[1])], 2.1,
                          PAINT["purple"], seg=16))
        r0, r1 = c + u * (t - 1.8) + v * (wc - 4.2), c + u * (t - 1.8) + v * (wc + 3.2)
        parts.append(box([gx(r0[0]), base_y + 1.1, gz(r0[1])], [gx(r1[0]), base_y + 1.1, gz(r1[1])], 0.08,
                         PAINT["yellow"]))
    return parts


def boilers(m, c, u, v, ta, tb, wa, wb, zfl):
    """The boiler house's surviving boiler tubes at its east end (Wikipedia), picnic tables elsewhere."""
    parts = []
    t = tb - 3.5
    base = float(m.y(*(c + u * t), zfl))
    for k_, wq in enumerate(np.linspace(wa + 2.5, wb - 2.5, 4)):
        q = c + u * t + v * wq
        parts.append(tube([gx(q[0]), base, gz(q[1])], [gx(q[0]), base + 4.5, gz(q[1])], 0.6,
                          PAINT["red"] if k_ % 2 else BLACK, seg=10))
    for f in (0.2, 0.4, 0.6):
        for wq in (wa + 4.0, wb - 4.0):
            q = c + u * (ta + (tb - ta) * f) + v * wq
            a, b_ = q - u * 1.2, q + u * 1.2
            parts.append(box([gx(a[0]), base + 0.75, gz(a[1])], [gx(b_[0]), base + 0.75, gz(b_[1])], 0.9,
                             (124, 96, 70), depth=0.08))
    return parts


def barns(b, k, tower_scale):
    rows = {nm: b[b.osm_way_id == way].geometry.iloc[0] for nm, way in BARN_WAYS.items()}
    area = unary_union(list(rows.values()))
    P = Patch(area.buffer(4).bounds, pad=6)
    m = Model("gasworks_play_barn", P, area, k, tower_scale)
    facts = {}
    for nm, g in rows.items():
        poly = max(polys(g), key=lambda p: p.area)
        facts[nm] = barn(m, poly, nm, compressors if nm == "play_barn" else boilers)
    return m, facts


# ------------------------------------------------------------- absorbers -----

def absorbers(b, k, tower_scale):
    """Free-standing columns east of the fence: OSM footprints for positions and radii, the lidar
    for tops and the pipes between them (the 2021 DSM shows the pipe from the low elbow to the oil
    absorber and the arch joining the pair)."""
    rows = b[b.osm_way_id.isin(ABSORBER_WAYS)]
    area = unary_union(list(rows.geometry.buffer(1.5)))
    P = Patch(area.buffer(6).bounds, pad=6)
    m = Model("gasworks_absorbers", P, area, k, tower_scale)
    facts, el = {}, {}
    for way, geom in zip(rows.osm_way_id, rows.geometry):
        c = geom.centroid
        r = max(1.2, math.sqrt(geom.area / math.pi))
        ce, cn, zt = measure(P, c.x, c.y, r, max_shift=1.5)
        g = m.ground(ce, cn)
        el[way] = (ce, cn, r, zt)
        facts[way] = {"centre_en": [round(ce, 1), round(cn, 1)], "radius_m": round(r, 2), "top_m": round(zt, 2),
                      "height_above_ground_m": round(zt - g, 1)}
        if zt - g < 4.5:                                        # low tanks and the pipe's elbow box
            m.extend(drum(m, ce, cn, [(None, r, RUST_DARK), (zt - 0.3, r, RUST_DARK)], cap=SNOW, seg=12))
            continue
        m.extend(drum(m, ce, cn, [(None, r, RUST)] + banded(g, zt - 0.6, r, RUST, RUST_DARK, pitch=3.2)[1:]
                      + [(zt - 0.6, r, RUST_DARK)], cap=SNOW, cap_rise=0.3, seg=14))
        if zt - g > 18:                                         # the oil absorber's top platform
            m.extend(annulus(m, ce, cn, r - 0.05, r + 0.7, zt - 0.6, 0.25, GRATING, STEEL))
            m.extend(railing(m, circle(ce, cn, r + 0.65, 12), zt - 0.6, BLACK, closed=True, pitch=2.2))
            m.extend(pipe_run([P3(m, ce + r * 0.4, cn, zt - 0.3), P3(m, ce + r * 0.4, cn, zt + 2.2),
                               P3(m, ce + r * 0.4 + 0.9, cn, zt + 2.8)], 0.12, BLACK, seg=6))
    big = el.get("406480498")
    low = el.get("406480500")
    if big is not None and low is not None:                     # the long pipe from the elbow to the absorber
        E, N = P.centres()
        a_, b_ = np.array(low[:2]), np.array(big[:2])
        L = float(np.linalg.norm(b_ - a_))
        u_ = (b_ - a_) / L
        v_ = np.array([-u_[1], u_[0]])
        rel, acr = (E - a_[0]) * u_[0] + (N - a_[1]) * u_[1], (E - a_[0]) * v_[0] + (N - a_[1]) * v_[1]
        trace = []
        for s_ in np.arange(low[2] + 0.5, L - big[2] - 0.5, 1.0):  # the lidar ridge across the pipe, every metre
            sel = (np.abs(rel - s_) <= 0.6) & (np.abs(acr) <= 3.0)
            k_ = int(np.argmax(np.where(sel, P.dsm, -1e9)))
            trace.append((s_, float(acr.flat[k_]), float(P.dsm.flat[k_])))
        trace = np.array(trace)
        off = ndimage.median_filter(trace[:, 1], 5)
        ztop = ndimage.median_filter(trace[:, 2], 5)
        keep = [0] + [i for i in range(2, len(trace) - 2, 3)] + [len(trace) - 1]
        pts = [P3(m, *(a_ + u_ * trace[i, 0] + v_ * off[i]), ztop[i] - 0.75) for i in keep]
        pts = [P3(m, low[0], low[1], low[3] - 0.6)] + pts + [P3(m, *(b_ - u_ * (big[2] - 0.3) + v_ * off[-1]),
                                                               ztop[-1] - 0.75)]
        facts["absorber_pipe_top_m"] = [round(float(z_), 2) for z_ in ztop[keep]]
        m.extend(pipe_run(pts, 0.75, RUST_DARK, seg=10))
    pa, pb = el.get("406480501"), el.get("406480502")
    if pa is not None and pb is not None:                       # the goose-neck arch joining the pair
        top = max(pa[3], pb[3]) + 0.3
        m.extend(pipe_run([P3(m, pa[0], pa[1], pa[3] - 0.2), P3(m, pa[0], pa[1], top), P3(m, pb[0], pb[1], top),
                           P3(m, pb[0], pb[1], pb[3] - 0.2)], 0.55, RUST_DARK, seg=10))
    return m, facts


# ----------------------------------------------------------------- entry -----

def rows_of(b, ways):
    return b.osm_way_id.isin(list(ways)).to_numpy()


def ring_list(poly):
    return [[[round(x, 1), round(y_, 1)] for x, y_ in p.exterior.coords] for p in polys(poly)]


def winding_check(parts):
    """Two tests per mesh part. Rays cast 5 cm off each face along its normal must not meet the same
    part from behind (one face wound into its solid). Every closed part (each edge shared by two
    faces once vertices are welded) must have a positive signed volume (the whole part outward)."""
    import open3d as o3d
    tested = back = closed = inverted = 0
    for V, F, _ in parts:
        V, F = np.asarray(V, np.float64), np.asarray(F)
        if len(F) < 2:
            continue
        _, inv = np.unique(np.round(V, 4), axis=0, return_inverse=True)
        Fw = inv.reshape(-1)[F]
        ed = np.sort(np.vstack([Fw[:, [0, 1]], Fw[:, [1, 2]], Fw[:, [2, 0]]]), axis=1)
        _, cnt = np.unique(ed, axis=0, return_counts=True)
        if (cnt == 2).all():
            closed += 1
            vol = np.einsum("ij,ij->i", V[F[:, 0]], np.cross(V[F[:, 1]], V[F[:, 2]])).sum() / 6
            inverted += int(vol < 0)
        n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
        ln = np.linalg.norm(n, axis=1)
        ok = ln > 1e-9
        n, Fk = n[ok] / ln[ok, None], F[ok]
        sc = o3d.t.geometry.RaycastingScene()
        sc.add_triangles(o3d.core.Tensor(V.astype(np.float32)), o3d.core.Tensor(Fk.astype(np.uint32)))
        c = V[Fk].mean(1)
        r = sc.cast_rays(o3d.core.Tensor(np.hstack([c + n * 0.05, n]).astype(np.float32)))
        hit = np.isfinite(r["t_hit"].numpy())
        hn = r["primitive_normals"].numpy()
        back += int((hit & ((hn * n).sum(1) > 0.05)).sum())
        tested += len(Fk)
    return {"faces_tested": tested, "back_hits": back, "back_hit_pct": round(100.0 * back / max(tested, 1), 3),
            "closed_parts": closed, "closed_parts_inverted": inverted}


def build(b, k, tower_scale, assets=ASSETS, winding=False):
    """Gas Works Park's plant remnants; returns (rows to drop, manifest info, glb paths)."""
    drop = np.zeros(len(b), bool)
    info, paths = {}, []

    def emit(name, model_or_parts, rec, sel):
        nonlocal drop
        parts = model_or_parts.parts if isinstance(model_or_parts, Model) else model_or_parts
        mesh = merge(parts)
        export_glb({f"{name}-col": mesh}, assets / f"{name}.glb")
        paths.append(f"res://assets/{name}.glb")
        rec = {"glb": f"res://assets/{name}.glb", **rec, "faces": int(len(mesh.faces)),
               "dropped_rows": int(sel.sum()),
               "dropped_osm_ids": sorted({str(x) for x in b.osm_way_id[sel]})}
        if winding:
            rec["winding"] = winding_check(parts)
        drop |= sel
        info[name] = rec

    t, pipes, el, fence, tfacts = towers(b, k, tower_scale)
    rep = b.geometry.representative_point()
    inside = rep.within(fence.buffer(1.0)).to_numpy()
    zone = fence.buffer(2.0)
    emit("gasworks_towers", t, {
        "lidar_check": True, "scale": t.s, "ground_plane": t.G.plane, "top_m": round(t.top, 2),
        "tree_drop": ring_list(zone),
        # the terrain colour map paints the towers' lidar returns as tree canopy: the enclosure is snow
        "ground_paint": [[list(SNOW), ring_list(fence.buffer(1.0))]],
        "sources": SOURCES, "facts": tfacts}, inside)
    piping(pipes, el)
    emit("gasworks_piping", pipes, {
        "lidar_check": False, "ground_plane": t.G.plane, "scale": t.s,
        "why_not_in_lidar": "pipes, railings, ladders and stair stringers 0.1-1.1 m across are thinner than the "
                            "1 m lidar grid and vanish in its 3x3 median, so a ray check would compare them with "
                            "the ground",
        "built_to": {"goose_neck_pipe_diameter_m": 0.9, "header_diameter_m": 1.1, "railing_height_m": 1.1,
                     "spiral_stair": "1.25 turns to the south generator's mid platform, 1.1 m wide treads"},
        "sources": SOURCES[1:6]}, np.zeros(len(b), bool))
    fparts, flen = fence_model(fence, k)
    emit("gasworks_fence", fparts, {
        "lidar_check": False,
        "why_not_in_lidar": "a 2 m chain-link fence with 7 cm posts is below the lidar's resolution",
        "built_to": {"height_m": 2.0, "post_spacing_m": 3.5, "barbed_wire_strands": 3, "length_m": flen},
        "sources": ["OpenStreetMap way 4835090 (barrier=fence, fence_type=chain_link, height=2), ODbL",
                    SOURCES[5]]}, np.zeros(len(b), bool))
    bm, bfacts = barns(b, k, tower_scale)
    emit("gasworks_play_barn", bm, {
        "lidar_check": True, "scale": bm.s, "ground_plane": bm.G.plane, "sources": SOURCES, "facts": bfacts},
        rows_of(b, BARN_WAYS.values()))
    am, afacts = absorbers(b, k, tower_scale)
    sel = rows_of(b, ABSORBER_WAYS)
    footing = unary_union(list(b.geometry[sel].buffer(3.0)) +
                          [LineString([(549996, 5277123), (550022, 5277133)]).buffer(3.0)])
    emit("gasworks_absorbers", am, {
        "lidar_check": True, "scale": am.s, "ground_plane": am.G.plane,
        "tree_drop": ring_list(footing), "ground_paint": [[list(SNOW), ring_list(footing)]],
        "sources": SOURCES, "facts": afacts}, sel)
    return drop, info, paths
