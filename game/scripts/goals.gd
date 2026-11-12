extends RefCounted
## The career's goals (task Q2, docs/GAME_LOOP.md section 3): each map is a peak opened SSX 3's way, any one of its goals
## opening the next map's bus ("Ten hours"); medals open the rider profiles, the snowboard first; and the city's goal opens
## the heli ("Rewards"). The goals are data, events.json's goals block. This file reads them against the career file
## (Events.Career), the runs the keys drove, the spot book and the secret buildings found, and needs no map of its own: ride.gd keeps
## a Progression for the map it is on, and the run picker (run_picker.gd) shows what it closes and the goals that open it.
##
## Career mode closes what a goal opens; Free mode opens everything, as SSX Tricky's Single Event stands beside its World
## Circuit, the one mode that unlocks tracks [MAN-T]. The switch is kept with the rider pick (ride.gd's rider.json) and
## starts in Career. In either mode a goal met goes in the career file (Career.goals) with the time it was met, and stays
## met: a rebuilt spot book, or a run's bests moving, closes nothing again. Only Career says so, on the results line.
##
## The goal kinds, each a row of a map's "goals" in events.json:
##   - medals: a medal, clean or assisted (Career.best_medal()), in each of its events.
##   - spots: more than share_pct % of the spot book's reachable spots found (spot_book.gd's reachable_count(), whose
##     count comes from the map), by the ways listed in "how", and secrets secret buildings found (scripts/secrets.gd).
##   - time: a time on its course under under_s, on any rider and in either category, on a run the keys drove all of
##     (Career.driven): beating the autopilot's time with P on would be the autopilot's.
##   - score: a best score in its event, in either category, of at least at_least: a number, or a medal's name for that
##     medal's threshold in the event.
##   - every_run: a time on every run of its map, on any rider, each on a run the keys drove all of; it can only be met
##     there, where the runs are. Career.driven keys a run by its map, as two maps share run names.

const Bests = preload("res://scripts/bests.gd")
const Hud = preload("res://scripts/hud.gd")
const Scoring = preload("res://scripts/scoring.gd")
const WholeFile = preload("res://scripts/whole_file.gd")

const CAREER := "career"  # the switch's two values in rider.json's "mode"
const FREE := "free"
const MEDALS := ["gold", "silver", "bronze"]  # Events.MEDALS: this file is loaded by events.gd's readers, not by it
const ORDINALS := ["first", "second", "third", "fourth", "fifth"]


