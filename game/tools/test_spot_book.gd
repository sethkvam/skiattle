# The spot book (scripts/spot_book.gd) in the game mode, headless:
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_spot_book.gd
# 1. Who counts: the book holds the rideable spots and no others, counted from the scene's own metadata. The rule,
#    on made spots: the 3 m reach beside a line and past its end, and the height band over and under it.
# 2. A grind: a rideable rail is found by the grind, inside the rider's tick, with the HUD's line, and in the career
#    file once that physics step has returned (task L3); the same rail ground again counts once. The Blaine Street Stairs' rail is flagged, so the rider can't lock to it.
# 3. A wall ride, met from the air so the snow doesn't find it first. And one round a corner from one spot's wall onto
#    another's, made 1,500 m up: both are found, from the ride's own record, as a grind's are (task I8).
# 4. A spot cut back from a run keeps only its remnant's lines, and riding that remnant finds it.
# 5. Passing: the autopilot rides the Admiral Way cross's qualification (no spot within 3 m of its line today),
#    two timed runs with spots beside them, a line laid over a stair set and lines beside a ledge, a wall and a rail,
#    since the runs are cut clear of what they pass. Every tick on the snow is kept; what
#    the book found must match a scan of all its spots against that trace, without its grid, and a physics cast
#    against the spots' layer round every tick must agree for the spots that have colliders. A ray would miss a
#    5 cm bar, so the cast is a cylinder.
# 6. A restart: the found set is in the file, and the map loaded again reads it back; the picker's counts show it
#    and match a scan of each run's line.
# 7. A rebuild's new ids: renumbered, the map keeps its finds, each spot under a key only it has; the file says how
#    each was found.
# Rides on skis. The files it writes are in a scratch folder (tools/scratch.gd), never the player's. Exits 1 if a
# check fails.
extends SceneTree

const Events = preload("res://scripts/events.gd")
const Course = preload("res://scripts/course.gd")
const Rider = preload("res://scripts/rider.gd")
const Spots = preload("res://scripts/spots.gd")
const SpotBook = preload("res://scripts/spot_book.gd")
const Scratch = preload("res://tools/scratch.gd")

const RUNS := ["Admiral to Alki Beach", "Queen Anne to the Needle"]
const DROP_V := 8.0     # m/s, on to a rail along it, as test_grinds.gd
const OVER_M := 0.02    # m over the line it is dropped from: within GRIND_TOUCH
const MU_PAID := 0.2    # a rail dropping at least this per metre pays its steel friction (test_grinds.gd)
const RAILS_TRIED := 8  # rails tried in turn: something beside the rail stops a few (test_grinds.gd's SLID_MIN)
const WALLS_TRIED := 12 # walls tried in turn: the ground or a building stops some run-ins (test_wall_rides.gd)
const WALL_V := 12.0    # m/s at the wall, 25° off it, as test_wall_rides.gd
const WALL_DEG := 25.0
const WALL_OVER_M := 1.5  # m over the ground the rider meets the wall from
const CORNER_DEG := 20.0  # the second made wall turns in this far from the first: 3.8 m/s into it at 11, under WALL_CRASH_V
const CORNER_RUN_M := 4.0 # m along the first made wall from where the rider meets it to the corner
const CORNER_ID := 900000 # the made walls' spot ids, past any the map's list gives
const WALL_M := 8.0       # m, each made wall's length
const BAR_W_M := 0.2    # m, the widest spot's half width (spots.gd LEDGE_W): the cast's inner cylinder stops this short
const CAST_HALF_H := 4.0  # m, the outer cylinder: past the book's 3 m under a rail's bar, which only its posts reach
const STAIR_MIN_M := 25.0
const STAIR_MAX_DEG := 28.0  # a stair set the autopilot rides down without crashing out
const SHORT_LINE_S := 20.0  # s on a line of the test's own: nothing says it can be ridden to its end
const BESIDE_M := 2.0
const BESIDE_MAX_DEG := 12.0
const MIN_CONFIRMED := 2  # spots with colliders the physics must confirm, so its check has something to bite on
const NEAR_SLACK_M := 0.2  # m, the book walks a run every 5 m, so it can miss a spot by 0.13 m at 25 m out

var _finds: Array = []  # [[spot, how]], the book's signal since the last clear
var _at_find: Array = []  # each find as it happened: inside a physics step? in the file yet? (task L3)
var _scene: Node3D
var _ride: Node
var _book: Node
var _cam: Camera3D
var _nodes := {}        # spot id -> its node
var _confirmed := 0     # spots with colliders the book found and the physics hit


