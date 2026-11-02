extends CharacterBody3D
## A skier or snowboarder on the map's snow, terrain, decks and roofs.
##
## The body is here: its mass, how it jumps, spins, flips, lands, falls and gets up. What it stands
## on is a `profile` (scripts/rider_profile.gd; riders/ski.tres and riders/snowboard.tres): the
## plank's friction, drag areas, edge grip, turn rates, push, planing and stance. A board rides
## sideways: its heelside and toeside edges grip differently, a landing come down backwards leaves
## it riding switch (the chest towards the other edge) at no cost, and its spins are named
## frontside or backside by which way the chest leads.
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
##     on the wetted skis; there is no pushing off water;
##   - a rail or ledge met within GRIND_ALIGN_DEG of its line locks the rider onto it: it slides under
##     gravity along the line, the plank's friction on steel or concrete (rider_profile.gd) and air
##     drag. Steer leans against the wobble; a lean past GRIND_FALL, or too little speed, drops it off
##     the side on its feet. The end of the line, or a jump, sends it off with its speed.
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
## A grind ended: {t, pos, spot_id, kind, spot_name, length_m, s, v_in, v_out (m/s), end ("end",
## "corner", "jump", "balance", "slow" or "blocked")}. Also kept in `grinds` since place().
signal grinded(grind: Dictionary)

const RiderProfile = preload("res://scripts/rider_profile.gd")

const G := 9.81
const MASS := 80.0          # kg, with kit
const RHO := 1.25           # kg/m³, air
const TURN_V := 30.0        # m/s, the speed the profile's turn_fast applies at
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
const SNAP_OFF := 0.14      # rad (8°, autopilot.gd's LIP_STEEPENS) off a feature's snow past which the rider leaves it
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
const FEATURE_LAYER := 16   # collision layer of built features (scripts/features.gd)
const TAKEOFFS := ["kicker", "jump", "big air"]  # the feature types with a lip
const RHO_WATER := 1025.0   # kg/m³; Colman Pool is filled from the Sound
const SINK_DAMP := 4.0      # 1/s, how fast the water stops a sunk rider
const SPOT_LAYER := 8       # collision layer of street spots (scripts/spots.gd)
const GRIND_ALIGN_DEG := 30.0  # travel and plank off a rail's line for the lock (the task; LAND_TOL_DEG)
const GRIND_CAPTURE := 0.5  # m in plan from the line: the 0.3 m body and half a ledge, met before the wall
const GRIND_ABOVE := 0.35   # m the soles may be over the line to land on it, and ...
const GRIND_BELOW := 1.1    # ... under it to ride into it: spots.gd's 0.9 m rail and some margin
const GRIND_SINK := 0.15    # m the soles may already be through the top
const GRIND_MIN_LOCK := 2.0 # m/s of travel in plan to lock on
const GRIND_MIN_V := 1.0    # m/s under which the plank stops sliding and the rider steps off
const GRIND_MIN_LEDGE := 0.2  # m over the ground; a retaining wall's 5 cm coping is the ground
const GRIND_CLOSING := 0.3  # m/s towards the line that counts as riding into its side
## The balance, choices tuned for play rather than measurements: lean' = DIVERGE lean + wobble +
## LEAN_RATE steer. Full steer outruns the divergence up to LEAN_RATE / DIVERGE (48°) on a still rail,
## and up to 26° against the wobble at its peak of 1.5 GRIND_WOBBLE; GRIND_FALL is 35°.
const GRIND_DIVERGE := 1.2  # 1/s
const GRIND_LEAN_RATE := 1.0  # rad/s at full steer
const GRIND_WOBBLE := 0.3   # rad/s, the rail's chatter
const GRIND_FALL := 0.61    # rad
const GRIND_KINK_LEAN := 0.5  # rad of lean per rad the travel is turned, on the lock and at a bend
const GRIND_FALL_KICK := 2.0  # m/s off the side when it falls, clear of the rail
const GRIND_SKIP_S := 1.0   # s the rail it fell off is not locked again
const GRIND_HOP_S := 0.25   # s after a jump off it

