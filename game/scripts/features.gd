extends Node3D
## The built features of pipeline/features.py (res://features.json): the Lumen Field big air, Kinnear
## Park's slopestyle kickers and jib, and Admiral Way's cross berms, rollers and jumps.
##
## Built once by tools/build_scene.gd (build()) and saved as res://assets/features/features.scn. A feature
## is its top surface swept across its width along its frame, one quad per pair of profile points, closed
## by sides and ends down to BURY under the lowest ground beside it: a StaticBody3D on the rider's layer
## and FEATURE_LAYER, in the "feature" group, carrying its id, type, event and the json entry as metadata.
## The frames (features.py's docstring):
##   - straight: {"origin": [x, y, z], "heading_deg": h}: u along the bearing h, v across it to the right;
##   - run: {"run": name, "s0": s}: u along a hand-picked run's line from its arc length s0, v to the
##     right of the line's direction over a 4 m chord (course.gd's direction_at).
## The top's height at (u, v) is the profile's at u plus v tan(bank at u).
## The courses that ride over a feature are lifted onto it (lift()): course points sit 1 m over the snow,
## and the autopilot reads the snow from just over them.
## A ski area keeps its own res://resorts/<key>/features.json. A feature with "only_course" stands only while
## that course is ridden (set_course()): the Legendary Banked Slalom's banks, dug for the race (README).

const Course = preload("res://scripts/course.gd")

const FEATURE_LAYER := 16
const BURY := 0.3          # m, sides reach this far under the lowest ground beside them
const LINE_OVER := 1.0     # m, course points over the snow (pipeline/51_runs.py)
const LIFT_STEP := 0.5     # m between the points a course gets over a feature
const DRAW_M := 900.0
const BIG_DRAW_M := 4000.0
const SNOW := Color8(238, 242, 247)
const SNOW_SIDE := Color8(214, 221, 229)
const STEEL := Color8(150, 156, 164)
const STEEL_SIDE := Color8(108, 114, 122)
const SCAFFOLD := Color8(74, 84, 96)


static func data_path() -> String:
	return "res://features.json"


## features.json, or another map's by path, or {} without one.
static func load_data(path := "res://features.json") -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	return JSON.parse_string(FileAccess.get_file_as_string(path))


## The hand-picked runs and event courses among the manifest's courses (their own points, not lifted), as
## Course lines by name. The city's event courses aren't in its manifest (features.json holds them).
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


## The plan position (x, z) of (u, v) in a feature's frame.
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


## (u, v) of a plan point in a straight frame; a run frame's u is the run's arc length less s0.
static func frame_uv(f: Dictionary, p: Vector2) -> Vector2:
	var h := deg_to_rad(float(f.frame.heading_deg))
	var dir := Vector2(sin(h), -cos(h))
	var q := p - Vector2(f.frame.origin[0], f.frame.origin[2])
	return Vector2(q.dot(dir), q.dot(Vector2(-dir.y, dir.x)))


## The profile's value at u ([[u, value], ...]); where it steps (two points at one u), the later piece.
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


## The top's engine height at (u, v).
static func top_y(f: Dictionary, u: float, v: float) -> float:
	var y := profile_at(f.profile, u)
	if f.has("bank"):
		y += v * tan(deg_to_rad(profile_at(f.bank, u)))
	return y


## The u range of the feature.
static func span(f: Dictionary) -> Vector2:
	return Vector2(f.profile[0][0], f.profile[f.profile.size() - 1][0])


## Builds every feature of features.json (data) on the terrain. courses: the manifest's. Returns {node,
## report}: node is a Features node (this script) owning everything under it, ready to pack.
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


