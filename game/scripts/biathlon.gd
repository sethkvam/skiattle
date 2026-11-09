extends RefCounted
## Biathlon (task B1): ski a loop, stop on the mat, shoot five targets at 50 m, ski a penalty loop per
## target left standing. ride.gd rides it as an event (events.json, format "biathlon"); this file
## holds what needs no game mode: the targets, the heart, the sway, the race's order, the shooters and
## the range and rifle models. It reads the rider and never writes to its physics.
##
## The format is the IBU sprint's: three loops, prone after the first and standing after the second,
## five shots each (IBU Event and Competition Rules 2026, 1.4; biathlonworld.com, Competition Formats).
## The range: 50 m to the targets (3.4.2.1), a 2 by 1.5 m mat (3.4.3.2), target centres 0.8 to 1 m
## over the ramp (3.4.4.3), shooting north (3.4.1). Hit circles of 45 mm prone and 115 mm standing
## (biathlonworld.com, Rules Overview). A penalty loop of 150 m, +/- 5 m, an oval on level ground
## within 60 m of the range (3.3.11), once per target left standing.

const Course = preload("res://scripts/course.gd")

const SHOTS := 5
const LOOPS := 3
const BOUTS := ["prone", "standing"]  # after the first loop and after the second
const DISTANCE_M := 50.0
const HIT_DIAMETER_M := {"prone": 0.045, "standing": 0.115}
const PLATE_DIAMETER_M := 0.115  # the black plate is one size; prone counts only its middle
const TARGET_SPACING_M := 0.33   # between centres: a game value, as the rules' Annex A was not read
const TARGET_Y_M := 0.9          # centre over the mat (3.4.4.3: 0.8 to 1 m)
const EYE_Y_M := {"prone": 0.35, "standing": 1.55}
const COURSE_Y_M := 1.0          # course points sit 1 m over the snow
const LINE_STEP_M := 4.0         # m between a line's points, each set on the terrain

## The heart. HR_REST and HR_MAX are round values for a fit skier, not measurements. Biathletes reach
## the firing line at 85-87 % of maximum and fall to 61-73 % there (Hoffmann and Street 1992, Int J
## Sports Med 13(5)), in about 27.9 s of shooting (the top 10 men at the 2017 World Championships,
## Laaksonen et al. 2018, J Sport Health Sci 7(4)). An exponential fall towards HR_REST from 86 % to
## the 67 % between them in 27.9 s has a time constant of 72.9 s. TAU_UP_S is a game value.
const HR_REST := 50.0
const HR_MAX := 190.0
const TAU_DOWN_S := 72.9
const TAU_UP_S := 30.0
const HR_LOAD := 171.0           # 90 % of maximum, skiing (Laaksonen et al.): the sway's full load

## What the rider is doing, as a share of the way from HR_REST to HR_MAX. Skating on the flat holds
## about 85 % of maximum, what Hoffmann and Street's biathletes arrive at; game values otherwise.
const SKATE_EFFORT := 0.8
const CLIMB_EFFORT := 0.45       # at CLIMB_REF_MS of height gained
const CLIMB_REF_MS := 0.6
const SPEED_EFFORT := 0.1        # at SPEED_REF_MS, gliding
const SPEED_REF_MS := 25.0

## The sway: how far the aim wanders (rms on each axis, m at the target) at rest, held still with no
## breath held, and how much of that again it gains at HR_LOAD. Physical load adds up to 50 % standing
## and has minimal effect prone (Laaksonen et al.); prone's 25 % is a game value, so that the heart can
## be felt there too. SWAY_M is set so a shot fired blind on the centre, breath held at 67 % of maximum
## heart rate, hits about 9 times in 10 (tools/test_biathlon.gd prints the table), under the over 95 %
## of championship medalists (Laaksonen et al.), so that waiting for the sight picture pays.
const SWAY_M := {"prone": 0.0185, "standing": 0.04}
const SWAY_GAIN := {"prone": 0.25, "standing": 0.5}
const HOLD_STEADY := 0.5         # what holding the breath leaves of the sway ...
const HOLD_MAX_S := 6.0          # ... for this long, game values
const GASP_S := 2.0              # then this long with no hold ...
const GASP_SWAY := 1.5           # ... at this much of the sway
const STEADY_RATE := 3.0         # 1/s the sway eases to its new size