## What it stands on: skis unless set otherwise. Setting it rebuilds the figure and puts a board back
## in its regular stance; the physics reads it every frame.
var profile: Resource = preload("res://riders/ski.tres"):
	set(p):
		profile = p
		riding_switch = false
		if _visual:
			remove_child(_visual)
			_visual.queue_free()
			_build_visual()
## A board ridden tail first after a switch landing: the chest faces the other edge, so the heelside
## and toeside swap and a spin's frontside and backside with them. Skis never are.
var riding_switch := false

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
## On a rail or ledge's line (not on_snow, not in the air). The lean (rad, + right) the steer holds
## against; the metres slid and the speed along the line. Grinds since place() (see the signal).
var grinding := false
var grind_lean := 0.0
var grind_m := 0.0
var grind_v := 0.0
var grinds: Array = []

## This air's rotation (rad, + right and + forward), its grabs [{name, s}], and the snow's normal
## the body lines up with when it isn't flipping.
var _air_yaw := 0.0
var _air_pitch := 0.0
var _air_chest := 0         # which edge the chest faced at takeoff (+ right, - left, 0 skis) ...
var _air_switch := false    # ... and whether it took off riding switch, for the tricks' names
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
var _legs: Node3D           # a boarder's legs stand on the bindings, outside the turned body
var _lean := 0.0
var _crouch := 0.0
var _up := Vector3.UP
var _spray: CPUParticles3D
var _splash: CPUParticles3D
var _splashed := false
var _grind_line := PackedVector3Array()  # the piece being slid, in the direction of travel
var _grind_i := 0           # the segment the rider is on
var _grind_body: Node = null
var _grind_passed: Array = []  # other rails standing on this line, passed through
var _grind_v_in := 0.0
var _grind_s := 0.0
var _grind_phase := 0.0
var _left_grind := false    # is_on_floor() still reads the frame before the lock
var _skip_body: Node = null  # the spot just left ...
var _skip_until := 0.0      # ... and the clock it can be locked again at
var _ease := Vector3.ZERO   # what the lock moved the body by, eased out of the figure
static var _grind_box: BoxShape3D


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
	riding_switch = false
	collision_mask = 1 | WATER_LAYER
	_unlock_grind()
	_left_grind = false
	_skip_body = null
	_ease = Vector3.ZERO
	grinds.clear()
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
	if grinding:
		_grind(delta)
		_pose(delta)
		return
	_launched = false
	var v := velocity
	if is_on_floor() and not _left_grind:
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
	# would lift off by the safe margin and spend every other frame in the air. Past a kicker's lip
	# the rider flies.
	if was_on_snow and not is_on_floor() and not _launched and _snap_holds(delta):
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
	_left_grind = false
	if not fallen and not sunk and not on_water and not _launched:
		_try_grind()
	_pose(delta)


## Whether what is under the soles is water: the first thing a short ray down meets, so a beach
## or a deck over the water is not.
func _floor_is_water() -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.3,
			global_position + Vector3.DOWN * 0.3, collision_mask, [get_rid()])
	var c = get_world_3d().direct_space_state.intersect_ray(q).get("collider")
	return c is CollisionObject3D and (c.collision_layer & WATER_LAYER) != 0


## Deceleration (m/s²) of the plank planing at speed spd. Lift goes with v² times the trim, so the
## trim that carries the rider is trim_max (v_plane / spd)²; the lift tilted back by it costs
## g tan(trim), and skin friction on the wetted base adds the rest.
func planing_drag(spd: float) -> float:
	var trim: float = profile.trim_max * pow(profile.v_plane / maxf(spd, profile.v_plane), 2.0)
	return G * tan(trim) + 0.5 * RHO_WATER * profile.cf_wet * profile.wet_area * spd * spd / MASS


## Which edge the chest faces: + the right, - the left, 0 forward (skis). A board ridden switch
## faces the other way from its stance.
func chest() -> int:
	return -profile.stance if riding_switch else profile.stance


## Too slow to plane: the water no longer holds the rider, who goes in.
func _sink() -> void:
	sunk = true
	on_water = false
	collision_mask = 1


