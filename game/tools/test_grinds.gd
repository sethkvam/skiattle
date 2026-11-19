# Grinds a real OSM rail in res://seattle.tscn, headless:
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_grinds.gd
# Takes every rideable rail in the scene, its longest placed piece, from its higher end, and drops the
# rider on it along it, balancing, at DROP_V; the rail is checked to be the one street_spots.json has
# under its id. Terrain3D's collision follows the camera, so the camera goes with the rider. The
# candidates are the rails with no corner sharper than the lock, whose drop pays their friction. Each
# must lock, and at least SLID_MIN of them must be slid end to end; the longest RAILS are printed, and
# how all of them end. A rail wholly under the Sound's level is under its water, which takes the rider
# first (task O1): dropped over it, the rider must sink. Then, on the longest, the same drop 45° off the
# line must miss the lock, and 25° off it must lock. Exits 1 if a check fails.
extends SceneTree

const Rider = preload("res://scripts/rider.gd")
const Spots = preload("res://scripts/spots.gd")
const Survival = preload("res://scripts/survival.gd")

const DROP_V := 8.0
const RAILS := 5
const OVER_M := 0.02  # m over the line it is dropped from: within GRIND_TOUCH, so the body starts on the bar
const WHOLE_M := 1.0  # m of the piece it may miss: it starts half a metre in
const MU_PAID := 0.2  # a rail dropping at least this per metre pays its steel friction (profile mu_steel)
const SLID_MIN := 0.8  # share of the candidates slid whole: a bar beside the rail or a model stops some, bends upset a few


class Balancer:
	func drive(r, _delta: float) -> void:
		r.steer = r.balance_steer() if r.grinding else 0.0


