extends RefCounted
## Trick points, combos, the boost meter and the Trick variant's medals (task S4, docs/GAME_LOOP.md):
## what SSX Tricky's Showoff and adrenaline do, on the tricks rider.gd names. Nothing here touches the
## map; ride.gd hands it the rider's reports. Every point value, the combo's window and cap, and the
## boost's fill and spend are game values, set against the rider's rates (540°/s of spin, 360°/s of
## flip, about 1.4 s of air off a charged jump on the flat) and open to a playtest.

const Bests = preload("res://scripts/bests.gd")
const SPIN_HALF := 500      # points a half turn of spin: a 360 is 1,000
const FLIP_WHOLE := 2000    # points a whole flip
const GRAB_BASE := 500      # points a grab (held GRAB_MIN_S, rider.gd) ...
const GRAB_PER_S := 1000    # ... and a second it is held
const SWITCH_BONUS := 500   # points for an air taken riding switch
const OLLIE := 200          # points a snowskate's ollie
const DECK_ROLL := 1500     # points a whole roll of the deck (kickflip, heelflip) ...
const DECK_HALF := 500      # ... and a half turn under the feet (pop shove-it)
const RAIL_BASE := 500      # points a grind ...
const RAIL_PER_M := 100     # ... and a metre along it
const WALL_BASE := 500      # points a wall ride ...
const WALL_PER_M := 100     # ... and a metre along or up it
const MANUAL_BASE := 500    # points a manual ...
const MANUAL_PER_S := 500   # ... and a second it is held
## Of a landing's points, what each way of coming down keeps. A crash loses them and its chain.
const KEEP := {"clean": 1.0, "hard": 0.75, "stumble": 0.5, "crash": 0.0}
const FALLEN_OFF_KEEP := 0.5 # of a grind's points, when it ended by losing the balance
const COMBO_S := 3.0        # s on the snow after a trick before its chain is banked
const COMBO_MAX := 5        # the most a chain multiplies by
## A run's medals a km of it, at SSX Tricky's Garibaldi thresholds (its manual: gold 55,000, silver
## 40,000, bronze 25,000), and the shortest length they scale down to.
const MEDALS_PER_KM := {"gold": 55000.0, "silver": 40000.0, "bronze": 25000.0}
const MEDAL_MIN_KM := 0.25
const BEST_PREFIX := "trick: "
## A full meter takes this many points of tricks, and empties in BOOST_S of holding the key.
const BOOST_FILL_POINTS := 4000.0
const BOOST_S := 5.0
## m/s² along the skis while it spends: the pull of the Admiral Way cross's 8.9° mean pitch (g sin 8.9°,
## docs/GAME_LOOP.md), so a boost rides the cross's mean slope as if it were twice as steep.
const BOOST_THRUST := 1.5


## A landing's tricks by name, each with its points before the landing's KEEP: [{name, points}].
static func tricks_of(l: Dictionary) -> Array:
	var out := []
	var held := {}
	for g in l.get("grabs", []):
		held[g.name] = float(held.get(g.name, 0.0)) + float(g.s)
	for name: String in l.get("tricks", []):
		var points := 0
		var low := name.to_lower()
		if held.has(name):
			points = GRAB_BASE + roundi(GRAB_PER_S * held[name])
		elif low.contains("frontflip") or low.contains("backflip"):
			points = FLIP_WHOLE * _whole(l.get("flip_deg", 0.0), 360.0, 30.0)
		elif low == "ollie":
			points = OLLIE
		elif low.contains("flip") or low.contains("shove-it"):
			points = DECK_ROLL * _whole(l.get("deck_roll_deg", 0.0), 360.0, 20.0) + DECK_HALF * _whole(l.get("deck_yaw_deg", 0.0), 180.0, 20.0)
		else:
			points = SPIN_HALF * _whole(l.get("spin_deg", 0.0), 180.0, 30.0)
		if low.begins_with("switch "):
			points += SWITCH_BONUS
		out.append({"name": name, "points": points})
	return out


## The whole turns in deg, counted as rider.gd's trick_names() counts them: within tol of whole.
static func _whole(deg: float, turn: float, tol: float) -> int:
	return int((absf(deg) + tol) / turn)


