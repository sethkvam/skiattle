extends Node3D
## Shop fronts, entries, stairs, balconies, street lamps and roof pieces on the streets round the camera (task V7).
##
## `seattle.gd` attaches it to the map's `VisualCells` node (V12), which says which 64 m cells to dress. What stands in each
## comes from V14's data, `assets/street_sites/`: the index's masks answer whether a cell has anything, from memory, and
## a worker thread reads a cell's tile and works its pieces out (`street_kits.gd`). A finished cell is at most one
## `MultiMeshInstance3D` for each of the kits' six batches, on shared meshes and materials.
##
## The walls stay as they are and everything here stands in front of them, so there is no distant visual to swap: a cell that
## isn't up shows V5's plain facade. Without the data, or with data written to another layout, nothing is dressed and
## `problem` says why. It adds no collider and reads nothing a ride changes but the camera, so it can't move a ride.
##
## The lamps. Every post has a glowing head. The nearest few also get a real light, from a pool of `LAMP_CAP` nodes, so
## there are never more. `apply_light()` turns windows and lamps on and off for one of `LIGHTS`. The light is the map's own
## `CityLight` node's (V6): it says when it changes, and it says day while a study holds it there (`CityLight.held`).

const CityLight = preload("res://scripts/city_light.gd")
const VisualCells = preload("res://scripts/visual_cells.gd")
const FacadeLayout = preload("res://scripts/facade_layout.gd")
const Look = preload("res://scripts/look.gd")
const Lens = preload("res://scripts/lens.gd")
const Kits = preload("res://scripts/street_kits.gd")

## Node name given by `attach()`, under the `VisualCells` node, and the provider's name there.
const NODE := "StreetDetail"
const PROVIDER := &"street"
## Where `pipeline/57_street_sites.py` writes, the layout of its files this reads, and the world origin they count from.
const SITES := "res://assets/street_sites"
const FORMAT_VERSION := 2
const ORIGIN := {"easting": 550240.0, "northing": 5271616.0}
## Class codes the sites have to share with V5's facades.
const CLASS_CODES := {
	"blank": FacadeLayout.CLASS_BLANK, "house": FacadeLayout.CLASS_HOUSE, "midrise": FacadeLayout.CLASS_MIDRISE,
	"curtain": FacadeLayout.CLASS_CURTAIN,
}

## The height (m) over the ground the kits' fades allow a viewer: a rider on a crest, the chase camera, a balcony.
const VIEWER_M := 20.0

## Most parsed tiles kept. The cells round a camera are in four at most, and the ones ahead of it in two more.
const TILES_KEPT := 6

## Distance (m) over the ground at which each batch is half faded, and half the stretch it fades over, by `Kits.Batch`. The
## distance is to the middle of what the batch covers, which is never nearer than the cell's edge. A cell is first built as
## its edge comes within the provider's `load_m`, 160 m. So the two add up to no more than that, and every piece fades in
## from nothing. Shapes against the sky go last.
##
## A tall batch's middle is far over the street, so its fade is set by the slant to there. The slant is taken from `VIEWER_M`
## up and not from the ground, so a camera anywhere from the ground to that height, over a hill's shoulder or the chase
## camera's own height, finds a tower's roof pieces still at nothing as their cell comes up. A camera higher than that, on
## a roof, can see a tower's roof pieces part-way in at that moment (V8, README "One look across Seattle").
const RANGES: Array[Vector2] = [Vector2(140, 20), Vector2(85, 15), Vector2(140, 20), Vector2(110, 20), Vector2(110, 20), Vector2(140, 20)]
## The batches that cast shadows. Each is drawn again for every shadow cascade it is in.
const SHADOWED := [Kits.Batch.FORM, Kits.Batch.ROOF]

## Most `OmniLight3D` nodes, ever. Chosen, not measured: the task asks for a dense junction's timing, which needs a display.
const LAMP_CAP := 8
## Lamps further from the camera than this (m) have only their glowing head.
const LAMP_REACH_M := 70.0
## A lamp's light comes up over this much (m) as the camera nears, or as it becomes one of the nearest LAMP_CAP, so none pops.
const LAMP_FADE_M := 14.0
## V3's lamp.
const LAMP_RANGE_M := 11.0
## The lamps nearer than this (m) have a halo in the air (`lens.gd`), which comes up over the last of it.
const HALO_REACH_M := 150.0
const HALO_FADE_M := 40.0
const LAMP_ENERGY := 3.5
const LAMP_COLOUR := Color("ffca83")
## The lights of V6's setting, and whether windows and lamps are on in each: at the blue hour alone, as in the V3 study.
const LIGHTS := {"day": false, "overcast": false, "dusk": true, "morning": false}

