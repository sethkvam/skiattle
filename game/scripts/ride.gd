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
## (scripts/maps.gd); B at a bus stop boards too.
##
## Above the runs the menu lists the events by venue (events.json, scripts/events.gd): a cross
## seeds a bracket from a timed qualification run and races heats of four against rivals (scripts/rivals.gd),
## with the heat's places on the HUD; a race rides a run against three rivals to a finish order; a judged event rides its runs and takes
## simulated judges' scores (scripts/judging.gd); a freeride rides a face from a start gate to a finish
## arch, with no line to keep to, and is judged the Freeride World Tour's way; a biathlon skis loops, stops on the mat to shoot and skis a penalty loop per
## target left standing (scripts/biathlon.gd); a banked slalom takes the faster of two timed runs, a
## run that misses a gate not counting; a survival rides among zombies with the guns on automatic
## until they kill you (scripts/survival.gd). Medals and best results go in the career file
## (Events.career_path). Each run is recorded, and the fastest on each line and rider rides alongside the
## next as a ghost (scripts/ghost.gd).
##
## Each run has a Trick variant beside it, scored instead of timed, as SSX Tricky's Showoff is: tricks
## chain into combos and the best score goes beside the best time (scripts/scoring.gd). On a timed run
## and a cross, tricks fill the boost meter, and Q (the pad's D-pad right) spends it as thrust.
##
## Over the rider picker the menu offers free-ride (scripts/free_ride.gd): no course and no line to keep
## to, from anywhere picked on the map (scripts/map_overlay.gd). Off the map or sunk goes back to the
## nearest street or piste, and riding into an event's gate starts the event; leaving that comes back.
## F steps out of the bindings there, to walk, climb and click back in anywhere (scripts/walker.gd).
##
## Keys (and pad): A/D or arrows steer (left stick); W tucks, or pushes when slow (right trigger);
## S brakes (left trigger); Space jumps, held to charge (A); R back to the last checkpoint (Y);
## Esc pauses (Start; scripts/pause_menu.gd, with scripts/controls_page.gd listing all of these);
## Tab flies the free camera; P lets the autopilot ride. In the air, J/L
## spin and I/K flip (right stick), Shift grabs (right shoulder); the HUD names the tricks and how
## each landing went (rider.gd's `landed` and `crashed`). On a rail, A/D lean against the balance
## the HUD shows, and Space jumps off. On a biathlon's mat A/D and W/S aim, Shift holds the breath
## and Space fires. In a survival 1, 2 and 3 (the pad's D-pad left, down and right) take a level-up's
## choices. In a free-ride G opens the map, P lets the autopilot steer at random and H phones a heli
## (scripts/heli.gd), and Space skips its flight. On skis or a splitboard T changes over to skins and back;
## on skins W walks. A free-ride can start on skins (tour_from()), gives the step-up a budget of height (STEP_UP_M), and
## runs time faster walking straight on skins (the time lapse, _follow_lapse()).
## F steps out of the bindings when about stopped, and clicks back in. On foot W/S walk, A/D turn, and Space
## mantles a ledge, takes hold of a wall, or lets go of it. On a wall W/S go up and down, and A/D along it.
##
## This file keeps the state machine, the course, the rider, the checkpoints and the drivers (task P3). The HUD is
## scripts/hud.gd, the run picker scripts/run_picker.gd, the markers scripts/markers.gd; a format with a file of its own
## (scripts/ride_mode.gd: the biathlon's scripts/biathlon_ride.gd, the survival's scripts/survival_ride.gd) is `mode`
## while its event runs, and answers what this file asks of it.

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
const Judging = preload("res://scripts/judging.gd")
const FreeRide = preload("res://scripts/free_ride.gd")
const MapOverlay = preload("res://scripts/map_overlay.gd")
const SpotBook = preload("res://scripts/spot_book.gd")
const Secrets = preload("res://scripts/secrets.gd")
const Heli = preload("res://scripts/heli.gd")
const Walker = preload("res://scripts/walker.gd")
const Ghost = preload("res://scripts/ghost.gd")
const Rivals = preload("res://scripts/rivals.gd")
const Hud = preload("res://scripts/hud.gd")
const RunPicker = preload("res://scripts/run_picker.gd")
const Markers = preload("res://scripts/markers.gd")
const BiathlonRide = preload("res://scripts/biathlon_ride.gd")
const SurvivalRide = preload("res://scripts/survival_ride.gd")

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
const LANE_M := 2.5         # m between a heat's riders at the start
const GROUND_HALF_W := 64.0 # m either side of a cross's line that has ground for every rider (past OFF_RESET_M)
const FINISH_HALF_W := 20.0 # m either side of a freeride's finish arch that counts as through it
const ARCH_Y_M := 15.0      # m over or under the arch that counts as through it
const OUT_S := 10.0         # s another rider may stand still before it is out of the heat (test_runs.gd's ABANDON_S)
const SHUTTLE_PAUSE_S := 0.5  # s the rider waits at a shuttle's drop while Terrain3D builds the ground there (test_runs.gd's 30 frames)
const FREE_COUNT_S := 1.0   # s before a free-ride starts, while Terrain3D builds the ground there
const FINISH_WAIT_S := 5.0  # s a Trick run crossed mid-trick waits for it to end: 3.5 times the 1.4 s of air off a charged jump (scoring.gd)
const STEP_UP_M := 10.0     # m of height W steps up in a free-ride before skins are the way on (rider.gd's climb_budget); a choice
const LAPSE_MAX := 16       # the most the time lapse on skins runs simulated time to the real: a power of two, so each tick stays 1/60 s
const LAPSE_RAMP_S := 0.25  # real s between its doublings: from 1 to LAPSE_MAX in a second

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
##   PUT_BACK: a free-ride's put-back waiting for the ground there (_free_pause).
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
## (respawn(), _place_free_ride()), the mat puts its scope on once it has made it (biathlon_ride.gd's start_bout()), and
## heli.gd flies a camera of its own, with its own line and key in place of the riding HUD's.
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
##   AUTO: a new pilot (_new_pilot()), P on.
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
var _keys: Object = Keys.new()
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
var _timed_bests := {}     # a banked slalom's or timed event's runs so far: category -> [time, assists]
var _finish_wait := -1.0   # s a Trick run has waited past the line for its trick to end; below 0, not waiting
var _bus_hold := false     # the bus is loading the next map (scripts/maps.gd): the ride stands still under its screen
var panel                  # Judging: the judged event's judges
var judge_seed := -1       # the judges' seed; below 0 a new one each event
var _judge_spots: Array = []  # where the judged event's jumps land
var spot_book              # scripts/spot_book.gd: the street spots found, kept in the career file


