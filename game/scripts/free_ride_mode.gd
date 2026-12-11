extends "res://scripts/ride_mode.gd"
## Ride mode for open-map free-ride exploration.
##
## Manages free-ride sessions ([code]free_ride.gd[/code]), the interactive map
## overlay ([code]map_overlay.gd[/code]), helicopter drops ([code]heli.gd[/code]),
## stepping out of bindings on foot ([code]walker.gd[/code]), touring skins with
## uphill time lapse, bus boarding, and seamless event entry through world gates
## (returning via [code]ride.hub_return[/code]).
##
## [code]ride.gd[/code] remains the single owner of [code]walker[/code] and
## [code]rider[/code] physics holds, [code]State.HELI[/code] ticking, and
## [code]Engine.time_scale[/code] updates.

const Course = preload("res://scripts/course.gd")
const FreeRide = preload("res://scripts/free_ride.gd")
const MapOverlay = preload("res://scripts/map_overlay.gd")
const Heli = preload("res://scripts/heli.gd")
const Walker = preload("res://scripts/walker.gd")
const Features = preload("res://scripts/features.gd")

## Countdown duration in seconds before a free-ride starts, giving Terrain3D
## time to build collision around the drop point.
const FREE_COUNT_S := 1.0
## Maximum time-lapse multiplier while walking straight uphill on skins. Must
## remain a power of two so each physics step stays exactly 1/60 s.
const LAPSE_MAX := 16
## Real-time seconds between each doubling of the skins time-lapse factor.
const LAPSE_RAMP_S := 0.25

## Active [code]FreeRide.Session[/code], or null outside free-ride.
var session
var _places                    # cached FreeRide.Places built lazily per map
## Interactive [code]MapOverlay[/code] control created lazily on first request.
var overlay
var _free_pause := 0.0         # remaining seconds waiting for terrain after a put-back
var _free_from := Vector3.INF  # initial start position for pause-menu Restart
var _free_dir := Vector3.ZERO
var _free_skins := false       # whether the current free-ride started on skins
## Recorded history of completed helicopter drops:
## [code][{pos, kind, what, m, slope_deg, tried, search_ms, flight_m, moved_m}][/code].
var heli_drops: Array = []
## Current simulated-to-real time multiplier (greater than 1 only while walking
## straight on skins in free-ride).
var lapse := 1
var _lapse_s := 0.0            # real-time seconds accumulated since last lapse doubling


## Places the rider at [param pos] facing [param facing] already on touring
## skins, disarming any surrounding event gates. Returns false on profiles
## without skins.
func tour_from(pos: Vector3, facing: Vector3) -> bool:
	ride.rider.place(pos, facing)
	if session:
		session.settle(pos)
	return ride.rider.put_on_skins()


## Updates the uphill skins time-lapse multiplier each physics frame.
##
## Holding tuck (W) straight uphill on snow on skins ramps simulated time by
## powers of two up to [constant LAPSE_MAX]. Steering, braking, releasing W,
## leaving snow, or leaving free-ride immediately restores real time.
func follow_lapse(delta: float) -> void:
	var rider: CharacterBody3D = ride.rider
	var on: bool = session != null and ride.state == ride.State.RIDE and not ride.on_foot and _free_pause <= 0.0 \
			and rider.driver == ride.keys and rider.on_snow and rider.walking() and rider.tuck and rider.steer == 0.0 and not rider.brake
	if not on:
		if lapse != 1:
			set_lapse(1)
		return
	_lapse_s += delta / lapse
	if _lapse_s >= LAPSE_RAMP_S and lapse < LAPSE_MAX:
		set_lapse(lapse * 2)


## Sets the time-lapse multiplier to [param k] (1 restores real time) and asks
## [code]ride.gd[/code] to apply the updated engine time scale.
func set_lapse(k: int) -> void:
	lapse = k
	_lapse_s = 0.0
	ride.apply_time_scale()


## Returns the map's [code]FreeRide.Places[/code] spatial index, building it
## lazily and registering kerbside bus stops and heli lift landmarks once.
func free_places():
	if _places == null:
		_places = FreeRide.Places.new(ride.get_parent(), ride.terrain, ride.rider.get_world_3d().direct_space_state, ride.courses,
				ride.events_data.get("events", []), ride.maps.stops() if ride.maps else [])
		if ride.maps:
			for m in _places.kerbs():
				ride.maps.add_stop(m.pos, m.routes)
		Heli.add_lifts(_places)
	return _places


