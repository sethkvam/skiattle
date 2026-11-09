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

const Course = preload("res://scripts/course.gd")
const Rider = preload("res://scripts/rider.gd")
const Web = preload("res://scripts/web.gd")
const Autopilot = preload("res://scripts/autopilot.gd")
const ChaseCamera = preload("res://scripts/chase_camera.gd")
const Events = preload("res://scripts/events.gd")
const Biathlon = preload("res://scripts/biathlon.gd")
const Survival = preload("res://scripts/survival.gd")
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

const COUNT_S := 3.0
const GATE_M := 25.0
const GATE_HALF_W := 5.0
const CHECKPOINT_M := 100.0
const OFF_WARN_M := 30.0
const OFF_RESET_M := 60.0
const SUNK_S := 2.0         # s in the water before the rider is back at the checkpoint
const BEST_FILE := "best_times.json"
const RIDER_FILE := "rider.json"
const CAREER_FILE := "career.json"
## The rider profiles the menu offers, in order (scripts/rider_profile.gd); the first is the default.
const PROFILE_PATHS := ["res://riders/ski.tres", "res://riders/snowboard.tres", "res://riders/splitboard.tres", "res://riders/snowskate.tres"]
## Trail-map marks in front of a ski area's runs (course.gd rating).
const RATING_MARK := {"green": "● ", "blue": "■ ", "black": "◆ ", "double": "◆◆ "}
const LANE_M := 2.5         # m between a heat's riders at the start
const GROUND_HALF_W := 64.0 # m either side of a cross's line that has ground for every rider (past OFF_RESET_M)
const FINISH_HALF_W := 20.0 # m either side of a freeride's finish arch that counts as through it
const ARCH_Y_M := 15.0      # m over or under the arch that counts as through it
const MAT_M := 4.0          # m from the mat's middle that counts as on it (a game value: the mat is 2 by 1.5 m)
const MAT_STOP_MS := 1.0    # m/s, slow enough to take the rifle off
const MAT_HINT_M := 40.0    # m out the HUD says to stop
const LAP_WINDOW_M := 12.0  # m along a penalty lap it can be followed by, so no lap can be cut across
const LAP_OFF_M := 8.0      # m off a penalty lap that stops it counting ...
const LAP_OFF_S := 5.0      # ... and s off it before the rider is put back where it left
const AIM_MS := 0.25        # m/s the sight moves across the targets on the keys
const SCOPE_FOV := 1.0      # degrees, the least Godot takes: 0.87 m of the bank top to bottom
const OUT_S := 10.0         # s another rider may stand still before it is out of the heat (test_runs.gd's ABANDON_S)
const SHUTTLE_PAUSE_S := 0.5  # s the rider waits at a shuttle's drop while Terrain3D builds the ground there (test_runs.gd's 30 frames)
const GROUND_EVERY_S := 1.0 # s between keeping the place to go back to
const OFF_MAP_M := 30.0     # m under the ground that counts as off the map
const FREE_COUNT_S := 1.0   # s before a free-ride starts, while Terrain3D builds the ground there
const FINISH_WAIT_S := 5.0  # s a Trick run crossed mid-trick waits for it to end: 3.5 times the 1.4 s of air off a charged jump (scoring.gd)
const CHOICE_ACTIONS: Array[StringName] = [&"ride_choice_1", &"ride_choice_2", &"ride_choice_3"]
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
##   SHUTTLE: a survival's shuttle drop waiting for the ground there (_shuttle_pause).
##   BUS: the bus loading the next map (hold_for_bus()).
##   LIFT: the library's elevator carrying the rider up (scripts/secrets.gd takes and lets it go).
##   FOOT: stepped out of the bindings: the walker is out, the rider kept where it was.
## The last two hold the rider alone (RIDER_ONLY); any other holds the whole ride: the walker and the others too.
enum Hold { MENU, COUNT, FREE_CAM, MAT, HELI, PAUSE, PUT_BACK, SHUTTLE, BUS, LIFT, FOOT }
const STATE_HOLDS: Array[Hold] = [Hold.MENU, Hold.COUNT, Hold.FREE_CAM, Hold.MAT, Hold.HELI]
const RIDER_ONLY: Array[Hold] = [Hold.LIFT, Hold.FOOT]
## What entering each State does, as _enter() applies it, in this order: hold, the state's own Hold, which replaces the
## last state's (null, none); free_cam, the free camera flying on its keys (true) or parked; camera, the one that looks,
## with the terrain built round it (_use_camera()): "free", "chase" or "scope"; riding, the riding HUD shown or hidden.
## null leaves it as it stands. A transition that does one differently passes it to _enter(): the way back from the free
## camera. A run's start puts the chase camera on the rider as it places it (_respawn(), _place_free_ride()), the mat puts
## its scope on once it has made it (_start_bout()), and heli.gd flies a camera of its own, with its own line and key in
## place of the riding HUD's.
const ENTER := {
	State.MENU: {"hold": Hold.MENU, "free_cam": true, "camera": "free", "riding": false},
	State.COUNT: {"hold": Hold.COUNT, "free_cam": false, "camera": null, "riding": true},
	State.RIDE: {"hold": null, "free_cam": null, "camera": null, "riding": null},
	State.DONE: {"hold": null, "free_cam": null, "camera": null, "riding": null},  # in: the rider brakes, the others ride on
	State.FREE: {"hold": Hold.FREE_CAM, "free_cam": true, "camera": "free", "riding": false},
	State.SHOOT: {"hold": Hold.MAT, "free_cam": null, "camera": null, "riding": null},
	State.HELI: {"hold": Hold.HELI, "free_cam": null, "camera": null, "riding": false},  # the map, then the flight (heli.gd's Phase)
}
## An event stage's result (_finish(), _stage_result()): being ridden; the rider in and the others still riding; in, and
## Enter rides the next stage; or the event over, and Enter rides it again.
enum Result { RIDING, WAITING, READY_NEXT, OVER }
## Who drives the rider, as _set_driver() writes it with what goes beside it: rider.driver, _autopilot (the pilot made for
## this line), _autopilot_on (P's choice, which an event keeps from stage to stage), _stopping and _shooter.
##   NONE: nobody, and no pilot: a run before its start.
##   KEYS: the keys, P off.
##   AUTO: a new pilot (_new_pilot()), P on.
##   IN: nobody, in at the line; the pilot and P's choice are kept.
##   STOP: nobody while the autopilot brakes for the mat or a shuttle (_stopping).
##   GO: on again after that stop, the pilot if there is one, else the keys.
##   MAT: nobody, on the mat: the autopilot's shooter aims if P is on, else the keys.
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
var _top_lines: VBoxContainer     # under the clock, centred: the trick line, then each mode's lines and the toasts (U1)
var _bottom_lines: VBoxContainer  # on the bottom edge, growing up: the bars, then the trick keys and the legend
var _bars: VBoxContainer          # the bars' column, centred: boost, distance, XP, health
var _legend: Label                # the keys every ride has, on the bottom line
var _low_y := 0.0
var _sunk_s := 0.0
var _maps: Node            # the Maps autoload (scripts/maps.gd): buses between the maps
var _title: Label
var profiles: Array = []   # the loaded PROFILE_PATHS
var profile: Resource      # the one the rider is on
var _picker: HBoxContainer
var _picked_kind := ""     # what the picker holds; an event's own rider lasts only as long as the event
var _trick_keys: Label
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
	_add_choice_actions()
	var root := get_parent()
	_terrain = root.get_node_or_null("Terrain3D")
	_trees = root.get_node_or_null("TreeCollision")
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
	_markers = Node3D.new()
	_markers.name = "CourseMarkers"
	root.add_child(_markers)
	_load_best()
	events_data = Events.load_file()
	career = Events.Career.new(Events.career_path)
	ghosts = Ghost.Keeper.new(root, Events.career_path.get_basename() + "_ghosts")
	if not score_hook.is_valid():
		score_hook = _judge
	_build_hud()
	_build_trick_hud()
	scoring.build_hud(_top_lines, _bars)
	_build_event_hud()
	spot_book = SpotBook.new()
	spot_book.name = "SpotBook"
	add_child(spot_book)
	spot_book.setup(root.get_node_or_null("Spots"), career, rider, courses, _top_lines, _title.get_parent())
	_maps = get_node_or_null("/root/Maps")
	if _maps:
		_maps.setup(root)
	if _maps and _maps.free_riding:  # the bus was taken from a free-ride: it goes on from the stop, on skins if it got on so
		start_free_ride(_maps.arrival_stop(), Vector3.ZERO, _maps.on_skins)
	else:
		_show_menu()


## A found building's run goes after the hand-picked runs (scripts/secrets.gd).
func _list_secrets() -> void:
	var rest := courses.filter(func(c) -> bool: return c.kind != "secret")
	var n := rest.filter(func(c) -> bool: return c.kind == "hand-picked").size()
	courses = rest.slice(0, n) + _secrets.found_courses() + rest.slice(n)
	if state == State.MENU and _menu_list:
		_fill_runs()


## The courses a survival keeps live: not one shut up inside a secret building.
func _open_courses() -> Array:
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
		if _heli and event.is_action_pressed("ride_jump"):
			_heli.skip()
		return
	if state == State.MENU:
		if _overlay and _overlay.picking:  # the map has the keys: a run mustn't start under it
			return
		if event is InputEventKey and event.pressed and not event.echo:
			var i: int = 9 if event.physical_keycode == KEY_0 else event.physical_keycode - KEY_1  # 1-9, then 0
			if i >= 0 and i < mini(10, courses.size()):
				_start(courses[i])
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
		_map_overlay().show_map(not _overlay.visible)
	elif event.is_action_pressed("ride_heli") and free_ride and state == State.RIDE:
		phone_heli()
	elif event.is_action_pressed("ride_foot") and free_ride and state == State.RIDE:
		_toggle_foot()
	elif event.is_action_pressed("ride_reset") and state == State.RIDE:
		if free_ride:
			_free_ride_back("asked")
		elif active_event.get("format", "") == "freeride":
			_start_stage()  # no checkpoints on a face: the run starts again at the gate
		elif survival:
			_survival_back()
		else:
			_respawn(checkpoint)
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
			_middle.text = str(ceili(count)) if count > 0.0 else "GO"
			if count <= 0.0:
				clock = 0.0
				_set_driver(Driver.AUTO if _autopilot_on else Driver.KEYS)  # an event keeps P's choice from stage to stage
				for o in others:
					o.rider.driver = o.bot
				_enter(State.RIDE)
		State.RIDE, State.DONE:
			if state == State.RIDE:
				if scoring.watch and active_event.get("format", "") != "freeride":
					scoring.watch.at_s = s  # on a line, ground scores once; a freeride has none to keep to
				scoring.tick(delta, rider, Input.is_action_pressed("ride_boost") and not on_foot)
				if scoring.boost.used or scoring.web_used:
					ghosts.assisted()
			_follow(delta)
		State.SHOOT:
			_shoot(delta)
		State.HELI:
			if _heli:
				_heli.tick(delta)
	if state in [State.COUNT, State.RIDE, State.DONE, State.SHOOT]:
		_update_hud()


func _follow(delta: float) -> void:
	if free_ride:
		_follow_free_ride(delta)
		return
	var at: Dictionary = course.locate(rider.global_position, s, _locate_m)
	# Off a penalty lap s stays put: the window alone would creep along the line after the rider.
	if not (biathlon and biathlon.phase == Biathlon.Race.Phase.PENALTY and at.dist > LAP_OFF_M):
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
		if survival:
			_follow_survival(delta)
			return
		if active_event.get("format", "") == "biathlon" and _follow_biathlon(delta, at):
			return
		checkpoint = maxf(checkpoint, floorf(s / CHECKPOINT_M) * CHECKPOINT_M)
		_pass_gates(at.offset)
		if s >= course.length - 3.0 or _finish_wait >= 0.0:
			if not _waits_for_trick(delta):
				_finish()
			return
		if _riding == "heat" and _all_others_in():  # the rest are in: last, wherever the rider is
			_finish(false)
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
	Features.set_course(get_parent(), course.name)
	if active_event.is_empty():
		_autopilot_on = false  # a timed run starts on the keys
	_menu.visible = false
	_low_y = INF
	for p in course.points:
		_low_y = minf(_low_y, p.y)
	_locate_m = 60.0
	_build_markers()
	rider.visible = true
	_set_driver(Driver.NONE)
	checkpoint = 0.0
	clock = 0.0
	_missed = 0
	new_best = false
	scoring.begin(_score_mode(), Judging.Watch.new(_judge_spots) if judged is Events.Judged else null)
	_respawn(0.0)
	respawns = 0
	_enter(State.COUNT)  # the free camera parked: its WASD would fly it about under the steering keys
	ghosts.begin(_ghost_key(), profile.kind, course)
	count = COUNT_S


