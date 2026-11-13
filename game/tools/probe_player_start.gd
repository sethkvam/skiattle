# One-off probe for T4: does a player's second start ride as a first one? Plays the game mode's own paths and compares
# the rider's state on every tick with a first ride:
#   godot --headless --fixed-fps 60 --path game --script res://tools/probe_player_start.gd -- <plain|putback|bus|direct> <rider> [rows-file]
# It backs the README's table in "What rode before a ride". It's in no gate step and reaches into ride.gd's private names, so
# expect to mend it before running it again. `plain` compares Restart and R with a first ride, `putback` a free-ride's put-back
# with the same place in a new scene; `bus` and `direct` write the rows to compare with cmp.
extends SceneTree

const Course = preload("res://scripts/course.gd")
const Scratch = preload("res://tools/scratch.gd")
const Autopilot = preload("res://scripts/autopilot.gd")

const TICKS := 360
const RUN := "Kinnear Park to Elliott Avenue"
const BUS_KEY := "crystal"
const FIELDS := ["global_position", "velocity", "heading", "ground_normal", "on_snow", "on_water", "sunk",
		"air_s", "charge", "clock", "fallen", "fall_s", "wall_riding", "wall_normal", "grinding", "grind_lean",
		"grind_m", "grind_v", "riding_switch", "steer", "tuck", "brake", "jump", "spin", "flip", "grab", "wall_ride",
		"deck_flip", "deck_shove", "_air_yaw", "_air_pitch", "_spot_up", "_down_s", "_touch_v", "_touch_vn",
		"_deck_roll", "_deck_yaw", "_deck_rest_yaw", "_manual", "_slip_s"]


class Bot:
	var bot = null

	func drive(r, delta: float) -> void:
		bot.drive(r, delta)


class Tuck:
	func drive(r, _delta: float) -> void:
		r.tuck = true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	Scratch.saves()
	var flow: String = args[0]
	var rider_name: String = args[1]
	match flow:
		"plain":
			await _plain(rider_name)
		"putback":
			await _putback(rider_name)
		"bus":
			await _bus(rider_name, args[2])
		"direct":
			await _direct(rider_name, args[2])
	print("probe %s %s: done" % [flow, rider_name])
	quit(0)


func _load(path: String) -> Node3D:
	var scene: Node3D = load(path).instantiate()
	get_root().add_child(scene)
	for i in 5:
		await physics_frame
	return scene


## TICKS rows of the rider's state, one each tick it runs, read as test_runs.gd reads them.
func _rows(rider: CharacterBody3D, ticks := TICKS) -> Array:
	var rows := []
	var last: float = rider.clock
	var waited := 0
	while rows.size() < ticks and waited < ticks + 1200:
		await physics_frame
		waited += 1
		if rider.clock == last:
			continue
		last = rider.clock
		var st := []
		for f: String in FIELDS:
			st.append(rider.get(f))
		rows.append(st)
	return rows


func _cmp(label: String, a: Array, b: Array) -> void:
	var n := mini(a.size(), b.size())
	for i in n:
		if var_to_bytes(a[i]) != var_to_bytes(b[i]):
			var ch := []
			for k in FIELDS.size():
				if var_to_bytes(a[i][k]) != var_to_bytes(b[i][k]):
					ch.append("%s %s -> %s" % [FIELDS[k], a[i][k], b[i][k]])
			print("%s: PARTS at tick %d of %d: %s" % [label, i + 1, n, ", ".join(ch).left(500)])
			var worst := 0.0
			for j in n:
				worst = maxf(worst, (a[j][0] as Vector3).distance_to(b[j][0]))
			print("%s: furthest apart over the %d ticks: %.3f m" % [label, n, worst])
			return
	print("%s: the same on all %d ticks%s" % [label, n, "" if a.size() == b.size() else " (rows %d and %d)" % [a.size(), b.size()]])


func _plain(rider_name: String) -> void:
	var scene := await _load("res://seattle.tscn")
	var ride: Node = scene.get_node("Ride")
	ride._use_profile(rider_name)
	var c = ride.course_named(RUN)
	var tape := Bot.new()
	tape.bot = Autopilot.new(c)
	ride.keys = tape
	ride.start_run(c)
	var first := await _rows(ride.rider)
	print("first ride on %s: ended the %d ticks at %s, %.1f m/s, on_snow %s" % [c.name, first.size(), ride.rider.global_position, ride.rider.velocity.length(), ride.rider.on_snow])
	# Restart, under P1's pause.
	ride.pause.open()
	for i in 5:
		await process_frame
	ride.pause.panel._pressed_restart()
	tape.bot = Autopilot.new(c)
	var again := await _rows(ride.rider)
	_cmp("Restart under the pause", first, again)
	# R: back to the last checkpoint, with no count: the handler's one line.
	print("checkpoint for R: %.1f m" % ride.checkpoint)
	ride.respawn(ride.checkpoint)
	tape.bot = Autopilot.new(c)
	var r_rows := await _rows(ride.rider)
	_cmp("R", first, r_rows)
	ride.show_menu()


