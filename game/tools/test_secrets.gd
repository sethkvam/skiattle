# The secret buildings (scripts/secrets.gd, task E1), headless, against the Central Library's cited figures.
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_secrets.gd -- <save file>
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_secrets.gd -- --after-restart <save file>
# First run: reads the built floors with rays and holds them to the figures within 5 %; checks the doors are
# hidden and the run not offered; rides the autopilot in the 4th Avenue door, up the elevator, down the Books
# Spiral and out of the 5th Avenue door on skis and on the snowboard, with no wall hit and no fall; and leaves
# the find in the save file. The second run is a new process: the find is still there, the door still open, and
# the menu offers the run, which goes on up the elevator under the game's own ride (scripts/ride.gd). On a free-ride
# the empty car goes back down to the lobby once the rider is off at the top, in no longer than its ride up, the next
# ride starts from it standing there, F is refused all the way up, and a rider in before the car is down waits for it at
# the door (task I6). The elevator holds the rider by ride.gd's lift hold; the first run's bare rider has a stand-in
# for it (LiftHolds).
# The save file stands in for the player's, which neither run touches, and the rest go to a scratch folder
# (tools/scratch.gd). A map with no library inside fails: `make library` builds it.
extends SceneTree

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
	if args.is_empty():
		print("usage: test_secrets.gd -- [--after-restart] <save file>")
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
	var b: Dictionary = secrets.buildings[0]
	var terrain: Terrain3D = scene.get_node("Terrain3D")
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.current = true
	terrain.set_camera(cam)
	var start: Vector3 = secrets.course_of(b).point_at(0.0)
	cam.global_position = start + Vector3.UP * 2.0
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
	_check("not found yet: no save, no run on offer, door shut", not secrets.is_found(b.id)
			and secrets.found_courses().is_empty() and _pane(secrets, b, 0).visible)
	var door: Vector3 = Secrets._v(b.doors[0].at)
	var street: Vector3 = cam.global_position
	cam.global_position = door + (street - door).normalized() * 5.0
	await physics_frame
	await physics_frame
	var opened: bool = not _pane(secrets, b, 0).visible
	cam.global_position = street
	await physics_frame
	await physics_frame
	_check("the door slides open for someone 5 m off and shuts again", opened and _pane(secrets, b, 0).visible)
	_figures(scene, secrets, b, terrain)
	await _outside_whole(scene, secrets, b, terrain, cam)
	await _walls_hold(b, rider)
	var saw_find := [0]
	secrets.found.connect(func(_id): saw_find[0] += 1)
	for name in RIDERS:
		rider.profile = load("res://riders/%s.tres" % name)
		await _ride(scene, secrets, b, rider, cam, trees, name)
	_check("the find fired once (%d)" % saw_find[0], saw_find[0] == 1)
	_check("found: in the save file (%s)" % Secrets.save_path, FileAccess.file_exists(Secrets.save_path)
			and FileAccess.get_file_as_string(Secrets.save_path).contains(b.id))
	_check("found: the run is on offer and the door stands open, named", secrets.found_courses().size() == 1
			and not _pane(secrets, b, 0).visible and _sign(secrets, b).visible)


func _after_restart() -> void:
	var scene: Node3D = load("res://seattle.tscn").instantiate()
	get_root().add_child(scene)
	var secrets: Node3D = scene.get_node_or_null(Secrets.NODE)
	if secrets == null:
		_no_library = true
		return
	for i in 10:
		await physics_frame
	var b: Dictionary = secrets.buildings[0]
	_check("after a restart: still found", secrets.is_found(b.id))
	_check("after a restart: the door stands open, named", not _pane(secrets, b, 0).visible and _sign(secrets, b).visible)
	var ride: Node = scene.get_node("Ride")
	var run = null
	for c in ride.courses:
		if c.name == b.run:
			run = c
	_check("after a restart: the run is in the menu's courses", run != null and run.kind == "secret")
	if run == null:
		return
	var listed := false
	for child in ride.picker.menu_list.get_children():
		if _run_button_of(child) and _run_button_of(child).text.contains(b.run):
			listed = true
	_check("after a restart: the menu has its button", listed)
	var n_picked := 0
	for c in ride.courses:
		if c.kind == "hand-picked":
			n_picked += 1
	_check("after a restart: it comes after the %d hand-picked runs" % n_picked, ride.courses[n_picked] == run)
	_check("a survival leaves it out", not ride.open_courses().has(run) and ride.open_courses().size() == ride.courses.size() - 1)
	await _find_from_the_menu(ride, secrets, b)
	await _free_ride_up(ride, secrets, b)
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
	secrets.finds.clear()
	ride.RideSetup.list_secrets(ride)
	_check("not found: the picker doesn't list it", not _menu_has(ride, b.run))
	ride.free_cam.global_position = Secrets._v(b.doors[0].find)
	await physics_frame
	await physics_frame
	_check("the camera through the door finds it", secrets.is_found(b.id))
	_check("the picker on the screen lists it at once", _menu_has(ride, b.run))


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
	var l: Dictionary = secrets._lifts[0]
	var course = secrets.course_of(b)
	var lift_s := float(b.s.lift)
	var from: Vector3 = course.point_at(lift_s - 5.0) + Vector3.DOWN * 0.85  # course points sit 1 m over the floor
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
					and step_in_y < float(l.top.y - l.at.y) - 1.0 and strayed < 0.01 and l.car.position.y <= 0.001 and 180 + n + wait <= up_was)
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


