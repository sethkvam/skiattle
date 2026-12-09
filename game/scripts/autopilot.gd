extends RefCounted
## Rides a course the way a careful skier would, for the headless ride test (tools/test_runs.gd)
## and a demo: it steers at a point ahead on the line (pure pursuit, looking further ahead the
## faster it goes), brakes so that it reaches every turn ahead slow enough to hold at most a_lat of
## sideways acceleration (or EDGE_SHARE of what its edges hold, if less) and every lip ahead (where the snow steepens
## or drops away) slow enough to land short of a crash, tucks or skates otherwise, and hops when it is stuck: under 0.6 m/s, counted only while the
## rider is up and since its last put-back. Stalled at a step it can hop up (no taller than HOP_TOP, on snow within
## HOP_LEVEL_DEG of level), it backs off, rides at the step and hops onto it (_find_step(), _at_step(), task I15);
## anywhere else, after a second, it hops where it stands. Before
## water it lets the speed run instead, as a pond skim needs it, braking only for lips, and for those
## only to land short of a crash. In the air it does no tricks (it holds every trick key at nothing) and keeps its
## skis on the way it flies. After a fall it rejoins the line ahead,
## where it runs no higher than the rider, rather than climbing back to it, and it steers round a
## tree trunk or a lift tower in its way. It plans on the snow under the line, read once per run
## (_read_snow()). Its plan (allowed(), plan()) is the one the rivals' table reads (rivals.gd's Bot): each step carried back
## with carry_back(), v_cap a limit at every step, and from the line's end back (task I14).

const Course = preload("res://scripts/course.gd")
const Rider = preload("res://scripts/rider.gd")

const PLAN_M := 160.0  # m of the course ahead it plans its speed over ...
const PLAN_STEP := 5.0  # ... in steps of
const TURN_M := 10.0  # m ahead a turn is read over (_turn())
const A_LAT := 6.0  # m/s² it holds in a turn, as a_lat starts (a rival's line holds its own) ...
const V_CAP := 26.0  # ... and m/s it goes at most, as v_cap starts
## The share of what the plank's edges hold (rider_profile.gd's edge_hold of the load) it plans a turn at, where that is
## less than a_lat: only the snowskate's, 3.43 m/s² on the flat; steel edges hold any floor. The rider turns its heading
## no faster than the edges can bring the speed round (rider.gd, v·rate ≤ the hold), so a turn planned at all of it leaves
## the steering nothing to take back the way it lags the line: in test_contracts.gd's 60 m turn on flat snow the
## snowskate ran 1.45 m outside. Its widest there by share (task I17, 2026-12-08): 1.07 m at 0.99, 0.64 at 0.97, 0.44 at
## 0.95, 0.33 at 0.93, 0.26 at 0.9, 0.22 at 0.8, 0.17 at 0.7, so the steering wants about a tenth. The other tenth is for
## snow falling across the line, whose pull the edges hold first: on a plane falling 2° to the outside of the turn where
## it enters, 0.8 rode 0.21 m outside with no slide, where 0.9 slid and ran 0.46 m out and all of it 3.54 m; at 4°,
## 0.34 m with a slide (0.7: 0.16 m and none). Its turns are √0.8, 89 %, of the speed all of it gives. All of these are
## at allowed()'s speed, which the test holds with the boost: drive() brakes only from BRAKE_SLACK over it, which down a
## slope brings the snowskate into turns tighter than about 60 m over its share (task I23).
const EDGE_SHARE := 0.8
const STEER_GAIN := 2.5  # steer per radian the way it wants to go is off its heading, up to full steer
const RUN_IN_M := 100.0  # m before water it brakes only for lips, to land short of a crash (Rider.EFH_CRASH)
const BRAKE_SLACK := 1.5  # m/s over the speed it allows before it brakes ...
const RUN_IN_SLACK := 1.0  # ... and on the run-in, where a lip's speed lands up to the crash: the 1 m/s over it _lip_speed() counts
const RES := 0.5  # m between readings of the snow under the line
## rad (8°) the snow steepens by within RES at a lip: less lands clean at 27 m/s. On the terrain the floor snap holds
## the rider down some of these (Rider.SNAP_OFF lets go only of a takeoff), but metres beside the line it can fly off
## them: reading only where it leaves the snow under the line moved two runs to fail and added falls (task I18).
const LIP_STEEPENS := 0.14
const LIP_V_MIN := 3  # m/s, the speeds it flies off a lip at ...
const LIP_V_MAX := 27  # ... in 1 m/s steps
const LIP_EFH := Rider.EFH_CRASH - 0.5  # m it lands off a lip at most: hard, but 0.5 m short of a crash
const FLIGHT_M := 60.0  # m past a lip it looks for the landing in, and s: a flight past either is unknown, not
const FLIGHT_S := 10.0  # ... soft (task I12)
const REJOIN_M := 3.0  # m off the line it counts as back on it after a fall
const REJOIN_AHEAD_M := 80.0  # m ahead it looks for the line below it
const LOOK_S := 0.7  # s ahead it looks for a trunk or a lift tower to steer round
## The hop at a step (task I15). From a standstill against the face the pop goes straight up and comes down where it
## left, the body's radius short of the edge, so it backs off HOP_BACK_M from the face, rides at it pushing, and holds the
## jump just long enough for a flight (Rider.popped()) that tops out HOP_CLEAR over the step. It lets go where that flight
## tops out with the body HOP_EDGE short of the face, the middle of the stretch it clears the edge from, and comes down
## on top.
const HOP_STALL_S := 0.25  # s under 0.6 m/s against such a step's face before it backs off
## ° from level the snow under the rider may be for that: up steeper the push can't build the speed (from a standstill it
## holds speed up 9.7°, README "Ski areas"), and on a bank backing off took the snowskate up the Legendary Banked Slalom's
## berm at Baker, where it stuck fast to the end of the ride test's time.
const HOP_LEVEL_DEG := 10.0
const HOP_BACK_M := 4.0  # m from the face to the rider's middle at which it turns to ride at the step
## m/s it backs off and turns round to ride at the step at: it pushes up to it, and brakes from HOP_BACK_SLACK over it
## back down to it, in spells rather than every other frame (a frame braked lets go of the edges). The snowskate's edge
## (edge_hold 0.35) turns it round at 2 m/s on a radius of v²/(edge_hold·g) = 1.2 m. Coasting down snow that rises to
## the step it went on to 4.5 m/s and 12 m back before it had turned round, and on level snow it came out of a turn round
## without the push under 0.6 m/s.
const HOP_BACK_V := 2.0
const HOP_BACK_SLACK := 0.5
## m from the face, and m either side of the way straight back, that the snow it backs off over is read to (_run_up()):
## the furthest back test_contracts.gd's runs go is 5.7 m (the snowskate, coasting down snow rising 9° to the step), and
## its turns round take its middle 1.7 m aside on skis and the board and 2.0-2.2 m on the snowskate.
const HOP_RUN_M := 6.0
const HOP_RUN_WIDE := 2.0
const HOP_RUN_EVERY := 0.5  # m between the points it reads the snow at
## s it gives the run at a step, half again the longest test_contracts.gd's take (6.6-7.6 s on level snow; 9.5 s on the
## snowskate, climbing back up snow rising 9° to the step) ...
const HOP_S := 15.0
const HOP_TRIES := 2  # ... and the runs it gives one step (a face within HOP_SAME_M of the last): then it hops where it
const HOP_SAME_M := 2.0  # stands, as before I15
const HOP_CLEAR := 0.5  # m over the step the flight tops out at ...
const HOP_EDGE := 0.1  # ... and m the soles pass over its edge at, at least, the body that far short of the face
## m, the tallest step the hop is for: the full pop's top (Rider.JUMP_MAX, straight up off level snow, 2.50 m) less
## HOP_CLEAR. Taller, or a face with no top the body can stand on, it hops where it stands, as before I15.
const HOP_TOP := Rider.JUMP_MAX * Rider.JUMP_MAX / (2.0 * Rider.G) - HOP_CLEAR