class Keys:
	var shoots := true  # scripts/web.gd's dot shows where a web would stick, for a player and not a bot

	func drive(r, _delta: float) -> void:
		r.steer = Input.get_axis("ride_left", "ride_right")
		r.tuck = Input.is_action_pressed("ride_tuck") or Input.is_action_pressed("ride_boost")
		r.brake = Input.is_action_pressed("ride_brake")
		r.jump = Input.is_action_pressed("ride_jump")
		r.spin = Input.get_axis("ride_spin_left", "ride_spin_right")
		r.flip = Input.get_axis("ride_flip_back", "ride_flip_front")
		r.grab = Input.is_action_pressed("ride_grab")
		r.wall_ride = Input.is_action_pressed("ride_wall")
		r.web = Input.is_action_pressed("ride_web")
		r.deck_flip = int(Input.is_action_pressed("ride_kickflip")) - int(Input.is_action_pressed("ride_heelflip"))
		r.deck_shove = 2 if Input.is_action_pressed("ride_shove_360") else int(Input.is_action_pressed("ride_shove"))


func _ready() -> void:
	_setup.call_deferred()


func _setup() -> void:
	_add_actions()
	_add_trick_actions()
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
		score_hook = _judge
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
		start_free_ride(maps.arrival_stop(), Vector3.ZERO, maps.on_skins)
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


func _add_actions() -> void:
	var keys := {"ride_left": [KEY_A, KEY_LEFT], "ride_right": [KEY_D, KEY_RIGHT], "ride_tuck": [KEY_W, KEY_UP],
			"ride_brake": [KEY_S, KEY_DOWN], "ride_jump": [KEY_SPACE], "ride_reset": [KEY_R],
			"ride_menu": [KEY_ESCAPE], "ride_free": [KEY_TAB], "ride_autopilot": [KEY_P], "ride_boost": [KEY_Q], "ride_map": [KEY_G], "ride_heli": [KEY_H], "ride_foot": [KEY_F]}
	var pad_buttons := {"ride_jump": JOY_BUTTON_A, "ride_reset": JOY_BUTTON_Y, "ride_menu": JOY_BUTTON_START,
			"ride_boost": JOY_BUTTON_DPAD_RIGHT, "ride_map": JOY_BUTTON_BACK, "ride_heli": JOY_BUTTON_DPAD_LEFT, "ride_foot": JOY_BUTTON_LEFT_STICK}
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
	if state == State.HELI:
		if heli and event.is_action_pressed("ride_jump"):
			heli.skip()
		return
	if state == State.MENU:
		if _overlay and _overlay.picking:  # the map has the keys: a run mustn't start under it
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
	elif event.is_action_pressed("ride_map") and free_ride:
		map_overlay().show_map(not _overlay.visible)
	elif event.is_action_pressed("ride_heli") and free_ride and state == State.RIDE:
		phone_heli()
	elif event.is_action_pressed("ride_foot") and free_ride and state == State.RIDE:
		_toggle_foot()
	elif event.is_action_pressed("ride_reset") and state == State.RIDE:
		if free_ride:
			_free_ride_back("asked")
		elif active_event.get("format", "") == "freeride":
			_start_stage()  # no checkpoints on a face: the run starts again at the gate
		elif mode:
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
	_follow_lapse(delta)
	if rider and rider.driver != _keys:  # only the keys hold a web: the autopilot, or a run's end, lets go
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
				if scoring.watch and active_event.get("format", "") != "freeride":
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


func _follow(delta: float) -> void:
	if free_ride:
		_follow_free_ride(delta)
		return
	var at: Dictionary = course.locate(rider.global_position, s, _locate_m)
	if not (mode and mode.holds_s(at)):
		s = at.s
	_follow_others(delta)
	if _result == Result.WAITING:
		_stage_result()
	if state == State.RIDE:
		clock += delta
		ghosts.tick(rider, clock, delta)
		if active_event.get("format", "") == "freeride":
			_follow_freeride()
			return
		if mode and mode.follow(delta, at):
			return
		pass_checkpoints()
		_pass_gates(at.offset)
		if s >= course.length - 3.0 or _finish_wait >= 0.0:
			if not _waits_for_trick(delta):
				finish()
			return
		if _riding == "heat" and _all_others_in():  # the rest are in: last, wherever the rider is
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


## Rides a timed run, or an event's stage (_start_stage()), on course c: the count at its start.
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
	scoring.begin(_score_mode(), Judging.Watch.new(_judge_spots) if judged is Events.Judged else null)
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


## A stage's result is taken: what it used now counts for the event. Not at the line: a stage restarted from the
## pause while the others still ride leaves nothing, as one restarted before the line does.
func _note_assists() -> void:
	_event_assists = event_used()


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


## What this run scores and what the meter may do: a Trick run is scored, and a race (a timed run, or
## a cross's qualification and heats) spends the meter, as SSX Tricky's Race and Showoff divide a course.
func _score_mode() -> String:
	if active_event.is_empty():
		return "trick" if trick_run else "race"
	if mode:
		return mode.score_mode()
	return "race" if active_event.format == "cross" else ""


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
	_set_lapse(1)  # the lapse ends; the time scale is the project's in FREE, and a survival's slow time comes back after it
	free_cam.global_transform = chase.global_transform
	enter(State.FREE)


## Esc or Start: a run under way pauses, and so does a free-ride, with the map closed. After a run it is
## back to the runs, with the question first in an event not yet over, which that forfeits. From the free
## camera, to what it left and on from there.
func _menu_key() -> void:
	if state == State.FREE:
		_toggle_free()
	if _overlay:
		_overlay.show_map(false)
	if state != State.DONE or _result == Result.WAITING:
		_open_pause()
	elif active_event.is_empty() or _result == Result.OVER:
		_leave()
	else:
		_open_pause(true)


## The panel, whose way out names where it goes: an event ridden into at its gate goes back to the free-ride.
func _open_pause(only_ask := false) -> void:
	if lapse != 1:
		_set_lapse(1)
	_pause.back_label = "Back to the free-ride" if _hub_return else "Back to the runs"
	_pause.open(active_event.get("name", ""), only_ask)


## The pause's way out: back to the free-ride an event was ridden into from, or to the runs.
func _leave() -> void:
	if _hub_return:
		_back_to_hub()
	else:
		_show_menu()


## The pause's Restart: the run again, or the event's stage. A format with a file of its own says (ride_mode.gd's
## restart(): a biathlon and a survival are one stage, whose state is in its Biathlon.Race or its Survival.Run, so they
## start again from the top). A free-ride has no course: it starts again from where it started, with the clock and the
## distance back at nothing.
func _restart() -> void:
	if free_ride:
		start_free_ride(_free_from, _free_dir, _free_skins)
	elif active_event.is_empty():
		start_run(course)
	elif mode:
		mode.restart()
	else:
		_start_stage()


## The event being ridden again from its first stage, on the rider it was ridden on.
func restart_event() -> void:
	start_event(active_event, _event_rider)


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
	_end_event()
	_hub_return = false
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
## it as it starts and _end_event() clears it, and the step-up's budget goes with it: STEP_UP_M, or none (INF).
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


## Starts the rider at pos already on skins, for a free-ride begun below the snow it came for: a bus
## stop, or a run's foot. In a free-ride the gates round pos wait till it has left them, as at any start. Returns false,
## riding, on a plank with no skins.
func tour_from(pos: Vector3, facing: Vector3) -> bool:
	rider.place(pos, facing)
	if free_ride:
		free_ride.settle(pos)
	return rider.put_on_skins()


