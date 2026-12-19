extends Node
## In-game notes to an agent: an autoload ("DevChat") for development only.
##
## F1 (or the ` key) takes a picture of the frame on screen, holds the game still and opens a window over it: the
## picture, which the mouse draws on, the notes so far with the agents' replies, and a box to write in. Send to Claude
## (Enter) or Send to Codex starts an agent on the note in a T3 thread of its own, and the ride goes on.
##
## Each note is a folder under `inbox` with the picture and where the game was (`game_state()`). The signed request that
## starts the agent holds only the note's id and the branch the game runs from; the agent reads the rest from the folder
## with `tools/game_chat.py`, and what it replies comes up in the corner of the screen. docs/GAME_NOTES.md has the
## agent's side.
##
## It frees itself in an exported game, so players never have it.

const WholeFile = preload("res://scripts/whole_file.gd")

const ACTION := "dev_note"
## F1 sits behind fn on a Mac laptop, and ` doesn't.
const KEYS := [KEY_F1, KEY_QUOTELEFT]
## Who a note can go to: the name in `<inbox>/launchers.json`, and on the button. Enter sends to the first.
const LAUNCHERS := {"claude": "Claude", "codex": "Codex"}
## The wait for a launcher to take a note. T3's relay answers in about a second.
const SEND_S := 15.0
## How often the game looks for replies, once the window has been opened.
const POLL_MS := 1000
## Notes the window lists, newest last.
const LOG_NOTES := 12
## A 1920 x 1080 PNG held the ride up for half a second as it was sent.
const JPG_QUALITY := 0.95
const MARK_RGB := Color(1.0, 0.16, 0.1)

## Where notes go: `game_chat/` in the repository's .git folder, which every worktree's agent can reach. Empty until the
## window is built.
var inbox := ""
## Returns the frame on screen. A test gives its own, since a headless run draws nothing.
var shoot: Callable = func() -> Image: return get_viewport().get_texture().get_image()
## The window, null until it first opens. Being a Window, it takes every key while it is up, so a typed letter
## neither steers nor reaches the pause menu and the map, which read keys before the GUI does.
var window: Window

var _shot: Shot
var _log: RichTextLabel
var _status: Label
var _edit: TextEdit
var _http: HTTPRequest
var _send_buttons: Array[Button] = []
var _toast: PanelContainer
var _toast_text: Label
var _toast_until := 0
var _state := {}           # game_state() as it was when the picture was taken
var _kept := false         # true while a picture taken in a live heat waits for its note
var _id := ""              # the folder this picture's note is in, once written. It goes out again under the same id
var _sending := {}         # {id, to} while a launcher's answer is awaited
var _git := {}             # {branch, commit} the game runs from
var _paused_here := false  # true when opening the window paused the tree, so closing it lets the ride go on
var _closed_frame := -1    # the frame close() ran in, so the F1 that closed the window doesn't open it again
var _since := Time.get_datetime_string_from_system()
var _next_poll := 0
var _replies_bytes := 0    # length of the replies file when last read
var _replies_seen := 0     # replies already shown


