extends RefCounted
## Rivals (task X1): autopilot riders on racing lines, faster than the plain autopilot's limits (6 m/s²
## and 26 m/s), who remember being knocked down.
##
## A racing line keeps the course's order but not its middle: it bends away from the centre line,
## inside what the ground and the walls leave free, to take its turns wider. Lines reads the corridor
## off the map (_Reader.corridor()) and finds the line inside it that bends least (_bend_least()): each
## point moves to where it cancels the bend of its neighbours, clamped to the corridor, coarse to fine.
## A line is an ordinary course (course.gd), so the autopilot rides it, with limits of its own and a plan
## read off a table (Bot). Each rival takes `line` of the way from the centre line to that line, and rides
## `side` m to one side of it where there's room, so that four riders don't ride one path.
##
## A rival you knock down holds a grudge (touch(); Events.Career keeps them), as in SSX Tricky. In later
## races it holds a turn GRUDGE_A harder and lets the speed run GRUDGE_V further per knock, and it comes
## for you: within HUNT_M it steers at you instead of its line, and a touch from it knocks you down.
## Other rivals pass through you as they always have.

const Autopilot = preload("res://scripts/autopilot.gd")
const Course = preload("res://scripts/course.gd")
const Rider = preload("res://scripts/rider.gd")
const Survival = preload("res://scripts/survival.gd")

const LINE_STEP_M := 4.0    # m between a racing line's corridor readings
const OFF_STEP_M := 0.75    # m between the readings out across the corridor
const OFF_MAX_M := 6.0      # m a line may leave the centre line, either side
const CLEAR_M := 2.0        # m a line keeps from whatever ends the corridor
const STEP_MAX_M := 0.3     # m of height between readings across that ends the corridor (a curb is less)
const CROSS_MAX := 0.36     # the most the snow may rise or fall per m out from the centre line (20°)
const LINE_OVER_M := 1.0    # m course points sit over the snow
const LOOK_UP_M := 2.5      # m over the centre line's snow a reading looks down from, under any roof
const SWEEPS := 80          # sweeps of the bend's relaxation at each scale
const PIN_M := 24.0         # m after water, and before the finish, that it holds the centre line
const WATER_PIN_M := 130.0  # m before water it holds it: a skim wants all the speed there is, and a lip read off to one side brakes it
const SAG_M := 0.25         # m a line's height may be off the snow between its points
const SWEEP_R_M := 0.85     # m either side of a line it keeps clear: the 0.3 m body and how far it strays
const SWEEP_UP_M := 1.15    # m over the snow the sphere goes along it, just clear of the snow
const CHORD_POINTS := 3     # points ahead (12 m) the autopilot's aim takes it across the inside of a turn ...
const CHORD_R_M := 0.45     # ... with its body this wide
const LANE_M := 2.5         # m between riders at the start, where there's room
const LANE_CLEAR_M := 0.6   # m a lane keeps from a wall

const LIP_MIN_MS := 8.0     # m/s, the slowest a rival plans to come off a lip: crawling over one drops it down the face (README)

const GRUDGE_MAX := 3       # knocks it remembers
const GRUDGE_A := 0.65      # m/s² per knock
const GRUDGE_V := 0.65      # m/s per knock
const HUNT_M := 12.0        # m within which a rival with a grudge steers at you ...
const HUNT_OFF_M := 3.5     # ... if you are this close to its line
const TOUCH_M := 0.8        # m apart in plan that two riders touch: the 0.3 m bodies and their arms
const TOUCH_Y_M := 1.5      # m apart in height that they can still touch
const KNOCK_MS := 2.0       # m/s closing that makes a touch a knock; less is a brush
const KNOCK_AGAIN_S := 3.0  # s before the same two can knock again


## The rivals in events.json, by id: {id, name, a_lat, v_cap, line, side, kind}.
static func roster(data: Dictionary) -> Dictionary:
	var out := {}
	for r in data.get("rivals", []):
		out[r.id] = r
	return out


