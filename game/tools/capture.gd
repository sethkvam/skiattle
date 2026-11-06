# Renders the views in res://captures.json to res://captures/*.png.
# Needs a real display (it cannot run headless):
#   /Applications/Godot_mono.app/Contents/MacOS/Godot --path game --script res://tools/capture.gd
# With `-- --spots` it renders the street spots 56_street_spots.py checks against known ones
# instead (res://captures/spot_<id>.png), each from 10 m to its side at mid-length.
# With `-- --features` it renders the built features of res://features.json instead
# (res://captures/feature_<id>.png), each from above and to its side at its middle, and the big air
# from its start (feature_lumen_big_air_start.png).
# With `-- --riders` it renders the rider's figure instead (res://captures/rider_<profile>_<pose>_<view>.png):
# standing, a tuck, a carve, the air with each kind of grab, a crash and prone on the mat, on all three
# profiles, on real snow, from ahead and from the side, with the map's trees hidden. Headless it draws nothing and
# checks each view holds the figure, at the display's shape, and exits 1 if one doesn't (tools/validate.sh runs that).
#
# Cameras are absolute (eye, target, horizontal fov), placed and checked by
# pipeline/85_capture_points.py. Each shot also records the Terrain3D height
# under the eye, which must match the pipeline's to 0.5 m; a mismatch means the
# scene and the pipeline disagree, and the shot is reported, not trusted.
extends SceneTree

const Spots = preload("res://scripts/spots.gd")
const Features = preload("res://scripts/features.gd")
const Rider = preload("res://scripts/rider.gd")
const Figure = preload("res://scripts/rider_figure.gd")
const RIDER_POSES := ["stand", "tuck", "carve", "air", "air_nose", "web", "crash", "mat"]
const RIDER_HFOV := 70.0  # across a 16:9 frame: 43 degrees up and down, 2.8 m of it at 3.6 m away
const SHAPE := Vector2i(1920, 1080)  # a headless window is 64 x 64, whose frustum is taller than any display's
const SETTLE_FRAMES := 60  # let Terrain3D LODs, shadows and visibility ranges settle

var _scene: Node3D
var _terrain: Terrain3D
var _cam: Camera3D
var _rider: CharacterBody3D


