# Headless check of the street kits (scripts/street_detail.gd and street_kits.gd, task V7) on V14's sites and the real city:
#   1. index.json through VisualCells.mismatch(), and indexes that must be refused, one written before its sites had a `face`
#      among them; no data, refused data and a tile file that is gone each leave the plain facades and no error;
#   2. has_cell() against every cell of a tenth of the tile files, and its answers read no file; the tile store under
#      eight threads, and what it keeps;
#   3. what those tiles' sites were dealt: nothing at the foot of an uncertain one, different shops side by side, lamps clear of
#      each other and of the courses, and nothing low past the 1.6 m that V14 found clear;
#   4. seattle.tscn at James Street, a block of houses, a dense junction and the edge of Cal Anderson Park: instance colours,
#      no colliders, draw calls and instances in bounds, no piece twice, no cell held for nothing, lamps on the terrain, and
#      every fade over before a cell can come up;
#   5. fronts, doors, balconies and fire escapes against the window grid the facade shader draws, worked from the walls of the
#      building meshes themselves;
#   6. the same cell after leaving it and coming back, to the bit;
#   7. the lights: through the setting, under a study that holds the day and by hand, and never more than LAMP_CAP of them,
#      the nearest;
#   8. cells called off in the middle of their builds, a world freed with builds running, and quitting with some running:
#      the process ends with them in flight, so a crash there fails the step by its exit code;
#   9. the winter trees and the kits together, which share the cells' one cap: each place settles with both up.
#   godot --headless --path game --script res://tools/test_street_detail.gd
extends SceneTree

const CityLight = preload("res://scripts/city_light.gd")
const VisualCells = preload("res://scripts/visual_cells.gd")
const StreetDetail = preload("res://scripts/street_detail.gd")
const WinterTrees = preload("res://scripts/winter_trees.gd")
const Kits = preload("res://scripts/street_kits.gd")
const FacadeLayout = preload("res://scripts/facade_layout.gd")
const Scratch = preload("res://tools/scratch.gd")

const REBUILD := "run make city FROM=57 in the main checkout, then tools/link_main_data.sh here"
const ID := StreetDetail.PROVIDER
## Where the camera stands, in world x and z.
const PLACES := {
	"James Street": Vector2(60, -780), "houses on Capitol Hill": Vector2(1806, -2850),
	"a junction downtown": Vector2(-460, -1685), "the edge of Cal Anderson Park": Vector2(920, -2345),
}
const EVERY := 10            # one tile file in this many is read for 2. and 3.
const DRAWS_MAX := 6         # a cell: the task asks for 4 to 6
## Bounds on what a place shows, over the 2,241 instances in a cell of James Street and the 28,023 round the junction.
const CELL_INSTANCES_MAX := 3500
const INSTANCES_MAX := 40000
const BYTES_MAX := 4_000_000
const HEADROOM_M := 2.1      # under anything past DEPTH_M: PROWAG R402.2 asks 80 in, 2.03 m
const SAME_M := 0.03         # how far a piece may be off the windows the shader draws
const WAIT_MS := 60000

var _failed := 0
var _runs: Array[PackedVector2Array] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	if OS.get_environment(VisualCells.ENV) != "":
		print("street detail: FAIL (%s is set, and this test turns the cells on and off itself)" % VisualCells.ENV)
		quit(1)
		return
	var settings := get_root().get_node_or_null("Settings")
	if _check("Settings autoload present", settings != null):
		settings.path = Scratch.saves().path_join("settings.json")  # so nothing here saves over the player's own
	for course: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://manifest.json")).courses:
		var line := PackedVector2Array()
		for p: Array in course.points:
			line.append(Vector2(p[0], p[2]))
		_runs.append(line)
	await _fallbacks()
	if not FileAccess.file_exists(StreetDetail.SITES.path_join("index.json")):
		_check("no street sites in this checkout: %s" % REBUILD, false)
		quit(1)
		return
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(StreetDetail.SITES.path_join("index.json")))
	_index(index)
	_tiles(index)
	_store(index)
	await _city(t0)


func _check(what: String, ok: bool) -> bool:
	print("  %s: %s" % [what, "ok" if ok else "FAIL"])
	_failed += 0 if ok else 1
	return ok


# A small world with nothing but the cells, a camera to follow and the detail from `folder`.
func _world(folder: String, at: Vector2) -> Dictionary:
	var world := Node3D.new()
	get_root().add_child(world)
	var cells := VisualCells.attach(world)
	cells.set_mode(VisualCells.Mode.ON)
	var probe := Node3D.new()
	world.add_child(probe)
	probe.position = Vector3(at.x, 0.0, at.y)
	cells.target = probe
	return {"world": world, "cells": cells, "probe": probe, "detail": StreetDetail.attach(cells, folder)}


# Waits for the cells to settle, by the clock: headless frames outrun the worker threads. Returns the milliseconds it took.
func _settle(cells: Node3D) -> int:
	var t0 := Time.get_ticks_msec()
	await process_frame
	await process_frame
	while not cells.is_settled() and Time.get_ticks_msec() - t0 < WAIT_MS:
		OS.delay_msec(1)
		await process_frame
	return Time.get_ticks_msec() - t0