class Balancer:
	func drive(r, _delta: float) -> void:
		r.steer = r.balance_steer() if r.grinding else 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	Scratch.saves()
	await _load()
	print("scene loaded in %.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0))
	var ok := true
	for part: Callable in [_who_counts, _the_rule, _grinds, _wall_ride, _wall_corner, _cut_back, _passing, _restart, _renumbered]:
		var t1 := Time.get_ticks_msec()
		ok = await part.call() and ok
		print("  %s in %.1fs" % [part.get_method(), (Time.get_ticks_msec() - t1) / 1000.0])
	print("spot book: %s in %.1fs" % ["PASS" if ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if ok else 1)


func _load() -> void:
	_scene = load("res://seattle.tscn").instantiate()
	get_root().add_child(_scene)
	for i in 5:
		await physics_frame
	_ride = _scene.get_node("Ride")
	_ride._use_profile("ski")  # whatever the rider file holds, without writing it
	_book = _ride.spot_book
	_book.spot_found.connect(func(spot: Dictionary, how: String) -> void:
		_finds.append([spot, how])
		_at_find.append({"key": spot.key, "in_step": Engine.is_in_physics_frame(), "on_disk": _on_disk().has(spot.key)}))
	_cam = Camera3D.new()
	_scene.add_child(_cam)
	_nodes = {}
	for n: Node in _scene.get_node("Spots").get_children():
		_nodes[int(n.get_meta("spot_id"))] = n


func _who_counts() -> bool:
	print("who counts")
	var by_kind := {}
	var rideable := 0
	var nodes: Array = _scene.get_node("Spots").get_children()
	for n: Node in nodes:
		var k: String = n.get_meta("kind")
		var e: Array = by_kind.get(k, [0, 0])
		e[0] += 1
		if n.get_meta("rideable", false):
			e[1] += 1
			rideable += 1
		by_kind[k] = e
	print("  placed, rideable by kind: %s" % str(by_kind))
	var ok := _check("the book holds the %d rideable spots of %d placed" % [rideable, nodes.size()],
			_book.total() == rideable and rideable > 0 and rideable < nodes.size())
	var keys := {}
	for spot: Dictionary in _book.spots:
		keys[spot.key] = true
	ok = _check("each spot in the book has a key of its own (%d)" % keys.size(), keys.size() == _book.total()) and ok
	var line: Label = _ride.picker.find_child("SpotsFound", true, false)
	return _check("picker: %s" % line.text, line.text == "Spots found 0 of %s" % SpotBook._thousands(rideable)) and ok


## The rule on a made spot: a bar 10 m long at y 10, 2 m over its ground, and one sloping from y 10 to y 20.
func _the_rule() -> bool:
	print("the rule")
	var bar := {"lines": [PackedVector3Array([Vector3(0, 10, 0), Vector3(10, 10, 0)])], "depth": 2.0}
	var ramp := {"lines": [PackedVector3Array([Vector3(0, 10, 0), Vector3(10, 20, 0)])], "depth": 0.0}
	var cases := [
		[bar, Vector3(5, 10, 2.9), true, "2.9 m beside it"], [bar, Vector3(5, 10, 3.1), false, "3.1 m beside it"],
		[bar, Vector3(12.9, 10, 0), true, "2.9 m past its end"], [bar, Vector3(13.1, 10, 0), false, "3.1 m past its end"],
		[bar, Vector3(5, 12.9, 0), true, "2.9 m over its top"], [bar, Vector3(5, 13.1, 0), false, "3.1 m over its top"],
		[bar, Vector3(5, 5.1, 0), true, "2.9 m under its foot"], [bar, Vector3(5, 4.9, 0), false, "3.1 m under its foot"],
		[ramp, Vector3(5, 15, 0), true, "on a slope, halfway up"], [ramp, Vector3(5, 10, 0), false, "under a slope's middle, level with its low end"],
	]
	var ok := true
	for c: Array in cases:
		ok = _check("%s: %s" % [c[3], "in" if c[2] else "out"], _book.within(c[0], c[1]) == c[2]) and ok
	return ok


func _grinds() -> bool:
	print("grinds")
	var rails := []
	for n: Node in get_nodes_in_group("rail"):
		if n.get_meta("rideable", false):
			var l := _longest(n)
			if l[0].y < l[l.size() - 1].y:
				l.reverse()
			if _candidate(l):
				rails.append({"node": n, "line": l, "m": _length(l), "key": Spots.key_of(n)})
	# Longest first, and two of one length by Spots.key_of, which a rebuild keeps (test_grinds.gd's sort).
	rails.sort_custom(func(a, b): return a.m > b.m or (a.m == b.m and a.key < b.key))
	var ok := _check("%d rideable rails to grind" % rails.size(), rails.size() >= RAILS_TRIED)
	var rail: Dictionary = {}
	for r: Dictionary in rails.slice(0, RAILS_TRIED):
		_finds.clear()
		var g := await _drop(r.line, r.m / 3.0 + 30.0)
		if not g.is_empty() and _finds.size() > 0 and _finds[0][1] == "grind" and _finds[0][0].id == r.node.get_meta("spot_id"):
			rail = r
			print("  rail %d %s, %.0f m: slid %.1f m, %s" % [int(r.node.get_meta("spot_id")), r.node.get_meta("spot_name"), r.m, g.length_m, g.end])
			break
	ok = _check("a rail is found by its grind, and first", not rail.is_empty()) and ok
	if rail.is_empty():
		return false
	var id: int = rail.node.get_meta("spot_id")
	var text: String = _ride.hud.find_child("SpotFound", true, false).text
	var named: String = rail.node.get_meta("spot_name")
	ok = _check("HUD: %s" % text, text.begins_with("Spot found: rail") and (named == "" or text.contains(named))
			and text.ends_with("%d of %s" % [_book.count(), SpotBook._thousands(_book.total())])) and ok
	var key := Spots.key_of(rail.node)
	var at_grind: Array = _at_find.filter(func(a: Dictionary) -> bool: return a.key == key)
	ok = _check("found inside the rider's physics step, and not written until it has returned (%s)" % [at_grind], at_grind.size() == 1 and at_grind[0].in_step and not at_grind[0].on_disk) and ok
	await physics_frame
	ok = _check("in the career file by the next step, as a grind (%s)" % key, _on_disk().get(key, {}).get("how", "") == "grind") and ok
	# Down the same rail again, with what the first ride found on the snow at its foot already in the book.
	var when = _book.career.found[key]
	var n_before: int = _book.count()
	_finds.clear()
	var again := await _drop(rail.line, rail.m / 3.0 + 30.0)
	ok = _check("ground again (%s m): no second find, the count stays %d" % [again.get("length_m", "not ended"), n_before],
			again.has("length_m") and not _finds.any(func(f: Array) -> bool: return f[0].id == id)
			and _book.count() == n_before and _book.career.found[key] == when) and ok
	# The Blaine Street Stairs' rail, which the task named. Its OSM name is "East Blaine Street", so it is found as
	# probe_spots.gd finds it, by the pipeline's known-spot check.
	var blaine_id := -1
	for k: Dictionary in Spots.load_data().known_spots:
		if k.spot == "Blaine Street Stairs":
			blaine_id = int(k.biggest.id)
	var blaine: Node = _nodes.get(blaine_id)
	ok = _check("the Blaine Street Stairs' rail is in the scene (id %d)" % blaine_id, blaine != null and blaine.is_in_group("rail")) and ok
	if blaine and blaine.get_meta("rideable", false):
		print("  it is rideable on this data, so the grinds above cover it")
	elif blaine:
		var l := _longest(blaine)
		if l[0].y < l[l.size() - 1].y:
			l.reverse()
		var g := await _drop(l, 2.0)
		ok = _check("flagged at %.0f°: no grind, not in the book, not found" % blaine.get_meta("engine_deg"),
				g.is_empty() and _ride.rider.grinds.is_empty() and not _book._by_id.has(blaine_id)
				and not _book.career.found.has(Spots.key_of(blaine))) and ok
	_stop()
	return ok


## A rideable free-standing wall not found yet, met from the air: the rider never touches the snow first.
func _wall_ride() -> bool:
	print("a wall ride")
	var rider: CharacterBody3D = _ride.rider
	var terrain: Node = _ride.terrain
	var tried := 0
	var named := ""
	for n: Node in get_nodes_in_group("ledge"):
		if tried >= WALLS_TRIED:
			break
		var id: int = n.get_meta("spot_id")
		if n.get_meta("kind", "") != "wall" or n.get_meta("height_over_ground_m", 0.0) < 3.0 \
				or not n.get_meta("rideable", false) or _book.career.found.has(Spots.key_of(n)):
			continue
		var line: PackedVector3Array = n.get_meta("line")
		if line.size() < 2:
			continue
		var mid := line.size() / 2
		var along := Vector3(line[mid].x - line[mid - 1].x, 0.0, line[mid].z - line[mid - 1].z)
		if along.length() < 0.5:
			continue
		var side := along.normalized().cross(Vector3.UP)
		var site := {}
		_cam.current = true
		terrain.set_camera(_cam)
		for sgn in [1.0, -1.0]:
			var p: Vector3 = line[mid] + side * sgn * 4.0
			var from := Vector3(p.x, terrain.data.get_height(Vector3(p.x, 0.0, p.z)) + WALL_OVER_M, p.z)
			var q := PhysicsRayQueryParameters3D.create(from, from - side * sgn * 5.0, Spots.SPOT_LAYER)
			var hit := rider.get_world_3d().direct_space_state.intersect_ray(q)
			if not hit.is_empty() and hit.collider == n and absf(hit.normal.y) < Rider.WALL_RIDE_NY:
				site = {"at": hit.position, "n": Vector3(hit.normal.x, 0.0, hit.normal.z).normalized()}
				break
		if site.is_empty():
			continue
		tried += 1
		_finds.clear()
		var a := deg_to_rad(WALL_DEG)
		var way: Vector3 = site.n.cross(Vector3.UP)
		var dir: Vector3 = way * cos(a) - site.n * sin(a)
		var off := Rider.RADIUS + 0.4
		var start: Vector3 = site.at + site.n * off - way * (off / tan(a))
		await _hover(start)
		rider.driver = null
		rider.place(start, dir)
		rider.velocity = dir * WALL_V
		rider.wall_ride = true
		for i in 150:
			await physics_frame
			_cam.global_position = rider.global_position + Vector3.UP * 5.0
			if not rider.wall_rides.is_empty():
				break
		rider.wall_ride = false
		if not rider.wall_rides.is_empty() and _finds.size() > 0 and _finds[0][0].id == id and _finds[0][1] == "wall":
			print("  wall %d, %.1f m high: %.1f m along it, %.2f m up, its collider reads %s" % [id, n.get_meta("height_over_ground_m"),
					rider.wall_rides[0].distance_m, rider.wall_rides[0].height_m, rider.wall_rides[0].collider])
			named = Spots.key_of(n)
			break
	_stop()
	return _check("a wall is found by riding it (%d tried), and the file says so" % tried, named != "" and _on_disk().get(named, {}).get("how", "") == "wall")


## Two walls of two spots of the book's own making, 1,500 m over the map, out of the snow's reach: the second turns 20°
## in from the end of the first, so a ride along the first runs into the corner and on along the second. Both are found
## as walls: the book reads the ride's spot_ids. Before I8 the book cast
## one ray at the wall as the ride began, and found only the first. The rider lets go of the key on the second wall, which
## ends the ride there. Each made spot leaves the book and the file after.
func _wall_corner() -> bool:
	print("a wall ride round a corner")
	var rider: CharacterBody3D = _ride.rider
	var corner := Vector3(0.0, 1500.0, 0.0)
	var turn := deg_to_rad(CORNER_DEG)
	var ids := [CORNER_ID, CORNER_ID + 1]
	var made := []
	# The first face is z = 0 from x = -WALL_M to 0, facing -z; the second goes on from the corner turned in towards -z.
	var faces := [[corner + Vector3(-WALL_M, 0.0, 0.0), corner], [corner, corner + Vector3(cos(turn), 0.0, -sin(turn)) * WALL_M]]
	for k in 2:
		var fa: Vector3 = faces[k][0]
		var fb: Vector3 = faces[k][1]
		var along := (fb - fa).normalized()
		var body := StaticBody3D.new()
		body.collision_layer = 1 | Spots.SPOT_LAYER
		body.set_meta("spot_id", float(ids[k]))  # a float, as the JSON gives it
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(WALL_M, 20.0, 0.6)
		cs.shape = box
		body.add_child(cs)
		_scene.add_child(body)
		var back := along.cross(Vector3.UP)  # into the wall, away from the face the rider meets
		body.global_transform = Transform3D(Basis(along, Vector3.UP, back), (fa + fb) / 2.0 + back * 0.3)
		var spot := {"id": ids[k], "key": "wall:corner-test-%d" % k, "kind": "wall", "name": "", "depth": 20.0,
				"lines": [PackedVector3Array([fa + Vector3.UP * 10.0, fb + Vector3.UP * 10.0])]}
		_book.spots.append(spot)
		_book._by_id[spot.id] = spot
		made.append([body, spot])
	_finds.clear()
	var n := Vector3.FORWARD  # the first face's normal, -z
	var way := Vector3.RIGHT
	var a := deg_to_rad(WALL_DEG)
	var dir: Vector3 = way * cos(a) - n * sin(a)
	var off := Rider.RADIUS + 0.4
	var start: Vector3 = corner + Vector3(-CORNER_RUN_M, 0.0, 0.0) + n * off - way * (off / tan(a))
	await _hover(start)
	rider.driver = null
	rider.place(start, dir)
	rider.velocity = dir * WALL_V
	rider.wall_ride = true
	# Let go CORNER_RUN_M along the second wall, short of its end: past an end the ride follows the box round.
	var let_go: Vector3 = corner + (faces[1][1] - corner).normalized() * CORNER_RUN_M
	for i in 120:
		await physics_frame
		_cam.global_position = rider.global_position + Vector3.UP * 5.0
		if (rider.global_position - let_go).dot(faces[1][1] - corner) > 0.0:
			rider.wall_ride = false
		if not rider.wall_rides.is_empty():
			break
	rider.wall_ride = false
	var ride: Dictionary = rider.wall_rides[0] if not rider.wall_rides.is_empty() else {}
	var found: Array = _finds.filter(func(f: Array) -> bool: return f[1] == "wall").map(func(f: Array) -> int: return f[0].id)
	_stop()
	for m: Array in made:
		m[0].queue_free()
		_book.spots.erase(m[1])
		_book._by_id.erase(m[1].id)
		_book.career.found.erase(m[1].key)
	_book.career.save()
	_book.refresh_menu()
	return _check("round a %.0f° corner: %.1f m along the two walls (%s), spots %s on its record, the book found %s" % [CORNER_DEG,
			ride.get("distance_m", 0.0), ride.get("why", "no ride"), ride.get("spot_ids", "none"), found],
			found == ids and ride.get("spot_ids", []) == ids)


## A rideable spot a run cut back keeps only its remnant's lines, and riding that remnant finds it. On today's
## data that is one rail, which lost 1 m: where it was cut is still within 3 m of the rest, so no ride can tell
## the difference, and the 15 m cut away from another rail is on a flagged one, out of the book.
func _cut_back() -> bool:
	print("a spot cut back from a run")
	var cut: Array = _book.spots.filter(func(s: Dictionary) -> bool: return _node_of(s.id).get_meta("cut_m", 0.0) > 0.0)
	print("  %s" % str(cut.map(func(s: Dictionary) -> String: return "%s %d, %.1f m cut" % [s.kind, s.id, _node_of(s.id).get_meta("cut_m")])))
	var ok := true
	for s: Dictionary in cut:
		var n := _node_of(s.id)
		ok = _check("%s %d keeps its remnant's lines" % [s.kind, s.id], s.lines == n.get_meta("placed")) and ok
		if n.is_in_group("rail") and not _book.is_found(s):
			var l := _longest(n)
			if l[0].y < l[l.size() - 1].y:
				l.reverse()
			_finds.clear()
			await _drop(l, _length(l) / 3.0 + 30.0)
			_stop()
			ok = _check("riding its remnant finds it (%s)" % str(_finds.map(func(f: Array) -> String: return "%d by %s" % [f[0].id, f[1]])),
					_book.is_found(s)) and ok
	return ok


func _passing() -> bool:
	print("passing")
	var ok := true
	_ride.autopilot_on = true
	var e: Dictionary = {}
	for x in _ride.events_data.events:
		if x.id == "admiral_cross":
			e = x
	_ride.start_event(e)
	var on_line := PackedVector3Array()
	for t in range(0, int(_ride.course.length) + 1):
		on_line.append(_ride.course.snow_at(float(t)))
	print("  %d rideable spots within 3 m of the cross's line" % _scan(on_line).size())
	ok = await _ride_and_compare("Admiral Way cross, qualification") and ok
	_ride.show_menu()
	await physics_frame
	var passed := 0
	for run_name: String in RUNS:
		_ride.start_run(_ride.course_named(run_name))
		ok = await _ride_and_compare(run_name) and ok
		passed += _finds.size()
		_ride.show_menu()
		await physics_frame
	# A line over a stair set, which has no collider: so that this part always finds something by passing.
	var stairs: Dictionary = {}
	for s: Dictionary in _book.spots:
		if s.kind == "stairs" and not _book.is_found(s) and _length(s.lines[0]) >= STAIR_MIN_M \
				and _node_of(s.id).get_meta("steepest_deg", 90.0) <= STAIR_MAX_DEG \
				and (stairs.is_empty() or _length(s.lines[0]) > _length(stairs.lines[0])):
			stairs = s
	ok = _check("a stair set to ride", not stairs.is_empty()) and ok
	if stairs.is_empty():
		return false
	var line: PackedVector3Array = stairs.lines[0].duplicate()
	if line[0].y < line[line.size() - 1].y:
		line.reverse()
	var c = Course.new()
	c.name = "test stairs %d" % stairs.id
	for p in line:
		c.points.append(p + Vector3.UP * Course.LINE_OVER_M)
	c._measure()
	_ride.start_run(c)
	ok = await _ride_and_compare("over stair set %d %s, %.0f m" % [stairs.id, stairs.name, c.length], SHORT_LINE_S) and ok
	ok = _check("the stair set is found by passing", _finds.any(func(f: Array) -> bool: return f[0].id == stairs.id and f[1] == "pass")) and ok
	_ride.show_menu()
	await physics_frame
	passed += _finds.size()
	# Lines beside spots with colliders, so the physics has something to agree with.
	for kind: String in ["ledge", "wall", "rail"]:
		var by := _line_beside(kind)
		if by.is_empty():
			print("  no %s here to ride beside" % kind)
			continue
		_ride.start_run(by.course)
		ok = await _ride_and_compare("%.0f m beside %s %d" % [BESIDE_M, kind, by.spot.id], SHORT_LINE_S) and ok
		ok = _check("the %s is found by passing" % kind, _finds.any(func(f: Array) -> bool: return f[0].id == by.spot.id and f[1] == "pass")) and ok
		_ride.show_menu()
		await physics_frame
		passed += _finds.size()
	ok = _check("the physics confirmed %d spots with colliders" % _confirmed, _confirmed >= MIN_CONFIRMED) and ok
	return _check("%d spots found by passing" % passed, passed > 0) and ok


## A course BESIDE_M off a long, near-level spot of that kind not found yet, on a side whose ground is at its foot.
func _line_beside(kind: String) -> Dictionary:
	var terrain: Node = _ride.terrain
	for s: Dictionary in _book.spots:
		if s.kind != kind or _book.is_found(s) or _node_of(s.id).get_meta("steepest_deg", 90.0) > BESIDE_MAX_DEG:
			continue
		var line: PackedVector3Array = s.lines[0]
		if _length(line) < STAIR_MIN_M:
			continue
		for sgn in [1.0, -1.0]:
			var c = Course.new()
			c.name = "test beside %d" % s.id
			var level := true
			for i in line.size():
				var a := line[maxi(i - 1, 0)]
				var b := line[mini(i + 1, line.size() - 1)]
				var side := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized().cross(Vector3.UP)
				var q: Vector3 = line[i] + side * sgn * BESIDE_M
				var h: float = terrain.data.get_height(Vector3(q.x, 0.0, q.z))
				level = level and not is_nan(h) and absf(h - (line[i].y - s.depth)) < 1.0
				c.points.append(Vector3(q.x, h + 1.0, q.z))
			if level:
				c._measure()
				return {"spot": s, "course": c}
	return {}


## Rides to the finish under the autopilot, or for short_s s on a line of the test's own, keeping every tick on
## the snow, then holds the finds against a scan of the book's spots over the trace, and against the physics.
func _ride_and_compare(what: String, short_s := 0.0) -> bool:
	while _ride.state == _ride.State.COUNT:
		await physics_frame
	if not _ride.autopilot:
		_ride.toggle_autopilot()
	_finds.clear()
	var before: Dictionary = _book.career.found.duplicate()
	var rider: CharacterBody3D = _ride.rider
	var trace := PackedVector3Array()
	var limit := int((short_s if short_s > 0.0 else _ride.course.time_limit()) * Engine.physics_ticks_per_second)
	var tick := 0
	while _ride.state == _ride.State.RIDE and tick < limit:
		# This runs before the tick's nodes (physics_frame comes first), so it sees what the book is about to.
		if rider.on_snow and not rider.on_water:
			trace.append(rider.global_position)
		await physics_frame
		tick += 1
	var done: bool = _ride.state == _ride.State.DONE or short_s > 0.0
	var ok := _check("%s: rode %.0f of %.0f m, %d ticks on the snow" % [what, _ride.s, _ride.course.length, trace.size()], done and trace.size() > 0)
	var scan := _scan(trace)
	var by_pass := {}
	for f: Array in _finds:
		if f[1] == "pass":
			by_pass[f[0].id] = f[0]
	var want := {}
	for id: int in scan:
		if not before.has(Spots.key_of(_node_of(id))):
			want[id] = true
	ok = _check("  found by passing %s; a scan of the trace finds %s" % [str(by_pass.keys()), str(want.keys())],
			_same(by_pass.keys(), want.keys())) and ok
	var cast := _cast(trace)
	var with_collider: Array = scan.keys().filter(func(id: int) -> bool: return _node_of(id) is StaticBody3D)
	var unseen: Array = with_collider.filter(func(id: int) -> bool: return not cast.outer.has(id))
	_confirmed += with_collider.size() - unseen.size()
	# A bank's slab is wider than the reach of its line, which runs down its middle.
	var unfound: Array = cast.inner.keys().filter(func(id: int) -> bool:
		return not scan.has(id) and not cast.under.has(id) and not _node_of(id).is_in_group("bank"))
	return _check("  physics: %d of %d with colliders hit; %d hit but missed by the book" % [with_collider.size() - unseen.size(),
			with_collider.size(), unfound.size()], unseen.is_empty() and unfound.is_empty()) and ok


## The book's spots within reach of any point of the trace: every spot against the trace's own cells.
func _scan(trace: PackedVector3Array) -> Dictionary:
	var cells := {}
	for p in trace:
		var key := Vector2i(floori(p.x / 16.0), floori(p.z / 16.0))
		if not cells.has(key):
			cells[key] = PackedVector3Array()
		cells[key].append(p)
	var out := {}
	for s: Dictionary in _book.spots:
		var keys := {}
		for line: PackedVector3Array in s.lines:
			for i in line.size():
				var b := line[mini(i + 1, line.size() - 1)]
				var lo := Vector2(minf(line[i].x, b.x), minf(line[i].z, b.z)) - Vector2.ONE * SpotBook.FIND_M
				var hi := Vector2(maxf(line[i].x, b.x), maxf(line[i].z, b.z)) + Vector2.ONE * SpotBook.FIND_M
				for cx in range(floori(lo.x / 16.0), floori(hi.x / 16.0) + 1):
					for cz in range(floori(lo.y / 16.0), floori(hi.y / 16.0) + 1):
						keys[Vector2i(cx, cz)] = true
		for key: Vector2i in keys:
			for p: Vector3 in cells.get(key, PackedVector3Array()):
				if _book.within(s, p):
					out[s.id] = true
					break
			if out.has(s.id):
				break
	return out


## Physics round every point of the trace, on the spots' layer: outer holds every rideable collider the book's
## rule can reach, inner only colliders within it in plan, under those the book leaves out by height: a retaining
## wall's box reaches its foot, and its line is on top.
func _cast(trace: PackedVector3Array) -> Dictionary:
	var outer := {}
	var inner := {}
	var under := {}
	var big := CylinderShape3D.new()
	big.radius = SpotBook.FIND_M + 0.05
	big.height = 2.0 * CAST_HALF_H
	var small := CylinderShape3D.new()
	small.radius = SpotBook.FIND_M - BAR_W_M - 0.05
	small.height = 2.0 * (SpotBook.FIND_M - 0.1)
	var space: PhysicsDirectSpaceState3D = _ride.rider.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	q.collision_mask = Spots.SPOT_LAYER
	for p in trace:
		q.transform = Transform3D(Basis.IDENTITY, p)
		q.shape = big
		for hit in space.intersect_shape(q, 32):
			outer[int(hit.collider.get_meta("spot_id"))] = true
		q.shape = small
		for hit in space.intersect_shape(q, 32):
			var c: Node = hit.collider
			var id: int = c.get_meta("spot_id")
			if not c.get_meta("rideable", false):
				continue
			inner[id] = true
			var s: Dictionary = _book._by_id[id]
			if not _book.within(s, p):
				var deep := s.duplicate()
				deep.depth = 1000.0
				if _book.within(deep, p):
					under[id] = true
	return {"outer": outer, "inner": inner, "under": under}


func _restart() -> bool:
	print("a restart")
	_book.career.flush()
	var n: int = _book.count()
	var kept: Dictionary = _on_disk()
	var ok := _check("%d found, %d in the file, each with its time and how" % [n, kept.size()], n > 0 and kept.size() == n
			and kept.values().all(func(f) -> bool: return float(f.t) > 1.0e9 and f.how in ["grind", "wall", "pass"]))
	_finds.clear()
	var ids: Array = _book.career.found.keys()
	_scene.queue_free()
	await process_frame
	await process_frame
	await _load()
	ok = _check("read back: %d found" % _book.count(), _book.count() == n and _same(_book.career.found.keys(), ids)) and ok
	var line: Label = _ride.picker.find_child("SpotsFound", true, false)
	ok = _check("picker: %s" % line.text, line.text == "Spots found %s of %s" % [SpotBook._thousands(n), SpotBook._thousands(_book.total())]) and ok
	var shown := 0
	for row: Control in _ride.picker.menu_list.get_children():
		var b: Control = row.get_child(0) if row is HBoxContainer else row  # S4's rows: the run, then its Trick variant
		if not b is Button:
			continue
		for c in _ride.courses:
			if b.text.contains(c.name) and _book.run_text(c) != "":
				ok = _check("  %s" % b.text.strip_edges(), _plain(b.text).get_slice("\n", 0).ends_with(_book.run_text(c))) and ok  # its bests go under (U2)
				shown += 1
				break
	ok = _check("%d runs show their spots" % shown, shown > 0) and ok
	var some_found := false
	for run_name in RUNS + ["Admiral Way cross"]:
		var c = _ride.course_named(run_name)
		var got: Array = _book.near(c).map(func(s: Dictionary) -> int: return s.id)
		var missed := 0
		var extra := 0
		var pts := []
		for t in range(0, int(c.length) + 1, 2):
			pts.append(c.point_at(float(t)))
		for s: Dictionary in _book.spots:
			var d: float = _near_m(s, pts)
			missed += 1 if d <= SpotBook.NEAR_RUN_M - NEAR_SLACK_M and not s.id in got else 0
			extra += 1 if d > SpotBook.NEAR_RUN_M + NEAR_SLACK_M and s.id in got else 0
		ok = _check("%s:%s, against a scan of its line %d missed, %d too far" % [run_name, _book.run_text(c), missed, extra],
				missed == 0 and extra == 0) and ok
	for c in _ride.courses:
		some_found = some_found or _book.near(c).any(_book.is_found)
	return _check("a found spot shows on a run's line", some_found) and ok


## The least distance in plan from spot s to any of pts, stopping once it is plainly near.
func _near_m(s: Dictionary, pts: Array) -> float:
	var first: Vector3 = s.lines[0][0]
	var best := INF
	for p: Vector3 in pts:
		if absf(p.x - first.x) > 300.0 or absf(p.z - first.z) > 300.0:  # the longest spot is shorter than this
			continue
		best = minf(best, SpotBook._plan_m(s, p))
		if best < SpotBook.NEAR_RUN_M - NEAR_SLACK_M:
			break
	return best


## Holds the rider high over p while Terrain3D builds its collision round the camera, in the air and still.
func _hover(p: Vector3) -> void:
	var rider: CharacterBody3D = _ride.rider
	_ride.hold_rider(_ride.Hold.MENU, false)  # the test rides the rider under the run picker
	rider.visible = true
	_cam.current = true
	_ride.terrain.set_camera(_cam)
	_cam.global_position = p + Vector3.UP * 20.0
	rider.driver = null
	rider.place(p + Vector3.UP * 20.0, Vector3.FORWARD)
	for i in 30:
		rider.global_position = p + Vector3.UP * 20.0
		rider.velocity = Vector3.ZERO
		await physics_frame


## Drops the rider on the line near its start, along it, as test_grinds.gd does, and rides until the grind ends or
## s seconds pass. Returns the grind, or {}.
func _drop(line: PackedVector3Array, s: float) -> Dictionary:
	var rider: CharacterBody3D = _ride.rider
	var along := (line[1] - line[0]).normalized()
	var flat := Vector3(along.x, 0.0, along.z).normalized()
	var start := line[0] + along * minf(0.5, line[0].distance_to(line[1]) / 2.0)
	await _hover(start)
	rider.driver = Balancer.new()
	rider.place(start + Vector3.UP * OVER_M, flat)
	rider.velocity = flat * DROP_V * sqrt(1.0 - along.y * along.y) + Vector3.UP * along.y * DROP_V
	for i in int(s * Engine.physics_ticks_per_second):
		await physics_frame
		_cam.global_position = rider.global_position + Vector3.UP * 5.0
		if not rider.grinds.is_empty():
			return rider.grinds[0]
	return {}


func _stop() -> void:
	_ride.rider.driver = null
	_ride.hold_rider(_ride.Hold.MENU, true)
	_ride.rider.visible = false


## The same map with every spot under a new number, as a rebuild gives it: a book read from it finds what the
## last one found. With the ids as keys, each find would now name another spot.
func _renumbered() -> bool:
	print("a rebuild's new ids")
	var nodes: Array = _scene.get_node("Spots").get_children()
	var was := {}
	for n: Node in nodes:
		was[n] = int(n.get_meta("spot_id"))
		n.set_meta("spot_id", int(n.get_meta("spot_id")) + 1)
	var book := SpotBook.new()
	book.career = _book.career
	book._read(_scene.get_node("Spots"))
	var ok := _check("renumbered: %d found, as before" % book.count(), book.count() == _book.count() and book.count() > 0)
	var same := true
	for spot: Dictionary in book.spots:
		same = same and _book.is_found(_book._by_id[spot.id - 1]) == book.is_found(spot)
	ok = _check("  and the same spots", same) and ok
	book.free()
	for n: Node in nodes:
		n.set_meta("spot_id", was[n])
	return ok


func _on_disk() -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(Events.career_path))
	return d.get("found", {}) if d is Dictionary else {}


func _node_of(id: int) -> Node:
	return _nodes[id]


func _candidate(l: PackedVector3Array) -> bool:
	if l[0].y - l[l.size() - 1].y < MU_PAID * _length(l):
		return false
	for i in l.size() - 2:
		var a := Vector3(l[i + 1].x - l[i].x, 0.0, l[i + 1].z - l[i].z)
		var b := Vector3(l[i + 2].x - l[i + 1].x, 0.0, l[i + 2].z - l[i + 1].z)
		if a.length() > 1e-3 and b.length() > 1e-3 and rad_to_deg(a.angle_to(b)) > Rider.GRIND_ALIGN_DEG:
			return false
	return true


func _longest(n: Node) -> PackedVector3Array:
	var best := PackedVector3Array()
	for l: PackedVector3Array in n.get_meta("placed", []):
		if _length(l) > _length(best):
			best = l
	return best.duplicate()


func _length(l: PackedVector3Array) -> float:
	var m := 0.0
	for i in l.size() - 1:
		m += l[i].distance_to(l[i + 1])
	return m


func _same(a: Array, b: Array) -> bool:
	var x := a.duplicate()
	var y := b.duplicate()
	x.sort()
	y.sort()
	return x == y


func _check(what: String, cond: bool) -> bool:
	print("  %s: %s" % [what, "ok" if cond else "FAIL"])
	return cond


## A run picker row's text as it reads: the picker keeps each count on one line with no-break spaces (run_picker.gd's
## whole(), task U7).
static func _plain(text: String) -> String:
	return text.replace("\u00a0", " ")
