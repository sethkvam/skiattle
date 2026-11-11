# Headless check of the heli (scripts/heli.gd, the mode in scripts/ride.gd):
#   1. shut until Q2's seam opens it; H opens the map with the rider held still, whatever the steering keys
#      say; Esc goes back to the ride; no bus while it's up; the ride can end with it in the air;
#   2. one whole flight, the camera over the ground and the rider out of sight and still all the way; the riding HUD
#      down from H to the drop and up after it, the line counting down over the cruise, and the machine in sight of
#      the pickup's camera every frame and MACHINE_PX across at its end (task R6), there and in a street downtown;
#   3. a drop to each city run start, each bus stop and gate, each ski area's top lift on every plank, and
#      RANDOM_POINTS random points on each map;
#   4. each drop lands on a collider, under nothing, in nothing, over the terrain, no further than the cap;
#   5. a flip key held through the door lands clean with no trick, and a key pressed after the door opens counts (task T7);
#   6. a flight's phase is written in one place, and nothing in scripts/ or tools/ compares one as a string (R6).
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_heli.gd
# The files it writes are in a scratch folder (tools/scratch.gd), never the player's.
extends SceneTree

const Scratch = preload("res://tools/scratch.gd")
const Events = preload("res://scripts/events.gd")
const Heli = preload("res://scripts/heli.gd")
const Rider = preload("res://scripts/rider.gd")
const Scoring = preload("res://scripts/scoring.gd")

const RANDOM_POINTS := 50
const SEED := 3
const AREAS := ["baker", "stevens", "crystal"]
const FAR_OFF := Vector3(1800.0, 0.0, 1800.0)   # Beacon Hill, with no run near
const ELLIOTT_BAY := Vector3(-2500.0, 0.0, -500.0)
const LAKE_UNION := Vector3(-600.0, 0.0, -4000.0)
const DOWNTOWN := Vector3(0.0, 0.0, -1200.0)    # among the towers
const CROSS_CHECKS := [Vector2(0.0, -1200.0), Vector2(300.0, -1000.0), Vector2(-300.0, -1500.0), Vector2(600.0, -1600.0), Vector2(-900.0, -3200.0)]
const ON_IT_M := 0.6        # m between the rider's soles and what a ray from the sky first meets
const UNDER_M := 0.5        # m under the terrain's height that would be under the terrain, and not the 2 m grid
const STILL_S := 0.5        # s after a landing it's watched for
const SCREEN := Vector2(1920.0, 1080.0)  # the display the pickup is judged on (#72's renders)
const MACHINE_PX := 480.0   # px across the machine's bounds at the pickup's end, at least: a quarter of SCREEN's width


