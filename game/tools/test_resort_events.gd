# Headless check of the events at Stevens and Crystal (task L2, events.json) in the game mode (scripts/ride.gd),
# all under the autopilot. test_events.gd checks the rules on Seattle's cross and Cowboy Cliffs; this checks they
# hold on a ski area's ground:
#   1. Stevens: a resort's Terrain3D gives a cross its ground strip, on Terrain3D's own collision by ray; the
#      Brennan's Trail cross from qualification to its final with no wall hit, its result in the career file and
#      the menu; the picker's rule at a ski area (L4): its own events over the runs, and every other map's behind the
#      fold beside its one bus, back to Seattle, each under its venue's name, greyed by bus, with its length;
#   2. Crystal: the picker at its widest, every row inside its scroll (U2, tools/picker_layout.gd); the Queens cross on
#      its first 1296 m, on skis and on the board;
#   3. the Exterminator on skis and on the board, one run each, and its medal limits still the autopilot's on skis;
#   4. the Bear Pits freeride on skis and on the board, from its gate through its arch and never put back on a line.
#   5. each cross started again after its rides (Brennan's twice, Queens five times) keeps one set of its rivals' lines,
#      which look through the ground strip of the start reading them (I7).
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_resort_events.gd
# The files it writes are in a scratch folder (tools/scratch.gd), never the player's.
extends SceneTree

const Events = preload("res://scripts/events.gd")
const Scratch = preload("res://tools/scratch.gd")
const PickerLayout = preload("res://tools/picker_layout.gd")

