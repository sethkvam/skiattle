extends Control
## Full-screen top-down map overlay for viewing free-ride landmarks and picking destinations.
##
## Bakes a north-up shaded-relief raster of the terrain on first display, then draws live markers for run starts, bus
## stops, event gates, lift tops, collision-free map labels, and the rider's position and heading. Joins the
## `hud_pages` group so the ride HUD hides its text layers while the map is open.
##
## On a ski area (task U8) the map opens on the ski area itself, not the whole terrain round it (Z shows that), over
## snow shaded by its relief with contour lines, the forest and the summits (`map_relief.gd`). The runs are drawn in
## their trail-map difficulty's colours, each lift as a line from its bottom terminal to its top with its name on it,
## and the rider with the way the camera looks and the trail it rode. On every map a column on the left holds a
## find box (/), what it finds, a compass dial (`compass.gd`) and the key.
##
## In pick mode (`pick()`), the player selects a map location with the mouse or steering inputs and Enter/Jump,
## snapping to any nearby marker within `SNAP_PX`. Used both for choosing a free-ride starting point from the menu and
## for selecting a helicopter drop zone.

const MapRelief = preload("res://scripts/map_relief.gd")
const Compass = preload("res://scripts/compass.gd")

## Minimum terrain meters represented by one pixel in the baked map image.
const BAKE_M := 25.0
## Maximum pixel dimension along the longer axis of the baked map image.
const BAKE_MAX_PX := 1024
## Screen-pixel snap radius around a marker during location picking.
const SNAP_PX := 16.0
## Pick cursor speed in pixels per second when moved with keys or analog stick.
const CURSOR_PX_S := 320.0
## Redraw interval in seconds for updating the live rider indicator.
const REDRAW_S := 1.0 / 15.0
## Outer screen margin in pixels surrounding the fitted map rectangle.
const MARGIN_PX := 24.0
## Width in pixels of the column left of the map: the find box, its finds, the compass dial and the key.
const PANEL_W := 280.0

## Baked map color for pixels outside valid terrain regions.
const COLOR_OFF := Color(0.04, 0.05, 0.08)
## Baked map color for water at or below sea level.
const COLOR_WATER := Color(0.12, 0.26, 0.42)
## Baked map color for lowest dry terrain elevation.
const COLOR_LOW := Color(0.70, 0.75, 0.76)
## Baked map color for highest dry terrain elevation.
const COLOR_HIGH := Color(0.98, 0.98, 0.99)
## Baked map color for street dots.
const COLOR_STREET := Color(0.46, 0.50, 0.55)
## Baked map color for minor course lines.
const COLOR_LINE := Color(0.32, 0.48, 0.80)
## Baked map color for major course lines.
const COLOR_MAJOR := Color(0.80, 0.16, 0.14)
## Marker color for run start dots.
const COLOR_RUN := Color(0.12, 0.62, 0.22)
## Marker color for bus stop squares.
const COLOR_STOP := Color(0.10, 0.30, 0.85)
## Marker color for event gate diamonds.
const COLOR_GATE := Color(1.0, 0.76, 0.05)
## Marker color for lift top triangles, and on a ski area the lifts' lines and bottom terminals.
const COLOR_LIFT := Color(0.45, 0.10, 0.60)
## Marker color for the rider position and heading triangle.
const COLOR_RIDER := Color(1.0, 0.25, 0.45)
## Maximum darkening factor applied to northwest-lit relief slopes.
const COLOR_SHADE := 0.35
## A ski area's runs by their trail map's difficulty, as the run list marks them (`run_picker.gd`): green easiest,
## blue more difficult, black most difficult, double black experts only, drawn black with a white dashed middle.
const RATING_COLORS := {"green": Color(0.10, 0.60, 0.22), "blue": Color(0.08, 0.34, 0.86), "black": Color(0.05, 0.05, 0.07),
		"double": Color(0.05, 0.05, 0.07)}
## A ski area's run with no difficulty on its trail map.
const COLOR_UNRATED := Color(0.42, 0.44, 0.48)
## The trail map's words for each difficulty, in the key.
const RATING_NAMES := [["green", "Easiest"], ["blue", "More difficult"], ["black", "Most difficult"], ["double", "Experts only"]]
## Width in pixels of a ski area's run line, and of the white casing under it.
const RUN_LINE_PX := 3.0
const RUN_CASING_PX := 5.5
## Width in pixels of a lift's line, and of the white casing under it.
const LIFT_LINE_PX := 2.5
const LIFT_CASING_PX := 5.5
## Radius in pixels of a lift's bottom terminal.
const FOOT_PX := 4.5
## Half-width in pixels of a summit's triangle.
const PEAK_PX := 5.0
## Font size in pixels for placed landmark labels.
const LABEL_PX := 14
## Outline stroke width in pixels around map labels (half on each side of glyphs).
const LABEL_OUTLINE_PX := 4
## Pixel clearance between a marker symbol and its label box.
const LABEL_GAP_PX := 2.0
## Radius in pixels of a named run start dot (unnamed starts draw at half radius).
const RUN_PX := 5.0
## Distance in pixels from the rider anchor to the tip of `rider_polygon()`.
## Matches `RUN_PX + LABEL_GAP_PX` (the tightest clearance any label leaves around
## its own mark) so a rider standing on any mark never overlaps a label at any heading.
const RIDER_PX := RUN_PX + LABEL_GAP_PX
## Maximum pixel distance for chaining nearby named marks into a shared label.
const MERGE_PX := 10.0
## Minimum pixel clearance a placed label maintains from other marks' symbols.
const NEAR_PX := 6.0
## Priority order of marker kinds for deterministic label placement.
const KINDS := ["gate", "stop", "run", "lift"]
## Candidate label sides tried around each mark group in priority order,
## following the eight point-feature positions of Christensen, Marks, and Shieber
## (1995) with right-first preference from Imhof (1975).
const SIDES := [Vector2(1, 0), Vector2(-1, 0), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(-1, 1), Vector2(0, -2), Vector2(0, 2)]
## Extra radial offset in pixels used when falling back to a leader-line label.
const LEADER_PX := 16.0
## Shares of the way up a lift's line where its name is tried, on the line, before round its top: a line's name sits on
## its middle, as Imhof (1975) puts a line's name along it.
const LIFT_ALONG := [0.5, 0.4, 0.6, 0.3, 0.7, 0.2, 0.8]
## Shares of the way down a run where its name is tried, centred on its line.
const RUN_ALONG := [0.5, 0.4, 0.6, 0.3, 0.7, 0.25, 0.75]
## Shortest run, in metres, whose name the map tries to fit.
const RUN_NAMED_M := 150.0
## Share of the ski area's extent left round it on its map, and the least, in metres.
const AREA_MARGIN := 0.08
const AREA_MARGIN_M := 250.0
## Metres between the breadcrumbs of the rider's trail, the most kept, and the jump that starts a new trail (a put-back,
## the heli or the bus moved the rider, not riding).
const TRAIL_STEP_M := 8.0
const TRAIL_MAX := 1500
const TRAIL_GAP_M := 60.0
## Length in pixels and half-angle in degrees of the cone showing the way the camera looks.
const CONE_PX := 60.0
const CONE_DEG := 26.0
## Most finds listed under the find box.
const FIND_MAX := 8
## Kinds the find searches, in the order it lists equally good finds.
const FIND_KINDS := ["lift", "run", "gate", "stop"]
## Height in pixels of a line in the panel's lists, and its font size.
const PANEL_LINE_PX := 24.0
const PANEL_FONT_PX := 16
## Radius in pixels of the compass dial.
const DIAL_PX := 62.0

