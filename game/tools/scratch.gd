## Where a test's saved files go, so a gate never touches the player's: an empty folder of this process's
## own under the temp folder, so two gates at once don't share it.
extends RefCounted

const Ride = preload("res://scripts/ride.gd")
const Goals = preload("res://scripts/goals.gd")


## Points the game's saved files (Ride.save_dir: the best times, the rider, the career) at the folder and
## returns it. Call it before the map loads; every test that keeps the Ride node has to. The folder starts in Free mode,
## where the goals close nothing (scripts/goals.gd), as every test from before Q2 rides; career starts it as a new
## player's does, in Career mode, with nothing in it.
static func saves(career := false) -> String:
	var tmp := OS.get_environment("TMPDIR")  # a sandbox may allow only its own
	var dir := (tmp if tmp != "" else OS.get_temp_dir()).path_join("skiattle_saves_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(dir)
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	Ride.save_dir = dir
	if not career:
		var f := FileAccess.open(dir.path_join(Ride.RIDER_FILE), FileAccess.WRITE)
		f.store_string(JSON.stringify({"mode": Goals.FREE}))
		f.close()
	return dir