var _cam: Camera3D
var _rider: CharacterBody3D
var _level := -INF


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var scene: Node3D = load("res://seattle.tscn").instantiate()
	var ride := scene.get_node_or_null("Ride")
	if ride:
		scene.remove_child(ride)
		ride.free()
	get_root().add_child(scene)
	_cam = Camera3D.new()
	scene.add_child(_cam)
	_cam.current = true
	scene.get_node("Terrain3D").set_camera(_cam)
	_rider = Rider.new()
	_rider.position = Vector3(0.0, 2000.0, 0.0)
	scene.add_child(_rider)
	for i in 3:
		await physics_frame
	print("scene loaded in %.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0))
	_level = Survival.sound_y(scene)

	var data: Dictionary = Spots.load_data()
	var by_id := {}
	for s in data.spots:
		by_id[int(s.id)] = s
	var rails := []
	for n in get_nodes_in_group("rail"):
		if n.get_meta("rideable", false):
			var line := _longest(n)
			if line[0].y < line[line.size() - 1].y:
				line.reverse()
			rails.append({"node": n, "line": line, "m": _length(line), "key": Spots.key_of(n), "candidate": _candidate(line)})
	# Longest first, and two of one length by Spots.key_of, which a rebuild keeps: Godot's sort isn't stable, and the
	# group's order follows spot_id, a place in a list sorted by height that a rebuild can move.
	rails.sort_custom(func(a, b): return a.m > b.m or (a.m == b.m and a.key < b.key))
	print("%d rideable rails in the scene" % rails.size())
	var ok := true
	var checked := 0
	var candidates := 0
	var slid := 0
	var missed := 0
	var ends := {}
	var drowned := []
	for r: Dictionary in rails:
		var id: int = r.node.get_meta("spot_id")
		var s: Dictionary = by_id.get(id, {})
		var in_file: bool = s.get("kind", "") == "rail" and Array(s.get("osm_ids", [])) == Array(r.node.get_meta("osm_ids"))
		ok = ok and in_file
		var top := -INF
		for q in r.line:
			top = maxf(top, q.y)
		if top < _level:
			var sank := await _sinks_over(r.line[0])
			drowned.append("rail %d, %.2f m at its top: %s" % [id, top, "sinks" if sank else "doesn't sink"])
			ok = ok and sank
			continue
		var g := await _drop(r.line, 0.0, r.m / 3.0 + 30.0)
		var end: String = g.get("end", "no lock")
		ends[end] = ends.get(end, 0) + 1
		if r.candidate:
			var whole: bool = end == "end" and g.get("length_m", 0.0) >= r.m - WHOLE_M and _rider.crashes.is_empty()
			candidates += 1
			slid += 1 if whole else 0
			missed += 1 if end == "no lock" else 0
			if checked < RAILS:
				checked += 1
				print("rail %d %s (OSM %s), %.0f m at up to %.1f°: slid %.1f m in %.1f s, %.1f -> %.1f m/s, %s" % [
						id, r.node.get_meta("spot_name"), r.node.get_meta("osm_ids"), r.m, r.node.get_meta("engine_deg"),
						g.get("length_m", 0.0), g.get("s", 0.0), g.get("v_in", 0.0), g.get("v_out", 0.0), end])
	var enough := slid >= SLID_MIN * candidates and slid >= RAILS and missed == 0
	ok = ok and enough
	print("%d candidates: %d slid end to end, %d didn't lock  -> %s" % [candidates, slid, missed, "PASS" if enough else "FAIL"])
	print("the %d of the %d rideable rails over the water end: %s" % [rails.size() - drowned.size(), rails.size(), ends])
	print("%d under the Sound's water (its level %.2f m), dropped over from 1 m above it: %s" % [drowned.size(), _level, "; ".join(drowned)])
	var first: PackedVector3Array = rails[0].line
	for case in [[25.0, true], [45.0, false]]:  # the lock takes a rail met within 30° of its line
		var deg: float = case[0]
		var g := await _drop(first, deg, 0.6, true)
		var want: bool = case[1]
		var pass_it: bool = bool(g.get("locked", false)) == want
		print("%.0f° off the line: locks %s  -> %s" % [deg, g.get("locked", false), "PASS" if pass_it else "FAIL"])
		ok = ok and pass_it
	print("grinds in %.1fs: %s" % [(Time.get_ticks_msec() - t0) / 1000.0, "PASS" if ok else "FAIL"])
	quit(0 if ok else 1)


## Drops the rider on the line near its start, deg off it, and rides until the grind ends or s
## seconds pass. Returns the grind, or {locked} when only_lock.
func _drop(line: PackedVector3Array, deg: float, s: float, only_lock := false) -> Dictionary:
	var along := (line[1] - line[0]).normalized()
	var flat := Vector3(along.x, 0.0, along.z).normalized().rotated(Vector3.UP, deg_to_rad(deg))
	var start := line[0] + (line[1] - line[0]).normalized() * minf(0.5, line[0].distance_to(line[1]) / 2.0)
	_rider.driver = null
	_rider.place(start + Vector3.UP * 20.0, flat)
	_rider.velocity = Vector3.ZERO
	_cam.global_position = start + Vector3.UP * 20.0
	for i in 30:  # Terrain3D builds its collision round the camera over a few frames
		_rider.global_position = start + Vector3.UP * 20.0
		_rider.velocity = Vector3.ZERO
		await physics_frame
	_rider.driver = Balancer.new()
	var vel := flat * DROP_V * sqrt(1.0 - along.y * along.y) + Vector3.UP * along.y * DROP_V
	# At an angle it must come down on the line to touch it, so it starts back along its flight.
	var fall := sqrt(2.0 * OVER_M / Rider.G) if deg != 0.0 else 0.0
	_rider.place(start + Vector3.UP * OVER_M - vel * fall, flat)
	_rider.velocity = vel
	for i in int(s * Engine.physics_ticks_per_second):
		await physics_frame
		_cam.global_position = _rider.global_position + Vector3.UP * 5.0
		if only_lock and _rider.grinding:
			return {"locked": true}
		if not _rider.grinds.is_empty():
			return _rider.grinds[0]
	return {"locked": false}


## Dropped at no speed from 1 m over the Sound's level above p: whether the rider sinks within 2 s.
func _sinks_over(p: Vector3) -> bool:
	_rider.driver = null
	_cam.global_position = Vector3(p.x, _level + 6.0, p.z)
	_rider.place(Vector3(p.x, _level + 1.0, p.z), Vector3.FORWARD)
	for i in 2 * Engine.physics_ticks_per_second:
		await physics_frame
		if _rider.sunk:
			return true
	return false


func _candidate(l: PackedVector3Array) -> bool:
	var drop := l[0].y - l[l.size() - 1].y
	if drop < MU_PAID * _length(l):
		return false
	for i in l.size() - 2:
		var a := Vector3(l[i + 1].x - l[i].x, 0.0, l[i + 1].z - l[i].z)
		var b := Vector3(l[i + 2].x - l[i + 1].x, 0.0, l[i + 2].z - l[i + 1].z)
		if a.length() > 1e-3 and b.length() > 1e-3 and rad_to_deg(a.angle_to(b)) > Rider.GRIND_ALIGN_DEG:
			return false
	return true


func _longest(n: Node) -> PackedVector3Array:
	var best := PackedVector3Array()
	for l: PackedVector3Array in n.get_meta("placed", []):
		if _length(l) > _length(best):
			best = l
	return best


func _length(l: PackedVector3Array) -> float:
	var m := 0.0
	for i in l.size() - 1:
		m += l[i].distance_to(l[i + 1])
	return m
