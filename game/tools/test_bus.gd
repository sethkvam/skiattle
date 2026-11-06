# Headless check of the buses between Seattle and the ski areas (scripts/maps.gd, the Maps autoload):
# the stops stand in Seattle at their addresses and the run menu lists every bus; at a stop, B boards;
# the ski area loads with its runs and a bus back; a run there can be ridden; the bus back returns to
# Seattle. Needs res://seattle.tscn and the resort scenes (tools/build_resort_scene.gd).
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_bus.gd [-- crystal]
extends SceneTree

const Scratch = preload("res://tools/scratch.gd")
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
	var buttons: Array = ride._menu_list.find_children("Bus_*", "Button", false, false)
	ok = _check("the menu lists %d buses" % buttons.size(), buttons.size() == maps.routes.size()) and ok
	# L4: each bus's map's events in a fold of their own beside it; opening one shows them and boards nothing.
	var folds_beside := buttons.filter(func(b: Button) -> bool:
		var f: Node = ride._menu_list.get_node_or_null("Fold_bus_%s" % String(b.name).trim_prefix("Bus_"))
		return f != null and f.get_index() == b.get_index() + 1 and not f.get_node("Items").visible)
	for b in buttons:
		var f: Node = ride._menu_list.get_node_or_null("Fold_bus_%s" % String(b.name).trim_prefix("Bus_"))
		if f:
			f.get_node("Toggle").button_pressed = true
	for i in 3:
		await process_frame
	var opened: Array = ride._menu_list.find_children("Fold_bus_*", "", false, false).filter(func(f: Node) -> bool: return f.get_node("Items").visible)
	var with_events: int = ride._bus_venues().size()  # a bus to a map with no events has no fold
	ok = _check("a closed fold of its map's events beside each bus with events (%d of %d); opened, %d show them and no bus boards"
			% [folds_beside.size(), with_events, opened.size()],
			with_events > 0 and folds_beside.size() == with_events and opened.size() == with_events and maps.current == "seattle" and maps._loading == "") and ok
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
	var b := InputEventKey.new()
	b.physical_keycode = KEY_B
	b.pressed = true
	Input.parse_input_event(b)
	var t_bus := Time.get_ticks_msec()
	var sound: Node = get_root().get_node("Sound")
	for i in 10:
		await physics_frame
	ok = _check("the door and the engine on the loading screen", sound.loops.engine.player.playing
			and sound.heard.filter(func(h: Dictionary) -> bool: return h.name == "door").size() == 1) and ok
	var arrived := await _wait_for(maps, key)
	ok = _check("B took the bus to %s (%.1fs)" % [route.title, (Time.get_ticks_msec() - t_bus) / 1000.0], arrived) and ok
	if arrived:
		for i in 30:
			await physics_frame
		ok = _check("the door again on arrival, and the engine off", not sound.loops.engine.player.playing
				and sound.heard.filter(func(h: Dictionary) -> bool: return h.name == "door").size() == 2) and ok
		ride = current_scene.get_node("Ride")
		ok = _check("%s: %d runs in the menu" % [route.title, ride.courses.size()], ride.courses.size() > 10) and ok
		var back: Array = ride._menu_list.find_children("Bus_seattle", "Button", false, false)
		ok = _check("%s: one bus back to Seattle" % route.title, back.size() == 1) and ok
		ride._start(ride.courses[0])
		for i in 200:
			await physics_frame
		var p := InputEventKey.new()
		p.physical_keycode = KEY_P
		p.pressed = true
		Input.parse_input_event(p)
		for i in 10 * 60:
			await physics_frame
		ok = _check("%s: the autopilot rode %.0f m of %s in 10 s" % [route.title, ride.s, ride.course.name], ride.s > 40.0) and ok
		ride._show_menu()
		await process_frame
		t_bus = Time.get_ticks_msec()
		back = ride._menu_list.find_children("Bus_seattle", "Button", false, false)  # the menu was rebuilt
		var beside: Node = ride._menu_list.get_node_or_null("Fold_bus_seattle")
		ok = _check("%s: the other maps' events in a fold beside it" % route.title, beside != null and beside.get_index() == back[0].get_index() + 1) and ok
		back[0].pressed.emit()
		var home := await _wait_for(maps, "seattle")
		ok = _check("the bus back reached Seattle (%.1fs)" % ((Time.get_ticks_msec() - t_bus) / 1000.0), home) and ok
	print("buses: %s, %.1fs" % ["PASS" if ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if ok else 1)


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
