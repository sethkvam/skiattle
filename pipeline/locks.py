"""The Hiram M. Chittenden (Ballard) Locks (1911-1917) between Salmon Bay and Shilshole Bay.

Three lidar-checked models on one flat ground plane at the lock walls' top (the median 2021
lidar of the wall tops, z_deck): Godot y = E(z_deck) + s (z - z_deck), E = config.engine_y. The
walls' walkways, the gate walkways and the dam's decks meet the shore terrain at E(z_deck).

  locks_walls      the land wall, the middle wall between the large lock (80 x 825 ft) and the
                   small lock (30 x 150 ft), the small lock's south wall and the guide walls: the
                   2021 DSM's concrete decks (z_deck - 1.3 to + 2.5 m) in the lock frame, minus the
                   chambers and the dam, as flat-topped walls down past the chamber floors
                   (stained below the lake line); the miter gates where OSM maps them (each
                   waterway=lock_gate way is hinge, miter point, hinge), closed and pointing
                   upstream; railings along both chambers.
  locks_dam        the spillway dam: its downstream walkway and upstream gate deck (two lidar
                   levels), the piers found as the lidar's hoist-housing tops, arched spandrels
                   under the walkway and six Tainter gates (published: 235 ft, six 32 x 12 ft
                   gates) between the piers; and the fish ladder's top (OSM fish_pass ways) as an
                   open concrete flume stepping down 1 ft per weir (the 1976 ladder's 21 weirs).
  locks_buildings  the Administration Building (two storeys, red tile hip roof behind a
                   balustrade, Bebb and Gould), the control tower on the middle wall, operating
                   houses 1-4 with their domes and the emergency dam hoist house: OSM footprints,
                   lidar heights, photographs for the forms and colours.

Water: OSM's Salmon Bay (and Ship Canal) polygon runs west to the lower gates, so lakes.glb
(50_export_engine.water_bodies) already floods both chambers and the forebay at Lake
Washington's level, E(5.63 m) + 0.05 = y 8.66; west of the lower gates and the dam lies Puget
Sound (y 3.93). Both chambers therefore stand at the upper level (the 2021 lidar caught the small
lock at 5.61 m), with no slab of this module on top of the lake's; the drop shows at the lower
gates' downstream faces, down to the Sound, and in the fish ladder's pools.
"""
import math

import geopandas as gpd
import numpy as np
import shapely
from scipy import ndimage
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union

from config import CRS, ROOT, WORK, engine_y, structure_scale
from gasworks import Model, box, colours, outward, railing, thin, winding_check
from lidarkit import NODATA, SNOW, Patch
from meshkit import export_glb, gx, gz, merge, oriented, polys, prism

ASSETS = ROOT / "game" / "assets"

# Lock frame: the large lock's OSM centreline from its lower miter point to its upper one
# (ways 472179860 and 164115502, 251.1 m: 825 ft). t runs upstream (east-south-east), w to the
# north-north-east, both in metres.
A = np.array([545171.2, 5279354.5])
B = np.array([545407.4, 5279269.3])
U = (B - A) / np.linalg.norm(B - A)
V = np.array([-U[1], U[0]])
DAM_LINE = [(545255.0, 5279291.0), (545233.0, 5279212.0)]   # traced on the 2021 DSM, north to south
FISH_LADDER = [(545232.2, 5279214.4), (545227.7, 5279215.8), (545224.7, 5279216.2), (545219.7, 5279216.7),
               (545211.8, 5279219.7), (545208.0, 5279221.1)]   # OSM ways 285286401, 764035004, 764035003
BUILDINGS = {"administration_building": "51475867", "control_tower": "223562285",
             "operating_house_1": "285289606", "operating_house_2": "285289608",
             "operating_house_3": "285289609", "operating_house_4": "285289605",
             "emergency_dam_hoist_house": "285289610"}
LAKE_M = 5.63                      # data/out/water_levels.json, Salmon Bay
WEIR_DROP = 0.3048                 # 1 ft per weir

CONCRETE = (170, 166, 156)
CONCRETE_WET = (84, 86, 80)
GATE_STEEL = (74, 68, 60)
RAIL = (196, 198, 196)
TAINTER = (150, 156, 160)
ADMIN_WALL = (152, 152, 144)
TILE = (164, 74, 52)
WINDOW = (40, 48, 58)
FRAME_RED = (176, 76, 50)
GLASS = (36, 44, 52)
COPPER = (118, 66, 48)
HOUSE_WALL = (206, 198, 180)
FRIEZE = (72, 118, 116)
WATER = (71, 97, 112)