## The limits a rival rides at, with that many knocks held against you.
static func limits(rival: Dictionary, grudge: int) -> Dictionary:
	var g := clampi(grudge, 0, GRUDGE_MAX)
	return {"a_lat": float(rival.a_lat) + GRUDGE_A * g, "v_cap": float(rival.v_cap) + GRUDGE_V * g}


## What a touch between rider `me` and `other` comes to: "other" if me knocks other down, "me" if other
## knocks me down, "" if neither. Two riders touch within TOUCH_M; of the two the one going into the other
## faster does the knocking, and it takes KNOCK_MS closing. A rival with no grudge passes through.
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
	var mine: float = me.velocity.dot(n)  # + towards other
	var its: float = -other.velocity.dot(n)  # + towards me
	if mine + its < KNOCK_MS:
		return ""
	if mine >= its:
		return "other"
	return "me" if grudge > 0 else ""


## Down, on a rail or on a wall, a rider neither knocks nor is knocked (Rider.mode()). One that has sunk without
## falling still can, as it always could: it is in the water for a moment before the ride puts it back.
static func _out_of_touch(r) -> bool:
	return r.mode() in [Rider.Mode.DOWN, Rider.Mode.GRIND, Rider.Mode.WALL]


## The push of a knock between two riders of one mass, with no bounce: each changes by half the closing
## speed along the line between them. Added to the rider going towards the other, taken off the other.
static func knock_push(me, other) -> Vector3:
	var d: Vector3 = other.global_position - me.global_position
	d.y = 0.0
	var n := d.normalized()
	return n * (me.velocity - other.velocity).dot(n) * 0.5


