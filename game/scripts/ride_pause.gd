extends RefCounted
## Bridge between the ride controller, `PauseMenu`, and `ControlsPage`.
##
## `PauseMenu` owns its visual states and scene-tree pause flag, while this helper
## decides when Esc/Start pauses, asks for confirmation, or leaves, configures
## context-sensitive labels and prompts, and updates rider pause holds and time
## scale when the pause view changes.

## Controls overlay script instantiated on the HUD.
const ControlsPage = preload("res://scripts/controls_page.gd")
## Pause panel script instantiated on the HUD.
const PauseMenu = preload("res://scripts/pause_menu.gd")

## Owning ride controller.
var ride
## `PauseMenu` panel instance added to the ride HUD in `build()`.
var panel: Control


func _init(the_ride) -> void:
	ride = the_ride


## Handles Esc/Start during a ride. Exits free camera if active, closes the
## free-ride map, opens the pause panel during play, opens the forfeit prompt
## during real-time heats or mid-event results, or exits directly when finished.
func menu_key() -> void:
	if ride.state == ride.State.FREE:
		ride.toggle_free()
	ride.free_ride_mode.hide_map()
	if ride.mode and not ride.mode.holds_time() and ride.result_state != ride.Result.OVER:
		open(true)
	elif ride.state != ride.State.DONE or ride.result_state == ride.Result.WAITING:
		open()
	elif ride.active_event.is_empty() or ride.result_state == ride.Result.OVER:
		leave()
	else:
		open(true)


## Configures exit wording and pause hold behavior for the current mode, resets
## any free-ride time lapse, and opens the pause panel.
func open(only_ask := false) -> void:
	if ride.free_ride_mode.lapse != 1:
		ride.free_ride_mode.set_lapse(1)
	panel.back_label = "Back to the free-ride" if ride.hub_return else "Back to the runs"
	panel.holds = ride.mode == null or ride.mode.holds_time()
	panel.ask_text = "" if panel.holds else "Leave the heat?\nYou are out of it, and back in the lobby; the others ride on."
	panel.open(ride.active_event.get("name", ""), only_ask)


## Leaves the current run or event, returning to the free-ride hub when entered
## from a free-ride gate or otherwise returning to the run picker menu.
func leave() -> void:
	if ride.hub_return:
		ride.free_ride_mode.back_to_hub()
	else:
		ride.show_menu()


## Restarts the current run or delegates to the active ride mode's `restart()`.
func restart() -> void:
	if ride.mode:
		ride.mode.restart()
	else:
		ride.start_run(ride.course)


## Instantiates `ControlsPage` and `PauseMenu` under the HUD, adds the Controls
## button to the run picker, and connects all navigation and state signals.
func build() -> void:
	var page := ControlsPage.new()
	ride.hud.add_child(page)
	panel = PauseMenu.new()
	ride.hud.add_child(panel)
	panel.restart.connect(restart)
	panel.leave.connect(leave)
	panel.free_camera.connect(ride.toggle_free)
	panel.controls.connect(func() -> void: page.open(ride.hud.trick_keys_text()))
	panel.view_changed.connect(_on_view)
	var b: Button = ride.picker.add_controls(page)
	page.closed.connect(func() -> void:
		if ride.state == ride.State.MENU:
			ride.picker.page(false)
			b.grab_focus()
		else:
			panel.back_from_controls())


## Synchronizes the rider's pause hold and the engine time scale after a view change.
func _on_view(view: PauseMenu.View) -> void:
	ride.hold_rider(ride.Hold.PAUSE, panel.holds and not view in [PauseMenu.View.HIDDEN, PauseMenu.View.FREE_CAM])
	ride.apply_time_scale()
