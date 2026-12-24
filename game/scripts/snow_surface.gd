extends Node
## The snow's surface in Seattle and at the ski areas: grain, wind ridges, glints and the light inside the pack (tasks
## V10, V16).
##
## Splices `shaders/snow.gdshaderinc` and `shaders/snow_light.gdshaderinc` into the shader of the map's
## Terrain3D material. The shader's `pr_snow_mask()` reads the terrain's colour map, so the shore, the
## canopy, the painted plazas, rock and roads keep the colour and shading the map was built with: the ski areas'
## `ROCK`, `ROAD` and `CANOPY` (`pipeline/r50_export.py`) as well as Seattle's.
## Only the material's shader changes; terrain heights, collision and the scene file stay as built. The terrain keeps the
## material it wears, because Terrain3D builds its collision body anew for another one. A new body can take another place in
## Jolt's order, and a ride that touches the ground and a built feature in one tick can then part by a millimetre
## (README, "The winter pass (V16)").
##
## `seattle.gd` and `resort.gd` attach one per map. The material goes back to what it was when this node leaves the
## tree, and whenever Terrain3D's generated shader no longer matches the splice. Every instance of a map's scene wears the
## one material the scene file holds, so surfaces that overlap share it: the first puts the snow on, the last to leave
## takes it off, and the parameters set last hold for all of them.

