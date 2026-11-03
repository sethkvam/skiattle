"""Measure the event courses docs/GAME_LOOP.md proposes, on the ground the game rides.

    ../.tools/env/bin/python game_loop_courses.py            # -> data/out/game_loop_courses.json
    ../.tools/env/bin/python game_loop_courses.py --events   # the ski areas' events and Crystal's two faces only, ~1 s

City runs are measured on their manifest points (engine y, so the 3x relief is in the numbers);
ski-area runs on theirs (true scale, the ski areas aren't exaggerated). Street spots count
when their line passes within NEAR_M of a run's line.

It writes each run's length, drop and pitch; the stretches of every run that fit FIS's Level A
ski cross and slopestyle courses; slope statistics of the freeride faces; the UW street line,
routed like 51_runs.py routes the runs; and the big air jump, sized by equivalent fall height.
"""
import json
import sys
import time
from collections import Counter
from pathlib import Path

import numpy as np
from scipy.spatial import cKDTree

ROOT = Path(__file__).resolve().parent.parent
GAME = ROOT / "game"
NEAR_M = 8.0


def profile(points):
    """Horizontal arc length s and engine height y along a polyline of Godot (x, y, z) points."""
    P = np.asarray(points, float)
    s = np.concatenate([[0.0], np.cumsum(np.hypot(np.diff(P[:, 0]), np.diff(P[:, 2])))])
    return s, P[:, 1]


def steepest(s, y, w):
    """Steepest mean pitch (degrees) over any w metres of the line, downhill, on the line resampled to 1 m."""
    u = np.arange(0.0, s[-1], 1.0)
    if len(u) <= w:
        return float(np.degrees(np.arctan2(y[0] - y[-1], s[-1])))
    v = np.interp(u, s, y)
    return float(np.degrees(np.arctan((v[:-int(w)] - v[int(w):]).max() / w)))


def metrics(points):
    s, y = profile(points)
    L, D = float(s[-1]), float(y[0] - y[-1])
    return {"length_m": round(L), "drop_m": round(D, 1), "mean_deg": round(float(np.degrees(np.arctan2(D, L))), 1),
            "steepest_30m_deg": round(steepest(s, y, 30), 1), "steepest_100m_deg": round(steepest(s, y, 100), 1),
            "climb_m": round(float(np.clip(np.diff(y), 0, None).sum()), 1)}


def spots_near(points, tree, owner, spots):
    """The street spots whose lines pass within NEAR_M of the run's line, densified to 2 m."""
    P = np.asarray(points, float)[:, [0, 2]]
    q = [a + t * (b - a) for a, b in zip(P[:-1], P[1:])
         for t in np.linspace(0, 1, max(int(np.hypot(*(b - a)) / 2), 1) + 1)]
    hit = {int(owner[i]) for ids in tree.query_ball_point(np.array(q), NEAR_M) for i in ids}
    return sorted(hit, key=lambda i: spots[i]["kind"])


FACES = {   # freeride candidates: a run's line, widened to a face FACE_HALF_M either side
    "baker": ["Gabl's", "Chair #5 Chutes and Cliffs", "Sticky Wicket"],
    "stevens": ["Double Diamond", "Wild Katz", "Andromeda Face", "Cowboy Cliffs", "Meadows"],
    "crystal": ["Crystal peak face", "Employee Housing", "Bear Pits", "Exterminator"],
}
FACE_HALF_M = 100.0
SOURCE = {1: "lidar", 2: "filled", 3: "10 m DEM", 4: "3 m lidar DEM"}   # r20_lidar.py's ground_source codes