var course
var a_lat := A_LAT   # m/s² it holds in a turn
var v_cap := V_CAP   # m/s
var s := 0.0         # arc length reached
var v_max := 0.0     # the speed it allows now
## Bodies its reading of the snow looks through: a race's ground strip, whose triangles read a few cm off the
## terrain's own heights at 0.5 m apart, enough to pass LIP_STEEPENS and brake for lips that aren't there.
var through: Array[RID] = []
var _stuck := 0.0
var _hop := 0  # the hop at a step (_at_step()): 0 none, 1 backing off, 2 riding at it
var _hop_s := 0.0  # ... s since it began
var _tries := 0  # ... runs at the step last found (_face)
var _held := false  # ... the jump held on the way at it
var _braking := false  # ... braking to HOP_BACK_V
var _face := Vector3.ZERO  # ... a point on the step's face, the face's level normal out towards the rider, and the
var _face_n := Vector3.ZERO  # height of its top (_find_step())
var _face_top := 0.0
var _clock := 0.0  # the rider's clock on its last frame: place() starts it again, so a smaller one is a put-back
var _rejoin := false
var _snow := PackedFloat32Array()  # the snow's height under the line every RES, read once
var _lip := PackedFloat32Array()  # m/s: the speed to come off a lip at, every metre (INF: no lip)
## m², the drag area its flights fly with: the rider's tucked one (rider_profile.gd's cda_tuck), the least it can hold
## in the air, so that a flight lands no softer than planned whether drive() has it tucked or standing there.
var _cda := 0.0
var _profile: Resource = null  # the rider's plank (rider_profile.gd): its brake and push set the plan
## The plan carried back from the line's end (plan()): m/s allowed from each metre on ...
var _plan := PackedFloat32Array()
var _plan_skim := PackedFloat32Array()  # ... and on a skim's run-in, where only the lips and the brake count
## What _plan was made for, [plank, a_lat, v_cap]: allowed() plans again when one of them moves. The lips are read into
## it once, when it is made.
var _planned := []


