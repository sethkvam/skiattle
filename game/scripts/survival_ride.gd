extends "res://scripts/ride_mode.gd"
## The survival's ride side (task P3, out of scripts/ride.gd): its run (scripts/survival.gd's Run) made from the event,
## a frame of it with the level-up's keys, the shuttle between courses, the put-back to the last place on the ground, its
## HUD and markers, and its result. The run reads the rider and hands back only what the ride does anyway on any event:
## a drop at a course's start, a put-back, the brake at the finish line.

const Rider = preload("res://scripts/rider.gd")
const Survival = preload("res://scripts/survival.gd")
const Hud = preload("res://scripts/hud.gd")

const GROUND_EVERY_S := 1.0 # s between keeping the place to go back to
const OFF_MAP_M := 30.0     # m under the ground that counts as off the map
const CHOICE_ACTIONS: Array[StringName] = [&"ride_choice_1", &"ride_choice_2", &"ride_choice_3"]

var run                        # Survival.Run of the survival being ridden; ride.gd's `survival` reads it
var view: Node3D               # Survival.View: the zombies drawn, among the markers
var shuttle_pause := 0.0       # s left of waiting at a shuttle's drop
var ground_at := Vector3.ZERO  # the last place on the ground, and the way the rider was going there
var ground_dir := Vector3.FORWARD
var ground_s := 0.0            # s since it was kept


## A level-up takes one key per choice: 1, 2 and 3, or the D-pad's left, down and right.
static func add_choice_actions() -> void:
	var keys: Array[Key] = [KEY_1, KEY_2, KEY_3]
	var pad: Array[JoyButton] = [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT]
	for i in CHOICE_ACTIONS.size():
		if InputMap.has_action(CHOICE_ACTIONS[i]):
			continue
		InputMap.add_action(CHOICE_ACTIONS[i], 0.2)
		var e := InputEventKey.new()
		e.physical_keycode = keys[i]
		InputMap.action_add_event(CHOICE_ACTIONS[i], e)
		var b := InputEventJoypadButton.new()
		b.button_index = pad[i]
		InputMap.action_add_event(CHOICE_ACTIONS[i], b)


func start(e: Dictionary, c):
	var world = Survival.CityWorld.new(ride.terrain, ride.rider.get_world_3d().direct_space_state, Survival.sound_y(ride.get_parent()))
	run = Survival.Run.new(world, hash(e.id) ^ (ride.survival_seed if ride.survival_seed >= 0 else Time.get_ticks_usec()))
	run.instant_pick = ride.survival_instant
	var order: Array = e.get("shuttle", []).map(ride.course_named).filter(func(x): return x != null)
	run.add_courses(ride.open_courses(), order, c, Survival.join_s(e, c))
	var line = Survival.way_on(e, c, ride.terrain)
	carry_rifle()
	return line


func start_stage() -> void:
	_keep_ground()


## A frame of the run. Returns true: the line's own checkpoints and finish are the run's to decide.
func follow(delta: float, _at: Dictionary) -> bool:
	var rider: CharacterBody3D = ride.rider
	run.tick(delta, rider.global_position, rider.velocity, rider.on_snow, Biathlon.effort(rider), Survival.carve_of(rider))
	for i in CHOICE_ACTIONS.size():
		if Input.is_action_just_pressed(CHOICE_ACTIONS[i]):
			run.choose(i)
			break  # one choice a frame: a second key would take one from the next offer, which nobody has seen
	ride.apply_time_scale()  # the speed the run asks for now; the project's once it is over (finish(), DONE)
	view.sync(run, delta, rider.global_position + Vector3.UP * 0.2, -rider.velocity.normalized())
	if run.dead:
		ride.finish()
		return true
	if shuttle_pause > 0.0:
		shuttle_pause -= delta
		if shuttle_pause <= 0.0:
			ride.hold_rider(ride.Hold.SHUTTLE, false)
		return true
	if run.shuttle_ready != null:
		_take_shuttle()
		return true
	if rider.sunk:
		ride.sunk_s += delta
		ride.hud.middle.text = "Sunk: too slow to skim"
		if ride.sunk_s > ride.SUNK_S:
			reset()
		return true
	var h: float = ride.terrain.data.get_height(rider.global_position) if ride.terrain else NAN
	if rider.global_position.y < (ride.low_y if is_nan(h) else h) - OFF_MAP_M:  # a hole may have a deck over it
		reset()
		return true
	ground_s += delta
	if rider.on_snow and not rider.on_water and not rider.fallen and ground_s >= GROUND_EVERY_S:
		_keep_ground()
	ride.hud.middle.text = "Shuttle: hold still %.1f s" % (Survival.SHUTTLE_S - run.shuttle_s) if run.shuttle_s > 0.0 else ""
	if ride.autopilot:
		_stop_at_shuttle()
	elif ride.stopping:
		ride.stop_stopping()
	return true


