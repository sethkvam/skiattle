# Headless check of the events (events.json, scripts/events.gd) in the game mode (scripts/ride.gd):
#   1. scripted score lists ranked by slopestyle's best of 2 and big air's best 2 of 3 different
#      tricks, a judged event scored through the hook, and the medal thresholds; the judges
#      (scripts/judging.gd): a scripted big air final that scores the same every time from a seed,
#      with the high and low dropped and a repeated trick counted once, a slopestyle's criteria (a trick
#      that crashed isn't landed), and a scripted freeride that stops for 3 s and loses 3 points, with the
#      FWT's other deductions;
#   2. the picker on Seattle (L4): over the first run only its events that aren't races and one closed fold of the
#      races, which opens to all of them as they read before and starts one from its button; each other map's events
#      in a closed fold beside its bus, greyed by bus as before; a medal shown on a closed fold, folds kept through a
#      rider pick, and with no Maps autoload the other maps' events over the runs as before; its layout (U2,
#      tools/picker_layout.gd): run 1 on a fresh career's first screen, and at its widest every row inside the scroll;
#      then the Admiral Way cross ridden end to end under the autopilot on J1's course, against 15 rivals: a
#      qualification time and a bracket of 16 seeded from it, heats of 4 whose first 2 go through, a big
#      and a small final, no wall hit by any rider, and the medal kept in the career file and read back
#      after Seattle is loaded again; then the Lumen Field big air's three jumps on J1's jump, scored
#      through the hook, and three jumps with real tricks on it, scored by the judges; then the
#      slopestyle's rule that ground scores once, with scripted landings, a rail, a wall ride and a manual at places
#      along its line;
#   3. the Cowboy Cliffs freeride at Stevens: it starts at its gate and finishes at its arch, and
#      a rider far off the line is not put back on it; the judges score that ride.
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_events.gd
# The files it writes are in a scratch folder (tools/scratch.gd), never the player's.
extends SceneTree