## What a landing pays: its tricks' points by how it came down.
static func landing_points(l: Dictionary) -> int:
	var sum := 0
	for t in tricks_of(l):
		sum += t.points
	return roundi(sum * float(KEEP.get(l.get("result", "clean"), 0.0)))


static func grind_points(g: Dictionary) -> int:
	var points: float = RAIL_BASE + RAIL_PER_M * float(g.get("length_m", 0.0))
	return roundi(points * (FALLEN_OFF_KEEP if g.get("end", "") == "balance" else 1.0))


static func wall_points(w: Dictionary) -> int:
	return roundi(WALL_BASE + WALL_PER_M * (float(w.get("distance_m", 0.0)) + float(w.get("height_m", 0.0))))


static func manual_points(m: Dictionary) -> int:
	return roundi(MANUAL_BASE + MANUAL_PER_S * float(m.get("s", 0.0)))


## A run's Trick medals: Garibaldi's thresholds a km of it, to the nearest 100 points.
static func medals_for(length_m: float) -> Dictionary:
	var km := maxf(length_m / 1000.0, MEDAL_MIN_KM)
	var out := {}
	for m in MEDALS_PER_KM:
		out[m] = roundf(MEDALS_PER_KM[m] * km / 100.0) * 100.0
	return out


## The key a run's best Trick score is kept under, beside its best time's.
static func best_key(time_key: String) -> String:
	return BEST_PREFIX + time_key