## How hard the rider is working now (0 to 1), read from it: skating, climbing and speed. On the rider's
## own terms: tuck pushes up to the profile's skate_max (rider.gd).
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


class Heart:
	var bpm := 70.0  # at the start line, ready to go

	func update(delta: float, work: float) -> void:
		var want: float = lerpf(HR_REST, HR_MAX, clampf(work, 0.0, 1.0))
		bpm = want + (bpm - want) * exp(-delta / (TAU_UP_S if want > bpm else TAU_DOWN_S))


## The aim's wander: three sines on each axis, slow ones of the body and one at the pulse, scaled so
## their rms on an axis is the amplitude. Seeded, so a test repeats.
class Sway:
	const WEIGHTS := [0.995, 0.711, 0.711]  # rms 1 over the three
	const HZ := [0.31, 0.83]
	var phase := PackedFloat32Array()
	var size := 0.0        # m, the rms it is easing to
	var hold_s := 0.0      # s of breath held
	var gasp_s := 0.0      # s left out of breath
	var offset := Vector2.ZERO

	func _init(seed_value: int) -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		for i in 6:
			phase.append(rng.randf() * TAU)

	## A new bout: the breath let go and no gasp left, and the size read afresh for its stance at the first advance.
	func let_breathe() -> void:
		hold_s = 0.0
		gasp_s = 0.0
		size = 0.0

	## The rms at this heart rate in this stance, breath not held.
	static func amplitude(bpm: float, stance: String) -> float:
		var work := clampf((bpm - HR_REST) / (HR_LOAD - HR_REST), 0.0, 1.25)
		return SWAY_M[stance] * (1.0 + SWAY_GAIN[stance] * work)

	## Advance by delta; holding is whether the breath is being held. Holding lasts HOLD_MAX_S, then the
	## rider gasps for GASP_S, unsteady and unable to hold. Letting go early costs nothing.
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


## The five targets, in a plane square to the lane: scored by where a shot crosses it. p is metres from
## the bank's centre, right and up, seen from the mat.
class Bank:
	var center := Vector3.ZERO
	var right := Vector3.RIGHT
	var normal := Vector3.BACK  # towards the mat
	var down := [false, false, false, false, false]

	func _init(c: Vector3, towards_mat: Vector3) -> void:
		center = c
		normal = towards_mat.normalized()
		right = Vector3.UP.cross(normal).normalized()

	func reset() -> void:
		down = [false, false, false, false, false]

	func target_center(i: int) -> Vector2:
		return Vector2((i - 2) * TARGET_SPACING_M, 0.0)

	func world(p: Vector2) -> Vector3:
		return center + right * p.x + Vector3.UP * p.y

	## Where the line from a through b crosses the plane; a shot never goes backwards.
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

	## The target a shot at p takes down in this stance, or -1. A target already down counts for
	## nothing: the shot is spent and another target is left standing.
	func score(p: Vector2, stance: String) -> int:
		for i in down.size():
			if not down[i] and p.distance_to(target_center(i)) <= HIT_DIAMETER_M[stance] / 2.0:
				down[i] = true
				return i
		return -1

	func standing() -> int:
		return down.count(false)


