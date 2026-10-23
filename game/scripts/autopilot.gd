extends RefCounted
## Rides a course the way a careful skier would, for the headless ride test (tools/test_runs.gd)
## and a demo: it steers at a point ahead on the line (pure pursuit, looking further ahead the
## faster it goes), brakes so that it reaches every turn ahead slow enough to hold at most a_lat of
## sideways acceleration, tucks or skates otherwise, and jumps when it is stuck at a step. Before
## water it lets the speed run instead, as a pond skim needs it.

const Rider = preload("res://scripts/rider.gd")

const PLAN_M := 160.0  # m of the course ahead it plans its speed over ...
const PLAN_STEP := 5.0  # ... in steps of
const RUN_IN_M := 100.0  # m before water it stops braking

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
	v_max = allowed(s)
	# A pond skim takes all the speed there is: no braking on the run-in or on the water (it would
	# only sink the rider), tucked.
	var skim: bool = r.on_water or course.water_ahead(s, RUN_IN_M) < INF
	r.brake = spd > v_max + 1.5 and not skim
	r.tuck = skim or (not r.brake and spd < v_max - 2.0)
	_stuck = _stuck + delta if spd < 0.6 else 0.0
	r.jump = _stuck > 1.0 and _stuck < 1.5  # hold half a second, then let go


## The speed allowed at arc length t: the turn speeds ahead (a_lat at each turn's radius), carried
## back along the course with what braking takes off on the way, g (mu cos θ - sin θ) on a slope θ.
## Downhill steeper than the brake can hold that is negative, so the slowing has to start above it;
## but never below skating pace, at which a drop or such a pitch is taken as it comes.
func allowed(t: float) -> float:
	var n := int(PLAN_M / PLAN_STEP)
	var v := v_cap
	for k in range(n - 1, -1, -1):
		var u := t + k * PLAN_STEP
		if u > course.length - PLAN_STEP:
			continue
		var a: Vector3 = course.point_at(u)
		var b: Vector3 = course.point_at(u + PLAN_STEP)
		var sin_t := (a.y - b.y) / maxf(a.distance_to(b), 0.01)
		var cos_t := sqrt(maxf(1.0 - sin_t * sin_t, 0.0))
		var decel := Rider.G * ((Rider.MU_BRAKE + Rider.MU_GLIDE) * cos_t - sin_t)
		v = sqrt(maxf(v * v + 2.0 * decel * PLAN_STEP, Rider.SKATE_MAX * Rider.SKATE_MAX))
		var turn := acos(clampf(course.direction_at(u).dot(course.direction_at(u + 10.0)), -1.0, 1.0))
		if turn > 1e-3:
			v = minf(v, sqrt(a_lat * 10.0 / turn))
	return minf(v, v_cap)
