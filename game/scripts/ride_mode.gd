extends RefCounted
## Base interface for ride formats orchestrated by [code]ride.gd[/code].
##
## Each playable format subclasses this script and overrides only the hooks it
## needs: biathlon ([code]biathlon_ride.gd[/code]), survival
## ([code]survival_ride.gd[/code]), cross and race ([code]race_ride.gd[/code]),
## judged and timed events ([code]judged_ride.gd[/code]), freeride faces
## ([code]freeride_ride.gd[/code]), free-ride ([code]free_ride_mode.gd[/code]),
## multiplayer heats ([code]net_ride.gd[/code]), and plain timed or Trick runs
## ([code]timed_ride.gd[/code]).
##
## [code]ride.gd[/code] instantiates one handler per format for the session and
## assigns the active one to [code]ride.mode[/code] from run or event start
## until cleanup. When the menu is open, [code]ride.mode[/code] is null.
## Default implementations match a standard line-based event stage. Formats only
## read and invoke the ride controller's public state and methods.

const Biathlon = preload("res://scripts/biathlon.gd")
const _Course = preload("res://scripts/course.gd")  # prefixed to avoid shadowing subclasses' Course constant
const Events = preload("res://scripts/events.gd")

## Owning ride controller node ([code]ride.gd[/code]).
var ride
## Visual rifle node attached to the rider's spine for formats that carry one.
var rifle: Node3D


## Creates a mode handler bound to [param the_ride].
func _init(the_ride) -> void:
	ride = the_ride


## Initializes format state for event [param _e] on course [param c].
## Implementations may set [code]ride.stage[/code] to a format-specific stage
## name. Returns the course line to ride for the first stage.
func start(_e: Dictionary, c):
	return c


## Runs format-specific setup after [code]ride.start_stage()[/code] places the
## rider and before the start countdown begins.
func start_stage() -> void:
	pass


## Runs an entire physics frame for formats without a course line, such as
## free-ride. Returns true if the format handled the full frame and course
## tracking should be skipped.
func frame(_delta: float) -> bool:
	return false


## Returns true to freeze arc-length progress [code]ride.s[/code] on this frame
## instead of updating it from [param _at] (from [code]Course.locate()[/code]).
func holds_s(_at: Dictionary) -> bool:
	return false


## Updates non-player riders on the course during riding and finish states,
## before any waiting stage evaluates its result.
func follow_others(_delta: float) -> void:
	pass


## Runs per-frame format logic after the clock and ghost update, given the
## rider's position info [param _at] along the course. Returns true if the frame
## is fully handled, or false to continue with standard checkpoints, gates, and
## finish checks.
func follow(_delta: float, _at: Dictionary) -> bool:
	return false


## Returns true if the rider is eliminated before reaching the finish line.
func out() -> bool:
	return false


## Advances one physics frame while the ride is in [code]State.SHOOT[/code].
func shoot(_delta: float) -> void:
	pass


## Returns true while the stage result is still waiting on other riders.
## Implementations should update the HUD middle label to explain the wait.
func waits() -> bool:
	return false


## Records and displays the result once the rider and any opponents have
## finished. Returns true if the event is over, or false if another stage
## follows.
func result() -> bool:
	return true


## Handles the pause menu's Restart action. Defaults to restarting the active
## event from its first stage.
func restart() -> void:
	ride.restart_event()


## Handles the reset input (R). Defaults to respawning at the last checkpoint.
func reset() -> void:
	ride.respawn(ride.checkpoint)


## Handles format-specific input actions before standard ride keys run.
## Returns true if the event was consumed.
func input(_event: InputEvent) -> bool:
	return false


## Updates the riding HUD [param h] for this format. Defaults to the event and
## stage title, course progress, ghost split, empty standings, and trick line.
func hud(h) -> void:
	h.run_line("%s: %s" % [ride.active_event.name, stage_name()])
	h.progress_line()
	h.ghost_gap()
	h.positions.text = ""
	h.update_trick()


## Returns the human-readable name of the current stage for HUD titles and
## result headers.
func stage_name() -> String:
	return ""


