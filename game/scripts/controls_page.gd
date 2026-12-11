extends PanelContainer
## Overlay panel listing all active ride input bindings and profile trick keys.
##
## Opened from the run picker or the pause menu. Every `ride_` action currently
## registered in `InputMap` is shown with its live keyboard and gamepad bindings,
## so newly added actions appear automatically even before they have a custom
## description in `NAMES`. Below the binding table, the panel displays the active
## rider profile's trick key summary without wrapping, widening to fit the longest
## line so a key is never separated from its action.
##
## The scrollable table sizes itself to a whole number of rows within the viewport
## so the bottom clip edge always lands cleanly between rows, and Up/Down scroll
## one row at a time. While visible, this panel joins the `hud_pages` group so
## the ride HUD hides its text layers underneath.

## Emitted when the controls page closes and returns control to its caller.
signal closed

## Plain-English descriptions for known `ride_` actions, in display order.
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
## Display labels for gamepad buttons, keyed by `JoyButton` enum values.
const PAD_BUTTONS := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "Back", JOY_BUTTON_GUIDE: "Guide", JOY_BUTTON_START: "Start",
	JOY_BUTTON_LEFT_STICK: "Left stick press", JOY_BUTTON_RIGHT_STICK: "Right stick press",
	JOY_BUTTON_LEFT_SHOULDER: "Left shoulder", JOY_BUTTON_RIGHT_SHOULDER: "Right shoulder",
	JOY_BUTTON_DPAD_UP: "D-pad up", JOY_BUTTON_DPAD_DOWN: "D-pad down",
	JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right",
}
## Display labels for gamepad axes as `[negative_label, positive_label]` pairs.
## Triggers only report positive values, so both slots share the same label.
const PAD_AXES := {
	JOY_AXIS_LEFT_X: ["Left stick left", "Left stick right"], JOY_AXIS_LEFT_Y: ["Left stick up", "Left stick down"],
	JOY_AXIS_RIGHT_X: ["Right stick left", "Right stick right"], JOY_AXIS_RIGHT_Y: ["Right stick up", "Right stick down"],
	JOY_AXIS_TRIGGER_LEFT: ["Left trigger", "Left trigger"], JOY_AXIS_TRIGGER_RIGHT: ["Right trigger", "Right trigger"],
}
## Vertical margin in pixels reserved above and below the panel.
const MARGIN := 48
## Footer hint displayed next to Back whenever more rows exist below the scroll fold.
const MORE := "More below: Down, the D-pad or the wheel"

var _grid: GridContainer
var _scroll: ScrollContainer
var _tricks: Label
var _back: Button
var _more: Label
var _pitch := 30  # Row height plus vertical gap in pixels, used as the step for Up/Down scrolling.


func _ready() -> void:
	name = "ControlsPage"
	visible = false
	add_to_group("hud_pages")  # Tells HUD to hide its text layers while this page is visible.
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)  # Centered on screen, growing outward from the middle.
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	add_child(box)
	var title := Label.new()
	title.text = "Controls"
	title.add_theme_font_size_override("font_size", 34)
	box.add_child(title)
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size.x = 800  # Height is computed dynamically by _fit().
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED  # Panel widens to fit the longest line instead.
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
	inner.add_child(_tricks)
	var foot := HBoxContainer.new()
	box.add_child(foot)
	_back = Button.new()
	_back.name = "ControlsBack"
	_back.text = "Back (Esc)"
	_back.pressed.connect(close)
	foot.add_child(_back)
	_more = Label.new()
	_more.name = "MoreBelow"
	_more.add_theme_font_size_override("font_size", 18)
	_more.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_more.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	foot.add_child(_more)
	var bar := _scroll.get_v_scroll_bar()
	bar.value_changed.connect(func(_v: float) -> void: _show_more())
	bar.changed.connect(_show_more)
	get_viewport().size_changed.connect(func() -> void:
		if visible:
			_fit())


## Rebuilds the binding table from the current `InputMap`, displays `trick_keys`
## underneath, fits the scroll height to the viewport, and shows the panel.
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
	_fit()
	_scroll.scroll_vertical = 0
	visible = true
	_back.grab_focus()


