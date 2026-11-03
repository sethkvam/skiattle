extends Node3D
## The street spots of pipeline/56_street_spots.py, placed on the engine's ground.
##
## Built once by tools/build_scene.gd (build()) and saved as res://assets/spots/spots.scn:
##   - rails (stairway handrails and OSM handrails) and flat bars (level OSM handrails): a 5 cm bar
##     RAIL_H over the ground on posts, a StaticBody3D in the "rail" group;
##   - ledges and walls: a concrete box along the wall, in the "ledge" group. A free-standing
##     wall stands its measured height over the ground; a retaining wall's line is on its upper
##     side, so its box is flush with the upper ground and drops to the lower;
##   - banks: a slab from the bank's top to its foot, in the "bank" group;
##   - walls OSM puts on a bridge or deck are left out: the lidar's height for them is the deck's;
##   - stair sets without a rail and skateparks: markers only (the terrain is the stairs), in the
##     "stairs" and "skatepark" groups;
##   - gaps, wallrides, banks to walls and roof drops: markers only, in groups of their own. The terrain,
##     the wall spot or the building is the thing itself, so they add no collider and can't move a ride;
##   - a plaza ledge the finder found as a row of separate blocks (broken): a marker too, in the "ledge"
##     group. Its line runs across the gaps between the blocks, so a box along it would be no ledge there.
## Every spot carries its id, kind, name, OSM ids and exported line as metadata ("line": the
## pipeline's line in the Godot frame), the line it was placed on ("placed": the top of the rail
## or ledge, one array per piece), and its drop and pitch measured on the engine ground. The 3×
## relief steepens stairs and banks; a spot steeper on the engine ground than anyone rides is
## placed but flagged: meta "rideable" false and "why".
## Colliders are on layer 1 (the rider's) and SPOT_LAYER, so a query can find spots alone.

const KEY_ROUND_M := 2.0  # m a key's place is rounded to: 3 m and 5 m each give two ledges the same key on S8's spots
const SPOT_LAYER := 8
const RAIL_H := 0.9          # m, handrail top over the stair nosings: 34–38 in (IBC 1014.2)
const RAIL_W := 0.05         # m, a 1¼–2 in round grip (IBC 1014.3.1), as a square bar
const POST_EVERY := 2.0      # m between rail posts
const POST_W := 0.04
const LEDGE_W := 0.4         # m, ledges up to LEDGE_M[1] (1.2 m, 56_street_spots.py)
const WALL_W := 0.3
const RETAIN_LIP := 0.05     # m, a retaining wall's coping over the upper ground
const BANK_T := 0.3          # m, slab thickness
const BURY := 0.3            # m, colliders reach this far under the lowest ground beside them
## Steepest pitch a rail, stair set or ledge is still slid at: no stair is steeper. The steepest
## the US codes allow is 7¾ in risers on 10 in treads (IRC R311.7.5), 37.8°.
const MAX_SLIDE_DEG := 40.0
## Steepest bank still ridden as a bank: a skatepark bank tops out near 45°; steeper is a wallride.
const MAX_BANK_DEG := 45.0
const PITCH_M := 4.0         # m, pitch is the steepest over chords this long (two 2 m grid cells)
const SIMPLIFY_M := 0.05     # m, the most a placed line strays from its dense profile
## A spot within CLEAR_M of a hand-picked run's line (in plan), and between BAND_DOWN under the
## line and BAND_UP over it, is cut back from the run: the autopilot keeps within 2.7 m of the line.
const CLEAR_M := 3.0
const BAND_DOWN := 0.5
const BAND_UP := 2.2
const MIN_PIECE_M := 1.0
const DRAW_M := 600.0

const COLOURS := {"rail": Color8(70, 76, 84), "flatbar": Color8(70, 76, 84), "ledge": Color8(167, 163, 154),
		"wall": Color8(150, 146, 138), "bank": Color8(180, 176, 168)}
