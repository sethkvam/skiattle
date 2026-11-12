extends RefCounted
## Events: a course on the map plus a format (task L1, docs/GAME_LOOP.md), read from
## res://events.json. ride.gd rides them; this file holds the formats' rules, the cross bracket and
## the career file, which need no map, and the ground a heat's riders ride on away from the camera.
##
##   - timed: a run against the clock. Every run in the menu is one; as an event (the Exterminator) it
##     has medals by time.
##   - cross: one timed qualification run seeds a knockout (FIS ICR 5501.1.1). Heats are HEAT
##     riders and the first THROUGH of each go on (ICR 5102.1.2.1, 5502.1), down to a big and a small
##     final (ICR 5702.1). Medals go by place in the big final. The rider's opponents are rivals
##     (scripts/rivals.gd).
##   - race: a run against three rivals, with SSX's finish order: the places as riders cross the line,
##     and the rest by how far they got. Medals go by place.
##   - slopestyle: the better of 2 runs counts (ICR 3502.1).
##   - big_air: the best 2 of 3 jumps count, and the two must be different tricks (ICR 3502.3.1).
##   - freeride: one run down a face from a start gate to a finish arch, with no line to follow and
##     no reset for leaving one.
##   - biathlon: three loops, a bout on the range after each of the first two and a penalty loop per
##     target left standing, against the clock (scripts/biathlon.gd). Medals by time.
##   - banked_slalom: the Legendary Banked Slalom's finals: two timed runs and the faster counts; missing
##     a gate disqualifies the run (lbs.mtbaker.us race rules). Medals by time, best results per rider.
##   - survival: ride while zombies come in growing waves and the guns fire on their own, until they
##     kill you (scripts/survival.gd). Medals by time survived.
## The judged formats take each run's score from a hook, the simulated judges of scripts/judging.gd, and
## give medals by the event's thresholds, as SSX Tricky's Showoff does (on Garibaldi gold is 55,000
## points, silver 40,000 and bronze 25,000): here on the judges' 0-100, or 0-200 for big air's two jumps.

const Bests = preload("res://scripts/bests.gd")
const WholeFile = preload("res://scripts/whole_file.gd")
const FILE := "res://events.json"
const HEAT := 4
const THROUGH := 2
const RUNS := {"slopestyle": 2, "big_air": 3, "freeride": 1, "banked_slalom": 2, "timed": 1}
const SLALOM_HALF_W := 5.0  # m either side of the line a slalom's gate counts through: the banks' half-width (a game value; the rules give none)
const MEDALS := ["gold", "silver", "bronze"]
const PLAYER := "you"
const GROUND_CHUNK := 16  # terrain cells a side per heightmap of ground_strip(), as Terrain3D's own
const FORM_S := 1.0       # s, one standard deviation of a rival's form in a heat nobody rides on the map (a game value)

## The career file; ride.gd's save_dir sets it.
static var career_path := "user://career.json"


## events.json: {about, venues, cross_field, about_rivals, rivals, race_rivals, events}.
static func load_file(path := FILE) -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	return d if d is Dictionary else {"venues": {}, "cross_field": {}, "events": []}


## The cross's field: the rider, then its rivals (events.json's roster, as many as cross_field's riders leave
## room for).
static func field(cfg: Dictionary, rivals: Array) -> Array:
	var out := [{"id": PLAYER, "name": "You"}]
	out.append_array(rivals.slice(0, int(cfg.get("riders", 16)) - 1))
	return out


## The stretch of course c from arc length s0 to s1, as a course of its own.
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


## Ground along course c, within half_w m of its line, for riders away from the camera: Terrain3D
## builds its collision only within 64 m of the camera, and a heat's other riders get further off
## than that. Heightmaps of GROUND_CHUNK cells a side, from the terrain's own heights, cover every
## chunk near the line. Terrain3D splits its cells along the other diagonal from Godot's
## HeightMapShape3D, so each one is mirrored in x, which lays it exactly on Terrain3D's collision
## (by ray, 0.000 m apart where both are). A chunk with a hole in the terrain is left out.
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


## Riders ranked by the best of their runs, as slopestyle counts them (ICR 3502.1); a tie goes to
## the better of their other runs. scores: {rider: [score, ...]}. Returns [{rider, score, runs}],
## the best first.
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


