extends RefCounted
## Deferred initialization helper for a `Ride` scene node.
##
## Builds all runtime subsystems (input actions, courses, rider, camera, markers,
## ghosts, HUD, run picker, pause UI, spot book, multiplayer session, progression
## goals, and map transfers) in a fixed order. Node insertion and signal wiring
## order are preserved intentionally: the rider ticks after the `Ride` node, and
## the HUD and picker exist before the pause UI and spot book attach to them.

## Atomic file reader and writer for saved rider preferences.
const WholeFile = preload("res://scripts/whole_file.gd")
## Chase camera script attached to the scene root.
const ChaseCamera = preload("res://scripts/chase_camera.gd")
## Course parser for `Path3D` nodes under `Courses`.
const Course = preload("res://scripts/course.gd")
## Event definitions and career persistence.
const Events = preload("res://scripts/events.gd")
## Ghost playback and recording keeper.
const Ghost = preload("res://scripts/ghost.gd")
## Career and Free mode goal progression.
const Goals = preload("res://scripts/goals.gd")
## Ride HUD layer script.
const Hud = preload("res://scripts/hud.gd")
## Multiplayer lobby overlay script.
const Lobby = preload("res://scripts/lobby.gd")
## Multiplayer network session controller.
const Net = preload("res://scripts/net.gd")
## Course gate and finish marker builder.
const Markers = preload("res://scripts/markers.gd")
## InputMap registration and key routing helper.
const RideKeys = preload("res://scripts/ride_keys.gd")
## Player rider physics body script.
const Rider = preload("res://scripts/rider.gd")
## Main run and event picker UI script.
const RunPicker = preload("res://scripts/run_picker.gd")
## Secret buildings discovery manager.
const Secrets = preload("res://scripts/secrets.gd")
## Grind and wall spot discovery tracker.
const SpotBook = preload("res://scripts/spot_book.gd")
## The player's tracks and powder on Seattle's snow.
const SnowContact = preload("res://scripts/snow_contact.gd")
## Survival mode data and city world adapter.
const Survival = preload("res://scripts/survival.gd")
## Survival ride mode helper for level-up choice actions.
const SurvivalRide = preload("res://scripts/survival_ride.gd")
## Web line visual helper attached to the scene root.
const Web = preload("res://scripts/web.gd")


## Initializes all runtime nodes, saved state, UI panels, and signal connections
## for `ride`, then enters free-ride if arriving by bus or shows the run picker.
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
		ride.secrets.holds = ride  # Allows secret building elevators to hold the rider.
	var web_view := Web.View.new()
	web_view.name = "Web"
	web_view.rider = ride.rider
	root.add_child(web_view)
	# Load best times, events, and career progression before picking the rider so locked profiles are known
	# without altering scene-tree insertion order.
	ride.timed_ride.load_best()
	ride.events_data = Events.load_file()
	ride.career = Events.Career.new(Events.career_path)
	ride.progression = Goals.Progression.new(ride.events_data)
	ride.progression.career = ride.career
	ride.progression.profiles = ride.profiles
	ride.progression.map = String(root.get_meta("map_key", "seattle"))
	ride.progression.secrets_path = Secrets.save_path
	ride.pick_rider(load_rider_pick(ride))
	ride.hold_rider(ride.Hold.MENU, true)  # Initial hold until show_menu() or bus arrival transitions state.
	ride.rider.visible = false
	ride.chase = ChaseCamera.new()
	ride.chase.name = "ChaseCamera"
	ride.chase.rider = ride.rider
	ride.chase.far = ride.free_cam.far if ride.free_cam else 300000.0
	root.add_child(ride.chase)
	ride.markers = Markers.new()
	root.add_child(ride.markers)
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
	ride.net = Net.new()  # Idle multiplayer session controller until the lobby hosts or joins.
	ride.net.name = "Net"
	ride.net.ride = ride
	ride.add_child(ride.net)
	ride.lobby = Lobby.new(ride)
	ride.hud.add_child(ride.lobby)
	setup_goals(ride)
	SnowContact.attach(ride)
	ride.maps = ride.get_node_or_null("/root/Maps")
	if ride.maps:
		ride.maps.setup(root)
	if ride.maps and ride.maps.free_riding:  # Arriving by bus from a free-ride resumes at the arrival stop.
		ride.free_ride_mode.start_free_ride(ride.maps.arrival_stop(), Vector3.ZERO, ride.maps.on_skins)
	else:
		ride.show_menu()


## Binds the current map's open courses, spot book, and secret buildings to
## `ride.progression`, silently evaluates already-earned goals, and updates
## `ride.heli_open`.
static func setup_goals(ride) -> void:
	var root: Node = ride.get_parent()
	ride.progression.courses = ride.open_courses()
	if not ride.spot_book.spots.is_empty():
		ride.progression.book = ride.spot_book
		ride.progression.world = Survival.CityWorld.new(ride.terrain, ride.rider.get_world_3d().direct_space_state, Survival.sound_y(root))
		ride.spot_book.spot_found.connect(func(_spot: Dictionary, _how: String) -> void: ride.goals_on_find())
	if ride.secrets:
		ride.secrets.found.connect(func(_id: String) -> void: ride.goals_on_find())
	ride.progression.check()
	ride.heli_open = ride.progression.heli_open()


## Inserts discovered secret-building courses immediately after the hand-picked
## runs in `ride.courses` and refreshes the run picker if the menu is visible.
static func list_secrets(ride) -> void:
	var rest: Array = ride.courses.filter(func(c) -> bool: return c.kind != "secret")
	var n := rest.filter(func(c) -> bool: return c.kind == "hand-picked").size()
	ride.courses = rest.slice(0, n) + ride.secrets.found_courses() + rest.slice(n)
	if ride.state == ride.State.MENU and ride.picker:
		ride.picker.fill_runs()


## Loads the saved rider profile kind and Career/Free mode flag from disk.
## Defaults to Career mode and the first available profile when no save exists.
static func load_rider_pick(ride) -> String:
	var d = WholeFile.read_json(ride.save_dir.path_join(ride.RIDER_FILE))
	ride.progression.career_mode = not (d is Dictionary and d.get("mode") == Goals.FREE)
	if d is Dictionary and d.get("kind") is String:
		return d.kind
	return ride.profiles[0].kind


## Persists the player's desired rider profile kind (`ride.wanted_kind`) and
## Career/Free mode selection without overwriting it when a profile is locked.
static func save_rider_pick(ride) -> void:
	WholeFile.write(ride.save_dir.path_join(ride.RIDER_FILE), JSON.stringify({"kind": ride.wanted_kind,
			"mode": Goals.CAREER if ride.progression.career_mode else Goals.FREE}))
