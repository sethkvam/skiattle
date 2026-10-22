"""Seattle's four big sports venues (the statues outside them are in statues.py).

Lumen Field, T-Mobile Park, Husky Stadium and Climate Pledge Arena replace the
extruded OSM footprints and lidar tiers that stood in for them. Each venue is cut
from its own lidar surface (data/out/dsm_1m.tif, King County 2021, 3x3 median):

  bowl   the stands over the venue's OSM buildings: the lidar where the sky sees
         it, poles opened out. Where the stands step up more than 8 m going back
         from the pitch, that step is an upper deck's front: the deck keeps its
         lidar top, its fascia overhangs the stands below by the depth the
         venue's section gives, and those stands rake on under it to a wall of
         suites, the void between under the deck's underside. Under each roof,
         where the lidar cannot see, the stands follow the venue's section (lower
         bowl, upper deck) from those it sees at the roof's front edge. Video
         boards stand on legs over the stands. The pitch is flat at its median
         height, painted from its OSM polygons (football lines, or T-Mobile's
         infield, mound and warning track).
  roofs  canopies over open space: connected lidar cells above the venue's roof
         level. The shell's top is the lidar roof with trusses opened out
         (grey opening); trusses and arches are rebuilt as steel along the
         ridges the opening removed, at the width the lidar shows.
  walls  every outline from below ground up to the stands' back, or to the
         roof's underside where a roof covers the edge.

Each part is its own glb with its own stretch: <venue>.glb the bowl, <venue>_roof.glb
the roofs, trusses and Lumen Field's pylon, <venue>_stands.glb the stands under the
roofs (in the manifest under the bowl's "under_roof", not ray-checked: the lidar
sees the roofs there).

Climate Pledge Arena is modelled from outside only (the arena is underground):
the 1962 roof as a shell on the lidar, eaves over a recessed glass wall, and the
A-frame buttresses.

Heights stretch like every other structure (config.structure_scale of each part's
own height: the bowl's stands, or the roofs' top), on a ground plane fitted to the
bare earth under it instead of one uphill height: Godot y = E(G(e, n)) + s (z - G(e, n)),
E = config.engine_y. 64_verify_models.py undoes this mapping to compare the exported
meshes with the lidar.
"""
import math

import geopandas as gpd
import numpy as np
import shapely
from scipy import ndimage
from shapely.geometry import Point, Polygon
from shapely.ops import unary_union

from config import CRS, ORIGIN_E, ORIGIN_N, ROOT, WORK, engine_y, structure_scale
from lidarkit import (NODATA, SNOW, SNOW_SLOPE, WALL_SLOPE, Band, Facade, Patch, cells_over, const, fill_nearest, flat,
                      mapping, osm_site, surface, venue_area, walls)
from meshkit import beam, export_glb, gx, gz, merge, polys
import statues

ASSETS = ROOT / "game" / "assets"
TURF = (58, 112, 62)  # the pitches are cleared of snow
SUITES = (58, 70, 84)  # glass fronts of the suites and concourses at the back of an overhang

# Per venue: OSM site (key, id); roof: lidar height (m NAVD88) that only roofs
# reach, shell depth, grey-opening width that strips trusses (m), whether the
# stripped ridges are steel to rebuild (plated: as wide as the lidar shows them);
# spike_w: grey-opening width that strips light poles from the bowl (wider
# filters shave the stands and scoreboards); under_cap: highest synthetic stand
# under a roof, metres above the pitch; colours (sRGB) from NAIP and photographs.
# section: the stands under the roofs (stand_section); decks: overhanging upper
# decks by their height over the pitch (decks); boards: video boards on their
# legs, a lidar box each (video_board); ring: the bowl takes every lidar cell over
# 4 m on the site (T-Mobile Park's canopy and concourse lie outside its OSM parts).
# Sources: Lumen Field's upper bowl cantilevers 56 ft (17.1 m) over the suite
# level, its end-zone video board is 84 x 24 ft (Ellerbe Becket, BD+C "Nurturing
# the Community", 2002); T-Mobile Park's decks hold 42/12/26 rows and the upper
# deck's front overhangs about 10 m, a sun canopy over its back half (Andrew Clem's
# ballpark profile); Husky Stadium's east video board is 108 ft wide (UW Magazine,
# 2013). Rakes and deck heights are the lidar's where it sees them; the rest of
# the sections, and the board heights, are estimates from photographs.
VENUES = {
    "lumen_field": dict(
        site=("osm_id", "5838734"), pitch="163840038", roof_min=45.0, roof_depth=4.0, open_w=13, spike_w=7, trusses=True,
        under_cap=60.0, seats=(52, 64, 84), inner=(118, 122, 128), roof=(34, 46, 82), under=(168, 172, 178), fascia=(232, 234, 236),
        steel=(236, 238, 240), facade=[(4.0, (150, 148, 142)), (34.0, ("salmon", (196, 124, 104), (44, 48, 56))),
                                       (99.0, (214, 216, 218))],
        field="football", endzone=(14, 36, 76), lip=(30, 34, 40), board=(34, 38, 44),
        section=dict(rake=0.37, lip_x=23.0, lip_z=23.4, upper=0.55, clear=3.0),
        decks=[dict(top=(12.0, 30.0), depth=17.1, lip=2.5)],
        boards=[dict(box=(550230, 5271619, 550262, 5271642), height=7.3, crown=74.0, leg_w=4.0, depth=6.0, to_ground=True),
                dict(box=(550239, 5271410, 550251, 5271424), height=7.0)]),
    "t_mobile_park": dict(
        site=("osm_id", "18550612"), pitch="5729177", roof_min=50.0, roof_depth=9.0, open_w=11, spike_w=7, trusses=True,
        under_cap=12.0, seats=(36, 74, 64), inner=(58, 88, 82), roof=(188, 192, 194), under=(86, 90, 96), fascia=(176, 180, 182),
        steel=(70, 74, 80), facade=[(8.0, (196, 182, 156)), (21.0, ("brick", (150, 72, 54), (40, 44, 48))),
                                    (99.0, ("steel", (52, 86, 80), (30, 36, 40)))],
        field="baseball", ring=True, plated=True, lip=(30, 34, 40), board=(34, 38, 44),
        decks=[dict(top=(30.0, 60.0), depth=30.0, lip=2.0), dict(top=(12.0, 30.0), depth=10.0, lip=2.5)],
        boards=[dict(box=(550183, 5271177, 550236, 5271197), height=12.0, depth=8.0)]),
    "husky_stadium": dict(
        site=("osm_id", "5636648"), pitch="235758229", roof_min=55.0, roof_depth=5.0, open_w=7, spike_w=7, trusses=False,
        under_cap=60.0, seats=(164, 164, 172), inner=(92, 94, 102), roof=(206, 208, 212), under=(150, 152, 160), fascia=(222, 224, 226),
        steel=(56, 58, 64), facade=[(5.0, (176, 176, 170)), (9.0, (75, 46, 131)),
                                    (99.0, ("panels", (56, 58, 64), (190, 190, 186)))],
        field="football", endzone=(75, 46, 131), logo=(75, 46, 131), lip=(75, 46, 131), board=(34, 38, 44),
        section=dict(rake=0.27, lip_x=34.0, lip_z=21.0, upper=0.65, clear=3.0),
        decks=[dict(top=(12.0, 25.0), depth=10.0, lip=2.5)],
        boards=[dict(box=(552524, 5277618, 552552, 5277664), height=11.0)]),
    "climate_pledge_arena": dict(
        site=("osm_way_id", "25123756"), pitch=None, roof_min=None, roof_depth=2.5, open_w=3, trusses=False,
        roof=(204, 204, 200), under=(186, 184, 178), fascia=(226, 226, 222), glass=(46, 60, 72), mullion=(132, 138, 142),
        concrete=(206, 200, 188), eave_inset=6.0),
}


