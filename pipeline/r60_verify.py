"""Check each ski-area map against what the resort publishes -> data/resorts/verify_report.json.

usage: r60_verify.py   (after r50_export.py and the ride test, game/tools/test_runs.gd --scene ...)

Against resort_spec.json, which was written down from the resorts' own pages and trail maps before
any map was built:
  elevations   each published elevation, measured on the map at the OSM feature it names (the
               highest ground within PEAK_M of a peak node, the ground at a lift's end, the lowest
               ground under a lodge): pass within ELEV_M (10 m). Peaks are also compared with
               OSM's ele tag where mappers set one. Published feet are taken as NAVD88.
  vertical     the map's summit minus its base (the points the resort's summit and base figures name)
               against the published vertical: pass within VERT_SHARE (3 %)
  lifts        each lift on the trail map's lift table found in OSM by name, and its vertical rise on the
               map (ground at the bottom end to ground at the top end) against the table: pass within
               LIFT_M (10 m) or LIFT_SHARE (5 %)
  runs         every named run on the trail map is a run on the map, under its OSM name, an alias or traced
               (resort_spec.json, K2), or is listed with the reason it is not (no OSM way by that name, or
               dropped by r40_runs.py with its reason)
  ride         the autopilot's ride of every run under the game's physics (test_runs.gd): every run
               finishes, at most 12 m off its line, never held below 0.6 m/s for 3 s, no hit over 8 m/s
"""
import json
import sys

import geopandas as gpd
import numpy as np
import shapely

from config import ROOT
from r40_runs import match, norm
from resortkit import Grid
from resorts import RESORT_DATA, Resort, keys

FT = 0.3048
ELEV_M = 10.0
VERT_SHARE = 0.03
LIFT_M, LIFT_SHARE = 10.0, 0.05
PEAK_M = 30.0
SPEC = json.loads((ROOT / "pipeline" / "resort_spec.json").read_text())


def lift_named(lifts, name):
    n = norm(name)
    for d in lifts:
        if d["name"] and (norm(d["name"]) == n or norm(d["name"]).startswith(n) or n.startswith(norm(d["name"]))):
            return d
    return None


def measure(r, g, at, lifts):
    """Map height (true m) at a spec point's OSM anchor, and what it was measured at."""
    if not at:
        return None, "no OSM feature to measure at"
    osm = r.work / "osm.gpkg"
    if "peak" in at:
        pk = gpd.read_file(osm, layer="peaks")
        hit = pk[pk.name == at["peak"]]
        if not len(hit):
            return None, f"no OSM peak named {at['peak']}"
        p = hit.geometry.iloc[0]
        xs, ys = np.meshgrid(np.arange(-PEAK_M, PEAK_M + 1, 1.0), np.arange(-PEAK_M, PEAK_M + 1, 1.0))
        ok = np.hypot(xs, ys) <= PEAK_M
        z = g.sample(g.dem, p.x + xs[ok], p.y + ys[ok])
        ele = hit["ele"].iloc[0]
        return float(z.max()), {"at": f"peak {at['peak']} (highest ground within {PEAK_M:.0f} m)",
                                "osm_ele_m": float(ele) if isinstance(ele, str) and ele.replace(".", "").isdigit() else None}
    if "lift_top" in at or "lift_bottom" in at:
        name = at.get("lift_top") or at.get("lift_bottom")
        d = lift_named(lifts, name)
        if d is None:
            return None, f"no OSM lift named {name}"
        e, n = d["top_utm"] if "lift_top" in at else d["bottom_utm"]
        return float(g.ground(e, n)), {"at": f"{name} {'top' if 'lift_top' in at else 'bottom'} end"}
    if "building" in at:
        b = gpd.read_file(osm, layer="buildings")
        hit = b[b.name == at["building"]]
        if not len(hit):
            return None, f"no OSM building named {at['building']}"
        poly = hit.geometry.iloc[0]
        x0, y0, x1, y1 = poly.bounds
        X, Y = [a.ravel() for a in np.meshgrid(np.arange(x0, x1, 1.0), np.arange(y0, y1, 1.0))]
        inside = shapely.contains_xy(poly, X, Y)
        return float(g.sample(g.dem, X[inside], Y[inside]).min()), {"at": f"lowest ground under {at['building']}"}
    return None, "unknown anchor"


