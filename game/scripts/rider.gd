extends CharacterBody3D
## A skier on the map's snow, terrain, decks and roofs.
##
## Ski physics, kept to a few terms that can be tuned one at a time:
##   - gravity along the slope, gliding friction (waxed ski on packed snow) and air drag, which
##     is lower in a tuck;
##   - the edges take out sideways speed; a clean carve hands most of its energy back as speed
##     along the skis, so a turn costs little (and never adds speed), while skidding sideways or
##     braking costs a lot;
##   - a set edge holds the skis against the pull of the slope across them, so a skier stands
##     still across a steep slope, and only a braking skid lets them slip down it;
##   - pushing (skating) when slow, so near-level stretches can be crossed, and with the skis
##     pointing up a rise, stepping up it (herringbone or side-step) at walking pace;
##   - a jump charged while the button is held, capped to the pop a skier gets off a lip when
##     riding up one; in the air, spins, flips and grabs;
##   - every landing is measured: its equivalent fall height (EFH), v⊥²/2g with v⊥ the speed into
##     the snow (McNeil, Hubbard and Swedberg 2012), and how far the skis are off the direction of
##     travel and the body off the slope's normal. Within LAND_TOL_DEG of both (or of travel
##     backwards, switch: the skis are brought round) and up to EFH_CLEAN it is clean; up to
##     EFH_CRASH it is hard, a skid through the impact; past either it is a crash, and so is a wall
##     met faster than WALL_CRASH_V. A crashed rider is down: it slides on its clothes, gets its
##     edges in, and gets up once it has stopped;
##   - water (the Sound, the lakes, Colman Pool) carries the skis while they plane on it, as in a
##     spring pond skim: planing lift goes with speed squared times the trim angle, so the trim
##     rises as the skis slow, and below V_PLANE the trim they would need stalls them and the
##     rider sinks. Planing costs the lift tilted back by the trim, g tan(trim), and skin friction
##     on the wetted skis; there is no pushing off water.
## Each physics frame the rider reads steer, tuck, brake and jump, and in the air spin, flip and
## grab. A driver sets them first through drive(rider, delta): the keys and pad (ride.gd) or the
## autopilot (autopilot.gd). Each landing is reported by `landed`, each crash by `crashed`.

## A landing after more than 0.15 s in the air: {t, pos, air_s, efh (m), v_perp (m/s into the
## snow), speed (m/s along it, after the landing), result ("clean", "hard" or "crash"), why ("",
## "tilted", "sideways" or "efh"), tilt_deg, yaw_deg, switch, spin_deg (+ right), flip_deg
## (+ forward), grabs [{name, s}], tricks [names]}. Also kept in `landings` since place().
signal landed(landing: Dictionary)
## A crash: {t, pos, why ("tilted", "sideways", "efh" or "wall"), and efh, or into (m/s into the
## wall) and collider}. Also kept in `crashes` since place().
signal crashed(crash: Dictionary)

