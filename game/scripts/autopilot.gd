extends RefCounted
## Rides a course the way a careful skier would, for the headless ride test (tools/test_runs.gd)
## and a demo: it steers at a point ahead on the line (pure pursuit, looking further ahead the
## faster it goes), brakes before a turn so that it holds at most a_lat of sideways acceleration,
## tucks or skates otherwise, and jumps when it is stuck at a step.

var course
var a_lat := 6.0     # m/s² it holds in a turn
var v_cap := 26.0    # m/s
var s := 0.0         # arc length reached
var v_max := 0.0     # the speed it allows now
var _stuck := 0.0


func _init(c) -> void:
	course = c


func drive(r, delta: float) -> void:
	var at: Dictionary = course.locate(r.global_position, s)
	s = at.s
	var spd: float = r.velocity.length()
	var want: Vector3 = course.point_at(s + 4.0 + 0.4 * spd) - r.global_position
	want.y = 0.0
	if want.length() < 0.01:
		return
	var ang: float = r.heading.signed_angle_to(want.normalized(), Vector3.UP)
	r.steer = clampf(-ang * 2.5, -1.0, 1.0)
	v_max = minf(v_cap, sqrt(a_lat * course.min_radius(s, 10.0 + 1.8 * spd)))
	r.brake = spd > v_max + 1.5
	r.tuck = not r.brake and spd < v_max - 2.0
	_stuck = _stuck + delta if spd < 0.6 else 0.0
	r.jump = _stuck > 1.0 and _stuck < 1.5  # hold half a second, then let go
