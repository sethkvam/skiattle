# The secret buildings (scripts/secrets.gd, tasks E1, E2, E4 and E5), headless, against each one's cited figures: the
# Central Library, Suzzallo's Reading Room, the Seattle Underground and the Space Needle.
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_secrets.gd -- <save file>
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_secrets.gd -- --after-restart <save file>
# First run, for each building: reads the built floors with rays and holds them to the figures within 5 %; checks the
# doors are hidden and the run not offered; rides the autopilot in at a door, up the elevator, along the way through and
# out of the other door on skis and on the snowboard, with no wall hit and no fall (the library: in from 4th Avenue, down
# the Books Spiral and out on 5th; Suzzallo: in by the south portal, the Reading Room's length and back, down the stair
# and out of the middle portal into Red Square; the Underground, which has no elevator: down a ramp in First Avenue's
# sidewalk, along the old sidewalk one storey under it from Cherry Street to James Street and up a ramp back to the
# street; the Space Needle: into the up car at the foot of the core, up it in 41 s, a lap and a fifth round the outer
# observation deck, down the other car in 41 s and out onto the snow); and leaves the finds in the save file. The second
# run is a new process:
# the finds are still there, the doors still open, and the menu offers the runs, after the hand-picked ones; the library's
# goes on up the elevator under the game's own ride (scripts/ride.gd). On a free-ride the empty car goes back down to the
# lobby once the rider is off at the top, in no longer than its ride up, the next ride starts from it standing there, F is
# refused all the way up, and a rider in before the car is down waits for it at the door (task I6). The elevator holds the
# rider by ride.gd's lift hold; the first run's bare rider has a stand-in for it (LiftHolds).
# The save file stands in for the player's, which neither run touches, and the rest go to a scratch folder
# (tools/scratch.gd). A map without a building's inside fails: `make library`, `make suzzallo`, `make underground` and
# `make needle` build them.
extends SceneTree

const Course = preload("res://scripts/course.gd")
const Secrets = preload("res://scripts/secrets.gd")
const Rider = preload("res://scripts/rider.gd")
const Autopilot = preload("res://scripts/autopilot.gd")
const Features = preload("res://scripts/features.gd")
const Scratch = preload("res://tools/scratch.gd")

const TOLERANCE := 0.05     # the task's "within 5 %"
const RIDERS := ["ski", "snowboard"]
const ON_SPIRAL_M := 40.0   # m down the Spiral the restart's ride goes before it stops, short of a best time
const PAUSE_S := 15.0       # s of free camera in the elevator: past the time it takes to the top

var _ok := true
var _no_library := false
var _only := ""             # --only <id>: the first run checks and rides that building alone, while working on it


## Stands in for ride.gd's holds on the first run's bare rider, which has no Ride: the lift's hold switches the rider's
## physics as ride.gd's would, and the test's own switching of it counts as a hold besides the lift's, as the ride's
## free camera or count would.
class LiftHolds:
	enum Hold { LIFT }
	var rider: CharacterBody3D
	var _lift := false

	func _init(r: CharacterBody3D) -> void:
		rider = r

	func hold_rider(_kind: int, on: bool) -> void:
		_lift = on
		rider.set_physics_process(not on)

	func held_besides(_kind: int) -> bool:
		return not _lift and not rider.is_physics_processing()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := Array(OS.get_cmdline_user_args())
	var restart := args.has("--after-restart")
	args.erase("--after-restart")
	var at_only := args.find("--only")
	if at_only >= 0 and at_only + 1 < args.size():
		_only = args[at_only + 1]
		args.remove_at(at_only + 1)
		args.remove_at(at_only)
	if args.is_empty():
		print("usage: test_secrets.gd -- [--after-restart] [--only <building id>] <save file>")
		quit(2)
		return
	Scratch.saves()
	Secrets.save_path = args[0]
	if restart:
		await _after_restart()
	else:
		if FileAccess.file_exists(Secrets.save_path):
			DirAccess.remove_absolute(Secrets.save_path)
		await _first_run()
	if _no_library:
		print("no library inside on this map: make library")
		_ok = false
	print("secret buildings: %s" % ("PASS" if _ok else "FAIL"))
	quit(0 if _ok else 1)


## A row of the run picker's list: a run's own button, ahead of its Trick variant, or a bus's.
## A run's button, from its row; null for a bus's fold of events (L4).
func _run_button_of(row: Node) -> Button:
	return row.get_child(0) if row is HBoxContainer else row as Button