## One map's progression: what its goals have opened, read against the career, for the ride on the map it is on.
class Progression:
	var data := {}               # events.json's goals block: {about, maps: [{map, opens, goals} or {map, finale}], profiles, heli}
	var events := {}             # event id -> its events.json entry
	var venues := {}             # map key -> its name (events.json's venues)
	var career                   # Events.Career
	var profiles: Array = []     # the rider profiles in the menu's order (ride.gd's profiles), the first always open
	var map := "seattle"         # the map the ride is on
	var courses: Array = []      # its runs, for every_run
	var book                     # its spot book (scripts/spot_book.gd), or null off the city
	var world                    # Survival.CityWorld for the book's reach rule, or null
	var secrets_path := ""       # where the secret buildings found are kept (Secrets.save_path)
	var career_mode := true      # the switch: true closes what the goals open

	## How many spots the goal asks for out of reachable: more than share_pct % of them, as SSX 3's "collect more than 30% of
	## the Crystals" [MAN-3]. In whole numbers, so 30 % of 1,310 asks for 394, not 393.
	static func spots_needed(reachable: int, share_pct: int) -> int:
		return reachable * share_pct / 100 + 1

	## The distinct events with a medal in a career's medals, either category: what opens the profiles.
	static func medal_count(medals: Dictionary) -> int:
		var ids := {}
		for k: String in medals:
			if k.begins_with(Bests.HOW_PREFIX) or not String(medals[k]) in MEDALS:
				continue
			ids[k.trim_prefix(Bests.ASSISTED_PREFIX)] = true
		return ids.size()

	## The secret buildings found, from the file scripts/secrets.gd keeps them in ({"found": {id: {unix}}}).
	static func secrets_found(path: String) -> int:
		var d = WholeFile.read_json(path)
		return d.get("found", {}).size() if d is Dictionary and d.get("found") is Dictionary else 0

	## Every key a run on map can sit under in Career.driven, one for each rider: the map, then the run's best_key()
	## (timed_ride.gd), its name on the first profile, its name and the rider's after it on the others.
	static func driven_keys(on_map: String, run: String, riders: Array) -> Array:
		var out := []
		for i in riders.size():
			out.append("%s/%s" % [on_map, run if i == 0 else "%s [%s]" % [run, riders[i].name]])
		return out

	## Each goal also knows its row's map, as "map", which every_run reads.
	func _init(events_data: Dictionary) -> void:
		data = events_data.get("goals", {}).duplicate(true)
		venues = events_data.get("venues", {})
		for e in events_data.get("events", []):
			events[e.id] = e
		for r in rows():
			for g: Dictionary in r.goals:
				g.map = r.map

	## The map rows that have goals, in events.json's order.
	func rows() -> Array:
		return data.get("maps", []).filter(func(r: Dictionary) -> bool: return r.has("goals"))

	## The row whose goals open the bus to map key, or {}.
	func row_opening(key: String) -> Dictionary:
		for r in rows():
			if r.opens == key:
				return r
		return {}

	## Whether a goal has been met, as the career file keeps it.
	func met(g: Dictionary) -> bool:
		return career.goals.has(g.id)

	## Whether the bus to map key is open by the goals, whatever the switch says: Seattle always, another map once a goal
	## of the map before it is met and that map is open itself, so the peaks open in order.
	func opened(key: String) -> bool:
		var r := row_opening(key)
		if r.is_empty():
			return true
		return opened(r.map) and r.goals.any(met)

	## Whether the bus to map key boards: in Free mode always, in Career once the goals open it.
	func map_open(key: String) -> bool:
		return not career_mode or opened(key)

	## Whether the heli flies (R3): in Free mode always, in Career once a goal of the map events.json names is met.
	func heli_open() -> bool:
		var on: String = data.get("heli", "")
		if not career_mode or on == "":
			return true
		for r in rows():
			if r.map == on:
				return r.goals.any(met)
		return true

	## How many medals this profile kind needs, 0 for none (skis, or a kind the goals don't list).
	func medals_for(kind: String) -> int:
		for p in data.get("profiles", []):
			if p.kind == kind:
				return int(p.medals)
		return 0

	func profile_open(kind: String) -> bool:
		return not career_mode or medal_count(career.medals) >= medals_for(kind)

	## Why a closed profile is closed: "your first medal opens it".
	func profile_goal(kind: String) -> String:
		var n := medals_for(kind)
		return "your %s medal opens it" % (ORDINALS[n - 1] if n <= ORDINALS.size() else "%dth" % n)

	## Why the bus to route key is closed, or "" when it boards: the goals that open it, one to a line, with how far the
	## career has got on each.
	func closed_why(key: String) -> String:
		if map_open(key):
			return ""
		var r := row_opening(key)
		var lines := PackedStringArray()
		if not opened(r.map):
			lines.append("Opens after the bus to %s, with any one of its goals:" % venue(r.map))
		else:
			lines.append("Opens with any one of %s's goals:" % venue(r.map))
		for g: Dictionary in r.goals:
			lines.append("  · %s" % goal_text(g))
		return "\n".join(lines)

	func venue(key: String) -> String:
		return String(venues.get(key, key))

	## Checks every goal not yet met against the career, keeps those now met in the career file, and returns what they
	## open, a line each, for the results line of the run that met them. A profile opened by a medal says so too, once.
	func check() -> Array:
		var said := []
		for r in rows():
			for g: Dictionary in r.goals:
				if met(g) or not now_met(g):
					continue
				career.goals[g.id] = {"t": int(Time.get_unix_time_from_system())}
				var opens := " The bus to %s is open." % venue(r.opens) if opened(r.opens) else \
						" The bus to %s opens once %s's does." % [venue(r.opens), venue(r.map)]
				if r.map == data.get("heli", ""):
					opens += " The heli is open: H in a free-ride."
				said.append("Goal met: %s.%s" % [goal_text(g, false), opens])
		for p in profiles.slice(1):
			var key: String = "profile_" + p.kind
			if medals_for(p.kind) > 0 and not career.goals.has(key) and medal_count(career.medals) >= medals_for(p.kind):
				career.goals[key] = {"t": int(Time.get_unix_time_from_system())}
				said.append("The %s is open: pick it over the runs." % String(p.name).to_lower())
		if not said.is_empty():
			career.save()
		return said if career_mode else []  # Free closed nothing, so opens nothing

	## Whether goal g is met now, by what the career, the bests, the spot book and the secrets hold.
	func now_met(g: Dictionary) -> bool:
		match g.kind:
			"medals":
				return g.events.all(func(id: String) -> bool: return career.best_medal(id) != "")
			"spots":
				if book == null or world == null:
					return false
				return book.count(g.get("how", [])) >= spots_needed(book.reachable_count(world), int(g.share_pct)) \
						and secrets_found(secrets_path) >= int(g.get("secrets", 0))
			"time":
				return best_time(g.map, g.course) < float(g.under_s)
			"score":
				return best_score(g.event) >= score_needed(g)
			"every_run":
				return map == g.map and not courses.is_empty() and runs_timed() == courses.size()
		return false

	## The fastest the keys drove a run on map, any rider, either category, or INF.
	func best_time(on_map: String, run: String) -> float:
		var top := INF
		for k in driven_keys(on_map, run, profiles):
			top = minf(top, float(career.driven.get(k, INF)))
		return top

	## The best score in an event, either category, or -INF.
	func best_score(id: String) -> float:
		var b: Dictionary = career.best.get(id, {})
		return maxf(float(b.get("score", -INF)), float(b.get(Bests.key_in("score", Bests.ASSISTED), -INF)))

	func score_needed(g: Dictionary) -> float:
		var at = g.at_least
		return float(events.get(g.event, {}).get("medals", {}).get(at, INF)) if at is String else float(at)

	## Whether a goal not yet met, in Career, would count a time on this map's run of that name: the results line says when
	## P kept it from counting (timed_ride.gd).
	func times_count(run: String) -> bool:
		if not career_mode:
			return false
		for r in rows():
			for g: Dictionary in r.goals:
				if not met(g) and g.map == map and (g.kind == "every_run" or g.kind == "time" and g.course == run):
					return true
		return false

	## How many of this map's runs the keys have driven.
	func runs_timed() -> int:
		return courses.filter(func(c) -> bool: return best_time(map, c.name) < INF).size()

	## Goal g as a line: what it asks, and with progress how far the career has got.
	func goal_text(g: Dictionary, progress := true) -> String:
		match g.kind:
			"medals":
				var names: Array = g.events.map(func(id: String) -> String: return String(events.get(id, {}).get("name", id)))
				var held: int = g.events.filter(func(id: String) -> bool: return career.best_medal(id) != "").size()
				return "a medal in each of %s%s" % [_list(names), " (%d of %d)" % [held, names.size()] if progress else ""]
			"spots":
				var secrets := int(g.get("secrets", 0))
				var said := "more than %d %% of the reachable street spots" % int(g.share_pct)
				if book != null and world != null:
					var reachable: int = book.reachable_count(world)
					said = "more than %d %% of the %s reachable street spots (%s%s)" % [int(g.share_pct), Scoring.comma(reachable),
							Scoring.comma(spots_needed(reachable, int(g.share_pct))),
							", %s found" % Scoring.comma(book.count(g.get("how", []))) if progress else ""]
				if secrets > 0:
					said += " and %s" % ("a secret building" if secrets == 1 else "%d secret buildings" % secrets)
					if progress:
						said += " (%d found)" % secrets_found(secrets_path)
				return said
			"time":
				var t := best_time(g.map, g.course)
				return "%s under %s, the autopilot's time, with P off%s" % [g.course, Hud.time(float(g.under_s)),
						" (best %s)" % Hud.time(t) if progress and t < INF else ""]
			"score":
				var s := best_score(g.event)
				return "%s at %.0f points or more%s" % [events.get(g.event, {}).get("name", g.event), score_needed(g),
						" (best %.2f)" % s if progress and s > -INF else ""]
			"every_run":
				var here: bool = map == g.map and not courses.is_empty()
				return "every run at %s timed with P off%s" % [venue(g.map),
						" (%d of %d)" % [runs_timed(), courses.size()] if progress and here else ""]
		return String(g.get("id", "?"))

	static func _list(names: Array) -> String:
		if names.size() < 2:
			return "".join(PackedStringArray(names))
		return "%s and %s" % [", ".join(PackedStringArray(names.slice(0, -1))), names[-1]]

