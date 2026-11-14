# The start check in test_runs.gd (task G4) against two starts it must fail, ridden on the real map under the game's
# physics, on skis and on the snowboard:
#   - Red Square as it was before F1: its line from 13 m behind its first point (51_runs.py's start_m), which starts on
#     Raitt Hall's eave, 19 m over the snow it lands on. 51_runs.py stops on this one now: its first point is on a model.
#   - Kinnear Park started on the bank above its line at 147 m, 12 m over the line on open terrain, so 51_runs.py's
#     assert passes it.
# Each rides KEEP_M m of its line past the made start. It must ride within test_runs.gd's other rules (finish, keep to
# the line, keep moving, no hard hit) and fail the start check alone, on a landing over Rider.EFH_CLEAN, which the log
# names. Also that test_runs.gd checks the city's starts and only reports a ski area's. Exits 1 otherwise.
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_start_check.gd
extends "res://tools/test_runs.gd"

const SCENE := "res://seattle.tscn"
const KEEP_M := 100.0   # m of the real line ridden past the lead-in: START_M, and room to get up from a fall
const LEAD_STEP_M := 3.0  # m between a lead-in's points: 51_runs.py exports a course point every 3 routed points
const SKY_M := 300.0    # m over the ground a ray starts, over Raitt Hall
const ROOF_M := 1.0     # m over the ground's height that a hit is a structure, not the ground (heli.gd's ROOF_M)
const OVER_M := 10.0    # m at least that a made start stands over the line where it joins: a start that drops hard
## Each made start: a lead-in from `from` in a straight line onto the real course at `join_m`, starting on a structure
## or on the ground. Red Square's `from` is `back_m` behind its first point, along its first segment.
const STARTS := [
	{"course": "Red Square to Husky Stadium", "back_m": 13.0, "join_m": 0.0, "on": "Raitt Hall's eave",
			"structure": true},
	{"course": "Kinnear Park to Elliott Avenue", "from": Vector3(-2600.0, 0.0, -3623.0), "join_m": 147.0,
			"on": "the bank above 147 m", "structure": false},
]


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	var t0 := Time.get_ticks_msec()
	var ok: bool = _checks_start(SCENE) and not _checks_start("res://resorts/baker/baker.tscn")
	print("test_runs.gd checks the city's starts: %s; a ski area's: %s" % [_checks_start(SCENE),
			_checks_start("res://resorts/baker/baker.tscn")])
	var map := _load(SCENE, "ski")
	var scene: Node3D = map.scene
	var rider: CharacterBody3D = map.rider
	await physics_frame
	var space := scene.get_world_3d().direct_space_state
	var made := []
	for spec: Dictionary in STARTS:
		var p := _course_named(scene.get_node("Courses").get_children(), spec.course)
		if p == null:  # a tool script that throws never exits
			printerr("test_start_check: the map has no course %s" % spec.course)
			quit(2)
			return
		var real = Course.from_path(p)
		var from: Vector3 = real.points[0] - real.direction_at(0.0) * spec.back_m if spec.has("back_m") else spec.from
		var c = _made(real, from, spec.join_m, spec.on, map.terrain, space)
		var stands := "on a structure" if c.get_meta("structure") else "on the ground"
		if c.get_meta("structure") != spec.structure or c.get_meta("over_m") < OVER_M:
			print("%s: starts %s, %.1f m over the line, not as made: the map has moved under it" % [c.name, stands,
					c.get_meta("over_m")])
			ok = false
		made.append(c)
	print("scene loaded in %.1fs" % [(Time.get_ticks_msec() - t0) / 1000.0])
	for rider_name in ["ski", "snowboard"]:
		if rider.profile.resource_path != "res://riders/%s.tres" % rider_name:
			scene.remove_child(rider)
			rider.free()
			rider = Rider.new()
			rider.profile = load("res://riders/%s.tres" % rider_name)
			scene.add_child(rider)
			if map.trees:
				map.trees.target = rider
		for c in made:
			var res: Dictionary = await _ride(c, rider, map.cam, map.trees)
			var rode: bool = res.pass  # test_runs.gd's rules before the start check
			_report_start(res, c, rider, _checks_start(SCENE))
			var good: bool = rode and not res.pass and res.has("start_fault") and res.start_efh_m > Rider.EFH_CLEAN
			ok = ok and good
			print("%s, %s: %s" % [rider.profile.name, c.name, "ok" if good else "WRONG"])
			print("    %s in %.1f s, at most %.1f m off the line, worst hit %.1f m/s; first %.0f m: EFH %.2f m, falls %d"
					% [res.result, res.time_s, res.max_offset_m, res.worst_hit_ms, START_M, res.start_efh_m, res.start_falls])
			print("    start: %s" % res.get("start_fault", "passed the check"))
			if not rode:
				print("    it failed test_runs.gd's other rules too, so this doesn't show the start check alone")
	print("start check %s: %s in %.1fs" % ["PASS" if ok else "FAIL",
			"two made starts fail it on both riders" if ok else "see above", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if ok else 1)


## The real course from join_m on, for KEEP_M m, led into from `from` in a straight line. The lead-in's points sit 1 m
## over the first surface a ray from the sky meets, as 51_runs.py sets a course's points over the riding surface.
## Its metas: structure, whether the first point is over a structure, and over_m, its height over the line's point.
func _made(real, from: Vector3, join_m: float, on: String, terrain: Terrain3D, space: PhysicsDirectSpaceState3D):
	var c = Course.new()
	var j: Vector3 = real.point_at(join_m)
	var n := ceili(Course._flat(j - from).length() / LEAD_STEP_M)
	for k in n:
		var top := _top(from.lerp(j, float(k) / n), terrain, space)
		if k == 0:
			c.set_meta("structure", top.structure)
		c.points.append(top.pos + Vector3.UP * Course.LINE_OVER_M)
	c.set_meta("over_m", c.points[0].y - j.y)
	c.name = "%s from %s, %.0f m in and %.1f m over the line" % [real.name, on, Course._flat(j - from).length(),
			c.get_meta("over_m")]
	c.kind = real.kind
	c.points.append(j)
	for k in real.points.size():
		if real.s[k] > join_m and real.s[k] < join_m + KEEP_M:
			c.points.append(real.points[k])
	c._measure()
	return c


## The first surface over (q.x, q.z), {pos, structure}: a structure the ray meets more than ROOF_M m over the ground's
## height, or the ground's height itself, which doesn't wait for Terrain3D to build its collision round the camera.
func _top(q: Vector3, terrain: Terrain3D, space: PhysicsDirectSpaceState3D) -> Dictionary:
	var h: float = terrain.data.get_height(Vector3(q.x, 0.0, q.z))
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(q.x, h + SKY_M, q.z), Vector3(q.x, h - 1.0, q.z)))
	var up: bool = not hit.is_empty() and hit.position.y > h + ROOF_M
	return {"pos": Vector3(q.x, hit.position.y if up else h, q.z), "structure": up}
