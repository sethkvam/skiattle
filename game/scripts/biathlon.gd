extends RefCounted
## Biathlon rules, physiological model, shooting range, and race state machine.
##
## Models an IBU sprint biathlon: three ski loops with prone shooting after the
## first loop, standing shooting after the second, five targets at 50 m per bout,
## and one 150 m penalty loop for each target left standing. This script holds
## all mode-independent logic (heart rate, rifle sway, target scoring, race phase
## transitions, autopilot shooter, and range/rifle meshes). It reads rider state
## without modifying rider physics.
##
## Rule references: IBU Event and Competition Rules 2026 (1.4 sprint format,
## 3.4.1 north-facing range, 3.4.2.1 50 m range distance, 3.4.3.2 2 x 1.5 m mat,
## 3.4.4.3 targets 0.8 to 1.0 m above ramp, 3.3.11 150 m +/- 5 m level penalty
## oval within 60 m of the range) and biathlonworld.com Rules Overview (45 mm
## prone and 115 mm standing hit circles).

const Course = preload("res://scripts/course.gd")

## Number of shots and targets per shooting bout.
const SHOTS := 5
## Total ski loops in a sprint biathlon race.
const LOOPS := 3
## Shooting stances in bout order: prone after loop 1, standing after loop 2.
const BOUTS := ["prone", "standing"]
## Horizontal distance in metres from the firing mat to the target bank.
const DISTANCE_M := 50.0
## Hit circle diameters in metres by stance (45 mm prone, 115 mm standing).
const HIT_DIAMETER_M := {"prone": 0.045, "standing": 0.115}
## Visual diameter in metres of each black target plate. Prone counts only its inner circle.
const PLATE_DIAMETER_M := 0.115
## Centre-to-centre spacing in metres between adjacent targets on the bank.
const TARGET_SPACING_M := 0.33
## Height in metres of target centres above the firing mat (IBU rule: 0.8 to 1.0 m).
const TARGET_Y_M := 0.9
## Eye and muzzle height in metres above the mat for each shooting stance.
const EYE_Y_M := {"prone": 0.35, "standing": 1.55}
## Maximum spacing in metres between terrain-projected course points on race lines.
const LINE_STEP_M := 4.0

## Resting heart rate in beats per minute for a fit skier.
const HR_REST := 50.0
## Maximum heart rate in beats per minute for a fit skier.
const HR_MAX := 190.0
## Exponential recovery time constant in seconds when resting.
## Calibrated so heart rate falls from 86% to 67% of HR_MAX over 27.9 s of
## shooting (Hoffmann and Street 1992, Laaksonen et al. 2018).
const TAU_DOWN_S := 72.9
## Exponential rise time constant in seconds under skiing exertion.
const TAU_UP_S := 30.0
## Heart rate in bpm (90% of HR_MAX) corresponding to full sway load while skiing.
const HR_LOAD := 171.0

## Normalized effort contribution from skating on flat snow (about 85% of HR_MAX).
const SKATE_EFFORT := 0.8
## Normalized effort contribution when climbing at CLIMB_REF_MS vertical speed.
const CLIMB_EFFORT := 0.45
## Reference vertical climb speed in m/s corresponding to CLIMB_EFFORT.
const CLIMB_REF_MS := 0.6
## Normalized effort contribution from gliding at SPEED_REF_MS.
const SPEED_EFFORT := 0.1
## Reference gliding speed in m/s corresponding to SPEED_EFFORT.
const SPEED_REF_MS := 25.0

