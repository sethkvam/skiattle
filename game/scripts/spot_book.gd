extends Node
## Tracks discoverable Seattle street spots across runs, events, and free rides.
##
## A rideable spot (marked with metadata `"rideable": true` by `scripts/spots.gd`) is discovered
## the first time the rider grinds it, wall-rides it, or passes within `FIND_M` of its line on snow.
## Discoveries persist immediately in the career save (`Events.Career.found`) under stable keys
## (`Spots.key_of()`) that survive scene rebuilds. The first discovery triggers a HUD banner and
## updates the total and per-run counts shown in the run picker. Autopilot discoveries count just as
## autopilot best times do.
##
## This node only reads rider state and never mutates rider physics, so rides remain identical tick
## for tick with or without the spot book. On maps without a `Spots` node (such as ski resorts), it
## disables physics processing and displays nothing.

## Emitted once when a spot is discovered for the first time.
## `spot` is the spot record (`{id, key, kind, name, lines, depth}`), and `how` is `"grind"`, `"wall"`, or `"pass"`.
signal spot_found(spot: Dictionary, how: String)

const Spots = preload("res://scripts/spots.gd")

## Horizontal and vertical tolerance (m) from a spot's line that counts as discovering it by passing on snow.
const FIND_M := 3.0
## Plan-view distance (m) from a run's line within which a spot is counted under that run in the picker.
const NEAR_RUN_M := 25.0
## Spatial hash cell size (m) used for per-tick rider proximity lookups.
const CELL_M := 8.0
## Coarse spatial hash cell size (m) used when indexing spots near runs, at least `NEAR_RUN_M + NEAR_SAMPLE_M`.
const NEAR_CELL_M := 40.0
## Maximum sampling interval (m) along each spot line when populating coarse run-proximity cells.
const NEAR_SAMPLE_M := 12.5
## Sampling step (m) along each course when querying nearby spots for run-picker counts.
const RUN_STEP_M := 5.0
## Duration (s) the discovery banner remains visible on the HUD.
const LINE_S := 4.0
## Sampling interval (m) along a spot's line when testing whether free-ride drops can reach it.
const REACH_STEP_M := 2.0
## Lateral offset (m) tested on each side of a spot's line for reachability, inside `FIND_M`.
const REACH_IN_M := 2.5

## Rideable street spots loaded from the active map: `[{id, key, kind, name, lines, depth}]`.
var spots: Array = []
## Career save object (`Events.Career`) storing discovered spot keys, timestamps, and discovery methods.
var career
var _rider: CharacterBody3D
var _by_id := {}
var _cells := {}
var _near := {}
var _line: Label
var _line_until := 0
var _menu_line: Label
var _reachable := -1


## Initializes the spot book from `spots_node`, connects rider trick signals, indexes `courses`,
## and creates the HUD discovery label in `hud` and summary label under `menu`.
func setup(spots_node: Node, the_career, rider: CharacterBody3D, courses: Array, hud: Control, menu: Control) -> void:
	career = the_career
	_rider = rider
	if spots_node:
		_read(spots_node)
	if spots.is_empty():
		set_physics_process(false)
		return
	_index_near(courses)
	rider.grinded.connect(_on_grinded)
	rider.wall_rode.connect(_on_wall_rode)
	_line = Label.new()
	_line.name = "SpotFound"
	_line.add_theme_font_size_override("font_size", 26)
	_line.add_theme_color_override("font_outline_color", Color.BLACK)
	_line.add_theme_constant_override("outline_size", 4)
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_line)
	_menu_line = Label.new()
	_menu_line.name = "SpotsFound"
	_menu_line.add_theme_font_size_override("font_size", 20)
	menu.add_child(_menu_line)
	menu.move_child(_menu_line, 1)
	refresh_menu()


## Returns the total number of rideable spots on the active map.
func total() -> int:
	return spots.size()


## Returns the number of spots on this map that have been discovered.
## When `hows` is non-empty, counts only spots discovered via one of those methods (`"grind"`, `"wall"`, `"pass"`).
## Stale career keys absent from the current map are ignored without modifying the save file.
func count(hows: Array = []) -> int:
	var n := 0
	for spot: Dictionary in spots:
		if is_found(spot) and (hows.is_empty() or String(career.found[spot.key].get("how", "")) in hows):
			n += 1
	return n


