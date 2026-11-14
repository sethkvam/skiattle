extends "res://scripts/ride_mode.gd"
## The free-ride's ride side (task P4, out of scripts/ride.gd): no course and no line to keep to, from anywhere picked on the
## map (scripts/map_overlay.gd). Off the map or sunk goes back to the nearest street or piste, and riding into an event's gate
## starts the event; leaving that comes back (ride.gd's hub_return). G opens the map, P lets the autopilot steer at random, H
## phones a heli (scripts/heli.gd) and Space skips its flight. F steps out of the bindings when about stopped, to walk, climb
## and click back in anywhere (scripts/walker.gd); on foot W/S walk, A/D turn, and Space mantles a ledge, takes hold of a wall,
## or lets go of it, and on a wall W/S go up and down and A/D along it. A free-ride can start on skins (tour_from()), gives the
## step-up a budget of height (ride.gd's STEP_UP_M), and runs time faster walking straight on skins (the lapse,
## follow_lapse()). The session, the places and the random pilot are scripts/free_ride.gd's.
##
## ride.gd keeps what its states and holds switch: the walker and on_foot (the walker's physics is switched in its
## _apply_holds()), the heli's flight (State.HELI ticks it), and the time scale, which reads the lapse here.

const Course = preload("res://scripts/course.gd")
const FreeRide = preload("res://scripts/free_ride.gd")
const MapOverlay = preload("res://scripts/map_overlay.gd")
const Heli = preload("res://scripts/heli.gd")
const Walker = preload("res://scripts/walker.gd")
const Features = preload("res://scripts/features.gd")

const FREE_COUNT_S := 1.0   # s before a free-ride starts, while Terrain3D builds the ground there
const LAPSE_MAX := 16       # the most the time lapse on skins runs simulated time to the real: a power of two, so each tick stays 1/60 s
const LAPSE_RAMP_S := 0.25  # real s between its doublings: from 1 to LAPSE_MAX in a second

var session                    # FreeRide.Session of the free-ride being ridden
var _places                    # FreeRide.Places of this map, read once it's wanted
var overlay                    # the map, made once it's wanted (scripts/map_overlay.gd)
var _free_pause := 0.0         # s left of waiting where the rider was put back
var _free_from := Vector3.INF  # where the free-ride started, for the pause's Restart
var _free_dir := Vector3.ZERO
var _free_skins := false       # ... and whether it started on skins
var heli_drops: Array = []     # what each drop was: {pos, kind, what, m, slope_deg, tried, search_ms, flight_m, moved_m}
var lapse := 1                 # simulated s a real second just now: over 1 only walking straight on skins in a free-ride
var _lapse_s := 0.0            # real s since it last doubled


## Starts the rider at pos already on skins, for a free-ride begun below the snow it came for: a bus
## stop, or a run's foot. In a free-ride the gates round pos wait till it has left them, as at any start. Returns false,
## riding, on a plank with no skins.
func tour_from(pos: Vector3, facing: Vector3) -> bool:
	ride.rider.place(pos, facing)
	if session:
		session.settle(pos)
	return ride.rider.put_on_skins()


## The time lapse (task D4): walking straight on skins with W in a free-ride, the climb passes faster, doubling every
## LAPSE_RAMP_S of real time up to LAPSE_MAX. Steering, S, W let go, leaving the snow (a walk off a ledge keeps its stride
## in the air), anything off skins or out of the ride brings real time back at once, so a kick turn turns at the speed it
## is steered and a fall falls at its own. A survival's slow time is never in a free-ride. ride.gd's _physics_process()
## calls it first on every frame, as it did when it was ride.gd's.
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


## Runs k simulated seconds to a real one (ride.gd's apply_time_scale()). k = 1 is the project's time.
func set_lapse(k: int) -> void:
	lapse = k
	_lapse_s = 0.0
	ride.apply_time_scale()


func free_places():
	if _places == null:
		_places = FreeRide.Places.new(ride.get_parent(), ride.terrain, ride.rider.get_world_3d().direct_space_state, ride.courses,
				ride.events_data.get("events", []), ride.maps.stops() if ride.maps else [])
		if ride.maps:
			for m in _places.kerbs():
				ride.maps.add_stop(m.pos, m.routes)
		Heli.add_lifts(_places)
	return _places


func map_overlay():
	if overlay == null:
		overlay = MapOverlay.new()
		ride.hud.add_child(overlay)
		overlay.setup(free_places(), ride.terrain)
		overlay.rider = ride.rider
	return overlay


## Whether the map is up, over the menu or the ride.
func map_shown() -> bool:
	return overlay != null and overlay.visible


## The map down, if it was ever made.
func hide_map() -> void:
	if overlay:
		overlay.show_map(false)