## `FreeRide.Places` data source providing markers, streets, lines, and sea level.
var places
## Optional `Node3D` rider drawn on the map when non-null and visible.
var rider: Node3D
## True while the overlay is actively waiting for a player location pick.
var picking := false
## Current pick cursor position in control pixel coordinates.
var cursor := Vector2.ZERO
## World-space horizontal bounds covered by the terrain (`x` east, `y` as `z` south).
var bounds := Rect2()
## World-space horizontal rect the map shows: the ski area, or in Seattle and with Z `whole_rect`.
var view := Rect2()
## The whole map: `bounds`, or on a ski area the area of interest it was built for, where its terrain holds the lidar.
var whole_rect := Rect2()
## The ski area's extent, its runs, lifts and marks with `AREA_MARGIN` round them; `bounds` in Seattle.
var area := Rect2()
## True while a ski area's map shows the whole terrain (Z).
var whole := false
## True on a ski area's map.
var resort := false
## Cached baked picture of `view`, generated by `bake()`.
var image: Image
## Summits on `view`'s picture, highest first (`map_relief.gd`).
var peaks: Array = []
## The rider's trail, world x and z: a list of unbroken runs of breadcrumbs, oldest first.
var trail: Array = []
## The find's chosen place, `{kind, name, pos, line, mark}`, or empty.
var target := {}
## What the find box finds for its text, best first, and which of them is chosen.
var finds: Array = []
var find_i := 0
var _terrain: Node
var _trees: Node
var _texture: ImageTexture
var _pictures := {}                     # view rect -> {image, texture, peaks}
var _on_pick := Callable()
var _on_cancel := Callable()
var _redraw_s := 0.0
var _prompt := ""
var _labels := []                       # Cached labels() result for _labels_for size.
var _labels_for := Vector2(-1.0, -1.0)  # Control size for which _labels was computed.
var _labels_view := Rect2()             # View for which _labels was computed.
var _find_box: LineEdit
var _paused_by_find := false            # Whether the open find box paused the tree, so closing it unpauses it.
var _pulse := 0.0
var _pill: StyleBoxFlat                 # A lift's name's sign.
var _runs_drawn: Array = []             # places.lines, hardest first, as _draw_runs() draws them.


## Configures the overlay with `FreeRide.Places` `p` and `terrain`, computes map
## bounds, fills the viewport rect, and registers in the `hud_pages` group.
func setup(p, terrain: Node) -> void:
	places = p
	_terrain = terrain
	bounds = bounds_of(terrain)
	resort = p != null and p.key != "seattle"
	whole_rect = bounds
	var root := terrain.get_parent()
	if resort and root and root.has_meta("aoi_godot"):
		var a: Array = root.get_meta("aoi_godot")
		whole_rect = Rect2(a[0], a[1], a[2] - a[0], a[3] - a[1]).intersection(bounds)
	area = area_of(p, whole_rect) if resort else bounds
	view = area
	_trees = terrain.get_parent().get_node_or_null("TreeCollision") if resort and terrain.get_parent() else null
	name = "MapOverlay"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	add_to_group("hud_pages")  # Tells HUD to hide its text layers while the map is visible.
	_build_find()


## Returns the world-space horizontal `Rect2` covering all regions of `terrain`.
static func bounds_of(terrain: Node) -> Rect2:
	var size: float = float(terrain.region_size) * terrain.vertex_spacing
	var out := Rect2()
	for l: Vector2i in terrain.data.get_region_locations():
		var r := Rect2(Vector2(l) * size, Vector2(size, size))
		out = r if out.size == Vector2.ZERO else out.merge(r)
	return out


## The ski area on its map: every run's line, every lift's and every mark, with `AREA_MARGIN` of the larger side round
## them (at least `AREA_MARGIN_M`), inside `within`.
static func area_of(p, within: Rect2) -> Rect2:
	var pts := PackedVector2Array()
	for l in p.lines:
		pts.append_array(l.xz)
	for m in p.marks:
		pts.append(Vector2(m.pos.x, m.pos.z))
		if m.has("line"):
			pts.append_array(PackedVector2Array(m.line))
	if pts.is_empty():
		return within
	var out := Rect2(pts[0], Vector2.ZERO)
	for q in pts:
		out = out.expand(q)
	out = out.grow(maxf(AREA_MARGIN_M, AREA_MARGIN * maxf(out.size.x, out.size.y)))
	return out.intersection(within) if within.has_area() else out


## Lazily bakes the picture of the view: Seattle's shaded relief, water, streets and course lines, or a ski area's
## relief, contours, forest and summits (`map_relief.gd`), and uploads an `ImageTexture` when running with a display
## server.
func bake() -> void:
	if _pictures.has(view):
		var p: Dictionary = _pictures[view]
		image = p.image
		_texture = p.texture
		peaks = p.peaks
		return
	if resort:
		var b: Dictionary = MapRelief.bake(_terrain, view, _trees)
		image = b.image
		peaks = b.peaks
	else:
		_bake_city()
		peaks = []
	_texture = ImageTexture.create_from_image(image) if DisplayServer.get_name() != "headless" else null
	_pictures[view] = {"image": image, "texture": _texture, "peaks": peaks}
	_labels_for = Vector2(-1.0, -1.0)  # The summits are new symbols for the names to keep clear of.


func _bake_city() -> void:
	var m_px := maxf(BAKE_M, maxf(view.size.x, view.size.y) / BAKE_MAX_PX)
	var w := maxi(int(view.size.x / m_px), 1)
	var h := maxi(int(view.size.y / m_px), 1)
	image = Image.create(w, h, false, Image.FORMAT_RGB8)
	var sound: float = places.sound_y if places else -INF
	var heights := PackedFloat32Array()
	heights.resize(w * h)
	var low := INF
	var high := -INF
	for y in h:
		for x in w:
			var v: float = _terrain.data.get_height(Vector3(view.position.x + (x + 0.5) * m_px, 0.0, view.position.y + (y + 0.5) * m_px))
			heights[y * w + x] = v
			if not is_nan(v) and v > sound:
				low = minf(low, v)
				high = maxf(high, v)
	for y in h:
		for x in w:
			var v: float = heights[y * w + x]
			var c := COLOR_OFF
			if not is_nan(v):
				if v <= sound:
					c = COLOR_WATER
				else:
					c = COLOR_LOW.lerp(COLOR_HIGH, clampf((v - low) / maxf(high - low, 1.0), 0.0, 1.0))
					# Northwest hillshade computed from single-pixel terrain slope.
					var west: float = heights[y * w + maxi(x - 1, 0)]
					var north: float = heights[maxi(y - 1, 0) * w + x]
					if not is_nan(west) and not is_nan(north):
						var fall := (v - west + v - north) / m_px
						c = c.darkened(clampf(fall, 0.0, 1.0) * COLOR_SHADE)
			image.set_pixel(x, y, c)
	if places:
		for q in places.streets:
			_bake_dot(q, m_px, COLOR_STREET)
		for l in places.lines:
			if not l.major:
				_bake_line(l.xz, m_px, COLOR_LINE)
		for l in places.lines:
			if l.major:
				_bake_line(l.xz, m_px, COLOR_MAJOR)


func _bake_dot(q: Vector2, m_px: float, c: Color) -> void:
	var x := int((q.x - view.position.x) / m_px)
	var y := int((q.y - view.position.y) / m_px)
	if x >= 0 and y >= 0 and x < image.get_width() and y < image.get_height():
		image.set_pixel(x, y, c)


