extends Node3D
## The secret buildings (res://secrets.json, written by pipeline/secret_library.py): each one's inside, its
## doors, the hole its lowest floor needs in the terrain, an elevator, and the run that opens once it is found.
##
## Attached by the map's root when it loads (seattle.gd, attach()), so a built scene needs no rebuild: the glb
## and the json are all there is. A map without the glb, built before them, has no secrets.
## A door is a pane of the wall's own glass with no collision, so nothing shows it. It slides away (hides) as
## someone comes near, and stays open once it has been found. Riding in through either door is the find: it is
## saved like a best time (save_path), and found_courses() then offers the building's run.
## The elevator takes whoever rides into its car, up the shaft, and lets them out at the top.
## A rider reaches the library on a free-ride, 420 m from any run's line; the free camera can find it too.

signal found(id: String)

const Course = preload("res://scripts/course.gd")

const DATA := "res://secrets.json"
const SAVE_FILE := "secrets.json"
const NODE := "Secrets"
const FIND_R := 2.6        # m round the point just inside a door that counts as through it
const OPEN_M := 9.0        # m from a door that slides it open
const LIFT_R := 2.2        # m from the middle of the car, on its floor: the doorway
const LIFT_Y := 1.0        # m over its floor that counts as on it
const LIFT_SETTLE_S := 0.6 # s to stand the rider in the middle before it goes up
const LEAVE_MS := 1.0      # m/s the rider is let out at
const INSIDE_M := 150.0    # m within which the inside is drawn and lit
const TOAST_S := 6.0       # s the find stays on the screen
const LAMP_RANGE := 26.0
const LAMP_ENERGY := 1.4

## Where the finds are kept: Ride.save_dir's setter moves it with the player's other files.
static var save_path := "user://secrets.json"

## Set by the ride (ride.gd) or a test. Without one the camera can still find a door.
var rider: CharacterBody3D
## Set by the ride while it stands still (its free camera, its count): the elevator waits with it, or the top
## of the shaft would let the rider ride on with the clock stopped.
var paused := false
var buildings: Array = []
var finds := {}            # id -> {"unix": seconds}
var _inside := {}          # id -> the glb's node
var _lamps := {}           # id -> Node3D of its lamps
var _doors := []           # [{"pane", "at": Vector3, "find": Vector3, "id"}]
var _lifts := []           # [{"car", "at", "top", "exit", "speed", "id"}]
var _carry := {}           # the ride up in progress: {lift, t, from, y}
var _toast: Label
var _toast_s := 0.0


## Add the map's secrets to its root, and return them; null when the map has none built yet.
static func attach(root: Node3D) -> Node3D:
	if not FileAccess.file_exists(DATA):
		return null
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	var usable := []
	for b in d.buildings:
		if ResourceLoader.exists(b.glb):
			usable.append(b)
	if usable.is_empty():
		return null
	var s: Node3D = load("res://scripts/secrets.gd").new()
	s.name = NODE
	s.buildings = usable
	root.add_child(s)
	return s


func _ready() -> void:
	_load()
	var painted := StandardMaterial3D.new()  # as seattle.gd's: vertex colours are sRGB albedo
	painted.vertex_color_use_as_albedo = true
	painted.vertex_color_is_srgb = true
	painted.roughness = 0.85
	var terrain: Node = get_parent().get_node_or_null("Terrain3D")
	for b in buildings:
		var inside: Node3D = load(b.glb).instantiate()
		inside.name = String(b.id)
		add_child(inside)
		_inside[b.id] = inside
		for mi: MeshInstance3D in inside.find_children("*", "MeshInstance3D", true, false):
			mi.material_override = painted
			if not mi.name.begins_with("door_"):  # a door is part of the wall from anywhere
				mi.visibility_range_end = INSIDE_M
		for door in b.doors:
			var pane: Node = inside.find_child(door.node, true, false)
			_doors.append({"pane": pane, "at": _v(door.at), "find": _v(door.find), "id": b.id})
		_lifts.append({"car": inside.find_child(b.lift.node, true, false), "at": _v(b.lift.at), "top": _v(b.lift.top),
				"exit": _v(b.lift.exit), "speed": float(b.lift.speed_ms), "id": b.id})
		_build_lamps(b)
		_build_sign(b, inside)
		if terrain:
			_cut_terrain(terrain, b.holes)
		if is_found(b.id):
			_mark(b.id)
	_build_toast()


func is_found(id: String) -> bool:
	return finds.has(id)


## The runs of the buildings found so far, as courses for the run menu.
func found_courses() -> Array:
	var out := []
	for b in buildings:
		if is_found(b.id):
			out.append(course_of(b))
	return out


## A building's run, found or not.
func course_of(b: Dictionary):
	var c = Course.new()
	c.name = b.run
	c.kind = "secret"
	for q in b.line:
		c.points.append(_v(q))
	c._measure()
	return c


## Whether someone is on the way up.
func lifting() -> bool:
	return not _carry.is_empty()


