extends Camera3D
## Third-person chase camera that follows the rider from behind and above, leads slightly along the
## direction of travel, pulls forward to avoid geometry, and widens its field of view with speed.
##
## Three things a rider does move it off that place, each eased (task U9): a fast tuck brings it low, close and wide,
## a long air sends it back and up, and a hard landing dips it once. It only reads the rider. On foot, on skins, on a
## rail, a wall or a web, and down after a crash, it keeps its usual place.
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
## At the 0.05 m near plane and FOV_MAX, 90 degrees, the near-plane corners reach 0.114 m on 16:9
## displays and 0.138 m on 2560x1080 ultrawide displays, leaving at least 0.012 m of margin.
const CLEAR_M := 0.15
## Candidate [yaw_deg, pitch_up_deg] offsets tried in order when the straight-behind view is blocked.
## Overhead angles come first to preserve forward sightlines, followed by side angles.
const LOOK_ROUND := [[0.0, 30.0], [0.0, 60.0], [45.0, 0.0], [-45.0, 0.0], [90.0, 0.0], [-90.0, 0.0],
		[45.0, 30.0], [-45.0, 30.0], [90.0, 30.0], [-90.0, 30.0]]
## Widest vertical field of view in degrees, whatever the speed and the tuck ask for. CLEAR_M is sized for it.
const FOV_MAX := 90.0
## Seconds off the snow before it counts as an air, so a curb or a bump leaves the camera as it was.
const AIR_WAIT_S := 0.1
## Seconds between the points a flight is checked at for the ground it comes down on, and the longest flight followed.
const FLIGHT_STEP_S := 0.1
const FLIGHT_MAX_S := 2.0
## The rider's states, and the landing its dip starts from.
const Rider = preload("res://scripts/rider.gd")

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

@export_group("Fast tuck")
## Speeds in m/s at which a tuck begins to bring the camera in and at which it is all the way in (32 and 79 km/h).
@export var tuck_from := 9.0
@export var tuck_full := 22.0
## Follow distance and height over the soles in metres, all the way in.
@export var tuck_distance := 4.6
@export var tuck_height := 1.7
## Share of the slope the rider goes down that the camera's way back is tilted up by, all the way in. At 0 the snow behind
## a rider on a steep pitch pushes the low camera into looking round; at 1 it stands as high over the hill as on the flat.
@export var tuck_follow := 0.5
## Position lag in seconds, all the way in. The camera trails by about this times the speed, so at 25 m/s the usual lag
## alone puts it 2.8 m further back.
@export var tuck_lag := 0.06
## Degrees of vertical field of view a tuck adds, all the way in.
@export var tuck_fov := 8.0
## Seconds it takes to get about two thirds of the way in or out.
@export var tuck_ease := 0.6

@export_group("Air")
## Flight times in seconds, takeoff to touchdown, from which the camera pulls back and at which it pulls all the way.
## A tapped jump on the flat flies 0.6 s and a fully charged one 1.4 s.
@export var air_from := 0.7
@export var air_full := 1.2
## Follow distance and height over the soles in metres, pulled all the way back.
@export var air_distance := 8.5
@export var air_height := 3.2
## Seconds to get about two thirds of the way out, and back in after the landing.
@export var air_ease_out := 0.3
@export var air_ease_in := 0.5

@export_group("Landing")
## Metres the camera and its aim dip after a landing just past Rider.EFH_CLEAN, and after one at Rider.EFH_CRASH or over.
@export var dip_least := 0.25
@export var dip_most := 0.5
## Seconds from the landing to the bottom of the dip; it is back within a tenth of the way at five times this.
@export var dip_s := 0.1

var _dir := Vector3.FORWARD
var _ball: SphereShape3D
var _round := false  # true while looking around an obstacle until the rear path is fully clear
var _tuck := 0.0     # how far in for a tuck, 0 to 1, eased, and where it is going
var _tuck_to := 0.0
var _air := 0.0      # how far back for an air, the same
var _air_to := 0.0
var _pitch := 0.0    # the slope the rider goes down (rad), eased: a tuck's camera stands low over that, not over the level
var _aloft := 0.0    # s this air has lasted
var _dip_t := INF    # s since the last hard landing, and how far it dips (m)
var _dip_m := 0.0
var _landed_t := -1.0  # rider.clock at the last landing looked at


func _init() -> void:
	_ball = SphereShape3D.new()
	_ball.radius = CLEAR_M


## Immediately moves and aims the camera at its target follow position without smoothing.
## Call after respawning the rider or starting a new run.
func snap() -> void:
	_dir = rider.heading
	_round = false
	_tuck = 0.0
	_tuck_to = 0.0
	_air = 0.0
	_air_to = 0.0
	_pitch = 0.0
	_aloft = 0.0
	_dip_t = INF
	_landed_t = -1.0  # the rider's clock starts again with each ride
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
	_read_rider(delta)
	var spot := _dipped(_wanted())
	var head := rider.global_position + Vector3.UP * HEAD_M
	# Sweep the eased eye from the head as well. If easing cuts behind an obstacle or swings too
	# close to the rider, jump directly to the clear target spot.
	var at := _reach(head, global_position.lerp(spot, 1.0 - exp(-delta / lerpf(lag, tuck_lag, _tuck))))
	if head.distance_to(at) < minf(closest, head.distance_to(spot)) or not _clear(head, at):
		at = spot
	global_position = at
	_aim()
	var wide := fov_slow + clampf(rider.velocity.length(), 0.0, 40.0) * fov_per_ms + tuck_fov * _tuck
	fov = lerpf(fov, minf(wide, FOV_MAX), 1.0 - exp(-delta * 2.0))


