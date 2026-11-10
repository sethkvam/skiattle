# A full-precision trace of the rider through the game mode (scripts/ride.gd), for diffing a change to
# what runs beside the rider. tools/ride_trace.sh rides test_runs.gd, which removes the Ride node, so its
# traces can't show one.
#   godot --headless --fixed-fps 60 --path game --script res://tools/trace_game_mode.gd -- <out file>
# Rides RUNS and a line laid over a stair set under the autopilot on every profile, from the count to the
# finish or the time limit, and writes each tick's position and velocity. Run it before and after, then diff
# the files. `-- <out file> --no-book` rides it with the spot book asleep, so the two files show it writes nothing to the rider.
# The files it writes are in a scratch folder (tools/scratch.gd), never the player's. Not part of
# tools/validate.sh.
extends SceneTree

const Scratch = preload("res://tools/scratch.gd")

const Events = preload("res://scripts/events.gd")
const Course = preload("res://scripts/course.gd")

## The autopilot finds no spot on these (S1 clears a hand-picked run's line out to 3 m), so the stair set's line
## is there to make the spot book find one (scripts/spot_book.gd): its find saves the career file and sets the HUD.
const RUNS := ["Admiral to Alki Beach", "Queen Anne to the Needle"]
const KINDS := ["ski", "snowboard", "snowskate"]
const STAIR_MIN_M := 25.0
const STAIR_MAX_DEG := 28.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var out: String = OS.get_cmdline_user_args()[0]
	Scratch.saves()
	var scene: Node3D = load("res://seattle.tscn").instantiate()
	get_root().add_child(scene)
	for i in 5:
		await physics_frame
	var ride: Node = scene.get_node("Ride")
	if "--no-book" in OS.get_cmdline_user_args():
		ride.spot_book.set_physics_process(false)
		ride.rider.grinded.disconnect(ride.spot_book._on_grinded)
		ride.rider.wall_rode.disconnect(ride.spot_book._on_wall_rode)
	print("scene loaded in %.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0))
	var lines: Array = RUNS.map(func(n: String): return ride.course_named(n))
	lines.append(_over_stairs(scene))
	var f := FileAccess.open(out, FileAccess.WRITE)
	for kind: String in KINDS:
		ride._use_profile(kind)
		for c in lines:
			var run_name: String = c.name
			var t1 := Time.get_ticks_msec()
			ride.start_run(c)
			while ride.state == ride.State.COUNT:
				await physics_frame
			ride._toggle_autopilot()
			var limit := int((ride.course.length / 2.0 + 120.0) * Engine.physics_ticks_per_second)
			var tick := 0
			while ride.state == ride.State.RIDE and tick < limit:
				await physics_frame
				tick += 1
				var p: Vector3 = ride.rider.global_position
				var v: Vector3 = ride.rider.velocity
				f.store_line("%s %s %d %.9f %.9f %.9f %.9f %.9f %.9f" % [kind, run_name, tick, p.x, p.y, p.z, v.x, v.y, v.z])
			print("%s on %s: %d ticks, s %.0f m, in %.1fs" % [run_name, kind, tick, ride.s, (Time.get_ticks_msec() - t1) / 1000.0])
			ride._show_menu()
			await physics_frame
	f.close()
	print("trace in %.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0))
	quit(0)


## A course down the longest gentle rideable stair set, from the scene's metadata alone, so it runs without the book.
func _over_stairs(scene: Node) -> Variant:
	var best: PackedVector3Array = PackedVector3Array()
	var best_m := 0.0
	var at := ""
	for n: Node in scene.get_node("Spots").get_children():
		if n.get_meta("kind") != "stairs" or not n.get_meta("rideable", false) or n.get_meta("steepest_deg", 90.0) > STAIR_MAX_DEG:
			continue
		var l: PackedVector3Array = n.get_meta("line")
		var m := 0.0
		for i in l.size() - 1:
			m += l[i].distance_to(l[i + 1])
		if m >= STAIR_MIN_M and m > best_m:
			best = l.duplicate()
			best_m = m
			at = n.name
	if best[0].y < best[best.size() - 1].y:
		best.reverse()
	var c = Course.new()
	c.name = "over %s" % at
	for p in best:
		c.points.append(p + Vector3.UP)  # course points sit 1 m over the snow
	c._measure()
	return c
