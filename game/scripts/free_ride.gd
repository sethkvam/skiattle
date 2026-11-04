extends RefCounted
## Free-ride (task R2): a map with no course. Start anywhere, ride anywhere, and leaving a line costs
## nothing. Falling off the map or sinking puts the rider back on the nearest street or piste. Riding
## into an event's gate starts the event, and the heart (scripts/biathlon.gd) rises with the effort.
##
## This holds what needs no game mode, as biathlon.gd and survival.gd do: Places is one map's streets,
## pistes, run starts, bus stops and event gates; Session is one ride on it; RandomPilot is the autopilot
## with no line to follow. ride.gd runs the mode and map_overlay.gd draws Places.

const Biathlon = preload("res://scripts/biathlon.gd")
const Survival = preload("res://scripts/survival.gd")

const STREETS_FILE := "res://streets.json"  # pipeline/free_ride_streets.py
const PISTE_STEP_M := 50.0   # m between the places on a run's line
const LINE_STEP_M := 40.0    # m between the points of a run's line on the map
const TRIES := 64            # the nearest places tried before giving up on finding one clear
const DOWNHILL_M := 8.0      # m out the ground is read for which way is down
const DOWNHILL_DROP_M := 0.2 # m less than this over DOWNHILL_M is flat, with no way down to face
const OFF_MAP_M := 30.0      # m under the ground that counts as off the map (ride.gd's survival uses the same)
const SUNK_S := 2.0          # s in the water before the rider is put back
const STOP_SAME_M := 1.0     # m between two buses' stops that makes them one stop (maps.gd)
const GATE_R_M := 8.0        # m from a gate's middle that counts as riding into it: its banner's 5 m and a margin
const GATE_Y_M := 8.0        # m over or under it
const REARM_M := 30.0        # m away from a gate before it can start its event again


## The plank a free-ride pushes on: a copy at its cross-country pace where it has one, so that nothing else
## that reads skate_max moves (the autopilot's plan, every run's baseline), or the plank itself where it hasn't.
static func cross_country(p: Resource) -> Resource:
	if p.xc_skate_max <= 0.0:
		return p
	var c: Resource = p.duplicate()
	c.skate_max = p.xc_skate_max
	return c


