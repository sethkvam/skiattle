extends Node
## Graphics and audio settings autoload ("Settings").
##
## Manages window configuration, 3D render scale and upscaler, anti-aliasing, shadow quality,
## ambient occlusion, indirect lighting, sky model, Seattle's light, and audio bus volumes, with Low,
## Medium, High, and Ultra graphics presets. Settings persist in `user://settings.json` and are presented in
## `scripts/settings_screen.gd`.
##
## All settings apply dynamically at runtime to the window, root viewport, audio buses, and every
## map scene's `Sun` and `WorldEnvironment` nodes as scenes enter the tree. `scripts/city_light.gd` gives
## each map its own copy of `assets/environment.tres`, so neither that file nor the resource the maps share
## is ever changed. Solar direction is computed per map by `scripts/sun.gd`.
##
## Low keeps the plain ground, the far trees and flat windows. Medium wears the snow, the near trees, the tracks, the
## street kits and the rooms behind the windows under the built scenes' own shadows, with temporal anti-aliasing over 2x
## MSAA. High adds tighter shadow cascades, ambient occlusion, the haze of the photographed sky, contact shadows,
## reflections and motion blur. Ultra adds the light that bounces off nearby surfaces and the finest tier of each. High
## and Ultra light Seattle for the blue hour.
##
## Environment variable overrides:
## - `SKIATTLE_PRESET=<low|medium|high|ultra>` applies that preset for the current run without
##   overwriting the saved file. Any setting edited in the UI during an overridden run patches only
##   the modified keys over the file's existing values.
## - `SKIATTLE_LIGHT=<day|dusk|morning|overcast>` applies that light for the current run, over the saved file's or
##   `SKIATTLE_PRESET`'s, and leaves the file alone in the same way. An unknown light is ignored with a warning.
## - `SKIATTLE_WINDOW=<windowed|fullscreen|exclusive_fullscreen>` overrides window mode for the run
##   (useful when headless or automated captures require exact 1920x1080 dimensions without desktop
##   taskbar clamping).

## Preloaded solar position helper, also read by `settings_screen.gd` for display metadata.
const Sun = preload("res://scripts/sun.gd")
const WholeFile = preload("res://scripts/whole_file.gd")
const SnowSurface = preload("res://scripts/snow_surface.gd")
const CityLight = preload("res://scripts/city_light.gd")
const SettingsScreen = preload("res://scripts/settings_screen.gd")

## Emitted after apply() updates the window, audio buses, renderer, and loaded maps.
signal changed

## Default user-data path where settings JSON is stored.
const PATH := "user://settings.json"
## Schema version written to the settings JSON file.
const VERSION := 1
## Ordered graphics preset names from lowest to highest fidelity.
const PRESET_NAMES: Array[String] = ["low", "medium", "high", "ultra"]
## Preset applied when no settings file exists or when falling back from invalid values.
const DEFAULT_PRESET := "high"

