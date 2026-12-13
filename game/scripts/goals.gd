extends RefCounted
## Career progression goals and unlock rules for maps, rider profiles, and the helicopter.
##
## Maps unlock sequentially like peaks in SSX 3: completing any one goal on a map
## opens the bus to the next map. Earning medals across distinct events unlocks
## additional rider profiles (starting with the snowboard), and completing any
## Seattle goal opens free-ride helicopter drops. Goal definitions live in
## events.json's "goals" block and are evaluated against the career save
## (Events.Career), manually driven run times, the spot book, and discovered
## secret buildings.
##
## Career mode enforces locks, while Free mode opens every map, profile, and the
## helicopter (saved alongside rider selection in rider.json, defaulting to
## Career). Goals met in either mode are permanently recorded in Career.goals
## with their completion timestamp so later data rebuilds never re-lock content.
## Only Career mode announces newly completed goals on the results screen.
##
## Supported goal kinds (each an entry in a map's "goals" array in events.json):
##   - medals: earn any medal (clean or assisted) in every listed event.
##   - spots: discover strictly more than share_pct % of reachable street spots
##     (filtered by "how") plus at least the required number of secret buildings.
##   - time: complete the named course under under_s on any profile with manual
##     controls throughout (recorded in Career.driven, excluding autopilot runs).
##   - score: achieve at least at_least points in the named event (numeric score
##     or a medal tier name resolving to that event's threshold).
##   - every_run: record a manually driven time on every run of the goal's map.

const Bests = preload("res://scripts/bests.gd")
const Hud = preload("res://scripts/hud.gd")
const Scoring = preload("res://scripts/scoring.gd")
const WholeFile = preload("res://scripts/whole_file.gd")

## Saved mode string for Career mode (locks enforced) in rider.json.
const CAREER := "career"
## Saved mode string for Free mode (all maps, profiles, and helicopter unlocked) in rider.json.
const FREE := "free"
## Valid medal tier names (mirrored from Events.MEDALS to avoid a cyclic preload).
const MEDALS := ["gold", "silver", "bronze"]
## English ordinal words for small medal unlock counts in profile_goal().
const ORDINALS := ["first", "second", "third", "fourth", "fifth"]