const G := 9.81
const MASS := 80.0          # kg, with kit
const RHO := 1.25           # kg/m³, air
const MU_GLIDE := 0.035     # waxed ski on packed snow
const MU_BRAKE := 0.65      # skidded stop: 0.6-0.7 g on hard snow
const MU_SKID := 0.35       # added when the skis travel fully sideways
const CDA_UP := 0.5         # m², drag area standing
const CDA_TUCK := 0.22      # m², tucked
const GRIP := 10.0          # 1/s, rate at which the edges take out sideways speed
const CARVE := 0.75         # share of that speed's energy a carve turns along the skis
const TURN_SLOW := 2.6      # rad/s the skis turn at walking pace ...
const TURN_FAST := 0.85     # ... and at TURN_V
const TURN_V := 30.0
const SKATE := 2.0          # m/s², pushing below SKATE_MAX
const SKATE_MAX := 6.0
const WALK_V := 1.0         # m/s, stepping up a rise ...
const CLIMB_V := 0.4        # ... gaining at most this much height a second
const JUMP_MIN := 3.0       # m/s off the snow, tapped ...
const JUMP_MAX := 7.0       # ... and fully charged
const CHARGE_S := 0.6
const AIR_TURN := 4.0       # rad/s the skis turn in the air on the steer input
const SPIN_RATE := 3.0 * PI # rad/s (540°/s) on the spin input: a 1080 in 2 s of air
const FLIP_RATE := 2.0 * PI # rad/s (360°/s) on the flip input
const SPOT_RATE := 8.0      # 1/s, how fast the body lines up with the snow under it in the air
const GRAB_MIN_S := 0.2     # s a grab is held to count
const LAND_TOL_DEG := 30.0  # skis off the travel, or body off the slope's normal, for a landing
const EFH_CLEAN := 1.5      # m, the most absorbed with control (McNeil et al. 2012; US TPC)
const EFH_CRASH := 3.0      # m, "probably still too large" (McNeil et al.); a trauma call (Moore)
const POP_LIP := 1.2        # m/s, the most pop off a takeoff McNeil et al. measured
const LIP_SIN := 0.1        # riding up the snow steeper than this (6°) at over SKATE_MAX is a lip
const WALL_CRASH_V := 7.67  # m/s into a wall: met like a landing, the speed of a fall from EFH_CRASH
const MU_FALL := 0.3        # a body sliding on its ski clothes (0.19-0.48, Nachbauer et al. 2016)
const TUMBLE_S := 0.5       # s on the clothes before the skis come round and the edges dig in
const GETUP_V := 1.0        # m/s, slow enough to get up ...
const GETUP_S := 0.8        # ... after this long
const SLIDE_MAX_S := 2.0    # s down at most, stopped or not (off a drop it may still be falling)
const WALL_NORMAL_Y := 0.5  # a contact with a normal flatter than this is a wall
const IMPACT_MS := 2.0      # speed lost against a wall that counts as a hit
const STEP_UP := 0.5        # m, the highest ledge ridden up without a jump
const RADIUS := 0.3         # m, of the body's capsule
const WATER_LAYER := 4      # collision layer of water surfaces (tools/build_scene.gd)
const V_PLANE := 6.0        # m/s (22 km/h): the slowest two alpine skis plane at, trimmed at TRIM_MAX
const TRIM_MAX := 0.21      # rad (12°)
const RHO_WATER := 1025.0   # kg/m³; Colman Pool is filled from the Sound
const CF_WET := 0.004       # skin friction coefficient of a planing ski
const WET_AREA := 0.2       # m², wetted area of the two skis
const SINK_DAMP := 4.0      # 1/s, how fast the water stops a sunk rider

## Input, set by the driver each physics frame: steer -1 (left) .. 1 (right); tuck (skate when
## slow, step up a rise); brake; jump held (charging), released to jump.
var steer := 0.0
var tuck := false
var brake := false
var jump := false
## In the air: spin -1 (left) .. 1 (right); flip -1 (back) .. 1 (forward); grab held (with tuck
## the tips, with brake the tails, else a safety grab).
var spin := 0.0
var flip := 0.0
var grab := false

var driver: Object = null
## Horizontal unit vector the skis point along.
var heading := Vector3.FORWARD
var ground_normal := Vector3.UP
var on_snow := false
## Planing on water (on_snow too: it is the floor), or sunk through it until place().
var on_water := false
var sunk := false
## Seconds since the skis left the snow (0 on the snow).
var air_s := 0.0
var charge := 0.0
## Physics seconds since place().
var clock := 0.0
## Wall hits since place(): {t, loss (m/s), into (m/s into the wall), pos, normal, collider}.
var impacts: Array = []
## Down after a crash, until it gets up; seconds since the crash.
var fallen := false
var fall_s := 0.0
## Landings and crashes since place() (see the signals).
var landings: Array = []
var crashes: Array = []