## Locks onto a rail or ledge within reach, if the rider is landing on its line or riding into it
## (at its end, or closing on its side) with the travel and plank within GRIND_ALIGN_DEG of it. A
## landing that would crash on snow, too hard or tilted, misses the lock and meets the spot as what it
## is. A landing that locks is judged like any other.
func _try_grind() -> void:
	var travel := Vector3(velocity.x, 0.0, velocity.z)
	if travel.length() < GRIND_MIN_LOCK:
		return
	if _grind_box == null:
		_grind_box = BoxShape3D.new()
		_grind_box.size = Vector3(2.0 * GRIND_CAPTURE, GRIND_BELOW + GRIND_ABOVE, 2.0 * GRIND_CAPTURE)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _grind_box
	q.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * (GRIND_BELOW - GRIND_ABOVE) / 2.0)
	q.collision_mask = SPOT_LAYER
	q.exclude = [get_rid()]
	var best := {}
	for hit in get_world_3d().direct_space_state.intersect_shape(q, 8):
		var at := _grind_spot(hit.collider, travel)
		if not at.is_empty() and (best.is_empty() or at.dist < best.dist):
			best = at
	if best.is_empty():
		return
	var t: Vector3 = (best.line[best.i + 1] - best.line[best.i]).normalized()
	var n := (Vector3.UP - t * t.y).normalized()
	var airborne := not on_snow
	# Met as a floor this frame, the slide has already taken the speed into the top: _touch_vn kept it.
	var touched := airborne and is_on_floor()
	var vn := _touch_vn if touched else maxf(-velocity.dot(n), 0.0)
	if velocity.dot(t) - (profile.mu_glide + profile.mu_skid) * vn < GRIND_MIN_V:
		return  # what the landing leaves wouldn't slide
	# On a pitched rail a rider stands upright as readily as square to the line.
	var square := n if body_up().angle_to(n) < body_up().angle_to(Vector3.UP) else Vector3.UP
	if airborne and (vn * vn / (2.0 * G) > EFH_CRASH or rad_to_deg(body_up().angle_to(square)) > LAND_TOL_DEG):
		return
	# Skis may come down backwards, as on snow, but not across the line or the travel.
	var flat := Vector3(t.x, 0.0, t.z).normalized()
	if rad_to_deg(asin(clampf(absf(heading.cross(flat).y), 0.0, 1.0))) > GRIND_ALIGN_DEG \
			or rad_to_deg(asin(clampf(absf(heading.cross(travel.normalized()).y), 0.0, 1.0))) > GRIND_ALIGN_DEG:
		return
	var v := velocity
	if airborne and air_s > 0.15:
		if not touched:
			_touch_v = v
			_touch_vn = vn
		v = _land(v, square)
	grind_lean = -flat.signed_angle_to(travel, Vector3.UP) * GRIND_KINK_LEAN
	heading = flat if heading.dot(flat) >= 0.0 else -flat
	var to: Vector3 = best.point
	_ease += global_position - to
	global_position = to
	grinding = true
	on_snow = false
	air_s = 0.0
	charge = 0.0
	_was_jump = jump
	_grind_line = best.line
	_grind_i = best.i
	_grind_body = best.body
	add_collision_exception_with(_grind_body)
	grind_m = 0.0
	grind_v = maxf(v.dot(t), 0.0)
	_grind_v_in = grind_v
	_grind_s = 0.0
	_grind_phase = float(best.body.get_meta("spot_id", 0))
	_start_air(n)
	velocity = t * grind_v