# ---------------------------------------------------------------- rasters ----


# ---------------------------------------------------------------- meshes -----


# ------------------------------------------------------------- the venues ----


def roof_components(P, cfg, zone):
    """Lidar cells above the roof level inside `zone`, opened, kept if > 3000 m2, holes filled."""
    m = (P.dsm > cfg["roof_min"]) & P.mask(zone.buffer(100))
    m = ndimage.binary_opening(m, iterations=3)
    lab, n = ndimage.label(m)
    sizes = ndimage.sum(m, lab, range(1, n + 1))
    touch = ndimage.maximum(P.mask(zone), lab, range(1, n + 1))
    keep = np.isin(lab, 1 + np.nonzero((sizes > 3000) & (touch > 0))[0])
    keep = ndimage.binary_fill_holes(keep)
    return keep


def football_markings(pitch, cfg):
    """Turf, lines, end zones and (Husky) a block W, as disjoint pieces of the OSM pitch."""
    r = pitch.minimum_rotated_rectangle
    c = np.asarray(r.centroid.coords[0])
    pts = np.asarray(r.exterior.coords)[:4]
    e1, e2 = pts[1] - pts[0], pts[2] - pts[1]
    u = e1 if np.linalg.norm(e1) > np.linalg.norm(e2) else e2
    u = u / np.linalg.norm(u)
    v = np.array([-u[1], u[0]])
    yd = 0.9144
    L, W = 60 * yd, 26.667 * yd

    def rect(a0, a1, b0, b1):
        return Polygon([c + u * a0 + v * b0, c + u * a1 + v * b0, c + u * a1 + v * b1, c + u * a0 + v * b1])

    lw = 0.3
    lines = [rect(-L, L, W - 2 * lw, W), rect(-L, L, -W, -W + 2 * lw), rect(-L, -L + 2 * lw, -W, W), rect(L - 2 * lw, L, -W, W)]
    lines += [rect(x * yd - lw / 2, x * yd + lw / 2, -W, W) for x in range(-50, 51, 5)]
    lines += [rect(x * yd - 0.1, x * yd + 0.1, s * (W - 1.5) - 0.3, s * (W - 1.5) + 0.3)
              for x in range(-49, 50) if x % 5 for s in (-1, 1)]               # sideline ticks every yard
    zones = [rect(-L + 2 * lw, -50 * yd - lw / 2, -W + 2 * lw, W - 2 * lw), rect(50 * yd + lw / 2, L - 2 * lw, -W + 2 * lw, W - 2 * lw)]
    pieces = []
    paint = unary_union(lines).intersection(pitch)
    logo = None
    if cfg.get("logo"):
        h, w = 9.0, 12.0     # block W, letter height along the short axis
        xs = np.array([-0.5, -0.31, -0.12, 0.0, 0.12, 0.31, 0.5, 0.36, 0.22, 0.12, 0.0, -0.12, -0.22, -0.36])
        ys = np.array([1.0, 1.0, 0.45, 0.8, 0.45, 1.0, 1.0, 0.0, 0.0, 0.4, 0.05, 0.4, 0.0, 0.0])
        logo = Polygon([c + u * (x * w) + v * ((yv - 0.5) * h) for x, yv in zip(xs, ys)]).buffer(0)
        logo = logo.difference(paint)
        pieces.append((logo, cfg["logo"]))
    zone = unary_union(zones).intersection(pitch).difference(paint)
    turf = pitch.difference(unary_union([paint, zone] + ([logo] if logo is not None else [])))
    pieces += [(turf, TURF), (zone, cfg["endzone"]), (paint, (240, 242, 244))]
    return pieces


def baseball_markings(mp, pitch):
    """T-Mobile Park's OSM field polygons layered grass < warning track < dirt < infield grass < mound,
    with bases, home plate and foul lines placed from the mound (60 ft 6 in to home, 90 ft paths)."""
    def way(i):
        sel = mp[(mp.osm_id == i) | (mp.osm_way_id == i)]
        return sel.geometry.iloc[0]
    track, dirt, grass, mound = way("9083505"), way("158755976"), way("2125411"), way("158756587")
    field = unary_union([pitch, track, dirt, grass, mound])
    m = np.asarray(mound.centroid.coords[0])
    u = np.asarray(pitch.centroid.coords[0]) - m
    u /= np.linalg.norm(u)                    # mound -> centre field
    home = m - u * 18.44
    rot = lambda a: np.array([[math.cos(a), -math.sin(a)], [math.sin(a), math.cos(a)]]) @ u  # noqa: E731
    first, third = rot(-math.pi / 4), rot(math.pi / 4)
    lines = []
    for d in (first, third):
        n = np.array([-d[1], d[0]])
        lines.append(Polygon([home - n * 0.15, home + d * 120 - n * 0.15, home + d * 120 + n * 0.15, home + n * 0.15]))
    bases = [Point(home + first * 27.43).buffer(0.6, cap_style="square"), Point(home + u * 38.8).buffer(0.6, cap_style="square"),
             Point(home + third * 27.43).buffer(0.6, cap_style="square"), Point(home).buffer(0.5)]
    paint = unary_union(lines + bases).intersection(field)
    dirt_rgb = (176, 128, 92)
    layers = [(pitch, TURF), (track, dirt_rgb), (dirt, dirt_rgb), (grass, TURF), (mound, dirt_rgb)]
    pieces, above = [], paint
    for g, rgb in reversed(layers):
        pieces.append((g.difference(above), rgb))
        above = above.union(g)
    pieces.append((paint, (240, 242, 244)))
    return field, pieces, {"home_plate_en": [round(float(x), 1) for x in home],
                           "to_centre_field_deg": round(float(np.degrees(np.arctan2(u[0], u[1])) % 360), 1)}


