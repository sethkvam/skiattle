#!/usr/bin/env python3
"""Checks pipeline/building_id.py on small fixtures, with no map data (task V5): what the class and ID of a building are,
that every row of one building comes out with one ID, and that the ID goes through TEXCOORD_0 and back.

Run with the pipeline's environment (numpy, shapely, geopandas):  .tools/env/bin/python -I pipeline/test_building_id.py
"""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # -I leaves this folder off the path

import geopandas as gpd
import numpy as np
from shapely.geometry import box

import building_id as bid

# Every way and ID below is in metres east of the origin, so the fixtures read as maps.
CAMPUS, WING, PART_IN_WING, PART_IN_CAMPUS, LONE, TIER = 900001, 900002, 900003, 900004, 900005, 900006


def rows(*specs):
    """buildings.gpkg rows from (way, box, is_part, base, uphill)."""
    return gpd.GeoDataFrame(
        {"osm_way_id": [s[0] for s in specs], "is_part": [s[2] for s in specs], "base": [s[3] for s in specs],
         "uphill": [s[4] for s in specs]},
        geometry=[box(*s[1]) for s in specs], crs="EPSG:32610")


def outlines_of(*specs):
    """What part_outlines() returns: (way, box) largest first."""
    g = gpd.GeoDataFrame({"osm_way_id": [s[0] for s in specs]}, geometry=[box(*s[1]) for s in specs], crs="EPSG:32610")
    return g.assign(area_m2=g.area).sort_values("area_m2", ascending=False, kind="stable").reset_index(drop=True)


class Identity(unittest.TestCase):
    def test_way_is_the_id(self):
        self.assertEqual(bid.building_id(4712871, (0, 0)), 4712871)
        self.assertEqual(bid.building_id("1568982153", (0, 0)), 1568982153)
        self.assertEqual(bid.building_id(bid.ASSIGNED - 1, (0, 0)), bid.ASSIGNED - 1)

    def test_no_way_is_a_centroid_in_the_assigned_range(self):
        ids = {bid.building_id(w, (123.4, -567.8)) for w in (None, float("nan"), "", 0, -5)}
        self.assertEqual(len(ids), 1)    # the same for everything without a way
        (i,) = ids
        self.assertTrue(bid.ASSIGNED <= i < bid.ID_END)
        self.assertEqual(i, bid.building_id(None, (123.4, -567.8)))    # and on every call
        self.assertEqual(i, bid.building_id(None, (123.2, -567.6)))    # rounded to a metre
        self.assertNotEqual(i, bid.building_id(None, (125.0, -567.8)))

    def test_ways_in_the_assigned_range_are_refused(self):
        for way in (bid.ASSIGNED, bid.ASSIGNED + 1, bid.ID_END - 1, bid.ID_END, bid.ID_END * 4):
            with self.assertRaisesRegex(ValueError, "centroid"):
                bid.building_id(way, (0, 0))

    def test_tiers_of_the_classes(self):
        self.assertEqual(sorted(bid.CLASS_CODES.values()), [0, 1, 2, 3, 4])
        self.assertEqual(bid.CLASS_CODES["landmark"], 0)


class Encoding(unittest.TestCase):
    EDGES = [1, 65535, 65536, 2 ** 24 - 1, 2 ** 24, 2 ** 24 + 1, 1568982153, bid.ASSIGNED, bid.ID_END - 1]

    def test_every_id_and_class_reads_back(self):
        ids = np.repeat(self.EDGES, 5)
        cls = np.tile(np.arange(5), len(self.EDGES))
        uv = bid.encode(ids, cls)
        self.assertTrue(np.array_equal(uv, np.rint(uv)))    # whole numbers
        self.assertLess(uv.max(), 2 ** 24)                  # which a float32 holds exactly
        back_id, back_cls = bid.decode(uv.astype(np.float32))
        self.assertTrue(np.array_equal(back_id, ids) and np.array_equal(back_cls, cls))

    def test_known_values_as_test_facades_has_them(self):
        # game/tools/test_facades.gd's ENCODED, for class 4.
        for i, uv in {1: (1, 4), 4712871: (59815, 572), 65536: (0, 12), 16777217: (1, 2052), 1568982153: (50313, 191524),
                      1610612736: (0, 196612), 2147483647: (65535, 262140)}.items():
            self.assertEqual(tuple(bid.encode(i, 4)), uv)

    def test_out_of_range_is_refused(self):
        with self.assertRaises(AssertionError):
            bid.encode(bid.ID_END, 1)
        with self.assertRaises(AssertionError):
            bid.encode(5, 8)


