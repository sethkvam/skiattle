"""Volunteer Park: the Seattle Asian Art Museum (1933, extended 2020) and Isamu Noguchi's Black Sun (1969).

saam        Carl F. Gould's (Bebb & Gould) Art Moderne museum, built as the Seattle Art Museum: a wide, low,
            flat-roofed block 236 ft wide (OSM way 36839785, 71.8 m), its windowless west front of light,
            warm Wilkeson sandstone in alternating 10 in and 30 in courses, facing the reservoir and the
            Water Tower's lawn. The entry is centred in a taller convex mass (10 ft above the wings) with
            three deep recesses between angled piers, each closed by an aluminium screen of lacy diamonds
            over the glazed doors and transoms; blocky stepped pilasters flank it. Concave fluted
            sections near the north and south ends half-surround semicircular fountain basins (22 ft).
            Behind the front: hipped skylights over the north and south galleries and a low gable
            skylight over the Fuller Garden Court (NRHP nomination, 2016). The back is parge-coated
            concrete: the 1947 office addition (ground level, north-east), the 1955 gallery and meeting
            room block (south-east) and LMN Architects' 2020 three-storey addition east of it (glass park
            lobby, precast gallery), which the 2021 lidar shows. Two cast-stone Bactrian camels (replicas
            of Ming tomb figures) lie on the entry landing, facing each other across the steps.
            Massing: the footprint is OSM's; every roof zone's height is the 2021 lidar's (median over
            the zone, or a hip / gable fitted to it); the front is drawn from the 1932 drawings and
            photographs at the lidar's heights. Mapped like the venues, y = E(G) + s (z - G), on a ground
            plane G through the front terrace and the back lawn (site_mapping): lidar-checked.
black_sun   Noguchi's ring of black Brazilian granite (gabbro), 110 x 37 x 108 in (2.79 m wide, 0.94 m
            thick, 2.74 m high; Seattle Office of Arts & Culture), a polished torus with flat oval and
            slab-like facets cut round both faces, the hole off centre (to the south and a little up),
            standing on edge on a flat bottom facet on a low granite platform at the west edge of the
            concourse. Its hole frames the Space Needle: the hole looks along the bearing to the Needle.
            Sculpted as an implicit solid (a superelliptic torus cut by facet planes) and polygonised
            with marching cubes, like fremont.py's troll. Position and platform from the 2021 lidar.
"""
import json
import math

import geopandas as gpd
import numpy as np
import open3d as o3d
import rasterio
import shapely
from pyproj import Transformer
from rasterio.windows import from_bounds
from shapely.geometry import LineString, Polygon, box
from shapely.geometry.polygon import orient
from shapely.ops import unary_union
from skimage import measure

from config import CRS, NEEDLE_LON_LAT, OUT, ROOT, WORK, engine_y, structure_scale
from lidarkit import NODATA, SNOW, Patch
from meshkit import beam, export_glb, godot_xyz, lathe, merge, polys, prism

ASSETS = ROOT / "game" / "assets"
SAAM_WAY = "36839785"
BLACK_SUN_NODE = "772402830"
RUN = "Volunteer Park to Lake Union"
FT, INCH = 0.3048, 0.0254

# ------------------------------------------------------------------ museum ----

# Plan frame: u along the west facade toward NNW (OSM's long edges run at 333.1 deg), v across it
# toward ENE (into the building), metres from the OSM vertex at the facade's line south of the entry.
FRAME_O = (551518.18, 5275404.56)
FRAME_BEARING = 333.1
U_C = 29.17                       # entry axis: the middle of the 236 ft front (u -6.72 .. 65.06)
TERRACE_M = 139.4                 # the paved terrace along the front (DEM)

SANDSTONE = (199, 177, 155)       # Wilkeson sandstone, light warm buff (photographs, sunlit 185 160 142)
SANDSTONE_BAND = (190, 168, 147)  # the narrow 10 in courses
STUCCO = (190, 184, 172)          # parge-coat concrete of the back and ends
ALUMINIUM = (186, 192, 196)       # the entry screens, unpainted
ENTRY_GLASS = (112, 132, 140)
SKY_GLASS = (104, 122, 134)       # skylight glazing (NAIP: pale blue-green strips)
COPPER = (96, 78, 62)             # skylight flashing (replaced 2005-07: weathered copper)
CAST_STONE = (176, 175, 170)      # the camels (photograph, overcast)
PLINTH = (150, 147, 140)
BASIN_STONE = (192, 184, 170)
FOUNTAIN = (96, 96, 92)
PRECAST = (212, 206, 194)         # 2020 addition's precast panels (estimate)

# Roof zones (u0, u1, v0, v1): each a flat roof at the lidar's median over it, unless drawn below.
ZONES = {
    "south_wing": (-8.0, 19.67, -2.0, 20.5),
    "north_wing": (38.67, 75.0, -2.0, 20.5),
    "court": (20.2, 36.6, 9.5, 31.0),
    "arm": (13.0, 20.2, 20.5, 25.0),
    "south_back": (-1.0, 5.0, 20.5, 33.0),
    "south_mid": (5.0, 13.0, 20.5, 25.0),
    "addition_1955": (5.0, 20.2, 25.0, 33.0),
    "court_east": (20.2, 36.6, 31.0, 34.0),
    "addition_2020": (-1.0, 26.0, 33.0, 49.0),
    "north_back": (36.6, 44.0, 20.5, 30.0),
    "north_gallery": (44.0, 67.0, 20.5, 24.3),
    "office_1947": (44.0, 67.0, 24.3, 30.0),
}
BACK = ("arm", "south_back", "south_mid", "addition_1955", "court_east", "addition_2020", "north_back",
        "north_gallery", "office_1947")
HIPS = {"south": (-1.0, 19.5, 8.0, 20.5), "north": (38.84, 59.34, 8.0, 20.5)}   # gallery skylights (mirrored)
GABLE = (24.0, 33.4, 9.5, 31.0)    # Fuller Garden Court skylight (38 ft court), ridge along v
CENTRE = (U_C - 9.5, U_C + 9.5)    # the taller entry mass: shoulders, pilasters, convex front
BAYS = (2.6, 1.0, 3.9, 1.0, 2.6)   # bay, pier, bay, pier, bay along the convex front (photographs)
ARC_SAGITTA = 1.0                  # OSM: the front bows 1.04 m out at the entry
RECESS = 1.2
FLUTED = (-3.23, 61.6)             # OSM's semicircle notches: the concave fluted sections' centres
LOBBY_U = 16.55                    # OSM step: the 2020 park lobby (u > LOBBY_U) stands 1.6 m further east


