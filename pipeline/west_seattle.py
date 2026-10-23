"""West Seattle: Little Liberty on Alki Beach, the Alki Point Light Station and the High Point library.

little_liberty       The Statue of Liberty replica the Boy Scouts of America gave the city in 1952 ("Strengthen
                     the Arm of Liberty"), recast in bronze from the stamped-copper original and set back on
                     11 September 2007 on a new pedestal in the Statue of Liberty Plaza (dedicated September
                     2008). The figure is 7.5 ft (2.29 m) from its base to the torch, 5 % of the original:
                     a signed distance field (the robe and its folds, the mantle across the chest, the raised
                     right arm and torch, the tablet in the left arm, the head and diadem) polygonised with
                     marching cubes, the crown's seven rays as tapered spikes. It stands on the faceted
                     "shuttlecock" pedestal (6 ft 6 in) under a band of lit glass panels, on a grey disc in the
                     brick plaza (painted on the terrain), facing the Sound across the promenade.
alki_point_light     The 1913 light: the octagonal concrete tower on the east side of the fog-signal building,
                     its gallery and railing, and the cylindrical fourth-order lantern (7 ft 8.5 in across
                     the glass, 2 ft 11.5 in of glazing, helical bars: the 1913 inspection report) under a red
                     cowl and ventilator ball; the fog-signal building's red hip roof and its west annex; the
                     Coal and Oil House east of the tower with its two roof ventilators.
alki_point_quarters  The two 1913 keepers' dwellings, Quarters A (south) and B (north): white frame houses of a
                     storey and a half on raised concrete basements, under steep red gable roofs (ridges north-
                     south) with gabled wall dormers, a full-length porch under the west sweep facing the light,
                     lower back parts (A's two-storey bay and one-storey extension, B's north porch and back
                     entry), all fitted to the lidar's full-density first returns.
high_point_library   The Seattle Public Library's High Point Branch (Miller Hayashi Architects, opened 19 June
                     2004): burnished red brick and glass in the Northwest Modern manner, three masses under
                     single-pitch roofs with deep cedar soffits, the lidar's: the south block's roof rises to a
                     clerestory over the link, the meeting-room wing's falls to the north; the entry canopies
                     between them. The High Point run starts on the wing's roof by its east eave.

Heights. Every model is lidar-shaped where the lidar sees it (lidarkit.mapping's rule: y = E(G) + s (z - G)
on a ground plane G fitted to the bare earth; all of these are low, s = 1). The station's OSM outlines lie
about 1.4 m south-west of the 2021 lidar, so the light's are moved onto it (SHIFT) and its roofs' eave and
ridge heights fitted to the 3x3 median DSM; the quarters are fitted to the full-density first returns (DWELLING). The statue was set up in 2007 and the lidar does see it, but only
in a few sparse returns; it is built to its published dimensions (lidar_check False).
"""
import json
import math

import geopandas as gpd
import numpy as np
import open3d as o3d
import shapely
import shapely.affinity as sa
from shapely.geometry import Point, Polygon, box
from shapely.geometry.polygon import orient
from skimage import measure

from config import CRS, OUT, ROOT, WORK, engine_y, structure_scale
from lidarkit import NODATA, SNOW, SNOW_SLOPE, Patch, ground_plane
from meshkit import export_glb, gx, gz, merge, polys, prism

ASSETS = ROOT / "game" / "assets"
FT = 0.3048


# ------------------------------------------------------------------ kit ----

def outward(P, F):
    """Faces of a convex solid (true e, n, z) wound counter-clockwise seen from outside."""
    P, F = np.asarray(P, float), np.array(F)
    c = P.mean(0)
    nrm = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
    flip = (nrm * (P[F].mean(1) - c)).sum(1) < 0
    F[flip] = F[flip][:, ::-1]
    return F


def lathe_solid(c, rows, seg=24, phase=0.0):
    """Closed solid of revolution about the vertical through c = (e, n): rows of (z, r) bottom to top,
    capped at both ends. Returns (P, F) in true coordinates, faces outward."""
    ang = phase + np.linspace(0, 2 * math.pi, seg, endpoint=False)
    P = [np.column_stack([c[0] + r * np.cos(ang), c[1] + r * np.sin(ang), np.full(seg, z)]) for z, r in rows]
    P = np.vstack(P + [[[c[0], c[1], rows[0][0]]], [[c[0], c[1], rows[-1][0]]]])
    F = []
    for i in range(len(rows) - 1):
        for j in range(seg):
            a, b = i * seg + j, i * seg + (j + 1) % seg
            F += [[a, b, b + seg], [a, b + seg, a + seg]]
    nb, nt, last = len(P) - 2, len(P) - 1, (len(rows) - 1) * seg
    F += [[nb, (j + 1) % seg, j] for j in range(seg)]
    F += [[nt, last + j, last + (j + 1) % seg] for j in range(seg)]
    return P, np.array(F)


def bar(p0, p1, w, d=None):
    """Box from p0 to p1 (true e, n, z), w x d in section. Returns (P, F)."""
    p0, p1 = np.asarray(p0, float), np.asarray(p1, float)
    ax = p1 - p0
    ax /= np.linalg.norm(ax)
    a = np.cross(ax, [0, 0, 1.0] if abs(ax[2]) < 0.9 else [1.0, 0, 0])
    a /= np.linalg.norm(a)
    b = np.cross(ax, a)
    hw, hd = w / 2, (w if d is None else d) / 2
    ring = [a * hw + b * hd, -a * hw + b * hd, -a * hw - b * hd, a * hw - b * hd]
    P = np.array([p0 + r for r in ring] + [p1 + r for r in ring])
    F = []
    for i in range(4):
        j = (i + 1) % 4
        F += [[i, j, 4 + j], [i, 4 + j, 4 + i]]
    F += [[0, 1, 2], [0, 2, 3], [4, 5, 6], [4, 6, 7]]
    return P, outward(P, F)


def rect(c, u, hl, hw):
    """Oriented rectangle: centre c, long axis u (unit), half-length hl along u, half-width hw."""
    c, u = np.asarray(c, float), np.asarray(u, float)
    v = np.array([-u[1], u[0]])
    return Polygon([c - u * hl - v * hw, c + u * hl - v * hw, c + u * hl + v * hw, c - u * hl + v * hw])


class Kit:
    """Mesh parts in true coordinates (east, north, NAVD88 z); y(e, n, z) maps them to Godot y.
    zbot(e, n) is the true height whose Godot y is the model's wall floor (under the engine ground)."""

    def __init__(self, y, zbot=None):
        self.y, self.zbot, self.parts = y, zbot, []

    def to3(self, e, n, z):
        e, n = np.asarray(e, float), np.asarray(n, float)
        z = np.broadcast_to(np.asarray(z, float), e.shape)
        return np.column_stack([gx(e), self.y(e, n, z), gz(n)])

    def prism(self, poly, z0, z1, wall, top=None, bottom=None, cuts=(), step=None):
        """meshkit.prism in true coordinates; closed (top and bottom default to the wall colour)."""
        if poly is None or poly.is_empty or poly.area < 1e-6:
            return
        flat = wall if not callable(wall) else (128, 128, 128)
        self.parts += prism(poly, z0, z1, wall, roof=flat if top is None else top,
                            floor=flat if bottom is None else bottom, cuts=cuts, step=step, to3=self.to3)

    def mesh(self, P, F, rgb):
        """Triangles F of points P (true coordinates), already wound outward; rgb one colour or one per face."""
        T = np.asarray(P, float)[np.asarray(F)]
        V = self.to3(T[..., 0].ravel(), T[..., 1].ravel(), T[..., 2].ravel())
        c = np.asarray(rgb, float)
        c = np.broadcast_to(c if c.ndim == 2 else c[None], (len(T), c.shape[-1]))
        self.parts.append((V, np.arange(len(V)).reshape(-1, 3), np.repeat(c, 3, axis=0)))

    def box(self, e0, e1, n0, n1, z0, z1, rgb, top=None):
        self.prism(box(e0, n0, e1, n1), z0, z1, rgb, top=top)

    def bar(self, p0, p1, w, rgb, d=None):
        self.mesh(*bar(p0, p1, w, d), rgb)

    def panel(self, a, b, z0, z1, rgb, proud=0.05, inset=0.0):
        """Thin slab on a wall from plan point a to b (the wall's outside on the right of a -> b), z0..z1
        (floats or functions of (e, n)), standing `proud` out of the wall plane (from `inset` inside it)."""
        a, b = np.asarray(a, float), np.asarray(b, float)
        t = (b - a) / np.linalg.norm(b - a)
        out = np.array([t[1], -t[0]])
        poly = Polygon([a - out * inset, b - out * inset, b + out * proud, a + out * proud])
        self.prism(poly, z0, z1, rgb)

    def trimesh(self):
        return merge(self.parts)


def hip_roof(kit, c, u, hl, hw, z_eave, z_top, t, roof_rgb, fascia_rgb, soffit_rgb, snow=True):
    """Hip roof solid over an oriented rectangle (centre c, long axis u, half sizes hl >= hw): eaves at
    z_eave, ridge at z_top, a fascia t deep. Slopes under SNOW_SLOPE are snow (if snow)."""
    c, u = np.asarray(c, float), np.asarray(u, float)
    if hl < hw:
        u, hl, hw = np.array([-u[1], u[0]]), hw, hl
    v = np.array([-u[1], u[0]])
    E = [c - u * hl - v * hw, c + u * hl - v * hw, c + u * hl + v * hw, c - u * hl + v * hw]
    R = [c - u * (hl - hw), c + u * (hl - hw)]
    P = np.array([[*p, z_eave] for p in E] + [[*p, z_eave - t] for p in E] + [[*p, z_top] for p in R])
    pitch = math.degrees(math.atan2(z_top - z_eave, hw))
    top = SNOW if (snow and pitch < SNOW_SLOPE) else roof_rgb
    faces = [([0, 1, 9, 8], top), ([1, 2, 9], top), ([2, 3, 8, 9], top), ([3, 0, 8], top),
             ([4, 5, 6, 7], soffit_rgb)] + [([i, (i + 1) % 4, 4 + (i + 1) % 4, 4 + i], fascia_rgb) for i in range(4)]
    F, C = [], []
    for f, rgb in faces:
        for k in range(1, len(f) - 1):
            F.append([f[0], f[k], f[k + 1]])
            C.append(rgb)
    kit.mesh(P, outward(P, F), np.array(C, float))
    return pitch


