# Headless check of the game mode (scripts/ride.gd) in the built scene: the run menu lists the
# runs and the rider picker puts the rider on the snowboard, a run counts down and starts the
# clock, the dot marks a wall a web would stick to and the key shoots one, shows its line and names it
# on the HUD, the keys ride it and the autopilot rides it, R returns to the last checkpoint, and Esc pauses:
# the free camera and the controls page from there, Restart, and Back to the runs from a cross, which asks
# first. A finished run writes its best time, and its results line says how it stood against the last; the
# map loaded again reads the time and the rider back. The controls page against the InputMap.
# Then the scoring (scripts/scoring.gd), with landings scripted on the rider's own signals:
# a Trick run scores a fixed total through a chain, a chain lost to a crash and a chain banked at the
# finish, and keeps its best beside the best time across a reload; the chain's clock stops in a manual as in
# the air and on a wall, and a run crossed in the air finishes on the landing or the crash after the line
# (the owner's calls, I2); the boost meter fills from tricks,
# spends as thrust only tucked on the snow in a race, runs out, and fills again. Each run keeps a clean best
# and an assisted one (scripts/bests.gd), saved and shown apart, and neither displaces the other, nor do their ghosts.
# On the splitboard T changes over to skins and back on a plain run, an event refuses it
# until a mode allows it, and tour_from() and a respawn do what R2's free-ride will call them for. And
# a walk on skins up First Hill: real ground's creases, where a walk once stood vibrating on a 26° cell.
# The rider's holds and the time scale each have one owner in the scripts (task I6): the pause, the count and the mat
# hold the rider by name, the pause panel's views read as it walks them, and a page over the run picker parks the free
# camera. Last the HUD's layout (U1) and the controls page's fold (U3): the HUD's parts on the screen and apart, the menu's
# lines beside the picker, and nothing of the HUD under a page or the map (U7).
# The files it writes are in a scratch folder (tools/scratch.gd), never the player's.
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_ride_mode.gd
extends SceneTree

const Scratch = preload("res://tools/scratch.gd")
const Ride = preload("res://scripts/ride.gd")
const Hud = preload("res://scripts/hud.gd")
const Scoring = preload("res://scripts/scoring.gd")
const Bests = preload("res://scripts/bests.gd")
const Ghost = preload("res://scripts/ghost.gd")
const Rider = preload("res://scripts/rider.gd")
const Survival = preload("res://scripts/survival.gd")
const RideSetup = preload("res://scripts/ride_setup.gd")

var _saves := ""
var _found_here := {}  # the secret buildings _find_longest() found that weren't found before, for _unfind()


