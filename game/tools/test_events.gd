# Headless check of the events (events.json, scripts/events.gd) in the game mode (scripts/ride.gd):
#   1. scripted score lists ranked by slopestyle's best of 2 and big air's best 2 of 3 different
#      tricks, a judged event scored through the hook, and the medal thresholds;
#   2. the Admiral Way cross ridden end to end under the autopilot on J1's course, against 15 rivals: a
#      qualification time and a bracket of 16 seeded from it, heats of 4 whose first 2 go through, a big
#      and a small final, no wall hit by any rider, and the medal kept in the career file and read back
#      after Seattle is loaded again; then the Lumen Field big air's three jumps on J1's jump, scored
#      through the hook;
#   3. the Cowboy Cliffs freeride at Stevens: it starts at its gate and finishes at its arch, and
#      a rider far off the line is not put back on it.
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_events.gd
# The career file it writes is in the temp folder, never the player's user://career.json.
extends SceneTree

const Events = preload("res://scripts/events.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var tmp := OS.get_environment("TMPDIR")  # a sandbox may allow only its own
	Events.career_path = (tmp if tmp != "" else OS.get_temp_dir()).path_join("skiattle_test_career_%d.json" % OS.get_process_id())  # two gates at once don't share it
	if FileAccess.file_exists(Events.career_path):
		DirAccess.remove_absolute(Events.career_path)
	var ok := _rankings()
	print("  scores in %.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0))
	var t1 := Time.get_ticks_msec()
	ok = await _cross() and ok
	print("  cross in %.1fs" % ((Time.get_ticks_msec() - t1) / 1000.0))
	t1 = Time.get_ticks_msec()
	ok = await _freeride() and ok
	print("  freeride in %.1fs" % ((Time.get_ticks_msec() - t1) / 1000.0))
	print("events: %s in %.1fs" % ["PASS" if ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if ok else 1)


func _rankings() -> bool:
	print("scores")
	var ok := true
	# Slopestyle, best of 2: C and A tie on 71.5, and C's other run (70) beats A's (62).
	var ss := Events.rank_best_of({"A": [62.0, 71.5], "B": [80.0, 12.0], "C": [71.5, 70.0], "D": [0.0, 55.0]})
	var got := ss.map(func(r): return "%s %.1f" % [r.rider, r.score])
	ok = _check("slopestyle best of 2: %s" % ", ".join(PackedStringArray(got)),
			got == ["B 80.0", "C 71.5", "A 71.5", "D 55.0"]) and ok
	# Big air, best 2 of 3 different tricks: A's second backflip can't count with its first, and
	# C landed one trick three times, so only its best jump counts.
	var ba := Events.rank_big_air({
		"A": [{"trick": "Backflip", "score": 90.0}, {"trick": "Backflip", "score": 88.0}, {"trick": "360", "score": 50.0}],
		"B": [{"trick": "1080", "score": 80.0}, {"trick": "900", "score": 75.0}, {"trick": "1080", "score": 85.0}],
		"C": [{"trick": "720", "score": 95.0}, {"trick": "720", "score": 94.0}, {"trick": "720", "score": 93.0}],
		"D": [{"trick": "540", "score": 70.0}, {"trick": "720", "score": 72.0}, {"trick": "900", "score": 0.0}]})
	got = ba.map(func(r): return "%s %.0f %s" % [r.rider, r.score, r.counted])
	ok = _check("big air best 2 of 3 different tricks: %s" % ", ".join(PackedStringArray(got)),
			got == ["B 160 [1, 2]", "D 142 [0, 1]", "A 140 [0, 2]", "C 95 [0]"]) and ok
	# Through the hook, as ride.gd does: scripted scores per run.
	var medals := {"gold": 55000, "silver": 40000, "bronze": 25000}
	var script := [41000.0, 57500.0]
	var j = Events.Judged.new("slopestyle", func(run): return script[run.run - 1])
	j.add({"run": 1})
	var mid: bool = j.done()
	j.add({"run": 2})
	ok = _check("slopestyle through the hook: 2 runs, %.0f counts, %s" % [j.result(), Events.medal_for_score(j.result(), medals)],
			not mid and j.done() and j.result() == 57500.0 and Events.medal_for_score(j.result(), medals) == "gold") and ok
	var jumps := [["Backflip", 30000.0], ["Backflip", 29000.0], ["720 + Mute", 12000.0]]
	var b = Events.Judged.new("big_air", func(run): return jumps[run.run - 1][1])
	for k in 3:
		b.add({"run": k + 1, "trick": jumps[k][0]})
	ok = _check("big air through the hook: 3 jumps, %.0f counts, %s" % [b.result(), Events.medal_for_score(b.result(), medals)],
			b.done() and b.result() == 42000.0 and Events.medal_for_score(b.result(), medals) == "silver") and ok
	var none = Events.Judged.new("freeride", func(_run): return null)
	none.add({"run": 1})
	ok = _check("no score from the hook: no result, no medal", none.done() and none.result() == null
			and Events.medal_for_score(none.result(), medals) == "") and ok
	ok = _check("thresholds: 55000 gold, 54999 silver, 25000 bronze, 24999 none",
			[55000, 54999, 25000, 24999].map(func(x): return Events.medal_for_score(x, medals)) == ["gold", "silver", "bronze", ""]) and ok
	ok = _check("cross medals by place: 1-3, then none",
			[1, 2, 3, 4].map(func(p): return Events.medal_for_place(p)) == ["gold", "silver", "bronze", ""]) and ok
	return ok


func _cross() -> bool:
	print("Admiral Way cross")
	var ok := true
	var scene := await _load("res://seattle.tscn")
	var ride: Node = scene.get_node("Ride")
	var e := _event(ride, "admiral_cross")
	# Rivals ride faster than the plain autopilot, so to ride every round the test's rider takes the best line, at the
	# most a rival can ride at.
	ride.autopilot_limits = {"a_lat": 12.0, "v_cap": 34.0, "line": 1.0, "side": 0.0}
	ride.bracket_seed = 1
	ride._use_profile("ski")  # whatever rider.json holds, without changing it
	var here: Button = ride._event_list.get_node_or_null("Event_admiral_cross")
	var away: Button = ride._event_list.get_node_or_null("Event_cowboy_freeride")
	var air: Button = ride._event_list.get_node_or_null("Event_lumen_big_air")
	ok = _check("menu lists the events by venue: the cross and the big air open, Stevens' freeride greyed",
			here and not here.disabled and air and not air.disabled and away and away.disabled
			and here.get_index() < away.get_index()) and ok
	var t_start := Time.get_ticks_msec()
	ride.start_event(e)
	print("    %.2f s to lay the ground and read the 15 rivals' lines" % ((Time.get_ticks_msec() - t_start) / 1000.0))
	var built = ride._course_named("Admiral Way cross")
	ok = _check("course: J1's Admiral Way cross, %.0f m" % ride.course.length,
			built != null and built.kind == "event" and ride.course == built) and ok
	ok = _check("ground strip under the line for the riders away from the camera (%d heightmaps)"
			% ride._ground.get_child_count(), ride._ground != null and ride._ground.get_child_count() > 100) and ok
	# Qualification: the rider alone on the HUD, the three caps unseen alongside for the field's times.
	var rivals := 0
	var unseen := true
	for o in ride.others:
		rivals += 1
		unseen = unseen and not o.rider.visible and o.bot.a_lat > 6.0 and o.bot.v_cap > 26.0
	ok = _check("qualification: %d rivals ride it unseen, all over the plain autopilot's limits" % rivals, rivals == 15 and unseen) and ok
	var t_stage := Time.get_ticks_msec()
	var frames := Engine.get_physics_frames()
	ok = await _ride_stage(ride) and ok
	print("    %.2f ms a physics frame with 16 riders" % (float(Time.get_ticks_msec() - t_stage) / maxi(Engine.get_physics_frames() - frames, 1)))
	var hit := _wall_hits(ride)
	var qual_times: Array = ride.others.map(func(o): return "%s %.1f (%s)" % [o.name, o.finish, ", ".join(PackedStringArray(o.rider.crashes.map(func(c): return "%s at %.0f m" % [c.why, ride.course.locate(c.pos).s])))])
	ok = _check("every rival finishes it with no wall hit: %s %s" % [", ".join(PackedStringArray(qual_times)), hit],
			ride.others.all(func(o): return o.finish < INF) and hit.is_empty()) and ok
	var b = ride.bracket
	var qual: float = ride.career.best.get("admiral_cross", {}).get("qualification_s", INF)
	var seed: int = b.seeds.find(Events.PLAYER) + 1
	var faster := 0
	for id in b.times:
		faster += 1 if b.times[id] < qual else 0
	ok = _check("qualification %.1f s, seeded %d of %d (%d of the field faster)" % [qual, seed, b.seeds.size(), faster],
			qual < INF and b.seeds.size() == 16 and seed == faster + 1) and ok
	var first: Array = b.rounds[0].heats
	var seen := {}
	var spread := true
	for h in first:
		for id in h.riders:
			seen[id] = true
		var k: int = b.seeds.find(h.riders[0]) + 1  # heat k holds seeds k, 9-k, 8+k, 17-k
		spread = spread and h.riders.map(func(id): return b.seeds.find(id) + 1) == [k, 9 - k, 8 + k, 17 - k]
	ok = _check("bracket seeded from it: 4 quarterfinals of 4, every rider once, seeds spread",
			first.size() == 4 and seen.size() == 16 and spread) and ok
	ok = _check("seeds 1 and 2 in opposite halves", first.slice(0, 2).any(func(h): return b.seeds[0] in h.riders)
			and first.slice(2, 4).any(func(h): return b.seeds[1] in h.riders)) and ok
	# Heats until the finals are run.
	var heats := 0
	while not ride._over and heats < 4:
		ride._next()
		heats += 1
		var h: Dictionary = ride.heat
		var lanes := [ride.rider.global_position]
		for o in ride.others:
			lanes.append(o.rider.global_position)
		var apart := true
		for i in lanes.size():
			for k in range(i + 1, lanes.size()):
				apart = apart and lanes[i].distance_to(lanes[k]) > 2.0
		ok = _check("%s: 4 riders, 3 of them rivals, side by side at the start" % h.name,
				h.riders.size() == 4 and ride.others.size() == 3 and ride.others.all(func(o): return o.rider.visible and o.cap > 0.0)
				and apart) and ok
		ok = await _ride_stage(ride, true) and ok
		hit = _wall_hits(ride)
		ok = _check("%s: no wall hit (%s)" % [h.name, hit], hit.is_empty()) and ok
		ok = _check("%s: %s" % [h.name, ", ".join(PackedStringArray(h.order.map(func(id): return b.riders[id].name)))],
				h.order.size() == 4) and ok
	var names: Array = b.rounds.map(func(r): return r.name)
	ok = _check("rounds: %s" % ", ".join(PackedStringArray(names)), names == ["Quarterfinal", "Semifinal", "Finals"]) and ok
	var through := true
	for ri in 2:  # the first 2 of each heat make the next round, and nobody else
		var up := []
		for h in b.rounds[ri].heats:
			up.append_array(h.order.slice(0, 2))
		var next := []
		for h in b.rounds[ri + 1].heats if ri == 0 else [b.rounds[2].heats[0]]:
			next.append_array(h.riders)
		up.sort()
		next.sort()
		through = through and up == next
	var small := []
	for h in b.rounds[1].heats:
		small.append_array(h.order.slice(2))
	small.sort()
	var small_got: Array = b.rounds[2].heats[1].riders.duplicate()
	small_got.sort()
	ok = _check("the first 2 of each heat go through; the semifinals' 3rd and 4th ride the small final",
			through and small == small_got) and ok
	var finals: Array = b.rounds[2].heats
	ok = _check("big final (%s) and small final (%s) decided" % [", ".join(PackedStringArray(finals[0].order.map(func(id): return b.riders[id].name))),
			", ".join(PackedStringArray(finals[1].order.map(func(id): return b.riders[id].name)))],
			finals[0].name == "Big final" and finals[1].name == "Small final" and finals[0].order.size() == 4
			and finals[1].order.size() == 4 and Events.PLAYER in finals[0].riders) and ok
	var place: int = b.place_of(Events.PLAYER)
	var medal := Events.medal_for_place(place)
	var places_ok: bool = b.places.size() == 16 and b.places.slice(0, 4) == finals[0].order and b.places.slice(4, 8) == finals[1].order
	ok = _check("places 1-16 from the finals down; the rider %s, medal %s" % [Events.ordinal(place), medal],
			places_ok and medal != "" and ride.career.medals.get("admiral_cross", "") == medal) and ok
	scene.queue_free()
	await process_frame
	# A restart: Seattle again, reading the career file.
	var again := await _load("res://seattle.tscn")
	var ride2: Node = again.get_node("Ride")
	var kept: String = ride2.career.medals.get("admiral_cross", "")
	var button: Button = ride2._event_list.get_node("Event_admiral_cross")
	ok = _check("after a restart the career file has the %s medal, and the menu shows it (%s)" % [kept, button.text.strip_edges()],
			kept == medal and button.text.contains(medal.capitalize())) and ok
	ok = await _big_air(ride2) and ok
	again.queue_free()
	await process_frame
	return ok


## The big air on J1's jump: three runs of its course, each scored by a scripted hook. The autopilot
## does no tricks, so its three jumps are one trick and only the best counts.
func _big_air(ride: Node) -> bool:
	print("Lumen Field big air")
	var ok := true
	var scores := [30000.0, 29000.0, 12000.0]
	var seen := []
	ride.score_hook = func(run: Dictionary):
		seen.append(run)
		return scores[run.run - 1]
	ride.start_event(_event(ride, "lumen_big_air"))
	await physics_frame
	var start: Vector3 = ride.course.point_at(0.0)
	ok = _check("starts at the top of J1's in-run: %.2f m from it, %.0f m over the finish"
			% [_flat(ride.rider.global_position - start).length(), start.y - ride.course.point_at(ride.course.length).y],
			ride.course.kind == "event" and _flat(ride.rider.global_position - start).length() < 1.0) and ok
	for k in 3:
		if k > 0:
			ride._next()
		ok = await _ride_stage(ride) and ok
	var j = ride.judged
	var medal: String = ride.career.medals.get("lumen_big_air", "")
	var tricks: Array = j.runs.map(func(r): return "'%s'" % r.trick)
	var falls: Array = seen.map(func(r): return r.crashes.map(func(c): return "%s %.1f m EFH" % [c.why, c.get("efh", 0.0)]))
	ok = _check("3 jumps through the hook (tricks %s, falls %s): %.0f counts, %s" % [tricks, falls, j.result(), medal],
			seen.size() == 3 and j.done() and ride._over and j.result() == 30000.0 and medal == "bronze"
			and seen.all(func(r): return r.time_s < INF and r.has("landings"))) and ok
	return ok


func _freeride() -> bool:
	print("Cowboy Cliffs freeride")
	var ok := true
	var scene := await _load("res://resorts/stevens/stevens.tscn")
	var ride: Node = scene.get_node("Ride")
	var e := _event(ride, "cowboy_freeride")
	var b: Button = ride._event_list.get_node_or_null("Event_cowboy_freeride")
	ok = _check("menu at Stevens: the freeride open", b and not b.disabled) and ok
	ride.start_event(e)
	var gate: Vector3 = ride.course.point_at(e.gate_s_m)
	var arch: Vector3 = ride.course.point_at(e.arch_s_m)
	await physics_frame
	var off_gate := _flat(ride.rider.global_position - gate).length()
	ok = _check("starts at its gate: %.2f m from it, %.0f m over the arch" % [off_gate, gate.y - arch.y],
			ride.state == ride.State.COUNT and off_gate < 1.0) and ok
	ok = _check("no poles along the line, a start gate and a finish arch", ride._markers.get_child_count() == 2) and ok
	while ride.state == ride.State.COUNT:
		await physics_frame
	ride._toggle_autopilot()
	var t := 0.0
	var far := 0.0
	var limit: float = ride.course.length / 2.0 + 120.0
	while ride.state == ride.State.RIDE and t < limit:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		far = maxf(far, ride.course.locate(ride.rider.global_position, ride.s).dist)
	var p: Vector3 = ride.rider.global_position
	var through := _flat(p - ride._arch).dot(ride._arch_dir.cross(Vector3.UP))
	ok = _check("finishes at its arch: %.1f s, %.1f m across it, %.1f m from the line at most, put back %d times"
			% [ride.clock, through, far, ride.respawns],
			ride.state == ride.State.DONE and ride._player_finish < INF and absf(through) <= ride.FINISH_HALF_W
			and _flat(p - arch).length() < 30.0 and ride.respawns == 0) and ok
	ok = _check("freeride time in the career file (%s)" % ride.career.best.get("cowboy_freeride", {}),
			ride.career.best.get("cowboy_freeride", {}).has("time_s")) and ok
	# Off the line: 100 m across the face from it, the rider rides on where it is.
	ride._next()
	while ride.state == ride.State.COUNT:
		await physics_frame
	for i in 120:
		await physics_frame
	var at: float = ride.s
	var side: Vector3 = ride.course.direction_at(at).cross(Vector3.UP)
	var q: Vector3 = ride.course.point_at(at) + side * 100.0
	var terrain: Node = scene.get_node("Terrain3D")
	q.y = terrain.data.get_height(q) + 0.2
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
			and not ride._middle.text.contains("Off the course")) and ok
	scene.queue_free()
	await process_frame
	return ok


## Rides the stage the ride is counting down to, under the autopilot, until its result is in.
func _ride_stage(ride: Node, heat := false) -> bool:
	while ride.state == ride.State.COUNT:
		await physics_frame
	if not ride._autopilot_on:
		ride._toggle_autopilot()
	var t := 0.0
	var hud := not heat
	var looked := false
	var limit: float = ride.course.length / 2.0 + 300.0
	while not (ride._ready_next or ride._over) and t < limit:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		if heat and t >= 20.0 and not looked:
			looked = true
			var along := ["you %.0f m" % ride.s]
			for o in ride.others:
				along.append("%s %.0f m" % [o.name, o.s])
			hud = _check("the heat's places on the HUD at 20 s: %s (%s)" % [ride._positions.text.replace("\n", " | "),
					", ".join(PackedStringArray(along))], ride._positions.text.split("\n").size() == 4)
	print("    %.1f s ridden: %s" % [t, ride._middle.text.replace("\n", " | ")])
	return (ride._ready_next or ride._over) and hud


## Each wall hit by the riders on the course before it finished, the rider among them: past the line it brakes
## with nothing to steer it, and courses end in front of buildings.
func _wall_hits(ride: Node) -> Array:
	var out := []
	for r in [{"name": "You", "rider": ride.rider}] + ride.others:
		for h in r.rider.impacts:
			if r.name != "You" or h.t <= ride._player_finish:
				out.append("%s -%.1f m/s on %s at %.0f m" % [r.name, h.loss, h.collider, ride.course.locate(h.pos).s])
	return out


func _load(path: String) -> Node3D:
	var scene: Node3D = load(path).instantiate()
	get_root().add_child(scene)
	for i in 5:
		await physics_frame
	return scene


func _event(ride: Node, id: String) -> Dictionary:
	for e in ride.events_data.events:
		if e.id == id:
			return e
	return {}


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _check(what: String, cond: bool) -> bool:
	print("  %s: %s" % [what, "ok" if cond else "FAIL"])
	return cond