## The picture, with the marks drawn on it kept in the picture's own pixels.
class Shot extends Control:
	var image: Image
	var strokes: Array = []  # each an Array of Vector2
	var _texture: ImageTexture

	func show_image(i: Image) -> void:
		image = i if i and not i.is_empty() else null
		_texture = ImageTexture.create_from_image(image) if image else null
		strokes.clear()
		queue_redraw()

	func undo() -> void:
		strokes.pop_back()
		queue_redraw()

	## Where the picture is drawn: as large as fits, in the middle.
	func fit() -> Rect2:
		var px := Vector2(image.get_size())
		var drawn := px * minf(size.x / px.x, size.y / px.y)
		return Rect2((size - drawn) / 2.0, drawn)

	## The line's width in picture pixels: 6 on a 1920-wide frame.
	func line_px() -> int:
		return maxi(4, image.get_width() / 320)

	## A copy of the picture with the marks on it, or null if there are none.
	func marked() -> Image:
		if image == null or strokes.is_empty():
			return null
		var out: Image = image.duplicate()
		var w := line_px()
		for stroke: Array in strokes:
			for i in stroke.size():
				var from: Vector2 = stroke[maxi(i - 1, 0)]
				var steps := maxi(1, ceili(from.distance_to(stroke[i]) * 2.0 / w))
				for j in steps + 1:
					var p := from.lerp(stroke[i], float(j) / steps)
					out.fill_rect(Rect2i(Vector2i(p) - Vector2i.ONE * (w / 2), Vector2i.ONE * w), MARK_RGB)
		return out

	func _gui_input(event: InputEvent) -> void:
		if image == null or not event is InputEventMouse:
			return
		var r := fit()
		var p: Vector2 = (event.position - r.position) * image.get_width() / r.size.x
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			strokes.append([p])
		elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT and not strokes.is_empty():
			strokes[-1].append(p)
		else:
			return
		queue_redraw()

	func _draw() -> void:
		if image == null:
			return
		var r := fit()
		draw_texture_rect(_texture, r, false)
		var k := r.size.x / image.get_width()
		for stroke: Array in strokes:
			var line := PackedVector2Array()
			for p: Vector2 in stroke:
				line.append(r.position + p * k)
			if line.size() > 1:
				draw_polyline(line, MARK_RGB, line_px() * k)
			else:
				draw_circle(line[0], line_px() * k, MARK_RGB)


func _ready() -> void:
	if not OS.has_feature("editor"):  # an exported game, debug or release
		queue_free()
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	InputMap.add_action(ACTION)
	for key in KEYS:
		var e := InputEventKey.new()
		e.physical_keycode = key
		InputMap.action_add_event(ACTION, e)


# The key is polled, since the map, the pages and the bus screen each swallow key events while they are up.
func _process(_delta: float) -> void:
	if Input.is_action_just_pressed(ACTION) and Engine.get_process_frames() != _closed_frame:
		open()
	if window == null:
		return
	var now := Time.get_ticks_msec()
	_toast.visible = now < _toast_until
	if now >= _next_poll:
		_next_poll = now + POLL_MS
		_poll()


func is_open() -> bool:
	return window != null and window.visible


## Takes the picture, pauses the game and opens the window. A multiplayer heat can't be held, so there it only keeps the
## picture, and the next press after the heat opens the window on it. A note that hasn't gone out yet keeps its picture.
func open() -> void:
	if is_open():
		return
	if window == null:
		_build()
	var ride := _ride()
	var live: bool = ride != null and ride.mode != null and not ride.mode.holds_time()
	if live or not (_kept or (_id != "" and _edit.text.strip_edges() != "")):
		_shot.show_image(shoot.call())
		_state = game_state()
		_id = ""
		_status.text = "The agent starts in a T3 thread and a worktree of its own."
	_kept = live
	if live:
		toast("Picture kept. The heat goes on: press F1 after it to write the note.", 4.0)
		return
	_paused_here = not get_tree().paused
	get_tree().paused = true
	_fit_window()
	_fill_log()
	window.show()
	window.grab_focus()
	_edit.grab_focus()


## Closes the window and lets the game go on, unless it was paused before. What was written stays for next time.
func close() -> void:
	if not is_open():
		return
	window.hide()
	_closed_frame = Engine.get_process_frames()
	if _paused_here:
		get_tree().paused = false


## Writes the note and asks a launcher (a key of LAUNCHERS) to start an agent on it. The window closes once the launcher
## has taken it; until then it keeps the note, to send again. Does nothing without any text.
func send(to: String) -> void:
	var text := _edit.text.strip_edges()
	if text == "" or not _sending.is_empty():
		return
	if not _write(text):
		_status.text = "The note could not be written to %s" % inbox
		return
	var known = WholeFile.read_json(inbox.path_join("launchers.json"))
	var launcher: Dictionary = known.get(to, {}) if known is Dictionary else {}
	if not launcher.has_all(["url", "secret"]):
		_status.text = "%s has no launcher on this computer yet: docs/GAME_NOTES.md sets one up. The note is kept." % LAUNCHERS[to]
		return
	var body := JSON.stringify({"id": _id, "base": _git.branch if _git.branch != "HEAD" else _git.commit})
	var digest := Crypto.new().hmac_digest(HashingContext.HASH_SHA256, launcher.secret.to_utf8_buffer(), body.to_utf8_buffer())
	var headers := ["Content-Type: application/json", "X-Skiattle-Signature: sha256=" + digest.hex_encode()]
	if _http.request(launcher.url, headers, HTTPClient.METHOD_POST, body) != OK:
		_status.text = "%s's launcher has an address that doesn't work. The note is kept." % LAUNCHERS[to]
		return
	_sending = {"id": _id, "to": to}
	_status.text = "Sending to %s…" % LAUNCHERS[to]
	_hold_note(true)