## This air's rotation (rad, + right and + forward), its grabs [{name, s}], and the snow's normal
## the body lines up with when it isn't flipping.
var _air_yaw := 0.0
var _air_pitch := 0.0
var _grabs: Array = []
var _grabbing := false
var _spot_up := Vector3.UP
var _touch_v := Vector3.ZERO  # the velocity at the touchdown ...
var _touch_vn := 0.0        # ... and its part into the snow (m/s)
var _down_s := 0.0
var _was_jump := false
var _launched := false
var _visual: Node3D
var _body: Node3D
var _lean := 0.0
var _crouch := 0.0
var _up := Vector3.UP
var _spray: CPUParticles3D
var _splash: CPUParticles3D
var _splashed := false


func _ready() -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = RADIUS
	shape.height = 1.7
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position.y = 0.85  # the body's origin is at the soles
	add_child(cs)
	floor_max_angle = deg_to_rad(55.0)
	floor_snap_length = 0.6
	# Otherwise each slide pushes the body off a slope by the safe margin and the snap puts it back
	# straight down: a creep down the fall line of margin × tan(slope) a frame, about 0.6 m/s at 30°,
	# whatever the rider's own velocity.
	floor_stop_on_slope = true
	floor_block_on_wall = false
	floor_constant_speed = false
	max_slides = 6
	safe_margin = 0.02
	collision_layer = 2
	collision_mask = 1 | WATER_LAYER
	_build_visual()


## Stand still at pos with the skis pointing along facing (horizontal part).
func place(pos: Vector3, facing: Vector3) -> void:
	global_position = pos
	heading = Vector3(facing.x, 0.0, facing.z).normalized()
	velocity = Vector3.ZERO
	steer = 0.0
	tuck = false
	brake = false
	jump = false
	spin = 0.0
	flip = 0.0
	grab = false
	charge = 0.0
	_was_jump = false
	air_s = 0.0
	on_snow = false
	on_water = false
	sunk = false
	fallen = false
	fall_s = 0.0
	_down_s = 0.0
	collision_mask = 1 | WATER_LAYER
	clock = 0.0
	impacts.clear()
	landings.clear()
	crashes.clear()
	_start_air(Vector3.UP)
	_up = Vector3.UP
	_lean = 0.0
	_pose(1.0)


func _physics_process(delta: float) -> void:
	clock += delta
	if driver:
		driver.drive(self, delta)
	if sunk or fallen:  # in the water, or down, there is nothing to push, steer or jump off
		steer = 0.0
		tuck = false
		brake = false
		jump = false
		spin = 0.0
		flip = 0.0
		grab = false
	if fallen:
		fall_s += delta
	_launched = false
	var v := velocity
	if is_on_floor():
		v = _on_snow(v, get_floor_normal(), delta)
	else:
		v = _in_air(v, delta)
	if sunk:
		v *= exp(-SINK_DAMP * delta)
	velocity = v
	var was_on_snow := on_snow
	if was_on_snow and not _launched and _step_up(v * delta):
		_pose(delta)
		return
	move_and_slide()
	# Godot snaps to the floor only when the velocity points down; going up a slope, the rider
	# would lift off by the safe margin and spend every other frame in the air.
	if was_on_snow and not is_on_floor() and not _launched:
		apply_floor_snap()
	var wall: KinematicCollision3D = null
	for i in get_slide_collision_count():
		if get_slide_collision(i).get_normal().y < WALL_NORMAL_Y:
			wall = get_slide_collision(i)
			break
	if is_on_floor():
		if not was_on_snow:  # touchdown: the speed into the snow, before the slide takes it out
			_touch_v = v
			_touch_vn = maxf(-v.dot(get_floor_normal()), 0.0)
		velocity = _along_floor(v, get_floor_normal(), was_on_snow, wall != null)
	if wall:
		# Met partway through a frame, a wall takes its speed over two frames, so the crash goes by
		# the speed into it as it is met rather than by the speed lost.
		var who := wall.get_collider()
		var into := -v.dot(wall.get_normal())
		if v.length() - velocity.length() > IMPACT_MS:
			impacts.append({"t": clock, "loss": v.length() - velocity.length(), "into": into,
					"pos": global_position, "normal": wall.get_normal(), "collider": collider_name(who)})
		if into > WALL_CRASH_V and not fallen:  # the body takes the hit and drops where it met the wall
			velocity = Vector3(0.0, minf(velocity.y, 0.0), 0.0)
			_crash("wall", {"into": into, "collider": collider_name(who)})
	on_water = is_on_floor() and _floor_is_water()
	_pose(delta)


