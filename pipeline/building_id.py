"""A building's identity: its class code, its stable ID, and how both ride in a mesh as TEXCOORD_0 (task V5).

50_export_engine.py writes them on every ordinary building, building.gdshader and game/scripts/facade_layout.gd read
them back, and anything that places something on a wall (V14's sites, V7's kits) names the building by the same ID.

  class   one of CLASS_CODES: what facade() took the building for. Landmarks are modelled by hand and carry no UV, which
          Godot reads as (0, 0): class 0, ID 0.
  ID      31 bits. The OSM way where there is one (the highest in the map is 1,568,982,153, and building_id() refuses any
          at or over ASSIGNED, which is where the other IDs start), else ASSIGNED with the low 29 bits of a CRC-32 of the
          centroid, rounded to a metre in config.CRS. building_ids() refuses two buildings that come to one ID. The same
          on every build.
  UV      each channel is a float32, exact for whole numbers to 2^24, so the ID is split over the two:
          u = its low 16 bits, v = its high bits * 8 + the class. Both are whole numbers; readers round them.

  alpha   of a punched wall's vertex colour: 50_export_engine.py's facade() says 128, and punched_alpha() puts in its place
          which is the last floor whose windows stand whole under the roof, in the range that reads as punched (V19).

A building is one thing however many rows it has. 30_buildings.py's lidar tiers repeat their footprint's way, and an OSM
building:part has a way of its own inside the building's outline: building_ids() gives them all the outline's ID,
and so it does to what the parts leave of the outline, and to the parts of an outline that lies inside a larger one:
the largest outline of the chain names the building.
"""
import math
import zlib

import numpy as np

CLASS_CODES = {"landmark": 0, "blank": 1, "house": 2, "midrise": 3, "curtain": 4}
CLASS_BITS = 3
LOW_BITS = 16
ASSIGNED = 0x60000000    # an ID made from a centroid: above every OSM way so far, and still 31 bits
ID_END = 1 << 31

# facade_layout.gd's numbers, for which floor of a wall is the last with windows.
FLOOR_M = 3.4
OPEN_H, STONE_OPEN_H = 0.5, 0.64
OPEN_MID = 0.55
STONE_OVER = 0.6875
LAST_FLOOR_FROM = 56
LAST_FLOORS = 64
ROOF_CLEAR_M = 0.25
MIX_A, MIX_B = 2146121005, 2221713035


def way_number(osm_way_id):
    """The OSM way as an int, or None where the row has none (OSM relations)."""
    try:
        way = int(osm_way_id)
    except (TypeError, ValueError):    # None, NaN, ""
        return None
    return way if way > 0 else None


def building_id(osm_way_id, centroid):
    """The ID of a building from its OSM way, or from its centroid (east, north in config.CRS) without one."""
    way = way_number(osm_way_id)
    if way is None:
        key = "%d,%d" % (round(float(centroid[0])), round(float(centroid[1])))
        return ASSIGNED | (zlib.crc32(key.encode()) & (ASSIGNED ^ (ID_END - 1)))
    if way >= ASSIGNED:
        raise ValueError(f"OSM way {way} is in the range from {ASSIGNED} up that building_id.py keeps for IDs made from a "
                         f"centroid: widen TEXCOORD_0's split or move ASSIGNED before exporting")
    return way


def encode(bid, cls):
    """(u, v) of IDs and class codes (ints or arrays), as TEXCOORD_0 holds them."""
    bid, cls = np.asarray(bid, np.int64), np.asarray(cls, np.int64)
    assert ((bid >= 0) & (bid < ID_END)).all() and ((cls >= 0) & (cls < 1 << CLASS_BITS)).all()
    return np.stack([(bid & ((1 << LOW_BITS) - 1)).astype(float), (((bid >> LOW_BITS) << CLASS_BITS) | cls).astype(float)], -1)


def decode(uv):
    """(IDs, class codes) of TEXCOORD_0 rows."""
    u, v = np.moveaxis(np.rint(np.asarray(uv, float)).astype(np.int64), -1, 0)
    return (v >> CLASS_BITS) << LOW_BITS | u, v & ((1 << CLASS_BITS) - 1)


