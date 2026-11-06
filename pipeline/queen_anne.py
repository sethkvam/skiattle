"""Queen Anne: Doris Chase's Changing Form (1971) in Kerry Park, where the Queen Anne run starts.

changing_form  The weathering-steel (Cor-ten) sculpture the Space Needle is photographed through, on
    its square three-step brick plinth on the park's north lawn. Two stacked hollow pieces of plate
    (Seattle Office of Arts & Culture: "a square frame with a circle cut out of the middle stacked on
    a triangular frame with circles cut out of each side"; the top piece once turned on bearings and
    was welded in place by the artist):
      the base   a triangular prism of plate, a tall oval opening through each face, a plate on top;
      the top    a hollow body with a closed lid, its plan a rounded rectangle, a great opening through
                 both long faces, so it reads as an hourglass end on and as a square frame round a
                 circle seen through (the "barrel" that used to turn).
    Position, the plinth's levels and outline, the lid's height and plan and the bearing of the base's
    south face come from the full-density 2021 returns (USGS EPT WA_KingCo_1_2021): 23 returns on the
    flat lid at 108.72-108.89 m, a row of returns along the base's south top edge, the plinth's ground
    returns. The proportions (base 2.47 m of the 4.55 m, the base's 1.70 m faces, the openings) are
    measured on Joe Mabel's photograph scaled by the lidar height. The plates' 3 cm is an estimate.

Heights. The plinth is ground: its treads stand at y = E(z) (config.engine_y), so its three steps
rise with the exaggerated terrain under them (each 0.48 m in the engine, the 0.16 m brick risers
tripled, as the 2021 bare earth under it is). The sculpture stands on the plinth's top at true size
(config.structure_scale of 4.55 m is 1): y = E(PLINTH_TOP) + (z - PLINTH_TOP).
"""
import math

import mapbox_earcut as earcut
import numpy as np
from shapely.geometry import LineString, Point, Polygon, box
from shapely.geometry.polygon import orient

from config import ROOT, engine_y, run_lines, structure_scale
from lidarkit import SNOW
from meshkit import export_glb, gx, gz, merge

ASSETS = ROOT / "game" / "assets"
ARTWORK_NODE = "693337510"                 # OSM tourism=artwork, "Changing Form"
OSM_NODE_EN = (548086.8, 5275317.9)
RUN = "Queen Anne to the Needle"

# Fitted to the full-density 2021 returns (see the docstring).
CENTRE = (548087.90, 5275317.08)           # the lid's returns (centre of their extent)
PLINTH_C = (548087.90, 5275316.95)         # the plinth top's ground returns
PLINTH_TOP = 104.28                        # m NAVD88, ground returns on the platform (104.26-104.30)
PLINTH_GROUND = 103.80                     # the walk and lawn round it (ground returns 3-8 m out)
PLINTH_STEPS = [(1.70, 104.28), (1.95, 104.12), (2.20, 103.96)]   # (half side, tread height), square to the compass
TOP = 4.55                                 # lid above the plinth top (108.83 m, median of 23 returns)
BASE_H = 2.47                              # top of the triangular base (photo: 281 of 518 px of the 4.55 m)
SOUTH_FACE = 164.3                         # bearing of the base's south face normal: line through 4 returns at 2.5 m
PRISM_SIDE = 1.70                          # face width (photo: faces 1.33 m and 0.26 m wide seen from 255 deg)
PRISM_OPEN = (1.50, 2.06, 1.30)            # oval opening: width, height, centre above the base (photo)
LONG_AXIS = 74.3                           # the top's long axis (parallel to the base's south face)
TOP_PLAN = (0.85, 0.65, 4.0)               # semi-axes along / across, superellipse exponent (lid 1.72 x 1.34 m)
TOP_OPEN = (77.8, 0.95, 1.4)               # opening's half-angle at the waist (deg), half-height, shape exponent
PLATE = 0.03                               # plate thickness (estimate)
CORTEN = (98, 64, 46)                      # weathered Cor-ten steel, sRGB (photographs)
BRICK = (148, 84, 66)                      # the plinth's red brick (photographs)


# ------------------------------------------------------------------- solids ----

def frame(bearing):
    """Unit plan vectors (e, n): along `bearing`, and 90 degrees counter-clockwise of it."""
    a = math.radians(bearing)
    return np.array([math.sin(a), math.cos(a)]), np.array([-math.cos(a), math.sin(a)])