## Discrete volume slider steps from 0.0 (muted) to 1.0 (full level).
const VOLUMES := [0.0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1.0]
## Valid choices for every setting key, in the exact order shown in the settings UI.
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
	"air": ["simple", "full", "lit"],
	"contact_shadows": [false, true],
	"reflections": ["off", "low", "high"],
	"bloom": [false, true],
	"motion_blur": ["off", "low", "high"],
	"light": ["day", "dusk", "morning", "overcast"],
	"volume_master": VOLUMES,
	"volume_effects": VOLUMES,
	"volume_wind": VOLUMES,
}
## Default display settings preserved when switching graphics presets.
const DISPLAY_DEFAULTS := {"window_mode": "windowed", "resolution": "1920x1080", "vsync": true}
## Default audio slider values preserved when switching graphics presets.
## Wind starts slightly below effects so wind roar does not drown out snow feedback at speed.
const SOUND_DEFAULTS := {"volume_master": 1.0, "volume_effects": 1.0, "volume_wind": 0.8}
## Mapping from volume setting keys to AudioServer bus names in `default_bus_layout.tres`.
const VOLUME_BUS := {"volume_master": &"Master", "volume_effects": &"Effects", "volume_wind": &"Wind"}
## Gain floor in dB applied when a volume slider is set to 0.0.
const MUTED_DB := -80.0
## Graphics setting bundles for each named preset.
const PRESETS := {
	"low": {"render_scale": 0.67, "upscaler": "fsr", "msaa": "off", "taa": false, "screen_aa": "fxaa",
			"shadows": "low", "shadow_distance": 1500.0, "ao": "off", "ssil": false, "air": "simple",
			"contact_shadows": false, "reflections": "off", "bloom": false, "motion_blur": "off", "light": "day"},
	"medium": {"render_scale": 1.0, "upscaler": "bilinear", "msaa": "2x", "taa": true, "screen_aa": "off",
			"shadows": "medium", "shadow_distance": 3000.0, "ao": "off", "ssil": false, "air": "simple",
			"contact_shadows": false, "reflections": "off", "bloom": true, "motion_blur": "off", "light": "day"},
	"high": {"render_scale": 1.0, "upscaler": "bilinear", "msaa": "2x", "taa": true, "screen_aa": "off",
			"shadows": "high", "shadow_distance": 3000.0, "ao": "medium", "ssil": false, "air": "full",
			"contact_shadows": true, "reflections": "low", "bloom": true, "motion_blur": "low", "light": "dusk"},
	"ultra": {"render_scale": 1.0, "upscaler": "bilinear", "msaa": "4x", "taa": true, "screen_aa": "off",
			"shadows": "ultra", "shadow_distance": 3000.0, "ao": "high", "ssil": true, "air": "lit",
			"contact_shadows": true, "reflections": "high", "bloom": true, "motion_blur": "high", "light": "dusk"},
}
## Directional shadow quality tiers: atlas size in pixels, cascade split mode, normalized cascade
## split distances, split blending, soft filter quality, and solar angular diameter in degrees. Medium uses Godot's
## defaults (nearest cascade reaching 300 m at 3 km), while High and Ultra pull the nearest cascade in to 60 m and 24 m
## to keep the shadows of the skier and nearby trees crisp. The sun is a point on every tier: given its 0.53 degrees,
## Godot looks for what blocks it across the depth of the whole map (28 m either side at 3 km), which blurred the shadows
## of trees and riders away on Ultra until task V18.
const SHADOW := {
	"low": {"atlas": 2048, "mode": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "splits": [0.2, 0.5, 1.0],
			"blend": false, "filter": RenderingServer.SHADOW_QUALITY_HARD, "angular": 0.0},
	"medium": {"atlas": 4096, "mode": DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, "splits": [0.1, 0.2, 0.5],
			"blend": false, "filter": RenderingServer.SHADOW_QUALITY_SOFT_LOW, "angular": 0.0},
	"high": {"atlas": 4096, "mode": DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, "splits": [0.02, 0.08, 0.3],
			"blend": true, "filter": RenderingServer.SHADOW_QUALITY_SOFT_LOW, "angular": 0.0},
	"ultra": {"atlas": 8192, "mode": DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, "splits": [0.008, 0.032, 0.16],
			"blend": true, "filter": RenderingServer.SHADOW_QUALITY_SOFT_HIGH, "angular": 0.0},
}
## Shadow tiers at which a map's ground wears the snow surface (tasks V10, V16). It follows the shadow setting, as the
## near trees and street kits do (`VisualCells.DETAIL_SHADOWS`), so a custom mix of settings behaves the same whichever
## preset it started from. Low keeps the plain ground as built. Medium has worn it since task V18: with the near trees and
## the tracks it is 0.6 ms of an RTX 4070 SUPER's frame at 1080p.
const SNOW_SURFACE_SHADOWS := ["medium", "high", "ultra"]
## Shadow tiers at which a light brings its falling snow (task V6), by the same rule. Its sky, sun, haze and lit windows are
## every preset's; Low lights flat panes (`FACADE_DETAIL`).
const LIGHT_EFFECTS_SHADOWS := ["high", "ultra"]
## What the city's buildings (`shaders/building.gdshader`, task V5) spend on their windows, by shadow quality, which is what
## separates the presets' frame budgets: the room behind each pane (`interiors`, one ray against a box per pixel of a near
## window) and each pane's tilt (`pane_wobble`). Low keeps the built scenes' flat windows, and
## every other preset turns both on. `houses_m` is how far off low-rise buildings are drawn: at 14 km, the length of the
## map, every hill in sight has its houses, for 0.4 to 0.6 ms of an RTX 4070 SUPER's frame at 1080p.
const FACADE_DETAIL := {
	"low": {"interiors": 0.0, "pane_wobble": 0.0, "houses_m": 3500.0},
	"medium": {"interiors": 1.0, "pane_wobble": 1.0, "houses_m": 7000.0},
	"high": {"interiors": 1.0, "pane_wobble": 1.0, "houses_m": 14000.0},
	"ultra": {"interiors": 1.0, "pane_wobble": 1.0, "houses_m": 14000.0},
}
## Screen-space ambient occlusion quality tiers mapping to RenderingServer quality and resolution.
const AO := {
	"low": {"quality": RenderingServer.ENV_SSAO_QUALITY_LOW, "half": true},
	"medium": {"quality": RenderingServer.ENV_SSAO_QUALITY_MEDIUM, "half": true},
	"high": {"quality": RenderingServer.ENV_SSAO_QUALITY_HIGH, "half": false},
}
## Steps a screen-space reflection takes, and whether it is traced at half the resolution.
const REFLECTIONS := {"low": {"steps": 32, "half": true}, "high": {"steps": 96, "half": false}}
## How much of the shutter's travel (`lens.gd`) each choice of motion blur draws.
const MOTION_BLUR := {"off": 0.0, "low": 0.5, "high": 1.0}
## SSAO sampling radius in metres, sized around building eaves, decks, and tree crowns.
const AO_RADIUS_M := 2.0
## SSAO darkening intensity applied to ambient sky light (direct sunlight is unaffected).
const AO_INTENSITY := 2.0
## `[fade_start_m, fade_end_m]` distance range in metres over which SSAO and SSIL fade out.
const AO_FADE_M := [50.0, 300.0]
## Mapping from MSAA option strings to Godot Viewport MSAA enum values.
const MSAA := {"off": Viewport.MSAA_DISABLED, "2x": Viewport.MSAA_2X, "4x": Viewport.MSAA_4X, "8x": Viewport.MSAA_8X}
## Mapping from screen-space AA option strings to Godot Viewport enum values.
const SCREEN_AA := {"off": Viewport.SCREEN_SPACE_AA_DISABLED, "fxaa": Viewport.SCREEN_SPACE_AA_FXAA,
		"smaa": Viewport.SCREEN_SPACE_AA_SMAA}
