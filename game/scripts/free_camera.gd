extends Camera3D
## Free-flying inspection camera controlled with right-mouse look, WASD/QE movement, and Shift boost.
##
## Ignores mouse look whenever processing is disabled (parked), and rotates directly from its current
## orientation so handing off the chase camera's transform works seamlessly.

## Base fly speed in metres per second before applying the Shift speed multiplier.
@export var speed := 40.0


func _unhandled_input(event: InputEvent) -> void:
	if not is_processing():
		return
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		rotation = Vector3(
			clampf(rotation.x - event.relative.y * 0.003, -1.5, 1.5),
			rotation.y - event.relative.x * 0.003,
			0.0)


func _process(delta: float) -> void:
	var dir := Vector3(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	var boost := 8.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0
	translate(dir * speed * boost * delta)