func _bake_line(xz: PackedVector2Array, m_px: float, c: Color) -> void:
	for i in xz.size() - 1:
		var n := maxi(ceili(xz[i].distance_to(xz[i + 1]) / m_px), 1)
		for k in n:
			_bake_dot(xz[i].lerp(xz[i + 1], float(k) / n), m_px, c)


## Shows the whole terrain (`on`) or, on a ski area, the ski area alone, and bakes its picture if it has none yet.
func show_whole(on: bool) -> void:
	whole = on and resort
	view = whole_rect if whole else area
	if visible:
		bake()
	queue_redraw()


## The room the map is fitted into: the control less its margins and the panel's column on the left.
func map_room() -> Rect2:
	var left := 2.0 * MARGIN_PX + PANEL_W
	return Rect2(Vector2(left, MARGIN_PX), (size - Vector2(left + MARGIN_PX, 2.0 * MARGIN_PX)).max(Vector2.ONE))


## The panel's column left of the map: the find box at its top, then its finds, the compass dial and the key.
func panel_rect() -> Rect2:
	return Rect2(Vector2(MARGIN_PX, MARGIN_PX), Vector2(PANEL_W, maxf(size.y - 3.0 * MARGIN_PX, 1.0)))


## Returns the pixel `Rect2` where the aspect-preserving map fits inside this control.
func map_rect() -> Rect2:
	var room := map_room()
	var fit := minf(room.size.x / view.size.x, room.size.y / view.size.y)
	var s := view.size * fit
	return Rect2(room.position + (room.size - s) / 2.0, s)


## Converts a 3D world position `q` (using `x` and `z`) to control pixel coordinates.
func to_px(q: Vector3) -> Vector2:
	return xz_px(Vector2(q.x, q.z))


## Converts a world horizontal point `q` (`x`, `z`) to control pixel coordinates.
func xz_px(q: Vector2) -> Vector2:
	var r := map_rect()
	return r.position + (q - view.position) / view.size * r.size


## Converts a control pixel coordinate `px` back to world horizontal coordinates `(x, z)`.
func to_world(px: Vector2) -> Vector2:
	var r := map_rect()
	return view.position + (px - r.position) / r.size * view.size


## Returns the nearest marker dictionary within `SNAP_PX` of `px`, or `{}` if none.
func mark_at(px: Vector2) -> Dictionary:
	var best := {}
	var low := SNAP_PX
	for m in places.marks:
		var d := px.distance_to(to_px(m.pos))
		if d < low:
			low = d
			best = m
	return best


## Shows or hides the map in view-only mode without location picking.
func show_map(on := true) -> void:
	if on:
		bake()
	else:
		close_find()
	picking = false
	visible = on
	queue_redraw()


## Opens the map in pick mode. Invokes `done` with `{x, z, mark}` on selection,
## or `cancelled` when the player backs out.
func pick(done: Callable, cancelled := Callable(), prompt := "Pick where to start") -> void:
	bake()
	_prompt = prompt
	_on_pick = done
	_on_cancel = cancelled
	picking = true
	visible = true
	cursor = map_rect().get_center()
	queue_redraw()


## Completes an active pick at control pixel `px`, snapping to a nearby mark if
## one exists within `SNAP_PX`, hides the map, and invokes the pick callback.
func pick_at(px: Vector2) -> void:
	var m := mark_at(px)
	var at: Vector2 = Vector2(m.pos.x, m.pos.z) if not m.is_empty() else to_world(px)
	close_find()
	picking = false
	visible = false
	if _on_pick.is_valid():
		_on_pick.call({"x": at.x, "z": at.y, "mark": m})


## Cancels an active pick, hides the map, and invokes the cancel callback if valid.
func cancel_pick() -> void:
	close_find()
	picking = false
	visible = false
	if _on_cancel.is_valid():
		_on_cancel.call()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if finding():
		if event.is_action_pressed("ride_menu") or (event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE):
			close_find()
		elif event is InputEventKey and event.pressed and event.physical_keycode in [KEY_UP, KEY_DOWN]:
			if not finds.is_empty():
				find_i = posmod(find_i + (1 if event.physical_keycode == KEY_DOWN else -1), finds.size())
				queue_redraw()
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _find_row(event.position) >= 0:
			choose(finds[_find_row(event.position)])
		elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] \
				and not _find_box.get_rect().has_point(event.position):
			close_find()  # A click anywhere else leaves the box, and does nothing more: the next one picks.
		else:
			return  # Typing goes on to the find box.
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and (KEY_SLASH in [event.keycode, event.physical_keycode] or event.unicode == 47):
		open_find()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_Z and resort:
		show_whole(not whole)
	elif not picking:
		return
	elif event is InputEventMouseButton and panel_rect().has_point(event.position):
		return  # The panel's: a click on the find box opens it.
	elif event is InputEventMouseMotion:
		cursor = event.position
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			pick_at(event.position)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			cancel_pick()
	elif event.is_action_pressed("ride_menu"):
		cancel_pick()
	elif event.is_action_pressed("ride_jump") or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ENTER):
		pick_at(cursor)
	else:
		return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_record()
	if not visible:
		return
	if picking and not finding():
		var move := Vector2(Input.get_axis("ride_left", "ride_right"), Input.get_axis("ride_tuck", "ride_brake"))
		if move != Vector2.ZERO:
			cursor = (cursor + move * CURSOR_PX_S * delta).clamp(Vector2.ZERO, size)
			queue_redraw()
	_pulse = fmod(_pulse + delta, 1.0)
	_redraw_s -= delta
	if _redraw_s <= 0.0 and ((rider and rider.visible) or not target.is_empty()):
		_redraw_s = REDRAW_S
		queue_redraw()


## Adds the rider's place to `trail` once it has gone `TRAIL_STEP_M` from the last breadcrumb, starting a new run of
## them after a jump of `TRAIL_GAP_M` or more, and keeping the last `TRAIL_MAX`.
func _record() -> void:
	if rider == null or not rider.visible or not rider.is_inside_tree():
		return
	var at := Vector2(rider.global_position.x, rider.global_position.z)
	if trail.is_empty() or trail[-1].is_empty() or at.distance_to(trail[-1][-1]) >= TRAIL_GAP_M:
		trail.append(PackedVector2Array([at]))
	elif at.distance_to(trail[-1][-1]) >= TRAIL_STEP_M:
		trail[-1].append(at)
	else:
		return
	var n := 0
	for t: PackedVector2Array in trail:
		n += t.size()
	while n > TRAIL_MAX:
		if trail[0].size() <= n - TRAIL_MAX:
			n -= trail[0].size()
			trail.remove_at(0)
		else:
			trail[0] = trail[0].slice(n - TRAIL_MAX)
			n = TRAIL_MAX


## The bearing the compasses show: the way the camera looks, or NAN with no rider on the map.
func facing_deg() -> float:
	if rider == null or not rider.visible:
		return NAN
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam:
		return Compass.bearing_deg(Compass.facing(cam))
	return Compass.bearing_deg(rider.heading) if "heading" in rider else NAN


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, 0.55))
	var r := map_rect()
	if _texture:
		draw_texture_rect(_texture, r, false, Color(1.0, 1.0, 1.0, 0.95))
	var font := get_theme_default_font()
	_draw_target_glow()
	if resort:
		_draw_runs()
		_draw_lifts()
	_draw_trail()
	_draw_cone()
	for m in places.marks:
		if m.kind == "run":
			_draw_mark(m)
	for m in places.marks:
		if m.kind != "run":
			_draw_mark(m)
	for p: Vector3 in peaks:
		_draw_peak(to_px(p))
	if not picking:
		for l in labels():
			if l.placed:
				_draw_label(font, l)
	_draw_target(font)
	if rider and rider.visible:
		var way := Vector2.UP
		if "heading" in rider:
			way = Vector2(rider.heading.x, rider.heading.z).normalized()
		draw_colored_polygon(rider_polygon(to_px(rider.global_position), way), COLOR_RIDER)
	_draw_panel(font)
	if picking:
		draw_line(cursor + Vector2.LEFT * 14.0, cursor + Vector2.RIGHT * 14.0, Color.WHITE, 2.0)
		draw_line(cursor + Vector2.UP * 14.0, cursor + Vector2.DOWN * 14.0, Color.WHITE, 2.0)
		var near := mark_at(cursor)
		if not near.is_empty():
			_label(font, cursor + Vector2(18.0, -10.0), near.name, 20)
	_label(font, Vector2(MARGIN_PX, size.y - 8.0), help_text(), 18)