## Whether what is under the soles is water: the first thing a short ray down meets, so a beach
## or a deck over the water is not.
func _floor_is_water() -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.3,
			global_position + Vector3.DOWN * 0.3, collision_mask, [get_rid()])
	var c = get_world_3d().direct_space_state.intersect_ray(q).get("collider")
	return c is CollisionObject3D and (c.collision_layer & WATER_LAYER) != 0


## Deceleration (m/s²) of skis planing at speed spd. Lift goes with v² times the trim, so the trim
## that carries the rider is TRIM_MAX (V_PLANE / spd)²; the lift tilted back by it costs g tan(trim),
## and skin friction on the wetted skis adds the rest.
func planing_drag(spd: float) -> float:
	var trim := TRIM_MAX * pow(V_PLANE / maxf(spd, V_PLANE), 2.0)
	return G * tan(trim) + 0.5 * RHO_WATER * CF_WET * WET_AREA * spd * spd / MASS


## Too slow to plane: the water no longer holds the rider, who goes in.
func _sink() -> void:
	sunk = true
	on_water = false
	collision_mask = 1


## Rides up a ledge of at most STEP_UP (a curb, a stair riser, the lip of a deck) that would stop
## this frame's motion: if the way up, across and back down onto a floor is clear, the rider is
## moved there with its speed kept. Returns false for anything taller, which is a wall.
func _step_up(motion: Vector3) -> bool:
	var h := Vector3(motion.x, 0.0, motion.z)
	if h.length() < 0.005:
		return false
	var hit := KinematicCollision3D.new()
	if not test_move(global_transform, h, hit) or hit.get_normal().y >= WALL_NORMAL_Y:
		return false  # nothing in the way, or a slope the slide handles
	var lift := Vector3.UP * STEP_UP
	if test_move(global_transform, lift):
		return false
	var raised := global_transform.translated(lift)
	# Met at a glancing angle, this frame's motion only takes the soles to the ledge's edge, so the
	# step is carried on into the ledge by the capsule's radius to come down on its top.
	var into := -Vector3(hit.get_normal().x, 0.0, hit.get_normal().z).normalized() * RADIUS
	for across in [h, h + into]:
		if test_move(raised, across):
			continue
		var drop := KinematicCollision3D.new()
		if test_move(raised.translated(across), Vector3.DOWN * (STEP_UP + 0.1), drop) \
				and drop.get_normal().y >= cos(floor_max_angle):
			global_position = raised.origin + across + drop.get_travel()
			return true
	return false


## The velocity after a slide that ended on the floor. move_and_slide() drops the vertical part
## of the velocity on the floor (its reset of gravity), which on a slope is part of the speed, so
## the rider keeps its own: projected onto the floor, at the same speed while it slides along the
## snow, minus the part into the snow when it lands, and after a wall the velocity the slide
## actually moved at (put back on the slope).
func _along_floor(v: Vector3, n: Vector3, was_on_snow: bool, hit_wall: bool) -> Vector3:
	if hit_wall:
		v = get_real_velocity()  # wedged between a wall and a bank, this is zero
		v.y = -(n.x * v.x + n.z * v.z) / n.y
		return v
	var t := v - n * v.dot(n)
	if was_on_snow and t.length() > 1e-4:
		t = t.normalized() * v.length()
	return t


