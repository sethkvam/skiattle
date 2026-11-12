extends Node
## The spot book (task Q1, docs/GAME_LOOP.md section 3): the city's street spots as things to find, as
## SSX 3's crystals are. A rideable spot (meta "rideable" true, scripts/spots.gd) is found the first time
## the rider grinds it, rides its wall, or passes it on the snow within FIND_M of its line, on any run or
## event. Found spots go in the career file (Events.Career.found) straight after the physics step, under a key that outlasts a rebuild
## (Spots.key_of), with the time and how; the first find shows a line on the HUD, and the run picker shows the
## count, overall and near each run. Q2 will read it. A find under the autopilot counts, as its best times do.
##
## The book reads the rider and writes nothing to it: a ride with it matches one without it, tick for tick
## (tools/trace_game_mode.gd). It watches the rider ride.gd drives, not a heat's other riders. On a map with no
## Spots node, a ski area, it holds nothing and shows nothing.

## A spot's first find: its record (id, kind, name, lines, depth), and how: "grind", "wall" or "pass".
signal spot_found(spot: Dictionary, how: String)

const Spots = preload("res://scripts/spots.gd")

const FIND_M := 3.0       # m from a spot's line that counts as passing it: the autopilot keeps within 2.4 m of a line (README, Street spots)
const NEAR_RUN_M := 25.0  # m from a run's line (in plan) that puts a spot on that run in the picker
const CELL_M := 8.0       # m, the cell of the grid the rider is looked up in, every tick
const NEAR_CELL_M := 40.0 # m, the cell for the picker's counts: at least NEAR_RUN_M + NEAR_SAMPLE_M
const NEAR_SAMPLE_M := 12.5  # m between the points of a spot's line kept in those cells
const RUN_STEP_M := 5.0   # m along a run between lookups: 25.12 m at worst between two of them
const LINE_S := 4.0       # s the HUD line stays
const REACH_STEP_M := 2.0 # m between the points of a spot's line the reach rule tries: the terrain's grid
const REACH_IN_M := 2.5   # m either side of the line it also tries, inside FIND_M

var spots: Array = []     # the rideable ones: {id, key, kind, name, lines: [PackedVector3Array], depth (m)}
var career                # Events.Career
var _rider: CharacterBody3D
var _by_id := {}          # spot id -> spot
var _cells := {}          # Vector2i (CELL_M) -> [[a, b, spot]]: the segments within FIND_M of the cell
var _near := {}           # course -> [spot], every course the menu lists
var _line: Label          # the HUD's line
var _line_until := 0      # physics frame it shows until
var _menu_line: Label     # "Spots found 12 of 1,319", over the runs
var _reachable := -1      # how many spots the reach rule finds (reachable_count()), once it has looked


## spots_node: the map's Spots node, or null. courses: what the menu lists. hud: the HUD's top column (hud.gd's
## _build_stacks()), whose end the found line goes at. menu: the menu's list, whose first child (the title) the
## count goes under.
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
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # at the column's width
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_line)
	_menu_line = Label.new()
	_menu_line.name = "SpotsFound"
	_menu_line.add_theme_font_size_override("font_size", 20)
	menu.add_child(_menu_line)
	menu.move_child(_menu_line, 1)
	refresh_menu()


func total() -> int:
	return spots.size()


## How many spots of this map's book are found; with hows, only those found one of those ways ("grind", "wall",
## "pass"), as a goal may count them (scripts/goals.gd). A found key the map no longer has (a spot a rebuilt
## street_spots.json drops) isn't counted, and stays in the career file.
func count(hows: Array = []) -> int:
	var n := 0
	for spot: Dictionary in spots:
		if is_found(spot) and (hows.is_empty() or String(career.found[spot.key].get("how", "")) in hows):
			n += 1
	return n


func is_found(spot: Dictionary) -> bool:
	return career.found.has(spot.key)