## Resting aim sway RMS amplitude in metres at the target per axis, breath not held.
## Tuned so a centred shot with breath held at 67% HR_MAX hits roughly 9 in 10
## times, rewarding patience for a clean sight picture.
const SWAY_M := {"prone": 0.0185, "standing": 0.04}
## Additional fractional sway gain at HR_LOAD by stance.
## Standing gains 50% under load (Laaksonen et al.), prone uses 25% for gameplay feel.
const SWAY_GAIN := {"prone": 0.25, "standing": 0.5}
## Sway multiplier while holding breath.
const HOLD_STEADY := 0.5
## Maximum duration in seconds the rider can hold their breath before gasping.
const HOLD_MAX_S := 6.0
## Duration in seconds of the out-of-breath gasp period after over-holding.
const GASP_S := 2.0
## Sway multiplier during the out-of-breath gasp period.
const GASP_SWAY := 1.5
## Exponential easing rate (1/s) at which sway transitions to a new target amplitude.
const STEADY_RATE := 3.0


## Estimates the rider's normalized exertion (0.0 to 1.0) from skating, climbing, and speed.
## Returns 0.0 while airborne. Tucking below the profile's skate speed counts as skating.
static func effort(r) -> float:
	if not r.on_snow:
		return 0.0
	var spd: float = r.velocity.length()
	var e := 0.0
	if r.tuck and not r.brake and spd < r.profile.skate_max + 0.5:
		e += SKATE_EFFORT
	e += CLIMB_EFFORT * maxf(r.velocity.y, 0.0) / CLIMB_REF_MS
	e += SPEED_EFFORT * minf(spd / SPEED_REF_MS, 1.0)
	return clampf(e, 0.0, 1.0)


## Exponential heart-rate model tracking beats per minute under changing exertion.
class Heart:
	## Current heart rate in beats per minute (starts elevated at the start line).
	var bpm := 70.0

	## Advances the heart rate over delta seconds toward the target for normalized work (0.0 to 1.0).
	func update(delta: float, work: float) -> void:
		var want: float = lerpf(HR_REST, HR_MAX, clampf(work, 0.0, 1.0))
		bpm = want + (bpm - want) * exp(-delta / (TAU_UP_S if want > bpm else TAU_DOWN_S))


## Seeded rifle aim sway composed of slow body drift and pulse harmonics on each axis.
## Weighted so the RMS on each axis equals the current amplitude, making simulations deterministic.
class Sway:
	## Harmonic weights normalized for unit RMS across the three sine components.
	const WEIGHTS := [0.995, 0.711, 0.711]
	## Base frequencies in Hz for the two slow body-sway harmonics (the third uses pulse rate).
	const HZ := [0.31, 0.83]
	## Current oscillator phases in radians (three per axis, six total).
	var phase := PackedFloat32Array()
	## Smoothed RMS sway amplitude in metres at the target.
	var size := 0.0
	## Seconds the breath has been held continuously.
	var hold_s := 0.0
	## Remaining seconds of gasping after exceeding HOLD_MAX_S.
	var gasp_s := 0.0
	## Current aim offset in metres on the target plane (x right, y up).
	var offset := Vector2.ZERO

	## Initializes random oscillator phases deterministically from seed_value.
	func _init(seed_value: int) -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		for i in 6:
			phase.append(rng.randf() * TAU)

	## Resets breath hold, gasp state, and smoothed amplitude for a fresh shooting bout.
	func let_breathe() -> void:
		hold_s = 0.0
		gasp_s = 0.0
		size = 0.0

	## Returns the unheld RMS sway amplitude in metres at the given heart rate and stance.
	static func amplitude(bpm: float, stance: String) -> float:
		var work := clampf((bpm - HR_REST) / (HR_LOAD - HR_REST), 0.0, 1.25)
		return SWAY_M[stance] * (1.0 + SWAY_GAIN[stance] * work)

	## Advances sway and breathing state by delta seconds.
	## Holding breath steadies aim for up to HOLD_MAX_S before triggering a GASP_S penalty.
	## Releasing early recovers hold time with no penalty.
	func advance(delta: float, bpm: float, stance: String, holding: bool) -> void:
		var steady := 1.0
		if gasp_s > 0.0:
			gasp_s -= delta
			steady = GASP_SWAY
			hold_s = 0.0
		elif holding:
			hold_s += delta
			steady = HOLD_STEADY
			if hold_s >= HOLD_MAX_S:
				gasp_s = GASP_S
		else:
			hold_s = maxf(hold_s - delta, 0.0)
		var want: float = amplitude(bpm, stance) * steady
		size = want if size == 0.0 else lerpf(size, want, 1.0 - exp(-STEADY_RATE * delta))
		var v := Vector2.ZERO
		for axis in 2:
			var sum := 0.0
			for k in 3:
				var hz: float = bpm / 60.0 if k == 2 else HZ[k] * (1.0 + 0.17 * axis)
				phase[axis * 3 + k] = fmod(phase[axis * 3 + k] + TAU * hz * delta, TAU)
				sum += WEIGHTS[k] * sin(phase[axis * 3 + k])
			v[axis] = sum * size
		offset = v