class Frame:
    def __init__(self, o, bearing):
        a = math.radians(bearing)
        self.o = np.asarray(o, float)
        self.u = np.array([math.sin(a), math.cos(a)])
        self.v = np.array([self.u[1], -self.u[0]])

    def en(self, u, v):
        u, v = np.asarray(u, float), np.asarray(v, float)
        return self.o[0] + u * self.u[0] + v * self.v[0], self.o[1] + u * self.u[1] + v * self.v[1]

    def uv(self, e, n):
        de, dn = np.asarray(e, float) - self.o[0], np.asarray(n, float) - self.o[1]
        return de * self.u[0] + dn * self.u[1], de * self.v[0] + dn * self.v[1]

    def poly(self, pts):
        pts = np.asarray(pts, float)
        e, n = self.en(pts[:, 0], pts[:, 1])
        return orient(Polygon(np.column_stack([e, n])).buffer(0), 1.0)

    def rect(self, u0, u1, v0, v1):
        return self.poly([(u0, v0), (u1, v0), (u1, v1), (u0, v1)])

    def dir(self, du, dv):
        """Plan direction (east, north) of a frame direction."""
        return np.array([du * self.u[0] + dv * self.v[0], du * self.u[1] + dv * self.v[1]])


def signed_volume(V, F):
    a, b, c = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]
    return float(np.einsum("ij,ij->i", a, np.cross(b, c)).sum() / 6.0)


class Kit:
    """Mesh parts in Godot coordinates, flat colour per face."""

    def __init__(self):
        self.parts = []

    def add_parts(self, parts):
        self.parts += [p for p in parts if p is not None and len(p[1])]

    def faces(self, V, F, col):
        V, F = np.asarray(V, float), np.asarray(F, int)
        col = np.asarray(col, float)
        if col.ndim == 1:
            col = np.tile(col, (len(F), 1))
        P = V[F].reshape(-1, 3)
        self.parts.append((P, np.arange(len(P)).reshape(-1, 3), np.repeat(col, 3, axis=0)))

    def solid(self, V, F, col, snow=True, face_col=None, snow_y=0.6):
        """A closed solid wound outward (positive signed volume); faces facing up paint snow."""
        V, F = np.asarray(V, float), np.asarray(F, int).copy()
        if signed_volume(V, F) < 0:
            F = F[:, ::-1]
        nrm = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
        nrm /= np.linalg.norm(nrm, axis=1, keepdims=True) + 1e-12
        c = np.tile(np.asarray(col, float), (len(F), 1)) if face_col is None else np.asarray(face_col, float).copy()
        if snow:
            c[nrm[:, 1] > snow_y, :3] = SNOW
        self.faces(V, F, c)
        return nrm

    def hull(self, P, col, snow=True, face_fn=None):
        """Convex solid of points P (Godot); face_fn(normals, centres) -> colours."""
        import trimesh
        h = trimesh.convex.convex_hull(np.asarray(P, float))
        V, F = np.asarray(h.vertices), np.asarray(h.faces)
        fc = None
        if face_fn is not None:
            nrm = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
            nrm /= np.linalg.norm(nrm, axis=1, keepdims=True) + 1e-12
            fc = face_fn(nrm, V[F].mean(1))
        self.solid(V, F, col, snow, fc)

    def oriented_faces(self, V, F, col, want):
        V, F = np.asarray(V, float), np.asarray(F, int).copy()
        nrm = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
        flip = nrm @ np.asarray(want, float) < 0
        F[flip] = F[flip][:, ::-1]
        self.faces(V, F, col)

    def mesh(self):
        return merge(self.parts)

    def triangles(self):
        return int(sum(len(p[1]) for p in self.parts))


def saam_row(b):
    sel = (b.osm_way_id == SAAM_WAY).to_numpy()
    return sel, b.geometry[sel].iloc[0]


def lidar_cells(P, area, erode=0.8):
    """DSM (3x3 median) values and their (e, n) inside area eroded by `erode`."""
    a = area.buffer(-erode) if erode else area
    m = P.mask(a) if not a.is_empty else np.zeros(P.shape, bool)
    E, N = P.centres()
    return P.dsm[m], E[m], N[m]


def fit_ridge(fr, P, rect, along_u, flat):
    """Hip (along_u) or gable (not along_u: ridge along v, gable ends) roof over rect fitted to the lidar:
    (eave, ridge) true heights minimising the median absolute error inside the rect."""
    u0, u1, v0, v1 = rect
    z, e, n = lidar_cells(P, fr.rect(*rect), 0.5)
    uu, vv = fr.uv(e, n)
    if along_u:                                  # hip: distance to the nearest edge, slopes on all sides
        d = np.minimum.reduce([uu - u0, u1 - uu, vv - v0, v1 - vv])
        half = (v1 - v0) / 2
    else:                                        # gable: distance to the long sides only
        d = np.minimum(uu - u0, u1 - uu)
        half = (u1 - u0) / 2
    best = None
    for eave in np.arange(flat - 0.3, flat + 1.2, 0.05):
        for ridge in np.arange(eave + 0.5, eave + 4.0, 0.05):
            model = np.minimum(ridge, eave + (ridge - eave) * d / half)
            err = np.median(np.abs(model - z))
            if best is None or err < best[0]:
                best = (err, eave, ridge)
    return round(float(best[1]), 2), round(float(best[2]), 2), round(float(best[0]), 3)


def site_mapping(P, fr, area, k, tower_scale):
    """lidarkit.mapping with its ground plane drawn through the bare earth on the two long sides: the
    terrace along the west front (v -6..-1.5) and the lawn east of the back (v 49.5..54), tilted across
    the building only. The usual fit (under the footprint, lifted to its 90th percentile) put the plane
    1.6 m over the front terrace; exaggerated, that would have stood the front 2.4 m taller than it is.
    With this plane the front and the back keep their true height over the ground before them."""
    def strip(u0, u1, v0, v1):
        m = P.mask(fr.rect(u0, u1, v0, v1)) & (P.dem != NODATA)
        E, N = P.centres()
        return float(np.median(P.dem[m])), float(np.mean(fr.uv(E[m], N[m])[1]))
    z_f, v_f = strip(-5.0, 63.0, -6.0, -1.5)
    z_b, v_b = strip(-1.0, 26.0, 49.5, 54.0)
    slope = (z_b - z_f) / (v_b - v_f)
    e0, n0 = fr.en(U_C, 0.0)
    z0 = z_f - slope * v_f
    plane = [float(e0), float(n0), float(slope * fr.v[0]), float(slope * fr.v[1]), float(z0)]

    def G(e, n):
        return plane[2] * (np.asarray(e) - plane[0]) + plane[3] * (np.asarray(n) - plane[1]) + plane[4]
    G.plane = plane
    top = float(np.percentile(P.dsm[P.mask(area)], 99.5))
    s = float(structure_scale(top - float(G(*np.asarray(area.centroid.coords[0]))), tower_scale))

    def y(e, n, z):
        g = G(e, n)
        return engine_y(g, k) + s * (np.asarray(z) - g)
    zmin = float(P.dem[P.mask(area.buffer(3)) & (P.dem != NODATA)].min())
    return G, s, y, engine_y(zmin, k) - 2.0, top, (round(z_f, 2), round(z_b, 2))


