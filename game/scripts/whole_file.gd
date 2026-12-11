extends RefCounted
## Crash-safe whole-file save helpers.
##
## Opening a file directly with `FileAccess.WRITE` truncates it immediately, so a crash or full disk
## before close leaves a corrupted save. `write()` writes to a sibling temporary file, reads the
## bytes back to verify the write flushed completely, and renames the temporary file into place.
##
## Platform rename behavior:
## - On macOS and Linux, `DirAccess.rename_absolute()` calls POSIX `rename(2)`, replacing the target
##   in a single atomic operation.
## - On Windows, Godot removes the target file before calling `MoveFileW`, which is not atomic. If a
##   crash occurs between the delete and move, the target is absent while a valid temporary file
##   remains. `read_json()` detects that case and promotes the valid temporary file back into place,
##   so the last complete save remains recoverable on every platform.
##
## Any temporary file sitting beside an existing target is an incomplete or unrenamed write and is
## ignored until overwritten by the next save.

## Suffix appended to the target path for sibling temporary write files.
const TEMP := ".tmp"
## Suffix appended when quarantining an unreadable file with `move_aside()`.
const BAD := ".bad"
## Maximum number of rename attempts when a transient lock (such as Windows antivirus) blocks rename.
const RENAME_TRIES := 20
## Delay in milliseconds between rename retry attempts (up to 100 ms total wait).
const RENAME_WAIT_MS := 5


## Atomically replaces the file at `path` with UTF-8 `text`.
## Returns true on success. On failure, the previously saved file remains intact on disk (or in the
## verified temporary file if a Windows rename was interrupted).
static func write(path: String, text: String) -> bool:
	var temp := path + TEMP
	var f := FileAccess.open(temp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	# Buffered writes can fail on close when the disk is full, so verify the written bytes on disk.
	if FileAccess.get_file_as_bytes(temp) != text.to_utf8_buffer():
		DirAccess.remove_absolute(temp)
		return false
	for i in RENAME_TRIES:
		if DirAccess.rename_absolute(temp, path) == OK:
			return true
		OS.delay_msec(RENAME_WAIT_MS)
	# Keep the verified temp file: on Windows the target delete may have succeeded before rename failed.
	return false


## Parses and returns JSON stored at `path`, or null if missing or invalid (`FileAccess.file_exists()`
## distinguishes the two). If `path` is missing but a valid sibling temporary file exists, promotes
## that temporary file to `path` and returns its parsed contents.
static func read_json(path: String) -> Variant:
	if FileAccess.file_exists(path):
		return _parsed(path)
	if not FileAccess.file_exists(path + TEMP):
		return null
	var whole = _parsed(path + TEMP)
	if whole != null:
		# Promote the recovered save. If rename fails, the caller still receives the data.
		DirAccess.rename_absolute(path + TEMP, path)
	return whole


## Returns true if `path` can currently be opened for reading.
## A false return may indicate an external file lock rather than save corruption.
static func readable(path: String) -> bool:
	return FileAccess.open(path, FileAccess.READ) != null


## Renames a corrupted file at `path` to `<path>.bad` (or `<path>.bad.2`, `<path>.bad.3`, etc. so
## earlier backups are never overwritten). Returns the new path, or "" if the rename failed.
static func move_aside(path: String) -> String:
	var kept := path + BAD
	var n := 1
	while FileAccess.file_exists(kept):
		n += 1
		kept = "%s%s.%d" % [path, BAD, n]
	return kept if DirAccess.rename_absolute(path, kept) == OK else ""


static func _parsed(path: String) -> Variant:
	var json := JSON.new()  # JSON.parse_string() logs an engine error on invalid JSON
	return json.data if json.parse(FileAccess.get_file_as_string(path)) == OK else null
