"""Seattle Center: MoPOP (Frank Gehry, 2000), the Pacific Science Center (Minoru Yamasaki, 1962) and the
International Fountain (1962, rebuilt 1995).

Each model is shaped by its own lidar window (data/out/dsm_1m.tif, King County 2021, 3x3 median)
and maps true heights as Godot y = E(G(e, n)) + s (z - G(e, n)) on its own ground plane
(lidarkit.mapping), so 64_verify_models.ray_check can undo it.

MoPOP  One height surface over the building as the lidar sees it (the 1 m surface, lightly
    smoothed so the sheet-metal masses read as continuous curves, then decimated by quadric error
    in true metres), walls from below ground to the surface's edge. Every face takes the colour of
    the mass it lies on: gold, silver, deep red, blue and the "purple haze" drum, laid out from the
    NAIP aerial and photographs (MASSES), and snow where it is flatter than lidarkit.SNOW_SLOPE.
    The Monorail's two guideways (OSM tunnel=building_passage) run through an open passage under
    the blue mass (11.2 m wide, soffit at SOFFIT_M): no building below the soffit there, so the
    beams and trains have a clear way through; where the lidar sees the ground beside the beams
    (the south-east portal) the passage is open to the sky. The steel ribs over the red and gold
    masses are raised strips riding the surface's upper envelope.
Pacific Science Center  Three models.
    pacific_science_center  the white precast-concrete pavilions round the courtyard (OSM way
        394955903 and the three 1-storey Denny Way wings touching it, widened to the lidar roofs
        where the OSM outline stops short of them): terraces at the lidar's roof levels (traced in
        a raster aligned with the buildings, so every outline is orthogonal), flat snowy roofs, the
        shallow dome on its lidar profile, and white walls with Yamasaki's pointed-arch tracery
        (a blind lancet field between ribs every ~3 m, an open pointed arcade at the foot of the
        courtyard walls, rib ends standing over the tall pavilions' parapets).
    pacific_science_center_courtyard  the two reflecting pools at their lidar levels, the low
        walks in the south pool and the raised walkways (thin slabs on posts, railed), the five
        fountain bowls and the shelter (OSM way 231764935), on the courtyard's own flat ground
        plane at its bare earth (44.56 m) with no stretch.
    pacific_science_center_arches  the five 100 ft "space gothic" arch towers: corner posts, a
        pointed (two-centred) arch on each face, cross ribs and a ribbed vault rising to the apex,
        the lantern on its cables; the walkway deck under each tower at the courtyard's mapping.
        Positions, plan, springing, crown and apex heights are fitted to the full-density 2021
        returns (ARCH); the towers stretch like any 31 m structure (config.structure_scale). The
        ribs are thinner than the 1 m lidar cells, which read each tower's top as a solid diamond,
        so this glb is not ray-checked (lidar_check False, with the plan coverage measured).
International Fountain  Two models round the bowl the 2021 lidar already gives the terrain (a flat floor
    at 32.9 m, slopes up to the plaza 2.2 m higher at the north and 4.4 m at the south; at k = 3 a
    pit 7-13 m deep, left under snow like the plazas round it: no ground paint).
    international_fountain  the 1995 stainless-steel dome (replacing OSM way 394955907's building row):
        a spherical cap on a short skirt fitted to the full-density returns (DOME), snow on its flat
        top, the 77 fleur-de-lis nozzles in three rings and the four super shooters, on the bowl
        floor's flat ground at true size.
    international_fountain_rim  the granite seat wall round the bowl: its cap 0.45 m over the plaza
        outside, a dark band under it, open at the north where the bowl meets the plaza at grade (RIM),
        on the plaza's tilted plane (the bare earth just outside it, rms 3 cm).
"""
import math

import numpy as np
import shapely
from scipy import ndimage
from shapely.geometry import LineString, MultiPolygon, Point, Polygon, box
from shapely.geometry.polygon import orient
from shapely.ops import unary_union

from config import ORIGIN_E, ORIGIN_N, ROOT, engine_y, run_lines, structure_scale
from lidarkit import SNOW, SNOW_SLOPE, Patch, cells_over, fill_nearest, mapping
from meshkit import beam, export_glb, gx, gz, lathe, merge, polys, triangulate

ASSETS = ROOT / "game" / "assets"
MOPOP_WAY = "161587742"
PSC_WAY = "394955903"
PSC_SHELTER_WAY = "231764935"      # the small white box in the courtyard's south-east corner
PSC_DENNY_WAYS = ("394955909", "394955910", "394955911")   # 1-storey PSC wings on Denny Way, touching 394955903

# ------------------------------------------------------------------ helpers ----


def unshared(V, F, C):
    """(V, F, per-face colours) -> part with 3 vertices per face (flat shading, per-face colour)."""
    V3 = V[F].reshape(-1, 3)
    return V3, np.arange(len(V3)).reshape(-1, 3), np.repeat(np.asarray(C, float), 3, axis=0)


def face_up(V, F, up=True):
    """Flip faces so their Godot normal points up (or down)."""
    n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    flip = n[:, 1] < 0 if up else n[:, 1] > 0
    F = F.copy()
    F[flip] = F[flip][:, ::-1]
    return F


def quad_part(q, rgb, out=None):
    """Quads (m, 4, 3) Godot -> part; with `out` (m, 3) the faces are turned to face it.
    rgb: one colour or one per quad."""
    m = len(q)
    idx = np.arange(m)[:, None] * 4
    F = np.vstack([np.hstack([idx, idx + 1, idx + 2]), np.hstack([idx, idx + 2, idx + 3])])
    V = q.reshape(-1, 3)
    if out is not None:
        n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
        o = np.vstack([out, out])
        flip = np.einsum("ij,ij->i", n, o) < 0
        F[flip] = F[flip][:, ::-1]
    C = np.asarray(rgb, float)
    if C.ndim == 1:
        C = np.tile(C, (m, 1))
    return V, F, np.repeat(C, 4, axis=0)


def tube(points, w, d, rgb, caps=True, up=None):
    """Square-section member along a polyline (Godot coordinates): w wide, d deep. `up` (3,) fixes
    the depth direction (default: horizontal across for slanted members). Faces point outward."""
    P = np.asarray(points, float)
    n = len(P)
    T = np.gradient(P, axis=0)
    T /= np.linalg.norm(T, axis=1, keepdims=True)
    rings = []
    for i in range(n):
        t = T[i]
        ref = np.asarray(up, float) if up is not None else (np.array([0, 1.0, 0]) if abs(t[1]) < 0.9 else np.array([1.0, 0, 0]))
        a = np.cross(t, ref)
        a /= np.linalg.norm(a)
        bb = np.cross(a, t)
        rings.append([P[i] + a * w / 2 + bb * d / 2, P[i] - a * w / 2 + bb * d / 2,
                      P[i] - a * w / 2 - bb * d / 2, P[i] + a * w / 2 - bb * d / 2])
    V = np.array(rings).reshape(-1, 3)
    F = []
    for i in range(n - 1):
        for j in range(4):
            a0, a1 = i * 4 + j, i * 4 + (j + 1) % 4
            F += [[a0, a1, a1 + 4], [a0, a1 + 4, a0 + 4]]
    if caps:
        F += [[0, 2, 1], [0, 3, 2]]
        e = (n - 1) * 4
        F += [[e, e + 1, e + 2], [e, e + 2, e + 3]]
    F = np.array(F)
    # orient outward: compare with the direction from the member's local axis point
    cen = np.repeat(P, 4, axis=0)
    fc = V[F].mean(1)
    axis_pt = cen[F[:, 0]]
    nrm = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    out = fc - axis_pt
    if caps:
        out[-4:-2] = -T[0]
        out[-2:] = T[-1]
    flip = np.einsum("ij,ij->i", nrm, out) < 0
    F[flip] = F[flip][:, ::-1]
    return V, F, np.tile(np.asarray(rgb, float), (len(V), 1))


def orient_out(V, F, centre):
    """Faces of a closed star-shaped solid turned away from `centre` (Godot coordinates)."""
    n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    F = F.copy()
    flip = np.einsum("ij,ij->i", n, V[F].mean(1) - centre) < 0
    F[flip] = F[flip][:, ::-1]
    return F


def tree_rings(geom, pad=1.0):
    return [[[round(x, 2), round(v, 2)] for x, v in np.asarray(p.exterior.coords)] for p in polys(geom.buffer(pad))]


def rows_of(b, *ways):
    return b.osm_way_id.isin(ways).to_numpy()


def decimate(V, F, target, boundary_weight=1e4):
    """Quadric-error decimation (open3d) of a shared-vertex mesh in true metres; boundary kept."""
    import open3d as o3d
    c = V.mean(0)
    m = o3d.geometry.TriangleMesh(o3d.utility.Vector3dVector(V - c), o3d.utility.Vector3iVector(F))
    m = m.simplify_quadric_decimation(int(target), boundary_weight=boundary_weight)
    m.remove_unreferenced_vertices()
    m.remove_degenerate_triangles()
    return np.asarray(m.vertices) + c, np.asarray(m.triangles).astype(np.int64)


def share(T, z):
    """cells_over triangles T (m, 3, 2) with heights z (m, 3) -> shared-vertex (V (n, 3) e/n/z, F),
    faces counter-clockwise seen from above."""
    P3 = np.concatenate([T, z[..., None]], -1).reshape(-1, 3)
    key = np.round(P3[:, :2] * 1000).astype(np.int64)
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    V = P3[first]
    F = inv.reshape(-1, 3)
    n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    F[n[:, 2] < 0] = F[n[:, 2] < 0][:, ::-1]
    return V, F


def boundary_edges(F):
    """Directed boundary edges (a, b) of a mesh whose faces are consistently wound."""
    E = np.vstack([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]])
    key = np.sort(E, axis=1)
    _, inv, cnt = np.unique(key, axis=0, return_inverse=True, return_counts=True)
    return E[cnt[inv.ravel()] == 1]


def label_raster(P, shapes_):
    """Index (into shapes_) of the nearest polygon for every cell of P's grid (0.5 m offset centres)."""
    lab = np.full(P.shape, -1, int)
    from rasterio.features import rasterize
    for i, g in enumerate(shapes_):
        lab[rasterize([(g, 1)], out_shape=P.shape, transform=P.tr, dtype="uint8") > 0] = i
    return fill_nearest(lab, lab >= 0)


def sample_label(P, lab, e, n):
    i, j = P.ij(np.asarray(e, float), np.asarray(n, float))
    i = np.clip(np.round(i).astype(int), 0, P.shape[0] - 1)
    j = np.clip(np.round(j).astype(int), 0, P.shape[1] - 1)
    return lab[i, j]


def true_slope(V3):
    """Slope (deg) of triangles (m, 3, 3) given in e/n/z metres."""
    n = np.cross(V3[:, 1] - V3[:, 0], V3[:, 2] - V3[:, 0])
    return np.degrees(np.arctan2(np.hypot(n[:, 0], n[:, 1]), np.abs(n[:, 2])))


def to_godot(V, y):
    """(m, 3) e/n/z -> Godot (m, 3) with the model's height mapping y(e, n, z)."""
    return np.column_stack([gx(V[:, 0]), y(V[:, 0], V[:, 1], V[:, 2]), gz(V[:, 1])])


