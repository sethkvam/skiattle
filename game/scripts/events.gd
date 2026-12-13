extends RefCounted
## Event definitions, scoring rules, knockout brackets, off-camera ground strips,
## and career persistence.
##
## Events pair a course on the map with a competition format loaded from
## res://events.json. This script holds all format rules, cross knockout logic,
## career save management, and terrain heightmap strips for off-camera rivals.
##
## Supported event formats:
##   - timed: single run against the clock with time-based medals.
##   - cross: timed qualification seeding a knockout bracket (FIS ICR 5501.1.1).
##     Heats of HEAT riders advance their top THROUGH finishers (ICR 5102.1.2.1,
##     5502.1) down to a big final and small final (ICR 5702.1). Medals go by
##     big-final place against rival bots (scripts/rivals.gd).
##   - race: single run against three rivals, ordered by finish line crossing
##     and then distance reached. Medals go by place.
##   - slopestyle: best of 2 judged runs counts (ICR 3502.1).
##   - big_air: best 2 of 3 jumps with distinct tricks count (ICR 3502.3.1).
##   - freeride: single judged run from start gate to finish arch with no fixed
##     course line or off-course reset.
##   - biathlon: three ski loops with two five-shot bouts and penalty laps for
##     misses (scripts/biathlon.gd). Medals go by total time.
##   - banked_slalom: two timed runs where the faster counts and any missed gate
##     disqualifies the run (Mt. Baker Legendary Banked Slalom rules).
##   - survival: endless ride under escalating zombie waves with automatic guns
##     (scripts/survival.gd). Medals go by survival time.
##
## Judged formats accept scores from a callable hook (scripts/judging.gd) and
## award medals against event thresholds on the 0 to 100 judge scale (0 to 200
## for big air's two counted jumps).

const Bests = preload("res://scripts/bests.gd")
const WholeFile = preload("res://scripts/whole_file.gd")

## Resource path to the default events configuration JSON file.
const FILE := "res://events.json"
## Number of riders per heat in a ski/board cross knockout bracket.
const HEAT := 4
## Number of top finishers advancing from each cross heat.
const THROUGH := 2
## Default number of runs per multi-run or single-run event format.
const RUNS := {"slopestyle": 2, "big_air": 3, "freeride": 1, "banked_slalom": 2, "timed": 1}
## Lateral half-width in metres around the course line that counts as clearing a slalom gate.
const SLALOM_HALF_W := 5.0
## Medal tier names ordered from highest to lowest.
const MEDALS := ["gold", "silver", "bronze"]
## Rider ID representing the local player in brackets and fields.
const PLAYER := "you"
## Terrain cells per side for each collision heightmap chunk in ground_strip().
const GROUND_CHUNK := 16
## Standard deviation in seconds of a rival's random day-of-race form in simulated heats.
const FORM_S := 1.0

## Active file path for the player's career JSON save. Overridden by ride.gd's save_dir.
static var career_path := "user://career.json"


## Loads and parses an events JSON file, returning a default empty structure on failure.
## Expected top-level keys: about, venues, cross_field, about_rivals, rivals, race_rivals, events.
static func load_file(path := FILE) -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	return d if d is Dictionary else {"venues": {}, "cross_field": {}, "events": []}


## Builds the cross competition field: the player followed by rivals up to cfg.riders (default 16).
static func field(cfg: Dictionary, rivals: Array) -> Array:
	var out := [{"id": PLAYER, "name": "You"}]
	out.append_array(rivals.slice(0, int(cfg.get("riders", 16)) - 1))
	return out


## Extracts the sub-course of course c spanning arc lengths s0 to s1, preserving skim windows.
static func slice(c, s0: float, s1: float):
	var o = c.get_script().new()
	o.name = c.name
	o.kind = c.kind
	o.rating = c.rating
	o.points.append(c.point_at(s0))
	for i in c.points.size():
		if c.s[i] > s0 + 0.01 and c.s[i] < s1 - 0.01:
			o.points.append(c.points[i])
	o.points.append(c.point_at(s1))
	for w in c.skim:
		if w[1] > s0 and w[0] < s1:
			o.skim.append([maxf(w[0] - s0, 0.0), minf(w[1], s1) - s0])
	o._measure()
	return o


