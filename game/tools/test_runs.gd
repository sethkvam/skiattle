# Rides every hand-picked run, fall line (51_runs.py lays them, task F2) and event course (pipeline/features.py)
# with the autopilot under the game's own physics (Jolt, Terrain3D's collision, the building and landmark
# trimeshes, the streamed tree trunks, the built features), headless:
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_runs.gd [-- <course node> ...]
# A run passes when the rider reaches the finish, never strays more than MAX_OFFSET m from the
# line, never moves slower than 0.6 m/s for STUCK_S s, and never crashes (loses more than CRASH_MS
# against anything steeper than 60°). Also reported: time, top and mean speed, smaller wall hits,
# the longest time in the air, the hardest landing (EFH) and the falls (rider.gd's crashes), which
# the rider gets up from and rides on, for the whole run and for its first START_M m. A city course
# also fails on a fall in its first START_M m or a landing there over Rider.EFH_CLEAN (_report_start).
# With `-- --scene res://resorts/<key>/<key>.tscn` it rides every run of that ski area instead, and
# with `-- --rider snowboard` on the snowboard profile (res://riders/<name>.tres) instead of skis.
# Writes res://ride_test_out.json (a ski area: res://resorts/<key>/ride_test_out.json; another rider:
# ride_test_out_<name>.json beside it); exits 1 if any run fails.
# With `-- --trace <file>` it also writes a full-precision trace to <file> (tools/ride_trace.sh rides them
# all): each run's name, every second's state to 17 digits, a SHA-256 of TRACE_FIELDS on every tick, and
# the run's result without its wall-clock time and before the start check, so its pass is the ride's alone and a
# city run that fails only its start reads true there. Two riders that ride alike write the same bytes.
# A run over water (High Point's Colman Pool) also prints each skim: the speed it meets the water at, the speed it
# leaves at or sinks at, and that against the profile's v_plane (task T5); its results carry them as "skims".
# `--trace-every <ticks>` writes a row that often instead of every second, to find the tick two rides part at.
# `--order` rides the named runs in the order named, a run named twice twice, instead of the map's order
# (tools/ride_order.sh). `--out <file>` writes the results there instead of the fixed path above.
# Each run's results also carry its margin to every limit (_report_margins, task I11), and its line names the closest.
extends SceneTree

const Course = preload("res://scripts/course.gd")
const Rider = preload("res://scripts/rider.gd")
const Autopilot = preload("res://scripts/autopilot.gd")
const Features = preload("res://scripts/features.gd")

const MAX_OFFSET := 12.0
const STUCK_S := 3.0
const ABANDON_S := 10.0
const CRASH_MS := 8.0
const START_M := 50.0  # m from the start the hardest landing and the falls are also reported for
## What a trace folds in each tick: everything of the rider's that the physics reads or a driver sets, but for
## the web's key and rope (web.gd), which no bot holds.
const TRACE_FIELDS := ["global_position", "velocity", "heading", "ground_normal", "on_snow", "on_water", "sunk",
		"air_s", "charge", "clock", "fallen", "fall_s", "wall_riding", "wall_normal", "grinding", "grind_lean",
		"grind_m", "grind_v", "riding_switch", "steer", "tuck", "brake", "jump", "spin", "flip", "grab", "wall_ride",
		"deck_flip", "deck_shove", "_air_yaw", "_air_pitch", "_spot_up", "_down_s", "_touch_v", "_touch_vn",
		"_deck_roll", "_deck_yaw", "_deck_rest_yaw", "_manual", "_slip_s"]
const TRACE_LOGS := ["impacts", "landings", "crashes", "wall_rides", "grinds", "manuals", "slides"]