## The keys the map takes now, for the line along its foot. While the find box has the keys, letters type, so it
## names only the keys that leave it.
func help_text() -> String:
	if finding():
		return "Type a name.   Up, Down: choose.   Enter: take it.   Esc or a click on the map: back."
	var help := "/: find a lift or run" if resort else "/: find a run, gate or bus stop"
	if resort:
		help += "   Z: %s" % ("the ski area" if whole else "the whole map")
	if picking:
		return _prompt + ": click, or steer and press Enter.   Esc: back.   " + help
	return help + "   G: close"


## A ski area's runs: each line on a white casing in its difficulty's colour, the double blacks with a white dashed
## middle. The easiest go on top, so that a stretch an easier run shares with a harder one shows the easier colour.
func _draw_runs() -> void:
	if _runs_drawn.size() != places.lines.size():
		var order := {"": 0, "green": 1, "blue": 2, "black": 3, "double": 4}
		_runs_drawn = places.lines.duplicate()
		_runs_drawn.sort_custom(func(a, b): return order.get(a.rating, 0) > order.get(b.rating, 0))
	var lines := _runs_drawn
	var px := lines.map(func(l): return _px_line(l.xz))
	for i in lines.size():
		draw_polyline(px[i], Color(1.0, 1.0, 1.0, 0.85), RUN_CASING_PX, true)
	for i in lines.size():
		draw_polyline(px[i], RATING_COLORS.get(lines[i].rating, COLOR_UNRATED), RUN_LINE_PX, true)
		if lines[i].rating == "double":
			for k in px[i].size() - 1:
				draw_dashed_line(px[i][k], px[i][k + 1], Color.WHITE, 1.0, 4.0)


## Each lift: its line from the bottom terminal to the top on a white casing, and the bottom terminal's dot.
func _draw_lifts() -> void:
	for m in places.marks:
		if m.kind == "lift" and m.has("line"):
			var a := xz_px(m.line[0])
			var b := xz_px(m.line[1])
			draw_line(a, b, Color(1.0, 1.0, 1.0, 0.9), LIFT_CASING_PX, true)
			draw_line(a, b, COLOR_LIFT, LIFT_LINE_PX, true)
	for m in places.marks:
		if m.kind == "lift" and m.has("line"):
			var a := xz_px(m.line[0])
			draw_circle(a, FOOT_PX + 1.5, Color.WHITE)
			draw_circle(a, FOOT_PX, COLOR_LIFT)


func _draw_peak(at: Vector2) -> void:
	var tri := PackedVector2Array([at + Vector2(0.0, -PEAK_PX), at + Vector2(PEAK_PX, PEAK_PX * 0.8), at + Vector2(-PEAK_PX, PEAK_PX * 0.8)])
	draw_colored_polygon(tri, Color(0.18, 0.15, 0.12))
	draw_polyline(tri + PackedVector2Array([tri[0]]), Color.WHITE, 1.0, true)


## The rider's trail: a breadcrumb every `TRAIL_STEP_M`, fading with age.
func _draw_trail() -> void:
	var n := 0
	for t: PackedVector2Array in trail:
		n += t.size()
	var k := 0
	for t: PackedVector2Array in trail:
		for q in t:
			k += 1
			var c := COLOR_RIDER
			c.a = 0.25 + 0.65 * float(k) / maxf(n, 1.0)
			draw_circle(xz_px(q), 1.8, c)


## The way the camera looks, as a pale cone from the rider.
func _draw_cone() -> void:
	var deg := facing_deg()
	if is_nan(deg):
		return
	var at := to_px(rider.global_position)
	var pts := PackedVector2Array([at])
	for k in 9:
		var a := deg_to_rad(deg - CONE_DEG + 2.0 * CONE_DEG * k / 8.0)
		pts.append(at + Vector2(sin(a), -cos(a)) * CONE_PX)
	draw_colored_polygon(pts, Color(1.0, 1.0, 1.0, 0.28))


## The find's place: its line or mark under a pulsing glow, drawn under the runs.
func _draw_target_glow() -> void:
	if target.is_empty():
		return
	var c := Compass.COLOR_TARGET
	c.a = 0.45 + 0.3 * sin(_pulse * TAU)
	var line: PackedVector2Array = target.line
	if line.size() >= 2:
		draw_polyline(_px_line(line), c, 12.0, true)
	draw_arc(to_px(target.pos), 14.0 + 6.0 * _pulse, 0.0, TAU, 32, c, 3.0, true)


## A dashed line from the rider to the nearest point of the find's place.
func _draw_target(font: Font) -> void:
	if target.is_empty() or rider == null or not rider.visible:
		return
	var aim := target_from(rider.global_position)
	var a := to_px(rider.global_position)
	var b := xz_px(aim.at)
	draw_dashed_line(a, b, Color.BLACK, 3.0, 8.0)
	draw_dashed_line(a, b, Compass.COLOR_TARGET, 1.5, 8.0)


## Where the find's place is from world position `from`: `{name, pos, at, m, deg}`, `at` the nearest point of its line
## (or its mark) over the ground, `m` the metres to it and `deg` its bearing. Empty with no place found.
func target_from(from: Vector3) -> Dictionary:
	if target.is_empty():
		return {}
	var here := Vector2(from.x, from.z)
	var at := Vector2(target.pos.x, target.pos.z)
	var line: PackedVector2Array = target.line
	for i in line.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(here, line[i], line[i + 1])
		if q.distance_to(here) < at.distance_to(here):
			at = q
	return {"name": target.name, "pos": target.pos, "at": at, "m": at.distance_to(here),
			"deg": Compass.bearing_deg(Vector3(at.x - here.x, 0.0, at.y - here.y))}


