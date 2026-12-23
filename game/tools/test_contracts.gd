# Contract tests between the rider and the models of it (task I9), headless, on made-up ground, once on each rider
# profile (riders/ski.tres, snowboard.tres, snowskate.tres; the splitboard only if its riding numbers part from the
# board's, which test_rider_physics.gd checks they don't):
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_contracts.gd
# The autopilot (autopilot.gd), the rivals' table (rivals.gd's Bot, made by Autopilot.plan()) and the pipeline's line
# planning (pipeline/r40_runs.py, 51_runs.py) each carry a model of what the rider can do, typed apart from rider.gd and
# the profiles. Each claim is ridden where the model makes it, with the rider's own physics, and printed with its margin:
# how far the rider is on the right side of it, negative where it doesn't hold.
#   1. lip: off a built kicker, a rollover on the terrain and a ledge's drop, at three speeds, the EFH the autopilot
#      predicts (_flight_efh(), at the speed the rider really left at) against the rider's landing, within LIP_TOL;
#   2. brake: down 30° and 40° fall lines and a line pitched 30° across 40°, the rider braking from allowed()'s speed is no
#      faster than allowed()'s limit when it gets there, and with no limit but v_cap, never faster than v_cap down to the foot;
#   3. turn: at allowed()'s speed in a turn of 20 m and of 60 m (a_lat, or Autopilot.EDGE_SHARE of edge_hold of the load
#      if less, I17), the rider keeps within TURN_OUT_M outside the line with no slide; and on a straight line that
#      heads east, allowed() is v_cap every metre to its end: the plan reads no turn past the end (end, I21);
#   4. stuck: the hop (_stuck) gets the rider up a step over Rider.STEP_UP before test_runs.gd's STUCK_S runs out, up to
#      Autopilot.HOP_TOP on level snow and on snow falling STEP_SLOPE_DEG to it, and 1.0 m up snow rising to it (I15),
#      and 1.0 m where the face is turned 3° to 30° off square to the line; and a rider sliding along a wall isn't
#      counted stuck (I22);
#   5. climb: at the pipeline's grades, read from its files (which must agree): the rider still skates up SKATE_DEG, the
#      cost per metre climbed matches the height the rider gains a second, the stall STEEP_CLIMB_X stands for is there,
#      and a free climb across steep ground holds where the plank's edges hold;
#   6. rivals: Bot.plan's table equals allowed() every metre on each course above.
# The test moves no ride: it reads the scripts and rides its own ground. A claim that fails on main is a finding, kept in
# KNOWN with the task that answers it: it prints KNOWN and doesn't fail the run. Any other claim that fails, or a KNOWN
# one that holds, fails it, so the list stays true. 19 s at a load of 7.5, 20 s at a load of 15 (I14's cap rides add 3 s,
# I15's step rides 3 s).
extends SceneTree

const Rider = preload("res://scripts/rider.gd")
const Autopilot = preload("res://scripts/autopilot.gd")
const Rivals = preload("res://scripts/rivals.gd")
const Course = preload("res://scripts/course.gd")
const Runs = preload("res://tools/test_runs.gd")

const PROFILES := ["res://riders/ski.tres", "res://riders/snowboard.tres", "res://riders/snowskate.tres",
		"res://riders/splitboard.tres"]
## A profile's numbers that don't ride: its name and look. Two profiles alike in the rest ride alike.
const NOT_RIDING := ["kind", "name", "skins_path", "ride_path", "plank_color", "jacket_color", "plank_size",
		"grab_tuck", "grab_brake", "grab_plain"]
const PIPELINE := ["r40_runs.py", "51_runs.py"]  # the line planning, each with its own copy of the climb costs
const CLIMB_NAMES := ["SKATE_DEG", "CLIMB_COST_M", "STEEP_CLIMB_DEG", "STEEP_CLIMB_X"]

const LIP_SPEEDS := [8.0, 14.0, 20.0]  # m/s, nominal, off each lip
const LIP_TOL := Rider.EFH_CRASH - Autopilot.LIP_EFH  # m of EFH the prediction may be off: the autopilot's own margin
const LIP_RUN_M := 3.0  # m before a lip the rider is set going
const BRAKE_CASES := [[30.0, 0.0], [40.0, 0.0], [30.0, 40.0]]  # [° the line falls, ° the slope falls across it (0: the fall line)]
const BRAKE_FROM_M := 10.0  # m down the slope the braking starts ...
const BRAKE_M := 40.0  # ... and m on from there that the plan's limit stands
const BRAKE_FOOT_M := 130.0  # m from the top of the course to the foot of the slope, 120 m of it
const BRAKE_S := 16.0  # s to get to the limit or to a stop short of it: under the limit early, skis creep on at 1 m/s
const TURN_R := [20.0, 60.0]  # m, the radius of each test turn, 90° round
const TURN_OUT_M := 1.0  # m outside the line a turn may run before it has skidded past the plan
const END_LINE_M := 200.0  # m of the end claim's straight line: past PLAN_M, so allowed() starts from the table on it too
const STEP_OVER := [0.1, 0.5]  # m over Rider.STEP_UP of each step the hop is for, and then the tallest (Autopilot.HOP_TOP)
const STEP_S := 20.0  # s each step is ridden for at most: the claim is the time under STALL_V, not this
const STEP_SLOPE_DEG := Autopilot.HOP_LEVEL_DEG - 1.0  # ° the snow falls or rises to a step in the sloped claims
const STEP_YAW_DEG := [3.0, 6.0, 10.0, 15.0, 30.0]  # ° off square to the line of a 1.0 m step's face
const WALL_ALONG_DEG := 10.0  # ° between the line and the wall the rider slides along ...
const WALL_V := 10.0  # m/s it sets off at towards it, 12 m short of where they cross ...
const WALL_SLID_V := 2.0  # m/s, faster than which it is sliding along it, not held at it
const CLIMB_S := 10.0  # s each climb is timed over
const STALL_V := 0.6  # m/s: slower than this test_runs.gd counts a ride stuck (for STUCK_S), and the autopilot hops after 1 s;
		# a third copy of their 0.6, for I10 to give one home