## The jumps that count in big air: the best two whose tricks differ (ICR 3502.3.1). jumps:
## [{trick, score}]. Returns {score, counted: [indices]}; with no two different tricks only the
## best jump counts.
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


## Riders ranked by big air's count; a tie goes to the better best jump. jumps: {rider: [{trick,
## score}, ...]}. Returns [{rider, score, counted}], the best first.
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


## Whether score list a (each list best first) ranks ahead of b; equal lists go by name.
static func _ahead(a: Array, b: Array, name_a: String, name_b: String) -> bool:
	for i in maxi(a.size(), b.size()):
		var x: float = a[i] if i < a.size() else -INF
		var y: float = b[i] if i < b.size() else -INF
		if x != y:
			return x > y
	return name_a < name_b


## A cross's medal by place in the big final, or "".
static func medal_for_place(place: int) -> String:
	return MEDALS[place - 1] if place >= 1 and place <= MEDALS.size() else ""


## A judged event's medal by its thresholds ({gold, silver, bronze} points), or "".
static func medal_for_score(score: Variant, medals: Dictionary) -> String:
	if score == null:
		return ""
	for m in MEDALS:
		if medals.has(m) and float(score) >= float(medals[m]):
			return m
	return ""


## A timed event's medal by its limits ({gold, silver, bronze} s), or "".
static func medal_for_time(t: float, limits: Dictionary) -> String:
	for m in MEDALS:
		if limits.has(m) and t <= float(limits[m]):
			return m
	return ""


## A survival event's medal by the time survived ({gold, silver, bronze} s), or "".
static func medal_for_survival(t: float, limits: Dictionary) -> String:
	for m in MEDALS:
		if limits.has(m) and t >= float(limits[m]):
			return m
	return ""