def gable_roof(kit, c, u, hl, hw, z_eave, z_top, t, roof_rgb, gable_rgb, soffit_rgb, snow=True):
    """Gable roof solid, ridge along u (half-length hl) over half-width hw; gable ends coloured gable_rgb."""
    c, u = np.asarray(c, float), np.asarray(u, float)
    v = np.array([-u[1], u[0]])
    E = [c - u * hl - v * hw, c + u * hl - v * hw, c + u * hl + v * hw, c - u * hl + v * hw]
    R = [c - u * hl, c + u * hl]
    P = np.array([[*p, z_eave] for p in E] + [[*p, z_eave - t] for p in E] + [[*p, z_top] for p in R])
    pitch = math.degrees(math.atan2(z_top - z_eave, hw))
    top = SNOW if (snow and pitch < SNOW_SLOPE) else roof_rgb
    faces = [([0, 1, 9, 8], top), ([2, 3, 8, 9], top), ([1, 2, 9], gable_rgb), ([3, 0, 8], gable_rgb),
             ([4, 5, 6, 7], soffit_rgb)] + [([i, (i + 1) % 4, 4 + (i + 1) % 4, 4 + i], gable_rgb) for i in range(4)]
    F, C = [], []
    for f, rgb in faces:
        for k in range(1, len(f) - 1):
            F.append([f[0], f[k], f[k + 1]])
            C.append(rgb)
    kit.mesh(P, outward(P, F), np.array(C, float))
    return pitch


def hip_height(e, n, c, hl_e, hl_n, z_eave, z_top):
    """True height of an axis-aligned hip roof (centre c, half sizes) at plan points; NaN outside it."""
    de, dn = hl_e - np.abs(np.asarray(e) - c[0]), hl_n - np.abs(np.asarray(n) - c[1])
    d = np.minimum(de, dn)
    z = np.minimum(z_eave + (z_top - z_eave) / min(hl_e, hl_n) * d, z_top)
    return np.where(d >= 0, z, np.nan)


def frame(P, area, k, tower_scale, z_top):
    """lidarkit.mapping with the stretch taken from the model's own top: (G, s, y, zbot, ybot)."""
    G = ground_plane(P, area)
    s = float(structure_scale(z_top - float(G(*np.asarray(area.centroid.coords[0]))), tower_scale))

    def y(e, n, z):
        g = G(e, n)
        return engine_y(g, k) + s * (np.asarray(z) - g)
    zmin = float(P.dem[P.mask(area.buffer(3)) & (P.dem != NODATA)].min())
    ybot = engine_y(zmin, k) - 2.0

    def zbot(e, n):
        g = G(e, n)
        return g + (ybot - engine_y(g, k)) / s
    return G, s, y, zbot, ybot


def dem_median(poly):
    P = Patch(poly.bounds, pad=3)
    return float(np.median(P.dem[P.mask(poly) & (P.dem != NODATA)]))


def fit_plane(P, poly, drop_above=None, iters=4, tol=0.35):
    """Plane z = a (e - e0) + b (n - n0) + c fitted to the 3x3 median DSM inside poly (robust:
    residuals over tol dropped and refitted). Returns (coef, e0, n0) as a function and its parameters."""
    m = P.mask(poly)
    E, N = P.centres()
    e, n, z = E[m], N[m], P.dsm[m]
    if drop_above is not None:
        keep = z < drop_above
        e, n, z = e[keep], n[keep], z[keep]
    e0, n0 = float(e.mean()), float(n.mean())
    keep = np.ones(len(z), bool)
    for _ in range(iters):
        A = np.column_stack([e[keep] - e0, n[keep] - n0, np.ones(keep.sum())])
        coef, *_ = np.linalg.lstsq(A, z[keep], rcond=None)
        res = z - (coef[0] * (e - e0) + coef[1] * (n - n0) + coef[2])
        keep = np.abs(res) < max(tol, np.percentile(np.abs(res), 60))
    a, b, c = (float(v) for v in coef)

    def f(ee, nn):
        return a * (np.asarray(ee) - e0) + b * (np.asarray(nn) - n0) + c
    f.params = [round(e0, 2), round(n0, 2), round(a, 5), round(b, 5), round(c, 3)]
    f.slope_deg = math.degrees(math.atan(math.hypot(a, b)))
    f.down_bearing = (math.degrees(math.atan2(-a, -b)) + 360) % 360
    return f


def band(hi, z, below, above):
    """Wall colours for meshkit.prism's bands: `below` where the band ends at or under z, else `above`."""
    return np.where((np.asarray(hi) <= z)[:, None], np.array(below, float), np.array(above, float))


def footprint(b, way):
    g = b.geometry[b.osm_way_id == way].iloc[0]
    return orient(max(polys(g), key=lambda p: p.area), 1.0)


