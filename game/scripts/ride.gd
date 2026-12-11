extends Node
## Top-level game mode controller for Skiattle.
##
## Manages the ride state machine, course selection, rider physics holds,
## simulation time scaling, checkpoints, driver switching, and event stages
## across Seattle and every ski area map.
##
## Runs are [code]Path3D[/code] courses built from the map manifest, starting
## with hand-picked lines. Standard runs begin with a countdown at the start
## banner, place checkpoints every [constant CHECKPOINT_M] meters, record
## personal bests and ghosts per course and rider profile, and offer a scored
## Trick variant alongside timed mode. Format-specific behavior lives in
## [code]ride_mode.gd[/code] subclasses assigned to [member mode] while active.
##
## Supporting subsystems live in [code]hud.gd[/code] (HUD),
## [code]run_picker.gd[/code] (menu), [code]markers.gd[/code] (course gates and
## banners), [code]ride_keys.gd[/code] (input), [code]ride_pause.gd[/code]
## (pause menu), and [code]ride_setup.gd[/code] (deferred scene wiring).

const Autopilot = preload("res://scripts/autopilot.gd")
const Course = preload("res://scripts/course.gd")
const Events = preload("res://scripts/events.gd")
const Features = preload("res://scripts/features.gd")
const Scoring = preload("res://scripts/scoring.gd")
const Secrets = preload("res://scripts/secrets.gd")
const Rivals = preload("res://scripts/rivals.gd")
const RideKeys = preload("res://scripts/ride_keys.gd")
const BiathlonRide = preload("res://scripts/biathlon_ride.gd")
const SurvivalRide = preload("res://scripts/survival_ride.gd")
const RaceRide = preload("res://scripts/race_ride.gd")
const JudgedRide = preload("res://scripts/judged_ride.gd")
const FreerideRide = preload("res://scripts/freeride_ride.gd")
const RideSetup = preload("res://scripts/ride_setup.gd")
const RidePause = preload("res://scripts/ride_pause.gd")
const TimedRide = preload("res://scripts/timed_ride.gd")
const FreeRideMode = preload("res://scripts/free_ride_mode.gd")
const NetRide = preload("res://scripts/net_ride.gd")

## Duration in seconds of the start countdown before a timed run or event stage.
const COUNT_S := 3.0
## Arc-length interval in meters between automatic course checkpoints.
const CHECKPOINT_M := 100.0
## Lateral distance in meters off the course that displays an off-course warning.
const OFF_WARN_M := 30.0
## Lateral distance in meters off the course that triggers a checkpoint respawn.
const OFF_RESET_M := 60.0
## Seconds spent sunk in water before respawning at the last checkpoint.
const SUNK_S := 2.0
## Filename for saved personal best times and Trick scores inside [member save_dir].
const BEST_FILE := "best_times.json"
## Filename for the saved rider profile pick and Career/Free mode flag.
const RIDER_FILE := "rider.json"
## Filename for the career save data (medals, event bests, grudges, unlocked goals).
const CAREER_FILE := "career.json"
## Ordered list of selectable rider profile resources. The first entry is the default.
const PROFILE_PATHS := ["res://riders/ski.tres", "res://riders/snowboard.tres", "res://riders/splitboard.tres", "res://riders/snowskate.tres"]
## Seconds the rider waits after a shuttle drop or put-back while Terrain3D builds
## collision at the destination.
const SHUTTLE_PAUSE_S := 0.5
## Maximum vertical meters a rider may step uphill without skins in free-ride
## before switching to skins or walking on foot is required.
const STEP_UP_M := 10.0

## High-level lifecycle states of the ride controller.
enum State {
	## Run and event picker open, no active run.
	MENU,
	## Pre-start countdown holding the rider at the start banner.
	COUNT,
	## Active run or free-ride in progress.
	RIDE,
	## Rider crossed the finish or exited a heat, braking to a stop.
	DONE,
	## Detached free-fly camera inspecting the world.
	FREE,
	## Stopped on a biathlon shooting mat aiming down the scope.
	SHOOT,
	## Helicopter map pick or active helicopter flight.
	HELI,
}

