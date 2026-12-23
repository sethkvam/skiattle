extends RefCounted
## Course-following autopilot driver used by headless ride tests, demos, and AI rivals.
##
## Uses pure-pursuit steering with speed-scaled lookahead, backward-propagated speed
## planning for turns and terrain lips, tree and lift-tower obstacle avoidance, water
## skim run-ins, and a back-off-and-hop maneuver when stalled against a climbable step.
## Speed limits are computed from a one-time snow height scan under the course line and
## carried backward from the finish with carry_back(), shared by rivals.gd's Bot subclass.

const Course = preload("res://scripts/course.gd")
const Rider = preload("res://scripts/rider.gd")

## Lookahead distance (m) for live speed planning in allowed().
const PLAN_M := 160.0
## Distance increment (m) for speed planning steps.
const PLAN_STEP := 5.0
## Chord length (m) over which course curvature is sampled for turn limits.
const TURN_M := 10.0
## Default lateral acceleration budget (m/s²) through turns.
const A_LAT := 6.0
## Default maximum planned speed (m/s).
const V_CAP := 26.0
## Fraction of a plank's lateral edge hold used for turn planning when lower than a_lat.
## Reserving 20% leaves margin for steering corrections and cross-slope gravity on low-grip
## planks such as the snowskate.
const EDGE_SHARE := 0.8
## Proportional steering gain (steer input per radian of heading error).
const STEER_GAIN := 2.5
## Distance (m) before a water skim where speed caps relax to lip safety only.
const RUN_IN_M := 100.0
## Speed margin (m/s) above allowed() before braking engages on normal snow.
const BRAKE_SLACK := 1.5
## Speed margin (m/s) above allowed() before braking engages on a water run-in.
const RUN_IN_SLACK := 1.0
## Longitudinal spacing (m) for sampling snow elevations along the course.
const RES := 0.5
## Minimum takeoff speed (m/s) tested when simulating lip landings.
const LIP_V_MIN := 3
## Maximum takeoff speed (m/s) tested when simulating lip landings.
const LIP_V_MAX := 27
## Target maximum landing equivalent fall height (m) off lips, 0.5 m below crash.
const LIP_EFH := Rider.EFH_CRASH - 0.5
## m either side of the line, every metre, over which the terrain is read for lips too (_read_beside()): on steep snow
## the rider runs metres beside the line (I12: 1.2-4.2 m down Cowboy Cliffs at Stevens), where the terrain can throw it
## and the snow under the line doesn't.
const BESIDE_M := 4
## Maximum horizontal distance (m) simulated for a lip flight before treating it as unknown.
const FLIGHT_M := 60.0
## Maximum air time (s) simulated for a lip flight before treating it as unknown.
const FLIGHT_S := 10.0
## Lateral distance (m) from the course considered rejoined after a fall.
const REJOIN_M := 3.0
## Forward search window (m) for finding a downhill rejoin point after a fall.
const REJOIN_AHEAD_M := 80.0
## Lookahead time (s) for sphere-casting ahead to dodge tree trunks and lift towers.
const LOOK_S := 0.7
## Speed (m/s) under which the rider counts as stuck (_stuck), as test_runs.gd counts a ride stuck.
const STUCK_V := 0.6
## Stall duration (s) against a hoppable step before initiating a back-off run-up.
const HOP_STALL_S := 0.25
## Distance (m) from where the rider met a face within which, pushing into it, it is stuck at any speed (_held_at_face()):
## as far as STUCK_V takes it in HOP_STALL_S, so a rider that slides along the face any faster is not.
const HELD_M := STUCK_V * HOP_STALL_S
## Maximum ground slope (deg) around a step where backing off and hopping is safe.
const HOP_LEVEL_DEG := 10.0
## Target back-off distance (m) from a step face before turning to run at it.
const HOP_BACK_M := 4.0
## Target speed (m/s) while backing off and turning around for a step hop.
const HOP_BACK_V := 2.0
## Hysteresis margin (m/s) above HOP_BACK_V before tapping the brake while backing off.
const HOP_BACK_SLACK := 0.5
## Distance (m) behind a step face checked for flat run-up snow.
const HOP_RUN_M := 6.0
## Lateral half-width (m) behind a step face checked for flat run-up snow.
const HOP_RUN_WIDE := 2.0
## Sample spacing (m) for the step run-up surface check.
const HOP_RUN_EVERY := 0.5
## Maximum duration (s) allowed for a single step-hop attempt before aborting.
const HOP_S := 15.0
## Maximum step-hop attempts allowed at the same face before falling back to a standing hop.
const HOP_TRIES := 2
## Distance (m) within which two detected step faces count as the same step.
const HOP_SAME_M := 2.0
## Vertical clearance (m) targeted above a step's top surface at flight apex.
const HOP_CLEAR := 0.5
## Minimum clearance (m) above and ahead of the step edge during takeoff planning.
const HOP_EDGE := 0.1
## Maximum step height (m) eligible for a back-off hop (full jump apex minus HOP_CLEAR).
const HOP_TOP := Rider.JUMP_MAX * Rider.JUMP_MAX / (2.0 * Rider.G) - HOP_CLEAR

