extends RefCounted
## The judges of a judged event (task S4, docs/GAME_LOOP.md "Scoring the judged events in code"). A
## panel of JUDGES simulated judges scores a run from what the game measured on it (Watch, below), each
## with a little seeded noise, and FIS's rule takes out the high and the low (ICR 3403.2).
##
##   - Slopestyle and big air (ICR 3403, HB 8): each judge gives a 0-100 overall impression, weighing
##     difficulty, execution, amplitude, variety and progression equally.
##   - Freeride (FWT Judging Rulebook 1.3, 2.1, 4.3): each judge starts at 50, moves up or down on
##     line, control, technique, fluidity, and air & style, and takes off the FWT's deductions: 1 a
##     whole second stopped or side-slipping, 1-3 for a hand drag, 15-20 for a crash.
##
## The rules name the criteria; how each is read off the game's numbers is this file's choice, and
## every scale here is a game value.

const JUDGES := 6
const NOISE := 3            # points either way a judge's impression may differ, a game value
## Judged hits a slopestyle's difficulty is averaged over: FIS Level A asks at least 6 (ICR 3102.3.3).
const SLOPESTYLE_HITS := 6
const CRASH_CAP := 25.0     # the most an impression can be of a run with a crash, a game value
const STOP_MS := 1.0        # m/s, under which a rider has stopped (biathlon_ride.gd's MAT_STOP_MS)
const SLIP_MS := 6.0        # m/s, under which a slide across the skis is a side-slip (the profiles' skate_max), not a turn
const SLIP_SKID := 0.7      # share of the speed across the skis at which rider.gd's carve gives nothing back
const CARVE_SKID := 0.35    # ... and under which it gives back all it can
const GETUP_S := 1.0        # s after getting up that being still isn't a stop: the 2 m/s² push is at STOP_MS in 0.5 s, a game value
const STEEP_DEG := 45.0     # degrees: how docs/GAME_LOOP.md's face table measures exposure
const EFH_CLEAN := 1.5      # m, rider.gd's: a clean landing ...
const EFH_CRASH := 3.0      # ... and a crash
const LAND_TOL_DEG := 30.0  # degrees, rider.gd's: a landing's alignment
const G := 9.81
const POP_LIP := 1.2        # m/s, rider.gd's pop off a lip
const NO_FEATURE_TOP_M := 2.0 # m, amplitude's full height for an air off no built feature
## A landing's sweet spot: from a third of the way down it to its foot. On the big air that is its 28°
## point (J1's design: 29.3 m from the lip on a landing from 20 to 47.9 m), as docs/GAME_LOOP.md asks.
const SWEET_FROM := 1.0 / 3.0
## Ground scores once. Once a rider has gone back along the line, by R or on foot, no hit counts until it
## takes off past the furthest point it had reached: so no kicker, rail or jump can pad a run by being hit
## twice. This much back is the line's own jitter, not going back; the shortest air a trick fits in flies further.
const BACK_M := 3.0

var seed_base := 0
## Tricks new to the career count as progression, once landed. Shared with the career, so a trick is new
## only once.
var known := {}
## The tricks of this event's earlier runs: big air's variety.
var earlier := []
## The last run scored: {judges, dropped, counted, criteria, deductions, score}.
var last := {}


func _init(judge_seed: int, career_tricks: Dictionary = {}) -> void:
	seed_base = judge_seed
	known = career_tricks


## Scores a run: {format, run, airs, grinds, wall_rides, manuals, crashes, stats} (Watch.run()). Works
## as Events.Judged's hook.
func score(run: Dictionary) -> Variant:
	var fmt: String = run.get("format", "")
	last = _freeride(run) if fmt == "freeride" else _fis(run, fmt == "big_air")
	return last.score


## The panel: six integer scores, the high and low out and the rest averaged (ICR 3403.2).
static func panel_score(judges: Array) -> Dictionary:
	var sorted: Array = judges.duplicate()
	sorted.sort()
	var counted: Array = sorted.slice(1, sorted.size() - 1)
	var sum := 0.0
	for j in counted:
		sum += j
	return {"judges": judges, "dropped": [sorted[0], sorted[-1]], "counted": counted, "score": sum / counted.size()}


## The panel for the HUD: the judges as they marked, and what came off.
static func panel_line(last: Dictionary) -> String:
	if last.is_empty():
		return ""
	var line := "\nJudges %s: high and low out" % " ".join(PackedStringArray(last.judges.map(func(j): return str(j))))
	var total: int = last.deductions.get("total", 0)
	return line + (", %d off" % total if total > 0 else "")