func _first_run() -> void:
	var t0 := Time.get_ticks_msec()
	var scene: Node3D = load("res://seattle.tscn").instantiate()
	var ride := scene.get_node_or_null("Ride")
	if ride:
		scene.remove_child(ride)
		ride.free()
	get_root().add_child(scene)
	var secrets: Node3D = scene.get_node_or_null(Secrets.NODE)
	if secrets == null:
		_no_library = true
		return
	_all_built(secrets)
	var terrain: Terrain3D = scene.get_node("Terrain3D")
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.current = true
	terrain.set_camera(cam)
	cam.global_position = secrets.course_of(secrets.buildings[0]).point_at(0.0) + Vector3.UP * 2.0
	var rider: CharacterBody3D = Rider.new()
	rider.profile = load("res://riders/ski.tres")
	scene.add_child(rider)
	var trees := scene.get_node_or_null("TreeCollision")
	if trees:
		trees.target = rider
	secrets.rider = rider
	secrets.holds = LiftHolds.new(rider)
	rider.visible = false
	for i in 30:
		await physics_frame
	print("scene loaded in %.1fs" % [(Time.get_ticks_msec() - t0) / 1000.0])
	var shut := true
	for b in secrets.buildings:
		for i in b.doors.size():
			shut = shut and not secrets.is_found(b.id) and _pane(secrets, b, i).visible
	_check("not found yet: no save, no run on offer, every door shut", shut and secrets.found_courses().is_empty())
	var saw_find := {}
	secrets.found.connect(func(id): saw_find[id] = saw_find.get(id, 0) + 1)
	for b in secrets.buildings:
		if _only != "" and b.id != _only:
			continue
		print("%s:" % b.name)
		var street: Vector3 = secrets.course_of(b).point_at(0.0) + Vector3.UP * 2.0
		cam.global_position = street
		for i in 30:  # the terrain's collision round it
			await physics_frame
		var door: Vector3 = Secrets._v(b.doors[0].at)
		var away: Vector3 = (street - door).normalized()  # out the way the run comes in
		cam.global_position = door + away * 5.0
		await physics_frame
		await physics_frame
		var opened: bool = not _pane(secrets, b, 0).visible
		cam.global_position = door + away * 20.0
		await physics_frame
		await physics_frame
		_check("the door slides open for someone 5 m off and shuts again", opened and _pane(secrets, b, 0).visible)
		if b.id == "central_library":
			_figures(scene, secrets, b, terrain)
		elif b.id == "suzzallo":
			_figures_suzzallo(scene, b)
		elif b.id == "space_needle":
			_figures_needle(scene, b)
		await _outside_whole(scene, secrets, b, terrain, cam)
		if b.id == "underground":  # after _outside_whole: the camera there loaded the terrain's collision round it
			await _figures_underground(scene, secrets, b, terrain, cam)
		await _walls_hold(b, rider)
		for name in RIDERS:
			rider.profile = load("res://riders/%s.tres" % name)
			await _ride(scene, secrets, b, rider, cam, trees, name)
	var saved := FileAccess.get_file_as_string(Secrets.save_path) if FileAccess.file_exists(Secrets.save_path) else ""
	var open := true
	if _only != "":
		print("(--only %s: not every building ridden, so no check of them all)" % _only)
		return
	for b in secrets.buildings:
		_check("%s: the find fired once (%d), and is in the save file (%s)" % [b.name, saw_find.get(b.id, 0), Secrets.save_path],
				saw_find.get(b.id, 0) == 1 and saved.contains(b.id))
		for i in b.doors.size():
			open = open and not _pane(secrets, b, i).visible
		open = open and _sign(secrets, b).visible
	_check("found: every run on offer (%d) and every door open, named" % secrets.found_courses().size(),
			secrets.found_courses().size() == secrets.buildings.size() and open)


## Every building game/secrets.json lists has its inside built: Secrets.attach() leaves out one whose glb is missing, so a
## map that lost one would otherwise pass with it unchecked.
func _all_built(secrets: Node3D) -> void:
	var listed: Array = JSON.parse_string(FileAccess.get_file_as_string(Secrets.DATA)).buildings
	var have: Array = secrets.buildings.map(func(b): return b.id)
	for b in listed:
		_check("%s's inside is built (%s)" % [b.name, b.glb], have.has(b.id))


func _after_restart() -> void:
	var scene: Node3D = load("res://seattle.tscn").instantiate()
	get_root().add_child(scene)
	var secrets: Node3D = scene.get_node_or_null(Secrets.NODE)
	if secrets == null:
		_no_library = true
		return
	_all_built(secrets)
	for i in 10:
		await physics_frame
	var ride: Node = scene.get_node("Ride")
	var runs := []
	var lib := {}
	for b in secrets.buildings:
		if b.id == "central_library":
			lib = b
		var open := true
		for i in b.doors.size():
			open = open and not _pane(secrets, b, i).visible
		_check("after a restart: %s still found, its doors open (%d) and named" % [b.name, b.doors.size()], secrets.is_found(b.id)
				and open and _sign(secrets, b).visible)
		var run = null
		for c in ride.courses:
			if c.name == b.run:
				run = c
		_check("after a restart: its run is in the menu's courses, with a button", run != null and run.kind == "secret"
				and _menu_has(ride, b.run))
		if run == null:
			return
		runs.append(run)
	var n_picked := 0
	for c in ride.courses:
		if c.kind == "hand-picked":
			n_picked += 1
	_check("after a restart: they come after the %d hand-picked runs, in order" % n_picked,
			ride.courses.slice(n_picked, n_picked + runs.size()) == runs)
	_check("a survival leaves them out", runs.all(func(r): return not ride.open_courses().has(r))
			and ride.open_courses().size() == ride.courses.size() - runs.size())
	for b in secrets.buildings:
		await _find_from_the_menu(ride, secrets, b)
	if lib.is_empty():
		_check("the Central Library is on the map", false)
		return
	var b: Dictionary = lib
	await _free_ride_up(ride, secrets, b)
	var run = null
	for c in ride.courses:
		if c.name == b.run:
			run = c
	# The game's own ride, not the test's: on the keys' place, with the autopilot, past the elevator.
	ride.start_run(run)
	for i in int(ride.COUNT_S * 60.0) + 5:
		await physics_frame
	ride.toggle_autopilot()
	var spiral: float = float(b.s.spiral_head) + ON_SPIRAL_M
	var frames := 0
	var waited := 0
	while not secrets.lifting() and waited < 60 * 60:
		await physics_frame
		waited += 1
	_check("under the game's ride: into the elevator in %.0f s" % (waited / 60.0), secrets.lifting())
	await _pause_in_the_elevator(ride, secrets, b)
	while ride.s < spiral and frames < 60 * 120 and ride.state == ride.State.RIDE:
		await physics_frame
		frames += 1
	_check("under the game's ride: %.0f m along in %.0f s, on the Spiral at y %.1f" % [ride.s, frames / 60.0, ride.rider.global_position.y],
			ride.s >= spiral and ride.rider.global_position.y > float(b.levels.foot_y))
	_check("under the game's ride: no reset, no wall hit", ride.respawns == 0 and ride.rider.impacts.is_empty())
	ride.show_menu()
	await physics_frame