func _px_line(xz: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(xz.size())
	var r := map_rect()
	for i in xz.size():
		out[i] = r.position + (xz[i] - view.position) / view.size * r.size
	return out


func _draw_mark(m: Dictionary) -> void:
	var at := to_px(m.pos)
	match m.kind:
		"run":
			if resort:
				draw_circle(at, (RUN_PX if m.major else RUN_PX / 2.0), Color(0.1, 0.1, 0.12))
				draw_circle(at, (RUN_PX if m.major else RUN_PX / 2.0) - 1.0, Color.WHITE)
			else:
				draw_circle(at, RUN_PX if m.major else RUN_PX / 2.0, COLOR_RUN)
		"stop":
			draw_rect(Rect2(at - Vector2(6.0, 6.0), Vector2(12.0, 12.0)), COLOR_STOP)
		"gate":
			draw_colored_polygon(PackedVector2Array([at + Vector2(0.0, -9.0), at + Vector2(9.0, 0.0), at + Vector2(0.0, 9.0), at + Vector2(-9.0, 0.0)]), COLOR_GATE)
		"lift":
			var tri := PackedVector2Array([at + Vector2(0.0, -8.0), at + Vector2(7.0, 5.0), at + Vector2(-7.0, 5.0)])
			draw_colored_polygon(tri, COLOR_LIFT)
			if resort:
				draw_polyline(tri + PackedVector2Array([tri[0]]), Color.WHITE, 1.5, true)


## Returns the three-vertex rider indicator triangle centered at pixel `at` and
## pointing in unit direction `way`, extending `RIDER_PX` to its tip.
static func rider_polygon(at: Vector2, way: Vector2) -> PackedVector2Array:
	var side := way.orthogonal()
	var back := RIDER_PX * 8.0 / 13.0
	return PackedVector2Array([at + way * RIDER_PX, at - way * back + side * back, at - way * back - side * back])


## Returns the pixel bounding `Rect2` of marker `m`'s drawn symbol.
func symbol_rect(m: Dictionary) -> Rect2:
	var at := to_px(m.pos)
	match m.kind:
		"run":
			var h := RUN_PX if m.major else RUN_PX / 2.0
			return Rect2(at - Vector2(h, h), Vector2(2.0 * h, 2.0 * h))
		"stop":
			return Rect2(at - Vector2(6.0, 6.0), Vector2(12.0, 12.0))
		"gate":
			return Rect2(at - Vector2(9.0, 9.0), Vector2(18.0, 18.0))
		"lift":
			return Rect2(at - Vector2(7.0, 8.0), Vector2(14.0, 13.0))
	return Rect2(at, Vector2.ZERO)


## Whether mark `m` is drawn larger than an unnamed run's dot, so that no name may cover it.
static func drawn_large(m: Dictionary) -> bool:
	return m.major or m.kind != "run"


## Whether mark `m` gets a name on the map: the named marks of task U4, and on a ski area every lift.
static func named(m: Dictionary) -> bool:
	return m.major or m.kind == "lift"


## The name mark `m` shows on the map: a lift's own name, otherwise the mark's.
static func title(m: Dictionary) -> String:
	return String(m.get("lift", m.name))


## The symbols labels keep clear of besides the marks': a ski area's lifts' bottom terminals and its summits.
func _extra_symbols() -> Array:
	var out := []
	if resort:
		for m in places.marks:
			if m.kind == "lift" and m.has("line"):
				var a := xz_px(m.line[0])
				out.append(Rect2(a - Vector2.ONE * (FOOT_PX + 1.5), Vector2.ONE * 2.0 * (FOOT_PX + 1.5)))
	for p: Vector3 in peaks:
		out.append(_peak_rect(to_px(p)))
	return out


static func _peak_rect(at: Vector2) -> Rect2:
	return Rect2(at - Vector2(PEAK_PX + 1.0, PEAK_PX + 1.0), Vector2(2.0 * PEAK_PX + 2.0, 1.8 * PEAK_PX + 2.0))


## Deterministically computes collision-free label placements for all named
## markers at the control's current size, caching the result until `size` or the view changes.
##
## Nearby marks within `MERGE_PX` chain into a single multi-line label, and each
## unique landmark name appears at most once. Candidate positions try `SIDES`
## adjacent to the mark group first and then `LEADER_PX` farther out with a
## leader line, rejecting positions outside `map_rect()` or within `NEAR_PX` of
## any other major or non-run symbol. A lift alone tries its own line first, at `LIFT_ALONG`. Greedy placement
## prioritizes `KINDS` order, avoids blocking remaining labels when possible, and retries with unplaced
## labels promoted first to maximize placed count.
##
## On a ski area, once those stand, the summits' heights and then the runs' names, longest run first, take what room
## is left: each its first place, centred on its run's line at `RUN_ALONG` or round its summit, that clears every
## label, leader and symbol already there. None of these moves a label above, and one with no room goes unnamed.
##
## Returns an array of dictionaries:
## `{text, lines, kinds, rect, align, leader, marks, placed}`, `kinds` naming each line's style: a mark's kind, "peak",
## or a run's difficulty for a run's name on its line.
func labels() -> Array:
	if _labels_for == size and _labels_view == view:
		return _labels
	bake()  # The summits are on the picture, and their names among these.
	var font := get_theme_default_font()
	var line_h := font.get_height(LABEL_PX)
	var pad := LABEL_OUTLINE_PX / 2.0
	var r := map_rect()
	# On the whole of a ski area's map its lifts but the highest are named only where there is room (`_fill()`).
	var names: Array = []
	for kind in KINDS:
		names.append_array(places.marks.filter(func(m): return m.kind == kind and named(m) and (not whole or m.major or kind != "lift")))
	var symbols: Array = names.map(symbol_rect)
	var extra: Array = places.marks.filter(func(m): return drawn_large(m) and not names.has(m)).map(symbol_rect) + _extra_symbols()
	var out := []
	var spots := []  # Per-label candidate placements in preference order: [{rect, align, leader}].
	var listed := {}
	for g in _groups(names):
		var lines := PackedStringArray()
		var kinds := PackedStringArray()
		var box: Rect2 = symbols[g[0]]
		for k in g:
			box = box.merge(symbols[k])
			if not listed.has(title(names[k])):
				listed[title(names[k])] = true
				lines.append(title(names[k]))
				kinds.append(names[k].kind)
		if lines.is_empty():
			continue
		var s := _label_size(font, lines, line_h, pad)
		var others: Array = extra.duplicate()
		for k in symbols.size():
			if not g.has(k):
				others.append(symbols[k])
		var mine := []
		if g.size() == 1 and names[g[0]].has("line") and resort:
			var near: Array = others + [symbols[g[0]]]
			for f: float in LIFT_ALONG:
				var c := Rect2(xz_px(names[g[0]].line[0].lerp(names[g[0]].line[1], f)) - s / 2.0, s)
				var padded := c.grow(NEAR_PX)
				if r.encloses(c) and not near.any(func(q): return padded.intersects(q)):
					mine.append({"rect": c, "align": 0.5, "leader": PackedVector2Array()})
		for out_px in [0.0, LEADER_PX]:
			for side: Vector2 in SIDES:
				var c := _beside(side, box.grow(out_px), s)
				var leader := _leader(box, c) if out_px > 0.0 else PackedVector2Array()
				var padded := c.grow(NEAR_PX)
				if r.encloses(c) and not others.any(func(q): return padded.intersects(q) or crosses(leader, q)):
					mine.append({"rect": c, "align": _align(side), "leader": leader})
		spots.append(mine)
		out.append({"text": "\n".join(lines), "lines": lines, "kinds": kinds, "rect": _beside(SIDES[0], box, s), "align": _align(SIDES[0]),
				"leader": PackedVector2Array(), "marks": g.map(func(k): return names[k]), "placed": false})
	# Try initial priority order, then promote unplaced labels to the front while placement count improves.
	var order: Array = range(out.size())
	var best_order := order
	var best := {}
	for attempt in out.size():
		var picks := _greedy(order, spots)
		if attempt == 0 or picks.size() > best.size():
			best = picks
			best_order = order
		var left := order.filter(func(i): return not picks.has(i) and not spots[i].is_empty())
		var next: Array = left + order.filter(func(i): return not left.has(i))
		if left.is_empty() or next == order:
			break
		order = next
	for i in best:
		out[i].merge(best[i], true)
		out[i].placed = true
	out = best_order.map(func(i): return out[i])
	if resort:
		out.append_array(_fill(font, line_h, pad, r, out.filter(func(l): return l.placed), symbols + extra, listed))
	_labels_for = size
	_labels_view = view
	_labels = out
	return out


func _label_size(font: Font, lines: PackedStringArray, line_h: float, pad: float) -> Vector2:
	var w := 0.0
	for line in lines:
		w = maxf(w, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1.0, LABEL_PX).x)
	return Vector2(w, lines.size() * line_h) + Vector2.ONE * 2.0 * pad


