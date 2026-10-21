"""Viewpoints for in-engine screenshots (game/captures.json) and the blind-test key.

The ten blind-test views are shuffled and saved as blind_01..blind_10; the answer
key goes to data/out/blind_test_key.json so testers never see the names. Heights
are left to the engine: tools/capture.gd places each camera on the Terrain3D
surface, so the captures also exercise the in-engine terrain.
"""
import json
import random

from pyproj import Transformer

from config import CRS, ORIGIN_E, ORIGIN_N, OUT, ROOT

# name: (eye lon, lat), (target lon, lat, target height above ground m), eye height m
VIEWS = {
    "Kerry Park skyline": ((-122.360143, 47.629427), (-122.3493, 47.6205, 150), 1.6),
    "Gas Works Park to downtown": ((-122.3343, 47.6456), (-122.3350, 47.6100, 120), 1.6),
    "Alki Beach to downtown": ((-122.4090, 47.5790), (-122.3380, 47.6060, 100), 1.6),
    "Volunteer Park water tower": ((-122.3170, 47.6280), (-122.3146, 47.6290, 25), 1.6),
    "Pike Place Market from the waterfront": ((-122.3445, 47.6075), (-122.3420, 47.6090, 10), 1.6),
    "Fremont Bridge and Lake Union": ((-122.3500, 47.6500), (-122.3400, 47.6330, 5), 1.6),
    "Queen Anne Counterbalance downhill": ((-122.3567, 47.6345), (-122.3567, 47.6230, 0), 1.6),
    "West Seattle Bridge approach": ((-122.3700, 47.5700), (-122.3450, 47.5725, 30), 1.6),
    "Beacon Hill toward the stadiums": ((-122.3110, 47.5780), (-122.3320, 47.5920, 30), 1.6),
    "Lake Washington from Madrona": ((-122.2870, 47.6130), (-122.2500, 47.6000, 0), 1.6),
    "High Point summit course start": ((-122.3771, 47.5382), (-122.4000, 47.5450, 0), 1.6),
}
TOP_DOWN = {"name": "top-down Seattle Center (alignment)", "center": (-122.3493, 47.6205), "size_m": 1200}


def main():
    to_utm = Transformer.from_crs(4326, CRS, always_xy=True)

    def g(lon, lat):
        e, n = to_utm.transform(lon, lat)
        return [round(e - ORIGIN_E, 2), round(ORIGIN_N - n, 2)]

    names = list(VIEWS)[1:]
    random.Random(2026).shuffle(names)
    (elon, elat), (tlon, tlat, tup), eye = VIEWS["Kerry Park skyline"]
    shots = [{"file": "kerry_park.png", "eye": g(elon, elat), "target": g(tlon, tlat), "target_up": tup,
              "eye_up": eye, "fov": 25.0}]
    key = {}
    for i, name in enumerate(names, 1):
        (elon, elat), (tlon, tlat, tup), eye = VIEWS[name]
        f = f"blind_{i:02d}.png"
        shots.append({"file": f, "eye": g(elon, elat), "target": g(tlon, tlat), "target_up": tup,
                      "eye_up": eye, "fov": 60.0})
        key[f] = name
    c = TOP_DOWN["center"]
    shots.append({"file": "top_down_seattle_center.png", "ortho_center": g(*c), "ortho_size": TOP_DOWN["size_m"]})
    (ROOT / "game" / "captures.json").write_text(json.dumps(shots, indent=1))
    (OUT / "blind_test_key.json").write_text(json.dumps(key, indent=1))
    print(f"{len(shots)} capture views; blind-test key -> {OUT / 'blind_test_key.json'}")


if __name__ == "__main__":
    main()