SOURCES = [
    "King County 2021 lidar (data/out/dsm_1m.tif, dem_1m.tif): wall and deck heights, dam levels and piers, "
    "building heights; water returns in the small lock at 5.61 m",
    "OpenStreetMap: lock_gate ways 293079629, 293079656, 1305545916, 1305545915, 293079859; canal ways 472179860, "
    "164115502 (Large Lock), 164115503 (Small Lock); fish_pass 285286401, 764035003, 764035004; buildings 51475867, "
    "223562285, 285289605-285289610; ODbL",
    "data/out/water_levels.json: Salmon Bay 5.63 m NAVD88 (lidar water returns), Puget Sound MSL 1.309 m",
    "Wikipedia, Ballard Locks (small lock 30 x 150 ft, large lock 80 x 825 ft, spillway 235 ft with six 32 x 12 ft "
    "Tainter gates, fish ladder rebuilt 1976 with 21 weirs, opened 1917): https://en.wikipedia.org/wiki/Ballard_Locks",
    "PCAD, Administration Building (1914-1916, two-storey reinforced concrete, Italian Renaissance Revival, Bebb "
    "and Gould): https://pcad.lib.washington.edu/building/6112",
    "Photo: Joe Mabel, 'Chittenden Locks central control tower from Commodore Park' (2020), CC BY-SA 4.0, "
    "https://commons.wikimedia.org/wiki/File:Chittenden_Locks_central_control_tower_from_Commodore_Park.jpg",
    "Photo: Joe Mabel, 'Chittenden Locks looking west along the big lock 01' (2007), CC BY-SA 3.0, "
    "https://commons.wikimedia.org/wiki/File:Chittenden_Locks_looking_west_along_the_big_lock_01.jpg",
    "Photo: Joe Mabel, 'Ballard Locks large lock gates outside view' (2015), CC BY-SA 4.0, "
    "https://commons.wikimedia.org/wiki/File:Ballard_Locks_large_lock_gates_outside_view.jpg",
    "Photo: Burley Packwood, 'Ballard Locks NRHP 78002751 Washington5' (2018, spillway dam from downstream), "
    "CC BY-SA 4.0, https://commons.wikimedia.org/wiki/File:Ballard_Locks_NRHP_78002751_Washington5.jpg",
    "Photo: Panoramio upload, 'The Hiram M Chittenden Locks aka Ballard Locks and Salmon Ladder, near Seattle, "
    "Washington' (Administration Building over the small lock's gate, 9 Feb), CC BY 3.0, Wikimedia Commons",
    "Photo: Kingofthedead, 'Ballard Locks 08' (Administration Building), CC BY-SA 4.0, "
    "https://commons.wikimedia.org/wiki/File:Ballard_Locks_08.jpg",
    "USGS NAIP 0.6 m orthoimage (wall outlines, dam, fish ladder)",
]


# ---------------------------------------------------------------- frame ------

class Flat(Model):
    """A lock model on the flat ground plane at z0: Godot y = E(z0) + s (z - z0)."""

    def __init__(self, name, P, z0, top, zmin, k, tower_scale, centre):
        self.name, self.P, self.k = name, P, k
        self.z0, self.top = float(z0), float(top)
        self.s = float(structure_scale(top - z0, tower_scale))
        plane = [float(centre[0]), float(centre[1]), 0.0, 0.0, self.z0]

        def G(e, n):
            return np.full(np.shape(e), self.z0) if np.ndim(e) else self.z0
        G.plane = plane
        self.G = G
        e0 = engine_y(self.z0, k)
        self.yf = lambda e, n, z: e0 + self.s * (np.asarray(z, float) - self.z0) + 0.0 * np.asarray(e, float)
        self.ybot = float(engine_y(zmin, k)) - 2.0
        self.parts = []


def tw(p):
    d = np.asarray(p, float) - A
    return float(d @ U), float(d @ V)


def en(t, w):
    return A + U * t + V * w


def frame_rect(t0, t1, w0, w1):
    return Polygon([en(t0, w0), en(t1, w0), en(t1, w1), en(t0, w1)])


def P3(m, e, n, z):
    return [gx(e), float(m.y(e, n, z)), gz(n)]


def solid(V3, F, rgb):
    V3 = np.asarray(V3, float)
    return V3, outward(V3, np.asarray(F)), colours(rgb, len(V3))


def quad_box(corners_en, z0, z1, m, rgb, top=None):
    """Closed prism over a plan quadrilateral from true z0 (None: ybot) to z1, top coloured `top`."""
    poly = Polygon(corners_en)
    return prism(poly, m.ybot if z0 is None else lambda a, b: m.y(a, b, z0), lambda a, b: m.y(a, b, z1), rgb,
                 top if top is not None else rgb, rgb)


# ------------------------------------------------------------ the gates ------

def lock_gates(k):
    L = gpd.read_file(WORK / "osm.gpkg", layer="lines", columns=["osm_id", "waterway"],
                      where="waterway = 'lock_gate'", bbox=(545100, 5279200, 545500, 5279400)).to_crs(CRS)
    out = []
    for oid, g in zip(L.osm_id, L.geometry):
        c = np.asarray(g.coords)[:, :2]
        if len(c) == 3:
            out.append((str(oid), c))
    return out


