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
#      put-back and a bus trip, is still dead in the jump after, and flips once let go and pressed again (task T7);
#   7. skins (task D4): T changes over and back; the menu's start on skins at a bus stop walks uphill at Munter's pace for
#      the ground's pitch, and so does a rider off the bus it boarded on skins; on a 20° plane W steps up at T1's pace
#      until the free-ride's budget is spent and no higher after it, while skins climb on at Munter's; 100 m up on skins
#      passes in the time lapse in a fraction of its simulated time, which the clock counts, and time runs as it did
#      stepping up, steering, paused and off skins; R keeps the skins on, and stops a change-over; a start on skins in a
#      gate starts nothing; and an event ridden into from the ride has no budget.
#   8. what holds the rider still is named (task I6): a put-back's wait, the heli's map, the bus and the walker out each
#      take their own hold, the rider's physics is on exactly when none is held, and the walker rides on under the rider's
#      own hold but not under one on the whole ride;
#   9. the compass (task U8): a camera turned to known yaws reads north at -Z, east at +X, south at +Z and west at -X on
#      the HUD's heading tape and the map's dial, so does the rider facing each way on the map, and the tape clears the
#      corner labels with the longest name; at Stevens Pass the map holds the trail ridden, typing "Hogsback" (whose
#      letters steer, brake and phone the heli) holds the ride still and finds Hogsback Express, and the HUD's tape then
#      points the way to it; an arrow held through "/" still lets the box take the letters, and a click on the map shuts it.
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_free_ride.gd
# The files it writes are in a scratch folder (tools/scratch.gd), never the player's.
extends SceneTree

const Autopilot = preload("res://scripts/autopilot.gd")
const Biathlon = preload("res://scripts/biathlon.gd")
const Compass = preload("res://scripts/compass.gd")
const Course = preload("res://scripts/course.gd")
const FreeRide = preload("res://scripts/free_ride.gd")
const Rider = preload("res://scripts/rider.gd")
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
const SLOPE_DEG := 20.0        # the plane the step-up and skins climb, as in test_rider_physics.gd
## The middle of the plane: over the map's origin, where a box's face is as true as in test_rider_physics.gd (2.5 km out, over
## Beacon Hill, the same walk read 316.7 m/h, by the driver and by the keys in the lapse alike), and high over every roof.
const PLANE_AT := Vector3(0.0, 2000.0, 0.0)
const PLANE_FOOT_M := 380.0    # m along it, down from the middle, a climb starts
const CLIMB_M := 100.0         # m of height the time lapse is timed over: 19 minutes at Munter's pace
const PACE_WITHIN := 0.05      # test_rider_physics.gd's tolerance on the pace
const WALK_S := 20.0           # s walked uphill from a bus stop

## Pushes, or stops, along a straight line to aim.
class Pusher:
	var aim := Vector3.ZERO
	var push := true

	func _init(to: Vector3) -> void:
		aim = to

	func drive(r, _delta: float) -> void:
		var want: Vector3 = aim - r.global_position
		want.y = 0.0
		r.steer = clampf(-r.heading.signed_angle_to(want.normalized(), Vector3.UP) * Autopilot.STEER_GAIN, -1.0, 1.0) \
				if want.length() > 1.0 else 0.0
		r.tuck = push
		r.brake = not push
		r.jump = false


## Holds W and keeps the plank on a heading, steering as the keys would.
class Heading:
	var way := Vector3.ZERO

	func _init(to: Vector3) -> void:
		way = to

	func drive(r, _delta: float) -> void:
		r.steer = clampf(-r.heading.signed_angle_to(way, Vector3.UP) * 3.0, -1.0, 1.0)
		r.tuck = true
		r.brake = false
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
	for section in [_keys_at_go, _flat_push, _the_map, _compass, _put_back, _held_still, _gates, _the_pause, _skins, _city_sessions]:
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
	ride.start_run(ride.courses[0])
	await _until_riding(ride)
	var ok := await _came_down(ride, "the first start")
	Input.action_press(FLIP_KEY)
	await _tap(KEY_ESCAPE)
	(ride.pause.panel.find_child("Restart", true, false) as Button).pressed.emit()
	await physics_frame
	await physics_frame
	await _until_riding(ride)
	ok = await _came_down(ride, "Restart, under the pause") and ok
	Input.action_press(FLIP_KEY)
	await _tap(KEY_R)
	ok = await _came_down(ride, "R") and ok
	ride.show_menu()
	await physics_frame
	Input.action_press(FLIP_KEY)
	ride.free_ride_mode.start_free_ride(FAR_OFF)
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
			r.driver == ride.keys and r.on_snow and l.result == "clean" and l.tricks.is_empty() and Scoring.landing_points(l) == 0 and r.crashes.is_empty() and not r.fallen)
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
	ride.free_ride_mode.start_free_ride(STREET_A, dir)
	await _until_riding(ride)
	var r: CharacterBody3D = ride.rider
	var pusher := Pusher.new(STREET_B)
	r.driver = pusher
	var bpm0: float = ride.free_ride_mode.session.heart.bpm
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
		var h: float = ride.terrain.data.get_height(p)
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
			line += "  %d s: %.2f m/s, %d bpm" % [(i + 1) / Engine.physics_ticks_per_second, v, roundi(ride.free_ride_mode.session.heart.bpm)]
	print(line)
	var v_end: float = Vector2(r.velocity.x, r.velocity.z).length()
	var mean: float = tail / tail_n
	var bpm1: float = ride.free_ride_mode.session.heart.bpm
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
	var bpm2: float = ride.free_ride_mode.session.heart.bpm
	for i in int(REST_S * Engine.physics_ticks_per_second):
		await physics_frame
	var bpm3: float = ride.free_ride_mode.session.heart.bpm
	var rest_due: float = Biathlon.HR_REST + (bpm2 - Biathlon.HR_REST) * exp(-REST_S / Biathlon.TAU_DOWN_S)
	ok = _check("and falls at rest: %d to %d bpm in %.0f s (%d due)" % [roundi(bpm2), roundi(bpm3), REST_S, roundi(rest_due)],
			absf(bpm3 - rest_due) < 3.0) and ok
	return ok


