# Headless check of Seattle's snow surface (scripts/snow_surface.gd, task V10):
#   - snow_mask, the return line of shaders/snow.gdshaderinc itself, on every colour the two exporters and the
#     landmarks paint the ground, read from the pipeline's files;
#   - the splice on the shader this Terrain3D generates: one of each include however often it runs, and nothing for a
#     shader whose anchors are missing, doubled, or already lit;
#   - a small Terrain3D dressed, undressed and dressed again: the terrain wears the same material throughout, which comes
#     back as it was, parameters included, and the V3 study's changes to the snow leave with it;
#   - two instances of one map scene at once, which share its material: the snow stays until the second of them leaves, in
#     either order, and then the material is as built; also with the terrain freed before its surface, and for a copy of a
#     dressed material, whose override is no built state;
#   - the fallbacks: no generated shader, or a changed one, leaves the map's material as it was;
#   - Seattle dressed by seattle.gd on High and Ultra and plain on Low and Medium, switched live between them: the map's
#     material comes back as it was, Terrain3D's collision body is the one it entered with, the surface's parameters go on again, a custom mix follows its shadow tier, and the
#     V3 study's pinned surface stays through a preset change;
#   - every colour a pipeline module paints on the ground is classified in this file, so a new one can't go unchecked;
#   - Seattle's heights as they were, then a second Seattle unchanged. The ski areas' ground is tools/test_resort_winter.gd's.
# Headless compiles no shader: look at the snow on a display after changing one.
#   godot --headless --path game --script res://tools/test_snow.gd
extends SceneTree

const SnowSurface = preload("res://scripts/snow_surface.gd")
const SettingsScript = preload("res://scripts/settings.gd")
const Winter = preload("res://v3/winter.gd")
const Scratch = preload("res://tools/scratch.gd")

const CITY := "50_export_engine.py"
const AREAS := "r50_export.py"
## The ground's colours by the pipeline file that names them. Snow takes the surface; the rest keeps its own look.
const SNOW := {CITY: ["SNOW", "GROOMED", "BARE"], AREAS: ["SNOW", "GROOMED"]}
const NOT_SNOW := {
	CITY: ["SHORE", "CANOPY"],
	AREAS: ["ROCK", "ROAD", "CANOPY"],
	"campus.py": ["RS_BRICK", "RS_STEPS", "RS_BAND", "QUAD_PATH", "PETALS", "DRUM_LINER"],
	"west_seattle.py": ["BRICK_PAVERS"],
	"fremont.py": ["DIRT"],
}
## Colman Dock's deck, the one ground paint written as a literal.
const DOCK_FILE := "waterfront.py"
const DOCK := "(?m)^    paint = \\[\\[\\[(\\d+), (\\d+), (\\d+)\\]"

## Pipeline files that write `ground_paint`; a new one has to be added here, and its colours to the tables above.
const PAINTERS := ["50_export_engine.py", "campus.py", "fremont.py", "gasworks.py", "seattle_center.py", "waterfront.py", "west_seattle.py"]

var _ok := true


## Terrain3D's material as snow_surface.gd uses it, generating whatever shader code it is given.
class FakeMaterial extends Resource:
	@export var generates := ""
	@export var _shader_parameters := {}
	@export var shader_override: Shader
	@export var shader_override_enabled := false:
		set(on):
			shader_override_enabled = on
			if on and generates != "":
				shader_override = Shader.new()
				shader_override.code = generates

	func set_shader_param(key: StringName, value: Variant) -> void:
		_shader_parameters[key] = value