def build_saam(b, k, tower_scale):
    sel, foot = saam_row(b)
    foot = orient(max(polys(foot), key=lambda p: p.area), 1.0)
    fr = Frame(FRAME_O, FRAME_BEARING)
    P = Patch(foot.bounds, pad=25)
    G, s, Y, ybot, top, sides = site_mapping(P, fr, foot, k, tower_scale)

    def to3(e, n, z):
        return godot_xyz(e, n, Y(e, n, z))

    def zbot(e, n):
        g = G(e, n)
        return g + (ybot - engine_y(g, k)) / s

    def P3(u, v, z):
        """Godot points of frame points (arrays)."""
        e, n = fr.en(u, v)
        return to3(np.asarray(e), np.asarray(n), np.broadcast_to(np.asarray(z, float), np.shape(e)))

    paint, facade = Kit(), Kit()
    info_z = {}

    # ---- roof zones: lidar heights
    zone_poly = {name: fr.rect(*r).intersection(foot) for name, r in ZONES.items()}
    zone_poly["court"] = unary_union([zone_poly["court"], fr.rect(CENTRE[0], CENTRE[1], 9.5, 20.5).intersection(foot)])
    covered = unary_union(list(zone_poly.values()) + [fr.rect(CENTRE[0], CENTRE[1], -3.0, 9.5)])
    rest = foot.difference(covered)
    for name in zone_poly:
        z, _, _ = lidar_cells(P, zone_poly[name], 0.8)
        info_z[name] = round(float(np.median(z)), 2) if len(z) else None
    # the wings' flat roofs: the lidar away from the skylights (the hips' footprint + 1 m)
    hip_area = unary_union([fr.rect(*r).buffer(1.0) for r in HIPS.values()])
    for name in ("south_wing", "north_wing"):
        z, _, _ = lidar_cells(P, zone_poly[name].difference(hip_area).difference(
            fr.rect(-20, 90, -5, 1.5)), 0.5)
        info_z[name] = round(float(np.median(z)), 2)
    gz_, _, _ = lidar_cells(P, fr.rect(*ZONES["court"]).difference(fr.rect(GABLE[0] - 0.7, GABLE[1] + 0.7, -9, 99)), 0.4)
    info_z["court"] = round(float(np.median(gz_)), 2)
    # parapet along the west front: the lidar 0.4-1.0 m behind the facade line
    zp, ep, np_ = lidar_cells(P, fr.rect(-4, 63, 0.4, 1.0).intersection(foot), 0)
    up_, _ = fr.uv(ep, np_)
    wing = (up_ < CENTRE[0] - 1) | (up_ > CENTRE[1] + 1)
    parapet = round(float(np.percentile(zp[wing], 75)), 2)
    z_c, _, _ = lidar_cells(P, fr.rect(U_C - 4, U_C + 4, 2.5, 7.0), 0)
    centre_roof = round(float(np.median(z_c)), 2)
    z_cp, _, _ = lidar_cells(P, fr.rect(U_C - 8, U_C + 8, -0.5, 1.5).intersection(foot.buffer(1)), 0)
    centre_top = round(float(np.percentile(z_cp, 90)), 2)
    shoulder = round(parapet + 0.5 * (centre_top - parapet), 2)   # the step halfway (photographs)
    hips = {}
    for key, r in HIPS.items():
        hips[key] = fit_ridge(fr, P, r, True, info_z[key + "_wing"])
    gable = fit_ridge(fr, P, GABLE, False, info_z["court"])

    def wall_colour(kind):
        """meshkit.prism wall colour: sandstone courses on the front and the first bay of the ends,
        stucco elsewhere."""
        def f(out, mid, lo, hi):
            uu, vv = fr.uv(mid[:, 0], mid[:, 1])
            ou, ov = out @ fr.u, out @ fr.v
            zc = (lo + hi) / 2
            course = ((zc - TERRACE_M) % 1.016) < 0.254
            sand = np.where(course[:, None], np.array(SANDSTONE_BAND, float), np.array(SANDSTONE, float))
            front = (ov < -0.7) & (vv < 2.0)
            ends = (np.abs(ou) > 0.7) & (vv < 8.9)
            centre = (uu > CENTRE[0] - 0.3) & (uu < CENTRE[1] + 0.3) & (vv < 9.6)
            is_sand = front | ends | centre if kind == "front" else np.zeros(len(uu), bool)
            col = np.where(is_sand[:, None], sand, np.array(STUCCO, float))
            return col
        return f

    sand_cuts = sorted([TERRACE_M + 1.016 * i + d for i in range(13) for d in (0.0, 0.254)])

    # front wings and centre zone volumes (painted), with the fluted concave notches cut from the wings
    notches = []
    for uc in FLUTED:
        chord, sag = 5.4, 0.9
        R = (chord ** 2 / 4 + sag ** 2) / (2 * sag)
        th = np.linspace(-math.asin(chord / 2 / R), math.asin(chord / 2 / R), 25)
        rr = R + np.where(np.arange(25) % 2 == 0, 0.0, 0.07)           # flutes: alternate radii
        arc = np.column_stack([uc + rr * np.sin(th), (R - sag) - rr * np.cos(th)])
        notch = fr.poly(np.vstack([arc, [[uc + chord / 2 + 0.2, -0.5], [uc - chord / 2 - 0.2, -0.5]]]))
        notches.append(notch)
    notch_all = unary_union(notches)
    for name in ("south_wing", "north_wing"):
        poly = zone_poly[name].difference(notch_all)
        zr = info_z[name]
        paint.add_parts(prism(poly, zbot, zr, wall_colour("front"), roof=SNOW, cuts=sand_cuts, to3=to3))
        # parapet strip along the front and the first bay of the ends
        strip = poly.intersection(fr.rect(-20, 90, -5, 0.55)).union(
            poly.intersection(fr.rect(-20, -6.72 + 0.5, -5, 8.9))).union(poly.intersection(fr.rect(64.56, 90, -5, 8.9)))
        for p in polys(strip.buffer(0)):
            if p.area > 0.05:
                paint.add_parts(prism(p, zr - 0.05, parapet, wall_colour("front"), roof=SNOW, cuts=sand_cuts, to3=to3))
    # the hipped gallery skylights: copper curb, glass slopes
    for key, (u0, u1, v0, v1) in HIPS.items():
        eave, ridge, err = hips[key]
        w = (v1 - v0) / 2
        vm = (v0 + v1) / 2
        curb = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
        pts = [P3(u, v, z) for (u, v) in curb for z in (info_z[key + "_wing"] - 0.1, eave)]
        pts += [P3(u0 + w, vm, ridge), P3(u1 - w, vm, ridge)]

        def hip_col(nrm, cen, eave=eave):
            c = np.tile(np.array(COPPER, float), (len(nrm), 1))
            c[nrm[:, 1] > 0.3] = SKY_GLASS
            return c
        paint.hull(np.vstack(pts), COPPER, snow=False, face_fn=hip_col)
        for a, b_ in (((u0 + w, vm), (u1 - w, vm)),):              # ridge cap
            pa, pb = P3(*a, ridge + 0.08), P3(*b_, ridge + 0.08)
            V, F = beam(pa[0], pb[0], 0.25, 0.16)
            paint.solid(V, F, COPPER, snow=False)

    # court: body at the lidar level, gable skylight on top
    cpoly = zone_poly["court"]
    paint.add_parts(prism(cpoly, zbot, info_z["court"], wall_colour("back"), roof=SNOW, to3=to3))
    g0, g1, gv0, gv1 = GABLE
    eave, ridge, gerr = gable
    um = (g0 + g1) / 2
    pts = [P3(u, v, z) for u in (g0, g1) for v in (gv0, gv1) for z in (info_z["court"] - 0.1, eave)]
    pts += [P3(um, v, ridge) for v in (gv0, gv1)]

    def gable_col(nrm, cen):
        c = np.tile(np.array(STUCCO, float), (len(nrm), 1))
        c[nrm[:, 1] > 0.3] = SKY_GLASS
        return c
    paint.hull(np.vstack(pts), STUCCO, snow=False, face_fn=gable_col)
    pa, pb = P3(um, gv0, ridge + 0.08), P3(um, gv1, ridge + 0.08)
    V, F = beam(pa[0], pb[0], 0.3, 0.16)
    paint.solid(V, F, COPPER, snow=False)

    # back zones (facade shader: stucco, punched windows on the original east walls, the 2020 glass)
    def back_colour(name):
        def f(out, mid, lo, hi):
            uu, vv = fr.uv(mid[:, 0], mid[:, 1])
            ov = out @ fr.v
            col = np.tile(np.array(list(STUCCO) + [0], float), (len(uu), 1))
            if name in ("north_gallery", "office_1947", "north_back"):
                col[ov > 0.7, 3] = 128                              # the original east windows
            if name == "addition_2020":
                col[:, :3] = PRECAST
                lobby = uu > LOBBY_U - 0.3
                col[lobby, 3] = 255                                 # the glass park lobby
                col[lobby, :3] = (150, 160, 166)
                low = hi <= info_z["addition_2020"] - 9.0 + 1e-6    # the glazed lower level
                col[low, 3] = 255
            return col
        return f
    for name in BACK:
        poly = zone_poly[name]
        if poly.is_empty or poly.area < 1:
            continue
        zr = info_z[name]
        cuts = (zr - 9.0,) if name == "addition_2020" else ()
        facade.add_parts(prism(poly, zbot, zr, back_colour(name), roof=(236, 241, 248, 0), cuts=cuts, to3=to3))
        if name == "addition_2020":
            ring = poly.difference(poly.buffer(-0.4, join_style="mitre"))
            facade.add_parts(prism(ring, zr - 0.05, zr + 0.6, back_colour(name), roof=(236, 241, 248, 0), to3=to3))
    for p in polys(rest):
        if p.area < 0.5:
            continue
        z, _, _ = lidar_cells(P, p, 0.3)
        if not len(z):
            z, _, _ = lidar_cells(P, p.buffer(1.0), 0)
        facade.add_parts(prism(p, zbot, float(np.median(z)), back_colour("rest"), roof=(236, 241, 248, 0), to3=to3))

    # ---- the entry mass: shoulders, pilasters, the convex front with three recessed bays
    c0, c1 = CENTRE
    for sgn in (-1, 1):
        a, b_ = (U_C + sgn * 6.95, U_C + sgn * 9.5)
        sh = fr.rect(min(a, b_), max(a, b_), -0.35, 9.5)
        paint.add_parts(prism(sh, zbot, shoulder, wall_colour("front"), roof=SNOW, cuts=sand_cuts, to3=to3))
        a, b_ = (U_C + sgn * 5.55, U_C + sgn * 6.95)
        pl = fr.rect(min(a, b_), max(a, b_), -0.7, 9.5)
        paint.add_parts(prism(pl, zbot, centre_top, wall_colour("front"), roof=SNOW, cuts=sand_cuts, to3=to3))
    half = sum(BAYS) / 2
    R = (half ** 2 + ARC_SAGITTA ** 2) / (2 * ARC_SAGITTA)
    vc = R - ARC_SAGITTA                                            # arc centre at (U_C, vc)

    def arc_pt(s_, r=R):
        th = math.asin(s_ / R)
        return U_C + r * math.sin(th), vc - r * math.cos(th)
    arc = [arc_pt(x) for x in np.linspace(-half, half, 23)]
    front = fr.poly(arc + [(U_C + half, 9.5), (U_C - half, 9.5)])
    edges = np.cumsum([0] + list(BAYS)) - half
    bays = []
    for i in (0, 2, 4):
        s0, s1 = edges[i], edges[i + 1]
        fpts = [arc_pt(x, R + 0.4) for x in np.linspace(s0, s1, 5)]   # past the front's chords
        bpts = [arc_pt(x, R - RECESS) for x in np.linspace(s1, s0, 5)]
        bays.append((fr.poly(fpts + bpts), s0, s1))
    ground = Ground(P, k)
    e_x, n_x = fr.en(U_C, -0.6)                                     # the landing at the doors, in the engine
    g_x = float(G(e_x, n_x))
    z_land = g_x + (float(ground.y(e_x, n_x)) + 0.1 - engine_y(g_x, k)) / s
    z_bay = parapet - 0.1                                           # the screens reach the wings' top
    lower = front.difference(unary_union([q for q, _, _ in bays]).buffer(0.001))
    paint.add_parts(prism(lower, zbot, z_bay, wall_colour("front"), cuts=sand_cuts, to3=to3))
    paint.add_parts(prism(front, z_bay, centre_roof, wall_colour("front"), roof=SNOW, floor=SANDSTONE,
                          cuts=[c for c in sand_cuts if c > z_bay], to3=to3))
    band = fr.poly(arc + [arc_pt(x, R - 0.6) for x in np.linspace(half, -half, 23)])
    paint.add_parts(prism(band, centre_roof - 0.05, centre_top, wall_colour("front"), roof=SNOW, cuts=sand_cuts, to3=to3))
    # piers piercing the cornice: fins on the arc between the bays
    for i in (1, 3):
        sm = (edges[i] + edges[i + 1]) / 2
        th = math.asin(sm / R)
        a1, a2 = arc_pt(sm - 0.25, R + 0.12), arc_pt(sm + 0.25, R + 0.12)
        b1, b2 = arc_pt(sm + 0.25, R - 0.05), arc_pt(sm - 0.25, R - 0.05)
        fin = fr.poly([a1, a2, b1, b2])
        paint.add_parts(prism(fin, z_land, centre_top + 0.25, SANDSTONE, roof=SNOW, to3=to3))
    # bays: glass at the back, the aluminium screen of diamonds 0.25 m in front of it
    for q, s0, s1 in bays:
        n_g = 7
        bk = [arc_pt(x, R - RECESS + 0.02) for x in np.linspace(s0, s1, n_g)]
        V = np.vstack([P3(*bk[j], z) for j in range(n_g) for z in (z_land, z_bay)]).reshape(-1, 3)
        F = []
        for j in range(n_g - 1):
            a0, a1_, b0, b1_ = 2 * j, 2 * j + 1, 2 * j + 2, 2 * j + 3
            F += [[a0, b0, b1_], [a0, b1_, a1_]]
        mid_u, mid_v = arc_pt((s0 + s1) / 2)
        out = fr.dir(*(np.array([mid_u - U_C, mid_v - vc]) / R))
        paint.oriented_faces(V, np.array(F), ENTRY_GLASS, [out[0], 0.0, -out[1]])
        rs = R - RECESS + 0.25
        w = s1 - s0
        nd = 2 if w < 3 else 3
        dw = w / nd
        dh = dw * 1.6
        grid = []
        for x in np.linspace(s0, s1, nd + 1):                     # stiles
            grid.append(((x, z_land), (x, z_bay)))
        for zz in (z_land + 2.7, z_bay):                           # transom, head
            grid.append(((s0, zz), (s1, zz)))
        clip = box(s0, z_land, s1, z_bay)
        for j in range(-8, 14):                                    # two families of diagonals
            z0_ = z_land + j * dh
            for sgn in (1, -1):
                line = LineString([(s0 if sgn > 0 else s1, z0_), (s1 if sgn > 0 else s0, z0_ + dh * nd)])
                seg = line.intersection(clip)
                if not seg.is_empty and seg.length > 0.1:
                    c_ = np.asarray(seg.coords)
                    grid.append((tuple(c_[0]), tuple(c_[-1])))
        for (xa, za), (xb, zb_) in grid:
            pa, pb = P3(*arc_pt(xa, rs), za)[0], P3(*arc_pt(xb, rs), zb_)[0]
            if np.linalg.norm(pb - pa) < 0.05:
                continue
            V, F = beam(pa, pb, 0.07, 0.06)
            paint.solid(V, F, ALUMINIUM, snow=False)

    # ---- fountain basins before the fluted sections, the camels on the landing
    for uc in FLUTED:
        e0, n0 = fr.en(uc, 0.0)
        rim = []
        for r_ in (3.35, 3.0):
            th = np.linspace(0, math.pi, 17)
            rim.append(np.column_stack([uc + r_ * np.cos(th), -r_ * np.sin(th)]))
        curb = fr.poly(np.vstack([rim[0], rim[1][::-1]]))
        gy = ground.y(e0, n0)
        paint.add_parts(prism(curb, gy - 0.4, gy + 0.45, BASIN_STONE, roof=SNOW, to3=godot_xyz))
        inner = fr.poly(np.vstack([rim[1], [[uc - 3.0, 0.0]]]))
        paint.add_parts(prism(inner, gy - 0.4, gy + 0.2, (190, 196, 200), roof=SNOW, to3=godot_xyz))
        eb, nb = fr.en(uc, -0.9)
        for i, (r_, h0) in enumerate(((0.95, 0.2), (0.78, 0.48), (0.6, 0.76))):
            rows = [(gy + h0, r_ * 0.8), (gy + h0 + 0.1, r_), (gy + h0 + 0.2, r_)]
            V, F = lathe(eb, nb, rows, apex=gy + h0 + 0.2, seg=20)
            Vb, Fb = lathe(eb, nb, rows[:1], apex=gy + h0, seg=20)
            Vt = np.vstack([V, Vb])
            Ft = np.vstack([F, Fb[:, ::-1] + len(V)])
            paint.solid(Vt, Ft, FOUNTAIN, snow=True)
        V, F = beam(godot_xyz(np.array([eb]), np.array([nb]), gy)[0], godot_xyz(np.array([eb]), np.array([nb]), gy + 1.0)[0], 0.22)
        paint.solid(V, F, FOUNTAIN, snow=False)
    cv, cf = camel_mesh()
    camels = []
    for sgn in (-1, 1):
        uc_, vc_ = U_C + sgn * 8.0, -4.5
        e0, n0 = fr.en(uc_, vc_)
        gy = float(ground.y(e0, n0))
        fwd = fr.dir(-sgn, 0.0)                                    # heads toward the entry axis
        side = np.array([-fwd[1], fwd[0]])
        pl = Polygon([(e0 + fwd[0] * a + side[0] * c, n0 + fwd[1] * a + side[1] * c)
                      for a, c in ((-1.25, -0.48), (1.25, -0.48), (1.25, 0.48), (-1.25, 0.48))])
        paint.add_parts(prism(orient(pl, 1.0), gy - 0.4, gy + 0.42, PLINTH, roof=SNOW, to3=godot_xyz))
        E = e0 + cv[:, 0] * fwd[0] + cv[:, 2] * side[0]
        N = n0 + cv[:, 0] * fwd[1] + cv[:, 2] * side[1]
        V = godot_xyz(E, N, gy + 0.42 + cv[:, 1])
        paint.solid(V, cf, CAST_STONE, snow=True, snow_y=0.75)
        camels.append([round(float(e0), 2), round(float(n0), 2)])

    path = ASSETS / "seattle_asian_art_museum.glb"
    mp, mf = paint.mesh(), facade.mesh()
    export_glb({"seattle_asian_art_museum-col": mp, "seattle_asian_art_museum_facade-col": mf}, path)
    tris = int(len(mp.faces) + len(mf.faces))
    meas = {"ground_plane": G.plane, "scale": s, "lidar_top_m": round(top, 2), "parapet_m": parapet,
            "entry_landing_model_m": round(z_land, 2), "ground_front_back_m": sides,
            "entry_top_m": centre_top, "entry_roof_m": centre_roof, "shoulder_m": shoulder,
            "zone_roofs_m": info_z, "gallery_skylights_eave_ridge_err_m": hips, "court_skylight_eave_ridge_err_m": gable}
    return foot, meas, camels, tris


