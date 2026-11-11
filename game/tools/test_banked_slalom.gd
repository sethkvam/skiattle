# Headless check of the Legendary Banked Slalom (K3): the race's rules, its course, and its ride.
#   1. TimedRuns: the faster run counts, and a run that missed a gate doesn't;
#   2. on Baker: the course has its 23 gates and falls the 500 ft resort_spec.json reads as its vertical, within 5 %,
#      and its length is reported against the published figure (which it doesn't match: README);
#   3. the banks stand only while their course is ridden, so every other run keeps its ground;
#   4. the event ridden under the autopilot, two runs on the board and two on skis: the faster counts, each rider keeps
#      its own best in the career file, read back after Baker is loaded again, and the picker's rider comes back;
#   5. a rider who goes by a gate off the line is disqualified from that run;
#   6. a medal per category (the owner's call, I2): runs at given times, clean or boosted, earn the clean medal by the
#      fastest clean run and the assisted one by the fastest assisted run.
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_banked_slalom.gd
# The files it writes are in a scratch folder (tools/scratch.gd), never the player's.
extends SceneTree

const Events = preload("res://scripts/events.gd")
const Scratch = preload("res://tools/scratch.gd")
const Features = preload("res://scripts/features.gd")
const Bests = preload("res://scripts/bests.gd")

const SCENE := "res://resorts/baker/baker.tscn"
const ID := "legendary_banked_slalom"
const ID_SKI := "legendary_banked_slalom_ski"
const COURSE := "Legendary Banked Slalom"
const VERTICAL_M := 152.4  # 500 ft, resort_spec.json's banked_slalom.vertical_m
const LENGTH_M := 152.4    # 500 ft, the length the sources give: length_note there says why it can't be
const TURNS := 23

var _kept := {}  # career id -> the best time each rider's event kept


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	Scratch.saves()
	var ok := _rules()
	var ride := await _load()
	ok = _course(ride) and ok
	ok = await _banks(ride) and ok
	var t1 := Time.get_ticks_msec()
	ok = await _event(ride, "snowboard", "", ID) and ok
	print("  on the board in %.1fs" % ((Time.get_ticks_msec() - t1) / 1000.0))
	t1 = Time.get_ticks_msec()
	ok = await _event(ride, "ski", "ski", ID_SKI) and ok
	print("  on skis in %.1fs" % ((Time.get_ticks_msec() - t1) / 1000.0))
	ok = _check("the picker's rider is back after the events (%s)" % ride.profile.kind, ride.profile.kind == ride._picked_kind) and ok
	ride.get_parent().queue_free()
	await process_frame
	ride = await _load()
	var b: Dictionary = ride.career.best
	ok = _check("after a restart, a best per rider: board %s, skis %s" % [b.get(ID, {}), b.get(ID_SKI, {})],
			is_equal_approx(b.get(ID, {}).get("time_s", INF), _kept[ID])
			and is_equal_approx(b.get(ID_SKI, {}).get("time_s", INF), _kept[ID_SKI])) and ok
	ok = _check("the menu lists a button per rider",
			ride.picker.event_list.has_node("Event_%s" % ID) and ride.picker.event_list.has_node("Event_%s" % ID_SKI)) and ok
	t1 = Time.get_ticks_msec()
	ok = await _missed_gate(ride) and ok
	print("  missed gate in %.1fs" % ((Time.get_ticks_msec() - t1) / 1000.0))
	ok = await _medals_by_category(ride) and ok
	if FileAccess.file_exists(Events.career_path):
		DirAccess.remove_absolute(Events.career_path)
	print("banked slalom: %s in %.1fs" % ["PASS" if ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if ok else 1)


func _rules() -> bool:
	print("rules")
	var t = Events.TimedRuns.new(Events.RUNS["banked_slalom"])
	var ok := _check("no run yet: nothing counts", t.best() == INF and not t.done())
	t.add(80.0, 0)
	ok = _check("after one run, not done", not t.done() and t.best() == 80.0) and ok
	t.add(75.0, 0)
	ok = _check("two runs: done, the faster counts", t.done() and t.best() == 75.0) and ok
	var dq = Events.TimedRuns.new(2)
	dq.add(60.0, 1)
	dq.add(82.0, 0)
	ok = _check("a faster run that missed a gate doesn't count", dq.best() == 82.0) and ok
	var none = Events.TimedRuns.new(2)
	none.add(60.0, 1)
	none.add(61.0, 3)
	ok = _check("two disqualified runs: no time", none.best() == INF) and ok
	return ok


func _course(ride: Node) -> bool:
	print("the course")
	var c = ride.course_named(COURSE)
	if not _check("on the map", c != null):
		return false
	var fall: float = c.points[0].y - c.points[-1].y
	var drop := float(_path(ride, COURSE).get_meta("drop_m"))
	var ok := _check("%d gates, one a turn, in order" % c.gates.size(), c.gates.size() == TURNS)
	for i in range(1, c.gates.size()):
		ok = ok and c.gates[i] > c.gates[i - 1]
	ok = _check("gates in order, the last on the course", ok and c.gates[-1] < c.length) and ok
	ok = _check("ground falls %.1f m, within 5 %% of 500 ft read as its vertical (%.1f m)" % [drop, VERTICAL_M],
			absf(drop - VERTICAL_M) <= 0.05 * VERTICAL_M) and ok
	print("    the line falls %.1f m on the banks; %.1f m long, against the sources' 500 ft (%.1f m), %.1f times it: not a match (README)"
			% [fall, c.length, LENGTH_M, c.length / LENGTH_M])
	return ok


## The banks are there for their course and for nothing else, by ray straight down the line at a gate.
func _banks(ride: Node) -> bool:
	print("the banks")
	var scene: Node = ride.get_parent()
	var c = ride.course_named(COURSE)
	var at: Vector3 = c.point_at(c.gates[5])
	var body: StaticBody3D = scene.get_node("Features").get_child(0)
	var ok := _check("a banks body, off until its course is ridden", body.collision_layer == 0 and not body.visible)
	Features.set_course(scene, "Natural Halfpipe")
	ok = _check("off for another run", body.collision_layer == 0 and not body.visible) and ok
	Features.set_course(scene, COURSE)
	ok = _check("up for its own", body.collision_layer != 0 and body.visible) and ok
	for i in 3:
		await physics_frame
	var space := (scene as Node3D).get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 20.0, at + Vector3.DOWN * 20.0, 1)
	var hit := space.intersect_ray(ray)
	ok = _check("a ray meets the banks at gate 6", not hit.is_empty() and hit.collider == body) and ok
	Features.set_course(scene, "")
	for i in 3:
		await physics_frame
	hit = space.intersect_ray(ray)
	ok = _check("and no longer once they are down", hit.is_empty() or hit.collider != body) and ok
	return ok


