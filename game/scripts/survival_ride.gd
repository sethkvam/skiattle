extends "res://scripts/ride_mode.gd"
## Ride mode for zombie survival events ([code]survival.gd[/code]).
##
## Drives [code]Survival.Run[/code] each physics frame, binds level-up upgrade
## selection inputs, manages shuttles between open courses, tracks safe ground
## for put-backs, updates the survival HUD and zombie renderer, and records
## final survival time, kills, level, and medals.

const Autopilot = preload("res://scripts/autopilot.gd")
const Course = preload("res://scripts/course.gd")
const Rider = preload("res://scripts/rider.gd")
const Survival = preload("res://scripts/survival.gd")
const Hud = preload("res://scripts/hud.gd")

## Interval in seconds between recording the rider's last safe ground position.
const GROUND_EVERY_S := 1.0
## Horizontal metres short of a line's end that the autopilot's stop for the shuttle aims at, inside the
## marker's [code]Survival.SHUTTLE_R_M[/code] whichever way the stop misses.
const STOP_SHORT_M := 4.0
## Where the brake, the plank straight down the pitch to a line's end, takes off less than this (m/s²), the stop goes
## down in check turns (_check_turns()), and slows at this rate to its stand: the snowskate's from 17.8° on. Skis and
## the boards meet no such pitch in the city, where their brake takes off 1.2 or more.
const CHECK_A := 0.6
## The speed (m/s) check turns hold down such a pitch. At the 9 to 10 m/s it came to the Admiral Way cross's bend at,
## 125 m before its end, the snowskate slid 10 to 18 m off the line, where its edges couldn't hold the turn (task I23).
const CHECK_MS := 5.0
## The share of that speed the brake, once on, slows the rider to before it lets go, so it isn't on and off every tick.
const CHECK_OFF := 0.8
## Degrees off the line's direction a check turn steers for, back towards the line.
const CHECK_DEG := 60.0
## Metres of the line ahead whose pitch a check turn reads.
const CHECK_AHEAD_M := 10.0
## Input action names mapped to the three level-up upgrade slots.
const CHOICE_ACTIONS: Array[StringName] = [&"ride_choice_1", &"ride_choice_2", &"ride_choice_3"]

## Active [code]Survival.Run[/code] simulation (exposed as [code]ride.survival[/code]).
var run
## 3D zombie and pickup renderer ([code]Survival.View[/code]) attached to markers.
var view: Node3D
## Seconds remaining in the post-shuttle ground-loading pause.
var shuttle_pause := 0.0
## Last safe on-snow world position saved for put-backs.
var ground_at := Vector3.ZERO
## Rider heading at [member ground_at].
var ground_dir := Vector3.FORWARD
## Seconds elapsed since [member ground_at] was last refreshed.
var ground_s := 0.0
## Whether the autopilot's stop for the shuttle is one in check turns (_check_turns()).
var checking := false


## Registers keyboard (1, 2, 3) and gamepad D-pad (left, down, right) actions
## for selecting level-up upgrades if they are not yet in [code]InputMap[/code].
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


## Creates the [code]Survival.Run[/code] and city collision world for event
## [param e] starting on course [param c], slings the rifle, and returns the
## initial navigation line.
func start(e: Dictionary, c):
	var world = Survival.CityWorld.new(ride.terrain, ride.rider.get_world_3d().direct_space_state, Survival.sound_y(ride.get_parent()))
	run = Survival.Run.new(world, hash(e.id) ^ (ride.survival_seed if ride.survival_seed >= 0 else Time.get_ticks_usec()))
	run.instant_pick = ride.survival_instant
	var order: Array = e.get("shuttle", []).map(ride.course_named).filter(func(x): return x != null)
	run.add_courses(ride.open_courses(), order, c, Survival.join_s(e, c))
	carry_rifle()
	return Survival.way_on(e, c, ride.terrain)


## Records the initial safe ground position once the rider is placed.
func start_stage() -> void:
	_keep_ground()