def ridge_trusses(P, roof_mask, opened, min_len=40.0):
    """Steel trusses along the ridges the grey opening stripped from a roof. Each ridge's cells,
    binned every 6 m along its axis, give the top chord (90th-percentile lidar height) and its
    width (the cells' spread across the axis); the bottom chord sits on the roof. Each bin also
    gives the truss's half width at the top (its cells within 1.5 m of the top) and at the roof.
    Returns [(chord points (m, 3) e/n/z, half width, unit vector across the axis,
    per-bin half widths (m, 2) at the top and at the roof)]."""
    ridge = ndimage.binary_dilation(roof_mask, iterations=3) & (P.dsm - opened > 3.0)
    ridge = ndimage.binary_opening(ridge, iterations=1)
    lab, n = ndimage.label(ridge, structure=np.ones((3, 3)))
    E, N = P.centres()
    out = []
    for k in range(1, n + 1):
        sel = lab == k
        pts = np.column_stack([E[sel], N[sel]])
        c = pts.mean(0)
        w, vec = np.linalg.eigh(np.cov((pts - c).T))
        ax, across = vec[:, 1], vec[:, 0]
        t, u = (pts - c) @ ax, (pts - c) @ across
        if t.max() - t.min() < min_len:
            continue
        z = P.dsm[sel]
        bins = np.arange(t.min(), t.max() + 6, 6.0)
        chord, widths, halves = [], [], []
        for t0 in bins[:-1]:
            m = (t >= t0) & (t < t0 + 6)
            if m.sum() < 3:
                continue
            p = pts[m].mean(0)
            zt = float(np.percentile(z[m], 90))
            chord.append((p[0], p[1], zt))
            widths.append(np.percentile(u[m], 90) - np.percentile(u[m], 10))
            uc, hi = u - float(np.median(u[m])), m & (z > zt - 1.5)
            halves.append((max(0.7, (np.percentile(uc[hi], 90) - np.percentile(uc[hi], 10)) / 2),
                           max(0.7, (uc[m].max() - uc[m].min()) / 2)))
        if len(chord) >= 3:
            out.append((np.array(chord), max(0.7, float(np.median(widths)) / 2), across, np.array(halves)))
    return out


def truss_parts(trusses, P, opened, y, rgb, chord_w=1.2, web_w=0.6, plated=False):
    """Trusses as the lidar sees them: a flat top chord the measured width, over a planar truss
    (bottom chord, verticals, alternating diagonals) on each side, tied across at the bottom.
    plated: each bay is as wide as the lidar shows it at the top and at the roof, its top and
    leaning sides plated (T-Mobile Park's deep trusses read 4 m wide at the top, up to 8 m at
    the roof)."""
    parts = []
    dark = np.array(rgb, float) * 0.6

    def add(p0, p1, w, depth=None):
        if np.linalg.norm(p1 - p0) > 0.5:
            V, F = beam(p0, p1, w, depth)
            parts.append((V, F, np.tile(rgb, (len(V), 1))))

    def plate(q, out, c0, c1):       # a quad as two triangles facing `out`
        for tri, c in (([0, 1, 2], c0), ([0, 2, 3], c1)):
            V = np.asarray(q)[tri]
            if np.cross(V[1] - V[0], V[2] - V[0]) @ out < 0:
                V = V[::-1]
            parts.append((V, np.array([[0, 1, 2]]), np.tile(c, (3, 1))))
    for ch, hw, across, halves in trusses:
        e, n = ch[:, 0], ch[:, 1]
        ht, hb = halves.T if plated else (np.full(len(ch), hw), np.full(len(ch), hw))
        if not plated:
            crown = np.column_stack([gx(e), y(e, n, ch[:, 2]) - chord_w / 2, gz(n)])
            for i in range(len(ch) - 1):
                add(crown[i], crown[i + 1], 2 * hw, chord_w)
        bots, lids = [], []
        for s in (-1, 1):
            es, ns = e + across[0] * ht * s, n + across[1] * ht * s
            eb, nb = e + across[0] * hb * s, n + across[1] * hb * s
            top = np.column_stack([gx(es), y(es, ns, ch[:, 2]) - chord_w, gz(ns)])
            bot = np.column_stack([gx(eb), y(eb, nb, P.sample(opened, eb, nb) + 0.3), gz(nb)])
            lid = np.column_stack([gx(es), y(es, ns, ch[:, 2]), gz(ns)])
            for i in range(len(ch) - 1):
                add(bot[i], bot[i + 1], chord_w)
                add(top[i], bot[i], web_w)
                add(top[i], bot[i + 1], web_w) if i % 2 == 0 else add(bot[i], top[i + 1], web_w)
                if plated:
                    plate([lid[i], lid[i + 1], bot[i + 1], bot[i]], [across[0] * s, 0.0, -across[1] * s], rgb, dark)
            add(top[-1], bot[-1], web_w)
            bots.append(bot)
            lids.append(lid)
        if plated:
            for i in range(len(ch) - 1):
                plate([lids[0][i], lids[0][i + 1], lids[1][i + 1], lids[1][i]], [0.0, 1.0, 0.0], rgb, rgb)
        for a, b in zip(*bots):
            add(a, b, web_w)
    return parts


