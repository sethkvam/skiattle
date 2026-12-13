# Frame-time bench for the graphics presets (scripts/settings.gd). Flies a fixed camera path at three
# stops, each preset in turn, and writes frame-time p50 and p95 per preset and per stop:
#   downtown      the Elliott Bay waterfront from Pier 66 to Colman Dock, 40 m up, facing the towers
#   kerry_park    the Kerry Park view (captures.json kerry_park), panning 12° either side
#   crystal_base  Crystal Mountain's base lodge (where the bus stops), rising 40 m toward the summit
# Medium runs first and again last, so heat (a throttling laptop) shows as the two Medium passes
# drifting apart. Vsync is off and the window windowed at --res (1920x1080), whatever the settings
# file says; the file is not changed. Each preset has its own light; SKIATTLE_LIGHT sets one for them all.
#
# On a display (the numbers that count):
#   /Applications/Godot_mono.app/Contents/MacOS/Godot --path game --script res://tools/bench.gd [-- --res 1920x1080]
# Headless it only checks that the path runs (scenes load, every frame's eye above the ground):
#   godot --headless --path game --script res://tools/bench.gd
# Writes res://bench/bench-<time>.md (the table to paste back) and .json (every frame).
#   -- --presets high,ultra        only these presets (Medium first and last is the default order)
#   -- --terrain <dir> --spacing 1 Seattle's stops on another Terrain3D data directory, such as the 1 m
#                                  block from tools/terrain_block.py and tools/bench_terrain.gd; compare
#                                  with that block's terrain_2m at --spacing 2, which has the same edges
#   -- --zombies 300               only the survival stop: 3 m up, riding north across Hiawatha Playfield at
#                                  10 m/s, with that many zombies (scripts/survival.gd) walked and drawn each
#                                  frame round a point 8 m ahead of the eye (task Z1)
extends SceneTree

const CityLight = preload("res://scripts/city_light.gd")
const Settings = preload("res://scripts/settings.gd")
const Survival = preload("res://scripts/survival.gd")

const PRESET_ORDER := ["medium", "low", "high", "ultra", "medium"]
const WARMUP_FRAMES := 120   # pipelines compile, Terrain3D LODs and shadows settle at the new preset
const PATH_S := 10.0
const HEADLESS_FRAMES := 15
const BUDGET_MS := 1000.0 / 60.0

var _settings: Node
var _headless := DisplayServer.get_name() == "headless"
var _ok := true
var _zombies := 0        # -- --zombies: how many
var _horde = null        # the Survival.Run walking them, on the stop being flown
var _horde_view: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	_settings = get_root().get_node_or_null("Settings")
	if _settings == null:
		push_error("bench: the Settings autoload is missing (project.godot)")
		quit(1)
		return
	var res := _arg("--res", "1920x1080")
	var presets := _arg("--presets", ",".join(PRESET_ORDER)).split(",")
	for p in presets:
		if not p in Settings.PRESET_NAMES:
			push_error("bench: no preset %s (%s)" % [p, ", ".join(Settings.PRESET_NAMES)])
			quit(1)
			return
	var terrain_dir := _arg("--terrain", "")
	var spacing := float(_arg("--spacing", "2"))
	_zombies = mini(int(_arg("--zombies", "0")), Survival.CAP)
	Engine.max_fps = 0
	var vp_rid := get_root().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	var passes := []
	for stop in _stops():
		if terrain_dir != "" and stop.scene != "res://seattle.tscn":
			continue
		var t_load := Time.get_ticks_msec()
		var scene: Node3D = load(stop.scene).instantiate()
		var ride := scene.get_node_or_null("Ride")  # no game, no menu over the view
		if ride:
			scene.remove_child(ride)
			ride.free()
		get_root().add_child(scene)
		var terrain: Terrain3D = scene.get_node("Terrain3D")
		if terrain_dir != "":
			terrain.vertex_spacing = spacing
			terrain.data_directory = terrain_dir
		var cam := Camera3D.new()
		cam.far = 300000.0
		scene.add_child(cam)
		cam.make_current()
		terrain.set_camera(cam)
		var path := _path(stop, scene)
		_horde = null
		for f in 600:  # Terrain3D loads its regions over the first frames
			await process_frame
			if not is_nan(terrain.data.get_height(path.eye.call(0.0))):
				break
		print("%s: %s loaded in %.1fs" % [stop.name, stop.scene, (Time.get_ticks_msec() - t_load) / 1000.0])
		if _zombies > 0:
			_make_horde(scene, terrain, path)
		for p in presets:
			var v: Dictionary = Settings.preset_values(p)
			v.window_mode = "windowed"
			v.resolution = res
			v.vsync = false
			if Settings.forced_light() != "":
				v.light = Settings.forced_light()
			_settings.values = v
			_settings.apply()
			var pass_ := await _fly(stop, p, cam, terrain, path, vp_rid)
			pass_.light = scene.get_node(CityLight.NODE).light  # what is on the map: a ski area keeps its day
			passes.append(pass_)
			print("  %-7s %-8s %-13s p50 %6.2f ms  p95 %6.2f ms  gpu p50 %6.2f  p95 %6.2f  (%d frames)" % [p, pass_.light, stop.name,
					pass_.frame_ms.p50, pass_.frame_ms.p95, pass_.gpu_ms.p50, pass_.gpu_ms.p95, pass_.frames])
		scene.queue_free()
		await process_frame
		await process_frame
	var out := _write(passes, res, "%s at %s m" % [terrain_dir, spacing] if terrain_dir != "" else "the game's")
	if _headless:
		print("bench (headless: the path runs; frame times need a display): %s, %.1fs, %s" % [
				"PASS" if _ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0, out])
	else:
		print("bench done in %.1fs: %s" % [(Time.get_ticks_msec() - t0) / 1000.0, out])
	quit(0 if _ok else 1)