var _summary := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	Scratch.saves()
	var maps: Node = get_root().get_node("Maps")
	var ride: Node = await _load(maps.seattle_scene)
	ride._use_profile("ski")
	var ok := _check("the cap is the rider's own clean landing, %.1f m, and the door hovers %.1f m up" % [Heli.DROP_CAP_M, Heli.DROP_M],
			Heli.DROP_CAP_M == Rider.EFH_CLEAN and Heli.DROP_M < Heli.DROP_CAP_M and deg_to_rad(Heli.SAFE_SLOPE_DEG) < deg_to_rad(Rider.LAND_TOL_DEG))
	ok = _phases_in_one_place() and ok
	for section in [_the_phone, _a_whole_flight, _pickup_in_a_street, _off_the_door, _elevates, _run_starts, _stops_and_gates]:
		var t1 := Time.get_ticks_msec()
		ok = await section.call(ride) and ok
		print("  in %.1fs" % ((Time.get_ticks_msec() - t1) / 1000.0))
	var t2 := Time.get_ticks_msec()
	ok = await _random_points(ride, "seattle") and ok
	print("  in %.1fs" % ((Time.get_ticks_msec() - t2) / 1000.0))
	for key in AREAS:
		t2 = Time.get_ticks_msec()
		maps.free_riding = false
		ride = await _load("res://resorts/%s/%s.tscn" % [key, key])
		ride._use_profile("ski")
		ok = await _top_lift(ride, key) and ok
		ok = await _random_points(ride, key) and ok
		print("  in %.1fs" % ((Time.get_ticks_msec() - t2) / 1000.0))
	print("heli: %s in %.1fs" % ["PASS" if ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if ok else 1)


func _load(path: String) -> Node:
	var t0 := Time.get_ticks_msec()
	change_scene_to_file(path)
	for i in 30:
		await process_frame
	print("%s loaded in %.1fs" % [path, (Time.get_ticks_msec() - t0) / 1000.0])
	return current_scene.get_node("Ride")


func _the_phone(ride: Node) -> bool:
	print("The phone")
	ride.free_ride_mode.start_free_ride(FAR_OFF)
	await _until_riding(ride)
	var r: CharacterBody3D = ride.rider
	var o = ride.free_ride_mode.map_overlay()
	ride.heli_open = false
	_press(KEY_H)
	await process_frame
	await process_frame
	var ok := _check("shut until the city's goal is met: H says so (\"%s\") and rides on" % ride.hud.trick_text,
			ride.state == ride.State.RIDE and not o.visible and ride.hud.trick_text == Heli.LOCKED)
	ride.heli_open = true
	_press(KEY_H)
	await process_frame
	await process_frame
	ok = _check("open: H opens the map to pick on, the rider held", ride.state == ride.State.HELI and o.picking and o.visible and not r.is_physics_processing()) and ok
	# The steering keys are the map's cursor now, and none of the rider's (the review of #56).
	var at: Vector3 = r.global_position
	var heading: Vector3 = r.heading
	var cursor: Vector2 = o.cursor
	Input.action_press("ride_left")
	Input.action_press("ride_tuck")
	for i in 30:
		await physics_frame
	await process_frame
	Input.action_release("ride_left")
	Input.action_release("ride_tuck")
	ok = _check("0.5 s of steering and pushing moves the cursor %.0f px and the rider %.2f m" % [o.cursor.distance_to(cursor), r.global_position.distance_to(at)],
			o.cursor.distance_to(cursor) > 10.0 and r.global_position == at and r.heading == heading) and ok
	_press(KEY_ESCAPE)
	await process_frame
	await process_frame
	ok = _check("Esc on the map: riding again where it was, the flight let go", ride.state == ride.State.RIDE and not o.visible and r.is_physics_processing()
			and ride.free_ride_mode.session != null and ride.heli == null) and ok
	# Beside a bus stop: no bus while the map is up or the heli flies.
	var maps: Node = get_root().get_node("Maps")
	var stops: Array = ride.free_ride_mode.free_places().marks.filter(func(m): return m.kind == "stop")
	ride.free_ride_mode.start_free_ride(stops[0].pos)
	await _until_riding(ride)
	await process_frame
	await process_frame
	var offered: bool = not maps.nearby.is_empty()
	ride.free_ride_mode.phone_heli()
	await process_frame
	await process_frame
	ok = _check("beside a bus stop (offered: %s), no bus while the map is up" % offered, offered and maps.nearby.is_empty()) and ok
	o.cancel_pick()
	await process_frame
	await process_frame
	ok = _check("  and offered again after", not maps.nearby.is_empty()) and ok
	# The ride ends while it looks for the place. The flight's coroutine goes on if anything still holds the flight,
	# and with the flight if nothing does; the gate fails on the script error the first of those used to be.
	for held in [true, false]:
		ride.free_ride_mode.start_free_ride(FAR_OFF)
		await _until_riding(ride)
		ride.free_ride_mode.fly_heli({"x": ELLIOTT_BAY.x, "z": ELLIOTT_BAY.z, "mark": {}})
		await physics_frame
		var flight: Variant = ride.heli if held else null
		var looking: Heli.Phase = ride.heli.phase
		ride._show_menu()
		for i in 10:
			await physics_frame
		ok = _check("the ride ended in the %s, the flight %s: the menu, no heli and no spot left" % [Heli.phase_name(looking), "held" if flight else "let go"],
				looking == Heli.Phase.SEARCH and ride.state == ride.State.MENU and ride.heli == null and current_scene.find_children("HeliSpot*", "", false, false).is_empty()) and ok
	ride.free_ride_mode.start_free_ride(FAR_OFF)
	await _until_riding(ride)
	# The ride ends with the heli in the air.
	ride.free_ride_mode.fly_heli({"x": FAR_OFF.x, "z": FAR_OFF.z, "mark": {}})
	await _until_flying(ride)
	var machine: Node = ride.heli.machine
	var cam: Node = ride.heli.cam
	ride._show_menu()
	await process_frame
	ok = _check("the ride ended in the air: the menu, no heli left, no bus held", ride.state == ride.State.MENU and ride.heli == null and not is_instance_valid(machine) and not is_instance_valid(cam) and not maps.held) and ok
	# H while a put-back waits for its ground: refused, as F is, or the wait froze and the drop hung the rider at the door.
	ride.free_ride_mode.start_free_ride(FAR_OFF)
	await _until_riding(ride)
	ride.free_ride_mode._free_ride_back("asked")
	ride.free_ride_mode.phone_heli()
	await process_frame
	ok = _check("H during a put-back's wait: refused, the wait still running", ride.state == ride.State.RIDE and not o.picking and ride.free_ride_mode._free_pause > 0.0) and ok
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	# A second pick stops the first flight rather than leaving its machine, camera and spot behind.
	ride.free_ride_mode.fly_heli({"x": FAR_OFF.x, "z": FAR_OFF.z, "mark": {}})
	await physics_frame
	var first: Variant = ride.heli
	ride.free_ride_mode.fly_heli({"x": FAR_OFF.x, "z": FAR_OFF.z, "mark": {}})
	await physics_frame
	ok = _check("a second fly_heli() stops the first flight", first != null and ride.heli != first and first.sky.cancelled) and ok
	ride._show_menu()
	for i in 10:
		await physics_frame
	return ok


func _a_whole_flight(ride: Node) -> bool:
	print("A whole flight")
	var runs: Array = ride.free_ride_mode.free_places().marks.filter(func(m): return m.kind == "run")
	var o = ride.free_ride_mode.map_overlay()
	ride.free_ride_mode.start_free_ride(runs[0].pos, runs[0].dir)
	await _until_riding(ride)
	var r: CharacterBody3D = ride.rider
	var at: Vector3 = r.global_position
	var far := _farthest(runs, at)
	r.driver = null
	var riding: Control = ride.hud.get_node("Riding")
	ride.free_ride_mode.phone_heli()
	await process_frame
	var riding_up := 1 if riding.visible else 0  # frames the riding HUD showed, from H to the drop
	o.pick_at(o.to_px(far.pos))
	var t0 := Time.get_ticks_msec()
	var before: int = ride.free_ride_mode.heli_drops.size()
	var bad_cam := 0
	var moved := 0.0
	var frames := 0
	var top_y := -INF
	var slowest := 0
	var hidden_at := -1
	var phases := {}
	var skipped_tab := true
	await _until_flying(ride)
	var f = ride.heli
	var w := Watch.new()
	var want_s: float = Heli.PICKUP_S + f._cruise_s + Heli.HOVER_S
	_press(KEY_TAB)  # the free camera, and Esc: neither does anything in the air
	_press(KEY_ESCAPE)
	var last := Time.get_ticks_usec()
	while ride.free_ride_mode.heli_drops.size() == before:
		await physics_frame
		frames += 1
		var now := Time.get_ticks_usec()
		slowest = maxi(slowest, now - last)
		last = now
		if ride.heli == null:
			break
		phases[f.phase] = phases.get(f.phase, 0) + 1
		skipped_tab = skipped_tab and ride.state == ride.State.HELI
		riding_up += 1 if riding.visible else 0
		_watch(w, ride, f)
		moved = maxf(moved, r.global_position.distance_to(at))
		if not r.visible and hidden_at < 0:
			hidden_at = frames
		var c: Vector3 = f.cam.global_position
		top_y = maxf(top_y, f.machine.global_position.y)
		var h: float = ride.terrain.data.get_height(c)
		if not is_nan(h) and c.y < h + 1.0:
			bad_cam += 1
	var d: Dictionary = ride.free_ride_mode.heli_drops[-1]
	var s := float(frames) / Engine.physics_ticks_per_second
	var counts := {}
	for p in phases:
		counts[Heli.phase_name(p)] = phases[p]
	var ok := _check("%s: %.1f km in %.1f s of shot (%s frames), %.1f s of it due, the slowest frame %.1f ms [%d ms]" % [far.name, d.flight_m / 1000.0, s, str(counts), want_s, slowest / 1000.0, Time.get_ticks_msec() - t0],
			absf(s - want_s) < 0.2 and phases.has(Heli.Phase.PICKUP) and phases.has(Heli.Phase.CRUISE) and phases.has(Heli.Phase.HOVER))
	ok = _check("a short flight: at most %.0f s, for %.0f s at the H125's cruise" % [Heli.PICKUP_S + Heli.CRUISE_MAX_S + Heli.HOVER_S, d.flight_m / Heli.CRUISE_MS], s <= Heli.PICKUP_S + Heli.CRUISE_MAX_S + Heli.HOVER_MAX_S + 0.1) and ok
	ok = _check("the rider out of sight from frame %d, not moved till let go (%.2f m), Tab and Esc did nothing" % [hidden_at, moved], hidden_at > 0 and moved == 0.0 and skipped_tab) and ok
	ok = _check("the camera over the ground all the way (%d frames under), the heli up to %.0f m" % [bad_cam, top_y], bad_cam == 0 and top_y > at.y) and ok
	ok = _check("the riding HUD down from H to the drop (%d frames up)" % riding_up, riding_up == 0) and ok
	ok = _seen(w, "from %s's start, a street (%.0f, %.0f)" % [runs[0].name, at.x, at.z], f) and ok
	ok = _check("the line's seconds over the cruise, %s, fall with the distance left at %.0f m/s (%.1f s off at most)" % [_ends(w.said), Heli.CRUISE_MS, w.off_by],
			w.said.size() > 1 and w.said[0] > w.said[-1] and not w.rose and w.off_by <= 1.0) and ok
	ok = _check("  and by the hover read 0 or give way: \"%s\"" % w.hover_line, w.hover_line != "" and _seconds(w.hover_line) <= 0) and ok
	ok = await _landing(ride, d, far.name) and ok
	ok = _check("the riding HUD up once it lands, the trick keys and the legend with it, and the heli's line gone",
			riding.visible and ride.hud.trick_keys.is_visible_in_tree() and ride.hud.legend.is_visible_in_tree() and _line(ride) == "") and ok
	for i in int(Heli.Machine.LEAVE_S * Engine.physics_ticks_per_second) + 30:
		await physics_frame
	ok = _check("the heli and its camera gone %.0f s after, the chase camera on" % Heli.Machine.LEAVE_S, not is_instance_valid(f.machine) and not is_instance_valid(f.cam) and ride.chase.current) and ok
	# Space skips it.
	ride.free_ride_mode.fly_heli({"x": FAR_OFF.x, "z": FAR_OFF.z, "mark": {}})
	await _until_flying(ride)
	var was: Heli.Phase = ride.heli.phase
	_press(KEY_SPACE)
	await process_frame
	await process_frame
	ok = _check("Space skips the flight: %s to %s" % [Heli.phase_name(was), Heli.phase_name(ride.heli.phase)], was == Heli.Phase.PICKUP and ride.heli.phase == Heli.Phase.HOVER and not r.visible) and ok
	while ride.heli != null:
		await physics_frame
	return ok


## A pickup in a street among the towers, where a camera put in front of the first thing a ray from the machine met
## ended against a wall.
func _pickup_in_a_street(ride: Node) -> bool:
	print("A pickup among the towers")
	ride.free_ride_mode.start_free_ride(DOWNTOWN)
	await _until_riding(ride)
	ride.rider.driver = null
	var at: Vector3 = ride.rider.global_position
	ride.free_ride_mode.fly_heli({"x": FAR_OFF.x, "z": FAR_OFF.z, "mark": {}})
	await _until_flying(ride)
	var f = ride.heli
	var w := Watch.new()
	while ride.heli != null and f.phase == Heli.Phase.PICKUP:
		await physics_frame
		_watch(w, ride, f)
	var ok := _seen(w, "a street downtown (%.0f, %.0f), %.0f m under the roofs round it" % [at.x, at.z, _roofs_over(ride, at)], f)
	if ride.heli != null:
		ride.heli.skip()
	while ride.heli != null:
		await physics_frame
	return ok


## What a flight's shot showed, frame by frame (_watch()).
class Watch:
	var pickup := 0             # pickup frames
	var hidden := 0             # of them, with something between the camera and the machine
	var first_hidden := -1
	var px := Vector2.ZERO      # the machine's bounds on SCREEN at the pickup's last frame
	var cam_m := 0.0            # and the camera's distance from it then
	var said := []              # the line's seconds, each cruise frame
	var off_by := 0.0           # the most they were off the distance left over CRUISE_MS
	var rose := false
	var hover_line := ""        # the line in the hover


## One frame of a flight: in the pickup whether a ray from the camera meets anything before the machine's cabin, and
## how big the machine is on SCREEN; in the cruise the seconds the line gives against the distance left; the hover's line.
func _watch(w: Watch, ride: Node, f) -> void:
	match f.phase:
		Heli.Phase.PICKUP:
			w.pickup += 1
			var c: Vector3 = f.cam.global_position
			var m: Vector3 = f.machine.global_position + Vector3.UP * 0.85
			var ray := PhysicsRayQueryParameters3D.create(c, m, Heli.LAND)
			if not ride.rider.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				w.hidden += 1
				if w.first_hidden < 0:
					w.first_hidden = w.pickup
			w.px = _on_screen(f.cam, f.machine)
			w.cam_m = c.distance_to(m)
		Heli.Phase.CRUISE:
			var s := _seconds(_line(ride))
			var q: Vector3 = f.machine.global_position
			var left := Vector2(q.x - f.drop.pos.x, q.z - f.drop.pos.z).length()
			w.off_by = maxf(w.off_by, absf(s - left / Heli.CRUISE_MS))
			w.rose = w.rose or (not w.said.is_empty() and s > w.said[-1])
			w.said.append(s)
		Heli.Phase.HOVER:
			if w.hover_line == "":
				w.hover_line = _line(ride)


func _seen(w: Watch, where: String, f) -> bool:
	var s: Dictionary = f.shot
	print("  %s: in from %.0f deg round and %.0f deg down%s, watched from %s, %d of %d frames seen, %d spots tried in %.1f ms" % [
			where, s.turn_deg, s.down_deg, "" if s.clear else " (not clear)", s.cam, s.seen, s.looks, s.tried, s.ms])
	return _check("  the machine in sight of the pickup's camera %d of %d frames (first hidden: %d), %.0f x %.0f px at its end from %.0f m" % [
			w.pickup - w.hidden, w.pickup, w.first_hidden, w.px.x, w.px.y, w.cam_m],
			w.pickup > 0 and w.hidden == 0 and maxf(w.px.x, w.px.y) >= MACHINE_PX)


## The machine's bounds on SCREEN, px, from unproject_position(), or zero with any of it behind the camera.
func _on_screen(cam: Camera3D, machine: Node3D) -> Vector2:
	var box := AABB()
	var first := true
	for m: MeshInstance3D in machine.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = m.global_transform * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var lo := Vector2(INF, INF)
	var hi := -lo
	for i in 8:
		var p := box.get_endpoint(i)
		if cam.is_position_behind(p):
			return Vector2.ZERO
		var s := cam.unproject_position(p)
		lo = lo.min(s)
		hi = hi.max(s)
	return (hi - lo) * SCREEN / cam.get_viewport().get_visible_rect().size


## The heli's line as the HUD shows it: the visible label that starts "Heli:", or "".
func _line(ride: Node) -> String:
	for l: Label in ride.hud.find_children("*", "Label", true, false):
		if l.is_visible_in_tree() and l.text.begins_with("Heli:"):
			return l.text
	return ""


## The seconds a line gives, or -1 if it gives none.
func _seconds(line: String) -> int:
	var m := RegEx.create_from_string("(\\d+) s at ").search(line)
	return int(m.get_string(1)) if m else -1


func _ends(a: Array) -> String:
	return "none" if a.is_empty() else "%d to %d s over %d frames" % [a[0], a[-1], a.size()]


## How far the highest roof within 30 m stands over p, m.
func _roofs_over(ride: Node, p: Vector3) -> float:
	var sky = Heli.Finder.new(ride)
	var top := p.y
	for i in 8:
		var q := p + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 8.0) * 30.0
		top = maxf(top, sky.top(q.x, q.z).y)
	return top - p.y