## Active Course instance being followed.
var course
## Lateral acceleration limit (m/s²) for turn planning. Can be overridden by subclasses.
var a_lat := A_LAT
## Maximum planned speed (m/s). Can be overridden by subclasses.
var v_cap := V_CAP
## Latest arc-length progress (m) along the course.
var s := 0.0
## Planned speed limit (m/s) at the rider's current position.
var v_max := 0.0
## Physics RIDs excluded when scanning snow height under the line (for example race ground strips).
var through: Array[RID] = []
var _stuck := 0.0
var _met := Vector3.INF  # where the rider met the face it pushes into (_held_at_face()), INF at none, and its level normal
var _met_n := Vector3.ZERO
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
var _dodging := 0.0  # the way _dodge() steers round the obstacle its cast meets, kept while the cast meets it
var _dodged := []  # that obstacle: [collider id, shape index]
var _snow := PackedFloat32Array()  # the snow's height under the line every RES, read once
var _takeoff := PackedByteArray()  # 1 where that snow is a takeoff's (Rider.is_takeoff())
var _model := PackedByteArray()  # 1 where it is a model's, not the terrain's
## The share of the rider's weight that snow carries, every metre: the up part of its normal, its mean over the PLAN_STEP
## from there. On a line across a slope it is less than the line's own pitch leaves, and the brake holds by it.
var _load := PackedFloat32Array()
## The snow every RES under the line (_snow), then the terrain k m beside it for k from -BESIDE_M to BESIDE_M but 0
## (NAN where the rider couldn't get there from the line), and 1 in _wall where a reading is a face, no floor.
var _beside := []
var _wall := []
var _face_dy := 0.0  # m a drop over RES steeper than the rider's floor_max_angle: no floor, to land on or to ride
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