# Works out from the rider's state where the tuck and the air are going, and eases both towards it. The walker, whom the
# camera follows on foot, has no such states.
func _read_rider(delta: float) -> void:
	var r := rider as Rider
	var mode: int = r.mode() if r else -1
	if mode == Rider.Mode.AIR:
		var was := _aloft
		_aloft += delta
		if was < AIR_WAIT_S and _aloft >= AIR_WAIT_S:  # once an air; until then both keep going where they were
			_air_to = smoothstep(air_from, air_full, _aloft + _flight_left())
			_tuck_to *= 1.0 - _air_to  # a hop leaves the tuck in
	else:
		_aloft = 0.0
		_air_to = 0.0
		_tuck_to = smoothstep(tuck_from, tuck_full, r.velocity.length()) if mode == Rider.Mode.SNOW and r.tuck else 0.0
	_tuck = lerpf(_tuck, _tuck_to, 1.0 - exp(-delta / tuck_ease))
	_air = lerpf(_air, _air_to, 1.0 - exp(-delta / (air_ease_out if _air_to > _air else air_ease_in)))
	var v := rider.velocity
	var down := atan2(-v.y, Vector2(v.x, v.z).length()) if mode == Rider.Mode.SNOW and v.length() > 4.0 else _pitch
	_pitch = lerpf(_pitch, maxf(down, 0.0), 1.0 - exp(-delta / tuck_ease))
	_dip_t += delta
	if r and not r.landings.is_empty() and r.landings[-1].t != _landed_t:
		var l: Dictionary = r.landings[-1]
		_landed_t = l.t
		if l.efh > Rider.EFH_CLEAN and r.clock - l.t < 0.1:  # not one from before the camera was switched on
			_dip_t = 0.0
			_dip_m = lerpf(dip_least, dip_most, clampf(inverse_lerp(Rider.EFH_CLEAN, Rider.EFH_CRASH, l.efh), 0.0, 1.0))


# Seconds until the rider's flight meets something, by rays along its fall without drag, or FLIGHT_MAX_S.
func _flight_left() -> float:
	var space := get_world_3d().direct_space_state
	var from := rider.global_position + Vector3.UP * 0.1
	var t := 0.0
	while t < FLIGHT_MAX_S:
		t += FLIGHT_STEP_S
		var to := rider.global_position + rider.velocity * t + Vector3.DOWN * 0.5 * Rider.G * t * t
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1, [rider.get_rid()])).is_empty():
			return t
		from = to
	return FLIGHT_MAX_S


# How far the camera is asked to be down in a hard landing's dip, in metres: one smooth way down and up.
func _dip() -> float:
	return _dip_m * _dip_t / dip_s * exp(1.0 - _dip_t / dip_s) if _dip_t < dip_s * 10.0 else 0.0


# `spot` with the dip taken off its height, short of the snow and never closer to the head than _wanted() allows, so a dip
# can't start a look round.
func _dipped(spot: Vector3) -> Vector3:
	var down := _dip()
	if down < 0.001:
		return spot
	var head := rider.global_position + Vector3.UP * HEAD_M
	var at := _reach(head, spot + Vector3.DOWN * down)
	return at if head.distance_to(at) >= minf(closest, head.distance_to(spot)) and _clear(head, at) else spot


# How far back and how far over the head the camera stands now, straight behind the rider (m).
func _arm() -> Vector2:
	var back := lerpf(lerpf(distance, tuck_distance, _tuck), air_distance, _air)
	var up := lerpf(lerpf(height, tuck_height, _tuck), air_height, _air) - HEAD_M
	return Vector2(back, up).rotated(_pitch * tuck_follow * _tuck * (1.0 - _air))


# Computes the desired camera eye position, falling back through LOOK_ROUND angles when the rear
# sightline is obstructed closer than `closest`. Hysteresis holds look-around mode until the rear
# sightline is clear all the way out to avoid rapid toggling on steep pitches.
func _wanted() -> Vector3:
	var head := rider.global_position + Vector3.UP * HEAD_M
	var behind := Vector3(-_dir.x, 0.0, -_dir.z).normalized()
	var arm := _arm()
	var best := _reach(head, head + behind * arm.x + Vector3.UP * arm.y)
	var best_m := head.distance_to(best) if _clear(head, best) else 0.0
	# Looking round, and coming back from it, goes by the usual place whatever the tuck and the air ask for.
	var up := atan2(height - HEAD_M, distance)
	var length := Vector2(distance, height - HEAD_M).length()
	if best_m >= closest and (not _round or _open_to(head, head + _out(behind, 0.0, up) * length)):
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


# Returns true if the sphere sweep from `head` gets all the way to `to`.
func _open_to(head: Vector3, to: Vector3) -> bool:
	var at := _reach(head, to)
	return at.distance_to(to) < 0.01 and _clear(head, at)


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
# lead distance down to zero at 90 degrees so the rider stays framed during side views and reversals. A hard landing's dip
# lowers the aim as well: on a steep pitch the snow behind the rider can leave the eye no room to drop.
func _aim() -> void:
	var to_rider := (rider.global_position - global_position) * Vector3(1.0, 0.0, 1.0)
	var ahead := clampf(2.0 * to_rider.normalized().dot(_dir), 0.0, 1.0) if to_rider.length() > 0.1 else 1.0
	var at := rider.global_position + Vector3.UP * (1.2 - _dip()) + _dir * 3.0 * ahead
	if global_position.distance_to(at) > 0.1:
		look_at(at, Vector3.UP)
