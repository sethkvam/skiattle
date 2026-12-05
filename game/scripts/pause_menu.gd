extends PanelContainer
## The pause (task P1), on the HUD's layer, which hud.gd keeps on PROCESS_MODE_ALWAYS. Esc or Start
## during a run holds the whole tree, so the rider, the others, the zombies and the clock stop where they
## are and take up from there, with nothing to put back: Resume, or Esc again. Restart, Controls and Back
## to the runs go to ride.gd by signal. Back to the runs asks once more in an event, which it forfeits.
## Tab opens the free camera: the tree runs again, since ride.gd's FREE holds the ride without it, and
## the same Tab comes back here.
##
## What the panel shows is one View (task I6), and _go() is the one way to each: it writes the panel's and its boxes'
## visibility and the tree's pause together, and says so (view_changed), for ride.gd's pause hold and time scale.
##   HIDDEN: nothing, the tree running.
##   MAIN: Paused, with Resume, Restart, Controls and the way out.
##   ASK: the question the way out asks in an event; Stay goes back to MAIN.
##   ASK_ONLY: the question alone, opened over a stage's result; Stay goes back to the result (HIDDEN).
##   CONTROLS: the controls page (scripts/controls_page.gd) in the panel's place, the tree still held.
##   FREE_CAM: the free camera, opened from MAIN: the tree runs, and Tab comes back to MAIN. The state FREE goes back to
##     is ride.gd's.
enum View { HIDDEN, MAIN, ASK, ASK_ONLY, CONTROLS, FREE_CAM }

signal restart      # the run again; in an event, the stage again; a free-ride from where it started
signal leave        # back to the runs, or to the free-ride an event was entered from
signal controls     # the controls page, in place of this panel
signal free_camera  # the tree is running again: ride.gd takes over with FREE
signal view_changed(view: View)

var view := View.HIDDEN
var back_label := "Back to the runs"  # the way out's name; an event entered from a free-ride goes back to that
var holds := true   # whether a view but HIDDEN and FREE_CAM holds the tree: not in a multiplayer heat (ride_mode.gd's holds_time())
var ask_text := ""  # the question in its place, "" for the event's
var _event := ""    # the event Back to the runs would end, "" on a timed run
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
	_event = event
	_go(View.ASK_ONLY if only_ask else View.MAIN)


## Resume: the tree runs on, at the time scale ride.gd works out for it.
func close() -> void:
	_go(View.HIDDEN)


## Back from the controls page, with focus where it left.
func back_from_controls() -> void:
	_go(View.MAIN, _controls)


## The one way to a view: the panel and its boxes shown as it has them, the tree held in all but HIDDEN and FREE_CAM,
## and the focus on the view's first button (focus over it on MAIN).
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
	elif event.is_action_pressed("ride_free") and view == View.MAIN:
		get_viewport().set_input_as_handled()
		_go(View.FREE_CAM)
		free_camera.emit()