func _figure(f: Dictionary, what: String, built: float) -> void:
	var fig: Dictionary = f[what]
	var want: float = fig["true"]
	_check("%s: built %.2f, cited %.2f (%s), %+.1f %%" % [what, built, want, fig.source, 100.0 * (built - want) / want],
			absf(built - want) <= TOLERANCE * want)


func _down(space: PhysicsDirectSpaceState3D, from: Vector3, reach: float) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * reach, 1))


## The holes stay indoors: the ground just outside every street-level wall still has its terrain and its collision.
func _outside_whole(scene: Node3D, secrets: Node3D, b: Dictionary, terrain: Terrain3D, cam: Camera3D) -> void:
	var t0 := Time.get_ticks_usec()
	secrets._cut_terrain(terrain, b.holes, b.get("lowered", []))
	print("  %d terrain holes cut and the collision rebuilt in %.1f ms" % [b.holes.size(), (Time.get_ticks_usec() - t0) / 1000.0])
	var keep: Vector3 = cam.global_position
	cam.global_position = Secrets._v(b.lift.at)  # the block's within the terrain's collision radius of here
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
	rider.place(start + Vector3.DOWN * 0.85, course.direction_at(3.0))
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
	var inside := false
	var longest_still := 0.0
	var still := 0.0
	var max_off := 0.0
	var marks := {}
	var last := rider.global_position
	var result := "timeout"
	while t < course.length / 2.0 + 180.0:
		await physics_frame
		t += dt
		cam.global_position = rider.global_position + Vector3.UP * 2.0
		if secrets.lifting():
			went_up = true
			last = rider.global_position
			continue
		var at: Dictionary = course.locate(rider.global_position, s)
		s = at.s
		max_off = maxf(max_off, at.dist)
		top = maxf(top, rider.velocity.length())
		still = still + dt if rider.global_position.distance_to(last) < 0.6 * dt else 0.0
		longest_still = maxf(longest_still, still)
		last = rider.global_position
		for key in ["lift", "spiral_head", "spiral_foot", "door_out"]:
			if not marks.has(key) and s >= float(b.s[key]) - 0.5:
				marks[key] = t
		if s >= course.length - 3.0:
			result = "finished"
			break
		if still > 10.0:
			result = "stuck at %.0f m" % s
			break
		if at.dist > 40.0 or rider.global_position.y < float(b.levels.l1_y) - 30.0:
			result = "off the line at %.0f m" % s
			break
	rider.set_physics_process(false)
	rider.driver = null
	for h in rider.impacts:
		print("    hit at %.0f m: -%.1f m/s on %s, normal %s, at %s" % [course.locate(h.pos).s, h.loss, h.collider, h.normal, h.pos])
	for c in rider.crashes:
		print("    fell at %.0f m: %s" % [course.locate(c.pos).s, c.why])
	print("  %s: %s in %.1f s (%.1f km, elevator at %.1f s, Spiral's head at %.1f s, foot at %.1f s, door at %.1f s), top %.1f m/s, off the line %.1f m, still %.1f s [%.1f s]" % [
			who, result, t, course.length / 1000.0, marks.get("lift", -1.0), marks.get("spiral_head", -1.0), marks.get("spiral_foot", -1.0),
			marks.get("door_out", -1.0), top, max_off, longest_still, (Time.get_ticks_msec() - t_wall) / 1000.0])
	_check("%s: in the door, up the elevator, down the Spiral and out" % who, result == "finished" and went_up
			and marks.has("spiral_foot") and marks.has("door_out"))
	_check("%s: no wall hit (%d) and no fall (%d)" % [who, rider.impacts.size(), rider.crashes.size()],
			rider.impacts.is_empty() and rider.crashes.is_empty())
	var fy: float = rider.global_position.y
	_check("%s: out on 5th Avenue, on the street (y %.1f)" % [who, fy], absf(fy - float(b.levels.l3_y)) < 3.0)
	rider.visible = false


func _pane(secrets: Node3D, b: Dictionary, i: int) -> Node3D:
	return secrets._inside[b.id].find_child(b.doors[i].node, true, false)


func _sign(secrets: Node3D, b: Dictionary) -> Node3D:
	return secrets._inside[b.id].get_node("Sign")


func _check(what: String, cond: bool) -> void:
	print("  %s: %s" % [what, "ok" if cond else "FAIL"])
	_ok = _ok and cond
