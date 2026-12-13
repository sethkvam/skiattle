extends Node
## Seattle's snow surface: grain, wind ridges, glints and the light inside the pack (task V10).
##
## Splices `shaders/snow.gdshaderinc` and `shaders/snow_light.gdshaderinc` into a copy of the map's
## Terrain3D material. The shader's `pr_snow_mask()` reads the terrain's colour map, so the shore, the
## canopy, the painted plazas, rock and roads keep the colour and shading the map was built with.
## Only the material changes; terrain heights, collision and the scene file stay as built.
##
## `seattle.gd` attaches one per map. The map's own material goes back on when this node leaves the
## tree, and whenever Terrain3D's generated shader no longer matches the splice.

## Node name assigned to the `SnowSurface` instance under the map root.
const NODE := "SnowSurface"
const SURFACE_INCLUDE := "#include \"res://shaders/snow.gdshaderinc\""
const LIGHT_INCLUDE := "#include \"res://shaders/snow_light.gdshaderinc\""
## Where the splice goes in Terrain3D 1.0's generated shader. Each must appear exactly once.
const FRAGMENT := "void fragment()"
const COLOR_MAP := "vec4 color_map ="
const TAIL := "\tNORMAL_MAP_DEPTH = mat.normal_map_depth;"
## The end of fragment(): snow over what Terrain3D decided, in proportion to the mask.
const DRESS := """
	// Snow surface (scripts/snow_surface.gd)
	pr_snow = max(pr_snow_mask(color_map.rgb), pr_everywhere);
	pr_wpos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	pr_footprint = sqrt(length(dFdx(pr_wpos)) * length(dFdy(pr_wpos)));
	if (pr_snow > 0.0) {
		ALBEDO *= mix(vec3(1.0), pr_wind_snow(pr_wpos.xz, pr_footprint), pr_snow);
		NORMAL = normalize(NORMAL - mat3(VIEW_MATRIX) * pr_snow_bump(pr_wpos, pr_footprint) * pr_snow);
		ROUGHNESS = mix(ROUGHNESS, 0.7, pr_snow);
		SPECULAR = mix(SPECULAR, 0.3, pr_snow);
	}
	pr_specular = SPECULAR;
"""
## The surface's shader parameters and their values with no light applied: glint strength, strength of the
## grain's normals, the tint of light that has travelled through the pack, and 1 to dress every surface
## whatever its colour (the V3 reference does).
const PARAMS := {"pr_glint": 1.0, "pr_micro": 1.0, "pr_sss": Color(0.55, 0.78, 1.0), "pr_everywhere": 0.0}
## What each light changes. Crystals mirror a sun, so the glints nearly go without one.
const LIGHTS := {
	"day": {"pr_glint": 1.0},
	"morning": {"pr_glint": 1.0},
	"dusk": {"pr_glint": 0.07},
	"overcast": {"pr_glint": 0.1},
}

## The map's Terrain3D node.
var terrain: Node
## Shader parameters in force. Change them through `set_light_params()` or `apply_light()`.
var params := PARAMS.duplicate()
# The map's own Terrain3DMaterial while the copy stands in for it, else null.
var _original: Resource


## Returns the surface on map `root`, adding one for its `Terrain3D` node the first time. Returns null on
## a map with no terrain.
static func attach(root: Node) -> Node:
	var on := root.get_node_or_null(NODE)
	if on:
		return on
	var t := root.get_node_or_null("Terrain3D")
	if t == null:
		return null
	var surface: Node = load("res://scripts/snow_surface.gd").new()
	surface.name = NODE
	surface.terrain = t
	root.add_child(surface)
	return surface


## Returns Terrain3D's generated shader `code` with the snow spliced in: `code` itself when it already has
## the snow, or "" when an anchor is missing or ambiguous.
static func splice_shader_code(code: String) -> String:
	if code.contains(SURFACE_INCLUDE) and code.contains(LIGHT_INCLUDE):
		return code
	for anchor in [FRAGMENT, COLOR_MAP, TAIL]:
		if code.count(anchor) != 1:
			return ""
	if code.contains("void light()"):
		return ""
	return code.replace(TAIL, TAIL + "\n" + DRESS).replace(FRAGMENT, SURFACE_INCLUDE + "\n\n" + FRAGMENT) \
			+ "\n" + LIGHT_INCLUDE + "\n"


## True while the terrain wears the snow.
func is_dressed() -> bool:
	return _original != null


## Sets any of `PARAMS` on the snow, now and each time it is dressed.
func set_light_params(changes: Dictionary) -> void:
	for key in changes:
		if not PARAMS.has(key):
			push_warning("snow surface: no parameter %s" % key)
			continue
		params[key] = changes[key]
		if is_dressed():
			terrain.material.set_shader_param(key, changes[key])


## Sets the snow for one of `LIGHTS` by name. Returns false, changing nothing, for a light it doesn't know.
func apply_light(light: String) -> bool:
	if not LIGHTS.has(light):
		push_warning("snow surface: no light %s" % light)
		return false
	set_light_params(LIGHTS[light])
	return true


func _enter_tree() -> void:
	_dress()


func _exit_tree() -> void:
	_restore()


func _dress() -> void:
	if is_dressed() or not is_instance_valid(terrain) or terrain.material == null:
		return
	_original = terrain.material
	# A deep copy: a shallow one shares its dictionary of shader parameters with the original.
	var copy: Resource = _original.duplicate(true)
	terrain.material = copy
	copy.shader_override_enabled = true  # Terrain3D writes its generated shader into shader_override
	var generated: Shader = copy.shader_override
	var code := splice_shader_code(generated.code) if generated else ""
	if code == "":
		push_error("snow surface: %s; the terrain keeps its own material" % ("Terrain3D's shader has changed and the splice doesn't fit it"
				if generated else "Terrain3D generated no shader"))
		_restore()
		return
	var spliced := Shader.new()
	spliced.code = code
	copy.shader_override = spliced
	set_light_params(params)


func _restore() -> void:
	if _original != null and is_instance_valid(terrain):
		# Terrain3D's meshes point at the copy until the assignment has moved them off it.
		var copy: Resource = terrain.material
		terrain.material = _original
		copy = null
	_original = null