def verify(key):
    r = Resort(key)
    spec = SPEC[key]
    g = Grid(r)
    man = json.loads((r.game / "manifest.json").read_text())
    lifts = man["lifts"]
    rep = {"title": r.title}
    # elevations
    pts = []
    for p in spec["points"]:
        z, how = measure(r, g, p.get("at"), lifts)
        pub = p["ft"] * FT
        row = {"name": p["name"], "published_ft": p["ft"], "published_m": round(pub, 1), "source": p["source"]}
        if z is None:
            row.update(map_m=None, result="not measured", why=how)
        else:
            row.update(map_m=round(z, 1), diff_m=round(z - pub, 1), **how,
                       result="pass" if abs(z - pub) <= ELEV_M else "fail")
            if p.get("alt_ft"):
                row["diff_from_alt_m"] = round(z - p["alt_ft"] * FT, 1)
        if p.get("also_at"):
            z2, how2 = measure(r, g, p["also_at"], lifts)
            if z2 is not None:
                row["also"] = {**how2, "map_m": round(z2, 1), "diff_m": round(z2 - pub, 1),
                               "within": abs(z2 - pub) <= ELEV_M}
        pts.append(row)
    rep["elevations"] = pts
    # vertical: the map's summit and base, at the points the resort's summit and base figures name
    by_ft = {p["ft"]: q for p, q in zip(spec["points"], pts)}
    top, base = by_ft.get(spec["summit_ft"]), by_ft.get(spec["base_ft"])
    if top and base and top["map_m"] is not None and base["map_m"] is not None:
        v = top["map_m"] - base["map_m"]
        pub = spec["vertical_ft"] * FT
        rep["vertical"] = {"summit": top["name"], "base": base["name"], "map_m": round(v, 1), "published_m": round(pub, 1),
                           "published_ft": spec["vertical_ft"], "source": spec["vertical_source"],
                           "share_off": round((v - pub) / pub, 3),
                           "published_summit_minus_base_m": round((spec["summit_ft"] - spec["base_ft"]) * FT, 1),
                           "result": "pass" if abs(v - pub) <= VERT_SHARE * pub else "fail"}
    # lifts
    rows = []
    for name, ft in spec["lifts"].get("vertical_ft", {}).items():
        d = lift_named(lifts, name)
        if d is None:
            rows.append({"name": name, "published_m": round(ft * FT, 1), "result": "not in OSM"})
            continue
        pub = ft * FT
        ok = abs(d["vertical_m"] - pub) <= max(LIFT_M, LIFT_SHARE * pub)
        rows.append({"name": name, "osm_name": d["name"], "published_m": round(pub, 1), "map_m": d["vertical_m"],
                     "diff_m": round(d["vertical_m"] - pub, 1), "towers_from_osm": d.get("towers_from_osm_pylons"),
                     "result": "pass" if ok else "fail"})
    rep["lifts"] = {"published_count": spec["lifts"]["count"], "chairs_and_gondolas_in_osm": len(lifts), "verticals": rows}
    # runs
    runs = json.loads((r.out / "runs.json").read_text())
    kept = {t: d for d in runs["runs"] for t in (d.get("trail_map_names") or [d.get("trail_map_name")]) if t}
    dropped = {match(d["name"], list(spec["runs"]))[0]: d for d in runs["log"] if d["action"] == "dropped"}
    osm_names = sorted({d["name"] for d in runs["log"]})
    table = []
    for name in spec["runs"]:
        if name in kept:
            d = kept[name]
            how = "traced" if d.get("traced") == "trail map" else "osm way, named from the map" if d.get("traced") else \
                "alias" if name != d["name"] and name in spec.get("trail_map_aliases", {}).get(d["name"], []) else "name"
            table.append({"trail_map": name, "map_run": d["name"], "result": "on the map", "by": how})
        elif name in dropped:
            table.append({"trail_map": name, "result": "dropped", "why": dropped[name].get("reason")})
        else:
            best, score = max(((n, match(name, [n])[1]) for n in osm_names), key=lambda t: t[1], default=(None, 0))
            table.append({"trail_map": name, "result": "not in OSM", "closest_osm_name": best, "score": score})
    on = sum(t["result"] == "on the map" for t in table)
    rep["runs"] = {"trail_map_runs": len(table), "on_the_map": on, "runs_on_the_map": len(runs["runs"]),
                   "published_count": spec["runs_published"].get("count"), "table": table,
                   "osm_runs_not_on_the_trail_map": sorted(d["name"] for d in runs["runs"] if not d.get("trail_map_name") and not d.get("event")),
                   "traced": [d["name"] for d in runs["runs"] if d.get("traced")],
                   "snapped": [d["name"] for d in runs["log"] if d["action"] == "snapped"],
                   "dropped": [(d["name"], d.get("reason")) for d in runs["log"] if d["action"] == "dropped"],
                   "slope_outliers": [(d["name"], d["slope_outlier"]) for d in runs["log"] if d.get("slope_outlier")]}
    # ride
    ride_out = r.game / "ride_test_out.json"
    if ride_out.exists():
        res = json.loads(ride_out.read_text())
        rep["ride"] = {"runs": len(res), "pass": sum(x["pass"] for x in res),
                       "failures": [{k: x[k] for k in ("name", "result", "max_offset_m", "worst_hit_ms")} | {
                           "hits": [h["collider"] for h in x["hits"]]} for x in res if not x["pass"]]}
    return rep