def face(key, run):
    """Slope statistics of the 1 m ground within FACE_HALF_M of a run's line, and where that ground came from."""
    import rasterio
    from rasterio.features import geometry_mask
    from shapely.geometry import LineString
    out = ROOT / "data/resorts" / key / "out"
    poly = LineString(np.asarray(run["points_utm"])[:, :2]).buffer(FACE_HALF_M, cap_style=2)
    with rasterio.open(out / "dem_1m.tif") as ds:
        w = rasterio.windows.from_bounds(*poly.bounds, transform=ds.transform)
        z, T = ds.read(1, window=w).astype(float), ds.window_transform(w)
        gy, gx = np.gradient(z, ds.res[1], ds.res[0])
    with rasterio.open(out / "ground_source.tif") as gs:
        src = gs.read(1, window=rasterio.windows.from_bounds(*poly.bounds, transform=gs.transform))
    inside = ~geometry_mask([poly], z.shape, T)
    s = np.degrees(np.arctan(np.hypot(gx, gy)))[inside]
    zz, sv = z[inside], src[inside]
    return {"area_ha": round(float(inside.sum()) / 1e4, 1), "vertical_m": round(float(zz.max() - zz.min())),
            "slope_p50_deg": round(float(np.percentile(s, 50)), 1), "slope_p90_deg": round(float(np.percentile(s, 90)), 1),
            **{f"share_over_{a}": round(float((s > a).mean()), 2) for a in (35, 40, 45, 50)},
            "ground": {SOURCE.get(int(v), str(v)): round(float((sv == v).mean()), 2) for v in np.unique(sv)}}


CRYSTAL_FREERIDE = ["Crystal peak face", "Bear Pits"]   # docs/GAME_LOOP.md, Ten hours
LIDAR_FACE = 0.9   # the share of a face on lidar ground that makes it a lidar face (a choice; both faces are far from it)
RESORT_EVENTS = [("stevens", "Brennan's Trail", None), ("crystal", "Queens", 1296.0), ("crystal", "Exterminator", None)]


def lidar_face(faces):
    """GAME_LOOP's rule for a freeride: of the faces on lidar ground, the steeper by median slope."""
    on = {n: f for n, f in faces.items() if f["ground"].get("lidar", 0.0) + f["ground"].get("3 m lidar DEM", 0.0) >= LIDAR_FACE}
    return max(on, key=lambda n: on[n]["slope_p50_deg"]) if on else None


def resort_events():
    """The figures game/events.json gives its ski-area events, on the ground the game rides now."""
    out = {"lines": {}, "crystal_faces": {}}
    for key, name, s1 in RESORT_EVENTS:
        c = next(c for c in json.loads((GAME / "resorts" / key / "manifest.json").read_text())["courses"] if c["name"] == name)
        pts = np.asarray(c["points"], float)
        if s1 is not None:
            s, _ = profile(pts)
            cut = [np.interp(s1, s, pts[:, i]) for i in range(3)]
            pts = np.vstack([pts[s < s1], cut])
        out["lines"][f"{key}: {name}"] = metrics(pts)
    runs = {r["name"]: r for r in json.loads((ROOT / "data/resorts/crystal/out/runs.json").read_text())["runs"]}
    for n in CRYSTAL_FREERIDE:
        out["crystal_faces"][n] = face("crystal", runs[n])
    out["crystal_freeride"] = lidar_face(out["crystal_faces"])
    return out


G = 9.81
MASS, RHO, MU, CDA_TUCK, CDA_UP = 80.0, 1.25, 0.035, 0.22, 0.5   # game/scripts/rider.gd


def inrun_speed(height, deg, drop=0.0):
    """Speed (m/s) at the lip after a tucked in-run of `height` m vertical at `deg` from a standstill, under
    rider.gd's glide friction and tucked drag (integrated in 1 cm steps), with the lip `drop` m below the
    in-run's foot (negative: the kicker rises above it)."""
    a, v, s, L = np.radians(deg), 0.0, 0.0, height / np.sin(np.radians(deg))
    while s < L:
        acc = G * (np.sin(a) - MU * np.cos(a)) - 0.5 * RHO * CDA_TUCK * v * v / MASS
        v = np.sqrt(max(v * v + 2 * acc * 0.01, 0.0))
        s += 0.01
    return float(np.sqrt(max(v * v + 2 * G * drop, 0.0)))