## Rides the event's two runs under the autopilot on the rider of that kind (`arg`: start_event's).
func _event(ride: Node, kind: String, arg: String, id: String) -> bool:
	print("the event on %s" % kind)
	ride.start_event(_entry(ride), arg)
	var ok := _check("rider: %s" % ride.profile.kind, ride.profile.kind == kind)
	ride.toggle_autopilot()
	var times := []
	for run in 2:
		var done := await _ride_run(ride)
		ok = _check("run %d finished in %s, %d gates missed" % [run + 1, ride.hud.time(ride.player_finish), ride.missed],
				done and ride.missed == 0 and ride.next_gate == TURNS) and ok
		times.append(ride.player_finish)
		if run == 0:
			ok = _check("after run 1, the next is ready", ride.result_state == ride.Result.READY_NEXT) and ok
			ride.next_run()
	ok = _check("the event is over", ride.result_state == ride.Result.OVER) and ok
	var best: float = ride.career.best.get(id, {}).get("time_s", INF)
	_kept[id] = best
	ok = _check("the faster of %s counts: %s kept" % [times, ride.hud.time(best)], is_equal_approx(best, minf(times[0], times[1]))) and ok
	print("    medal: %s (limits %s)" % [ride.career.medals.get(id, "none"), _entry(ride).medals_s])
	ride.career.flush()
	var kept = Events.Career.new(Events.career_path)
	ok = _check("in the career file", is_equal_approx(kept.best.get(id, {}).get("time_s", INF), best)) and ok
	ride.show_menu()
	return ok