# Published figures the README shows to be the trail maps' own labels, not the ground's (README, Checks against what
# the resorts publish).
ACCEPTED = {("crystal", "The Throne"): "the map labels it 6,600 ft; the lidar and OSM's ele put it at 2091-2094 m"}


def failures(key, rep):
    """What failed in one area's report: an elevation (unless it is in ACCEPTED, or its also_at point is within),
    the vertical, a lift, or a run the autopilot failed to ride."""
    out = [f"elevation {p['name']}" for p in rep["elevations"] if p["result"] == "fail"
           and (key, p["name"]) not in ACCEPTED and not p.get("also", {}).get("within")]
    if rep.get("vertical", {}).get("result") == "fail":
        out.append("vertical")
    out += [f"lift {l['name']}" for l in rep["lifts"]["verticals"] if l["result"] == "fail"]
    out += [f"ride {f['name']}" for f in rep.get("ride", {}).get("failures", [])]
    return out


def main():
    out = {}
    failed = []
    for key in keys([]):
        out[key] = verify(key)
        rep = out[key]
        ev = rep["elevations"]
        print(f"{rep['title']}:")
        for p in ev:
            print(f"  {p['name']:52s} published {p['published_m']:7.1f} m  map {p['map_m'] if p['map_m'] is not None else '-':>7}"
                  f"  {p.get('diff_m', ''):>6}  {p['result']}"
                  f"{'  (at ' + p['also']['at'] + ': ' + str(p['also']['diff_m']) + ' m)' if 'also' in p else ''}")
        if "vertical" in rep:
            v = rep["vertical"]
            print(f"  vertical {v['map_m']} m vs {v['published_m']} m ({v['share_off'] * 100:+.1f}%) {v['result']}")
        for l in rep["lifts"]["verticals"]:
            print(f"  lift {l['name']:24s} {l.get('map_m', '-')!s:>7} vs {l['published_m']:6.1f} m  {l['result']}")
        ru = rep["runs"]
        print(f"  runs: {ru['on_the_map']}/{ru['trail_map_runs']} trail-map runs on the map; "
              f"{len(ru['osm_runs_not_on_the_trail_map'])} more from OSM; missing: "
              f"{[t['trail_map'] for t in ru['table'] if t['result'] != 'on the map']}")
        if "ride" in rep:
            print(f"  ride: {rep['ride']['pass']}/{rep['ride']['runs']} pass; failures {rep['ride']['failures']}")
        rep["failures"] = failures(key, rep)
        failed += [f"{key}: {f}" for f in rep["failures"]]
    (RESORT_DATA / "verify_report.json").write_text(json.dumps(out, indent=1))
    if failed:
        sys.exit(f"r60_verify: {len(failed)} checks failed: {'; '.join(failed)}")
    print("r60_verify: every check passes, bar the accepted")


if __name__ == "__main__":
    main()
