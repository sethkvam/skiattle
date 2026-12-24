extends "res://scripts/visual_cells.gd".Provider
## Winter trees near the camera, in Seattle and at the ski areas (tasks V13, V16): a `VisualCells` provider that draws the
## lidar trees of a 64 m cell as detailed crowns, then middle ones, in place of the kilometre tiles' 36 and 57 triangle
## meshes. The ski areas' trees are all conifers.
##
## A tree keeps the transform the pipeline gave it, so its foot, height, crown width and yaw are the tile's. Nothing is
## planted, and `TreeCollision` is neither read nor changed. Its stable ID is its place in its tile's file (`trees_in()`),
## and its crown is one of three, picked by its foot (`TreeCrowns.crown_of()`), so it looks the same on the way back and in
## the picture of it a tile draws far off.
##
## Three levels share each tree by its distance from the camera (`shares()`, and the same sum in
## `shaders/tree_levels.gdshaderinc`): the detailed crown to NEAR_BAND, the middle crown on to FAR_BAND, then the tile's own
## mesh. Across a band the two drawings share the pixels by a dither, one taking those the other leaves.
##
## The tile's `MultiMesh` is never written. A cell that is up is marked in a 16 x 16 bit mask held by the tile's node
## (instance uniforms of `shaders/tree_tile.gdshader`), and the shader leaves the marked cell's trees out of the tile inside
## FAR_BAND. So the hand-over is one vector written in the same call that adds the crowns, a cell not yet built is simply not
## marked, and a tile whose last mark goes gets its own material back.
##
## The crowns' meshes and each tile's index of trees by cell are made on worker threads, from the `.bin` files beside the
## tiles, the first time a plan asks for them. `has_cell()` says no until then and the plan is asked again. The node that
## holds the crowns (`Grove`, under `VisualCells`) owns those tasks and waits for every one before it leaves the tree. A
## cell's own build is done when `build()` returns, so no ticket ever has a task to wait for.

const VisualCells = preload("res://scripts/visual_cells.gd")
const TreeCrowns = preload("res://scripts/tree_crowns.gd")

## Name the provider registers under, and the node its crowns hang from.
const ID := &"trees"
const NODE := "WinterTrees"
## Distances (m) from the camera over which the detailed crown gives way to the middle one. The V3 study drew its detailed
## crowns to 80 m of the run.
const NEAR_BAND := Vector2(80.0, 100.0)
## Distances (m) over which the middle crown gives way to the tile's own mesh. `load_m` is past it by more than
## `VisualCells.replan_m`, so a cell is up before any of its trees should change, and nothing pops at a walk or at 40 m/s.
const FAR_BAND := Vector2(150.0, 180.0)
const LOAD_M := 196.0
const UNLOAD_M := 240.0
## Most tile indexes kept. A plan's window spans at most four tiles, and tiles with cells up are never dropped.
const MAX_TILES := 8
## Floats a tree takes in a tile's buffer: a 3 x 4 transform, row by row.
const STRIDE := 12
## And in a crown's: the transform, and the ground it stands on (`_ground_at()`), kept within these bounds.
const CROWN_STRIDE := 16
const MOST_BURIED_M := 3.0
const STEEPEST := 2.5
## Batches a cell may hold at each level: two kinds of three crowns.
const GROUPS := 2 * TreeCrowns.VARIANTS
const CELLS := VisualCells.CELLS_PER_TILE
## The shaders of the two crowns and of a tile with marked cells.
const CROWN_SHADER = preload("res://shaders/tree_crown.gdshader")
const TILE_SHADER = preload("res://shaders/tree_tile.gdshader")
## The boughs and twigs the crowns are cut out of (pipeline/60_sprays.py).
const SPRAYS = preload("res://assets/textures/tree_sprays.webp")
const SPRAYS_FORM = preload("res://assets/textures/tree_sprays_form.webp")
## The crowns' pictures the tiles draw (pipeline/61_far_trees.py).
const PICTURES := "res://assets/textures/tree_far.webp"
const PICTURES_FORM := "res://assets/textures/tree_far_form.webp"