func _on_snow(v: Vector3, n: Vector3, dt: float) -> Vector3:
	if not on_snow:
		if air_s > 0.15 and not fallen:
			v = _land(v, n)
		_air_pitch = 0.0
		_grabbing = false
	on_snow = true
	air_s = 0.0
	ground_normal = n
	if fallen:
		return _slide_down(v, n, dt)
	var rate := lerpf(TURN_SLOW, TURN_FAST, clampf(v.length() / TURN_V, 0.0, 1.0))
	heading = heading.rotated(Vector3.UP, -steer * rate * dt)
	var fwd := (heading - n * heading.dot(n)).normalized()
	var right := fwd.cross(n)
	var g := Vector3(0.0, -G, 0.0)
	v -= n * v.dot(n)
	var pull := g - n * g.dot(n)
	# The edges take the pull across the skis: the snow pushes back on them as hard as the slope
	# pulls, and the reaction does no work along the skis, so it adds no speed. Braking skids the
	# skis and lets them slip; water has no edge to hold.
	if not brake and not on_water:
		pull -= right * pull.dot(right)
	v += pull * dt
	var spd := v.length()
	var skid := 0.0
	if spd > 0.05:
		var lat := v.dot(right)
		var along := v.dot(fwd)
		skid = absf(lat) / spd
		var removed := lat * (1.0 - exp(-GRIP * dt))
		var before := v.length_squared()
		v -= right * removed
		# The carve hands the share `carve` of the kinetic energy the edges took out back to the
		# speed along the skis, so a turn costs a little and never adds speed.
		var carve := 0.0 if brake else CARVE * (1.0 - smoothstep(0.35, 0.7, skid))
		var kept := sqrt(along * along + carve * (before - v.length_squared()))
		v += fwd * (1.0 if along >= 0.0 else -1.0) * (kept - absf(along))
	var mu := (0.0 if on_water else MU_GLIDE) + (MU_BRAKE if brake else 0.0) + MU_SKID * skid
	v = _slow(v, mu * maxf(-g.dot(n), 0.0) * dt)
	if on_water:
		v = _slow(v, planing_drag(v.length()) * dt)
	v = _drag(v, dt)
	if on_water and v.length() < V_PLANE:
		_sink()
	elif tuck and not brake and not on_water and v.dot(fwd) < SKATE_MAX:
		v += fwd * SKATE * dt
		# Up a rise the push can't hold, the rider steps up it instead of sliding back.
		var walk := minf(WALK_V, CLIMB_V / maxf(fwd.y, 1e-3))
		if fwd.y > 0.0 and v.dot(fwd) < walk:
			v += fwd * (walk - v.dot(fwd))
	if jump:
		charge = minf(charge + dt, CHARGE_S)
	elif _was_jump:
		var pop := lerpf(JUMP_MIN, JUMP_MAX, charge / CHARGE_S)
		var dir := n.lerp(Vector3.UP, 0.5).normalized()
		# Riding up a kicker or a rise, the jump is a pop off its lip: square off the snow and no
		# more than skiers manage there (McNeil et al.), so that a landing shaped for the jump's
		# own flight stays soft.
		if v.length() > SKATE_MAX and v.y > LIP_SIN * v.length():
			pop = minf(pop, POP_LIP)
			dir = n
		v += dir * pop
		charge = 0.0
		_launched = true
	_was_jump = jump
	return v


func _in_air(v: Vector3, dt: float) -> Vector3:
	if on_snow:
		_start_air(ground_normal)
	on_snow = false
	air_s += dt
	var yaw := clampf(steer * AIR_TURN + spin * SPIN_RATE, -SPIN_RATE, SPIN_RATE) * dt
	heading = heading.rotated(Vector3.UP, -yaw)
	_air_yaw += yaw
	_air_pitch += flip * FLIP_RATE * dt
	if grab:
		var kind := "Tip grab" if tuck else ("Tail grab" if brake else "Safety")
		if not _grabbing or _grabs[-1].name != kind:
			_grabs.append({"name": kind, "s": 0.0})
		_grabs[-1].s += dt
	_grabbing = grab
	_spot(dt)
	v += Vector3(0.0, -G * dt, 0.0)
	v = _drag(v, dt)
	if not jump:
		charge = 0.0
	_was_jump = jump
	return v


