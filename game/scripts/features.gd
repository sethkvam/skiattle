extends Node3D
## Built terrain features (jumps, kickers, boxes, berms, rollers, and slalom banks).
##
## Reads feature definitions exported by pipeline/features.py (res://features.json
## or a resort's features.json). During scene building (tools/build_scene.gd),
## build() sweeps each feature's top profile across its width along a coordinate
## frame and closes its sides and ends down to BURY metres below the lowest
## adjacent terrain. Each feature becomes an AnimatableBody3D that nothing moves,
## on both the rider ground layer and FEATURE_LAYER, placed in the "feature" group,
## with its id, type, event, and raw JSON dictionary stored as node metadata.
##
## Supported coordinate frames:
##   - straight: {"origin": [x, y, z], "heading_deg": h}, where u runs along
##     compass bearing h and v runs across to the right.
##   - run: {"run": name, "s0": s}, where u runs along a hand-picked course line
##     starting at arc length s0 and v runs right of its 4 m chord direction.
##
## Surface elevation at (u, v) is profile(u) + v * tan(bank(u)), plus camber(u, v)
## where a berm's ends lie on a street that isn't level across. Course lines
## passing over features are elevated onto them by lift() so points sit
## Course.LINE_OVER_M above the snow. Features with "only_course" metadata stand
## only while that course is active via set_course() (such as banked slalom walls).

const Course = preload("res://scripts/course.gd")

## Physics collision layer bitmask reserved for built features.
const FEATURE_LAYER := 16
## Depth in metres feature skirt walls extend below the lowest surrounding terrain.
const BURY := 0.3
## Maximum spacing in metres between subdivided course points lifted over a feature.
const LIFT_STEP := 0.5
## Maximum draw distance in metres for standard features.
const DRAW_M := 900.0
## Maximum draw distance in metres for landmark big-air structures.
const BIG_DRAW_M := 4000.0
## Vertex colour for snow-covered top surfaces.
const SNOW := Color8(238, 242, 247)
## Vertex colour for snow-covered feature side walls and end caps.
const SNOW_SIDE := Color8(214, 221, 229)
## Vertex colour for steel jib box top surfaces.
const STEEL := Color8(150, 156, 164)
## Vertex colour for steel jib box side walls.
const STEEL_SIDE := Color8(108, 114, 122)
## Vertex colour for big-air scaffolding sides and end caps.
const SCAFFOLD := Color8(74, 84, 96)


## Returns the default resource path to the city's features JSON file.
static func data_path() -> String:
	return "res://features.json"


## Loads and parses a features JSON file at path, returning {} if the file does not exist.
static func load_data(path := "res://features.json") -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	return JSON.parse_string(FileAccess.get_file_as_string(path))


## Builds unlifted Course lines indexed by name for all hand-picked and event courses in courses.
## City event courses live in features.json rather than the manifest, so this indexes manifest runs.
static func runs_of(courses: Array) -> Dictionary:
	var out := {}
	for c in courses:
		if not c.get("kind", "") in ["hand-picked", "event"]:
			continue
		var r = Course.new()
		r.name = c.name
		r.kind = c.kind
		for q in c.points:
			r.points.append(Vector3(q[0], q[1], q[2]))
		r._measure()
		out[c.name] = r
	return out


## Converts local feature coordinates (u, v) into world plan coordinates Vector2(x, z).
static func frame_point(f: Dictionary, runs: Dictionary, u: float, v: float) -> Vector2:
	var fr: Dictionary = f.frame
	if fr.has("run"):
		var r = runs[fr.run]
		var t: float = fr.s0 + u
		var p: Vector3 = r.point_at(t)
		var d: Vector3 = r.direction_at(t)
		return Vector2(p.x - d.z * v, p.z + d.x * v)
	var h := deg_to_rad(float(fr.heading_deg))
	var dir := Vector2(sin(h), -cos(h))
	return Vector2(fr.origin[0], fr.origin[2]) + dir * u + Vector2(-dir.y, dir.x) * v


## Projects world plan point p = Vector2(x, z) into local (u, v) coordinates of a straight frame.
## Run-based frames instead compute u directly as course arc length minus s0.
static func frame_uv(f: Dictionary, p: Vector2) -> Vector2:
	var h := deg_to_rad(float(f.frame.heading_deg))
	var dir := Vector2(sin(h), -cos(h))
	var q := p - Vector2(f.frame.origin[0], f.frame.origin[2])
	return Vector2(q.dot(dir), q.dot(Vector2(-dir.y, dir.x)))