## The way to the library until R2's free-ride: fly the camera from the run picker in through a door. The list
## on the screen takes the run there and then.
func _find_from_the_menu(ride: Node, secrets: Node3D, b: Dictionary) -> void:
	secrets.finds.erase(b.id)
	ride.RideSetup.list_secrets(ride)
	_check("%s not found: the picker doesn't list it" % b.name, not _menu_has(ride, b.run))
	ride.free_cam.global_position = Secrets._v(b.doors[0].find)
	await physics_frame
	await physics_frame
	_check("  the camera through the door finds it", secrets.is_found(b.id))
	_check("  the picker on the screen lists it at once", _menu_has(ride, b.run))


func _menu_has(ride: Node, run: String) -> bool:
	for child in ride.picker.menu_list.get_children():
		if _run_button_of(child) and _run_button_of(child).text.contains(run):
			return true
	return false


## The free camera, part way up: the rider stays in the car, past when the car would have reached the top, and goes
## on up when the ride does.
func _pause_in_the_elevator(ride: Node, secrets: Node3D, b: Dictionary) -> void:
	for i in 120:
		await physics_frame
	ride.toggle_free()
	var y: float = ride.rider.global_position.y
	var p0: Vector3 = ride.rider.global_position
	for i in int(PAUSE_S * 60.0):
		await physics_frame
	var drift: float = ride.rider.global_position.distance_to(p0)
	_check("free camera in the elevator: the rider waits, %.2f m in %.0f s at y %.1f, physics off" % [drift, PAUSE_S, y],
			drift < 0.01 and secrets.lifting() and not ride.rider.is_physics_processing())
	_check("  held by the lift's hold and the free camera's, nothing else", ride._held.size() == 2 and ride.is_held(ride.Hold.LIFT)
			and ride.is_held(ride.Hold.FREE_CAM))
	ride.toggle_free()
	_check("  back from it: the lift's hold alone, physics still off", ride._held.keys() == [ride.Hold.LIFT] and not ride.rider.is_physics_processing())
	var n := 0
	while secrets.lifting() and n < 60 * 30:
		await physics_frame
		n += 1
	_check("back from it: up and out at the top, y %.1f, nothing held and physics on" % ride.rider.global_position.y, not secrets.lifting()
			and absf(ride.rider.global_position.y - float(b.levels.head_y)) < 0.5 and ride._held.is_empty() and ride.rider.is_physics_processing())


## Up the elevator on a free-ride, three times (task I6, the owner's calls of 2026-11-08). The car stands at the lobby when
## the rider rides in; once the rider is off at the top it goes back down, in no longer than the ride up took; and the
## second ride starts from it standing there. F on the way up is refused, and the ride goes on to the top. The third ride
## comes in 3 s after the second is off, with the car part way down: the rider waits at the door, held, till the car
## stands at the lobby, and only then goes up, rather than riding on into the open shaft.
func _free_ride_up(ride: Node, secrets: Node3D, b: Dictionary) -> void:
	var l: Dictionary = secrets._lifts.filter(func(x): return x.id == b.id)[0]
	var course = secrets.course_of(b)
	var lift_s := float(b.s.lift)
	var from: Vector3 = course.start_at(lift_s - 5.0)  # over the floor, as a course's points are over the snow
	var into: Vector3 = (l.at - from) * Vector3(1.0, 0.0, 1.0)
	ride.free_ride_mode.start_free_ride(from, into)
	while ride.state != ride.State.RIDE:
		await physics_frame
	var waited := 0
	while l.car.position.y > 0.001 and waited < 60 * 30:  # a car left up by an earlier ride, on its way down
		await physics_frame
		waited += 1
	var up_was := 0
	for ride_i in 3:
		var at_lobby: float = l.car.position.y
		ride.rider.place(from, into.normalized())
		ride.rider.velocity = into.normalized() * 3.0
		var n := 0
		while not secrets.lifting() and n < 60 * 5:
			await physics_frame
			n += 1
		var step_in_y: float = l.car.position.y
		if ride_i < 2:
			_check("free-ride %d: into the car in %.1f s, the car standing at the lobby (%.2f m up before, %.2f m as it stepped in)" % [
					ride_i + 1, n / 60.0, at_lobby, step_in_y], secrets.lifting() and absf(step_in_y) < 0.01 and absf(at_lobby) < 0.01)
		else:
			var door: Vector3 = ride.rider.global_position
			var strayed := 0.0
			var wait := 0
			while l.car.position.y > 0.001 and wait < 60 * 30:
				await physics_frame
				wait += 1
				strayed = maxf(strayed, ride.rider.global_position.distance_to(door))
			_check("free-ride 3: in 3 s after ride 2 is off, the car %.1f m up and coming down: held at the door (moved %.3f m) for %.1f s till it stood at the lobby, %.1f s after the top, in no longer than ride 2's %.1f s up" % [
					step_in_y, strayed, wait / 60.0, (180 + n + wait) / 60.0, up_was / 60.0], secrets.lifting() and step_in_y > 1.0
					and step_in_y < float(l.to.y - l.at.y) - 1.0 and strayed < 0.01 and l.car.position.y <= 0.001 and 180 + n + wait <= up_was)
		var up := 0
		while secrets.lifting() and up < 60 * 30:
			await physics_frame
			up += 1
			if ride_i == 1 and up == 60:
				_key(KEY_F)
				await process_frame
				await process_frame
				var refused: bool = not ride.on_foot and secrets.lifting() and ride.rider.visible
				_check("free-ride 2: F 1 s up is refused (%s), the rider still in the car" % ride.hud.trick_text, refused
						and ride.hud.trick_text.contains("elevator"))
		var top_y: float = ride.rider.global_position.y
		_check("free-ride %d: up and out at the top in %.1f s, y %.1f" % [ride_i + 1, up / 60.0, top_y], not secrets.lifting()
				and absf(top_y - float(b.levels.head_y)) < 0.5 and not ride.on_foot)
		up_was = up
		if ride_i == 1:  # the third comes in before the car is down
			for i in 180:
				await physics_frame
			continue
		var down := 0
		while l.car.position.y > 0.001 and down < 60 * 60:
			await physics_frame
			down += 1
		_check("free-ride %d: the empty car back at the lobby in %.1f s, in no longer than its %.1f s up" % [ride_i + 1, down / 60.0, up / 60.0],
				l.car.position.y <= 0.001 and down <= up)
	ride.show_menu()
	await physics_frame


