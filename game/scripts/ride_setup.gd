extends RefCounted
const WholeFile = preload("res://scripts/whole_file.gd")
const ChaseCamera = preload("res://scripts/chase_camera.gd")
const Course = preload("res://scripts/course.gd")
const Events = preload("res://scripts/events.gd")
const Ghost = preload("res://scripts/ghost.gd")
const Goals = preload("res://scripts/goals.gd")
const Hud = preload("res://scripts/hud.gd")
const Lobby = preload("res://scripts/lobby.gd")
const Net = preload("res://scripts/net.gd")
const Markers = preload("res://scripts/markers.gd")
const RideKeys = preload("res://scripts/ride_keys.gd")
const Rider = preload("res://scripts/rider.gd")
const RunPicker = preload("res://scripts/run_picker.gd")
const Secrets = preload("res://scripts/secrets.gd")
const SpotBook = preload("res://scripts/spot_book.gd")
const Survival = preload("res://scripts/survival.gd")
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
	# The best times, the events and the career before the rider pick, which the goals may close (task Q2): files read,
	# no node added, so the order the nodes go in stays as it was.
	ride.timed_ride.load_best()
	ride.events_data = Events.load_file()
	ride.career = Events.Career.new(Events.career_path)
	ride.progression = Goals.Progression.new(ride.events_data)
	ride.progression.career = ride.career
	ride.progression.profiles = ride.profiles
	ride.progression.map = String(root.get_meta("map_key", "seattle"))
	ride.progression.secrets_path = Secrets.save_path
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
	ride.net = Net.new()  # the multiplayer session (task M1), idle until the lobby hosts or joins one
	ride.net.name = "Net"
	ride.net.ride = ride
	ride.add_child(ride.net)
	ride.lobby = Lobby.new(ride)
	ride.hud.add_child(ride.lobby)
	setup_goals(ride)
	ride.maps = ride.get_node_or_null("/root/Maps")
	if ride.maps:
		ride.maps.setup(root)
	if ride.maps and ride.maps.free_riding:  # the bus was taken from a free-ride: it goes on from the stop, on skins if it got on so
		ride.free_ride_mode.start_free_ride(ride.maps.arrival_stop(), Vector3.ZERO, ride.maps.on_skins)
	else:
		ride.show_menu()


## The goals' reading of this map (scripts/goals.gd): its runs, its spot book and the free ride's reading of the ground for
## the book's reach rule, and the goals the career already meets kept, silently: a career from before Q2 opens what it
## earned. A find in the book or a secret building can meet a goal too, which the HUD says (ride.gd's goals_on_find()).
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


## A found building's run goes after the hand-picked runs (scripts/secrets.gd).
static func list_secrets(ride) -> void:
	var rest: Array = ride.courses.filter(func(c) -> bool: return c.kind != "secret")
	var n := rest.filter(func(c) -> bool: return c.kind == "hand-picked").size()
	ride.courses = rest.slice(0, n) + ride.secrets.found_courses() + rest.slice(n)
	if ride.state == ride.State.MENU and ride.picker:
		ride.picker.fill_runs()


## The rider picked, and the Career or Free switch kept with it (task Q2), which starts in Career: a file from before
## it, or none, is a career.
static func load_rider_pick(ride) -> String:
	var d = WholeFile.read_json(ride.save_dir.path_join(ride.RIDER_FILE))
	ride.progression.career_mode = not (d is Dictionary and d.get("mode") == Goals.FREE)
	if d is Dictionary and d.get("kind") is String:
		return d.kind
	return ride.profiles[0].kind


## The pick asked for, which a profile the goals keep closed doesn't overwrite: Free mode, or the medal that opens it,
## finds it there (ride.gd's pick_rider()).
static func save_rider_pick(ride) -> void:
	WholeFile.write(ride.save_dir.path_join(ride.RIDER_FILE), JSON.stringify({"kind": ride.wanted_kind,
			"mode": Goals.CAREER if ride.progression.career_mode else Goals.FREE}))