var lapse := 1                 # simulated s a real second just now: over 1 only walking straight on skins in a free-ride
var _lapse_s := 0.0            # real s since it last doubled


## The time lapse (task D4): walking straight on skins with W in a free-ride, the climb passes faster, doubling every
## LAPSE_RAMP_S of real time up to LAPSE_MAX. Steering, S, W let go, leaving the snow (a walk off a ledge keeps its stride
## in the air), anything off skins or out of the ride brings real time back at once, so a kick turn turns at the speed it
## is steered and a fall falls at its own. A survival's slow time is never in a free-ride.
func _follow_lapse(delta: float) -> void:
	var on: bool = free_ride != null and state == State.RIDE and not on_foot and _free_pause <= 0.0 and rider.driver == _keys \
			and rider.on_snow and rider.walking() and rider.tuck and rider.steer == 0.0 and not rider.brake
	if not on:
		if lapse != 1:
			_set_lapse(1)
		return
	_lapse_s += delta / lapse
	if _lapse_s >= LAPSE_RAMP_S and lapse < LAPSE_MAX:
		_set_lapse(lapse * 2)


## Runs k simulated seconds to a real one (apply_time_scale()). k = 1 is the project's time.
func _set_lapse(k: int) -> void:
	lapse = k
	_lapse_s = 0.0
	apply_time_scale()


## The one place the time scale is written (task I6), worked out from the state, the pause and what the mode asks for,
## and called on every change of them: a state entered, the pause panel's view, the lapse, a survival's tick.
##   The pause panel, its controls page and the free camera run in the project's time (1), and so does leaving the map
##     (out: the bus, a quit), whatever the ride was doing.
##   Riding a format that asks for its own (ride_mode.gd's time_scale(): a survival's level-up's slow time, Survival.Run's
##     speed), that, which comes back as it was after any of those.
##   Otherwise the skins' lapse (_follow_lapse()). Engine.time_scale alone would make each physics step k times as long,
##     so the ticks a second go up with it and each step stays the project's (exactly, k being a power of two); up to
##     twice the ticks a frame needs at 60 frames a second may run in one before Godot stops catching up.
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
		k = lapse
		ticks = lapse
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
## chase camera behind the rider in between, as placing the rider does (respawn(), _place_free_ride()).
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
			rider.driver = _keys
		Driver.AUTO:
			autopilot = _new_pilot()
			autopilot_on = true
			rider.driver = autopilot
		Driver.IN:
			rider.driver = null
		Driver.STOP:
			stopping = true
			rider.driver = null
		Driver.GO:
			stopping = false
			rider.driver = autopilot if autopilot else _keys
		Driver.MAT:
			stopping = false
			rider.driver = null


## The HUD's lines (scripts/hud.gd): a format's own (ride_mode.gd's hud()), a free-ride's, or a line's with the heat's
## places, and then the trick line.
func _update_hud() -> void:
	if mode:
		mode.hud(hud)
		return
	if free_ride:
		hud.update_free_ride()
	else:
		hud.run_line(hud.line_title())
		hud.progress_line()
		hud.ghost_gap()
		_update_positions()
	hud.update_trick()


func _load_best() -> void:
	var d = WholeFile.read_json(save_dir.path_join(BEST_FILE))
	if d is Dictionary:
		best = d
		Bests.migrate_boost_marks(best)


func _save_best() -> void:
	WholeFile.write(save_dir.path_join(BEST_FILE), JSON.stringify(best))


## The markers (scripts/markers.gd) for the line about to be ridden: a format's own, a freeride's gate and arch, or the
## course's gates and banners.
func _build_markers() -> void:
	markers.clear()
	if mode:
		mode.markers(markers)
		return
	if active_event.get("format", "") == "freeride":  # a face has no line to mark: the gate and the arch
		markers.banner(course, active_event.get("gate_s_m", 0.0), "START", Color(0.1, 0.6, 0.2))
		markers.banner(course, active_event.get("arch_s_m", course.length), "FINISH", Color(0.85, 0.1, 0.1), FINISH_HALF_W)
		return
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


## The trick keys: J/L spin, I/K flip forward and back, Shift grabs (with W the tips, with S the
## tails), E rides a wall, C holds a web; on a pad the right stick, the right shoulder, the left
## shoulder and a click of the right stick.
func _add_trick_actions() -> void:
	var keys := {"ride_spin_left": KEY_J, "ride_spin_right": KEY_L, "ride_flip_front": KEY_I,
			"ride_flip_back": KEY_K, "ride_grab": KEY_SHIFT, "ride_wall": KEY_E, "ride_kickflip": KEY_U, "ride_heelflip": KEY_O,
			"ride_shove": KEY_M, "ride_shove_360": KEY_N, "ride_skins": KEY_T, "ride_web": KEY_C}
	var pad_axes := {"ride_spin_left": [JOY_AXIS_RIGHT_X, -1.0], "ride_spin_right": [JOY_AXIS_RIGHT_X, 1.0],
			"ride_flip_front": [JOY_AXIS_RIGHT_Y, -1.0], "ride_flip_back": [JOY_AXIS_RIGHT_Y, 1.0]}
	var pad_buttons := {"ride_grab": JOY_BUTTON_RIGHT_SHOULDER, "ride_kickflip": JOY_BUTTON_B, "ride_heelflip": JOY_BUTTON_X,
			"ride_shove": JOY_BUTTON_LEFT_SHOULDER, "ride_wall": JOY_BUTTON_LEFT_SHOULDER, "ride_shove_360": JOY_BUTTON_DPAD_UP,
			"ride_skins": JOY_BUTTON_DPAD_DOWN, "ride_web": JOY_BUTTON_RIGHT_STICK}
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
			b.button_index = pad_buttons[action]
			InputMap.action_add_event(action, b)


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


var ghosts                     # Ghost.Keeper: records each run and draws the best one
## P's autopilot on a rival's terms, {a_lat, v_cap, line, side}, instead of its own. A test sets it, to ride with them.
var autopilot_limits := {}
## The seed of a cross's draw and form; a test sets it, else a new one each time.
var bracket_seed := -1
var events_data := {}          # events.json (Events.load_file())
var active_event: Dictionary = {}  # the event being ridden; {} on a timed run
var stage := ""                # its stage: "qualification", "heat" or "run"
var career                     # Events.Career: medals and best results
var bracket                    # Events.Bracket of the cross being ridden
var heat: Dictionary = {}      # the bracket's heat being ridden
var judged                     # Events.Judged of the judged event being ridden
## The other riders on the course: [{id, name, cap, seen, rider, bot, s, t, still, done, finish, touched}].
var others: Array = []
var respawns := 0              # times the rider has been put back on the line this stage
## Scores a judged run: takes {event, run, time_s, landings, crashes, trick} and what Judging.Watch saw,
## gives a score or null. The judges (_judge) unless a test scripts its own.
var score_hook: Callable
var _event_course = null
var _ground: StaticBody3D
var _pool: Array = []          # Rider nodes for the others, made once
var _lines := {}               # a line's name and range (_lines_key()) -> its Rivals.Lines, one set a line for the session
var autopilot_on := false     # P's choice: an event keeps it from stage to stage (set_driver())
var player_finish := INF
var _result := Result.RIDING   # the stage's result (Result): set by _start_stage(), finish() and _stage_result()
var _riding := ""              # the stage the riders on the course are riding (stage moves on first)
var arch := Vector3.ZERO      # a freeride's finish arch, on the snow, and the way through it
var arch_dir := Vector3.FORWARD
var gate_y := 0.0
var next_gate := 0            # the next of a slalom's gates (course.gates)
var missed := 0               # the gates this run has missed
var _event_rider := ""         # the kind this event puts the rider on, or "" for the picker's


