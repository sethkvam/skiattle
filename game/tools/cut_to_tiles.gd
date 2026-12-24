@tool
extends EditorScenePostImport
## Cuts a model whose one mesh reaches across a whole map into tiles, as Godot imports it (task V19).
##
## Godot leaves out a mesh that is off the picture and draws a far one with fewer triangles, but only as a whole. Every bridge in
## Seattle is one mesh, and so are the mountains round each map: the camera always stands inside them, so all of their
## triangles were drawn, in full, in every pass and every cascade of the sun's shadow. Each tile here is culled and simplified
## by itself. `pipeline/import_settings.py`, which `tools/godot.sh` runs before an import, names this script in those models'
## `.import` files. The `.glb` files stay whole for the pipeline's own steps, and so does the shape the physics rides on, which
## Godot made from them before this.
##
## The tiles hang under a node with the mesh's own name, so a script that dresses it by its path finds them.

## A tile is cut in four while it holds more triangles than this. Fewer would draw less that is out of sight, for more draws.
const MOST_TRIANGLES := 16000
## The finest tiles stand this many to a side of the whole mesh.
const FINEST := 64
## Meshes under this many triangles stay as they are.
const LEAST := 200000


func _post_import(scene: Node) -> Object:
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh and mi.mesh.get_surface_count() == 1 and mi.mesh.surface_get_array_index_len(0) / 3 > LEAST:
			_cut(mi, scene)
	return scene


func _cut(mi: MeshInstance3D, scene: Node) -> void:
	var began := Time.get_ticks_msec()
	var whole := mi.mesh as ArrayMesh
	var arrays := whole.surface_get_arrays(0)
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var tiles := tiles_of(arrays[Mesh.ARRAY_VERTEX], index)
	var group := Node3D.new()
	var parent := mi.get_parent()
	parent.add_child(group)
	parent.move_child(group, mi.get_index())
	group.transform = mi.transform
	for child in mi.get_children():  # the physics' body, where the model has one
		child.owner = null
		mi.remove_child(child)
		group.add_child(child)
		_own(child, scene)
	var called := mi.name
	parent.remove_child(mi)
	mi.free()
	group.name = called
	group.owner = scene
	for i in tiles.size():
		var tile := MeshInstance3D.new()
		tile.name = "%s_%d" % [called, i]
		tile.mesh = _mesh_of(arrays, tiles[i])
		group.add_child(tile)
		tile.owner = scene
	print("cut %s, %d triangles, into %d tiles in %.1f s" % [called, index.size() / 3, tiles.size(), (Time.get_ticks_msec() - began) / 1000.0])


func _own(node: Node, scene: Node) -> void:
	node.owner = scene
	for child in node.get_children():
		_own(child, scene)


## The triangles of `index` by tile: an index for each, every triangle in exactly one, by where its middle is in plan.
static func tiles_of(vertices: PackedVector3Array, index: PackedInt32Array) -> Array[PackedInt32Array]:
	var low := Vector2(INF, INF)
	var high := -low
	for v in vertices:
		low = low.min(Vector2(v.x, v.z))
		high = high.max(Vector2(v.x, v.z))
	var cell := maxf(high.x - low.x, high.y - low.y) / FINEST * 1.0001
	var cells: Dictionary[Vector2i, PackedInt32Array] = {}
	for t in range(0, index.size(), 3):
		var a := index[t]
		var b := index[t + 1]
		var c := index[t + 2]
		var middle := (vertices[a] + vertices[b] + vertices[c]) / 3.0
		var at := Vector2i(int((middle.x - low.x) / cell), int((middle.z - low.y) / cell))
		if not cells.has(at):
			cells[at] = PackedInt32Array()
		cells[at].append_array([a, b, c])
	var out: Array[PackedInt32Array] = []
	_gather(cells, Vector2i.ZERO, FINEST, out)
	return out


static func _gather(cells: Dictionary[Vector2i, PackedInt32Array], corner: Vector2i, side: int, out: Array[PackedInt32Array]) -> void:
	var held: Array[PackedInt32Array] = []
	var count := 0
	for x in side:
		for z in side:
			var one: PackedInt32Array = cells.get(corner + Vector2i(x, z), PackedInt32Array())
			if one.size() > 0:
				held.append(one)
				count += one.size() / 3
	if count == 0:
		return
	if count > MOST_TRIANGLES and side > 1:
		for quarter: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			_gather(cells, corner + quarter * (side / 2), side / 2, out)
		return
	var all := PackedInt32Array()
	for one in held:
		all.append_array(one)
	out.append(all)


# One tile's mesh with its levels of detail, whose edges Godot keeps, so tiles at two levels still meet. A second mesh of
# places alone, each once, is what the depth and the shadows are drawn from.
static func _mesh_of(arrays: Array, index: PackedInt32Array) -> ArrayMesh:
	var from_v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var from_n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var from_c: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var here: Dictionary[int, int] = {}
	var own := PackedInt32Array()
	own.resize(index.size())
	for i in index.size():
		var k := index[i]
		var at: int = here.get(k, -1)
		if at < 0:
			at = v.size()
			here[k] = at
			v.append(from_v[k])
			n.append(from_n[k])
			c.append(from_c[k])
		own[i] = at
	var cut := []
	cut.resize(Mesh.ARRAY_MAX)
	cut[Mesh.ARRAY_VERTEX] = v
	cut[Mesh.ARRAY_NORMAL] = n
	cut[Mesh.ARRAY_COLOR] = c
	cut[Mesh.ARRAY_INDEX] = own
	var made := ImporterMesh.new()
	made.add_surface(Mesh.PRIMITIVE_TRIANGLES, cut)
	made.generate_lods(60.0, 25.0, [])
	var mesh := made.get_mesh()

	var places: Dictionary[Vector3, int] = {}
	var once := PackedVector3Array()
	var place_of := PackedInt32Array()
	place_of.resize(v.size())
	for i in v.size():
		var at: int = places.get(v[i], -1)
		if at < 0:
			at = once.size()
			places[v[i]] = at
			once.append(v[i])
		place_of[i] = at
	var bare := []
	bare.resize(Mesh.ARRAY_MAX)
	bare[Mesh.ARRAY_VERTEX] = once
	var order: PackedInt32Array = made.get_surface_arrays(0)[Mesh.ARRAY_INDEX]
	bare[Mesh.ARRAY_INDEX] = _through(order, place_of)
	var lods := {}
	for l in made.get_surface_lod_count(0):
		lods[made.get_surface_lod_size(0, l)] = _through(made.get_surface_lod_indices(0, l), place_of)
	var shadow := ArrayMesh.new()
	shadow.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, bare, [], lods)
	mesh.shadow_mesh = shadow
	return mesh


static func _through(index: PackedInt32Array, to: PackedInt32Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(index.size())
	for i in index.size():
		out[i] = to[index[i]]
	return out