func _the_map(ride: Node) -> bool:
	print("The map")
	var o = ride.free_ride_mode.map_overlay()
	var t0 := Time.get_ticks_msec()
	var places = ride.free_ride_mode.free_places()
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
	ride.show_menu()
	ride.picker.pick_free_ride_start()
	await process_frame
	ok = _check("the menu's button opens the map to pick on (%s)" % o.size, o.picking and o.visible and not ride.picker.visible and o.size.x > 0.0) and ok
	_press(KEY_1)
	await process_frame
	await process_frame
	ok = _check("a run's number key does nothing under the map", ride.state == ride.State.MENU and o.picking) and ok
	var at := to_vec2(FAR_OFF)
	var back: Vector2 = o.to_world(o.to_px(FAR_OFF))
	ok = _check("map to world and back: %.2f m out" % at.distance_to(back), at.distance_to(back) < 0.5) and ok
	o.pick_at(o.to_px(FAR_OFF))
	ok = _check("a pick on open ground starts there: %.1f m off it, the map shut" % _flat_m(ride.rider.global_position, FAR_OFF),
			ride.free_ride_mode.session != null and ride.state == ride.State.COUNT and not o.visible and _flat_m(ride.rider.global_position, FAR_OFF) < 40.0) and ok
	ride.show_menu()
	ride.picker.pick_free_ride_start()
	await process_frame
	o.pick_at(o.to_px(runs[3].pos) + Vector2(4.0, 0.0))
	ok = _check("a pick beside a run's start takes it: %.1f m from %s" % [_flat_m(ride.rider.global_position, runs[3].pos), runs[3].name],
			_flat_m(ride.rider.global_position, runs[3].pos) < 1.0) and ok
	ride.show_menu()
	ride.picker.pick_free_ride_start()
	await process_frame
	o.cancel_pick()
	ok = _check("Esc on the map: back to the menu", not o.visible and ride.picker.visible and ride.free_ride_mode.session == null) and ok
	# Where it can't start: under water and on a roof.
	var wet: Dictionary = places.drop_at(LAKE_UNION.x, LAKE_UNION.z)
	ok = _check("a start on Lake Union lands on a %s %.0f m away, on dry ground" % [wet.kind, wet.m],
			wet.kind == "street" and _spot(places, wet.pos) == 0) and ok
	var roof := _roof(places)
	var off_roof: Dictionary = places.drop_at(roof.x, roof.z)
	ok = _check("a start on the roof at (%.0f, %.0f) lands on a %s %.0f m away, on the ground" % [roof.x, roof.z, off_roof.kind, off_roof.m],
			off_roof.kind == "street" and _spot(places, off_roof.pos) == 0) and ok
	# G shows it and shuts it during a ride.
	ride.free_ride_mode.start_free_ride(FAR_OFF)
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


## The compass (task U8). A camera of the test's own, turned to each yaw in turn: Godot turns a camera counterclockwise
## seen from above, so yaw 0 looks along -Z, north, -90° along +X, east, 180° along +Z, south, and 90° along -X, west.
## The HUD's tape and the map's dial read it; the rider placed facing each way reads the same, and the map's
## you-are-here points that way on the screen, north up. The tape then keeps clear of the run's name and clock and the
## speed, with the longest name any run or event has.
func _compass(ride: Node) -> bool:
	print("The compass")
	ride.free_ride_mode.start_free_ride(FAR_OFF)
	await _until_riding(ride)
	ride.rider.driver = null
	var o = ride.free_ride_mode.map_overlay()
	var tape: Control = ride.hud.compass
	var cam := Camera3D.new()
	current_scene.add_child(cam)
	cam.global_position = ride.rider.global_position + Vector3(0.0, 5.0, 0.0)
	cam.make_current()
	var ok := true
	var ways := [[0.0, 0.0, "N", Vector3(0.0, 0.0, -1.0), Vector2.UP], [-90.0, 90.0, "E", Vector3(1.0, 0.0, 0.0), Vector2.RIGHT],
			[180.0, 180.0, "S", Vector3(0.0, 0.0, 1.0), Vector2.DOWN], [90.0, 270.0, "W", Vector3(-1.0, 0.0, 0.0), Vector2.LEFT],
			[-45.0, 45.0, "NE", Vector3(1.0, 0.0, -1.0), Vector2(1.0, -1.0)], [-225.0, 225.0, "SW", Vector3(-1.0, 0.0, 1.0), Vector2(-1.0, 1.0)]]
	for w: Array in ways:
		var reads := []
		for pitch in [-15.0, -90.0]:  # as the chase camera looks a little down, and straight down, where the screen's top counts
			cam.rotation = Vector3(deg_to_rad(pitch), deg_to_rad(w[0]), 0.0)
			await process_frame
			await process_frame
			var on_tape: float = tape.deg
			o.show_map(true)
			var on_dial: float = o.facing_deg()
			o.show_map(false)
			reads.append([on_tape, on_dial])
		ride.rider.place(ride.rider.global_position, w[3])
		var facing := Compass.bearing_deg(ride.rider.heading)
		var poly: PackedVector2Array = o.rider_polygon(Vector2.ZERO, Vector2(ride.rider.heading.x, ride.rider.heading.z))
		var on_map: float = rad_to_deg(Vector2.UP.angle_to(poly[0]))  # the you-are-here's tip, clockwise from the screen's top
		var near := func(a: float) -> bool: return absf(Compass.turn_deg(w[1], a)) < 0.5
		ok = _check("yaw %.0f°: the tape reads %s, the dial %s; looking straight down %s and %s; the rider facing %s reads %s, its mark on the map %.0f° from up" % [
				w[0], Compass.reading(reads[0][0]), Compass.reading(reads[0][1]), Compass.reading(reads[1][0]), Compass.reading(reads[1][1]),
				w[3], Compass.reading(facing), fposmod(on_map, 360.0)],
				reads.all(func(r): return near.call(r[0]) and near.call(r[1])) and near.call(facing) and near.call(on_map)
				and Compass.point(reads[0][0]) == w[2] and Compass.point(facing) == w[2]) and ok
	cam.queue_free()
	ride.use_camera(ride.chase, true)
	# The tape between the corner labels, with the longest name a run or an event has, and its clock.
	var longest := ""
	for c in ride.courses:
		longest = c.name if c.name.length() > longest.length() else longest
	for e in ride.events_data.get("events", []):
		longest = e.name if e.name.length() > longest.length() else longest
	ride.hud.top.text = "%s   %s" % [longest, ride.hud.time(1234.56)]
	ride.hud.speed.text = "%d km/h" % 188
	tape.place()
	var top_font: Font = ride.hud.top.get_theme_font("font")
	var top_rect := Rect2(ride.hud.top.position, top_font.get_multiline_string_size(ride.hud.top.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
			ride.hud.top.get_theme_font_size("font_size")))
	var speed_w: float = top_font.get_string_size(ride.hud.speed.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, ride.hud.speed.get_theme_font_size("font_size")).x
	var canvas: Vector2 = tape.get_parent_area_size()
	var speed_rect := Rect2(Vector2(canvas.x + ride.hud.speed.offset_right - speed_w, ride.hud.speed.position.y), Vector2(speed_w, 50.0))
	var t: Rect2 = tape.tape_rect()
	ok = _check("the tape %s clears \"%s\" %s and the speed %s" % [t, ride.hud.top.text, top_rect, speed_rect],
			not t.intersects(top_rect) and not t.intersects(speed_rect) and t.end.x <= canvas.x and t.position.y + t.size.y < ride.hud.top_lines.offset_top) and ok
	ride.show_menu()
	await process_frame
	return ok