class Ground:
    """Engine ground (y) from the 1 m bare earth, bilinear."""

    def __init__(self, P, k):
        self.P, self.k = P, k
        self.dem = np.where(P.dem == NODATA, np.nan, P.dem)

    def z(self, e, n):
        return self.P.sample(np.nan_to_num(self.dem, nan=float(np.nanmedian(self.dem))), e, n)

    def y(self, e, n):
        return engine_y(self.z(e, n), self.k)


# ------------------------------------------------------------- implicit solids ----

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


def camel_sdf(P):
    """Kneeling Bactrian camel: x forward (head), y up from the plinth, z to its left; metres."""
    d = _ell(P, (0.0, 0.55, 0.0), (0.85, 0.40, 0.37))                          # body
    for part, k in ((_ell(P, (0.32, 0.92, 0.0), (0.26, 0.32, 0.2)), 0.12),     # front hump
                    (_ell(P, (-0.3, 0.9, 0.0), (0.27, 0.32, 0.21)), 0.12),     # rear hump
                    (_ell(P, (0.62, 0.45, 0.0), (0.3, 0.36, 0.3)), 0.15),      # chest
                    (_ell(P, (-0.62, 0.36, 0.0), (0.4, 0.3, 0.36)), 0.12),     # haunches
                    (_cap(P, (0.72, 0.62, 0.0), (0.98, 1.0, 0.0), 0.2, 0.14), 0.12),   # neck, up
                    (_cap(P, (0.98, 1.0, 0.0), (1.02, 1.18, 0.0), 0.14, 0.13), 0.06),
                    (_ell(P, (1.12, 1.2, 0.0), (0.26, 0.14, 0.12)), 0.08),     # head
                    (_ell(P, (1.3, 1.15, 0.0), (0.1, 0.09, 0.09)), 0.05),      # muzzle
                    (_cap(P, (0.35, 0.1, 0.22), (0.95, 0.1, 0.18), 0.11, 0.1), 0.08),    # folded forelegs
                    (_cap(P, (0.35, 0.1, -0.22), (0.95, 0.1, -0.18), 0.11, 0.1), 0.08),
                    (_cap(P, (-0.3, 0.12, 0.34), (-0.9, 0.12, 0.3), 0.12, 0.1), 0.08),   # folded hind legs
                    (_cap(P, (-0.3, 0.12, -0.34), (-0.9, 0.12, -0.3), 0.12, 0.1), 0.08)):
        d = _smin(d, part, k)
    for sz in (-1, 1):                                                          # ears
        d = _smin(d, _cap(P, (1.0, 1.3, 0.07 * sz), (0.95, 1.38, 0.1 * sz), 0.04, 0.03), 0.03)
    return np.maximum(d, -P[..., 1])                                           # flat on the plinth


