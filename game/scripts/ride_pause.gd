extends RefCounted
const ControlsPage = preload("res://scripts/controls_page.gd")
const PauseMenu = preload("res://scripts/pause_menu.gd")
## The ride side of the pause and controls pages (P4). PauseMenu owns its views; the ride still owns states, holds
## and time scale. Calls and signal connections keep the order they had in ride.gd.

var ride
var panel: Control


func _init(the_ride) -> void:
	ride = the_ride


## Esc or Start: a run under way pauses, and so does a free-ride, with the map closed. After a run it is
## back to the runs, with the question first in an event not yet over, which that forfeits. From the free
## camera, to what it left and on from there. A format whose time can't be held (a multiplayer heat) only asks the
## question until it is over, its time running on.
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


## The panel, whose way out names where it goes: an event ridden into at its gate goes back to the free-ride.
func open(only_ask := false) -> void:
	if ride.free_ride_mode.lapse != 1:
		ride.free_ride_mode.set_lapse(1)
	panel.back_label = "Back to the free-ride" if ride.hub_return else "Back to the runs"
	panel.holds = ride.mode == null or ride.mode.holds_time()
	panel.ask_text = "" if panel.holds else "Leave the heat?\nYou are out of it, and back in the lobby; the others ride on."
	panel.open(ride.active_event.get("name", ""), only_ask)


## The pause's way out: back to the free-ride an event was ridden into from, or to the runs.
func leave() -> void:
	if ride.hub_return:
		ride.free_ride_mode.back_to_hub()
	else:
		ride.show_menu()


## The pause's Restart: the run again, or what the mode says (ride_mode.gd's restart(): a biathlon and a survival start
## again from the top, another event rides its stage again, and a free-ride starts again from where it started).
func restart() -> void:
	if ride.mode:
		ride.mode.restart()
	else:
		ride.start_run(ride.course)


## The pause panel and the controls page, and the picker's button to the page. The page goes back to
## whichever opened it.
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


## The panel's view (pause_menu.gd): its pause hold while it holds the tree (the panel, the question, the controls page),
## and the time scale, which is the project's while it shows anything.
func _on_view(view: PauseMenu.View) -> void:
	ride.hold_rider(ride.Hold.PAUSE, panel.holds and not view in [PauseMenu.View.HIDDEN, PauseMenu.View.FREE_CAM])
	ride.apply_time_scale()