const SKATE_TOL := 1.0  # ° SKATE_DEG may stand over the grade the push holds: a choice, not a bound. 1° more costs the
		# push up to g cos θ sin 1°, 0.17 m/s²: 0.83 m/s off skis' and the board's skate_max over the ski areas' longest
		# free climb (4.3 m), more on the snowskate and up the city's 5.7 m. The push as ridden loses 0.065-0.104 m/s²

## Claims that don't hold on main, each with the task that answers it: {"claim case": {task, kinds}}. Such a claim prints
## KNOWN and passes; one that holds again fails until it is taken out, so the list stays true. Found on 2026-11-11 (I9).
const ALL := ["ski", "snowboard", "snowskate"]
const KNOWN := {
}


## The autopilot's steering with the brake held all the way: the plan's braking rider.
class Braking:
	var ap

	func _init(a) -> void:
		ap = a

	func drive(r, delta: float) -> void:
		ap.drive(r, delta)
		r.brake = true
		r.tuck = false
		r.jump = false


## The autopilot's steering with its stuck hop held off: a step-up's own pace.
class NoHop:
	var ap

	func _init(a) -> void:
		ap = a

	func drive(r, delta: float) -> void:
		ap.drive(r, delta)
		r.jump = false


## The autopilot's steering, held at speed v by the boost (scoring.gd's thrust along the plank), so that a turn is
## ridden at the plan's speed all the way round rather than slowing through it.
class AtSpeed:
	var ap
	var v := 0.0

	func _init(a, speed: float) -> void:
		ap = a
		v = speed

	func drive(r, delta: float) -> void:
		ap.drive(r, delta)
		r.brake = false
		r.tuck = true
		r.jump = false
		r.boost = clampf((v - r.velocity.length()) * 4.0 + 1.0, 0.0, 10.0)


var _world: Node3D
var _climb := {}  # the pipeline's climb costs, read from its files
var _wall_deg := 0.0
var _rows := 0
var _known := 0
var _failed: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	_world = Node3D.new()
	get_root().add_child(_world)
	_read_pipeline()
	var ridden: Array[Resource] = []
	for path in PROFILES:
		var prof: Resource = load(path)
		var same := _rides_as(prof, ridden)
		if same != null:
			print("== %s (%s): rides on the numbers of the %s, so its claims are those" % [prof.name, path, same.name])
			continue
		ridden.append(prof)
		print("== %s (%s)" % [prof.name, path])
		await _lips(prof)
		await _braking(prof)
		await _turns(prof)
		await _steps(prof)
		await _along_wall(prof)
		await _climbs(prof)
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	print("contracts: %d claims, %d hold, %d known (KNOWN), %d fail%s, in %.1f s  -> %s" % [_rows,
			_rows - _known - _failed.size(), _known, _failed.size(), (": " + ", ".join(_failed)) if not _failed.is_empty() else "",
			secs, "PASS" if _failed.is_empty() else "FAIL"])
	quit(0 if _failed.is_empty() else 1)


## The profile among those ridden whose riding numbers are prof's, or null.
func _rides_as(prof: Resource, ridden: Array[Resource]) -> Resource:
	for other in ridden:
		var same := true
		for p in prof.get_property_list():
			if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and not p.name in NOT_RIDING and prof.get(p.name) != other.get(p.name):
				same = false
				break
		if same:
			return other
	return null


## One claim's verdict, against KNOWN.
func _report(claim: String, case: String, prof: Resource, holds: bool, margin: float, unit: String, text: String) -> void:
	var known: Dictionary = KNOWN.get("%s %s" % [claim, case], {})
	var expected: bool = prof.kind in known.get("kinds", [])
	var verdict := "PASS"
	if expected and not holds:
		verdict = "KNOWN (%s)" % known.task
		_known += 1
	elif expected:
		verdict = "FAIL (it holds: take it out of KNOWN, and answer %s)" % known.task
	elif not holds:
		verdict = "FAIL"
	if verdict.begins_with("FAIL"):
		_failed.append("%s %s %s" % [prof.kind, claim, case])
	_rows += 1
	print("  %-8s %-24s margin %+7.2f %-4s %s  -> %s" % [claim, case, margin, unit, text, verdict])


# --- Made-up ground ---------------------------------------------------------------------------------------------------

## Heightmap ground, the shape Terrain3D's collision has: y(x, d) at d m along the line, which runs from z = 0 towards -z,
## and x m right of it, every `cell` m.
func _ground(y: Callable, length: float, wide := 40.0, cell := 1.0) -> StaticBody3D:
	var hm := HeightMapShape3D.new()
	var n := int(length / cell) + 1
	var w := int(wide / cell) + 1
	hm.map_width = w
	hm.map_depth = n
	var data := PackedFloat32Array()
	data.resize(w * n)
	for j in n:
		for i in w:
			data[j * w + i] = y.call((i - (w - 1) / 2.0) * cell, (n - 1 - j) * cell)
	hm.map_data = data
	var cs := CollisionShape3D.new()
	cs.shape = hm
	cs.scale = Vector3(cell, 1.0, cell)
	var body := StaticBody3D.new()
	body.add_child(cs)
	body.position.z = -(n - 1) * cell / 2.0
	_world.add_child(body)
	return body


## A box from d0 to d1 along the line, `wide` across, its top at y = top, `deep` deep, on `layer`.
func _block(d0: float, d1: float, top: float, layer := 1, wide := 40.0, deep := 10.0) -> StaticBody3D:
	var box := BoxShape3D.new()
	box.size = Vector3(wide, deep, d1 - d0)
	var cs := CollisionShape3D.new()
	cs.shape = box
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.add_child(cs)
	body.position = Vector3(0.0, top - deep / 2.0, -(d0 + d1) / 2.0)
	_world.add_child(body)
	return body


## A course along plan points (x, -d), each 1 m over what a ray down meets, as course points sit over the snow.
func _course(plan: PackedVector2Array) -> RefCounted:
	await physics_frame
	var space := _world.get_world_3d().direct_space_state
	var c = Course.new()
	for p in plan:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, 300.0, p.y), Vector3(p.x, -300.0, p.y), 1))
		c.points.append(Vector3(p.x, (hit.position.y if not hit.is_empty() else 0.0) + Course.LINE_OVER_M, p.y))
	c._measure()
	return c