## A flight's phase is written only in Flight._enter_phase(), and nothing in scripts/ or tools/ compares one as a
## string: a line that names phase with one of the names a string phase had, or a match arm of one alone.
func _phases_in_one_place() -> bool:
	print("The flight's phases")
	var writes := []
	var in_func := ""
	var head := RegEx.create_from_string("^\\s*func (\\w+)")
	var write := RegEx.create_from_string("\\bphase\\s*=[^=]")
	for line in FileAccess.get_file_as_string("res://scripts/heli.gd").split("\n"):
		var m := head.search(line)
		if m:
			in_func = m.get_string(1)
		if write.search(line):
			writes.append(in_func)
	var ok := _check("phase written in %s of heli.gd" % str(writes), writes == ["_enter_phase"])
	var named := RegEx.create_from_string("\"(search|pickup|cruise|hover)\"")
	var arm := RegEx.create_from_string("^\\s*\"(search|pickup|cruise|hover)\":\\s*$")
	var found := []
	for dir in ["res://scripts", "res://tools"]:
		for file in DirAccess.get_files_at(dir):
			if not file.ends_with(".gd"):
				continue
			var n := 0
			for line in FileAccess.get_file_as_string(dir.path_join(file)).split("\n"):
				n += 1
				if ("phase" in line and named.search(line)) or arm.search(line):
					found.append("%s:%d" % [file, n])
	return _check("no phase compared as a string in scripts/ or tools/ %s" % str(found), found.is_empty()) and ok


