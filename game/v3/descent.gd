extends SceneTree
## Isolated James Street ride. The game opens its normal menu when launched without this script.
const ROUTE := "First Hill to Smith Tower"
var args := OS.get_cmdline_user_args()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var start := Time.get_ticks_msec()
	var saves := preload("res://tools/scratch.gd").saves()
	load("res://scripts/events.gd").career_path = saves.path_join("career.json")
	var city = load("res://seattle.tscn").instantiate()
	root.add_child(city)
	for i in 5:
		await physics_frame
	var ride = city.get_node("Ride")
	var course
	for c in ride.courses:
		if c.name == ROUTE:
			course = c
	if not course:
		push_error("Missing James Street course")
		quit(1)
		return
	var stage := 5
	for arg in args:
		if arg.begins_with("stage="):
			stage = int(arg.trim_prefix("stage="))
	if stage > 0:
		var winter = load("res://v3/winter.gd").new()
		city.add_child(winter)
		await winter.setup(city, course, stage, "morning" if "morning" in args else ("overcast" if "overcast" in args else "dusk"))
	# Start on a physics boundary even when Terrain3D yielded to the renderer.
	await physics_frame
	ride.pick_rider("ski")
	ride.start_run(course)
	if "play" in args:
		return
	ride.autopilot_on = true
	print("V3 load_ms=", Time.get_ticks_msec()-start, " length=", course.length, " adapter=", RenderingServer.get_video_adapter_name())
	var out := OS.get_environment("V3_FRAMES")
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var video := out != "" and "stills" not in args
	if video:
		Engine.max_fps = 0
	var frame_index := 0
	var times: Array[float] = []
	var last := Time.get_ticks_usec()
	var tick := Engine.get_physics_frames()
	var next := 600
	var segment: Array[float] = []
	while (frame_index < 1800 if video else Engine.get_physics_frames() - tick < 3600):
		await process_frame
		var elapsed := Engine.get_physics_frames() - tick
		if video or (out != "" and elapsed >= next):
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var index := frame_index if video else int(elapsed / 2)
			frame_index += 1
			if image.save_jpg(out.path_join("%04d.jpg" % index), 0.9) != OK:
				quit(1)
				return
		var now := Time.get_ticks_usec()
		if elapsed > 180:
			times.append((now-last)/1000.0)
			segment.append(times.back())
		last = now
		if elapsed >= next:
			print("V3 tick=", elapsed, " s=", ride.s, " pos=", ride.rider.global_position)
			if out == "" and not segment.is_empty():
				segment.sort()
				print("segment median_ms=", segment[segment.size()/2], " p95_ms=", segment[int(segment.size()*0.95)])
				segment.clear()
			next += 600
	if out != "":
		if "stills" in args:
			await _hill(city, out)
		quit()
		return
	times.sort()
	print("V3 median_ms=", times[times.size()/2], " p95_ms=", times[int(times.size()*0.95)],
		" static_bytes=", OS.get_static_memory_usage(), " video_bytes=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
	quit()

func _hill(city, out: String) -> void:
	var camera := Camera3D.new()
	city.add_child(camera)
	camera.far = 50000
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	for shot in JSON.parse_string(FileAccess.get_file_as_string("res://captures.json")):
		if shot.file == "kerry_park.png":
			camera.fov = shot.hfov
			camera.look_at_from_position(Vector3(shot.eye[0],shot.eye[1],shot.eye[2]),
				Vector3(shot.target[0],shot.target[1],shot.target[2]))
			camera.make_current()
			city.get_node("Terrain3D").set_camera(camera)
			city.get_node("Ride").hud.visible = false
			for i in 90:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("kerry.png"))
			return
