# Renders what capture.gd and capture_resorts.gd can't, since each needs a ride set up:
#   rail      a grind down the longest rail S2 names (OSM 51480299 and 48786854, rail 266 on the Mac's data; a
#             spot's id is its place in the list, so OSM's next edit moves it), from beside it, and the bar alone
#   slalom    the Legendary Banked Slalom's banks and gates (K3) with no rider, then ridden on the board
#             by the autopilot, from the chase camera with the HUD
#   survival  West Seattle's zombie survival (Z1) under the autopilot, from the chase camera with the HUD,
#             and the frame times over the run with how many zombies were alive
# Needs a real display (it cannot run headless), as tools/capture.gd:
#   <godot> --path game --script res://tools/capture_ride.gd [-- rail slalom survival]
# Writes res://captures/ride_*.png and res://captures/ride_report.json. SKIATTLE_PRESET picks the preset
# for one run, as for any tool. It drives the game's own code and changes nothing in it. Exits 1 if a
# ride doesn't reach what it was to show.
extends SceneTree

const Rider = preload("res://scripts/rider.gd")
const Features = preload("res://scripts/features.gd")

const OUT := "res://captures/"
const SETTLE_FRAMES := 60  # Terrain3D LODs, shadows and visibility ranges settle
const RAIL_OSM := 51480299  # tasks/S2: 52 m, with OSM 48786854
const DROP_V := 8.0        # as test_grinds.gd
const OVER_M := 0.02
const SLALOM := "legendary_banked_slalom"
const SLALOM_SHOT_GATES := [2, 8, 14, 20]
const SURVIVAL := "west_seattle_survival"
const SURVIVAL_SHOTS_S := [15.0, 45.0, 90.0, 150.0]
const SURVIVAL_LIMIT_S := 200.0
const RIDE_LIMIT_S := 150.0

var _ok := true
var _report := {}