var _trace: FileAccess = null
var _trace_sha: HashingContext = null
var _trace_every := 0  # ticks between a trace's rows; 0 is one row a second
var _left_start := INF  # the rider's clock when its ride first passed START_M along the line (_ride)
var _skims := []  # each stretch the ride planed on water (_ride), reported after the trace's result (_report_skims)
var _off_at := 0.0  # m along the line where the ride was furthest off it (_ride), for _report_margins
var _stuck_at := 0.0  # m along the line where its longest stuck spell ended (_ride), for _report_margins
var _start_efh_at := 0.0  # m along the line of the first START_M m's hardest landing (_report_start)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	# `-- --scene res://resorts/<key>/<key>.tscn` rides a ski area's runs (kind "piste") instead of Seattle's.
	var args := Array(OS.get_cmdline_user_args())
	var scene_path := "res://seattle.tscn"
	var at := args.find("--scene")
	if at >= 0:
		scene_path = args[at + 1]
		args.remove_at(at + 1)
		args.remove_at(at)
	var rider_name := "ski"
	at = args.find("--rider")
	if at >= 0:
		rider_name = args[at + 1]
		args.remove_at(at + 1)
		args.remove_at(at)
	at = args.find("--trace")
	if at >= 0:
		_trace = FileAccess.open(args[at + 1], FileAccess.WRITE)
		args.remove_at(at + 1)
		args.remove_at(at)
	at = args.find("--trace-every")
	if at >= 0:
		_trace_every = int(args[at + 1])
		args.remove_at(at + 1)
		args.remove_at(at)
	var out_arg := ""
	at = args.find("--out")
	if at >= 0:
		out_arg = args[at + 1]
		args.remove_at(at + 1)
		args.remove_at(at)
	var in_order := args.has("--order")
	args.erase("--order")
	var map := _load(scene_path, rider_name)
	var scene: Node3D = map.scene
	var cam: Camera3D = map.cam
	var rider: CharacterBody3D = map.rider
	var trees: Node = map.trees
	var city := _checks_start(scene_path)
	print("scene loaded in %.1fs; rider: %s" % [(Time.get_ticks_msec() - t0) / 1000.0, rider.profile.name])
	var only := args
	var results := []
	var all_pass := true
	var paths: Array = scene.get_node("Courses").get_children()
	if in_order:
		var all := paths
		paths = only.map(func(n): return _course_named(all, n))
		if paths.has(null):  # a tool script that throws never exits
			printerr("test_runs: --order names a run this map doesn't have: %s" % only[paths.find(null)])
			quit(2)
			return
	for p: Path3D in paths:
		if not String(p.get_meta("kind", "")) in ["hand-picked", "piste", "event", "fall line"] or (not in_order and only.size() > 0 and not String(p.name) in only):
			continue
		var t_run := Time.get_ticks_msec()
		var course = Course.from_path(p)
		var res: Dictionary = await _ride(course, rider, cam, trees, only.size() > 0)
		_trace_end(res)  # before the wall-clock time, the one field that differs between two rides
		res["wall_s"] = (Time.get_ticks_msec() - t_run) / 1000.0
		_report_start(res, course, rider, city)
		_report_margins(res, city)
		res["skims"] = _skims
		results.append(res)
		all_pass = all_pass and res.pass
		var near: Dictionary = res.margins[res.closest]
		print("%-30s %s  %s  %6.1f s  top %4.1f m/s  mean %4.1f  off %4.1f m  stuck %4.1f s  hits %d (worst %.1f m/s)  air %.1f s  EFH %.1f m  falls %d  grinds %d  first %.0f m: EFH %.2f m, falls %d  closest %s %.2f of %.1f (%.0f %%)  [%.1fs]"
				% [res.name, "PASS" if res.pass else "FAIL", res.result, res.time_s, res.top_ms, res.mean_ms,
				res.max_offset_m, res.longest_stuck_s, res.hits.size(), res.worst_hit_ms, res.max_air_s,
				res.worst_efh_m, res.falls.size(), rider.grinds.size(), START_M, res.start_efh_m, res.start_falls,
				res.closest, near.value, near.limit, 100.0 * near.margin / near.limit, res.wall_s])
		if res.has("start_fault"):
			print("    start fails: %s" % res.start_fault)
		for k in res.skims:
			print("    skimmed %.0f-%.0f m: met the water at %.2f m/s, %s %.2f m/s, %.2f m/s %s its v_plane of %.2f"
					% [k.s_in, k.s_out, k.v_in, "sank at" if k.sank else "left it at", k.v_out, absf(k.margin),
					"under" if k.margin < 0.0 else "over", k.v_plane])
		for h in res.hits:
			print("    hit at %.0f m (%.1f s): -%.1f m/s on %s, normal %s" % [h.s, h.t, h.loss, h.collider, h.normal])
		for c in res.falls:
			print("    fell at %.0f m (%.1f s): %s" % [c.s, c.t, c.what])
		for d in res.slides:
			print("    slid out at %.0f m (%.1f s) for %.1f s: pitch %.0f°, %.0f° of it across the plank%s"
					% [d.s_m, d.t, d.s, d.pitch_deg, d.side_deg, ", in a turn" if d.turn else ""])
	var out_name := "ride_test_out.json" if rider_name == "ski" else "ride_test_out_%s.json" % rider_name
	var out_path := out_arg if out_arg != "" else scene_path.get_base_dir().path_join(out_name)
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(results, " "))
	f.close()
	if _trace:
		_trace.store_line("done %d runs" % results.size())
		_trace.close()
	print("%d runs, %s; total %.1fs" % [results.size(), "all pass" if all_pass else "FAILURES",
			(Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if all_pass else 1)


## Whether the map's courses fail on their first START_M m (_report_start): the city's, whose starts a person picks,
## and not a ski area's, whose come from OSM.
static func _checks_start(scene_path: String) -> bool:
	return not scene_path.begins_with("res://resorts/")


## The map with its Ride node taken out, a camera Terrain3D builds its collision round, and the rider on the
## profile res://riders/<rider_name>.tres, which the streamed trunks follow: {scene, terrain, cam, rider, trees}.
func _load(scene_path: String, rider_name: String) -> Dictionary:
	var scene: Node3D = load(scene_path).instantiate()
	var ride := scene.get_node_or_null("Ride")
	if ride:
		scene.remove_child(ride)
		ride.free()
	get_root().add_child(scene)
	var terrain: Terrain3D = scene.get_node("Terrain3D")
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.current = true
	terrain.set_camera(cam)
	var rider: CharacterBody3D = Rider.new()
	rider.profile = load("res://riders/%s.tres" % rider_name)
	scene.add_child(rider)
	var trees := scene.get_node_or_null("TreeCollision")
	if trees:
		trees.target = rider
	return {"scene": scene, "terrain": terrain, "cam": cam, "rider": rider, "trees": trees}


## The course with that node name or title (a title can hold what a node's name can't, as Tye Cliffs/Chutes does), or null.
func _course_named(paths: Array, n: String) -> Path3D:
	for p: Path3D in paths:
		if String(p.name) == n or String(p.get_meta("title", p.name)) == n:
			return p
	return null


## The time a run on a course of length_m m has to finish in: half a second a metre, and two minutes.
static func _time_limit(length_m: float) -> float:
	return length_m / 2.0 + 120.0


## trace: print the rider and autopilot state every simulated second.
func _ride(course, rider: CharacterBody3D, cam: Camera3D, trees: Node, trace := false) -> Dictionary:
	var start: Vector3 = course.point_at(0.0)
	_trace_start(course.name)
	Features.set_course(rider.get_parent(), course.name)
	rider.set_physics_process(false)
	rider.place(start + Vector3.UP * 0.15, course.direction_at(3.0))
	cam.global_position = start + Vector3.UP * 2.0
	if trees:
		trees.fill_now()
	for i in 30:  # Terrain3D builds its collision round the camera over a few frames
		await physics_frame
	var bot = Autopilot.new(course)
	rider.driver = bot
	rider.set_physics_process(true)
	var dt := 1.0 / Engine.physics_ticks_per_second
	var limit: float = _time_limit(course.length)
	var t := 0.0
	var top := 0.0
	var dist_sum := 0.0
	var max_off := 0.0
	var stuck := 0.0
	var longest_stuck := 0.0
	var max_air := 0.0
	var result := "timeout"
	var s := 0.0
	var last := rider.global_position
	var low_y := INF
	for p in course.points:
		low_y = minf(low_y, p.y)
	var tick := 0
	_left_start = INF
	_skims = []
	_off_at = 0.0
	_stuck_at = 0.0
	var was_water := false
	while t < limit:
		await physics_frame
		t += dt
		tick += 1
		_trace_tick(rider, tick)
		cam.global_position = rider.global_position + Vector3.UP * 2.0
		var at: Dictionary = course.locate(rider.global_position, s)
		s = at.s
		if s > START_M and _left_start == INF:
			_left_start = rider.clock
		var spd := rider.velocity.length()
		# A skim: the speed on its first tick on the water, and on the first tick off it, on the deck or sunk. That one is the
		# speed it leaves at: planing drag and the sink check (rider.gd, _slide()) have taken their last tick off it.
		if rider.on_water and not was_water:
			_skims.append({"s_in": s, "v_in": spd, "v_plane": rider.profile.v_plane})
		elif was_water and not rider.on_water:
			_skims.back().merge({"s_out": s, "v_out": spd, "sank": rider.sunk, "margin": spd - rider.profile.v_plane})
		was_water = rider.on_water
		top = maxf(top, spd)
		var moved := rider.global_position.distance_to(last)
		dist_sum += moved
		last = rider.global_position
		if at.dist > max_off:
			_off_at = s
		max_off = maxf(max_off, at.dist)
		max_air = maxf(max_air, rider.air_s)
		stuck = stuck + dt if moved < 0.6 * dt else 0.0  # by how far it moved, not by its velocity
		if stuck > longest_stuck:
			_stuck_at = s
		longest_stuck = maxf(longest_stuck, stuck)
		if trace and tick % Engine.physics_ticks_per_second == 0:
			var touching := ""
			for i in rider.get_slide_collision_count():
				var c: KinematicCollision3D = rider.get_slide_collision(i)
				var who := c.get_collider()
				touching += " %s n(%.2f %.2f %.2f)" % [rider.collider_name(who), c.get_normal().x,
						c.get_normal().y, c.get_normal().z]
			print("  t %5.0f s %6.0f y %6.1f v %5.1f vmax %5.1f snow %s ny %.2f brake %s tuck %s steer %+.2f off %.1f |%s"
					% [t, s, rider.global_position.y, spd, bot.v_max, rider.on_snow, rider.ground_normal.y,
					rider.brake, rider.tuck, rider.steer, at.dist, touching])
		if s >= course.length - 3.0:
			result = "finished"
			break
		if rider.sunk:
			result = "sank at %.0f m" % s
			break
		if stuck > ABANDON_S:
			result = "stuck at %.0f m" % s
			break
		if at.dist > 40.0:
			result = "off course at %.0f m" % s
			break
		if rider.global_position.y < low_y - 30.0:
			result = "fell through at %.0f m" % s
			break
	rider.set_physics_process(false)
	rider.driver = null
	if was_water:  # the ride ended on the water
		_skims.back().merge({"s_out": s, "v_out": rider.velocity.length(), "sank": false,
				"margin": rider.velocity.length() - rider.profile.v_plane})
	var hits := []
	var worst := 0.0
	for h in rider.impacts:
		hits.append({"t": h.t, "s": course.locate(h.pos).s, "loss": h.loss, "collider": h.collider,
				"normal": "(%.2f, %.2f, %.2f)" % [h.normal.x, h.normal.y, h.normal.z],
				"pos": [h.pos.x, h.pos.y, h.pos.z]})
		worst = maxf(worst, h.loss)
	var falls := []
	for c in rider.crashes:
		falls.append({"t": c.t, "s": course.locate(c.pos).s, "why": c.why, "pos": [c.pos.x, c.pos.y, c.pos.z],
				"what": "%.1f m/s into %s" % [c.into, c.collider] if c.why == "wall" else "%s landing, EFH %.1f m" % [c.why, c.efh]})
	var slides := []
	for d in rider.slides:
		slides.append({"t": d.t, "s_m": course.locate(d.pos).s, "s": d.s, "pitch_deg": d.pitch_deg, "side_deg": d.side_deg, "turn": d.turn})
	var worst_efh := 0.0
	for l in rider.landings:
		worst_efh = maxf(worst_efh, l.efh)
	var ok := result == "finished" and max_off <= MAX_OFFSET and longest_stuck < STUCK_S and worst <= CRASH_MS
	return {"name": course.name, "pass": ok, "result": result, "time_s": t, "length_m": course.length,
			"end": [rider.global_position.x, rider.global_position.y, rider.global_position.z],
			"top_ms": top, "mean_ms": dist_sum / maxf(t, dt), "max_offset_m": max_off,
			"longest_stuck_s": longest_stuck, "max_air_s": max_air, "hits": hits, "worst_hit_ms": worst,
			"landings": rider.landings.size(), "worst_efh_m": worst_efh, "falls": falls, "slides": slides}


func _trace_start(run: String) -> void:
	if _trace == null:
		return
	_trace_sha = HashingContext.new()
	_trace_sha.start(HashingContext.HASH_SHA256)
	_trace.store_line("run " + run)


## Every tick into the hash, with no rounding: var_to_bytes keeps a float's bits. Each second also in
## text, so a diff shows when two rides parted.
func _trace_tick(rider: CharacterBody3D, tick: int) -> void:
	if _trace == null:
		return
	var state := []
	for field: String in TRACE_FIELDS:
		state.append(rider.get(field))
	for log_name: String in TRACE_LOGS:
		state.append(rider.get(log_name).size())
	_trace_sha.update(var_to_bytes(state))
	if tick % (_trace_every if _trace_every > 0 else Engine.physics_ticks_per_second) == 0:
		var row := []
		for v in state:
			row.append([v.x, v.y, v.z] if v is Vector3 else v)
		_trace.store_line("%d %s" % [tick, JSON.stringify(row, "", false, true)])


func _trace_end(res: Dictionary) -> void:
	if _trace == null:
		return
	_trace.store_line("sha256 " + _trace_sha.finish().hex_encode())
	_trace.store_line("result " + JSON.stringify(res, "", true, true))


## The hardest landing and the falls in the first START_M m, with where each landing came down: those that come down
## within START_M m of the start before the ride first passes START_M, so a line that comes back past its start later
## doesn't count. With check (_checks_start: the city's starts are picked by hand, and 51_runs.py's start_m can move
## them), a fall there or a landing there over Rider.EFH_CLEAN, the most absorbed with control (McNeil et al. 2012;
## US TPC), fails the run, and start_fault says which (task G4); a run that passes has no start_fault. A ski area's
## are only reported. Added after the trace's result line, so a trace stays as it was.
func _report_start(res: Dictionary, course, rider: CharacterBody3D, check: bool) -> void:
	var start_efh := 0.0
	var start_efh_s := 0.0
	var touchdowns := []
	for l in rider.landings:
		var at_s: float = course.locate(l.pos).s
		touchdowns.append({"t": l.t, "s": at_s, "efh": l.efh, "result": l.result})
		if at_s <= START_M and l.t <= _left_start and l.efh > start_efh:
			start_efh = l.efh
			start_efh_s = at_s
	res["touchdowns"] = touchdowns
	res["start_efh_m"] = start_efh
	_start_efh_at = start_efh_s
	var falls: Array = res.falls.filter(func(c): return c.s <= START_M and c.t <= _left_start)
	res["start_falls"] = falls.size()
	if not check:
		return
	var why := PackedStringArray()
	for c in falls:
		why.append("a fall at %.1f m (%s)" % [c.s, c.what])
	if start_efh > Rider.EFH_CLEAN:
		why.append("a landing at %.2f m EFH at %.1f m, over %.1f m" % [start_efh, start_efh_s, Rider.EFH_CLEAN])
	if not why.is_empty():
		res["start_fault"] = "; ".join(why) + " in the first %.0f m" % START_M
		res["pass"] = false


## The run's margin to each limit, in res.margins, and the closest one's key in res.closest (task I11). Each is
## {value, limit, margin, at_m}: margin is limit - value, negative past the limit, and at_m is the metre along the line
## the value was reached at, left out where there is none (the time, a run with no hit). The limits: the time
## (_time_limit), the distance off the line (MAX_OFFSET), the longest stuck spell (STUCK_S) and the worst hit (CRASH_MS),
## each of which fails a run past it; the worst landing against Rider.EFH_CRASH, a fall past it; and with check
## (_checks_start), the first START_M m's hardest landing against Rider.EFH_CLEAN, which fails a city run. The closest is
## the least margin as a share of its limit among those not past it: one past its limit has failed the run or is a fall,
## which the run's line already says, so the closest names the next limit it could cross. It reads _report_start's
## touchdowns, so it runs after it, and like it adds to the results after the trace's result line, so a trace stays as
## it was and no pass moves. tools/ride_compare.py lists the runs within 10 % of a limit and those whose margin halved
## between two rides.
func _report_margins(res: Dictionary, check: bool) -> void:
	var hit_at := -1.0
	for h in res.hits:
		if h.loss == res.worst_hit_ms:
			hit_at = h.s
			break
	var efh_at := -1.0
	for l in res.touchdowns:
		if l.efh == res.worst_efh_m:
			efh_at = l.s
			break
	var margins := {
		"time_s": _margin(res.time_s, _time_limit(res.length_m)),
		"offset_m": _margin(res.max_offset_m, MAX_OFFSET, _off_at),
		"stuck_s": _margin(res.longest_stuck_s, STUCK_S, _stuck_at if res.longest_stuck_s > 0.0 else -1.0),
		"hit_ms": _margin(res.worst_hit_ms, CRASH_MS, hit_at),
		"efh_m": _margin(res.worst_efh_m, Rider.EFH_CRASH, efh_at),
	}
	if check:
		margins["start_efh_m"] = _margin(res.start_efh_m, Rider.EFH_CLEAN,
				_start_efh_at if res.start_efh_m > 0.0 else -1.0)
	var closest := ""
	for past_too in [false, true]:  # a margin past its limit only when every one is
		for k: String in margins:
			var share: float = margins[k].margin / margins[k].limit
			if (past_too or share >= 0.0) and (closest == "" or share < margins[closest].margin / margins[closest].limit):
				closest = k
		if closest != "":
			break
	res["margins"] = margins
	res["closest"] = closest


## A margin of _report_margins: at_m is where along the line, or -1 for nowhere.
static func _margin(value: float, limit: float, at_m := -1.0) -> Dictionary:
	var m := {"value": value, "limit": limit, "margin": limit - value}
	if at_m >= 0.0:
		m["at_m"] = at_m
	return m