## Why nothing is dressed, or "" when the sites were read. Read only.
var problem := ""
## Whether the windows and lamps are on. Change it with `set_lamps_lit()`.
var lamps_lit := false
## The provider of the kits, or null when there are no sites. It is registered with the `VisualCells` node while this node is
## in the tree and not `stood_down`. Read only.
var provider: Provider
## True while something else dresses the streets: the V3 study (`v3/winter.gd`), which builds one of its own. Every kit goes
## at once, and they stream in again when it turns false. The other providers' cells stay.
var stood_down := false:
	set(on):
		stood_down = on
		_register(is_inside_tree() and not on)

var _cells: Node3D
var _city_light: Node
var _registered := false
var _terrain: Node
var _lamps := {}          # cell -> PackedVector3Array of its lamps' heads, while it is up
var _lights: Array[OmniLight3D] = []
var _meshes: Array[Mesh] = []
var _glass: ShaderMaterial
var _sign: ShaderMaterial


## Adds a `StreetDetail` node under the `VisualCells` node `cells` and registers it there. `folder` holds the sites. Returns the
## node whether or not there were any, so a light can always be set on it.
static func attach(cells: Node3D, folder := SITES) -> Node3D:
	var detail: Node3D = load("res://scripts/street_detail.gd").new()
	detail.name = NODE
	detail._open(cells, folder)
	cells.add_child(detail)
	return detail


## Says what is wrong with a street-site index, or "" when its cells, layout, origin and classes are the ones read here.
static func index_problem(index: Variant) -> String:
	if not index is Dictionary:
		return "no index"
	var why := VisualCells.mismatch(index)
	if why != "":
		return why
	if not _is(index.get("format_version"), FORMAT_VERSION):
		return "format_version is %s, not %d: run make city FROM=57" % [index.get("format_version"), FORMAT_VERSION]
	if not _is(index.get("shard_m"), VisualCells.TILE_M) or not _is(index.get("tile_cells"), VisualCells.CELLS_PER_TILE):
		return "tiles of %s cells and %s m" % [index.get("tile_cells"), index.get("shard_m")]
	for key: String in ORIGIN:
		if not index.get("origin") is Dictionary or not _is(index.origin.get(key), ORIGIN[key]):
			return "another origin"
	for key: String in CLASS_CODES:
		if not index.get("class_codes") is Dictionary or not _is(index.class_codes.get(key), CLASS_CODES[key]):
			return "other class codes"
	if not index.get("tiles") is Array:
		return "no tiles"
	for tile: Variant in index.tiles:
		if not _is_tile(tile):
			return "tile %s has no mask of 64 hex digits: run make city FROM=57" % [tile.slice(0, 2) if tile is Array else tile]
	return ""


# Whether an entry of `tiles` is `[tx, tz, cells, sites, roofs, mask]`.
static func _is_tile(t: Variant) -> bool:
	return t is Array and t.size() == 6 and t.slice(0, 2).all(func(n: Variant) -> bool: return n is float or n is int) \
			and t[5] is String and t[5].length() == 64 and t[5].lstrip("0123456789abcdef") == ""


static func _is(a: Variant, b: float) -> bool:
	return (a is float or a is int) and float(a) == b


## Turns the windows and lamps on or off for one of `LIGHTS`, V6's light setting. Returns false, changing nothing, for a
## light it doesn't know.
func apply_light(mode: String) -> bool:
	if not LIGHTS.has(mode):
		push_warning("street detail: no light %s" % mode)
		return false
	set_lamps_lit(LIGHTS[mode])
	return true


## Turns every window and lamp on or off at once: two uniforms and the pool of lights, however many cells are up.
func set_lamps_lit(on: bool) -> void:
	lamps_lit = on
	for mat: ShaderMaterial in [_glass, _sign]:
		if mat:
			mat.set_shader_parameter("lit", 1.0 if on else 0.0)
	var cam: Node3D = _cells.camera() if is_inside_tree() and is_instance_valid(_cells) else null
	light_lamps(cam.global_position if cam else Vector3.INF)


