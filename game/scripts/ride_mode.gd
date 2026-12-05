extends RefCounted
## A format with a file of its own (tasks P3 and P4): what the ride (scripts/ride.gd) asks it, in each place where ride.gd
## used to work it out per format. The biathlon (scripts/biathlon_ride.gd), the survival (scripts/survival_ride.gd), a cross
## and a race (scripts/race_ride.gd), a judged or timed event (scripts/judged_ride.gd), a freeride's face
## (scripts/freeride_ride.gd, a judged event of its own), the free-ride (scripts/free_ride_mode.gd), a multiplayer heat
## (scripts/net_ride.gd, task M1) and a plain timed or Trick run (scripts/timed_ride.gd) extend it. ride.gd holds one of each for the session, made its `mode` from the run's or event's
## start to its end; the menu leaves mode null. Each method names the ride.gd code it stands in for. The
## defaults are an event's stage on a line, as a cross, a race and a judged event ride it; a format overrides the rest. A
## format reads and calls only the ride's public state and steps.
##
## A format moves the rider (follow(), shoot(), reset(), frame()), so a change to one needs a ride review, as ride.gd does
## (docs/OVERNIGHT.md, Review).

const Biathlon = preload("res://scripts/biathlon.gd")
const _Course = preload("res://scripts/course.gd")  # as _Course: five formats keep a Course of their own
const Events = preload("res://scripts/events.gd")

var ride                     # scripts/ride.gd
var rifle: Node3D            # the rifle on the rider's back, for a format that carries one (carry_rifle())


func _init(the_ride) -> void:
	ride = the_ride


## start_event()'s part, its match on the format: the format's own state made for event e on course c, and ride.stage
## named, which is the format's name until start() names another. Returns the line its first stage rides, which
## start_event() keeps.
func start(_e: Dictionary, c):
	return c


## start_stage()'s part, once the stage's start has placed the rider: what the format does before the count.
func start_stage() -> void:
	pass


## A frame with no line to follow (_follow()'s first step, before the line is looked for): returns whether the format took
## the whole frame, as a free-ride does.
func frame(_delta: float) -> bool:
	return false


## Whether s stays where it is this frame rather than following the rider along the line (_follow()'s first step).
func holds_s(_at: Dictionary) -> bool:
	return false


## A frame of the others on the course (_follow(), in RIDE and DONE), before a stage that waits on them takes its result.
func follow_others(_delta: float) -> void:
	pass


## A frame of the stage, after the clock and the ghost (_follow()). at: where the rider is on the line (Course.locate()).
## Returns whether _follow() is done with the frame; false goes on to the line's checkpoints, gates and finish.
func follow(_delta: float, _at: Dictionary) -> bool:
	return false


## Whether the rider is out this frame wherever it is, short of the line (_follow(), after the finish's check).
func out() -> bool:
	return false


## A frame on the mat (State.SHOOT), after the clock, for a format that enters it.
func shoot(_delta: float) -> void:
	pass


## Whether the stage's result waits on the others still riding (_stage_result()), with the HUD's middle line saying so.
func waits() -> bool:
	return false


## The stage's result once the rider and the others are in (_stage_result()). Returns whether the event is over, which
## _stage_result() turns into Result.OVER or Result.READY_NEXT.
func result() -> bool:
	return true


## The pause's Restart (_restart()): a format whose state lives in its own file starts again from the top.
func restart() -> void:
	ride.restart_event()


## R, the reset key (_unhandled_input()): back to the last checkpoint.
func reset() -> void:
	ride.respawn(ride.checkpoint)


## A key the format takes for its own (_unhandled_input(), after Esc, Tab and the free camera, before R, T and P): returns
## whether it took it.
func input(_event: InputEvent) -> bool:
	return false


## The HUD's lines for the stage (_update_hud()), the trick line among them, written through h (scripts/hud.gd): the
## event's name and the stage's, how far along the line, the gap to the ghost, no places, and the trick line.
func hud(h) -> void:
	h.run_line("%s: %s" % [ride.active_event.name, stage_name()])
	h.progress_line()
	h.ghost_gap()
	h.positions.text = ""
	h.update_trick()


## The stage's name, for the HUD's title and a judged run's result.
func stage_name() -> String:
	return ""