## Off the snow (or placed): a new air, with the body lined up with the snow it left.
func _start_air(n: Vector3) -> void:
	_air_yaw = 0.0
	_air_pitch = 0.0
	_grabs = []
	_grabbing = false
	_spot_up = n


## In the air the body lines up with the snow under it, as a skier spots the landing.
func _spot(dt: float) -> void:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.5,
			global_position + Vector3.DOWN * 60.0, collision_mask, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var below: Vector3 = hit.normal if not hit.is_empty() else Vector3.UP
	if below.y >= cos(floor_max_angle):  # a wall below is not where it lands
		_spot_up = _spot_up.slerp(below, 1.0 - exp(-SPOT_RATE * dt)).normalized()


## The body's up: the snow it lines up with, turned forward by the flip.
func body_up() -> Vector3:
	var fwd := (heading - _spot_up * heading.dot(_spot_up)).normalized()
	return _spot_up * cos(_air_pitch) + fwd * sin(_air_pitch)


## The tricks in this air so far, by name (see trick_names()).
func air_tricks() -> Array:
	if on_snow:
		return []
	return trick_names(rad_to_deg(_air_yaw), rad_to_deg(_air_pitch), _grabs)


## Names for an air's rotation and grabs: whole flips ("Backflip", "Double frontflip"), the spin
## in half turns ("360"), each counted once it is within LAND_TOL_DEG of whole; then the grabs
## held at least GRAB_MIN_S.
static func trick_names(spin_deg: float, flip_deg: float, grabs: Array) -> Array:
	var names := []
	var flips := int((absf(flip_deg) + LAND_TOL_DEG) / 360.0)
	if flips > 0:
		var kind := "frontflip" if flip_deg > 0.0 else "backflip"
		var times: String = {2: "Double ", 3: "Triple ", 4: "Quad "}.get(flips, "%dx " % flips)
		names.append(kind.capitalize() if flips == 1 else times + kind)
	var halves := int((absf(spin_deg) + LAND_TOL_DEG) / 180.0)
	if halves > 0:
		names.append(str(halves * 180))
	for g in grabs:
		if g.s >= GRAB_MIN_S and not g.name in names:
			names.append(g.name)
	return names


## Touching down after an air: the equivalent fall height from the speed into the snow, and the
## skis and body against the travel and the slope. A clean or hard landing rides on (one come down
## backwards has its skis brought round, at a cost); a crash puts the rider down.
func _land(v: Vector3, n: Vector3) -> Vector3:
	var efh := _touch_vn * _touch_vn / (2.0 * G)
	var tilt := rad_to_deg(body_up().angle_to(n))
	# The travel is the way it flew, seen from above: a drop with little of that lands as it likes,
	# and the edges hold the slope's pull across the skis after it.
	var travel := Vector3(_touch_v.x, 0.0, _touch_v.z)
	var yaw := 0.0
	var backwards := false
	if travel.length() > 2.0:
		yaw = rad_to_deg(heading.angle_to(travel))
		backwards = yaw > 90.0
		if backwards:
			yaw = 180.0 - yaw
	var why := ""
	if tilt > LAND_TOL_DEG:
		why = "tilted"
	elif yaw > LAND_TOL_DEG:
		why = "sideways"
	elif efh > EFH_CRASH:
		why = "efh"
	var result := "crash" if why != "" else ("hard" if efh > EFH_CLEAN else "clean")
	# The impact's friction takes mu of the speed into the snow off the speed along it, with the mu
	# of what meets the snow: gliding skis, skis the rider can't hold straight through a hard
	# landing (a skid's), or for a crash the body (its clothes').
	v = _slow(v, {"clean": MU_GLIDE, "hard": MU_GLIDE + MU_SKID, "crash": MU_FALL}[result] * _touch_vn)
	if backwards and result != "crash":
		heading = Vector3(travel.x, 0.0, travel.z).normalized()
		v *= 0.7
	var l := {"t": clock, "pos": global_position, "air_s": air_s, "efh": efh, "v_perp": _touch_vn,
			"speed": v.length(), "result": result, "why": why, "tilt_deg": tilt, "yaw_deg": yaw,
			"switch": backwards, "spin_deg": rad_to_deg(_air_yaw), "flip_deg": rad_to_deg(_air_pitch),
			"grabs": _grabs.filter(func(g): return g.s >= GRAB_MIN_S),
			"tricks": trick_names(rad_to_deg(_air_yaw), rad_to_deg(_air_pitch), _grabs)}
	landings.append(l)
	landed.emit(l)
	if result == "crash":
		_crash(why, {"efh": efh})
	return v


