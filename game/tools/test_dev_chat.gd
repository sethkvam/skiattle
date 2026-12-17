# Headless check of the notes to the agent (scripts/dev_chat.gd, the DevChat autoload) on a ride in Seattle, with real
# key presses, a web server on this machine in the place of T3's webhook, and tools/game_chat.py as the agent's end:
#   - F1 in a ride takes the picture before the window is up, and holds the ride still;
#   - what is typed goes in the note alone: the letters that steer, open the map and pause do none of it;
#   - a mark drawn on the picture is in marked.jpg and not in shot.jpg;
#   - Enter asks Claude's launcher and the button Codex's, with a body openssl signs the same; until a launcher has taken the
#     note the window keeps it, and a second try sends the same note; then the ride goes on;
#   - the tool shows the agent the note, and the agent's reply shows in the game;
#   - Esc keeps what was written, and leaves a paused game paused; in a heat that can't be held, F1 keeps the picture for after.
# The notes go in a scratch folder (tools/scratch.gd), never the repository's inbox, so no test reaches a real launcher.
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_dev_chat.gd
extends SceneTree

const Scratch = preload("res://tools/scratch.gd")

var _ok := true
var _chat: Node
var _hook := TCPServer.new()  # what T3's webhook is to the game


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
	_check("with no launcher set up, Enter keeps the note and says what to do (\"%s\")" % _chat._status.text,
			_chat.is_open() and _chat._status.text.contains("GAME_NOTES.md") and _chat._edit.text == "was g`p")
	_hook.listen(0, "127.0.0.1")
	var secret := _tool("launcher claude").strip_edges()
	var launchers: String = inbox.path_join("launchers.json")
	var known: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(launchers))
	for to in ["claude", "codex"]:  # the tool takes https alone, so this address goes in by hand
		known[to] = {"url": "http://127.0.0.1:%d/%s" % [_hook.get_local_port(), to], "secret": secret}
	var f := FileAccess.open(launchers, FileAccess.WRITE)
	f.store_string(JSON.stringify(known))
	f.close()
	await _tap(KEY_ENTER)
	var first := await _asked("500 Internal Server Error")
	_check("refused, the note stays to send again (\"%s\")" % _chat._status.text,
			_chat.is_open() and paused and _chat._status.text.contains("500") and _chat._edit.text == "was g`p" and _chat._edit.editable)
	await _tap(KEY_ENTER)
	var second := await _asked("202 Accepted")
	_check("taken, the window closes and the ride goes on", not _chat.is_open() and not paused and _chat._edit.text == "")
	var ids := DirAccess.get_directories_at(inbox)
	_check("the second try sent the same note, and there is one", ids.size() == 1 and first.body == second.body and first.path == "/claude")
	var body: Dictionary = JSON.parse_string(second.body)
	_check("the request is the note's id and a branch or commit git knows (%s), and nothing else" % body.base,
			body.size() == 2 and body.id == ids[0] and _sh("git rev-parse --verify --quiet '%s'" % body.base) != "")
	f = FileAccess.open(inbox.path_join("body"), FileAccess.WRITE)  # in a file, since OS.execute() drops double quotes
	f.store_string(second.body)
	f.close()
	var signed := _sh("openssl dgst -sha256 -hmac %s '%s'" % [secret, inbox.path_join("body")]).strip_edges()
	_check("  signed as openssl signs it", secret.length() == 64 and signed.ends_with(second.signature))
	var dir: String = inbox.path_join(ids[0])
	var note = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("note.json")))
	_check("the note has its text and where the ride was", note is Dictionary and note.text == "was g`p" and note.game.map == "seattle"
			and note.game.course == ride.course.name and note.game.state == "RIDE"
			and Vector3(note.game.rider.at[0], note.game.rider.at[1], note.game.rider.at[2]).distance_to(at) < 0.02)
	var shot := Image.load_from_file(dir.path_join("shot.jpg"))
	var marked := Image.load_from_file(dir.path_join("marked.jpg"))
	_check("the mark is in marked.jpg alone", shot.get_pixel(480, 270).r < 0.1 and marked.get_pixel(480, 270).r > 0.9
			and marked.get_pixel(40, 40).r < 0.1)

	var told := _tool("show %s" % ids[0])
	_check("the tool shows the agent the note", told.contains("to Claude): was g`p") and told.contains("marked.jpg")
			and told.contains(ride.course.name))
	_check("  and it is on the list until there is a reply", _tool("list").contains(ids[0]))
	_tool("reply %s 'Fixed. Restart the game.'" % ids[0])
	_check("  and off it after", _tool("list").strip_edges() == "")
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
	_chat._send_buttons[1].pressed.emit()
	await _tap(KEY_F1)
	_check("F1 closes it", not _chat.is_open())
	_check("a note sent to Codex goes to its launcher, also with the window closed", (await _asked("200 OK")).path == "/codex"
			and _chat._edit.text == "" and _tool("list").contains("to Codex): x"))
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


## Waits for the game's request, answers it, and returns its path, signature and body once the game has the answer.
func _asked(answer: String) -> Dictionary:
	var until := Time.get_ticks_msec() + 5000
	var peer: StreamPeerTCP
	var got := ""
	while Time.get_ticks_msec() < until:
		await process_frame
		if peer == null:
			peer = _hook.take_connection() if _hook.is_connection_available() else null
			continue
		peer.poll()
		got += peer.get_utf8_string(peer.get_available_bytes())
		if got.ends_with("}"):
			break
	if not got.ends_with("}"):
		return {"path": "", "signature": "", "body": "{}"}
	peer.put_data(("HTTP/1.1 %s\r\nContent-Length: 0\r\nConnection: close\r\n\r\n" % answer).to_utf8_buffer())
	while not _chat._sending.is_empty() and Time.get_ticks_msec() < until:
		await process_frame
	var signed := RegEx.create_from_string("(?i)x-skiattle-signature: sha256=([0-9a-f]{64})\r\n").search(got)
	return {"path": got.get_slice(" ", 1), "signature": signed.get_string(1) if signed else "none",
			"body": got.get_slice("\r\n\r\n", 1)}


## Runs tools/game_chat.py on the scratch folder and returns what it prints.
func _tool(args: String) -> String:
	return _sh("python3 -I tools/game_chat.py --inbox '%s' %s" % [_chat.inbox, args])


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
