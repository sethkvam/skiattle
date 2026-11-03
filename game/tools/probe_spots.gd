# Checks the street spots in res://seattle.tscn (scripts/spots.gd) with physics rays, headless:
#   godot --headless --path game --script res://tools/probe_spots.gd
# - The Blaine Street Stairs rail: at every point of its exported line a level ray across the line,
#   at the bar's height, hits the rail's collider, in the "rail" group, centred within BLAINE_M of
#   the line in plan.
# - Every placed spot: every SAMPLE_M along each placed piece, the same ray (a vertical one on a
#   bank) hits that spot's own collider, centred within PLACED_M of the exported line.
# Writes res://spots_probe_out.json; exits 1 if a check fails.
extends SceneTree

const Spots = preload("res://scripts/spots.gd")

const BLAINE_M := 0.2
const PLACED_M := 0.3
const SAMPLE_M := 2.0
const REACH_M := 0.35
const INSET_M := 0.05  # samples this far inside a piece's ends, clear of the end caps


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var sj: Dictionary = Spots.load_data()
	var scene: Node3D = load("res://seattle.tscn").instantiate()
	var ride := scene.get_node_or_null("Ride")
	if ride:
		scene.remove_child(ride)
		ride.free()
	get_root().add_child(scene)
	for i in 3:
		await physics_frame
	var space := scene.get_world_3d().direct_space_state
	var spots: Node3D = scene.get_node("Spots")
	print("scene loaded in %.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0))

	# Blaine Street Stairs: the spot the pipeline's known-spot check matched.
	var blaine_id := -1
	for k: Dictionary in sj.known_spots:
		if k.spot == "Blaine Street Stairs":
			blaine_id = int(k.biggest.id)
	var blaine: StaticBody3D = spots.get_node_or_null("rail_%d" % blaine_id)
	var b := {"id": blaine_id, "found": blaine != null}
	if blaine:
		var line: PackedVector3Array = blaine.get_meta("line")
		var top: Array = blaine.get_meta("placed")
		var hits := 0
		var worst := 0.0
		for i in line.size():
			var p := line[i]
			if i == 0 or i == line.size() - 1:
				p = p.move_toward(line[1 if i == 0 else i - 1], INSET_M)
			var y := _height_on(top, p) - Spots.RAIL_W / 2.0
			var along := line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]
			var h := _across(space, line, p, along, y, blaine, Spots.RAIL_W)
			if h.hit:
				hits += 1
				worst = maxf(worst, h.off)
		b.merge({"points": line.size(), "hit": hits, "worst_off_m": snappedf(worst, 0.001),
				"in_rail_group": blaine.is_in_group("rail"), "rideable": blaine.get_meta("rideable"),
				"why": blaine.get_meta("why"), "engine_deg": blaine.get_meta("engine_deg"),
				"true_deg": blaine.get_meta("true_deg"), "engine_drop_m": blaine.get_meta("engine_drop_m")})
		b.pass = hits == line.size() and worst <= BLAINE_M and b.in_rail_group
	else:
		b.pass = false
	print("Blaine Street Stairs rail: %s" % JSON.stringify(b))

	# Every placed spot.
	var checked := 0
	var bad := []
	var worst_all := 0.0
	for body in spots.get_children():
		if not body is StaticBody3D:
			continue
		var line: PackedVector3Array = body.get_meta("line")
		var kind: String = body.get_meta("kind")
		var ok := true
		var worst := 0.0
		var missed := []
		for piece: PackedVector3Array in body.get_meta("placed"):
			for sample in _samples(piece):
				var q: Vector3 = sample[0]
				var h: Dictionary
				if kind == "bank":
					h = _down(space, q, body)
				else:
					h = _across(space, line, q, sample[1], q.y - (Spots.RAIL_W / 2.0 if kind in ["rail", "flatbar"] else 0.03), body,
							body.get_meta("width_m"))
				if not h.hit or h.off > PLACED_M:
					ok = false
					missed.append([snappedf(q.x, 0.01), snappedf(q.y, 0.01), snappedf(q.z, 0.01)])
				if h.hit:
					worst = maxf(worst, h.off)
		checked += 1
		worst_all = maxf(worst_all, worst)
		if not ok:
			bad.append({"node": String(body.name), "worst_off_m": snappedf(worst, 0.01), "missed": missed})
	var groups := {}
	for g in ["rail", "ledge", "bank", "stairs", "skatepark", "gap", "wallride", "bank_to_wall", "roof_drop"]:
		groups[g] = get_nodes_in_group(g).size()
	var out := {"blaine": b, "spots_checked": checked, "spots_failing": bad, "worst_off_m": snappedf(worst_all, 0.001),
			"groups": groups}
	var f := FileAccess.open("res://spots_probe_out.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out, " "))
	f.close()
	var ok_all: bool = b.pass and bad.is_empty()
	print("%d placed spots checked, %d off their line by more than %.1f m (worst %.3f m); groups %s" % [
			checked, bad.size(), PLACED_M, worst_all, groups])
	print("%s in %.1fs" % ["PASS" if ok_all else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if ok_all else 1)


## [point, direction along the piece] every SAMPLE_M along a polyline, and INSET_M inside its ends.
func _samples(piece: PackedVector3Array) -> Array:
	var n := piece.size()
	var out := [[piece[0].move_toward(piece[1], INSET_M), piece[1] - piece[0]]]
	var since := 0.0
	for i in range(1, n):
		var a := piece[i - 1]
		var seg := Vector2(piece[i].x - a.x, piece[i].z - a.z).length()
		var d := SAMPLE_M - since
		while d < seg - (INSET_M if i == n - 1 else 0.0):
			out.append([a.lerp(piece[i], d / seg), piece[i] - a])
			d += SAMPLE_M
		since = seg - (d - SAMPLE_M)
	out.append([piece[n - 1].move_toward(piece[n - 2], INSET_M), piece[n - 1] - piece[n - 2]])
	return out


## The placed top's height at the plan position nearest p.
func _height_on(pieces: Array, p: Vector3) -> float:
	var best := INF
	var y := p.y
	for piece: PackedVector3Array in pieces:
		for i in piece.size() - 1:
			var a := Vector2(piece[i].x, piece[i].z)
			var c := Vector2(piece[i + 1].x, piece[i + 1].z)
			var q := Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), a, c)
			var d := q.distance_to(Vector2(p.x, p.z))
			if d < best:
				best = d
				var t := 0.0 if a.distance_to(c) < 1e-6 else a.distance_to(q) / a.distance_to(c)
				y = lerpf(piece[i].y, piece[i + 1].y, t)
	return y


