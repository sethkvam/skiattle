extends RefCounted
## Web-slinging tether attached from the rider's hand to a building while the web key is held.
##
## `rider.gd` integrates with this class through `frame()`, `pull()`, and `hold()`. Nothing executes
## when the web key is not pressed and no rope is active, so non-web rides remain bit-for-bit
## unchanged. The autopilot never shoots webs.
##
## Mechanics overview:
##   - Targeting (`find()`): sweeps a `CONE_DEG` cone tilted `AIM_UP_DEG` above the skis' heading
##     out to `REACH` and at least `ABOVE` over the soles, selecting the highest `StaticBody3D` hit
##     within `HIGHER_WITHIN_M` of the nearest hit so arcs clear the wall below the anchor. Rays
##     ignore terrain and streamed tree trunks. Missed shots retry every `RETRY_S` while held.
##   - Airborne swing (`pull()` and `hold()`): removes only the velocity component directed away
##     from the anchor, acting perpendicular to motion so the rope performs no mechanical work and
##     behaves as a pendulum under gravity and air drag. The rope only ever shortens as slack is
##     taken up toward the anchor.
##   - On-snow tow (`_tow()`): applies `TOW_A` projected onto the snow plane up to `TOW_V`. Once
##     taut past the anchor, upward tension lifts the rider off the snow into a swing. Standing
##     higher than the anchor automatically releases the rope.
##   - Release: releasing the key launches the rider freely with current velocity. Automatic
##     releases (reaching `MIN_ROPE`, standing above the anchor, crashing, sinking, wall-riding, or
##     grinding) latch the key dead until released so the player must press again.

const Self = preload("res://scripts/web.gd")

## Maximum web shot length (m), tuned so a 45 deg ground shot reaches Husky Stadium's 90 m roof.
const REACH := 130.0
## Full angular diameter (deg) of the targeting ray cone.
const CONE_DEG := 30.0
## Upward elevation angle (deg) of the targeting cone axis above the skis' heading (15 to 45 deg sweep).
const AIM_UP_DEG := 30.0
## Minimum anchor elevation (m) above the rider's soles required for a valid web attachment.
const ABOVE := 10.0
## Number of sunflower-distributed rays cast across the targeting cone per full shot.
const RAYS := 160
## Distance window (m) beyond the nearest hit within which a higher anchor point is preferred.
const HIGHER_WITHIN_M := 8.0
## Delay (s) between automatic shot retries while the web key remains held after a miss.
const RETRY_S := 0.1
## Vertical height (m) of the rider's web hand above their soles.
const HAND := 1.0
## Minimum rope length (m) below which the rope automatically releases near its anchor.
const MIN_ROPE := 2.0
## Tow acceleration (m/s^2) along the rope while on snow, strong enough to climb up to 36 deg without lifting.
const TOW_A := 6.0
## Maximum on-snow tow speed (m/s) toward the anchor, capped below wall-crash speed.
const TOW_V := 7.0
## Normal velocity threshold (m/s) off the snow above which a taut rope unsticks floor snap into a swing.
const LIFT_V := 0.2
## Minimum horizontal speed (m/s) in the air before skis automatically align with swing travel direction.
const TRAIL_V := 2.0
## Maximum ski yaw rate (rad/s) when trailing the airborne swing direction.
const TRAIL_RATE := 4.0
## Maximum ski yaw rate (rad/s) turning a slow on-snow rider's skis toward the tow line.
const SKIS_ROUND_RATE := 2.0

## World-space attachment point of the active web rope.
var anchor := Vector3.ZERO
## Current maximum rope length (m) from hand to anchor. Monotonically shortens as slack disappears.
var length := 0.0
## True if the rope actively constrained the rider's motion during the current physics tick.
var taut := false
## Name of the building or static collider the web is attached to.
var what := ""
## Elapsed duration (s) of the current web swing.
var s := 0.0
## Peak rider speed (m/s) recorded during the current web swing.
var top_v := 0.0
var _spd := 0.0


## Creates an active web rope anchored at `at` with initial length `rope_m` on collider `name_of`.
func _init(at: Vector3, rope_m: float, name_of := "") -> void:
	anchor = at
	length = rope_m
	what = name_of


## Steps web attachment and release logic for rider `r` before movement each physics frame.
## Clears airborne steering while swinging and handles shot retries when the web key is held.
static func frame(r, dt: float) -> void:
	var stopped := _stopped(r)
	if r.rope:
		var by_itself: bool = stopped or _hand(r).distance_to(r.rope.anchor) < MIN_ROPE \
				or (r.is_on_floor() and r.rope.anchor.y < _hand(r).y)
		if by_itself or not r.web:
			r.rope.let_go(r)
			r.rope = null
			# Latch the key dead after an automatic release until the player releases and presses again.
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


## Returns true if rider `r` is in a state that forbids web attachment (down, sunk, wall-riding, or grinding).
static func _stopped(r) -> bool:
	return r.mode() in [r.Mode.DOWN, r.Mode.SUNK, r.Mode.WALL, r.Mode.GRIND]


