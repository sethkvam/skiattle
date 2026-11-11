# Headless check of the biathlon (scripts/biathlon.gd, events.json) in the game mode (scripts/ride.gd):
#   1. scripted shots scored against the target geometry: the edge of each hit circle, a target already
#      down, a line from the muzzle through the plane;
#   2. the heart: it rises on a hard climb and falls at rest at the rate Hoffmann and Street's and
#      Laaksonen et al.'s figures set, and the sway's size goes with it; a table of hit rates;
#   3. the Hiawatha Playfield biathlon ridden end to end under the autopilot with scripted shooting: the
#      range's 50 m clear and level, the rifle off the back at the mat, each miss a 150 m lap that can't
#      be skipped, the heart up on arrival and down on the mat, and the time in the career file; then
#      on its own shooting, on the snowboard, a bout on the keys, and knocked down before R and before a
#      put-back onto the penalty loop, each fall counted and in the result;
#   4. the race owns its order (I7): no script but biathlon.gd writes its fields, and on every frame of the
#      races above the ride is on the mat exactly while the race is.
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_biathlon.gd
# The files it writes are in a scratch folder (tools/scratch.gd), never the player's.
extends SceneTree

const Events = preload("res://scripts/events.gd")
const Scratch = preload("res://tools/scratch.gd")
const Biathlon = preload("res://scripts/biathlon.gd")


