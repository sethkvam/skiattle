"""Viewpoints for in-engine screenshots (game/captures.json) and the blind-test key.

Blind-test views are public vantage points whose real view a local can name
(a famous vista, or a landmark in frame); the key says what counts as a correct
answer. Each view names an anchor (an OSM feature, a point, or water) and a
target (a landmark, a building, a peak). The eye is placed automatically:

  candidates  open ground in or near the anchor: off building footprints by
              4 m, not water, no tree canopy within 3 m, slope under 30 %;
              ordered by the anchor rule (highest, nearest, or furthest toward
              the target: a viewpoint's railing, a park's shore)
  accepted    the first candidate that passes three checks against the engine
              geometry (90_preview's ray caster: Terrain3D heights x k, the
              exported buildings, bridges, trees and backdrop):
              - not inside any mesh (axis rays find no back faces within 30 m)
              - clear line of sight to the target
              - non-terrain geometry within 25 m covers under 4 % of the frame;
                near trees (within a tenth of the way to the target, 80-600 m)
                cover under 35 % of it and under 15 % of its central
                half (a wooded park may frame the view, not block it)

Cameras are written absolute (Godot frame) with the horizontal field of view,
so tools/capture.gd renders exactly what was checked here. The ten blind views
are shuffled into blind_01..10; the key goes to data/out/blind_test_key.json.

Landmark views (landmark_*.png) frame each landmark model, placed and checked the
same way from a spot set off the model's centre (or on the water); run views
(run_*.png) look down the hand-picked runs from points on them (51_runs.py).
"""
import importlib.util
import json
import math
import random
from pathlib import Path

import geopandas as gpd
import numpy as np
import rasterio
from pyproj import Transformer
from rasterio.features import rasterize
from scipy import ndimage
from shapely.geometry import MultiPoint, Point

from config import CRS, ORIGIN_E, ORIGIN_N, OUT, PUGET_MSL as MSL, ROOT, WORK, engine_y, structure_scale, structure_top

spec = importlib.util.spec_from_file_location("preview", Path(__file__).with_name("90_preview.py"))
pv = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pv)

PEAKS = {"Mount Rainier": (-121.7603, 46.8529, 4392.0)}   # summit, NAVD88 m (USGS)

# answer key text, anchors (tried in order), target, eye height above the surface (m), horizontal fov (deg).
# Fields of view follow how people photograph each spot: zoomed (35-45 deg) for
# skylines and mountains kilometres away, a phone's main camera for landmarks close by.
VIEWS = [
    ("Gas Works Park (Kite Hill), downtown across Lake Union",
     [("feature", "Kite Hill"), ("feature", "Gas Works Park")], ("building", "Columbia Center", 0.55), 1.7, 40),
    ("Hamilton Viewpoint Park (West Seattle), downtown across Elliott Bay",
     [("edge", "Hamilton Viewpoint Park")], ("pair", ("needle", 0.5), ("building", "Columbia Center", 0.5)), 1.7, 50),
    ("Dr. Jose Rizal Park (Beacon Hill), downtown and the stadiums",
     [("feature", "Dr. Jose Rizal Park")], ("building", "Smith Tower", 0.5), 1.7, 55),
    ("Elliott Bay ferry approaching downtown",
     [("water", 548300.0, 5272150.0, "Puget Sound")], ("building", "Columbia Center", 0.45), 12.0, 55),
    ("Seattle Center, Space Needle from the International Fountain",
     [("near", "International Fountain", 45.0)], ("needle", 0.55), 1.7, 65),
    ("University of Washington, Rainier Vista from Drumheller Fountain",
     [("near", "Drumheller Fountain", 40.0)], ("peak", "Mount Rainier"), 1.7, 40),
    ("Volunteer Park water tower",
     [("ring", "Volunteer Park Water Tower", 40.0, 260.0)], ("building", "Volunteer Park Water Tower", 0.6), 1.7, 60),
    ("Seattle Great Wheel from Pier 62, on the downtown waterfront",
     [("deck", "Pier 62")], ("wheel", 0.5), 1.7, 60),
    ("Lake Washington off Seward Park, Mount Rainier ahead",
     # The shore is wooded; the fallback is a boat 300 m out, toward Rainier.
     [("shore", "Seward Park"), ("water", 556659.0, 5266309.0, "Lake Washington")], ("peak", "Mount Rainier"), 2.5, 40),
    ("Kerry Park, Space Needle and the downtown skyline",
     [("feature", "Kerry Park")], ("needle", 0.6), 1.7, 45),
]
TOP_DOWN = {"center": (-122.3493, 47.6205), "size_m": 1200}

