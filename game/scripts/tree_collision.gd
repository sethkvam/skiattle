extends Node3D
## Trunk and bough collision for the lidar trees, streamed around the active camera (or `target`).
##
## The map has ~895k trees, far too many colliders to build at load. This node keeps
## PhysicsServer3D bodies only for the 64 m cells within `radius` of the target and frees them
## once they fall `cell_m` behind that. Each cell is one kinematic body, asleep and never moved (_build_cell()
## says why it isn't static), holding a cylinder shape per
## trunk and per small conifer's boughs; shapes are shared between colliders of the same (rounded)
## size. Ray and shape queries that hit one report this node as the collider.
##
## Data (pipeline/treekit.py, pipeline/boughs.py): one file per 1024 m tile, `<data_dir>/col_<i>_<j>.bin`:
## 257 int32 cell offsets (16 x 16 cells of 64 m, row-major from the tile's north-west corner; cell c
## holds records off[c] .. off[c + 1]), then float32 [x, y_base, z, radius, height] per trunk (Godot m);
## and `bough_<i>_<j>.bin` in the same layout, where a tile has conifers under 6 m.
## Exported builds need "trees/*.bin" in the export preset's non-resource include filter.

@export var data_dir := "res://assets/trees"
## Godot x, z of the north-west corner of tile (0, 0) (manifest trees.collision.origin_xz).
@export var origin_xz := Vector2.ZERO
@export var tile_m := 1024.0
@export var cell_m := 64.0
## Cells nearer than this to the target get colliders.
@export var radius := 192.0
## Cells built per physics frame; a teleport fills in over a few frames, nearest cells first.
@export var max_cells_per_frame := 8
## Re-plan the wanted cells after the target moved this far.
@export var replan_m := 8.0
@export_flags_3d_physics var collision_layer := 1
## The node the colliders follow; the viewport's current camera when empty.
@export var target: Node3D
## Off, cells get their trunks alone: tools/test_tree_collision.gd times the difference.
var boughs := true

## Counters for profiling: cells, trunks and boughs live now, and the cost of the last and worst update.
var stats := {"cells": 0, "trunks": 0, "boughs": 0, "tile_loads": 0, "last_update_usec": 0, "max_update_usec": 0,
		"built_cells": 0, "freed_cells": 0}

var _cpt := 16                  # cells per tile side
var _tiles := {}                # Vector2i tile -> [PackedInt32Array offsets, PackedFloat32Array records] or null
var _bough_tiles := {}          # the same, of the boughs
var _bodies := {}               # Vector2i global cell -> body RID (an invalid RID for an empty cell)
var _cell_boughs := {}          # Vector2i global cell with a body -> boughs among its shapes
var _shapes := {}               # Vector2i(radius in 5 cm, height in 0.5 m) -> cylinder shape RID
var _queue: Array[Vector2i] = []
var _wanted := {}
var _planned_at := Vector2(INF, INF)


func _ready() -> void:
	_cpt = int(round(tile_m / cell_m))


func _physics_process(_delta: float) -> void:
	update()


func _exit_tree() -> void:
	clear()


## Follows the target: re-plans the wanted cells when it has moved, then builds up to
## max_cells_per_frame of the missing ones (nearest first). Called every physics frame.
func update() -> void:
	var t: Node3D = target if target else get_viewport().get_camera_3d()
	if t == null:
		return
	var t0 := Time.get_ticks_usec()
	var p := Vector2(t.global_position.x, t.global_position.z)
	if p.distance_to(_planned_at) > replan_m:
		_plan(p)
	var built := 0
	while built < max_cells_per_frame and not _queue.is_empty():
		var c: Vector2i = _queue.pop_front()
		if _wanted.has(c) and not _bodies.has(c):
			_build_cell(c)
			built += 1
	stats.last_update_usec = Time.get_ticks_usec() - t0
	stats.max_update_usec = max(stats.max_update_usec, stats.last_update_usec)