func _physics_process(delta: float) -> void:
	_toast_s = maxf(_toast_s - delta, 0.0)
	if _toast:
		_toast.visible = _toast_s > 0.0
	var who := _who()
	if not _carry.is_empty():
		_ride_up(delta)
	if who == null:
		return
	var at := who.global_position
	for d in _doors:
		if d.pane:
			d.pane.visible = not is_found(d.id) and at.distance_to(d.at) > OPEN_M
		if not is_found(d.id) and at.distance_to(d.find) < FIND_R:
			_find(d.id)
	for id in _lamps:
		_lamps[id].visible = at.distance_to(_lamps[id].position) < INSIDE_M
	if rider and rider.visible and _carry.is_empty() and rider.is_physics_processing():
		for l in _lifts:
			var p: Vector3 = rider.global_position - l.at
			if Vector2(p.x, p.z).length() < LIFT_R and absf(p.y) < LIFT_Y:
				_step_in(l)


## The rider if it is out and riding, else the camera (Maps does much the same for a bus stop).
func _who() -> Node3D:
	if rider and rider.visible and (rider.is_physics_processing() or lifting()):
		return rider
	return get_viewport().get_camera_3d()


func _find(id: String) -> void:
	finds[id] = {"unix": int(Time.get_unix_time_from_system())}
	_save()
	_mark(id)
	var name_of := id
	for b in buildings:
		if b.id == id:
			name_of = b.name
	if _toast:
		_toast.text = "You found the %s\nIt is on the run list now" % name_of
		_toast_s = TOAST_S
	found.emit(id)


## A found building's door stands open, with its name over it.
func _mark(id: String) -> void:
	for d in _doors:
		if d.id == id and d.pane:
			d.pane.visible = false
	var sign_node: Node = _inside[id].get_node_or_null("Sign")
	if sign_node:
		sign_node.visible = true


# --- The elevator ---

func _step_in(l: Dictionary) -> void:
	_carry = {"lift": l, "t": 0.0, "from": rider.global_position, "y": l.at.y, "at": rider.global_position}
	rider.velocity = Vector3.ZERO
	rider.set_physics_process(false)


## Stand the rider in the car, take it up, let it out. A rider that R or the menu has moved has gone from the car.
func _ride_up(delta: float) -> void:
	var l: Dictionary = _carry.lift
	if not rider.visible or rider.global_position.distance_to(_carry.at) > 0.5:
		var moved: bool = rider.visible
		_set_car(l, l.at.y)
		_carry = {}
		if moved and not paused:
			rider.set_physics_process(true)
		return
	rider.set_physics_process(false)  # the end of a pause turns it on, and it would fall out of the car
	if paused:
		return
	_carry.t += delta
	var settle: float = clampf(_carry.t / LIFT_SETTLE_S, 0.0, 1.0)
	if _carry.t > LIFT_SETTLE_S:
		_carry.y = minf(_carry.y + l.speed * delta, l.top.y)
	var p: Vector3 = _carry.from.lerp(l.at, settle)
	p.y = _carry.y + 0.02
	rider.global_position = p
	_carry.at = p
	rider.velocity = Vector3.ZERO
	_set_car(l, _carry.y)
	if _carry.y >= l.top.y:
		rider.heading = l.exit
		rider.velocity = l.exit * LEAVE_MS
		rider.set_physics_process(true)
		_carry = {}


func _set_car(l: Dictionary, y: float) -> void:
	if l.car:
		l.car.position.y = y - l.at.y


# --- Building it ---

func _cut_terrain(terrain: Node, holes: Array) -> void:
	for h in holes:
		terrain.data.set_control_hole(Vector3(h[0], 0.0, h[1]), true)
	terrain.data.update_maps(Terrain3DRegion.TYPE_CONTROL, false, false)
	terrain.collision.build()


func _build_lamps(b: Dictionary) -> void:
	var lamps := Node3D.new()
	lamps.name = "%s_lamps" % b.id
	var mid := Vector3.ZERO
	for q in b.lamps:
		mid += _v(q)
	mid /= float(b.lamps.size())
	lamps.position = mid
	add_child(lamps)
	for q in b.lamps:
		var o := OmniLight3D.new()
		o.position = _v(q) - mid
		o.omni_range = LAMP_RANGE
		o.light_energy = LAMP_ENERGY
		o.shadow_enabled = false
		lamps.add_child(o)
	lamps.visible = false
	_lamps[b.id] = lamps


func _build_sign(b: Dictionary, inside: Node3D) -> void:
	var l := Label3D.new()
	l.name = "Sign"
	l.text = b.name
	l.font_size = 96
	l.pixel_size = 0.006
	l.position = _v(b.sign.at)
	var out := _v(b.sign.facing)
	l.rotation.y = atan2(out.x, out.z)
	l.visible = false
	inside.add_child(l)


func _build_toast() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_toast = Label.new()
	_toast.anchor_left = 0.5
	_toast.anchor_right = 0.5
	_toast.anchor_top = 0.18
	_toast.anchor_bottom = 0.18
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_size_override("font_size", 34)
	_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast.add_theme_constant_override("outline_size", 6)
	_toast.visible = false
	layer.add_child(_toast)


func _load() -> void:
	if FileAccess.file_exists(save_path):
		var d = JSON.parse_string(FileAccess.get_file_as_string(save_path))
		if d is Dictionary and d.get("found") is Dictionary:
			finds = d.found


func _save() -> void:
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"found": finds}))


static func _v(q: Array) -> Vector3:
	return Vector3(q[0], q[1], q[2])
