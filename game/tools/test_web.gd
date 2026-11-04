# Webs in the city, in res://seattle.tscn, headless (the rope's own numbers are in test_rider_physics.gd):
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_web.gd [-- --search [--speed m/s]]
# - How often a shot sticks: from every SAMPLE_M of the hand-picked runs, looking along the run, by run. Only
#   reports, apart from the cost of a shot, which has a budget: a shot is all its rays in one frame.
# - The terrain is no anchor: a ray down through it finds the terrain, and the web's ray goes through.
# - The landmarks a player tries first (LANDMARKS): a shot from the ground on a grid round each sticks to it from
#   somewhere. T-Mobile Park's and Husky Stadium's roofs are over a web's 95 m at its steepest 45° from the ground, so
#   each is reported from the ground and must stick from no more than ROOF_OVER_M up, as on a swing.
# - A swing downtown onto a roof, on each profile: a rider going at a SITES speed along a downtown street holds
#   the key and swings off the snow. It lets go as a player judges it, on the first frame whose flight (integrated
#   here, gravity and drag) comes down clean on a building's roof, ROOF_M or more over the ground, with
#   MARGIN_M of that roof all round. It must land there clean or hard, ride it, and go off its edge on its feet.
#   SITES are found by --search, on skis, from every SEARCH_M of DOWNTOWN's runs, which also tallies how swings
#   there end. If every saved site stops working (a map change), the test fails and says to search again.
# Exits 1 if a check fails.
extends SceneTree

const Course = preload("res://scripts/course.gd")
const Rider = preload("res://scripts/rider.gd")
const Web = preload("res://scripts/web.gd")

const PROFILES := ["res://riders/ski.tres", "res://riders/snowboard.tres", "res://riders/snowskate.tres"]
const SAMPLE_M := 25.0
const DOWNTOWN := ["First Hill to Smith Tower", "Pike Street to the piers"]
const SEARCH_M := 10.0
const HOLD_S := 7.0  # s it holds on for a roof to come in reach
const MARGIN_M := 1.0  # m of the same roof all round the place the flight comes down
const SEARCH_YAW := [0.0, -15.0, 15.0, -30.0, 30.0]  # ° off the line it heads, for a search
const SEARCH_SPEEDS := [18.0, 24.0]  # m/s; the two runs reach 20-30 m/s on their steep blocks (ride_test_out.json)
const FLIGHT_S := 3.0
const ROOF_M := 4.0  # m over the ground that makes a floor a roof, not a step up
const SHOT_BUDGET_MS := 8.0  # half a 60 Hz frame, on an average shot
const SETTLE_FRAMES := 6
const LANDMARKS := ["space_needle", "great_wheel", "lumen_field_roof"]
const ROOFS := ["t_mobile_park_roof", "husky_stadium_roof"]
const ROOF_OVER_M := 30.0   # m over the ground a rider must be at most for a web to reach each roof
const LANDMARK_GRID_M := 20.0

## [run, metres along it, m/s, ° off the line], from --search.
const SITES := [
	["First Hill to Smith Tower", 10.0, 24.0, 0.0],
	["Pike Street to the piers", 250.0, 24.0, -30.0],
	["Pike Street to the piers", 70.0, 24.0, -15.0],
	["Pike Street to the piers", 430.0, 24.0, -30.0],
	["First Hill to Smith Tower", 290.0, 24.0, 0.0],
	["Pike Street to the piers", 2010.0, 18.0, 15.0],
]