def runway_supports(stack, site, P, roof_bottom, y, ybot, rgb, spacing=22.0):
    """T-Mobile's parked roof rides on two runways over the BNSF tracks: a girder under each
    end of the stack (its short sides) carried by braced column pairs, where it lies beyond the
    ballpark."""
    r = np.asarray(stack.minimum_rotated_rectangle.exterior.coords)[:4]
    sides = [(r[i], r[(i + 1) % 4]) for i in range(4)]
    sides.sort(key=lambda s: np.linalg.norm(s[1] - s[0]))
    parts = []
    inner = stack.centroid
    for a, b in sides[:2]:
        d = b - a
        L = np.linalg.norm(d)
        d /= L
        nrm = np.array([-d[1], d[0]])
        if Point(*(a + b) / 2 + nrm * 5).distance(inner) > Point(*(a + b) / 2 - nrm * 5).distance(inner):
            nrm = -nrm                                   # inward, so columns stand under the roof edge
        ts = np.arange(spacing / 2, L, spacing)
        cols = [a + d * t + nrm * 8.0 for t in ts]          # the rectangle overhangs the roof's ragged ends
        cols = [p for p in cols if stack.buffer(-3).contains(Point(*p)) and not site.buffer(2).contains(Point(*p))]
        tops = []
        for p in cols:
            yt = y(p[0], p[1], P.sample(roof_bottom, p[0], p[1]))
            for off in (-2.5, 2.5):
                q = p + nrm * off
                V, F = beam([gx(q[0]), ybot, gz(q[1])], [gx(q[0]), float(yt), gz(q[1])], 2.0)
                parts.append((V, F, np.tile(rgb, (len(V), 1))))
            tops.append((p, float(yt)))
        for (p0, y0), (p1, y1) in zip(tops[:-1], tops[1:]):    # girder and X bracing between bents
            V, F = beam([gx(p0[0]), y0 - 1.5, gz(p0[1])], [gx(p1[0]), y1 - 1.5, gz(p1[1])], 3.0)
            parts.append((V, F, np.tile(rgb, (len(V), 1))))
            for f0, f1 in ((0.15, 0.85), (0.85, 0.15)):
                ya, yb_ = ybot + (y0 - ybot) * f0, ybot + (y1 - ybot) * f1
                V, F = beam([gx(p0[0]), ya, gz(p0[1])], [gx(p1[0]), yb_, gz(p1[1])], 0.8)
                parts.append((V, F, np.tile(rgb, (len(V), 1))))
    return parts


def a_frames(outline, P, roof_top, depth, y, ybot, rgb, ground):
    """Climate Pledge Arena's 1962 A-frame buttresses, where a roof ridge meets the eave in the
    middle of a side: two concrete legs spread 9 m each way along the facade and a tie at 45 %
    height. Sides whose eave stands under 9 m (the low south atrium) carry none."""
    parts = []
    r = np.asarray(outline.minimum_rotated_rectangle.exterior.coords)[:4]
    c = np.asarray(outline.centroid.coords[0])
    for i in range(4):
        a, b = r[i], r[(i + 1) % 4]
        d = (b - a) / np.linalg.norm(b - a)
        out = (a + b) / 2 - c
        out /= np.linalg.norm(out)
        line = c + np.outer(np.arange(0, 120, 0.5), out)              # centre -> eave along the ridge
        inside = shapely.contains_xy(outline, line[:, 0], line[:, 1])
        apex = line[np.nonzero(inside)[0].max()]
        za = float(P.sample(roof_top, apex[0], apex[1]))
        if za - float(ground(*apex)) < 9.0:
            continue
        top = np.array([gx(apex[0]), float(y(apex[0], apex[1], za - depth)), gz(apex[1])])
        feet = [apex + d * 9.0 * s + out * 1.0 for s in (-1, 1)]
        feet = [np.array([gx(f[0]), ybot, gz(f[1])]) for f in feet]
        for f in feet:
            V, F = beam(f, top, 2.4)
            parts.append((V, F, np.tile(rgb, (len(V), 1))))
        p0, p1 = (feet[0] + (top - feet[0]) * 0.45), (feet[1] + (top - feet[1]) * 0.45)
        V, F = beam(p0, p1, 1.6)
        parts.append((V, F, np.tile(rgb, (len(V), 1))))
    return parts


def part_mapping(G, k, tower_scale, height):
    """Stretch s and Godot y(e, n, z) of one part of a venue (the bowl, the roofs) whose top stands
    `height` m over the ground plane G: each part stretches by structure_scale of its own height."""
    s = float(structure_scale(height, tower_scale))

    def y(e, n, z):
        g = G(e, n)
        return engine_y(g, k) + s * (np.asarray(z) - g)
    return s, y


def stand_section(Z, cover, seen, x, z_field, roof_bot, sec):
    """Stands under a roof (the lidar sees only the roof) from the venue's section, as the sky would
    see them without the roof. From the rows the lidar sees at the roof's front edge the lower bowl
    rakes up at sec["rake"] to the upper deck's front, sec["lip_x"] m behind the stands' front and
    sec["lip_z"] m over the pitch; the upper deck rakes up at sec["upper"] until it is sec["clear"]
    m under the roof. Where the lidar sees the upper deck at the edge it rakes on from there.
    x: metres behind the stands' front edge."""
    _, near = ndimage.distance_transform_edt(~seen, return_indices=True)
    z_in, x_in = Z[tuple(near)], x[tuple(near)]
    run = np.maximum(x - x_in, 0.0)
    lip = z_field + sec["lip_z"]
    on_upper = z_in >= lip - 3.0
    upper = np.where(on_upper, z_in + sec["upper"] * run, lip + sec["upper"] * np.maximum(x - sec["lip_x"], 0.0))
    lower = np.minimum(z_in + sec["rake"] * run, lip - 8.0)
    z = np.where(on_upper | (x >= sec["lip_x"]), upper, lower)
    return np.where(cover, np.maximum(np.minimum(z, roof_bot - sec["clear"]), z_field), Z)