## The run farthest from at.
func _farthest(runs: Array, at: Vector3) -> Dictionary:
	var best: Dictionary = runs[0]
	for m in runs:
		if Vector2(m.pos.x, m.pos.z).distance_to(Vector2(at.x, at.z)) > Vector2(best.pos.x, best.pos.z).distance_to(Vector2(at.x, at.z)):
			best = m
	return best


## The fall from the door is a real air, once what's already down is marked (rider.gd's _gate_tricks()). On the real keys: a flip held
## through the door lands clean with no trick and no points, and a spin pressed after it opens counts.
func _off_the_door(ride: Node) -> bool:
	print("A trick off the door")
	ride.free_ride_mode.start_free_ride(FAR_OFF)
	await _until_riding(ride)
	var r: CharacterBody3D = ride.rider
	Input.action_press("ride_flip_front")
	ride.free_ride_mode.fly_heli({"x": FAR_OFF.x, "z": FAR_OFF.z, "mark": {}})
	var d: Dictionary = await _flown(ride)
	var ok := await _landing(ride, d, "a flip held through the door")
	Input.action_release("ride_flip_front")
	ok = _check("  on the keys %s: %s, %d points, %.0f° of flip" % [r.driver == ride.keys, _last.get("tricks", []), Scoring.landing_points(_last), _last.get("flip_deg", 0.0)],
			r.driver == ride.keys and _last.get("tricks", ["none"]).is_empty() and Scoring.landing_points(_last) == 0 and _last.get("flip_deg", 1.0) == 0.0) and ok
	ride.free_ride_mode.start_free_ride(FAR_OFF)
	await _until_riding(ride)
	ride.free_ride_mode.fly_heli({"x": FAR_OFF.x, "z": FAR_OFF.z, "mark": {}})
	d = await _flown(ride)
	while r.clock == 0.0:  # the door's first tick marks what's already down, and nothing is
		await physics_frame
	Input.action_press("ride_spin_right")
	for i in 12:
		await physics_frame
	var turned: float = rad_to_deg(r._air_yaw)
	var air: bool = not r.on_snow
	Input.action_release("ride_spin_right")
	return _check("a spin pressed after the door opens: %.0f° round in 0.2 s, still in the air %s" % [turned, air], not d.is_empty() and air and absf(turned) > 90.0) and ok


