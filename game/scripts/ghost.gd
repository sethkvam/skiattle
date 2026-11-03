extends RefCounted
## Ghosts (task X1): a rider recorded as snapshots and drawn again.
##
## A snapshot is one rider at one moment, FIELDS floats in a PackedFloat32Array:
##   t (s), x, y, z (m), yaw (rad, of the heading), nx, nz (the normal the body lines up with; ny follows),
##   steer, air_s (s), air_pitch (rad), flags (the FLAG_ bits).
## That is what the rider's figure takes (rider_figure.gd's Pose), bar the velocity, which comes from the
## positions either side. snapshot() takes one off a rider, a Track holds them in time order and gives the
## rider's state at any time between them (at()), and draw() poses a figure with it. A run is recorded at every
## physics frame; another stream (M1's riders at 20 Hz) can add snapshots at any rate, since each carries its t.
## A Track's file is one store_var of {version, key, kind, time_s, data}.
##
## Keeper does this for a run in ride.gd: it records the run, keeps the fastest for each key in a file
## under `folder`, and draws that one alongside the next run. A ghost is only drawn: it has no collider,
## and no ride reads it, so it can't change a ride.

const Bests = preload("res://scripts/bests.gd")
const Rider = preload("res://scripts/rider.gd")
const RiderFigure = preload("res://scripts/rider_figure.gd")

const FIELDS := 11
const VERSION := 2
const EXT := ".ghost"
const SEE_THROUGH := 0.55  # how see-through a ghost's figure is
const GAP_EVERY_S := 1.0   # s between the ghost's positions its gap is read from
const GAP_WINDOW_M := 120.0 # m along the line the next of them is looked for
const FLAG_ON_SNOW := 1
const FLAG_TUCK := 2
const FLAG_BRAKE := 4
const FLAG_FALLEN := 8
const FLAG_SWITCH := 16
const FLAG_GRINDING := 32
const FLAG_WALL := 64
const FLAG_WATER := 128
const FLAG_SUNK := 256
const FLAG_POPPED := 512


## Rider r now, at time t on the run's clock.
static func snapshot(r, t: float) -> PackedFloat32Array:
	var p: Vector3 = r.global_position
	var n: Vector3 = r.wall_normal if r.wall_riding else (r.ground_normal if r.on_snow else r._spot_up)
	var flags: int = (FLAG_ON_SNOW if r.on_snow else 0) | (FLAG_TUCK if r.tuck else 0) | (FLAG_BRAKE if r.brake else 0) \
			| (FLAG_FALLEN if r.fallen else 0) | (FLAG_SWITCH if r.riding_switch else 0) | (FLAG_GRINDING if r.grinding else 0) \
			| (FLAG_WALL if r.wall_riding else 0) | (FLAG_WATER if r.on_water else 0) | (FLAG_SUNK if r.sunk else 0) \
			| (FLAG_POPPED if r._popped else 0)
	return PackedFloat32Array([t, p.x, p.y, p.z, atan2(r.heading.x, r.heading.z), n.x, n.z, r.steer, r.air_s, r._air_pitch, flags])


## Poses figure f (a Rider that isn't riding, as make_figure() makes one) in state {pos, velocity, yaw, normal,
## steer, air_s, air_pitch, flags}, a frame of delta s on from the last.
static func draw(f, state: Dictionary, delta: float) -> void:
	f.global_position = state.pos
	var p := RiderFigure.Pose.new()
	var flags: int = state.flags
	p.heading = Vector3(sin(state.yaw), 0.0, cos(state.yaw))
	p.velocity = state.velocity
	p.wall_riding = flags & FLAG_WALL != 0
	p.wall_normal = state.normal if p.wall_riding else Vector3.ZERO
	p.ground_normal = state.normal if not p.wall_riding else Vector3.UP
	p.spot_up = p.ground_normal
	p.on_snow = flags & FLAG_ON_SNOW != 0
	p.tuck = flags & FLAG_TUCK != 0
	p.brake = flags & FLAG_BRAKE != 0
	p.fallen = flags & FLAG_FALLEN != 0
	p.riding_switch = flags & FLAG_SWITCH != 0
	p.grinding = flags & FLAG_GRINDING != 0
	p.on_water = flags & FLAG_WATER != 0
	p.sunk = flags & FLAG_SUNK != 0
	p.popped = flags & FLAG_POPPED != 0
	p.steer = state.steer
	p.turn = state.steer * lerpf(f.profile.turn_slow, f.profile.turn_fast, clampf(state.velocity.length() / Rider.TURN_V, 0.0, 1.0))
	p.air_s = state.air_s
	p.air_pitch = state.air_pitch
	f.figure.pose(p, delta)


