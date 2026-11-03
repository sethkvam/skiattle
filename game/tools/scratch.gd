## Where a test's saved files go, so a gate never touches the player's: an empty folder of this process's
## own under the temp folder, so two gates at once don't share it.
extends RefCounted

const Ride = preload("res://scripts/ride.gd")


## Points the game's saved files (Ride.save_dir: the best times, the rider, the career) at the folder and
## returns it. Call it before the map loads; every test that keeps the Ride node has to.
static func saves() -> String:
	var tmp := OS.get_environment("TMPDIR")  # a sandbox may allow only its own
	var dir := (tmp if tmp != "" else OS.get_temp_dir()).path_join("skiattle_saves_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(dir)
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	Ride.save_dir = dir
	return dir
