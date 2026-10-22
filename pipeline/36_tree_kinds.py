"""Deciduous or conifer for every lidar tree -> data/out/tree_kinds.npz (row-aligned with trees.npz).

The map is mid-winter, so the kind is the tree's winter look: "conifer" keeps its foliage and is
drawn as the snow-laden conifer; "deciduous" is bare and drawn as the winter deciduous tree
(treekit.py). Larches, dawn redwoods, bald cypresses and ginkgos are bare in winter (deciduous);
broadleaf evergreens (madrone, holly, southern magnolia, laurels, palms) keep their leaves and get
the evergreen (conifer) model.

Ground truth: the City of Seattle tree inventories, with species.
  - SDOT Trees: the Seattle Department of Transportation street-tree inventory, ArcGIS item
    db783659194f47ef8fbd8e010c102809, feature service SDOT_Trees_CDL layer 0 (feature class
    SDOT.V_TREES, refreshed daily), Seattle GeoData. ~277k rows, all statuses.
  - Seattle Parks and Recreation trees (DPR.TREES_PT) from the city's Combined Tree Point view,
    ArcGIS item 15ca3b333b984fef8fda342ab0bba4d0 (rows with SOURCE_DEPT = Parks; ~25k).
  Publisher: City of Seattle (Seattle Department of Transportation). Licence: published as public
  open data under the City of Seattle Open Data Program; the items carry only the City's
  disclaimer ("The City of Seattle makes no representation or warranty as to its accuracy ...").
  The download goes once to data/raw/seattle_trees/ (untrusted data: parsed as JSON only, never
  executed) with meta.json (query URLs, time); later runs reuse it, so a run is reproducible.

Steps
  1. Inventory trees that stood when the lidar was flown (King County 2021: April-September 2021):
     in service, or removed after the flight; not planted after it.
  2. Match them to lidar tree tops (35_trees.py): mutual nearest neighbours within MATCH_M. A match
     is a training label if the inventory tree is at least MIN_DBH_IN and no inventory tree of the
     other kind stands under the crown.
  3. Crown features of every lidar tree from the 1 m canopy height model (dsm_1m - dem_1m) and the
     NAIP red/NIR tiles 35_trees.py downloaded: height, crown radius, the crown profile on rings at
     fractions of the radius, apex sharpness, crown roughness and gaps, red, NIR and NDVI.
  4. A gradient-boosted classifier (shallow trees, balanced class weights, so the street-tree
     majority of deciduous trees does not set the prior for forests) on the matched trees.
     Held-out accuracy: 5-fold cross-validation grouped by 2 km blocks, so no block is both
     trained and tested on (neighbouring street trees share species).
  5. Every unmatched lidar tree takes the classifier's kind; matched trees take their species'.

Writes data/out/tree_kinds.npz, row i = trees.npz row i: kind (uint8, 0 conifer, 1 deciduous),
p_deciduous (classifier, float16), source (0 classifier, 1 SDOT Trees, 2 Parks trees), taxon (index
into taxa, the inventory's scientific name, -1 unmatched), n_trees; data/out/tree_kinds_check.json
(held-out scores, counts, feature importance); data/work/tree_features.npz (feature cache).

usage: 36_tree_kinds.py   (python -I is fine: the pipeline directory is put on sys.path)
"""
import json
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import numpy as np  # noqa: E402

from config import OUT, RAW, WORK  # noqa: E402

INV_DIR = RAW / "seattle_trees"
SERVICE = "https://services.arcgis.com/ZOyb2t4B0UYuYNYH/arcgis/rest/services"
LAYERS = {
    "sdot": (f"{SERVICE}/SDOT_Trees_CDL/FeatureServer/0", "1=1",
             "OBJECTID,UNITID,SCIENTIFIC_NAME,GENUS,COMMON_NAME,DIAM,TREEHEIGHT,CURRENT_STATUS,"
             "CURRENT_STATUS_DATE,PLANTED_DATE"),
    "spr": (f"{SERVICE}/Combined_Tree_Point/FeatureServer/0", "SOURCE_DEPT='Seattle Parks and Recreation'",
            "OBJECTID,SPR_UNIT_ID,SCIENTIFIC_NAME,COMMON_NAME,DBH,SOURCE_DEPT"),
}
PAGE = 2000


# ---------------------------------------------------------------- inventory ---