## The stops, from the scenes' own data so they follow a rebuilt map.
func _stops() -> Array:
	if _zombies > 0:
		return [{"name": "survival", "scene": "res://seattle.tscn", "kind": "line", "hfov": 75.0,
			"from": Vector3(-4030.0, 0.0, 2088.0), "to": Vector3(-4030.0, 0.0, 1988.0), "up_m": [3.0, 3.0],
			"look": Vector3(-4030.0, 0.0, 1900.0), "look_up_m": 1.0}]
	var kerry := {}
	for shot in JSON.parse_string(FileAccess.get_file_as_string("res://captures.json")):
		if shot.file == "kerry_park.png":
			kerry = shot
	var crystal: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://resorts/crystal/manifest.json"))
	var summit: Array = [0.0, -INF, 0.0]
	for c in crystal.courses:
		if c.points[0][1] > summit[1]:
			summit = c.points[0]
	return [
		{"name": "downtown", "scene": "res://seattle.tscn", "kind": "line", "hfov": 60.0,
			"from": Vector3(-1700.0, 0.0, -1300.0), "to": Vector3(-950.0, 0.0, -450.0), "up_m": [40.0, 40.0],
			"look": Vector3(-300.0, 120.0, -1000.0)},
		{"name": "kerry_park", "scene": "res://seattle.tscn", "kind": "pan", "hfov": kerry.hfov,
			"eye": Vector3(kerry.eye[0], kerry.eye[1], kerry.eye[2]),
			"look": Vector3(kerry.target[0], kerry.target[1], kerry.target[2]), "pan_deg": 12.0},
		{"name": "crystal_base", "scene": "res://resorts/crystal/crystal.tscn", "kind": "line", "hfov": 70.0,
			"from": Vector3(crystal.arrival.position[0], 0.0, crystal.arrival.position[2]),
			"look": Vector3(summit[0], summit[1], summit[2]), "up_m": [3.0, 40.0], "toward_m": 150.0},
	]


## The stop's eye and target as functions of t in [0, 1]. Heights above the ground come from the
## terrain, so the eye follows it like a drone.
func _path(stop: Dictionary, scene: Node3D) -> Dictionary:
	var terrain: Terrain3D = scene.get_node("Terrain3D")
	var ground := func(p: Vector3) -> float:
		var h := terrain.data.get_height(p)
		return 0.0 if is_nan(h) else maxf(h, 0.0)
	if stop.kind == "pan":
		var d: Vector3 = stop.look - stop.eye
		return {"eye": func(_t: float) -> Vector3: return stop.eye,
				"look": func(t: float) -> Vector3: return stop.eye + d.rotated(Vector3.UP, deg_to_rad(stop.pan_deg) * sin(TAU * t))}
	var to: Vector3 = stop.get("to", Vector3.ZERO)
	if stop.has("toward_m"):
		var dir := Vector3(stop.look.x - stop.from.x, 0.0, stop.look.z - stop.from.z).normalized()
		to = stop.from + dir * stop.toward_m
	var eye := func(t: float) -> Vector3:
		var p: Vector3 = stop.from.lerp(to, t)
		p.y = ground.call(p) + lerpf(stop.up_m[0], stop.up_m[1], t)
		return p
	if stop.has("look_up_m"):
		return {"eye": eye, "look": func(_t: float) -> Vector3:
			return Vector3(stop.look.x, ground.call(stop.look) + stop.look_up_m, stop.look.z)}
	return {"eye": eye, "look": func(_t: float) -> Vector3: return stop.look}