## 12345 as "12,345".
static func comma(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(-3)
	return ("-" if n < 0 else "") + s + out


## A Trick run's score: tricks chain while each comes within COMBO_S on the snow of the last; a chain
## pays its points times its links, up to COMBO_MAX, when it is banked. A crash loses the chain.
class Score:
	var total := 0        # banked
	var chain := 0        # points in the chain, before its multiplier
	var links := 0        # tricks in the chain
	var idle_s := 0.0     # s on the snow since its last trick
	var best_chain := 0   # the most one chain has banked
	var lost := 0         # chains lost to a crash

	func add(points: int) -> void:
		if points <= 0:
			return
		chain += points
		links += 1
		idle_s = 0.0

	func multiplier() -> int:
		return mini(links, COMBO_MAX)

	## The chain's time runs between tricks on the snow, and stops for one (mid_trick()) and while down.
	func tick(dt: float, running: bool) -> void:
		if links == 0 or not running:
			return
		idle_s += dt
		if idle_s >= COMBO_S:
			bank()

	func bank() -> int:
		var paid := chain * multiplier()
		total += paid
		best_chain = maxi(best_chain, paid)
		chain = 0
		links = 0
		idle_s = 0.0
		return paid

	func lose() -> void:
		if links > 0:
			lost += 1
		chain = 0
		links = 0
		idle_s = 0.0

	## Whether rider r is in a trick: off the snow (in the air, on a rail or a wall: rider.gd keeps on_snow false on one,
	## and wall_riding is named so the rule doesn't rest on that) or in a manual the HUD names, from rider.gd's
	## MANUAL_MIN_S (its air_tricks()). Down, it is in none. The chain's clock stops for one, the manual new by the owner's
	## call of 2026-11-06, and a Trick run's finish waits for one to end (ride.gd).
	static func mid_trick(r) -> bool:
		if r.fallen:
			return false
		return not r.on_snow or r.wall_riding or not r.air_tricks().is_empty()

	## What the HUD shows: banked and, when a chain is open, what it holds.
	func line() -> String:
		var head: String = load("res://scripts/scoring.gd").comma(total)
		if links == 0:
			return head
		return "%s   +%s x%d" % [head, load("res://scripts/scoring.gd").comma(chain), multiplier()]


## SSX's boost: tricks fill the meter, and holding the key spends it as thrust. level is 0 to 1.
class Boost:
	var level := 0.0
	var used := false     # any of it has pushed the rider this run, so a time from it carries the mark

	func fill(points: int) -> void:
		level = minf(level + points / BOOST_FILL_POINTS, 1.0)

	## The thrust for this frame (m/s²): BOOST_THRUST while wanted and there is any to spend.
	func spend(dt: float, wanted: bool) -> float:
		if not wanted or level <= 0.0:
			return 0.0
		level = maxf(level - dt / BOOST_S, 0.0)
		used = true
		return BOOST_THRUST


## What ride.gd keeps per run. mode: "trick" scores it, "race" lets the meter spend, "" does neither.
## watch: a judged run's Judging.Watch, or null.
class Session:
	var mode := ""
	var score := Score.new()
	var boost := Boost.new()
	var web_used := false
	var watch = null
	var closed := false   # the run is in: a trick that ends after it pays nothing and opens no chain
	var hud: Control
	var _score_label: Label
	var _bar: ProgressBar

	func begin(run_mode: String, run_watch = null) -> void:
		mode = run_mode
		score = Score.new()
		boost = Boost.new()
		web_used = false
		closed = false
		watch = run_watch
		if hud:
			hud.visible = mode != ""
			_score_label.visible = mode == "trick"
			_bar.visible = mode == "race"

	## The assists this run has used (scripts/bests.gd): any boost, any web.
	func assists() -> Array:
		var used := []
		if boost.used:
			used.append(Bests.BOOST)
		if web_used:
			used.append(Bests.WEB)
		return used

	## A frame ridden: the chain's clock, the judges' eye, and the meter spent while wanted and the
	## rider can use it (rider.gd's can_boost()), so none is spent for nothing.
	func tick(dt: float, r: CharacterBody3D, wanted: bool) -> void:
		web_used = web_used or r.rope != null
		if watch:
			watch.see(r, dt)
		if mode == "":
			return
		score.tick(dt, not r.fallen and not Score.mid_trick(r))
		r.boost = boost.spend(dt, mode == "race" and wanted and r.can_boost())
		update_hud()

	func update_hud() -> void:
		if not hud:
			return
		if mode == "trick":
			_score_label.text = score.line()
		elif mode == "race":
			_bar.value = 100.0 * boost.level

	## A landing: its tricks go on the chain and in the meter, a crash loses the chain. Returns the
	## points it paid, for the HUD.
	func landed(l: Dictionary) -> int:
		if watch:
			watch.landed(l)
		var points: int = load("res://scripts/scoring.gd").landing_points(l)
		_trick(points)
		return points

	func crashed(c: Dictionary) -> void:
		if watch:
			watch.crashed(c)
		score.lose()

	func grinded(g: Dictionary) -> int:
		if watch and watch.fresh:
			watch.grinds.append(g)
		var points: int = load("res://scripts/scoring.gd").grind_points(g)
		_trick(points)
		return points

	func wall_rode(w: Dictionary) -> int:
		if watch and watch.fresh:
			watch.wall_rides.append(w)
		var points: int = load("res://scripts/scoring.gd").wall_points(w)
		_trick(points)
		return points

	func manualled(m: Dictionary) -> int:
		if watch and watch.fresh:
			watch.manuals.append(m)
		var points: int = load("res://scripts/scoring.gd").manual_points(m)
		_trick(points)
		return points

	func _trick(points: int) -> void:
		if closed:
			return
		score.add(points)
		boost.fill(points)

	## What the HUD's trick line adds for a trick that paid on a Trick run, or that a judge won't count.
	func paid_line(points: int) -> String:
		if closed:
			return ""
		if points > 0 and watch and not watch.fresh:
			return "   ground ridden already: no score"
		if mode != "trick" or points <= 0:
			return ""
		return "   +%s x%d" % [load("res://scripts/scoring.gd").comma(points), score.multiplier()]

	## The score and the meter, under the trick line and over the progress bar.
	func build_hud(riding: Control) -> void:
		hud = Control.new()
		hud.name = "Scoring"
		hud.set_anchors_preset(Control.PRESET_FULL_RECT)
		hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hud.visible = false
		riding.add_child(hud)
		_score_label = Label.new()
		_score_label.add_theme_font_size_override("font_size", 34)
		_score_label.add_theme_color_override("font_outline_color", Color.BLACK)
		_score_label.add_theme_constant_override("outline_size", 6)
		_score_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_score_label.offset_left = -500
		_score_label.offset_right = 500
		_score_label.offset_top = 104
		hud.add_child(_score_label)
		_bar = ProgressBar.new()
		_bar.name = "BoostBar"
		_bar.show_percentage = false
		_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_bar.offset_left = -400
		_bar.offset_right = 400
		_bar.offset_top = -126
		_bar.offset_bottom = -102
		_bar.modulate = Color(1.0, 0.65, 0.1)
		hud.add_child(_bar)
