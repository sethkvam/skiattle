# Headless check of ghosts (scripts/ghost.gd) and rivals (scripts/rivals.gd) in the game mode:
#   1. a run recorded and replayed: the ghost read back from its file against the rider it recorded, every
#      physics frame; its figure drawn at a second ride's clock against the first's; the same recorded inputs
#      ridden through the physics again; and at M1's 20 Hz, what a stream of snapshots loses;
#   2. a ghost is kept only if it beats the one kept; a run that didn't cross the line isn't;
#   3. each of the ten city runs raced by the rider and three rivals, all of whom finish without a wall hit, in a
#      finish order that goes by the line, then a medal and a best kept in the career file. The rider rides through
#      them here; the last race of part 4 and test_events.gd's cross have the touches on;
#   4. each race started with a grudge next door, on the keys and under P: no hunt or knock until the grace ends;
#      a rival knocked down holds the grudge across a restart, rides faster for it, and comes for the rider;
#      a rival with no grudge doesn't;
#   5. the name tags (task U5): in a race with part 1's ghost out, at 1920 x 1080, 1280 x 720 and 2560 x 1080, at the
#      count and 2, 5 and 10 s into the race on the chase camera, no two shown tags cover each other on the screen or are
#      cut off by its edge, a hidden one is hidden by the rule, and the nearest rival's is shown; and the same with the
#      field moved onto one spot near the top of the screen, so that the top hides some of them.
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_rivals.gd [-- [--grudge n] <run> ...]
# With the names of runs, part 3 races only those; with --grudge, with that many knocks held by each rival. The
# files and the ghosts go in a scratch folder (tools/scratch.gd), never the player's. Each race of part 3 prints a hash of
# every rider's position and velocity each physics frame: two checkouts whose hashes match rode the races alike.
extends SceneTree

const Scratch = preload("res://tools/scratch.gd")
const Events = preload("res://scripts/events.gd")
const Ghost = preload("res://scripts/ghost.gd")
const Rivals = preload("res://scripts/rivals.gd")
const Autopilot = preload("res://scripts/autopilot.gd")
const Bests = preload("res://scripts/bests.gd")

const REPLAY_RUN := "First Hill to Smith Tower"  # it falls twice: the velocity jumps a snapshot must keep up with
const REPLAY_M := 0.1
const GRUDGE_RACE := "race_queen_anne"  # no falls on it, so its times show the limits
const TAG_RACE := "race_first_hill"     # REPLAY_RUN's race, so part 1's ride comes out as its ghost
## The task's two, which the project's canvas_items stretch lays out alike, and a wider one that it doesn't.
const TAG_SIZES: Array[Vector2i] = [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(2560, 1080)]
const TAG_SHOTS_S := [2.0, 5.0, 10.0]   # s of the race clock, as capture_ride.gd's race frames
const TAG_DELAY_S := 1.0                # s the rider waits after the count, as capture_ride.gd's race: the field gets ahead
const TAG_COUNT_FRAMES := 30            # into the count, as capture_ride.gd's ride_race_count.png
const TAG_CROWD_PX := 150.0             # px from the top the crowded field's feet stand: room over them for a tag or two
const TAG_CROWD_M := 25.0               # m from the camera the nearest of them stands
const TAG_PX := 2.0                     # px a shown tag may sit off the point over its rider, and the clearance _room() asks: the layout's whole pixels

var _first_ghost = null  # part 1's ride, read back from its file: part 5's ghost


