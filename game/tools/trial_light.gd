# Switches one lighting effect the game doesn't have on and off over the same picture and the same ride, and says what it
# changes and costs (task V15). Nothing in the game loads this. The README, "Optional lighting, measured (V15)", has the results.
# Needs a real display and nothing else on the GPU:
#   godot --path game --script res://tools/trial_light.gd -- --effects glow
# At each view of capture_look.gd: the ride stops once, then each effect goes on and off again over that one frame. Writes
# <view>_<light>_off.png and _<effect>.png to captures/trial, and prints the median and p95 frame, the video memory over the
# picture just before (Godot keeps some after an effect goes off, so a later effect that shares it reads less: try one at a
# time for its memory), and how far the picture moved (RMSE of 255 levels) beside how far two pictures without the effect are apart.
# Anything it can't do, from a wrong argument to a picture that won't save, ends the run there with an error and exit code 1.
#   -- --effects glow,fog            only these of EFFECTS (default: all but voxelgi, which bakes one box round the camera first
#                                    and so is for stills only)
#   -- --views james_525,ravine_300  only these of capture_look.gd's VIEWS
#   -- --lights dusk,day             only these lights (default: dusk)
#   -- --preset high                 another preset (default: ultra)
#   -- --out <dir>                   another folder
#   -- --ride james|ravine           instead: the V3 minute on that run in real time, off, on, on and off again. Prints the median,
#                                    p95 and worst ten seconds' p95 of each, the long frames and the memory. --passes 2 does it twice
#   -- --film james|ravine           instead: saves every second physics tick of ten seconds of that ride, off and then on, as
#                                    JPEGs. Run it with --fixed-fps 60, so the two rides match; it prints how far they parted
extends "res://tools/capture_look.gd"

const Kits = preload("res://scripts/street_kits.gd")
const Descent = preload("res://v3/descent.gd")

## What each effect sets on the map's own environment. `area` and `voxelgi` are nodes instead (`_put()`).
const EFFECTS := {
	# Halos round what is brighter than white after exposure: lamps, shop windows, the brightest rooms.
	"glow": {"glow_enabled": true, "glow_blend_mode": Environment.GLOW_BLEND_MODE_SCREEN, "glow_normalized": false,
			"glow_levels/1": 0.0, "glow_levels/2": 0.6, "glow_levels/3": 0.6, "glow_levels/4": 0.4, "glow_levels/5": 0.2,
			"glow_levels/6": 0.0, "glow_levels/7": 0.0, "glow_intensity": 0.5, "glow_strength": 1.0, "glow_bloom": 0.0,
			"glow_hdr_threshold": 0.9, "glow_hdr_scale": 1.0, "glow_hdr_luminance_cap": 4.0},
	# The same look for less: two levels where `glow` has four, each read once a pixel and not four times (`_put()`).
	"glow_lite": {"glow_enabled": true, "glow_blend_mode": Environment.GLOW_BLEND_MODE_SCREEN, "glow_normalized": false,
			"glow_levels/1": 0.0, "glow_levels/2": 0.0, "glow_levels/3": 1.0, "glow_levels/4": 0.6, "glow_levels/5": 0.0,
			"glow_levels/6": 0.0, "glow_levels/7": 0.0, "glow_intensity": 0.5, "glow_strength": 1.0, "glow_bloom": 0.0,
			"glow_hdr_threshold": 0.9, "glow_hdr_scale": 1.0, "glow_hdr_luminance_cap": 4.0},
	# Thin haze that the lamps light, over the first 128 m.
	"fog": {"volumetric_fog_enabled": true, "volumetric_fog_density": 0.006, "volumetric_fog_albedo": Color(0.8, 0.85, 1.0),
			"volumetric_fog_length": 128.0, "volumetric_fog_ambient_inject": 0.5, "volumetric_fog_sky_affect": 0.0},
	"ssr": {"ssr_enabled": true, "ssr_max_steps": 64},
	# Godot's defaults: four cascades from 0.2 m cells, 205 m deep.
	"sdfgi": {"sdfgi_enabled": true},
	"area": {},
	"voxelgi": {},
}
## The most shop windows that light the snow at once, how far from the camera they are looked for (m), and each one's energy.
const SHOP_CAP := 8
const SHOP_REACH_M := 70.0
const SHOP_ENERGY := 6.0
## A VoxelGI's box (m) round the camera.
const VOXEL_BOX := Vector3(200.0, 100.0, 200.0)
## V3's minute (v3/descent.gd), in physics ticks, and the three seconds at its start that aren't timed.
const RIDE_TICKS := 3600
const SKIP_TICKS := 180
## The ticks of a film: frames 270 to 570 of V3's.
const FILM_TICKS := Vector2i(540, 1140)