## Named physics holds preventing the rider (and optionally the whole ride) from
## advancing.
##
## Each subsystem claims and releases only its own hold via [method hold_rider].
## [code]rider[/code] physics runs exclusively when no hold is active, enforced
## centrally in [code]_apply_holds()[/code]. The first five values belong to
## [enum State] transitions via [constant ENTER]. [constant RIDER_ONLY] holds
## pause only the rider while letting the walker or rivals continue.
enum Hold {
	## Active while in [constant State.MENU].
	MENU,
	## Active during [constant State.COUNT].
	COUNT,
	## Active while flying [member free_cam] in [constant State.FREE].
	FREE_CAM,
	## Active while shooting on a biathlon mat in [constant State.SHOOT].
	MAT,
	## Active during helicopter selection and flight in [constant State.HELI].
	HELI,
	## Active while the pause menu or controls screen is open.
	PAUSE,
	## Active while waiting for terrain collision after a free-ride put-back.
	PUT_BACK,
	## Active while waiting for terrain collision after a survival shuttle drop.
	SHUTTLE,
	## Active while a bus is loading another map.
	BUS,
	## Active while a secret-building elevator carries the rider.
	LIFT,
	## Active while the player has stepped out of bindings into [member walker].
	FOOT,
}

## Holds managed automatically by [method enter] on every [enum State] transition.
const STATE_HOLDS: Array[Hold] = [Hold.MENU, Hold.COUNT, Hold.FREE_CAM, Hold.MAT, Hold.HELI]
## Holds that freeze only [member rider] without stopping [member walker] or
## [member others].
const RIDER_ONLY: Array[Hold] = [Hold.LIFT, Hold.FOOT]

## Per-state transition table applied by [method enter].
##
## Keys: [code]hold[/code] replaces any prior state hold (null leaves none),
## [code]free_cam[/code] toggles free-camera processing, [code]camera[/code]
## selects [code]"free"[/code], [code]"chase"[/code], or [code]"scope"[/code]
## via [method use_camera], and [code]riding[/code] toggles the riding HUD.
## A null value leaves that property unchanged unless overridden via [param how].
const ENTER := {
	State.MENU: {"hold": Hold.MENU, "free_cam": true, "camera": "free", "riding": false},
	State.COUNT: {"hold": Hold.COUNT, "free_cam": false, "camera": null, "riding": true},
	State.RIDE: {"hold": null, "free_cam": null, "camera": null, "riding": null},
	State.DONE: {"hold": null, "free_cam": null, "camera": null, "riding": null},  # rider brakes while rivals keep riding
	State.FREE: {"hold": Hold.FREE_CAM, "free_cam": true, "camera": "free", "riding": false},
	State.SHOOT: {"hold": Hold.MAT, "free_cam": null, "camera": null, "riding": null},
	State.HELI: {"hold": Hold.HELI, "free_cam": null, "camera": null, "riding": false},
}

## Stage completion status for multi-stage events.
enum Result {
	## Stage is currently in progress.
	RIDING,
	## Player finished, waiting for remaining rivals or network results.
	WAITING,
	## Stage result recorded, Enter advances to the next stage.
	READY_NEXT,
	## Event complete, Enter restarts the event.
	OVER,
}

## Control source presets applied atomically to [code]rider.driver[/code] and
## its companion flags by [method set_driver].
enum Driver {
	## No driver and no autopilot instance (before run start).
	NONE,
	## Manual keyboard/gamepad driver with autopilot disabled.
	KEYS,
	## Mode-provided autopilot driver with autopilot enabled.
	AUTO,
	## Finished crossing the line, preserving autopilot state for the next stage.
	IN,
	## Braking automatically for a biathlon mat or survival shuttle.
	STOP,
	## Resuming from [constant Driver.STOP] with autopilot if active, else manual keys.
	GO,
	## Stopped on a biathlon shooting mat before handing off to manual aim or AutoShooter.
	MAT,
}

## Directory storing player saves (best times, rider selection, career, and
## secret finds). Updating this property redirects [code]Events.career_path[/code]
## and [code]Secrets.save_path[/code] together so tests can isolate writes.
static var save_dir := "user://":
	set(dir):
		save_dir = dir
		Events.career_path = dir.path_join(CAREER_FILE)
		Secrets.save_path = dir.path_join(Secrets.SAVE_FILE)

