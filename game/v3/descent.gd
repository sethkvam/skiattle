extends SceneTree
## Isolated James Street or Interlaken ride. The game opens its normal menu when launched without this script.
const ROUTE := "First Hill to Smith Tower"
## One minute of riding at 60 physics ticks a second, with a position logged every ten seconds.
const RIDE_TICKS := 3600
const CHECKPOINT_TICKS := 600
## The same minute recorded with --fixed-fps 30.
const VIDEO_FRAMES := 1800
var args := OS.get_cmdline_user_args()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var start := Time.get_ticks_msec()
	var saves := preload("res://tools/scratch.gd").saves()
	# Redirect the rider pick, the bests, the career and the secrets together, then whatever the settings screen saves.
	# Settings has already loaded its values, so SKIATTLE_PRESET or the player's own file still picks the look.
	load("res://scripts/ride.gd").save_dir = saves
	var settings := root.get_node_or_null("Settings")
	if settings:
		settings.path = saves.path_join("settings.json")
	var city = load("res://seattle.tscn").instantiate()
	root.add_child(city)
	for i in 5:
		await physics_frame
	var ride = city.get_node("Ride")
	var course
	var route := "Interlaken ravine" if "carve" in args else ROUTE
	for c in ride.courses:
		if c.name == route:
			course = c
	if not course:
		push_error("Missing course: " + route)
		quit(1)
		return
	var stage := 5
	for arg in args:
		if arg.begins_with("stage="):
			stage = int(arg.trim_prefix("stage="))
	if stage > 0:
		var winter = load("res://v3/winter.gd").new()
		city.add_child(winter)
		await winter.setup(city, course, stage, "morning" if "morning" in args else ("overcast" if "overcast" in args else "dusk"), "carve" not in args)
	# Start on a physics boundary even when Terrain3D yielded to the renderer.
	await physics_frame
	ride.pick_rider("ski")
	ride.start_run(course)
	if "play" in args:
		return
	ride.autopilot_on = true
	if "carve" in args:
		physics_frame.connect(_sample.bind(ride))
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
	# Log each position from the physics tick itself. A rendered frame can span several ticks, or land past the mark.
	physics_frame.connect(_checkpoint.bind(ride, tick))
	var next := CHECKPOINT_TICKS
	var segment: Array[float] = []
	var elapsed := 0
	while elapsed < RIDE_TICKS:
		await process_frame
		elapsed = Engine.get_physics_frames() - tick
		var save: bool = frame_index < VIDEO_FRAMES if video else out != "" and elapsed >= next
		if save:
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var index := frame_index if video else int(elapsed / 2)
			frame_index += 1
			if image.save_jpg(out.path_join("%04d.jpg" % index), 0.9) != OK:
				push_error("Can't save frame %d to %s" % [index, out])
				quit(1)
				return
		var now := Time.get_ticks_usec()
		if elapsed > 180:
			times.append((now-last)/1000.0)
			segment.append(times.back())
		last = now
		if elapsed >= next:
			if out == "" and not segment.is_empty():
				segment.sort()
				print("segment median_ms=", segment[segment.size()/2], " p95_ms=", segment[int(segment.size()*0.95)])
				segment.clear()
			next += CHECKPOINT_TICKS
	if out != "":
		if video and frame_index != VIDEO_FRAMES:
			push_error("Recorded %d of %d frames" % [frame_index, VIDEO_FRAMES])
			quit(1)
			return
		if "stills" in args and not await _hill(city, out):
			quit(1)
			return
		quit()
		return
	if times.is_empty():
		push_error("No frame times after the first three seconds")
		quit(1)
		return
	times.sort()
	print("V3 median_ms=", times[times.size()/2], " p95_ms=", times[int(times.size()*0.95)],
		" static_bytes=", OS.get_static_memory_usage(), " video_bytes=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
	quit()

func _checkpoint(ride: Node, start: int) -> void:
	var elapsed := Engine.get_physics_frames() - start
	if elapsed > 0 and elapsed <= RIDE_TICKS and elapsed % CHECKPOINT_TICKS == 0:
		print("V3 tick=", elapsed, " s=", ride.s, " pos=", ride.rider.global_position)

## Save the Kerry Park view. Returns false when the view is missing or the file can't be written.
func _hill(city, out: String) -> bool:
	var camera := Camera3D.new()
	city.add_child(camera)
	camera.far = 300000.0  # as seattle.tscn: Mount Baker is 130 km out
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
			if root.get_texture().get_image().save_png(out.path_join("kerry.png")) != OK:
				push_error("Can't save kerry.png to " + out)
				return false
			return true
	push_error("captures.json has no kerry_park.png view")
	return false

var ticks := 0
var left := 0
var right := 0
var brakes := 0
var down := 0

func _sample(ride: Node) -> void:
	var r = ride.rider
	if ride.autopilot and r.driver == ride.autopilot and "plain" not in args:
		r.driver = Carver.new(ride.autopilot)
	ticks += 1
	if r.fallen:
		down += 1
	elif r.on_snow and not r.on_water:
		if r.brake:
			brakes += 1
		elif r.steer < -0.6:
			left += 1
		elif r.steer > 0.6:
			right += 1
	if ticks % 60 == 0:
		print("edge ",ticks/60," m=", roundi(ride.s)," kmh=",roundi(r.velocity.length()*3.6)," L=",left," R=",right," B=",brakes," down=",down)
		left = 0
		right = 0
		brakes = 0
		down = 0

# Add alternating edge pressure on the open approach. Let the normal pilot
# judge speed and take the narrow footway and the blind terrace on its own.
class Carver:
	var pilot

	func _init(base) -> void:
		pilot = base

	func drive(r, delta: float) -> void:
		pilot.drive(r, delta)
		if r.brake or not r.on_snow or r.fallen:
			return
		var s: float = pilot.s
		var room := smoothstep(145.0, 155.0, s) * (1.0 - smoothstep(222.0, 240.0, s))
		if room > 0:
			r.steer = clampf(r.steer + room * 0.95 * sin((s - 70.0) * TAU / 14.0), -1, 1)
