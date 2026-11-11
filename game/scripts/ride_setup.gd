extends RefCounted
const WholeFile = preload("res://scripts/whole_file.gd")
const ChaseCamera = preload("res://scripts/chase_camera.gd")
const Course = preload("res://scripts/course.gd")
const Events = preload("res://scripts/events.gd")
const Ghost = preload("res://scripts/ghost.gd")
const Hud = preload("res://scripts/hud.gd")
const Markers = preload("res://scripts/markers.gd")
const RideKeys = preload("res://scripts/ride_keys.gd")
const Rider = preload("res://scripts/rider.gd")
const RunPicker = preload("res://scripts/run_picker.gd")
const Secrets = preload("res://scripts/secrets.gd")
const SpotBook = preload("res://scripts/spot_book.gd")
const SurvivalRide = preload("res://scripts/survival_ride.gd")
const Web = preload("res://scripts/web.gd")
## Builds the ride in its original deferred setup order (P4). Node insertion and signal wiring order matter: the
## rider still ticks after the Ride node, and the HUD and picker exist before the pause and the spot book.


static func setup(ride) -> void:
	RideKeys.add_actions()
	RideKeys.add_trick_actions()
	SurvivalRide.add_choice_actions()
	var root: Node = ride.get_parent()
	ride.terrain = root.get_node_or_null("Terrain3D")
	ride.trees = root.get_node_or_null("TreeCollision")
	ride.free_cam = root.get_node_or_null("Camera")
	var picked := []
	var fall_lines := []
	for p in root.get_node("Courses").get_children():
		(picked if p.get_meta("kind", "") == "hand-picked" else fall_lines).append(Course.from_path(p))
	ride.courses = picked + fall_lines
	ride.secrets = root.get_node_or_null(Secrets.NODE)
	if ride.secrets:
		list_secrets(ride)
		ride.secrets.found.connect(func(_id: String) -> void: list_secrets(ride))
	for path in ride.PROFILE_PATHS:
		ride.profiles.append(load(path))
	ride.rider = Rider.new()
	ride.rider.name = "Rider"
	root.add_child(ride.rider)
	if ride.secrets:
		ride.secrets.rider = ride.rider
		ride.secrets.holds = ride  # the elevator's lift hold
	var web_view := Web.View.new()
	web_view.name = "Web"
	web_view.rider = ride.rider
	root.add_child(web_view)
	ride.pick_rider(load_rider_pick(ride))
	ride.hold_rider(ride.Hold.MENU, true)  # the state it starts in, till show_menu() or a free-ride off the bus enters one
	ride.rider.visible = false
	ride.chase = ChaseCamera.new()
	ride.chase.name = "ChaseCamera"
	ride.chase.rider = ride.rider
	ride.chase.far = ride.free_cam.far if ride.free_cam else 300000.0
	root.add_child(ride.chase)
	ride.markers = Markers.new()
	root.add_child(ride.markers)
	ride.timed_ride.load_best()
	ride.events_data = Events.load_file()
	ride.career = Events.Career.new(Events.career_path)
	ride.ghosts = Ghost.Keeper.new(root, Events.career_path.get_basename() + "_ghosts")
	if not ride.score_hook.is_valid():
		ride.score_hook = ride.judged_ride.judge
	ride.hud = Hud.new(ride)
	ride.add_child(ride.hud)
	ride.hud.build()
	ride.picker = RunPicker.new(ride)
	ride.hud.add_child(ride.picker)
	ride.picker.build()
	ride.pause.build()
	ride.hud.build_trick()
	ride.rider.landed.connect(ride.on_landed)
	ride.rider.crashed.connect(ride.on_crashed)
	ride.rider.wall_rode.connect(func(w: Dictionary) -> void: ride.hud.wall_rode(w, ride.scoring.wall_rode(w)))
	ride.rider.grinded.connect(func(g: Dictionary) -> void: ride.hud.grinded(g, ride.scoring.grinded(g)))
	ride.rider.manualled.connect(func(m: Dictionary) -> void: ride.hud.manualled(m, ride.scoring.manualled(m)))
	ride.rider.swung.connect(ride.hud.swung)
	ride.scoring.build_hud(ride.hud.top_lines, ride.hud.bars)
	ride.hud.build_positions()
	ride.spot_book = SpotBook.new()
	ride.spot_book.name = "SpotBook"
	ride.add_child(ride.spot_book)
	ride.spot_book.setup(root.get_node_or_null("Spots"), ride.career, ride.rider, ride.courses, ride.hud.top_lines, ride.picker.box)
	ride.maps = ride.get_node_or_null("/root/Maps")
	if ride.maps:
		ride.maps.setup(root)
	if ride.maps and ride.maps.free_riding:  # the bus was taken from a free-ride: it goes on from the stop, on skins if it got on so
		ride.free_ride_mode.start_free_ride(ride.maps.arrival_stop(), Vector3.ZERO, ride.maps.on_skins)
	else:
		ride.show_menu()


## A found building's run goes after the hand-picked runs (scripts/secrets.gd).
static func list_secrets(ride) -> void:
	var rest: Array = ride.courses.filter(func(c) -> bool: return c.kind != "secret")
	var n := rest.filter(func(c) -> bool: return c.kind == "hand-picked").size()
	ride.courses = rest.slice(0, n) + ride.secrets.found_courses() + rest.slice(n)
	if ride.state == ride.State.MENU and ride.picker:
		ride.picker.fill_runs()


static func load_rider_pick(ride) -> String:
	var d = WholeFile.read_json(ride.save_dir.path_join(ride.RIDER_FILE))
	if d is Dictionary and d.get("kind") is String:
		return d.kind
	return ride.profiles[0].kind


static func save_rider_pick(ride) -> void:
	WholeFile.write(ride.save_dir.path_join(ride.RIDER_FILE), JSON.stringify({"kind": ride.profile.kind}))
