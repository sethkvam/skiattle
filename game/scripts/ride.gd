extends Node
## The game: pick a run, ride it against the clock.
##
## The runs are the Path3D nodes under Courses (built from the manifest by tools/build_scene.gd),
## the hand-picked ones first. A run starts with a three-second count at its start banner; the
## clock runs until the rider crosses the finish. Gate poles every 25 m mark the line, and every
## 100 m passed is a checkpoint that R (or a fall off the course, or sinking in water too slowly
## skimmed) returns to. Best times are kept in best_times.json in save_dir, per run and, off skis, per
## rider, one clean and one assisted (scripts/bests.gd). The menu's rider picker puts the rider on skis, a snowboard, a splitboard or a snowskate (riders/*.tres); the
## pick is kept in rider.json beside them.
##
## The same game runs on Seattle and on each ski area (tools/build_resort_scene.gd), whose runs
## carry their trail-map rating. Below the runs the menu lists the buses to the other maps
## (scripts/maps.gd); B at a bus stop boards too. Above the runs the menu lists the events by venue (events.json,
## scripts/events.gd). Medals and best results go in the career file (Events.career_path). Each run is recorded, and the
## fastest on each line and rider rides alongside the next as a ghost (scripts/ghost.gd).
##
## Each run has a Trick variant beside it, scored instead of timed, as SSX Tricky's Showoff is: tricks
## chain into combos and the best score goes beside the best time (scripts/scoring.gd). On a timed run
## and a cross, tricks fill the boost meter, and Q (the pad's D-pad right) spends it as thrust.
##
## This file keeps the state machine, the course, the rider, the checkpoints and the drivers (tasks P3 and P4). The HUD is
## scripts/hud.gd, the run picker scripts/run_picker.gd, the markers scripts/markers.gd, the keys scripts/ride_keys.gd.
## Each event's format and the free-ride have a file of their own (scripts/ride_mode.gd lists them), which is `mode` while
## it runs and answers what this file asks of it.

const Course = preload("res://scripts/course.gd")
const Rider = preload("res://scripts/rider.gd")
const Web = preload("res://scripts/web.gd")
const Autopilot = preload("res://scripts/autopilot.gd")
const ChaseCamera = preload("res://scripts/chase_camera.gd")
const Events = preload("res://scripts/events.gd")
const Features = preload("res://scripts/features.gd")
const PauseMenu = preload("res://scripts/pause_menu.gd")
const WholeFile = preload("res://scripts/whole_file.gd")
const ControlsPage = preload("res://scripts/controls_page.gd")
const Scoring = preload("res://scripts/scoring.gd")
const Bests = preload("res://scripts/bests.gd")
const SpotBook = preload("res://scripts/spot_book.gd")
const Secrets = preload("res://scripts/secrets.gd")
const Ghost = preload("res://scripts/ghost.gd")
const Rivals = preload("res://scripts/rivals.gd")
const Hud = preload("res://scripts/hud.gd")
const RunPicker = preload("res://scripts/run_picker.gd")
const Markers = preload("res://scripts/markers.gd")
const RideKeys = preload("res://scripts/ride_keys.gd")
const BiathlonRide = preload("res://scripts/biathlon_ride.gd")
const SurvivalRide = preload("res://scripts/survival_ride.gd")
const RaceRide = preload("res://scripts/race_ride.gd")
const JudgedRide = preload("res://scripts/judged_ride.gd")
const FreerideRide = preload("res://scripts/freeride_ride.gd")
const FreeRideMode = preload("res://scripts/free_ride_mode.gd")

const COUNT_S := 3.0
const CHECKPOINT_M := 100.0
const OFF_WARN_M := 30.0
const OFF_RESET_M := 60.0
const SUNK_S := 2.0         # s in the water before the rider is back at the checkpoint
const BEST_FILE := "best_times.json"
const RIDER_FILE := "rider.json"
const CAREER_FILE := "career.json"
## The rider profiles the menu offers, in order (scripts/rider_profile.gd); the first is the default.
const PROFILE_PATHS := ["res://riders/ski.tres", "res://riders/snowboard.tres", "res://riders/splitboard.tres", "res://riders/snowskate.tres"]
const SHUTTLE_PAUSE_S := 0.5  # s the rider waits at a shuttle's drop while Terrain3D builds the ground there (test_runs.gd's 30 frames)
const FINISH_WAIT_S := 5.0  # s a Trick run crossed mid-trick waits for it to end: 3.5 times the 1.4 s of air off a charged jump (scoring.gd)
const STEP_UP_M := 10.0     # m of height W steps up in a free-ride before skins are the way on (rider.gd's climb_budget); a choice

