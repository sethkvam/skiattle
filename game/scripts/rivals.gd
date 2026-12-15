extends RefCounted
## Rival racing lines, bot controllers, grudge mechanics, and rider-to-rider knocks.
##
## Rivals are autopilot riders following optimized racing lines faster than the
## base autopilot's speed and lateral-acceleration limits (Autopilot.A_LAT and
## Autopilot.V_CAP).
##
## Racing lines preserve course order while bending laterally within the clear
## snow corridor around obstacles and walls to widen turns. Lines samples the
## navigable corridor across the map and solves for a minimum-curvature path via
## coarse-to-fine Gauss-Seidel relaxation. Each rival interpolates between the
## centre line and the minimum-curvature line by its `line` factor and offsets
## laterally by `side` metres where space permits so riders spread across the track.
##
## Knocking down a rival increments its persistent grudge count in Events.Career.
## In future races, each grudge point raises its lateral grip and speed cap
## (GRUDGE_A, GRUDGE_V). After HUNT_GRACE_S it steers toward the player within
## HUNT_M to knock them down on impact. Rivals with zero grudge pass harmlessly through.

const Autopilot = preload("res://scripts/autopilot.gd")
const Course = preload("res://scripts/course.gd")
const Rider = preload("res://scripts/rider.gd")
const Survival = preload("res://scripts/survival.gd")

## Longitudinal spacing in metres between racing-line corridor samples.
const LINE_STEP_M := 4.0
## Lateral step size in metres when probing corridor clearance across the slope.
const OFF_STEP_M := 0.75
## Maximum lateral offset in metres a racing line may deviate from the centre line.
const OFF_MAX_M := 6.0
## Minimum clearance margin in metres kept from corridor boundaries and tree trunks.
const CLEAR_M := 2.0
## Maximum vertical step in metres between adjacent lateral probes before ending the corridor.
const STEP_MAX_M := 0.3
## Maximum cross-slope grade (rise per metre, ~20 degrees) allowed within the corridor.
const CROSS_MAX := 0.36
## Vertical height in metres above the centre-line snow from which surface probes cast down.
const LOOK_UP_M := 2.5
## Number of Gauss-Seidel curvature relaxation sweeps executed at each multigrid stride.
const SWEEPS := 80
## Distance in metres after water and before the finish where racing lines pin to the centre line.
const PIN_M := 24.0
## Distance in metres before water skims where racing lines pin to the centre line for full entry speed.
const WATER_PIN_M := 130.0
## Maximum vertical sag in metres allowed between sampled racing-line points before subdividing.
const SAG_M := 0.25
## Sphere sweep radius in metres used to verify clearance along each racing-line segment.
const SWEEP_R_M := 0.85
## Height in metres above the snow at which clearance spheres are swept.
const SWEEP_UP_M := 1.15
## Number of line steps ahead checked for corner-cutting chord collisions (~12 m).
const CHORD_POINTS := 3
## Sphere sweep radius in metres used for corner-cutting chord checks.
const CHORD_R_M := 0.45
## Target lateral spacing in metres between riders lined up at a race start.
const LANE_M := 2.5
## Minimum lateral clearance in metres from walls when placing start lanes.
const LANE_CLEAR_M := 0.6

## Minimum planned speed in m/s a rival will carry off a non-water-run-in lip.
const LIP_MIN_MS := 8.0

## Maximum number of knockdowns a rival accumulates toward grudge bonuses.
const GRUDGE_MAX := 3
## Additional lateral acceleration limit in m/s^2 gained per grudge point.
const GRUDGE_A := 0.65
## Additional top speed cap in m/s gained per grudge point.
const GRUDGE_V := 0.65
## Seconds after the gun to follow the racing line before hunting (README, Knocks and grudges).
const HUNT_GRACE_S := 2.0
## Maximum distance in metres at which a rival with a grudge steers toward the player.
const HUNT_M := 12.0
## Maximum lateral distance in metres the player may be from the rival's line to trigger hunting.
const HUNT_OFF_M := 3.5
## Plan-view contact distance in metres at which two riders collide.
const TOUCH_M := 0.8
## Maximum vertical separation in metres at which two riders can collide or hunt.
const TOUCH_Y_M := 1.5
## Minimum closing speed in m/s required for a rider contact to count as a knockdown.
const KNOCK_MS := 2.0
## Cooldown in seconds before the same pair of riders can knock each other again.
const KNOCK_AGAIN_S := 3.0


