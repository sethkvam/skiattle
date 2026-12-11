extends RefCounted
## Simulated judging panel and run telemetry watcher for judged competition events.
##
## A panel of JUDGES simulated judges scores each run from telemetry captured by
## Watch, adding small deterministic per-judge noise and dropping the highest and
## lowest marks per FIS rules (ICR 3403.2).
##
## Supported judging rubrics:
##   - Slopestyle and big air (FIS ICR 3403, Judges Handbook 8): 0 to 100 overall
##     impression weighting difficulty, execution, amplitude, variety, and
##     progression equally.
##   - Freeride (FWT Judging Rulebook 1.3, 2.1, 4.3): starts from a 50-point
##     baseline, adjusts +/-10 points per criterion (line, control, technique,
##     fluidity, and air & style), and subtracts FWT deductions (1 point per
##     whole second stopped or side-slipping, 1 to 3 for a hand drag, 15 to 20
##     for a crash).

## Number of judges on the scoring panel.
const JUDGES := 6
## Maximum +/- point noise applied to each judge's impression score.
const NOISE := 3
## Target number of scored hits over which slopestyle difficulty is averaged (FIS Level A: >= 6, ICR 3102.3.3).
const SLOPESTYLE_HITS := 6
## Maximum impression score allowed for a slopestyle or big air run containing any crash.
const CRASH_CAP := 25.0
## Speed threshold in m/s below which the rider counts as stopped.
const STOP_MS := 1.0
## Speed threshold in m/s below which a high-skid slide counts as side-slipping rather than turning.
const SLIP_MS := 6.0
## Lateral skid ratio above which carving returns zero edge grip (matches rider.gd).
const SLIP_SKID := 0.7
## Lateral skid ratio below which carving returns full technique credit.
const CARVE_SKID := 0.35
## Grace period in seconds after getting up from a crash before standing still counts as stopped.
const GETUP_S := 1.0
## Slope angle in degrees above which terrain counts as exposed steep ground in freeride line scoring.
const STEEP_DEG := 45.0
## Equivalent fall height in metres for a clean landing (matches rider.gd).
const EFH_CLEAN := 1.5
## Equivalent fall height in metres at which a landing crashes (matches rider.gd).
const EFH_CRASH := 3.0
## Landing alignment tolerance in degrees (matches rider.gd).
const LAND_TOL_DEG := 30.0
## Gravitational acceleration in m/s^2 used for wall-impact EFH and jump amplitude estimates.
const G := 9.81
## Vertical pop speed in m/s applied when leaving a jump lip (matches rider.gd).
const POP_LIP := 1.2
## Reference jump height in metres for full amplitude credit on airs taken off natural terrain.
const NO_FEATURE_TOP_M := 2.0
## Fractional distance down a landing slope (from knuckle to foot) where the sweet spot begins.
const SWEET_FROM := 1.0 / 3.0
## Backtracking tolerance in metres along the course line before ground counts as already ridden.
## Prevents padding a judged run by resetting or hiking back to repeat the same kicker or rail.
const BACK_M := 3.0

## Base integer seed used to generate deterministic judge noise per run number.
var seed_base := 0
## Set of trick names already landed in the career (name -> true). Shared with Career.tricks for progression.
var known := {}
## Trick names landed in earlier runs of the current event, used for big air variety penalties.
var earlier := []
## Most recent scoring breakdown: {judges, dropped, counted, criteria, deductions, score}.
var last := {}


## Creates a judging panel with base noise seed judge_seed and shared career_tricks dictionary.
func _init(judge_seed: int, career_tricks: Dictionary = {}) -> void:
	seed_base = judge_seed
	known = career_tricks


## Scores a completed run dictionary produced by Watch.run() and stores the breakdown in last.
## Compatible with Events.Judged's scoring hook signature.
func score(run: Dictionary) -> Variant:
	var fmt: String = run.get("format", "")
	last = _freeride(run) if fmt == "freeride" else _fis(run, fmt == "big_air")
	return last.score


## Drops the lowest and highest marks from judges and averages the remaining scores (ICR 3403.2).
## Returns {judges, dropped, counted, score}.
static func panel_score(judges: Array) -> Dictionary:
	var sorted: Array = judges.duplicate()
	sorted.sort()
	var counted: Array = sorted.slice(1, sorted.size() - 1)
	var sum := 0.0
	for j in counted:
		sum += j
	return {"judges": judges, "dropped": [sorted[0], sorted[-1]], "counted": counted, "score": sum / counted.size()}


