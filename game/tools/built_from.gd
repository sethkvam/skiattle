# The stamp tools/build_scene.gd and tools/build_resort_scene.gd leave on a scene's root, which
# tools/check_scenes.py reads back as text: the SHA-256 of each file the build read, and its date.
# The keys are paths from the repository's root, since tools/link_main_data.sh clones a scene into
# other checkouts. A file the build looked for and didn't find (a ski area with no features.json)
# hashes as "missing", so its appearing later counts as a change.
extends RefCounted


## Take this at the start of a build: a file that moves during the build then fails the check.
static func of(inputs: Array) -> Dictionary:
	var repo := ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	var hashes := {}
	for input: String in inputs:
		var path := ProjectSettings.globalize_path(input).simplify_path()
		hashes[path.trim_prefix(repo + "/")] = FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "missing"
	return {"date": Time.get_datetime_string_from_system(true), "inputs": hashes}