def gate_leaves(m, gates, z_top):
    """Each OSM lock_gate (hinge, miter point, hinge): two closed leaves from the chamber floor to
    a walkway 0.2 m over the wall tops, 1.2 m thick (0.7 m in the small lock), railings both sides."""
    facts = {}
    for oid, (h1, mit, h2) in gates:
        span = float(np.linalg.norm(h2 - h1))
        th = 1.2 if span > 15 else 0.7
        for hinge in (h1, h2):
            d = mit - hinge
            Lf = float(np.linalg.norm(d))
            d /= Lf
            nrm = np.array([-d[1], d[0]]) * th / 2
            corners = [hinge - nrm, mit - nrm + d * 0.3, mit + nrm + d * 0.3, hinge + nrm]
            m.extend(quad_box(corners, None, z_top + 0.2, m, GATE_STEEL, SNOW))
            for z in (z_top - 1.2, z_top - 3.0):                # girders on the faces
                for sg in (-1, 1):
                    p0, p1 = hinge + nrm * 1.15 * sg, mit + nrm * 1.15 * sg
                    m.add(box(P3(m, *p0, z), P3(m, *p1, z), 0.25, GATE_STEEL))
            for sg in (-1, 1):
                p0, p1 = hinge + nrm * 0.9 * sg, mit + nrm * 0.9 * sg
                m.extend(railing(m, [p0, p1], z_top + 0.2, RAIL, h=1.1, pitch=2.5, w=0.06))
        t_, w_ = tw(mit)
        facts[oid] = {"miter_tw_m": [round(t_, 1), round(w_, 1)], "span_m": round(span, 1), "leaf_thickness_m": th}
    return facts


# ------------------------------------------------------------ the walls ------

def chambers(gates):
    """Chamber rectangles in the lock frame from the gates' hinges: large (outer gates) and small."""
    big, small = [], []
    for oid, (h1, mit, h2) in gates:
        (big if np.linalg.norm(h2 - h1) > 15 else small).append([tw(h1), tw(mit), tw(h2)])
    out = {}
    for nm, gs in (("large", big), ("small", small)):
        ts = [p[0] for g in gs for p in (g[0], g[2])]
        wn = float(np.median([max(g[0][1], g[2][1]) for g in gs]))
        ws_ = float(np.median([min(g[0][1], g[2][1]) for g in gs]))
        out[nm] = (min(ts), max(ts), ws_, wn)
    return out


def walls(m, P, frame, cut, z_hint, extra, cell=0.5):
    """Flat-topped walls over the lidar's concrete decks (z_hint - 1.3 to + 2.5 m) on a grid aligned
    with the locks (so the walls' long faces come out straight), inside the frame (t0, t1, w0, w1),
    minus `cut` (chambers, dam), plus `extra` (building footprints standing on them); each
    component at its median lidar height. Faces below the lake line are stained."""
    from rasterio.features import shapes
    from rasterio.transform import Affine
    import shapely.affinity
    from shapely.geometry import shape
    t0, t1, w0, w1 = frame
    T, W = np.meshgrid(np.arange(t0, t1, cell) + cell / 2, np.arange(w0, w1, cell) + cell / 2)
    Eg, Ng = A[0] + U[0] * T + V[0] * W, A[1] + U[1] * T + V[1] * W
    Z = P.sample(P.dsm, Eg, Ng)
    lo, hi = z_hint - 1.3, z_hint + 2.5
    ext = shapely.contains_xy(extra, Eg, Ng)
    mk = (Z > lo) & (Z < hi) & ~shapely.contains_xy(cut, Eg, Ng) | ext
    mk = ndimage.binary_opening(mk, iterations=2)
    lab, n = ndimage.label(mk)
    sizes = ndimage.sum(mk, lab, range(1, n + 1))
    mk = ndimage.binary_fill_holes(np.isin(lab, 1 + np.nonzero(sizes >= 60 / cell ** 2)[0]))
    tr = Affine(cell, 0, t0, 0, cell, w0)
    tops, area, pens = [], 0.0, []
    y_cut = float(m.y(0, 0, LAKE_M - 0.6))

    def wall(out, mid, lo_, hi_):
        return np.where((hi_ <= y_cut + 1e-3)[:, None], np.array(CONCRETE_WET, float), np.array(CONCRETE, float))
    lab, n = ndimage.label(mk)
    for geom, val in shapes(lab.astype(np.int32), mask=mk, transform=tr):
        ptw = shape(geom).simplify(0.6).buffer(0)
        sel = (lab == int(val)) & ~ext & (Z > lo) & (Z < hi)
        z = float(np.median(Z[sel])) if sel.sum() > 20 else z_hint
        for p in polys(ptw):
            if p.area < 40:
                continue
            pen = shapely.affinity.affine_transform(p, [U[0], V[0], U[1], V[1], A[0], A[1]])
            m.extend(prism(pen, m.ybot, float(m.y(0, 0, z)), wall, SNOW, None, cuts=(y_cut,)))
            tops.append(round(z, 2))
            area += p.area
            pens.append(pen)
    return unary_union(pens), tops, area


def lamp_posts(m, ch, z_top, mk_poly, keep_clear):
    """Lamp standards every 30 m down the middle wall and the land wall (photographs)."""
    out = []
    t0, t1, ws, wn = ch["large"]
    for w_ in ((ws + ch["small"][3]) / 2, wn + 3.0):
        for t in np.arange(t0 + 10, t1, 30.0):
            p = en(t, w_)
            if not mk_poly.contains(Point(*p)) or keep_clear.contains(Point(*p)):
                continue
            out.append(thin(P3(m, *p, z_top), P3(m, *p, z_top + 7.5), 0.18, (88, 92, 96)))
            q = p - V * 1.2
            out.append(thin(P3(m, *p, z_top + 7.3), P3(m, *q, z_top + 7.5), 0.12, (88, 92, 96)))
            out.append(box(P3(m, *q, z_top + 7.2), P3(m, *q, z_top + 7.6), 0.45, (226, 224, 210)))
    return out