## Returns the map overlay control, creating and attaching it to the HUD on
## first call.
func map_overlay():
	if overlay == null:
		overlay = MapOverlay.new()
		ride.hud.add_child(overlay)
		overlay.setup(free_places(), ride.terrain)
		overlay.rider = ride.rider
	return overlay


## Returns true if the map overlay is currently visible.
func map_shown() -> bool:
	return overlay != null and overlay.visible


## Hides the map overlay if it has been instantiated.
func hide_map() -> void:
	if overlay:
		overlay.show_map(false)


## Starts a free-ride at [param at] facing [param dir] (defaulting to the map's
## first run start if [param at] is [constant Vector3.INF]). Falls back to the
## nearest clear street or piste if obstructed, and equips skins when
## [param skins] is true and supported by the rider profile.
func start_free_ride(at := Vector3.INF, dir := Vector3.ZERO, skins := false) -> void:
	var rider: CharacterBody3D = ride.rider
	ride.end_event()
	ride.scoring.begin("")  # disable trick scoring and boost meter in free-ride
	ride.hub_return = false
	if ride.maps:
		ride.maps.free_riding = true
	Features.set_course(ride.get_parent(), "")
	var places = free_places()
	session = FreeRide.Session.new(places)
	ride.mode = self
	rider.profile = FreeRide.cross_country(ride.profile)
	ride.hud.show_trick_keys()  # refresh HUD with free-ride key hints
	ride.tour_allowed = true
	if at.x == INF:
		at = places.marks[0].pos
		dir = places.marks[0].dir
	_free_from = at
	_free_dir = dir
	_free_skins = skins
	ride.course = null
	ride.picker.visible = false
	ride.markers.clear()
	for g in places.gates:
		ride.markers.banner_at(g.pos, g.dir, g.name, MapOverlay.COLOR_GATE)
	rider.visible = true
	ride.set_driver(ride.Driver.NONE)
	ride.clock = 0.0
	_place_free_ride(places.drop_at(at.x, at.z, dir))
	ride.respawns = 0
	if skins:
		tour_from(rider.global_position, rider.heading)
	session.settle(rider.global_position)
	map_overlay().bake()  # bake map image during the start pause rather than mid-ride
	ride.enter(ride.State.COUNT)
	ride.count = FREE_COUNT_S


# Places the active body (rider or walker) at destination d and snaps camera
# and tree colliders to it.
func _place_free_ride(d: Dictionary) -> void:
	free_body().place(d.pos + Vector3.UP * Course.START_OVER_M, d.dir)
	ride.sunk_s = 0.0
	ride.hud.middle.text = ""
	ride.use_camera(ride.chase, true)
	if ride.trees:
		ride.trees.target = free_body()
		ride.trees.fill_now()


## Advances one free-ride physics frame: updates session telemetry, put-back
## pause, off-map and water resets, and event-gate entry. Always returns true
## because free-ride has no course line.
func frame(delta: float) -> bool:
	ride.clock += delta
	session.tick(delta, free_body())
	if _free_pause > 0.0:
		_free_pause -= delta
		if _free_pause <= 0.0:
			ride.hold_rider(ride.Hold.PUT_BACK, false)
		return true
	var why: String = session.why_back(free_body(), delta)
	if why != "":
		_free_ride_back(why)
		return true
	if ride.on_foot:
		ride.hud.middle.text = "Too deep to walk" if session.sinking() else ""
		return true
	ride.hud.middle.text = "Sunk: too slow to skim" if session.sinking() else ""
	if ride.autopilot == null:  # event gates only launch for manual riders, not wandering autopilot
		var gate: Dictionary = session.gate_entered(ride.rider.global_position)
		if not gate.is_empty():
			ride.start_event(gate.event)
			ride.hub_return = not ride.active_event.is_empty()
	return true


