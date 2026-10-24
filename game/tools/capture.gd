# Renders the views in res://captures.json to res://captures/*.png.
# Needs a real display (it cannot run headless):
#   /Applications/Godot_mono.app/Contents/MacOS/Godot --path game --script res://tools/capture.gd
# With `-- --spots` it renders the street spots 56_street_spots.py checks against known ones
# instead (res://captures/spot_<id>.png), each from 10 m to its side at mid-length.
# With `-- --features` it renders the built features of res://features.json instead
# (res://captures/feature_<id>.png), each from above and to its side at its middle, and the big air
# from its start (feature_lumen_big_air_start.png).
#
# Cameras are absolute (eye, target, horizontal fov), placed and checked by
# pipeline/85_capture_points.py. Each shot also records the Terrain3D height
# under the eye, which must match the pipeline's to 0.5 m; a mismatch means the
# scene and the pipeline disagree, and the shot is reported, not trusted.
extends SceneTree

const Spots = preload("res://scripts/spots.gd")
const Features = preload("res://scripts/features.gd")
const SETTLE_FRAMES := 60  # let Terrain3D LODs, shadows and visibility ranges settle

var _scene: Node3D
var _terrain: Terrain3D
var _cam: Camera3D


func _initialize() -> void:
	var shots: Array = []
	var args := OS.get_cmdline_user_args()
	if not "--spots" in args and not "--features" in args:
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
	var report := {}
	for shot in shots:
		_place(shot)
		for i in SETTLE_FRAMES:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := get_root().get_viewport().get_texture().get_image()
		img.save_png("res://captures/" + shot.file)
		var entry := {"saved": true}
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
	quit()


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