# (file stem, anchors, target, eye height, horizontal fov). ("off", model, bearing, distance, search pad): open
# ground that far from the model's centre on that bearing; ("offwater", model, bearing, distance, water body).
LANDMARK_VIEWS = [
    ("smith_tower", [("off", "smith_tower", 225, 230, 30), ("off", "smith_tower", 270, 180, 30)], ("model", "smith_tower", 0.6), 1.7, 55),
    ("central_library", [("off", "central_library", 230, 260, 45), ("off", "central_library", 200, 220, 45),
                         ("off", "central_library", 200, 140, 45)], ("model", "central_library", 0.5), 1.7, 60),
    ("pike_place_sign", [("en", 549612.0, 5273041.0, 10)], ("at", 549553.0, 5273004.0, 9.0), 1.7, 45),
    ("overlook_walk", [("deck", "Pier 62")], ("model", "overlook_walk", 0.5), 1.7, 65),
    ("colman_ferry", [("offwater", "wsf_ferry", 225, 380, "Puget Sound")], ("model", "wsf_ferry", 0.5), 8.0, 55),
    ("pier66_bliss", [("offwater", "cruise_ship", 235, 450, "Puget Sound")], ("model", "cruise_ship", 0.45), 8.0, 55),
    ("fauntleroy_ferry", [("offwater", "fauntleroy_ferry", 215, 320, "Puget Sound"),
                          ("offwater", "fauntleroy_ferry", 300, 300, "Puget Sound")], ("model", "fauntleroy_ferry", 0.5), 8.0, 55),
    ("lumen_field", [("off", "lumen_field", 340, 330, 40), ("off", "lumen_field", 20, 320, 40),
                     ("off", "lumen_field", 160, 280, 40)], ("model", "lumen_field", 0.5), 1.7, 60),
    ("t_mobile_park", [("off", "t_mobile_park", 200, 330, 40), ("off", "t_mobile_park", 250, 320, 40),
                       ("off", "t_mobile_park", 30, 260, 40)], ("model", "t_mobile_park", 0.5), 1.7, 60),
    ("king_street_station", [("off", "king_street_station_tower", 300, 140, 30), ("off", "king_street_station_tower", 20, 140, 30)],
     ("model", "king_street_station_tower", 0.7), 1.7, 55),
    ("amazon_spheres", [("off", "amazon_spheres", 135, 90, 20), ("off", "amazon_spheres", 200, 90, 20)], ("model", "amazon_spheres", 0.5), 1.7, 65),
    ("mopop", [("off", "mopop", 120, 110, 25), ("off", "mopop", 70, 110, 25), ("off", "mopop", 200, 120, 25)],
     ("model", "mopop", 0.5), 1.7, 60),
    ("pacific_science_center", [("off", "pacific_science_center_arches", 180, 70, 25), ("off", "pacific_science_center_arches", 135, 160, 30)],
     ("model", "pacific_science_center_arches", 0.6), 1.7, 65),
    ("international_fountain", [("off", "international_fountain", 200, 45, 12), ("off", "international_fountain", 20, 45, 12)],
     ("model", "international_fountain", 0.5), 1.7, 65),
    ("changing_form", [("off", "changing_form", 320, 14, 5), ("off", "changing_form", 0, 12, 5)],
     ("model", "changing_form", 0.5), 1.7, 60),
    ("asian_art_museum", [("off", "seattle_asian_art_museum", 255, 90, 25), ("off", "seattle_asian_art_museum", 235, 90, 25)],
     ("model", "seattle_asian_art_museum", 0.5), 1.7, 60),
    ("black_sun", [("off", "black_sun", 67, 26, 6), ("off", "black_sun", 67, 18, 5), ("off", "black_sun", 90, 26, 6)],
     ("model", "black_sun", 0.5), 1.7, 50),
    ("pioneer_square_pergola", [("off", "pioneer_square_pergola", 200, 35, 12), ("off", "pioneer_square_pergola", 160, 35, 12),
                                ("off", "pioneer_square_pergola", 250, 28, 10), ("off", "pioneer_square_pergola", 300, 28, 10),
                                ("off", "pioneer_square_pergola", 20, 30, 10), ("off", "pioneer_square_pergola", 110, 30, 10)],
     ("model", "pioneer_square_pergola", 0.5), 1.7, 65),
    ("drumheller_fountain", [("off", "drumheller_fountain", 340, 55, 15), ("off", "drumheller_fountain", 20, 55, 15)],
     ("model", "drumheller_fountain", 0.5), 1.7, 65),
    ("little_liberty", [("off", "little_liberty", 336, 12, 5), ("off", "little_liberty", 20, 12, 5),
                        ("off", "little_liberty", 160, 12, 5)], ("model", "little_liberty", 0.5), 1.7, 55),
    ("alki_point_light", [("offwater", "alki_point_light", 200, 160, "Puget Sound"), ("off", "alki_point_light", 90, 60, 20)],
     ("model", "alki_point_light", 0.6), 2.5, 55),
    ("high_point_library", [("off", "high_point_library", 250, 50, 15), ("off", "high_point_library", 200, 50, 15),
                            ("off", "high_point_library", 300, 45, 15), ("off", "high_point_library", 160, 50, 15),
                            ("off", "high_point_library", 340, 60, 20), ("off", "high_point_library", 90, 55, 20)],
     ("model", "high_point_library", 0.5), 1.7, 60),
    ("red_square", [("off", "suzzallo_library", 255, 150, 15), ("off", "suzzallo_library", 235, 150, 20),
                    ("off", "suzzallo_library", 260, 90, 15)], ("model", "suzzallo_library", 0.5), 1.7, 60),
    ("quad_cherries", [("off", "cherry_trees", 200, 70, 20), ("off", "cherry_trees", 20, 70, 20)], ("model", "cherry_trees", 0.4), 1.7, 65),
    ("aurora_bridge", [("offwater", "aurora_bridge", 100, 350, "Lake Washington Ship Canal"),
                       ("offwater", "aurora_bridge", 280, 350, "Lake Washington Ship Canal")], ("model", "aurora_bridge", 0.6), 2.5, 60),
    ("fremont_troll", [("off", "fremont_troll", 180, 25, 10), ("off", "fremont_troll", 200, 35, 15)], ("model", "fremont_troll", 0.5), 1.7, 60),
    ("gas_works", [("offwater", "gasworks_towers", 160, 300, "Lake Union"), ("off", "gasworks_towers", 120, 90, 25),
                   ("off", "gasworks_towers", 250, 130, 25)], ("model", "gasworks_towers", 0.5), 2.5, 55),
    ("ballard_locks", [("near", "Commodore Park", 30), ("near", "Carl S. English Jr. Botanical Gardens", 20),
                       ("offwater", "locks_walls", 265, 400, "Puget Sound"), ("offwater", "locks_walls", 85, 380, "Salmon Bay"),
                       ("offwater", "locks_walls", 290, 330, "Puget Sound"),
                       ("off", "locks_walls", 160, 120, 30)], ("model", "locks_walls", 0.5), 2.5, 65),
]
LANDMARK_CLUTTER = 0.15   # landmark shots may stand in a street canyon: nearby walls up to 15 % of the frame
RUN_VIEWS = [("run_james_street", "First Hill to Smith Tower", None), ("run_pike_street", "Pike Street to the piers", None),
             ("run_overlook_walk", "Pike Street to the piers", (549379.0, 5273087.0)),
             ("run_queen_anne", "Queen Anne to the Needle", (548334.0, 5275300.0)),
             ("run_beacon_hill", "Beacon Hill to the stadiums", (550470.0, 5271217.0)),
             ("run_fremont_troll", "Phinney Ridge to Gas Works", (548960.0, 5277725.0)),
             ("run_rainier_vista", "Red Square to Husky Stadium", (551979.0, 5278056.0)),
             ("run_roanoke_street", "Volunteer Park to Lake Union", (550790.0, 5276866.0)),
             ("run_lander_street", "Admiral to Alki Beach", (545100.0, 5269690.0)),
             ("run_mercer_place", "Kinnear Park to Elliott Avenue", (547790.0, 5274785.0)),
             ("run_colman_pool", "High Point to the Fauntleroy ferry", (545079.0, 5264247.0)),
             ("run_fauntleroy_dock", "High Point to the Fauntleroy ferry", (545500.0, 5263485.0)),
             ("run_illinois_avenue", "Discovery Park to Lawtonwood", (544280.0, 5279000.0)),
             ("run_interlaken_ravine", "Interlaken ravine", (552050.0, 5275950.0))]