## Five-target shooting bank lying in a plane perpendicular to the firing lane.
## Coordinates p on the bank plane are in metres from the bank centre (x right, y up from the mat).
class Bank:
	## World-space centre of the five-target bank.
	var center := Vector3.ZERO
	## Unit vector pointing to the shooter's right along the target plane.
	var right := Vector3.RIGHT
	## Unit normal of the target plane pointing toward the firing mat.
	var normal := Vector3.BACK
	## Per-target state array where true means the target plate has been hit.
	var down := [false, false, false, false, false]

	## Creates a target bank at world position c facing along towards_mat.
	func _init(c: Vector3, towards_mat: Vector3) -> void:
		center = c
		normal = towards_mat.normalized()
		right = Vector3.UP.cross(normal).normalized()

	## Resets all five targets to standing.
	func reset() -> void:
		down = [false, false, false, false, false]

	## Returns the 2D bank-plane centre of target index i (0 to 4, left to right).
	func target_center(i: int) -> Vector2:
		return Vector2((i - 2) * TARGET_SPACING_M, 0.0)

	## Converts a 2D bank-plane point p into a 3D world-space position.
	func world(p: Vector2) -> Vector3:
		return center + right * p.x + Vector3.UP * p.y

	## Intersects the forward ray from a through b with the target plane.
	## Returns a Vector2 in bank coordinates, or null if the ray does not travel toward the bank.
	func cross(a: Vector3, b: Vector3) -> Variant:
		var d := b - a
		var along := d.dot(normal)
		if along >= -1e-6:
			return null
		var t := (center - a).dot(normal) / along
		if t <= 0.0:
			return null
		var q := a + d * t - center
		return Vector2(q.dot(right), q.y)

	## Scores a shot at bank point p using the hit radius for stance.
	## Returns the knocked-down target index (0 to 4), or -1 on a miss or repeat hit on a downed plate.
	func score(p: Vector2, stance: String) -> int:
		for i in down.size():
			if not down[i] and p.distance_to(target_center(i)) <= HIT_DIAMETER_M[stance] / 2.0:
				down[i] = true
				return i
		return -1

	## Returns the number of targets still standing.
	func standing() -> int:
		return down.count(false)


