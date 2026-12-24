extends RefCounted
## The material of everything modelled in plain colour (task V19): `shaders/painted.gdshader`, which lays a scanned surface
## over it and takes the lens's contact shadows. Every script that makes such a thing asks here, so all of it is lit alike.

const PAINTED := preload("res://shaders/painted.gdshader")
const TWO_SIDED := preload("res://shaders/painted_two_sided.gdshader")
const STANDS := preload("res://shaders/stands.gdshader")
const FEATURE := preload("res://shaders/feature.gdshader")
const SMOOTH_DEG := 35.0  # a fold of a feature sharper than this is an edge
## The scanned surfaces a material can ask for as `grain`: layers of pipeline/59_surfaces.py.
enum Grain {AUTO = -1, BRICK_OLD, BRICK, CONCRETE, SANDSTONE, PLASTER, SIDING, ROCK, BARK_PINE, BARK}


## A material coloured by its mesh's vertices, with `more` of the shader's parameters.
static func painted(more := {}, two_sided := false) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = TWO_SIDED if two_sided else PAINTED
	for key in more:
		mat.set_shader_parameter(key, more[key])
	return mat


## The bowls of the stadiums whose name a landmark's path holds, by the colour of their seats (venues.py's `seats`).
const STADIUMS := {"lumen_field": Color8(52, 64, 84), "t_mobile_park": Color8(36, 74, 64), "husky_stadium": Color8(164, 164, 172)}


## The material of a stadium's stands: rows of seats and decks (shaders/stands.gdshaderinc), under snow but where a roof keeps it off
## (T-Mobile Park's is parked beside its field, high and open at the sides). Null for any other landmark.
static func stands(path: String) -> ShaderMaterial:
	for name: String in STADIUMS:
		if path.contains(name) and not path.contains("_roof"):
			var mat := painted({"snow": 0.0 if path.contains("_stands") and name != "t_mobile_park" else 1.0, "seat": STADIUMS[name]})
			mat.shader = STANDS
			return mat
	return null


## Dresses a map's `Features` (scripts/features.gd): its jumps in the ground's snow, its boxes in steel, its big air on scaffold.
static func dress_features(map: Node) -> void:
	var features := map.get_node_or_null("Features")
	if features == null:
		return
	var mat := ShaderMaterial.new()
	mat.shader = FEATURE
	for mi: MeshInstance3D in features.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = mat
		mi.mesh = _smoothed(mi.mesh)


# The same triangles with the light running smoothly over every fold under SMOOTH_DEG: a banked turn is a twisted sheet, and lit flat
# the two triangles of each of its strips differ, one light and one dark.
static func _smoothed(mesh: Mesh) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var faces: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var meets := {}  # place (mm): the corners there, each its face's normal times the angle it takes there
	for i in v.size():
		var tri := i - i % 3
		var way := (v[tri + (i + 1) % 3] - v[i]).angle_to(v[tri + (i + 2) % 3] - v[i])
		var at := Vector3i((v[i] * 1000.0).round())
		if not meets.has(at):
			meets[at] = PackedVector3Array()
		meets[at].append(faces[i] * way)
	var least := cos(deg_to_rad(SMOOTH_DEG))
	var normals := PackedVector3Array()
	for i in v.size():
		var sum := Vector3.ZERO
		for n: Vector3 in meets[Vector3i((v[i] * 1000.0).round())]:
			if n.dot(faces[i]) > least * n.length():
				sum += n
		normals.append(sum.normalized())
	arrays[Mesh.ARRAY_NORMAL] = normals
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


## A material of one colour, for a thing that may move: its grain moves with it.
static func plain(colour: Color, more := {}) -> ShaderMaterial:
	return painted({"tint": colour, "from_vertices": 0.0, "moves": 1.0}.merged(more, true))
