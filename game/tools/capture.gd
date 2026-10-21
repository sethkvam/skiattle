# Renders the views in res://captures.json to res://captures/*.png.
# Needs a real display (it cannot run headless):
#   /Applications/Godot_mono.app/Contents/MacOS/Godot --path game --script res://tools/capture.gd
extends SceneTree

const SETTLE_FRAMES := 45  # let Terrain3D LODs, shadows and visibility ranges settle

var _shots: Array
var _scene: Node3D
var _terrain: Terrain3D
var _cam: Camera3D


func _initialize() -> void:
	_shots = JSON.parse_string(FileAccess.get_file_as_string("res://captures.json"))
	_scene = load("res://seattle.tscn").instantiate()
	get_root().add_child(_scene)
	_terrain = _scene.get_node("Terrain3D")
	_cam = _scene.get_node("Camera")
	_cam.set_script(null)  # no fly controls while capturing
	_cam.make_current()
	_terrain.set_camera(_cam)
	DirAccess.make_dir_recursive_absolute("res://captures")
	for shot in _shots:
		_place(shot)
		for i in SETTLE_FRAMES:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := get_root().get_viewport().get_texture().get_image()
		img.save_png("res://captures/" + shot.file)
		print("saved ", shot.file)
	quit()


func _ground(x: float, z: float) -> float:
	var h := _terrain.data.get_height(Vector3(x, 0, z))
	return 0.0 if is_nan(h) else h


func _place(shot: Dictionary) -> void:
	if shot.has("ortho_center"):
		var c: Array = shot.ortho_center
		_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		_cam.size = shot.ortho_size
		_cam.position = Vector3(c[0], 3000, c[1])
		_cam.rotation_degrees = Vector3(-90, 0, 0)  # straight down, north up
		return
	_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	_cam.fov = shot.fov
	var e: Array = shot.eye
	var t: Array = shot.target
	var eye := Vector3(e[0], _ground(e[0], e[1]) + shot.eye_up, e[1])
	var target := Vector3(t[0], _ground(t[0], t[1]) + shot.target_up, t[1])
	_cam.look_at_from_position(eye, target)
