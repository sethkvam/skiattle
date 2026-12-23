extends Node
## Inter-map bus travel autoload ("Maps") connecting Seattle and the three ski areas.
##
## Route definitions come from `res://resorts/buses.json` (exported by the resort pipeline), storing
## each ski area's Seattle departure address, operator, schedule, highway, and whether a real-world
## bus service exists. In Seattle, each stop spawns a 3D sign at its address. When the rider or free
## camera is within STOP_RADIUS metres of a stop and the ride permits boarding (from the run menu or
## in free-ride), pressing B boards the bus. When multiple routes share a stop, pressing B opens a
## chooser overlay navigated with B, Up/Down, Enter, and Esc.
##
## Boarding pauses the active ride, shows a trip loading screen, loads the destination scene on a
## background thread, and swaps scenes on completion. Input is consumed while the bus screen is open.
## If a scene fails to load, Enter or Esc dismisses the screen and resumes the ride. In Career mode,
## locked routes are reported in the prompt and cannot be boarded until their unlock goals are met.

## Emitted after a bus trip finishes loading and switching to the destination map with key `key`.
signal travelled(key: String)

const Look = preload("res://scripts/look.gd")

## Resource path to the JSON file defining bus routes and the Seattle scene path.
const BUSES := "res://resorts/buses.json"
## Horizontal boarding radius in metres around a bus stop sign.
const STOP_RADIUS := 15.0
## Accent color used for bus stop signposts and label outlines.
const SIGN_RGB := Color(0.1, 0.3, 0.65)

## All ski-area bus route dictionaries loaded from BUSES.
var routes: Array = []
## Scene path for the Seattle map, overridden if specified in BUSES.
var seattle_scene := "res://seattle.tscn"
## Key of the currently loaded map ("seattle", "baker", "stevens", or "crystal").
var current := "seattle"
## First boardable route at the current stop, or an empty dictionary when away from a stop.
var nearby: Dictionary = {}
## All boardable routes at the current stop in buses.json order, or empty when away from a stop.
var nearby_all: Array = []
## Routes at the current stop that are currently locked by Career goals.
var nearby_closed: Array = []
## True when the player boarded during a free-ride so arrival resumes in free-ride at the stop.
var free_riding := false
## Map key the rider departed from on the most recent bus trip.
var came_from := ""
## True if the rider boarded on touring skins so they disembark wearing skins.
var on_skins := false
## External lock flag set while helicopter transport is active to suppress bus boarding.
var held := false

var _loading := ""
var _boarding: Dictionary = {}
var _choosing: Array = []  # routes shown in the multi-route chooser while open
var _choice := 0           # currently highlighted index in _choosing
var _screen: CanvasLayer
var _title: Label
var _detail: Label
var _bar: ProgressBar
var _prompt: Label         # fallback prompt layer shown only when no Ride HUD is present
var _stops: Array = []     # [[Vector3 position, route Dictionary]] on the current map
var _root: Node3D


func _ready() -> void:
	if FileAccess.file_exists(BUSES):
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BUSES))
		routes = d.routes
		seattle_scene = d.get("seattle_scene", seattle_scene)
	_build_screen()
	if not InputMap.has_action("ride_bus"):
		InputMap.add_action("ride_bus")
		var e := InputEventKey.new()
		e.physical_keycode = KEY_B
		InputMap.action_add_event("ride_bus", e)


## Registers the newly loaded map root, updates `current`, and spawns bus stop signs for this map.
## Called by the map's Ride node during initialization.
func setup(root: Node3D) -> void:
	_root = root
	current = String(root.get_meta("map_key", "seattle"))
	_stops.clear()
	if current == "seattle":
		var terrain = root.get_node_or_null("Terrain3D")
		for r in routes:
			var p := Vector3(r.seattle_xz[0], 0.0, r.seattle_xz[1])
			if terrain:
				var h: float = terrain.data.get_height(p)
				p.y = h if not is_nan(h) else 0.0
			# Multiple routes can share one physical stop, so spawn a single combined sign.
			var shared := _stops.any(func(s): return s[0].distance_to(p) < 1.0)
			_stops.append([p, r])
			if not shared:
				root.add_child(_sign(p, r))
	else:
		for r in routes:
			if r.key == current and r.get("arrival"):
				var a: Array = r.arrival.position
				var back := _back_route(r)
				var p := Vector3(a[0], a[1] - 1.0, a[2])
				_stops.append([p, back])
				root.add_child(_sign(p, back))


## Returns this map's registered bus stops as an array of `[Vector3 position, Dictionary route]`.
func stops() -> Array:
	return _stops


## Adds an extra boarding location with its own signpost for the routes in `here`.
## Used by free-ride mode to place reachable kerbside stops outside building footprints.
func add_stop(p: Vector3, here: Array) -> void:
	for r in here:
		_stops.append([p, r])
	var s := _sign(p, here[0], here)
	s.name = "BusKerb_%s" % String(here[0].key)
	_root.add_child(s)