_CAMEL = None


def camel_mesh():
    global _CAMEL
    if _CAMEL is None:
        _CAMEL = polygonise(camel_sdf, (-1.35, -0.05, -0.55), (1.5, 1.45, 0.55), 0.035, 1400)
    return _CAMEL


# --------------------------------------------------------------- Black Sun ----

BS_W, BS_T, BS_H = 110 * INCH, 37 * INCH, 108 * INCH     # 2.794 x 0.940 x 2.743 m
BS_HOLE = (0.19, 0.05, 0.37, 0.41)                        # hole centre offset (south, up) and semi-axes at mid-depth
GRANITE = (178, 176, 168)                                 # the platform's grey granite (photograph)
BS_BODY = (34, 34, 38)                                    # polished black gabbro
BS_FACET = (78, 80, 88)                                   # the flat cuts read lighter (they mirror the sky)

# Facets: (face: +1 west / -1 east, polar angle deg in the face from the south (+x) toward up, offset of
# the centre outward from the tube's centre line, radial tilt deg, tangential tilt deg, depth m): each
# plane is cut `depth` into the surface where the line from the tube's centre along its normal leaves it. West face from the
# conservators' drawing (Leavengood et al. 1997, fig. 1b), east face from photographs.
BS_FACETS = [
    (1, 95, 0.0, 30, 0, 0.05), (1, 45, 0.0, 30, 0, 0.05), (1, 0, 0.0, 18, 22, 0.05), (1, -45, 0.0, 30, 0, 0.05),
    (1, -95, 0.0, 32, 0, 0.05), (1, -145, 0.0, 30, 0, 0.05), (1, 165, 0.0, 30, 0, 0.05), (1, 128, 0.0, 18, -22, 0.05),
    (-1, 120, 0.0, 30, 0, 0.06), (-1, 160, 0.0, 18, 22, 0.05), (-1, -140, 0.0, 18, -22, 0.05),
    (-1, -90, 0.0, 32, 0, 0.05), (-1, -40, 0.0, 18, 22, 0.05), (-1, 5, 0.0, 22, -20, 0.06), (-1, 52, 0.0, 30, 0, 0.05),
]


