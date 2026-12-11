extends RefCounted
## Ride input registration, player rider driver, and ride-level input routing.
##
## Registers the keyboard and gamepad `ride_` actions in `InputMap` once during
## ride setup, provides the `Keys` driver that reads live controls into a rider
## each physics frame, and routes global ride shortcuts (menu, free camera,
## checkpoint reset, skin changeover, autopilot, run number keys, and results
## advance).

## Pause menu script referenced for `PauseMenu.View`.
const PauseMenu = preload("res://scripts/pause_menu.gd")


## Player input driver that reads `InputMap` actions into a rider's control fields.
class Keys:
	## Enables the web target preview dot on the HUD (players see it, bots do not).
	var shoots := true

	## Copies the current frame's keyboard and gamepad controls onto rider `r`.
	func drive(r, _delta: float) -> void:
		r.steer = Input.get_axis("ride_left", "ride_right")
		r.tuck = Input.is_action_pressed("ride_tuck") or Input.is_action_pressed("ride_boost")
		r.brake = Input.is_action_pressed("ride_brake")
		r.jump = Input.is_action_pressed("ride_jump")
		r.spin = Input.get_axis("ride_spin_left", "ride_spin_right")
		r.flip = Input.get_axis("ride_flip_back", "ride_flip_front")
		r.grab = Input.is_action_pressed("ride_grab")
		r.wall_ride = Input.is_action_pressed("ride_wall")
		r.web = Input.is_action_pressed("ride_web")
		r.deck_flip = int(Input.is_action_pressed("ride_kickflip")) - int(Input.is_action_pressed("ride_heelflip"))
		r.deck_shove = 2 if Input.is_action_pressed("ride_shove_360") else int(Input.is_action_pressed("ride_shove"))


## Registers core riding, menu, camera, and free-ride `InputMap` actions if not already present.
static func add_actions() -> void:
	var keys := {"ride_left": [KEY_A, KEY_LEFT], "ride_right": [KEY_D, KEY_RIGHT], "ride_tuck": [KEY_W, KEY_UP],
			"ride_brake": [KEY_S, KEY_DOWN], "ride_jump": [KEY_SPACE], "ride_reset": [KEY_R],
			"ride_menu": [KEY_ESCAPE], "ride_free": [KEY_TAB], "ride_autopilot": [KEY_P], "ride_boost": [KEY_Q], "ride_map": [KEY_G], "ride_heli": [KEY_H], "ride_foot": [KEY_F]}
	var pad_buttons := {"ride_jump": JOY_BUTTON_A, "ride_reset": JOY_BUTTON_Y, "ride_menu": JOY_BUTTON_START,
			"ride_boost": JOY_BUTTON_DPAD_RIGHT, "ride_map": JOY_BUTTON_BACK, "ride_heli": JOY_BUTTON_DPAD_LEFT, "ride_foot": JOY_BUTTON_LEFT_STICK}
	var pad_axes := {"ride_left": [JOY_AXIS_LEFT_X, -1.0], "ride_right": [JOY_AXIS_LEFT_X, 1.0],
			"ride_tuck": [JOY_AXIS_TRIGGER_RIGHT, 1.0], "ride_brake": [JOY_AXIS_TRIGGER_LEFT, 1.0]}
	_register_actions(keys, pad_buttons, pad_axes)


## Registers air trick, wallride, web, snowskate deck, and touring skin `InputMap`
## actions if not already present.
static func add_trick_actions() -> void:
	var keys := {"ride_spin_left": KEY_J, "ride_spin_right": KEY_L, "ride_flip_front": KEY_I,
			"ride_flip_back": KEY_K, "ride_grab": KEY_SHIFT, "ride_wall": KEY_E, "ride_kickflip": KEY_U, "ride_heelflip": KEY_O,
			"ride_shove": KEY_M, "ride_shove_360": KEY_N, "ride_skins": KEY_T, "ride_web": KEY_C}
	var pad_axes := {"ride_spin_left": [JOY_AXIS_RIGHT_X, -1.0], "ride_spin_right": [JOY_AXIS_RIGHT_X, 1.0],
			"ride_flip_front": [JOY_AXIS_RIGHT_Y, -1.0], "ride_flip_back": [JOY_AXIS_RIGHT_Y, 1.0]}
	var pad_buttons := {"ride_grab": JOY_BUTTON_RIGHT_SHOULDER, "ride_kickflip": JOY_BUTTON_B, "ride_heelflip": JOY_BUTTON_X,
			"ride_shove": JOY_BUTTON_LEFT_SHOULDER, "ride_wall": JOY_BUTTON_LEFT_SHOULDER, "ride_shove_360": JOY_BUTTON_DPAD_UP,
			"ride_skins": JOY_BUTTON_DPAD_DOWN, "ride_web": JOY_BUTTON_RIGHT_STICK}
	_register_actions(keys, pad_buttons, pad_axes)


static func _register_actions(keys: Dictionary, pad_buttons: Dictionary, pad_axes: Dictionary) -> void:
	for action in keys:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, 0.2)
		var codes: Array = keys[action] if keys[action] is Array else [keys[action]]
		for code in codes:
			var e := InputEventKey.new()
			e.physical_keycode = code
			InputMap.action_add_event(action, e)
		if pad_buttons.has(action):
			var b := InputEventJoypadButton.new()
			b.button_index = pad_buttons[action]
			InputMap.action_add_event(action, b)
		if pad_axes.has(action):
			var m := InputEventJoypadMotion.new()
			m.axis = pad_axes[action][0]
			m.axis_value = pad_axes[action][1]
			InputMap.action_add_event(action, m)


## Dispatches an unhandled `InputEvent` for `ride` according to its current state
## and active ride mode.
static func handle(ride, event: InputEvent) -> void:
	if ride.state == ride.State.HELI:
		if ride.heli and event.is_action_pressed("ride_jump"):
			ride.heli.skip()
		return
	if ride.state == ride.State.MENU:
		var overlay = ride.free_ride_mode.overlay
		if overlay and overlay.picking:  # Map picker owns input so number keys cannot start a run underneath.
			return
		if event is InputEventKey and event.pressed and not event.echo:
			var i: int = 9 if event.physical_keycode == KEY_0 else event.physical_keycode - KEY_1  # Keys 1 through 9, then 0.
			if i >= 0 and i < mini(10, ride.courses.size()):
				ride.start_run(ride.courses[i])
		return
	if event.is_action_pressed("ride_menu"):
		ride.pause.menu_key()
	elif event.is_action_pressed("ride_free"):
		if ride.mode and not ride.mode.holds_time():  # Disallow free camera in real-time modes such as multiplayer heats.
			return
		ride.toggle_free()
		if ride.pause.panel.view == PauseMenu.View.FREE_CAM:  # Return to the pause panel when free camera was opened from it.
			ride.pause.open()
	elif ride.state == ride.State.FREE:
		return
	elif ride.mode and ride.mode.input(event):  # Mode-specific shortcuts such as free-ride map, heli, and walking.
		pass
	elif event.is_action_pressed("ride_reset") and ride.state == ride.State.RIDE:
		if ride.mode:
			ride.mode.reset()
		else:
			ride.respawn(ride.checkpoint)
	elif event.is_action_pressed("ride_skins") and ride.state == ride.State.RIDE:
		ride.change_over()
	elif event.is_action_pressed("ride_autopilot") and ride.state == ride.State.RIDE:
		ride.toggle_autopilot()
	elif event is InputEventKey and event.pressed and event.physical_keycode == KEY_ENTER and ride.state == ride.State.DONE:
		ride.next_run()