## Stands in for the rider in the effort reading: the fields Biathlon.effort() reads.
class FakeRider:
	var on_snow := true
	var tuck := false
	var brake := false
	var velocity := Vector3.ZERO
	var profile := preload("res://riders/ski.tres")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	Scratch.saves()
	var ok := _shots()
	ok = _heart() and ok
	ok = _owns_its_order() and ok
	print("  rules in %.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0))
	var t1 := Time.get_ticks_msec()
	ok = await _race() and ok
	print("  race in %.1fs" % ((Time.get_ticks_msec() - t1) / 1000.0))
	print("biathlon: %s in %.1fs" % ["PASS" if ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if ok else 1)


func _shots() -> bool:
	print("shots against the targets")
	var ok := true
	var b = Biathlon.Bank.new(Vector3(10.0, 5.0, -50.0), Vector3.BACK)
	var c: Vector2 = b.target_center(1)
	# Prone's circle is 45 mm across, standing's 115 mm: 22 mm off hits both, 23 mm only standing, 57 only
	# standing, 58 neither.
	var rows := [["prone", 0.022, 1], ["prone", 0.023, -1], ["standing", 0.023, 1], ["standing", 0.057, 1], ["standing", 0.058, -1]]
	for row in rows:
		b.reset()
		var got: int = b.score(c + Vector2(row[1], 0.0), row[0])
		ok = _check("%s, %.0f mm off target 2's centre: %s" % [row[0], row[1] * 1000.0, "hit" if got >= 0 else "miss"], got == row[2]) and ok
	b.reset()
	var again := [b.score(c, "prone"), b.score(c, "prone")]
	ok = _check("a target already down takes no second hit, and stays one target down", again == [1, -1] and b.standing() == 4) and ok
	b.reset()
	var from := Vector3(10.0, 5.35, 0.0)
	var aimed: Variant = b.cross(from, b.world(b.target_center(4)))
	ok = _check("a line from the muzzle crosses the plane on what it aims at", aimed != null and aimed.distance_to(b.target_center(4)) < 1e-4) and ok
	ok = _check("a line away from the targets crosses nothing", b.cross(from, from + Vector3.BACK) == null) and ok
	ok = _check("target 5 is to the right from the mat", b.world(b.target_center(4)).x > b.world(b.target_center(0)).x) and ok
	# Five shots, two wide: two targets left standing.
	b.reset()
	for p in [b.target_center(0), Vector2(0.3, 0.4), b.target_center(2), Vector2(-3.0, 0.0), b.target_center(4)]:
		b.score(p, "standing")
	ok = _check("three on target of five leave %d standing" % b.standing(), b.standing() == 2) and ok
	return ok


func _heart() -> bool:
	print("heart and sway")
	var ok := true
	var dt := 1.0 / 60.0
	var r := FakeRider.new()
	var h = Biathlon.Heart.new()
	r.tuck = true
	r.velocity = Vector3(4.0, 0.0, 0.0)
	var flat := Biathlon.effort(r)
	for i in 180 * 60:
		h.update(dt, flat)
	ok = _check("skating on the flat settles at %.0f bpm, %.0f %% of maximum (Hoffmann and Street: 85-87 %% on arrival)"
			% [h.bpm, 100.0 * h.bpm / Biathlon.HR_MAX], absf(h.bpm / Biathlon.HR_MAX - 0.86) < 0.03) and ok
	# A hard climb: skating at 0.6 m/s of height gained, for two minutes.
	r.velocity = Vector3(3.5, 0.6, 0.0)
	var start: float = h.bpm
	for i in 120 * 60:
		h.update(dt, Biathlon.effort(r))
	var top: float = h.bpm
	var rest := FakeRider.new()
	var sway_top := {"prone": Biathlon.Sway.amplitude(top, "prone"), "standing": Biathlon.Sway.amplitude(top, "standing")}
	ok = _check("a hard climb lifts it from %.0f to %.0f bpm" % [start, top], top > start + 15.0) and ok
	# The recovery: from 86 % of maximum to 67 % in 27.9 s of standing still.
	h.bpm = 0.86 * Biathlon.HR_MAX
	for i in roundi(27.9 * 60.0):
		h.update(dt, Biathlon.effort(rest))
	var after: float = h.bpm / Biathlon.HR_MAX
	ok = _check("at rest, 86 %% of maximum falls to %.1f %% in 27.9 s (figure: 67 %%, between 61 and 73)" % (100.0 * after),
			absf(after - 0.67) < 0.005) and ok
	# And the sway with it: the rms measured off the sines, not the constant.
	for stance in ["prone", "standing"]:
		var s0: float = _rms(top, stance)
		var want: float = sway_top[stance]
		h.bpm = top
		for i in 300 * 60:
			h.update(dt, 0.0)
		var s1: float = _rms(h.bpm, stance)
		var ampl: float = Biathlon.Sway.amplitude(h.bpm, stance)
		ok = _check("%s sway rms %.1f mm after the climb (%.1f by the formula), %.1f mm after 5 min at rest at %.0f bpm"
				% [stance, s0 * 1000.0, want * 1000.0, s1 * 1000.0, h.bpm],
				s1 < s0 and absf(s0 - want) < 0.15 * want and absf(s1 - ampl) < 0.15 * ampl) and ok
	# A breath held steadies it for a moment, then costs: half the size, then past where it began.
	var w = Biathlon.Sway.new(7)
	for i in 180:
		w.advance(dt, 130.0, "standing", false)
	var free: float = w.size
	for i in 240:
		w.advance(dt, 130.0, "standing", true)
	var held: float = w.size
	for i in 150:
		w.advance(dt, 130.0, "standing", true)
	var gasp: float = w.size
	ok = _check("breath: %.1f mm free, %.1f mm held 4 s, %.1f mm after holding 6.5 s" % [free * 1000.0, held * 1000.0, gasp * 1000.0],
			held < 0.6 * free and gasp > free) and ok
	print("  hits fired blind on the centre, by heart rate:")
	for pct in [50, 67, 86]:
		var bpm: float = pct / 100.0 * Biathlon.HR_MAX
		print("    %d %% of maximum (%.0f bpm): prone %.0f %% held, %.0f %% free; standing %.0f %% held, %.0f %% free" % [pct, bpm,
				_hit_rate(bpm, "prone", true), _hit_rate(bpm, "prone", false), _hit_rate(bpm, "standing", true), _hit_rate(bpm, "standing", false)])
	var prone_low := _hit_rate(0.67 * Biathlon.HR_MAX, "prone", true)
	var stand_low := _hit_rate(0.67 * Biathlon.HR_MAX, "standing", true)
	ok = _check("at 67 %% of maximum, breath held: %.0f %% prone, %.0f %% standing, both about 9 in 10" % [prone_low, stand_low],
			absf(prone_low - 90.0) < 6.0 and absf(stand_low - 90.0) < 6.0) and ok
	ok = _check("a racing heart with no breath held shoots worse", _hit_rate(0.86 * Biathlon.HR_MAX, "standing", false) < stand_low - 15.0) and ok
	return ok


## The race owns its order: no script but biathlon.gd writes a field of it, or of its parts, through the ride's
## `biathlon` or as the `race` biathlon_ride.gd and hud.gd hold it (task P3). biathlon_ride.gd calls its steps instead
## (start_bout(), fire(), end_bout(), lap_at(), next_loop(), finish(), fell()).
func _owns_its_order() -> bool:
	var write := RegEx.create_from_string("\\b(biathlon|race)(\\.[A-Za-z_]\\w*)+\\s*(=|\\+=|-=|\\*=|/=)(?!=)")
	var found := []
	for f in DirAccess.get_files_at("res://scripts"):
		if not f.ends_with(".gd") or f == "biathlon.gd":
			continue
		var lines := FileAccess.get_file_as_string("res://scripts/" + f).split("\n")
		for i in lines.size():
			if write.search(lines[i]):
				found.append("%s:%d" % [f, i + 1])
	return _check("no script but biathlon.gd writes the race's fields: %s" % ("none" if found.is_empty() else ", ".join(PackedStringArray(found))),
			found.is_empty())


## The rms of the sway on x at a steady heart rate, breath not held, over 2 min.
func _rms(bpm: float, stance: String) -> float:
	var w = Biathlon.Sway.new(3)
	var sum := 0.0
	var n := 7200
	for i in n:
		w.advance(1.0 / 60.0, bpm, stance, false)
		sum += w.offset.x * w.offset.x
	return sqrt(sum / n)


## The share of shots that land in the circle, aiming on the centre, one every 0.25 s over 10 min and 8
## seeds. A held breath scales the same wander by HOLD_STEADY.
func _hit_rate(bpm: float, stance: String, held: bool) -> float:
	var hits := 0
	var shots := 0
	var radius: float = Biathlon.HIT_DIAMETER_M[stance] / 2.0
	for sd in 8:
		var w = Biathlon.Sway.new(100 + sd)
		for i in 600 * 4:
			for k in 15:
				w.advance(1.0 / 60.0, bpm, stance, false)
			shots += 1
			hits += 1 if w.offset.length() * (Biathlon.HOLD_STEADY if held else 1.0) <= radius else 0
	return 100.0 * hits / shots


func _race() -> bool:
	print("Hiawatha Playfield biathlon")
	var ok := true
	var scene: Node3D = load("res://seattle.tscn").instantiate()
	get_root().add_child(scene)
	for i in 5:
		await physics_frame
	var ride: Node = scene.get_node("Ride")
	var e: Dictionary = {}
	for x in ride.events_data.events:
		if x.id == "hiawatha_biathlon":
			e = x
	# Every physics frame of every race here: the ride is on the mat (SHOOT) exactly while the race is (Phase.SHOOT).
	var mirror := {"frames": 0, "off": 0}
	var follow := func() -> void:
		if ride.biathlon and ride.state != ride.State.FREE:
			mirror.frames += 1
			mirror.off += int((ride.state == ride.State.SHOOT) != (ride.biathlon.phase == Biathlon.Race.Phase.SHOOT))
	physics_frame.connect(follow)
	var b: Button = ride.picker.event_list.get_node_or_null("Event_hiawatha_biathlon")
	ok = _check("menu lists it, open: %s" % (b.text.strip_edges() if b else "-"), b != null and not b.disabled) and ok
	var run = ride.course_named(e.course)
	var near: float = run.locate(Vector3(e.mat[0], 0.0, e.mat[1])).dist if run else INF
	ok = _check("the range is %.0f m from %s, the run it stands by" % [near, e.course], near < 150.0) and ok
	# Prone: hits, a miss, hits, a miss, a hit. Standing: all but one. Laps: 2, then 1.
	ride.shot_script = [[true, false, true, true, false], [true, true, false, true, true]]
	ride.start_event(e)
	var r = ride.biathlon
	ok = _check("penalty loop %.1f m (IBU 3.3.11: 150 m, +/- 5 m), ski loop %.0f m" % [r.lap.length, r.loop.length],
			absf(r.lap.length - 150.0) <= 5.0) and ok
	var lane: float = Vector2(r.bank.center.x - r.mat.x, r.bank.center.z - r.mat.z).length()
	var rise: float = r.bank.center.y - r.mat.y
	ok = _check("range: targets %.2f m from the mat, centres %.2f m over it, shooting %s" % [lane, rise, "north" if r.lane.z < -0.99 else "not north"],
			absf(lane - 50.0) <= 1.0 and rise >= 0.8 and rise <= 1.0 and r.lane.z < -0.99) and ok
	var rifle: Node3D = ride.biathlon_ride.rifle
	ok = _check("the rifle rides on the skier's back at the start", rifle != null and rifle.get_parent() == ride.rider.figure.joint("Spine")
			and rifle.position.z > 0.1) and ok
	while ride.state == ride.State.COUNT:
		await physics_frame
	ride.toggle_autopilot()
	# Loop 1, to the mat.
	var t := 0.0
	var limit := 400.0
	var bpm0: float = r.heart.bpm
	var bpm_top := 0.0
	var low := 0.0
	while ride.state == ride.State.RIDE and t < limit:
		await physics_frame
		t += 1.0 / 60.0
		bpm_top = maxf(bpm_top, r.heart.bpm)
		low = maxf(low, ride.course.locate(ride.rider.global_position, ride.s).dist)
	var arrive: float = r.heart.bpm
	ok = _check("loop 1 in %.1f s, at most %.1f m off its line, stops %.2f m from the mat's middle" % [t, low, r.stopped_m],
			ride.state == ride.State.SHOOT and r.stopped_m < ride.biathlon_ride.MAT_M and t < limit) and ok
	ok = _check("the heart rose: %.0f bpm at the start, %.0f at most, %.0f on arrival" % [bpm0, bpm_top, arrive],
			arrive > bpm0 + 40.0) and ok
	ok = _check("the view down the sights is on; the rifle is off the back, in the shoulder", ride.biathlon_ride.scope != null and ride.biathlon_ride.scope.current
			and rifle.global_position.distance_to(r.muzzle()) < 0.6) and ok
	ok = _check("clear sight line: no ray from the muzzle to any target meets anything", _clear(ride, r)) and ok
	# The bout: the rider stays put and the heart falls while it shoots.
	var bout_t := 0.0
	while ride.state == ride.State.SHOOT and bout_t < 90.0:
		await physics_frame
		bout_t += 1.0 / 60.0
	var calmer: float = r.heart.bpm
	var sway_in: float = Biathlon.Sway.amplitude(arrive, "prone") * 1000.0
	var sway_out: float = Biathlon.Sway.amplitude(calmer, "prone") * 1000.0
	ok = _check("off the real climb: prone sway rms %.1f mm on arrival, %.1f mm by the last shot" % [sway_in, sway_out], sway_out < sway_in) and ok
	var first: Dictionary = r.results[0] if not r.results.is_empty() else {}
	await physics_frame
	ok = _check("the HUD says how the bout went: %s" % ride.hud.trick.text, ride.hud.trick.text.contains("penalty lap")) and ok
	ok = _check("prone bout in %.1f s: %s; the heart down to %.0f bpm" % [bout_t, first, calmer],
			first.get("hits", 0) == 3 and first.get("misses", 0) == 2 and calmer < arrive and ride.state == ride.State.RIDE) and ok
	ok = _check("2 misses owe 2 laps, %.1f m of line" % ride.course.length, r.phase == Biathlon.Race.Phase.PENALTY and r.penalty_laps == 2
			and absf(ride.course.length - 2.0 * r.lap.length) < 0.01) and ok
	ok = _check("the rifle is back on the skier", rifle.position.z > 0.1 and rifle.position.y > 0.2 and not rifle.top_level) and ok
	# Skipping: put the rider on the lap's far side, then back at its end, past what it has ridden.
	await physics_frame
	var keep: float = ride.s
	ride.rider.set_physics_process(false)
	ride.rider.place(ride.course.point_at(ride.course.length - 1.0) + Vector3.DOWN * 0.85, Vector3.FORWARD)
	for i in 10:
		await physics_frame
	ok = _check("skipping to the end of the laps from %.1f m: still owed, %.1f m counted" % [keep, ride.s],
			r.phase == Biathlon.Race.Phase.PENALTY and r.penalty_done == 0 and ride.s < 20.0 and ride.state == ride.State.RIDE) and ok
	var across: Vector3 = ride.course.point_at(0.5 * r.lap.length)
	ride.rider.place(across + Vector3.DOWN * 0.85, Vector3.FORWARD)
	for i in 10:
		await physics_frame
	ok = _check("cutting across the oval: still owed, %.1f m counted, told to go back (%s)" % [ride.s, ride.hud.middle.text],
			r.phase == Biathlon.Race.Phase.PENALTY and r.penalty_done == 0 and ride.s < 20.0 and ride.hud.middle.text.contains("penalty loop")) and ok
	for i in int((ride.biathlon_ride.LAP_OFF_S + 0.5) * 60.0):
		await physics_frame
	ok = _check("left off the oval, the rider is put back on it where it left", ride.course.locate(ride.rider.global_position, ride.s, 12.0).dist < 3.0
			and r.penalty_done == 0) and ok
	ride.respawn(0.0)
	ride.rider.set_physics_process(true)
	# The laps, for real.
	t = 0.0
	var clock0: float = ride.clock
	while r.phase == Biathlon.Race.Phase.PENALTY and t < 200.0:
		await physics_frame
		t += 1.0 / 60.0
	ok = _check("the 2 laps ridden in %.1f s, %.1f s a lap (Laaksonen et al.: about 25 s), then the next loop" % [t, t / 2.0],
			r.phase == Biathlon.Race.Phase.LOOP and r.loop_i == 1 and t > 30.0 and t < 90.0) and ok
	ok = _check("the clock ran on through them", ride.clock > clock0 + 30.0) and ok
	# On to the finish.
	t = 0.0
	limit = 900.0
	var shot_standing := false
	while ride.result_state != ride.Result.OVER and t < limit:
		await physics_frame
		t += 1.0 / 60.0
		shot_standing = shot_standing or (ride.state == ride.State.SHOOT and ride.biathlon.stance() == "standing")
	print("    %s" % ride.hud.middle.text.replace("\n", " | "))
	var stood: Dictionary = r.results[1] if r.results.size() > 1 else {}
	ok = _check("standing bout: %s, 1 lap" % stood, shot_standing and stood.get("stance", "") == "standing" and stood.get("hits", 0) == 4
			and stood.get("misses", 0) == 1) and ok
	ok = _check("finishes: 3 loops, 2 bouts, %d penalty laps, %.1f s, %d fall(s), put back %d times" % [r.penalty_total, ride.player_finish, r.falls, ride.respawns],
			ride.result_state == ride.Result.OVER and r.loop_i == 2 and r.penalty_total == 3 and ride.player_finish < INF) and ok
	ok = _check("over the line the race is finished, with no stance past its second bout ('%s')" % r.stance(),
			r.phase == Biathlon.Race.Phase.FINISHED and r.stance() == "") and ok
	var best: Dictionary = ride.career.best.get("hiawatha_biathlon", {})
	var medal := Events.medal_for_time(ride.player_finish, e.get("medals_s", {}))
	ok = _check("the time is in the career file (%s), medal %s" % [best, medal if medal != "" else "none"],
			best.get("time_s", INF) == ride.player_finish and ride.career.medals.get("hiawatha_biathlon", "") == medal) and ok
	var limits := {"gold": 395, "silver": 430, "bronze": 480}
	ok = _check("medals by time: 395 s gold, 396 silver, 480 bronze, 481 none",
			[395.0, 396.0, 480.0, 481.0].map(func(x): return Events.medal_for_time(x, limits)) == ["gold", "silver", "bronze", ""]) and ok
	# A run on its own shooting: what the sway gives the autopilot.
	ride.shot_script = []
	ride.biathlon_seed = 11
	ride.next_run()
	var r2 = ride.biathlon
	while ride.state == ride.State.COUNT:
		await physics_frame
	if not ride.autopilot_on:
		ride.toggle_autopilot()
	t = 0.0
	while ride.result_state != ride.Result.OVER and t < limit:
		await physics_frame
		t += 1.0 / 60.0
	print("    unscripted: %s" % ride.hud.middle.text.replace("\n", " | "))
	ok = _check("with no script the autopilot shoots through the sway and finishes: %s, %d laps" % [r2.results, r2.penalty_total],
			ride.result_state == ride.Result.OVER and r2.results.size() == 2) and ok
	ok = await _stop_short(ride, e) and ok
	ok = await _snowboard(ride, e) and ok
	ok = await _keys(ride, e) and ok
	ok = await _falls(ride, e) and ok
	physics_frame.disconnect(follow)
	ok = _check("the ride on the mat exactly while the race is, %d frames of %d" % [mirror.frames - mirror.off, mirror.frames],
			mirror.off == 0 and mirror.frames > 60 * 60 * 20) and ok
	scene.queue_free()
	await process_frame
	return ok


## Braking for the mat and coming to rest short of it, as after R: the autopilot goes on to the mat.
func _stop_short(ride: Node, e: Dictionary) -> bool:
	ride.start_event(e)
	while ride.state == ride.State.COUNT:
		await physics_frame
	ride.toggle_autopilot()
	ride.checkpoint = 700.0
	ride.respawn(ride.course.length - 7.0)
	ride.s = ride.course.length - 7.0
	ride.stopping = true
	ride.rider.driver = null
	var t := 0.0
	while ride.state == ride.State.RIDE and t < 20.0:
		await physics_frame
		t += 1.0 / 60.0
	return _check("come to rest 7 m short with the driver gone: on to the mat in %.1f s" % t, ride.state == ride.State.SHOOT)


## The whole race on the board, on the autopilot, shooting clean: the gate rides everything else on skis.
func _snowboard(ride: Node, e: Dictionary) -> bool:
	ride.show_menu()
	ride.pick_rider("snowboard")
	ride.shot_script = [[true, true, true, true, true], [true, true, true, true, false]]
	ride.start_event(e)
	var r = ride.biathlon
	while ride.state == ride.State.COUNT:
		await physics_frame
	ride.toggle_autopilot()
	var t := 0.0
	while ride.state != ride.State.SHOOT and t < 400.0:
		await physics_frame
		t += 1.0 / 60.0
	var stopped: float = r.stopped_m
	for i in 40:  # long past the figure's blend (0.15 s), which it finishes within 30 frames
		await physics_frame
	var body: Vector3 = ride.rider.figure.joint("Pelvis").rotation
	t = 0.0
	while ride.result_state != ride.Result.OVER and t < 900.0:
		await physics_frame
		t += 1.0 / 60.0
	print("    snowboard: %s" % ride.hud.middle.text.replace("\n", " | "))
	var ok := _check("on the snowboard: stops %.2f m from the mat's middle, lies square to the lane, finishes in %.1f s, %d lap, %d fall(s)"
			% [stopped, ride.player_finish, r.penalty_total, r.falls],
			stopped < ride.biathlon_ride.MAT_M and absf(body.y) < 0.01 and ride.result_state == ride.Result.OVER and r.penalty_total == 1 and ride.player_finish < INF)
	ride.show_menu()
	ride.pick_rider("ski")
	ride.shot_script = []
	return ok


## A bout on the keys, as a player shoots it: the aim moves, Shift holds the breath, Space fires once a
## press, and five wide shots owe five laps.
func _keys(ride: Node, e: Dictionary) -> bool:
	ride.start_event(e)
	while ride.state == ride.State.COUNT:
		await physics_frame
	ride.biathlon_ride.start_bout()
	var was: Vector2 = ride.biathlon_ride.aim
	Input.action_press("ride_right")
	Input.action_press("ride_grab")
	for i in 60:
		await physics_frame
	Input.action_release("ride_right")
	var moved: float = ride.biathlon_ride.aim.x - was.x
	var hold: float = ride.biathlon.sway.hold_s
	Input.action_release("ride_grab")
	Input.action_press("ride_brake")
	for i in 120:
		await physics_frame
	Input.action_release("ride_brake")
	var ok := _check("D moves the sight %.2f m a second, Shift holds the breath (%.1f s), S brings it down %.2f m" % [moved, hold, was.y - ride.biathlon_ride.aim.y],
			absf(moved - ride.biathlon_ride.AIM_MS) < 0.02 and hold > 0.9 and ride.biathlon_ride.aim.y < was.y - 0.4)
	ok = await _pause_on_the_mat(ride) and ok
	for i in 5:
		Input.action_press("ride_jump")
		for k in 3:
			await physics_frame
		Input.action_release("ride_jump")
		for k in 3:
			await physics_frame
		if i == 0:
			ok = _check("one press is one shot (%d)" % ride.biathlon.shots, ride.biathlon.shots == 1) and ok
	var r = ride.biathlon
	ok = _check("five wide shots on the keys: %s, %d laps owed, and the keys drive the rider off" % [r.results, r.penalty_laps],
			r.results.size() == 1 and r.results[0].misses == 5 and r.phase == Biathlon.Race.Phase.PENALTY and r.penalty_laps == 5
			and ride.state == ride.State.RIDE and ride.rider.driver == ride.keys) and ok
	# A bout ended holding the breath, or out of it, starts the next one breathing freely: on the mat again after the laps.
	r.sway.hold_s = 4.0
	r.sway.gasp_s = 1.0
	r.next_loop()
	r.start_bout()
	ok = _check("the next bout starts with the breath let go (held %.1f s, gasp %.1f s)" % [r.sway.hold_s, r.sway.gasp_s],
			r.sway.hold_s == 0.0 and r.sway.gasp_s == 0.0) and ok
	# A biathlon is one stage: Restart starts it from the top, here from the mat.
	ride.pause.restart()
	while ride.state == ride.State.COUNT:
		await physics_frame
	ride.biathlon_ride.start_bout()
	await _tap(KEY_ESCAPE)
	(ride.pause.panel.find_child("Restart", true, false) as Button).pressed.emit()
	await physics_frame
	ok = _check("Restart from the mat: the biathlon from the top, the view off the sights", ride.state == ride.State.COUNT and ride.biathlon != r
			and ride.biathlon.shots == 0 and ride.biathlon.results.is_empty() and ride.chase.is_current() and not ride.hud.reticle.visible and not paused) and ok
	return ok


## Falls before R, and before the put-back onto a penalty lap: placing the rider clears its own list of them, so the race
## counts each as it happens. On the autopilot, one target missed prone, knocked down twice. To keep it short, R on each
## loop goes back to a checkpoint the test sets 7 m short of the loop's end, as _stop_short() does.
func _falls(ride: Node, e: Dictionary) -> bool:
	ride.shot_script = [[true, true, true, true, false], [true, true, true, true, true]]
	ride.start_event(e)
	var r = ride.biathlon
	var seen := [0, 0]  # every fall the rider's signal gave, and the test's own knocks among them
	var count := func(c: Dictionary) -> void:
		seen[0] += 1
		seen[1] += int(c.get("by", "") == "test")
	ride.rider.crashed.connect(count)
	while ride.state == ride.State.COUNT:
		await physics_frame
	ride.toggle_autopilot()
	for i in 300:  # 5 s down the first loop
		await physics_frame
	ride.rider.knock_down("test", Vector3.ZERO)
	await physics_frame
	var was: int = ride.respawns
	ride.checkpoint = r.loop.length - 7.0
	await _tap(KEY_R)
	var back: bool = ride.respawns == was + 1
	var t := 0.0
	while r.results.is_empty() and t < 120.0:  # on to the mat and through the bout, onto its lap
		await physics_frame
		t += 1.0 / 60.0
	for i in 120:
		await physics_frame
	# Off the oval, down, and put back on it where it left.
	ride.rider.set_physics_process(false)
	ride.rider.place(ride.course.point_at(0.5 * r.lap.length) + Vector3.DOWN * 0.85, Vector3.FORWARD)
	ride.rider.knock_down("test", Vector3.ZERO)
	was = ride.respawns
	for i in int((ride.biathlon_ride.LAP_OFF_S + 0.5) * 60.0):
		await physics_frame
	var put_back: bool = ride.respawns == was + 1
	ride.rider.set_physics_process(true)
	# The lap, then R from the start of each loop left, to the mat and over the line.
	t = 0.0
	while ride.result_state != ride.Result.OVER and t < 300.0:
		if ride.state == ride.State.RIDE and ride.course == r.loop and ride.checkpoint < r.loop.length - 7.0:
			ride.checkpoint = r.loop.length - 7.0
			await _tap(KEY_R)
		await physics_frame
		t += 1.0 / 60.0
	ride.rider.crashed.disconnect(count)
	print("    knocked down twice: %s" % ride.hud.middle.text.replace("\n", " | "))
	var said: String = "%d falls" % seen[0]
	return _check("knocked down before R and before a put-back onto the lap: %d falls counted of %d (%d of them the knocks), the result says '%s'"
			% [r.falls, seen[0], seen[1], said], back and put_back and seen[1] == 2 and r.falls == seen[0] and ride.result_state == ride.Result.OVER
			and ride.hud.middle.text.contains(said))


## Esc on the mat: the clock, the sight and the heart stop where they are, and Esc again goes on.
func _pause_on_the_mat(ride: Node) -> bool:
	await _tap(KEY_ESCAPE)
	var clock: float = ride.clock
	var aim: Vector2 = ride.biathlon_ride.aim
	var bpm: float = ride.biathlon.heart.bpm
	var sway: Vector2 = ride.biathlon.sway.offset
	for i in 60:
		await physics_frame
	var ok := _check("Esc on the mat holds the clock, the sight and the heart", paused and ride.state == ride.State.SHOOT and ride.clock == clock
			and ride.biathlon_ride.aim == aim and ride.biathlon.heart.bpm == bpm and ride.biathlon.sway.offset == sway)
	await _tap(KEY_ESCAPE)
	for i in 10:
		await physics_frame
	return _check("Esc again: on the mat still, the clock going", not paused and ride.state == ride.State.SHOOT and ride.clock > clock and ride.biathlon_ride.scope.is_current()) and ok


## Whether the rays from the muzzle to each target's centre meet nothing, prone and standing.
func _clear(ride: Node, r) -> bool:
	var space: PhysicsDirectSpaceState3D = ride.rider.get_world_3d().direct_space_state
	for i in Biathlon.SHOTS:
		for eye in Biathlon.EYE_Y_M.values():
			var q := PhysicsRayQueryParameters3D.create(r.mat + Vector3.UP * eye, r.bank.world(r.bank.target_center(i)), 0xFFFF, [ride.rider.get_rid()])
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				print("    ray %d meets %s at %s" % [i, hit.collider, hit.position])
				return false
	return true


func _check(what: String, cond: bool) -> bool:
	print("  %s: %s" % [what, "ok" if cond else "FAIL"])
	return cond


## A key pressed and let go, and the frames for it to arrive.
func _tap(k: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = true
	Input.parse_input_event(e)
	var up := e.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	await process_frame
	await process_frame