## Returns the world position where an arriving bus lets the player off, or Vector3.INF if none.
## In Seattle this matches the stop for the map named by `came_from`.
func arrival_stop() -> Vector3:
	for s in _stops:
		if current != "seattle" or s[1].key == came_from:
			return s[0]
	return Vector3.INF


## Returns all bus routes departing from the current map.
## From Seattle this returns all ski areas, and from a ski area it returns the return bus to Seattle.
func departures() -> Array:
	if current == "seattle":
		return routes
	for r in routes:
		if r.key == current:
			return [_back_route(r)]
	return []


func _back_route(r: Dictionary) -> Dictionary:
	return {"key": "seattle", "title": "Seattle", "scene": seattle_scene, "seattle_stop": r.seattle_stop,
			"address": r.address, "real": r.real, "operator": r.operator, "depart": r.get("back", null),
			"arrive": null, "road": r.road, "from": r.title}


## Formats a one-line route summary for menus, choosers, and the loading screen.
static func describe(r: Dictionary) -> String:
	var who: String = r.operator if r.operator else "No real bus runs here; this one is made up"
	var when := ""
	if r.get("depart") and r.get("arrive"):
		when = ", %s to %s" % [r.depart, r.arrive]
	var stop := "from %s, %s" % [r.seattle_stop, r.address] if r.key != "seattle" else "to %s, %s" % [r.seattle_stop, r.address]
	return "%s%s, %s, via %s" % [who, when, stop, r.road]


func _process(_delta: float) -> void:
	if _loading != "":
		var progress := []
		var status := ResourceLoader.load_threaded_get_status(_loading, progress)
		_bar.value = 100.0 * (progress[0] if progress.size() > 0 else 0.0)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var packed: PackedScene = ResourceLoader.load_threaded_get(_loading)
			var scene := _loading
			_loading = ""
			if packed == null or get_tree().change_scene_to_packed(packed) != OK:
				_detail.text = "The bus broke down: %s did not open.\nEnter or Esc: back" % scene
				return
			_screen.visible = false
			var key: String = _boarding.key
			_boarding = {}
			travelled.emit(key)
		elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_detail.text = "The bus broke down: %s did not load.\nEnter or Esc: back" % _loading
			_loading = ""
		return
	nearby_all = []
	nearby_closed = []
	var who := _who()
	if who and _can_board() and _choosing.is_empty():
		var who_xz := Vector2(who.global_position.x, who.global_position.z)
		for s in _stops:
			if Vector2(s[0].x, s[0].z).distance_to(who_xz) < STOP_RADIUS \
					and not nearby_all.has(s[1]) and not nearby_closed.has(s[1]):
				(nearby_all if boards(s[1]) else nearby_closed).append(s[1])
	nearby = nearby_all[0] if not nearby_all.is_empty() else {}
	_prompt.text = prompt()
	# Ride scenes render prompt() inside their own HUD, so show the fallback label only without one.
	_prompt.visible = _prompt.text != "" and _ride() == null


## Returns the HUD prompt for the stop the player is currently standing at, or "" when away from a
## stop or while the bus screen is visible. Read by the map's HUD so this autoload stays decoupled
## from scene-local UI nodes across scene swaps.
func prompt() -> String:
	if _screen.visible:
		return ""
	if not nearby_all.is_empty():
		return "B: take the bus to %s" % " or ".join(PackedStringArray(nearby_all.map(func(r): return r.title)))
	if not nearby_closed.is_empty():
		return "The bus to %s opens with a goal: the run menu lists them" % " or ".join(PackedStringArray(nearby_closed.map(func(r): return r.title)))
	return ""


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ride_bus") and not nearby.is_empty() and _loading == "" and _can_board():
		if nearby_all.size() > 1:
			_open_chooser(nearby_all.duplicate())
		else:
			board(nearby)


# Opens the shared-stop chooser overlay and holds the active ride while the player selects a route.
func _open_chooser(choices: Array) -> void:
	_choosing = choices
	_choice = 0
	_hold_ride(true)
	_title.text = "Which bus?"
	_bar.visible = false
	_prompt.visible = false
	_screen.visible = true
	_show_choices()


func _show_choices() -> void:
	var lines := []
	for i in _choosing.size():
		lines.append("%s %s\n%s" % [">" if i == _choice else "  ", _choosing[i].title, describe(_choosing[i])])
	lines.append("B or up and down: the other bus.   Enter: board.   Esc: back.")
	_detail.text = "\n\n".join(PackedStringArray(lines))