## A key pressed and let go.
func _key(k: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = true
	Input.parse_input_event(e)
	var released := e.duplicate()
	released.pressed = false
	Input.parse_input_event(released)


## Reads the floors the rider stands on back from the collision, and holds each to its figure.
func _figures(scene: Node3D, secrets: Node3D, b: Dictionary, terrain: Terrain3D) -> void:
	var space := scene.get_world_3d().direct_space_state
	var course = secrets.course_of(b)
	var f := {}
	for x in b.figures:
		f[x.what] = x
	# The tiers one over another: rays down through the Spiral at one plan point.
	var probe: Vector3 = Secrets._v(b.probes.tiers)
	var tiers := []
	var from := probe.y
	for i in 6:
		var hit := _down(space, Vector3(probe.x, from, probe.z), 8.0)
		if hit.is_empty():
			break
		tiers.append(hit.position.y)
		from = hit.position.y - 0.5
	var foot_tier: float = float(b.levels.foot_y)
	var rises := []
	for i in tiers.size() - 1:
		if tiers[i + 1] >= foot_tier - 0.5:
			rises.append(tiers[i] - tiers[i + 1])
	print("  tiers read at one point: %s" % str(tiers))
	_check("the Spiral's tiers stack (%d rises at one point)" % rises.size(), rises.size() == 3)
	for r in rises:
		_figure(f, "A level of the Spiral, m", r)
	var at_foot: Vector3 = course.point_at(float(b.s.spiral_foot) - 1.0)
	var foot := _down(space, at_foot + Vector3.UP * 0.5, 3.0)
	var hall_p: Vector3 = Secrets._v(b.probes.living_room)
	var hall_floor := _down(space, hall_p, 3.0)
	var hall_ceiling: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(hall_p, hall_p + Vector3.UP * 30.0, 1))
	_check("the rays find the Living Room and the Spiral's foot", not (foot.is_empty() or hall_floor.is_empty() or hall_ceiling.is_empty()))
	if foot.is_empty() or hall_floor.is_empty() or hall_ceiling.is_empty():
		return
	_figure(f, "Level 3 to the Spiral's foot, m", foot.position.y - hall_floor.position.y)
	_figure(f, "The Living Room's height, m", hall_ceiling.position.y - hall_floor.position.y)
	var s0: float = b.s.spiral_head
	var s1: float = b.s.spiral_foot
	_figure(f, "The Spiral's length, m", s1 - s0)
	# Its pitch on the line, read from the floor in 1 m steps, in the aisles between the flat tiers.
	var pitched := []
	var last := INF
	var t := s0 + 6.0
	var steepest := 0.0
	var climbs := 0
	var aisle_m := 0.0
	while t < s1:
		var hit := _down(space, course.point_at(t) + Vector3.UP * 0.5, 3.0)
		if not hit.is_empty():
			if last < INF:
				var deg := rad_to_deg(atan(last - hit.position.y))
				if deg < -0.1:
					climbs += 1
				if deg > 0.5:
					aisle_m += 1.0
				steepest = maxf(steepest, deg)
				if deg > 1.5:
					pitched.append(deg)
			last = hit.position.y
		t += 1.0
	pitched.sort()
	_check("the rays read the aisles (%d of them, %.0f m of aisle)" % [pitched.size(), aisle_m], pitched.size() > 100)
	_check("it never climbs on the way down (%d)" % climbs, climbs == 0)
	if not pitched.is_empty():
		_figure(f, "The Spiral's pitch on its aisles, degrees", pitched[pitched.size() / 2])
		_figure(f, "The Spiral's pitch on its aisles, degrees", steepest)
	# The stretch's effect: the floors that hold their true height from each other, and the hill between the doors.
	var l1: float = b.levels.l1_y
	var l3: float = b.levels.l3_y
	var true_gap: float = 58.3 - float(b.levels.get("l1_z", 48.38))
	print("  the stretch: Level 1 to Level 3 is %.1f m in the engine, %.1f m in life; the %.1f m more is the elevator's shaft" % [l3 - l1, true_gap, l3 - l1 - true_gap])
	# Level 1's floor is the floor: nothing of the hill stands in the lobby.
	var door: Vector3 = Secrets._v(b.lift.at)
	var lobby_ok := true
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			var p: Vector3 = door.lerp(course.point_at(float(b.s.lift) - 14.0), 0.5) + Vector3(dx, 2.0, dz)
			var hit := _down(space, p, 4.0)
			if hit.is_empty() or absf(hit.position.y - l1) > 0.02:
				lobby_ok = false
	_check("the hill is out of the lobby: rays down stop on its floor", lobby_ok)
	_check("the terrain has its hole there", is_nan(terrain.data.get_height(door)))
	_passage(space, b)