## Moves the pool's lights to the lamps nearest to `at`, and puts the rest out. `_process` calls it.
func light_lamps(at: Vector3) -> void:
	var near := []
	if lamps_lit and at.is_finite():
		for cell: Vector2i in _lamps:
			if VisualCells.distance_to_cell(Vector2(at.x, at.z), cell) < HALO_REACH_M + Kits.LAMP_REACH_M:
				for head: Vector3 in _lamps[cell]:
					var d := at.distance_to(head)
					if d < HALO_REACH_M:
						near.append([d, head])
		near.sort()
	_light_air(near)
	near = near.filter(func(l: Array) -> bool: return l[0] < LAMP_REACH_M)
	while _lights.size() < mini(near.size(), LAMP_CAP):
		_lights.append(_new_light())
	# The first lamp left out sets the distance at which the others' lights have faded to nothing.
	var edge: float = near[LAMP_CAP][0] if near.size() > LAMP_CAP else LAMP_REACH_M
	for i in _lights.size():
		var on := i < near.size()
		_lights[i].visible = on
		if on:
			_lights[i].global_position = near[i][1]
			_lights[i].light_energy = LAMP_ENERGY * (1.0 - smoothstep(edge - LAMP_FADE_M, edge, near[i][0]))


# The halos of the lamps in `near`, each its distance and its head, nearest first.
func _light_air(near: Array) -> void:
	var edge: float = near[Lens.MOST_LAMPS][0] if near.size() > Lens.MOST_LAMPS else HALO_REACH_M
	var halos := PackedFloat32Array()
	for l: Array in near.slice(0, Lens.MOST_LAMPS):
		var head: Vector3 = l[1]
		halos.append_array([head.x, head.y, head.z, LAMP_ENERGY * (1.0 - smoothstep(edge - HALO_FADE_M, edge, l[0]))])
	Lens.lamps = halos


## How many of the pool's lights are on.
func lights_on() -> int:
	return _lights.filter(func(l: OmniLight3D) -> bool: return l.visible).size()


func _enter_tree() -> void:
	process_priority = 101  # after the cells have followed the camera
	_register(not stood_down)
	# seattle.gd gives the map its light before these kits. A world without one keeps the day.
	_city_light = _cells.get_parent().get_node_or_null(CityLight.NODE)
	if _city_light:
		_city_light.lit.connect(apply_light)
	apply_light(_city_light.light if _city_light else "day")


func _exit_tree() -> void:
	_register(false)
	if is_instance_valid(_city_light):
		_city_light.lit.disconnect(apply_light)
	_city_light = null


# Registers the provider with the cells, or takes it back with every kit and light it has up.
func _register(on: bool) -> void:
	if provider == null or on == _registered:
		return
	_registered = on
	if not on:
		_cells.remove_provider(PROVIDER)
		light_lamps(Vector3.INF)
	elif not _cells.add_provider(PROVIDER, provider):
		_registered = false
		provider = null
		problem = "refused by the near-detail cells"


func _process(_delta: float) -> void:
	if not lamps_lit:
		return
	var cam: Node3D = _cells.camera()
	light_lamps(cam.global_position if cam else Vector3.INF)


# Reads the index and makes what every cell shares.
func _open(cells: Node3D, folder: String) -> void:
	_cells = cells
	var root := cells.get_parent()
	_terrain = root.get_node_or_null("Terrain3D") if root else null
	var path := folder.path_join("index.json")
	if not FileAccess.file_exists(path):
		problem = "no street sites in %s (make city FROM=57)" % folder
		return
	var index: Variant = Tiles.read_json(path)
	problem = index_problem(index)
	if problem != "":
		push_warning("street detail: %s refused: %s" % [path, problem])
		return
	_make_meshes()
	provider = Provider.new(self, index, Tiles.new(folder, _runs(root)))


# The courses' lines in plan, which lamp posts keep clear of.
static func _runs(root: Node) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var courses := root.get_node_or_null("Courses") if root else null
	for path in (courses.get_children() if courses else []):
		if path is Path3D and path.curve != null:
			var line := PackedVector2Array()
			for i in path.curve.point_count:
				var p: Vector3 = path.transform * path.curve.get_point_position(i)
				line.append(Vector2(p.x, p.z))
			out.append(line)
	return out


