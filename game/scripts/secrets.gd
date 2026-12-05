extends Node3D
## The secret buildings (res://secrets.json, written by pipeline/secret_library.py, secret_suzzallo.py,
## secret_underground.py and secret_needle.py): each one's inside, its doors, the hole its lowest floor needs in the terrain
## and the terrain it holds down, its elevators if it has any, and the run that opens once it is found.
##
## Attached by the map's root when it loads (seattle.gd, attach()), so a built scene needs no rebuild: the glb
## and the json are all there is. A map without the glb, built before them, has no secrets.
## A door is a pane of the wall's own glass with no collision, so nothing shows it. It slides away (hides) as
## someone comes near, and stays open once it has been found. Riding in through either door is the find: it is
## saved like a best time (save_path), and found_courses() then offers the building's run.
## An elevator takes whoever rides into its car where it is boarded, along the shaft, and lets them out at its other end;
## the empty car then goes back. The library's and Suzzallo's go up from a lobby; the Space Needle has two, one up its core
## to the observation deck and one down from it.
## A rider reaches the library on a free-ride, 420 m from any run's line, and Suzzallo's portals up the steps from the Red
## Square run; the free camera can find either too. The Seattle Underground's doors are two openings in First Avenue's
## sidewalk, each under a pane of the street's own snow; the one on James Street is 29 m off the First Hill run's line, by
## its finish, so a rider on that run can get to it. The Space Needle's door is its up car's landing door at the foot of
## the core, 124 m from the Queen Anne run's finish: a free-ride's.

signal found(id: String)

const Course = preload("res://scripts/course.gd")
const WholeFile = preload("res://scripts/whole_file.gd")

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
## What holds the rider still, set with it: ride.gd, or a test standing in for it. Its holds are the one switch for the
## rider's physics, which is on only with none held (task I6). An elevator takes the lift's hold
## (hold_rider(Hold.LIFT, true)) while it carries the rider and lets it go at the shaft's end, and its ride waits while
## any other is held (held_besides(Hold.LIFT): the free camera, the count), or the shaft's end would let the rider
## ride on with the clock stopped. A rider steps in only with none held: out and riding.
var holds: Object
var buildings: Array = []
var finds := {}            # id -> {"unix": seconds}
var _inside := {}          # id -> the glb's node
var _lamps := {}           # id -> Node3D of its lamps
var _doors := []           # [{"pane", "at": Vector3, "find": Vector3, "id"}]
var _lifts := []           # [{"car", "at", "to", "exit", "speed", "id", "y"}]: boarded at, lets out at to, y where its car stands
var _carry := {}           # the ride in progress: {lift, t, from, y, at}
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
			# A door is part of the wall from anywhere, and what stands outside (Suzzallo's chute) is part of the street.
			if not (mi.name.begins_with("door_") or mi.name.begins_with("outside_")):
				mi.visibility_range_end = INSIDE_M
		for door in b.doors:
			var pane: Node = inside.find_child(door.node, true, false)
			_doors.append({"pane": pane, "at": _v(door.at), "find": _v(door.find), "id": b.id})
		for l in lifts_of(b):  # the Seattle Underground has none: a ramp takes the rider down and one back up
			_lifts.append({"car": inside.find_child(l.node, true, false), "at": _v(l.at), "to": _v(l.get("to", l.get("top"))),
					"exit": _v(l.exit), "speed": float(l.speed_ms), "id": b.id, "y": _v(l.at).y})
		_build_lamps(b)
		_build_sign(b, inside)
		if terrain:
			_cut_terrain(terrain, b.holes, b.get("lowered", []))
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


## A building's elevators, from the json: "lifts", each boarded at "at" and letting out at "to" (the Space Needle's two),
## or one "lift" that goes up to "top" (the library's and Suzzallo's).
static func lifts_of(b: Dictionary) -> Array:
	return b.get("lifts", [b.lift] if b.has("lift") else [])


## Whether someone is in an elevator, going up or down.
func lifting() -> bool:
	return not _carry.is_empty()


func _physics_process(delta: float) -> void:
	_toast_s = maxf(_toast_s - delta, 0.0)
	if _toast:
		_toast.visible = _toast_s > 0.0
	var who := _who()
	if not _carry.is_empty():
		_ride(delta)
	_send_back(delta)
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
	if _carry.is_empty() and _riding():
		for l in _lifts:
			var p: Vector3 = rider.global_position - l.at
			if Vector2(p.x, p.z).length() < LIFT_R and absf(p.y) < LIFT_Y:
				_step_in(l)


## The rider if it is out and riding, or in an elevator, else the camera (Maps does much the same for a bus stop).
func _who() -> Node3D:
	if (lifting() and rider.visible) or _riding():
		return rider
	return get_viewport().get_camera_3d()