## Builds every wanted cell now (no per-frame limit), e.g. right after spawning the player.
func fill_now() -> void:
	var t: Node3D = target if target else get_viewport().get_camera_3d()
	if t == null:
		return
	_plan(Vector2(t.global_position.x, t.global_position.z))
	while not _queue.is_empty():
		var c: Vector2i = _queue.pop_front()
		if not _bodies.has(c):
			_build_cell(c)


## The trunks within r m of p (Godot x, z), read from the tiles without building a collider, for what plans
## ahead of the rider: [Vector3(x, z, radius)].
func trunks_near(p: Vector2, r: float) -> Array:
	var out := []
	var lo := Vector2i(floori((p.x - r - origin_xz.x) / cell_m), floori((p.y - r - origin_xz.y) / cell_m))
	var hi := Vector2i(floori((p.x + r - origin_xz.x) / cell_m), floori((p.y + r - origin_xz.y) / cell_m))
	for cz in range(lo.y, hi.y + 1):
		for cx in range(lo.x, hi.x + 1):
			var t := Vector2i(floori(float(cx) / _cpt), floori(float(cz) / _cpt))
			var d = _tile(t, _tiles, "col")
			if d == null:
				continue
			var ci := (cz - t.y * _cpt) * _cpt + (cx - t.x * _cpt)
			for k in range(d[0][ci], d[0][ci + 1]):
				var q := Vector2(d[1][k * 5], d[1][k * 5 + 2])
				if q.distance_to(p) <= r:
					out.append(Vector3(q.x, q.y, d[1][k * 5 + 3]))
	return out


## Frees every body and shape.
func clear() -> void:
	for c in _bodies:
		if _bodies[c].is_valid():
			PhysicsServer3D.free_rid(_bodies[c])
	_bodies.clear()
	for k in _shapes:
		PhysicsServer3D.free_rid(_shapes[k])
	_shapes.clear()
	_tiles.clear()
	_bough_tiles.clear()
	_cell_boughs.clear()
	_queue.clear()
	_wanted.clear()
	_planned_at = Vector2(INF, INF)
	stats.cells = 0
	stats.trunks = 0
	stats.boughs = 0


func _cell_distance(c: Vector2i, p: Vector2) -> float:
	var x0 := origin_xz.x + c.x * cell_m
	var z0 := origin_xz.y + c.y * cell_m
	var dx: float = max(max(x0 - p.x, p.x - (x0 + cell_m)), 0.0)
	var dz: float = max(max(z0 - p.y, p.y - (z0 + cell_m)), 0.0)
	return sqrt(dx * dx + dz * dz)


func _plan(p: Vector2) -> void:
	_planned_at = p
	var lo := Vector2i(floori((p.x - radius - origin_xz.x) / cell_m), floori((p.y - radius - origin_xz.y) / cell_m))
	var hi := Vector2i(floori((p.x + radius - origin_xz.x) / cell_m), floori((p.y + radius - origin_xz.y) / cell_m))
	_wanted.clear()
	var todo: Array = []
	for cz in range(lo.y, hi.y + 1):
		for cx in range(lo.x, hi.x + 1):
			var c := Vector2i(cx, cz)
			var d := _cell_distance(c, p)
			if d < radius:
				_wanted[c] = true
				if not _bodies.has(c):
					todo.append([d, c])
	todo.sort_custom(func(a, b): return a[0] < b[0])
	_queue.clear()
	for q in todo:
		_queue.append(q[1])
	# Free cells that fell behind, and tiles no wanted cell needs.
	var drop: Array[Vector2i] = []
	for c in _bodies:
		if _cell_distance(c, p) > radius + cell_m:
			drop.append(c)
	for c in drop:
		if _bodies[c].is_valid():
			var b: int = _cell_boughs.get(c, 0)
			stats.cells -= 1
			stats.trunks -= PhysicsServer3D.body_get_shape_count(_bodies[c]) - b
			stats.boughs -= b
			PhysicsServer3D.free_rid(_bodies[c])
		_bodies.erase(c)
		_cell_boughs.erase(c)
		stats.freed_cells += 1
	var tile_lo := Vector2i(floori(float(lo.x - 1) / _cpt), floori(float(lo.y - 1) / _cpt))
	var tile_hi := Vector2i(floori(float(hi.x + 1) / _cpt), floori(float(hi.y + 1) / _cpt))
	for tiles: Dictionary in [_tiles, _bough_tiles]:
		for t in tiles.keys():
			if t.x < tile_lo.x or t.x > tile_hi.x or t.y < tile_lo.y or t.y > tile_hi.y:
				tiles.erase(t)