func _judge(run: Dictionary) -> Variant:
	return panel.score(run)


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


## The line event e rides: its course, or the stretch s0_m to s1_m of it if it names one.
func _ridden_line(e: Dictionary, c):
	return Events.slice(c, e.get("s0_m", 0.0), e.s1_m) if e.has("s1_m") else c


## Starts event e (events.json) at its first stage. kind: the rider of its own to ride it on, its default
## if not given; an event without its own rides on the picker's.
func start_event(e: Dictionary, kind := "") -> void:
	var c = course_named(e.get("course", ""))
	if c == null:
		return
	_end_event()
	active_event = e
	if e.format in ["slopestyle", "big_air", "freeride"]:
		panel = Judging.new(judge_seed if judge_seed >= 0 else randi(), career.tricks)
		_judge_spots = Judging.landings_of(Features.load_data(), e.format.replace("_", " "))
	if e.has("riders"):
		_event_rider = kind if kind != "" else String(e.riders[0])
		_use_profile(_event_rider)
	mode = {"biathlon": biathlon_ride, "survival": survival_ride}.get(e.format)
	if mode:
		_event_course = mode.start(e, c)
		stage = e.format
		_start_stage()
		return
	match e.format:
		"banked_slalom", "timed":
			_event_course = c
			judged = Events.TimedRuns.new(Events.RUNS[e.format])
			stage = "run"
		"cross":
			_event_course = _ridden_line(e, c)
			bracket = Events.Bracket.new(Events.field(events_data.get("cross_field", {}), events_data.get("rivals", [])),
					hash(e.id) ^ (bracket_seed if bracket_seed >= 0 else Time.get_ticks_usec()))
			stage = "qualification"
			_lay_ground()
		"race":
			_event_course = _ridden_line(e, c)
			stage = "race"
			_lay_ground()
		"freeride":
			_event_course = c  # the whole line, for the autopilot; the arch ends the run
			judged = Events.Judged.new(e.format, score_hook)
			stage = "run"
		_:
			_event_course = _ridden_line(e, c)
			judged = Events.Judged.new(e.format, score_hook)
			stage = "run"
	_start_stage()


## Rides the event's next stage: the count at the start, the rider and the others in place.
func _start_stage() -> void:
	_result = Result.RIDING
	player_finish = INF
	_riding = stage
	_clear_others()
	start_run(_event_course)
	match stage:
		"qualification":
			# FIS rides it one at a time. The rivals ride it unseen alongside: the field's times.
			for id in bracket.riders:
				if id != Events.PLAYER:
					_add_other(bracket.riders[id], 0.0, false)
		"heat":
			heat = bracket.heat_of(Events.PLAYER)
			_add_lanes(heat.riders.map(func(id): return bracket.riders[id]))
		"race":
			var field := [{"id": Events.PLAYER}]
			var roster := Rivals.roster(events_data)
			for id in events_data.get("race_rivals", []):
				field.append(roster[id])
			_add_lanes(field)
	if active_event.format == "freeride":
		var gate: float = active_event.get("gate_s_m", 0.0)
		var arch_s: float = active_event.get("arch_s_m", course.length)
		respawn(gate)
		respawns = 0
		gate_y = course.point_at(gate).y - 1.0
		arch = course.point_at(arch_s) + Vector3.DOWN * 1.0
		arch_dir = course.direction_at(arch_s)
	if mode:
		mode.start_stage()
	_apply_holds()  # the others just placed, held with the rider by the count's hold
	chase.snap()


## Puts rider r at arc length at, off m right of the line, on what is under it, facing along the line.
func _place(r: CharacterBody3D, at: float, off: float) -> void:
	var d: Vector3 = course.direction_at(at + 3.0)
	var q: Vector3 = course.point_at(at) + d.cross(Vector3.UP) * off
	var y: float = q.y - 0.85  # course points sit 1 m over the snow
	var ray := PhysicsRayQueryParameters3D.create(q + Vector3.UP * 3.0, q + Vector3.DOWN * 10.0, 1)
	var hit := rider.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		y = hit.position.y + 0.15
	r.place(Vector3(q.x, y, q.z), d)


## The field side by side at the start, in lanes left to right: the rider where it's among them.
func _add_lanes(field: Array) -> void:
	var lanes: Array = _rival_lines().lanes(field.size())
	for i in field.size():
		if field[i].id == Events.PLAYER:
			_place(rider, 0.0, lanes[i])
		else:
			_add_other(field[i], lanes[i], true)


## The racing lines of the course being ridden, read once a line: by its name and range, not the course, as a sliced line
## (Events.slice()) is a new course on every start. Their readings look through the ground strip laid for this start,
## not the one laid when they were first read, which _end_event() has freed since.
func _rival_lines():
	var key := _lines_key(course)
	if not _lines.has(key):
		_lines[key] = Rivals.Lines.new(course, get_parent(), rider.get_world_3d().direct_space_state, _through_ground())
	var lines = _lines[key]
	lines.look_through(_through_ground())
	return lines


## A line's name and where it runs: its ends, and its length. A slice of a run is the same line every time it is cut.
static func _lines_key(c) -> String:
	var a: Vector3 = c.points[0]
	var b: Vector3 = c.points[-1]
	return "%s %.1f %.1f %.1f %.1f %.1f" % [c.name, a.x, a.z, b.x, b.z, c.length]


## The event's ground strip, for what reads the snow: the terrain gives its heights, and truer.
func _through_ground() -> Array[RID]:
	var out: Array[RID] = []
	if _ground:
		out.append(_ground.get_rid())
	return out


## Ground for riders away from the camera, along the course the event rides.
func _lay_ground() -> void:
	if terrain:
		_ground = Events.ground_strip(terrain, _event_course, GROUND_HALF_W)
		get_parent().add_child(_ground)