# Recovers the rider or walker to the nearest clear street or piste and holds
# physics briefly while terrain collision builds there.
func _free_ride_back(why: String) -> void:
	var rider: CharacterBody3D = ride.rider
	if lapse != 1:  # restore real time first so the HUD toast duration is timed normally
		set_lapse(1)
	var skins: bool = not ride.on_foot and rider.on_skins() and not rider.changing_over()
	var stopped: bool = not ride.on_foot and rider.changing_over() and not rider.on_skins()  # interrupted mid change-over onto skins
	var d: Dictionary = session.back(why, free_body().global_position, free_body().heading)
	_place_free_ride(d)  # place() resets the rider to riding mode and cancels any change-over
	if skins:
		rider.put_on_skins()
	session.settle(d.pos)  # disarm any event gate at the recovery point until ridden clear
	ride.respawns += 1
	ride.hold_rider(ride.Hold.PUT_BACK, true)
	_free_pause = ride.SHUTTLE_PAUSE_S
	ride.hud.say("Back on the %s%s" % [d.kind, ", on skins" if skins else ": the change-over stopped, T for skins" if stopped else ""])


## Resumes free-ride from the rider's current world position after leaving an
## event that was entered via a world gate.
func back_to_hub() -> void:
	start_free_ride(ride.rider.global_position, ride.rider.heading)


## Handles the reset input (R) by putting the rider back on the nearest street
## or piste.
func reset() -> void:
	_free_ride_back("asked")


## Restarts the free-ride from its original starting position, direction, and
## skins state.
func restart() -> void:
	start_free_ride(_free_from, _free_dir, _free_skins)


## Handles free-ride input actions: G toggles the map, H phones the helicopter,
## and F steps out of or back into bindings.
func input(event: InputEvent) -> bool:
	if event.is_action_pressed("ride_map"):
		map_overlay().show_map(not overlay.visible)
	elif event.is_action_pressed("ride_heli") and ride.state == ride.State.RIDE:
		phone_heli()
	elif event.is_action_pressed("ride_foot") and ride.state == ride.State.RIDE:
		_toggle_foot()
	else:
		return false
	return true


## Updates the free-ride HUD lines and trick line on [param h].
func hud(h) -> void:
	h.update_free_ride()
	h.update_trick()


## Creates a seeded [code]FreeRide.RandomPilot[/code] for free-ride autopilot.
func pilot():
	return FreeRide.RandomPilot.new(ride.free_ride_seed if ride.free_ride_seed >= 0 else Time.get_ticks_usec())


## Disarms any event gate the rider is standing inside when returning from
## autopilot to manual control.
func keys_back() -> void:
	session.settle(ride.rider.global_position)


## Returns true if boarding a bus is permitted in the current free-ride state.
func boards_bus() -> bool:
	return ride.state in [ride.State.COUNT, ride.State.RIDE] and session != null and ride.active_event.is_empty()


## Prepares free-ride state for boarding a bus: closes the map, records whether
## the rider boarded on skins for arrival, and restores real time.
func board_bus() -> void:
	hide_map()
	if ride.maps:
		ride.maps.on_skins = session != null and not ride.on_foot and ride.rider.on_skins() and not ride.rider.changing_over()
	if lapse != 1:
		set_lapse(1)


## Opens the helicopter drop picker on the map overlay if the helicopter is
## unlocked and no put-back wait is active.
func phone_heli() -> void:
	if not ride.heli_open:
		ride.hud.say(Heli.LOCKED)
		return
	if _free_pause > 0.0:  # wait for ground build to finish before entering heli state
		return
	_board_heli()
	map_overlay().pick(fly_heli, _heli_back, Heli.PROMPT)


## Launches a helicopter flight to map pick [param p] ([code]{x, z, mark}[/code]).
## If on foot, the walker boards from its position and lands on skis or board at
## the drop point, staying on foot only if no safe drop site is found.
func fly_heli(p: Dictionary) -> void:
	if ride.heli == null or ride.heli.phase != Heli.Phase.PICK:
		_board_heli()
	ride.heli.go(p)


# Enters State.HELI, holds bus prompts, and starts a new Heli.Flight.
func _board_heli() -> void:
	if ride.heli:  # cancel any active flight before starting a replacement
		ride.heli.stop()
	ride.enter(ride.State.HELI)
	if ride.maps:
		ride.maps.held = true
	ride.heli = Heli.Flight.new(ride)


# Exits State.HELI back to riding, restoring tree colliders and body visibility.
func _heli_back() -> void:
	if ride.heli:
		ride.heli.stop()
		ride.heli = null
	if ride.maps:
		ride.maps.held = false
	if ride.trees:
		ride.trees.target = free_body()
		ride.trees.fill_now()
	free_body().visible = true  # restore body hidden while aboard the helicopter
	ride.enter(ride.State.RIDE, {"riding": true})