def windows_along(kit, a, b, z0, z1, w, spacing, glass, trim, skip=None, proud=0.06):
    """Windows w wide on the wall a -> b (outside on the right), one per `spacing` metres, centred."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    L = float(np.linalg.norm(b - a))
    t = (b - a) / L
    count = max(1, int(L // spacing))
    for i in range(count):
        s = L * (i + 0.5) / count
        p = a + t * s
        if skip is not None and skip.contains(Point(*p)):
            continue
        kit.panel(p - t * (w / 2 + 0.1), p + t * (w / 2 + 0.1), z0 - 0.1, z1 + 0.1, trim, proud=proud * 0.6)
        kit.panel(p - t * w / 2, p + t * w / 2, z0, z1, glass, proud=proud)


# ------------------------------------------------------------- sculpture ----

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


def _smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
    return b * (1 - h) + a * h - k * h * (1 - h)


def _obox(P, c, R, h):
    """Box centred at c with local axes the rows of R and half extents h."""
    q = (P - np.asarray(c, float)) @ np.asarray(R, float).T
    d = np.abs(q) - np.asarray(h, float)
    return np.linalg.norm(np.maximum(d, 0), axis=-1) + np.minimum(d.max(-1), 0)


def _torus(P, c, R, r):
    q = P - np.asarray(c, float)
    return np.hypot(np.hypot(q[..., 0], q[..., 2]) - R, q[..., 1]) - r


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


def signed_volume(V, F):
    T = np.asarray(V, float)[np.asarray(F)]
    return float(np.einsum("ij,ij->i", T[:, 0], np.cross(T[:, 1], T[:, 2])).sum() / 6.0)


# ----------------------------------------------------------- Little Liberty --

LIBERTY_NODE = "927614360"
LIBERTY_EN = (544321.5, 5269719.6)   # the lidar's returns off it (DSM, 2 m cells) and NAIP; OSM node 1.2 m west
LIBERTY_FACING = 336.4               # deg: square to the promenade (the plaza's axis), toward the Sound
PLAZA_WAY = "942729909"              # highway=pedestrian, surface=bricks: the Statue of Liberty Plaza
STATUE_H = 7.5 * FT                  # base to torch (Wikipedia; Seattle Times 2006: "about 7 1/2 feet")
PED_H = 6.5 * FT                     # the faceted pedestal (proposal 1, Westside Seattle 2006; photographs)
BAND_H = 0.33                        # the ring of lit glass panels on it (photographs, against the figure)
PED_R = (0.80, 0.42)                 # circumradius of the pedestal's octagons at the plaza and at the top
DISC_R = 1.55                        # the grey concrete circle round the base (photographs)
PATINA = (92, 136, 118)              # painted copper green (photographs; Wikipedia: "painted copper green")
PATINA_DARK = (70, 104, 92)
CAST_STONE = (200, 194, 182)
LIT_GLASS = (214, 226, 222)
PLAZA_DISC = (122, 124, 124)
BRICK_PAVERS = (142, 86, 70)


def liberty_sdf(P):
    """The figure in its own frame: x the statue's left, y up from the plinth's foot, z forward (metres)."""
    x, y, z = P[..., 0], P[..., 1], P[..., 2]
    # robe: an elliptic column from the hem to the shoulders, with folds that deepen toward the hem
    ys = [0.05, 0.30, 0.55, 0.95, 1.20, 1.36]
    rx = np.interp(y, ys, [0.27, 0.245, 0.225, 0.19, 0.19, 0.175])
    rz = np.interp(y, ys, [0.215, 0.19, 0.17, 0.125, 0.13, 0.11])
    cz = np.interp(y, ys, [0.025, 0.02, 0.02, 0.0, 0.01, 0.0])
    th = np.arctan2(z - cz, x)
    amp = np.interp(y, [0.05, 0.6, 1.0, 1.36], [0.075, 0.045, 0.018, 0.008])
    fold = 1.0 + amp * np.cos(11 * th + 1.5 * y) + 0.5 * amp * np.cos(5 * th - 0.8)
    rad = np.hypot(x / rx, (z - cz) / rz) / fold
    d = np.maximum((rad - 1.0) * np.minimum(rx, rz), np.maximum(0.05 - y, y - 1.37))
    for part, k in ((_ell(P, (0, 1.12, 0.01), (0.19, 0.28, 0.13)), 0.08),            # torso
                    (_ell(P, (0.065, 1.22, 0.085), (0.07, 0.06, 0.06)), 0.04),          # bust
                    (_ell(P, (-0.065, 1.22, 0.085), (0.07, 0.06, 0.06)), 0.04),
                    (_ell(P, (-0.075, 0.55, 0.12), (0.09, 0.2, 0.08)), 0.06),          # right knee under the robe
                    (_cap(P, (-0.17, 1.33, -0.01), (0.17, 1.32, -0.01), 0.065, 0.065), 0.06),   # shoulders
                    (_cap(P, (0.16, 1.33, 0.075), (-0.17, 0.80, 0.135), 0.05, 0.045), 0.04),    # mantle across
                    (_cap(P, (0.18, 1.17, 0.095), (-0.12, 0.70, 0.155), 0.035, 0.035), 0.03),   # its lower fold
                    (_cap(P, (0.235, 1.06, 0.07), (0.255, 0.40, 0.03), 0.06, 0.09), 0.06),       # cascade, left
                    (_cap(P, (0.205, 1.02, 0.12), (0.215, 0.45, 0.10), 0.03, 0.045), 0.03),
                    (_cap(P, (0.0, 1.36, 0.0), (0.0, 1.47, 0.015), 0.042, 0.04), 0.03),          # neck
                    (_ell(P, (0, 1.56, 0.01), (0.072, 0.10, 0.085)), 0.03),                      # head
                    (_ell(P, (0, 1.555, 0.092), (0.012, 0.025, 0.018)), 0.01),                    # nose
                    (_ell(P, (0, 1.586, 0.078), (0.058, 0.012, 0.02)), 0.01),                     # brow
                    (_ell(P, (0, 1.476, 0.072), (0.03, 0.025, 0.03)), 0.02),                      # chin
                    (_ell(P, (0, 1.585, -0.03), (0.08, 0.07, 0.06)), 0.02),                       # hair
                    (_ell(P, (0, 1.50, -0.07), (0.05, 0.04, 0.035)), 0.02),                       # knot
                    (_torus(P, (0, 1.625, 0.0), 0.086, 0.016), 0.015),                            # diadem
                    # right arm raised, the loose sleeve falling from it
                    (_cap(P, (-0.18, 1.33, 0.0), (-0.22, 1.63, 0.03), 0.052, 0.046), 0.04),
                    (_cap(P, (-0.22, 1.63, 0.03), (-0.205, 1.90, 0.025), 0.044, 0.036), 0.02),
                    (_ell(P, (-0.205, 1.94, 0.025), (0.038, 0.05, 0.034)), 0.015),                 # hand
                    (_ell(P, (-0.235, 1.52, -0.01), (0.06, 0.13, 0.07)), 0.04),
                    (_ell(P, (-0.215, 1.66, 0.025), (0.07, 0.06, 0.065)), 0.03),
                    # torch: handle, cup, flame
                    (_cap(P, (-0.205, 1.94, 0.025), (-0.205, 2.08, 0.025), 0.022, 0.022), 0.01),
                    (_cap(P, (-0.205, 2.075, 0.025), (-0.205, 2.12, 0.025), 0.034, 0.06), 0.008),
                    (_ell(P, (-0.205, 2.19, 0.025), (0.05, 0.075, 0.05)), 0.02),
                    (_cap(P, (-0.205, 2.19, 0.025), (-0.205, 2.284, 0.025), 0.035, 0.004), 0.02),
                    # left arm down, forearm forward under the tablet
                    (_cap(P, (0.18, 1.32, 0.0), (0.235, 1.08, 0.02), 0.05, 0.045), 0.04),
                    (_cap(P, (0.235, 1.08, 0.02), (0.215, 1.10, 0.15), 0.042, 0.036), 0.02),
                    (_ell(P, (0.215, 1.11, 0.17), (0.035, 0.045, 0.04)), 0.015),
                    (_cap(P, (0.06, 0.075, 0.18), (0.06, 0.07, 0.25), 0.035, 0.03), 0.02),          # left foot
                    ):
        d = _smin(d, part, k)
    # the tablet: upright at her left side, its face turned to the front-left, top leaning in
    nrm = np.array([math.cos(math.radians(40)), 0.0, math.sin(math.radians(40))])
    up = np.array([-0.05, 1.0, -0.12])
    up -= nrm * (up @ nrm)
    up /= np.linalg.norm(up)
    wd = np.cross(up, nrm)
    tab = _obox(P, (0.255, 1.20, 0.07), np.array([nrm, up, wd]), (0.018, 0.175, 0.10))
    d = _smin(d, tab, 0.008)
    return d


def crown_rays():
    """The seven rays: (P, F) tapered square spikes in the statue frame, from the diadem."""
    out = []
    for a in (-81, -54, -27, 0, 27, 54, 81):
        al, el = math.radians(a), math.radians(14 + 12 * math.cos(math.radians(a)))
        dirn = np.array([math.sin(al) * math.cos(el), math.sin(el), math.cos(al) * math.cos(el)])
        base = np.array([0.0, 1.628, 0.0]) + 0.088 * np.array([math.sin(al), 0.0, math.cos(al)])
        s1 = np.cross(dirn, [0, 1.0, 0])
        s1 /= np.linalg.norm(s1)
        s2 = np.cross(dirn, s1)
        w = 0.013
        P = np.array([base + w * (s1 + s2), base + w * (s1 - s2), base - w * (s1 + s2), base - w * (s1 - s2),
                      base + 0.15 * dirn])
        F = [[0, 1, 4], [1, 2, 4], [2, 3, 4], [3, 0, 4], [0, 1, 2], [0, 2, 3]]
        C = P.mean(0)
        nrm = np.cross(P[[f[1] for f in F]] - P[[f[0] for f in F]], P[[f[2] for f in F]] - P[[f[0] for f in F]])
        F = np.array(F)
        flip = (nrm * (P[F].mean(1) - C)).sum(1) < 0
        F[flip] = F[flip][:, ::-1]
        out.append((P, F))
    return out


def little_liberty(k, b):
    pts = gpd.read_file(WORK / "osm.gpkg", layer="points", columns=["osm_id"],
                        where=f"osm_id = '{LIBERTY_NODE}'").to_crs(CRS)
    osm_pt = pts.geometry.iloc[0]
    c = np.array(LIBERTY_EN)
    z0 = dem_median(Point(*c).buffer(2.0))
    y0 = engine_y(z0, k)
    kit = Kit(lambda e, n, z: y0 + (np.asarray(z) - z0))
    a = math.radians(LIBERTY_FACING)
    fwd, left = np.array([math.sin(a), math.cos(a)]), np.array([-math.cos(a), math.sin(a)])

    def plan(r, ang_deg):                        # angle from the statue's front toward her left
        t = np.radians(ang_deg)
        return c + r * (np.cos(t)[..., None] * fwd + np.sin(t)[..., None] * left)

    # the grey disc round the base, a little proud of the plaza
    P, F = lathe_solid(c, [(z0 - 0.4, DISC_R), (z0 + 0.03, DISC_R)], seg=40)
    kit.mesh(P, F, PLAZA_DISC)
    # the faceted pedestal: an octagon at the top (a face to the front) over one turned 22.5 deg at the
    # foot, so its sides are triangles, the shuttlecock with facets
    zt, zb = z0 + PED_H, z0 - 0.4
    r_b = PED_R[0] + (PED_R[0] - PED_R[1]) * 0.4 / PED_H
    top = plan(PED_R[1], 22.5 + 45 * np.arange(8))
    bot = plan(r_b, 45 * np.arange(8))
    P = np.vstack([np.column_stack([top, np.full(8, zt)]), np.column_stack([bot, np.full(8, zb)])])
    F = []
    for i in range(8):
        j = (i + 1) % 8
        F += [[i, j, 8 + j], [8 + i, 8 + j, i]]
    F += [[0, i, i + 1] for i in range(1, 7)] + [[8, 8 + i, 9 + i] for i in range(1, 7)]
    kit.mesh(P, outward(P, F), CAST_STONE)
    # the dedication plaque on the facet facing the street (behind her), near the top
    fa, fb, fc = P[3], P[4], P[8 + 4]                             # top 157.5, 202.5 deg; foot 180 deg
    nrm = np.cross(fb - fa, fc - fa)
    nrm /= np.linalg.norm(nrm)
    nrm = nrm if nrm @ np.append(-fwd, 0) > 0 else -nrm
    across = (fb - fa) / np.linalg.norm(fb - fa)
    down = np.cross(nrm, across)
    down = down if down[2] < 0 else -down
    mid = (fa + fb) / 2 + down * 0.42
    q = []
    for dz in (-0.25, 0.25):
        for dx in (-0.17, 0.17):
            q.append(mid + across * dx + down * dz)
    q = np.array(q)
    Pq = np.vstack([q - nrm * 0.01, q + nrm * 0.015])
    Fq = [[0, 1, 3], [0, 3, 2], [4, 5, 7], [4, 7, 6], [0, 1, 5], [0, 5, 4], [2, 3, 7], [2, 7, 6],
          [0, 2, 6], [0, 6, 4], [1, 3, 7], [1, 7, 5]]
    kit.mesh(Pq, outward(Pq, Fq), (88, 74, 52))
    # the band of lit glass panels: a bronze foot ring, glass between eight posts, a cornice
    oct8 = Polygon(plan(0.44, 22.5 + 45 * np.arange(8)))
    kit.prism(oct8, zt - 0.02, zt + 0.04, PATINA_DARK)
    kit.prism(oct8.buffer(-0.02, join_style="mitre"), zt + 0.04, zt + 0.26, LIT_GLASS)
    for p in plan(0.43, 22.5 + 45 * np.arange(8)):
        kit.bar([p[0], p[1], zt + 0.04], [p[0], p[1], zt + 0.26], 0.05, PATINA_DARK)
    kit.prism(Polygon(plan(0.48, 22.5 + 45 * np.arange(8))), zt + 0.26, zt + BAND_H, PATINA_DARK)
    # the figure
    zs = zt + BAND_H
    V, Fs = polygonise(liberty_sdf, (-0.36, -0.01, -0.30), (0.40, 2.32, 0.36), 0.012, 16000)

    def world(Q):
        Q = np.asarray(Q, float)
        en = c + Q[:, :1] * left + Q[:, 2:3] * fwd
        return np.column_stack([en, zs + Q[:, 1]])
    kit.mesh(world(V), Fs, PATINA)
    for Pr, Fr in crown_rays():
        kit.mesh(world(Pr), Fr, PATINA)
    # her plinth (cast with her): a low square block on the cornice
    sq = Polygon([c + fwd * dz + left * dx for dx, dz in ((-0.29, -0.25), (0.29, -0.25), (0.29, 0.27), (-0.29, 0.27))])
    kit.prism(sq, zs - 0.01, zs + 0.05, PATINA_DARK)
    mesh = kit.trimesh()
    export_glb({"little_liberty-col": mesh}, ASSETS / "little_liberty.glb")
    mp = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["osm_way_id"],
                       where=f"osm_way_id = '{PLAZA_WAY}'").to_crs(CRS)
    plaza = orient(polys(mp.geometry.iloc[0])[0], 1.0)
    statue_top = zs + 2.29 - 0.01
    foot = Point(*c).buffer(DISC_R, 32)
    return foot, {
        "glb": "res://assets/little_liberty.glb", "lidar_check": False,
        "why_not_in_lidar": "The 2021 lidar has only a few 2 m returns off a figure 0.5 m across, so it is built "
                            "to its published dimensions.",
        "position_utm": [float(c[0]), float(c[1])], "osm_node_utm": [round(osm_pt.x, 2), round(osm_pt.y, 2)],
        "facing_deg": LIBERTY_FACING, "plaza_m": round(z0, 2), "plaza_y": round(y0, 3),
        "statue_m": round(STATUE_H, 2), "pedestal_m": round(PED_H, 2), "glass_band_m": BAND_H,
        "top_m": round(statue_top, 2), "top_above_plaza_m": round(statue_top - z0, 2),
        "lidar_note": "the DSM has 2.3 m over the plaza where the statue stands and 3.6 m in cells 4 m north of it "
                      "(sparse returns off a 0.5 m figure); the model's torch is 4.6 m over the plaza",
        "ground_paint": [[list(BRICK_PAVERS), [[[round(e, 2), round(n, 2)] for e, n in plaza.exterior.coords]]]],
        "sources": [
            "OSM node 927614360 'Little Liberty' (tourism=artwork, Seattle Office of Arts & Culture GCK74.074, "
            "copper alloy, ca. 1952, 6'10\" x 3'6\" x 2'11\"); OSM way 942729909 (the brick plaza)",
            "Wikipedia, 'Statue of Liberty (Seattle)', https://en.wikipedia.org/wiki/Statue_of_Liberty_(Seattle): "
            "Boy Scouts of America 1952, 7.5 ft (2.3 m), faces north toward the water; recast in bronze in Tacoma "
            "2006-07, reinstalled 11 Sep 2007; plaza dedicated Sep 2008",
            "Seattle Times, 17 Oct 2006, 'Lady Liberty will make strong comeback on Alki', "
            "https://archive.seattletimes.com/archive/20061017/liberty17m/lady-liberty-will-make-strong-comeback-on-alki"
            ": about 7 1/2 ft from base to torch, cast bronze 1/4 in thick, 700 lb; donated bricks round the base",
            "Westside Seattle, 'Which way should Liberty face?', https://www.westsideseattle.com/node/11300: "
            "proposal 1, a 6 ft 6 in faceted 'shuttlecock' pedestal, commemorative bricks in a radial pattern, "
            "the statue facing north toward the Sound as before",
            "Photo: 'Statue of Liberty 0781.jpg', Chris Light (2026), CC BY-SA 4.0, "
            "https://commons.wikimedia.org/wiki/File:Statue_of_Liberty_0781.jpg (pose, torch, tablet, crown, the "
            "glass band, colour)",
            "Photo: 'Statue of Liberty Plaza 0767.jpg', Chris Light (2026), CC BY-SA 4.0, "
            "https://commons.wikimedia.org/wiki/File:Statue_of_Liberty_Plaza_0767.jpg (pedestal facets, plaque, "
            "the grey disc and brick plaza; pedestal to statue height about 1:1)",
            "Photo: 'Statue of Liberty Plaza 0765.jpg', Chris Light (2026), CC BY-SA 4.0, "
            "https://commons.wikimedia.org/wiki/File:Statue_of_Liberty_Plaza_0765.jpg",
            "Photo: 'West Seattle Statue of Liberty 05.jpg', Joe Mabel (2009), CC BY-SA 3.0, "
            "https://commons.wikimedia.org/wiki/File:West_Seattle_Statue_of_Liberty_05.jpg",
            "Position: the King County 2021 DSM's returns off it and USGS NAIP (public domain)",
        ],
    }


# ------------------------------------------------------- Alki Point station --

STATION_SHIFT = (1.4, 1.4)            # m east, north: the station's OSM outlines onto the 2021 lidar
LIGHT_WAY, COAL_WAY = "223489881", "233295723"
QUARTERS = {"A": "233295557", "B": "233295558"}
TOWER_APOTHEM = 2.015                 # the OSM octagon's 1.67 m sides
WHITE = (234, 234, 228)               # "liquid stone paint" white
ROOF_RED = (184, 70, 56)              # the station's red roofs (photographs)
IRON = (34, 36, 38)                   # gallery, railing and lantern ironwork
LANTERN_GLASS = (170, 188, 196)
TRIM_GREEN = (54, 82, 66)             # the fog-signal building's window frames (HistoryLink 2003 photo caption)
DARK_GLASS = (44, 52, 58)
CONCRETE = (168, 166, 160)
CHIMNEY = (150, 72, 56)

# Tower and lantern heights (true NAVD88 m). The focal plane is 38 ft 9 in above mean high water (1913 report;
# MHW 2.47 m NAVD88 from the Seattle gauge's datums, MSL 1.309 m) = 14.28 m; the lantern's glazing (2 ft 11.5 in)
# is centred on it; the cowl's top is 37 ft above the ground and the lidar's highest return 15.8 m.
GALLERY_Z = 12.60
LANTERN = dict(parapet=(12.85, 13.83), glass=(13.83, 14.73), cornice=(14.73, 14.86), cowl_top=15.62,
               ball=(15.6, 16.0), rod=16.4, r_glass=7 * FT / 2 + 8.5 * 0.0254 / 2)
# The light's outlines are moved onto the lidar and its roofs' eave and ridge (true m) fitted to the 3x3 median
# DSM over a grid of shifts and heights. The DSM keeps the highest return within 1.4 m of each cell, which lifts a
# pitched roof's lower slopes, so these eaves stand up to 0.5 m above what the photographs suggest.
SHIFT = {"fog": (0.9, 1.4), "tower": STATION_SHIFT, "coal": (1.4, 1.9)}
FOG = dict(eave=8.4, top=11.6, overhang=0.45)
ANNEX = dict(eave=7.2, top=7.9, overhang=0.3)
COAL = dict(eave=7.7, top=8.6, overhang=0.3)
# The keepers' dwellings, fitted to the lidar's full-density first returns (USGS EPT, ~14 per m2; the highest in
# each 0.5 m cell, the crowns of the lidar trees left out) with a robust least-squares fit of this form: a gable
# roof with its ridge north-south (true m), its west plane down to the eave over the full-length porch, its east
# plane to a higher eave; gabled wall dormers mid-length on both sides (face, north-south extent, ridge, eaves);
# the lower parts as flat roofs. A's north end and B's south end lie under the crowns: their gables are set by
# the OSM outlines' lengths from the ends the lidar sees. Roof edges are the eaves'; walls stand WALL_IN inside.
WALL_IN = 0.3
DWELLING = {
    "A": dict(e_w=543627.83, z_w=10.55, e_r=543635.18, z_r=15.43, e_e=543640.54, z_e=12.00,
              n0=5269317.45, n1=5269331.0,
              dormers=[(543629.52, 5269321.66, 5269327.15, 15.00, 13.50),     # west: face, n from, n to, ridge, eave
                       (543641.91, 5269321.24, 5269327.35, 15.28, 13.46)],    # east: the two-storey bay
              lows=[("back extension", (543640.54, 5269318.0, 543643.0, 5269330.0), 10.67),
                    ("back deck", (543643.0, 5269318.5, 543644.2, 5269329.0), 7.59)],
              chimneys=[(543633.3, 5269318.3, 16.3)]),
    "B": dict(e_w=543627.97, z_w=10.44, e_r=543635.53, z_r=15.46, e_e=543640.95, z_e=12.00,
              n0=5269343.9, n1=5269357.40,
              dormers=[(543629.52, 5269348.29, 5269353.47, 14.93, 13.55),
                       (543640.74, 5269348.75, 5269352.96, 14.57, 13.51)],
              lows=[("north porch", (543627.3, 5269357.1, 543633.3, 5269358.5), 9.10),
                    ("back entry", (543640.65, 5269348.0, 543643.0, 5269350.2), 10.28)],
              chimneys=[(543635.2, 5269352.6, 16.3), (543635.1, 5269349.0, 16.35)]),
}


def shifted(p, d=STATION_SHIFT):
    return sa.translate(p, *d)


def station_light(k, b):
    fog_osm = footprint(b, LIGHT_WAY)
    coal_osm = footprint(b, COAL_WAY)
    fog_all = shifted(fog_osm, SHIFT["fog"])
    coal = shifted(coal_osm, SHIFT["coal"])
    # The OSM way is the fog-signal building (8.1 x 7.5 m), its west annex and the tower's east half.
    fog = shifted(box(543567.95, 5269364.2, 543576.07, 5269371.7), SHIFT["fog"])
    annex = shifted(box(543566.10, 5269368.79, 543567.95, 5269371.28), SHIFT["fog"])
    tc = np.array([543575.62 + SHIFT["tower"][0], 5269367.86 + SHIFT["tower"][1]])
    area = shapely.union_all([fog_all, coal])
    P = Patch(area.bounds, pad=12)
    G, s, y, zbot, ybot = frame(P, area, k, 2.0, LANTERN["rod"])
    kit = Kit(y, zbot)
    g_fog = dem_median(fog)

    # fog-signal building: white concrete walls on a grey plinth, green-framed windows, red hip roof
    def plinth_of(g0):
        def plinth(out, mid, lo, hi):
            return band(hi, g0 + 0.36, CONCRETE, WHITE)
        return plinth
    plinth = plinth_of(g_fog)
    for p in (fog, annex):
        kit.prism(p, zbot, FOG["eave"] - 0.1 if p is fog else ANNEX["eave"] - 0.1, plinth, top=WHITE,
                  bottom=CONCRETE, cuts=(g_fog + 0.35,))
    x0, y0, x1, y1 = fog.bounds
    cf = np.array([(x0 + x1) / 2, (y0 + y1) / 2])
    o = FOG["overhang"]
    fog_pitch = hip_roof(kit, cf, (1.0, 0.0), (x1 - x0) / 2 + o, (y1 - y0) / 2 + o, FOG["eave"], FOG["top"], 0.22,
                         ROOF_RED, WHITE, WHITE)
    ax0, ay0, ax1, ay1 = annex.bounds
    o = ANNEX["overhang"]
    hip_roof(kit, ((ax0 + ax1) / 2 - 0.15, (ay0 + ay1) / 2), (0.0, 1.0), (ay1 - ay0) / 2 + o, (ax1 - ax0) / 2 + o,
             ANNEX["eave"], ANNEX["top"], 0.18, ROOF_RED, WHITE, WHITE)
    kit.box(cf[0] + 1.1, cf[0] + 1.65, cf[1] + 2.1, cf[1] + 2.65, FOG["eave"], FOG["top"] - 0.35, CHIMNEY, top=SNOW)
    zw0, zw1 = g_fog + 1.0, g_fog + 2.55
    windows_along(kit, (x0, y0), (x1, y0), zw0, zw1, 0.9, 2.9, DARK_GLASS, TRIM_GREEN)          # south
    windows_along(kit, (x1, y1), (x0, y1), zw0, zw1, 0.9, 2.9, DARK_GLASS, TRIM_GREEN)          # north
    windows_along(kit, (x0, ay0 - 0.05), (x0, y0), zw0, zw1, 0.9, 2.5, DARK_GLASS, TRIM_GREEN)  # west, south of annex
    kit.panel((x1, y0 + 0.55), (x1, y0 + 1.6), g_fog + 0.1, g_fog + 2.25, TRIM_GREEN, proud=0.05)  # east door
    windows_along(kit, (x1, tc[1] + TOWER_APOTHEM + 0.15), (x1, y1), zw0, zw1, 0.9, 1.4, DARK_GLASS, TRIM_GREEN)

    # tower: white octagon (flat faces to the compass points), corbelled cornice, gallery deck and railing
    def octagon(ap, phase=22.5):
        r = ap / math.cos(math.radians(22.5))
        a = np.radians(phase + 45 * np.arange(8))
        return Polygon(np.column_stack([tc[0] + r * np.cos(a), tc[1] + r * np.sin(a)]))
    kit.prism(octagon(TOWER_APOTHEM), zbot, GALLERY_Z - 0.35, WHITE)
    kit.prism(octagon(TOWER_APOTHEM + 0.18), GALLERY_Z - 0.35, GALLERY_Z, WHITE)
    kit.prism(octagon(TOWER_APOTHEM + 0.45), GALLERY_Z, GALLERY_Z + 0.22, IRON, top=SNOW)
    rail_out, rail_in = octagon(TOWER_APOTHEM + 0.40), octagon(TOWER_APOTHEM + 0.35)
    ring = rail_out.difference(rail_in)
    for zr in (GALLERY_Z + 0.55, GALLERY_Z + 1.12):
        kit.prism(ring, zr - 0.05, zr, IRON)
    for p in np.asarray(octagon(TOWER_APOTHEM + 0.375).exterior.coords)[:-1]:
        kit.bar([p[0], p[1], GALLERY_Z + 0.22], [p[0], p[1], GALLERY_Z + 1.12], 0.06, IRON)
    for (pa, pb) in zip(np.asarray(octagon(TOWER_APOTHEM + 0.375).exterior.coords)[:-1],
                        np.asarray(octagon(TOWER_APOTHEM + 0.375).exterior.coords)[1:]):
        m = (pa + pb) / 2
        kit.bar([m[0], m[1], GALLERY_Z + 0.22], [m[0], m[1], GALLERY_Z + 1.12], 0.04, IRON)
    # small windows (20 x 34 in) on the north, east and south faces, two levels
    for ang in (0, 90, -90):
        t = math.radians(ang)
        out = np.array([math.cos(t), math.sin(t)])
        along = np.array([-out[1], out[0]])
        p = tc + out * TOWER_APOTHEM
        for z0w in (g_fog + 3.6, g_fog + 6.2):
            kit.panel(p - along * 0.32, p + along * 0.32, z0w - 0.08, z0w + 0.94, WHITE, proud=0.06)
            kit.panel(p - along * 0.25, p + along * 0.25, z0w, z0w + 0.86, DARK_GLASS, proud=0.08)
    # lantern: cylindrical iron parapet, glazing with helical bars, cornice, red cowl and ventilator ball
    L = LANTERN
    rg = L["r_glass"]
    Pp, Fp = lathe_solid(tc, [(GALLERY_Z + 0.2, rg + 0.05), (L["parapet"][1], rg + 0.05)], seg=32)
    kit.mesh(Pp, Fp, IRON)
    Pg, Fg = lathe_solid(tc, [(L["glass"][0] - 0.02, rg), (L["glass"][1] + 0.02, rg)], seg=32)
    kit.mesh(Pg, Fg, LANTERN_GLASS)
    za, zb = L["glass"]
    for k_ in range(14):                                  # the helical bars, crossing in diamonds
        for sgn in (-1, 1):
            a = 2 * math.pi * k_ / 14 + np.linspace(0, sgn * 2 * math.pi / 14, 4)
            z = np.linspace(za, zb, 4)
            pts = np.column_stack([tc[0] + (rg + 0.015) * np.cos(a), tc[1] + (rg + 0.015) * np.sin(a), z])
            for p0, p1 in zip(pts[:-1], pts[1:]):
                kit.bar(p0, p1, 0.04, IRON)
    Pc, Fc = lathe_solid(tc, [(L["cornice"][0], rg + 0.1), (L["cornice"][1], rg + 0.14)], seg=32)
    kit.mesh(Pc, Fc, IRON)
    Pc, Fc = lathe_solid(tc, [(L["cornice"][1] - 0.03, rg + 0.14), (L["cornice"][1] + 0.12, rg + 0.02),
                              (L["cornice"][1] + 0.38, rg - 0.42), (L["cowl_top"] - 0.12, 0.30),
                              (L["cowl_top"], 0.12)], seg=32)
    kit.mesh(Pc, Fc, ROOF_RED)
    zb0, zb1 = L["ball"]
    rb = (zb1 - zb0) / 2
    ball_rows = [(zb0 + rb - rb * math.cos(t), max(rb * math.sin(t), 0.0)) for t in np.linspace(0, math.pi, 7)]
    Pb, Fb = lathe_solid(tc, ball_rows, seg=12)
    kit.mesh(Pb, Fb, ROOF_RED)
    kit.bar([tc[0], tc[1], zb1 - 0.02], [tc[0], tc[1], L["rod"]], 0.03, IRON)

    # Coal and Oil House: white walls, red gable roof along its length, two roof ventilators
    g_coal = dem_median(coal)
    kit.prism(coal, zbot, COAL["eave"] - 0.08, plinth_of(g_coal), top=WHITE, bottom=CONCRETE, cuts=(g_coal + 0.3,))
    cx0, cy0, cx1, cy1 = coal.bounds
    cc = np.array([(cx0 + cx1) / 2, (cy0 + cy1) / 2])
    o = COAL["overhang"]
    coal_pitch = gable_roof(kit, cc, (1.0, 0.0), (cx1 - cx0) / 2 + o, (cy1 - cy0) / 2 + o, COAL["eave"], COAL["top"],
                            0.15, ROOF_RED, WHITE, WHITE)
    for dx in (-1.1, 1.1):
        kit.box(cc[0] + dx - 0.18, cc[0] + dx + 0.18, cc[1] - 0.18, cc[1] + 0.18, COAL["top"] - 0.4,
                COAL["top"] + 0.6, ROOF_RED, top=ROOF_RED)
        Pv, Fv = lathe_solid((cc[0] + dx, cc[1]), [(COAL["top"] + 0.6 + 0.2 - 0.2 * math.cos(t), 0.2 * math.sin(t))
                                                  for t in np.linspace(0, math.pi, 6)], seg=10)
        kit.mesh(Pv, Fv, (176, 178, 176))
    kit.panel((cx1, cy0 + 0.6), (cx1, cy0 + 1.6), g_coal + 0.05, g_coal + 2.1, TRIM_GREEN, proud=0.05)
    windows_along(kit, (cx0, cy0), (cx1, cy0), g_coal + 1.0, g_coal + 1.9, 0.7, 3.0, DARK_GLASS, WHITE)

    mesh = kit.trimesh()
    export_glb({"alki_point_light-col": mesh}, ASSETS / "alki_point_light.glb")
    return [fog_all, coal], {
        "glb": "res://assets/alki_point_light.glb", "lidar_check": True, "scale": s,
        "ground_plane": [round(v, 4) for v in G.plane],
        "osm": {"lighthouse_and_fog_signal_building": LIGHT_WAY, "coal_and_oil_house": COAL_WAY},
        "osm_moved_onto_lidar_m": {k_: list(SHIFT[k_]) for k_ in ("fog", "tower", "coal")},
        "tower_centre_utm": [round(float(tc[0]), 2), round(float(tc[1]), 2)],
        "tower_across_flats_m": round(2 * TOWER_APOTHEM, 2), "ground_m": round(g_fog, 2),
        "gallery_m": GALLERY_Z, "focal_plane_m": 14.28, "lantern_glass_dia_m": round(2 * rg, 3),
        "lantern_glazing_m": round(L["glass"][1] - L["glass"][0], 2), "cowl_top_m": L["cowl_top"],
        "ventilator_top_m": L["ball"][1],
        "fog_signal_building": {"eave_m": FOG["eave"], "ridge_m": FOG["top"], "pitch_deg": round(fog_pitch, 1)},
        "coal_and_oil_house": {"eave_m": COAL["eave"], "ridge_m": COAL["top"], "pitch_deg": round(coal_pitch, 1)},
        "estimates": "the windows and doors' places, the chimney, the annex's roof, the ventilators' size",
        "sources": STATION_SOURCES + [
            "Lighthouse Service inspection report, 29 Dec 1913 (US Lighthouse Society, "
            "https://uslhs.org/gr/inventory/light_station_report.php?id=9): tower of reinforced concrete, octagonal, "
            "white ('liquid stone paint'); focal plane 38 ft 9 in above mean high water; fourth-order cylindrical "
            "lantern 7 ft 8.5 in in diameter to the glass, glazed 2 ft 11.5 in, helical bars, cast-iron cowl; "
            "windows 22 x 34 in and 20 x 34 in; oil house 6 ft 9 in x 8 ft inside, 50 ft east of the tower",
            "Photo: 'Alki Point Lighthouse 01.jpg', Joe Mabel (14 Nov 2022), CC BY-SA 4.0, "
            "https://commons.wikimedia.org/wiki/File:Alki_Point_Lighthouse_01.jpg (tower, gallery, lantern, cowl, "
            "fog-signal building)",
            "Photo: 'Alki Point Lighthouse 03.jpg', Joe Mabel (14 Nov 2022), CC BY-SA 4.0, "
            "https://commons.wikimedia.org/wiki/File:Alki_Point_Lighthouse_03.jpg (the Coal and Oil House's red "
            "gable roof and two ventilators)",
            "Photo: 'Alki Point Lighthouse 0866.jpg', Chris Light (2026), CC BY-SA 4.0, "
            "https://commons.wikimedia.org/wiki/File:Alki_Point_Lighthouse_0866.jpg",
            "Painting: Z. Vanessa Helder, 'Alki Point Lighthouse' (ca. 1935-40), Smithsonian American Art Museum "
            "1974.28.154, public domain, https://commons.wikimedia.org/wiki/File:Alki_Point_Lighthouse_SAAM-1974.28.154_1.jpg",
        ],
    }


STATION_SOURCES = [
    "OSM area 296117083 'Alki Point Light Station'; ways 223489881 (lighthouse), 233295557 (Quarters A), "
    "233295558 (Quarters B), 233295723 (Coal and Oil House), all 1913, DAHP heritage; way 233295554 (3151 Alki "
    "Ave SW) is the white condominium outside the station's fence, not a station building",
    "King County 2021 lidar (USGS 3DEP WA_KingCo_1_2021, public domain): data/out/dsm_1m.tif and dem_1m.tif; "
    "the outlines moved onto it, the roofs' eave and ridge heights fitted to its 3x3 median",
    "Wikipedia, 'Alki Point Light', https://en.wikipedia.org/wiki/Alki_Point_Light: 37 ft octagonal tower with "
    "lantern and gallery, white with red and black trim, attached to a one-storey fog-signal building; two "
    "keepers' residences",
    "HistoryLink essay 4197, 'Alki Point Light Station', https://historylink.org/File/4197; Lighthousefriends, "
    "https://lighthousefriends.com/light.asp?ID=112 (two eight-room frame dwellings)",
]


def station_quarters(k, b):
    plans = {n: box(D["e_w"], D["n0"], D["e_e"], D["n1"]) for n, D in DWELLING.items()}
    area = shapely.union_all(list(plans.values()))
    P = Patch(area.bounds, pad=12)
    z_top = max(max(c[2] for c in D["chimneys"]) for D in DWELLING.values())
    G, s, y, zbot, ybot = frame(P, area, k, 2.0, z_top)
    kit = Kit(y, zbot)
    specs, shapes = {}, []
    for name, D in DWELLING.items():
        g = dem_median(plans[name])
        e_w, z_w, e_r, z_r, e_e, z_e, n0, n1 = (D[k_] for k_ in ("e_w", "z_w", "e_r", "z_r", "e_e", "z_e", "n0", "n1"))
        sw, se = (z_r - z_w) / (e_r - e_w), (z_r - z_e) / (e_e - e_r)

        def roof(e, n, e_w=e_w, z_w=z_w, e_r=e_r, z_r=z_r, e_e=e_e, z_e=z_e):
            e = np.asarray(e, float)
            return np.where(e <= e_r, z_w + (z_r - z_w) * (e - e_w) / (e_r - e_w),
                            z_e + (z_r - z_e) * (e_e - e) / (e_e - e_r)) + 0 * np.asarray(n, float)

        def siding(out, mid, lo, hi, g=g):
            return band(hi, g + 1.01, CONCRETE, WHITE)
        (wf, wd0, wd1, wz, wze), (ef, ed0, ed1, ez, eze) = D["dormers"]
        ww, we = wf + WALL_IN, min(e_e, ef) - WALL_IN            # the walls: the west one behind the porch
        nw0, nw1 = n0 + WALL_IN, n1 - WALL_IN
        main = Polygon([(ww, nw0), (e_r, nw0), (we, nw0), (we, nw1), (e_r, nw1), (ww, nw1)])
        kit.prism(main, zbot, lambda e, n: roof(e, n) - 0.12, siding, top=WHITE, bottom=CONCRETE, cuts=(g + 1.0,))
        pitch = math.degrees(math.atan(max(sw, se)))
        top = SNOW if pitch < SNOW_SLOPE else ROOF_RED
        # the two roof planes, each run 3 cm past the ridge (a ridge cap) so the slabs are separate solids
        for x0, x1, pl in ((e_w, e_r + 0.03, lambda e, n: z_w + sw * (np.asarray(e) - e_w) + 0 * np.asarray(n)),
                           (e_r - 0.03, e_e, lambda e, n: z_e + se * (e_e - np.asarray(e)) + 0 * np.asarray(n))):
            kit.prism(box(x0, n0, x1, n1), lambda e, n, pl=pl: pl(e, n) - 0.25, pl, WHITE, top=top, bottom=WHITE)
        # gabled wall dormers (A's east one rises from the ground: a two-storey bay past the east wall)
        for face, d0, d1, zr, ze, side in ((wf, wd0, wd1, wz, wze, -1), (ef, ed0, ed1, ez, eze, 1)):
            nm, hw = (d0 + d1) / 2, (d1 - d0) / 2
            back = e_w + (zr - z_w) / sw + 0.2 if side < 0 else e_e - (zr - z_e) / se - 0.2
            fw = face - side * WALL_IN

            def gab(e, n, zr=zr, ze=ze, nm=nm, hw=hw):
                return zr - (zr - ze) * np.abs(np.asarray(n, float) - nm) / hw + 0 * np.asarray(e, float)
            x0, x1 = sorted((fw, back))
            cheeks = Polygon([(x0, d0 + WALL_IN), (x1, d0 + WALL_IN), (x1, nm), (x1, d1 - WALL_IN), (x0, d1 - WALL_IN),
                              (x0, nm)])
            kit.prism(cheeks, zbot, lambda e, n, gab=gab: gab(e, n) - 0.12, siding, top=WHITE, bottom=CONCRETE,
                      cuts=(g + 1.0,))
            x0, x1 = sorted((face, back))
            for a, b_, pl in ((d0, nm + 0.03, lambda e, n, d0=d0: ze + (zr - ze) * (np.asarray(n) - d0) / hw),
                              (nm - 0.03, d1, lambda e, n, d1=d1: ze + (zr - ze) * (d1 - np.asarray(n)) / hw)):
                kit.prism(box(x0, a, x1, b_), lambda e, n, pl=pl: pl(e, n) - 0.22 + 0 * np.asarray(e), pl, WHITE,
                          top=top, bottom=WHITE)
            for dn in (-0.75, 0.75):
                a = (fw, nm + dn - 0.4) if side > 0 else (fw, nm + dn + 0.4)
                c_ = (fw, nm + dn + 0.4) if side > 0 else (fw, nm + dn - 0.4)
                kit.panel(a, c_, ze - 1.75, ze - 0.45, DARK_GLASS, proud=0.06)
        # the porch under the west sweep: floor on the basement wall, white posts at the eave
        floor0 = g + 1.0
        kit.prism(box(e_w + 0.25, nw0 + 0.4, ww, nw1 - 0.4), zbot, floor0, CONCRETE, top=(196, 196, 190))
        for nn in np.linspace(nw0 + 0.6, nw1 - 0.6, 5):
            kit.bar([e_w + 0.45, nn, floor0], [e_w + 0.45, nn, float(roof(e_w + 0.45, nn)) - 0.2], 0.2, WHITE)
        # lower parts: flat roofs (snow) on walls, a deck, the north porch on posts
        lows = []
        for what, (q0, r0, q1, r1), zz in D["lows"]:
            lows.append({"part": what, "plan": [q0, r0, q1, r1], "top_m": zz})
            if what == "back deck":
                kit.prism(box(q0, r0, q1, r1), zbot, zz, CONCRETE, top=(150, 140, 126))
            elif what == "north porch":
                kit.prism(box(q0, r0, q1, r1 - 0.3), zbot, g + 0.6, CONCRETE, top=(196, 196, 190))
                for qq in np.linspace(q0 + 0.2, q1 - 0.2, 3):
                    kit.bar([qq, r1 - 0.2, g + 0.6], [qq, r1 - 0.2, zz - 0.2], 0.2, WHITE)
                kit.prism(box(q0, r0, q1, r1), zz - 0.2, zz, WHITE, top=SNOW)
            else:
                kit.prism(box(q0 - WALL_IN, r0 + WALL_IN, q1 - WALL_IN, r1 - WALL_IN), zbot, zz - 0.15,
                          siding, top=WHITE, bottom=CONCRETE, cuts=(g + 1.0,))
                kit.prism(box(q0, r0, q1, r1), zz - 0.22, zz, WHITE, top=SNOW)
        for ce, cn, ct in D["chimneys"]:
            kit.box(ce - 0.3, ce + 0.3, cn - 0.4, cn + 0.4, z_w, ct, CHIMNEY, top=SNOW)
        # windows: both floors on the gable ends, the ground floor on the long walls, a door on the porch
        for a, c_ in (((ww, nw0), (we, nw0)), ((we, nw1), (ww, nw1))):
            for z0w, z1w in ((g + 1.9, g + 3.35), (g + 5.0, g + 6.3)):
                windows_along(kit, a, c_, z0w, z1w, 0.85, 3.2 if z0w < g + 4 else 5.0, DARK_GLASS, WHITE)
        windows_along(kit, (we, nw0), (we, nw1), g + 1.9, g + 3.35, 0.85, 3.2, DARK_GLASS, WHITE,
                      skip=shapely.union_all([box(*l_[1]) for l_ in D["lows"]]).buffer(0.4))
        windows_along(kit, (ww, nw1), (ww, nw0), g + 1.9, g + 3.35, 0.85, 3.2, DARK_GLASS, WHITE)
        kit.panel((ww, (nw0 + nw1) / 2 + 0.5), (ww, (nw0 + nw1) / 2 - 0.5), floor0, floor0 + 2.1, (96, 98, 96))
        shapes.append(shapely.union_all([plans[name]] + [box(*l_[1]) for l_ in D["lows"]]))
        specs[name] = {"osm_way": QUARTERS[name], "ground_m": round(g, 2), "ridge_m": z_r, "west_eave_m": z_w,
                       "east_eave_m": z_e, "pitch_deg": round(pitch, 1), "ridge_e": e_r,
                       "eaves_e": [e_w, e_e], "gables_n": [n0, n1], "dormers": D["dormers"], "lower_parts": lows}
    mesh = kit.trimesh()
    export_glb({"alki_point_quarters-col": mesh}, ASSETS / "alki_point_quarters.glb")
    return shapes, {
        "glb": "res://assets/alki_point_quarters.glb", "lidar_check": True, "scale": s,
        "ground_plane": [round(v, 4) for v in G.plane], "houses": specs,
        "estimates": "the walls' and windows' places, the porch posts, the chimneys' size; A's north and B's south "
                     "gable (under tree crowns) from the OSM outlines' lengths",
        "sources": STATION_SOURCES + [
            "USGS 3DEP EPT copy of the King County 2021 lidar (public domain): full-density first returns round the "
            "houses (data/raw/ept_models/alki_point_quarters.npz), the highest in each 0.5 m cell, to which the roofs "
            "are fitted",
            "Lighthouse Service inspection report, 29 Dec 1913: dwelling frame with concrete basement, eight rooms "
            "including bathroom, white with grey trimmings, https://uslhs.org/gr/inventory/light_station_report.php?id=9",
            "OSM ways 233295557 and 233295558: building:levels 1, roof:levels 1 (a storey and a half)",
            "Photo: 'Alki Point Lighthouse 01.jpg', Joe Mabel (14 Nov 2022), CC BY-SA 4.0, "
            "https://commons.wikimedia.org/wiki/File:Alki_Point_Lighthouse_01.jpg (a quarters house: white "
            "clapboard, porch columns, raised concrete basement)",
            "Photo: 'Alki Point Lighthouse vicinity from Puget Sound.jpg', Joe Mabel (2009), CC BY-SA 3.0, "
            "https://commons.wikimedia.org/wiki/File:Alki_Point_Lighthouse_vicinity_from_Puget_Sound.jpg "
            "(white houses with red roofs behind the light)",
        ],
    }


# ------------------------------------------------------- High Point library --

LIB_WAY = "231984722"
LIB_START = (546960.19, 5266271.23)   # the High Point run's first point (its entrance node, 7712174524)
BRICK = (148, 74, 58)                 # burnished red brick (photographs)
BRICK_DARK = (92, 56, 48)
GLASS = (56, 68, 78)
MULLION = (54, 54, 52)
SOFFIT = (176, 118, 76)               # cedar soffits and exposed rafters
FASCIA = (186, 188, 188)
TERRACOTTA = (170, 96, 66)
LIB_T = 0.4                           # roof slab: snow on top, metal fascia, cedar soffit
# Roof pieces (the lidar's and NAIP's extents; walls are the OSM outline's): planes fitted to the 3x3 median DSM.
LIB_ROOFS = {
    "south": (box(546944.1, 5266244.4, 546977.4, 5266260.9), box(546945.5, 5266245.5, 546976.0, 5266260.0)),
    "link": (shapely.union_all([box(546953.0, 5266260.9, 546973.0, 5266265.0),
                                box(546962.0, 5266265.0, 546966.2, 5266268.8)]),
             box(546954.0, 5266261.5, 546972.0, 5266264.5)),
    "west_canopy": (box(546947.6, 5266260.9, 546953.0, 5266265.2), box(546948.5, 5266261.5, 546952.5, 5266264.5)),
    "east": (shapely.union_all([box(546966.2, 5266265.0, 546977.4, 5266269.0),
                                box(546973.0, 5266260.9, 546977.4, 5266265.0)]),
             box(546967.0, 5266265.5, 546973.5, 5266268.5)),
    "wing": (box(546942.0, 5266265.0, 546962.0, 5266277.0), box(546943.0, 5266266.0, 546961.0, 5266276.3)),
}


def library(k, b):
    W = footprint(b, LIB_WAY)
    roofs_all = shapely.union_all([r for r, _ in LIB_ROOFS.values()])
    area = W.union(roofs_all)
    P = Patch(area.bounds, pad=15)
    planes = {}
    for name, (roof, fit) in LIB_ROOFS.items():
        if name in ("link", "west_canopy", "east"):
            zc = float(np.median(P.dsm[P.mask(fit)]))

            def flat(e, n, zc=zc):
                return np.full(np.shape(e), zc)
            flat.params, flat.slope_deg, flat.down_bearing = [0, 0, 0, 0, round(zc, 3)], 0.0, None
            planes[name] = flat
        else:
            planes[name] = fit_plane(P, fit, drop_above=121.5)
    z_top = max(float(planes["south"](*np.asarray(LIB_ROOFS["south"][0].exterior.coords)[:-1].T).max()), 0)
    G, s, y, zbot, ybot = frame(P, area, k, 2.0, z_top)
    kit = Kit(y, zbot)
    g = dem_median(W)

    # roofs: snow on top, metal fascia, cedar soffit
    for name, (roof, _) in LIB_ROOFS.items():
        f = planes[name]
        kit.prism(roof, lambda e, n, f=f: f(e, n) - LIB_T, f, FASCIA, top=SNOW, bottom=SOFFIT)

    # walls under each roof: brick on a concrete base, up into the roof slab
    cuts_e, cuts_n = (546953.0, 546960.8), (5266260.9, 5266265.0)
    regions = {
        "south": W.intersection(box(546900, 5266200, 547000, cuts_n[0])),
        "link": W.intersection(box(cuts_e[0], cuts_n[0], 547000, cuts_n[1])),
        "west_canopy": W.intersection(box(546900, cuts_n[0], cuts_e[0], cuts_n[1])),
        "east": W.intersection(box(cuts_e[1], cuts_n[1], 547000, 5266300)),
        "wing": W.intersection(box(546900, cuts_n[1], cuts_e[1], 5266300)),
    }

    def brick(out, mid, lo, hi):
        return band(hi, g + 0.46, CONCRETE, BRICK)
    for name, reg in regions.items():
        f = planes[name]
        for p in polys(reg.buffer(-0.002, join_style="mitre")):
            kit.prism(orient(p, 1.0), zbot, lambda e, n, f=f: f(e, n) - LIB_T * 0.5, brick, top=BRICK,
                      bottom=CONCRETE, cuts=(g + 0.45,))

    def glazing(a, b_, z0, z1, pitch=1.6, proud=0.05, transoms=()):
        """Glass on the wall a -> b_ (outside on the right) from z0 to z1 (floats or plane functions), mullions
        every `pitch` m and rails at its foot, its head and the `transoms` heights."""
        a, b_ = np.asarray(a, float), np.asarray(b_, float)
        L = float(np.linalg.norm(b_ - a))
        t = (b_ - a) / L
        out = np.array([t[1], -t[0]])
        kit.panel(a, b_, z0, z1, GLASS, proud=proud)
        f0 = z0 if callable(z0) else (lambda e, n, z=z0: np.full(np.shape(e), z))
        f1 = z1 if callable(z1) else (lambda e, n, z=z1: np.full(np.shape(e), z))
        for sx in np.linspace(0, L, max(int(round(L / pitch)), 1) + 1):
            p = a + t * sx + out * (proud + 0.03)
            za, zb_ = float(f0(p[0], p[1])), float(f1(p[0], p[1]))
            kit.bar([p[0], p[1], za], [p[0], p[1], zb_], 0.07, MULLION)
        for ff in [f0, f1] + [lambda e, n, z=z: np.full(np.shape(e), z) for z in transoms]:
            pa, pb = a + out * (proud + 0.02), b_ + out * (proud + 0.02)
            kit.bar([pa[0], pa[1], float(ff(*pa))], [pb[0], pb[1], float(ff(*pb))], 0.07, MULLION)

    S, Wg = planes["south"], planes["wing"]
    sx0, sy0, sx1 = 546944.55, 5266246.1, 546975.32
    # south block: the broad west glass, low windows on the south, clerestories under the roof all round
    glazing((sx0, 5266260.4), (sx0, 5266249.6), g + 0.3, lambda e, n: S(e, n) - 0.75, transoms=(g + 2.7,))
    glazing((sx0 + 3.6, sy0), (sx1 - 1.0, sy0), g + 0.75, g + 2.45, pitch=1.6)
    glazing((sx0, sy0), (sx1, sy0), lambda e, n: S(e, n) - 1.45, lambda e, n: S(e, n) - 0.7, pitch=3.2)
    glazing((sx1, sy0), (sx1, 5266260.4), lambda e, n: S(e, n) - 1.45, lambda e, n: S(e, n) - 0.7, pitch=3.2)
    glazing((sx0, 5266249.6), (sx0, sy0), lambda e, n: S(e, n) - 1.45, lambda e, n: S(e, n) - 0.7, pitch=3.2)
    zl = float(planes["link"](546960, 5266263))
    glazing((546973.0, 5266260.9), (546953.2, 5266260.9), zl + 0.05, lambda e, n: S(e, n) - 0.65, pitch=1.6)
    # west entry (glass under the canopy) and its two posts
    glazing((546949.6, 5266265.0), (546949.6, 5266260.9), g + 0.0, float(planes["west_canopy"](0, 0)) - 0.6)
    for pn in (5266261.3, 5266264.8):
        kit.bar([546947.9, pn, zbot(546947.9, pn)], [546947.9, pn, float(planes["west_canopy"](0, 0)) - LIB_T],
                0.16, MULLION)
    # wing: the large low bay window on the north, a corner window, clerestories, the east entry
    nw, ne = np.array([546941.58, 5266275.32]), np.array([546959.38, 5266276.74])
    t = (ne - nw) / np.linalg.norm(ne - nw)
    outn = np.array([t[1], -t[0]]) * -1.0                           # north wall's outside (the ring runs west here)
    b0, b1 = nw + t * 5.0, nw + t * 13.5
    bay = Polygon([b0, b1, b1 + outn * 0.9, b0 + outn * 0.9])
    kit.prism(orient(bay, 1.0), zbot, g + 0.55, CONCRETE)
    kit.prism(orient(bay, 1.0).buffer(-0.05, join_style="mitre"), g + 0.55, g + 3.0, GLASS)
    for q in (b0, b1, b0 + outn * 0.9, b1 + outn * 0.9):
        kit.bar([q[0], q[1], g + 0.55], [q[0], q[1], g + 3.0], 0.1, MULLION)
    for sx_ in np.linspace(0, 8.5, 6)[1:-1]:
        q = b0 + t * sx_ + outn * 0.9
        kit.bar([q[0], q[1], g + 0.55], [q[0], q[1], g + 3.0], 0.07, MULLION)
    kit.prism(orient(bay, 1.0).buffer(0.15, join_style="mitre"), g + 3.0, g + 3.25, FASCIA, top=SNOW, bottom=SOFFIT)
    glazing(ne, nw, lambda e, n: Wg(e, n) - 1.25, lambda e, n: Wg(e, n) - 0.55, pitch=3.2)
    sw = np.array([546942.8, 5266266.92])
    glazing(nw, sw, lambda e, n: Wg(e, n) - 1.25, lambda e, n: Wg(e, n) - 0.55, pitch=3.2)
    glazing(nw + (sw - nw) / np.linalg.norm(sw - nw) * 0.2, nw + (sw - nw) / np.linalg.norm(sw - nw) * 3.0,
            g + 0.5, g + 3.0)
    se = np.array([546960.76, 5266267.36])
    glazing(se, ne, lambda e, n: Wg(e, n) - 1.25, lambda e, n: Wg(e, n) - 0.55, pitch=3.2)
    glazing(se + (ne - se) * 0.08, se + (ne - se) * 0.55, g + 0.0, g + 2.9, pitch=1.2)
    glazing((546949.7, 5266265.0), (546960.7, 5266265.0), zl + 0.05, lambda e, n: Wg(e, n) - 0.6, pitch=1.6)
    # east part: glass and the terra cotta art wall under the east canopy
    zc = float(planes["east"](0, 0))
    glazing((546966.5, 5266267.31), (546960.76, 5266267.33), g + 0.0, zc - 0.7)
    kit.panel((546970.6, 5266267.3), (546966.6, 5266267.31), g + 0.1, zc - 0.7, TERRACOTTA, proud=0.06)
    glazing((546975.36, 5266261.0), (546975.39, 5266267.3), lambda e, n: planes["east"](e, n) - 1.4,
            lambda e, n: planes["east"](e, n) - 0.7, pitch=3.2)

    mesh = kit.trimesh()
    export_glb({"high_point_library-col": mesh}, ASSETS / "high_point_library.glb")
    start = start_report(mesh, planes["wing"], LIBRARY_RUN)
    return [W, roofs_all], {
        "glb": "res://assets/high_point_library.glb", "lidar_check": True, "scale": s,
        "ground_plane": [round(v, 4) for v in G.plane], "osm_way": LIB_WAY, "ground_m": round(g, 2),
        "roofs": {n: {"plane_e0_n0_de_dn_z0": f.params, "slope_deg": round(f.slope_deg, 1),
                      "falls_to_deg": None if f.down_bearing is None else round(f.down_bearing)}
                  for n, f in planes.items()},
        "run_start": start,
        "estimates": "the glazing's layout (bands, the bay, the entries) from photographs; the walls' thickness",
        "sources": [
            "OSM way 231984722 'The Seattle Public Library - High Point Branch' (walls); node 7712174524 (entrance)",
            "King County 2021 lidar (USGS 3DEP, public domain): the roofs' planes fitted to the 3x3 median DSM "
            "(roofs), their extents with USGS NAIP (public domain)",
            "The Seattle Public Library, 'High Point Branch highlights', "
            "https://spl.org/hours-and-locations/high-point-branch/high-point-branch-highlights: Miller Hayashi "
            "Architects 2004, opened 19 June 2004, windows on every side, west and east entry courts, terra cotta "
            "reliefs and rain chains by Steve Gardner",
            "Brad Miller, Daily Journal of Commerce, https://www.djc.com/news/ae/11157131.html: 7,000 sq ft, "
            "Northwest Modern, burnished brick and a broad sweep of glass on the west",
            "Seattle Design Commission minutes, 1 Aug 2002, https://www.seattle.gov/documents/Departments/OPCD/"
            "DesignCommission/ProjectArchive/SeattleDesignCommission-2002.08.01HighPointLibraryminutes.pdf: "
            "Selkirk Miller Hayashi Architects; the meeting room's large low bay window on the north, entry "
            "courts west and east, three masses",
            "Photo: 'High Point Seattle Library 01.JPG', Architectsea (2011), CC BY-SA 3.0, "
            "https://commons.wikimedia.org/wiki/File:High_Point_Seattle_Library_01.JPG",
            "Photos: 'Seattle, August 2026 - 262.jpg', '- 264.jpg', '- 287.jpg', Another Believer, CC BY-SA 4.0, "
            "https://commons.wikimedia.org/wiki/File:Seattle,_August_2026_-_262.jpg (west front), "
            "https://commons.wikimedia.org/wiki/File:Seattle,_August_2026_-_264.jpg (east entry, cedar soffit, "
            "terra cotta wall), https://commons.wikimedia.org/wiki/File:Seattle,_August_2026_-_287.jpg (the wing)",
        ],
    }


LIBRARY_RUN = "High Point to the Fauntleroy ferry"


def start_report(mesh, wing, run):
    """Where the High Point run starts: the roof's true height and slope under its first point, the nearest
    roof edge, and the line's points until it leaves the roof (Godot ray casts on the exported mesh)."""
    lines = json.loads((OUT / "run_lines.json").read_text())
    en = np.asarray(lines[run]["en"], float)
    scene = o3d.t.geometry.RaycastingScene()
    scene.add_triangles(o3d.core.Tensor(np.asarray(mesh.vertices, np.float32)),
                        o3d.core.Tensor(np.asarray(mesh.faces, np.uint32)))
    rays = np.column_stack([gx(en[:12, 0]), np.full(12, 2000.0), gz(en[:12, 1]), np.zeros(12), -np.ones(12),
                            np.zeros(12)])
    t = scene.cast_rays(o3d.core.Tensor(rays.astype(np.float32)))["t_hit"].numpy()
    hit = np.isfinite(t)
    on = []
    for i in range(12):
        if not hit[i]:
            break
        on.append(i)
    roof = LIB_ROOFS["wing"][0]
    leave = en[on[-1] + 1] if on and on[-1] + 1 < len(en) else None
    return {"start_en": [float(v) for v in en[0]], "start_on_roof": bool(hit[0]),
            "roof_true_m": round(float(wing(*en[0])), 2), "roof_y": round(2000.0 - float(t[0]), 2) if hit[0] else None,
            "roof_slope_deg": round(wing.slope_deg, 1), "roof_falls_to_deg": round(wing.down_bearing),
            "to_east_eave_m": round(roof.bounds[2] - en[0][0], 2), "to_north_eave_m": round(roof.bounds[3] - en[0][1], 2),
            "to_high_south_edge_m": round(en[0][1] - roof.bounds[1], 2),
            "points_on_roof": len(on), "leaves_roof_between": [[round(float(v), 2) for v in en[on[-1]]],
                                                                [round(float(v), 2) for v in leave]] if leave is not None else None,
            "drop_at_north_eave_m": round(float(wing(en[on[-1]][0], roof.bounds[3])) - dem_median(Point(*en[on[-1] + 1]).buffer(1.5)), 2)
            if leave is not None else None}