class Balancer:
	func drive(r, _delta: float) -> void:
		r.steer = r.balance_steer() if r.grinding else 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var todo := OS.get_cmdline_user_args()
	if todo.is_empty():
		todo = PackedStringArray(["rail", "slalom", "survival"])
	DirAccess.make_dir_recursive_absolute(OUT)
	FileAccess.open(OUT + ".gdignore", FileAccess.WRITE).close()  # screenshots are not game assets
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if "rail" in todo:
		await _rail()
	if "slalom" in todo:
		await _slalom()
	if "survival" in todo:
		await _survival()
	var f := FileAccess.open(OUT + "ride_report.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(_report, " "))
	f.close()
	print("capture_ride: %s" % ("PASS" if _ok else "FAIL"))
	quit(0 if _ok else 1)


func _rail() -> void:
	var scene: Node3D = load("res://seattle.tscn").instantiate()
	var ride := scene.get_node_or_null("Ride")
	if ride:
		scene.remove_child(ride)
		ride.free()
	get_root().add_child(scene)
	var terrain: Terrain3D = scene.get_node("Terrain3D")
	var cam: Camera3D = _camera(scene, terrain)
	var node: Node = null
	for n: Node in get_nodes_in_group("rail"):
		if n.has_meta("placed") and float(RAIL_OSM) in Array(n.get_meta("osm_ids", [])).map(func(v): return float(v)):
			node = n
	if not _check("the rail of OSM %d is in the scene" % RAIL_OSM, node != null):
		scene.queue_free()
		return
	var rail_id: int = node.get_meta("spot_id")
	var line := _longest(node)
	if line[0].y < line[line.size() - 1].y:
		line.reverse()
	var mid := line[line.size() / 2]
	var along := (line[line.size() - 1] - line[0]).normalized()
	var side := Vector3(-along.z, 0.0, along.x).normalized()
	await _terrain_ready(terrain, line[0])

	_look(cam, _over(terrain, mid + side * 12.0, mid.y, 3.0), mid, 70.0)
	await _settle()
	await _shoot("ride_rail_side.png")
	_look(cam, _over(terrain, line[0] - along * 6.0, line[0].y, 1.6), mid, 60.0)
	await _settle()
	await _shoot("ride_rail_along.png")

	# A grind, as test_grinds.gd drops it: on the bar, along it, balancing.
	var rider := Rider.new()
	rider.position = Vector3(0.0, 2000.0, 0.0)
	scene.add_child(rider)
	var d := (line[1] - line[0]).normalized()
	var flat := Vector3(d.x, 0.0, d.z).normalized()
	var start := line[0] + d * minf(0.5, line[0].distance_to(line[1]) / 2.0)
	rider.place(start + Vector3.UP * 20.0, flat)
	rider.velocity = Vector3.ZERO
	for i in 30:  # Terrain3D builds its collision round the camera over a few frames
		rider.global_position = start + Vector3.UP * 20.0
		rider.velocity = Vector3.ZERO
		_look(cam, start + side * 5.0 + Vector3.UP * 1.5, start, 60.0)
		await physics_frame
	rider.driver = Balancer.new()
	rider.place(start + Vector3.UP * OVER_M, flat)
	rider.velocity = flat * DROP_V * sqrt(1.0 - d.y * d.y) + Vector3.UP * d.y * DROP_V
	var total := _length(line)
	var shots := [0.1, 0.5, 0.9]
	var shot := 0
	var locked := false
	var t := 0.0
	while t < total / 3.0 + 30.0:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		var at: Vector3 = rider.global_position + Vector3.UP * 0.9
		_look(cam, _over(terrain, at + side * 5.0, at.y, 1.0), at, 60.0)
		locked = locked or rider.grinding
		if shot < shots.size() and locked and at.distance_to(start) >= shots[shot] * total:
			await _shoot("ride_rail_grind_%d.png" % roundi(shots[shot] * 100.0))
			shot += 1
		if not rider.grinds.is_empty():
			break
	var g: Dictionary = rider.grinds[0] if not rider.grinds.is_empty() else {}
	_report["rail"] = {"id": rail_id, "osm_ids": Array(node.get_meta("osm_ids")), "length_m": total, "shots": shot, "grind": g}
	_check("rail %d locks, and all %d views of the grind are taken (%s)" % [rail_id, shots.size(), g], locked and shot == shots.size())
	scene.queue_free()
	await process_frame


func _slalom() -> void:
	var loaded := await _ride_scene("res://resorts/baker/baker.tscn", SLALOM)
	if loaded.is_empty():
		return
	var scene: Node3D = loaded.scene
	var ride: Node = loaded.ride
	var e: Dictionary = loaded.event
	ride.start_event(e, "")
	ride.count = 1e6  # hold the count: nothing moves while the course is looked at
	var c = ride._course_named(e.course)
	var terrain: Terrain3D = scene.get_node("Terrain3D")
	await _terrain_ready(terrain, c.points[0])
	var cam := _camera(scene, terrain)
	ride._hud.visible = false

	var mid_s: float = c.length / 2.0
	var mid: Vector3 = c.point_at(mid_s)
	var out: Vector3 = c.direction_at(mid_s).cross(Vector3.UP).normalized()
	_look(cam, mid + out * c.length * 0.45 + Vector3.UP * c.length * 0.45, mid, 60.0)
	await _settle()
	await _shoot("ride_slalom_overview.png")
	for i in [5, 11, 17]:
		var s: float = c.gates[i]
		var at: Vector3 = c.point_at(s)
		var dir: Vector3 = c.direction_at(s)
		_look(cam, _over(terrain, at + dir.cross(Vector3.UP).normalized() * 18.0, at.y, 6.0), at, 60.0)
		await _settle()
		await _shoot("ride_slalom_gate_%02d_side.png" % (i + 1))
		var back: Vector3 = c.point_at(maxf(s - 25.0, 0.0))
		_look(cam, _over(terrain, back, back.y, 3.0), c.point_at(minf(s + 15.0, c.length)), 70.0)
		await _settle()
		await _shoot("ride_slalom_gate_%02d_along.png" % (i + 1))

	ride._hud.visible = true
	ride.chase.make_current()
	terrain.set_camera(ride.chase)
	ride.count = 0.05
	while ride.state == ride.State.COUNT:
		await physics_frame
	ride._toggle_autopilot()
	var shot := 0
	var t := 0.0
	while ride.state != ride.State.DONE and t < RIDE_LIMIT_S:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		if shot < SLALOM_SHOT_GATES.size() and ride._next_gate >= SLALOM_SHOT_GATES[shot]:
			await _shoot("ride_slalom_ride_gate_%02d.png" % SLALOM_SHOT_GATES[shot])
			shot += 1
	await _shoot("ride_slalom_ride_end.png")
	_report["slalom"] = {"gates": c.gates.size(), "length_m": c.length, "time_s": ride._player_finish if ride.state == ride.State.DONE else null,
			"missed": ride._missed, "rider": ride.profile.kind, "ride_shots": shot}
	_check("the slalom is ridden with %d views on the way (%s)" % [SLALOM_SHOT_GATES.size(), _report["slalom"]],
			ride.state == ride.State.DONE and shot == SLALOM_SHOT_GATES.size())
	ride._show_menu()
	scene.queue_free()
	await process_frame


func _survival() -> void:
	var loaded := await _ride_scene("res://seattle.tscn", SURVIVAL)
	if loaded.is_empty():
		return
	var scene: Node3D = loaded.scene
	var ride: Node = loaded.ride
	ride.survival_instant = true  # a level-up's choice would wait for a key
	ride.start_event(loaded.event)
	while ride.state == ride.State.COUNT:
		await physics_frame
	ride._toggle_autopilot()
	var frames := PackedFloat64Array()
	var most := 0
	var shot := 0
	var clock := 0.0
	var last := Time.get_ticks_usec()
	var alive := {}  # alive at the shot, to read beside it
	while clock < SURVIVAL_LIMIT_S and ride.survival != null and ride.survival.health > 0.0:
		await process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		clock += ms / 1000.0
		if clock > 2.0:  # the first frames compile pipelines
			frames.append(ms)
		most = maxi(most, ride.survival.n)
		if shot < SURVIVAL_SHOTS_S.size() and clock >= SURVIVAL_SHOTS_S[shot]:
			alive["%.0f" % SURVIVAL_SHOTS_S[shot]] = ride.survival.n
			await _shoot("ride_survival_%03ds.png" % roundi(SURVIVAL_SHOTS_S[shot]))
			last = Time.get_ticks_usec()  # the save isn't the game's frame
			shot += 1
	await _shoot("ride_survival_end.png")
	frames.sort()
	var pct := func(p: float) -> float: return frames[int(p * (frames.size() - 1))] if not frames.is_empty() else 0.0
	_report["survival"] = {"seconds": clock, "alive_at_most": most, "alive_at_shot": alive, "frames": frames.size(),
			"frame_ms_p50": pct.call(0.5), "frame_ms_p95": pct.call(0.95), "frame_ms_p99": pct.call(0.99), "shots": shot}
	print("survival: %s" % _report["survival"])
	_check("the survival rides on with %d alive at most" % most, shot > 0)
	ride._show_menu()
	scene.queue_free()
	await process_frame


## The scene with its game: {scene, ride, event}, or {} when the event isn't on the map.
func _ride_scene(path: String, id: String) -> Dictionary:
	var scene: Node3D = load(path).instantiate()
	get_root().add_child(scene)
	await process_frame
	await process_frame
	var ride: Node = scene.get_node("Ride")
	while ride.courses.is_empty():
		await process_frame
	for e: Dictionary in ride.events_data.events:
		if e.id == id:
			return {"scene": scene, "ride": ride, "event": e}
	_check("the event %s is on %s" % [id, path], false)
	scene.queue_free()
	return {}


func _camera(scene: Node3D, terrain: Terrain3D) -> Camera3D:
	var cam := Camera3D.new()
	cam.far = 300000.0
	scene.add_child(cam)
	cam.make_current()
	terrain.set_camera(cam)
	return cam


func _look(cam: Camera3D, eye: Vector3, at: Vector3, hfov: float) -> void:
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = hfov
	cam.look_at_from_position(eye, at)


## An eye up metres over the higher of y and the ground under it: the map's steep relief would bury it.
func _over(terrain: Terrain3D, eye: Vector3, y: float, up: float) -> Vector3:
	var ground := terrain.data.get_height(eye)
	eye.y = (maxf(y, ground) if not is_nan(ground) else y) + up
	return eye


## Terrain3D loads its regions over the first frames; heights read before that are NaN.
func _terrain_ready(terrain: Terrain3D, at: Vector3) -> void:
	for i in 600:
		await process_frame
		if not is_nan(terrain.data.get_height(at)):
			return


func _settle() -> void:
	for i in SETTLE_FRAMES:
		await process_frame


func _shoot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_root().get_viewport().get_texture().get_image().save_png(OUT + file)
	print("saved ", file)


func _longest(n: Node) -> PackedVector3Array:
	var best := PackedVector3Array()
	for l: PackedVector3Array in n.get_meta("placed", []):
		if _length(l) > _length(best):
			best = l
	return best


func _length(l: PackedVector3Array) -> float:
	var m := 0.0
	for i in l.size() - 1:
		m += l[i].distance_to(l[i + 1])
	return m


func _check(what: String, cond: bool) -> bool:
	print("  %s  %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond
	return cond
