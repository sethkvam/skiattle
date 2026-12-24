extends Node
## A map's light (task V6): the sky, sun, skylight, fog, exposure and film curve of each choice of the `light` setting,
## with the rooms lit, the snow's glints and the falling snow that go with it.
##
## Every map gets one, and with it a copy of its own of `assets/environment.tres`, which all the maps share. `seattle.gd`
## and `resort.gd` attach it as the map loads, `Settings.apply_map()` attaches one to any other map, and `apply_map()`
## calls `apply()` after every change of a setting. `day` is the map as built: each property a light changes goes back to the
## shared environment's value before the next light sets its own, so nothing is left over from the last one. `lit` says when
## the light changes, for what has lamps or windows of its own (`street_detail.gd`).
##
## Only Seattle changes with the setting. The ski areas keep their own mountain day and sky (V16). The map's shared
## environment and the sun it was built with go back on when this node leaves the tree.

## Emitted with the light now on the map each time one is put there: by a setting, and by `hold_day()`, which puts the day on.
signal lit(light: String)

const Sun = preload("res://scripts/sun.gd")
const SnowSurface = preload("res://scripts/snow_surface.gd")
const Lens = preload("res://scripts/lens.gd")
const PHOTO_SKY = preload("res://shaders/hdri_sky.gdshader")

## Node name assigned to the `CityLight` instance under the map root.
const NODE := "CityLight"
## Maps whose light follows the setting, by their `map_key`.
const MAPS := ["seattle"]
## Toward the sunset on the game's date (20 February, Seattle): azimuth 254 degrees true (NOAA solar calculator), in the
## Godot frame (x east, z south).
const SUNSET_DIR := Vector3(-0.961, 0.0, 0.276)
## The way the morning's light travels: from 109 degrees on the map grid, 20 degrees up. It is the V3 study's, chosen
## for the streets it rakes, and not a time of day worked out by `sun.gd`.
const MORNING_RAYS := Vector3(-1.0, -0.38, -0.35)