enum State { MENU, COUNT, RIDE, DONE, FREE, SHOOT, HELI }
## Why the rider stands still (task I6). Each is taken and let go by its owner (hold_rider()), and the rider's physics
## is on only with none held (_apply_holds(), the one place it is switched). The first five are the states' own, as
## ENTER names them; the rest last as long as what holds:
##   MENU: the run picker, nothing ridden.
##   COUNT: a run's count, or a stage's start before it.
##   FREE_CAM: the free camera looking about (FREE).
##   MAT: on a biathlon's mat (SHOOT).
##   HELI: the heli's map and its flight (HELI).
##   PAUSE: the pause panel or its controls page, with the tree held too (pause_menu.gd's views, _on_pause_view()).
##   PUT_BACK: a free-ride's put-back waiting for the ground there (free_ride_mode.gd's _free_pause).
##   SHUTTLE: a survival's shuttle drop waiting for the ground there (survival_ride.gd's shuttle_pause).
##   BUS: the bus loading the next map (hold_for_bus()).
##   LIFT: the library's elevator carrying the rider up (scripts/secrets.gd takes and lets it go).
##   FOOT: stepped out of the bindings: the walker is out, the rider kept where it was.
## The last two hold the rider alone (RIDER_ONLY); any other holds the whole ride: the walker and the others too.
enum Hold { MENU, COUNT, FREE_CAM, MAT, HELI, PAUSE, PUT_BACK, SHUTTLE, BUS, LIFT, FOOT }
const STATE_HOLDS: Array[Hold] = [Hold.MENU, Hold.COUNT, Hold.FREE_CAM, Hold.MAT, Hold.HELI]
const RIDER_ONLY: Array[Hold] = [Hold.LIFT, Hold.FOOT]
## What entering each State does, as enter() applies it, in this order: hold, the state's own Hold, which replaces the
## last state's (null, none); free_cam, the free camera flying on its keys (true) or parked; camera, the one that looks,
## with the terrain built round it (use_camera()): "free", "chase" or "scope" (the mode's own, ride_mode.gd's camera());
## riding, the riding HUD shown or hidden. null leaves it as it stands. A transition that does one differently passes it
## to enter(): the way back from the free camera. A run's start puts the chase camera on the rider as it places it
## (respawn(), free_ride_mode.gd's _place_free_ride()), the mat puts its scope on once it has made it (biathlon_ride.gd's
## start_bout()), and heli.gd flies a camera of its own, with its own line and key in place of the riding HUD's.
const ENTER := {
	State.MENU: {"hold": Hold.MENU, "free_cam": true, "camera": "free", "riding": false},
	State.COUNT: {"hold": Hold.COUNT, "free_cam": false, "camera": null, "riding": true},
	State.RIDE: {"hold": null, "free_cam": null, "camera": null, "riding": null},
	State.DONE: {"hold": null, "free_cam": null, "camera": null, "riding": null},  # in: the rider brakes, the others ride on
	State.FREE: {"hold": Hold.FREE_CAM, "free_cam": true, "camera": "free", "riding": false},
	State.SHOOT: {"hold": Hold.MAT, "free_cam": null, "camera": null, "riding": null},
	State.HELI: {"hold": Hold.HELI, "free_cam": null, "camera": null, "riding": false},  # the map, then the flight (heli.gd's Phase)
}
## An event stage's result (finish(), _stage_result()): being ridden; the rider in and the others still riding; in, and
## Enter rides the next stage; or the event over, and Enter rides it again.
enum Result { RIDING, WAITING, READY_NEXT, OVER }
## Who drives the rider, as set_driver() writes it with what goes beside it: rider.driver, autopilot (the pilot made for
## this line), autopilot_on (P's choice, which an event keeps from stage to stage) and stopping.
##   NONE: nobody, and no pilot: a run before its start.
##   KEYS: the keys, P off.
##   AUTO: a new pilot (the mode's pilot(), else new_autopilot()), P on.
##   IN: nobody, in at the line; the pilot and P's choice are kept.
##   STOP: nobody while the autopilot brakes for the mat or a shuttle (stopping).
##   GO: on again after that stop, the pilot if there is one, else the keys.
##   MAT: nobody, on the mat: the autopilot's shooter aims if P is on, else the keys (biathlon_ride.gd makes it next).
enum Driver { NONE, KEYS, AUTO, IN, STOP, GO, MAT }

## The folder of the player's files: the best times, the rider picked, the career (Events.career_path follows
## it) and the secret buildings found (Secrets.save_path, the same). A test points it at a scratch folder before
## the map loads (tools/scratch.gd).
static var save_dir := "user://":
	set(dir):
		save_dir = dir
		Events.career_path = dir.path_join(CAREER_FILE)
		Secrets.save_path = dir.path_join(Secrets.SAVE_FILE)

var state := State.MENU
var _held := {}            # Hold -> true: what holds the rider still now (hold_rider())
var _before_free := State.RIDE
var courses: Array = []
var _secrets: Node3D  # the map's secret buildings, if it has any
var course = null
var rider: CharacterBody3D
var chase: Camera3D
var free_cam: Camera3D
var clock := 0.0
var count := 0.0
var s := 0.0                # arc length reached along the course
var checkpoint := 0.0
var best := {}
var keys: Object = RideKeys.Keys.new()  # the keys as a driver (scripts/ride_keys.gd)
var autopilot = null       # the pilot driving the rider (set_driver()), or null
var terrain: Node          # the map's Terrain3D, if it has one
var trees: Node            # the trees' colliders round the rider (scripts/tree_collision.gd), if the map has them
var markers: Node3D        # scripts/markers.gd
var hud: CanvasLayer       # scripts/hud.gd
var picker: Control        # scripts/run_picker.gd
var low_y := 0.0           # the line's lowest point: 30 m under it is off the map
var sunk_s := 0.0          # s the rider has been sunk in water too slowly skimmed
var maps: Node            # the Maps autoload (scripts/maps.gd): buses between the maps
var mode = null            # the format with a file of its own being ridden (scripts/ride_mode.gd), or null
var biathlon_ride = BiathlonRide.new(self)  # the biathlon's, made once and mode while one runs
var survival_ride = SurvivalRide.new(self)  # the survival's, the same
var race_ride = RaceRide.new(self)          # a cross's and a race's
var judged_ride = JudgedRide.new(self)      # a judged or timed event's
var freeride_ride = FreerideRide.new(self)  # a freeride's
var free_ride_mode = FreeRideMode.new(self) # the free-ride's
## The Biathlon.Race of the biathlon being ridden, else null: biathlon_ride.gd's race, which setting it sets (test_sound.gd
## hands the ride one with no event, to hear it).
var biathlon:
	get:
		return biathlon_ride.race
	set(race):
		biathlon_ride.race = race
## The Survival.Run of the survival being ridden, else null: survival_ride.gd's run, set the same way.
var survival:
	get:
		return survival_ride.run
	set(run):
		survival_ride.run = run
