"""The sample behind each street-spot rule's precision in the README: S8's kinds and the plaza ledges, against
full-density returns (returnkit.py, about 20 first returns per m2, where dsm_1m.tif has about one point per 4 m2).

Draws a seeded sample of each kind from data/out/street_spots.json, renders each to
data/out/street_spot_samples/<kind>_<n>.png to be read by eye, and scores them with street_spot_labels.json, which
holds each reading by the spot's first point. A sample a reading doesn't cover is listed as unread. Where a kind has
fewer spots than the sample, the sample is all of them.

The labels are an agent's reading of lidar, with no photographs. They say whether the returns show the thing, not
whether it can be ridden or is any fun. What counts as real, fixed before the sample was read:
- plaza_ledge: one level top 0.25 to 1.2 m over the ground on at least three quarters of the line, with a face on each
  side. Anything else is false, the arguable ones too: a fence, a row of separate planters, half a line.
- flatbar: returns on a level bar over the ground along the line. A bar the returns don't show is false.
- gap: the lip and the landing are ground at the step the spot says, with a road between and nothing in the way.
- wallride: a wall face of 2 m or more rising from the run-in, the run-in flat, nothing in the way.
- bank_to_wall: a plane of returns rising to a wall that stands 2 m over its top. Not a roof or a planted slope.
- roof_drop: a roof 2 to 5 m over the foot at the edge, not much pitched, and at least 4 m of clear ground below it.

The figures printed beside each are read off the returns, so they don't depend on the labels.

usage: 57_verify_street_spots.py [kind ...]
"""
import json
import sys
import time
from pathlib import Path

import matplotlib
import numpy as np
from shapely.geometry import LineString, Point

import returnkit
from config import OUT

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

LABELS = Path(__file__).with_name("street_spot_labels.json")
SHEETS = OUT / "street_spot_samples"
SEED = 20261103      # set when the rules froze, before this draw was read. 2026 was the draw the rules were tuned on.
SAMPLE = {"plaza_ledge": 23, "flatbar": 23, "gap": 23, "wallride": 23, "bank_to_wall": 23, "roof_drop": 23}
LINE_SHEET = 6       # plan, sections and along-the-line view: six to a sheet stay legible
SECTION_SHEET = 12


def key(s):
    return "%s %.1f %.1f" % (s["kind"], s["utm"][0][0], s["utm"][0][1])


def group(s):
    return "plaza_ledge" if s.get("from") == "plaza" else s["kind"]


def around(s, pad):
    """Every return within pad of the spot's points, and the spot's points as an array."""
    p = np.array(s["utm"])
    x0, y0 = p[:, :2].min(0) - pad
    x1, y1 = p[:, :2].max(0) + pad
    return returnkit.returns_in(x0, y0, x1, y1), p


def along_across(r, o, u):
    d = np.c_[r["x"] - o[0], r["y"] - o[1]]
    return d @ u, d @ np.array([-u[1], u[0]])


def line_figures(s, r, p):
    """Over the line, on last returns: how far its top reads over the ground, and how much of its length carries it."""
    ln = LineString(p[:, :2])
    last = r["rn"] == r["nr"]
    pts = np.c_[r["x"][last], r["y"][last]]
    z = r["z"][last]
    near = np.array([ln.distance(Point(q)) <= 0.45 for q in pts]) if len(pts) else np.zeros(0, bool)
    if not near.any():
        return {}
    g = float(np.percentile(z[near], 10))
    if s["kind"] == "flatbar":
        on = near & (z - g >= 0.4) & (z - g <= 1.3)
        return {"ground_m": round(float(g), 1), "bar_returns": int(on.sum()), "bar_per_m": round(float(on.sum()) / max(ln.length, 1.0), 1)}
    return {"top_over_ground_m": round(float(np.percentile(z[near], 90) - g), 2)}