# Closes the route chooser, either boarding the chosen route or releasing the ride hold.
func _close_chooser(take: bool) -> void:
	var route: Dictionary = _choosing[_choice]
	_choosing = []
	_bar.visible = true
	if take:
		board(route)
		return
	_screen.visible = false
	_hold_ride(false)


# Consumes all input while the bus overlay is visible so Esc cannot pause the tree during a threaded
# scene load. Allows dismissing a failed load screen with Enter or Esc.
func _input(event: InputEvent) -> void:
	if not _screen.visible:
		return
	get_viewport().set_input_as_handled()
	if not _choosing.is_empty():
		if event.is_action_pressed("ride_bus") or event.is_action_pressed("ui_down"):
			_choice = (_choice + 1) % _choosing.size()
			_show_choices()
		elif event.is_action_pressed("ui_up"):
			_choice = (_choice + _choosing.size() - 1) % _choosing.size()
			_show_choices()
		elif event.is_action_pressed("ui_accept"):
			_close_chooser(true)
		elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("ride_menu"):
			_close_chooser(false)
		return
	if _loading == "" and (event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel") or event.is_action_pressed("ride_menu")):
		_screen.visible = false
		_boarding = {}
		_hold_ride(false)


func _ride() -> Node:
	var scene := get_tree().current_scene
	return scene.get_node_or_null("Ride") if scene else null


func _hold_ride(on: bool) -> void:
	var ride := _ride()
	if ride:
		ride.hold_for_bus(on)


## Returns true if `r` is currently open to board (checking Career goal locks when a Ride is active).
func boards(r: Dictionary) -> bool:
	var ride := _ride()
	return ride == null or not ride.has_method("route_open") or ride.route_open(r)


func _can_board() -> bool:
	var ride := _ride()
	return not held and (ride == null or ride.can_take_bus())


## Boards `route`: holds the active ride, displays the trip loading screen, and starts a threaded
## load of `route.scene`. Does nothing if a load is already in progress or if `route` is locked.
func board(route: Dictionary) -> void:
	if _loading != "" or not boards(route):
		return
	_hold_ride(true)
	_boarding = route
	came_from = current
	_title.text = "Bus to %s" % route.title
	_detail.text = describe(route)
	_bar.value = 0.0
	_screen.visible = true
	_prompt.visible = false
	_loading = route.scene
	ResourceLoader.load_threaded_request(_loading)


func _who() -> Node3D:
	var tree := get_tree()
	if not tree.current_scene:
		return null
	var rider = tree.current_scene.get_node_or_null("Rider")
	if rider and rider.visible:
		return rider
	return get_viewport().get_camera_3d()


# Builds a 3D bus stop signpost at `p`, listing the routes in `here` or all routes departing from `p`.
func _sign(p: Vector3, r: Dictionary, here := []) -> Node3D:
	var s := Node3D.new()
	s.name = "BusStop_%s" % String(r.key)
	s.position = p
	var mat := Look.plain(SIGN_RGB, {"roughness": 0.45, "grain_amount": 0.4})
	var post := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.05
	cyl.bottom_radius = 0.05
	cyl.height = 3.0
	post.mesh = cyl
	post.position.y = 1.5
	post.material_override = mat
	s.add_child(post)
	var lines := ["BUS"]
	for q in (here if not here.is_empty() else routes if current == "seattle" else [r]):
		if not here.is_empty() or current != "seattle" or Vector2(q.seattle_xz[0], q.seattle_xz[1]).distance_to(Vector2(p.x, p.z)) < 1.0:
			lines.append(q.title)
	var l := Label3D.new()
	l.text = "\n".join(lines)
	l.font_size = 72
	l.pixel_size = 0.008
	l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	l.modulate = Color.WHITE
	l.outline_modulate = SIGN_RGB
	l.outline_size = 24
	l.position.y = 3.6
	s.add_child(l)
	return s


func _build_screen() -> void:
	_screen = CanvasLayer.new()
	_screen.layer = 10
	_screen.visible = false
	add_child(_screen)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.08, 0.14)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.offset_left = -600
	box.offset_right = 600
	box.offset_top = -120
	_screen.add_child(box)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 48)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_title)
	_detail = Label.new()
	_detail.add_theme_font_size_override("font_size", 22)
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(_detail)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(1200, 24)
	box.add_child(_bar)
	# Standalone prompt layer used only when no Ride HUD is mounted on the active scene.
	var hud := CanvasLayer.new()
	hud.layer = 5
	add_child(hud)
	_prompt = Label.new()
	_prompt.add_theme_font_size_override("font_size", 30)
	_prompt.add_theme_color_override("font_outline_color", Color.BLACK)
	_prompt.add_theme_constant_override("outline_size", 6)
	_prompt.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_prompt.offset_left = -400
	_prompt.offset_right = 400
	_prompt.offset_top = 70
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # wraps long multi-route locked prompts within 800 px
	_prompt.visible = false
	hud.add_child(_prompt)
