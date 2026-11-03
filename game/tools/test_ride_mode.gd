# Headless check of the game mode (scripts/ride.gd) in the built scene: the run menu lists the
# runs and the rider picker puts the rider on the snowboard, a run counts down and starts the
# clock, the rider rides it (autopilot), R returns to the last checkpoint, and Esc goes back to
# the menu. Then the scoring (scripts/scoring.gd), with landings scripted on the rider's own signals:
# a Trick run scores a fixed total through a chain, a chain lost to a crash and a chain banked at the
# finish, and keeps its best beside the best time across a reload; the boost meter fills from tricks,
# spends as thrust only tucked on the snow in a race, runs out, and fills again. A best time set with
# boost keeps a mark, in the file and in the menu, that goes with whichever time holds the best.
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_ride_mode.gd
# The best file it writes is in the temp folder, never the player's user://best_times.json.
extends SceneTree

const Ride = preload("res://scripts/ride.gd")
const Scoring = preload("res://scripts/scoring.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var tmp := OS.get_environment("TMPDIR")  # a sandbox may allow only its own
	var best_path := (tmp if tmp != "" else OS.get_temp_dir()).path_join("skiattle_test_best_%d.json" % OS.get_process_id())  # two gates at once don't share it
	Ride.best_path = best_path
	if FileAccess.file_exists(best_path):
		DirAccess.remove_absolute(best_path)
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
	ride.pick_rider("ski")
	ok = await _trick_run(ride) and ok
	ok = await _boost(ride) and ok
	ok = await _boosted_best(ride) and ok
	if FileAccess.file_exists(best_path):
		DirAccess.remove_absolute(best_path)
	print("ride mode: %s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)


## A landing as rider.gd reports it.
static func _landing(tricks: Array, result := "clean", spin := 0.0, flip := 0.0, grabs := []) -> Dictionary:
	return {"t": 0.0, "pos": Vector3.ZERO, "air_s": 1.0, "efh": 1.0, "v_perp": 4.4, "speed": 10.0, "result": result, "why": "",
			"tilt_deg": 0.0, "yaw_deg": 0.0, "switch": false, "spin_deg": spin, "flip_deg": flip, "grabs": grabs, "tricks": tricks}


## Waits out the count and holds the rider where it stands on the snow, so only the script's tricks count.
func _riding_still(ride: Node) -> void:
	while ride.state == ride.State.COUNT:
		await physics_frame
	ride._pause_rider(true)
	ride.rider.on_snow = true


## A scripted trick sequence, on the rider's own signals, with a fixed score: 360 + Safety held 0.5 s
## (1,000 + 500 + 500) clean and a Backflip (2,000) landed hard, 75 %, chain to 3,500 x2, banked after
## COMBO_S on the snow; a 720 is lost to a crash; a 10 m grind (500 + 1,000) is banked by the finish.
func _trick_run(ride: Node) -> bool:
	print("Trick run")
	var ok := true
	var c = ride.courses[0]
	var row: Node = ride._menu_list.get_child(0)
	var button := row.get_node_or_null("Trick") as Button
	ok = _check("each run has a Trick button beside it ('%s')" % (button.text if button else ""),
			button != null and button.text == "Trick" and ride._menu_list.get_child_count() - ride._menu_list.find_children("Bus_*", "Button", false, false).size() == ride.courses.size()) and ok
	var time_key: String = ride._best_key(c)
	ride.best.erase(time_key)
	button.pressed.emit()
	await _riding_still(ride)
	ok = _check("Trick run: scored, its HUD no clock ('%s')" % ride._top.text, ride.trick_run and ride.scoring.mode == "trick"
			and not ride._top.text.contains(":0") and ride._top.text.ends_with(": Trick")) and ok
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
	ride._finish()
	ok = _check("the finish banks the open chain: 7,000 + 4,500 x3 = %s ('%s')" % [Scoring.comma(score.total), ride._middle.text.replace("\n", " | ")],
			score.total == 20500 and ride._middle.text.contains("20,500 points") and ride._middle.text.contains("best!")) and ok
	var key := Scoring.best_key(time_key)
	ok = _check("best score beside the best time, the time untouched", int(ride.best.get(key, 0)) == 20500 and not ride.best.has(time_key)) and ok
	var medals: Dictionary = Scoring.medals_for(c.length)
	ok = _check("medals by the run's %.0f m: %s" % [c.length, medals], medals.gold == roundf(55000.0 * c.length / 1000.0 / 100.0) * 100.0
			and medals.silver < medals.gold and medals.bronze < medals.silver) and ok
	var short: Dictionary = Scoring.medals_for(100.0)
	ok = _check("a km of run is Garibaldi's thresholds, a short run a quarter of them: %s, %s" % [Scoring.medals_for(1000.0), short],
			Scoring.medals_for(1000.0) == {"gold": 55000.0, "silver": 40000.0, "bronze": 25000.0} and short.gold == 13800.0) and ok
	# As best times persist: out to the file and back, and a worse run keeps it.
	ride.best = {}
	ride._load_best()
	ok = _check("best score read back from the file: %s" % ride.best, int(ride.best.get(key, 0)) == 20500) and ok
	ride._next()  # Enter: again, still the Trick variant
	await _riding_still(ride)
	ok = _check("Enter rides the Trick variant again, from nothing", ride.trick_run and ride.scoring.score.total == 0) and ok
	ride._finish()
	ride._load_best()
	ok = _check("a worse run leaves it", int(ride.best.get(key, 0)) == 20500 and ride._middle.text.contains("best 20,500")) and ok
	ride._show_menu()
	await physics_frame
	var shown := ride._menu_list.get_child(0).get_node("Trick") as Button
	ok = _check("the menu shows it ('%s')" % shown.text, shown.text.contains("best 20,500") and not ride.trick_run) and ok
	return ok


## The boost as specified: a landing's points fill the meter, 4,000 to full; held, it spends in 5 s as
## BOOST_THRUST on the rider while it is tucked on the snow, and not in the air; empty it gives none;
## more tricks fill it again. A Trick run doesn't spend it. test_rider_physics.gd checks the thrust moves it.
func _boost(ride: Node) -> bool:
	print("Boost")
	var ok := true
	var r: CharacterBody3D = ride.rider
	ride._start(ride.courses[0])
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
	ride._keys.drive(r, 0.0)
	ok = _check("the boost key tucks", r.tuck) and ok
	ride._finish()
	ride.start_trick(ride.courses[0])
	await _riding_still(ride)
	r.tuck = true
	r.landed.emit(_landing(["720"], "clean", 720.0))
	await physics_frame
	await physics_frame
	ok = _check("a Trick run fills but doesn't spend it", ride.scoring.mode == "trick" and ride.scoring.boost.level == 0.5 and r.boost == 0.0) and ok
	Input.action_release("ride_boost")
	ride._show_menu()
	return ok


## Rides courses[0] to its finish in the seconds given, spending a little boost or none.
func _timed(ride: Node, seconds: float, boosted: bool) -> void:
	ride._start(ride.courses[0])
	ride.count = 0.0
	await _riding_still(ride)
	if boosted:
		ride.rider.tuck = true
		ride.rider.landed.emit(_landing(["720"], "clean", 720.0))
		Input.action_press("ride_boost")
		await physics_frame
		await physics_frame
		Input.action_release("ride_boost")
	ride.clock = seconds
	ride._finish()


## The run's button in the menu.
func _run_button(ride: Node) -> String:
	ride._show_menu()
	await physics_frame
	return ride._menu_list.get_child(0).get_child(0).text


## A best time set with boost keeps a mark, saved with it and shown with it. One best a run: the faster
## wins, boosted or not, and the mark goes with it. A save with no mark loads as unboosted.
func _boosted_best(ride: Node) -> bool:
	print("Boosted best times")
	var ok := true
	var key: String = ride._best_key(ride.courses[0])
	var mark_key: String = Scoring.BOOSTED_PREFIX + key
	ride.best.erase(key)
	await _timed(ride, 90.0, false)
	ok = _check("unboosted 1:30: best, no mark ('%s')" % ride._middle.text.get_slice("\n", 1),
			ride._middle.text.contains("1:30.00   best!") and not ride.best.has(mark_key)) and ok
	await _timed(ride, 85.0, true)
	ok = _check("boosted 1:25 beats it, and says so ('%s')" % ride._middle.text.get_slice("\n", 1),
			ride.best[key] == 85.0 and ride._middle.text.contains("1:25.00 boosted   best!")) and ok
	ride.best = {}
	ride._load_best()
	var shown: String = await _run_button(ride)
	ok = _check("the mark is saved with it and the menu shows it ('%s')" % shown,
			ride.best[key] == 85.0 and ride.best.has(mark_key) and shown.contains("best 1:25.00 boosted")) and ok
	await _timed(ride, 88.0, false)
	ok = _check("unboosted 1:28 is slower: the boosted best stands, marked ('%s')" % ride._middle.text.get_slice("\n", 1),
			ride.best[key] == 85.0 and ride.best.has(mark_key) and ride._middle.text.contains("1:28.00   best 1:25.00 boosted")) and ok
	await _timed(ride, 80.0, false)
	ride.best = {}
	ride._load_best()
	shown = await _run_button(ride)
	ok = _check("unboosted 1:20 beats it, and the mark goes ('%s')" % shown,
			ride.best[key] == 80.0 and not ride.best.has(mark_key) and shown.contains("best 1:20.00") and not shown.contains("boosted")) and ok
	await _timed(ride, 82.0, true)
	ok = _check("boosted 1:22 is slower: marked as its own, the best stays unmarked ('%s')" % ride._middle.text.get_slice("\n", 1),
			ride.best[key] == 80.0 and not ride.best.has(mark_key) and ride._middle.text.contains("1:22.00 boosted   best 1:20.00")
			and not ride._middle.text.contains("1:20.00 boosted")) and ok
	var f := FileAccess.open(Ride.best_path, FileAccess.WRITE)
	f.store_string(JSON.stringify({key: 100.0}))
	f.close()
	ride._load_best()
	shown = await _run_button(ride)
	ok = _check("an old save with no mark loads as unboosted ('%s')" % shown,
			ride.best[key] == 100.0 and shown.contains("best 1:40.00") and not shown.contains("boosted")) and ok
	return ok


func _check(what: String, cond: bool) -> bool:
	print("  %s: %s" % [what, "ok" if cond else "FAIL"])
	return cond
