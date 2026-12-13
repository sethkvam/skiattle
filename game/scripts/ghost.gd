extends RefCounted
## Ghost recording, interpolation, file persistence, and non-colliding playback.
##
## A snapshot captures one rider at one timestamp as FIELDS floats in a
## PackedFloat32Array:
##   t (s), x, y, z (m), yaw (rad), nx, nz (surface normal X/Z, Y reconstructed),
##   steer, air_s (s), air_pitch (rad), flags (FLAG_* bitmask).
##
## This provides everything RiderFigure.Pose needs except velocity, which Track.at()
## derives from adjacent snapshot positions. Local runs record at every physics
## frame, while networked peers stream snapshots at 20 Hz (scripts/net.gd) using
## the same format since each sample carries its own timestamp.
##
## Track files store a single serialized dictionary: {version, key, kind, time_s, data}.
## Keeper manages recording and ghost playback for ride.gd, saving the fastest
## completed run per key and assist category. Ghost figures have no colliders and
## cannot influence rider physics.

const Bests = preload("res://scripts/bests.gd")
const Rider = preload("res://scripts/rider.gd")
const RiderFigure = preload("res://scripts/rider_figure.gd")

## Number of float32 values packed per snapshot frame.
const FIELDS := 11
## Binary ghost file schema version. Files with other versions are ignored on load.
const VERSION := 2
## Filename extension for saved ghost tracks.
const EXT := ".ghost"
## Visual transparency applied to ghost figures (0.0 opaque to 1.0 invisible).
const SEE_THROUGH := 0.55
## Sampling interval in seconds used to build the course-progress split table for gap().
const GAP_EVERY_S := 1.0
## Forward search window in metres along the course when projecting ghost positions for gap().
const GAP_WINDOW_M := 120.0
## Snapshot flag bit indicating the rider is in contact with snow.
const FLAG_ON_SNOW := 1
## Snapshot flag bit indicating the rider is tucked.
const FLAG_TUCK := 2
## Snapshot flag bit indicating the rider is braking.
const FLAG_BRAKE := 4
## Snapshot flag bit indicating the rider has fallen.
const FLAG_FALLEN := 8
## Snapshot flag bit indicating the rider is riding switch.
const FLAG_SWITCH := 16
## Snapshot flag bit indicating the rider is grinding a rail.
const FLAG_GRINDING := 32
## Snapshot flag bit indicating the rider is wall-riding.
const FLAG_WALL := 64
## Snapshot flag bit indicating the rider is skimming water.
const FLAG_WATER := 128
## Snapshot flag bit indicating the rider has sunk in water.
const FLAG_SUNK := 256
## Snapshot flag bit indicating the rider jumped or popped into the air.
const FLAG_POPPED := 512


## Captures rider r's pose and flags at elapsed run time t as a FIELDS-element PackedFloat32Array.
static func snapshot(r, t: float) -> PackedFloat32Array:
	var p: Vector3 = r.global_position
	var n: Vector3 = r.wall_normal if r.wall_riding else (r.ground_normal if r.on_snow else r._spot_up)
	var flags: int = (FLAG_ON_SNOW if r.on_snow else 0) | (FLAG_TUCK if r.tuck else 0) | (FLAG_BRAKE if r.brake else 0) \
			| (FLAG_FALLEN if r.fallen else 0) | (FLAG_SWITCH if r.riding_switch else 0) | (FLAG_GRINDING if r.grinding else 0) \
			| (FLAG_WALL if r.wall_riding else 0) | (FLAG_WATER if r.on_water else 0) | (FLAG_SUNK if r.sunk else 0) \
			| (FLAG_POPPED if r._popped else 0)
	return PackedFloat32Array([t, p.x, p.y, p.z, atan2(r.heading.x, r.heading.z), n.x, n.z, r.steer, r.air_s, r._air_pitch, flags])


## Poses non-physics figure f (created by make_figure()) from interpolated state over delta seconds.
## Expected state keys: pos, velocity, yaw, normal, steer, air_s, air_pitch, flags.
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


## Instantiates a non-colliding Rider figure under root for equipment kind (e.g. "ski", "snowboard").
## Physics processing and collision layers are disabled. Sets translucent rendering when see_through is true.
static func make_figure(root: Node, kind: String, see_through := true) -> CharacterBody3D:
	var f: CharacterBody3D = Rider.new()
	var path := "res://riders/%s.tres" % kind
	if ResourceLoader.exists(path):
		f.profile = load(path)
	root.add_child(f)
	f.set_physics_process(false)
	f.collision_layer = 0
	f.collision_mask = 0
	if see_through:
		_see_through(f)
	return f


static func _see_through(n: Node) -> void:
	for c in n.get_children():
		if c is GeometryInstance3D:
			c.transparency = SEE_THROUGH
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_see_through(c)