def roll(bid):
    """A building's own number in [0, 1), from its ID: facade_layout.gd's roll_of()."""
    h = int(bid)
    h ^= h >> 16
    h = h * MIX_A & 0xFFFFFFFF
    h ^= h >> 15
    h = h * MIX_B & 0xFFFFFFFF
    h ^= h >> 16
    return (h >> 8) / 16777216.0


def punched_alpha(bid, cls, top):
    """The vertex alpha (0 to 255) of a house's or a midrise's punched wall whose roof is at engine height `top`."""
    assert cls in (CLASS_CODES["house"], CLASS_CODES["midrise"])
    lintel = (OPEN_MID + (STONE_OPEN_H if roll(bid) > STONE_OVER else OPEN_H) / 2) * FLOOR_M
    return LAST_FLOOR_FROM + 2 * (math.floor((top - ROOF_CLEAR_M - lintel) / FLOOR_M) % LAST_FLOORS)


def part_outlines():
    """The OSM building outlines that hold a building:part, largest first: what the parts are parts of. An outline can
    itself be tagged building:part."""
    import geopandas as gpd

    from config import CRS, WORK
    src = {"layer": "multipolygons", "columns": ["osm_way_id", "building"]}
    part = "other_tags LIKE '%\"building:part\"%'"
    parts = gpd.read_file(WORK / "osm.gpkg", where=part, **src)
    around = parts.geometry.representative_point()
    g = gpd.read_file(WORK / "osm.gpkg", where="building IS NOT NULL", mask=around.union_all(), **src)
    g = g[g.geometry.notna() & g.geometry.is_valid].to_crs(CRS)
    return g.assign(area_m2=g.area).sort_values("area_m2", ascending=False, kind="stable").reset_index(drop=True)


def building_ids(b, outlines):
    """One ID per row of buildings.gpkg (int64), the same for every row of one building.

    A row without a way is a footprint from an OSM relation or one of its lidar tiers, which copy its base and uphill
    heights to the last bit and lie on it. A building:part, what its parts leave of an outline, and the same of an
    outline inside a larger one take the largest outline (part_outlines()) they lie in, so the remainder of an outline
    and its parts never come out with different IDs. Raises ValueError where two buildings come to one ID."""
    ways = [way_number(w) for w in b.osm_way_id]
    is_part = b.is_part.to_numpy(bool)
    geoms, base, uphill = b.geometry.to_numpy(), b.base.to_numpy(), b.uphill.to_numpy()
    outline_ways = {w for w in map(way_number, outlines.osm_way_id) if w is not None}
    root, first = np.arange(len(b)), {}
    for i, way in enumerate(ways):    # 30_buildings.py appends the tiers, so a building's own row comes first
        same = first.setdefault(way if way is not None else (base[i], uphill[i]), [])
        root[i] = next((j for j in same if way is not None or geoms[j].intersects(geoms[i])), i)
        if root[i] == i:
            same.append(i)
    out = np.zeros(len(b), np.int64)
    who = {}    # ID: what names the building, to tell two buildings that came to one ID from one building
    index = outlines.sindex
    for i in np.unique(root):
        way, centre, name = ways[i], geoms[i].centroid, ("row", int(i))
        if way is not None:
            name = ("way", way)
        if is_part[i] or way is None or way in outline_ways:
            inside = index.query(geoms[i].representative_point(), predicate="within")
            if len(inside):
                o = outlines.iloc[int(inside.min())]    # they are sorted by area
                way, centre = way_number(o.osm_way_id), o.geometry.centroid
                name = ("way", way) if way is not None else ("outline", int(inside.min()))
        out[i] = building_id(way, (centre.x, centre.y))
        if who.setdefault(int(out[i]), name) != name:
            raise ValueError(f"ID {out[i]} is both {who[int(out[i])]} and {name}: two buildings with one ID")
    return out[root]
