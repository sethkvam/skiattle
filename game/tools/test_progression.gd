# Headless check of the career's goals (task Q2, scripts/goals.gd, events.json's goals block) on a scratch career file:
#   1. the goals' rules with no map: the spot goal in whole numbers ("more than 30 %"), the medals that open the profiles
#      counted once an event whichever way they were won, a freeride score at its gold, a run's time counted on its own map
#      only, every run driven, the peaks opening in order, and Free mode keeping a goal and saying nothing;
#   2. Seattle on a new career: it starts in Career mode, the buses to the three ski areas greyed with the goals that open
#      them, the snowboard, the snowskate and the splitboard greyed with the medal that opens each, the heli shut, and at
#      a closed bus's stop B offers nothing;
#   3. the spot book's goal: the reach rule's count from the map's spots, read at the menu and after the physics has run,
#      no more spots asked for than it finds, and the rule turning away made spots in Elliott Bay and inside a building and
#      taking one on the High Point run;
#   4. a scripted gold in the Admiral Way cross, every stage ridden to its result with the rivals taken off the course: the
#      results line says the snowboard is open, and the board opens alone;
#   5. the spot book's goal met over the menu: a secret building found and one spot short, then the last spot's find: the
#      HUD says so, and the picker opens Stevens Pass's bus and the heli at once;
#   6. a scripted peak race: High Point to the Fauntleroy ferry finished 2 s under the bar with P on for part of it, then 1 s
#      over the bar, open nothing; 1 s under it the results line says the goal is met, and Crystal's and Baker's buses stay
#      closed;
#   7. Free mode opens every bus and rider and the heli; a rider picked there that Career keeps closed goes back to skis in
#      Career and comes back in Free, kept in rider.json all along, and Career closes them again;
#   8. a run on the keys that meets no goal: its time kept for every run's goal, and the career saved.
# With -- --after-restart <dir>, a new process reads it back: Career, Stevens open, Crystal and Baker closed, the board open,
# and that run's time.
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_progression.gd [-- <dir>]
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_progression.gd -- --after-restart <dir>
# Without a folder its files go in a scratch folder (tools/scratch.gd), never the player's.
extends SceneTree

const Scratch = preload("res://tools/scratch.gd")
const Ride = preload("res://scripts/ride.gd")
const Events = preload("res://scripts/events.gd")
const Goals = preload("res://scripts/goals.gd")
const Secrets = preload("res://scripts/secrets.gd")
const SpotBook = preload("res://scripts/spot_book.gd")
const Survival = preload("res://scripts/survival.gd")
const PickerLayout = preload("res://tools/picker_layout.gd")

