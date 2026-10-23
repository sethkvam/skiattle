extends RefCounted
## Rides a course the way a careful skier would, for the headless ride test (tools/test_runs.gd)
## and a demo: it steers at a point ahead on the line (pure pursuit, looking further ahead the
## faster it goes), brakes so that it reaches every turn ahead slow enough to hold at most a_lat of
## sideways acceleration, and over every knuckle ahead (where the snow steepens) slow enough to
## land clean, tucks or skates otherwise, and jumps when it is stuck at a step. Before water it lets
## the speed run instead, as a pond skim needs it, braking only for knuckles. In the air it does no
## tricks and keeps its skis on the way it flies.

const Rider = preload("res://scripts/rider.gd")

const PLAN_M := 160.0  # m of the course ahead it plans its speed over ...
const PLAN_STEP := 5.0  # ... in steps of
const RUN_IN_M := 100.0  # m before water it brakes only for knuckles
const KNUCKLE_M := 15  # m past a knuckle that the landing is looked for in

var course
var a_lat := 6.0     # m/s² it holds in a turn
var v_cap := 26.0    # m/s
var s := 0.0         # arc length reached
var v_max := 0.0     # the speed it allows now
var _stuck := 0.0
var _snow := PackedFloat32Array()  # the snow's height under the line every metre
var _knuckle := PackedFloat32Array()  # m/s: the most that lands clean over a knuckle at each metre


func _init(c) -> void:
	course = c
	var n := int(course.length) + 2
	_snow.resize(n)
	_knuckle.resize(n)
	for i in n:
		_snow[i] = course.point_at(i).y - 1.0  # course points sit 1 m over the snow
	for i in n:
		_knuckle[i] = _knuckle_at(i)


func drive(r, delta: float) -> void:
	var at: Dictionary = course.locate(r.global_position, s)
	s = at.s
	var spd: float = r.velocity.length()
	var want: Vector3 = course.point_at(s + 4.0 + 0.4 * spd) - r.global_position
	if not r.on_snow:  # in the air it keeps its skis on the way it flies, to land on them
		want = r.velocity
	want.y = 0.0
	if want.length() < 0.01:
		return
	var ang: float = r.heading.signed_angle_to(want.normalized(), Vector3.UP)
	r.steer = clampf(-ang * 2.5, -1.0, 1.0)
	# A pond skim takes all the speed there is: no braking on the water (it would only sink the
	# rider) and on the run-in only for a knuckle, tucked.
	var skim: bool = r.on_water or course.water_ahead(s, RUN_IN_M) < INF
	v_max = allowed(s, not skim)
	r.brake = spd > v_max + 1.5 and not r.on_water
	r.tuck = skim or (not r.brake and spd < v_max - 2.0)
	_stuck = _stuck + delta if spd < 0.6 else 0.0
	r.jump = _stuck > 1.0 and _stuck < 1.5  # hold half a second, then let go


## The speed allowed at arc length t: the turn speeds ahead (a_lat at each turn's radius) and the
## knuckle speeds, carried back along the course with what braking takes off on the way,
## g (mu cos θ - sin θ) on a slope θ. Downhill steeper than the brake can hold that is negative, so
## the slowing has to start above it; but never below skating pace, at which a drop or such a pitch
## is taken as it comes. The knuckle speeds are _knuckle_at()'s. Without turns (a skim's run-in)
## only the knuckles and the brake count, not v_cap.
func allowed(t: float, turns := true) -> float:
	var n := int(PLAN_M / PLAN_STEP)
	var v := v_cap if turns else 1000.0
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
		if turns and turn > 1e-3:
			v = minf(v, sqrt(a_lat * 10.0 / turn))
		for m in range(int(u), mini(int(u + PLAN_STEP), _knuckle.size())):
			v = minf(v, _knuckle[m])
	return minf(v, v_cap) if turns else v


## The most speed that lands clean over a knuckle at metre k. Where the snow steepens by Δ (from
## its pitch over the PLAN_STEP before to its steepest metre in the KNUCKLE_M after, where the rider
## comes down), the rider flies off and meets the steeper snow at about v sin Δ, which lands clean
## (Rider.EFH_CLEAN) below √(2 g EFH) / sin Δ.
func _knuckle_at(k: int) -> float:
	var n := _snow.size()
	if k < PLAN_STEP or k >= n - 1:
		return INF
	var before := atan((_snow[k - int(PLAN_STEP)] - _snow[k]) / PLAN_STEP)
	var steepest := -PI
	for j in range(k, mini(k + KNUCKLE_M, n - 1)):
		steepest = maxf(steepest, atan(_snow[j] - _snow[j + 1]))
	var steepens := steepest - before
	if steepens <= 0.05:
		return INF
	return sqrt(2.0 * Rider.G * Rider.EFH_CLEAN) / sin(minf(steepens, PI / 2.0))
