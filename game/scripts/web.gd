extends RefCounted
## A web: a rope from the rider's hand to a building, held for as long as the key is. `rider.gd` asks
## for it in three small hooks and nothing here runs while the key has never been pressed, so every
## ride without a web is the ride it was. The autopilot never shoots.
##
##   - The shot (find()): in a cone CONE_DEG wide round the skis, raised by AIM_UP_DEG, within REACH and at
##     least ABOVE over the soles, the highest built thing no more than HIGHER_WITHIN_M further off than the
##     nearest. The nearest alone is low on its wall, so the arc runs into that wall under the anchor. Rays go
##     through the terrain and the streamed tree trunks and find only a StaticBody3D on layer 1. A miss does
##     nothing, and while the key stays down the shot is tried again every RETRY_S.
##   - The rope in the air (pull() and hold()): it takes the speed away from the anchor and nothing
##     else, so it is at right angles to the motion and does no work. The swing is a pendulum under
##     gravity and the rider's own air drag: ½v² + gh falls only by the drag. The rope only ever
##     shortens: flying towards the anchor it takes up its own slack at no cost, and so it comes taut
##     at the closest approach, where the speed along it is nought and there is nothing to lose. A shot
##     already moving away from the anchor is the one jerk: that frame the rope takes the speed along it.
##   - The rope on the snow (_tow()): it pulls at TOW_A along itself, and only the part of that along
##     the snow moves a skier, cos(the rope's angle to the snow). Past the anchor the rope comes taut
##     as in the air and lifts the rider off the snow into the swing. Standing higher than its anchor,
##     as on a roof it has swung onto, the rider has no use for the web and it lets go.
##   - The release: the key let go, the rider flies with its velocity and lands like any other air. A rope that lets go
##     with the key still down (standing over its anchor, within MIN_ROPE of it, on a wall or a rail, down or sunk)
##     leaves the key dead until it is let go: a player presses again, as for a trick key held across a start
##     (rider.gd's _gate_web()). Letting go also clears a miss's retry wait, so the next press shoots at once.
##
## The ranges, the tow's pull and the aim are game values (README, Web slinging).

const Self = preload("res://scripts/web.gd")

const REACH := 130.0        # m, the longest web: a game value, so a shot from the ground at 45° reaches Husky Stadium's roof, 90 m up
const CONE_DEG := 30.0      # the cone's full width
const AIM_UP_DEG := 30.0    # the cone's axis over the skis' heading: 15-45° up (README, the sweep)
const ABOVE := 10.0         # m the anchor stands over the soles, at least
const RAYS := 160           # in the cone: 2.2 m apart at 60 m and 4.8 m at REACH, so a thin tower or the Great Wheel is found near to
const HIGHER_WITHIN_M := 8.0  # m further than the nearest hit a higher one is taken from: a game value
const RETRY_S := 0.1        # s between tries while the key is held after a miss
const HAND := 1.0           # m over the soles the rope pulls at
const MIN_ROPE := 2.0       # m: closer to the anchor than this the rope lets go
const TOW_A := 6.0          # m/s² along the rope on the snow: climbs up to 36° (μ 0.035), and can't lift a body
const TOW_V := 7.0          # m/s along the snow, towards the anchor, it stops pulling at: under WALL_CRASH_V, so a tow can't crash it into its wall
const LIFT_V := 0.2         # m/s off the snow a taut rope leaves it at; less is a rider held at the rope's end
const TRAIL_V := 2.0        # m/s of travel in plan over which the skis follow the swing round ...
const TRAIL_RATE := 4.0     # ... at this many rad/s (rider.gd's AIR_TURN)
const SKIS_ROUND_RATE := 2.0  # rad/s a slow rider's skis come round to the rope on the snow

var anchor := Vector3.ZERO
var length := 0.0           # m, hand to anchor: it only ever shortens
var taut := false           # the rope held the rider this frame
var what := ""              # the name of what it is stuck to
var s := 0.0                # s on it
var top_v := 0.0            # m/s, the fastest on it
var _spd := 0.0             # m/s the rope has to keep through this frame's turn


func _init(at: Vector3, rope_m: float, name_of := "") -> void:
	anchor = at
	length = rope_m
	what = name_of


## Each frame the key is down or the rider is on a web, before anything moves: shoots, or lets go.
## In the air on a rope the skis take no steering, and follow the swing (_trail_skis()).
static func frame(r, dt: float) -> void:
	var stopped := _stopped(r)
	if r.rope:
		var by_itself: bool = stopped or _hand(r).distance_to(r.rope.anchor) < MIN_ROPE \
				or (r.is_on_floor() and r.rope.anchor.y < _hand(r).y)
		if by_itself or not r.web:
			r.rope.let_go(r)
			r.rope = null
			# Let go by anything but the key: a key still down shoots no more until it is let go (rider.gd's _gate_web()).
			r._web_dead = by_itself
	if r.rope:
		r.rope.s += dt
		if not r.is_on_floor():
			r.steer = 0.0
	elif r.web and not stopped and not r._web_dead:
		r.web_wait -= dt
		if r.web_wait <= 0.0:
			r.web_wait = RETRY_S
			var hit := find(r)
			if not hit.is_empty():
				r.rope = Self.new(hit.position, hit.position.distance_to(_hand(r)), r.collider_name(hit.collider))
				r.web_wait = 0.0