## Node name assigned to the `SnowSurface` instance under the map root.
const NODE := "SnowSurface"
const SURFACE_INCLUDE := "#include \"res://shaders/snow.gdshaderinc\""
const LIGHT_INCLUDE := "#include \"res://shaders/snow_light.gdshaderinc\""
## Where the splice goes in Terrain3D 1.0's generated shader. Each must appear exactly once.
const VERTEX := "void vertex()"
const PLACED := "v_vertex = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;"
const FRAGMENT := "void fragment()"
const COLOR_MAP := "vec4 color_map ="
const REGION := "vec3 region_uv = get_index_uv(uv2);"
const MIP := "float region_mip ="
const TAIL := "\tNORMAL_MAP_DEPTH = mat.normal_map_depth;"
## Terrain3D's mesh stays under the camera by jumping a cell or two at a time, and Godot, which draws each vertex where it
## was a frame ago to see how it moves, takes the jump for motion of the ground: temporal anti-aliasing and motion blur
## then smear the snow for two frames in every eight at 50 km/h. `_steady()` tells the shader where the mesh jumped from and which view
## is the last frame's, and in that one the vertices stand where they do now. Each level of the mesh stands on
## multiples of twice its own cell, which is its scale.
const STILL := """
	if (distance(VIEW_MATRIX[3].xyz, pr_view_then) < 2e-3) {
		vec4 pr_steps = floor(pr_moved / (2.0 * MODEL_MATRIX[0][0]) + 0.5);
		v_vertex.xz += (pr_steps.zw - pr_steps.xy) * 2.0 * MODEL_MATRIX[0][0];
	}
"""
const STILL_NUMBERS := """uniform vec4 pr_moved = vec4(0.0);  // where the mesh stood and where it stands, x and z of each
uniform vec3 pr_view_then = vec3(1e9);  // the last frame's view, by its matrix's last column: nowhere when nothing jumped

"""
## The end of fragment(): snow over what Terrain3D decided, in proportion to the mask.
const DRESS := """
	// Snow surface (scripts/snow_surface.gd)
	pr_wpos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	pr_footprint = sqrt(length(dFdx(pr_wpos)) * length(dFdy(pr_wpos)));
	{
		vec3 pr_form = pr_snow_form(pr_wpos.xz);
		vec3 pr_grain = vec3(pr_form.x, 0.0, pr_form.y);
		vec3 pr_faces = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
		vec3 pr_facet = cross(dFdx(pr_wpos), dFdy(pr_wpos));  // the triangle's own normal
		float pr_level = abs(pr_facet.y) / max(length(pr_facet), 1e-12);
		float pr_steep = 1.0 - smoothstep(0.62, 0.88, pr_faces.y);
		if (pr_steep > 0.0) {
			// The picture of the snow is laid from above, which would smear it down a steep face. There the grain takes over, laid from
			// the three sides, each in the share the slope faces it, on the picture's mean colour.
			NORMAL_MAP_DEPTH *= 1.0 - pr_steep;
			ALBEDO = mix(ALBEDO, PR_PHOTO * color_map.rgb * macrov, pr_steep);
			mat.albedo_height.rgb = mix(mat.albedo_height.rgb, PR_PHOTO, pr_steep);
			vec3 pr_share = pow(vec3(abs(pr_faces.x), max(abs(pr_faces.y), pr_level), abs(pr_faces.z)), vec3(4.0)) + 1e-4;
			pr_share /= pr_share.x + pr_share.y + pr_share.z;
			vec3 pr_east = pr_snow_form(pr_wpos.zy);
			vec3 pr_south = pr_snow_form(pr_wpos.xy);
			vec3 pr_all = pr_grain * pr_share.y + vec3(0.0, pr_east.y, pr_east.x) * pr_share.x + vec3(pr_south.x, pr_south.y, 0.0) * pr_share.z;
			pr_grain = mix(pr_grain, pr_all, pr_steep);
			pr_form.z = mix(pr_form.z, dot(pr_share, vec3(pr_east.z, pr_form.z, pr_south.z)), pr_steep);
		}
		float pr_near = (1.0 - smoothstep(700.0, 2000.0, length(VERTEX))) * pr_snow_scale;
		float pr_crowns = pr_under_crowns(color_map.rgb) * (1.0 - smoothstep(pr_woods_m.x, pr_woods_m.y, length(VERTEX))) * pr_snow_scale;
		vec2 pr_floor = pr_litter(pr_wpos.xz, pr_form.z);
		pr_snow = max(pr_snow_mask(color_map.rgb), pr_everywhere) * pr_snow_scale;
		ALBEDO *= mix(vec3(1.0), pr_fresh(color_map.rgb), pr_snow * pr_near);
		ALBEDO = mix(ALBEDO, mix(PR_SNOW * 0.95, mix(vec3(0.045, 0.034, 0.022), vec3(0.13, 0.095, 0.06), pr_floor.y), pr_floor.x), pr_crowns);
		pr_snow = max(pr_snow, pr_crowns * (1.0 - pr_floor.x));
		float pr_afar = smoothstep(pr_woods_m.x, pr_woods_m.y, length(VERTEX)) * pr_snow_scale;
		if (pr_afar > 0.0 && region_uv.z > -1.0) {
			vec2 pr_own = pr_cover(color_map.rgb);
			vec2 pr_wide = pr_cover(textureLod(_color_maps, region_uv, max(region_mip, 2.5)).rgb);  // over some 11 m
			vec4 pr_far = pr_far_ground(mix(ALBEDO, PR_SNOW * 0.9, min(pr_own.x + pr_own.y, 1.0)), pr_wide, pr_wpos.xz, pr_footprint);
			ALBEDO = mix(ALBEDO, pr_far.rgb, pr_afar);
			pr_snow = mix(pr_snow, max(pr_snow, min(pr_own.x + pr_own.y, 1.0)) * pr_far.w, pr_afar);
		}
		if (pr_crags < 0.5) {
			// Brick paving and fallen petals, which only Seattle has.
			float pr_pink = smoothstep(0.02, 0.09, min(color_map.r, color_map.b) - color_map.g) * pr_snow_scale;
			float pr_brickwork = pr_paving(color_map.rgb) * pr_snow_scale;
			vec3 pr_lying = mat.albedo_height.rgb * PR_SNOW;  // what lies on both, as white as the snow round them
			if (pr_brickwork > 0.02) {
				vec2 pr_lean;
				vec4 pr_floor_ = pr_brick(pr_wpos.xz, color_map.rgb, pr_brickwork, pr_form.z, pr_lean);
				ALBEDO = mix(mix(ALBEDO, pr_lying, smoothstep(0.02, 0.15, pr_brickwork)), pr_floor_.rgb, pr_floor_.w);
				pr_snow = 1.0 - pr_floor_.w;
				NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * vec3(pr_lean.x, 0.0, -pr_lean.y) * pr_floor_.w);
				ROUGHNESS = mix(ROUGHNESS, 0.62, pr_floor_.w);
			} else if (pr_pink > 0.01) {
				ALBEDO = mix(pr_lying, vec3(0.86, 0.52, 0.64), pr_petals(pr_wpos.xz, pr_pink, pr_footprint));
				pr_snow = 1.0;
			}
			// Snow slides off a face this steep: what shows is the glacial till the city's bluffs are cut in, with snow on its ledges.
			float pr_bluff = (1.0 - smoothstep(0.42, 0.60, pr_faces.y + pr_form.z * 0.10)) * pr_snow * pr_snow_scale;
			if (pr_bluff > 0.0) {
				vec3 pr_leans;
				vec4 pr_till = pr_crag(pr_wpos, pr_faces, pr_level, pr_leans);
				float pr_shows = pr_till.w * pr_bluff;
				ALBEDO = mix(ALBEDO, pr_till.rgb * vec3(1.55, 1.22, 0.92), pr_shows);
				pr_snow *= 1.0 - pr_shows;
				NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * pr_leans * pr_shows);
			}
		}
		if (pr_crags > 0.5) {
			vec3 pr_lean;
			vec4 pr_stone = pr_crag(pr_wpos, mat3(INV_VIEW_MATRIX) * NORMAL, pr_faces.y, pr_lean);
			float pr_bare = pr_rocky(color_map.rgb) * pr_snow_scale;
			ALBEDO = mix(ALBEDO, mix(PR_SNOW, pr_stone.rgb, pr_stone.w), pr_bare);
			pr_snow = max(pr_snow, pr_bare * (1.0 - pr_stone.w));
			NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * pr_lean * pr_bare * pr_stone.w);
			// The roads are painted on squares of 2 m, a saw's edge along any that runs askew: their share of the ground round here, cut
			// at the half, is a line again.
			vec2 pr_way = pr_road(color_map.rgb);
			// The share of the 16 m round here that is neither snow nor groomed, by the red and the blue of what they mix to.
			vec2 pr_round = textureLod(_color_maps, region_uv, max(region_mip, 3.0)).rb;
			if (region_uv.z > -1.0 && dot(pr_round, vec2(1.787, -2.976)) + 1.295 > 0.03) {
				float pr_lod = max(region_mip, 0.0);
				float pr_mean = pr_way.x;
				float pr_sure = pr_way.y;
				vec2 pr_toward = vec2(0.0);
				for (int pr_i = 0; pr_i < 8; pr_i++) {  // round it, over 9 m, and over the border into the next region
					vec2 pr_off = vec2(ivec2(pr_i % 3, pr_i / 3) - 1);
					pr_off = pr_i == 4 ? vec2(1.0) : pr_off;
					vec3 pr_at = get_index_uv(uv2 + pr_off * 1.5 * exp2(pr_lod) * _region_texel_size);
					vec2 pr_there = pr_at.z > -1.0 ? pr_road(textureLod(_color_maps, pr_at, pr_lod).rgb) : pr_way;
					pr_mean += pr_there.x;
					pr_sure += pr_there.y;
					pr_toward += pr_off * pr_there.x / 3.0;
				}
				pr_sure = smoothstep(0.30, 0.75, pr_sure / 9.0) * smoothstep(0.01, 0.12, pr_mean / 9.0) * pr_snow_scale;
				pr_mean = pr_mean / 9.0 + (surface_noise(pr_wpos.xz * 0.8) - 0.5) * 0.10 + pr_form.z * 0.05;
				float pr_open = smoothstep(0.42, 0.50, pr_mean);
				vec4 pr_floor_ = pr_ploughed(pr_wpos.xz, pr_footprint);
				float pr_verge = smoothstep(0.14, 0.36, pr_mean) * (1.0 - smoothstep(0.36, 0.50, pr_mean));  // what the plough threw up
				ALBEDO = mix(ALBEDO, mix(mat.albedo_height.rgb * PR_SNOW * (1.0 - 0.16 * pr_verge), pr_floor_.rgb, pr_open), pr_sure);
				pr_snow = mix(pr_snow, 1.0 - pr_open, pr_sure);
				float pr_bank = (pr_verge * 0.9 - smoothstep(0.34, 0.50, pr_mean) * (1.0 - smoothstep(0.50, 0.62, pr_mean)) * 1.3) * pr_sure;
				NORMAL = normalize(NORMAL - mat3(VIEW_MATRIX) * vec3(pr_toward.x, 0.0, pr_toward.y) * pr_bank * pr_near);
				ROUGHNESS = mix(ROUGHNESS, mix(0.62, 0.45, pr_floor_.w), pr_open * pr_sure);
			}
		}
		ALBEDO *= mix(vec3(1.0), pr_wind_snow(pr_form.z), pr_snow);
		pr_crisp = mat3(VIEW_MATRIX) * pr_grain * pr_micro * max(pr_snow, pr_crowns);
		NORMAL = normalize(NORMAL + pr_crisp * PR_SKY_RELIEF);
		pr_crisp *= 1.0 - PR_SKY_RELIEF;
		ROUGHNESS = mix(ROUGHNESS, 0.7, pr_snow);
		SPECULAR = mix(SPECULAR, 0.3, pr_snow);
	}
	pr_specular = SPECULAR;
"""
## The surface's shader parameters and their values with no light applied: glint strength, strength of the
## grain's normals, the tint of light that has travelled through the pack, 1 to dress every surface whatever
## its colour (the V3 reference does), and a scale on the whole snow: 0 repeats the mask-at-0 comparison with the
## map's built ground (README, "Seattle's snow (V10)"). `enable_projection` is Terrain3D's own: on ground over 37 degrees it
## turns the picture to the slope one 2 m square at a time, and each square's edges show.
const PARAMS := {"pr_glint": 1.0, "pr_micro": 1.0, "pr_sss": Color(0.84, 0.93, 1.0), "pr_everywhere": 0.0,
		"pr_snow_scale": 1.0, "pr_woods_m": Vector2(700, 2000), "pr_crags": 0.0, "enable_projection": false}
