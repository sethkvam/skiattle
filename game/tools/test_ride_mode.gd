# Headless check of the game mode (scripts/ride.gd) in the built scene: the run menu lists the
# runs and the rider picker puts the rider on the snowboard, a run counts down and starts the
# clock, the keys ride it and the autopilot rides it, R returns to the last checkpoint, and Esc pauses:
# the free camera and the controls page from there, Restart, and Back to the runs from a cross, which asks
# first. A finished run writes its best time, and its results line says how it stood against the last; the
# map loaded again reads the time and the rider back. The controls page against the InputMap.
# The files it writes are in a scratch folder (tools/scratch.gd), never the player's.
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_ride_mode.gd
extends SceneTree

const Scratch = preload("res://tools/scratch.gd")
const Ride = preload("res://scripts/ride.gd")
const Events = preload("res://scripts/events.gd")

var _saves := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	_saves = Scratch.saves()
	var ok := _player_files_kept_out()
	var scene := await _load()
	var ride: Node = scene.get_node("Ride")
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
	ok = await _controls_page(ride) and ok
	ride._start(ride.courses[0])
	for i in 60:
		await physics_frame
	ok = _check("counting down, clock stopped", ride.state == ride.State.COUNT and ride.clock == 0.0) and ok
	var count_was: float = ride.count
	await _tap(KEY_ESCAPE)
	for i in 30:
		await physics_frame
	ok = _check("Esc in the count holds it at %.2f s" % count_was, paused and absf(ride.count - count_was) < 0.05 and ride.state == ride.State.COUNT) and ok
	await _tap(KEY_ESCAPE)
	for i in 150:
		await physics_frame
	ok = _check("riding after the count", ride.state == ride.State.RIDE and not paused) and ok
	ok = await _tuck_on_the_keys(ride) and ok
	_key(KEY_P)
	for i in 20 * 60:
		await physics_frame
	ok = _check("autopilot rode %.0f m in 20 s on the %s" % [ride.s, ride.rider.profile.name], ride.s > 100.0) and ok
	ok = _check("HUD shows the time and speed (%s, %s)" % [ride._top.text, ride._speed.text],
			ride._top.text.contains(":") and ride._speed.text.ends_with("km/h")) and ok
	ok = await _pause(ride) and ok
	var cp: float = ride.checkpoint
	ride._respawn(cp)
	await physics_frame
	ok = _check("R returns to the checkpoint at %.0f m (now %.0f m)" % [cp, ride.s], absf(ride.s - cp) < 5.0) and ok
	var best_kept: float = await _results(ride)
	ok = _check("a run's results: first best, then +, then best by", best_kept > 0.0) and ok
	ride._show_menu()
	await physics_frame
	ok = _check("after a run Esc's way out: menu up, rider hidden and still", ride.state == ride.State.MENU and not ride.rider.visible
			and not ride.rider.is_physics_processing()) and ok
	ok = await _cross(ride) and ok
	ride.career.save()
	var course_key: String = ride._best_key(ride.courses[0])
	var course_name: String = ride.courses[0].name
	scene.queue_free()
	await process_frame
	scene = await _load()
	ride = scene.get_node("Ride")
	var read_back: float = ride.best.get(course_key, INF)
	var run_button: Button = ride._menu_list.get_child(0)
	ok = _check("the map again: the rider read back (%s), %s's best read back (%.2f s) and on its button (%s)" % [
			ride.profile.kind, course_name, read_back, run_button.text.strip_edges()],
			ride.profile.kind == "snowboard" and absf(read_back - best_kept) < 0.01 and run_button.text.contains("best %s" % Ride._time(read_back))) and ok
	var files := DirAccess.get_files_at(_saves)
	ok = _check("all three of ride.gd's files in the scratch folder (%s)" % ", ".join(files), Ride.RIDER_FILE in files and Ride.BEST_FILE in files
			and Ride.CAREER_FILE in files and ride.career.path == _saves.path_join(Ride.CAREER_FILE)) and ok
	scene.queue_free()
	await process_frame
	print("ride mode: %s in %.1fs" % ["PASS" if ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if ok else 1)


func _load() -> Node3D:
	var scene: Node3D = load("res://seattle.tscn").instantiate()
	get_root().add_child(scene)
	for i in 5:
		await physics_frame
	return scene


## The player's files stay out of the gate: no test names the user folder, every test that keeps the Ride
## node points it at a scratch folder, and ride.gd names that folder once, as save_dir's default.
func _player_files_kept_out() -> bool:
	var folder := "user:" + "//"
	var named := []
	var unscratched := []
	for f in DirAccess.get_files_at("res://tools"):
		if not f.ends_with(".gd"):
			continue
		var text := FileAccess.get_file_as_string("res://tools".path_join(f))
		if text.contains(folder):
			named.append(f)
		if text.contains("get_node(\"Ride\")") and not text.contains("Scratch.saves()"):
			unscratched.append(f)
	var ok := _check("no test names the user folder (%s)" % ", ".join(named), named.is_empty())
	ok = _check("every test that keeps the Ride node has a scratch folder (%s)" % ", ".join(unscratched), unscratched.is_empty()) and ok
	var in_ride := FileAccess.get_file_as_string("res://scripts/ride.gd").count(folder)
	return _check("ride.gd names the user folder once, save_dir's default (%d)" % in_ride, in_ride == 1) and ok


## Tuck on the keys, not the autopilot: for 5 s, and the speed rises.
func _tuck_on_the_keys(ride: Node) -> bool:
	var v0: float = ride.rider.velocity.length()
	var clock0: float = ride.clock
	Input.action_press("ride_tuck")
	for i in 5 * 60:
		await physics_frame
	var v1: float = ride.rider.velocity.length()
	Input.action_release("ride_tuck")
	return _check("W held 5 s on the keys: %.1f to %.1f m/s, %.1f s on the clock" % [v0, v1, ride.clock - clock0],
			ride.rider.driver == ride._keys and v1 > v0 + 1.0 and absf(ride.clock - clock0 - 5.0) < 0.1)


## Mid-run: Esc holds everything, Esc again goes on; Tab to the free camera and back to the pause; the
## controls page and back; Restart.
func _pause(ride: Node) -> bool:
	var panel: Control = ride._pause
	await _tap(KEY_ESCAPE)
	var clock: float = ride.clock
	var at: Vector3 = ride.rider.global_position
	var s: float = ride.s
	var ok := _check("Esc: the tree paused, the panel up with the focus on Resume", paused and panel.visible
			and panel.get_viewport().gui_get_focus_owner() == panel.find_child("Resume", true, false))
	ok = _on_screen("the pause panel", panel) and ok
	for i in 120:
		await physics_frame
	ok = _check("120 frames later the clock (%.3f s), the rider and s (%.1f m) are the same" % [ride.clock, ride.s],
			ride.clock == clock and ride.rider.global_position == at and ride.s == s and ride.state == ride.State.RIDE) and ok
	await _tap(KEY_ESCAPE)
	for i in 30:
		await physics_frame
	ok = _check("Esc again: on it rides, the clock at %.3f s" % ride.clock, not paused and not panel.visible and ride.clock > clock + 0.4
			and ride.state == ride.State.RIDE) and ok
	clock = ride.clock
	# Tab, with a button holding the focus, as it does in the pause: the focus key is Tab too.
	await _tap(KEY_ESCAPE)
	clock = ride.clock
	await _tap(KEY_TAB)
	ok = _check("Tab from the pause: the free camera, the tree running, the ride held", ride.state == ride.State.FREE and not paused
			and not panel.visible and ride.free_cam.is_current() and ride.clock == clock and not ride.rider.is_physics_processing()) and ok
	await _tap(KEY_TAB)
	ok = _check("Tab again: back in the pause", ride.state == ride.State.RIDE and paused and panel.visible and ride.chase.is_current() and ride.clock == clock) and ok
	await _tap(KEY_TAB)
	await _tap(KEY_ESCAPE)
	ok = _check("Esc from the free camera: back in the pause too, not out of the run", ride.state == ride.State.RIDE and paused and panel.visible) and ok
	(panel.find_child("Controls", true, false) as Button).pressed.emit()
	var page: Control = ride._hud.find_child("ControlsPage", true, false)
	ok = _check("Controls from the pause: the page in the panel's place, still paused", page.visible and not panel.visible and paused) and ok
	await _tap(KEY_ESCAPE)
	ok = _check("Esc on the page: back to the panel, still paused", not page.visible and panel.visible and paused) and ok
	(panel.find_child("Restart", true, false) as Button).pressed.emit()
	await physics_frame
	await physics_frame
	ok = _check("Restart: the run again from the count", ride.state == ride.State.COUNT and not paused and not panel.visible
			and ride.clock == 0.0 and ride.s < 1.0) and ok
	for i in 200:
		await physics_frame
	return ok


## Over the finish, on the keys: the best written to the scratch folder, then a slower run and a faster
## one, each with the difference on the HUD. Returns the best kept, 0 if a line was wrong.
func _results(ride: Node) -> float:
	var c = ride.course
	var key: String = ride._best_key(c)
	ride.best.erase(key)
	var ok := await _over_the_line(ride, c, 60.0)
	var first: float = ride.best.get(key, INF)
	var saved = JSON.parse_string(FileAccess.get_file_as_string(_saves.path_join(Ride.BEST_FILE)))
	ok = _check("over the finish: %s, and the best in the scratch folder (%.2f s)" % [ride._middle.text.replace("\n", ", "), first], ride.state == ride.State.DONE
			and ride._middle.text.contains("best!") and first == ride.clock and saved is Dictionary and absf(float(saved.get(key, INF)) - first) < 0.01) and ok
	await _tap(KEY_ENTER)
	for i in 200:
		await physics_frame
	ok = await _over_the_line(ride, c, first + 2.31) and ok
	var line := "%s   best %s   +%.2f" % [Ride._time(ride.clock), Ride._time(first), ride.clock - first]
	ok = _check("a slower run: %s, the best unchanged" % ride._middle.text.replace("\n", ", "), ride._middle.text.contains(line) and ride.best[key] == first) and ok
	await _tap(KEY_ENTER)
	for i in 200:
		await physics_frame
	ok = await _over_the_line(ride, c, first - 1.04) and ok
	line = "%s   best by %.2f, was %s" % [Ride._time(ride.clock), first - ride.clock, Ride._time(first)]
	ok = _check("a faster run: %s, the best moved" % ride._middle.text.replace("\n", ", "), ride._middle.text.contains(line) and ride.best[key] == ride.clock) and ok
	ok = _check("a run that missed a gate says so, however fast", Ride._results_line(1.0, 2.0, 3).contains("missed 3 gates")) and ok
	return ride.best[key] if ok else 0.0


## Puts the rider just short of the finish, with the clock at clock_s, and rides over it.
func _over_the_line(ride: Node, c, clock_s: float) -> bool:
	ride.clock = clock_s
	ride._respawn(c.length - 1.0)
	for i in 3:
		await physics_frame
	return ride.state == ride.State.DONE


## A cross stops for the others too; Restart rides the stage again; Back to the runs asks, Stay stays, and
## then it reaches the menu with the event gone. Over a stage's result Esc goes straight to the question.
func _cross(ride: Node) -> bool:
	var cross: Dictionary = ride.events_data.events.filter(func(e): return e.format == "cross" and ride._course_named(e.get("course", "")) != null)[0]
	var panel: Control = ride._pause
	ride.start_event(cross)
	for i in 200:
		await physics_frame
	var ok := _check("the cross under way, the others riding (%d)" % ride.others.size(), ride.state == ride.State.RIDE and ride.others.size() >= 1)
	await _tap(KEY_ESCAPE)
	var at: Vector3 = ride.others[0].rider.global_position
	var clock: float = ride.clock
	for i in 120:
		await physics_frame
	ok = _check("Esc in a cross: the others stop too", paused and ride.others[0].rider.global_position == at and ride.clock == clock) and ok
	var bracket = ride.bracket
	(panel.find_child("Restart", true, false) as Button).pressed.emit()
	await physics_frame
	ok = _check("Restart in a cross: the stage again, the same bracket", ride.state == ride.State.COUNT and ride.stage == "qualification"
			and ride.bracket == bracket and ride.clock == 0.0 and ride.active_event == cross) and ok
	for i in 200:
		await physics_frame
	await _tap(KEY_ESCAPE)
	(panel.find_child("Back", true, false) as Button).pressed.emit()
	var question: Label = panel.find_child("Ask", true, false).get_child(0)
	ok = _check("Back to the runs from a cross asks: %s" % question.text.replace("\n", " "), paused and question.is_visible_in_tree()
			and question.text.contains(cross.name) and ride.state == ride.State.RIDE and ride.active_event == cross) and ok
	await process_frame
	ok = _on_screen("the question", panel) and _check("the question fills the panel's width (%.0f px)" % question.size.x, question.size.x > 400.0) and ok
	(panel.find_child("Stay", true, false) as Button).pressed.emit()
	ok = _check("Stay: back on the panel, the event still on", paused and panel.find_child("Resume", true, false).is_visible_in_tree() and ride.active_event == cross) and ok
	(panel.find_child("Back", true, false) as Button).pressed.emit()
	await _tap(KEY_ESCAPE)
	ok = _check("Esc on the question: Stay", paused and panel.find_child("Resume", true, false).is_visible_in_tree() and ride.active_event == cross) and ok
	await _tap(KEY_ESCAPE)
	# Rider in, the others still riding: still a stage under way, so Esc pauses.
	ride._respawn(ride.course.length - 1.0)
	for i in 3:
		await physics_frame
	ok = _check("in, the others riding: DONE, waiting", ride.state == ride.State.DONE and ride._waiting) and ok
	await _tap(KEY_ESCAPE)
	ok = _check("Esc with the others still riding pauses", paused and panel.find_child("Resume", true, false).is_visible_in_tree()) and ok
	await _tap(KEY_ESCAPE)
	for o in ride.others:
		o.done = true
	for i in 3:
		await physics_frame
	ok = _check("all in: the stage's result, Enter for the next", ride.state == ride.State.DONE and ride._ready_next and not ride._waiting) and ok
	await _tap(KEY_ESCAPE)
	ok = _check("Esc over the result asks first", paused and question.is_visible_in_tree() and ride.state == ride.State.DONE and ride.active_event == cross) and ok
	await _tap(KEY_ESCAPE)
	ok = _check("Esc on that question: back to the result", not paused and not panel.visible and ride.state == ride.State.DONE and ride.active_event == cross) and ok
	await _tap(KEY_ESCAPE)
	(panel.find_child("Forfeit", true, false) as Button).pressed.emit()
	await physics_frame
	return _check("Leave the event: the menu, the event gone, the tree running", ride.state == ride.State.MENU and ride.active_event.is_empty()
			and not paused and not panel.visible and ride._menu.visible and ride.bracket == null) and ok


## The page from the run picker, each ride_ action in the InputMap against its row, and a new action showing
## up with no name given it. Number keys don't start a run behind it, and Esc goes back.
func _controls_page(ride: Node) -> bool:
	var button: Button = ride._menu.find_child("ControlsButton", true, false)
	var page: Control = ride._hud.find_child("ControlsPage", true, false)
	button.pressed.emit()
	var ok := _check("Controls on the run picker: the page in its place", page.visible and not ride._menu.visible)
	await _tap(KEY_1)
	ok = _on_screen("the controls page", page) and ok
	ok = _check("1 on the page doesn't start a run", ride.state == ride.State.MENU and page.visible) and ok
	ok = _rows_match(page) and ok
	var known := {"ride_jump": ["Space", "A"], "ride_tuck": ["W, Up", "Right trigger"], "ride_spin_left": ["J", "Right stick left"],
			"ride_menu": ["Escape", "Start"], "ride_choice_1": ["1", "D-pad left"], "ride_free": ["Tab", ""], "ride_bus": ["B", ""]}
	for a in known:
		var row: Array = [(page.find_child("Keys_%s" % a, true, false) as Label).text, (page.find_child("Pad_%s" % a, true, false) as Label).text]
		ok = _check("%s reads %s" % [a, row], row == known[a]) and ok
	ride.pick_rider("snowskate")
	await _tap(KEY_ESCAPE)
	ok = _check("Esc: back to the picker", not page.visible and ride._menu.visible and ride.state == ride.State.MENU) and ok
	button.pressed.emit()
	var tricks: Label = page.find_child("TrickKeys", true, false)
	ok = _check("the profile's trick keys under the rows", tricks.text == ride._trick_keys_text() and tricks.text.contains("kickflip")) and ok
	ride.pick_rider("snowboard")
	# An action nobody named yet.
	InputMap.add_action("ride_test_new")
	var e := InputEventKey.new()
	e.physical_keycode = KEY_F9
	InputMap.action_add_event("ride_test_new", e)
	page.close()
	button.pressed.emit()
	await process_frame
	ok = _check("an action added to the InputMap has its row", (page.find_child("Name_ride_test_new", true, false) as Label).text == "Test New"
			and (page.find_child("Keys_ride_test_new", true, false) as Label).text == "F9") and ok
	InputMap.erase_action("ride_test_new")
	page.close()
	return ok


## Every ride_ action names itself, at least one key that is really its own, and the pad's control where one is mapped.
func _rows_match(page: Control) -> bool:
	var bad := []
	var n := 0
	for a in InputMap.get_actions():
		if not String(a).begins_with("ride_"):
			continue
		n += 1
		var shown: Label = page.find_child("Name_%s" % a, true, false)
		var keys: Label = page.find_child("Keys_%s" % a, true, false)
		var pad: Label = page.find_child("Pad_%s" % a, true, false)
		if shown == null or keys == null or pad == null or shown.text == "" or keys.text == "":
			bad.append(a)
			continue
		var n_pad := 0
		for ev in InputMap.action_get_events(a):
			if ev is InputEventKey and not keys.text.contains(OS.get_keycode_string(ev.physical_keycode)):
				bad.append(a)
			n_pad += int(ev is InputEventJoypadButton or ev is InputEventJoypadMotion)
		if (n_pad > 0) != (pad.text != ""):
			bad.append(a)
	return _check("the page names all %d ride_ actions, each with a key and the pad's control where mapped (wrong: %s)" % [n, bad], n >= 20 and bad.is_empty())


## Headless has no pictures, but it does lay Controls out: all of it on the screen at the project's size,
## and in the middle of it. The window here is another size, so the middle is measured against its own.
func _on_screen(what: String, c: Control) -> bool:
	var screen := get_root().get_visible_rect()
	var r := c.get_global_rect()
	return _check("%s on the screen and centred: %s of %s" % [what, r, screen], r.size.x <= 1920.0 and r.size.y <= 1080.0
			and screen.encloses(r) and r.get_center().distance_to(screen.get_center()) < 1.0)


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


func _check(what: String, cond: bool) -> bool:
	print("  %s: %s" % [what, "ok" if cond else "FAIL"])
	return cond
