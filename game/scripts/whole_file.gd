extends RefCounted
## A saved file that is always a whole save (task L3). FileAccess.WRITE truncates the file first, so a quit or a crash before
## the close leaves a cut one. write() puts the text in a temp file in the same folder, reads it back, and renames it over
## the file.
##
## How a rename behaves, from the engine's source at the commit the game runs (Godot 4.7.2, ed1daf0bf):
## - macOS and Linux: DirAccessUnix::rename calls rename(2), which replaces the file in one step.
## - Windows: DirAccessWindows::rename deletes the file, then moves the temp with MoveFileW. It isn't atomic: a crash between
##   the two leaves no file and a whole temp. So read_json() takes a whole temp when the file is gone, and on every platform
##   the last whole save is on the disk at every moment, in the file or in the temp.
##
## A temp beside a file is a write that never reached its rename, whole or not. It is ignored, and the next write replaces it.

const TEMP := ".tmp"
const BAD := ".bad"
## FileAccessWindows::_close tries its own rename 1000 times, 1 ms apart, for "paranoid Windows antiviruses" that lock a file
## just written. This waits at most 100 ms, and only on a failure: the save stays due, and the next one tries again.
const RENAME_TRIES := 20
const RENAME_WAIT_MS := 5


## Replaces the file at path with text. Returns whether it did; if not, the last whole save is still on the disk.
static func write(path: String, text: String) -> bool:
	var temp := path + TEMP
	var f := FileAccess.open(temp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	# A write is buffered and the engine ignores what fclose returns, so a full disk only shows here.
	if FileAccess.get_file_as_bytes(temp) != text.to_utf8_buffer():
		DirAccess.remove_absolute(temp)
		return false
	for i in RENAME_TRIES:
		if DirAccess.rename_absolute(temp, path) == OK:
			return true
		OS.delay_msec(RENAME_WAIT_MS)
	return false  # the temp stays: on Windows the delete may have gone through, and it is then the only copy


## The JSON saved at path: null if there is none, or if the file doesn't parse (FileAccess.file_exists tells the two apart).
## With the file gone, a temp that parses is the save a rename was carrying (see above), and it becomes the file.
static func read_json(path: String) -> Variant:
	if FileAccess.file_exists(path):
		return _parsed(path)
	if not FileAccess.file_exists(path + TEMP):
		return null
	var whole = _parsed(path + TEMP)
	if whole != null:
		DirAccess.rename_absolute(path + TEMP, path)  # if this fails the caller still has it, and its next write puts it back
	return whole


## Whether the file at path opens. One that doesn't may be whole, held by another program, so it says nothing about the save.
static func readable(path: String) -> bool:
	return FileAccess.open(path, FileAccess.READ) != null


## Moves the file at path to <path>.bad, or <path>.bad.2 and on: an earlier one is never replaced. Returns where it went, or
## "" if it couldn't be moved.
static func move_aside(path: String) -> String:
	var kept := path + BAD
	var n := 1
	while FileAccess.file_exists(kept):
		n += 1
		kept = "%s%s.%d" % [path, BAD, n]
	return kept if DirAccess.rename_absolute(path, kept) == OK else ""


static func _parsed(path: String) -> Variant:
	var json := JSON.new()  # JSON.parse_string logs an error for a file that doesn't parse
	return json.data if json.parse(FileAccess.get_file_as_string(path)) == OK else null
