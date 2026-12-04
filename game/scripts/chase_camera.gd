extends Camera3D
## Follows the rider from behind and above, looking a little ahead along the way it is going,
## and pulls in front of anything between it and the rider. Widens a little with speed.
##
## The way back to its spot is swept with a ball (CLEAR_M) rather than one ray, so that its near plane never stands in a
## wall. Where that leaves it nearer the rider's head than `closest`, as with the rider stopped with its back to a wall,
## it looks round: up over what is behind, then round to the sides, and takes the first spot clear all the way out, or
## else the one that gets furthest (task W2). It looks back behind once the way there is clear all the way out (task W3).

## m over the rider's origin (the soles) that it looks back from, and sweeps out from: about the figure's head.
const HEAD_M := 1.6
## m kept clear round the eye: its near plane (0.05 m away) reaches 0.105 m from it at its widest field of view (84°) on
## a 16:9 display and 0.126 m on a 2560 x 1080 one, so this leaves at least 0.024 m to spare.
const CLEAR_M := 0.15
## [° round the rider from straight behind, ° up from its usual angle], tried in order when the way back is blocked
## nearer than `closest`: rising keeps the view along the way it goes, so it comes first, and the sides after.
const LOOK_ROUND := [[0.0, 30.0], [0.0, 60.0], [45.0, 0.0], [-45.0, 0.0], [90.0, 0.0], [-90.0, 0.0],
		[45.0, 30.0], [-45.0, 30.0], [90.0, 30.0], [-90.0, 30.0]]

var rider: CharacterBody3D
@export var distance := 6.0
@export var height := 2.3
## m from the head under which it looks round for a clearer spot: half the 6.04 m it keeps on open ground, where at its
## slowest field of view (70°) a standing figure (1.8 m) still fills under half the frame's height.
@export var closest := 3.0
@export var lag := 0.12      # s to close most of the gap to where it wants to be
@export var fov_slow := 70.0
@export var fov_per_ms := 0.35
var _dir := Vector3.FORWARD
var _ball: SphereShape3D
var _round := false  # looking round since the way back fell under `closest`, until it is clear all the way out (_wanted)


## Jump straight to the follow position (after a respawn or a new run).
func snap() -> void:
	_dir = rider.heading
	_round = false
	global_position = _wanted()
	_aim()


func _physics_process(delta: float) -> void:
	if rider == null or not current:
		return
	var v := Vector3(rider.velocity.x, 0.0, rider.velocity.z)
	var want: Vector3 = v.normalized() if v.length() > 4.0 else rider.heading
	if want.dot(_dir) > -0.9:  # a reversal snaps round rather than swinging through the rider
		_dir = _dir.lerp(want, 1.0 - exp(-delta * 4.0)).normalized()
	else:
		_dir = want
	var spot := _wanted()
	var head := rider.global_position + Vector3.UP * HEAD_M
	# The eased eye pulls in front of anything on its way out from the head, as the spot does. When that leaves it nearer
	# the head than `closest` (the easing cut behind something the spot clears, or the spot swung round close by the
	# rider), it goes straight to the spot, which is clear.
	var at := _reach(head, global_position.lerp(spot, 1.0 - exp(-delta / lag)))
	if head.distance_to(at) < minf(closest, head.distance_to(spot)) or not _clear(head, at):
		at = spot
	global_position = at
	_aim()
	fov = lerpf(fov, fov_slow + clampf(rider.velocity.length(), 0.0, 40.0) * fov_per_ms, 1.0 - exp(-delta * 2.0))


## Where it would stand: its spot behind, as far out as the ball goes; or, when that is nearer the head than `closest`,
## the first of LOOK_ROUND clear all the way out, or else whichever reaches furthest, behind included. Once it looks
## round, it goes on looking round until the way back is clear all the way out. With `closest` as the only line, down a
## pitch near 30° the way back crossed it several times a second, and the camera swapped between behind and 30° higher
## 50 times in 75 s on Baker's Gabl's (task W3).
func _wanted() -> Vector3:
	var head := rider.global_position + Vector3.UP * HEAD_M
	var behind := Vector3(-_dir.x, 0.0, -_dir.z).normalized()
	var up := atan2(height - HEAD_M, distance)
	var length := Vector2(distance, height - HEAD_M).length()
	var best := _reach(head, head + _out(behind, 0.0, up) * length)
	var best_m := head.distance_to(best) if _clear(head, best) else 0.0
	if best_m >= (length - 0.01 if _round else closest):
		_round = false
		return best
	_round = true
	for t: Array in LOOK_ROUND:
		var at := _reach(head, head + _out(behind, t[0], up + deg_to_rad(t[1])) * length)
		var m := head.distance_to(at)
		if m > best_m and _clear(head, at):
			best = at
			best_m = m
			if m > length - 0.01:
				break
	return best


func _out(behind: Vector3, around_deg: float, up: float) -> Vector3:
	return behind.rotated(Vector3.UP, deg_to_rad(around_deg)) * cos(up) + Vector3.UP * sin(up)


## The furthest point towards `to` the ball reaches from the head.
func _reach(head: Vector3, to: Vector3) -> Vector3:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _ball_shape()
	q.transform = Transform3D(Basis(), head)
	q.motion = to - head
	q.collision_mask = 1
	return head + (to - head) * get_world_3d().direct_space_state.cast_motion(q)[0]


## Nothing between the eye and the head, and nothing within CLEAR_M of the eye, for an eye that `_reach()` swept the ball
## out to from the head. A sweep that starts clear has checked that on its way out. One that starts touching something
## passes through it (Jolt's cast_motion ignores what the ball touches where it starts, such as a ceiling over a crouched
## rider's head), so then a ray and an overlap test check the eye. The overlap test can't run every time: the ball rests
## against whatever stopped the sweep, such as the snow behind a rider going down a steep run, and counts as touching it
## (task W3).
func _clear(head: Vector3, eye: Vector3) -> bool:
	if not _touches(head):
		return true
	var space := get_world_3d().direct_space_state
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, head, 1)).is_empty() and not _touches(eye)


## Whether anything collides within CLEAR_M of `at`.
func _touches(at: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _ball_shape()
	q.transform = Transform3D(Basis(), at)
	q.collision_mask = 1
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _ball_shape() -> SphereShape3D:
	if _ball == null:
		_ball = SphereShape3D.new()
		_ball.radius = CLEAR_M
	return _ball


## Looks 3 m ahead of the rider along the way it goes while it stands within 60° of straight behind, as it does riding;
## further round, on a side it looked round to or still catching up after the way reversed, the look ahead shrinks to
## nothing at 90°, so that the rider stays in view (task W2: a point 3 m ahead seen from in front is at the camera's feet).
func _aim() -> void:
	var to_rider := (rider.global_position - global_position) * Vector3(1.0, 0.0, 1.0)
	var ahead := clampf(2.0 * to_rider.normalized().dot(_dir), 0.0, 1.0) if to_rider.length() > 0.1 else 1.0
	var at := rider.global_position + Vector3.UP * 1.2 + _dir * 3.0 * ahead
	if global_position.distance_to(at) > 0.1:
		look_at(at, Vector3.UP)