## Computes and writes one physics frame of rider inputs (steer, tuck, brake, jump) to follow the course.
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
		_met = Vector3.INF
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
	# It steers the way the plank goes. On snow where its edges hold, that is its heading laid in the snow's
	# plane (rider.gd's fwd), which on a tilted floor points nearer across the slope than the heading: steered
	# by the heading, the rider held a line metres up the slope from it, 2.5-3 m up Greg's Gulch's wall at
	# 26 m/s on the board, past the 2 m a line is cleared of trees (I18). Where its edges can't hold the pull
	# across (the snowskate's past 19.3°), it slides wherever the slope takes it and the heading is all there
	# is to steer by: steered by the track there, braking 30° across 40° the snowskate ran 11.9 m off its
	# line and was still 8.2 m short of the limit 8 s on (test_contracts.gd).
	var track: Vector3 = r.heading
	if r.on_snow and r.ground_normal.y * r.profile.edge_hold >= sqrt(1.0 - r.ground_normal.y ** 2):
		track -= r.ground_normal * r.heading.dot(r.ground_normal)
		track.y = 0.0
	var ang: float = track.normalized().signed_angle_to(want.normalized(), Vector3.UP)
	r.steer = clampf(-ang * STEER_GAIN, -1.0, 1.0)
	var dodge := _dodge(r, spd, want)
	if dodge != 0.0:
		r.steer = dodge
	# A pond skim takes all the speed there is: no braking on the water (it would only sink the
	# rider) and on the run-in only for a lip, tucked.
	var skim: bool = r.on_water or course.water_ahead(s, RUN_IN_M) < INF
	v_max = allowed(s, not skim)
	r.brake = spd > v_max + (RUN_IN_SLACK if skim else BRAKE_SLACK) and not r.on_water
	r.tuck = skim or (not r.brake and spd < v_max - 2.0)
	if counting:
		var at_face := _held_at_face(r)
		_stuck = _stuck + delta if spd < STUCK_V or at_face else 0.0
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
	# Stalled at a step it can hop up, it rides at it, from HOP_STALL_S. At most HOP_TRIES times at one step; anywhere else
	# it hops where it stands after a second, as before.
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
		r.jump = _stuck > 1.0 and _stuck < 1.5  # hold half a second, then let go ...
		if _stuck >= 1.5:  # ... and count again: it can land held at the same face, at no speed that would start it again
			_stuck = 0.0
	r.wall_ride = false  # it stays off walls; this lets go of one if the keys handed over on it


## Returns the planned speed limit (m/s) at arc length t.
## Carries turn, lip, and v_cap constraints backward across PLAN_M starting from the
## precomputed full-course table in plan(). When turns is false (water skim run-ins),
## turn limits and v_cap are omitted so only lip safety limits speed.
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
		v = _plan_step(v, u, _drop(u, u + PLAN_STEP), _load_at(u), _turn(u) if turns else 0.0, _lips(u), turns, _profile)
	return v


## Samples per-meter course geometry for speed planning.
## Returns [turns, pitches, lips, loads] packed float arrays, reusable across multiple riders on
## the same line (see rivals.gd's Lines.prepare()).
func read_steps() -> Array:
	var n: int = int(course.length) + 1
	var turns := PackedFloat32Array()
	var pitches := PackedFloat32Array()
	var lips := PackedFloat32Array()
	var loads := PackedFloat32Array()
	turns.resize(n)
	pitches.resize(n)
	lips.resize(n)
	loads.resize(n)
	for m in n:
		var u := float(m)
		lips[m] = INF
		if u > course.length - PLAN_STEP:
			continue
		pitches[m] = _drop(u, u + PLAN_STEP)
		turns[m] = _turn(u)
		lips[m] = _lips(u)
		loads[m] = _load_at(u)
	return [turns, pitches, lips, loads]


## Builds the full-course backward speed plan for the given step arrays and rider profile.
## Populates _plan (normal snow) and _plan_skim (water run-ins) at 1 m intervals from the
## finish back to the start.
func plan(steps: Array, plank: Resource) -> void:
	var turns: PackedFloat32Array = steps[0]
	var pitches: PackedFloat32Array = steps[1]
	var lips: PackedFloat32Array = steps[2]
	var loads: PackedFloat32Array = steps[3]
	var n := turns.size()
	var step := int(PLAN_STEP)
	_plan.resize(n)
	_plan_skim.resize(n)
	for m in range(n - 1, -1, -1):
		var u := float(m)
		var v: float = _plan[m + step] if m + step < n else v_cap
		var skim: float = _plan_skim[m + step] if m + step < n else 1000.0
		if u <= course.length - PLAN_STEP:
			v = _plan_step(v, u, pitches[m], loads[m], turns[m], lips[m], true, plank)
			skim = _plan_step(skim, u, pitches[m], loads[m], 0.0, lips[m], false, plank)
		_plan[m] = v
		_plan_skim[m] = skim
	_planned = [plank, a_lat, v_cap]