func _on_answer(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	var to: String = LAUNCHERS[_sending.to]
	var id: String = _sending.id
	_sending = {}
	_hold_note(false)
	if result != HTTPRequest.RESULT_SUCCESS or code < 200 or code > 299:
		var why := "it answered %d" % code if result == HTTPRequest.RESULT_SUCCESS else \
				"no answer in %d s" % SEND_S if result == HTTPRequest.RESULT_TIMEOUT else "no connection, error %d" % result
		_status.text = "The note didn't reach %s: %s. It is kept, so send it again." % [to, why]
		if not is_open():
			toast(_status.text, 8.0)
		return
	WholeFile.write(inbox.path_join(id).path_join("sent"), to)
	if id == _id:
		_id = ""
		_edit.text = ""
	close()
	toast("Sent to %s. Its thread opens in T3." % to, 4.0)


# While a launcher is asked, the note stays as it was sent.
func _hold_note(on: bool) -> void:
	_edit.editable = not on
	for button in _send_buttons:
		button.disabled = on


## Shows `text` in the bottom right corner for `seconds`.
func toast(text: String, seconds: float) -> void:
	_toast_text.text = text
	_toast_until = Time.get_ticks_msec() + int(seconds * 1000.0)
	_toast.visible = true


## Where the game is, for an agent to find the place again: the map, the settings, the camera as `tools/capture.gd` takes
## one (eye, target and horizontal field of view), and the ride and its rider when there are any.
func game_state() -> Dictionary:
	var view := get_viewport().get_visible_rect().size
	var out := {"checkout": _root(), "branch": _git.get("branch", ""), "commit": _git.get("commit", ""), "playing_since": _since,
			"paused": get_tree().paused, "fps": Engine.get_frames_per_second(),
			"window": [get_tree().root.size.x, get_tree().root.size.y]}
	var maps := get_node_or_null("/root/Maps")
	if maps:
		out.map = maps.current
	var settings := get_node_or_null("/root/Settings")
	if settings:
		out.preset = settings.matching_preset(settings.values)
		out.settings = settings.values
	var cam := get_viewport().get_camera_3d()
	if cam:
		out.view = {"eye": _xyz(cam.global_position), "target": _xyz(cam.global_position - cam.global_basis.z * 10.0),
				"hfov": snappedf(rad_to_deg(2.0 * atan(tan(deg_to_rad(cam.fov) / 2.0) * view.x / view.y)), 0.01)}
	var ride := _ride()
	if ride == null:
		return out
	out.state = ride.State.find_key(ride.state)
	out.course = ride.course.name if ride.course else ""
	out.event = ride.active_event.get("id", "")
	out.stage = ride.stage
	out.course_m = snappedf(ride.s, 0.1)
	out.checkpoint_m = ride.checkpoint
	out.clock_s = snappedf(ride.clock, 0.01)
	out.respawns = ride.respawns
	out.trick_run = ride.trick_run
	out.autopilot = ride.autopilot != null
	out.on_foot = ride.on_foot
	var who: CharacterBody3D = ride.walker if ride.on_foot else ride.rider
	if who and ride.rider.profile:
		out.rider = {"kind": ride.rider.profile.kind, "at": _xyz(who.global_position), "velocity": _xyz(who.velocity),
				"heading": _xyz(ride.rider.heading), "on_skins": ride.rider.on_skins()}
	return out


func _xyz(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]


func _ride() -> Node:
	var scene := get_tree().current_scene
	return scene.get_node_or_null("Ride") if scene else null


# The checkout the game runs from.
func _root() -> String:
	return ProjectSettings.globalize_path("res://").path_join("..").simplify_path()


# Finds the repository's .git folder, which a worktree shares with the main checkout, and the branch (19 ms).
func _find_git() -> void:
	var out := []
	var ask := ["-C", _root(), "rev-parse", "--path-format=absolute", "--git-common-dir", "HEAD", "--abbrev-ref", "HEAD"]
	var lines: PackedStringArray = out[0].split("\n", false) if OS.execute("git", ask, out) == 0 else PackedStringArray()
	_git = {"commit": lines[1], "branch": lines[2]} if lines.size() == 3 else {"commit": "", "branch": ""}
	if inbox == "":
		inbox = lines[0].path_join("game_chat") if lines.size() == 3 else _root().path_join(".work/game_chat")


# note.json goes last and whole, since the agent's side takes a folder that has one as a finished note.
func _write(text: String) -> bool:
	var at := Time.get_datetime_string_from_system()
	if _id == "":
		var stamp := at.replace("-", "").replace(":", "").replace("T", "-")
		var id := stamp
		var n := 1
		while DirAccess.dir_exists_absolute(inbox.path_join(id)):
			n += 1
			id = "%s-%d" % [stamp, n]
		if DirAccess.make_dir_recursive_absolute(inbox.path_join(id)) != OK:
			return false
		_id = id
	var dir := inbox.path_join(_id)
	if _shot.image and _shot.image.save_jpg(dir.path_join("shot.jpg"), JPG_QUALITY) != OK:
		return false
	var marked := _shot.marked()
	if marked and marked.save_jpg(dir.path_join("marked.jpg"), JPG_QUALITY) != OK:
		return false
	if marked == null and FileAccess.file_exists(dir.path_join("marked.jpg")):
		DirAccess.remove_absolute(dir.path_join("marked.jpg"))  # undone since the last try
	return WholeFile.write(dir.path_join("note.json"), JSON.stringify({"id": _id, "at": at, "text": text, "game": _state}, "  "))


## The agents' replies, oldest first: `{note, at, text}` each, a line of JSON in `<inbox>/replies.jsonl`.
func _replies() -> Array:
	var out := []
	var f := FileAccess.open(inbox.path_join("replies.jsonl"), FileAccess.READ)
	if f == null:
		return out
	_replies_bytes = f.get_length()
	var json := JSON.new()
	for line in f.get_as_text().split("\n", false):
		if json.parse(line) == OK and json.data is Dictionary:
			out.append(json.data)
	return out


func _poll() -> void:
	var f := FileAccess.open(inbox.path_join("replies.jsonl"), FileAccess.READ)
	if f == null or f.get_length() == _replies_bytes:
		return
	if is_open():
		_fill_log()
		return
	var all := _replies()
	if all.size() > _replies_seen:
		var lines := PackedStringArray()
		for r: Dictionary in all.slice(_replies_seen):
			lines.append("%s: %s" % [_sent_to(str(r.get("note", "")), "Agent"), r.get("text", "")])
		toast("\n".join(lines), 10.0)
	_replies_seen = all.size()


func _fill_log() -> void:
	var replies := _replies()
	_replies_seen = replies.size()
	_log.clear()
	var ids := Array(DirAccess.get_directories_at(inbox)) if DirAccess.dir_exists_absolute(inbox) else []
	ids.sort()
	for id: String in ids.slice(-LOG_NOTES):
		var note = WholeFile.read_json(inbox.path_join(id).path_join("note.json"))
		if not note is Dictionary:
			continue
		var to := _sent_to(id, "")
		_say("You to %s" % to if to else "You, not sent", note, Color(1.0, 0.8, 0.45))
		for r: Dictionary in replies.filter(func(r): return r.get("note") == id):
			_say(to if to else "Agent", r, Color(0.55, 0.8, 1.0))


# Who took a note, or `otherwise`.
func _sent_to(id: String, otherwise: String) -> String:
	var path := inbox.path_join(id).path_join("sent")
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else otherwise


func _say(who: String, what: Dictionary, rgb: Color) -> void:
	_log.push_color(rgb)
	_log.add_text("%s, %s\n" % [who, str(what.get("at", "")).replace("T", " ").left(16)])
	_log.pop()
	_log.add_text("%s\n\n" % what.get("text", ""))


func _fit_window() -> void:
	window.position = Vector2i.ZERO
	window.size = Vector2i(get_viewport().get_visible_rect().size)


# Esc and F1 close the window; ` is a character to type by now.
func _on_key(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_ESCAPE, KEY_F1]:
		close()


# Enter sends to the first launcher, and Shift+Enter starts a new line.
func _on_edit_key(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode in [KEY_ENTER, KEY_KP_ENTER] and not event.shift_pressed:
		_edit.accept_event()
		if not event.echo:
			send(LAUNCHERS.keys()[0])


func _build() -> void:
	_find_git()
	_http = HTTPRequest.new()
	_http.timeout = SEND_S
	_http.max_redirects = 0  # the note goes to the address in launchers.json and nowhere else
	_http.request_completed.connect(_on_answer)
	add_child(_http)
	var layer := CanvasLayer.new()
	layer.layer = 20  # over the bus screen's 10
	add_child(layer)
	var corner := MarginContainer.new()  # a container gives the wrapped text its width before its height
	corner.set_anchors_preset(Control.PRESET_FULL_RECT)
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	corner.add_theme_constant_override("margin_right", 24)
	corner.add_theme_constant_override("margin_bottom", 190)  # over the HUD's bars
	layer.add_child(corner)
	_toast = PanelContainer.new()
	_toast.size_flags_horizontal = Control.SIZE_SHRINK_END
	_toast.size_flags_vertical = Control.SIZE_SHRINK_END
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.visible = false
	var card := StyleBoxFlat.new()
	card.bg_color = Color(0.07, 0.09, 0.13, 0.9)
	card.set_corner_radius_all(6)
	card.set_content_margin_all(14)
	_toast.add_theme_stylebox_override("panel", card)
	corner.add_child(_toast)
	_toast_text = _label(_toast, 22)
	_toast_text.custom_minimum_size.x = 560

	window = Window.new()
	window.name = "Note"
	window.visible = false
	window.borderless = true
	window.transient = true
	window.exclusive = true
	window.window_input.connect(_on_key)
	add_child(window)
	get_tree().root.size_changed.connect(_fit_window)
	var back := PanelContainer.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	var paint := StyleBoxFlat.new()
	paint.bg_color = Color(0.07, 0.09, 0.13)
	paint.set_content_margin_all(24)
	back.add_theme_stylebox_override("panel", paint)
	window.add_child(back)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 24)
	back.add_child(columns)
	_shot = Shot.new()
	_shot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shot.clip_contents = true
	columns.add_child(_shot)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 540
	side.add_theme_constant_override("separation", 12)
	columns.add_child(side)
	_label(side, 30).text = "Note to an agent"
	_label(side, 18).text = "Drag on the picture to mark it."
	_log = RichTextLabel.new()
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.scroll_following = true
	_log.add_theme_font_size_override("normal_font_size", 18)
	side.add_child(_log)
	_status = _label(side, 16)
	_edit = TextEdit.new()
	_edit.custom_minimum_size.y = 170
	_edit.placeholder_text = "What is wrong here, or what should change?"
	_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_edit.add_theme_font_size_override("font_size", 22)
	_edit.gui_input.connect(_on_edit_key)
	side.add_child(_edit)
	for to: String in LAUNCHERS:
		var hint := " (Enter)" if _send_buttons.is_empty() else ""
		_send_buttons.append(_button("Send to %s%s" % [LAUNCHERS[to], hint], send.bind(to)))
	_row(side, _send_buttons)
	_row(side, [_button("Undo mark", _shot.undo), _button("Close (Esc)", close)])


func _button(text: String, pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", 20)
	button.focus_mode = Control.FOCUS_NONE  # the writing keeps the keys
	button.pressed.connect(pressed)
	for state: Array in [["normal", Color(0.18, 0.23, 0.33)], ["hover", Color(0.25, 0.32, 0.45)], ["pressed", Color(0.13, 0.17, 0.25)]]:
		var fill := StyleBoxFlat.new()
		fill.bg_color = state[1]
		fill.set_corner_radius_all(4)
		fill.set_content_margin_all(8)
		button.add_theme_stylebox_override(state[0], fill)
	return button


func _row(parent: Node, buttons: Array[Button]) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	for button in buttons:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(button)


func _label(parent: Node, font_px: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_px)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l