## A figure to draw snapshots with, on the plank of that kind: a Rider with its physics off and no
## collider, see-through. Its Tag labels it.
static func make_figure(root: Node, kind: String, label: String) -> CharacterBody3D:
	var f: CharacterBody3D = Rider.new()
	var path := "res://riders/%s.tres" % kind
	if ResourceLoader.exists(path):
		f.profile = load(path)
	root.add_child(f)
	f.set_physics_process(false)
	f.collision_layer = 0
	f.collision_mask = 0
	_see_through(f)
	var tag := Label3D.new()
	tag.name = "Tag"
	tag.text = label
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.position = Vector3(0.0, 2.3, 0.0)
	tag.font_size = 48
	tag.pixel_size = 0.008
	tag.outline_size = 10
	tag.modulate = Color(0.75, 0.9, 1.0, 0.8)
	f.add_child(tag)
	return f


static func _see_through(n: Node) -> void:
	for c in n.get_children():
		if c is GeometryInstance3D:
			c.transparency = SEE_THROUGH
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_see_through(c)


## Snapshots in time order.
class Track:
	var key := ""
	var kind := "ski"
	var time_s := INF      # the run's time, once it is over
	var data := PackedFloat32Array()

	func add(snap: PackedFloat32Array) -> void:
		data.append_array(snap)

	func size() -> int:
		return data.size() / FIELDS

	func time_of(i: int) -> float:
		return data[i * FIELDS]

	func position_of(i: int) -> Vector3:
		var o := i * FIELDS
		return Vector3(data[o + 1], data[o + 2], data[o + 3])

	## The last snapshot at or before t (the first, before them all).
	func index_at(t: float) -> int:
		var lo := 0
		var hi := size() - 1
		while lo < hi:
			var mid := (lo + hi + 1) / 2
			if data[mid * FIELDS] <= t:
				lo = mid
			else:
				hi = mid - 1
		return lo

	## The rider's position at time t, straight between the snapshots round it, held at either end.
	func position_at(t: float) -> Vector3:
		var i := index_at(t)
		if i >= size() - 1:
			return position_of(i)
		var t0 := time_of(i)
		var t1 := time_of(i + 1)
		return position_of(i).lerp(position_of(i + 1), clampf((t - t0) / maxf(t1 - t0, 1e-6), 0.0, 1.0))

	## The rider's state at time t, for draw().
	func at(t: float) -> Dictionary:
		var i := index_at(t)
		var j := mini(i + 1, size() - 1)
		var a := i * FIELDS
		var b := j * FIELDS
		var f := clampf((t - data[a]) / maxf(data[b] - data[a], 1e-6), 0.0, 1.0)
		var near := a if f < 0.5 else b  # what can't be halved, from the nearer of the two
		var nx := lerpf(data[a + 5], data[b + 5], f)
		var nz := lerpf(data[a + 6], data[b + 6], f)
		var moved := position_of(j) - position_of(i)
		return {"pos": position_at(t), "velocity": moved / maxf(data[b] - data[a], 1e-6) if j > i else Vector3.ZERO,
				"yaw": lerp_angle(data[a + 4], data[b + 4], f),
				"normal": Vector3(nx, sqrt(maxf(1.0 - nx * nx - nz * nz, 0.0)), nz),
				"steer": lerpf(data[a + 7], data[b + 7], f), "air_s": data[near + 8], "air_pitch": data[near + 9],
				"flags": int(data[near + 10])}

	func save(path: String) -> bool:
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f == null:
			return false
		f.store_var({"version": VERSION, "key": key, "kind": kind, "time_s": time_s, "data": data})
		f.close()
		return true

	## The track in the file at path, or null if there is none or it isn't one. Reads no objects.
	static func read(path: String) -> Track:
		if not FileAccess.file_exists(path):
			return null
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null or f.get_length() == 0:
			return null
		var d = f.get_var(false)
		f.close()
		if not d is Dictionary or d.get("version") != VERSION or not d.get("data") is PackedFloat32Array \
				or d.data.is_empty() or d.data.size() % FIELDS != 0:
			return null
		var t := Track.new()
		t.key = String(d.get("key", ""))
		t.kind = String(d.get("kind", "ski"))
		t.time_s = float(d.get("time_s", INF))
		t.data = d.data
		return t