func _initialize() -> void:
	var shots: Array = []
	var args := OS.get_cmdline_user_args()
	if not "--spots" in args and not "--features" in args and not "--riders" in args:
		shots = JSON.parse_string(FileAccess.get_file_as_string("res://captures.json"))
	_scene = load("res://seattle.tscn").instantiate()
	var ride := _scene.get_node_or_null("Ride")  # no game: its menu would be in every shot
	if ride:
		_scene.remove_child(ride)
		ride.free()
	get_root().add_child(_scene)
	_terrain = _scene.get_node("Terrain3D")
	_cam = _scene.get_node("Camera")
	_cam.set_script(null)  # no fly controls while capturing
	_cam.make_current()
	_terrain.set_camera(_cam)
	DirAccess.make_dir_recursive_absolute("res://captures")
	FileAccess.open("res://captures/.gdignore", FileAccess.WRITE).close()  # screenshots are not game assets
	# Terrain3D loads its regions over the first frames; heights read before that are NaN.
	var probe := Vector3(0, 0, 0)
	for i in 600:
		await process_frame
		if not is_nan(_terrain.data.get_height(probe)):
			break
	if "--spots" in args:
		shots = _spot_shots()
	elif "--features" in args:
		shots = _feature_shots()
	elif "--riders" in args:
		shots = _rider_shots()
		_scene.get_node("Trees").visible = false  # the spot's conifer darkens half the views
	var headless := DisplayServer.get_name() == "headless"
	if headless:
		get_root().size = SHAPE
	var report := {}
	var all_framed := true
	for shot in shots:
		if shot.has("rider"):
			_pose_rider(shot)
		_place(shot)
		for i in 2 if headless else SETTLE_FRAMES:
			await process_frame
		var entry := {"saved": not headless}
		if not headless:
			await RenderingServer.frame_post_draw
			var img := get_root().get_viewport().get_texture().get_image()
			img.save_png("res://captures/" + shot.file)
		if shot.has("rider"):
			entry["framed"] = _framed()
			all_framed = all_framed and entry.framed
			print("%s: %s" % [shot.file, "the figure is in view" if entry.framed else "FAIL: the figure is out of view"])
		if shot.has("eye_ground_y"):
			var e: Array = shot.eye
			var h := _terrain.data.get_height(Vector3(e[0], 0, e[2]))
			entry["terrain_y"] = h
			entry["ok"] = not is_nan(h) and absf(h - float(shot.eye_ground_y)) <= 0.5
			if not entry.ok:
				push_error("%s: Terrain3D height %.2f, pipeline expected %.2f" % [shot.file, h, shot.eye_ground_y])
		report[shot.file] = entry
		print("saved ", shot.file)
	var f := FileAccess.open("res://captures/capture_report.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(report, " "))
	f.close()
	quit(0 if all_framed else 1)


## A view of each known spot the scene placed: from 10 m to its side at mid-length, 3 m up.
func _spot_shots() -> Array:
	var sj: Dictionary = Spots.load_data()
	var out := []
	for k: Dictionary in sj.known_spots:
		if not k.has("biggest"):
			continue
		var node := _scene.get_node_or_null("Spots/%s_%d" % [k.biggest.kind, int(k.biggest.id)])
		if node == null or not node.has_meta("placed"):
			continue
		var piece: PackedVector3Array = node.get_meta("placed")[0]
		var mid := piece[piece.size() / 2]
		var a := piece[maxi(piece.size() / 2 - 1, 0)]
		var b := piece[mini(piece.size() / 2 + 1, piece.size() - 1)]
		var side := Vector3(a.z - b.z, 0, b.x - a.x).normalized()
		var eye := mid + side * 10.0
		eye.y = maxf(mid.y, _terrain.data.get_height(eye)) + 3.0
		out.append({"file": "spot_%d.png" % int(k.biggest.id), "eye": [eye.x, eye.y, eye.z],
				"target": [mid.x, mid.y, mid.z], "hfov": 70.0, "spot": k.spot})
	return out


## A view of each built feature: from its right and a little behind its middle, as far out as it is long
## (15-30 m in the city, 90 m for the big air) and half that up; and the big air from its start.
func _feature_shots() -> Array:
	var fj := Features.load_data()
	var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://manifest.json"))
	var runs := Features.runs_of(m.courses)
	var out := []
	for f: Dictionary in fj.features:
		var sp := Features.span(f)
		var u := (sp.x + sp.y) / 2.0
		var p := Features.frame_point(f, runs, u, 0.0)
		var ahead := (Features.frame_point(f, runs, u + 1.0, 0.0) - p).normalized()
		var dist := 90.0 if f.type == "big air" else clampf(sp.y - sp.x, 15.0, 30.0)
		var at := Vector3(p.x, Features.top_y(f, u, 0.0), p.y)
		var e := p + Vector2(-ahead.y, ahead.x) * dist - ahead * dist * 0.4
		var eye := Vector3(e.x, 0.0, e.y)
		eye.y = maxf(at.y, _terrain.data.get_height(eye)) + dist * 0.5
		out.append({"file": "feature_%s.png" % f.id, "eye": [eye.x, eye.y, eye.z], "target": [at.x, at.y, at.z],
				"hfov": 60.0})
		if f.type == "big air":
			var s0 := Features.frame_point(f, runs, sp.x + 2.0, 0.0)
			var s1 := Features.frame_point(f, runs, 30.0, 0.0)
			out.append({"file": "feature_%s_start.png" % f.id,
					"eye": [s0.x, Features.top_y(f, sp.x + 2.0, 0.0) + 2.0, s0.y],
					"target": [s1.x, Features.top_y(f, 30.0, 0.0), s1.y], "hfov": 70.0})
	return out


## A view of each pose on each profile, from ahead and to the right of the rider and from its right side.
## The rider stands on a near-level stretch of the first run with one, so the view isn't all hill.
func _rider_shots() -> Array:
	var spot := _level_spot()
	_rider = Rider.new()
	_scene.add_child(_rider)
	_rider.set_physics_process(false)
	var out := []
	for prof in ["ski", "snowboard", "snowskate"]:
		for pose_name: String in RIDER_POSES:
			for view in [["front", 0.65, 3.6, 1.1], ["side", PI / 2.0, 3.6, 0.9]]:
				var at: Vector3 = spot.at
				var fwd: Vector3 = spot.fwd
				var mid := at + Vector3.UP * 0.85
				if pose_name == "mat":  # low, with the feet behind the rider's spot
					mid = at + Vector3.UP * 0.25 - fwd * 0.7
				elif pose_name == "crash":
					mid = at + Vector3.UP * 0.25
				elif pose_name.begins_with("air"):
					mid = at + Vector3.UP * 2.2
				elif pose_name == "web":  # higher still: the head and the hand on the rope
					mid = at + Vector3.UP * 2.8
				var dir: Vector3 = fwd.rotated(Vector3.UP, -float(view[1]))
				var eye: Vector3 = mid + dir * float(view[2]) + Vector3.UP * (float(view[3]) - 0.85)
				if _blocked(mid, eye):  # the spot is on a street, and a wall may stand on this side of it
					dir = -dir
					eye = mid + dir * float(view[2]) + Vector3.UP * (float(view[3]) - 0.85)
				eye.y = maxf(eye.y, _terrain.data.get_height(eye) + 0.4)
				out.append({"file": "rider_%s_%s_%s.png" % [prof, pose_name, view[0]], "rider": prof, "pose": pose_name, "at": at, "fwd": fwd,
						"n": spot.n, "eye": [eye.x, eye.y, eye.z], "target": [mid.x, mid.y, mid.z], "hfov": RIDER_HFOV})
	return out


## Whether something solid stands between the figure and the eye.
func _blocked(from: Vector3, to: Vector3) -> bool:
	var space := _scene.get_world_3d().direct_space_state
	return not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to)).is_empty()