## How many of the book's spots the reach rule finds (task Q2, the city's goal): a spot is reachable where the free ride
## can set a rider down on the snow close enough to find it. world: Survival.CityWorld, the free ride's own reading of the
## map (free_ride.gd's Places.drop_at()). Looked for once, then kept.
func reachable_count(world) -> int:
	if _reachable < 0:
		_reachable = spots.filter(func(spot: Dictionary) -> bool: return reachable(spot, world)).size()
	return _reachable


## Whether the free ride can put a rider where it finds this spot: at some point of the spot's line, every
## REACH_STEP_M along it, or REACH_IN_M either side of it, the ground has a height, a ray from above meets neither water
## nor a roof there (the test drop_at() puts a start through), and the ground lies inside the height band within() reads.
## So a rail over the Sound's water, or one under a deck or an overhang the rider can't get beneath, isn't reachable.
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


## The spots within NEAR_RUN_M of course c's line.
func near(c) -> Array:
	return _near.get(c, [])


## What a run's button adds: how many of the spots near it are found, or "" with none near it.
func run_text(c) -> String:
	var at := near(c)
	if at.is_empty():
		return ""
	return "   spots %d of %d" % [at.filter(is_found).size(), at.size()]


func refresh_menu() -> void:
	if _menu_line:
		_menu_line.text = "Spots found %s of %s" % [_thousands(count()), _thousands(total())]


## Whether p is within FIND_M of the spot's line, and of its height: the band from its top line down
## through its depth over the ground, so a bridge's deck overhead or a stair set under one doesn't count.
func within(spot: Dictionary, p: Vector3) -> bool:
	for line: PackedVector3Array in spot.lines:
		for i in maxi(line.size() - 1, 1):
			if _within_segment(line[i], line[mini(i + 1, line.size() - 1)], spot.depth, p):
				return true
	return false


func _physics_process(_delta: float) -> void:
	if _line.text != "" and Engine.get_physics_frames() >= _line_until:
		_line.text = ""
	if not _rider.is_physics_processing():  # a count, the free camera, the rifle, the menu
		return
	if _rider.on_snow and not _rider.on_water:
		_look_around(_rider.global_position)


func _look_around(p: Vector3) -> void:
	for seg: Array in _cells.get(_cell(p, CELL_M), []):
		var spot: Dictionary = seg[2]
		if not is_found(spot) and _within_segment(seg[0], seg[1], spot.depth, p):
			_find(spot, "pass")


func _on_grinded(g: Dictionary) -> void:
	var spot = _by_id.get(int(g.spot_id))  # the meta is a float, from the JSON
	if spot != null:  # a flagged spot: rider.gd locks to none today
		_find(spot, "grind")


## Each spot the ride was on, as rider.gd records them: round a corner onto another spot's wall, both. A record a test
## makes by hand may have none (test_ride_mode.gd, test_sound.gd).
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


## The rideable spots under spots_node. A spot cut back from a run keeps only its remnant's lines ("placed",
## the top of the rail or ledge), so passing where it was cut away doesn't find it. A stair set has no
## collider and rides the ground, so its line is the pipeline's. A skatepark has one point for a line and
## carries no "rideable", so it isn't in the book.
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


## For each course, the spots within NEAR_RUN_M of its line: points along each spot in coarse cells, then
## from every RUN_STEP_M along the course the cells around it, measured properly.
func _index_near(courses: Array) -> void:
	var coarse := {}
	for spot: Dictionary in spots:
		for line: PackedVector3Array in spot.lines:
			for i in line.size():
				var b := line[mini(i + 1, line.size() - 1)]
				var n := ceili(line[i].distance_to(b) / NEAR_SAMPLE_M)
				for k in maxi(n, 1):
					var key := _cell(line[i].lerp(b, float(k) / maxi(n, 1)), NEAR_CELL_M)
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


## The distance in plan from p to the spot's line.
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


## 1858 as "1,858".
static func _thousands(n: int) -> String:
	var s := str(n)
	return s if n < 1000 else "%s,%s" % [s.left(s.length() - 3), s.right(3)]