## Current lifecycle state of the ride state machine.
var state := State.MENU
var _held := {}            # Hold -> true for each active physics hold
var _before_free := State.RIDE
## Loaded [code]Course[/code] instances available on the current map.
var courses: Array = []
## Map's secret buildings controller node, or null if the map has none.
var secrets: Node3D
## Active [code]Course[/code] being ridden, or null during free-ride or menu.
var course = null
## Player character body node ([code]rider.gd[/code]).
var rider: CharacterBody3D
## Third-person chase camera following the active character body.
var chase: Camera3D
## Detached free-fly camera used in the menu and [constant State.FREE].
var free_cam: Camera3D
## Elapsed run time in seconds since GO.
var clock := 0.0
## Remaining start countdown time in seconds while in [constant State.COUNT].
var count := 0.0
## Current arc-length progress in meters along [member course].
var s := 0.0
## Arc length in meters of the most recent checkpoint reached.
var checkpoint := 0.0
## Loaded best times and Trick scores dictionary persisted to [constant BEST_FILE].
var best := {}
## Manual keyboard/gamepad driver instance ([code]RideKeys.Keys[/code]).
var keys: Object = RideKeys.Keys.new()
## Active autopilot driver instance, or null when under manual control.
var autopilot = null
## Map's Terrain3D node, or null if absent.
var terrain: Node
## Dynamic tree collider manager around the rider, or null if absent.
var trees: Node
## 3D course gate and banner container ([code]markers.gd[/code]).
var markers: Node3D
## HUD canvas layer ([code]hud.gd[/code]).
var hud: CanvasLayer
## Run and event picker menu control ([code]run_picker.gd[/code]).
var picker: Control
## Lowest point elevation in meters of [member course] for off-map detection.
var low_y := 0.0
## Seconds the rider has continuously been sunk in water.
var sunk_s := 0.0
## Global Maps autoload for inter-map bus travel, or null if not present.
var maps: Node
## Pause menu and controls page controller ([code]ride_pause.gd[/code]).
var pause = RidePause.new(self)
## Ride mode handler for plain timed and Trick runs.
var timed_ride = TimedRide.new(self)
## Active [code]ride_mode.gd[/code] handler for the current run or event, or null at the menu.
var mode = null
## Ride mode handler for biathlon events.
var biathlon_ride = BiathlonRide.new(self)
## Ride mode handler for zombie survival events.
var survival_ride = SurvivalRide.new(self)
## Ride mode handler for cross brackets and rival races.
var race_ride = RaceRide.new(self)
## Ride mode handler for judged and multi-run timed events.
var judged_ride = JudgedRide.new(self)
## Ride mode handler for open-face freeride events.
var freeride_ride = FreerideRide.new(self)
## Ride mode handler for open-map free-ride exploration.
var free_ride_mode = FreeRideMode.new(self)
## Ride mode handler for networked multiplayer heats.
var net_ride = NetRide.new(self)
## Active [code]Biathlon.Race[/code] from [member biathlon_ride], or null.
var biathlon:
	get:
		return biathlon_ride.race
	set(race):
		biathlon_ride.race = race
## Active [code]Survival.Run[/code] from [member survival_ride], or null.
var survival:
	get:
		return survival_ride.run
	set(run):
		survival_ride.run = run