## Applies one PLAN_STEP backward transition using this pilot's turn and lip overrides.
func _plan_step(v: float, u: float, pitch: float, load_n: float, turn: float, lip: float, turns: bool,
		plank: Resource) -> float:
	lip = _plan_lip(u, lip)
	if not turns:
		return carry_back(v, pitch, load_n, 0.0, a_lat, lip, plank, plank.cda_tuck)
	return minf(carry_back(v, pitch, load_n, turn, _plan_a(u), lip, plank, plank.cda_up), v_cap)


## Returns the lateral acceleration limit (m/s²) at arc length u. Overridden by rival bots.
func _plan_a(_u: float) -> float:
	return a_lat


## Returns the effective lip speed limit (m/s) at arc length u. Overridden by rival bots.
func _plan_lip(_u: float, lip: float) -> float:
	return lip


## Propagates a target speed v backward by PLAN_STEP under braking, turn, and lip limits.
## pitch is the sine of the line's downward slope and load_n the share of the rider's weight the snow carries (_load),
## cos θ or less. cda is the drag area (m²) the rider brakes with: cda_up, or cda_tuck on a skim's run-in, which it
## brakes tucked. Braking takes decel + k v² off (rider.gd's _drag()) along the slope, so over d m of it the speed
## squared, less the -decel / k it settles at, falls by e^(-2kd). The line is measured level, so a step is
## PLAN_STEP / cos θ of slope. Where the pitch outpulls the brake and the drag at v, speed shrinks below v (floored at
## plank.skate_max) so braking starts earlier uphill.
static func carry_back(v: float, pitch: float, load_n: float, turn: float, a: float, lip: float, plank: Resource,
		cda: float) -> float:
	var cos_t := sqrt(maxf(1.0 - pitch * pitch, 0.0))
	var decel: float = Rider.G * ((plank.mu_brake + plank.mu_glide) * minf(load_n, cos_t) - pitch)
	var k := 0.5 * Rider.RHO * cda / Rider.MASS
	var settle := -decel / k
	var grown := exp(2.0 * k * PLAN_STEP / maxf(cos_t, 0.1))
	v = sqrt(maxf(settle + (v * v - settle) * grown, plank.skate_max * plank.skate_max))
	if turn > 1e-3:
		v = minf(v, sqrt(minf(a, EDGE_SHARE * plank.edge_hold * Rider.G * cos_t) * TURN_M / turn))
	return minf(v, lip)


## The turn at arc length u: the angle (rad) the line's direction turns through over the TURN_M ahead, or to the line's
## end where that is nearer. Past the end the line turns no more: there course.gd's direction_at() has no chord and gives
## −Z, which read as a turn of up to 180° over the plan's last steps on any line that doesn't end heading north (I21).
func _turn(u: float) -> float:
	var ahead := minf(u + TURN_M, course.length - 0.01)
	return acos(clampf(course.direction_at(u).dot(course.direction_at(ahead)), -1.0, 1.0))


## The share of the rider's weight the snow carries over the PLAN_STEP from arc length u (_load), 1 before it is read.
func _load_at(u: float) -> float:
	return 1.0 if _load.is_empty() else _load[clampi(int(u), 0, _load.size() - 1)]


## The slowest lip speed (_lip) in the PLAN_STEP from arc length u, or INF. The metre the step ends in counts, or from
## between two metres a lip at the step's end would first count in the next step, up to 1 m past it.
func _lips(u: float) -> float:
	var lip := INF
	for m in range(int(u), mini(ceili(u + PLAN_STEP), _lip.size())):
		lip = minf(lip, _lip[m])
	return lip