## Stevens Pass's map, after its 5 minutes with the autopilot (task U8): the trail ridden is on it in breadcrumbs, a new
## trail after each jump; "/" and "Hogsback", typed while riding, hold the ride still (its letters steer, brake, flip and
## phone the heli) and find Hogsback Express; Enter chooses it, the ride goes on, and the HUD's tape points the way to
## the lift's line. Esc leaves the find box without choosing, and Z shows the whole map and the ski area again.
func _resort_map(ride: Node) -> bool:
	print("Stevens Pass's map")
	var o = ride.free_ride_mode.map_overlay()
	var r: CharacterBody3D = ride.rider
	var crumbs := 0
	var gap := 0.0
	var trail_m := 0.0
	for t: PackedVector2Array in o.trail:
		crumbs += t.size()
		for i in t.size() - 1:
			gap = maxf(gap, t[i].distance_to(t[i + 1]))
			trail_m += t[i].distance_to(t[i + 1])
	var last: Vector2 = o.trail[-1][-1] if not o.trail.is_empty() and not o.trail[-1].is_empty() else Vector2.INF
	var ok := _check("the trail on the map: %d breadcrumbs in %d trails, %.1f km, at most %.1f m apart within one, the last %.1f m from the rider" % [
			crumbs, o.trail.size(), trail_m / 1000.0, gap, last.distance_to(Vector2(r.global_position.x, r.global_position.z))],
			crumbs > 20 and o.trail.size() >= 2 and gap < o.TRAIL_GAP_M and last.distance_to(Vector2(r.global_position.x, r.global_position.z)) < o.TRAIL_STEP_M + 1.0)
	await _until_riding(ride)
	r.driver = Heading.new(r.heading)
	for i in 30:
		await physics_frame
	o.show_map(true)
	await process_frame
	_key(KEY_SLASH, "/".unicode_at(0))
	await process_frame
	var at := r.global_position
	var paused := ride.get_tree().paused
	for ch in "Hogsback":
		_key(OS.find_keycode_from_string(ch.to_upper()), ch.unicode_at(0))
		await process_frame
	for i in 10:
		await process_frame
	var finds: Array = o.finds.map(func(f): return "%s (%s)" % [f.name, f.kind])
	ok = _check("\"/\" then \"%s\" typed on the map: the ride held still (%.2f m moved), no heli, no bus, the finds %s" % [o._find_box.text,
			r.global_position.distance_to(at), finds], paused and ride.get_tree().paused and o.finding() and r.global_position == at
			and ride.heli == null and ride.state == ride.State.RIDE and o._find_box.text == "Hogsback" and not o.finds.is_empty()
			and o.finds[0].name == "Hogsback Express" and o.finds[0].kind == "lift") and ok
	_key(KEY_ENTER, 0)
	for i in 5:
		await process_frame
	ok = _check("Enter chooses %s: the find box shut, the ride going on, the map still open" % o.target.get("name", "nothing"),
			o.target.get("name", "") == "Hogsback Express" and not o.finding() and not ride.get_tree().paused and o.visible) and ok
	o.show_map(false)
	r.driver = null
	for i in 20:
		await physics_frame
	await process_frame
	await process_frame
	var cam := ride.get_viewport().get_camera_3d()
	var line: PackedVector2Array = o.target.line
	var here := Vector2(cam.global_position.x, cam.global_position.z)
	var nearest := Geometry2D.get_closest_point_to_segment(here, line[0], line[1])
	var due := Compass.bearing_deg(Vector3(nearest.x - here.x, 0.0, nearest.y - here.y))
	var aim: Dictionary = ride.hud.compass.aim
	ok = _check("the HUD's tape points to it: %s at %s, %s; due %s, %s, the nearest of its line" % [aim.get("name", "nothing"),
			Compass.reading(aim.get("deg", NAN)), Compass.distance(aim.get("m", 0.0)), Compass.reading(due), Compass.distance(here.distance_to(nearest))],
			aim.get("name", "") == "Hogsback Express" and absf(Compass.turn_deg(due, aim.deg)) < 1.0 and absf(aim.m - here.distance_to(nearest)) < 2.0) and ok
	# Esc leaves the find box and nothing else; Z the whole map and back.
	o.show_map(true)
	await process_frame
	_key(KEY_SLASH, "/".unicode_at(0))
	await process_frame
	_key(KEY_ESCAPE, 0)
	for i in 3:
		await process_frame
	var still: bool = o.visible and not o.finding() and not ride.get_tree().paused and not ride.pause.panel.visible and o.target.get("name", "") == "Hogsback Express"
	_key(KEY_Z, "z".unicode_at(0))
	await process_frame
	var whole: bool = o.whole and o.view == o.whole_rect
	_key(KEY_Z, "z".unicode_at(0))
	await process_frame
	ok = _check("Esc shuts the find box alone; Z shows the whole map %.1f by %.1f km and the ski area %.1f by %.1f km again" % [
			o.whole_rect.size.x / 1000.0, o.whole_rect.size.y / 1000.0, o.area.size.x / 1000.0, o.area.size.y / 1000.0],
			still and whole and not o.whole and o.view == o.area) and ok
	# An arrow held as "/" goes down, as a steering player's is: the box still takes the letters (the review of #3).
	var typed := []
	for arrow: Key in [KEY_LEFT, KEY_UP, KEY_RIGHT, KEY_DOWN]:
		_hold(arrow, true)
		await process_frame
		_key(KEY_SLASH, "/".unicode_at(0))
		await process_frame
		_hold(arrow, false)
		await process_frame
		for ch in "hog":
			_key(OS.find_keycode_from_string(ch.to_upper()), ch.unicode_at(0))
			await process_frame
		await process_frame
		typed.append([OS.get_keycode_string(arrow), o._find_box.text, o.finds[0].name if not o.finds.is_empty() else "nothing", o.finding()])
		_key(KEY_ESCAPE, 0)
		for i in 3:
			await process_frame
	ok = _check("an arrow held through \"/\", then \"hog\": %s" % ", ".join(typed.map(func(t): return "%s \"%s\" finds %s" % [t[0], t[1], t[2]])),
			typed.all(func(t): return t[1] == "hog" and t[2] == "Hogsback Express" and t[3]) and not o.finding() and not ride.get_tree().paused) and ok
	# A click on the map shuts the find box, and the help line says how to leave it while G types a letter.
	_key(KEY_SLASH, "/".unicode_at(0))
	await process_frame
	var help: String = o.help_text()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = o.map_rect().get_center()
	click.global_position = click.position
	for down in [true, false]:
		click.pressed = down
		Input.parse_input_event(click.duplicate())
	for i in 3:
		await process_frame
	ok = _check("a click on the map shuts the find box, the ride going on; the help line while it was open: \"%s\"" % help,
			not o.finding() and not ride.get_tree().paused and o.visible and help.contains("Esc") and not help.contains("G:")) and ok
	o.show_map(false)
	r.driver = ride.keys
	return ok