## Builds a StaticBody3D of terrain heightmap chunks covering within half_w metres of course c.
##
## Terrain3D only generates collision within 64 m of the camera, which leaves
## distant heat rivals without ground. Each GROUND_CHUNK-cell HeightMapShape3D
## is mirrored along X to match Terrain3D's cell diagonal split exactly. Chunks
## containing terrain holes (NaN heights) are omitted.
static func ground_strip(terrain: Node, c, half_w: float) -> StaticBody3D:
	var vs: float = terrain.vertex_spacing
	var size := GROUND_CHUNK * vs
	var cells := {}
	var t := 0.0
	while t <= c.length + size:
		var p: Vector3 = c.point_at(t)
		var dx := -half_w
		while dx <= half_w + 0.01:
			var dz := -half_w
			while dz <= half_w + 0.01:
				cells[Vector2i(floori((p.x + dx) / size), floori((p.z + dz) / size))] = true
				dz += size * 0.5
			dx += size * 0.5
		t += size * 0.5
	var body := StaticBody3D.new()
	body.name = "EventGround"
	body.collision_layer = 1
	body.collision_mask = 0
	var n := GROUND_CHUNK + 1
	for k: Vector2i in cells:
		var data := PackedFloat32Array()
		data.resize(n * n)
		var hole := false
		for j in n:
			for i in n:
				var h: float = terrain.data.get_height(Vector3((k.x * GROUND_CHUNK + i) * vs, 0.0,
						(k.y * GROUND_CHUNK + j) * vs))
				hole = hole or is_nan(h)
				data[j * n + n - 1 - i] = h
		if hole:
			continue
		var hm := HeightMapShape3D.new()
		hm.map_width = n
		hm.map_depth = n
		hm.map_data = data
		var cs := CollisionShape3D.new()
		cs.shape = hm
		cs.transform = Transform3D(Basis.from_scale(Vector3(-vs, 1.0, vs)), Vector3((k.x + 0.5) * size, 0.0,
				(k.y + 0.5) * size))
		body.add_child(cs)
	return body


## Ranks riders by their highest single run score, breaking ties by subsequent runs (ICR 3502.1).
## scores maps rider name to an Array of run scores. Returns [{rider, score, runs}] best first.
static func rank_best_of(scores: Dictionary) -> Array:
	var out := []
	for r in scores:
		var runs: Array = scores[r].duplicate()
		runs.sort()
		runs.reverse()
		out.append({"rider": r, "score": runs[0] if not runs.is_empty() else 0.0, "runs": scores[r], "key": runs})
	out.sort_custom(func(a, b): return _ahead(a.key, b.key, a.rider, b.rider))
	for o in out:
		o.erase("key")
	return out


## Computes the big air total from the best two jumps with distinct tricks (ICR 3502.3.1).
## jumps is an Array of {trick, score}. Returns {score, counted: [indices]}.
## When no two jumps have different tricks, only the single highest-scoring jump counts.
static func best_two_different(jumps: Array) -> Dictionary:
	var best := -INF
	var counted := []
	for i in jumps.size():
		for j in range(i + 1, jumps.size()):
			if jumps[i].trick != jumps[j].trick and jumps[i].score + jumps[j].score > best:
				best = jumps[i].score + jumps[j].score
				counted = [i, j]
	if counted.is_empty():
		for i in jumps.size():
			if jumps[i].score > best:
				best = jumps[i].score
				counted = [i]
	return {"score": best if not counted.is_empty() else 0.0, "counted": counted}


## Ranks riders by big air's best-two-different total, breaking ties by highest individual jump.
## jumps maps rider name to an Array of {trick, score}. Returns [{rider, score, counted}] best first.
static func rank_big_air(jumps: Dictionary) -> Array:
	var out := []
	for r in jumps:
		var b := best_two_different(jumps[r])
		var top := -INF
		for j in jumps[r]:
			top = maxf(top, j.score)
		out.append({"rider": r, "score": b.score, "counted": b.counted, "key": [b.score, top]})
	out.sort_custom(func(a, b): return _ahead(a.key, b.key, a.rider, b.rider))
	for o in out:
		o.erase("key")
	return out


## Returns true if descending score list a ranks ahead of b, breaking full ties alphabetically.
static func _ahead(a: Array, b: Array, name_a: String, name_b: String) -> bool:
	for i in maxi(a.size(), b.size()):
		var x: float = a[i] if i < a.size() else -INF
		var y: float = b[i] if i < b.size() else -INF
		if x != y:
			return x > y
	return name_a < name_b


