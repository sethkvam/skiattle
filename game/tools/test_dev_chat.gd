# Headless check of the notes to the agent (scripts/dev_chat.gd, the DevChat autoload) on a ride in Seattle, with real
# key presses and a stand-in for t3-feedback, the program that starts the agents:
#   - F1 in a ride takes the picture before the window is up, and holds the ride still;
#   - what is typed goes in the note alone: the letters that steer, open the map and pause do none of it;
#   - a mark drawn on the picture is in marked.jpg and not in shot.jpg;
#   - Enter sends the note to Claude and the button to Codex; until the agent has it the window keeps it, and a second try
#     sends the same note; then the ride goes on;
#   - the agent's reply shows in the game;
#   - Esc keeps what was written, and leaves a paused game paused; in a heat that can't be held, F1 keeps the picture for after.
# The notes go in a scratch folder (tools/scratch.gd), never the repository's inbox, and no agent starts.
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_dev_chat.gd
extends SceneTree

const Scratch = preload("res://tools/scratch.gd")
const WholeFile = preload("res://scripts/whole_file.gd")
## Keeps what it was asked, and records the test's answer as t3-feedback would, after two of the game's looks at the record.
const STAND_IN := """here=$(dirname "$0")
printf '%s\\n' "$@" > "$here/asked"
sleep 0.6
cp "$here/answer.json" "$7/$5.json"
"""