## Put the rider on the line at arc length at, pointing along it, and the cameras and colliders with it.
func _respawn(at: float) -> void:
	var p: Vector3 = course.point_at(at)
	rider.place(p + Vector3.DOWN * 0.85, course.direction_at(at + 3.0))  # course points sit 1 m over the snow
	scoring.score.lose()  # going back doesn't carry a chain over ground it can ride again
	_finish_wait = -1.0
	s = at
	_next_gate = _gate_after(at)
	respawns += 1
	_sunk_s = 0.0
	_middle.text = ""
	if _autopilot:
		_autopilot.s = at
	_use_camera(chase, true)
	if _trees:
		_trees.target = rider
		_trees.fill_now()


## The rider is in (crossed: over the finish; else out of a heat the others have all finished).
func _finish(crossed := true) -> void:
	_enter(State.DONE)
	_set_driver(Driver.IN)
	rider.steer = 0.0
	rider.tuck = false
	rider.brake = true
	ghosts.finish(clock, crossed and _missed == 0)
	if not active_event.is_empty():
		_player_finish = clock if crossed else INF
		_result = Result.WAITING
		_stage_result()
		return
	if trick_run:
		_trick_finish()
		return
	var key := _best_key(course)
	var assists: Array = scoring.assists()
	var prev: float = Bests.read(best, key, Bests.category(assists), INF)
	new_best = clock < prev and _missed == 0  # a run that missed a slalom's gate doesn't count
	if new_best:
		Bests.keep(best, key, assists, clock)
		_save_best()
	_middle.text = "%s\n%s\nEnter: again   Esc: runs" % [course.name, _results_line(clock, prev, _missed, assists)]


## A stage's result is taken: what it used now counts for the event. Not at the line: a stage restarted from the
## pause while the others still ride leaves nothing, as one restarted before the line does.
func _note_assists() -> void:
	_event_assists = _event_used()


## What the event has used, the stage under way with those ridden: its bests and medals go by this.
func _event_used() -> Array:
	var used: Array = _event_assists.duplicate()
	for a in scoring.assists():
		if not a in used:
			used.append(a)
	return used


## A timed run's result: its time and category, the best of that category it is measured against, and the difference.
static func _results_line(t: float, prev: float, missed: int, assists := []) -> String:
	var time := _time(t) + Bests.tag(assists)
	if missed > 0:
		return "%s   missed %d gates: it doesn't count" % [time, missed]
	if prev == INF:
		return "%s   best!" % time
	if t < prev:
		return "%s   best by %.2f, was %s" % [time, prev - t, _time(prev)]
	return "%s   best %s   +%.2f" % [time, _time(prev), t - prev]


## A Trick run that reaches the line mid-trick (in the air, on a rail or a wall, in a manual) waits for the trick to end,
## the owner's call of 2026-11-06: a landing's trick goes on the chain, which the rider reports the frame before this
## node sees it down (the rider ticks after it), a crash loses the chain, and _finish() banks what is left and shows it.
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
	_start(c)


## What this run scores and what the meter may do: a Trick run is scored, and a race (a timed run, or
## a cross's qualification and heats) spends the meter, as SSX Tricky's Race and Showoff divide a course.
func _score_mode() -> String:
	if active_event.is_empty():
		return "trick" if trick_run else "race"
	return "race" if active_event.format == "cross" else ""


## A Trick run is in: the open chain banked, the best score kept, the medal by the run's length.
func _trick_finish() -> void:
	scoring.score.bank()
	scoring.update_hud()
	scoring.closed = true  # a trick still going, past FINISH_WAIT_S, would open a chain nothing banks
	var total: int = scoring.score.total
	var assists: Array = scoring.assists()
	var key := Scoring.best_key(_best_key(course))
	var prev := int(Bests.read(best, key, Bests.category(assists), 0))
	new_best = total > prev
	if new_best:
		Bests.keep(best, key, assists, total, true)
		_save_best()
	var medal := Events.medal_for_score(total, Scoring.medals_for(course.length))
	_middle.text = "%s: Trick\n%s points%s%s%s\nEnter: again   Esc: runs" % [course.name, Scoring.comma(total), Bests.tag(assists),
			": %s medal" % medal if medal != "" else "", "   best!" if new_best else "   best %s" % Scoring.comma(prev)]


## A run's Trick button, with its best score and that score's medal.
func _trick_button(c) -> Button:
	var b := Button.new()
	b.name = "Trick"
	b.text = "Trick" + Bests.line(best, Scoring.best_key(_best_key(c)), func(top: float, _cat: String) -> String:
		var medal := Events.medal_for_score(top, Scoring.medals_for(c.length))
		return Scoring.comma(int(top)) + (" %s" % medal.capitalize() if medal != "" else ""))
	b.add_theme_font_size_override("font_size", 16)
	b.pressed.connect(start_trick.bind(c))
	return b


## Tab: the free camera, or back from it to the state it left, held as that state holds the rider (its own hold, a count's
## or the mat's, with a put-back's or a shuttle's wait still held through it) and seen as it was, through the scope on the
## mat and the chase camera elsewhere.
func _toggle_free() -> void:
	if state == State.FREE:
		_enter(_before_free, {"free_cam": false, "camera": "scope" if _before_free == State.SHOOT else "chase", "riding": true})
		return
	_before_free = state
	_set_lapse(1)  # the lapse ends; the time scale is the project's in FREE, and a survival's slow time comes back after it
	free_cam.global_transform = chase.global_transform
	_enter(State.FREE)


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


## The pause's Restart: the run again, or the event's stage. A biathlon or a survival is one stage, whose
## state is in its Biathlon.Race or its Survival.Run, so it starts again from the top. A free-ride has no course: it starts
## again from where it started, with the clock and the distance back at nothing.
func _restart() -> void:
	if free_ride:
		start_free_ride(_free_from, _free_dir, _free_skins)
	elif active_event.is_empty():
		_start(course)
	elif biathlon or survival:
		start_event(active_event, _event_rider)
	else:
		_start_stage()


## The pause panel and the controls page, and the picker's button to the page. The page goes back to
## whichever opened it.
func _build_pause(box: VBoxContainer) -> void:
	var page := ControlsPage.new()
	_hud.add_child(page)
	_pause = PauseMenu.new()
	_hud.add_child(_pause)
	_pause.restart.connect(_restart)
	_pause.leave.connect(_leave)
	_pause.free_camera.connect(_toggle_free)
	_pause.controls.connect(func() -> void: page.open(_trick_keys_text()))
	_pause.view_changed.connect(_on_pause_view)
	var b := Button.new()
	b.name = "ControlsButton"
	b.text = "Controls"
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(func() -> void:
		_menu_page(true)
		page.open(_trick_keys_text()))
	page.closed.connect(func() -> void:
		if state == State.MENU:
			_menu_page(false)
			b.grab_focus()
		else:
			_pause.back_from_controls())
	box.add_child(b)


## The panel's view (pause_menu.gd): its pause hold while it holds the tree (the panel, the question, the controls page),
## and the time scale, which is the project's while it shows anything.
func _on_pause_view(view: PauseMenu.View) -> void:
	hold_rider(Hold.PAUSE, not view in [PauseMenu.View.HIDDEN, PauseMenu.View.FREE_CAM])
	_apply_time_scale()


## A page over the run picker, the controls or the settings, open or closed: the picker hidden under it, and the free
## camera parked, as the page takes the keys but not the WASD and QE the camera polls (task I6). Closed in MENU, both
## come back.
func _menu_page(open: bool) -> void:
	_menu.visible = not open and state == State.MENU
	if free_cam:
		free_cam.set_process(not open and state == State.MENU)


func _show_menu() -> void:
	_end_event()
	_hub_return = false
	if _maps:
		_maps.free_riding = false
	ghosts.stop()
	Features.set_course(get_parent(), "")
	_enter(State.MENU)
	if rider:
		rider.visible = false
	for c in _markers.get_children():
		c.queue_free()
	if _trees:
		_trees.target = null
	_menu.visible = true
	trick_run = false
	_fill_runs()
	if _menu_list.get_child_count() > 0:
		var first := _menu_list.get_child(0)  # a run's row, or a bus when the map has no runs
		(first.get_child(0) if first is HBoxContainer else first).grab_focus.call_deferred()


## The run buttons, with the best time on the rider picked, then the buses, each with the fold of the events it
## goes to (Fold_bus_<key>) under it.
func _fill_runs() -> void:
	for b in _menu_list.get_children():
		_menu_list.remove_child(b)  # out of the list now, so the new buttons keep their names
		b.queue_free()
	_fill_events()
	for i in courses.size():
		var c = courses[i]
		var b := Button.new()
		var key := "%d  " % ((i + 1) % 10) if i < 10 else "    "
		b.text = "%s%s%s   %.0f m drop, %.1f km%s%s" % [key, RATING_MARK.get(c.rating, ""), c.name,
				c.points[0].y - c.points[-1].y, c.length / 1000.0, Bests.line(best, _best_key(c), _shown_time), spot_book.run_text(c)]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 16 if c.kind == "fall line" or c.kind == "" else 22)
		b.pressed.connect(_start.bind(c))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row := HBoxContainer.new()  # the timed run, and its Trick variant beside it
		row.add_child(b)
		row.add_child(_trick_button(c))
		_menu_list.add_child(row)
	if _maps:
		var where: String = get_parent().get_meta("title", "Seattle")
		_title.text = "Skiattle: %s: pick a run" % where
		var behind := _bus_venues()
		for r in _maps.departures():
			var b := Button.new()
			b.name = "Bus_%s" % r.key
			b.text = "Bus to %s\n    %s" % [r.title, _maps.describe(r)]
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.add_theme_font_size_override("font_size", 18)
			b.pressed.connect(_maps.board.bind(r))
			_menu_list.add_child(b)
			if behind.has(r.key):
				_add_bus_fold(r.key, behind[r.key])


## Put the rider on the profile of that kind ("ski", "snowboard", ...), remember it, and show that
## rider's best times and grab names. An unknown kind picks the first profile.
func pick_rider(kind: String) -> void:
	_use_profile(kind)
	_picked_kind = profile.kind
	_save_rider_pick()
	if _picker:
		for b in _picker.get_children():
			if b is Button:
				b.set_pressed_no_signal(b.name == "Rider_%s" % profile.kind)
	if _skins_entry:
		_skins_entry.disabled = profile.skins_path == ""
	if state == State.MENU and _menu_list:
		_fill_runs()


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
	if on_foot or _autopilot or not (tour_allowed or active_event.is_empty()):  # on foot the plank is on the back
		return false
	if rider.change_over():
		return true
	_trick_text = "Stop to change over" if rider.can_tour() else "%s: no skins" % rider.profile.name
	_trick_until = Engine.get_physics_frames() + 2 * Engine.physics_ticks_per_second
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


## Runs k simulated seconds to a real one (_apply_time_scale()). k = 1 is the project's time.
func _set_lapse(k: int) -> void:
	lapse = k
	_lapse_s = 0.0
	_apply_time_scale()


## The one place the time scale is written (task I6), worked out from the state, the pause and what the mode asks for,
## and called on every change of them: a state entered, the pause panel's view, the lapse, a survival's tick.
##   The pause panel, its controls page and the free camera run in the project's time (1), and so does leaving the map
##     (out: the bus, a quit), whatever the ride was doing.
##   Riding a survival, its level-up's slow time (Survival.Run's speed), which comes back as it was after any of those.
##   Otherwise the skins' lapse (_follow_lapse()). Engine.time_scale alone would make each physics step k times as long,
##     so the ticks a second go up with it and each step stays the project's (exactly, k being a power of two); up to
##     twice the ticks a frame needs at 60 frames a second may run in one before Godot stops catching up.
## A survival's slow time is never in a free-ride, so it and the lapse never meet.
func _apply_time_scale(out := false) -> void:
	var k := 1.0
	var ticks := 1
	if out or state == State.FREE or is_held(Hold.PAUSE):
		pass
	elif survival and state == State.RIDE:
		k = survival.speed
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
	_show_trick_keys()