## The environment every light starts from: lit by its photographed sky through AgX, Godot's filmic curve with a soft
## shoulder (Troy Sobotka's AgX, as Blender ships it).
const WINTER := {
	"background_mode": Environment.BG_SKY,
	"ambient_light_source": Environment.AMBIENT_SOURCE_SKY,
	"ambient_light_sky_contribution": 1.0,
	"ambient_light_energy": 1.0,
	"reflected_light_source": Environment.REFLECTION_SOURCE_SKY,
	"tonemap_mode": Environment.TONE_MAPPER_AGX,
	"tonemap_agx_contrast": 1.6,
	"tonemap_agx_white": 12.0,
	"adjustment_enabled": true,
	"adjustment_saturation": 1.1,
	"fog_aerial_perspective": 1.0,
	"fog_sky_affect": 0.0,
	"glow_blend_mode": Environment.GLOW_BLEND_MODE_MIX,
	"glow_normalized": true,
	"glow_intensity": 1.0,
	"glow_mix": 0.045,
	"glow_bloom": 0.0,
	"glow_hdr_threshold": 0.0,
	"glow_hdr_scale": 1.0,
	"glow_hdr_luminance_cap": 30.0,
	"glow_levels/1": 0.6,
	"glow_levels/2": 0.8,
	"glow_levels/3": 1.0,
	"glow_levels/4": 1.0,
	"glow_levels/5": 1.0,
	"glow_levels/6": 0.8,
	"glow_levels/7": 0.0,
}
## Each light: `photo`, its sky (`assets/sky`, pipeline/58_skies.py); `sky`, the radiance of a level white surface under
## that sky; `veil`, how much of the horizon's haze it is seen through higher up; `disk`, the radiance the sun's own disk
## is drawn at; `balance`, the white balance of the sky's light, which a camera set for the sun leaves bluer than an eye in
## the shade sees it; `env`, what it changes on the environment over `WINTER`; `sun`, what it changes on the map's
## `DirectionalLight3D`, whose shadows stay the preset's; and `deep`, the height (m) over which its haze thins to 1/e where
## that is not a clear day's 1,000, for cloud that hides the mountain.
## `glow` is the light a sun just gone still throws on the far peaks, and `cloud` the height (m) of the cloud they stand in.
##
## The sun and the sky keep the proportions they have outdoors: with the sun 28 degrees up a clear sky puts about a fifth of
## the light on level ground (Bird and Hulstrom 1981), and thin cloud more. A Godot light of energy E gives a white surface
## that faces it a radiance of E, so 3.6 at 28 degrees is 1.7 on level snow beside a sky of 0.55.
const LIGHTS := {
	"day": {"photo": "day", "sky": 0.62, "veil": 0.22, "disk": 60.0, "balance": Vector3(1.10, 1.0, 0.86),
			"env": {"tonemap_exposure": 0.75, "fog_density": 1.5e-5}, "haze": 2.0e-5, "air": 1.6e-5,
			"sun": {"light_color": Color(1.0, 0.945, 0.86), "light_energy": 3.6}},
	# The sun is down: the arch it left is in the picture, and lights the snow from the west.
	"dusk": {"photo": "dusk", "sky": 0.2, "disk": 0.0, "balance": Vector3(1.24, 1.02, 0.80), "glow": Vector3(0.62, 0.23, 0.15), "grey": 0.65,
			"env": {"tonemap_exposure": 1.08, "fog_density": 2.4e-5}, "haze": 3.2e-5, "air": 1.6e-5,
			"sun": {"visible": false}},
	"morning": {"photo": "morning", "sky": 0.62, "veil": 0.12, "disk": 60.0, "balance": Vector3(1.08, 1.0, 0.88),
			"env": {"tonemap_exposure": 0.8, "fog_density": 2.6e-5}, "haze": 3.6e-5, "air": 1.6e-5,
			"sun": {"light_color": Color(1.0, 0.86, 0.68), "light_energy": 3.6}},
	# Under stratus the sun is a brighter patch of cloud: a little direct light, shadows barely there.
	"overcast": {"photo": "overcast", "sky": 0.9, "disk": 0.0,
			"env": {"tonemap_exposure": 0.8, "fog_density": 1.0e-4}, "haze": 1.0e-4, "air": 1.4e-5, "deep": 3500.0, "cloud": 620.0,
			"sun": {"light_color": Color(1.0, 0.98, 0.95), "light_energy": 0.25, "shadow_opacity": 0.5}},
}
## The ski areas' own light, a clear mountain day, whatever the setting says.
const MOUNTAIN := {"photo": "mountain", "sky": 0.6, "disk": 60.0, "balance": Vector3(1.10, 1.0, 0.86),
		"env": {"tonemap_exposure": 0.72, "fog_density": 1.0e-5}, "haze": 8.0e-6, "air": 1.6e-5,
		"sun": {"light_color": Color(1.0, 0.955, 0.88), "light_energy": 3.8}}
## The share of what falls on the ground that the snow sends back up to the undersides of things: an albedo of 0.8 (aged
## snow, Warren 1982), less the half of a town that is wall, street or in shadow.
const SNOW_BACK := 0.42
## The sun's properties a light may change, read off the map as built so that the next light starts from them.
const SUN_PROPERTIES := ["visible", "light_color", "light_energy", "shadow_opacity"]
## `[lit_fraction, lit_energy]` for `seattle.gd`'s `set_facade_light()`: at dusk most flats and many office floors have a
## light on, and in the morning one room in twenty has, and it barely shows. It is two numbers for the facade shader, on
## every preset: Low lights the flat pane and draws no room behind it (`Settings.FACADE_DETAIL`).
const ROOMS := {"dusk": [0.30, 1.5], "morning": [0.05, 0.12]}
## The same for every other light: no room glows.
const DARK_ROOMS := [0.05, 0.0]

## The light that snows.
const SNOWS := "overcast"
## Flakes in the air at once, and the half-extents (m) of the box they start in, whose middle is `FLAKES_UP_M` over the
## camera and `FLAKES_AHEAD_M` before a level one, where they are seen (the study's is 12 m before it). In `FLAKE_LIFE_S` a
## flake falls the height of the box, which carries it as far below the camera.
const FLAKES := 2400
const FLAKE_BOX := Vector3(18.0, 6.0, 18.0)
const FLAKES_UP_M := 6.0
const FLAKES_AHEAD_M := 6.0
const FLAKE_LIFE_S := 5.0
## A flake's width (m), soft to nothing at its edge, so it reads as about half of that.
const FLAKE_M := 0.05
## Unshaded, and as bright as the overcast sky at its horizon (`_sky()`'s colour there, 1.6 times over): a flake shows
## against a wall and the trees and melts into the sky.
const FLAKE_COLOUR := Color(0.77, 0.78, 0.80)
## A flake nearer the camera than the first (m) isn't drawn, and it fades in up to the second, so none fills the view.
const FLAKES_CLEAR_M := Vector2(0.6, 1.5)
## Their acceleration (m/s²): a light fall, with a breath of wind from the west.
const FLAKE_PULL := Vector3(0.4, -1.0, 0.0)