class Site:
    """Master rasters, OSM features and the engine scene for placing cameras."""

    def __init__(self):
        self.scene = pv.Scene()
        self.k = self.scene.k
        self.ts = self.scene.m["tower_scale"]
        self.b = gpd.read_file(OUT / "buildings.gpkg", columns=["name", "base", "uphill", "height"])
        self.feat = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["name"],
                                  where="name IS NOT NULL").to_crs(CRS)
        self.water = gpd.read_file(WORK / "osm.gpkg", layer="multipolygons", columns=["natural"],
                                   where="natural='water' OR landuse='reservoir'").to_crs(CRS).geometry
        self.prof = json.loads((OUT / "space_needle_profile.json").read_text())
        self.to_utm = Transformer.from_crs(4326, CRS, always_xy=True)
        levels = json.loads((OUT / "water_levels.json").read_text())
        self.levels = {name: v["surface_m"] for name, v in levels.items()} | {"Puget Sound": MSL}
        self.models = self.scene.m["landmarks"] | self.scene.m["venues"]
        self.bounds = {}

    def model_bounds(self, name):
        """Godot-frame bounds of a landmark or venue model's glb."""
        if name not in self.bounds:
            import trimesh
            glb = self.models[name].get("glb", f"res://assets/{name}.glb")
            self.bounds[name] = trimesh.load(ROOT / "game" / glb.replace("res://", ""), force="mesh").bounds
        return self.bounds[name]

    def model_points(self, name, n=16):
        """Points on the upper third of a model's surface (any one in clear view will do)."""
        import trimesh
        glb = self.models[name].get("glb", f"res://assets/{name}.glb")
        V = np.asarray(trimesh.load(ROOT / "game" / glb.replace("res://", ""), force="mesh").vertices)
        lo, hi = V[:, 1].min(), V[:, 1].max()
        up = V[V[:, 1] >= lo + 0.67 * (hi - lo)]
        return list(up[np.random.default_rng(3).choice(len(up), min(n, len(up)), replace=False)])

    def model_en(self, name):
        lo, hi = self.model_bounds(name)
        return (lo[0] + hi[0]) / 2 + ORIGIN_E, ORIGIN_N - (lo[2] + hi[2]) / 2

    def godot(self, e, n, y):
        return np.array([e - ORIGIN_E, y, ORIGIN_N - n])

    def ground(self, e, n):
        return self.scene.ground(e - ORIGIN_E, ORIGIN_N - n)

    def feature(self, name):
        f = self.feat[self.feat.name == name]
        assert len(f), f"no OSM feature named {name!r}"
        return f.geometry.union_all()

    # ------------------------------------------------------------ targets ----
    def target(self, spec, eye):
        kind = spec[0]
        if kind == "pair":  # aim between two targets so both are in frame
            return (self.target(spec[1], eye) + self.target(spec[2], eye)) / 2
        if kind == "building":
            rows = self.b[self.b.name == spec[1]]
            assert len(rows), spec
            top = structure_top(rows.base.to_numpy(), rows.uphill.to_numpy(), rows.height.to_numpy(), self.k,
                                self.ts).max()
            c = rows.geometry.union_all().centroid
            base = engine_y(rows.base.min(), self.k)
            return self.godot(c.x, c.y, base + spec[2] * (top - base))
        if kind == "model":
            lo, hi = self.model_bounds(spec[1])
            return np.array([(lo[0] + hi[0]) / 2, lo[1] + spec[2] * (hi[1] - lo[1]), (lo[2] + hi[2]) / 2])
        if kind == "at":
            return self.godot(spec[1], spec[2], self.ground(spec[1], spec[2]) + spec[3])
        if kind == "needle":
            p = self.prof
            g = p["ground_m"]
            s = structure_scale(float(p["top_m"] - g), self.ts)
            return self.godot(p["axis_e"], p["axis_n"], engine_y(g, self.k) + spec[1] * s * (p["top_m"] - g))
        if kind == "wheel":
            w = self.scene.m["great_wheel"]
            deck = engine_y(w["deck_m"], self.k)
            return self.godot(w["center_e"], w["center_n"], deck + spec[1] * (w["top_m"] - w["deck_m"]))
        if kind == "peak":
            lon, lat, h = PEAKS[spec[1]]
            e, n = self.to_utm.transform(lon, lat)
            t = self.godot(e, n, 0.0)
            d = math.hypot(t[0] - eye[0], t[2] - eye[2])
            t[1] = engine_y(h, self.ts) - self.ts * d * d / (2 * pv.R_EFF)  # 47_backdrop, backdrop.gdshader
            return t
        raise ValueError(spec)

    def visible_points(self, spec, eye):
        """Points on the target that must be in clear view (any one is enough):
        the upper part of a structure, or a peak's summit cone."""
        if spec[0] == "pair":
            return self.visible_points(spec[1], eye) + self.visible_points(spec[2], eye)
        if spec[0] == "peak":
            t = self.target(spec, eye)
            return [t, t - [0, 150.0, 0]]
        if spec[0] == "at":
            return [self.target(spec, eye)]
        if spec[0] == "model":
            return self.model_points(spec[1])
        return [self.target((*spec[:-1], f), eye) for f in (0.75, 0.9, 0.99)]

    # ---------------------------------------------------------- candidates ---
    def open_cells(self, geom, pad=0.0):
        """Open standing spots (UTM e, n, ground) inside geom buffered by pad, on a 2 m grid."""
        x0, y0, x1, y1 = geom.buffer(pad + 5).bounds
        with rasterio.open(OUT / "dem_1m.tif") as dem, rasterio.open(OUT / "dsm_1m.tif") as dsm:
            win = rasterio.windows.from_bounds(x0, y0, x1, y1, dem.transform).round_offsets().round_lengths()
            a = dem.read(1, window=win, boundless=True, fill_value=-9999).astype(float)
            s = dsm.read(1, window=win, boundless=True, fill_value=-9999).astype(float)
            tr = dem.window_transform(win)
        shape = a.shape
        inside = rasterize([(geom.buffer(pad), 1)], out_shape=shape, transform=tr, dtype="uint8") > 0
        near_b = self.b[self.b.intersects(geom.buffer(pad + 10))]
        bmask = np.zeros(shape, bool)
        if len(near_b):
            bmask = rasterize(((g.buffer(4.0), 1) for g in near_b.geometry), out_shape=shape, transform=tr,
                              dtype="uint8") > 0
        wat = self.water[self.water.intersects(geom.buffer(pad + 10))]
        wmask = np.zeros(shape, bool)
        if len(wat):
            wmask = rasterize(((g, 1) for g in wat), out_shape=shape, transform=tr, dtype="uint8") > 0
        canopy = ndimage.maximum_filter(np.where(s > -9000, s - a, 0), size=7) > 2.5
        gy, gx_ = np.gradient(a)
        ok = inside & ~bmask & ~wmask & ~canopy & (np.hypot(gx_, gy) < 0.3) & (a > -9000) & (a > MSL + 0.5)
        ok[1::2, :] = False  # 2 m grid is plenty
        ok[:, 1::2] = False
        r, c = np.nonzero(ok)
        e, n = rasterio.transform.xy(tr, r, c)
        return np.array(e), np.array(n), a[r, c], wmask, tr

    def candidates(self, anchor, target_en):
        kind = anchor[0]
        if kind == "water":
            return [(anchor[1], anchor[2], None)]
        if kind == "deck":  # open pier deck: a 4 m grid inside the pier, 3 m in from its edge
            g = self.feature(anchor[1]).buffer(-3.0)
            x0, y0, x1, y1 = g.bounds
            pts = [(x, y) for x in np.arange(x0, x1, 4.0) for y in np.arange(y0, y1, 4.0) if g.contains(Point(x, y))]
            near_b = self.b[self.b.intersects(g.buffer(10))].geometry.buffer(4.0).union_all()
            pts = [q for q in pts if near_b is None or not near_b.contains(Point(q))]
            c = g.centroid
            pts.sort(key=lambda q: math.hypot(q[0] - c.x, q[1] - c.y))
            return [(x, y, None) for x, y in pts[:40]]
        if kind == "offwater":
            return [(*self.anchor_en(anchor), None)]
        if kind in ("point", "en", "off"):
            e, n = self.anchor_en(anchor)
            ce, cn, h, _, _ = self.open_cells(Point(e, n), pad=anchor[-1])
            order = np.argsort(np.hypot(ce - e, cn - n))
        elif kind == "feature":
            g = self.feature(anchor[1])
            ce, cn, h, _, _ = self.open_cells(g)
            order = np.argsort(-h)
        elif kind == "near":
            g = self.feature(anchor[1])
            ce, cn, h, _, _ = self.open_cells(g, pad=anchor[2])
            c = g.centroid
            order = np.argsort(np.hypot(ce - c.x, cn - c.y))
        elif kind == "ring":
            g = self.feature(anchor[1])
            ring = g.buffer(anchor[3]).difference(g.buffer(anchor[2]))
            ce, cn, h, _, _ = self.open_cells(ring)
            c = g.centroid
            order = np.argsort(np.hypot(ce - c.x, cn - c.y))
        elif kind in ("shore", "edge"):  # the open spot furthest toward the target (by the water, for shore)
            g = self.feature(anchor[1])
            ce, cn, h, _, _ = self.open_cells(g)
            if kind == "shore":
                wat = self.water[self.water.intersects(g.buffer(50))].union_all()
                near = np.array([wat.distance(p) < 25 for p in MultiPoint(np.column_stack([ce, cn])).geoms])
                ce, cn, h = ce[near], cn[near], h[near]
            d = np.array(target_en) - [ce.mean(), cn.mean()]
            d /= np.linalg.norm(d)
            order = np.argsort(-((ce - ce.mean()) * d[0] + (cn - cn.mean()) * d[1]))
        else:
            raise ValueError(anchor)
        out, taken = [], []
        for i in order:
            if all(math.hypot(ce[i] - a, cn[i] - b) >= 8 for a, b in taken):
                out.append((ce[i], cn[i], h[i]))
                taken.append((ce[i], cn[i]))
            if len(out) >= 150:
                break
        return out

    # --------------------------------------------------------------- checks --
    def check(self, eye, target, points, hfov, clutter_max=0.04):
        sc = self.scene
        axes = np.array([[1, 0, 0], [-1, 0, 0], [0, 0, 1], [0, 0, -1], [0, 1, 0]], np.float32)
        t, prim, nrm = sc.cast(np.repeat(eye[None], 5, 0), axes, cull=False)
        hit = np.isfinite(t) & (t < 30)
        inside = bool(np.any(hit & ((nrm * axes).sum(1) > 0) & (sc.G[np.where(hit, prim, 0)] != pv.TERRAIN)))
        P = np.array(points)
        dist = np.linalg.norm(P - eye, axis=1)
        dirs = ((P - eye) / dist[:, None]).astype(np.float32)
        t, _, _ = sc.cast(np.repeat(eye[None], len(P), 0), dirs)
        hp = eye + dirs * np.where(np.isfinite(t), t, dist)[:, None]
        los = bool(np.any(np.linalg.norm(hp - P, axis=1) <= np.maximum(25.0, 0.03 * dist)))
        shot = {"eye": eye.tolist(), "target": target.tolist(), "hfov": hfov}
        e_, f, r, u, tw, th = pv.camera(shot, sc)
        px, py = np.meshgrid((np.arange(160) + 0.5) / 160 * 2 - 1, (np.arange(90) + 0.5) / 90 * 2 - 1)
        dirs = f[None] + (px.ravel() * tw)[:, None] * r[None] - (py.ravel() * th)[:, None] * u[None]
        dirs = (dirs / np.linalg.norm(dirs, axis=1, keepdims=True)).astype(np.float32)
        tt, pp, _ = sc.cast(np.repeat(eye[None], len(dirs), 0), dirs)
        g = np.where(np.isfinite(tt), sc.G[np.clip(pp, 0, None)], -1)
        clutter = float(((tt < 25) & (g != pv.TERRAIN) & (g >= 0)).mean())
        reach = min(max(80.0, 0.1 * float(np.linalg.norm(target - eye))), 600.0)
        near_tree = ((tt < reach) & (g == pv.TREE)).reshape(90, 160)
        trees, centre = float(near_tree.mean()), float(near_tree[18:72, 40:120].mean())
        return {"inside_mesh": inside, "line_of_sight": bool(los), "near_clutter": round(clutter, 3),
                "near_trees": round(trees, 3), "near_trees_centre": round(centre, 3),
                "ok": (not inside) and los and clutter < clutter_max and trees < 0.35 and centre < 0.15}

    def place(self, anchors, tspec, eye_up, hfov, clutter_max=0.04):
        """First candidate of the first anchor (in order) that passes the checks."""
        tried = []
        for anchor in anchors:
            rough_target = self.target(tspec, self.godot(*self.anchor_en(anchor), 0))
            cands = self.candidates(anchor, (rough_target[0] + ORIGIN_E, ORIGIN_N - rough_target[2]))
            if not cands:
                continue
            self.scene.build(self.godot(cands[0][0], cands[0][1], 0))
            for e, n, _ in cands:
                if anchor[0] in ("water", "offwater"):
                    ground_y, surface = None, engine_y(self.levels[anchor[-1]], self.k)
                elif anchor[0] == "deck":
                    ground_y, surface = None, self.scene.m["pier_decks_y"][anchor[1]]
                else:
                    ground_y = self.ground(e, n)
                    surface = ground_y
                eye = self.godot(e, n, surface + eye_up)
                res = self.check(eye, self.target(tspec, eye), self.visible_points(tspec, eye), hfov, clutter_max)
                tried.append(res)
                if res["ok"]:
                    return eye, self.target(tspec, eye), ground_y, res | {"anchor": list(anchor)}, len(tried)
        raise RuntimeError(f"no candidate passed for {anchors}: {tried[:5]}")

    def anchor_en(self, anchor):
        if anchor[0] in ("water", "en"):
            return anchor[1], anchor[2]
        if anchor[0] in ("off", "offwater"):
            e, n = self.model_en(anchor[1])
            b = math.radians(anchor[2])
            return e + anchor[3] * math.sin(b), n + anchor[3] * math.cos(b)
        if anchor[0] == "point":
            return self.to_utm.transform(anchor[1], anchor[2])
        c = self.feature(anchor[1]).centroid
        return c.x, c.y