## Mapping from upscaler option strings to Godot Viewport 3D scaling enum values.
const UPSCALER := {"bilinear": Viewport.SCALING_3D_MODE_BILINEAR, "fsr": Viewport.SCALING_3D_MODE_FSR,
		"fsr2": Viewport.SCALING_3D_MODE_FSR2, "metalfx_spatial": Viewport.SCALING_3D_MODE_METALFX_SPATIAL,
		"metalfx_temporal": Viewport.SCALING_3D_MODE_METALFX_TEMPORAL}
## Mapping from window mode option strings to Godot Window.Mode enum values.
const WINDOW_MODE := {"windowed": Window.MODE_WINDOWED, "fullscreen": Window.MODE_FULLSCREEN,
		"exclusive_fullscreen": Window.MODE_EXCLUSIVE_FULLSCREEN}

## Active file path used for loading and saving settings (can be redirected by tests).
var path := PATH
## Active dictionary of validated setting keys and values.
var values := {}
## Result of the most recent load: "ok", "missing", "unreadable", or "env" when SKIATTLE_PRESET or SKIATTLE_LIGHT set
## part of `values`, which `_save_change()` then keeps out of the file.
var load_status := ""
## Solar position dictionary last computed by `Sun.for_map()` for the active map, plus its `map` key.
var sun := {}

var _window_applied := {}


func _ready() -> void:
	load_initial()
	apply()
	get_tree().root.child_entered_tree.connect(_on_root_child)


## Loads startup settings, honoring `SKIATTLE_PRESET` when set to a valid preset name or reading
## from `path` otherwise, then puts `SKIATTLE_LIGHT` over either.
func load_initial() -> void:
	var forced := OS.get_environment("SKIATTLE_PRESET").to_lower()
	if forced in PRESET_NAMES:
		values = preset_values(forced)
		load_status = "env"
	else:
		load_file()
	var light := forced_light()
	if light != "":
		values.light = light
		load_status = "env"


## Returns the light `SKIATTLE_LIGHT` asks for, or "" when it is unset or names none of `OPTIONS.light`.
static func forced_light() -> String:
	var light := OS.get_environment("SKIATTLE_LIGHT").to_lower()
	if light != "" and not light in OPTIONS.light:
		push_warning("settings: no light %s in SKIATTLE_LIGHT (%s)" % [light, ", ".join(OPTIONS.light)])
		return ""
	return light


