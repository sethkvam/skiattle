extends "res://scripts/ride_mode.gd"
## Ride mode for judged events (slopestyle, big air) and multi-run timed events
## (banked slalom, timed).
##
## Judged events score each run through a simulated panel
## ([code]judging.gd[/code]) and keep the best runs according to format rules.
## Timed events keep the fastest clean-gate run per assist category. Freeride
## events ([code]freeride_ride.gd[/code]) also share this mode's panel and run
## tracker so all judged formats behave consistently.

const Judging = preload("res://scripts/judging.gd")
const Features = preload("res://scripts/features.gd")
const Bests = preload("res://scripts/bests.gd")
const Hud = preload("res://scripts/hud.gd")

## Active run aggregator ([code]Events.Judged[/code] or [code]Events.TimedRuns[/code]).
var judged
## Simulated judging panel ([code]Judging[/code]) for the current judged event.
var panel
var _judge_spots: Array = []   # landing zones watched by the judges
var _timed_bests := {}         # assist category -> [best_time_s, assists] across runs


## Creates the judging panel and run tracker for event [param e] on course
## [param c], and returns the course segment to ride.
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


## Default scoring callback for [code]ride.score_hook[/code], delegating to the
## active judging panel.
func judge(run: Dictionary) -> Variant:
	return panel.score(run)


## Returns a new [code]Judging.Watch[/code] for judged events, or null for timed
## events.
func watch():
	return Judging.Watch.new(_judge_spots) if judged is Events.Judged else null


## Returns the current run indicator (such as [code]"run 1 of 2"[/code]) for
## HUD titles and result lines.
func stage_name() -> String:
	var k: int = mini(judged.runs.size() + (0 if ride.state == ride.State.DONE else 1), judged.needed)
	return "run %d of %d" % [maxi(k, 1), judged.needed] if judged.needed > 1 else "run"


## Scores or records the completed run, updates career records and medals on the
## final run, and returns true when no more runs remain.
func result() -> bool:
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
	for assists: Array in [[], counted.how]:  # record score and medal separately for clean and assisted categories
		var score_of = counted[Bests.category(assists)]
		if score_of != null:
			ride.career.keep(e.id, "score", score_of, true, assists)
			var won := Events.medal_for_score(score_of, e.get("medals", {}))
			if won != "":
				ride.career.award(e.id, won, assists)
	ride.hud.middle.text = "%s\n%s%s" % [line, "%.2f points" % total if total != null else "No score",
			": %s medal" % medal if medal != "" else ""]
	return true


## Restarts the current run on pause-menu Restart.
func restart() -> void:
	ride.start_stage()


# Records a banked-slalom or timed-event run, keeping the best time and medal
# per assist category so a clean run is never overwritten by an assisted one.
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


## Clears run history and the judging panel when the event ends.
func end() -> void:
	_timed_bests = {}
	judged = null
	panel = null