const PEAK := "High Point to the Fauntleroy ferry"
const DRIVEN := "Admiral to Alki Beach"
const BAY_DEG := 10.0  # Elliott Bay lies 10 deg north of west of the origin, 900 m to 4 km out (test_puget_sound.gd)
const SKI_AREAS := ["stevens", "crystal", "baker"]
const CLOSED_RIDERS := ["snowboard", "snowskate", "splitboard"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var args := Array(OS.get_cmdline_user_args())
	var restart := args.has("--after-restart")
	args.erase("--after-restart")
	var ok := true
	if restart:
		Ride.save_dir = args[0]
		ok = await _after_restart()
	else:
		if args.is_empty():
			Scratch.saves(true)
		else:
			DirAccess.make_dir_recursive_absolute(args[0])
			for f in DirAccess.get_files_at(args[0]):
				DirAccess.remove_absolute(args[0].path_join(f))
			Ride.save_dir = args[0]
		ok = _rules()
		print("  rules in %.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0))
		ok = await _career() and ok
	print("progression: %s in %.1fs" % ["PASS" if ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if ok else 1)


## The goals' rules on made careers, with no map.
func _rules() -> bool:
	print("the rules")
	var data := Events.load_file()
	var ok := _check("more than 30 %%: 1,310 reachable asks for %d, 10 for %d, 0 for %d" % [Goals.Progression.spots_needed(1310, 30),
			Goals.Progression.spots_needed(10, 30), Goals.Progression.spots_needed(0, 30)],
			Goals.Progression.spots_needed(1310, 30) == 394 and Goals.Progression.spots_needed(10, 30) == 4 and Goals.Progression.spots_needed(0, 30) == 1)
	var medals := {"admiral_cross": "gold", "assisted: admiral_cross": "silver", "assisted how: admiral_cross": ["web"],
			"assisted: lumen_big_air": "bronze", "assisted how: lumen_big_air": ["boost"]}
	ok = _check("a clean and an assisted medal in one event and an assisted one in another are 2 medals (%d)" % Goals.Progression.medal_count(medals),
			Goals.Progression.medal_count(medals) == 2) and ok
	var dir := OS.get_temp_dir() if OS.get_environment("TMPDIR") == "" else OS.get_environment("TMPDIR")
	var path := dir.path_join("skiattle_q2_rules_%d.json" % OS.get_process_id())
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	var c = Events.Career.new(path)
	var p = Goals.Progression.new(data)
	p.career = c
	p.profiles = [{"name": "Skis", "kind": "ski"}, {"name": "Snowboard", "kind": "snowboard"}]
	ok = _check("a new career: every map but Seattle closed, the heli shut, the board closed (%s)" % _opened(p),
			p.opened("seattle") and SKI_AREAS.all(func(k: String) -> bool: return not p.opened(k)) and not p.heli_open()
			and not p.profile_open("snowboard") and p.profile_open("ski")) and ok
	c.best["cowboy_freeride"] = {"score": 79.9, "assisted: score": 75.0}
	ok = _check("a freeride at 79.90 under the gold's 80 meets nothing", p.check().is_empty()) and ok
	c.best["cowboy_freeride"]["assisted: score"] = 80.0
	var said: Array = p.check()
	ok = _check("an assisted 80 meets Stevens' goal, and Crystal's bus waits on Stevens' (%s; %s)" % [", ".join(PackedStringArray(said)), _opened(p)],
			c.goals.has("stevens_freeride") and not p.opened("crystal") and said.size() == 1 and said[0].contains("opens once")) and ok
	c.driven["stevens/" + PEAK + " [Snowboard]"] = 600.0
	ok = _check("the peak race's run under the bar, but at Stevens, meets nothing", p.check().is_empty()) and ok
	c.driven["seattle/" + PEAK + " [Snowboard]"] = 600.0
	said = p.check()
	ok = _check("a peak race on the board under the bar meets Seattle's goal, and Stevens' already met opens Crystal (%s)" % _opened(p),
			c.goals.has("seattle_peak_race") and p.opened("stevens") and p.opened("crystal") and not p.opened("baker") and p.heli_open()) and ok
	var runs := [{"name": "A"}, {"name": "B"}]
	p.map = "crystal"
	p.courses = runs
	c.driven["crystal/A"] = 50.0
	c.driven["stevens/B"] = 50.0  # the same name on another map, as Stevens and Crystal share Broadway
	ok = _check("at Crystal one run of two driven, and the other only at Stevens, meets nothing", p.check().is_empty()) and ok
	c.driven["crystal/B [Snowboard]"] = 70.0
	said = p.check()
	ok = _check("both driven, one on the board, meets Crystal's goal and opens Baker (%s)" % ", ".join(PackedStringArray(said)),
			c.goals.has("crystal_runs") and p.opened("baker")) and ok
	p.career_mode = false
	ok = _check("Free mode: a closed rider open", p.profile_open("snowboard") and p.map_open("baker") and p.closed_why("baker") == "") and ok
	c.medals["admiral_cross"] = "gold"
	said = p.check()
	ok = _check("Free mode: a medal opens the board in the career file and says nothing (%s)" % ", ".join(PackedStringArray(said)),
			said.is_empty() and c.goals.has("profile_snowboard")) and ok
	c.dirty = false  # a scratch career: never written
	return ok


func _opened(p) -> String:
	return ", ".join(PackedStringArray((["seattle"] + SKI_AREAS).map(func(k: String) -> String: return "%s %s" % [k, "open" if p.opened(k) else "closed"])))


## Seattle on a new career, through the gold and the peak race to Free mode and back.
func _career() -> bool:
	print("Seattle on a new career")
	var scene := await _load()
	var ride: Node = scene.get_node("Ride")
	var maps: Node = get_root().get_node_or_null("Maps")
	var ok := _check("Maps autoload present", maps != null)
	ok = _check("Career mode on a new career: the switch reads Career", ride.progression.career_mode
			and ride.picker.box.get_node("TitleRow/Mode_career").button_pressed) and ok
	ok = _closed(ride, SKI_AREAS, CLOSED_RIDERS, false) and ok
	ok = await PickerLayout.first_screen(self, ride, _check) and ok
	ok = await _closed_stop(ride, maps) and ok
	ok = await _spot_goal(ride) and ok
	ok = await _gold(ride) and ok
	ok = await _spot_find(ride) and ok
	ok = await _peak_race(ride) and ok
	ok = await _free_and_back(ride) and ok
	ok = await _driven(ride) and ok
	ride.career.flush()
	scene.queue_free()
	await process_frame
	return ok


## The buses and riders closed and open as the goals say: each closed one greyed with its goal, each open one not.
func _closed(ride: Node, buses: Array, riders: Array, heli: bool) -> bool:
	var ok := true
	for r in ride.maps.departures():
		var b: Button = ride.picker.menu_list.get_node("Bus_%s" % r.key)
		var shut: bool = r.key in buses
		ok = _check("  the bus to %s %s%s" % [r.title, "closed: '%s'" % b.text.get_slice("\n", 2).strip_edges() if shut else "open",
				" and greyed" if b.disabled else ""],
				b.disabled == shut and b.text.contains("(closed)") == shut and b.text.contains("goals") == shut) and ok
	var line: Label = ride.picker.find_child("ClosedRiders", true, false)
	for p in ride.profiles:
		var b: Button = ride.picker.find_child("Rider_%s" % p.kind, true, false)
		var shut: bool = p.kind in riders
		ok = _check("  the %s %s" % [p.name.to_lower(), "closed: '%s'" % ride.progression.profile_goal(p.kind) if shut else "open"],
				b.disabled == shut and line.text.contains(p.name.to_lower()) == shut) and ok
	ok = _check("  %s; the heli %s" % [line.text if line.visible else "no rider closed", "open" if heli else "shut"],
			line.visible == not riders.is_empty() and ride.heli_open == heli) and ok
	return ok


## At a closed bus's stop B offers nothing and says why; Free mode offers it.
func _closed_stop(ride: Node, maps: Node) -> bool:
	var route: Dictionary = maps.routes.filter(func(r: Dictionary) -> bool: return r.key == "crystal")[0]
	var stop := Vector3(route.seattle_xz[0], 0.0, route.seattle_xz[1])
	stop.y = ride.terrain.data.get_height(stop)
	var cam := get_root().get_viewport().get_camera_3d()
	cam.global_position = stop + Vector3(3.0, 2.0, 0.0)
	await process_frame
	await process_frame
	var shown: Label = ride.hud.menu_bus_line  # the HUD's line beside the run menu (U6, U7)
	var ok := _check("at the stop for Crystal B offers nothing: '%s'" % shown.text, maps.nearby.is_empty()
			and maps.nearby_closed.has(route) and shown.is_visible_in_tree() and shown.text.contains("opens with a goal"))
	maps.board(route)
	ok = _check("  and boarding it from the menu's call goes nowhere", maps._loading == "" and not maps._screen.visible) and ok
	cam.global_position += Vector3(0.0, 0.0, 500.0)
	await process_frame
	return ok


## The spot book's goal: the rule's count from the map, the same at the menu as after the physics has run, no more asked
## for than it finds, and the rule on made spots.
func _spot_goal(ride: Node) -> bool:
	print("the spot book's goal")
	var book = ride.spot_book
	var world = ride.progression.world
	var g: Dictionary = ride.progression.rows()[0].goals.filter(func(x: Dictionary) -> bool: return x.kind == "spots")[0]
	var at_menu: int = book.reachable_count(world)
	for i in 30:
		await physics_frame
	var t0 := Time.get_ticks_usec()
	var out := {"water": 0, "roof": 0, "band": 0, "no ground": 0}
	var now := 0
	for spot: Dictionary in book.spots:
		if SpotBook.reachable(spot, world):
			now += 1
		else:
			var a: Vector3 = spot.lines[0][0]
			var h: float = world.height(a.x, a.z)
			out["no ground" if is_nan(h) else ["band", "water", "roof"][world.spot(a.x, h, a.z)]] += 1
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	var need: int = Goals.Progression.spots_needed(at_menu, int(g.share_pct))
	var ok := _check("the rule finds %d of the book's %d spots reachable at the menu and %d after 30 physics frames (%.1f ms); out, as their line's first point reads: %d over water, %d under a roof, %d out of the height band, %d off the ground"
			% [at_menu, book.total(), now, ms, out.water, out.roof, out.band, out["no ground"]], at_menu == now and at_menu > 0 and at_menu <= book.total())
	ok = _check("the goal asks for more than %d %%: %d of the %d the rule finds" % [g.share_pct, need, at_menu], need <= at_menu and need * 100 > at_menu * int(g.share_pct)) and ok
	ok = _check("  and the picker's goal line says so: '%s'" % ride.progression.goal_text(g), ride.progression.goal_text(g).contains("%d reachable" % at_menu)
			or ride.progression.goal_text(g).contains(_comma(at_menu))) and ok
	var bay := Vector3(-cos(deg_to_rad(BAY_DEG)), 0.0, -sin(deg_to_rad(BAY_DEG))) * 1000.0
	var bay_h: float = world.height(bay.x, bay.z)
	var building: Array = ride.maps.routes[0].seattle_xz
	var roof_h: float = world.height(building[0], building[1])
	var run_start: Vector3 = ride.course_named(PEAK).point_at(0.0) + Vector3.DOWN * 0.5
	var made := func(p: Vector3) -> Dictionary:
		return {"lines": [PackedVector3Array([p, p + Vector3(1.0, 0.0, 0.0)])], "depth": 1.0}
	ok = _check("a made rail in Elliott Bay 1 km out (spot() %d) out of reach, one in %s's building (spot() %d) out of reach, one on %s's start in reach"
			% [world.spot(bay.x, bay_h, bay.z), ride.maps.routes[0].seattle_stop, world.spot(building[0], roof_h, building[1]), PEAK],
			world.spot(bay.x, bay_h, bay.z) == 1 and world.spot(building[0], roof_h, building[1]) == 2
			and not SpotBook.reachable(made.call(Vector3(bay.x, bay_h + 1.0, bay.z)), world)
			and not SpotBook.reachable(made.call(Vector3(building[0], roof_h + 1.0, building[1])), world)
			and SpotBook.reachable(made.call(run_start), world)) and ok
	return ok


## The cross's stages ridden to their results, each one in 60 s with the rivals taken off the course: first in every
## heat, so gold. The board opens with it, and only the board.
func _gold(ride: Node) -> bool:
	print("a scripted gold in the Admiral Way cross")
	ride.bracket_seed = 1
	ride.start_event(_event(ride, "admiral_cross"))
	var stages := PackedStringArray()
	while true:
		while ride.state != ride.State.RIDE:
			ride.count = 0.0
			await physics_frame
		await physics_frame
		for o in ride.others:
			ride.race_ride._take_off(o)
		stages.append(ride.race_ride.stage_name())
		ride.clock = 60.0
		ride.finish()
		if ride.result_state != ride.Result.READY_NEXT:
			break
		ride.next_run()
	var text: String = ride.hud.middle.text
	var ok := _check("%d stages (%s): %s, the results line '%s'" % [stages.size(), ", ".join(stages), ride.career.best_medal("admiral_cross"),
			text.replace("\n", " / ")], ride.result_state == ride.Result.OVER and ride.career.best_medal("admiral_cross") == "gold"
			and text.contains("The snowboard is open") and text.get_slice("\n", text.get_slice_count("\n") - 1).begins_with("Enter:"))
	ride.show_menu()
	await process_frame
	ok = _closed(ride, SKI_AREAS, ["snowskate", "splitboard"], false) and ok
	return ok


## The spot book's goal met by a find over the menu, as the free camera can make: a secret building found, in the file
## scripts/secrets.gd keeps them in, and all but one of the spots the goal asks for, then the last one's find.
func _spot_find(ride: Node) -> bool:
	print("the spot book's goal met over the menu")
	var book = ride.spot_book
	var g: Dictionary = ride.progression.rows()[0].goals.filter(func(x: Dictionary) -> bool: return x.kind == "spots")[0]
	var need: int = Goals.Progression.spots_needed(book.reachable_count(ride.progression.world), int(g.share_pct))
	var f := FileAccess.open(Secrets.save_path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"found": {"central_library": {"unix": 1}}}))
	f.close()
	for spot: Dictionary in book.spots.slice(0, need - 1):
		ride.career.found[spot.key] = {"t": 1, "how": "pass"}
	ride.goals_on_find()
	var ok := _check("%d of %d spots and a secret building: not yet" % [need - 1, need], not ride.career.goals.has("seattle_spots")
			and ride.picker.menu_list.get_node("Bus_stevens").disabled)
	book._find(book.spots[need - 1], "pass")
	await process_frame
	ok = _check("the %dth found over the menu: the HUD says '%s'" % [need, ride.hud.trick_text.replace("\n", " / ")],
			ride.career.goals.has("seattle_spots") and ride.hud.trick_text.contains("Goal met") and ride.hud.trick_text.contains("Stevens Pass")) and ok
	ok = _closed(ride, ["crystal", "baker"], ["snowskate", "splitboard"], true) and ok
	return ok


## The peak race's run finished under the bar with P on for some of it, then over the bar and under it on the keys.
func _peak_race(ride: Node) -> bool:
	print("a scripted peak race")
	var g: Dictionary = ride.progression.rows()[0].goals.filter(func(x: Dictionary) -> bool: return x.kind == "time")[0]
	var bar := float(g.under_s)
	var ok := true
	for run in [[bar - 2.0, true], [bar + 1.0, false], [bar - 1.0, false]]:
		ride.start_run(ride.course_named(PEAK))
		while ride.state != ride.State.RIDE:
			ride.count = 0.0
			await physics_frame
		await physics_frame
		if run[1]:  # P on, and off again
			ride.toggle_autopilot()
			await physics_frame
			ride.toggle_autopilot()
		ride.clock = run[0]
		ride.finish()
		var text: String = ride.hud.middle.text
		var met: bool = run[0] < bar and not run[1]
		ok = _check("%s in %.2f s against the bar's %.2f%s: '%s'" % [PEAK, run[0], bar, ", P on for some of it" if run[1] else "",
				text.replace("\n", " / ")], text.contains("Goal met") == met and text.contains("The bus to Stevens Pass is open") == met
				and ride.career.goals.has("seattle_peak_race") == met and text.contains("P was on: no goal counts this time") == run[1]) and ok
	ok = _check("  the best time kept is the one P helped with (%.2f s), as best times have always been" % ride.best.get(PEAK, INF),
			absf(ride.best.get(PEAK, INF) - (bar - 2.0)) < 0.01) and ok
	ride.show_menu()
	await process_frame
	ok = _closed(ride, ["crystal", "baker"], ["snowskate", "splitboard"], true) and ok
	return ok


## Free mode opens everything; the snowskate picked there; Career closes it again and puts the rider back on skis.
func _free_and_back(ride: Node) -> bool:
	print("Free mode, and back to Career")
	ride.picker.box.get_node("TitleRow/Mode_free").pressed.emit()
	await process_frame
	var ok := _check("Free: saved with the rider pick (%s)" % _rider_file(), not ride.progression.career_mode and _rider_file().get("mode") == Goals.FREE)
	ok = _closed(ride, [], [], true) and ok
	ride.pick_rider("snowskate")
	ok = _check("  the snowskate picked", ride.profile.kind == "snowskate") and ok
	ride.picker.box.get_node("TitleRow/Mode_career").pressed.emit()
	await process_frame
	ok = _check("Career again: the rider on skis, the snowskate kept as the pick (%s)" % _rider_file(), ride.progression.career_mode
			and ride.profile.kind == "ski" and _rider_file().get("mode") == Goals.CAREER and _rider_file().get("kind") == "snowskate") and ok
	ok = _closed(ride, ["crystal", "baker"], ["snowskate", "splitboard"], true) and ok
	ride.picker.box.get_node("TitleRow/Mode_free").pressed.emit()
	await process_frame
	ok = _check("  Free again: back on the snowskate", ride.profile.kind == "snowskate") and ok
	ride.picker.box.get_node("TitleRow/Mode_career").pressed.emit()
	await process_frame
	ride.pick_rider("snowboard")
	return _check("  the snowboard picked, open in Career", ride.profile.kind == "snowboard") and ok


## A run on the keys that meets no goal still goes in the career file, for every run's goal: asked to be saved, read back by
## the new process.
func _driven(ride: Node) -> bool:
	print("a run on the keys that meets no goal")
	ride.career.flush()
	ride.start_run(ride.course_named(DRIVEN))
	while ride.state != ride.State.RIDE:
		ride.count = 0.0
		await physics_frame
	await physics_frame
	ride.clock = 300.0
	ride.finish()
	var key := "seattle/%s [%s]" % [DRIVEN, ride.profile.name]
	var ok := _check("%s on the %s in 300 s: kept as %s and the career saved (%s)" % [DRIVEN, ride.profile.name.to_lower(), key,
			ride.career.driven.get(key, INF)], ride.career.driven.get(key, INF) == 300.0 and ride.career.dirty
			and not ride.hud.middle.text.contains("Goal met"))
	ride.show_menu()
	await process_frame
	return ok


## A new process on the same files: everything read back from disk.
func _after_restart() -> bool:
	print("after a restart, in %s" % Ride.save_dir)
	var scene := await _load()
	var ride: Node = scene.get_node("Ride")
	var ok := _check("Career mode, the snowboard picked, the gold and the peak race's goal read back (%s)" % str(ride.career.goals.keys()),
			ride.progression.career_mode and ride.profile.kind == "snowboard" and ride.career.best_medal("admiral_cross") == "gold"
			and ride.career.goals.has("seattle_peak_race") and ride.career.goals.has("profile_snowboard"))
	ok = _closed(ride, ["crystal", "baker"], ["snowskate", "splitboard"], true) and ok
	var key := "seattle/%s [Snowboard]" % DRIVEN
	ok = _check("  the run on the keys that met no goal read back (%s)" % ride.career.driven.get(key, INF), ride.career.driven.get(key, INF) == 300.0) and ok
	scene.queue_free()
	await process_frame
	return ok


func _rider_file() -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(Ride.save_dir.path_join(Ride.RIDER_FILE)))
	return d if d is Dictionary else {}


func _load() -> Node3D:
	var t0 := Time.get_ticks_msec()
	var scene: Node3D = load("res://seattle.tscn").instantiate()
	get_root().add_child(scene)
	current_scene = scene  # the Maps autoload finds the ride through it
	for i in 5:
		await physics_frame
	print("  Seattle loaded in %.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0))
	return scene


func _event(ride: Node, id: String) -> Dictionary:
	for e in ride.events_data.events:
		if e.id == id:
			return e
	return {}


func _comma(n: int) -> String:
	var s := str(n)
	return s if n < 1000 else "%s,%s" % [s.left(s.length() - 3), s.right(3)]


func _check(what: String, cond: bool) -> bool:
	print("  %s: %s" % [what, "ok" if cond else "FAIL"])
	return cond