var _ok := true
var _chat: Node
var _beside := ""  # the stand-in's folder


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var inbox := Scratch.saves().path_join("notes_%d" % t0)
	_chat = get_root().get_node_or_null("DevChat")
	_check("the DevChat autoload is there", _chat != null)
	if _chat == null:
		quit(1)
		return
	_chat.inbox = inbox
	_beside = inbox + "_stand_in"
	DirAccess.make_dir_recursive_absolute(_beside)
	_chat.feedback = ["sh", _beside.path_join("t3-feedback")]
	get_root().size = Vector2i(1920, 1080)  # a headless window is 64 x 64
	var open_in_shot := []
	_chat.shoot = func() -> Image:
		open_in_shot.append(_chat.is_open())
		var i := Image.create_empty(960, 540, false, Image.FORMAT_RGB8)
		i.fill(Color.BLUE)
		return i

	var scene: Node3D = load("res://seattle.tscn").instantiate()
	get_root().add_child(scene)
	current_scene = scene
	for i in 5:
		await physics_frame
	var ride: Node = scene.get_node("Ride")
	ride.start_run(ride.courses[0])
	while ride.state != ride.State.RIDE or ride.clock < 1.0:
		await physics_frame

	await _tap(KEY_F1)
	var at: Vector3 = ride.rider.global_position
	_check("F1 opens the window on a picture taken before it, and pauses", _chat.is_open() and open_in_shot == [false] and paused)
	for c in "was g`p":
		await _tap({" ": KEY_SPACE, "`": KEY_QUOTELEFT}.get(c, OS.find_keycode_from_string(c.to_upper())), c.unicode_at(0))
	for i in 30:
		await physics_frame
	_check("typing goes in the note (\"%s\") and nowhere else" % _chat._edit.text, _chat._edit.text == "was g`p" and _chat.is_open()
			and ride.rider.global_position == at and not ride.pause.panel.visible and ride.autopilot == null)

	var r: Rect2 = _chat._shot.fit()
	var from: Vector2 = _chat._shot.get_global_rect().position + r.position + r.size * 0.25
	_drag(from, from + r.size * 0.5)
	await process_frame
	await _tap(KEY_ENTER)
	_check("with no t3-feedback here, Enter keeps the note and says what to do (\"%s\")" % _chat._status.text,
			_chat.is_open() and _chat._status.text.contains("GAME_NOTES.md") and _chat._edit.text == "was g`p")
	WholeFile.write(_beside.path_join("t3-feedback"), STAND_IN)
	_answer("refused", "T3 has no such model.")
	await _tap(KEY_ENTER)
	_check("while it is sent, the note can't change", not _chat._edit.editable and _chat._send_buttons[0].disabled)
	await _sent()
	_check("refused, the note stays to send again (\"%s\")" % _chat._status.text,
			_chat.is_open() and paused and _chat._status.text.contains("no such model") and _chat._edit.text == "was g`p" and _chat._edit.editable)
	_answer("started", "Claude is working on it.")
	await _tap(KEY_ENTER)
	var asked := await _sent()
	_check("taken, the window closes and the ride goes on", not _chat.is_open() and not paused and _chat._edit.text == "")
	var ids := DirAccess.get_directories_at(inbox)
	_check("the second try sent the same note, and there is one", ids.size() == 1 and asked[6] == inbox.path_join(ids[0]))
	_check("t3-feedback gets the note, the commit played from and what to tell the agent", asked == PackedStringArray([
			"send", "--project", "skiattle", "--agent", "Claude", "--note", asked[6], "--base", _sh("git rev-parse HEAD").strip_edges(),
			"--title", "Game note", "--instructions", "Follow 'If a note started you' in docs/GAME_NOTES.md.", "--wait"]))
	var dir: String = inbox.path_join(ids[0])
	var note = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("note.json")))
	_check("the note has its text and where the ride was", note is Dictionary and note.text == "was g`p" and note.game.map == "seattle"
			and note.game.course == ride.course.name and note.game.state == "RIDE"
			and Vector3(note.game.rider.at[0], note.game.rider.at[1], note.game.rider.at[2]).distance_to(at) < 0.02)
	var shot := Image.load_from_file(dir.path_join("shot.jpg"))
	var marked := Image.load_from_file(dir.path_join("marked.jpg"))
	_check("the mark is in marked.jpg alone", shot.get_pixel(480, 270).r < 0.1 and marked.get_pixel(480, 270).r > 0.9
			and marked.get_pixel(40, 40).r < 0.1)

	_answer("replied", "Fixed. Restart the game.", dir.path_join("Claude.json"))
	var until := Time.get_ticks_msec() + 3000
	while not _chat._toast_text.text.contains("Restart the game") and Time.get_ticks_msec() < until:
		await process_frame
	await process_frame
	var box: Rect2 = _chat._toast.get_global_rect()
	_check("the reply shows in the game (\"%s\"), on the screen (%s)" % [_chat._toast_text.text, box], _chat._toast.is_visible_in_tree()
			and _chat._toast_text.text.begins_with("Claude: Fixed") and get_root().get_visible_rect().encloses(box))

	await _tap(KEY_ESCAPE)
	_check("Esc still pauses the ride", paused and ride.pause.panel.visible)
	await _tap(KEY_QUOTELEFT)
	_check("` opens the window too, with the reply in its list", _chat.is_open() and _chat._log.get_parsed_text().contains("Restart the game"))
	await _tap(KEY_X, "x".unicode_at(0))
	await _tap(KEY_ESCAPE)
	_check("Esc closes the window and not the pause menu under it", not _chat.is_open() and paused and ride.pause.panel.visible)
	await _tap(KEY_F1)
	_check("what was written is still there", _chat.is_open() and _chat._edit.text == "x")
	_answer("started", "Codex is working on it.")
	_chat._send_buttons[1].pressed.emit()
	await _tap(KEY_F1)
	_check("F1 closes it", not _chat.is_open())
	_check("a note goes to Codex by its button, also with the window closed", (await _sent())[4] == "Codex" and _chat._edit.text == "")
	await _tap(KEY_F1)
	_check("  and the list says who has it", _chat._log.get_parsed_text().contains("You to Codex")
			and _chat._log.get_parsed_text().contains("Codex is working on it."))
	_chat.close()
	ride.pause.panel.close()

	var mode = ride.mode
	ride.mode = ride.net_ride
	open_in_shot.clear()
	_chat.open()
	var held := paused
	ride.mode = mode
	_check("in a multiplayer heat F1 keeps the picture and pauses nothing", open_in_shot.size() == 1 and not held and not _chat.is_open())
	_chat.open()
	_check("  and opens on that picture afterwards", open_in_shot.size() == 1 and _chat.is_open())
	_chat.close()

	scene.queue_free()
	await process_frame
	print("dev chat: %s, %.1fs" % ["PASS" if _ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if _ok else 1)


## Writes a record as t3-feedback does: the one the stand-in gives next, or a note's own.
func _answer(state: String, message: String, path := _beside.path_join("answer.json")) -> void:
	WholeFile.write(path, JSON.stringify({"state": state, "message": message, "at": Time.get_datetime_string_from_system()}))


## Waits for the game to have the answer, and returns what it asked t3-feedback.
func _sent() -> PackedStringArray:
	var until := Time.get_ticks_msec() + 10000
	while not _chat._sending.is_empty() and Time.get_ticks_msec() < until:
		await process_frame
	return FileAccess.get_file_as_string(_beside.path_join("asked")).split("\n", false)


## Runs a command from the checkout's root through sh, where Windows has its python3, and returns what it prints.
func _sh(command: String) -> String:
	var out := []
	OS.execute("sh", ["-c", "cd '%s' && %s" % [ProjectSettings.globalize_path("res://").path_join(".."), command]], out, true)
	return out[0]


func _tap(k: Key, unicode := 0) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.unicode = unicode
	e.pressed = true
	Input.parse_input_event(e)
	var up := e.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	for i in 3:  # the keys arrive in the second, whose process_frame comes before DevChat's _process()
		await process_frame


func _drag(from: Vector2, to: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.button_mask = MOUSE_BUTTON_MASK_LEFT
	down.pressed = true
	down.position = from
	_chat.window.push_input(down, true)
	var move := InputEventMouseMotion.new()
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	move.position = to
	_chat.window.push_input(move, true)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = to
	_chat.window.push_input(up, true)


func _check(what: String, cond: bool) -> void:
	print("  %s: %s" % [what, "ok" if cond else "FAIL"])
	_ok = _ok and cond
