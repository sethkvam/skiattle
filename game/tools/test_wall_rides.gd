# Wall rides on what the city is built of, in res://seattle.tscn, headless (the rider's own numbers
# are in test_rider_physics.gd):
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_wall_rides.gd
# On each profile, two sets of sites, each a run-in at 12 m/s, 25° off the wall with wall_ride held, from 1 m out:
# - the free-standing `wall` spots of 3 m or more (scripts/spots.gd's colliders), in the order of their OSM ways;
# - building facades: a level ray to each side of the hand-picked runs, every SCAN_M along them, that
#   meets a near-vertical face of a model, not a spot, within SCAN_OUT_M.
# A site whose run-in isn't near level, or where something stops the rider short of the wall, is
# counted apart, up to MAX_SET_ASIDE, as is one whose ground came up under the rider before the ride
# counted, up to MAX_GROUND_ROSE, until SITES of each set have had a clear run-in. Of those, MIN_RODE
# must get on the wall, and none may gain energy going on to it or on it (more than ENERGY_M of height's
# worth, from the frame before it met the wall: the follow round a bend moves the body). What a ride ends
# in is the site's own ground: the city's slopes fall away from many walls, and a fall of more than 3 m is
# a crash whatever came before it. No more than MAX_CRASHED rides of a set may end so.
# Exits 1 if a check fails.
extends SceneTree

const Rider = preload("res://scripts/rider.gd")
const Spots = preload("res://scripts/spots.gd")