## Returns the medal earned for a 1-based podium finish place (1 = gold, 2 = silver, 3 = bronze), or "".
static func medal_for_place(place: int) -> String:
	return MEDALS[place - 1] if place >= 1 and place <= MEDALS.size() else ""


## Returns the highest medal met by score against {gold, silver, bronze} point thresholds, or "".
static func medal_for_score(score: Variant, medals: Dictionary) -> String:
	if score == null:
		return ""
	for m in MEDALS:
		if medals.has(m) and float(score) >= float(medals[m]):
			return m
	return ""


## Returns the highest medal met by elapsed time t against {gold, silver, bronze} second limits, or "".
static func medal_for_time(t: float, limits: Dictionary) -> String:
	for m in MEDALS:
		if limits.has(m) and t <= float(limits[m]):
			return m
	return ""


## Returns the highest medal met by survival duration t against {gold, silver, bronze} second thresholds, or "".
static func medal_for_survival(t: float, limits: Dictionary) -> String:
	return medal_for_score(t, limits)


## Formats positive integer n as an English ordinal string (e.g. "1st", "2nd", "3rd", "11th").
static func ordinal(n: int) -> String:
	if n % 100 in [11, 12, 13]:
		return "%dth" % n
	return "%d%s" % [n, {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")]


## Persistent player career record stored as an atomic JSON file.
##
## Tracks per-event medals and bests (clean and assisted via scripts/bests.gd),
## landed judged tricks for progression scoring, rival grudge counts, completed
## career goals and unlocked profiles (scripts/goals.gd), player-driven timed run
## bests, and discovered street spots (scripts/spot_book.gd).
class Career:
	## Completed goals and unlocked profiles: id -> {t: unix_timestamp}.
	var goals := {}
	## Fastest manually driven timed runs (no autopilot): "<map>/<best_key>" -> seconds.
	var driven := {}
	## Discovered spot book entries: spot_key -> {t: unix_timestamp, how: "grind" | "wall" | "pass"}.
	var found := {}
	## File path on disk for this career save.
	var path := ""
	## Best medals per event ID (and assisted category keys via Bests).
	var medals := {}
	## Best metrics per event ID: {place, qualification_s, time_s, score, survived_s, kills, level}.
	var best := {}
	## Landed judged trick names (name -> true) used by judges to score progression.
	var tricks := {}
	## Knockdown counts held by rivals: rival_id -> knock_count.
	var grudges := {}
	## User-facing warning if loading found a damaged or unreadable file, or "" when clean.
	var note := ""
	## True when in-memory state has unsaved changes.
	var dirty := false
	## Total number of completed atomic writes during this Career instance's lifetime.
	var writes := 0
	var _held := false    # True when a damaged or locked file could not be moved aside, blocking overwrites.
	var _queued := false  # True when a deferred flush is scheduled for the end of this step.

	## Loads the career file at p if present and valid.
	## If an existing file is corrupt, moves it aside as <path>.bad and starts fresh with a warning.
	## If it cannot be read or moved aside, enters read-only held mode to avoid overwriting user data.
	func _init(p: String) -> void:
		path = p
		var d = WholeFile.read_json(path)
		if d is Dictionary:
			found = d.get("found", {})
			medals = d.get("medals", {})
			best = d.get("best", {})
			for b in best.values():
				Bests.migrate_qualification(b)
			tricks = d.get("tricks", {})
			grudges = d.get("grudges", {})
			goals = d.get("goals", {})
			driven = d.get("driven", {})
		elif FileAccess.file_exists(path):
			var kept := WholeFile.move_aside(path) if WholeFile.readable(path) else ""
			_held = kept == ""
			if _held:
				note = "Your career file couldn't be read or moved, so nothing will be saved until it can: %s" % ProjectSettings.globalize_path(path)
			else:
				note = "Your career file was damaged, so this is a new career. The damaged file is kept as %s" % ProjectSettings.globalize_path(kept)
			push_warning("career: %s" % note)

	## Marks the career dirty and schedules a single deferred flush after the current step.
	## Multiple saves within the same physics tick coalesce into one disk write.
	func save() -> void:
		dirty = true
		if _queued:
			return
		_queued = true
		var write := func() -> void:  # Capturing self keeps the RefCounted alive until the deferred flush runs.
			_queued = false
			flush()
		write.call_deferred()

	## Immediately writes pending changes to disk atomically if dirty.
	## Returns true if the file on disk reflects the current state, or false if held or write failed.
	func flush() -> bool:
		if not dirty:
			return true
		if _held:
			return false
		if not WholeFile.write(path, JSON.stringify({"medals": medals, "best": best, "tricks": tricks, "found": found, "grudges": grudges, "goals": goals, "driven": driven}, " ")):
			push_warning("career: can't write %s" % path)
			return false
		dirty = false
		writes += 1
		return true

	## Records time t under driven key ("<map>/<best_key>") if faster than the stored best, and saves.
	## Returns true if a new fastest manually driven time was recorded.
	func drove(key: String, t: float) -> bool:
		if t >= float(driven.get(key, INF)):
			return false
		driven[key] = t
		save()
		return true

	## Returns the number of knockdowns rival id holds against the player.
	func grudge(id: String) -> int:
		return int(grudges.get(id, 0))

	## Records medal for event id in its assist category if it improves on the stored medal.
	## Returns true if the medal was updated.
	func award(id: String, medal: String, assists := []) -> bool:
		var at := Bests.key_in(id, Bests.category(assists))
		var i := MEDALS.find(medal)
		var kept := MEDALS.find(medals.get(at, ""))
		if i < 0 or (kept >= 0 and kept <= i):
			return false
		medals[at] = medal
		if not assists.is_empty():
			medals[Bests.HOW_PREFIX + id] = assists.duplicate()
		return true

	## Returns the higher medal held for event id across clean and assisted categories, or "".
	func best_medal(id: String) -> String:
		var clean := MEDALS.find(medals.get(id, ""))
		var assisted := MEDALS.find(medals.get(Bests.key_in(id, Bests.ASSISTED), ""))
		if clean < 0 and assisted < 0:
			return ""
		return MEDALS[mini(clean if clean >= 0 else MEDALS.size(), assisted if assisted >= 0 else MEDALS.size())]

	## Returns formatted medal badges for event id across all categories (e.g. "   Gold clean   Gold assisted (web)").
	func medal_line(id: String) -> String:
		var out := ""
		for cat in Bests.CATEGORIES:
			var said := medal_text(id, cat)
			if said != "":
				out += "   " + said
		return out

	## Returns the formatted medal badge for event id in category cat (e.g. "Gold clean"), or "".
	func medal_text(id: String, cat: String) -> String:
		var medal: String = medals.get(Bests.key_in(id, cat), "")
		if medal == "":
			return ""
		return medal.capitalize() + Bests.tag(Bests.how(medals, id) if cat == Bests.ASSISTED else [])

	## Stores value as event id's best metric for key and assists if it beats the current record.
	## Compares lower-is-better unless higher_better is true. Returns true if updated.
	func keep(id: String, key: String, value: float, higher_better := false, assists := []) -> bool:
		var b: Dictionary = best.get(id, {})
		if not Bests.keep(b, key, assists, value, higher_better):
			return false
		best[id] = b
		return true


## Active judged event tracker (slopestyle, big air, or freeride).
## Delegates per-run scoring to a hook callable that accepts a run summary
## dictionary and returns a numeric score or null.
class Judged:
	## Event format identifier ("slopestyle", "big_air", or "freeride").
	var format := ""
	## Total number of runs or jumps required to complete the event.
	var needed := 1
	## Recorded runs: Array of {score (float or null), trick, assists}.
	var runs: Array = []
	## Scoring callable invoked by add() for each completed run.
	var hook: Callable

	## Creates a Judged tracker for format fmt using score_hook to score each run.
	func _init(fmt: String, score_hook: Callable) -> void:
		format = fmt
		needed = RUNS.get(fmt, 1)
		hook = score_hook

	## Scores run via hook, appends the result to runs, and returns the score or null.
	func add(run: Dictionary) -> Variant:
		var score = hook.call(run)
		runs.append({"score": score, "trick": String(run.get("trick", "")), "assists": run.get("assists", [])})
		return score

	## Returns true once at least needed runs have been recorded.
	func done() -> bool:
		return runs.size() >= needed

	## Returns the overall event score so far, or null if no run has produced a score.
	## Uses best two distinct tricks for big_air and best single run for all other formats.
	func result() -> Variant:
		var scored := []
		for r in runs:
			if r.score != null:
				scored.append({"trick": r.trick, "score": float(r.score)})
		if scored.is_empty():
			return null
		if format == "big_air":  # Inner classes cannot call outer static functions directly.
			return load("res://scripts/events.gd").best_two_different(scored).score
		return _top(scored)

	## Computes separate clean and assisted event totals: {clean, assisted, how}.
	## Clean counts only unassisted runs. Assisted is the highest result that includes at
	## least one assisted run (either solo, or paired with another jump in big_air), so a
	## clean score is never downgraded by an unrelated assisted attempt.
	func by_category() -> Dictionary:
		var clean := []
		var assisted := []
		var how := []
		for r in runs:
			if r.score == null:
				continue
			var jump := {"trick": r.trick, "score": float(r.score)}
			if r.assists.is_empty():
				clean.append(jump)
				continue
			assisted.append(jump)
			for a in r.assists:
				if not a in how:
					how.append(a)
		var outer: GDScript = load("res://scripts/events.gd")
		var counted := {"clean": null, "assisted": null, "how": how}
		if not clean.is_empty():
			counted.clean = outer.best_two_different(clean).score if format == "big_air" else _top(clean)
		if not assisted.is_empty():
			counted.assisted = _top(assisted)
			if format == "big_air":
				for a: Dictionary in assisted:
					for other: Dictionary in clean + assisted:
						if other != a and other.trick != a.trick:
							counted.assisted = maxf(counted.assisted, a.score + other.score)
		return counted

	func _top(scored: Array) -> float:
		var top := -INF
		for r: Dictionary in scored:
			top = maxf(top, r.score)
		return top


## Multi-run timed race tracker (such as banked slalom) where the fastest clean run counts.
## Runs with one or more missed gates are disqualified and excluded from best().
class TimedRuns:
	## Number of timed runs required to finish the event.
	var needed := 2
	## Recorded runs: Array of {time_s, missed}.
	var runs: Array = []

	## Creates a TimedRuns tracker requiring n runs.
	func _init(n: int) -> void:
		needed = n

	## Records a completed run's elapsed time_s and missed gate count.
	func add(time_s: float, missed: int) -> void:
		runs.append({"time_s": time_s, "missed": missed})

	## Returns true once at least needed runs have been recorded.
	func done() -> bool:
		return runs.size() >= needed

	## Returns the fastest time_s among runs with zero missed gates, or INF if all were disqualified.
	func best() -> float:
		var top := INF
		for r in runs:
			if r.missed == 0:
				top = minf(top, r.time_s)
		return top


## Ski/board cross knockout tournament bracket.
##
## Qualification times seed the field (ICR 5501.1.1). First-round heats spread
## seeds so the top two meet only in the big final, with lane order set by seed.
## The top THROUGH finishers per heat advance (ICR 5502.1), feeding a big final
## (places 1 to 4) and small final (places 5 to 8) after the semifinals (ICR 5702.1).
## Eliminated earlier-round riders are ranked by round reached, heat place, and
## seed. Unridden heats resolve using qualification time plus FORM_S day form.
class Bracket:
	## Map from rider ID to its field entry dictionary.
	var riders := {}
	## Map from rider ID to qualification time in seconds (INF if unrecorded).
	var times := {}
	## Rider IDs ordered from fastest seed to slowest.
	var seeds: Array = []
	## Tournament rounds: [{name, finals, heats: [{name, riders: [ids], order: [ids]}]}].
	var rounds: Array = []
	## Final overall standings (rider IDs, first to last) once the finals conclude.
	var places: Array = []
	var _draw := {}          # Deterministic tie-break draw value per rider ID.
	var _rng := RandomNumberGenerator.new()

	## Initializes the bracket for field using draw_seed for deterministic tie-breaks and simulated heats.
	func _init(field: Array, draw_seed: int) -> void:
		_rng.seed = draw_seed
		for r in field:
			riders[r.id] = r
			_draw[r.id] = _rng.randf()

	## Seeds all riders from qualification times ({id: seconds}) and creates the opening round heats.
	func seed_from(qual: Dictionary) -> void:
		times = {}
		for id in riders:
			times[id] = float(qual.get(id, INF))
		seeds = riders.keys()
		seeds.sort_custom(func(a: String, b: String) -> bool:
				return times[a] < times[b] or times[a] == times[b] and _draw[a] < _draw[b])
		var h := seeds.size() / HEAT
		var heats := []
		for k in _draw_order(h):  # Heat k holds seeds k, 2h+1-k, 2h+k, and 4h+1-k.
			heats.append({"name": "", "riders": [seeds[k - 1], seeds[2 * h - k], seeds[2 * h + k - 1],
					seeds[4 * h - k]], "order": []})
		rounds = [_round(heats)]

	## Returns the current-round heat dictionary containing rider id, or {} if none or finished.
	func heat_of(id: String) -> Dictionary:
		if rounds.is_empty() or over():
			return {}
		for heat in rounds[-1].heats:
			if id in heat.riders:
				return heat
		return {}

	## Returns the active round dictionary.
	func current() -> Dictionary:
		return rounds[-1]

	## Returns true once final standings have been determined.
	func over() -> bool:
		return not places.is_empty()

	## Records the finishing order of a heat ridden on the map.
	func record(heat: Dictionary, order: Array) -> void:
		heat.order = order.duplicate()

	## Simulates a heat not ridden on the map using qualification time plus Gaussian FORM_S variance.
	func resolve(heat: Dictionary) -> void:
		var form := {}
		for id in heat.riders:
			form[id] = times[id] + _rng.randfn(0.0, FORM_S)
		var order: Array = heat.riders.duplicate()
		order.sort_custom(func(a, b): return form[a] < form[b] or form[a] == form[b] and _draw[a] < _draw[b])
		heat.order = order

	## Advances the bracket after all heats in the current round have finishing orders.
	## Builds the next round (or populates places after the finals). Returns false once finished.
	func advance() -> bool:
		var r: Dictionary = rounds[-1]
		if r.finals:
			places = []
			for heat in r.heats:
				places.append_array(heat.order)
			places.append_array(_out_early())
			return false
		var heats := []
		if r.heats.size() == 2:
			var big := []
			var small := []
			for heat in r.heats:
				big.append_array(heat.order.slice(0, THROUGH))
				small.append_array(heat.order.slice(THROUGH))
			heats = [{"name": "Big final", "riders": _by_seed(big), "order": []},
					{"name": "Small final", "riders": _by_seed(small), "order": []}]
			rounds.append({"name": "Finals", "finals": true, "heats": heats})
		else:
			for i in r.heats.size() / 2:
				heats.append({"name": "", "riders": _by_seed(r.heats[2 * i].order.slice(0, THROUGH)
						+ r.heats[2 * i + 1].order.slice(0, THROUGH)), "order": []})
			rounds.append(_round(heats))
		return true

	## Returns the 1-based overall finishing place of rider id, or 0 if not yet placed.
	func place_of(id: String) -> int:
		return places.find(id) + 1

	func _round(heats: Array) -> Dictionary:
		var h := heats.size()
		var name: String = {1: "Big final", 2: "Semifinal", 4: "Quarterfinal"}.get(h, "1/%d final" % h)
		for i in h:
			heats[i].name = name if h == 1 else "%s %d" % [name, i + 1]
		return {"name": name, "finals": h == 1, "heats": heats}

	# Orders riders eliminated before the semifinals: latest round first, then heat place, then seed.
	func _out_early() -> Array:
		var out := []
		for ri in range(rounds.size() - 1, -1, -1):
			var r: Dictionary = rounds[ri]
			if r.finals or r.heats.size() <= 2:
				continue
			var lost := []
			for heat in r.heats:
				for p in range(THROUGH, heat.order.size()):
					lost.append([p, seeds.find(heat.order[p]), heat.order[p]])
			lost.sort_custom(func(a, b): return a[0] < b[0] or a[0] == b[0] and a[1] < b[1])
			for l in lost:
				out.append(l[2])
		return out

	func _by_seed(ids: Array) -> Array:
		var out := ids.duplicate()
		out.sort_custom(func(a, b): return seeds.find(a) < seeds.find(b))
		return out

	# Returns top-seed indices in knockout draw order so heats 2i and 2i+1 meet next (e.g. [1, 4, 2, 3]).
	static func _draw_order(h: int) -> Array:
		var order := [1]
		while order.size() < h:
			var n := order.size() * 2
			var next := []
			for x in order:
				next.append_array([x, n + 1 - x])
			order = next
		return order
