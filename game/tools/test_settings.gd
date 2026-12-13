# Headless check of the graphics settings (scripts/settings.gd, the Settings autoload) and the sun
# (scripts/sun.gd):
#   - the sun against NOAA's published day spreadsheet (its own Boulder table) and, for Seattle at the
#     game's date and hour, against that spreadsheet's equations and the US Naval Observatory;
#   - each preset applied, saved, read back from disk and applied again, then the root viewport's,
#     the environment's and the sun's values read back off Seattle's scene and a ski area's;
#   - Medium against the scene as built (the look before the settings), a missing, unreadable or
#     partly wrong file, SKIATTLE_PRESET and what a change under it saves, and the screen off the run picker;
#   - the light setting (task V6): each preset's, a file saved before there was one, an unknown one, and SKIATTLE_LIGHT,
#     alone and over a preset, with what a change under it saves. The look of each light is test_city_light.gd's.
# The files it writes are in a scratch folder (tools/scratch.gd), never the player's.
#   godot --headless --path game --script res://tools/test_settings.gd
extends SceneTree

const Sun = preload("res://scripts/sun.gd")
const SettingsScript = preload("res://scripts/settings.gd")
const Scratch = preload("res://tools/scratch.gd")

## NOAA_Solar_Calculations_day.xls (gml.noaa.gov/grad/solcalc/calcdetails.html) as published: lat 40° N,
## lon 105° W, UTC-6, 21 Jun 2010. [local hour, refraction-corrected elevation, azimuth] from its cached
## rows 40, 120, 140 and 200: before sunrise, the morning, the afternoon, and low in the evening.
const NOAA_BOULDER := [
	[4.0, -14.162842484891089, 41.610438695108826],
	[12.0, 68.93006236231442, 137.16999990870255],
	[14.0, 69.39572003656708, 220.8776070929954],
	[20.0, 4.7227734573545925, 297.0049381701285],
]
## Seattle (the Space Needle) at Sun.DATE and HOUR: the spreadsheet's equations evaluated there (a Python
## transcription of every column, which reproduces its 240 cached rows to 1e-12°), and USNO's
## celestial navigation API (aa.usno.navy.mil/api/celnav, 2027-02-20 22:00 UT): Hc, geometric, and Zn.
const NOAA_SEATTLE := {"elevation": 27.8120675194, "azimuth": 207.1098958419}
const USNO_SEATTLE := {"elevation_geometric": 27.779598, "azimuth": 207.115698}

