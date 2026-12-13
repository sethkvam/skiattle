# Headless check of the streamed winter trees (scripts/winter_trees.gd, task V13) on the city's own tree tiles:
#   - real tiles sorted by cell: every transform of the file once, in its cell, with its own ID and crown, and empty cells;
#   - the three levels: their shares of a tree add up to one at every distance, with the swap past the reach of a late cell;
#     and the detailed crowns against the V3 study's own (v3/forest.gd), vertex for vertex;
#   - Seattle at Interlaken, Kinnear Park, First Hill's street trees, woods off every course and open water: each tree
#     within 300 m drawn by exactly one owner, counted from the nodes themselves, and the batches within their bound;
#   - the distant trees up until the crowns that replace them are, on every update of a ride through Interlaken and back,
#     three times: no cell swapped where its trees are near enough to change, no MultiMesh written, only changed tiles' masks
#     written, none by a still camera, and the same counts after each loop;
#   - Low, Medium, switching off and detach(), with tasks running and without: the tiles wear their own materials again and no
#     crown is left;
#   - TreeCollision the same with the crowns up and without them;
#   - the map leaving with tasks running, at once and after 1 to 8 updates, and the process quitting with tasks running.
# Headless parses the shaders but draws nothing: look at the trees on a display after changing a shader or a crown.
#   godot --headless --path game --script res://tools/test_winter_trees.gd
extends SceneTree

const VisualCells = preload("res://scripts/visual_cells.gd")
const WinterTrees = preload("res://scripts/winter_trees.gd")
const TreeCrowns = preload("res://scripts/tree_crowns.gd")
const Forest = preload("res://v3/forest.gd")
const SettingsScript = preload("res://scripts/settings.gd")
const Scratch = preload("res://tools/scratch.gd")

const DT := 1.0 / 60.0
const CORNER := Vector2(-10240, -16384)  # where the tiles' names count from
const REACH_M := 300.0  # how far round the camera each tree's owner is counted: past unload_m and a crown
const LAPS_MPS := [40.0, 25.0, 25.0]
## Places to stand, in world x and z.
const PLACES := {
	"Interlaken": Vector2(1798, -4283),
	"Kinnear Park": Vector2(-2646, -3713),
	"First Hill's street trees": Vector2(810, -1255),
	"woods off the courses": Vector2(6816, -12384),
}
const WATER := Vector2(-5200, -1500)  # Elliott Bay
## Bounds a place has to stay under: cells up, batches in them, and batches near enough to draw, before the frustum.
const MAX_STANDS := 80
const MAX_BATCHES_A_CELL := 2 * WinterTrees.GROUPS
const MAX_IN_REACH := 360

var _ok := true
var _city: Node3D
var _cells: Node3D
var _trees: Node3D
var _provider: VisualCells.Provider
var _probe: Node3D
var _late := 0      # cells swapped with the camera near enough to see it
var _broken := {}   # rule -> times broken


