extends "res://scripts/ride_mode.gd"
## A plain timed run and its Trick variant (P4). The ride owns the count, checkpoints and common finish; this format
## owns the finish wait, results and best-time persistence, using the same calls and order as before the split.

const Scoring = preload("res://scripts/scoring.gd")
const Bests = preload("res://scripts/bests.gd")
const Hud = preload("res://scripts/hud.gd")
const WholeFile = preload("res://scripts/whole_file.gd")
const FINISH_WAIT_S := 5.0  # s a Trick run crossed mid-trick waits for it to end: 3.5 times the 1.4 s of air off a charged jump (scoring.gd)

var finish_wait := -1.0  # s waiting past the line for a Trick run; below zero, not waiting


func result() -> bool:
	if ride.trick_run:
		_trick_finish()
		return true
	var key := best_key(ride.course)
	var assists: Array = ride.scoring.assists()
	var prev: float = Bests.read(ride.best, key, Bests.category(assists), INF)
	ride.new_best = ride.clock < prev and ride.missed == 0  # a run that missed a slalom's gate doesn't count
	if ride.new_best:
		Bests.keep(ride.best, key, assists, ride.clock)
		save_best()
	var no_goal := ""  # why a goal that counts this run's time doesn't count it (task Q2)
	if ride.missed == 0 and not ride.piloted:  # a run the keys drove all of, for the goals that ask for a time
		ride.career.drove(ride.progression.map + "/" + key, ride.clock)
	elif ride.missed == 0 and ride.progression.times_count(ride.course.name):
		no_goal = "\nP was on: no goal counts this time"
	ride.hud.middle.text = "%s\n%s%s\nEnter: again   Esc: runs" % [ride.course.name, Hud.results_line(ride.clock, prev, ride.missed, assists), no_goal]
	return true


## A Trick run that reaches the line mid-trick (in the air, on a rail or a wall, in a manual) waits for the trick to end,
## the owner's call of 2026-11-06: a landing's trick goes on the chain, which the rider reports the frame before this
## node sees it down (the rider ticks after it), a crash loses the chain, and finish() banks what is left and shows it.
## FINISH_WAIT_S past the line the run is in all the same, and a trick still going then pays nothing (_trick_finish()).
## Returns whether the finish waits this frame.
func waits_for_trick(delta: float) -> bool:
	if not ride.trick_run or ride.rider.sunk or not Scoring.Score.mid_trick(ride.rider):
		return false
	finish_wait = maxf(finish_wait, 0.0) + delta
	return finish_wait < FINISH_WAIT_S


## Rides a run's Trick variant: scored instead of timed.
func start_trick(c) -> void:
	ride.trick_run = true
	ride.start_run(c)


func score_mode() -> String:
	return "trick" if ride.trick_run else "race"


## A Trick run is in: the open chain banked, the best score kept, the medal by the run's length.
func _trick_finish() -> void:
	ride.scoring.score.bank()
	ride.scoring.update_hud()
	ride.scoring.closed = true  # a trick still going, past FINISH_WAIT_S, would open a chain nothing banks
	var total: int = ride.scoring.score.total
	var assists: Array = ride.scoring.assists()
	var key := Scoring.best_key(best_key(ride.course))
	var prev := int(Bests.read(ride.best, key, Bests.category(assists), 0))
	ride.new_best = total > prev
	if ride.new_best:
		Bests.keep(ride.best, key, assists, total, true)
		save_best()
	var medal := Events.medal_for_score(total, Scoring.medals_for(ride.course.length))
	ride.hud.middle.text = "%s: Trick\n%s points%s%s%s\nEnter: again   Esc: runs" % [ride.course.name, Scoring.comma(total), Bests.tag(assists),
			": %s medal" % medal if medal != "" else "", "   best!" if ride.new_best else "   best %s" % Scoring.comma(prev)]


## Best times are kept by run name on skis, as before D1, and by run and rider otherwise.
func best_key(c) -> String:
	return c.name if ride.profile == ride.profiles[0] else "%s [%s]" % [c.name, ride.profile.name]


func load_best() -> void:
	var d = WholeFile.read_json(ride.save_dir.path_join(ride.BEST_FILE))
	if d is Dictionary:
		ride.best = d
		Bests.migrate_boost_marks(ride.best)


func save_best() -> void:
	WholeFile.write(ride.save_dir.path_join(ride.BEST_FILE), JSON.stringify(ride.best))


func restart() -> void:
	ride.start_run(ride.course)


func hud(h) -> void:
	h.run_line(ride.course.name)
	h.progress_line()
	h.ghost_gap()
	h.positions.text = ""
	h.update_trick()


func ghost_key() -> String:
	return best_key(ride.course)
