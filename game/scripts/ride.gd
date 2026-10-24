extends Node
## The game: pick a run, ride it against the clock.
##
## The runs are the Path3D nodes under Courses (built from the manifest by tools/build_scene.gd),
## the hand-picked ones first. A run starts with a three-second count at its start banner; the
## clock runs until the rider crosses the finish. Gate poles every 25 m mark the line, and every
## 100 m passed is a checkpoint that R (or a fall off the course, or sinking in water too slowly
## skimmed) returns to. Best times are kept in user://best_times.json, per run and, off skis, per
## rider. The menu's rider picker puts the rider on skis or a snowboard (riders/*.tres, D1); the
## pick is kept in user://rider.json.
##
## The same game runs on Seattle and on each ski area (tools/build_resort_scene.gd), whose runs
## carry their trail-map rating. Below the runs the menu lists the buses to the other maps
## (scripts/maps.gd); B at a bus stop boards too.
##
## Keys (and pad): A/D or arrows steer (left stick); W tucks, or pushes when slow (right trigger);
## S brakes (left trigger); Space jumps, held to charge (A); R back to the last checkpoint (Y);
## Esc to the runs (Start); Tab flies the free camera; P lets the autopilot ride. In the air, J/L
## spin and I/K flip (right stick), Shift grabs (right shoulder); the HUD names the tricks and how
## each landing went (rider.gd's `landed` and `crashed`).

const Course = preload("res://scripts/course.gd")
const Rider = preload("res://scripts/rider.gd")
const Autopilot = preload("res://scripts/autopilot.gd")
const ChaseCamera = preload("res://scripts/chase_camera.gd")

const COUNT_S := 3.0
const GATE_M := 25.0
const GATE_HALF_W := 5.0
const CHECKPOINT_M := 100.0
const OFF_WARN_M := 30.0
const OFF_RESET_M := 60.0
const SUNK_S := 2.0         # s in the water before the rider is back at the checkpoint
const BEST_FILE := "user://best_times.json"
const RIDER_FILE := "user://rider.json"
## The rider profiles the menu offers, in order (scripts/rider_profile.gd); the first is the default.
const PROFILE_PATHS := ["res://riders/ski.tres", "res://riders/snowboard.tres"]
## Trail-map marks in front of a ski area's runs (course.gd rating).
const RATING_MARK := {"green": "● ", "blue": "■ ", "black": "◆ ", "double": "◆◆ "}

enum State { MENU, COUNT, RIDE, DONE, FREE }

var state := State.MENU
var _before_free := State.RIDE
var courses: Array = []
var course = null
var rider: CharacterBody3D
var chase: Camera3D
var free_cam: Camera3D
var clock := 0.0
var count := 0.0
var s := 0.0                # arc length reached along the course
var checkpoint := 0.0
var best := {}
var _keys := Keys.new()
var _autopilot = null
var _terrain: Node
var _trees: Node
var _markers: Node3D
var _hud: CanvasLayer
var _menu: Control
var _menu_list: VBoxContainer
var _top: Label
var _speed: Label
var _middle: Label
var _progress: ProgressBar
var _distance: Label
var _low_y := 0.0
var _sunk_s := 0.0
var _maps: Node            # the Maps autoload (scripts/maps.gd): buses between the maps
var _title: Label
var profiles: Array = []   # the loaded PROFILE_PATHS
var profile: Resource      # the one the rider is on
var _picker: HBoxContainer
var _trick_keys: Label


class Keys:
	func drive(r, _delta: float) -> void:
		r.steer = Input.get_axis("ride_left", "ride_right")
		r.tuck = Input.is_action_pressed("ride_tuck")
		r.brake = Input.is_action_pressed("ride_brake")
		r.jump = Input.is_action_pressed("ride_jump")
		r.spin = Input.get_axis("ride_spin_left", "ride_spin_right")
		r.flip = Input.get_axis("ride_flip_back", "ride_flip_front")
		r.grab = Input.is_action_pressed("ride_grab")


func _ready() -> void:
	_setup.call_deferred()