def triangulate_rings(rings):
    """Earcut over rings [(m, 2)] (first exterior) -> (flat points, triangles counter-clockwise)."""
    flat = np.vstack(rings)
    tri = earcut.triangulate_float64(flat, np.cumsum([len(r) for r in rings]).astype(np.uint32))
    tri = tri.reshape(-1, 3).astype(np.int64)
    d1, d2 = flat[tri[:, 1]] - flat[tri[:, 0]], flat[tri[:, 2]] - flat[tri[:, 0]]
    cw = d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0] < 0
    tri[cw] = tri[cw][:, ::-1]
    return flat, tri


def extrude(poly, origin, u, v, w0, w1):
    """A plane polygon (holes allowed) in the frame (origin, u, v), thickened from w0 to w1 along
    w = u x v -> closed solid (V true e/n/z, F) with outward faces."""
    u, v = np.asarray(u, float), np.asarray(v, float)
    w = np.cross(u, v)
    p = orient(poly, sign=1.0)                       # exterior CCW, holes CW in (u, v)
    rings = [np.asarray(r.coords)[:-1, :2] for r in [p.exterior] + list(p.interiors)]
    flat, tri = triangulate_rings(rings)
    m = len(flat)

    def at(W):
        return np.asarray(origin, float) + flat[:, :1] * u + flat[:, 1:2] * v + W * w
    V = np.vstack([at(w0), at(w1)])
    F = [tri[:, ::-1], tri + m]                      # bottom faces -w, top faces +w
    start = 0
    for r in rings:
        n = len(r)
        a = start + np.arange(n)
        b = start + (np.arange(n) + 1) % n
        F += [np.column_stack([a, b, b + m]), np.column_stack([a, b + m, a + m])]
        start += n
    return V, np.vstack(F)


def loft(sections, cap_start=True, cap_end=True):
    """Closed solid through horizontal sections [(m, 3) true e/n/z], each a simple polygon with the
    same vertex count, counter-clockwise seen from above, ordered bottom to top."""
    S = np.asarray(sections, float)
    k, m = S.shape[:2]
    V = S.reshape(-1, 3)
    F = []
    for i in range(k - 1):
        a = i * m + np.arange(m)
        b = i * m + (np.arange(m) + 1) % m
        F += [np.column_stack([a, b, b + m]), np.column_stack([a, b + m, a + m])]
    _, tri = triangulate_rings([S[0, :, :2]])
    if cap_start:
        F.append(tri[:, ::-1])
    if cap_end:
        F.append(tri + (k - 1) * m)
    return V, np.vstack(F)


def ring_loft(outer, inner):
    """Closed annular solid between levels: outer/inner [(m, 3)] sections (CCW from above), two each
    (bottom, top)."""
    (o0, o1), (i0, i1) = outer, inner
    m, q = len(o0), len(i0)
    V = np.vstack([o0, o1, i0, i1])
    F = []
    a, b = np.arange(m), (np.arange(m) + 1) % m
    F += [np.column_stack([a, b, b + m]), np.column_stack([a, b + m, a + m])]           # outer wall, outward
    a, b = 2 * m + np.arange(q), 2 * m + (np.arange(q) + 1) % q
    F += [np.column_stack([a, b + q, b]), np.column_stack([a, a + q, b + q])]           # inner wall, facing in
    for lvl, up in ((0, False), (1, True)):
        flat, tri = triangulate_rings([(o0, o1)[lvl][:, :2], (i0, i1)[lvl][::-1, :2]])
        idx = np.concatenate([lvl * m + np.arange(m), 2 * m + lvl * q + np.arange(q)[::-1]])
        t = idx[tri]
        F.append(t if up else t[:, ::-1])
    return V, np.vstack(F)


def solid_check(V, F):
    """(closed and consistently wound, signed volume): every edge used once each way; volume > 0
    when the faces point outward."""
    E = np.vstack([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]])
    fwd = {tuple(e) for e in E}
    closed = len(fwd) == len(E) and all((b_, a_) in fwd for a_, b_ in fwd)
    vol = float(np.einsum("ij,ij->i", V[F[:, 0]], np.cross(V[F[:, 1]], V[F[:, 2]])).sum() / 6.0)
    return closed, vol