## Advances the survival simulation, processes upgrade choices, updates time
## scale and zombie visuals, and handles shuttles, sinking, and off-map resets.
## Always returns true because survival owns its own course progression.
func follow(delta: float, _at: Dictionary) -> bool:
	var rider: CharacterBody3D = ride.rider
	run.tick(delta, rider.global_position, rider.velocity, rider.on_snow, Biathlon.effort(rider), Survival.carve_of(rider))
	for i in CHOICE_ACTIONS.size():
		if Input.is_action_just_pressed(CHOICE_ACTIONS[i]):
			run.choose(i)
			break  # take at most one choice per frame so an extra press cannot pick from an unseen next offer
	ride.apply_time_scale()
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
	if rider.global_position.y < (ride.low_y if is_nan(h) else h) - Course.OFF_MAP_M:  # check terrain height because holes can lie beneath decks
		reset()
		return true
	ground_s += delta
	if rider.on_snow and not rider.on_water and not rider.fallen and ground_s >= GROUND_EVERY_S:
		_keep_ground()
	ride.hud.middle.text = "Shuttle: hold still %.1f s" % (Survival.SHUTTLE_S - run.shuttle_s) if run.shuttle_s > 0.0 else ""
	if ride.autopilot:
		_stop_at_shuttle(delta)
	elif ride.stopping:
		ride.stop_stopping()
	return true


# Brakes the autopilot in time for the shuttle marker at the end of a course,
# and resumes driving if it stops short.
func _stop_at_shuttle(delta: float) -> void:
	var rider: CharacterBody3D = ride.rider
	var course = ride.course
	var end: Vector3 = course.points[-1]
	var to_end := Vector2(end.x - rider.global_position.x, end.z - rider.global_position.z).length()
	var left := maxf(course.length - ride.s, to_end)  # past the end, s stays clamped at length
	var spd: float = rider.velocity.length()
	if ride.stopping:
		if spd <= Survival.STOP_MS and to_end > Survival.SHUTTLE_R_M:  # stood outside the marker, round the end as the crow flies
			ride.stop_stopping()
		elif checking and spd > Survival.STOP_MS:
			_check_turns(spd, delta)
		else:
			rider.steer = 0.0
			rider.tuck = false
			rider.brake = true
		return
	var drop: float = rider.global_position.y - course.snow_at(course.length).y
	var stop := stop_m(rider.profile, spd, drop, left)
	if spd > check_ms(left) if is_inf(stop) else left <= stop + STOP_SHORT_M:
		checking = brake_a(rider.profile, drop, left) < CHECK_A
		ride.set_driver(ride.Driver.STOP)


# Stops for the shuttle down a pitch the brake can't hold with the plank straight down it. The autopilot goes on
# steering down the line, no faster than check_ms(). Where the line itself is that steep the brake turns the plank
# across it, back towards the line: the pull along the plank falls with the cosine of the turn, and the brake's
# friction doesn't. Steered back each time it crosses, it swings 1 to 2 m either side of the line. In the air the
# autopilot keeps the plank on its flight.
func _check_turns(spd: float, delta: float) -> void:
	var rider: CharacterBody3D = ride.rider
	var course = ride.course
	var most := check_ms(course.length - ride.s)  # none past the end, where s stays at the line's length
	if rider.brake:
		most *= CHECK_OFF
	ride.autopilot.drive(rider, delta)
	rider.tuck = false
	rider.brake = rider.brake or spd > most
	var on: float = minf(ride.s + CHECK_AHEAD_M, course.length)
	var drop: float = course.snow_at(on - CHECK_AHEAD_M).y - course.snow_at(on).y
	if not rider.brake or not rider.on_snow or brake_a(rider.profile, drop, CHECK_AHEAD_M) >= CHECK_A:
		return
	var at: float = minf(ride.s, course.length - 1.0)  # a line has no direction at its very end
	var dir: Vector3 = course.direction_at(at)
	dir = Vector3(dir.x, 0.0, dir.z).normalized()
	var right_of: float = (rider.global_position - course.point_at(at)).dot(dir.cross(Vector3.UP))
	var want := dir.rotated(Vector3.UP, deg_to_rad(CHECK_DEG if right_of > 0.0 else -CHECK_DEG))
	rider.steer = clampf(-rider.heading.signed_angle_to(want, Vector3.UP) * Autopilot.STEER_GAIN, -1.0, 1.0)


## The speed (m/s) a stop in check turns allows [param left] metres before a line's end: CHECK_MS, and from there on
## what CHECK_A takes off by STOP_SHORT_M before it.
static func check_ms(left: float) -> float:
	return minf(CHECK_MS, sqrt(2.0 * CHECK_A * maxf(left - STOP_SHORT_M, 0.0)))