## Evaluates a piecewise-linear profile ([[u, value], ...]) at u, clamped at the ends.
## At a vertical step where two entries share the same u, returns the later piece.
static func profile_at(prof: Array, u: float) -> float:
	var n := prof.size()
	if u <= float(prof[0][0]):
		return float(prof[0][1])
	if u >= float(prof[n - 1][0]):
		return float(prof[n - 1][1])
	var lo := 0
	var hi := n - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if float(prof[mid][0]) <= u:
			lo = mid
		else:
			hi = mid
	var du: float = prof[hi][0] - prof[lo][0]
	return float(prof[lo][1]) if du < 1e-9 else lerpf(prof[lo][1], prof[hi][1], (u - float(prof[lo][0])) / du)


## Returns the world Y elevation of feature f's top surface at local coordinates (u, v).
static func top_y(f: Dictionary, u: float, v: float) -> float:
	var y := profile_at(f.profile, u)
	if f.has("bank"):
		y += v * tan(deg_to_rad(profile_at(f.bank, u)))
	return y + camber_at(f, u, v)


## Returns the height a feature's "camber" adds to its top at (u, v): {"across": [v, ...], "rows": [[u, [dy, ...]], ...]},
## linear between its points both ways. 0 for a feature without one.
static func camber_at(f: Dictionary, u: float, v: float) -> float:
	if not f.has("camber"):
		return 0.0
	var vs: Array = f.camber.across
	var k := clampi(vs.bsearch(v, false) - 1, 0, vs.size() - 2)
	var t := clampf(inverse_lerp(vs[k], vs[k + 1], v), 0.0, 1.0)
	return profile_at(f.camber.rows.map(func(r: Array) -> Array: return [r[0], lerpf(r[1][k], r[1][k + 1], t)]), u)


## Returns Vector2(u_start, u_end) for the longitudinal extent of feature f.
static func span(f: Dictionary) -> Vector2:
	return Vector2(f.profile[0][0], f.profile[f.profile.size() - 1][0])


## Builds collision and render meshes for all features in data on terrain using manifest courses.
## Returns {node, report}, where node is a pack-ready root carrying this script and owning all children.
static func build(data: Dictionary, terrain: Terrain3DData, courses: Array) -> Dictionary:
	var root := Node3D.new()
	root.name = "Features"
	root.set_script(load("res://scripts/features.gd"))
	var runs := runs_of(courses)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.85
	var rep := {"built": [], "faces": 0}
	for f: Dictionary in data.features:
		var body := _sweep(f, runs, terrain, mat)
		body.name = String(f.id)
		body.add_to_group("feature", true)
		for k in ["id", "type", "event"]:
			body.set_meta(k, f.get(k, ""))
		body.set_meta("feature", f)
		if f.has("only_course"):
			body.set_meta("only_course", f.only_course)
			_stand(body, false)
		root.add_child(body)
		var faces: int = (body.get_node("Shape") as CollisionShape3D).shape.get_faces().size() / 3
		rep.faces += faces
		rep.built.append({"id": f.id, "type": f.type, "points": f.profile.size(), "triangles": faces})
	_own(root, root)
	return {"node": root, "report": rep}