## The light on the map now.
var light := "day"
## True while a study brings its own light (`hold_day()`): `apply()` then changes nothing.
var held := false
var _map: Node
var _world: WorldEnvironment
var _sun: DirectionalLight3D
var _built: Environment   # assets/environment.tres, which every map shares: only ever read
var _env: Environment     # this map's own copy of it
var _built_sun := {}
var _skies := {}          # light -> the Sky this node made for it
var _contact: Lens
var _air: Lens
static var _listed := {}  # assets/sky/skies.json
var _flakes: CPUParticles3D


## Returns the light of map `root`, adding one the first time. Returns null on a root with no environment.
static func attach(root: Node) -> Node:
	var on := root.get_node_or_null(NODE)
	if on or _world_of(root) == null:
		return on
	on = load("res://scripts/city_light.gd").new()
	on.name = NODE
	root.add_child(on)
	return on


## Puts `to`, one of `LIGHTS`, on the map. `effects` is whether the preset has the falling snow
## (`Settings.wants_light_effects()`). Returns false, changing nothing, for a light it doesn't know and while `held`.
func apply(to: String, effects: bool, lens := {}) -> bool:
	if not LIGHTS.has(to):
		push_warning("city light: no light %s" % to)
		return false
	if held or _env == null:
		return false
	if not _follows():
		to = "day"
	light = to
	_light_sun(to)
	_light_sky(to)
	_light_air(to, lens)
	if _map.has_method("set_facade_light"):
		var rooms: Array = ROOMS.get(to, DARK_ROOMS)
		_map.set_facade_light(rooms[0], rooms[1])
	var snow := _map.get_node_or_null(SnowSurface.NODE)
	if snow and not snow.pinned:
		snow.apply_light(to)
	_let_it_snow(effects and to == SNOWS)
	lit.emit(to)
	return true


## Puts the map's day back and keeps it there through every change of a setting, for a study that brings its own light
## (`v3/winter.gd`), until `release()`.
func hold_day() -> void:
	apply("day", false)
	held = true


## Ends `hold_day()`: the map's own environment goes back on, lit as the settings say.
func release() -> void:
	held = false
	if not is_inside_tree() or _env == null:
		return
	_world.environment = _env
	var settings := get_node_or_null("/root/Settings")
	if settings:
		settings.apply_map(_map)


func _enter_tree() -> void:
	process_priority = 100  # after the cameras have moved
	RenderingServer.frame_pre_draw.connect(_turn_dither)
	_map = get_parent()
	_world = _world_of(_map)
	_sun = _map.get_node_or_null("Sun") as DirectionalLight3D
	if _world == null or _world.environment == null:
		return
	_built = _world.environment
	_env = _built.duplicate(true)
	_world.environment = _env
	if _sun:
		for key in SUN_PROPERTIES:
			_built_sun[key] = _sun.get(key)


func _exit_tree() -> void:
	RenderingServer.frame_pre_draw.disconnect(_turn_dither)
	held = false
	apply("day", false)
	if _built != null and is_instance_valid(_world):
		_world.environment = _built
		_world.compositor = null
	if _sun != null and is_instance_valid(_sun):
		for key: String in _built_sun:
			_sun.set(key, _built_sun[key])
	_built = null
	_env = null


func _process(_delta: float) -> void:
	_follow_camera()


# Before each frame, in a paused game too. Trees change from one drawing to the next through a dither. Where frames are
# averaged it moves, and blends.
func _turn_dither() -> void:
	var view := get_viewport()
	var averaged := view.use_taa or view.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2
	RenderingServer.global_shader_parameter_set(&"dither_turn", float(Engine.get_frames_drawn() % 64) if averaged else 0.0)


static func _world_of(root: Node) -> WorldEnvironment:
	for child in root.get_children():
		if child is WorldEnvironment:
			return child
	return null


# Whether this map's light follows the setting.
func _follows() -> bool:
	return String(_map.get_meta("map_key", "seattle")) in MAPS


# What is on the map in light `to`: a ski area has one of its own.
func _look(to: String) -> Dictionary:
	return LIGHTS[to] if _follows() else MOUNTAIN