## Called by [code]Heli.Flight[/code] when no safe landing spot exists near the
## chosen map point.
func heli_failed() -> void:
	ride.heli = null
	_heli_back()
	ride.hud.say("No safe place to drop there")


## Called by [code]Heli.Flight[/code] at drop release: clicks any on-foot rider
## back into bindings, places the rider at drop height, and resumes riding.
func heli_dropped(f) -> void:
	var rider: CharacterBody3D = ride.rider
	ride.heli = null
	if ride.on_foot:  # move rider before _end_foot() so tree colliders fill at the drop site
		rider.global_position = f.drop.pos
		_end_foot()
	heli_drops.append(f.drop.merged({"flight_m": f.flight_m, "moved_m": f.moved_m}))
	rider.visible = true
	_place_free_ride({"pos": f.drop.pos + Vector3.UP * (Heli.DROP_M - Course.START_OVER_M), "dir": f.drop.dir})
	rider.drop_for_real()
	session.settle(f.drop.pos)
	_heli_back()


## Returns the currently controlled character body: [code]ride.walker[/code]
## when on foot, or [code]ride.rider[/code] otherwise.
func free_body() -> CharacterBody3D:
	return ride.walker if ride.on_foot else ride.rider


# Toggles between riding and walking on foot (F). Disallowed during put-back
# pauses and while riding a moving secret-building elevator.
func _toggle_foot() -> void:
	if _free_pause > 0.0:
		return
	if ride.is_held(ride.Hold.LIFT):
		ride.hud.say("Not while the elevator moves")
		return
	if ride.on_foot:
		var why: String = ride.walker.click_in()
		if why != "":
			ride.hud.say(why)
	elif ride.rider.can_step_out():
		_step_out()
	else:
		ride.hud.say("Stop to step out of the bindings")


func _step_out() -> void:
	var rider: CharacterBody3D = ride.rider
	if ride.walker == null:
		ride.walker = Walker.new()
		ride.walker.name = "Walker"
		ride.get_parent().add_child(ride.walker)
		ride.walker.setup(String(ride.get_parent().get_meta("map_key", "seattle")))
		ride.walker.refused.connect(ride.hud.say)
		ride.walker.clicked_in.connect(_click_in)
	ride.set_driver(ride.Driver.KEYS)  # always return to manual control when clicking back in
	ride.on_foot = true
	ride.walker.step_out(rider.global_position, rider.heading, rider.velocity, rider.riding_profile())
	ride.hold_rider(ride.Hold.FOOT, true)
	rider.visible = false
	_follow_body(ride.walker)


# Places the rider where the walker stood when click-in finishes and disarms
# any event gate at that spot.
func _click_in() -> void:
	var at: Vector3 = ride.walker.global_position
	var way: Vector3 = ride.walker.heading
	ride.rider.click_in(at, way)  # place rider before _end_foot() refreshes tree colliders
	_end_foot()
	session.settle(at)


# Hides the walker, releases the FOOT hold, and restores rider visibility.
func _end_foot() -> void:
	if not ride.on_foot:
		return
	ride.on_foot = false
	ride.walker.stop()
	ride.hold_rider(ride.Hold.FOOT, false)
	ride.rider.visible = true
	_follow_body(ride.rider)


# Points the chase camera, tree colliders, and map overlay at body.
func _follow_body(body: CharacterBody3D) -> void:
	ride.chase.rider = body
	if ride.trees:
		ride.trees.target = body
		ride.trees.fill_now()
	if overlay:
		overlay.rider = body


## Cleans up all free-ride state on every event or run teardown: exits foot
## mode, restores the non-cross-country profile, clears put-back holds, stops
## any helicopter flight, and hides the map overlay.
func stop() -> void:
	_end_foot()
	if session:
		ride.rider.profile = ride.profile  # discard temporary cross-country profile duplicate
	session = null
	ride.hud.show_trick_keys()
	_free_pause = 0.0
	ride.hold_rider(ride.Hold.PUT_BACK, false)
	if ride.heli:
		ride.heli.stop()
		ride.heli = null
	if ride.maps:
		ride.maps.held = false
	hide_map()
