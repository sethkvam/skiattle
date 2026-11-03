extends PanelContainer
## The pause (task P1), on the HUD's layer, which ride.gd keeps on PROCESS_MODE_ALWAYS. Esc or Start
## during a run holds the whole tree, so the rider, the others, the zombies and the clock stop where they
## are and take up from there, with nothing to put back: Resume, or Esc again. Restart, Controls and Back
## to the runs go to ride.gd by signal. Back to the runs asks once more in an event, which it forfeits.
## Tab opens the free camera: the tree runs again, since ride.gd's FREE holds the ride without it, and
## the same Tab comes back here.

signal restart      # the run again; in an event, the stage again; a free-ride from where it started
signal leave        # back to the runs, or to the free-ride an event was entered from
signal controls     # the controls page, in place of this panel
signal free_camera  # the tree is running again: ride.gd takes over with FREE

var held := false   # in the free camera, opened from here
var back_label := "Back to the runs"  # the way out's name; an event entered from a free-ride goes back to that
var _event := ""    # the event Back to the runs would end, "" on a timed run
var _only_ask := false  # opened on the question, over a stage's result: Stay goes back to it
var _scale := 1.0   # the time scale the ride stopped at, a survival's slow time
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
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)  # on the middle of the screen, growing out from it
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


## Holds the tree and shows the panel. event: the event being ridden, "" on a timed run or a free-ride. only_ask: straight
## to the question, for Esc over a stage's result, where only leaving is on offer.
func open(event: String, only_ask := false) -> void:
	if not held:
		_scale = Engine.time_scale
	held = false
	_event = event
	_only_ask = only_ask
	get_tree().paused = true
	visible = true
	if only_ask:
		_show_question()
	else:
		_show_main(_resume)


## Resume: the tree runs on, at the time scale it stopped at.
func close() -> void:
	visible = false
	get_tree().paused = false
	Engine.time_scale = _scale


## Back from the controls page, with focus where it left.
func back_from_controls() -> void:
	visible = true
	_controls.grab_focus()


func _show_main(focus: Button) -> void:
	_back.text = back_label
	_main.visible = true
	_ask.visible = false
	focus.grab_focus()


func _show_question() -> void:
	_question.text = "Leave %s?\nThe event ends here, and it starts again from the top." % _event
	_main.visible = false
	_ask.visible = true
	_stay.grab_focus()


func _pressed_restart() -> void:
	close()
	restart.emit()


func _pressed_controls() -> void:
	visible = false
	controls.emit()


func _pressed_back() -> void:
	if _event == "":
		_leave_now()
	else:
		_show_question()


func _pressed_stay() -> void:
	if _only_ask:
		close()
	else:
		_show_main(_back)


func _leave_now() -> void:
	close()
	leave.emit()


## In _input, ahead of the buttons: Tab is also the focus key (ui_focus_next), so it never reaches
## _unhandled_input while a button has the focus.
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ride_menu"):
		get_viewport().set_input_as_handled()
		if _ask.visible:
			_pressed_stay()
		else:
			close()
	elif event.is_action_pressed("ride_free") and _main.visible:
		get_viewport().set_input_as_handled()
		held = true
		visible = false
		get_tree().paused = false
		free_camera.emit()