var _scene: Node3D
var _terrain: Terrain3D
var _cam: Camera3D
var _trees: Node
var _courses := {}
var _speed := 18.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var args := Array(OS.get_cmdline_user_args())
	_scene = load("res://seattle.tscn").instantiate()
	var ride := _scene.get_node_or_null("Ride")
	if ride:
		_scene.remove_child(ride)
		ride.free()
	get_root().add_child(_scene)
	_cam = Camera3D.new()
	_scene.add_child(_cam)
	_cam.current = true
	_terrain = _scene.get_node("Terrain3D")
	_terrain.set_camera(_cam)
	_trees = _scene.get_node_or_null("TreeCollision")
	for p: Path3D in _scene.get_node("Courses").get_children():
		if p.get_meta("kind", "") == "hand-picked":
			_courses[String(p.name)] = Course.from_path(p)
	var rider: CharacterBody3D = Rider.new()
	_scene.add_child(rider)
	if _trees:
		_trees.target = rider
	await physics_frame
	print("scene loaded in %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	var ok := true
	ok = await _terrain_no_anchor(rider) and ok
	ok = _landmarks(rider) and ok
	if "--shots" in args:  # only how often a shot sticks
		await _how_often(rider)
		quit(0)
		return
	for path in PROFILES:
		rider.profile = load(path)
		print("== %s" % rider.profile.name)
		var t1 := Time.get_ticks_msec()
		if rider.profile.kind == "ski":
			ok = await _how_often(rider) and ok
		ok = await _roof_swing(rider, "--search" in args) and ok
		print("%s in %.1f s" % [rider.profile.name, (Time.get_ticks_msec() - t1) / 1000.0])
		if "--search" in args:  # a site found on skis is tried on the other riders by a plain run
			break
	print("webs in the city: %s, total %.1f s" % ["PASS" if ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if ok else 1)


## Straight down through the snow at the start of each run: the plain ray meets the terrain, the web's
## goes through it and finds nothing to stick to.
func _terrain_no_anchor(rider: CharacterBody3D) -> bool:
	var met := 0
	var stuck := 0
	var what := {}
	for c in _courses.values():
		var at: Vector3 = c.point_at(c.length * 0.5)
		_cam.global_position = at + Vector3.UP * 2.0
		for i in 30:
			await physics_frame
		var from := at + Vector3.UP * 1.0
		var to := at + Vector3.DOWN * 8.0
		var space := rider.get_world_3d().direct_space_state
		var plain := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1, [rider.get_rid()]))
		if plain.is_empty():
			continue
		if plain.collider is Terrain3D:
			met += 1
			what[plain.collider.get_class()] = true
			if not Web._built(space, from, to, rider.get_rid()).is_empty():
				stuck += 1
	var good := met >= 5 and stuck == 0
	print("terrain under the runs: %d of %d met by a plain ray (%s), %d stuck by a web's  -> %s" % [met, _courses.size(), ", ".join(what.keys()), stuck, "PASS" if good else "FAIL"])
	return good


## From the ground on a LANDMARK_GRID_M grid round each landmark's outline, looking four ways: how many shots
## stick to it. Those on LANDMARKS must be reachable; the two roofs of OUT_OF_REACH stand over REACH from the
## ground, and are reported.
func _landmarks(rider: CharacterBody3D) -> bool:
	rider.set_physics_process(false)
	var ok := true
	var models := _scene.get_node("Landmarks")
	for name_of: String in LANDMARKS + ROOFS:
		var model: Node = models.get_node(name_of)
		var box := AABB()
		var first := true
		for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			var b: AABB = mi.global_transform * mi.get_aabb()
			box = b if first else box.merge(b)
			first = false
		var from_ground: Array = _shots_at(rider, model, box, 0.0)
		var good: bool = from_ground[0] > 0
		var said := ""
		if name_of in ROOFS:
			var over := 0.0
			var stuck: int = from_ground[0]
			while stuck == 0 and over < ROOF_OVER_M:
				over += 5.0
				stuck = _shots_at(rider, model, box, over)[0]
			good = stuck > 0
			said = ", first sticking from %.0f m up: %d" % [over, stuck]
		print("| %s | %d of %d%s |  -> %s" % [name_of, from_ground[0], from_ground[1], said, "PASS" if good else "FAIL"])
		ok = ok and good
	rider.set_physics_process(true)
	return ok