def black_sun_sdf(P, facets=True):
    """Ring frame: x along the ring toward the south (SSE), y up from its bottom facet, z along the hole
    toward the Space Needle (west face at +z). Metres. An implicit solid, negative inside."""
    x, y, z = P[..., 0], P[..., 1], P[..., 2]
    yc = BS_H / 2 - 0.03
    ax, ay = BS_W / 2, BS_H / 2 + 0.03
    th = np.arctan2(y - yc, x)
    lobes = 1.0 + 0.006 * np.cos(9 * th + 0.4) + 0.006 * np.cos(4 * th - 1.0)
    qo = np.hypot(x / ax, (y - yc) / ay) / lobes
    hx, hy, rx, ry = BS_HOLE
    qi = np.hypot((x - hx) / rx, (y - yc - hy) / ry)
    d_out = (1.0 - qo) * 1.385
    d_in = (qi - 1.0) * 0.41
    w = np.maximum(d_in + d_out, 1e-6)
    t = np.clip(d_in / w, 0.0, 1.0)
    m = 2.4                                                              # a full, slightly squared section
    prof = (np.maximum(1.0 - np.abs(2 * t - 1) ** m, 0.0)) ** (1 / m)
    crease = 1.0 + 0.06 * np.cos(9 * th + 2.1) * np.clip(1 - 1.3 * t, 0, 1)  # pinched folds toward the hole
    half = BS_T / 2 * prof * crease
    f = np.maximum.reduce([np.abs(z) - half, -d_in * 0.6, -d_out * 0.6])
    f = np.maximum(f, -y)                                                  # flat bottom facet
    if facets:
        for face, phi, rho, alpha, beta, depth in BS_FACETS:
            n, q = facet_plane(face, phi, rho, alpha, beta, depth)
            f = np.maximum(f, (P - q) @ n)
    return f


def facet_plane(face, phi, rho, alpha, beta, depth):
    """Unit normal and a point of a facet plane in the ring frame."""
    yc = BS_H / 2 - 0.03
    ph, al, be = math.radians(phi), math.radians(alpha), math.radians(beta)
    r_hat = np.array([math.cos(ph), math.sin(ph), 0.0])
    t_hat = np.array([-math.sin(ph), math.cos(ph), 0.0])
    z_hat = np.array([0.0, 0.0, float(face)])
    n = math.cos(al) * math.cos(be) * z_hat + math.sin(al) * r_hat + math.sin(be) * t_hat
    n /= np.linalg.norm(n)
    s_ = np.linspace(0.0, 1.6, 801)                       # the tube's centre line in this direction
    ins = s_[black_sun_sdf(np.array([0.0, yc, 0.0]) + s_[:, None] * r_hat, facets=False) < 0]
    c = np.array([0.0, yc, 0.0]) + ((ins.min() + ins.max()) / 2 + rho) * r_hat
    # the surface where the facet's normal line leaves the uncut solid: march along n from inside
    s_ = np.linspace(-0.2, 1.2, 1401)
    pts = c[None, :] + s_[:, None] * n[None, :]
    f = black_sun_sdf(pts, facets=False)
    inside = np.nonzero(f < 0)[0]
    surf = c + s_[inside.max()] * n if len(inside) else c
    return n, surf - depth * n


def black_sun_site(k):
    """Ring centre (e, n) from the 2021 DSM: cells over 2 m above the bare earth within 4 m of the OSM
    node; the platform and the concourse heights round it."""
    pt = gpd.read_file(WORK / "osm.gpkg", layer="points", columns=["osm_id"],
                       where=f"osm_id = '{BLACK_SUN_NODE}'").to_crs(CRS).geometry.iloc[0]
    with rasterio.open(OUT / "dsm_1m.tif") as dsm, rasterio.open(OUT / "dem_1m.tif") as dem:
        win = from_bounds(pt.x - 15, pt.y - 15, pt.x + 15, pt.y + 15, dsm.transform).round_offsets().round_lengths()
        S = dsm.read(1, window=win).astype(float)
        D = dem.read(1, window=win).astype(float)
        tr = dsm.window_transform(win)
    JJ, II = np.meshgrid(np.arange(S.shape[1]), np.arange(S.shape[0]))
    E, N = tr.c + JJ + 0.5, tr.f - II - 0.5
    near = np.hypot(E - pt.x, N - pt.y) < 4.0
    m = near & (S - D > 2.0)
    w = S[m] - D[m]
    ce, cn = float((E[m] * w).sum() / w.sum()), float((N[m] * w).sum() / w.sum())
    top = float(S[m].max())
    return pt, (ce, cn), top, (E, N, S, D)