## Starts a free-ride at (at.x, at.z), or by the nearest street or piste if that's water or a roof, facing
## dir, or downhill, on skins if skins says so and the plank has them (tour_from()). With no place given it starts at the
## map's first run. This file is the ride's mode from here to the end_event() that ends it.
func start_free_ride(at := Vector3.INF, dir := Vector3.ZERO, skins := false) -> void:
	var rider: CharacterBody3D = ride.rider
	ride.end_event()
	ride.scoring.begin("")  # nothing scored and no meter, not the last run's: the boost is a race's (README, Playing)
	ride.hub_return = false
	if ride.maps:
		ride.maps.free_riding = true
	Features.set_course(ride.get_parent(), "")
	var places = free_places()
	session = FreeRide.Session.new(places)
	ride.mode = self
	rider.profile = FreeRide.cross_country(ride.profile)
	ride.hud.show_trick_keys()  # with the free-ride's own line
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
	map_overlay().bake()  # now, while the rider waits, rather than when G is pressed at speed
	ride.enter(ride.State.COUNT)
	ride.count = FREE_COUNT_S


## Puts the rider at a place Places gave, and the cameras and colliders with it.
func _place_free_ride(d: Dictionary) -> void:
	free_body().place(d.pos + Vector3.UP * Course.START_OVER_M, d.dir)
	ride.sunk_s = 0.0
	ride.hud.middle.text = ""
	ride.use_camera(ride.chase, true)
	if ride.trees:
		ride.trees.target = free_body()
		ride.trees.fill_now()


## A frame of the ride: nothing about a line, only the heart, the map's edge and the gates. Takes the whole frame.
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
	if ride.autopilot == null:  # a gate starts its event for the player, not for the autopilot wandering by
		var gate: Dictionary = session.gate_entered(ride.rider.global_position)
		if not gate.is_empty():
			ride.start_event(gate.event)
			ride.hub_return = not ride.active_event.is_empty()  # an event that didn't start leaves the ride as it was
	return true


## Off the map, sunk, or R: back on the nearest street or piste, waiting while Terrain3D builds the ground there.
func _free_ride_back(why: String) -> void:
	var rider: CharacterBody3D = ride.rider
	if lapse != 1:  # first, so the HUD's line below is timed at the project's ticks a second
		set_lapse(1)
	var skins: bool = not ride.on_foot and rider.on_skins() and not rider.changing_over()
	var stopped: bool = not ride.on_foot and rider.changing_over() and not rider.on_skins()  # on its way onto skins
	var d: Dictionary = session.back(why, free_body().global_position, free_body().heading)
	_place_free_ride(d)  # place() puts the rider back on its riding plank, and ends a change-over
	if skins:
		rider.put_on_skins()
	session.settle(d.pos)  # a gate it lands in, as a run's start often is, waits till it has been ridden out of
	ride.respawns += 1
	ride.hold_rider(ride.Hold.PUT_BACK, true)
	_free_pause = ride.SHUTTLE_PAUSE_S
	ride.hud.say("Back on the %s%s" % [d.kind, ", on skins" if skins else ": the change-over stopped, T for skins" if stopped else ""])


## Out of an event entered at its gate: free-ride goes on from where the rider is.
func back_to_hub() -> void:
	start_free_ride(ride.rider.global_position, ride.rider.heading)


## R: the put-back.
func reset() -> void:
	_free_ride_back("asked")


## The pause's Restart: a free-ride has no course, so it starts again from where it started, with the clock and the
## distance back at nothing.
func restart() -> void:
	start_free_ride(_free_from, _free_dir, _free_skins)


## G the map, H the heli and F the bindings.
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


func hud(h) -> void:
	h.update_free_ride()
	h.update_trick()


## P steers at random (scripts/free_ride.gd's RandomPilot).
func pilot():
	return FreeRide.RandomPilot.new(ride.free_ride_seed if ride.free_ride_seed >= 0 else Time.get_ticks_usec())


## A gate the autopilot stood in waits till the keys ride out of it.
func keys_back() -> void:
	session.settle(ride.rider.global_position)


## Whether B may board a bus in a free-ride (ride.gd's can_take_bus()): on foot too and in its second's count at the
## start, never in an event, one ridden into at a free-ride's gate included.
func boards_bus() -> bool:
	return ride.state in [ride.State.COUNT, ride.State.RIDE] and session != null and ride.active_event.is_empty()


## The bus takes the ride (ride.gd's hold_for_bus()): the map down, whether the rider got on on skins, for the next map's
## free-ride, and real time.
func board_bus() -> void:
	hide_map()
	if ride.maps:
		ride.maps.on_skins = session != null and not ride.on_foot and ride.rider.on_skins() and not ride.rider.changing_over()
	if lapse != 1:
		set_lapse(1)