## Returns true if `spot` is recorded as discovered in `career.found`.
func is_found(spot: Dictionary) -> bool:
	return career.found.has(spot.key)


## Returns the cached count of spots reachable on snow in free-ride mode for progression goals.
## `world` is a `Survival.CityWorld` instance providing ground height and surface classification.
func reachable_count(world) -> int:
	if _reachable < 0:
		_reachable = spots.filter(func(spot: Dictionary) -> bool: return reachable(spot, world)).size()
	return _reachable


## Returns true if free-ride mode can place a rider on snow within discovery range of `spot`.
## Samples every `REACH_STEP_M` along each line and `REACH_IN_M` to either side, requiring valid
## ground elevation within the spot's vertical detection band and neither water nor a roof overhead.
static func reachable(spot: Dictionary, world) -> bool:
	for line: PackedVector3Array in spot.lines:
		for i in maxi(line.size() - 1, 1):
			var a := line[i]
			var b := line[mini(i + 1, line.size() - 1)]
			var along := Vector2(b.x - a.x, b.z - a.z)
			var across := along.normalized().orthogonal() * REACH_IN_M if along.length() > 0.01 else Vector2(REACH_IN_M, 0.0)
			var n := maxi(ceili(along.length() / REACH_STEP_M), 1)
			for k in n + 1:
				var p := a.lerp(b, float(k) / n)
				for off: Vector2 in [Vector2.ZERO, across, -across]:
					var x := p.x + off.x
					var z := p.z + off.y
					var h: float = world.height(x, z)
					if not is_nan(h) and h <= p.y + FIND_M and h >= p.y - spot.depth - FIND_M and world.spot(x, h, z) == 0:
						return true
	return false


## Returns the array of spots within `NEAR_RUN_M` of course `c`.
func near(c) -> Array:
	return _near.get(c, [])


## Returns the run-picker suffix showing discovered spots near course `c`, or `""` if none are nearby.
func run_text(c) -> String:
	var at := near(c)
	if at.is_empty():
		return ""
	return "   spots %d of %d" % [at.filter(is_found).size(), at.size()]


## Updates the run-picker summary label with the current discovered and total spot counts.
func refresh_menu() -> void:
	if _menu_line:
		_menu_line.text = "Spots found %s of %s" % [_thousands(count()), _thousands(total())]


## Returns true if world position `p` is within `FIND_M` horizontally and inside `spot`'s vertical band
## (from `FIND_M` above its top line down to `spot.depth + FIND_M` below it).
func within(spot: Dictionary, p: Vector3) -> bool:
	for line: PackedVector3Array in spot.lines:
		for i in maxi(line.size() - 1, 1):
			if _within_segment(line[i], line[mini(i + 1, line.size() - 1)], spot.depth, p):
				return true
	return false


func _physics_process(_delta: float) -> void:
	if _line.text != "" and Engine.get_physics_frames() >= _line_until:
		_line.text = ""
	if not _rider.is_physics_processing() or not _rider.on_snow or _rider.on_water:
		return
	var p := _rider.global_position
	for seg: Array in _cells.get(_cell(p, CELL_M), []):
		var spot: Dictionary = seg[2]
		if not is_found(spot) and _within_segment(seg[0], seg[1], spot.depth, p):
			_find(spot, "pass")


func _on_grinded(g: Dictionary) -> void:
	var spot = _by_id.get(int(g.spot_id))
	if spot != null:
		_find(spot, "grind")


## Records discovery for every wall spot touched during a wall ride (synthetic test events may omit `spot_ids`).
func _on_wall_rode(w: Dictionary) -> void:
	for id: int in w.get("spot_ids", []):
		var spot = _by_id.get(id)
		if spot != null:
			_find(spot, "wall")


func _find(spot: Dictionary, how: String) -> void:
	if is_found(spot):
		return
	career.found[spot.key] = {"t": int(Time.get_unix_time_from_system()), "how": how}
	career.save()
	_line.text = "Spot found: %s%s   %s of %s" % [spot.kind, ", %s" % spot.name if spot.name != "" else "",
			_thousands(count()), _thousands(total())]
	_line_until = Engine.get_physics_frames() + int(LINE_S * Engine.physics_ticks_per_second)
	refresh_menu()
	spot_found.emit(spot, how)


