# Renders the ski areas on a real display (it cannot run headless), as tools/capture.gd:
#   /Applications/Godot_mono.app/Contents/MacOS/Godot --path game --script res://tools/capture_resorts.gd [-- baker ...]
# With no option it renders each area's capture views (manifest "views", pipeline/r50_export.py) to
# res://resorts/<key>/captures/*.png, on the preset the settings or SKIATTLE_PRESET choose: the trail map's painted view and
# the view from the top lift toward the peak the resort is known for, to set beside the trail map and photographs.
#
# Two more modes show the winter pass (task V16) against the map as built. Saves and settings go to a scratch folder:
#   -- --winter [baker ...]   the same frames on High and then on Medium, which has none of the pass, in
#                             res://captures/resort_winter/<key>_<view>_<preset>.png: the autopilot's chase view down a run
#                             through the trees and one over open snow (RUNS), on skis and on the board, at each of TICKS,
#                             and the walk up to a lift. Run it with --fixed-fps 60
#   -- --time [baker ...]     the same two runs and the area's densest ridden in real time on Medium and on High, TIME_S
#                             each, on skis: the load, the frame times with vsync off, the memory, and the crowns that
#                             were up. Run it without --fixed-fps and with nothing else on the machine
#   -- --presets high,medium  other presets for either mode
#   -- --runs trees,dense     only these of RUNS, for either mode
#   -- --out <dir>            another folder for --winter
extends SceneTree

const Scratch = preload("res://tools/scratch.gd")
const SettingsScript = preload("res://scripts/settings.gd")
const VisualCells = preload("res://scripts/visual_cells.gd")
const WinterTrees = preload("res://scripts/winter_trees.gd")

const KEYS := ["baker", "stevens", "crystal"]
const SETTLE_FRAMES := 90  # Terrain3D LODs, shadows, visibility ranges and the backdrop settle
## Each area's run through the trees, its run over open snow, the run with the most trees round it of those over 800 m, and a
## lift.
const RUNS := {
	"baker": {"trees": "Nosedive", "open": "White Salmon", "dense": "Cat Track", "lift": "Chair 8"},
	"stevens": {"trees": "Outerlimits", "open": "Skyline", "dense": "Out of Bounds Woods", "lift": "Hogsback Express"},
	"crystal": {"trees": "I-5", "open": "Green Valley", "dense": "13-F", "lift": "Forest Queen Express"},
}
const RIDE_KINDS := ["ski", "snowboard"]
const TICKS := [420, 840, 1260]  # physics ticks after the start, at 60 a second
const TIME_S := 45.0
const WARMUP_FRAMES := 120       # pipelines compile, as in bench.gd
const WINDOW_S := 10.0