## Populates course markers into [param m] after [code]ride.gd[/code] clears it.
## Defaults to standard course gates and start/finish banners.
func markers(m) -> void:
	m.course(ride.course, ride.terrain)


## Returns the ghost storage key for the current run, or an empty string to
## disable ghosts. Sliced event courses use an event-specific key because their
## finish differs from the full run.
func ghost_key() -> String:
	if ride.active_event.has("s1_m"):
		return "%s [%s]" % [ride.active_event.id, ride.profile.name]
	return ride.timed_ride.best_key(ride.course)


## Returns the scoring mode string ([code]"race"[/code], [code]"trick"[/code],
## or [code]""[/code] for no scoring or boost meter).
func score_mode() -> String:
	return ""


## Returns a [code]Judging.Watch[/code] instance for judged events, or null when
## no judging watch is active.
func watch():
	return null


## Returns true if the judging watch should track arc-length [code]ride.s[/code]
## so previously ridden ground cannot be scored twice.
func watches_s() -> bool:
	return true


## Creates and returns the autopilot driver used when autopilot is toggled on.
func pilot():
	return ride.new_autopilot()


## Called when the player turns off autopilot mid-ride and regains manual
## control.
func keys_back() -> void:
	pass


## Called when the rider lands a jump, after scoring processes landing data
## [param _l].
func landed(_l: Dictionary) -> void:
	pass


## Called when the rider crashes, after scoring processes crash data [param _c].
func crashed(_c: Dictionary) -> void:
	pass


## Returns a custom [code]Engine.time_scale[/code] while riding, or 0.0 to use
## normal time or the free-ride time lapse.
func time_scale() -> float:
	return 0.0


## Returns the format's custom camera (such as the biathlon scope) when
## returning from the free camera, or null if none exists.
func camera() -> Camera3D:
	return null


## Cleans up all format-specific state, holds, and visuals when leaving the run
## or event.
func end() -> void:
	drop_rifle()


## Returns the course segment for event [param e]: a slice from [code]s0_m[/code]
## to [code]s1_m[/code] if specified, otherwise the full course [param c].
func ridden_line(e: Dictionary, c):
	return Events.slice(c, e.get("s0_m", 0.0), e.s1_m) if e.has("s1_m") else c


## Places rider [param r] at arc length [param at] along the active course,
## offset [param off] meters to the right of the centerline, snapped onto the
## snow surface beneath and facing down the line.
func place_on_line(r: CharacterBody3D, at: float, off: float) -> void:
	var course = ride.course
	var d: Vector3 = course.direction_at(at + 3.0)
	var q: Vector3 = course.point_at(at) + d.cross(Vector3.UP) * off
	var y: float = q.y - (_Course.LINE_OVER_M - _Course.START_OVER_M)  # fallback height above snow matching Course.start_at()
	var ray := PhysicsRayQueryParameters3D.create(q + Vector3.UP * 3.0, q + Vector3.DOWN * 10.0, 1)
	var hit: Dictionary = ride.rider.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		y = hit.position.y + _Course.START_OVER_M
	r.place(Vector3(q.x, y, q.z), d)


## Returns true if this format allows pausing time and entering the free camera.
## Live multiplayer heats return false so local pauses cannot desynchronize
## clocks.
func holds_time() -> bool:
	return true


## Handles pressing Enter on the final results screen. Defaults to restarting
## the active event from its first stage.
func again() -> void:
	ride.restart_event()


## Returns an array of [code]{rider, name}[/code] dictionaries for remote or
## externally drawn riders that should receive HUD name tags.
func drawn() -> Array:
	return []


## Attaches and slings the biathlon rifle onto the rider's spine joint.
func carry_rifle() -> void:
	if rifle == null:
		rifle = Biathlon.make_rifle()
		ride.rider.figure.joint("Spine").add_child(rifle)
	Biathlon.sling(rifle)


## Frees the slung rifle if present and returns the rider's figure upright.
func drop_rifle() -> void:
	if rifle:
		rifle.queue_free()
		rifle = null
		ride.rider.figure.lie_down(false, 0.15)