func _make_meshes() -> void:
	var paint := Look.painted({"roughness": 0.7, "snow": 1.0})
	_glass = ShaderMaterial.new()
	_glass.shader = load("res://shaders/street_glass.gdshader")
	var snow := ShaderMaterial.new()
	snow.shader = load("res://shaders/street_snow.gdshader")
	_sign = ShaderMaterial.new()
	_sign.shader = load("res://shaders/street_sign.gdshader")
	var painted := BoxMesh.new()
	painted.material = paint
	var glazed := BoxMesh.new()
	glazed.material = _glass
	var heap := _heap_mesh()
	heap.surface_set_material(0, snow)
	var words := _word_mesh()
	words.surface_set_material(0, _sign)
	_meshes = [painted, painted, glazed, heap, words, painted]


# V3's windrow, 1 m long and wide and 1 m high: its ends and sides taper into the ground, and its crest leans to the wall.
static func _heap_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 11:
		var u := i / 5.0 - 1.0
		for j in 7:
			var v := j / 3.0 - 1.0
			var y := (1.0 - u * u * u * u) * (1.0 - v * v) * (1.0 - 0.32 * v)
			st.add_vertex(Vector3(u / 2.0, y / 1.044, v / 2.0))  # the profile's highest point is 1.044
	for i in 10:
		for j in 6:
			var k := i * 7 + j
			for index: int in [k, k + 7, k + 1, k + 1, k + 7, k + 8]:
				st.add_index(index)
	st.generate_normals()
	return st.commit()


# Every word of Kits.WORDS in one mesh, each vertex with its word's number in UV2.x (shaders/street_sign.gdshader).
static func _word_mesh() -> ArrayMesh:
	var at := PackedVector3Array()
	var normals := PackedVector3Array()
	var word := PackedVector2Array()
	for i in Kits.WORDS.size():
		var text := TextMesh.new()
		text.text = Kits.WORDS[i]
		text.font_size = 64
		text.pixel_size = 0.007 if i == Kits.Style.HOTEL else 0.0068
		text.depth = 0.0
		text.curve_step = 2.0
		text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var arrays := text.get_mesh_arrays()
		var from: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for k in index:
			at.append(from[k])
			normals.append(Vector3.BACK)
			word.append(Vector2(i, 0.0))
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = at
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_TEX_UV2] = word
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return mesh


func _new_light() -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = LAMP_COLOUR
	l.omni_range = LAMP_RANGE_M
	l.shadow_enabled = false
	l.visible = false
	add_child(l)
	return l


# Shows a cell's pieces: a node for the cell, and one under it for each batch that has any.
func _show(cell: Vector2i, pile: Kits.Pile) -> Node3D:
	var node := Node3D.new()
	node.name = "street_%d_%d" % [cell.x, cell.y]
	node.position = pile.origin
	var heads := _stand_lamps(pile)
	for batch in Kits.BATCHES:
		if pile.rows[batch].is_empty():
			continue
		var covers := pile.bounds[batch]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = batch == Kits.Batch.SIGN
		mm.mesh = _meshes[batch]
		mm.custom_aabb = covers
		mm.instance_count = pile.count(batch)
		mm.buffer = pile.rows[batch]
		var mmi := MultiMeshInstance3D.new()
		mmi.name = Kits.Batch.find_key(batch).to_pascal_case()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if batch in SHADOWED else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		# Godot measures to the middle of what the batch covers. A tower's roof has its middle far over the street, so both
		# ends of the fade are the slants to there from a viewer `VIEWER_M` up, who is nearer it than one on the ground.
		var over := maxf(_height_over_ground(pile.origin + covers.get_center(), covers.size.y / 2.0) - VIEWER_M, 0.0)
		var near := Vector2(RANGES[batch].x - RANGES[batch].y, over).length()
		var far := Vector2(RANGES[batch].x + RANGES[batch].y, over).length()
		mmi.visibility_range_end = (near + far) / 2.0
		mmi.visibility_range_end_margin = (far - near) / 2.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		node.add_child(mmi)
	add_child(node)
	if not heads.is_empty():
		_lamps[cell] = heads
	return node