## Shots round model's box from over m over the ground, each of four ways: [stuck to it, tried].
func _shots_at(rider: CharacterBody3D, model: Node, box: AABB, over: float) -> Array:
	var stuck := 0
	var tried := 0
	var x := box.position.x - 40.0
	while x < box.end.x + 40.0:
		var z := box.position.z - 40.0
		while z < box.end.z + 40.0:
			var ground: float = _terrain.data.get_height(Vector3(x, 0.0, z))
			if not is_nan(ground):
				for i in 4:
					rider.global_position = Vector3(x, ground + over, z)
					rider.heading = Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 4.0)
					tried += 1
					var hit: Dictionary = Web.find(rider)
					if not hit.is_empty() and model.is_ancestor_of(hit.collider):
						stuck += 1
			z += LANDMARK_GRID_M
		x += LANDMARK_GRID_M
	return [stuck, tried]


## From every SAMPLE_M along each run, looking along it: whether a shot sticks, and how long its rope is.
func _how_often(rider: CharacterBody3D) -> bool:
	rider.set_physics_process(false)
	var worst_ms := 0.0
	var total_us := 0
	var shots := 0
	print("| Run | Places | A shot sticks | Median rope (m) |")
	for c in _courses.values():
		var hits := 0
		var n := 0
		var ropes := []
		var s := 0.0
		while s < c.length:
			rider.global_position = c.point_at(s)
			rider.heading = c.direction_at(s)
			var t := Time.get_ticks_usec()
			var hit: Dictionary = Web.find(rider)
			var us := Time.get_ticks_usec() - t
			total_us += us
			shots += 1
			worst_ms = maxf(worst_ms, us / 1000.0)
			n += 1
			if not hit.is_empty():
				hits += 1
				ropes.append(hit.position.distance_to(rider.global_position))
			s += SAMPLE_M
		ropes.sort()
		print("| %s | %d | %d %% | %s |" % [c.name, n, roundi(100.0 * hits / maxf(n, 1)), "%.0f" % ropes[ropes.size() / 2] if not ropes.is_empty() else "-"])
	rider.set_physics_process(true)
	# Under load a shot's worst case is mostly the load: the check is on the mean, the worst is reported.
	var mean := total_us / 1000.0 / maxf(shots, 1)
	var good := mean < SHOT_BUDGET_MS
	print("a shot, %d rays: %.2f ms on average, %.2f ms at worst (budget %.0f ms on average)  -> %s" % [Web.RAYS, mean, worst_ms, SHOT_BUDGET_MS, "PASS" if good else "FAIL"])
	return good


## A swing from the street onto a roof: each saved site until one rides off, or in a search all of them.
func _roof_swing(rider: CharacterBody3D, search: bool) -> bool:
	var landed := []
	if search:
		for speed in SEARCH_SPEEDS:
			_speed = speed
			for yaw in SEARCH_YAW:
				var tried := 0
				var why := {}
				for run in DOWNTOWN:
					var c = _courses[run]
					var s := 0.0
					while s < c.length:
						var res: Dictionary = await _trial(rider, c, s, yaw)
						tried += 1
						why[res.why] = why.get(res.why, 0) + 1
						if res.saw_roof:
							print("  %s" % _line(res))
						if res.rode_off:
							landed.append(res)
						s += SEARCH_M
				print("searched %d swings at %.0f m/s, %.0f° off the line: %s" % [tried, _speed, yaw, why])
			# The same starts with no web, so that the crashes above have something to be compared with.
			var plain := {}
			for run in DOWNTOWN:
				var c = _courses[run]
				var s := 0.0
				while s < c.length:
					var res: Dictionary = await _trial(rider, c, s, 0.0, false)
					plain[res.why] = plain.get(res.why, 0) + 1
					s += SEARCH_M
			print("no web at %.0f m/s, from the places a web sticks: %s" % [_speed, plain])
		print("%d rode off a roof" % landed.size())
	else:
		for site in SITES:
			_speed = site[2]
			var res: Dictionary = await _trial(rider, _courses[site[0]], site[1], site[3])
			if res.rode_off:
				landed.append(res)
				break
			print("  saved site %s: %s" % [site, res.why])
	var good := not landed.is_empty()
	print("%s  -> %s" % [_line(landed[0]) if good else "no swing landed on a roof and rode off it: a changed map? try --search", "PASS" if good else "FAIL"])
	return good


