extends Node3D
## Builds and stores Seattle's street spots from `pipeline/56_street_spots.py` on the engine terrain.
##
## Constructed during scene building by `tools/build_scene.gd` (`build()`) and packed into
## `res://assets/spots/spots.scn`. Spot geometry and grouping by kind:
##   - Rails (stairway and OSM handrails): 5 cm bar `RAIL_H` above ground on posts as a `StaticBody3D`
##     in group `"rail"`.
##   - Ledges and walls: concrete box along the wall in group `"ledge"`. Free-standing walls rise
##     their measured height above ground, while retaining walls sit flush with upper ground and drop
##     to the lower side.
##   - Banks: angled slab from top to foot in group `"bank"`.
##   - Bridge or deck walls: omitted because lidar elevation reflects the bridge deck.
##   - Rail-less stair sets, skateparks, gaps, wallrides, bank-to-walls, roof drops, and broken
##     plaza-block ledges: marker-only `Node3D`s in their respective groups with no added collider.
##
## Every spot node carries metadata for `spot_id`, `kind`, `spot_name`, `osm_ids`, `from`, exported
## `line`, placed top line `placed`, and engine-ground drop and pitch metrics. Spots steeper than the
## rideable limit on the 3x relief terrain are still placed but flagged with `rideable = false` and
## a `why` explanation. Spot colliders occupy physics layer 1 and `SPOT_LAYER`.

## Grid rounding increment (m) for coordinate-based fallback spot keys. Finer than 3 m avoids key collisions.
const KEY_ROUND_M := 2.0
## Physics collision layer bit dedicated to street spot colliders alongside layer 1.
const SPOT_LAYER := 8
## Handrail top height (m) above stair nosings, matching the 34 to 38 in IBC 1014.2 range.
const RAIL_H := 0.9
## Square bar width (m) representing a 1.25 to 2 in round handrail grip (IBC 1014.3.1).
const RAIL_W := 0.05
## Spacing (m) between vertical handrail support posts.
const POST_EVERY := 2.0
## Square post cross-section width (m) for handrail supports.
const POST_W := 0.04
## Box thickness (m) for street ledges up to 1.2 m tall.
const LEDGE_W := 0.4
## Box thickness (m) for free-standing and retaining walls.
const WALL_W := 0.3
## Coping height (m) a retaining wall protrudes above its upper ground line.
const RETAIN_LIP := 0.05
## Slab thickness (m) for built bank meshes.
const BANK_T := 0.3
## Depth (m) colliders extend below the lowest adjacent ground height to avoid floating edges.
const BURY := 0.3
## Steepest rideable pitch (deg) for rails, stairs, and ledges, above the 37.8 deg US stair code maximum (IRC R311.7.5).
const MAX_SLIDE_DEG := 40.0
## Steepest pitch (deg) still classified as a rideable bank before becoming a wallride.
const MAX_BANK_DEG := 45.0
## Chord length (m) over which steepest pitch is evaluated (two 2 m terrain grid cells).
const PITCH_M := 4.0
## Maximum deviation (m) allowed when simplifying placed spot polylines via Ramer-Douglas-Peucker.
const SIMPLIFY_M := 0.05
## Horizontal clearance radius (m) kept free around hand-picked run lines (autopilot stays within 2.7 m).
const CLEAR_M := 3.0
## Vertical clearance (m) below a hand-picked run line inside which spot geometry is trimmed back.
const BAND_DOWN := 0.5
## Vertical clearance (m) above a hand-picked run line inside which spot geometry is trimmed back.
const BAND_UP := 2.2
## Minimum remaining segment length (m) kept after trimming a spot around a run line.
const MIN_PIECE_M := 1.0
## Visibility draw distance (m) for street spot meshes before fading out.
const DRAW_M := 600.0

## Vertex colors by built geometry spot kind.
const COLOURS := {"rail": Color8(70, 76, 84), "ledge": Color8(167, 163, 154),
		"wall": Color8(150, 146, 138), "bank": Color8(180, 176, 168)}
## Scene group name assigned to each spot kind.
const GROUPS := {"rail": "rail", "ledge": "ledge", "wall": "ledge", "bank": "bank",
		"stairs": "stairs", "skatepark": "skatepark", "gap": "gap", "wallride": "wallride",
		"bank_to_wall": "bank_to_wall", "roof_drop": "roof_drop"}


## Returns the smallest OSM way ID stored in spot node `n`'s `"osm_ids"` metadata, or 0 if none exist.
## OSM IDs remain stable across rebuilds, whereas `spot_id` depends on height-sorted export order.
static func osm_id(n: Node) -> int:
	var ids: Array = n.get_meta("osm_ids", [])
	var low := 0
	for id in ids:
		low = int(id) if low == 0 else mini(low, int(id))
	return low


## Returns a rebuild-stable persistent identifier for spot node `n` in the form `"kind:osm_id"`.
## Spots without an OSM ID and plaza ledges (which share their plaza's OSM ID) append their canonical
## line endpoint rounded to `KEY_ROUND_M` to stay unique regardless of polyline direction.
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


## Returns the filesystem path to `data/out/street_spots.json` adjacent to `game/`.
static func data_path() -> String:
	return ProjectSettings.globalize_path("res://").path_join("../data/out/street_spots.json").simplify_path()