## The 4th Avenue passage, from the lobby to the door, is clear of the hill (task E3): rays down on a grid at most 1 m
## apart each meet Level 1's floor, and rays up from 0.1 m over it each meet the passage's ceiling. The grid keeps 0.1 m
## in from the walls, where a ray along a wall's face would meet it edge-on. The step of snow starts at the passage's
## end at the floor's height, so the floor is all a ray down meets.
func _passage(space: PhysicsDirectSpaceState3D, b: Dictionary) -> void:
	var p: Dictionary = b.probes.passage
	var o: Vector3 = Secrets._v(p.from)
	var ua: Vector3 = Secrets._v(p.a)
	var ub: Vector3 = Secrets._v(p.b)
	var l1: float = b.levels.l1_y
	var top: float = p.ceiling_y
	var inset := 0.1
	var n_a := ceili(float(p.m[0]) - 2.0 * inset) + 1
	var n_b := ceili(float(p.m[1]) - 2.0 * inset) + 1
	var floors := 0
	var ceilings := 0
	var worst_floor := 0.0
	var worst_ceiling := 0.0
	var least := INF
	for i in n_a:
		for j in n_b:
			var at := o + ua * lerpf(inset, float(p.m[0]) - inset, i / float(n_a - 1)) \
					+ ub * lerpf(inset, float(p.m[1]) - inset, j / float(n_b - 1))
			var down := _down(space, Vector3(at.x, top - 0.1, at.z), top - l1 + 0.4)
			var up: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(at.x, l1 + 0.1, at.z),
					Vector3(at.x, top + 1.0, at.z), 1))
			var fy: float = -INF if down.is_empty() else down.position.y
			var cy: float = INF if up.is_empty() else up.position.y
			floors += int(absf(fy - l1) <= 0.02)
			ceilings += int(absf(cy - top) <= 0.05)
			worst_floor = maxf(worst_floor, absf(fy - l1))
			worst_ceiling = maxf(worst_ceiling, absf(cy - top))
			least = minf(least, cy - fy)
	var n := n_a * n_b
	_check("the hill is out of the 4th Avenue passage: %d of %d rays down %.2f m apart meet its floor within 0.02 m (worst %.3f m)" % [
			floors, n, maxf((float(p.m[0]) - 2.0 * inset) / (n_a - 1), (float(p.m[1]) - 2.0 * inset) / (n_b - 1)), worst_floor], floors == n)
	_check("  and %d of %d rays up meet its ceiling at %.2f m within 0.05 m (worst %.3f m); the least clearance %.3f m" % [
			ceilings, n, top - l1, worst_ceiling, least], ceilings == n)


## Suzzallo's Reading Room against UW Libraries' figures, read back from the collision with rays: its length and width
## across its middle, its height from the floor to the vault's crown, its floor over the entrance's, and the stair's drop
## from the stair hall to the middle portal, which the Grand Staircase makes from the third floor to the first. The floor's
## height is the build's own reading of the facade, so its check can't fail; the room's three are measured against a source.
func _figures_suzzallo(scene: Node3D, b: Dictionary) -> void:
	var space := scene.get_world_3d().direct_space_state
	var f := {}
	for x in b.figures:
		f[x.what] = x
	var p: Dictionary = b.probes
	var mid: Vector3 = Secrets._v(p.room)
	var ua: Vector3 = Secrets._v(p.a)
	var ub: Vector3 = Secrets._v(p.b)
	var n := _ray(space, mid, ub, 80.0)
	var s := _ray(space, mid, -ub, 80.0)
	var w := _ray(space, mid, ua, 30.0)
	var e := _ray(space, mid, -ua, 30.0)
	var floor_hit := _down(space, mid, 3.0)
	var crown := _ray(space, mid, Vector3.UP, 40.0)
	var entrance := _down(space, Secrets._v(p.entrance), 3.0)
	var top := _down(space, Secrets._v(p.ramp[0]), 3.0)
	var foot := _down(space, Secrets._v(p.ramp[1]), 3.0)
	var all := [n, s, w, e, floor_hit, crown, entrance, top, foot]
	_check("the rays find the Reading Room's walls, floor and vault, the entrance and the stair", all.all(func(h): return not h.is_empty()))
	if all.any(func(h): return h.is_empty()):
		return
	_figure(f, "The Reading Room's length, m", _flat(n.position - s.position))
	_figure(f, "The Reading Room's width, m", _flat(w.position - e.position))
	_figure(f, "The Reading Room's height, m", crown.position.y - floor_hit.position.y)
	_figure(f, "The Reading Room's floor over the entrance, m", floor_hit.position.y - entrance.position.y)
	_figure(f, "The stair's drop, the third floor to the first, m", top.position.y - foot.position.y)
	# The stretch: the floors keep their true height, and the shell, 1.45 times as tall, stands that much higher over the vault.
	# The shell's collision faces out, so it is read from above; the vault faces in, so a ray from above passes it.
	var shell := _ray(space, crown.position + Vector3.UP * 80.0, Vector3.DOWN, 79.7)
	var lv: Dictionary = b.levels
	var life: float = float(lv.ridge_z) - (float(lv.floor_z) + crown.position.y - floor_hit.position.y)
	print("  the stretch: the shell's roof stands %.1f m over the vault's crown in the engine, the lidar's ridge %.1f m over it in life (the shell %.2f times as tall)" % [
			(shell.position.y - crown.position.y) if not shell.is_empty() else -1.0, life, float(lv.shell_scale)])
	_check("  the shell's roof stands over the vault", not shell.is_empty())