## The parameters a light leaves alone: they belong to the map, the study or the check that set them, not to the light.
const KEPT := ["pr_everywhere", "pr_snow_scale", "pr_woods_m", "pr_crags", "enable_projection"]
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
## True while a study (the V3 descents) needs the snow whatever the graphics preset says: `Settings` leaves a
## pinned surface on the map.
var pinned := false
# The terrain's material while this surface has the snow on it, else null. Held here because the terrain can be freed first.
var _worn: Resource

# Where the mesh stood in the last frame, where it jumped from, for how many frames Godot still counts that, and that frame's view.
var _stood := Vector3.INF
var _jumped_from := Vector3.ZERO
var _counts := 0
var _view := Vector3.INF

# The materials that wear the snow, by instance ID: how many surfaces each has (`count`), and what it was before the first
# of them: its override (`enabled`, `shader`) and those of `PARAMS` it had set (`params`).
static var _dressed := {}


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
	surface.params.merge(root.get(&"snow_params") if &"snow_params" in root else {}, true)
	root.add_child(surface)
	return surface


## Removes the surface from map `root`, which puts the terrain's material back as it was. Does nothing on a map without one.
static func detach(root: Node) -> void:
	var on := root.get_node_or_null(NODE)
	if on:
		on.get_parent().remove_child(on)
		on.free()


