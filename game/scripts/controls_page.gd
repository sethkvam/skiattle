extends PanelContainer
## The controls page (task P1), opened from the run picker and from the pause. Every action in the
## InputMap that starts with ride_ has a row, with the keys and the pad controls the InputMap holds for it
## at the moment the page opens, so the page can't drift from what the keys do; an action added later
## has a row before anyone names it here. NAMES only says what each action does, in the order to show them.
## Under the rows go the trick keys of the profile the rider is on (ride.gd's _trick_keys_text()).

signal closed

const NAMES := {
	"ride_left": "Steer left; lean on a rail; aim on a biathlon's mat",
	"ride_right": "Steer right; lean on a rail; aim on the mat",
	"ride_tuck": "Tuck, push when slow; aim up on the mat",
	"ride_brake": "Brake; aim down on the mat",
	"ride_jump": "Jump, held to charge; leave a rail; fire on the mat",
	"ride_spin_left": "In the air: spin left",
	"ride_spin_right": "In the air: spin right",
	"ride_flip_front": "In the air: flip forward",
	"ride_flip_back": "In the air: flip back",
	"ride_grab": "In the air: grab; hold the breath on the mat",
	"ride_wall": "Hold to ride a wall you meet",
	"ride_web": "Hold to shoot a web and stay on it; let go to fly off",
	"ride_boost": "Timed run or cross: hold to spend the boost meter",
	"ride_skins": "Skis or a splitboard, stopped: skins on or off",
	"ride_foot": "Free-ride, stopped: out of the bindings, or back in",
	"ride_map": "Free-ride: the map",
	"ride_heli": "Free-ride: phone a heli",
	"ride_kickflip": "Snowskate: kickflip",
	"ride_heelflip": "Snowskate: heelflip",
	"ride_shove": "Snowskate: pop shove-it",
	"ride_shove_360": "Snowskate: 360 shove-it",
	"ride_choice_1": "Survival: a level-up's first choice",
	"ride_choice_2": "Survival: a level-up's second choice",
	"ride_choice_3": "Survival: a level-up's third choice",
	"ride_reset": "Back to the last checkpoint",
	"ride_autopilot": "Autopilot on or off",
	"ride_bus": "Take the bus at a stop",
	"ride_free": "Free camera: right mouse looks, WASD/QE flies",
	"ride_menu": "Pause; on this page, back",
}
const PAD_BUTTONS := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "Back", JOY_BUTTON_GUIDE: "Guide", JOY_BUTTON_START: "Start",
	JOY_BUTTON_LEFT_STICK: "Left stick press", JOY_BUTTON_RIGHT_STICK: "Right stick press",
	JOY_BUTTON_LEFT_SHOULDER: "Left shoulder", JOY_BUTTON_RIGHT_SHOULDER: "Right shoulder",
	JOY_BUTTON_DPAD_UP: "D-pad up", JOY_BUTTON_DPAD_DOWN: "D-pad down",
	JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right",
}
## Each axis's names for its negative and positive ends. A trigger has only the positive.
const PAD_AXES := {
	JOY_AXIS_LEFT_X: ["Left stick left", "Left stick right"], JOY_AXIS_LEFT_Y: ["Left stick up", "Left stick down"],
	JOY_AXIS_RIGHT_X: ["Right stick left", "Right stick right"], JOY_AXIS_RIGHT_Y: ["Right stick up", "Right stick down"],
	JOY_AXIS_TRIGGER_LEFT: ["Left trigger", "Left trigger"], JOY_AXIS_TRIGGER_RIGHT: ["Right trigger", "Right trigger"],
}
const SCROLL_PX := 60

var _grid: GridContainer
var _scroll: ScrollContainer
var _tricks: Label
var _back: Button


func _ready() -> void:
	name = "ControlsPage"
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)  # on the middle of the screen, growing out from it
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	add_child(box)
	var title := Label.new()
	title.text = "Controls"
	title.add_theme_font_size_override("font_size", 34)
	box.add_child(title)
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(800, 800)
	box.add_child(_scroll)
	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(inner)
	_grid = GridContainer.new()
	_grid.name = "Rows"
	_grid.columns = 3
	_grid.add_theme_constant_override("h_separation", 24)
	inner.add_child(_grid)
	_tricks = Label.new()
	_tricks.name = "TrickKeys"
	_tricks.add_theme_font_size_override("font_size", 18)
	_tricks.autowrap_mode = TextServer.AUTOWRAP_WORD
	inner.add_child(_tricks)
	_back = Button.new()
	_back.name = "ControlsBack"
	_back.text = "Back (Esc)"
	_back.pressed.connect(close)
	box.add_child(_back)


## Shows the page, its rows read from the InputMap now.
func open(trick_keys: String) -> void:
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	for heading in ["Action", "Keys", "Pad"]:
		_add_cell("", heading, 20)
	for r in rows():
		_add_cell("Name_%s" % r.action, r.name, 18)
		_add_cell("Keys_%s" % r.action, ", ".join(r.keys), 18)
		_add_cell("Pad_%s" % r.action, ", ".join(r.pad), 18)
	_tricks.text = trick_keys
	_scroll.scroll_vertical = 0
	visible = true
	_back.grab_focus()


func close() -> void:
	visible = false
	closed.emit()


func _add_cell(id: String, text: String, size: int) -> void:
	var l := Label.new()
	if id != "":
		l.name = id
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	_grid.add_child(l)


## A row per ride_ action in the InputMap, those NAMES knows in its order and then the rest by name:
## {action, name, keys: PackedStringArray, pad: PackedStringArray}.
static func rows() -> Array:
	var named := []
	var unnamed := []
	for a in InputMap.get_actions():
		if String(a).begins_with("ride_"):
			(named if NAMES.has(String(a)) else unnamed).append(String(a))
	var order: Array = NAMES.keys()
	named.sort_custom(func(x, y): return order.find(x) < order.find(y))
	unnamed.sort()
	var out := []
	for a in named + unnamed:
		var keys := PackedStringArray()
		var pad := PackedStringArray()
		for e in InputMap.action_get_events(a):
			if e is InputEventKey:
				keys.append(key_name(e))
			elif e is InputEventJoypadButton or e is InputEventJoypadMotion:
				pad.append(pad_name(e))
		out.append({"action": a, "name": NAMES.get(a, a.trim_prefix("ride_").replace("_", " ").capitalize()),
				"keys": keys, "pad": pad})
	return out


static func key_name(e: InputEventKey) -> String:
	return OS.get_keycode_string(e.physical_keycode if e.physical_keycode != KEY_NONE else e.keycode)


static func pad_name(e: InputEvent) -> String:
	if e is InputEventJoypadButton:
		return PAD_BUTTONS.get(e.button_index, e.as_text())
	if PAD_AXES.has(e.axis):
		return PAD_AXES[e.axis][0 if e.axis_value < 0.0 else 1]
	return e.as_text()


## While open the keys are this page's, not the run picker's under it (1-9 would start a run): Esc or
## Start goes back, the up and down keys and the D-pad scroll.
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ride_menu"):
		close()
	elif event.is_action_pressed("ui_down", true):
		_scroll.scroll_vertical += SCROLL_PX
	elif event.is_action_pressed("ui_up", true):
		_scroll.scroll_vertical -= SCROLL_PX
	elif event.is_action("ui_accept"):
		return  # the Back button's
	elif not event is InputEventKey and not event is InputEventJoypadButton:
		return  # the mouse and the sticks still reach the page
	get_viewport().set_input_as_handled()
