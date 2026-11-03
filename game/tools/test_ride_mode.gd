# Headless check of the game mode (scripts/ride.gd) in the built scene: the run menu lists the
# runs and the rider picker puts the rider on the snowboard, a run counts down and starts the
# clock, the rider rides it (autopilot), R returns to the last checkpoint, and Esc goes back to
# the menu.
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_ride_mode.gd
extends SceneTree


func _initialize() -> void:
	# A spot found on the ride goes in the career file at once (scripts/spot_book.gd): never the player's.
	load("res://scripts/events.gd").career_path = OS.get_temp_dir().path_join("skiattle_test_ride_mode_%d.json" % OS.get_process_id())
	_run.call_deferred()


func _run() -> void:
	var scene: Node3D = load("res://seattle.tscn").instantiate()
	get_root().add_child(scene)
	for i in 5:
		await physics_frame
	var ride: Node = scene.get_node("Ride")
	var ok := true
	var n_bus: int = ride._menu_list.find_children("Bus_*", "Button", false, false).size()  # then the buses (maps.gd)
	var n_menu: int = ride._menu_list.get_child_count() - n_bus
	ok = _check("menu lists every course (%d)" % n_menu, n_menu == ride.courses.size() and n_menu > 0) and ok
	ok = _check("hand-picked runs come first", ride.courses[0].kind == "hand-picked") and ok
	var picker: Node = ride._menu.find_child("RiderPicker", true, false)
	var riders: Array = picker.find_children("Rider_*", "Button", false, false) if picker else []
	ok = _check("menu offers the riders (%d)" % riders.size(), riders.size() == ride.profiles.size() and riders.size() >= 2) and ok
	ride.pick_rider("snowskate")
	ok = _check("snowskate picked: rider on it, its deck's keys shown", ride.rider.profile.kind == "snowskate"
			and picker.get_node("Rider_snowskate").button_pressed and ride._trick_keys_text().contains("kickflip")) and ok
	ride.pick_rider("snowboard")
	ok = _check("snowboard picked: rider on it, its button down", ride.rider.profile.kind == "snowboard"
			and picker.get_node("Rider_snowboard").button_pressed and not picker.get_node("Rider_ski").button_pressed) and ok
	ride._start(ride.courses[0])
	for i in 60:
		await physics_frame
	ok = _check("counting down, clock stopped", ride.state == ride.State.COUNT and ride.clock == 0.0) and ok
	for i in 150:
		await physics_frame
	ok = _check("riding after the count", ride.state == ride.State.RIDE) and ok
	var press := InputEventKey.new()
	press.physical_keycode = KEY_P
	press.pressed = true
	Input.parse_input_event(press)
	for i in 20 * 60:
		await physics_frame
	ok = _check("autopilot rode %.0f m in 20 s on the %s" % [ride.s, ride.rider.profile.name], ride.s > 100.0) and ok
	ok = _check("HUD shows the time and speed (%s, %s)" % [ride._top.text, ride._speed.text],
			ride._top.text.contains(":") and ride._speed.text.ends_with("km/h")) and ok
	var cp: float = ride.checkpoint
	ride._respawn(cp)
	await physics_frame
	ok = _check("R returns to the checkpoint at %.0f m (now %.0f m)" % [cp, ride.s], absf(ride.s - cp) < 5.0) and ok
	ride._show_menu()
	await physics_frame
	ok = _check("Esc: menu up, rider hidden and still", ride.state == ride.State.MENU and not ride.rider.visible
			and not ride.rider.is_physics_processing()) and ok
	print("ride mode: %s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)


func _check(what: String, cond: bool) -> bool:
	print("  %s: %s" % [what, "ok" if cond else "FAIL"])
	return cond