## Returns Terrain3D's generated shader `code` with the snow spliced in: `code` itself when it already has
## the snow, or "" when an anchor is missing or ambiguous, or when it has one include and not the other.
static func splice_shader_code(code: String) -> String:
	var has_surface := code.contains(SURFACE_INCLUDE)
	if has_surface != code.contains(LIGHT_INCLUDE):
		return ""
	if has_surface:
		return code
	for anchor in [VERTEX, PLACED, FRAGMENT, REGION, MIP, COLOR_MAP, TAIL]:
		if code.count(anchor) != 1:
			return ""
	if code.contains("void light()"):
		return ""
	return code.replace(VERTEX, STILL_NUMBERS + VERTEX).replace(PLACED, PLACED + STILL).replace(TAIL, TAIL + "\n" + DRESS).replace(FRAGMENT, SURFACE_INCLUDE + "\n\n" + FRAGMENT) \
			+ "\n" + LIGHT_INCLUDE + "\n"


## True while the terrain wears the snow.
func is_dressed() -> bool:
	return _worn != null


## Sets any of `PARAMS` on the snow, now and each time it is dressed.
func set_light_params(changes: Dictionary) -> void:
	for key in changes:
		if not PARAMS.has(key):
			push_warning("snow surface: no parameter %s" % key)
			continue
		params[key] = changes[key]
		if is_dressed():
			_worn.set_shader_param(key, changes[key])