func _init(c) -> void:
	course = c


func drive(r, delta: float) -> void:
	_profile = r.profile
	# No tricks: a spin, flip, grab or flick the keys held as P handed over lets go, or every air after would turn the
	# body into a crash, a deck would flick and a snowskate hold a manual.
	r.spin = 0.0
	r.flip = 0.0
	r.grab = false
	r.deck_flip = 0
	r.deck_shove = 0
	# Down is not stuck, and a put-back starts the count again: neither leaves a hop waiting for the rider once it is up.
	var counting: bool = not r.fallen and r.clock >= _clock
	_clock = r.clock
	if not counting:
		_stuck = 0.0
		_hop = 0
	if _snow.is_empty():
		_read_snow(r)
	var at: Dictionary = course.locate(r.global_position, s)
	s = at.s
	if r.grinding:  # it stays on until the line ends: the course is under it or close by
		_hop = 0
		_held = false
		r.steer = r.balance_steer()
		r.brake = false
		r.tuck = false
		r.jump = false
		return
	var spd: float = r.velocity.length()
	if r.fallen:
		_rejoin = true
	elif _rejoin and at.dist < REJOIN_M:
		_rejoin = false
	var aim := s + 4.0 + 0.4 * spd
	if _rejoin:
		aim = _below(aim, r.global_position.y)
	var want: Vector3 = course.point_at(aim) - r.global_position
	if not r.on_snow:  # in the air it keeps its skis on the way it flies, to land on them
		want = r.velocity
	want.y = 0.0
	if want.length() < 0.01:
		return
	var ang: float = r.heading.signed_angle_to(want.normalized(), Vector3.UP)
	r.steer = clampf(-ang * STEER_GAIN, -1.0, 1.0)
	var dodge := _dodge(r, spd)
	if dodge != 0.0:
		r.steer = dodge
	# A pond skim takes all the speed there is: no braking on the water (it would only sink the
	# rider) and on the run-in only for a lip, tucked.
	var skim: bool = r.on_water or course.water_ahead(s, RUN_IN_M) < INF
	v_max = allowed(s, not skim)
	r.brake = spd > v_max + (RUN_IN_SLACK if skim else BRAKE_SLACK) and not r.on_water
	r.tuck = skim or (not r.brake and spd < v_max - 2.0)
	if counting:
		_stuck = _stuck + delta if spd < 0.6 else 0.0
	var gave_up := false
	if _hop != 0:
		_hop_s += delta
		# Stuck again on the way at a step (a jump held then goes on into the hop where it stands, below), off the snow, or
		# too long, though not while it holds the jump: letting go would pop it.
		if _stuck > 1.0 or not r.on_snow or (_hop_s > HOP_S and not _held):
			_hop = 0
			_held = false
			gave_up = true
	# Up on the step it ran at, its runs there start again: a put-back before it gets HOP_TRIES more.
	if _tries > 0 and r.on_snow and (r.global_position - _face).dot(_face_n) < -Rider.RADIUS \
			and r.global_position.y > _face_top - HOP_EDGE:
		_tries = 0
	# Stalled at a step it can hop up, it rides at it, from HOP_STALL_S: against a face it can bounce off at more than
	# 0.6 m/s before it stops. At most HOP_TRIES times at one step; anywhere else it hops where it stands after a second,
	# as before.
	if _hop == 0 and not gave_up and _stuck > HOP_STALL_S and _stuck - delta <= 1.0:
		var last := _face
		if _find_step(r):
			if _face.distance_to(last) > HOP_SAME_M:
				_tries = 0
			if _tries < HOP_TRIES:
				_tries += 1
				_hop = 1
				_hop_s = 0.0
				_held = false
				_braking = false
				_stuck = 0.0
	if _hop != 0:
		_at_step(r)
	else:
		r.jump = _stuck > 1.0 and _stuck < 1.5  # hold half a second, then let go
	r.wall_ride = false  # it stays off walls; this lets go of one if the keys handed over on it