## A straight course from d0 to d1 along the line, a point every 0.5 m, a quarter of the way between whole metres so
## that no reading falls on an edge.
func _straight(d0: float, d1: float, x := 0.0) -> RefCounted:
	var plan := PackedVector2Array()
	var d := d0 + 0.25
	while d < d1:
		plan.append(Vector2(x, -d))
		d += 0.5
	return await _course(plan)


func _rider(prof: Resource) -> CharacterBody3D:
	var r: CharacterBody3D = Rider.new()
	r.profile = prof
	r.position = Vector3(0.0, 1000.0, 0.0)
	_world.add_child(r)
	await physics_frame
	return r


## The rider on the snow at arc length t of course c, its skis along the line, going v m/s along the snow.
func _set_going(r: CharacterBody3D, c, t: float, v: float) -> void:
	var at: Vector3 = c.snow_at(t)
	var way: Vector3 = (c.point_at(t + 0.5) - c.point_at(t - 0.5)).normalized()
	r.set_physics_process(false)
	r.place(at + Vector3.UP * 0.02, way)
	await physics_frame
	await physics_frame
	r.velocity = way * v
	r.set_physics_process(true)


## An autopilot on course c planning for the rider r, its snow read.
func _autopilot(c, r: CharacterBody3D):
	var ap = Autopilot.new(c)
	ap._profile = r.profile
	ap._read_snow(r)
	return ap


func _clear(bodies: Array) -> void:
	for b in bodies:
		b.queue_free()
	await physics_frame


# --- 1. Lips ----------------------------------------------------------------------------------------------------------

## Three places the snow steepens: a built kicker's lip, which the rider leaves past SNAP_OFF; a rollover on the terrain
## from 5° to 30°, which the floor snap holds it down at any speed; and a 2 m drop off a ledge onto a 20° slope. The
## autopilot reads a lip only where it leaves the snow (_launch(), I18): off the kicker and the drop, and none on the
## rollover. Off each at three speeds, the autopilot's predicted EFH (_flight_efh(), at the speed the rider really left
## at, from the reading that predicts the hardest; 0 with none) against the rider's own landing, flown tucked as the
## autopilot's flights are: 0 where it never leaves the snow, as the autopilot counts an air of under 0.15 s.
func _lips(prof: Resource) -> void:
	for lip in ["kicker", "rollover", "drop"]:
		var bodies := []
		var lip_d := 40.0
		match lip:
			"kicker":  # 2 m high at 25°, its back straight down, on flat snow that falls away at 30° from 50 m
				var rise := deg_to_rad(25.0)
				var run := 2.0 / tan(rise)
				bodies.append(_ground(func(_x, d): return 0.0 if d < 50.0 else -(d - 50.0) * tan(deg_to_rad(30.0)), 260.0))
				var wedge := ConvexPolygonShape3D.new()
				var pts := PackedVector3Array()
				for x in [-3.0, 3.0]:
					pts.append(Vector3(x, -0.5, -(40.0 - 0.5 / tan(rise))))
					pts.append(Vector3(x, 2.0, -(40.0 + run)))
					pts.append(Vector3(x, -0.5, -(40.0 + run)))
				wedge.points = pts
				var cs := CollisionShape3D.new()
				cs.shape = wedge
				var kicker := StaticBody3D.new()
				kicker.collision_layer = 1 | Rider.FEATURE_LAYER
				kicker.set_meta("type", "kicker")
				kicker.add_child(cs)
				_world.add_child(kicker)
				bodies.append(kicker)
				lip_d = 40.0 + run
			"rollover":
				var five := tan(deg_to_rad(5.0))
				var thirty := tan(deg_to_rad(30.0))
				bodies.append(_ground(func(_x, d): return -d * five if d < 40.0 else -40.0 * five - (d - 40.0) * thirty, 200.0))
			"drop":
				bodies.append(_block(-10.0, 40.0, 0.0))
				bodies.append(_ground(func(_x, d): return -2.0 if d < 40.0 else -2.0 - (d - 40.0) * tan(deg_to_rad(20.0)), 200.0))
		var c = await _straight(0.0, 190.0)
		var r := await _rider(prof)
		var ap = _autopilot(c, r)
		var t_lip: float = c.locate(Vector3(0.0, 0.0, -lip_d)).s
		var reads := _lip_readings(ap, t_lip - 2.0, t_lip + 2.0)
		var cap := INF
		for m in range(int(t_lip) - 2, int(t_lip) + 3):
			cap = minf(cap, ap._lip[m])
		for v in LIP_SPEEDS:
			var flight := await _fly(r, c, t_lip, v)
			var pred := 0.0
			for read in reads:
				pred = maxf(pred, ap._flight_efh(read[0], read[1], flight.v))
			var rode: String = ("%.2f m EFH %.1f m on, %.2f s in the air" % [flight.efh, flight.d, flight.air]) \
					if flight.flew else ("still in the air %.1f m on" % flight.d if flight.d > 0.0 else "down it on the snow")
			var speed: String = ("%.0f m/s" % cap) if cap < INF else "unlimited"
			var off := absf(flight.efh - pred)
			_report("lip", "%s %.0f m/s" % [lip, v], prof, off <= LIP_TOL, LIP_TOL - off, "m",
					"off at %.1f m/s: predicted %.2f m EFH, rode %s (the autopilot's speed there %s)" % [flight.v, pred, rode, speed])
		_rivals(ap, prof, lip)
		bodies.append(r)
		await _clear(bodies)


## The readings round arc lengths t0..t1 that _read_snow() takes for a lip (_launch()), as [i, the pitch before (+ down)].
## None where the rider rides on at every speed: then the autopilot predicts no landing there.
func _lip_readings(ap, t0: float, t1: float) -> Array:
	var out := []
	for i in range(maxi(4, int(t0 / Autopilot.RES)), mini(ap._snow.size() - 1, int(t1 / Autopilot.RES) + 1)):
		var before: float = ap._launch(i)
		if not is_nan(before):
			out.append([i, before])
	return out