## A key down and up as the keyboard sends it, with the character it types.
func _key(key: Key, unicode: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = key
		e.physical_keycode = key
		e.unicode = unicode if down else 0
		e.pressed = down
		Input.parse_input_event(e)


## A key going down or coming up alone, so that it is held between.
func _hold(key: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = key
	e.physical_keycode = key
	e.pressed = down
	Input.parse_input_event(e)


func _put_back(ride: Node) -> bool:
	print("Put back")
	var places = ride.free_ride_mode.free_places()
	ride.free_ride_mode.start_free_ride(FAR_OFF)
	await _until_riding(ride)
	var r: CharacterBody3D = ride.rider
	var far: float = places.off_lines_m(r.global_position)
	for i in 3 * Engine.physics_ticks_per_second:
		await physics_frame
	var ok := _check("%.0f m from every run's line, 3 s later: still there, put back %d times" % [far, ride.respawns],
			far > OFF_RESET_M and ride.respawns == 0 and ride.free_ride_mode.session.resets.is_empty())
	# Under the ground.
	var h: float = places.world.height(FAR_OFF.x, FAR_OFF.z)
	var under := Vector3(FAR_OFF.x, h - Course.OFF_MAP_M - 5.0, FAR_OFF.z)
	ok = await _reset_to(ride, under, "off the map", "under the ground") and ok
	# Past the map's edge.
	var o = ride.free_ride_mode.map_overlay()
	var past := Vector3(o.bounds.end.x + 500.0, places.low_y - Course.OFF_MAP_M - 5.0, 0.0)
	ok = await _reset_to(ride, past, "off the map", "past the map's east edge") and ok
	# In the Sound, too slow to skim, after its 2 s.
	var bay := Vector3(ELLIOTT_BAY.x, places.sound_y + 0.2, ELLIOTT_BAY.z)
	ok = await _reset_to(ride, bay, "sunk", "in Elliott Bay") and ok
	# The wait for the ground holds through the free camera.
	ride.free_ride_mode._free_ride_back("asked")
	ride.toggle_free()
	ride.toggle_free()
	var held: bool = not r.is_physics_processing() and ride._held.keys() == [ride.Hold.PUT_BACK]
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	ok = _check("the free camera on and off during a put-back's wait: still waiting on its hold alone, then riding with none",
			held and r.is_physics_processing() and ride._held.is_empty()) and ok
	return ok


## Each hold in a free-ride by its name (task I6): the heli's map, the bus, the walker out and a put-back on foot. The
## rider's physics is on exactly when none is held; the walker's, under the rider's own hold (on foot) and no other.
func _held_still(ride: Node) -> bool:
	print("Held still")
	ride.free_ride_mode.start_free_ride(STREET_A, (STREET_B - STREET_A).normalized())
	await _until_riding(ride)
	var r: CharacterBody3D = ride.rider
	var ok := _check("riding: nothing held, the rider's physics on", ride._held.is_empty() and r.is_physics_processing())
	ride.free_ride_mode.phone_heli()
	ok = _check("H: the heli's map up, its hold alone (%s), the rider's physics off" % _holds(ride), ride.state == ride.State.HELI
			and ride._held.keys() == [ride.Hold.HELI] and not r.is_physics_processing()) and ok
	ride.free_ride_mode.overlay.cancel_pick()
	ok = _check("no pick: riding, nothing held, the rider's physics on", ride.state == ride.State.RIDE and ride._held.is_empty()
			and r.is_physics_processing()) and ok
	ride.hold_for_bus(true)
	ok = _check("the bus loading: its hold alone, the rider's physics off", ride._held.keys() == [ride.Hold.BUS] and not r.is_physics_processing()) and ok
	ride.hold_for_bus(false)
	ok = _check("let go by the bus: nothing held, the rider's physics on", ride._held.is_empty() and r.is_physics_processing()) and ok
	ride.free_ride_mode._step_out()
	var w: CharacterBody3D = ride.walker
	ok = _check("stepped out: the foot's hold alone, the rider's physics off and the walker's on", ride._held.keys() == [ride.Hold.FOOT]
			and not r.is_physics_processing() and w.is_physics_processing()) and ok
	ride.free_ride_mode._free_ride_back("asked")
	ok = _check("put back on foot: the put-back's hold beside the foot's (%s), the walker held too" % _holds(ride),
			ride._held.size() == 2 and ride.is_held(ride.Hold.PUT_BACK) and ride.is_held(ride.Hold.FOOT) and not w.is_physics_processing()
			and not r.is_physics_processing()) and ok
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	ok = _check("its wait over: the foot's hold alone, the walker walking again", ride._held.keys() == [ride.Hold.FOOT] and w.is_physics_processing()
			and not r.is_physics_processing()) and ok
	ride.free_ride_mode._click_in()
	ok = _check("clicked in: nothing held, the rider's physics on, the walker's off", ride._held.is_empty() and r.is_physics_processing()
			and not w.is_physics_processing()) and ok
	ride.show_menu()
	await physics_frame
	return _check("the menu: its hold alone", ride._held.keys() == [ride.Hold.MENU] and not r.is_physics_processing()) and ok


## Holds' names, for the messages.
func _holds(ride: Node) -> String:
	return ", ".join(PackedStringArray(ride._held.keys().map(func(k: int) -> String: return ride.Hold.find_key(k))))


## Puts the rider at p and waits for the reset: for why, to the nearest clear place, on its feet after.
func _reset_to(ride: Node, p: Vector3, why: String, what: String) -> bool:
	var r: CharacterBody3D = ride.rider
	var places = ride.free_ride_mode.free_places()
	var before: int = ride.free_ride_mode.session.resets.size()
	r.driver = null
	r.place(p, Vector3.FORWARD)
	var t0 := Time.get_ticks_msec()
	for i in 5 * Engine.physics_ticks_per_second:
		await physics_frame
		if ride.free_ride_mode.session.resets.size() > before:
			break
	if ride.free_ride_mode.session.resets.size() == before:
		return _check("%s: put back within 5 s" % what, false)
	var e: Dictionary = ride.free_ride_mode.session.resets[-1]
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
	var places = ride.free_ride_mode.free_places()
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
	ride.free_ride_mode.start_free_ride(away, g0.dir)
	await _until_riding(ride)
	var free_push: float = ride.rider.profile.skate_max
	ride.rider.driver = Pusher.new(g0.pos)
	var t := 0
	while ride.free_ride_mode.session != null and t < 40 * Engine.physics_ticks_per_second:
		await physics_frame
		t += 1
	ok = _check("pushing into %s's gate starts it after %.1f s" % [g0.name, float(t) / Engine.physics_ticks_per_second],
			ride.free_ride_mode.session == null and ride.active_event.get("id", "") == g0.event.id and ride.state == ride.State.COUNT) and ok
	ok = _check("the push is %.1f m/s free-riding and the plank's own %.1f in the event, its own resource again" % [free_push, ride.rider.profile.skate_max],
			free_push == CITED_MS and ride.rider.profile == ride.profiles[0] and ride.profiles[0].skate_max < CITED_MS) and ok
	await _leave_event(ride)
	ok = _check("Leaving it: riding free again at its gate, no event and no menu", ride.free_ride_mode.session != null and ride.active_event.is_empty() and not ride.picker.visible) and ok
	ok = _check("  and the event's ghost gone with it: nothing recording, no figure", ride.ghosts.recording == null and ride.ghosts.figure == null) and ok
	await _until_riding(ride)
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	ok = _check("standing in the gate it came back to starts nothing", ride.free_ride_mode.session != null) and ok
	# Every gate, by being in it.
	for g in gates:
		ride.free_ride_mode.start_free_ride(g.pos + g.dir * (FreeRide.REARM_M + 10.0), g.dir)
		await _until_riding(ride)
		ride.rider.place(g.pos + Vector3.UP * 0.2, g.dir)
		await physics_frame
		await physics_frame
		ok = _check("%s: its gate starts %s" % [g.name, g.event.format], ride.free_ride_mode.session == null and ride.active_event.get("id", "") == g.event.id and ride.hub_return) and ok
		var event_id: String = ride.active_event.id
		await _tap(KEY_ESCAPE)
		(ride.pause.panel.find_child("Restart", true, false) as Button).pressed.emit()
		await physics_frame
		await physics_frame
		ok = _check("  Restart: the event again, still from the ride, with the tree running", ride.active_event.get("id", "") == event_id and ride.free_ride_mode.session == null
				and ride.hub_return and not paused and ride.state == ride.State.COUNT) and ok
		await _leave_event(ride)
		ok = _check("  and leaving it comes back", ride.free_ride_mode.session != null and ride.active_event.is_empty() and not ride.picker.visible and not ride.hub_return) and ok
	# The autopilot rides by.
	ride.free_ride_mode.start_free_ride(g0.pos + g0.dir * (FreeRide.REARM_M + 10.0), g0.dir)
	await _until_riding(ride)
	ride.toggle_autopilot()
	ride.rider.place(g0.pos + Vector3.UP * 0.2, g0.dir)
	await physics_frame
	await physics_frame
	ok = _check("the autopilot wandering through a gate starts nothing", ride.free_ride_mode.session != null) and ok
	ride.toggle_autopilot()
	await physics_frame
	await physics_frame
	ok = _check("  nor taking the keys back inside it", ride.free_ride_mode.session != null and ride.rider.driver == ride.keys) and ok
	# A put-back that lands in a gate: the run's start a gate stands on is where the nearest street or piste is.
	var on_start: Array = gates.filter(func(g): return places.nearest(g.pos, g.dir).pos.distance_to(g.pos) <= FreeRide.GATE_R_M)
	ok = _check("a gate at a put-back's place (%d of %d)" % [on_start.size(), gates.size()], not on_start.is_empty()) and ok
	if not on_start.is_empty():
		var g1: Dictionary = on_start[0]
		ride.free_ride_mode.start_free_ride(g1.pos + g1.dir * (FreeRide.REARM_M + 10.0), g1.dir)
		await _until_riding(ride)
		ride.rider.global_position = g1.pos + Vector3.UP * 0.2  # put back from here, before a frame sees it in the gate
		ride.free_ride_mode._free_ride_back("asked")
		for i in 2 * Engine.physics_ticks_per_second:
			await physics_frame
		ok = _check("  put back into %s's gate: it starts nothing" % g1.name, ride.free_ride_mode.session != null and ride.active_event.is_empty()) and ok
	ride.show_menu()
	ok = _check("Esc from a free-ride: the menu", ride.state == ride.State.MENU and ride.picker.visible and not get_root().get_node("Maps").free_riding) and ok
	return ok


## Skins in a free-ride (task D4): see the head of this file, 7.
func _skins(ride: Node) -> bool:
	print("Skins")
	var ok := await _skins_t(ride)
	ok = await _skins_stop(ride) and ok
	var plane := _sky_plane(ride)
	ok = await _skins_climb(ride, plane) and ok
	ok = await _skins_event(ride, plane) and ok
	plane.queue_free()
	ride.show_menu()
	return ok


## T on a flat street: on skins and back, and back on the free-ride's own push.
func _skins_t(ride: Node) -> bool:
	var tps: int = ProjectSettings.get_setting("physics/common/physics_ticks_per_second")
	ride.free_ride_mode.start_free_ride(STREET_A, (STREET_B - STREET_A).normalized())
	await _until_riding(ride)
	var r: CharacterBody3D = ride.rider
	for i in 30:
		await physics_frame
	var push: float = r.profile.skate_max
	var change_s: float = load(r.profile.skins_path).change_s
	await _tap(KEY_T)
	var ok := _check("T in a free-ride (tour_allowed %s): changing over" % ride.tour_allowed, ride.tour_allowed and r.changing_over())
	for i in int((change_s + 0.2) * tps):
		await physics_frame
	ok = _check("  on skins %.0f s later: \"%s\"" % [change_s, ride.hud.trick.text], r.on_skins() and not r.changing_over()
			and ride.hud.trick.text.begins_with("On skins")) and ok
	await _tap(KEY_T)
	for i in int((change_s + 0.2) * tps):
		await physics_frame
	ok = _check("  T again: riding, on the free-ride's push of %.1f m/s" % r.profile.skate_max, not r.on_skins() and not r.changing_over()
			and r.profile.skate_max == push and push == CITED_MS) and ok
	return ok


## The menu's start on skins, picked at a bus stop's mark: there, on skins, offered the bus, and up the street at Munter's pace.
func _skins_stop(ride: Node) -> bool:
	var places = ride.free_ride_mode.free_places()
	var o = ride.free_ride_mode.map_overlay()
	var maps: Node = get_root().get_node("Maps")
	var stop: Dictionary = places.marks.filter(func(m): return m.kind == "stop")[0]
	ride.show_menu()
	await process_frame  # its first button takes the focus then, before the picks below rebuild the list
	var button: Button = ride.picker.find_child("FreeRideSkins", true, false)
	ride.pick_rider("snowboard")
	var none: bool = button != null and button.disabled
	ride.pick_rider("ski")
	var ok := _check("the menu's start on skins: offered on skis, not on the solid board", none and not button.disabled)
	button.pressed.emit()
	await process_frame
	ok = _check("  it opens the map to pick on", o.picking and o.visible) and ok
	o.pick_at(o.to_px(stop.pos))
	await _until_riding(ride)
	await process_frame
	await process_frame
	var r: CharacterBody3D = ride.rider
	ok = _check("  a pick at the mark of the %s starts there on skins, %.1f m from it, offered the bus (%s)" % [stop.name,
			_flat_m(r.global_position, stop.pos), maps.nearby.get("title", "none")],
			r.on_skins() and _flat_m(r.global_position, stop.pos) < 1.0 and not maps.nearby.is_empty()) and ok
	ok = await _walk_up(ride, "  from that stop") and ok
	return ok


## Up the steepest clear way from where the rider stands on skins, held WALK_S: the distance walked against Munter's pace for
## each frame's pitch along the plank (RiderProfile.skin_pace()), within test_rider_physics.gd's 5 %.
func _walk_up(ride: Node, what: String) -> bool:
	var tps: int = ProjectSettings.get_setting("physics/common/physics_ticks_per_second")
	var r: CharacterBody3D = ride.rider
	var world = ride.free_ride_mode.free_places().world
	var p: Vector3 = r.global_position
	var way := Vector3.ZERO
	var rise := 0.0
	for i in 16:
		var d := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 16.0)
		var clear := true
		for k in range(1, 13):  # 18 m: a walk of WALK_S at the 0.6 m/s of a 5° street goes 13
			var q := p + d * 1.5 * k
			var hq: float = world.height(q.x, q.z)
			clear = clear and not is_nan(hq) and world.spot(q.x, hq, q.z) == 0
		var h: float = world.height(p.x + d.x * 15.0, p.z + d.z * 15.0)
		if clear and not is_nan(h) and h - p.y > rise:
			rise = h - p.y
			way = d
	if way == Vector3.ZERO:
		return _check("%s: a clear way uphill" % what, false)
	r.driver = Heading.new(way)
	for i in 2 * tps:  # round onto it, and into the stride
		await physics_frame
	var skins: Resource = r.profile
	var due := 0.0
	var walked := 0.0
	var low := INF
	var high := -INF
	var y0 := r.global_position.y
	var at := r.global_position
	for i in int(WALK_S * tps):
		await physics_frame
		var n: Vector3 = r.ground_normal
		var fwd: Vector3 = (r.heading - n * r.heading.dot(n)).normalized()
		due += skins.skin_pace(fwd.y) / tps
		walked += r.global_position.distance_to(at)
		at = r.global_position
		low = minf(low, rad_to_deg(asin(fwd.y)))
		high = maxf(high, rad_to_deg(asin(fwd.y)))
	r.driver = ride.keys
	var gain := (r.global_position.y - y0) / WALK_S * 3600.0
	return _check("%s, %.0f s up ground pitched %.1f to %.1f° along the plank: %.2f m walked against Munter's %.2f, %.0f m/h up" % [what,
			WALK_S, low, high, walked, due, gain], r.on_skins() and absf(walked - due) / due < PACE_WITHIN and gain > 0.0)


## On the plane: W steps up at T1's pace until the budget is spent and no higher after; skins from there climb 100 m at
## Munter's pace in the time lapse, which the clock counts; time runs as it did stepping up, steering, paused and off skins;
## R keeps the skins on, and stops a change-over.
func _skins_climb(ride: Node, plane: Node3D) -> bool:
	var tps: int = ProjectSettings.get_setting("physics/common/physics_ticks_per_second")
	var slope := deg_to_rad(SLOPE_DEG)
	ride.free_ride_mode.start_free_ride(FAR_OFF)
	await _until_riding(ride)
	var r: CharacterBody3D = ride.rider
	r.place(_foot(plane), Vector3.BACK)
	for i in 30:
		await physics_frame
	var ok := _check("in a free-ride the step-up's budget is %.0f m, all left" % ride.STEP_UP_M,
			r.on_snow and r.climb_budget == ride.STEP_UP_M and r.climb_left == ride.STEP_UP_M)
	# W, up the fall line: the step-up until the budget is spent, then nothing.
	var ys := r.global_position.y
	Input.action_press("ride_tuck")
	for i in tps:
		await physics_frame
	var y0 := r.global_position.y
	var spent_i := -1
	var spent_y := 0.0
	var later_y := 0.0
	var scale := 1.0
	var i := 0
	var step_ms0 := Time.get_ticks_msec()
	while i < 90 * tps and (spent_i < 0 or i < spent_i + 10 * tps):
		await physics_frame
		i += 1
		scale = maxf(scale, Engine.time_scale)
		if spent_i < 0 and r.climb_left <= 0.0:
			spent_i = i
			spent_y = r.global_position.y
		if spent_i >= 0 and i == spent_i + 2 * tps:
			later_y = r.global_position.y
	if spent_i < 0:
		Input.action_release("ride_tuck")
		return _check("W spends the step-up's budget within 90 s", false)
	print("    %d ticks of the step-up at x1 in %.1f s here: %.3f ms a tick" % [i, (Time.get_ticks_msec() - step_ms0) / 1000.0,
			float(Time.get_ticks_msec() - step_ms0) / i])
	var step_ref := minf(Rider.WALK_V, Rider.CLIMB_V / sin(slope)) * sin(slope) * 3600.0
	var step_rate := (spent_y - y0) / (float(spent_i) / tps) * 3600.0
	var past := r.global_position.y - spent_y
	ok = _check("W up the %.0f° plane steps up at %.0f m/h against T1's %.0f, %.2f m before the budget is spent, at time x%.0f" % [SLOPE_DEG,
			step_rate, step_ref, spent_y - ys, scale], absf(step_rate - step_ref) / step_ref < PACE_WITHIN
			and absf(spent_y - ys - ride.STEP_UP_M) < 0.05 and scale == 1.0) and ok
	ok = _check("  past it W gains no more height: %.3f m in the next 10 s, %.4f m in its last 8; \"%s\"" % [past,
			r.global_position.y - later_y, ride.hud.trick.text], past < 0.2 and absf(r.global_position.y - later_y) < 0.01 and r.on_snow
			and ride.hud.trick.text.begins_with("No step-up left")) and ok
	# T there with W held, and a kick turn back up the fall line on the keys.
	var change_s: float = load(r.profile.skins_path).change_s
	await _tap(KEY_T)
	for k in int((change_s + 0.2) * tps):
		await physics_frame
	ok = _check("  T there, W still held: on skins %.0f s later" % change_s, r.on_skins() and not r.changing_over()) and ok
	var steered_scale := 1.0
	var steered := 0
	while absf(r.heading.signed_angle_to(Vector3.BACK, Vector3.UP)) > 0.02 and steered < 5 * tps:
		var a: float = r.heading.signed_angle_to(Vector3.BACK, Vector3.UP)
		Input.action_release("ride_right" if a > 0.0 else "ride_left")
		Input.action_press("ride_left" if a > 0.0 else "ride_right")
		await physics_frame
		steered += 1
		if steered > 2:
			steered_scale = maxf(steered_scale, Engine.time_scale)
	Input.action_release("ride_left")
	Input.action_release("ride_right")
	ok = _check("  a kick turn up the fall line on the keys, %.1f s of it at time x%.0f" % [float(steered) / tps, steered_scale],
			steered < 5 * tps and steered_scale == 1.0) and ok
	# W walking straight on: 100 m up in the time lapse.
	var clock0: float = ride.clock
	var frames0 := Engine.get_process_frames()
	var ms0 := Time.get_ticks_msec()
	var ya := r.global_position.y
	var ticks := 0
	var real_s := 0.0
	var most := 1
	var lapsed_hud := ""
	while r.global_position.y - ya < CLIMB_M and ticks < 40 * 60 * tps:
		await physics_frame
		ticks += 1
		real_s += 1.0 / Engine.physics_ticks_per_second  # a tick's share of a real second at the rate it ran
		if ride.free_ride_mode.lapse > most:
			most = ride.free_ride_mode.lapse
			lapsed_hud = ride.hud.trick.text
	var sim_s := float(ticks) / tps
	var wall_s := (Time.get_ticks_msec() - ms0) / 1000.0
	var frames := Engine.get_process_frames() - frames0
	var hours: float = (CLIMB_M / tan(slope) / 1000.0 + CLIMB_M / 100.0) / 4.0  # Munter's, as test_rider_physics.gd works it
	var gain := (r.global_position.y - ya) / sim_s * 3600.0
	ok = _check("  %.0f m up on skins: %s on the clock (%s simulated, Munter's %s) in %.1f s of real time, %d frames at 60 a second, at up to x%d" % [
			CLIMB_M, _clock(ride.clock - clock0), _clock(sim_s), _clock(hours * 3600.0), real_s, frames, most],
			absf(ride.clock - clock0 - sim_s) < 1e-6 and real_s < sim_s / 8.0 and absf(frames / 60.0 - real_s) < 1.0
			and most == ride.free_ride_mode.LAPSE_MAX) and ok
	ok = _check("  the pace in simulated time %.0f m/h against Munter's %.0f; the HUD \"%s\" and \"%s\"" % [gain, CLIMB_M / hours,
			lapsed_hud, ride.hud.top.text], absf(gain - CLIMB_M / hours) / (CLIMB_M / hours) < PACE_WITHIN
			and lapsed_hud.ends_with("x%d" % ride.free_ride_mode.LAPSE_MAX) and ride.hud.top.text.contains(ride.hud.time(ride.clock))) and ok
	print("    %d ticks in %.1f s here: %.3f ms a tick, %.1f ms of physics a frame at x%d" % [ticks, wall_s, 1000.0 * wall_s / ticks,
			1000.0 * wall_s / ticks * ride.free_ride_mode.LAPSE_MAX, ride.free_ride_mode.LAPSE_MAX])
	# Steering, the pause, the air and W let go each bring time back, and walking on takes the lapse up again.
	Input.action_press("ride_left")
	for k in 3:
		await physics_frame
	var steer_back: bool = _real_time(tps)
	Input.action_release("ride_left")
	for k in 2 * tps:
		await physics_frame
	var again: int = ride.free_ride_mode.lapse
	ride.pause.open()
	var paused_back: bool = _real_time(tps)
	ride.pause.panel.close()
	for k in 2 * tps:
		await physics_frame
	var again_paused: int = ride.free_ride_mode.lapse
	r.global_position += Vector3.UP  # off the snow, its stride still built
	for k in 3:
		await physics_frame
	var air_back: bool = _real_time(tps) and not r.on_snow
	for k in 2 * tps:  # down, and walking on
		await physics_frame
	Input.action_release("ride_tuck")
	for k in 3:
		await physics_frame
	ok = _check("  real time again steering (%s), x%d walking on, paused (%s), x%d walking on, in the air (%s), and with W let go (%s)" % [
			steer_back, again, paused_back, again_paused, air_back, _real_time(tps)], steer_back and again > 1 and paused_back
			and again_paused > 1 and air_back and _real_time(tps)) and ok
	# R on skins keeps them on, R in the lapse times its line in real time, and R mid change-over stops a change-over.
	Input.action_press("ride_tuck")
	for k in 4 * tps:
		await physics_frame
	var lapsed: int = ride.free_ride_mode.lapse
	await _tap(KEY_R)
	var line_s: float = float(ride.hud.trick_until - Engine.get_physics_frames()) / tps
	Input.action_release("ride_tuck")
	ok = _check("  R on skins at x%d: \"%s\" for %.2f s more, at time x%.0f" % [lapsed, ride.hud.trick.text, line_s, Engine.time_scale],
			lapsed == ride.free_ride_mode.LAPSE_MAX and r.on_skins() and ride.hud.trick.text == "Back on the street, on skins" and line_s <= 2.5
			and _real_time(tps)) and ok
	for k in 2 * tps:
		await physics_frame
	ok = _check("  on skins on the street, standing", r.on_skins() and r.on_snow and r.velocity.length() < 0.05) and ok
	await _tap(KEY_T)
	for k in int((change_s + 0.2) * tps):
		await physics_frame
	await _tap(KEY_T)
	for k in int(0.5 * tps):
		await physics_frame
	var was: bool = r.changing_over()
	await _tap(KEY_R)
	ok = _check("  R changing over to skins: \"%s\"" % ride.hud.trick.text, was and not r.on_skins() and not r.changing_over()
			and ride.hud.trick.text.begins_with("Back on the street: the change-over stopped")) and ok
	for k in 2 * tps:
		await physics_frame
	ok = _check("  riding, at time x%.0f" % Engine.time_scale, not r.on_skins() and _real_time(tps)) and ok
	return ok


## From the ride into an event's gate: tour_from() there starts nothing, the event has no budget, and the ride after it
## has its budget back.
func _skins_event(ride: Node, plane: Node3D) -> bool:
	var tps: int = ProjectSettings.get_setting("physics/common/physics_ticks_per_second")
	var g: Dictionary = ride.free_ride_mode.free_places().gates[0]
	var away: Vector3 = g.pos + g.dir * (FreeRide.REARM_M + 10.0)
	ride.free_ride_mode.start_free_ride(away, g.dir)
	await _until_riding(ride)
	var r: CharacterBody3D = ride.rider
	var on: bool = ride.free_ride_mode.tour_from(g.pos + Vector3.UP * 0.2, g.dir)
	await physics_frame
	await physics_frame
	var ok := _check("tour_from() in the %s's gate: on skins, and it starts nothing" % g.name, on and r.on_skins() and ride.free_ride_mode.session != null)
	r.place(away + Vector3.UP * 0.2, g.dir)
	await physics_frame
	await physics_frame
	r.place(g.pos + Vector3.UP * 0.2, g.dir)
	await physics_frame
	await physics_frame
	ok = _check("  ridden into after: the event, with no budget (tour_allowed %s, %s m)" % [ride.tour_allowed, r.climb_budget],
			ride.free_ride_mode.session == null and ride.active_event.get("id", "") == g.event.id and not ride.tour_allowed
			and r.climb_budget == INF and r.climb_left == INF) and ok
	await _until_riding(ride)
	ride.set_physics_process(false)  # the plane is off its line, which would put it back
	r.place(_foot(plane), Vector3.BACK)
	for i in 30:
		await physics_frame
	var y0 := r.global_position.y
	Input.action_press("ride_tuck")
	for i in 45 * tps:
		await physics_frame
	Input.action_release("ride_tuck")
	ok = _check("  W in the event steps up %.1f m in 45 s, past the free-ride's %.0f" % [r.global_position.y - y0, ride.STEP_UP_M],
			r.global_position.y - y0 > ride.STEP_UP_M + 2.0) and ok
	ride.set_physics_process(true)
	await physics_frame
	await _leave_event(ride)
	ok = _check("  back in the free-ride after it: the budget full again", ride.free_ride_mode.session != null and ride.tour_allowed
			and r.climb_left == ride.STEP_UP_M) and ok
	return ok


## A 20° plane, a box falling towards -z, its middle at PLANE_AT.
func _sky_plane(_ride: Node) -> StaticBody3D:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40.0, 1.0, 2.0 * PLANE_FOOT_M + 40.0)
	cs.shape = box
	cs.position.y = -0.5  # its top through the body's origin
	body.add_child(cs)
	body.rotation.x = -deg_to_rad(SLOPE_DEG)
	current_scene.add_child(body)
	body.global_position = PLANE_AT
	return body