func _light_sky(to: String) -> void:
	var look: Dictionary = WINTER.merged(_look(to).env, true)
	for other in [WINTER, MOUNTAIN.env] + LIGHTS.values().map(func(l: Dictionary) -> Dictionary: return l.env):
		for key in other:
			_env.set(key, look.get(key, _built.get(key)))
	_env.sky = _sky(to)


func _light_sun(to: String) -> void:
	if not is_instance_valid(_sun):
		return
	for key in SUN_PROPERTIES:
		_sun.set(key, _look(to).sun.get(key, _built_sun[key]))
	if to == "morning" and _follows():
		_sun.basis = Basis.looking_at(MORNING_RAYS)
	else:
		_sun.rotation_degrees = Sun.light_rotation_degrees(Sun.for_map(String(_map.get_meta("map_key", "seattle"))))


## Toward the brightest part of light `to`'s sky: the sun, or where it went down.
func toward_sun(to: String) -> Vector3:
	if to == "dusk" and _follows():
		return SUNSET_DIR
	return _sun.global_basis.z.normalized() if is_instance_valid(_sun) else Vector3.UP


# The sky of light `to`, made the first time it is asked for, turned so that its sun is the map's.
func _sky(to: String) -> Sky:
	var look := _look(to)
	var facts: Dictionary = _facts()[look.photo]
	if not _skies.has(to):
		var sky := Sky.new()
		sky.radiance_size = Sky.RADIANCE_SIZE_256
		sky.process_mode = Sky.PROCESS_MODE_QUALITY
		var mat := ShaderMaterial.new()
		mat.shader = PHOTO_SKY
		mat.set_shader_parameter("photo", load("res://assets/sky/%s.jpg" % look.photo))
		mat.set_shader_parameter("top", facts.range)
		sky.sky_material = mat
		_skies[to] = sky
	var on: ShaderMaterial = _skies[to].sky_material
	var sun := toward_sun(to)
	var beam := Vector3.ZERO
	if look.sun.get("visible", true):
		beam = Vector3(look.sun.light_color.r, look.sun.light_color.g, look.sun.light_color.b) * float(look.sun.light_energy)
	var balance: Vector3 = look.get("balance", Vector3.ONE)
	var level := Vector3(facts.mean[0], facts.mean[1], facts.mean[2]) * float(look.sky) * balance
	RenderingServer.global_shader_parameter_set(&"skylight", level)
	RenderingServer.global_shader_parameter_set(&"sunward", sun)
	RenderingServer.global_shader_parameter_set(&"sunshine", beam)
	RenderingServer.global_shader_parameter_set(&"alpenglow", look.get("glow", Vector3.ZERO))
	RenderingServer.global_shader_parameter_set(&"cloud_base", look.get("cloud", 1e6))
	var rim := PackedVector3Array()
	for c in _rim(look):
		rim.append(Vector3(c.r, c.g, c.b))
	on.set_shader_parameter("rim", rim)
	on.set_shader_parameter("energy", look.sky)
	on.set_shader_parameter("veil", look.get("veil", 0.0))
	on.set_shader_parameter("turn", atan2(sun.x, -sun.z))
	on.set_shader_parameter("toward_sun", sun)
	on.set_shader_parameter("disk", beam.normalized() * float(look.disk))
	on.set_shader_parameter("balance", balance)
	on.set_shader_parameter("snow", (level + beam * maxf(sun.y, 0.0)) * SNOW_BACK / balance)
	return _skies[to]


# The haze, contact shadows and motion blur (scripts/lens.gd) and the bloom of light `to`, as `lens` (`Settings.lens()`) has
# them. Without the lens's own haze the engine's fog stands in for it, in the sky's colour behind each thing.
func _light_air(to: String, lens: Dictionary) -> void:
	_env.glow_enabled = lens.get("bloom", false)
	var full: bool = lens.get("air", false) and Lens.works()
	_env.fog_enabled = not full
	var look := _look(to)
	var sun := toward_sun(to)
	var up: bool = look.sun.get("visible", true)
	var effects: Array[CompositorEffect] = []
	if lens.get("contact", false) and Lens.works():
		_contact = _contact if _contact else Lens.new(Lens.STAGE_CONTACT)
		effects.append(_contact)
	else:
		Lens.no_contact()
	if full:
		_air = _air if _air else Lens.new(Lens.STAGE_AIR)
		_air.motion_blur = lens.get("blur", 0.0)
		_air.lit_by_lamps = lens.get("lit", false)
		effects.append(_air)
	for effect in effects:
		effect.toward_sun = sun
		effect.sun_up = up and look.sun.get("shadow_opacity", 1.0) > 0.0
		effect.sun_colour = look.sun.get("light_color", Color.BLACK) * (float(look.sun.get("light_energy", 0.0)) if up else 0.0)
		effect.haze_per_m = look.haze
		effect.haze_height = look.get("deep", 1000.0)
		effect.air_per_m = look.air
		effect.rim = _hazed(_rim(look), look.get("grey", 0.0), _facts()[look.photo].mean)
	if effects.is_empty():
		_world.compositor = null
	else:
		if _world.compositor == null:
			_world.compositor = Compositor.new()
		_world.compositor.compositor_effects = effects


