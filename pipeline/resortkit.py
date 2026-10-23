"""Grids shared by the resort scripts: the 1 m rasters, the engine's 2 m vertex grid, lookups.

The engine terrain is Terrain3D on a 2 m grid: vertex (i, j) at E = xmin + 2 j, N = ymax - 2 i, its
height the mean of the four 1 m cells touching that corner (as 50_export_engine.heights_and_color),
at true scale. Everything a rider touches (course points, tree bases, tower feet) is placed on
that surface, bilinear between vertices like Terrain3D's own collision.
"""
import math

import geopandas as gpd
import numpy as np
import rasterio
import shapely
from scipy import ndimage

from resorts import SPACING


class Grid:
    def __init__(self, r):
        self.r = r
        self.x0, self.y0, self.x1, self.y1 = r.aoi
        with rasterio.open(r.out / "dem_1m.tif") as d:
            self.dem = d.read(1).astype(np.float32)
        with rasterio.open(r.out / "dsm_1m.tif") as d:
            self.dsm = d.read(1).astype(np.float32)
        src = r.out / "ground_source.tif"
        if src.exists():
            with rasterio.open(src) as d:
                self.source = d.read(1)
        self.chm = np.clip(self.dsm - self.dem, 0, None)
        self.verts = self._vertices()

    def _vertices(self):
        """Engine heights on the 2 m vertex grid (true metres)."""
        a = np.pad(self.dem, 1, mode="edge")           # vertex at a 1 m cell corner: mean of the four cells
        H = int((self.y1 - self.y0) / SPACING) + 1
        W = int((self.x1 - self.x0) / SPACING) + 1
        i = (np.arange(H) * 2)[:, None]
        j = (np.arange(W) * 2)[None, :]
        return ((a[i, j] + a[i, j + 1] + a[i + 1, j] + a[i + 1, j + 1]) / 4).astype(np.float32)

    def cell(self, e, n):
        """Fractional row, col of 1 m cell centres."""
        return np.asarray(self.y1 - np.asarray(n, float) - 0.5), np.asarray(np.asarray(e, float) - self.x0 - 0.5)

    def sample(self, Z, e, n, order=1):
        i, j = self.cell(e, n)
        return ndimage.map_coordinates(Z, [np.ravel(i), np.ravel(j)], order=order, mode="nearest").reshape(np.shape(e))

    def ground(self, e, n):
        """True height of the engine terrain at (e, n): bilinear between 2 m vertices, like Terrain3D."""
        i = (self.y1 - np.asarray(n, float)) / SPACING
        j = (np.asarray(e, float) - self.x0) / SPACING
        return ndimage.map_coordinates(self.verts, [np.ravel(i), np.ravel(j)], order=1,
                                       mode="nearest").reshape(np.shape(e))

    def sample_verts(self, Z, e, n):
        """A field on the 2 m vertex grid (like verts) at (e, n), bilinear."""
        i = (self.y1 - np.asarray(n, float)) / SPACING
        j = (np.asarray(e, float) - self.x0) / SPACING
        return ndimage.map_coordinates(Z, [np.ravel(i), np.ravel(j)], order=1, mode="nearest").reshape(np.shape(e))

    def inside(self, e, n, margin=0.0):
        e, n = np.asarray(e), np.asarray(n)
        return (e > self.x0 + margin) & (e < self.x1 - margin) & (n > self.y0 + margin) & (n < self.y1 - margin)


LIFT_SPAN = 90.0           # towers at most this far apart where OSM maps no pylons
PYLON_M, END_CLEAR = 6.0, 15.0   # a pylon belongs to a lift within this of its line, clear of its ends


def lift_lines(r, g):
    """The resort's chairlifts and gondolas inside the map, each oriented bottom to top:
    [(name, kind, LineString, tower arc lengths, towers_from_osm)]. Towers stand at OSM's pylons
    (aerialway=pylon within PYLON_M of the line), else evenly, at most LIFT_SPAN apart."""
    lf = gpd.read_file(r.work / "osm.gpkg", layer="lifts")
    lf = lf[lf.aerialway.isin(["chair_lift", "gondola", "mixed_lift", "cable_car"])]
    try:
        pylons = gpd.read_file(r.work / "osm.gpkg", layer="pylons").geometry
    except ValueError:
        pylons = gpd.GeoSeries([], crs=lf.crs)
    out = []
    for name, kind, geom in zip(lf.name, lf.aerialway, lf.geometry):
        line = geom if geom.geom_type == "LineString" else max(geom.geoms, key=lambda x: x.length)
        xy = np.asarray(line.coords)[:, :2]
        if not g.inside(xy[:, 0], xy[:, 1], 2).all():
            continue
        z = g.ground(xy[[0, -1], 0], xy[[0, -1], 1])
        if z[0] > z[-1]:
            line = shapely.LineString(xy[::-1])
        s = np.sort([line.project(q) for q in pylons[pylons.distance(line) < PYLON_M].geometry])
        s = s[(s > END_CLEAR) & (s < line.length - END_CLEAR)]
        from_osm = len(s) > 0
        if not from_osm:
            n = max(int(math.ceil(line.length / LIFT_SPAN)), 1)
            s = np.linspace(0, line.length, n + 1)[1:-1]
        out.append((name if isinstance(name, str) else None, kind, line, s, from_osm))
    return out