## The speed allowed at arc length t: the turn speeds ahead (a_lat at each turn's radius), the lip speeds (_lip_speed())
## and v_cap, carried back over the PLAN_M ahead a PLAN_STEP at a time (_plan_step()), from what the plan carried back
## from the line's end (plan()) allows PLAN_M ahead. Both are one rule (task I14): v_cap is a limit at every step, like a
## turn's or a lip's, so down a pitch steeper than the brake holds (atan(mu_brake + mu_glide): 34.4° on skis and the
## board, 21.1° on the snowskate) it enters slow enough to be no faster than v_cap at the foot; and a limit past PLAN_M
## counts as far back as braking needs, as down a long pitch the brake barely holds or can't. Before, it started from
## v_cap PLAN_M ahead and capped only its answer, so it came onto such a pitch at v_cap and passed it below, and a limit
## past PLAN_M was v_cap. Without turns (a skim's run-in) only the lips and the brake count, not v_cap.
func allowed(t: float, turns := true) -> float:
	if _planned != [_profile, a_lat, v_cap]:
		plan(read_steps(), _profile)
	var n := int(PLAN_M / PLAN_STEP)
	var far := int(t + n * PLAN_STEP)  # the metre the plan starts from: at or before t + PLAN_M, so no lip falls between
	var v: float
	if far < _plan.size():
		v = _plan[far] if turns else _plan_skim[far]
	else:
		v = v_cap if turns else 1000.0
	for k in range(n - 1, -1, -1):
		var u := t + k * PLAN_STEP
		if u > course.length - PLAN_STEP:
			continue
		v = _plan_step(v, u, _drop(u, u + PLAN_STEP), _turn(u) if turns else 0.0, _lips(u), turns, _profile)
	return v


## What the plan reads from each metre of the line on: [turn (rad over the TURN_M ahead, _turn()), pitch (sine, + down,
## over the PLAN_STEP ahead), lip (m/s, the least of the PLAN_STEP ahead, _lips())]. A rival's line reads them once for all
## its riders (rivals.gd's Lines.prepare()).
func read_steps() -> Array:
	var n: int = int(course.length) + 1
	var turns := PackedFloat32Array()
	var pitches := PackedFloat32Array()
	var lips := PackedFloat32Array()
	turns.resize(n)
	pitches.resize(n)
	lips.resize(n)
	for m in n:
		var u := float(m)
		lips[m] = INF
		if u > course.length - PLAN_STEP:
			continue
		pitches[m] = _drop(u, u + PLAN_STEP)
		turns[m] = _turn(u)
		lips[m] = _lips(u)
	return [turns, pitches, lips]


## The plan for these limits on plank, every metre from the line's end back, from what read_steps() read: the step
## allowed() carries its PLAN_M back with, the whole line. allowed() starts from it PLAN_M ahead; a rival reads it outright,
## as its look ahead would cost a heat's riders most of a physics step (rivals.gd's Bot).
func plan(steps: Array, plank: Resource) -> void:
	var turns: PackedFloat32Array = steps[0]
	var pitches: PackedFloat32Array = steps[1]
	var lips: PackedFloat32Array = steps[2]
	var n := turns.size()
	var step := int(PLAN_STEP)
	_plan.resize(n)
	_plan_skim.resize(n)
	for m in range(n - 1, -1, -1):
		var u := float(m)
		var v: float = _plan[m + step] if m + step < n else v_cap
		var skim: float = _plan_skim[m + step] if m + step < n else 1000.0
		if u <= course.length - PLAN_STEP:
			v = _plan_step(v, u, pitches[m], turns[m], lips[m], true, plank)
			skim = _plan_step(skim, u, pitches[m], 0.0, lips[m], false, plank)
		_plan[m] = v
		_plan_skim[m] = skim
	_planned = [plank, a_lat, v_cap]


## One PLAN_STEP of the plan, the one allowed() and plan() both take: from v at the far end of the step from u back to
## u (carry_back()), with this pilot's turn limit and lip (_plan_a(), _plan_lip()), and with turns no faster than v_cap.
func _plan_step(v: float, u: float, pitch: float, turn: float, lip: float, turns: bool, plank: Resource) -> float:
	lip = _plan_lip(u, lip)
	if not turns:
		return carry_back(v, pitch, 0.0, a_lat, lip, plank)
	return minf(carry_back(v, pitch, turn, _plan_a(u), lip, plank), v_cap)


## The m/s² it plans a turn at arc length u at: a_lat. A rival has rules of its own (rivals.gd's Bot).
func _plan_a(_u: float) -> float:
	return a_lat


## The lip speed it plans for at arc length u: the one read (_lips()). A rival has rules of its own (rivals.gd's Bot).
func _plan_lip(_u: float, lip: float) -> float:
	return lip


## The speed allowed at the near end of a PLAN_STEP from v at its far end: v carried back up the step with what braking
## takes off on the way, g (mu cos θ - sin θ) on a pitch θ (pitch: its sine, + down). Downhill steeper than the brake can
## hold that is negative, so the slowing has to start above it; but never below skating pace, at which a drop or such a
## pitch is taken as it comes. Then no faster than holds `a` (or EDGE_SHARE of what the plank's edge holds) through a
## turn of `turn` rad over TURN_M (none under 1e-3), nor than `lip`. The plan's step (_plan_step()), for allowed() and
## plan().
static func carry_back(v: float, pitch: float, turn: float, a: float, lip: float, plank: Resource) -> float:
	var cos_t := sqrt(maxf(1.0 - pitch * pitch, 0.0))
	var decel: float = Rider.G * ((plank.mu_brake + plank.mu_glide) * cos_t - pitch)
	v = sqrt(maxf(v * v + 2.0 * decel * PLAN_STEP, plank.skate_max * plank.skate_max))
	if turn > 1e-3:
		v = minf(v, sqrt(minf(a, EDGE_SHARE * plank.edge_hold * Rider.G * cos_t) * TURN_M / turn))
	return minf(v, lip)