def decks(Z, ok, x, z_field, specs, step=8.0):
    """Upper decks whose front overhangs the deck below. A front is where the stands rise more than
    `step` m within 5 m going away from the pitch (x: metres behind the stands' front); the spec whose
    "top" range holds the deck's height over the pitch gives how far it reaches back over the deck
    below ("depth") and its depth under the seats ("lip"). Returns rasters: the fronts, the upper
    decks (to depth + 6 m behind a front), their overhangs, the deck tops kept sharp to the front,
    the stands with the lower deck raked on under each overhang, and the decks' underside."""
    gr, gc = np.gradient(x)
    norm = np.hypot(gr, gc) + 1e-9
    R, C = np.mgrid[0:Z.shape[0], 0:Z.shape[1]].astype(float)

    def at(t):                       # Z t m away from the pitch
        return ndimage.map_coordinates(Z, [R + t * gr / norm, C + t * gc / norm], order=1, mode="nearest")
    za, zb, zr = at(-2.5), at(2.5), at(-8.5)
    front = ok & (zb - za >= step) & (x > 2.0)
    depth, lip = np.zeros(Z.shape), np.zeros(Z.shape)
    for sp in specs:
        m = front & (zb - z_field >= sp["top"][0]) & (zb - z_field < sp["top"][1]) & (depth == 0)
        depth[m], lip[m] = sp["depth"], sp["lip"]
    front &= depth > 0
    if not front.any():
        return None
    d, near = ndimage.distance_transform_edt(~front, return_indices=True)
    f = tuple(near)
    up = ok & (Z >= (za + zb)[f] / 2) & (d <= depth[f] + 6.0) & (x >= x[f] - 1.0)
    up = ndimage.binary_opening(up, iterations=1)
    over = up & (d <= depth[f])
    core = up & ~ndimage.binary_dilation(front, iterations=2)
    top = np.where(up & ~core, np.maximum(Z, fill_nearest(Z, core | ~up)), Z)
    soffit = top - lip[f]
    rake = np.clip((za - zr)[f] / 6.0, 0.0, 0.8)
    lower = np.minimum(za[f] + rake * (d + 2.5), soffit - 2.5)
    stands = np.where(over, lower, np.where(~up & (d <= 3.0), np.minimum(Z, za[f] + rake * (2.5 - d)), Z))
    return dict(front=front, up=up, over=over, top=top, stands=stands, soffit=soffit)


def board_cells(P, under, box, crown=None):
    """The lidar cells of a video board in `box` (e0, n0, e1, n1): those rising over 4 m above `under`
    (the stands or ground round the box). Returns (cells, the minimum rotated rectangle of the board
    itself (its cells within 4 m of its top, under a crown), the stands or ground carried in under it)."""
    box_m = P.mask(shapely.box(*box))
    base = fill_nearest(under, ndimage.binary_dilation(box_m, iterations=6) & ~box_m)
    cells = ndimage.binary_opening(box_m & (P.dsm - base > 4.0), iterations=1)
    lab, n = ndimage.label(cells)
    cells = lab == 1 + int(np.argmax(ndimage.sum(cells, lab, range(1, n + 1))))
    low = cells & (P.dsm < (crown or 1e9))
    face = low & (P.dsm > np.percentile(P.dsm[low], 90) - 4.0)          # the board itself, not its frame
    rect = unary_union(P.polygons(face, simplify=0.5)).minimum_rotated_rectangle
    return cells, rect, base