class FakeTerrain extends Node:
	var material: Resource


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	_mask_checks()
	_paint_checks()
	var code: String = await _terrain_checks()
	_splice_checks(code)
	_fallback_checks(code)
	await _overlap_checks()
	await _map_checks()
	print("snow: %s, %.1fs" % ["PASS" if _ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if _ok else 1)


func _mask_checks() -> void:
	var line := _find("(?s)float pr_snow_mask\\(vec3 c\\) \\{\\s*return ([^;]*);\\s*\\}", FileAccess.get_file_as_string("res://shaders/snow.gdshaderinc"))
	var mask := Expression.new()
	if not _check("snow_mask is one expression this can evaluate", line != null and mask.parse(line.get_string(1), ["c"]) == OK):
		return
	for group in [[SNOW, 1.0], [NOT_SNOW, 0.0]]:
		for file in group[0]:
			var text := _pipeline(file)
			for key in group[0][file]:
				_mask_check(mask, "%s %s" % [file, key], _find("(?m)^%s = \\((\\d+), (\\d+), (\\d+)\\)" % key, text), group[1])
	_mask_check(mask, "%s Colman Dock" % DOCK_FILE, _find(DOCK, _pipeline(DOCK_FILE)), 0.0)


## Every named colour the exporters define or a module hands them as `ground_paint` is in SNOW or NOT_SNOW above, so
## _mask_checks() has classified it. A module that paints a colour nobody classified would otherwise be dressed or left
## plain by whatever the mask happens to make of it.
func _paint_checks() -> void:
	var known := {}
	for group in [SNOW, NOT_SNOW]:
		for file in group:
			for key in group[file]:
				known[key] = true
	var constant := RegEx.create_from_string("(?m)^([A-Z][A-Z_0-9]*) = \\(\\d+, \\d+, \\d+\\)")
	var painted := RegEx.create_from_string("\\[list\\(([A-Z][A-Z_0-9]*)\\),")
	var missing := []
	var unlisted := []
	for file in DirAccess.get_files_at(ProjectSettings.globalize_path("res://").path_join("../pipeline")):
		if not file.ends_with(".py"):
			continue
		var text := _pipeline(file)
		if file in [CITY, AREAS]:
			for m in constant.search_all(text):
				if not known.has(m.get_string(1)):
					missing.append("%s %s" % [file, m.get_string(1)])
		if text.contains("ground_paint"):
			if not file in PAINTERS:
				unlisted.append(file)
			for m in painted.search_all(text):
				if not known.has(m.get_string(1)):
					missing.append("%s %s" % [file, m.get_string(1)])
	_check("every ground colour of both exporters and the modules is classified (missing: %s)" % [missing], missing.is_empty())
	_check("every pipeline file that writes ground_paint is one the check reads (not listed: %s)" % [unlisted], unlisted.is_empty())


func _mask_check(mask: Expression, what: String, rgb: RegExMatch, want: float) -> void:
	if rgb == null:
		_check("%s: colour found in the pipeline" % what, false)
		return
	var c := Color8(int(rgb.get_string(1)), int(rgb.get_string(2)), int(rgb.get_string(3))).srgb_to_linear()
	var got = mask.execute([c])
	_check("%s (%s, %s, %s): snow_mask %s, want %d" % [what, rgb.get_string(1), rgb.get_string(2), rgb.get_string(3), got, want],
			not mask.has_execute_failed() and is_equal_approx(got, want))


func _pipeline(file: String) -> String:
	return FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../pipeline").path_join(file))


func _find(pattern: String, text: String) -> RegExMatch:
	return RegEx.create_from_string(pattern).search(text)


## Returns the shader code this Terrain3D generates.
func _terrain_checks() -> String:
	var map := Node3D.new()
	var terrain := Terrain3D.new()
	terrain.name = "Terrain3D"
	map.add_child(terrain)
	get_root().add_child(map)
	await process_frame
	var own: Terrain3DMaterial = terrain.material
	own.set_shader_param("bias_distance", 321.0)
	var before := _state(own)
	var surface := SnowSurface.attach(map)
	_check("dressed: the map's material, with one of each include", surface.is_dressed() and terrain.material == own
			and _includes(terrain.material) == [1, 1] and _param(terrain.material, "bias_distance") == 321.0)
	_check("attached again: the same surface", SnowSurface.attach(map) == surface and map.get_children().filter(func(c: Node) -> bool: return c.get_script() == SnowSurface).size() == 1)

	surface.set_light_params({"pr_sss": Color(1, 0, 0), "pr_snow_scale": 0.5, "pr_everywhere": 0.25})
	_check("day puts back the tint a light changed and leaves the scale and the study's setting alone", surface.apply_light("day")
			and _param(terrain.material, "pr_sss") == SnowSurface.PARAMS.pr_sss and _param(terrain.material, "pr_snow_scale") == 0.5
			and _param(terrain.material, "pr_everywhere") == 0.25 and surface.params.pr_sss == SnowSurface.PARAMS.pr_sss)
	surface.set_light_params({"pr_snow_scale": 1.0, "pr_everywhere": 0.0})
	_check("dusk, then day: the glints come back", surface.apply_light("dusk") and _param(terrain.material, "pr_glint") == SnowSurface.LIGHTS.dusk.pr_glint
			and surface.apply_light("day") and _param(terrain.material, "pr_glint") == 1.0)
	_check("overcast: fewer glints", surface.apply_light("overcast") and _param(terrain.material, "pr_glint") == SnowSurface.LIGHTS.overcast.pr_glint)
	_check("a light or parameter it doesn't know changes nothing", not surface.apply_light("noon")
			and not _sets(surface, {"pr_nonsense": 1.0}) and _param(terrain.material, "pr_glint") == SnowSurface.LIGHTS.overcast.pr_glint)
	var winter := Winter.new()
	map.add_child(winter)
	await winter._snow(map, "dusk")
	_check("the V3 study dresses every pixel of the same surface", _param(terrain.material, "pr_everywhere") == 1.0
			and is_equal_approx(_param(terrain.material, "pr_glint"), SnowSurface.LIGHTS.dusk.pr_glint) and _includes(terrain.material) == [1, 1])
	winter.free()
	_check("and leaves it as it was", _param(terrain.material, "pr_everywhere") == 0.0
			and _param(terrain.material, "pr_glint") == SnowSurface.LIGHTS.overcast.pr_glint)

	map.remove_child(surface)
	_check("removed: the map's own material, as it was", not surface.is_dressed() and terrain.material == own and _state(own) == before)
	map.add_child(surface)
	_check("added again: one of each include, the light kept", _includes(terrain.material) == [1, 1]
			and _param(terrain.material, "pr_glint") == SnowSurface.LIGHTS.overcast.pr_glint)
	surface.free()
	_check("freed: the map's own material, as it was", terrain.material == own and _state(own) == before)
	own.shader_override_enabled = true
	var code: String = own.shader_override.code
	map.free()
	return code


func _splice_checks(code: String) -> void:
	var once := SnowSurface.splice_shader_code(code)
	if not _check("the generated shader takes the splice", once.count(SnowSurface.SURFACE_INCLUDE) == 1 and once.count(SnowSurface.LIGHT_INCLUDE) == 1):
		return
	_check("the snow goes in ahead of fragment(), at its end and after it", once.find(SnowSurface.SURFACE_INCLUDE) < once.find(SnowSurface.FRAGMENT)
			and once.find(SnowSurface.TAIL) < once.find("pr_snow = ") and once.find("pr_snow = ") < once.find(SnowSurface.LIGHT_INCLUDE))
	_check("nothing Terrain3D wrote is lost", once.replace(SnowSurface.SURFACE_INCLUDE + "\n\n", "").replace("\n" + SnowSurface.DRESS, "")
			.replace("\n" + SnowSurface.LIGHT_INCLUDE + "\n", "").replace(SnowSurface.STILL_NUMBERS, "").replace(SnowSurface.STILL, "") == code)
	_check("spliced again: unchanged", SnowSurface.splice_shader_code(once) == once)
	_check("one include without the other: no splice, not a second copy", SnowSurface.splice_shader_code(once.replace(SnowSurface.LIGHT_INCLUDE, "")) == ""
			and SnowSurface.splice_shader_code(once.replace(SnowSurface.SURFACE_INCLUDE, "")) == ""
			and SnowSurface.splice_shader_code(code + "\n" + SnowSurface.SURFACE_INCLUDE) == ""
			and SnowSurface.splice_shader_code(code + "\n" + SnowSurface.LIGHT_INCLUDE) == "")
	_check("pr_snow_scale scales the mask in the dressing and is declared by the include", SnowSurface.DRESS.contains("* pr_snow_scale;")
			and FileAccess.get_file_as_string("res://shaders/snow.gdshaderinc").contains("uniform float pr_snow_scale = 1.0;"))
	for anchor in [SnowSurface.VERTEX, SnowSurface.PLACED, SnowSurface.FRAGMENT, SnowSurface.REGION, SnowSurface.MIP, SnowSurface.COLOR_MAP, SnowSurface.TAIL]:
		_check("no \"%s\", or two: no splice" % anchor.strip_edges(), SnowSurface.splice_shader_code(code.replace(anchor, "")) == ""
				and SnowSurface.splice_shader_code(code + anchor) == "")
	_check("a shader with its own light(), or no code: no splice", SnowSurface.splice_shader_code(code + "void light() {}") == ""
			and SnowSurface.splice_shader_code("") == "")


func _fallback_checks(code: String) -> void:
	for row in [["no generated shader", "", false], ["a changed shader", code.replace(SnowSurface.TAIL, ""), false], ["the shader it knows", code, true]]:
		var map := Node3D.new()
		var terrain := FakeTerrain.new()
		terrain.name = "Terrain3D"
		var own := FakeMaterial.new()
		own.generates = row[1]
		own._shader_parameters = {"bias_distance": 321.0}
		terrain.material = own
		map.add_child(terrain)
		get_root().add_child(map)
		var surface := SnowSurface.attach(map)
		surface.apply_light("dusk")  # harmless on a surface that couldn't dress
		_check("%s: %s" % [row[0], "dressed" if row[2] else "the map's material stays as it was"],
				surface.is_dressed() == row[2] and (own.shader_override != null) == row[2] and own.shader_override_enabled == row[2])
		surface.free()
		_check("  and its material is as it was", terrain.material == own and own._shader_parameters == {"bias_distance": 321.0}
				and own.shader_override == null and not own.shader_override_enabled)
		map.free()
	var empty := Node3D.new()
	_check("a map with no terrain gets no surface", SnowSurface.attach(empty) == null and empty.get_child_count() == 0)
	empty.free()


## Two instances of one small map scene, dressed together: they wear the one material its file holds.
func _overlap_checks() -> void:
	var packed := _packed_map()
	for first in 2:
		var maps := [packed.instantiate(), packed.instantiate()]
		var own: Resource = maps[0].get_node("Terrain3D").material
		for map: Node in maps:
			get_root().add_child(map)
		await process_frame
		# One of the snow's own names, saved with the map. set_shader_param() ignores a name the plain shader doesn't have.
		var saved: Dictionary = own.get("_shader_parameters").duplicate()
		saved[&"pr_glint"] = 0.5
		own.set("_shader_parameters", saved)
		var before := _state(own)
		var surfaces := maps.map(func(map: Node) -> Node: return SnowSurface.attach(map))
		var both: bool = before.params.get("pr_glint") == 0.5 and maps[1].get_node("Terrain3D").material == own and surfaces.all(func(s: Node) -> bool: return s.is_dressed()) \
				and _includes(own) == [1, 1] and _param(own, "pr_glint") == 1.0
		SnowSurface.detach(maps[first])
		var other: Node = surfaces[1 - first]
		var kept: bool = other.is_dressed() and own.shader_override_enabled and _includes(own) == [1, 1] and other.apply_light("dusk") \
				and is_equal_approx(_param(own, "pr_glint"), 0.07)
		# The first one back and gone again, over the other's snow.
		SnowSurface.attach(maps[first])
		SnowSurface.detach(maps[first])
		kept = kept and other.is_dressed() and _includes(own) == [1, 1]
		SnowSurface.detach(maps[1 - first])
		_check("two instances of one map, the %s leaving first: one splice for both, the snow stays on the other, then the material as built" % ["first", "second"][first],
				both and kept and _state(own) == before)
		for map: Node in maps:
			map.free()

	var map: Node = packed.instantiate()
	get_root().add_child(map)
	await process_frame
	var own: Resource = map.get_node("Terrain3D").material
	var before := _state(own)
	var surface := SnowSurface.attach(map)
	var copy: Resource = own.duplicate(true)
	map.get_node("Terrain3D").free()
	surface.set_light_params({"pr_glint": 0.2})
	map.free()
	_check("its terrain freed before the surface: the material as built", _state(own) == before)

	map = packed.instantiate()
	map.get_node("Terrain3D").material = copy
	get_root().add_child(map)
	await process_frame
	surface = SnowSurface.attach(map)
	var dressed: bool = surface.is_dressed() and _includes(copy) == [1, 1]
	map.free()
	_check("a copy of a dressed material: dressed, then Terrain3D's own shader and none of the snow's parameters", dressed and not copy.shader_override_enabled
			and copy.shader_override == null and SnowSurface.PARAMS.keys().all(func(key: String) -> bool: return _param(copy, key) == null))


## A map scene with a bare terrain in it.
func _packed_map() -> PackedScene:
	var map := Node3D.new()
	var terrain := Terrain3D.new()
	terrain.name = "Terrain3D"
	terrain.material = Terrain3DMaterial.new()
	map.add_child(terrain)
	terrain.owner = map
	var packed := PackedScene.new()
	packed.pack(map)
	map.free()
	return packed


## Whatever the player's saved settings or SKIATTLE_PRESET say, Seattle loads here on High, and nothing is saved over them.
func _map_checks() -> void:
	var settings = get_root().get_node("Settings")
	settings.path = Scratch.saves().path_join("settings.json")
	settings.values = SettingsScript.preset_values("high")
	settings.apply()
	var packed: PackedScene = load("res://seattle.tscn")
	var city: Node3D = packed.instantiate()
	var own: Resource = city.get_node("Terrain3D").material
	var before := _state(own)
	get_root().add_child(city)
	for i in 5:
		await process_frame
	var terrain: Terrain3D = city.get_node("Terrain3D")
	var surface := city.get_node_or_null(SnowSurface.NODE)
	if not _check("seattle.gd dresses Seattle", surface != null and surface.is_dressed() and _includes(terrain.material) == [1, 1]):
		return
	await _preset_checks(city, own, before)
	surface = city.get_node(SnowSurface.NODE)
	var dressed := _heights(terrain)
	surface.free()
	await process_frame
	_check("its heights are the same with the snow's material and the map's own (%d points)" % dressed.size(),
			dressed == _heights(terrain) and not dressed.has(NAN))
	SnowSurface.attach(city)
	city.free()
	var again: Node3D = packed.instantiate()
	_check("leaving Seattle leaves the scene's material as built", again.get_node("Terrain3D").material == own and _state(own) == before)
	again.free()


## Seattle, loaded on High, switched live by the preset: plain on Low and Medium with the map's material as it was, on one
## collision body from first to last (another would change the order Jolt meets the ground in), dressed again with its parameters on every preset but Low, the glints those of the preset's light, a
## custom mix by its shadow tier, and a surface the V3 study pinned through a change, until the study leaves. Ends on
## High, as it began (not saved to disk).
func _preset_checks(city: Node3D, own: Resource, before: Dictionary) -> void:
	var settings = get_root().get_node("Settings")
	var terrain: Terrain3D = city.get_node("Terrain3D")
	var body := terrain.collision.get_rid()
	var rows := [["low", false], ["medium", true], ["low", false], ["ultra", true], ["low", false], ["high", true]]
	for row in rows:
		settings.values = SettingsScript.preset_values(row[0])
		settings.apply()
		var on: Node = city.get_node_or_null(SnowSurface.NODE)
		var plain: bool = terrain.material == own and _state(own) == before
		_check("%s: %s" % [row[0], "the snow surface, one of each include and its parameters on" if row[1] else "plain ground, the map's own material as it was"],
				(on != null and on.is_dressed() and terrain.material == own and _includes(terrain.material) == [1, 1]
				and _param(terrain.material, "pr_glint") == SnowSurface.LIGHTS[SettingsScript.PRESETS[row[0]].light].pr_glint
				and _param(terrain.material, "pr_snow_scale") == 1.0
				and _param(terrain.material, "pr_sss") == SnowSurface.PARAMS.pr_sss) if row[1] else (on == null and plain))
	_check("all on the collision body it loaded with", body.is_valid() and terrain.collision.get_rid() == body)
	for tier in ["low", "medium", "high", "ultra"]:
		var mix := SettingsScript.preset_values("low")
		mix.shadows = tier
		settings.values = mix
		settings.apply()
		_check("a Low preset with %s shadows: %s" % [tier, "plain" if tier == "low" else "snow"],
				(city.get_node_or_null(SnowSurface.NODE) != null) == (tier != "low"))
	settings.values = SettingsScript.preset_values("low")
	settings.apply()
	var winter := Winter.new()
	city.add_child(winter)
	await winter._snow(city, "dusk")
	var study: Node = city.get_node_or_null(SnowSurface.NODE)
	_check("V3 stage 5 on Low: the snow, every pixel", study != null and study.is_dressed() and _param(terrain.material, "pr_everywhere") == 1.0)
	settings.apply()
	_check("and a preset change leaves it", city.get_node_or_null(SnowSurface.NODE) == study and study.is_dressed())
	winter.free()
	await process_frame
	_check("until the study leaves: plain ground again, with no preset change", city.get_node_or_null(SnowSurface.NODE) == null and terrain.material == own and _state(own) == before)
	settings.values = SettingsScript.preset_values("high")
	settings.apply()
	winter = Winter.new()
	city.add_child(winter)
	await winter._snow(city, "dusk")
	settings.values = SettingsScript.preset_values("low")
	settings.apply()
	winter.free()
	await process_frame
	_check("a study begun on High, over the map's own surface, that leaves on Low: plain ground", city.get_node_or_null(SnowSurface.NODE) == null
			and terrain.material == own and _state(own) == before)
	winter = Winter.new()
	city.add_child(winter)
	await winter._snow(city, "dusk")
	settings.values = SettingsScript.preset_values("high")
	settings.apply()
	winter.free()
	await process_frame
	var back: Node = city.get_node_or_null(SnowSurface.NODE)
	_check("a study begun on Low that leaves on High: the map keeps the surface, its parameters as they were", back != null and back.is_dressed() and _param(terrain.material, "pr_everywhere") == 0.0)


## Terrain heights every 1.5 km across the city, as one array.
func _heights(terrain: Terrain3D) -> PackedFloat64Array:
	var h := PackedFloat64Array()
	for x in range(-6000, 6001, 1500):
		for z in range(-6000, 6001, 1500):
			h.append(terrain.data.get_height(Vector3(x, 0, z)))
	return h


## Everything a splice could leave behind on a Terrain3DMaterial: the override and the shader parameters that are set.
## Terrain3D makes itself a new noise texture whenever it enters the tree, so an object counts by its class.
func _state(m: Resource) -> Dictionary:
	var set_params := {}
	var all: Dictionary = m.get("_shader_parameters")
	for key in all:
		if all[key] != null:
			set_params[key] = all[key].get_class() if all[key] is Object else all[key]
	return {"params": set_params, "enabled": m.shader_override_enabled, "shader": m.shader_override}


## A shader parameter as the material holds it. get_shader_param() asks the renderer, and headless has none.
func _param(m: Resource, key: StringName) -> Variant:
	return m.get("_shader_parameters").get(key)


func _includes(m: Resource) -> Array:
	var code: String = m.shader_override.code
	return [code.count(SnowSurface.SURFACE_INCLUDE), code.count(SnowSurface.LIGHT_INCLUDE)]


## Whether setting `changes` added any of them to the surface's parameters.
func _sets(surface: Node, changes: Dictionary) -> bool:
	surface.set_light_params(changes)
	return changes.keys().any(func(k: String) -> bool: return surface.params.has(k))


func _check(what: String, cond: bool) -> bool:
	print("  %s: %s" % [what, "ok" if cond else "FAIL"])
	_ok = _ok and cond
	return cond