## A course's racing lines. Read once and kept: the corridor, the line that bends least, and each rival's
## line and the snow under it.
class Lines:
	var course
	var scene: Node
	var space: PhysicsDirectSpaceState3D
	var base := PackedVector3Array()
	var right := PackedVector3Array()
	var floor_y := PackedFloat32Array()
	var left_lim := PackedFloat32Array()
	var right_lim := PackedFloat32Array()
	var bent := PackedFloat32Array()
	var step := LINE_STEP_M
	var _reader
	var _lines := {}
	var _snow := {}
	var _along := {}        # line key -> the arc length on that line of each of base's points
	var _plain_lip := PackedFloat32Array()  # the plain autopilot's lips on the centre line

	## exclude: bodies the readings look through (a cross's ground, whose heights the terrain gives them).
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
			floor_y[i] = base[i].y - LINE_OVER_M
		var trunks := _trunks_along(scene.get_node_or_null("TreeCollision"))
		for i in n:
			if not _pinned(i * step):
				left_lim[i] = _trunk_limit(trunks, i, -1.0, _reader.corridor(base[i], right[i], floor_y[i], -1.0))
				right_lim[i] = _trunk_limit(trunks, i, 1.0, _reader.corridor(base[i], right[i], floor_y[i], 1.0))
		bent = _bend_least()
		for round_i in 6:  # what lies between the corridor's readings: pull the line in off anything in its way
			var blocked: Array = _reader.blocked(base, right, bent, floor_y)
			if blocked.is_empty():
				break
			for i in blocked:
				for k in range(maxi(i - 2, 0), mini(i + 3, n)):
					left_lim[k] = minf(left_lim[k], maxf(-bent[k] - 1.0, 0.0))
					right_lim[k] = minf(right_lim[k], maxf(bent[k] - 1.0, 0.0))
			bent = _bend_least()

	## The bodies the readings from here on look through: the ground strip of the start reading them. A strip is laid
	## for each start and freed at the event's end, while the lines are kept from one start to the next.
	func look_through(exclude: Array[RID]) -> void:
		_reader.look_through(exclude)

	## The line `mix` of the way from the centre line to the one that bends least, moved `side` m (+ right)
	## where the corridor has room. Kept, so riders on one line share it.
	func line(mix: float, side := 0.0):
		var key := "%.2f %.2f" % [mix, side]
		if _lines.has(key):
			return _lines[key]
		var n := base.size()
		var off := PackedFloat32Array()
		off.resize(n)
		for i in n:
			off[i] = clampf(bent[i] * mix + side, -left_lim[i], right_lim[i])
		for pass_i in 3:  # the side's clamp makes kinks where the corridor narrows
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
		var at := PackedInt32Array()  # the index on the line of each of the centre's points
		var pts := PackedVector3Array()
		var prev := Vector3.ZERO
		for i in n:
			if i > 0 and off[i] == 0.0 and off[i - 1] == 0.0:  # on the centre line: its own points, none of them chords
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
			var p := Vector3(q.x, (h if not is_nan(h) else floor_y[i]) + LINE_OVER_M, q.z)
			if i > 0:  # where the snow bends between two readings (a kicker, a deck's edge), read it closer
				for f in [0.25, 0.5, 0.75]:
					var m: Vector3 = prev.lerp(p, f)
					var hm: float = _reader.height(m, lerpf(floor_y[i - 1], floor_y[i], f))
					if not is_nan(hm) and absf(hm + LINE_OVER_M - m.y) > SAG_M:
						pts.append(Vector3(m.x, hm + LINE_OVER_M, m.z))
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

	## What a line's riders share, read once: the snow under its points and the speeds it comes off them at (the
	## first bot's own _read_snow()), and what its plan reads from each metre. Then the bot's plan from them.
	func prepare(bot, r, mix: float, side: float) -> void:
		var key := "%.2f %.2f" % [mix, side]
		if not _snow.has(key):
			bot._read_snow(r)
			_plain_run_in(bot, r, _along[key])
			_snow[key] = [bot._snow, bot._lip, bot.read_steps()]
		var kept: Array = _snow[key]
		bot._snow = kept[0]
		bot._lip = kept[1]
		bot.plan(kept[2], r.profile)

	## On the run-in to water a line is the centre line, and takes the plain autopilot's reading of its lips: read
	## every 0.5 m from another start, the same snow gives other speeds (12.5 m/s for 16.2 at Colman Pool's), and a
	## skim that brakes for them sinks.
	func _plain_run_in(bot, r, along: PackedFloat32Array) -> void:
		if course.skim.is_empty():
			return
		if _plain_lip.is_empty():
			var plain = Autopilot.new(course)
			plain.through = bot.through
			plain._read_snow(r)
			_plain_lip = plain._lip
		for w in course.skim:
			var t := maxf(w[0] - WATER_PIN_M, 0.0)
			while t < w[1]:
				var i := clampi(int(t / step), 0, along.size() - 2)
				var at: float = lerpf(along[i], along[i + 1], t / step - i)
				var m := clampi(int(at), 0, bot._lip.size() - 1)
				bot._lip[m] = _plain_lip[clampi(int(t), 0, _plain_lip.size() - 1)]
				t += 1.0

	## Offsets (m, + right) for n riders side by side at the start: LANE_M apart where the start has room for
	## them, closer where it hasn't, and all off the walls.
	func lanes(n: int) -> Array:
		var t := minf(3.0, course.length)
		var p: Vector3 = course.point_at(t)
		var r: Vector3 = course.direction_at(t).cross(Vector3.UP)
		var y: float = p.y - LINE_OVER_M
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

	## Whether arc length t holds the centre line: the ends, and the run-in to water and the water itself.
	func _pinned(t: float) -> bool:
		if t < PIN_M * 0.5 or t > course.length - PIN_M:
			return true
		for w in course.skim:
			if t > w[0] - WATER_PIN_M and t < w[1] + PIN_M:
				return true
		return false

	## The offset (m, + right) of each point that bends the line least, inside the limits: Gauss-Seidel on
	## the sum of squared second differences, coarse to fine.
	func _bend_least() -> PackedFloat32Array:
		var n := base.size()
		var off := PackedFloat32Array()
		off.resize(n)
		var stride := 8
		while stride >= 1:
			_relax(off, stride)
			if stride > 1:  # carry the coarse points' offsets to the points between them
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
				want.y = 0.0  # plan only: heights have their say in the snow, not in the line's bend
				off[i] = clampf(want.dot(right[i]), -left_lim[i], right_lim[i])

	## The trunks within reach of the line, by point: they stand as colliders only round the rider, and a line
	## is drawn once, for all of it. {index: [Vector3(x, z, radius)]}, for every point that has one close.
	func _trunks_along(trees: Node) -> Dictionary:
		var out := {}
		if trees == null or not trees.has_method("trunks_near"):
			return out
		var reach := OFF_MAX_M + CLEAR_M + 2.0
		for i in base.size():
			out[i] = trees.trunks_near(Vector2(base[i].x, base[i].z), reach)
		return out

	## limit (m out on side way, -1 left or +1 right) cut for the trunks beside point i.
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


