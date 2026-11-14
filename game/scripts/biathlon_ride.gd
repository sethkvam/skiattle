extends "res://scripts/ride_mode.gd"
## The biathlon's ride side (task P3, out of scripts/ride.gd): its race (scripts/biathlon.gd's Race) made from the event,
## the loops and the penalty laps skied, the stop on the mat, the bout shot down the scope, its HUD lines, its markers and
## its result. The race owns its order (task I7): this file calls its steps and writes none of its fields.

const Course = preload("res://scripts/course.gd")
const Hud = preload("res://scripts/hud.gd")

const MAT_M := 4.0          # m from the mat's middle that counts as on it (a game value: the mat is 2 by 1.5 m)
const MAT_STOP_MS := 1.0    # m/s, slow enough to take the rifle off
const MAT_HINT_M := 40.0    # m out the HUD says to stop
const LAP_WINDOW_M := 12.0  # m along a penalty lap it can be followed by, so no lap can be cut across
const LAP_OFF_M := 8.0      # m off a penalty lap that stops it counting ...
const LAP_OFF_S := 5.0      # ... and s off it before the rider is put back where it left
const AIM_MS := 0.25        # m/s the sight moves across the targets on the keys
const SCOPE_FOV := 1.0      # degrees, the least Godot takes: 0.87 m of the bank top to bottom

var race                       # Biathlon.Race of the biathlon being ridden; ride.gd's `biathlon` reads it
var scope: Camera3D            # the view down the sights, made the first time on the mat
var aim := Vector2.ZERO
var shooter                    # Biathlon.AutoShooter, or null on the keys
var range_node: Node3D
var lap_off_s := 0.0           # s off the penalty lap


func start(e: Dictionary, _c):
	race = Biathlon.Race.new(e, ride.terrain, hash(e.id) ^ ride.biathlon_seed)
	carry_rifle()
	return race.loop


## Off a penalty lap s stays put: the window alone would creep along the line after the rider.
func holds_s(at: Dictionary) -> bool:
	return race.phase == Biathlon.Race.Phase.PENALTY and at.dist > LAP_OFF_M


## A frame of skiing a biathlon's line. Returns whether _follow() is done with this frame; on the last
## loop it isn't, and finishes the run at the end of the line as on any other course.
func follow(delta: float, at: Dictionary) -> bool:
	var rider: CharacterBody3D = ride.rider
	race.heart.update(delta, Biathlon.effort(rider))
	if race.last_loop() and race.phase == Biathlon.Race.Phase.LOOP:
		return false
	ride.pass_checkpoints()
	if ride.off_course(at):
		ride.stop_stopping()
		ride.respawn(ride.checkpoint)
		return true
	if race.phase == Biathlon.Race.Phase.PENALTY:
		if at.dist > LAP_OFF_M:  # off the oval nothing counts, and its window holds s where it was
			lap_off_s += delta
			ride.hud.middle.text = "Back on the penalty loop"
			if lap_off_s > LAP_OFF_S:
				lap_off_s = 0.0
				ride.respawn(ride.s)
			return true
		lap_off_s = 0.0
		ride.hud.middle.text = ""
		race.lap_at(ride.s)
		if ride.course.finished(ride.s):
			_next_loop()
		return true
	if ride.stopping:
		rider.steer = 0.0
		rider.tuck = false
		rider.brake = true
	var to_mat := Vector2(rider.global_position.x - race.mat.x, rider.global_position.z - race.mat.z).length()
	var near: bool = ride.s > ride.course.length / 2.0 and to_mat <= MAT_HINT_M
	ride.hud.middle.text = "Stop on the mat" if near else ""
	var slow: bool = rider.velocity.length() <= MAT_STOP_MS
	if near and to_mat <= MAT_M:
		if ride.autopilot and not ride.stopping:
			ride.set_driver(ride.Driver.STOP)
		if slow:
			start_bout()
	elif ride.stopping and slow:  # stopped short of the mat, or sent back by R: on to it again
		ride.stop_stopping()
	return true


## On the mat: the rider still, the rifle off its back, the view down the sights. SHOOT follows the race: only a bout
## the race has begun puts the ride on the mat, and only its end (_end_bout()) takes it off. P's choice gets the
## autopilot's shooter, its shots scripted by the ride's shot_script.
func start_bout() -> void:
	var rider: CharacterBody3D = ride.rider
	if not race.start_bout(Vector2(rider.global_position.x - race.mat.x, rider.global_position.z - race.mat.z).length()):
		return
	Biathlon.show_targets(range_node, race.bank)
	ride.enter(ride.State.SHOOT)
	ride.set_driver(ride.Driver.MAT)
	shooter = null
	if ride.autopilot_on:
		var plan: Array = ride.shot_script[race.bout] if race.bout < ride.shot_script.size() else []
		shooter = Biathlon.AutoShooter.new(plan)
	rider.place(race.mat + Vector3.UP * Course.START_OVER_M, race.lane)
	if race.stance() == "prone":
		_lie_down(true)
	Biathlon.shoulder(rifle, race)
	aim = race.bank.target_center(0)
	ride.hud.middle.text = ""
	if scope == null:
		scope = Camera3D.new()
		scope.name = "Scope"
		scope.fov = SCOPE_FOV
		scope.near = 1.0
		scope.far = 2000.0
		ride.get_parent().add_child(scope)
		ride.hud.build_reticle()
	scope.global_position = race.muzzle()
	ride.use_camera(scope)