## One map's places, read once.
class Places:
	var world                    # Survival.CityWorld: the map's ground, water and roofs
	var key := ""                # the map: "seattle", "baker", ...
	var low_y := INF             # m, the lowest point of any run
	var marks: Array = []        # [{kind ("run", "stop" or "gate"), name, pos, dir, major, event}]: the overlay's
	var gates: Array = []        # the marks of kind "gate"
	var lines: Array = []        # [{major, xz (PackedVector2Array)}]: the runs' lines, for the overlay
	var streets := PackedVector2Array()  # what streets.json gives this map
	var _xz := PackedVector2Array()      # every place to put a rider back on: the streets, then the runs' lines
	var _dirs := PackedVector3Array()    # the way along the line, for the places on a run's line
	var sound_y := -INF

	## courses: the map's Course objects. events: events.json's list. stops: the Maps autoload's [[pos, route]].
	func _init(root: Node, terrain: Node, space: PhysicsDirectSpaceState3D, courses: Array, events: Array, stops: Array) -> void:
		key = String(root.get_meta("map_key", "seattle"))
		sound_y = Survival.sound_y(root)
		world = Survival.CityWorld.new(terrain, space, sound_y)
		if key == "seattle":
			_read_streets()
		_xz.append_array(streets)
		for c in courses:
			_add_run(c)
		_add_stops(stops)
		_add_gates(courses, events)

	func _read_streets() -> void:
		if not FileAccess.file_exists(STREETS_FILE):
			return
		var d = JSON.parse_string(FileAccess.get_file_as_string(STREETS_FILE))
		if not d is Dictionary:
			return
		var xz: Array = d.xz
		streets.resize(xz.size() / 2)
		for i in streets.size():
			streets[i] = Vector2(xz[2 * i], xz[2 * i + 1])

	func _add_run(c) -> void:
		var major: bool = c.kind == "hand-picked" or c.kind == "event"  # a ski area's 139 pistes can't all be named
		marks.append({"kind": "run", "name": c.name, "pos": c.point_at(0.0) + Vector3.DOWN,
				"dir": c.direction_at(3.0), "major": major})
		for p in c.points:
			low_y = minf(low_y, p.y)
		var u := 0.0
		while u < c.length:
			if c.water_ahead(u, 0.0) == INF:
				var p: Vector3 = c.point_at(u)
				_xz.append(Vector2(p.x, p.z))
				_dirs.append(c.direction_at(u + 3.0))
			u += PISTE_STEP_M
		var xz := PackedVector2Array()
		u = 0.0
		while u < c.length:
			var p: Vector3 = c.point_at(u)
			xz.append(Vector2(p.x, p.z))
			u += LINE_STEP_M
		var end: Vector3 = c.point_at(c.length)
		xz.append(Vector2(end.x, end.z))
		lines.append({"major": major, "xz": xz})

	## A stop two routes share is one mark, naming both. A stop no rider can reach, inside its building, is
	## marked at the nearest street or piste instead, where kerbs() says to board.
	func _add_stops(stops: Array) -> void:
		for s in stops:
			var title := String(s[1].title)
			var same: Variant = null
			for m in marks:
				if m.kind == "stop" and m.pos.distance_to(s[0]) < STOP_SAME_M:
					same = m
			if same:
				same.name += ", %s" % title
				same.routes.append(s[1])
			else:
				marks.append({"kind": "stop", "name": "Bus to %s" % title, "pos": s[0], "dir": Vector3.ZERO, "major": true, "routes": [s[1]]})
		for m in marks:
			if m.kind == "stop":
				var h: float = world.height(m.pos.x, m.pos.z)
				if is_nan(h) or world.spot(m.pos.x, h, m.pos.z) != 0:
					m.pos = nearest(m.pos).pos
					m.kerb = true

	## The stops marked away from their signs: [{pos, routes}].
	func kerbs() -> Array:
		return marks.filter(func(m): return m.get("kerb", false))

	## Where a rider rides into event e: its "ride_in" where the event's start can't be ridden into (up on
	## a built in-run, or shared with another event), else where the event names its start, else the start
	## of the stretch it rides.
	static func gate_of(e: Dictionary, c) -> Dictionary:
		var at: Array = e.get("ride_in", e.get("gate", e.get("mat", [])))
		if at.size() == 2:
			var q := Vector3(at[0], c.points[0].y, at[1])
			var along: Dictionary = c.locate(q)
			return {"pos": q, "dir": c.direction_at(along.s + 3.0)}
		var s: float = e.get("gate_s_m", e.get("s0_m", 0.0))
		return {"pos": c.point_at(s) + Vector3.DOWN, "dir": c.direction_at(s + 3.0)}  # course points sit 1 m over the snow

	## The gates of the events built on this map, on the ground where a rider can reach them.
	func _add_gates(courses: Array, events: Array) -> void:
		var by_name := {}
		for c in courses:
			by_name[c.name] = c
		for e in events:
			var c = by_name.get(e.get("course", ""), null)
			if e.venue != key or e.get("needs", "") != "" or c == null:
				continue
			if e.format == "race":  # a race starts at its run's own start, already a mark: no gate to ride into on every street
				continue
			var at: Dictionary = gate_of(e, c)
			var q: Vector3 = at.pos
			var h: float = world.height(q.x, q.z)
			if not is_nan(h):
				q.y = h
			var m := {"kind": "gate", "name": e.name, "pos": q, "dir": at.dir, "major": true, "event": e}
			marks.append(m)
			gates.append(m)

	## The nearest street or piste to pos, clear of water and roofs: {pos (on the ground), dir, kind, m}.
	func nearest(pos: Vector3, dir := Vector3.ZERO) -> Dictionary:
		var at := Vector2(pos.x, pos.z)
		var n := _xz.size()
		var d2 := PackedFloat32Array()
		d2.resize(n)
		for i in n:
			d2[i] = at.distance_squared_to(_xz[i])
		for t in TRIES:
			var i := -1
			var low := INF
			for k in n:
				if d2[k] < low:
					low = d2[k]
					i = k
			if i < 0:
				break
			d2[i] = INF
			var q := _xz[i]
			var h: float = world.height(q.x, q.y)
			if is_nan(h) or world.spot(q.x, h, q.y) != 0:
				continue
			var on_line := i >= streets.size()
			var way: Vector3 = _dirs[i - streets.size()] if on_line else downhill(q.x, q.y, dir)
			return {"pos": Vector3(q.x, h, q.y), "dir": way, "kind": "piste" if on_line and key != "seattle" else "street",
					"m": sqrt(low)}
		var start: Dictionary = marks[0]  # nothing clear so near: the first run's start, on a course on the snow
		return {"pos": start.pos, "dir": start.dir, "kind": "street" if key == "seattle" else "piste",
				"m": at.distance_to(Vector2(start.pos.x, start.pos.z))}

	## Where a start at (x, z) lands: there if it's clear ground, else the nearest street or piste.
	func drop_at(x: float, z: float, dir := Vector3.ZERO) -> Dictionary:
		var h: float = world.height(x, z)
		if not is_nan(h) and world.spot(x, h, z) == 0:
			return {"pos": Vector3(x, h, z), "dir": dir if dir != Vector3.ZERO else downhill(x, z), "kind": "ground", "m": 0.0}
		return nearest(Vector3(x, 0.0, z), dir)

	## The way down from (x, z) over the next few metres, or fallback where the ground is flat.
	func downhill(x: float, z: float, fallback := Vector3.ZERO) -> Vector3:
		var here: float = world.height(x, z)
		var best := DOWNHILL_DROP_M
		var way: Vector3 = fallback if fallback != Vector3.ZERO else Vector3.FORWARD
		for i in 8:
			var d := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 8.0)
			var h: float = world.height(x + d.x * DOWNHILL_M, z + d.z * DOWNHILL_M)
			if not is_nan(h) and here - h > best:
				best = here - h
				way = d
		return way

	## How far pos is from the nearest place on any run's line, m.
	func off_lines_m(pos: Vector3) -> float:
		var at := Vector2(pos.x, pos.z)
		var low := INF
		for i in range(streets.size(), _xz.size()):
			low = minf(low, at.distance_squared_to(_xz[i]))
		return sqrt(low)