## The turn at arc length u: the angle (rad) the line's direction turns through over the TURN_M ahead.
func _turn(u: float) -> float:
	return acos(clampf(course.direction_at(u).dot(course.direction_at(u + TURN_M)), -1.0, 1.0))


## The slowest lip speed (_lip) in the PLAN_STEP from arc length u, or INF.
func _lips(u: float) -> float:
	var lip := INF
	for m in range(int(u), mini(int(u + PLAN_STEP), _lip.size())):
		lip = minf(lip, _lip[m])
	return lip


## Full steer away (-1 left, 1 right) from a tree trunk or a lift tower the rider would meet in
## the next LOOK_S, or 0. A body-wide sphere is cast at chest height along the way it is going;
## buildings, walls and the snow are the line's to keep it off, not this.
func _dodge(r, spd: float) -> float:
	if not r.on_snow or spd < 4.0:
		return 0.0
	var dir := Vector3(r.velocity.x, 0.0, r.velocity.z).normalized()
	var ball := SphereShape3D.new()
	ball.radius = Rider.RADIUS + 0.1
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.transform = Transform3D(Basis.IDENTITY, r.global_position + Vector3.UP * 1.0)
	q.motion = dir * spd * LOOK_S
	q.collision_mask = 1
	q.exclude = [r.get_rid()]
	var space: PhysicsDirectSpaceState3D = r.get_world_3d().direct_space_state
	var free := space.cast_motion(q)
	if free.is_empty() or free[1] >= 1.0:
		return 0.0
	q.transform.origin += q.motion * free[1]
	q.motion = Vector3.ZERO
	var hit := space.get_rest_info(q)
	if hit.is_empty():
		return 0.0
	var what := Rider.collider_name(instance_from_id(hit.collider_id))
	if what != "TreeCollision" and not what.begins_with("lifts"):
		return 0.0
	return -1.0 if (hit.point - r.global_position).dot(dir.cross(Vector3.UP)) > 0.0 else 1.0


## Whether the rider is stuck at a step the hop is for: on snow within HOP_LEVEL_DEG of level, against a face (a wall, as
## Rider.WALL_NORMAL_Y has it) the way it heads, read 0.25 m over its soles at most 0.2 m from its body (a body pressed to
## a face is the safe margin from it, more met at a slant), and over the face, where its middle would come down
## (Rider.RADIUS + HOP_EDGE past it), a floor the body fits on, more than Rider.STEP_UP (it steps up less unaided) and at
## most HOP_TOP over its soles. A tree, a tower or a building's wall has no such top, and nor has a fence or a low wall
## with the snow behind it at the rider's own height. And behind it, snow to back off over (_run_up()). Keeps the face
## for _at_step().
func _find_step(r) -> bool:
	var fwd := Vector3(r.heading.x, 0.0, r.heading.z)
	if fwd.length() < 1e-3 or not r.on_snow or r.ground_normal.y < cos(deg_to_rad(HOP_LEVEL_DEG)):
		return false
	var space: PhysicsDirectSpaceState3D = r.get_world_3d().direct_space_state
	var feet: Vector3 = r.global_position
	var from := feet + Vector3.UP * 0.25
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from,
			from + fwd.normalized() * (Rider.RADIUS + 0.2), r.collision_mask, [r.get_rid()]))
	if hit.is_empty() or hit.normal.y >= Rider.WALL_NORMAL_Y:
		return false
	var n := Vector3(hit.normal.x, 0.0, hit.normal.z).normalized()
	var over: Vector3 = hit.position - n * (Rider.RADIUS + HOP_EDGE)
	# From the hop's reach down, missing the inside of anything taller (a ray from inside a body meets none of it).
	var q := PhysicsRayQueryParameters3D.create(Vector3(over.x, feet.y + HOP_TOP, over.z), Vector3(over.x, feet.y, over.z),
			r.collision_mask, [r.get_rid()])
	q.hit_back_faces = false
	var top := space.intersect_ray(q)
	if top.is_empty() or top.normal.y < cos(r.floor_max_angle) or top.position.y - feet.y <= Rider.STEP_UP:
		return false
	# The body, its soles HOP_EDGE over the top, moved from HOP_EDGE short of the face to where it comes down: nothing over
	# the step in the way (a building's wall over a plinth, a roof).
	var short: Vector3 = hit.position + n * (Rider.RADIUS + HOP_EDGE)
	var at := Transform3D(r.global_transform.basis, Vector3(short.x, top.position.y + HOP_EDGE, short.z))
	if r.test_move(at, Vector3(over.x - short.x, 0.0, over.z - short.z), null, r.safe_margin, true):
		return false
	if not _run_up(r, space, hit.position, n):
		return false
	_face = hit.position
	_face_n = n
	_face_top = top.position.y
	return true