## State machine enforcing the sprint biathlon sequence: loop, bout, penalties,
## loop, bout, penalties, loop, finish.
##
## External callers advance the race solely through its transition methods
## (start_bout(), fire(), end_bout(), lap_at(), next_loop(), finish(), fell())
## and never mutate fields directly. Each transition validates the current phase
## and acts as a no-op otherwise so phases cannot be skipped or repeated.
class Race:
	## Active stage of the biathlon race.
	enum Phase {
		## Skiing one of the main course loops.
		LOOP,
		## Stopped on the firing mat shooting a five-shot bout.
		SHOOT,
		## Skiing penalty laps owed from missed targets.
		PENALTY,
		## Crossed the finish line at the end of the final loop.
		FINISHED,
	}

	## World-space centre of the firing mat on the terrain.
	var mat := Vector3.ZERO
	## Horizontal unit vector from the firing mat toward the target bank.
	var lane := Vector3.FORWARD
	## Target bank associated with this race's range.
	var bank: Bank
	## Rider heart-rate simulation for this race.
	var heart := Heart.new()
	## Rifle aim-sway simulation for this race.
	var sway: Sway
	## Main ski loop Course from mat to mat.
	var loop
	## Single penalty lap Course from mat to mat.
	var lap
	## Current race phase.
	var phase := Phase.LOOP
	## Zero-based index of the current ski loop.
	var loop_i := 0
	## Zero-based index of the active or upcoming shooting bout.
	var bout := 0
	## Number of shots fired in the current bout.
	var shots := 0
	## Completed bout summaries: Array of {stance, hits, misses}.
	var results: Array = []
	## Penalty laps owed after the most recent bout.
	var penalty_laps := 0
	## Penalty laps completed so far for the current penalty phase.
	var penalty_done := 0
	## Cumulative penalty laps incurred across all bouts.
	var penalty_total := 0
	## Cumulative rider falls recorded across the entire race.
	var falls := 0
	## Distance in metres from the mat centre where the rider stopped for the latest bout.
	var stopped_m := 0.0
	var _terrain: Node

	## Builds the range geometry, target bank, and ski courses from event dictionary e.
	func _init(e: Dictionary, terrain: Node, seed_value: int) -> void:
		_terrain = terrain
		sway = Sway.new(seed_value)
		mat = _ground(e.mat)
		var t: Vector3 = _ground(e.target)
		lane = Vector3(t.x - mat.x, 0.0, t.z - mat.z).normalized()
		var center := mat + lane * DISTANCE_M + Vector3.UP * TARGET_Y_M
		bank = Bank.new(center, -lane)
		loop = line(e.name, e.loop)
		lap = line("Penalty loop", e.penalty)

	## Returns the active shooting stance ("prone" or "standing"), or "" when not in Phase.SHOOT.
	func stance() -> String:
		return BOUTS[bout] if phase == Phase.SHOOT else ""

	## Returns true when the rider is on the final ski loop.
	func last_loop() -> bool:
		return loop_i == LOOPS - 1

	## Begins a shooting bout after stopping off_m metres from the mat centre.
	## Valid only during Phase.LOOP while bouts remain. Returns true if the bout started.
	func start_bout(off_m := 0.0) -> bool:
		if phase != Phase.LOOP or bout >= BOUTS.size():
			return false
		stopped_m = off_m
		phase = Phase.SHOOT
		shots = 0
		bank.reset()
		sway.let_breathe()  # Any held breath or gasp from an earlier bout has cleared.
		return true

	## Returns the world-space muzzle origin for the active shooting stance.
	func muzzle() -> Vector3:
		return mat + Vector3.UP * EYE_Y_M[stance()]

	## Fires one shot toward bank coordinates aim plus current sway offset.
	## Returns the hit target index (0 to 4), or -1 on a miss or outside an active bout.
	func fire(aim: Vector2) -> int:
		if phase != Phase.SHOOT or shots >= SHOTS:
			return -1
		shots += 1
		var hit: Variant = bank.cross(muzzle(), bank.world(aim + sway.offset))
		return -1 if hit == null else bank.score(hit, stance())

	## Returns true when in Phase.SHOOT and all SHOTS have been fired.
	func bout_over() -> bool:
		return phase == Phase.SHOOT and shots >= SHOTS

	## Concludes a finished bout, records results, and transitions to PENALTY or LOOP.
	## Returns the number of penalty laps owed, or -1 if the bout is not yet over.
	func end_bout() -> int:
		if not bout_over():
			return -1
		var missed := bank.standing()
		results.append({"stance": stance(), "hits": SHOTS - missed, "misses": missed})
		penalty_laps = missed
		penalty_done = 0
		penalty_total += missed
		bout += 1
		loop_i += 1
		phase = Phase.PENALTY if missed > 0 else Phase.LOOP
		return missed

	## Updates penalty_done from arc length s along penalty_course().
	## Counts each lap 3 m short of the mat to match course finish tolerance.
	func lap_at(s: float) -> void:
		if phase == Phase.PENALTY:
			penalty_done = mini(floori((s + 3.0) / lap.length), penalty_laps)

	## Transitions from Phase.PENALTY to Phase.LOOP after all owed penalty laps are completed.
	func next_loop() -> void:
		if phase == Phase.PENALTY:
			phase = Phase.LOOP

	## Marks the race finished after crossing the line on the final loop.
	func finish() -> void:
		if phase == Phase.LOOP and last_loop():
			phase = Phase.FINISHED

	## Increments the fall counter while the race is active.
	## Tracked independently so rider checkpoint resets cannot erase earlier falls.
	func fell() -> void:
		if phase != Phase.FINISHED:
			falls += 1

	## Formats the race fall count for the results screen.
	func falls_line() -> String:
		return "no falls" if falls == 0 else "%d fall%s" % [falls, "" if falls == 1 else "s"]

	## Concatenates lap penalty_laps times into a single continuous Course.
	func penalty_course():
		var c = Course.new()
		c.name = "Penalty loop"
		c.kind = "event"
		for n in penalty_laps:
			for i in range(0 if n == 0 else 1, lap.points.size()):
				c.points.append(lap.points[i])
		c._measure()
		return c

	func _ground(xz: Array) -> Vector3:
		var p := Vector3(xz[0], 0.0, xz[1])
		if _terrain:
			p.y = _terrain.data.get_height(p)
		return p

	## Builds a terrain-hugging Course from 2D [x, z] waypoints, subdivided to at most LINE_STEP_M.
	func line(title: String, xz: Array):
		var c = Course.new()
		c.name = title
		c.kind = "event"
		for i in xz.size() - 1:
			var a := Vector2(xz[i][0], xz[i][1])
			var b := Vector2(xz[i + 1][0], xz[i + 1][1])
			var n := maxi(ceili(a.distance_to(b) / LINE_STEP_M), 1)
			for k in n:
				var q := a.lerp(b, float(k) / n)
				c.points.append(_ground([q.x, q.y]) + Vector3.UP * Course.LINE_OVER_M)
		c.points.append(_ground(xz[-1]) + Vector3.UP * Course.LINE_OVER_M)
		c._measure()
		return c