## Whether the rider can't be on a web: down, sunk, on a wall or on a rail (rider.gd's mode()). Changing over and skins
## clear the key before this is asked, so they let a rope go as the key does.
static func _stopped(r) -> bool:
	return r.mode() in [r.Mode.DOWN, r.Mode.SUNK, r.Mode.WALL, r.Mode.GRIND]


## The place a web would stick right now, or {}. Reads the world and changes nothing.
static func find(r) -> Dictionary:
	return pick(hits(r, 0, RAYS), _hand(r))


## Of the places rays found, the highest within HIGHER_WITHIN_M of the nearest, or {}.
static func pick(found: Array, from: Vector3) -> Dictionary:
	var nearest := INF
	for hit: Dictionary in found:
		nearest = minf(nearest, hit.position.distance_to(from))
	var best := {}
	for hit: Dictionary in found:
		if hit.position.distance_to(from) <= nearest + HIGHER_WITHIN_M and (best.is_empty() or hit.position.y > best.position.y):
			best = hit
	return best


## What rays first .. first + count of the cone find, so that a marker can spread them over several frames.
static func hits(r, first: int, count: int) -> Array:
	var from: Vector3 = _hand(r)
	var soles: float = r.global_position.y
	var up := deg_to_rad(AIM_UP_DEG)
	var axis: Vector3 = r.heading * cos(up) + Vector3.UP * sin(up)
	var side := axis.cross(Vector3.UP).normalized()
	var over := side.cross(axis)
	var space: PhysicsDirectSpaceState3D = r.get_world_3d().direct_space_state
	var found := []
	for i in range(first, first + count):
		var k := i % RAYS
		# A sunflower: even over the cap, each ray a golden angle round from the last.
		var off := acos(1.0 - (k + 0.5) / RAYS * (1.0 - cos(deg_to_rad(CONE_DEG * 0.5))))
		var round_it := k * 2.39996323
		var dir := axis * cos(off) + (side * cos(round_it) + over * sin(round_it)) * sin(off)
		var hit := _built(space, from, from + dir * REACH, r.get_rid())
		if not hit.is_empty() and hit.position.y - soles >= ABOVE:
			found.append(hit)
	return found


## The first built thing on the ray: it passes through the terrain and the trunks, which aren't bodies
## of their own in the scene tree, as it does through anything else with no StaticBody3D.
static func _built(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, rider_rid: RID) -> Dictionary:
	var skip: Array[RID] = [rider_rid]
	for i in 6:
		var q := PhysicsRayQueryParameters3D.create(from, to, 1, skip)
		var hit := space.intersect_ray(q)
		if hit.is_empty() or hit.collider is StaticBody3D:
			return hit
		skip.append(hit.rid)
	return {}


static func _hand(r) -> Vector3:
	return r.global_position + Vector3.UP * HAND


## The frame's forces, after the snow's or the air's: the velocity the rider moves with.
func pull(r, v: Vector3, dt: float) -> Vector3:
	var to: Vector3 = anchor - _hand(r)
	var d := to.length()
	var u := to / d
	length = minf(length, d)
	if r.on_snow:
		v = _tow(r, v, u, dt)
	else:
		_trail_skis(r, v, dt)
	var along := v.dot(u)
	taut = along < 0.0
	if taut:
		v -= u * along
		# Godot's snap and the snow would hold a rider the rope is lifting, as they would a jump's.
		if r.on_snow and v.dot(r.ground_normal) > LIFT_V:
			r._launched = true
	_spd = (v - u * maxf(v.dot(u), 0.0)).length()
	top_v = maxf(top_v, v.length())
	return v


## After the slide: back on the rope's length if the frame's straight line left it, the velocity
## turned with the rope. A turn keeps the speed, which is what doing no work means; after a slide
## that met something the speed is what the slide left, less what is along the rope. On the snow
## rider.gd then sets the velocity from the frame's own (_along_floor()), so there this only keeps the
## body to the rope's length: pull() has already taken the speed along it.
func hold(r) -> void:
	var out: Vector3 = _hand(r) - anchor
	var d := out.length()
	if d <= length:
		return
	var u := out / d
	r.move_and_collide(-u * (d - length))
	var v: Vector3 = r.velocity
	v -= u * v.dot(u)
	if r.get_slide_collision_count() == 0 and v.length() > 1e-4:
		v = v.normalized() * _spd
	r.velocity = v
	taut = true