## Loaded [code]RiderProfile[/code] resources matching [constant PROFILE_PATHS].
var profiles: Array = []
## Currently equipped [code]RiderProfile[/code] resource.
var profile: Resource
var _picked_kind := ""     # profile kind chosen in the menu, restored after event-locked riders
## Desired rider profile kind persisted in [constant RIDER_FILE], even if locked
## in Career mode.
var wanted_kind := ""
## Active trick scoring, combo chain, boost meter, and judging watch session.
var scoring := Scoring.Session.new()
## True when the current non-event run is its scored Trick variant.
var trick_run := false
## True when the run just completed set a new personal best in its category.
var new_best := false
var _event_assists: Array = []  # assists used across completed stages of the active event
var _bus_hold := false     # true while a bus transition pauses physics and frame ticking
## Optional deterministic RNG seed for judging panels (negative uses a fresh seed).
var judge_seed := -1
## Street spot discovery tracker ([code]spot_book.gd[/code]).
var spot_book
## Multiplayer session node ([code]net.gd[/code]), idle until hosting or joining.
var net: Node
## Multiplayer lobby menu control ([code]lobby.gd[/code]).
var lobby: Control
## Ghost recorder and playback manager ([code]Ghost.Keeper[/code]).
var ghosts
## Optional rival-style autopilot override [code]{a_lat, v_cap, line, side}[/code]
## used by tests to race autopilot on rival lines.
var autopilot_limits := {}
## Optional deterministic RNG seed for cross bracket draws (negative uses current time).
var bracket_seed := -1
## Parsed contents of [code]events.json[/code].
var events_data := {}
## Active event definition dictionary, or empty on plain timed/Trick runs.
var active_event: Dictionary = {}
## Current event stage identifier (such as [code]"qualification"[/code],
## [code]"heat"[/code], [code]"race"[/code], [code]"run"[/code], or format name).
var stage := ""
## Persistent career record manager ([code]Events.Career[/code]).
var career
## Goal progression and Career/Free mode controller ([code]Goals.Progression[/code]).
var progression
## Active AI rivals on the course:
## [code][{id, name, cap, seen, rider, bot, s, t, still, done, finish, touched, grudge}][/code].
var others: Array = []
## Number of respawns taken during the current run or stage.
var respawns := 0
## Callback invoked to score judged event runs. Defaults to
## [code]judged_ride.judge[/code] unless overridden by tests.
var score_hook: Callable
var _event_course = null
## Persistent autopilot toggle carried across stages of an event.
var autopilot_on := false
## True if autopilot drove any portion of the current run, disqualifying it from
## manual career time goals.
var piloted := false
## Player's finish clock time for the current stage, or INF if unfinished or out.
var player_finish := INF
## Current event stage result state ([enum Result]).
var result_state := Result.RIDING
## Index of the next slalom gate along [member course].
var next_gate := 0
## Count of missed slalom gates on the current run.
var missed := 0
## Profile kind forced by the active event, or empty when using the menu pick.
var event_rider := ""
## Optional deterministic RNG seed for free-ride autopilot (negative uses current time).
var free_ride_seed := -1
## True when the active event was entered through a free-ride world gate so
## leaving returns to free-ride instead of the menu.
var hub_return := false
## On-foot character body ([code]walker.gd[/code]), created lazily on first step-out.
var walker
## True while the player is controlling [member walker] on foot.
var on_foot := false
## True when helicopter drops are unlocked in free-ride.
var heli_open := true
## Active helicopter flight controller ([code]Heli.Flight[/code]), or null.
var heli
## Optional scripted biathlon shot outcomes (array of bool arrays per bout) used
## by tests. Empty shoots autonomously.
var shot_script: Array = []
## Deterministic RNG seed for biathlon sight sway.
var biathlon_seed := 1
## Optional deterministic RNG seed for survival runs (negative uses current time).
var survival_seed := -1
## When true, survival level-up upgrades resolve immediately without slow motion.
var survival_instant := false
## True while autopilot is braking onto a biathlon mat or survival shuttle.
var stopping := false
var _locate_m := 60.0          # arc-length search window passed to Course.locate()


func _unhandled_input(event: InputEvent) -> void:
	RideKeys.handle(self, event)


func _ready() -> void:
	RideSetup.setup.call_deferred(self)


## Returns all courses on the map except hidden secret-building runs.
func open_courses() -> Array:
	return courses.filter(func(c) -> bool: return c.kind != "secret")


func _physics_process(delta: float) -> void:
	if _bus_hold:
		return
	free_ride_mode.follow_lapse(delta)
	if rider and rider.driver != keys:  # only manual input may hold a web line
		rider.web = false
	match state:
		State.COUNT:
			count -= delta
			hud.middle.text = str(ceili(count)) if count > 0.0 else "GO"
			if count <= 0.0:
				clock = 0.0
				set_driver(Driver.AUTO if autopilot_on else Driver.KEYS)  # preserve autopilot choice across event stages
				for o in others:
					o.rider.driver = o.bot
				enter(State.RIDE)
		State.RIDE, State.DONE:
			if state == State.RIDE:
				if scoring.watch and (mode == null or mode.watches_s()):
					scoring.watch.at_s = s  # restrict judged scoring to fresh ground along a line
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
		mode.hud(hud)