const GROUPS := {"rail": "rail", "flatbar": "rail", "ledge": "ledge", "wall": "ledge", "bank": "bank",
		"stairs": "stairs", "skatepark": "skatepark", "gap": "gap", "wallride": "wallride",
		"bank_to_wall": "bank_to_wall", "roof_drop": "roof_drop"}


## street_spots.json in this checkout's data/out, beside game/.
## The smallest of a spot's OSM ids, 0 if it has none. A way's id outlasts a rebuild, where spot_id, a place in
## a list sorted by height, doesn't.
static func osm_id(n: Node) -> int:
	var ids: Array = n.get_meta("osm_ids", [])
	var low := 0
	for id in ids:
		low = int(id) if low == 0 else mini(low, int(id))
	return low


## What anything kept across rebuilds calls a spot: its kind and its OSM id. A spot with no OSM id, and a
## plaza's ledge, which shares its plaza's, adds its nearer end rounded to KEY_ROUND_M (the line's other end if
## the finder reverses it): the place is all that tells them apart. test_spot_book.gd checks the keys are unique.
static func key_of(n: Node) -> String:
	var id := osm_id(n)
	var key := "%s:%d" % [n.get_meta("kind"), id]
	if id != 0 and n.get_meta("from", "") != "plaza":
		return key
	var line: PackedVector3Array = n.get_meta("line")
	var a := _key_end(line[0])
	var b := _key_end(line[line.size() - 1])
	var end: Vector2i = a if a.x < b.x or (a.x == b.x and a.y <= b.y) else b
	return "%s@%d,%d" % [key, end.x, end.y]


static func _key_end(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x / KEY_ROUND_M) * int(KEY_ROUND_M), roundi(p.z / KEY_ROUND_M) * int(KEY_ROUND_M))


static func data_path() -> String:
	return ProjectSettings.globalize_path("res://").path_join("../data/out/street_spots.json").simplify_path()


## street_spots.json, without the spots that have no height (Python writes NaN, which isn't JSON, for the
## skatepark outside the lidar): they are left out, as the README says.
static func load_data() -> Dictionary:
	var re := RegEx.create_from_string("(?<=[\\[,:\\s])NaN(?=[\\],}\\s])")
	var sj: Dictionary = JSON.parse_string(re.sub(FileAccess.get_file_as_string(data_path()), "null", true))
	sj.spots = sj.spots.filter(func(s: Dictionary) -> bool:
		return s.line.all(func(p: Array) -> bool: return not p.has(null)))
	return sj