var _ok := true
var settings: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	OS.unset_environment("SKIATTLE_LIGHT")  # the shell's own must not light what follows
	_sun_checks()
	settings = get_root().get_node_or_null("Settings")
	if not _check("Settings autoload present", settings != null):
		quit(1)
		return
	settings.path = Scratch.saves().path_join("settings.json")
	_file_checks()
	_light_checks()
	settings.values = SettingsScript.preset_values("high")
	settings.apply()

	var packed: PackedScene = load("res://seattle.tscn")
	_medium_is_as_built(packed.instantiate())
	var scene: Node3D = packed.instantiate()
	get_root().add_child(scene)
	for i in 5:
		await process_frame
	_check("Seattle loaded (%.1fs)" % ((Time.get_ticks_msec() - t0) / 1000.0), scene.get_node_or_null("Ride") != null)
	_check("the map entering the tree was lit with the settings it started with (%s)" % settings.matching_preset(settings.values),
			_matches(scene, settings.values, "seattle", false))
	for p in settings.PRESET_NAMES:
		settings.use_preset(p)
		var saved = JSON.parse_string(FileAccess.get_file_as_string(settings.path))
		settings.values = {}
		settings.load_file()
		settings.apply()
		_check("%s: saved as %s, read back (%s), applied" % [p, saved.preset if saved is Dictionary else "?", settings.load_status],
				saved is Dictionary and saved.preset == p and settings.load_status == "ok"
				and settings.matching_preset(settings.values) == p and _matches(scene, settings.PRESETS[p], "seattle", true))
	_facade_checks(scene)
	await _screen_checks(scene)
	scene.queue_free()
	await process_frame

	settings.use_preset("ultra")
	var resort: Node3D = load("res://resorts/baker/baker.tscn").instantiate()
	get_root().add_child(resort)
	for i in 3:
		await process_frame
	_check("Baker loaded and lit with Ultra, the sun at Heather Meadows (%.2f° up, from %.2f°)" % [
			settings.sun.get("elevation", NAN), settings.sun.get("azimuth", NAN)],
			settings.sun.get("map", "") == "baker" and _matches(resort, settings.PRESETS.ultra, "baker", true))
	DirAccess.remove_absolute(settings.path)
	print("settings: %s, %.1fs" % ["PASS" if _ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if _ok else 1)


func _sun_checks() -> void:
	var worst := 0.0
	for row in NOAA_BOULDER:
		var s := Sun.position(40.0, -105.0, 2010, 6, 21, row[0], -6.0)
		worst = maxf(worst, maxf(absf(s.elevation - row[1]), absf(s.azimuth - row[2])))
	_check("sun vs NOAA's published Boulder table, 4 hours: worst %s°" % String.num_scientific(worst), worst < 1e-6)
	var p: Array = Sun.PLACES.seattle
	var s := Sun.position(p[0], p[1], Sun.DATE[0], Sun.DATE[1], Sun.DATE[2], Sun.HOUR, Sun.UTC_OFFSET)
	_check("Seattle %s vs NOAA's equations: %.4f° up (%.4f), from %.4f° (%.4f)" % [Sun.LABEL, s.elevation,
			NOAA_SEATTLE.elevation, s.azimuth, NOAA_SEATTLE.azimuth],
			absf(s.elevation - NOAA_SEATTLE.elevation) < 1e-6 and absf(s.azimuth - NOAA_SEATTLE.azimuth) < 1e-6)
	_check("Seattle vs USNO: geometric %.4f° (%.4f), from %.4f° (%.4f)" % [s.elevation_geometric,
			USNO_SEATTLE.elevation_geometric, s.azimuth, USNO_SEATTLE.azimuth],
			absf(s.elevation_geometric - USNO_SEATTLE.elevation_geometric) < 0.01 and absf(s.azimuth - USNO_SEATTLE.azimuth) < 0.01)
	var m := Sun.for_map("seattle")
	_check("on the map grid: from %.3f°, %.3f° of grid convergence west of true" % [m.grid_azimuth, m.azimuth - m.grid_azimuth],
			absf(m.azimuth - m.grid_azimuth - 0.4806) < 0.001)


func _file_checks() -> void:
	DirAccess.remove_absolute(settings.path)
	settings.load_file()
	_check("no file: the %s preset (%s)" % [settings.DEFAULT_PRESET, settings.load_status],
			settings.load_status == "missing" and settings.values == SettingsScript.preset_values(settings.DEFAULT_PRESET))
	_write("{ not json")
	settings.load_file()
	_check("a file that isn't JSON: the default preset (%s)" % settings.load_status,
			settings.load_status == "unreadable" and settings.values == SettingsScript.preset_values(settings.DEFAULT_PRESET))
	_write(JSON.stringify({"version": 1, "values": {"msaa": "16x", "ao": "low", "shadow_distance": 2000, "sky": 3}}))
	settings.load_file()
	var v: Dictionary = settings.values
	_check("a partly wrong file keeps what's valid (ao low, 2 km) and defaults the rest (MSAA %s, sky %s)" % [v.msaa, v.sky],
			v.ao == "low" and is_equal_approx(v.shadow_distance, 2000.0) and v.msaa == "4x" and v.sky == "physical"
			and settings.matching_preset(v) == "custom")
	OS.set_environment("SKIATTLE_PRESET", "Medium")
	settings.load_initial()
	OS.unset_environment("SKIATTLE_PRESET")
	_check("SKIATTLE_PRESET=Medium overrides the file (%s)" % settings.load_status,
			settings.load_status == "env" and settings.matching_preset(settings.values) == "medium")
	# Under SKIATTLE_PRESET a change on the screen saves only what it changed over the file's own values (the owner's
	# call, I2): the file is the player's, and the preset only this run's.
	var own := SettingsScript.preset_values("low")
	own.merge({"resolution": "1600x900", "vsync": false, "volume_wind": 0.3, "shadow_distance": 2000.0}, true)
	_write(JSON.stringify({"version": 1, "preset": "custom", "values": own}))
	OS.set_environment("SKIATTLE_PRESET", "ultra")
	settings.load_initial()
	OS.unset_environment("SKIATTLE_PRESET")
	settings.set_value("ao", "high")
	var want := own.duplicate()
	want.ao = "high"
	var off := _differ(_saved_values(), want)
	_check("under SKIATTLE_PRESET=ultra, AO set on the screen saves AO alone over the file's own (differ: %s)" % [off],
			off.is_empty() and settings.values.taa and settings.matching_preset(settings.values) == "ultra")
	settings.use_preset("medium")
	want.merge(settings.PRESETS.medium, true)
	off = _differ(_saved_values(), want)
	_check("  and Medium picked there saves Medium's settings alone, the file's window, resolution and volumes kept (differ: %s)" % [off],
			off.is_empty())
	settings.load_file()


## The light setting (task V6): its defaults, the files saved before it, an unknown value, and SKIATTLE_LIGHT.
func _light_checks() -> void:
	var defaults: Array = settings.PRESET_NAMES.map(func(p: String) -> String: return settings.PRESETS[p].light)
	_check("the presets' lights: %s" % [defaults], defaults == ["day", "day", "dusk", "dusk"])
	# What the game wrote before V6: the preset's name beside its values, and no light among them.
	for light in [null, "noon"]:
		var got := []
		for p in settings.PRESET_NAMES:
			got.append(_read_back(SettingsScript.preset_values(p), p, light))
		var mix := SettingsScript.preset_values("high")
		mix.ao = "low"
		got.append(_read_back(mix, "custom", light))
		_check("files with %s: Low to Ultra stay themselves in their own light, a custom mix keeps the day %s" % [
				"no light" if light == null else "the light noon", got],
				got == [["low", "day"], ["medium", "day"], ["high", "dusk"], ["ultra", "dusk"], ["custom", "day"]])
	var own := SettingsScript.preset_values("high")
	own.merge({"light": "morning", "vsync": false}, true)
	_check("a saved light is read back", _read_back(own, "custom", "morning") == ["custom", "morning"])

	_write(JSON.stringify({"version": 1, "preset": "custom", "values": own}))
	var file := FileAccess.get_file_as_string(settings.path)
	var lights := []
	for row in [["", "Overcast"], ["", "noon"], ["medium", "dusk"], ["high", ""]]:
		OS.set_environment("SKIATTLE_PRESET", row[0])
		OS.set_environment("SKIATTLE_LIGHT", row[1])
		settings.load_initial()
		lights.append(settings.values.light)
	_check("SKIATTLE_LIGHT: over the file, unknown, over Medium, unset on High: %s, and the file untouched" % [lights],
			lights == ["overcast", "morning", "dusk", "dusk"] and FileAccess.get_file_as_string(settings.path) == file)
	OS.set_environment("SKIATTLE_PRESET", "")
	OS.set_environment("SKIATTLE_LIGHT", "day")
	settings.load_initial()
	OS.unset_environment("SKIATTLE_PRESET")
	OS.unset_environment("SKIATTLE_LIGHT")
	settings.set_value("ao", "high")
	var want := own.duplicate()
	want.ao = "high"
	var off := _differ(_saved_values(), want)
	_check("under SKIATTLE_LIGHT=day, AO set on the screen saves AO alone and this run stays in daylight (differ: %s)" % [off],
			off.is_empty() and settings.values.light == "day")
	settings.set_value("light", "overcast")
	want.light = "overcast"
	off = _differ(_saved_values(), want)
	_check("  and a light picked there applies and is saved (differ: %s)" % [off], off.is_empty() and settings.values.light == "overcast")
	settings.load_file()  # an ordinary run again: the rest of this test is not under SKIATTLE_LIGHT


## Saves `values` with `light` in place of theirs (null for none) as a file naming `preset`, and returns the preset and
## the light it reads back as.
func _read_back(values: Dictionary, preset: String, light: Variant) -> Array:
	var v := values.duplicate()
	v.erase("light")
	if light != null:
		v.light = light
	_write(JSON.stringify({"version": 1, "preset": preset, "values": v}))
	settings.load_file()
	return [settings.matching_preset(settings.values), settings.values.light]


## The values in the settings file, or {} if there are none.
func _saved_values() -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(settings.path))
	return d.values if d is Dictionary and d.get("values") is Dictionary else {}


