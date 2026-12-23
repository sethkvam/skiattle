extends RefCounted
## The Quad's cherries in bloom (task V18). `pipeline/campus.py` puts 28 of them where OpenStreetMap has them, as trunks to
## ride into and rough crowns that give each its height. This stands a branching crown at each trunk in place of the rough
## one: `tree_crowns.gd`'s broadleaf, with sprays of blossom (`assets/textures/tree_blossom.webp`, pipeline/60_sprays.py)
## where a winter tree has bare twigs.

const TreeCrowns = preload("res://scripts/tree_crowns.gd")
const CROWN_SHADER = preload("res://shaders/tree_crown.gdshader")
const SPRAYS := "res://assets/textures/tree_blossom.webp"
const SPRAYS_FORM := "res://assets/textures/tree_blossom_form.webp"
const NODE := "Blossoms"
## Two trunk corners nearer than this (m) belong to one tree. The nearest two cherries stand 5 m apart.
const TRUNK_M := 2.0
## How far under the ground campus.py sinks a trunk (m).
const SUNK_M := 0.3


## Gives the cherries of `landmarks` their crowns. Does nothing on a map without them.
static func dress(landmarks: Node) -> void:
	var rough: MeshInstance3D = null
	var trunks: MeshInstance3D = null
	for mi: MeshInstance3D in landmarks.find_children("cherry_t*", "MeshInstance3D", true, false):
		if mi.name.begins_with("cherry_trees"):
			rough = mi
		elif mi.name.begins_with("cherry_trunks"):
			trunks = mi
	if rough == null or trunks == null:
		return
	var feet := _feet(trunks)
	if feet.is_empty():
		return
	var tops := rough.global_transform * rough.mesh.get_faces()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _crown()
	many.instance_count = feet.size() * 2
	for i in feet.size():
		var foot := feet[i]
		var tall := 4.0
		for v in tops:
			if Vector2(v.x - foot.x, v.z - foot.z).length_squared() < 2.0:
				tall = maxf(tall, v.y - foot.y)
		var apart := INF
		for j in feet.size():
			if j != i:
				apart = minf(apart, Vector2(feet[j].x - foot.x, feet[j].z - foot.z).length())
		var wide := clampf(0.62 * apart, 3.2, 6.8) if tall >= 8.0 else clampf(0.55 * tall, 2.8, 4.5)  # as campus.py's
		# Two turns of the crown in one tree, for a full bloom.
		for turn in 2:
			var by := Vector3(wide, tall, wide) * (1.12 if turn == 0 else 1.0)
			many.set_instance_transform(i * 2 + turn, Transform3D(Basis(Vector3.UP, i * TreeCrowns.GOLDEN + turn * 1.9) * Basis.from_scale(by), foot))
	var node := MultiMeshInstance3D.new()
	node.name = NODE
	node.multimesh = many
	node.material_override = _look()
	rough.add_child(node)
	node.global_transform = Transform3D.IDENTITY
	rough.mesh = null
	trunks.mesh = null  # its collision stays


# Where each trunk stands: the corners of the trunks' mesh gathered into trees.
static func _feet(trunks: MeshInstance3D) -> PackedVector3Array:
	var trees: Array[AABB] = []
	for v in trunks.global_transform * trunks.mesh.get_faces():
		var at := -1
		for i in trees.size():
			var c := trees[i].get_center()
			if Vector2(c.x - v.x, c.z - v.z).length() < TRUNK_M:
				at = i
				break
		if at < 0:
			trees.append(AABB(v, Vector3.ZERO))
		else:
			trees[at] = trees[at].expand(v)
	var feet := PackedVector3Array()
	for box in trees:
		var c := box.get_center()
		feet.append(Vector3(c.x, box.position.y + SUNK_M, c.z))
	return feet


static func _crown() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, TreeCrowns.new().arrays(TreeCrowns.Kind.BROADLEAF, 1, TreeCrowns.Level.DETAILED))
	return mesh


# One drawing of the tree at every distance, which casts its own shadow.
static func _look() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CROWN_SHADER
	mat.set_shader_parameter("sprays", load(SPRAYS))
	mat.set_shader_parameter("sprays_form", load(SPRAYS_FORM))
	mat.set_shader_parameter("blossom", 1.0)
	mat.set_shader_parameter("middle", true)
	mat.set_shader_parameter("near_band", Vector2(-2.0, -1.0))
	mat.set_shader_parameter("far_band", Vector2(1e6, 2e6))
	return mat