def wall_figures(s, r, p):
    """A wallride's line is the run-in, so read the foot's flatness and what stands within 3 m of it."""
    ln = LineString(p[:, :2])
    last = r["rn"] == r["nr"]
    pts = np.c_[r["x"][last], r["y"][last]]
    z = r["z"][last]
    d = np.array([ln.distance(Point(q)) for q in pts])
    foot = d <= 0.5
    if not foot.any():
        return {}
    g = float(np.median(z[foot]))
    return {"foot_spread_m": round(float(np.ptp(np.percentile(z[foot], [10, 90]))), 2),
            "highest_within_3m": round(float(z[d <= 3.0].max() - g), 2)}


def gap_figures(s, r, p):
    a, b = p[0, :2], p[-1, :2]
    span = float(np.linalg.norm(b - a))
    u = (b - a) / span
    along, across = along_across(r, a, u)
    last = r["rn"] == r["nr"]
    lip = (np.abs(across) < 1.0) & (np.abs(along) < 1.0) & last
    land = (np.abs(across) < 1.0) & (np.abs(along - span) < 1.0) & last
    if not (lip.any() and land.any()):
        return {}
    zl, zb = float(np.percentile(r["z"][lip], 25)), float(np.percentile(r["z"][land], 25))
    path = (np.abs(across) < 1.0) & (along > 0) & (along < span)
    over = r["z"][path] - (zl + along[path] / span * (zb - zl))
    return {"step_m": round(zl - zb, 2), "in_path": int(((over > 0.3) & (over < 3.0)).sum())}


def bank_figures(s, r, p):
    top, bot = p[0, :2], p[-1, :2]
    span = float(np.linalg.norm(top - bot))
    u = (top - bot) / (span + 1e-9)
    along, across = along_across(r, top, u)
    last = r["rn"] == r["nr"]
    m = (np.abs(across) < 1.5) & (along <= 0) & (along >= -span) & last
    if m.sum() < 6:
        return {}
    fit = np.polyfit(along[m], r["z"][m], 1)
    past = (np.abs(across) < 1.5) & (along > 0) & (along <= 2.0)
    return {"deg": round(float(np.degrees(np.arctan(abs(fit[0])))), 1),
            "scatter_m": round(float(np.median(np.abs(r["z"][m] - np.polyval(fit, along[m])))), 3),
            "wall_over_m": round(float(np.percentile(r["z"][past], 90) - p[0, 2]), 2) if past.any() else None}


def roof_frame(s, r, p):
    """The edge's midpoint and the unit vector from the roof out over the landing: the higher side is the roof."""
    j = len(p) // 2
    t = p[min(j + 1, len(p) - 1), :2] - p[max(j - 1, 0), :2]
    t = t / (np.linalg.norm(t) + 1e-9)
    n = np.array([-t[1], t[0]])
    o = p[j, :2]
    d = np.c_[r["x"] - o[0], r["y"] - o[1]]
    along, across = d @ n, d @ t
    a = (np.abs(across) < 1.5) & (along < -2.5) & (along > -6.0)
    b = (np.abs(across) < 1.5) & (along > -1.0) & (along < 2.0)
    if a.any() and b.any() and np.median(r["z"][a]) < np.median(r["z"][b]):
        n = -n
    return o, n


def roof_figures(s, r, p):
    o, n = roof_frame(s, r, p)
    along, across = along_across(r, o, n)
    last = r["rn"] == r["nr"]
    roof = (np.abs(across) < 2) & (along < -2.5) & (along > -5.0)
    foot = (np.abs(across) < 2) & (along > -1.0) & (along < 1.0) & last
    land = (np.abs(across) < 2) & (along > 0.0) & (along < 4.0)
    if not (roof.any() and foot.any()):
        return {}
    g = float(np.median(r["z"][foot]))
    return {"roof_over_foot_m": round(float(np.median(r["z"][roof])) - g, 2),
            "landing_p95_m": round(float(np.percentile(r["z"][land] - g, 95)), 2) if land.any() else None}