## Hides the panel and emits `closed`.
func close() -> void:
	visible = false
	closed.emit()


## Normalizes every grid row to the tallest cell's height and sets the scroll
## container's height so its bottom edge lands in the gap between rows (or fits
## the entire list and trick keys when the viewport has room).
func _fit() -> void:
	var cells := _grid.get_children()
	var row := 0.0
	for c: Control in cells:
		c.custom_minimum_size.y = 0.0
		row = maxf(row, c.get_combined_minimum_size().y)
	var row_h := ceili(row)
	for c: Control in cells:
		c.custom_minimum_size.y = row_h
	var gap := _grid.get_theme_constant("v_separation")
	_pitch = row_h + gap
	var n_rows := cells.size() / _grid.columns
	var whole := float(n_rows * _pitch - gap + _scroll.get_child(0).get_theme_constant("separation")) + _tricks.get_combined_minimum_size().y
	_scroll.custom_minimum_size.y = 0.0
	var screen := minf(get_viewport_rect().size.y, ProjectSettings.get_setting("display/window/size/viewport_height"))
	var room := screen - 2.0 * MARGIN - get_combined_minimum_size().y
	if whole <= room:
		_scroll.custom_minimum_size.y = whole
	else:
		var n := clampi(floori((room + gap / 2) / _pitch), 1, n_rows)
		_scroll.custom_minimum_size.y = n * _pitch - gap / 2


## Updates the footer scroll hint based on whether content remains below the fold.
func _show_more() -> void:
	var bar := _scroll.get_v_scroll_bar()
	_more.text = MORE if bar.value < bar.max_value - bar.page - 1.0 else ""


func _add_cell(id: String, text: String, size: int) -> void:
	var l := Label.new()
	if id != "":
		l.name = id
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	_grid.add_child(l)


## Returns one row dictionary per `ride_` action in `InputMap`, ordered by `NAMES`
## first and alphabetically for any unlisted actions:
## `{action: String, name: String, keys: PackedStringArray, pad: PackedStringArray}`.
static func rows() -> Array:
	var ordered: Array = []
	for a in NAMES:
		if InputMap.has_action(a):
			ordered.append(a)
	var unnamed: Array = []
	for a in InputMap.get_actions():
		var action := String(a)
		if action.begins_with("ride_") and not NAMES.has(action):
			unnamed.append(action)
	unnamed.sort()
	var out := []
	for a in ordered + unnamed:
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


## Returns the human-readable key label for a keyboard `InputEventKey`, preferring
## its physical keycode when set.
static func key_name(e: InputEventKey) -> String:
	return OS.get_keycode_string(e.physical_keycode if e.physical_keycode != KEY_NONE else e.keycode)


## Returns the human-readable gamepad label for a button or axis `InputEvent`.
static func pad_name(e: InputEvent) -> String:
	if e is InputEventJoypadButton:
		return PAD_BUTTONS.get(e.button_index, e.as_text())
	if PAD_AXES.has(e.axis):
		return PAD_AXES[e.axis][0 if e.axis_value < 0.0 else 1]
	return e.as_text()


## Captures keyboard and gamepad button input while visible so shortcuts cannot
## leak through to the run picker underneath. Esc/Start closes the page, and
## Up/Down or the D-pad scroll one full row at a time.
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ride_menu"):
		close()
	elif event.is_action_pressed("ui_down", true):
		_scroll.scroll_vertical = (_scroll.scroll_vertical / _pitch + 1) * _pitch
	elif event.is_action_pressed("ui_up", true):
		_scroll.scroll_vertical = maxi(0, ((_scroll.scroll_vertical + _pitch - 1) / _pitch - 1) * _pitch)
	elif event.is_action("ui_accept"):
		return  # Let the focused Back button handle accept.
	elif not event is InputEventKey and not event is InputEventJoypadButton:
		return  # Allow mouse and analog stick input to reach the scroll container.
	get_viewport().set_input_as_handled()