## The format's markers (_build_markers()), into m (scripts/markers.gd), which ride.gd has just cleared: the course's gates
## and banners.
func markers(m) -> void:
	m.course(ride.course, ride.terrain)


## What a run is kept and raced under (_ghost_key()), "" for no ghost: the line and the rider, as a timed run's, or the
## event's own for a stretch of a course, which ends somewhere else on it.
func ghost_key() -> String:
	if ride.active_event.has("s1_m"):
		return "%s [%s]" % [ride.active_event.id, ride.profile.name]
	return ride.timed_ride.best_key(ride.course)


## What the stage scores and what the meter may do (_score_mode()): "" scores nothing and has no meter.
func score_mode() -> String:
	return ""


## What the judges watch on this run (start_run()'s scoring.begin()): a Judging.Watch, or null for none.
func watch():
	return null


## Whether the judges' watch follows s along the line (_physics_process(), riding), so ground scores once along it.
func watches_s() -> bool:
	return true


## The pilot P puts on the rider (set_driver()'s AUTO): the line's autopilot.
func pilot():
	return ride.new_autopilot()


## P let go mid-ride, the keys driving again (_toggle_autopilot()).
func keys_back() -> void:
	pass


## The rider landed (rider.gd's landed), after the judges' scoring took it.
func landed(_l: Dictionary) -> void:
	pass


## The rider fell (rider.gd's crashed), after the scoring took it.
func crashed(_c: Dictionary) -> void:
	pass


## The time scale the format asks for while riding (ride.gd's apply_time_scale()), or 0 for none, which leaves it to the
## skins' lapse.
func time_scale() -> float:
	return 0.0


## The camera the format looks through in its own state, which ENTER's "scope" names (the way back from the free camera
## to the mat), or null.
func camera() -> Camera3D:
	return null


## end_event()'s part: the format's state let go, whatever was ridden, as the event ends.
func end() -> void:
	drop_rifle()


## The line event e rides: its course c, or the stretch s0_m to s1_m of it if it names one.
func ridden_line(e: Dictionary, c):
	return Events.slice(c, e.get("s0_m", 0.0), e.s1_m) if e.has("s1_m") else c


## Puts rider r at arc length at of the line being ridden, off m right of it, on what is under it, facing along the line:
## a cross's or a race's lanes and put-backs (race_ride.gd), and a multiplayer heat's lanes (net_ride.gd).
func place_on_line(r: CharacterBody3D, at: float, off: float) -> void:
	var course = ride.course
	var d: Vector3 = course.direction_at(at + 3.0)
	var q: Vector3 = course.point_at(at) + d.cross(Vector3.UP) * off
	var y: float = q.y - (_Course.LINE_OVER_M - _Course.START_OVER_M)  # START_OVER_M over the snow, as Course.start_at()
	var ray := PhysicsRayQueryParameters3D.create(q + Vector3.UP * 3.0, q + Vector3.DOWN * 10.0, 1)
	var hit: Dictionary = ride.rider.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		y = hit.position.y + _Course.START_OVER_M
	r.place(Vector3(q.x, y, q.z), d)


## Whether the format may hold the ride's time: the pause (ride_pause.gd's menu_key()) and the free camera (ride_keys.gd).
## A multiplayer heat may not, since the others' clocks run on (net_ride.gd): Esc only asks whether to leave it.
func holds_time() -> bool:
	return true


## Enter once the event is over (ride.gd's next_run()): the event again from its first stage.
func again() -> void:
	ride.restart_event()


## Riders the format draws from elsewhere, not riding on this machine, for their name tags (scripts/name_tags.gd):
## [{rider, name}]. A multiplayer heat's other players (net_ride.gd).
func drawn() -> Array:
	return []


## The rifle on the rider's back.
func carry_rifle() -> void:
	if rifle == null:
		rifle = Biathlon.make_rifle()
		ride.rider.figure.joint("Spine").add_child(rifle)
	Biathlon.sling(rifle)


## The rifle gone from the rider's back, and the rider up off the mat.
func drop_rifle() -> void:
	if rifle:
		rifle.queue_free()
		rifle = null
		ride.rider.figure.lie_down(false, 0.15)