def flight(v0, deg, land, drag=False, dt=1e-3):
    """Fly from the lip at (0, 0) with v0 at deg above level until y <= land(x); return x, y, vx, vy at impact.
    With drag, the standing drag area acts in the air (rider.gd uses it whenever the rider isn't tucked)."""
    x, y = 0.0, 0.0
    vx, vy = v0 * np.cos(np.radians(deg)), v0 * np.sin(np.radians(deg))
    while y > land(x) or x == 0.0:
        k = 0.5 * RHO * CDA_UP * np.hypot(vx, vy) / MASS if drag else 0.0
        vx, vy = vx - k * vx * dt, vy - (G + k * vy) * dt
        x, y = x + vx * dt, y + vy * dt
    return x, y, vx, vy


def efh(vx, vy, slope_deg):
    """Equivalent fall height (McNeil, Hubbard and Swedberg 2012): the speed normal to the landing surface,
    as the height of a fall that would give it, v_perp^2 / 2g."""
    p = np.radians(slope_deg)
    return float((vx * np.sin(p) - vy * np.cos(p)) ** 2 / (2 * G))


def constant_efh_landing(deg, h, x0, y0, x1, step=0.05):
    """The landing surface on which every jumper off a lip at deg lands with the same EFH h (no drag): from
    (x0, y0) its slope at each point is the impact angle of the trajectory through it, steepened by
    asin(sqrt(2gh) / v). Returns [(x, y, slope_deg)]."""
    t, w = np.radians(deg), np.sqrt(2 * G * h)
    out, x, y = [], x0, y0
    while x <= x1:
        v0 = np.sqrt(G * x * x / (2 * np.cos(t) ** 2 * (x * np.tan(t) - y)))
        vx, vy = v0 * np.cos(t), v0 * np.sin(t) - G * x / (v0 * np.cos(t))
        V = np.hypot(vx, vy)
        phi = np.arctan2(vy, vx) + np.arcsin(min(w / V, 1.0))
        out.append((x, y, float(np.degrees(phi))))
        x, y = x + step, y + step * np.tan(phi)
    return out


def routed(via, spots, tree, owner):
    """Route a line through waypoints the way 51_runs.py routes the city's runs (its street and footpath graph,
    climbing penalised) and measure it on the surface the rider rides: terrain, decks, models."""
    import importlib.util
    spec = importlib.util.spec_from_file_location("runs51", Path(__file__).with_name("51_runs.py"))
    r51 = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(r51)
    g = r51.streets()
    G = r51.graph(g)
    nodes = np.array(list(G.nodes))
    pts, prev = [], None
    for w in via:
        prev = r51.waypoint(g, w, prev)
        pts.append(prev)
    xy = r51.route(G, nodes, pts, [w[0] for w in via])
    m = json.loads((GAME / "manifest.json").read_text())
    surf = r51.Surface(m, xy)
    y, walls = surf.ride(xy)
    P = np.column_stack([r51.gx(xy[:, 0]), y, r51.gz(xy[:, 1])])
    r = metrics(P)
    near = spots_near(P, tree, owner, spots)
    r["walls"] = len(walls)
    r["spots_near"] = dict(Counter(spots[i]["kind"] for i in near))
    r["spots"] = [{k: spots[i].get(k) for k in ("id", "kind", "name", "length_m", "drop_m", "engine_deg", "height_m")}
                  for i in near]
    r["points"] = P[::3].round(2).tolist()
    return r


# The UW street line, the densest run of street spots on a slope: from the Quad's south end through Red
# Square and down the campus stairs and paths west of Rainier Vista, whose handrails are its jib line.
UW_LINE_VIA = [("pt", 552016.0, 5278449.0), ("pt", 551872.0, 5278284.0), ("pt", 551795.0, 5278184.0),
               ("pt", 551691.0, 5278047.0), ("pt", 551737.0, 5277847.0),
               ("pt", 551668.0, 5277788.0)]