func _fly(stop: Dictionary, preset: String, cam: Camera3D, terrain: Terrain3D, path: Dictionary, vp_rid: RID) -> Dictionary:
	cam.keep_aspect = Camera3D.KEEP_WIDTH  # hfov, as tools/capture.gd
	cam.fov = stop.hfov
	_place(cam, path, 0.0)
	for f in (5 if _headless else WARMUP_FRAMES):
		await process_frame
	var frame_ms := PackedFloat64Array()
	var gpu_ms := PackedFloat64Array()
	var below := 0
	var t_start := Time.get_ticks_usec()
	var last := t_start
	while true:
		var elapsed := (Time.get_ticks_usec() - t_start) / 1e6
		var t := clampf(elapsed / PATH_S, 0.0, 1.0)
		if _headless:
			t = float(frame_ms.size()) / HEADLESS_FRAMES
		_place(cam, path, t)
		if _horde:
			_walk_horde(cam, terrain)
		var h := terrain.data.get_height(cam.global_position)
		if not is_nan(h) and cam.global_position.y < h:
			below += 1
		await process_frame
		var now := Time.get_ticks_usec()
		frame_ms.append((now - last) / 1000.0)
		gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(vp_rid))
		last = now
		if (_headless and frame_ms.size() >= HEADLESS_FRAMES) or (not _headless and elapsed >= PATH_S):
			break
	var ran := frame_ms.size() > 0 and below == 0
	if not ran:
		push_error("bench: %s %s: %d frames, %d with the eye under the ground" % [preset, stop.name, frame_ms.size(), below])
	_ok = _ok and ran
	var vp := get_root()
	return {"preset": preset, "stop": stop.name, "frames": frame_ms.size(), "eye_below_ground": below,
			"frame_ms": _stats(frame_ms), "gpu_ms": _stats(gpu_ms),
			"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			"video_mem_mb": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0,
			"viewport_px": [vp.size.x, vp.size.y], "scale_3d": vp.scaling_3d_scale,
			"samples_ms": Array(frame_ms)}


## The zombies: on the ring round where the stop starts, with no guns to thin them out and a rider who
## can't die.
func _make_horde(scene: Node3D, terrain: Terrain3D, path: Dictionary) -> void:
	var world = Survival.CityWorld.new(terrain, scene.get_world_3d().direct_space_state, Survival.sound_y(scene))
	_horde = Survival.Run.new(world, 1)
	_horde.spawning = false
	_horde.weapons = {}
	_horde.health = INF
	_horde.max_health = INF
	var at: Vector3 = path.eye.call(0.0)
	at.y = terrain.data.get_height(at)
	_horde._pos = at
	var tries := 0
	while _horde.n < _zombies and tries < 20 * _zombies:
		tries += 1
		_horde._spawn_one(Survival.WALKER + tries % 3)
	_horde_view = Survival.View.new()
	scene.add_child(_horde_view)
	print("  %d zombies on the ring" % _horde.n)


## A step of the zombies at 60 Hz, whatever the frame rate, and drawing them: what ride.gd does each tick.
func _walk_horde(cam: Camera3D, terrain: Terrain3D) -> void:
	var ahead := -cam.global_transform.basis.z
	ahead.y = 0.0
	var at := cam.global_position + ahead.normalized() * 8.0
	var h := terrain.data.get_height(at)
	at.y = cam.global_position.y - 3.0 if is_nan(h) else h
	var vel := ahead.normalized() * 10.0
	_horde.tick(1.0 / 60.0, at, vel, true, 0.0, 0.0)
	_horde_view.sync(_horde, 1.0 / 60.0, at, -vel.normalized())


func _place(cam: Camera3D, path: Dictionary, t: float) -> void:
	cam.look_at_from_position(path.eye.call(t), path.look.call(t))


static func _stats(a: PackedFloat64Array) -> Dictionary:
	if a.is_empty():
		return {"p50": NAN, "p95": NAN, "max": NAN}
	var s := a.duplicate()
	s.sort()
	return {"p50": _pct(s, 0.5), "p95": _pct(s, 0.95), "max": s[s.size() - 1]}