func _setup() -> void:
	_add_actions()
	_add_trick_actions()
	var root := get_parent()
	_terrain = root.get_node_or_null("Terrain3D")
	_trees = root.get_node_or_null("TreeCollision")
	free_cam = root.get_node_or_null("Camera")
	var picked := []
	var fall_lines := []
	for p in root.get_node("Courses").get_children():
		(picked if p.get_meta("kind", "") == "hand-picked" else fall_lines).append(Course.from_path(p))
	courses = picked + fall_lines
	for path in PROFILE_PATHS:
		profiles.append(load(path))
	rider = Rider.new()
	rider.name = "Rider"
	root.add_child(rider)
	pick_rider(_load_rider_pick())
	_pause_rider(true)
	rider.visible = false
	chase = ChaseCamera.new()
	chase.name = "ChaseCamera"
	chase.rider = rider
	chase.far = free_cam.far if free_cam else 300000.0
	root.add_child(chase)
	_markers = Node3D.new()
	_markers.name = "CourseMarkers"
	root.add_child(_markers)
	_load_best()
	_build_hud()
	_build_trick_hud()
	_maps = get_node_or_null("/root/Maps")
	if _maps:
		_maps.setup(root)
	_show_menu()


func _add_actions() -> void:
	var keys := {"ride_left": [KEY_A, KEY_LEFT], "ride_right": [KEY_D, KEY_RIGHT], "ride_tuck": [KEY_W, KEY_UP],
			"ride_brake": [KEY_S, KEY_DOWN], "ride_jump": [KEY_SPACE], "ride_reset": [KEY_R],
			"ride_menu": [KEY_ESCAPE], "ride_free": [KEY_TAB], "ride_autopilot": [KEY_P]}
	var pad_buttons := {"ride_jump": JOY_BUTTON_A, "ride_reset": JOY_BUTTON_Y, "ride_menu": JOY_BUTTON_START}
	var pad_axes := {"ride_left": [JOY_AXIS_LEFT_X, -1.0], "ride_right": [JOY_AXIS_LEFT_X, 1.0],
			"ride_tuck": [JOY_AXIS_TRIGGER_RIGHT, 1.0], "ride_brake": [JOY_AXIS_TRIGGER_LEFT, 1.0]}
	for action in keys:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, 0.2)
		for k in keys[action]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(action, e)
		if pad_buttons.has(action):
			var b := InputEventJoypadButton.new()
			b.button_index = pad_buttons[action]
			InputMap.action_add_event(action, b)
		if pad_axes.has(action):
			var m := InputEventJoypadMotion.new()
			m.axis = pad_axes[action][0]
			m.axis_value = pad_axes[action][1]
			InputMap.action_add_event(action, m)


func _unhandled_input(event: InputEvent) -> void:
	if state == State.MENU:
		if event is InputEventKey and event.pressed and not event.echo:
			var i: int = 9 if event.physical_keycode == KEY_0 else event.physical_keycode - KEY_1  # 1-9, then 0
			if i >= 0 and i < mini(10, courses.size()):
				_start(courses[i])
		return
	if event.is_action_pressed("ride_menu"):
		_show_menu()
	elif event.is_action_pressed("ride_free"):
		_toggle_free()
	elif state == State.FREE:
		return
	elif event.is_action_pressed("ride_reset") and state == State.RIDE:
		_respawn(checkpoint)
	elif event.is_action_pressed("ride_autopilot") and state == State.RIDE:
		_autopilot = null if _autopilot else Autopilot.new(course)
		if _autopilot:
			_autopilot.s = s
		rider.driver = _autopilot if _autopilot else _keys
	elif event is InputEventKey and event.pressed and event.physical_keycode == KEY_ENTER and state == State.DONE:
		_start(course)


func _physics_process(delta: float) -> void:
	match state:
		State.COUNT:
			count -= delta
			_middle.text = str(ceili(count)) if count > 0.0 else "GO"
			if count <= 0.0:
				state = State.RIDE
				clock = 0.0
				rider.driver = _keys
				_pause_rider(false)
		State.RIDE, State.DONE:
			_follow(delta)
	if state in [State.COUNT, State.RIDE, State.DONE]:
		_update_hud()


