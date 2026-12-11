extends PanelContainer
## Multiplayer lobby overlay for hosting or joining a network cross heat.
##
## Opened from the run picker on maps that include the multiplayer course. Players
## choose a display name and unlocked rider profile, then host on a port or join a
## host by IP address and port. The roster lists all connected riders with the host
## first. Once two to six riders have joined, the host can start the heat across
## all connected machines. Leaving or returning to the run picker disconnects the
## current session so a session only exists in the lobby, during a heat, or on
## heat results.

## Owning ride controller that exposes `net`, `picker`, `profiles`, and `progression`.
var ride
## Text field for the local player's display name.
var name_edit: LineEdit
## Dropdown selector for unlocked rider profiles.
var rider_pick: OptionButton
## Text field for the host IP address or hostname when joining.
var address_edit: LineEdit
## Text field for the network port when hosting or joining.
var port_edit: LineEdit
## Button that starts hosting a multiplayer session.
var host_button: Button
## Button that connects to an existing host.
var join_button: Button
## Button that disconnects from the active session.
var leave_button: Button
## Host-only button that launches the heat once enough riders have joined.
var start_button: Button
## Button that leaves any active session and returns to the run picker.
var back_button: Button
## Label displaying connection progress, host addresses, or error messages.
var status_label: Label
## Label displaying the numbered roster of connected players.
var roster_label: Label
var _kinds: Array = []  # Profile kind identifiers matching the item order in rider_pick.


func _init(the_ride) -> void:
	ride = the_ride
	name = "Lobby"
	visible = false
	add_to_group("hud_pages")  # Tells HUD to hide its text layers while the lobby is visible.


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	custom_minimum_size = Vector2(640, 0)
	var box := VBoxContainer.new()
	add_child(box)
	_label(box, "Multiplayer: %s" % ride.net.net_event().get("name", "the cross"), 34)
	var about := _label(box, "Two to six riders, on a LAN or by IP address. Each rides on their own machine and sees the others as they "
			+ "were a tenth of a second ago; riders pass through each other. The host starts the heat.", 18)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_edit = _field(box, "Name", ride.net.my_name)
	name_edit.max_length = ride.net.NAME_MAX
	name_edit.text_changed.connect(func(_t: String) -> void: _rider_changed())
	var row := _row(box, "Rider")
	rider_pick = OptionButton.new()
	rider_pick.name = "RiderPick"
	rider_pick.add_theme_font_size_override("font_size", 22)
	rider_pick.item_selected.connect(func(_i: int) -> void: _rider_changed())
	row.add_child(rider_pick)
	address_edit = _field(box, "Address", "127.0.0.1")
	port_edit = _field(box, "Port", str(ride.net.PORT))
	var buttons := HBoxContainer.new()
	box.add_child(buttons)
	host_button = _button(buttons, "Host", "Host", _host)
	join_button = _button(buttons, "Join", "Join", _join)
	leave_button = _button(buttons, "Leave", "Leave", ride.net.leave)
	status_label = _label(box, "", 20)
	status_label.name = "Status"
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	roster_label = _label(box, "", 22)
	roster_label.name = "Roster"
	start_button = _button(box, "Start", "Start the heat", ride.net.start_heat)
	back_button = _button(box, "Back", "Back to the runs", _back)
	ride.net.changed.connect(refresh)


func _label(box: Container, text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	box.add_child(l)
	return l


func _row(box: Container, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	box.add_child(row)
	var l := _label(row, text, 22)
	l.custom_minimum_size.x = 120.0
	return row


func _field(box: Container, text: String, value: String) -> LineEdit:
	var e := LineEdit.new()
	e.name = text
	e.text = value
	e.add_theme_font_size_override("font_size", 22)
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row(box, text).add_child(e)
	return e


func _button(box: Container, id: String, text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.name = id
	b.text = text
	b.add_theme_font_size_override("font_size", 24)
	b.pressed.connect(on_press)
	box.add_child(b)
	return b


## Shows the lobby in place of the run picker, populated with all currently
## unlocked rider profiles and selecting the active profile.
func open() -> void:
	_kinds = []
	rider_pick.clear()
	for p in ride.profiles:
		if ride.progression == null or ride.progression.profile_open(p.kind):
			_kinds.append(p.kind)
			rider_pick.add_item(p.name)
	rider_pick.select(maxi(_kinds.find(ride.profile.kind), 0))
	visible = true
	ride.picker.page(true)
	refresh()
	(back_button if ride.net.in_session() else host_button).grab_focus.call_deferred()


## Hides the lobby and restores the run picker.
func close() -> void:
	visible = false
	ride.picker.page(false)


## Synchronizes button states, field editability, status text, and the player
## roster with the current network session state.
func refresh() -> void:
	if not is_inside_tree():
		return
	var net = ride.net
	var joined: bool = net.peer != null
	host_button.disabled = joined
	join_button.disabled = joined
	leave_button.disabled = not joined
	address_edit.editable = not joined
	port_edit.editable = not joined
	start_button.visible = net.is_host()
	start_button.disabled = not net.can_start()
	status_label.text = net.status
	var lines := []
	for i in net.roster.size():
		var r: Dictionary = net.roster[i]
		lines.append("%d  %s, %s%s%s" % [i + 1, r.name, _profile_name(r.kind), "  host" if r.id == 1 else "",
				"  (you)" if r.id == net.my_id() else ""])
	if net.is_host() and net.roster.size() < net.MIN_RIDERS:
		lines.append("Waiting for riders to join")
	roster_label.text = "\n".join(PackedStringArray(lines))


func _profile_name(kind: String) -> String:
	for p in ride.profiles:
		if p.kind == kind:
			return p.name
	return kind


## Applies the selected profile locally and pushes both name and profile to the session.
func _rider_changed() -> void:
	if not _kinds.is_empty():
		ride.pick_rider(_kinds[rider_pick.selected])
	ride.net.set_rider(name_edit.text, ride.profile.kind)


func _port() -> int:
	return int(port_edit.text) if port_edit.text.is_valid_int() and int(port_edit.text) > 0 else ride.net.PORT


func _host() -> void:
	_rider_changed()
	ride.net.host(_port())


func _join() -> void:
	_rider_changed()
	ride.net.join(address_edit.text.strip_edges(), _port())


## Leaves any active multiplayer session and returns focus to the run picker.
func _back() -> void:
	ride.net.leave()
	close()
	ride.picker.focus_first()


## Intercepts Esc/Start ahead of text fields and run picker shortcuts to leave the lobby.
func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ride_menu"):
		get_viewport().set_input_as_handled()
		_back()


## Consumes leftover keyboard and gamepad button events while open so run picker
## number keys cannot launch a run behind the lobby.
func _unhandled_input(event: InputEvent) -> void:
	if visible and (event is InputEventKey or event is InputEventJoypadButton):
		get_viewport().set_input_as_handled()