## The settings two sets of values hold differently, numbers compared as the file reads them back.
func _differ(a: Dictionary, b: Dictionary) -> Array:
	var off := []
	for key in settings.OPTIONS:
		if settings.option_index(key, a.get(key)) != settings.option_index(key, b.get(key)) or settings.option_index(key, a.get(key)) < 0:
			off.append(key)
	return off


func _write(text: String) -> void:
	var f := FileAccess.open(settings.path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


## Medium reproduces the look before the settings: the project's MSAA, environment.tres untouched, and
## the Sun as tools/build_scene.gd saved it, apart from the sun's direction (sun.gd's grid azimuth).
func _medium_is_as_built(built: Node3D) -> void:
	var light: DirectionalLight3D = built.get_node("Sun")
	var env: Environment = (built.get_node("Environment") as WorldEnvironment).environment
	var m: Dictionary = settings.PRESETS.medium
	var sh: Dictionary = settings.SHADOW[m.shadows]
	var ok: bool = ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d") == settings.MSAA[m.msaa] \
			and ProjectSettings.get_setting("rendering/anti_aliasing/quality/screen_space_aa", 0) == settings.SCREEN_AA[m.screen_aa] \
			and not ProjectSettings.get_setting("rendering/anti_aliasing/quality/use_taa", false) and not m.taa \
			and ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size") == sh.atlas \
			and ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality") == sh.filter \
			and env.sky.sky_material is ProceduralSkyMaterial and m.sky == "procedural" \
			and not env.ssao_enabled and m.ao == "off" and not env.ssil_enabled and not m.ssil \
			and light.directional_shadow_mode == sh.mode and is_equal_approx(light.directional_shadow_max_distance, m.shadow_distance) \
			and is_equal_approx(light.directional_shadow_split_1, sh.splits[0]) \
			and is_equal_approx(light.directional_shadow_split_2, sh.splits[1]) \
			and is_equal_approx(light.directional_shadow_split_3, sh.splits[2]) \
			and light.directional_shadow_blend_splits == sh.blend and light.light_angular_distance == sh.angular
	var old_dir := -light.transform.basis.z  # the Sun hangs off the root, which isn't in the tree
	var new_dir := -Sun.toward(Sun.for_map("seattle"))
	_check("Medium is the scene as built; the sun turns %.2f° (grid convergence)" % rad_to_deg(old_dir.angle_to(new_dir)), ok
			and rad_to_deg(old_dir.angle_to(new_dir)) < 0.6)
	built.free()