## The Seattle Underground against its figures, read back from the collision with rays. At three points under the fronts,
## the street over the passage (from above) and its floor (from inside) stand one storey apart, the Pioneer Building's;
## and the terrain there is held under the floor, so the autopilot reads the floor as the snow (autopilot.gd). Its route
## runs the block between Cherry Street and James Street, with a floor under every metre of it; the route's length is
## OSM's own, so that check can't fail. The street over it stands on the terrain's own heights, the ground it replaces.
func _figures_underground(scene: Node3D, secrets: Node3D, b: Dictionary, terrain: Terrain3D, cam: Camera3D) -> void:
	var keep: Vector3 = cam.global_position
	cam.global_position = Secrets._v(b.probes.center)
	for i in 30:
		await physics_frame
	var space := scene.get_world_3d().direct_space_state
	var f := {}
	for x in b.figures:
		f[x.what] = x
	var found := 0
	var held := 0
	for p in b.probes.depth:
		var at: Vector3 = Secrets._v(p.at)
		var floor_hit := _down(space, at, 3.0)
		var slab := _ray(space, at, Vector3.UP, 6.0)
		var street := _down(space, Vector3(at.x, float(p.street_y) + 3.0, at.z), 3.5)
		if floor_hit.is_empty() or slab.is_empty() or street.is_empty():
			continue
		found += 1
		_figure(f, "The passage's depth under the street, m", street.position.y - floor_hit.position.y)
		var ground: float = terrain.data.get_height(at)
		held += int(ground < floor_hit.position.y - 0.3)
		print("    headroom %.2f m, under a slab %.2f m thick; the terrain held at y %.2f, the floor at %.2f" % [
				slab.position.y - floor_hit.position.y, street.position.y - slab.position.y, ground, floor_hit.position.y])
	_check("the rays find the street, the slab and the floor at all %d points" % b.probes.depth.size(), found == b.probes.depth.size())
	_check("  the terrain is held under the floor at each (%d)" % held, held == b.probes.depth.size())
	var course = secrets.course_of(b)
	var s0: float = b.s.cherry
	var s1: float = b.s.james
	var gaps := 0
	var t := s0
	while t <= s1:
		var q: Vector3 = course.point_at(t)
		var hit := _down(space, q + Vector3.UP * 0.5, 2.0)
		gaps += int(hit.is_empty() or absf(hit.position.y - (q.y - 1.0)) > 0.1)
		t += 1.0
	_check("its route: a floor under every metre from Cherry Street to James Street (%d gaps)" % gaps, gaps == 0)
	_figure(f, "Its route along First Avenue, Cherry Street to James Street, m", s1 - s0)
	var lv: Dictionary = b.levels
	print("  the stretch: at Doc Maynard's the street is %.2f m up in the engine and %.2f m in life; the floor is %.2f m under the engine's street, and the old sidewalk through engine_y would be %.2f m under it" % [
			float(lv.maynard_street_y), float(lv.maynard_street_z), float(lv.maynard_street_y) - float(lv.maynard_floor_y),
			float(lv.maynard_street_y) - float(lv.stretched_floor_y)])
	var off := 0
	var worst := 0.0
	for q in b.probes.street:
		var p: Vector3 = Secrets._v(q)
		var hit := _down(space, p + Vector3.UP * 3.0, 4.0)
		var d: float = INF if hit.is_empty() else absf(hit.position.y - p.y)
		worst = maxf(worst, d)
		off += int(d > 0.03)
	_check("the street over it stands on the terrain's own heights: %d of %d rays down meet it within 0.03 m (worst %.3f m)" % [
			b.probes.street.size() - off, b.probes.street.size(), worst], off == 0)
	cam.global_position = keep
	for i in 30:
		await physics_frame


## The Space Needle against its figures, read back from the collision with rays: the deck's floor over the ground, with
## the tower stretch undone (the shell stands twice as tall, and the deck where its top house is); the outer deck's glass,
## its panels' width from the ring they close round, read where they stand on the deck from two heights (they lean out),
## and their height, from the highest ray that meets them; and the top house's width, across the lidar's lathe. The deck's
## height and the glass are the build's own figures, so those checks can't fail; the top house's width is the lidar's,
## measured against the source. The rides' times are held to theirs as they are ridden (_ride()).
func _figures_needle(scene: Node3D, b: Dictionary) -> void:
	var space := scene.get_world_3d().direct_space_state
	var f := {}
	for x in b.figures:
		f[x.what] = x
	var p: Dictionary = b.probes
	var lv: Dictionary = b.levels
	var axis: Vector3 = Secrets._v(p.center)
	var on_deck: Vector3 = Secrets._v(p.deck)
	var deck := _down(space, on_deck, 3.0)
	var ceiling := _ray(space, on_deck, Vector3.UP, 4.0)
	var g: Dictionary = p.glass
	var from: Vector3 = Secrets._v(g.from)
	var out: Vector3 = Secrets._v(g.to)
	var h0: float = g.heights[0]
	var h1: float = g.heights[1]
	var at0 := _ray(space, from + Vector3.UP * h0, out, 4.5)
	var at1 := _ray(space, from + Vector3.UP * h1, out, 4.5)
	var e0: Vector3 = Secrets._v(p.top_house.from[0])
	var e1: Vector3 = Secrets._v(p.top_house.from[1])
	var w0 := _ray(space, e0, (e1 - e0).normalized(), 25.0)
	var w1 := _ray(space, e1, (e0 - e1).normalized(), 25.0)
	var all := [deck, ceiling, at0, at1, w0, w1]
	_check("the rays find the deck, its ceiling, the glass and the top house", all.all(func(h): return not h.is_empty()))
	if all.any(func(h): return h.is_empty()):
		return
	var over: float = deck.position.y - float(lv.ground_y)
	_figure(f, "The deck's height over the ground, in life, m", over / float(lv.shell_scale))
	var r0 := _flat(at0.position - axis)
	var r1 := _flat(at1.position - axis)
	var foot := r0 - h0 * (r1 - r0) / (h1 - h0)
	_figure(f, "A glass panel of the outer deck, wide, m", 2.0 * foot * tan(PI / float(g.panels)))
	var top := 0.0
	var h := 3.0
	while h < 3.6:
		if not _ray(space, from + Vector3.UP * h, out, 4.5).is_empty():
			top = h
		h += 0.005
	_figure(f, "A glass panel of the outer deck, tall, m", top)
	_figure(f, "The top house's width, m", _flat(w0.position - w1.position))
	print("    the glass leans out %.1f degrees; the ceiling %.2f m over the deck" % [rad_to_deg(atan((r1 - r0) / (h1 - h0))),
			ceiling.position.y - deck.position.y])
	var up: Dictionary = Secrets.lifts_of(b)[0]
	var shaft: float = Secrets._v(up.to).y - Secrets._v(up.at).y
	print("  the stretch: the deck stands %.1f m over the engine's ground at the Needle's foot and %.1f m in life (the shell %.1f times as tall); the cars ride %.1f m in %.0f s at %.2f m/s, where 800 ft a minute is %.2f m/s and 10 mph %.2f m/s" % [
			over, over / float(lv.shell_scale), float(lv.shell_scale), shaft, float(f["The ride up, s"]["true"]), float(up.speed_ms),
			float(lv.lift_fpm_ms), float(lv.lift_mph_ms)])