## The autopilot's stop at the end of a line: braking in time for the marker, and on again if it comes
## to rest short of it, as it does for the biathlon's mat.
func _stop_at_shuttle() -> void:
	var rider: CharacterBody3D = ride.rider
	var course = ride.course
	var end: Vector3 = course.points[-1]
	var to_end := Vector2(end.x - rider.global_position.x, end.z - rider.global_position.z).length()
	var left := maxf(course.length - ride.s, to_end)  # past the end, s stays at it
	var spd: float = rider.velocity.length()
	if ride.stopping:
		rider.steer = 0.0
		rider.tuck = false
		rider.brake = true
		if spd <= Survival.STOP_MS and left > Survival.SHUTTLE_R_M:
			ride.stop_stopping()
		return
	var mu: float = rider.profile.mu_brake + rider.profile.mu_glide
	if left <= spd * spd / (2.0 * Rider.G * mu) + 4.0:
		ride.set_driver(ride.Driver.STOP)


## The shuttle takes the rider to the next course's start, the clock still running. The zombies round
## the last place are left behind.
func _take_shuttle() -> void:
	var next = run.shuttle_ready
	run.moved()
	ride.stopping = false  # the stop is over; set_line() gives the driving back
	ride.set_line(next, 60.0)
	ride.hold_rider(ride.Hold.SHUTTLE, true)
	shuttle_pause = ride.SHUTTLE_PAUSE_S
	_keep_ground()
	ride.hud.say("Shuttle to %s" % next.name)


func _keep_ground() -> void:
	ground_s = 0.0
	ground_at = ride.rider.global_position
	ground_dir = ride.rider.heading


## Off the map, sunk or R: back to the last place on the ground, for what that costs. The line stays
## as it was: leaving it costs nothing.
func reset() -> void:
	run.put_back()
	ride.sunk_s = 0.0
	ride.rider.place(ground_at + Vector3.UP * 0.15, ground_dir)
	ride.respawns += 1
	ride.chase.snap()
	if ride.trees:
		ride.trees.fill_now()


## The run is over: the time survived, the kills and the level, and the medal by the event's limits. A survival is one
## stage: it is over.
func result() -> bool:
	var r = run
	var id: String = ride.active_event.id
	var used: Array = ride.event_used()
	ride.career.keep(id, "survived_s", r.t, true, used)
	ride.career.keep(id, "kills", r.kills, true, used)
	ride.career.keep(id, "level", r.level, true, used)
	var medal := Events.medal_for_survival(r.t, ride.active_event.get("medals_survived_s", {}))
	if medal != "":
		ride.career.award(id, medal, used)
	ride.hud.choices.text = ""
	ride.hud.middle.text = "Survived %s\n%d kills, level %d%s" % [Hud.time(r.t), r.kills, r.level, ": %s medal" % medal if medal != "" else ""]
	return true


func hud(h) -> void:
	h.update_survival(run)
	h.update_trick()


## Every course on the map stays live, each with its checkpoints, its start, its finish and its shuttle; and the zombies'
## view among them.
func markers(m) -> void:
	for c in ride.open_courses():
		m.gates(c, Survival.CHECKPOINT_M, Survival.CHECK_R_M, 1.0)
		m.banner(c, 0.0, "START", Color(0.1, 0.6, 0.2))
		m.banner(c, c.length, "FINISH", Color(0.85, 0.1, 0.1))
		m.banner(c, maxf(c.length - 6.0, 0.0), "SHUTTLE", Color(0.1, 0.35, 0.9), Survival.SHUTTLE_R_M)
	view = Survival.View.new()
	m.add_child(view)


## No ghost: a survival has no line to race.
func ghost_key() -> String:
	return ""


func landed(l: Dictionary) -> void:
	run.landed(l.result, l.tricks.size())


## The level-up's slow time (Survival.Run's speed).
func time_scale() -> float:
	return run.speed if run else 0.0


func end() -> void:
	run = null
	if view:  # the markers stay till the next build, but the picker shouldn't stand among 300 frozen zombies
		view.queue_free()
		view = null
	shuttle_pause = 0.0
	ride.hold_rider(ride.Hold.SHUTTLE, false)
	ride.hud.show_survival(false)
	drop_rifle()