## Whether the rider is out and riding: shown, and nothing holding it besides the lift's own hold.
func _riding() -> bool:
	return rider != null and holds != null and rider.visible and not holds.held_besides(holds.Hold.LIFT)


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
	holds.hold_rider(holds.Hold.LIFT, true)


## Stand the rider in the car, take it along the shaft, up or down, and let it out at the end. A rider that R or the
## menu has moved has gone from the car. The lift's hold keeps the rider still the whole way, whatever else the ride holds
## and lets go meanwhile. A rider in before the empty car is back waits where it stepped in, at the door, till the car
## stands where it is boarded, rather than riding on into the open shaft.
func _ride(delta: float) -> void:
	var l: Dictionary = _carry.lift
	if not rider.visible or rider.global_position.distance_to(_carry.at) > 0.5:
		_let_go()
		return
	if holds.held_besides(holds.Hold.LIFT):
		return
	if _carry.t == 0.0 and l.y != l.at.y:  # _send_back() brings the car first
		return
	_carry.t += delta
	var settle: float = clampf(_carry.t / LIFT_SETTLE_S, 0.0, 1.0)
	if _carry.t > LIFT_SETTLE_S:
		_carry.y = move_toward(_carry.y, l.to.y, l.speed * delta)
	var p: Vector3 = _carry.from.lerp(l.at, settle)
	p.y = _carry.y + 0.02
	rider.global_position = p
	_carry.at = p
	rider.velocity = Vector3.ZERO
	_set_car(l, _carry.y)
	if _carry.y == l.to.y:
		rider.heading = l.exit
		rider.velocity = l.exit * LEAVE_MS
		_let_go()


## The rider off, at the shaft's end or moved out by R or the menu: the lift's hold let go, and the car free to go back.
func _let_go() -> void:
	_carry = {}
	holds.hold_rider(holds.Hold.LIFT, false)


## A car not taking anyone goes back to where it is boarded at its riding speed (the library's down to its lobby, the
## Needle's down car up to the deck), so the next rider steps into it there rather than into an empty shaft (the owner's
## call of 2026-11-08); one who comes sooner waits for it at the door (_ride()). Nothing in it is held with the ride, so
## it goes back whatever holds the ride; only the tree's pause stops it.
func _send_back(delta: float) -> void:
	for l in _lifts:
		if l.y != l.at.y and not (lifting() and is_same(_carry.lift, l) and _carry.t > 0.0):
			_set_car(l, move_toward(l.y, l.at.y, l.speed * delta))


func _set_car(l: Dictionary, y: float) -> void:
	l.y = y
	if l.car:
		l.car.position.y = y - l.at.y


# --- Building it ---

## Cuts a building's holes in the terrain and holds the vertices under its floors down ([x, z, y]: no higher than y,
## secret_library.terrain_lowered), sends the regions it changed to the renderer, then rebuilds the collision once.
## Terrain3D (1.0.2) builds its texture arrays when its data loads, before this runs, and update_maps(type, false, false)
## then re-sends only the regions marked edited, which set_height and set_control_hole don't mark: unmarked, the collision
## had the cut and the drawn terrain didn't, so a display showed the hill's snow inside the library (task E3).
func _cut_terrain(terrain: Node, holes: Array, lowered: Array = []) -> void:
	if holes.is_empty() and lowered.is_empty():  # the Space Needle's: its landings stand on the snow
		return
	var regions := {}
	for v in lowered:
		var p := Vector3(v[0], 0.0, v[1])
		regions[terrain.data.get_region_location(p)] = true
		if terrain.data.get_pixel(Terrain3DRegion.TYPE_HEIGHT, p).r > float(v[2]):
			terrain.data.set_height(p, float(v[2]))
	for h in holes:
		var p := Vector3(h[0], 0.0, h[1])
		regions[terrain.data.get_region_location(p)] = true
		terrain.data.set_control_hole(p, true)
	for loc: Vector2i in regions:
		terrain.data.get_region(loc).edited = true
	if not lowered.is_empty():
		terrain.data.update_maps(Terrain3DRegion.TYPE_HEIGHT, false, false)
	if not holes.is_empty():
		terrain.data.update_maps(Terrain3DRegion.TYPE_CONTROL, false, false)
	for loc: Vector2i in regions:
		terrain.data.get_region(loc).edited = false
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
	var d = WholeFile.read_json(save_path)
	if d is Dictionary and d.get("found") is Dictionary:
		finds = d.found


func _save() -> void:
	WholeFile.write(save_path, JSON.stringify({"found": finds}))


static func _v(q: Array) -> Vector3:
	return Vector3(q[0], q[1], q[2])