## Places spots (the "spots" array of street_spots.json) on the terrain's heights. courses: the
## manifest's courses; spots are cut back from the hand-picked ones. Returns {node, report}: node
## is a Spots node (this script) owning everything under it, ready to pack.
static func build(spots: Array, data: Terrain3DData, courses: Array) -> Dictionary:
	var root := Node3D.new()
	root.name = "Spots"
	root.set_script(load("res://scripts/spots.gd"))
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.8
	var runs := _RunGrid.new(courses)
	var rep := {"placed": {}, "unrideable": {}, "unrideable_by_exaggeration": {}, "cut": [],
			"skipped": [], "ground_minus_line_m": []}
	for s: Dictionary in spots:
		var kind: String = s.kind
		if kind in ["ledge", "wall"] and s.get("on_structure", false):
			rep.skipped.append({"id": s.id, "kind": kind, "why": "on a bridge or deck: its height is the deck's"})
			continue
		var line := PackedVector3Array()
		for p in s.line:
			line.append(Vector3(p[0], p[1], p[2]))
		var g := PackedFloat32Array()
		for p in line:
			var h := data.get_height(Vector3(p.x, 0, p.z))
			# On a deck or terrace OSM puts on a structure the pipeline read the lidar surface.
			g.append(p.y if is_nan(h) or s.get("on_structure", false) else h)
			rep.ground_minus_line_m.append(g[g.size() - 1] - p.y)
		var node: Node3D
		var m := {}
		match "marker" if s.get("broken", false) else kind:
			"rail", "flatbar", "ledge", "wall":
				var res := _linear(s, line, g, data, runs, mat)
				if res.is_empty():
					rep.skipped.append({"id": s.id, "kind": kind, "why": "cut away by a run"})
					continue
				node = res.node
				m = res.metrics
				if res.cut_m > 0.0:
					rep.cut.append({"id": s.id, "kind": kind, "name": s.get("name"), "run": res.run,
							"cut_m": snappedf(res.cut_m, 0.1), "left_m": snappedf(res.left_m, 0.1)})
			"bank":
				var res := _bank(s, line, g, mat)
				node = res.node
				m = res.metrics
			_:  # stairs, skatepark, a row of blocks, and the kinds that mark what's already there
				node = Node3D.new()
				node.position = Vector3(line[0].x, g[0], line[0].z)
				if kind == "stairs":
					m = _profile_metrics(line, g)
					m.true_deg = _true_deg(s)
					m.engine_deg = m.steepest_deg
					m.rideable = m.steepest_deg <= MAX_SLIDE_DEG
		node.name = "%s_%d" % [kind, s.id]
		node.add_to_group(GROUPS[kind], true)
		node.set_meta("spot_id", s.id)
		node.set_meta("kind", kind)
		node.set_meta("spot_name", s.get("name") if s.get("name") != null else "")
		node.set_meta("osm_ids", s.get("osm_ids", []))
		node.set_meta("from", s.get("from", ""))
		node.set_meta("line", line)
		for k in m:
			node.set_meta(k, m[k])
		root.add_child(node)
		rep.placed[kind] = rep.placed.get(kind, 0) + 1
		if m.has("rideable") and not m.rideable:
			node.set_meta("why", "steeper than %d° on the engine ground (%.0f°)" % [
					MAX_BANK_DEG if kind == "bank" else MAX_SLIDE_DEG, m.engine_deg])
			rep.unrideable[kind] = rep.unrideable.get(kind, 0) + 1
			if m.true_deg <= (MAX_BANK_DEG if kind == "bank" else MAX_SLIDE_DEG):
				rep.unrideable_by_exaggeration[kind] = rep.unrideable_by_exaggeration.get(kind, 0) + 1
		elif m.has("rideable"):
			node.set_meta("why", "")
	_own(root, root)
	var d := PackedFloat32Array(rep.ground_minus_line_m)
	d.sort()
	rep.ground_minus_line_m = {"p10": d[int(d.size() * 0.1)], "median": d[d.size() / 2],
			"p90": d[int(d.size() * 0.9)], "points": d.size()}
	return {"node": root, "report": rep}


## Drop and pitch of a profile: line in plan, heights g.
static func _profile_metrics(line: PackedVector3Array, g: PackedFloat32Array) -> Dictionary:
	var plan := 0.0
	var steep := 0.0
	var j := 0
	var along := PackedFloat32Array([0.0])
	for i in range(1, line.size()):
		plan += Vector2(line[i].x - line[i - 1].x, line[i].z - line[i - 1].z).length()
		along.append(plan)
	for i in line.size():
		j = maxi(j, i)
		while j < line.size() and along[j] - along[i] < PITCH_M:
			j += 1
		if j >= line.size():
			break
		steep = maxf(steep, rad_to_deg(atan2(absf(g[i] - g[j]), along[j] - along[i])))
	if plan < PITCH_M:  # shorter than a chord: its overall pitch
		steep = rad_to_deg(atan2(absf(g[0] - g[g.size() - 1]), maxf(plan, 0.01)))
	return {"engine_drop_m": snappedf(g[0] - g[g.size() - 1], 0.01), "steepest_deg": snappedf(steep, 0.1),
			"mean_deg": snappedf(rad_to_deg(atan2(absf(g[0] - g[g.size() - 1]), maxf(plan, 0.01))), 0.1)}