func _line(r: Dictionary) -> String:
	return "%s at %.0f m and %.0f m/s, %.0f° off the line, %.2f s on a %.0f m rope to %s, flew at %.1f m/s: %s on %s %.1f m over the ground (EFH %.2f m, %.1f m/s after), %s" % [
			r.run, r.s, r.speed, r.yaw, r.release, r.rope, r.what, r.v_out, r.result, r.roof, r.over, r.efh, r.after,
			"rode %.0f m and off its edge at %.1f m/s, next %s" % [r.rode, r.v_edge, r.next] if r.rode_off else r.why]


## One swing from s along c, heading yaw° off the line, and what came of it; `why` says how it ended. With
## shoot false, the same ride with no web, from a place one would stick.
func _trial(rider: CharacterBody3D, c, s: float, yaw: float, shoot := true) -> Dictionary:
	var r := {"run": c.name, "s": s, "speed": _speed, "yaw": yaw, "release": 0.0, "rope": 0.0, "what": "", "v_out": 0.0, "saw_roof": false, "on_roof": false,
			"rode_off": false, "why": "no web", "result": "", "roof": "", "over": 0.0, "efh": 0.0, "after": 0.0, "rode": 0.0, "v_edge": 0.0, "next": ""}
	var dir: Vector3 = c.direction_at(s)
	var at: Vector3 = c.point_at(s)
	rider.set_physics_process(false)
	rider.driver = null
	rider.place(at + Vector3.UP * 0.15, dir)
	rider.heading = Vector3(dir.x, 0.0, dir.z).normalized().rotated(Vector3.UP, deg_to_rad(yaw))
	if Web.find(rider).is_empty():
		return r
	# Terrain3D builds its collision round the camera, and only a part of it per frame: as much of a wait
	# from anywhere, so that a swing's result is its own and not what rode before it.
	_cam.global_position = at + Vector3.UP * 2.0
	if _trees:
		_trees.fill_now()
	for i in 90:
		await physics_frame
	rider.set_physics_process(true)
	await _settle(rider, 1.0)
	if not rider.on_snow:
		r.why = "never on the snow"
		return r
	rider.velocity = rider.heading * _speed
	if not shoot:
		var fell := await _until(rider, func(): return rider.fallen, HOLD_S)
		r.why = "crashed: %s" % rider.crashes[-1].why if fell and not rider.crashes.is_empty() else "rode on"
		return r
	rider.web = true
	var dt := 1.0 / Engine.physics_ticks_per_second
	var waited := 0.0
	var count := 0
	r.why = "no web"
	while true:
		await physics_frame
		_cam.global_position = rider.global_position + Vector3.UP * 2.0
		waited += dt
		if rider.fallen:
			r.why = "crashed on the rope: %s" % (rider.crashes[-1].why if not rider.crashes.is_empty() else "")
			return r
		if rider.rope == null:
			if r.release > 0.0:
				r.why = "lost the web"
				return r
			if waited > 1.0:
				return r
			continue
		r.release += dt
		r.rope = rider.rope.length
		r.what = rider.rope.what
		if not rider.on_snow and _flight_to_roof(rider):
			break
		if r.release > HOLD_S:
			r.why = "no roof in reach"
			return r
	r.saw_roof = true
	r.v_out = rider.velocity.length()
	rider.web = false
	count = rider.landings.size()
	await _until(rider, func(): return rider.landings.size() > count or rider.fallen or rider.sunk, FLIGHT_S + 1.0)
	if rider.landings.size() == count:
		r.why = "crashed in the flight" if rider.fallen else "no landing"
		return r
	var l: Dictionary = rider.landings[-1]
	r.result = l.result
	r.efh = l.efh
	r.after = l.speed
	var roof := _roof_under(rider)
	r.roof = roof.get("name", "")
	r.over = roof.get("over", 0.0)
	r.on_roof = not roof.is_empty()
	if not r.on_roof:
		r.why = "came down short of the roof"
		return r
	if l.result == "crash":
		r.why = "crashed on the roof: %s" % l.why
		return r
	var from: Vector3 = rider.global_position
	count = rider.landings.size()
	# Rides it with no input, until it has gone off the edge.
	var off := await _until(rider, func(): return (not rider.on_snow and rider.air_s > 0.15) or rider.fallen or rider.velocity.length() < 0.5, 20.0)
	r.rode = Vector2(rider.global_position.x - from.x, rider.global_position.z - from.z).length()
	r.v_edge = rider.velocity.length()
	if not off or rider.fallen or rider.velocity.length() < 0.5:
		r.why = "stopped on the roof" if not rider.fallen else "fell on the roof"
		return r
	r.rode_off = true
	r.why = "rode off a roof"
	await _until(rider, func(): return rider.landings.size() > count or rider.sunk, 8.0)
	if rider.landings.size() > count:
		var next: Dictionary = rider.landings[-1]
		r.next = "%s, EFH %.1f m" % [next.result, next.efh]
	return r


