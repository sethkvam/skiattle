# Headless check of free-ride (scripts/free_ride.gd, scripts/map_overlay.gd, the mode in scripts/ride.gd):
#   1. pushing 60 s along a flat street reaches the cited cross-country speed within 10 %, and the heart
#      rises with the push and falls at rest; the pace lasts only as long as the free-ride;
#   2. the map holds the runs' starts, the bus stops and the event gates, and a pick on it starts a ride
#      there, or by the nearest street if that's water or a roof;
#   3. off the map or sunk goes back to the nearest street, and being far from every line doesn't;
#   4. riding into each gate starts its event, leaving it comes back to the ride, and the autopilot doesn't;
#      Esc pauses a free-ride and such an event, Restart and the way out do what the panel says;
#   5. 5 minutes with the autopilot steering at random, on the flat in Georgetown and on West Seattle's hills
#      on skis, and at Stevens Pass on the board after taking the bus there: no reset except off the map or
#      sunk. Then the bus back;
#   6. a flip key held from before GO lands clean with no trick on a run's first start, Restart, R, a free-ride's start and
#      put-back and a bus trip, is still dead in the jump after, and flips once let go and pressed again (task T7).
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_free_ride.gd
# The files it writes are in a scratch folder (tools/scratch.gd), never the player's.
extends SceneTree

const Biathlon = preload("res://scripts/biathlon.gd")
const Events = preload("res://scripts/events.gd")
const FreeRide = preload("res://scripts/free_ride.gd")
const Scoring = preload("res://scripts/scoring.gd")
const Scratch = preload("res://tools/scratch.gd")

## Staunton et al. (2022), Table 4: men in a FIS freestyle distance race, flat section S9, lap 2, 6.8 +- 0.5 m/s.
const CITED_MS := 6.8
const WITHIN := 0.1
const PUSH_S := 60.0
const REST_S := 60.0
const SESSION_S := 300.0
const OFF_RESET_M := 60.0     # ride.gd: what a timed run puts a rider back for
## South Michigan Street, west to east: the flattest straight street of 800 m or more that ground is read
## under with nothing over it (1.0 m of relief in the engine in 868 m, the steepest 5 m rising 0.13 m).
const STREET_A := Vector3(-64.0, 0.0, 5738.0)
const STREET_B := Vector3(742.0, 0.0, 5415.0)
const STREET_OFF_M := 5.0     # m off the street's line that would mean it wasn't the street it rode
const FLAT_RELIEF_M := 1.5    # m between the lowest and highest ground ridden, on a street this test calls flat
const ELLIOTT_BAY := Vector3(-2500.0, 0.0, -500.0)
const LAKE_UNION := Vector3(-600.0, 0.0, -4000.0)
const FAR_OFF := Vector3(1800.0, 0.0, 1800.0)  # Beacon Hill, with no run near
const SESSIONS := [["Georgetown's flat streets", STREET_B, 11], ["West Seattle's hills", Vector3(-5000.0, 0.0, 3700.0), 5]]
const STEVENS_SEED := 7
const SESSION_MOVED_M := 300.0  # m ridden in a session that shows it went somewhere: hills hold it to walking pace
const FLIP_KEY := "ride_flip_front"