# ------------------------------------------------------------- run lines ----

def run_clearance(shapes):
    """Shortest plan distance from the model's footprints to each run line within 300 m, and the line's points
    within 3 m of them."""
    lines = json.loads((OUT / "run_lines.json").read_text())
    geom = shapely.union_all(shapes)
    out = {}
    for name, v in lines.items():
        en = np.asarray(v["en"], float)
        d = shapely.distance(geom, shapely.points(en))
        if d.min() < 300:
            out[name] = {"min_m": round(float(d.min()), 2),
                         "points_within_3m": [[round(float(a), 2), round(float(b_), 2)] for a, b_ in en[d < 3.0]][:12]}
    return out


# ------------------------------------------------------------------- build --

def build(b, k, tower_scale):
    """Little Liberty, the Alki Point Light Station (light and quarters) and the High Point library glbs;
    returns (drop, info, paths)."""
    drop = np.zeros(len(b), bool)
    info = {}
    foot, info["little_liberty"] = little_liberty(k, b)
    info["little_liberty"]["run_clearance"] = run_clearance([foot])
    shapes, info["alki_point_light"] = station_light(k, b)
    info["alki_point_light"]["run_clearance"] = run_clearance(shapes)
    shapes, info["alki_point_quarters"] = station_quarters(k, b)
    info["alki_point_quarters"]["run_clearance"] = run_clearance(shapes)
    shapes, info["high_point_library"] = library(k, b)
    info["high_point_library"]["run_clearance"] = run_clearance(shapes[:1])
    for way in (LIGHT_WAY, COAL_WAY, *QUARTERS.values(), LIB_WAY):
        drop |= (b.osm_way_id == way).to_numpy()
    paths = [m["glb"] for m in info.values()]
    return drop, info, paths
