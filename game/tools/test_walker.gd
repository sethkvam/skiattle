# Headless check of going on foot in a free-ride (scripts/walker.gd and the switch in scripts/ride.gd):
#   1. out of the bindings only when about stopped; on a flat street the walker keeps the cited pace in boots;
#      R and the off-the-map rule put it back on foot, and the camera and the map go with it;
#   2. it steps out at the foot of the Blaine Street Stairs and walks up them in the time the cited stair rate
#      gives (+- 10 %). On the way something built stands on its side of the line, and going round it to the other
#      side reads no speed over the walk's own; and where the steps' ground is too steep to stand on, F is refused
#      and leaves it on the steps where it was (task I8);
#   3. it climbs a punched-window facade to the roof at the cited rate, with a hold a floor's sill and lintel, and
#      is refused by a curtain wall and a blank wall; then clicks in on the roof and rides off from a standstill,
#      with no jump in the speed at the switch; a tower is timed for its height, and letting go of it meets the air
#      under it on the first frame, not the ground the climb started from (task I8);
#   4. 5 minutes each of a random walk up and down a stairway, about a steep hillside, and over a building and its
#      roof never leaves the walker inside a mesh or under the ground, and the look for a mesh does see one inside a
#      building;
#   5. the plank and the walker: F waits out a change-over, T does nothing on foot, the skins come off with the plank
#      and the free-ride's push stays; Esc holds the walker, Restart and the way out end it, and a heli takes it aboard.
#      A profile set in the middle of a change-over ends it, nothing of it left, and the HUD's line with it (task I8);
#   6. at a ski area, off the bus, it walks on the snow and clicks back in. Then the bus back;
#   7. off the end of the Fauntleroy dock it goes down through the Sound, 30 m deep there, and is put back for "sunk";
#   8. the walker's modes and locks (task I8): one function writes the mode; Space held through the bindings and
#      through a fall's 2 s down starts nothing; the HUD says it's down; in over the knees it doesn't click in; a
#      stairway's wait counts seconds and place() clears it; ride.gd clicks in on the walker's clicked_in signal.
# The files it writes are in a scratch folder (tools/scratch.gd), never the player's.
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_walker.gd
extends SceneTree

const Events = preload("res://scripts/events.gd")
const FreeRide = preload("res://scripts/free_ride.gd")
const Walker = preload("res://scripts/walker.gd")
const Heli = preload("res://scripts/heli.gd")
const Scratch = preload("res://tools/scratch.gd")

const WITHIN := 0.1             # of the cited stair time (the task)
const PACE_WITHIN := 0.05       # of the cited pace, on a street this flat: Tobler moves it by less
## South Michigan Street, test_free_ride.gd's flat street.
const STREET_A := Vector3(-64.0, 0.0, 5738.0)
const STREET_B := Vector3(742.0, 0.0, 5415.0)
const BLAINE := "East Blaine Street"
const DOWNTOWN := Rect2(-1500.0, -3500.0, 2500.0, 3500.0)  # m: x, z, where the walls are looked for
const LOW_M := Vector2(8.0, 18.0)   # m, the height of a building to climb in this test's time
const LEDGE_M := Vector2(0.7, 1.2)  # m, a ledge by its height: 56_street_spots.py's up to its limit
const DOCK_WAIT_S := 90.0        # s to walk off the Fauntleroy dock's end, 46 m out, and be put back
const TALL_M := 45.0            # m over which curtain-class buildings stand (50_export_engine.py)
const TOWER_S := 60.0           # s climbed of a tower: the rate there, not the whole of it
const WALK_S := 300.0
const WALK_LOW_M := Vector2(4.0, 9.0)  # m, a building for a random climb to get to the top of
const HILLSIDE := Vector3(673.5, 0.0, -4340.5)  # at the foot of the Blaine Street Stairs: houses and stairways
const CHECK_EVERY := 6          # frames between the walk's looks for a mesh around it
const IN_MESH_M := 300.0        # m along each line of those looks
const FACES_MAX := 24           # faces counted along one
const UNDER_M := 0.1            # m under the collider's ground that counts
const UNDER_READ_M := 3.0       # m under the height read that does, where a ray from over the walker meets nothing
const OVERLAP_R := 0.2          # m, the capsule pulled in this far from RADIUS: less than this is a wall's margin
const JUMP_MS := 0.2            # m/s in a frame: more than the push or a free fall's G/60 gives
const BLOCK_M := 6.0            # m up a stairway from where it's taken to put a post on the walker's side of it
const STEEP_DEG := 60.0         # steps' ground past the 55° a body stands on, by more than a cell's bumps

var _refusal := ""
var _met_stairs := 0
var _met_climbed := 0.0
var _met_mantles := 0


## Sets what a walker's driver would.
class Hold:
	var move := 0.0
	var turn := 0.0
	var act := false

	func drive(w, _delta: float) -> void:
		w.move = move
		w.turn = turn
		w.act = act
		act = false


## Space held down, frame after frame, as the keys read a key held.
class HeldSpace:
	func drive(w, _delta: float) -> void:
		w.move = 0.0
		w.turn = 0.0
		w.act = true


## The walk's random way, turned towards the nearest stairway and along it when it's there, so that 5 minutes on
## foot meets one as well as streets and walls.
class Seeker:
	const LOOK_S := 25.0      # s between looks
	const STAIRS_M := 60.0    # m out to look for a stairway
	var pilot: Walker.RandomWalk
	var _s := 5.0

	func _init(seed_value: int) -> void:
		pilot = Walker.RandomWalk.new(seed_value)

	func drive(w, delta: float) -> void:
		_s -= delta
		if w.mode == Walker.Mode.WALK:
			var p: Vector3 = w.global_position
			var at := Vector2(p.x, p.z)
			var by: Dictionary = w.stairs.near(at, Walker.STAIR_CATCH_M)
			if not by.is_empty():
				var way: float = 1.0 if by.flight.length - by.s > by.s else -1.0
				pilot._way = Vector3(by.way.x, 0.0, by.way.y) * way
				pilot._hold = 3.0
			elif _s <= 0.0:
				_s = LOOK_S
				var near: Dictionary = w.stairs.near(at, STAIRS_M)
				if not near.is_empty():
					var q: Array = Walker.Stairs.at_s(near.flight, near.s)
					pilot._way = Vector3(q[0].x - p.x, 0.0, q[0].y - p.z).normalized()
					pilot._hold = STAIRS_M / Walker.WALK_MS
		pilot.drive(w, delta)


