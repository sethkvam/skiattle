# Stills of Seattle with every production layer on, the same frame in each light, and what each layer costs there (task V8).
# Needs a real display:
#   godot --fixed-fps 60 --path game --script res://tools/capture_look.gd
# Writes captures/look/<view>_<light>.png and prints each still's draw calls, primitives and video memory.
#   -- --views james_525,block      only these of VIEWS (default: all)
#   -- --lights dusk,day            only these lights (default: all four)
#   -- --preset ultra               another graphics preset (default: high)
#   -- --out <dir>                  another folder
#   -- --layers                     also time each view with one layer at a time turned off by its own control, in the first
#                                   light: the median frame, vsync off (and the GPU's, where the driver says; Metal
#                                   doesn't), and what came off the draw calls. Run it without --fixed-fps and with
#                                   nothing else on the machine
#
# The ride views are the autopilot's on skis, stopped at a physics tick: rider, camera, HUD and the powder in the air hold
# still while the light changes round them. Frames 270 and 525 are the V3 study's film (v3/descent.gd, 30 frames a second),
# so two ticks each. Saves and settings go to a scratch folder.
extends SceneTree

const Scratch = preload("res://tools/scratch.gd")
const SettingsScript = preload("res://scripts/settings.gd")
const CityLight = preload("res://scripts/city_light.gd")
const SnowSurface = preload("res://scripts/snow_surface.gd")
const SnowContact = preload("res://scripts/snow_contact.gd")
const VisualCells = preload("res://scripts/visual_cells.gd")
const StreetDetail = preload("res://scripts/street_detail.gd")
const WinterTrees = preload("res://scripts/winter_trees.gd")

const JAMES := "First Hill to Smith Tower"
const RAVINE := "Interlaken ravine"
## A ride and the tick it stops at, or a camera: where it stands (m; `up` is over the ground there), what it looks at and
## its width of view (degrees). The block is East Olive Way's, 660 m from the nearest run; the roof is 45 m over James Street.
const VIEWS := {
	"james_270": {"run": JAMES, "tick": 540},
	"james_525": {"run": JAMES, "tick": 1050},
	"ravine_300": {"run": RAVINE, "tick": 600},
	"roof": {"at": Vector2(470.0, -1035.0), "up": 45.0, "to": Vector3(-7.5, 150.0, -665.0), "hfov": 70.0},
	"block": {"at": Vector2(667.3, -2897.9), "up": 1.7, "to": Vector3(767.3, 284.5, -2896.4), "hfov": 75.0},
	"kerry_park": {"shot": "kerry_park.png"},
}
const SETTLE_FRAMES := 60
const TIMED_FRAMES := 240

var _settings: Node
var _city: Node3D
var _ride: Node
var _cam: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	if DisplayServer.get_name() == "headless":
		print("capture_look: needs a display")
		quit(1)
		return
	var views := _arg("--views", ",".join(VIEWS.keys())).split(",")
	var lights := _arg("--lights", ",".join(CityLight.LIGHTS.keys())).split(",")
	var preset := _arg("--preset", "high")
	var out := _arg("--out", "res://captures/look")
	for row in [[views, VIEWS.keys(), "view"], [lights, CityLight.LIGHTS.keys(), "light"], [[preset], SettingsScript.PRESET_NAMES, "preset"]]:
		for name in row[0]:
			if not name in row[1]:
				push_error("capture_look: no %s %s (%s)" % [row[2], name, ", ".join(row[1])])
				quit(1)
				return
	if not _folder(out):
		quit(1)
		return
	await _open(preset, lights[0])
	print("capture_look: %s, %s preset, %s, loaded in %.1fs" % [RenderingServer.get_video_adapter_name(), preset, root.size, (Time.get_ticks_msec() - t0) / 1000.0])
	for view in views:
		_use(preset, lights[0])
		_freeze(false)
		if not await _stand(VIEWS[view]):
			quit(1)
			return
		for light in lights:
			_use(preset, light)
			await _settle()
			await RenderingServer.frame_post_draw
			var file := out.path_join("%s_%s.png" % [view, light])
			var image := root.get_texture().get_image()
			if image == null:
				push_error("capture_look: the window gave no image for " + file)
				quit(1)
				return
			if image.save_png(file) != OK:
				push_error("capture_look: can't save " + file)
				quit(1)
				return
			print("  %-11s %-9s %s" % [view, light, _counts()])
		if "--layers" in OS.get_cmdline_user_args():
			_use(preset, lights[0])
			await _layers()
	print("capture_look: done in %.1fs, %s" % [(Time.get_ticks_msec() - t0) / 1000.0, out])
	quit()


# Makes the folder `out`. One under captures/ is kept from Godot's importer.
func _folder(out: String) -> bool:
	var made := DirAccess.make_dir_recursive_absolute(out)
	if made != OK:
		push_error("capture_look: can't make the folder %s (%s)" % [out, error_string(made)])
		return false
	if out.begins_with("res://"):
		var ignore := FileAccess.open("res://captures/.gdignore", FileAccess.WRITE)
		if ignore == null:
			push_error("capture_look: can't write res://captures/.gdignore (%s)" % error_string(FileAccess.get_open_error()))
			return false
		ignore.close()
	return true


# Loads Seattle with a camera of the tool's own, with saves and settings in a scratch folder.
func _open(preset: String, light: String) -> void:
	_settings = root.get_node("Settings")
	_settings.path = Scratch.saves().path_join("settings.json")
	_use(preset, light)
	_city = load("res://seattle.tscn").instantiate()
	root.add_child(_city)
	for i in 10:
		await physics_frame
	_ride = _city.get_node("Ride")
	_cam = Camera3D.new()
	_cam.far = 300000.0
	_cam.keep_aspect = Camera3D.KEEP_WIDTH
	_city.add_child(_cam)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)