var profiles: Array = []   # the loaded PROFILE_PATHS
var profile: Resource      # the one the rider is on
var _picked_kind := ""     # what the picker holds; an event's own rider lasts only as long as the event
var _pause: Control        # scripts/pause_menu.gd
var scoring := Scoring.Session.new()  # this run's tricks, chain, boost and what the judges watch
var trick_run := false     # the run being ridden is its Trick variant
var new_best := false      # the run just finished set a best of its category
var _event_assists: Array = []  # what an event's stages ridden so far have used (scripts/bests.gd)
var _finish_wait := -1.0   # s a Trick run has waited past the line for its trick to end; below 0, not waiting
var _bus_hold := false     # the bus is loading the next map (scripts/maps.gd): the ride stands still under its screen
var judge_seed := -1       # the judges' seed; below 0 a new one each event (judged_ride.gd reads it)
var spot_book              # scripts/spot_book.gd: the street spots found, kept in the career file
var ghosts                     # Ghost.Keeper: records each run and draws the best one
## P's autopilot on a rival's terms, {a_lat, v_cap, line, side}, instead of its own. A test sets it, to ride with them.
var autopilot_limits := {}
## The seed of a cross's draw and form; a test sets it, else a new one each time (race_ride.gd reads it).
var bracket_seed := -1
var events_data := {}          # events.json (Events.load_file())
var active_event: Dictionary = {}  # the event being ridden; {} on a timed run
var stage := ""                # its stage: "qualification", "heat", "race", "run" or the format's name
var career                     # Events.Career: medals and best results
## The other riders on the course: [{id, name, cap, seen, rider, bot, s, t, still, done, finish, touched}], which
## race_ride.gd places and follows, and this file holds and starts with the rider.
var others: Array = []
var respawns := 0              # times the rider has been put back on the line this stage
## Scores a judged run: takes {event, run, time_s, landings, crashes, trick} and what Judging.Watch saw,
## gives a score or null. The judges (judged_ride.gd's judge()) unless a test scripts its own.
var score_hook: Callable
var _event_course = null
var autopilot_on := false     # P's choice: an event keeps it from stage to stage (set_driver())
var player_finish := INF
var _result := Result.RIDING   # the stage's result (Result): set by start_stage(), finish() and _stage_result()
var next_gate := 0            # the next of a slalom's gates (course.gates)
var missed := 0               # the gates this run has missed
var event_rider := ""          # the kind this event puts the rider on, or "" for the picker's
var free_ride_seed := -1       # a test sets it; otherwise each autopilot steers its own way (free_ride_mode.gd reads it)
var hub_return := false        # the event being ridden was entered from a free-ride: leaving it goes back to it
var walker                     # scripts/walker.gd, made the first time the rider steps out (free_ride_mode.gd)
var on_foot := false           # the walker is out and the rider paused and hidden
var heli_open := true          # Q2 sets this from the city's goal (docs/GAME_LOOP.md, "Rewards"); open until it lands
var heli                      # Heli.Flight, from the phone (its first Phase, the map up to pick on) to the drop
## Scripts the autopilot's shots, one bool per shot and an array per bout ([] shoots on its own);
## a test sets it, and the seed of the sway (biathlon_ride.gd reads them).
var shot_script: Array = []
var biathlon_seed := 1
var survival_seed := -1        # a test sets it; otherwise each run has its own (survival_ride.gd reads it)
var survival_instant := false  # a test: level-ups taken at once, with no slow time
var stopping := false          # the autopilot is braking onto the mat or for a shuttle (set_driver())
var _locate_m := 60.0          # m along the line the rider is looked for (Course.locate's window)


func _ready() -> void:
	_setup.call_deferred()


func _setup() -> void:
	RideKeys.add_actions()
	RideKeys.add_trick_actions()
	SurvivalRide.add_choice_actions()
	var root := get_parent()
	terrain = root.get_node_or_null("Terrain3D")
	trees = root.get_node_or_null("TreeCollision")
	free_cam = root.get_node_or_null("Camera")
	var picked := []
	var fall_lines := []
	for p in root.get_node("Courses").get_children():
		(picked if p.get_meta("kind", "") == "hand-picked" else fall_lines).append(Course.from_path(p))
	courses = picked + fall_lines
	_secrets = root.get_node_or_null(Secrets.NODE)
	if _secrets:
		_list_secrets()
		_secrets.found.connect(func(_id: String) -> void: _list_secrets())
	for path in PROFILE_PATHS:
		profiles.append(load(path))
	rider = Rider.new()
	rider.name = "Rider"
	root.add_child(rider)
	if _secrets:
		_secrets.rider = rider
		_secrets.holds = self  # the elevator's lift hold
	var web_view := Web.View.new()
	web_view.name = "Web"
	web_view.rider = rider
	root.add_child(web_view)
	pick_rider(_load_rider_pick())
	hold_rider(Hold.MENU, true)  # the state it starts in, till _show_menu() or a free-ride off the bus enters one
	rider.visible = false
	chase = ChaseCamera.new()
	chase.name = "ChaseCamera"
	chase.rider = rider
	chase.far = free_cam.far if free_cam else 300000.0
	root.add_child(chase)
	markers = Markers.new()
	root.add_child(markers)
	_load_best()
	events_data = Events.load_file()
	career = Events.Career.new(Events.career_path)
	ghosts = Ghost.Keeper.new(root, Events.career_path.get_basename() + "_ghosts")
	if not score_hook.is_valid():
		score_hook = judged_ride.judge
	hud = Hud.new(self)
	add_child(hud)
	hud.build()
	picker = RunPicker.new(self)
	hud.add_child(picker)
	picker.build()
	_build_pause()
	hud.build_trick()
	rider.landed.connect(_on_landed)
	rider.crashed.connect(_on_crashed)
	rider.wall_rode.connect(func(w: Dictionary) -> void: hud.wall_rode(w, scoring.wall_rode(w)))
	rider.grinded.connect(func(g: Dictionary) -> void: hud.grinded(g, scoring.grinded(g)))
	rider.manualled.connect(func(m: Dictionary) -> void: hud.manualled(m, scoring.manualled(m)))
	rider.swung.connect(hud.swung)
	scoring.build_hud(hud.top_lines, hud.bars)
	hud.build_positions()
	spot_book = SpotBook.new()
	spot_book.name = "SpotBook"
	add_child(spot_book)
	spot_book.setup(root.get_node_or_null("Spots"), career, rider, courses, hud.top_lines, picker.box)
	maps = get_node_or_null("/root/Maps")
	if maps:
		maps.setup(root)
	if maps and maps.free_riding:  # the bus was taken from a free-ride: it goes on from the stop, on skins if it got on so
		free_ride_mode.start_free_ride(maps.arrival_stop(), Vector3.ZERO, maps.on_skins)
	else:
		_show_menu()