var _plain := {}                       # property -> the value without any effect
var _shops: Array[AreaLight3D] = []
var _fronts := {}                      # tile -> [[middle, way out, width], ...] of its shop windows
var _voxels: VoxelGI


func _run() -> void:
	quit(0 if await _trial() else 1)


# The whole run. False, with an error printed, as soon as any part of it fails; _run() alone quits.
func _trial() -> bool:
	var args := OS.get_cmdline_user_args()
	var effects := _arg("--effects", "glow,glow_lite,fog,ssr,sdfgi,area").split(",")
	var views := _arg("--views", ",".join(VIEWS.keys())).split(",")
	var lights := _arg("--lights", "dusk").split(",")
	var preset := _arg("--preset", "ultra")
	var out := _arg("--out", "res://captures/trial")
	var ride := _arg("--ride", _arg("--film", ""))
	var rides := "--ride" in args or "--film" in args
	for row in [[effects, EFFECTS.keys(), "effect"], [views, VIEWS.keys(), "view"], [lights, CityLight.LIGHTS.keys(), "light"],
			[[preset], SettingsScript.PRESET_NAMES, "preset"], [[ride] if rides else [], ["james", "ravine"], "ride"]]:
		for name in row[0]:
			if not name in row[1]:
				push_error("trial_light: no %s '%s' (%s)" % [row[2], name, ", ".join(row[1])])
				return false
	if rides and "voxelgi" in effects:
		push_error("trial_light: voxelgi bakes one box where the camera stands, so it can't go with --ride or --film")
		return false
	if DisplayServer.get_name() == "headless":
		push_error("trial_light: needs a display")
		return false
	if not _folder(out):
		return false
	await _open(preset, lights[0])
	var env := _env()
	if env == null:
		return false
	for effect in EFFECTS:
		for key in EFFECTS[effect]:
			_plain[key] = env.get(key)
	process_frame.connect(_light_shops)
	print("trial_light: %s, %s, %s preset, %s" % [RenderingServer.get_video_adapter_name(),
			RenderingServer.get_current_rendering_method(), preset, root.size])
	for light in lights:
		_use(preset, light)
		if not rides:
			for view in views:
				if not await _stills(effects, light, view, out):
					return false
			continue
		for effect in effects:
			if "--film" in args:
				if not await _film(effect, light, ride, out):
					return false
				continue
			for i in int(_arg("--passes", "1")):
				for on in [false, true, true, false]:
					if not await _ride_pass(effect, light, ride, on):
						return false
	print("trial_light: done")
	return true


# The map's own environment, or null with an error when it has none.
func _env() -> Environment:
	var found := _city.get_children().filter(func(n: Node) -> bool: return n is WorldEnvironment and n.environment != null)
	if found.is_empty():
		push_error("trial_light: the city has no WorldEnvironment with an environment")
		return null
	return found[0].environment


# Turns an effect on or off. Off puts back what was there. False when the map has no environment to put it on.
func _put(effect: String, on: bool) -> bool:
	var env := _env()
	if env == null:
		return false
	for key in EFFECTS[effect]:
		env.set(key, EFFECTS[effect][key] if on else _plain[key])
	if effect == "glow_lite":
		RenderingServer.environment_glow_set_use_bicubic_upscale(not on)
	if effect == "area":
		for i in SHOP_CAP if on else 0:
			var l := AreaLight3D.new()
			l.light_color = Kits.GOLD
			l.area_range = 12.0
			l.area_attenuation = 1.5
			l.shadow_enabled = false
			_city.add_child(l)
			_shops.append(l)
		if not on:
			for l in _shops:
				l.free()
			_shops.clear()
	if effect == "voxelgi":
		if on:
			_voxels = VoxelGI.new()
			_voxels.size = VOXEL_BOX
			_voxels.subdiv = VoxelGI.SUBDIV_256
			_city.add_child(_voxels)
			_voxels.global_position = root.get_camera_3d().global_position
			var t0 := Time.get_ticks_msec()
			_voxels.bake(_city)
			print("    voxelgi baked in %.1f s, %.2f m cells" % [(Time.get_ticks_msec() - t0) / 1000.0, VOXEL_BOX.x / 256.0])
		elif is_instance_valid(_voxels):
			_voxels.free()
	return true