## Counts the errors the engine prints while it listens.
class Errors extends Logger:
	var count := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _editor_notify: bool,
			error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		count += int(error_type != ERROR_TYPE_WARNING)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if OS.get_environment(VisualCells.ENV) != "":
		print("RESULT: FAIL (%s is set, and this test checks the modes it overrides)" % VisualCells.ENV)
		quit(1)
		return
	var t0 := Time.get_ticks_msec()
	_levels()
	_index()
	_leaving()
	var settings := get_root().get_node("Settings")
	settings.path = Scratch.saves().path_join("settings.json")  # so nothing here saves over the player's own
	settings.values = SettingsScript.preset_values("high")
	_city = load("res://seattle.tscn").instantiate()
	get_root().add_child(_city)
	_cells = _city.get_node(VisualCells.NODE)
	_cells.get_node("StreetDetail").stood_down = true  # the cells' counts below are the trees' alone
	_trees = _city.get_node("Trees")
	_provider = _cells.provider(WinterTrees.ID)
	_probe = Node3D.new()
	_city.add_child(_probe)
	_cells.target = _probe
	print("Seattle loaded in %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	_tiles_known()
	var own := _look()
	_places()
	_ride(own)
	_collision()
	_presets(settings, own)
	_detach(own)
	# Quit with the index and the crowns still being made: a task nobody waits for crashes Godot here, and the exit code says so.
	_provider = WinterTrees.attach(_cells, _trees, CORNER)
	_go(PLACES["woods off the courses"])
	_cells.update(DT)
	_check("quitting with %d tasks running" % _grove().jobs.size(), _grove().jobs.size() >= 2)
	print("RESULT: %s in %.1f s" % ["PASS" if _ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if _ok else 1)


func _check(what: String, good: bool) -> bool:
	print("%s -> %s" % [what, "PASS" if good else "FAIL"])
	_ok = _ok and good
	return good


func _grove() -> Node3D:
	return _provider._grove


func _levels() -> void:
	var worst := 0.0
	var single := true
	var falls := true
	var last := Vector3(1, 0, 0)
	for i in 4000:
		var d := i * 0.1
		var s := WinterTrees.shares(d, true)
		worst = maxf(worst, absf(s.x + s.y + s.z - 1.0))
		falls = falls and s.x <= last.x and s.z >= last.z
		last = s
		var changing := (d > WinterTrees.NEAR_BAND.x and d < WinterTrees.NEAR_BAND.y) or (d > WinterTrees.FAR_BAND.x and d < WinterTrees.FAR_BAND.y)
		if not changing:
			single = single and s.max_axis_index() >= 0 and is_equal_approx(s[s.max_axis_index()], 1.0)
	var cells := VisualCells.new()
	_check("the levels' shares add up to one tree to 400 m (%.7f off), one level alone outside the bands; a cell not up is all the tile's; load_m %.0f is past the far band %.0f by more than a plan's %.0f m"
			% [worst, WinterTrees.LOAD_M, WinterTrees.FAR_BAND.y, cells.replan_m],
			worst < 1e-6 and single and falls and WinterTrees.shares(10.0, false) == Vector3(0, 0, 1)
			and WinterTrees.LOAD_M > WinterTrees.FAR_BAND.y + cells.replan_m)
	cells.free()

	var crowns := TreeCrowns.new()
	var counts := []
	var wide := 0.0
	var same := true
	for level in 2:
		for group in WinterTrees.GROUPS:
			var kind := group / TreeCrowns.VARIANTS
			var a := crowns.arrays(kind, group % TreeCrowns.VARIANTS, level)
			same = same and a[Mesh.ARRAY_VERTEX] == crowns.arrays(kind, group % TreeCrowns.VARIANTS, level)[Mesh.ARRAY_VERTEX]
			counts.append(a[Mesh.ARRAY_INDEX].size() / 3)
			for p: Vector3 in a[Mesh.ARRAY_VERTEX]:
				wide = maxf(wide, maxf(Vector2(p.x, p.z).length(), maxf(p.y, 1.0 - p.y)))
	_check("crowns, conifers then broadleaves: detailed %s and middle %s triangles; all inside the unit tree (%.3f)"
			% [counts.slice(0, 6), counts.slice(6), wide],
			same and wide <= 1.0001 and counts.slice(6).all(func(n: int) -> bool: return n >= 300 and n <= 500))
	var study := Forest.new()
	var unlike := []
	for group in WinterTrees.GROUPS:
		var kind := group / TreeCrowns.VARIANTS
		var crown := group % TreeCrowns.VARIANTS
		var ours := ArrayMesh.new()  # through a mesh, which stores colours and normals in fewer bits
		ours.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, crowns.arrays(kind, crown, TreeCrowns.Level.DETAILED))
		var a := ours.surface_get_arrays(0)
		var b := study._crown(kind == TreeCrowns.Kind.CONIFER, crown).surface_get_arrays(0)
		for what in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_INDEX]:
			if a[what].is_empty() or a[what] != b[what]:
				unlike.append([group, what])
	_check("the detailed crowns are the V3 study's: the same vertices, normals, colours and triangles (unlike: %s)" % [unlike], unlike.is_empty())
	for shader: Shader in [WinterTrees.CROWN_SHADER, WinterTrees.TILE_SHADER]:
		var named: Array = shader.get_shader_uniform_list().map(func(u: Dictionary) -> String: return u.name)
		_check("%s parses" % shader.resource_path.get_file(), "near_band" in named and "far_band" in named)