## The steepest pitch along a spot's true (lidar) profile, as _profile_metrics measures the engine's.
static func _true_deg(s: Dictionary) -> float:
	var line := PackedVector3Array()
	var h := PackedFloat32Array()
	for p in s.utm:
		line.append(Vector3(p[0], 0, -p[1]))
		h.append(p[2])
	return _profile_metrics(line, h).steepest_deg


static func _linear(s: Dictionary, line: PackedVector3Array, g: PackedFloat32Array, data: Terrain3DData,
		runs: _RunGrid, mat: Material) -> Dictionary:
	var kind: String = s.kind
	var bar: bool = kind in ["rail", "flatbar"]
	var retaining: bool = s.get("barrier", "") == "retaining_wall"
	var n := line.size()
	var top := PackedFloat32Array()
	var bottom := PackedFloat32Array()
	var w := RAIL_W if bar else (LEDGE_W if kind == "ledge" else WALL_W)
	for i in n:
		var side := _side(line, i)
		var lo := g[i]
		for o in [-1.0, 1.0]:
			var q: Vector3 = line[i] + side * o * (1.0 if retaining else w)
			var h := data.get_height(Vector3(q.x, 0, q.z))
			if not is_nan(h):
				lo = minf(lo, h)
		top.append(g[i] + (RAIL_H if bar else (RETAIN_LIP if retaining else float(s.height_m))))
		bottom.append(lo - BURY)
	var m := _profile_metrics(line, g)
	m.true_deg = _true_deg(s)
	m.engine_deg = m.steepest_deg
	m.rideable = m.steepest_deg <= MAX_SLIDE_DEG
	m.width_m = w
	m.height_over_ground_m = RAIL_H if bar else (RETAIN_LIP if retaining else float(s.height_m))
	# Pieces clear of the runs.
	var keep := []
	var run_hit := ""
	for i in n:
		var r := runs.blocking(line[i], bottom[i], top[i])
		keep.append(r == "")
		if r != "":
			run_hit = r
	var pieces := []
	var cur := []
	for i in n:
		if keep[i]:
			cur.append(i)
		if (not keep[i] or i == n - 1) and cur.size() > 0:
			pieces.append(cur)
			cur = []
	var total := _length(line, range(n))
	var left := 0.0
	var faces := PackedVector3Array()
	var placed := []
	for idx in pieces:
		var plen := _length(line, idx)
		if plen < MIN_PIECE_M:
			continue
		left += plen
		var kept := _simplify(line, top, idx)
		var pts := PackedVector3Array()
		var bots := PackedFloat32Array()
		for a in kept.size():
			var i: int = kept[a]
			pts.append(Vector3(line[i].x, top[i], line[i].z))
			# The lowest ground under this stretch, so the box is buried all along it.
			var lo := bottom[i]
			var i0: int = kept[maxi(a - 1, 0)]
			var i1: int = kept[mini(a + 1, kept.size() - 1)]
			for k in range(i0, i1 + 1):
				lo = minf(lo, bottom[k])
			bots.append(lo if not bar else top[i] - RAIL_W)
		_tube(faces, pts, bots, w)
		if bar:
			var since := POST_EVERY
			var prev := line[idx[0]]
			for k in idx.size():
				var i: int = idx[k]
				since += Vector2(line[i].x - prev.x, line[i].z - prev.z).length()
				prev = line[i]
				if since >= POST_EVERY or k == idx.size() - 1:
					since = 0.0
					_post(faces, Vector3(line[i].x, top[i] - RAIL_W, line[i].z), bottom[i])
		var top_line := PackedVector3Array()
		for p in pts:
			top_line.append(p)
		placed.append(top_line)
	if faces.is_empty():
		return {}
	m.placed = placed
	m.cut_m = snappedf(total - left, 0.1)
	return {"node": _body(faces, COLOURS[kind], mat), "metrics": m, "cut_m": total - left if run_hit != "" else 0.0,
			"left_m": left, "run": run_hit}