# ------------------------------------------------------------------- MoPOP ----
# Masses (UTM 10N e/n) traced on the NAIP 0.6 m aerial and the USGS 2002 orthophoto (EMP_needle.jpg),
# checked against photographs (SOURCES). Each face takes the colour of the nearest mass. Colours are
# the masses' sRGB albedo as photographed in daylight (the metal mirrors the sky, so the aerials read
# them lighter): stainless steel "silver", deep red, light "blue", gold, and the drum's iridescent
# "purple haze" (red-violet to bronze).
MASSES = {
    "silver_nw": ((196, 200, 206), [(548943, 5274458), (548943, 5274472), (548950, 5274479), (548962, 5274479.5),
                                    (548970, 5274474), (548972.5, 5274464), (548969, 5274457.5), (548950, 5274457)]),
    "silver_ne": ((176, 186, 198), [(548969, 5274465), (548974, 5274480), (548984, 5274490), (548997, 5274492.5),
                                    (549006, 5274486), (549008, 5274478), (549003, 5274477), (548995, 5274470),
                                    (548985, 5274461), (548975, 5274456)]),
    "red": ((166, 34, 44), [(548969, 5274426), (548969.5, 5274447), (548975, 5274455), (548985, 5274461),
                            (548995, 5274470), (549003, 5274477), (549007, 5274472), (549006, 5274455),
                            (548998, 5274444), (548988, 5274433), (548978, 5274428), (548971, 5274424.5)]),
    "purple": ((112, 46, 92), [(548943, 5274425), (548942.5, 5274450), (548946, 5274456), (548968, 5274456),
                               (548970, 5274450), (548969.5, 5274426), (548966, 5274422.5), (548946, 5274422.5)]),
    "blue": ((134, 184, 224), [(548941, 5274388), (548941, 5274418), (548947, 5274422), (548964, 5274421),
                               (548975, 5274410), (548986, 5274396), (548988, 5274388), (548975, 5274383.5),
                               (548950, 5274383.5)]),
    "gold": ((182, 142, 76), [(548966, 5274421), (548971, 5274424.5), (548978, 5274428), (548988, 5274433),
                              (548998, 5274444), (549006, 5274455), (549008, 5274440), (549006, 5274415),
                              (549000, 5274398), (548993, 5274389), (548988, 5274388), (548986, 5274396),
                              (548975, 5274410)]),
}
PURPLE_ROOF = (92, 64, 84)          # the drum's flat roof (NAIP), under snow in the model
# The painted steel ribs draped over the gold and red masses (green and blue in the aerials and the
# Space Needle photographs); centrelines estimated from the NAIP aerial.
RIBS = [((66, 150, 100), [(548971, 5274436), (548974, 5274422), (548978, 5274407)]),
        ((62, 112, 178), [(548979, 5274440), (548983, 5274426), (548988, 5274411)]),
        ((66, 150, 100), [(548988, 5274446), (548993, 5274432), (548998, 5274417)]),
        ((62, 112, 178), [(548982, 5274457), (548991, 5274462), (549000, 5274468)])]
PASSAGE_WAYS = ("505897789", "916411048")   # OSM Monorail guideways, tunnel=building_passage
PASSAGE_HALF = 3.6       # clear half width round each guideway: half a 3 m train + 2.1 m
SOFFIT_M = 49.5          # passage ceiling, m NAVD88: beam tops 43.0-43.7 m in the lidar, trains about 3.4 m tall
PASSAGE_GLASS = (44, 50, 60)
PASSAGE_WALL = (76, 34, 66)          # the dark purple walls under the blue soffit (photo)
GROUND_STRIP = 3.5                   # m above ground: glass entrance walls under the passage


def monorail_passage():
    """The Monorail's clear passage through MoPOP: both guideways (OSM building_passage ways,
    extended 10 m beyond each end), buffered to PASSAGE_HALF, as one polygon."""
    import geopandas as gpd
    from config import CRS, WORK
    lines = gpd.read_file(WORK / "osm.gpkg", layer="lines", columns=["osm_id"]).to_crs(CRS)
    out = []
    for way in PASSAGE_WAYS:
        c = np.asarray(lines[lines.osm_id == way].geometry.iloc[0].coords)
        d0, d1 = c[0] - c[1], c[-1] - c[-2]
        c = np.vstack([c[0] + d0 / np.linalg.norm(d0) * 10, c, c[-1] + d1 / np.linalg.norm(d1) * 10])
        out.append(LineString(c).buffer(PASSAGE_HALF, cap_style="flat"))
    return unary_union(out).buffer(0.5).buffer(-0.5), [LineString(np.asarray(lines[lines.osm_id == w].geometry.iloc[0].coords))
                                                     for w in PASSAGE_WAYS]


def mopop(b, k, tower_scale, target_faces=6500):
    rows = rows_of(b, MOPOP_WAY)
    osm = unary_union(list(b.geometry[rows]))
    P = Patch(osm.buffer(15).bounds)
    # The building as the lidar sees it: cells over 3 m above the bare earth, within 1 m of the OSM outline.
    m = P.mask(osm.buffer(1.0)) & (P.dsm - P.dem > 3.0)
    m = ndimage.binary_opening(m, iterations=1)
    lab, n = ndimage.label(m)
    sizes = ndimage.sum(m, lab, range(1, n + 1))
    m = ndimage.binary_fill_holes(lab == 1 + int(np.argmax(sizes)))
    area = unary_union(P.polygons(m, simplify=0.5)).buffer(1.5).buffer(-1.5).simplify(0.4)
    area = area.intersection(osm.buffer(1.0))
    strip, guideways = monorail_passage()
    Z = ndimage.gaussian_filter(fill_nearest(P.dsm, P.mask(area)), 0.6)
    # In the passage the building only spans it where the lidar roof is well above the soffit; elsewhere
    # (the south-east portal, where the lidar sees the ground beside the beams) the passage is open.
    low = P.mask(strip) & (Z < SOFFIT_M + 2.0)
    open_ = unary_union(P.polygons(ndimage.binary_dilation(low, iterations=1), simplify=0.5)).intersection(strip) \
        if low.any() else Polygon()
    area = area.difference(open_).buffer(0)
    area = max(polys(area), key=lambda p: p.area) if isinstance(area, MultiPolygon) else area
    bridge = area.intersection(strip).buffer(0)
    G, s, y, ybot, top = mapping(P, area, k, tower_scale)

    # Surface: the 1 m grid over the outline, then quadric decimation in true metres.
    T = cells_over(area, 1.0)
    V, F = share(T, P.sample(Z, T[..., 0], T[..., 1]))
    full = len(F)
    V, F = decimate(V, F, target_faces)
    folds = int((np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])[:, 2] <= 0).sum())
    names = list(MASSES)
    rgb = np.array([MASSES[nm][0] for nm in names], float)
    lab = label_raster(P, [Polygon(MASSES[nm][1]) for nm in names])
    c = V[F].mean(1)
    mass = sample_label(P, lab, c[:, 0], c[:, 1])
    slope = true_slope(V[F])
    col = np.where((slope < SNOW_SLOPE)[:, None], np.array(SNOW, float), rgb[mass])
    Vg = to_godot(V, y)
    parts = [unshared(Vg, face_up(Vg, F), col)]

    # Walls round the surface's edge, from below ground (or from the soffit across the passage's portals).
    E = boundary_edges(F)
    a, bb = V[E[:, 0]], V[E[:, 1]]
    mid = (a + bb) / 2
    portal = shapely.contains_xy(strip.buffer(-0.3), mid[:, 0], mid[:, 1])     # edges along its sides stay full walls
    lo_a = np.where(portal, y(a[:, 0], a[:, 1], SOFFIT_M), ybot)
    lo_b = np.where(portal, y(bb[:, 0], bb[:, 1], SOFFIT_M), ybot)
    q = np.stack([np.column_stack([gx(a[:, 0]), lo_a, gz(a[:, 1])]), np.column_stack([gx(bb[:, 0]), lo_b, gz(bb[:, 1])]),
                  to_godot(bb, y), to_godot(a, y)], 1)
    d = bb[:, :2] - a[:, :2]
    out = np.column_stack([d[:, 1], np.zeros(len(d)), d[:, 0]])     # right of a->b (outside), in Godot (x, -n)
    wall_rgb = rgb[sample_label(P, lab, mid[:, 0], mid[:, 1])]
    parts.append(quad_part(q, wall_rgb, out=out))

    # The passage: a soffit over the guideways and walls down its sides; glass at the foot.
    for p in polys(bridge):
        Tb = triangulate(p)
        if len(Tb):
            Vb = np.concatenate([Tb, np.full(Tb.shape[:2] + (1,), SOFFIT_M)], -1).reshape(-1, 3)
            Fb = np.arange(len(Vb)).reshape(-1, 3)
            Vbg = to_godot(Vb, y)
            parts.append((Vbg, face_up(Vbg, Fb, up=False), np.tile(MASSES["blue"][0], (len(Vb), 1)).astype(float)))
    sides = strip.boundary.intersection(area.buffer(-0.05))
    for ln in getattr(sides, "geoms", [sides]):
        if ln.is_empty or ln.length < 0.5:
            continue
        r = np.asarray(shapely.segmentize(ln, 2.0).coords)[:, :2]
        a2, b2 = r[:-1], r[1:]
        mid2 = (a2 + b2) / 2
        d2 = b2 - a2
        perp = np.column_stack([d2[:, 1], -d2[:, 0]]) / np.linalg.norm(d2, axis=1, keepdims=True)
        into = np.where(shapely.contains_xy(strip, mid2[:, 0] + perp[:, 0] * 0.3, mid2[:, 1] + perp[:, 1] * 0.3)[:, None],
                        perp, -perp)
        ga = G(a2[:, 0], a2[:, 1])
        gb = G(b2[:, 0], b2[:, 1])
        for z0, z1, colr in ((None, GROUND_STRIP, PASSAGE_GLASS), (GROUND_STRIP, None, PASSAGE_WALL)):
            ya0 = np.full(len(a2), ybot) if z0 is None else y(a2[:, 0], a2[:, 1], ga + z0)
            yb0 = np.full(len(a2), ybot) if z0 is None else y(b2[:, 0], b2[:, 1], gb + z0)
            ya1 = y(a2[:, 0], a2[:, 1], SOFFIT_M) if z1 is None else y(a2[:, 0], a2[:, 1], ga + z1)
            yb1 = y(b2[:, 0], b2[:, 1], SOFFIT_M) if z1 is None else y(b2[:, 0], b2[:, 1], gb + z1)
            q2 = np.stack([np.column_stack([gx(a2[:, 0]), ya0, gz(a2[:, 1])]), np.column_stack([gx(b2[:, 0]), yb0, gz(b2[:, 1])]),
                           np.column_stack([gx(b2[:, 0]), yb1, gz(b2[:, 1])]), np.column_stack([gx(a2[:, 0]), ya1, gz(a2[:, 1])])], 1)
            parts.append(quad_part(q2, colr, out=np.column_stack([into[:, 0], np.zeros(len(into)), -into[:, 1]])))

    # Ribs: 2 m strips 0.4 m thick riding 0.6 m over the surface (its upper envelope smoothed over
    # 4 m, so they span the creases like the real steel ribbons instead of dipping into them).
    env = ndimage.gaussian_filter(ndimage.maximum_filter(Z, size=5), 1.5)
    for colr, pts in RIBS:
        ln = shapely.segmentize(LineString(pts), 2.5)
        r = np.asarray(ln.coords)
        r = r[shapely.contains_xy(area.buffer(-1.5), r[:, 0], r[:, 1])]
        if len(r) < 2:
            continue
        zt = P.sample(env, r[:, 0], r[:, 1]) + 0.6
        parts.append(tube(np.column_stack([gx(r[:, 0]), y(r[:, 0], r[:, 1], zt), gz(r[:, 1])]), 2.0, 0.4, colr))

    mesh = merge(parts)
    zmax = float(np.percentile(P.dsm[P.mask(area)], 99.9))
    g0 = float(G(*np.asarray(area.centroid.coords[0])))
    spacing = float(np.median([guideways[0].distance(Point(p)) for p in guideways[1].coords]))
    cb = np.asarray((bridge if not bridge.is_empty else strip.intersection(osm)).centroid.coords[0])
    zg = float(P.sample(P.dem, cb[0], cb[1]))
    passage_engine = {"at_en": [round(float(cb[0]), 1), round(float(cb[1]), 1)], "ground_m": round(zg, 2),
                      "ground_y": round(float(engine_y(zg, k)), 2), "soffit_y": round(float(y(cb[0], cb[1], SOFFIT_M)), 2)}
    passage_engine["clear_height_engine_m"] = round(passage_engine["soffit_y"] - passage_engine["ground_y"], 2)
    info = {
        "glb": "res://assets/mopop.glb", "lidar_check": True, "scale": s, "ground_plane": G.plane,
        "osm_way": MOPOP_WAY, "replaced_rows": int(rows.sum()), "faces": int(len(mesh.faces)),
        "measured": {
            "top_m": round(top, 2), "highest_m": round(zmax, 2), "ground_at_centre_m": round(g0, 2),
            "height_m": round(top - g0, 1), "lidar_outline_m2": round(area.area), "osm_outline_m2": round(osm.area),
            "surface_faces_full_1m": int(full), "surface_faces": int(len(F)), "surface_folds": folds,
            "passage_soffit_m": SOFFIT_M, "guideway_spacing_m": round(spacing, 2),
            "passage_width_m": round(spacing + 2 * PASSAGE_HALF, 1),
            "passage_bridge_m2": round(bridge.area), "passage_open_m2": round(open_.area),
            "monorail_beam_top_m": [43.0, 43.7], "passage_engine": passage_engine,
            "snow_slope_deg": SNOW_SLOPE,
            "mass_rgb": {nm: list(MASSES[nm][0]) for nm in names},
            "faces_by_mass": {nm: int((mass == i).sum()) for i, nm in enumerate(names)},
            "snow_faces": int((slope < SNOW_SLOPE).sum()),
        },
        "published": {"floor_area_ft2": 140000, "footprint_ft2": 35000, "opened": 2000,
                      "colours": "gold, silver, deep red, blue and a 'shimmering purple haze'"},
        "sources": SOURCES["mopop"],
        "tree_drop": tree_rings(unary_union([area, strip]), pad=1.0),    # the guideway's passage kept clear too
    }
    export_glb({"mopop-col": mesh}, ASSETS / "mopop.glb")
    return rows, {"mopop": info}, [info["glb"]]


