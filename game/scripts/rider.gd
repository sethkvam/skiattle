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
##   - a jump charged while the button is held, air time with spins, and landings that bring
##     the skis round if the rider comes down facing backwards;
##   - water (the Sound, the lakes, Colman Pool) carries the skis while they plane on it, as in a
##     spring pond skim: planing lift goes with speed squared times the trim angle, so the trim
##     rises as the skis slow, and below V_PLANE the trim they would need stalls them and the
##     rider sinks. Planing costs the lift tilted back by the trim, g tan(trim), and skin friction
##     on the wetted skis; there is no pushing off water.
## Each physics frame the rider reads steer, tuck, brake and jump. A driver sets them first
## through drive(rider, delta): the keys and pad (ride.gd) or the autopilot (autopilot.gd).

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
const AIR_TURN := 4.0       # rad/s of spin in the air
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
## Wall hits since place(): {t, loss (m/s), pos, normal, collider}.
var impacts: Array = []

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
	charge = 0.0
	_was_jump = false
	air_s = 0.0
	on_snow = false
	on_water = false
	sunk = false
	collision_mask = 1 | WATER_LAYER
	clock = 0.0
	impacts.clear()
	_up = Vector3.UP
	_pose(1.0)


func _physics_process(delta: float) -> void:
	clock += delta
	if driver:
		driver.drive(self, delta)
	if sunk:  # in the water there is nothing to push, steer or jump off
		steer = 0.0
		tuck = false
		brake = false
		jump = false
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
		velocity = _along_floor(v, get_floor_normal(), was_on_snow, wall != null)
	if wall and v.length() - velocity.length() > IMPACT_MS:
		var who := wall.get_collider()
		impacts.append({"t": clock, "loss": v.length() - velocity.length(), "pos": global_position,
				"normal": wall.get_normal(), "collider": collider_name(who)})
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
	if not on_snow and air_s > 0.15:
		v = _land(v)
	on_snow = true
	air_s = 0.0
	ground_normal = n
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
		v += n.lerp(Vector3.UP, 0.5).normalized() * lerpf(JUMP_MIN, JUMP_MAX, charge / CHARGE_S)
		charge = 0.0
		_launched = true
	_was_jump = jump
	return v


func _in_air(v: Vector3, dt: float) -> Vector3:
	on_snow = false
	air_s += dt
	heading = heading.rotated(Vector3.UP, -steer * AIR_TURN * dt)
	v += Vector3(0.0, -G * dt, 0.0)
	v = _drag(v, dt)
	if not jump:
		charge = 0.0
	_was_jump = jump
	return v


## Coming down facing backwards brings the skis round to the direction of travel, at a cost.
func _land(v: Vector3) -> Vector3:
	var flat := Vector3(v.x, 0.0, v.z)
	if flat.length() > 2.0 and heading.dot(flat.normalized()) < -0.17:
		heading = flat.normalized()
		v *= 0.7
	return v


## v slowed by dv (m/s), stopping at rest.
func _slow(v: Vector3, dv: float) -> Vector3:
	var spd := v.length()
	return Vector3.ZERO if dv >= spd else v - v / spd * dv


func _drag(v: Vector3, dt: float) -> Vector3:
	var k := 0.5 * RHO * (CDA_TUCK if tuck else CDA_UP) / MASS
	return v - v * minf(k * v.length() * dt, 1.0)



func _pose(delta: float) -> void:
	var n := ground_normal if on_snow else Vector3.UP
	_up = _up.lerp(n, 1.0 - exp(-delta * 12.0)).normalized()
	var fwd := (heading - _up * heading.dot(_up)).normalized()
	var lean := steer * clampf(velocity.length() / 12.0, 0.0, 1.0) * 0.45 if on_snow else 0.0
	_lean = lerpf(_lean, lean, 1.0 - exp(-delta * 8.0))
	_visual.global_basis = Basis.looking_at(fwd, _up * cos(_lean) + fwd.cross(_up) * sin(_lean))
	var crouch := 1.0 if (tuck and velocity.length() > SKATE_MAX) or charge > 0.0 else 0.0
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