## The HUD's trick keys, again whenever the profile or the free-ride they depend on changes.
func _show_trick_keys() -> void:
	if _trick_keys:
		_trick_keys.text = _trick_keys_text()


## Best times are kept by run name on skis, as before D1, and by run and rider otherwise.
func _best_key(c) -> String:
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
func _enter(new_state: State, how := {}) -> void:
	state = new_state
	var row: Dictionary = ENTER[new_state].merged(how, true)
	for k in STATE_HOLDS:
		_held.erase(k)
	if row.hold != null:
		_held[row.hold] = true
	_apply_holds()
	_apply_time_scale()
	if row.free_cam != null and free_cam:
		free_cam.set_process(row.free_cam)
	if row.camera != null:
		var cam: Camera3D = free_cam if row.camera == "free" else (_scope if row.camera == "scope" else chase)
		if cam:
			_use_camera(cam)
	if row.riding != null:
		_hud.get_node("Riding").visible = row.riding


## Makes cam the camera that looks, and has the terrain build round it: the one place the two go together. snap puts the
## chase camera behind the rider in between, as placing the rider does (_respawn(), _place_free_ride()).
func _use_camera(cam: Camera3D, snap := false) -> void:
	cam.make_current()
	if snap:
		cam.snap()
	if _terrain:
		_terrain.set_camera(cam)


## Who drives the rider (Driver), and what goes beside it: the one place rider.driver is written. Each kind writes what its
## callers wrote beside rider.driver, in the order they wrote it.
func _set_driver(kind: Driver) -> void:
	match kind:
		Driver.NONE:
			_autopilot = null
			rider.driver = null
		Driver.KEYS:
			_autopilot = null
			_autopilot_on = false
			rider.driver = _keys
		Driver.AUTO:
			_autopilot = _new_pilot()
			_autopilot_on = true
			rider.driver = _autopilot
		Driver.IN:
			rider.driver = null
		Driver.STOP:
			_stopping = true
			rider.driver = null
		Driver.GO:
			_stopping = false
			rider.driver = _autopilot if _autopilot else _keys
		Driver.MAT:
			_stopping = false
			rider.driver = null
			_shooter = null
			if _autopilot_on:
				var plan: Array = shot_script[biathlon.bout] if biathlon.bout < shot_script.size() else []
				_shooter = Biathlon.AutoShooter.new(plan)


func _update_hud() -> void:
	if free_ride:
		_update_free_ride_hud()
		_update_trick_hud()
		return
	if survival:
		_update_survival_hud()
		_update_trick_hud()
		return
	var title: String = course.name if active_event.is_empty() else "%s: %s" % [active_event.name, _stage_name()]
	_top.text = "%s: Trick" % course.name if trick_run else "%s   %s" % [title, _time(clock)]
	_speed.text = "%d km/h" % roundi(rider.velocity.length() * 3.6)
	var auto := "   autopilot" if _autopilot else ""
	if active_event.get("format", "") == "freeride":  # how far down the face, not along a line
		var down := clampf(_gate_y - rider.global_position.y, 0.0, _gate_y - _arch.y)
		_progress.value = 100.0 * down / maxf(_gate_y - _arch.y, 1.0)
		_distance.text = "%.0f / %.0f m down%s" % [down, _gate_y - _arch.y, auto]
	elif state == State.SHOOT:
		_progress.value = 100.0 * biathlon.shots / Biathlon.SHOTS
		_distance.text = "%d of %d shots%s" % [biathlon.shots, Biathlon.SHOTS, auto]
	elif not course.gates.is_empty():
		_progress.value = 100.0 * s / course.length
		_distance.text = "gate %d of %d%s%s" % [mini(_next_gate + 1, course.gates.size()), course.gates.size(),
				"   missed %d: this run won't count" % _missed if _missed > 0 else "", auto]
	else:
		_progress.value = 100.0 * s / course.length
		_distance.text = "%.2f / %.2f km%s" % [s / 1000.0, course.length / 1000.0, auto]
	var behind: float = ghosts.gap(s, clock)
	if behind < INF and not biathlon:  # a biathlon goes round its lines: where it is says nothing of when
		_distance.text += "   %+.1f s on your best" % behind
	_update_positions()
	_update_trick_hud()
	if biathlon:
		_update_biathlon_hud()


static func _time(t: float) -> String:
	if t == INF:
		return "-"
	return "%d:%05.2f" % [int(t / 60.0), fmod(t, 60.0)]


func _load_best() -> void:
	var d = WholeFile.read_json(save_dir.path_join(BEST_FILE))
	if d is Dictionary:
		best = d
		Bests.migrate_boost_marks(best)


func _save_best() -> void:
	WholeFile.write(save_dir.path_join(BEST_FILE), JSON.stringify(best))


## Gate poles in pairs every GATE_M either side of the line, red and blue by turns, and banners
## over the start and the finish.
func _build_markers() -> void:
	for c in _markers.get_children():
		c.queue_free()
	if survival:  # every course on the map stays live
		var keep = course
		for c in _open_courses():
			course = c
			_gates(c, Survival.CHECKPOINT_M, Survival.CHECK_R_M, 1.0)
			_banner(0.0, "START", Color(0.1, 0.6, 0.2))
			_banner(c.length, "FINISH", Color(0.85, 0.1, 0.1))
			_banner(maxf(c.length - 6.0, 0.0), "SHUTTLE", Color(0.1, 0.35, 0.9), Survival.SHUTTLE_R_M)
		course = keep
		_survival_view = Survival.View.new()
		_markers.add_child(_survival_view)
		return
	if active_event.get("format", "") == "biathlon":  # the range, and both lines marked
		_range_node = Biathlon.build_range(biathlon)
		_markers.add_child(_range_node)
		_gates(biathlon.loop)
		_gates(biathlon.lap, 12.5, 3.0)
		_banner(course.length, "FINISH", Color(0.85, 0.1, 0.1))
		return
	if active_event.get("format", "") == "freeride":  # a face has no line to mark: the gate and the arch
		_banner(active_event.get("gate_s_m", 0.0), "START", Color(0.1, 0.6, 0.2))
		_banner(active_event.get("arch_s_m", course.length), "FINISH", Color(0.85, 0.1, 0.1), FINISH_HALF_W)
		return
	if course.gates.is_empty():
		_gates(course)
	else:
		_slalom_gates(course)
	_banner(0.0, "START", Color(0.1, 0.6, 0.2))
	_banner(course.length, "FINISH", Color(0.85, 0.1, 0.1))


## A pair of poles at each of a slalom's gates, red and blue by turns, on the snow at the width that counts
## as through it: on the course's banks where they stand over the ground, else on the ground.
func _slalom_gates(c) -> void:
	var banks := Features.course_feature(get_parent(), c.name)
	var pole := CylinderMesh.new()
	pole.top_radius = 0.03
	pole.bottom_radius = 0.03
	pole.height = 2.6
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = pole
	mm.instance_count = 2 * c.gates.size()
	for i in c.gates.size():
		var t: float = c.gates[i]
		var side: Vector3 = c.direction_at(t).cross(Vector3.UP)
		var col := Color(0.85, 0.1, 0.1) if i % 2 == 0 else Color(0.1, 0.25, 0.85)
		for k in 2:
			var v: float = Events.SLALOM_HALF_W * (1.0 if k == 0 else -1.0)
			var q: Vector3 = c.point_at(t) + side * v
			var y: float = q.y - 1.0  # course points sit 1 m over the snow
			if _terrain:
				var h: float = _terrain.data.get_height(q)
				y = h if not is_nan(h) else y
			if not banks.is_empty():
				y = maxf(y, Features.top_y(banks, t, v))
			mm.set_instance_transform(2 * i + k, Transform3D(Basis.IDENTITY, Vector3(q.x, y + pole.height / 2.0, q.z)))
			mm.set_instance_color(2 * i + k, col)
	var inst := MultiMeshInstance3D.new()
	inst.name = "SlalomGates"
	inst.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	inst.material_override = mat
	_markers.add_child(inst)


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
	while _next_gate < course.gates.size() and s >= course.gates[_next_gate]:
		if absf(offset) > Events.SLALOM_HALF_W:
			_missed += 1
		_next_gate += 1


## Pairs of poles every step m along course c, half_w m either side of its line, the first at first steps.
func _gates(c, step := GATE_M, half_w := GATE_HALF_W, first := 0.5) -> void:
	var pole := CylinderMesh.new()
	pole.top_radius = 0.05
	pole.bottom_radius = 0.05
	pole.height = 2.6
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = pole
	var n := int(c.length / step)
	mm.instance_count = 2 * n
	for i in n:
		var t := (i + first) * step
		var p: Vector3 = c.point_at(t) + Vector3.DOWN * 1.0  # on the snow
		var side: Vector3 = c.direction_at(t).cross(Vector3.UP)
		var col := Color(0.85, 0.1, 0.1) if i % 2 == 0 else Color(0.1, 0.25, 0.85)
		for k in 2:
			var q := p + side * half_w * (1.0 if k == 0 else -1.0) + Vector3.UP * 0.5
			mm.set_instance_transform(2 * i + k, Transform3D(Basis.IDENTITY, q))
			mm.set_instance_color(2 * i + k, col)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	_markers.add_child(mmi)


func _banner(at: float, text: String, col: Color, half_w := GATE_HALF_W) -> void:
	_banner_at(course.point_at(at) + Vector3.DOWN * 1.0, course.direction_at(clampf(at, 3.0, course.length - 3.0)), text, col, half_w)


func _banner_at(p: Vector3, d: Vector3, text: String, col: Color, half_w := GATE_HALF_W) -> void:
	var b := Node3D.new()
	b.position = p
	b.basis = Basis.looking_at(d, Vector3.UP)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	for x in [-half_w, half_w]:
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
	box.size = Vector3(2.0 * half_w + 0.4, 0.9, 0.15)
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
	_hud.process_mode = Node.PROCESS_MODE_ALWAYS  # the pause's buttons run while the tree is paused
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
	_build_hud_stacks(riding)
	_distance = _label(_bars, 22, Vector2.ZERO)
	_distance.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_progress = ProgressBar.new()
	_progress.show_percentage = false
	_progress.custom_minimum_size = Vector2(BAR_W, 16)
	_bars.add_child(_progress)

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
	if career.note != "":
		var note := Label.new()
		note.name = "CareerNote"
		note.text = career.note
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.custom_minimum_size.x = 760.0  # the runs' width: a wrapping label has no width of its own
		note.add_theme_color_override("font_color", Color(1.0, 0.75, 0.3))
		box.add_child(note)
	_add_free_ride_entry(box)
	_build_picker(box)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(760, 640)
	box.add_child(scroll)
	var lists := VBoxContainer.new()  # the events over the runs, scrolled together
	lists.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(lists)
	_event_list = VBoxContainer.new()
	lists.add_child(_event_list)
	_menu_list = VBoxContainer.new()
	_menu_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lists.add_child(_menu_list)
	var help := Label.new()
	help.text = "1-9 or click to ride.   Right mouse looks, WASD/QE flies, Shift is faster."
	box.add_child(help)
	_add_settings_entry(box)
	_build_pause(box)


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
	b.text = "Settings: graphics and sound"
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(func() -> void:
		_menu_page(true)
		screen.open())
	screen.closed.connect(func() -> void:
		_menu_page(false)
		b.grab_focus())
	box.add_child(b)


const BAR_W := 800.0    # px, the bars' column
const TRICK_W := 1000.0 # px, the trick line, which a long landing wraps to


## The HUD's two stacks (U1). Each line and bar the ride shows over the snow goes in one of them, not at a pixel
## offset of its own, so a line that gains a row pushes the rest along and nothing prints over anything: the top
## column, centred under the clock and growing down, and the bottom stack, standing on the bottom edge and growing
## up, with the bars' column centred over the key lines. The corners keep their anchors: the clock top left, the
## speed and the places top right, the count and a level-up's choices in the middle.
func _build_hud_stacks(riding: Control) -> void:
	_top_lines = VBoxContainer.new()
	_top_lines.name = "TopLines"
	_top_lines.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_top_lines.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_top_lines.custom_minimum_size.x = TRICK_W  # its lines fill it and wrap, so a long name can't widen it into the corners
	_top_lines.offset_top = 64
	_top_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	riding.add_child(_top_lines)
	_bottom_lines = VBoxContainer.new()
	_bottom_lines.name = "BottomLines"
	_bottom_lines.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bottom_lines.offset_left = 24
	_bottom_lines.offset_right = -24
	_bottom_lines.offset_top = -16
	_bottom_lines.offset_bottom = -16
	_bottom_lines.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bottom_lines.add_theme_constant_override("separation", 8)
	_bottom_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	riding.add_child(_bottom_lines)
	_bars = VBoxContainer.new()
	_bars.name = "Bars"
	_bars.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_bars.custom_minimum_size.x = BAR_W
	_bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_lines.add_child(_bars)
	var keys := VBoxContainer.new()  # the trick keys over the legend, spaced as one label's lines are
	keys.name = "Keys"
	keys.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_lines.add_child(keys)
	_legend = _label(keys, 16, Vector2.ZERO)
	_legend.name = "Legend"
	_legend.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_legend.text = "A/D steer or lean on a rail   W tuck/push   S brake   Space jump or leave a rail   Q boost   R checkpoint   P autopilot   Tab free camera   Esc pause"
	keys.add_theme_constant_override("separation", _legend.get_theme_constant("line_spacing"))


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


