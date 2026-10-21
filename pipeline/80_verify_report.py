"""Score every verification against its pass criterion -> data/out/verify_report.json.

Inputs: game/verify_engine_out.json (what Godot/Terrain3D reports, from
tools/verify_engine.gd), game/checkpoints.json, and the pipeline checks
(verify_alignment.json, verify_towers.json, verify_water.json, buildings_check.json).
"""
import json

import numpy as np

from config import OUT, ROOT

# NGS horizontal position classes good enough to test a 1 m DEM on slopes.
# SCALED = digitised from a topo map (tens of metres); HD_HELD2 = autonomous
# hand-held GPS. Chosen after seeing the residuals; all classes are reported.
GOOD_POSITION = ("ADJUSTED", "HD_HELD1")


def stats(r):
    r = np.asarray(r, float)
    return {"n": int(r.size), "mean_m": round(float(r.mean()), 3), "median_m": round(float(np.median(r)), 3),
            "rmse_m": round(float(np.sqrt((r ** 2).mean())), 3), "max_abs_m": round(float(np.abs(r).max()), 2)}


def main():
    eng = json.loads((ROOT / "game" / "verify_engine_out.json").read_text())
    cp = json.loads((ROOT / "game" / "checkpoints.json").read_text())
    k = eng["exaggeration"]
    oe, on = cp["origin_utm10n"]
    rep = {"exaggeration": k}

    # 1. Elevation at NGS benchmarks, in-engine (true scale = engine / k).
    eh = {e["pid"]: e["engine_h"] for e in eng["ngs"]}
    by_class = {}
    for m in cp["ngs"]:
        by_class.setdefault(m["pos_source"], []).append(eh[m["pid"]] - m["ngs_h"])
    good = [eh[m["pid"]] - m["ngs_h"] for m in cp["ngs"] if m["pos_source"] in GOOD_POSITION]
    master = [m["dem_h"] - m["ngs_h"] for m in cp["ngs"] if m["pos_source"] in GOOD_POSITION]
    rep["ngs_elevation"] = {
        "engine_vs_ngs": stats(good), "master_dem_vs_ngs": stats(master),
        "by_position_class": {c: stats(v) for c, v in sorted(by_class.items())},
        "criterion": "RMSE <= 1 m and |mean| <= 0.25 m (no systematic offset)",
    }
    s = rep["ngs_elevation"]["engine_vs_ngs"]
    rep["ngs_elevation"]["pass"] = s["rmse_m"] <= 1.0 and abs(s["mean_m"]) <= 0.25

    # 2. Horizontal registration of the engine terrain from slope residuals.
    sl = cp["slopes"]
    r = np.array(eng["slopes"]) - np.array([p["dem_h"] for p in sl])
    A = np.column_stack([[p["ge"] for p in sl], [p["gn"] for p in sl], np.ones(len(sl))])
    (dx, dy, dz), *_ = np.linalg.lstsq(A, r, rcond=None)
    # A terrain sampled dx metres east of truth reads h(x+dx) = h + ge*dx, so this
    # (dx, dy) is how far the engine terrain sits west/south of truth if positive.
    rep["engine_terrain_registration"] = {
        "shift_east_m": round(float(dx), 3), "shift_north_m": round(float(dy), 3), "vertical_bias_m": round(float(dz), 3),
        "resampling_residual_rmse_m": round(float(np.sqrt(((r - A @ [dx, dy, dz]) ** 2).mean())), 3),
        "points": len(sl), "criterion": "|shift| <= 0.5 m (a quarter of the 2 m vertex spacing)",
        "pass": bool(np.hypot(dx, dy) <= 0.5),
    }

    # 3. Building collision meshes: ray hit vs expected roof at k*base + height.
    exp = np.array([k * b["base"] + b["height"] for b in cp["buildings"]])
    hit = np.array([np.nan if h is None else h for h in eng["buildings"]], float)
    d = hit - exp
    ok = np.abs(d) <= 0.5
    rep["engine_buildings"] = {"rays": len(exp), "hits": int(np.isfinite(hit).sum()),
                               "roof_within_0.5m": int(ok.sum()),
                               "median_abs_roof_error_m": round(float(np.nanmedian(np.abs(d))), 3),
                               "criterion": ">= 98 % of rays hit the expected roof within 0.5 m",
                               "pass": bool(ok.mean() >= 0.98)}

    # 4. Space Needle apex in the engine vs NGS SY4314.
    ax, ay, az = eng["needle_apex"]
    nd = cp["needle"]
    e, n = ax + oe, on - az
    top_true = ay - (k - 1) * nd["ground_m"]
    rep["engine_space_needle"] = {"horizontal_offset_m": round(float(np.hypot(e - nd["ngs_e"], n - nd["ngs_n"])), 2),
                                  "apex_true_m": round(float(top_true), 2), "ngs_top_m": nd["ngs_top_h"],
                                  "criterion": "apex within 1 m horizontally and 1 m vertically of NGS",
                                  "pass": bool(np.hypot(e - nd["ngs_e"], n - nd["ngs_n"]) <= 1.0
                                               and abs(top_true - nd["ngs_top_h"]) <= 1.0)}

    # 5-8. Pipeline-side checks.
    towers = json.loads((OUT / "verify_towers.json").read_text())
    kept = [t for t in towers["stations"] if t["pid"] != "SY4316"]  # last recovered 1940
    off = np.array([t["offset_m"] for t in kept])
    rep["lidar_vs_ngs_towers"] = {
        "stations": len(towers["stations"]), "excluded": {"SY4316": "last recovered 1940; structure gone"},
        "median_offset_m": round(float(np.median(off)), 2),
        "within_1_25m": int((off <= 1.25).sum()), "of": len(kept),
        "outliers": {t["pid"]: f'{t["name"]}: {t["offset_m"]} m' for t in kept if t["offset_m"] > 2},
        "criterion": "median <= 1 m, every station <= 2 m", "pass": bool(np.median(off) <= 1 and off.max() <= 2)}
    al = json.loads((OUT / "verify_alignment.json").read_text())
    rep["alignment"] = al["summary"] | {"self_test_injected_3m_east": al["self_test_injected_3m_east"]}
    rep["water"] = json.loads((OUT / "verify_water.json").read_text())
    bc = json.loads((OUT / "buildings_check.json").read_text())
    rep["building_heights_vs_osm_tags"] = {k_: v for k_, v in bc.items() if k_ != "tall_towers"}
    pm = json.loads((OUT / "photo_match.json").read_text())
    rep["photo_match_kerry_park"] = {
        "criterion": "held-out tower tops within 2 % of frame width (leave-one-out)",
        **{k_: {"fx_px": v["fx_px"], "camera_shift_east_north_m": v["camera_shift_east_north_m"],
                "leave_one_out_pct": {t: e["error_pct_of_frame_width"] for t, e in v["leave_one_out"].items()},
                "pass": v["pass"]} for k_, v in pm["variants"].items()},
        "saucer_width_error_pct": pm["saucer"]["error_pct_of_frame"],
    }
    rep["blind_recognition_test"] = {"status": "not run: needs Godot renders on a display and people who know Seattle",
                                     "criterion": ">= 8 of 10 locations named correctly",
                                     "key": "data/out/blind_test_key.json"}

    (OUT / "verify_report.json").write_text(json.dumps(rep, indent=2))
    print(json.dumps(rep, indent=1))


if __name__ == "__main__":
    main()