## The viewport, environment and sun of a map match the setting values v (and the sun stands where
## sun.gd puts it for map_key). With check_globals, the shadow atlas and filter the renderer was given. The `sky`
## setting is the day's sky: at dusk Seattle has the blue hour's, and no sun. A ski area has its day in any light.
func _matches(root: Node, v: Dictionary, map_key: String, check_globals: bool) -> bool:
	var vp := get_root()
	var light: DirectionalLight3D = root.get_node("Sun")
	var env: Environment = (root.get_node("Environment") as WorldEnvironment).environment
	var sh: Dictionary = settings.SHADOW[v.shadows]
	var want_dir := -Sun.toward(Sun.for_map(map_key))
	var bad := []
	if vp.msaa_3d != settings.MSAA[v.msaa]: bad.append("msaa_3d %d" % vp.msaa_3d)
	if vp.use_taa != v.taa: bad.append("use_taa")
	if vp.screen_space_aa != settings.SCREEN_AA[v.screen_aa]: bad.append("screen_space_aa")
	if vp.scaling_3d_mode != settings.UPSCALER[v.upscaler]: bad.append("scaling_3d_mode")
	if not is_equal_approx(vp.scaling_3d_scale, v.render_scale): bad.append("scaling_3d_scale %.2f" % vp.scaling_3d_scale)
	var dusk: bool = map_key == "seattle" and v.light == "dusk"
	if light.visible == dusk: bad.append("sun visible")
	if dusk:
		if not (env.sky.sky_material is ShaderMaterial and env.sky.sky_material.shader == load("res://shaders/winter_sky.gdshader")):
			bad.append("the blue hour's sky")
	elif (env.sky.sky_material is PhysicalSkyMaterial) != (v.sky == "physical"): bad.append("sky")
	if env.sky.sky_material is PhysicalSkyMaterial and not (is_equal_approx(env.sky.sky_material.turbidity,
			settings.PHYSICAL_SKY.turbidity) and is_equal_approx(env.sky.sky_material.energy_multiplier,
			settings.PHYSICAL_SKY.energy_multiplier)): bad.append("physical sky turbidity or energy")
	if v.sky == "procedural" and env.sky != env.get_meta("procedural_sky", env.sky): bad.append("procedural sky not environment.tres's")
	if env.ssao_enabled != (v.ao != "off"): bad.append("ssao_enabled")
	if env.ssao_enabled and not is_equal_approx(env.ssao_radius, settings.AO_RADIUS_M): bad.append("ssao_radius")
	if env.ssil_enabled != v.ssil: bad.append("ssil_enabled")
	if not light.shadow_enabled or light.directional_shadow_mode != sh.mode: bad.append("shadow mode")
	if not is_equal_approx(light.directional_shadow_max_distance, v.shadow_distance): bad.append("shadow distance")
	if not (is_equal_approx(light.directional_shadow_split_1, sh.splits[0]) and is_equal_approx(light.directional_shadow_split_2, sh.splits[1])
			and is_equal_approx(light.directional_shadow_split_3, sh.splits[2])): bad.append("splits")
	if light.directional_shadow_blend_splits != sh.blend: bad.append("blend splits")
	if not is_equal_approx(light.light_angular_distance, sh.angular): bad.append("angular distance")
	if rad_to_deg((-light.global_basis.z).angle_to(want_dir)) > 0.01: bad.append("sun direction")
	if check_globals and settings.SHADOW[settings.values.shadows] != sh: bad.append("global shadow settings")
	if not bad.is_empty():
		print("    mismatched: %s" % ", ".join(bad))
	return bad.is_empty()