## Counters. `trees`, `batches` and `triangles` (the two levels' own meshes, before any culling) belong to the cells up now and
## `tiles_marked` and `tiles_indexed` are current too; `mask_writes` counts the changes to a tile's mask and `tile_loads` the
## index tasks started.
var stats := {"trees": 0, "batches": 0, "triangles": 0, "tiles_marked": 0, "tiles_indexed": 0, "mask_writes": 0, "tile_loads": 0}

## This map's share of `NEAR_BAND` and `FAR_BAND`, given to `attach()`: under 1 where the woods are too dense to draw crowns
## as far as in the city.
var reach := 1.0

var _cells: Node3D        # the VisualCells this is registered with
var _trees: Node3D        # the map's tree tiles
var _ground: Node         # its Terrain3D, or null
var _grove: Grove         # freed by detach(), or with the map
var _tiles := {}          # tile -> Tile, every tile of the map that has trees
var _index := {}          # tile -> TileJob, finished
var _loading := {}        # tile -> true, while its job runs
var _asked := 0           # rises with every has_cell(), to drop the tile asked for longest ago
var _meshes := []         # [level][group] -> ArrayMesh, empty until the crowns are made
var _making := false
var _crown_materials: Array[ShaderMaterial] = []
var _tile_material: ShaderMaterial


## The tile's own nodes and which of its cells are marked.
class Tile extends RefCounted:
	var nodes: Array[MultiMeshInstance3D] = []
	var files: Array[String] = ["", ""]  # by TreeCrowns.Kind: the buffer the node's MultiMesh was built from
	var rows := PackedInt32Array()       # 16 rows along z of 16 bits along x
	var own: Array[Material] = []        # what the nodes wore before they were marked
	var held := 0                        # cells built or up
	var asked := 0

	func _init() -> void:
		rows.resize(CELLS)


## Sorts one tile's trees by cell, kind and crown on a worker thread. The results are read once the task has been waited for.
class TileJob extends RefCounted:
	var tile: Vector2i
	var files: Array[String]
	## First tree of each group, `cell * GROUPS + kind * VARIANTS + crown`, and one more entry for the end.
	var first := PackedInt32Array()
	## The trees' transforms in that order, as they are in the file.
	var buffer := PackedFloat32Array()
	## Each tree's place in its kind's file.
	var ids := PackedInt32Array()
	## Box round each group's crowns, as six floats a group.
	var boxes := PackedFloat32Array()

	func run() -> void:
		var raw: Array[PackedFloat32Array] = []
		var groups := PackedInt32Array()
		first.resize(CELLS * CELLS * GROUPS + 1)
		boxes.resize(CELLS * CELLS * GROUPS * 6)
		for i in boxes.size():
			boxes[i] = INF if i % 6 < 3 else -INF
		for kind in 2:
			var data := PackedFloat32Array()
			if files[kind] != "":
				data = FileAccess.get_file_as_bytes(files[kind]).to_float32_array()
			raw.append(data)
			for o in range(0, data.size() - STRIDE + 1, STRIDE):
				var foot := Vector3(data[o + 3], data[o + 7], data[o + 11])
				# The cell within the tile as tree_tile.gdshader works it out: the low four bits of the world's cell.
				var cell := (floori(foot.z / VisualCells.CELL_M) & 15) * CELLS + (floori(foot.x / VisualCells.CELL_M) & 15)
				var group := cell * GROUPS + kind * TreeCrowns.VARIANTS + TreeCrowns.crown_of(foot)
				groups.append(group)
				first[group + 1] += 1
				var wide := Vector2(data[o], data[o + 8]).length()  # no crown reaches past its unit circle
				var b := group * 6
				boxes[b] = minf(boxes[b], foot.x - wide)
				boxes[b + 1] = minf(boxes[b + 1], foot.y)
				boxes[b + 2] = minf(boxes[b + 2], foot.z - wide)
				boxes[b + 3] = maxf(boxes[b + 3], foot.x + wide)
				boxes[b + 4] = maxf(boxes[b + 4], foot.y + data[o + 5])
				boxes[b + 5] = maxf(boxes[b + 5], foot.z + wide)
		for g in range(1, first.size()):
			first[g] += first[g - 1]
		var next := first.duplicate()
		var order := PackedInt32Array()  # the tree that goes in each place, counted over both files
		order.resize(groups.size())
		for i in groups.size():
			order[next[groups[i]]] = i
			next[groups[i]] += 1
		@warning_ignore("integer_division")
		var conifers := raw[0].size() / STRIDE
		for i in order:
			var kind := int(i >= conifers)
			var id := i - conifers if kind else i
			ids.append(id)
			buffer.append_array(raw[kind].slice(id * STRIDE, (id + 1) * STRIDE))

	func has(cell: int) -> bool:
		return first[(cell + 1) * GROUPS] > first[cell * GROUPS]

	func box(group: int) -> AABB:
		var b := group * 6
		var lo := Vector3(boxes[b], boxes[b + 1], boxes[b + 2])
		return AABB(lo, Vector3(boxes[b + 3], boxes[b + 4], boxes[b + 5]) - lo)