## A found building's run goes after the hand-picked runs (scripts/secrets.gd).
func _list_secrets() -> void:
	var rest := courses.filter(func(c) -> bool: return c.kind != "secret")
	var n := rest.filter(func(c) -> bool: return c.kind == "hand-picked").size()
	courses = rest.slice(0, n) + _secrets.found_courses() + rest.slice(n)
	if state == State.MENU and picker:
		picker.fill_runs()


## The courses a survival keeps live: not one shut up inside a secret building.
func open_courses() -> Array:
	return courses.filter(func(c) -> bool: return c.kind != "secret")


func _unhandled_input(event: InputEvent) -> void:
	if state == State.HELI:
		if heli and event.is_action_pressed("ride_jump"):
			heli.skip()
		return
	if state == State.MENU:
		var overlay = free_ride_mode.overlay
		if overlay and overlay.picking:  # the map has the keys: a run mustn't start under it
			return
		if event is InputEventKey and event.pressed and not event.echo:
			var i: int = 9 if event.physical_keycode == KEY_0 else event.physical_keycode - KEY_1  # 1-9, then 0
			if i >= 0 and i < mini(10, courses.size()):
				start_run(courses[i])
		return
	if event.is_action_pressed("ride_menu"):
		_menu_key()
	elif event.is_action_pressed("ride_free"):
		_toggle_free()
		if _pause.view == PauseMenu.View.FREE_CAM:  # opened from the panel: back to it
			_open_pause()
	elif state == State.FREE:
		return
	elif mode and mode.input(event):  # a free-ride's map, heli and bindings
		pass
	elif event.is_action_pressed("ride_reset") and state == State.RIDE:
		if mode:  # a free-ride's put-back, a freeride's gate, a survival's last place on the ground
			mode.reset()
		else:
			respawn(checkpoint)
	elif event.is_action_pressed("ride_skins") and state == State.RIDE:
		change_over()
	elif event.is_action_pressed("ride_autopilot") and state == State.RIDE:
		_toggle_autopilot()
	elif event is InputEventKey and event.pressed and event.physical_keycode == KEY_ENTER and state == State.DONE:
		_next()


func _physics_process(delta: float) -> void:
	if _bus_hold:
		return
	free_ride_mode.follow_lapse(delta)
	if rider and rider.driver != keys:  # only the keys hold a web: the autopilot, or a run's end, lets go
		rider.web = false
	match state:
		State.COUNT:
			count -= delta
			hud.middle.text = str(ceili(count)) if count > 0.0 else "GO"
			if count <= 0.0:
				clock = 0.0
				set_driver(Driver.AUTO if autopilot_on else Driver.KEYS)  # an event keeps P's choice from stage to stage
				for o in others:
					o.rider.driver = o.bot
				enter(State.RIDE)
		State.RIDE, State.DONE:
			if state == State.RIDE:
				if scoring.watch and (mode == null or mode.watches_s()):
					scoring.watch.at_s = s  # on a line, ground scores once; a freeride has none to keep to
				scoring.tick(delta, rider, Input.is_action_pressed("ride_boost") and not on_foot)
				if scoring.boost.used or scoring.web_used:
					ghosts.assisted()
			_follow(delta)
		State.SHOOT:
			clock += delta
			mode.shoot(delta)
		State.HELI:
			if heli:
				heli.tick(delta)
	if state in [State.COUNT, State.RIDE, State.DONE, State.SHOOT]:
		_update_hud()


## A frame of the run: a mode with no line (a free-ride) takes it all; else s along the line, the others, a result that
## waits on them, and riding, the clock, the ghost, the mode's frame, then the checkpoints, the gates and the finish.
func _follow(delta: float) -> void:
	if mode and mode.frame(delta):
		return
	var at: Dictionary = course.locate(rider.global_position, s, _locate_m)
	if not (mode and mode.holds_s(at)):
		s = at.s
	if mode:
		mode.follow_others(delta)
	if _result == Result.WAITING:
		_stage_result()
	if state == State.RIDE:
		clock += delta
		ghosts.tick(rider, clock, delta)
		if mode and mode.follow(delta, at):
			return
		pass_checkpoints()
		_pass_gates(at.offset)
		if s >= course.length - 3.0 or _finish_wait >= 0.0:
			if not _waits_for_trick(delta):
				finish()
			return
		if mode and mode.out():  # a heat the others have all finished: last, wherever the rider is
			finish(false)
			return
		if rider.sunk:
			sunk_s += delta
			hud.middle.text = "Sunk: too slow to skim"
			if sunk_s > SUNK_S:
				respawn(checkpoint)
			return
		if off_course(at):
			respawn(checkpoint)
			return
		hud.middle.text = "Off the course: R to go back" if at.dist > OFF_WARN_M else ""


## Each CHECKPOINT_M passed along the line is the checkpoint R and a fall go back to.
func pass_checkpoints() -> void:
	checkpoint = maxf(checkpoint, floorf(s / CHECKPOINT_M) * CHECKPOINT_M)


## Whether the rider is off the line far enough to go back (at: Course.locate()'s), or 30 m under its lowest point.
func off_course(at: Dictionary) -> bool:
	return at.dist > OFF_RESET_M or rider.global_position.y < low_y - 30.0