## One ride.
class Session:
	var places
	var heart = Biathlon.Heart.new()
	var t := 0.0                 # s ridden
	var ridden_m := 0.0          # m over the ground
	var resets: Array = []       # [{t, why, from, to, kind, m}]
	var _sunk_s := 0.0
	var _armed := {}             # a gate's name -> whether riding into it starts its event

	func _init(p) -> void:
		places = p

	## Each frame of the ride, whatever it is doing.
	func tick(delta: float, r) -> void:
		t += delta
		heart.update(delta, r.effort() if r.has_method("effort") else Biathlon.effort(r))  # a walker knows its own
		ridden_m += Vector2(r.velocity.x, r.velocity.z).length() * delta

	## Why the rider must be put back now: "off the map", "sunk", or "" as long as it isn't. Leaving a line
	## is no reason. Call each frame the rider is moving.
	func why_back(r, delta: float) -> String:
		var p: Vector3 = r.global_position
		var h: float = places.world.height(p.x, p.z)
		if p.y < (places.low_y if is_nan(h) else h) - OFF_MAP_M:
			return "off the map"
		if r.sunk or p.y < places.sound_y - 1.0:  # the Sound's collider stops short of West Seattle (Survival.sound_y)
			_sunk_s += delta
			return "sunk" if _sunk_s > SUNK_S else ""
		_sunk_s = 0.0
		return ""

	func sinking() -> bool:
		return _sunk_s > 0.0

	## Where the rider goes back to, kept with the reason.
	func back(why: String, from: Vector3, dir: Vector3) -> Dictionary:
		var d: Dictionary = places.nearest(from, dir)
		resets.append({"t": t, "why": why, "from": from, "to": d.pos, "kind": d.kind, "m": d.m})
		_sunk_s = 0.0
		return d

	## The gates around pos stop counting until the rider has left them: one it starts on, or rode out of.
	func settle(pos: Vector3) -> void:
		for g in places.gates:
			_armed[g.name] = _gate_m(g, pos) > REARM_M

	## The gate the rider at pos has just ridden into, or {}. A gate left REARM_M behind counts again.
	func gate_entered(pos: Vector3) -> Dictionary:
		for g in places.gates:
			var m := _gate_m(g, pos)
			if _armed.get(g.name, true):
				if m <= GATE_R_M and absf(pos.y - g.pos.y) <= GATE_Y_M:
					_armed[g.name] = false
					return g
			elif m > REARM_M:
				_armed[g.name] = true
		return {}

	func _gate_m(g: Dictionary, pos: Vector3) -> float:
		return Vector2(pos.x - g.pos.x, pos.z - g.pos.z).length()