# Advances one physics frame in RIDE or DONE: delegates line-free modes first,
# otherwise tracks course progress, opponents, checkpoints, gates, and finish.
func _follow(delta: float) -> void:
	if mode and mode.frame(delta):
		return
	var at: Dictionary = course.locate(rider.global_position, s, _locate_m)
	if not (mode and mode.holds_s(at)):
		s = at.s
	if mode:
		mode.follow_others(delta)
	if result_state == Result.WAITING:
		_stage_result()
	if state == State.RIDE:
		clock += delta
		ghosts.tick(rider, clock, delta)
		if mode and mode.follow(delta, at):
			return
		pass_checkpoints()
		_pass_gates(at.offset)
		if course.finished(s) or timed_ride.finish_wait >= 0.0:
			if not timed_ride.waits_for_trick(delta):
				finish()
			return
		if mode and mode.out():  # eliminated before reaching the finish line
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


## Advances [member checkpoint] to the latest [constant CHECKPOINT_M] mark
## passed along [member course].
func pass_checkpoints() -> void:
	checkpoint = maxf(checkpoint, floorf(s / CHECKPOINT_M) * CHECKPOINT_M)


## Returns true if the rider is farther than [constant OFF_RESET_M] from the
## course centerline in [param at] or below the map's off-map elevation floor.
func off_course(at: Dictionary) -> bool:
	return at.dist > OFF_RESET_M or rider.global_position.y < low_y - Course.OFF_MAP_M


## Starts a timed run, Trick run, or event stage on course [param c] and enters
## the pre-start countdown.
func start_run(c) -> void:
	course = c
	Features.set_course(get_parent(), course.name)
	if active_event.is_empty():
		mode = timed_ride
		autopilot_on = false  # plain runs always start under manual control
	picker.visible = false
	low_y = INF
	for p in course.points:
		low_y = minf(low_y, p.y)
	_locate_m = 60.0
	markers.clear()
	mode.markers(markers)
	rider.visible = true
	piloted = false
	set_driver(Driver.NONE)
	checkpoint = 0.0
	clock = 0.0
	missed = 0
	new_best = false
	scoring.begin(mode.score_mode(), mode.watch())
	respawn(0.0)
	respawns = 0
	enter(State.COUNT)  # park free_cam so steering keys cannot move it
	ghosts.begin(mode.ghost_key(), profile.kind, course)
	count = COUNT_S


## Places [member rider] on [member course] at arc length [param at], resets
## active combo and water timers, snaps the chase camera, and refreshes tree
## colliders.
func respawn(at: float) -> void:
	rider.place(course.start_at(at), course.direction_at(at + 3.0))
	scoring.score.lose()  # clear active combo so respawning cannot replay ground for points
	timed_ride.finish_wait = -1.0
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


## Finishes the active run or stage. Pass [param crossed] as false when the
## rider is eliminated without crossing the finish line.
func finish(crossed := true) -> void:
	enter(State.DONE)
	set_driver(Driver.IN)
	rider.steer = 0.0
	rider.tuck = false
	rider.brake = true
	ghosts.finish(clock, crossed and missed == 0)
	if not active_event.is_empty():
		player_finish = clock if crossed else INF
		result_state = Result.WAITING
		_stage_result()
		return
	mode.result()
	_say_goals()


## Returns the union of assists used across completed event stages and the
## stage currently underway.
func event_used() -> Array:
	var used: Array = _event_assists.duplicate()
	for a in scoring.assists():
		if not a in used:
			used.append(a)
	return used


## Toggles the detached free camera (Tab), returning to the previous state and
## camera (scope on a biathlon mat, chase camera elsewhere) when toggled off.
func toggle_free() -> void:
	if state == State.FREE:
		enter(_before_free, {"free_cam": false, "camera": "scope" if _before_free == State.SHOOT else "chase", "riding": true})
		return
	_before_free = state
	free_ride_mode.set_lapse(1)  # restore real time while flying the free camera
	free_cam.global_transform = chase.global_transform
	enter(State.FREE)


## Restarts the currently active event from its first stage on the same rider
## profile.
func restart_event() -> void:
	start_event(active_event, event_rider)


## Tears down any active run, event, or free-ride and opens the run picker menu.
func show_menu() -> void:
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