## Whether letting go now comes down clean on a roof: the flight from here under gravity and the rider's
## drag, by rider.gd's steps, to the first thing it meets, with MARGIN_M of that roof all round.
func _flight_to_roof(rider: CharacterBody3D) -> bool:
	var p: Vector3 = rider.global_position
	var v: Vector3 = rider.velocity
	var k: float = 0.5 * Rider.RHO * (rider.profile.cda_tuck if rider.tuck else rider.profile.cda_up) / Rider.MASS
	var dt := 1.0 / 30.0
	var space := rider.get_world_3d().direct_space_state
	for i in int(FLIGHT_S / dt):
		v += Vector3.DOWN * Rider.G * dt
		v -= v * minf(k * v.length() * dt, 1.0)
		var to := p + v * dt
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p, to, 1, [rider.get_rid()]))
		if not hit.is_empty():
			var into: float = -v.dot(hit.normal)
			if into * into / (2.0 * Rider.G) > Rider.EFH_CLEAN or _is_roof(hit, hit.position).is_empty():
				return false
			for off in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
				var near: Vector3 = hit.position + off * MARGIN_M
				var under := space.intersect_ray(PhysicsRayQueryParameters3D.create(near + Vector3.UP * 0.5, near + Vector3.DOWN * 0.5, 1, [rider.get_rid()]))
				if under.is_empty() or under.collider != hit.collider:
					return false
			return true
		p = to
	return false


## What it stands on, if that is a building's roof: {name, over}.
func _roof_under(rider: CharacterBody3D) -> Dictionary:
	var at: Vector3 = rider.global_position
	var hit := rider.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 1.0, 1, [rider.get_rid()]))
	return {} if hit.is_empty() else _is_roof(hit, at)


## This hit as a roof: level, on a building and not a bridge or a pier, ROOF_M or more over the ground.
func _is_roof(hit: Dictionary, at: Vector3) -> Dictionary:
	if not hit.collider is StaticBody3D or hit.normal.y < 0.9:
		return {}
	var body: Node = hit.collider
	var built := false
	var n: Node = body
	while n:
		if n.name == "Buildings" or n.name == "Landmarks":
			var path := String(body.get_path())
			built = n.name == "Buildings" or not (path.contains("bridges") or path.contains("piers"))
			break
		n = n.get_parent()
	var ground: float = _terrain.data.get_height(at)
	var over: float = at.y - ground
	if not built or is_nan(ground) or over < ROOF_M:
		return {}
	return {"name": Rider.collider_name(body), "over": over}


## Standing on the snow: on it for SETTLE_FRAMES together. A first frame can read the floor of whatever the
## rider last stood on, before it has moved at all.
func _settle(rider: CharacterBody3D, s: float) -> void:
	var held := 0
	for i in int(s * Engine.physics_ticks_per_second):
		await physics_frame
		held = held + 1 if rider.on_snow else 0
		if held >= SETTLE_FRAMES:
			return


func _until(rider: CharacterBody3D, cond: Callable, s: float) -> bool:
	for i in int(s * Engine.physics_ticks_per_second):
		await physics_frame
		_cam.global_position = rider.global_position + Vector3.UP * 2.0
		if cond.call():
			return true
	return false