var _trick: Label
var _trick_text := ""
var _trick_until := 0         # physics frame the landing line shows until


## The line under the clock: the tricks while in the air, then for a moment how the landing went. It is TRICK_W wide and
## a longer one wraps; it keeps two lines' room, so what is under it stays put while one comes and goes. The trick keys
## go over the legend.
func _build_trick_hud() -> void:
	_trick = _label(_top_lines, 28, Vector2.ZERO)
	_trick.name = "TrickLine"
	_top_lines.move_child(_trick, 0)
	_trick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_trick.text = "Ag\nAg"
	_trick.custom_minimum_size.y = _trick.get_minimum_size().y
	_trick.text = ""
	_trick.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_trick_keys = _label(_legend.get_parent(), 16, Vector2.ZERO)
	_trick_keys.name = "TrickKeys"
	_legend.get_parent().move_child(_trick_keys, _legend.get_index())
	_trick_keys.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_trick_keys.text = _trick_keys_text()
	rider.landed.connect(_on_landed)
	rider.crashed.connect(_on_crashed)
	rider.wall_rode.connect(_on_wall_rode)
	rider.grinded.connect(_on_grinded)
	rider.manualled.connect(_on_manualled)
	rider.swung.connect(_on_swung)


## The trick keys for the profile the rider is on; a deck with no bindings adds its own.
func _trick_keys_text() -> String:
	var keys := "In the air: J/L spin   I/K flip   Shift grab (+W %s, +S %s, else %s)   E ride a wall   C web" % [
			profile.grab_tuck.to_lower(), profile.grab_brake.to_lower(), profile.grab_plain.to_lower()]
	if profile.deck_free:
		keys += "\nU kickflip   O heelflip   M pop shove-it   N 360 shove-it (U+N a 360 flip)   On the snow: Shift manual (+W nose)"
	if profile.skins_path != "":
		keys += "\nT skins on or off: W walks uphill"
	if free_ride:
		keys += "\nFree-ride: G map   H heli   F out of the bindings: W/S walk, A/D turn, Space mantle or take a wall"
	return keys


func _update_trick_hud() -> void:
	var names: Array = rider.air_tricks()
	# By Rider.mode(). Down and sunk have no line of their own: they show the crash's, or the air's tricks. Before mode() a
	# rider sunk on skins read "On skins" until it was put back, and one that crashed on a web "Web" for that frame.
	match rider.mode():
		Rider.Mode.CHANGING:
			_trick.text = "Changing over"
		Rider.Mode.SKINS:
			_trick.text = _trick_text if Engine.get_physics_frames() < _trick_until \
					else "On skins   %d m/h up%s" % [roundi(maxf(rider.velocity.y, 0.0) * 3600.0), "   x%d" % lapse if lapse > 1 else ""]
		Rider.Mode.WALL:
			_trick.text = "Wallride"
		Rider.Mode.GRIND:
			var mark := clampi(roundi(rider.grind_lean / Rider.GRIND_FALL * 5.0) + 5, 0, 10)
			_trick.text = "Grind %d m   %s|%s" % [roundi(rider.grind_m), "-".repeat(mark), "-".repeat(10 - mark)]
		Rider.Mode.ROPE:
			_trick.text = " + ".join(PackedStringArray(["Web %d m" % roundi(rider.rope.length)] + names))
		_:
			if not names.is_empty():
				_trick.text = " + ".join(PackedStringArray(names))
			elif Engine.get_physics_frames() < _trick_until:
				_trick.text = _trick_text
			elif _climbed_out():
				_trick.text = "No step-up left: %s" % ("T for skins" if rider.can_tour() else "F to walk")
			else:
				_trick.text = ""


## W held up a rise in a free-ride with the step-up's budget spent: it only holds the rider there.
func _climbed_out() -> bool:
	return free_ride != null and not on_foot and rider.on_snow and rider.tuck and rider.climb_left <= 0.0 \
			and rider.heading.dot(rider.ground_normal) < -0.05 and rider.velocity.length() < Rider.WALK_V


func _on_landed(l: Dictionary) -> void:
	var paid: int = scoring.landed(l)
	if survival:
		survival.landed(l.result, l.tricks.size())
	if l.result == "clean" and l.tricks.is_empty():
		return
	var what: String = {"clean": "Landed", "hard": "Hard landing", "stumble": "Stumbled", "crash": "Crashed"}[l.result]
	var tricks := ": " + " + ".join(PackedStringArray(l.tricks)) if not l.tricks.is_empty() else ""
	var why: String = {"tilted": ", not upright", "sideways": ", sideways", "deck": ", off the deck", "efh": ", too hard", "edge": " on the wall's edge"}.get(l.why, "")
	_trick_text = "%s%s   EFH %.1f m%s%s" % [what, tricks, l.efh, why, scoring.paid_line(paid)]
	_trick_until = Engine.get_physics_frames() + int(2.5 * Engine.physics_ticks_per_second)


func _on_wall_rode(w: Dictionary) -> void:
	_trick_text = "%s   %.0f m along, %.1f m up%s" % [w.name, w.distance_m, w.height_m, scoring.paid_line(scoring.wall_rode(w))]
	_trick_until = Engine.get_physics_frames() + int(2.5 * Engine.physics_ticks_per_second)


func _on_grinded(g: Dictionary) -> void:
	var how: String = {"balance": ", lost balance", "slow": ", out of speed", "blocked": ", blocked"}.get(g.end, "")
	_trick_text = "Grind %d m%s%s" % [roundi(g.length_m), how, scoring.paid_line(scoring.grinded(g))]
	_trick_until = Engine.get_physics_frames() + int(2.5 * Engine.physics_ticks_per_second)


func _on_manualled(m: Dictionary) -> void:
	_trick_text = "%s %.1f s%s" % [m.name, m.s, scoring.paid_line(scoring.manualled(m))]
	_trick_until = Engine.get_physics_frames() + int(2.5 * Engine.physics_ticks_per_second)


func _on_swung(w: Dictionary) -> void:
	if w.s < Rider.WALL_RIDE_MIN_S:  # a tap, as for a wall ride
		return
	_trick_text = "Web %.1f s   top %d km/h" % [w.s, roundi(w.top_v * 3.6)]
	_trick_until = Engine.get_physics_frames() + int(2.5 * Engine.physics_ticks_per_second)


func _on_crashed(c: Dictionary) -> void:
	scoring.crashed(c)
	if biathlon:
		biathlon.fell()
	if c.why == "wall":
		_trick_text = "Crashed into a wall at %d km/h" % roundi(c.into * 3.6)
		_trick_until = Engine.get_physics_frames() + int(2.5 * Engine.physics_ticks_per_second)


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
var _autopilot_on := false     # P's choice: an event keeps it from stage to stage (_set_driver())
var _player_finish := INF
var _result := Result.RIDING   # the stage's result (Result): set by _start_stage(), _finish() and _stage_result()
var _riding := ""              # the stage the riders on the course are riding (stage moves on first)
var _arch := Vector3.ZERO      # a freeride's finish arch, on the snow, and the way through it
var _arch_dir := Vector3.FORWARD
var _gate_y := 0.0
var _next_gate := 0            # the next of a slalom's gates (course.gates)
var _missed := 0               # the gates this run has missed
var _event_rider := ""         # the kind this event puts the rider on, or "" for the picker's
var _positions: Label
var _event_list: VBoxContainer


func _judge(run: Dictionary) -> Variant:
	return panel.score(run)


## The heat's places, under the speed.
func _build_event_hud() -> void:
	_positions = _label(_hud.get_node("Riding"), 26, Vector2.ZERO)
	_positions.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_positions.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_positions.offset_left = -420
	_positions.offset_right = -24
	_positions.offset_top = 76


## The events over the runs: this map's first, by venue, as buttons Event_<id>, those not built yet greyed with the
## reason. A venue's races (format "race") fold under one heading, closed at first. The other maps' events are
## under the runs, each behind the fold beside its bus (_bus_venues); with no buses they stay here, greyed "by bus".
func _fill_events() -> void:
	for c in _event_list.get_children():
		_event_list.remove_child(c)
		c.queue_free()
	if events_data.get("events", []).is_empty():
		return
	var venues := _event_venues()
	var behind: Array = []
	for vs in _bus_venues().values():
		behind += vs
	_event_list.add_child(_heading("Events"))
	for v in venues:
		if not v in behind:
			_add_venue(_event_list, v)
	_event_list.add_child(_heading("Runs: timed, or Trick beside each"))


## The venues with events: this map's first, then the others as events.json lists them.
func _event_venues() -> Array:
	var venues: Array = [_map_key()]
	for e in events_data.get("events", []):
		if not e.venue in venues:
			venues.append(e.venue)
	return venues


func _map_key() -> String:
	return String(get_parent().get_meta("map_key", "seattle"))


## Which other maps' events go behind which bus, {route key: [venues]}: a map's behind the bus to it, and on a map
## with only one bus out (a ski area's, back to Seattle) every other map's behind that one, each under its venue's
## name. A map no bus here goes to stays over the runs, and so does every other map's with no Maps autoload.
func _bus_venues() -> Dictionary:
	var out := {}
	if _maps == null:
		return out
	var keys: Array = _maps.departures().map(func(r: Dictionary) -> String: return r.key)
	for v in _event_venues().slice(1):
		var k = v if v in keys else (keys[0] if keys.size() == 1 else null)
		if k != null:
			out[k] = out.get(k, []) + [v]
	return out


## Venue v's events into box, under its name if named: a button each (one per rider for an event with riders of its
## own), then its races in one fold. Returns every event button it added, the folded ones too.
func _add_venue(box: VBoxContainer, v: String, named := true) -> Array:
	var at: Array = events_data.get("events", []).filter(func(e): return e.venue == v)
	if at.is_empty():
		return []
	if named:
		box.add_child(_heading("  %s" % _venue_name(v), 18))
	var shown: Array = []
	var races: Array = []
	for e in at:
		for b in _event_buttons(e, v):
			if e.format == "race":
				races.append(b)
			else:
				box.add_child(b)
				shown.append(b)
	if not races.is_empty():
		var items := VBoxContainer.new()
		for b in races:
			items.add_child(b)
		box.add_child(_fold("races_%s" % v, "Races", items, races))
	return shown + races


func _venue_name(v: String) -> String:
	return String(events_data.get("venues", {}).get(v, v))


## Event e's buttons at venue v: one, or one per rider of its own ("riders", the default first), each with its own
## results; greyed with the reason it can't be ridden from here.
func _event_buttons(e: Dictionary, v: String) -> Array:
	var why := ""
	if v != _map_key():
		why = "by bus"
	elif e.get("needs", "") != "":
		why = "%s builds it" % e.needs
	elif _course_named(e.get("course", "")) == null:
		why = "its run isn't on this map"
	var out: Array = []
	for kind: String in e.get("riders", [""]):
		var id := _career_id(e, kind)
		var b := Button.new()
		b.name = "Event_%s" % id
		b.text = "    %s   %s%s%s" % [e.name, _event_line(e, kind), career.medal_line(id), "   (%s)" % why if why != "" else ""]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 20)
		b.disabled = why != ""
		b.pressed.connect(start_event.bind(e, kind))
		b.set_meta("career_id", id)
		out.append(b)
	return out