## Indexes the rivals array from parsed events.json data by rival ID.
## Each entry contains {id, name, a_lat, v_cap, line, side, kind}.
static func roster(data: Dictionary) -> Dictionary:
	var out := {}
	for r in data.get("rivals", []):
		out[r.id] = r
	return out


## Computes a rival's effective {a_lat, v_cap} limits with grudge knocks applied (clamped to GRUDGE_MAX).
static func limits(rival: Dictionary, grudge: int) -> Dictionary:
	var g := clampi(grudge, 0, GRUDGE_MAX)
	return {"a_lat": float(rival.a_lat) + GRUDGE_A * g, "v_cap": float(rival.v_cap) + GRUDGE_V * g}


## Evaluates physical contact between player rider me and rival other with grudge count.
## Returns "other" if me knocks other down, "me" if other knocks me down (requires grudge > 0),
## or "" if out of range, out of touch mode, or below KNOCK_MS closing speed.
static func touch(me, other, grudge: int) -> String:
	if _out_of_touch(me) or _out_of_touch(other):
		return ""
	var d: Vector3 = other.global_position - me.global_position
	if absf(d.y) > TOUCH_Y_M:
		return ""
	d.y = 0.0
	if d.length() > TOUCH_M or d.length() < 0.001:
		return ""
	var n := d.normalized()
	var mine: float = me.velocity.dot(n)
	var its: float = -other.velocity.dot(n)
	if mine + its < KNOCK_MS:
		return ""
	if mine >= its:
		return "other"
	return "me" if grudge > 0 else ""


# Riders who are down, grinding, or wall-riding cannot knock or be knocked.
static func _out_of_touch(r) -> bool:
	return r.mode() in [Rider.Mode.DOWN, Rider.Mode.GRIND, Rider.Mode.WALL]


## Computes the inelastic equal-mass impulse velocity vector for a knock between me and other.
## Add to the struck rider and subtract from the striking rider.
static func knock_push(me, other) -> Vector3:
	var d: Vector3 = other.global_position - me.global_position
	d.y = 0.0
	var n := d.normalized()
	return n * (me.velocity - other.velocity).dot(n) * 0.5