# How high `at` is over the terrain under it (m), or `otherwise` without a terrain there.
func _height_over_ground(at: Vector3, otherwise: float) -> float:
	var ground: float = _terrain.data.get_height(at) if is_instance_valid(_terrain) else NAN
	return otherwise if is_nan(ground) else maxf(at.y - ground, 0.0)


# Stands a cell's lamps on the terrain, which their site only knows to 3 m from the wall, and returns their heads. One whose
# ground is more than 2 m off that slope is on something else, a bank or a wall, and goes. Without a terrain the slope stays.
func _stand_lamps(pile: Kits.Pile) -> PackedVector3Array:
	var heads := PackedVector3Array()
	for lamp in pile.lamps:
		var up := 0.0
		if is_instance_valid(_terrain):
			var base: Vector3 = pile.origin + lamp.base
			up = _terrain.data.get_height(base) - base.y
		var stands := absf(up) <= 2.0  # and not NaN, where the terrain has a hole
		for part: Array in lamp.rows:
			for row in range(part[1], part[2]):
				for i in ([] if stands else range(12)):
					pile.rows[part[0]][row * Kits.STRIDE + i] = 0.0
				if stands:
					pile.rows[part[0]][row * Kits.STRIDE + 7] += up
			if stands:
				pile.bounds[part[0]] = pile.bounds[part[0]].merge(AABB(pile.bounds[part[0]].position + Vector3.UP * up, pile.bounds[part[0]].size))
		if stands:
			heads.append(pile.origin + lamp.head + Vector3.UP * up)
	return heads


func _hide(cell: Vector2i, node: Node3D) -> void:
	_lamps.erase(cell)
	node.free()  # a grandchild of VisualCells, which is never in the middle of leaving when it lets a cell go


## The tile files, parsed and dealt (`Kits.deal()`). Any thread may ask for one. The last few are kept, and two threads
## that want the same one read it once: the second waits for the first, and a third after another tile doesn't.
class Tiles extends RefCounted:
	## Tiles read so far.
	var parses := 0
	## Longest a tile took to read and deal (us).
	var slowest_usec := 0
	var _folder: String
	var _runs: Array
	var _lock := Mutex.new()
	var _kept := {}  # tile -> Tile, the one asked for longest ago first

	func _init(folder: String, runs: Array = []) -> void:
		_folder = folder
		_runs = runs

	## The dealt cells of a tile, `"cx,cz"` -> `{"sites", "roofs"}`. Empty where its file is missing or not what the index promised.
	func cells(tile: Vector2i) -> Dictionary:
		_lock.lock()
		var t: Tile = _kept.get(tile)
		if t == null:
			t = Tile.new()
		_kept.erase(tile)
		_kept[tile] = t  # now the last one asked for
		while _kept.size() > TILES_KEPT:
			_kept.erase(_kept.keys()[0])  # a thread still reading it keeps it until it is done
		_lock.unlock()
		t.lock.lock()
		if not t.read:
			var t0 := Time.get_ticks_usec()
			t.cells = _read(tile)
			t.read = true
			_lock.lock()
			parses += 1
			slowest_usec = maxi(slowest_usec, Time.get_ticks_usec() - t0)
			_lock.unlock()
		var out := t.cells
		t.lock.unlock()
		return out

	## Tiles kept now.
	func kept() -> int:
		_lock.lock()
		var n := _kept.size()
		_lock.unlock()
		return n

	## Reads a JSON file, or returns null for one that isn't there or isn't JSON.
	static func read_json(path: String) -> Variant:
		var f := FileAccess.open(path, FileAccess.READ)
		var json := JSON.new()
		return json.data if f != null and json.parse(f.get_as_text()) == OK else null

	func _read(tile: Vector2i) -> Dictionary:
		var file: Variant = read_json(_folder.path_join("tile_%d_%d.json" % [tile.x, tile.y]))
		if not file is Dictionary or VisualCells.mismatch(file) != "" or file.get("format_version") != float(FORMAT_VERSION) \
				or not file.get("cells") is Dictionary:
			push_warning("street detail: tile %s can't be read" % tile)
			return {}
		Kits.deal(file.cells, _runs)
		return file.cells


class Tile extends RefCounted:
	var lock := Mutex.new()
	var read := false
	var cells := {}