## Every tile a place here touches and the fullest one, then that one with one kind's file missing and with neither.
func _index() -> void:
	var names := {}
	for place: Vector2 in PLACES.values():
		names[Vector2i(((place - CORNER) / 1024.0).floor())] = true
	var fullest := Vector2i.ZERO
	var most := 0
	for file in DirAccess.get_files_at("res://assets/trees"):
		if not file.ends_with(".bin") or not file[0] in ["t", "d"]:
			continue
		var at := file.get_basename().split("_")
		var tile := Vector2i(int(at[1]), int(at[2]))
		var size := FileAccess.get_size("res://assets/trees/" + file)
		if size > most:
			most = size
			fullest = tile
	names[fullest] = true
	var sets := []  # [tile, which kinds' files to give it]
	for tile: Vector2i in names:
		sets.append([tile, "td"])
	for kinds in ["t", "d", ""]:
		sets.append([fullest, kinds])
	var trees := 0
	var wrong := 0
	var empty := 0
	var worst := 0
	for which: Array in sets:
		var tile: Vector2i = which[0]
		var job := WinterTrees.TileJob.new()
		var raw: Array[PackedFloat32Array] = []
		var files: Array[String] = ["", ""]
		for kind in 2:
			var file := _file("td"[kind], tile)
			files[kind] = file if "td"[kind] in which[1] and FileAccess.file_exists(file) else ""
			raw.append(FileAccess.get_file_as_bytes(file).to_float32_array() if files[kind] != "" else PackedFloat32Array())
			# The file is what the tile's MultiMesh was built from.
			if files[kind] != "" and load(file.get_basename() + ".res").buffer != raw[kind]:
				wrong += 1
		job.files = files
		var t := Time.get_ticks_usec()
		job.run()
		worst = maxi(worst, Time.get_ticks_usec() - t)
		var seen := {}
		for cell in 256:
			empty += int(not job.has(cell))
			for group in WinterTrees.GROUPS:
				for i in range(job.first[cell * WinterTrees.GROUPS + group], job.first[cell * WinterTrees.GROUPS + group + 1]):
					var kind := group / TreeCrowns.VARIANTS
					var id := job.ids[i]
					var row := job.buffer.slice(i * 12, i * 12 + 12)
					var foot := Vector3(row[3], row[7], row[11])
					var at := Vector2i(((Vector2(foot.x, foot.z) - CORNER - Vector2(tile) * 1024.0) / 64.0).floor())
					wrong += int(seen.has(Vector2i(kind, id)) or row != raw[kind].slice(id * 12, id * 12 + 12)
							or at != Vector2i(cell % 16, cell / 16) or posmod(hash(foot), 3) != group % TreeCrowns.VARIANTS
							or not job.box(cell * WinterTrees.GROUPS + group).grow(0.01).encloses(_round(row)))
					seen[Vector2i(kind, id)] = true
		trees += seen.size()
		wrong += int(seen.size() != (raw[0].size() + raw[1].size()) / 12 or job.first[-1] != seen.size())
	_check("%d tiles sorted by cell, and the fullest again with one kind and with none: %d trees, each once, in its cell, as the file and the tile's MultiMesh have it; %d empty cells; %d wrong; %.1f ms for the slowest, on a worker in play"
			% [names.size(), trees, empty, wrong, worst / 1000.0], wrong == 0 and empty > 256 and trees > 5000)


## The box round one tree of a tile's file: its foot, its height and its crown's unit circle.
func _round(row: PackedFloat32Array) -> AABB:
	var wide := Vector3(row[0], 0.0, row[8]).length()
	return AABB(Vector3(row[3] - wide, row[7], row[11] - wide), Vector3(2.0 * wide, row[5], 2.0 * wide))