## Precomputes and caches a course's navigable corridor, minimum-curvature racing line,
## per-rival offset lines, and shared autopilot snow and lip speed readings.
class Lines:
	## Base Course whose corridor and racing lines are computed.
	var course
	## Map root node containing Terrain3D, TreeCollision, and water metadata.
	var scene: Node
	## Physics space state used for surface, wall, and obstacle clearance queries.
	var space: PhysicsDirectSpaceState3D
	## Uniformly spaced sample points along the base course centre line.
	var base := PackedVector3Array()
	## Horizontal unit right vectors at each sample point along base.
	var right := PackedVector3Array()
	## Snow surface elevations beneath each point in base.
	var floor_y := PackedFloat32Array()
	## Maximum safe lateral distance in metres to the left of each base sample.
	var left_lim := PackedFloat32Array()
	## Maximum safe lateral distance in metres to the right of each base sample.
	var right_lim := PackedFloat32Array()
	## Lateral offsets (+ right, in metres) of the solved minimum-curvature line.
	var bent := PackedFloat32Array()
	## Actual longitudinal spacing in metres between adjacent samples in base.
	var step := LINE_STEP_M
	var _reader
	var _lines := {}
	var _snow := {}
	var _along := {}      # Line cache key -> arc length on that line for each base sample.
	var _plain_lip := {}  # Cached base-course lip speed tables keyed by rider tuck drag.

	## Samples corridor limits and solves the minimum-curvature racing line for course c.
	## Pass exclude RIDs (such as EventGround strips) for bodies that probes should ignore.
	func _init(c, map_root: Node, physics: PhysicsDirectSpaceState3D, exclude: Array[RID] = []) -> void:
		course = c
		scene = map_root
		space = physics
		_reader = _Reader.new(scene.get_node_or_null("Terrain3D"), space, exclude, Survival.sound_y(scene))
		var n := maxi(int(c.length / LINE_STEP_M), 2) + 1
		step = c.length / (n - 1)
		base.resize(n)
		right.resize(n)
		floor_y.resize(n)
		left_lim.resize(n)
		right_lim.resize(n)
		for i in n:
			var t := i * step
			base[i] = c.point_at(t)
			right[i] = c.direction_at(t).cross(Vector3.UP)
			floor_y[i] = base[i].y - Course.LINE_OVER_M
		var trunks := _trunks_along(scene.get_node_or_null("TreeCollision"))
		for i in n:
			if not _pinned(i * step):
				left_lim[i] = _trunk_limit(trunks, i, -1.0, _reader.corridor(base[i], right[i], floor_y[i], -1.0))
				right_lim[i] = _trunk_limit(trunks, i, 1.0, _reader.corridor(base[i], right[i], floor_y[i], 1.0))
		bent = _bend_least()
		for round_i in 6:  # Pull the line back from any obstacle missed between lateral probes.
			var blocked: Array = _reader.blocked(base, right, bent, floor_y)
			if blocked.is_empty():
				break
			for i in blocked:
				for k in range(maxi(i - 2, 0), mini(i + 3, n)):
					left_lim[k] = minf(left_lim[k], maxf(-bent[k] - 1.0, 0.0))
					right_lim[k] = minf(right_lim[k], maxf(bent[k] - 1.0, 0.0))
			bent = _bend_least()

	## Updates the physics exclusion list (e.g. a newly spawned EventGround strip) for future queries.
	func look_through(exclude: Array[RID]) -> void:
		_reader.look_through(exclude)

	## Returns a cached Course blended mix of the way toward the minimum-curvature line and
	## shifted side metres (+ right) within corridor limits.
	func line(mix: float, side := 0.0):
		var key := "%.2f %.2f" % [mix, side]
		if _lines.has(key):
			return _lines[key]
		var n := base.size()
		var off := PackedFloat32Array()
		off.resize(n)
		for i in n:
			off[i] = clampf(bent[i] * mix + side, -left_lim[i], right_lim[i])
		for pass_i in 3:  # Smooth kinks introduced where the lateral clamp narrows.
			var before := off.duplicate()
			for i in range(1, n - 1):
				off[i] = clampf((before[i - 1] + 2.0 * before[i] + before[i + 1]) / 4.0, -left_lim[i], right_lim[i])
		for round_i in 6:
			var blocked: Array = _reader.blocked(base, right, off, floor_y)
			if blocked.is_empty():
				break
			for i in blocked:
				for k in range(maxi(i - 2, 0), mini(i + 3, n)):
					off[k] = 0.0 if absf(off[k]) < 0.2 else off[k] * 0.5
		var l = Course.new()
		l.name = course.name
		l.kind = course.kind
		l.rating = course.rating
		var at := PackedInt32Array()  # Point index in l corresponding to each base sample.
		var pts := PackedVector3Array()
		var prev := Vector3.ZERO
		for i in n:
			if i > 0 and off[i] == 0.0 and off[i - 1] == 0.0:  # Preserve exact centre-line points without chording.
				for k in range(course._segment((i - 1) * step) + 1, course.points.size()):
					if course.s[k] >= i * step:
						break
					if course.s[k] > (i - 1) * step:
						pts.append(course.points[k])
				at.append(pts.size())
				pts.append(base[i])
				prev = base[i]
				continue
			var q: Vector3 = base[i] + right[i] * off[i]
			var h: float = _reader.height(q, floor_y[i])
			var p := Vector3(q.x, (h if not is_nan(h) else floor_y[i]) + Course.LINE_OVER_M, q.z)
			if i > 0:  # Subdivide wherever terrain curves sharply between adjacent 4 m samples.
				for f in [0.25, 0.5, 0.75]:
					var m: Vector3 = prev.lerp(p, f)
					var hm: float = _reader.height(m, lerpf(floor_y[i - 1], floor_y[i], f))
					if not is_nan(hm) and absf(hm + Course.LINE_OVER_M - m.y) > SAG_M:
						pts.append(Vector3(m.x, hm + Course.LINE_OVER_M, m.z))
			at.append(pts.size())
			pts.append(p)
			prev = p
		l.points = pts
		l._measure()
		for w in course.skim:
			l.skim.append([l.s[at[clampi(int(w[0] / step), 0, n - 1)]], l.s[at[clampi(int(w[1] / step), 0, n - 1)]]])
		var along := PackedFloat32Array()
		for i in n:
			along.append(l.s[at[i]])
		_along[key] = along
		_lines[key] = l
		return l

	## Populates bot's snow elevation, lip speed, and precomputed speed-plan tables for line (mix, side).
	## Caches snow and lip scans by line and rider aerodynamic drag so multiple bots share one scan.
	func prepare(bot, r, mix: float, side: float) -> void:
		var key := "%.2f %.2f" % [mix, side]
		var read := "%s %s" % [key, _drag(r)]
		if not _snow.has(read):
			bot._read_snow(r)
			_plain_run_in(bot, r, _along[key])
			_snow[read] = [bot._snow, bot._lip, bot.read_steps()]
		var kept: Array = _snow[read]
		bot._snow = kept[0]
		bot._lip = kept[1]
		bot.plan(kept[2], r.profile)

	# Copies base-course lip speeds onto water run-ins so sample-phase shifts never cause unnecessary braking.
	func _plain_run_in(bot, r, along: PackedFloat32Array) -> void:
		if course.skim.is_empty():
			return
		var drag := _drag(r)
		if not _plain_lip.has(drag):
			var plain = Autopilot.new(course)
			plain.through = bot.through
			plain._read_snow(r)
			_plain_lip[drag] = plain._lip
		var plain_lip: PackedFloat32Array = _plain_lip[drag]
		for w in course.skim:
			var t := maxf(w[0] - WATER_PIN_M, 0.0)
			while t < w[1]:
				var i := clampi(int(t / step), 0, along.size() - 2)
				var at: float = lerpf(along[i], along[i + 1], t / step - i)
				var m := clampi(int(at), 0, bot._lip.size() - 1)
				bot._lip[m] = plain_lip[clampi(int(t), 0, plain_lip.size() - 1)]
				t += 1.0

	static func _drag(r) -> String:
		return "%.3f" % r.profile.cda_tuck

	## Computes lateral start-grid offsets (+ right, in metres) for n riders spaced up to LANE_M
	## apart while staying at least LANE_CLEAR_M clear of walls on both sides.
	func lanes(n: int) -> Array:
		var t := minf(3.0, course.length)
		var p: Vector3 = course.point_at(t)
		var r: Vector3 = course.direction_at(t).cross(Vector3.UP)
		var y: float = p.y - Course.LINE_OVER_M
		var left: float = _reader.free_out(p, r, y, -1.0)
		var right_free: float = _reader.free_out(p, r, y, 1.0)
		var span := maxf(left + right_free - 2.0 * LANE_CLEAR_M, 0.0)
		var gap := minf(LANE_M, span / maxf(n - 1, 1))
		var half := gap * (n - 1) / 2.0
		var mid := clampf(0.0, -left + LANE_CLEAR_M + half, maxf(right_free - LANE_CLEAR_M - half, -left + LANE_CLEAR_M + half))
		var out := []
		for i in n:
			out.append(mid + (i - (n - 1) / 2.0) * gap)
		return out

	func _pinned(t: float) -> bool:
		if t < PIN_M * 0.5 or t > course.length - PIN_M:
			return true
		for w in course.skim:
			if t > w[0] - WATER_PIN_M and t < w[1] + PIN_M:
				return true
		return false

	# Solves minimum-curvature lateral offsets via coarse-to-fine Gauss-Seidel relaxation.
	func _bend_least() -> PackedFloat32Array:
		var n := base.size()
		var off := PackedFloat32Array()
		off.resize(n)
		var stride := 8
		while stride >= 1:
			_relax(off, stride)
			if stride > 1:
				for i in range(0, n - stride, stride):
					for k in range(1, stride):
						off[i + k] = clampf(lerpf(off[i], off[i + stride], float(k) / stride), -left_lim[i + k], right_lim[i + k])
			stride /= 2
		return off

	func _relax(off: PackedFloat32Array, stride: int) -> void:
		var last := (base.size() - 1) / stride * stride
		for sweep in SWEEPS:
			for i in range(stride, last, stride):
				var a := i - 2 * stride
				var e := i + 2 * stride
				var p1: Vector3 = base[i - stride] + right[i - stride] * off[i - stride]
				var p3: Vector3 = base[i + stride] + right[i + stride] * off[i + stride]
				var p0: Vector3 = base[a] + right[a] * off[a] if a >= 0 else p1
				var p4: Vector3 = base[e] + right[e] * off[e] if e <= last else p3
				var want: Vector3 = (p1 + p3) * (4.0 / 6.0) - (p0 + p4) * (1.0 / 6.0) - base[i]
				want.y = 0.0  # Minimize horizontal curvature only.
				off[i] = clampf(want.dot(right[i]), -left_lim[i], right_lim[i])

	func _trunks_along(trees: Node) -> Dictionary:
		var out := {}
		if trees == null or not trees.has_method("trunks_near"):
			return out
		var reach := OFF_MAX_M + CLEAR_M + 2.0
		for i in base.size():
			out[i] = trees.trunks_near(Vector2(base[i].x, base[i].z), reach)
		return out

	func _trunk_limit(trunks: Dictionary, i: int, way: float, limit: float) -> float:
		var along: Vector3 = right[i].cross(Vector3.UP)
		for t: Vector3 in trunks.get(i, []):
			var d := Vector3(t.x - base[i].x, 0.0, t.y - base[i].z)
			if absf(d.dot(along)) > LINE_STEP_M:
				continue
			var u := d.dot(right[i]) * way
			if u > 0.0:
				limit = minf(limit, maxf(u - t.z - CLEAR_M, 0.0))
		return limit


