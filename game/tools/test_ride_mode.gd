# Headless check of the game mode (scripts/ride.gd) in the built scene: the run menu lists the
# runs and the rider picker puts the rider on the snowboard, a run counts down and starts the
# clock, the rider rides it (autopilot), R returns to the last checkpoint, and Esc goes back to
# the menu. On the splitboard T changes over to skins and back on a plain run, an event refuses it
# until a mode allows it, and tour_from() and a respawn do what R2's free-ride will call them for. And
# a walk on skins up First Hill: real ground's creases, where a walk once stood vibrating on a 26° cell.
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_ride_mode.gd
extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


## Holds W and steers up the line, as a player would.
class WalkUp:
	var course
	var s := 0.0

	func drive(r, _delta: float) -> void:
		r.tuck = true
		s = course.locate(r.global_position, s).s
		var up: Vector3 = -course.direction_at(s)
		r.steer = clampf(-r.heading.signed_angle_to(Vector3(up.x, 0.0, up.z).normalized(), Vector3.UP) * 3.0, -1.0, 1.0)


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
	ok = await _skins(ride) and ok
	print("ride mode: %s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)


func _skins(ride: Node) -> bool:
	ride.pick_rider("splitboard")
	var picker: Node = ride._menu.find_child("RiderPicker", true, false)
	var ok := _check("splitboard picked: on the menu, its T shown", ride.rider.profile.kind == "splitboard"
			and picker.get_node("Rider_splitboard").button_pressed and ride._trick_keys_text().contains("T skins"))
	ride._start(ride.courses[0])
	while ride.state != ride.State.RIDE:
		await physics_frame
	for i in 30:  # down onto the snow
		await physics_frame
	var board: Resource = ride.rider.profile
	var change_s: float = load(board.skins_path).change_s
	ride.rider.velocity = Vector3.ZERO
	ok = _check("T starts a change-over on a plain run", ride.change_over() and ride.rider.changing_over()) and ok
	await physics_frame
	await physics_frame
	ok = _check("the HUD says so (%s)" % ride._trick.text, ride._trick.text == "Changing over") and ok
	for i in int(change_s * Engine.physics_ticks_per_second) + 2:
		await physics_frame
	ok = _check("on skins after %.0f s, the pick still the splitboard" % change_s, ride.rider.on_skins()
			and ride.profile == board and ride._trick.text.begins_with("On skins")) and ok
	ride._toggle_autopilot()
	ok = _check("no autopilot on skins", ride._autopilot == null) and ok
	ride._respawn(ride.checkpoint)
	ok = _check("a respawn rides again", ride.rider.profile == board) and ok
	for i in 30:
		await physics_frame
	ride.set_physics_process(false)  # its HUD would read this made-up event
	var event: Dictionary = ride.active_event
	ride.active_event = {"format": "cross"}
	ride.rider.velocity = Vector3.ZERO
	ok = _check("an event refuses T", not ride.change_over()) and ok
	ride.tour_allowed = true
	ok = _check("until a mode allows it (tour_allowed)", ride.change_over()) and ok
	ride.tour_allowed = false
	ride.active_event = event
	ride.set_physics_process(true)
	var at: Vector3 = ride.rider.global_position
	ok = _check("tour_from(): placed there on skins", ride.tour_from(at, Vector3.FORWARD) and ride.rider.on_skins()
			and ride.rider.global_position == at) and ok
	ride.pick_rider("snowboard")
	ok = _check("tour_from() on a solid board: placed, riding", not ride.tour_from(at, Vector3.FORWARD) and not ride.rider.on_skins()) and ok
	ride.rider.velocity = Vector3.ZERO
	for i in 30:
		await physics_frame
	var refused: bool = not ride.change_over()
	ok = _check("a solid board refuses T (%s)" % ride._trick_text, refused and ride._trick_text.ends_with("no skins")) and ok
	ride.pick_rider("splitboard")
	ride._respawn(400.0)
	for i in 30:
		await physics_frame
	ride.rider.put_on_skins()
	var walk := WalkUp.new()
	walk.course = ride.course
	walk.s = 400.0
	ride.rider.driver = walk
	for i in 2 * Engine.physics_ticks_per_second:  # the nap stops what it slid
		await physics_frame
	var y0: float = ride.rider.global_position.y
	for i in 12 * Engine.physics_ticks_per_second:  # all on cells of 22-26°: then one past what the nap holds
		await physics_frame
	var gain: float = (ride.rider.global_position.y - y0) * 3600.0 / 12.0
	ok = _check("up First Hill on skins: %.0f m/h" % gain, gain > 280.0) and ok
	ride.rider.driver = null
	ride._show_menu()
	return ok


func _check(what: String, cond: bool) -> bool:
	print("  %s: %s" % [what, "ok" if cond else "FAIL"])
	return cond
