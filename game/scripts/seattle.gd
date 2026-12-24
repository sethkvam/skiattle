extends Node3D
## Root script for the Seattle map.
##
## Applies shared materials and visibility fade distances to meshes imported from the lidar pipeline
## (buildings, landmarks, water surfaces, backdrop mountains, and tree tiles), then attaches the
## secret indoor locations via `scripts/secrets.gd`, the near-detail cell manager
## (`scripts/visual_cells.gd`) with the winter crowns (`scripts/winter_trees.gd`) and the street kits
## (`scripts/street_detail.gd`) near the camera, on every preset but Low the snow's surface via `scripts/snow_surface.gd`
## (`Settings.apply_map()` attaches and detaches it as the preset changes), and the light via `scripts/city_light.gd`,
## which `Settings.apply_map()` drives.

const Secrets = preload("res://scripts/secrets.gd")
const SnowSurface = preload("res://scripts/snow_surface.gd")
const CityLight = preload("res://scripts/city_light.gd")
const VisualCells = preload("res://scripts/visual_cells.gd")
const WinterTrees = preload("res://scripts/winter_trees.gd")
const Blossoms = preload("res://scripts/blossoms.gd")
const Needle = preload("res://scripts/needle.gd")
const StreetDetail = preload("res://scripts/street_detail.gd")
const Look = preload("res://scripts/look.gd")

## Maximum visibility range in metres for low-rise building tiles before fading out, on Low. The other presets draw them
## farther (`Settings.FACADE_DETAIL`): without its houses a hill across the water is bare snow.
const LOW_BUILDING_RANGE := 3500.0
## Maximum visibility range in metres for evergreen tree tiles before fading out.
const TREE_RANGE := 7000.0
## Maximum visibility range in metres for bare deciduous tree tiles before fading out.
const DECIDUOUS_RANGE := 3500.0


## The Space Needle's axis on the map (x and z), from its lidar fit (`pipeline/45_space_needle.py`).
const NEEDLE_AXIS := Vector2(-1345.39, -2711.29)
## Landmarks whose strong colours are brick, by their files' names. On the others such a colour is paint, tile or steel.
const BUILT_OF_BRICK: Array[String] = ["suzzallo", "kane_hall", "odegaard", "gerberding", "meany", "savery", "raitt", "miller_hall",
		"gowen", "smith_hall", "music_building", "art_building", "thomson", "founders", "red_square", "water_tower", "king_street_station",
		"union_station", "colman_pool", "high_point_library", "market_heritage"]
## The materials on the ordinary buildings and on the hand-modelled landmarks' `_facade` walls, kept so that
## `set_facade_detail()` and `set_facade_light()` change the shader's uniforms without walking any mesh.
## Null until `_ready()`, and Settings may reach the map before that.
var _building: ShaderMaterial
var _landmark: ShaderMaterial
## The Space Needle's own, which `set_facade_light()` lights with the rest.
var _needle: ShaderMaterial
## The three stadiums' stands, whose decks it lights too.
var _stands: Array[ShaderMaterial] = []
## `[lit_fraction, lit_energy]` last given to `set_facade_light()`, for the materials `_ready()` makes after it.
var _lit := [0.05, 0.0]
## How far off low-rise tiles are drawn now (m).
var _houses_m := LOW_BUILDING_RANGE