var _settings: Node
var _out := "res://captures/resort_winter"
var _which: PackedStringArray


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := Array(OS.get_cmdline_user_args())
	var presets := _take(args, "--presets", "")
	_out = _take(args, "--out", _out)
	var winter := args.has("--winter")
	var time := args.has("--time")
	_which = _take(args, "--runs", "trees,open" if winter else "trees,open,dense").split(",")
	var keys: Array = args.filter(func(a: String) -> bool: return not a.begins_with("--"))
	if keys.is_empty():
		keys = KEYS
	for key in keys:  # game/resorts/ is generated, so a fresh checkout has none
		if not FileAccess.file_exists("res://resorts/%s/manifest.json" % key):
			push_error("res://resorts/%s/manifest.json is missing: build the ski areas first (README, Running the ski areas)" % key)
			quit(1)
			return
	if not winter and not time:
		for key in keys:
			await _manifest_views(key)
		quit()
		return
	if DisplayServer.get_name() == "headless":
		print("capture_resorts: needs a display")
		quit(1)
		return
	_settings = root.get_node("Settings")
	_settings.path = Scratch.saves().path_join("settings.json")
	var wanted := presets.split(",") if presets != "" else PackedStringArray(["high", "medium"] if winter else ["medium", "high"])
	for p in wanted:
		if not p in SettingsScript.PRESET_NAMES:
			push_error("capture_resorts: no preset %s (%s)" % [p, ", ".join(SettingsScript.PRESET_NAMES)])
			quit(1)
			return
	for which in _which:
		if not which in ["trees", "open", "dense"]:
			push_error("capture_resorts: no run %s (trees, open, dense)" % which)
			quit(1)
			return
	Engine.max_fps = 0
	var t0 := Time.get_ticks_msec()
	print("capture_resorts: %s" % RenderingServer.get_video_adapter_name())
	for key in keys:
		if winter:
			await _winter(key, wanted)
		else:
			for preset in wanted:
				await _time(key, preset)
	print("capture_resorts: done in %.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0))
	quit()


# Takes `flag` and its value out of `args`.
func _take(args: Array, flag: String, fallback: String) -> String:
	var i := args.find(flag)
	if i < 0 or i + 1 >= args.size():
		return fallback
	var value: String = args[i + 1]
	args.remove_at(i + 1)
	args.remove_at(i)
	return value


# ---- the manifest's views

func _manifest_views(key: String) -> void:
	var dir := "res://resorts/%s" % key
	var m := _manifest(key)
	var scene: Node3D = load("%s/%s.tscn" % [dir, key]).instantiate()
	var ride := scene.get_node_or_null("Ride")  # no game: its menu would be in every shot
	if ride:
		scene.remove_child(ride)
		ride.free()
	get_root().add_child(scene)
	var terrain: Terrain3D = scene.get_node("Terrain3D")
	var cam: Camera3D = scene.get_node("Camera")
	cam.set_script(null)
	cam.make_current()
	terrain.set_camera(cam)
	DirAccess.make_dir_recursive_absolute(dir + "/captures")
	FileAccess.open(dir + "/captures/.gdignore", FileAccess.WRITE).close()
	await _terrain_loads(terrain, Vector3(m.import_position[0] + 10.0, 0, m.import_position[2] + 10.0))
	var report := {}
	for v in m.views:
		var e: Array = v.eye
		var t: Array = v.target
		cam.fov = v.hfov
		cam.keep_aspect = Camera3D.KEEP_WIDTH
		cam.look_at_from_position(Vector3(e[0], e[1], e[2]), Vector3(t[0], t[1], t[2]))
		await _settle(scene)
		await _save(dir + "/captures/" + v.file)
		var entry := {"saved": true, "about": v.get("about", "")}
		if v.has("eye_ground_y"):
			var h := terrain.data.get_height(Vector3(e[0], 0, e[2]))
			entry["terrain_y"] = h
			entry["ok"] = not is_nan(h) and absf(h - float(v.eye_ground_y)) <= 0.5
		report[v.file] = entry
		print("%s: saved %s" % [key, v.file])
	var f := FileAccess.open(dir + "/captures/capture_report.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(report, " "))
	f.close()
	scene.queue_free()
	await process_frame


func _manifest(key: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://resorts/%s/manifest.json" % key))


func _terrain_loads(terrain: Terrain3D, at: Vector3) -> void:
	for i in 600:
		await process_frame
		if not is_nan(terrain.data.get_height(at)):
			break


# Waits for the near crowns, then for the sky's light, the shadows and Terrain3D's levels.
func _settle(scene: Node3D) -> void:
	var cells: Node = scene.get_node(VisualCells.NODE)
	for i in 600:
		await process_frame
		if cells.is_settled():
			break
	for i in SETTLE_FRAMES:
		await process_frame


func _save(file: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.save_png(file) != OK:
		push_error("capture_resorts: can't save " + file)


# ---- the winter pass

func _use(preset: String) -> void:
	var v: Dictionary = SettingsScript.preset_values(preset)
	v.window_mode = "windowed"
	v.resolution = "1920x1080"
	v.vsync = false
	_settings.values = v
	_settings.apply()


func _load(key: String) -> Node3D:
	var scene: Node3D = load("res://resorts/%s/%s.tscn" % [key, key]).instantiate()
	root.add_child(scene)
	for i in 10:
		await physics_frame
	return scene


func _winter(key: String, presets: PackedStringArray) -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	if _out.begins_with("res://captures"):
		FileAccess.open("res://captures/.gdignore", FileAccess.WRITE).close()
	_use(presets[0])
	var scene := await _load(key)
	var ride: Node = scene.get_node("Ride")
	for which: String in _which:
		for kind: String in RIDE_KINDS:
			_use(presets[0])
			_start(ride, RUNS[key][which], kind)
			var start := Engine.get_physics_frames()
			for tick: int in TICKS:
				while Engine.get_physics_frames() - start < tick:
					await physics_frame
				if ride.state == ride.State.DONE:
					break
				_freeze(ride, true)
				# The tracks go with the pass, so the preset that has it comes last for the next moment to still have them all.
				if tick == TICKS[-1]:
					await _presets(scene, "%s_%s_%s_%d" % [key, which, kind, tick], presets)
				else:
					await _presets(scene, "%s_%s_%s_%d" % [key, which, kind, tick], presets.slice(0, 1))
				_freeze(ride, false)
	var m := _manifest(key)
	var lift: Dictionary = m.lifts.filter(func(l: Dictionary) -> bool: return l.name == RUNS[key].lift)[0]
	var terrain: Terrain3D = scene.get_node("Terrain3D")
	var foot := _ground(terrain, _xz(m, lift.bottom_utm))
	var top := _ground(terrain, _xz(m, lift.top_utm))
	var up := ((top - foot) * Vector3(1, 0, 1)).normalized()
	var cam := Camera3D.new()
	cam.far = 300000.0
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = 70.0
	scene.add_child(cam)
	var look := foot + up * 60.0 + Vector3.UP * ((top.y - foot.y) * 60.0 / foot.distance_to(top) + 9.0)
	ride.enter(ride.State.MENU)
	# Whichever side of the line has no lodge between the eye and the bottom terminal.
	var space := scene.get_world_3d().direct_space_state
	for aside: float in [10.0, -10.0, 18.0, -18.0, 26.0, -26.0]:
		var eye := _ground(terrain, foot - up * 38.0 + up.cross(Vector3.UP) * aside) + Vector3.UP * 2.2
		cam.look_at_from_position(eye, look)
		await physics_frame
		if [foot + Vector3.UP * 6.0, look].all(func(to: Vector3) -> bool:
				return space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + (to - eye).limit_length(30.0))).is_empty()):
			break
	_freeze(ride, true)
	ride.hud.visible = false
	ride.rider.visible = false
	cam.make_current()
	terrain.set_camera(cam)
	await _presets(scene, "%s_lift" % key, presets)
	scene.queue_free()
	await process_frame
	await process_frame


func _presets(scene: Node3D, name: String, presets: PackedStringArray) -> void:
	for preset in presets:
		_use(preset)
		await _settle(scene)
		var file := _out.path_join("%s_%s.png" % [name, preset])
		await _save(file)
		print("  %-36s %5d draws  %6.2f M primitives  %s" % [file.get_file(),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1e6, _crowns(scene)])


func _crowns(scene: Node3D) -> String:
	var trees: VisualCells.Provider = scene.get_node(VisualCells.NODE).provider(WinterTrees.ID)
	return "%d trees in %d cells" % [trees.stats.trees, scene.get_node(VisualCells.NODE).stats.resident]


func _start(ride: Node, run: String, kind: String) -> void:
	ride.pick_rider(kind)
	ride.start_run(ride.course_named(run))
	ride.autopilot_on = true


# Stops the ride, the rider and the chase camera where they are, with the powder in the air, or lets them go on.
func _freeze(ride: Node, on: bool) -> void:
	for node: Node in [ride, ride.rider, ride.chase]:
		node.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT


func _xz(m: Dictionary, utm: Array) -> Vector3:
	return Vector3(utm[0] - m.origin_utm10n[0], 0.0, m.origin_utm10n[1] - utm[1])


func _ground(terrain: Terrain3D, p: Vector3) -> Vector3:
	return Vector3(p.x, terrain.data.get_height(p), p.z)


# ---- what it costs

func _time(key: String, preset: String) -> void:
	_use(preset)
	var t0 := Time.get_ticks_msec()
	var scene := await _load(key)
	var loaded := (Time.get_ticks_msec() - t0) / 1000.0
	var ride: Node = scene.get_node("Ride")
	var cells: Node = scene.get_node(VisualCells.NODE)
	for which: String in _which:
		_start(ride, RUNS[key][which], "ski")
		for i in WARMUP_FRAMES:
			await process_frame
		var ms: Array[float] = []
		var windows: Array[float] = []  # the p95 of each WINDOW_S
		var window: Array[float] = []
		var most := {"draws": 0, "primitives": 0, "static": 0.0, "video": 0.0, "trees": 0, "cells": 0}
		var start := Time.get_ticks_usec()
		var last := start
		var window_from := start
		while last - start < TIME_S * 1e6 and ride.state != ride.State.DONE:
			await process_frame
			var now := Time.get_ticks_usec()
			ms.append((now - last) / 1000.0)
			window.append((now - last) / 1000.0)
			last = now
			if now - window_from >= WINDOW_S * 1e6:
				windows.append(_at(window, 0.95))
				window.clear()
				window_from = now
			if ms.size() % 30 == 0:
				most.draws = maxi(most.draws, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
				most.primitives = maxi(most.primitives, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
				most.static = maxf(most.static, OS.get_static_memory_usage() / 1048576.0)
				most.video = maxf(most.video, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0)
				most.trees = maxi(most.trees, cells.provider(WinterTrees.ID).stats.trees)
				most.cells = maxi(most.cells, cells.stats.resident)
		if windows.is_empty():
			windows.append(_at(window, 0.95))
		print("%-8s %-7s %-19s load %4.1f s  %3.0f s  p50 %5.2f  p95 %5.2f  worst %.0f s p95 %5.2f  max %6.2f ms  over 16.7 ms %d of %d  %5d draws  %6.2f M primitives  %5.0f MB static  %5.0f MB video  %5d trees in %d cells" % [
				key, preset, RUNS[key][which], loaded, (last - start) / 1e6, _at(ms, 0.5), _at(ms, 0.95), WINDOW_S, windows.max(), ms.max(),
				ms.filter(func(f: float) -> bool: return f > 1000.0 / 60.0).size(), ms.size(), most.draws, most.primitives / 1e6,
				most.static, most.video, most.trees, most.cells])
	scene.queue_free()
	await process_frame
	await process_frame


func _at(values: Array[float], share: float) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[mini(int(sorted.size() * share), sorted.size() - 1)]