## Returns full steer (-1 left, 1 right) round an upcoming tree trunk or lift tower, or 0.
## Casts a body-wide sphere at chest height over LOOK_S of travel. It passes on the side of the trunk the aim lies on
## (`want`), the line's side, which the pipeline clears of trunks (2 m at the ski areas, r40_runs.py's CLEAR_M; 0.6 m
## past a trunk's radius in the city, 51_runs.py's CLEAR), unless that side lies across the trunk's bearing and a full
## turn can't swing the path past it, the ball's width to spare, before the trunk: then it passes on the near side.
## A full turn swings the plank at rate w, and the path follows it at the edges' grip g (rider.gd takes 1 - e^-g·dt of
## the speed across the plank out each frame), so by a trunk t ahead the path's bearing reaches
## w·(t/2 - 1/g + (1 - e^-gt)/(g²t)): 9° for the board 4.9 m short of a trunk at 15 m/s, where w·t/2 without the lag
## says 17°. It keeps the side while its cast meets the same trunk; kept until the cast was clear, it carried skis on
## the High Point fall line from a trunk left of the line at 322 m into one 0.2 m right of it at 314 m.
## Steering away from the trunk every time sent the rider off the line wherever a trunk stood dead ahead and the line
## turned the other way: at the Interlaken ravine's turn onto the boulevard at 534 m, past a trunk 4 m outside it and
## off the ravine's edge (I18). Chosen afresh every frame, the two sides took turns where the aim swung across a trunk
## by the line (the Highland Park fall line at 273-278 m). Passing on the far side of a trunk beside the line, skis on
## the High Point fall line came back across it to the line once the cast was clear and hit it at 3,458 m at 13 m/s.
func _dodge(r, spd: float, want: Vector3) -> float:
	if not r.on_snow or spd < 4.0:
		_dodging = 0.0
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
		_dodging = 0.0
		return 0.0
	q.transform.origin += q.motion * free[1]
	q.motion = Vector3.ZERO
	var hit := space.get_rest_info(q)
	if hit.is_empty():
		_dodging = 0.0
		return 0.0
	var what := Rider.collider_name(instance_from_id(hit.collider_id))
	if what != "TreeCollision" and not what.begins_with("lifts"):
		_dodging = 0.0
		return 0.0
	var key := [hit.collider_id, hit.shape]
	if _dodging != 0.0 and key == _dodged:
		return _dodging
	_dodged = key
	var to_hit: Vector3 = hit.point - r.global_position
	to_hit.y = 0.0
	var at_hit := dir.signed_angle_to(to_hit, Vector3.UP)  # + left
	var clear := atan(2.0 * ball.radius / maxf(to_hit.length(), 0.1))  # the turn past the trunk's far side
	var side := 1.0 if dir.signed_angle_to(want, Vector3.UP) >= at_hit else -1.0  # the trunk's side the aim lies on, + left
	var t := maxf(to_hit.length() / spd, 1e-3)
	var g: float = minf(r.profile.grip, r.profile.grip_heel)
	var reach: float = r.turn_rate(spd) * (t / 2.0 - 1.0 / g + (1.0 - exp(-g * t)) / (g * g * t))
	if side == signf(at_hit) and absf(at_hit) + clear > reach:
		side = -side
	_dodging = -side
	return _dodging


## Whether the rider pushes into a face (steeper than Rider.WALL_NORMAL_Y) and has got no further than HELD_M from where
## it met it. Its speed doesn't show that: against a face 3° or 10° off square to its way the slide throws it to and fro
## at up to 1 m/s within 4 cm, and it never kept under STUCK_V for HOP_STALL_S (I22).
func _held_at_face(r) -> bool:
	if not r.on_snow:
		_met = Vector3.INF
		return false
	if _met != Vector3.INF:
		if r.heading.dot(_met_n) < 0.0 and r.global_position.distance_to(_met) <= HELD_M:
			return true
		_met = Vector3.INF  # it got on or turned from the face: a frame that isn't held, so that the count starts again
		return false
	for i in r.get_slide_collision_count():
		var n: Vector3 = r.get_slide_collision(i).get_normal()
		if n.y < Rider.WALL_NORMAL_Y and r.heading.dot(n) < 0.0:
			_met = r.global_position
			_met_n = Vector3(n.x, 0.0, n.z)
			return true
	return false


## Detects whether the rider is stalled against a climbable step with clear headroom and
## flat run-up snow behind it. Stores the detected face geometry for _at_step().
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