# ---- stills

func _stills(effects: PackedStringArray, light: String, view: String, out: String) -> bool:
	_freeze(false)
	if not await _stand(VIEWS[view]):
		return false
	var off := await _shot("%s_%s_off" % [view, light], out)
	if off.is_empty():
		return false
	for effect in effects:
		if not _put(effect, true):
			return false
		var on := await _shot("%s_%s_%s" % [view, light, effect], out)
		if on.is_empty():
			return false
		var lit := _shops.filter(func(l: AreaLight3D) -> bool: return l.visible).size()
		if not _put(effect, false):
			return false
		var again := await _shot("", out)
		if again.is_empty():
			return false
		var moved: Dictionary = off.image.compute_image_metrics(on.image, false)
		var noise: Dictionary = off.image.compute_image_metrics(again.image, false)
		print("  %-11s %-8s %-7s frame off %6.2f  on %6.2f  off %6.2f  (%+5.2f ms)  p95 %6.2f  %6.2f  %6.2f  video %+5.0f MB  static %+5.1f MB  moved %5.2f  noise %5.2f%s" % [
				view, light, effect, off.frame, on.frame, again.frame, on.frame - (off.frame + again.frame) / 2.0, off.p95, on.p95, again.p95,
				on.video - off.video, on.static - again.static, moved.root_mean_squared, noise.root_mean_squared,
				"  %d shop lights" % lit if lit > 0 else ""])
		off = again
	return true


# A picture once everything has settled, saved as `file` if it has a name, then the frame times and the memory. Empty, with
# an error, when the window gives no picture or it can't be saved.
func _shot(file: String, out: String) -> Dictionary:
	await _settle()
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null:
		push_error("trial_light: the window gave no image for %s" % (file if file != "" else "the picture after an effect"))
		return {}
	if file != "":
		var error := image.save_png(out.path_join(file + ".png"))
		if error != OK:
			push_error("trial_light: can't save %s.png in %s (%s)" % [file, out, error_string(error)])
			return {}
	var shot := await _time()
	shot["image"] = image
	shot["video"] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0
	shot["static"] = OS.get_static_memory_usage() / 1048576.0
	return shot


# ---- rides

# Starts the ride on `route` under the autopilot. False when the city doesn't have the run.
func _set_off(route: String) -> bool:
	var name := JAMES if route == "james" else RAVINE
	var found: Array = _ride.courses.filter(func(c) -> bool: return c.name == name)
	if found.is_empty():
		push_error("trial_light: the city has no run %s" % name)
		return false
	_freeze(false)
	_ride.hud.visible = true
	_ride.rider.visible = true
	_ride.pick_rider("ski")
	_ride.start_run(found[0])
	_ride.autopilot_on = true
	return true


# V3's turns on the ravine, as v3/descent.gd rides it.
func _carve() -> void:
	if _ride.autopilot and _ride.rider.driver == _ride.autopilot:
		_ride.rider.driver = Descent.Carver.new(_ride.autopilot)


func _ride_pass(effect: String, light: String, route: String, on: bool) -> bool:
	if not _put(effect, on) or not _set_off(route):
		return false
	var start := Engine.get_physics_frames()
	if route == "ravine":
		physics_frame.connect(_carve)
	var all: Array[float] = []
	var tens: Array[Array] = []
	var last := Time.get_ticks_usec()
	var tick := 0
	while tick < RIDE_TICKS:
		await process_frame
		tick = Engine.get_physics_frames() - start
		var now := Time.get_ticks_usec()
		if tick > SKIP_TICKS:
			var ms := (now - last) / 1000.0
			all.append(ms)
			while tens.size() <= mini(tick, RIDE_TICKS - 1) / 600:
				tens.append([])
			tens.back().append(ms)
		last = now
	if route == "ravine":
		physics_frame.disconnect(_carve)
	var worst := 0.0
	for ten in tens:
		worst = maxf(worst, _at(ten, 0.95))
	print("  %s %-7s %-8s %-6s %-3s median %6.2f  p95 %6.2f  worst ten s %6.2f  mean %6.2f ms  over 16.7: %d  over 33.3: %d of %d  static %5.0f  video %5.0f MB  at %s" % [
			Time.get_time_string_from_system(), effect, light, route, "on" if on else "off", _at(all, 0.5), _at(all, 0.95), worst, all.reduce(func(a, b): return a + b) / all.size(),
			all.filter(func(ms: float) -> bool: return ms > 1000.0 / 60.0).size(), all.filter(func(ms: float) -> bool: return ms > 1000.0 / 30.0).size(),
			all.size(), OS.get_static_memory_usage() / 1048576.0,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0, _ride.rider.global_position])
	return _put(effect, false)