# 1. What there is to show without the data.
func _fallbacks() -> void:
	print("Missing and refused data")
	var tmp := Scratch.saves().path_join("street_sites")
	DirAccess.make_dir_recursive_absolute(tmp)
	var s := _world(tmp.path_join("nowhere"), Vector2.ZERO)
	await _settle(s.cells)
	_check("no index: \"%s\", nothing registered or shown, and the lights still take a light" % s.detail.problem,
			s.detail.problem != "" and s.detail.provider == null and s.detail.get_child_count() == 0 and not s.cells.is_processing()
			and s.detail.apply_light("dusk") and s.detail.lamps_lit and s.detail.lights_on() == 0)
	s.world.free()

	var good := {
		"format_version": 2.0, "grid": VisualCells.metadata(), "shard_m": 1024.0, "tile_cells": 16.0,
		"origin": {"easting": 550240.0, "northing": 5271616.0}, "class_codes": StreetDetail.CLASS_CODES.duplicate(),
		"tiles": [[0, 0, 1, 1, 0, "1".lpad(64, "0")]],
	}
	var entry: Array = good.tiles[0].slice(0, 5)
	var wrong := [null, [], {}, good.merged({"format_version": 1}, true), good.merged({"grid": {}}, true), good.merged({"shard_m": 512}, true),
			good.merged({"origin": {"easting": 550240.0, "northing": 0.0}}, true), good.merged({"class_codes": {"blank": 1}}, true),
			good.merged({"tiles": null}, true), good.merged({"grid": VisualCells.metadata().merged({"cell_m": 32.0}, true)}, true),
			good.merged({"tiles": [entry]}, true), good.merged({"tiles": good.tiles + [entry + ["1".lpad(63, "0")]]}, true),
			good.merged({"tiles": [entry + ["x".lpad(64, "0")]]}, true)]
	var whys := wrong.map(func(index: Variant) -> String: return StreetDetail.index_problem(index))
	_check("%d indexes refused, each with a reason, and the good one isn't" % whys.size(), not "" in whys and StreetDetail.index_problem(good) == "")
	_check("  files from before V7: \"%s\"; a short mask: \"%s\"" % [whys[3], whys[11]], "make city FROM=57" in whys[3] and "make city FROM=57" in whys[11])

	# An index whose one tile isn't there: its cell turns out to have nothing, and lets go of its place.
	_write(tmp.path_join("index.json"), JSON.stringify(good))
	s = _world(tmp, Vector2(32, 32))
	var said: bool = s.detail.provider.has_cell(Vector2i.ZERO)
	await _settle(s.cells)
	_check("a tile file that is gone: its cell is asked for (%s), shows nothing and isn't held" % said,
			said and s.detail.problem == "" and not s.detail.provider.has_cell(Vector2i.ZERO) and s.cells._slots.is_empty() and s.detail.get_child_count() == 0)
	s.world.free()
	_write(tmp.path_join("index.json"), "{\"format_version\": 2")
	s = _world(tmp, Vector2(32, 32))
	_check("a broken index: \"%s\"" % s.detail.problem, s.detail.problem != "" and s.detail.provider == null)
	s.world.free()


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _index(index: Dictionary) -> void:
	print("index.json")
	_check("VisualCells.mismatch(): \"%s\"; index_problem(): \"%s\"" % [VisualCells.mismatch(index), StreetDetail.index_problem(index)],
			VisualCells.mismatch(index) == "" and StreetDetail.index_problem(index) == "")


# 2. and 3. A tenth of the tile files, straight from the disk.
func _tiles(index: Dictionary) -> void:
	print("Tile files")
	var t0 := Time.get_ticks_msec()
	var store := StreetDetail.Tiles.new(StreetDetail.SITES, _runs)
	var provider := StreetDetail.Provider.new(null, index, store)
	var read := 0
	var cells := 0
	var apart := 0      # cells the mask and the file disagree on
	var ids := {}
	var n := {"sites": 0, "twice": 0, "doubtful": 0, "dressed_doubtful": 0, "shops": 0, "entries": 0, "pairs": 0, "alike": 0, "lamps": 0,
			"crowded": 0, "on_run": 0, "low": 0, "headroom": INF}
	for i in range(0, index.tiles.size(), EVERY):
		var tile := Vector2i(int(index.tiles[i][0]), int(index.tiles[i][1]))
		var file: Dictionary = StreetDetail.Tiles.read_json(StreetDetail.SITES.path_join("tile_%d_%d.json" % [tile.x, tile.y])).cells
		read += 1
		for dz in range(-1, 17):  # and the ring of cells round it, which are other tiles'
			for dx in range(-1, 17):
				var cell := tile * 16 + Vector2i(dx, dz)
				if VisualCells.tile_of(cell) == tile:
					cells += 1
					apart += 0 if provider.has_cell(cell) == file.has("%d,%d" % [cell.x, cell.y]) else 1
		Kits.deal(file, _runs)
		_dealt(file, ids, n)
	_check("%d tile files, %d cells: has_cell() is the file's answer in all but %d" % [read, cells, apart], cells == read * 256 and apart == 0)
	var t1 := Time.get_ticks_usec()
	var found := 0
	for x in range(-200, 200):
		for z in range(-200, 200):
			found += 1 if provider.has_cell(Vector2i(x, z)) else 0
	_check("160,000 cells asked in %.0f ms, %d of them with sites, and no tile file read for it" % [(Time.get_ticks_usec() - t1) / 1000.0, found],
			found > 0 and store.parses == 0)
	_check("%d sites, %d with an ID seen before" % [n.sites, n.twice], n.sites > 0 and n.twice == 0)
	_check("%d uncertain sites, %d with anything below their roof" % [n.doubtful, n.dressed_doubtful], n.doubtful > 0 and n.dressed_doubtful == 0)
	_check("%d shops and %d doors; of %d pairs side by side on a wall %d are alike" % [n.shops, n.entries, n.pairs, n.alike],
			n.shops > 0 and n.entries > 0 and n.pairs > 0 and n.alike == 0)
	_check("%d lamps: %d nearer than %.0f m to another, %d within %.0f m of a course" % [n.lamps, n.crowded, Kits.LAMP_GAP_M, n.on_run, Kits.LAMP_RUN_M],
			n.lamps > 0 and n.crowded == 0 and n.on_run == 0)
	_check("pieces past %.1f m from the wall under %.1f m of headroom, lamps aside: %d (the lowest is at %.2f m)" % [Kits.DEPTH_M, HEADROOM_M, n.low, n.headroom],
			n.low == 0 and is_finite(n.headroom))
	print("  (%.1fs)" % ((Time.get_ticks_msec() - t0) / 1000.0))


