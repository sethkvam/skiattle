extends PanelContainer
## In-ride pause menu overlay living on the HUD's `PROCESS_MODE_ALWAYS` layer.
##
## Manages the pause panel's views (`View`), scene-tree pause state, and
## confirmation flow for forfeiting an active event. All transitions pass through
## `_go()`, which updates panel visibility, child container visibility, tree pause,
## button focus, and emits `view_changed` so the ride controller can synchronize
## rider holds and time scale.

## Active presentation state of the pause menu.
enum View {
	## Panel hidden and scene tree running.
	HIDDEN,
	## Main pause screen with Resume, Restart, Controls, and leave buttons.
	MAIN,
	## Event-forfeit confirmation opened from `MAIN`. Staying returns to `MAIN`.
	ASK,
	## Standalone forfeit confirmation opened over a stage result. Staying returns to `HIDDEN`.
	ASK_ONLY,
	## Controls overlay shown in place of the pause panel while keeping the tree paused.
	CONTROLS,
	## Free camera opened from `MAIN`. Tree runs unpaused and Tab returns to `MAIN`.
	FREE_CAM,
}

## Emitted when the player chooses Restart.
signal restart
## Emitted when the player leaves the run, free-ride, or confirms forfeiting an event.
signal leave
## Emitted when the player opens the controls page from the pause menu.
signal controls
## Emitted when the player switches from `MAIN` into the free camera.
signal free_camera
## Emitted after every transition to a new `View`.
signal view_changed(view: View)

## Current pause menu view.
var view := View.HIDDEN
## Text shown on the exit button (for example "Back to the runs" or "Back to the free-ride").
var back_label := "Back to the runs"
## Whether paused views freeze the scene tree. False during real-time multiplayer heats.
var holds := true
## Custom confirmation prompt for `ASK` and `ASK_ONLY`. When empty, a default event-forfeit message is used.
var ask_text := ""
var _event := ""    # Active event name that leaving would forfeit, or empty on standalone runs.
var _main: VBoxContainer
var _ask: VBoxContainer
var _question: Label
var _resume: Button
var _controls: Button
var _back: Button
var _stay: Button


func _ready() -> void:
	name = "Pause"
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)  # Centered on screen, growing outward from the middle.
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	custom_minimum_size = Vector2(520, 0)
	_main = VBoxContainer.new()
	_main.name = "Main"
	add_child(_main)
	_add_label(_main, "Paused", 34)
	_resume = _add_button(_main, "Resume", "Resume", close)
	_add_button(_main, "Restart", "Restart", _pressed_restart)
	_controls = _add_button(_main, "Controls", "Controls", _pressed_controls)
	_back = _add_button(_main, "Back", "Back to the runs", _pressed_back)
	_add_label(_main, "Esc: resume   Tab: free camera", 16)
	_ask = VBoxContainer.new()
	_ask.name = "Ask"
	add_child(_ask)
	_question = _add_label(_ask, "", 26)
	_question.autowrap_mode = TextServer.AUTOWRAP_WORD
	_stay = _add_button(_ask, "Stay", "Stay in the event", _pressed_stay)
	_add_button(_ask, "Forfeit", "Leave the event", _leave_now)


func _add_label(box: VBoxContainer, text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	box.add_child(l)
	return l


func _add_button(box: VBoxContainer, id: String, text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.name = id
	b.text = text
	b.add_theme_font_size_override("font_size", 26)
	b.pressed.connect(on_press)
	box.add_child(b)
	return b


## Opens the pause panel for `event` (empty string on timed runs or free-rides).
## When `only_ask` is true, jumps straight to the forfeit confirmation view.
func open(event: String, only_ask := false) -> void:
	_event = event
	_go(View.ASK_ONLY if only_ask else View.MAIN)


## Closes the pause panel and resumes the scene tree.
func close() -> void:
	_go(View.HIDDEN)


## Returns from the controls overlay to `MAIN`, restoring focus to the Controls button.
func back_from_controls() -> void:
	_go(View.MAIN, _controls)


## Single transition point between pause views. Updates panel visibility, scene-tree
## pause state, focus, and emits `view_changed`.
func _go(to: View, focus: Button = null) -> void:
	view = to
	visible = to in [View.MAIN, View.ASK, View.ASK_ONLY]
	get_tree().paused = holds and not to in [View.HIDDEN, View.FREE_CAM]
	_main.visible = to == View.MAIN
	_ask.visible = to in [View.ASK, View.ASK_ONLY]
	if to == View.MAIN:
		_back.text = back_label
		(focus if focus else _resume).grab_focus()
	elif _ask.visible:
		_question.text = ask_text if ask_text != "" else "Leave %s?\nThe event ends here, and it starts again from the top." % _event
		_stay.grab_focus()
	view_changed.emit(to)


func _pressed_restart() -> void:
	close()
	restart.emit()


func _pressed_controls() -> void:
	_go(View.CONTROLS)
	controls.emit()


func _pressed_back() -> void:
	if _event == "":
		_leave_now()
	else:
		_go(View.ASK)


func _pressed_stay() -> void:
	if view == View.ASK_ONLY:
		close()
	else:
		_go(View.MAIN, _back)


func _leave_now() -> void:
	close()
	leave.emit()


## Intercepts menu and free-camera keys before focused UI buttons consume Tab
## for focus traversal (`ui_focus_next`).
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ride_menu"):
		get_viewport().set_input_as_handled()
		if _ask.visible:
			_pressed_stay()
		else:
			close()
	elif event.is_action_pressed("ride_free") and view == View.MAIN:
		get_viewport().set_input_as_handled()
		_go(View.FREE_CAM)
		free_camera.emit()
