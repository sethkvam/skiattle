extends Node
## Getting between the maps by bus (autoload "Maps"): Seattle and the three ski areas.
##
## The routes come from res://resorts/buses.json (pipeline/r50_export.py): for each ski area its
## Seattle stop (an OSM building's position in Seattle's frame), the operator, departure and arrival
## times, the road, and whether a real bus runs at all (none runs to Mt. Baker; the game's is made up
## and says so). In Seattle each stop stands at its address as a sign; a rider, or the free camera over
## the run menu, within STOP_RADIUS m of one can board with B where the ride allows it (ride.gd's
## can_take_bus(): the menu and a free-ride). Where two routes share a stop (Mt. Baker's and Stevens Pass's
## buses leave from one hotel), B opens a chooser on the bus screen: B or up and down pick, Enter boards,
## Esc backs out. The run menu (run_picker.gd) lists the same buses. The line offering the bus (prompt()) is the map's HUD
## to show (hud.gd's bus_line, task U6): in its top column in a free-ride, at the top centre over the run menu.
## Boarding holds the ride and shows the trip while the other map loads on a thread, then swaps the scene.
## Until then the keys are the bus's; if the map doesn't load, Enter or Esc lets the bus go and the ride on.
## In Career mode a bus the goals haven't opened doesn't board (ride.gd's route_open(), scripts/goals.gd): at its stop
## the prompt says so, and the run menu greys its button with the goals that open it.

signal travelled(key: String)

const BUSES := "res://resorts/buses.json"
const STOP_RADIUS := 15.0
const SIGN_RGB := Color(0.1, 0.3, 0.65)

var routes: Array = []
var seattle_scene := "res://seattle.tscn"
## Key of the map now loaded ("seattle", "baker", "stevens", "crystal").
var current := "seattle"
## The route the player can board here and now (near a stop), or {}: the first of nearby_all.
var nearby: Dictionary = {}
## Every route that leaves from the stop the player is at and boards, in buses.json's order; [] away from one.
var nearby_all: Array = []
## The routes that leave from that stop and that the goals keep closed.
var nearby_closed: Array = []
## Whether the ride goes on from the stop when a bus gets in, as a free-ride does, and the map it left.
var free_riding := false
var came_from := ""
## Whether the rider got on on skins: it gets off on them (ride.gd's hold_for_bus() sets it, and its start at the stop reads it).
var on_skins := false
## No bus just now: the rider is on the heli (scripts/heli.gd), or asked to be.
var held := false
var _loading := ""
var _boarding: Dictionary = {}
var _choosing: Array = []  # the routes on the chooser while it is open, else []
var _choice := 0          # which of them is picked
var _screen: CanvasLayer
var _title: Label
var _detail: Label
var _bar: ProgressBar
var _prompt: Label        # prompt() on a layer of its own, shown only with no Ride up: a Ride's HUD shows it (U6)
var _stops: Array = []   # [[Vector3 position, route]] on this map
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


## Called by the map's Ride node once the map is up: which map this is, and its bus stops.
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
			# Two routes can share a stop (Baker's bus leaves from Stevens'); one sign lists both.
			var shared := false
			for s in _stops:
				if s[0].distance_to(p) < 1.0:
					shared = true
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


## This map's stops, [[position, route]].
func stops() -> Array:
	return _stops


## One more place to board these routes, with a sign of its own. A stop stands at the middle of its OSM
## building, where no rider can reach it, so free-ride adds one on the street outside.
func add_stop(p: Vector3, here: Array) -> void:
	for r in here:
		_stops.append([p, r])
	var s := _sign(p, here[0], here)
	s.name = "BusKerb_%s" % String(here[0].key)
	_root.add_child(s)


## Where a bus that has just come in stops: back in Seattle, the stop for the map it left.
func arrival_stop() -> Vector3:
	for s in _stops:
		if current != "seattle" or s[1].key == came_from:
			return s[0]
	return Vector3.INF


## The buses that leave this map: every ski area from Seattle, Seattle from a ski area.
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


## One line about a route for the menu and the loading screen.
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
		for s in _stops:
			if Vector2(s[0].x, s[0].z).distance_to(Vector2(who.global_position.x, who.global_position.z)) < STOP_RADIUS \
					and not nearby_all.has(s[1]) and not nearby_closed.has(s[1]):
				(nearby_all if boards(s[1]) else nearby_closed).append(s[1])
	nearby = nearby_all[0] if not nearby_all.is_empty() else {}
	_prompt.text = prompt()
	_prompt.visible = _prompt.text != "" and _ride() == null  # a Ride shows the line in its own HUD (hud.gd's bus_line, U6)


## The line for the stop the player is at: the buses B boards there, or those the goals keep closed; "" away from one, and
## under the bus screen. The map's HUD shows it (hud.gd's bus_line), so the autoload knows nothing of the HUD across a swap.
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


## The chooser for a stop several routes leave from: the bus screen, its routes listed and none loading, the ride held
## under it as on the bus.
func _open_chooser(choices: Array) -> void:
	_choosing = choices
	_choice = 0
	var ride := _ride()
	if ride:
		ride.hold_for_bus(true)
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


## Closes the chooser: boards the route picked, or lets the ride go on where it was.
func _close_chooser(take: bool) -> void:
	var route: Dictionary = _choosing[_choice]
	_choosing = []
	_bar.visible = true
	if take:
		board(route)
		return
	_screen.visible = false
	var ride := _ride()
	if ride:
		ride.hold_for_bus(false)


## On the bus the keys are the bus's: none reaches the ride under the screen, where Esc would pause the tree and the
## load with it. _input comes before any node's _unhandled_input. A bus that broke down is let go with Enter or Esc.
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
		var ride := _ride()
		if ride:
			ride.hold_for_bus(false)


## The map's Ride node (scripts/ride.gd), or null.
func _ride() -> Node:
	var scene := get_tree().current_scene
	return scene.get_node_or_null("Ride") if scene else null


## Whether route r boards: in Career mode once the goals open it (ride.gd's route_open()).
func boards(r: Dictionary) -> bool:
	var ride := _ride()
	return ride == null or not ride.has_method("route_open") or ride.route_open(r)


## Whether B boards here and now: not on the heli (held), and where the ride allows it (ride.gd's can_take_bus()).
func _can_board() -> bool:
	var ride := _ride()
	return not held and (ride == null or ride.can_take_bus())


## Take the bus: hold the ride, show the trip, load the other map on a thread, then swap to it. B checks
## _can_board() first; the menu's buttons and the tests call this as they are. A route the goals keep closed doesn't go.
func board(route: Dictionary) -> void:
	if _loading != "" or not boards(route):
		return
	var ride := _ride()
	if ride:
		ride.hold_for_bus(true)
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


## A stop's sign, listing the routes in here or else those that leave from p.
func _sign(p: Vector3, r: Dictionary, here := []) -> Node3D:
	var s := Node3D.new()
	s.name = "BusStop_%s" % String(r.key)
	s.position = p
	var mat := StandardMaterial3D.new()
	mat.albedo_color = SIGN_RGB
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
	# The prompt's own label, for a scene with no Ride: a Ride's HUD shows prompt() in its top column instead (U6).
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
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # a stop's closed pair runs past 800 px on one line
	_prompt.visible = false
	hud.add_child(_prompt)