static func _sweep(f: Dictionary, runs: Dictionary, terrain: Terrain3DData, mat: Material) -> StaticBody3D:
	var a: float = f.across[0]
	var b: float = f.across[1]
	var prof: Array = f.profile
	var parts: Dictionary = f.get("parts", {})
	var top := []  # per profile point: [left, right] top corners
	var bot := PackedFloat32Array()
	for q in prof:
		var u: float = q[0]
		var pl := frame_point(f, runs, u, a)
		var pr := frame_point(f, runs, u, b)
		var yl: float = q[1]
		var yr: float = q[1]
		if f.has("bank"):
			var t := tan(deg_to_rad(profile_at(f.bank, u)))
			yl += a * t
			yr += b * t
		top.append([Vector3(pl.x, yl, pl.y), Vector3(pr.x, yr, pr.y)])
		var lo := minf(yl, yr)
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
		var r0: Vector3 = top[i][1]
		var l1: Vector3 = top[i + 1][0]
		var r1: Vector3 = top[i + 1][1]
		var steel: bool = parts.has("box") and float(prof[i][0]) >= float(parts.box[0]) - 1e-6 \
				and float(prof[i + 1][0]) <= float(parts.box[1]) + 1e-6
		_quad(faces, colours, STEEL if steel else SNOW, l0, r0, r1, l1)
		var bl0 := Vector3(l0.x, bot[i], l0.z)
		var bl1 := Vector3(l1.x, bot[i + 1], l1.z)
		var br0 := Vector3(r0.x, bot[i], r0.z)
		var br1 := Vector3(r1.x, bot[i + 1], r1.z)
		var sc := STEEL_SIDE if steel else side_colour
		_quad(faces, colours, sc, l0, l1, bl1, bl0)
		_quad(faces, colours, sc, r0, br0, br1, r1)
	var e: Array = top[0]
	_quad(faces, colours, side_colour, e[0], Vector3(e[0].x, bot[0], e[0].z), Vector3(e[1].x, bot[0], e[1].z), e[1])
	e = top[n - 1]
	_quad(faces, colours, side_colour, e[0], e[1], Vector3(e[1].x, bot[n - 1], e[1].z), Vector3(e[0].x, bot[n - 1], e[0].z))
	var body := StaticBody3D.new()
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


## Stands up the features that stand only for one course when that course is ridden, and takes the rest down;
## "" takes them all down. scene: the map's root. Features every course rides aren't touched.
static func set_course(scene: Node, course_name: String) -> void:
	var root := scene.get_node_or_null("Features")
	if root == null:
		return
	for body in root.get_children():
		if body.has_meta("only_course"):
			_stand(body, body.get_meta("only_course") == course_name)


## The feature that stands only for that course, as json, or {}. scene: the map's root.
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


## a, b, c, d anticlockwise seen from outside; Godot's front faces are clockwise.
static func _quad(faces: PackedVector3Array, colours: PackedColorArray, colour: Color, a: Vector3, b: Vector3,
		c: Vector3, d: Vector3) -> void:
	faces.append_array([a, c, b, a, d, c])
	colours.append_array([colour, colour])


static func _own(node: Node, owner_node: Node) -> void:
	for c in node.get_children():
		c.owner = owner_node
		_own(c, owner_node)


## The snow a course point at plan position p (arc length s along the run `run`, or "") rides over a
## feature: the highest feature top under it, or NAN.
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


## The features' outlines' bounding rectangles in plan (x, z), grown by a metre.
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


## A course's points with the stretches over features lifted onto them: a point every LIFT_STEP m over a
## feature, LINE_OVER over its top (or the course's own height, if higher). run: the hand-picked run the
## course follows ("" for none) and s0 the run's arc length at the course's first point.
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
						out.append(Vector3(p.x, maxf(p.y, y + LINE_OVER), p.z))
			s += seg
		var q := points[i]
		var y := NAN
		if rects.any(func(r: Rect2) -> bool: return r.has_point(Vector2(q.x, q.z))):
			y = top_under(data, runs, Vector2(q.x, q.z), run, s)
		out.append(q if is_nan(y) else Vector3(q.x, maxf(q.y, y + LINE_OVER), q.z))
	return out


## The points of one of features.json's courses: a stretch [s0, s1] of a hand-picked run (its own points
## in between), or a feature's axis from end to end (a point a metre, and both ends of a step).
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
		for q in f.profile:  # the steps' both ends
			if us.has(float(q[0])):
				continue
			us.append(float(q[0]))
		us.sort()
		var last := INF
		for w: float in us:
			var p := frame_point(f, runs, w, 0.0)
			if absf(w - last) < 1e-6:
				continue
			last = w
			# At a step (the lip's back face) the line drops straight down to the deck.
			var ys := []
			for q in f.profile:
				if absf(float(q[0]) - w) < 1e-6:
					ys.append(float(q[1]))
			if ys.size() < 2:
				ys = [top_y(f, w, 0.0)]
			for y: float in ys:
				pts.append(Vector3(p.x, y + LINE_OVER, p.y))
	return pts