## Pushes, or stops, along a straight line to aim.
class Pusher:
	var aim := Vector3.ZERO
	var push := true

	func _init(to: Vector3) -> void:
		aim = to

	func drive(r, _delta: float) -> void:
		var want: Vector3 = aim - r.global_position
		want.y = 0.0
		r.steer = clampf(-r.heading.signed_angle_to(want.normalized(), Vector3.UP) * 2.5, -1.0, 1.0) if want.length() > 1.0 else 0.0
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
	for section in [_keys_at_go, _flat_push, _the_map, _put_back, _gates, _the_pause, _city_sessions]:
		var t1 := Time.get_ticks_msec()
		ok = await section.call(ride) and ok
		print("  in %.1fs" % ((Time.get_ticks_msec() - t1) / 1000.0))
	var t2 := Time.get_ticks_msec()
	ok = await _by_bus(maps, ride) and ok
	print("  in %.1fs" % ((Time.get_ticks_msec() - t2) / 1000.0))
	print("free ride: %s in %.1fs" % ["PASS" if ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if ok else 1)


## A flip key held from before GO (task T7), first of all so the first start is the first this rider rides: on a run's first start,
## Restart under the pause and R, then a free-ride's start and its put-back. The bus trip is in _by_bus().
func _keys_at_go(ride: Node) -> bool:
	print("A flip key held at GO")
	Input.action_press(FLIP_KEY)
	ride._start(ride.courses[0])
	await _until_riding(ride)
	var ok := await _came_down(ride, "the first start")
	Input.action_press(FLIP_KEY)
	await _tap(KEY_ESCAPE)
	(ride._pause.find_child("Restart", true, false) as Button).pressed.emit()
	await physics_frame
	await physics_frame
	await _until_riding(ride)
	ok = await _came_down(ride, "Restart, under the pause") and ok
	Input.action_press(FLIP_KEY)
	await _tap(KEY_R)
	ok = await _came_down(ride, "R") and ok
	ride._show_menu()
	await physics_frame
	Input.action_press(FLIP_KEY)
	ride.start_free_ride(FAR_OFF)
	await _until_riding(ride)
	ok = await _came_down(ride, "a free-ride's start") and ok
	Input.action_press(FLIP_KEY)
	await _tap(KEY_R)
	while not ride.rider.is_physics_processing():  # the wait while the ground builds there
		await physics_frame
	ok = await _came_down(ride, "a free-ride's put-back") and ok
	return ok


## With the flip key down since before the rider was placed: it comes down clean, with no trick and no points, stays up on the snow, and
## in the air of a jump the key still does nothing. Let go and pressed again in that air, it flips. Leaves the key up.
func _came_down(ride: Node, what: String) -> bool:
	var r: CharacterBody3D = ride.rider
	for i in 2 * Engine.physics_ticks_per_second:
		if r.on_snow:
			break
		await physics_frame
	for i in 3:
		await physics_frame
	var l: Dictionary = r.landings[0] if not r.landings.is_empty() else {"result": "clean", "tricks": []}  # under 0.15 s in the air isn't a landing
	var ok := _check("%s: the key held through the drop, it lands %s %s for %d points, %d crashes, down %s" % [what, l.result, l.tricks, Scoring.landing_points(l), r.crashes.size(), r.fallen],
			r.driver == ride._keys and r.on_snow and l.result == "clean" and l.tricks.is_empty() and Scoring.landing_points(l) == 0 and r.crashes.is_empty() and not r.fallen)
	Input.action_press("ride_jump")
	for i in 30:
		await physics_frame
	Input.action_release("ride_jump")
	for i in Engine.physics_ticks_per_second:
		await physics_frame
		if not r.on_snow:
			break
	for i in 5:
		await physics_frame
	var dead: float = rad_to_deg(r._air_pitch)
	var air: bool = not r.on_snow
	Input.action_release(FLIP_KEY)
	await physics_frame
	Input.action_press(FLIP_KEY)
	for i in 5:
		await physics_frame
	var turned: float = rad_to_deg(r._air_pitch)
	Input.action_release(FLIP_KEY)
	return _check("  in the jump after it: %.0f° still held, %.0f° let go and pressed again" % [dead, turned], air and not r.on_snow and dead == 0.0 and turned > 20.0) and ok


func _flat_push(ride: Node) -> bool:
	print("Pushing on the flat")
	var dir := (STREET_B - STREET_A).normalized()
	ride.start_free_ride(STREET_A, dir)
	await _until_riding(ride)
	var r: CharacterBody3D = ride.rider
	var pusher := Pusher.new(STREET_B)
	r.driver = pusher
	var bpm0: float = ride.free_ride.heart.bpm
	var frames := int(PUSH_S * Engine.physics_ticks_per_second)
	var low := INF
	var high := -INF
	var off := 0.0
	var tail := 0.0
	var tail_n := 0
	var up_s := -1.0
	var line := "   "
	for i in frames:
		await physics_frame
		var p: Vector3 = r.global_position
		var h: float = ride._terrain.data.get_height(p)
		low = minf(low, h)
		high = maxf(high, h)
		off = maxf(off, _off_line(p, STREET_A, STREET_B))
		var v: float = Vector2(r.velocity.x, r.velocity.z).length()
		if up_s < 0.0 and v >= CITED_MS * (1.0 - WITHIN):
			up_s = (i + 1) / float(Engine.physics_ticks_per_second)
		if i >= frames - 10 * Engine.physics_ticks_per_second:
			tail += v
			tail_n += 1
		if (i + 1) % (10 * Engine.physics_ticks_per_second) == 0:
			line += "  %d s: %.2f m/s, %d bpm" % [(i + 1) / Engine.physics_ticks_per_second, v, roundi(ride.free_ride.heart.bpm)]
	print(line)
	var v_end: float = Vector2(r.velocity.x, r.velocity.z).length()
	var mean: float = tail / tail_n
	var bpm1: float = ride.free_ride.heart.bpm
	var ok := _check("%.0f s of pushing on %s: %.2f m/s at the end, %.2f over its last 10 s, the cited %.1f +- %.0f %% (%.2f to %.2f), reached in %.1f s" % [
			PUSH_S, ride.rider.profile.name, v_end, mean, CITED_MS, WITHIN * 100.0, CITED_MS * (1.0 - WITHIN), CITED_MS * (1.0 + WITHIN), up_s],
			absf(v_end - CITED_MS) <= CITED_MS * WITHIN and absf(mean - CITED_MS) <= CITED_MS * WITHIN)
	ok = _check("a flat street: %.2f m of relief under %.0f m ridden, at most %.1f m off its line, %d falls" % [high - low, r.global_position.distance_to(STREET_A), off, r.crashes.size()],
			high - low <= FLAT_RELIEF_M and off <= STREET_OFF_M and r.crashes.is_empty()) and ok
	# Biathlon.Heart's own terms: towards SKATE_EFFORT and a little for speed, at TAU_UP_S. The street's small
	# rises add a little more, the same way.
	var want: float = lerpf(Biathlon.HR_REST, Biathlon.HR_MAX, Biathlon.SKATE_EFFORT + Biathlon.SPEED_EFFORT * v_end / Biathlon.SPEED_REF_MS)
	var bpm_due: float = want + (bpm0 - want) * exp(-PUSH_S / Biathlon.TAU_UP_S)
	ok = _check("the heart rises with the push: %d to %d bpm in %.0f s (%d due)" % [roundi(bpm0), roundi(bpm1), PUSH_S, roundi(bpm_due)],
			bpm1 > bpm0 + 50.0 and absf(bpm1 - bpm_due) < 5.0) and ok
	pusher.push = false
	while r.velocity.length() > 0.05:
		await physics_frame
	var bpm2: float = ride.free_ride.heart.bpm
	for i in int(REST_S * Engine.physics_ticks_per_second):
		await physics_frame
	var bpm3: float = ride.free_ride.heart.bpm
	var rest_due: float = Biathlon.HR_REST + (bpm2 - Biathlon.HR_REST) * exp(-REST_S / Biathlon.TAU_DOWN_S)
	ok = _check("and falls at rest: %d to %d bpm in %.0f s (%d due)" % [roundi(bpm2), roundi(bpm3), REST_S, roundi(rest_due)],
			absf(bpm3 - rest_due) < 3.0) and ok
	return ok


func _the_map(ride: Node) -> bool:
	print("The map")
	var o = ride._map_overlay()
	var t0 := Time.get_ticks_msec()
	var places = ride._free_places()
	var marks: Array = places.marks
	var runs: Array = marks.filter(func(m): return m.kind == "run")
	var stops: Array = marks.filter(func(m): return m.kind == "stop")
	var gates: Array = marks.filter(func(m): return m.kind == "gate")
	var maps: Node = get_root().get_node("Maps")
	var ok := _check("%d run starts, one for each run, on their lines" % runs.size(), runs.size() == ride.courses.size()
			and runs[0].pos.distance_to(ride.courses[0].point_at(0.0)) < 2.0)
	var named: int = runs.filter(func(m): return m.major).size()
	ok = _check("%d of them named on the map: the hand-picked runs and the event courses" % named, named > 0 and named < runs.size()) and ok
	var stands := current_scene.find_children("BusStop_*", "", false, false)
	ok = _check("%d bus stops, one for each sign (%s)" % [stops.size(), ", ".join(PackedStringArray(stops.map(func(m): return m.name)))],
			stops.size() == stands.size() and stops.size() >= 2 and maps.routes.size() >= stops.size()) and ok
	var here: Array = ride.events_data.events.filter(func(e): return e.venue == "seattle" and e.get("needs", "") == "" and e.format != "race")
	ok = _check("%d event gates, one for each event on this map but its races, which start at their runs' own starts" % gates.size(), gates.size() == here.size()) and ok
	ok = _check("%d places on streets and %d on the runs" % [places.streets.size(), places._xz.size() - places.streets.size()],
			places.streets.size() > 10000 and places._xz.size() > places.streets.size()) and ok
	# Its picture: north up, the Sound where the Sound is.
	o.bake()
	var m_px: float = o.bounds.size.x / o.image.get_width()
	var bay: Color = o.image.get_pixel(int((ELLIOTT_BAY.x - o.bounds.position.x) / m_px), int((ELLIOTT_BAY.z - o.bounds.position.y) / m_px))
	ok = _check("its picture %s in %d ms, Elliott Bay in the water's colour" % [o.image.get_size(), Time.get_ticks_msec() - t0],
			absf(bay.r - o.COLOR_WATER.r) + absf(bay.g - o.COLOR_WATER.g) + absf(bay.b - o.COLOR_WATER.b) < 0.02) and ok
	await process_frame
	# A pick there starts the ride there, snapping to a mark near it.
	ride._show_menu()
	ride._pick_free_ride_start()
	await process_frame
	ok = _check("the menu's button opens the map to pick on (%s)" % o.size, o.picking and o.visible and not ride._menu.visible and o.size.x > 0.0) and ok
	_press(KEY_1)
	await process_frame
	await process_frame
	ok = _check("a run's number key does nothing under the map", ride.state == ride.State.MENU and o.picking) and ok
	var at := to_vec2(FAR_OFF)
	var back: Vector2 = o.to_world(o.to_px(FAR_OFF))
	ok = _check("map to world and back: %.2f m out" % at.distance_to(back), at.distance_to(back) < 0.5) and ok
	o.pick_at(o.to_px(FAR_OFF))
	ok = _check("a pick on open ground starts there: %.1f m off it, the map shut" % _flat_m(ride.rider.global_position, FAR_OFF),
			ride.free_ride != null and ride.state == ride.State.COUNT and not o.visible and _flat_m(ride.rider.global_position, FAR_OFF) < 40.0) and ok
	ride._show_menu()
	ride._pick_free_ride_start()
	await process_frame
	o.pick_at(o.to_px(runs[3].pos) + Vector2(4.0, 0.0))
	ok = _check("a pick beside a run's start takes it: %.1f m from %s" % [_flat_m(ride.rider.global_position, runs[3].pos), runs[3].name],
			_flat_m(ride.rider.global_position, runs[3].pos) < 1.0) and ok
	ride._show_menu()
	ride._pick_free_ride_start()
	await process_frame
	o.cancel_pick()
	ok = _check("Esc on the map: back to the menu", not o.visible and ride._menu.visible and ride.free_ride == null) and ok
	# Where it can't start: under water and on a roof.
	var wet: Dictionary = places.drop_at(LAKE_UNION.x, LAKE_UNION.z)
	ok = _check("a start on Lake Union lands on a %s %.0f m away, on dry ground" % [wet.kind, wet.m],
			wet.kind == "street" and _spot(places, wet.pos) == 0) and ok
	var roof := _roof(places)
	var off_roof: Dictionary = places.drop_at(roof.x, roof.z)
	ok = _check("a start on the roof at (%.0f, %.0f) lands on a %s %.0f m away, on the ground" % [roof.x, roof.z, off_roof.kind, off_roof.m],
			off_roof.kind == "street" and _spot(places, off_roof.pos) == 0) and ok
	# G shows it and shuts it during a ride.
	ride.start_free_ride(FAR_OFF)
	await _until_riding(ride)
	_press(KEY_G)
	await process_frame
	await process_frame
	var opened: bool = o.visible and not o.picking
	_press(KEY_G)
	await process_frame
	await process_frame
	ok = _check("G opens the map and shuts it while riding", opened and not o.visible) and ok
	return ok


func _put_back(ride: Node) -> bool:
	print("Put back")
	var places = ride._free_places()
	ride.start_free_ride(FAR_OFF)
	await _until_riding(ride)
	var r: CharacterBody3D = ride.rider
	var far: float = places.off_lines_m(r.global_position)
	for i in 3 * Engine.physics_ticks_per_second:
		await physics_frame
	var ok := _check("%.0f m from every run's line, 3 s later: still there, put back %d times" % [far, ride.respawns],
			far > OFF_RESET_M and ride.respawns == 0 and ride.free_ride.resets.is_empty())
	# Under the ground.
	var h: float = places.world.height(FAR_OFF.x, FAR_OFF.z)
	var under := Vector3(FAR_OFF.x, h - FreeRide.OFF_MAP_M - 5.0, FAR_OFF.z)
	ok = await _reset_to(ride, under, "off the map", "under the ground") and ok
	# Past the map's edge.
	var o = ride._map_overlay()
	var past := Vector3(o.bounds.end.x + 500.0, places.low_y - FreeRide.OFF_MAP_M - 5.0, 0.0)
	ok = await _reset_to(ride, past, "off the map", "past the map's east edge") and ok
	# In the Sound, too slow to skim, after its 2 s.
	var bay := Vector3(ELLIOTT_BAY.x, places.sound_y + 0.2, ELLIOTT_BAY.z)
	ok = await _reset_to(ride, bay, "sunk", "in Elliott Bay") and ok
	# The wait for the ground holds through the free camera.
	ride._free_ride_back("asked")
	ride._toggle_free()
	ride._toggle_free()
	var held: bool = not r.is_physics_processing()
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	ok = _check("the free camera on and off during a put-back's wait: still waiting, then riding", held and r.is_physics_processing()) and ok
	return ok


## Puts the rider at p and waits for the reset: for why, to the nearest clear place, on its feet after.
func _reset_to(ride: Node, p: Vector3, why: String, what: String) -> bool:
	var r: CharacterBody3D = ride.rider
	var places = ride._free_places()
	var before: int = ride.free_ride.resets.size()
	r.driver = null
	r.place(p, Vector3.FORWARD)
	var t0 := Time.get_ticks_msec()
	for i in 5 * Engine.physics_ticks_per_second:
		await physics_frame
		if ride.free_ride.resets.size() > before:
			break
	if ride.free_ride.resets.size() == before:
		return _check("%s: put back within 5 s" % what, false)
	var e: Dictionary = ride.free_ride.resets[-1]
	var low := INF
	for q in places._xz:
		low = minf(low, Vector2(q.x, q.y).distance_to(to_vec2(p)))
	for i in 2 * Engine.physics_ticks_per_second:
		await physics_frame
	var ground := _ground_y(ride, r.global_position)
	return _check("%s: put back for \"%s\" to a %s %.0f m off (nearest place %.0f m), on the snow %.2f m over the ground [%d ms]" % [what, e.why, e.kind, e.m, low, r.global_position.y - ground, Time.get_ticks_msec() - t0],
			e.why == why and e.kind == "street" and e.m >= low - 0.01 and _spot(places, e.to) == 0 and r.on_snow and absf(r.global_position.y - ground) < 1.5)


func _gates(ride: Node) -> bool:
	print("Event gates")
	var places = ride._free_places()
	var ok := true
	var gates: Array = places.gates
	for i in gates.size():
		var g: Dictionary = gates[i]
		ok = _check("%s's gate stands on clear ground at (%.0f, %.0f)" % [g.name, g.pos.x, g.pos.z], _spot(places, g.pos) == 0) and ok
		for k in range(i + 1, gates.size()):
			ok = _check("%s's gate is apart from %s's" % [g.name, gates[k].name], _flat_m(g.pos, gates[k].pos) > 2.0 * FreeRide.GATE_R_M) and ok
	# Ridden into, from 40 m out on the way to it.
	var g0: Dictionary = gates[0]
	var away: Vector3 = g0.pos - g0.dir * 40.0
	ride.start_free_ride(away, g0.dir)
	await _until_riding(ride)
	var free_push: float = ride.rider.profile.skate_max
	ride.rider.driver = Pusher.new(g0.pos)
	var t := 0
	while ride.free_ride != null and t < 40 * Engine.physics_ticks_per_second:
		await physics_frame
		t += 1
	ok = _check("pushing into %s's gate starts it after %.1f s" % [g0.name, float(t) / Engine.physics_ticks_per_second],
			ride.free_ride == null and ride.active_event.get("id", "") == g0.event.id and ride.state == ride.State.COUNT) and ok
	ok = _check("the push is %.1f m/s free-riding and the plank's own %.1f in the event, its own resource again" % [free_push, ride.rider.profile.skate_max],
			free_push == CITED_MS and ride.rider.profile == ride.profiles[0] and ride.profiles[0].skate_max < CITED_MS) and ok
	await _leave_event(ride)
	ok = _check("Leaving it: riding free again at its gate, no event and no menu", ride.free_ride != null and ride.active_event.is_empty() and not ride._menu.visible) and ok
	ok = _check("  and the event's ghost gone with it: nothing recording, no figure", ride.ghosts.recording == null and ride.ghosts.figure == null) and ok
	await _until_riding(ride)
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	ok = _check("standing in the gate it came back to starts nothing", ride.free_ride != null) and ok
	# Every gate, by being in it.
	for g in gates:
		ride.start_free_ride(g.pos + g.dir * (FreeRide.REARM_M + 10.0), g.dir)
		await _until_riding(ride)
		ride.rider.place(g.pos + Vector3.UP * 0.2, g.dir)
		await physics_frame
		await physics_frame
		ok = _check("%s: its gate starts %s" % [g.name, g.event.format], ride.free_ride == null and ride.active_event.get("id", "") == g.event.id and ride._hub_return) and ok
		var event_id: String = ride.active_event.id
		await _tap(KEY_ESCAPE)
		(ride._pause.find_child("Restart", true, false) as Button).pressed.emit()
		await physics_frame
		await physics_frame
		ok = _check("  Restart: the event again, still from the ride, with the tree running", ride.active_event.get("id", "") == event_id and ride.free_ride == null
				and ride._hub_return and not paused and ride.state == ride.State.COUNT) and ok
		await _leave_event(ride)
		ok = _check("  and leaving it comes back", ride.free_ride != null and ride.active_event.is_empty() and not ride._menu.visible and not ride._hub_return) and ok
	# The autopilot rides by.
	ride.start_free_ride(g0.pos + g0.dir * (FreeRide.REARM_M + 10.0), g0.dir)
	await _until_riding(ride)
	ride._toggle_autopilot()
	ride.rider.place(g0.pos + Vector3.UP * 0.2, g0.dir)
	await physics_frame
	await physics_frame
	ok = _check("the autopilot wandering through a gate starts nothing", ride.free_ride != null) and ok
	ride._toggle_autopilot()
	await physics_frame
	await physics_frame
	ok = _check("  nor taking the keys back inside it", ride.free_ride != null and ride.rider.driver == ride._keys) and ok
	# A put-back that lands in a gate: the run's start a gate stands on is where the nearest street or piste is.
	var on_start: Array = gates.filter(func(g): return places.nearest(g.pos, g.dir).pos.distance_to(g.pos) <= FreeRide.GATE_R_M)
	ok = _check("a gate at a put-back's place (%d of %d)" % [on_start.size(), gates.size()], not on_start.is_empty()) and ok
	if not on_start.is_empty():
		var g1: Dictionary = on_start[0]
		ride.start_free_ride(g1.pos + g1.dir * (FreeRide.REARM_M + 10.0), g1.dir)
		await _until_riding(ride)
		ride.rider.global_position = g1.pos + Vector3.UP * 0.2  # put back from here, before a frame sees it in the gate
		ride._free_ride_back("asked")
		for i in 2 * Engine.physics_ticks_per_second:
			await physics_frame
		ok = _check("  put back into %s's gate: it starts nothing" % g1.name, ride.free_ride != null and ride.active_event.is_empty()) and ok
	ride._show_menu()
	ok = _check("Esc from a free-ride: the menu", ride.state == ride.State.MENU and ride._menu.visible and not get_root().get_node("Maps").free_riding) and ok
	return ok


func _city_sessions(ride: Node) -> bool:
	var ok := true
	for s in SESSIONS:
		print("5 minutes on %s" % s[0])
		ok = await _session(ride, s[1], s[2]) and ok
	return ok


## SESSION_S of the autopilot steering at random from at: no reset but off the map or sunk.
func _session(ride: Node, at: Vector3, seed_value: int) -> bool:
	ride.free_ride_seed = seed_value
	ride.start_free_ride(at)
	await _until_riding(ride)
	ride._toggle_autopilot()
	var r: CharacterBody3D = ride.rider
	var places = ride._free_places()
	var far := 0.0
	var started := r.global_position
	var furthest := 0.0
	var seen := 0
	var landed_bad := 0
	var frames := int(SESSION_S * Engine.physics_ticks_per_second)
	var since_back := -1
	var stopped := 0
	var t0 := Time.get_ticks_msec()
	for i in frames:
		await physics_frame
		furthest = maxf(furthest, _flat_m(r.global_position, started))
		stopped += 1 if r.velocity.length() < 0.6 else 0
		if i % (2 * Engine.physics_ticks_per_second) == 0:
			far = maxf(far, places.off_lines_m(r.global_position))
		if ride.free_ride == null:
			break
		var resets: Array = ride.free_ride.resets
		if resets.size() > seen:
			seen = resets.size()
			since_back = 0
		elif since_back >= 0:
			since_back += 1
			if since_back == 2 * Engine.physics_ticks_per_second:  # past the wait and the settling: on the ground
				if not r.on_snow and absf(r.global_position.y - _ground_y(ride, r.global_position)) > 3.0:
					landed_bad += 1
				since_back = -1
	var ok := _check("the ride went on for its %.0f s of game time in %.1f s" % [SESSION_S, (Time.get_ticks_msec() - t0) / 1000.0],
			ride.free_ride != null and ride.state == ride.State.RIDE)
	if ride.free_ride == null:
		return false
	var s = ride.free_ride
	var whys := {}
	for e in s.resets:
		whys[e.why] = whys.get(e.why, 0) + 1
		print("    %.0f s: %s, from (%.0f, %.1f, %.0f) to a %s %.0f m off" % [e.t, e.why, e.from.x, e.from.y, e.from.z, e.kind, e.m])
	var others: Array = whys.keys().filter(func(w): return w != "off the map" and w != "sunk")
	ok = _check("%.1f km ridden on the %s, up to %.0f m from its start and %.0f m from any run's line, stopped %.0f s, %d falls" % [s.ridden_m / 1000.0, r.profile.name, furthest, far, float(stopped) / Engine.physics_ticks_per_second, r.crashes.size()],
			s.ridden_m > SESSION_MOVED_M and far > OFF_RESET_M) and ok
	ok = _check("resets: %s, none but off the map or sunk" % (str(whys) if not whys.is_empty() else "none"), others.is_empty() and ride.respawns == s.resets.size()) and ok
	ok = _check("each landed on its feet", landed_bad == 0) and ok
	ride._toggle_autopilot()
	return ok


func _by_bus(maps: Node, ride: Node) -> bool:
	print("By bus")
	var route: Dictionary = {}
	for rt in maps.routes:
		if rt.key == "stevens":
			route = rt
	var stop := Vector3(route.seattle_xz[0], 0.0, route.seattle_xz[1])
	# A stop stands inside its building: the nearest a rider gets is still near enough to board, at each of them.
	var ok := true
	for rt in maps.routes:
		var q := Vector3(rt.seattle_xz[0], 0.0, rt.seattle_xz[1])
		ride.start_free_ride(q)
		await _until_riding(ride)
		await process_frame
		await process_frame
		var offered: Dictionary = maps.nearby
		ok = _check("a rider dropped at the %s stop lands %.0f m from its sign, by one on the street, and is offered a bus (%s)" % [rt.title, _flat_m(ride.rider.global_position, q), offered.get("title", "none")],
				not offered.is_empty() and not current_scene.find_children("BusKerb_*", "", false, false).is_empty()) and ok
	ride.start_free_ride(stop)
	await _until_riding(ride)
	await process_frame
	await process_frame
	var t0 := Time.get_ticks_msec()
	Input.action_press(FLIP_KEY)  # held all the way there (_came_down(), below)
	maps.board(route)
	await maps.travelled
	for i in 10:
		await process_frame
	var there: Node = current_scene.get_node("Ride")
	ok = _check("the bus takes the ride on to %s in %.1f s, not to the menu" % [route.title, (Time.get_ticks_msec() - t0) / 1000.0],
			maps.current == "stevens" and there.free_ride != null and not there._menu.visible) and ok
	var arrive: Vector3 = maps.arrival_stop()
	ok = _check("off the bus at its stop: %.1f m from it" % _flat_m(there.rider.global_position, arrive), _flat_m(there.rider.global_position, arrive) < 15.0) and ok
	var places = there._free_places()
	var runs: Array = places.marks.filter(func(m): return m.kind == "run")
	var gates: Array = places.gates
	ok = _check("this map's own: %d run starts, none named, the Seattle stop, %d gate (%s), no streets" % [runs.size(), gates.size(), gates[0].name if gates else ""],
			runs.size() == there.courses.size() and runs.filter(func(m): return m.major).is_empty() and gates.size() == 2 and places.streets.is_empty()) and ok
	var o = there._map_overlay()
	o.bake()
	ok = _check("its picture %s" % o.image.get_size(), o.image.get_width() > 100) and ok
	await _until_riding(there)
	ok = await _came_down(there, "off the bus") and ok
	there._use_profile("snowboard")
	ok = _check("the board has no cross-country pace: %.1f m/s" % FreeRide.cross_country(there.profile).skate_max,
			FreeRide.cross_country(there.profile) == there.profile) and ok
	# Off the map here goes to the nearest piste.
	await _until_riding(there)
	var r: CharacterBody3D = there.rider
	var h: float = places.world.height(r.global_position.x, r.global_position.z)
	var under := Vector3(r.global_position.x, h - FreeRide.OFF_MAP_M - 5.0, r.global_position.z)
	r.place(under, Vector3.FORWARD)
	for i in 3 * Engine.physics_ticks_per_second:
		await physics_frame
	var e: Dictionary = there.free_ride.resets[-1] if not there.free_ride.resets.is_empty() else {}
	ok = _check("off the map at %s: back on the %s" % [route.title, e.get("kind", "?")], e.get("kind", "") == "piste" and e.get("why", "") == "off the map" and r.on_snow) and ok
	print("5 minutes at %s" % route.title)
	ok = await _session(there, _far_from_runs(places, o.bounds), STEVENS_SEED) and ok
	# And back: to the stop for this map.
	there.start_free_ride(arrive)
	await _until_riding(there)
	t0 = Time.get_ticks_msec()
	maps.board(maps.departures()[0])
	await maps.travelled
	for i in 10:
		await process_frame
	var home: Node = current_scene.get_node("Ride")
	var seattle_stop := Vector3(route.seattle_xz[0], 0.0, route.seattle_xz[1])
	ok = _check("the bus back in %.1f s: free-riding in Seattle, %.1f m from the %s stop's sign, offered the bus again (%s)" % [(Time.get_ticks_msec() - t0) / 1000.0, _flat_m(home.rider.global_position, seattle_stop), route.title, maps.nearby.get("title", "none")],
			maps.current == "seattle" and home.free_ride != null and not maps.nearby.is_empty()) and ok
	return ok


## Esc, Restart and the way out in a free-ride: the ride holds, Restart is the same start again, the map
## closes for the panel, and the way out reaches the runs with nothing asked. An event over, from a gate,
## goes straight back to the ride.
func _the_pause(ride: Node) -> bool:
	print("The pause")
	var panel: Control = ride._pause
	var dir := (STREET_B - STREET_A).normalized()
	ride.start_free_ride(STREET_A, dir)
	await _until_riding(ride)
	var from: Vector3 = ride.rider.global_position
	ride.rider.driver = Pusher.new(STREET_B)
	for i in 3 * Engine.physics_ticks_per_second:
		await physics_frame
	await _tap(KEY_ESCAPE)
	var at: Vector3 = ride.rider.global_position
	var clock: float = ride.clock
	for i in 60:
		await physics_frame
	var ok := _check("Esc: the tree paused, the panel up, the ride where it was (%.1f m along, %.2f s)" % [_flat_m(at, from), clock], paused and panel.visible
			and ride.rider.global_position == at and ride.clock == clock and ride.free_ride != null and _flat_m(at, from) > 5.0)
	var back: Button = panel.find_child("Back", true, false)
	ok = _check("  the way out reads '%s'" % back.text, back.text == "Back to the runs") and ok
	await _tap(KEY_ESCAPE)
	for i in 30:
		await physics_frame
	ok = _check("Esc again: on it rides", not paused and not panel.visible and ride.state == ride.State.RIDE and ride.clock > clock) and ok
	await _tap(KEY_ESCAPE)
	(panel.find_child("Restart", true, false) as Button).pressed.emit()
	await physics_frame
	await physics_frame
	ok = _check("Restart: from the start again, no course, the clock and the distance at nothing, %.1f m off the first start" % _flat_m(ride.rider.global_position, from),
			not paused and ride.state == ride.State.COUNT and ride.free_ride != null and ride.course == null and ride.clock == 0.0
			and ride.free_ride.ridden_m == 0.0 and _flat_m(ride.rider.global_position, from) < 1.0) and ok
	await _until_riding(ride)
	ride._map_overlay().show_map(true)
	await _tap(KEY_ESCAPE)
	ok = _check("Esc with the map open: the map closed, the panel up", paused and panel.visible and not ride._overlay.visible) and ok
	await _tap(KEY_ESCAPE)
	await _tap(KEY_ESCAPE)
	back.pressed.emit()
	await physics_frame
	ok = _check("Back to the runs: the menu, nothing asked, the free-ride over and its push gone", ride.state == ride.State.MENU and ride._menu.visible and ride.free_ride == null
			and not paused and not panel.visible and ride.rider.profile == ride.profile) and ok
	# Over, from a gate: a stage's result goes straight back to the ride, as an event over goes to the runs.
	var g: Dictionary = ride._free_places().gates[0]
	ride.start_free_ride(g.pos + g.dir * (FreeRide.REARM_M + 10.0), g.dir)
	await _until_riding(ride)
	ride.rider.place(g.pos + Vector3.UP * 0.2, g.dir)
	await physics_frame
	await physics_frame
	ride.state = ride.State.DONE
	ride._waiting = false
	ride._over = true
	await _tap(KEY_ESCAPE)
	ok = _check("Esc over an event that's over: back in the free-ride, the panel down", ride.free_ride != null and ride.active_event.is_empty() and not paused and not panel.visible) and ok
	await _until_riding(ride)
	return ok


## Out of an event ridden into at a gate, through the panel: Esc, the way out, then the question.
func _leave_event(ride: Node) -> void:
	await _tap(KEY_ESCAPE)
	var back: Button = ride._pause.find_child("Back", true, false)
	assert(back.text == "Back to the free-ride")
	back.pressed.emit()
	(ride._pause.find_child("Forfeit", true, false) as Button).pressed.emit()
	await physics_frame
	await process_frame


func _tap(key: Key) -> void:
	_press(key)
	await process_frame
	await process_frame


func _until_riding(ride: Node) -> void:
	while ride.state != ride.State.RIDE:
		await physics_frame
	await physics_frame


## The snow under p: the ground, or a deck a ray meets just below it.
func _ground_y(ride: Node, p: Vector3) -> float:
	var y: float = ride._terrain.data.get_height(p)
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.5, p + Vector3.DOWN * 40.0, 1, [ride.rider.get_rid()])
	var hit: Dictionary = ride.rider.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		y = maxf(y, hit.position.y) if not is_nan(y) else hit.position.y
	return y


