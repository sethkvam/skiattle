extends RefCounted
## Trick point evaluation, combo chains, boost meter, and Trick-run medal thresholds.
##
## Implements an SSX-style trick scoring and boost system on top of trick reports
## emitted by rider.gd. Point values, combo timing and caps, and boost fill/drain
## rates are tuned against rider rotation rates (540 deg/s spin, 360 deg/s flip,
## ~1.4 s of flat-ground charged air). This script is independent of map geometry
## and receives rider events through Session.

const Bests = preload("res://scripts/bests.gd")

## Base points per 180-degree half-turn of spin (360 = 1,000 points).
const SPIN_HALF := 500
## Base points per full 360-degree frontflip or backflip.
const FLIP_WHOLE := 2000
## Base points awarded for landing a valid grab.
const GRAB_BASE := 500
## Additional points per second a grab is held in the air.
const GRAB_PER_S := 1000
## Flat point bonus for any trick started riding switch.
const SWITCH_BONUS := 500
## Flat point award for a snowskate ollie.
const OLLIE := 200
## Points per full snowskate deck roll (kickflip or heelflip).
const DECK_ROLL := 1500
## Points per 180-degree snowskate deck yaw rotation (pop shove-it).
const DECK_HALF := 500
## Base points for completing a rail grind.
const RAIL_BASE := 500
## Additional points per metre ground along a rail.
const RAIL_PER_M := 100
## Base points for completing a wall ride.
const WALL_BASE := 500
## Additional points per metre travelled along or up a wall.
const WALL_PER_M := 100
## Base points for completing a manual.
const MANUAL_BASE := 500
## Additional points per second a manual is held.
const MANUAL_PER_S := 500
## Fraction of landing trick points kept for each landing quality (crashes lose both points and combo).
const KEEP := {"clean": 1.0, "hard": 0.75, "stumble": 0.5, "crash": 0.0}
## Fraction of rail grind points kept when the grind ends by losing balance.
const FALLEN_OFF_KEEP := 0.5
## Maximum seconds on snow between tricks before an open combo chain banks automatically.
const COMBO_S := 3.0
## Maximum multiplier applied to a banked combo chain.
const COMBO_MAX := 5
## Trick-run medal thresholds per kilometre of course length (scaled from SSX Tricky Garibaldi).
const MEDALS_PER_KM := {"gold": 55000.0, "silver": 40000.0, "bronze": 25000.0}
## Minimum effective course length in kilometres used when scaling Trick-run medal thresholds.
const MEDAL_MIN_KM := 0.25
## Key prefix distinguishing Trick-run best scores from timed-run bests in the bests store.
const BEST_PREFIX := "trick: "
## Trick points required to fill the boost meter from 0.0 to 1.0.
const BOOST_FILL_POINTS := 4000.0
## Duration in seconds to drain a full boost meter while holding boost.
const BOOST_S := 5.0
## Forward acceleration in m/s^2 applied along the skis while boosting (roughly g * sin(8.9 deg)).
const BOOST_THRUST := 1.5


## Evaluates each trick in landing report l before landing-quality scaling.
## Returns [{name, points}] in the order reported by rider.gd.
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


# Counts completed turns of size turn in deg within landing tolerance tol (matching rider.gd).
static func _whole(deg: float, turn: float, tol: float) -> int:
	return int((absf(deg) + tol) / turn)


## Returns total points awarded for landing report l after applying KEEP[l.result].
static func landing_points(l: Dictionary) -> int:
	var sum := 0
	for t in tricks_of(l):
		sum += t.points
	return roundi(sum * float(KEEP.get(l.get("result", "clean"), 0.0)))


## Returns total points awarded for rail grind report g, halved if ended by losing balance.
static func grind_points(g: Dictionary) -> int:
	var points: float = RAIL_BASE + RAIL_PER_M * float(g.get("length_m", 0.0))
	return roundi(points * (FALLEN_OFF_KEEP if g.get("end", "") == "balance" else 1.0))


## Returns total points awarded for wall-ride report w from distance and height gained.
static func wall_points(w: Dictionary) -> int:
	return roundi(WALL_BASE + WALL_PER_M * (float(w.get("distance_m", 0.0)) + float(w.get("height_m", 0.0))))


