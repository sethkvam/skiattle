# Headless check of the buses between Seattle and the ski areas (scripts/maps.gd, the Maps autoload):
# the stops stand in Seattle at their addresses and the run menu lists every bus; B boards only from the menu and
# a free-ride, holds the ride while the bus loads, and a bus that breaks down can be let go (the owner's call, I2);
# at a stop, B boards, and Esc on the bus screen neither pauses nor stops the load; where two routes share a stop,
# B opens a chooser in which B moves, Esc backs out and Enter boards the one picked;
# the ski area loads with its runs and a bus back; a run there can be ridden; the bus back returns to
# Seattle. Needs res://seattle.tscn and the resort scenes (tools/build_resort_scene.gd).
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_bus.gd [-- crystal]
extends SceneTree

const Scratch = preload("res://tools/scratch.gd")
const FreeRide = preload("res://scripts/free_ride.gd")
const LOAD_S := 180.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var maps: Node = get_root().get_node_or_null("Maps")
	var ok := _check("Maps autoload present", maps != null)
	if not ok:
		quit(1)
		return
	Scratch.saves()
	var args := OS.get_cmdline_user_args()
	var key := args[0] if args.size() > 0 else "crystal"
	change_scene_to_file(maps.seattle_scene)
	for i in 30:
		await process_frame
	ok = _check("Seattle loaded (%.1fs)" % ((Time.get_ticks_msec() - t0) / 1000.0), maps.current == "seattle") and ok
	var ride: Node = current_scene.get_node("Ride")
	var stops := current_scene.find_children("BusStop_*", "", false, false)
	ok = _check("%d bus stops stand in Seattle" % stops.size(), stops.size() >= 2) and ok
	var buttons: Array = ride.picker.menu_list.find_children("Bus_*", "Button", false, false)
	ok = _check("the menu lists %d buses" % buttons.size(), buttons.size() == maps.routes.size()) and ok
	# L4: each bus's map's events in a fold of their own beside it; opening one shows them and boards nothing.
	var folds_beside := buttons.filter(func(b: Button) -> bool:
		var f: Node = ride.picker.menu_list.get_node_or_null("Fold_bus_%s" % String(b.name).trim_prefix("Bus_"))
		return f != null and f.get_index() == b.get_index() + 1 and not f.get_node("Items").visible)
	for b in buttons:
		var f: Node = ride.picker.menu_list.get_node_or_null("Fold_bus_%s" % String(b.name).trim_prefix("Bus_"))
		if f:
			f.get_node("Toggle").button_pressed = true
	for i in 3:
		await process_frame
	var opened: Array = ride.picker.menu_list.find_children("Fold_bus_*", "", false, false).filter(func(f: Node) -> bool: return f.get_node("Items").visible)
	var with_events: int = ride.picker.bus_venues().size()  # a bus to a map with no events has no fold
	ok = _check("a closed fold of its map's events beside each bus with events (%d of %d); opened, %d show them and no bus boards"
			% [folds_beside.size(), with_events, opened.size()],
			with_events > 0 and folds_beside.size() == with_events and opened.size() == with_events and maps.current == "seattle" and maps._loading == "") and ok
	ok = await _where_it_boards(ride, maps) and ok
	ok = await _shared_stop(maps) and ok
	var route: Dictionary = {}
	for r in maps.routes:
		if r.key == key:
			route = r
	var stop := Vector3(route.seattle_xz[0], 0.0, route.seattle_xz[1])
	var terrain = current_scene.get_node("Terrain3D")
	stop.y = terrain.data.get_height(stop)
	ok = _check("%s stop at %s on the ground (y %.1f)" % [route.title, route.seattle_stop, stop.y],
			not is_nan(stop.y) and stop.y > 0.0) and ok
	var cam := get_root().get_viewport().get_camera_3d()
	cam.global_position = stop + Vector3(3.0, 2.0, 0.0)
	await process_frame
	await process_frame
	ok = _check("at the stop the bus to %s can be boarded" % route.title, maps.nearby.get("key", "") == key) and ok
	var sound: Node = get_root().get_node("Sound")
	var doors := func() -> int:  # this trip's: the buses that broke down above opened theirs too
		return sound.heard.filter(func(h: Dictionary) -> bool: return h.name == "door").size()
	var doors_before: int = doors.call()
	var b := InputEventKey.new()
	b.physical_keycode = KEY_B
	b.pressed = true
	Input.parse_input_event(b)
	var t_bus := Time.get_ticks_msec()
	for i in 10:
		await physics_frame
	ok = _check("the door and the engine on the loading screen", sound.loops.engine.player.playing
			and doors.call() - doors_before == 1) and ok
	await _tap(KEY_ESCAPE)
	ok = _check("Esc while it loads: no pause, the bus still loading", not paused and maps._screen.visible and maps._loading != "") and ok
	var arrived := await _wait_for(maps, key)
	ok = _check("B took the bus to %s (%.1fs)" % [route.title, (Time.get_ticks_msec() - t_bus) / 1000.0], arrived) and ok
	if arrived:
		for i in 30:
			await physics_frame
		ok = _check("the door again on arrival, and the engine off", not sound.loops.engine.player.playing
				and doors.call() - doors_before == 2) and ok
		ride = current_scene.get_node("Ride")
		ok = _check("%s: %d runs in the menu" % [route.title, ride.courses.size()], ride.courses.size() > 10) and ok
		var back: Array = ride.picker.menu_list.find_children("Bus_seattle", "Button", false, false)
		ok = _check("%s: one bus back to Seattle" % route.title, back.size() == 1) and ok
		ride.start_run(ride.courses[0])
		for i in 200:
			await physics_frame
		var p := InputEventKey.new()
		p.physical_keycode = KEY_P
		p.pressed = true
		Input.parse_input_event(p)
		for i in 10 * 60:
			await physics_frame
		ok = _check("%s: the autopilot rode %.0f m of %s in 10 s" % [route.title, ride.s, ride.course.name], ride.s > 40.0) and ok
		ride.show_menu()
		await process_frame
		t_bus = Time.get_ticks_msec()
		back = ride.picker.menu_list.find_children("Bus_seattle", "Button", false, false)  # the menu was rebuilt
		var beside: Node = ride.picker.menu_list.get_node_or_null("Fold_bus_seattle")
		ok = _check("%s: the other maps' events in a fold beside it" % route.title, beside != null and beside.get_index() == back[0].get_index() + 1) and ok
		back[0].pressed.emit()
		var home := await _wait_for(maps, "seattle")
		ok = _check("the bus back reached Seattle (%.1fs)" % ((Time.get_ticks_msec() - t_bus) / 1000.0), home) and ok
	print("buses: %s, %.1fs" % ["PASS" if ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if ok else 1)


## Where B boards (the owner's call, I2). A stop is put under the rider for each try, to a map that won't load. B does
## nothing in the count, a timed run, at its finish, in an event, in one ridden into from a free-ride's gate, or on a
## biathlon's mat. In a free-ride it boards and holds the ride, and the bus that breaks down is let go with Esc: no pause,
## and the ride where it was, running on. On foot it boards too, and Enter lets it go.
func _where_it_boards(ride: Node, maps: Node) -> bool:
	print("where the bus boards")
	var broken: Dictionary = maps.routes[0].duplicate()
	broken.key = "nowhere"
	broken.title = "Nowhere"
	broken.scene = "res://no_such_map.tscn"
	var r: CharacterBody3D = ride.rider
	var boards := func() -> bool:  # B at a stop where the rider (or the walker) is: whether it was offered or boarded
		var stop := [ride.free_ride_mode.free_body().global_position, broken]
		maps.stops().append(stop)
		await process_frame
		await process_frame
		var offered: bool = maps.nearby.get("key", "") == "nowhere"
		_key(KEY_B)
		await process_frame
		await process_frame
		maps.stops().erase(stop)
		return offered or maps._screen.visible
	var ok := true
	ride.start_run(ride.courses[0])
	await physics_frame
	ok = _check("in the count B boards nothing", not await boards.call()) and ok
	ride.count = 0.0
	while ride.state != ride.State.RIDE:
		await physics_frame
	ok = _check("in a timed run B boards nothing", not await boards.call()) and ok
	ride.finish()
	ok = _check("at its finish B boards nothing", ride.state == ride.State.DONE and not await boards.call()) and ok
	var events: Array = ride.events_data.events.filter(func(e): return ride.course_named(e.get("course", "")) != null)
	ride.start_event(events.filter(func(e): return e.format == "cross")[0])
	while ride.state != ride.State.RIDE:
		await physics_frame
	ok = _check("in an event B boards nothing", not await boards.call()) and ok
	ride.start_event(events.filter(func(e): return e.format == "biathlon")[0])
	while ride.state != ride.State.RIDE:
		await physics_frame
	ride.biathlon_ride.start_bout()
	ok = _check("on a biathlon's mat B boards nothing", ride.state == ride.State.SHOOT and not await boards.call()) and ok
	var g: Dictionary = ride.free_ride_mode.free_places().gates[0]
	ride.free_ride_mode.start_free_ride(g.pos + g.dir * (FreeRide.REARM_M + 10.0), g.dir)
	while ride.state != ride.State.RIDE:
		await physics_frame
	r.place(g.pos + Vector3.UP * 0.2, g.dir)
	await physics_frame
	await physics_frame
	var gated: bool = ride.free_ride_mode.session == null and ride.hub_return
	while ride.state != ride.State.RIDE:
		await physics_frame
	ok = _check("in an event ridden into at its gate (%s) B boards nothing" % g.name, gated and not await boards.call()) and ok
	ride.free_ride_mode.start_free_ride()
	while ride.state != ride.State.RIDE:
		await physics_frame
	for i in 30:
		await physics_frame
	var moving: bool = r.is_physics_processing()
	ok = _check("in a free-ride B boards", moving and await boards.call()) and ok
	var at: Vector3 = r.global_position
	var clock: float = ride.clock
	for i in 10 * 60:  # until the load has failed: how many frames that takes varies
		await physics_frame
		if i >= 9 and maps._loading == "":
			break
	ok = _check("  the ride held while the bus loads: the rider still, the clock stopped", not r.is_physics_processing()
			and r.global_position == at and ride.clock == clock) and ok
	ok = _check("  the bus broke down: it says so ('%s')" % maps._detail.text.get_slice("\n", 0), maps._screen.visible
			and maps._loading == "" and maps._detail.text.contains("broke down")) and ok
	await _tap(KEY_ESCAPE)
	ok = _check("  Esc lets it go: no pause, the screen down, the free-ride going on from where it was (%.2f m, %.2f s on)" % [
			r.global_position.distance_to(at), ride.clock - clock], not paused and not maps._screen.visible
			and ride.state == ride.State.RIDE and ride.free_ride_mode.session != null and r.is_physics_processing()
			and r.global_position.distance_to(at) < 0.5 and ride.clock - clock < 0.1) and ok
	ride.free_ride_mode._step_out()
	for i in 10:
		await physics_frame
	ok = _check("on foot B boards, and holds the walker", ride.on_foot and await boards.call() and not ride.walker.is_physics_processing()) and ok
	await _tap(KEY_ENTER)
	ok = _check("  Enter lets it go: on foot again", not maps._screen.visible and ride.on_foot and ride.walker.is_physics_processing()) and ok
	ride.show_menu()
	await process_frame
	return ok


## A stop two routes leave from, as Mt. Baker's and Stevens Pass's do: B offers both and opens a chooser, B moves
## its pick, Esc backs out with nothing boarded, and Enter boards the route picked. Both routes go to maps that
## don't load, so the bus breaks down and Esc lets it go.
func _shared_stop(maps: Node) -> bool:
	print("a stop two buses leave from")
	var routes := []
	for name in ["Nowhere", "Elsewhere"]:
		var r: Dictionary = maps.routes[0].duplicate()
		r.key = name.to_lower()
		r.title = name
		r.scene = "res://no_such_map.tscn"
		routes.append(r)
	var at: Vector3 = maps._who().global_position
	var planted := [[at, routes[0]], [at, routes[1]]]
	maps.stops().append_array(planted)
	await process_frame
	await process_frame
	var shown: Label = current_scene.get_node("Ride").hud.menu_bus_line  # the HUD's line beside the run menu (U6, U7)
	var ok := _check("both buses offered: '%s'" % shown.text, maps.nearby_all.size() == 2 and shown.is_visible_in_tree()
			and shown.text.contains("Nowhere") and shown.text.contains("Elsewhere"))
	await _tap(KEY_B)
	ok = _check("  B opens the chooser, nothing loading", maps._screen.visible and maps._choosing.size() == 2
			and maps._choice == 0 and maps._loading == "" and maps._detail.text.contains("Elsewhere")) and ok
	await _tap(KEY_B)
	ok = _check("  B picks the other", maps._choice == 1) and ok
	await _tap(KEY_ESCAPE)
	ok = _check("  Esc backs out: no pause, nothing boarded", not paused and not maps._screen.visible
			and maps._choosing.is_empty() and maps._boarding.is_empty() and maps._loading == "") and ok
	await process_frame
	await _tap(KEY_B)
	await _tap(KEY_B)
	await _tap(KEY_ENTER)
	ok = _check("  Enter boards the one picked ('%s')" % maps._title.text, maps._screen.visible
			and maps._title.text == "Bus to Elsewhere" and maps._choosing.is_empty()) and ok
	for i in 5:
		await process_frame
	await _tap(KEY_ESCAPE)
	for s in planted:
		maps.stops().erase(s)
	await process_frame
	return _check("  its bus broke down and Esc let it go", not maps._screen.visible and maps._loading == "") and ok


## A key pressed and let go, and the frames for it to arrive.
func _tap(k: Key) -> void:
	_key(k)
	await process_frame
	await process_frame


func _key(k: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = true
	Input.parse_input_event(e)
	var up := e.duplicate()
	up.pressed = false
	Input.parse_input_event(up)


func _wait_for(maps: Node, key: String) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < LOAD_S * 1000.0:
		await process_frame
		if maps.current == key and current_scene and current_scene.get_node_or_null("Ride") \
				and String(current_scene.get_meta("map_key", "seattle")) == key:
			return true
	return false


func _check(what: String, cond: bool) -> bool:
	print("  %s: %s" % [what, "ok" if cond else "FAIL"])
	return cond