func _follow(delta: float) -> void:
	var at: Dictionary = course.locate(rider.global_position, s)
	s = at.s
	if state == State.RIDE:
		clock += delta
		checkpoint = maxf(checkpoint, floorf(s / CHECKPOINT_M) * CHECKPOINT_M)
		if s >= course.length - 3.0:
			_finish()
			return
		if rider.sunk:
			_sunk_s += delta
			_middle.text = "Sunk: too slow to skim"
			if _sunk_s > SUNK_S:
				_respawn(checkpoint)
			return
		if at.dist > OFF_RESET_M or rider.global_position.y < _low_y - 30.0:
			_respawn(checkpoint)
			return
		_middle.text = "Off the course: R to go back" if at.dist > OFF_WARN_M else ""


func _start(c) -> void:
	course = c
	_menu.visible = false
	if free_cam:
		free_cam.set_process(false)  # its WASD would fly it about under the steering keys
	_hud.get_node("Riding").visible = true
	_low_y = INF
	for p in course.points:
		_low_y = minf(_low_y, p.y)
	_build_markers()
	rider.visible = true
	_autopilot = null
	rider.driver = null
	checkpoint = 0.0
	clock = 0.0
	_respawn(0.0)
	_pause_rider(true)
	state = State.COUNT
	count = COUNT_S


## Put the rider on the line at arc length at, pointing along it, and the cameras and colliders with it.
func _respawn(at: float) -> void:
	var p: Vector3 = course.point_at(at)
	rider.place(p + Vector3.DOWN * 0.85, course.direction_at(at + 3.0))  # course points sit 1 m over the snow
	s = at
	_sunk_s = 0.0
	_middle.text = ""
	if _autopilot:
		_autopilot.s = at
	chase.make_current()
	chase.snap()
	if _terrain:
		_terrain.set_camera(chase)
	if _trees:
		_trees.target = rider
		_trees.fill_now()


func _finish() -> void:
	state = State.DONE
	rider.driver = null
	rider.steer = 0.0
	rider.tuck = false
	rider.brake = true
	var prev: float = best.get(_best_key(course), INF)
	if clock < prev:
		best[_best_key(course)] = clock
		_save_best()
	_middle.text = "%s\n%s%s\nEnter: again   Esc: runs" % [course.name, _time(clock),
			"   best!" if clock < prev else "   best %s" % _time(prev)]


func _toggle_free() -> void:
	if state == State.FREE:
		state = _before_free
		_pause_rider(state == State.COUNT)
		chase.make_current()
		if _terrain:
			_terrain.set_camera(chase)
		free_cam.set_process(false)
		_hud.get_node("Riding").visible = true
		return
	_before_free = state
	state = State.FREE
	_pause_rider(true)
	free_cam.global_transform = chase.global_transform
	free_cam.set_process(true)
	free_cam.make_current()
	if _terrain:
		_terrain.set_camera(free_cam)
	_hud.get_node("Riding").visible = false


func _show_menu() -> void:
	state = State.MENU
	_pause_rider(true)
	if rider:
		rider.visible = false
	for c in _markers.get_children():
		c.queue_free()
	if free_cam:
		free_cam.set_process(true)
		free_cam.make_current()
		if _terrain:
			_terrain.set_camera(free_cam)
	if _trees:
		_trees.target = null
	_hud.get_node("Riding").visible = false
	_menu.visible = true
	_fill_runs()
	if _menu_list.get_child_count() > 0:
		(_menu_list.get_child(0) as Button).grab_focus.call_deferred()


## The run buttons, with the best time on the rider picked, then the buses.
func _fill_runs() -> void:
	for b in _menu_list.get_children():
		_menu_list.remove_child(b)  # out of the list now, so the new buttons keep their names
		b.queue_free()
	for i in courses.size():
		var c = courses[i]
		var b := Button.new()
		var key := "%d  " % ((i + 1) % 10) if i < 10 else "    "
		var bt: float = best.get(_best_key(c), INF)
		b.text = "%s%s%s   %.0f m drop, %.1f km%s" % [key, RATING_MARK.get(c.rating, ""), c.name,
				c.points[0].y - c.points[-1].y, c.length / 1000.0, "   best %s" % _time(bt) if bt < INF else ""]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 16 if c.kind == "fall line" or c.kind == "" else 22)
		b.pressed.connect(_start.bind(c))
		_menu_list.add_child(b)
	if _maps:
		var where: String = get_parent().get_meta("title", "Seattle")
		_title.text = "Skiattle: %s: pick a run" % where
		for r in _maps.departures():
			var b := Button.new()
			b.name = "Bus_%s" % r.key
			b.text = "Bus to %s\n    %s" % [r.title, _maps.describe(r)]
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.add_theme_font_size_override("font_size", 18)
			b.pressed.connect(_maps.board.bind(r))
			_menu_list.add_child(b)