func _file(prefix: String, tile: Vector2i) -> String:
	return "res://assets/trees/%s_%d_%d.bin" % [prefix, tile.x, tile.y]


## A small map of the tiles round Interlaken that leaves the tree while the crowns and the indexes are being made.
func _leaving() -> void:
	var at: Vector2 = PLACES["Interlaken"]
	var middle := Vector2i(((at - CORNER) / 1024.0).floor())
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var caught := 0
	var left := 0
	var unlike := 0
	var longest := 0
	for updates in [0, 1, 2, 3, 5, 8]:
		for slow in [false, true]:
			var world := Node3D.new()
			get_root().add_child(world)
			var trees := Node3D.new()
			world.add_child(trees)
			var mine := StandardMaterial3D.new()
			var nodes: Array[MultiMeshInstance3D] = []
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					for prefix in ["t", "d"]:
						var tile := middle + Vector2i(dx, dz)
						if FileAccess.file_exists(_file(prefix, tile)):
							var node := MultiMeshInstance3D.new()
							node.name = "%s_%d_%d" % [prefix, tile.x, tile.y]
							node.multimesh = load(_file(prefix, tile).get_basename() + ".res")
							node.material_override = mine
							trees.add_child(node)
							nodes.append(node)
			var cells: Node3D = VisualCells.attach(world)
			cells.set_mode(VisualCells.Mode.ON)
			var probe := Node3D.new()
			world.add_child(probe)
			probe.position = Vector3(at.x, 200.0, at.y)
			cells.target = probe
			var provider := WinterTrees.attach(cells, trees, CORNER)
			var grove: Node3D = provider._grove
			cells.update(DT)
			for i in updates:
				if slow:  # let the tasks end, so that cells are up as the map goes
					OS.delay_msec(20)
				grove._process(DT)
				cells.update(DT)
			var jobs: Array = grove.jobs.values()
			caught += int(not jobs.is_empty())
			var t := Time.get_ticks_usec()
			get_root().remove_child(world)
			longest = maxi(longest, Time.get_ticks_usec() - t)
			for job: RefCounted in jobs:  # one that was waited for has its whole result
				left += int(job.arrays.size() != 2 if job is WinterTrees.CrownJob else job.ids.is_empty() or job.buffer.size() != job.ids.size() * 12)
			left += grove.get_child_count() + int(provider.stats.trees)
			for node in nodes:
				unlike += int(node.material_override != mine or _rows(node) != _rows(null))
			world.free()
	# Registered, asked and freed without ever entering the tree.
	var loose := Node3D.new()
	var tiles := Node3D.new()
	loose.add_child(tiles)
	var one := MultiMeshInstance3D.new()
	one.name = "t_%d_%d" % [middle.x, middle.y]
	one.multimesh = load(_file("t", middle).get_basename() + ".res")
	tiles.add_child(one)
	var off: Node3D = VisualCells.new()
	loose.add_child(off)
	WinterTrees.attach(off, tiles, CORNER).has_cell(VisualCells.cell_at(at))
	loose.free()
	var after := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	_check("a map that leaves after 0 to 8 updates, 12 times, %d with tasks running: %d unfinished tasks, crowns or trees left, %d tiles unlike themselves, %d nodes orphaned; %.1f ms at most to leave"
			% [caught, left, unlike, int(after - orphans), longest / 1000.0], caught >= 6 and left == 0 and unlike == 0 and after == orphans)


func _tiles_known() -> void:
	var nodes := 0
	var files := 0
	for tile: WinterTrees.Tile in _provider._tiles.values():
		nodes += tile.nodes.size()
		for file in tile.files:
			files += int(file != "" and FileAccess.file_exists(file))
	_check("Seattle registers the trees on its own: %d tree tiles, %d with their file" % [nodes, files],
			nodes == _trees.get_child_count() and files == nodes and nodes > 800)