## Formats a judging breakdown dictionary for the HUD results overlay, including any deduction total.
static func panel_line(last: Dictionary) -> String:
	if last.is_empty():
		return ""
	var line := "\nJudges %s: high and low out" % " ".join(PackedStringArray(last.judges.map(func(j): return str(j))))
	var total: int = last.deductions.get("total", 0)
	return line + (", %d off" % total if total > 0 else "")


func _noise(run_no: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_base * 1000003 + run_no
	var out := []
	for i in JUDGES:
		out.append(rng.randi_range(-NOISE, NOISE))
	return out


func _fis(run: Dictionary, big_air: bool) -> Dictionary:
	var airs: Array = run.get("airs", []).filter(func(a): return not a.get("tricks", []).is_empty())
	var rails: Array = run.get("grinds", []) + run.get("wall_rides", []) + run.get("manuals", [])
	var names := []  # Landed tricks only: crashed tricks do not count as progression or mark known.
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


static func _amplitude(airs: Array) -> float:
	if airs.is_empty():
		return 0.0
	var sum := 0.0
	for a in airs:
		var high := clampf(float(a.get("height_m", 0.0)) / maxf(float(a.get("top_m", NO_FEATURE_TOP_M)), 0.1), 0.0, 1.0)
		sum += 50.0 * high + (50.0 if a.get("sweet", false) else 0.0)
	return sum / airs.size()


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


func _progression(names: Array, rails: Array) -> float:
	if names.is_empty():
		return 0.0
	var fresh := names.filter(func(n): return not known.has(n)).size()
	return 100.0 * fresh / (names.size() + rails.size())


## Extracts distinct trick-category tags from landing dictionary a for variety scoring.
## Tags include spin direction, flip direction, snowskate deck tricks, and individual grab names.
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


## Formats a landing's trick list into a canonical comparison string (e.g. "720 + Mute").
static func trick_of(a: Dictionary) -> String:
	return " + ".join(PackedStringArray(a.get("tricks", [])))


## Returns the canonical trick string of the air in airs containing the most trick components, or "".
## Prevents trickless incidental hops after a landing from overriding a big air jump's trick name.
static func main_trick(airs: Array) -> String:
	var top := ""
	var most := 0
	for a in airs:
		var n: int = a.get("tricks", []).size()
		if n > most:
			most = n
			top = trick_of(a)
	return top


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


## Computes FWT integer point deductions from freeride run stats, landings, and crashes.
## Deducts 1 per whole second stopped or side-slipping, 1 to 3 for hard landings or stumbles
## (hand drags), and 15 to 20 per crash scaled by equivalent fall height.
## Returns {stops, hand_drags, crashes, total}.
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


static func _line(st: Dictionary) -> float:
	var steep := clampf((float(st.get("slope_deg", 0.0)) - 20.0) / 20.0, 0.0, 1.0)
	var exposed := clampf(float(st.get("steep_share", 0.0)) / 0.25, 0.0, 1.0)
	return steep + exposed - 1.0


static func _control(airs: Array, crashes: Array, slide_s: float) -> float:
	var c := 1.0 - crashes.size() - 0.1 * slide_s
	for a in airs:
		if a.get("result", "") in ["hard", "stumble"]:
			c -= 0.25
	return maxf(c, -1.0)


static func _fluidity(st: Dictionary) -> float:
	var target := maxf(0.4 * float(st.get("slope_deg", 0.0)), 5.0)
	return 2.0 * clampf(float(st.get("speed_ms", 0.0)) / target, 0.0, 1.0) - 1.0


static func _air_style(airs: Array) -> float:
	var v := 0.0
	for a in airs:
		var h := float(a.get("height_m", 0.0))
		if h < 1.0 or a.get("result", "") == "crash":
			continue
		var soft := 1.0 - clampf((float(a.get("efh", 0.0)) - EFH_CLEAN) / (EFH_CRASH - EFH_CLEAN), 0.0, 1.0)
		v += (0.25 * minf(h / 3.0, 1.0) + (0.25 if not a.get("tricks", []).is_empty() else 0.0)) * soft
	return 2.0 * minf(v, 1.0) - 1.0


## Extracts jump landing zone geometry for event_kind from parsed features.json data.
## Returns [{origin, along, right, half_w, knuckle, foot, top_m}], where top_m is the
## reference apex height above the lip at the jump's upper soft-landing speed with POP_LIP.
static func landings_of(features: Dictionary, event_kind: String) -> Array:
	var out := []
	for f: Dictionary in features.get("features", []):
		if f.get("event", "") != event_kind or not f.get("parts", {}).has("landing") or not f.get("frame", {}).has("origin"):
			continue
		var fr: Dictionary = f.frame
		var h := deg_to_rad(float(fr.heading_deg))  # Compass bearing matching Features.frame_point().
		var d: Dictionary = f.get("design", {})
		var land: Array = f.parts.landing
		var v := float(d.get("soft_ms", [0.0, 0.0])[1])
		var up := v * sin(deg_to_rad(float(d.get("takeoff_deg", 0.0)))) + POP_LIP
		out.append({"origin": Vector3(fr.origin[0], fr.origin[1], fr.origin[2]), "along": Vector3(sin(h), 0.0, -cos(h)),
				"right": Vector3(cos(h), 0.0, sin(h)), "half_w": float(f.across[1]), "knuckle": float(land[0]), "foot": float(land[1]),
				"top_m": up * up / (2.0 * G)})
	return out


## Per-frame telemetry collector for a judged run.
## Persists airs, rails, wall rides, manuals, crashes, and movement stats across
## checkpoint resets, and rejects repeated tricks taken from ground already ridden.
class Watch:
	## Jump landing zones from landings_of() used to compute amplitude and sweet-spot hits.
	var spots := []
	## Recorded landings enriched with height_m, top_m, and sweet fields.
	var airs := []
	## Recorded crash event dictionaries.
	var crashes := []
	## Recorded rail grind dictionaries.
	var grinds := []
	## Recorded wall-ride dictionaries.
	var wall_rides := []
	## Recorded manual dictionaries.
	var manuals := []
	## Accumulated time in seconds spent stopped after leaving the start gate.
	var stopped_s := 0.0
	## Accumulated time in seconds spent side-slipping.
	var slip_s := 0.0
	## Accumulated time in seconds spent actively riding on snow.
	var moving_s := 0.0
	## Total distance travelled in metres while moving on snow.
	var dist_m := 0.0
	## Rider's current course arc length in metres (left at 0.0 in freeride events).
	var at_s := 0.0
	## Furthest course arc length reached on snow during this run.
	var furthest_s := 0.0
	## True when the rider's last snow contact was on fresh ground (within BACK_M of furthest_s).
	var fresh := true
	## Count of hits ignored because they occurred on ground already ridden.
	var replayed := 0
	var _slope_sum := 0.0
	var _steep_s := 0.0
	var _carve_s := 0.0
	var _left_gate := false
	var _getting_up := 0.0
	var _slides := []
	var _from_y := INF
	var _top_y := -INF

	## Creates a Watch with optional jump landing zone descriptors from landings_of().
	func _init(landings: Array = []) -> void:
		spots = landings

	## Samples rider r's physics state and slide log for a physics step of dt seconds.
	func see(r: CharacterBody3D, dt: float) -> void:
		_slides = r.slides
		frame(r.velocity, r.heading, r.ground_normal, r.global_position.y, r.on_snow, r.fallen, dt)

	## Updates run telemetry from raw kinematic values for one step of dt seconds.
	## Airborne frames track apex elevation only. Fallen frames do not accrue stop time.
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
		if spd < STOP_MS:
			if _getting_up > 0.0:
				_getting_up -= dt
			elif _left_gate:
				stopped_s += dt
			return
		_left_gate = true
		_getting_up = 0.0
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

	## Records a landing dictionary l with measured air height and landing sweet-spot match.
	## Ignored (and counted as replayed if it had tricks) when taken off already-ridden ground.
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

	## Records a rail grind g if performed on fresh ground.
	func grinded(g: Dictionary) -> void:
		_hit(grinds, g)

	## Records a wall ride w if performed on fresh ground.
	func wall_rode(w: Dictionary) -> void:
		_hit(wall_rides, w)

	## Records a manual m if performed on fresh ground.
	func manualled(m: Dictionary) -> void:
		_hit(manuals, m)

	func _hit(kept: Array, hit: Dictionary) -> void:
		if fresh:
			kept.append(hit)
		else:
			replayed += 1

	## Records a crash event c regardless of fresh-ground status.
	func crashed(c: Dictionary) -> void:
		crashes.append(c)

	## Summarizes time-averaged movement metrics for the judging panel.
	func stats() -> Dictionary:
		var t := maxf(moving_s, 1e-6)
		return {"stopped_s": stopped_s, "slip_s": slip_s, "moving_s": moving_s, "dist_m": dist_m,
				"speed_ms": dist_m / t, "slope_deg": _slope_sum / t, "steep_share": _steep_s / t, "carve_share": _carve_s / t}

	## Packages all collected run telemetry into the dictionary format accepted by score().
	func run(fmt: String, run_no: int) -> Dictionary:
		var slid := 0.0
		for s in _slides:
			slid += float(s.s)
		return {"format": fmt, "run": run_no, "airs": airs, "crashes": crashes, "grinds": grinds,
				"wall_rides": wall_rides, "manuals": manuals, "stats": stats(), "slide_s": slid}