## Along each run looking for where the snow lies flattest over 12 m, and has no building on it.
func _level_spot() -> Dictionary:
	var best := {"at": Vector3.ZERO, "fwd": Vector3.FORWARD, "n": Vector3.UP}
	var best_tilt := INF
	for p: Path3D in _scene.get_node("Courses").get_children():
		if String(p.get_meta("kind", "")) != "hand-picked":
			continue
		var c := p.curve
		var length := c.get_baked_length()
		var s := 30.0
		while s < length - 30.0:
			var a := p.to_global(c.sample_baked(s))
			var b := p.to_global(c.sample_baked(s + 12.0))
			var ha := _terrain.data.get_height(a)
			var hb := _terrain.data.get_height(b)
			if not is_nan(ha) and not is_nan(hb) and absf(a.y - ha) < 0.5:  # on the ground, not a bridge
				var tilt := absf(ha - hb) + (1.0 - _terrain.data.get_normal(a).y) * 12.0
				if tilt < best_tilt:
					best_tilt = tilt
					var flat := Vector3(b.x - a.x, 0.0, b.z - a.z)
					best = {"at": Vector3(a.x, ha, a.z), "fwd": flat.normalized(), "n": _terrain.data.get_normal(a)}
			s += 20.0
	return best


## Puts the rider in the shot's pose: the figure is handed the state straight, the physics stays off.
func _pose_rider(shot: Dictionary) -> void:
	var prof: Resource = load("res://riders/%s.tres" % shot.rider)
	if _rider.profile != prof:
		_rider.profile = prof
	var fig: Figure = _rider.figure
	var height := 2.0 if String(shot.pose).begins_with("air") or shot.pose == "web" else 0.0
	_rider.place(shot.at + Vector3.UP * height, shot.fwd)
	fig.lie_down(shot.pose == "mat")
	var p := Figure.Pose.new()
	p.heading = shot.fwd
	p.ground_normal = shot.n
	p.spot_up = shot.n
	p.on_snow = height == 0.0
	p.velocity = shot.fwd * 15.0
	match shot.pose:
		"stand":
			p.velocity = shot.fwd * 2.0
		"tuck":
			p.tuck = true
			p.velocity = shot.fwd * 20.0
		"carve":
			p.steer = 0.6
			p.turn = 0.6 * prof.turn_fast
		"air":
			p.air_s = 0.6
			p.grab_name = prof.grab_plain
		"air_nose":
			p.air_s = 0.6
			p.grab_name = prof.grab_tuck
		"web":
			p.air_s = 0.6
			p.rope_up = (shot.fwd * 0.6 + Vector3.UP).normalized()
		"crash":
			p.fallen = true
			p.velocity = shot.fwd * 4.0
		"mat":
			p.velocity = Vector3.ZERO
	for i in 3:  # a whole second each: no blend left
		fig.pose(p, 1.0)


## Whether the head, both hands and both ankles are all in front of the camera and inside its view.
func _framed() -> bool:
	var fig: Figure = _rider.figure
	for at: Vector3 in [fig.head_position(), fig.hand_position(-1.0), fig.hand_position(1.0), fig.ankle_position(-1.0), fig.ankle_position(1.0)]:
		if not _cam.is_position_in_frustum(at):
			return false
	return true


func _place(shot: Dictionary) -> void:
	if shot.has("ortho_center"):
		var c: Array = shot.ortho_center
		_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		_cam.keep_aspect = Camera3D.KEEP_HEIGHT
		_cam.size = shot.ortho_size
		_cam.position = Vector3(c[0], 3000, c[1])
		_cam.rotation_degrees = Vector3(-90, 0, 0)  # straight down, north up
		return
	_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	_cam.keep_aspect = Camera3D.KEEP_WIDTH
	_cam.fov = shot.hfov
	var e: Array = shot.eye
	var t: Array = shot.target
	_cam.look_at_from_position(Vector3(e[0], e[1], e[2]), Vector3(t[0], t[1], t[2]))