# The colour of the haze round the horizon, 32 of them clockwise from the sun: what the sky and the air (scripts/lens.gd)
# both fade into.
func _rim(look: Dictionary) -> PackedColorArray:
	var out := PackedColorArray()
	for c in _facts()[look.photo].horizon:
		out.append(Color(c[0], c[1], c[2]) * float(look.sky))
	return out


# The same `share` of the way to the colour of the whole `sky`: haze a few kilometres deep scatters light from all round and
# not just from behind it.
static func _hazed(rim: PackedColorArray, share: float, sky: Array) -> PackedColorArray:
	var all := Color(sky[0], sky[1], sky[2])
	for i in rim.size():
		rim[i] = rim[i].lerp(all * (minf(rim[i].get_luminance(), 0.4) / all.get_luminance()), share)
	return rim


# What pipeline/58_skies.py wrote down about each picture.
static func _facts() -> Dictionary:
	if _listed.is_empty():
		_listed = JSON.parse_string(FileAccess.get_file_as_string("res://assets/sky/skies.json"))
	return _listed


# Starts or stops the falling snow. The flakes keep the world's axes round the camera, so they fall straight down. They
# travel with the camera, whichever one that is, and collide with nothing.
func _let_it_snow(on: bool) -> void:
	set_process(on)
	if not on:
		if _flakes:
			_flakes.free()
		_flakes = null
		return
	if _flakes:
		return
	_flakes = CPUParticles3D.new()
	_flakes.name = "Snowfall"
	_flakes.mesh = _flake_mesh()
	_flakes.amount = FLAKES
	_flakes.lifetime = FLAKE_LIFE_S
	_flakes.preprocess = FLAKE_LIFE_S  # it is snowing already
	_flakes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_flakes.emission_box_extents = FLAKE_BOX
	_flakes.gravity = FLAKE_PULL
	_flakes.local_coords = true
	_flakes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flakes.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var start := AABB(-FLAKE_BOX, FLAKE_BOX * 2.0)
	_flakes.visibility_aabb = start.merge(AABB(start.position + FLAKE_PULL * FLAKE_LIFE_S * FLAKE_LIFE_S / 2.0, start.size)).grow(1.0)
	add_child(_flakes)
	_follow_camera()


# One flake: a quad that faces the camera, soft at its edge, gone from just before the lens.
static func _flake_mesh() -> Mesh:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.albedo_color = FLAKE_COLOUR
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = FLAKES_CLEAR_M.x
	mat.distance_fade_max_distance = FLAKES_CLEAR_M.y
	var falloff := GradientTexture2D.new()
	falloff.fill = GradientTexture2D.FILL_RADIAL
	falloff.fill_from = Vector2(0.5, 0.5)
	falloff.fill_to = Vector2(1.0, 0.5)
	falloff.gradient = Gradient.new()
	falloff.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	mat.albedo_texture = falloff
	var flake := QuadMesh.new()
	flake.size = Vector2.ONE * FLAKE_M
	flake.material = mat
	return flake


# Keeps the snowfall over the camera, and a little before it: less as it looks up or down, so a tilt doesn't swing the box
# round. Under the roof of a secret building (secrets.gd) there is none.
func _follow_camera() -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera or not _flakes:
		return
	var ahead := (-camera.global_basis.z.normalized()).slide(Vector3.UP)
	_flakes.global_position = camera.global_position + Vector3.UP * FLAKES_UP_M + ahead * FLAKES_AHEAD_M
	var secrets := _map.get_node_or_null("Secrets")
	_flakes.visible = not (secrets and secrets.is_indoors(camera.global_position))