## Selects rider profile [param kind] (such as [code]"ski"[/code] or
## [code]"snowboard"[/code]), persists the choice, and refreshes menu bests and
## trick hints. If Career goals lock [param kind], the first profile is equipped
## while [member wanted_kind] remembers the requested pick.
func pick_rider(kind: String) -> void:
	_use_profile(kind if progression == null or progression.profile_open(kind) else profiles[0].kind)
	wanted_kind = kind if profiles.any(func(p) -> bool: return p.kind == kind) else profile.kind
	_picked_kind = profile.kind
	RideSetup.save_rider_pick(self)
	if picker:
		picker.shown_rider()
	if state == State.MENU and picker:
		picker.fill_runs()


## Enables touring skins change-overs during events (plain runs always permit
## them) and sets the rider's non-skins step-up elevation budget to
## [constant STEP_UP_M] when true or [constant INF] when false.
var tour_allowed := false:
	set(on):
		tour_allowed = on
		if rider:
			rider.climb_budget = STEP_UP_M if on else INF
			rider.climb_left = rider.climb_budget


## Toggles touring skins (T) when allowed on the current profile and mode.
## Returns true if the change-over started, or displays a HUD notice if refused.
func change_over() -> bool:
	if on_foot or autopilot or not (tour_allowed or active_event.is_empty()):  # cannot toggle skins on foot or under autopilot
		return false
	if rider.change_over():
		return true
	hud.say("Stop to change over" if rider.can_tour() else "%s: no skins" % rider.profile.name, 2.0)
	return false


## Single owner of [code]Engine.time_scale[/code] and physics tick rate.
##
## Forces real time (1.0) during pauses, free camera, or map exits ([param out]).
## Otherwise applies a riding mode's custom [code]time_scale()[/code] (such as
## survival level-up slow motion) or the free-ride skins time lapse, scaling
## [code]Engine.physics_ticks_per_second[/code] alongside power-of-two lapses so
## each physics step remains fixed.
func apply_time_scale(out := false) -> void:
	var k := 1.0
	var ticks := 1
	if not (out or state == State.FREE or is_held(Hold.PAUSE)):
		var asked: float = mode.time_scale() if mode and state == State.RIDE else 0.0
		if asked > 0.0:
			k = asked
		else:
			k = free_ride_mode.lapse
			ticks = free_ride_mode.lapse
	Engine.time_scale = k
	Engine.physics_ticks_per_second = int(ProjectSettings.get_setting("physics/common/physics_ticks_per_second")) * ticks
	Engine.max_physics_steps_per_frame = maxi(int(ProjectSettings.get_setting("physics/common/max_physics_steps_per_frame")), 2 * ticks)


# Equips the profile matching kind (or the first profile if unknown) without
# saving it as the player's menu selection.
func _use_profile(kind: String) -> void:
	profile = profiles[0]
	for p in profiles:
		if p.kind == kind:
			profile = p
	rider.profile = profile
	if hud:
		hud.show_trick_keys()


## Claims ([param on] true) or releases ([param on] false) physics hold
## [param kind] and reapplies processing state to the rider, walker, and rivals.
func hold_rider(kind: Hold, on: bool) -> void:
	if on:
		_held[kind] = true
	else:
		_held.erase(kind)
	_apply_holds()


## Returns true if hold [param kind] is currently active.
func is_held(kind: Hold) -> bool:
	return _held.has(kind)


## Returns true if any hold other than [param kind] is currently active.
func held_besides(kind: Hold) -> bool:
	return _held.size() > int(_held.has(kind))


# Single owner of rider.set_physics_process(): enables rider physics only when
# no holds are active, and enables walker/rivals unless a whole-ride hold exists.
func _apply_holds() -> void:
	var whole := _held.keys().any(func(k): return not k in RIDER_ONLY)
	if rider:
		rider.set_physics_process(_held.is_empty())
	if on_foot:
		walker.set_physics_process(not whole)
	for o in others:
		o.rider.set_physics_process(not whole and not o.done)


## Transitions to [param new_state] and applies its [constant ENTER] table row
## merged with optional overrides [param how]. Replaces prior state-owned holds
## while preserving independent holds (pause, put-back, shuttle, bus, lift, foot).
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


## Activates camera [param cam] and points Terrain3D LOD/collision at it. When
## [param snap] is true, snaps [param cam] immediately behind its target first.
func use_camera(cam: Camera3D, snap := false) -> void:
	cam.make_current()
	if snap:
		cam.snap()
	if terrain:
		terrain.set_camera(cam)