## Rides a timed run, or an event's stage (start_stage()), on course c: the count at its start.
func start_run(c) -> void:
	course = c
	Features.set_course(get_parent(), course.name)
	if active_event.is_empty():
		autopilot_on = false  # a timed run starts on the keys
	picker.visible = false
	low_y = INF
	for p in course.points:
		low_y = minf(low_y, p.y)
	_locate_m = 60.0
	_build_markers()
	rider.visible = true
	set_driver(Driver.NONE)
	checkpoint = 0.0
	clock = 0.0
	missed = 0
	new_best = false
	scoring.begin(_score_mode(), mode.watch() if mode else null)
	respawn(0.0)
	respawns = 0
	enter(State.COUNT)  # the free camera parked: its WASD would fly it about under the steering keys
	ghosts.begin(_ghost_key(), profile.kind, course)
	count = COUNT_S


## Put the rider on the line at arc length at, pointing along it, and the cameras and colliders with it.
func respawn(at: float) -> void:
	var p: Vector3 = course.point_at(at)
	rider.place(p + Vector3.DOWN * 0.85, course.direction_at(at + 3.0))  # course points sit 1 m over the snow
	scoring.score.lose()  # going back doesn't carry a chain over ground it can ride again
	_finish_wait = -1.0
	s = at
	next_gate = _gate_after(at)
	respawns += 1
	sunk_s = 0.0
	hud.middle.text = ""
	if autopilot:
		autopilot.s = at
	use_camera(chase, true)
	if trees:
		trees.target = rider
		trees.fill_now()


## The rider is in (crossed: over the finish; else out of a heat the others have all finished).
func finish(crossed := true) -> void:
	enter(State.DONE)
	set_driver(Driver.IN)
	rider.steer = 0.0
	rider.tuck = false
	rider.brake = true
	ghosts.finish(clock, crossed and missed == 0)
	if not active_event.is_empty():
		player_finish = clock if crossed else INF
		_result = Result.WAITING
		_stage_result()
		return
	if trick_run:
		_trick_finish()
		return
	var key := best_key(course)
	var assists: Array = scoring.assists()
	var prev: float = Bests.read(best, key, Bests.category(assists), INF)
	new_best = clock < prev and missed == 0  # a run that missed a slalom's gate doesn't count
	if new_best:
		Bests.keep(best, key, assists, clock)
		_save_best()
	hud.middle.text = "%s\n%s\nEnter: again   Esc: runs" % [course.name, Hud.results_line(clock, prev, missed, assists)]


## What the event has used, the stage under way with those ridden: its bests and medals go by this.
func event_used() -> Array:
	var used: Array = _event_assists.duplicate()
	for a in scoring.assists():
		if not a in used:
			used.append(a)
	return used


## A Trick run that reaches the line mid-trick (in the air, on a rail or a wall, in a manual) waits for the trick to end,
## the owner's call of 2026-11-06: a landing's trick goes on the chain, which the rider reports the frame before this
## node sees it down (the rider ticks after it), a crash loses the chain, and finish() banks what is left and shows it.
## FINISH_WAIT_S past the line the run is in all the same, and a trick still going then pays nothing (_trick_finish()).
## Returns whether the finish waits this frame.
func _waits_for_trick(delta: float) -> bool:
	if not trick_run or rider.sunk or not Scoring.Score.mid_trick(rider):
		return false
	_finish_wait = maxf(_finish_wait, 0.0) + delta
	return _finish_wait < FINISH_WAIT_S


## Rides a run's Trick variant: scored instead of timed.
func start_trick(c) -> void:
	trick_run = true
	start_run(c)


## What this run scores and what the meter may do: a Trick run is scored, and a timed run spends the meter, as SSX
## Tricky's Race and Showoff divide a course; an event's format says (a cross races).
func _score_mode() -> String:
	if active_event.is_empty():
		return "trick" if trick_run else "race"
	return mode.score_mode()


## A Trick run is in: the open chain banked, the best score kept, the medal by the run's length.
func _trick_finish() -> void:
	scoring.score.bank()
	scoring.update_hud()
	scoring.closed = true  # a trick still going, past FINISH_WAIT_S, would open a chain nothing banks
	var total: int = scoring.score.total
	var assists: Array = scoring.assists()
	var key := Scoring.best_key(best_key(course))
	var prev := int(Bests.read(best, key, Bests.category(assists), 0))
	new_best = total > prev
	if new_best:
		Bests.keep(best, key, assists, total, true)
		_save_best()
	var medal := Events.medal_for_score(total, Scoring.medals_for(course.length))
	hud.middle.text = "%s: Trick\n%s points%s%s%s\nEnter: again   Esc: runs" % [course.name, Scoring.comma(total), Bests.tag(assists),
			": %s medal" % medal if medal != "" else "", "   best!" if new_best else "   best %s" % Scoring.comma(prev)]


## Tab: the free camera, or back from it to the state it left, held as that state holds the rider (its own hold, a count's
## or the mat's, with a put-back's or a shuttle's wait still held through it) and seen as it was, through the scope on the
## mat and the chase camera elsewhere.
func _toggle_free() -> void:
	if state == State.FREE:
		enter(_before_free, {"free_cam": false, "camera": "scope" if _before_free == State.SHOOT else "chase", "riding": true})
		return
	_before_free = state
	free_ride_mode.set_lapse(1)  # the lapse ends; the time scale is the project's in FREE, and a survival's slow time comes back after it
	free_cam.global_transform = chase.global_transform
	enter(State.FREE)


## Esc or Start: a run under way pauses, and so does a free-ride, with the map closed. After a run it is
## back to the runs, with the question first in an event not yet over, which that forfeits. From the free
## camera, to what it left and on from there.
func _menu_key() -> void:
	if state == State.FREE:
		_toggle_free()
	free_ride_mode.hide_map()
	if state != State.DONE or _result == Result.WAITING:
		_open_pause()
	elif active_event.is_empty() or _result == Result.OVER:
		_leave()
	else:
		_open_pause(true)