# --------------------------------------------------------------- the pieces ----

def superellipse(t, a, b, n):
    c, s = np.cos(t), np.sin(t)
    return np.column_stack([a * np.sign(c) * np.abs(c) ** (2 / n), b * np.sign(s) * np.abs(s) ** (2 / n)])


def to_en(xy, centre, bearing):
    eu, ev = frame(bearing)
    return np.asarray(centre) + xy[:, :1] * eu + xy[:, 1:2] * ev


def plinth():
    """The three brick steps: square slabs from below the ground to each tread (true z)."""
    out = []
    for half, z in PLINTH_STEPS:
        sq = box(PLINTH_C[0] - half, PLINTH_C[1] - half, PLINTH_C[0] + half, PLINTH_C[1] + half)
        out.append(("plinth", extrude(sq, (0, 0, 0), (1, 0, 0), (0, 1, 0), PLINTH_GROUND - 0.6, z)))
    return out


def prism():
    """The triangular base: a plate on each face with its oval opening, and a plate on top (z above
    the plinth top)."""
    out = []
    s, (ow, oh, oc) = PRISM_SIDE, PRISM_OPEN
    rho = s / (2 * math.sqrt(3))                     # inradius
    ang = np.linspace(0, 2 * math.pi, 48, endpoint=False)
    hole = Polygon(np.column_stack([ow / 2 * np.cos(ang), oc + oh / 2 * np.sin(ang)]))
    face = box(-s / 2, 0.0, s / 2, BASE_H).difference(hole)
    for k in range(3):
        a = math.radians(SOUTH_FACE + 120 * k)
        nrm = np.array([math.sin(a), math.cos(a), 0.0])
        u = np.array([-nrm[1], nrm[0], 0.0])           # u x up = the outward normal
        out.append(("steel", extrude(face, (*CENTRE, 0.0), u, (0, 0, 1), rho - PLATE, rho)))
    rc = s / math.sqrt(3)
    tri = Polygon([CENTRE + rc * frame(SOUTH_FACE + 180 + 120 * k)[0] for k in range(3)])
    out.append(("steel", extrude(tri, (0, 0, 0), (1, 0, 0), (0, 1, 0), BASE_H - PLATE, BASE_H)))
    return out


def top_piece(n_ring=48, n_end=13, rows=16):
    """The top: a hollow body (plan TOP_PLAN about LONG_AXIS) from BASE_H to TOP, closed by a lid and
    a floor plate, with a great opening through each long face: at height dz from its middle the shell
    keeps only the ends, within TOP_OPEN's half-angle phi(dz) = phi0 (1 - |dz / h|^p)^(1/p) of the
    sides (the hourglass of the photographs)."""
    A, B, n = TOP_PLAN
    phi0, h, p = TOP_OPEN
    zm = (BASE_H + TOP) / 2

    def plan(t, inset=0.0):
        return to_en(superellipse(t, A - inset, B - inset, n), CENTRE, LONG_AXIS)

    def lvl(xy, z):
        return np.column_stack([xy, np.full(len(xy), z)])
    out = []
    t_all = np.linspace(0, 2 * math.pi, n_ring, endpoint=False)
    for z0, z1 in ((BASE_H, zm - h), (zm + h, TOP)):       # full rings under and over the opening
        out.append(("steel", ring_loft((lvl(plan(t_all), z0), lvl(plan(t_all), z1)),
                                       (lvl(plan(t_all, PLATE), z0), lvl(plan(t_all, PLATE), z1)))))
    dz = h * np.cos(np.linspace(math.pi, 0, rows + 1))        # denser near the ends of the opening
    for end in (0.0, math.pi):                                # the two end pieces between them
        secs = []
        for d in dz:
            phi = math.radians(phi0) * max(1 - abs(d / h) ** p, 0.0) ** (1 / p)
            t = end + np.linspace(-(math.pi / 2 - phi), math.pi / 2 - phi, n_end)
            secs.append(lvl(np.vstack([plan(t), plan(t[::-1], PLATE)]), zm + d))
        out.append(("steel", loft(secs)))
    disc = Polygon(plan(t_all))
    out.append(("lid", extrude(disc, (0, 0, 0), (1, 0, 0), (0, 1, 0), TOP - PLATE, TOP)))
    out.append(("steel", extrude(disc, (0, 0, 0), (1, 0, 0), (0, 1, 0), BASE_H, BASE_H + PLATE)))
    return out, disc


