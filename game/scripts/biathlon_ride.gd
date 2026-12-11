extends "res://scripts/ride_mode.gd"
## Ride mode for biathlon events combining cross-country loops, shooting bouts,
## and penalty laps.
##
## [code]Biathlon.Race[/code] ([code]biathlon.gd[/code]) owns all race phase
## transitions and bout state. This mode invokes its methods without mutating
## its fields directly, and handles stopping on the mat, aiming down the scope,
## penalty-loop enforcement, markers, HUD lines, and final results.

const Course = preload("res://scripts/course.gd")
const Hud = preload("res://scripts/hud.gd")

## Horizontal radius in meters from the mat center that counts as being on the
## shooting mat (the mat itself is 2 m by 1.5 m).
const MAT_M := 4.0
## Maximum rider speed in m/s considered stopped on the shooting mat.
const MAT_STOP_MS := 1.0
## Distance in meters from the mat at which the HUD prompts the rider to stop.
const MAT_HINT_M := 40.0
## Course-location search window in meters on the penalty oval, preventing
## shortcutting across the loop.
const LAP_WINDOW_M := 12.0
## Lateral distance in meters off the penalty loop that pauses lap progress.
const LAP_OFF_M := 8.0
## Seconds allowed off the penalty loop before respawning the rider back onto it.
const LAP_OFF_S := 5.0
## Sight movement speed in meters per second across the target plane on manual
## input.
const AIM_MS := 0.25
## Scope camera field of view in degrees (minimum Godot value, framing 0.87 m
## of the target bank vertically).
const SCOPE_FOV := 1.0

## Active [code]Biathlon.Race[/code] instance (exposed as [code]ride.biathlon[/code]).
var race
## First-person scope camera created lazily on the first shooting bout.
var scope: Camera3D
## Current sight aim position on the target bank's local plane.
var aim := Vector2.ZERO
## Automated shooter ([code]Biathlon.AutoShooter[/code]) when autopilot is
## enabled, or null for manual aiming.
var shooter
## Visual shooting range node holding targets and mat markers.
var range_node: Node3D
## Seconds continuously spent outside [constant LAP_OFF_M] on a penalty lap.
var lap_off_s := 0.0


## Creates the [code]Biathlon.Race[/code] for event [param e], slings the
## rifle, and returns the ski loop course.
func start(e: Dictionary, _c):
	race = Biathlon.Race.new(e, ride.terrain, hash(e.id) ^ ride.biathlon_seed)
	carry_rifle()
	return race.loop


## Freezes arc-length progress [code]ride.s[/code] while the rider is off the
## penalty oval so the search window cannot creep forward along the loop.
func holds_s(at: Dictionary) -> bool:
	return race.phase == Biathlon.Race.Phase.PENALTY and at.dist > LAP_OFF_M


## Updates heart rate, penalty-lap progress, and mat approach each physics
## frame. Returns false on the final loop so [code]ride.gd[/code] handles the
## standard finish line crossing.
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
		if at.dist > LAP_OFF_M:  # off the oval nothing counts, and holds_s() keeps s frozen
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
			race.next_loop()
			ride.set_line(race.loop, 60.0)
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
	elif ride.stopping and slow:  # stopped short of the mat or reset by R, so resume skiing
		ride.stop_stopping()
	return true


## Transitions the ride onto the shooting mat if the race accepts a new bout,
## shoulders the rifle, creates the scope camera on first use, and switches to
## [code]State.SHOOT[/code].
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
		ride.rider.figure.lie_down(true, 0.15)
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


## Advances one shooting frame on the mat: updates heart recovery and sight
## sway, applies manual or automated aim input, and fires shots.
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


# Exits the mat once a bout completes, slinging the rifle and sending the rider
# onto penalty laps for any misses or directly onto the next ski loop.
func _end_bout() -> void:
	var misses: int = race.end_bout()
	if misses < 0:  # bout is still active, stay on the mat
		return
	ride.enter(ride.State.RIDE)  # release mat hold before set_line() repositions the rider
	carry_rifle()
	ride.rider.figure.lie_down(false, 0.15)
	if misses > 0:
		ride.set_line(race.penalty_course(), LAP_WINDOW_M)
		ride.hud.say("%d of %d: %d penalty lap%s" % [Biathlon.SHOTS - misses, Biathlon.SHOTS, misses, "" if misses == 1 else "s"])
	else:
		ride.set_line(race.loop, 60.0)
		ride.hud.say("%d of %d, clean" % [Biathlon.SHOTS, Biathlon.SHOTS])


## Finalizes the completed biathlon, saves the time and any medal to the career
## file, and formats bout scores, penalty laps, and falls for the HUD.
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


## Updates the riding HUD [param h] with the biathlon stage label, shot counter
## or loop progress, trick line, heart rate, target bank status, and reticle.
func hud(h) -> void:
	h.run_line("%s: %s" % [ride.active_event.name, stage_name()])
	if ride.state == ride.State.SHOOT:
		h.shots(race.shots)
	else:
		h.progress_line()
	h.update_trick()
	h.update_biathlon(race)


## Returns the current phase label (shooting stance and shot number, penalty
## lap number, or ski loop number).
func stage_name() -> String:
	if race.phase == Biathlon.Race.Phase.SHOOT:
		return "%s, shot %d of %d" % [race.stance(), mini(race.shots + 1, Biathlon.SHOTS), Biathlon.SHOTS]
	if race.phase == Biathlon.Race.Phase.PENALTY:
		return "penalty lap %d of %d" % [mini(race.penalty_done + 1, race.penalty_laps), race.penalty_laps]
	return "loop %d of %d" % [race.loop_i + 1, Biathlon.LOOPS]


## Builds the 3D shooting range, loop gates, penalty-lap gates, and finish
## banner inside marker container [param m].
func markers(m) -> void:
	range_node = Biathlon.build_range(race)
	m.add_child(range_node)
	m.gates(race.loop)
	m.gates(race.lap, 12.5, 3.0)
	m.banner(ride.course, ride.course.length, "FINISH", Color(0.85, 0.1, 0.1))


## Returns an event-specific ghost key for the biathlon course and rider.
func ghost_key() -> String:
	return "%s [%s]" % [ride.active_event.id, ride.profile.name]


## Forwards rider crashes to the biathlon race fall counter.
func crashed(_c: Dictionary) -> void:
	race.fell()


## Returns the scope camera so returning from the free camera restores the sight
## view while on the mat.
func camera() -> Camera3D:
	return scope


## Clears active race state, frees the slung rifle, and hides the scope reticle.
func end() -> void:
	race = null
	shooter = null
	lap_off_s = 0.0
	drop_rifle()
	if ride.hud.reticle:
		ride.hud.reticle.visible = false