## Whether the snow behind the rider, out to HOP_RUN_M from the face at `at` (its level normal n) and HOP_RUN_WIDE either
## side of the way straight back, is fit to back off over and ride at the step on: snow under every point it reads, each
## HOP_RUN_EVERY on, within HOP_LEVEL_DEG of level, and from one point to the next rising or falling no more than that
## slope does (and 5 cm). A pitch, a bank or a drop behind the step fails it (the review's rides: off a pitch the rider
## came at the face too fast to let go in time, and off a drop it fell), and so does the tread of a stair, whose riser
## below it the run would ride off. A wall or a trunk behind costs a run or two, and is left to them.
func _run_up(r, space: PhysicsDirectSpaceState3D, at: Vector3, n: Vector3) -> bool:
	var feet: Vector3 = r.global_position
	var side := n.cross(Vector3.UP)
	var grade := tan(deg_to_rad(HOP_LEVEL_DEG))
	var level := cos(deg_to_rad(HOP_LEVEL_DEG))
	var from: float = (feet - at).dot(n)  # m from the face to the rider's middle
	for aside in [-HOP_RUN_WIDE, 0.0, HOP_RUN_WIDE]:
		var was := feet
		var d := from + HOP_RUN_EVERY
		while d <= HOP_RUN_M:
			var p: Vector3 = at + n * d + side * aside
			var snow := _snow_down(r, space, p, feet.y + HOP_TOP, feet.y - HOP_TOP)
			if snow.is_empty() or snow.normal.y < level:
				return false
			var apart := Vector2(snow.position.x - was.x, snow.position.z - was.z).length()
			if absf(snow.position.y - was.y) > apart * grade + 0.05:
				return false
			was = snow.position
			d += HOP_RUN_EVERY
	return true


## What a ray straight down at p, from y = top to y = bottom, meets ({} if nothing). A ray down a heightmap's grid line
## can pass between the two triangles there and meet neither (the contract test's line runs down one, and a ray on it
## 4.4 m back from the step met nothing on snow falling 9° to it), so a miss is read again 3 cm off it.
static func _snow_down(r, space: PhysicsDirectSpaceState3D, p: Vector3, top: float, bottom: float) -> Dictionary:
	for off in [Vector3.ZERO, Vector3(0.03, 0.0, 0.02)]:
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, top, p.z) + off, Vector3(p.x, bottom, p.z) + off,
				r.collision_mask, [r.get_rid()])
		q.hit_back_faces = false
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			return hit
	return {}


## On the way at the step _find_step() found: backing off to HOP_BACK_M from the face, then riding at a point 1 m past
## it. It pushes all the way, at HOP_BACK_V while it backs off and turns round, except while it turns round at the face
## (turning round is not stuck). On the way at the step it holds the jump from where the charge for a flight that tops
## out HOP_CLEAR over the step (_hop_charge()) would take it, pushing on, to where that flight tops out over the edge
## (_over_edge()), and lets go there once it has the charge.
func _at_step(r) -> void:
	var d: float = (r.global_position - _face).dot(_face_n)  # m from the face to the rider's middle
	if _hop == 1 and d >= HOP_BACK_M:
		_hop = 2
	var aim: Vector3 = _face + _face_n * (HOP_BACK_M + 1.0) if _hop == 1 else _face - _face_n
	var want: Vector3 = aim - r.global_position
	want.y = 0.0
	var ang: float = r.heading.signed_angle_to(want.normalized(), Vector3.UP)
	var spd: float = r.velocity.length()
	r.steer = clampf(-ang * STEER_GAIN, -1.0, 1.0)
	var turning := absf(ang) >= PI / 2.0
	var capped := _hop == 1 or turning  # backing off, or turning round to ride at the step
	_braking = capped and spd > HOP_BACK_V + (0.0 if _braking else HOP_BACK_SLACK)
	r.brake = _braking
	# Pushing through the turn round, up to HOP_BACK_V: the snowskate's turn at 2 m/s gives back too little of the
	# speed it takes (its carve) to stay over 0.6 m/s. Not while it turns round at the face, which it would push into.
	r.tuck = not (capped and spd >= HOP_BACK_V) and not (_hop == 1 and turning)
	r.jump = false
	if turning:
		_stuck = 0.0
	if _hop == 1:
		return
	var h: float = _face_top - r.global_position.y  # the step over the soles: more as the snow falls to it
	var u: float = maxf(-r.velocity.dot(_face_n), 0.0)  # m/s towards the face
	var charge := _hop_charge(r, h)
	if _held:
		# Charged for the flight it wants, there or nearer, as long as the flight still clears the edge from where it is
		# (it lets go late if it got there first: the soles stay over the edge's height for as long either side of the
		# top). Past that it holds on into the face, and the stall there pops it where it stands.
		var span := _over_edge(r, r.velocity, r.charge, h)
		if r.charge >= charge - 1e-4 and d <= span.y and d >= span.x:
			_held = false
			_hop = 0  # let go: it flies
			return
	else:
		# It goes on pushing while it holds the jump: up snow rising to the step, coasting lost the speed the pop needs, as
		# it leans off the face with the snow (Rider.popped()). The push, the snow's pull along the way and its glide
		# change its speed meanwhile, and where it lets go is judged at the speed it will have then.
		var a: float = Rider.G * (-r.ground_normal.dot(_face_n) - r.profile.mu_glide * r.ground_normal.y) \
				+ (r.profile.skate if u < r.profile.skate_max else 0.0)
		var then: Vector3 = r.velocity - _face_n * a * charge
		_held = d <= _over_edge(r, then, charge, h).y + maxf(u * charge + 0.5 * a * charge * charge, 0.0)
	r.jump = _held