# One dealt tile's sites: who stands beside whom, and each one dressed alone.
func _dealt(file: Dictionary, ids: Dictionary, n: Dictionary) -> void:
	var walls := {}
	var lamps := PackedVector2Array()
	for key: String in file:
		for site: Dictionary in file[key].sites:
			n.sites += 1
			n.twice += 1 if ids.has(site.id) else 0
			ids[site.id] = true
			if site.lamp:
				lamps.append(Kits.lamp_xz(site))
			if site.kit == Kits.Kit.SHOP:
				n.shops += 1
				if not walls.has(site.wall):
					walls[site.wall] = []
				walls[site.wall].append(site)
			n.entries += 1 if site.kit == Kits.Kit.ENTRY else 0
			var pile := _alone(site)
			if site.uncertain:
				n.doubtful += 1
				n.dressed_doubtful += 1 if site.lamp or pile.instances() > pile.count(Kits.Batch.ROOF) else 0
			_headroom(site, pile, n)
	for wall: Array in walls.values():
		wall.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _along(a) < _along(b))
		for i in range(1, wall.size()):
			if _along(wall[i]) - _along(wall[i - 1]) < (wall[i].width_m + wall[i - 1].width_m) / 2.0 + 0.1:
				n.pairs += 1
				n.alike += 1 if wall[i].style == wall[i - 1].style else 0
	for i in lamps.size():
		n.lamps += 1
		for j in i:
			n.crowded += 1 if lamps[i].distance_to(lamps[j]) < Kits.LAMP_GAP_M - 0.001 else 0
		for line in _runs:
			for k in range(1, line.size()):
				if lamps[i].distance_to(Geometry2D.get_closest_point_to_segment(lamps[i], line[k - 1], line[k])) < Kits.LAMP_RUN_M - 0.001:
					n.on_run += 1
					break


func _along(site: Dictionary) -> float:
	return site.at[2] * site.normal[0] - site.at[0] * site.normal[1]


# A site's pieces by themselves, in its own axes' world place, without its lamp.
func _alone(site: Dictionary) -> Kits.Pile:
	var bare := site.duplicate()
	bare.lamp = false
	var pile := Kits.Pile.new(Vector3(site.at[0], site.at[1], site.at[2]))
	Kits.dress(pile, bare)
	return pile


# V14 looked for obstacles only to DEPTH_M from the wall, so a piece past that has to be over everybody's head.
func _headroom(site: Dictionary, pile: Kits.Pile, n: Dictionary) -> void:
	var spot := Kits.Spot.new(site)
	for batch in Kits.BATCHES:
		if batch == Kits.Batch.SIGN:  # flat on a sign's board, which is looked at
			continue
		for i in pile.count(batch):
			var t := _row(pile, batch, i)
			var half := (t.basis.x.abs() + t.basis.y.abs() + t.basis.z.abs()) / 2.0
			var reach: float = t.origin.dot(spot.out) + _half(t.basis, spot.out)
			if reach <= Kits.DEPTH_M + 0.05:
				continue
			var x := t.origin.dot(spot.across)
			var width := _half(t.basis, spot.across)
			var over := t.origin.y - half.y - spot.high(x - width, x + width, 0.0, reach)
			n.headroom = minf(n.headroom, over)
			n.low += 1 if over < HEADROOM_M else 0


# How far a unit box under `b` reaches from its middle along `way`.
func _half(b: Basis, way: Vector3) -> float:
	return (absf(b.x.dot(way)) + absf(b.y.dot(way)) + absf(b.z.dot(way))) / 2.0


func _row(pile: Kits.Pile, batch: int, i: int) -> Transform3D:
	var r := pile.rows[batch]
	var k := i * (Kits.SIGN_STRIDE if batch == Kits.Batch.SIGN else Kits.STRIDE)
	return Transform3D(Vector3(r[k], r[k + 4], r[k + 8]), Vector3(r[k + 1], r[k + 5], r[k + 9]), Vector3(r[k + 2], r[k + 6], r[k + 10]),
			Vector3(r[k + 3], r[k + 7], r[k + 11]))