def build_black_sun(k, run_line):
    pt, (ce, cn), top, (E, N, S, D) = black_sun_site(k)
    t = Transformer.from_crs("EPSG:4326", CRS, always_xy=True)
    ne, nn = t.transform(*NEEDLE_LON_LAT)
    bearing = math.degrees(math.atan2(ne - ce, nn - cn)) % 360
    zdir = np.array([math.sin(math.radians(bearing)), math.cos(math.radians(bearing))])     # toward the Needle
    xdir = np.array([zdir[1], -zdir[0]])                     # 90 deg clockwise of the Needle: SSE (south side)
    if xdir[1] > 0:
        xdir = -xdir
    # platform: grey granite, its long side along the ring (NNW 8 m, SSE 4 m: the DSM's raised paving)
    plat_local = [(-8.0, -2.0), (4.0, -2.0), (4.0, 2.0), (-8.0, 2.0)]
    plat = orient(Polygon([(ce + a * xdir[0] + c * zdir[0], cn + a * xdir[1] + c * zdir[1]) for a, c in plat_local]), 1.0)
    shapely.prepare(plat)
    inside = shapely.contains_xy(plat, E, N) & (np.hypot(E - ce, N - cn) > 2.2)
    plat_top = float(np.median(S[inside]))
    ring_zone = shapely.contains_xy(plat.buffer(4.0), E, N) & ~shapely.contains_xy(plat.buffer(1.0), E, N)
    east = ring_zone & (((E - ce) * zdir[0] + (N - cn) * zdir[1]) < -3.0)
    concourse = float(np.median(D[east]))
    ground_in = float(np.min(D[shapely.contains_xy(plat, E, N)]))
    y0 = engine_y(concourse, k)                              # the concourse in the engine
    y_plat = y0 + (plat_top - concourse)                     # true height above it (structure scale 1)
    kit = Kit()
    kit.add_parts(prism(plat, engine_y(ground_in, k) - 0.6, y_plat, GRANITE, roof=SNOW, to3=godot_xyz))
    V, F = polygonise(black_sun_sdf, (-1.55, -0.05, -0.6), (1.55, BS_H + 0.1, 0.6), 0.02, 10000)
    # colour: facets lighter, snow on what faces up near the top and inside the hole's bottom
    C = V[F].mean(1)
    nrm = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    nrm /= np.linalg.norm(nrm, axis=1, keepdims=True) + 1e-12
    col = np.tile(np.array(BS_BODY, float), (len(F), 1))
    for face, phi, rho, alpha, beta, depth in BS_FACETS:
        n_, q_ = facet_plane(face, phi, rho, alpha, beta, depth)
        on = (np.abs((C - q_) @ n_) < 0.012) & (nrm @ n_ > 0.97)
        col[on] = BS_FACET
    col[nrm[:, 1] > 0.8] = SNOW
    # ring frame -> world
    Ew = ce + V[:, 0] * xdir[0] + V[:, 2] * zdir[0]
    Nw = cn + V[:, 0] * xdir[1] + V[:, 2] * zdir[1]
    Vw = godot_xyz(Ew, Nw, y_plat + V[:, 1])
    Fw = F.copy()
    if signed_volume(Vw, Fw) < 0:
        Fw = Fw[:, ::-1]
    kit.faces(Vw, Fw, col)
    mesh = kit.mesh()
    path = ASSETS / "black_sun.glb"
    export_glb({"black_sun-col": mesh}, path)
    info = {
        "glb": "res://assets/black_sun.glb",
        "lidar_check": False,
        "why_not_in_lidar": "A 2.8 m ring on a 1 m lidar grid: its returns show only a 3x5-cell blob (the DSM tops "
                            f"out at {top:.1f} m), so it is sculpted to its published size and photographs.",
        "position_utm": [round(ce, 2), round(cn, 2)],
        "osm_node_utm": [round(pt.x, 2), round(pt.y, 2)],
        "hole_bearing_deg": round(bearing, 1),
        "space_needle_utm": [round(ne, 1), round(nn, 1)],
        "dimensions_m": {"width": round(BS_W, 3), "thickness": round(BS_T, 3), "height": round(BS_H, 3),
                         "hole_at_mid_depth": [round(2 * BS_HOLE[2], 2), round(2 * BS_HOLE[3], 2)],
                         "hole_offset_south_up": [BS_HOLE[0], BS_HOLE[1]],
                         "platform": {"along_ring_m": 12.0, "across_m": 4.0, "top_true_m": round(plat_top, 2),
                                      "concourse_true_m": round(concourse, 2), "height_m": round(plat_top - concourse, 2)}},
        "dsm_top_m": round(top, 2), "ring_top_true_m": round(plat_top + BS_H, 2),
        "engine_y": {"concourse": round(y0, 3), "platform_top": round(y_plat, 3), "ring_top": round(y_plat + BS_H, 3)},
        "facets": len(BS_FACETS),
        "colours": {"granite_ring": BS_BODY, "facets": BS_FACET, "platform": GRANITE},
        "triangles": int(len(mesh.faces)),
        "run_clearance_m": round(float(run_line.distance(plat)), 1) if run_line is not None else None,
        "tree_drop": [[[round(x, 2), round(y, 2)] for x, y in plat.buffer(0.5).exterior.coords]],
        "sources": SOURCES["black_sun"],
    }
    return info


# ----------------------------------------------------------------- sources ----

