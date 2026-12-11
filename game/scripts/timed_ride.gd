extends "res://scripts/ride_mode.gd"
## Ride mode for standard timed runs and their scored Trick variants.
##
## [code]ride.gd[/code] handles the start countdown, checkpoints, and shared
## finish transition. This mode handles the post-finish wait for mid-air tricks,
## result formatting, goal time tracking, and best-time/best-score persistence.

const Scoring = preload("res://scripts/scoring.gd")
const Bests = preload("res://scripts/bests.gd")
const Hud = preload("res://scripts/hud.gd")
const WholeFile = preload("res://scripts/whole_file.gd")

## Maximum seconds a Trick run crossed mid-trick waits for the trick to finish
## before finalizing (3.5 times the 1.4 s air time of a charged jump).
const FINISH_WAIT_S := 5.0

## Seconds spent waiting past the finish line on a Trick run, or negative when
## not waiting.
var finish_wait := -1.0


## Finalizes a timed or Trick run, persists any new personal best, and writes
## the result summary to the HUD.
func result() -> bool:
	var assists: Array = ride.scoring.assists()
	if ride.trick_run:
		ride.scoring.score.bank()
		ride.scoring.update_hud()
		ride.scoring.closed = true  # prevent any trick still active past FINISH_WAIT_S from opening an unbanked chain
		var total: int = ride.scoring.score.total
		var key := Scoring.best_key(best_key(ride.course))
		var prev := int(Bests.read(ride.best, key, Bests.category(assists), 0))
		ride.new_best = total > prev
		if ride.new_best:
			Bests.keep(ride.best, key, assists, total, true)
			save_best()
		var medal := Events.medal_for_score(total, Scoring.medals_for(ride.course.length))
		ride.hud.middle.text = "%s: Trick\n%s points%s%s%s\nEnter: again   Esc: runs" % [ride.course.name, Scoring.comma(total), Bests.tag(assists),
				": %s medal" % medal if medal != "" else "", "   best!" if ride.new_best else "   best %s" % Scoring.comma(prev)]
		return true
	var key := best_key(ride.course)
	var prev: float = Bests.read(ride.best, key, Bests.category(assists), INF)
	ride.new_best = ride.clock < prev and ride.missed == 0  # missed slalom gates invalidate the time
	if ride.new_best:
		Bests.keep(ride.best, key, assists, ride.clock)
		save_best()
	var no_goal := ""
	if ride.missed == 0 and not ride.piloted:  # manual runs count toward career time goals
		ride.career.drove(ride.progression.map + "/" + key, ride.clock)
	elif ride.missed == 0 and ride.progression.times_count(ride.course.name):
		no_goal = "\nP was on: no goal counts this time"
	ride.hud.middle.text = "%s\n%s%s\nEnter: again   Esc: runs" % [ride.course.name, Hud.results_line(ride.clock, prev, ride.missed, assists), no_goal]
	return true


## Advances the post-finish grace period when a Trick run crosses the finish
## line mid-trick (airborne, grinding, wall-riding, or in a manual).
##
## A clean landing adds to the active chain before finalizing, a crash drops
## the chain, and exceeding [constant FINISH_WAIT_S] finishes immediately
## without paying any ongoing trick. Returns true while waiting.
func waits_for_trick(delta: float) -> bool:
	if not ride.trick_run or ride.rider.sunk or not Scoring.Score.mid_trick(ride.rider):
		return false
	finish_wait = maxf(finish_wait, 0.0) + delta
	return finish_wait < FINISH_WAIT_S


## Starts the scored Trick variant of course [param c].
func start_trick(c) -> void:
	ride.trick_run = true
	ride.start_run(c)


## Returns [code]"trick"[/code] for Trick runs and [code]"race"[/code] for
## timed runs (where tricks charge the boost meter).
func score_mode() -> String:
	return "trick" if ride.trick_run else "race"


## Returns the persistence key for course [param c]: the plain course name on
## the default ski profile, or suffixed with the rider profile name otherwise.
func best_key(c) -> String:
	return c.name if ride.profile == ride.profiles[0] else "%s [%s]" % [c.name, ride.profile.name]


## Loads saved best times and scores from disk into [code]ride.best[/code],
## migrating legacy boosted entries if present.
func load_best() -> void:
	var d = WholeFile.read_json(ride.save_dir.path_join(ride.BEST_FILE))
	if d is Dictionary:
		ride.best = d
		Bests.migrate_boost_marks(ride.best)


## Writes [code]ride.best[/code] to the player's save directory.
func save_best() -> void:
	WholeFile.write(ride.save_dir.path_join(ride.BEST_FILE), JSON.stringify(ride.best))


## Restarts the current run from the start banner.
func restart() -> void:
	ride.start_run(ride.course)


## Updates the riding HUD [param h] with the course title, progress, ghost
## split, and trick line.
func hud(h) -> void:
	h.run_line(ride.course.name)
	h.progress_line()
	h.ghost_gap()
	h.positions.text = ""
	h.update_trick()


## Returns the ghost recording key for the current course and rider profile.
func ghost_key() -> String:
	return best_key(ride.course)