func _elevates(ride: Node) -> bool:
	print("It elevates")
	ride.free_ride_mode.start_free_ride(FAR_OFF)
	await _until_riding(ride)
	ride.rider.driver = null
	var d: Dictionary = await _drop(ride, DOWNTOWN.x, DOWNTOWN.z, {})
	var ground: float = ride.terrain.data.get_height(d.pos)
	var ok := _check("a pick among the towers lands on a %s %.0f m over the street, %.0f m from the pick" % [d.what, d.pos.y - ground, d.m],
			d.what == "roof" and d.pos.y - ground > 20.0 and d.m <= Heli.NEARBY_M)
	ok = await _landing(ride, d, "the towers") and ok
	# The checks every landing goes through, shown to fail: inside the tower it landed on, half through its roof,
	# in the air over it. Over the street it fell back to and under its terrain come after Elliott Bay.
	ok = _check("in the tower, on its street: \"%s\"" % _wrong_at(ride, Vector3(d.pos.x, ground + 2.0, d.pos.z)), _wrong_at(ride, Vector3(d.pos.x, ground + 2.0, d.pos.z)) != "") and ok
	ok = _check("half through its roof: \"%s\"" % _wrong_at(ride, d.pos + Vector3.DOWN * 1.0), _wrong_at(ride, d.pos + Vector3.DOWN * 1.0) != "") and ok
	ok = _check("3 m over its roof: \"%s\"" % _wrong_at(ride, d.pos + Vector3.UP * 3.0), _wrong_at(ride, d.pos + Vector3.UP * 3.0) != "") and ok
	# Nothing safe in the disc stands higher: every place over the one it found is read again, trees and all.
	var sky = Heli.Finder.new(ride)
	var spot := Node3D.new()
	current_scene.add_child(spot)
	for at in CROSS_CHECKS:
		var f: Dictionary = await sky.find(at.x, at.y, {}, spot)
		var over := 0
		var safe_over := 0
		for c in sky.around(at.x, at.y):
			if c.top.y > f.pos.y + 0.01:
				over += 1
				if not sky.safe(c.x, c.z).is_empty():
					safe_over += 1
		ok = _check("(%.0f, %.0f): a %s at %.0f m; of the %d places read higher, %d are safe" % [at.x, at.y, f.what, f.pos.y, over, safe_over], safe_over == 0) and ok
	spot.queue_free()
	ride.rider.driver = null
	ride.trees.target = ride.rider
	ride.trees.fill_now()
	d = await _drop(ride, ELLIOTT_BAY.x, ELLIOTT_BAY.z, {})
	ok = _check("a pick on Elliott Bay goes to a %s %.0f m off, the nearest street or piste" % [d.what, d.m], d.what == "street" and d.m > Heli.NEARBY_M) and ok
	ok = await _landing(ride, d, "Elliott Bay") and ok
	var street: Vector3 = ride.rider.global_position
	var under := Vector3(street.x, ride.terrain.data.get_height(street) - 3.0, street.z)
	ok = _check("under the terrain: \"%s\"" % _wrong_at(ride, under), _wrong_at(ride, under) != "") and ok
	var lake := PhysicsRayQueryParameters3D.create(LAKE_UNION + Vector3.UP * 900.0, LAKE_UNION + Vector3.DOWN * 100.0, Heli.WATER)
	var lake_at: Vector3 = ride.rider.get_world_3d().direct_space_state.intersect_ray(lake).position
	ok = _check("on Lake Union: \"%s\"" % _wrong_at(ride, lake_at), _wrong_at(ride, lake_at) == "on water") and ok
	return ok