## Down: inputs are ignored until it gets up (see _slide_down()).
func _crash(why: String, info: Dictionary) -> void:
	fallen = true
	fall_s = 0.0
	_down_s = 0.0
	charge = 0.0
	var c := {"t": clock, "pos": global_position, "why": why}
	c.merge(info)
	crashes.append(c)
	crashed.emit(c)


## Down on the snow after a crash: the body slides on its clothes for TUMBLE_S, then the skis come
## round below it, across the slide, and the edges stop it as they stop a skid (GRIP), holding the
## slope's pull across them, until it is slow enough to get up. It gets up facing the way it slid,
## and rides on from there.
func _slide_down(v: Vector3, n: Vector3, dt: float) -> Vector3:
	var g := Vector3(0.0, -G, 0.0)
	v -= n * v.dot(n)
	if fall_s < TUMBLE_S:
		v += (g - n * g.dot(n)) * dt
		v = _slow(v, MU_FALL * maxf(-g.dot(n), 0.0) * dt)
		v = _drag(v, dt)
	else:
		v *= exp(-GRIP * dt)
	var flat := Vector3(v.x, 0.0, v.z)
	if flat.length() > 0.5:
		heading = flat.normalized()
	charge = 0.0
	_was_jump = false
	if on_water:
		_sink()
	_down_s = _down_s + dt if v.length() < GETUP_V else 0.0
	if _down_s >= GETUP_S or fall_s >= SLIDE_MAX_S:
		fallen = false
		fall_s = 0.0
		_down_s = 0.0
	return v


## v slowed by dv (m/s), stopping at rest.
func _slow(v: Vector3, dv: float) -> Vector3:
	var spd := v.length()
	return Vector3.ZERO if dv >= spd else v - v / spd * dv


func _drag(v: Vector3, dt: float) -> Vector3:
	var k := 0.5 * RHO * (CDA_TUCK if tuck else CDA_UP) / MASS
	return v - v * minf(k * v.length() * dt, 1.0)



func _pose(delta: float) -> void:
	var n := ground_normal if on_snow else _spot_up
	_up = _up.lerp(n, 1.0 - exp(-delta * 12.0)).normalized()
	var fwd := (heading - _up * heading.dot(_up)).normalized()
	var up := _up
	if not on_snow and _air_pitch != 0.0:  # the flip turns the body about its side
		var f := fwd
		fwd = f * cos(_air_pitch) - up * sin(_air_pitch)
		up = up * cos(_air_pitch) + f * sin(_air_pitch)
	var lean := steer * clampf(velocity.length() / 12.0, 0.0, 1.0) * 0.45 if on_snow else 0.0
	if fallen:
		lean = 1.4  # down on its side
	_lean = lerpf(_lean, lean, 1.0 - exp(-delta * 8.0))
	_visual.global_basis = Basis.looking_at(fwd, up * cos(_lean) + fwd.cross(up) * sin(_lean))
	var crouch := 1.0 if (tuck and velocity.length() > SKATE_MAX) or charge > 0.0 or _grabbing else 0.0
	_crouch = lerpf(_crouch, crouch, 1.0 - exp(-delta * 10.0))
	_body.scale = Vector3(1.0, 1.0 - 0.3 * _crouch, 1.0)
	_body.rotation.x = -0.25 - 0.45 * _crouch
	_spray.emitting = on_water
	if sunk and not _splashed:
		_splashed = true
		_splash.restart()
	elif not sunk:
		_splashed = false