func _film(effect: String, light: String, route: String, out: String) -> bool:
	var eyes := [[], []]
	for on in [false, true]:
		if not _put(effect, on) or not _set_off(route):
			return false
		var dir := out.path_join("film_%s_%s_%s" % [route, light, effect if on else "off"])
		var made := DirAccess.make_dir_recursive_absolute(dir)
		if made != OK:
			push_error("trial_light: can't make the folder %s (%s)" % [dir, error_string(made)])
			return false
		var start := Engine.get_physics_frames()
		var tick := 0
		while tick < FILM_TICKS.y:
			await process_frame
			tick = Engine.get_physics_frames() - start
			if tick >= FILM_TICKS.x and tick % 2 == 0:
				await RenderingServer.frame_post_draw
				var file := dir.path_join("%04d.jpg" % ((tick - FILM_TICKS.x) / 2))
				var image := root.get_texture().get_image()
				if image == null:
					push_error("trial_light: the window gave no image for %s" % file)
					return false
				var error := image.save_jpg(file, 0.92)
				if error != OK:
					push_error("trial_light: can't save %s (%s)" % [file, error_string(error)])
					return false
				eyes[int(on)].append(root.get_camera_3d().global_position)
		if not _put(effect, false):
			return false
	var parted := 0.0
	for i in mini(eyes[0].size(), eyes[1].size()):
		parted = maxf(parted, eyes[0][i].distance_to(eyes[1][i]))
	print("  film %s %s %s: %d and %d frames, the cameras %.3f m apart at most" % [effect, light, route, eyes[0].size(), eyes[1].size(), parted])
	return true


func _time() -> Dictionary:
	await _settle()
	var frame := []
	var last := Time.get_ticks_usec()
	for i in TIMED_FRAMES:
		await process_frame
		var now := Time.get_ticks_usec()
		frame.append((now - last) / 1000.0)
		last = now
	return {"frame": _at(frame, 0.5), "p95": _at(frame, 0.95)}


func _at(of: Array, share: float) -> float:
	var sorted := of.duplicate()
	sorted.sort()
	return sorted[int(sorted.size() * share)] if not sorted.is_empty() else 0.0


# ---- shop windows as area lights

# Puts the lights of the trial in the shop windows nearest the camera, as street_detail.gd does its lamps.
func _light_shops() -> void:
	var cam := root.get_camera_3d()
	if _shops.is_empty() or cam == null:
		return
	var at := cam.global_position
	var near := []
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			for front: Array in _fronts_of(Vector2i(floori(at.x / VisualCells.TILE_M) + dx, floori(at.z / VisualCells.TILE_M) + dz)):
				var d := at.distance_to(front[0])
				if d < SHOP_REACH_M:
					near.append([d, front])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var edge: float = near[SHOP_CAP][0] if near.size() > SHOP_CAP else SHOP_REACH_M
	for i in _shops.size():
		_shops[i].visible = i < near.size()
		if i < near.size():
			var front: Array = near[i][1]
			_shops[i].look_at_from_position(front[0], front[0] + front[1])
			_shops[i].area_size = Vector2(front[2], 1.8)
			_shops[i].light_energy = SHOP_ENERGY * (1.0 - smoothstep(edge - 14.0, edge, near[i][0]))


func _fronts_of(tile: Vector2i) -> Array:
	if not _fronts.has(tile):
		var found := []
		var path := "%s/tile_%d_%d.json" % [StreetDetail.SITES, tile.x, tile.y]
		if FileAccess.file_exists(path):
			var cells: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path)).cells
			Kits.deal(cells)
			for key: String in cells:
				for site: Dictionary in cells[key].sites:
					if site.kit == Kits.Kit.SHOP:
						var out := Vector3(site.normal[0], 0.0, site.normal[1])
						found.append([Vector3(site.at[0], site.at[1] + 1.5, site.at[2]) + out * 0.65, out, clampf(site.width_m - 1.5, 1.0, 6.5)])
		_fronts[tile] = found
	return _fronts[tile]
