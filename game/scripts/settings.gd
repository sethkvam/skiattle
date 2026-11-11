extends Node
## Settings (autoload "Settings"): window, render scale and upscaler, anti-aliasing, shadows, ambient
## occlusion and sky, with Low, Medium, High and Ultra presets, and the volumes (scripts/sound.gd), saved
## in user://settings.json beside best_times.json (scripts/ride.gd). The screen is
## scripts/settings_screen.gd, off the run picker.
##
## Everything is applied at run time: the window and the root viewport when a setting changes, and the
## sun, its shadows and the environment of every map as it enters the tree (Seattle and the ski areas,
## whose Sun and Environment tools/build_scene.gd and build_resort_scene.gd make). The scene files and
## assets/environment.tres are never changed. The sun is placed by scripts/sun.gd for the map's place.
##
## Medium is the look the game had before these settings: full resolution, 4x MSAA, Godot's default
## four shadow cascades over 3 km, the procedural sky and no ambient occlusion. High and Ultra add the
## look pass; the owner's bench of 2026-10-23 (tools/bench.gd, README, Graphics settings) held 60 fps on all four.
##
## SKIATTLE_PRESET=<low|medium|high|ultra> in the environment applies that preset for the run without
## saving it (for tools/capture.gd before and after), whatever the file says. A change on the screen in that run
## saves only what it changed over the file's own values (the owner's call of 2026-11-06).
## SKIATTLE_WINDOW=<windowed|fullscreen|exclusive_fullscreen> does the same for the window: a windowed
## 1920x1080 on a 1080p screen is clamped to the screen's usable area, 1920x1032 under Windows' title bar and
## taskbar (README, Windows), so a capture or a bench that must be 1080p there runs fullscreen.

const Sun = preload("res://scripts/sun.gd")
const WholeFile = preload("res://scripts/whole_file.gd")
const SettingsScreen = preload("res://scripts/settings_screen.gd")

signal changed

const PATH := "user://settings.json"
const VERSION := 1
const PRESET_NAMES: Array[String] = ["low", "medium", "high", "ultra"]
const DEFAULT_PRESET := "high"