const Events = preload("res://scripts/events.gd")
const Scratch = preload("res://tools/scratch.gd")
const Bests = preload("res://scripts/bests.gd")
const Judging = preload("res://scripts/judging.gd")
const Autopilot = preload("res://scripts/autopilot.gd")
const PickerLayout = preload("res://tools/picker_layout.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	Scratch.saves()
	var ok := _rankings()
	ok = _big_air_panel() and ok
	ok = _slopestyle_panel() and ok
	ok = _freeride_panel() and ok
	print("  scores in %.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0))
	var t1 := Time.get_ticks_msec()
	ok = await _cross() and ok
	print("  cross in %.1fs" % ((Time.get_ticks_msec() - t1) / 1000.0))
	t1 = Time.get_ticks_msec()
	ok = await _freeride() and ok
	print("  freeride in %.1fs" % ((Time.get_ticks_msec() - t1) / 1000.0))
	if FileAccess.file_exists(Events.career_path):
		DirAccess.remove_absolute(Events.career_path)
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
	# A judge marks 0-100 and a big air adds two jumps: a threshold past that can never be met (L1's 55,000s were).
	var off_scale: Array = Events.load_file().events.filter(func(e: Dictionary) -> bool:
		return e.has("medals") and not (e.medals.gold <= (200 if e.format == "big_air" else 100)
				and e.medals.gold > e.medals.silver and e.medals.silver > e.medals.bronze and e.medals.bronze > 0))
	ok = _check("every judged event's medals are on its judges' scale (off it: %s)" % str(off_scale.map(func(e): return e.id)), off_scale.is_empty()) and ok
	# Each category by the runs that count for it: a wasted run with a web doesn't turn a clean score assisted.
	var slope = Events.Judged.new("slopestyle", func(run): return run.points)
	slope.add({"points": 80.0, "assists": []})
	slope.add({"points": 60.0, "assists": ["web"]})
	var slope_by: Dictionary = slope.by_category()
	ok = _check("a slopestyle's clean 80 and web 60: %s" % slope_by, slope_by.clean == 80.0 and slope_by.assisted == 60.0 and slope_by.how == ["web"] and slope.result() == 80.0) and ok
	var air = Events.Judged.new("big_air", func(run): return run.points)
	air.add({"points": 90.0, "trick": "A", "assists": []})
	air.add({"points": 80.0, "trick": "B", "assists": []})
	air.add({"points": 85.0, "trick": "C", "assists": ["web"]})
	var air_by: Dictionary = air.by_category()
	ok = _check("a big air's clean 90 + 80, and a pair with the web's 85 in it: %s" % air_by, air_by.clean == 170.0 and air_by.assisted == 175.0) and ok
	var clean_only = Events.Judged.new("slopestyle", func(run): return run.points)
	clean_only.add({"points": 70.0})
	ok = _check("a run with no assists is clean and nothing else", clean_only.by_category().clean == 70.0 and clean_only.by_category().assisted == null) and ok
	ok = _check("cross medals by place: 1-3, then none",
			[1, 2, 3, 4].map(func(p): return Events.medal_for_place(p)) == ["gold", "silver", "bronze", ""]) and ok
	return ok


func _cross() -> bool:
	print("Admiral Way cross")
	var ok := true
	var scene := await _load("res://seattle.tscn")
	var ride: Node = scene.get_node("Ride")
	ok = _check("a fresh career: no best and no medal", ride.best.is_empty() and ride.career.best.is_empty() and ride.career.medals.is_empty()) and ok
	ok = await PickerLayout.first_screen(self, ride, _check) and ok
	ok = await PickerLayout.widest(self, ride, _check) and ok
	var e := _event(ride, "admiral_cross")
	# Rivals ride faster than the plain autopilot, so to ride every round the test's rider takes the best line, at the
	# most a rival can ride at.
	ride.autopilot_limits = {"a_lat": 12.0, "v_cap": 34.0, "line": 1.0, "side": 0.0}
	ride.bracket_seed = 1
	ride._use_profile("ski")  # whatever rider.json holds, without changing it
	var here: Button = ride.picker.event_list.get_node_or_null("Event_admiral_cross")
	var stevens: Node = ride.picker.menu_list.get_node_or_null("Fold_bus_stevens")
	var away: Button = stevens.find_child("Event_cowboy_freeride", true, false) if stevens else null
	var air: Button = ride.picker.event_list.get_node_or_null("Event_lumen_big_air")
	ok = _check("menu lists the events by venue: the cross and the big air open over the runs, Stevens' freeride greyed behind its bus",
			here and not here.disabled and air and not air.disabled and away and away.disabled) and ok
	ok = await _picker_folds(ride) and ok
	var t_start := Time.get_ticks_msec()
	ride.start_event(e)
	print("    %.2f s to lay the ground and read the 15 rivals' lines" % ((Time.get_ticks_msec() - t_start) / 1000.0))
	var built = ride.course_named("Admiral Way cross")
	ok = _check("course: J1's Admiral Way cross, %.0f m" % ride.course.length,
			built != null and built.kind == "event" and ride.course == built) and ok
	ok = _check("ground strip under the line for the riders away from the camera (%d heightmaps)"
			% ride.race_ride._ground.get_child_count(), ride.race_ride._ground != null and ride.race_ride._ground.get_child_count() > 100) and ok
	# Qualification: the rider alone on the HUD, the three caps unseen alongside for the field's times.
	var rivals := 0
	var unseen := true
	for o in ride.others:
		rivals += 1
		unseen = unseen and not o.rider.visible and o.bot.a_lat > Autopilot.A_LAT and o.bot.v_cap > Autopilot.V_CAP
	ok = _check("qualification: %d rivals ride it unseen, all over the plain autopilot's limits" % rivals, rivals == 15 and unseen) and ok
	var t_stage := Time.get_ticks_msec()
	var frames := Engine.get_physics_frames()
	ok = await _ride_stage(ride) and ok
	print("    %.2f ms a physics frame with 16 riders" % (float(Time.get_ticks_msec() - t_stage) / maxi(Engine.get_physics_frames() - frames, 1)))
	var hit := _wall_hits(ride)
	var qual_times: Array = ride.others.map(func(o): return "%s %.1f (%s)" % [o.name, o.finish, ", ".join(PackedStringArray(o.rider.crashes.map(func(c): return "%s at %.0f m" % [c.why, ride.course.locate(c.pos).s])))])
	ok = _check("every rival finishes it with no wall hit: %s %s" % [", ".join(PackedStringArray(qual_times)), hit],
			ride.others.all(func(o): return o.finish < INF) and hit.is_empty()) and ok
	var b = ride.race_ride.bracket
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
	while ride.result_state != ride.Result.OVER and heats < 4:
		ride.next_run()
		heats += 1
		var h: Dictionary = ride.race_ride.heat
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
	# A qualification time has a clean best and an assisted one, as a run's time does: the autopilot spends no boost.
	var cross_best: Dictionary = ride.career.best.get("admiral_cross", {})
	var assisted_q := Bests.key_in("qualification_s", Bests.ASSISTED)
	var plain: bool = cross_best.has("qualification_s") and not cross_best.has(assisted_q)
	var clean_q: float = cross_best.qualification_s
	ride.scoring.boost.used = true
	ride.race_ride._keep_qualification(clean_q - 1.0)
	var beside: bool = cross_best[assisted_q] == clean_q - 1.0 and cross_best.qualification_s == clean_q
	ride.race_ride._keep_qualification(clean_q + 5.0)
	var stands: bool = cross_best[assisted_q] == clean_q - 1.0
	ride.scoring.boost.used = false
	ride.race_ride._keep_qualification(clean_q - 2.0)
	ok = _check("the qualification's two bests: clean under the autopilot, assisted beside it, each kept against its own",
			plain and beside and stands and cross_best.qualification_s == clean_q - 2.0 and cross_best[assisted_q] == clean_q - 1.0) and ok
	ok = _career_categories() and ok
	scene.queue_free()
	await process_frame
	# A restart: Seattle again, reading the career file.
	var again := await _load("res://seattle.tscn")
	var ride2: Node = again.get_node("Ride")
	var kept: String = ride2.career.medals.get("admiral_cross", "")
	var button: Button = ride2.picker.event_list.get_node("Event_admiral_cross")
	ok = _check("after a restart the career file has the %s medal, and the menu shows it (%s)" % [kept, button.text.strip_edges()],
			kept == medal and button.text.contains(medal.capitalize())) and ok
	ok = await _big_air(ride2) and ok
	ok = await _big_air_judged(ride2) and ok
	ok = await _slopestyle_going_back(ride2) and ok
	again.queue_free()
	await process_frame
	return ok


## An air as Judging.Watch keeps it.
static func _air(tricks: Array, spin := 0.0, flip := 0.0, grab_s := 0.0, efh := 1.2, height := 3.0, sweet := true, result := "clean") -> Dictionary:
	var grabs: Array = [{"name": tricks[-1], "s": grab_s}] if grab_s > 0.0 else []
	return {"tricks": tricks, "spin_deg": spin, "flip_deg": flip, "grabs": grabs, "efh": efh, "tilt_deg": 6.0, "yaw_deg": 4.0,
			"result": result, "height_m": height, "top_m": 4.0, "sweet": sweet}


static func _jump(run_no: int, air: Dictionary) -> Dictionary:
	return {"format": "big_air", "run": run_no, "airs": [air], "crashes": [], "grinds": [], "wall_rides": [], "manuals": [],
			"trick": Judging.main_trick([air])}


## A big air final from a seed: the same panels every time, the high and low out of each, and of a
## trick landed twice only one jump counting.
func _big_air_panel() -> bool:
	print("big air final, scripted")
	var ok := true
	var rule := Judging.panel_score([10, 50, 60, 70, 80, 95])
	ok = _check("six marks, the high and low out and the rest averaged: %s" % [rule], rule.dropped == [10, 95] and rule.counted == [50, 60, 70, 80] and rule.score == 65.0) and ok
	var final := func(judge_seed: int) -> Dictionary:
		var p = Judging.new(judge_seed, {})
		var j = Events.Judged.new("big_air", p.score)
		var panels := []
		for run in [_jump(1, _air(["Backflip", "720", "Mute"], 720.0, -360.0, 1.0)), _jump(2, _air(["Backflip", "720", "Mute"], 720.0, -360.0, 1.0)),
				_jump(3, _air(["1080"], 1080.0, 0.0, 0.0, 1.4, 2.0, false))]:
			j.add(run)
			panels.append(p.last)
		return {"panels": panels, "scores": j.runs.map(func(r): return r.score), "result": j.result()}
	var a: Dictionary = final.call(2026)
	var b: Dictionary = final.call(2026)
	var other: Dictionary = final.call(7)
	var marks := func(run: Dictionary) -> Array:
		return run.panels.map(func(p): return p.judges)
	print("    seed 2026: %s -> %s, %.2f" % [marks.call(a), a.scores, a.result])
	print("    seed 7: %s -> %s, %.2f" % [marks.call(other), other.scores, other.result])
	ok = _check("the same seed scores the same", marks.call(a) == marks.call(b) and a.scores == b.scores and a.result == b.result) and ok
	ok = _check("another seed marks differently", marks.call(a) != marks.call(other)) and ok
	var dropped := true
	for p in a.panels:  # the rule itself is checked on fixed marks above
		dropped = dropped and p.judges.size() == 6 and is_equal_approx(p.score, Judging.panel_score(p.judges).score)
	ok = _check("each jump: six judges, scored by the panel rule", dropped) and ok
	ok = _check("a repeat's variety and progression drop: %.0f, %.0f; %.0f, %.0f" % [a.panels[0].criteria.variety, a.panels[0].criteria.progression,
			a.panels[1].criteria.variety, a.panels[1].criteria.progression], a.panels[1].criteria.variety < a.panels[0].criteria.variety
			and a.panels[1].criteria.progression < a.panels[0].criteria.progression) and ok
	var top: float = maxf(a.scores[0], a.scores[1])
	ok = _check("a repeated trick counts once: %.2f + %.2f = %.2f, not the two of the same trick (%.2f)" % [top, a.scores[2], a.result, a.scores[0] + a.scores[1]],
			is_equal_approx(a.result, top + a.scores[2])) and ok
	return ok


## A slopestyle run: the criteria come out as they should, each move of the run moving its own. Every
## panel here has the same seed and run, so its noise cancels in a comparison.
func _slopestyle_panel() -> bool:
	print("slopestyle, scripted")
	var ok := true
	var judge := func(airs: Array, crashes := [], rails := [], known := {}) -> Dictionary:
		var p = Judging.new(5, known)
		p.score({"format": "slopestyle", "run": 1, "airs": airs, "crashes": crashes, "grinds": rails, "wall_rides": [], "manuals": []})
		return p.last
	var run := [_air(["360"], 360.0), _air(["Backflip"], 0.0, -360.0), _air(["540", "Mute"], 540.0, 0.0, 0.5)]
	var plain: Dictionary = judge.call(run)
	print("    %s -> %s, %.2f" % [plain.criteria, plain.judges, plain.score])
	var harder: Dictionary = judge.call(run + [_air(["1080", "Double backflip"], 1080.0, -720.0)])
	ok = _check("a harder trick: difficulty up (%.1f, %.1f)" % [plain.criteria.difficulty, harder.criteria.difficulty], harder.criteria.difficulty > plain.criteria.difficulty) and ok
	var hard: Dictionary = judge.call(run.map(func(a): return _air(a.tricks, a.spin_deg, a.flip_deg, 0.0, 2.6, 3.0, true, "hard")))
	ok = _check("hard landings: execution down (%.1f, %.1f)" % [plain.criteria.execution, hard.criteria.execution], hard.criteria.execution < plain.criteria.execution) and ok
	var low: Dictionary = judge.call(run.map(func(a): return _air(a.tricks, a.spin_deg, a.flip_deg, 0.0, 1.2, 1.0, false)))
	ok = _check("low and short of the sweet spot: amplitude down (%.1f, %.1f)" % [plain.criteria.amplitude, low.criteria.amplitude], low.criteria.amplitude < plain.criteria.amplitude) and ok
	var one: Dictionary = judge.call([_air(["360"], 360.0), _air(["360"], 360.0), _air(["360"], 360.0)])
	ok = _check("one trick three times: variety down (%.1f, %.1f)" % [plain.criteria.variety, one.criteria.variety], one.criteria.variety < plain.criteria.variety) and ok
	var old: Dictionary = judge.call(run, [], [], {"360": true, "Backflip": true})
	ok = _check("tricks known to the career: progression down (%.1f, %.1f)" % [plain.criteria.progression, old.criteria.progression], old.criteria.progression < plain.criteria.progression) and ok
	var fell: Dictionary = judge.call(run, [{"why": "efh", "efh": 4.0}])
	ok = _check("a crash caps the impression: %.2f" % fell.score, fell.score <= Judging.CRASH_CAP + Judging.NOISE) and ok
	var known := {}
	judge.call(run, [], [], known)
	ok = _check("what it landed is known after: %s" % [known.keys()], known.size() == 3 and known.has("540 + Mute")) and ok
	# A trick that crashed wasn't landed: it isn't known after, and landing it next counts as new.
	var career := {}
	var fell_at := _air(["Backflip"], 0.0, -360.0, 0.0, 1.2, 3.0, true, "crash")
	var crash_run: Dictionary = judge.call([_air(["360"], 360.0), fell_at], [{"why": "tilted", "efh": 1.2}], [], career)
	var landed_run: Dictionary = judge.call([_air(["Backflip"], 0.0, -360.0)], [], [], career)
	ok = _check("a crashed Backflip isn't landed: progression %.0f, then %.0f on landing it; known %s" % [crash_run.criteria.progression, landed_run.criteria.progression, career.keys()],
			crash_run.criteria.progression == 100.0 and landed_run.criteria.progression == 100.0 and career.has("Backflip") and career.size() == 2) and ok
	var crash_only := {}
	judge.call([fell_at], [{"why": "tilted", "efh": 1.2}], [], crash_only)
	ok = _check("a run that only crashes it leaves the career's list empty: %s" % [crash_only.keys()], crash_only.is_empty()) and ok
	var bad = Judging.new(5, {})
	bad.score(_jump(1, fell_at))
	ok = _check("nor does a crashed jump count as an earlier trick of the final: %s" % [bad.earlier], bad.earlier.is_empty()) and ok
	return ok


## A scripted ride down a 38° face, seen by Judging.Watch frame by frame: 2 s still at the gate (no
## deduction), 60 s at 12 m/s with the skis along the fall line, and stop_s stopped and slip_s side-slipping.
static func _watched(stop_s := 0.0, slip_s := 0.0) -> Judging.Watch:
	var w := Judging.Watch.new()
	var dt := 1.0 / 60.0
	var pitch := deg_to_rad(38.0)
	var n := Vector3(0.0, cos(pitch), -sin(pitch))
	var fwd := Vector3(0.0, -sin(pitch), -cos(pitch))
	var flat := Vector3.FORWARD
	for i in 120:
		w.frame(Vector3.ZERO, flat, n, 0.0, true, false, dt)
	for i in 30 * 60:
		w.frame(fwd * 12.0, flat, n, 0.0, true, false, dt)
	for i in roundi(stop_s * 60.0):
		w.frame(Vector3.ZERO, flat, n, 0.0, true, false, dt)
	for i in roundi(slip_s * 60.0):
		w.frame(fwd.cross(n) * 3.0, flat, n, 0.0, true, false, dt)  # straight across the skis
	for i in 30 * 60:
		w.frame(fwd * 12.0, flat, n, 0.0, true, false, dt)
	return w


static func _freeride_run(w: Judging.Watch, seed_no := 11) -> Dictionary:
	var p = Judging.new(seed_no, {})
	p.score(w.run("freeride", 1))
	return p.last


## A freeride scored the FWT's way: a stop of 3 s takes 3 points off every judge, and the rest of its
## deductions come off by their bands.
func _freeride_panel() -> bool:
	print("freeride, scripted")
	var ok := true
	var clean := _freeride_run(_watched())
	print("    %s -> %s, %.2f" % [clean.criteria, clean.judges, clean.score])
	var moved := 0.0
	for k in clean.criteria:
		moved += 10.0 * clean.criteria[k]
	ok = _check("each judge starts at 50 and moves on the five criteria: 50 %+.1f, marks %s" % [moved, clean.judges],
			clean.judges.all(func(j): return absf(j - (50.0 + moved)) <= Judging.NOISE + 0.5) and clean.criteria.size() == 5) and ok
	ok = _check("no stop, nothing off: the 2 s at the gate don't count", clean.deductions.total == 0) and ok
	var stopped := _freeride_run(_watched(3.0))
	ok = _check("a stop of 3 s loses 3 points: %.2f, %.2f; marks %s, %s" % [clean.score, stopped.score, clean.judges, stopped.judges],
			stopped.deductions.stops == 3 and is_equal_approx(clean.score - stopped.score, 3.0)
			and range(6).all(func(i): return clean.judges[i] - stopped.judges[i] == 3)) and ok
	var slipped := _freeride_run(_watched(0.0, 3.0))
	ok = _check("side-slipping 3 s loses 3 too: %.2f" % slipped.score, slipped.deductions.stops == 3 and is_equal_approx(clean.score - slipped.score, 3.0)) and ok
	var bands := [[Judging.deductions({}, [{"result": "hard", "efh": 1.6}], []).hand_drags, 1],
			[Judging.deductions({}, [{"result": "hard", "efh": 3.0}], []).hand_drags, 3],
			[Judging.deductions({}, [], [{"efh": 3.1}]).crashes, 15],
			[Judging.deductions({}, [], [{"efh": 7.0}]).crashes, 20],
			[Judging.deductions({}, [], [{"into": 16.0}]).crashes, 20],
			[Judging.deductions({"stopped_s": 2.9}, [], []).stops, 2]]
	ok = _check("the FWT's bands: a hand drag 1-3, a crash 15-20, whole seconds: %s" % [bands], bands.all(func(b): return b[0] == b[1])) and ok
	# Getting up after a crash: the moment it takes to get going isn't a stop, but standing there is.
	var up := Judging.Watch.new()
	var dt := 1.0 / 60.0
	var going := func(still_s: float) -> void:
		up.frame(Vector3.ZERO, Vector3.FORWARD, Vector3.UP, 0.0, true, true, dt)
		for i in roundi(still_s * 60.0):
			up.frame(Vector3.ZERO, Vector3.FORWARD, Vector3.UP, 0.0, true, false, dt)
		up.frame(Vector3.FORWARD * 5.0, Vector3.FORWARD, Vector3.UP, 0.0, true, false, dt)
	going.call(0.2)
	var after_short := up.stopped_s
	going.call(4.0)
	ok = _check("up after a crash: 0.2 s to get going is no stop (%.2f s), 4 s standing is 3 of them (%.2f s)" % [after_short, up.stopped_s],
			after_short == 0.0 and absf(up.stopped_s - 3.0) < 0.05) and ok
	var w := _watched()
	w.airs = [_air(["360"], 360.0, 0.0, 0.0, 2.6, 3.0, false, "hard")]
	w.crashes = [{"why": "efh", "efh": 6.0}]
	var rough := _freeride_run(w)
	ok = _check("a hand drag and a crash come off: %s, %.2f" % [rough.deductions, rough.score], rough.deductions.total == 2 + 20 and rough.score < clean.score - 22.0) and ok
	return ok


## Rides under the autopilot and does scripted tricks in the air: a spin to spin_deg and a flip to
## flip_deg, and a grab held grab_s, as a player's keys would. Off the snow its steering still lines
## the skis up for the landing.
class TrickDriver:
	var pilot
	var spin_deg := 0.0
	var flip_deg := 0.0
	var grab_s := 0.0

	func _init(c, spin: float, flip: float, grab: float) -> void:
		pilot = Autopilot.new(c)
		spin_deg = spin
		flip_deg = flip
		grab_s = grab

	func drive(r, delta: float) -> void:
		pilot.drive(r, delta)
		if r.on_snow:
			return
		r.spin = signf(spin_deg) if absf(rad_to_deg(r._air_yaw)) < absf(spin_deg) else 0.0
		r.flip = signf(flip_deg) if absf(rad_to_deg(r._air_pitch)) < absf(flip_deg) else 0.0
		r.grab = r.air_s < grab_s


## The judges on J1's jump: three jumps with real tricks, a 360 with a grab twice and then a backflip.
## The landing's height and sweet spot come from the ride, and the repeat counts once.
func _big_air_judged(ride: Node) -> bool:
	print("Lumen Field big air, judged")
	var ok := true
	ride.score_hook = ride.judged_ride.judge
	ride.judge_seed = 2026
	var tricks := [[360.0, 0.0, 0.7], [360.0, 0.0, 0.7], [0.0, -360.0, 0.0]]
	ride.start_event(_event(ride, "lumen_big_air"))
	var airs := []
	var panels := []
	for k in 3:
		if k > 0:
			ride.next_run()
		while ride.state == ride.State.COUNT:
			await physics_frame
		ride.rider.driver = TrickDriver.new(ride.course, tricks[k][0], tricks[k][1], tricks[k][2])
		var t := 0.0
		while ride.result_state not in [ride.Result.READY_NEXT, ride.Result.OVER] and t < 120.0:
			await physics_frame
			t += 1.0 / Engine.physics_ticks_per_second
		var a: Array = ride.scoring.watch.airs.filter(func(x): return not x.tricks.is_empty())
		airs.append(a)
		panels.append(ride.judged_ride.panel.last)
		print("    jump %d in %.1f s: %s" % [k + 1, t, a.map(func(x): return "%s, %.2f m up (of %.2f), EFH %.2f, %s%s" % [Judging.trick_of(x), x.height_m, x.top_m, x.efh, x.result, ", sweet" if x.sweet else ""])])
		print("      %s -> %s, %.2f; %s" % [ride.judged_ride.panel.last.criteria, ride.judged_ride.panel.last.judges, ride.judged_ride.panel.last.score, ride.hud.middle.text.replace("
", " | ")])
	var j = ride.judged_ride.judged
	var scores: Array = j.runs.map(func(r): return r.score)
	var names: Array = j.runs.map(func(r): return r.trick)
	ok = _check("3 jumps judged, landed with their tricks: %s" % [names], j.done() and ride.result_state == ride.Result.OVER and names[0] == names[1] and names[0] != names[2] and names[2] == "Backflip"
			and names[0].contains("360")) and ok
	ok = _check("off J1's lip they go up, against its top (%.2f m): %.2f, %.2f, %.2f m" % [airs[0][0].top_m, airs[0][0].height_m, airs[1][0].height_m, airs[2][0].height_m],
			airs.all(func(a): return a.size() == 1 and a[0].height_m > 1.0 and a[0].height_m < 2.0 * a[0].top_m)) and ok
	var best: float = maxf(scores[0], scores[1]) + scores[2]
	ok = _check("the repeat counts once: %s -> %.2f" % [scores, j.result()], is_equal_approx(j.result(), best) and scores.all(func(s): return s > 0.0)) and ok
	ok = _check("its best kept, the tricks known to the career: %s, %s" % [ride.career.best.get("lumen_big_air", {}), ride.career.tricks.keys()],
			is_equal_approx(ride.career.best.get("lumen_big_air", {}).get("score", 0.0), maxf(95.0, best)) and ride.career.tricks.has("Backflip")) and ok
	return ok


## Stands the rider on the snow at arc length at of the line, as if it had ridden or been put back there.
func _stand_at(ride: Node, at: float) -> void:
	ride.respawn(at)
	ride.rider.on_snow = true
	await physics_frame
	await physics_frame


## Going back in a judged slopestyle pays nothing: ground scores once. Landings are scripted on the rider's
## signals at places along Kinnear Park's line, with the first kicker's lip at 358 m.
func _slopestyle_going_back(ride: Node) -> bool:
	print("Kinnear Park slopestyle, going back")
	var ok := true
	ride.score_hook = ride.judged_ride.judge
	ride.judge_seed = 2026
	ride.start_event(_event(ride, "kinnear_slopestyle"))
	ride.count = 0.0
	while ride.state == ride.State.COUNT:
		await physics_frame
	ride.hold_rider(ride.Hold.PAUSE, true)  # still where it is put: a hold the test owns, let go for the real ride below
	var w = ride.scoring.watch
	var r: CharacterBody3D = ride.rider
	var air := func(name: String, spin: float) -> Dictionary:
		return {"t": 0.0, "pos": r.global_position, "air_s": 1.0, "efh": 1.2, "v_perp": 4.8, "speed": 10.0, "result": "clean", "why": "",
				"tilt_deg": 2.0, "yaw_deg": 2.0, "switch": false, "spin_deg": spin, "flip_deg": 0.0, "grabs": [], "tricks": [name]}
	await _stand_at(ride, 370.0)
	r.landed.emit(air.call("1080", 1080.0))
	ok = _check("first time over the ground, 370 m along: the 1080 counts", w.fresh and w.airs.size() == 1) and ok
	await _stand_at(ride, 300.0)
	r.landed.emit(air.call("1080", 1080.0))
	r.grinded.emit({"t": 0.0, "pos": r.global_position, "length_m": 10.0, "end": "end", "spot_id": 0, "kind": "rail", "spot_name": "", "s": 1.0, "v_in": 8.0, "v_out": 7.0})
	ok = _check("R to 300 m: the kicker hit again counts for nothing, nor a rail, and the HUD says so ('%s')" % ride.hud.trick_text,
			not w.fresh and w.airs.size() == 1 and w.grinds.is_empty() and ride.hud.trick_text.contains("no score")) and ok
	r.wall_rode.emit({"t": 0.0, "s": 1.0, "name": "Wall ride", "side": 1.0, "speed": 9.0, "into": 0.5, "distance_m": 6.0, "height_m": 1.0, "collider": "", "why": ""})
	r.manualled.emit({"t": 0.0, "pos": r.global_position, "s": 1.5, "name": "Manual", "lost": false})
	ok = _check("nor a wall ride or a manual, and each of the four counts as replayed (%d): the judges' Watch keeps the rule for every kind of hit"
			% w.replayed, w.wall_rides.is_empty() and w.manuals.is_empty() and w.replayed == 4) and ok
	await _stand_at(ride, 360.0)
	r.landed.emit(air.call("1080", 1080.0))
	ok = _check("nor taking off from 360 m, short of the 370 m reached", not w.fresh and w.airs.size() == 1) and ok
	await _stand_at(ride, 400.0)
	r.landed.emit(air.call("360", 360.0))
	ok = _check("past the furthest reached, 400 m along: hits count again", w.fresh and w.airs.size() == 2) and ok
	r.crashed.emit({"t": 0.0, "pos": r.global_position, "why": "tilted", "efh": 1.2})
	await _stand_at(ride, 300.0)
	r.crashed.emit({"t": 0.0, "pos": r.global_position, "why": "tilted", "efh": 1.2})
	ok = _check("a crash on ground ridden already still counts, so going back costs", w.crashes.size() == 2) and ok
	ride.finish()
	var d: float = ride.judged_ride.panel.last.criteria.difficulty
	ok = _check("the run's difficulty counts the 1080 once: %.2f, not %.2f" % [d, (48.0 + 48.0 + 16.0) / 6.0], is_equal_approx(d, (48.0 + 16.0) / 6.0)) and ok
	# The rule mustn't cost a run that only goes forward: ridden down the real line with a 360 off each air,
	# the line never reads as going back and no hit is lost.
	ride.hold_rider(ride.Hold.PAUSE, false)
	ride.next_run()
	ride.count = 0.0
	while ride.state == ride.State.COUNT:
		await physics_frame
	w = ride.scoring.watch
	r.driver = TrickDriver.new(ride.course, 360.0, 0.0, 0.0)
	var t := 0.0
	var back := 0.0
	var stale := 0
	while ride.state == ride.State.RIDE and t < 240.0:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		back = maxf(back, w.furthest_s - w.at_s)
		stale += int(not w.fresh)
	var hits: Array = w.airs.filter(func(x): return not x.tricks.is_empty())
	print("    ridden in %.1f s: %s" % [t, hits.map(func(x): return "%s, %.2f m up (of %.2f), EFH %.2f, %s%s" % [Judging.trick_of(x), x.height_m, x.top_m, x.efh, x.result, ", sweet" if x.sweet else ""])])
	print("    %s -> %s, %.2f" % [ride.judged_ride.panel.last.criteria, ride.judged_ride.panel.last.judges, ride.judged_ride.panel.last.score])
	ok = _check("ridden forward: at most %.2f m back on the line, %d frames off new ground, %d hits void, %d counted" % [back, stale, w.replayed, hits.size()],
			ride.result_state == ride.Result.OVER and stale == 0 and w.replayed == 0 and hits.size() >= 1 and back <= Judging.BACK_M) and ok
	return ok


## The big air on J1's jump: three runs of its course, each scored by a scripted hook. The autopilot
## does no tricks, so its three jumps are one trick and only the best counts.
func _big_air(ride: Node) -> bool:
	print("Lumen Field big air")
	var ok := true
	var scores := [95.0, 92.0, 40.0]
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
			ride.next_run()
		ok = await _ride_stage(ride) and ok
	var j = ride.judged_ride.judged
	var medal: String = ride.career.medals.get("lumen_big_air", "")
	var tricks: Array = j.runs.map(func(r): return "'%s'" % r.trick)
	var falls: Array = seen.map(func(r): return r.crashes.map(func(c): return "%s %.1f m EFH" % [c.why, c.get("efh", 0.0)]))
	ok = _check("3 jumps through the hook (tricks %s, falls %s): %.0f counts, %s" % [tricks, falls, j.result(), medal],
			seen.size() == 3 and j.done() and ride.result_state == ride.Result.OVER and j.result() == 95.0 and medal == "bronze"
			and seen.all(func(r): return r.time_s < INF and r.has("landings"))) and ok
	return ok


## L4's picker on Seattle. Closed: over the first run, Seattle's events that aren't races and one closed fold of its
## races; each other map's events in a closed fold beside its bus. Open, a fold shows its buttons with the text they
## had before it; a medal shows on a closed fold; a fold stays as left through a rider pick and a refill; and a race
## starts from its button. With no Maps autoload the other maps' events stay over the runs, and the races still fold.
func _picker_folds(ride: Node) -> bool:
	var ok := true
	var list: Array = ride.events_data.events
	var own: Array = list.filter(func(e): return e.venue == "seattle" and e.format != "race")
	var races: Array = list.filter(func(e): return e.venue == "seattle" and e.format == "race")
	var shown := _shown_events(ride.picker.event_list)
	var folds: Array = ride.picker.event_list.find_children("Fold_*", "", true, false)
	ok = _check("closed, over the first run: Seattle's %d events that aren't races of events.json's %d (%s), and one closed fold '%s'"
			% [shown.size(), own.size(), ", ".join(PackedStringArray(shown)), folds.map(func(f): return f.get_node("Toggle").text.strip_edges())],
			ride.picker.visible and shown == _button_names(ride, own) and folds.size() == 1 and folds[0].name == "Fold_races_seattle"
			and not folds[0].get_node("Items").visible) and ok
	ok = _check("and under the runs no event shown while the folds are closed", _shown_events(ride.picker.menu_list).is_empty()) and ok
	# The races: open, each as it read before the fold, and pressing one starts it.
	var fold: Node = ride.picker.event_list.get_node("Fold_races_seattle")
	var toggle: Button = fold.get_node("Toggle")
	ok = _check("the races' fold counts them: '%s'" % toggle.text.strip_edges(), _plain(toggle.text).contains("Races: %d" % races.size())) and ok
	toggle.button_pressed = true
	var as_before := races.filter(func(e):
		var b: Button = fold.find_child("Event_" + e.id, true, false)
		return (b and not b.disabled and _plain(b.text) == "    %s   %s%s" % [e.name, ride.picker.event_line(e), ride.picker.event_results(e)]
				and _plain(b.text).contains("race, %d rivals, %.2f km" % [ride.events_data.race_rivals.size(), ride.picker.event_m(e) / 1000.0])))
	ok = _check("open, the %d races shown (%s), each open and reading as before ('%s')" % [races.size(), _shown_events(fold).size(),
			fold.find_child("Event_" + races[0].id, true, false).text.strip_edges()],
			_shown_events(fold) == _button_names(ride, races) and as_before.size() == races.size() and toggle.text.contains("▾")) and ok
	var e: Dictionary = races.reduce(func(a, x): return x if ride.picker.event_m(x) < ride.picker.event_m(a) else a)  # the shortest: least ground to lay
	fold.find_child("Event_" + e.id, true, false).pressed.emit()
	ok = _check("pressing %s's button starts it: %s, stage %s, %d rivals" % [e.name, ride.active_event.get("id", ""), ride.stage, ride.others.size()],
			ride.active_event.get("id", "") == e.id and ride.stage == "race" and ride.course == ride.course_named(e.course)
			and ride.others.size() == ride.events_data.race_rivals.size()) and ok
	ride.show_menu()
	await process_frame  # its deferred focus lands before the refills below free the row it picked
	fold = ride.picker.event_list.get_node("Fold_races_seattle")
	ok = _check("back at the picker the races' fold is still open", fold.get_node("Items").visible and fold.get_node("Toggle").button_pressed) and ok
	# Each bus: beside it, its map's events, closed; open, each greyed "by bus" with its length, as before.
	for r in ride.maps.departures():
		var at: Array = list.filter(func(x): return x.venue == r.key)
		var bus: Button = ride.picker.menu_list.get_node_or_null("Bus_%s" % r.key)
		var f: Node = ride.picker.menu_list.get_node_or_null("Fold_bus_%s" % r.key)
		if bus == null or f == null:
			ok = _check("%s: a bus (%s) and its events' fold (%s)" % [r.title, bus, f], false) and ok
			continue
		var t: Button = f.get_node("Toggle")
		var closed: bool = not f.get_node("Items").visible and _shown_events(f).is_empty()
		var said := t.text.strip_edges()
		t.button_pressed = true
		var greyed := at.filter(func(x):
			for kind in x.get("riders", [""]):
				var b: Button = f.find_child("Event_" + ride.career_id(x, kind), true, false)
				if not (b and b.disabled and _plain(b.text) == "    %s   %s   (by bus)%s" % [x.name, ride.picker.event_line(x, kind), ride.picker.event_results(x, kind)]
						and (not x.has("length_m") or _plain(b.text).contains("%.2f km" % (x.length_m / 1000.0)))):
					return false
			return true)
		ok = _check("%s: the fold beside its bus, closed ('%s'); open, its %d event buttons greyed by bus as before" % [r.title, said, _button_names(ride, at).size()],
				f.get_index() == bus.get_index() + 1 and closed and _shown_events(f) == _button_names(ride, at)
				and greyed.size() == at.size() and _plain(t.text).contains(": %d" % _button_names(ride, at).size())) and ok
		t.button_pressed = false
	# A medal held in a closed fold shows on it, an assisted one too.
	ride.picker.event_list.get_node("Fold_races_seattle/Toggle").button_pressed = false
	var bus_key: String = ride.maps.departures()[0].key
	var away_id: String = ride.career_id(list.filter(func(x): return x.venue == bus_key)[0], "")
	var assisted := Bests.key_in(away_id, Bests.ASSISTED)
	ride.career.medals[races[0].id] = "gold"
	ride.career.medals[assisted] = "silver"
	ride.picker.fill_runs()
	var races_said: String = _plain(ride.picker.event_list.get_node("Fold_races_seattle/Toggle").text)
	var bus_said: String = _plain(ride.picker.menu_list.get_node("Fold_bus_%s/Toggle" % bus_key).text)
	ok = _check("a medal held shows on its closed fold: '%s', '%s'" % [races_said.strip_edges(), bus_said.strip_edges()],
			races_said.ends_with("   Gold 1") and bus_said.ends_with("   Silver 1") and _shown_events(ride.picker).size() == own.size()) and ok
	ride.career.medals.erase(races[0].id)
	ride.career.medals.erase(assisted)
	# Through a rider pick: the races' fold left open stays open, the buses' left closed stay closed.
	var kind: String = ride._picked_kind
	var other: String = ride.profiles[1].kind if ride.profiles[0].kind == kind else ride.profiles[0].kind
	ride.picker.event_list.get_node("Fold_races_seattle/Toggle").button_pressed = true
	ride.pick_rider(other)
	var open_after := ride.picker.event_list.get_node("Fold_races_seattle/Items").visible as bool
	var shut_after: bool = ride.picker.menu_list.find_children("Fold_bus_*", "", false, false).all(func(x): return not x.get_node("Items").visible)
	ride.picker.event_list.get_node("Fold_races_seattle/Toggle").button_pressed = false
	ride.pick_rider(kind)
	ok = _check("through a rider pick (%s, then back to %s) a fold stays as it was left: open, closed, then closed again" % [other, kind],
			open_after and shut_after and not ride.picker.event_list.get_node("Fold_races_seattle/Items").visible) and ok
	# With no Maps autoload, as some tests run: the other maps' events over the runs, greyed by bus, and the races folded.
	var maps: Node = ride.maps
	ride.maps = null
	ride.picker.fill_runs()
	var away: Array = list.filter(func(x): return x.venue != "seattle")
	var listed: Array = _button_names(ride, away).filter(func(n): return ride.picker.event_list.has_node(n) and ride.picker.event_list.get_node(n).disabled)
	ok = _check("no Maps: the other maps' %d events listed over the runs as before, greyed; the races still folded" % listed.size(),
			listed.size() == _button_names(ride, away).size() and ride.picker.event_list.has_node("Fold_races_seattle")
			and not ride.picker.event_list.get_node("Fold_races_seattle/Items").visible) and ok
	ride.maps = maps
	ride.picker.fill_runs()
	ride._use_profile("ski")
	return ok


## The Event_ buttons under box a player can see, in the order they show.
func _shown_events(box: Node) -> Array:
	return box.find_children("Event_*", "Button", true, false).filter(func(b): return b.is_visible_in_tree()).map(func(b): return String(b.name))


## The picker's button names for these events: one each, or one per rider of its own.
func _button_names(ride: Node, events: Array) -> Array:
	var out := []
	for e in events:
		for kind in e.get("riders", [""]):
			out.append("Event_" + ride.career_id(e, kind))
	return out


func _freeride() -> bool:
	print("Cowboy Cliffs freeride")
	var ok := true
	var scene := await _load("res://resorts/stevens/stevens.tscn")
	var ride: Node = scene.get_node("Ride")
	var e := _event(ride, "cowboy_freeride")
	ride.judge_seed = 2026  # the panel's noise as the big air's is, so the score below repeats
	var b: Button = ride.picker.event_list.get_node_or_null("Event_cowboy_freeride")
	ok = _check("menu at Stevens: the freeride open", b and not b.disabled) and ok
	ride.start_event(e)
	var gate: Vector3 = ride.course.point_at(e.gate_s_m)
	var arch: Vector3 = ride.course.point_at(e.arch_s_m)
	await physics_frame
	var off_gate := _flat(ride.rider.global_position - gate).length()
	ok = _check("starts at its gate: %.2f m from it, %.0f m over the arch" % [off_gate, gate.y - arch.y],
			ride.state == ride.State.COUNT and off_gate < 1.0) and ok
	ok = _check("no poles along the line, a start gate and a finish arch", ride.markers.get_child_count() == 2) and ok
	while ride.state == ride.State.COUNT:
		await physics_frame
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
	ok = _check("finishes at its arch: %.1f s, %.1f m across it, %.1f m from the line at most, put back %d times"
			% [ride.clock, through, far, ride.respawns],
			ride.state == ride.State.DONE and ride.player_finish < INF and absf(through) <= ride.freeride_ride.FINISH_HALF_W
			and _flat(p - arch).length() < 30.0 and ride.respawns == 0) and ok
	ok = _check("freeride time in the career file (%s)" % ride.career.best.get("cowboy_freeride", {}),
			ride.career.best.get("cowboy_freeride", {}).has("time_s")) and ok
	var marks: Dictionary = ride.judged_ride.panel.last
	print("    %s -> %s, %.2f off %s; %s" % [marks.criteria, marks.judges, marks.deductions.total, marks.deductions, ride.scoring.watch.stats()])
	ok = _check("the judges score the ride: %.2f, kept in the career file; '%s'" % [marks.score, ride.hud.middle.text.replace("\n", " | ")],
			marks.judges.size() == 6 and marks.score >= 0.0 and marks.score <= 100.0
			and is_equal_approx(ride.career.best.get("cowboy_freeride", {}).get("score", -1.0), marks.score)) and ok
	ok = _check("a freeride has no line to go back along: nothing it does is on ground ridden already",
			ride.scoring.watch.furthest_s == 0.0 and ride.scoring.watch.replayed == 0) and ok
	# Off the line: 100 m across the face from it, the rider rides on where it is.
	ride.next_run()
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
			and not ride.hud.middle.text.contains("Off the course")) and ok
	scene.queue_free()
	await process_frame
	return ok


## Rides the stage the ride is counting down to, under the autopilot, until its result is in.
func _ride_stage(ride: Node, heat := false) -> bool:
	while ride.state == ride.State.COUNT:
		await physics_frame
	if not ride.autopilot_on:
		ride.toggle_autopilot()
	var t := 0.0
	var hud := not heat
	var looked := false
	var limit: float = ride.course.length / 2.0 + 300.0
	while ride.result_state not in [ride.Result.READY_NEXT, ride.Result.OVER] and t < limit:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		if heat and t >= 20.0 and not looked:
			looked = true
			var along := ["you %.0f m" % ride.s]
			for o in ride.others:
				along.append("%s %.0f m" % [o.name, o.s])
			hud = _check("the heat's places on the HUD at 20 s: %s (%s)" % [ride.hud.positions.text.replace("\n", " | "),
					", ".join(PackedStringArray(along))], ride.hud.positions.text.split("\n").size() == 4)
	print("    %.1f s ridden: %s" % [t, ride.hud.middle.text.replace("\n", " | ")])
	return ride.result_state in [ride.Result.READY_NEXT, ride.Result.OVER] and hud


## Each wall hit by the riders on the course before it finished, the rider among them: past the line it brakes
## with nothing to steer it, and courses end in front of buildings.
func _wall_hits(ride: Node) -> Array:
	var out := []
	for r in [{"name": "You", "rider": ride.rider}] + ride.others:
		for h in r.rider.impacts:
			if r.name != "You" or h.t <= ride.player_finish:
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


## A career keeps a clean and an assisted best and medal of each event, and says which; an old file's marked
## qualification loads as assisted, and everything else in it as clean.
func _career_categories() -> bool:
	var path := Events.career_path.get_base_dir().path_join("categories.json")
	var old := FileAccess.open(path, FileAccess.WRITE)
	old.store_string(JSON.stringify({"medals": {"x": "silver"}, "best": {"x": {"score": 50.0, "time_s": 70.0, "qualification_s": 60.0, "qualification_boosted": true}}}))
	old.close()
	var c = Events.Career.new(path)
	var b: Dictionary = c.best.x
	var ok := _check("an old career: the marked qualification assisted, the rest clean (%s)" % b, not b.has("qualification_s") and not b.has("qualification_boosted")
			and b[Bests.key_in("qualification_s", Bests.ASSISTED)] == 60.0 and Bests.how(b, "qualification_s") == [Bests.BOOST] and b.score == 50.0 and b.time_s == 70.0)
	c.keep("x", "score", 90.0, true, [Bests.WEB])
	ok = _check("a score with a web goes beside the clean one", b.score == 50.0 and b[Bests.key_in("score", Bests.ASSISTED)] == 90.0) and ok
	c.keep("x", "score", 60.0, true)
	ok = _check("a clean one beats only the clean one", b.score == 60.0 and b[Bests.key_in("score", Bests.ASSISTED)] == 90.0) and ok
	c.award("x", "gold", [Bests.WEB])
	ok = _check("an assisted medal leaves the clean one: %s" % c.medal_line("x"), c.medals.x == "silver" and c.best_medal("x") == "gold"
			and c.medal_line("x").contains("Silver clean") and c.medal_line("x").contains("Gold assisted (web)")) and ok
	c.save()
	c.flush()
	var again = Events.Career.new(path)
	return _check("and all of it reads back", again.best.x.score == 60.0 and again.best.x[Bests.key_in("score", Bests.ASSISTED)] == 90.0
			and again.medals.x == "silver" and again.best_medal("x") == "gold") and ok


func _check(what: String, cond: bool) -> bool:
	print("  %s: %s" % [what, "ok" if cond else "FAIL"])
	return cond


## A run picker row's text as it reads: the picker keeps each count on one line with no-break spaces (run_picker.gd's
## whole(), task U7).
static func _plain(text: String) -> String:
	return text.replace("\u00a0", " ")
