extends "res://scripts/ride_mode.gd"
## A judged or timed event (task P4, out of scripts/ride.gd): a slopestyle or a big air rides its runs and takes simulated
## judges' scores (scripts/judging.gd), the best runs counting; a banked slalom or a timed event takes the faster of its
## timed runs, a run that misses a gate not counting. A freeride is a judged event with a face of its own
## (scripts/freeride_ride.gd), whose judges and runs are this file's too: the ride has one panel, as it had.

const Judging = preload("res://scripts/judging.gd")
const Features = preload("res://scripts/features.gd")
const Bests = preload("res://scripts/bests.gd")
const Hud = preload("res://scripts/hud.gd")

var judged                     # Events.Judged of the judged event being ridden, or its Events.TimedRuns
var panel                      # Judging: the judged event's judges
var _judge_spots: Array = []   # where the judged event's jumps land
var _timed_bests := {}         # a banked slalom's or timed event's runs so far: category -> [time, assists]


## The judges and where they watch, for a slopestyle, a big air and a freeride (seeded by ride.judge_seed, else a new seed
## each event); the runs it takes.
func start(e: Dictionary, c):
	if e.format in ["slopestyle", "big_air", "freeride"]:
		panel = Judging.new(ride.judge_seed if ride.judge_seed >= 0 else randi(), ride.career.tricks)
		_judge_spots = Judging.landings_of(Features.load_data(), e.format.replace("_", " "))
	ride.stage = "run"
	if e.format in ["banked_slalom", "timed"]:
		judged = Events.TimedRuns.new(Events.RUNS[e.format])
		return c
	judged = Events.Judged.new(e.format, ride.score_hook)
	return ridden_line(e, c)


## Scores a judged run (ride.gd's score_hook, unless a test scripts its own).
func judge(run: Dictionary) -> Variant:
	return panel.score(run)


func watch():
	return Judging.Watch.new(_judge_spots) if judged is Events.Judged else null


func stage_name() -> String:
	var k: int = mini(judged.runs.size() + (0 if ride.state == ride.State.DONE else 1), judged.needed)
	return "run %d of %d" % [maxi(k, 1), judged.needed] if judged.needed > 1 else "run"


func result() -> bool:
	return _judged_run()


## The pause's Restart: the run again.
func restart() -> void:
	ride.start_stage()


## A judged run scored by the hook; after the last run the event's score and medal. Returns whether that was the last.
func _judged_run() -> bool:
	var e: Dictionary = ride.active_event
	if e.format in ["banked_slalom", "timed"]:
		return _timed_run()
	var player_finish: float = ride.player_finish
	var run: Dictionary = ride.scoring.watch.run(e.format, judged.runs.size() + 1)
	run.merge({"event": e.id, "time_s": player_finish, "landings": ride.rider.landings.duplicate(true),
			"trick": Judging.main_trick(run.airs), "assists": ride.scoring.assists()})
	var score = judged.add(run)
	if e.format == "freeride":
		ride.career.keep(e.id, "time_s", player_finish, false, ride.scoring.assists())
	var head := stage_name()
	var line := "%s %s: %s" % [head.left(1).to_upper() + head.substr(1), Hud.time(player_finish),
			"%.2f points%s" % [score, Judging.panel_line(panel.last)] if score != null else "no score"]
	if not judged.done():
		ride.career.save()
		ride.hud.middle.text = line
		return false
	var total = judged.result()
	var medal := Events.medal_for_score(total, e.get("medals", {}))
	var counted: Dictionary = judged.by_category()
	for assists: Array in [[], counted.how]:  # a score and a medal for each category, by the runs that count for it
		var score_of = counted[Bests.category(assists)]
		if score_of != null:
			ride.career.keep(e.id, "score", score_of, true, assists)
			var won := Events.medal_for_score(score_of, e.get("medals", {}))
			if won != "":
				ride.career.award(e.id, won, assists)
	ride.hud.middle.text = "%s\n%s%s" % [line, "%.2f points" % total if total != null else "No score",
			": %s medal" % medal if medal != "" else ""]
	return true


## A run of a banked slalom or a timed event: its time counts unless it missed a gate, and the event's result
## is the faster of the runs that count, kept for the rider it was ridden on. Each category has its own time and medal,
## by its fastest run, as a judged event's do (the owner's call of 2026-11-06): a clean gold-pace run keeps its clean gold
## beside a faster boosted run's assisted one. Returns whether that was the last run.
func _timed_run() -> bool:
	var player_finish: float = ride.player_finish
	var missed: int = ride.missed
	judged.add(player_finish, missed)
	if missed == 0:
		var cat: String = Bests.category(ride.scoring.assists())
		if player_finish < _timed_bests.get(cat, [INF])[0]:
			_timed_bests[cat] = [player_finish, ride.scoring.assists()]
	var head := stage_name()
	var line := "%s %s%s" % [head.left(1).to_upper() + head.substr(1), Hud.time(player_finish),
			"   missed %d of %d gates: disqualified" % [missed, ride.course.gates.size()] if missed > 0 else ""]
	if not judged.done():
		ride.career.save()
		ride.hud.middle.text = line
		return false
	var top: float = judged.best()
	var id: String = ride.career_id(ride.active_event, ride.event_rider)
	var limits: Dictionary = ride.active_event.get("medals_s", {})
	for cat: String in _timed_bests:
		var t: float = _timed_bests[cat][0]
		ride.career.keep(id, "time_s", t, false, _timed_bests[cat][1])
		var won := Events.medal_for_time(t, limits)
		if won != "":
			ride.career.award(id, won, _timed_bests[cat][1])
	var medal := Events.medal_for_time(top, limits)
	ride.hud.middle.text = "%s\n%s%s" % [line, ("The faster run: %s" if judged.needed > 1 else "Time: %s") % Hud.time(top) if top < INF else "No run counts",
			": %s medal" % medal if medal != "" else ""]
	return true


## The runs and the judges let go (end_event() cleared them on every end; only this file's events set them). Where the
## jumps land stays till the next judged event, as it did.
func end() -> void:
	_timed_bests = {}
	judged = null
	panel = null