## The rider set going at v LIP_RUN_M before the lip at arc length t_lip, nobody driving but a tuck held in the air, as
## the autopilot's flights are flown: {v (m/s as it left the snow, or passed the lip on it), flew, efh (of its landing, 0
## if none), air (s), d (m along the line from the lip to the landing, or to where it still flies; 0 if it rode down)}.
func _fly(r: CharacterBody3D, c, t_lip: float, v: float) -> Dictionary:
	r.driver = null
	await _set_going(r, c, t_lip - LIP_RUN_M, v)
	var out := {"v": 0.0, "flew": false, "efh": 0.0, "air": 0.0, "d": 0.0}
	var last := r.velocity.length()
	var was_snow := false
	var left := false
	for i in 6 * Engine.physics_ticks_per_second:
		await physics_frame
		var s: float = c.locate(r.global_position).s
		if not left and was_snow and not r.on_snow and absf(s - t_lip) < 3.0:
			out.v = last
			left = true
		if out.v == 0.0 and s >= t_lip:
			out.v = r.velocity.length()
		if not r.landings.is_empty():
			out.flew = true
			out.efh = r.landings[0].efh
			out.air = r.landings[0].air_s
			out.d = c.locate(r.landings[0].pos).s - t_lip
			break
		if s > t_lip + 3.0 and r.on_snow:  # on past the lip with no landing: it rode down, or wasn't 0.15 s in the air
			break
		out.d = s - t_lip if left else 0.0
		was_snow = r.on_snow
		last = r.velocity.length()
		r.tuck = not r.on_snow
	if not out.flew and r.on_snow:
		out.d = 0.0
	r.tuck = false
	return out


# --- 2. Braking -------------------------------------------------------------------------------------------------------

## Down the fall line of a 30° and a 40° slope, and down a line pitched 30° across a 40° slope, where the brake's letting
## go of the edges (rider.gd: no hold and no carve while braking) lets the slope pull the rider across: the plan's
## braking, the autopilot's allowed() with a limit put BRAKE_M ahead of the rider (the least of 1 m/s steps from 6 m/s
## whose speed allowed() carries back to the rider over its pushing pace), the rider set going at allowed()'s speed
## there, the autopilot steering and the brake held all the way. It holds if the rider is no faster than the limit when
## it gets there. It plans with v_cap out of the way: down a pitch the brake can't hold, v_cap carried back from the foot
## would set the speed at the rider instead (on the snowskate down 40°, its pushing pace whatever the limit).
## Then v_cap itself, which the plan holds at every step (task I14): with no limit ahead but v_cap, the rider set going at
## allowed()'s speed and braking all the way to the foot of the slope, it holds if the rider is never faster than v_cap and
## the one physics frame of the slope's pull it takes before the brake bites (0.08 m/s down 30°, set going at v_cap).
## Where allowed() is the rider's pushing pace (skate_max), carry_back() takes the pitch as it comes, and that is printed
## instead: the snowskate down 40°.
func _braking(prof: Resource) -> void:
	for pitch in BRAKE_CASES:
		var slope := deg_to_rad(pitch[0])
		var side := sqrt(maxf(tan(deg_to_rad(pitch[1])) ** 2 - tan(slope) ** 2, 0.0))
		var case := ("%.0f° fall line" % pitch[0]) if pitch[1] == 0.0 else "%.0f° across %.0f°" % pitch
		var g := _ground(func(x, d): return -x * side + (0.0 if d < 10.0 else -(minf(d, BRAKE_FOOT_M) - 10.0) * tan(slope)), 200.0, 80.0)
		var c = await _straight(0.0, 190.0)
		var r := await _rider(prof)
		var ap = _autopilot(c, r)
		var t0: float = c.locate(Vector3(0.0, 0.0, -(10.0 + BRAKE_FROM_M))).s
		var m := int(t0 + BRAKE_M)
		var no_lip: float = ap._lip[m]
		var cap: float = ap.v_cap
		ap.v_cap = 1000.0
		var limit := 6.0
		var entry := 0.0
		while limit < 40.0:
			_set_lip(ap, m, limit)
			entry = ap.allowed(t0)
			if entry > prof.skate_max + 1.0:
				break
			limit += 1.0
		var t_lim := float(m)
		var ride := await _brake_ride(r, c, ap, t0, entry, t_lim, limit, BRAKE_S)
		var plan_m := t_lim - t0
		var text := "from %.1f m/s, allowed %.0f m/s %.0f m on: there at %.1f m/s" % [entry, limit, plan_m, ride.at]
		if ride.stopped:  # braked to a stop short of it: slower than allowed
			text = "from %.1f m/s, allowed %.0f m/s %.0f m on: stopped %.1f m short of it, braking (%.2f m/s)" % [
					entry, limit, plan_m, t_lim - ride.s, ride.v]
		elif ride.at == INF:
			text = "from %.1f m/s, allowed %.0f m/s %.0f m on: never there in %.0f s, %.1f m short at %.1f m/s, %d falls" % [
					entry, limit, plan_m, BRAKE_S, t_lim - ride.s, ride.v, ride.falls]
		if entry > limit:
			text += ", down to it in %s of the plan's %.0f m" % [("%.1f m" % (ride.slow_at - t0)) if ride.slow_at < INF else "never", plan_m]
		_report("brake", case, prof, ride.at <= limit, limit - ride.at, "m/s", text + ", at most %.1f m off the line" % ride.off)
		ap.v_cap = cap
		_rivals(ap, prof, case)
		# v_cap
		_set_lip(ap, m, no_lip)
		var foot: float = c.locate(Vector3(0.0, 0.0, -BRAKE_FOOT_M)).s
		var from: float = ap.allowed(t0)
		if from <= prof.skate_max + 0.01:
			print("  %-8s %-24s allowed() is the pushing pace %.0f m above the foot (%.1f m/s): such a pitch is taken as it comes" % [
					"cap", case, foot - t0, from])
		else:
			ride = await _brake_ride(r, c, ap, t0, from, foot, cap, 12.0)
			var end: String = ("there at %.1f m/s" % ride.at) if ride.at < INF else \
					"not there in 12 s, %.1f m short at %.1f m/s, %d falls" % [foot - ride.s, ride.v, ride.falls]
			var tol := Rider.G * sin(slope) / Engine.physics_ticks_per_second  # a frame of the slope's pull, before the brake bites
			_report("cap", case, prof, ride.top <= cap + tol, cap + tol - ride.top, "m/s",
					"from %.1f m/s %.0f m above the foot: at most %.2f m/s on the way, %s; v_cap %.0f m/s and a frame of the slope's pull, %.2f; at most %.1f m off the line" % [
					from, foot - t0, ride.top, end, cap, tol, ride.off])
		await _clear([g, r])