static func _bank(s: Dictionary, line: PackedVector3Array, g: PackedFloat32Array, mat: Material) -> Dictionary:
	var t := Vector3(line[0].x, g[0], line[0].z)
	var b := Vector3(line[1].x, g[1], line[1].z)
	var plan := Vector2(t.x - b.x, t.z - b.z)
	var length := maxf(plan.length(), 0.5)
	var width := clampf(float(s.area_m2) / length, 2.0, 10.0)
	var side := Vector3(plan.y, 0, -plan.x).normalized() * width / 2.0  # _perp of top -> foot
	var faces := PackedVector3Array()
	_tube(faces, PackedVector3Array([t, b]), PackedFloat32Array([t.y - BANK_T, b.y - BANK_T]), 0.0, side)
	var deg := rad_to_deg(atan2(t.y - b.y, length))
	var m := {"engine_drop_m": snappedf(t.y - b.y, 0.01), "engine_deg": snappedf(deg, 0.1),
			"true_deg": s.deg, "width_m": snappedf(width, 0.1), "rideable": deg <= MAX_BANK_DEG,
			"placed": [PackedVector3Array([t, b])]}
	return {"node": _body(faces, COLOURS.bank, mat), "metrics": m}


static func _body(faces: PackedVector3Array, colour: Color, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1 | SPOT_LAYER
	body.collision_mask = 0
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	cs.shape = shape
	body.add_child(cs)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(colour)
	for i in range(0, faces.size(), 3):
		var nrm := (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).normalized()
		st.set_normal(nrm)
		for k in 3:
			st.add_vertex(faces[i + k])
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	st.index()
	mi.mesh = st.commit()
	mi.mesh.surface_set_material(0, mat)
	mi.visibility_range_end = DRAW_M
	mi.visibility_range_end_margin = 50.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	body.add_child(mi)
	return body


## Boxes along pts (their top centreline), down to bots, w wide: one per segment, square to it, each
## running half a width past the joints so neighbours overlap at a bend. (A mitred sweep twists on a
## steep pitch: a corner moved along the line moves up or down with it.) A fixed side vector
## (a bank's slab, a post) replaces the perpendicular when given.
static func _tube(faces: PackedVector3Array, pts: PackedVector3Array, bots: PackedFloat32Array, w: float,
		fixed_side := Vector3.ZERO) -> void:
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var ba := bots[i]
		var bb := bots[i + 1]
		var plan := Vector2(b.x - a.x, b.z - a.z).length()
		if plan > 1e-3 and fixed_side == Vector3.ZERO:
			var ext := (b - a) / plan * w / 2.0
			if i > 0:
				a -= ext
				ba -= ext.y
			if i < pts.size() - 2:
				b += ext
				bb += ext.y
		var side := fixed_side if fixed_side != Vector3.ZERO else _perp(a, b) * w / 2.0
		if side == Vector3.ZERO:
			continue
		var tl := [a + side, b + side]
		var tr := [a - side, b - side]
		var bl := [Vector3(a.x, ba, a.z) + side, Vector3(b.x, bb, b.z) + side]
		var br := [Vector3(a.x, ba, a.z) - side, Vector3(b.x, bb, b.z) - side]
		_quad(faces, tl[0], tl[1], tr[1], tr[0])
		_quad(faces, bl[0], br[0], br[1], bl[1])
		_quad(faces, tl[0], bl[0], bl[1], tl[1])
		_quad(faces, tr[0], tr[1], br[1], br[0])
		_quad(faces, tl[0], tr[0], br[0], bl[0])
		_quad(faces, tl[1], bl[1], br[1], tr[1])


static func _post(faces: PackedVector3Array, at: Vector3, foot: float) -> void:
	var h := POST_W / 2.0
	var x := Vector3(-h, 0, 0)  # _perp of +z, as _tube expects
	var z := Vector3(0, 0, h)
	_tube(faces, PackedVector3Array([at - z, at + z]), PackedFloat32Array([foot, foot]), 0.0, x)


## a, b, c, d anticlockwise seen from outside; Godot's front faces are clockwise.
static func _quad(faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	faces.append_array([a, c, b, a, d, c])


## Horizontal unit vector across line at i.
static func _side(line: PackedVector3Array, i: int) -> Vector3:
	var n := line.size()
	var a := Vector3.ZERO
	if i > 0:
		a += _perp(line[i - 1], line[i])
	if i < n - 1:
		a += _perp(line[i], line[i + 1])
	return a.normalized() if a.length() > 1e-6 else Vector3.RIGHT


static func _perp(a: Vector3, b: Vector3) -> Vector3:
	var d := Vector3(b.x - a.x, 0, b.z - a.z)
	return Vector3(-d.z, 0, d.x).normalized() if d.length() > 1e-6 else Vector3.ZERO


static func _length(line: PackedVector3Array, idx) -> float:
	var total := 0.0
	var prev := -1
	for i in idx:
		if prev >= 0:
			total += Vector2(line[i].x - line[prev].x, line[i].z - line[prev].z).length()
		prev = i
	return total


## Ramer–Douglas–Peucker on (plan, top) over the indices idx: the ones to keep.
static func _simplify(line: PackedVector3Array, top: PackedFloat32Array, idx: Array) -> Array:
	var pts := PackedVector3Array()
	for i in idx:
		pts.append(Vector3(line[i].x, top[i], line[i].z))
	var keep := {0: true, pts.size() - 1: true}
	var stack := [[0, pts.size() - 1]]
	while stack.size() > 0:
		var se: Array = stack.pop_back()
		var worst := -1.0
		var at := -1
		for k in range(se[0] + 1, se[1]):
			var d := Geometry3D.get_closest_point_to_segment(pts[k], pts[se[0]], pts[se[1]]).distance_to(pts[k])
			if d > worst:
				worst = d
				at = k
		if worst > SIMPLIFY_M:
			keep[at] = true
			stack.append([se[0], at])
			stack.append([at, se[1]])
	var out := []
	var ks := keep.keys()
	ks.sort()
	for k in ks:
		out.append(idx[k])
	return out


static func _own(node: Node, owner_node: Node) -> void:
	for c in node.get_children():
		c.owner = owner_node
		_own(c, owner_node)


## The hand-picked runs' lines in 8 m cells, for "is this point on a run?".
class _RunGrid:
	const CELL := 8.0
	var cells := {}

	func _init(courses: Array) -> void:
		for c in courses:
			if c.get("kind", "") != "hand-picked":
				continue
			var pts: Array = c.points
			for i in pts.size() - 1:
				var a := Vector3(pts[i][0], pts[i][1], pts[i][2])
				var b := Vector3(pts[i + 1][0], pts[i + 1][1], pts[i + 1][2])
				var lo := Vector2(minf(a.x, b.x), minf(a.z, b.z)) - Vector2.ONE * CLEAR_M
				var hi := Vector2(maxf(a.x, b.x), maxf(a.z, b.z)) + Vector2.ONE * CLEAR_M
				for cx in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
					for cz in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
						var key := Vector2i(cx, cz)
						if not cells.has(key):
							cells[key] = []
						cells[key].append([a, b, c.name])

	## The run p blocks (a collider from bottom to top at p's plan position), or "".
	func blocking(p: Vector3, bottom: float, top: float) -> String:
		var key := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
		for seg in cells.get(key, []):
			var a: Vector3 = seg[0]
			var b: Vector3 = seg[1]
			var q := Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), Vector2(a.x, a.z), Vector2(b.x, b.z))
			if q.distance_to(Vector2(p.x, p.z)) > CLEAR_M:
				continue
			var ab := Vector2(b.x - a.x, b.z - a.z)
			var t := 0.0 if ab.length_squared() < 1e-9 else clampf((q - Vector2(a.x, a.z)).dot(ab) / ab.length_squared(), 0, 1)
			var y := lerpf(a.y, b.y, t)
			if top > y - BAND_DOWN and bottom < y + BAND_UP:
				return seg[2]
		return ""
