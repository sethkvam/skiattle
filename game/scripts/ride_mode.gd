extends RefCounted
## A format with a file of its own (task P3): what the ride (scripts/ride.gd) asks it, in each place where ride.gd used
## to work it out per format. The biathlon (scripts/biathlon_ride.gd) and the survival (scripts/survival_ride.gd) extend
## it; ride.gd holds one of each for the session and makes it its `mode` from the event's start to its end, and the
## formats with no file of their own yet (a timed run, a Trick run, a cross, a race, a judged event, a freeride, a free-ride)
## leave `mode` null. Each method names the ride.gd code it stands in for. The defaults are what the two formats here
## share; a format overrides the rest. A format reads and calls only the ride's public state and steps.
##
## A format moves the rider (follow(), shoot(), reset()), so a change to one needs a ride review, as ride.gd does
## (docs/OVERNIGHT.md, Review).

const Biathlon = preload("res://scripts/biathlon.gd")

var ride                     # scripts/ride.gd
var rifle: Node3D            # the rifle on the rider's back, for a format that carries one (carry_rifle())


func _init(the_ride) -> void:
	ride = the_ride


## start_event()'s part, its match on the format: the format's own state made for event e on course c. Returns the line
## its first stage rides, which start_event() keeps.
func start(_e: Dictionary, c):
	return c


## _start_stage()'s part, once the stage's start has placed the rider: what the format does before the count.
func start_stage() -> void:
	pass


## Whether s stays where it is this frame rather than following the rider along the line (_follow()'s first step).
func holds_s(_at: Dictionary) -> bool:
	return false


## A frame of the stage, after the clock and the ghost (_follow()). at: where the rider is on the line (Course.locate()).
## Returns whether _follow() is done with the frame; false goes on to the line's checkpoints, gates and finish.
func follow(_delta: float, _at: Dictionary) -> bool:
	return false


## A frame on the mat (State.SHOOT), after the clock, for a format that enters it.
func shoot(_delta: float) -> void:
	pass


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


## The HUD's lines for the stage (_update_hud()), the trick line among them, written through h (scripts/hud.gd).
func hud(_h) -> void:
	pass


## The format's markers (_build_markers()), into m (scripts/markers.gd), which ride.gd has just cleared.
func markers(_m) -> void:
	pass


## What a run is kept and raced under (_ghost_key()), "" for no ghost.
func ghost_key() -> String:
	return ""


## What the stage scores and what the meter may do (_score_mode()): "" scores nothing and has no meter.
func score_mode() -> String:
	return ""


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


## _end_event()'s part: the format's state let go, whatever was ridden, as the event ends.
func end() -> void:
	drop_rifle()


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