func _spot(places, p: Vector3) -> int:
	return places.world.spot(p.x, places.world.height(p.x, p.z), p.z)


## A roof downtown: the first place on a coarse grid that a ray lands on over the ground.
func _roof(places) -> Vector3:
	for z in range(-1600, -800, 10):
		for x in range(-200, 200, 10):
			if _spot(places, Vector3(x, 0.0, z)) == 2:
				return Vector3(x, 0.0, z)
	return Vector3.ZERO


## Clear ground far from any run on this map: the middle of the widest gap on a coarse grid.
func _far_from_runs(places, bounds: Rect2) -> Vector3:
	var best := Vector3.ZERO
	var far := 0.0
	var step := 200.0
	var x := bounds.position.x + step
	while x < bounds.end.x:
		var z := bounds.position.y + step
		while z < bounds.end.y:
			var q := Vector3(x, 0.0, z)
			var h: float = places.world.height(x, z)
			if not is_nan(h) and places.world.spot(x, h, z) == 0:
				var m: float = places.off_lines_m(q)
				if m > far:
					far = m
					best = q
			z += step
		x += step
	return best


func _off_line(p: Vector3, a: Vector3, b: Vector3) -> float:
	var d := to_vec2(b - a).normalized()
	var v := to_vec2(p - a)
	return absf(v.x * d.y - v.y * d.x)


func _flat_m(a: Vector3, b: Vector3) -> float:
	return to_vec2(a).distance_to(to_vec2(b))


static func to_vec2(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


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