## Records the run under way and draws the best one kept for it. folder: where the files go.
class Keeper:
	var root: Node
	var folder := ""
	var recording: Track = null  # the run under way, null where there's nothing to record
	var best: Track = null       # the ghost it races, null without one
	var figure: CharacterBody3D = null
	var category: String = Bests.CLEAN  # of the run under way: the ghost it races, and the file it is kept in
	var _course = null
	var _ghost = load("res://scripts/ghost.gd")  # an inner class sees the outer constants, not its functions
	var _gap_s := PackedFloat32Array()  # the arc length the ghost had reached each GAP_EVERY_S

	func _init(map_root: Node, ghost_folder: String) -> void:
		root = map_root
		folder = ghost_folder

	## The file a key's ghost is kept in, one for each category (scripts/bests.gd).
	func path_of(key: String, cat := Bests.CLEAN) -> String:
		return folder.path_join(Bests.key_in(key, cat).validate_filename() + EXT)

	## A run begins: record it under key ("" for nothing) on the plank of that kind, and bring out the clean ghost
	## kept under that key, on course c. It stays clean until the run uses an assist (assisted()).
	func begin(key: String, kind: String, c) -> void:
		stop()
		category = Bests.CLEAN
		if key == "":
			return
		recording = Track.new()
		recording.key = key
		recording.kind = kind
		_course = c
		_bring_out()

	## The run has used an assist, so it is assisted from here on: it races the fastest assisted ghost, if any.
	func assisted() -> void:
		if category == Bests.ASSISTED or recording == null:
			return
		category = Bests.ASSISTED
		_drop_ghost()
		_bring_out()

	func _bring_out() -> void:
		best = Track.read(path_of(recording.key, category))
		if best == null:
			return
		figure = _ghost.make_figure(root, best.kind, "Your best" if category == Bests.CLEAN else "Your assisted best")
		_read_gaps(_course)
		_ghost.draw(figure, best.at(0.0), 1.0)

	## Each physics frame of the ride, at time t, before the rider moves: so the rider is where it was a frame
	## ago, and the ghost goes where it is about to be, the two a frame's move on together.
	func tick(r, t: float, delta: float) -> void:
		if recording:
			recording.add(_ghost.snapshot(r, t - delta))
		if figure:
			_ghost.draw(figure, best.at(t), delta)

	## The run is over at time t. counts: whether it may stand as a best (it crossed the finish, and missed no
	## gate). Keeps it if it beats the one kept, and the ghost goes. Returns whether it kept it.
	func finish(t: float, counts: bool) -> bool:
		var run := recording
		var was := best
		stop()
		if run == null or not counts or run.size() == 0 or (was != null and was.time_s <= t):
			return false
		run.time_s = t
		DirAccess.make_dir_recursive_absolute(folder)
		return run.save(path_of(run.key, category))

	## The run's over, or left: the ghost goes.
	func stop() -> void:
		recording = null
		_drop_ghost()

	func _drop_ghost() -> void:
		best = null
		_gap_s = PackedFloat32Array()
		if figure:
			figure.queue_free()
			figure = null

	## How far behind (+) the ghost at arc length s and time t: t against when the ghost got to s. INF without
	## a ghost, or past where it went.
	func gap(s: float, t: float) -> float:
		var n := _gap_s.size()
		if n < 2 or s > _gap_s[n - 1]:
			return INF
		var lo := 0
		var hi := n - 1
		while lo < hi:
			var mid := (lo + hi + 1) / 2
			if _gap_s[mid] <= s:
				lo = mid
			else:
				hi = mid - 1
		var f := 0.0
		if lo < n - 1:
			f = clampf((s - _gap_s[lo]) / maxf(_gap_s[lo + 1] - _gap_s[lo], 0.01), 0.0, 1.0)
		return t - (lo + f) * GAP_EVERY_S

	func _read_gaps(c) -> void:
		var t := 0.0
		var reached := 0.0
		while t <= best.time_s:
			var at: Dictionary = c.locate(best.position_at(t), reached, GAP_WINDOW_M)
			reached = maxf(reached, at.s)
			_gap_s.append(reached)
			t += GAP_EVERY_S