## The city's building shader (task V5): Low and Medium keep the built scenes' flat windows (no rooms behind the panes, no
## pane tilt) and High and Ultra turn both on, on the ordinary and the landmark material alike, each time a preset is
## applied. The materials are the scene's own, and set_facade_light() (V6's hook) reaches both without walking a mesh.
func _facade_checks(scene: Node3D) -> void:
	var mats: Array = scene.building_materials()
	_check("the city has an ordinary and a landmark building material", mats.size() == 2 and mats[0] != mats[1]
			and mats[0].get_shader_parameter("landmark") != true and mats[1].get_shader_parameter("landmark") == true)
	for p in settings.PRESET_NAMES:
		settings.use_preset(p)
		var want := 1.0 if p in ["high", "ultra"] else 0.0
		var bad := mats.filter(func(m: ShaderMaterial) -> bool:
			return m.get_shader_parameter("interiors") != want or m.get_shader_parameter("pane_wobble") != want)
		_check("%s: interiors and pane_wobble %d on both building materials (%d differ)" % [p, int(want), bad.size()], bad.is_empty())
	# What _ready() runs, so that a city entering the tree under Low draws no room before Settings applies anything to it.
	for m: ShaderMaterial in mats:
		m.set_shader_parameter("interiors", 1.0)
		m.set_shader_parameter("pane_wobble", 1.0)
	settings.values = SettingsScript.preset_values("low")
	scene.use_settings_facade_detail()
	_check("a city starting under Low has interiors %s and pane_wobble %s" % [mats[0].get_shader_parameter("interiors"),
			mats[0].get_shader_parameter("pane_wobble")], mats.all(func(x: ShaderMaterial) -> bool:
				return x.get_shader_parameter("interiors") == 0.0 and x.get_shader_parameter("pane_wobble") == 0.0))
	settings.use_preset("medium")
	settings.set_value("light", "dusk")
	var lit: Array = mats.map(func(x: ShaderMaterial) -> Array:
		return ["lit_fraction", "lit_energy", "interiors"].map(func(u: String) -> float: return x.get_shader_parameter(u)))
	_check("Medium at the blue hour: windows lit on both materials, and no room drawn behind them %s" % [lit], lit == [[0.3, 1.5, 0.0], [0.3, 1.5, 0.0]])
	scene.set_facade_light(0.3, 2.0)
	_check("set_facade_light() sets lit_fraction and lit_energy on both materials", mats.all(func(x: ShaderMaterial) -> bool:
		return is_equal_approx(x.get_shader_parameter("lit_fraction"), 0.3) and is_equal_approx(x.get_shader_parameter("lit_energy"), 2.0)))
	scene.set_facade_light(0.05, 0.0)
	settings.use_preset("high")