## A volume's choices: how far up its slider, 0 being muted (volume_db).
const VOLUMES := [0.0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1.0]
## Every setting's choices, in the order the screen lists them; the values are what the file holds.
const OPTIONS := {
	"window_mode": ["windowed", "fullscreen", "exclusive_fullscreen"],
	"resolution": ["1280x720", "1600x900", "1920x1080", "2560x1440", "3840x2160"],
	"vsync": [true, false],
	"render_scale": [0.5, 0.59, 0.67, 0.77, 1.0],
	"upscaler": ["bilinear", "fsr", "fsr2", "metalfx_spatial", "metalfx_temporal"],
	"msaa": ["off", "2x", "4x", "8x"],
	"taa": [false, true],
	"screen_aa": ["off", "fxaa", "smaa"],
	"shadows": ["low", "medium", "high", "ultra"],
	"shadow_distance": [1000.0, 1500.0, 2000.0, 3000.0, 5000.0],
	"ao": ["off", "low", "medium", "high"],
	"ssil": [false, true],
	"sky": ["procedural", "physical"],
	"volume_master": VOLUMES,
	"volume_effects": VOLUMES,
	"volume_wind": VOLUMES,
}
## The display settings a preset leaves as they are.
const DISPLAY_DEFAULTS := {"window_mode": "windowed", "resolution": "1920x1080", "vsync": true}
## The volumes, which a preset leaves as they are too, and the bus each one sets
## (default_bus_layout.tres). Wind starts under the rest so it doesn't bury the snow at speed; a choice.
const SOUND_DEFAULTS := {"volume_master": 1.0, "volume_effects": 1.0, "volume_wind": 0.8}
const VOLUME_BUS := {"volume_master": &"Master", "volume_effects": &"Effects", "volume_wind": &"Wind"}
const MUTED_DB := -80.0
## What each preset sets. Medium is the game before these settings; High and Ultra add the look pass.
const PRESETS := {
	"low": {"render_scale": 0.67, "upscaler": "fsr", "msaa": "off", "taa": false, "screen_aa": "fxaa",
			"shadows": "low", "shadow_distance": 1500.0, "ao": "off", "ssil": false, "sky": "procedural"},
	"medium": {"render_scale": 1.0, "upscaler": "bilinear", "msaa": "4x", "taa": false, "screen_aa": "off",
			"shadows": "medium", "shadow_distance": 3000.0, "ao": "off", "ssil": false, "sky": "procedural"},
	"high": {"render_scale": 1.0, "upscaler": "bilinear", "msaa": "4x", "taa": false, "screen_aa": "off",
			"shadows": "high", "shadow_distance": 3000.0, "ao": "medium", "ssil": false, "sky": "physical"},
	"ultra": {"render_scale": 1.0, "upscaler": "bilinear", "msaa": "4x", "taa": true, "screen_aa": "off",
			"shadows": "ultra", "shadow_distance": 3000.0, "ao": "high", "ssil": true, "sky": "physical"},
}
## Shadow quality: the directional shadow atlas (pixels a side; each of four cascades gets a quarter),
## cascades, where they split as fractions of the shadow distance, blending between them, the soft
## filter, and the sun's angular diameter (0.53°, Allen's Astrophysical Quantities), which gives
## shadows that soften away from what casts them and the sun its disk in the physical sky. Medium is
## Godot's defaults, as the game had them: at 3 km the nearest cascade reaches 300 m. High and Ultra
## end it at 60 m and 45 m, so the skier's own shadow and the trees' round it stay sharp.
const SHADOW := {
	"low": {"atlas": 2048, "mode": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "splits": [0.2, 0.5, 1.0],
			"blend": false, "filter": RenderingServer.SHADOW_QUALITY_HARD, "angular": 0.0},
	"medium": {"atlas": 4096, "mode": DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, "splits": [0.1, 0.2, 0.5],
			"blend": false, "filter": RenderingServer.SHADOW_QUALITY_SOFT_LOW, "angular": 0.0},
	"high": {"atlas": 4096, "mode": DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, "splits": [0.02, 0.08, 0.3],
			"blend": true, "filter": RenderingServer.SHADOW_QUALITY_SOFT_LOW, "angular": 0.0},
	"ultra": {"atlas": 8192, "mode": DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, "splits": [0.015, 0.06, 0.25],
			"blend": true, "filter": RenderingServer.SHADOW_QUALITY_SOFT_HIGH, "angular": 0.53},
}
## Screen-space ambient occlusion: Godot's quality level, whether it runs at half resolution, and its
## radius in metres, about the depth of an eave, a deck over the street or a tree's crown off the snow.
## It fades out from 50 m to 300 m and darkens only the sky's light, not the sun's.
const AO := {
	"low": {"quality": RenderingServer.ENV_SSAO_QUALITY_LOW, "half": true},
	"medium": {"quality": RenderingServer.ENV_SSAO_QUALITY_MEDIUM, "half": true},
	"high": {"quality": RenderingServer.ENV_SSAO_QUALITY_HIGH, "half": false},
}
## The physical sky: Godot's scattering at a clear day's turbidity (3 on Preetham's scale, where 2 is
## very clear and 10, Godot's default, hazy), brightened so the sky lights an upward face as much as
## environment.tres's procedural sky does. At the game's sun Godot's physical sky gives 0.055 (linear
## luminance, cosine-weighted over the sky) to the procedural sky's 0.210: tools/sky_radiance.py, from
## the 4.7 shader code. Unbrightened, every shadow and sky-lit face would fall to a quarter.
const PHYSICAL_SKY := {"turbidity": 3.0, "energy_multiplier": 3.8}
const AO_RADIUS_M := 2.0
const AO_INTENSITY := 2.0
const AO_FADE_M := [50.0, 300.0]
const MSAA := {"off": Viewport.MSAA_DISABLED, "2x": Viewport.MSAA_2X, "4x": Viewport.MSAA_4X, "8x": Viewport.MSAA_8X}
const SCREEN_AA := {"off": Viewport.SCREEN_SPACE_AA_DISABLED, "fxaa": Viewport.SCREEN_SPACE_AA_FXAA,
		"smaa": Viewport.SCREEN_SPACE_AA_SMAA}
const UPSCALER := {"bilinear": Viewport.SCALING_3D_MODE_BILINEAR, "fsr": Viewport.SCALING_3D_MODE_FSR,
		"fsr2": Viewport.SCALING_3D_MODE_FSR2, "metalfx_spatial": Viewport.SCALING_3D_MODE_METALFX_SPATIAL,
		"metalfx_temporal": Viewport.SCALING_3D_MODE_METALFX_TEMPORAL}
const WINDOW_MODE := {"windowed": Window.MODE_WINDOWED, "fullscreen": Window.MODE_FULLSCREEN,
		"exclusive_fullscreen": Window.MODE_EXCLUSIVE_FULLSCREEN}

## Where the settings are read from and saved to (the test points it elsewhere).
var path := PATH
var values := {}
## How the last load went: "ok", "missing", "unreadable" (not JSON or not a settings file) or "env".
var load_status := ""
## The sun as last placed on a map (scripts/sun.gd for_map), for the screen.
var sun := {}
var _window_applied := {}
var _physical_sky: Sky


func _ready() -> void:
	load_initial()
	apply()
	get_tree().root.child_entered_tree.connect(_on_root_child)