## Where this spot could take the rider: {dist, i, line (in the direction of travel), point, body},
## or {} if it's no rail or ledge, or isn't within reach and aligned.
func _grind_spot(body: Object, travel: Vector3) -> Dictionary:
	if not body is Node or not (body.is_in_group("rail") or body.is_in_group("ledge")):
		return {}
	if not body.get_meta("rideable", false) or (body == _skip_body and clock < _skip_until):
		return {}
	if not body.is_in_group("rail") and body.get_meta("height_over_ground_m", 0.0) < GRIND_MIN_LEDGE:
		return {}
	var at := Vector2(global_position.x, global_position.z)
	var way := Vector2(travel.x, travel.z).normalized()
	var best := {}
	for line: PackedVector3Array in body.get_meta("placed", []):
		for i in line.size() - 1:
			var a := Vector2(line[i].x, line[i].z)
			var b := Vector2(line[i + 1].x, line[i + 1].z)
			var c := Geometry2D.get_closest_point_to_segment(at, a, b)
			var dist := c.distance_to(at)
			if dist > GRIND_CAPTURE or (not best.is_empty() and dist >= best.dist) or a.distance_to(b) < 1e-3:
				continue
			var along := (b - a).normalized()
			if rad_to_deg(absf(asin(clampf(along.cross(way), -1.0, 1.0)))) > GRIND_ALIGN_DEG:
				continue
			var forward := along.dot(way) > 0.0
			var f := a.distance_to(c) / a.distance_to(b)
			if (forward and i == line.size() - 2 and f > 1.0 - 1e-3) or (not forward and i == 0 and f < 1e-3):
				continue  # past the end, going away from it
			var top := lerpf(line[i].y, line[i + 1].y, f)
			var over := global_position.y - top
			# Touching the top first makes it a floor for a frame, so a floor doesn't rule this out.
			var landing := velocity.y <= 0.0 and over >= -GRIND_SINK and over <= GRIND_ABOVE
			var closing := (c - at).normalized().dot(Vector2(velocity.x, velocity.z)) >= GRIND_CLOSING and dist > 0.01
			var at_end := (forward and i == 0 and f < 1e-3) or (not forward and i == line.size() - 2 and f > 1.0 - 1e-3)
			var into := over >= -GRIND_BELOW and over <= GRIND_SINK and (closing or at_end)
			if not landing and not into:
				continue
			var ordered := line.duplicate()
			var seg := i
			if not forward:
				ordered.reverse()
				seg = line.size() - 2 - i
			best = {"dist": dist, "i": seg, "line": ordered, "point": Vector3(c.x, top, c.y), "body": body}
	return best


## A frame on the line: gravity along it, friction on what it's made of (the normal force m g cos of
## its pitch, leaving out what its bends add), drag, the lean, and the move along it. The end of the
## line, a jump, a fall or anything standing on the line ends the grind.
func _grind(dt: float) -> void:
	var t := (_grind_line[_grind_i + 1] - _grind_line[_grind_i]).normalized()
	grind_v += -G * t.y * dt
	var mu: float = profile.mu_steel if _grind_body.is_in_group("rail") else profile.mu_concrete
	grind_v = maxf(absf(grind_v) - mu * G * sqrt(maxf(1.0 - t.y * t.y, 0.0)) * dt, 0.0) * signf(grind_v)
	grind_v = _drag(t * grind_v, dt).dot(t)
	_grind_s += dt
	var wobble := GRIND_WOBBLE * (sin(1.3 * _grind_s + _grind_phase) + 0.5 * sin(2.9 * _grind_s + 2.0 * _grind_phase))
	grind_lean += (GRIND_DIVERGE * grind_lean + wobble + GRIND_LEAN_RATE * steer) * dt
	if jump:
		charge = minf(charge + dt, CHARGE_S)
	elif _was_jump:
		var pop := lerpf(JUMP_MIN, JUMP_MAX, charge / CHARGE_S)
		velocity = t * grind_v + Vector3.UP * pop
		charge = 0.0
		_was_jump = false
		_leave_grind("jump", GRIND_HOP_S)
		return
	_was_jump = jump
	if absf(grind_lean) > GRIND_FALL or grind_v < GRIND_MIN_V:
		var why := "balance" if absf(grind_lean) > GRIND_FALL else "slow"
		_fall_off(t, why)
		return
	var left := grind_v * dt
	var from := global_position
	var to := from
	var ended := false
	var cornered := false
	while left > 0.0:
		var next := _grind_line[_grind_i + 1]
		var d := to.distance_to(next)
		if left < d:
			to += (next - to) / d * left
			break
		left -= d
		to = next
		if _grind_i + 2 >= _grind_line.size():
			ended = true
			break
		var after := _grind_line[_grind_i + 2] - next
		var was := Vector3(t.x, 0.0, t.z)
		var now := Vector3(after.x, 0.0, after.z)
		if was.length() > 1e-3 and now.length() > 1e-3:
			var turn := was.signed_angle_to(now, Vector3.UP)
			if rad_to_deg(absf(turn)) > GRIND_ALIGN_DEG:  # sharper than it would lock on: straight on
				cornered = true
				break
			grind_lean += turn * GRIND_KINK_LEAN
		_grind_i += 1
		t = after.normalized()
	var hit := KinematicCollision3D.new()
	while test_move(global_transform, to - from, hit) and hit.get_collider() is Node and hit.get_collider().is_in_group("rail"):
		# OSM often has two handrails on one stair, closer than the body: the other bar is passed.
		add_collision_exception_with(hit.get_collider())
		_grind_passed.append(hit.get_collider())
	if test_move(global_transform, to - from):
		velocity = t * grind_v
		_leave_grind("blocked", GRIND_SKIP_S)
		return
	global_position = to
	grind_m += from.distance_to(to)
	velocity = t * grind_v
	var flat := Vector3(t.x, 0.0, t.z)
	if flat.length() > 1e-3:
		heading = flat.normalized() * (1.0 if heading.dot(flat) >= 0.0 else -1.0)
	_spot_up = (Vector3.UP - t * t.y).normalized()
	if ended:
		_leave_grind("end", 0.0)
	elif cornered:
		_leave_grind("corner", GRIND_HOP_S)