## Returns total points awarded for manual report m from duration held.
static func manual_points(m: Dictionary) -> int:
	return roundi(MANUAL_BASE + MANUAL_PER_S * float(m.get("s", 0.0)))


## Computes {gold, silver, bronze} Trick-run point thresholds for a course of length_m metres,
## rounded to the nearest 100 points with a minimum length floor of MEDAL_MIN_KM.
static func medals_for(length_m: float) -> Dictionary:
	var km := maxf(length_m / 1000.0, MEDAL_MIN_KM)
	var out := {}
	for m in MEDALS_PER_KM:
		out[m] = roundf(MEDALS_PER_KM[m] * km / 100.0) * 100.0
	return out


## Returns the Trick-run bests storage key corresponding to timed-run key time_key.
static func best_key(time_key: String) -> String:
	return BEST_PREFIX + time_key


## Formats integer n with comma thousands separators (e.g. 12345 -> "12,345").
static func comma(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(-3)
	return ("-" if n < 0 else "") + s + out


## Combo-chain score accumulator for Trick runs.
## Tricks linked within COMBO_S on snow multiply by the link count up to COMBO_MAX
## when banked. Crashing discards the unbanked chain.
class Score:
	## Total banked points accumulated so far in the run.
	var total := 0
	## Unbanked raw points in the active combo chain before multiplication.
	var chain := 0
	## Number of tricks linked in the active combo chain.
	var links := 0
	## Seconds spent on snow since the last trick in the active chain.
	var idle_s := 0.0
	## Highest single banked combo payout achieved during the run.
	var best_chain := 0
	## Number of non-empty combo chains lost to crashes.
	var lost := 0

	## Adds positive trick points to the active combo chain and resets idle_s.
	func add(points: int) -> void:
		if points <= 0:
			return
		chain += points
		links += 1
		idle_s = 0.0

	## Returns the active combo multiplier (links clamped to COMBO_MAX).
	func multiplier() -> int:
		return mini(links, COMBO_MAX)

	## Advances the combo expiry timer by dt seconds while running is true, banking at COMBO_S.
	func tick(dt: float, running: bool) -> void:
		if links == 0 or not running:
			return
		idle_s += dt
		if idle_s >= COMBO_S:
			bank()

	## Banks the active combo chain into total, resets chain state, and returns the points banked.
	func bank() -> int:
		var paid := chain * multiplier()
		total += paid
		best_chain = maxi(best_chain, paid)
		chain = 0
		links = 0
		idle_s = 0.0
		return paid

	## Discards the active combo chain after a crash and increments lost if a chain was open.
	func lose() -> void:
		if links > 0:
			lost += 1
		chain = 0
		links = 0
		idle_s = 0.0

	## Returns true while rider r is actively performing a trick (airborne, grinding, wall-riding,
	## or holding a HUD-named manual) and not fallen. Pauses combo expiry and delays Trick finish.
	static func mid_trick(r) -> bool:
		if r.fallen:
			return false
		return not r.on_snow or r.wall_riding or not r.air_tricks().is_empty()

	## Formats the HUD score readout showing banked total and any active unbanked combo chain.
	func line() -> String:
		var scoring: GDScript = load("res://scripts/scoring.gd")
		var head: String = scoring.comma(total)
		if links == 0:
			return head
		return "%s   +%s x%d" % [head, scoring.comma(chain), multiplier()]


## Trick-charged boost meter providing forward thrust when spent.
class Boost:
	## Normalized boost meter charge from 0.0 (empty) to 1.0 (full).
	var level := 0.0
	## True once any boost thrust has been spent during the current run (marks run as assisted).
	var used := false

	## Charges the boost meter proportionally to trick points earned, clamped to 1.0.
	func fill(points: int) -> void:
		level = minf(level + points / BOOST_FILL_POINTS, 1.0)

	## Drains boost over dt seconds while wanted and charged, returning BOOST_THRUST or 0.0.
	func spend(dt: float, wanted: bool) -> float:
		if not wanted or level <= 0.0:
			return 0.0
		level = maxf(level - dt / BOOST_S, 0.0)
		used = true
		return BOOST_THRUST


## Per-run scoring, boost, assist tracking, judging watch forwarding, and HUD widgets.
class Session:
	## Active scoring mode: "trick" displays score, "race" enables boost spending, "" does neither.
	var mode := ""
	## Combo score tracker for the active run.
	var score := Score.new()
	## Boost meter for the active run.
	var boost := Boost.new()
	## True once the rider deploys a web rope during the active run (marks run as assisted).
	var web_used := false
	## Optional Judging.Watch collecting telemetry for judged events, or null.
	var watch = null
	## True once the run has finished so late-ending tricks award no points and open no chain.
	var closed := false
	var _score_label: Label
	var _bar: ProgressBar
	var _scoring = load("res://scripts/scoring.gd")  # Inner classes cannot call outer static functions directly.

	## Resets all per-run state for run_mode and optional Judging.Watch run_watch, updating HUD visibility.
	func begin(run_mode: String, run_watch = null) -> void:
		mode = run_mode
		score = Score.new()
		boost = Boost.new()
		web_used = false
		closed = false
		watch = run_watch
		if _score_label:
			_score_label.visible = mode == "trick"
			_bar.visible = mode == "race"

	## Returns the list of assist identifiers used during this run (Bests.BOOST, Bests.WEB).
	func assists() -> Array:
		var used := []
		if boost.used:
			used.append(Bests.BOOST)
		if web_used:
			used.append(Bests.WEB)
		return used

	## Advances combo timing, judging telemetry, web-usage tracking, boost thrust, and HUD for dt seconds.
	func tick(dt: float, r: CharacterBody3D, wanted: bool) -> void:
		web_used = web_used or r.rope != null
		if watch:
			watch.see(r, dt)
		if mode == "":
			return
		score.tick(dt, not r.fallen and not Score.mid_trick(r))
		r.boost = boost.spend(dt, mode == "race" and wanted and r.can_boost())
		update_hud()

	## Refreshes the score label or boost bar to match current session state.
	func update_hud() -> void:
		if not _score_label:
			return
		if mode == "trick":
			_score_label.text = score.line()
		elif mode == "race":
			_bar.value = 100.0 * boost.level

	## Forwards landing report l to watch, scores and applies its points, and returns the points awarded.
	func landed(l: Dictionary) -> int:
		if watch:
			watch.landed(l)
		return _record(_scoring.landing_points(l))

	## Forwards crash report c to watch and discards any unbanked combo chain.
	func crashed(c: Dictionary) -> void:
		if watch:
			watch.crashed(c)
		score.lose()

	## Forwards rail grind report g to watch, scores and applies its points, and returns the points awarded.
	func grinded(g: Dictionary) -> int:
		if watch:
			watch.grinded(g)
		return _record(_scoring.grind_points(g))

	## Forwards wall-ride report w to watch, scores and applies its points, and returns the points awarded.
	func wall_rode(w: Dictionary) -> int:
		if watch:
			watch.wall_rode(w)
		return _record(_scoring.wall_points(w))

	## Forwards manual report m to watch, scores and applies its points, and returns the points awarded.
	func manualled(m: Dictionary) -> int:
		if watch:
			watch.manualled(m)
		return _record(_scoring.manual_points(m))

	func _record(points: int) -> int:
		if not closed:
			score.add(points)
			boost.fill(points)
		return points

	## Returns the HUD suffix appended to the trick callout for points (combo bonus or replayed-ground notice).
	func paid_line(points: int) -> String:
		if closed:
			return ""
		if points > 0 and watch and not watch.fresh:
			return "   ground ridden already: no score"
		if mode != "trick" or points <= 0:
			return ""
		return "   +%s x%d" % [_scoring.comma(points), score.multiplier()]

	## Creates and attaches the hidden score Label under top and boost ProgressBar at index 0 of bars.
	func build_hud(top: Container, bars: Container) -> void:
		_score_label = Label.new()
		_score_label.name = "Score"
		_score_label.add_theme_font_size_override("font_size", 34)
		_score_label.add_theme_color_override("font_outline_color", Color.BLACK)
		_score_label.add_theme_constant_override("outline_size", 6)
		_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_score_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_score_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_score_label.visible = false
		top.add_child(_score_label)
		_bar = ProgressBar.new()
		_bar.name = "BoostBar"
		_bar.show_percentage = false
		_bar.custom_minimum_size.y = 24
		_bar.modulate = Color(1.0, 0.65, 0.1)
		load("res://scripts/hud.gd").paint_bar(_bar)
		_bar.visible = false
		bars.add_child(_bar)
		bars.move_child(_bar, 0)