## Under bus `key`'s button: the events of the venues it goes to, in a fold of their own, so pressing the bus still
## boards it. One venue goes in unnamed (the bus names it); a ski area's one bus holds each under its name.
func _add_bus_fold(key: String, venues: Array) -> void:
	var items := VBoxContainer.new()
	var buttons: Array = []
	for v in venues:
		buttons += _add_venue(items, v, venues.size() > 1)
	if buttons.is_empty():
		return
	var names := PackedStringArray(venues.map(_venue_name))
	var at := names[0] if names.size() == 1 else "%s and %s" % [", ".join(names.slice(0, -1)), names[-1]]
	var fold := _fold("bus_%s" % key, "Events at %s, by bus" % at, items, buttons)
	fold.get_node("Toggle").add_theme_font_size_override("font_size", 18)
	_menu_list.add_child(fold)


## Each fold's state by key ("races_seattle", "bus_stevens"): true once the player opens it. Kept through a refill
## of the list (a rider pick, back from a run); a new map starts with every fold closed.
var _folds_open := {}


## A fold named Fold_<key>: a toggle over items, closed at first and after that as the player left it. The toggle
## reads "▸ <title>: <buttons>" and the medals held in them, so a closed fold hides no result.
func _fold(key: String, title: String, items: VBoxContainer, buttons: Array) -> VBoxContainer:
	var fold := VBoxContainer.new()
	fold.name = "Fold_%s" % key
	var open: bool = _folds_open.get(key, false)
	var t := Button.new()
	t.name = "Toggle"
	t.toggle_mode = true
	t.button_pressed = open
	t.alignment = HORIZONTAL_ALIGNMENT_LEFT
	t.add_theme_font_size_override("font_size", 20)
	var said := "%s: %d%s" % [title, buttons.size(), _medals_held(buttons)]
	t.text = "    %s %s" % ["▾" if open else "▸", said]
	fold.add_child(t)
	items.name = "Items"
	items.visible = open
	fold.add_child(items)
	t.toggled.connect(func(on: bool) -> void:
		_folds_open[key] = on
		items.visible = on
		t.text = "    %s %s" % ["▾" if on else "▸", said])
	return fold


## The medals held in these event buttons, the best of each button's clean and assisted ones: "   Gold 1, Bronze 2",
## or "" for none.
func _medals_held(buttons: Array) -> String:
	var order := ["gold", "silver", "bronze"]
	var n := [0, 0, 0]
	for b in buttons:
		var id: String = b.get_meta("career_id")
		var best := order.size()
		for k in [id, Bests.key_in(id, Bests.ASSISTED)]:
			var i := order.find(career.medals.get(k, ""))
			if i >= 0:
				best = mini(best, i)
		if best < order.size():
			n[best] += 1
	var held := PackedStringArray()
	for i in order.size():
		if n[i] > 0:
			held.append("%s %d" % [order[i].capitalize(), n[i]])
	return "   " + ", ".join(held) if not held.is_empty() else ""


func _heading(text: String, size := 22) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	return l


## The career file's key for event e on the rider of that kind: the event's id on its default rider or
## where it has none of its own, else with the kind after it, so each rider keeps its own best.
func _career_id(e: Dictionary, kind: String) -> String:
	var kinds: Array = e.get("riders", [])
	return e.id if kinds.is_empty() or kind == "" or kind == kinds[0] else "%s_%s" % [e.id, kind]


## An event's format and best result, for the menu. kind: the rider of its own it is ridden on, if any.
func _event_line(e: Dictionary, kind := "") -> String:
	var b: Dictionary = career.best.get(_career_id(e, kind), {})
	match e.format:
		"banked_slalom":
			var who := "skis" if kind == "ski" else "the %s" % kind
			return "on %s, the faster of 2 runs%s" % [who, Bests.line(b, "time_s", _shown_time)]
		"timed":
			return "timed, %.2f km%s" % [_event_m(e) / 1000.0, Bests.line(b, "time_s", _shown_time)]
		"cross":
			return "cross, %d riders, %.2f km%s" % [int(events_data.get("cross_field", {}).get("riders", 16)),
					_event_m(e) / 1000.0, Bests.line(b, "place", _shown_place)]
		"race":
			return "race, %d rivals, %.2f km%s" % [events_data.get("race_rivals", []).size(), _event_m(e) / 1000.0,
					Bests.line(b, "place", _shown_place)]
		"slopestyle":
			return "slopestyle, best of 2, %.2f km%s" % [_event_m(e) / 1000.0, Bests.line(b, "score", _shown_score)]
		"big_air":
			return "big air, best 2 of 3 different tricks%s" % Bests.line(b, "score", _shown_score)
		"freeride":
			return "freeride, gate to arch%s%s" % [Bests.line(b, "score", _shown_score), Bests.line(b, "time_s", _shown_time)]
		"biathlon":
			return "biathlon, %d loops of %.2f km, prone and standing%s" % [Biathlon.LOOPS, _line_m(e.loop) / 1000.0,
					Bests.line(b, "time_s", _shown_time)]
		"survival":
			return "survival, %d:00 then the swarm%s" % [int(Survival.TIMER_S / 60.0), Bests.line(b, "survived_s", func(t: float, cat: String) -> String:
				return "%s, %d kills" % [_time(t), int(Bests.read(b, "kills", cat, 0))])]
	return e.format


func _shown_time(t: float, _cat: String) -> String:
	return _time(t)


func _shown_place(place: float, _cat: String) -> String:
	return Events.ordinal(int(place))


func _shown_score(score: float, _cat: String) -> String:
	return "%.2f" % score


func _course_named(n: String):
	for c in courses:
		if c.name == n:
			return c
	return null


## The line event e rides: its course, or the stretch s0_m to s1_m of it if it names one.
func _ridden_line(e: Dictionary, c):
	return Events.slice(c, e.get("s0_m", 0.0), e.s1_m) if e.has("s1_m") else c


## Metres along the line event e rides; its length_m (events.json) when its course isn't on this map.
func _event_m(e: Dictionary) -> float:
	var c = _course_named(e.get("course", ""))
	return float(e.get("length_m", 0.0)) if c == null else float(e.get("s1_m", c.length)) - float(e.get("s0_m", 0.0))


## Starts event e (events.json) at its first stage. kind: the rider of its own to ride it on, its default
## if not given; an event without its own rides on the picker's.
func start_event(e: Dictionary, kind := "") -> void:
	var c = _course_named(e.get("course", ""))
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
		"biathlon":
			biathlon = Biathlon.Race.new(e, _terrain, hash(e.id) ^ biathlon_seed)
			_event_course = biathlon.loop
			stage = "biathlon"
			_carry_rifle()
		"survival":
			var world = Survival.CityWorld.new(_terrain, rider.get_world_3d().direct_space_state, Survival.sound_y(get_parent()))
			survival = Survival.Run.new(world, hash(e.id) ^ (survival_seed if survival_seed >= 0 else Time.get_ticks_usec()))
			survival.instant_pick = survival_instant
			var order: Array = e.get("shuttle", []).map(_course_named).filter(func(x): return x != null)
			survival.add_courses(_open_courses(), order, c, Survival.join_s(e, c))
			_event_course = Survival.way_on(e, c, _terrain)
			stage = "survival"
			_carry_rifle()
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
	_player_finish = INF
	_riding = stage
	_clear_others()
	_start(_event_course)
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
		var arch: float = active_event.get("arch_s_m", course.length)
		_respawn(gate)
		respawns = 0
		_gate_y = course.point_at(gate).y - 1.0
		_arch = course.point_at(arch) + Vector3.DOWN * 1.0
		_arch_dir = course.direction_at(arch)
	if survival:
		_keep_ground()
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
	if _terrain:
		_ground = Events.ground_strip(_terrain, _event_course, GROUND_HALF_W)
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
	_show_trick_keys()
	_free_pause = 0.0
	hold_rider(Hold.PUT_BACK, false)
	if _heli:
		_heli.stop()
		_heli = null
	if _maps:
		_maps.held = false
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
	biathlon = null
	survival = null
	if _survival_view:  # the markers stay till the next build, but the picker shouldn't stand among 300 frozen zombies
		_survival_view.queue_free()
		_survival_view = null
	_shuttle_pause = 0.0
	hold_rider(Hold.SHUTTLE, false)
	_set_lapse(1)  # a survival's slow time, and a free-ride's lapse
	tour_allowed = false  # and with it the step-up's budget
	_show_survival_hud(false)
	_stopping = false
	_shooter = null
	_lap_off_s = 0.0
	if _rifle:
		_rifle.queue_free()
		_rifle = null
		_lie_down(false)
	if _reticle:
		_reticle.visible = false
	_result = Result.RIDING
	_autopilot_on = false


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
	_set_driver(Driver.KEYS if _autopilot else Driver.AUTO)
	if _autopilot:
		_autopilot.s = s  # P mid-run: the pilot takes up where the rider is
	if free_ride and not _autopilot:  # a gate the autopilot stood in waits till the keys ride out of it
		free_ride.settle(rider.global_position)


## Enter after a run: the same run again, the event's next stage, or the event again once it is over.
func _next() -> void:
	if active_event.is_empty():
		_start(course)
	elif _result == Result.OVER:
		start_event(active_event, _event_rider)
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
		elif at.dist > OFF_RESET_M or r.global_position.y < _low_y - 30.0:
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
		_say("You knocked %s down" % o.name)
	else:
		var push: Vector3 = Rivals.knock_push(o.rider, rider)
		o.rider.velocity -= push
		rider.knock_down(o.id, push)
		_say("%s knocked you down" % o.name)


## A line under the clock for a moment, where the tricks' go.
func _say(what: String) -> void:
	_trick_text = what
	_trick_until = Engine.get_physics_frames() + int(2.5 * Engine.physics_ticks_per_second)


## What a run is kept and raced under: a line and a rider, whether timed or an event's. A freeride, a biathlon and a
## stretch of a course end somewhere else on it, so each has its own; a survival has no line to race.
func _ghost_key() -> String:
	if survival:
		return ""
	if active_event.get("format", "") in ["freeride", "biathlon"] or active_event.has("s1_m"):
		return "%s [%s]" % [active_event.id, profile.name]
	return _best_key(course)


func _all_others_in() -> bool:
	for o in others:
		if not o.done:
			return false
	return true


## A freeride ends through the arch: across its plane, within FINISH_HALF_W of it and ARCH_Y_M of
## its height. Straying from the line puts nobody back; only falling out of the map does, to the gate.
func _follow_freeride() -> void:
	var d := rider.global_position - _arch
	if d.dot(_arch_dir) >= 0.0 and absf(d.dot(_arch_dir.cross(Vector3.UP))) <= FINISH_HALF_W and absf(d.y) <= ARCH_Y_M:
		_finish()
		return
	if rider.global_position.y < _arch.y - 60.0:
		_start_stage()
		return
	_middle.text = ""


## The heat's riders in order: in at the finish by time, then the rest by how far along they are.
func _heat_order() -> Array:
	var rows := [{"id": Events.PLAYER, "finish": _player_finish, "s": s}]
	for o in others:
		rows.append({"id": o.id, "finish": o.finish, "s": o.s})
	rows.sort_custom(func(a, b): return a.finish < b.finish or a.finish == b.finish and a.s > b.s)
	return rows.map(func(r): return r.id)


func _update_positions() -> void:
	if biathlon:
		return  # the heart rate and the bout's targets, _update_biathlon_hud()
	if not _riding in ["heat", "race"] or active_event.is_empty():
		_positions.text = ""
		return
	var lines := []
	var order := _heat_order()
	for i in order.size():
		var id: String = order[i]
		var t: float = _player_finish if id == Events.PLAYER else _other(id).finish
		lines.append("%d  %s%s" % [i + 1, "You" if id == Events.PLAYER else _other(id).name, "  %s" % _time(t) if t < INF else ""])
	_positions.text = "\n".join(PackedStringArray(lines))


func _other(id: String) -> Dictionary:
	for o in others:
		if o.id == id:
			return o
	return {}


func _stage_name() -> String:
	match stage:
		"qualification":
			return "qualification"
		"heat":
			return heat.get("name", "heat").to_lower()
		"race":
			return "%d rivals" % others.size()
		"biathlon":
			return _biathlon_stage()
		"survival":
			return "survival"
		"run":
			var k: int = mini(judged.runs.size() + (0 if state == State.DONE else 1), judged.needed)
			return "run %d of %d" % [maxi(k, 1), judged.needed] if judged.needed > 1 else "run"
	return ""