## Off the side the lean goes, on its feet: the plank turns to the way it now travels, so the short
## drop lands like any other, and only its height can make it a crash.
func _fall_off(t: Vector3, why: String) -> void:
	var side := Vector3(t.x, 0.0, t.z).normalized().cross(Vector3.UP)
	velocity = t * grind_v + side * (1.0 if grind_lean >= 0.0 else -1.0) * GRIND_FALL_KICK
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length() > 1e-3:
		heading = flat.normalized()
	_leave_grind(why, GRIND_SKIP_S)


func _leave_grind(why: String, skip_s: float) -> void:
	var g := {"t": clock, "pos": global_position, "spot_id": _grind_body.get_meta("spot_id", -1),
			"kind": _grind_body.get_meta("kind", ""), "spot_name": _grind_body.get_meta("spot_name", ""),
			"length_m": grind_m, "s": _grind_s, "v_in": _grind_v_in, "v_out": grind_v, "end": why}
	_skip_body = _grind_body
	_skip_until = clock + skip_s
	_unlock_grind()
	_left_grind = true
	air_s = 0.0
	_start_air(Vector3.UP)
	grinds.append(g)
	grinded.emit(g)


func _unlock_grind() -> void:
	if _grind_body and is_instance_valid(_grind_body):
		remove_collision_exception_with(_grind_body)
	for bar in _grind_passed:
		if is_instance_valid(bar):
			remove_collision_exception_with(bar)
	_grind_passed.clear()
	_grind_body = null
	grinding = false
	grind_lean = 0.0


## The steer that rights the lean, for a driver that only wants to stay on.
func balance_steer() -> float:
	return clampf(-grind_lean * 4.0, -1.0, 1.0)