## An autopilot with its own line and limits. With a grudge it comes for `target`, the rider. Its speed plan is
## read off a table made once (plan()), since a heat's or a qualification's riders would each spend most of a
## physics step on Autopilot.allowed()'s look ahead, 160 m of it every frame. The rules are that function's, step for
## step: what braking takes off on the way, each turn at a_lat, each lip's speed; the table carries them back from
## the finish, for every metre. A rival takes no lip below LIP_MIN_MS. On the run-in to water it rides the plain
## autopilot's own plan, which is known to get there fast enough to skim.
class Bot extends "res://scripts/autopilot.gd":
	const PLAIN_A := 6.0  # m/s², Autopilot's a_lat
	var grudge := 0
	var target: Node3D = null
	var hunting := false  # steering at the target this frame
	var _plan := PackedFloat32Array()      # m/s allowed from each metre along the line ...
	var _plan_skim := PackedFloat32Array() # ... and on a skim's run-in, where only the lips and the brake count

	## What this line's plan reads from each metre on: [turn (rad over the 10 m ahead), pitch (sine, + down, over
	## the PLAN_STEP ahead), lip (m/s, the least of the PLAN_STEP ahead)].
	func read_steps() -> Array:
		var n: int = int(course.length) + 1
		var turns := PackedFloat32Array()
		var pitches := PackedFloat32Array()
		var lips := PackedFloat32Array()
		turns.resize(n)
		pitches.resize(n)
		lips.resize(n)
		for m in n:
			var u := float(m)
			lips[m] = INF
			if u > course.length - PLAN_STEP:
				continue
			pitches[m] = _drop(u, u + PLAN_STEP)
			turns[m] = acos(clampf(course.direction_at(u).dot(course.direction_at(u + 10.0)), -1.0, 1.0))
			for k in range(m, mini(m + int(PLAN_STEP), _lip.size())):
				lips[m] = minf(lips[m], _lip[k])
		return [turns, pitches, lips]

	## The table of speeds for these limits, from the finish back.
	func plan(steps: Array, plank: Resource) -> void:
		var turns: PackedFloat32Array = steps[0]
		var pitches: PackedFloat32Array = steps[1]
		var lips: PackedFloat32Array = steps[2]
		var n := turns.size()
		var step := int(PLAN_STEP)
		_plan.resize(n)
		_plan_skim.resize(n)
		var slowest: float = plank.skate_max * plank.skate_max
		for m in range(n - 1, -1, -1):
			var u := float(m)
			var v: float = _plan[m + step] if m + step < n else v_cap
			var skim: float = _plan_skim[m + step] if m + step < n else 1000.0
			if u <= course.length - PLAN_STEP:
				var cos_t := sqrt(maxf(1.0 - pitches[m] * pitches[m], 0.0))
				var decel: float = Rider.G * ((plank.mu_brake + plank.mu_glide) * cos_t - pitches[m])
				var run_in := _on_run_in(u)
				v = sqrt(maxf(v * v + 2.0 * decel * PLAN_STEP, slowest))
				skim = sqrt(maxf(skim * skim + 2.0 * decel * PLAN_STEP, slowest))
				if turns[m] > 1e-3:
					v = minf(v, sqrt(minf(PLAIN_A if run_in else a_lat, plank.edge_hold * Rider.G * cos_t) * 10.0 / turns[m]))
				var lip: float = lips[m] if run_in else maxf(lips[m], LIP_MIN_MS)
				v = minf(v, lip)
				skim = minf(skim, lip)
			_plan[m] = minf(v, v_cap)
			_plan_skim[m] = skim

	func _on_run_in(u: float) -> bool:
		for w in course.skim:
			if u > w[0] - WATER_PIN_M and u < w[1]:
				return true
		return false

	func allowed(t: float, turns := true) -> float:
		if _plan.is_empty():
			return super.allowed(t, turns)
		var m := clampi(int(t), 0, _plan.size() - 1)
		return _plan[m] if turns else _plan_skim[m]

	func drive(r, delta: float) -> void:
		super.drive(r, delta)
		hunting = false
		# It hunts riding the snow, at a target that isn't down (Rider.mode()). Not on the frame it sinks either, when the
		# physics clears its steer anyway; a bot is never on skins or a web.
		if grudge <= 0 or target == null or target.mode() == Rider.Mode.DOWN or r.mode() != Rider.Mode.SNOW:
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
		r.steer = clampf(-r.heading.signed_angle_to(to.normalized(), Vector3.UP) * 2.5, -1.0, 1.0)