# --------------------------------------------------------------- the model ----

def godot(V, ground, k):
    """True e/n/z -> Godot: the plinth is ground (y = E(z)); the sculpture's z is above the plinth top
    and stands at true size on it."""
    y = engine_y(V[:, 2], k) if ground else engine_y(PLINTH_TOP, k) + V[:, 2]
    return np.column_stack([gx(V[:, 0]), y, gz(V[:, 1])])


def colour(kind, Vg, F):
    """Per-face colours: snow on the plinth's treads and the lid's top, brick and steel elsewhere."""
    nrm = np.cross(Vg[F[:, 1]] - Vg[F[:, 0]], Vg[F[:, 2]] - Vg[F[:, 0]])
    up = nrm[:, 1] > 0.6 * np.linalg.norm(nrm, axis=1)
    base = BRICK if kind == "plinth" else CORTEN
    C = np.tile(np.asarray(base, float), (len(F), 1))
    if kind in ("plinth", "lid"):
        C[up] = SNOW
    return C


def run_line():
    runs = run_lines()
    return LineString(np.asarray(runs[RUN]["en"], float)) if RUN in runs else None


def build(b, k, tower_scale):
    """Changing Form and its plinth; returns (drop, info, paths). No building rows replaced."""
    s = float(structure_scale(TOP, tower_scale))
    assert s == 1.0
    parts, checks = [], []
    top, disc = top_piece()
    for kind, (V, F) in plinth() + prism() + top:
        ground = kind == "plinth"
        closed, vol = solid_check(V, F)
        checks.append((kind, closed, vol))
        Vg = godot(V, ground, k)
        C = colour(kind, Vg, F)
        V3 = Vg[F].reshape(-1, 3)
        parts.append((V3, np.arange(len(V3)).reshape(-1, 3), np.repeat(C, 3, axis=0)))
    mesh = merge(parts)
    export_glb({"changing_form-col": mesh}, ASSETS / "changing_form.glb")

    # Plan footprints and the run's clearance.
    rc = PRISM_SIDE / math.sqrt(3)
    base_tri = Polygon([CENTRE + rc * frame(SOUTH_FACE + 180 + 120 * i)[0] for i in range(3)])
    sculpture = base_tri.union(disc)
    half = PLINTH_STEPS[-1][0]
    plinth_sq = box(PLINTH_C[0] - half, PLINTH_C[1] - half, PLINTH_C[0] + half, PLINTH_C[1] + half)
    line = run_line()
    start = Point(line.coords[0]) if line is not None else None
    info = {
        "glb": "res://assets/changing_form.glb", "lidar_check": False,
        "why_not_in_lidar": "It is in the 2021 lidar (23 returns on its lid at 108.72-108.89 m), but at 1.3-1.7 m across "
                            "it is narrower than the 3x3 median surface's window, which keeps only the plinth.",
        "artwork": {"title": "Changing Form", "artist": "Doris Totten Chase", "installed": 1971, "osm_node": ARTWORK_NODE,
                    "material": "Cor-ten (weathering) steel plate", "city_record": "GCK74.048"},
        "faces": int(len(mesh.faces)), "scale": s,
        "built_to": {
            "centre_en": list(CENTRE), "osm_node_en": list(OSM_NODE_EN),
            "osm_node_offset_m": round(Point(OSM_NODE_EN).distance(Point(CENTRE)), 2),
            "height_above_plinth_m": TOP, "lid_m": round(PLINTH_TOP + TOP, 2), "plinth_top_m": PLINTH_TOP,
            "plinth_ground_m": PLINTH_GROUND, "plinth_steps": [{"half_side_m": hs, "tread_m": z} for hs, z in PLINTH_STEPS],
            "base": {"plan": "equilateral triangle", "side_m": PRISM_SIDE, "height_m": BASE_H,
                     "south_face_bearing_deg": SOUTH_FACE, "openings_w_h_m": list(PRISM_OPEN[:2])},
            "top": {"plan": f"superellipse (n={TOP_PLAN[2]:g})", "size_m": [2 * TOP_PLAN[0], 2 * TOP_PLAN[1]],
                    "long_axis_bearing_deg": LONG_AXIS, "height_m": round(TOP - BASE_H, 2),
                    "opening_half_angle_deg": TOP_OPEN[0], "opening_height_m": 2 * TOP_OPEN[1], "lid": "closed"},
            "plate_m": PLATE, "rgb": {"corten": list(CORTEN), "brick": list(BRICK)},
            "estimates": "plate thickness; the base's side and openings and the top's opening (photo, scaled by the lidar "
                         "height); the base's equilateral plan; the colours",
        },
        "published": {"height": "15 ft (4.6 m) (Wikipedia); 16 ft 6 in x 6 ft 3 in x 4 ft 5 in (198 x 75 x 53 in) in the "
                                "City's record, which matches the lidar's 5.02 m from the walk with the plinth"},
        "footprint": {"sculpture_m2": round(sculpture.area, 2),
                      "sculpture_ring_en": [[round(x, 2), round(y, 2)] for x, y in
                                            orient(sculpture.convex_hull.simplify(0.05), 1.0).exterior.coords],
                      "plinth_ring_en": [[round(x, 2), round(y, 2)] for x, y in plinth_sq.exterior.coords]},
        "run_clearance_m": {"run": RUN, "start_en": [round(start.x, 2), round(start.y, 2)],
                            "line_to_sculpture": round(line.distance(sculpture), 2),
                            "line_to_plinth": round(line.distance(plinth_sq), 2),
                            "start_to_sculpture": round(start.distance(sculpture), 2),
                            "start_to_plinth": round(start.distance(plinth_sq), 2)} if line is not None else None,
        "winding": {"solids": len(checks), "closed_and_consistent": int(sum(c for _, c, _ in checks)),
                    "positive_volume": int(sum(v > 0 for _, _, v in checks))},
        "sources": SOURCES,
    }
    return np.zeros(len(b), bool), {"changing_form": info}, [info["glb"]]