## Autopilot subclass for rival riders using precomputed speed tables and grudge hunting.
##
## Reads speed limits directly from Autopilot.plan()'s per-metre table rather than
## scanning 160 m ahead each frame, keeping multi-rider heats fast. Enforces a
## LIP_MIN_MS floor on non-water lips while preserving the base autopilot's A_LAT
## and lip plan on water run-ins so skims always carry enough speed.
class Bot extends "res://scripts/autopilot.gd":
	## Number of knockdowns this rival holds against target.
	var grudge := 0
	## Player rider node hunted when grudge > 0 and within HUNT_M, or null.
	var target: Node3D = null
	## True during frames in which this rival is actively steering to intercept target.
	var hunting := false
	# Each stage gets a new bot. A put-back resets the rider's clock, but leaves the bot in the race.
	var _grace_left := HUNT_GRACE_S

	func _plan_a(u: float) -> float:
		return A_LAT if _on_run_in(u) else a_lat

	func _plan_lip(u: float, lip: float) -> float:
		return lip if _on_run_in(u) else maxf(lip, LIP_MIN_MS)

	func _on_run_in(u: float) -> bool:
		for w in course.skim:
			if u > w[0] - WATER_PIN_M and u < w[1]:
				return true
		return false

	## Returns the precomputed speed limit at arc length t, falling back to super.allowed() if unplanned.
	func allowed(t: float, turns := true) -> float:
		if _plan.is_empty():
			return super.allowed(t, turns)
		var m := clampi(int(t), 0, _plan.size() - 1)
		return _plan[m] if turns else _plan_skim[m]

	## Runs autopilot steering and overrides steer to intercept target when holding a grudge.
	func drive(r, delta: float) -> void:
		super.drive(r, delta)
		hunting = false
		if _grace_left > 0.0:
			_grace_left -= delta
			return
		# Hunt only while upright on snow, not executing a step-hop, and when target is not down.
		if grudge <= 0 or target == null or target.mode() == Rider.Mode.DOWN or r.mode() != Rider.Mode.SNOW or _hop != 0:
			return
		var to: Vector3 = target.global_position - r.global_position
		if absf(to.y) > TOUCH_Y_M:
			return
		to.y = 0.0
		var d := to.length()
		if d > HUNT_M or d < 0.01 or to.dot(r.velocity) < 0.0:
			return
		if course.locate(target.global_position, s).dist > HUNT_OFF_M:
			return
		var q := PhysicsRayQueryParameters3D.create(r.global_position + Vector3.UP, target.global_position + Vector3.UP, 1, [r.get_rid()])
		if not r.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			return
		hunting = true
		r.steer = clampf(-r.heading.signed_angle_to(to.normalized(), Vector3.UP) * STEER_GAIN, -1.0, 1.0)