## Runs a full targeting cone sweep for rider `r` and returns the chosen hit dictionary, or `{}` on a miss.
static func find(r) -> Dictionary:
	return pick(hits(r, 0, RAYS), _hand(r))


## Selects the highest hit in `found` within `HIGHER_WITHIN_M` of the nearest hit to `from`, or `{}` if empty.
static func pick(found: Array, from: Vector3) -> Dictionary:
	var nearest := INF
	for hit: Dictionary in found:
		nearest = minf(nearest, hit.position.distance_to(from))
	var best := {}
	for hit: Dictionary in found:
		if hit.position.distance_to(from) <= nearest + HIGHER_WITHIN_M and (best.is_empty() or hit.position.y > best.position.y):
			best = hit
	return best


## Casts `count` targeting rays starting at index `first` in the sunflower cone for rider `r`.
## Supports spreading targeting sweeps across multiple frames for the aim reticle.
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
		# Distribute rays evenly over the spherical cap using the golden angle.
		var off := acos(1.0 - (k + 0.5) / RAYS * (1.0 - cos(deg_to_rad(CONE_DEG * 0.5))))
		var round_it := k * 2.39996323
		var dir := axis * cos(off) + (side * cos(round_it) + over * sin(round_it)) * sin(off)
		var hit := _built(space, from, from + dir * REACH, r.get_rid())
		if not hit.is_empty() and hit.position.y - soles >= ABOVE:
			found.append(hit)
	return found


## Returns the first `StaticBody3D` hit along `[from, to]` on layer 1, skipping terrain and tree server bodies.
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


## Applies on-snow tow or airborne ski trailing and removes velocity moving away from `anchor`.
## Called after snow or air forces and before `move_and_slide()`. Returns the constrained velocity.
func pull(r, v: Vector3, dt: float) -> Vector3:
	var to: Vector3 = anchor - _hand(r)
	var d := to.length()
	var u := to / d
	length = minf(length, d)
	if r.on_snow:
		v = _tow(r, v, u, dt)
	elif r.spin == 0.0:
		# Align skis toward the horizontal swing velocity (nearest tip first) unless manually spinning.
		var flat := Vector3(v.x, 0.0, v.z)
		if flat.length() > TRAIL_V:
			_turn_skis(r, flat, TRAIL_RATE * dt, true)
	var along := v.dot(u)
	taut = along < 0.0
	if taut:
		v -= u * along
		# Detach from floor snap when taut upward tension lifts the rider off the snow.
		if r.on_snow and v.dot(r.ground_normal) > LIFT_V:
			r._launched = true
	_spd = (v - u * maxf(v.dot(u), 0.0)).length()
	top_v = maxf(top_v, v.length())
	return v


## Projects rider `r` back onto the rope sphere after `move_and_slide()` if linear motion exceeded `length`.
## Preserves tangential speed during unobstructed swings so the constraint performs no mechanical work.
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


## Applies the snow-projected tow pull along `u` up to `TOW_V` and aligns slow riders' skis toward the rope.
func _tow(r, v: Vector3, u: Vector3, dt: float) -> Vector3:
	var n: Vector3 = r.ground_normal
	var way := u - n * u.dot(n)
	# Cap by speed along the snow rather than along the rope so steepening angles near a wall still respect TOW_V.
	if way.length() > 1e-3 and v.dot(way.normalized()) < TOW_V:
		v += way * TOW_A * dt
	if v.length() < r.profile.skate_max:
		_turn_skis(r, Vector3(way.x, 0.0, way.z), SKIS_ROUND_RATE * dt, false)
	return v


func _turn_skis(r, to: Vector3, most: float, nearer_end: bool) -> void:
	if to.length() < 1e-3:
		return
	var way := to.normalized()
	if nearer_end and r.heading.dot(way) < 0.0:
		way = -way
	var angle: float = r.heading.signed_angle_to(way, Vector3.UP)
	r.heading = r.heading.rotated(Vector3.UP, clampf(angle, -most, most))


## Records the completed swing in `r.swings` and emits `r.swung`.
func let_go(r) -> void:
	var swing := {"t": r.clock, "pos": r.global_position, "s": s, "length_m": length, "top_v": top_v,
			"v_out": r.velocity.length(), "anchor": anchor, "what": what}
	r.swings.append(swing)
	r.swung.emit(swing)


## Visual renderer for the active web cord, anchor splat, and amortized aim reticle dot.
## Reads rider state each physics frame without modifying physics.
class View extends Node3D:
	## Visual shoot-out time (s) for the web cord to extend from hand to anchor.
	const SHOOTS_IN_S := 0.08
	## Targeting rays cast per physics frame for the aim reticle (full `RAYS` cone over 8 frames).
	const LOOK_RAYS := 20
	## Aim dot diameter as a fraction of distance from the rider's hand.
	const DOT_SIZE := 0.012

	## Rider whose active web and aim target are displayed.
	var rider: CharacterBody3D
	var _line: MeshInstance3D
	var _dot: MeshInstance3D
	var _splat: MeshInstance3D
	var _look := 0
	var _found := []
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