## Where a climb starts on the plane: PLANE_FOOT_M down it from the middle, just over it.
func _foot(plane: Node3D) -> Vector3:
	var slope := deg_to_rad(SLOPE_DEG)
	return plane.global_position - Vector3(0.0, sin(slope), cos(slope)) * PLANE_FOOT_M + Vector3.UP * 0.05


## Time as the project sets it: no lapse.
func _real_time(tps: int) -> bool:
	return Engine.time_scale == 1.0 and Engine.physics_ticks_per_second == tps


static func _clock(s: float) -> String:
	return "%d:%04.1f" % [int(s / 60.0), fmod(s, 60.0)]


func _city_sessions(ride: Node) -> bool:
	var ok := true
	for s in SESSIONS:
		print("5 minutes on %s" % s[0])
		ok = await _session(ride, s[1], s[2]) and ok
	return ok


## SESSION_S of the autopilot steering at random from at: no reset but off the map or sunk.
func _session(ride: Node, at: Vector3, seed_value: int) -> bool:
	ride.free_ride_seed = seed_value
	ride.free_ride_mode.start_free_ride(at)
	await _until_riding(ride)
	ride.toggle_autopilot()
	var r: CharacterBody3D = ride.rider
	var places = ride.free_ride_mode.free_places()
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
		if ride.free_ride_mode.session == null:
			break
		var resets: Array = ride.free_ride_mode.session.resets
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
			ride.free_ride_mode.session != null and ride.state == ride.State.RIDE)
	if ride.free_ride_mode.session == null:
		return false
	var s = ride.free_ride_mode.session
	var whys := {}
	for e in s.resets:
		whys[e.why] = whys.get(e.why, 0) + 1
		print("    %.0f s: %s, from (%.0f, %.1f, %.0f) to a %s %.0f m off" % [e.t, e.why, e.from.x, e.from.y, e.from.z, e.kind, e.m])
	var others: Array = whys.keys().filter(func(w): return w != "off the map" and w != "sunk")
	ok = _check("%.1f km ridden on the %s, up to %.0f m from its start and %.0f m from any run's line, stopped %.0f s, %d falls" % [s.ridden_m / 1000.0, r.profile.name, furthest, far, float(stopped) / Engine.physics_ticks_per_second, r.crashes.size()],
			s.ridden_m > SESSION_MOVED_M and far > OFF_RESET_M) and ok
	ok = _check("resets: %s, none but off the map or sunk" % (str(whys) if not whys.is_empty() else "none"), others.is_empty() and ride.respawns == s.resets.size()) and ok
	ok = _check("each landed on its feet", landed_bad == 0) and ok
	ride.toggle_autopilot()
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
		ride.free_ride_mode.start_free_ride(q)
		await _until_riding(ride)
		await process_frame
		await process_frame
		var offered: Dictionary = maps.nearby
		ok = _check("a rider dropped at the %s stop lands %.0f m from its sign, by one on the street, and is offered a bus (%s)" % [rt.title, _flat_m(ride.rider.global_position, q), offered.get("title", "none")],
				not offered.is_empty() and not current_scene.find_children("BusKerb_*", "", false, false).is_empty()) and ok
	ride.free_ride_mode.start_free_ride(stop)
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
			maps.current == "stevens" and there.free_ride_mode.session != null and not there.picker.visible) and ok
	var arrive: Vector3 = maps.arrival_stop()
	ok = _check("off the bus at its stop: %.1f m from it" % _flat_m(there.rider.global_position, arrive), _flat_m(there.rider.global_position, arrive) < 15.0) and ok
	var places = there.free_ride_mode.free_places()
	var runs: Array = places.marks.filter(func(m): return m.kind == "run")
	var gates: Array = places.gates
	ok = _check("this map's own: %d run starts, none named, the Seattle stop, %d gate (%s), no streets" % [runs.size(), gates.size(), gates[0].name if gates else ""],
			runs.size() == there.courses.size() and runs.filter(func(m): return m.major).is_empty() and gates.size() == 2 and places.streets.is_empty()) and ok
	var o = there.free_ride_mode.map_overlay()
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
	var under := Vector3(r.global_position.x, h - Course.OFF_MAP_M - 5.0, r.global_position.z)
	r.place(under, Vector3.FORWARD)
	for i in 3 * Engine.physics_ticks_per_second:
		await physics_frame
	var e: Dictionary = there.free_ride_mode.session.resets[-1] if not there.free_ride_mode.session.resets.is_empty() else {}
	ok = _check("off the map at %s: back on the %s" % [route.title, e.get("kind", "?")], e.get("kind", "") == "piste" and e.get("why", "") == "off the map" and r.on_snow) and ok
	print("5 minutes at %s" % route.title)
	ok = await _session(there, _far_from_runs(places, o.bounds), STEVENS_SEED) and ok
	ok = await _resort_map(there) and ok
	# And back: to the stop for this map, on skins, off at the other end on them (task D4).
	there._use_profile("ski")
	there.free_ride_mode.start_free_ride(arrive)
	await _until_riding(there)
	ok = _check("tour_from() at the %s stop: on skins" % route.title, there.free_ride_mode.tour_from(there.rider.global_position, there.rider.heading)) and ok
	t0 = Time.get_ticks_msec()
	maps.board(maps.departures()[0])
	await maps.travelled
	for i in 10:
		await process_frame
	var home: Node = current_scene.get_node("Ride")
	var seattle_stop := Vector3(route.seattle_xz[0], 0.0, route.seattle_xz[1])
	ok = _check("the bus back in %.1f s: free-riding in Seattle, %.1f m from the %s stop's sign, offered the bus again (%s)" % [(Time.get_ticks_msec() - t0) / 1000.0, _flat_m(home.rider.global_position, seattle_stop), route.title, maps.nearby.get("title", "none")],
			maps.current == "seattle" and home.free_ride_mode.session != null and not maps.nearby.is_empty()) and ok
	await _until_riding(home)
	ok = _check("  boarded on skins, off the bus on them", home.rider.on_skins() and home.tour_allowed) and ok
	ok = await _walk_up(home, "  from the stop") and ok
	return ok