## The settings to start with: SKIATTLE_PRESET's preset if it names one, else the file's.
func load_initial() -> void:
	var forced := OS.get_environment("SKIATTLE_PRESET").to_lower()
	if forced in PRESET_NAMES:
		values = preset_values(forced)
		load_status = "env"
	else:
		load_file()


## The full settings for a preset name, with the display settings at their defaults.
static func preset_values(preset_name: String) -> Dictionary:
	var v := DISPLAY_DEFAULTS.duplicate()
	v.merge(SOUND_DEFAULTS)
	v.merge(PRESETS.get(preset_name, PRESETS[DEFAULT_PRESET]), true)
	return v


## The preset the values match, or "custom".
static func matching_preset(v: Dictionary) -> String:
	for p in PRESET_NAMES:
		var ok := true
		for key in PRESETS[p]:
			ok = ok and option_index(key, v.get(key)) == option_index(key, PRESETS[p][key])
		if ok:
			return p
	return "custom"


## Index of value among the setting's OPTIONS, or -1. Numbers compare approximately (JSON reads them
## back as floats).
static func option_index(key: String, value) -> int:
	var opts: Array = OPTIONS.get(key, [])
	for i in opts.size():
		var o = opts[i]
		if typeof(o) == TYPE_FLOAT:
			if (typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT) and is_equal_approx(float(value), o):
				return i
		elif typeof(o) == typeof(value) and o == value:
			return i
	return -1


## Read the settings file into values. A missing or unreadable file gives the default preset; a setting
## missing from the file, or not one of its choices, gets the default preset's value.
func load_file() -> void:
	var read := read_file(path)
	values = read.values
	load_status = read.status


## The settings in the file at p, as load_file() takes them: {values, status}, status "ok", "missing" or "unreadable".
static func read_file(p: String) -> Dictionary:
	var v := preset_values(DEFAULT_PRESET)
	var d = WholeFile.read_json(p)
	if not FileAccess.file_exists(p):
		return {"values": v, "status": "missing"}
	if not (d is Dictionary and d.get("values") is Dictionary):
		return {"values": v, "status": "unreadable"}
	for key in OPTIONS:
		var i := option_index(key, d.values.get(key))
		if i >= 0:
			v[key] = OPTIONS[key][i]
	return {"values": v, "status": "ok"}


func save_file() -> bool:
	return _write(values)


func _write(v: Dictionary) -> bool:
	if not WholeFile.write(path, JSON.stringify({"version": VERSION, "preset": matching_preset(v), "values": v}, "  ")):
		push_warning("settings: can't write %s" % path)
		return false
	return true


## Saves a change of these keys: values whole, or under SKIATTLE_PRESET only these keys over the file's own values,
## so the run's preset never reaches the file (the owner's call of 2026-11-06).
func _save_change(keys: Array) -> bool:
	if load_status != "env":
		return save_file()
	var own: Dictionary = read_file(path).values
	for key in keys:
		own[key] = values[key]
	return _write(own)


## Change one setting (from the screen): apply it and save.
func set_value(key: String, value) -> void:
	var i := option_index(key, value)
	if i < 0:
		push_warning("settings: %s can't be %s" % [key, value])
		return
	values[key] = OPTIONS[key][i]
	apply()
	_save_change([key])


## Switch to a preset, keeping the window, resolution, vsync and volumes: apply it and save.
func use_preset(preset_name: String) -> void:
	var keep := {}
	for key in DISPLAY_DEFAULTS:
		keep[key] = values.get(key, DISPLAY_DEFAULTS[key])
	for key in SOUND_DEFAULTS:
		keep[key] = values.get(key, SOUND_DEFAULTS[key])
	values = preset_values(preset_name)
	values.merge(keep, true)
	apply()
	_save_change(PRESETS.get(preset_name, PRESETS[DEFAULT_PRESET]).keys())


## Apply values to the window, the audio buses, the root viewport, the renderer's global shadow and AO
## settings, and every map in the tree.
func apply() -> void:
	_apply_window()
	_apply_volumes()
	var vp := get_tree().root
	vp.scaling_3d_mode = UPSCALER[values.upscaler]
	vp.scaling_3d_scale = values.render_scale
	vp.msaa_3d = MSAA[values.msaa]
	vp.use_taa = values.taa
	vp.screen_space_aa = SCREEN_AA[values.screen_aa]
	var sh: Dictionary = SHADOW[values.shadows]
	RenderingServer.directional_shadow_atlas_set_size(sh.atlas, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(sh.filter)
	var ao: Dictionary = AO.get(values.ao, AO.medium)
	RenderingServer.environment_set_ssao_quality(ao.quality, ao.half, 0.5, 2, AO_FADE_M[0], AO_FADE_M[1])
	RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_MEDIUM, true, 0.5, 4,
			AO_FADE_M[0], AO_FADE_M[1])
	for child in get_tree().root.get_children():
		apply_map(child)
	changed.emit()


