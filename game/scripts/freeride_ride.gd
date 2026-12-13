extends "res://scripts/ride_mode.gd"
## Ride mode for judged freeride events on an open mountain face.
##
## Unlike line-based courses, freeride riders may pick any route from the start
## gate to the finish arch without off-course resets. Falling well below the
## finish arch or pressing R restarts from the gate. Judging panels and run
## records are shared with [code]judged_ride.gd[/code].

const Course = preload("res://scripts/course.gd")

## Half-width in meters of the finish arch trigger plane.
const FINISH_HALF_W := 20.0
## Vertical tolerance in meters above or below the finish arch center.
const ARCH_Y_M := 15.0

## World position of the finish arch on the snow.
var arch := Vector3.ZERO
## Horizontal forward direction passing through the finish arch.
var arch_dir := Vector3.FORWARD
## Snow elevation at the start gate, used to display vertical descent progress.
var gate_y := 0.0


## Initializes judging state through [code]ride.judged_ride[/code] and returns
## the full course [param c] so the autopilot can reference it while the arch
## determines the actual finish.
func start(e: Dictionary, c):
	ride.judged_ride.start(e, c)
	return c


## Places the rider at the start gate and records gate elevation and finish arch
## geometry.
func start_stage() -> void:
	var course = ride.course
	var gate: float = ride.active_event.get("gate_s_m", 0.0)
	var arch_s: float = ride.active_event.get("arch_s_m", course.length)
	ride.respawn(gate)
	ride.respawns = 0
	gate_y = course.point_at(gate).y - Course.LINE_OVER_M
	arch = course.snow_at(arch_s)
	arch_dir = course.direction_at(arch_s)


## Checks finish-arch crossing and out-of-bounds falls, bypassing standard
## course checkpoints and off-line resets.
func follow(_delta: float, _at: Dictionary) -> bool:
	var d: Vector3 = ride.rider.global_position - arch
	if d.dot(arch_dir) >= 0.0 and absf(d.dot(arch_dir.cross(Vector3.UP))) <= FINISH_HALF_W and absf(d.y) <= ARCH_Y_M:
		ride.finish()
	elif ride.rider.global_position.y < arch.y - 60.0:
		ride.start_stage()
	else:
		ride.hud.middle.text = ""
	return true


## Restarts the run from the start gate, since freeride faces have no
## checkpoints.
func reset() -> void:
	ride.start_stage()


## Restarts the current run from the start gate on pause-menu Restart.
func restart() -> void:
	ride.start_stage()


## Delegates run scoring and medal evaluation to [code]ride.judged_ride[/code].
func result() -> bool:
	return ride.judged_ride.result()


## Returns the current run label from [code]ride.judged_ride[/code].
func stage_name() -> String:
	return ride.judged_ride.stage_name()


## Creates a judging watch through [code]ride.judged_ride[/code].
func watch():
	return ride.judged_ride.watch()


## Returns false because freeride faces have no centerline to restrict ground
## reuse.
func watches_s() -> bool:
	return false


## Returns an event-specific ghost key because the freeride gate and arch differ
## from the underlying course endpoints.
func ghost_key() -> String:
	return "%s [%s]" % [ride.active_event.id, ride.profile.name]


## Places only the start and finish banners into marker container [param m].
func markers(m) -> void:
	var course = ride.course
	m.banner(course, ride.active_event.get("gate_s_m", 0.0), "START", Color(0.1, 0.6, 0.2))
	m.banner(course, ride.active_event.get("arch_s_m", course.length), "FINISH", Color(0.85, 0.1, 0.1), FINISH_HALF_W)


## Updates the riding HUD [param h] using vertical descent from the start gate
## to the finish arch instead of arc-length distance.
func hud(h) -> void:
	h.run_line("%s: %s" % [ride.active_event.name, stage_name()])
	var down := clampf(gate_y - ride.rider.global_position.y, 0.0, gate_y - arch.y)
	h.progress.value = 100.0 * down / maxf(gate_y - arch.y, 1.0)
	h.distance.text = "%.0f / %.0f m down%s" % [down, gate_y - arch.y, "   autopilot" if ride.autopilot else ""]
	h.ghost_gap()
	h.positions.text = ""
	h.update_trick()


## Clears shared judging state in [code]ride.judged_ride[/code].
func end() -> void:
	ride.judged_ride.end()