## Rides through the ride's _keys: records what an autopilot does each frame, or plays back what it recorded.
class Tape:
	var bot = null
	var frames := []
	var i := 0

	func drive(r, delta: float) -> void:
		if bot:
			bot.drive(r, delta)
			frames.append([r.steer, r.tuck, r.brake, r.jump, r.wall_ride])
		elif i < frames.size():
			var f: Array = frames[i]
			i += 1
			r.steer = f[0]
			r.tuck = f[1]
			r.brake = f[2]
			r.jump = f[3]
			r.wall_ride = f[4]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	Scratch.saves()
	var scene := await _load()
	scene.get_node("Ride")._use_profile("ski")  # whatever the rider file holds, without changing it
	print("loaded in %.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0))
	var ok := true
	var t1 := Time.get_ticks_msec()
	# The first ride on a new map, and the tape of it ridden again on another: a fresh rider each.
	var tape := Tape.new()
	var ride: Node = scene.get_node("Ride")
	tape.bot = Autopilot.new(ride.course_named(REPLAY_RUN))
	var first: Dictionary = await _ride_taped(ride, tape, ride.course_named(REPLAY_RUN))
	scene = await _swap(scene)
	ride = scene.get_node("Ride")
	ride._use_profile("ski")
	ok = await _replay(ride, first, tape) and ok
	print("  replay in %.1fs" % ((Time.get_ticks_msec() - t1) / 1000.0))
	t1 = Time.get_ticks_msec()
	var times := {}
	var args := Array(OS.get_cmdline_user_args())
	var at := args.find("--grudge")
	if at >= 0:
		for id in ride.events_data.race_rivals:
			ride.career.grudges[id] = int(args[at + 1])
		args = args.slice(0, at) + args.slice(at + 2)
	ok = await _races(ride, args, times) and ok
	print("  races in %.1fs" % ((Time.get_ticks_msec() - t1) / 1000.0))
	t1 = Time.get_ticks_msec()
	ok = await _grudge_starts(ride) and ok
	var hated := await _knock(ride)
	if hated == "":  # no rival to hold the grudge: _grudge would throw, and a tool script that throws hangs
		print("rivals: FAIL in %.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0))
		quit(1)
		return
	scene = await _swap(scene)
	scene.get_node("Ride")._use_profile("ski")
	ok = await _grudge(scene.get_node("Ride"), hated, times) and ok
	print("  grudge in %.1fs" % ((Time.get_ticks_msec() - t1) / 1000.0))
	t1 = Time.get_ticks_msec()
	ok = await _tags(scene.get_node("Ride")) and ok
	print("  tags in %.1fs" % ((Time.get_ticks_msec() - t1) / 1000.0))
	print("rivals: %s in %.1fs" % ["PASS" if ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if ok else 1)


func _load() -> Node3D:
	var scene: Node3D = load("res://seattle.tscn").instantiate()
	get_root().add_child(scene)
	for i in 5:
		await physics_frame
	return scene


## The map loaded anew, as after a restart.
func _swap(scene: Node3D) -> Node3D:
	scene.get_node("Ride").show_menu()
	scene.queue_free()
	await process_frame
	return await _load()


## Rides the course on the keys of the tape; returns the rider's position per frame of the clock.
func _ride_taped(ride: Node, tape, c) -> Dictionary:
	var keys_were = ride.keys
	ride.keys = tape
	ride.start_run(c)
	while ride.state == ride.State.COUNT:
		await physics_frame
	var limit: float = c.time_limit()
	var path := PackedVector3Array()
	var times := PackedFloat32Array()
	var ghost := PackedVector3Array()
	var facing := PackedVector3Array()  # where the rider's figure and the ghost's look
	var ghost_facing := PackedVector3Array()
	while ride.state == ride.State.RIDE and ride.clock < limit:
		await physics_frame
		if ride.state != ride.State.RIDE:  # past the last snapshot
			break
		path.append(ride.rider.global_position)
		times.append(ride.clock)
		ghost.append(ride.ghosts.figure.global_position if ride.ghosts.figure else Vector3.INF)
		facing.append(-ride.rider.figure.global_basis.z)
		ghost_facing.append(-ride.ghosts.figure.figure.global_basis.z if ride.ghosts.figure else Vector3.ZERO)
	ride.keys = keys_were
	return {"path": path, "times": times, "ghost": ghost, "facing": facing, "ghost_facing": ghost_facing, "time": ride.clock,
			"finished": ride.state == ride.State.DONE}


func _replay(ride: Node, first: Dictionary, tape) -> bool:
	print("ghost")
	var ok := true
	var c = ride.course_named(REPLAY_RUN)
	var path: String = ride.ghosts.path_of(ride.timed_ride.best_key(c))
	var track = Ghost.Track.read(path)
	ok = _check("a ride of %.1f s keeps a ghost: %d snapshots, %.0f kB" % [first.time, track.size() if track else 0,
			FileAccess.get_file_as_bytes(path).size() / 1000.0], first.finished and track != null and absf(track.time_s - first.time) < 0.02) and ok
	if track == null:
		return false
	_first_ghost = track
	# The file against the rider, every frame.
	var worst := 0.0
	for i in first.path.size():
		worst = maxf(worst, track.position_at(first.times[i]).distance_to(first.path[i]))
	ok = _check("read back from its file, it is within %.1f m of the rider it recorded at each of %d frames: %.4f m"
			% [REPLAY_M, first.path.size(), worst], worst <= REPLAY_M) and ok
	# At M1's 20 Hz.
	var hz20 := Ghost.Track.new()
	for i in track.size():
		if i % 3 == 0:
			hz20.add(track.data.slice(i * Ghost.FIELDS, (i + 1) * Ghost.FIELDS))
	var worst20 := 0.0
	var misses := PackedFloat32Array()
	for i in first.path.size():
		var d: float = hz20.position_at(first.times[i]).distance_to(first.path[i])
		worst20 = maxf(worst20, d)
		misses.append(d)
	misses.sort()
	print("    the same run streamed at 20 Hz: at most %.3f m off, 99th percentile %.3f m" % [worst20, misses[int(misses.size() * 0.99)]])
	# The inputs through the physics again, with the ghost drawn alongside.
	var again := Tape.new()
	again.frames = tape.frames
	var second: Dictionary = await _ride_taped(ride, again, c)
	var through := 0.0
	var drawn := 0.0
	var n: int = mini(first.path.size(), second.path.size())
	for i in n:
		through = maxf(through, second.path[i].distance_to(first.path[i]))
		drawn = maxf(drawn, second.ghost[i].distance_to(first.path[i]))
	ok = _check("its figure drawn on a second ride is within %.1f m of the first at each of %d frames: %.4f m"
			% [REPLAY_M, n, drawn], drawn <= REPLAY_M and second.ghost[0] != Vector3.INF) and ok
	var off := PackedFloat32Array()
	for i in n:
		off.append(rad_to_deg(second.ghost_facing[i].angle_to(first.facing[i])))
	off.sort()
	ok = _check("its figure faces as the rider's did: %.1f° off at the median, %.1f° at the 99th percentile"
			% [off[off.size() / 2], off[int(off.size() * 0.99)]], off[off.size() / 2] < 5.0 and off[int(off.size() * 0.99)] < 45.0) and ok
	ok = _check("the same inputs ridden through the physics again stay within %.1f m of the first ride: %.4f m, %.2f s against %.2f s"
			% [REPLAY_M, through, second.time, first.time], through <= REPLAY_M) and ok
	# A slower run keeps the ghost; an unfinished one doesn't; a faster one replaces it.
	var kept := Ghost.Keeper.new(ride.get_parent(), ride.ghosts.folder)
	kept.begin(ride.timed_ride.best_key(c), "ski", c)
	kept.tick(ride.rider, 1.0, 1.0 / 60.0)
	var slower: bool = kept.finish(track.time_s + 1.0, true)
	kept.begin(ride.timed_ride.best_key(c), "ski", c)
	kept.tick(ride.rider, 1.0, 1.0 / 60.0)
	var not_in: bool = kept.finish(1.0, false)
	var still = Ghost.Track.read(path)
	ok = _check("a slower run and one that didn't cross the line leave the ghost as it was",
			not slower and not not_in and still.time_s == track.time_s) and ok
	kept.begin(ride.timed_ride.best_key(c), "ski", c)
	var gap: float = kept.gap(c.locate(track.position_at(20.0)).s, 22.0)
	ok = _check("2 s after the ghost at the same place reads %+.2f s on it" % gap, absf(gap - 2.0) < 0.5) and ok
	kept.tick(ride.rider, 1.0, 1.0 / 60.0)
	var faster: bool = kept.finish(track.time_s - 1.0, true)
	ok = _check("a faster one replaces it", faster and Ghost.Track.read(path).time_s < track.time_s) and ok
	kept.stop()
	# Other riders' files: not a ghost, or not this version, read as none.
	var bad := FileAccess.open(ride.ghosts.path_of("not a ghost"), FileAccess.WRITE)
	bad.store_var({"version": 99, "data": PackedFloat32Array([1.0])})
	bad.close()
	ok = _check("a file that isn't a ghost reads as none", Ghost.Track.read(ride.ghosts.path_of("not a ghost")) == null
			and Ghost.Track.read(ride.ghosts.path_of("nothing here")) == null) and ok
	ride.show_menu()
	await physics_frame
	return ok


## Each city run raced to its finish order.
func _races(ride: Node, only: Array, times: Dictionary) -> bool:
	print("races")
	var ok := true
	var roster := Rivals.roster(ride.events_data)
	for id in ride.events_data.race_rivals:
		var lim: Dictionary = Rivals.limits(roster[id], ride.career.grudge(id))
		ok = _check("%s rides over the plain autopilot's limits: %.1f m/s², %.1f m/s, line %.1f" % [roster[id].name, lim.a_lat, lim.v_cap, roster[id].line],
				lim.a_lat > Autopilot.A_LAT and lim.v_cap > Autopilot.V_CAP) and ok
	var races: Array = ride.events_data.events.filter(func(e): return e.format == "race")
	ok = _check("ten city runs have a race: %d" % races.size(), races.size() == 10) and ok
	var slowest := 0.0
	for e in races:
		if not only.is_empty() and not e.course in only:
			continue
		var t_run := Time.get_ticks_msec()
		ride.start_event(e)
		for o in ride.others:  # the rider passes through them here: this is how they ride, not what a knock does to it
			o.seen = false
		var d: Dictionary = await _race(ride)
		var t_wall := (Time.get_ticks_msec() - t_run) / 1000.0
		var lines := []
		var clean := true
		for o in ride.others:
			var walls: Array = o.rider.crashes.filter(func(x): return x.why == "wall")
			lines.append("%s %.1f s (%.1f off, falls %d, hits %d)" % [o.name, o.finish, d.far[o.id], o.rider.crashes.size(), o.rider.impacts.size()])
			clean = clean and o.finish < INF and o.rider.impacts.is_empty() and walls.is_empty()
			for h in o.rider.impacts:
				print("    %s hit at %.0f m (%.1f s): -%.1f m/s on %s" % [o.name, ride.course.locate(h.pos).s, h.t, h.loss, h.collider])
			for c in o.rider.crashes:
				print("    %s fell at %.0f m (%.1f s): %s, %.2f m EFH" % [o.name, ride.course.locate(c.pos).s, c.t, c.why, c.get("efh", 0.0)])
		ok = _check("%s in %s (falls %d): %s" % [e.course, ride.hud.time(ride.player_finish), ride.rider.crashes.size(), ", ".join(PackedStringArray(lines))], clean) and ok
		var order: Array = ride.race_ride._heat_order()
		var rows: Array = ride.others.map(func(o): return {"id": o.id, "t": o.finish})
		rows.append({"id": Events.PLAYER, "t": ride.player_finish})
		rows.sort_custom(func(a, b): return a.t < b.t)
		ok = _check("  finish order by the line: %s (%.1f ms a frame over %.0f s, ridden %s)" % [", ".join(PackedStringArray(order)), d.ms, t_wall, d.sha],
				order == rows.map(func(r): return r.id) and ride.result_state == ride.Result.OVER) and ok
		var b: Dictionary = ride.career.best.get(e.id, {})
		var place: int = order.find(Events.PLAYER) + 1
		ok = _check("  place %d and time kept in the career file, medal '%s'" % [place, ride.career.medals.get(e.id, "")],
				int(b.get("place", 0)) == place and b.has("time_s") and String(ride.career.medals.get(e.id, "")) == Events.medal_for_place(place)) and ok
		slowest = maxf(slowest, d.ms)
		for o in ride.others:
			if ride.career.grudge(o.id) == 0:  # with --grudge these are no measure of riding without one
				times["%s %s" % [e.id, o.id]] = o.finish
		ride.show_menu()
		await physics_frame
	print("    slowest race: %.1f ms a physics frame" % slowest)
	return ok


## Rides a race to its result, the rider on the autopilot. The most any rival strayed from the run's line, and a hash of
## every rider's position and velocity at each physics frame from the count on.
func _race(ride: Node) -> Dictionary:
	var sha := HashingContext.new()
	sha.start(HashingContext.HASH_SHA256)
	while ride.state == ride.State.COUNT:
		await physics_frame
		_fold(sha, ride)
	if not ride.autopilot_on:
		ride.toggle_autopilot()
	var far := {}
	for o in ride.others:
		far[o.id] = 0.0
	var t_start := Time.get_ticks_msec()
	var f_start := Engine.get_physics_frames()
	var t := 0.0
	var limit: float = ride.course.length / 2.0 + 300.0
	while ride.result_state != ride.Result.OVER and t < limit:
		await physics_frame
		_fold(sha, ride)
		t += 1.0 / Engine.physics_ticks_per_second
		for o in ride.others:
			if not o.done:
				far[o.id] = maxf(far[o.id], ride.course.locate(o.rider.global_position, o.s).dist)
	return {"far": far, "ms": float(Time.get_ticks_msec() - t_start) / maxi(Engine.get_physics_frames() - f_start, 1),
			"sha": sha.finish().hex_encode().left(16)}


## Every rider on the course now, folded into sha.
static func _fold(sha: HashingContext, ride: Node) -> void:
	sha.update(var_to_bytes([ride.rider.global_position, ride.rider.velocity]))
	for o in ride.others:
		sha.update(var_to_bytes([o.rider.global_position, o.rider.velocity]))


## The field starts with the player, then race_rivals in order. Leave the keys alone as the field gets away,
## then race again under P so the rival still has a target once the grace runs out.
func _grudge_starts(ride: Node) -> bool:
	var id: String = ride.events_data.race_rivals[0]
	var races: Array = ride.events_data.events.filter(func(e): return e.format == "race")
	var ok := _check("at least ten races with a grudge in the next lane: %d" % races.size(), races.size() >= 10)
	var hunts := 0
	for pilot in [false, true]:
		for e in races:
			ride.career.grudges = {id: 3}
			ride.start_event(e)
			ride.autopilot_on = pilot
			var foe: Dictionary = ride.others[0]
			while ride.state == ride.State.COUNT:
				await physics_frame
			var hunt := INF
			while ride.state == ride.State.RIDE and ride.clock < Rivals.HUNT_GRACE_S + 1.0:
				if foe.bot.hunting:
					hunt = minf(hunt, ride.clock)
				await physics_frame
			if hunt >= Rivals.HUNT_GRACE_S and hunt < INF:
				hunts += 1
			var knocks: Array = ride.rider.crashes.filter(func(c): return c.why == "knock" and c.t < Rivals.HUNT_GRACE_S)
			ok = _check("%s (%s), %s holds %d: %s, %d knocks before %.1f s" % [e.course, "P" if pilot else "keys",
					foe.name, foe.bot.grudge, "no hunt" if hunt == INF else "hunt at %.3f s" % hunt, knocks.size(), Rivals.HUNT_GRACE_S],
					foe.seen and foe.id == id and foe.bot.grudge == 3 and ride.clock >= Rivals.HUNT_GRACE_S
					and hunt >= Rivals.HUNT_GRACE_S and knocks.is_empty()) and ok
			ride.show_menu()
			await physics_frame
	return _check("a hunt starts in the second after the grace on %d starts" % hunts, hunts > 0) and ok


## The touches on the map: a brush, a knock and its grudge, and a rival with no grudge passing through. Returns
## the id of the rival knocked down, or "".
func _knock(ride: Node) -> String:
	print("grudge")
	var ok := true
	ride.career.grudges.clear()
	ride.career.save()
	ride.start_event(_event(ride, "race_admiral"))
	while ride.state == ride.State.COUNT:
		await physics_frame
	for i in 180:  # away from the start, on the rider's keys
		await physics_frame
	var o: Dictionary = ride.others[0]
	ride.rider.set_physics_process(false)
	o.rider.set_physics_process(false)
	var at: float = maxf(ride.s, 60.0)
	var dir: Vector3 = ride.course.direction_at(at)
	var here: Vector3 = ride.course.start_at(at)
	o.rider.global_position = here
	o.rider.velocity = dir * 10.0
	o.rider.fallen = false
	ride.rider.global_position = here - dir * 0.6
	ride.rider.velocity = dir * 11.0
	ride.race_ride._touch(o)
	ok = _check("a brush at 1 m/s closing knocks nobody down", not o.rider.fallen and not ride.rider.fallen and ride.career.grudge(o.id) == 0) and ok
	ride.rider.velocity = dir * 15.0
	ride.race_ride._touch(o)
	ok = _check("the rider into a rival at 5 m/s closing: it goes down (%s), both at 12.5 m/s (%.1f, %.1f), and holds a grudge (%d)"
			% [o.rider.crashes.back().why if not o.rider.crashes.is_empty() else "", ride.rider.velocity.length(), o.rider.velocity.length(), ride.career.grudge(o.id)],
			o.rider.fallen and not ride.rider.fallen and absf(ride.rider.velocity.length() - 12.5) < 0.01
			and absf(o.rider.velocity.length() - 12.5) < 0.01 and ride.career.grudge(o.id) == 1) and ok
	ride.rider.velocity = dir * 15.0
	o.rider.fallen = false
	ride.race_ride._touch(o)
	ok = _check("the same two can't knock again within %.0f s" % Rivals.KNOCK_AGAIN_S, not o.rider.fallen and ride.career.grudge(o.id) == 1) and ok
	var other: Dictionary = ride.others[1]
	other.rider.set_physics_process(false)
	other.rider.global_position = here + dir * 0.6
	other.rider.velocity = dir * 5.0
	ride.rider.global_position = here + dir * 1.2
	ride.rider.velocity = dir * 1.0
	ride.race_ride._touch(other)
	ok = _check("a rival with no grudge going into the rider passes through it", not ride.rider.fallen and not other.rider.fallen) and ok
	ride.rider.set_physics_process(true)
	return o.id if ok else ""


## After a restart: the grudge kept, what it does to the limits, and how the rival comes for the rider; then a
## race with every rival at the most it can hold against you.
func _grudge(ride: Node, hated: String, times: Dictionary) -> bool:
	var ok := true
	ok = _check("after a restart the career file holds it", ride.career.grudge(hated) == 1) and ok
	var roster := Rivals.roster(ride.events_data)
	var base: Dictionary = Rivals.limits(roster[hated], 0)
	var top: Dictionary = Rivals.limits(roster[hated], 99)
	ride.start_event(_event(ride, "race_admiral"))
	while ride.state == ride.State.COUNT:
		await physics_frame
	var foe: Dictionary = ride.others.filter(func(x): return x.id == hated)[0]
	var mate: Dictionary = ride.others.filter(func(x): return x.id != hated)[0]
	ok = _check("in the next race it rides at %.2f m/s² and %.2f m/s, against %.2f and %.2f; at the most %.2f and %.2f"
			% [foe.bot.a_lat, foe.bot.v_cap, base.a_lat, base.v_cap, top.a_lat, top.v_cap],
			foe.bot.a_lat > base.a_lat and foe.bot.v_cap > base.v_cap and top.a_lat <= 12.0 and top.v_cap <= 34.0) and ok
	# 6 m behind the rider, 2 m to one side of it: the grudge steers at it, none keeps to its line.
	while ride.clock < Rivals.HUNT_GRACE_S:
		await physics_frame
	ride.rider.set_physics_process(false)
	for x in [foe, mate]:
		x.rider.set_physics_process(false)
	var at := 300.0
	var dir: Vector3 = ride.course.direction_at(at)
	var side: Vector3 = dir.cross(Vector3.UP)
	var p: Vector3 = ride.course.start_at(at)
	ride.rider.global_position = p + dir * 6.0 + side * 2.0
	ride.rider.velocity = dir * 4.0
	for x in [foe, mate]:
		x.rider.global_position = p
		x.rider.heading = dir
		x.rider.velocity = dir * 12.0
		x.rider.on_snow = true
		x.bot.s = x.bot.course.locate(p).s
		x.bot.drive(x.rider, 1.0 / 60.0)
	ok = _check("6 m behind the rider, the one with the grudge steers at it (%+.2f) and the other doesn't hunt"
			% foe.rider.steer, foe.bot.hunting and not mate.bot.hunting and foe.rider.steer > 0.0) and ok
	foe.rider.global_position = ride.rider.global_position - dir * 0.6
	foe.rider.velocity = dir * 12.0
	foe.touched = -INF
	ride.race_ride._touch(foe)
	ok = _check("into the rider at 8 m/s closing it knocks it down (by %s), with no new grudge for that"
			% (ride.rider.crashes.back().get("by", "") if not ride.rider.crashes.is_empty() else ""),
			ride.rider.fallen and not foe.rider.fallen and ride.career.grudge(hated) == 1) and ok
	ride.show_menu()
	await physics_frame
	# The most it can hold, all three: faster than without, and still no wall hit.
	var e := _event(ride, GRUDGE_RACE)
	var who: Array = ride.events_data.race_rivals
	for id in who:
		ride.career.grudges[id] = Rivals.GRUDGE_MAX
	ride.start_event(e)
	var d: Dictionary = await _race(ride)
	var faster := true
	var lines := []
	var clean := true
	for o in ride.others:
		var was: float = times.get("%s %s" % [e.id, o.id], INF)
		lines.append("%s %.1f s, %.1f s without" % [o.name, o.finish, was])
		faster = faster and (o.finish < was or was == INF)
		clean = clean and o.finish < INF and o.rider.impacts.is_empty()
	ok = _check("%s with every grudge at its most: %s, rider knocked down %d times (ridden %s)" % [e.course, ", ".join(PackedStringArray(lines)),
			ride.rider.crashes.filter(func(x): return x.why == "knock").size(), d.sha], faster and clean) and ok
	return ok


## The name tags in TAG_RACE with part 1's ride as its ghost, at each of TAG_SIZES: at the count, then at TAG_SHOTS_S of the
## race clock, the rider waiting TAG_DELAY_S after the count and then on the autopilot, as capture_ride.gd's race frames.
## The first rival holds a grudge, so one tag has the grudge's colour.
func _tags(ride: Node) -> bool:
	print("tags")
	var ok := true
	var e := _event(ride, TAG_RACE)
	var was := get_root().size
	ride.career.grudges.clear()
	ride.career.grudges[ride.events_data.race_rivals[0]] = 1
	for size in TAG_SIZES:
		ride.show_menu()
		await physics_frame
		get_root().size = size
		_first_ghost.save(ride.ghosts.path_of(ride.timed_ride.best_key(ride.course_named(e.course))))
		ride.autopilot_on = false  # part 4's race left P on; the rider waits at the start, as capture_ride.gd's does
		ride.start_event(e)
		for i in TAG_COUNT_FRAMES:
			await physics_frame
		var at := "%d x %d" % [size.x, size.y]
		ok = _tag_check(ride, "%s, at the count" % at) and ok
		while ride.state == ride.State.COUNT:
			await physics_frame
		for i in roundi(TAG_DELAY_S * Engine.physics_ticks_per_second):
			await physics_frame
		ride.toggle_autopilot()
		for when in TAG_SHOTS_S:
			while ride.clock < when and ride.state == ride.State.RIDE:
				await physics_frame
			ok = _tag_check(ride, "%s, %.0f s in" % [at, when]) and ok
		# Then the field moved onto one spot near the top of the screen, the ghost nearest and the rivals a metre apart behind
		# it, between two physics frames: the tags stack up from there until the top hides the rest, the rivals' first though
		# the ghost is nearer. The next start puts them back.
		var cam: Camera3D = get_root().get_camera_3d()
		var spot := Vector2(get_root().get_visible_rect().size.x / 2.0, TAG_CROWD_PX)
		var crowd: Array = ([ride.ghosts.figure] if ride.ghosts.figure else []) + ride.others.map(func(o): return o.rider)
		for i in crowd.size():
			crowd[i].global_position = cam.project_position(spot, TAG_CROWD_M + i)
		ok = _tag_check(ride, "%s, crowded %.0f px from the top" % [at, TAG_CROWD_PX]) and ok
	ride.show_menu()
	await physics_frame
	get_root().size = was
	return ok


## The tags now, from the camera that looks. No two shown tags' screen rects cross. A shown tag lies wholly on the screen
## and holds its text's measured size, and a HUD tag stands over the point unproject_position() gives for its rider,
## centred on it unless held at an edge of the screen. A tag hidden in front of the camera
## has that point off the screen, or no room in the column over it (_room()). The nearest rival on the screen has its tag
## shown. Each rival's names it in white, or in one colour for a grudge, and the ghost's names it in a colour of its own.
func _tag_check(ride: Node, when: String) -> bool:
	var cam: Camera3D = get_root().get_camera_3d()
	var screen: Rect2 = get_root().get_visible_rect()
	var layer: Node = ride.hud.find_child("NameTags", true, false)
	if layer:
		layer.lay_out()  # for the riders as this frame has them: the next physics step moves them
	var rows := _tag_rows(ride, cam, layer)
	var faults := []
	if ride.ghosts.figure == null:
		faults.append("the ghost isn't out")
	var front := rows.filter(func(r): return not r.behind)
	var shown := front.filter(func(r): return r.shown)
	for i in shown.size():
		for j in range(i + 1, shown.size()):
			if shown[i].rect.intersects(shown[j].rect):
				faults.append("%s %s and %s %s cross" % [shown[i].text, _px(shown[i].rect), shown[j].text, _px(shown[j].rect)])
	for r in shown:
		var x := clampf(r.at.x - r.rect.size.x / 2.0, 0.0, screen.size.x - r.rect.size.x)  # centred, or held at an edge
		if r.hud and (absf(r.rect.position.x - x) > TAG_PX or (r.rect.end.y > r.at.y + TAG_PX and r.rect.position.y > TAG_PX)):
			faults.append("%s %s isn't over its rider's point %.0f,%.0f" % [r.text, _px(r.rect), r.at.x, r.at.y])
		if not screen.encloses(r.rect):
			faults.append("%s %s is cut off by the screen's edge" % [r.text, _px(r.rect)])
		if r.rect.size.x < r.measured.x or r.rect.size.y < r.measured.y:
			faults.append("%s %s is smaller than its text, %.0fx%.0f" % [r.text, _px(r.rect), r.measured.x, r.measured.y])
	for r in front:
		if r.text == "":
			faults.append("%s has no tag" % r.name)
		elif not r.shown and screen.has_point(r.at):
			var room = _room(r, shown, screen)
			if room != null:
				faults.append("%s is hidden with room for it at %s" % [r.text, _px(room)])
	var seen: Array = front.filter(func(r): return r.rival and screen.has_point(r.at))
	if not seen.is_empty():
		var near: Dictionary = seen.reduce(func(a, b): return a if a.dist <= b.dist else b)
		if not near.shown:
			faults.append("the nearest rival, %s at %.0f m, has its tag hidden" % [near.name, near.dist])
	var grudge_colours := []
	for r in rows.filter(func(x): return x.text != ""):
		if r.text != r.name:
			faults.append("%s's tag reads \"%s\"" % [r.name, r.text])
		if r.rival and r.grudge:
			grudge_colours.append(r.colour)
		elif r.rival and r.colour != Color.WHITE:
			faults.append("%s holds no grudge, yet its tag is %s" % [r.name, r.colour])
	for r in rows.filter(func(x): return x.text != ""):
		if r.rival and r.grudge and (r.colour != grudge_colours[0] or r.colour == Color.WHITE):
			faults.append("%s's tag, %s, isn't a grudge's colour" % [r.name, r.colour])
		if not r.rival and (r.colour == Color.WHITE or r.colour in grudge_colours):
			faults.append("the ghost's tag is %s, as a rival's" % r.colour)
	var said := []
	for r in rows:
		var how: String = _px(r.rect) if r.shown and not r.behind else ("behind the camera" if r.behind else "hidden (%s)" % r.why)
		said.append("%s %s" % [r.text if r.text != "" else r.name, how])
	return _check("%s: %s%s" % [when, ", ".join(PackedStringArray(said)), "" if faults.is_empty() else ":\n      " + "\n      ".join(faults)],
			faults.is_empty())


## Each rider that should have a tag, from cam: each rival on the course with the rider, and the ghost. For each, what it
## should read (name), whether it is a rival's and holds a grudge from the stage's start; and its tag as drawn: its text,
## colour, whether it is shown, its rect on the screen and its text's measured size there, and why the layer hid it. at is
## the point the tag stands over, on the screen; behind, whether that point is behind the camera; dist, how far it is. A
## Label3D tag, as main drew them, is the text's measured size at its distance, square to the camera as a billboard is.
func _tag_rows(ride: Node, cam: Camera3D, layer: Node) -> Array:
	var riders := []
	for o in ride.others:
		if o.rider.is_visible_in_tree():
			riders.append({"node": o.rider, "rival": true, "name": o.name, "grudge": o.bot.grudge > 0})
	if ride.ghosts.figure:
		riders.append({"node": ride.ghosts.figure, "rival": false, "grudge": false,
				"name": "Your best" if ride.ghosts.category == Bests.CLEAN else "Your assisted best"})
	var out := []
	for w in riders:
		var row := {"name": w.name, "rival": w.rival, "grudge": w.grudge, "text": "", "colour": Color.BLACK, "shown": false,
				"hud": false, "rect": Rect2(), "measured": Vector2.ZERO, "why": ""}
		var point: Vector3 = w.node.global_position
		var tag3d: Label3D = w.node.get_node_or_null("Tag")
		if tag3d:
			point = tag3d.global_position
			var font: Font = tag3d.font if tag3d.font else ThemeDB.fallback_font
			var size: Vector2 = font.get_string_size(tag3d.text, HORIZONTAL_ALIGNMENT_LEFT, -1, tag3d.font_size) * tag3d.pixel_size
			var rect := Rect2(cam.unproject_position(point), Vector2.ZERO)
			for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				rect = rect.expand(cam.unproject_position(point + cam.global_basis.x * c.x * size.x / 2.0 + cam.global_basis.y * c.y * size.y / 2.0))
			row.merge({"text": tag3d.text, "colour": tag3d.modulate, "shown": tag3d.is_visible_in_tree(), "rect": rect, "measured": rect.size}, true)
		elif layer:
			for t in layer.rows:
				if t.rider == w.node:
					var l: Label = t.label
					point = t.at
					row.merge({"text": l.text, "colour": l.modulate, "shown": l.is_visible_in_tree(), "hud": true, "rect": l.get_global_rect(),
							"measured": l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")),
							"why": t.why}, true)
		row.merge({"at": cam.unproject_position(point), "behind": cam.is_position_behind(point), "dist": cam.global_position.distance_to(point)}, true)
		out.append(row)
	return out


## A place for hidden tag r in the column over its point (held on the screen sideways), on the screen and TAG_PX clear of
## every shown tag: room it was hidden from. The lowest such place has its foot on that point or TAG_PX over a shown tag's
## top, so those are tried. null if there is none.
static func _room(r: Dictionary, shown: Array, screen: Rect2):
	var size: Vector2 = r.rect.size
	var x := clampf(r.at.x - size.x / 2.0, 0.0, screen.size.x - size.x)
	var feet := [r.at.y]
	for s in shown:
		feet.append(s.rect.position.y - TAG_PX)
	for foot in feet:
		var place := Rect2(x, foot - size.y, size.x, size.y)
		if foot > r.at.y or place.position.y < TAG_PX:
			continue
		if not shown.any(func(s): return s.rect.intersects(place.grow(TAG_PX))):
			return place
	return null


static func _px(r: Rect2) -> String:
	return "%.0f,%.0f %.0fx%.0f" % [r.position.x, r.position.y, r.size.x, r.size.y]


func _event(ride: Node, id: String) -> Dictionary:
	return ride.events_data.events.filter(func(x): return x.id == id)[0]


func _check(what: String, cond: bool) -> bool:
	print("  %s: %s" % [what, "ok" if cond else "FAIL"])
	return cond