# The parsed tiles are shared by worker threads: one that several want at once is read once, and only the last few are kept.
func _store(index: Dictionary) -> void:
	print("Tile store")
	var store := StreetDetail.Tiles.new(StreetDetail.SITES, _runs)
	var tiles: Array = index.tiles.slice(0, index.tiles.size(), 30).map(func(t: Array) -> Vector2i: return Vector2i(int(t[0]), int(t[1])))
	var got := []
	got.resize(8)
	var task := WorkerThreadPool.add_group_task(func(i: int) -> void: got[i] = store.cells(tiles[0]), 8)
	WorkerThreadPool.wait_for_group_task_completion(task)
	_check("8 threads after one tile read it %d time(s) and have the same cells" % store.parses,
			store.parses == 1 and not got[0].is_empty() and got.all(func(c: Dictionary) -> bool: return is_same(c, got[0])))
	for tile: Vector2i in tiles:
		store.cells(tile)
	var first := store.parses
	store.cells(tiles[-1])
	var again := store.parses
	store.cells(tiles[0])
	_check("%d tiles asked in turn: %d read and %d kept, the last still there and the first read anew" % [tiles.size(), first, store.kept()],
			tiles.size() > StreetDetail.TILES_KEPT and first == tiles.size() and again == first and store.parses == first + 1
			and store.kept() == StreetDetail.TILES_KEPT)