## Makes the crowns' mesh arrays on a worker thread.
class CrownJob extends RefCounted:
	var arrays := []  # [level][group]

	func run() -> void:
		var crowns := TreeCrowns.new()
		for level in 2:
			var made := []
			for group in GROUPS:
				@warning_ignore("integer_division")
				made.append(crowns.arrays(group / TreeCrowns.VARIANTS, group % TreeCrowns.VARIANTS, level))
			arrays.append(made)


## Holds the crowns that are up and the worker tasks that are running. It leaves the tree before `VisualCells` does, and
## waits for every task as it goes: Godot 4.7.2 crashes on quitting with a task nobody waited for.
class Grove extends Node3D:
	var jobs := {}  # task ID -> job, which the task itself doesn't hold
	var done: Callable

	func _ready() -> void:
		set_process(not jobs.is_empty())

	func _process(_delta: float) -> void:
		for id: int in jobs.keys():
			if WorkerThreadPool.is_task_completed(id):
				_take(id)

	func _exit_tree() -> void:
		for id: int in jobs.keys():
			_take(id)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE:  # freed by itself, in the tree or not: its results have nowhere to go
			for id: int in jobs:
				WorkerThreadPool.wait_for_task_completion(id)
			jobs.clear()  # _exit_tree() comes after this, and a task can be waited for only once

	func start(job: RefCounted) -> void:
		jobs[WorkerThreadPool.add_task(job.run, false, "winter trees")] = job
		set_process(true)

	func _take(id: int) -> void:
		WorkerThreadPool.wait_for_task_completion(id)
		var job: RefCounted = jobs[id]
		jobs.erase(id)
		set_process(not jobs.is_empty())
		if done.is_valid():
			done.call(job)


## Gives every tile of `trees` its look: a card for each tree with the near crowns' picture on it, in place of the low mesh
## the tile was built with. `sea_level` is the height of salt water, for the boats and piles the lidar took for trees.
static func dress(trees: Node3D, sea_level := -1e6) -> void:
	var mat := _tile_look()
	mat.set_shader_parameter("sea_level", sea_level)
	trees.set_meta("sea_level", sea_level)
	var cards: Array[ArrayMesh] = [_card(TreeCrowns.Kind.CONIFER), _card(TreeCrowns.Kind.BROADLEAF)]
	for tile: MultiMeshInstance3D in trees.get_children():
		tile.multimesh.mesh = cards[TreeCrowns.Kind.BROADLEAF if tile.name.begins_with("d_") else TreeCrowns.Kind.CONIFER]
		tile.material_override = mat


static func _tile_look() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = TILE_SHADER
	mat.set_shader_parameter("pictures", load(PICTURES))
	mat.set_shader_parameter("pictures_form", load(PICTURES_FORM))
	return mat


# One square 1 m across for tree_tile.gdshader to turn and stretch, with the kind of tree in its colour. Its box is the
# whole tree's.
static func _card(kind: TreeCrowns.Kind) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, 0.5, 0), Vector3(0.5, 0.5, 0), Vector3(-0.5, -0.5, 0), Vector3(0.5, -0.5, 0)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)])
	var paint := Color(1.0 if kind == TreeCrowns.Kind.BROADLEAF else 0.0, 0.0, 0.0)
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([paint, paint, paint, paint])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 2, 1, 3])
	var card := ArrayMesh.new()
	card.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	card.custom_aabb = AABB(Vector3(-1.0, 0.0, -1.0), Vector3(2.0, 1.0, 2.0))
	return card