## A rival on the course, off m right of the line at the start. seen: it rides with the rider, and can touch it.
func _add_other(rival: Dictionary, off: float, seen: bool) -> void:
	if others.size() == _pool.size():
		var n: CharacterBody3D = Rider.new()
		n.name = "Rider%d" % (_pool.size() + 2)
		n.profile = profiles[0]  # the others ride skis whatever the rider picked: their limits were measured on skis (README, Ghosts and rivals)
		get_parent().add_child(n)
		var tag := Label3D.new()
		tag.name = "Tag"
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.position = Vector3(0.0, 2.3, 0.0)
		tag.font_size = 64
		tag.pixel_size = 0.008
		tag.outline_size = 12
		n.add_child(tag)
		n.set_physics_process(false)
		_pool.append(n)
	var r: CharacterBody3D = _pool[others.size()]
	var grudge: int = career.grudge(rival.id)
	var tag: Label3D = r.get_node("Tag")
	tag.text = rival.name
	tag.modulate = Color(1.0, 0.45, 0.35) if grudge > 0 else Color.WHITE
	r.visible = seen
	_place(r, 0.0, off)
	var lines = _rival_lines()
	var limits: Dictionary = Rivals.limits(rival, grudge)
	var bot = Rivals.Bot.new(lines.line(rival.line, rival.side))
	bot.a_lat = limits.a_lat
	bot.v_cap = limits.v_cap
	bot.through = _through_ground()
	if seen:
		bot.grudge = grudge
		bot.target = rider
	lines.prepare(bot, r, rival.line, rival.side)
	others.append({"id": rival.id, "name": rival.name, "cap": limits.v_cap, "seen": seen, "rider": r, "bot": bot, "s": 0.0,
			"t": 0.0, "still": 0.0, "done": false, "finish": INF, "touched": -INF})


func _clear_others() -> void:
	for o in others:
		o.rider.set_physics_process(false)
		o.rider.driver = null
		o.rider.visible = false
	others.clear()


func _end_event() -> void:
	_event_assists = []
	_timed_bests = {}
	_finish_wait = -1.0
	ghosts.stop()  # a run left, into a free-ride or another event: its recording and its ghost go with it
	_clear_others()
	_end_foot()
	if free_ride:
		rider.profile = profile  # the cross-country copy lasts as long as the ride
	free_ride = null
	hud.show_trick_keys()
	_free_pause = 0.0
	hold_rider(Hold.PUT_BACK, false)
	if heli:
		heli.stop()
		heli = null
	if maps:
		maps.held = false
	if _overlay:
		_overlay.show_map(false)
	if _event_rider != "":
		_event_rider = ""
		_use_profile(_picked_kind)
	if _ground:
		_ground.queue_free()
		_ground = null
	active_event = {}
	stage = ""
	_riding = ""
	bracket = null
	heat = {}
	judged = null
	panel = null
	trick_run = false
	if mode:  # the format's own state, its holds, its HUD and the rifle, let go together (ride_mode.gd's end())
		mode.end()
		mode = null
	biathlon = null  # and a race or a run handed in with no event (test_sound.gd's), as every event's end cleared them
	survival = null
	_set_lapse(1)  # a survival's slow time, and a free-ride's lapse
	tour_allowed = false  # and with it the step-up's budget
	stopping = false
	_result = Result.RIDING
	autopilot_on = false


func _new_autopilot():
	if autopilot_limits.is_empty():
		var plain = Autopilot.new(course)
		plain.through = _through_ground()
		return plain
	var lines = _rival_lines()
	var bot = Rivals.Bot.new(lines.line(autopilot_limits.line, autopilot_limits.side))
	bot.a_lat = autopilot_limits.a_lat
	bot.v_cap = autopilot_limits.v_cap
	bot.through = _through_ground()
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
	if free_ride and not autopilot:  # a gate the autopilot stood in waits till the keys ride out of it
		free_ride.settle(rider.global_position)


## Enter after a run: the same run again, the event's next stage, or the event again once it is over.
func _next() -> void:
	if active_event.is_empty():
		start_run(course)
	elif _result == Result.OVER:
		restart_event()
	elif _result == Result.READY_NEXT:
		_start_stage()


## The others' progress: in at the finish, out of the heat after OUT_S standing still or past
## test_runs.gd's time limit, and back on the line, as the rider is, after straying off it.
func _follow_others(delta: float) -> void:
	for o in others:
		if o.done:
			continue
		var r: CharacterBody3D = o.rider
		o.t += delta
		if o.seen and state == State.RIDE:
			_touch(o)
		var at: Dictionary = course.locate(r.global_position, o.s)
		o.s = at.s
		o.still = o.still + delta if r.velocity.length() < 0.6 else 0.0
		if o.s >= course.length - 3.0:
			o.finish = o.t
			_take_off(o)
		elif o.still > OUT_S or o.t > course.length / 2.0 + 120.0:
			_take_off(o)
		elif at.dist > OFF_RESET_M or r.global_position.y < low_y - 30.0:
			var back := floorf(o.s / CHECKPOINT_M) * CHECKPOINT_M
			_place(r, back, 0.0)
			o.bot.s = o.bot.course.locate(r.global_position).s
			o.s = back


## Rival o is in, or out: off the course, as courses end in front of buildings it would meet at racing speed.
func _take_off(o: Dictionary) -> void:
	o.done = true
	o.rider.driver = null
	o.rider.set_physics_process(false)
	o.rider.visible = false


## The rider and rival o, if they touch: whichever goes into the other faster knocks it down, and a rival you
## knock down holds it against you from the next stage on (Rivals.touch()).
func _touch(o: Dictionary) -> void:
	if clock - o.touched < Rivals.KNOCK_AGAIN_S:
		return
	var who: String = Rivals.touch(rider, o.rider, o.bot.grudge)  # what it started with: a knock counts from the next stage
	if who == "":
		return
	o.touched = clock
	if who == "other":
		var push: Vector3 = Rivals.knock_push(rider, o.rider)
		rider.velocity -= push
		o.rider.knock_down(Events.PLAYER, push)
		career.grudges[o.id] = career.grudge(o.id) + 1
		career.save()
		hud.say("You knocked %s down" % o.name)
	else:
		var push: Vector3 = Rivals.knock_push(o.rider, rider)
		o.rider.velocity -= push
		rider.knock_down(o.id, push)
		hud.say("%s knocked you down" % o.name)


## What a run is kept and raced under: a line and a rider, whether timed or an event's. A format with a file of its own
## says (ride_mode.gd's ghost_key(): a biathlon's is its own, a survival has no line to race). A freeride and a stretch of a
## course end somewhere else on it, so each has its own.
func _ghost_key() -> String:
	if mode:
		return mode.ghost_key()
	if active_event.get("format", "") == "freeride" or active_event.has("s1_m"):
		return "%s [%s]" % [active_event.id, profile.name]
	return best_key(course)


func _all_others_in() -> bool:
	for o in others:
		if not o.done:
			return false
	return true


## A freeride ends through the arch: across its plane, within FINISH_HALF_W of it and ARCH_Y_M of
## its height. Straying from the line puts nobody back; only falling out of the map does, to the gate.
func _follow_freeride() -> void:
	var d := rider.global_position - arch
	if d.dot(arch_dir) >= 0.0 and absf(d.dot(arch_dir.cross(Vector3.UP))) <= FINISH_HALF_W and absf(d.y) <= ARCH_Y_M:
		finish()
		return
	if rider.global_position.y < arch.y - 60.0:
		_start_stage()
		return
	hud.middle.text = ""


## The heat's riders in order: in at the finish by time, then the rest by how far along they are.
func _heat_order() -> Array:
	var rows := [{"id": Events.PLAYER, "finish": player_finish, "s": s}]
	for o in others:
		rows.append({"id": o.id, "finish": o.finish, "s": o.s})
	rows.sort_custom(func(a, b): return a.finish < b.finish or a.finish == b.finish and a.s > b.s)
	return rows.map(func(r): return r.id)