func _run_starts(ride: Node) -> bool:
	print("Each city run start")
	var marks: Array = ride.free_ride_mode.free_places().marks.filter(func(m): return m.kind == "run")
	var ok := _check("%d run starts, the %d runs" % [marks.size(), ride.courses.size()], marks.size() == ride.courses.size())
	var o = ride.free_ride_mode.map_overlay()
	var worst := 0.0
	for m in marks:
		ride.free_ride_mode.phone_heli()
		await process_frame
		var picked: Dictionary = o.mark_at(o.to_px(m.pos))
		o.pick_at(o.to_px(m.pos))
		var d: Dictionary = await _flown(ride)
		worst = maxf(worst, d.m)
		var sort := "roof" if m.pos.y > ride.terrain.data.get_height(m.pos) + Heli.ROOF_M else "ground"
		ok = _check("%s: the map's pick takes it, and the drop is %.1f m from it, on the %s, as it is" % [m.name, d.m, d.kind],
				picked.pos.distance_to(m.pos) < 1.0 and d.what == "run" and d.m <= Heli.NEARBY_M and d.kind == sort) and ok
		ok = await _landing(ride, d, m.name) and ok
	print("  at most %.1f m from a run's start" % worst)
	return ok


func _stops_and_gates(ride: Node) -> bool:
	print("Each bus stop and gate")
	var ok := true
	for m in ride.free_ride_mode.free_places().marks:
		if m.kind == "run":
			continue
		var d: Dictionary = await _drop(ride, m.pos.x, m.pos.z, m)
		ok = _check("%s: a drop %.1f m from it" % [m.name, d.m], d.what == m.kind and d.m <= Heli.NEARBY_M) and ok
		ok = await _landing(ride, d, m.name) and ok
		ok = _check("  and it starts nothing, as a free-ride started on it doesn't", ride.free_ride_mode.session != null) and ok
		if m.kind == "stop":
			await process_frame
			await process_frame
			print("    the bus offered there: %s" % get_root().get_node("Maps").nearby.get("title", "not within 15 m"))
	return ok