## Chronological sequence of rider snapshots supporting interpolation and binary serialization.
class Track:
	## Course and rider key identifying which run this track belongs to.
	var key := ""
	## Rider equipment profile kind used during the recorded run.
	var kind := "ski"
	## Official finish time in seconds once the run completes (INF while unfinished).
	var time_s := INF
	## Flat packed float buffer storing FIELDS floats per snapshot.
	var data := PackedFloat32Array()

	## Appends one FIELDS-element snapshot to the track.
	func add(snap: PackedFloat32Array) -> void:
		data.append_array(snap)

	## Returns the number of snapshots stored in the track.
	func size() -> int:
		return data.size() / FIELDS

	## Returns the timestamp in seconds of snapshot index i.
	func time_of(i: int) -> float:
		return data[i * FIELDS]

	## Returns the 3D world position of snapshot index i.
	func position_of(i: int) -> Vector3:
		var o := i * FIELDS
		return Vector3(data[o + 1], data[o + 2], data[o + 3])

	## Binary-searches for the last snapshot index at or before time t (0 if before all snapshots).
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

	## Returns the linearly interpolated world position at time t, clamped to the track endpoints.
	func position_at(t: float) -> Vector3:
		var i := index_at(t)
		if i >= size() - 1:
			return position_of(i)
		var t0 := time_of(i)
		var t1 := time_of(i + 1)
		return position_of(i).lerp(position_of(i + 1), clampf((t - t0) / maxf(t1 - t0, 1e-6), 0.0, 1.0))

	## Returns the interpolated rider state dictionary at time t for draw().
	## Continuous fields (pos, yaw, normal, steer) interpolate linearly while discrete fields
	## (air_s, air_pitch, flags) snap to the nearer surrounding snapshot.
	func at(t: float) -> Dictionary:
		var i := index_at(t)
		var j := mini(i + 1, size() - 1)
		var a := i * FIELDS
		var b := j * FIELDS
		var dt := maxf(data[b] - data[a], 1e-6)
		var f := clampf((t - data[a]) / dt, 0.0, 1.0)
		var near := a if f < 0.5 else b  # Discrete fields take the nearer snapshot.
		var nx := lerpf(data[a + 5], data[b + 5], f)
		var nz := lerpf(data[a + 6], data[b + 6], f)
		var p0 := position_of(i)
		var p1 := position_of(j)
		return {"pos": p0.lerp(p1, f), "velocity": (p1 - p0) / dt if j > i else Vector3.ZERO,
				"yaw": lerp_angle(data[a + 4], data[b + 4], f),
				"normal": Vector3(nx, sqrt(maxf(1.0 - nx * nx - nz * nz, 0.0)), nz),
				"steer": lerpf(data[a + 7], data[b + 7], f), "air_s": data[near + 8], "air_pitch": data[near + 9],
				"flags": int(data[near + 10])}

	## Serializes this track to path. Returns true on success.
	func save(path: String) -> bool:
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f == null:
			return false
		f.store_var({"version": VERSION, "key": key, "kind": kind, "time_s": time_s, "data": data})
		f.close()
		return true

	## Loads and validates a Track from path without deserializing Godot objects.
	## Returns null if missing, unreadable, wrong version, or malformed.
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


## Manages recording the active run and animating the saved best ghost alongside it.
class Keeper:
	## Scene parent node under which ghost figures are spawned.
	var root: Node
	## Directory path where ghost track files are saved and loaded.
	var folder := ""
	## Active Track currently being recorded, or null when not recording.
	var recording: Track = null
	## Saved best Track currently being raced against, or null if none exists.
	var best: Track = null
	## Visual figure node animating best, or null when no ghost is active.
	var figure: CharacterBody3D = null
	## Assist category of the active run (Bests.CLEAN or Bests.ASSISTED).
	var category: String = Bests.CLEAN
	var _course = null
	var _ghost = load("res://scripts/ghost.gd")  # Inner classes cannot call outer static functions directly.
	var _gap_s := PackedFloat32Array()           # Course arc length reached by best at every GAP_EVERY_S.

	## Creates a Keeper spawning ghosts under map_root and storing files in ghost_folder.
	func _init(map_root: Node, ghost_folder: String) -> void:
		root = map_root
		folder = ghost_folder

	## Returns the ghost file path for run key and assist category cat.
	func path_of(key: String, cat := Bests.CLEAN) -> String:
		return folder.path_join(Bests.key_in(key, cat).validate_filename() + EXT)

	## Starts recording a clean run under key ("" disables recording) on equipment kind for course c.
	## Spawns the saved clean ghost for key if one exists.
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

	## Switches the active run to Bests.ASSISTED and swaps in the fastest assisted ghost, if any.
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
		figure = _ghost.make_figure(root, best.kind)
		_read_gaps(_course)
		_ghost.draw(figure, best.at(0.0), 1.0)

	## Returns the HUD name tag label for the active ghost.
	func tag() -> String:
		return "Your best" if category == Bests.CLEAN else "Your assisted best"

	## Records a snapshot for rider r and advances the ghost figure at run time t over delta seconds.
	## Called before rider physics integrates, so the snapshot records t - delta while the ghost advances to t.
	func tick(r, t: float, delta: float) -> void:
		if recording:
			recording.add(_ghost.snapshot(r, t - delta))
		if figure:
			_ghost.draw(figure, best.at(t), delta)

	## Ends recording at elapsed time t and saves the track if counts is true and faster than best.
	## Returns true if a new ghost file was saved.
	func finish(t: float, counts: bool) -> bool:
		var run := recording
		var was := best
		stop()
		if run == null or not counts or run.size() == 0 or (was != null and was.time_s <= t):
			return false
		run.time_s = t
		DirAccess.make_dir_recursive_absolute(folder)
		return run.save(path_of(run.key, category))

	## Stops recording and removes any active ghost figure from the scene.
	func stop() -> void:
		recording = null
		_drop_ghost()

	func _drop_ghost() -> void:
		best = null
		_gap_s = PackedFloat32Array()
		if figure:
			figure.queue_free()
			figure = null

	## Returns the time split in seconds at course arc length s and run time t (positive = behind ghost).
	## Returns INF if no ghost is active or s exceeds the ghost's recorded distance.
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