## Spray thrown up behind skis planing on water, and a splash when the rider goes in.
func _build_water_fx() -> void:
	var drop := SphereMesh.new()
	drop.radius = 0.06
	drop.height = 0.12
	drop.radial_segments = 6
	drop.rings = 3
	var foam := _paint(Color(0.93, 0.96, 1.0))
	for k in 2:
		var p := CPUParticles3D.new()
		p.mesh = drop
		p.material_override = foam
		p.local_coords = false
		p.gravity = Vector3(0.0, -G, 0.0)
		if k == 0:
			p.amount = 60
			p.lifetime = 0.6
			p.direction = Vector3(0.0, 1.0, 1.5)  # up and back: the visual looks along -z
			p.spread = 20.0
			p.initial_velocity_min = 2.0
			p.initial_velocity_max = 4.5
			p.emitting = false
			_visual.add_child(p)
			_spray = p
		else:
			p.amount = 120
			p.lifetime = 1.2
			p.one_shot = true
			p.explosiveness = 0.9
			p.direction = Vector3.UP
			p.spread = 50.0
			p.initial_velocity_min = 3.0
			p.initial_velocity_max = 6.0
			p.scale_amount_min = 1.0
			p.scale_amount_max = 2.5
			p.emitting = false
			p.position.y = 0.3
			_visual.add_child(p)
			_splash = p


func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	var jacket := _paint(Color(0.86, 0.22, 0.12))
	var pants := _paint(Color(0.10, 0.12, 0.18))
	var skis := _paint(Color(0.96, 0.80, 0.10))
	var helmet := _paint(Color(0.95, 0.95, 0.97))
	var poles := _paint(Color(0.55, 0.57, 0.60))
	for x in [-0.13, 0.13]:
		_part(_visual, _box(Vector3(0.09, 0.03, 1.7)), skis, Vector3(x, 0.015, -0.1))
		_part(_visual, _box(Vector3(0.12, 0.16, 0.30)), pants, Vector3(x, 0.11, 0.0))
	_body = Node3D.new()
	_body.position.y = 0.18
	_visual.add_child(_body)
	for x in [-0.12, 0.12]:
		_part(_body, _capsule(0.08, 0.8), pants, Vector3(x, 0.38, 0.0))
		_part(_body, _capsule(0.055, 0.62), jacket, Vector3(x * 2.4, 0.95, -0.12), Vector3(-0.9, 0.0, 0.0))
		_part(_body, _cylinder(0.01, 1.15), poles, Vector3(x * 2.9, 0.55, 0.05), Vector3(0.35, 0.0, 0.0))
	_part(_body, _capsule(0.19, 0.7), jacket, Vector3(0.0, 1.05, 0.0))
	_part(_body, _sphere(0.13), helmet, Vector3(0.0, 1.52, -0.04))
	_build_water_fx()


func _paint(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.6
	return m


func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)


func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


func _capsule(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = h
	return m


func _cylinder(r: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	return m


func _sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = 2.0 * r
	return m


## A readable name for what the rider touched: a glb's collider is a StaticBody3D under the
## model's mesh node, so the model's name comes from its parents.
static func collider_name(who: Object) -> String:
	if not who is Node:
		return str(who)
	var n := who as Node
	if n is StaticBody3D and n.get_parent() and n.get_parent().get_parent():
		return "%s/%s" % [n.get_parent().get_parent().name, n.get_parent().name]
	return String(n.name)