## The highest lift's top, as r50_export.py's summit view has it, on each plank.
func _top_lift(ride: Node, key: String) -> bool:
	print("%s's top lift" % key)
	ride.free_ride_mode.start_free_ride()
	await _until_riding(ride)
	ride.rider.driver = null
	var lifts: Array = ride.free_ride_mode.free_places().marks.filter(func(m): return m.kind == "lift")
	var m = JSON.parse_string(FileAccess.get_file_as_string("res://resorts/%s/manifest.json" % key))
	var about: String = m.views[1].about
	var top: Dictionary = lifts[0]
	var name: String = top.name.trim_prefix("Top of ")
	var ok := _check("%d lifts' tops on its map, the highest %s (%s)" % [lifts.size(), top.name, about],
			lifts.size() == m.lifts.size() and top.major and about.ends_with("the top of %s" % name) and lifts.filter(func(l): return l.major).size() == 1)
	var line: Array = top.line
	var mid: Vector2 = line[0].lerp(line[1], 0.5)
	ok = _check("halfway up the lift's line counts as under its ropes", Heli.Finder.new(ride).under_rope(mid.x, mid.y)) and ok
	var o = ride.free_ride_mode.map_overlay()
	for kind in ["ski", "snowboard", "snowskate"]:
		ride._use_profile(kind)
		ride.free_ride_mode.phone_heli()
		await process_frame
		o.pick_at(o.to_px(top.pos))
		var d: Dictionary = await _flown(ride)
		ok = _check("on the %s: a drop %.1f m from the terminal, %.0f m up" % [kind, d.m, d.pos.y], d.what == "lift" and d.m <= Heli.NEARBY_M) and ok
		ok = await _landing(ride, d, top.name) and ok
	ride._use_profile("ski")
	return ok


func _random_points(ride: Node, key: String) -> bool:
	print("%d random points on %s" % [RANDOM_POINTS, key])
	if ride.free_ride_mode.session == null or ride.state != ride.State.RIDE:
		ride.free_ride_mode.start_free_ride()
		await _until_riding(ride)
	var o = ride.free_ride_mode.map_overlay()
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + key.hash()
	var ok := true
	var kinds := {}
	var high := 0.0
	var slope := 0.0
	var efh := 0.0
	var fell := 0.0
	var tilt := 0.0
	var tried := 0
	var search_ms := 0.0
	var moved := 0
	var moved_m := 0.0
	var far := 0.0
	for i in RANDOM_POINTS:
		var x := rng.randf_range(o.bounds.position.x, o.bounds.end.x)
		var z := rng.randf_range(o.bounds.position.y, o.bounds.end.y)
		var d: Dictionary = await _drop(ride, x, z, {})
		if d.is_empty():
			ok = _check("(%.0f, %.0f): no drop found" % [x, z], false) and ok
			continue
		kinds[d.what] = kinds.get(d.what, 0) + 1
		var ground: float = ride.terrain.data.get_height(d.pos)
		high = maxf(high, d.pos.y - ground)
		slope = maxf(slope, d.slope_deg)
		tried = maxi(tried, d.tried)
		search_ms = maxf(search_ms, d.search_ms)
		moved += 1 if d.moved_m > 0.0 else 0
		moved_m = maxf(moved_m, d.moved_m)
		far = maxf(far, d.m)
		ok = await _landing(ride, d, "(%.0f, %.0f)" % [x, z], true) and ok
		efh = maxf(efh, _last.efh)
		fell = maxf(fell, _last_fell)
		tilt = maxf(tilt, _last.tilt_deg)
	print("  %s; up to %.0f m over the ground, a slope of %.1f deg, landed %.1f deg off the snow, fell %.2f m, EFH %.2f m; %.0f m from the pick; %d places tried and %.0f ms at worst; moved by the hover's second look %d times, by at most %.1f m" % [str(kinds), high, slope, tilt, fell, efh, far, tried, search_ms, moved, moved_m])
	return ok


var _last := {}             # the landing _landing() last saw
var _last_fell := 0.0       # and how far it fell


## Drops at (x, z) with the flight skipped: the drop, or {} if there was none.
func _drop(ride: Node, x: float, z: float, mark: Dictionary) -> Dictionary:
	ride.rider.driver = null
	ride.free_ride_mode.fly_heli({"x": x, "z": z, "mark": mark})
	return await _flown(ride)