## Each judge's seeded difference on this run: the same seed and run give the same panel.
func _noise(run_no: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_base * 1000003 + run_no
	var out := []
	for i in JUDGES:
		out.append(rng.randi_range(-NOISE, NOISE))
	return out


## Slopestyle's run or big air's jump. A hit is an air with a trick, or a grind, wall ride or manual.
func _fis(run: Dictionary, big_air: bool) -> Dictionary:
	var airs: Array = run.get("airs", []).filter(func(a): return not a.get("tricks", []).is_empty())
	var rails: Array = run.get("grinds", []) + run.get("wall_rides", []) + run.get("manuals", [])
	var names := []  # the tricks landed: one that crashed is neither new to the career nor known to it
	for a in airs:
		if a.get("result", "clean") != "crash":
			names.append(trick_of(a))
	var crits := {
		"difficulty": _difficulty(airs, rails, 1 if big_air else SLOPESTYLE_HITS),
		"execution": _execution(airs),
		"amplitude": _amplitude(airs),
		"variety": _variety(airs, rails, names, big_air),
		"progression": _progression(names, rails),
	}
	var base := 0.0
	for k in crits:
		base += crits[k] / crits.size()
	if not run.get("crashes", []).is_empty():
		base = minf(base, CRASH_CAP)
	var judges := []
	for n in _noise(int(run.get("run", 1))):
		judges.append(clampi(roundi(base + n), 0, 100))
	var out := panel_score(judges)
	out.criteria = crits
	out.deductions = {}
	for name in names:
		known[name] = true
		earlier.append(name)
	return out


## Difficulty, 0-100: rotation about each axis, flips and grabs held (docs/GAME_LOOP.md). A 1080 is 48,
## a double flip 50, a grab held 1 s 20. Averaged over the hits the format asks for, its best ones.
static func _difficulty(airs: Array, rails: Array, hits: int) -> float:
	var each := []
	for a in airs:
		var d := 8.0 * int((absf(a.get("spin_deg", 0.0)) + LAND_TOL_DEG) / 180.0)
		d += 25.0 * int((absf(a.get("flip_deg", 0.0)) + LAND_TOL_DEG) / 360.0)
		d += 25.0 * int((absf(a.get("deck_roll_deg", 0.0)) + 20.0) / 360.0) + 8.0 * int((absf(a.get("deck_yaw_deg", 0.0)) + 20.0) / 180.0)
		for g in a.get("grabs", []):
			d += minf(20.0 * float(g.s), 20.0)
		each.append(minf(d, 100.0))
	for r in rails:
		each.append(minf(10.0 + 2.0 * (float(r.get("length_m", 0.0)) + float(r.get("distance_m", 0.0))), 40.0))
	each.sort()
	each.reverse()
	var sum := 0.0
	for d in each.slice(0, hits):
		sum += d
	return sum / hits


## Execution, 0-100: S3's landing alignment and EFH, a landing's two halves. Clean within the rider's
## tolerance is aligned by how far inside it; EFH falls from all at the clean limit to none at a crash's.
## A stumble keeps half, a crash nothing.
static func _execution(airs: Array) -> float:
	if airs.is_empty():
		return 0.0
	var sum := 0.0
	for a in airs:
		var off := maxf(float(a.get("tilt_deg", 0.0)), float(a.get("yaw_deg", 0.0)))
		var aligned := 1.0 - clampf(off / LAND_TOL_DEG, 0.0, 1.0)
		var soft := 1.0 - clampf((float(a.get("efh", 0.0)) - EFH_CLEAN) / (EFH_CRASH - EFH_CLEAN), 0.0, 1.0)
		var keep: float = {"clean": 1.0, "hard": 1.0, "stumble": 0.5}.get(a.get("result", "clean"), 0.0)
		sum += 100.0 * keep * (aligned + soft) / 2.0
	return sum / airs.size()


## Amplitude, 0-100: height over the lip against what the jump gives at the top of its soft speeds, and
## landing in the sweet spot, half each (HB 8.3.2).
static func _amplitude(airs: Array) -> float:
	if airs.is_empty():
		return 0.0
	var sum := 0.0
	for a in airs:
		var high := clampf(float(a.get("height_m", 0.0)) / maxf(float(a.get("top_m", NO_FEATURE_TOP_M)), 0.1), 0.0, 1.0)
		sum += 50.0 * high + (50.0 if a.get("sweet", false) else 0.0)
	return sum / airs.size()


## Variety, 0-100: different trick kinds and directions. A big air jump can mix a spin, a flip and a
## grab, and one repeating an earlier jump of the final loses half; a slopestyle run has more to mix.
func _variety(airs: Array, rails: Array, names: Array, big_air: bool) -> float:
	var kinds := {}
	for a in airs:
		for k in kinds_of(a):
			kinds[k] = true
	for r in rails:
		kinds["rail" if r.has("length_m") else ("wall" if r.has("distance_m") else "manual")] = true
	var full: float = 3.0 if big_air else float(SLOPESTYLE_HITS)
	var v := 100.0 * minf(kinds.size() / full, 1.0)
	if big_air and names.any(func(n): return n in earlier):
		v *= 0.5
	return v


## Progression, 0-100: the share of the run's tricks new to the career. Rails are not named by trick.
func _progression(names: Array, rails: Array) -> float:
	if names.is_empty():
		return 0.0
	var fresh := names.filter(func(n): return not known.has(n)).size()
	return 100.0 * fresh / (names.size() + rails.size())


## An air's kinds: which way it spun and flipped, each grab, what the deck did.
static func kinds_of(a: Dictionary) -> Array:
	var out := []
	var spin := float(a.get("spin_deg", 0.0))
	if absf(spin) + LAND_TOL_DEG >= 180.0:
		out.append("spin right" if spin > 0.0 else "spin left")
	var flip := float(a.get("flip_deg", 0.0))
	if absf(flip) + LAND_TOL_DEG >= 360.0:
		out.append("flip front" if flip > 0.0 else "flip back")
	if absf(float(a.get("deck_roll_deg", 0.0))) + 20.0 >= 360.0 or absf(float(a.get("deck_yaw_deg", 0.0))) + 20.0 >= 180.0:
		out.append("deck")
	for g in a.get("grabs", []):
		out.append("grab " + String(g.name))
	return out


## An air's trick as big air compares them: its names, in the rider's order.
static func trick_of(a: Dictionary) -> String:
	return " + ".join(PackedStringArray(a.get("tricks", [])))


## The trick a run is remembered by: its air with the most in it, as big air counts a jump's trick. A
## small bump after the jump's landing has no tricks and doesn't take its place.
static func main_trick(airs: Array) -> String:
	var top := ""
	var most := 0
	for a in airs:
		var n: int = a.get("tricks", []).size()
		if n > most:
			most = n
			top = trick_of(a)
	return top


## A freeride run: each judge starts at 50, moves up to 10 either way on each of the five criteria, and
## takes off the deductions. A judge's noise is in the impression, so a deduction comes off whole.
func _freeride(run: Dictionary) -> Dictionary:
	var st: Dictionary = run.get("stats", {})
	var airs: Array = run.get("airs", [])
	var crashes: Array = run.get("crashes", [])
	var crits := {
		"line": _line(st),
		"control": _control(airs, crashes, run.get("slide_s", 0.0)),
		"technique": 2.0 * float(st.get("carve_share", 0.0)) - 1.0,
		"fluidity": _fluidity(st),
		"air_style": _air_style(airs),
	}
	var moved := 0.0
	for k in crits:
		moved += 10.0 * clampf(crits[k], -1.0, 1.0)
	var ded := deductions(st, airs, crashes)
	var judges := []
	for n in _noise(int(run.get("run", 1))):
		judges.append(clampi(mini(roundi(50.0 + moved + n), 100) - ded.total, 0, 100))
	var out := panel_score(judges)
	out.criteria = crits
	out.deductions = ded
	return out


## The FWT's deductions (FWT-J 4.3), in whole points: 1 a whole second stopped or side-slipping; a hand
## drag, which the game takes as a landing hard enough to put a hand down, 1 at the clean limit up to
## 3 at a crash's (a stumble 3); a crash 15, up to 20 from twice the crash's EFH (or a wall as hard).
static func deductions(st: Dictionary, airs: Array, crashes: Array) -> Dictionary:
	var stops := int(float(st.get("stopped_s", 0.0)) + float(st.get("slip_s", 0.0)) + 1e-6)
	var drags := 0
	for a in airs:
		match a.get("result", ""):
			"hard":
				drags += 1 + roundi(2.0 * clampf((float(a.get("efh", 0.0)) - EFH_CLEAN) / (EFH_CRASH - EFH_CLEAN), 0.0, 1.0))
			"stumble":
				drags += 3
	var falls := 0
	for c in crashes:
		var efh := float(c.get("efh", 0.0))
		if c.has("into"):
			efh = pow(float(c.into), 2.0) / (2.0 * G)
		falls += 15 + roundi(5.0 * clampf((efh - EFH_CRASH) / EFH_CRASH, 0.0, 1.0))
	return {"stops": stops, "hand_drags": drags, "crashes": falls, "total": stops + drags + falls}


## Line, -1 to 1: steepness and exposure under the path, half each. Mean slope from 20° to 40°, and the
## share over 45° up to a quarter: Cowboy Cliffs' whole face is median 38.3° with 25 % over 45°
## (docs/GAME_LOOP.md), so riding its steep ground scores near the top.
static func _line(st: Dictionary) -> float:
	var steep := clampf((float(st.get("slope_deg", 0.0)) - 20.0) / 20.0, 0.0, 1.0)
	var exposed := clampf(float(st.get("steep_share", 0.0)) / 0.25, 0.0, 1.0)
	return steep + exposed - 1.0


## Control, -1 to 1: down 1 a crash, 0.25 a hard landing or stumble, 0.1 a second the edge let go.
static func _control(airs: Array, crashes: Array, slide_s: float) -> float:
	var c := 1.0 - crashes.size() - 0.1 * slide_s
	for a in airs:
		if a.get("result", "") in ["hard", "stumble"]:
			c -= 0.25
	return maxf(c, -1.0)


## Fluidity, -1 to 1: speed while moving for that steepness. Full at 0.4 m/s a degree, so at 15 m/s on
## Cowboy Cliffs' 38°: its 817 m line in 54 s, inside the 40 s to 3 min a run takes (Frontiers 2025).
## Half that is the middle. Time stopped is the deduction's, not this.
static func _fluidity(st: Dictionary) -> float:
	var target := maxf(0.4 * float(st.get("slope_deg", 0.0)), 5.0)
	return 2.0 * clampf(float(st.get("speed_ms", 0.0)) / target, 0.0, 1.0) - 1.0


## Air & style, -1 to 1: airs of a metre or more, each worth up to a quarter by its height over 3 m and
## up to a quarter with a trick, kept by how soft it landed. None is the bottom, two big styled ones
## the top.
static func _air_style(airs: Array) -> float:
	var v := 0.0
	for a in airs:
		var h := float(a.get("height_m", 0.0))
		if h < 1.0 or a.get("result", "") == "crash":
			continue
		var soft := 1.0 - clampf((float(a.get("efh", 0.0)) - EFH_CLEAN) / (EFH_CRASH - EFH_CLEAN), 0.0, 1.0)
		v += (0.25 * minf(h / 3.0, 1.0) + (0.25 if not a.get("tricks", []).is_empty() else 0.0)) * soft
	return 2.0 * minf(v, 1.0) - 1.0


## Where a format's jumps land, from J1's features: [{origin, along, right, half_w, knuckle, foot,
## top_m}], with along and right the feature's axes on the map. top_m is the height over the lip at
## the top of its soft speeds, with the pop: (v sin takeoff + POP_LIP)²/2g.
static func landings_of(features: Dictionary, event_kind: String) -> Array:
	var out := []
	for f: Dictionary in features.get("features", []):
		if f.get("event", "") != event_kind or not f.get("parts", {}).has("landing") or not f.get("frame", {}).has("origin"):
			continue
		var fr: Dictionary = f.frame
		var h := deg_to_rad(float(fr.heading_deg))  # the bearing, as Features.frame_point() takes it
		var d: Dictionary = f.get("design", {})
		var land: Array = f.parts.landing
		var v := float(d.get("soft_ms", [0.0, 0.0])[1])
		var up := v * sin(deg_to_rad(float(d.get("takeoff_deg", 0.0)))) + POP_LIP
		out.append({"origin": Vector3(fr.origin[0], fr.origin[1], fr.origin[2]), "along": Vector3(sin(h), 0.0, -cos(h)),
				"right": Vector3(cos(h), 0.0, sin(h)), "half_w": float(f.across[1]), "knuckle": float(land[0]), "foot": float(land[1]),
				"top_m": up * up / (2.0 * G)})
	return out


## What a judged run is judged on, watched frame by frame from the count's end to the finish. It keeps
## the run's airs across a checkpoint reset, which clears the rider's own lists, and counts no hit from
## ground already ridden (BACK_M).
class Watch:
	var spots := []       # landings_of(): where this event's jumps land
	var airs := []        # each landing's dictionary, with height_m, top_m and sweet
	var crashes := []
	var grinds := []
	var wall_rides := []
	var manuals := []
	var stopped_s := 0.0
	var slip_s := 0.0
	var moving_s := 0.0
	var dist_m := 0.0
	var at_s := 0.0       # where the rider is along the line, set by the game; a freeride has no line and leaves it
	var furthest_s := 0.0 # the furthest along it the rider has been on the snow
	var fresh := true     # the last it was on the snow, it was on new ground, so a hit from there counts
	var replayed := 0     # hits that didn't count, being on ground already ridden: landings with a trick, grinds, wall rides, manuals
	var _slope_sum := 0.0
	var _steep_s := 0.0
	var _carve_s := 0.0
	var _left_gate := false
	var _getting_up := 0.0  # s left of GETUP_S
	var _slides := []     # the rider's, for the seconds its edge let go
	var _from_y := INF    # the height of the last frame on the snow, and the top since
	var _top_y := -INF

	func _init(landings: Array = []) -> void:
		spots = landings

	func see(r: CharacterBody3D, dt: float) -> void:
		_slides = r.slides
		frame(r.velocity, r.heading, r.ground_normal, r.global_position.y, r.on_snow, r.fallen, dt)

	## One frame's numbers. Off the snow it only keeps the height; down after a crash it counts for
	## nothing, the crash's deduction being what that costs.
	func frame(v: Vector3, heading: Vector3, n: Vector3, y: float, on_snow: bool, fallen: bool, dt: float) -> void:
		if not on_snow:
			_top_y = maxf(_top_y, y)
			return
		_from_y = y
		_top_y = y
		fresh = at_s >= furthest_s - BACK_M
		furthest_s = maxf(furthest_s, at_s)
		if fallen:
			_getting_up = GETUP_S
			return
		var spd := v.length()
		if spd >= STOP_MS:
			_left_gate = true
			_getting_up = 0.0
		elif _getting_up > 0.0:
			_getting_up -= dt
			return
		elif _left_gate:
			stopped_s += dt
			return
		else:
			return
		var fwd := (heading - n * heading.dot(n)).normalized()
		var skid := absf(v.dot(fwd.cross(n))) / spd
		if spd < SLIP_MS and skid >= SLIP_SKID:
			slip_s += dt
			return
		moving_s += dt
		dist_m += spd * dt
		var slope := rad_to_deg(acos(clampf(n.y, -1.0, 1.0)))
		_slope_sum += slope * dt
		if slope >= STEEP_DEG:
			_steep_s += dt
		_carve_s += dt * (1.0 - smoothstep(CARVE_SKID, SLIP_SKID, skid))

	## A landing, on the rider's signal: how high this air went, and whether it came down on a landing's
	## sweet spot. The air's top is the last frame's; the touchdown frame is on the way down.
	func landed(l: Dictionary) -> void:
		if not fresh:
			replayed += int(not l.get("tricks", []).is_empty())
			return
		var a: Dictionary = l.duplicate()
		a.height_m = maxf(_top_y - _from_y, 0.0)
		a.top_m = NO_FEATURE_TOP_M
		a.sweet = false
		for s in spots:
			var d: Vector3 = l.get("pos", Vector3.ZERO) - s.origin
			var u: float = d.dot(s.along)
			if absf(d.dot(s.right)) <= s.half_w + 1.0 and u >= 0.0 and u <= s.foot + 10.0:
				a.top_m = s.top_m
				a.sweet = u >= s.knuckle + SWEET_FROM * (s.foot - s.knuckle) and u <= s.foot
				break
		airs.append(a)

	## A grind, a wall ride and a manual count as a landing does: only on new ground (fresh).
	func grinded(g: Dictionary) -> void:
		_hit(grinds, g)

	func wall_rode(w: Dictionary) -> void:
		_hit(wall_rides, w)

	func manualled(m: Dictionary) -> void:
		_hit(manuals, m)

	func _hit(kept: Array, hit: Dictionary) -> void:
		if fresh:
			kept.append(hit)
		else:
			replayed += 1

	func crashed(c: Dictionary) -> void:
		crashes.append(c)

	## The numbers the panel reads: what this run did, per second moving.
	func stats() -> Dictionary:
		var t := maxf(moving_s, 1e-6)
		return {"stopped_s": stopped_s, "slip_s": slip_s, "moving_s": moving_s, "dist_m": dist_m,
				"speed_ms": dist_m / t, "slope_deg": _slope_sum / t, "steep_share": _steep_s / t, "carve_share": _carve_s / t}

	## The run as the panel takes it.
	func run(fmt: String, run_no: int) -> Dictionary:
		var slid := 0.0
		for s in _slides:
			slid += float(s.s)
		return {"format": fmt, "run": run_no, "airs": airs, "crashes": crashes, "grinds": grinds,
				"wall_rides": wall_rides, "manuals": manuals, "stats": stats(), "slide_s": slid}