## Every tile's MultiMesh, the sum of its transforms, and its material.
func _look() -> Dictionary:
	var out := {}
	for node: MultiMeshInstance3D in _trees.get_children():
		out[node] = [node.multimesh, hash(node.multimesh.buffer), node.material_override]
	return out


func _unlike(own: Dictionary, materials: bool) -> int:
	var n := 0
	for node: MultiMeshInstance3D in own:
		n += int(node.multimesh != own[node][0] or hash(node.multimesh.buffer) != own[node][1]
				or materials and (node.material_override != own[node][2] or _rows(node) != _rows(null)))
	return n


## The tile's mask as its node has it: 16 rows of bits. All zero for null, or for a node never marked.
func _rows(node: MultiMeshInstance3D) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in 4:
		var four: Variant = node.get_instance_shader_parameter("rows_%d" % i) if node else null
		for k in 4:
			out.append(four[k] if four is Vector4i else 0)
	return out


func _go(to: Vector2) -> void:
	_probe.position = Vector3(to.x, 100.0, to.y)


## One update, with the tasks given the 60th of a second they would have had.
func _step() -> void:
	if not _grove().jobs.is_empty():
		OS.delay_msec(16)
		_grove()._process(DT)
	_cells.update(DT)


## Runs until nothing is left to do. Returns the updates it took.
func _settle() -> int:
	for i in 900:
		_step()
		if i > 2 and _grove().jobs.is_empty() and _cells.is_settled() and _cells.velocity.length() < 0.01:
			return i + 1
	_check("settles within 900 updates", false)
	return 900


## The rule of the hand-over, after each update: a cell is marked when its crowns are up, and at no other time.
func _rules() -> void:
	var up: Array = _cells.active_cells(WinterTrees.ID)
	var stands := _grove().get_children()
	var marks := 0
	for tile: WinterTrees.Tile in _provider._tiles.values() if _provider.stats.tiles_marked > 0 else []:
		for row in tile.rows:
			while row:
				marks += row & 1
				row >>= 1
	if up.size() != stands.size() or up.size() != marks:
		_broken["cells up, crowns and marks"] = _broken.get("cells up, crowns and marks", 0) + 1
	for cell: Vector2i in up:
		if not _provider.is_marked(cell):
			_broken["a cell up and not marked"] = _broken.get("a cell up and not marked", 0) + 1
	if _provider._index.size() > WinterTrees.MAX_TILES:
		_broken["tile indexes"] = _broken.get("tile indexes", 0) + 1


## Who draws each tree within REACH_M, read from the nodes: the tiles' own transforms, masks and materials, and the crowns'
## transforms. Returns [trees, trees not drawn exactly once, trees in crowns].
func _owners() -> Array:
	var at := Vector2(_probe.position.x, _probe.position.z)
	var stands := {}  # foot -> [detailed, middle]
	for stand in _grove().get_children():
		for node: MultiMeshInstance3D in stand.get_children():
			var level := int(node.name.begins_with("middle"))
			var b := node.multimesh.buffer
			for o in range(0, b.size(), 12):
				var foot := Vector3(b[o + 3], b[o + 7], b[o + 11])
				if not stands.has(foot):
					stands[foot] = [0, 0]
				stands[foot][level] += 1
	var trees := 0
	var wrong := 0
	var near := 0
	for node: MultiMeshInstance3D in _trees.get_children():
		var name := node.name.split("_")
		var rect := Rect2(CORNER + Vector2(int(name[1]), int(name[2])) * 1024.0, Vector2(1024, 1024))
		if at.distance_to(at.clamp(rect.position, rect.end)) > REACH_M:
			continue
		var rows := _rows(node) if node.material_override == _provider._tile_material else _rows(null)
		var b := node.multimesh.buffer
		for o in range(0, b.size(), 12):
			var foot := Vector3(b[o + 3], b[o + 7], b[o + 11])
			if at.distance_to(Vector2(foot.x, foot.z)) > REACH_M:
				continue
			trees += 1
			var cell := VisualCells.cell_of(foot)
			var marked := rows[cell.y & 15] >> (cell.x & 15) & 1 == 1
			var crowns: Array = stands.get(foot, [0, 0])
			# What is drawn of the tree, level by level, at its distance.
			var share := WinterTrees.shares(_probe.position.distance_to(foot), true)
			var drawn: float = share.x * crowns[0] + share.y * crowns[1] + (share.z if marked else 1.0)
			near += int(marked)
			wrong += int(absf(drawn - 1.0) > 1e-5 or crowns != ([1, 1] if marked else [0, 0]))
	return [trees, wrong, near]