## The autopilot with no line to follow: it holds a random way for some seconds, then takes another within a
## quarter turn of it, so that it gets somewhere rather than turning on the spot as a random steer does. It
## pushes when slow and tucks when not, brakes over TOP_MS, and when stuck it jumps and turns back the way it
## came. Seeded, so a test repeats.
class RandomPilot:
	const TOP_MS := 14.0     # m/s it brakes over: a fast skier's pace in a city, a game value
	const HOLD_MIN_S := 3.0  # s it holds one way, at least ...
	const HOLD_MAX_S := 12.0 # ... and at most
	const STUCK_MS := 0.6    # m/s under which it counts as stuck, as the autopilot does
	const STUCK_S := 1.0     # s stuck before it holds a jump ...
	const JUMP_S := 0.5      # ... for this long, then lets go
	var s := 0.0             # as Autopilot's, for ride.gd: there's no line to reach along
	var _rng := RandomNumberGenerator.new()
	var _way := Vector3.ZERO
	var _hold := 0.0
	var _stuck := 0.0

	func _init(seed_value: int) -> void:
		_rng.seed = seed_value

	func drive(r, delta: float) -> void:
		var spd: float = r.velocity.length()
		var was_stuck := _stuck > STUCK_S
		_stuck = _stuck + delta if spd < STUCK_MS else 0.0
		_hold -= delta
		if _way == Vector3.ZERO:
			_way = r.heading
		if _stuck > STUCK_S and not was_stuck:
			_turn(-r.heading)
		elif _hold <= 0.0:
			_turn(_way)
		# In the air it keeps its skis on the way it flies, to land on them, as the autopilot does.
		var want: Vector3 = _way if r.on_snow else Vector3(r.velocity.x, 0.0, r.velocity.z)
		r.steer = clampf(-r.heading.signed_angle_to(want.normalized(), Vector3.UP) * 2.5, -1.0, 1.0) if want.length() > 0.01 else 0.0
		r.brake = spd > TOP_MS and not r.on_water
		r.tuck = not r.brake
		r.jump = _stuck > STUCK_S and _stuck < STUCK_S + JUMP_S
		r.wall_ride = false

	func _turn(from: Vector3) -> void:
		_way = from.rotated(Vector3.UP, _rng.randf_range(-PI / 2.0, PI / 2.0))
		_hold = _rng.randf_range(HOLD_MIN_S, HOLD_MAX_S)
