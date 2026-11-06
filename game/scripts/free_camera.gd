extends Camera3D
## Fly camera for inspecting the map: right mouse to look, WASD/QE to move,
## Shift for speed.

@export var speed := 40.0
var _yaw := 0.0
var _pitch := 0.0


func _ready() -> void:
	_yaw = rotation.y
	_pitch = rotation.x


## Parked (not processing), it takes no look either. Moved since its last look (ride.gd hands it the chase
## camera's view), it turns from where it now looks.
func _unhandled_input(event: InputEvent) -> void:
	if not is_processing():
		return
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		if not rotation.is_equal_approx(Vector3(_pitch, _yaw, 0.0)):
			_yaw = rotation.y
			_pitch = rotation.x
		_yaw -= event.relative.x * 0.003
		_pitch = clamp(_pitch - event.relative.y * 0.003, -1.5, 1.5)
		rotation = Vector3(_pitch, _yaw, 0)


func _process(delta: float) -> void:
	var dir := Vector3(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	var boost := 8.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0
	translate(dir * speed * boost * delta)