def wall_rails(m, ch, z_top):
    """Pipe railings along both sides of each chamber."""
    out = []
    for nm, (t0, t1, w0, w1) in ch.items():
        for w_, sg in ((w0, -1), (w1, 1)):
            pts = [en(t, w_ + 0.4 * sg) for t in np.linspace(t0 + 1.5, t1 - 1.5, max(2, int((t1 - t0) / 9) + 1))]
            out += railing(m, pts, z_top, RAIL, h=1.05, pitch=3.0, w=0.06)
    return out


# --------------------------------------------------------------- the dam -----

def dam(m, P, z_deck):
    """Spillway dam: two lidar deck levels, the piers (the lidar's hoist-housing tops above 11.3 m),
    arched spandrels under the walkway and a Tainter gate in each bay."""
    line = LineString(DAM_LINE)
    corr = line.buffer(9.0, cap_style="flat")
    E, N = P.centres()
    inside = P.mask(corr) & (P.dsm > 6.8) & (P.dsm < 15.5)
    pts = np.column_stack([E[inside], N[inside]])
    c = pts.mean(0)
    w_, vec = np.linalg.eigh(np.cov((pts - c).T))
    ud = vec[:, 1] if vec[1, 1] < 0 else -vec[:, 1]              # along the dam, north to south
    vd = np.array([-ud[1], ud[0]])
    s = (E - c[0]) * ud[0] + (N - c[1]) * ud[1]
    q = (E - c[0]) * vd[0] + (N - c[1]) * vd[1]
    low = inside & (P.dsm < 9.0)
    high = inside & (P.dsm >= 9.0) & (P.dsm < 11.3)
    piers_m = inside & (P.dsm >= 11.3)
    q_low, q_high = float(np.median(q[low])), float(np.median(q[high]))
    if q_high < q_low:                                          # vd points upstream (to the high gate deck)
        vd, q, q_low, q_high = -vd, -q, -q_low, -q_high
    z_low, z_high = float(np.median(P.dsm[low])), float(np.median(P.dsm[high]))
    s0, s1 = float(np.percentile(s[inside], 1)), float(np.percentile(s[inside], 99))
    # deck extents across the dam from its median section (1 m bins over the middle 60 %)
    mid = P.mask(corr) & (np.abs(s - (s0 + s1) / 2) < 0.3 * (s1 - s0))
    qb = np.arange(-9.0, 9.0, 0.5)
    sec = np.array([np.median(P.dsm[mid & (q >= a) & (q < a + 0.5)]) if (mid & (q >= a) & (q < a + 0.5)).any()
                    else np.nan for a in qb])
    on_low = np.abs(sec - z_low) < 0.7
    on_high = np.abs(sec - z_high) < 0.7
    ql0, ql1 = float(qb[on_low].min()), float(qb[on_low].max() + 0.5)
    qh0, qh1 = float(qb[on_high].min()), float(qb[on_high].max() + 0.5)
    gap = (max(qh0, ql1) + min(qh0, ql1)) / 2                  # the open slot over the gates between the decks
    ql1, qh0 = gap - 0.5, gap + 0.5
    # each deck's length: its cells (within 0.7 m of its level) along the dam, 1st to 99th percentile
    s_low = s[inside & (q > ql0) & (q < ql1) & (np.abs(P.dsm - z_low) < 0.7)]
    s_high = s[inside & (q > qh0) & (q < qh1) & (np.abs(P.dsm - z_high) < 0.7)]
    sl0, sl1 = float(np.percentile(s_low, 2)), float(np.percentile(s_low, 98))
    sh0, sh1 = float(np.percentile(s_high, 4)), float(np.percentile(s_high, 96))

    def at(s_, q_):
        return c + ud * s_ + vd * q_

    def rect(sa, sb, qa, qb):
        return [at(sa, qa), at(sb, qa), at(sb, qb), at(sa, qb)]
    # piers: components of the lidar's highest cells, ordered along the dam
    lab, n = ndimage.label(piers_m)
    piers = []
    for i in range(1, n + 1):
        sel = lab == i
        if sel.sum() >= 4:
            piers.append((float(np.median(s[sel])), float(np.percentile(P.dsm[sel], 75)), float(np.median(q[sel]))))
    piers.sort()
    merged = []
    for p in piers:
        if merged and p[0] - merged[-1][0] < 4.0:
            continue
        merged.append(p)
    piers = merged
    pw = 2.6
    # decks: walkway (downstream) 1.5 m deep over the spandrels, gate deck 1.2 m deep
    m.extend(quad_box(rect(sl0, sl1, ql0, ql1), z_low - 1.5, z_low, m, CONCRETE, SNOW))
    m.extend(quad_box(rect(sh0, sh1, qh0, qh1), z_high - 1.2, z_high, m, CONCRETE, SNOW))
    piers = [p for p in piers if sh0 - 2.0 <= p[0] <= sh1 + 2.0]
    for sp, zp, qp in piers:                                     # piers from the river bed, hoist housings on top
        m.extend(quad_box(rect(sp - pw / 2, sp + pw / 2, ql0 + 0.1, ql1), None, z_low - 1.5, m, CONCRETE))
        m.extend(quad_box(rect(sp - pw / 2, sp + pw / 2, qh0, qh1 - 0.2), None, z_high - 1.2, m, CONCRETE))
        m.extend(quad_box(rect(sp - 1.4, sp + 1.4, qp - 1.6, qp + 1.6), z_high, zp, m, HOUSE_WALL, SNOW))
    bays = [(a[0] + pw / 2, b[0] - pw / 2) for a, b in zip(piers[:-1], piers[1:]) if b[0] - a[0] > 6.0]
    # arched spandrel on the walkway's downstream face, one arch per bay
    to3_base = {"q": ql0 + 0.75}                                 # the spandrels stand under the walkway's edge

    def to3(a, b_, h):
        p = c[None, :] + np.outer(np.asarray(a, float), ud) + np.outer(-np.asarray(h, float) + to3_base["q"], vd)
        return np.column_stack([gx(p[:, 0]), m.y(p[:, 0], p[:, 1], z_low + np.asarray(b_, float)), gz(p[:, 1])])
    for sa, sb in bays:
        span, h_top, h_spring = sb - sa, -1.5, -4.2
        rr = span / 2
        ang = np.linspace(0, math.pi, 13)
        arch_pts = [(sa + rr - rr * math.cos(a), h_spring + 0.6 * rr * math.sin(a)) for a in ang]
        panel = Polygon([(sa, h_spring), *arch_pts[1:-1], (sb, h_spring), (sb, h_top), (sa, h_top)]).buffer(0)
        for p in polys(panel):
            m.extend(prism(p, 0.0, 0.7, CONCRETE, CONCRETE, CONCRETE, to3=to3))
    # Tainter gates: a curved skin facing upstream in each bay, on arms to a trunnion on the piers
    R, z_t = 7.0, 4.0
    sill, crest = LAKE_M - 3.66, LAKE_M + 0.4
    q_t = qh1 - 0.6 - R                                          # skins under the gate deck's upstream edge
    for sa, sb in bays:
        th0, th1 = math.asin((sill - z_t) / R), math.asin((crest - z_t) / R)
        angs = np.linspace(th0, th1, 5)
        for a0, a1 in zip(angs[:-1], angs[1:]):
            pts = []
            for rr_ in (R, R - 0.25):
                for a in (a0, a1):
                    for s_ in (sa + 0.1, sb - 0.1):
                        p = at(s_, q_t + rr_ * math.cos(a))
                        pts.append(P3(m, *p, z_t + rr_ * math.sin(a)))
            Vb = np.array(pts)
            Fb = np.array([[0, 1, 3], [0, 3, 2], [4, 6, 7], [4, 7, 5], [0, 4, 5], [0, 5, 1],
                           [2, 3, 7], [2, 7, 6], [0, 2, 6], [0, 6, 4], [1, 5, 7], [1, 7, 3]])
            m.add(solid(Vb, Fb, TAINTER))
        for s_ in (sa + 0.4, sb - 0.4):
            m.add(box(P3(m, *at(s_, q_t + R * math.cos(th1) - 0.2), crest - 0.2), P3(m, *at(s_, q_t), z_t), 0.35, TAINTER))
            m.add(box(P3(m, *at(s_, q_t + R * math.cos(th0) - 0.2), sill + 0.2), P3(m, *at(s_, q_t), z_t), 0.35, TAINTER))
    m.extend(railing(m, [at(sl0, ql0 + 0.3), at(sl1, ql0 + 0.3)], z_low, RAIL, h=1.1, pitch=3.0, w=0.06))
    m.extend(railing(m, [at(sh0, qh1 - 0.3), at(sh1, qh1 - 0.3)], z_high, RAIL, h=1.1, pitch=3.0, w=0.06))
    return {"walkway_m": round(z_low, 2), "gate_deck_m": round(z_high, 2), "length_m": round(sh1 - sh0, 1),
            "piers": [{"s_m": round(p[0], 1), "top_m": round(p[1], 2)} for p in piers], "bays": len(bays),
            "bay_widths_m": [round(b - a, 1) for a, b in bays],
            "tainter_gate": {"sill_m": round(sill, 2), "crest_m": round(crest, 2), "radius_m": R}}, corr