## Automated shooter controller for autopilot biathlon runs and scripted tests.
## With a boolean plan (one entry per shot), aims at the next standing plate and
## waits for sway to settle inside the hit circle, or aims below the plates for
## a planned miss. Without a plan, fires on target centre every CADENCE_S with
## breath held.
class AutoShooter:
	## Delay in seconds before firing the first shot of a bout.
	const FIRST_S := 3.0
	## Interval in seconds between shots (five shots in roughly 27.9 s, Laaksonen et al.).
	const CADENCE_S := 5.6
	## Fraction of the hit radius sway must fall within before firing a scripted hit.
	const ON_TARGET := 0.7
	## Optional array of booleans scripting hit (true) or miss (false) for each shot.
	var plan: Array = []
	## Current 2D bank-plane aim point in metres.
	var aim := Vector2.ZERO
	var _wait := FIRST_S

	## Creates an AutoShooter with an optional scripted hit/miss plan.
	func _init(shots: Array = []) -> void:
		plan = shots

	## Steps the shooter by delta seconds and returns {aim, hold, fire} controls for this frame.
	func drive(r: Race, delta: float) -> Dictionary:
		_wait -= delta
		var want_hit: bool = plan[r.shots] if r.shots < plan.size() else true
		aim = r.bank.target_center(maxi(r.bank.down.find(false), 0)) if want_hit else Vector2(0.0, -3.0 * PLATE_DIAMETER_M)
		var fire := false
		if plan.is_empty():
			fire = _wait <= 0.0
		elif _wait <= 0.0:
			var radius: float = HIT_DIAMETER_M[r.stance()] / 2.0
			fire = not want_hit or r.sway.offset.length() <= ON_TARGET * radius
		if fire:
			_wait = CADENCE_S
		return {"aim": aim, "hold": true, "fire": fire}