const STRIP_LAYER := 1 << 19  # a layer the strip has alone while it is measured against Terrain3D's collision
# The biathlon's ratios (README, Biathlon): 395, 430 and 480 s on the 380 s the autopilot rides.
const GOLD_OVER := 395.0 / 380.0
const SILVER_OVER := 430.0 / 380.0
const BRONZE_OVER := 480.0 / 380.0
const LIMIT_SLACK := 0.03     # how far the skis' time may drift from the limits before they want setting again


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	Scratch.saves()
	var ride := await _load("res://resorts/stevens/stevens.tscn")
	var ok := await _timed("Brennan's Trail cross", _brennans.bind(ride))
	ok = await _timed("Brennan's Trail cross started again", _lines_kept.bind(ride, "brennans_cross", 2)) and ok
	ride.get_parent().queue_free()
	await process_frame
	ride = await _load("res://resorts/crystal/crystal.tscn")
	ok = await _timed("the picker's layout", func() -> bool: return await PickerLayout.widest(self, ride, _check)) and ok
	ok = await _timed("Queens cross on skis", _queens.bind(ride, "ski")) and ok
	ok = await _timed("Queens cross on the board", _queens.bind(ride, "snowboard")) and ok
	ok = await _timed("the Exterminator", _exterminator.bind(ride)) and ok
	ok = await _timed("Bear Pits freeride", _bear_pits.bind(ride)) and ok
	ok = await _timed("Queens cross started five times", _lines_kept.bind(ride, "queens_cross", 5)) and ok
	ride.get_parent().queue_free()
	await process_frame
	print("resort events: %s in %.1fs" % ["PASS" if ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if ok else 1)


func _timed(what: String, step: Callable) -> bool:
	print(what)
	var t := Time.get_ticks_msec()
	var ok: bool = await step.call()
	print("  %s in %.1fs" % [what, (Time.get_ticks_msec() - t) / 1000.0])
	return ok


func _brennans(ride: Node) -> bool:
	var e := _event(ride, "brennans_cross")
	var here: Button = ride.picker.event_list.get_node_or_null("Event_brennans_cross")
	var seattle: Node = ride.picker.menu_list.get_node_or_null("Fold_bus_seattle")
	var away: Button = seattle.find_child("Event_queens_cross", true, false) if seattle else null
	var ok := _check("menu at Stevens: the cross open over the runs (%s), Queens by bus behind Seattle's (%s)" % [_text(here), _text(away)],
			here and not here.disabled and away and away.disabled and _plain(away.text).contains("1.30 km"))
	ok = _other_maps(ride) and ok
	ride._use_profile("ski")  # not the player's last pick, and rivals ride skis whatever the rider picked (X1)
	_race_with_rivals(ride)
	ride.start_event(e)
	ok = _check("%s, the whole run: %.0f m, %.1f m down" % [ride.profile.kind, ride.course.length, _drop(ride.course)],
			ride.profile.kind == "ski" and ride.course == ride.course_named("Brennan's Trail")) and ok
	ok = await _strip(ride) and ok
	ok = await _bracket(ride, e, true) and ok
	var b = ride.race_ride.bracket
	ok = _check("the rider rode the big final", b.rounds[-1].heats[0].name == "Big final" and Events.PLAYER in b.rounds[-1].heats[0].riders) and ok
	ride.career.flush()
	var kept = Events.Career.new(Events.career_path)
	var best: Dictionary = kept.best.get(e.id, {})
	var medal: String = kept.medals.get(e.id, "")
	var place: int = b.place_of(Events.PLAYER)
	ok = _check("in the career file: %s, medal '%s'" % [best, medal], best.get("qualification_s", INF) < INF
			and int(best.get("place", 0)) == place and medal == Events.medal_for_place(place)) and ok
	ride.show_menu()
	var after: Button = ride.picker.event_list.get_node_or_null("Event_brennans_cross")
	ok = _check("and on the menu: %s" % _text(after), after and _plain(after.text).contains("best %s" % Events.ordinal(place))) and ok
	return ok


## L4's rule at a ski area, whose one bus goes back to Seattle: its own events over the runs, and every other map's
## behind the fold beside that bus, each under its venue's name, greyed by bus, with Seattle's races in their own fold.
func _other_maps(ride: Node) -> bool:
	var here: String = ride.get_parent().get_meta("map_key")
	var list: Array = ride.events_data.events
	var own: Array = _button_names(ride, list.filter(func(e): return e.venue == here))
	var shown: Array = ride.picker.event_list.find_children("Event_*", "Button", true, false).filter(func(b): return b.is_visible_in_tree()).map(func(b): return String(b.name))
	var ok := _check("%s's own events first, over the runs, and no other: %s" % [here, shown], ride.picker.visible and shown == own)
	var buses: Array = ride.picker.menu_list.find_children("Bus_*", "Button", false, false)
	var fold: Node = ride.picker.menu_list.get_node_or_null("Fold_bus_seattle")
	if buses.size() != 1 or fold == null:
		return _check("one bus, back to Seattle, with a fold beside it (%d buses, fold %s)" % [buses.size(), fold], false)
	var items: Node = fold.get_node("Items")
	var closed: bool = not items.visible
	var said: String = fold.get_node("Toggle").text.strip_edges()
	fold.get_node("Toggle").button_pressed = true
	var races: Node = items.get_node_or_null("Fold_races_seattle")
	var races_closed: bool = races != null and not races.get_node("Items").visible
	if races:
		races.get_node("Toggle").button_pressed = true
	# Which venue's name each button is under, in the order they show.
	var under := {}
	var venue := ""
	for c in items.get_children():
		if c is Label:
			venue = c.text.strip_edges()
		for b in ([c] if c is Button else c.find_children("Event_*", "Button", true, false)):
			if String(b.name).begins_with("Event_") and b.is_visible_in_tree():
				under[String(b.name)] = venue
	var names: Dictionary = ride.events_data.venues
	var away: Array = list.filter(func(e): return e.venue != here)
	var wrong := away.filter(func(e):
		for n in _button_names(ride, [e]):
			var b: Button = fold.find_child(n, true, false)
			if under.get(n, "") != names[e.venue] or not (b.disabled and b.text.get_slice("\n", 0).ends_with("   (by bus)")):
				return true
		return false)
	ok = _check("behind the bus to Seattle, closed ('%s'): the other maps' %d events, each under its venue's name, greyed by bus%s"
			% [said, under.size(), "" if wrong.is_empty() else "; not: %s" % wrong.map(func(e): return e.id)],
			closed and races_closed and wrong.is_empty() and under.size() == _button_names(ride, away).size()) and ok
	var no_length: Array = away.filter(func(e): return (e.format in ["cross", "timed", "race", "slopestyle"]
			and not _plain(fold.find_child("Event_" + e.id, true, false).text).contains("%.2f km" % (float(e.get("length_m", -1.0)) / 1000.0))))
	ok = _check("each by its length from events.json, the races too (not: %s)" % [no_length.map(func(e): return e.id)], no_length.is_empty()) and ok
	if races:
		races.get_node("Toggle").button_pressed = false
	fold.get_node("Toggle").button_pressed = false
	return ok


func _button_names(ride: Node, events: Array) -> Array:
	var out := []
	for e in events:
		for kind in e.get("riders", [""]):
			out.append("Event_" + ride.career_id(e, kind))
	return out


## Heights from a resort's Terrain3D, as Seattle's: near the camera the strip against Terrain3D's own collision, by
## ray at any point (the two split their cells along one diagonal, or they would differ); far from it the strip alone.
func _strip(ride: Node) -> bool:
	var g: StaticBody3D = ride.race_ride._ground
	var ok := _check("ground strip under the line (%d heightmaps)" % (g.get_child_count() if g else 0), g != null and g.get_child_count() > 100)
	if not ok:
		return false
	for i in 30:  # Terrain3D builds its collision round the camera
		await physics_frame
	g.collision_layer = STRIP_LAYER
	await physics_frame
	await physics_frame
	var terrain: Node = ride.terrain
	var space: PhysicsDirectSpaceState3D = ride.rider.get_world_3d().direct_space_state
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var at: Vector3 = ride.rider.global_position
	var worst := 0.0
	var n := 0
	for i in 400:
		var q := at + Vector3(rng.randf_range(-40.0, 40.0), 0.0, rng.randf_range(-40.0, 40.0))
		var h: float = terrain.data.get_height(q)
		var own := _ray_y(space, q, h, 1)
		var strip := _ray_y(space, q, h, STRIP_LAYER)
		if is_nan(strip):
			continue
		if not is_nan(own) and absf(own - h) < 2.0:  # layer 1 also has towers and trunks
			worst = maxf(worst, absf(own - strip))
			n += 1
	ok = _check("on Terrain3D's own collision by %d rays: at most %.3f m apart" % [n, worst], n > 100 and worst < 0.01) and ok
	var far := 0
	var off := 0.0
	var t := 200.0
	while t < ride.course.length:
		var p: Vector3 = ride.course.point_at(t)
		var q := Vector3(round(p.x / 2.0) * 2.0, 0.0, round(p.z / 2.0) * 2.0)  # a vertex, where the height is the terrain's own
		var h: float = terrain.data.get_height(q)
		var strip := _ray_y(space, q, h, STRIP_LAYER)
		if not is_nan(strip):
			far += 1
			off = maxf(off, absf(strip - h))
		t += 100.0
	ok = _check("under the line far from the camera, by %d rays: at most %.3f m off the terrain's heights" % [far, off],
			far >= int((ride.course.length - 200.0) / 100.0) and off < 0.01) and ok
	g.collision_layer = 1
	await physics_frame
	return ok


static func _ray_y(space: PhysicsDirectSpaceState3D, q: Vector3, h: float, mask: int) -> float:
	var ray := PhysicsRayQueryParameters3D.create(Vector3(q.x, h + 50.0, q.z), Vector3(q.x, h - 50.0, q.z), mask)
	var hit := space.intersect_ray(ray)
	return hit.position.y if not hit.is_empty() else NAN


## Rides the cross started on ride from its qualification to its last heat, and what a resort could get wrong: the
## field's three caps all finishing, the rider's stages all ridden, and, if clean, no wall hit on any of them.
func _bracket(ride: Node, e: Dictionary, clean: bool) -> bool:
	var run := await _ride_stage(ride)
	var ok := _check("qualification %s: %s" % [_stage_line(run), ride.others.map(func(o): return "%s %.1f s" % [o.id, o.finish])],
			run.done and run.time < INF and ride.others.all(func(o): return o.finish < INF))
	ok = _clean(run, clean) and ok
	var b = ride.race_ride.bracket
	ok = _check("seeded %d of %d" % [b.seeds.find(Events.PLAYER) + 1, b.seeds.size()], b.seeds.size() == 16
			and b.seeds.all(func(id): return b.times[id] < INF)) and ok
	var heats := 0
	while ride.result_state != ride.Result.OVER and heats < 4:
		ride.next_run()
		heats += 1
		var name: String = ride.race_ride.heat.name
		run = await _ride_stage(ride)
		ok = _check("%s %s: %s" % [name, _stage_line(run), ride.hud.middle.text.get_slice("\n", 0)], run.done) and ok
		ok = _clean(run, clean) and ok
	var names: Array = b.rounds.map(func(r): return r.name)
	ok = _check("rounds: %s; the rider %s of %d" % [", ".join(PackedStringArray(names)), Events.ordinal(b.place_of(Events.PLAYER)), b.places.size()],
			ride.result_state == ride.Result.OVER and names == ["Quarterfinal", "Semifinal", "Finals"] and b.places.size() == 16) and ok
	return ok


## The test's rider rides the best line at the most a rival can reach, or a plain autopilot goes out in its
## quarterfinal: test_events.gd's rider, on its seed.
func _race_with_rivals(ride: Node) -> void:
	ride.autopilot_limits = {"a_lat": 12.0, "v_cap": 34.0, "line": 1.0, "side": 0.0}
	ride.bracket_seed = 1


func _clean(run: Dictionary, clean: bool) -> bool:
	return not clean or _check("  no wall hit", run.hits.is_empty() and run.walls == 0)


func _queens(ride: Node, kind: String) -> bool:
	var e := _event(ride, "queens_cross")
	ride._use_profile(kind)
	_race_with_rivals(ride)
	ride.start_event(e)
	var whole = ride.course_named("Queens")
	var ok := _check("%s: its first %.0f m of %.0f, %.1f m down, %d heightmaps under it" % [ride.profile.kind, ride.course.length, whole.length,
			_drop(ride.course), ride.race_ride._ground.get_child_count()], ride.profile.kind == kind and absf(ride.course.length - e.s1_m) < 0.5
			and whole.length > e.s1_m and ride.race_ride._ground.get_child_count() > 100)
	ok = await _bracket(ride, e, false) and ok
	ride.autopilot_limits = {}  # the Exterminator's limits are the plain autopilot's
	ride.show_menu()
	return ok


func _exterminator(ride: Node) -> bool:
	var e := _event(ride, "exterminator_race")
	var open: Button = ride.picker.event_list.get_node_or_null("Event_exterminator_race")
	var ok := _check("menu at Crystal: %s" % _text(open), open and not open.disabled and open.text.contains("timed"))
	var limits: Dictionary = e.medals_s
	var times := {}
	for kind in ["ski", "snowboard"]:
		ride._use_profile(kind)
		ride.start_event(e)
		var run := await _ride_stage(ride)
		times[kind] = ride.player_finish
		ok = _check("%s %s: %s, %s by its limits" % [ride.profile.kind, _stage_line(run), ride.hud.middle.text.replace("\n", " | "),
				Events.medal_for_time(ride.player_finish, limits)], run.done and ride.result_state == ride.Result.OVER and ride.judged_ride.judged.best() == ride.player_finish
				and ride.judged_ride.judged.runs.size() == 1) and ok
		ride.show_menu()
	var t: float = times.ski
	# The limits are the skis' time at the biathlon's ratios, kept in events.json; if the autopilot moves past the
	# slack they are set again (README, Events at Stevens and Crystal).
	ok = _check("limits %s are the skis' %.1f s at the biathlon's ratios, %.1f %.1f %.1f, within %d %%" % [limits, t, t * GOLD_OVER, t * SILVER_OVER,
			t * BRONZE_OVER, roundi(LIMIT_SLACK * 100.0)], absf(limits.gold / (t * GOLD_OVER) - 1.0) <= LIMIT_SLACK
			and absf(limits.silver / (t * SILVER_OVER) - 1.0) <= LIMIT_SLACK and absf(limits.bronze / (t * BRONZE_OVER) - 1.0) <= LIMIT_SLACK) and ok
	ok = _check("on skis it takes gold", Events.medal_for_time(t, limits) == "gold") and ok
	ride.career.flush()
	var kept = Events.Career.new(Events.career_path)
	ok = _check("in the career file: %s, %s" % [kept.best.get(e.id, {}), kept.medals.get(e.id, "")], is_equal_approx(kept.best.get(e.id, {}).get("time_s", INF), minf(times.ski, times.snowboard))
			and kept.medals.get(e.id, "") == "gold") and ok
	return ok


func _bear_pits(ride: Node) -> bool:
	var e := _event(ride, "bear_pits_freeride")
	var b: Button = ride.picker.event_list.get_node_or_null("Event_bear_pits_freeride")
	var ok := _check("menu at Crystal: the freeride open (%s)" % _text(b), b and not b.disabled)
	for kind in ["ski", "snowboard"]:
		ride._use_profile(kind)
		ride.start_event(e)
		var gate: Vector3 = ride.course.point_at(e.gate_s_m)
		var arch: Vector3 = ride.course.point_at(e.arch_s_m)
		await physics_frame
		var off_gate := _flat(ride.rider.global_position - gate).length()
		ok = _check("%s starts at its gate: %.2f m from it, %.0f m over the arch" % [ride.profile.kind, off_gate, gate.y - arch.y],
				ride.state == ride.State.COUNT and off_gate < 1.0) and ok
		ok = _check("no poles along the line, a start gate and a finish arch", ride.markers.get_child_count() == 2) and ok
		while ride.state == ride.State.COUNT:
			await physics_frame
		if not ride.autopilot_on:
			ride.toggle_autopilot()
		var t := 0.0
		var far := 0.0
		var limit: float = ride.course.time_limit()
		while ride.state == ride.State.RIDE and t < limit:
			await physics_frame
			t += 1.0 / Engine.physics_ticks_per_second
			far = maxf(far, ride.course.locate(ride.rider.global_position, ride.s).dist)
		var p: Vector3 = ride.rider.global_position
		var through := _flat(p - ride.freeride_ride.arch).dot(ride.freeride_ride.arch_dir.cross(Vector3.UP))
		ok = _check("finishes through its arch: %.1f s, %.1f m across it, %.1f m from the line at most, put back %d times, falls %s"
				% [ride.clock, through, far, ride.respawns, ride.rider.crashes.map(func(c): return "%s at %.0f m" % [c.why, ride.course.locate(c.pos).s])],
				ride.state == ride.State.DONE and ride.player_finish < INF and absf(through) <= ride.freeride_ride.FINISH_HALF_W
				and _flat(p - arch).length() < 30.0 and ride.respawns == 0) and ok
		var score: float = ride.judged_ride.judged.result()
		ok = _check("  the judges' %.2f of 100 against medals of %s: %s" % [score, e.medals, Events.medal_for_score(score, e.medals)],
				score > 0.0 and score <= 100.0 and e.medals.gold <= 100.0) and ok
		ride.show_menu()
	# Off the line: 100 m across the face from it, the rider rides on where it is.
	ride._use_profile("ski")
	ride.start_event(e)
	while ride.state == ride.State.COUNT:
		await physics_frame
	ride.toggle_autopilot()
	for i in 120:
		await physics_frame
	var at: float = ride.s
	var side: Vector3 = ride.course.direction_at(at).cross(Vector3.UP)
	var q: Vector3 = ride.course.point_at(at) + side * 100.0
	q.y = ride.terrain.data.get_height(q) + 0.2
	ride.rider.set_physics_process(false)  # while Terrain3D builds its collision round the camera there
	ride.rider.place(q, ride.course.direction_at(at))
	ride.chase.snap()
	for i in 30:
		await physics_frame
	ride.rider.set_physics_process(true)
	for i in 3 * Engine.physics_ticks_per_second:
		await physics_frame
	var dist: float = ride.course.locate(ride.rider.global_position).dist
	ok = _check("100 m off the line, 3 s later: still riding, %.0f m from it, put back %d times" % [dist, ride.respawns],
			ride.state == ride.State.RIDE and dist > ride.OFF_RESET_M and ride.respawns == 0
			and not ride.hud.middle.text.contains("Off the course")) and ok
	ride.show_menu()
	return ok


## Rides the stage the ride is counting down to, under the autopilot, until its result is in. The rider's wall hits
## and falls are read while it rides: place() clears them at the next stage, and braking after the finish isn't riding.
func _ride_stage(ride: Node) -> Dictionary:
	while ride.state == ride.State.COUNT:
		await physics_frame
	if not ride.autopilot_on:
		ride.toggle_autopilot()
	var t := 0.0
	var limit: float = ride.course.length / 2.0 + 300.0
	var hits := []
	var falls := []
	while ride.result_state not in [ride.Result.READY_NEXT, ride.Result.OVER] and t < limit:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		if ride.state == ride.State.RIDE:
			hits = ride.rider.impacts.duplicate()
			falls = ride.rider.crashes.duplicate()
	for h in hits:
		print("    hit: %.1f m/s lost into %s at %.0f m" % [h.loss, h.collider, ride.course.locate(h.pos).s])
	for c in falls:
		print("    fall: %s" % c.why)
	return {"done": ride.result_state in [ride.Result.READY_NEXT, ride.Result.OVER], "time": ride.player_finish, "hits": hits, "falls": falls.size(),
			"walls": falls.filter(func(c): return c.why == "wall").size()}


static func _stage_line(run: Dictionary) -> String:
	return "%s, %d hits, %d falls" % ["%.1f s" % run.time if run.time < INF else "not in when the others were", run.hits.size(), run.falls]


func _load(path: String) -> Node:
	var scene: Node3D = load(path).instantiate()
	get_root().add_child(scene)
	await process_frame
	await process_frame
	var ride: Node = scene.get_node("Ride")
	while ride.courses.is_empty():
		await process_frame
	return ride


func _event(ride: Node, id: String) -> Dictionary:
	for e in ride.events_data.events:
		if e.id == id:
			return e
	return {}


## Starts of a cross after it has been ridden keep the one set of its lines read for it, though a sliced cross (Queens)
## cuts its line afresh each time; and the set looks through the ground strip laid for the start that reads it, not
## the first start's, which that event's end freed. By the lines' own ray, the strip alone on a layer: under the line it
## meets nothing, where a plain ray meets the strip.
func _lines_kept(ride: Node, id: String, starts: int) -> bool:
	var e := _event(ride, id)
	var space: PhysicsDirectSpaceState3D = ride.rider.get_world_3d().direct_space_state
	var sets := []
	var through := []
	var plain := []
	for i in starts:
		ride.start_event(e)
		await physics_frame
		await physics_frame
		sets.append(ride.race_ride._lines.size())
		var bot = ride.others[0].bot
		var lines = ride.race_ride._lines.values().filter(func(l): return l._lines.values().has(bot.course))[0]  # as the start left them
		var g: StaticBody3D = ride.race_ride._ground
		g.collision_layer = STRIP_LAYER
		await physics_frame
		await physics_frame
		var ray: PhysicsRayQueryParameters3D = lines._reader.ray
		var mask := ray.collision_mask
		var met := 0
		var bare := 0
		for f in [0.1, 0.5, 0.9]:
			var p: Vector3 = ride.course.point_at(f * ride.course.length)
			ray.from = p + Vector3.UP * 2.0
			ray.to = p + Vector3.DOWN * 40.0
			ray.collision_mask = STRIP_LAYER
			met += int(not space.intersect_ray(ray).is_empty())
			bare += int(not space.intersect_ray(PhysicsRayQueryParameters3D.create(ray.from, ray.to, STRIP_LAYER)).is_empty())
		g.collision_layer = 1
		ray.collision_mask = mask
		through.append(met)
		plain.append(bare)
	var name: String = ride.course.name
	var kept: int = ride.race_ride._lines.values().filter(func(l): return l.course.name == name).size()
	ride.show_menu()
	await physics_frame
	return _check("%d starts of the %s cross: %d set of its lines (sets in all after each: %s); its rays meet the start's strip %s times of 3, a plain ray %s times"
			% [starts, name, kept, sets, through, plain], kept == 1 and sets.all(func(n): return n == sets[0])
			and through.all(func(n): return n == 0) and plain.all(func(n): return n > 0))


static func _text(b: Button) -> String:
	return b.text.strip_edges() if b else "none"


static func _drop(c) -> float:
	return c.points[0].y - c.points[-1].y


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _check(what: String, cond: bool) -> bool:
	print("  %s  %s" % ["ok  " if cond else "FAIL", what])
	return cond


## A run picker row's text as it reads: the picker keeps each count on one line with no-break spaces (run_picker.gd's
## whole(), task U7).
static func _plain(text: String) -> String:
	return text.replace("\u00a0", " ")