# -------------------------------------------------- Pacific Science Center ----
PSC_WHITE = (236, 236, 230)        # white precast concrete (photos)
PSC_LANCET = (202, 206, 206)       # the fields between the ribs, a little in shade
PSC_ARCADE = (58, 64, 72)          # the open pointed arcade along the courtyard (shadow, glazing behind)
PSC_DOME = (226, 226, 222)
CONCRETE = (206, 204, 196)
WATER = (62, 90, 102)
BOWL = (192, 186, 172)             # exposed-aggregate concrete fountain bowls
SITE_BEARING = 359.5               # the pavilions' long walls (deg from north): length-weighted OSM edges
ROOF_BANDS = [40.0, 49.3, 51.2, 53.3, 57.0, 63.0]   # m NAVD88: Denny Way wings 44-46, roofs 50.2, 52.3, 54.4, 59.8-60.4
BAY = 2.9                          # rib pitch on the walls, m (photos: about 3 m)
PSC_WATER_WAY = "1464047117"       # OSM natural=water (shallow): the south reflecting pool
COURT_BANDS = [43.0, 44.45, 45.8, 47.6, 50.0]   # courtyard lidar bands: pool, low walk / north pool, deck, raised walkway
PSC_FOUNTAINS = ("394955860", "394955862", "394955864", "394955865", "394955866")   # OSM amenity=fountain bowls
DOME_GUESS = (548802.0, 5274248.0)
# The five arch towers, fitted to the full-density 2021 returns (USGS EPT WA_KingCo_1_2021, 70,422 returns
# within 40 m): centres (UTM e/n), square plan turned 44.5 deg, corner posts 8.0 m apart, top of the
# ribs 9.4 m across; heights above the courtyard's bare earth (44.56 m): face-arch springing 23.45,
# face-arch crown 29.05 (two-centred, radius 5.92 m), vault apex 31.25 (75.81 m), lantern 20.2,
# lantern cables 18.4, walkway deck 3.95.
ARCH_CENTRES = [(548715.68, 5274220.03), (548709.57, 5274232.19), (548721.73, 5274238.27),
                (548733.91, 5274244.51), (548727.73, 5274256.61)]
ARCH = dict(bearing=44.5, half=4.0, rib_half=4.7, ground=44.56, spring=23.45, crown=29.05, apex=31.25,
            lantern=20.2, cables=18.4, deck=48.5)


def pointed(w, v0, vs, vt, n=3):
    """Pointed (two-centred) arch outline, w wide, sides from v0 up to the springing vs, crown at vt;
    (u, v) polygon, counter-clockwise."""
    a, h = w / 2, vt - vs
    if h <= 0.05:
        return [(-a, v0), (a, v0), (a, vt), (-a, vt)]
    R = (a * a + h * h) / (2 * a)
    th = math.atan2(h, R - a)
    right = [(a - R + R * math.cos(t), vs + R * math.sin(t)) for t in np.linspace(0, th, n + 2)]
    left = [(-u, v) for u, v in reversed(right[:-1])]
    return [(-a, v0), (a, v0)] + right + left


def wall_poly(uv, p, d, o, off, rgb):
    """A flat polygon in a wall plane: uv (u along d from p, v = Godot y), `off` metres out along o
    (e/n unit vectors); faces outward (+o)."""
    poly = Polygon(uv).buffer(0)
    T = triangulate(orient(poly, sign=1.0)) if not poly.is_empty else np.zeros((0, 3, 2))
    if not len(T):
        return None
    u, v = T[..., 0].ravel(), T[..., 1].ravel()
    e = p[0] + u * d[0] + off * o[0]
    n = p[1] + u * d[1] + off * o[1]
    V = np.column_stack([gx(e), v, gz(n)])
    F = np.arange(len(V)).reshape(-1, 3)
    nrm = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    flip = nrm @ np.array([o[0], 0.0, -o[1]]) < 0
    F[flip] = F[flip][:, ::-1]
    return V, F, np.tile(np.asarray(rgb, float), (len(V), 1))


def site_frame(F, bearing):
    t = math.radians(bearing)
    ub = np.array([math.sin(t), math.cos(t)])
    ua = np.array([math.cos(t), -math.sin(t)])
    c = np.asarray(F.centroid.coords[0])
    return c, ua, ub


def psc_regions(P, F, court, dome_c, dome_r):
    """Roof regions of the pavilions: the lidar classified into ROOF_BANDS in a 1 m raster aligned
    with the buildings (so outlines come out orthogonal), small pieces merged into their neighbours,
    the dome's disc given to the roof round it. -> [(polygon, roof z, cells)]."""
    from affine import Affine
    from rasterio.features import shapes
    from shapely.geometry import shape
    c, ua, ub = site_frame(F, SITE_BEARING)
    pts = np.asarray(F.exterior.coords) - c
    A, B = pts @ ua, pts @ ub
    a0, a1 = math.floor(A.min()) - 2, math.ceil(A.max()) + 2
    b0, b1 = math.floor(B.min()) - 2, math.ceil(B.max()) + 2
    AA, BB = np.meshgrid(np.arange(a0, a1) + 0.5, np.arange(b1, b0, -1) - 0.5)
    E = c[0] + AA * ua[0] + BB * ub[0]
    N = c[1] + AA * ua[1] + BB * ub[1]
    Z = P.sample(P.dsm, E, N)
    inside = shapely.contains_xy(F, E, N)
    lab = np.digitize(Z, ROOF_BANDS) - 1                  # 0..3, -1 below, 4 above
    lab = np.clip(lab, 0, len(ROOF_BANDS) - 2)
    disc = np.hypot(E - dome_c[0], N - dome_c[1]) < dome_r + 1.5
    ring = (np.hypot(E - dome_c[0], N - dome_c[1]) > dome_r + 2) & (np.hypot(E - dome_c[0], N - dome_c[1]) < dome_r + 5) & inside
    base_band = int(np.bincount(lab[ring]).argmax())
    lab[disc] = base_band
    lab = np.where(inside, lab, -1)
    for _ in range(2):                                    # merge pieces under 25 m2 into their neighbours
        keep = np.zeros_like(inside)
        for l in range(len(ROOF_BANDS) - 1):
            cl, n = ndimage.label(ndimage.binary_opening(lab == l, iterations=1))
            sizes = ndimage.sum(np.ones_like(cl), cl, range(1, n + 1))
            keep |= np.isin(cl, 1 + np.nonzero(sizes >= 25)[0])
        lab = np.where(inside, fill_nearest(np.where(keep, lab, -1), keep), -1)
    tr = Affine(1, 0, a0, 0, -1, b1)

    def to_en(coords):
        q = np.asarray(coords)
        return np.column_stack([c[0] + q[:, 0] * ua[0] + q[:, 1] * ub[0], c[1] + q[:, 0] * ua[1] + q[:, 1] * ub[1]])
    out = []
    for l in range(len(ROOF_BANDS) - 1):
        cl, n = ndimage.label(lab == l)
        for i in range(1, n + 1):
            m = cl == i
            for geom, _ in shapes(m.astype("uint8"), mask=m, transform=tr):
                g = shape(geom)
                ext = Polygon(to_en(g.exterior.coords), [to_en(r.coords) for r in g.interiors]).buffer(0)
                ext = ext.simplify(0.05).buffer(0.75, join_style="mitre").intersection(F).buffer(0)
                core = ndimage.binary_erosion(m, iterations=1)
                zz = Z[core] if core.sum() > 5 else Z[m]
                if l == base_band:
                    zz = Z[m & ~disc] if (m & ~disc).sum() > 5 else zz
                for p in polys(ext):
                    if p.area > 5:
                        out.append((p.simplify(0.2), float(np.median(zz)), int(m.sum())))
    return out


def find_dome(P, F):
    """The dome on the north-east wing: the lidar blob over 53.3 m round DOME_GUESS -> centre, radius,
    radial profile [(r, z)]."""
    E, N = P.centres()
    near = (np.hypot(E - DOME_GUESS[0], N - DOME_GUESS[1]) < 24) & (P.dsm > 53.3) & P.mask(F)
    lab, _ = ndimage.label(near)
    i, j = P.ij(*DOME_GUESS)
    blob = lab == lab[int(i), int(j)]
    c = np.array([E[blob].mean(), N[blob].mean()])
    r = math.sqrt(blob.sum() / math.pi)
    rr = np.hypot(E - c[0], N - c[1])
    prof = [(float(x), float(np.median(P.dsm[(rr >= x - 0.75) & (rr < x + 0.75)]))) for x in np.arange(0.75, r - 0.4, 1.5)]
    return c, r, prof