func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3, reach: float) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * reach, 1))


static func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


func _figure(f: Dictionary, what: String, built: float) -> void:
	var fig: Dictionary = f[what]
	var want: float = fig["true"]
	_check("%s: built %.2f, cited %.2f (%s), %+.1f %%" % [what, built, want, fig.source, 100.0 * (built - want) / want],
			absf(built - want) <= TOLERANCE * want)


func _down(space: PhysicsDirectSpaceState3D, from: Vector3, reach: float) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * reach, 1))


## The holes stay indoors: the ground just outside every street-level wall still has its terrain and its collision.
## And the cut reaches the drawn terrain, not only the collision (task E3): the rays read the collision, which secrets.gd
## rebuilds from the height and control maps itself, while a display draws Terrain3D's copies of them on the GPU. Terrain3D
## (1.0.2) signals each region it sends there, height_maps_changed or control_maps_changed, so each map the building
## changes must go for every region it changes it in. Cutting again changes nothing: the holes are holes, the vertices low.
func _outside_whole(scene: Node3D, secrets: Node3D, b: Dictionary, terrain: Terrain3D, cam: Camera3D) -> void:
	var low: Array = b.get("lowered", [])
	var want := {"height": {}, "control": {}}
	for v in low:
		want.height[terrain.data.get_region_location(Vector3(v[0], 0.0, v[1]))] = true
	for h in b.holes:
		want.control[terrain.data.get_region_location(Vector3(h[0], 0.0, h[1]))] = true
	var sent := {"height": 0, "control": 0}
	var on_height := func(): sent.height += 1
	var on_control := func(): sent.control += 1
	terrain.data.height_maps_changed.connect(on_height)
	terrain.data.control_maps_changed.connect(on_control)
	var t0 := Time.get_ticks_usec()
	secrets._cut_terrain(terrain, b.holes, low)
	print("  %d terrain holes cut, %d vertices held down and the collision rebuilt in %.1f ms" % [b.holes.size(),
			low.size(), (Time.get_ticks_usec() - t0) / 1000.0])
	terrain.data.height_maps_changed.disconnect(on_height)
	terrain.data.control_maps_changed.disconnect(on_control)
	if not (low.is_empty() and b.holes.is_empty()):
		_check("the cut reaches the drawn terrain: its height map sent for %d of %d regions, its control map for %d of %d" % [
				sent.height, want.height.size(), sent.control, want.control.size()],
				sent.height >= want.height.size() and sent.control >= want.control.size())
	var keep: Vector3 = cam.global_position
	# The block's within the terrain's collision radius of here.
	var lifts: Array = Secrets.lifts_of(b)
	cam.global_position = Secrets._v(lifts[0].at) if not lifts.is_empty() else Secrets._v(b.probes.center)
	for i in 30:
		await physics_frame
	var space := scene.get_world_3d().direct_space_state
	var holes := 0
	var misses := 0
	for q in b.probes.outside:
		var p: Vector3 = Secrets._v(q)
		var h: float = terrain.data.get_height(p)
		if is_nan(h):
			holes += 1
			continue
		if _down(space, Vector3(p.x, h + 1.0, p.z), 2.0).is_empty():
			misses += 1
	_check("no hole outside the walls: %d points of ground, %d off the height map, %d off the collision" % [b.probes.outside.size(), holes, misses],
			holes == 0 and misses == 0)
	cam.global_position = keep
	for i in 30:
		await physics_frame


## Nothing in the line's way shows that a wall is there, so ride straight at some. A wall that faced the wrong way,
## or a gap, would let the rider through into the shell.
func _walls_hold(b: Dictionary, rider: CharacterBody3D) -> void:
	rider.visible = true
	rider.set_physics_process(true)  # the last building's ride left it off
	for w in b.probes.walls:
		var at: Vector3 = Secrets._v(w.at)
		var to: Vector3 = Secrets._v(w.to)
		rider.place(at, to)
		rider.velocity = to * 5.0
		var floored := false
		var went := -INF
		for i in 150:  # 2.5 s: time to reach the furthest of them at 5 m/s
			await physics_frame
			floored = floored or rider.is_on_floor()
			# The furthest it got, not where it ended: a wall hands back up to 1 m/s, by where in a tick the body met it (T4).
			went = maxf(went, (rider.global_position - at).dot(to))
		var stands: float = float(w.m) - Rider.RADIUS
		_check("%s holds: the rider got %.2f m on, the wall %.2f m off" % [w.what, went, stands + Rider.RADIUS],
				floored and absf(went - stands) < 0.2 and rider.velocity.dot(to) < 0.5)
	rider.visible = false
	rider.set_physics_process(false)