## A gate gone by far off the line: the rider is moved aside just before it, and the run doesn't count.
func _missed_gate(ride: Node) -> bool:
	print("a missed gate")
	var before: float = ride.career.best[ID].time_s
	ride.start_event(_entry(ride), "")
	ride.toggle_autopilot()
	while ride.state != ride.State.RIDE:
		await physics_frame
	var c = ride.course
	ride.s = c.gates[0] + 0.5
	ride.next_gate = 0
	ride._pass_gates(Events.SLALOM_HALF_W + 2.0)
	var ok := _check("off the line at gate 1: missed", ride.missed == 1 and ride.next_gate == 1)
	ride.next_gate = 1
	ride.s = c.gates[1] + 0.5
	ride._pass_gates(Events.SLALOM_HALF_W - 1.0)
	ok = _check("through gate 2 inside its width: not missed", ride.missed == 1 and ride.next_gate == 2) and ok
	ride.s = 0.0
	ride.autopilot.s = 0.0
	var done := await _ride_run(ride)
	ok = _check("run 1 finished, disqualified (%d missed)" % ride.missed, done and ride.missed >= 1) and ok
	var t1: float = ride.player_finish
	ride.next_run()
	done = await _ride_run(ride)
	ok = _check("run 2 clean", done and ride.missed == 0) and ok
	var t2: float = ride.player_finish
	var counted: float = ride.judged_ride.judged.best()
	ok = _check("only the clean run counts: %s, not %s" % [ride.hud.time(t2), ride.hud.time(t1)], is_equal_approx(counted, t2)) and ok
	ok = _check("the career keeps the better of it and its old best",
			is_equal_approx(ride.career.best[ID].time_s, minf(before, t2))) and ok
	return ok


## The event's two runs at the times given, each clean or boosted, put in at the line by the script with no gate missed;
## then the career's medals in each category.
func _medals_by_category(ride: Node) -> bool:
	print("a medal per category")
	var e := _entry(ride)
	var limits: Dictionary = e.medals_s
	var assisted := Bests.key_in(ID, Bests.ASSISTED)
	var ridden := func(runs: Array) -> Array:
		ride.career.medals.erase(ID)
		ride.career.medals.erase(assisted)
		ride.start_event(e, "")
		for run: Array in runs:
			while ride.state != ride.State.RIDE:
				await physics_frame
			ride.hold_rider(ride.Hold.PAUSE, true)  # still while its time is written: a hold the test owns, let go once in
			ride.scoring.boost.used = run[1]
			ride.clock = run[0]
			ride.finish()
			ride.hold_rider(ride.Hold.PAUSE, false)
			if ride.result_state != ride.Result.OVER:
				ride.next_run()
		return [ride.career.medals.get(ID, ""), ride.career.medals.get(assisted, "")]
	var gold: float = limits.gold - 0.5
	var got: Array = await ridden.call([[gold, false], [gold - 1.0, true]])
	var ok := _check("clean %s at gold pace, then boosted %s: the clean gold and the assisted gold (%s)" % [ride.hud.time(gold),
			ride.hud.time(gold - 1.0), got], got == ["gold", "gold"])
	var bronze: float = limits.bronze - 0.5
	got = await ridden.call([[bronze, true], [gold, false]])
	ok = _check("boosted %s, then clean %s: the assisted medal by its own run, bronze, beside the clean gold (%s)" % [
			ride.hud.time(bronze), ride.hud.time(gold), got], got == ["gold", "bronze"]) and ok
	ride.show_menu()
	return ok


func _ride_run(ride: Node) -> bool:
	var limit := 60.0 * 240.0  # ticks: test_runs.gd's limit on this course is about 430 s; far slower than a run
	var n := 0.0
	while ride.state != ride.State.DONE and n < limit:
		await physics_frame
		n += 1.0
	for i in 3:
		await physics_frame
	return ride.state == ride.State.DONE


func _load() -> Node:
	var scene: Node3D = load(SCENE).instantiate()
	get_root().add_child(scene)
	await process_frame
	await process_frame
	var ride: Node = scene.get_node("Ride")
	while ride.courses.is_empty():
		await process_frame
	return ride


func _entry(ride: Node) -> Dictionary:
	for e in ride.events_data.events:
		if e.id == ID:
			return e
	return {}


func _path(ride: Node, n: String) -> Path3D:
	for p in ride.get_parent().get_node("Courses").get_children():
		if p.get_meta("title", "") == n:
			return p
	return null


func _check(what: String, cond: bool) -> bool:
	print("  %s  %s" % ["ok  " if cond else "FAIL", what])
	return cond