## Verifies that the snow behind a step face (out to HOP_RUN_M and +/-HOP_RUN_WIDE) is
## continuous and within HOP_LEVEL_DEG of level so the rider can safely back off and run up.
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


## Casts straight down from top to bottom at p, retrying with a small horizontal offset to
## avoid heightmap triangle-seam misses. Returns the physics hit dictionary or {}.
static func _snow_down(r, space: PhysicsDirectSpaceState3D, p: Vector3, top: float, bottom: float) -> Dictionary:
	for off in [Vector3.ZERO, Vector3(0.03, 0.0, 0.02)]:
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, top, p.z) + off, Vector3(p.x, bottom, p.z) + off,
				r.collision_mask, [r.get_rid()])
		q.hit_back_faces = false
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			return hit
	return {}


## Drives the two-stage step-hop maneuver: back off to HOP_BACK_M, then push at the face
## and release a charged jump so the trajectory clears the step top.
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


## Returns the jump charge duration (s, quantized to physics frames) needed for the flight
## apex to clear height h by HOP_CLEAR, capped at Rider.CHARGE_S.
static func _hop_charge(r, h: float) -> float:
	var dt := 1.0 / Engine.physics_ticks_per_second
	var rise := sqrt(2.0 * Rider.G * (h + HOP_CLEAR))
	var held := 0.0
	while held < Rider.CHARGE_S and r.popped(r.velocity, r.ground_normal, held).y < rise:
		held = minf(held + dt, Rider.CHARGE_S)
	return held


## Returns the distance window [min_d, apex_d] from the step face where releasing a jump
## with charge held at velocity vel clears height h by HOP_EDGE. Returns (-INF, -INF) if
## the flight cannot clear the step.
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
## apart, too far to show a bank or a ledge between them. Then the terrain BESIDE_M either side of it, and the speed for
## every lip on the line or beside it.
func _read_snow(r) -> void:
	var terrain: Node = r.get_parent().get_node_or_null("Terrain3D")
	var space: PhysicsDirectSpaceState3D = r.get_world_3d().direct_space_state
	var n := int(course.length / RES) + 2
	var skip: Array[RID] = [r.get_rid()]
	skip.append_array(through)
	_snow.resize(n)
	_takeoff.resize(n)
	_model.resize(n)
	var wall := PackedByteArray()
	wall.resize(n)
	var up := PackedFloat32Array()  # the up part of the snow's normal
	up.resize(n)
	var steep := cos(r.floor_max_angle)
	var pts := PackedVector3Array()
	pts.resize(n)
	var corners := {}  # Terrain3D's vertex heights, read once for _facet_y()
	for i in n:
		var p: Vector3 = course.point_at(i * RES)
		pts[i] = p
		var y := -INF
		wall[i] = 0
		up[i] = 1.0
		if terrain:
			var h: float = terrain.data.get_height(p)
			if not is_nan(h):
				y = h
				up[i] = _facet_y(terrain, p, corners)
				wall[i] = 1 if up[i] < steep else 0
		# From just over the snow, so as not to read a roof the line runs under.
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.5, p + Vector3.DOWN * 40.0,
				r.collision_mask, skip)
		var hit := space.intersect_ray(q)
		_takeoff[i] = 0
		_model[i] = 0
		if not hit.is_empty() and hit.position.y >= y:
			y = hit.position.y
			_takeoff[i] = 1 if Rider.is_takeoff(hit.collider) else 0
			if hit.collider != terrain:
				_model[i] = 1
				up[i] = hit.normal.y
				wall[i] = 1 if up[i] < steep else 0
		_snow[i] = y if y > -INF else p.y - Course.LINE_OVER_M
	_load.resize(int(course.length) + 1)
	for m in _load.size():
		var a := int(m / RES)
		var b := mini(a + int(PLAN_STEP / RES), n)
		var sum := 0.0
		for i in range(a, b):
			sum += up[i]
		_load[m] = sum / (b - a)
	_beside = [_snow]
	_wall = [wall]
	if terrain:
		var sides := PackedVector3Array()
		for i in n:
			sides.append(course.direction_at(i * RES).cross(Vector3.UP).normalized())
		for k in range(-BESIDE_M, BESIDE_M + 1):
			if k != 0:
				_read_beside(terrain, pts, sides, k, steep, corners)
	_lip.resize(int(course.length) + 2)
	_lip.fill(INF)
	_cda = r.profile.cda_tuck
	_face_dy = tan(r.floor_max_angle) * RES
	for line in _beside.size():
		for i in range(4, n - 1):
			var before := _launch(i, line)
			if not is_nan(before):
				var m := int(i * RES)
				var run_in: bool = course.water_ahead(m, RUN_IN_M) < INF
				var efh := []
				for v in range(LIP_V_MIN, LIP_V_MAX + 1):
					efh.append(_flight_efh(i, before, float(v), line))
				# On the run-in to water, braking risks sinking, so take lips right up to EFH_CRASH.
				var target: float = Rider.EFH_CRASH if run_in else LIP_EFH
				_lip[m] = minf(_lip[m], _lip_speed(efh, target))
	_planned = []  # a plan made before the snow was read is made again from it