## Registers the trees of `trees` (the map's `t_<i>_<j>` and `d_<i>_<j>` tiles) with `cells`, and returns the provider, or
## null if the tiles don't lie on the cells' grid. `origin_xz` is the north-west corner the tiles' names count from.
## `at_reach` sets `reach`.
static func attach(cells: Node3D, trees: Node3D, origin_xz: Vector2, at_reach := 1.0) -> VisualCells.Provider:
	var corner := (origin_xz - VisualCells.ORIGIN_XZ) / VisualCells.TILE_M
	if corner != corner.round():
		push_warning("winter trees: tiles from %s don't lie on the cells' grid, so the near crowns stay off" % origin_xz)
		return null
	var provider: VisualCells.Provider = load("res://scripts/winter_trees.gd").new()
	provider._set_up(cells, trees, Vector2i(corner))
	for mat: ShaderMaterial in provider._crown_materials + [provider._tile_material]:
		mat.set_shader_parameter("sea_level", trees.get_meta("sea_level", -1e6))
	provider._set_reach(at_reach)
	if not cells.add_provider(ID, provider):
		provider._grove.free()
		return null
	cells.add_child(provider._grove)
	provider._follow()
	trees.visibility_changed.connect(provider._follow)
	return provider


## Takes the near crowns down for good and gives every tile its own look back, waiting for the tasks still running. Nothing
## is left of them when it returns, so `attach()` can follow at once. The V3 study does it before it plants its own.
static func detach(cells: Node3D) -> void:
	var provider: VisualCells.Provider = cells.provider(ID)
	if provider == null:
		return
	cells.remove_provider(ID)
	if is_instance_valid(provider._trees):
		provider._trees.visibility_changed.disconnect(provider._follow)
	provider._grove.free()


## The share of a tree's pixels that the detailed crown, the middle crown and the tile's own mesh draw, `distance` metres from
## the camera to its foot, in a cell that is `up` or not, on a map with `at_reach`. They add up to 1. The shaders have the
## same sum.
static func shares(distance: float, up: bool, at_reach := 1.0) -> Vector3:
	if not up:
		return Vector3(0.0, 0.0, 1.0)
	var past_near := smoothstep(NEAR_BAND.x * at_reach, NEAR_BAND.y * at_reach, distance)
	var past_far := smoothstep(FAR_BAND.x * at_reach, FAR_BAND.y * at_reach, distance)
	return Vector3(1.0 - past_near, past_near - past_far, past_far)


func _init() -> void:
	for level in 2:
		var mat := _material(CROWN_SHADER)
		mat.set_shader_parameter("sprays", SPRAYS)
		mat.set_shader_parameter("sprays_form", SPRAYS_FORM)
		_crown_materials.append(mat)
	_crown_materials[TreeCrowns.Level.MIDDLE].set_shader_parameter("middle", true)
	_tile_material = _tile_look()