def read(s):
    kind = group(s)
    r, p = around(s, 12.0 if kind in ("roof_drop", "bank_to_wall", "gap") else 8.0)
    return r, p, {"gap": gap_figures, "bank_to_wall": bank_figures, "roof_drop": roof_figures, "wallride": wall_figures}.get(kind, line_figures)(s, r, p)


def title(s, idx):
    keep = ("length_m", "gap_m", "step_m", "drop_m", "height_m", "run_m", "deg", "wall_over_m")
    return f"{idx}: " + " ".join(f"{k.rsplit('_', 1)[0]} {s[k]}" for k in keep if k in s)


def draw_lines(items, kind, n):
    """Plan of last returns, sections at a fifth, a half and four fifths of the line, and the returns along it."""
    fig, axes = plt.subplots(len(items), 3, figsize=(19, 4.2 * len(items)), dpi=80, squeeze=False, gridspec_kw={"width_ratios": [1, 1, 1.6]})
    for row, (idx, s, r, p, f) in enumerate(items):
        ln = LineString(p[:, :2])
        last = r["rn"] == r["nr"]
        o = np.array(ln.interpolate(0.5, normalized=True).coords[0])
        ref = float(np.median(p[:, 2]))
        a, c, b = axes[row]
        a.scatter(r["x"][last] - o[0], r["y"][last] - o[1], c=np.clip(r["z"][last] - ref, -0.6, 1.6), s=9, cmap="turbo")
        a.plot(p[:, 0] - o[0], p[:, 1] - o[1], "k-", lw=0.7)
        half = ln.length / 2 + 2
        a.set_aspect("equal")
        a.set_xlim(-half, half)
        a.set_ylim(-half, half)
        a.set_title(title(s, idx) + "  " + " ".join(f"{k.rsplit('_', 1)[0]} {v}" for k, v in f.items()), fontsize=9)
        for frac, col in ((0.2, "tab:blue"), (0.5, "tab:orange"), (0.8, "tab:green")):
            q = np.array(ln.interpolate(frac, normalized=True).coords[0])
            q2 = np.array(ln.interpolate(min(frac + 0.05, 1.0), normalized=True).coords[0])
            t = (q2 - q) / (np.linalg.norm(q2 - q) + 1e-9)
            al, ac = along_across(r, q, t)
            m = (np.abs(al) < 0.6) & last
            c.scatter(ac[m], r["z"][m] - ref, s=9, c=col)
        c.set_xlim(-5, 5)
        c.set_ylim(-1.5, 4.0 if kind == "wallride" else 2.0)
        c.grid(alpha=0.3)
        pts = np.c_[r["x"][last], r["y"][last]]
        near = np.array([ln.distance(Point(q)) < 0.45 for q in pts])
        d = np.array([ln.project(Point(q)) for q in pts[near]])
        b.scatter(d, r["z"][last][near] - ref, s=10, c="tab:blue")
        b.set_title("returns within 0.45 m of the line, along it", fontsize=9)
        b.grid(alpha=0.3)
    fig.tight_layout()
    return save(fig, kind, n)