## Atomically assigns [code]rider.driver[/code] and updates companion autopilot
## and stopping flags according to [param kind].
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
			piloted = true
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


# Returns the index of the first slalom gate strictly past arc length t.
func _gate_after(t: float) -> int:
	var i := 0
	while i < course.gates.size() and course.gates[i] <= t:
		i += 1
	return i


# Checks any slalom gates passed up to s and increments missed when lateral
# offset exceeds Events.SLALOM_HALF_W.
func _pass_gates(offset: float) -> void:
	while next_gate < course.gates.size() and s >= course.gates[next_gate]:
		if absf(offset) > Events.SLALOM_HALF_W:
			missed += 1
		next_gate += 1


## Signal handler for [code]rider.landed[/code]: forwards landing data [param l]
## to scoring, the active ride mode, and the HUD.
func on_landed(l: Dictionary) -> void:
	var paid: int = scoring.landed(l)
	if mode:
		mode.landed(l)
	hud.landed(l, paid)


## Signal handler for [code]rider.crashed[/code]: forwards crash data [param c]
## to scoring, the active ride mode, and the HUD.
func on_crashed(c: Dictionary) -> void:
	scoring.crashed(c)
	if mode:
		mode.crashed(c)
	hud.crashed(c)


## Returns the career storage key for event [param e] on rider profile
## [param kind]. Events without custom riders or ridden on their default rider
## use [code]e.id[/code], while alternate riders append [code]_<kind>[/code].
func career_id(e: Dictionary, kind: String) -> String:
	var kinds: Array = e.get("riders", [])
	return e.id if kinds.is_empty() or kind == "" or kind == kinds[0] else "%s_%s" % [e.id, kind]


## Returns the [code]Course[/code] in [member courses] named [param n], or null
## if not found.
func course_named(n: String):
	for c in courses:
		if c.name == n:
			return c
	return null


## Starts event [param e] from its first stage, optionally forcing rider profile
## [param kind]. Selects the matching [code]ride_mode.gd[/code] handler and
## delegates initial setup to [code]mode.start()[/code].
func start_event(e: Dictionary, kind := "") -> void:
	var c = course_named(e.get("course", ""))
	if c == null:
		return
	end_event()
	active_event = e
	if e.has("riders"):
		var open: Array = e.riders.filter(func(k: String) -> bool: return progression == null or progression.profile_open(k))
		event_rider = kind if kind != "" else String(open[0] if not open.is_empty() else e.riders[0])
		_use_profile(event_rider)
	mode = {"biathlon": biathlon_ride, "survival": survival_ride, "cross": race_ride, "race": race_ride,
			"freeride": freeride_ride, "net": net_ride}.get(e.format, judged_ride)
	stage = e.format
	_event_course = mode.start(e, c)
	start_stage()


## Starts the next stage of [member active_event], clearing prior rivals,
## launching the course countdown, running [code]mode.start_stage()[/code], and
## applying holds to newly placed opponents.
func start_stage() -> void:
	result_state = Result.RIDING
	player_finish = INF
	_clear_others()
	start_run(_event_course)
	mode.start_stage()
	_apply_holds()  # hold newly placed rivals alongside the player during COUNT
	chase.snap()


func _clear_others() -> void:
	for o in others:
		o.rider.set_physics_process(false)
		o.rider.driver = null
		o.rider.visible = false
	others.clear()


## Resets all event and free-ride state, restoring the player's menu rider
## profile, clearing holds and ghosts, and calling [code]mode.end()[/code].
func end_event() -> void:
	_event_assists = []
	timed_ride.finish_wait = -1.0
	ghosts.stop()
	_clear_others()
	free_ride_mode.stop()
	if event_rider != "":
		event_rider = ""
		_use_profile(_picked_kind)
	active_event = {}
	stage = ""
	trick_run = false
	if mode:
		mode.end()
		mode = null
	biathlon = null  # also clears any race or survival run injected without an active event
	survival = null
	free_ride_mode.set_lapse(1)
	tour_allowed = false
	stopping = false
	result_state = Result.RIDING
	autopilot_on = false


## Builds the autopilot driver for [member course], using a rival bot configured
## from [member autopilot_limits] when set, or the standard [code]Autopilot[/code]
## otherwise.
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