## Whether the floor snap should hold the rider down. It does on the terrain and on models: the 2 m
## grid and the relief make crests of 8–20° that nobody built, and a hop off each one costs speed at
## its landing. It does on rollers and berms, whose bank tilts the snow away from the velocity. On a
## takeoff it does while the snow the velocity reaches next frame runs with it, within SNAP_OFF.
## Past the lip there is no such snow. The capsule's contact with the
## lip's edge is no guide: its normal swings over as the body rolls past, so the snap would turn the
## speed by whatever it reads, level and then down the far side.
func _snap_holds(delta: float) -> bool:
	var under := KinematicCollision3D.new()
	if not test_move(global_transform, Vector3.DOWN * floor_snap_length, under):
		return true
	var c := under.get_collider()
	if not (c is CollisionObject3D and (c.collision_layer & FEATURE_LAYER) != 0 and c.get_meta("type", "") in TAKEOFFS):
		return true
	var ahead := global_position + velocity * delta
	var q := PhysicsRayQueryParameters3D.create(ahead + Vector3.UP * RADIUS,
			ahead + Vector3.DOWN * floor_snap_length, collision_mask, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return false
	return velocity.dot(hit.normal) <= sin(SNAP_OFF) * velocity.length()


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
	var rate: float = lerpf(profile.turn_slow, profile.turn_fast, clampf(v.length() / TURN_V, 0.0, 1.0))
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
		# The edge that holds a slide is the one on the far side from it (the uphill edge of a
		# sideslip, the inside edge of a skidded turn): on a board, sliding towards the chest's side
		# is held by the heelside edge, the other way by the toeside.
		var edge: float = profile.grip_heel if lat * chest() > 0.0 else profile.grip
		var removed := lat * (1.0 - exp(-edge * dt))
		var before := v.length_squared()
		v -= right * removed
		# The carve hands the share `carve` of the kinetic energy the edges took out back to the
		# speed along the skis, so a turn costs a little and never adds speed.
		var carve: float = 0.0 if brake else profile.carve * (1.0 - smoothstep(0.35, 0.7, skid))
		var kept := sqrt(along * along + carve * (before - v.length_squared()))
		v += fwd * (1.0 if along >= 0.0 else -1.0) * (kept - absf(along))
	var mu: float = (0.0 if on_water else profile.mu_glide) + (profile.mu_brake if brake else 0.0) \
			+ profile.mu_skid * skid
	v = _slow(v, mu * maxf(-g.dot(n), 0.0) * dt)
	if on_water:
		v = _slow(v, planing_drag(v.length()) * dt)
	v = _drag(v, dt)
	if on_water and v.length() < profile.v_plane:
		_sink()
	elif tuck and not brake and not on_water and v.dot(fwd) < profile.skate_max:
		v += fwd * profile.skate * dt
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
		if v.length() > profile.skate_max and v.y > LIP_SIN * v.length():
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
		var kind: String = profile.grab_tuck if tuck else (profile.grab_brake if brake else profile.grab_plain)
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
	_air_chest = chest()
	_air_switch = riding_switch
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
	return trick_names(rad_to_deg(_air_yaw), rad_to_deg(_air_pitch), _grabs, profile, _air_chest, _air_switch)


## Names for an air's rotation and grabs: whole flips ("Backflip", "Double frontflip"), the spin
## in half turns ("360"; on a board "Frontside 360" or "Backside 360" by which way the chest led,
## see rider_profile.gd), each counted once it is within LAND_TOL_DEG of whole, with "Switch" in
## front when the air was taken riding switch; then the grabs held at least GRAB_MIN_S.
static func trick_names(spin_deg: float, flip_deg: float, grabs: Array, prof: Resource = null,
		chest_side := 0, switch := false) -> Array:
	var names := []
	var flips := int((absf(flip_deg) + LAND_TOL_DEG) / 360.0)
	if flips > 0:
		var kind := "frontflip" if flip_deg > 0.0 else "backflip"
		var times: String = {2: "Double ", 3: "Triple ", 4: "Quad "}.get(flips, "%dx " % flips)
		names.append(kind.capitalize() if flips == 1 else times + kind)
	var halves := int((absf(spin_deg) + LAND_TOL_DEG) / 180.0)
	if halves > 0:
		names.append(prof.spin_name(halves, signf(spin_deg), chest_side) if prof else str(halves * 180))
	if switch and not names.is_empty():
		names[0] = "Switch " + names[0].to_lower()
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
	# of what meets the snow: the gliding base, a base the rider can't hold straight through a hard
	# landing (a skid's), or for a crash the body (its clothes').
	v = _slow(v, {"clean": profile.mu_glide, "hard": profile.mu_glide + profile.mu_skid,
			"crash": MU_FALL}[result] * _touch_vn)
	if backwards and result != "crash":
		# Skis are brought round at a cost; a board rides on tail first, its chest now to the other edge.
		heading = Vector3(travel.x, 0.0, travel.z).normalized()
		v *= profile.switch_keep
		if profile.rides_switch:
			riding_switch = not riding_switch
	var l := {"t": clock, "pos": global_position, "air_s": air_s, "efh": efh, "v_perp": _touch_vn,
			"speed": v.length(), "result": result, "why": why, "tilt_deg": tilt, "yaw_deg": yaw,
			"switch": backwards, "riding_switch": riding_switch,
			"spin_deg": rad_to_deg(_air_yaw), "flip_deg": rad_to_deg(_air_pitch),
			"grabs": _grabs.filter(func(g): return g.s >= GRAB_MIN_S),
			"tricks": trick_names(rad_to_deg(_air_yaw), rad_to_deg(_air_pitch), _grabs, profile, _air_chest, _air_switch)}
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
		v *= exp(-minf(profile.grip, profile.grip_heel) * dt)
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
	var k: float = 0.5 * RHO * (profile.cda_tuck if tuck else profile.cda_up) / MASS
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
	elif grinding:
		lean = grind_lean
	_lean = lerpf(_lean, lean, 1.0 - exp(-delta * 8.0))
	_ease *= exp(-delta * 12.0)  # the lock's jump to the line is the body's; the figure comes after
	_visual.position = _ease
	_visual.global_basis = Basis.looking_at(fwd, up * cos(_lean) + fwd.cross(up) * sin(_lean))
	var crouch := 1.0 if (tuck and velocity.length() > profile.skate_max) or charge > 0.0 or _grabbing or grinding else 0.0
	_crouch = lerpf(_crouch, crouch, 1.0 - exp(-delta * 10.0))
	_body.scale = Vector3(1.0, 1.0 - 0.3 * _crouch, 1.0)
	_body.rotation.x = -0.25 - 0.45 * _crouch
	# A boarder stands across the plank, chest to one edge, shoulders opened towards the nose.
	_body.rotation.y = -chest() * deg_to_rad(90.0 - profile.shoulder_open_deg)
	if _legs:
		_legs.scale = _body.scale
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


## The figure, from primitives, for the profile's kind: two skis with poles, or one board with its
## bindings (front +15°, back -6° off across the board, a common all-mountain setting) and no poles.
## The visual looks along -z, the nose; `_body` holds what turns with the chest.
func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	var jacket := _paint(profile.jacket_color)
	var pants := _paint(Color(0.10, 0.12, 0.18))
	var plank := _paint(profile.plank_color)
	var helmet := _paint(Color(0.95, 0.95, 0.97))
	_body = Node3D.new()
	_body.position.y = 0.18
	_visual.add_child(_body)
	_legs = null
	if profile.kind == "snowboard":
		_part(_visual, _box(Vector3(0.25, 0.03, 1.56)), plank, Vector3(0.0, 0.015, 0.0))
		_legs = Node3D.new()
		_legs.position.y = 0.18
		_visual.add_child(_legs)
		for z in [-0.28, 0.28]:  # the front binding at the nose
			var angle: float = deg_to_rad(15.0 if z < 0.0 else -6.0) * profile.stance
			_part(_visual, _box(Vector3(0.30, 0.16, 0.12)), pants, Vector3(0.0, 0.11, z), Vector3(0.0, angle, 0.0))
			_part(_legs, _capsule(0.08, 0.8), pants, Vector3(0.0, 0.38, z))
		for x in [-0.12, 0.12]:
			_part(_body, _capsule(0.055, 0.62), jacket, Vector3(x * 2.6, 0.95, 0.0), Vector3(0.0, 0.0, -x * 4.0))
	else:
		var poles := _paint(Color(0.55, 0.57, 0.60))
		for x in [-0.13, 0.13]:
			_part(_visual, _box(Vector3(0.09, 0.03, 1.7)), plank, Vector3(x, 0.015, -0.1))
			_part(_visual, _box(Vector3(0.12, 0.16, 0.30)), pants, Vector3(x, 0.11, 0.0))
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