def kerry_photo_view(site):
    """The Kerry Park photo's camera (resected, self-calibrated) at engine scale,
    framed so the whole Space Needle and the skyline behind it are in shot."""
    pm = json.loads((OUT / "photo_match.json").read_text())
    v = pm["variants"]["self_calibrated_focal"]
    e, n, z = pm["camera_exif_utm"]
    e, n = e + v["camera_shift_east_north_m"][0], n + v["camera_shift_east_north_m"][1]
    ground_y = site.ground(e, n)
    eye = site.godot(e, n, ground_y + 1.6)
    yaw = math.radians(v["yaw_pitch_roll_deg"][0])
    top = site.target(("needle", 1.0), eye)
    base = site.target(("needle", 0.0), eye)
    dist = math.hypot(top[0] - eye[0], top[2] - eye[2])
    a_top, a_base = math.atan2(top[1] - eye[1], dist), math.atan2(base[1] - eye[1], dist)
    vfov = 1.25 * (a_top - a_base)
    hfov = math.degrees(2 * math.atan(math.tan(vfov / 2) * pv.W / pv.H))
    pitch = a_top - 0.45 * vfov
    tgt = eye + 1000 * np.array([math.sin(yaw) * math.cos(pitch), math.sin(pitch), -math.cos(yaw) * math.cos(pitch)])
    return {"file": "kerry_park.png", "eye": np.round(eye, 2).tolist(), "target": np.round(tgt, 2).tolist(),
            "hfov": round(hfov, 2), "eye_ground_y": round(ground_y, 3)}