## s of charge for the flight off the snow here (Rider.popped()) that tops out HOP_CLEAR over a step h m over the soles,
## in whole physics frames, or a full charge (Rider.CHARGE_S) if none does.
static func _hop_charge(r, h: float) -> float:
	var dt := 1.0 / Engine.physics_ticks_per_second
	var rise := sqrt(2.0 * Rider.G * (h + HOP_CLEAR))
	var held := 0.0
	while held < Rider.CHARGE_S and r.popped(r.velocity, r.ground_normal, held).y < rise:
		held = minf(held + dt, Rider.CHARGE_S)
	return held


## m from the face to the rider's middle from which letting go of a jump with `held` s of charge at `vel`, the flight
## off the snow here (Rider.popped()), clears a step h m over the soles: x, the nearest, where it takes the soles HOP_EDGE
## over the edge on the way up with the body HOP_EDGE short of the face, and y, where it tops out there, the radius and
## that, and the way it flies towards the face while it rises. The top is the middle of the stretch that flight clears
## the edge from, so the snow falling or rising to the step on the way, which moves the step's height over the soles
## where it lets go, moves the ends of that stretch and not its middle. Both -INF if the flight never takes the soles
## HOP_EDGE over the step, or doesn't fly at the face. Drag is left out: at 7 m/s it takes 0.05 m off the top.
func _over_edge(r, vel: Vector3, held: float, h: float) -> Vector2:
	var v: Vector3 = r.popped(vel, r.ground_normal, held)
	var u: float = -v.dot(_face_n)
	var under: float = v.y * v.y - 2.0 * Rider.G * (h + HOP_EDGE)
	if v.y <= 0.0 or u <= 0.0 or under < 0.0:
		return Vector2(-INF, -INF)
	var reach := Rider.RADIUS + HOP_EDGE
	return Vector2(reach + u * (v.y - sqrt(under)) / Rider.G, reach + u * v.y / Rider.G)


## After a fall: the first point from aim on (up to REJOIN_AHEAD_M) where the snow under the line
## is no higher than the rider, so that it skis down to the line instead of climbing to it.
func _below(aim: float, y: float) -> float:
	var u := aim
	while u < minf(aim + REJOIN_AHEAD_M, course.length):
		if _snow_at(u) <= y + 0.3:
			return u
		u += 2.0
	return aim


func _snow_at(u: float) -> float:
	return _snow[clampi(int(u / RES), 0, _snow.size() - 1)]


## The sine of the pitch (+ down) from arc length u to w: of the snow read under the line once it
## has been, else of the line itself.
func _drop(u: float, w: float) -> float:
	var dh: float
	if _snow.is_empty():
		dh = course.point_at(u).y - course.point_at(w).y
	else:
		dh = _snow_at(u) - _snow_at(w)
	return dh / sqrt(dh * dh + (w - u) * (w - u))