func _ready() -> void:
	var building := ShaderMaterial.new()
	building.shader = load("res://shaders/building.gdshader")
	# Landmarks modelled by hand keep their own wall colours and openings: no brick or stone tints, no arches.
	var landmark := building.duplicate() as ShaderMaterial
	landmark.set_shader_parameter("landmark", true)
	_building = building
	_landmark = landmark
	_needle = ShaderMaterial.new()
	_needle.shader = load("res://shaders/needle.gdshader")
	_needle.set_shader_parameter("axis", NEEDLE_AXIS)
	use_settings_facade_detail()  # the preset's detail from the first frame, before Settings applies anything to the map
	set_facade_light(_lit[0], _lit[1])
	var painted := Look.painted({"snow": 1.0})  # vertex colors are authored in sRGB
	var masonry := Look.painted({"snow": 1.0, "rich_grain": Look.Grain.BRICK, "warm_grain": Look.Grain.SANDSTONE})
	var two_sided := Look.painted({"snow": 1.0}, true)
	var water := _water({})
	var pool := _water({"deep": Color8(64, 150, 168), "wind": 0.3})  # Colman Pool: saltwater over a pale floor
	var backdrop := ShaderMaterial.new()
	backdrop.shader = load("res://shaders/backdrop.gdshader")
	var aoi: Array = get_meta("aoi_godot")
	backdrop.set_shader_parameter("aoi", Vector4(aoi[0], aoi[1], aoi[2], aoi[3]))
	backdrop.set_shader_parameter("vscale", get_meta("tower_scale"))

	$PugetSound.material_override = water
	for tile in $Buildings.get_children():
		for mi: MeshInstance3D in tile.find_children("*", "MeshInstance3D", true, false):
			mi.material_override = building
			if tile.name.begins_with("low_"):
				_fade_out(mi, _houses_m)
	for mi: MeshInstance3D in $Landmarks.find_children("*", "MeshInstance3D", true, false):
		var path := String(mi.get_path())
		if _in_water(mi):
			mi.material_override = pool if path.contains("pool") else water
		elif path.contains("bridges"):
			mi.material_override = two_sided
		elif path.contains("space_needle"):
			Needle.dress(mi, _needle.get_shader_parameter("axis"))
			mi.material_override = _needle
		elif path.contains("_facade"):  # landmark walls carrying the procedural window grid
			mi.material_override = landmark
		elif path.contains("backdrop"):
			mi.material_override = backdrop
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.extra_cull_margin = 4000.0  # earth curvature drops vertices below the static AABB
		elif BUILT_OF_BRICK.any(func(name: String) -> bool: return path.contains(name)):
			mi.material_override = masonry
		else:
			var stands := Look.stands(path)
			mi.material_override = painted if stands == null else stands
			if stands != null:
				stands.set_shader_parameter("lit_energy", _lit[1])
				_stands.append(stands)
	Look.dress_features(self)
	Blossoms.dress($Landmarks)
	WinterTrees.dress($Trees, $PugetSound.position.y)
	for mmi: MultiMeshInstance3D in $Trees.get_children():
		# Bare deciduous crowns (d_* tiles) become sub-pixel twigs beyond ~1.5 km, so fade them earlier.
		_fade_out(mmi, DECIDUOUS_RANGE if mmi.name.begins_with("d_") else TREE_RANGE)
	Secrets.attach(self)
	var settings := get_node_or_null("/root/Settings")
	if settings and settings.wants_snow_surface(settings.values):
		SnowSurface.attach(self)
	CityLight.attach(self)  # before the street kits, which take their light from it
	var cells := VisualCells.attach(self)
	WinterTrees.attach(cells, $Trees, $TreeCollision.origin_xz)
	StreetDetail.attach(cells)


## The building shaders, ordinary and landmark. Both are null before `_ready()`.
func building_materials() -> Array[ShaderMaterial]:
	return [_building, _landmark]


## Sets the building shader's `interiors` and `pane_wobble` (0 or 1) on both materials, and how far off houses are drawn
## (`houses_m`): what Settings gives each preset (`facade_detail()`).
func set_facade_detail(detail: Dictionary) -> void:
	var far: float = detail.get("houses_m", _houses_m)
	if far != _houses_m:
		_houses_m = far
		for tile in $Buildings.get_children():
			if tile.name.begins_with("low_"):
				for mi: MeshInstance3D in tile.find_children("*", "MeshInstance3D", true, false):
					_fade_out(mi, far)
	for mat in building_materials():
		if mat == null:
			return  # before _ready(), which asks for the preset's detail itself
		for key in ["interiors", "pane_wobble"]:
			if detail.has(key):
				mat.set_shader_parameter(key, float(detail[key]))


## Sets `set_facade_detail()` from the Settings autoload's current preset, if it has loaded.
func use_settings_facade_detail() -> void:
	var settings := get_node_or_null("/root/Settings")
	if settings != null and settings.has_method("facade_detail") and not settings.values.is_empty():
		set_facade_detail(settings.facade_detail())


## Sets how many rooms have their lights on and how brightly they shine, on both materials, without walking
## any mesh. `scripts/city_light.gd` sets them for each light; `lit_energy` is 0 by day.
func set_facade_light(lit_fraction: float, lit_energy: float) -> void:
	_lit = [lit_fraction, lit_energy]
	for mat in building_materials():
		if mat == null:
			return  # before _ready(), which sets them from _lit
		mat.set_shader_parameter("lit_fraction", lit_fraction)
		mat.set_shader_parameter("lit_energy", lit_energy)
	_needle.set_shader_parameter("lit_energy", lit_energy)
	for mat in _stands:
		mat.set_shader_parameter("lit_energy", lit_energy)


func _water(more: Dictionary) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/water.gdshader")
	for key in more:
		mat.set_shader_parameter(key, more[key])
	return mat


# Returns true if `n` belongs to a water landmark group (lakes or Colman Pool).
func _in_water(n: Node) -> bool:
	while n and n != $Landmarks:
		if n.is_in_group("water"):
			return true
		n = n.get_parent()
	return false


func _fade_out(gi: GeometryInstance3D, range_end: float) -> void:
	gi.visibility_range_end = range_end
	gi.visibility_range_end_margin = 300.0
	gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
