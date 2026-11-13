extends "res://scripts/ride_mode.gd"
## A freeride (task P4, out of scripts/ride.gd): a judged event that rides a face from a start gate to a finish arch, with
## no line to keep to, judged the Freeride World Tour's way. Straying from the line puts nobody back; only falling out of
## the map does, to the gate, and R starts the run again there. Its judges and its runs are scripts/judged_ride.gd's, which
## this file asks for them, so the ride has one panel and one set of runs whichever judged event it rides, as it did.

const Course = preload("res://scripts/course.gd")

const FINISH_HALF_W := 20.0 # m either side of a freeride's finish arch that counts as through it
const ARCH_Y_M := 15.0      # m over or under the arch that counts as through it

var arch := Vector3.ZERO      # the finish arch, on the snow, and the way through it
var arch_dir := Vector3.FORWARD
var gate_y := 0.0


## The judges and the runs, judged_ride.gd's; the whole line, for the autopilot, as the arch ends the run.
func start(e: Dictionary, c):
	ride.judged_ride.start(e, c)
	return c


## No checkpoints on a face: the run starts at the gate, and the arch is placed where the event puts it.
func start_stage() -> void:
	var course = ride.course
	var gate: float = ride.active_event.get("gate_s_m", 0.0)
	var arch_s: float = ride.active_event.get("arch_s_m", course.length)
	ride.respawn(gate)
	ride.respawns = 0
	gate_y = course.point_at(gate).y - Course.LINE_OVER_M
	arch = course.snow_at(arch_s)
	arch_dir = course.direction_at(arch_s)


## A freeride ends through the arch: across its plane, within FINISH_HALF_W of it and ARCH_Y_M of its height. Takes the
## frame from the line's checkpoints, gates and finish.
func follow(_delta: float, _at: Dictionary) -> bool:
	var d: Vector3 = ride.rider.global_position - arch
	if d.dot(arch_dir) >= 0.0 and absf(d.dot(arch_dir.cross(Vector3.UP))) <= FINISH_HALF_W and absf(d.y) <= ARCH_Y_M:
		ride.finish()
		return true
	if ride.rider.global_position.y < arch.y - 60.0:
		ride.start_stage()
		return true
	ride.hud.middle.text = ""
	return true


## R: no checkpoints on a face, so the run starts again at the gate.
func reset() -> void:
	ride.start_stage()


## The pause's Restart: the run again.
func restart() -> void:
	ride.start_stage()


func result() -> bool:
	return ride.judged_ride.result()


func stage_name() -> String:
	return ride.judged_ride.stage_name()


func watch():
	return ride.judged_ride.watch()


## A face has no line to keep to, so the judges' watch doesn't follow s.
func watches_s() -> bool:
	return false


## The event's own: a freeride ends somewhere else on its line than the run it is on.
func ghost_key() -> String:
	return "%s [%s]" % [ride.active_event.id, ride.profile.name]


## A face has no line to mark: the gate and the arch.
func markers(m) -> void:
	var course = ride.course
	m.banner(course, ride.active_event.get("gate_s_m", 0.0), "START", Color(0.1, 0.6, 0.2))
	m.banner(course, ride.active_event.get("arch_s_m", course.length), "FINISH", Color(0.85, 0.1, 0.1), FINISH_HALF_W)


## The line's HUD, with how far down the face in place of how far along a line.
func hud(h) -> void:
	h.run_line("%s: %s" % [ride.active_event.name, stage_name()])
	var down := clampf(gate_y - ride.rider.global_position.y, 0.0, gate_y - arch.y)
	h.progress.value = 100.0 * down / maxf(gate_y - arch.y, 1.0)
	h.distance.text = "%.0f / %.0f m down%s" % [down, gate_y - arch.y, "   autopilot" if ride.autopilot else ""]
	h.ghost_gap()
	h.positions.text = ""
	h.update_trick()


## The runs and the judges let go, judged_ride.gd's.
func end() -> void:
	ride.judged_ride.end()