## The batches near enough to draw by their own visibility range, before the frustum: [detailed, middle, triangles].
func _in_reach() -> Array:
	var out := [0, 0, 0]
	for stand in _grove().get_children():
		for node: MultiMeshInstance3D in stand.get_children():
			if node.custom_aabb.get_center().distance_to(_probe.position) < node.visibility_range_end:
				out[int(node.name.begins_with("middle"))] += 1
				out[2] += node.multimesh.instance_count * node.multimesh.mesh.surface_get_array_index_len(0) / 3
	return out


func _places() -> void:
	for place: String in PLACES:
		_go(PLACES[place])
		var before: int = _provider.stats.mask_writes
		_cells.update(DT)
		var early := _owners()  # the frame of the jump: nothing new is up, and every tree still has its one drawing
		var n := _settle()
		_rules()
		var owners := _owners()
		# Stand at the height of the trees, as a rider would, for what is in reach.
		var all := _grove().get_children()
		var nearest: Node3D = all[0]
		for stand: Node3D in all:
			if stand.get_child(0).custom_aabb.get_center().distance_to(_probe.position) < nearest.get_child(0).custom_aabb.get_center().distance_to(_probe.position):
				nearest = stand
		var y := _probe.position.y
		_probe.position.y = nearest.get_child(0).custom_aabb.position.y + 2.0
		var reach := _in_reach()
		_probe.position.y = y
		var st: Dictionary = _provider.stats
		var most := 0
		var casts := 0
		var bad_casts := 0
		for stand in all:
			most = maxi(most, stand.get_child_count())
			for node: MultiMeshInstance3D in stand.get_children():
				var shadow := node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				bad_casts += int(shadow != node.name.begins_with("middle"))
				casts += node.multimesh.instance_count * node.multimesh.mesh.surface_get_array_index_len(0) / 3 if shadow else 0
		_check("%s: %d trees in %.0f m, %d wrong on the jump's frame and %d after %d updates, %d with crowns; %d cells up, %d trees, %d batches (%d at most in a cell), %d detailed and %d middle in reach with %.2f M triangles; the middle crowns cast %.2f M; %d kB, %d tiles marked"
				% [place, owners[0], REACH_M, early[1], owners[1], n, owners[2], all.size(), st.trees, st.batches, most, reach[0], reach[1],
				reach[2] / 1e6, casts / 1e6, _cells.stats.resident_bytes / 1000, st.tiles_marked],
				owners[0] > 100 and early[1] == 0 and owners[1] == 0 and owners[2] > 50 and all.size() <= MAX_STANDS and most <= MAX_BATCHES_A_CELL
				and reach[0] + reach[1] <= MAX_IN_REACH and st.tiles_marked <= 4 and bad_casts == 0 and st.mask_writes > before)
	# A capture that hides the map's trees hides the crowns.
	_trees.visible = false
	var hidden: bool = not _grove().visible
	_trees.visible = true
	_check("hiding the map's trees hides the crowns with them", hidden and _grove().visible)
	_go(WATER)
	_settle()
	_check("open water: %d cells up, %d tiles marked, %d trees" % [_grove().get_child_count(), _provider.stats.tiles_marked, _provider.stats.trees],
			_grove().get_child_count() == 0 and _provider.stats.tiles_marked == 0 and _provider.stats.trees == 0)