## The terrain k m right of the line (left for k < 0), every RES, into _beside and _wall: its height, NAN where the rider
## couldn't get there from the line without crossing a face (more than k at floor_max_angle above or below the line's
## snow: across a bridge's rail, a ravine under it, a wall), and the faces of its collision (_facet_y()).
func _read_beside(terrain: Node, pts: PackedVector3Array, sides: PackedVector3Array, k: int, steep: float,
		corners: Dictionary) -> void:
	var n := _snow.size()
	var h := PackedFloat32Array()
	var wall := PackedByteArray()
	h.resize(n)
	wall.resize(n)
	var reach := absf(k) * tan(acos(steep))
	for i in n:
		var q: Vector3 = pts[i] + sides[i] * k
		var y: float = terrain.data.get_height(q)
		if is_nan(y) or absf(y - _snow[i]) > reach:
			h[i] = NAN
			wall[i] = 1
			continue
		h[i] = y
		wall[i] = 1 if _facet_y(terrain, q, corners) < steep else 0
	_beside.append(h)
	_wall.append(wall)


## The up part of the unit normal of the triangle of Terrain3D's collision under p: each cell of vertex_spacing is split
## from its low corner to its high one (checked against the collision's own normals, 2026-12-15). Terrain3D's own
## normals are smoothed over the cells round a point and read less: on High Point's bluff path at 3,237 m they read
## 44-48° where the triangle that threw the rider is 59°. `corners` keeps the vertex heights read, by vertex.
static func _facet_y(terrain: Node, p: Vector3, corners: Dictionary) -> float:
	var sp: float = terrain.vertex_spacing
	var ix := floori(p.x / sp)
	var iz := floori(p.z / sp)
	var a := Vector3(ix * sp, _corner(terrain, ix, iz, corners), iz * sp)
	var d := Vector3((ix + 1) * sp, _corner(terrain, ix + 1, iz + 1, corners), (iz + 1) * sp)
	var o := Vector3((ix + 1) * sp, _corner(terrain, ix + 1, iz, corners), iz * sp) if p.x - a.x >= p.z - a.z \
			else Vector3(ix * sp, _corner(terrain, ix, iz + 1, corners), (iz + 1) * sp)
	var nrm := (d - a).cross(o - a)
	return absf(nrm.y) / nrm.length() if nrm.length() > 0.0 else 1.0


## Terrain3D's height at vertex (ix, iz), read once into corners.
static func _corner(terrain: Node, ix: int, iz: int, corners: Dictionary) -> float:
	var key := Vector2i(ix, iz)
	if not corners.has(key):
		corners[key] = terrain.data.get_height(Vector3(ix * terrain.vertex_spacing, 0.0, iz * terrain.vertex_spacing))
	return corners[key]


## Chooses the fastest safe takeoff speed (m/s) from a per-speed EFH table for one lip.
## Uses a 3-point worst-neighbor window to filter noisy grazing landings. Returns INF if
## braking does not meaningfully soften the landing or if all speeds fly past the horizon.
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