## Put the rider on the profile of that kind ("ski", "snowboard"), remember it, and show that
## rider's best times and grab names. An unknown kind picks the first profile.
func pick_rider(kind: String) -> void:
	profile = profiles[0]
	for p in profiles:
		if p.kind == kind:
			profile = p
	rider.profile = profile
	_save_rider_pick()
	if _picker:
		for b in _picker.get_children():
			if b is Button:
				b.set_pressed_no_signal(b.name == "Rider_%s" % profile.kind)
	if _trick_keys:
		_trick_keys.text = "In the air: J/L spin   I/K flip   Shift grab (+W %s, +S %s, else %s)" % [
				profile.grab_tuck.to_lower(), profile.grab_brake.to_lower(), profile.grab_plain.to_lower()]
	if state == State.MENU and _menu_list:
		_fill_runs()


## Best times are kept by run name on skis, as before D1, and by run and rider otherwise.
func _best_key(c) -> String:
	return c.name if profile == profiles[0] else "%s [%s]" % [c.name, profile.name]


func _load_rider_pick() -> String:
	if FileAccess.file_exists(RIDER_FILE):
		var d = JSON.parse_string(FileAccess.get_file_as_string(RIDER_FILE))
		if d is Dictionary and d.get("kind") is String:
			return d.kind
	return profiles[0].kind


func _save_rider_pick() -> void:
	var f := FileAccess.open(RIDER_FILE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"kind": profile.kind}))


func _pause_rider(paused: bool) -> void:
	if rider:
		rider.set_physics_process(not paused)


func _update_hud() -> void:
	_top.text = "%s   %s" % [course.name, _time(clock)]
	_speed.text = "%d km/h" % roundi(rider.velocity.length() * 3.6)
	_progress.value = 100.0 * s / course.length
	_distance.text = "%.2f / %.2f km%s" % [s / 1000.0, course.length / 1000.0, "   autopilot" if _autopilot else ""]
	_update_trick_hud()


static func _time(t: float) -> String:
	if t == INF:
		return "-"
	return "%d:%05.2f" % [int(t / 60.0), fmod(t, 60.0)]


func _load_best() -> void:
	if FileAccess.file_exists(BEST_FILE):
		var d = JSON.parse_string(FileAccess.get_file_as_string(BEST_FILE))
		if d is Dictionary:
			best = d


func _save_best() -> void:
	var f := FileAccess.open(BEST_FILE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(best))


## Gate poles in pairs every GATE_M either side of the line, red and blue by turns, and banners
## over the start and the finish.
func _build_markers() -> void:
	for c in _markers.get_children():
		c.queue_free()
	var pole := CylinderMesh.new()
	pole.top_radius = 0.05
	pole.bottom_radius = 0.05
	pole.height = 2.6
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = pole
	var n := int(course.length / GATE_M)
	mm.instance_count = 2 * n
	for i in n:
		var t := (i + 0.5) * GATE_M
		var p: Vector3 = course.point_at(t) + Vector3.DOWN * 1.0  # on the snow
		var side: Vector3 = course.direction_at(t).cross(Vector3.UP)
		var col := Color(0.85, 0.1, 0.1) if i % 2 == 0 else Color(0.1, 0.25, 0.85)
		for k in 2:
			var q := p + side * GATE_HALF_W * (1.0 if k == 0 else -1.0) + Vector3.UP * 0.5
			mm.set_instance_transform(2 * i + k, Transform3D(Basis.IDENTITY, q))
			mm.set_instance_color(2 * i + k, col)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	_markers.add_child(mmi)
	_banner(0.0, "START", Color(0.1, 0.6, 0.2))
	_banner(course.length, "FINISH", Color(0.85, 0.1, 0.1))