## Level rays at height y from either side onto p, square to along, starting REACH_M outside the
## collider's face (half width w): {hit, off}, off the plan distance from the middle of the two hits
## on body to the line. Rays that stop at p never reach the far leg of a wall that doubles back.
func _across(space: PhysicsDirectSpaceState3D, line: PackedVector3Array, p: Vector3, along: Vector3, y: float,
		body: Node, w: float) -> Dictionary:
	var side := Vector3(-along.z, 0, along.x).normalized() * (w / 2.0 + REACH_M)
	var at := Vector3(p.x, y, p.z)
	var h1 := _ray(space, at + side, at, body)
	var h2 := _ray(space, at - side, at, body)
	if h1.is_empty() or h2.is_empty():
		return {"hit": false, "off": INF}
	var mid: Vector3 = (h1.position + h2.position) / 2.0
	return {"hit": true, "off": _plan_dist(line, mid)}


func _down(space: PhysicsDirectSpaceState3D, p: Vector3, body: Node) -> Dictionary:
	var h := _ray(space, p + Vector3.UP * 2.0, p + Vector3.DOWN * 2.0, body)
	return {"hit": not h.is_empty(), "off": absf(h.position.y - p.y) if not h.is_empty() else INF}


## The first hit on body along a ray against spots only, looking past other spots.
func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, body: Node) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, Spots.SPOT_LAYER)
	q.hit_back_faces = false
	var skip: Array[RID] = []
	for n in 6:
		q.exclude = skip
		var h := space.intersect_ray(q)
		if h.is_empty() or h.collider == body:
			return h
		skip.append(h.rid)
	return {}


func _plan_dist(line: PackedVector3Array, p: Vector3) -> float:
	var best := INF
	for i in maxi(line.size() - 1, 1):
		var a := Vector2(line[i].x, line[i].z)
		var c := Vector2(line[mini(i + 1, line.size() - 1)].x, line[mini(i + 1, line.size() - 1)].z)
		best = minf(best, Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), a, c).distance_to(Vector2(p.x, p.z)))
	return best