## A lip speed put on the plan at metre m, and the plan made again for it.
func _set_lip(ap, m: int, v: float) -> void:
	ap._lip[m] = v
	ap._planned = []


## The rider set going at speed v at arc length t0 of course c, the autopilot ap steering and the brake held, until it
## reaches t_end or secs run out: {at (its speed there; INF if never, 0 if it braked to a stop short of it upright, as
## slower than any limit), stopped (that stop), top (its top speed on the way), slow_at (where it was first at limit or
## slower), off (m it strayed from the line at most), s and v (where it ended and how fast), falls}.
func _brake_ride(r: CharacterBody3D, c, ap, t0: float, v: float, t_end: float, limit: float, secs: float) -> Dictionary:
	r.driver = Braking.new(ap)
	var falls0: int = r.crashes.size()
	await _set_going(r, c, t0, v)
	var at := INF
	var slow_at := INF
	var was_s := t0
	var was_v := v
	var off := 0.0
	var top := v
	for i in int(secs * Engine.physics_ticks_per_second):
		await physics_frame
		var where: Dictionary = c.locate(r.global_position, was_s)
		var s: float = where.s
		var spd := r.velocity.length()
		off = maxf(off, where.dist)
		top = maxf(top, spd)
		if slow_at == INF and spd <= limit:
			slow_at = s
		if s >= t_end:
			at = lerpf(was_v, spd, (t_end - was_s) / maxf(s - was_s, 1e-6))
			break
		was_s = s
		was_v = spd
	var falls: int = r.crashes.size() - falls0
	var stopped: bool = at == INF and r.velocity.length() < 0.6 and falls == 0
	return {"at": 0.0 if stopped else at, "stopped": stopped, "top": top, "slow_at": slow_at, "off": off, "s": was_s,
			"v": r.velocity.length(), "falls": falls}


# --- 3. Turns ---------------------------------------------------------------------------------------------------------

## On flat snow, a right turn of radius R, 90° round, between straights: the autopilot steering at allowed()'s speed in
## the turn (a_lat, or Autopilot.EDGE_SHARE of edge_hold of the load if less), held there by the boost. It holds if the rider runs no
## more than TURN_OUT_M outside the line in the turn and its edges don't let go (no slide recorded).
func _turns(prof: Resource) -> void:
	for radius in TURN_R:
		var g := _block(-50.0, 250.0, 0.0, 1, 400.0)
		var plan := PackedVector2Array()
		var d := 0.25
		while d < 40.0:
			plan.append(Vector2(0.0, -d))
			d += 0.5
		var arc0 := plan.size()
		var steps := int(PI / 2.0 * radius / 0.5)
		for k in range(1, steps + 1):
			var a := PI / 2.0 * k / steps
			plan.append(Vector2(radius * (1.0 - cos(a)), -40.0 - radius * sin(a)))
		for k in range(1, 80):
			plan.append(Vector2(radius + k * 0.5, -40.0 - radius))
		var c = await _course(plan)
		var r := await _rider(prof)
		var ap = _autopilot(c, r)
		var t_in: float = c.s[arc0 - 1]
		var t_out: float = c.s[arc0 + steps - 1]
		var v: float = ap.allowed((t_in + t_out) / 2.0)
		r.driver = AtSpeed.new(ap, v)
		await _set_going(r, c, t_in - 15.0, v)
		var out := -INF
		var slides := 0
		var v_sum := 0.0
		var n := 0
		var was_s := t_in - 15.0
		for i in 12 * Engine.physics_ticks_per_second:
			await physics_frame
			var at: Dictionary = c.locate(r.global_position, was_s)
			was_s = at.s
			if at.s >= t_in and at.s <= t_out:
				out = maxf(out, -at.offset)  # outside a right turn is left of the line
				v_sum += r.velocity.length()
				n += 1
			if at.s > t_out:
				break
		slides = r.slides.size()
		var held: bool = n > 0 and out <= TURN_OUT_M and slides == 0
		_report("turn", "R %.0f m" % radius, prof, held, TURN_OUT_M - out, "m",
				"at %.1f m/s planned (%.1f m/s² on the edge), rode %.1f: its widest %+.2f m off the line (+ outside), %d slides" % [
				v, v * v / radius, v_sum / maxi(n, 1), out, slides])
		_rivals(ap, prof, "R %.0f m" % radius)
		await _clear([g, r])
	await _straight_end(prof)


## On flat snow, a straight line END_LINE_M long heading east (+x): no turn and no lip anywhere on it, so the plan's only
## limit is v_cap, every metre to the end. Past a line's end course.gd's direction_at() is −Z (north), 90° off this line,
## which the plan read as a turn over its last steps until I21 capped its look at the end. Then the rivals' table on it.
func _straight_end(prof: Resource) -> void:
	var g := _block(-50.0, 250.0, 0.0, 1, 400.0)
	var plan := PackedVector2Array()
	var d := 0.25
	while d < END_LINE_M:
		plan.append(Vector2(d - END_LINE_M / 2.0, -100.0))
		d += 0.5
	var c = await _course(plan)
	var r := await _rider(prof)
	var ap = _autopilot(c, r)
	var low := INF
	var where := 0
	for m in int(c.length) + 1:
		var v: float = ap.allowed(float(m))
		if v < low:
			low = v
			where = m
	_report("end", "straight, heading east", prof, low >= ap.v_cap - 1e-3, low - ap.v_cap, "m/s",
			"allowed() every metre of %.1f m at least %.2f m/s (at %d m, %.1f m before the end), v_cap %.0f m/s" % [
			c.length, low, where, c.length - where, ap.v_cap])
	_rivals(ap, prof, "straight")
	await _clear([g, r])