## Reads what lies beside a line: the snow's height, and the rays that end its corridor.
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
		var ball := SphereShape3D.new()
		ball.radius = SWEEP_R_M
		sweep = PhysicsShapeQueryParameters3D.new()
		sweep.shape = ball
		sweep.collision_mask = 1
		sweep.exclude = exclude
		var body := SphereShape3D.new()
		body.radius = CHORD_R_M
		chord = PhysicsShapeQueryParameters3D.new()
		chord.shape = body
		chord.collision_mask = 1
		chord.exclude = exclude

	func look_through(exclude: Array[RID]) -> void:
		ray.exclude = exclude
		sweep.exclude = exclude
		chord.exclude = exclude

	## The height of what a rider would ride on at q, looking down from LOOK_UP_M over y; NAN on water or
	## where there is nothing.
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

	## Whether anything stands in a level walk from a to b at knee and chest height.
	func wall_between(a: Vector3, ya: float, b: Vector3, yb: float) -> bool:
		ray.collision_mask = 1
		for up in [0.45, 1.2]:
			ray.from = Vector3(a.x, ya + up, a.z)
			ray.to = Vector3(b.x, yb + up, b.z)
			if not space.intersect_ray(ray).is_empty():
				return true
		return false

	## How far out on side way (-1 left, +1 right) of b (a course point, 1 m over the snow at height y) a
	## rider can go before a wall, a step, a slope or water.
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

	## The most a line may leave b on side way: free_out() less CLEAR_M.
	func corridor(b: Vector3, right: Vector3, y: float, way: float) -> float:
		return clampf(free_out(b, right, y, way) - CLEAR_M, 0.0, OFF_MAX_M)

	## Whether a ball of query q round the body's middle meets anything on its way from a to b.
	func swept_into(q: PhysicsShapeQueryParameters3D, a: Vector3, ya: float, b: Vector3, yb: float) -> bool:
		var from := Vector3(a.x, ya + SWEEP_UP_M, a.z)
		q.transform = Transform3D(Basis.IDENTITY, from)
		q.motion = Vector3(b.x, yb + SWEEP_UP_M, b.z) - from
		var free := space.cast_motion(q)
		return not free.is_empty() and free[1] < 1.0

	## The indices of the line's points off the centre line whose way on meets something: a post the corridor's
	## readings stepped over or a wall the line runs close to, a building on the inside of a turn that the
	## autopilot's aim cuts across (it looks 12 m ahead at 20 m/s, so it rides the chord, not the line), or a rise
	## a rider can't ride. The centre line is the plain autopilot's, which is known to ride.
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
				out.append(mini(i, n - 1))
		return out
