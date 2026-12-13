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
const WINTER_SKY = preload("res://shaders/winter_sky.gdshader")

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

## The environment every light but `day` starts from: lit by its sky through AgX, Godot's filmic curve with a soft shoulder.
const WINTER := {
	"background_mode": Environment.BG_SKY,
	"ambient_light_source": Environment.AMBIENT_SOURCE_SKY,
	"ambient_light_sky_contribution": 1.0,
	"ambient_light_energy": 1.0,
	"reflected_light_source": Environment.REFLECTION_SOURCE_SKY,
	"tonemap_mode": Environment.TONE_MAPPER_AGX,
	"tonemap_agx_contrast": 1.4,
	"tonemap_agx_white": 10.0,
	"adjustment_enabled": true,
	"adjustment_saturation": 1.12,
	"fog_enabled": true,
	"fog_sky_affect": 0.0,
}
## What each light changes on the environment, over `WINTER` for every light but `day`: the V3 study's numbers
## (`v3/winter.gd`, stage 5).
const LIGHTS := {
	"day": {},
	"dusk": {
		"tonemap_exposure": 1.45,
		# Cool skylight keeps the rider readable between lamps.
		"ambient_light_source": Environment.AMBIENT_SOURCE_COLOR,
		"ambient_light_color": Color("879cd5"),
		"ambient_light_sky_contribution": 0.42,
		"ambient_light_energy": 1.15,
		"fog_light_color": Color("906caa"),
		"fog_density": 0.00018,
		"fog_aerial_perspective": 0.32,
	},
	"morning": {
		"tonemap_exposure": 0.8,
		"fog_light_color": Color(0.62, 0.72, 0.86),
		"fog_density": 1.4e-5,
		"fog_aerial_perspective": 0.9,
	},
	"overcast": {
		"tonemap_exposure": 1.35,
		"fog_light_color": Color(0.60, 0.62, 0.65),
		"fog_density": 6.0e-5,
		"fog_aerial_perspective": 0.3,
	},
}
## What each light changes on the map's `DirectionalLight3D`, the study's numbers too. Its shadows and its width stay the
## preset's, and its direction `sun.gd`'s in every light but the morning.
const SUNS := {
	# The twilight arch is too broad to cast the sharp shadows a DirectionalLight3D gives.
	"dusk": {"visible": false},
	"morning": {"light_color": Color(1.0, 0.93, 0.82), "light_energy": 4.2},
	# Under stratus the sun is a brighter patch of cloud: a little direct light, shadows barely there.
	"overcast": {"light_color": Color(1.0, 0.98, 0.95), "light_energy": 0.25, "shadow_opacity": 0.5},
}
## The sun's properties a light may change, read off the map as built so that the next light starts from them.
const SUN_PROPERTIES := ["visible", "light_color", "light_energy", "shadow_opacity"]
## `[lit_fraction, lit_energy]` for `seattle.gd`'s `set_facade_light()`: at dusk most flats and many office floors have a
## light on, and in the morning one room in twenty has, and it barely shows. It is two numbers for the facade shader, on
## every preset: Low and Medium light the flat pane and draw no room behind it (`Settings.FACADE_DETAIL`).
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
var _day_sky: Sky         # what Settings chose for the day: environment.tres's own, or the physical one
var _skies := {}          # light -> the Sky this node made for it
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
func apply(to: String, effects: bool) -> bool:
	if not LIGHTS.has(to):
		push_warning("city light: no light %s" % to)
		return false
	if held or _env == null:
		return false
	if not _follows():
		to = "day"
	light = to
	_light_sky(to)
	_light_sun(to)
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
	_map = get_parent()
	_world = _world_of(_map)
	_sun = _map.get_node_or_null("Sun") as DirectionalLight3D
	if _world == null or _world.environment == null:
		return
	_built = _world.environment
	_env = _built.duplicate(true)
	_world.environment = _env
	_day_sky = _env.sky
	if _sun:
		for key in SUN_PROPERTIES:
			_built_sun[key] = _sun.get(key)


func _exit_tree() -> void:
	held = false
	apply("day", false)
	if _built != null and is_instance_valid(_world):
		_world.environment = _built
	_built = null
	_env = null


func _process(_delta: float) -> void:
	_follow_camera()


static func _world_of(root: Node) -> WorldEnvironment:
	for child in root.get_children():
		if child is WorldEnvironment:
			return child
	return null


# Whether this map's light follows the setting.
func _follows() -> bool:
	return String(_map.get_meta("map_key", "seattle")) in MAPS


func _light_sky(to: String) -> void:
	if not _env.sky in _skies.values():
		_day_sky = _env.sky  # Settings sets the day's sky before it calls apply()
	var look := {} if to == "day" else WINTER.merged(LIGHTS[to], true)
	for other in [WINTER] + LIGHTS.values():
		for key in other:
			_env.set(key, look.get(key, _built.get(key)))
	_env.sky = _day_sky if to == "day" else _sky(to)


func _light_sun(to: String) -> void:
	if not is_instance_valid(_sun):
		return
	for key in SUN_PROPERTIES:
		_sun.set(key, SUNS.get(to, {}).get(key, _built_sun[key]))
	if to == "morning":
		_sun.basis = Basis.looking_at(MORNING_RAYS)
	else:
		_sun.rotation_degrees = Sun.light_rotation_degrees(Sun.for_map(String(_map.get_meta("map_key", "seattle"))))


# The sky of a light other than the day's, made the first time it is asked for.
func _sky(of: String) -> Sky:
	if _skies.has(of):
		return _skies[of]
	var sky := Sky.new()
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	if of == "dusk":
		var mat := ShaderMaterial.new()
		mat.shader = WINTER_SKY
		mat.set_shader_parameter("sunset_dir", SUNSET_DIR)
		mat.set_shader_parameter("energy", 0.42)
		sky.sky_material = mat
	elif of == "overcast":
		var mat := ProceduralSkyMaterial.new()
		mat.sky_top_color = Color(0.46, 0.48, 0.51)
		mat.sky_horizon_color = Color(0.62, 0.63, 0.65)
		mat.ground_horizon_color = Color(0.60, 0.62, 0.65)
		mat.ground_bottom_color = Color(0.50, 0.52, 0.56)
		mat.sun_angle_max = 0.0
		mat.sky_curve = 0.3
		mat.energy_multiplier = 1.6
		sky.sky_material = mat
	else:
		var mat := PhysicalSkyMaterial.new()
		mat.turbidity = 2.2
		mat.rayleigh_coefficient = 2.0
		mat.mie_coefficient = 0.004
		mat.mie_eccentricity = 0.8
		mat.sun_disk_scale = 1.0
		# The world below the horizon is snow in sun: it is what lights the underside of things.
		mat.ground_color = Color(0.62, 0.66, 0.74)
		mat.energy_multiplier = 3.4
		sky.sky_material = mat
	_skies[of] = sky
	return sky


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