# 4. to 8. In the scene as the game runs it.
func _city(t0: int) -> void:
	print("seattle.tscn")
	change_scene_to_file("res://seattle.tscn")
	for i in 10:
		await process_frame
	var cells: Node3D = current_scene.get_node(VisualCells.NODE)
	var detail: Node3D = cells.get_node_or_null(StreetDetail.NODE)
	if not _check("seattle.gd put the street kits on its near-detail cells", detail != null and detail.provider != null and detail.problem == ""):
		quit(1)
		return
	for shader: String in ["street_glass", "street_sign", "street_snow"]:
		var names := (load("res://shaders/%s.gdshader" % shader) as Shader).get_shader_uniform_list().map(func(u: Dictionary) -> String: return u.name)
		_check("%s.gdshader compiles, with its uniforms %s" % [shader, names], ("toe" if shader == "street_snow" else "lit") in names)
	var load_m: float = detail.provider.load_m
	_check("every fade ends by the %.0f m a cell can come up at: %s" % [load_m, StreetDetail.RANGES],
			StreetDetail.RANGES.size() == Kits.Batch.size() and StreetDetail.RANGES.all(func(r: Vector2) -> bool: return r.x + r.y <= load_m))
	WinterTrees.detach(cells)  # the cells' counts below are the kits' alone
	var probe := Node3D.new()
	current_scene.add_child(probe)
	cells.target = probe
	cells.set_mode(VisualCells.Mode.ON)
	var seen := {}  # cell -> its buffers, to compare when the camera is back
	for place: String in PLACES:
		var xz: Vector2 = PLACES[place]
		probe.position = Vector3(xz.x, 0.0, xz.y)
		_to_ground(probe)
		var ms := await _settle(cells)
		_place(place, cells, detail, ms)
		for node in _shown(detail):
			seen[String(node.name)] = _buffers(node)
		_lights(cells, detail, probe)
	_grid(detail)
	await _back(cells, detail, probe, seen)
	_switch(detail)
	_crowd(detail)
	_check("%d tiles kept, %d read; the slowest took %.0f ms; the longest update of the cells %.1f ms" % [detail.provider.tiles.kept(),
			detail.provider.tiles.parses, detail.provider.tiles.slowest_usec / 1000.0, cells.stats.max_update_usec / 1000.0],
			detail.provider.tiles.kept() <= StreetDetail.TILES_KEPT)
	await _with_trees(cells, probe)
	await _leaving(cells, detail, probe)
	print("street detail: %s in %.1fs" % ["PASS" if _failed == 0 else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if _failed == 0 else 1)  # with the builds _leaving() left running


func _to_ground(probe: Node3D) -> void:
	probe.position.y = current_scene.get_node("Terrain3D").data.get_height(probe.position) + 2.0


func _shown(detail: Node3D) -> Array:
	return detail.get_children().filter(func(c: Node) -> bool: return not c is OmniLight3D)


# 4. What stands round the camera now.
func _place(place: String, cells: Node3D, detail: Node3D, ms: int) -> void:
	var up := _shown(detail)
	var terrain: Node = current_scene.get_node("Terrain3D")
	var draws := 0
	var most_draws := 0
	var instances := 0
	var most := 0
	var plain := 0      # batches without instance colours
	var reach := 0.0    # how far over the ground a batch's fade ends, from a camera VIEWER_M up (m)
	var copies := 0
	var astray := 0     # pieces whose cell is another's
	var seen := {}
	for cell: Node3D in up:
		var here := 0
		draws += cell.get_child_count()
		most_draws = maxi(most_draws, cell.get_child_count())
		for mmi: MultiMeshInstance3D in cell.get_children():
			var mm := mmi.multimesh
			here += mm.instance_count
			var slant := mmi.visibility_range_end + mmi.visibility_range_end_margin
			var middle := mmi.global_transform * mm.custom_aabb.get_center()
			reach = maxf(reach, sqrt(slant * slant - pow(maxf(middle.y - terrain.data.get_height(middle) - StreetDetail.VIEWER_M, 0.0), 2.0)))
			plain += 0 if mm.use_colors else 1
			var b := mm.buffer
			var stride := b.size() / mm.instance_count
			for i in mm.instance_count:
				var k := i * stride
				var at := Vector3(b[k + 3], b[k + 7], b[k + 11]) + cell.position
				if b[k] == 0.0 and b[k + 5] == 0.0 and b[k + 10] == 0.0:
					continue  # a lamp that found no ground
				var key := [mmi.name, (at * 1000.0).round(), Vector3(b[k], b[k + 4], b[k + 8]).snappedf(0.001), Vector3(b[k + 1], b[k + 5], b[k + 9]).snappedf(0.001)]
				copies += 1 if seen.has(key) else 0
				seen[key] = true
		instances += here
		most = maxi(most, here)
	print("  %s: %d cells in %.1fs, %d instances, %d draw calls without shadows, %d lamps, %.2f MB" % [place, up.size(), ms / 1000.0, instances,
			draws, detail._lamps.values().reduce(func(a: int, v: PackedVector3Array) -> int: return a + v.size(), 0), cells.stats.resident_bytes / 1e6])
	_check("  settled, with every held cell up and dressed", cells.is_settled() and up.size() > 10 and up.size() == cells.active_cells(ID).size()
			and cells._slots.size() == up.size() and cells.stats.empties == 0 and detail.provider.waiting() == 0)
	_check("  at most %d draw calls and %d instances in a cell" % [most_draws, most], most_draws <= DRAWS_MAX and most <= CELL_INSTANCES_MAX
			and instances <= INSTANCES_MAX and cells.stats.resident_bytes <= BYTES_MAX)
	_check("  batches without instance colours: %d; pieces there twice: %d" % [plain, copies], plain == 0 and copies == 0)
	_check("  the furthest fade ends %.2f m away over the ground" % reach, reach > 0.0 and reach < detail.provider.load_m + 0.01)
	_check("  colliders: none", cells.find_children("*", "CollisionObject3D", true, false).is_empty() and cells.find_children("*", "CollisionShape3D", true, false).is_empty()
			and cells.find_children("*", "CollisionPolygon3D", true, false).is_empty())
	var off := 0.0
	for cell: Vector2i in detail._lamps:
		var dealt: Dictionary = detail.provider.tiles.cells(VisualCells.tile_of(cell))["%d,%d" % [cell.x, cell.y]]
		for head: Vector3 in detail._lamps[cell]:
			var near := INF
			for site: Dictionary in dealt.sites:
				if site.lamp:
					var foot := Kits.lamp_xz(site)
					if foot.distance_to(Vector2(head.x, head.z)) < Kits.LAMP_HEAD.z + 0.01:
						near = minf(near, absf(head.y - Kits.LAMP_HEAD.y - terrain.data.get_height(Vector3(foot.x, 0.0, foot.y))))
			off = maxf(off, near)
	_check("  every lamp stands on the terrain, to %.3f m" % off, off < 0.02)


# 7. The pool of lights as the camera goes down a street, then out again.
func _lights(cells: Node3D, detail: Node3D, probe: Node3D) -> void:
	var heads := PackedVector3Array()
	for lamps: PackedVector3Array in detail._lamps.values():
		heads.append_array(lamps)
	var known: bool = detail.apply_light("dusk")
	var most := 0
	var over := 0   # places with more lamps in reach than the cap
	var wrong := 0
	for i in 60:
		var at := probe.position + Vector3(i * 2.0 - 60.0, 0.0, 30.0 - i)
		detail.light_lamps(at)
		var near := Array(heads).map(func(h: Vector3) -> float: return h.distance_to(at)).filter(func(d: float) -> bool: return d < StreetDetail.LAMP_REACH_M)
		near.sort()
		var lit := detail.get_children().filter(func(c: Node) -> bool: return c is OmniLight3D and c.visible)
		var far: float = lit.reduce(func(a: float, l: OmniLight3D) -> float: return maxf(a, l.global_position.distance_to(at)), 0.0)
		most = maxi(most, lit.size())
		over += 1 if near.size() > StreetDetail.LAMP_CAP else 0
		if lit.size() != mini(near.size(), StreetDetail.LAMP_CAP) or (not lit.is_empty() and far > near[lit.size() - 1] + 0.001) \
				or lit.any(func(l: OmniLight3D) -> bool: return l.shadow_enabled or l.omni_range > StreetDetail.LAMP_RANGE_M):
			wrong += 1
	var pool: int = detail.find_children("*", "OmniLight3D", true, false).size()
	detail.apply_light("day")
	_check("  %d lamps by dusk: at most %d lights on, from a pool of %d, always the nearest (%d of 60 places had more in reach than the cap)"
			% [heads.size(), most, pool, over], known and most > 0 and wrong == 0 and pool <= StreetDetail.LAMP_CAP)
	_check("  and none on by day", detail.lights_on() == 0)


func _buffers(node: Node) -> Dictionary:
	var out := {}
	for mmi: MultiMeshInstance3D in node.get_children():
		out[String(mmi.name)] = mmi.multimesh.buffer
	return out


# 5. The grid the shader draws on a wall is worked out from the mesh: its vertices' ID, class, colour and normal. The kits have
# only V14's copies of those. Everything here compares one with the other.
func _grid(detail: Node3D) -> void:
	print("Kits on the drawn windows")
	var sites := {}  # building ID -> its dressed sites, round each place
	for place: String in PLACES:
		var middle := VisualCells.cell_at(PLACES[place])
		for dx in range(-2, 3):
			for dz in range(-2, 3):
				var cell := middle + Vector2i(dx, dz)
				var dealt: Dictionary = detail.provider.tiles.cells(VisualCells.tile_of(cell)).get("%d,%d" % [cell.x, cell.y], {"sites": []})
				for site: Dictionary in dealt.sites:
					if site.kit != Kits.Kit.NONE:
						var id := int(site.building_id)
						if not sites.has(id):
							sites[id] = []
						sites[id].append(site)
	var n := {"walls": 0, "lost": 0, "kinds": 0, "slip": 0.0, "fronts": 0, "doors": 0, "landings": 0, "off": 0, "far": 0.0, "bands": 0}
	var todo := {}
	for id: int in sites:
		for site: Dictionary in sites[id]:
			todo[site.id] = true
	for mi: MeshInstance3D in current_scene.get_node("Buildings").find_children("*", "MeshInstance3D", true, false):
		for k in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(k)
			var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
			var at: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var corners: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			var last := Vector2(-1, -1)
			var here := []
			for c in range(0, corners.size(), 3):
				var i := corners[c]
				if uv[i] != last:
					last = uv[i]
					here = sites.get(FacadeLayout.id_of(last), [])
				for site: Dictionary in here:
					if todo.has(site.id) and _spans(site, at[i], at[corners[c + 1]], at[corners[c + 2]], normals[i]):
						todo.erase(site.id)
						n.walls += 1
						var mine := Kits.Spot.wall_of(site)
						var drawn := FacadeLayout.wall(FacadeLayout.class_of(last), FacadeLayout.id_of(last), a[Mesh.ARRAY_COLOR][i], at[i], normals[i])
						n.kinds += 0 if mine.finish == drawn.finish and mine.bay_m == drawn.bay_m and mine.floor_m == drawn.floor_m and mine.windows == drawn.windows else 1
						_on_grid(site, drawn, n)
	n.lost = todo.size()
	_check("%d of %d dressed sites have their wall in a building mesh" % [n.walls, n.walls + n.lost], n.walls > 100 and n.lost == 0)
	_check("walls whose bays, floors or finish the kits have wrong: %d" % n.kinds, n.kinds == 0)
	_check("%d fronts on whole bays, %d doors between two windows and %d landings under whole ones: %d off by more than %.2f m (the most is %.3f m)"
			% [n.fronts, n.doors, n.landings, n.off, SAME_M, n.far], n.fronts > 20 and n.doors > 10 and n.landings > 20 and n.off == 0)
	_check("cornices across a row of windows: %d" % n.bands, n.bands == 0)


# Whether a triangle of a mesh is the wall at the middle of a site: on its plane, and on both sides of it at a door's height.
func _spans(site: Dictionary, a: Vector3, b: Vector3, c: Vector3, normal: Vector3) -> bool:
	var out := Vector3(site.normal[0], 0.0, site.normal[1]).normalized()
	if normal.dot(out) < 0.999:
		return false
	var across := Vector3.UP.cross(out)
	var middle := Vector3(site.at[0], site.at[1] + 1.5, site.at[2])
	var box := AABB(_seen_from(a - middle, across, out), Vector3.ZERO).expand(_seen_from(b - middle, across, out)).expand(_seen_from(c - middle, across, out))
	return box.grow(0.02).has_point(Vector3(0.0, 0.0, clampf(0.0, box.position.z, box.end.z))) and absf(box.get_center().z) < 0.1


func _seen_from(d: Vector3, across: Vector3, out: Vector3) -> Vector3:
	return Vector3(d.dot(across), d.y, d.dot(out))


# Finds a site's front, door and landings among its pieces, by their shape, and measures them on the drawn grid.
func _on_grid(site: Dictionary, drawn: FacadeLayout.Wall, n: Dictionary) -> void:
	var pile := _alone(site)
	if pile.count(Kits.Batch.FORM) == 0 or not drawn.windows:
		return
	var spot := Kits.Spot.new(site)
	var first := _row(pile, Kits.Batch.FORM, 0)
	var middle := drawn.place(first.origin + pile.origin)
	if site.kit == Kits.Kit.SHOP:  # the backing across the whole front, up to the cornice
		n.fronts += 1
		for side: float in [-0.5, 0.5]:
			_line(middle.x + side * first.basis.x.length(), drawn.bay_m, n)
		var top := middle.y + first.basis.y.length() / 2.0
		var over := top + Kits.CORNICE_M
		for f in range(floori(top / drawn.floor_m) - 1, floori(over / drawn.floor_m) + 2):
			if top < f * drawn.floor_m + drawn.lintel_m and over > f * drawn.floor_m + drawn.sill_m:
				n.bands += 1
	else:  # the landing before the door
		n.doors += 1
		_line(middle.x, drawn.bay_m, n)
	# A balcony's floor is two slabs side by side and a fire escape's two platforms: where their middle is, and how high.
	var slabs := []
	for i in pile.count(Kits.Batch.FORM):
		var t := _row(pile, Kits.Batch.FORM, i)
		var tall := t.basis.y.length()
		var deep := t.basis.z.length()
		if (is_equal_approx(tall, 0.23) and is_equal_approx(deep, 1.32)) or (is_equal_approx(tall, 0.15) and is_equal_approx(deep, 1.64)):
			slabs.append(t)
	for i in range(0, slabs.size(), 2):
		n.landings += 1
		var escape := is_equal_approx(slabs[i].basis.y.length(), 0.15)
		var at := drawn.place((slabs[i].origin + slabs[i + 1].origin) / 2.0 + pile.origin)
		_line(at.x - (0.0 if escape else drawn.bay_m / 2.0), drawn.bay_m, n)
		if escape:  # each platform under its own opening
			var one := drawn.place(slabs[i].origin + pile.origin).x / drawn.bay_m
			if absf(one - floorf(one) - 0.5) * drawn.bay_m > drawn.open_w_m / 2.0 + SAME_M:
				n.off += 1
		var sill := at.y + 0.12
		if absf(sill - (roundf((sill - drawn.sill_m) / drawn.floor_m) * drawn.floor_m + drawn.sill_m)) > 0.01 or at.y - site.at[1] < spot.high(0.0, 0.0, 0.0, 1.6) + 2.0:
			n.off += 1


# How far `s` is from a line between two bays.
func _line(s: float, bay: float, n: Dictionary) -> void:
	var off := absf(s - roundf(s / bay) * bay)
	n.far = maxf(n.far, off)
	n.off += 1 if off > SAME_M else 0


# 6. Back where the camera was first, which it has left for three other places and whose tiles it has had to read again or not.
func _back(cells: Node3D, detail: Node3D, probe: Node3D, seen: Dictionary) -> void:
	print("Coming back")
	var xz: Vector2 = PLACES.values()[0]
	var gone: bool = not cells.is_active(ID, VisualCells.cell_at(xz))
	probe.position = Vector3(xz.x + 90.0, probe.position.y, xz.y + 40.0)  # from another side, so in another order
	await _settle(cells)
	probe.position = Vector3(xz.x, 0.0, xz.y)
	_to_ground(probe)
	await _settle(cells)
	var same := 0
	var changed := 0
	for node in _shown(detail):
		if seen.has(String(node.name)):
			var now := _buffers(node)
			if now == seen[String(node.name)]:
				same += 1
			else:
				changed += 1
	_check("after three other places and from another side, %d cells have what they had, to the bit, and %d don't" % [same, changed],
			gone and same > 20 and changed == 0)


# 7. The light as the settings screen sets it, and as the V3 study holds it.
func _switch(detail: Node3D) -> void:
	print("Lights")
	var settings := get_root().get_node("Settings")
	var had: Dictionary = settings.values.duplicate()
	var said := []
	for light: String in ["day", "dusk", "overcast", "morning", "dusk", "day"]:
		settings.set_value("light", light)
		var lit: float = detail._glass.get_shader_parameter("lit")
		said.append([light, detail.lamps_lit, lit, detail._sign.get_shader_parameter("lit"), detail.lights_on() > 0])
	_check("by the light setting, windows, signs and lamps together, at dusk alone: %s" % str(said), said.all(func(s: Array) -> bool:
		var on: bool = s[0] == "dusk"
		return s[1] == on and s[2] == (1.0 if on else 0.0) and s[3] == s[2] and s[4] == on))
	_check("  for every light there is: %s" % [StreetDetail.LIGHTS.keys()], StreetDetail.LIGHTS.has_all(CityLight.LIGHTS.keys()))
	settings.set_value("light", "dusk")
	var city_light: Node = current_scene.get_node(CityLight.NODE)
	city_light.hold_day()
	var held: bool = not detail.lamps_lit and detail.lights_on() == 0
	settings.set_value("ao", "high")  # a change of any setting puts the light on again, unless the day is held
	held = held and not detail.lamps_lit and detail.lights_on() == 0
	city_light.release()
	_check("off while a study holds the day, through a change of setting, and on again after it", held and detail.lamps_lit and detail.lights_on() > 0)
	settings.values = had
	settings.apply()
	detail.set_lamps_lit(true)
	var refused: bool = not detail.apply_light("noon") and detail.lamps_lit
	detail.set_lamps_lit(false)
	_check("an unknown light is refused and changes nothing; by hand they go off again", refused and not detail.lamps_lit and detail.lights_on() == 0)


# 7. More lamps than lights: 64 of them 8 m apart, denser than any street has. The camera walks among them in 0.25 m steps.
func _crowd(detail: Node3D) -> void:
	var real: Dictionary = detail._lamps
	var heads := PackedVector3Array()
	for i in 64:
		heads.append(Vector3(4.0 + i % 8 * 8.0, 6.0, 4.0 + i / 8 * 8.0))
	detail._lamps = {Vector2i.ZERO: heads}
	detail.set_lamps_lit(true)
	var most := 0
	var missed := 0
	var jump := 0.0
	var was := {}
	for step in 400:
		var at := Vector3(-18.0 + step * 0.25, 2.0, 21.0 + step * 0.07)
		detail.light_lamps(at)
		var now := {}
		for l in detail.get_children():
			if l is OmniLight3D and l.visible:
				now[l.global_position] = l.light_energy
		most = maxi(most, now.size())
		var near := Array(heads).map(func(h: Vector3) -> float: return h.distance_to(at))
		near.sort()
		missed += 0 if now.keys().all(func(h: Vector3) -> bool: return h.distance_to(at) <= near[StreetDetail.LAMP_CAP - 1] + 0.001) else 1
		for h in heads:
			if step > 0:
				jump = maxf(jump, absf(now.get(h, 0.0) - was.get(h, 0.0)))
		was = now
	detail.set_lamps_lit(false)
	detail._lamps = real
	var pool: int = detail.find_children("*", "OmniLight3D", true, false).size()
	_check("64 lamps in one cell: %d lights on, from a pool of %d, the nearest at each of 400 steps, and none changes by more than %.0f %% of its energy in a step"
			% [most, pool, 100.0 * jump / StreetDetail.LAMP_ENERGY], most == StreetDetail.LAMP_CAP and pool == StreetDetail.LAMP_CAP and missed == 0
			and jump < StreetDetail.LAMP_ENERGY * 0.1)


# 9. The trees and the kits as the game has them, under the cells' one cap on what is up.
func _with_trees(cells: Node3D, probe: Node3D) -> void:
	print("With the winter trees")
	var trees := WinterTrees.attach(cells, current_scene.get_node("Trees"), current_scene.get_node("TreeCollision").origin_xz)
	cells.stats.peak_held = 0
	for place: String in PLACES:
		var xz: Vector2 = PLACES[place]
		probe.position = Vector3(xz.x, 0.0, xz.y)
		_to_ground(probe)
		var over: int = cells.stats.over_cap
		for i in 5000:  # the trees' index and crowns come from worker threads the cells don't know of
			OS.delay_msec(1)
			await process_frame
			if i > 2 and trees._grove.jobs.is_empty() and cells.is_settled():
				break
		var kits: int = cells.active_cells(ID).size()
		var crowns: int = cells.active_cells(WinterTrees.ID).size()
		_check("%s: %d cells of kits and %d of trees up, %d left out by the cap of %d" % [place, kits, crowns, cells.stats.over_cap - over, cells.max_resident],
				kits > 10 and crowns > 10 and cells.is_settled() and cells._slots.size() == kits + crowns and cells.stats.over_cap == over)
	print("  at most %d cells held at once" % cells.stats.peak_held)
	WinterTrees.detach(cells)


# 8. The camera leaves in the middle of builds, worlds go with builds running, and so does this process.
func _leaving(cells: Node3D, detail: Node3D, probe: Node3D) -> void:
	print("Builds called off")
	var cancels: int = cells.stats.cancels
	var slowest := 0
	var asked := {}  # task -> its job
	for i in 40:
		var xz: Vector2 = PLACES.values()[i % PLACES.size()] + Vector2(i * 200.0, 0.0)
		probe.position = Vector3(xz.x, probe.position.y, xz.y)
		for j in 3:
			await process_frame
			slowest = maxi(slowest, cells.stats.last_update_usec)
			for job: StreetDetail.Job in detail.provider._jobs.values():
				asked[job.task] = job
	await _settle(cells)
	var left := _never_waited_for(asked.values())
	_check("40 jumps three frames apart called off %d builds; then every cell settled, with a node each, and of %d tasks %d nobody waited for (the longest update was %.0f ms)"
			% [cells.stats.cancels - cancels, asked.size(), left, slowest / 1000.0], cells.stats.cancels > cancels and left == 0 and cells.is_settled() and detail.provider.waiting() == 0
			and _shown(detail).size() == cells.active_cells(ID).size() and cells.stats.pending == 0)
	cells.set_mode(VisualCells.Mode.OFF)
	_check("turned off, nothing is left up", _shown(detail).is_empty() and detail._lamps.is_empty() and cells.stats.resident_bytes == 0)
	cells.set_mode(VisualCells.Mode.ON)

	var t0 := Time.get_ticks_msec()
	var running := 0
	left = 0
	for i in 6:
		var s := _world(StreetDetail.SITES, PLACES.values()[i % PLACES.size()])
		for j in i + 1:
			await process_frame
		var jobs: Array = s.detail.provider._jobs.values()
		running += jobs.size()
		s.world.free()
		left += _never_waited_for(jobs)
	_check("6 worlds freed with %d builds running, in %.1fs, and %d whose task nobody waited for" % [running, (Time.get_ticks_msec() - t0) / 1000.0, left],
			running > 0 and left == 0)

	probe.position = Vector3(-1000.0, probe.position.y, -4000.0)
	for i in 4:
		await process_frame
	_check("%d builds running as this quits" % detail.provider.waiting(), detail.provider.waiting() > 0)


# The thread pool takes a wait for a task only once, so one it still takes is a task the provider forgot. It says so as an error.
func _never_waited_for(jobs: Array) -> int:
	Engine.print_error_messages = false
	var n := jobs.filter(func(job: StreetDetail.Job) -> bool: return WorkerThreadPool.wait_for_task_completion(job.task) == OK).size()
	Engine.print_error_messages = true
	return n