## The panel, whose way out names where it goes: an event ridden into at its gate goes back to the free-ride.
func _open_pause(only_ask := false) -> void:
	if free_ride_mode.lapse != 1:
		free_ride_mode.set_lapse(1)
	_pause.back_label = "Back to the free-ride" if hub_return else "Back to the runs"
	_pause.open(active_event.get("name", ""), only_ask)


## The pause's way out: back to the free-ride an event was ridden into from, or to the runs.
func _leave() -> void:
	if hub_return:
		free_ride_mode.back_to_hub()
	else:
		_show_menu()


## The pause's Restart: the run again, or what the mode says (ride_mode.gd's restart(): a biathlon and a survival start
## again from the top, another event rides its stage again, and a free-ride starts again from where it started).
func _restart() -> void:
	if mode:
		mode.restart()
	else:
		start_run(course)


## The event being ridden again from its first stage, on the rider it was ridden on.
func restart_event() -> void:
	start_event(active_event, event_rider)


## The pause panel and the controls page, and the picker's button to the page. The page goes back to
## whichever opened it.
func _build_pause() -> void:
	var page := ControlsPage.new()
	hud.add_child(page)
	_pause = PauseMenu.new()
	hud.add_child(_pause)
	_pause.restart.connect(_restart)
	_pause.leave.connect(_leave)
	_pause.free_camera.connect(_toggle_free)
	_pause.controls.connect(func() -> void: page.open(hud.trick_keys_text()))
	_pause.view_changed.connect(_on_pause_view)
	var b: Button = picker.add_controls(page)
	page.closed.connect(func() -> void:
		if state == State.MENU:
			picker.page(false)
			b.grab_focus()
		else:
			_pause.back_from_controls())


## The panel's view (pause_menu.gd): its pause hold while it holds the tree (the panel, the question, the controls page),
## and the time scale, which is the project's while it shows anything.
func _on_pause_view(view: PauseMenu.View) -> void:
	hold_rider(Hold.PAUSE, not view in [PauseMenu.View.HIDDEN, PauseMenu.View.FREE_CAM])
	apply_time_scale()


func _show_menu() -> void:
	end_event()
	hub_return = false
	if maps:
		maps.free_riding = false
	ghosts.stop()
	Features.set_course(get_parent(), "")
	enter(State.MENU)
	if rider:
		rider.visible = false
	markers.clear()
	if trees:
		trees.target = null
	picker.visible = true
	trick_run = false
	picker.fill_runs()
	picker.focus_first()


## Put the rider on the profile of that kind ("ski", "snowboard", ...), remember it, and show that
## rider's best times and grab names. An unknown kind picks the first profile.
func pick_rider(kind: String) -> void:
	_use_profile(kind)
	_picked_kind = profile.kind
	_save_rider_pick()
	if picker:
		picker.shown_rider()
	if state == State.MENU and picker:
		picker.fill_runs()


## Set by a mode where T changes over (rider.gd); a plain run always allows it, an event only with this. A free-ride sets
## it as it starts and end_event() clears it, and the step-up's budget goes with it: STEP_UP_M, or none (INF).
var tour_allowed := false:
	set(on):
		tour_allowed = on
		if rider:
			rider.climb_budget = STEP_UP_M if on else INF
			rider.climb_left = rider.climb_budget


## T: on skins or off them, on a plank that has them. Returns whether the change-over started; the HUD
## says why when it didn't.
func change_over() -> bool:
	if on_foot or autopilot or not (tour_allowed or active_event.is_empty()):  # on foot the plank is on the back
		return false
	if rider.change_over():
		return true
	hud.say("Stop to change over" if rider.can_tour() else "%s: no skins" % rider.profile.name, 2.0)
	return false


## The one place the time scale is written (task I6), worked out from the state, the pause and what the mode asks for,
## and called on every change of them: a state entered, the pause panel's view, the lapse, a survival's tick.
##   The pause panel, its controls page and the free camera run in the project's time (1), and so does leaving the map
##     (out: the bus, a quit), whatever the ride was doing.
##   Riding a format that asks for its own (ride_mode.gd's time_scale(): a survival's level-up's slow time, Survival.Run's
##     speed), that, which comes back as it was after any of those.
##   Otherwise the skins' lapse (free_ride_mode.gd's follow_lapse()). Engine.time_scale alone would make each physics step
##     k times as long, so the ticks a second go up with it and each step stays the project's (exactly, k being a power of
##     two); up to twice the ticks a frame needs at 60 frames a second may run in one before Godot stops catching up.
## A survival's slow time is never in a free-ride, so it and the lapse never meet.
func apply_time_scale(out := false) -> void:
	var k := 1.0
	var ticks := 1
	var asked: float = mode.time_scale() if mode and state == State.RIDE else 0.0
	if out or state == State.FREE or is_held(Hold.PAUSE):
		pass
	elif asked > 0.0:
		k = asked
	else:
		k = free_ride_mode.lapse
		ticks = free_ride_mode.lapse
	Engine.time_scale = k
	Engine.physics_ticks_per_second = int(ProjectSettings.get_setting("physics/common/physics_ticks_per_second")) * ticks
	Engine.max_physics_steps_per_frame = maxi(int(ProjectSettings.get_setting("physics/common/max_physics_steps_per_frame")), 2 * ticks)


## Puts the rider on the profile of that kind (the first if it's unknown), without keeping it as the pick.
func _use_profile(kind: String) -> void:
	profile = profiles[0]
	for p in profiles:
		if p.kind == kind:
			profile = p
	rider.profile = profile
	if hud:
		hud.show_trick_keys()


## Best times are kept by run name on skis, as before D1, and by run and rider otherwise.
func best_key(c) -> String:
	return c.name if profile == profiles[0] else "%s [%s]" % [c.name, profile.name]


func _load_rider_pick() -> String:
	var d = WholeFile.read_json(save_dir.path_join(RIDER_FILE))
	if d is Dictionary and d.get("kind") is String:
		return d.kind
	return profiles[0].kind