SOURCES = [
    "Full-density King County 2021 lidar (USGS 3DEP EPT WA_KingCo_1_2021, public domain): the lid's 23 returns "
    "(108.72-108.89 m NAVD88, extent 1.72 x 1.34 m), returns along the base's south top edge (2.5-2.6 m over the "
    "plinth, bearing 74.3 deg), the plinth's ground returns (top 104.26-104.30 m, the walk round it 103.76-103.81 m)",
    "OSM node 693337510 (tourism=artwork, Changing Form): artist, material cor-ten steel, 16'6 x 6'3 x 4'5, "
    "'a square frame with a circle cut out of the middle stacked on a triangular frame with circles cut out of each side; "
    "the top piece used to rotate, but has since been secured by the artist'",
    "Seattle Office of Arts & Culture, Changing Form, GCK74.048: https://seattlearts.emuseum.com/objects/216/changing-form "
    "(Cor-ten steel, 198 x 75 x 53 in; kinetic top on bearings, later welded)",
    "Wikipedia, 'Changing Form' (https://en.wikipedia.org/wiki/Changing_Form): Doris Totten Chase, steel, 15 ft (4.6 m), "
    "installed 1971, donated by the Kerry family's children",
    "Photo: 'Kerry Park 01.jpg', Joe Mabel, CC BY-SA 4.0, https://commons.wikimedia.org/wiki/File:Kerry_Park_01.jpg "
    "(the two pieces' proportions, the base's faces and openings, the top's hourglass, the brick plinth)",
    "Photo: 'Space Needle Changing Form (3685937471).jpg', Atomic Taco, CC BY-SA 2.0, "
    "https://commons.wikimedia.org/wiki/File:Space_Needle_Changing_Form_(3685937471).jpg (the oval openings, colour)",
    "Photo: 'Kerry Park, circa 1970s (51958765884).jpg', Seattle Municipal Archives, CC BY 2.0, "
    "https://commons.wikimedia.org/wiki/File:Kerry_Park,_circa_1970s_(51958765884).jpg (the top turned with its opening "
    "to the camera, the stepped plinth)",
    "Photo: 'Seattle, September 7, 2024 - 204.jpg', Another Believer, CC BY-SA 4.0, "
    "https://commons.wikimedia.org/wiki/File:Seattle,_September_7,_2024_-_204.jpg (the plinth and lawn)",
]