## Rides the whole run under the game's physics: finished, in order, with nothing hit.
func _ride(scene: Node3D, secrets: Node3D, b: Dictionary, rider: CharacterBody3D, cam: Camera3D, trees: Node, who: String) -> void:
	var t_wall := Time.get_ticks_msec()
	var course = secrets.course_of(b)
	var start: Vector3 = course.point_at(0.0)
	Features.set_course(scene, course.name)
	rider.visible = true
	rider.set_physics_process(false)
	rider.place(course.start_at(0.0), course.direction_at(3.0))
	cam.global_position = start + Vector3.UP * 2.0
	if trees:
		trees.fill_now()
	for i in 30:
		await physics_frame
	var bot = Autopilot.new(course)
	rider.driver = bot
	rider.set_physics_process(true)
	var dt := 1.0 / Engine.physics_ticks_per_second
	var t := 0.0
	var s := 0.0
	var top := 0.0
	var went_up := false
	var rides := []         # s each elevator took, from stepping in to being let out
	var in_lift := -1.0
	var inside := false
	var longest_still := 0.0
	var still := 0.0
	var max_off := 0.0
	var off_at := 0.0       # s where it was furthest off
	var marks := {}
	var keys := []  # the run's marks, in order: the elevator, the way through, the door out
	for key in b.s:
		if key != "length":
			keys.append(key)
	keys.sort_custom(func(x, y): return float(b.s[x]) < float(b.s[y]))
	var low := INF
	for q in course.points:
		low = minf(low, q.y)
	var last := rider.global_position
	var result := "timeout"
	while t < course.length / 2.0 + 180.0:
		await physics_frame
		t += dt
		cam.global_position = rider.global_position + Vector3.UP * 2.0
		if secrets.lifting():
			went_up = true
			if in_lift < 0.0:
				in_lift = t
			last = rider.global_position
			continue
		if in_lift >= 0.0:
			rides.append(t - in_lift)
			in_lift = -1.0
		var at: Dictionary = course.locate(rider.global_position, s)
		s = at.s
		if at.dist > max_off:
			max_off = at.dist
			off_at = s
		top = maxf(top, rider.velocity.length())
		still = still + dt if rider.global_position.distance_to(last) < 0.6 * dt else 0.0
		longest_still = maxf(longest_still, still)
		last = rider.global_position
		for key in keys:
			if not marks.has(key) and s >= float(b.s[key]) - 0.5:
				marks[key] = t
		if course.finished(s):
			result = "finished"
			break
		if still > 10.0:
			result = "stuck at %.0f m" % s
			break
		if at.dist > 40.0 or rider.global_position.y < low - Course.OFF_MAP_M:
			result = "off the line at %.0f m" % s
			break
	rider.set_physics_process(false)
	rider.driver = null
	for h in rider.impacts:
		print("    hit at %.0f m: -%.1f m/s on %s, normal %s, at %s" % [course.locate(h.pos).s, h.loss, h.collider, h.normal, h.pos])
	for c in rider.crashes:
		print("    fell at %.0f m: %s" % [course.locate(c.pos).s, c.why])
	var passed := ", ".join(keys.map(func(k): return "%s at %.1f s" % [k, marks.get(k, -1.0)]))
	print("  %s: %s in %.1f s (%.2f km; %s), top %.1f m/s, off the line %.1f m at %.0f m, still %.1f s [%.1f s]" % [
			who, result, t, course.length / 1000.0, passed, top, max_off, off_at, longest_still, (Time.get_ticks_msec() - t_wall) / 1000.0])
	var n_lifts: int = Secrets.lifts_of(b).size()  # the Underground has no elevator, the Needle two
	_check("%s: in the door, %spast every mark (%d of %d) and out" % [who, "by %d elevator ride(s), " % rides.size() if n_lifts > 0 else "",
			marks.size(), keys.size()], result == "finished" and went_up == (n_lifts > 0) and rides.size() == n_lifts
			and marks.size() == keys.size())
	if b.id == "space_needle" and rides.size() == 2:
		var f := {}
		for x in b.figures:
			f[x.what] = x
		_figure(f, "The ride up, s", rides[0])
		_figure(f, "The ride down, s", rides[1])
	_check("%s: no wall hit (%d) and no fall (%d)" % [who, rider.impacts.size(), rider.crashes.size()],
			rider.impacts.is_empty() and rider.crashes.is_empty())
	var fy: float = rider.global_position.y
	var end_y: float = course.point_at(course.length).y - Course.LINE_OVER_M  # line points sit LINE_OVER_M over the floor
	_check("%s: out on the street (y %.1f, the line's end %.1f)" % [who, fy, end_y], absf(fy - end_y) < 3.0)
	rider.visible = false


func _pane(secrets: Node3D, b: Dictionary, i: int) -> Node3D:
	return secrets._inside[b.id].find_child(b.doors[i].node, true, false)


func _sign(secrets: Node3D, b: Dictionary) -> Node3D:
	return secrets._inside[b.id].get_node("Sign")


func _check(what: String, cond: bool) -> void:
	print("  %s: %s" % [what, "ok" if cond else "FAIL"])
	_ok = _ok and cond
