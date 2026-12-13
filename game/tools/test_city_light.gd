# Headless check of Seattle's light (scripts/city_light.gd, task V6), driven through the Settings autoload as the game does:
#   - every light on every preset, Seattle loaded once: the sky and the sun, the rooms lit at dusk and in the morning, the
#     street lamps at dusk alone, and on High and Ultra alone the snow's glints and the snowfall in overcast;
#   - day after any light is day as it was, with one sun and at most one snowfall after repeated changes;
#   - the snowfall follows the game's own chase and free cameras, then two others standing for the scope and the heli's, a
#     little before each, stays out of the secret buildings, and goes with the light, the preset and the map;
#   - the V3 study (v3/winter.gd), set up as its launcher does: the city's dusk, morning and overcast match its environment,
#     sky and sun property by property; it is the same whatever light the map was in, with one snowfall; and the map's own
#     light comes back when it leaves;
#   - assets/environment.tres, which every map shares, is untouched by Seattle, Baker and Seattle again, and goes back on a
#     map whose light leaves.
# Headless compiles no shader and draws nothing: look at each light on a display after changing one.
#   godot --headless --path game --script res://tools/test_city_light.gd
extends SceneTree

const CityLight = preload("res://scripts/city_light.gd")
const SnowSurface = preload("res://scripts/snow_surface.gd")
const SettingsScript = preload("res://scripts/settings.gd")
const Sun = preload("res://scripts/sun.gd")
const Winter = preload("res://v3/winter.gd")
const Scratch = preload("res://tools/scratch.gd")
const StreetDetail = preload("res://scripts/street_detail.gd")
const VisualCells = preload("res://scripts/visual_cells.gd")

const LIGHTS := ["day", "dusk", "morning", "overcast"]
## The James Street run, which the V3 study rides.
const RUN := "First Hill to Smith Tower"

## Reads the viewport's camera and how far the snowfall stands from it once every other node has had its frame, as the
## renderer does.
class Probe extends Node:
	var flakes: Node3D
	var camera: Camera3D
	var off := Vector3.INF
	var faces := Vector3.ZERO  # the way the camera looks

	func _ready() -> void:
		process_priority = 1000

	func _process(_delta: float) -> void:
		camera = get_viewport().get_camera_3d()
		off = flakes.global_position - camera.global_position
		faces = -camera.global_basis.z