def video_board(P, cells, rect, height, y, foot, rgb, steel, leg_w=1.6, crown=None, depth=4.0):
    """A video board on its supports: the long axis of `rect`, from the lidar top over `cells` down
    `height` m, at most `depth` m deep (the lidar blurs a board's depth over 8-12 m); a steel leg at
    each end carries it from foot(e, n) (Godot y), tied by a girder under the board and X bracing.
    crown: the true height (m) above which the lidar cells are a crown on the board (Lumen Field's
    pylon). Returns (parts, info)."""
    top = float(np.percentile(P.dsm[cells & (P.dsm < (crown or 1e9))], 90))
    r = np.asarray(rect.exterior.coords)[:4]
    sides = sorted([(r[i], r[(i + 1) % 4]) for i in range(4)], key=lambda s_: -np.linalg.norm(s_[1] - s_[0]))
    a, b_ = sides[0]
    width, thick = np.linalg.norm(b_ - a), min(depth, np.linalg.norm(sides[2][1] - sides[2][0]))
    u = (b_ - a) / width
    v = np.array([-u[1], u[0]])
    c = np.asarray(rect.centroid.coords[0])
    rect = Polygon([c + u * i * width / 2 + v * j * thick / 2 for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
    bottom = top - height
    parts = []
    T = cells_over(rect, 1.0)
    parts.append(surface(T, np.full(T.shape[:2], top), y, const(SNOW)))
    parts.append(surface(T, np.full(T.shape[:2], bottom), y, const(rgb), down=True))
    parts += walls(rect, lambda e, n: y(e, n, np.full(np.shape(e), bottom)),
                   lambda e, n: y(e, n, np.full(np.shape(e), top)), Band(rgb), step=1.0)
    legs = []
    for t in (-1, 1):
        p = c + u * t * (width / 2 - leg_w)
        y0, y1 = float(foot(p[0], p[1])), float(y(p[0], p[1], bottom))
        V, F = beam([gx(p[0]), y0, gz(p[1])], [gx(p[0]), y1 + 0.5, gz(p[1])], leg_w, min(leg_w, thick))
        parts.append((V, F, np.tile(steel, (len(V), 1))))
        legs.append((p, y0, y1))
    (p0, a0, b0), (p1, a1, b1) = legs
    for f0, f1 in ((0.15, 0.95), (0.95, 0.15)):
        V, F = beam([gx(p0[0]), a0 + (b0 - a0) * f0, gz(p0[1])], [gx(p1[0]), a1 + (b1 - a1) * f1, gz(p1[1])], 0.6)
        parts.append((V, F, np.tile(steel, (len(V), 1))))
    V, F = beam([gx(p0[0]), b0 - 0.6, gz(p0[1])], [gx(p1[0]), b1 - 0.6, gz(p1[1])], 1.2)
    parts.append((V, F, np.tile(steel, (len(V), 1))))
    if crown is not None and (cells & (P.dsm >= crown)).sum() >= 4:
        cm = cells & (P.dsm >= crown)
        cp = unary_union(P.polygons(cm, simplify=0.5)).minimum_rotated_rectangle
        ct = float(np.percentile(P.dsm[cm], 90))
        T = cells_over(cp, 1.0)
        parts.append(surface(T, np.full(T.shape[:2], ct), y, const(SNOW)))
        parts += walls(cp, lambda e, n: y(e, n, np.full(np.shape(e), top)),
                       lambda e, n: y(e, n, np.full(np.shape(e), ct)), Band(steel), step=1.0)
    info = {"width_m": round(width, 1), "depth_m": round(thick, 1), "top_m": round(top, 1),
            "board_height_m": height, "centre_en": [round(float(q), 1) for q in c]}
    return parts, info


def split_parts(parts, inside):
    """Mesh parts split by face centroid: (the faces where inside(e, n), the rest)."""
    a, b_ = [], []
    for p in parts:
        if p is None:
            continue
        V, F, Cl = p
        cen = V[F].mean(1)
        m = np.asarray(inside(cen[:, 0] + ORIGIN_E, ORIGIN_N - cen[:, 2]), bool)
        for sel, out in ((m, a), (~m, b_)):
            if sel.any():
                used, inv = np.unique(F[sel], return_inverse=True)
                out.append((V[used], inv.reshape(-1, 3), np.asarray(Cl)[used]))
    return a, b_


def build_venue(name, cfg, b, mp, k, tower_scale):
    site = osm_site(mp, *cfg["site"])
    P0 = Patch(site.buffer(120).bounds)
    roofs_m = roof_components(P0, cfg, site) if cfg["roof_min"] else np.zeros(P0.shape, bool)
    roof_polys = P0.polygons(roofs_m, simplify=1.0, min_area=1000)
    hit, area = venue_area(b, site, roof_polys)
    pitch = None
    if cfg["pitch"]:
        pitch = osm_site(mp, "osm_way_id" if cfg["field"] == "football" else "osm_id", cfg["pitch"])
    P = Patch(unary_union([area] + roof_polys + ([site] if cfg.get("ring") else [])).bounds)
    roof_m = P.mask(roof_polys)
    G, s, y, ybot, gmax = mapping(P, area, k, tower_scale)
    info = {"scale": s, "ground_plane": G.plane, "top_m": round(gmax, 1), "replaced_buildings": int(hit.sum())}
    parts = []

    if name == "climate_pledge_arena":
        return {name: build_arena(cfg, P, area, y, ybot, G, info)}, area, hit, {name: info}

    # Field and its paint.
    if cfg["field"] == "baseball":
        field, pieces, extra = baseball_markings(mp, pitch)
        info.update(extra)
    else:
        field, pieces = pitch, football_markings(pitch, cfg)
    fm = P.mask(field)
    z_field = float(np.median(P.dsm[ndimage.binary_erosion(fm, iterations=3)]))
    info["pitch_m"] = round(z_field, 2)

    # Roof shells: lidar top with trusses opened out. Cells off the roof take the nearest roof
    # height first, so the opening does not sag the roof's edges toward the ground.
    w = cfg["open_w"]
    opened = ndimage.grey_opening(fill_nearest(P.dsm, roof_m & (P.dsm > cfg["roof_min"])), size=(w, w))
    roof_top = opened
    roof_bot = roof_top - cfg["roof_depth"]

    # Bowl heights: the lidar with spikes narrower than spike_w (light towers, poles) opened out, the
    # flat pitch (and 2 m round it), and under each roof the stands from the venue's section (or a
    # ramp from the stands the lidar sees at the roof's front edge up to 3 m under the roof at the
    # venue's back wall). Video boards are cut out of the bowl and stand on legs over it.
    bowl_area = area.intersection(site.buffer(1)) if name == "t_mobile_park" else area   # rails run on over the tracks
    if cfg.get("ring"):
        old = P.mask(bowl_area)
        m = P.mask(site.buffer(1)) & (P.dsm - P.dem > 4.0) & ~roof_m
        lab, _ = ndimage.label(ndimage.binary_opening(m, iterations=2))
        m = ndimage.binary_erosion(np.isin(lab, np.setdiff1d(np.unique(lab[old]), [0])), iterations=2) | old
        bowl_area = unary_union(P.polygons(m, simplify=1.0, min_area=50)).intersection(site.buffer(1))  # lidar blurs 2 m
    bowl = P.mask(bowl_area)
    dist = ndimage.distance_transform_edt(~fm)
    cover = ndimage.binary_dilation(roof_m, iterations=2) & bowl
    Z = ndimage.grey_opening(fill_nearest(P.dsm, bowl), size=(cfg["spike_w"],) * 2)
    under = np.where(bowl, Z, P.dem)
    boards = []
    for bd in cfg.get("boards", []):
        cells, rect, base = board_cells(P, under, bd["box"], bd.get("crown"))
        Z = np.where(P.mask(rect.buffer(1.5)) & bowl, np.minimum(Z, base), Z)
        boards.append((bd, cells, rect, base))
    seen = bowl & ~cover
    x = ndimage.distance_transform_edt(~(fm | (~bowl & (dist < 30))))     # metres behind the stands' front
    if cfg.get("section"):
        Z = stand_section(Z, cover, seen, x, z_field, roof_bot, cfg["section"])
    else:
        d_in, near = ndimage.distance_transform_edt(~seen, return_indices=True)
        d_out = ndimage.distance_transform_edt(bowl)
        z_in = Z[tuple(near)]
        synth = z_in + d_in / (d_in + d_out + 1e-6) * (roof_bot - 3.0 - z_in)
        synth = np.minimum(np.maximum(synth, z_in), z_field + cfg["under_cap"])
        Z[cover] = synth[cover]
    Z[ndimage.binary_dilation(fm, iterations=2)] = z_field
    Zf = fill_nearest(Z, P.mask(bowl_area.buffer(-0.5)))
    under_rise = (Zf - z_field)[cover]
    info["under_roof_stands_top_m"] = round(float(np.percentile(under_rise, 95)), 1) if under_rise.size else None

    # Each part stretches by its own height: the bowl by its stands' top (seen, or under a roof),
    # the roofs, their trusses and a pylon by the roofs' lidar top.
    g0 = float(G(*np.asarray(area.centroid.coords[0])))
    bowl_top = float(np.percentile(Zf[bowl], 99.5))
    s, y = part_mapping(G, k, tower_scale, bowl_top - g0)
    roof_top_m = float(np.percentile(P.dsm[roof_m], 99.5)) if roof_m.any() else bowl_top
    s_r, y_r = part_mapping(G, k, tower_scale, roof_top_m - g0)
    info.update(scale=s, top_m=round(bowl_top, 1))

    # Upper decks: the deck's top is the lidar; its front (fascia) overhangs the stands below, which
    # rake on under it to a wall of suites, the void between under the deck's underside.
    D = decks(Zf, bowl & ~ndimage.binary_dilation(fm, iterations=3), x, z_field, cfg.get("decks", []))
    up = D["up"] if D else np.zeros(P.shape, bool)
    over = D["over"] if D else up
    lower = fill_nearest(D["stands"], ~(up & ~over)) if D else Zf      # the stands, on under the overhangs
    deck_top = fill_nearest(D["top"], up) if D else Zf
    soffit = fill_nearest(D["soffit"], over) if D else Zf
    roofed = (cover | over).astype(float)

    def bowl_colour(e, n, z, slope):
        """Snow on open flats, turf round the pitch, seats on the rakes (dusted where open, plain under
        roofs and decks), walls steep."""
        under_ = P.sample(roofed, e, n) > 0.5
        seats = np.array(cfg["seats"], float)
        c = np.where((slope < SNOW_SLOPE)[:, None], np.array(SNOW, float), 0.75 * seats + 0.25 * np.array(SNOW, float))
        c = np.where(((slope < SNOW_SLOPE) & (z - z_field < 0.8) & (P.sample(dist, e, n) < 15))[:, None],
                     np.array(TURF, float), c)
        c = np.where(((slope < WALL_SLOPE) & under_)[:, None], seats, c)
        return np.where((slope >= WALL_SLOPE)[:, None], np.array(cfg["inner"], float), c)

    stands = bowl_area.difference(field)
    up_p = unary_union(P.polygons(up, simplify=0.5, min_area=8)).intersection(stands) if up.any() else Polygon()
    over_p = unary_union(P.polygons(over, simplify=0.5, min_area=8)).intersection(up_p) if up.any() else Polygon()
    solid_p = up_p.difference(over_p)
    deck = []
    for g, Zs, colour, down in ((stands.difference(solid_p), lower, bowl_colour, False),
                                (up_p, deck_top, bowl_colour, False), (over_p, soffit, const(cfg["under"]), True)):
        for p in polys(g):
            T = cells_over(p)
            deck.append(surface(T, P.sample(Zs, T[..., 0], T[..., 1]), y, colour, down=down))
    if up.any():
        inside = ndimage.binary_erosion(bowl, iterations=2).astype(float)
        fronts = ndimage.binary_dilation(D["front"], iterations=2).astype(float)
        behind = ndimage.binary_dilation(over, iterations=2).astype(float)

        def lip_bottom(e, n):          # the deck's front stops at its underside; its sides close down
            t = y(e, n, P.sample(deck_top, e, n))
            b_ = np.where(P.sample(fronts, e, n) > 0.3, y(e, n, P.sample(soffit, e, n)), y(e, n, P.sample(lower, e, n)))
            return np.where(P.sample(inside, e, n) > 0.5, np.minimum(b_, t), t)

        def suites_bottom(e, n):       # the wall at the back of each overhang, from the stands to the underside
            t = y(e, n, P.sample(soffit, e, n))
            return np.where((P.sample(behind, e, n) > 0.3) & (P.sample(inside, e, n) > 0.5),
                            np.minimum(y(e, n, P.sample(lower, e, n)), t), t)
        for p in polys(up_p):
            deck += walls(p, lip_bottom, lambda e, n: y(e, n, P.sample(deck_top, e, n)), Band(cfg["lip"]))
        for p in polys(solid_p):
            deck += walls(p, suites_bottom, lambda e, n: y(e, n, P.sample(soffit, e, n)), Band(SUITES))
        info["overhang_m2"] = int(over.sum())
    hidden, deck = split_parts(deck, lambda e, n: P.sample(cover.astype(float), e, n) > 0.5)   # under the roofs
    parts += deck
    for g, rgb in pieces:
        for p in polys(g):
            parts.append(flat(p, y, z_field, rgb))
    facade = Facade(cfg["facade"], y, G)

    rim = ndimage.maximum_filter(np.where(up, deck_top, Zf), size=9)   # the outer wall rises to the stands' back within 4 m
    roofed_edge = (ndimage.binary_dilation(roof_m, iterations=4) & ndimage.binary_dilation(cover, iterations=4)).astype(float)
    if name == "t_mobile_park":       # the parked roof rides its runways, clear of the stands
        roofed_edge[:] = 0.0

    def wall_top(e, n):
        t = y(e, n, P.sample(rim, e, n))
        under_ = P.sample(roofed_edge, e, n) > 0.3
        return np.where(under_, np.maximum(t, y_r(e, n, P.sample(roof_bot, e, n))), t)
    for p in polys(bowl_area):
        parts += walls(p, lambda e, n: np.full(np.shape(e), ybot), wall_top, facade)

    def back_bottom(e, n):           # under a roof the back wall's inner face rises from the stands to it
        t = y_r(e, n, P.sample(roof_bot, e, n))
        return np.where(P.sample(roofed_edge, e, n) > 0.3, np.minimum(y(e, n, P.sample(rim, e, n)), t), t)
    outside = Polygon(shapely.box(*bowl_area.buffer(20).bounds).exterior, [p.exterior for p in polys(bowl_area.buffer(-0.3))])
    hidden += walls(outside, back_bottom, lambda e, n: y_r(e, n, P.sample(roof_bot, e, n)), Band(cfg["inner"]))

    # Video boards on their legs (a pylon's board and crown stretch with the roofs).
    rparts, info["boards"] = [], []
    for bd, cells, rect, base in boards:
        yy = y_r if bd.get("crown") else y
        foot = (lambda e, n: ybot) if bd.get("to_ground") else (lambda e, n, yy=yy, base=base: yy(e, n, P.sample(base, e, n)))
        bp, bi = video_board(P, cells, rect, bd["height"], yy, foot, cfg["board"], cfg["steel"],
                             leg_w=bd.get("leg_w", 1.6), crown=bd.get("crown"), depth=bd.get("depth", 4.0))
        (rparts if bd.get("crown") else parts).extend(bp)
        info["boards"].append(bi)

    # Roofs.
    def roof_colour(e, n, z, slope):
        return np.where((slope < 40.0)[:, None], np.array(SNOW, float), np.array(cfg["roof"], float))
    for p in roof_polys:
        T = cells_over(p)
        zt = P.sample(roof_top, T[..., 0], T[..., 1])
        rparts.append(surface(T, zt, y_r, roof_colour))
        rparts.append(surface(T, zt - cfg["roof_depth"], y_r, const(cfg["under"]), down=True))
        rparts += walls(p, lambda e, n: y_r(e, n, P.sample(roof_bot, e, n)),
                        lambda e, n: y_r(e, n, P.sample(roof_top, e, n)), Band(cfg["fascia"]))
    if cfg["trusses"]:
        trusses = ridge_trusses(P, roof_m, opened)
        rparts += truss_parts(trusses, P, opened, y_r, cfg["steel"], plated=cfg.get("plated", False))
        info["truss_widths_m"] = [round(2 * hw, 1) for _, hw, _, _ in trusses]
    if name == "t_mobile_park":
        for p in roof_polys:
            rparts += runway_supports(p, site, P, roof_bot, y_r, ybot, cfg["steel"])
    info["roofs"] = len(roof_polys)
    info["roof_area_m2"] = [round(p.area) for p in roof_polys]
    info["under_roof"] = {"glb": f"res://assets/{name}_stands.glb", "lidar_check": False, "scale": s,
                          "ground_plane": G.plane, "why_not_in_lidar": "the stands under the roofs; the lidar sees the roofs"}
    meshes = {name: merge(parts), f"{name}_roof": merge(rparts), f"{name}_stands": merge(hidden)}
    infos = {name: info, f"{name}_roof": {"scale": s_r, "ground_plane": G.plane, "top_m": round(roof_top_m, 1),
                                          "part_of": name}}
    return meshes, area, hit, infos


def build_arena(cfg, P, outline, y, ybot, G, info):
    """Climate Pledge Arena from outside: the 1962 roof as a shell on the lidar (eaves overhang
    a glass wall set 6 m in), the lantern at its peak, and the A-frame buttresses."""
    parts = []
    m = P.mask(outline)
    top = fill_nearest(np.where(m, P.dsm, 0.0), m)
    d = cfg["roof_depth"]

    def roof_colour(e, n, z, slope):
        return np.where((slope < 40.0)[:, None], np.array(SNOW, float), np.array(cfg["roof"], float))
    T = cells_over(outline)
    zt = P.sample(top, T[..., 0], T[..., 1])
    parts.append(surface(T, zt, y, roof_colour))
    parts.append(surface(T, zt - d, y, const(cfg["under"]), down=True))
    parts += walls(outline, lambda e, n: y(e, n, P.sample(top, e, n) - d), lambda e, n: y(e, n, P.sample(top, e, n)),
                   Band(cfg["fascia"]))
    core = outline.buffer(-cfg["eave_inset"], join_style="mitre")
    glass = Facade([(99.0, ("glass", cfg["mullion"], cfg["glass"]))], y, G)
    for p in polys(core):
        parts += walls(p, lambda e, n: np.full(np.shape(e), ybot), lambda e, n: y(e, n, P.sample(top, e, n) - d), glass)
    frames = a_frames(outline, P, top, d, y, ybot, cfg["concrete"], G)
    parts += frames
    info["eave_inset_m"] = cfg["eave_inset"]
    info["a_frames"] = len(frames) // 3
    return merge(parts)


# ---------------------------------------------------------------- entry ------

# The 2021 lidar caught Climate Pledge Arena's West Plaza as a construction pit about 6 m deep
# (the arena reopened in October 2021). The Lenny Wilkens and Sue Bird statues (2025) stand on
# the finished plaza, level with the ground round it in the unveiling photographs.
WEST_PLAZA_STATUES = ("14190008025", "13083289888")


def terrain_fills():
    """[(polygon, true height m)] where the export levels the terrain the lidar predates: the West
    Plaza pit (bare earth over 2 m under the plaza round it, reaching the statues), filled to the
    median bare earth 3-10 m outside it."""
    pts = gpd.read_file(WORK / "osm.gpkg", layer="points", columns=["osm_id"]).to_crs(CRS)
    pts = pts[pts.osm_id.isin(WEST_PLAZA_STATUES)].geometry
    c = unary_union(list(pts)).centroid
    P = Patch(c.buffer(60).bounds, pad=0)
    level0 = float(np.median(P.dem[P.dem != NODATA]))
    lab, _ = ndimage.label(P.dem < level0 - 2.0)
    i, j = P.ij(np.array([q.x for q in pts]), np.array([q.y for q in pts]))
    ids = {int(lab[int(a), int(b_)]) for a, b_ in zip(i, j)} - {0}
    assert ids, "the West Plaza statues are not in the lidar pit"
    pit = unary_union(P.polygons(np.isin(lab, list(ids)), simplify=0.5)).buffer(1.5)
    ring = P.mask(pit.buffer(10)) & ~P.mask(pit.buffer(3)) & (P.dem != NODATA)
    return [(pit, float(np.median(P.dem[ring])))]


def export_parts(meshes, info, paths):
    """One glb per part, each with its own stretch: <venue>.glb (the bowl), <venue>_roof.glb (roofs,
    trusses, a pylon) and <venue>_stands.glb (the stands under the roofs, which the lidar cannot see;
    listed under the bowl as "under_roof", outside the ray check)."""
    for part, mesh in meshes.items():
        venue = part[:-len("_stands")] if part.endswith("_stands") else None
        entry = info[venue].get("under_roof") if venue else info.get(part)
        if mesh is None or not len(mesh.faces):
            info[venue].pop("under_roof", None) if venue else info.pop(part, None)
            continue
        export_glb({f"{part}-col": mesh}, ASSETS / f"{part}.glb")
        paths.append(f"res://assets/{part}.glb")
        entry["faces"] = int(len(mesh.faces))


def build(b, k, tower_scale, ground_y=None):
    """Venue and statue glbs; returns (building rows to drop, manifest info, extras paths).
    ground_y(e, n): Godot y of the terrain the statues stand on (default engine_y of the DEM)."""
    mp = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons",
                       columns=["osm_id", "osm_way_id", "name", "leisure", "building"]).to_crs(CRS)
    drop = np.zeros(len(b), bool)
    info, paths, areas = {}, [], []
    for name, cfg in VENUES.items():
        meshes, area, hit, vi = build_venue(name, cfg, b, mp, k, tower_scale)
        drop |= hit.to_numpy()
        areas.append(area)
        export_parts(meshes, vi, paths)
        info.update(vi)
    info["statues"] = statues.build(k, areas, ground_y)
    paths.append("res://assets/statues.glb")
    return drop, info, paths
