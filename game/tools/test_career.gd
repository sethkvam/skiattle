# The career file (Events.Career) and the file under it (scripts/whole_file.gd), headless (task L3):
#   godot --headless --audio-driver Dummy --fixed-fps 60 --path game --script res://tools/test_career.gd
#   ... --script res://tools/test_career.gd -- --quit <folder>         quits, paused in a run, with a save just asked for
#   ... --script res://tools/test_career.gd -- --after-quit <folder>   what that quit left, in a new process
# 1. A file cut at half, at one byte and at nothing, or holding something that isn't a career: it reads empty, stays as
#    <file>.bad, a later save leaves that copy alone, and a message says so. A second cut file doesn't replace the first.
#    One that can't be moved aside isn't written over.
# 2. A temp file beside a good career is ignored. With no career, a whole temp is the save Windows' rename was carrying and
#    a partial one is nothing.
# 3. Each save replaces the file by rename: the temp gone, the whole file parsing, and a reader that opened the old file
#    still reading the old file. A write that can't finish leaves the last save, and the next one tries again.
# 4. A save asked for inside a physics step writes nothing until the step has returned; two in a step write once.
# 5. On the map: the menu shows the message, leaving the map writes what is due at once, and ride.gd's other files leave no temp.
# Its files are in a scratch folder (tools/scratch.gd), never the player's. Exits 1 if a check fails.
extends SceneTree

const Events = preload("res://scripts/events.gd")
const Ride = preload("res://scripts/ride.gd")
const WholeFile = preload("res://scripts/whole_file.gd")
const Scratch = preload("res://tools/scratch.gd")

const FINDS := 1319  # the spots the book holds (README, The spot book)

var _dir := ""


## Asks for two saves in its physics step, as two finds in one tick do, and notes what the disk had when it returned.
class Finder:
	extends Node
	var career
	var ran := false
	var in_step := false
	var writes := -1
	var on_disk := true

	func _physics_process(_delta: float) -> void:
		ran = true
		in_step = Engine.is_in_physics_frame()
		for key: String in ["rail:1", "rail:2"]:
			career.found[key] = {"t": 1, "how": "grind"}
			career.save()
		writes = career.writes
		on_disk = FileAccess.file_exists(career.path)
		set_physics_process(false)