## The snow under the line, every RES, read once: the higher of the terrain's height and what a ray
## from just over the line meets (a deck, a roof, a bridge, water). The line's own points can be 6 m
## apart, too far to show a bank or a ledge between them. Then the speed for every lip on it.
func _read_snow(r) -> void:
	var terrain: Node = r.get_parent().get_node_or_null("Terrain3D")
	var space: PhysicsDirectSpaceState3D = r.get_world_3d().direct_space_state
	var n := int(course.length / RES) + 2
	var skip: Array[RID] = [r.get_rid()]
	skip.append_array(through)
	_snow.resize(n)
	for i in n:
		var p: Vector3 = course.point_at(i * RES)
		var y := -INF
		if terrain:
			var h: float = terrain.data.get_height(p)
			if not is_nan(h):
				y = h
		# From just over the snow, so as not to read a roof the line runs under.
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.5, p + Vector3.DOWN * 40.0,
				r.collision_mask, skip)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			y = maxf(y, hit.position.y)
		_snow[i] = y if y > -INF else p.y - Course.LINE_OVER_M
	_lip.resize(int(course.length) + 2)
	_lip.fill(INF)
	_cda = r.profile.cda_tuck
	var face := tan(r.floor_max_angle) * RES  # a drop this steep is no floor to land on
	for i in range(4, n - 1):
		var before := atan((_snow[i - 4] - _snow[i]) / (4.0 * RES))  # pitch over the 2 m before, + down
		if atan((_snow[i] - _snow[i + 1]) / RES) - before > LIP_STEEPENS:
			var m := int(i * RES)
			var run_in: bool = course.water_ahead(m, RUN_IN_M) < INF
			var efh := []
			for v in range(LIP_V_MIN, LIP_V_MAX + 1):
				efh.append(_flight_efh(i, before, float(v), face))
			# On the run-in to water a brake costs the skim, and sinking ends the ride where a hard landing doesn't, so there
			# it takes a lip as fast as lands short of a crash, not half a metre short (task T5).
			var target: float = Rider.EFH_CRASH if run_in else LIP_EFH
			_lip[m] = minf(_lip[m], _lip_speed(efh, target))
	_planned = []  # a plan made before the snow was read is made again from it


## The speed to come off a lip at, from the EFH it lands at from each speed (LIP_V_MIN up): the
## fastest that lands within `target`, or within 0.3 m of the softest landing there is. Noisy
## profiles make the EFH jump about with speed (a flight can graze the snow), so a speed counts only
## if the speeds either side of it land within that too. It can only brake, so if slow is good the
## cap is the top of the good speeds from slow up; if even slow lands hard (a cliff onto a slope,
## which more speed carries onto steeper snow), the top of the fastest good range. A cap that lands
## less than 0.5 m softer than riding on through (a drop onto flat, as hard at any speed) is none, but
## at a target of the crash itself (the run-in to water's), not where riding through would crash. A flight
## past the look-ahead (INF) is never good: unknown, not soft (task I12).
func _lip_speed(efh: Array, target: float) -> float:
	var n := efh.size()
	var worst := []
	for k in n:
		worst.append(maxf(efh[maxi(k - 1, 0)], maxf(efh[k], efh[mini(k + 1, n - 1)])))
	var softest: float = efh.min()
	if softest == INF:  # every speed flies past it: braking can't help
		return INF
	var good: float = maxf(target, softest + 0.3)
	var top := -1
	if worst[0] <= good:
		while top + 1 < n and worst[top + 1] <= good:
			top += 1
	else:
		for k in range(n - 1, -1, -1):
			if worst[k] <= good:
				top = k
				break
	if top < 0 or top == n - 1:
		return INF
	var through: float = efh.slice(top + 1).max()
	if through - efh[top] < 0.5 and (target < Rider.EFH_CRASH or through <= Rider.EFH_CRASH):
		return INF
	return float(LIP_V_MIN + top)


## The EFH of the landing flown off reading i at speed v along the pitch before it (+ down): 0 for an air too short
## (Rider.LAND_AIR_S) to count as a landing or one that comes down past the line's end; INF, unknown, for one that
## comes down past FLIGHT_M or FLIGHT_S. It flies as rider.gd's _in_air() does, a physics frame at a time: gravity,
## then the drag of a tuck (_cda), then the move.
func _flight_efh(i: int, before: float, v: float, face: float) -> float:
	var dt := 1.0 / Engine.physics_ticks_per_second
	var k := 0.5 * Rider.RHO * _cda / Rider.MASS
	var vx := v * cos(before)
	var vy := -v * sin(before)
	var x := 0.0
	var y: float = _snow[i]
	var t := 0.0
	var n := _snow.size()
	while x < FLIGHT_M and t < FLIGHT_S:
		vy -= Rider.G * dt
		var keep := 1.0 - minf(k * sqrt(vx * vx + vy * vy) * dt, 1.0)
		vx *= keep
		vy *= keep
		x += vx * dt
		y += vy * dt
		t += dt
		var j := int(x / RES) + 1  # the first reading past x
		if i + j >= n:
			return 0.0
		if y > lerpf(_snow[i + j - 1], _snow[i + j], x / RES - (j - 1)):
			continue
		if _snow[i + j - 1] - _snow[i + j] > face:  # down the face, not on floor yet
			continue
		if t < Rider.LAND_AIR_S:
			return 0.0
		var a := atan((_snow[i + j - 2] - _snow[i + j]) / (2.0 * RES))  # the landing's pitch, + down
		var vperp := -(vx * sin(a) + vy * cos(a))
		return maxf(vperp, 0.0) ** 2 / (2.0 * Rider.G)
	return INF