## The labels that take what room `placed` leaves on a ski area's map: on the whole map the lifts not named yet, then
## the summits' heights, then the runs' names, longest run first. Each goes in the first of its places that lies inside
## `r`, keeps `NEAR_PX` from every one of `symbols` but its own (whose `LABEL_GAP_PX` a place beside it keeps) and clears
## every label and leader there; a name already in `listed` isn't written again.
func _fill(font: Font, line_h: float, pad: float, r: Rect2, placed: Array, symbols: Array, listed: Dictionary) -> Array:
	var out := []
	var taken: Array = placed.duplicate()
	var wants := []  # [{lines, kinds, own, marks, tries: [{rect, align, leader, beside}]}]
	for m in places.marks:
		if m.kind != "lift" or not m.has("line") or listed.has(title(m)):
			continue
		listed[title(m)] = true
		var lines := PackedStringArray([title(m)])
		var s := _label_size(font, lines, line_h, pad)
		var box := symbol_rect(m)
		var tries := []
		for f: float in LIFT_ALONG:
			tries.append({"rect": Rect2(xz_px(m.line[0].lerp(m.line[1], f)) - s / 2.0, s), "align": 0.5, "leader": PackedVector2Array(), "beside": false})
		for side: Vector2 in SIDES:
			tries.append({"rect": _beside(side, box, s), "align": _align(side), "leader": PackedVector2Array(), "beside": true})
		wants.append({"lines": lines, "kinds": PackedStringArray(["lift"]), "own": box, "marks": [m], "tries": tries})
	for p: Vector3 in peaks:
		var text := _height_text(p.y)
		if listed.has(text):
			continue
		listed[text] = true
		var lines := PackedStringArray([text])
		var s := _label_size(font, lines, line_h, pad)
		var box := _peak_rect(to_px(p))
		wants.append({"lines": lines, "kinds": PackedStringArray(["peak"]), "own": box, "marks": [],
				"tries": SIDES.map(func(side): return {"rect": _beside(side, box, s), "align": _align(side), "leader": PackedVector2Array(), "beside": true})})
	var runs: Array = places.lines.filter(func(l): return l.get("name", "") != "" and _length(l.xz) >= RUN_NAMED_M)
	runs.sort_custom(func(a, b): return _length(a.xz) > _length(b.xz) or (_length(a.xz) == _length(b.xz) and a.name < b.name))
	for l in runs:
		if listed.has(l.name):
			continue
		listed[l.name] = true
		var lines := PackedStringArray([l.name])
		var s := _label_size(font, lines, line_h, pad)
		var tries := []
		for f: float in RUN_ALONG:
			tries.append({"rect": Rect2(xz_px(_along(l.xz, f)) - s / 2.0, s), "align": 0.5, "leader": PackedVector2Array(), "beside": false})
		wants.append({"lines": lines, "kinds": PackedStringArray([l.rating if l.rating != "" else "piste"]), "own": Rect2(), "marks": [], "tries": tries})
	for want in wants:
		for c: Dictionary in want.tries:
			var padded: Rect2 = c.rect.grow(NEAR_PX)
			if not r.encloses(c.rect) or symbols.any(func(q): return q != want.own and padded.intersects(q)):
				continue
			if want.own.has_area() and (c.rect.grow(LABEL_GAP_PX - 0.01) if c.beside else padded).intersects(want.own):
				continue
			if taken.any(func(t): return _overlap(t, c)):
				continue
			var l := {"text": "\n".join(want.lines), "lines": want.lines, "kinds": want.kinds, "rect": c.rect, "align": c.align,
					"leader": c.leader, "marks": want.marks, "placed": true}
			out.append(l)
			taken.append(l)
			break
	return out


## "1,781 m": a summit's height as its callout writes it.
static func _height_text(y: float) -> String:
	var m := roundi(y)
	return ("%d,%03d m" % [m / 1000, m % 1000]) if m >= 1000 else "%d m" % m


static func _length(xz: PackedVector2Array) -> float:
	var out := 0.0
	for i in xz.size() - 1:
		out += xz[i].distance_to(xz[i + 1])
	return out


## The point share `f` of the way along polyline `xz`.
static func _along(xz: PackedVector2Array, f: float) -> Vector2:
	var want := _length(xz) * f
	for i in xz.size() - 1:
		var d := xz[i].distance_to(xz[i + 1])
		if want <= d and d > 0.0:
			return xz[i].lerp(xz[i + 1], want / d)
		want -= d
	return xz[-1]


## Clusters indices of `named` marks that lie within `MERGE_PX` of another mark
## in the cluster, preserving first-seen order.
func _groups(marks: Array) -> Array:
	var groups: Array = []
	for k in marks.size():
		var at := to_px(marks[k].pos)
		var into: Array = []  # First group near k, absorbing any additional nearby groups.
		var i := 0
		while i < groups.size():
			var g: Array = groups[i]
			if not g.any(func(o): return at.distance_to(to_px(marks[o].pos)) <= MERGE_PX):
				i += 1
			elif into.is_empty():
				into = g
				i += 1
			else:
				into.append_array(g)
				groups.remove_at(i)
		if into.is_empty():
			groups.append([k])
		else:
			into.append(k)
	return groups


## Greedily selects non-overlapping placements in `order`, preferring the first
## valid spot that leaves every remaining label with at least one valid option.
static func _greedy(order: Array, spots: Array) -> Dictionary:
	var live := spots.duplicate()
	var picks := {}
	for n in order.size():
		var i: int = order[n]
		var pick: Dictionary = {}
		for c in live[i]:
			if not _leaves_none(c, live, order, n):
				pick = c
				break
		if pick.is_empty() and not live[i].is_empty():
			pick = live[i][0]
		if pick.is_empty():
			continue
		picks[i] = pick
		for k in range(n + 1, order.size()):
			live[order[k]] = live[order[k]].filter(func(d): return not _overlap(pick, d))
	return picks


## Returns true if choosing placement `c` eliminates every remaining candidate
## for any label scheduled after index `n` in `order`.
static func _leaves_none(c: Dictionary, live: Array, order: Array, n: int) -> bool:
	for k in range(n + 1, order.size()):
		var later: Array = live[order[k]]
		if not later.is_empty() and later.all(func(d): return _overlap(c, d)):
			return true
	return false


## Returns true if two candidate label placements collide via their rectangles
## or leader segments.
static func _overlap(a: Dictionary, b: Dictionary) -> bool:
	if a.rect.intersects(b.rect) or crosses(a.leader, b.rect) or crosses(b.leader, a.rect):
		return true
	return a.leader.size() == 2 and b.leader.size() == 2 and Geometry2D.segment_intersects_segment(a.leader[0], a.leader[1], b.leader[0], b.leader[1]) != null


## Places a label rectangle of size `s` on the given `side` of `box`.
## `side.x` selects right (1), left (-1), or centered (0). `side.y` selects
## vertically centered (0), ending at center (-1), starting at center (1), or
## clear above/below (-2, 2).
static func _beside(side: Vector2, box: Rect2, s: Vector2) -> Rect2:
	var c := box.get_center()
	var x := c.x - s.x / 2.0
	if side.x > 0.0:
		x = box.end.x + LABEL_GAP_PX
	elif side.x < 0.0:
		x = box.position.x - LABEL_GAP_PX - s.x
	var y := c.y - s.y / 2.0
	match int(side.y):
		-1:
			y = c.y - s.y
		1:
			y = c.y
		-2:
			y = box.position.y - LABEL_GAP_PX - s.y
		2:
			y = box.end.y + LABEL_GAP_PX
	return Rect2(Vector2(x, y), s)