## H in a free-ride: the map, with the ride held still, and a pick on it is the flight.
func phone_heli() -> void:
	if not ride.heli_open:
		ride.hud.say(Heli.LOCKED)
		return
	if _free_pause > 0.0:  # put back, waiting for the ground: as F waits, or the wait would freeze in the flight
		return
	_board_heli()
	map_overlay().pick(fly_heli, _heli_back, Heli.PROMPT)


## Flies to a pick {x, z, mark}, as the map hands it to the flight phone_heli() made, or as a test hands one over with
## no phone. On foot, the walker waits where it stands while the heli looks, boards from there, and rides from the
## drop (heli_dropped()); a search that finds nowhere leaves it on foot as it was.
func fly_heli(p: Dictionary) -> void:
	if ride.heli == null or ride.heli.phase != Heli.Phase.PICK:
		_board_heli()
	ride.heli.go(p)


## The one way onto the heli: the ride held and the riding HUD down (ENTER), no bus, and a flight at its first phase.
func _board_heli() -> void:
	if ride.heli:  # a pick while one flies: that one goes, machine, camera and all
		ride.heli.stop()
	ride.enter(ride.State.HELI)
	if ride.maps:
		ride.maps.held = true
	ride.heli = Heli.Flight.new(ride)


## The one way off the heli, dropped or not: riding again with the riding HUD up, held while a put-back's wait has time
## left (its own hold, kept through the flight), as it was when H was pressed. A flight that never took off (Esc on the
## map) goes with it.
func _heli_back() -> void:
	if ride.heli:
		ride.heli.stop()
		ride.heli = null
	if ride.maps:
		ride.maps.held = false
	if ride.trees:
		ride.trees.target = free_body()
		ride.trees.fill_now()
	free_body().visible = true  # a flight stopped after its pickup had it aboard
	ride.enter(ride.State.RIDE, {"riding": true})


func heli_failed() -> void:
	ride.heli = null
	_heli_back()
	ride.hud.say("No safe place to drop there")


## The door opens: the rider falls from the hover and lands as any rider lands.
func heli_dropped(f) -> void:
	var rider: CharacterBody3D = ride.rider
	ride.heli = null
	if ride.on_foot:  # aboard on foot: it lands on the plank, whose colliders fill at the drop, not where it stepped out
		rider.global_position = f.drop.pos
		_end_foot()
	heli_drops.append(f.drop.merged({"flight_m": f.flight_m, "moved_m": f.moved_m}))
	rider.visible = true
	_place_free_ride({"pos": f.drop.pos + Vector3.UP * (Heli.DROP_M - Course.START_OVER_M), "dir": f.drop.dir})
	rider.drop_for_real()
	session.settle(f.drop.pos)
	_heli_back()


## What's moving in this free-ride: the rider, or the walker it stepped out as.
func free_body() -> CharacterBody3D:
	return ride.walker if ride.on_foot else ride.rider


## F: out of the bindings if the rider can, or back into them. Not in the library's elevator while it carries the rider up
## (the owner's call of 2026-11-08): the walker would start in the empty shaft.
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
		ride.walker.clicked_in.connect(_click_in)  # in the walker's own step, as its bindings shut
	ride.set_driver(ride.Driver.KEYS)  # it's the keys when it clicks back in, whatever was steering it
	ride.on_foot = true
	ride.walker.step_out(rider.global_position, rider.heading, rider.velocity, rider.riding_profile())  # the skins come off with the plank
	ride.hold_rider(ride.Hold.FOOT, true)
	rider.visible = false
	_follow_body(ride.walker)


## Back in where the walker stands, facing the way it faces, on the same capsule: the speed is 0 on both sides.
func _click_in() -> void:
	var at: Vector3 = ride.walker.global_position
	var way: Vector3 = ride.walker.heading
	ride.rider.click_in(at, way)  # first: _end_foot() fills the trees' colliders round the rider
	_end_foot()
	session.settle(at)  # a gate it clicks in at waits till it has been ridden out of


## Rider back, walker away. The rider stays where it was until something places it.
func _end_foot() -> void:
	if not ride.on_foot:
		return
	ride.on_foot = false
	ride.walker.stop()
	ride.hold_rider(ride.Hold.FOOT, false)
	ride.rider.visible = true
	_follow_body(ride.rider)


## The camera, the trees' colliders and the map go with whichever body is out.
func _follow_body(body: CharacterBody3D) -> void:
	ride.chase.rider = body
	if ride.trees:
		ride.trees.target = body
		ride.trees.fill_now()
	if overlay:
		overlay.rider = body


## end_event()'s free-ride part, which it runs on every end, whatever was ridden, at the place in it where it always ran
## (the free-ride's end() has nothing more to do): the walker away, the cross-country plank back to the profile, the
## session over, the put-back's wait, the heli and the map let go.
func stop() -> void:
	_end_foot()
	if session:
		ride.rider.profile = ride.profile  # the cross-country copy lasts as long as the ride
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