# --- 4. Stuck ---------------------------------------------------------------------------------------------------------

## On flat snow, a step up across the line just over what the rider steps up unaided (Rider.STEP_UP), higher, and the
## tallest the hop is for (Autopilot.HOP_TOP); then on snow STEP_SLOPE_DEG from level falling to the step (at 1.0 m and
## HOP_TOP) and rising to it (at 1.0 m), each step's height over the snow at its face; then on level snow with the face
## turned STEP_YAW_DEG off square to the line, where the rider bounces along it faster than STALL_V (I22): the autopilot from a standstill
## 6 m before it pushes into it, stalls, and hops (_stuck): it backs off and rides at the step to hop onto it (task I15).
## It holds if the rider is up on the step with no fall before the ride test's stall limit (test_runs.gd's STUCK_S under
## 0.6 m/s), counted over the whole ride to it.
func _steps(prof: Resource) -> void:
	var cases := []  # [m high, ° the snow rises to it, ° its face is turned off square to the line]
	for over in STEP_OVER:
		cases.append([Rider.STEP_UP + over, 0.0, 0.0])
	cases.append([Autopilot.HOP_TOP, 0.0, 0.0])
	cases.append([Rider.STEP_UP + STEP_OVER[-1], -STEP_SLOPE_DEG, 0.0])
	cases.append([Autopilot.HOP_TOP, -STEP_SLOPE_DEG, 0.0])
	cases.append([Rider.STEP_UP + STEP_OVER[-1], STEP_SLOPE_DEG, 0.0])
	for yaw in STEP_YAW_DEG:
		cases.append([Rider.STEP_UP + STEP_OVER[-1], 0.0, yaw])
	for case in cases:
		var h: float = case[0]
		var rise := tan(deg_to_rad(case[1]))
		var low := _ground(func(_x: float, d: float) -> float: return -rise * maxf(20.0 - d, 0.0), 30.0)
		var high := _block(20.0, 120.0, h)
		var foot := Vector3(0.0, 0.0, -20.0)  # where the line meets the face
		var turned := Basis(Vector3.UP, deg_to_rad(case[2]))
		high.transform = Transform3D(turned, foot + turned * (high.position - foot))
		var out := turned * Vector3.BACK  # the face's normal, towards the rider
		var c = await _straight(0.0, 110.0)
		var r := await _rider(prof)
		var ap = _autopilot(c, r)
		r.driver = ap
		await _set_going(r, c, 14.0, 0.0)
		var slow := 0.0
		var hops := 0
		var held := false
		var top := 0.0
		var met := false
		var back := 0.0
		var up_at := INF
		for i in STEP_S * Engine.physics_ticks_per_second:
			await physics_frame
			if r.velocity.length() < STALL_V:
				slow += 1.0 / Engine.physics_ticks_per_second
			if held and not r.jump:
				hops += 1
			held = r.jump
			top = maxf(top, r.global_position.y)
			var off: float = (r.global_position - foot).dot(out)  # m from the face to the rider's middle
			met = met or off < Rider.RADIUS + 0.1
			if met:
				back = maxf(back, off)
			if off < -Rider.RADIUS and r.global_position.y > h - 0.05 and r.on_snow and not r.fallen:
				up_at = r.clock
				break
		var land: Dictionary = r.landings[-1] if not r.landings.is_empty() else {}
		var text := ("up after %.1f s, %.1f s of it under %.1f m/s: %d hop%s from %.1f m back off the face, the soles up to %.2f m over the step, %d falls, landing at %.2f m EFH" % [
				up_at, slow, STALL_V, hops, "" if hops == 1 else "s", back, top - h, r.crashes.size(), land.get("efh", 0.0)]) \
				if up_at < INF else \
				"not up in %.0f s: %.1f s under %.1f m/s, %d hops, the soles up to %.2f m over the step, %d falls, back %.2f m short of its edge" % [
				STEP_S, slow, STALL_V, hops, top - h, r.crashes.size(), (r.global_position - foot).dot(out)]
		var up: bool = up_at < INF and slow < Runs.STUCK_S and r.crashes.is_empty()
		var name := "%.1f m step" % h
		if case[1] != 0.0:
			name += ", %.0f° %s" % [absf(case[1]), "up to it" if case[1] > 0.0 else "down to it"]
		if case[2] != 0.0:
			name += ", face %.0f° off" % case[2]
		_report("stuck", name, prof, up, Runs.STUCK_S - slow, "s", text)
		await _clear([low, high, r])


## Along a wall 3 m tall that crosses the line at WALL_ALONG_DEG, met at WALL_V, on level snow: while the rider slides along
## it faster than WALL_SLID_V, its stuck count stays short of the stall that sends it at a step (HOP_STALL_S), so it
## never jumps there. It holds by how far short.
func _along_wall(prof: Resource) -> void:
	var low := _ground(func(_x: float, _d: float) -> float: return 0.0, 60.0)
	var wall := _block(20.0, 40.0, 3.0)
	var foot := Vector3(0.0, 0.0, -20.0)
	var turned := Basis(Vector3.UP, deg_to_rad(90.0 - WALL_ALONG_DEG))
	wall.transform = Transform3D(turned, foot + turned * (wall.position - foot))
	var c = await _straight(0.0, 55.0)
	var r := await _rider(prof)
	var ap = _autopilot(c, r)
	r.driver = ap
	await _set_going(r, c, 8.0, WALL_V)
	var most := 0.0
	var slid := 0.0
	var jumps := 0
	for i in 3 * Engine.physics_ticks_per_second:
		await physics_frame
		if r.velocity.length() < WALL_SLID_V:
			continue
		most = maxf(most, ap._stuck)
		jumps += 1 if r.jump else 0
		for k in r.get_slide_collision_count():
			if r.get_slide_collision(k).get_normal().y < Rider.WALL_NORMAL_Y:
				slid += 1.0 / Engine.physics_ticks_per_second
				break
	_report("stuck", "along a wall, %.0f° off" % WALL_ALONG_DEG, prof, slid > 0.5 and jumps == 0 and most < Autopilot.HOP_STALL_S,
			Autopilot.HOP_STALL_S - most, "s", "%.1f s against it over %.0f m/s: counted stuck %.2f s at most, %d frames of a jump held" % [
			slid, WALL_SLID_V, most, jumps])
	await _clear([low, wall, r])