## The heat's places under the speed, in a heat or a race; nothing otherwise.
func _update_positions() -> void:
	if not _riding in ["heat", "race"] or active_event.is_empty():
		hud.positions.text = ""
		return
	var lines := []
	var order := _heat_order()
	for i in order.size():
		var id: String = order[i]
		var t: float = player_finish if id == Events.PLAYER else _other(id).finish
		lines.append("%d  %s%s" % [i + 1, "You" if id == Events.PLAYER else _other(id).name, "  %s" % Hud.time(t) if t < INF else ""])
	hud.positions.text = "\n".join(PackedStringArray(lines))


func _other(id: String) -> Dictionary:
	for o in others:
		if o.id == id:
			return o
	return {}


## The stage's name, for the HUD's title and a judged run's result. A format with a file of its own titles its own HUD.
func stage_name() -> String:
	match stage:
		"qualification":
			return "qualification"
		"heat":
			return heat.get("name", "heat").to_lower()
		"race":
			return "%d rivals" % others.size()
		"run":
			var k: int = mini(judged.runs.size() + (0 if state == State.DONE else 1), judged.needed)
			return "run %d of %d" % [maxi(k, 1), judged.needed] if judged.needed > 1 else "run"
	return ""


## Once the rider and the others are in: the stage's result, and the event's when it is the last. Each format's result
## returns whether the event is over.
func _stage_result() -> void:
	if stage in ["qualification", "heat", "race"] and not _all_others_in():
		hud.middle.text = "%s\n%s" % [Hud.time(player_finish) if player_finish < INF else "Out", "the others are still riding"]
		return
	_note_assists()
	var over := false
	if mode:
		over = mode.result()
	else:
		match stage:
			"qualification":
				over = _qualified()
			"heat":
				over = _heat_ridden()
			"race":
				over = _race_ridden()
			"run":
				over = _judged_run()
	_result = Result.OVER if over else Result.READY_NEXT
	if over:
		career.save()
		hud.middle.text += "\nEnter: again   Esc: events"
	else:
		hud.middle.text += "\nEnter: next   Esc: events"


## The field seeded by the qualification: each rider's own time. The heats come next: the event goes on.
func _qualified() -> bool:
	var times := {Events.PLAYER: player_finish}
	for o in others:
		times[o.id] = o.finish
	bracket.seed_from(times)
	_keep_qualification(player_finish)
	career.save()
	stage = "heat"
	heat = bracket.heat_of(Events.PLAYER)
	var who := []
	for id in heat.riders:
		who.append(bracket.riders[id].name)
	hud.middle.text = "Qualified %s of %d in %s%s\n%s: %s" % [Events.ordinal(bracket.seeds.find(Events.PLAYER) + 1),
			bracket.seeds.size(), Hud.time(player_finish), Bests.mark(scoring.assists()),
			heat.name, ", ".join(PackedStringArray(who))]
	return false


## Keeps a qualification time if it is the best of its category, by what this stage used.
func _keep_qualification(t: float) -> void:
	career.keep(active_event.id, "qualification_s", t, false, scoring.assists())


## The heat into the bracket, the other heats of the round decided, and the next round drawn. A
## rider who is out sees the rest of the bracket decided without them. Returns whether the bracket is over.
func _heat_ridden() -> bool:
	var order := _heat_order()
	bracket.record(heat, order)
	for h in bracket.current().heats:
		if h.order.is_empty():
			bracket.resolve(h)
	var place := order.find(Events.PLAYER) + 1
	var line := "%s: %s" % [heat.name, Events.ordinal(place)]
	bracket.advance()
	while not bracket.over() and bracket.heat_of(Events.PLAYER).is_empty():
		for h in bracket.current().heats:
			bracket.resolve(h)
		bracket.advance()
	if not bracket.over():
		heat = bracket.heat_of(Events.PLAYER)
		hud.middle.text = "%s, through to the %s" % [line, heat.name.to_lower()]
		return false
	var final_place: int = bracket.place_of(Events.PLAYER)
	var medal := Events.medal_for_place(final_place)
	career.keep(active_event.id, "place", final_place, false, event_used())
	if medal != "":
		career.award(active_event.id, medal, event_used())
	hud.middle.text = "%s\n%s place%s" % [line, Events.ordinal(final_place),
			": %s medal" % medal if medal != "" else ""]
	return true


## A race's finish order, SSX's way: the places as they crossed the line, the rest by how far they got. Medals
## go by place, and the best place and time are kept. A race is one stage: it is over.
func _race_ridden() -> bool:
	var order := _heat_order()
	var place := order.find(Events.PLAYER) + 1
	var medal := Events.medal_for_place(place)
	career.keep(active_event.id, "place", place, false, event_used())
	career.keep(active_event.id, "time_s", player_finish, false, event_used())
	if medal != "":
		career.award(active_event.id, medal, event_used())
	var lines := []
	for i in order.size():
		var id: String = order[i]
		var t: float = player_finish if id == Events.PLAYER else _other(id).finish
		lines.append("%s  %s  %s" % [Events.ordinal(i + 1), "You" if id == Events.PLAYER else _other(id).name, Hud.time(t)])
	hud.middle.text = "%s\n%s place%s" % ["\n".join(PackedStringArray(lines)), Events.ordinal(place),
			": %s medal" % medal if medal != "" else ""]
	return true


## A judged run scored by the hook; after the last run the event's score and medal. Returns whether that was the last.
func _judged_run() -> bool:
	if active_event.format in ["banked_slalom", "timed"]:
		return _timed_run()
	var run: Dictionary = scoring.watch.run(active_event.format, judged.runs.size() + 1)
	run.merge({"event": active_event.id, "time_s": player_finish, "landings": rider.landings.duplicate(true),
			"trick": Judging.main_trick(run.airs), "assists": scoring.assists()})
	var score = judged.add(run)
	if active_event.format == "freeride":
		career.keep(active_event.id, "time_s", player_finish, false, scoring.assists())
	var head := stage_name()
	var line := "%s %s: %s" % [head.left(1).to_upper() + head.substr(1), Hud.time(player_finish),
			"%.2f points%s" % [score, Judging.panel_line(panel.last)] if score != null else "no score"]
	if not judged.done():
		career.save()
		hud.middle.text = line
		return false
	var result = judged.result()
	var medal := Events.medal_for_score(result, active_event.get("medals", {}))
	var counted: Dictionary = judged.by_category()
	for assists: Array in [[], counted.how]:  # a score and a medal for each category, by the runs that count for it
		var score_of = counted[Bests.category(assists)]
		if score_of != null:
			career.keep(active_event.id, "score", score_of, true, assists)
			var won := Events.medal_for_score(score_of, active_event.get("medals", {}))
			if won != "":
				career.award(active_event.id, won, assists)
	hud.middle.text = "%s\n%s%s" % [line, "%.2f points" % result if result != null else "No score",
			": %s medal" % medal if medal != "" else ""]
	return true