## The race's order: loop, bout, penalties, loop, bout, penalties, loop, finish. Its steps are its own: start_bout() on
## the mat, fire() for each shot, end_bout(), lap_at() round the laps owed, next_loop() and finish(). ride.gd calls them
## and writes none of its fields; each step takes the race on only from the phase it follows, and is a no-op from any
## other, so the order can't be skipped or run twice.
class Race:
	enum Phase {LOOP, SHOOT, PENALTY, FINISHED}
	var event: Dictionary
	var mat := Vector3.ZERO
	var lane := Vector3.FORWARD   # horizontal, from the mat to the targets
	var bank: Bank
	var heart := Heart.new()
	var sway: Sway
	var loop                      # Course, mat to mat
	var lap                       # Course: one penalty lap, mat to mat
	var phase := Phase.LOOP
	var loop_i := 0               # the loop being skied, from 0
	var bout := 0                 # the bout being shot or next, from 0
	var shots := 0                # fired this bout
	var results: Array = []       # per bout: {stance, hits, misses}
	var penalty_laps := 0         # owed after the last bout
	var penalty_done := 0         # laps of them finished
	var penalty_total := 0
	var falls := 0                # every fall in the race, each as it happens (fell())
	var stopped_m := 0.0          # how far from the mat's middle the rider last stopped
	var _terrain: Node

	func _init(e: Dictionary, terrain: Node, seed_value: int) -> void:
		event = e
		_terrain = terrain
		sway = Sway.new(seed_value)
		mat = _ground(e.mat)
		var t: Vector3 = _ground(e.target)
		lane = Vector3(t.x - mat.x, 0.0, t.z - mat.z).normalized()
		var center := mat + lane * DISTANCE_M + Vector3.UP * TARGET_Y_M
		bank = Bank.new(center, -lane)
		loop = line(e.name, e.loop)
		lap = line("Penalty loop", e.penalty)

	## The stance of the bout on the mat. Off the mat there is none: after the second bout, bout names no bout at all.
	func stance() -> String:
		return BOUTS[bout] if phase == Phase.SHOOT else ""

	func last_loop() -> bool:
		return loop_i == LOOPS - 1

	## Stopped on the mat, off_m from its middle: the bout begins, with the targets up and the breath let go. Only at a
	## loop's end with a bout left to shoot; returns whether it began.
	func start_bout(off_m := 0.0) -> bool:
		if phase != Phase.LOOP or bout >= BOUTS.size():
			return false
		stopped_m = off_m
		phase = Phase.SHOOT
		shots = 0
		bank.reset()
		sway.let_breathe()  # a bout's held breath, or its gasp, is over by the next mat
		return true

	func muzzle() -> Vector3:
		return mat + Vector3.UP * EYE_Y_M[stance()]

	## Fires down the line through the aim, breath and sway included. Returns the target hit or -1. On the mat, five a bout.
	func fire(aim: Vector2) -> int:
		if phase != Phase.SHOOT or shots >= SHOTS:
			return -1
		shots += 1
		var hit: Variant = bank.cross(muzzle(), bank.world(aim + sway.offset))
		return -1 if hit == null else bank.score(hit, stance())

	func bout_over() -> bool:
		return phase == Phase.SHOOT and shots >= SHOTS

	## The bout's five shots fired: each target left standing is a penalty lap, skied before the next loop. Returns the laps,
	## or -1 for a bout not over, which stays on the mat.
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

	## s m round the laps owed (penalty_course()): the laps done, each counted 3 m short of the mat, as a line's end is.
	func lap_at(s: float) -> void:
		if phase == Phase.PENALTY:
			penalty_done = mini(floori((s + 3.0) / lap.length), penalty_laps)

	## The laps owed skied: on to the next loop.
	func next_loop() -> void:
		if phase == Phase.PENALTY:
			phase = Phase.LOOP

	## Over the line at the end of the last loop.
	func finish() -> void:
		if phase == Phase.LOOP and last_loop():
			phase = Phase.FINISHED

	## A fall, counted as it happens: putting the rider back (R, or onto the lap) clears the rider's own list of them.
	func fell() -> void:
		if phase != Phase.FINISHED:
			falls += 1

	## The falls as the result says them.
	func falls_line() -> String:
		return "no falls" if falls == 0 else "%d fall%s" % [falls, "" if falls == 1 else "s"]

	## The laps owed as one line, mat to mat and round again.
	func penalty_course():
		var c = Course.new()
		c.name = "Penalty loop"
		c.kind = "event"
		for n in penalty_laps:
			for i in lap.points.size():
				if n == 0 or i > 0:
					c.points.append(lap.points[i])
		c._measure()
		return c

	func _ground(xz: Array) -> Vector3:
		var p := Vector3(xz[0], 0.0, xz[1])
		if _terrain:
			p.y = _terrain.data.get_height(p)
		return p

	## A course on the snow through the [x, z] points, with a point at least every LINE_STEP_M.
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
				c.points.append(_ground([q.x, q.y]) + Vector3.UP * COURSE_Y_M)
		c.points.append(_ground(xz[-1]) + Vector3.UP * COURSE_Y_M)
		c._measure()
		return c