func _material(shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat


# The bands and the distances the cells come and go at, which keep their lead over the far band.
func _set_reach(to: float) -> void:
	reach = to
	load_m = FAR_BAND.y * to + LOAD_M - FAR_BAND.y
	unload_m = load_m + UNLOAD_M - LOAD_M
	for mat: ShaderMaterial in _crown_materials + [_tile_material]:
		mat.set_shader_parameter("near_band", NEAR_BAND * to)
		mat.set_shader_parameter("far_band", FAR_BAND * to)


func _set_up(cells: Node3D, trees: Node3D, corner: Vector2i) -> void:
	_cells = cells
	_trees = trees
	_ground = trees.get_parent().get_node_or_null("Terrain3D") if trees.get_parent() else null
	_grove = Grove.new()
	_grove.name = NODE
	_grove.done = _on_job
	for node in trees.get_children():
		var at := String(node.name).split("_")  # t_<i>_<j> or d_<i>_<j> (tools/build_scene.gd, build_resort_scene.gd)
		if at.size() != 3 or not at[0] in ["t", "d"] or not node is MultiMeshInstance3D:
			continue
		var file := String(node.multimesh.resource_path).get_basename() + ".bin"
		if not node.multimesh.resource_path.begins_with("res://"):
			continue  # a MultiMesh made at run time has no file to index, so its tile keeps its own look
		var key := Vector2i(int(at[1]), int(at[2])) + corner
		if not _tiles.has(key):
			_tiles[key] = Tile.new()
		_tiles[key].nodes.append(node)
		_tiles[key].files[TreeCrowns.Kind.CONIFER if at[0] == "t" else TreeCrowns.Kind.BROADLEAF] = file


# A capture that hides the map's trees hides these too.
func _follow() -> void:
	if is_instance_valid(_grove):
		_grove.visible = _trees.visible


func has_cell(cell: Vector2i) -> bool:
	var key := VisualCells.tile_of(cell)
	var tile: Tile = _tiles.get(key)
	if tile == null:
		return false
	_asked += 1
	tile.asked = _asked
	if not _making:
		_making = true
		_grove.start(CrownJob.new())
	var index: TileJob = _index.get(key)
	if index == null:
		if not _loading.has(key):
			_loading[key] = true
			stats.tile_loads += 1
			var job := TileJob.new()
			job.tile = key
			job.files = tile.files
			_grove.start(job)
		return false
	return not _meshes.is_empty() and index.has(_place(cell))


## The stable IDs of the trees of `cell` whose tile is indexed: for each, its kind, its place in that kind's tile file, its
## crown and its transform. For tests and for whatever needs to know which tree is which.
func trees_in(cell: Vector2i) -> Array:
	var out := []
	var index: TileJob = _index.get(VisualCells.tile_of(cell))
	if index == null:
		return out
	for group in GROUPS:
		var g := _place(cell) * GROUPS + group
		for i in range(index.first[g], index.first[g + 1]):
			@warning_ignore("integer_division")
			out.append({"kind": group / TreeCrowns.VARIANTS, "id": index.ids[i], "crown": group % TreeCrowns.VARIANTS,
					"transform": index.buffer.slice(i * STRIDE, (i + 1) * STRIDE)})
	return out


## True if `cell` is marked in its tile, so that the tile leaves its trees out inside FAR_BAND.
func is_marked(cell: Vector2i) -> bool:
	var tile: Tile = _tiles.get(VisualCells.tile_of(cell))
	return tile != null and tile.rows[cell.y & 15] >> (cell.x & 15) & 1 == 1


## The cell's crowns, made here and now from the tile's index: at most 51 trees in Seattle and 79 at the ski areas, so
## there is no task to wait for.
func build(ticket: VisualCells.Ticket) -> void:
	var key := VisualCells.tile_of(ticket.cell)
	var index: TileJob = _index.get(key)
	if index == null or _meshes.is_empty():
		ticket.finish()  # the index was dropped since the plan; the next plan asks for it again
		return
	_tiles[key].held += 1
	var stand := Node3D.new()
	stand.name = "cell_%d_%d" % [ticket.cell.x, ticket.cell.y]
	var trees := 0
	var triangles := 0
	for group in GROUPS:
		var g := _place(ticket.cell) * GROUPS + group
		var count := index.first[g + 1] - index.first[g]
		if count == 0:
			continue
		trees += count
		var box := index.box(g)
		var buffer := PackedFloat32Array()
		for i in range(index.first[g], index.first[g + 1]):
			var row := index.buffer.slice(i * STRIDE, (i + 1) * STRIDE)
			buffer.append_array(row)
			buffer.append_array(_ground_at(Vector3(row[3], row[7], row[11])))
		for level in 2:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = _meshes[level][group]
			mm.instance_count = count
			mm.buffer = buffer
			var node := MultiMeshInstance3D.new()
			node.name = "%s_%d" % ["detailed" if level == TreeCrowns.Level.DETAILED else "middle", group]
			node.multimesh = mm
			node.material_override = _crown_materials[level]
			node.custom_aabb = box
			# Past its band every tree of the node is a point, so the node goes too. The renderer measures to the centre of the
			# box, which is round these trees alone, so a batch goes as its own last tree does.
			var band := NEAR_BAND if level == TreeCrowns.Level.DETAILED else FAR_BAND
			node.visibility_range_end = band.y * reach + box.size.length() * 0.5
			# The middle crown casts the shadow of both levels, at a third of the detailed conifer's triangles.
			if level == TreeCrowns.Level.DETAILED:
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			stand.add_child(node)
			triangles += count * _triangles(level, group)
	stand.set_meta("trees", trees)
	stand.set_meta("triangles", triangles)
	ticket.finish(stand, trees * CROWN_STRIDE * 4 * 2)  # each level has its own copy of the transforms, in floats


# How far (m) the ground stands over a tree's foot, which the pipeline sets at the lowest ground round it, and lower; then how much
# the ground rises in a metre east and in one south.
func _ground_at(foot: Vector3) -> PackedFloat32Array:
	if not is_instance_valid(_ground):
		return [0.0, 0.0, 0.0, 0.0]
	var high := func(x: float, z: float) -> float: return _ground.data.get_height(foot + Vector3(x, 0.0, z))
	var out := PackedFloat32Array([clampf(high.call(0.0, 0.0) - foot.y, 0.0, MOST_BURIED_M)])
	for across: float in [high.call(0.5, 0.0) - high.call(-0.5, 0.0), high.call(0.0, 0.5) - high.call(0.0, -0.5), 0.0]:
		out.append(clampf(across, -STEEPEST, STEEPEST))
	return out if is_finite(out[0] + out[1] + out[2]) else PackedFloat32Array([0.0, 0.0, 0.0, 0.0])


## Nothing to stop: a build has answered by the time it returns.
func cancel(_ticket: VisualCells.Ticket) -> bool:
	return true


func activate(cell: Vector2i, stand: Variant) -> void:
	_grove.add_child(stand)
	_mark(cell, true)
	_count(stand, 1)


func evict(cell: Vector2i, stand: Variant) -> void:
	_mark(cell, false)
	_count(stand, -1)
	discard(cell, stand)


## Frees the crowns at once. They hang from the grove, under `VisualCells`, so that is safe as the map leaves the tree too.
func discard(cell: Vector2i, stand: Variant) -> void:
	_tiles[VisualCells.tile_of(cell)].held -= 1
	if is_instance_valid(stand):
		stand.free()


func _count(stand: Node3D, by: int) -> void:
	stats.trees += by * int(stand.get_meta("trees"))
	stats.triangles += by * int(stand.get_meta("triangles"))
	stats.batches += by * stand.get_child_count()


# Writes one cell's bit, and puts the tile's shader on with the first mark and its own material back with the last.
func _mark(cell: Vector2i, on: bool) -> void:
	var tile: Tile = _tiles[VisualCells.tile_of(cell)]
	var row := cell.y & 15
	var bit := 1 << (cell.x & 15)
	var was := tile.rows.count(0) < CELLS
	tile.rows[row] = tile.rows[row] | bit if on else tile.rows[row] & ~bit
	var marked := tile.rows.count(0) < CELLS
	stats.mask_writes += 1
	stats.tiles_marked += int(marked) - int(was)
	if marked and not was:
		tile.own.assign(tile.nodes.map(func(n: Variant) -> Material: return n.material_override if is_instance_valid(n) else null))
	var four := row & ~3
	var value := Vector4i(tile.rows[four], tile.rows[four + 1], tile.rows[four + 2], tile.rows[four + 3])
	for i in tile.nodes.size():
		if not is_instance_valid(tile.nodes[i]):
			continue  # the map is being freed
		tile.nodes[i].set_instance_shader_parameter(&"rows_%d" % (row >> 2), value)
		if marked != was:
			tile.nodes[i].material_override = _tile_material if marked else tile.own[i]


func _on_job(job: RefCounted) -> void:
	if job is CrownJob:
		for level: Array in job.arrays:
			var made := []
			for arrays: Array in level:
				var mesh := ArrayMesh.new()
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				made.append(mesh)
			_meshes.append(made)
	else:
		_loading.erase(job.tile)
		_index[job.tile] = job
		_forget()
		stats.tiles_indexed = _index.size()
	if is_instance_valid(_cells):
		_cells.request_replan()


# Drops the indexes asked for longest ago, down to MAX_TILES, but never one whose cells are up.
func _forget() -> void:
	while _index.size() > MAX_TILES:
		var oldest: Variant = null
		for key: Vector2i in _index:
			if _tiles[key].held == 0 and (oldest == null or _tiles[key].asked < _tiles[oldest].asked):
				oldest = key
		if oldest == null:
			return
		_index.erase(oldest)


# The cell's place in its tile, row by row from the tile's north-west corner.
static func _place(cell: Vector2i) -> int:
	return (cell.y & 15) * CELLS + (cell.x & 15)


func _triangles(level: int, group: int) -> int:
	@warning_ignore("integer_division")
	return _meshes[level][group].surface_get_array_index_len(0) / 3