## Toggles autopilot (P) for the rider or on-foot walker. Ignored while touring
## on skins or mid change-over because autopilot plans for riding physics.
func toggle_autopilot() -> void:
	if on_foot:
		walker.toggle_pilot(free_ride_seed if free_ride_seed >= 0 else Time.get_ticks_usec())
		return
	if rider.on_skins() or rider.changing_over():  # autopilot plans using riding physics only
		return
	set_driver(Driver.KEYS if autopilot else Driver.AUTO)
	if autopilot:
		autopilot.s = s  # pick up from the rider's current arc length
	elif mode:
		mode.keys_back()


## Handles pressing Enter on the results screen: restarts a plain run, advances
## to the next event stage, or invokes [code]mode.again()[/code] once finished.
func next_run() -> void:
	if active_event.is_empty():
		start_run(course)
	elif result_state == Result.OVER:
		mode.again()
	elif result_state == Result.READY_NEXT:
		start_stage()


# Evaluates the stage result once mode.waits() clears, updating result_state,
# career goals, and the HUD Enter/Esc prompt.
func _stage_result() -> void:
	if mode.waits():
		return
	_event_assists = event_used()  # lock in this stage's assists only when its result is accepted
	var over: bool = mode.result()
	result_state = Result.OVER if over else Result.READY_NEXT
	if over:
		_say_goals()
		career.save()
		hud.middle.text += "\nEnter: again   Esc: events"
	else:
		hud.middle.text += "\nEnter: next   Esc: events"


# Checks progression goals after a finished run or event and inserts any newly
# unlocked notices above the Enter/Esc key hint line.
func _say_goals() -> void:
	var said: Array = progression.check()
	if said.is_empty():
		return
	heli_open = progression.heli_open()
	var lines: PackedStringArray = hud.middle.text.split("\n")
	var keys := lines[-1] if lines[-1].begins_with("Enter:") else ""
	if keys != "":
		lines.remove_at(lines.size() - 1)
	lines.append_array(PackedStringArray(said))
	if keys != "":
		lines.append(keys)
	hud.middle.text = "\n".join(lines)


## Re-evaluates progression goals when a street spot or secret building is
## discovered, displaying any unlock notice on the HUD and refreshing the menu
## if open.
func goals_on_find() -> void:
	var said: Array = progression.check()
	if said.is_empty():
		return
	heli_open = progression.heli_open()
	hud.say("\n".join(PackedStringArray(said)), 8.0)
	if state == State.MENU and picker:  # free camera found it over the menu, so refresh unlocks
		picker.fill_runs()


## Switches between Career mode ([param on] true, locking maps, riders, and heli
## behind goals) and Free mode ([param on] false, unlocking everything).
func set_career_mode(on: bool) -> void:
	progression.career_mode = on
	heli_open = progression.heli_open()
	pick_rider(wanted_kind)


## Returns the lock reason string for bus route [param r] in Career mode, or an
## empty string when the route is open.
func route_closed(r: Dictionary) -> String:
	return progression.closed_why(String(r.key)) if progression else ""


## Returns true if bus route [param r] is unlocked and can be boarded.
func route_open(r: Dictionary) -> bool:
	return progression == null or progression.map_open(String(r.key))


## Returns true if pressing B may board a nearby bus: permitted from the visible
## run menu or during a free-ride, never while the map overlay is open or inside
## a timed run or event.
func can_take_bus() -> bool:
	if free_ride_mode.map_shown():
		return false
	if state == State.MENU:
		return picker.visible
	return free_ride_mode.boards_bus()


## Claims or releases the bus loading hold ([param on]), pausing physics and
## frame updates while [code]maps.gd[/code] loads the destination scene.
func hold_for_bus(on: bool) -> void:
	_bus_hold = on
	if on:
		free_ride_mode.board_bus()
	hold_rider(Hold.BUS, on)


## Releases automatic mat or shuttle braking and restores the active driver.
func stop_stopping() -> void:
	if stopping:
		rider.brake = false
		set_driver(Driver.GO)


## Switches [member course] mid-run to [param c] with locate window
## [param window] (used by biathlon loops/penalty laps and survival shuttles),
## placing the rider at the start while keeping [member clock] and
## [member respawns] intact.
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


func _exit_tree() -> void:
	free_ride_mode.lapse = 1
	apply_time_scale(true)
	if career:
		career.flush()