func _arg(flag: String, fallback: String) -> String:
	var args := OS.get_cmdline_user_args()
	var i := args.find(flag)
	return args[i + 1] if i >= 0 and i + 1 < args.size() else fallback


func _use(preset: String, light: String) -> void:
	var v: Dictionary = SettingsScript.preset_values(preset)
	v.light = light
	v.window_mode = "windowed"
	v.resolution = "1920x1080"
	v.vsync = false
	_settings.values = v
	_settings.apply()


# Puts the camera on a view of VIEWS: rides there and stops, or stands there with the rider and the HUD out of it.
func _stand(view: Dictionary) -> bool:
	var rides := view.has("run")
	_ride.hud.visible = rides
	_ride.rider.visible = rides
	if rides:
		var found: Array = _ride.courses.filter(func(c) -> bool: return c.name == view.run)
		if found.is_empty():
			push_error("capture_look: the city has no run %s" % view.run)
			return false
		_ride.pick_rider("ski")
		_ride.start_run(found[0])
		_ride.autopilot_on = true
		var start := Engine.get_physics_frames()
		while Engine.get_physics_frames() - start < int(view.tick):
			await physics_frame
		_freeze(true)
		return true
	var terrain: Terrain3D = _city.get_node("Terrain3D")
	var eye := Vector3.ZERO
	var to := Vector3.ZERO
	if view.has("shot"):
		var listed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://captures.json"))
		if not listed is Array:
			push_error("capture_look: res://captures.json is missing or isn't a list of shots")
			return false
		var shots: Array = listed.filter(func(s) -> bool: return s is Dictionary and s.get("file") == view.shot)
		if shots.is_empty():
			push_error("capture_look: captures.json has no %s" % view.shot)
			return false
		eye = Vector3(shots[0].eye[0], shots[0].eye[1], shots[0].eye[2])
		to = Vector3(shots[0].target[0], shots[0].target[1], shots[0].target[2])
		_cam.fov = shots[0].hfov
	else:
		eye = Vector3(view.at.x, 0.0, view.at.y)
		eye.y = terrain.data.get_height(eye) + float(view.up)
		to = view.to
		_cam.fov = view.hfov
	_freeze(true)
	_cam.look_at_from_position(eye, to)
	_cam.make_current()
	terrain.set_camera(_cam)
	return true


# Stops the ride, the rider and the chase camera where they are, with the powder in the air, or lets them go on.
func _freeze(on: bool) -> void:
	for node: Node in [_ride, _ride.rider, _ride.chase]:
		node.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT


# Waits for the near cells, then for the sky's light, the shadows and Terrain3D's levels.
func _settle() -> void:
	var cells: Node = _city.get_node(VisualCells.NODE)
	for i in 600:
		await process_frame
		if cells.is_settled():
			break
	for i in SETTLE_FRAMES:
		await process_frame


func _counts() -> String:
	return "%5d draws  %6.2f M primitives  %5.0f MB video" % [
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1e6,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0]


# ---- what each layer costs

# Each layer off by its own control, with everything else on, against everything on before and after it.
func _layers() -> void:
	var cells: Node = _city.get_node(VisualCells.NODE)
	var streets: Node = cells.get_node(StreetDetail.NODE)
	var contact: Node = _ride.get_node(SnowContact.NODE)
	var rows := [
		["street kits", func(off: bool) -> void: streets.stood_down = off],
		["winter trees", func(off: bool) -> void:
			if off:
				WinterTrees.detach(cells)
			else:
				WinterTrees.attach(cells, _city.get_node("Trees"), _city.get_node("TreeCollision").origin_xz)],
		["both, the cells", func(off: bool) -> void: cells.set_mode(VisualCells.Mode.OFF if off else VisualCells.Mode.AUTO)],
		["tracks and powder", func(off: bool) -> void: contact.stood_down = off],
		["snow surface", func(off: bool) -> void:
			if off:
				SnowSurface.detach(_city)
			else:
				_settings.apply()],  # which puts it back in the light that is on
		["rooms", func(off: bool) -> void:
			_city.set_facade_detail(SettingsScript.FACADE_DETAIL.low if off else _settings.facade_detail())],
	]
	var all := await _time()
	print("    %-18s frame %6.2f ms%s  %5d draws" % ["everything on", all.frame, "  gpu %6.2f ms" % all.gpu if all.gpu > 0.0 else "", all.draws])
	for row in rows:
		row[1].call(true)
		var without := await _time()
		row[1].call(false)
		var again := await _time()
		print("    %-18s frame %+6.2f ms%s  %+5d draws" % [row[0], (all.frame + again.frame) / 2.0 - without.frame,
				"  gpu %+6.2f ms" % ((all.gpu + again.gpu) / 2.0 - without.gpu) if all.gpu > 0.0 else "",
				(all.draws + again.draws) / 2 - without.draws])
		all = again


func _time() -> Dictionary:
	await _settle()
	var frame: Array[float] = []
	var gpu: Array[float] = []
	var last := Time.get_ticks_usec()
	for i in TIMED_FRAMES:
		await process_frame
		var now := Time.get_ticks_usec()
		frame.append((now - last) / 1000.0)
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		last = now
	frame.sort()
	gpu.sort()
	return {"frame": frame[frame.size() / 2], "gpu": gpu[gpu.size() / 2],
			"draws": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)}