## Shoots for the autopilot. With a script (one bool per shot: hit or miss) it aims on the next target
## and waits until the sway brings the sight onto it, or for a miss aims under the bank. With none it
## fires on the centre every CADENCE_S with its breath held and takes what the sway gives it.
class AutoShooter:
	const FIRST_S := 3.0
	const CADENCE_S := 5.6   # five shots in about the 27.9 s of Laaksonen et al.
	const ON_TARGET := 0.7   # of the hit radius, for a scripted hit
	var plan: Array = []
	var aim := Vector2.ZERO
	var _wait := FIRST_S

	func _init(shots: Array = []) -> void:
		plan = shots

	## Returns {aim, hold, fire} for this frame.
	func drive(r: Race, delta: float) -> Dictionary:
		_wait -= delta
		var want_hit: bool = plan[r.shots] if r.shots < plan.size() else true
		var i := r.bank.down.find(false)
		var goal: Vector2 = r.bank.target_center(maxi(i, 0))
		if not want_hit:
			goal = Vector2(0.0, -3.0 * PLATE_DIAMETER_M)  # on the board under the plates
		aim = goal
		var fire := false
		if plan.is_empty():
			fire = _wait <= 0.0
		elif _wait <= 0.0:
			var radius: float = HIT_DIAMETER_M[r.stance()] / 2.0
			fire = not want_hit or r.sway.offset.length() <= ON_TARGET * radius
		if fire:
			_wait = CADENCE_S
		return {"aim": aim, "hold": true, "fire": fire}


## The rifle: stock, barrel and sight, its muzzle along -z, 1.1 m long.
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


## On the skier's back, muzzle up across the shoulders; the transform is in the figure's spine, whose +z
## is the back.
static func sling(rifle: Node3D) -> void:
	rifle.top_level = false
	rifle.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2.0).rotated(Vector3.BACK, 0.45), Vector3(0.0, 0.30, 0.14))


## Off the back and in the shoulder, from eye height down the lane.
static func shoulder(rifle: Node3D, r: Race) -> void:
	var eye := r.muzzle() + Vector3.DOWN * 0.08
	var side := r.bank.right * 0.08
	rifle.top_level = true  # the body goes down round it
	rifle.global_transform = Transform3D(Basis.looking_at(r.lane, Vector3.UP), eye + side + r.lane * 0.25)


## The range at race r: the mat, the white board and its five black plates, each with a white cover
## shown once it is down (Cover0 ...), and prone's hit circle grey on each plate. None of it collides.
static func build_range(r: Race) -> Node3D:
	var range_node := Node3D.new()
	range_node.name = "BiathlonRange"
	var mat := MeshInstance3D.new()
	mat.name = "Mat"
	mat.mesh = _box(Vector3(2.0, 0.04, 1.5))
	mat.material_override = _paint(Color(0.1, 0.3, 0.16))
	mat.position = r.mat + Vector3.UP * 0.02
	mat.basis = Basis.looking_at(r.lane, Vector3.UP)
	range_node.add_child(mat)
	var bank := Node3D.new()
	bank.name = "Bank"
	bank.position = r.bank.center
	bank.basis = Basis.looking_at(r.lane, Vector3.UP)  # its -z runs on from the mat, its +x to the right
	range_node.add_child(bank)
	var white := _paint(Color(0.95, 0.95, 0.93))
	_part(bank, _box(Vector3(2.0, 1.4, 0.05)), white, Vector3(0.0, -0.2, -0.04))
	var black := _paint(Color(0.03, 0.03, 0.03))
	var grey := _paint(Color(0.32, 0.32, 0.32))
	for i in SHOTS:
		var at := Vector3((i - 2) * TARGET_SPACING_M, 0.0, 0.0)
		_disc(bank, PLATE_DIAMETER_M, black, at + Vector3(0.0, 0.0, 0.0))
		_disc(bank, HIT_DIAMETER_M.prone, grey, at + Vector3(0.0, 0.0, 0.003))
		var cover := _disc(bank, PLATE_DIAMETER_M + 0.004, white, at + Vector3(0.0, 0.0, 0.006))
		cover.name = "Cover%d" % i
		cover.visible = false
	return range_node


## Shows each target down or standing as bank says.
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