## Returns a complete settings dictionary for `preset_name` combined with display and sound defaults.
static func preset_values(preset_name: String) -> Dictionary:
	var v := DISPLAY_DEFAULTS.duplicate()
	v.merge(SOUND_DEFAULTS)
	v.merge(PRESETS.get(preset_name, PRESETS[DEFAULT_PRESET]), true)
	return v


## Returns the preset name that `v` matches across all graphics keys, or "custom".
static func matching_preset(v: Dictionary) -> String:
	for p in PRESET_NAMES:
		if PRESETS[p].keys().all(func(k: String) -> bool: return option_index(k, v.get(k)) == option_index(k, PRESETS[p][k])):
			return p
	return "custom"


## Returns true when settings `v` give a map's ground the snow surface.
static func wants_snow_surface(v: Dictionary) -> bool:
	return v.get("shadows") in SNOW_SURFACE_SHADOWS


## Returns true when settings `v` pay for a light's falling snow.
static func wants_light_effects(v: Dictionary) -> bool:
	return v.get("shadows") in LIGHT_EFFECTS_SHADOWS


## Returns the index of `value` in `OPTIONS[key]`, or -1 if invalid.
## Numeric choices compare approximately so integers and JSON floats match cleanly.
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


## Loads `path` into `values` and updates `load_status`.
## Missing or unreadable files fall back to DEFAULT_PRESET, and invalid individual keys fall back
## to their default preset value, except the light (`read_file()`).
func load_file() -> void:
	var read := read_file(path)
	values = read.values
	load_status = read.status


## Reads and validates a settings JSON file at `p`, returning `{values, status}` where `status` is
## "ok", "missing", or "unreadable". A file with no light, as every one saved before V6, or an unknown one takes the
## light of the preset it names, and the day for a custom mix, so a saved Medium stays Medium.
static func read_file(p: String) -> Dictionary:
	var v := preset_values(DEFAULT_PRESET)
	# Call WholeFile.read_json() before file_exists() so an interrupted rename temp file is recovered.
	var d = WholeFile.read_json(p)
	if not FileAccess.file_exists(p):
		return {"values": v, "status": "missing"}
	if not (d is Dictionary and d.get("values") is Dictionary):
		return {"values": v, "status": "unreadable"}
	var named = d.get("preset")
	if named is String and PRESETS.has(named):
		v = preset_values(named)  # for the settings added since the file was saved
	else:
		v.light = "day"
	for key in OPTIONS:
		var i := option_index(key, d.values.get(key))
		if i >= 0:
			v[key] = OPTIONS[key][i]
	return {"values": v, "status": "ok"}


## Writes the current `values` dictionary atomically to `path`. Returns true on success.
func save_file() -> bool:
	return _write(values)


func _write(v: Dictionary) -> bool:
	if not WholeFile.write(path, JSON.stringify({"version": VERSION, "preset": matching_preset(v), "values": v}, "  ")):
		push_warning("settings: can't write %s" % path)
		return false
	return true


# Saves updated settings to disk. Under SKIATTLE_PRESET or SKIATTLE_LIGHT, only the keys explicitly changed by the
# player are patched onto the file's existing values so the temporary ones never overwrite disk.
func _save_change(keys: Array) -> bool:
	if load_status != "env":
		return save_file()
	var own: Dictionary = read_file(path).values
	for key in keys:
		own[key] = values[key]
	return _write(own)


## Updates a single validated setting key, applies it immediately, and saves the change to disk.
func set_value(key: String, value) -> void:
	var i := option_index(key, value)
	if i < 0:
		push_warning("settings: %s can't be %s" % [key, value])
		return
	values[key] = OPTIONS[key][i]
	apply()
	_save_change([key])


## Applies graphics preset `preset_name` while keeping current display and volume settings, then
## applies and saves the updated graphics keys.
func use_preset(preset_name: String) -> void:
	var preset: Dictionary = PRESETS.get(preset_name, PRESETS[DEFAULT_PRESET])
	var next := preset_values(preset_name)
	for key in next:
		if not preset.has(key) and values.has(key):
			next[key] = values[key]
	values = next
	apply()
	_save_change(preset.keys())


## Applies `values` to the window, audio buses, root viewport, global renderer shadow and AO state,
## and every map currently in the scene tree, then emits `changed`.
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
	RenderingServer.environment_set_ssr_half_size(REFLECTIONS.get(values.reflections, REFLECTIONS.low).half)
	vp.use_debanding = true
	for child in get_tree().root.get_children():
		apply_map(child)
	changed.emit()