## Parses `street_spots.json`, replacing non-standard JSON `NaN` tokens with `null` and filtering out
## spots that lack valid lidar elevation on any line point.
static func load_data() -> Dictionary:
	var re := RegEx.create_from_string("(?<=[\\[,:\\s])NaN(?=[\\],}\\s])")
	var sj: Dictionary = JSON.parse_string(re.sub(FileAccess.get_file_as_string(data_path()), "null", true))
	sj.spots = sj.spots.filter(func(s: Dictionary) -> bool:
		return s.line.all(func(p: Array) -> bool: return not p.has(null)))
	return sj


## Builds a packable `Spots` root node from exported `spots`, terrain height `data`, and manifest `courses`.
## Geometry overlapping hand-picked runs is trimmed back. Returns `{"node": Node3D, "report": Dictionary}`.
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
		var on_structure: bool = s.get("on_structure", false)
		if kind in ["ledge", "wall"] and on_structure:
			rep.skipped.append({"id": s.id, "kind": kind, "why": "on a bridge or deck: its height is the deck's"})
			continue
		var line := PackedVector3Array()
		for p in s.line:
			line.append(Vector3(p[0], p[1], p[2]))
		var g := PackedFloat32Array()
		for p in line:
			var h := data.get_height(Vector3(p.x, 0, p.z))
			# Keep lidar elevation when OSM placed a feature on a deck or structure.
			var gy: float = p.y if is_nan(h) or on_structure else h
			g.append(gy)
			rep.ground_minus_line_m.append(gy - p.y)
		var node: Node3D
		var m := {}
		match "marker" if s.get("broken", false) else kind:
			"rail", "ledge", "wall":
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
			_:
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
		if m.has("rideable"):
			if m.rideable:
				node.set_meta("why", "")
			else:
				var limit := MAX_BANK_DEG if kind == "bank" else MAX_SLIDE_DEG
				node.set_meta("why", "steeper than %d° on the engine ground (%.0f°)" % [limit, m.engine_deg])
				rep.unrideable[kind] = rep.unrideable.get(kind, 0) + 1
				if m.true_deg <= limit:
					rep.unrideable_by_exaggeration[kind] = rep.unrideable_by_exaggeration.get(kind, 0) + 1
	_own(root, root)
	var d := PackedFloat32Array(rep.ground_minus_line_m)
	d.sort()
	rep.ground_minus_line_m = {"p10": d[int(d.size() * 0.1)], "median": d[d.size() / 2],
			"p90": d[int(d.size() * 0.9)], "points": d.size()}
	return {"node": root, "report": rep}


## Computes drop, steepest chord pitch, and mean pitch for plan polyline `line` with heights `g`.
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
	if plan < PITCH_M:
		steep = rad_to_deg(atan2(absf(g[0] - g[g.size() - 1]), maxf(plan, 0.01)))
	return {"engine_drop_m": snappedf(g[0] - g[g.size() - 1], 0.01), "steepest_deg": snappedf(steep, 0.1),
			"mean_deg": snappedf(rad_to_deg(atan2(absf(g[0] - g[g.size() - 1]), maxf(plan, 0.01))), 0.1)}


## Computes the steepest pitch along a spot's unexaggerated lidar UTM profile.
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
	var bar: bool = kind == "rail"
	var retaining: bool = s.get("barrier", "") == "retaining_wall"
	var n := line.size()
	var top := PackedFloat32Array()
	var bottom := PackedFloat32Array()
	var w := RAIL_W if bar else (LEDGE_W if kind == "ledge" else WALL_W)
	var over_ground: float = RAIL_H if bar else (RETAIN_LIP if retaining else float(s.height_m))
	for i in n:
		var side := _side(line, i)
		var lo := g[i]
		for o in [-1.0, 1.0]:
			var q: Vector3 = line[i] + side * o * (1.0 if retaining else w)
			var h := data.get_height(Vector3(q.x, 0, q.z))
			if not is_nan(h):
				lo = minf(lo, h)
		top.append(g[i] + over_ground)
		bottom.append(lo - BURY)
	var m := _profile_metrics(line, g)
	m.true_deg = _true_deg(s)
	m.engine_deg = m.steepest_deg
	m.rideable = m.steepest_deg <= MAX_SLIDE_DEG
	m.width_m = w
	m.height_over_ground_m = over_ground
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
			# Use the lowest ground height across neighboring simplified vertices so boxes stay buried.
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
		placed.append(pts)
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
	var side := Vector3(plan.y, 0, -plan.x).normalized() * width / 2.0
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


## Appends extruded box triangles along top centerline `pts` down to heights `bots` with width `w`.
## Each segment extends half a width past interior joints to overlap cleanly at bends without miter twist.
## Pass `fixed_side` for slabs or posts that use a constant half-width vector instead of segment perpendiculars.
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
	var x := Vector3(-h, 0, 0)
	var z := Vector3(0, 0, h)
	_tube(faces, PackedVector3Array([at - z, at + z]), PackedFloat32Array([foot, foot]), 0.0, x)


## Appends two clockwise front-facing triangles from outward counter-clockwise quad corners `a, b, c, d`.
static func _quad(faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	faces.append_array([a, c, b, a, d, c])


## Returns a horizontal unit vector perpendicular to `line` at vertex `i`.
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


## Simplifies vertices `idx` along `(line.x, top, line.z)` using iterative Ramer-Douglas-Peucker within `SIMPLIFY_M`.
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


## Spatial hash of hand-picked run centerlines in 8 m cells for trimming overlapping street spots.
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

	## Returns the name of a hand-picked run blocked by a vertical span `[bottom, top]` at `p`, or `""`.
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