## On the snow the rope pulls along itself, and the snow takes all of that but cos(its angle to the
## snow). A rider too slow to carve has its skis brought round to the pull; a fast one keeps its line,
## its edges take what crosses them, and it steers as ever.
func _tow(r, v: Vector3, u: Vector3, dt: float) -> Vector3:
	var n: Vector3 = r.ground_normal
	var way := u - n * u.dot(n)
	# By the speed along the snow and not along the rope, which steepens as a wall comes up: at the wall it
	# would be nothing, whatever the speed into the wall.
	if way.length() > 1e-3 and v.dot(way.normalized()) < TOW_V:
		v += way * TOW_A * dt
	if v.length() < r.profile.skate_max:
		_turn_skis(r, Vector3(way.x, 0.0, way.z), SKIS_ROUND_RATE * dt, false)
	return v


## On the rope the skis go the way the rider travels, nearer end first, unless it is spinning them:
## a swing can turn it further than a landing allows, and steering is no help up here.
func _trail_skis(r, v: Vector3, dt: float) -> void:
	var flat := Vector3(v.x, 0.0, v.z)
	if r.spin == 0.0 and flat.length() > TRAIL_V:
		_turn_skis(r, flat, TRAIL_RATE * dt, true)


func _turn_skis(r, to: Vector3, most: float, nearer_end: bool) -> void:
	if to.length() < 1e-3:
		return
	var way := to.normalized()
	if nearer_end and r.heading.dot(way) < 0.0:
		way = -way
	var angle: float = r.heading.signed_angle_to(way, Vector3.UP)
	r.heading = r.heading.rotated(Vector3.UP, clampf(angle, -most, most))


## The swing is over: the record of it, as for a wall ride or a grind.
func let_go(r) -> void:
	var swing := {"t": r.clock, "pos": r.global_position, "s": s, "length_m": length, "top_v": top_v,
			"v_out": r.velocity.length(), "anchor": anchor, "what": what}
	r.swings.append(swing)
	r.swung.emit(swing)


## What the player sees of it: the line to the anchor, and a dot on the place a shot would stick,
## spread over several frames so that looking costs less than shooting. Reads the rider, writes nothing.
class View extends Node3D:
	const SHOOTS_IN_S := 0.08  # s the line takes to reach the anchor; only the picture's
	const LOOK_RAYS := 20      # a frame, for the dot: the whole cone in 8 frames, 0.13 s
	const DOT_SIZE := 0.012    # of the distance to it, across

	var rider: CharacterBody3D
	var _line: MeshInstance3D
	var _dot: MeshInstance3D
	var _splat: MeshInstance3D
	var _look := 0
	var _found := []           # the places found so far in this sweep of the cone
	var _rope: RefCounted = null
	var _grown := 0.0

	func _ready() -> void:
		top_level = true
		var white := StandardMaterial3D.new()
		white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		white.albedo_color = Color(0.96, 0.97, 1.0)
		var cord := CylinderMesh.new()
		cord.top_radius = 0.035
		cord.bottom_radius = 0.035
		cord.height = 1.0
		cord.radial_segments = 6
		cord.rings = 1
		_line = _part(cord, white)
		var blob := SphereMesh.new()
		blob.radius = 0.5
		blob.height = 1.0
		blob.radial_segments = 8
		blob.rings = 4
		_splat = _part(blob, white)
		var aim := StandardMaterial3D.new()
		aim.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		aim.albedo_color = Color(1.0, 0.95, 0.4)
		aim.no_depth_test = true
		aim.render_priority = 1
		_dot = _part(blob, aim)

	func _part(mesh: Mesh, mat: Material) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		return mi

	func _physics_process(delta: float) -> void:
		var live: bool = rider != null and rider.visible and rider.is_physics_processing()
		var rope: RefCounted = rider.rope if live else null
		_show_rope(rope, delta)
		_show_aim(live and rope == null and rider.driver != null and rider.driver.get("shoots") == true
				and not Self._stopped(rider))

	func _show_rope(rope: RefCounted, delta: float) -> void:
		if rope != _rope:
			_rope = rope
			_grown = 0.0
		_line.visible = rope != null
		_splat.visible = rope != null and _grown >= 1.0
		if rope == null:
			return
		_grown = minf(_grown + delta / SHOOTS_IN_S, 1.0)
		var hand: Vector3 = rider.figure.hand_position(rider.figure.rope_hand)
		var span: Vector3 = (rope.anchor - hand) * _grown
		var along := span.normalized()
		var across := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
		_line.global_transform = Transform3D(Basis(across, span, across.cross(along)), hand + span * 0.5)
		_splat.global_position = rope.anchor

	func _show_aim(looking: bool) -> void:
		if not looking:
			_dot.visible = false
			_found = []
			_look = 0
			return
		_found.append_array(Self.hits(rider, _look, LOOK_RAYS))
		_look += LOOK_RAYS
		if _look >= RAYS:
			var from: Vector3 = Self._hand(rider)
			var best: Dictionary = Self.pick(_found, from)
			_dot.visible = not best.is_empty()
			if _dot.visible:
				_dot.global_position = best.position
				_dot.scale = Vector3.ONE * best.position.distance_to(from) * DOT_SIZE
			_found = []
			_look = 0
