extends Camera3D
## Third-person chase camera that follows the rider from behind and above, leads slightly along the
## direction of travel, pulls forward to avoid geometry, and widens its field of view with speed.
##
## Camera occlusion is tested by sweeping a sphere of radius CLEAR_M from the rider's head so the
## near clip plane never intersects a wall. If the straight-behind view is blocked closer than
## `closest` (for example, when stopped with a wall directly behind the rider), the camera searches
## alternate angles in LOOK_ROUND (overhead first, then to the sides) and picks the first fully clear
## vantage point or the one that reaches furthest. Once shifted out of position, it stays in
## look-around mode until the straight-behind path is fully clear again, preventing rapid oscillation
## on steep slopes.

## Height in metres above the rider's origin (soles) used as the camera sweep anchor.
const HEAD_M := 1.6
## Collision sphere radius in metres kept clear around the camera eye.
## At the 0.05 m near plane and maximum 84 degree FOV, the near-plane corners reach 0.105 m on 16:9
## displays and 0.126 m on 2560x1080 ultrawide displays, leaving at least 0.024 m of margin.
const CLEAR_M := 0.15
## Candidate [yaw_deg, pitch_up_deg] offsets tried in order when the straight-behind view is blocked.
## Overhead angles come first to preserve forward sightlines, followed by side angles.
const LOOK_ROUND := [[0.0, 30.0], [0.0, 60.0], [45.0, 0.0], [-45.0, 0.0], [90.0, 0.0], [-90.0, 0.0],
		[45.0, 30.0], [-45.0, 30.0], [90.0, 30.0], [-90.0, 30.0]]

## The rider body this camera tracks.
var rider: CharacterBody3D
## Nominal horizontal follow distance behind the rider in metres.
@export var distance := 6.0
## Nominal camera height above the rider's origin in metres.
@export var height := 2.3
## Minimum acceptable clearance in metres before searching LOOK_ROUND angles.
## Set to roughly half the 6.04 m open-ground eye distance so a standing figure stays under half the
## frame height at the slow-speed field of view.
@export var closest := 3.0
## Exponential smoothing time constant in seconds for camera position lag.
@export var lag := 0.12
## Base vertical field of view in degrees at rest.
@export var fov_slow := 70.0
## Additional vertical field of view in degrees per m/s of speed (clamped at 40 m/s).
@export var fov_per_ms := 0.35

var _dir := Vector3.FORWARD
var _ball: SphereShape3D
var _round := false  # true while looking around an obstacle until the rear path is fully clear


func _init() -> void:
	_ball = SphereShape3D.new()
	_ball.radius = CLEAR_M


## Immediately moves and aims the camera at its target follow position without smoothing.
## Call after respawning the rider or starting a new run.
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
	# Snap rather than slerping through the rider when travel direction reverses.
	if want.dot(_dir) > -0.9:
		_dir = _dir.lerp(want, 1.0 - exp(-delta * 4.0)).normalized()
	else:
		_dir = want
	var spot := _wanted()
	var head := rider.global_position + Vector3.UP * HEAD_M
	# Sweep the eased eye from the head as well. If easing cuts behind an obstacle or swings too
	# close to the rider, jump directly to the clear target spot.
	var at := _reach(head, global_position.lerp(spot, 1.0 - exp(-delta / lag)))
	if head.distance_to(at) < minf(closest, head.distance_to(spot)) or not _clear(head, at):
		at = spot
	global_position = at
	_aim()
	fov = lerpf(fov, fov_slow + clampf(rider.velocity.length(), 0.0, 40.0) * fov_per_ms, 1.0 - exp(-delta * 2.0))


# Computes the desired camera eye position, falling back through LOOK_ROUND angles when the rear
# sightline is obstructed closer than `closest`. Hysteresis holds look-around mode until the rear
# sightline is clear all the way out to avoid rapid toggling on steep pitches.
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


# Returns the furthest unobstructed point along the sphere sweep from `head` toward `to`.
func _reach(head: Vector3, to: Vector3) -> Vector3:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _ball
	q.transform = Transform3D(Basis(), head)
	q.motion = to - head
	q.collision_mask = 1
	return head + (to - head) * get_world_3d().direct_space_state.cast_motion(q)[0]


# Verifies that the line between `head` and `eye` is unobstructed and nothing overlaps within CLEAR_M
# of `eye`. When the sweep starts clear at `head`, cast_motion already guarantees clearance. When the
# head starts overlapping geometry (such as a low ceiling), Jolt's cast_motion ignores that overlap,
# so a fallback ray and overlap check validate `eye` directly. The overlap check cannot run
# unconditionally because a sphere resting against a steep snow slope behind the rider counts as
# touching.
func _clear(head: Vector3, eye: Vector3) -> bool:
	if not _touches(head):
		return true
	var space := get_world_3d().direct_space_state
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, head, 1)).is_empty() and not _touches(eye)


# Returns true if any world geometry collides within CLEAR_M of `at`.
func _touches(at: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _ball
	q.transform = Transform3D(Basis(), at)
	q.collision_mask = 1
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


# Aims 3 m ahead of the rider when viewing from within 60 degrees of straight behind, tapering the
# lead distance down to zero at 90 degrees so the rider stays framed during side views and reversals.
func _aim() -> void:
	var to_rider := (rider.global_position - global_position) * Vector3(1.0, 0.0, 1.0)
	var ahead := clampf(2.0 * to_rider.normalized().dot(_dir), 0.0, 1.0) if to_rider.length() > 0.1 else 1.0
	var at := rider.global_position + Vector3.UP * 1.2 + _dir * 3.0 * ahead
	if global_position.distance_to(at) > 0.1:
		look_at(at, Vector3.UP)