func _banner(at: float, text: String, col: Color) -> void:
	var p: Vector3 = course.point_at(at) + Vector3.DOWN * 1.0
	var d: Vector3 = course.direction_at(clampf(at, 3.0, course.length - 3.0))
	var b := Node3D.new()
	b.position = p
	b.basis = Basis.looking_at(d, Vector3.UP)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	for x in [-GATE_HALF_W, GATE_HALF_W]:
		var post := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.12
		cyl.bottom_radius = 0.12
		cyl.height = 4.5
		post.mesh = cyl
		post.material_override = mat
		post.position = Vector3(x, 2.0, 0.0)
		b.add_child(post)
	var bar := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(2.0 * GATE_HALF_W + 0.4, 0.9, 0.15)
	bar.mesh = box
	bar.material_override = mat
	bar.position = Vector3(0.0, 3.8, 0.0)
	b.add_child(bar)
	for sgn in [1.0, -1.0]:  # readable from both sides
		var l := Label3D.new()
		l.text = text
		l.font_size = 96
		l.pixel_size = 0.006
		l.position = Vector3(0.0, 3.8, 0.09 * sgn)
		l.rotation.y = 0.0 if sgn > 0.0 else PI
		b.add_child(l)
	_markers.add_child(b)


func _build_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.name = "HUD"
	add_child(_hud)
	var riding := Control.new()
	riding.name = "Riding"
	riding.set_anchors_preset(Control.PRESET_FULL_RECT)
	riding.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(riding)
	_top = _label(riding, 30, Vector2(24, 16))
	_speed = _label(riding, 44, Vector2(0, 12))
	_speed.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed.offset_left = -320
	_speed.offset_right = -24
	_middle = _label(riding, 48, Vector2.ZERO)
	_middle.set_anchors_preset(Control.PRESET_CENTER)
	_middle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_middle.offset_left = -600
	_middle.offset_right = 600
	_middle.offset_top = -160
	_progress = ProgressBar.new()
	_progress.show_percentage = false
	_progress.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_progress.offset_left = -400
	_progress.offset_right = 400
	_progress.offset_top = -56
	_progress.offset_bottom = -40
	riding.add_child(_progress)
	_distance = _label(riding, 22, Vector2.ZERO)
	_distance.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_distance.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_distance.offset_left = -400
	_distance.offset_right = 400
	_distance.offset_top = -96
	_distance.offset_bottom = -60
	var keys := _label(riding, 16, Vector2.ZERO)
	keys.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	keys.offset_top = -40
	keys.offset_left = 24
	keys.text = "A/D steer   W tuck/push   S brake   Space jump   R checkpoint   P autopilot   Tab free camera   Esc runs"

	_menu = PanelContainer.new()
	_menu.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_menu.offset_left = 40
	_menu.offset_top = -380
	_menu.offset_bottom = 380
	_hud.add_child(_menu)
	var box := VBoxContainer.new()
	_menu.add_child(box)
	_title = Label.new()
	_title.text = "Skiattle: pick a run"
	_title.add_theme_font_size_override("font_size", 34)
	box.add_child(_title)
	_build_picker(box)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(760, 640)
	box.add_child(scroll)
	_menu_list = VBoxContainer.new()
	_menu_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_menu_list)
	var help := Label.new()
	help.text = "1-9 or click to ride.   Right mouse looks, WASD/QE flies, Shift is faster."
	box.add_child(help)
	_add_settings_entry(box)


## The rider picker over the runs: one toggle per profile (Rider_ski, Rider_snowboard), the one the
## rider is on pressed.
func _build_picker(box: VBoxContainer) -> void:
	_picker = HBoxContainer.new()
	_picker.name = "RiderPicker"
	var l := Label.new()
	l.text = "Ride on:  "
	l.add_theme_font_size_override("font_size", 20)
	_picker.add_child(l)
	var group := ButtonGroup.new()
	for p in profiles:
		var b := Button.new()
		b.name = "Rider_%s" % p.kind
		b.text = p.name
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = p == profile
		b.add_theme_font_size_override("font_size", 20)
		b.pressed.connect(pick_rider.bind(p.kind))
		_picker.add_child(b)
	box.add_child(_picker)