static func ordinal(n: int) -> String:
	if n % 100 in [11, 12, 13]:
		return "%dth" % n
	return "%d%s" % [n, {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")]


## Medals and best results, per event, in a JSON file: {"medals": {id: "gold" | "silver" |
## "bronze"}, "best": {id: {place, qualification_s, time_s, score, survived_s, kills, level}}, each of them, and each medal,
## clean or assisted by scripts/bests.gd, "tricks":
## {name: true} landed in a judged event, which the judges' progression reads, "grudges": {rival id: times the rider has knocked it down},
## "goals": {goal id, or profile_<kind>: {t: when it was met (Unix s)}}, which scripts/goals.gd keeps (task Q2), "driven":
## {map/run key: the fastest time on the run the keys drove all of, with no missed gate}, which the timed goals read}.
class Career:
	var goals := {}   # the goals met and the profiles opened (scripts/goals.gd): id -> {t}
	var driven := {}  # "<map>/<best_key>" -> s: a timed run's fastest with no autopilot (timed_ride.gd), for the goals
	var found := {}  # the spot book (scripts/spot_book.gd): Spots.key_of -> {t: when it was found (Unix s), how: "grind", "wall" or "pass"}
	var path := ""
	var medals := {}
	var best := {}
	var tricks := {}
	var grudges := {}
	var note := ""        # what the load found wrong with the file, for the menu to say (run_picker.gd); "" when nothing was
	var dirty := false    # changed since the file was last written
	var writes := 0       # times the file has been written, which the tests count
	var _held := false    # a file that isn't whole and couldn't be moved aside: nothing writes over it
	var _queued := false  # a write is on its way, once this physics step has returned

	## A file that isn't a whole save isn't a new career: it goes aside as <path>.bad, for a person to rescue, and the career
	## starts empty and says so. If it won't open it may be whole and only held, and if it can't be moved it is still in the
	## way, so either way it stays and this session saves nothing rather than write over it.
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

	## Marks the career changed. It is written once, after this physics step: a grind's find comes inside the rider's tick
	## (spot_book.gd), and two finds in a step write once.
	func save() -> void:
		dirty = true
		if _queued:
			return
		_queued = true
		var write := func() -> void:  # a lambda that uses self keeps its RefCounted: a career dropped with a save due lives to write it
			_queued = false
			flush()
		write.call_deferred()

	## Writes now if anything has changed: for leaving the map or quitting (ride.gd's _exit_tree), and for tests. Returns whether
	## the file holds the career. If not, the last whole save is still there, and the next save or flush tries again.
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

	## Keeps t as the fastest the keys drove the run under key ("<map>/<best_key>"), if it is, and saves it: a run that
	## meets no goal still counts toward every run's. Returns whether it was.
	func drove(key: String, t: float) -> bool:
		if t >= float(driven.get(key, INF)):
			return false
		driven[key] = t
		save()
		return true

	## The knocks rival id holds against the rider.
	func grudge(id: String) -> int:
		return int(grudges.get(id, 0))

	## Keeps medal for event id if it beats the one kept. Returns whether it did.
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

	## The better of event id's two medals, whichever way it was won: what a later goal asks of the career.
	func best_medal(id: String) -> String:
		var clean := MEDALS.find(medals.get(id, ""))
		var assisted := MEDALS.find(medals.get(Bests.key_in(id, Bests.ASSISTED), ""))
		if clean < 0 and assisted < 0:
			return ""
		return MEDALS[mini(clean if clean >= 0 else MEDALS.size(), assisted if assisted >= 0 else MEDALS.size())]

	## Event id's medals, each labelled: "   Gold clean   Gold assisted (web)".
	func medal_line(id: String) -> String:
		var out := ""
		for cat in Bests.CATEGORIES:
			var said := medal_text(id, cat)
			if said != "":
				out += "   " + said
		return out

	## Event id's medal in one category, labelled as medal_line() labels it ("Gold clean", "Gold assisted (web)"), or "".
	## The run picker shows it beside the bests of the same category (task U2).
	func medal_text(id: String, cat: String) -> String:
		var medal: String = medals.get(Bests.key_in(id, cat), "")
		if medal == "":
			return ""
		return medal.capitalize() + Bests.tag(Bests.how(medals, id) if cat == Bests.ASSISTED else [])

	## Keeps value as event id's best `key` in the category these assists make it, if it beats the one kept there:
	## lower, or higher if higher_better. Returns whether it did.
	func keep(id: String, key: String, value: float, higher_better := false, assists := []) -> bool:
		var b: Dictionary = best.get(id, {})
		if not Bests.keep(b, key, assists, value, higher_better):
			return false
		best[id] = b
		return true


## A judged event under way: its runs (big air: jumps), each scored by the hook, a Callable that
## takes the run ({event, run, time_s, landings, crashes, trick}) and gives its score, or null.
class Judged:
	var format := ""
	var needed := 1
	var runs: Array = []  # [{score (or null), trick, assists}]
	var hook: Callable

	func _init(fmt: String, score_hook: Callable) -> void:
		format = fmt
		needed = RUNS.get(fmt, 1)
		hook = score_hook

	## Scores a run by the hook and keeps it. Returns the score, or null.
	func add(run: Dictionary) -> Variant:
		var score = hook.call(run)
		runs.append({"score": score, "trick": String(run.get("trick", "")), "assists": run.get("assists", [])})
		return score

	func done() -> bool:
		return runs.size() >= needed

	## The event's score so far: big air's best 2 different tricks, else the best run; null while
	## the hook has scored none.
	func result() -> Variant:
		var scored := []
		for r in runs:
			if r.score != null:
				scored.append({"trick": r.trick, "score": float(r.score)})
		if scored.is_empty():
			return null
		if format == "big_air":  # an inner class sees the outer constants, not its functions
			return load("res://scripts/events.gd").best_two_different(scored).score
		var top := -INF
		for r in scored:
			top = maxf(top, r.score)
		return top

	## The event's two results (scripts/bests.gd), by the runs that count for each: {clean, assisted, how}, null where
	## it has none. Clean counts only clean runs. Assisted is the best result any assisted run counts in: its own run,
	## or on a big air a pair with it in. So a clean run's score is never filed as assisted because of a wasted later run.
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


## A race whose best timed run counts, as the Legendary Banked Slalom's finals do: each run has its time and
## the gates it missed, and a run that missed one doesn't count.
class TimedRuns:
	var needed := 2
	var runs: Array = []  # [{time_s, missed}]

	func _init(n: int) -> void:
		needed = n

	func add(time_s: float, missed: int) -> void:
		runs.append({"time_s": time_s, "missed": missed})

	func done() -> bool:
		return runs.size() >= needed

	## The fastest run that missed no gate, or INF when none did.
	func best() -> float:
		var top := INF
		for r in runs:
			if r.missed == 0:
				top = minf(top, r.time_s)
		return top


## A cross's knockout. The qualification seeds the field (ICR 5501.1.1). The first round's heats
## spread the seeds as a knockout draw does, the best two meeting only in the big final, and each
## heat's lanes go by seed. The first THROUGH of each heat go on (ICR 5502.1); the two semifinals
## feed a big final, places 1-4, and a small final, places 5-8 (ICR 5702.1). Riders out before the
## semifinals are placed after them by their place in their heat, then by seed. A heat the rider
## isn't in goes by qualification time and each rider's form on the day, FORM_S; a draw splits ties.
class Bracket:
	var riders := {}         # id -> the rider's entry in field(): a rival's, or {id, name}
	var times := {}          # id -> qualification time (s), INF for none
	var seeds: Array = []    # ids, the fastest first
	var rounds: Array = []   # [{name, finals, heats: [{name, riders: [ids by seed], order: [ids]}]}]
	var places: Array = []   # ids, first to last, once the finals are decided
	var _draw := {}          # id -> the draw that splits equal times
	var _rng := RandomNumberGenerator.new()

	func _init(field: Array, draw_seed: int) -> void:
		_rng.seed = draw_seed
		for r in field:
			riders[r.id] = r
			_draw[r.id] = _rng.randf()

	## Seeds the field by qualification time ({id: s}; missing or INF is none) and draws the first round.
	func seed_from(qual: Dictionary) -> void:
		times = {}
		for id in riders:
			times[id] = float(qual.get(id, INF))
		seeds = riders.keys()
		seeds.sort_custom(_faster)
		var h := seeds.size() / HEAT
		var heats := []
		for k in _draw_order(h):  # heat k holds seeds k, 2h+1-k, 2h+k and 4h+1-k
			heats.append({"name": "", "riders": [seeds[k - 1], seeds[2 * h - k], seeds[2 * h + k - 1],
					seeds[4 * h - k]], "order": []})
		rounds = [_round(heats)]

	## The heat of the current round that rider id rides in, or {}.
	func heat_of(id: String) -> Dictionary:
		if rounds.is_empty() or over():
			return {}
		for heat in rounds[-1].heats:
			if id in heat.riders:
				return heat
		return {}

	func current() -> Dictionary:
		return rounds[-1]

	func over() -> bool:
		return not places.is_empty()

	## A heat ridden on the map: its finishing order.
	func record(heat: Dictionary, order: Array) -> void:
		heat.order = order.duplicate()

	## A heat nobody rides on the map: in order of qualification time and each rider's form on the day.
	func resolve(heat: Dictionary) -> void:
		var form := {}
		for id in heat.riders:
			form[id] = times[id] + _rng.randfn(0.0, FORM_S)
		var order: Array = heat.riders.duplicate()
		order.sort_custom(func(a, b): return form[a] < form[b] or form[a] == form[b] and _draw[a] < _draw[b])
		heat.order = order

	## Once every heat of the current round has its order: draws the next round, or after the
	## finals sets the places. Returns false once the places are set.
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

	func place_of(id: String) -> int:
		return places.find(id) + 1

	func _round(heats: Array) -> Dictionary:
		var h := heats.size()
		var name: String = {1: "Big final", 2: "Semifinal", 4: "Quarterfinal"}.get(h, "1/%d final" % h)
		for i in h:
			heats[i].name = name if h == 1 else "%s %d" % [name, i + 1]
		return {"name": name, "finals": h == 1, "heats": heats}

	## Riders out before the semifinals, the latest round first: by place in their heat, then by seed.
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

	func _faster(a: String, b: String) -> bool:
		return times[a] < times[b] or times[a] == times[b] and _draw[a] < _draw[b]

	## The heats' top seeds in draw order, so that heats 2i and 2i+1 meet in the next round:
	## 1, 4, 2, 3 for four heats.
	static func _draw_order(h: int) -> Array:
		var order := [1]
		while order.size() < h:
			var n := order.size() * 2
			var next := []
			for x in order:
				next.append_array([x, n + 1 - x])
			order = next
		return order