## A frame on the mat: the heart settles, the sight sways, the shooter aims and fires.
func shoot(delta: float) -> void:
	race.heart.update(delta, 0.0)
	var hold := false
	var fire := false
	if shooter:
		var d: Dictionary = shooter.drive(race, delta)
		aim = d.aim
		hold = d.hold
		fire = d.fire
	else:
		aim += AIM_MS * delta * Vector2(Input.get_axis("ride_left", "ride_right"),
				Input.get_axis("ride_brake", "ride_tuck"))
		hold = Input.is_action_pressed("ride_grab")
		fire = Input.is_action_just_pressed("ride_jump")
	race.sway.advance(delta, race.heart.bpm, race.stance(), hold)
	scope.look_at(race.bank.world(aim + race.sway.offset), Vector3.UP)
	if fire:
		race.fire(aim)
		Biathlon.show_targets(range_node, race.bank)
		if race.bout_over():
			_end_bout()


## The bout's targets left standing become penalty laps, skied from the mat before the next loop.
func _end_bout() -> void:
	var misses: int = race.end_bout()
	if misses < 0:  # the race's bout isn't over: the ride stays on the mat with it
		return
	ride.enter(ride.State.RIDE)  # the mat let go: set_line() puts the rider on its line before the next physics tick
	carry_rifle()
	_lie_down(false)
	if misses > 0:
		ride.set_line(race.penalty_course(), LAP_WINDOW_M)
		ride.hud.say("%d of %d: %d penalty lap%s" % [Biathlon.SHOTS - misses, Biathlon.SHOTS, misses, "" if misses == 1 else "s"])
	else:
		ride.set_line(race.loop, 60.0)
		ride.hud.say("%d of %d, clean" % [Biathlon.SHOTS, Biathlon.SHOTS])


## Flat on the mat, square to the lane, or back up: the figure's to do. start_bout() holds the rider
## 0.15 m over the mat.
func _lie_down(down: bool) -> void:
	ride.rider.figure.lie_down(down, 0.15)


func _next_loop() -> void:
	race.next_loop()
	ride.set_line(race.loop, 60.0)


## Over the line after the last loop: the time, the falls, and the medal by the event's limits. A biathlon is one stage:
## it is over.
func result() -> bool:
	race.finish()
	var e: Dictionary = ride.active_event
	var t: float = ride.player_finish
	ride.career.keep(e.id, "time_s", t, false, ride.event_used())
	var medal := Events.medal_for_time(t, e.get("medals_s", {}))
	if medal != "":
		ride.career.award(e.id, medal, ride.event_used())
	var bouts := []
	for r in race.results:
		bouts.append("%s %d/%d" % [r.stance, r.hits, Biathlon.SHOTS])
	ride.hud.middle.text = "%s\n%s, %d penalty lap%s, %s%s" % [Hud.time(t), ", ".join(PackedStringArray(bouts)),
			race.penalty_total, "" if race.penalty_total == 1 else "s", race.falls_line(), ": %s medal" % medal if medal != "" else ""]
	return true


## The line's clock and how far round, the shots on the mat, the trick line, and then the heart, the bout and the sight;
## no ghost's gap, as a biathlon goes round its lines and where it is says nothing of when, and no places.
func hud(h) -> void:
	h.run_line("%s: %s" % [ride.active_event.name, _stage()])
	if ride.state == ride.State.SHOOT:
		h.shots(race.shots)
	else:
		h.progress_line()
	h.update_trick()
	h.update_biathlon(race)


func _stage() -> String:
	if race.phase == Biathlon.Race.Phase.SHOOT:
		return "%s, shot %d of %d" % [race.stance(), mini(race.shots + 1, Biathlon.SHOTS), Biathlon.SHOTS]
	if race.phase == Biathlon.Race.Phase.PENALTY:
		return "penalty lap %d of %d" % [mini(race.penalty_done + 1, race.penalty_laps), race.penalty_laps]
	return "loop %d of %d" % [race.loop_i + 1, Biathlon.LOOPS]  # and, finished, the last of them


## The range, and both lines marked.
func markers(m) -> void:
	range_node = Biathlon.build_range(race)
	m.add_child(range_node)
	m.gates(race.loop)
	m.gates(race.lap, 12.5, 3.0)
	m.banner(ride.course, ride.course.length, "FINISH", Color(0.85, 0.1, 0.1))


## The event's own: a biathlon ends somewhere else on its line than the run it is on.
func ghost_key() -> String:
	return "%s [%s]" % [ride.active_event.id, ride.profile.name]


func crashed(_c: Dictionary) -> void:
	race.fell()


func camera() -> Camera3D:
	return scope


func end() -> void:
	race = null
	shooter = null
	lap_off_s = 0.0
	drop_rifle()
	if ride.hud.reticle:
		ride.hud.reticle.visible = false