## A flight begun: skips it and waits for the door. The drop's record, or {}.
func _flown(ride: Node) -> Dictionary:
	var before: int = ride.free_ride_mode.heli_drops.size()
	await _until_flying(ride)
	if ride.heli == null:
		return {}
	ride.heli.skip()
	while ride.heli != null:
		await physics_frame
	return ride.free_ride_mode.heli_drops[-1] if ride.free_ride_mode.heli_drops.size() > before else {}


## Watches the fall the door has just begun. A landing on a collider that isn't water, the first thing a ray from
## the sky meets, the body in nothing, over the terrain, within the cap, clean, and still so a moment later.
func _landing(ride: Node, d: Dictionary, what: String, quiet := false) -> bool:
	var r: CharacterBody3D = ride.rider
	var from: Vector3 = r.global_position
	var seen := []
	var cb := func(l): seen.append(l)
	r.landed.connect(cb)
	var crashes: int = r.crashes.size()
	var resets: int = ride.free_ride_mode.session.resets.size()
	for i in 3 * Engine.physics_ticks_per_second:
		await physics_frame
		if not seen.is_empty():
			break
	r.landed.disconnect(cb)
	if seen.is_empty():
		return _check("%s: it never landed (at (%.1f, %.1f, %.1f), let go at %.1f)" % [what, r.global_position.x, r.global_position.y, r.global_position.z, from.y], false)
	var l: Dictionary = seen[0]
	_last = l
	var p: Vector3 = r.global_position
	var fell := from.y - p.y
	_last_fell = fell
	var wrong := _wrong_at(ride, p)
	var line := "%s: on %s at %.1f m, fell %.2f m (let go %.2f m over what it found), EFH %.2f m, %s, %.1f deg off the snow, %s" % [
			what, d.what, p.y, fell, from.y - d.pos.y, l.efh, l.result, l.tilt_deg, wrong if wrong != "" else "on %s" % _surface(r)]
	var ok: bool = wrong == "" and fell <= Heli.DROP_CAP_M and from.y - d.pos.y <= Heli.DROP_CAP_M and l.efh <= Heli.DROP_CAP_M and l.result == "clean" and r.is_on_floor()
	for i in int(STILL_S * Engine.physics_ticks_per_second):
		await physics_frame
	var q2: Vector3 = r.global_position
	var h2: float = ride.terrain.data.get_height(q2)
	var after: bool = r.crashes.size() == crashes and ride.free_ride_mode.session.resets.size() == resets and not r.fallen and not r.sunk and not is_nan(h2) and q2.y >= h2 - UNDER_M
	if not after:
		line += "; %.1f s later %d crashes, %d resets, fallen %s, sunk %s, %.2f m over the terrain" % [STILL_S, r.crashes.size() - crashes, ride.free_ride_mode.session.resets.size() - resets, r.fallen, r.sunk, q2.y - h2]
	if quiet and ok and after:
		return true
	return _check(line, ok and after)


## What's wrong with a rider standing at p, or "": a ray from the sky must first meet solid ground under its soles,
## or it is in or under something; the body must touch nothing, a little off that; the terrain must be below it;
## and no lift's ropes, which no ray meets, over it.
func _wrong_at(ride: Node, p: Vector3) -> String:
	var space: PhysicsDirectSpaceState3D = ride.rider.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * Heli.SKY_M, p + Vector3.DOWN * 5.0, Heli.LAND | Heli.WATER)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return "nothing under it"
	if hit.collider is CollisionObject3D and (hit.collider.collision_layer & Heli.WATER) != 0:
		return "on water"
	if absf(hit.position.y - p.y) > ON_IT_M:
		return "%.2f m from what the sky first meets, %s" % [absf(hit.position.y - p.y), Rider.collider_name(hit.collider)]
	var h: float = ride.terrain.data.get_height(p)
	if is_nan(h):
		return "off the map"
	if p.y < h - UNDER_M:
		return "%.2f m under the terrain" % (h - p.y)
	var body := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = Rider.RADIUS
	capsule.height = 1.7
	body.shape = capsule
	body.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * (0.85 + 0.2))
	body.collision_mask = Heli.LAND
	if not space.intersect_shape(body, 1).is_empty():
		return "its body in something"
	if Heli.Finder.new(ride).under_rope(p.x, p.z):
		return "under a lift's ropes"
	return ""


func _surface(r: CharacterBody3D) -> String:
	var hit := r.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(r.global_position + Vector3.UP * 0.5, r.global_position + Vector3.DOWN * 1.5, Heli.LAND))
	return Rider.collider_name(hit.collider) if not hit.is_empty() else "nothing"


func _until_riding(ride: Node) -> void:
	while ride.state != ride.State.RIDE:
		await physics_frame
	await physics_frame


## Until the shot has begun, or there's no flight after all.
func _until_flying(ride: Node) -> void:
	while ride.heli != null and not ride.heli.flying():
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