def windows(points, length, drop, deg, score=None, step=10.0):
    """The stretch of a line that fits a format: length, drop and mean pitch (degrees) each in a (lo, hi)
    range, all measured on the line resampled to `step` m. Returns the best fit as {s0, s1, ...metrics}:
    the highest score(P[i0:i1 + 1]) if given, else the longest; None if no stretch fits."""
    s, y = profile(points)
    u = np.arange(0.0, s[-1], step)
    v = np.interp(u, s, y)
    P = np.asarray(points, float)
    best, key = None, None
    for i in range(len(u)):
        for j in range(i + int(length[0] / step), min(i + int(length[1] / step), len(u) - 1) + 1):
            L, D = u[j] - u[i], v[i] - v[j]
            a = np.degrees(np.arctan2(D, L))
            if not (drop[0] <= D <= drop[1] and deg[0] <= a <= deg[1]):
                continue
            i0, i1 = np.searchsorted(s, u[i]), np.searchsorted(s, u[j], side="right") - 1
            k = score(P[i0:i1 + 1]) if score else L
            if key is not None and k <= key:
                continue
            r = metrics(P[i0:i1 + 1])       # the figures reported must fit too, not only the resampled ones
            if (length[0] <= r["length_m"] <= length[1] and drop[0] <= r["drop_m"] <= drop[1]
                    and deg[0] <= r["mean_deg"] <= deg[1]):
                best, key = {"s0_m": round(float(u[i])), "s1_m": round(float(u[j])), **r}, k
    if best is None:
        return None
    return {**best, **({"score": key} if score else {})}


BIG_AIR = {"takeoff_deg": 25.0,      # FIS ICR 3102.4.1: take-off angle min. 25°
           "knuckle": (20.0, -3.0),  # m from the lip, m below it: take-off to landing min. 15 m
           "efh_m": 1.5,             # McNeil et al. 2012: the USTPC maximum acceptable EFH
           "landing_max_deg": 38.0,  # Big Air Shougang's landing pitch (Olympedia)
           "inrun_deg": 30.0,        # Big Air Shougang's in-run pitch (Olympedia)
           "lip_over_inrun_m": 3.0}  # the kicker's rise over the flat at the in-run's foot (FIS: min. 2 m)
LIP_OVER_FIELD_M = 20.0