## A run of a banked slalom or a timed event: its time counts unless it missed a gate, and the event's result
## is the faster of the runs that count, kept for the rider it was ridden on. Each category has its own time and medal,
## by its fastest run, as a judged event's do (the owner's call of 2026-11-06): a clean gold-pace run keeps its clean gold
## beside a faster boosted run's assisted one. Returns whether that was the last run.
func _timed_run() -> bool:
	judged.add(player_finish, missed)
	if missed == 0:
		var cat: String = Bests.category(scoring.assists())
		if player_finish < _timed_bests.get(cat, [INF])[0]:
			_timed_bests[cat] = [player_finish, scoring.assists()]
	var head := stage_name()
	var line := "%s %s%s" % [head.left(1).to_upper() + head.substr(1), Hud.time(player_finish),
			"   missed %d of %d gates: disqualified" % [missed, course.gates.size()] if missed > 0 else ""]
	if not judged.done():
		career.save()
		hud.middle.text = line
		return false
	var top: float = judged.best()
	var id := career_id(active_event, _event_rider)
	var limits: Dictionary = active_event.get("medals_s", {})
	for cat: String in _timed_bests:
		var t: float = _timed_bests[cat][0]
		career.keep(id, "time_s", t, false, _timed_bests[cat][1])
		var won := Events.medal_for_time(t, limits)
		if won != "":
			career.award(id, won, _timed_bests[cat][1])
	var medal := Events.medal_for_time(top, limits)
	hud.middle.text = "%s\n%s%s" % [line, ("The faster run: %s" if judged.needed > 1 else "Time: %s") % Hud.time(top) if top < INF else "No run counts",
			": %s medal" % medal if medal != "" else ""]
	return true


var free_ride                  # FreeRide.Session of the free-ride being ridden
var free_ride_seed := -1       # a test sets it; otherwise each autopilot steers its own way
var _places                    # FreeRide.Places of this map, read once it's wanted
var _overlay                   # the map, made once it's wanted (scripts/map_overlay.gd)
var _free_pause := 0.0         # s left of waiting where the rider was put back
var _hub_return := false       # the event being ridden was entered from a free-ride: leaving it goes back to it
var _free_from := Vector3.INF  # where the free-ride started, for the pause's Restart
var _free_dir := Vector3.ZERO
var _free_skins := false       # ... and whether it started on skins
var walker                     # scripts/walker.gd, made the first time the rider steps out
var on_foot := false           # the walker is out and the rider paused and hidden


func free_places():
	if _places == null:
		_places = FreeRide.Places.new(get_parent(), terrain, rider.get_world_3d().direct_space_state, courses,
				events_data.get("events", []), maps.stops() if maps else [])
		if maps:
			for m in _places.kerbs():
				maps.add_stop(m.pos, m.routes)
		Heli.add_lifts(_places)
	return _places


func map_overlay():
	if _overlay == null:
		_overlay = MapOverlay.new()
		hud.add_child(_overlay)
		_overlay.setup(free_places(), terrain)
		_overlay.rider = rider
	return _overlay


## Starts a free-ride at (at.x, at.z), or by the nearest street or piste if that's water or a roof, facing
## dir, or downhill, on skins if skins says so and the plank has them (tour_from()). With no place given it starts at the
## map's first run.
func start_free_ride(at := Vector3.INF, dir := Vector3.ZERO, skins := false) -> void:
	_end_event()
	scoring.begin("")  # nothing scored and no meter, not the last run's: the boost is a race's (README, Playing)
	_hub_return = false
	if maps:
		maps.free_riding = true
	Features.set_course(get_parent(), "")
	var places = free_places()
	free_ride = FreeRide.Session.new(places)
	rider.profile = FreeRide.cross_country(profile)
	hud.show_trick_keys()  # with the free-ride's own line
	tour_allowed = true
	if at.x == INF:
		at = places.marks[0].pos
		dir = places.marks[0].dir
	_free_from = at
	_free_dir = dir
	_free_skins = skins
	course = null
	picker.visible = false
	markers.clear()
	for g in places.gates:
		markers.banner_at(g.pos, g.dir, g.name, MapOverlay.COLOR_GATE)
	rider.visible = true
	set_driver(Driver.NONE)
	clock = 0.0
	_place_free_ride(places.drop_at(at.x, at.z, dir))
	respawns = 0
	if skins:
		tour_from(rider.global_position, rider.heading)
	free_ride.settle(rider.global_position)
	map_overlay().bake()  # now, while the rider waits, rather than when G is pressed at speed
	enter(State.COUNT)
	count = FREE_COUNT_S


## Puts the rider at a place Places gave, and the cameras and colliders with it.
func _place_free_ride(d: Dictionary) -> void:
	free_body().place(d.pos + Vector3.UP * 0.15, d.dir)
	sunk_s = 0.0
	hud.middle.text = ""
	use_camera(chase, true)
	if trees:
		trees.target = free_body()
		trees.fill_now()


## A frame of the ride: nothing about a line, only the heart, the map's edge and the gates.
func _follow_free_ride(delta: float) -> void:
	clock += delta
	free_ride.tick(delta, free_body())
	if _free_pause > 0.0:
		_free_pause -= delta
		if _free_pause <= 0.0:
			hold_rider(Hold.PUT_BACK, false)
		return
	var why: String = free_ride.why_back(free_body(), delta)
	if why != "":
		_free_ride_back(why)
		return
	if on_foot:
		hud.middle.text = "Too deep to walk" if free_ride.sinking() else ""
		return
	hud.middle.text = "Sunk: too slow to skim" if free_ride.sinking() else ""
	if autopilot == null:  # a gate starts its event for the player, not for the autopilot wandering by
		var gate: Dictionary = free_ride.gate_entered(rider.global_position)
		if not gate.is_empty():
			start_event(gate.event)
			_hub_return = not active_event.is_empty()  # an event that didn't start leaves the ride as it was


## Off the map, sunk, or R: back on the nearest street or piste, waiting while Terrain3D builds the ground there.
func _free_ride_back(why: String) -> void:
	if lapse != 1:  # first, so the HUD's line below is timed at the project's ticks a second
		_set_lapse(1)
	var skins: bool = not on_foot and rider.on_skins() and not rider.changing_over()
	var stopped: bool = not on_foot and rider.changing_over() and not rider.on_skins()  # on its way onto skins
	var d: Dictionary = free_ride.back(why, free_body().global_position, free_body().heading)
	_place_free_ride(d)  # place() puts the rider back on its riding plank, and ends a change-over
	if skins:
		rider.put_on_skins()
	free_ride.settle(d.pos)  # a gate it lands in, as a run's start often is, waits till it has been ridden out of
	respawns += 1
	hold_rider(Hold.PUT_BACK, true)
	_free_pause = SHUTTLE_PAUSE_S
	hud.say("Back on the %s%s" % [d.kind, ", on skins" if skins else ": the change-over stopped, T for skins" if stopped else ""])


## Out of an event entered at its gate: free-ride goes on from where the rider is.
func _back_to_hub() -> void:
	start_free_ride(rider.global_position, rider.heading)