## One cell's build on a worker thread. It always answers with itself, never null, unless it was told to stop: a payload
## reaches `activate` or `discard`, where its task is waited for, and a null one reaches neither.
class Job extends RefCounted:
	var ticket: VisualCells.Ticket
	var tiles: Tiles
	var pile: Kits.Pile
	var task := -1
	var answered := false   # written by the worker, read after waiting for it
	var node: Node3D        # while the cell is up
	var usec := 0

	func _init(t: VisualCells.Ticket, from: Tiles) -> void:
		ticket = t
		tiles = from

	func run() -> void:
		if ticket.is_cancelled():
			return
		var cell := ticket.cell
		var here: Dictionary = tiles.cells(VisualCells.tile_of(cell)).get("%d,%d" % [cell.x, cell.y], {})
		var t0 := Time.get_ticks_usec()
		var rect := VisualCells.cell_rect(cell)
		var sites: Array = here.get("sites", [])
		var roofs: Array = here.get("roofs", [])
		var level: float = sites[0].at[1] if not sites.is_empty() else (roofs[0].at[1] if not roofs.is_empty() else 0.0)
		pile = Kits.Pile.new(Vector3(rect.position.x, level, rect.position.y))
		for site: Dictionary in sites:
			if ticket.is_cancelled():
				return
			Kits.dress(pile, site)
		for roof: Dictionary in roofs:
			Kits.crown(pile, roof)
		usec = Time.get_ticks_usec() - t0
		answered = true
		ticket.finish(self, pile.bytes())


## The street kits as `VisualCells` asks for them.
class Provider extends VisualCells.Provider:
	## The tile files.
	var tiles: Tiles
	## Cells taken down because their data had nothing to show, which `has_cell()` then says.
	var bare := {}
	var _detail: Node3D
	var _index: Dictionary
	var _masks := {}  # tile -> its mask's 32 bytes, the most significant first
	var _jobs := {}   # generation -> Job, until its task has been waited for

	func _init(detail: Node3D, index: Dictionary, from: Tiles) -> void:
		_detail = detail
		tiles = from
		_index = {"grid": index.grid}
		for t: Array in index.tiles:  # whole, or index_problem() has refused them
			_masks[Vector2i(int(t[0]), int(t[1]))] = String(t[5]).hex_decode()

	func metadata() -> Dictionary:
		return _index

	## Reads the cell's bit of its tile's mask, bit (cz - tz * 16) * 16 + (cx - tx * 16), in memory.
	func has_cell(cell: Vector2i) -> bool:
		var tile := VisualCells.tile_of(cell)
		var mask: Variant = _masks.get(tile)
		if mask == null or bare.has(cell):
			return false
		var local := cell - tile * VisualCells.CELLS_PER_TILE
		var bit := local.y * VisualCells.CELLS_PER_TILE + local.x
		return mask[31 - (bit >> 3)] >> (bit & 7) & 1 == 1

	## Builds whose task hasn't been waited for yet.
	func waiting() -> int:
		return _jobs.size()

	func build(ticket: VisualCells.Ticket) -> void:
		var job := Job.new(ticket, tiles)
		_jobs[ticket.generation] = job
		job.task = WorkerThreadPool.add_task(job.run, false, "street detail")

	func cancel(ticket: VisualCells.Ticket) -> bool:
		var job := _join(ticket.generation)
		return job == null or not job.answered  # an answer already given is on its way to discard()

	func activate(cell: Vector2i, payload: Variant) -> void:
		var job: Job = payload
		_join(job.ticket.generation)
		if job.pile.is_empty():  # none of its sites took a kit: let go of the cell, for one that has something
			bare[cell] = true
			_detail._cells.request_replan()
			return
		job.node = _detail._show(cell, job.pile)
		job.pile = null  # the MultiMeshes have it now

	func evict(cell: Vector2i, payload: Variant) -> void:
		var job: Job = payload
		if job.node != null:
			_detail._hide(cell, job.node)
			job.node = null

	func discard(_cell: Vector2i, payload: Variant) -> void:
		_join(payload.ticket.generation)

	# Waits for a build's task, once. Godot 4.7.2 crashes on quitting with one nobody waited for.
	func _join(generation: int) -> Job:
		var job: Job = _jobs.get(generation)
		if job != null:
			WorkerThreadPool.wait_for_task_completion(job.task)
			_jobs.erase(generation)
		return job