## Returns horizontal text alignment fraction inside a label box (0 left, 0.5 center, 1 right).
static func _align(side: Vector2) -> float:
	return 0.0 if side.x > 0.0 else 1.0 if side.x < 0.0 else 0.5


## Builds the two-point leader segment connecting the edge of `box` to the
## nearest point on label rectangle `c`.
static func _leader(box: Rect2, c: Rect2) -> PackedVector2Array:
	var to := box.get_center().clamp(c.position, c.end)
	return PackedVector2Array([to.clamp(box.position, box.end), to])


## Returns true if two-point segment `leader` intersects or lies inside `rect`.
static func crosses(leader: PackedVector2Array, rect: Rect2) -> bool:
	if leader.size() != 2:
		return false
	if rect.has_point(leader[0]) or rect.has_point(leader[1]):
		return true
	var c := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for i in 4:
		if Geometry2D.segment_intersects_segment(leader[0], leader[1], c[i], c[(i + 1) % 4]) != null:
			return true
	return false


func _draw_label(font: Font, l: Dictionary) -> void:
	if l.leader.size() == 2:
		draw_line(l.leader[0], l.leader[1], Color.BLACK, 3.0)
		draw_line(l.leader[0], l.leader[1], Color.WHITE, 1.0)
	var inner: Rect2 = l.rect.grow(-LABEL_OUTLINE_PX / 2.0)
	var line_h := font.get_height(LABEL_PX)
	var kinds: PackedStringArray = l.get("kinds", PackedStringArray())
	for i in l.lines.size():
		var kind: String = kinds[i] if i < kinds.size() else ""
		var w := font.get_string_size(l.lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1.0, LABEL_PX).x
		var at: Vector2 = inner.position + Vector2((inner.size.x - w) * l.align, i * line_h + font.get_ascent(LABEL_PX))
		if kind == "lift" and resort:
			# A lift's name in white on its colour, as a sign on the lift would be.
			if _pill == null:
				_pill = StyleBoxFlat.new()
				_pill.bg_color = COLOR_LIFT
				_pill.border_color = Color.WHITE
				_pill.set_border_width_all(1)
				_pill.set_corner_radius_all(4)
			draw_style_box(_pill, Rect2(Vector2(at.x - LABEL_OUTLINE_PX / 2.0, inner.position.y + i * line_h - LABEL_OUTLINE_PX / 2.0),
					Vector2(w + LABEL_OUTLINE_PX, line_h + LABEL_OUTLINE_PX)))
			draw_string(font, at, l.lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1.0, LABEL_PX, Color.WHITE)
		elif RATING_COLORS.has(kind) or kind == "piste" or kind == "peak":
			# A run's name in its difficulty's colour, and a summit's height in brown, each on a white halo.
			var c: Color = RATING_COLORS.get(kind, COLOR_UNRATED if kind == "piste" else Color(0.30, 0.22, 0.14))
			draw_string_outline(font, at, l.lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1.0, LABEL_PX, LABEL_OUTLINE_PX, Color(1.0, 1.0, 1.0, 0.92))
			draw_string(font, at, l.lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1.0, LABEL_PX, c)
		else:
			_label(font, at, l.lines[i], LABEL_PX)


func _label(font: Font, at: Vector2, text: String, font_px: int) -> void:
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_px, LABEL_OUTLINE_PX, Color.BLACK)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_px, Color.WHITE)


# --- The panel: find box, finds, compass dial and key ---------------------------------------------------------------

func _build_find() -> void:
	_find_box = LineEdit.new()
	_find_box.name = "Find"
	_find_box.placeholder_text = "/  Find a lift or run" if resort else "/  Find a run, gate or stop"
	_find_box.add_theme_font_size_override("font_size", 18)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.06, 0.07, 0.10, 0.92)
	box.border_color = Color(1.0, 1.0, 1.0, 0.6)
	box.set_border_width_all(1)
	box.set_corner_radius_all(6)
	box.set_content_margin_all(8)
	_find_box.add_theme_stylebox_override("normal", box)
	var lit: StyleBoxFlat = box.duplicate()
	lit.border_color = Compass.COLOR_TARGET
	lit.set_border_width_all(2)
	_find_box.add_theme_stylebox_override("focus", lit)
	_find_box.position = Vector2(MARGIN_PX, MARGIN_PX)
	_find_box.size = Vector2(PANEL_W, 40.0)
	_find_box.text_changed.connect(_on_find_text)
	_find_box.text_submitted.connect(func(_t): choose(finds[find_i] if find_i < finds.size() else {}))
	_find_box.focus_entered.connect(_on_find_focus)
	_find_box.focus_exited.connect(close_find)
	add_child(_find_box)


## Whether the find box has the keys.
func finding() -> bool:
	return _find_box != null and _find_box.has_focus()


## Gives the find box the keys, the last name in it selected so that typing replaces it. During a ride the ride holds
## still while they type (the tree pauses, as Esc's pause does), since the keys that write a name also steer.
func open_find() -> void:
	if not finding():
		_find_box.grab_focus()
	# A LineEdit given focus while an arrow is down takes it as focus moved by the arrows, and doesn't start editing,
	# so a player steering as they press "/" would type nothing (the review of #3). edit() starts it either way.
	_find_box.edit()
	_find_box.select_all()
	_on_find_focus()


func _on_find_focus() -> void:
	if is_inside_tree() and not get_tree().paused:
		get_tree().paused = true
		_paused_by_find = true
	_on_find_text(_find_box.text)


## Takes the keys back from the find box, and lets the ride go on if the find paused it.
func close_find() -> void:
	if _find_box and _find_box.has_focus():
		_find_box.release_focus()
	if _paused_by_find and is_inside_tree():
		get_tree().paused = false
	_paused_by_find = false
	queue_redraw()


func _on_find_text(text: String) -> void:
	finds = find(text)
	find_i = 0
	queue_redraw()


## The lifts, runs, event gates and bus stops whose names hold every word of `query` (any case), best first: a name
## that starts with it, then one with a word that starts with its first word, then the rest; lifts before runs, gates
## and stops where they tie. Each `{kind, name, pos, line, mark}`: `pos` where a pick goes (a lift's top, a run's
## start), `line` the world x and z it covers (a lift bottom to top, a run's line), `mark` its mark in `places.marks`.
func find(query: String) -> Array:
	var words := Array(query.strip_edges().to_lower().split(" ", false))
	if words.is_empty():
		return []
	var all := []
	for m in places.marks:
		if m.kind == "lift":
			all.append({"kind": "lift", "name": title(m), "pos": m.pos, "line": PackedVector2Array(m.get("line", [])), "mark": m})
		elif m.kind in ["gate", "stop"]:
			all.append({"kind": m.kind, "name": m.name, "pos": m.pos, "line": PackedVector2Array(), "mark": m})
	var seen := {}
	for l in places.lines:
		var n: String = l.get("name", "")
		if n != "" and not seen.has(n):
			seen[n] = true
			var start: Dictionary = l.get("start", {})
			all.append({"kind": "run", "name": n, "rating": l.get("rating", ""), "pos": start.get("pos", Vector3(l.xz[0].x, 0.0, l.xz[0].y)),
					"line": l.xz, "mark": start})
	var hits := []
	for e in all:
		var low: String = e.name.to_lower()
		if words.all(func(w): return low.contains(w)):
			var rank := 0 if low.begins_with(" ".join(words)) else 1 if (" " + low).contains(" " + words[0]) else 2
			hits.append([rank, FIND_KINDS.find(e.kind), low, e])
	hits.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and (a[1] < b[1] or (a[1] == b[1] and a[2] < b[2]))))
	return hits.slice(0, FIND_MAX).map(func(h): return h[3])