## Whether B may board a bus here (scripts/maps.gd asks), the owner's call of 2026-11-06: from the run menu, or a free-ride,
## on foot too and in its second's count at the start. Not in a run's count, the run or at its finish, never in an event
## (one ridden into at a free-ride's gate included), nor with the map, the heli or a page over the menu up. The menu's bus
## buttons are its own.
func can_take_bus() -> bool:
	if _overlay and _overlay.visible:
		return false
	if state == State.MENU:
		return picker.visible
	return state in [State.COUNT, State.RIDE] and free_ride != null and active_event.is_empty()


## The bus has the ride while it loads the next map (on), or has broken down and been let go (off): the rider, or the
## walker, and the clock stand still, and then go on as they were.
func hold_for_bus(on: bool) -> void:
	_bus_hold = on
	if on and _overlay:
		_overlay.show_map(false)
	if on and maps:
		maps.on_skins = free_ride != null and not on_foot and rider.on_skins() and not rider.changing_over()
	if on and lapse != 1:
		_set_lapse(1)
	hold_rider(Hold.BUS, on)


var heli_open := true          # Q2 sets this from the city's goal (docs/GAME_LOOP.md, "Rewards"); open until it lands
var heli_drops: Array = []     # what each drop was: {pos, kind, what, m, slope_deg, tried, search_ms, flight_m, moved_m}
var heli                      # Heli.Flight, from the phone (its first Phase, the map up to pick on) to the drop


## H in a free-ride: the map, with the ride held still, and a pick on it is the flight.
func phone_heli() -> void:
	if not heli_open:
		hud.say(Heli.LOCKED)
		return
	if _free_pause > 0.0:  # put back, waiting for the ground: as F waits, or the wait would freeze in the flight
		return
	_board_heli()
	map_overlay().pick(fly_heli, _heli_back, Heli.PROMPT)


## Flies to a pick {x, z, mark}, as the map hands it to the flight phone_heli() made, or as a test hands one over with
## no phone. On foot, the walker waits where it stands while the heli looks, boards from there, and rides from the
## drop (heli_dropped()); a search that finds nowhere leaves it on foot as it was.
func fly_heli(p: Dictionary) -> void:
	if heli == null or heli.phase != Heli.Phase.PICK:
		_board_heli()
	heli.go(p)


## The one way onto the heli: the ride held and the riding HUD down (ENTER), no bus, and a flight at its first phase.
func _board_heli() -> void:
	if heli:  # a pick while one flies: that one goes, machine, camera and all
		heli.stop()
	enter(State.HELI)
	if maps:
		maps.held = true
	heli = Heli.Flight.new(self)


## The one way off the heli, dropped or not: riding again with the riding HUD up, held while a put-back's wait has time
## left (its own hold, kept through the flight), as it was when H was pressed. A flight that never took off (Esc on the
## map) goes with it.
func _heli_back() -> void:
	if heli:
		heli.stop()
		heli = null
	if maps:
		maps.held = false
	if trees:
		trees.target = free_body()
		trees.fill_now()
	free_body().visible = true  # a flight stopped after its pickup had it aboard
	enter(State.RIDE, {"riding": true})


func heli_failed() -> void:
	heli = null
	_heli_back()
	hud.say("No safe place to drop there")


## The door opens: the rider falls from the hover and lands as any rider lands.
func heli_dropped(f) -> void:
	heli = null
	if on_foot:  # aboard on foot: it lands on the plank, whose colliders fill at the drop, not where it stepped out
		rider.global_position = f.drop.pos
		_end_foot()
	heli_drops.append(f.drop.merged({"flight_m": f.flight_m, "moved_m": f.moved_m}))
	rider.visible = true
	_place_free_ride({"pos": f.drop.pos + Vector3.UP * (Heli.DROP_M - 0.15), "dir": f.drop.dir})
	rider.drop_for_real()
	free_ride.settle(f.drop.pos)
	_heli_back()


## What's moving in this free-ride: the rider, or the walker it stepped out as.
func free_body() -> CharacterBody3D:
	return walker if on_foot else rider


## F: out of the bindings if the rider can, or back into them. Not in the library's elevator while it carries the rider up
## (the owner's call of 2026-11-08): the walker would start in the empty shaft.
func _toggle_foot() -> void:
	if _free_pause > 0.0:
		return
	if is_held(Hold.LIFT):
		hud.say("Not while the elevator moves")
		return
	if on_foot:
		var why: String = walker.click_in()
		if why != "":
			hud.say(why)
	elif rider.can_step_out():
		_step_out()
	else:
		hud.say("Stop to step out of the bindings")


func _step_out() -> void:
	if walker == null:
		walker = Walker.new()
		walker.name = "Walker"
		get_parent().add_child(walker)
		walker.setup(String(get_parent().get_meta("map_key", "seattle")))
		walker.refused.connect(hud.say)
		walker.clicked_in.connect(_click_in)  # in the walker's own step, as its bindings shut
	set_driver(Driver.KEYS)  # it's the keys when it clicks back in, whatever was steering it
	on_foot = true
	walker.step_out(rider.global_position, rider.heading, rider.velocity, rider.riding_profile())  # the skins come off with the plank
	hold_rider(Hold.FOOT, true)
	rider.visible = false
	_follow_body(walker)


## Back in where the walker stands, facing the way it faces, on the same capsule: the speed is 0 on both sides.
func _click_in() -> void:
	var at: Vector3 = walker.global_position
	var way: Vector3 = walker.heading
	rider.click_in(at, way)  # first: _end_foot() fills the trees' colliders round the rider
	_end_foot()
	free_ride.settle(at)  # a gate it clicks in at waits till it has been ridden out of


## Rider back, walker away. The rider stays where it was until something places it.
func _end_foot() -> void:
	if not on_foot:
		return
	on_foot = false
	walker.stop()
	hold_rider(Hold.FOOT, false)
	rider.visible = true
	_follow_body(rider)


## The camera, the trees' colliders and the map go with whichever body is out.
func _follow_body(body: CharacterBody3D) -> void:
	chase.rider = body
	if trees:
		trees.target = body
		trees.fill_now()
	if _overlay:
		_overlay.rider = body


func _new_pilot():
	if free_ride:
		return FreeRide.RandomPilot.new(free_ride_seed if free_ride_seed >= 0 else Time.get_ticks_usec())
	return _new_autopilot()


## Scripts the autopilot's shots, one bool per shot and an array per bout ([] shoots on its own);
## a test sets it, and the seed of the sway (biathlon_ride.gd reads them).
var shot_script: Array = []
var biathlon_seed := 1
var survival_seed := -1        # a test sets it; otherwise each run has its own (survival_ride.gd reads it)
var survival_instant := false  # a test: level-ups taken at once, with no slow time
var stopping := false          # the autopilot is braking onto the mat or for a shuttle (set_driver())
var _locate_m := 60.0          # m along the line the rider is looked for (Course.locate's window)


## The autopilot takes the rider on again after braking for the mat or a shuttle.
func stop_stopping() -> void:
	if stopping:
		rider.brake = false
		set_driver(Driver.GO)


## Puts the rider at the start of line c, going: the clock runs on. P's choice gets a pilot made for the line, as at a
## stage's start (_new_pilot(), with the event's autopilot_limits).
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
	lapse = 1
	apply_time_scale(true)
	if career:
		career.flush()