func _apply_window() -> void:
	var mode: String = values.window_mode
	var forced := OS.get_environment("SKIATTLE_WINDOW").to_lower()
	if forced in WINDOW_MODE:
		mode = forced
	var want := {"mode": mode, "resolution": values.resolution, "vsync": values.vsync}
	if want == _window_applied or DisplayServer.get_name() == "headless":
		_window_applied = want
		return
	_window_applied = want
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if values.vsync else DisplayServer.VSYNC_DISABLED)
	var w := get_tree().root
	w.mode = WINDOW_MODE[mode]
	if mode == "windowed":
		var size := resolution_size(values.resolution)
		var screen := DisplayServer.screen_get_usable_rect(w.current_screen)
		w.size = Vector2i(mini(size.x, screen.size.x), mini(size.y, screen.size.y))
		w.position = screen.position + (screen.size - w.size) / 2


## Each bus at its slider's level; a slider at 0 mutes its bus, and Master's mutes them all.
func _apply_volumes() -> void:
	for key in VOLUME_BUS:
		var bus := AudioServer.get_bus_index(VOLUME_BUS[key])
		AudioServer.set_bus_volume_db(bus, volume_db(values[key]))
		AudioServer.set_bus_mute(bus, values[key] <= 0.0 or values.volume_master <= 0.0)


## A slider's level in dB: its square as the gain, so the middle of the slider sounds about half as loud
## (12 dB down) rather than barely down (6 dB), and 0 is MUTED_DB.
static func volume_db(v: float) -> float:
	return maxf(linear_to_db(v * v), MUTED_DB) if v > 0.0 else MUTED_DB


static func resolution_size(res: String) -> Vector2i:
	var p := res.split("x")
	return Vector2i(int(p[0]), int(p[1]))


## The sun, its shadows and the environment of a map: any scene loaded from a file that has a Sun or a
## WorldEnvironment among its children. A scene being built by a tool (no file yet) is left alone.
func apply_map(root: Node) -> void:
	if root.scene_file_path == "":
		return
	var light := root.get_node_or_null("Sun") as DirectionalLight3D
	if light:
		_apply_sun(light, String(root.get_meta("map_key", "seattle")))
	for we in root.find_children("*", "WorldEnvironment", false, false):
		if we.environment:
			_apply_environment(we.environment)


func _apply_sun(light: DirectionalLight3D, map_key: String) -> void:
	sun = Sun.for_map(map_key)
	sun["map"] = map_key
	light.rotation_degrees = Sun.light_rotation_degrees(sun)
	var sh: Dictionary = SHADOW[values.shadows]
	light.shadow_enabled = true
	light.directional_shadow_mode = sh.mode
	light.directional_shadow_split_1 = sh.splits[0]
	light.directional_shadow_split_2 = sh.splits[1]
	light.directional_shadow_split_3 = sh.splits[2]
	light.directional_shadow_blend_splits = sh.blend
	light.directional_shadow_max_distance = values.shadow_distance
	light.light_angular_distance = sh.angular


func _apply_environment(env: Environment) -> void:
	if not env.has_meta("procedural_sky"):
		env.set_meta("procedural_sky", env.sky)  # environment.tres's own sky
	env.sky = physical_sky() if values.sky == "physical" else env.get_meta("procedural_sky")
	env.ssao_enabled = values.ao != "off"
	env.ssao_radius = AO_RADIUS_M
	env.ssao_intensity = AO_INTENSITY
	env.ssao_light_affect = 0.0
	env.ssil_enabled = values.ssil


## Godot's physical sky (Rayleigh and Mie scattering, Preetham's turbidity), lit by the map's Sun.
func physical_sky() -> Sky:
	if _physical_sky == null:
		var mat := PhysicalSkyMaterial.new()
		mat.turbidity = PHYSICAL_SKY.turbidity
		mat.energy_multiplier = PHYSICAL_SKY.energy_multiplier
		_physical_sky = Sky.new()
		_physical_sky.sky_material = mat
	return _physical_sky


## A scene entered the tree: apply once its nodes are all in (it may be gone again by then).
func _on_root_child(node: Node) -> void:
	_apply_map_later.call_deferred(weakref(node))


func _apply_map_later(ref: WeakRef) -> void:
	var node = ref.get_ref()
	if node and node.is_inside_tree():
		apply_map(node)


## The settings screen, for the run picker (run_picker.gd) to add to its HUD.
func make_screen() -> Control:
	var s: Control = SettingsScreen.new()
	s.settings = self
	return s