## The Settings button under the runs opens the screen in the picker's place; number keys don't start
## a run behind it; a pick on the screen applies and saves; Esc goes back.
func _screen_checks(scene: Node3D) -> void:
	var ride: Node = scene.get_node("Ride")
	var button: Button = ride.hud.find_child("SettingsButton", true, false)
	var screen: Control = ride.hud.find_child("SettingsScreen", true, false)
	if not _check("run picker has a Settings button and its screen", button != null and screen != null):
		return
	settings.use_preset("high")
	button.pressed.emit()
	await process_frame
	_check("Settings: screen up, run picker hidden", screen.visible and not ride.picker.visible)
	_key(KEY_1)
	for i in 3:
		await process_frame
	_check("1 on the screen doesn't start a run (%s)" % ride.State.keys()[ride.state], ride.state == ride.State.MENU)
	var pick: OptionButton = screen.find_child("Pick_ao", true, false)
	pick.select(3)
	pick.item_selected.emit(3)
	var saved = JSON.parse_string(FileAccess.get_file_as_string(settings.path))
	_check("picking High AO on the screen applies and saves it as a custom preset", settings.values.ao == "high"
			and saved is Dictionary and saved.values.ao == "high" and saved.preset == "custom"
			and (scene.get_node("Environment") as WorldEnvironment).environment.ssao_enabled)
	pick = screen.find_child("Pick_light", true, false)
	_check("the light's picker shows the blue hour", pick.text == "Blue hour")
	pick.select(2)
	pick.item_selected.emit(2)
	_check("picking Morning on the screen lights Seattle and saves it", settings.values.light == "morning"
			and scene.get_node("CityLight").light == "morning" and _saved_values().light == "morning")
	_key(KEY_ESCAPE)
	await process_frame
	_check("Esc: back to the run picker", not screen.visible and ride.picker.visible and ride.state == ride.State.MENU)
	_key(KEY_1)
	for i in 3:
		await process_frame
	_check("and there 1 starts the first run (%s)" % ride.State.keys()[ride.state], ride.state == ride.State.COUNT)
	ride.show_menu()


func _key(k: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = true
	Input.parse_input_event(e)
	var up := e.duplicate()
	up.pressed = false
	Input.parse_input_event(up)


func _check(what: String, cond: bool) -> bool:
	print("  %s: %s" % [what, "ok" if cond else "FAIL"])
	_ok = _ok and cond
	return cond