## Sets the snow for one of `LIGHTS` by name: every parameter a light changes goes back to its `PARAMS` value first,
## so a light never inherits the last one's. `KEPT` stay as they are. Returns false, changing nothing, for a light it
## doesn't know.
func apply_light(light: String) -> bool:
	if not LIGHTS.has(light):
		push_warning("snow surface: no light %s" % light)
		return false
	var next := {}
	for key in PARAMS:
		if not key in KEPT:
			next[key] = PARAMS[key]
	next.merge(LIGHTS[light], true)
	set_light_params(next)
	return true


func _enter_tree() -> void:
	_dress()
	RenderingServer.frame_pre_draw.connect(_steady)


func _exit_tree() -> void:
	RenderingServer.frame_pre_draw.disconnect(_steady)
	_restore()


# Before each frame is drawn: see `STILL`.
func _steady() -> void:
	var camera := get_viewport().get_camera_3d()
	if not is_dressed() or camera == null or not is_instance_valid(terrain):
		return
	var stands: Vector3 = terrain.get_snapped_position()
	var view := camera.get_camera_transform().affine_inverse().origin
	if _stood != Vector3.INF and stands != _stood:
		_jumped_from = _stood
		_counts = 2  # Godot keeps an instance's last place for the frame it moves in and the next
	if _counts >= 0:
		var rid: RID = _worn.get_material_rid()
		var on := _counts > 0 and view != _view
		RenderingServer.material_set_param(rid, &"pr_moved", Vector4(_jumped_from.x, _jumped_from.z, stands.x, stands.z))
		RenderingServer.material_set_param(rid, &"pr_view_then", _view if on else Vector3(1e9, 0.0, 0.0))
		_counts -= 1
	_stood = stands
	_view = view


func _dress() -> void:
	if is_dressed() or not is_instance_valid(terrain) or terrain.material == null:
		return
	_worn = terrain.material
	var id := _worn.get_instance_id()
	if _dressed.has(id):
		_dressed[id].count += 1
		set_light_params(params)
		return
	_dressed[id] = _built_state(_worn)
	_worn.shader_override_enabled = true  # Terrain3D writes its generated shader into shader_override
	var generated: Shader = _worn.shader_override
	var code := splice_shader_code(generated.code) if generated else ""
	if code == "":
		push_error("snow surface: %s; the terrain keeps its own shader" % ("Terrain3D's shader has changed and the splice doesn't fit it"
				if generated else "Terrain3D generated no shader"))
		_restore()
		return
	var spliced := Shader.new()
	spliced.code = code
	_worn.shader_override = spliced
	set_light_params(params)


# What `material` goes back to when its last surface leaves. An override that has the snow in it already, as a copy of a
# dressed material does, is no built state: that one goes back to Terrain3D's own shader, without the snow's parameters.
static func _built_state(material: Resource) -> Dictionary:
	var shader: Shader = material.shader_override
	if shader and (shader.code.contains(SURFACE_INCLUDE) or shader.code.contains(LIGHT_INCLUDE)):
		return {"count": 1, "enabled": false, "shader": null, "params": {}}
	var had := {}
	var all: Dictionary = material.get("_shader_parameters")
	for key in PARAMS:
		if all.has(StringName(key)):
			had[StringName(key)] = all[StringName(key)]
	return {"count": 1, "enabled": material.shader_override_enabled, "shader": shader, "params": had}


func _restore() -> void:
	if not is_dressed():
		return
	var material := _worn
	_worn = null
	var id := material.get_instance_id()
	var built: Dictionary = _dressed[id]
	built.count -= 1
	if built.count > 0:
		return
	_dressed.erase(id)
	material.shader_override_enabled = built.enabled
	material.shader_override = built.shader
	# The scene file's own copy of this material outlives the map, so the snow's parameters leave it too.
	var all: Dictionary = material.get("_shader_parameters").duplicate()
	for key in PARAMS:
		all.erase(StringName(key))
	all.merge(built.params)
	material.set("_shader_parameters", all)