func _initialize() -> void:
	# A spot found on the ride goes in the career file at once (scripts/spot_book.gd): never the player's.
	load("res://scripts/events.gd").career_path = OS.get_temp_dir().path_join("skiattle_test_ride_mode_%d.json" % OS.get_process_id())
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
	var t0 := Time.get_ticks_msec()
	_saves = Scratch.saves()
	var ok := _player_files_kept_out()
	var scene := await _load()
	var ride: Node = scene.get_node("Ride")
	if "--layout" in OS.get_cmdline_user_args():  # the HUD's layout (U1) and the controls page's (U3) alone
		ok = await _hud_layout(ride) and ok
		ok = await _controls_fold(ride) and ok
		print("ride mode, the HUD's layout and the controls page's: %s in %.1fs" % ["PASS" if ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
		quit(0 if ok else 1)
		return
	var n_bus: int = ride.picker.menu_list.find_children("Bus_*", "Button", false, false).size()  # then the buses (maps.gd)
	var n_fold: int = ride.picker.menu_list.find_children("Fold_bus_*", "", false, false).size()  # each with its map's events (L4)
	var n_menu: int = ride.picker.menu_list.get_child_count() - n_bus - n_fold
	ok = _check("menu lists every course (%d)" % n_menu, n_menu == ride.courses.size() and n_menu > 0) and ok
	ok = _check("hand-picked runs come first", ride.courses[0].kind == "hand-picked") and ok
	var picker: Node = ride.picker.find_child("RiderPicker", true, false)
	var riders: Array = picker.find_children("Rider_*", "Button", false, false) if picker else []
	ok = _check("menu offers the riders (%d)" % riders.size(), riders.size() == ride.profiles.size() and riders.size() >= 2) and ok
	ride.pick_rider("snowskate")
	ok = _check("snowskate picked: rider on it, its deck's keys shown", ride.rider.profile.kind == "snowskate"
			and picker.get_node("Rider_snowskate").button_pressed and ride.hud.trick_keys_text().contains("kickflip")) and ok
	ride.pick_rider("snowboard")
	ok = _check("snowboard picked: rider on it, its button down", ride.rider.profile.kind == "snowboard"
			and picker.get_node("Rider_snowboard").button_pressed and not picker.get_node("Rider_ski").button_pressed) and ok
	ok = await _controls_page(ride) and ok
	ride.start_run(ride.courses[0])
	for i in 60:
		await physics_frame
	ok = _check("counting down, clock stopped, the count's hold the only one (%s)" % _holds(ride), ride.state == ride.State.COUNT and ride.clock == 0.0
			and ride._held.keys() == [ride.Hold.COUNT] and not ride.rider.is_physics_processing()) and ok
	var count_was: float = ride.count
	await _tap(KEY_ESCAPE)
	for i in 30:
		await physics_frame
	ok = _check("Esc in the count holds it at %.2f s, the pause's hold beside the count's (%s)" % [count_was, _holds(ride)], paused
			and absf(ride.count - count_was) < 0.05 and ride.state == ride.State.COUNT and ride.is_held(ride.Hold.PAUSE)
			and ride.is_held(ride.Hold.COUNT)) and ok
	await _tap(KEY_ESCAPE)
	for i in 150:
		await physics_frame
	ok = _check("riding after the count, nothing held and the rider's physics on", ride.state == ride.State.RIDE and not paused
			and ride._held.is_empty() and ride.rider.is_physics_processing()) and ok
	ok = await _tuck_on_the_keys(ride) and ok
	ok = await _web_key(scene, ride) and ok
	_key(KEY_P)
	for i in 20 * 60:
		await physics_frame
	ok = _check("autopilot rode %.0f m in 20 s on the %s" % [ride.s, ride.rider.profile.name], ride.s > 100.0) and ok
	ok = _check("HUD shows the time and speed (%s, %s)" % [ride.hud.top.text, ride.hud.speed.text],
			ride.hud.top.text.contains(":") and ride.hud.speed.text.ends_with("km/h")) and ok
	ok = await _pause(ride) and ok
	var cp: float = ride.checkpoint
	ride.respawn(cp)
	await physics_frame
	ok = _check("R returns to the checkpoint at %.0f m (now %.0f m)" % [cp, ride.s], absf(ride.s - cp) < 5.0) and ok
	var best_kept: float = await _results(ride)
	ok = _check("a run's results: first best, then +, then best by", best_kept > 0.0) and ok
	ride.show_menu()
	await physics_frame
	ok = _check("after a run Esc's way out: menu up, rider hidden and still", ride.state == ride.State.MENU and not ride.rider.visible
			and not ride.rider.is_physics_processing()) and ok
	var at_menu := _fields(ride)
	ok = await _cross(ride) and ok
	ok = _left_as_it_was(ride, at_menu, "a cross left by the question") and ok
	ok = await _restart_while_waiting(ride) and ok
	ok = _left_as_it_was(ride, at_menu, "a cross restarted while waiting") and ok
	for format in ["biathlon", "survival"]:
		ride.start_event(ride.events_data.events.filter(func(e): return e.format == format)[0])
		while ride.state == ride.State.COUNT:
			await physics_frame
		for i in 60:
			await physics_frame
		if format == "biathlon":
			ok = await _on_the_mat(ride) and ok
		ride.show_menu()
		await physics_frame
		ok = _left_as_it_was(ride, at_menu, "a %s left from the ride" % format) and ok
	ride.free_ride_mode.start_free_ride()
	while ride.state == ride.State.COUNT:
		await physics_frame
	for i in 60:
		await physics_frame
	ride.show_menu()
	await physics_frame
	ok = _left_as_it_was(ride, at_menu, "a free-ride left from the ride") and ok
	ride.career.save()
	var course_key: String = ride.timed_ride.best_key(ride.courses[0])
	var course_name: String = ride.courses[0].name
	scene.queue_free()
	await process_frame
	scene = await _load()
	ride = scene.get_node("Ride")
	var read_back: float = ride.best.get(course_key, INF)
	var run_button: Button = ride.picker.menu_list.get_child(0).get_child(0)  # a row: the run, then its Trick variant
	ok = _check("the map again: the rider read back (%s), %s's best read back (%.2f s) and on its button (%s)" % [
			ride.profile.kind, course_name, read_back, run_button.text.strip_edges()],
			ride.profile.kind == "snowboard" and absf(read_back - best_kept) < 0.01 and _plain(run_button.text).contains("best %s" % Hud.time(read_back))) and ok
	var files := DirAccess.get_files_at(_saves)
	ok = _check("all three of ride.gd's files in the scratch folder (%s)" % ", ".join(files), Ride.RIDER_FILE in files and Ride.BEST_FILE in files
			and Ride.CAREER_FILE in files and ride.career.path == _saves.path_join(Ride.CAREER_FILE)) and ok
	ride.pick_rider("ski")
	ok = await _trick_run(ride) and ok
	ok = await _chain_clock(ride) and ok
	ok = await _finish_waits(ride) and ok
	ok = await _boost(ride) and ok
	ok = await _clean_and_assisted(ride) and ok
	_let_go(ride)
	ok = await _skins(ride) and ok
	ride.show_menu()
	ok = await _hud_layout(ride) and ok
	ok = await _controls_fold(ride) and ok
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
		if text.contains("get_node(\"Ride\")") and not text.contains("Scratch.saves("):  # saves(true) for a new player's career (Q2)
			unscratched.append(f)
	var ok := _check("no test names the user folder (%s)" % ", ".join(named), named.is_empty())
	ok = _check("every test that keeps the Ride node has a scratch folder (%s)" % ", ".join(unscratched), unscratched.is_empty()) and ok
	var in_ride := 0
	for f in ["ride", "hud", "run_picker", "markers", "ride_mode", "biathlon_ride", "survival_ride", "race_ride", "judged_ride",
			"freeride_ride", "free_ride_mode", "ride_keys", "timed_ride", "ride_pause", "ride_setup"]:  # ride.gd and its files (P3, P4)
		in_ride += FileAccess.get_file_as_string("res://scripts/%s.gd" % f).count(folder)
	return _check("ride.gd and its files name the user folder once, save_dir's default (%d)" % in_ride, in_ride == 1) and ok


## Holds' names, for the messages.
func _holds(ride: Node) -> String:
	return ", ".join(PackedStringArray(ride._held.keys().map(func(k: int) -> String: return ride.Hold.find_key(k))))


## On a biathlon's mat (task I6): the mat's hold alone holds the rider, the free camera's replaces it and the mat's comes
## back with the scope, and the others' holds stay out of it.
func _on_the_mat(ride: Node) -> bool:
	ride.biathlon_ride.start_bout()
	var ok := _check("on the mat: the mat's hold alone (%s), the rider's physics off" % _holds(ride), ride.state == ride.State.SHOOT
			and ride._held.keys() == [ride.Hold.MAT] and not ride.rider.is_physics_processing())
	ride.toggle_free()
	ok = _check("the free camera from the mat: its hold in the mat's place (%s)" % _holds(ride), ride._held.keys() == [ride.Hold.FREE_CAM]
			and not ride.rider.is_physics_processing()) and ok
	ride.toggle_free()
	for i in 10:
		await physics_frame
	return _check("back on the mat: the mat's hold again, the rider still where the mat put it", ride.state == ride.State.SHOOT
			and ride._held.keys() == [ride.Hold.MAT] and not ride.rider.is_physics_processing() and ride.biathlon_ride.scope.is_current()) and ok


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
			ride.rider.driver == ride.keys and v1 > v0 + 1.0 and absf(ride.clock - clock0 - 5.0) < 0.1)


## Mid-run: Esc holds everything, Esc again goes on; Tab to the free camera and back to the pause; the
## controls page and back; Restart.
func _pause(ride: Node) -> bool:
	var panel: Control = ride.pause.panel
	await _tap(KEY_ESCAPE)
	var clock: float = ride.clock
	var at: Vector3 = ride.rider.global_position
	var s: float = ride.s
	var ok := _check("Esc: the tree paused, the panel up with the focus on Resume, its view MAIN, the pause held (%s)" % _holds(ride),
			paused and panel.visible and panel.get_viewport().gui_get_focus_owner() == panel.find_child("Resume", true, false)
			and panel.view == panel.View.MAIN and ride._held.keys() == [ride.Hold.PAUSE] and not ride.rider.is_physics_processing())
	ok = _on_screen("the pause panel", panel) and ok
	for i in 120:
		await physics_frame
	ok = _check("120 frames later the clock (%.3f s), the rider and s (%.1f m) are the same" % [ride.clock, ride.s],
			ride.clock == clock and ride.rider.global_position == at and ride.s == s and ride.state == ride.State.RIDE) and ok
	await _tap(KEY_ESCAPE)
	for i in 30:
		await physics_frame
	ok = _check("Esc again: on it rides, the clock at %.3f s, the view HIDDEN and nothing held" % ride.clock, not paused and not panel.visible
			and ride.clock > clock + 0.4 and ride.state == ride.State.RIDE and panel.view == panel.View.HIDDEN and ride._held.is_empty()
			and ride.rider.is_physics_processing()) and ok
	clock = ride.clock
	# Tab, with a button holding the focus, as it does in the pause: the focus key is Tab too.
	await _tap(KEY_ESCAPE)
	clock = ride.clock
	await _tap(KEY_TAB)
	ok = _check("Tab from the pause: the free camera, the tree running, the ride held by the free camera's hold alone (%s), the view FREE_CAM" % _holds(ride),
			ride.state == ride.State.FREE and not paused and not panel.visible and ride.free_cam.is_current() and ride.clock == clock
			and not ride.rider.is_physics_processing() and ride._held.keys() == [ride.Hold.FREE_CAM] and panel.view == panel.View.FREE_CAM) and ok
	# Its first drag turns the view from where the chase camera looked, not from where the free camera last was.
	var looked: Vector3 = ride.free_cam.rotation
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	Input.parse_input_event(right)
	await process_frame
	await process_frame
	looked = ride.free_cam.rotation
	var drag := InputEventMouseMotion.new()
	drag.relative = Vector2(1.0, 0.0)
	drag.button_mask = MOUSE_BUTTON_MASK_RIGHT
	ride.free_cam._unhandled_input(drag)
	var turned: Vector3 = ride.free_cam.rotation
	var up := right.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	ok = _check("the free camera's first drag turns %.4f rad from the chase camera's view (pitch %.4f off)" % [looked.y - turned.y, turned.x - looked.x],
			absf(looked.y - turned.y - 0.003) < 1e-4 and absf(turned.x - looked.x) < 1e-4) and ok
	await _tap(KEY_TAB)
	ok = _check("Tab again: back in the pause", ride.state == ride.State.RIDE and paused and panel.visible and ride.chase.is_current() and ride.clock == clock
			and panel.view == panel.View.MAIN and ride._held.keys() == [ride.Hold.PAUSE]) and ok
	await _tap(KEY_TAB)
	await _tap(KEY_ESCAPE)
	ok = _check("Esc from the free camera: back in the pause too, not out of the run", ride.state == ride.State.RIDE and paused and panel.visible) and ok
	(panel.find_child("Controls", true, false) as Button).pressed.emit()
	var page: Control = ride.hud.find_child("ControlsPage", true, false)
	ok = _check("Controls from the pause: the page in the panel's place, still paused, the view CONTROLS", page.visible and not panel.visible and paused
			and panel.view == panel.View.CONTROLS and ride.is_held(ride.Hold.PAUSE) and not ride.rider.is_physics_processing()) and ok
	await _tap(KEY_ESCAPE)
	ok = _check("Esc on the page: back to the panel, still paused, the view MAIN", not page.visible and panel.visible and paused
			and panel.view == panel.View.MAIN) and ok
	(panel.find_child("Restart", true, false) as Button).pressed.emit()
	await physics_frame
	await physics_frame
	ok = _check("Restart: the run again from the count, the count's hold the only one", ride.state == ride.State.COUNT and not paused and not panel.visible
			and ride.clock == 0.0 and ride.s < 1.0 and panel.view == panel.View.HIDDEN and ride._held.keys() == [ride.Hold.COUNT]) and ok
	for i in 200:
		await physics_frame
	return ok


## Over the finish, on the keys: the best written to the scratch folder, then a slower run and a faster
## one, each with the difference on the HUD. Returns the best kept, 0 if a line was wrong.
func _results(ride: Node) -> float:
	var c = ride.course
	var key: String = ride.timed_ride.best_key(c)
	ride.best.erase(key)
	var ok := await _over_the_line(ride, c, 60.0)
	var first: float = ride.best.get(key, INF)
	var saved = JSON.parse_string(FileAccess.get_file_as_string(_saves.path_join(Ride.BEST_FILE)))
	ok = _check("over the finish: %s, and the best in the scratch folder (%.2f s)" % [ride.hud.middle.text.replace("\n", ", "), first], ride.state == ride.State.DONE
			and ride.hud.middle.text.contains("best!") and first == ride.clock and saved is Dictionary and absf(float(saved.get(key, INF)) - first) < 0.01) and ok
	await _tap(KEY_ENTER)
	for i in 200:
		await physics_frame
	ok = await _over_the_line(ride, c, first + 2.31) and ok
	var line := "%s clean   best %s   +%.2f" % [Hud.time(ride.clock), Hud.time(first), ride.clock - first]
	ok = _check("a slower run: %s, the best unchanged" % ride.hud.middle.text.replace("\n", ", "), ride.hud.middle.text.contains(line) and ride.best[key] == first) and ok
	await _tap(KEY_ENTER)
	for i in 200:
		await physics_frame
	ok = await _over_the_line(ride, c, first - 1.04) and ok
	line = "%s clean   best by %.2f, was %s" % [Hud.time(ride.clock), first - ride.clock, Hud.time(first)]
	ok = _check("a faster run: %s, the best moved" % ride.hud.middle.text.replace("\n", ", "), ride.hud.middle.text.contains(line) and ride.best[key] == ride.clock) and ok
	ok = _check("a run that missed a gate says so, however fast", Hud.results_line(1.0, 2.0, 3).contains("missed 3 gates")) and ok
	return ride.best[key] if ok else 0.0


## Puts the rider just short of the finish, with the clock at clock_s, and rides over it.
func _over_the_line(ride: Node, c, clock_s: float) -> bool:
	ride.clock = clock_s
	ride.respawn(c.length - 1.0)
	for i in 3:
		await physics_frame
	return ride.state == ride.State.DONE


## A cross stops for the others too; Restart rides the stage again; Back to the runs asks, Stay stays, and
## then it reaches the menu with the event gone. Over a stage's result Esc goes straight to the question.
func _cross(ride: Node) -> bool:
	var cross: Dictionary = ride.events_data.events.filter(func(e): return e.format == "cross" and ride.course_named(e.get("course", "")) != null)[0]
	var panel: Control = ride.pause.panel
	ride.start_event(cross)
	for i in 200:
		await physics_frame
	var ok := _check("the cross under way, the others riding (%d)" % ride.others.size(), ride.state == ride.State.RIDE and ride.others.size() >= 1)
	await _tap(KEY_ESCAPE)
	var at: Vector3 = ride.others[0].rider.global_position
	var clock: float = ride.clock
	for i in 120:
		await physics_frame
	ok = _check("Esc in a cross: the others stop too, their physics held with the rider's", paused and ride.others[0].rider.global_position == at
			and ride.clock == clock and not ride.others[0].rider.is_physics_processing()) and ok
	var bracket = ride.race_ride.bracket
	(panel.find_child("Restart", true, false) as Button).pressed.emit()
	await physics_frame
	ok = _check("Restart in a cross: the stage again, the same bracket", ride.state == ride.State.COUNT and ride.stage == "qualification"
			and ride.race_ride.bracket == bracket and ride.clock == 0.0 and ride.active_event == cross) and ok
	for i in 200:
		await physics_frame
	await _tap(KEY_ESCAPE)
	(panel.find_child("Back", true, false) as Button).pressed.emit()
	var question: Label = panel.find_child("Ask", true, false).get_child(0)
	ok = _check("Back to the runs from a cross asks: %s (the view ASK)" % question.text.replace("\n", " "), paused and question.is_visible_in_tree()
			and question.text.contains(cross.name) and ride.state == ride.State.RIDE and ride.active_event == cross and panel.view == panel.View.ASK) and ok
	await process_frame
	ok = _on_screen("the question", panel) and _check("the question fills the panel's width (%.0f px)" % question.size.x, question.size.x > 400.0) and ok
	(panel.find_child("Stay", true, false) as Button).pressed.emit()
	ok = _check("Stay: back on the panel, the event still on", paused and panel.find_child("Resume", true, false).is_visible_in_tree() and ride.active_event == cross) and ok
	(panel.find_child("Back", true, false) as Button).pressed.emit()
	await _tap(KEY_ESCAPE)
	ok = _check("Esc on the question: Stay", paused and panel.find_child("Resume", true, false).is_visible_in_tree() and ride.active_event == cross) and ok
	await _tap(KEY_ESCAPE)
	# Rider in, the others still riding: still a stage under way, so Esc pauses.
	ride.respawn(ride.course.length - 1.0)
	for i in 3:
		await physics_frame
	ok = _check("in, the others riding: DONE, waiting", ride.state == ride.State.DONE and ride.result_state == ride.Result.WAITING) and ok
	await _tap(KEY_ESCAPE)
	ok = _check("Esc with the others still riding pauses", paused and panel.find_child("Resume", true, false).is_visible_in_tree()) and ok
	await _tap(KEY_ESCAPE)
	for o in ride.others:
		o.done = true
	for i in 3:
		await physics_frame
	ok = _check("all in: the stage's result, Enter for the next", ride.state == ride.State.DONE and ride.result_state == ride.Result.READY_NEXT) and ok
	await _tap(KEY_ESCAPE)
	ok = _check("Esc over the result asks first (the view ASK_ONLY)", paused and question.is_visible_in_tree() and ride.state == ride.State.DONE
			and ride.active_event == cross and panel.view == panel.View.ASK_ONLY) and ok
	await _tap(KEY_ESCAPE)
	ok = _check("Esc on that question: back to the result (HIDDEN)", not paused and not panel.visible and ride.state == ride.State.DONE
			and ride.active_event == cross and panel.view == panel.View.HIDDEN) and ok
	await _tap(KEY_ESCAPE)
	(panel.find_child("Forfeit", true, false) as Button).pressed.emit()
	await physics_frame
	return _check("Leave the event: the menu, the event gone, the tree running", ride.state == ride.State.MENU and ride.active_event.is_empty()
			and not paused and not panel.visible and ride.picker.visible and ride.race_ride.bracket == null) and ok


## The page from the run picker, each ride_ action in the InputMap against its row, and a new action showing
## up with no name given it. Number keys don't start a run behind it, and Esc goes back.
func _controls_page(ride: Node) -> bool:
	var button: Button = ride.picker.find_child("ControlsButton", true, false)
	var page: Control = ride.hud.find_child("ControlsPage", true, false)
	var flying: bool = ride.free_cam.is_processing()
	button.pressed.emit()
	var ok := _check("Controls on the run picker: the page in its place, the free camera parked under it (flying before: %s)" % flying,
			page.visible and not ride.picker.visible and flying and not ride.free_cam.is_processing())
	await _tap(KEY_1)
	ok = _on_screen("the controls page", page) and ok
	ok = _check("1 on the page doesn't start a run", ride.state == ride.State.MENU and page.visible) and ok
	ok = _rows_match(page) and ok
	ok = _one_binding_each() and ok
	var known := {"ride_jump": ["Space", "A"], "ride_tuck": ["W, Up", "Right trigger"], "ride_spin_left": ["J", "Right stick left"],
			"ride_menu": ["Escape", "Start"], "ride_choice_1": ["1", "D-pad left"], "ride_free": ["Tab", ""], "ride_bus": ["B", ""],
			"ride_foot": ["F", "Left stick press"], "ride_web": ["C", "Right stick press"], "ride_heli": ["H", "D-pad left"],
			"ride_skins": ["T", "D-pad down"], "ride_boost": ["Q", "D-pad right"], "ride_map": ["G", "Back"]}
	for a in known:
		var row: Array = [(page.find_child("Keys_%s" % a, true, false) as Label).text, (page.find_child("Pad_%s" % a, true, false) as Label).text]
		ok = _check("%s reads %s" % [a, row], row == known[a]) and ok
	ride.pick_rider("snowskate")
	await _tap(KEY_ESCAPE)
	ok = _check("Esc: back to the picker, the free camera flying again", not page.visible and ride.picker.visible and ride.state == ride.State.MENU
			and ride.free_cam.is_processing()) and ok
	button.pressed.emit()
	var tricks: Label = page.find_child("TrickKeys", true, false)
	ok = _check("the profile's trick keys under the rows", tricks.text == ride.hud.trick_keys_text() and tricks.text.contains("kickflip")) and ok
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
	var settings: Button = ride.picker.find_child("SettingsButton", true, false)
	var screen: Control = ride.hud.find_child("SettingsScreen", true, false)
	if settings and screen:
		settings.pressed.emit()
		ok = _check("Settings on the run picker: the screen in its place, the free camera parked under it", screen.visible and not ride.picker.visible
				and not ride.free_cam.is_processing()) and ok
		screen.close()
		ok = _check("closed: the picker and the flying camera back", ride.picker.visible and ride.free_cam.is_processing()) and ok
	return ok


## No key or pad control does two things in a mode where both can happen. Two actions may share one only as the
## table says: the left shoulder by profile, and a level-up's D-pad choices, read only in a survival's level-up,
## with the heli (a free-ride), skins (refused in an event) and the boost (a race).
func _one_binding_each() -> bool:
	var allowed := [["ride_shove", "ride_wall"], ["ride_choice_1", "ride_heli"], ["ride_choice_2", "ride_skins"], ["ride_boost", "ride_choice_3"]]
	var taken := {}
	for a in InputMap.get_actions():
		if String(a).begins_with("ride_"):
			for ev in InputMap.action_get_events(a):
				var what := ""
				if ev is InputEventKey:
					what = "key %d" % ev.physical_keycode
				elif ev is InputEventJoypadButton:
					what = "pad %d" % ev.button_index
				elif ev is InputEventJoypadMotion:
					what = "axis %d %d" % [ev.axis, signi(ev.axis_value)]
				if not taken.has(what):
					taken[what] = []
				taken[what].append(String(a))
	var bad := []
	for what in taken:
		var who: Array = taken[what]
		who.sort()
		if who.size() > 1 and not who in allowed:
			bad.append("%s: %s" % [what, who])
	return _check("no key or pad control does two things (%s)" % str(bad), bad.is_empty())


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


const CONTROLS_SIZES: Array[Vector2i] = [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(2560, 1080)]


## The controls page's fold and its trick keys (U3), from the pause of a free-ride on each rider (the longest trick keys
## each has), at three window sizes. Opened, the list's bottom edge falls between two rows: each row wholly above it or
## wholly below, and a line says there is more below. Down three times keeps the edge between rows. Scrolled to the
## end, the last row and the trick keys show whole, and the line has gone. And each pair of the trick keys lies on one
## line (_parted_keys()). Nothing of the HUD shows under the page, nor, with the pause closed, under the map G opens: its
## shade, its picture or its key line (U7, _under()).
func _controls_fold(ride: Node) -> bool:
	var page: Control = ride.hud.find_child("ControlsPage", true, false)
	var scroll: ScrollContainer = page.find_children("*", "ScrollContainer", true, false)[0]
	var grid: GridContainer = page.find_child("Rows", true, false)
	var tricks: Label = page.find_child("TrickKeys", true, false)
	var more: Label = page.find_child("MoreBelow", true, false)
	var controls: Button = ride.pause.panel.find_child("Controls", true, false)
	var was := get_root().size
	var picked: String = ride.profile.kind
	var ok := true
	for kind: String in LAYOUT_RIDERS:
		ride.pick_rider(kind)
		ride.free_ride_mode.start_free_ride()
		while ride.state == ride.State.COUNT:
			await physics_frame
		for i in 5:
			await physics_frame
		ride.pause.open()
		var cut := []
		var shown := []
		var parted := []
		var under := []
		for size in CONTROLS_SIZES:
			get_root().size = size
			controls.pressed.emit()
			for i in 3:
				await process_frame
			var at := "%d x %d" % [size.x, size.y]
			for k in _under(ride, page.get_global_rect()):
				under.append("%s: %s" % [at, k])
			var rows := _grid_rows(grid)
			var whole := rows.filter(func(r): return scroll.get_global_rect().encloses(r)).size()
			shown.append("%s %d of %d rows on a page %d x %d" % [at, whole, rows.size(), page.size.x, page.size.y])
			cut.append_array(_across_fold(scroll, grid, at + ", at the top"))
			if more == null or more.text == "":
				cut.append("%s, at the top: nothing says there is more below" % at)
			for i in 3:
				await _tap(KEY_DOWN)
			shown.append("Down three times to %d px" % scroll.scroll_vertical)
			if scroll.scroll_vertical == 0:
				cut.append("%s: Down didn't scroll" % at)
			cut.append_array(_across_fold(scroll, grid, at + ", Down three times"))
			scroll.scroll_vertical = int(scroll.get_child(0).size.y)
			for i in 3:
				await process_frame
			var fold := scroll.get_global_rect()
			rows = _grid_rows(grid)
			if more and more.text != "":
				cut.append("%s, at the end: still \"%s\"" % [at, more.text])
			if not fold.encloses(rows[-1]):
				cut.append("%s, at the end: the last row %s not wholly in %s" % [at, _px(rows[-1]), _px(fold)])
			if not fold.encloses(tricks.get_global_rect()):
				cut.append("%s, at the end: the trick keys %s not wholly in %s" % [at, _px(tricks.get_global_rect()), _px(fold)])
			for p in _parted_keys(tricks, ride.hud.trick_keys_text()):
				parted.append("%s: %s" % [at, p])
			await _tap(KEY_ESCAPE)
		ok = _check("on the %s in a free-ride, the controls page's fold between two rows at the top and after Down three times, with a line saying more below (%s), and the last row and the trick keys whole at the end%s"
				% [ride.rider.profile.name, ", ".join(shown), "" if cut.is_empty() else ":\n      " + "\n      ".join(cut)], cut.is_empty()) and ok
		ok = _check("on the %s in a free-ride, each trick key on one line with its action at %s%s" % [ride.rider.profile.name,
				", ".join(CONTROLS_SIZES.map(func(v): return "%d x %d" % [v.x, v.y])), "" if parted.is_empty() else ":\n      " + "\n      ".join(parted)],
				parted.is_empty()) and ok
		ok = _check("on the %s in a free-ride, nothing of the HUD under the controls page at %s%s" % [ride.rider.profile.name, _sizes(CONTROLS_SIZES),
				"" if under.is_empty() else ":\n      " + "\n      ".join(under)], under.is_empty()) and ok
		ride.pause.panel.close()
		var o = ride.free_ride_mode.map_overlay()
		o.show_map(true)
		var under_map := []
		for size in CONTROLS_SIZES:
			get_root().size = size
			for i in 3:
				await process_frame
			for k in _under(ride, o.get_global_rect()):
				under_map.append("%d x %d: %s" % [size.x, size.y, k])
		o.show_map(false)
		ok = _check("on the %s in a free-ride, nothing of the HUD under the map G opens, its shade, its picture or its key, at %s%s" % [ride.rider.profile.name,
				_sizes(CONTROLS_SIZES), "" if under_map.is_empty() else ":\n      " + "\n      ".join(under_map)], under_map.is_empty()) and ok
		ride.show_menu()
		await physics_frame
	get_root().size = was
	ride.pick_rider(picked)
	return ok


## The HUD's parts that show (_hud_parts(), the bus prompt and the find banner with them) and cross rect: a page over the
## HUD, which they would show through.
func _under(ride: Node, rect: Rect2) -> Array:
	var parts := _hud_parts(ride)
	return parts.keys().filter(func(k): return parts[k].intersects(rect)).map(func(k): return "%s %s under %s" % [k, _px(parts[k]), _px(rect)])


static func _sizes(sizes: Array[Vector2i]) -> String:
	return ", ".join(sizes.map(func(v): return "%d x %d" % [v.x, v.y]))


## Each row of the grid across an edge of the scroll: partly in it and partly out.
func _across_fold(scroll: ScrollContainer, grid: GridContainer, when: String) -> Array:
	var fold := scroll.get_global_rect()
	var rows := _grid_rows(grid)
	var out := []
	for i in rows.size():
		if fold.intersects(rows[i]) and not fold.encloses(rows[i]):
			out.append("%s: row %d %s across the fold %s" % [when, i, _px(rows[i]), _px(fold)])
	return out


## The grid's rows top to bottom, the header first, each as the rect its cells cover on the screen.
static func _grid_rows(grid: GridContainer) -> Array[Rect2]:
	var cells := grid.get_children()
	var out: Array[Rect2] = []
	for i in range(0, cells.size(), grid.columns):
		var r: Rect2 = cells[i].get_global_rect()
		for c in cells.slice(i + 1, i + grid.columns):
			r = r.merge(c.get_global_rect())
		out.append(r)
	return out


## Each pair of the trick keys that the label shows across two lines, or not at all. A pair is what text parts with a run of
## spaces or a new line: a key and what it does ("E ride a wall"), with what heads it on the HUD ("In the air: J/L spin").
## The label may show non-breaking spaces where text has spaces.
static func _parted_keys(l: Label, text: String) -> Array:
	var shown := l.text.replace(" ", " ")
	var runs := RegEx.create_from_string(" {2,}|\n")
	var out := []
	var from := 0
	for pair in runs.sub(text, "\n", true).split("\n", false):
		var at := shown.find(pair, from)
		if at < 0:
			out.append("\"%s\" not shown" % pair)
			continue
		from = at + pair.length()
		if l.get_character_bounds(at).position.y != l.get_character_bounds(from - 1).position.y:
			out.append("\"%s\" across two lines" % pair)
	return out


const LAYOUT_SIZES: Array[Vector2i] = [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(2560, 1080)]
const LAYOUT_RIDERS := ["ski", "splitboard", "snowboard", "snowskate"]
const LAYOUT_MODES := ["timed run", "Trick run", "free-ride", "survival"]
const BUS_FORMS := ["open", "closed"]  # the bus prompt's two forms (_bus_form())


## The ride HUD's lines and bars apart (U1): on each rider, in each mode, at three window sizes (the project
## stretches canvas_items with aspect expand, so 1280 x 720 lays out as 1920 x 1080 and 2560 x 1080 is wider),
## with the trick line, the pointer, the level-up, the spot line and a secret building's find banner at their longest
## (_fill_hud), and in a free-ride the bus prompt for the two longest route titles, both ways it reads (U6). Each part
## shown must lie on the screen and clear of every other, whichever state's keys the line over the legend lists
## (_keys_fit), and that line must follow the rider (_keys_follow, U9). Then
## the bus prompt and the find banner at the menu (_menu_lines()). Headless lays Controls out with the same default font
## and text server as a display.
func _hud_layout(ride: Node) -> bool:
	print("The HUD's layout (text server %s)" % TextServerManager.get_primary_interface().get_name())
	var ok := true
	var was := get_root().size
	var was_scene := current_scene
	current_scene = ride.get_parent()  # Maps finds the Ride and the rider through it, as in the game (scripts/maps.gd)
	var maps: Node = get_root().get_node("Maps")
	var career_was: bool = ride.progression.career_mode
	var goals_was: Dictionary = ride.career.goals
	var picked: String = ride.profile.kind
	var survival_event: Dictionary = ride.events_data.events.filter(func(e): return e.format == "survival")[0]
	for kind: String in LAYOUT_RIDERS:
		ride.pick_rider(kind)
		for mode: String in LAYOUT_MODES:
			match mode:
				"timed run":
					ride.start_run(ride.courses[0])
				"Trick run":
					ride.timed_ride.start_trick(ride.courses[0])
				"free-ride":
					ride.free_ride_mode.start_free_ride()
				"survival":
					ride.start_event(survival_event)
			for i in 5:
				await physics_frame
			ride.set_physics_process(false)  # nothing writes the HUD while it is filled and read
			var landing := _fill_hud(ride)
			if mode == "survival":  # what the longest lines read, for a person to judge
				print("    the trick line on the %s: \"%s\"" % [ride.rider.profile.name, landing])
				if kind == "ski":
					print("    the pointer: \"%s\"; the spot line: \"%s\"" % [ride.hud.pointer.text, ride.spot_book._line.text if ride.spot_book._line else ""])
			var bad := []
			var n := 0
			var planted := _plant_longest_pair(maps) if mode == "free-ride" else []
			for size in LAYOUT_SIZES:
				get_root().size = size
				for fill in ["two lines of tricks", "the landing as one string"]:
					for bus: String in BUS_FORMS if mode == "free-ride" else [""]:
						_bus_form(ride, maps, planted, bus)
						ride.hud.trick.text = _two_lines(ride.hud.trick, landing) if fill == "two lines of tricks" else landing
						for i in 3:
							await process_frame
						var parts := _hud_parts(ride)
						n = parts.size()
						var at := "%d x %d, %s%s" % [size.x, size.y, fill, ", the bus %s" % bus if bus else ""]
						if bus and not parts.has("the bus prompt"):
							bad.append("%s: no bus prompt in the top column (Maps offers '%s')" % [at, maps._prompt.text])
						if size == LAYOUT_SIZES[0] and fill == "two lines of tricks" and kind == "ski" and bus != "open":  # the rows, for a person to read
							print("    on skis in a %s at 1920 x 1080, top to bottom: %s" % [mode, ", ".join(_by_top(parts))])
						if size == LAYOUT_SIZES[0] and fill == "two lines of tricks" and kind == "ski" and bus:
							print("    the bus prompt, %s: \"%s\"" % [bus, maps._prompt.text])
						for p in _hud_overlaps(parts):
							bad.append("%s: %s" % [at, p])
			for s in planted:
				maps.stops().erase(s)
			ride.progression.career_mode = career_was
			ride.career.goals = goals_was
			bad.append_array(await _keys_fit(ride))
			ok = _check("on the %s in a %s, the HUD's %d parts on the screen and apart at %s%s" % [ride.rider.profile.name, mode, n,
					", ".join(LAYOUT_SIZES.map(func(v): return "%d x %d" % [v.x, v.y])), "" if bad.is_empty() else ":\n      " + "\n      ".join(bad)],
					bad.is_empty()) and ok
			ride.spot_book._line_until = 0
			ride.set_physics_process(true)
			ride.show_menu()
			await physics_frame
	ok = _keys_follow(ride) and ok
	ok = await _menu_lines(ride, maps) and ok
	_unfind(ride)
	ride.progression.career_mode = career_was
	ride.career.goals = goals_was
	get_root().size = was
	current_scene = was_scene
	ride.pick_rider(picked)
	return ok


## The two routes with the longest titles, planted where the player is, so Maps offers both, as at the stop Mt. Baker's
## and Stevens Pass's buses share: the longest pair any stop could offer. Returns the stops, to take up after.
func _plant_longest_pair(maps: Node) -> Array:
	var by_title: Array = maps.routes.duplicate()
	by_title.sort_custom(func(a, b): return a.title.length() > b.title.length())
	var planted := by_title.slice(0, 2).map(func(r): return [Vector3.ZERO, r])
	maps.stops().append_array(planted)
	return planted


## The bus prompt's two forms (maps.gd): "open", both routes board, as in Free mode, and B takes either; "closed", the
## goals keep both shut, as on a new career, and the line says so at its longest. The planted stops go under the player
## first, who may have rolled on since. The caller puts the career back.
func _bus_form(ride: Node, maps: Node, planted: Array, form: String) -> void:
	if form == "":
		return
	for s in planted:
		s[0] = maps._who().global_position
	ride.progression.career_mode = form == "closed"
	if form == "closed":
		ride.career.goals = {}


## What is wrong with the keys' line in each of the rider's states (U9), at each size: off the screen, over another part, or
## moving the bars over it from where the count's keys, the longest, have them.
func _keys_fit(ride: Node) -> Array:
	var bad := []
	var keys: Label = ride.hud.trick_keys
	if keys.text != ride.hud.keys_text(ride.hud.Keys.COUNT):
		bad.append("in the count the keys read %s" % keys.text.replace("\n", " | "))
	ride.hud.set_process(false)  # it would put the rider's own keys back
	for size in LAYOUT_SIZES:
		get_root().size = size
		var bars_y := INF
		for state: String in ride.hud.Keys:
			keys.text = ride.hud.keys_text(ride.hud.Keys[state])
			for i in 2:
				await process_frame
			var y: float = ride.hud.bars.get_global_rect().position.y
			bars_y = y if bars_y == INF else bars_y
			if absf(y - bars_y) > 0.5:
				bad.append("%d x %d: the %s keys move the bars from y %.0f to %.0f" % [size.x, size.y, state, bars_y, y])
			for p in _hud_overlaps(_hud_parts(ride)):
				bad.append("%d x %d, the %s keys: %s" % [size.x, size.y, state, p])
	ride.hud.set_process(true)
	return bad


## The keys' line follows the rider's state once it has lasted KEYS_WAIT_S (U9): a hop shorter than that leaves the snow's
## keys up, a longer air lists the air's, and so does holding the jump on the snow, before the first takeoff.
func _keys_follow(ride: Node) -> bool:
	var hud: Node = ride.hud
	var rider: CharacterBody3D = ride.rider
	var was_state: int = ride.state
	hud.set_process(false)
	rider.set_physics_process(false)
	var was_up: bool = hud.riding.visible
	ride.state = ride.State.RIDE
	hud.riding.visible = true
	var wait: float = hud.KEYS_WAIT_S
	var read := []
	for step: Array in [["riding", true, 0.0, wait * 1.5], ["a hop", false, 0.0, wait * 0.6], ["down from it", true, 0.0, wait * 0.6],
			["the jump held", true, 0.3, wait * 1.5], ["riding on", true, 0.0, wait * 1.5], ["an air", false, 0.0, wait * 1.5]]:
		rider.on_snow = step[1]
		rider.charge = step[2]
		hud._follow_keys(0.0)
		hud._follow_keys(step[3])
		read.append(hud.keys_shown)
	rider.charge = 0.0
	hud.riding.visible = was_up
	ride.state = was_state
	ride._apply_holds()
	hud.set_process(true)
	var k: Dictionary = hud.Keys
	return _check("the keys' line follows the rider: %s" % ", ".join(read.map(func(v): return k.find_key(v))),
			read == [k.SNOW, k.SNOW, k.SNOW, k.AIR, k.SNOW, k.AIR])


## At the menu the riding layer is down, and the free camera at a stop is offered the bus by a line of the HUD's own
## (hud.gd's menu_bus_line, U6), and a secret building it finds is announced by another (U7): shown, on the screen and
## clear of the run picker and of each other, the bus both ways it reads, at each size. A page over the picker (the
## controls page, the settings, the lobby) or the map's pick of a free-ride's start has neither line under it.
func _menu_lines(ride: Node, maps: Node) -> bool:
	var planted := _plant_longest_pair(maps)
	var found := _find_longest(ride)
	var bad := []
	var under := []
	var o = ride.free_ride_mode.map_overlay()
	var pages := {"the controls page": [ride.picker.find_child("ControlsButton", true, false), ride.hud.find_child("ControlsPage", true, false)],
			"the settings": [ride.picker.find_child("SettingsButton", true, false), ride.hud.find_child("SettingsScreen", true, false)],
			"the lobby": [ride.picker.find_child("MultiplayerButton", true, false), ride.lobby],
			"the map's pick": [ride.picker.find_child("FreeRideButton", true, false), o]}
	for size in LAYOUT_SIZES:
		get_root().size = size
		for form: String in BUS_FORMS:
			_bus_form(ride, maps, planted, form)
			for i in 3:
				await process_frame
			var parts := _bus_parts(ride)
			parts.merge(_find_parts(ride))
			parts["the run picker"] = ride.picker.get_global_rect()
			var at := "%d x %d, the bus %s" % [size.x, size.y, form]
			if not parts.has("the menu's bus prompt"):
				bad.append("%s: no bus prompt over the menu (Maps offers '%s')" % [at, maps._prompt.text])
			if found != "" and not parts.keys().any(func(k): return k.begins_with("the find banner")):
				bad.append("%s: no find banner over the menu" % at)
			if size == LAYOUT_SIZES[0] and form == "closed":
				print("    at the menu at 1920 x 1080, top to bottom: %s" % ", ".join(_by_top(parts)))
			for p in _hud_overlaps(parts):
				bad.append("%s: %s" % [at, p])
			if form != BUS_FORMS[0]:
				continue
			for name: String in pages:
				var button: Button = pages[name][0]
				var page: Control = pages[name][1]
				if button == null or page == null:
					continue
				button.pressed.emit()
				for i in 3:
					await process_frame
				var shown := _bus_parts(ride)
				shown.merge(_find_parts(ride))
				for k in shown:
					if shown[k].intersects(page.get_global_rect()):
						under.append("%d x %d: %s %s under %s %s" % [size.x, size.y, k, _px(shown[k]), name, _px(page.get_global_rect())])
				if page == o:
					o.cancel_pick()
				else:
					page.close()
				for i in 3:
					await process_frame
	for s in planted:
		maps.stops().erase(s)
	var ok := _check("at the menu, the bus prompt%s on the screen and clear of the run picker and of each other at %s%s" % [
			" and the find banner" if found != "" else "", _sizes(LAYOUT_SIZES), "" if bad.is_empty() else ":\n      " + "\n      ".join(bad)],
			bad.is_empty())
	return _check("at the menu, neither line under %s at %s%s" % [" or ".join(pages.keys()), _sizes(LAYOUT_SIZES),
			"" if under.is_empty() else ":\n      " + "\n      ".join(under)], under.is_empty()) and ok


## Each changing line at its longest: the longest place name on the map with the longest way to it, a level-up
## offering the three longest choices, the spot line for the longest spot, and the banner for the longest-named secret
## building's find (U7). The rest read what the mode wrote.
## Returns the trick line's longest: a landing after the longest chain the namer gives this rider, with a stumble off the
## deck and a six-figure Trick-run payout, as _on_landed() writes one.
func _fill_hud(ride: Node) -> String:
	_find_longest(ride)
	var p: Resource = ride.rider.profile
	var grabs := [p.grab_tuck, p.grab_brake, p.grab_plain].map(func(g): return {"name": g, "s": 1.0})
	var names: Array = Rider.trick_names(1080.0, -720.0, grabs, p, 1, true, ["Varial double kickflip"] if p.deck_free else [])
	var landing := "Stumbled: %s   EFH 12.3 m, off the deck   +123,456 x10" % " + ".join(PackedStringArray(names))
	if ride.scoring._score_label.visible:
		var s := Scoring.Score.new()
		s.total = 12345678
		s.chain = 1234567
		s.links = 10
		ride.scoring._score_label.text = s.line()
	if ride.spot_book._line:
		var spot := {"kind": "", "name": ""}
		for s: Dictionary in ride.spot_book.spots:
			if (s.kind + s.name).length() > (spot.kind + spot.name).length():
				spot = s
		var all: String = ride.spot_book._thousands(ride.spot_book.total())
		ride.spot_book._line.text = "Spot found: %s, %s   %s of %s" % [spot.kind, spot.name, all, all]
		ride.spot_book._line_until = 1 << 40
	if ride.survival:
		var choices := []
		for id in Survival.WEAPONS:
			choices.append({"id": id, "type": "weapon", "level": 5, "name": Survival.WEAPONS[id].name, "text": Survival.WEAPONS[id].text})
		for id in Survival.PASSIVES:
			choices.append({"id": id, "type": "passive", "level": 5, "name": Survival.PASSIVES[id].name, "text": Survival.PASSIVES[id].text})
		choices.sort_custom(func(a, b): return (a.name + a.text).length() > (b.name + b.text).length())
		ride.survival.offer = choices.slice(0, 3)
		ride.hud.update_survival(ride.survival)
		var place := ""
		for c in ride.courses:
			place = c.name if c.name.length() > place.length() else place
		ride.hud.pointer.text = "%s, 1204 m %s" % [place, "behind on the right"]
		ride.hud.pointer.visible = true
		ride.hud.arrow.visible = true
	return landing


## The landing broken at its last " + " that leaves the first line within the trick line's 1000 px, in its own font:
## two lines of tricks, whichever way the HUD wraps (or doesn't).
static func _two_lines(l: Label, text: String) -> String:
	var font := l.get_theme_font("font")
	var px := l.get_theme_font_size("font_size")
	var parts := text.split(" + ")
	for k in range(parts.size() - 1, 0, -1):
		var first := " + ".join(parts.slice(0, k))
		if font.get_string_size(first, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= 1000.0:
			return first + " +\n" + " + ".join(parts.slice(k))
	return text


## The HUD's parts that show, by name, each as the rect it covers on the screen; the arrow as the box it turns in.
func _hud_parts(ride: Node) -> Dictionary:
	var nodes := {"the clock": ride.hud.top, "the speed": ride.hud.speed, "the places": ride.hud.positions, "the middle line": ride.hud.middle,
			"the trick line": ride.hud.trick, "the score": ride.scoring._score_label, "the spot line": ride.spot_book._line,
			"the pointer": ride.hud.pointer, "the level-up": ride.hud.choices, "the boost bar": ride.scoring._bar,
			"the distance": ride.hud.distance, "the XP bar": ride.hud.progress, "the health bar": ride.hud.health_bar,
			"the trick keys": ride.hud.trick_keys, "the legend": ride.hud.legend}
	var parts := _shown(nodes)
	parts.merge(_bus_parts(ride))
	parts.merge(_find_parts(ride))
	if ride.hud.arrow and ride.hud.arrow.is_visible_in_tree():
		parts["the arrow"] = Rect2(ride.hud.arrow.global_position - Vector2(20.0, 20.0), Vector2(40.0, 40.0))
	return parts


## The bus prompt wherever it shows (U6): the HUD's line in its top column and its line at the menu, found by name, and the
## Maps autoload's own label on a layer of its own, which stays hidden while a Ride is up.
func _bus_parts(ride: Node) -> Dictionary:
	return _shown({"the bus prompt": ride.hud.find_child("BusLine", true, false),
			"the menu's bus prompt": ride.hud.find_child("MenuBusLine", true, false),
			"Maps' own bus prompt": get_root().get_node("Maps")._prompt})


## The banner a secret building's find puts up (U7), wherever it shows, found by what it says: under the HUD, or under the
## secret buildings themselves, where it stood on a layer of its own at a fifth of the screen's height before U7.
func _find_parts(ride: Node) -> Dictionary:
	var nodes := {}
	for under: Node in [ride.hud, ride.secrets]:
		if under:
			for l: Label in under.find_children("*", "Label", true, false):
				if l.text.begins_with("You found the"):
					nodes["the find banner (%s)" % l.name] = l
	return _shown(nodes)


## The secret building with the longest name, found as a rider finds it (secrets.gd's _find()), for its banner at its
## longest; and back to unfound, if it was, once the banner has been read (_unfind()). "" on a map with none.
func _find_longest(ride: Node) -> String:
	if ride.secrets == null:
		return ""
	var b: Dictionary = ride.secrets.buildings.reduce(func(a, x): return x if x.name.length() > a.name.length() else a)
	if not ride.secrets.is_found(b.id):
		_found_here[b.id] = true
	ride.secrets._find(b.id)
	return b.id


func _unfind(ride: Node) -> void:
	for id in _found_here:
		ride.secrets.finds.erase(id)
	if not _found_here.is_empty():
		ride.secrets._save()
		RideSetup.list_secrets(ride)
	_found_here.clear()


## Each of nodes that shows, by name, as the rect it covers on the screen: a label with no text doesn't.
static func _shown(nodes: Dictionary) -> Dictionary:
	var parts := {}
	for k in nodes:
		var c: Control = nodes[k]
		if c == null or not c.is_visible_in_tree() or (c is Label and c.text == ""):
			continue
		parts[k] = c.get_global_rect()
	return parts


## Each part off the screen, and each pair that cover the same pixels.
func _hud_overlaps(parts: Dictionary) -> Array:
	var screen := get_root().get_visible_rect()
	var out := []
	var keys := parts.keys()
	for i in keys.size():
		var a: Rect2 = parts[keys[i]]
		if not screen.encloses(a):
			out.append("%s off the screen, %s of %s" % [keys[i], _px(a), _px(screen)])
		for j in range(i + 1, keys.size()):
			var b: Rect2 = parts[keys[j]]
			if a.intersects(b):
				out.append("%s %s over %s %s" % [keys[i], _px(a), keys[j], _px(b)])
	return out


static func _by_top(parts: Dictionary) -> Array:
	var keys := parts.keys()
	keys.sort_custom(func(a, b): return parts[a].position.y < parts[b].position.y)
	return keys.map(func(k): return "%s %s" % [k, _px(parts[k])])


static func _px(r: Rect2) -> String:
	return "x %.0f-%.0f y %.0f-%.0f" % [r.position.x, r.end.x, r.position.y, r.end.y]


## Headless has no pictures, but it does lay Controls out: all of it on the screen at the project's size,
## and in the middle of it. The window here is another size, so the middle is measured against its own.
func _on_screen(what: String, c: Control) -> bool:
	var screen := get_root().get_visible_rect()
	var r := c.get_global_rect()
	return _check("%s on the screen and centred: %s of %s" % [what, r, screen], r.size.x <= 1920.0 and r.size.y <= 1080.0
			and screen.encloses(r) and r.get_center().distance_to(screen.get_center()) < 1.0)


## What the menu may hold differently after an event or a free-ride than after a plain run, each with its reason; any
## other field of ride.gd, or of the parts it keeps for the session (_fields()), must read as it did at the menu after a
## plain run, or end_event() left it behind.
const MENU_KEEPS := {
	"course": "the last course ridden: start_run() and start_free_ride() set it",
	"clock": "the last run's time, which start_run() zeroes",
	"s": "the last run's arc length: respawn() sets it",
	"checkpoint": "the last checkpoint: start_run() zeroes it",
	"count": "the count left when the run began: start_run() sets it",
	"respawns": "the last run's resets: start_run() zeroes them",
	"new_best": "the last run's: start_run() clears it",
	"low_y": "the last course's lowest point: start_run() sets it",
	"player_finish": "the last stage's finish: start_stage() sets it",
	"free_ride_mode._free_from": "where the last free-ride began: start_free_ride() sets it",
	"free_ride_mode._free_dir": "which way the last free-ride began: start_free_ride() sets it",
	"_event_course": "the last event's course: start_event() sets it",
	"sunk_s": "the last run's time sunk: respawn() zeroes it",
	"hud.trick_text": "the last toast, which shows for 2.5 s",
	"hud.trick_until": "when the last toast goes",
	"biathlon_ride.aim": "biathlon's sight: start_bout() sets it",
	"survival_ride.ground_s": "survival's time since its last ground strip: _keep_ground() zeroes it",
	"survival_ride.ground_at": "survival's last ground strip: set when one is laid",
	"survival_ride.ground_dir": "survival's last ground strip: set when one is laid",
	"hud.pointer_frame": "survival's pointer's last frame",
	"race_ride._lines": "the rivals' racing lines, cached by course (P3, the audit's \"Also noted\")",
	"race_ride._pool": "the rivals' riders, kept to ride again",
	"biathlon_ride.range_node": "biathlon's targets, built once",
	"biathlon_ride.scope": "biathlon's view down the sights, built once (start_bout())",
	"hud.reticle": "biathlon's sight, built once and hidden",
	"_before_free": "the state the last free camera was opened from: _toggle_free() sets it",
	"hud.survival_hud": "survival's HUD, built once and hidden",
	"hud.health_bar": "survival's HUD, built once",
	"hud.pointer": "survival's HUD, built once",
	"hud.pointer_box": "survival's HUD, built once",
	"hud.arrow": "survival's HUD, built once",
	"hud.choices": "survival's HUD, built once",
	"free_ride_mode._places": "the free-ride's places, built once per map",
	"free_ride_mode.overlay": "the map, built once",
}


## Every script field of the ride, and of the parts it keeps for the session (tasks P3 and P4: the HUD, the run picker and
## each format's file, "hud.trick_text"), arrays and dictionaries copied as they stand.
func _fields(ride: Node) -> Dictionary:
	var out := _fields_of(ride, "")
	for part in ["hud", "picker", "biathlon_ride", "survival_ride", "race_ride", "judged_ride", "freeride_ride", "free_ride_mode", "timed_ride", "pause"]:
		out.merge(_fields_of(ride.get(part), part + "."))
	return out


func _fields_of(o: Object, prefix: String) -> Dictionary:
	var out := {}
	for p in o.get_script().get_script_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var v: Variant = o.get(p.name)
			if typeof(v) == TYPE_OBJECT and is_instance_valid(v) and v is RefCounted:  # by its id: a reference held here would outlive the test's coroutine at exit
				v = "%s#%d" % [v.get_class(), v.get_instance_id()]
			out[prefix + p.name] = v.duplicate(true) if v is Array or v is Dictionary else v
	return out


## Back at the menu after a mode: every field as it was after a plain run, but MENU_KEEPS.
func _left_as_it_was(ride: Node, was: Dictionary, after: String) -> bool:
	var now := _fields(ride)
	var left := []
	var kept := []
	for k in was:
		var a: Variant = was[k]
		var b: Variant = now[k]
		if typeof(a) != typeof(b) or (a != b and not (a is float and is_nan(a) and is_nan(b))):
			if k in MENU_KEEPS:
				kept.append(k)
			else:
				left.append("%s (%s, was %s)" % [k, str(b).left(40), str(a).left(40)])
	return _check("the menu after %s: every field as after a plain run but %s; left %s" % [after, kept, left], left.is_empty())


## A stage finished with boost while the others ride, restarted from the pause and ridden clean: its place
## and medal go by the clean ride, not the one restarted (the state-machine audit, I1).
func _restart_while_waiting(ride: Node) -> bool:
	var cross: Dictionary = ride.events_data.events.filter(func(e): return e.format == "cross" and ride.course_named(e.get("course", "")) != null)[0]
	var panel: Control = ride.pause.panel
	ride.start_event(cross)
	while ride.state == ride.State.COUNT:
		await physics_frame
	ride.scoring.boost.used = true
	ride.respawn(ride.course.length - 1.0)
	for i in 3:
		await physics_frame
	var waited: bool = ride.state == ride.State.DONE and ride.result_state == ride.Result.WAITING
	await _tap(KEY_ESCAPE)
	(panel.find_child("Restart", true, false) as Button).pressed.emit()
	await physics_frame
	while ride.state == ride.State.COUNT:
		await physics_frame
	ride.respawn(ride.course.length - 1.0)
	for i in 3:
		await physics_frame
	for o in ride.others:
		o.done = true
	for i in 3:
		await physics_frame
	var used: Array = ride.event_used()
	var ok := _check("a stage finished boosted, restarted while the others rode and ridden clean counts clean: %s" % [used],
			waited and ride.result_state == ride.Result.READY_NEXT and not Bests.BOOST in used)
	ride.show_menu()
	await physics_frame
	return ok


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


## A landing as rider.gd reports it.
static func _landing(tricks: Array, result := "clean", spin := 0.0, flip := 0.0, grabs := []) -> Dictionary:
	return {"t": 0.0, "pos": Vector3.ZERO, "air_s": 1.0, "efh": 1.0, "v_perp": 4.4, "speed": 10.0, "result": result, "why": "",
			"tilt_deg": 0.0, "yaw_deg": 0.0, "switch": false, "spin_deg": spin, "flip_deg": flip, "grabs": grabs, "tricks": tricks}


## Waits out the count and holds the rider where it stands on the snow, so only the script's tricks count. The hold is
## the pause's, standing in for the test's: it lasts through the run's end, as the pause would, and is let go before the
## next count's GO, so the rider rides that frame as a run's start has it ride (_let_go()).
func _riding_still(ride: Node) -> void:
	_let_go(ride)
	while ride.state == ride.State.COUNT:
		await physics_frame
	ride.hold_rider(ride.Hold.PAUSE, true)
	ride.rider.on_snow = true


## Lets go the hold _riding_still() took.
func _let_go(ride: Node) -> void:
	ride.hold_rider(ride.Hold.PAUSE, false)


## A scripted trick sequence, on the rider's own signals, with a fixed score: 360 + Safety held 0.5 s
## (1,000 + 500 + 500) clean and a Backflip (2,000) landed hard, 75 %, chain to 3,500 x2, banked after
## COMBO_S on the snow; a 720 is lost to a crash; a 10 m grind (500 + 1,000) is banked by the finish.
func _trick_run(ride: Node) -> bool:
	print("Trick run")
	var ok := true
	var c = ride.courses[0]
	var row: Node = ride.picker.menu_list.get_child(0)
	var button := row.get_node_or_null("Trick") as Button
	ok = _check("each run has a Trick button beside it ('%s')" % (button.text if button else ""),
			button != null and button.text == "Trick" and ride.picker.menu_list.get_child_count() - ride.picker.menu_list.find_children("Bus_*", "Button", false, false).size()
			- ride.picker.menu_list.find_children("Fold_bus_*", "", false, false).size() == ride.courses.size()) and ok
	var time_key: String = ride.timed_ride.best_key(c)
	ride.best.erase(time_key)
	button.pressed.emit()
	await _riding_still(ride)
	ok = _check("Trick run: scored, its HUD no clock ('%s')" % ride.hud.top.text, ride.trick_run and ride.scoring.mode == "trick"
			and not ride.hud.top.text.contains(":0") and ride.hud.top.text.ends_with(": Trick")) and ok
	var r: CharacterBody3D = ride.rider
	r.landed.emit(_landing(["360", "Safety"], "clean", 360.0, 0.0, [{"name": "Safety", "s": 0.5}]))
	var named: Array = Scoring.tricks_of(_landing(["360", "Safety"], "clean", 360.0, 0.0, [{"name": "Safety", "s": 0.5}]))
	ok = _check("each trick named and scored: %s" % [named], named == [{"name": "360", "points": 1000}, {"name": "Safety", "points": 1000}]) and ok
	r.landed.emit(_landing(["Backflip"], "hard", 0.0, -360.0))
	var score = ride.scoring.score
	ok = _check("a chain of 2: %s" % score.line(), score.total == 0 and score.chain == 3500 and score.multiplier() == 2) and ok
	for i in int(Scoring.COMBO_S * Engine.physics_ticks_per_second) + 2:
		await physics_frame
	ok = _check("banked after %.0f s on the snow, times its links: %d" % [Scoring.COMBO_S, score.total], score.total == 7000 and score.links == 0) and ok
	r.landed.emit(_landing(["720"], "clean", 720.0))
	r.landed.emit(_landing(["Backflip"], "crash", 0.0, -180.0))  # a crash pays nothing ...
	r.crashed.emit({"t": 0.0, "pos": Vector3.ZERO, "why": "tilted", "efh": 1.0})  # ... and loses the chain
	ok = _check("a crash loses the chain: %d, %d lost" % [score.total, score.lost], score.total == 7000 and score.chain == 0 and score.lost == 1) and ok
	r.grinded.emit({"t": 0.0, "pos": Vector3.ZERO, "length_m": 10.0, "end": "end", "spot_id": 0, "kind": "rail", "spot_name": "", "s": 1.0, "v_in": 8.0, "v_out": 7.0})
	r.wall_rode.emit({"t": 0.0, "s": 1.0, "name": "Wallride", "side": 1, "speed": 12.0, "into": 2.0, "distance_m": 8.0, "height_m": 2.0, "collider": "", "why": "floor"})
	r.manualled.emit({"t": 0.0, "pos": Vector3.ZERO, "s": 2.0, "name": "Manual", "lost": false})
	ok = _check("a grind, wall ride and manual chain too: %s" % score.line(), score.chain == 1500 + 1500 + 1500 and score.multiplier() == 3) and ok
	ride.finish()
	ok = _check("the finish banks the open chain: 7,000 + 4,500 x3 = %s ('%s')" % [Scoring.comma(score.total), ride.hud.middle.text.replace("\n", " | ")],
			score.total == 20500 and ride.hud.middle.text.contains("20,500 points") and ride.hud.middle.text.contains("best!")) and ok
	var key := Scoring.best_key(time_key)
	ok = _check("best score beside the best time, the time untouched", int(ride.best.get(key, 0)) == 20500 and not ride.best.has(time_key)) and ok
	var short: Dictionary = Scoring.medals_for(100.0)
	ok = _check("a km of run is Garibaldi's thresholds, a short run a quarter of them: %s, %s" % [Scoring.medals_for(1000.0), short],
			Scoring.medals_for(1000.0) == {"gold": 55000.0, "silver": 40000.0, "bronze": 25000.0} and short.gold == 13800.0) and ok
	# As best times persist: out to the file and back, and a worse run keeps it.
	ride.best = {}
	ride.timed_ride.load_best()
	ok = _check("best score read back from the file: %s" % ride.best, int(ride.best.get(key, 0)) == 20500) and ok
	ride.next_run()  # Enter: again, still the Trick variant
	await _riding_still(ride)
	ok = _check("Enter rides the Trick variant again, from nothing", ride.trick_run and ride.scoring.score.total == 0) and ok
	ride.finish()
	ride.timed_ride.load_best()
	ok = _check("a worse run leaves it", int(ride.best.get(key, 0)) == 20500 and ride.hud.middle.text.contains("best 20,500")) and ok
	ride.show_menu()
	await physics_frame
	var shown := ride.picker.menu_list.get_child(0).get_node("Trick") as Button
	ok = _check("the menu shows it ('%s')" % shown.text, shown.text.contains("best 20,500") and not ride.trick_run) and ok
	return ok


## The chain's clock stops in a manual as it does in the air and on a wall (the owner's call, I2): a 360, a manual held
## 4 s and a 360 are one chain of three, (1,000 + 2,500 + 1,000) x3, and so are a 360, 4 s on a wall and a 360. The
## rider is held still and set as rider.gd sets it: a manual on the snow once it has run MANUAL_MIN_S, a wall ride off it.
## The wall's half passed before I2 too, since rider.gd keeps on_snow false on a wall; it stays to keep it so.
func _chain_clock(ride: Node) -> bool:
	print("The chain's clock")
	var ok := true
	var r: CharacterBody3D = ride.rider
	for what in ["manual", "wall ride"]:
		ride.timed_ride.start_trick(ride.courses[0])
		ride.count = 0.0
		await _riding_still(ride)
		var score = ride.scoring.score
		r.landed.emit(_landing(["360"], "clean", 360.0))
		if what == "manual":
			r._manual = true
			r._manual_t = r.clock - Rider.MANUAL_MIN_S
		else:
			r.on_snow = false
			r.wall_riding = true
		for i in 4 * Engine.physics_ticks_per_second:
			await physics_frame
		var paid := 0
		if what == "manual":
			r._manual = false
			r.manualled.emit({"t": 0.0, "pos": Vector3.ZERO, "s": 4.0, "name": "Manual", "lost": false})
			paid = 2500
		else:
			r.wall_riding = false
			r.on_snow = true
			r.wall_rode.emit({"t": 0.0, "s": 4.0, "name": "Wallride", "side": 1, "speed": 12.0, "into": 2.0, "distance_m": 8.0,
					"height_m": 2.0, "collider": "", "why": "floor"})
			paid = 1500
		r.landed.emit(_landing(["360"], "clean", 360.0))
		ok = _check("a 360, a %s of 4 s and a 360: one chain of three, nothing banked yet (%s)" % [what, score.line()],
				score.total == 0 and score.links == 3 and score.chain == 2000 + paid) and ok
		for i in int(Scoring.COMBO_S * Engine.physics_ticks_per_second) + 2:
			await physics_frame
		ok = _check("  banked after %.0f s on the snow, times three: %s" % [Scoring.COMBO_S, Scoring.comma(score.total)],
				score.total == (2000 + paid) * 3 and score.links == 0) and ok
	ride.show_menu()
	await physics_frame
	return ok


## A Trick run crossed in the air waits for the landing (the owner's call, I2): the landing's trick goes in the total, a
## crash after the line loses the chain, a run that crosses on the snow is in at the line as before, and one that
## doesn't come down is in after FINISH_WAIT_S, a landing after that paying nothing. Each crosses with a 360's chain
## open, the rider held still at the line.
func _finish_waits(ride: Node) -> bool:
	print("A Trick run's finish")
	var ok := true
	var r: CharacterBody3D = ride.rider
	var c = ride.courses[0]
	var at_line := func(on_snow: bool) -> void:
		ride.timed_ride.start_trick(c)
		ride.count = 0.0
		await _riding_still(ride)
		r.landed.emit(_landing(["360"], "clean", 360.0))
		r.global_position = c.start_at(c.length - 1.0)
		ride.s = c.length - 1.0
		r.on_snow = on_snow
		for i in 30:
			await physics_frame
	await at_line.call(false)
	var score = ride.scoring.score
	ok = _check("crossed in the air: still riding, the chain open (%s)" % score.line(), ride.state == ride.State.RIDE
			and score.links == 1 and score.total == 0) and ok
	r.landed.emit(_landing(["Backflip"], "clean", 0.0, -360.0))
	r.on_snow = true
	await physics_frame
	await physics_frame
	ok = _check("  landed past it: in, the Backflip in the total, (1,000 + 2,000) x2 = %s ('%s')" % [Scoring.comma(score.total),
			ride.hud.middle.text.get_slice("\n", 1)], ride.state == ride.State.DONE and score.total == 6000
			and ride.hud.middle.text.contains("6,000 points")) and ok
	await at_line.call(false)
	score = ride.scoring.score
	r.landed.emit(_landing(["Backflip"], "crash", 0.0, -180.0))
	r.crashed.emit({"t": 0.0, "pos": Vector3.ZERO, "why": "tilted", "efh": 1.0})
	r.fallen = true
	r.on_snow = true
	await physics_frame
	await physics_frame
	ok = _check("  crashed past it: in, the chain lost, nothing banked (%d, %d lost)" % [score.total, score.lost],
			ride.state == ride.State.DONE and score.total == 0 and score.lost == 1) and ok
	await at_line.call(true)
	score = ride.scoring.score
	ok = _check("crossed on the snow: in at the line, the chain banked (%d)" % score.total, ride.state == ride.State.DONE
			and score.total == 1000) and ok
	await at_line.call(false)
	score = ride.scoring.score
	var waited := 0
	while ride.state == ride.State.RIDE and waited < 10 * Engine.physics_ticks_per_second:
		await physics_frame
		waited += 1
	ok = _check("never down: in %.2f s after the line, the chain banked (%d)" % [(30.0 + waited) / Engine.physics_ticks_per_second, score.total],
			ride.state == ride.State.DONE and score.total == 1000
			and absf((30.0 + waited) / Engine.physics_ticks_per_second - ride.timed_ride.FINISH_WAIT_S) < 0.05) and ok
	r.landed.emit(_landing(["Backflip"], "clean", 0.0, -360.0))
	ok = _check("  a landing after that pays nothing and opens no chain ('%s')" % ride.hud.trick_text, score.total == 1000
			and score.links == 0 and not ride.hud.trick_text.contains("+")) and ok
	ride.show_menu()
	await physics_frame
	return ok


## The boost as specified: a landing's points fill the meter, 4,000 to full; held, it spends in 5 s as
## BOOST_THRUST on the rider while it is tucked on the snow, and not in the air; empty it gives none;
## more tricks fill it again. A Trick run doesn't spend it. test_rider_physics.gd checks the thrust moves it.
func _boost(ride: Node) -> bool:
	print("Boost")
	var ok := true
	var r: CharacterBody3D = ride.rider
	ride.start_run(ride.courses[0])
	await _riding_still(ride)
	r.tuck = true
	Input.action_press("ride_boost")
	var meter = ride.scoring.boost
	ok = _check("a timed run is a race, its meter empty", ride.scoring.mode == "race" and meter.level == 0.0) and ok
	await physics_frame
	await physics_frame
	ok = _check("empty: no thrust, and the run isn't a boosted one", r.boost == 0.0 and not meter.used) and ok
	r.landed.emit(_landing(["720"], "clean", 720.0))  # 2,000 points: half the meter
	ok = _check("a 720 fills half the meter: %.3f" % meter.level, is_equal_approx(meter.level, 0.5)) and ok
	var before: float = meter.level
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	ok = _check("1 s held spends a fifth, %.3f left, at %.1f m/s²" % [meter.level, r.boost],
			absf(before - meter.level - 0.2) < 0.01 and r.boost == Scoring.BOOST_THRUST and meter.used) and ok
	r.on_snow = false
	before = meter.level
	await physics_frame
	await physics_frame
	ok = _check("in the air it doesn't spend", meter.level == before and r.boost == 0.0) and ok
	r.on_snow = true
	r.on_water = true
	await physics_frame
	await physics_frame
	ok = _check("nor planing on water", meter.level == before and r.boost == 0.0) and ok
	r.on_water = false
	for i in 2 * Engine.physics_ticks_per_second:
		await physics_frame
	ok = _check("it runs out and the thrust stops: %.3f, %.1f m/s²" % [meter.level, r.boost], meter.level == 0.0 and r.boost == 0.0) and ok
	r.landed.emit(_landing(["Backflip"], "hard", 0.0, -360.0))  # 1,500 points, landed hard
	ok = _check("a landed Backflip fills it again: %.3f" % meter.level, is_equal_approx(meter.level, 0.375)) and ok
	Input.action_release("ride_boost")
	before = meter.level
	await physics_frame
	await physics_frame
	ok = _check("let go, it stays", meter.level == before and r.boost == 0.0) and ok
	Input.action_press("ride_boost")
	r.tuck = false
	ride.keys.drive(r, 0.0)
	ok = _check("the boost key tucks", r.tuck) and ok
	ride.finish()
	ride.timed_ride.start_trick(ride.courses[0])
	await _riding_still(ride)
	r.tuck = true
	r.landed.emit(_landing(["720"], "clean", 720.0))
	await physics_frame
	await physics_frame
	ok = _check("a Trick run fills but doesn't spend it", ride.scoring.mode == "trick" and ride.scoring.boost.level == 0.5 and r.boost == 0.0) and ok
	Input.action_release("ride_boost")
	ride.show_menu()
	return ok


## Rides courses[0] to its finish in the seconds given, spending a little boost or none.
func _timed(ride: Node, seconds: float, boosted: bool, web := false) -> void:
	ride.start_run(ride.courses[0])
	ride.count = 0.0
	await _riding_still(ride)
	ride.scoring.web_used = web
	if boosted:
		ride.rider.tuck = true
		ride.rider.landed.emit(_landing(["720"], "clean", 720.0))
		Input.action_press("ride_boost")
		await physics_frame
		await physics_frame
		Input.action_release("ride_boost")
	ride.clock = seconds
	ride.finish()


## The run's button in the menu, its no-break spaces read as spaces (run_picker.gd's whole(), task U7).
func _run_button(ride: Node) -> String:
	ride.show_menu()
	await physics_frame
	return _plain(ride.picker.menu_list.get_child(0).get_child(0).text)


## Each run keeps a clean best and an assisted one, both saved and both shown, and neither can displace the other.
## A save with no mark loads as clean, and one S4 marked boosted as assisted. Trick scores and ghosts go the same way.
func _clean_and_assisted(ride: Node) -> bool:
	print("Clean and assisted bests")
	var ok := true
	var key: String = ride.timed_ride.best_key(ride.courses[0])
	var assisted: String = Bests.key_in(key, Bests.ASSISTED)
	ride.best = {}
	await _timed(ride, 90.0, false)
	ok = _check("clean 1:30: the clean best, nothing assisted ('%s')" % ride.hud.middle.text.get_slice("\n", 1),
			ride.best[key] == 90.0 and not ride.best.has(assisted) and ride.hud.middle.text.contains("1:30.00 clean   best!")) and ok
	await _timed(ride, 85.0, true)
	ok = _check("boosted 1:25: the assisted best, the clean one untouched ('%s')" % ride.hud.middle.text.get_slice("\n", 1),
			ride.best[key] == 90.0 and ride.best[assisted] == 85.0 and ride.hud.middle.text.contains("1:25.00 assisted (boost)   best!")) and ok
	ride.best = {}
	ride.timed_ride.load_best()
	var shown: String = await _run_button(ride)
	ok = _check("both read back from the file and on the button ('%s')" % shown, ride.best[key] == 90.0 and ride.best[assisted] == 85.0
			and shown.contains("clean best 1:30.00") and shown.contains("assisted best 1:25.00 (boost)")) and ok
	await _timed(ride, 88.0, false)
	ok = _check("clean 1:28: only the clean best moves ('%s')" % ride.hud.middle.text.get_slice("\n", 1), ride.best[key] == 88.0 and ride.best[assisted] == 85.0
			and ride.hud.middle.text.contains("1:28.00 clean   best by 2.00, was 1:30.00")) and ok
	await _timed(ride, 87.0, true)
	ok = _check("boosted 1:27 beats the clean best and moves neither, against its own ('%s')" % ride.hud.middle.text.get_slice("\n", 1), ride.best[key] == 88.0
			and ride.best[assisted] == 85.0 and ride.hud.middle.text.contains("1:27.00 assisted (boost)   best 1:25.00   +2.00")) and ok
	await _timed(ride, 80.0, false)
	ok = _check("clean 1:20 beats both and moves only the clean best", ride.best[key] == 80.0 and ride.best[assisted] == 85.0) and ok
	await _timed(ride, 70.0, false, true)
	shown = await _run_button(ride)
	ok = _check("a web is an assist too, and the best says which ('%s')" % shown, ride.best[key] == 80.0 and ride.best[assisted] == 70.0
			and shown.contains("clean best 1:20.00") and shown.contains("assisted best 1:10.00 (web)")) and ok
	await _timed(ride, 65.0, true, true)
	shown = await _run_button(ride)
	ok = _check("both at once ('%s')" % shown, shown.contains("assisted best 1:05.00 (boost, web)")) and ok
	# Old saves.
	var file := _saves.path_join(Ride.BEST_FILE)
	_write(file, {key: 100.0})
	ride.best = {}
	ride.timed_ride.load_best()
	shown = await _run_button(ride)
	ok = _check("a save with no mark loads as clean ('%s')" % shown, ride.best[key] == 100.0 and shown.contains("clean best 1:40.00") and not shown.contains("assisted")) and ok
	_write(file, {key: 100.0, Bests.OLD_BOOSTED_PREFIX + key: true})
	ride.best = {}
	ride.timed_ride.load_best()
	shown = await _run_button(ride)
	ok = _check("one S4 marked boosted loads as assisted, with no clean best ('%s')" % shown, not ride.best.has(key) and ride.best[assisted] == 100.0
			and not ride.best.has(Bests.OLD_BOOSTED_PREFIX + key) and shown.contains("assisted best 1:40.00 (boost)") and not shown.contains("clean best")) and ok
	# A Trick score is the same.
	var trick: String = Scoring.best_key(key)
	var scored := func(points: int, web: bool) -> void:
		ride.timed_ride.start_trick(ride.courses[0])
		ride.count = 0.0
		await _riding_still(ride)
		ride.scoring.web_used = web
		ride.scoring.score.total = points
		ride.finish()
	await scored.call(5000, true)
	await scored.call(3000, false)
	ok = _check("Trick scores keep both: 5,000 assisted, 3,000 clean ('%s')" % ride.hud.middle.text.get_slice("\n", 1), ride.best[trick] == 3000
			and ride.best[Bests.key_in(trick, Bests.ASSISTED)] == 5000) and ok
	ride.show_menu()
	await physics_frame
	var trick_button: String = ride.picker.menu_list.get_child(0).get_child(1).text
	ok = _check("and on the Trick button ('%s')" % trick_button, trick_button.contains("clean best 3,000") and trick_button.contains("assisted best 5,000")) and ok
	return await _ghosts_by_category(ride) and ok


## A run races the clean ghost until it uses an assist, then the assisted one, and each keeps its own file.
func _ghosts_by_category(ride: Node) -> bool:
	var c = ride.courses[0]
	var keeper = Ghost.Keeper.new(ride.get_parent(), _saves.path_join("ghost_categories"))
	var r: CharacterBody3D = ride.rider
	var a_ride := func(seconds: float, assisted: bool) -> bool:
		keeper.begin("the run", "ski", c)
		if assisted:
			keeper.assisted()
		keeper.tick(r, 1.0, 1.0 / 60.0)
		keeper.tick(r, 2.0, 1.0 / 60.0)
		return keeper.finish(seconds, true)
	var ok := _check("a clean ride kept as the clean ghost", a_ride.call(90.0, false))
	ok = _check("an assisted one kept beside it, faster, with the clean one left", a_ride.call(85.0, true)
			and Ghost.Track.read(keeper.path_of("the run")).time_s == 90.0
			and Ghost.Track.read(keeper.path_of("the run", Bests.ASSISTED)).time_s == 85.0) and ok
	ok = _check("a slower assisted ride displaces neither, though it beats the clean one", not a_ride.call(87.0, true)
			and Ghost.Track.read(keeper.path_of("the run")).time_s == 90.0) and ok
	ok = _check("a clean ride beats only the clean ghost", a_ride.call(89.0, false)
			and Ghost.Track.read(keeper.path_of("the run")).time_s == 89.0 and Ghost.Track.read(keeper.path_of("the run", Bests.ASSISTED)).time_s == 85.0) and ok
	keeper.begin("the run", "ski", c)
	ok = _check("a run starts against the clean ghost (%.0f s)" % keeper.best.time_s, keeper.best.time_s == 89.0) and ok
	keeper.assisted()
	ok = _check("and races the assisted one from its first assist (%.0f s)" % keeper.best.time_s, keeper.best.time_s == 85.0) and ok
	keeper.stop()
	await _timed(ride, 95.0, true)
	return _check("on a run, the boost turns the ride's ghost to the assisted one", ride.ghosts.category == Bests.ASSISTED) and ok


func _write(path: String, d: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()


func _skins(ride: Node) -> bool:
	ride.pick_rider("splitboard")
	var picker: Node = ride.picker.find_child("RiderPicker", true, false)
	var ok := _check("splitboard picked: on the menu, its T shown", ride.rider.profile.kind == "splitboard"
			and picker.get_node("Rider_splitboard").button_pressed and ride.hud.trick_keys_text().contains("T skins"))
	ride.start_run(ride.courses[0])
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
	ok = _check("the HUD says so (%s)" % ride.hud.trick.text, ride.hud.trick.text == "Changing over") and ok
	for i in int(change_s * Engine.physics_ticks_per_second) + 2:
		await physics_frame
	ok = _check("on skins after %.0f s, the pick still the splitboard" % change_s, ride.rider.on_skins()
			and ride.profile == board and ride.hud.trick.text.begins_with("On skins")) and ok
	ride.toggle_autopilot()
	ok = _check("no autopilot on skins", ride.autopilot == null) and ok
	ride.respawn(ride.checkpoint)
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
	ok = _check("tour_from(): placed there on skins", ride.free_ride_mode.tour_from(at, Vector3.FORWARD) and ride.rider.on_skins()
			and ride.rider.global_position == at) and ok
	ride.pick_rider("snowboard")
	ok = _check("tour_from() on a solid board: placed, riding", not ride.free_ride_mode.tour_from(at, Vector3.FORWARD) and not ride.rider.on_skins()) and ok
	ride.rider.velocity = Vector3.ZERO
	for i in 30:
		await physics_frame
	var refused: bool = not ride.change_over()
	ok = _check("a solid board refuses T (%s)" % ride.hud.trick_text, refused and ride.hud.trick_text.ends_with("no skins")) and ok
	ride.pick_rider("splitboard")
	ride.respawn(400.0)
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
	ride.show_menu()
	return ok


## The web on the keys path, at a wall put 30 m ahead and 20 m up of wherever the run starts.
func _web_key(scene: Node3D, ride: Node) -> bool:
	var r: CharacterBody3D = ride.rider
	var wall := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 30.0, 1.0)
	cs.shape = box
	wall.add_child(cs)
	scene.add_child(wall)
	wall.global_position = r.global_position + r.heading * 30.0 + Vector3.UP * 25.0
	wall.look_at(wall.global_position + r.heading, Vector3.UP)
	var view: Node = scene.get_node_or_null("Web")
	for i in 12:  # a sweep of the cone takes 8 frames
		await physics_frame
	var ok := _check("the dot marks where a web would stick", view != null and view._dot.visible and not view._line.visible)
	Input.action_press("ride_web")
	for i in 3:
		await physics_frame
	ok = _check("the key: a web to the wall, its line, the HUD's %s" % ride.hud.trick.text, r.web and r.rope != null and view._line.visible and not view._dot.visible
			and ride.hud.trick.text.begins_with("Web")) and ok
	Input.action_release("ride_web")
	for i in 3:
		await physics_frame
	ok = _check("let go: off it, the line gone, one swing kept", r.rope == null and not view._line.visible and r.swings.size() == 1) and ok
	# Held as a run ends or the autopilot takes over: nothing else would ever let it go.
	Input.action_press("ride_web")
	for i in 3:
		await physics_frame
	var held: bool = r.rope != null
	r.driver = null
	for i in 3:
		await physics_frame
	ok = _check("no keys driving: it lets go with the key still down", held and r.rope == null and not r.web) and ok
	r.driver = ride.keys
	Input.action_release("ride_web")
	await physics_frame
	r.swings.clear()
	wall.queue_free()
	await physics_frame
	return ok


func _check(what: String, cond: bool) -> bool:
	print("  %s: %s" % [what, "ok" if cond else "FAIL"])
	return cond


## A run picker row's text as it reads: the picker keeps each count on one line with no-break spaces (run_picker.gd's
## whole(), task U7).
static func _plain(text: String) -> String:
	return text.replace("\u00a0", " ")