## A Settings button under the runs, opening the graphics settings (scripts/settings.gd, the Settings
## autoload) in place of the run picker.
func _add_settings_entry(box: VBoxContainer) -> void:
	var settings := get_node_or_null("/root/Settings")
	if settings == null:
		return
	var screen: Control = settings.make_screen()
	_hud.add_child(screen)
	var b := Button.new()
	b.name = "SettingsButton"
	b.text = "Settings: graphics"
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(func() -> void:
		_menu.visible = false
		screen.open())
	screen.closed.connect(func() -> void:
		_menu.visible = state == State.MENU
		b.grab_focus())
	box.add_child(b)


func _label(parent: Control, size: int, pos: Vector2) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", maxi(4, size / 6))
	l.position = pos
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## The trick keys: J/L spin, I/K flip forward and back, Shift grabs (with W the tips, with S the
## tails); on a pad the right stick and the right shoulder.
func _add_trick_actions() -> void:
	var keys := {"ride_spin_left": KEY_J, "ride_spin_right": KEY_L, "ride_flip_front": KEY_I,
			"ride_flip_back": KEY_K, "ride_grab": KEY_SHIFT}
	var pad_axes := {"ride_spin_left": [JOY_AXIS_RIGHT_X, -1.0], "ride_spin_right": [JOY_AXIS_RIGHT_X, 1.0],
			"ride_flip_front": [JOY_AXIS_RIGHT_Y, -1.0], "ride_flip_back": [JOY_AXIS_RIGHT_Y, 1.0]}
	for action in keys:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, 0.2)
		var e := InputEventKey.new()
		e.physical_keycode = keys[action]
		InputMap.action_add_event(action, e)
		if pad_axes.has(action):
			var m := InputEventJoypadMotion.new()
			m.axis = pad_axes[action][0]
			m.axis_value = pad_axes[action][1]
			InputMap.action_add_event(action, m)
		else:
			var b := InputEventJoypadButton.new()
			b.button_index = JOY_BUTTON_RIGHT_SHOULDER
			InputMap.action_add_event(action, b)


var _trick: Label
var _trick_text := ""
var _trick_until := 0         # physics frame the landing line shows until


## One line under the clock: the tricks while in the air, then for a moment how the landing went.
func _build_trick_hud() -> void:
	var riding: Control = _hud.get_node("Riding")
	_trick = _label(riding, 28, Vector2.ZERO)
	_trick.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_trick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_trick.offset_left = -500
	_trick.offset_right = 500
	_trick.offset_top = 64
	_trick_keys = _label(riding, 16, Vector2.ZERO)
	_trick_keys.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_trick_keys.offset_top = -62
	_trick_keys.offset_left = 24
	_trick_keys.text = "In the air: J/L spin   I/K flip   Shift grab (+W %s, +S %s, else %s)" % [
			profile.grab_tuck.to_lower(), profile.grab_brake.to_lower(), profile.grab_plain.to_lower()]
	rider.landed.connect(_on_landed)
	rider.crashed.connect(_on_crashed)


func _update_trick_hud() -> void:
	var names: Array = rider.air_tricks()
	if not names.is_empty():
		_trick.text = " + ".join(PackedStringArray(names))
	else:
		_trick.text = _trick_text if Engine.get_physics_frames() < _trick_until else ""


func _on_landed(l: Dictionary) -> void:
	if l.result == "clean" and l.tricks.is_empty():
		return
	var what: String = {"clean": "Landed", "hard": "Hard landing", "crash": "Crashed"}[l.result]
	var tricks := ": " + " + ".join(PackedStringArray(l.tricks)) if not l.tricks.is_empty() else ""
	var why: String = {"tilted": ", not upright", "sideways": ", sideways", "efh": ", too hard"}.get(l.why, "")
	_trick_text = "%s%s   EFH %.1f m%s" % [what, tricks, l.efh, why]
	_trick_until = Engine.get_physics_frames() + int(2.5 * Engine.physics_ticks_per_second)


func _on_crashed(c: Dictionary) -> void:
	if c.why == "wall":
		_trick_text = "Crashed into a wall at %d km/h" % roundi(c.into * 3.6)
		_trick_until = Engine.get_physics_frames() + int(2.5 * Engine.physics_ticks_per_second)