func _tile(t: Vector2i, tiles: Dictionary, stem: String):
	if tiles.has(t):
		return tiles[t]
	var d = null
	var path := "%s/%s_%d_%d.bin" % [data_dir, stem, t.x, t.y]
	if t.x >= 0 and t.y >= 0 and FileAccess.file_exists(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		var head := (_cpt * _cpt + 1) * 4
		d = [bytes.slice(0, head).to_int32_array(), bytes.slice(head).to_float32_array()]
		stats.tile_loads += 1
	tiles[t] = d
	return d


func _shape(r: float, h: float) -> Array:
	var key := Vector2i(maxi(1, roundi(r * 20.0)), maxi(1, roundi(h * 2.0)))
	if not _shapes.has(key):
		var s := PhysicsServer3D.cylinder_shape_create()
		PhysicsServer3D.shape_set_data(s, {"radius": key.x / 20.0, "height": key.y / 2.0})
		_shapes[key] = s
	return [_shapes[key], key.y / 2.0]


func _build_cell(c: Vector2i) -> void:
	var t := Vector2i(floori(float(c.x) / _cpt), floori(float(c.y) / _cpt))
	var ci := (c.y - t.y * _cpt) * _cpt + (c.x - t.x * _cpt)
	var d = _tile(t, _tiles, "col")
	var dg = _tile(t, _bough_tiles, "bough") if boughs else null
	var n_trunks: int = d[0][ci + 1] - d[0][ci] if d != null else 0
	var n_boughs: int = dg[0][ci + 1] - dg[0][ci] if dg != null else 0
	_bodies[c] = RID()
	if n_trunks + n_boughs == 0:
		return
	var body := PhysicsServer3D.body_create()
	# Kinematic, though nothing moves it, so the ground always comes first (task T6). Godot's motion recovery
	# pushes a body out of each contact in the order its query meets them, and the push from one changes the
	# depth it reads at the next. Jolt meets them layer by layer, static before kinematic, and within a layer in
	# an order that follows each body's history: which cells were built and freed, and where Terrain3D's
	# collision has been. As static bodies the cells shared a layer with the ground, so a rider leaning on a
	# trunk beside a slope moved by up to millimetres by what rode before it.
	PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_KINEMATIC)
	PhysicsServer3D.body_set_collision_layer(body, collision_layer)
	PhysicsServer3D.body_set_collision_mask(body, 0)
	PhysicsServer3D.body_attach_object_instance_id(body, get_instance_id())
	if n_trunks > 0:
		_add_cylinders(body, d, ci)
	if n_boughs > 0:
		_add_cylinders(body, dg, ci)
	# Asleep before it enters the space, after the mode and the shapes, which each wake it: awake, Jolt steps a
	# kinematic body for half a second before it sleeps, about 0.15 ms a frame while the cells stream in.
	PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_SLEEPING, true)
	PhysicsServer3D.body_set_space(body, get_world_3d().space)
	_bodies[c] = body
	_cell_boughs[c] = n_boughs
	stats.cells += 1
	stats.trunks += n_trunks
	stats.boughs += n_boughs
	stats.built_cells += 1


func _add_cylinders(body: RID, d: Array, ci: int) -> void:
	var off: PackedInt32Array = d[0]
	var rec: PackedFloat32Array = d[1]
	for k in range(off[ci], off[ci + 1]):
		var o := k * 5
		var sh := _shape(rec[o + 3], rec[o + 4])
		PhysicsServer3D.body_add_shape(body, sh[0],
				Transform3D(Basis.IDENTITY, Vector3(rec[o], rec[o + 1] + sh[1] * 0.5, rec[o + 2])))