def _get_json(url, tries=6):
    for attempt in range(tries):
        try:
            with urllib.request.urlopen(url, timeout=120) as r:
                d = json.load(r)
            if "error" in d:
                raise OSError(d["error"])
            return d
        except Exception as e:  # dropped connection or a transient service error
            print(f"  attempt {attempt + 1}: {e}", flush=True)
            time.sleep(3 * (attempt + 1))
    raise OSError(f"failed: {url}")


def fetch():
    """Download both inventories page by page (EPSG:32610 points) into data/raw/seattle_trees/."""
    meta_p = INV_DIR / "meta.json"
    if meta_p.exists() and json.loads(meta_p.read_text()).get("complete"):
        return json.loads(meta_p.read_text())
    INV_DIR.mkdir(parents=True, exist_ok=True)
    t0 = time.time()
    meta = {"downloaded_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "layers": {}}
    for name, (url, where, fields) in LAYERS.items():
        q = {"where": where, "returnCountOnly": "true", "f": "json"}
        total = _get_json(f"{url}/query?{urllib.parse.urlencode(q)}")["count"]
        pages = []
        for off in range(0, total, PAGE):
            p = INV_DIR / f"{name}_{off:07d}.json"
            pages.append(p.name)
            if p.exists():
                continue
            q = {"where": where, "outFields": fields, "outSR": "32610", "orderByFields": "OBJECTID",
                 "resultOffset": str(off), "resultRecordCount": str(PAGE), "returnGeometry": "true", "f": "json"}
            d = _get_json(f"{url}/query?{urllib.parse.urlencode(q)}")
            p.with_suffix(".part").write_text(json.dumps(d))
            p.with_suffix(".part").rename(p)
            time.sleep(0.3)
        meta["layers"][name] = {"url": url, "where": where, "fields": fields, "count": total, "pages": pages}
        print(f"  {name}: {total} rows in {len(pages)} pages, {time.time() - t0:.0f}s", flush=True)
    meta["complete"] = True
    meta_p.write_text(json.dumps(meta, indent=1))
    return meta


# ---------------------------------------------------------------- features ----

BLOCK, HALO = 2000, 32
RINGS = (0.25, 0.5, 0.75, 1.0, 1.25)   # sample rings, fractions of the crown radius
APEX = (1.0, 2.0, 3.0)                 # apex rings, metres
NANG = 16
NODATA = -9999.0


def _bilinear(a, rows, cols):
    """a sampled at fractional (row, col) cell-centre coordinates, edges clamped."""
    rows = np.clip(rows, 0, a.shape[0] - 1.001)
    cols = np.clip(cols, 0, a.shape[1] - 1.001)
    r0, c0 = rows.astype(int), cols.astype(int)
    fr, fc = rows - r0, cols - c0
    return ((a[r0, c0] * (1 - fc) + a[r0, c0 + 1] * fc) * (1 - fr)
            + (a[r0 + 1, c0] * (1 - fc) + a[r0 + 1, c0 + 1] * fc) * fr)


def features(trees):
    """Crown features of every lidar tree -> (names, float32 array [n, len(names)])."""
    import rasterio
    from rasterio.windows import Window, from_bounds
    from scipy import ndimage

    e, n = trees["e"], trees["n"]
    h, r = trees["height"].astype(np.float64), trees["radius"].astype(np.float64)
    names = (["height", "radius", "r_over_h", "ndvi_crown"]
             + [f"ring{f:.2f}_mean" for f in RINGS] + [f"ring{f:.2f}_std" for f in RINGS]
             + [f"apex_drop{d:.0f}m" for d in APEX]
             + ["apex_excess", "gap_frac", "roughness", "red", "nir", "ndvi_core", "nir_std", "red_std"])
    X = np.full((len(e), len(names)), np.nan, np.float32)
    ang = np.linspace(0, 2 * np.pi, NANG, endpoint=False)
    ca, sa = np.cos(ang), np.sin(ang)
    vrt = RAW / "naip_ndvi" / "naip.vrt"
    t0 = time.time()
    with rasterio.open(OUT / "dem_1m.tif") as dem, rasterio.open(OUT / "dsm_1m.tif") as dsm, \
            rasterio.open(vrt) as nv:
        x0g, y0g = dem.transform.c, dem.transform.f
        bx = np.floor((e - x0g) / BLOCK).astype(int)
        by = np.floor((y0g - n) / BLOCK).astype(int)
        keys = by * 1000 + bx
        order = np.argsort(keys, kind="stable")
        cuts = np.nonzero(np.diff(keys[order]))[0] + 1
        groups = np.split(order, cuts)
        for gi, idx in enumerate(groups, 1):
            i, j = by[idx[0]], bx[idx[0]]
            win = Window(j * BLOCK - HALO, i * BLOCK - HALO, BLOCK + 2 * HALO, BLOCK + 2 * HALO)
            a = dem.read(1, window=win, boundless=True, fill_value=NODATA)
            s = dsm.read(1, window=win, boundless=True, fill_value=NODATA)
            chm = np.where((a != NODATA) & (s != NODATA), s - a, 0.0).astype(np.float32)
            np.clip(chm, 0.0, 90.0, out=chm)
            sm = ndimage.gaussian_filter(chm, 1.5)
            wx0, wy0 = x0g + j * BLOCK - HALO, y0g - i * BLOCK + HALO   # window top-left corner
            bounds = (wx0, wy0 - win.height, wx0 + win.width, wy0)
            rn = nv.read(window=from_bounds(*bounds, nv.transform), out_shape=(2, win.height // 2, win.width // 2),
                         boundless=True, fill_value=0).astype(np.float32)
            ce, cn = e[idx], n[idx]
            hh, rr = h[idx], np.minimum(r[idx], HALO / max(RINGS) - 0.5)
            col0, row0 = ce - wx0 - 0.5, wy0 - cn - 0.5

            def ring(arr, rad, scale=1.0, off=0.5):
                """arr sampled on NANG points at radius rad (m, per tree) -> [m, NANG]."""
                cols = (ce[:, None] - wx0 + rad[:, None] * ca[None]) / scale - off
                rows = (wy0 - cn[:, None] + rad[:, None] * sa[None]) / scale - off
                return _bilinear(arr, rows, cols)

            apex = _bilinear(chm, row0, col0)
            cols = [hh, r[idx], r[idx] / hh, trees["ndvi"][idx]]
            rings = [ring(chm, f * rr) for f in RINGS]
            cols += [q.mean(1) / hh for q in rings] + [q.std(1) / hh for q in rings]
            cols += [(apex - ring(chm, np.full_like(hh, d)).mean(1)) / hh for d in APEX]
            cols.append((apex - hh) / hh)
            inner = np.hstack(rings[:3])
            cols.append((inner < 0.5 * hh[:, None]).mean(1))
            inner_sm = np.hstack([ring(sm, f * rr) for f in RINGS[:3]])
            cols.append(np.abs(inner - inner_sm).mean(1) / hh)
            red = np.hstack([ring(rn[0], f * rr, 2.0, 0.5) for f in (0.0, 0.25, 0.5)])
            nir = np.hstack([ring(rn[1], f * rr, 2.0, 0.5) for f in (0.0, 0.25, 0.5)])
            rm, nm = red.mean(1), nir.mean(1)
            cols += [rm, nm, (nm - rm) / (nm + rm + 1e-6), nir.std(1), red.std(1)]
            X[idx] = np.column_stack(cols).astype(np.float32)
            if gi % 20 == 0:
                print(f"  features: block {gi}/{len(groups)}, {time.time() - t0:.0f}s", flush=True)
    print(f"features of {len(e)} trees in {time.time() - t0:.0f}s", flush=True)
    return names, X


# ---------------------------------------------------------------- species -----

# Winter look by genus. Classes: CONIFER (evergreen needle-leaf), BARE (deciduous broadleaf, and the
# deciduous conifers and ginkgo), EVERGREEN (broadleaf evergreen), UNKNOWN.
UNKNOWN, CONIFER, BARE_CONIFER, EVERGREEN, BROADLEAF = range(5)
CONIFER_GENERA = {
    "Abies", "Araucaria", "Calocedrus", "Callitropsis", "Cedrus", "Cephalotaxus", "Chamaecyparis", "Cryptomeria",
    "Cunninghamia", "Cupressocyparis", "Cupressus", "Cupresses", "Juniperus", "Picea", "Pinus", "Platycladus",
    "Podocarpus", "Pseudotsuga", "Sciadopitys", "Sequoia", "Sequoiadendron", "Taxus", "Thuja", "Thujopsis",
    "Thujopsia", "Torreya", "Tsuga", "Xanthocyparis"}
BARE_CONIFER_GENERA = {"Ginkgo", "Glyptostrobus", "Larix", "Metasequoia", "Pseudolarix", "Taxodium"}
EVERGREEN_GENERA = {
    "Acacia", "Arbutus", "Arctostaphylos", "Azara", "Bamboo", "Butia", "Buxus", "Camelia", "Camellia", "Ceanothus",
    "Chamaerops", "Chrysolepis", "Cinnamomum", "Cordyline", "Daphniphyllum", "Eriobotrya", "Eucalyptus", "Garrya",
    "Ilex", "Laurus", "Lithocarpus", "Luma", "Lyonothamnus", "Mahonia", "Morella", "Myrica", "Nandina",
    "Notholithocarpus", "Olea", "Osmanthus", "Palm", "Photinia", "Pieris", "Pittosporum", "Rhaphiolepis",
    "Rhododendron", "Rhodendron", "Sabal", "Trachycarpus", "Trochodendron", "Umbellularia", "Washingtonia", "Yucca"}
EVERGREEN_SPECIES = (  # broadleaf evergreens in otherwise deciduous genera (name prefixes)
    "Magnolia grandiflora", "Quercus agrifolia", "Quercus chrysolepis", "Quercus coccifera", "Quercus glauca",
    "Quercus hypoleucoides", "Quercus hypoluecoides", "Quercus ilex", "Quercus myrsinifolia",
    "Quercus phillyreoides", "Quercus suber", "Quercus virginiana", "Quercus wislizeni", "Prunus laurocerasus",
    "Prunus lusitanica", "Prunus caroliniana", "Prunus ilicifolia", "Ligustrum japonicum", "Ligustrum lucidum",
    "Viburnum tinus", "Euonymus japonicus", "Nothofagus dombeyi")
NOT_A_TREE = {"", "unknown", "planting", "stump", "trigger_error", "+", "tulipa", "hemerocallis", "coleus",
              "corydalis", "coreopsis", "salvia", "vinca", "paeonia", "euphorbia", "hedera", "magnolia sp",
              "magnolia sp."}


def winter_class(name):
    """Scientific name -> CONIFER, BARE_CONIFER, EVERGREEN, BROADLEAF or UNKNOWN."""
    s = " ".join((name or "").replace("`", "'").split())
    if s.lower() in NOT_A_TREE or s.lower().startswith("unknown"):
        return UNKNOWN
    genus = s.split(" ")[0].capitalize()
    if genus in CONIFER_GENERA:
        return CONIFER
    if genus in BARE_CONIFER_GENERA:
        return BARE_CONIFER
    if genus in EVERGREEN_GENERA or any(s.lower().startswith(p.lower()) for p in EVERGREEN_SPECIES):
        return EVERGREEN
    return BROADLEAF


LIDAR_END_MS = 1631059200000     # 2021-09-08 UTC: King County 2021 lidar flown 2021-04-01 .. 2021-09-07
MIN_DBH_IN = 6                   # smaller inventory trees are rarely 5 m tall (35_trees.py MIN_H)


def inventory():
    """Inventory trees that stood at the lidar flight -> dict of arrays (e, n, name, cls, src, dbh)."""
    meta = fetch()
    e, n, name, src, dbh = [], [], [], [], []
    for code, layer in ((1, "sdot"), (2, "spr")):
        for p in meta["layers"][layer]["pages"]:
            for f in json.loads((INV_DIR / p).read_text())["features"]:
                a, g = f["attributes"], f.get("geometry") or {}
                if not isinstance(g.get("x"), (int, float)) or not isinstance(g.get("y"), (int, float)):
                    continue
                if layer == "sdot":
                    st, sd, pd = a.get("CURRENT_STATUS"), a.get("CURRENT_STATUS_DATE"), a.get("PLANTED_DATE")
                    if not (st == "INSVC" or (st == "REMOVED" and isinstance(sd, (int, float)) and sd > LIDAR_END_MS)):
                        continue
                    if isinstance(pd, (int, float)) and pd > LIDAR_END_MS:
                        continue
                    d = a.get("DIAM")
                else:
                    d = a.get("DBH")
                e.append(float(g["x"]))
                n.append(float(g["y"]))
                name.append(str(a.get("SCIENTIFIC_NAME") or "")[:60])
                src.append(code)
                dbh.append(float(d) if isinstance(d, (int, float)) else np.nan)
    name = np.array(name)
    uniq, inv = np.unique(name, return_inverse=True)
    cls = np.array([winter_class(s) for s in uniq], np.uint8)[inv]
    return {"e": np.array(e), "n": np.array(n), "name": name, "cls": cls, "src": np.array(src, np.uint8),
            "dbh": np.array(dbh)}


MATCH_M = 3.0          # inventory trunk to lidar tree top, metres
CONFLICT_M = 6.0       # a different-class inventory tree this close to the top makes a label ambiguous


def match(trees, inv):
    """Mutual nearest neighbours (lidar top <-> inventory trunk) within MATCH_M.
    Returns (lidar index, inventory index, clean) arrays; clean = no inventory tree of another class
    within min(crown radius, CONFLICT_M) of the top, and the inventory tree is at least MIN_DBH_IN."""
    from scipy.spatial import cKDTree
    L = np.column_stack([trees["e"], trees["n"]])
    I = np.column_stack([inv["e"], inv["n"]])
    tl, ti = cKDTree(L), cKDTree(I)
    d_li, j_li = ti.query(L, distance_upper_bound=MATCH_M)
    d_il, j_il = tl.query(I, distance_upper_bound=MATCH_M)
    li = np.nonzero(np.isfinite(d_li))[0]
    ii = j_li[li]
    mutual = j_il[ii] == li
    li, ii = li[mutual], ii[mutual]
    rad = np.minimum(trees["radius"][li], CONFLICT_M)
    near = ti.query_ball_point(L[li], rad)
    known = (inv["cls"] != UNKNOWN)
    conflict = np.array([np.any(known[q] & (_kind_of(inv["cls"][q]) != _kind_of(inv["cls"][i])))
                         for q, i in zip(near, ii)], bool)
    big = ~(inv["dbh"][ii] < MIN_DBH_IN)
    return li, ii, ~conflict & big


def _kind_of(cls):
    """Winter class -> kind code (0 conifer: keeps foliage, 1 deciduous: bare); UNKNOWN -> 255."""
    lut = np.array([255, 0, 1, 0, 1], np.uint8)
    return lut[np.asarray(cls, int)]


# ---------------------------------------------------------------- classifier --

BLOCK_M = 2000.0


def classifier():
    from sklearn.ensemble import HistGradientBoostingClassifier
    return HistGradientBoostingClassifier(max_depth=4, learning_rate=0.08, max_iter=300, l2_regularization=1.0,
                                          class_weight="balanced", random_state=0)


def evaluate(X, y, groups, src, folds=5):
    """Grouped k-fold predictions (each 2 km block is held out once) -> (p_deciduous, report),
    with scores for all labels and per inventory (1 SDOT street trees, 2 Parks trees)."""
    from sklearn.linear_model import LogisticRegression
    from sklearn.model_selection import GroupKFold
    from sklearn.pipeline import make_pipeline
    from sklearn.preprocessing import StandardScaler
    p = np.zeros(len(y))
    p_lr = np.zeros(len(y))
    for tr, te in GroupKFold(folds).split(X, y, groups):
        p[te] = classifier().fit(X[tr], y[tr]).predict_proba(X[te])[:, 1]
        lr = make_pipeline(StandardScaler(), LogisticRegression(max_iter=2000, class_weight="balanced"))
        Xf = np.nan_to_num(X)
        p_lr[te] = lr.fit(Xf[tr], y[tr]).predict_proba(Xf[te])[:, 1]

    def scores(prob, sel):
        yy, pred = y[sel], (prob[sel] >= 0.5).astype(int)
        cm = np.array([[int(((yy == a) & (pred == b)).sum()) for b in (0, 1)] for a in (0, 1)])
        rec = cm.diagonal() / np.maximum(cm.sum(1), 1)
        return {"n": int(sel.sum()), "accuracy": round(float((pred == yy).mean()), 4),
                "balanced_accuracy": round(float(rec.mean()), 4),
                "recall_conifer": round(float(rec[0]), 4), "recall_deciduous": round(float(rec[1]), 4),
                "precision_conifer": round(float(cm[0, 0] / max(cm[:, 0].sum(), 1)), 4),
                "confusion_rows_true_cols_pred_[conifer,deciduous]": cm.tolist()}
    every = np.ones(len(y), bool)
    return p, {"gradient_boosting": scores(p, every), "gradient_boosting_sdot": scores(p, src == 1),
               "gradient_boosting_parks": scores(p, src == 2), "logistic_regression": scores(p_lr, every)}


# ---------------------------------------------------------------- main -------

def main():
    t0 = time.time()
    trees = np.load(OUT / "trees.npz")
    n_trees = len(trees["e"])
    cache = WORK / "tree_features.npz"
    if cache.exists() and int(np.load(cache)["n_trees"]) == n_trees:
        f = np.load(cache)
        names, X = list(f["names"]), f["X"]
    else:
        names, X = features(trees)
        np.savez_compressed(cache, names=np.array(names), X=X, n_trees=n_trees)
    print(f"features ready in {time.time() - t0:.0f}s", flush=True)
    inv = inventory()
    print(f"inventory: {len(inv['e'])} trees standing at the lidar flight "
          f"({int((inv['src'] == 1).sum())} SDOT, {int((inv['src'] == 2).sum())} Parks), {time.time() - t0:.0f}s",
          flush=True)
    li, ii, clean = match(trees, inv)
    cls = inv["cls"][ii]
    train = clean & np.isin(cls, [CONIFER, BROADLEAF])
    y = (cls[train] == BROADLEAF).astype(int)
    Xt = X[li[train]]
    groups = (np.floor((trees["e"][li[train]] - trees["e"].min()) / BLOCK_M) * 1000
              + np.floor((trees["n"][li[train]] - trees["n"].min()) / BLOCK_M)).astype(int)
    print(f"matched {len(li)} lidar trees; {int(train.sum())} clean labels "
          f"({int((y == 0).sum())} conifer, {int(y.sum())} deciduous), {time.time() - t0:.0f}s", flush=True)
    p_cv, report = evaluate(Xt, y, groups, inv["src"][ii[train]])
    print(json.dumps(report, indent=1), flush=True)
    model = classifier().fit(Xt, y)
    p = model.predict_proba(X)[:, 1].astype(np.float32)
    kind = (p >= 0.5).astype(np.uint8)
    source = np.zeros(n_trees, np.uint8)
    taxon = np.full(n_trees, -1, np.int32)
    known = _kind_of(cls) != 255
    kind[li[known]] = _kind_of(cls[known])
    source[li[known]] = inv["src"][ii[known]]
    taxa, tix = np.unique(inv["name"][ii], return_inverse=True)
    taxon[li] = tix
    imp = {}
    try:
        from sklearn.inspection import permutation_importance
        sub = np.random.default_rng(0).choice(len(y), min(len(y), 20000), replace=False)
        r = permutation_importance(model, Xt[sub], y[sub], n_repeats=3, random_state=0, scoring="balanced_accuracy")
        imp = {nm: round(float(v), 4) for nm, v in sorted(zip(names, r.importances_mean), key=lambda q: -q[1])}
    except Exception as ex:  # importance is a report extra
        print("importance:", ex)
    np.savez_compressed(OUT / "tree_kinds.npz", kind=kind, p_deciduous=p.astype(np.float16), source=source,
                        taxon=taxon, taxa=taxa, kinds=np.array(["conifer", "deciduous"]),
                        sources=np.array(["classifier", "SDOT Trees", "Seattle Parks trees"]), n_trees=n_trees)
    rep = {
        "trees": n_trees, "deciduous": int(kind.sum()), "conifer": int((kind == 0).sum()),
        "deciduous_fraction": round(float(kind.mean()), 3),
        "from_inventory": int((source > 0).sum()), "from_classifier": int((source == 0).sum()),
        "classifier_deciduous_fraction_unmatched": round(float(kind[source == 0].mean()), 3),
        "inventory_standing_at_lidar": int(len(inv["e"])), "matched": int(len(li)),
        "training_labels": {"conifer": int((y == 0).sum()), "deciduous": int(y.sum())},
        "held_out": "5-fold cross-validation grouped by 2 km blocks", "held_out_scores": report,
        "permutation_importance_balanced_accuracy": imp,
        "inventory_download": json.loads((INV_DIR / "meta.json").read_text())["downloaded_utc"],
    }
    (OUT / "tree_kinds_check.json").write_text(json.dumps(rep, indent=1))
    print(json.dumps({k: v for k, v in rep.items() if k != "held_out_scores"}, indent=1))
    print(f"Total runtime: {time.time() - t0:.0f}s")


if __name__ == "__main__":
    if sys.argv[1:] == ["fetch"]:
        fetch()
    else:
        main()