class Buildings(unittest.TestCase):
    def test_parts_and_tiers_and_loners(self):
        # An outline with a part inside it, a lone house, and a tower whose two lidar tiers repeat its footprint.
        outline = (CAMPUS, (0, 0, 100, 100))
        b = rows((CAMPUS, outline[1], False, 10.0, 11.0), (PART_IN_CAMPUS, (10, 10, 20, 20), True, 10.0, 11.0),
                 (LONE, (200, 0, 210, 10), False, 12.0, 12.5),
                 (TIER, (300, 0, 320, 20), False, 5.0, 6.0), (TIER, (300, 0, 320, 20), False, 5.0, 6.0),
                 (TIER, (300, 0, 320, 20), False, 5.0, 6.0),
                 # An OSM relation and its tier have no way: they share the base and uphill heights and lie on each other.
                 (None, (400, 0, 420, 20), False, 7.0, 8.0), (None, (400, 0, 420, 20), False, 7.0, 8.0))
        got = bid.building_ids(b, outlines_of(outline))
        self.assertEqual(got[0], got[1], "a part has the ID of its outline")
        self.assertEqual(got[0], CAMPUS)
        self.assertEqual(got[2], LONE, "a building without parts keeps its way")
        self.assertEqual(set(got[3:6]), {TIER}, "tiers share their footprint's way")
        self.assertEqual(got[6], got[7], "a relation's tier is the relation's building")
        self.assertEqual(got[6], bid.building_id(None, (410.0, 10.0)))
        self.assertEqual(len({got[0], got[2], got[3], got[6]}), 4)

    def test_nested_outlines_are_one_building(self):
        # WING's outline lies inside CAMPUS's. Its remainder (the row with its way) and its part come out as the
        # outline's whole, and so does the part of CAMPUS: one ID, the largest outline's.
        campus, wing = (CAMPUS, (0, 0, 100, 100)), (WING, (10, 10, 40, 40))
        b = rows((WING, wing[1], False, 10.0, 11.0), (PART_IN_WING, (15, 15, 25, 25), True, 10.0, 11.0),
                 (CAMPUS, campus[1], False, 10.0, 11.0), (PART_IN_CAMPUS, (60, 60, 70, 70), True, 10.0, 11.0))
        got = bid.building_ids(b, outlines_of(wing, campus))
        self.assertEqual(set(got), {CAMPUS})

    def test_outline_without_parts_inside_a_larger_one_stays_apart(self):
        # A building that is not an outline of any part is its own building, even inside a campus's outline.
        campus = (CAMPUS, (0, 0, 100, 100))
        b = rows((CAMPUS, campus[1], False, 10.0, 11.0), (PART_IN_CAMPUS, (60, 60, 70, 70), True, 10.0, 11.0),
                 (LONE, (10, 10, 20, 20), False, 10.0, 11.0))
        got = bid.building_ids(b, outlines_of(campus))
        self.assertEqual(list(got), [CAMPUS, CAMPUS, LONE])

    def test_reordering_the_rows_changes_no_id(self):
        campus, wing = (CAMPUS, (0, 0, 100, 100)), (WING, (10, 10, 40, 40))
        specs = [(WING, wing[1], False, 10.0, 11.0), (PART_IN_WING, (15, 15, 25, 25), True, 10.0, 11.0),
                 (CAMPUS, campus[1], False, 10.0, 11.0), (LONE, (200, 0, 210, 10), False, 12.0, 12.5),
                 (None, (300, 0, 320, 20), False, 5.0, 6.0), (None, (300, 0, 320, 20), False, 5.0, 6.0)]
        want = dict(zip(range(len(specs)), bid.building_ids(rows(*specs), outlines_of(wing, campus))))
        for order in ([5, 4, 3, 2, 1, 0], [2, 0, 4, 1, 5, 3], [3, 5, 1, 0, 2, 4]):
            got = bid.building_ids(rows(*[specs[k] for k in order]), outlines_of(campus, wing))
            self.assertEqual({k: int(g) for k, g in zip(order, got)}, want, f"order {order}")

    def test_relation_footprints_get_ids_from_their_centroids(self):
        b = rows((None, (0, 0, 10, 10), False, 1.0, 2.0), (None, (50, 0, 60, 10), False, 3.0, 4.0))
        got = bid.building_ids(b, outlines_of((CAMPUS, (500, 500, 600, 600))))
        self.assertTrue(((got >= bid.ASSIGNED) & (got < bid.ID_END)).all())
        self.assertNotEqual(got[0], got[1])
        self.assertEqual(got[0], bid.building_id(None, (5.0, 5.0)))

    def test_a_way_in_the_assigned_range_stops_the_export(self):
        b = rows((bid.ASSIGNED + 5, (0, 0, 10, 10), False, 1.0, 2.0))
        with self.assertRaisesRegex(ValueError, "centroid"):
            bid.building_ids(b, outlines_of((CAMPUS, (500, 500, 600, 600))))

    def test_two_buildings_with_one_id_stop_the_export(self):
        # Two relation footprints whose centroids round to the same metre, or whose CRCs agree, are one ID: an error.
        b = rows((None, (0, 0, 10, 10), False, 1.0, 2.0), (None, (0.2, 0.2, 9.8, 9.8), False, 3.0, 4.0))
        with self.assertRaisesRegex(ValueError, "two buildings with one ID"):
            bid.building_ids(b, outlines_of((CAMPUS, (500, 500, 600, 600))))
        # A CRC collision between different centroids, which 29 bits make rare, is caught the same way.
        real = bid.zlib.crc32
        try:
            bid.zlib.crc32 = lambda data: 7
            b = rows((None, (0, 0, 10, 10), False, 1.0, 2.0), (None, (50, 0, 60, 10), False, 3.0, 4.0))
            with self.assertRaisesRegex(ValueError, "two buildings with one ID"):
                bid.building_ids(b, outlines_of((CAMPUS, (500, 500, 600, 600))))
        finally:
            bid.zlib.crc32 = real


if __name__ == "__main__":
    unittest.main(verbosity=1)