## The pitch (+ down) over the 2 m before reading i of line (_beside: 0 the line, then the terrain beside it), along
## which the rider leaves the snow there if it leaves it there at LIP_V_MAX (_leaves()); NAN where it rides on at every
## speed, or isn't on the snow (it came down a face to it).
func _launch(i: int, line := 0) -> float:
	var h: PackedFloat32Array = _beside[line]
	var wall: PackedByteArray = _wall[line]
	if is_nan(h[i - 4]) or is_nan(h[i]) or wall[i] == 1 or h[i - 1] - h[i] > _face_dy:
		return NAN
	var before := atan((h[i - 4] - h[i]) / (4.0 * RES))
	return before if _leaves(i, before, LIP_V_MAX, line) else NAN


## Whether the rider going v m/s along the pitch `before` (+ down) leaves the snow at reading i of line, as rider.gd
## does. Its floor snap (Rider.FLOOR_SNAP) holds it on the terrain, a model, a roller or a berm wherever there is a floor
## within reach under it (_snap_holds()), so there it leaves only where the snow past i is no floor (steeper than
## floor_max_angle: a face, of the terrain's collision or a model's) or falls further from its way in a physics frame than
## the snap reaches. Riding up a takeoff (Rider.is_takeoff()), it leaves where the snow past the lip turns down from its
## way by more than Rider.SNAP_OFF.
func _leaves(i: int, before: float, v: float, line := 0) -> bool:
	var h: PackedFloat32Array = _beside[line]
	var drop := h[i] - h[i + 1]
	if drop > _face_dy or (_wall[line][i + 1] == 1 and not is_nan(h[i + 1])):
		return true
	if line == 0 and _takeoff[i] == 1 and before < 0.0 and atan(drop / RES) - before > Rider.SNAP_OFF:
		return true
	var frame := v * cos(before) / Engine.physics_ticks_per_second  # m along the line in a frame
	return frame * (drop / RES - tan(before)) > Rider.FLOOR_SNAP


## Simulates a projectile flight off reading i of line at speed v and slope angle before (+ down), over that line's
## snow, matching rider.gd's gravity and tucked drag integration. Returns landing EFH (m), 0 where the rider rides on
## (_leaves()), for brief hops under LAND_AIR_S or past course end, or INF if flight exceeds FLIGHT_M/FLIGHT_S or comes
## down where the rider couldn't get from the line.
func _flight_efh(i: int, before: float, v: float, line := 0) -> float:
	if not _leaves(i, before, v, line):
		return 0.0
	var h: PackedFloat32Array = _beside[line]
	var wall: PackedByteArray = _wall[line]
	var dt := 1.0 / Engine.physics_ticks_per_second
	var k := 0.5 * Rider.RHO * _cda / Rider.MASS
	var vx := v * cos(before)
	var vy := -v * sin(before)
	var x := 0.0
	var y: float = h[i]
	var t := 0.0
	var n := h.size()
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
		if is_nan(h[i + j - 1]) or is_nan(h[i + j]):
			return INF
		if y > lerpf(h[i + j - 1], h[i + j], x / RES - (j - 1)):
			continue
		if h[i + j - 1] - h[i + j] > _face_dy or wall[i + j] == 1:  # down the face, not on floor yet
			continue
		if t < Rider.LAND_AIR_S:
			return 0.0
		var a := atan((h[i + j - 2] - h[i + j]) / (2.0 * RES))  # the landing's pitch, + down ...
		# ... and off a model's edge (the last of a flight of steps), of the snow at the foot of it, not across the edge.
		if line == 0 and _model[i] == 1 and h[i + j - 2] - h[i + j - 1] > _face_dy:
			a = atan((h[i + j - 1] - h[i + j]) / RES)
		var vperp := -(vx * sin(a) + vy * cos(a))
		return maxf(vperp, 0.0) ** 2 / (2.0 * Rider.G)
	return INF
