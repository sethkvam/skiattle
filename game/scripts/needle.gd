extends RefCounted
## The Space Needle's legs (task V19). `pipeline/50_export_engine.py` runs them through the lidar's outline of the tower,
## which has an elevator car and the trees at its foot in it, so they bulge where those stood. This draws them as they are:
## three pairs of steel beams that lean in from the ground to a waist and out again under the top house, with ties between
## the two of a pair and struts to the core. The tower's collision, its core and its top house stay the lidar's.

## Radius of the legs at the ground (m), from the outline's lowest part.
const FOOT_R := 13.0
## How far up the legs stand closest: 373 of the 500 feet to the restaurant.
const WAIST_AT := 0.74
## Half the gap between the two beams of a pair, at the ground, the waist and the top (m).
const APART := Vector3(2.7, 1.05, 2.1)
## A beam's width round the tower and its depth out from it (m).
const BEAM := Vector2(1.25, 2.0)
## The core is drawn this much slimmer than the tube the lidar can't tell from the legs, for the light between them.
const CORE_SHARE := 0.72
const STEPS := 48
const TIES := 13
const STRUTS := [0.16, 0.34, 0.52, 0.70, 0.86]


## Puts new legs in `mi`'s mesh, which stands round `axis` (x and z). Leaves a mesh it doesn't know as it is.
static func dress(mi: MeshInstance3D, axis: Vector2) -> void:
	var to_world := mi.global_transform
	var faces := to_world * mi.mesh.get_faces()
	var low := INF
	for v in faces:
		low = minf(low, v.y)
	# The core is the plain tube: the least radius of what stands on the ground.
	var core := INF
	for v in faces:
		if v.y < low + 0.5:
			core = minf(core, Vector2(v.x, v.z).distance_to(axis))
	# The top house starts where the tube ends.
	var house := -INF
	for v in faces:
		if v.y < low + 330.0 and absf(Vector2(v.x, v.z).distance_to(axis) - core) < 0.02:
			house = maxf(house, v.y)
	if not (core > 1.0 and core < 10.0 and house > low + 200.0):
		push_warning("needle: the legs stay as built (core %s, top %s)" % [core, house])
		return
	var keep := SurfaceTool.new()
	keep.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, faces.size(), 3):
		var far := 0.0
		var top := -INF
		var middle := (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0
		for k in 3:
			far = maxf(far, Vector2(faces[i + k].x, faces[i + k].z).distance_to(axis))
			top = maxf(top, faces[i + k].y)
		if top < house + 3.0 and middle.y < house and far > core + 0.05:
			continue  # a leg
		keep.set_normal((faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).normalized())
		for k in 3:
			var v := faces[i + k]
			if v.y < house - 0.5:
				v = Vector3(axis.x, v.y, axis.y) + (v - Vector3(axis.x, v.y, axis.y)) * CORE_SHARE
			keep.add_vertex(v)
	var at := _bearings(faces, axis, low, core)
	if at.is_empty():
		return
	var waist := core / 0.6 * 0.80
	for turn in at:
		_pair(keep, axis, turn, low, house + 2.0, core * CORE_SHARE, waist)
	print_verbose("needle: core %.2f m, waist %.2f m, from %.1f to %.1f m, legs at %s" % [core, waist, low, house, at])
	var mesh := ArrayMesh.new()
	keep.commit(mesh)
	mi.mesh = mesh
	mi.global_transform = Transform3D.IDENTITY


# Which way each leg stands from the axis, from the corners at the foot of the tower that aren't the core's.
static func _bearings(faces: PackedVector3Array, axis: Vector2, low: float, core: float) -> PackedFloat32Array:
	var sums: Array[Vector2] = []
	for v in faces:
		var out := Vector2(v.x, v.z) - axis
		if v.y > low + 6.0 or out.length() < core + 1.0:
			continue
		var way := out.normalized()
		var found := false
		for i in sums.size():
			if sums[i].normalized().dot(way) > 0.75:
				sums[i] += way
				found = true
				break
		if not found:
			sums.append(way)
	var turns := PackedFloat32Array()
	for s in sums:
		turns.append(s.angle())
	return turns


# How far out the legs stand `t` of the way up.
static func _radius(t: float, waist: float) -> float:
	if t < WAIST_AT:
		return waist + (FOOT_R - waist) * pow((WAIST_AT - t) / WAIST_AT, 1.7)
	return waist + 2.2 * pow((t - WAIST_AT) / (1.0 - WAIST_AT), 1.6)


static func _gap(t: float) -> float:
	return lerpf(APART.y, APART.x, pow((WAIST_AT - t) / WAIST_AT, 1.4)) if t < WAIST_AT \
			else lerpf(APART.y, APART.z, pow((t - WAIST_AT) / (1.0 - WAIST_AT), 1.4))


static func _pair(into: SurfaceTool, axis: Vector2, turn: float, low: float, top: float, core: float, waist: float) -> void:
	var out := Vector3(cos(turn), 0.0, sin(turn))
	var side := Vector3(-out.z, 0.0, out.x)
	var middle := Vector3(axis.x, 0.0, axis.y)
	var place := func(t: float, s: float) -> Vector3:
		return middle + out * _radius(t, waist) + side * s * _gap(t) + Vector3.UP * lerpf(low, top, t)
	for s: float in [-1.0, 1.0]:
		for i in STEPS:
			_bar(into, place.call(i / float(STEPS), s), place.call((i + 1.0) / STEPS, s), side, out, BEAM)
	for i in TIES:
		var t := (i + 0.7) / TIES
		_bar(into, place.call(t, -1.0), place.call(t, 1.0), Vector3.UP, out, Vector2(1.5, 0.55))
	for t: float in STRUTS:
		var from := middle + out * core + Vector3.UP * lerpf(low, top, t)
		_bar(into, from, middle + out * _radius(t, waist) + Vector3.UP * lerpf(low, top, t), side, Vector3.UP, Vector2(_gap(t) * 2.0, 1.1))


# A box from `a` to `b`, `size` wide along `across` and deep along `deep`.
static func _bar(into: SurfaceTool, a: Vector3, b: Vector3, across: Vector3, deep: Vector3, size: Vector2) -> void:
	var u := across * size.x * 0.5
	var v := deep * size.y * 0.5
	var ring: Array[Vector3] = [u + v, u - v, -u - v, -u + v]
	for i in 4:
		var p := ring[i]
		var q := ring[(i + 1) % 4]
		var corners: Array[Vector3] = [a + p, b + p, b + q, a + p, b + q, a + q]
		var n := (corners[2] - corners[0]).cross(corners[1] - corners[0]).normalized()
		if n.dot(p + q) < 0.0:
			corners = [a + p, b + q, b + p, a + p, a + q, b + q]
			n = -n
		into.set_normal(n)
		for c in corners:
			into.add_vertex(c)