## What the lens (`scripts/lens.gd`, through `city_light.gd`) draws on the current settings: `contact` shadows, the `air` as
## a pass of its own and not the engine's fog, whether that air is `lit` by the lamps and the sun, `bloom` and `blur`.
func lens() -> Dictionary:
	return {"contact": values.contact_shadows, "air": values.air != "simple", "lit": values.air == "lit", "bloom": values.bloom,
			"blur": MOTION_BLUR[values.motion_blur]}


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


# Sets each audio bus gain and mute flag. A slider at 0 mutes its bus, and Master at 0 mutes all.
func _apply_volumes() -> void:
	for key in VOLUME_BUS:
		var bus := AudioServer.get_bus_index(VOLUME_BUS[key])
		AudioServer.set_bus_volume_db(bus, volume_db(values[key]))
		AudioServer.set_bus_mute(bus, values[key] <= 0.0 or values.volume_master <= 0.0)


## Converts a `[0.0, 1.0]` volume slider value into decibels using a squared gain curve so 0.5
## attenuates by about 12 dB (perceived half loudness) and 0.0 returns MUTED_DB.
static func volume_db(v: float) -> float:
	return maxf(linear_to_db(v * v), MUTED_DB) if v > 0.0 else MUTED_DB


## Parses a `"WxH"` resolution string into a `Vector2i`.
static func resolution_size(res: String) -> Vector2i:
	var p := res.split("x")
	return Vector2i(int(p[0]), int(p[1]))


## The building shader's `interiors` and `pane_wobble`, and how far houses are drawn, for the current shadow quality
## (FACADE_DETAIL).
func facade_detail() -> Dictionary:
	return FACADE_DETAIL.get(values.get("shadows", ""), FACADE_DETAIL.low)


## Applies solar orientation, shadow cascades, and environment settings to a loaded map scene root, the
## building shader's detail to a root that has one (`seattle.gd`), and then the light over all of them.
## Ignores unsaved scenes (empty `scene_file_path`) so scene-builder tools are unaffected.
func apply_map(root: Node) -> void:
	if root.scene_file_path == "":
		return
	var city_light := CityLight.attach(root)  # first, for the map's own copy of the environment
	var light := root.get_node_or_null("Sun") as DirectionalLight3D
	if light:
		_apply_sun(light, String(root.get_meta("map_key", "seattle")))
	for we in root.find_children("*", "WorldEnvironment", false, false):
		if we.environment:
			_apply_environment(we.environment)
	_apply_snow_surface(root)
	if root.has_method("set_facade_detail"):
		root.set_facade_detail(facade_detail())
	if city_light:
		city_light.apply(values.light, wants_light_effects(values), lens())


# A map's snow surface, Seattle's or a ski area's, follows the preset: attached on Medium, High and Ultra, and
# detached on Low, which puts the terrain's material back as it was. A study that needs the snow whatever the preset (v3/winter.gd)
# pins its surface.
func _apply_snow_surface(root: Node) -> void:
	if root.get_node_or_null("Terrain3D") == null:
		return
	if wants_snow_surface(values):
		SnowSurface.attach(root)
		return
	var on := root.get_node_or_null(SnowSurface.NODE)
	if on != null and not on.pinned:
		SnowSurface.detach(root)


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
	env.ssao_enabled = values.ao != "off"
	env.ssao_radius = AO_RADIUS_M
	env.ssao_intensity = AO_INTENSITY
	env.ssao_light_affect = 0.0
	env.ssil_enabled = values.ssil
	env.ssr_enabled = values.reflections != "off"
	if env.ssr_enabled:
		env.ssr_max_steps = REFLECTIONS[values.reflections].steps
		env.ssr_fade_in = 0.05
		env.ssr_fade_out = 2.0
		env.ssr_depth_tolerance = 0.6


# Applies settings to a newly entered root child on the next idle frame once all children are ready.
func _on_root_child(node: Node) -> void:
	_apply_map_later.call_deferred(weakref(node))


func _apply_map_later(ref: WeakRef) -> void:
	var node = ref.get_ref()
	if node and node.is_inside_tree():
		apply_map(node)


## Instantiates a SettingsScreen control bound to this Settings node for display in the run picker.
func make_screen() -> Control:
	var s: Control = SettingsScreen.new()
	s.settings = self
	return s