def main():
    site = Site()
    shots = [kerry_photo_view(site)]
    order = list(range(len(VIEWS)))
    random.Random(2026).shuffle(order)
    key, report = {}, {}
    for i, vi in enumerate(order, 1):
        name, anchor, tspec, eye_up, hfov = VIEWS[vi]
        eye, tgt, ground_y, res, tries = site.place(anchor, tspec, eye_up, hfov)
        f = f"blind_{i:02d}.png"
        shot = {"file": f, "eye": np.round(eye, 2).tolist(), "target": np.round(tgt, 2).tolist(), "hfov": hfov}
        if ground_y is not None:
            shot["eye_ground_y"] = round(ground_y, 3)
        shots.append(shot)
        key[f] = name
        report[f] = res | {"candidates_tried": tries}
        print(f"{f}: {name} -> {res}, candidate {tries}", flush=True)
    for stem, anchors, tspec, eye_up, hfov in LANDMARK_VIEWS:
        f = f"landmark_{stem}.png"
        try:
            eye, tgt, ground_y, res, tries = site.place(anchors, tspec, eye_up, hfov, LANDMARK_CLUTTER)
        except RuntimeError as err:                     # reported, not shot
            report[f] = {"ok": False, "error": str(err)[:300]}
            print(f"{f}: no camera passed: {str(err)[:160]}", flush=True)
            continue
        shot = {"file": f, "eye": np.round(eye, 2).tolist(), "target": np.round(tgt, 2).tolist(), "hfov": hfov}
        if ground_y is not None:
            shot["eye_ground_y"] = round(ground_y, 3)
        shots.append(shot)
        report[f] = res | {"candidates_tried": tries}
        print(f"{f}: {res}, candidate {tries}", flush=True)
    runs = {c["name"]: c for c in site.scene.m["courses"] if c.get("kind") == "hand-picked"}
    for stem, name, at in RUN_VIEWS:                    # a skier's eye on the run, 2 m up, looking ~120 m on
        if name not in runs:
            continue
        P = np.array(runs[name]["points"])
        i = 0 if at is None else int(np.argmin(np.hypot(P[:, 0] - (at[0] - ORIGIN_E), P[:, 2] - (ORIGIN_N - at[1]))))
        j = min(i + 20, len(P) - 1)
        shots.append({"file": f"{stem}.png", "eye": np.round(P[i] + [0, 1.0, 0], 2).tolist(),
                      "target": np.round(P[j], 2).tolist(), "hfov": 75})
    to_utm = site.to_utm
    e, n = to_utm.transform(*TOP_DOWN["center"])
    shots.append({"file": "top_down_seattle_center.png", "ortho_center": [round(e - ORIGIN_E, 2), round(ORIGIN_N - n, 2)],
                  "ortho_size": TOP_DOWN["size_m"]})
    (ROOT / "game" / "captures.json").write_text(json.dumps(shots, indent=1))
    (OUT / "blind_test_key.json").write_text(json.dumps(key, indent=1))
    (OUT / "capture_placement.json").write_text(json.dumps(report, indent=1))
    print(f"{len(shots)} capture views; blind-test key -> {OUT / 'blind_test_key.json'}")


if __name__ == "__main__":
    main()