def big_air():
    """Size the big air jump: a constant-EFH landing from the knuckle until it reaches landing_max_deg, then
    straight at that pitch; the EFH of every takeoff speed on it and on a plain tabletop with the same knuckle,
    without and with drag, and with a pop off the lip (1.2 m/s, the most McNeil et al. measured; 7 m/s, the
    game's charged jump, rider.gd JUMP_MAX); and the in-run each speed takes."""
    b = BIG_AIR
    th, (x0, y0), phi = b["takeoff_deg"], b["knuckle"], b["landing_max_deg"]
    L = constant_efh_landing(th, b["efh_m"], x0, y0, 200.0)
    end = next(i for i, p in enumerate(L) if p[2] <= -phi)
    xs, ys = np.array([p[0] for p in L[:end + 1]]), np.array([p[1] for p in L[:end + 1]])
    xe, ye = xs[-1], ys[-1]
    t = np.radians(phi)

    def shaped(x):
        return y0 if x < x0 else (np.interp(x, xs, ys) if x <= xe else ye - (x - xe) * np.tan(t))

    def shaped_slope(x):
        return 0.0 if x < x0 else (np.interp(x, xs, [p[2] for p in L[:end + 1]]) if x <= xe else -phi)

    def table(x):
        return y0 if x < x0 else y0 - (x - x0) * np.tan(t)

    def table_slope(x):
        return 0.0 if x < x0 else -phi

    def hit(v, land, slope, drag=False, pop=0.0):
        a = np.radians(th)
        vx, vy = v * np.cos(a) - pop * np.sin(a), v * np.sin(a) + pop * np.cos(a)
        v1, a1 = float(np.hypot(vx, vy)), float(np.degrees(np.arctan2(vy, vx)))
        x, y, ux, uy = flight(v1, a1, land, drag)
        return round(x, 1), round(efh(ux, uy, slope(x)), 2)

    rows = []
    for v in np.arange(12.0, 21.01, 1.0):
        x, e = hit(v, shaped, shaped_slope)
        rows.append({"v": v, "lands_m": x, "efh_m": e, "efh_drag_m": hit(v, shaped, shaped_slope, True)[1],
                     "efh_pop_1_2_m": hit(v, shaped, shaped_slope, pop=1.2)[1],
                     "efh_pop_7_m": hit(v, shaped, shaped_slope, pop=7.0)[1],
                     "tabletop_lands_m": hit(v, table, table_slope)[0], "tabletop_efh_m": hit(v, table, table_slope)[1]})
    v_lo = float(np.sqrt(G * x0 ** 2 / (2 * np.cos(np.radians(th)) ** 2 * (x0 * np.tan(np.radians(th)) - y0))))
    v_hi = float(np.sqrt(G * xe ** 2 / (2 * np.cos(np.radians(th)) ** 2 * (xe * np.tan(np.radians(th)) - ye))))
    x28 = next(p for p in L if p[2] <= -28.0)
    inrun = {f"{v:.1f}": next(h for h in np.arange(1.0, 80.0, 0.5)
                              if inrun_speed(h, b["inrun_deg"], -b["lip_over_inrun_m"]) >= v)
             for v in (v_lo, 16.0, v_hi)}
    # Laid out on a flat field: the lip LIP_OVER_FIELD_M up, the 38° landing run down to the field, a 30 m
    # finish (FIS: > 30 m recommended), the flat before the kicker 8 m (FIS: 5-10 m), the kicker's ramp at
    # the take-off angle, and the in-run for the fastest soft speed.
    foot = xe + (LIP_OVER_FIELD_M + ye) / np.tan(t)
    kicker = b["lip_over_inrun_m"] / np.tan(np.radians(th))
    h_in = inrun[f"{v_hi:.1f}"]
    run_x = h_in / np.tan(np.radians(b["inrun_deg"]))
    layout = {"lip_over_field_m": LIP_OVER_FIELD_M, "landing_foot_from_lip_m": round(float(foot), 1),
              "start_over_field_m": round(float(LIP_OVER_FIELD_M - b["lip_over_inrun_m"] + h_in), 1),
              "length_m": round(float(run_x + 8.0 + kicker + foot + 30.0), 1)}
    return {**b, "layout": layout, "landing_start_deg": round(L[0][2], 1), "landing_28deg_at": [round(x28[0], 1), round(x28[1], 1)],
            "landing_end": [round(float(xe), 1), round(float(ye), 1)],
            "landing_length_m": round(float(np.sum(np.hypot(np.diff(xs), np.diff(ys)))), 1),
            "soft_speeds_ms": [round(v_lo, 1), round(v_hi, 1)], "inrun_height_m": inrun, "rows": rows}


CROSS = {"length": (800, 1300), "drop": (100, 250), "deg": (7, 11)}            # FIS ICR 5102.1.1, Level A
SLOPESTYLE = {"length": (250, 1300), "drop": (150, 400), "deg": (10, 30)}      # FIS ICR 3102.3.1, Level A