## Loads rideable spots from `spots_node` and populates the spatial hash of discovery segments.
## Uses `"placed"` remnant lines when a spot was trimmed around a run, falling back to `"line"` for marker-only stairs.
func _read(spots_node: Node) -> void:
	for n: Node in spots_node.get_children():
		if not n.get_meta("rideable", false):
			continue
		var spot := {"id": int(n.get_meta("spot_id")), "key": Spots.key_of(n), "kind": String(n.get_meta("kind")),
				"name": String(n.get_meta("spot_name", "")), "lines": n.get_meta("placed", [n.get_meta("line")]),
				"depth": float(n.get_meta("height_over_ground_m", 0.0))}
		spots.append(spot)
		_by_id[spot.id] = spot
		for line: PackedVector3Array in spot.lines:
			for i in maxi(line.size() - 1, 1):
				_add_segment(line[i], line[mini(i + 1, line.size() - 1)], spot)


func _add_segment(a: Vector3, b: Vector3, spot: Dictionary) -> void:
	var lo := Vector2(minf(a.x, b.x), minf(a.z, b.z)) - Vector2.ONE * FIND_M
	var hi := Vector2(maxf(a.x, b.x), maxf(a.z, b.z)) + Vector2.ONE * FIND_M
	for cx in range(floori(lo.x / CELL_M), floori(hi.x / CELL_M) + 1):
		for cz in range(floori(lo.y / CELL_M), floori(hi.y / CELL_M) + 1):
			var key := Vector2i(cx, cz)
			if not _cells.has(key):
				_cells[key] = []
			_cells[key].append([a, b, spot])


## Indexes spots within `NEAR_RUN_M` of each course using a coarse grid of sampled spot points.
func _index_near(courses: Array) -> void:
	var coarse := {}
	for spot: Dictionary in spots:
		for line: PackedVector3Array in spot.lines:
			for i in line.size():
				var b := line[mini(i + 1, line.size() - 1)]
				var n := maxi(ceili(line[i].distance_to(b) / NEAR_SAMPLE_M), 1)
				for k in n:
					var key := _cell(line[i].lerp(b, float(k) / n), NEAR_CELL_M)
					if not coarse.has(key):
						coarse[key] = {}
					coarse[key][spot.id] = spot
	for c in courses:
		var at := {}
		var t := 0.0
		while true:
			var p: Vector3 = c.point_at(minf(t, c.length))
			var home := _cell(p, NEAR_CELL_M)
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					for spot: Dictionary in coarse.get(home + Vector2i(dx, dz), {}).values():
						if not at.has(spot.id) and _plan_m(spot, p) <= NEAR_RUN_M:
							at[spot.id] = spot
			if t >= c.length:
				break
			t += RUN_STEP_M
		_near[c] = at.values()


static func _cell(p: Vector3, size: float) -> Vector2i:
	return Vector2i(floori(p.x / size), floori(p.z / size))


## Returns the horizontal plan-view distance (m) from `p` to the nearest segment of `spot`.
static func _plan_m(spot: Dictionary, p: Vector3) -> float:
	var q := Vector2(p.x, p.z)
	var best := INF
	for line: PackedVector3Array in spot.lines:
		for i in maxi(line.size() - 1, 1):
			var a := line[i]
			var b := line[mini(i + 1, line.size() - 1)]
			best = minf(best, q.distance_to(Geometry2D.get_closest_point_to_segment(q, Vector2(a.x, a.z), Vector2(b.x, b.z))))
	return best


static func _within_segment(a: Vector3, b: Vector3, depth: float, p: Vector3) -> bool:
	var q := Vector2(p.x, p.z)
	var ap := Vector2(a.x, a.z)
	var bp := Vector2(b.x, b.z)
	var at := Geometry2D.get_closest_point_to_segment(q, ap, bp)
	if q.distance_to(at) > FIND_M:
		return false
	var ab := bp - ap
	var y := lerpf(a.y, b.y, 0.0 if ab.length_squared() < 1e-9 else clampf((at - ap).dot(ab) / ab.length_squared(), 0.0, 1.0))
	return p.y <= y + FIND_M and p.y >= y - depth - FIND_M


## Formats a non-negative integer with a thousands comma (for example `1858` as `"1,858"`).
static func _thousands(n: int) -> String:
	var s := str(n)
	return s if n < 1000 else "%s,%s" % [s.left(s.length() - 3), s.right(3)]