# Samples snow heights, wall obstructions, and swept body clearances beside a course line.
class _Reader:
	var terrain: Node
	var space: PhysicsDirectSpaceState3D
	var ray: PhysicsRayQueryParameters3D
	var sweep: PhysicsShapeQueryParameters3D
	var chord: PhysicsShapeQueryParameters3D
	var sound_y := -INF

	func _init(t: Node, s: PhysicsDirectSpaceState3D, exclude: Array[RID], level := -INF) -> void:
		terrain = t
		space = s
		sound_y = level
		ray = PhysicsRayQueryParameters3D.new()
		ray.exclude = exclude
		sweep = _sphere_query(SWEEP_R_M, exclude)
		chord = _sphere_query(CHORD_R_M, exclude)

	static func _sphere_query(radius: float, exclude: Array[RID]) -> PhysicsShapeQueryParameters3D:
		var ball := SphereShape3D.new()
		ball.radius = radius
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = ball
		q.collision_mask = 1
		q.exclude = exclude
		return q

	func look_through(exclude: Array[RID]) -> void:
		ray.exclude = exclude
		sweep.exclude = exclude
		chord.exclude = exclude

	# Returns rideable surface elevation at q looking down from y + LOOK_UP_M, or NAN over water/void.
	func height(q: Vector3, y: float) -> float:
		var h := NAN
		if terrain:
			var g: float = terrain.data.get_height(q)
			if not is_nan(g):
				h = g
		ray.from = Vector3(q.x, y + LOOK_UP_M, q.z)
		ray.to = Vector3(q.x, y - 40.0, q.z)
		ray.collision_mask = 1 | Rider.WATER_LAYER
		var hit := space.intersect_ray(ray)
		if not hit.is_empty():
			if hit.collider is CollisionObject3D and (hit.collider.collision_layer & Rider.WATER_LAYER) != 0:
				return h if Survival.CityWorld.sound_under(hit.position.y, h, sound_y) else NAN
			h = hit.position.y if is_nan(h) else maxf(h, hit.position.y)
		return h

	# Tests whether an obstacle blocks a horizontal path from a to b at knee and chest heights.
	func wall_between(a: Vector3, ya: float, b: Vector3, yb: float) -> bool:
		ray.collision_mask = 1
		for up in [0.45, 1.2]:
			ray.from = Vector3(a.x, ya + up, a.z)
			ray.to = Vector3(b.x, yb + up, b.z)
			if not space.intersect_ray(ray).is_empty():
				return true
		return false

	# Probes outward along side way (-1 left, +1 right) until hitting a wall, step, steep bank, or water.
	func free_out(b: Vector3, right: Vector3, y: float, way: float) -> float:
		var prev := Vector3(b.x, 0.0, b.z)
		var prev_h := y
		var free := 0.0
		var k := 1
		while k * OFF_STEP_M <= OFF_MAX_M + CLEAR_M:
			var out: float = k * OFF_STEP_M
			var q: Vector3 = b + right * way * out
			var h := height(q, y)
			if is_nan(h) or absf(h - prev_h) > STEP_MAX_M or absf(h - y) > 0.3 + CROSS_MAX * out:
				break
			if wall_between(prev, prev_h, q, h):
				break
			free = out
			prev = q
			prev_h = h
			k += 1
		return free

	func corridor(b: Vector3, right: Vector3, y: float, way: float) -> float:
		return clampf(free_out(b, right, y, way) - CLEAR_M, 0.0, OFF_MAX_M)

	func swept_into(q: PhysicsShapeQueryParameters3D, a: Vector3, ya: float, b: Vector3, yb: float) -> bool:
		var from := Vector3(a.x, ya + SWEEP_UP_M, a.z)
		q.transform = Transform3D(Basis.IDENTITY, from)
		q.motion = Vector3(b.x, yb + SWEEP_UP_M, b.z) - from
		var free := space.cast_motion(q)
		return not free.is_empty() and free[1] < 1.0

	# Returns indices of off-centre points whose segment or look-ahead chord hits an obstacle or steep rise.
	func blocked(base: PackedVector3Array, right: PackedVector3Array, off: PackedFloat32Array, y: PackedFloat32Array) -> Array:
		var n := base.size()
		var pts := PackedVector3Array()
		var hs := PackedFloat32Array()
		pts.resize(n)
		hs.resize(n)
		for i in n:
			pts[i] = base[i] + right[i] * off[i]
			hs[i] = height(pts[i], y[i])
		var out := []
		for i in range(1, n):
			if is_nan(hs[i]) or is_nan(hs[i - 1]) or (absf(off[i]) <= 0.01 and absf(off[i - 1]) <= 0.01):
				continue
			if swept_into(sweep, pts[i - 1], hs[i - 1], pts[i], hs[i]) or hs[i] - hs[i - 1] > 1.5:
				out.append(i)
				continue
			var ahead := mini(i - 1 + CHORD_POINTS, n - 1)
			if not is_nan(hs[ahead]) and swept_into(chord, pts[i - 1], hs[i - 1], pts[ahead], hs[ahead]):
				out.append(i)
		return out