func _save_rider_pick() -> void:
	WholeFile.write(save_dir.path_join(RIDER_FILE), JSON.stringify({"kind": profile.kind}))


## Takes hold kind (on) or lets it go (off), and switches what it holds to match: each owner takes and lets go only its
## own, so a hold let go leaves the rider still while any other is held.
func hold_rider(kind: Hold, on: bool) -> void:
	if on:
		_held[kind] = true
	else:
		_held.erase(kind)
	_apply_holds()


## Whether hold kind is held.
func is_held(kind: Hold) -> bool:
	return _held.has(kind)


## Whether anything but kind holds the rider: the elevator's question, which owns LIFT (scripts/secrets.gd).
func held_besides(kind: Hold) -> bool:
	return _held.size() > int(_held.has(kind))


## The one place the rider's physics is switched: on only with no hold held. The walker, out on foot, and the others in
## an event ride on unless a hold on the whole ride is held (all but RIDER_ONLY).
func _apply_holds() -> void:
	var whole := false
	for k in _held:
		whole = whole or not k in RIDER_ONLY
	if rider:
		rider.set_physics_process(_held.is_empty())
	if on_foot:
		walker.set_physics_process(not whole)
	for o in others:
		o.rider.set_physics_process(not whole and not o.done)


## The one way into a State: writes it and applies its ENTER row, with how's keys over the row's where this transition
## does one differently. What else a transition does stays in its own function, in the order it had around the write.
## The state's hold replaces the last state's; holds that aren't a state's (a put-back's wait, the lift, ...) stay.
func enter(new_state: State, how := {}) -> void:
	state = new_state
	var row: Dictionary = ENTER[new_state].merged(how, true)
	for k in STATE_HOLDS:
		_held.erase(k)
	if row.hold != null:
		_held[row.hold] = true
	_apply_holds()
	apply_time_scale()
	if row.free_cam != null and free_cam:
		free_cam.set_process(row.free_cam)
	if row.camera != null:
		var cam: Camera3D = free_cam if row.camera == "free" else ((mode.camera() if mode else null) if row.camera == "scope" else chase)
		if cam:
			use_camera(cam)
	if row.riding != null:
		hud.riding.visible = row.riding


## Makes cam the camera that looks, and has the terrain build round it: the one place the two go together. snap puts the
## chase camera behind the rider in between, as placing the rider does (respawn(), free_ride_mode.gd's _place_free_ride()).
func use_camera(cam: Camera3D, snap := false) -> void:
	cam.make_current()
	if snap:
		cam.snap()
	if terrain:
		terrain.set_camera(cam)


## Who drives the rider (Driver), and what goes beside it: the one place rider.driver is written. Each kind writes what its
## callers wrote beside rider.driver, in the order they wrote it.
func set_driver(kind: Driver) -> void:
	match kind:
		Driver.NONE:
			autopilot = null
			rider.driver = null
		Driver.KEYS:
			autopilot = null
			autopilot_on = false
			rider.driver = keys
		Driver.AUTO:
			autopilot = mode.pilot() if mode else new_autopilot()
			autopilot_on = true
			rider.driver = autopilot
		Driver.IN:
			rider.driver = null
		Driver.STOP:
			stopping = true
			rider.driver = null
		Driver.GO:
			stopping = false
			rider.driver = autopilot if autopilot else keys
		Driver.MAT:
			stopping = false
			rider.driver = null


## The HUD's lines (scripts/hud.gd): the mode's own (ride_mode.gd's hud()), or a timed run's, and then the trick line.
func _update_hud() -> void:
	if mode:
		mode.hud(hud)
		return
	hud.run_line(course.name)
	hud.progress_line()
	hud.ghost_gap()
	hud.positions.text = ""
	hud.update_trick()


func _load_best() -> void:
	var d = WholeFile.read_json(save_dir.path_join(BEST_FILE))
	if d is Dictionary:
		best = d
		Bests.migrate_boost_marks(best)


func _save_best() -> void:
	WholeFile.write(save_dir.path_join(BEST_FILE), JSON.stringify(best))


## The markers (scripts/markers.gd) for the line about to be ridden: the mode's own, or the course's gates and banners.
func _build_markers() -> void:
	markers.clear()
	if mode:
		mode.markers(markers)
	else:
		markers.course(course, terrain)


## The first gate past arc length t.
func _gate_after(t: float) -> int:
	if course == null:
		return 0
	var i := 0
	while i < course.gates.size() and course.gates[i] <= t:
		i += 1
	return i


## Counts the gates the rider has just gone by: through one within SLALOM_HALF_W of the line, else missed.
func _pass_gates(offset: float) -> void:
	while next_gate < course.gates.size() and s >= course.gates[next_gate]:
		if absf(offset) > Events.SLALOM_HALF_W:
			missed += 1
		next_gate += 1


## A landing: the judges' scoring takes it, then the format, then the trick line says how it went.
func _on_landed(l: Dictionary) -> void:
	var paid: int = scoring.landed(l)
	if mode:
		mode.landed(l)
	hud.landed(l, paid)


## A fall: the scoring takes it, then the format, then the trick line says what it was into.
func _on_crashed(c: Dictionary) -> void:
	scoring.crashed(c)
	if mode:
		mode.crashed(c)
	hud.crashed(c)


## The career file's key for event e on the rider of that kind: the event's id on its default rider or
## where it has none of its own, else with the kind after it, so each rider keeps its own best.
func career_id(e: Dictionary, kind: String) -> String:
	var kinds: Array = e.get("riders", [])
	return e.id if kinds.is_empty() or kind == "" or kind == kinds[0] else "%s_%s" % [e.id, kind]


func course_named(n: String):
	for c in courses:
		if c.name == n:
			return c
	return null