# --- 5. Climbing ------------------------------------------------------------------------------------------------------

## The pipeline's numbers: the climb costs from each file (they must agree), and r40_runs.py's WALL_DEG, the steepest
## ground a line may cross.
func _read_pipeline() -> void:
	var re := RegEx.create_from_string("(?m)^([A-Z_]+)\\s*=\\s*([0-9.]+)")
	var dir := ProjectSettings.globalize_path("res://").path_join("../pipeline")
	var each := []
	for file in PIPELINE:
		var text := FileAccess.get_file_as_string(dir.path_join(file))
		var got := {}
		for m in re.search_all(text):
			got[m.get_string(1)] = float(m.get_string(2))
		each.append(got)
	for name in CLIMB_NAMES:
		var vals := []
		for got in each:
			vals.append(got.get(name, NAN))
		_climb[name] = vals[0]
		_rows += 1
		if vals[0] != vals[1] or is_nan(vals[0]):
			_failed.append("pipeline %s" % name)
			print("pipeline: %s is %s in %s: the files disagree  -> FAIL" % [name, vals, PIPELINE])
	_wall_deg = each[0].get("WALL_DEG", NAN)
	print("pipeline: %s in both of %s, and WALL_DEG %.0f" % [_climb, PIPELINE, _wall_deg])


## Up planes at the pipeline's grades, the autopilot driving straight up a course, as rides climb:
##   skate: up SKATE_DEG from just under the push's top speed (skate_max). A step there costs nothing, since the rider
##          skates it rather than stepping up it. The push, less the glide and air drag, holds speed up the grade printed
##          (9.4-9.6°): it holds if that is within SKATE_TOL of SKATE_DEG, and the rider is still faster than the
##          step-up's Rider.WALK_V when CLIMB_S is up. The margin is the grade held plus SKATE_TOL, less SKATE_DEG; beside
##          it, the height it skates up at least before it slows to WALK_V (drag eases as it slows). From a standstill the
##          push holds 9.7° and the rider steps up 10° at WALK_V: the free step counts on the speed a rider carries into a
##          climb. Lowering SKATE_DEG to 9° priced a 9.5° step as stepped up and laid a fall line over a drop (I16; README,
##          "Rideable").
##   step: from a standstill up the middle of the costed grades (SKATE_DEG to STEEP_CLIMB_DEG), and steep: up the middle
##          of those from STEEP_CLIMB_DEG to the stall grade (below). A metre climbed costs CLIMB_COST_M m of open snow,
##          which at the height it gains a second is open snow ridden at that many m/s: it holds if that is a speed the
##          autopilot rides open snow at, from skate_max to v_cap. STEEP_CLIMB_X is left out: it stands for no pace.
##   stall: up the middle of the grades from the stall grade to WALL_DEG, the autopilot's hop held off. Past
##          asin(Rider.CLIMB_V / STALL_V) the step-up moves slower than STALL_V, under which test_runs.gd counts a ride
##          stuck. It holds if the rider stays on the line, still climbing, and makes good under STALL_V up the slope,
##          and if STEEP_CLIMB_DEG starts its guard below the stall grade. It binds the pace, not the spell: the rider
##          climbs in bursts, so the longest spell test_runs.gd's count makes of it (3.2-5.1 s against STUCK_S's 3 s)
##          is printed beside it, not asserted. With the hop the autopilot gets past a face or two
##          that steep, slowly and metres off the line, and is thrown back down a longer one (README, "Rideable"). This
##          is the stall STEEP_CLIMB_X keeps lines from; no plane binds that factor or STEEP_CLIMB_DEG, which are chosen
##          for the ski areas' ground, rougher than its slope over 5 m (README, "Rideable", measures it).
##   traverse: along a line climbing at half SKATE_DEG across the stall grades' middle, or across the steepest ground the
##          plank's edges hold (atan(edge_hold), the snowskate's 19.3°) if that is less. Such a climb costs nothing however
##          steep the ground is: it holds if the rider keeps within the autopilot's REJOIN_M of the line and doesn't slow.
##          The pipeline lays one line for every plank, so the snowskate slides off a free climb across steeper ground
##          (README, "Rideable", says how far, and how much the lines climb that way); the gate rides no run on it.
func _climbs(prof: Resource) -> void:
	var skate: float = _climb.SKATE_DEG
	var steep: float = _climb.STEEP_CLIMB_DEG
	var stall := rad_to_deg(asin(Rider.CLIMB_V / STALL_V))
	var mid := (skate + steep) / 2.0
	var past := (steep + stall) / 2.0
	var beyond := (stall + _wall_deg) / 2.0
	var probe = Autopilot.new(null)
	# skate
	var v0: float = prof.skate_max - 0.5
	var res := await _up(prof, skate, 0.0, v0)
	var hold_deg := skate + rad_to_deg(res.gain / (Rider.G * cos(deg_to_rad(skate))))
	var skated := ("%.0f m of height" % (sin(deg_to_rad(skate)) * (v0 * v0 - Rider.WALK_V ** 2) / (-2.0 * res.gain))) \
			if res.gain < 0.0 else "any height"
	_report("climb", "skate %.0f°" % skate, prof, hold_deg + SKATE_TOL >= skate and res.v > Rider.WALK_V,
			hold_deg + SKATE_TOL - skate, "°",
			"from %.1f m/s, %+.3f m/s² up it: the push holds speed up %.1f° (within %.0f°); %.1f m/s after %.0f s, %.1f m up, and it skates %s before the step-up's %.0f m/s" % [
			v0, res.gain, hold_deg, SKATE_TOL, res.v, CLIMB_S, res.rate * CLIMB_S, skated, Rider.WALK_V])
	# step, steep
	for band in [["step", mid, 1.0], ["steep", past, _climb.STEEP_CLIMB_X]]:
		res = await _up(prof, band[1], 0.0, 0.0)
		var cost: float = _climb.CLIMB_COST_M
		var as_v: float = cost * res.rate
		var lo: float = prof.skate_max
		var hi: float = probe.v_cap
		_report("climb", "%s %.1f°" % [band[0], band[1]], prof, as_v >= lo and as_v <= hi, minf(as_v - lo, hi - as_v), "m/s",
				"%.2f m/s of height, %.1f m in %.0f s: %.0f m of open snow a metre is open snow at %.1f m/s (%.1f to %.0f)%s" % [
				res.rate, res.rate * CLIMB_S, CLIMB_S, cost, as_v, lo, hi,
				(", before STEEP_CLIMB_X's %.0fx, which stands for the stall" % band[2]) if band[2] != 1.0 else ""])
	# stall
	res = await _up(prof, beyond, 0.0, 0.0, false)
	var made: float = res.rate / sin(deg_to_rad(beyond))
	var stalls: bool = made > 0.0 and made < STALL_V and res.off <= Autopilot.REJOIN_M and steep <= stall
	_report("climb", "stall %.1f°" % beyond, prof, stalls, STALL_V - made, "m/s",
			"past the stall grade, %.1f°, the hop held off: %.2f m/s up the slope, under %.1f (test_runs.gd counts a spell of %.1f s stuck), %.2f m off the line; STEEP_CLIMB_DEG %.0f° starts below it" % [
			stall, made, STALL_V, res.stuck, res.off, steep])
	# traverse
	var held := rad_to_deg(atan(prof.edge_hold))
	var across := minf(beyond, held)
	res = await _up(prof, skate / 2.0, across, v0)
	var kept: bool = res.off <= Autopilot.REJOIN_M and res.v >= v0
	_report("climb", "traverse %.1f° on %.1f°" % [skate / 2.0, across], prof, kept, Autopilot.REJOIN_M - res.off, "m",
			"at most %.2f m off the line, from %.1f m/s to %.1f%s" % [res.off, v0, res.v,
			(", across the %.1f° its edges hold" % held) if held < beyond else ""])