var _ok := true
var settings: Node
var shared: Environment


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	settings = get_root().get_node_or_null("Settings")
	if not _check("Settings autoload present", settings != null):
		quit(1)
		return
	settings.path = Scratch.saves().path_join("settings.json")
	shared = load("res://assets/environment.tres")
	var before := _state(shared)
	_use("high")
	var packed: PackedScene = load("res://seattle.tscn")
	var city: Node3D = packed.instantiate()
	get_root().add_child(city)
	for i in 5:
		await process_frame
	var light: Node = city.get_node_or_null(CityLight.NODE)
	_check("Seattle enters the tree on High in its own light, the blue hour", light != null and light.light == "dusk"
			and _rooms(city) == [0.3, 1.5] and _glint(city) == SnowSurface.LIGHTS.dusk.pr_glint)
	_check("with an environment of its own", _env(city) != shared and _env(city).sky != shared.sky and _state(shared) == before)
	_every_light(city)
	await _snowfall_checks(city)
	await _study_checks(city)
	_check("and the shared environment is as it was", _state(shared) == before)

	_use("ultra")
	var baker: Node3D = load("res://resorts/baker/baker.tscn").instantiate()
	get_root().add_child(baker)
	for i in 3:
		await process_frame
	var theirs := _env(baker)
	_check("Baker beside it on Ultra keeps its day: its own environment, the film curve, fog and sun as built",
			theirs != shared and theirs != _env(city) and baker.get_node(CityLight.NODE).light == "day" and baker.get_node("Sun").visible
			and _differ(theirs, shared, ["sky", "ssao_enabled", "ssao_radius", "ssao_light_affect", "ssil_enabled"]).is_empty()
			and theirs.ssil_enabled and _state(shared) == before)
	_check("while Seattle stays at dusk", _env(city).tonemap_mode == Environment.TONE_MAPPER_AGX)

	_use("high", "overcast")
	var flakes := _flakes(city)
	light.get_parent().remove_child(light)
	_check("a light that leaves puts the shared environment and the sun as built back, and takes the snowfall with it",
			_env(city) == shared and city.get_node("Sun").visible and is_equal_approx(city.get_node("Sun").light_energy, 1.0)
			and _rooms(city)[1] == 0.0 and flakes.size() == 1 and not is_instance_valid(flakes[0]))
	light.free()
	baker.free()
	settings.apply()
	flakes = _flakes(city)
	_check("the next change of a setting gives the map a light again, and one snowfall", flakes.size() == 1 and _env(city) != shared)
	city.free()
	_check("the snowfall goes with the map", not is_instance_valid(flakes[0]))
	_use("medium")
	var again: Node3D = packed.instantiate()
	get_root().add_child(again)
	for i in 3:
		await process_frame
	_check("Seattle again, on Medium: the day as built, and the shared environment as it was", again.get_node(CityLight.NODE).light == "day"
			and _differ(_env(again), shared, ["ssao_radius", "ssao_light_affect"]).is_empty() and _state(shared) == before)
	again.free()
	print("city light: %s, %.1fs" % ["PASS" if _ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if _ok else 1)


## Every light on every preset, switched live, then through them all again in another order.
func _every_light(city: Node3D) -> void:
	for p in settings.PRESET_NAMES:
		settings.use_preset(p)
		_check("%s lights Seattle for the %s" % [p, settings.values.light], _bad(city, p, SettingsScript.PRESETS[p].light).is_empty())
		for light in LIGHTS:
			settings.set_value("light", light)
			var bad := _bad(city, p, light)
			_check("%s, %s (wrong: %s)" % [p, light, bad], bad.is_empty())
	_use("high", "day")
	var day := _state(_env(city))
	var sun := _state(city.get_node("Sun"))
	for light in ["overcast", "dusk", "morning", "overcast", "morning", "dusk", "day"]:
		settings.set_value("light", light)
	_check("day after every other light is day as it was: environment and sun", _state(_env(city)) == day and _state(city.get_node("Sun")) == sun)
	_check("and an unknown light changes nothing", not city.get_node(CityLight.NODE).apply("noon", true) and _state(_env(city)) == day)


## What is wrong with Seattle in `light` on preset `p`.
func _bad(city: Node3D, p: String, light: String) -> Array:
	var env := _env(city)
	var sun: DirectionalLight3D = city.get_node("Sun")
	var rich: bool = p in ["high", "ultra"]
	var bad := []
	if light == "day":
		# Settings gives the day its sky and its occlusion, as it did before V6; the rest is environment.tres.
		bad = _differ(env, shared, ["sky", "ssao_enabled", "ssao_radius", "ssao_light_affect", "ssil_enabled"])
		if (env.sky.sky_material is PhysicalSkyMaterial) != rich: bad.append("sky")
	else:
		for key in CityLight.LIGHTS[light]:
			if not _same(env.get(key), CityLight.LIGHTS[light][key]): bad.append(key)
		var kind: String = {"dusk": "ShaderMaterial", "morning": "PhysicalSkyMaterial", "overcast": "ProceduralSkyMaterial"}[light]
		if env.tonemap_mode != Environment.TONE_MAPPER_AGX: bad.append("film curve")
		if env.sky.sky_material.get_class() != kind or env.sky == settings.physical_sky(): bad.append("sky")
	if env.ssao_enabled != rich or env.ssil_enabled != (p == "ultra"): bad.append("occlusion")
	if sun.visible != (light != "dusk"): bad.append("sun visible")
	if not is_equal_approx(sun.light_energy, {"morning": 4.2, "overcast": 0.25}.get(light, 1.0)): bad.append("sun energy")
	if not is_equal_approx(sun.shadow_opacity, 0.5 if light == "overcast" else 1.0): bad.append("shadow opacity")
	var rays: Vector3 = CityLight.MORNING_RAYS.normalized() if light == "morning" else -Sun.toward(Sun.for_map("seattle"))
	if rad_to_deg((-sun.global_basis.z).angle_to(rays)) > 0.01: bad.append("sun direction")
	if _rooms(city) != (CityLight.ROOMS[light] if light in ["dusk", "morning"] else [0.05, 0.0]): bad.append("rooms %s" % [_rooms(city)])
	if city.get_node(VisualCells.NODE).get_node(StreetDetail.NODE).lamps_lit != (light == "dusk"): bad.append("street lamps")
	if rich and _glint(city) != SnowSurface.LIGHTS[light].pr_glint: bad.append("glints")
	if not rich and city.get_node_or_null(SnowSurface.NODE) != null: bad.append("snow surface")
	if _flakes(city).size() != (1 if rich and light == "overcast" else 0): bad.append("%d snowfalls" % _flakes(city).size())
	if city.find_children("*", "DirectionalLight3D", true, false).size() != 1: bad.append("suns")
	return bad


func _snowfall_checks(city: Node3D) -> void:
	_use("high", "overcast")
	var ride: Node = city.get_node("Ride")
	var flakes: CPUParticles3D = _flakes(city)[0]
	var probe := Probe.new()
	probe.flakes = flakes
	city.add_child(probe)
	var scope := Camera3D.new()
	var heli := Camera3D.new()
	city.add_child(scope)
	city.add_child(heli)
	var followed := []
	for cam: Camera3D in [ride.chase, ride.free_cam, scope, heli, ride.chase]:
		ride.use_camera(cam)
		for at in [Vector3(-1200, 90, -700), Vector3(2500, 300, 1400)]:
			cam.global_position = at
			await process_frame
			await process_frame
			var ahead := Vector3(probe.faces.x, 0.0, probe.faces.z) * CityLight.FLAKES_AHEAD_M
			followed.append(probe.camera == cam and probe.off.distance_to(Vector3.UP * CityLight.FLAKES_UP_M + ahead) < 0.001
					and flakes.global_basis.is_equal_approx(Basis()) and flakes.visible)
	# Each secret building at its middle lamp and at its doors, one of which has nothing of its own overhead. The Needle's lamps
	# hang over its open deck.
	var secrets: Node = city.get_node("Secrets")
	ride.use_camera(heli)
	for b: Dictionary in secrets.buildings:
		var middle: Vector3 = secrets._lamps[b.id].global_position
		var lamps: Array = b.lamps.map(func(q: Array) -> Vector3: return Vector3(q[0], q[1], q[2]))
		lamps.sort_custom(func(p: Vector3, q: Vector3) -> bool: return p.distance_to(middle) < q.distance_to(middle))
		var snows := []
		for at: Vector3 in [lamps[0]] + b.doors.map(func(d: Dictionary) -> Vector3: return Vector3(d.at[0], d.at[1], d.at[2])):
			heli.global_position = at
			await process_frame
			await process_frame
			snows.append(flakes.visible)
		_check("%s: snow at its middle lamp %s, at its doors %s" % [b.name, snows[0], snows.slice(1)],
				snows[0] == (b.id == "space_needle") and snows.slice(1).has(true))
	heli.global_position = Vector3(-1200, 90, -700)
	await process_frame
	await process_frame
	_check("and snow again outside", flakes.visible)
	ride.use_camera(ride.chase)
	probe.free()
	_check("one snowfall follows the chase, free, scope and heli cameras and the chase again: %s" % [followed],
			not followed.has(false) and _flakes(city) == [flakes] and not ride.chase.is_ancestor_of(flakes))
	settings.set_value("light", "morning")
	var gone := not is_instance_valid(flakes) and _flakes(city).is_empty()
	settings.set_value("light", "overcast")
	flakes = _flakes(city)[0]
	settings.set_value("shadows", "medium")
	_check("it goes when the light changes, and when the preset drops to Medium's shadows", gone and not is_instance_valid(flakes)
			and _flakes(city).is_empty())
	ride.use_camera(ride.free_cam)
	scope.free()
	heli.free()


## The V3 study (v3/winter.gd, stage 5) set up on the loaded map as descent.gd does, in each of its lights, over the map's
## day, the same light and the morning, whose sun stands elsewhere. Over the day it has what it had before the light was
## a setting, so the others have to leave it the same; and the city's own light has to match it, so that the study
## stays the reference. Only the sun's width is the preset's in the game and the study's own there.
func _study_checks(city: Node3D) -> void:
	var ride: Node = city.get_node("Ride")
	var course = null
	for c in ride.courses:
		if c.name == RUN:
			course = c
	if not _check("the run the study rides", course != null):
		return
	for light in ["dusk", "morning", "overcast"]:
		_use("high", light)
		var ours: Environment = _env(city).duplicate()
		var our_sun := _state(city.get_node("Sun"))
		var over := []
		var back := []
		var off := []
		for setting in ["day", light, "morning"]:
			_use("high", setting)
			var winter := Winter.new()
			city.add_child(winter)
			await winter.setup(city, course, 5, light)
			over.append([_state(_env(city)), _state(city.get_node("Sun")), _rooms(city), _flakes(city).size(),
					ride.chase.find_children("*", "CPUParticles3D", true, false).size()])
			if setting == "day":
				off = _differ(ours, _env(city), [])
				for key in ["visible", "light_color", "light_energy", "shadow_opacity", "transform"]:
					if (our_sun.visible or key == "visible") and not _same(our_sun[key], over[0][1][key]):
						off.append("sun " + key)
			var theirs := _env(city)
			settings.set_value("ao", "high")
			var held: bool = _env(city) == theirs and _rooms(city)[1] == 0.0 and _flakes(city).is_empty()
			settings.set_value("ao", "medium")
			winter.free()
			await process_frame
			var bad := _bad(city, "high", setting)
			back.append(held and bad.is_empty() and ride.chase.find_children("*", "CPUParticles3D", true, false).is_empty())
		_check("%s is the V3 study's: environment, sky and sun (differ: %s)" % [light, off], off.is_empty())
		_check("the study in %s is the same over the city's day, %s and morning, with no snowfall but its own" % [light, light],
				over[0] == over[1] and over[0] == over[2] and over[0][2][1] == 0.0 and over[0][3] == 0
				and over[0][4] == (1 if light == "overcast" else 0))
		_check("  it keeps the map's light off through a change of a setting, and gives it back on leaving: %s" % [back], not back.has(false))


func _use(preset: String, light := "") -> void:
	settings.values = SettingsScript.preset_values(preset)
	if light != "":
		settings.values.light = light
	settings.apply()


func _env(map: Node) -> Environment:
	return (map.get_node("Environment") as WorldEnvironment).environment


## `[lit_fraction, lit_energy]` on the city's walls, or every pair if its two materials disagree.
func _rooms(city: Node3D) -> Array:
	var got: Array = city.building_materials().map(func(m: ShaderMaterial) -> Array:
		return [m.get_shader_parameter("lit_fraction"), m.get_shader_parameter("lit_energy")])
	return got[0] if got[0] == got[1] else got


func _glint(city: Node3D) -> Variant:
	var on := city.get_node_or_null(SnowSurface.NODE)
	return city.get_node("Terrain3D").material.get("_shader_parameters").get(&"pr_glint") if on and on.is_dressed() else null


## The city light's snowfalls under `map`, wherever they hang.
func _flakes(map: Node) -> Array:
	return map.find_children("Snowfall*", "CPUParticles3D", true, false)


## Everything stored on `o`, its metadata and the resources inside it included.
func _state(o: Object) -> Dictionary:
	var out := {}
	for p in o.get_property_list():
		if p.usage & PROPERTY_USAGE_STORAGE and not p.name in ["script", "resource_path", "resource_scene_unique_id"]:
			var v: Variant = o.get(p.name)
			out[p.name] = _state(v) if v is Resource and not v is Shader else v
	return out


## The stored properties two environments hold differently, the sky's own among them, apart from `besides`.
func _differ(a: Environment, b: Environment, besides: Array) -> Array:
	var theirs := _state(b)
	var off := []
	var ours := _state(a)
	for key in ours:
		if not key in besides and not String(key).begins_with("metadata/") and not _same(ours[key], theirs.get(key)):
			off.append(key)
	return off


static func _same(a: Variant, b: Variant) -> bool:
	if typeof(a) == TYPE_FLOAT and typeof(b) in [TYPE_FLOAT, TYPE_INT]:
		return is_equal_approx(a, b)
	if typeof(a) == typeof(b) and typeof(a) in [TYPE_COLOR, TYPE_BASIS, TYPE_VECTOR3, TYPE_TRANSFORM3D]:
		return a.is_equal_approx(b)
	return a == b


func _check(what: String, cond: bool) -> bool:
	print("  %s: %s" % [what, "ok" if cond else "FAIL"])
	_ok = _ok and cond
	return cond
