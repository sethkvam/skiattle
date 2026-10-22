extends Camera3D
## Follows the rider from behind and above, looking a little ahead along the way it is going,
## and pulls in front of anything between it and the rider. Widens a little with speed.

var rider: CharacterBody3D
@export var distance := 6.0
@export var height := 2.3
@export var lag := 0.12      # s to close most of the gap to where it wants to be
@export var fov_slow := 70.0
@export var fov_per_ms := 0.35
var _dir := Vector3.FORWARD


## Jump straight to the follow position (after a respawn or a new run).
func snap() -> void:
	_dir = rider.heading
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
	global_position = global_position.lerp(_wanted(), 1.0 - exp(-delta / lag))
	_aim()
	fov = lerpf(fov, fov_slow + clampf(rider.velocity.length(), 0.0, 40.0) * fov_per_ms, 1.0 - exp(-delta * 2.0))


func _wanted() -> Vector3:
	var head := rider.global_position + Vector3.UP * 1.6
	var want := rider.global_position - _dir * distance + Vector3.UP * height
	var q := PhysicsRayQueryParameters3D.create(head, want, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return want if hit.is_empty() else hit.position + (head - hit.position).normalized() * 0.4


func _aim() -> void:
	var at := rider.global_position + Vector3.UP * 1.2 + _dir * 3.0
	if global_position.distance_to(at) > 0.1:
		look_at(at, Vector3.UP)