## Evaluates map, profile, and helicopter unlock state for the active map against a career save.
class Progression:
	## Deep copy of events.json's goals block ({about, maps, profiles, heli}).
	var data := {}
	## Map from event ID to its events.json dictionary.
	var events := {}
	## Map from map key to display venue name (from events.json's venues).
	var venues := {}
	## Active Events.Career save instance evaluated and updated by this progression tracker.
	var career
	## Rider profile entries in menu order (index 0 is always unlocked).
	var profiles: Array = []
	## Key of the currently loaded map (e.g. "seattle", "stevens", "crystal", "baker").
	var map := "seattle"
	## Course list on the currently loaded map, used to evaluate every_run goals.
	var courses: Array = []
	## Active map's SpotBook instance, or null on maps without a spot book.
	var book
	## Survival.CityWorld geometry helper used to test spot reachability, or null.
	var world
	## File path where discovered secret buildings are stored (Secrets.save_path).
	var secrets_path := ""
	## True in Career mode (locks enforced), false in Free mode (everything open).
	var career_mode := true

	## Returns the integer spot count strictly exceeding share_pct % of reachable spots.
	## Uses integer math so 30% of 1,310 requires 394 rather than 393.
	static func spots_needed(reachable: int, share_pct: int) -> int:
		return reachable * share_pct / 100 + 1

	## Counts distinct events holding at least one clean or assisted medal in medals.
	static func medal_count(medals: Dictionary) -> int:
		var ids := {}
		for k: String in medals:
			if k.begins_with(Bests.HOW_PREFIX) or not String(medals[k]) in MEDALS:
				continue
			ids[k.trim_prefix(Bests.ASSISTED_PREFIX)] = true
		return ids.size()

	## Returns the number of secret buildings recorded in the JSON file at path.
	static func secrets_found(path: String) -> int:
		var d = WholeFile.read_json(path)
		return d.get("found", {}).size() if d is Dictionary and d.get("found") is Dictionary else 0

	## Builds all Career.driven lookup keys for run on on_map across every profile in riders.
	## The first profile uses "<map>/<run>" and subsequent profiles use "<map>/<run> [<profile>]".
	static func driven_keys(on_map: String, run: String, riders: Array) -> Array:
		var out := []
		for i in riders.size():
			out.append("%s/%s" % [on_map, run if i == 0 else "%s [%s]" % [run, riders[i].name]])
		return out

	## Initializes progression metadata from parsed events_data and tags each goal with its map key.
	func _init(events_data: Dictionary) -> void:
		data = events_data.get("goals", {}).duplicate(true)
		venues = events_data.get("venues", {})
		for e in events_data.get("events", []):
			events[e.id] = e
		for r in rows():
			for g: Dictionary in r.goals:
				g.map = r.map

	## Returns all map progression rows that define goals, in events.json order.
	func rows() -> Array:
		return data.get("maps", []).filter(func(r: Dictionary) -> bool: return r.has("goals"))

	## Returns the map row whose goals unlock map key, or {} if key has no prerequisite row.
	func row_opening(key: String) -> Dictionary:
		for r in rows():
			if r.opens == key:
				return r
		return {}

	## Returns true if goal g has been recorded as met in career.goals.
	func met(g: Dictionary) -> bool:
		return career.goals.has(g.id)

	## Returns true if map key is unlocked by completed career goals (ignoring career_mode).
	## Maps without a prerequisite (such as Seattle) are always open, and later maps require
	## their prerequisite map to be open with at least one of its goals met.
	func opened(key: String) -> bool:
		var r := row_opening(key)
		if r.is_empty():
			return true
		return opened(r.map) and r.goals.any(met)

	## Returns true if the bus to map key can be boarded (always true in Free mode).
	func map_open(key: String) -> bool:
		return not career_mode or opened(key)

	## Returns true if free-ride helicopter drops are unlocked (always true in Free mode).
	func heli_open() -> bool:
		var on: String = data.get("heli", "")
		if not career_mode or on == "":
			return true
		for r in rows():
			if r.map == on:
				return r.goals.any(met)
		return true

	## Returns the medal count required to unlock equipment profile kind, or 0 if always open.
	func medals_for(kind: String) -> int:
		for p in data.get("profiles", []):
			if p.kind == kind:
				return int(p.medals)
		return 0

	## Returns true if equipment profile kind is unlocked (always true in Free mode).
	func profile_open(kind: String) -> bool:
		return not career_mode or medal_count(career.medals) >= medals_for(kind)

	## Returns a short unlock hint for locked profile kind (e.g. "your first medal opens it").
	func profile_goal(kind: String) -> String:
		var n := medals_for(kind)
		return "your %s medal opens it" % (ORDINALS[n - 1] if n <= ORDINALS.size() else "%dth" % n)

	## Returns a multi-line explanation of the goals needed to open map key, or "" if already open.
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

	## Returns the display venue name for map key, falling back to key itself.
	func venue(key: String) -> String:
		return String(venues.get(key, key))

	## Evaluates all unmet goals and locked profiles, persists newly met entries to career,
	## and returns unlock announcement lines (empty in Free mode where nothing was locked).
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
		return said if career_mode else []  # Free mode locks nothing, so it suppresses unlock banners.

	## Evaluates whether goal g's live criteria are currently satisfied by the career and world state.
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

	## Returns the fastest manually driven time for run on on_map across all profiles, or INF.
	func best_time(on_map: String, run: String) -> float:
		var top := INF
		for k in driven_keys(on_map, run, profiles):
			top = minf(top, float(career.driven.get(k, INF)))
		return top

	## Returns the highest recorded score for event id across clean and assisted categories, or -INF.
	func best_score(id: String) -> float:
		var b: Dictionary = career.best.get(id, {})
		return maxf(float(b.get("score", -INF)), float(b.get(Bests.key_in("score", Bests.ASSISTED), -INF)))

	## Resolves the target point threshold for a "score" goal (numeric value or medal tier name).
	func score_needed(g: Dictionary) -> float:
		var at = g.at_least
		return float(events.get(g.event, {}).get("medals", {}).get(at, INF)) if at is String else float(at)

	## Returns true if an unmet Career goal on the current map depends on a manual time for run.
	## Used to warn the player when autopilot prevented a timed run from counting toward a goal.
	func times_count(run: String) -> bool:
		if not career_mode:
			return false
		for r in rows():
			for g: Dictionary in r.goals:
				if not met(g) and g.map == map and (g.kind == "every_run" or g.kind == "time" and g.course == run):
					return true
		return false

	## Returns the number of courses on the current map that have a manually driven best time.
	func runs_timed() -> int:
		return courses.filter(func(c) -> bool: return best_time(map, c.name) < INF).size()

	## Formats goal g as a human-readable description, optionally appending live progress.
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