def main():
    t0 = time.time()
    if "--events" in sys.argv:
        print(json.dumps(resort_events(), indent=1))
        print(f"in {time.time() - t0:.1f}s")
        return
    m = json.loads((GAME / "manifest.json").read_text())
    spots = {sp["id"]: sp for sp in json.loads((ROOT / "data/out/street_spots.json").read_text())["spots"]}
    xz = [(p[0], p[2], sp["id"]) for sp in spots.values() for p in sp["line"]]
    tree, owner = cKDTree([(a, b) for a, b, _ in xz]), np.array([i for _, _, i in xz])
    out = {"city": {}, "resorts": {}}
    for c in m["courses"]:
        if c.get("kind") != "hand-picked":
            continue
        r = metrics(c["points"])
        near = spots_near(c["points"], tree, owner, spots)
        r["spots_near"] = dict(Counter(spots[i]["kind"] for i in near))
        r["spot_ids"] = near
        out["city"][c["name"]] = r
    print(f"city: {len(out['city'])} runs in {time.time() - t0:.1f}s", flush=True)
    for key in ("baker", "stevens", "crystal"):
        rm = json.loads((GAME / "resorts" / key / "manifest.json").read_text())
        out["resorts"][key] = {c["name"]: {**metrics(c["points"]), "rating": c.get("rating")} for c in rm["courses"]}
    print(f"resorts in {time.time() - t0:.1f}s", flush=True)
    out["faces"] = {}
    for key, names in FACES.items():
        runs = {r["name"]: r for r in json.loads((ROOT / "data/resorts" / key / "out/runs.json").read_text())["runs"]}
        for n in names:
            out["faces"][f"{key}: {n}"] = f = face(key, runs[n])
            print(f"  {key}: {n:28} {f}", flush=True)
    print(f"faces in {time.time() - t0:.1f}s", flush=True)
    out["resort_events"] = resort_events()
    out["big_air"] = b = big_air()
    print(f"big air: { {k: v for k, v in b.items() if k != 'rows'} } in {time.time() - t0:.1f}s", flush=True)
    for r in b["rows"]:
        print("   ", r)
    out["cross_fits"], out["slopestyle_fits"] = {}, {}
    rideable = {i for i, sp in spots.items() if sp["kind"] in ("rail", "flatbar", "stairs", "ledge", "bank")
                and (sp.get("engine_deg") or 0) <= 40 and (sp.get("height_m") or 0) <= 1.5}
    lines = [("seattle", c["name"], c["points"]) for c in m["courses"] if c.get("kind") == "hand-picked"]
    for key in ("baker", "stevens", "crystal"):
        rm = json.loads((GAME / "resorts" / key / "manifest.json").read_text())
        lines += [(key, c["name"], c["points"]) for c in rm["courses"]]
    for key, name, pts in lines:
        w = windows(pts, **CROSS)
        if w:
            out["cross_fits"][f"{key}: {name}"] = w
        if key == "seattle":
            w = windows(pts, **SLOPESTYLE, score=lambda P: len(set(spots_near(P, tree, owner, spots)) & rideable))
            if w:
                out["slopestyle_fits"][f"{key}: {name}"] = w
    print(f"cross fits {len(out['cross_fits'])}, slopestyle fits {len(out['slopestyle_fits'])} "
          f"in {time.time() - t0:.1f}s", flush=True)
    for k, w in sorted(out["slopestyle_fits"].items(), key=lambda kv: -kv[1]["score"]):
        print("  slopestyle", k, w)
    for k, w in out["cross_fits"].items():
        print("  cross", k, w)
    out["uw_street_line"] = s = routed(UW_LINE_VIA, spots, tree, owner)
    print(f"UW street line: { {k: v for k, v in s.items() if k not in ('points', 'spots')} } in {time.time() - t0:.1f}s")
    for sp in s["spots"]:
        print("   ", sp)
    path = ROOT / "data/out/game_loop_courses.json"
    path.write_text(json.dumps(out, indent=1))
    for name, r in out["city"].items():
        print(f"{name[:34]:34} L{r['length_m']:6} D{r['drop_m']:6} mean {r['mean_deg']:4} s30 {r['steepest_30m_deg']:4} "
              f"s100 {r['steepest_100m_deg']:4} climb {r['climb_m']:5}  {r['spots_near']}")
    print(f"wrote {path} in {time.time() - t0:.1f}s")


if __name__ == "__main__":
    main()