func _putback(rider_name: String) -> void:
	var scene := await _load("res://seattle.tscn")
	var ride: Node = scene.get_node("Ride")
	ride._use_profile(rider_name)
	var tuck := Tuck.new()
	ride.keys = tuck
	ride.free_ride_mode.start_free_ride()
	while ride.state != ride.State.RIDE:
		await physics_frame
	for i in 300:
		await physics_frame
	print("free-ride before the put-back: %s, %.1f m/s, on_snow %s" % [ride.rider.global_position, ride.rider.velocity.length(), ride.rider.on_snow])
	ride.free_ride_mode._free_ride_back("asked")
	var d := {"pos": ride.rider.global_position + Vector3.DOWN * Course.START_OVER_M, "dir": ride.rider.heading, "kind": "put back"}
	var again := await _rows(ride.rider)
	# The same place as the first ride of a new scene.
	ride.show_menu()
	scene.queue_free()
	await process_frame
	scene = await _load("res://seattle.tscn")
	ride = scene.get_node("Ride")
	ride._use_profile(rider_name)
	ride.keys = tuck
	ride.free_ride_mode.start_free_ride(d.pos, d.dir)
	ride.free_ride_mode._place_free_ride(d)
	var first := await _rows(ride.rider)
	print("first free-ride tick count %d, put-back %d" % [first.size(), again.size()])
	_cmp("free-ride put-back", first, again)
	ride.show_menu()


## A ride on the first run of a map come to by bus after a ride in Seattle, to compare with _direct()'s.
func _bus(rider_name: String, out: String) -> void:
	var maps: Node = get_root().get_node("Maps")
	change_scene_to_file(maps.seattle_scene)
	for i in 30:
		await process_frame
	var ride: Node = current_scene.get_node("Ride")
	var old_rider: CharacterBody3D = ride.rider
	ride._use_profile(rider_name)
	var c = ride.course_named(RUN)
	var tape := Bot.new()
	tape.bot = Autopilot.new(c)
	ride.keys = tape
	ride.start_run(c)
	await _rows(ride.rider, 200)
	print("in Seattle: ridden to %s, %.1f m/s, on_snow %s" % [ride.rider.global_position, ride.rider.velocity.length(), ride.rider.on_snow])
	var old_id := old_rider.get_instance_id()
	var route: Dictionary = {}
	for r in maps.routes:
		if r.key == BUS_KEY:
			route = r
	maps.board(route)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 180000:
		await process_frame
		if maps.current == BUS_KEY and current_scene and current_scene.get_node_or_null("Ride") \
				and String(current_scene.get_meta("map_key", "seattle")) == BUS_KEY:
			break
	for i in 30:
		await physics_frame
	ride = current_scene.get_node("Ride")
	print("after the bus: rider instance %d, was %d; old one valid %s; on floor %s, floor normal %s, clock %.3f" % [ride.rider.get_instance_id(), old_id, is_instance_id_valid(old_id), ride.rider.is_on_floor(), ride.rider.get_floor_normal(), ride.rider.clock])
	await _first_on(ride, rider_name, out)


func _direct(rider_name: String, out: String) -> void:
	var maps: Node = get_root().get_node("Maps")
	var route: Dictionary = {}
	for r in maps.routes:
		if r.key == BUS_KEY:
			route = r
	change_scene_to_file(route.scene)
	for i in 60:
		await process_frame
	for i in 30:
		await physics_frame
	await _first_on(current_scene.get_node("Ride"), rider_name, out)


func _first_on(ride: Node, rider_name: String, out: String) -> void:
	ride._use_profile(rider_name)
	var c = ride.courses[0]
	var tape := Bot.new()
	tape.bot = Autopilot.new(c)
	ride.keys = tape
	ride.start_run(c)
	var rows := await _rows(ride.rider)
	print("first ride on %s: %d ticks, ended at %s, %.1f m/s" % [c.name, rows.size(), ride.rider.global_position, ride.rider.velocity.length()])
	var f := FileAccess.open(out, FileAccess.WRITE)
	for row in rows:
		f.store_line(JSON.stringify(row, "", false, true))
	f.close()
	ride.show_menu()