## Builds a 1.1 m biathlon rifle mesh (stock, receiver, and barrel) pointing along -Z.
static func make_rifle() -> Node3D:
	var rifle := Node3D.new()
	rifle.name = "Rifle"
	var wood := _paint(Color(0.32, 0.2, 0.11))
	var steel := _paint(Color(0.12, 0.12, 0.14))
	_part(rifle, _box(Vector3(0.05, 0.1, 0.62)), wood, Vector3(0.0, 0.0, 0.2))
	_part(rifle, _box(Vector3(0.04, 0.03, 0.24)), steel, Vector3(0.0, 0.05, -0.08))
	var barrel := CylinderMesh.new()
	barrel.top_radius = 0.009
	barrel.bottom_radius = 0.011
	barrel.height = 0.62
	_part(rifle, barrel, steel, Vector3(0.0, 0.035, -0.3), Vector3(PI / 2.0, 0.0, 0.0))
	return rifle


## Positions rifle slung diagonally on the skier's back in the spine joint's local space (+Z is back).
static func sling(rifle: Node3D) -> void:
	rifle.top_level = false
	rifle.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2.0).rotated(Vector3.BACK, 0.45), Vector3(0.0, 0.30, 0.14))


## Detaches rifle to top-level world space and positions it shouldered down the firing lane for race r.
static func shoulder(rifle: Node3D, r: Race) -> void:
	var eye := r.muzzle() + Vector3.DOWN * 0.08
	var side := r.bank.right * 0.08
	rifle.top_level = true  # Keeps the rifle aimed while the rider figure crouches.
	rifle.global_transform = Transform3D(Basis.looking_at(r.lane, Vector3.UP), eye + side + r.lane * 0.25)


## Builds the non-colliding shooting range node for race r.
## Includes the firing mat, white target backboard, five black plates with grey prone inner
## circles, and white flip-up covers named Cover0 through Cover4.
static func build_range(r: Race) -> Node3D:
	var range_node := Node3D.new()
	range_node.name = "BiathlonRange"
	var mat := _part(range_node, _box(Vector3(2.0, 0.04, 1.5)), _paint(Color(0.1, 0.3, 0.16)), r.mat + Vector3.UP * 0.02)
	mat.name = "Mat"
	mat.basis = Basis.looking_at(r.lane, Vector3.UP)
	var bank := Node3D.new()
	bank.name = "Bank"
	bank.position = r.bank.center
	bank.basis = Basis.looking_at(r.lane, Vector3.UP)  # -Z faces downrange, +X faces shooter's right.
	range_node.add_child(bank)
	var white := _paint(Color(0.95, 0.95, 0.93))
	_part(bank, _box(Vector3(2.0, 1.4, 0.05)), white, Vector3(0.0, -0.2, -0.04))
	var black := _paint(Color(0.03, 0.03, 0.03))
	var grey := _paint(Color(0.32, 0.32, 0.32))
	for i in SHOTS:
		var at := Vector3((i - 2) * TARGET_SPACING_M, 0.0, 0.0)
		_disc(bank, PLATE_DIAMETER_M, black, at)
		_disc(bank, HIT_DIAMETER_M.prone, grey, at + Vector3(0.0, 0.0, 0.003))
		var cover := _disc(bank, PLATE_DIAMETER_M + 0.004, white, at + Vector3(0.0, 0.0, 0.006))
		cover.name = "Cover%d" % i
		cover.visible = false
	return range_node


## Updates the range target cover visibility to match bank.down.
static func show_targets(range_node: Node3D, bank: Bank) -> void:
	var b := range_node.get_node("Bank")
	for i in SHOTS:
		b.get_node("Cover%d" % i).visible = bank.down[i]


static func _disc(parent: Node3D, diameter: float, mat: Material, pos: Vector3) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = diameter / 2.0
	c.bottom_radius = diameter / 2.0
	c.height = 0.004
	c.radial_segments = 32
	return _part(parent, c, mat, pos, Vector3(PI / 2.0, 0.0, 0.0))


static func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.rotation = rot
	parent.add_child(m)
	return m


static func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func _paint(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	return m