## Pushes straight on, or brakes to stand.
class Skis:
	var push := false

	func drive(r, _delta: float) -> void:
		r.steer = 0.0
		r.tuck = push
		r.brake = not push
		r.jump = false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	Scratch.saves()
	var maps: Node = get_root().get_node("Maps")
	change_scene_to_file(maps.seattle_scene)
	for i in 30:
		await process_frame
	print("Seattle loaded in %.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0))
	var ride: Node = current_scene.get_node("Ride")
	ride._use_profile("ski")
	var ok := true
	var only := OS.get_cmdline_user_args()
	for section in [_on_the_flat, _modes_and_locks, _blaine, _walls, _the_plank, _random_walks, _into_the_sound, _at_a_ski_area]:
		if not only.is_empty() and not String(section.get_method()).substr(1) in only:  # a name from the command line alone
			continue
		var t1 := Time.get_ticks_msec()
		ok = await section.call(ride) and ok
		print("  in %.1fs" % ((Time.get_ticks_msec() - t1) / 1000.0))
	print("walker: %s in %.1fs" % ["PASS" if ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if ok else 1)


## Out of the bindings where the High Point run finishes on the Fauntleroy dock's deck, then west off its end: the water
## carries no one on foot, so the walker goes down through it to the sea bed and must be put back for "sunk", however
## deep it has gone by then.
func _into_the_sound(ride: Node) -> bool:
	print("Off the Fauntleroy dock")
	var c = ride.course_named("High Point to the Fauntleroy ferry")
	var west := Vector3.LEFT
	var r: CharacterBody3D = await _riding_at(ride, STREET_A, west)
	r.place(c.point_at(c.length) + Vector3.DOWN * 0.85, west)  # its finish: course points sit 1 m over the snow
	var w: CharacterBody3D = await _step_out(ride)
	var ok := _check("out of the bindings on the dock's deck, %.2f m up" % w.global_position.y, ride.on_foot)
	await _seconds(Walker.BINDINGS_S + 0.2)
	var level: float = ride.free_ride_mode.free_places().sound_y
	var resets0: int = ride.free_ride_mode.session.resets.size()
	w.heading = west
	(w.driver as Hold).move = 1.0
	var lowest := INF
	var under_t := -1.0  # s when its soles went WADE_M under the water's level
	var t := 0.0
	while ride.free_ride_mode.session.resets.size() == resets0 and t < DOCK_WAIT_S:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		lowest = minf(lowest, w.global_position.y)
		if under_t < 0.0 and w.global_position.y < level - Walker.WADE_M:
			under_t = t
	var back: bool = ride.free_ride_mode.session.resets.size() > resets0
	var why: String = ride.free_ride_mode.session.resets[-1].why if back else ""
	var after := "put back for \"%s\" %.1f s after going under, %s" % [why, t - under_t, "on foot" if ride.on_foot else "on the plank"] if back \
			else "not put back in %.0f s" % t
	ok = _check("walked off its end: %.1f s in it went under, %.1f m under the water at the lowest, and was %s" % [under_t, level - lowest, after],
			back and why == "sunk" and ride.on_foot and under_t > 0.0 and t - under_t < FreeRide.SUNK_S + 1.0) and ok
	ride._show_menu()
	return ok


func _on_the_flat(ride: Node) -> bool:
	print("On the flat")
	var dir := (STREET_B - STREET_A).normalized()
	var r: CharacterBody3D = await _riding_at(ride, STREET_A, dir)
	var skis := Skis.new()
	r.driver = skis
	skis.push = true
	for i in 3 * Engine.physics_ticks_per_second:
		await physics_frame
	var fast: float = r.velocity.length()
	_press(KEY_F)
	await process_frame
	await process_frame
	var ok := _check("at %.1f m/s it stays on its skis" % fast, fast > r.GETUP_V and not ride.on_foot)
	skis.push = false
	while r.velocity.length() > r.GETUP_V or not r.on_snow:
		await physics_frame
	var at: Vector3 = r.global_position
	_press(KEY_F)
	await process_frame
	await process_frame
	var w: CharacterBody3D = ride.walker
	ok = _check("about stopped it steps out where it stood, %.2f m off, the rider hidden and still" % w.global_position.distance_to(at),
			ride.on_foot and w.visible and not r.visible and not r.is_physics_processing() and w.global_position.distance_to(at) < 0.5) and ok
	ok = _check("the camera, the trees' colliders and the map follow the walker",
			ride.chase.rider == w and ride.trees.target == w and ride.free_ride_mode.overlay.rider == w) and ok
	ok = _check("the plank's on its back", w.figure._carried.visible and not w.figure._plank.get_child(0).visible) and ok
	var hold := Hold.new()
	w.driver = hold
	await _seconds(Walker.BINDINGS_S + 0.1)
	hold.move = 1.0
	var way := Vector3(dir.x, 0.0, dir.z).normalized()
	hold.turn = 0.0
	w.heading = way
	await _seconds(2.0)
	var from: Vector3 = w.global_position
	var n := 20 * Engine.physics_ticks_per_second
	var wide := 0.0
	for i in n:
		await physics_frame
		var knees: Vector3 = w.figure.ankle_position(-1.0) - w.figure.ankle_position(1.0)
		wide = maxf(wide, knees.dot(way))
	var pace: float = Vector2(w.global_position.x - from.x, w.global_position.z - from.z).length() / (float(n) / Engine.physics_ticks_per_second)
	ok = _check("%.3f m/s walking, the cited %.3f +- %.0f %% (%.1f km/h), its feet %.2f m apart" % [pace, Walker.WALK_MS, PACE_WITHIN * 100.0, Walker.WALK_MS * 3.6, wide],
			absf(pace - Walker.WALK_MS) <= Walker.WALK_MS * PACE_WITHIN and wide > 0.3) and ok
	# The heart goes with what the walker is doing.
	var bpm: float = ride.free_ride_mode.session.heart.bpm
	ok = _check("a walking heart: %d bpm" % roundi(bpm), bpm > FreeRide.Biathlon.HR_REST and bpm < FreeRide.Biathlon.HR_REST + 0.3 * (FreeRide.Biathlon.HR_MAX - FreeRide.Biathlon.HR_REST)) and ok
	# Put back: still on foot.
	hold.move = 0.0
	_press(KEY_R)
	await process_frame
	await process_frame
	await _seconds(1.0)
	ok = _check("R puts it back on the nearest street, still on foot (%s)" % ride.free_ride_mode.session.resets[-1].kind, ride.on_foot and ride.free_ride_mode.session.resets[-1].why == "asked") and ok
	var places = ride.free_ride_mode.free_places()
	var h: float = places.world.height(w.global_position.x, w.global_position.z)
	w.global_position.y = h - FreeRide.OFF_MAP_M - 5.0
	await _seconds(1.5)
	ok = _check("under the ground: back up, on foot, on its feet", ride.on_foot and ride.free_ride_mode.session.resets[-1].why == "off the map" and w.is_on_floor()) and ok
	# R while clicking in: put back, on foot, the click-in called off.
	_press(KEY_F)
	await process_frame
	await process_frame
	await _seconds(0.5)
	_press(KEY_R)
	await process_frame
	await process_frame
	await _seconds(Walker.BINDINGS_S + 1.0)
	ok = _check("R while clicking in calls the click-in off", ride.on_foot and not w.status().begins_with("Clicking")) and ok
	# The autopilot before stepping out doesn't come back with the rider: the keys do.
	_press(KEY_F)
	await process_frame
	await process_frame
	while ride.on_foot:
		await physics_frame
	await _standing(r)
	ride._toggle_autopilot()
	var piloted: bool = r.driver != ride.keys
	await _standing(r)
	_press(KEY_F)
	await process_frame
	await process_frame
	var out: bool = ride.on_foot
	_press(KEY_F)
	await process_frame
	await process_frame
	while ride.on_foot:
		await physics_frame
	ok = _check("after P, out and back in: the keys drive the rider and P is off", piloted and out and r.driver == ride.keys and ride.autopilot == null) and ok
	r.driver = skis
	await _standing(r)
	_press(KEY_F)
	await process_frame
	await process_frame
	w = ride.walker
	w.driver = hold
	ride._toggle_autopilot()
	ok = _check("P on foot gives the walker a random walk", w.driver is Walker.RandomWalk) and ok
	ride._toggle_autopilot()
	ok = _check("and P again the keys", w.driver is Walker.Keys) and ok
	# Esc leaves it, and the next ride starts on skis.
	_press(KEY_ESCAPE)
	await process_frame
	await process_frame
	(ride._pause.find_child("Back", true, false) as Button).pressed.emit()
	await process_frame
	await process_frame
	ok = _check("Esc to the menu puts the walker away and the camera on the rider", not ride.on_foot and not w.visible and ride.chase.rider == r) and ok
	return ok


## The walker's modes and locks (task I8), on South Michigan Street. Each check here but the signal's fails on the walker
## before I8: there the mode was written in eight places, Space was a fresh press as a lock let go of it, status() had no
## line for being down, a sunk walker clicked in, and a stairway's wait counted only walking frames and outlived place().
func _modes_and_locks(ride: Node) -> bool:
	print("The walker's modes and locks")
	var writes := []  # "function: line" for each write of the mode in walker.gd
	var at := ""
	var write := RegEx.create_from_string("(^|[^.\\w])mode\\s*=[^=]")
	var lines: PackedStringArray = FileAccess.get_file_as_string("res://scripts/walker.gd").split("\n")
	for i in lines.size():
		if lines[i].begins_with("func "):
			at = lines[i].get_slice("(", 0).substr(5)
		if write.search(lines[i].get_slice("#", 0)) != null:
			writes.append("%s: %d" % [at, i + 1])
	var ok := _check("the mode is written in one place, _enter(): %s" % [writes], writes.size() == 1 and writes[0].begins_with("_enter:"))
	var dir := (STREET_B - STREET_A).normalized()
	await _riding_at(ride, STREET_A, dir)
	var w: CharacterBody3D = await _step_out(ride)
	var refusals := []
	var heard := func(why: String): refusals.append(why)
	w.refused.connect(heard)
	w.driver = HeldSpace.new()
	await _seconds(Walker.BINDINGS_S + 1.0)
	ok = _check("Space held through the %.0f s in the bindings starts nothing: refused %s, mode %d" % [Walker.BINDINGS_S, refusals, w.mode],
			refusals.is_empty() and w.mode == Walker.Mode.WALK) and ok
	# Off 6 m of air onto the street, Space held: down for DOWN_S, the HUD saying so, and nothing when it's up.
	refusals.clear()
	w.place(w.global_position + Vector3.UP * 6.0, w.heading)
	var down_hud := ""
	var down_status := ""
	for i in int((2.0 + Walker.DOWN_S + 1.0) * Engine.physics_ticks_per_second):
		await physics_frame
		if w.fallen and down_hud == "" and ride.hud.distance.text != "":
			await physics_frame  # the HUD's line is written after the physics step that put it down
			down_hud = ride.hud.distance.text
			down_status = w.status()
	ok = _check("Space held through a fall's %.0f s down starts nothing: %d fall, refused %s, mode %d" % [Walker.DOWN_S, w.falls, refusals, w.mode],
			w.falls == 1 and refusals.is_empty() and w.mode == Walker.Mode.WALK and not w.fallen) and ok
	ok = _check("down, the HUD says so: \"%s\"" % down_hud, down_status.begins_with("Down") and down_hud.begins_with(down_status)) and ok
	w.refused.disconnect(heard)
	var hold := Hold.new()
	w.driver = hold
	await _seconds(0.2)
	# In over the knees: as the rider, it doesn't click in.
	w.sunk = true
	var why: String = w.click_in()
	var clicking: bool = w.status().begins_with("Clicking")
	w.sunk = false
	if clicking:
		w.place(w.global_position, w.heading)  # calls it off, as R does
	ok = _check("sunk, F is refused: \"%s\"" % why, why != "" and not clicking) and ok
	# A stairway's wait, standing still, in seconds; and place() starts it from nothing.
	w._stair_wait_s = Walker.STAIR_WAIT_S
	await _seconds(Walker.STAIR_WAIT_S + 0.1)
	var waited: float = w._stair_wait_s
	w._stair_wait_s = Walker.STAIR_WAIT_S
	w.place(w.global_position, w.heading)
	ok = _check("a stairway's %.0f s wait counts down standing (%.2f s left after %.1f s), and place() clears it (%.2f)" % [
			Walker.STAIR_WAIT_S, waited, Walker.STAIR_WAIT_S + 0.1, w._stair_wait_s], waited <= 0.0 and w._stair_wait_s == 0.0) and ok
	# F: the rider is back in on the frame the bindings shut, by the walker's signal.
	var signalled: bool = w.has_signal("clicked_in") and w.is_connected("clicked_in", ride.free_ride_mode._click_in) and not "ready_to_ride" in w
	_press(KEY_F)
	await process_frame
	await process_frame
	var frames := 0
	while ride.on_foot and frames < 2 * Walker.BINDINGS_S * Engine.physics_ticks_per_second:
		await physics_frame
		frames += 1
	ok = _check("ride.gd clicks in on the walker's clicked_in, with nothing to poll: in after %d frames" % frames,
			signalled and not ride.on_foot and absf(frames - Walker.BINDINGS_S * Engine.physics_ticks_per_second) <= 3.0) and ok
	ride._show_menu()
	return ok


func _blaine(ride: Node) -> bool:
	print("The Blaine Street Stairs")
	await _riding_at(ride, STREET_A, Vector3.FORWARD)
	var w: CharacterBody3D = await _step_out(ride)
	var f := {}
	for s in w.stairs.flights:
		if s.name == BLAINE and s.steps > 100:
			f = s
	var ok := _check("%s: %d steps, %.0f m in plan" % [f.name, f.steps, f.length], f.length > 100.0)
	var places = ride.free_ride_mode.free_places()
	var ends: Array = [Walker.Stairs.at_s(f, 0.0)[0], Walker.Stairs.at_s(f, f.length)[0]]
	var h0: float = places.world.height(ends[0].x, ends[0].y)
	var h1: float = places.world.height(ends[1].x, ends[1].y)
	var foot_s: float = 0.5 if h0 < h1 else f.length - 0.5
	var up: float = 1.0 if h0 < h1 else -1.0
	var foot: Array = Walker.Stairs.at_s(f, foot_s)
	var way := Vector3(foot[1].x, 0.0, foot[1].y) * up
	var due: float = f.steps / (Walker.STAIR_STEPS_MIN / 60.0)
	ride._show_menu()
	var r: CharacterBody3D = await _riding_at(ride, Vector3(foot[0].x, 0.0, foot[0].y), way)
	r.driver = Skis.new()
	await _standing(r)
	w = await _step_out(ride)
	var hold := Hold.new()
	w.driver = hold
	await _seconds(Walker.BINDINGS_S + 0.1)
	var y0: float = w.global_position.y
	w.heading = way
	hold.move = 1.0
	var frames := 0
	var on_steps := 0
	var bpm := 0.0
	# Something built on its side of the line, BLOCK_M on: it goes round to the other side, at the walk's own speed. Past
	# it, where the steps' ground is past STEEP_DEG, F is refused and leaves it where it was on them.
	var plan_ms: float = Walker.STAIR_STEPS_MIN / 60.0 * f.length / f.steps
	var block: StaticBody3D = null
	var block_s := 0.0
	var side := 0.0
	var swaps := 0
	var swap_ms := 0.0  # m/s in plan on the frame it went round
	var steepest := 0.0
	var tried := {}
	while w.stairs_taken.is_empty() and frames < 1.5 * due * Engine.physics_ticks_per_second:
		await physics_frame
		frames += 1
		on_steps += 1 if w.mode == Walker.Mode.STAIRS else 0
		bpm = ride.free_ride_mode.session.heart.bpm
		if w.mode != Walker.Mode.STAIRS:
			continue
		if side != 0.0 and w._stair_side != side:
			swaps += 1
			swap_ms = maxf(swap_ms, Vector2(w.velocity.x, w.velocity.z).length())
		side = w._stair_side
		if block == null:
			block_s = w._stair_s + w._stair_sign * BLOCK_M
			block = _post(w._stair_point(f, block_s, w._stair_side, w.global_position.y))
		elif tried.is_empty() and (w._stair_s - block_s) * w._stair_sign > 5.0:
			var deg := _steps_deg(places, w)
			steepest = maxf(steepest, deg)
			if deg > STEEP_DEG:
				var p0: Vector3 = w.global_position
				var s0: float = w._stair_s
				var why: String = w.click_in()
				tried = {"why": why, "deg": deg, "s": s0, "stayed": w.mode == Walker.Mode.STAIRS and w.global_position == p0 and w._stair_s == s0}
				if why == "":
					w.place(w.global_position, w.heading)  # clicking in on the steps: called off, and the walk up fails
	if block:
		block.queue_free()
	ok = _check("round something on its side of the steps: %d swap, at %.2f m/s in plan against the walk's %.2f" % [swaps, swap_ms, plan_ms],
			swaps >= 1 and swap_ms <= 1.5 * plan_ms) and ok
	ok = _check("F on the steps' %.0f° ground (past %.0f°; the steepest seen %.0f°), %.0f m along them: \"%s\", and still on them where it was" % [
			tried.get("deg", 0.0), STEEP_DEG, steepest, tried.get("s", 0.0), tried.get("why", "not tried")],
			tried.get("why", "") != "" and tried.get("stayed", false)) and ok
	if w.stairs_taken.is_empty():
		return _check("walked up them within %.0f s (at %.0f, %.0f, mode %d, %d frames on them)" % [1.5 * due, w.global_position.x, w.global_position.z, w.mode, on_steps], false)
	var e: Dictionary = w.stairs_taken[-1]
	ok = _check("up %s in %.1f s: the cited %.1f steps a minute give %.1f s +- %.0f %% (%.1f to %.1f), %.1f m of the engine's ground gained (53 m in reality)" % [
			e.name, e.t, Walker.STAIR_STEPS_MIN, due, WITHIN * 100.0, due * (1.0 - WITHIN), due * (1.0 + WITHIN), w.global_position.y - y0],
			absf(e.t - due) <= due * WITHIN and w.global_position.y - y0 > 100.0) and ok
	ok = _check("a heart on the steps: %d bpm" % roundi(bpm), bpm > FreeRide.Biathlon.HR_REST + 0.5 * (FreeRide.Biathlon.HR_MAX - FreeRide.Biathlon.HR_REST)) and ok
	await _seconds(1.0)
	var ground: float = places.world.height(w.global_position.x, w.global_position.z)
	ok = _check("off the top, walking on the street: %.2f m over the ground" % (w.global_position.y - ground), w.mode == Walker.Mode.WALK and absf(w.global_position.y - ground) < 1.0) and ok
	ride._show_menu()
	return ok


func _walls(ride: Node) -> bool:
	print("Walls")
	var r: CharacterBody3D = await _riding_at(ride, STREET_A, Vector3.FORWARD)
	var w: CharacterBody3D = await _step_out(ride)
	w.refused.connect(func(why: String): _refusal = why)
	var t0 := Time.get_ticks_msec()
	var glass: Dictionary = _find_wall(ride, w, Walker.Facades.CURTAIN, Vector2(TALL_M, 1000.0))
	var blank: Dictionary = _find_wall(ride, w, Walker.Facades.BLANK, Vector2(4.0, 40.0))
	var punched: Array = _find_walls(ride, w, Walker.Facades.PUNCHED, LOW_M, 6)
	print("  found them in %.1fs: glass at (%.0f, %.0f), blank at (%.0f, %.0f), %d punched" % [(Time.get_ticks_msec() - t0) / 1000.0,
			glass.at.x, glass.at.z, blank.at.x, blank.at.z, punched.size()])
	var ok := await _refused_by(ride, glass, "smooth")
	# The walk's looks can see what they look for: from the middle of this building, and from out in the street.
	var chest: Vector3 = ride.walker.global_position
	ride.walker.global_position = glass.at - glass.n * 8.0 + Vector3.UP * 10.0
	var inside := _in_mesh(ride.walker)
	ride.walker.global_position = glass.at - glass.n * 0.6
	var skin := _overlapping(ride.walker)
	ride.walker.global_position = chest
	var outside := _in_mesh(ride.walker)
	ok = _check("the walk's looks work: in a mesh 8 m inside this building (%s), not at its foot (%s), and in its skin at its wall (%s)" % [inside, outside, skin],
			inside and not outside and skin != "") and ok
	ok = await _refused_by(ride, blank, "blank") and ok
	ok = await _mantle_a_ledge(ride) and ok
	var up := false
	var climbed := {}
	for wall in punched:
		var result: Dictionary = await _climb_to_roof(ride, wall)
		if result.ok:
			up = true
			climbed = wall
			ok = await _ride_off(ride, wall) and ok
			break
		print("  not this one (%.0f, %.0f): %s" % [wall.at.x, wall.at.z, result.why])
	ok = _check("a punched-window facade climbed to its roof", up) and ok
	for kind in ["snowboard", "snowskate"]:
		if up:
			print("  on the %s" % kind)
			ride._use_profile(kind)
			var again: Dictionary = await _climb_to_roof(ride, climbed)
			ok = _check("up it again with the %s on the back" % kind, again.ok and ride.walker.figure.profile.kind == kind) and ok
			ok = await _ride_off(ride, climbed) and ok
	ride._use_profile("ski")
	ok = await _tower(ride) and ok
	ride._show_menu()
	return ok


## A street spot's ledge, up to arm's reach over the ground: Space puts the walker on top of it.
func _mantle_a_ledge(ride: Node) -> bool:
	var places = ride.free_ride_mode.free_places()
	var w: CharacterBody3D = ride.walker
	for spot in get_nodes_in_group("ledge"):
		var high: float = spot.get_meta("height_over_ground_m", 0.0)
		var line: PackedVector3Array = spot.get_meta("line", PackedVector3Array())
		if high < LEDGE_M.x or high > LEDGE_M.y or line.size() < 2 or spot.get_meta("kind") != "ledge":
			continue
		var mid: Vector3 = line[line.size() / 2]
		var along: Vector3 = (line[line.size() / 2] - line[line.size() / 2 - 1])
		var side := Vector3(along.z, 0.0, -along.x).normalized()
		for s in [1.0, -1.0]:
			var at: Vector3 = mid + side * s * 1.0
			var g: float = places.world.height(at.x, at.z)
			var top: float = places.world.height(mid.x, mid.z) + high
			if is_nan(g) or absf(top - g - high) > 0.4 or places.world.spot(at.x, g, at.z) != 0:
				continue
			await _stand_at_wall(ride, {"at": Vector3(at.x, g, at.z), "n": side * s})
			w = ride.walker
			var from: float = w.global_position.y
			var hold: Hold = w.driver
			hold.act = true
			await physics_frame
			await physics_frame
			if w.mode != Walker.Mode.MANTLE:
				continue
			await _seconds(Walker.MANTLE_S + 0.3)
			return _check("a %.1f m ledge at (%.0f, %.0f): mantled from %.2f m under its top to %.2f m over it, on a floor" % [high, mid.x, mid.z, top - from, w.global_position.y - top],
					w.mode == Walker.Mode.WALK and w.is_on_floor() and absf(w.global_position.y - top) < 0.3)
	return _check("a ledge to mantle", false)


func _refused_by(ride: Node, wall: Dictionary, says: String) -> bool:
	await _stand_at_wall(ride, wall)
	var w: CharacterBody3D = ride.walker
	var y: float = w.global_position.y
	_refusal = ""
	w.driver.act = true
	await _seconds(0.5)
	return _check("%s wall %.0f m high at (%.0f, %.0f) refuses: \"%s\"" % [says, wall.height, wall.at.x, wall.at.z, _refusal],
			_refusal.contains(says) and w.mode == Walker.Mode.WALK and absf(w.global_position.y - y) < 0.3)


## Climbs a wall to its roof: {ok, why}. Prints and checks the rate if it gets there.
func _climb_to_roof(ride: Node, wall: Dictionary) -> Dictionary:
	await _stand_at_wall(ride, wall)
	var w: CharacterBody3D = ride.walker
	var hold: Hold = w.driver
	_refusal = ""
	hold.act = true
	await physics_frame
	await physics_frame
	if w.mode == Walker.Mode.MANTLE:
		return {"ok": false, "why": "low enough to mantle"}
	if w.mode != Walker.Mode.CLIMB:
		return {"ok": false, "why": _refusal}
	var y0: float = w.global_position.y
	hold.move = 1.0
	var due: float = (wall.top - y0 - Walker.ARM_REACH_M) / Walker.CLIMB_MS
	var frames := 0
	var lead := INF
	while w.mode == Walker.Mode.CLIMB and frames < 2.0 * due * Engine.physics_ticks_per_second:
		await physics_frame
		frames += 1
		if frames == 300:  # hands on the wall by now
			var lift: float = maxf(w._pose_state.hold_l, w._pose_state.hold_r)
			var hand: float = w.figure.hand_position(-1.0 if w._pose_state.hold_l >= w._pose_state.hold_r else 1.0).y
			lead = absf(hand - (w.global_position.y + lift))
	if w.mode != Walker.Mode.MANTLE:
		return {"ok": false, "why": "stopped %.1f m up: %s" % [w.global_position.y - y0, _refusal]}
	var climbed_s := float(frames) / Engine.physics_ticks_per_second
	var climbed: float = w.climbed_m
	var holds: int = w.holds_passed
	await _seconds(Walker.MANTLE_S + 0.2)
	hold.move = 0.0
	await _seconds(0.3)
	var ok := _check("climbed %.1f m in %.1f s, %.2f m/min against the cited %.2f" % [climbed, climbed_s, climbed / climbed_s * 60.0, Walker.CLIMB_M_MIN],
			absf(climbed / climbed_s - Walker.CLIMB_MS) < Walker.CLIMB_MS * 0.02)
	var floors: float = climbed / Walker.Facades.FLOOR_M
	ok = _check("%d holds on the way, two to a %.1f m floor (%.1f floors)" % [holds, Walker.Facades.FLOOR_M, floors], absf(holds - floors * 2.0) <= 1.5) and ok
	ok = _check("the leading hand %.2f m from its hold" % lead, lead < 0.3) and ok
	ok = _check("over the edge in a mantle, on the roof at %.1f m, %.2f m under its top" % [w.global_position.y, wall.top - w.global_position.y],
			w.mode == Walker.Mode.WALK and w.is_on_floor() and absf(w.global_position.y - wall.top) < 1.0) and ok
	return {"ok": ok, "why": "its checks"}


## Clicks in on the roof it's standing on and pushes off: at no frame does the speed jump.
func _ride_off(ride: Node, wall: Dictionary) -> bool:
	var w: CharacterBody3D = ride.walker
	var r: CharacterBody3D = ride.rider
	var roof_y: float = w.global_position.y
	var at: Vector3 = w.global_position
	_press(KEY_F)
	await process_frame
	await process_frame
	var ok := _check("F starts clicking in, %.1f s" % Walker.BINDINGS_S, ride.on_foot and w.status().begins_with("Clicking"))
	var last: float = w.velocity.length()
	var frames := 0
	while ride.on_foot and frames < 2 * Walker.BINDINGS_S * Engine.physics_ticks_per_second:
		last = w.velocity.length()
		await physics_frame
		frames += 1
	var skis := Skis.new()
	skis.push = true
	r.driver = skis
	var first: float = r.velocity.length()
	ok = _check("in its bindings on the roof after %.1f s, %.2f m from where it stood, from %.2f m/s to %.2f" % [float(frames) / Engine.physics_ticks_per_second, r.global_position.distance_to(at), last, first],
			not ride.on_foot and r.visible and r.global_position.distance_to(at) < 0.1 and absf(first - last) < JUMP_MS) and ok
	var jump := absf(first - last)
	var on_snow := 0
	var off_at := -1
	var v := first
	var top := 0.0
	var n := 30 * Engine.physics_ticks_per_second
	for i in n:
		await physics_frame
		var now: float = r.velocity.length()
		if off_at < 0:
			jump = maxf(jump, absf(now - v))
		v = now
		top = maxf(top, now)
		on_snow += 1 if r.on_snow else 0
		if off_at < 0 and not r.on_snow:
			off_at = i
		if off_at >= 0 and r.on_snow:
			break
	ok = _check("it pushes off from a standstill, up to %.2f m/s, %.3f m/s at most in any frame until it's off the roof (at %.1f s)" % [top, jump, float(off_at) / Engine.physics_ticks_per_second],
			off_at >= 0 and on_snow > 30 and jump < JUMP_MS) and ok
	var drop: Dictionary = r.landings[-1] if not r.landings.is_empty() else {}
	print("  off the roof, down %.1f m to what's under it: %s, EFH %.1f m" % [roof_y - r.global_position.y, drop.get("result", "a step"), drop.get("efh", 0.0)])
	return ok


## Smith Tower, punched windows all the way: the rate up a stretch of it, and how long all of it takes.
func _tower(ride: Node) -> bool:
	var tall: Dictionary = _smith_tower(ride)
	if tall.is_empty():
		return _check("a way onto Smith Tower's facade from the street", false)
	await _stand_at_wall(ride, tall)
	var w: CharacterBody3D = ride.walker
	var hold: Hold = w.driver
	hold.act = true
	await physics_frame
	await physics_frame
	hold.move = 1.0
	await _seconds(TOWER_S)
	var got: float = w.climbed_m
	var ok := _check("Smith Tower: %.1f m up its punched facade in %.0f s, %.2f m/min" % [got, TOWER_S, got / TOWER_S * 60.0], absf(got / TOWER_S - Walker.CLIMB_MS) < Walker.CLIMB_MS * 0.05)
	print("  its facade rises %.0f m over the street in the engine: %.0f minutes at %.2f m/min, %.0f at Alain Robert's 2.1" % [tall.height, tall.height / Walker.CLIMB_M_MIN, Walker.CLIMB_M_MIN, tall.height / 2.1])
	# Space lets go (task I8): the walker meets the air it's in at once, and its first frame walking is a fall, not a
	# step on the street it started the climb from.
	hold.move = 0.0
	hold.act = true
	var frames := 0
	while w.mode == Walker.Mode.CLIMB and frames < 5:
		await physics_frame
		frames += 1
	var floored: bool = w.is_on_floor()
	await physics_frame
	return _check("let go %.1f m up: on a floor as it lets go %s, %.3f s in the air after its first frame walking" % [got, floored, w._air_s],
			w.mode == Walker.Mode.WALK and not floored and w._air_s > 0.0) and ok


## A place at the foot of Smith Tower's punched facade: {at, n, top, height}, or {}.
func _smith_tower(ride: Node) -> Dictionary:
	var places = ride.free_ride_mode.free_places()
	var w: CharacterBody3D = ride.walker
	var facade: MeshInstance3D = current_scene.get_node("Landmarks/smith_tower").find_children("*_facade", "MeshInstance3D", true, false)[0]
	var box: AABB = facade.global_transform * facade.get_aabb()
	var mid: Vector3 = box.get_center()
	for i in 32:
		var d := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 32.0)
		var out: Vector3 = mid + d * 60.0
		var g: float = places.world.height(out.x, out.z)
		if is_nan(g):
			continue
		var hit: Dictionary = _ray(w, Vector3(out.x, g + 1.2, out.z), Vector3(mid.x, g + 1.2, mid.z))
		if hit.is_empty() or hit.normal.y > 0.5 or w.facades.style_at(hit) != Walker.Facades.PUNCHED:
			continue
		var n := Vector3(hit.normal.x, 0.0, hit.normal.z).normalized()
		var at: Vector3 = hit.position + n * 0.6
		var ground: float = places.world.height(at.x, at.z)
		if is_nan(ground) or absf(ground + 1.2 - hit.position.y) > 3.0 or places.world.spot(at.x, ground, at.z) != 0:
			continue
		return {"at": Vector3(at.x, ground, at.z), "n": n, "top": box.end.y, "height": box.end.y - ground}
	return {}


## The walker against skins, the pause and the heli. On skins the plank's state goes with the plank: F waits out a
## change-over, T does nothing on foot, the free-ride's own push is still there after skins and after a click-in.
func _the_plank(ride: Node) -> bool:
	print("The plank and the walker")
	var dir := (STREET_B - STREET_A).normalized()
	var r: CharacterBody3D = await _riding_at(ride, STREET_A, dir)
	r.driver = Skis.new()
	await _standing(r)
	var push: float = r.profile.skate_max
	var ok := _check("a free-ride's push is its own: %.1f m/s" % push, push == FreeRide.cross_country(ride.profile).skate_max and push > ride.profile.skate_max)
	r.velocity = Vector3.ZERO
	ok = _check("T starts a change-over", ride.change_over() and r.changing_over()) and ok
	_press(KEY_F)
	await process_frame
	await process_frame
	ok = _check("F in a change-over: not out of the bindings (%s)" % ride.hud.trick_text, not ride.on_foot and r.changing_over()) and ok
	while r.changing_over():
		await physics_frame
	ok = _check("on skins, walking on W doesn't spend a boost", r.on_skins() and not _boosts_on_skins(r)) and ok
	r.velocity = Vector3.ZERO
	ok = _check("T back to riding", ride.change_over()) and ok
	while r.changing_over():
		await physics_frame
	ok = _check("riding again, with the free-ride's push (%.1f m/s)" % r.profile.skate_max, not r.on_skins() and r.profile.skate_max == push) and ok
	# A profile set halfway through a change-over to skins, as the menu's pick, an event's start or a free-ride's does (task
	# I8): the change-over ends there, nothing of it is left, the HUD's line goes, and nothing finishes it later.
	var riding: Resource = r.profile
	r.velocity = Vector3.ZERO
	var began: bool = ride.change_over()
	await _seconds(0.5)
	ride.hud.update_trick()
	var during: String = ride.hud.trick.text
	r.profile = riding
	var left := []
	for k in ["_change_left", "_change_to", "_ride_profile", "_walk_v", "_tuck_wait"]:
		if r.get(k):
			left.append(k)
	ride.hud.update_trick()
	var after: String = ride.hud.trick.text
	await _seconds(load(riding.skins_path).change_s + 0.5)
	ok = _check("a profile set mid change-over ends it: \"%s\", then \"%s\", left set %s, riding still %s" % [during, after, left, not r.on_skins()],
			began and during == "Changing over" and after != during and left.is_empty() and not r.changing_over() and not r.on_skins()
			and r.profile == riding) and ok
	ok = _check("T again and R: the push through a put-back too", ride.change_over()) and ok
	while r.changing_over():
		await physics_frame
	ride.free_ride_mode._free_ride_back("asked")
	await physics_frame
	ok = _check("  still on skins (task D4), over a riding plank of %.1f m/s" % r.riding_profile().skate_max, r.on_skins()
			and r.riding_profile().skate_max == push) and ok
	r = await _riding_at(ride, STREET_A, dir)
	r.driver = Skis.new()
	await _standing(r)
	r.velocity = Vector3.ZERO
	ride.change_over()
	while r.changing_over():
		await physics_frame
	var w: CharacterBody3D = await _step_out(ride)
	ok = _check("out of the bindings on skins: the walker carries the plank (%s)" % w.profile.kind, ride.on_foot and w.profile.kind == "ski") and ok
	ok = _check("T on foot does nothing", not ride.change_over() and not r.changing_over()) and ok
	await _seconds(Walker.BINDINGS_S + 0.1)
	# Esc holds the walker; Tab's free camera is the same hold as a rider's.
	var panel: Control = ride._pause
	var at: Vector3 = w.global_position
	(w.driver as Hold).move = 1.0
	await _seconds(0.5)
	_press(KEY_ESCAPE)
	await process_frame
	await process_frame
	at = w.global_position
	await _seconds(0.5)
	ok = _check("Esc on foot: the tree paused, the walker where it was", paused and panel.visible and w.global_position == at and ride.on_foot) and ok
	(panel.find_child("Restart", true, false) as Button).pressed.emit()
	await physics_frame
	await physics_frame
	ok = _check("Restart on foot: on the plank at the start, in the count, the walker gone", not paused and not ride.on_foot and ride.rider.visible
			and ride.free_ride_mode.session != null and ride.state == ride.State.COUNT and not ride.rider.on_skins() and ride.chase.rider == ride.rider) and ok
	r = await _riding_at(ride, STREET_A, dir)
	r.driver = Skis.new()
	await _standing(r)
	w = await _step_out(ride)
	await _seconds(Walker.BINDINGS_S + 0.1)
	# The map opens on foot, and backing out leaves it on foot.
	var o = ride.free_ride_mode.map_overlay()
	ride.free_ride_mode.phone_heli()
	await process_frame
	o.cancel_pick()
	await physics_frame
	ok = _check("H on foot, then Esc on the map: still on foot, its trees' colliders round it", ride.on_foot and ride.state == ride.State.RIDE and ride.trees.target == w) and ok
	# A search that finds nowhere to drop: the walker stays on foot where it stood, not the rider on skis there. A pick
	# always finds somewhere (the nearest street, else the map's first run), so the test fails the search as
	# Flight.go() does when it comes back empty.
	var stood: Vector3 = w.global_position
	ride.free_ride_mode.fly_heli({"x": stood.x + 300.0, "z": stood.z, "mark": {}})
	await physics_frame
	var looking: Heli.Phase = ride.heli.phase
	ride.heli.sky.cancelled = true  # as find() coming back empty: its search over, not left moving the trees' target
	ride.free_ride_mode.heli_failed()
	for i in 10:
		await physics_frame
	ok = _check("a heli in its %s for a drop finds none: on foot where it stood (%.2f m off), walking again" % [Heli.phase_name(looking), w.global_position.distance_to(stood)],
			looking == Heli.Phase.SEARCH and ride.on_foot and ride.state == ride.State.RIDE and w.visible and w.is_physics_processing()
			and not ride.rider.visible and w.global_position.distance_to(stood) < 0.5) and ok
	var from: Vector3 = w.global_position
	ride.free_ride_mode.fly_heli({"x": from.x + 300.0, "z": from.z, "mark": {}})
	while ride.heli == null or not ride.heli.has_method("skip"):
		await physics_frame
	ok = _check("a heli takes the walker aboard: on foot while it looks, on the plank from the drop", ride.on_foot and ride.state == ride.State.HELI) and ok
	var t := 0
	while ride.state == ride.State.HELI and t < 60 * Engine.physics_ticks_per_second:
		if ride.heli:
			ride.heli.skip()
		await physics_frame
		t += 1
	ok = _check("  and drops it riding: %.0f m from the pick" % Vector2(ride.rider.global_position.x - from.x - 300.0, ride.rider.global_position.z - from.z).length(),
			ride.state == ride.State.RIDE and ride.rider.visible and not ride.on_foot) and ok
	r = await _riding_at(ride, STREET_A, dir)
	r.driver = Skis.new()
	await _standing(r)
	w = await _step_out(ride)
	await _seconds(Walker.BINDINGS_S + 0.1)
	ok = _check("on foot once more", ride.on_foot) and ok
	_press(KEY_ESCAPE)
	await process_frame
	await process_frame
	(panel.find_child("Back", true, false) as Button).pressed.emit()
	await physics_frame
	return _check("Back to the runs on foot: the menu, the walker gone, the tree running", ride.state == ride.State.MENU and not ride.on_foot and not paused and ride.free_ride_mode.session == null) and ok


## Whether a tuck on skins would spend the boost.
func _boosts_on_skins(r: CharacterBody3D) -> bool:
	var tuck: bool = r.tuck
	r.tuck = true
	var boosts: bool = r.can_boost()
	r.tuck = tuck
	return boosts


func _at_a_ski_area(ride: Node) -> bool:
	print("At a ski area")
	var maps: Node = get_root().get_node("Maps")
	var route := {}
	for rt in maps.routes:
		if rt.key == "stevens":
			route = rt
	await _riding_at(ride, Vector3(route.seattle_xz[0], 0.0, route.seattle_xz[1]), Vector3.FORWARD)
	var t0 := Time.get_ticks_msec()
	maps.board(route)
	await maps.travelled
	for i in 10:
		await process_frame
	var there: Node = current_scene.get_node("Ride")
	while there.state != there.State.RIDE:
		await physics_frame
	var w: CharacterBody3D = await _step_out(there)
	var ok := _check("off the bus in %.1f s and out of the bindings at %s" % [(Time.get_ticks_msec() - t0) / 1000.0, route.title], there.on_foot and w.stairs == null and w.relief == 1.0)
	await _seconds(Walker.BINDINGS_S + 0.1)
	var hold: Hold = w.driver
	var from: Vector3 = w.global_position
	hold.move = 1.0
	await _seconds(20.0)
	hold.move = 0.0
	await _seconds(0.5)
	var moved: float = Vector2(w.global_position.x - from.x, w.global_position.z - from.z).length()
	ok = _check("it walks on the snow: %.1f m in 20 s, %.2f m over the ground" % [moved, w.global_position.y - there.free_ride_mode.free_places().world.height(w.global_position.x, w.global_position.z)], moved > 5.0 and w.is_on_floor()) and ok
	_refusal = ""
	w.refused.connect(func(why: String): _refusal = why)
	hold.act = true
	await _seconds(0.2)
	ok = _check("nothing here to take hold of: \"%s\"" % _refusal, _refusal != "" and w.mode == Walker.Mode.WALK) and ok
	var at: Vector3 = w.global_position
	_press(KEY_F)
	await process_frame
	await process_frame
	while there.on_foot:
		await physics_frame
	await physics_frame
	var r: CharacterBody3D = there.rider
	ok = _check("and clicks back in: on skis, %.2f m from where it stood, %.2f m/s, on the snow" % [r.global_position.distance_to(at), r.velocity.length()], r.visible and r.on_snow and r.global_position.distance_to(at) < 0.3 and r.velocity.length() < 0.5) and ok
	there._show_menu()
	return ok


func _random_walks(ride: Node) -> bool:
	var ok := true
	print("5 minutes on foot up and down a stairway")
	ok = await _random_walk(ride, HILLSIDE, 3) and ok
	print("5 minutes on foot wandering the hillside at its foot, with no stairway sought")
	ok = await _random_walk(ride, HILLSIDE, 5, Vector3.LEFT, false) and ok
	# And at the foot of a wall it can climb and get to the top of.
	var r: CharacterBody3D = await _riding_at(ride, STREET_A, Vector3.FORWARD)
	var w: CharacterBody3D = await _step_out(ride)
	var low: Array = _find_walls(ride, w, Walker.Facades.PUNCHED, WALK_LOW_M, 1)
	print("5 minutes on foot from the foot of a %.0f m building at (%.0f, %.0f)" % [low[0].height, low[0].at.x, low[0].at.z])
	ride._show_menu()
	ok = await _random_walk(ride, low[0].at, 7, -low[0].n, false) and ok
	ok = _check("between them they took %d stairways, %.0f m of wall and %d mantles" % [_met_stairs, _met_climbed, _met_mantles],
			_met_stairs > 0 and _met_climbed > 1.0 and _met_mantles > 0) and ok
	return ok


## WALK_S at random from at: never in a mesh, never under the ground.
func _random_walk(ride: Node, at: Vector3, seed_value: int, facing := Vector3.FORWARD, seek := true) -> bool:
	ride.free_ride_seed = seed_value
	var r: CharacterBody3D = await _riding_at(ride, at, facing)
	r.driver = Skis.new()
	await _standing(r)
	var w: CharacterBody3D = await _step_out(ride)
	if not ride.on_foot:
		return _check("stepped out", false)
	await _seconds(Walker.BINDINGS_S + 0.1)
	w.driver = Seeker.new(seed_value)
	if not seek:  # into the wall it's facing first: the pilot would otherwise turn off it at once
		w.driver = Walker.RandomWalk.new(seed_value)
		w.driver._way = w.heading
		w.driver._hold = 10.0
	var places = ride.free_ride_mode.free_places()
	var start: Vector3 = w.global_position
	var under := 0
	var low := INF
	var in_mesh := 0
	var overlaps := {}
	var seen_at := Vector3.INF
	var far := 0.0
	var walked := 0.0
	var last: Vector3 = w.global_position
	var modes := {}
	var climbed := 0.0
	var holds := 0
	var mantles := 0
	var falls := 0
	var stairs := 0
	var was_climbed: float = w.climbed_m
	var was_holds: int = w.holds_passed
	var was_mantles: int = w.mantles
	var was_falls: int = w.falls
	var was_stairs: int = w.stairs_taken.size()
	var roof_s := 0
	var worst := ""
	var n := int(WALK_S * Engine.physics_ticks_per_second)
	var t0 := Time.get_ticks_msec()
	var resets_seen: int = ride.free_ride_mode.session.resets.size()
	for i in n:
		await physics_frame
		var p: Vector3 = w.global_position
		var h: float = places.world.height(p.x, p.z)
		# place() zeroes the walker's own counts when the session puts it back: bank them first.
		if ride.free_ride_mode.session.resets.size() > resets_seen:
			resets_seen = ride.free_ride_mode.session.resets.size()
			was_climbed = 0.0
			was_holds = 0
			was_mantles = 0
			was_falls = 0
			was_stairs = 0
		climbed = maxf(climbed, climbed + w.climbed_m - was_climbed)
		was_climbed = w.climbed_m
		holds += w.holds_passed - was_holds
		was_holds = w.holds_passed
		mantles += w.mantles - was_mantles
		was_mantles = w.mantles
		falls += w.falls - was_falls
		was_falls = w.falls
		stairs += w.stairs_taken.size() - was_stairs
		was_stairs = w.stairs_taken.size()
		walked += Vector2(p.x - last.x, p.z - last.z).length()
		last = p
		far = maxf(far, Vector2(p.x - start.x, p.z - start.z).length())
		modes[w.mode] = modes.get(w.mode, 0) + 1
		if not is_nan(h):
			if p.y - h < low:
				worst = "at %s, mode %d, on a floor %s, moving %s, %d put-backs, ground by ray %.2f" % [p, w.mode, w.is_on_floor(), w.velocity, ride.free_ride_mode.session.resets.size(), _ground_by_ray(w, p)]
			low = minf(low, p.y - h)
			# The ground is what the terrain's collider says. On a slope its height read stands over the collider
			# by up to 0.3 m, and at a cliff's edge by 1 m, so a read only says where to ask the collider.
			if p.y < h - UNDER_READ_M or (p.y < h and p.y < _ground_by_ray(w, p) - UNDER_M):
				under += 1
			elif p.y > h + 3.0 and w.is_on_floor():
				roof_s += 1
		if i % CHECK_EVERY == 0:
			if _in_mesh(w):
				in_mesh += 1
				seen_at = p
			var o := _overlapping(w)
			if o != "" and w.mode != Walker.Mode.MANTLE:
				overlaps[o] = overlaps.get(o, 0) + 1
				seen_at = p
	print("  %.1f s to run: %.2f km in plan, up to %.0f m from its start; walking %.0f s, on steps %.0f s, climbing %.0f s, mantling %.0f s, on roofs %.0f s" % [
			(Time.get_ticks_msec() - t0) / 1000.0, walked / 1000.0, far, float(modes.get(Walker.Mode.WALK, 0)) / 60.0, float(modes.get(Walker.Mode.STAIRS, 0)) / 60.0,
			float(modes.get(Walker.Mode.CLIMB, 0)) / 60.0, float(modes.get(Walker.Mode.MANTLE, 0)) / 60.0, float(roof_s) / 60.0])
	print("  %.1f m climbed, %d holds, %d mantles, %d stairways walked to an end, %d falls, %d puts back: %s" % [climbed, holds, mantles, stairs, falls, ride.free_ride_mode.session.resets.size(), ride.free_ride_mode.session.resets.map(func(e): return e.why)])
	_met_stairs += stairs
	_met_climbed += climbed
	_met_mantles += mantles
	var ok := _check("in a mesh on %d of its looks%s" % [in_mesh, " (last at %s)" % seen_at if in_mesh > 0 else ""], in_mesh == 0)
	ok = _check("overlapping a wall on %s of its looks%s" % [str(overlaps) if overlaps else "none", " (last at %s)" % seen_at if overlaps else ""], overlaps.is_empty()) and ok
	ok = _check("under the ground on %d frames: at the lowest %.2f m over it (%s)" % [under, low, worst], under == 0) and ok
	ok = _check("it went somewhere: %.0f m walked" % walked, walked > 50.0) and ok
	ride._show_menu()
	return ok


## Whether the walker's chest is inside something closed. The colliders are one-sided, so a ray meets a closed
## mesh's faces only going into it. Along a line through the chest, more faces met coming in from the far end than
## going out to it means the chest is inside, up and on most sides, as an open shell may fool one line.
func _in_mesh(w: CharacterBody3D) -> bool:
	var p: Vector3 = w.global_position + Vector3.UP * 1.0
	var inside := 0
	for d in [Vector3.UP, Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
		var far: Vector3 = p + d * IN_MESH_M
		if _faces(w, far, p) > _faces(w, p, far):
			inside += 1
	return inside >= 4


## How many faces a line from a to b goes in through, leaving out the ground, which isn't closed.
func _faces(w: CharacterBody3D, a: Vector3, b: Vector3) -> int:
	var n := 0
	var from := a
	var way := (b - a).normalized()
	for i in FACES_MAX:
		var hit: Dictionary = _ray(w, from, b)
		if hit.is_empty():
			break
		if not (hit.collider is Node and hit.collider.get_class() == "Terrain3D"):
			n += 1
		from = hit.position + way * 0.02
	return n


## What a capsule pulled in by OVERLAP_R from the walker's is inside the skin of, but the ground and its rails.
func _overlapping(w: CharacterBody3D) -> String:
	var shape := CapsuleShape3D.new()
	shape.radius = Walker.RADIUS - OVERLAP_R + 0.1
	shape.height = 1.0
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = Walker.LAND_LAYER
	q.exclude = [w.get_rid()]
	q.transform = Transform3D(Basis.IDENTITY, w.global_position + Vector3.UP * 1.15)
	for h in w.get_world_3d().direct_space_state.intersect_shape(q, 8):
		var c = h.collider
		if c is Node and (c.is_in_group("rail") or c.get_class() == "Terrain3D"):
			continue
		return String(c.name) if c is Node else "a body with no node"
	return ""


## What a ray down at p meets first, the collider's own idea of the ground under it.
func _ground_by_ray(w: CharacterBody3D, p: Vector3) -> float:
	var hit: Dictionary = _ray(w, p + Vector3.UP * 3.0, p + Vector3.DOWN * 3.0)
	return hit.position.y if not hit.is_empty() else NAN


func _ray(w: CharacterBody3D, from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, Walker.LAND_LAYER, [w.get_rid()])
	return w.get_world_3d().direct_space_state.intersect_ray(q)


## The first wall of a style on a building of a height, seen from a street.
func _find_wall(ride: Node, w: CharacterBody3D, style: int, heights: Vector2) -> Dictionary:
	var found: Array = _find_walls(ride, w, style, heights, 1)
	return found[0] if not found.is_empty() else {"at": Vector3.ZERO, "n": Vector3.FORWARD, "top": 0.0, "height": 0.0}


## Up to count walls of a style on buildings of a height, each seen from a street in the downtown rectangle, with
## clear ground at its foot: {at (on the ground), n, top, height}.
func _find_walls(ride: Node, w: CharacterBody3D, style: int, heights: Vector2, count: int) -> Array:
	var places = ride.free_ride_mode.free_places()
	var out := []
	for q2 in places.streets:
		if not DOWNTOWN.has_point(q2):
			continue
		var g: float = places.world.height(q2.x, q2.y)
		if is_nan(g):
			continue
		var from := Vector3(q2.x, g + 1.2, q2.y)
		for i in 8:
			var d := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 8.0)
			var hit: Dictionary = _ray(w, from, from + d * 50.0)
			if hit.is_empty() or hit.normal.y > 0.2 or w.facades.style_at(hit) != style:
				continue
			var n := Vector3(hit.normal.x, 0.0, hit.normal.z).normalized()
			var at: Vector3 = hit.position + n * 0.6
			var ground: float = places.world.height(at.x, at.z)
			if is_nan(ground) or absf(ground + 1.2 - hit.position.y) > 3.0 or places.world.spot(at.x, ground, at.z) != 0:
				continue
			var back: Vector3 = hit.position - n * 1.0
			var roof: Dictionary = _ray(w, Vector3(back.x, ground + 500.0, back.z), Vector3(back.x, ground, back.z))
			if roof.is_empty() or roof.normal.y < 0.9:
				continue
			var height: float = roof.position.y - ground
			if height < heights.x or height > heights.y:
				continue
			out.append({"at": Vector3(at.x, ground, at.z), "n": n, "top": roof.position.y, "height": height})
			if out.size() >= count:
				return out
			break
	return out


## A post 3 m high and 0.3 m square standing on p, on the land's layer: something built, as a walker on a stairway reads it.
func _post(p: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = Walker.LAND_LAYER
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.3, 3.0, 0.3)
	cs.shape = box
	b.add_child(cs)
	current_scene.add_child(b)
	b.global_position = p + Vector3.UP * 1.5
	return b


## The pitch of the ground under a walker on a stairway, along the stairway: the height read 0.5 m either way.
func _steps_deg(places, w: CharacterBody3D) -> float:
	var at: Array = Walker.Stairs.at_s(w._stair, w._stair_s)
	var way := Vector3(at[1].x, 0.0, at[1].y)
	var a: Vector3 = w.global_position - way * 0.5
	var b: Vector3 = w.global_position + way * 0.5
	return rad_to_deg(atan(absf(places.world.height(b.x, b.z) - places.world.height(a.x, a.z))))


## Starts a free-ride at p and waits for it. The rider it's riding.
func _riding_at(ride: Node, p: Vector3, dir: Vector3) -> CharacterBody3D:
	ride.free_ride_mode.start_free_ride(p, dir)
	while ride.state != ride.State.RIDE:
		await physics_frame
	await physics_frame
	return ride.rider


func _standing(r: CharacterBody3D) -> void:
	var frames := 0
	while (not r.on_snow or r.velocity.length() > r.GETUP_V) and frames < 300:
		await physics_frame
		frames += 1


## F: out of the bindings, a Hold driving, past the wait.
func _step_out(ride: Node) -> CharacterBody3D:
	ride.rider.driver = Skis.new()
	await _standing(ride.rider)
	_press(KEY_F)
	await process_frame
	await process_frame
	if not ride.on_foot:
		print("  did not step out at %s: %.2f m/s, on snow %s" % [ride.rider.global_position, ride.rider.velocity.length(), ride.rider.on_snow])
	ride.walker.driver = Hold.new()
	return ride.walker


## On foot at a wall's foot, facing it, on its feet.
func _stand_at_wall(ride: Node, wall: Dictionary) -> void:
	ride._show_menu()
	await _riding_at(ride, wall.at, -wall.n)
	var w: CharacterBody3D = await _step_out(ride)
	await _seconds(Walker.BINDINGS_S + 0.2)
	w.heading = -wall.n
	var hold: Hold = w.driver
	hold.move = 0.3
	await _seconds(1.0)
	hold.move = 0.0
	await physics_frame


func _seconds(s: float) -> void:
	for i in int(s * Engine.physics_ticks_per_second):
		await physics_frame


func _press(key: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = key
	e.pressed = true
	Input.parse_input_event(e)
	var up := InputEventKey.new()
	up.physical_keycode = key
	up.pressed = false
	Input.parse_input_event(up)


func _check(what: String, cond: bool) -> bool:
	print("  %s: %s" % [what, "ok" if cond else "FAIL"])
	return cond