## Makes `f` (one of `find()`'s, or empty to clear it) the map's chosen place: the map lights it and draws the way to
## it, the ride HUD's compass points at it, and a pick's cursor goes to where a pick there lands. Closes the find box.
func choose(f: Dictionary) -> void:
	target = f
	close_find()
	if not f.is_empty() and picking:
		cursor = to_px(f.pos)
	queue_redraw()


## The finds' rows under the find box, in the control's pixels.
func _find_rows() -> Array:
	var out := []
	var top := MARGIN_PX + 48.0
	for i in finds.size():
		out.append(Rect2(Vector2(MARGIN_PX, top + i * PANEL_LINE_PX), Vector2(PANEL_W, PANEL_LINE_PX)))
	return out


func _find_row(px: Vector2) -> int:
	if not finding():
		return -1
	var rows := _find_rows()
	for i in rows.size():
		if rows[i].has_point(px):
			return i
	return -1


func _draw_panel(font: Font) -> void:
	var panel := panel_rect()
	var y := MARGIN_PX + 48.0
	if finding():
		var rows := _find_rows()
		if finds.is_empty() and _find_box.text.strip_edges() != "":
			_panel_text(font, Vector2(MARGIN_PX + 8.0, y + 17.0), "Nothing by that name", Color(1.0, 1.0, 1.0, 0.7))
			y += PANEL_LINE_PX
		for i in finds.size():
			var f: Dictionary = finds[i]
			if i == find_i:
				draw_rect(rows[i], Color(1.0, 0.76, 0.05, 0.35))
			_panel_text(font, rows[i].position + Vector2(8.0, 17.0), "%s   %s" % [f.name, _kind_word(f)], Color.WHITE)
		y += finds.size() * PANEL_LINE_PX + 8.0
	if not target.is_empty():
		var line: String = target.name
		if rider and rider.visible:
			var aim := target_from(rider.global_position)
			line += ": %s %s" % [Compass.distance(aim.m), Compass.point(aim.deg) if aim.m > 1.0 else "here"]
		_panel_text(font, Vector2(MARGIN_PX + 8.0, y + 17.0), line, Compass.COLOR_TARGET)
		y += PANEL_LINE_PX + 4.0
	# The dial, north up as the map is, its needle the way the camera looks.
	var deg := facing_deg()
	var center := Vector2(MARGIN_PX + PANEL_W / 2.0, maxf(y + DIAL_PX + 8.0, MARGIN_PX + 48.0 + DIAL_PX + 8.0))
	Compass.draw_dial(self, font, center, DIAL_PX, deg, COLOR_RIDER)
	if not target.is_empty() and rider and rider.visible:
		var a := deg_to_rad(target_from(rider.global_position).deg)
		var c := center + Vector2(sin(a), -cos(a)) * (DIAL_PX - 4.0)
		var pin := PackedVector2Array([c + Vector2(0.0, -6.0), c + Vector2(6.0, 0.0), c + Vector2(0.0, 6.0), c + Vector2(-6.0, 0.0)])
		draw_colored_polygon(pin, Compass.COLOR_TARGET)
	y = center.y + DIAL_PX + 24.0
	var facing_line := "Facing %s" % Compass.reading(deg) if not is_nan(deg) else "North is up"
	var fw := font.get_string_size(facing_line, HORIZONTAL_ALIGNMENT_LEFT, -1.0, PANEL_FONT_PX).x
	_panel_text(font, Vector2(center.x - fw / 2.0, y), facing_line, Color.WHITE)
	y += 16.0
	_draw_key(font, Vector2(MARGIN_PX + 8.0, y), panel.end.y)


## The key, from `at` down to no lower than `bottom`.
func _draw_key(font: Font, at: Vector2, bottom: float) -> void:
	var rows := []
	if resort:
		for r: Array in RATING_NAMES:
			rows.append(["run", r[0], r[1]])
		rows.append(["lift", "", "Lift, bottom to top"])
	else:
		rows.append(["line", "", "Run"])
		rows.append(["major", "", "Hand-picked run or event"])
		rows.append(["start", "", "Run start"])
	rows.append(["stop", "", "Bus stop"])
	rows.append(["gate", "", "Event gate"])
	rows.append(["you", "", "You, and the way you look"])
	rows.append(["trail", "", "Your trail"])
	var y := at.y
	for row: Array in rows:
		y += PANEL_LINE_PX
		if y > bottom:
			return
		var mid := Vector2(at.x + 14.0, y - 6.0)
		match row[0]:
			"run":
				draw_line(mid - Vector2(12.0, 0.0), mid + Vector2(12.0, 0.0), Color.WHITE, RUN_CASING_PX)
				draw_line(mid - Vector2(12.0, 0.0), mid + Vector2(12.0, 0.0), RATING_COLORS[row[1]], RUN_LINE_PX)
				if row[1] == "double":
					draw_dashed_line(mid - Vector2(12.0, 0.0), mid + Vector2(12.0, 0.0), Color.WHITE, 1.0, 4.0)
			"lift":
				draw_line(mid - Vector2(12.0, 0.0), mid + Vector2(12.0, 0.0), Color.WHITE, LIFT_CASING_PX)
				draw_line(mid - Vector2(12.0, 0.0), mid + Vector2(12.0, 0.0), COLOR_LIFT, LIFT_LINE_PX)
				draw_circle(mid - Vector2(12.0, 0.0), FOOT_PX, COLOR_LIFT)
				draw_colored_polygon(PackedVector2Array([mid + Vector2(12.0, -7.0), mid + Vector2(18.0, 4.0), mid + Vector2(6.0, 4.0)]), COLOR_LIFT)
			"line", "major":
				draw_line(mid - Vector2(12.0, 0.0), mid + Vector2(12.0, 0.0), COLOR_LINE if row[0] == "line" else COLOR_MAJOR, 2.0)
			"start":
				draw_circle(mid, RUN_PX, COLOR_RUN)
			"stop":
				draw_rect(Rect2(mid - Vector2(6.0, 6.0), Vector2(12.0, 12.0)), COLOR_STOP)
			"gate":
				draw_colored_polygon(PackedVector2Array([mid + Vector2(0.0, -8.0), mid + Vector2(8.0, 0.0), mid + Vector2(0.0, 8.0), mid + Vector2(-8.0, 0.0)]), COLOR_GATE)
			"you":
				draw_colored_polygon(rider_polygon(mid, Vector2.UP), COLOR_RIDER)
			"trail":
				for k in 4:
					draw_circle(mid + Vector2(-9.0 + 6.0 * k, 0.0), 1.8, COLOR_RIDER)
		_panel_text(font, Vector2(at.x + 40.0, y), row[2], Color.WHITE)


func _panel_text(font: Font, at: Vector2, text: String, color: Color) -> void:
	var w := PANEL_W - (at.x - MARGIN_PX) - 4.0
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, w, PANEL_FONT_PX, LABEL_OUTLINE_PX, Color.BLACK)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, w, PANEL_FONT_PX, color)


static func _kind_word(f: Dictionary) -> String:
	match f.kind:
		"lift":
			return "lift"
		"run":
			return {"green": "easiest run", "blue": "more difficult run", "black": "most difficult run", "double": "experts-only run"}.get(f.get("rating", ""), "run")
		"gate":
			return "event"
		"stop":
			return "bus stop"
	return ""