## Once the rider and the others are in: the stage's result, and the event's when it is the last. Each format's result
## returns whether the event is over.
func _stage_result() -> void:
	if stage in ["qualification", "heat", "race"] and not _all_others_in():
		_middle.text = "%s\n%s" % [_time(_player_finish) if _player_finish < INF else "Out", "the others are still riding"]
		return
	_note_assists()
	var over := false
	match stage:
		"qualification":
			over = _qualified()
		"heat":
			over = _heat_ridden()
		"race":
			over = _race_ridden()
		"biathlon":
			over = _biathlon_result()
		"survival":
			over = _survival_result()
		"run":
			over = _judged_run()
	_result = Result.OVER if over else Result.READY_NEXT
	if over:
		career.save()
		_middle.text += "\nEnter: again   Esc: events"
	else:
		_middle.text += "\nEnter: next   Esc: events"


## The field seeded by the qualification: each rider's own time. The heats come next: the event goes on.
func _qualified() -> bool:
	var times := {Events.PLAYER: _player_finish}
	for o in others:
		times[o.id] = o.finish
	bracket.seed_from(times)
	_keep_qualification(_player_finish)
	career.save()
	stage = "heat"
	heat = bracket.heat_of(Events.PLAYER)
	var who := []
	for id in heat.riders:
		who.append(bracket.riders[id].name)
	_middle.text = "Qualified %s of %d in %s%s\n%s: %s" % [Events.ordinal(bracket.seeds.find(Events.PLAYER) + 1),
			bracket.seeds.size(), _time(_player_finish), Bests.mark(scoring.assists()),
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
		_middle.text = "%s, through to the %s" % [line, heat.name.to_lower()]
		return false
	var final_place: int = bracket.place_of(Events.PLAYER)
	var medal := Events.medal_for_place(final_place)
	career.keep(active_event.id, "place", final_place, false, _event_used())
	if medal != "":
		career.award(active_event.id, medal, _event_used())
	_middle.text = "%s\n%s place%s" % [line, Events.ordinal(final_place),
			": %s medal" % medal if medal != "" else ""]
	return true


## A race's finish order, SSX's way: the places as they crossed the line, the rest by how far they got. Medals
## go by place, and the best place and time are kept. A race is one stage: it is over.
func _race_ridden() -> bool:
	var order := _heat_order()
	var place := order.find(Events.PLAYER) + 1
	var medal := Events.medal_for_place(place)
	career.keep(active_event.id, "place", place, false, _event_used())
	career.keep(active_event.id, "time_s", _player_finish, false, _event_used())
	if medal != "":
		career.award(active_event.id, medal, _event_used())
	var lines := []
	for i in order.size():
		var id: String = order[i]
		var t: float = _player_finish if id == Events.PLAYER else _other(id).finish
		lines.append("%s  %s  %s" % [Events.ordinal(i + 1), "You" if id == Events.PLAYER else _other(id).name, _time(t)])
	_middle.text = "%s\n%s place%s" % ["\n".join(PackedStringArray(lines)), Events.ordinal(place),
			": %s medal" % medal if medal != "" else ""]
	return true


## A judged run scored by the hook; after the last run the event's score and medal. Returns whether that was the last.
func _judged_run() -> bool:
	if active_event.format in ["banked_slalom", "timed"]:
		return _timed_run()
	var run: Dictionary = scoring.watch.run(active_event.format, judged.runs.size() + 1)
	run.merge({"event": active_event.id, "time_s": _player_finish, "landings": rider.landings.duplicate(true),
			"trick": Judging.main_trick(run.airs), "assists": scoring.assists()})
	var score = judged.add(run)
	if active_event.format == "freeride":
		career.keep(active_event.id, "time_s", _player_finish, false, scoring.assists())
	var head := _stage_name()
	var line := "%s %s: %s" % [head.left(1).to_upper() + head.substr(1), _time(_player_finish),
			"%.2f points%s" % [score, Judging.panel_line(panel.last)] if score != null else "no score"]
	if not judged.done():
		career.save()
		_middle.text = line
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
	_middle.text = "%s\n%s%s" % [line, "%.2f points" % result if result != null else "No score",
			": %s medal" % medal if medal != "" else ""]
	return true


## A run of a banked slalom or a timed event: its time counts unless it missed a gate, and the event's result
## is the faster of the runs that count, kept for the rider it was ridden on. Each category has its own time and medal,
## by its fastest run, as a judged event's do (the owner's call of 2026-11-06): a clean gold-pace run keeps its clean gold
## beside a faster boosted run's assisted one. Returns whether that was the last run.
func _timed_run() -> bool:
	judged.add(_player_finish, _missed)
	if _missed == 0:
		var cat: String = Bests.category(scoring.assists())
		if _player_finish < _timed_bests.get(cat, [INF])[0]:
			_timed_bests[cat] = [_player_finish, scoring.assists()]
	var head := _stage_name()
	var line := "%s %s%s" % [head.left(1).to_upper() + head.substr(1), _time(_player_finish),
			"   missed %d of %d gates: disqualified" % [_missed, course.gates.size()] if _missed > 0 else ""]
	if not judged.done():
		career.save()
		_middle.text = line
		return false
	var top: float = judged.best()
	var id := _career_id(active_event, _event_rider)
	var limits: Dictionary = active_event.get("medals_s", {})
	for cat: String in _timed_bests:
		var t: float = _timed_bests[cat][0]
		career.keep(id, "time_s", t, false, _timed_bests[cat][1])
		var won := Events.medal_for_time(t, limits)
		if won != "":
			career.award(id, won, _timed_bests[cat][1])
	var medal := Events.medal_for_time(top, limits)
	_middle.text = "%s\n%s%s" % [line, ("The faster run: %s" if judged.needed > 1 else "Time: %s") % _time(top) if top < INF else "No run counts",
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
var _skins_entry: Button       # the menu's start on skins
var walker                     # scripts/walker.gd, made the first time the rider steps out
var on_foot := false           # the walker is out and the rider paused and hidden


func _free_places():
	if _places == null:
		_places = FreeRide.Places.new(get_parent(), _terrain, rider.get_world_3d().direct_space_state, courses,
				events_data.get("events", []), _maps.stops() if _maps else [])
		if _maps:
			for m in _places.kerbs():
				_maps.add_stop(m.pos, m.routes)
		Heli.add_lifts(_places)
	return _places


func _map_overlay():
	if _overlay == null:
		_overlay = MapOverlay.new()
		_hud.add_child(_overlay)
		_overlay.setup(_free_places(), _terrain)
		_overlay.rider = rider
	return _overlay


## A button over the rider picker: pick a start on the map, then ride; and beside it the same, on skins, for a plank
## with them (pick_rider() keeps it so).
func _add_free_ride_entry(box: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.name = "FreeRideRow"
	var b := Button.new()
	b.name = "FreeRideButton"
	b.text = "Free-ride: pick a start on the map"
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 22)
	b.pressed.connect(_pick_free_ride_start)
	row.add_child(b)
	_skins_entry = Button.new()
	_skins_entry.name = "FreeRideSkins"
	_skins_entry.text = "On skins"
	_skins_entry.tooltip_text = "Start walking uphill on skins; T changes back to ride"
	_skins_entry.add_theme_font_size_override("font_size", 22)
	_skins_entry.pressed.connect(_pick_free_ride_start.bind(true))
	_skins_entry.disabled = profile == null or profile.skins_path == ""
	row.add_child(_skins_entry)
	box.add_child(row)


func _pick_free_ride_start(skins := false) -> void:
	_menu.visible = false
	if free_cam:
		free_cam.set_process(false)  # its WASD would fly it about under the map's cursor
	_map_overlay().pick(_free_ride_picked.bind(skins), _free_ride_not_picked)


func _free_ride_picked(p: Dictionary, skins := false) -> void:
	start_free_ride(Vector3(p.x, 0.0, p.z), p.mark.get("dir", Vector3.ZERO), skins)


func _free_ride_not_picked() -> void:
	_menu.visible = true
	if free_cam:
		free_cam.set_process(true)


## Starts a free-ride at (at.x, at.z), or by the nearest street or piste if that's water or a roof, facing
## dir, or downhill, on skins if skins says so and the plank has them (tour_from()). With no place given it starts at the
## map's first run.
func start_free_ride(at := Vector3.INF, dir := Vector3.ZERO, skins := false) -> void:
	_end_event()
	scoring.begin("")  # nothing scored and no meter, not the last run's: the boost is a race's (README, Playing)
	_hub_return = false
	if _maps:
		_maps.free_riding = true
	Features.set_course(get_parent(), "")
	var places = _free_places()
	free_ride = FreeRide.Session.new(places)
	rider.profile = FreeRide.cross_country(profile)
	_show_trick_keys()  # with the free-ride's own line
	tour_allowed = true
	if at.x == INF:
		at = places.marks[0].pos
		dir = places.marks[0].dir
	_free_from = at
	_free_dir = dir
	_free_skins = skins
	course = null
	_menu.visible = false
	for c in _markers.get_children():
		c.queue_free()
	for g in places.gates:
		_banner_at(g.pos, g.dir, g.name, MapOverlay.COLOR_GATE)
	rider.visible = true
	_set_driver(Driver.NONE)
	clock = 0.0
	_place_free_ride(places.drop_at(at.x, at.z, dir))
	respawns = 0
	if skins:
		tour_from(rider.global_position, rider.heading)
	free_ride.settle(rider.global_position)
	_map_overlay().bake()  # now, while the rider waits, rather than when G is pressed at speed
	_enter(State.COUNT)
	count = FREE_COUNT_S


## Puts the rider at a place Places gave, and the cameras and colliders with it.
func _place_free_ride(d: Dictionary) -> void:
	_free_body().place(d.pos + Vector3.UP * 0.15, d.dir)
	_sunk_s = 0.0
	_middle.text = ""
	_use_camera(chase, true)
	if _trees:
		_trees.target = _free_body()
		_trees.fill_now()


## A frame of the ride: nothing about a line, only the heart, the map's edge and the gates.
func _follow_free_ride(delta: float) -> void:
	clock += delta
	free_ride.tick(delta, _free_body())
	if _free_pause > 0.0:
		_free_pause -= delta
		if _free_pause <= 0.0:
			hold_rider(Hold.PUT_BACK, false)
		return
	var why: String = free_ride.why_back(_free_body(), delta)
	if why != "":
		_free_ride_back(why)
		return
	if on_foot:
		_middle.text = "Too deep to walk" if free_ride.sinking() else ""
		return
	_middle.text = "Sunk: too slow to skim" if free_ride.sinking() else ""
	if _autopilot == null:  # a gate starts its event for the player, not for the autopilot wandering by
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
	var d: Dictionary = free_ride.back(why, _free_body().global_position, _free_body().heading)
	_place_free_ride(d)  # place() puts the rider back on its riding plank, and ends a change-over
	if skins:
		rider.put_on_skins()
	free_ride.settle(d.pos)  # a gate it lands in, as a run's start often is, waits till it has been ridden out of
	respawns += 1
	hold_rider(Hold.PUT_BACK, true)
	_free_pause = SHUTTLE_PAUSE_S
	_trick_text = "Back on the %s%s" % [d.kind, ", on skins" if skins else ": the change-over stopped, T for skins" if stopped else ""]
	_trick_until = Engine.get_physics_frames() + int(2.5 * Engine.physics_ticks_per_second)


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
		return _menu.visible
	return state in [State.COUNT, State.RIDE] and free_ride != null and active_event.is_empty()


## The bus has the ride while it loads the next map (on), or has broken down and been let go (off): the rider, or the
## walker, and the clock stand still, and then go on as they were.
func hold_for_bus(on: bool) -> void:
	_bus_hold = on
	if on and _overlay:
		_overlay.show_map(false)
	if on and _maps:
		_maps.on_skins = free_ride != null and not on_foot and rider.on_skins() and not rider.changing_over()
	if on and lapse != 1:
		_set_lapse(1)
	hold_rider(Hold.BUS, on)


var heli_open := true          # Q2 sets this from the city's goal (docs/GAME_LOOP.md, "Rewards"); open until it lands
var heli_drops: Array = []     # what each drop was: {pos, kind, what, m, slope_deg, tried, search_ms, flight_m, moved_m}
var _heli                      # Heli.Flight, from the phone (its first Phase, the map up to pick on) to the drop


## H in a free-ride: the map, with the ride held still, and a pick on it is the flight.
func phone_heli() -> void:
	if not heli_open:
		_trick_text = Heli.LOCKED
		_trick_until = Engine.get_physics_frames() + int(2.5 * Engine.physics_ticks_per_second)
		return
	if _free_pause > 0.0:  # put back, waiting for the ground: as F waits, or the wait would freeze in the flight
		return
	_board_heli()
	_map_overlay().pick(fly_heli, _heli_back, Heli.PROMPT)


## Flies to a pick {x, z, mark}, as the map hands it to the flight phone_heli() made, or as a test hands one over with
## no phone. On foot, the walker waits where it stands while the heli looks, boards from there, and rides from the
## drop (_heli_dropped()); a search that finds nowhere leaves it on foot as it was.
func fly_heli(p: Dictionary) -> void:
	if _heli == null or _heli.phase != Heli.Phase.PICK:
		_board_heli()
	_heli.go(p)


## The one way onto the heli: the ride held and the riding HUD down (ENTER), no bus, and a flight at its first phase.
func _board_heli() -> void:
	if _heli:  # a pick while one flies: that one goes, machine, camera and all
		_heli.stop()
	_enter(State.HELI)
	if _maps:
		_maps.held = true
	_heli = Heli.Flight.new(self)


## The one way off the heli, dropped or not: riding again with the riding HUD up, held while a put-back's wait has time
## left (its own hold, kept through the flight), as it was when H was pressed. A flight that never took off (Esc on the
## map) goes with it.
func _heli_back() -> void:
	if _heli:
		_heli.stop()
		_heli = null
	if _maps:
		_maps.held = false
	if _trees:
		_trees.target = _free_body()
		_trees.fill_now()
	_free_body().visible = true  # a flight stopped after its pickup had it aboard
	_enter(State.RIDE, {"riding": true})


func _heli_failed() -> void:
	_heli = null
	_heli_back()
	_trick_text = "No safe place to drop there"
	_trick_until = Engine.get_physics_frames() + int(2.5 * Engine.physics_ticks_per_second)


## The door opens: the rider falls from the hover and lands as any rider lands.
func _heli_dropped(f) -> void:
	_heli = null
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
func _free_body() -> CharacterBody3D:
	return walker if on_foot else rider


## F: out of the bindings if the rider can, or back into them. Not in the library's elevator while it carries the rider up
## (the owner's call of 2026-11-08): the walker would start in the empty shaft.
func _toggle_foot() -> void:
	if _free_pause > 0.0:
		return
	if is_held(Hold.LIFT):
		_say("Not while the elevator moves")
		return
	if on_foot:
		var why: String = walker.click_in()
		if why != "":
			_say(why)
	elif rider.can_step_out():
		_step_out()
	else:
		_say("Stop to step out of the bindings")


func _step_out() -> void:
	if walker == null:
		walker = Walker.new()
		walker.name = "Walker"
		get_parent().add_child(walker)
		walker.setup(String(get_parent().get_meta("map_key", "seattle")))
		walker.refused.connect(_say)
		walker.clicked_in.connect(_click_in)  # in the walker's own step, as its bindings shut
	_set_driver(Driver.KEYS)  # it's the keys when it clicks back in, whatever was steering it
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
	if _trees:
		_trees.target = body
		_trees.fill_now()
	if _overlay:
		_overlay.rider = body


func _new_pilot():
	if free_ride:
		return FreeRide.RandomPilot.new(free_ride_seed if free_ride_seed >= 0 else Time.get_ticks_usec())
	return _new_autopilot()


func _update_free_ride_hud() -> void:
	_top.text = "Free-ride   %s" % _time(clock)
	_speed.text = "%d km/h" % roundi(_free_body().velocity.length() * 3.6)
	_progress.value = 100.0 * inverse_lerp(Biathlon.HR_REST, Biathlon.HR_MAX, free_ride.heart.bpm)  # the bar is the effort
	_distance.text = "%s   G: map" % walker.status() if on_foot else "%.1f km ridden%s%s   F: step out   G: map%s" % [free_ride.ridden_m / 1000.0,
			"   step-up %.0f m" % maxf(rider.climb_left, 0.0) if rider.climb_left < rider.climb_budget else "",
			"   autopilot" if _autopilot else "", "   H: heli" if heli_open else ""]
	_positions.text = "%d bpm" % roundi(free_ride.heart.bpm)


var biathlon                   # Biathlon.Race of the biathlon being ridden
## Scripts the autopilot's shots, one bool per shot and an array per bout ([] shoots on its own);
## a test sets it, and the seed of the sway.
var shot_script: Array = []
var biathlon_seed := 1
var _scope: Camera3D           # the view down the sights
var _reticle: Label
var _rifle: Node3D
var _range_node: Node3D
var _shooter                   # Biathlon.AutoShooter, or null on the keys
var _aim := Vector2.ZERO
var _stopping := false         # the autopilot is braking onto the mat
var _locate_m := 60.0          # m along the line the rider is looked for (Course.locate's window)
var _lap_off_s := 0.0          # s off the penalty lap


## The heart rate and the bout, under the speed, and the shooting keys and the sight on the mat.
func _update_biathlon_hud() -> void:
	var lines := ["%d bpm" % roundi(biathlon.heart.bpm)]
	if biathlon.phase == Biathlon.Race.Phase.SHOOT:
		var marks := ""
		for d in biathlon.bank.down:
			marks += "o" if d else "X"
		lines.append("%s  %s" % [biathlon.stance().capitalize(), marks])
		_trick.text = "A/D W/S aim   Shift hold breath   Space fire"
	elif biathlon.penalty_total > 0:
		lines.append("%d penalty lap%s" % [biathlon.penalty_total, "" if biathlon.penalty_total == 1 else "s"])
	_positions.text = "\n".join(PackedStringArray(lines))
	if _reticle:
		_reticle.visible = state == State.SHOOT


func _biathlon_stage() -> String:
	if biathlon.phase == Biathlon.Race.Phase.SHOOT:
		return "%s, shot %d of %d" % [biathlon.stance(), mini(biathlon.shots + 1, Biathlon.SHOTS), Biathlon.SHOTS]
	if biathlon.phase == Biathlon.Race.Phase.PENALTY:
		return "penalty lap %d of %d" % [mini(biathlon.penalty_done + 1, biathlon.penalty_laps), biathlon.penalty_laps]
	return "loop %d of %d" % [biathlon.loop_i + 1, Biathlon.LOOPS]  # and, finished, the last of them


func _line_m(xz: Array) -> float:
	var total := 0.0
	for i in xz.size() - 1:
		total += Vector2(xz[i][0], xz[i][1]).distance_to(Vector2(xz[i + 1][0], xz[i + 1][1]))
	return total


## A frame of skiing a biathlon's line. Returns whether _follow() is done with this frame; on the last
## loop it isn't, and finishes the run at the end of the line as on any other course.
func _follow_biathlon(delta: float, at: Dictionary) -> bool:
	biathlon.heart.update(delta, Biathlon.effort(rider))
	if biathlon.last_loop() and biathlon.phase == Biathlon.Race.Phase.LOOP:
		return false
	checkpoint = maxf(checkpoint, floorf(s / CHECKPOINT_M) * CHECKPOINT_M)
	if at.dist > OFF_RESET_M or rider.global_position.y < _low_y - 30.0:
		_stop_stopping()
		_respawn(checkpoint)
		return true
	if biathlon.phase == Biathlon.Race.Phase.PENALTY:
		if at.dist > LAP_OFF_M:  # off the oval nothing counts, and its window holds s where it was
			_lap_off_s += delta
			_middle.text = "Back on the penalty loop"
			if _lap_off_s > LAP_OFF_S:
				_lap_off_s = 0.0
				_respawn(s)
			return true
		_lap_off_s = 0.0
		_middle.text = ""
		biathlon.lap_at(s)
		if s >= course.length - 3.0:
			_next_loop()
		return true
	if _stopping:
		rider.steer = 0.0
		rider.tuck = false
		rider.brake = true
	var to_mat := Vector2(rider.global_position.x - biathlon.mat.x, rider.global_position.z - biathlon.mat.z).length()
	var near: bool = s > course.length / 2.0 and to_mat <= MAT_HINT_M
	_middle.text = "Stop on the mat" if near else ""
	var slow: bool = rider.velocity.length() <= MAT_STOP_MS
	if near and to_mat <= MAT_M:
		if _autopilot and not _stopping:
			_set_driver(Driver.STOP)
		if slow:
			_start_bout()
	elif _stopping and slow:  # stopped short of the mat, or sent back by R: on to it again
		_stop_stopping()
	return true


## The autopilot takes the rider on again after braking for the mat.
func _stop_stopping() -> void:
	if _stopping:
		rider.brake = false
		_set_driver(Driver.GO)


## On the mat: the rider still, the rifle off its back, the view down the sights. SHOOT follows the race: only a bout
## the race has begun puts the ride on the mat, and only its end (_end_bout()) takes it off.
func _start_bout() -> void:
	if not biathlon.start_bout(Vector2(rider.global_position.x - biathlon.mat.x, rider.global_position.z - biathlon.mat.z).length()):
		return
	Biathlon.show_targets(_range_node, biathlon.bank)
	_enter(State.SHOOT)
	_set_driver(Driver.MAT)
	rider.place(biathlon.mat + Vector3.UP * 0.15, biathlon.lane)
	if biathlon.stance() == "prone":
		_lie_down(true)
	Biathlon.shoulder(_rifle, biathlon)
	_aim = biathlon.bank.target_center(0)
	_middle.text = ""
	if _scope == null:
		_scope = Camera3D.new()
		_scope.name = "Scope"
		_scope.fov = SCOPE_FOV
		_scope.near = 1.0
		_scope.far = 2000.0
		get_parent().add_child(_scope)
		_reticle = _label(_hud.get_node("Riding"), 40, Vector2.ZERO)
		_reticle.text = "+"
		_reticle.set_anchors_preset(Control.PRESET_CENTER)
		_reticle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_reticle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_reticle.offset_left = -40
		_reticle.offset_right = 40
		_reticle.offset_top = -40
		_reticle.offset_bottom = 40
	_scope.global_position = biathlon.muzzle()
	_use_camera(_scope)


## A frame on the mat: the heart settles, the sight sways, the shooter aims and fires.
func _shoot(delta: float) -> void:
	clock += delta
	biathlon.heart.update(delta, 0.0)
	var hold := false
	var fire := false
	if _shooter:
		var d: Dictionary = _shooter.drive(biathlon, delta)
		_aim = d.aim
		hold = d.hold
		fire = d.fire
	else:
		_aim += AIM_MS * delta * Vector2(Input.get_axis("ride_left", "ride_right"),
				Input.get_axis("ride_brake", "ride_tuck"))
		hold = Input.is_action_pressed("ride_grab")
		fire = Input.is_action_just_pressed("ride_jump")
	biathlon.sway.advance(delta, biathlon.heart.bpm, biathlon.stance(), hold)
	_scope.look_at(biathlon.bank.world(_aim + biathlon.sway.offset), Vector3.UP)
	if fire:
		biathlon.fire(_aim)
		Biathlon.show_targets(_range_node, biathlon.bank)
		if biathlon.bout_over():
			_end_bout()


## The bout's targets left standing become penalty laps, skied from the mat before the next loop.
func _end_bout() -> void:
	var misses: int = biathlon.end_bout()
	if misses < 0:  # the race's bout isn't over: the ride stays on the mat with it
		return
	_enter(State.RIDE)  # the mat let go: _set_line() puts the rider on its line before the next physics tick
	_carry_rifle()
	_lie_down(false)
	if misses > 0:
		_set_line(biathlon.penalty_course(), LAP_WINDOW_M)
		_trick_text = "%d of %d: %d penalty lap%s" % [Biathlon.SHOTS - misses, Biathlon.SHOTS, misses, "" if misses == 1 else "s"]
	else:
		_set_line(biathlon.loop, 60.0)
		_trick_text = "%d of %d, clean" % [Biathlon.SHOTS, Biathlon.SHOTS]
	_trick_until = Engine.get_physics_frames() + int(2.5 * Engine.physics_ticks_per_second)


## Flat on the mat, square to the lane, or back up: the figure's to do. _start_bout() holds the rider
## 0.15 m over the mat.
func _lie_down(down: bool) -> void:
	rider.figure.lie_down(down, 0.15)


func _next_loop() -> void:
	biathlon.next_loop()
	_set_line(biathlon.loop, 60.0)


## Puts the rider at the start of line c, going: the clock runs on. P's choice gets a pilot made for the line, as at a
## stage's start (_new_pilot(), with the event's autopilot_limits).
func _set_line(c, window: float) -> void:
	course = c
	_locate_m = window
	_low_y = INF
	for p in c.points:
		_low_y = minf(_low_y, p.y)
	checkpoint = 0.0
	var kept := respawns
	_set_driver(Driver.AUTO if _autopilot_on else Driver.KEYS)
	_respawn(0.0)
	respawns = kept


## The rifle on the rider's back.
func _carry_rifle() -> void:
	if _rifle == null:
		_rifle = Biathlon.make_rifle()
		rider.figure.joint("Spine").add_child(_rifle)
	Biathlon.sling(_rifle)


## Over the line after the last loop: the time, the falls, and the medal by the event's limits. A biathlon is one stage:
## it is over.
func _biathlon_result() -> bool:
	biathlon.finish()
	career.keep(active_event.id, "time_s", _player_finish, false, _event_used())
	var medal := Events.medal_for_time(_player_finish, active_event.get("medals_s", {}))
	if medal != "":
		career.award(active_event.id, medal, _event_used())
	var bouts := []
	for r in biathlon.results:
		bouts.append("%s %d/%d" % [r.stance, r.hits, Biathlon.SHOTS])
	_middle.text = "%s\n%s, %d penalty lap%s, %s%s" % [_time(_player_finish), ", ".join(PackedStringArray(bouts)),
			biathlon.penalty_total, "" if biathlon.penalty_total == 1 else "s", biathlon.falls_line(), ": %s medal" % medal if medal != "" else ""]
	return true


var survival                   # Survival.Run of the survival being ridden
var survival_seed := -1        # a test sets it; otherwise each run has its own
var survival_instant := false  # a test: level-ups taken at once, with no slow time
var _survival_view: Node3D
var _survival_hud: Control
var _health_bar: ProgressBar
var _pointer: Label
var _pointer_box: VBoxContainer  # the pointer over its arrow, in the top column
var _arrow: Polygon2D
var _choices: Label
var _shuttle_pause := 0.0      # s left of waiting at a shuttle's drop
var _ground_at := Vector3.ZERO # the last place on the ground, and the way the rider was going there
var _ground_dir := Vector3.FORWARD
var _ground_s := 0.0           # s since it was kept
var _pointer_frame := 0


## A level-up takes one key per choice: 1, 2 and 3, or the D-pad's left, down and right.
func _add_choice_actions() -> void:
	var keys: Array[Key] = [KEY_1, KEY_2, KEY_3]
	var pad: Array[JoyButton] = [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT]
	for i in CHOICE_ACTIONS.size():
		if InputMap.has_action(CHOICE_ACTIONS[i]):
			continue
		InputMap.add_action(CHOICE_ACTIONS[i], 0.2)
		var e := InputEventKey.new()
		e.physical_keycode = keys[i]
		InputMap.action_add_event(CHOICE_ACTIONS[i], e)
		var b := InputEventJoypadButton.new()
		b.button_index = pad[i]
		InputMap.action_add_event(CHOICE_ACTIONS[i], b)


## A frame of the run. The run reads the rider and hands back only what ride.gd does anyway on any
## event: a drop at a course's start, a put-back, the brake at the finish line.
func _follow_survival(delta: float) -> void:
	survival.tick(delta, rider.global_position, rider.velocity, rider.on_snow, Biathlon.effort(rider), Survival.carve_of(rider))
	for i in CHOICE_ACTIONS.size():
		if Input.is_action_just_pressed(CHOICE_ACTIONS[i]):
			survival.choose(i)
			break  # one choice a frame: a second key would take one from the next offer, which nobody has seen
	_apply_time_scale()  # the speed the run asks for now; the project's once it is over (_finish(), DONE)
	_survival_view.sync(survival, delta, rider.global_position + Vector3.UP * 0.2, -rider.velocity.normalized())
	if survival.dead:
		_finish()
		return
	if _shuttle_pause > 0.0:
		_shuttle_pause -= delta
		if _shuttle_pause <= 0.0:
			hold_rider(Hold.SHUTTLE, false)
		return
	if survival.shuttle_ready != null:
		_take_shuttle()
		return
	if rider.sunk:
		_sunk_s += delta
		_middle.text = "Sunk: too slow to skim"
		if _sunk_s > SUNK_S:
			_survival_back()
		return
	var h: float = _terrain.data.get_height(rider.global_position) if _terrain else NAN
	if rider.global_position.y < (_low_y if is_nan(h) else h) - OFF_MAP_M:  # a hole may have a deck over it
		_survival_back()
		return
	_ground_s += delta
	if rider.on_snow and not rider.on_water and not rider.fallen and _ground_s >= GROUND_EVERY_S:
		_keep_ground()
	_middle.text = "Shuttle: hold still %.1f s" % (Survival.SHUTTLE_S - survival.shuttle_s) if survival.shuttle_s > 0.0 else ""
	if _autopilot:
		_stop_at_shuttle()
	elif _stopping:
		_stop_stopping()


## The autopilot's stop at the end of a line: braking in time for the marker, and on again if it comes
## to rest short of it, as it does for the biathlon's mat.
func _stop_at_shuttle() -> void:
	var end: Vector3 = course.points[-1]
	var to_end := Vector2(end.x - rider.global_position.x, end.z - rider.global_position.z).length()
	var left := maxf(course.length - s, to_end)  # past the end, s stays at it
	var spd: float = rider.velocity.length()
	if _stopping:
		rider.steer = 0.0
		rider.tuck = false
		rider.brake = true
		if spd <= Survival.STOP_MS and left > Survival.SHUTTLE_R_M:
			_stop_stopping()
		return
	var mu: float = rider.profile.mu_brake + rider.profile.mu_glide
	if left <= spd * spd / (2.0 * Rider.G * mu) + 4.0:
		_set_driver(Driver.STOP)


## The shuttle takes the rider to the next course's start, the clock still running. The zombies round
## the last place are left behind.
func _take_shuttle() -> void:
	var next = survival.shuttle_ready
	survival.moved()
	_stopping = false  # the stop is over; _set_line() gives the driving back
	_set_line(next, 60.0)
	hold_rider(Hold.SHUTTLE, true)
	_shuttle_pause = SHUTTLE_PAUSE_S
	_keep_ground()
	_trick_text = "Shuttle to %s" % next.name
	_trick_until = Engine.get_physics_frames() + int(2.5 * Engine.physics_ticks_per_second)


func _keep_ground() -> void:
	_ground_s = 0.0
	_ground_at = rider.global_position
	_ground_dir = rider.heading


## Off the map, sunk or R: back to the last place on the ground, for what that costs. The line stays
## as it was: leaving it costs nothing.
func _survival_back() -> void:
	survival.put_back()
	_sunk_s = 0.0
	rider.place(_ground_at + Vector3.UP * 0.15, _ground_dir)
	respawns += 1
	chase.snap()
	if _trees:
		_trees.fill_now()


## The run is over: the time survived, the kills and the level, and the medal by the event's limits. A survival is one
## stage: it is over.
func _survival_result() -> bool:
	var r = survival
	var id: String = active_event.id
	var used := _event_used()
	career.keep(id, "survived_s", r.t, true, used)
	career.keep(id, "kills", r.kills, true, used)
	career.keep(id, "level", r.level, true, used)
	var medal := Events.medal_for_survival(r.t, active_event.get("medals_survived_s", {}))
	if medal != "":
		career.award(id, medal, used)
	_choices.text = ""
	_middle.text = "Survived %s\n%d kills, level %d%s" % [_time(r.t), r.kills, r.level, ": %s medal" % medal if medal != "" else ""]
	return true


## The health bar under the XP bar, in the bars' column; the pointer to the nearest start and its arrow under the trick
## line; the level-up's choices in the middle.
func _build_survival_hud() -> void:
	_survival_hud = Control.new()
	_survival_hud.name = "SurvivalHUD"
	_survival_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_survival_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.get_node("Riding").add_child(_survival_hud)
	_health_bar = ProgressBar.new()
	_health_bar.name = "HealthBar"
	_health_bar.show_percentage = false
	_health_bar.custom_minimum_size = Vector2(BAR_W, 20)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.8, 0.15, 0.15)
	_health_bar.add_theme_stylebox_override("fill", fill)
	_bars.add_child(_health_bar)
	_pointer_box = VBoxContainer.new()
	_pointer_box.name = "Pointer"
	_pointer_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_lines.add_child(_pointer_box)
	_top_lines.move_child(_pointer_box, _trick.get_index() + 1)  # under the trick line, over the toasts
	_pointer = _label(_pointer_box, 24, Vector2.ZERO)
	_pointer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pointer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_arrow = Polygon2D.new()
	_arrow.polygon = PackedVector2Array([Vector2(0.0, -18.0), Vector2(12.0, 12.0), Vector2(0.0, 5.0), Vector2(-12.0, 12.0)])
	_arrow.color = Color(1.0, 0.9, 0.3)
	_arrow.position = Vector2(20.0, 20.0)  # the middle of its box, which holds it at any turn
	var anchor := Control.new()
	anchor.custom_minimum_size = Vector2(40.0, 40.0)
	anchor.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor.add_child(_arrow)
	_pointer_box.add_child(anchor)
	_choices = _label(_survival_hud, 30, Vector2.ZERO)
	_choices.set_anchors_preset(Control.PRESET_CENTER)
	_choices.offset_left = -500
	_choices.offset_right = 500
	_choices.offset_top = -40
	_choices.grow_horizontal = Control.GROW_DIRECTION_BOTH  # a choice wider than 1000 px stays centred


## The survival's parts of the HUD, shown or hidden together: its own layer, and its bar and pointer in the stacks.
func _show_survival_hud(on: bool) -> void:
	if _survival_hud:
		_survival_hud.visible = on
		_health_bar.visible = on
		_pointer_box.visible = on


func _update_survival_hud() -> void:
	if _survival_hud == null:
		_build_survival_hud()
	_show_survival_hud(true)
	var r = survival
	var when: String = "SWARM +%s" % _clock_text(r.swarm_s()) if r.in_swarm() else _clock_text(Survival.TIMER_S - r.t)
	_top.text = "%s   %s" % [active_event.name, when]
	_speed.text = "%d km/h" % roundi(rider.velocity.length() * 3.6)
	_progress.value = 100.0 * r.xp / r.xp_needed()
	_distance.text = "Level %d   %d kills%s" % [r.level, r.kills, "   autopilot" if _autopilot else ""]
	_health_bar.max_value = r.max_health
	_health_bar.value = r.health
	var held := []
	for id in r.weapons:
		held.append("%s %d" % [Survival.WEAPONS[id].name, r.weapons[id]])
	_positions.text = "%d / %d health\n%d bpm\n%s" % [ceili(r.health), roundi(r.max_health), roundi(r.heart.bpm), "\n".join(PackedStringArray(held))]
	_pointer_frame += 1
	if _pointer_frame % 15 == 1:
		_point_at_start()
	var lines := []
	for i in r.offer.size():
		var c: Dictionary = r.offer[i]
		lines.append("%d  %s %s: %s" % [i + 1, c.name, "new" if c.level == 1 else "level %d" % c.level, c.text])
	_choices.text = "" if lines.is_empty() else "Level up (%.0f s)\n%s" % [ceilf(r.offer_left), "\n".join(PackedStringArray(lines))]


## The HUD's pointer: the nearest start not under way, its name, how far and which way. R2's overlay
## comes later.
func _point_at_start() -> void:
	var near: Dictionary = survival.nearest_start(rider.global_position)
	_pointer.visible = not near.is_empty()
	_arrow.visible = not near.is_empty()
	if near.is_empty():
		return
	var turn: float = rider.heading.signed_angle_to(near.dir, Vector3.UP)  # + to the left
	_arrow.rotation = -turn
	_pointer.text = "%s, %.0f m %s" % [near.name, near.m, _way_to(turn)]


static func _way_to(turn: float) -> String:
	var a := absf(turn)
	if a < PI / 8.0:
		return "ahead"
	if a > 7.0 * PI / 8.0:
		return "behind"
	var hand := "left" if turn > 0.0 else "right"
	if a < 3.0 * PI / 8.0:
		return "ahead on the %s" % hand
	if a > 5.0 * PI / 8.0:
		return "behind on the %s" % hand
	return "to the %s" % hand


## 7:32, for the run's clock.
static func _clock_text(t: float) -> String:
	var whole := maxi(ceili(t), 0)
	return "%d:%02d" % [whole / 60, whole % 60]


## A level-up may be slowing time when the map is left, by the bus or at the end, and a save may still be due. A quit from
## any state comes through here: it frees the tree, paused or not.
func _exit_tree() -> void:
	lapse = 1
	_apply_time_scale(true)
	if career:
		career.flush()