## The autopilot up a straight course climbing at deg along it, on ground that also falls `across` degrees of steepest
## slope (to the right), set going at v0, with its stuck hop or (hop false) without: {gain (m/s² over the timed part), rate
## (m/s of height), off (m from the line), v (m/s at the end), stuck (s, the longest spell moving under STALL_V, counted
## by distance moved as test_runs.gd counts it)}.
func _up(prof: Resource, deg: float, across: float, v0: float, hop := true) -> Dictionary:
	var along := tan(deg_to_rad(deg))
	var side := sqrt(maxf(tan(deg_to_rad(maxf(across, deg))) ** 2 - along * along, 0.0)) if across > 0.0 else 0.0
	var g := _ground(func(x, d): return d * along - x * side, 220.0, 80.0)
	var c = await _straight(0.0, 210.0)
	var r := await _rider(prof)
	var ap = _autopilot(c, r)
	r.driver = ap if hop else NoHop.new(ap)
	await _set_going(r, c, 20.0, v0)
	var settle := Engine.physics_ticks_per_second  # a second to settle, then CLIMB_S timed
	var dt := 1.0 / Engine.physics_ticks_per_second
	var v_a := 0.0
	var y_a := 0.0
	var off := 0.0
	var spell := 0.0
	var stuck := 0.0
	var was := r.global_position
	for i in settle + int(CLIMB_S * Engine.physics_ticks_per_second):
		await physics_frame
		if i == settle - 1:
			v_a = r.velocity.length()
			y_a = r.global_position.y
		if i >= settle:
			off = maxf(off, c.locate(r.global_position).dist)
			spell = spell + dt if r.global_position.distance_to(was) < STALL_V * dt else 0.0
			stuck = maxf(stuck, spell)
		was = r.global_position
	var out := {"gain": (r.velocity.length() - v_a) / CLIMB_S, "rate": (r.global_position.y - y_a) / CLIMB_S, "off": off,
			"v": r.velocity.length(), "stuck": stuck}
	await _clear([g, r])
	return out


# --- 6. The rivals' plan ----------------------------------------------------------------------------------------------

## Bot.plan()'s table against Autopilot.allowed() on the same course and snow, every metre. The table takes no lip under
## Rivals.LIP_MIN_MS (off a run-in to water, and these have no water), so allowed() is read with the lips raised to that
## too; how much that rule alone raises the plain plan is printed beside it.
func _rivals(ap, prof: Resource, case: String) -> void:
	var bot = Rivals.Bot.new(ap.course)
	bot._snow = ap._snow
	bot._lip = ap._lip
	bot._load = ap._load
	bot._profile = prof
	bot.plan(bot.read_steps(), prof)
	var floored = Autopilot.new(ap.course)
	floored._profile = prof
	floored._snow = ap._snow
	floored._lip = ap._lip.duplicate()
	floored._load = ap._load
	for m in floored._lip.size():
		floored._lip[m] = maxf(floored._lip[m], Rivals.LIP_MIN_MS)
	var worst := 0.0
	var where := 0
	var raised := 0.0
	for m in int(ap.course.length) + 1:
		var want: float = floored.allowed(float(m))
		var diff := absf(bot.allowed(float(m)) - want)
		if diff > worst:
			worst = diff
			where = m
		raised = maxf(raised, want - ap.allowed(float(m)))
	var tol := 0.01
	_report("rivals", case, prof, worst <= tol, tol - worst, "m/s",
			"Bot.plan against allowed() every metre: at most %.3f m/s apart%s; LIP_MIN_MS raises the plan up to %.1f m/s" % [
			worst, (" (at %d m)" % where) if worst > 0.0 else "", raised])