## Runs after the Finder in the same step: the write is still to come.
class Later:
	extends Node
	var career
	var ran := false
	var writes := -1
	var on_disk := true

	func _physics_process(_delta: float) -> void:
		ran = true
		writes = career.writes
		on_disk = FileAccess.file_exists(career.path)
		set_physics_process(false)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var args := Array(OS.get_cmdline_user_args())
	_dir = Scratch.saves()
	var ok := true
	if args.size() == 2 and args[0] == "--quit":
		await _quit_paused(args[1])
		return
	if args.size() == 2 and args[0] == "--after-quit":
		ok = _after_quit(args[1])
	else:
		for part: Callable in [_cut_files, _held, _temps, _each_save, _failed_writes, _in_a_physics_step, _cost, _on_the_map]:
			var t1 := Time.get_ticks_msec()
			print(part.get_method())
			ok = await part.call() and ok
			print("  %s in %.1fs" % [part.get_method(), (Time.get_ticks_msec() - t1) / 1000.0])
	print("career file: %s in %.1fs" % ["PASS" if ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if ok else 1)


func _cut_files() -> bool:
	var ok := true
	var whole := _whole_career(_file("whole.json"))
	for cut: int in [whole.size() / 2, 1, 0]:
		var path := _file("cut_%d.json" % cut)
		var bytes := whole.slice(0, cut)
		_put(path, bytes)
		var c = Events.Career.new(path)
		var kept := path + WholeFile.BAD
		ok = _check("cut at %d of %d bytes: reads empty, and says so: %s" % [cut, whole.size(), c.note], _empty(c) and c.note.contains(kept.get_file())) and ok
		ok = _check("  the cut file is kept as it was, and gone from its place", _bytes(kept) == bytes and not FileAccess.file_exists(path)) and ok
		c.award("x", "silver")
		c.save()
		ok = _check("  a later save writes a whole career", c.flush() and JSON.parse_string(FileAccess.get_file_as_string(path)).medals.x == "silver") and ok
		ok = _check("  and leaves the copy alone", _bytes(kept) == bytes) and ok
		var again = Events.Career.new(path)
		ok = _check("  the next load reads it, with nothing to say", again.medals.get("x", "") == "silver" and again.note == "") and ok
	var path := _file("twice.json")
	_put(path, whole.slice(0, 40))
	Events.Career.new(path)
	_put(path, whole.slice(0, 30))
	var second = Events.Career.new(path)
	ok = _check("a second cut file goes beside the first: %s" % second.note, second.note.contains("twice.json.bad.2") and _bytes(path + WholeFile.BAD) == whole.slice(0, 40)
			and _bytes(path + WholeFile.BAD + ".2") == whole.slice(0, 30)) and ok
	path = _file("not_a_career.json")
	_put(path, "[1, 2]".to_utf8_buffer())
	var other = Events.Career.new(path)
	return _check("JSON that isn't a career goes the same way", _empty(other) and _bytes(path + WholeFile.BAD) == "[1, 2]".to_utf8_buffer()) and ok


## A cut file in a folder that won't let it move: the only copy, so nothing writes over it, even once the folder would allow it.
func _held() -> bool:
	var folder := _dir.path_join("held")
	DirAccess.make_dir_absolute(folder)
	var path := folder.path_join("career.json")
	var cut := "{\"medals\": {\"x\"".to_utf8_buffer()
	_put(path, cut)
	if FileAccess.set_unix_permissions(folder, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_EXECUTE_OWNER) != OK:
		print("  no folder permissions on this system: left out")
		return true
	var c = Events.Career.new(path)
	FileAccess.set_unix_permissions(folder, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER | FileAccess.UNIX_EXECUTE_OWNER)
	var ok := _check("it can't be moved: empty, and says so: %s" % c.note, _empty(c) and c.note.contains("nothing will be saved"))
	c.award("x", "gold")
	c.save()
	ok = _check("no save writes over it", not c.flush() and _bytes(path) == cut and not FileAccess.file_exists(path + WholeFile.TEMP)) and ok
	# A whole career another program holds, as a virus scan does on Windows: not damaged, and there again next time.
	var locked := folder.path_join("locked.json")
	var whole := _whole_career(locked)
	FileAccess.set_unix_permissions(locked, 0)
	c = Events.Career.new(locked)
	var note: String = c.note
	c.award("x", "bronze")
	c.save()
	var flushed: bool = c.flush()
	FileAccess.set_unix_permissions(locked, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER)
	ok = _check("a whole file that won't open stays where it is, unsaved over: %s" % note, _empty(c) == false and note.contains("nothing will be saved") and not flushed
			and _bytes(locked) == whole and not FileAccess.file_exists(locked + WholeFile.BAD)) and ok
	return _check("  and the next load reads it", Events.Career.new(locked).medals.get("x", "") == "gold") and ok


func _temps() -> bool:
	var path := _file("temp.json")
	var temp := path + WholeFile.TEMP
	var whole := _whole_career(path)
	var partial := whole.slice(0, whole.size() / 2)
	_put(temp, partial)
	var c = Events.Career.new(path)
	var ok := _check("a partial temp beside a good career: the career loads, with nothing to say", c.medals.get("x", "") == "gold" and c.note == ""
			and _bytes(path) == whole and not FileAccess.file_exists(path + WholeFile.BAD))
	c.award("y", "gold")
	c.save()
	ok = _check("  and the next save takes it away", c.flush() and not FileAccess.file_exists(temp) and _parses(path)) and ok
	var saved := _bytes(path)
	_put(temp, whole)
	c = Events.Career.new(path)
	ok = _check("a whole temp beside a good career is ignored too", c.medals.has("y") and _bytes(path) == saved) and ok

	path = _file("gap.json")
	_put(path + WholeFile.TEMP, whole)
	c = Events.Career.new(path)
	ok = _check("no career and a whole temp (Windows between its delete and its move): the save is taken back", c.medals.get("x", "") == "gold" and c.note == ""
			and _bytes(path) == whole and not FileAccess.file_exists(path + WholeFile.TEMP)) and ok

	path = _file("first.json")
	_put(path + WholeFile.TEMP, partial)
	c = Events.Career.new(path)
	ok = _check("no career and a partial temp (the first save, cut): a new career, nothing to say", _empty(c) and c.note == "" and not FileAccess.file_exists(path)
			and not FileAccess.file_exists(path + WholeFile.BAD)) and ok
	c.award("x", "gold")
	c.save()
	return _check("  and the next save replaces it", c.flush() and not FileAccess.file_exists(path + WholeFile.TEMP) and _parses(path)) and ok


func _each_save() -> bool:
	var path := _file("each.json")
	var c = Events.Career.new(path)
	var ok := true
	for i in 5:
		c.grudges["rival"] = i
		c.save()
		var flushed: bool = c.flush()
		var d = JSON.parse_string(FileAccess.get_file_as_string(path))
		ok = _check("save %d: the temp gone, the whole file parses and holds it" % (i + 1), flushed and not FileAccess.file_exists(path + WholeFile.TEMP)
				and d is Dictionary and int(d.grudges.rival) == i and c.writes == i + 1) and ok
	if OS.get_name() == "Windows":  # a file open for reading can't be deleted there, so the rename would fail
		return ok
	var before := _bytes(path)
	var reader := FileAccess.open(path, FileAccess.READ)
	c.grudges["rival"] = 99
	c.save()
	c.flush()
	var read := reader.get_buffer(reader.get_length())
	reader.close()
	return _check("by rename: a reader holding the old file still reads the old file, not a cut or a new one", read == before and _bytes(path) != before) and ok


func _failed_writes() -> bool:
	var path := _file("fails.json")
	var temp := path + WholeFile.TEMP
	var c = Events.Career.new(path)
	c.award("x", "bronze")
	c.save()
	c.flush()
	var saved := _bytes(path)

	DirAccess.make_dir_absolute(temp)  # the temp can't be opened
	c.award("x", "silver")
	c.save()
	var ok := _check("the temp can't be written: the last save stands, the career still due", not c.flush() and _bytes(path) == saved and c.dirty)
	DirAccess.remove_absolute(temp)
	ok = _check("  the next flush writes it", c.flush() and JSON.parse_string(FileAccess.get_file_as_string(path)).medals.x == "silver" and not c.dirty) and ok

	var stuck := _file("stuck.json")
	DirAccess.make_dir_absolute(stuck)  # the rename can't land
	c = Events.Career.new(stuck)
	c.award("x", "gold")
	c.save()
	ok = _check("the rename fails: not written, and the whole temp stays", not c.flush() and _parses(stuck + WholeFile.TEMP) and c.dirty) and ok
	DirAccess.remove_absolute(stuck)
	ok = _check("  the next flush lands it", c.flush() and _parses(stuck) and not FileAccess.file_exists(stuck + WholeFile.TEMP)) and ok
	return ok


func _in_a_physics_step() -> bool:
	var path := _file("step.json")
	var c = Events.Career.new(path)
	var finder := Finder.new()
	finder.career = c
	var later := Later.new()
	later.career = c
	get_root().add_child(finder)
	get_root().add_child(later)
	while not later.ran:
		await physics_frame
	var ok := _check("inside the step, two finds: nothing written when each node returned", finder.in_step and finder.writes == 0 and not finder.on_disk and later.writes == 0 and not later.on_disk)
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	ok = _check("by the next step, written once, with both (%d write)" % c.writes, c.writes == 1 and d is Dictionary and d.found.has("rail:1") and d.found.has("rail:2") and not c.dirty) and ok
	finder.queue_free()
	later.queue_free()
	await physics_frame
	ok = _check("nothing asked: no more writes", c.writes == 1) and ok
	c.grudges["rival"] = 1
	c.save()
	ok = _check("flush() writes at once", c.flush() and c.writes == 2 and int(JSON.parse_string(FileAccess.get_file_as_string(path)).grudges.rival) == 1) and ok
	await physics_frame
	await physics_frame
	ok = _check("and the write that was on its way finds nothing to do", c.writes == 2) and ok
	var dropped := _file("dropped.json")
	_dropped_with_a_save_due(dropped)
	await physics_frame
	await physics_frame
	return _check("a career dropped with a save due lives to write it", _parses(dropped)) and ok


func _dropped_with_a_save_due(path: String) -> void:
	var c = Events.Career.new(path)
	c.award("x", "gold")
	c.save()


## What a write costs at the most the book can hold. Printed, not judged: #62's review found it no concern.
func _cost() -> bool:
	var c = Events.Career.new(_file("full.json"))
	for i in FINDS:
		c.found["rail:%d" % (300000000 + i)] = {"t": 1798000000, "how": "grind"}
	c.save()
	var t := Time.get_ticks_usec()
	var flushed: bool = c.flush()
	print("  %d finds: %.1f kB, written in %.2f ms" % [FINDS, _bytes(c.path).size() / 1000.0, (Time.get_ticks_usec() - t) / 1000.0])
	return _check("it writes", flushed)


func _on_the_map() -> bool:
	var path: String = Events.career_path
	var bad: String = path + WholeFile.BAD
	var cut := "{\n \"medals\": {\n  \"admiral_cro".to_utf8_buffer()
	_put(path, cut)
	var scene := await _load()
	var ride: Node = scene.get_node("Ride")
	var note: Label = ride.picker.find_child("CareerNote", true, false)
	var ok := _check("the menu says so: %s" % (note.text if note else "no message"), note != null and note.is_visible_in_tree() and note.text.contains(bad.get_file()))
	ok = _check("the career is empty, the cut file kept", _empty(ride.career) and _bytes(bad) == cut and not FileAccess.file_exists(path)) and ok
	ride.career.grudges["rival"] = 3
	ride.career.save()
	ok = _check("a save asked for hasn't reached the disk yet", not FileAccess.file_exists(path)) and ok
	get_root().remove_child(scene)  # as a quit does, from whatever state: the menu here, paused in a run by --quit
	ok = _check("leaving the map writes it at once, and leaves the cut file alone", _parses(path) and int(JSON.parse_string(FileAccess.get_file_as_string(path)).grudges.rival) == 3
			and _bytes(bad) == cut and not FileAccess.file_exists(path + WholeFile.TEMP)) and ok
	scene.free()
	await process_frame
	scene = await _load()
	ride = scene.get_node("Ride")
	ok = _check("the map again: the career read back, nothing to say", ride.career.grudge("rival") == 3 and ride.picker.find_child("CareerNote", true, false) == null) and ok
	ride.pick_rider("snowboard")
	ride.best["a run"] = 60.0
	ride.timed_ride.save_best()
	var rider := _dir.path_join(Ride.RIDER_FILE)
	var times := _dir.path_join(Ride.BEST_FILE)
	ok = _check("the rider and the best times by the same road: both parse, no temp left", _parses(rider) and _parses(times)
			and not FileAccess.file_exists(rider + WholeFile.TEMP) and not FileAccess.file_exists(times + WholeFile.TEMP)) and ok
	scene.queue_free()
	await process_frame
	return ok


## Rides, pauses, asks for a save and quits on the same frame. What it leaves is read by --after-quit, in a new process.
func _quit_paused(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	Ride.save_dir = folder
	var ride: Node = (await _load()).get_node("Ride")
	ride.start_run(ride.courses[0])
	while ride.state != ride.State.RIDE:
		await physics_frame
	for i in 30:
		await physics_frame
	ride.pause.open()
	await physics_frame
	print("paused %s, state %d: asking for a save and quitting" % [paused, ride.state])
	if not paused:
		quit(1)
		return
	ride.career.grudges["quit"] = 1
	ride.career.save()
	quit(0)


func _after_quit(folder: String) -> bool:
	Ride.save_dir = folder
	var c = Events.Career.new(Events.career_path)
	return _check("the save asked for on the frame of the quit is in the file (%s)" % c.grudges, c.grudge("quit") == 1 and c.note == ""
			and not FileAccess.file_exists(Events.career_path + WholeFile.TEMP))


func _load() -> Node3D:
	var scene: Node3D = load("res://seattle.tscn").instantiate()
	get_root().add_child(scene)
	for i in 5:
		await physics_frame
	return scene


## A career with something in every list, saved at path. Returns the file's bytes.
func _whole_career(path: String) -> PackedByteArray:
	var c = Events.Career.new(path)
	c.medals["x"] = "gold"
	c.best["x"] = {"time_s": 60.0}
	c.tricks["Backflip"] = true
	c.found["rail:1"] = {"t": 1, "how": "grind"}
	c.grudges["rival"] = 2
	c.save()
	c.flush()
	return _bytes(path)


func _empty(c) -> bool:
	return c.medals.is_empty() and c.best.is_empty() and c.tricks.is_empty() and c.found.is_empty() and c.grudges.is_empty()


func _file(name: String) -> String:
	return _dir.path_join(name)


func _put(path: String, bytes: PackedByteArray) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()


func _bytes(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()


func _parses(path: String) -> bool:
	return FileAccess.file_exists(path) and JSON.new().parse(FileAccess.get_file_as_string(path)) == OK


func _check(what: String, cond: bool) -> bool:
	print("  %s: %s" % [what, "ok" if cond else "FAIL"])
	return cond