## Esc, Restart and the way out in a free-ride: the ride holds, Restart is the same start again, the map
## closes for the panel, and the way out reaches the runs with nothing asked. An event over, from a gate,
## goes straight back to the ride.
func _the_pause(ride: Node) -> bool:
	print("The pause")
	var panel: Control = ride.pause.panel
	var dir := (STREET_B - STREET_A).normalized()
	ride.free_ride_mode.start_free_ride(STREET_A, dir)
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
			and ride.rider.global_position == at and ride.clock == clock and ride.free_ride_mode.session != null and _flat_m(at, from) > 5.0)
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
			not paused and ride.state == ride.State.COUNT and ride.free_ride_mode.session != null and ride.course == null and ride.clock == 0.0
			and ride.free_ride_mode.session.ridden_m == 0.0 and _flat_m(ride.rider.global_position, from) < 1.0) and ok
	await _until_riding(ride)
	ride.free_ride_mode.map_overlay().show_map(true)
	await _tap(KEY_ESCAPE)
	ok = _check("Esc with the map open: the map closed, the panel up", paused and panel.visible and not ride.free_ride_mode.overlay.visible) and ok
	await _tap(KEY_ESCAPE)
	await _tap(KEY_ESCAPE)
	back.pressed.emit()
	await physics_frame
	ok = _check("Back to the runs: the menu, nothing asked, the free-ride over and its push gone", ride.state == ride.State.MENU and ride.picker.visible and ride.free_ride_mode.session == null
			and not paused and not panel.visible and ride.rider.profile == ride.profile) and ok
	# Over, from a gate: a stage's result goes straight back to the ride, as an event over goes to the runs.
	var g: Dictionary = ride.free_ride_mode.free_places().gates[0]
	ride.free_ride_mode.start_free_ride(g.pos + g.dir * (FreeRide.REARM_M + 10.0), g.dir)
	await _until_riding(ride)
	ride.rider.place(g.pos + Vector3.UP * 0.2, g.dir)
	await physics_frame
	await physics_frame
	ride.state = ride.State.DONE
	ride.result_state = ride.Result.OVER
	await _tap(KEY_ESCAPE)
	ok = _check("Esc over an event that's over: back in the free-ride, the panel down", ride.free_ride_mode.session != null and ride.active_event.is_empty() and not paused and not panel.visible) and ok
	await _until_riding(ride)
	return ok


## Out of an event ridden into at a gate, through the panel: Esc, the way out, then the question.
func _leave_event(ride: Node) -> void:
	await _tap(KEY_ESCAPE)
	var back: Button = ride.pause.panel.find_child("Back", true, false)
	assert(back.text == "Back to the free-ride")
	back.pressed.emit()
	(ride.pause.panel.find_child("Forfeit", true, false) as Button).pressed.emit()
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
	var y: float = ride.terrain.data.get_height(p)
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