static func _sweep(f: Dictionary, runs: Dictionary, terrain: Terrain3DData, mat: Material) -> AnimatableBody3D:
	var vs: Array = f.camber.across if f.has("camber") else f.across
	var last := vs.size() - 1
	var prof: Array = f.profile
	var parts: Dictionary = f.get("parts", {})
	var top := []  # Per profile point, its top at each of vs, left to right.
	var shaped := []  # Per profile point, whether camber bends its top.
	var bot := PackedFloat32Array()
	for q in prof:
		var u: float = q[0]
		var t := tan(deg_to_rad(profile_at(f.bank, u))) if f.has("bank") else 0.0
		var row := []
		var bent := false
		var lo := INF
		for v: float in vs:
			var p := frame_point(f, runs, u, v)
			var dy := camber_at(f, u, v)
			var y: float = q[1] + v * t + dy
			row.append(Vector3(p.x, y, p.y))
			bent = bent or dy != 0.0
			lo = minf(lo, y)
		top.append(row)
		shaped.append(bent)
		var pl := frame_point(f, runs, u, vs[0])
		var pr := frame_point(f, runs, u, vs[last])
		for k in 5:
			var p := pl.lerp(pr, k / 4.0)
			var h := terrain.get_height(Vector3(p.x, 0.0, p.y))
			if not is_nan(h):
				lo = minf(lo, h)
		bot.append(lo - BURY)
	var faces := PackedVector3Array()
	var colours := PackedColorArray()
	var side_colour := SCAFFOLD if f.type == "big air" else SNOW_SIDE
	var n := prof.size()
	for i in n - 1:
		var l0: Vector3 = top[i][0]
		var r0: Vector3 = top[i][last]
		var l1: Vector3 = top[i + 1][0]
		var r1: Vector3 = top[i + 1][last]
		var steel: bool = parts.has("box") and float(prof[i][0]) >= float(parts.box[0]) - 1e-6 \
				and float(prof[i + 1][0]) <= float(parts.box[1]) + 1e-6
		# One quad from side to side where both rows are straight across, one per step of vs where camber bends either.
		var step := 1 if shaped[i] or shaped[i + 1] else last
		for k in range(0, last, step):
			_quad(faces, colours, STEEL if steel else SNOW, top[i][k], top[i][k + step], top[i + 1][k + step], top[i + 1][k])
		var bl0 := Vector3(l0.x, bot[i], l0.z)
		var bl1 := Vector3(l1.x, bot[i + 1], l1.z)
		var br0 := Vector3(r0.x, bot[i], r0.z)
		var br1 := Vector3(r1.x, bot[i + 1], r1.z)
		var sc := STEEL_SIDE if steel else side_colour
		_quad(faces, colours, sc, l0, l1, bl1, bl0)
		_quad(faces, colours, sc, r0, br0, br1, r1)
	for k in last:
		var a: Vector3 = top[0][k]
		var b: Vector3 = top[0][k + 1]
		_quad(faces, colours, side_colour, a, Vector3(a.x, bot[0], a.z), Vector3(b.x, bot[0], b.z), b)
	for k in last:
		var a: Vector3 = top[n - 1][k]
		var b: Vector3 = top[n - 1][k + 1]
		_quad(faces, colours, side_colour, a, b, Vector3(b.x, bot[n - 1], b.z), Vector3(a.x, bot[n - 1], a.z))
	# Kinematic though it never moves, as tree_collision.gd's cells are: Jolt resolves static terrain contacts
	# before a kinematic body's, so a tick that meets both ends the same whatever rode before.
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	body.collision_layer = 1 | FEATURE_LAYER
	body.collision_mask = 0
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	cs.shape = shape
	body.add_child(cs)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, faces.size(), 3):
		var nrm := (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).normalized()
		st.set_normal(nrm)
		st.set_color(colours[i / 3])
		for k in 3:
			st.add_vertex(faces[i + k])
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = st.commit()
	mi.mesh.surface_set_material(0, mat)
	mi.visibility_range_end = BIG_DRAW_M if f.type == "big air" else DRAW_M
	mi.visibility_range_end_margin = 50.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	body.add_child(mi)
	return body


## Enables course-exclusive features matching course_name under scene/Features and hides the rest.
## Passing "" disables all course-exclusive features. Permanent features are unaffected.
static func set_course(scene: Node, course_name: String) -> void:
	var root := scene.get_node_or_null("Features")
	if root == null:
		return
	for body in root.get_children():
		if body.has_meta("only_course"):
			_stand(body, body.get_meta("only_course") == course_name)


## Returns the raw feature JSON dictionary for the course-exclusive feature matching course_name, or {}.
static func course_feature(scene: Node, course_name: String) -> Dictionary:
	var root := scene.get_node_or_null("Features")
	if root:
		for body in root.get_children():
			if body.get_meta("only_course", "") == course_name:
				return body.get_meta("feature")
	return {}


static func _stand(body: StaticBody3D, up: bool) -> void:
	body.collision_layer = (1 | FEATURE_LAYER) if up else 0
	body.visible = up


# Emits two clockwise front-facing triangles from anticlockwise corners a, b, c, d.
static func _quad(faces: PackedVector3Array, colours: PackedColorArray, colour: Color, a: Vector3, b: Vector3,
		c: Vector3, d: Vector3) -> void:
	faces.append_array([a, c, b, a, d, c])
	colours.append_array([colour, colour])


static func _own(node: Node, owner_node: Node) -> void:
	for c in node.get_children():
		c.owner = owner_node
		_own(c, owner_node)


