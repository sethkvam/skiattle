extends RefCounted
## The ski areas' map picture (task U8): snow shaded by its relief, contour lines, the forest and the summits.
##
## `bake()` reads the ground from Terrain3D over a rect of the map, one height for each pixel, and paints:
##
## - the snow, from a cool grey low down to white on top, shaded by Horn's hillshade lit from the northwest at 45° (Horn
##   1981; Imhof 1982's light from the upper left), its relief drawn `Z_FACTOR` times as steep as it stands;
## - the forest, a green tint wherever the map's lidar trees (`tree_collision.gd`'s tiles) stand at least
##   `FOREST_TREES` to a `FOREST_CELL_M` square, smoothed;
## - contour lines every `CONTOUR_M` metres, every `INDEX_EVERY`th an index contour, darker, as USGS topographic maps
##   draw them (40 ft and 200 ft there);
## - and finds the summits: the highest ground within `PEAK_R_M`, standing `PEAK_RISE_M` over the lowest ground there,
##   for the map to call out with their heights.
##
## Seattle's map keeps its own picture (`MapOverlay.bake()`).

## Most pixels along the picture's longer side.
const MAX_PX := 1024
## Fewest metres to a pixel: the terrain's own spacing on the ski areas.
const MIN_M_PX := 2.0
## Metres between contour lines, and between them once a pixel is wider than `WIDE_M_PX`.
const CONTOUR_M := 20.0
const CONTOUR_WIDE_M := 50.0
const WIDE_M_PX := 5.0
## Every this many contours, an index contour.
const INDEX_EVERY := 5
## Where the light comes from: degrees clockwise from north, and above the horizon.
const SUN_AZ_DEG := 315.0
const SUN_ALT_DEG := 45.0
## How much steeper the shading draws the ground than it stands, so that the pistes' rolls read.
const Z_FACTOR := 1.3
## How dark ground facing straight away from the light goes: the share of its colour it keeps.
const SHADE_FLOOR := 0.62
## The snow's colour, lowest to highest ground on the picture.
const COLOR_LOW := Color(0.80, 0.84, 0.88)
const COLOR_HIGH := Color(1.0, 1.0, 1.0)
## The forest's colour, and how much of it a full stand of trees shows.
const COLOR_FOREST := Color(0.30, 0.47, 0.36)
const FOREST_MIX := 0.55
## Side in metres of the squares trees are counted in, and how many to a square make a forest.
const FOREST_CELL_M := 20.0
const FOREST_TREES := 4.0
## Contour colours: an ordinary line and an index line, mixed into the ground's colour by their alpha.
const COLOR_CONTOUR := Color(0.36, 0.30, 0.24, 0.30)
const COLOR_INDEX := Color(0.36, 0.30, 0.24, 0.62)
## Colour outside the terrain.
const COLOR_OFF := Color(0.04, 0.05, 0.08)
## A summit is the highest ground within this many metres, standing this much over the lowest there.
const PEAK_R_M := 400.0
const PEAK_RISE_M := 80.0
## Most summits called out on one picture, highest first.
const PEAKS_MAX := 6


## Paints the picture of `rect` (world x and z) from `terrain`'s heights, and `trees` (a `TreeCollision` node, or null)
## for the forest. Returns `{image, m_px, low, high, peaks}`, `peaks` as `[Vector3]`, highest first.
static func bake(terrain: Node, rect: Rect2, trees: Node) -> Dictionary:
	var m_px := maxf(MIN_M_PX, maxf(rect.size.x, rect.size.y) / MAX_PX)
	var w := maxi(int(rect.size.x / m_px), 1)
	var h := maxi(int(rect.size.y / m_px), 1)
	var sx := rect.size.x / w
	var sy := rect.size.y / h
	var heights := PackedFloat32Array()
	heights.resize(w * h)
	var low := INF
	var high := -INF
	for y in h:
		for x in w:
			var v: float = terrain.data.get_height(Vector3(rect.position.x + (x + 0.5) * sx, 0.0, rect.position.y + (y + 0.5) * sy))
			heights[y * w + x] = v
			if not is_nan(v):
				low = minf(low, v)
				high = maxf(high, v)
	var forest := _forest(trees, rect, w, h)
	var image := Image.create(w, h, false, Image.FORMAT_RGB8)
	var step := CONTOUR_M if m_px <= WIDE_M_PX else CONTOUR_WIDE_M
	var az := deg_to_rad(SUN_AZ_DEG)
	var alt := deg_to_rad(SUN_ALT_DEG)
	# The light as (east, up, south), and the shade of flat ground, which keeps the snow's own colour.
	var sun := Vector3(sin(az) * cos(alt), sin(alt), -cos(az) * cos(alt))
	var flat := sun.y
	var span := maxf(high - low, 1.0)
	for y in h:
		for x in w:
			var i := y * w + x
			var v: float = heights[i]
			if is_nan(v):
				image.set_pixel(x, y, COLOR_OFF)
				continue
			var c := COLOR_LOW.lerp(COLOR_HIGH, clampf((v - low) / span, 0.0, 1.0))
			var e := _at(heights, w, h, x + 1, y, v)
			var wv := _at(heights, w, h, x - 1, y, v)
			var s := _at(heights, w, h, x, y + 1, v)
			var n := _at(heights, w, h, x, y - 1, v)
			var normal := Vector3(-(e - wv) / (2.0 * sx) * Z_FACTOR, 1.0, -(s - n) / (2.0 * sy) * Z_FACTOR).normalized()
			var shade := clampf(normal.dot(sun), 0.0, 1.0) / flat
			var lit := SHADE_FLOOR + (1.0 - SHADE_FLOOR) * shade
			c = Color(c.r * lit, c.g * lit, c.b * minf(lit + 0.04, 1.2))
			if not forest.is_empty():
				var f: float = forest.get_pixel(x, y).r
				if f > 0.0:
					c = c.lerp(COLOR_FOREST * Color(lit, lit, lit), f * FOREST_MIX)
			# A contour where a line crosses between this pixel and the one east or south of it.
			var lo := floorf(v / step)
			var cross := -INF
			if floorf(e / step) != lo:
				cross = maxf(lo, floorf(e / step)) * step
			elif floorf(s / step) != lo:
				cross = maxf(lo, floorf(s / step)) * step
			if cross > -INF:
				var line := COLOR_INDEX if is_zero_approx(fposmod(cross, step * INDEX_EVERY)) else COLOR_CONTOUR
				c = c.lerp(Color(line.r, line.g, line.b), line.a)
			image.set_pixel(x, y, Color(minf(c.r, 1.0), minf(c.g, 1.0), minf(c.b, 1.0)))
	return {"image": image, "m_px": m_px, "low": low, "high": high, "peaks": _peaks(heights, w, h, rect, sx, sy)}