## What the brake and the glide take off a rider on [param profile] (m/s²), g (μ cos θ − sin θ), the part of
## [code]Autopilot.carry_back()[/code]'s braking that isn't the air's, on snow that falls only along the line, the plank straight down a pitch that falls [param drop] metres in
## [param left] horizontal metres. Below zero the rider speeds up, where the pitch is steeper than atan μ: 34° on
## skis and the boards, 21° on the snowskate.
static func brake_a(profile: Resource, drop: float, left: float) -> float:
	return Rider.G * ((profile.mu_brake + profile.mu_glide) * left - drop) / maxf(sqrt(left * left + drop * drop), 1e-3)


## The horizontal metres the brake stops a rider on [param profile] in from [param spd] m/s, down the pitch from
## it to a line's end [param left] horizontal metres off and [param drop] metres below (negative above), or INF where
## the brake can't hold that pitch. Along the slope the brake takes brake_a() off and the air k v²
## ([code]Rider._drag()[/code], standing, as the stop stands), so v dv/dx = −(a + k v²) and the stop is
## ln(1 + k v² / a) / 2k along the slope. From 23 m/s that is 34 m on flat snow, and down the Admiral Way cross's
## 23° it is 74 m, 104 m by the brake alone, where the reckoning for flat snow this replaced gave 39 m (task I24).
static func stop_m(profile: Resource, spd: float, drop: float, left: float) -> float:
	var slope := sqrt(left * left + drop * drop)
	if slope < 1e-3:
		return 0.0
	var a := brake_a(profile, drop, left)
	if a <= 0.0:
		return INF
	var k: float = 0.5 * Rider.RHO * profile.cda_up / Rider.MASS
	return log(1.0 + k * spd * spd / a) / (2.0 * k) * left / slope


# Moves the rider to the start of the next shuttle course while pausing physics
# briefly for terrain collision to load there.
func _take_shuttle() -> void:
	var next = run.shuttle_ready
	run.moved()
	ride.stopping = false  # release stop state before set_line() restores the driver
	ride.set_line(next, 60.0)
	ride.hold_rider(ride.Hold.SHUTTLE, true)
	shuttle_pause = ride.SHUTTLE_PAUSE_S
	_keep_ground()
	ride.hud.say("Shuttle to %s" % next.name)


func _keep_ground() -> void:
	ground_s = 0.0
	ground_at = ride.rider.global_position
	ground_dir = ride.rider.heading


## Returns the rider to [member ground_at] and applies the survival put-back
## health penalty without resetting course progress.
func reset() -> void:
	run.put_back()
	ride.sunk_s = 0.0
	ride.rider.place(ground_at + Vector3.UP * Course.START_OVER_M, ground_dir)
	ride.respawns += 1
	ride.chase.snap()
	if ride.trees:
		ride.trees.fill_now()


## Saves survival time, kill count, level, and any medal to the career file, and
## displays the final summary on the HUD.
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


## Updates the survival HUD elements and trick line on [param h].
func hud(h) -> void:
	h.update_survival(run)
	h.update_trick()


## Places checkpoint gates, start/finish/shuttle banners for every open course,
## and attaches the zombie renderer into marker container [param m].
func markers(m) -> void:
	for c in ride.open_courses():
		m.gates(c, Survival.CHECKPOINT_M, Survival.CHECK_R_M, 1.0)
		m.banner(c, 0.0, "START", Color(0.1, 0.6, 0.2))
		m.banner(c, c.length, "FINISH", Color(0.85, 0.1, 0.1))
		m.banner(c, maxf(c.length - 6.0, 0.0), "SHUTTLE", Color(0.1, 0.35, 0.9), Survival.SHUTTLE_R_M)
	view = Survival.View.new()
	m.add_child(view)


## Returns an empty string because survival events do not use ghosts.
func ghost_key() -> String:
	return ""


## Awards survival XP when the rider lands tricks.
func landed(l: Dictionary) -> void:
	run.landed(l.result, l.tricks.size())


## Returns the simulation's current slow-motion time scale during level-up
## offers, or 0.0 when no survival run is active.
func time_scale() -> float:
	return run.speed if run else 0.0


## Releases the survival run, frees the zombie view, clears any shuttle hold,
## hides survival HUD elements, and removes the rifle.
func end() -> void:
	run = null
	if view:  # free immediately so frozen zombies do not remain behind the menu
		view.queue_free()
		view = null
	shuttle_pause = 0.0
	ride.hold_rider(ride.Hold.SHUTTLE, false)
	ride.hud.show_survival(false)
	drop_rifle()