## Returns the highest feature top elevation under plan point p (at arc length s on run), or NAN.
static func top_under(data: Dictionary, runs: Dictionary, p: Vector2, run: String, s: float) -> float:
	var best := NAN
	for f: Dictionary in data.features:
		var uv: Vector2
		if f.frame.has("run"):
			if f.frame.run != run:
				continue
			uv = Vector2(s - float(f.frame.s0), 0.0)
		else:
			uv = frame_uv(f, p)
		var sp := span(f)
		if uv.x < sp.x or uv.x > sp.y or uv.y < float(f.across[0]) or uv.y > float(f.across[1]):
			continue
		var y := top_y(f, uv.x, uv.y)
		best = y if is_nan(best) else maxf(best, y)
	return best


## Returns plan-view (x, z) bounding rectangles for every feature in data, expanded by 1 m.
static func bounds(data: Dictionary, runs: Dictionary) -> Array:
	var out := []
	for f: Dictionary in data.features:
		var sp := span(f)
		var r := Rect2(frame_point(f, runs, sp.x, f.across[0]), Vector2.ZERO)
		var u := sp.x
		while true:
			for v in [f.across[0], f.across[1]]:
				r = r.expand(frame_point(f, runs, u, v))
			if u >= sp.y:
				break
			u = minf(u + 2.0, sp.y)
		out.append(r.grow(1.0))
	return out


## Subdivides and elevates points over any features in data to sit Course.LINE_OVER_M above feature tops.
## Inserts points every LIFT_STEP m across feature spans without lowering points already above a feature.
## Pass run and s0 when points follow a named hand-picked course starting at arc length s0.
static func lift(points: PackedVector3Array, data: Dictionary, runs: Dictionary, run := "", s0 := 0.0) -> PackedVector3Array:
	var rects := bounds(data, runs)
	var out := PackedVector3Array()
	var s := s0
	for i in points.size():
		if i > 0:
			var a := points[i - 1]
			var b := points[i]
			var seg := Vector2(b.x - a.x, b.z - a.z).length()
			var box := Rect2(Vector2(a.x, a.z), Vector2.ZERO).expand(Vector2(b.x, b.z))
			if rects.any(func(r: Rect2) -> bool: return r.intersects(box, true)):
				var k := int(ceil(seg / LIFT_STEP))
				for j in range(1, k):
					var p := a.lerp(b, float(j) / k)
					var y := top_under(data, runs, Vector2(p.x, p.z), run, s + seg * j / k)
					if not is_nan(y):
						out.append(Vector3(p.x, maxf(p.y, y + Course.LINE_OVER_M), p.z))
			s += seg
		var q := points[i]
		var y := NAN
		if rects.any(func(r: Rect2) -> bool: return r.has_point(Vector2(q.x, q.z))):
			y = top_under(data, runs, Vector2(q.x, q.z), run, s)
		out.append(q if is_nan(y) else Vector3(q.x, maxf(q.y, y + Course.LINE_OVER_M), q.z))
	return out


## Generates 3D course points for an event course definition c from features.json.
## Slices [s0, s1] of a hand-picked run and lifts it over features, or samples a standalone
## feature's centreline every 1 m while preserving both elevations at vertical profile steps.
static func course_points(c: Dictionary, data: Dictionary, runs: Dictionary) -> PackedVector3Array:
	var pts := PackedVector3Array()
	if c.has("run"):
		var r = runs[c.run]
		var s1: float = minf(c.s1, r.length)
		pts.append(r.point_at(c.s0))
		for i in r.points.size():
			if r.s[i] > c.s0 and r.s[i] < s1:
				pts.append(r.points[i])
		pts.append(r.point_at(s1))
		return lift(pts, data, runs, c.run, c.s0)
	for f: Dictionary in data.features:
		if f.id != c.feature:
			continue
		var sp := span(f)
		var us := []
		var u := sp.x
		while u < sp.y:
			us.append(u)
			u += 1.0
		us.append(sp.y)
		for q in f.profile:
			us.append(float(q[0]))
		us.sort()
		var last := INF
		for w: float in us:
			if absf(w - last) < 1e-6:
				continue
			last = w
			var p := frame_point(f, runs, w, 0.0)
			# At a vertical step (such as a kicker lip's back face), emit both elevations.
			var ys := []
			for q in f.profile:
				if absf(float(q[0]) - w) < 1e-6:
					ys.append(float(q[1]))
			if ys.size() < 2:
				ys = [top_y(f, w, 0.0)]
			for y: float in ys:
				pts.append(Vector3(p.x, y + Course.LINE_OVER_M, p.y))
	return pts