SOURCES = {
    "seattle_asian_art_museum": [
        "OSM way 36839785 (building, tourism=museum, Seattle Asian Art Museum): footprint, entrance node 495929058",
        "King County 2021 lidar (USGS 3DEP WA_KingCo_1_2021, public domain): data/out/dsm_1m.tif roof heights of every "
        "zone (zone_roofs_m), the hipped gallery skylights and the garden court's gable skylight fitted to it; "
        "data/out/dem_1m.tif terrace and ground",
        "NRHP registration form 'Seattle Art Museum' (NRIS 16000474, Susan D. Boyle, BOLA Architecture + Planning, "
        "2016; public domain): https://npgallery.nps.gov/GetAsset/2bbdd6ec-634c-4a16-8be4-61244af4bf40 - 236 ft wide, "
        "typically 80 ft deep; single storey on the west with basement and sub-basement exposed to the east; light, "
        "warm-coloured Wilkeson sandstone in alternating 10 in and 30 in courses on the west front and the first "
        "26 ft bay of each end, parge-coated concrete elsewhere; entry centred in a taller section rising 10 ft above "
        "the wings, three deep recesses in a convex mass between blocky pilasters and angled piers that pierce the "
        "cornice band, aluminium-framed doors and transoms behind a filigree of aluminium screening ('lacy diamond "
        "shapes'); concave fluted sections near the ends round semicircular 22 ft fountain basins; hipped skylights "
        "over the north and south galleries and a low gable double skylight over the garden court (38 ft); 1947 "
        "office addition, 1954 north gallery, 1955 gallery and meeting room block on the south-east; two cast stone "
        "replicas of Ming Bactrian camels on the entry landing; the 1932 Bebb & Gould drawings (elevations, roof "
        "plan, entrance detail) and LMN's 2016 plan of additions by year",
        "PCAD building 3303 (https://pcad.lib.washington.edu/building/3303): Wilkeson sandstone front, light grey-buff; "
        "concrete stucco back and sides; aluminium grilles, doors and sash; Samuel Yellin; rams and camels at the "
        "entrance",
        "Dezeen / LMN Architects (2020): 13,905 sq ft glass, steel and concrete addition on the east elevation, a "
        "highly transparent park lobby; Wikipedia 'Seattle Asian Art Museum': three-storey wing of glass and "
        "sandstone; Interior Design (2020): the entry lobby flows through the Fuller Garden Court into the Park Lobby",
        "Photo: 'Asian Art Museum, SAM.jpg', Ɱ, CC BY-SA 4.0, 2019, "
        "https://commons.wikimedia.org/wiki/File:Asian_Art_Museum,_SAM.jpg (front, colours)",
        "Photo: 'SAAM 01.jpg', Joe Mabel, CC BY-SA 3.0, 2007, https://commons.wikimedia.org/wiki/File:SAAM_01.jpg "
        "(entry, screens, camel positions)",
        "Photo: 'SAAM Camel.jpg', Joe Mabel, CC BY-SA 3.0, 2007, https://commons.wikimedia.org/wiki/File:SAAM_Camel.jpg",
        "Photo: 'Fachada Asian Art Museum 01.JPG' and '... 03.JPG', Miguel Hermoso Cuesta, CC BY-SA 4.0, 2014, "
        "https://commons.wikimedia.org/wiki/File:Fachada_Asian_Art_Museum_03.JPG (courses, fluted section, fountain)",
        "Photo: 'Seattle Asian Art Museum, Volunteer Park (2014).JPG', Another Believer, CC BY-SA 3.0, "
        "https://commons.wikimedia.org/wiki/File:Seattle_Asian_Art_Museum,_Volunteer_Park_(2014).JPG",
        "NAIP 0.6 m aerial (USGS ImageServer USGSNAIPImagery): glazed skylight strips over the galleries and court",
        "Estimates: the shoulder step (halfway between wing and entry tops), bay widths 2.6/3.9/2.6 m with 1 m piers "
        "and 1.2 m recesses, the screens' diamond pitch, the fluted sections' 5.4 m chord, the camels' size (2.5 m on "
        "0.4 m plinths) and their places 4.5 m before the facade 8 m each side of the axis, the 2020 addition's "
        "facade (glass lobby north of u 16.6 m, precast gallery, glazed lower level)",
    ],
    "black_sun": [
        "OSM node 772402830 'Black Sun' (Isamu Noguchi, 1968/69, Brazilian black granite, measurements 110x37)",
        "Seattle Office of Arts & Culture collection GCK74.081: 110 x 37 x 108 in (279.4 x 94 x 274.3 cm), a ring "
        "nine feet in diameter, framing downtown, Puget Sound and the Olympics (via search: "
        "https://seattlearts.emuseum.com/objects/2371/arts)",
        "P. Leavengood, J. Twilley, T. Van Halm, 'Isamu Noguchi's Black Sun: investigation of a cracking phenomenon', "
        "AIC Objects Specialty Group Postprints 5 (1997) 2-19: one 30-ton block of black gabbro from the Tijuca "
        "formation, carved at Mure, Japan; a polished torus 9 ft across, 12 tons; installed 1969 on the viewing "
        "plaza before the museum; cracks on the west face; fig. 1a (photograph) and fig. 1b (drawing of the west "
        "face: facets, the off-centre hole): https://resources.culturalheritage.org/osg-postprints/v05/leavengood/",
        "Wikipedia 'Black Sun (sculpture)': 9 ft, 1969, on the eastern edge of the reservoir across from the museum; "
        "views of the Space Needle, the Olympics and Elliott Bay",
        "Seattle Office of Arts & Culture ArtBeat, 2011 ('Volunteer Park's Black Sun restored'): the 'donut' frames "
        "the Space Needle",
        "Photo (east face, the Needle through the hole, the platform): Art@Site, 'Isamu Noguchi Black Sun', "
        "https://artatsite.com/NoordAmerika/details/Noguchi-Isamu-Black-Sun-Volunteer-Park-Seattle-ArtAtSite.html "
        "(copyright Art@Site; used only as a reference)",
        "King County 2021 lidar: the ring's DSM blob (position), the raised paving round it (platform top) and the "
        "concourse east of it; the hole's bearing is the line to the Space Needle (config.NEEDLE_LON_LAT)",
        "Estimates: hole 0.78 x 0.86 m at mid-depth, 0.19 m south and 0.05 m above the centre (fig. 1a/1b and "
        "the Art@Site photo); facet places, tilts and depths drawn from the photographs; platform 12 x 4 m",
    ],
}


# ------------------------------------------------------------------- entry ----

def run_line():
    runs = json.loads((OUT / "run_lines.json").read_text())
    return LineString(runs[RUN]["en"]) if RUN in runs else None


def build(b, k, tower_scale):
    """Seattle Asian Art Museum and Black Sun glbs; returns (drop, info, paths)."""
    drop, _ = saam_row(b)
    line = run_line()
    foot, meas, camels, tris = build_saam(b, k, tower_scale)
    saam = {
        "glb": "res://assets/seattle_asian_art_museum.glb",
        "lidar_check": True,
        "scale": round(float(meas["scale"]), 4),
        "ground_plane": [round(float(x), 4) for x in meas["ground_plane"]],
        "osm_way": SAAM_WAY,
        "footprint_m2": round(float(foot.area), 1),
        "frame": {"origin_utm": list(FRAME_O), "u_bearing_deg": FRAME_BEARING, "entry_axis_u": U_C},
        "heights_true_m": {k_: v for k_, v in meas.items() if k_ not in ("ground_plane", "scale")},
        "camels_utm": camels,
        "colours": {"sandstone": SANDSTONE, "sandstone_course": SANDSTONE_BAND, "stucco": STUCCO,
                    "aluminium_screens": ALUMINIUM, "skylight_glass": SKY_GLASS, "camels": CAST_STONE},
        "triangles": tris,
        "run_clearance_m": round(float(line.distance(foot)), 1) if line is not None else None,
        "tree_drop": [[[round(x, 2), round(y, 2)] for x, y in foot.buffer(0.5).exterior.coords]],
        "sources": SOURCES["seattle_asian_art_museum"],
    }
    bs = build_black_sun(k, line)
    info = {"seattle_asian_art_museum": saam, "black_sun": bs}
    return drop, info, [saam["glb"], bs["glb"]]