def draw_sections(items, kind, n):
    """Plan of last returns and a section down the spot's own axis: lip to landing, top to foot, roof to landing."""
    rows = int(np.ceil(len(items) / 3))
    fig, axes = plt.subplots(rows, 6, figsize=(20, 3.3 * rows), dpi=85, gridspec_kw={"width_ratios": [1, 1.25] * 3}, squeeze=False)
    for ax in axes.flat:
        ax.axis("off")
    for i, (idx, s, r, p, f) in enumerate(items):
        a, b = axes[i // 3, (i % 3) * 2], axes[i // 3, (i % 3) * 2 + 1]
        a.axis("on")
        b.axis("on")
        if kind == "roof_drop":
            o, u = roof_frame(s, r, p)
            half, top = 10.0, 8.0
        else:
            o, u = p[0, :2], (p[-1, :2] - p[0, :2]) / (np.linalg.norm(p[-1, :2] - p[0, :2]) + 1e-9)
            half, top = 12.0, 8.0
        along, across = along_across(r, o, u)
        last = r["rn"] == r["nr"]
        ref = float(p[0, 2])
        R = 12.0
        a.scatter(r["x"][last] - o[0], r["y"][last] - o[1], c=np.clip(r["z"][last] - ref, -3.0, 6.0), s=2, cmap="turbo")
        a.plot(p[:, 0] - o[0], p[:, 1] - o[1], "w-", lw=1.1)
        a.plot(p[:, 0] - o[0], p[:, 1] - o[1], "k--", lw=0.6)
        a.plot(*(p[0, :2] - o), "k^", ms=4)
        a.set_aspect("equal")
        a.set_xlim(-R, R)
        a.set_ylim(-R, R)
        a.tick_params(labelsize=6)
        a.set_title(title(s, idx), fontsize=8)
        m = np.abs(across) < 1.0
        b.scatter(along[m], r["z"][m] - ref, s=3, c=np.where(r["nr"][m] > 1, "tab:green", "tab:blue"))
        b.set_xlim(-half, half)
        b.axvline(0, color="gray", lw=0.4)
        b.axhline(0, color="gray", lw=0.4)
        b.set_ylim(-6.0 if kind != "roof_drop" else -2.0, top)
        if kind != "roof_drop":
            b.plot([0, np.linalg.norm(p[-1, :2] - p[0, :2])], [0, p[-1, 2] - p[0, 2]], "r-", lw=0.8)
        b.tick_params(labelsize=6)
        b.set_title(" ".join(f"{k.rsplit('_', 1)[0]} {v}" for k, v in f.items()), fontsize=7)
    fig.tight_layout(pad=0.3)
    return save(fig, kind, n)


def save(fig, kind, n):
    SHEETS.mkdir(parents=True, exist_ok=True)
    path = SHEETS / f"{kind}_{n}.png"
    fig.savefig(path)
    plt.close(fig)
    return path


def main():
    t0 = time.time()
    spots = json.loads((OUT / "street_spots.json").read_text())["spots"]
    labels = json.loads(LABELS.read_text()) if LABELS.exists() else {}
    want = sys.argv[1:] or list(SAMPLE)
    table = {}
    for kind in want:
        t = time.time()
        pool = sorted((s for s in spots if group(s) == kind), key=key)
        take = np.random.default_rng(SEED).permutation(len(pool))[:SAMPLE[kind]]
        items, rows = [], []
        for idx in take:
            s = pool[idx]
            r, p, f = read(s)
            items.append((len(items), s, r, p, f))
            rows.append({"key": key(s), "id": s["id"], "name": s.get("name"), "figures": f, "label": labels.get(key(s))})
        step = LINE_SHEET if kind in ("plaza_ledge", "flatbar", "wallride") else SECTION_SHEET
        for n in range(0, len(items), step):
            draw = draw_lines if step == LINE_SHEET else draw_sections
            print(draw(items[n:n + step], kind, n // step), flush=True)
        read_ = [x for x in rows if x["label"]]
        good = sum(bool(x["label"]["real"]) for x in read_)
        table[kind] = {"count": len(pool), "sample": len(rows), "read": len(read_), "real": int(good),
                       "precision": round(good / len(read_), 2) if read_ else None}
        for i, x in enumerate(rows):
            lab = x["label"] or {}
            print(f"  {i:2d} {x['key']}  {x['figures']}  {lab.get('real', 'unread')}  {lab.get('why', '')}")
        print(f"{kind}: {table[kind]} in {time.time() - t:.1f}s", flush=True)
    (OUT / "street_spot_samples.json").write_text(json.dumps(table, indent=1))
    print(json.dumps(table, indent=1))
    print(f"total {time.time() - t0:.1f}s")


if __name__ == "__main__":
    main()