def dome_parts(c, r, prof, z_base, y, seg=32):
    """Drum from the roof round it up to the dome's rim, and the dome surface on the lidar profile."""
    ang = np.linspace(0, 2 * math.pi, seg, endpoint=False)
    rows = [(r, z_base), (r, prof[-1][1])] + [(x, z) for x, z in reversed(prof)]
    rings = []
    for x, z in rows:
        e, n = c[0] + x * np.cos(ang), c[1] + x * np.sin(ang)
        rings.append(np.column_stack([gx(e), y(e, n, np.full(seg, z)), gz(n)]))
    zt = prof[0][1] + 0.3
    apex = np.array([[gx(c[0]), float(y(c[0], c[1], zt)), gz(c[1])]])
    V = np.vstack(rings + [apex])
    F = []
    for i in range(len(rows) - 1):
        for j in range(seg):
            a_, b_ = i * seg + j, i * seg + (j + 1) % seg
            F += [[a_, b_, a_ + seg], [b_, b_ + seg, a_ + seg]]
    last = (len(rows) - 1) * seg
    F += [[last + j, last + (j + 1) % seg, len(V) - 1] for j in range(seg)]
    F = np.array(F)
    # outward: away from the axis and up
    fc = V[F].mean(1)
    ax_ = np.array([gx(c[0]), 0.0, gz(c[1])])
    out = fc - ax_
    out[:, 1] = np.where(np.arange(len(F)) >= seg * 2, 3.0, 0.0)       # dome faces lean up; drum faces radial
    nrm = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    flip = np.einsum("ij,ij->i", nrm, out) < 0
    F[flip] = F[flip][:, ::-1]
    # colours: snow where flatter than SNOW_SLOPE in true metres
    Vt = []
    for x, z in rows:
        Vt.append(np.column_stack([c[0] + x * np.cos(ang), c[1] + x * np.sin(ang), np.full(seg, z)]))
    Vt = np.vstack(Vt + [[[c[0], c[1], zt]]])
    slope = true_slope(Vt[F])
    col = np.where((slope < SNOW_SLOPE)[:, None], np.array(SNOW, float), np.array(PSC_DOME, float))
    return unshared(V, F, col)