## Starts event e (events.json) at its first stage. kind: the rider of its own to ride it on, its default
## if not given; an event without its own rides on the picker's. Its format's file is the mode (ride_mode.gd's start()).
func start_event(e: Dictionary, kind := "") -> void:
	var c = course_named(e.get("course", ""))
	if c == null:
		return
	end_event()
	active_event = e
	if e.has("riders"):
		event_rider = kind if kind != "" else String(e.riders[0])
		_use_profile(event_rider)
	mode = {"biathlon": biathlon_ride, "survival": survival_ride, "cross": race_ride, "race": race_ride,
			"freeride": freeride_ride}.get(e.format, judged_ride)
	stage = e.format
	_event_course = mode.start(e, c)
	start_stage()


## Rides the event's next stage: the count at the start, the rider and the others in place (ride_mode.gd's start_stage()).
func start_stage() -> void:
	_result = Result.RIDING
	player_finish = INF
	_clear_others()
	start_run(_event_course)
	mode.start_stage()
	_apply_holds()  # the others just placed, held with the rider by the count's hold
	chase.snap()


func _clear_others() -> void:
	for o in others:
		o.rider.set_physics_process(false)
		o.rider.driver = null
		o.rider.visible = false
	others.clear()


## The event, or the free-ride, let go: on every new start and at the menu, whatever was ridden.
func end_event() -> void:
	_event_assists = []
	_finish_wait = -1.0
	ghosts.stop()  # a run left, into a free-ride or another event: its recording and its ghost go with it
	_clear_others()
	free_ride_mode.stop()  # the walker, the cross-country plank, the session, the put-back's wait, the heli and the map
	if event_rider != "":
		event_rider = ""
		_use_profile(_picked_kind)
	active_event = {}
	stage = ""
	trick_run = false
	if mode:  # the format's own state, its holds, its HUD and the rifle, let go together (ride_mode.gd's end())
		mode.end()
		mode = null
	biathlon = null  # and a race or a run handed in with no event (test_sound.gd's), as every event's end cleared them
	survival = null
	free_ride_mode.set_lapse(1)  # a survival's slow time, and a free-ride's lapse
	tour_allowed = false  # and with it the step-up's budget
	stopping = false
	_result = Result.RIDING
	autopilot_on = false


## P's pilot for the line: the autopilot, or a rival's bot on its racing line where autopilot_limits says so, looking
## through an event's ground strip (race_ride.gd's).
func new_autopilot():
	if autopilot_limits.is_empty():
		var plain = Autopilot.new(course)
		plain.through = race_ride.through_ground()
		return plain
	var lines = race_ride.rival_lines()
	var bot = Rivals.Bot.new(lines.line(autopilot_limits.line, autopilot_limits.side))
	bot.a_lat = autopilot_limits.a_lat
	bot.v_cap = autopilot_limits.v_cap
	bot.through = race_ride.through_ground()
	lines.prepare(bot, rider, autopilot_limits.line, autopilot_limits.side)
	return bot


func _toggle_autopilot() -> void:
	if on_foot:
		walker.toggle_pilot(free_ride_seed if free_ride_seed >= 0 else Time.get_ticks_usec())
		return
	if rider.on_skins() or rider.changing_over():  # it plans with a riding plank's numbers
		return
	set_driver(Driver.KEYS if autopilot else Driver.AUTO)
	if autopilot:
		autopilot.s = s  # P mid-run: the pilot takes up where the rider is
	elif mode:
		mode.keys_back()


## Enter after a run: the same run again, the event's next stage, or the event again once it is over.
func _next() -> void:
	if active_event.is_empty():
		start_run(course)
	elif _result == Result.OVER:
		restart_event()
	elif _result == Result.READY_NEXT:
		start_stage()


## What a run is kept and raced under: a line and a rider, whether timed or an event's (ride_mode.gd's ghost_key()).
func _ghost_key() -> String:
	return mode.ghost_key() if mode else best_key(course)


## Once the rider and the others are in: the stage's result, and the event's when it is the last. Each format's result
## returns whether the event is over.
func _stage_result() -> void:
	if mode.waits():
		return
	_event_assists = event_used()  # a stage's result is taken: what it used now counts for the event, not at the line
	var over: bool = mode.result()
	_result = Result.OVER if over else Result.READY_NEXT
	if over:
		career.save()
		hud.middle.text += "\nEnter: again   Esc: events"
	else:
		hud.middle.text += "\nEnter: next   Esc: events"


## Whether B may board a bus here (scripts/maps.gd asks), the owner's call of 2026-11-06: from the run menu, or a free-ride
## (free_ride_mode.gd's boards_bus()). Not in a run's count, the run or at its finish, never in an event, nor with the map,
## the heli or a page over the menu up. The menu's bus buttons are its own.
func can_take_bus() -> bool:
	if free_ride_mode.map_shown():
		return false
	if state == State.MENU:
		return picker.visible
	return free_ride_mode.boards_bus()


## The bus has the ride while it loads the next map (on), or has broken down and been let go (off): the rider, or the
## walker, and the clock stand still, and then go on as they were.
func hold_for_bus(on: bool) -> void:
	_bus_hold = on
	if on:
		free_ride_mode.board_bus()
	hold_rider(Hold.BUS, on)


## The autopilot takes the rider on again after braking for the mat or a shuttle.
func stop_stopping() -> void:
	if stopping:
		rider.brake = false
		set_driver(Driver.GO)


## Puts the rider at the start of line c, going: the clock runs on. P's choice gets a pilot made for the line, as at a
## stage's start (the mode's pilot(), with the event's autopilot_limits).
func set_line(c, window: float) -> void:
	course = c
	_locate_m = window
	low_y = INF
	for p in c.points:
		low_y = minf(low_y, p.y)
	checkpoint = 0.0
	var kept := respawns
	set_driver(Driver.AUTO if autopilot_on else Driver.KEYS)
	respawn(0.0)
	respawns = kept


## A level-up may be slowing time when the map is left, by the bus or at the end, and a save may still be due. A quit from
## any state comes through here: it frees the tree, paused or not.
func _exit_tree() -> void:
	free_ride_mode.lapse = 1
	apply_time_scale(true)
	if career:
		career.flush()