## Interlaken's own line, there and back, at each of LAPS_MPS.
func _ride(own: Dictionary) -> void:
	var line := PackedVector2Array()
	for c: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://manifest.json")).courses:
		if c.name == "Interlaken ravine":
			for p: Array in c.points:
				line.append(Vector2(p[0], p[2]))
	if not _check("Interlaken's line is in the manifest", line.size() > 2):
		return
	# On past both ends, so that cells leave behind the camera.
	line.insert(0, line[0] + (line[0] - line[1]).normalized() * 300.0)
	line.append(line[-1] + (line[-1] - line[-2]).normalized() * 300.0)
	var back := line.duplicate()
	back.reverse()
	line.append_array(back)
	_go(line[0])
	_settle()
	var crown := _crowns_here()
	_cells.stats.max_update_usec = 0
	var rows := []
	var updates := 0
	var writes: int = _provider.stats.mask_writes
	var swaps: int = _cells.stats.activations + _cells.stats.evicts
	var elsewhere := 0
	var most_marked := 0
	for speed: float in LAPS_MPS:
		for p in line:
			while Vector2(_probe.position.x, _probe.position.z) != p:
				var now := Vector2(_probe.position.x, _probe.position.z).move_toward(p, speed * DT)
				_go(now)
				var up := _ups()
				var masks := _masks()
				_step()
				updates += 1
				_rules()
				most_marked = maxi(most_marked, _provider.stats.tiles_marked)
				# The tiles written are the tiles of the cells that came up or went, and no tree of those was near enough to change.
				var changed := {}
				var after := _ups()
				for cell: Vector2i in up.merged(after):
					if up.has(cell) != after.has(cell):
						changed[VisualCells.tile_of(cell)] = true
						_late += int(VisualCells.distance_to_cell(now, cell) < WinterTrees.FAR_BAND.y)
				var masks_after := _masks()
				for tile: Vector2i in masks.merged(masks_after):
					elsewhere += int(masks.get(tile) != masks_after.get(tile) and not changed.has(tile))
		_settle()
		var st: Dictionary = _provider.stats
		rows.append([st.trees, st.batches, st.triangles, st.tiles_marked, _cells.stats.resident, _cells.stats.resident_bytes,
				Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	writes = _provider.stats.mask_writes - writes
	swaps = _cells.stats.activations + _cells.stats.evicts - swaps
	_check("Interlaken there and back at %s m/s, %d updates: rules broken %s; %d cells swapped within %.0f m; %d mask writes for %d cells up or down, %d in a tile with no such cell, %d tiles marked at most; %d tree MultiMeshes written; %.2f ms the slowest update"
			% [LAPS_MPS, updates, _broken, _late, WinterTrees.FAR_BAND.y, writes, swaps, elsewhere, most_marked, _unlike(own, false),
			_cells.stats.max_update_usec / 1000.0],
			_broken.is_empty() and _late == 0 and writes == swaps and writes > 100 and elsewhere == 0 and most_marked <= 4 and _unlike(own, false) == 0)
	var again := _crowns_here()
	var changed_crowns := 0
	for tree: Vector4i in crown:
		changed_crowns += int(again.get(tree) != crown[tree])
	_check("after the last two loops: [trees, batches, triangles, tiles, cells, bytes, nodes] %s; of the %d trees with crowns at the start, %d came back with another crown or none"
			% [rows.slice(1), crown.size(), changed_crowns], rows[1] == rows[2] and crown.size() > 100 and changed_crowns == 0)
	writes = _provider.stats.mask_writes
	var touched: int = _cells.stats.touched
	for i in 120:
		_step()
	_check("a still camera for 120 updates: %d mask writes, %d cells looked at" % [_provider.stats.mask_writes - writes, _cells.stats.touched - touched],
			_provider.stats.mask_writes == writes and _cells.stats.touched == touched)


## The cells whose crowns are up.
func _ups() -> Dictionary:
	var out := {}
	for cell: Vector2i in _cells.active_cells(WinterTrees.ID):
		out[cell] = true
	return out


## The masks of the tiles round the camera.
func _masks() -> Dictionary:
	var out := {}
	var middle := VisualCells.tile_of(VisualCells.cell_of(_probe.position))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var tile: WinterTrees.Tile = _provider._tiles.get(middle + Vector2i(dx, dz))
			if tile:
				out[middle + Vector2i(dx, dz)] = tile.rows.duplicate()
	return out


## The crown of each tree whose cell is up, by its stable ID: tile, kind and place in the file.
func _crowns_here() -> Dictionary:
	var out := {}
	for cell: Vector2i in _cells.active_cells(WinterTrees.ID):
		var tile := VisualCells.tile_of(cell)
		for tree: Dictionary in _provider.trees_in(cell):
			out[Vector4i(tile.x, tile.y, tree.kind, tree.id)] = tree.crown
	return out


## The trunks and boughs round Interlaken with the crowns up and with none, and no body of the crowns' own.
func _collision() -> void:
	var tc: Node3D = _city.get_node("TreeCollision")
	tc.target = _probe
	var at: Vector2 = PLACES["Interlaken"]
	_go(at)
	_settle()
	var got := []
	for mode in [VisualCells.Mode.ON, VisualCells.Mode.OFF]:
		_cells.set_mode(mode)
		tc.clear()
		tc.fill_now()
		got.append([tc.stats.cells, tc.stats.trunks, tc.stats.boughs, hash(tc.trunks_near(at, 150.0)), tc._bodies.size()])
		if mode == VisualCells.Mode.ON:
			got.append(_cells.find_children("*", "CollisionObject3D", true, false).size() + _cells.find_children("*", "CollisionShape3D", true, false).size())
	_cells.set_mode(VisualCells.Mode.AUTO)
	tc.target = null
	_check("TreeCollision at Interlaken, [cells, trunks, boughs, trunks in 150 m, bodies]: %s with the crowns up and %s without; %d bodies or shapes of their own"
			% [got[0], got[2], got[1]], got[0] == got[2] and got[0][1] > 100 and got[1] == 0)


func _presets(settings: Node, own: Dictionary) -> void:
	_go(PLACES["Interlaken"])
	var got := []
	for preset in ["high", "low", "ultra", "medium", "high"]:
		settings.values = SettingsScript.preset_values(preset)
		settings.apply()  # nothing is saved
		if preset in ["low", "medium"]:
			# In the same frame as the switch, before any update.
			got.append(_grove().get_child_count() == 0 and _unlike(own, true) == 0 and _provider.stats.trees == 0 and _owners()[1] == 0)
			for i in 30:
				_step()
			got[-1] = got[-1] and _grove().get_child_count() == 0 and _provider.stats.tiles_marked == 0
		else:
			_settle()
			got.append(_provider.stats.trees > 100 and _owners()[1] == 0)
	_check("High, Low, Ultra, Medium and High: crowns, or every tile with its own material and no mark in the frame of the switch: %s" % [got],
			got == [true, true, true, true, true])


func _detach(own: Dictionary) -> void:
	WinterTrees.detach(_cells)
	_check("detach(): no crowns, every tile its own again, and the trees asked for no more",
			_cells.get_node_or_null(WinterTrees.NODE) == null and _unlike(own, true) == 0 and not _cells.is_processing())
	# Again with the crowns and the index still being made: every task is waited for, once.
	var errors := Errors.new()
	OS.add_logger(errors)
	_provider = WinterTrees.attach(_cells, _trees, CORNER)
	_go(PLACES["Interlaken"])
	_cells.update(DT)
	var jobs: Array = _grove().jobs.values()
	WinterTrees.detach(_cells)
	OS.remove_logger(errors)
	var left := jobs.filter(func(job: RefCounted) -> bool:
		return job.arrays.size() != 2 if job is WinterTrees.CrownJob else job.ids.is_empty()).size()
	_check("detach() with %d tasks running: %d not waited for, %d errors, nothing left under the cells" % [jobs.size(), left, errors.count],
			jobs.size() >= 2 and left == 0 and errors.count == 0 and _cells.get_node_or_null(WinterTrees.NODE) == null
			and _unlike(own, true) == 0)