def facade(p0, p1, o, exposed, roof_y, crenel, court_side, s):
    """Yamasaki's pointed-arch tracery on one straight wall from p0 to p1 (e/n), outward unit o:
    ribs every ~BAY m (the white wall between the fields), a blind lancet field per bay, an open
    pointed arcade at the foot of courtyard walls, rib ends standing over tall parapets.
    exposed(e, n) -> Godot y where the wall is first seen (the ground or a lower roof outside)."""
    parts = []
    L = float(np.hypot(*(p1 - p0)))
    nb = int(L // BAY)
    if nb < 1:
        return parts
    d = (p1 - p0) / L
    W = L / nb
    for i in range(nb):
        pc = p0 + d * (W * (i + 0.5))
        probe = pc + o * 1.0
        yt = float(exposed(probe[0], probe[1]))
        yr = float(roof_y(pc[0], pc[1]))
        h = yr - yt
        if h < 3.0:
            continue
        v0 = yt
        if court_side and h > 7.0:
            ah = min(4.2 * s, 0.35 * h)
            w = W - 0.7
            parts.append(wall_poly(pointed(w, yt - 0.5, yt + ah - w * 0.55, yt + ah), pc, d, o, 0.06, PSC_ARCADE))
            v0 = yt + ah + 0.8
        top = yr - 1.2 * s
        if top - v0 > 2.5:
            w = W - 0.5
            parts.append(wall_poly(pointed(w, v0 + 0.6, top - w * 0.9, top), pc, d, o, 0.05, PSC_LANCET))
    if crenel:
        for i in range(nb + 1):
            pc = p0 + d * (W * i) + o * 0.12
            yr = float(roof_y(pc[0], pc[1]))
            V, F = beam([gx(pc[0]), yr - 0.3, gz(pc[1])], [gx(pc[0]), yr + 1.3 * s, gz(pc[1])], 0.45)
            parts.append((V, F, np.tile(np.asarray(PSC_WHITE, float), (len(V), 1))))
    return [q for q in parts if q is not None]


def psc_buildings(b, k, tower_scale):
    rows = rows_of(b, PSC_WAY)
    F0 = max(polys(unary_union(list(b.geometry[rows]))), key=lambda p: p.area)
    court = max(polys(F0.convex_hull.difference(F0)), key=lambda p: p.area)
    rows = rows | rows_of(b, *PSC_DENNY_WAYS)
    F = max(polys(unary_union(list(b.geometry[rows])).buffer(0.3, join_style="mitre").buffer(-0.3, join_style="mitre")),
            key=lambda p: p.area)
    P = Patch(F.buffer(15).bounds)
    # The OSM outline stops 1-4 m short of the lidar roofs on the courtyard side: take in the roof
    # cells within 4 m of it (over 49.3 m, clear of the arches and of lidar tree crowns).
    t = np.load(ROOT / "data" / "out" / "trees.npz")
    near_t = shapely.contains_xy(F.buffer(20), t["e"], t["n"])
    crowns = unary_union([Point(e, n).buffer(r) for e, n, r in zip(t["e"][near_t], t["n"][near_t], t["radius"][near_t])] +
                         arch_diamonds(2.5))
    add = P.mask(F.buffer(4.0)) & ~P.mask(F) & (P.dsm > ROOF_BANDS[1]) & ~P.mask(crowns)
    add = ndimage.binary_opening(add, iterations=1)
    extra = [p for p in P.polygons(add, simplify=0.5, min_area=4.0) if p.distance(F) < 1.0]
    F_osm_area = F.area
    if extra:
        F = max(polys(unary_union([F] + [p.buffer(0.5, join_style="mitre") for p in extra]).buffer(0)), key=lambda p: p.area)
    G, s, y, ybot, top = mapping(P, F, k, tower_scale)
    dome_c, dome_r, prof = find_dome(P, F)
    regions = psc_regions(P, F, court, dome_c, dome_r)
    parts = []
    # height lookup for wall exposure: the roof of the region a point is in, else the engine ground
    zone = [(p.buffer(0.05), z) for p, z, _ in regions]
    for p, _ in zone:
        shapely.prepare(p)

    def roof_at(e, n):
        best = None
        for p, z in zone:
            if shapely.contains_xy(p, e, n) and (best is None or z > best):
                best = z
        return best

    def exposed(e, n):
        z = roof_at(e, n)
        if z is None:
            return engine_y(float(P.sample(P.dem, e, n)), k)
        return float(y(e, n, z))
    walls_n = 0
    for p, z, _ in regions:
        p = orient(p, sign=1.0)
        roof = flat_part(p, y, z, SNOW)
        if roof is not None:
            parts.append(roof)
        crenel = z > 57.0
        for ring in [p.exterior] + list(p.interiors):
            r = np.asarray(ring.coords)[:, :2]
            for a_, b_ in zip(r[:-1], r[1:]):
                L = float(np.hypot(*(b_ - a_)))
                if L < 0.3:
                    continue
                dd = (b_ - a_) / L
                o = np.array([dd[1], -dd[0]])                    # right of the edge: outside
                q = np.array([[[gx(a_[0]), ybot, gz(a_[1])], [gx(b_[0]), ybot, gz(b_[1])],
                               [gx(b_[0]), float(y(b_[0], b_[1], z)), gz(b_[1])], [gx(a_[0]), float(y(a_[0], a_[1], z)), gz(a_[1])]]])
                parts.append(quad_part(q, PSC_WHITE, out=np.array([[o[0], 0.0, -o[1]]])))
                walls_n += 1
                mid = (a_ + b_) / 2
                if roof_at(*(mid + o * 1.0)) is not None and roof_at(*(mid + o * 1.0)) >= z - 0.5:
                    continue                                     # a party wall under an equal or taller roof
                court_side = court.contains(Point(*(mid + o * 3.0)))
                parts += facade(a_, b_, o, exposed, lambda e, n: y(e, n, z), crenel and L > BAY, court_side, s)
    base_z = None
    for p, z, _ in regions:
        if p.contains(Point(*dome_c)):
            base_z = z
    parts.append(dome_parts(dome_c, dome_r, prof, base_z if base_z is not None else prof[-1][1] - 2.0, y))
    mesh = merge(parts)
    g0 = float(G(*np.asarray(F.centroid.coords[0])))
    info = {
        "glb": "res://assets/pacific_science_center.glb", "lidar_check": True, "scale": s, "ground_plane": G.plane,
        "osm_ways": [PSC_WAY, *PSC_DENNY_WAYS], "replaced_rows": int(rows.sum()), "faces": int(len(mesh.faces)),
        "measured": {
            "top_m": round(top, 2), "ground_at_centre_m": round(g0, 2), "courtyard_ground_m": ARCH["ground"],
            "roofs": [{"z_m": round(z, 2), "area_m2": round(p.area), "above_courtyard_m": round(z - ARCH["ground"], 1)}
                      for p, z, _ in sorted(regions, key=lambda t: -t[0].area)],
            "dome": {"centre_en": [round(float(x), 1) for x in dome_c], "radius_m": round(dome_r, 1),
                     "rim_m": round(prof[-1][1], 2), "top_m": round(prof[0][1], 2)},
            "site_bearing_deg": SITE_BEARING, "rib_pitch_m": BAY, "osm_outline_m2": round(F_osm_area),
            "lidar_outline_m2": round(F.area),
        },
        "published": {"architect": "Minoru Yamasaki", "opened": 1962, "built_as": "United States Science Pavilion, Century 21 Exposition",
                      "walls": "precast concrete slabs forming an arch motif (Gothic blind tracery)"},
        "sources": SOURCES["pacific_science_center"],
        "tree_drop": tree_rings(F, pad=0.5),
    }
    export_glb({"pacific_science_center-col": mesh}, ASSETS / "pacific_science_center.glb")
    return rows, {"pacific_science_center": info}, [info["glb"]], F, court


def flat_part(poly, y, z, rgb):
    T = triangulate(orient(poly, sign=1.0))
    if not len(T):
        return None
    V = np.concatenate([T, np.full(T.shape[:2] + (1,), z)], -1).reshape(-1, 3)
    Vg = to_godot(V, y)
    Fc = np.arange(len(Vg)).reshape(-1, 3)
    return Vg, face_up(Vg, Fc), np.tile(np.asarray(rgb, float), (len(Vg), 1))


def courtyard_mapping(k, z0=None):
    z0 = ARCH["ground"] if z0 is None else z0

    def G(e, n):
        return np.full(np.shape(e), z0) if np.ndim(e) else z0
    G.plane = [ARCH_CENTRES[2][0], ARCH_CENTRES[2][1], 0.0, 0.0, z0]
    return G


def arch_diamonds(pad=0.0):
    t = math.radians(ARCH["bearing"])
    eu, ev = np.array([math.sin(t), math.cos(t)]), np.array([math.cos(t), -math.sin(t)])
    h = ARCH["rib_half"] + pad
    return [Polygon([np.asarray(c) + eu * a * h + ev * b_ * h for a, b_ in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
            for c in ARCH_CENTRES]


def ring_walls(poly, ylo, yhi, rgb):
    """Vertical walls round every ring of `poly`, from ylo(e, n) to yhi(e, n) (Godot y), faces outward."""
    out = []
    p = orient(poly, sign=1.0)
    for ring in [p.exterior] + list(p.interiors):
        r = np.asarray(ring.coords)[:, :2]
        a_, b_ = r[:-1], r[1:]
        d = b_ - a_
        ok = np.hypot(*d.T) > 0.05
        a_, b_, d = a_[ok], b_[ok], d[ok]
        if not len(a_):
            continue
        qq = np.stack([np.column_stack([gx(a_[:, 0]), ylo(a_[:, 0], a_[:, 1]), gz(a_[:, 1])]),
                       np.column_stack([gx(b_[:, 0]), ylo(b_[:, 0], b_[:, 1]), gz(b_[:, 1])]),
                       np.column_stack([gx(b_[:, 0]), yhi(b_[:, 0], b_[:, 1]), gz(b_[:, 1])]),
                       np.column_stack([gx(a_[:, 0]), yhi(a_[:, 0], a_[:, 1]), gz(a_[:, 1])])], 1)
        out.append(quad_part(qq, rgb, out=np.column_stack([d[:, 1], np.zeros(len(d)), d[:, 0]])))
    return out


def psc_courtyard(b, k, F, court):
    """The courtyard on its own flat ground (the bare earth there, 44.56 m): the two reflecting
    pools, the walkways and decks over them as thin slabs on posts (lidar levels), railings round
    the raised walkways, the five fountain bowls, and the shelter in the south-east corner."""
    import geopandas as gpd
    from config import CRS, WORK
    rows = rows_of(b, PSC_SHELTER_WAY)
    G = courtyard_mapping(k)
    z0 = ARCH["ground"]
    s = 1.0
    E0 = engine_y(z0, k)

    def y(e, n, z):
        return E0 + s * (np.asarray(z, float) - z0) + 0.0 * np.asarray(e, float)
    P = Patch(court.buffer(8).bounds)
    t = np.load(ROOT / "data" / "out" / "trees.npz")
    near = shapely.contains_xy(court.buffer(5), t["e"], t["n"])
    crowns = [Point(e, n).buffer(r) for e, n, r in zip(t["e"][near], t["n"][near], t["radius"][near])]
    shelter = unary_union(list(b.geometry[rows]))
    skip = unary_union(arch_diamonds(1.5) + crowns + [shelter.buffer(0.5)])
    area = court.difference(F.buffer(0.8, join_style="mitre")).difference(skip)   # clear of the walls the 3x3 lidar smears
    mp = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["osm_way_id"]).to_crs(CRS)
    south_pool = mp[mp.osm_way_id == PSC_WATER_WAY].geometry.iloc[0]
    fountains = list(mp[mp.osm_way_id.isin(PSC_FOUNTAINS)].geometry)
    bowl_skip = unary_union([g.buffer(0.3) for g in fountains])
    Zc = fill_nearest(P.dsm, P.mask(area) & (P.dsm < 50.0))
    lab = np.clip(np.digitize(Zc, COURT_BANDS) - 1, 0, 3)
    m_area = P.mask(area)

    def pieces(sel, simplify=1.0, min_area=6.0):
        sel = ndimage.binary_opening(sel, iterations=1)
        out = []
        for p in P.polygons(sel, simplify=simplify, min_area=min_area):
            p = p.buffer(0.4, join_style="mitre").intersection(area).buffer(0)
            out += [q for q in polys(p) if q.area >= 4 and (P.mask(q) & sel).sum() >= 3]
        return out, sel
    parts, levels = [], []

    def lift(q, z, pct=80.0):
        """How far a surface at true z over q must rise to clear the engine terrain under q's core by 8 cm
        (the courtyard's flat mapping vs the exaggerated bare earth E(DEM))."""
        core = q.buffer(-1.0)
        m = P.mask(core if not core.is_empty else q)
        d = float(np.percentile(P.dem[m], pct)) if m.any() else z0
        return z0 + (engine_y(d, k) - E0) / s + 0.08 - z

    def safe_z(q, z):
        return z + max(0.0, lift(q, z))
    # Water: the south pool (OSM water polygon) at its lidar level, and the north pool between the
    # north-west and north-east pavilions (the lidar's 44.45-45.8 m band there).
    zw = float(np.median(P.dsm[P.mask(south_pool.difference(skip).buffer(-1.0)) & (lab == 0)]))
    water = [(q, zw) for q in polys(south_pool.intersection(area).difference(bowl_skip).buffer(0))]
    north_box = box(548697.0, 5274217.5, 548745.0, 5274262.0)
    nsel = m_area & (lab == 1) & P.mask(north_box)
    for q in pieces(nsel)[0]:
        q = q.intersection(north_box).buffer(0)
        for qq in polys(q):
            water.append((qq, float(np.median(P.dsm[P.mask(qq) & nsel]))))
    for q, z in water:
        zz = safe_z(q, z)
        parts.append(flat_part(q, y, zz, WATER))
        levels.append(("pool", q, z, zz))
    # Slabs: low walks in the south pool (44.45-45.8 m inside it) and the raised walkways (47.6-50 m, all
    # at their common lidar level, which the arches' decks continue). The 45.8-47.6 m band (narrow strips
    # along the pavilions' walls) is left to the terrain.
    slabs = []
    low_sel = m_area & (lab == 1) & P.mask(south_pool)
    slabs += [(q, float(np.median(P.dsm[P.mask(q) & low_sel])), "low walk") for q in pieces(low_sel, 1.5, 6.0)[0]]
    raised_q, raised_sel = pieces(m_area & (lab == 3), 1.5, 15.0)
    z_raised = float(np.median(P.dsm[raised_sel])) if raised_sel.any() else ARCH["deck"]
    slabs += [(q, z_raised, "raised walkway") for q in raised_q]
    ybase = engine_y(float(np.min(P.dem[P.mask(court)])), k) - 1.0
    dropped = 0.0
    for q, z, kind in slabs:
        if lift(q, z, 50.0) > 0.3:          # on the higher ground at the courtyard's edges: under the terrain
            dropped += q.area
            continue
        zz = safe_z(q, z)
        yt = float(y(0, 0, zz))
        thick = (zz - zw + 0.3) if kind == "low walk" else 0.6
        parts.append(flat_part(q, y, zz, SNOW))
        parts += ring_walls(q, lambda e, n: np.full(np.shape(e), yt - thick), lambda e, n: np.full(np.shape(e), yt),
                            PSC_WHITE if kind == "raised walkway" else CONCRETE)
        under = flat_part(q, y, zz - thick, CONCRETE)
        if under is not None:
            Vu, Fu, Cu = under
            parts.append((Vu, Fu[:, ::-1], Cu))
        if kind != "low walk":                                 # posts every ~6 m
            core = q.buffer(-0.8)
            if not core.is_empty:
                x0, y0, x1, y1 = core.bounds
                for pe in np.arange(x0 + 1.0, x1, 6.0):
                    for pn in np.arange(y0 + 1.0, y1, 6.0):
                        if core.contains(Point(pe, pn)):
                            V, Fp = beam([gx(pe), ybase, gz(pn)], [gx(pe), yt - thick, gz(pn)], 0.45)
                            parts.append((V, Fp, np.tile(np.asarray(CONCRETE, float), (len(V), 1))))
        if kind == "raised walkway":                           # railings on the open edges
            r = np.asarray(orient(q, sign=1.0).exterior.coords)[:, :2]
            for p0, p1 in zip(r[:-1], r[1:]):
                if np.hypot(*(p1 - p0)) < 1.5:
                    continue
                parts.append(tube([[gx(p0[0]), yt + 0.55, gz(p0[1])], [gx(p1[0]), yt + 0.55, gz(p1[1])]], 0.1, 1.1, PSC_WHITE,
                                  up=(0, 1, 0)))
        levels.append((kind, q, z, zz))
    # Fountain bowls (OSM amenity=fountain): saucers on pedestals in the south pool.
    for g in fountains:
        cc = np.asarray(g.centroid.coords[0])
        R = math.sqrt(g.area / math.pi)
        zb = safe_z(g, zw)
        prof_rows = [(zb - 0.5, 0.7), (zb + 0.5, 0.7), (zb + 1.25, R), (zb + 1.4, R), (zb + 1.3, R - 0.25)]
        V, Fb = lathe(cc[0], cc[1], [(float(y(cc[0], cc[1], zz)), rr) for zz, rr in prof_rows],
                      apex=float(y(cc[0], cc[1], zb + 1.05)), seg=16)
        colr = np.tile(np.asarray(BOWL, float), (len(Fb), 1))
        colr[-16:] = WATER
        parts.append(unshared(V, Fb, colr))
    # The shelter (OSM way 231764935): a white box at its lidar roof.
    for p in polys(shelter):
        zs = float(np.median(P.dsm[P.mask(p.buffer(-0.5))]))
        parts.append(flat_part(orient(p, sign=1.0), y, zs, SNOW))
        parts += ring_walls(p, lambda e, n: np.full(np.shape(e), ybase), lambda e, n: y(e, n, zs), PSC_WHITE)
    mesh = merge(parts)
    # clearance of every upward face over the engine terrain under it
    V3 = np.asarray(mesh.vertices)[np.asarray(mesh.faces)]
    nrm = np.cross(V3[:, 1] - V3[:, 0], V3[:, 2] - V3[:, 0])
    upf = nrm[:, 1] > 0.5 * np.linalg.norm(nrm, axis=1)
    cen = V3[upf].mean(1)
    clear = cen[:, 1] - engine_y(P.sample(P.dem, cen[:, 0] + ORIGIN_E, ORIGIN_N - cen[:, 2]), k)
    info = {
        "glb": "res://assets/pacific_science_center_courtyard.glb", "lidar_check": True, "scale": s, "ground_plane": G.plane,
        "osm_way": PSC_SHELTER_WAY, "replaced_rows": int(rows.sum()), "faces": int(len(mesh.faces)),
        "measured": {
            "courtyard_ground_m": z0, "south_pool_water_m": round(zw, 2), "raised_walkway_m": round(z_raised, 2),
            "levels": [{"kind": kd, "lidar_m": round(z, 2), "built_m": round(zz, 2), "area_m2": round(q.area, 1)}
                       for kd, q, z, zz in sorted(levels, key=lambda t: -t[1].area)[:12]],
            "fountain_bowls": len(fountains), "slabs_under_terrain_left_out_m2": round(dropped),
            "min_upward_clearance_over_terrain_m": round(float(clear.min()), 2),
        },
        "sources": SOURCES["pacific_science_center"],
    }
    export_glb({"pacific_science_center_courtyard-col": mesh}, ASSETS / "pacific_science_center_courtyard.glb")
    return rows, {"pacific_science_center_courtyard": info}, [info["glb"]]


def arch_coverage(ribs, z0, cell=0.1):
    """How much of the towers' 9.4 m tops the ribs cover in plan (0.1 m raster of every rib face above
    the springing) against the 1 m lidar cells there that read over 20 m above the courtyard."""
    from rasterio.features import rasterize
    from rasterio.transform import from_origin
    dia = unary_union(arch_diamonds())
    x0, y0, x1, y1 = dia.bounds
    shp = (int(math.ceil((y1 - y0) / cell)), int(math.ceil((x1 - x0) / cell)))
    tr = from_origin(x0, y1, cell, cell)
    V, F = np.asarray(ribs.vertices), np.asarray(ribs.faces)
    tri = V[F]
    hi = tri[:, :, 1].min(1) > ribs.bounds[0][1] + 20.0
    geoms = [Polygon(np.column_stack([t[:, 0] + ORIGIN_E, ORIGIN_N - t[:, 2]])).buffer(0.01) for t in tri[hi]]
    rib = rasterize(((g, 1) for g in geoms if not g.is_empty), out_shape=shp, transform=tr, dtype="uint8") > 0
    inside = rasterize([(dia, 1)], out_shape=shp, transform=tr, dtype="uint8") > 0
    P = Patch(dia.bounds, pad=2)
    m = P.mask(dia)
    return {"ribs_plan_pct": round(100.0 * float((rib & inside).sum() / inside.sum()), 1),
            "dsm_cells_over_20m_pct": round(100.0 * float(((P.dsm - z0) > 20.0)[m].mean()), 1),
            "dsm_cells": int(m.sum())}


def psc_arches(k, tower_scale):
    """The five arch towers on the courtyard's flat ground: corner posts, a pointed arch on each face,
    cross ribs and a ribbed vault (z = max of the face profile across u and v, raised to the apex),
    the lantern on its cables, and the walkway deck under each tower (at the courtyard's mapping)."""
    A = ARCH
    G = courtyard_mapping(k)
    z0 = A["ground"]
    s = float(structure_scale(A["apex"], tower_scale))
    Ey = engine_y(z0, k)

    def ya(h):                       # height above the courtyard ground -> Godot y (the arches' stretch)
        return Ey + s * np.asarray(h, float)
    t = math.radians(A["bearing"])
    eu, ev = np.array([math.sin(t), math.cos(t)]), np.array([math.cos(t), -math.sin(t)])
    a, hs, hc, hx = A["half"], A["spring"], A["crown"], A["apex"]
    R = (a * a + (hc - hs) ** 2) / (2 * a)

    def f(u):                        # face-arch profile: height at |u| along a face
        u = np.abs(np.asarray(u, float))
        return hs + np.sqrt(np.maximum(R * R - (u - (a - R)) ** 2, 0.0))

    def vault(u, v):
        return np.maximum(f(u), f(v)) + (hx - hc) * (1 - (u / a) ** 2) * (1 - (v / a) ** 2)
    parts = []
    white = PSC_WHITE
    for c in ARCH_CENTRES:
        c = np.asarray(c)

        def P3(u, v, h):
            u, v = np.asarray(u, float), np.asarray(v, float)
            en = c + np.outer(u, eu) + np.outer(v, ev)
            return np.column_stack([gx(en[:, 0]), ya(h), gz(en[:, 1])])
        corners = [(-a, -a), (a, -a), (a, a), (-a, a)]
        for u0, v0 in corners:          # posts
            parts.append(tube(P3([u0, u0], [v0, v0], [-0.3, hs + 0.4]), 0.7, 0.7, white))
        uu = np.linspace(-a, a, 13)

        def plane_n(d):                 # Godot normal of the vertical plane through plan direction d (e/n)
            return np.array([d[1], 0.0, d[0]])           # (e, n) -> perpendicular (n, -e) -> Godot (x, 0, -(-e))
        for (u0, v0), (u1, v1) in zip(corners, corners[1:] + corners[:1]):     # face arches
            if u0 == u1:
                pts, nrm = P3(np.full(13, u0), uu * np.sign(v1 - v0), f(uu)), plane_n(ev)
            else:
                pts, nrm = P3(uu * np.sign(u1 - u0), np.full(13, v0), f(uu)), plane_n(eu)
            parts.append(tube(pts, 0.5, 0.45, white, up=nrm))
        dd = np.linspace(-a, a, 15)
        for sgn in (1, -1):                                   # cross ribs (groins) corner to corner
            parts.append(tube(P3(dd, sgn * dd, vault(dd, sgn * dd)), 0.4, 0.4, white, up=plane_n(eu + sgn * ev)))
        ll = np.linspace(-a, a, 9)
        for w0 in (-2 * a / 3, -a / 3, a / 3, 2 * a / 3):     # vault lattice
            parts.append(tube(P3(np.full(9, w0), ll, vault(np.full(9, w0), ll)), 0.22, 0.22, white, up=plane_n(ev)))
            parts.append(tube(P3(ll, np.full(9, w0), vault(ll, np.full(9, w0))), 0.22, 0.22, white, up=plane_n(eu)))
        for sgn in (1, -1):                                   # lantern cables, corner to corner
            parts.append(tube(P3([-a, a], [-sgn * a, sgn * a], [A["cables"], A["cables"]]), 0.1, 0.1, (90, 92, 96)))
        rows_l = [(ya(A["lantern"] - 0.9), 0.15), (ya(A["lantern"] - 0.6), 0.6), (ya(A["lantern"]), 0.85),
                  (ya(A["lantern"] + 0.6), 0.6), (ya(A["lantern"] + 0.9), 0.2)]
        V, Fl = lathe(c[0], c[1], [(float(yy), r) for yy, r in rows_l], apex=float(ya(A["lantern"] + 1.2)), seg=10)
        V0 = np.vstack([V, [[gx(c[0]), float(ya(A["lantern"] - 1.0)), gz(c[1])]]])
        Fl = np.vstack([Fl, [[j, len(V0) - 1, (j + 1) % 10] for j in range(10)]])
        Fl = orient_out(V0, Fl, np.array([gx(c[0]), float(ya(A["lantern"])), gz(c[1])]))
        parts.append(unshared(V0, Fl, np.tile(np.asarray((238, 236, 226), float), (len(Fl), 1))))
        parts.append(tube(P3([0, 0], [0, 0], [A["cables"], A["lantern"] - 0.9]), 0.08, 0.08, (90, 92, 96)))
    n_ribs = len(parts)
    # walkway deck under each tower, at the courtyard's mapping (it continues the raised walkways)
    yd = Ey + (A["deck"] - z0)
    for dmd in arch_diamonds(1.0):
        T = triangulate(orient(dmd, sign=1.0))
        V = np.column_stack([gx(T[..., 0].ravel()), np.full(T.shape[0] * 3, yd), gz(T[..., 1].ravel())])
        Fd = np.arange(len(V)).reshape(-1, 3)
        parts.append((V, face_up(V, Fd), np.tile(np.asarray(SNOW, float), (len(V), 1))))
        r = np.asarray(orient(dmd, sign=1.0).exterior.coords)[:, :2]
        a_, b_ = r[:-1], r[1:]
        d = b_ - a_
        qq = np.stack([np.column_stack([gx(a_[:, 0]), np.full(len(a_), yd - 0.7), gz(a_[:, 1])]),
                       np.column_stack([gx(b_[:, 0]), np.full(len(a_), yd - 0.7), gz(b_[:, 1])]),
                       np.column_stack([gx(b_[:, 0]), np.full(len(a_), yd), gz(b_[:, 1])]),
                       np.column_stack([gx(a_[:, 0]), np.full(len(a_), yd), gz(a_[:, 1])])], 1)
        parts.append(quad_part(qq, PSC_WHITE, out=np.column_stack([d[:, 1], np.zeros(len(d)), d[:, 0]])))
        Fu = np.arange(len(V)).reshape(-1, 3)
        Vb = V.copy()
        Vb[:, 1] = yd - 0.7
        parts.append((Vb, face_up(Vb, Fu, up=False), np.tile(np.asarray(CONCRETE, float), (len(Vb), 1))))
    mesh = merge(parts)
    cov = arch_coverage(merge(parts[:n_ribs]), z0)
    info = {
        "glb": "res://assets/pacific_science_center_arches.glb", "lidar_check": False, "scale": s, "ground_plane": G.plane,
        "why_not_in_lidar": (f"The towers are in the 2021 lidar, but their ribs (0.22-0.7 m) are thinner than its 1 m cells: "
                             f"the 1 m surface reads {cov['dsm_cells_over_20m_pct']}% of each tower's {2 * A['rib_half']:.1f} m "
                             f"top as solid at vault height, while the ribs cover {cov['ribs_plan_pct']}% of it in plan, so "
                             f"most vertical rays pass between them to the deck."),
        "plan_coverage": cov,
        "faces": int(len(mesh.faces)),
        "built_to": {
            "towers": len(ARCH_CENTRES), "centres_en": [list(c) for c in ARCH_CENTRES], "plan_bearing_deg": A["bearing"],
            "corner_posts_apart_m": 2 * a, "ribs_across_m": 2 * A["rib_half"], "springing_m": hs, "face_crown_m": hc,
            "apex_m": hx, "face_arch_radius_m": round(R, 2), "lantern_m": A["lantern"], "cables_m": A["cables"],
            "deck_m": round(A["deck"] - z0, 2), "heights_above": f"courtyard bare earth {z0} m NAVD88",
            "members_m": {"posts": 0.7, "face_arches": [0.5, 0.45], "cross_ribs": 0.4, "vault_lattice": 0.22, "cables": 0.1},
            "published_height": "100 ft (30.5 m): Pacific Science Center, Docomomo WEWA; 110 ft in PCAD (an earlier one-tower scheme)",
        },
        "sources": SOURCES["pacific_science_center_arches"],
    }
    export_glb({"pacific_science_center_arches-col": mesh}, ASSETS / "pacific_science_center_arches.glb")
    return {"pacific_science_center_arches": info}, [info["glb"]]


def pacific_science_center(b, k, tower_scale):
    rows, info, paths, F, court = psc_buildings(b, k, tower_scale)
    r2, i2, p2 = psc_courtyard(b, k, F, court)
    i3, p3 = psc_arches(k, tower_scale)
    info.update(i2)
    info.update(i3)
    return rows | r2, info, paths + p2 + p3


# ------------------------------------------------------ International Fountain ----
FOUNTAIN_WAY = "35352476"          # OSM amenity=fountain: the bowl inside the rim wall
FOUNTAIN_DOME_WAY = "394955907"    # OSM building=yes, roof:shape=dome, height 3: the dome (rebuilt here)
# Fitted to the full-density 2021 returns (USGS EPT WA_KingCo_1_2021, 65,139 over the bowl). The dome: a
# spherical cap (344 returns, rms 0.06 m) standing on a vertical skirt where its returns stop (3.6-3.75 m
# out; the floor's from 3.9 m). The rim wall: its centre line (810 cells of a 0.5 m grid standing over
# the ground round them, rms 0.39 m), the cap's height over the plaza outside it (median of 36 ten-degree
# sectors, 0.29-0.55 m) and the gap in it at the north, where the bowl meets the plaza at grade.
DOME = dict(centre=(548688.24, 5274549.57), floor=32.94, sphere_z=31.293, sphere_r=4.737, skirt_r=3.72)
RIM = dict(centre=(548688.32, 5274547.26), r=28.59, cap_w=0.50, base_w=0.40, cap_h=0.45, cap_t=0.12,
           gap=(344.0, 8.5))
STAINLESS = (190, 194, 198)        # the 1995 stainless-steel dome
NOZZLE_RGB = (70, 74, 80)
GRANITE = (170, 118, 108)          # the rim's pink-red granite cap (photographs)
RIM_BASE = (64, 66, 70)            # the dark band under the cap
FLEUR = [(26.0, 21), (36.0, 28), (46.0, 28)]   # the 77 fleur-de-lis nozzles: rings (angle from the axis, count)
SUPER_R = 0.55                     # the four super shooters round the top (m from the axis)


def disc_solid(c, nrm, r, h0, h1, seg=8):
    """A short closed cylinder (Godot coordinates) on axis nrm through c, from h0 to h1 along it."""
    nrm = np.asarray(nrm, float) / np.linalg.norm(nrm)
    a = np.cross(nrm, [0.0, 1.0, 0.0] if abs(nrm[1]) < 0.9 else [1.0, 0.0, 0.0])
    a /= np.linalg.norm(a)
    bb = np.cross(nrm, a)
    ang = np.linspace(0, 2 * math.pi, seg, endpoint=False)
    ring = np.outer(np.cos(ang), a) + np.outer(np.sin(ang), bb)
    V = np.vstack([c + nrm * h0 + r * ring, c + nrm * h1 + r * ring, [c + nrm * h0, c + nrm * h1]])
    F, want = [], []
    for j in range(seg):
        k_ = (j + 1) % seg
        side = ring[j] + ring[k_]
        F += [[j, k_, seg + k_], [j, seg + k_, seg + j], [2 * seg, k_, j], [2 * seg + 1, seg + j, seg + k_]]
        want += [side, side, -nrm, nrm]
    from meshkit import oriented
    return V, oriented(V, np.array(F), np.array(want))


def fountain_dome(b, k, tower_scale):
    """The 1995 stainless-steel dome in the middle of the bowl: a spherical cap on its skirt (the
    lidar's), snow where flatter than SNOW_SLOPE, the 77 plate-sized fleur-de-lis nozzles on it in three
    rings and the four super shooters round its top. On the bowl floor's own flat ground, true size."""
    rows = rows_of(b, FOUNTAIN_DOME_WAY)
    D = DOME
    ce, cn = D["centre"]
    z0, zc, rs, re = D["floor"], D["sphere_z"], D["sphere_r"], D["skirt_r"]
    top = zc + rs
    s = float(structure_scale(top - z0, tower_scale))
    E0 = engine_y(z0, k)

    def y(z):
        return E0 + s * (np.asarray(z, float) - z0)
    th_e = math.asin(re / rs)
    th = np.linspace(th_e, 0.0, 13)[:-1]
    prof = [(y(z0 - 0.6), re)] + [(float(y(zc + rs * math.cos(t))), rs * math.sin(t)) for t in th]
    V, F = lathe(ce, cn, prof, apex=float(y(top)), seg=64)
    V = np.vstack([V, [[gx(ce), prof[0][0], gz(cn)]]])                       # a floor under the skirt: closed
    F = np.vstack([F, [[len(V) - 1, (j + 1) % 64, j] for j in range(64)]])
    F[-64:] = face_up(V, F[-64:], up=False)
    Vt =np.column_stack([V[:, 0], z0 + (V[:, 1] - E0) / s, V[:, 2]])          # true heights, for the slope
    nt = np.cross(Vt[F[:, 1]] - Vt[F[:, 0]], Vt[F[:, 2]] - Vt[F[:, 0]])
    slope = np.degrees(np.arctan2(np.hypot(nt[:, 0], nt[:, 2]), np.abs(nt[:, 1])))
    col = np.where((slope < SNOW_SLOPE)[:, None], np.array(SNOW, float), np.array(STAINLESS, float))
    parts = [unshared(V, F, col)]
    centre_g = np.array([gx(ce), float(y(zc)), gz(cn)])

    def on_sphere(theta, az):
        d = np.array([math.sin(theta) * math.sin(az), math.cos(theta), -math.sin(theta) * math.cos(az)])
        return centre_g + rs * d * np.array([1.0, s, 1.0]), d
    nozzles = 0
    for deg, n in FLEUR:
        for j in range(n):
            p, d = on_sphere(math.radians(deg), 2 * math.pi * (j + 0.5 * (deg == FLEUR[1][0])) / n)
            Vn, Fn = disc_solid(p, d, 0.14, -0.03, 0.04)
            parts.append(unshared(Vn, Fn, np.tile(np.asarray(NOZZLE_RGB, float), (len(Fn), 1))))
            nozzles += 1
    for j in range(4):
        p, d = on_sphere(math.asin(SUPER_R / rs), math.pi / 4 + j * math.pi / 2)
        Vn, Fn = disc_solid(p, (0.0, 1.0, 0.0), 0.12, -0.05, 0.12)
        parts.append(unshared(Vn, Fn, np.tile(np.asarray(NOZZLE_RGB, float), (len(Fn), 1))))
    mesh = merge(parts)
    info = {
        "glb": "res://assets/international_fountain.glb", "lidar_check": True, "scale": s,
        "ground_plane": [ce, cn, 0.0, 0.0, z0],
        "osm_way": FOUNTAIN_WAY, "dome_osm_way": FOUNTAIN_DOME_WAY, "replaced_rows": int(rows.sum()),
        "faces": int(len(mesh.faces)),
        "measured": {
            "dome_centre_en": [ce, cn], "floor_m": z0, "top_m": round(top, 2), "height_m": round(top - z0, 2),
            "diameter_m": round(2 * re, 2), "sphere_radius_m": rs, "skirt_m": round(zc + math.sqrt(rs * rs - re * re) - z0, 2),
            "fleur_de_lis_nozzles": nozzles, "nozzle_rings_deg_from_axis": [d_ for d_, _ in FLEUR],
            "super_shooters": 4, "snow_slope_deg": SNOW_SLOPE,
            "note": "the lidar's returns stop at 3.6-3.75 m from the axis and the floor's begin at 3.9 m: 7.4 m across "
                    "against the published 27 ft (8.2 m), which may count a base ring at the floor",
        },
        "published": {"dome": "stainless steel, 10 ft (3.0 m) tall, 27 ft (8.2 m) wide (1995; 1962: 6 ft x 30 ft, dark "
                              "amber glass)",
                      "jets": "77 fleur-de-lis on the dome, 4 super shooters on top (to 120 ft), 56 micro shooters in a ring "
                              "in the floor, 137 mist nozzles",
                      "bowl": "220 ft (67 m) across (1995; 185 ft in 1962)", "designers": "Kazuyuki Matsushita and Hideki "
                      "Shimizu (1962); WET Design with Kenichi Nakano, landscape (1995)"},
        "estimates": "the nozzles' layout on the dome (three rings, counts as published) and their size",
        "sources": SOURCES["international_fountain"],
    }
    export_glb({"international_fountain-col": mesh}, ASSETS / "international_fountain.glb")
    return rows, {"international_fountain": info}, [info["glb"]]


def plaza_plane(P):
    """Plane through the bare earth 1.2-3 m outside the rim wall (the plaza round the bowl), anchored
    at the rim's centre: G(e, n) with G.plane = [e0, n0, de, dn, z0]."""
    E, N = P.centres()
    c = np.asarray(RIM["centre"])
    dr = np.hypot(E - c[0], N - c[1]) - RIM["r"]
    m = (dr > 1.2) & (dr < 3.0)
    A = np.column_stack([E[m] - c[0], N[m] - c[1], np.ones(m.sum())])
    coef, *_ = np.linalg.lstsq(A, P.dem[m], rcond=None)
    keep = np.abs(P.dem[m] - A @ coef) < 0.3                  # benches, people, a tree's edge
    coef, *_ = np.linalg.lstsq(A[keep], P.dem[m][keep], rcond=None)
    plane = [float(c[0]), float(c[1]), float(coef[0]), float(coef[1]), float(coef[2])]

    def G(e, n):
        return plane[2] * (np.asarray(e) - plane[0]) + plane[3] * (np.asarray(n) - plane[1]) + plane[4]
    G.plane = plane
    return G, float(np.sqrt(np.mean((P.dem[m][keep] - A[keep] @ coef) ** 2)))


def fountain_rim(k):
    """The rim wall round the bowl: a granite cap RIM["cap_w"] wide, RIM["cap_h"] over the plaza outside,
    on a dark band reaching under the ground, swept round the bowl but for the gap at the north. On the
    plaza's tilted plane, true size: Godot y = E(G) + (z - G)."""

    import mapbox_earcut as earcut

    from meshkit import oriented
    R = RIM
    ce, cn = R["centre"]
    P = Patch((ce - R["r"] - 5, cn - R["r"] - 5, ce + R["r"] + 5, cn + R["r"] + 5))
    G, rms = plaza_plane(P)
    hc1, hc0, hb = R["cap_h"], R["cap_h"] - R["cap_t"], -3.0
    a, w = R["cap_w"] / 2, R["base_w"] / 2
    prof = np.array([(-w, hb), (w, hb), (w, hc0), (a, hc0), (a, hc1), (-a, hc1), (-a, hc0), (-w, hc0)])  # CCW (dr, h)
    g0, g1 = R["gap"]
    span = (g0 - g1) % 360
    nst = int(math.ceil(math.radians(span) * R["r"] / 1.0)) + 1
    bear = np.radians(g1 + np.linspace(0, span, nst))
    m = len(prof)
    secs = []
    for bb in bear:
        rr = np.array([math.sin(bb), math.cos(bb)])
        en = np.asarray(R["centre"]) + (R["r"] + prof[:, :1]) * rr
        secs.append(np.column_stack([gx(en[:, 0]), engine_y(G(en[:, 0], en[:, 1]), k) + prof[:, 1], gz(en[:, 1])]))
    V = np.vstack(secs)
    F, want, kind = [], [], []
    for i in range(nst - 1):
        rr = np.array([math.sin((bear[i] + bear[i + 1]) / 2), math.cos((bear[i] + bear[i + 1]) / 2)])
        for j in range(m):
            j1 = (j + 1) % m
            a0, a1, b0, b1 = i * m + j, i * m + j1, (i + 1) * m + j, (i + 1) * m + j1
            ddr, dh = prof[j1] - prof[j]
            nrm = np.array([dh * rr[0], -ddr, -dh * rr[1]])            # the profile edge's outward normal, Godot
            F += [[a0, a1, b1], [a0, b1, b0]]
            want += [nrm, nrm]
            hm = (prof[j, 1] + prof[j1, 1]) / 2
            kind += [0 if (-ddr > 0.6 * np.hypot(ddr, dh)) else (1 if hm >= hc0 - 1e-6 else 2)] * 2
    tri =earcut.triangulate_float64(prof, np.array([m], np.uint32)).reshape(-1, 3).astype(np.int64)
    for i, sgn in ((0, -1.0), (nst - 1, 1.0)):                      # the wall's ends at the gap
        t_ = np.array([math.cos(bear[i]), -math.sin(bear[i])]) * sgn   # along the sweep (bearing increasing), e/n
        for t3 in tri:
            F.append(list(i * m + t3))
            want.append(np.array([t_[0], 0.0, -t_[1]]))
            kind.append(1)
    F = oriented(V, np.array(F), np.array(want))
    rgb = np.array([SNOW, GRANITE, RIM_BASE], float)[np.array(kind)]
    mesh = merge([unshared(V, F, rgb)])
    lines = run_lines()
    line = LineString(np.asarray(lines["Queen Anne to the Needle"]["en"], float)) if lines else None
    ring = Point(ce, cn).buffer(R["r"] + a, 128).difference(Point(ce, cn).buffer(R["r"] - a, 128))
    ln = line.distance(ring) if line is not None else None
    zn, zs = float(G(ce, cn + R["r"])), float(G(ce, cn - R["r"]))
    info = {
        "glb": "res://assets/international_fountain_rim.glb", "lidar_check": True, "scale": 1.0,
        "ground_plane": [round(v, 5) for v in G.plane], "faces": int(len(mesh.faces)),
        "measured": {
            "centre_en": list(R["centre"]), "radius_m": R["r"], "diameter_m": round(2 * R["r"], 1),
            "cap_width_m": R["cap_w"], "cap_over_plaza_m": R["cap_h"], "cap_thickness_m": R["cap_t"],
            "gap_bearings_deg": [g0, g1], "gap_arc_m": round(math.radians((g1 - g0) % 360) * R["r"], 1),
            "plaza_plane_rms_m": round(rms, 3), "plaza_m": {"north": round(zn, 2), "south": round(zs, 2)},
            "bowl": {"floor_m": DOME["floor"], "depth_below_plaza_m": [round(zn - DOME["floor"], 2), round(zs - DOME["floor"], 2)],
                     "engine_depth_m": [round(engine_y(zn, k) - engine_y(DOME["floor"], k), 1),
                                        round(engine_y(zs, k) - engine_y(DOME["floor"], k), 1)],
                     "profile": "a flat floor to 17-20 m from the dome (32.9-33.2 m), terraces on the north and west sides, "
                                "then 15-20 deg concrete slopes to the wall; no steps: the way in is over the 0.45 m seat wall "
                                "or through the gap at the north, where the bowl meets the plaza at grade",
                     "ground_paint": "none: the bowl is in the terrain from the lidar and lies under snow like the plazas round it"},
        },
        "run_clearance_m": {"run": "Queen Anne to the Needle", "line_to_rim_wall": round(ln, 2) if ln is not None else None},
        "sources": SOURCES["international_fountain"],
    }
    export_glb({"international_fountain_rim-col": mesh}, ASSETS / "international_fountain_rim.glb")
    return {"international_fountain_rim": info}, [info["glb"]]


def international_fountain(b, k, tower_scale):
    rows, info, paths = fountain_dome(b, k, tower_scale)
    i2, p2 = fountain_rim(k)
    info.update(i2)
    return rows, info, paths + p2


# ----------------------------------------------------------------- sources ----

_LIDAR = "King County 2021 lidar (USGS 3DEP WA_KingCo_1_2021): data/out/dsm_1m.tif (3x3 median) and dem_1m.tif"
_NAIP = "NAIP 0.6 m aerial RGB (USGS ImageServer USGSNAIPImagery): roof and mass colours, the mass layout"
SOURCES = {
    "mopop": [
        _LIDAR,
        "Full-density 2021 returns (USGS EPT, config.EPT_URL): Monorail beam tops 43.0-43.7 m NAVD88 in the passage",
        "OSM way 161587742 (outline); OSM ways 505897789 and 916411048 (Monorail guideways, tunnel=building_passage)",
        _NAIP,
        "Wikipedia, 'Museum of Pop Culture' (https://en.wikipedia.org/wiki/Museum_of_Pop_Culture): Frank Gehry, opened 2000 as "
        "the Experience Music Project; 140,000 sq ft, 35,000 sq ft footprint; 'gold, silver, deep red, blue and a shimmering "
        "purple haze'; the Monorail runs through the building",
        "Orthophoto: 'EMP needle.jpg', United States Geological Survey, 2002, public domain, https://commons.wikimedia.org/wiki/File:EMP_needle.jpg",
        "Photo: 'EMP view from Space Needle observation deck.jpg', David Herrera, CC BY 2.0, "
        "https://commons.wikimedia.org/wiki/File:EMP_view_from_Space_Needle_observation_deck.jpg",
        "Photo: 'Zach Chisholm - EMP from the Space Needle (4768388474).jpg', Zach Chisholm, CC BY 2.0, "
        "https://commons.wikimedia.org/wiki/File:Zach_Chisholm_-_EMP_from_the_Space_Needle_(4768388474).jpg",
        "Photo: 'Monorail track through EMP.jpg', Joe Mabel, CC BY-SA 3.0, https://commons.wikimedia.org/wiki/File:Monorail_track_through_EMP.jpg",
        "Photo: 'Monorail & EMP-SFM 04A.jpg', Joe Mabel, CC BY-SA 3.0, https://commons.wikimedia.org/wiki/File:Monorail_%26_EMP-SFM_04A.jpg",
        "Photo: 'Monorail in EMP.jpg', Reywas92, CC BY-SA 3.0, https://commons.wikimedia.org/wiki/File:Monorail_in_EMP.jpg",
        "Photo: HAER WA-184-17 'Base of Space Needle and Frank Gehry's Experience Music Project', Jet Lowe, 2008, public domain, "
        "https://commons.wikimedia.org/wiki/File:BASE_OF_SPACE_NEEDLE_AND_FRANK_GEHRY%27S_EXPERIENCE_MUSIC_PROJECT._-_Alaskan_Way_Viaduct_and_Battery_Street_Tunnel,_Seattle,_King_County,_WA_HAER_WA-184-17.tif",
    ],
    "pacific_science_center": [
        _LIDAR,
        "OSM ways 394955903 (the pavilions round the courtyard), 394955909, 394955910 and 394955911 (the Denny Way wings), "
        "231764935 (the courtyard shelter), 1464047117 (the south pool), 394955860/62/64/65/66 (fountain bowls)",
        _NAIP,
        "Wikipedia, 'Pacific Science Center' (https://en.wikipedia.org/wiki/Pacific_Science_Center): Minoru Yamasaki, the "
        "United States Science Pavilion of the 1962 World's Fair; walls of precast concrete slabs forming an arch motif",
        "PCAD, 'United States Science Pavilion' (https://pcad.lib.washington.edu/building/5973): five interconnected buildings "
        "round a courtyard with reflecting pools, precast concrete, Gothic/Islamic blind tracery",
        "The Cultural Landscape Foundation, 'Pacific Science Center Courtyard' (https://www.tclf.org/pacific-science-center-courtyard): "
        "platforms floating over reflection pools, white sculpted arches, pre-cast concrete",
        "Photo: 'Pacific Science Center arches, Seattle WA.jpg', Ron Clausen, CC BY-SA 4.0, "
        "https://commons.wikimedia.org/wiki/File:Pacific_Science_Center_arches,_Seattle_WA.jpg",
        "Photo: 'Pacific Science Center courtyard 2026.jpg', 2005-Fan, public domain, "
        "https://commons.wikimedia.org/wiki/File:Pacific_Science_Center_courtyard_2026.jpg",
        "Photo: 'Pacific Science Center, 1968.jpg', Seattle Municipal Archives, CC BY 2.0, "
        "https://commons.wikimedia.org/wiki/File:Pacific_Science_Center,_1968.jpg",
        "Photo: 'Pacific Science Center, circa 1965.jpg', Seattle Municipal Archives, CC BY 2.0, "
        "https://commons.wikimedia.org/wiki/File:Pacific_Science_Center,_circa_1965.jpg",
    ],
    "pacific_science_center_arches": [
        "Full-density King County 2021 returns (USGS EPT WA_KingCo_1_2021, config.EPT_URL): tower centres, plan, springing, "
        "crown, apex, lantern and cable heights (ARCH, ARCH_CENTRES)",
        _LIDAR,
        "Pacific Science Center, 'Blast From The Past' (https://pacificsciencecenter.org/?p=551): five 100-foot towers topped by "
        "open-ribbed 'space gothic' arches",
        "Docomomo WEWA, 'Pacific Science Center' (https://docomomo-wewa.org/?p=7509): five 100 foot tall precast concrete arches",
        "PCAD (https://pcad.lib.washington.edu/building/5973): the five-arched tower rises to 110 feet (an earlier scheme)",
        "Photo: 'Seattle (WA, USA), Pacific Science Center -- 2022 -- 1530.jpg', Dietmar Rabich, CC BY-SA 4.0, "
        "https://commons.wikimedia.org/wiki/File:Seattle_(WA,_USA),_Pacific_Science_Center_--_2022_--_1530.jpg",
        "Photo: 'Pacific Science Center arches from below, 1962 (34181054855).jpg', Seattle Municipal Archives, CC BY 2.0, "
        "https://commons.wikimedia.org/wiki/File:Pacific_Science_Center_arches_from_below,_1962_(34181054855).jpg",
        "Photo: 'Pacific Science Center arches, Seattle WA.jpg', Ron Clausen, CC BY-SA 4.0, "
        "https://commons.wikimedia.org/wiki/File:Pacific_Science_Center_arches,_Seattle_WA.jpg",
    ],
    "international_fountain": [
        "Full-density King County 2021 returns (USGS EPT WA_KingCo_1_2021, config.EPT_URL, public domain): the dome's cap "
        "and skirt (DOME), the rim wall's circle, cap height and north gap and the plaza's plane (RIM)",
        _LIDAR,
        "OSM way 35352476 (amenity=fountain, International Fountain, height 37: the jets); OSM way 394955907 (building=yes, "
        "roof:shape=dome, roof:material=steel, height 3, start_date 1962: the dome)",
        _NAIP + "; the rim's red granite circle and the bowl's rings",
        "Seattle Center, 'International Fountain' (https://www.seattlecenter.com/explore/attractions/international-fountain): "
        "dome 10 ft tall and 27 ft wide, stainless steel; bowl 220 ft; 137 mist nozzles, 77 fleur-de-lis, 56 microshooters, "
        "4 Super Shooters; 9,000 gallons; Shimizu and Matsushita (1961-62), Kenichi Nakano & Associates and WET Design (1995)",
        "Wikipedia, 'International Fountain' (https://en.wikipedia.org/wiki/International_Fountain): 1962 basin 185 ft, dome "
        "6 x 30 ft in dark amber glass; 1995 bowl 220 ft, stainless dome 10 x 27 ft with jets nearly flush with it; micro "
        "shooters in a ring in the granite floor round the dome; super shooters to 120 ft",
        "SAH Archipedia, 'International Fountain' (https://sah-archipedia.org/buildings/WA-01-033-0080-05): the 1995 "
        "renovation's 10 ft x 27 ft steel dome and the bowl widened to 220 ft",
        "Photo: 'International Fountain 0176.jpg', SecretName101, CC BY-SA 4.0, "
        "https://commons.wikimedia.org/wiki/File:International_Fountain_0176.jpg (from the Space Needle: the bowl, its rings and rim)",
        "Photo: 'Seattle Center - International Fountain from south 01.jpg', Joe Mabel, CC BY-SA 4.0, "
        "https://commons.wikimedia.org/wiki/File:Seattle_Center_-_International_Fountain_from_south_01.jpg (the granite seat wall)",
        "Photo: '20201221 International Fountain.jpg', Gayest Frogs, CC BY-SA 4.0, "
        "https://commons.wikimedia.org/wiki/File:20201221_International_Fountain.jpg (the rim's pink granite cap on its dark "
        "band, the bowl's concrete, in winter)",
    ],
}


# ------------------------------------------------------------------- entry ----

def build(b, k, tower_scale):
    """MoPOP, the Pacific Science Center and the International Fountain glbs; returns (drop, info, paths)."""
    drop = np.zeros(len(b), bool)
    info, paths = {}, []
    for fn in (mopop, pacific_science_center, international_fountain):
        rows, mi, mpaths = fn(b, k, tower_scale)
        drop |= rows
        info.update(mi)
        paths += mpaths
    return drop, info, paths