const SITES := 12
const SCAN_M := 150.0
const SCAN_OUT_M := 30.0
const V0 := 12.0
const DEG := 25.0
const MIN_RODE := 0.9
const PROFILES := ["res://riders/ski.tres", "res://riders/snowboard.tres", "res://riders/snowskate.tres"]
const RUN_IN_Y := 1.0  # m the run-in's ground may differ from the site's
const SETTLE_MIN := 6   # frames after placing before the run-in starts
const SETTLE_MAX := 9   # frames to wait for the floor: at most 8 at 85 wall spots, and past 10 rider.gd counts a landing
const ENERGY_M := 0.25
const MAX_CRASHED := 3  # of SITES; 1 now, on every set
const MAX_SET_ASIDE := 12  # of a set, one for each site ridden; 3 and 5 now, on the rebuilt spots (the owner's decision, 2026-11-03)
const MAX_GROUND_ROSE := 3  # of a set, of those set aside; none now: more is a rider ending its rides early
const GROUND_ROSE := "the ground came up under it on the wall"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://manifest.json"))
	var scene: Node3D = load("res://seattle.tscn").instantiate()
	var ride := scene.get_node_or_null("Ride")
	if ride:
		scene.remove_child(ride)
		ride.free()
	get_root().add_child(scene)
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.current = true
	var terrain: Terrain3D = scene.get_node("Terrain3D")
	terrain.set_camera(cam)
	for i in 3:
		await physics_frame
	var rider: CharacterBody3D = Rider.new()
	scene.add_child(rider)
	await physics_frame
	print("scene loaded in %.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0))
	var ok := true
	for path in PROFILES:
		rider.profile = load(path)
		for set_name in ["wall spots", "facades"]:
			var t1 := Time.get_ticks_msec()
			var sites: Array = []
			if set_name == "wall spots":
				sites = _wall_sites(terrain, rider)
			else:
				sites = _facade_sites(m, terrain, rider)
			ok = await _ride_sites("%s, %s" % [rider.profile.name, set_name], sites, rider, cam, terrain) and ok
			print("%s in %.1fs" % [set_name, (Time.get_ticks_msec() - t1) / 1000.0])
	print("wall rides in the city: %s, total %.1fs" % ["PASS" if ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if ok else 1)


## Each qualifying spot's middle: a level ray in from one side of its line finds its face.
func _wall_sites(terrain: Terrain3D, rider: CharacterBody3D) -> Array:
	var spots: Array = []
	for n: Node in get_nodes_in_group("ledge"):
		if n.get_meta("kind", "") == "wall" and n.get_meta("height_over_ground_m", 0.0) >= 3.0 \
				and n.get_meta("rideable", false) and n.get_meta("length_m", 40.0) >= 30.0:
			spots.append(n)
	# By OSM way, so a rebuild rides the same walls: spot_id is a place in a list sorted by height, and a new wall or a
	# new height there changes the sample. The sample matters: of 73 walls with a clear run-in, 13 end in a crash.
	spots.sort_custom(func(a: Node, b: Node) -> bool: return _way(a) < _way(b) or (_way(a) == _way(b) and a.get_meta("spot_id") < b.get_meta("spot_id")))
	var sites := []
	for node: Node in spots:
		var line: PackedVector3Array = node.get_meta("line")
		if line.size() < 2:
			continue
		var mid := line.size() / 2
		var a := line[mid - 1] if mid > 0 else line[0]
		var b := line[mid]
		var along := Vector3(b.x - a.x, 0.0, b.z - a.z)
		if along.length() < 0.5:
			continue
		var side := along.normalized().cross(Vector3.UP)
		for s in [1.0, -1.0]:
			var site := _face(b + side * s * 4.0, -side * s, 5.0, terrain, rider, true)
			if not site.is_empty():
				site.name = "spot %s" % node.get_meta("spot_id")
				sites.append(site)
				break
	return sites


## A wall's OSM way, as in the key saved finds use (Spots.key_of), or 0 if it has none: a comparator that throws
## hangs the test.
func _way(n: Node) -> int:
	return Spots.osm_id(n)


## Facades beside the runs: scanned along each hand-picked run, every SCAN_M of horizontal metres, as a
## course measures them, so that grading the ground under a run doesn't move the sites after it.
func _facade_sites(m: Dictionary, terrain: Terrain3D, rider: CharacterBody3D) -> Array:
	var sites := []  # every SCAN_M of every hand-picked run
	for course: Dictionary in m.courses:
		var pts: Array = course.get("points", [])
		if pts.size() < 2 or str(course.name).contains("fall line"):
			continue
		var run := 0.0
		for i in range(1, pts.size()):
			var a := Vector3(pts[i - 1][0], pts[i - 1][1], pts[i - 1][2])
			var b := Vector3(pts[i][0], pts[i][1], pts[i][2])
			run += Vector2(b.x - a.x, b.z - a.z).length()
			if run < SCAN_M:
				continue
			run = 0.0
			var along := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
			var side := along.cross(Vector3.UP)
			for s in [1.0, -1.0]:
				var site := _face(b, side * s, SCAN_OUT_M, terrain, rider, false)
				if not site.is_empty():
					site.name = "%s %s" % [course.get("name", "?"), site.collider]
					sites.append(site)
					break
	return sites


## A level ray from 1.5 m over the ground at p along dir: the near-vertical face it meets, its normal
## and the way along it, or {}. want_spot: the face is a spot's rather than a model's.
func _face(p: Vector3, dir: Vector3, reach: float, terrain: Terrain3D, rider: CharacterBody3D, want_spot: bool) -> Dictionary:
	var g := terrain.data.get_height(Vector3(p.x, 0.0, p.z))
	if is_nan(g):
		return {}
	var from := Vector3(p.x, g + 1.5, p.z)
	var space := rider.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * reach, 1, [rider.get_rid()])
	var hit := space.intersect_ray(q)
	if hit.is_empty() or absf(hit.normal.y) >= Rider.WALL_RIDE_NY or not hit.collider is Node:
		return {}
	var is_spot: bool = (hit.collider as CollisionObject3D).collision_layer & 8 != 0
	if is_spot != want_spot:
		return {}
	var n: Vector3 = Vector3(hit.normal.x, 0.0, hit.normal.z).normalized()
	return {"at": hit.position, "n": n, "along": n.cross(Vector3.UP), "name": "",
			"collider": Rider.collider_name(hit.collider)}


func _ride_sites(what: String, sites: Array, rider: CharacterBody3D, cam: Camera3D, terrain: Terrain3D) -> bool:
	var counts := {"rode": 0, "crash": 0, "missed": 0, "gained": 0, "blocked": 0}
	var aside := {}
	for site: Dictionary in sites:
		if counts.rode + counts.crash + counts.missed + counts.gained >= SITES:
			break
		var r := await _ride_site(site, rider, cam, terrain)
		counts[r.result] += 1
		if r.result != "blocked":
			print("  %-44s %s" % [site.name.left(44), r.text])
		else:
			aside[r.text] = aside.get(r.text, 0) + 1
	var tried: int = counts.rode + counts.crash + counts.missed + counts.gained
	var ok: bool = tried == SITES and float(counts.rode + counts.crash + counts.gained) / tried >= MIN_RODE \
			and counts.gained == 0 and counts.crash <= MAX_CRASHED and counts.blocked <= MAX_SET_ASIDE \
			and aside.get(GROUND_ROSE, 0) <= MAX_GROUND_ROSE
	print("%s: %d rode the wall of %d with a clear run-in (%d crashed after it, at most %d; %d gained energy), %d sites set aside, at most %d %s  -> %s"
			% [what, counts.rode + counts.crash + counts.gained, tried, counts.crash, MAX_CRASHED, counts.gained,
			counts.blocked, MAX_SET_ASIDE, str(aside), "PASS" if ok else "FAIL"])
	return ok


## Runs at the site from 1 m out. "blocked": the run-in's ground or something on it stopped the rider
## before the wall; "rode": it rode the wall with no crash; "crash" or "missed" otherwise.
func _ride_site(site: Dictionary, rider: CharacterBody3D, cam: Camera3D, terrain: Terrain3D) -> Dictionary:
	var a := deg_to_rad(DEG)
	# The run-in, from OFF out.
	var off := Rider.RADIUS + 1.0
	var dir: Vector3 = (site.along as Vector3) * cos(a) - (site.n as Vector3) * sin(a)
	var start: Vector3 = (site.at as Vector3) + (site.n as Vector3) * off - (site.along as Vector3) * (off / tan(a))
	var g := terrain.data.get_height(Vector3(start.x, 0.0, start.z))
	var g_at := terrain.data.get_height(Vector3(site.at.x, 0.0, site.at.z))
	if is_nan(g) or absf(g - g_at) > RUN_IN_Y:
		return {"result": "blocked", "text": "run-in not level"}
	rider.global_position = Vector3(start.x, g + 50.0, start.z)
	cam.global_position = Vector3(start.x, g + 5.0, start.z)
	var space := rider.get_world_3d().direct_space_state
	var down := PhysicsRayQueryParameters3D.create(Vector3(start.x, g + 2.0, start.z), Vector3(start.x, g - 2.0, start.z), 1)
	for i in 240:  # Terrain3D builds its collision round the camera
		await physics_frame
		if not space.intersect_ray(down).is_empty():
			break
	var floor_at := space.intersect_ray(down)
	if floor_at.is_empty():
		return {"result": "blocked", "text": "no collision at the run-in"}
	rider.place(floor_at.position + Vector3.UP * 0.05, dir)
	# The rider falls those 5 cm: on the flat it touches at the 6th frame and is on_snow at the 7th, and later on an
	# odd slope. Six frames alone called half the wall spots floorless.
	for i in SETTLE_MAX:
		await physics_frame
		if i >= SETTLE_MIN - 1 and rider.on_snow:
			break
	if not rider.on_snow:
		return {"result": "blocked", "text": "no floor at the run-in"}
	rider.velocity = dir * V0
	rider.wall_ride = true
	var energy := _energy(rider)  # as of the frame before the wall, so going on to it counts
	var on_wall := false
	var left_on_floor := false
	var gained := 0.0
	for i in 150:
		await physics_frame
		if rider.wall_riding:
			on_wall = true
			gained = maxf(gained, (_energy(rider) - energy) / Rider.G)
			left_on_floor = false
		elif not on_wall:
			energy = _energy(rider)
		elif not left_on_floor and rider.wall_rides.is_empty():
			left_on_floor = rider.is_on_floor()
		if not rider.wall_rides.is_empty() and rider.on_snow:
			break
	rider.wall_ride = false
	if rider.wall_rides.is_empty():
		if left_on_floor:
			return {"result": "blocked", "text": GROUND_ROSE}
		if not on_wall and (not rider.impacts.is_empty() or not rider.crashes.is_empty()):
			return {"result": "blocked", "text": "stopped on the run-in"}
		return {"result": "missed", "text": "MISSED: %.1f m/s, %d impacts" % [rider.velocity.length(), rider.impacts.size()]}
	var w: Dictionary = rider.wall_rides[0]
	var line := "%s: %.1f m along, %.2f m up, %.2f s, ends %s" % [w.name, w.distance_m, w.height_m, w.s, w.why]
	if gained > ENERGY_M:
		return {"result": "gained", "text": "GAINED %.2f m of height's energy on %s" % [gained, line]}
	if not rider.crashes.is_empty():
		return {"result": "crash", "text": "CRASH after %s: %s" % [line, rider.crashes[0].why]}
	var l: String = rider.landings[-1].result if not rider.landings.is_empty() else "no landing"
	return {"result": "rode", "text": "%s, %s" % [line, l]}


## m²/s²: speed²/2 + g y.
func _energy(rider: CharacterBody3D) -> float:
	return rider.velocity.length_squared() / 2.0 + Rider.G * rider.global_position.y