def fish_ladder(m, P):
    """The ladder's open top along OSM's fish_pass ways: side walls at the lidar's top, a weir every
    2.4 m and the pools stepping down 1 ft per weir from the lake toward the Sound."""
    line = LineString(FISH_LADDER)
    L = line.length
    E, N = P.centres()
    band = P.mask(line.buffer(3.2)) & ~P.mask(line.buffer(2.0))
    z_wall = float(np.percentile(P.dsm[band], 60))
    parts = []
    for side in (-1, 1):
        edge = line.offset_curve(side * 2.75)
        for a, b in zip(list(edge.coords)[:-1], list(edge.coords)[1:]):
            d = np.array(b) - np.array(a)
            if np.linalg.norm(d) < 0.2:
                continue
            nrm = np.array([-d[1], d[0]]) / np.linalg.norm(d) * 0.25
            parts += quad_box([np.array(a) - nrm, np.array(b) - nrm, np.array(b) + nrm, np.array(a) + nrm],
                              None, z_wall, m, CONCRETE, SNOW)
    pools = []
    n = int(L // 2.4)
    zw = LAKE_M - 0.2
    for i in range(n):
        s0, s1 = i * 2.4, min((i + 1) * 2.4, L)
        seg = shapely.ops.substring(line, s0, s1)
        poly = seg.buffer(2.5, cap_style="flat")
        # pools fall one weir (1 ft) each from the lake (the 2021 lidar sees 5.4 m all along: the
        # gratings over the pools, not the water)
        zw = max(1.6, LAKE_M - 0.2 - WEIR_DROP * i)
        parts += prism(poly, m.ybot, lambda a, b, zw=zw: m.y(a, b, zw), CONCRETE_WET, WATER, None)
        p = line.interpolate(s1)
        q = line.interpolate(min(s1 + 0.1, L))
        d = np.array([q.x - p.x, q.y - p.y])
        d = d / (np.linalg.norm(d) + 1e-9)
        nv = np.array([-d[1], d[0]])
        a, b = np.array([p.x, p.y]) - nv * 2.5, np.array([p.x, p.y]) + nv * 2.5
        parts += quad_box([a - d * 0.15, b - d * 0.15, b + d * 0.15, a + d * 0.15], None, zw + 0.35, m, CONCRETE)
        pools.append(round(zw, 2))
    m.extend(parts)
    return {"wall_top_m": round(z_wall, 2), "length_m": round(L, 1), "pools_m": pools}


# ------------------------------------------------------------ buildings ------

def hip(m, rect, z_eave, z_ridge, rgb_top, rgb_side):
    """Hip roof over a plan rectangle (4 corners, long sides 0-1 and 2-3) rising to a ridge."""
    r = [np.asarray(p, float) for p in rect]
    L, W = np.linalg.norm(r[1] - r[0]), np.linalg.norm(r[3] - r[0])
    if W > L:
        r = r[1:] + r[:1]
        L, W = W, L
    u = (r[1] - r[0]) / L
    inset = min(W / 2, (z_ridge - z_eave) * 1.4, L / 2 - 0.3)
    c = sum(r) / 4
    ra, rb = c - u * (L / 2 - inset), c + u * (L / 2 - inset)
    Vt = [P3(m, *p, z_eave) for p in r] + [P3(m, *ra, z_ridge), P3(m, *rb, z_ridge)]
    Vt = np.array(Vt)
    F = np.array([[0, 1, 5], [0, 5, 4], [1, 2, 5], [2, 3, 4], [2, 4, 5], [3, 0, 4]])
    F = oriented(Vt, F, np.array([0, 1.0, 0]))
    nrm = np.cross(Vt[F[:, 1]] - Vt[F[:, 0]], Vt[F[:, 2]] - Vt[F[:, 0]])
    slope = np.degrees(np.arccos(np.clip(nrm[:, 1] / np.linalg.norm(nrm, axis=1), -1, 1)))
    out = []
    for f, sl in zip(F, slope):
        Vf = Vt[f]
        out.append((Vf, np.array([[0, 1, 2]]), colours(rgb_top if sl < 40 else rgb_side, 3)))
    return out


def rect_of(poly):
    return [np.asarray(p) for p in np.asarray(poly.minimum_rotated_rectangle.exterior.coords)[:4]]


def lidar_levels(P, poly):
    core = poly.buffer(-0.6)
    cells = P.mask(core if not core.is_empty else poly)
    rim = P.mask(poly) & ~P.mask(poly.buffer(-1.2))
    z = P.dsm[cells]
    return float(np.percentile(z, 92)), float(np.percentile(P.dsm[rim], 50)), float(np.percentile(z, 50))


def panel(m, p0, p1, z0, z1, out, rgb, d=0.06):
    """Thin closed slab on a wall face from plan p0 to p1, true heights z0..z1, standing off by d."""
    a, b = np.asarray(p0) + out * d, np.asarray(p1) + out * d
    return quad_box([a, b, b + out * 0.08, a + out * 0.08], z0, z1, m, rgb)


def administration(m, P, poly, z_deck):
    top, rim, mid = lidar_levels(P, poly)
    z_par = max(min(rim, top - 1.0), z_deck + 7.0)
    r = rect_of(poly)
    parts = prism(Polygon(r), m.ybot, float(m.y(0, 0, z_par)), ADMIN_WALL, ADMIN_WALL)
    c = sum(r) / 4
    inner = [c + (p - c) * (1 - 1.2 / max(np.linalg.norm(p - c), 1e-6)) for p in r]
    parts += hip(m, inner, z_par - 0.4, top, SNOW, TILE)
    for i in range(4):                                       # arched windows below, square ones above
        a, b = r[i], r[(i + 1) % 4]
        L = float(np.linalg.norm(b - a))
        d = (b - a) / L
        out = np.array([d[1], -d[0]])
        if np.dot(out, (a + b) / 2 - c) < 0:
            out = -out
        nwin = max(2, int(L // 4.2))
        for j in range(nwin):
            f = (j + 0.5) / nwin
            p = a + d * L * f
            parts += panel(m, p - d * 0.9, p + d * 0.9, z_deck + 1.2, z_deck + 4.6, out, FRAME_RED)
            parts += panel(m, p - d * 0.7, p + d * 0.7, z_deck + 1.35, z_deck + 4.4, out, WINDOW, d=0.12)
            parts += panel(m, p - d * 0.55, p + d * 0.55, z_deck + 6.0, z_deck + 7.1, out, WINDOW)
        parts += panel(m, a, b, z_par - 0.9, z_par - 0.6, out, (196, 194, 184))      # cornice band
    m.extend(parts)
    return {"parapet_m": round(z_par, 2), "ridge_m": round(top, 2)}


def control_tower(m, P, poly, z_deck):
    top, rim, mid = lidar_levels(P, poly)
    top = mid + 0.3                                          # the antennas stand above the roof
    r = rect_of(poly)
    c = sum(r) / 4
    z_cab = z_deck + 3.0
    base = [c + (p - c) * 0.86 for p in r]
    parts = quad_box(base, None, z_cab, m, CONCRETE)
    cab_lo = [c + (p - c) * 0.9 for p in r]
    cab_hi = [c + (p - c) * 1.0 for p in r]
    z_roof = top - 0.5
    Vc = [P3(m, *p, z_cab) for p in cab_lo] + [P3(m, *p, z_roof) for p in cab_hi]
    Fc = [[0, 1, 5], [0, 5, 4], [1, 2, 6], [1, 6, 5], [2, 3, 7], [2, 7, 6], [3, 0, 4], [3, 4, 7], [0, 2, 1], [0, 3, 2]]
    parts.append(solid(Vc, Fc, GLASS))
    for p, q in zip(cab_lo, cab_hi):                         # corner and mid mullions
        parts.append(thin(P3(m, *p, z_cab), P3(m, *q, z_roof), 0.15, COPPER))
    for i in range(4):
        for f in (0.33, 0.67):
            p = cab_lo[i] + (cab_lo[(i + 1) % 4] - cab_lo[i]) * f
            q = cab_hi[i] + (cab_hi[(i + 1) % 4] - cab_hi[i]) * f
            parts.append(thin(P3(m, *p, z_cab), P3(m, *q, z_roof), 0.1, COPPER))
    roof = [c + (p - c) * 1.08 for p in r]
    parts += quad_box(roof, z_roof, top, m, COPPER, SNOW)
    m.extend(parts)
    return {"cab_m": round(z_cab, 2), "roof_m": round(top, 2)}


def operating_house(m, P, poly, z_deck):
    top, rim, mid = lidar_levels(P, poly)
    top = min(mid + 0.4, z_deck + 4.6)                       # trees overhang No. 2 and 3
    r = rect_of(poly)
    c = sum(r) / 4
    z_wall = top - 0.9
    parts = quad_box(r, None, z_wall - 0.45, m, HOUSE_WALL)
    parts += quad_box([c + (p - c) * 1.04 for p in r], z_wall - 0.45, z_wall, m, FRIEZE)
    a_ax, b_ax = (r[1] - r[0]) / 2, (r[3] - r[0]) / 2
    rows = [(0.0, 1.0), (0.3, 0.93), (0.55, 0.8), (0.75, 0.6), (0.9, 0.36), (0.97, 0.15)]
    ang = np.linspace(0, 2 * math.pi, 14, endpoint=False)
    Vd = []
    for h, rr in rows:
        for a in ang:
            p = c + (a_ax * math.cos(a) + b_ax * math.sin(a)) * rr * 1.02
            Vd.append(P3(m, *p, z_wall + 0.9 * h))
    Vd.append(P3(m, *c, z_wall + 0.9))
    Vd = np.array(Vd)
    seg = len(ang)
    Fd = []
    for i in range(len(rows) - 1):
        for j in range(seg):
            a0, a1 = i * seg + j, i * seg + (j + 1) % seg
            Fd += [[a0, a1, a1 + seg], [a0, a1 + seg, a0 + seg]]
    last = (len(rows) - 1) * seg
    Fd += [[last + j, last + (j + 1) % seg, len(Vd) - 1] for j in range(seg)]
    Fd = np.array(Fd)
    cen = np.array([gx(c[0]), float(m.y(*c, z_wall)), gz(c[1])])
    nrm = np.cross(Vd[Fd[:, 1]] - Vd[Fd[:, 0]], Vd[Fd[:, 2]] - Vd[Fd[:, 0]])
    flip = (nrm * (Vd[Fd].mean(1) - cen)).sum(1) < 0
    Fd[flip] = Fd[flip][:, ::-1]
    parts.append((Vd, Fd, colours(SNOW, len(Vd))))
    m.extend(parts)
    return {"walls_m": round(z_wall, 2), "dome_top_m": round(top, 2)}


def hoist_house(m, P, poly, z_deck):
    top, rim, mid = lidar_levels(P, poly)
    r = rect_of(poly)
    top = mid + 0.5                                          # a crane stands over one corner
    z_e = max(mid - 0.4, z_deck + 3.0)
    parts = quad_box(r, None, z_e, m, HOUSE_WALL, SNOW)
    c = sum(r) / 4
    parts += hip(m, [c + (p - c) * 1.06 for p in r], z_e, top, SNOW, TILE)
    m.extend(parts)
    return {"eave_m": round(z_e, 2), "ridge_m": round(top, 2)}


# ----------------------------------------------------------------- entry -----

def build(b, k, tower_scale, assets=ASSETS, winding=False):
    """The Ballard Locks' glbs; returns (rows to drop, manifest info, glb paths)."""
    gates = lock_gates(k)
    ch = chambers(gates)
    zone = frame_rect(-125.0, 300.0, -48.0, ch["large"][3] + 6.5)
    P = Patch(zone.buffer(12).bounds, pad=4)
    E, N = P.centres()
    # z_deck: the median lidar of the walls next to the large chamber (the strips 2-6 m off its sides)
    t_ = (E - A[0]) * U[0] + (N - A[1]) * U[1]
    w_ = (E - A[0]) * V[0] + (N - A[1]) * V[1]
    t0, t1, ws, wn = ch["large"]
    strip = (t_ > t0 + 5) & (t_ < t1 - 5) & (((w_ > wn + 2) & (w_ < wn + 6)) | ((w_ < ws - 2) & (w_ > ws - 6)))
    strip &= (P.dsm > 5.5) & (P.dsm < 10.5)
    z_deck = float(np.median(P.dsm[strip]))
    zmin = float(P.dem[P.dem != NODATA].min())
    brows = {nm: b[b.osm_way_id == way] for nm, way in BUILDINGS.items()}
    foot = {nm: max(polys(r.geometry.iloc[0]), key=lambda p: p.area) for nm, r in brows.items() if len(r)}
    tops = [lidar_levels(P, p)[0] for p in foot.values()]
    centre = en(125.0, -10.0)
    info, paths, drop = {}, [], np.zeros(len(b), bool)

    def emit(name, m, rec, sel):
        mesh = merge(m.parts)
        export_glb({f"{name}-col": mesh}, assets / f"{name}.glb")
        paths.append(f"res://assets/{name}.glb")
        rec = {"glb": f"res://assets/{name}.glb", "lidar_check": True, "scale": m.s, "ground_plane": m.G.plane,
               **rec, "faces": int(len(mesh.faces)), "dropped_rows": int(sel.sum()),
               "dropped_osm_ids": sorted({str(x) for x in b.osm_way_id[sel]})}
        if winding:
            rec["winding"] = winding_check(m.parts)
        info[name] = rec

    # walls and gates
    mw = Flat("locks_walls", P, z_deck, z_deck + 1.5, zmin, k, tower_scale, centre)
    cham = [frame_rect(t0_, t1_, w0_, w1_) for t0_, t1_, w0_, w1_ in ch.values()]
    dam_corr = LineString(DAM_LINE).buffer(9.5, cap_style="flat")
    extra = unary_union([p.buffer(0.5) for p in foot.values()])
    mk, wall_tops, wall_area = walls(mw, P, (-125.0, 300.0, -48.0, ch["large"][3] + 6.5),
                                     unary_union(cham + [dam_corr]), z_deck, extra)
    gfacts = gate_leaves(mw, gates, z_deck)
    mw.extend(wall_rails(mw, ch, z_deck))
    mw.extend(lamp_posts(mw, ch, z_deck, mk.buffer(-0.8), extra.buffer(2.0)))
    emit("locks_walls", mw, {
        "sources": SOURCES,
        "facts": {"z_deck_m": round(z_deck, 2), "wall_tops_m": wall_tops, "wall_area_m2": round(wall_area),
                  "chambers_tw_m": {nm: [round(x, 1) for x in v] for nm, v in ch.items()},
                  "chamber_water": "both chambers at Salmon Bay's 5.63 m NAVD88 (y = E(5.63) + 0.05 = "
                                   f"{engine_y(LAKE_M, k) + 0.05:.2f}) from lakes.glb, whose Salmon Bay polygon "
                                   "reaches the lower gates; Puget Sound below them at y = "
                                   f"{engine_y(1.309, k):.3f}",
                  "gates": gfacts}}, np.zeros(len(b), bool))
    # dam and fish ladder
    md = Flat("locks_dam", P, z_deck, z_deck + 5.0, zmin, k, tower_scale, centre)
    dfacts, _ = dam(md, P, z_deck)
    emit("locks_dam", md, {"sources": SOURCES, "facts": {"spillway_dam": dfacts}}, np.zeros(len(b), bool))
    mf = Flat("locks_fish_ladder", P, z_deck, z_deck + 1.0, zmin, k, tower_scale, centre)
    ffacts = fish_ladder(mf, P)
    emit("locks_fish_ladder", mf, {
        "lidar_check": False,
        "why_not_in_lidar": "the 2021 lidar sees the ladder's gratings and walkways at 5.4-7 m, not the pools "
                            "stepping down beneath them",
        "built_to": {"pools": "one per 2.4 m, falling 1 ft (one weir) each from 0.2 m under Salmon Bay's level",
                     "channel_width_m": 5.5, "wall_top_m": ffacts["wall_top_m"], "length_m": ffacts["length_m"]},
        "sources": SOURCES[1:4] + [SOURCES[-1]], "facts": ffacts}, np.zeros(len(b), bool))
    del info["locks_fish_ladder"]["scale"]
    # buildings
    mb = Flat("locks_buildings", P, z_deck, max(tops), zmin, k, tower_scale, centre)
    bfacts = {}
    for nm, poly in foot.items():
        fn = administration if nm.startswith("admin") else control_tower if nm == "control_tower" else \
            hoist_house if nm.startswith("emergency") else operating_house
        bfacts[nm] = fn(mb, P, poly, z_deck)
    sel = b.osm_way_id.isin(list(BUILDINGS.values())).to_numpy()
    drop |= sel
    emit("locks_buildings", mb, {"sources": SOURCES, "facts": bfacts}, sel)
    return drop, info, paths