## The height at pixel (x, y), or `v` where that is off the picture or off the terrain.
static func _at(heights: PackedFloat32Array, w: int, h: int, x: int, y: int, v: float) -> float:
	if x < 0 or y < 0 or x >= w or y >= h:
		return v
	var q: float = heights[y * w + x]
	return v if is_nan(q) else q


## A w by h greyscale picture of where the forest stands (1 full, 0 none), or an empty one with no trees to read.
static func _forest(trees: Node, rect: Rect2, w: int, h: int) -> Image:
	if trees == null or not "data_dir" in trees:
		return Image.new()
	var cw := maxi(ceili(rect.size.x / FOREST_CELL_M), 1)
	var ch := maxi(ceili(rect.size.y / FOREST_CELL_M), 1)
	var counts := PackedFloat32Array()
	counts.resize(cw * ch)
	var tile_m: float = trees.tile_m
	var cpt := roundi(tile_m / trees.cell_m)
	var head := (cpt * cpt + 1) * 4
	var origin: Vector2 = trees.origin_xz
	var t0 := Vector2i(floori((rect.position.x - origin.x) / tile_m), floori((rect.position.y - origin.y) / tile_m))
	var t1 := Vector2i(floori((rect.end.x - origin.x) / tile_m), floori((rect.end.y - origin.y) / tile_m))
	var any := false
	for ty in range(maxi(t0.y, 0), t1.y + 1):
		for tx in range(maxi(t0.x, 0), t1.x + 1):
			var path := "%s/col_%d_%d.bin" % [trees.data_dir, tx, ty]
			if not FileAccess.file_exists(path):
				continue
			var rec := FileAccess.get_file_as_bytes(path).slice(head).to_float32_array()
			for k in range(0, rec.size() - 4, 5):
				var cx := int((rec[k] - rect.position.x) / FOREST_CELL_M)
				var cy := int((rec[k + 2] - rect.position.y) / FOREST_CELL_M)
				if cx >= 0 and cy >= 0 and cx < cw and cy < ch:
					counts[cy * cw + cx] += 1.0
					any = true
	if not any:
		return Image.new()
	var data := PackedByteArray()
	data.resize(cw * ch)
	for i in cw * ch:
		data[i] = int(clampf(counts[i] / FOREST_TREES, 0.0, 1.0) * 255.0)
	var img := Image.create_from_data(cw, ch, false, Image.FORMAT_L8, data)
	img.resize(w, h, Image.INTERPOLATE_BILINEAR)
	return img


## The summits on the picture: each the highest ground within `PEAK_R_M`, `PEAK_RISE_M` over the lowest there, and
## clear of the picture's edge by as much, so that a ridge the edge cuts isn't called one.
static func _peaks(heights: PackedFloat32Array, w: int, h: int, rect: Rect2, sx: float, sy: float) -> Array:
	# The highest pixel of each cell of a coarse grid first: its cells a quarter of the radius across.
	var cell := maxi(roundi(PEAK_R_M / 4.0 / sx), 1)
	var gw := ceili(float(w) / cell)
	var gh := ceili(float(h) / cell)
	var top := PackedFloat32Array()
	var bottom := PackedFloat32Array()
	var at := PackedInt32Array()
	top.resize(gw * gh)
	bottom.resize(gw * gh)
	at.resize(gw * gh)
	top.fill(-INF)
	bottom.fill(INF)
	for y in h:
		for x in w:
			var v: float = heights[y * w + x]
			if is_nan(v):
				continue
			var g := (y / cell) * gw + x / cell
			if v > top[g]:
				top[g] = v
				at[g] = y * w + x
			bottom[g] = minf(bottom[g], v)
	var r := 4
	var found := []
	for gy in range(r, gh - r):
		for gx in range(r, gw - r):
			var v: float = top[gy * gw + gx]
			if v == -INF:
				continue
			var best := true
			var floor_v := INF
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					var k := (gy + dy) * gw + gx + dx
					if top[k] > v or (top[k] == v and k < gy * gw + gx):
						best = false
						break
					floor_v = minf(floor_v, bottom[k])
				if not best:
					break
			if best and v - floor_v >= PEAK_RISE_M:
				var p: int = at[gy * gw + gx]
				found.append(Vector3(rect.position.x + (p % w + 0.5) * sx, v, rect.position.y + (p / w + 0.5) * sy))
	found.sort_custom(func(a, b): return a.y > b.y)
	return found.slice(0, PEAKS_MAX)