static func _pct(sorted: PackedFloat64Array, q: float) -> float:
	var x := q * (sorted.size() - 1)
	var i := floori(x)
	return lerpf(sorted[i], sorted[mini(i + 1, sorted.size() - 1)], x - i)


## The table to paste back (Markdown) and every frame (JSON), under res://bench/.
func _write(passes: Array, res: String, terrain: String) -> String:
	var now := Time.get_datetime_string_from_system().replace(":", "").replace("-", "")
	var vp := get_root()
	var info := {"when": Time.get_datetime_string_from_system(), "godot": Engine.get_version_info().string,
			"driver": RenderingServer.get_current_rendering_driver_name(), "gpu": RenderingServer.get_video_adapter_name(),
			"cpu": OS.get_processor_name(), "model": OS.get_model_name(), "os": OS.get_name() + " " + OS.get_version(),
			"window_px": [vp.size.x, vp.size.y], "asked": res, "screen_scale": DisplayServer.screen_get_scale(),
			"headless": _headless, "path_s": PATH_S, "warmup_frames": WARMUP_FRAMES, "terrain": terrain,
			"ram_gb": OS.get_memory_info().physical / 1073741824.0}
	var md := PackedStringArray()
	md.append("### Bench, %s" % info.when)
	md.append("")
	md.append("Godot %s (%s), %s, %s, %s, %.0f GB; window %d × %d px asked as %s (screen scale %.1f), vsync off; %s terrain.%s" % [
			info.godot, info.driver, info.gpu, info.cpu, info.model, info.ram_gb, vp.size.x, vp.size.y, res,
			info.screen_scale, terrain, " Headless: frame times mean nothing." if _headless else ""])
	md.append("")
	md.append("| Preset | Light | Stop | Frame p50 ms | Frame p95 ms | GPU p50 ms | GPU p95 ms | Frames | Draw calls | 60 fps |")
	md.append("|---|---|---|---|---|---|---|---|---|---|")
	for p in passes:
		md.append("| %s | %s | %s | %.2f | %.2f | %.2f | %.2f | %d | %d | %s |" % [p.preset, p.light, p.stop, p.frame_ms.p50, p.frame_ms.p95,
				p.gpu_ms.p50, p.gpu_ms.p95, p.frames, p.draw_calls, _verdict(p.frame_ms.p95)])
	md.append("")
	md.append("| Preset | All stops: frame p50 ms | p95 ms | 60 fps (p95 under %.1f ms) |" % BUDGET_MS)
	md.append("|---|---|---|---|")
	var first_medium := {}
	for pname in ["low", "medium", "high", "ultra"]:
		var all := PackedFloat64Array()
		var seen := {}
		for p in passes:
			if p.preset == pname and not (pname == "medium" and seen.has(p.stop)):
				all.append_array(PackedFloat64Array(p.samples_ms))
				seen[p.stop] = true
				if pname == "medium":
					first_medium[p.stop] = p
		if all.is_empty():
			continue
		var st := _stats(all)
		md.append("| %s | %.2f | %.2f | %s |" % [pname, st.p50, st.p95, _verdict(st.p95)])
	md.append("")
	var drift := PackedStringArray()
	for p in passes:
		if p.preset == "medium" and first_medium.has(p.stop) and not is_same(first_medium[p.stop], p):
			drift.append("%s %.2f → %.2f ms" % [p.stop, first_medium[p.stop].frame_ms.p50, p.frame_ms.p50])
	if not drift.is_empty():
		md.append("Medium first and last pass, frame p50 (drift from heat): %s." % ", ".join(drift))
	DirAccess.make_dir_recursive_absolute("res://bench")
	if not FileAccess.file_exists("res://bench/.gdignore"):
		FileAccess.open("res://bench/.gdignore", FileAccess.WRITE).close()
	var base := "res://bench/bench-%s" % now
	var f := FileAccess.open(base + ".md", FileAccess.WRITE)
	f.store_string("\n".join(md) + "\n")
	f.close()
	f = FileAccess.open(base + ".json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"info": info, "passes": passes}))
	f.close()
	print("\n".join(md))
	return ProjectSettings.globalize_path(base + ".md")


func _verdict(p95_ms: float) -> String:
	if _headless:
		return "-"
	return "yes" if p95_ms < BUDGET_MS else "no"


func _arg(name: String, default: String) -> String:
	var args := OS.get_cmdline_user_args()
	var i := args.find(name)
	return args[i + 1] if i >= 0 and i + 1 < args.size() else default
