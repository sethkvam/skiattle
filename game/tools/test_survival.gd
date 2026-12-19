# Headless check of the zombie survival (scripts/survival.gd, events.json) as plain logic and in the game
# mode (scripts/ride.gd):
#   1. one seed gives the same run twice, another a different one;
#   2. the spawner's rules: an even ring at rest, ahead at 20 m/s, no water, no roofs, the cap; zombies
#      walking at a building go round it or stop beside it, on a made wall and a real one;
#   3. the table of hit rate against heart rate and range; each weapon against a fixed crowd;
#   4. level-ups: three choices, only upgrades with the slots full, the slow time and the pick after 5 s;
#      every rider field unchanged by every upgrade; a ride trace with zombies equal to one without;
#   5. a course ridden mid-event: checkpoints, a chest, no reset for leaving it, the shuttle, and the autopilot's
#      one stop for it in the marker, on skis, the board and the snowskate;
#   6. the cost of 300 zombies a tick, held to its budget (BUDGET_MS);
#   7. the event under the autopilot from its gate to its end, on skis and the board, into the career file.
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_survival.gd
# The files it writes are in a scratch folder (tools/scratch.gd), never the player's.
extends SceneTree

const Events = preload("res://scripts/events.gd")
const Scratch = preload("res://tools/scratch.gd")
const Survival = preload("res://scripts/survival.gd")
const Biathlon = preload("res://scripts/biathlon.gd")
const Course = preload("res://scripts/course.gd")
const DT := 1.0 / 60.0
const EVENT_ID := "west_seattle_survival"
const BUDGET_MS := 2.0  # of 16.7 ms a tick at 60 fps (task Z1)
const BUDGET_RUNS := 3  # passes of the same run a tick is timed in, keeping its least time (_budget, G5)
const SLOW_HASHES := 90  # the slowdown _budget must catch: this many more hash builds a tick, 3 ms on the Mac quiet and 4 at the 99th percentile, so a machine or a hash build twice as fast still fails


## A map for the plain logic: level ground, with walls, roofs and water where a test puts them.
class MadeWorld:
	var walls: Array[Rect2] = []   # footprints that stop a walk and a shot, and are roofs from above
	var roofs: Array[Rect2] = []
	var water: Array[Rect2] = []
	var off_map := Rect2()

	func height(x: float, z: float) -> float:
		return NAN if off_map.has_point(Vector2(x, z)) else 0.0

	func spot(x: float, _h: float, z: float) -> int:
		var p := Vector2(x, z)
		for w in water:
			if w.has_point(p):
				return 1
		for r in roofs + walls:
			if r.has_point(p):
				return 2
		return 0

	func blocked(a: Vector3, b: Vector3) -> Variant:
		var pa := Vector2(a.x, a.z)
		var pb := Vector2(b.x, b.z)
		for w in water:
			if w.has_point(pb):
				return Vector3.UP
		var best := INF
		var out: Variant = null
		for w in walls:
			var hit := _enter(pa, pb, w)
			if hit[0] < best:
				best = hit[0]
				out = hit[1]
		return out

	func clear(a: Vector3, b: Vector3) -> bool:
		for w in walls:
			if _enter(Vector2(a.x, a.z), Vector2(b.x, b.z), w)[0] < INF:
				return false
		return true

	func inside(x: float, z: float) -> bool:
		for w in walls:
			if w.has_point(Vector2(x, z)):
				return true
		return false

	## Where a segment enters a rectangle, by slabs: [0 to 1 along it, the face's normal], or [INF, null].
	static func _enter(a: Vector2, b: Vector2, r: Rect2) -> Array:
		var d := b - a
		var t0 := 0.0
		var t1 := 1.0
		var n := Vector3.ZERO
		for axis in 2:
			var lo: float = r.position[axis]
			var hi: float = r.end[axis]
			if absf(d[axis]) < 1e-9:
				if a[axis] < lo or a[axis] > hi:
					return [INF, null]
				continue
			var ta: float = (lo - a[axis]) / d[axis]
			var tb: float = (hi - a[axis]) / d[axis]
			var sgn := -1.0
			if ta > tb:
				var keep := ta
				ta = tb
				tb = keep
				sgn = 1.0
			if ta > t0:
				t0 = ta
				n = Vector3(sgn, 0.0, 0.0) if axis == 0 else Vector3(0.0, 0.0, sgn)
			t1 = minf(t1, tb)
			if t0 > t1:
				return [INF, null]
		return [t0, n] if n != Vector3.ZERO else [INF, null]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	Scratch.saves()
	if "budget" in OS.get_cmdline_user_args():  # -- budget: only the tick budget on the city, in about 20 s
		var fine := await _budget_only()
		print("survival: %s in %.1fs" % ["PASS" if fine else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
		quit(0 if fine else 1)
		return
	var ok := _medals()
	ok = _same_seed() and ok
	ok = _spawner() and ok
	ok = _walls() and ok
	ok = _hit_table() and ok
	ok = _weapons() and ok
	ok = _touching() and ok
	ok = _levels() and ok
	ok = _courses() and ok
	print("  plain logic in %.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0))
	if "plain" in OS.get_cmdline_user_args():  # -- plain: only the above, about a minute sooner
		print("survival: %s in %.1fs" % ["PASS" if ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
		quit(0 if ok else 1)
		return
	var t1 := Time.get_ticks_msec()
	ok = await _city() and ok
	print("  the city's rules in %.1fs" % ((Time.get_ticks_msec() - t1) / 1000.0))
	t1 = Time.get_ticks_msec()
	ok = await _rider_untouched() and ok
	print("  the rider untouched in %.1fs" % ((Time.get_ticks_msec() - t1) / 1000.0))
	t1 = Time.get_ticks_msec()
	ok = await _course_in_event() and ok
	print("  a course mid-event in %.1fs" % ((Time.get_ticks_msec() - t1) / 1000.0))
	for kind in ["ski", "snowboard"]:
		t1 = Time.get_ticks_msec()
		ok = await _whole_event(kind) and ok
		print("  the whole event on the %s in %.1fs" % [kind, (Time.get_ticks_msec() - t1) / 1000.0])
	print("survival: %s in %.1fs" % ["PASS" if ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	Engine.time_scale = 1.0
	if FileAccess.file_exists(Events.career_path):
		DirAccess.remove_absolute(Events.career_path)
	quit(0 if ok else 1)


func _check(what: String, good: bool) -> bool:
	print("  %s %s" % ["ok  " if good else "FAIL", what])
	return good


func _medals() -> bool:
	print("medals by time survived")
	var limits := {"gold": 720, "silver": 600, "bronze": 360}
	return _check("359 s none, 360 bronze, 600 silver, 719 silver, 720 gold", [359.0, 360.0, 600.0, 719.0, 720.0].map(
			func(x): return Events.medal_for_survival(x, limits)) == ["", "bronze", "silver", "silver", "gold"])


# --- One seed, one run ---


## Rides a scripted lap, 12 m/s round a 400 m circle, until the zombies win.
func _lap_run(seed_value: int) -> Dictionary:
	var r = Survival.Run.new(MadeWorld.new(), seed_value)
	var game_t := 0.0
	while not r.dead and game_t < 1800.0:
		var dt: float = DT * r.speed
		game_t += dt
		var a := game_t * 12.0 / 400.0
		r.tick(dt, Vector3(cos(a), 0.0, sin(a)) * 400.0, Vector3(-sin(a), 0.0, cos(a)) * 12.0, true, 0.5, 0.3)
	return {"kills": r.kills, "level": r.level, "died_s": r.t, "bowled": r.bowled, "chests": r.chests, "weapons": r.weapons.size()}


func _same_seed() -> bool:
	print("one seed, one run")
	var t0 := Time.get_ticks_msec()
	var a := _lap_run(7)
	var b := _lap_run(7)
	var c := _lap_run(8)
	print("    seed 7: %s" % a)
	print("    seed 7 again: %s" % b)
	print("    seed 8: %s" % c)
	print("    3 runs in %.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0))
	var ok := _check("the same seed gives the same kills, level and time of death", a == b)
	ok = _check("another seed gives different ones", a.kills != c.kills and a.died_s != c.died_s) and ok
	return _check("each one dies in the swarm's run-up or the swarm", a.died_s < 1800.0 and c.died_s < 1800.0) and ok


# --- The spawner ---


## Health no zombie gets through, and a chest's heal doesn't cap.
func _tough(r) -> void:
	r.health = 1e12
	r.max_health = 1e12


func _at(r, pos: Vector3, vel: Vector3) -> void:
	r._pos = pos
	r._vel = vel
	r._speed = vel.length()


func _spawner() -> bool:
	print("the spawner")
	var ok := true
	var w := MadeWorld.new()
	var r = Survival.Run.new(w, 3)
	r.keep_spawns = true
	_at(r, Vector3.ZERO, Vector3.ZERO)
	for i in 8000:
		r.n = 0
		r._spawn_one(Survival.WALKER)
	var bins := PackedInt32Array()
	bins.resize(8)
	var low := INF
	var high := 0.0
	for s in r.spawns:
		var a: float = atan2(s.pos.z, s.pos.x)
		bins[int((a + PI) / TAU * 8.0) % 8] += 1
		var d := Vector2(s.pos.x, s.pos.z).length()
		low = minf(low, d)
		high = maxf(high, d)
	var off := 0.0
	for b in bins:
		off = maxf(off, absf(b / 1000.0 - 1.0))
	ok = _check("at rest, 8000 spawns in 8 sectors %s: at most %.1f %% off even" % [bins, off * 100.0], off < 0.1) and ok
	ok = _check("all on the ring, %.1f to %.1f m (40 to 70)" % [low, high], low >= 40.0 and high <= 70.0) and ok
	for ms in [5.0, 10.0, 20.0]:
		r.spawns.clear()
		_at(r, Vector3.ZERO, Vector3(ms, 0.0, 0.0))
		for i in 4000:
			r.n = 0
			r._spawn_one(Survival.WALKER)
		var ahead := 0
		var behind := 0
		for s in r.spawns:
			var f: float = s.pos.x / Vector2(s.pos.x, s.pos.z).length()
			ahead += 1 if f > 0.0 else 0
			behind += 1 if f < -0.5 else 0
		print("    at %.0f m/s: %.0f %% ahead of the rider, %.0f %% in the 120 deg behind" % [ms, ahead / 40.0, behind / 40.0])
		if ms == 20.0:
			ok = _check("at 20 m/s most spawns are ahead", ahead / 4000.0 > 0.8) and ok
	# Water and roofs: half the ring is water, a block of it roofs, and a corner off the map.
	w.water = [Rect2(-100.0, 0.0, 200.0, 100.0)]
	w.roofs = [Rect2(-100.0, -100.0, 100.0, 50.0)]
	w.off_map = Rect2(0.0, -100.0, 100.0, 50.0)
	r.spawns.clear()
	_at(r, Vector3.ZERO, Vector3.ZERO)
	for i in 4000:
		r.n = 0
		r._spawn_one(Survival.WALKER)
	var wrong := 0
	for s in r.spawns:
		var q := Vector2(s.pos.x, s.pos.z)
		wrong += 1 if w.water[0].has_point(q) or w.roofs[0].has_point(q) or w.off_map.has_point(q) else 0
	ok = _check("of 4000 tries, %d land; rejected %d on water, %d on roofs, %d off the map; %d wrong" % [r.spawns.size(), r.stats.water, r.stats.roof,
			r.stats.hole, wrong], wrong == 0 and r.stats.water > 0 and r.stats.roof > 0 and r.stats.hole > 0) and ok
	# The cap, at the swarm's fastest, and the waves growing up to it.
	var sizes := []
	var c = Survival.Run.new(MadeWorld.new(), 4)
	for m in 11:
		c.t = m * 60.0
		sizes.append(c.wave_size())
	ok = _check("the waves grow, one a minute: %s" % [sizes], sizes[0] < sizes[3] and sizes[3] < sizes[9] and sizes[9] == Survival.CAP) and ok
	var most := 0
	c.t = 900.0
	_tough(c)
	for i in 3600:
		c.tick(DT, Vector3(i * 0.2, 0.0, 0.0), Vector3(12.0, 0.0, 0.0), true, 0.5, 0.0)
		most = maxi(most, c.n)
	ok = _check("the cap holds: at most %d alive, 5:00 into the swarm" % most, most == Survival.CAP) and ok
	# Past 120 m behind they go back on the ring; ahead they don't.
	var e = Survival.Run.new(MadeWorld.new(), 5)
	e.spawning = false
	var behind_i: int = e._add(Survival.WALKER, -130.0, 0.0, 0.0)
	var ahead_i: int = e._add(Survival.WALKER, 130.0, 0.0, 0.0)
	_at(e, Vector3.ZERO, Vector3(20.0, 0.0, 0.0))
	e._leg(behind_i)
	e._leg(ahead_i)
	var back := Vector2(e.x[behind_i], e.z[behind_i]).length()
	ok = _check("130 m behind it is back on the ring, %.0f m off; 130 m ahead it stays" % back,
			back <= Survival.RING_MAX_M and e.stats.recycled == 1 and e.x[ahead_i] == 130.0) and ok
	# Elites at 3, 6 and 9 minutes, each with a chest in it.
	var el = Survival.Run.new(MadeWorld.new(), 6)
	_tough(el)
	var seen := []
	while el.t < 560.0:
		el.tick(DT, Vector3.ZERO, Vector3.ZERO, true, 0.0, 0.0)
		for i in el.n:
			if el.kind[i] == Survival.ELITE and not seen.has(el._elite_i):
				seen.append(el._elite_i)
		if el.offer.size() > 0:
			el.choose(0)
	return _check("an elite came at each of 3:00, 6:00 and 9:00 (%d of %d spawned), %d chests opened" % [el._elite_i, Survival.ELITES_S.size(), el.chests],
			el._elite_i == 3 and seen.size() >= 1) and ok


func _walls() -> bool:
	print("zombies and walls, made ones")
	var ok := true
	var w := MadeWorld.new()
	# A 40 m block between the zombies and the rider, and a cup open away from the rider.
	w.walls = [Rect2(-20.0, -20.0, 40.0, 40.0)]
	var r = Survival.Run.new(w, 11)
	r.spawning = false
	r.weapons = {}  # every one of them gets there
	_tough(r)
	for i in 24:
		var a := float(i) / 24.0 * PI - PI / 2.0
		r._add(i % 3, -45.0 * cos(a), 0.0, 45.0 * sin(a))
	var rider := Vector3(45.0, 0.0, 0.0)
	var was_in := 0
	var ticks := 3600
	for i in ticks:
		r.tick(DT, rider, Vector3.ZERO, true, 0.0, 0.0)
		for k in r.n:
			was_in += 1 if w.inside(r.x[k], r.z[k]) else 0
	var round_it := 0
	var beside := 0
	for k in r.n:
		var d := Vector2(r.x[k] - rider.x, r.z[k] - rider.z).length()
		round_it += 1 if d < 3.0 else 0
		beside += 1 if d >= 3.0 else 0
	ok = _check("24 walk at a 40 m block with the rider behind it: %d round it, %d beside it, %d zombie-ticks inside" % [round_it, beside, was_in],
			was_in == 0 and round_it + beside == 24 and round_it >= 20) and ok
	var cup := MadeWorld.new()
	cup.walls = [Rect2(-20.0, -20.0, 2.0, 40.0), Rect2(-20.0, -20.0, 40.0, 2.0), Rect2(-20.0, 18.0, 40.0, 2.0)]
	var c = Survival.Run.new(cup, 12)
	c.spawning = false
	c.weapons = {}
	_tough(c)
	for i in 12:
		c._add(i % 3, 0.0 + i * 1.5 - 8.0, 0.0, -10.0 + i * 1.7)
	var cup_in := 0
	for i in ticks:
		c.tick(DT, Vector3(-60.0, 0.0, 0.0), Vector3.ZERO, true, 0.0, 0.0)
		for k in c.n:
			cup_in += 1 if cup.inside(c.x[k], c.z[k]) else 0
	return _check("12 in a cup open away from the rider: %d zombie-ticks inside a wall" % cup_in, cup_in == 0) and ok


# --- The guns ---


## The share of rifle shots that hit a walker at this range and heart rate, the aim on its chest, over
## the sway's wander on several seeds.
func _hit_rate(bpm: float, range_m: float) -> float:
	var hits := 0
	var shots := 0
	for sd in 3:
		var r = Survival.Run.new(MadeWorld.new(), 200 + sd)
		r.spawning = false
		r._add(Survival.WALKER, range_m, 0.0, 0.0)
		r.hp[0] = 1e12
		r.heart.bpm = bpm
		_at(r, Vector3.ZERO, Vector3.ZERO)
		for i in 1200:
			for k in 13:  # a shot about every 0.2 s, so that the slow sines are sampled across their swing
				r.sway.advance(DT, bpm, "standing", false)
			shots += 1
			hits += r._shoot_at(0, 200.0, 0, 0.0, "rifle")
	return 100.0 * hits / shots


func _hit_table() -> bool:
	print("hit rate on a walker, by heart rate and range (0.5 m wide; game value AIM_SCALE %.1f, AIM_HEART %.2f)" % [Survival.AIM_SCALE, Survival.AIM_HEART])
	var ranges := [10.0, 20.0, 30.0, 50.0, 70.0]
	var head := "    bpm"
	for m in ranges:
		head += "   %3.0f m" % m
	print(head)
	var at_30 := {}
	for bpm in [Biathlon.HR_REST, 95.0, 127.0, 163.0, Biathlon.HR_MAX]:
		var row := "    %3.0f" % bpm
		for m in ranges:
			var rate := _hit_rate(bpm, m)
			row += "   %3.0f %%" % rate
			if m == 30.0:
				at_30[bpm] = rate
		print(row)
	var rest: float = at_30[Biathlon.HR_REST]
	var top: float = at_30[Biathlon.HR_MAX]
	return _check("at 30 m: %.0f %% at rest (about 90), %.0f %% at maximum heart rate (about 60)" % [rest, top],
			absf(rest - 90.0) <= 4.0 and absf(top - 60.0) <= 4.0)


## A run with no spawner, no aim error and the rider at the origin, going along +x at ms.
func _range(ms := 0.0):
	var r = Survival.Run.new(MadeWorld.new(), 21)
	r.spawning = false
	r.aim_off = true
	_at(r, Vector3.ZERO, Vector3(ms, 0.0, 0.0))
	return r


func _weapons() -> bool:
	print("each weapon against a fixed crowd")
	var ok := true
	# The rifle: three walkers in a line. The nearest takes it, and pierce goes on through.
	var r = _range()
	for m in [10.0, 12.0, 14.0]:
		r._add(Survival.WALKER, m, 0.0, 0.0)
	r._add(Survival.WALKER, 0.0, 0.0, 8.0)
	r._build_hash()
	r.fire_rifle()
	ok = _check("rifle, level 1: 8 m off to the side is nearest, and it alone is hit, %s" % [r.hp.slice(0, 4)],
			r.hp[3] <= 0.0 and r.hp[0] == 10.0 and r.hp[1] == 10.0) and ok
	r = _range()
	r.weapons.rifle = 3
	for m in [10.0, 12.0, 14.0]:
		r._add(Survival.WALKER, m, 0.0, 0.0)
	r._build_hash()
	var cd1: float = _range().stat("rifle", "cooldown")
	r.fire_rifle()
	ok = _check("rifle, level 3: pierce 1 takes the first two of a line, %s; rate %.2f s from %.2f s" % [r.hp.slice(0, 3), r.stat("rifle", "cooldown"), cd1],
			r.hp[0] <= 0.0 and r.hp[1] <= 0.0 and r.hp[2] == 10.0 and r.stat("rifle", "cooldown") < cd1) and ok
	r = _range()
	r._add(Survival.WALKER, 51.0, 0.0, 0.0)
	r._build_hash()
	ok = _check("rifle: nothing to shoot past its 50 m", not r.fire_rifle()) and ok
	# The sniper: past the walkers in its line to the toughest, and through them all.
	r = _range()
	r.weapons.sniper = 1
	for m in [10.0, 20.0]:
		r._add(Survival.WALKER, m, 0.0, 0.0)
	r._add(Survival.WALKER, 20.0, 0.0, 6.0)
	r._add(Survival.ELITE, 90.0, 0.0, 0.0)
	r.hp[3] = 500.0
	r._build_hash()
	r.fire_sniper()
	ok = _check("sniper: at the elite at 90 m, damage %.0f, through the two in its line, %s" % [r.stat("sniper", "damage"), r.hp.slice(0, 4)],
			r.hp[3] == 450.0 and r.hp[0] <= 0.0 and r.hp[1] <= 0.0 and r.hp[2] == 10.0) and ok
	# The avalauncher: at the thickest crowd, and all within its blast.
	r = _range()
	r.weapons.avalauncher = 1
	for i in 6:
		r._add(Survival.WALKER, 30.0 + i * 0.5, 0.0, 1.0)
	r._add(Survival.WALKER, 30.0, 0.0, 12.0)  # outside the blast
	r._add(Survival.WALKER, 8.0, 0.0, 0.0)    # too close to lob at
	for i in r.n:
		r.hp[i] = 100.0
	r._build_hash()
	r.fire_avalauncher()
	var aimed := Vector2(r.shells[0].x, r.shells[0].z)
	r._shell_tick(1.0)
	var still: bool = r.hp.slice(0, 6) == PackedFloat32Array([100.0, 100.0, 100.0, 100.0, 100.0, 100.0])
	r._shell_tick(0.3)
	var crowd := 0
	for i in 6:
		crowd += 1 if r.hp[i] == 75.0 else 0
	ok = _check("avalauncher: lobbed at the crowd at (%.1f, %.1f), landing after %.1f s, 25 to %d of 6 in its 5 m; %.0f and %.0f outside" % [aimed.x, aimed.y,
			Survival.WEAPONS.avalauncher.flight, crowd, r.hp[6], r.hp[7]], still and crowd == 6 and r.hp[6] == 100.0 and r.hp[7] == 100.0) and ok
	# The rooster tail: behind only, stronger with speed and in a carve.
	var rows := []
	for row in [[20.0, 0.0, 1.44], [20.0, 1.0, 7.2], [10.0, 0.0, 0.72]]:
		r = _range(row[0])
		r.weapons.rooster = 1
		r._add(Survival.WALKER, -5.0, 0.0, 0.0)  # behind
		r._add(Survival.WALKER, 5.0, 0.0, 0.0)   # ahead
		r._add(Survival.WALKER, 0.0, 0.0, 5.0)   # beside
		for i in r.n:
			r.hp[i] = 100.0
		r._build_hash()
		r.fire_rooster(true, row[1])
		rows.append(100.0 - r.hp[0])
		ok = ok and absf(100.0 - r.hp[0] - row[2]) < 1e-3 and r.hp[1] == 100.0 and r.hp[2] == 100.0
	ok = _check("rooster tail: %.2f behind at 20 m/s, %.2f in a full carve, %.2f at 10 m/s; none ahead or beside" % rows, ok) and ok
	r = _range(20.0)
	r.weapons.rooster = 1
	r._add(Survival.WALKER, -13.5, 0.0, 0.0)  # its 6 + 0.4 x 20 = 14 m
	r._add(Survival.WALKER, -14.5, 0.0, 0.0)
	r._build_hash()
	r.fire_rooster(true, 0.0)
	var walked: bool = r.hp[0] < 10.0 and r.hp[1] == 10.0
	var in_air: bool = not r.fire_rooster(false, 1.0)
	r = _range(4.0)
	ok = _check("rooster tail: reaches 14 m at 20 m/s and not 14.5; off the snow or under 5 m/s it throws nothing",
			walked and in_air and not r.fire_rooster(true, 1.0)) and ok
	# The passives.
	r = _range()
	r.passives = {"damage": 2, "rate": 3, "projectiles": 1, "pickup": 5}
	for m in [10.0, 12.0]:
		r._add(Survival.WALKER, m, 0.0, 5.0 * (m - 10.0))
		r.hp[r.n - 1] = 100.0
	r._build_hash()
	r.fire_rifle()
	ok = _check("passives: damage 13 for 10 at level 2, cooldown %.3f s at level 3, a second target with projectiles (%s), pickup %.0f m at level 5" % [
			r.stat("rifle", "cooldown"), r.hp.slice(0, 2), r.pickup_m()], is_equal_approx(r.hp[0], 87.0) and is_equal_approx(r.hp[1], 87.0)
			and is_equal_approx(r.stat("rifle", "cooldown"), 0.8 / 1.3) and r.pickup_m() == 45.0) and ok
	var hurt = _range()
	hurt.passives = {"max_health": 1}
	hurt._apply({"id": "max_health", "type": "passive", "level": 2})
	return _check("max health: +20, to %.0f of %.0f" % [hurt.health, hurt.max_health], hurt.max_health == 120.0 and hurt.health == 120.0) and ok


func _touching() -> bool:
	print("touching")
	var ok := true
	# A pass at 10 m/s through a walker, against standing in one.
	var past = _range(10.0)
	past._add(Survival.WALKER, 5.0, 0.0, 0.0)
	for i in 60:
		var px := i * DT * 10.0
		past.vx[0] = 0.0
		_at(past, Vector3(px, 0.0, 0.0), Vector3(10.0, 0.0, 0.0))
		past._build_hash()
		past._contact(DT)
	var stand = _range()
	stand._add(Survival.WALKER, 0.5, 0.0, 0.0)
	for i in 60:
		stand._build_hash()
		stand._contact(DT)
	ok = _check("a pass at 10 m/s costs %.2f health, a second stood in one %.2f" % [100.0 - past.health, 100.0 - stand.health],
			100.0 - past.health < 0.5 and is_equal_approx(100.0 - stand.health, Survival.KIND_DPS[Survival.WALKER])) and ok
	var fast = _range(20.0)
	fast._add(Survival.WALKER, 0.5, 0.0, 0.0)
	fast._add(Survival.RUNNER, 0.0, 0.0, 0.5)
	fast._build_hash()
	fast._contact(DT)
	fast._sweep()
	ok = _check("above 15 m/s a walker is bowled over, for a kill; a runner isn't", fast.kills == 1 and fast.bowled == 1 and fast.n == 1 and fast.kind[0] == Survival.RUNNER) and ok
	var crowd = _range()
	for i in 20:
		crowd._add(Survival.WALKER, 0.1 * cos(i), 0.0, 0.1 * sin(i))
	crowd._build_hash()
	crowd._contact(1.0)
	ok = _check("20 on top of the rider cost what %d do" % Survival.TOUCH_MAX, is_equal_approx(100.0 - crowd.health, Survival.TOUCH_MAX * Survival.KIND_DPS[Survival.WALKER])) and ok
	var over = _range()
	over._add(Survival.WALKER, 0.2, 5.0, 0.0)
	over._build_hash()
	over._contact(1.0)
	ok = _check("5 m over them, as on a deck or in the air, the rider isn't touched", over.health == 100.0) and ok
	# Kills drop XP, and it comes to the rider within the pickup radius; a med kit heals up to the max.
	var drop = _range()
	drop._add(Survival.WALKER, 4.0, 0.0, 0.0)
	drop._hurt(0, 100.0)
	drop._sweep()
	for i in 60:
		drop._drop_tick(DT)
	ok = _check("a kill's gem 4 m off comes to the rider: %d XP, %d left on the ground" % [drop.xp, drop.dn], drop.xp == 1 and drop.dn == 0 and drop.kills == 1) and ok
	var left = _range()
	left._drop(Survival.GEM, 30.0, 0.0, 0.0, 1)
	for i in 60:
		left._drop_tick(DT)
	ok = _check("one 30 m off stays there", left.xp == 0 and left.dn == 1) and ok
	var med = _range()
	med.health = 50.0
	med._drop(Survival.MED, 1.0, 0.0, 0.0, 1)
	med._drop_tick(DT)
	ok = _check("a med kit heals %.0f, the only healing there is but a chest and first aid" % (med.health - 50.0), med.health == 50.0 + Survival.MED_HEAL) and ok
	var elite = _range()
	elite._add(Survival.ELITE, 45.0, 0.0, 0.0)
	elite._hurt(0, 1e6)
	elite._sweep()
	for i in 120:
		elite._drop_tick(DT)
	return _check("an elite killed 45 m off leaves %d chest: it comes to the rider, %d opened, %d choice owed" % [1, elite.chests, elite.pending],
			elite.chests == 1 and elite.pending >= 1) and ok


# --- Level-ups ---


func _levels() -> bool:
	print("level-ups")
	var ok := true
	var r = _range()
	r.add_xp(r.xp_needed())
	ok = _check("enough XP is a level, %d" % r.level, r.level == 2 and r.pending == 1) and ok
	r.tick(DT, Vector3.ZERO, Vector3.ZERO, true, 0.0, 0.0)
	var names := []
	for c in r.offer:
		names.append(c.name)
	ok = _check("it offers three different choices: %s" % ", ".join(PackedStringArray(names)), r.offer.size() == 3 and names[0] != names[1] and names[1] != names[2] and names[0] != names[2]) and ok
	ok = _check("time slows to %.0f %%; the world goes on" % (r.speed * 100.0), r.speed == Survival.SLOW) and ok
	var game_t := 0.0
	var real_t := 0.0
	var want: Dictionary = r.offer[0]
	while not r.offer.is_empty() and real_t < 10.0:
		var dt: float = DT * r.speed
		r.tick(dt, Vector3.ZERO, Vector3.ZERO, true, 0.0, 0.0)
		game_t += dt
		real_t += DT
	ok = _check("no key: the first is picked after %.2f s, %.2f s of game time; %s; time back to %.0f %%" % [real_t, game_t, want.name, r.speed * 100.0],
			absf(real_t - Survival.OFFER_S) < 0.1 and absf(game_t - Survival.OFFER_S * Survival.SLOW) < 0.1 and r.speed == 1.0
			and (r.weapons.get(want.id, 0) if want.type == "weapon" else r.passives.get(want.id, 0)) >= 1) and ok
	# A key takes the choice it names, at once.
	var k = _range()
	k.add_xp(k.xp_needed())
	k.tick(DT, Vector3.ZERO, Vector3.ZERO, true, 0.0, 0.0)
	var second: Dictionary = k.offer[1]
	k.choose(1)
	ok = _check("a key takes its choice at once, %s; time back to full" % second.name, k.offer.is_empty() and k.speed == 1.0
			and (k.weapons.get(second.id, 0) if second.type == "weapon" else k.passives.get(second.id, 0)) == 1) and ok
	# With the slots full only what is held comes up.
	var f = _range()
	f.weapons = {"rifle": 1, "sniper": 1, "avalauncher": 1, "rooster": 1}
	f.passives = {"damage": 1, "rate": 1, "projectiles": 1, "pickup": 1}
	var strays := 0
	var all_three := true
	for i in 200:
		var o: Array = f.make_offer()
		all_three = all_three and o.size() == 3
		for c in o:
			strays += 0 if (f.weapons.has(c.id) or f.passives.has(c.id)) else 1
	ok = _check("slots full (%d weapons, %d passives): 200 offers of three, %d of something not held" % [Survival.WEAPON_SLOTS, Survival.PASSIVE_SLOTS, strays], strays == 0 and all_three) and ok
	# Slots fill from level-ups: before they are full, new ones come up.
	var fresh = _range()
	var new_seen := {}
	for i in 200:
		for c in fresh.make_offer():
			if c.level == 1:
				new_seen[c.id] = true
	ok = _check("slots free: all of the %d new weapons and passives come up" % new_seen.size(), new_seen.size() == Survival.WEAPONS.size() - 1 + Survival.PASSIVES.size()) and ok
	# Nothing beyond the last level; first aid fills in at the end, and with nothing left no slow time.
	var end = _range()
	end.weapons = {"rifle": 5, "sniper": 5, "avalauncher": 5, "rooster": 5}
	end.passives = {"damage": 5, "rate": 5, "projectiles": 5, "pickup": 4}
	var last: Array = end.make_offer()
	ok = _check("one upgrade left: %s and first aid" % last[0].name, last.size() == 2 and last[0].id == "pickup" and last[1].id == "first_aid") and ok
	end.passives.pickup = 5
	end.health = 50.0
	end.pending = 1
	end._next_offer()
	ok = _check("nothing left: first aid, %.0f health, and no choice to slow time for" % end.health, end.offer.is_empty() and end.speed == 1.0 and end.health == 50.0 + Survival.FIRST_AID_HEAL) and ok
	var dying = _range()
	dying.add_xp(dying.xp_needed() * 3)
	dying.tick(DT, Vector3.ZERO, Vector3.ZERO, true, 0.0, 0.0)
	var was_open: bool = not dying.offer.is_empty()
	dying.health = 0.0
	dying.tick(DT * dying.speed, Vector3.ZERO, Vector3.ZERO, true, 0.0, 0.0)
	ok = _check("death with a choice open: nothing left on offer, time back to full", was_open and dying.dead and dying.offer.is_empty() and dying.pending == 0 and dying.speed == 1.0) and ok
	var level_at_death: int = dying.level
	var xp_at_death: int = dying.xp
	dying.landed("clean", 20)
	ok = _check("a landing after death pays nothing: the level stays the one in the result", dying.level == level_at_death and dying.xp == xp_at_death) and ok
	# A put-back is paid outside a tick: one that takes the last of the health ends the run then, before a heal can.
	var backed = _range()
	backed.health = Survival.BACK_COST * 0.5
	backed.add_xp(backed.xp_needed() * 5)  # owed choices: a first aid would heal in the next tick
	backed.put_back()
	var dead_at_once: bool = backed.dead
	backed.tick(DT, Vector3.ZERO, Vector3.ZERO, true, 0.0, 0.0)
	ok = _check("a put-back to %.0f health ends the run at once (%s), and a heal after can't undo it (%.0f)" % [Survival.BACK_COST * -0.5, dead_at_once, backed.health],
			dead_at_once and backed.dead and backed.health == 0.0) and ok
	# Tricks pay XP.
	var paid := {}
	for result in ["clean", "hard", "stumble", "crash"]:
		var trick = _range()
		trick.landed(result, 2)
		paid[result] = trick.xp + _xp_below(trick)
	return _check("two tricks pay %d XP landed clean, %d hard, %d stumbled, %d crashed" % [paid.clean, paid.hard, paid.stumble, paid.crash],
			paid.clean == 2 * Survival.TRICK_XP and paid.hard == Survival.TRICK_XP and paid.stumble == Survival.TRICK_XP and paid.crash == 0) and ok


# --- The courses ---


func _line(title: String, from: Vector3, to: Vector3):
	var c = Course.new()
	c.name = title
	var n := int(from.distance_to(to) / 10.0)
	for i in n + 1:
		c.points.append(from.lerp(to, float(i) / n))
	c._measure()
	return c


func _courses() -> bool:
	print("courses in the logic")
	var ok := true
	var a = _line("A", Vector3(0.0, 1.0, 0.0), Vector3(350.0, 1.0, 0.0))
	var b = _line("B", Vector3(0.0, 1.0, 500.0), Vector3(250.0, 1.0, 500.0))
	var other = _line("Other", Vector3(0.0, 1.0, 1000.0), Vector3(100.0, 1.0, 1000.0))
	var r = Survival.Run.new(MadeWorld.new(), 31)
	r.spawning = false
	r.instant_pick = true
	r.add_courses([a, b, other], [a, b])
	var ride := func(pos: Vector3, vel := Vector3(10.0, 0.0, 0.0)) -> void:
		r.tick(DT, pos, vel, true, 0.0, 0.0)
	ride.call(Vector3(60.0, 1.0, 0.0))
	ride.call(Vector3(100.0, 1.0, 0.0))
	ok = _check("a checkpoint before its start banner pays nothing", r.checkpoints == 0) and ok
	ride.call(Vector3(2.0, 1.0, 0.0))
	ok = _check("through the start banner it is under way, with no count", r.tracks[0].started and r.t > 0.0) and ok
	var xp0: int = r.xp + _xp_below(r)
	ride.call(Vector3(100.0, 1.0, 3.0))
	ride.call(Vector3(100.0, 1.0, 3.0))
	ok = _check("the 100 m checkpoint pays %d XP, once" % Survival.CHECKPOINT_XP, r.checkpoints == 1 and r.xp + _xp_below(r) == xp0 + Survival.CHECKPOINT_XP) and ok
	ride.call(Vector3(200.0, 1.0, 400.0))
	ride.call(Vector3(150.0, 1.0, 40.0))
	ok = _check("leaving the line costs nothing: still under way, paid to 100 m", r.tracks[0].started and r.tracks[0].paid == 1 and r.backs == 0) and ok
	ride.call(Vector3(300.0, 1.0, 0.0))
	ride.call(Vector3(200.0, 1.0, 0.0))
	ok = _check("picked up at 300 m, it pays that one; the one skipped behind it doesn't", r.checkpoints == 2 and r.tracks[0].paid == 3) and ok
	var chests0: int = r.chests
	ride.call(Vector3(349.0, 1.0, 0.0))
	ok = _check("its finish pays a chest; the course is done", r.chests == chests0 + 1 and not r.tracks[0].started and r.courses_done == 1) and ok
	var clock0: float = r.t
	var stop_t := 0.0
	while r.shuttle_ready == null and stop_t < 5.0:
		ride.call(Vector3(349.0, 1.0, 0.0), Vector3.ZERO)
		stop_t += DT
	ok = _check("stopped in the marker %.2f s, the shuttle is ready, for %s" % [stop_t, r.shuttle_ready.name if r.shuttle_ready else "-"],
			absf(stop_t - Survival.SHUTTLE_S) < 0.05 and r.shuttle_ready == b and r.t > clock0) and ok
	r.moved()
	ride.call(Vector3(0.0, 1.0, 500.0), Vector3.ZERO)
	ok = _check("dropped at the next start, that course is under way", r.tracks[1].started) and ok
	# Moving through the marker isn't stopping; nor is a stop that is cut short.
	var s = Survival.Run.new(MadeWorld.new(), 32)
	s.spawning = false
	s.add_courses([a, b], [a, b])
	for i in 300:
		s.tick(DT, Vector3(349.0, 1.0, 0.0), Vector3(4.0, 0.0, 0.0), true, 0.0, 0.0)
	var moving: bool = s.shuttle_ready == null
	for i in 170:
		s.tick(DT, Vector3(349.0, 1.0, 0.0), Vector3.ZERO, true, 0.0, 0.0)
	s.tick(DT, Vector3(349.0, 1.0, 0.0), Vector3(4.0, 0.0, 0.0), true, 0.0, 0.0)
	for i in 100:
		s.tick(DT, Vector3(349.0, 1.0, 0.0), Vector3.ZERO, true, 0.0, 0.0)
	ok = _check("riding through the marker doesn't take it, and a stop cut short starts again", moving and s.shuttle_ready == null) and ok
	ok = _check("the last on the list wraps to its first; a course not on the list goes to its first", s.next_course(b) == a and s.next_course(other) == a) and ok
	var q = Survival.Run.new(MadeWorld.new(), 33)
	q.add_courses([a, b, other], [a, b])
	var near: Dictionary = q.nearest_start(Vector3(0.0, 0.0, 400.0))
	return _check("the pointer names the nearest start, %s at %.0f m" % [near.name, near.m], near.name == "B" and near.m == 100.0 and near.dir.z > 0.99) and ok


## The XP spent on levels so far, so that a sum of XP doesn't care where a level fell.
func _xp_below(r) -> int:
	var sum := 0
	for l in range(1, r.level):
		sum += Survival.Run.xp_to_next(l)
	return sum


# --- On the city ---


func _scene() -> Node3D:
	var scene: Node3D = load("res://seattle.tscn").instantiate()
	get_root().add_child(scene)
	return scene


func _event(ride: Node) -> Dictionary:
	for x in ride.events_data.events:
		if x.id == EVENT_ID:
			return x
	return {}


func _city() -> bool:
	print("spawns on the city")
	var ok := true
	var scene := _scene()
	for i in 5:
		await physics_frame
	var ride: Node = scene.get_node("Ride")
	var terrain: Node = scene.get_node("Terrain3D")
	var space: PhysicsDirectSpaceState3D = ride.rider.get_world_3d().direct_space_state
	var world = Survival.CityWorld.new(terrain, space, Survival.sound_y(scene))  # as ride.gd builds it
	# On the shore at Alki and at the piers, each found by walking west from its run's finish to the water
	# and stepping back; and among the towers at Smith Tower.
	var alki: Vector3 = _shore(world, terrain, ride.course_named("Admiral to Alki Beach").points[-1])
	var piers: Vector3 = _shore(world, terrain, ride.course_named("Pike Street to the piers").points[-1])
	var tower: Vector3 = ride.course_named("First Hill to Smith Tower").points[-1]
	tower.y = terrain.data.get_height(tower)
	for place in [["Alki shore", alki, "water"], ["the piers", piers, "water"], ["Smith Tower", tower, "roof"]]:
		var r = Survival.Run.new(world, 41)
		r.keep_spawns = true
		_at(r, place[1], Vector3.ZERO)
		for i in 1500:
			r.n = 0
			r._spawn_one(Survival.WALKER)
		var wet := 0
		var roofed := 0
		var q := PhysicsRayQueryParameters3D.new()
		for s in r.spawns:
			q.from = s.pos + Vector3.UP * 300.0
			q.to = s.pos + Vector3.DOWN
			q.collision_mask = 4  # the Sound's collider lies under all the land too, so water counts over the feet
			var w := space.intersect_ray(q)
			wet += 1 if (not w.is_empty() and w.position.y > s.pos.y) else 0
			q.collision_mask = 1
			var hit := space.intersect_ray(q)
			roofed += 1 if (not hit.is_empty() and hit.position.y > s.pos.y + Survival.ROOF_M) else 0
		ok = _check("%s: of 1500 tries %d land, %d rejected on water, %d on roofs, %d off the map; by rays of the test's own, %d on water and %d on a roof" % [place[0],
				r.spawns.size(), r.stats.water, r.stats.roof, r.stats.hole, wet, roofed],
				wet == 0 and roofed == 0 and r.spawns.size() > 0 and r.stats[place[2]] > 0) and ok
	ok = _at_the_shore(world, alki, _water_y(space, alki.x - 80.0, alki.z)) and ok
	ok = _real_wall(world, terrain) and ok
	ok = _budget(terrain, space, Survival.sound_y(scene)) and ok  # the level as ride.gd gives its world
	scene.queue_free()
	await process_frame
	return ok


func _budget_only() -> bool:
	var scene := _scene()
	for i in 5:
		await physics_frame
	var terrain: Node = scene.get_node("Terrain3D")
	var space: PhysicsDirectSpaceState3D = scene.get_node("Ride").rider.get_world_3d().direct_space_state
	var ok := _budget(terrain, space, Survival.sound_y(scene))
	scene.queue_free()
	await process_frame
	return ok


## Zombies walking at a rider out on the water stop at the shore, on the map's real ground.
func _at_the_shore(world, shore: Vector3, level: float) -> bool:
	print("zombies and the shore")
	var r = Survival.Run.new(world, 45)
	r.spawning = false
	r.weapons = {}
	_tough(r)
	for i in 20:
		var z: float = shore.z + (i - 10) * 3.0
		var h: float = world.height(shore.x + 20.0, z)
		if not is_nan(h) and world.spot(shore.x + 20.0, h, z) == 0:
			r._add(i % 3, shore.x + 20.0, h, z)
	var rider := Vector3(shore.x - 80.0, level, shore.z)
	var lowest := INF
	var got_wet := 0
	for i in 1800:
		r.tick(DT, rider, Vector3.ZERO, true, 0.0, 0.0)
		for k in r.n:
			lowest = minf(lowest, r.y[k])
			got_wet += 1 if r.y[k] < level else 0
	return _check("%d walk at a rider 80 m out on the Sound for 30 s: their feet at %.2f m at the lowest, the water at %.2f m, %d zombie-ticks under it" % [r.n, lowest, level, got_wet],
			r.n > 5 and got_wet == 0 and not is_nan(level))


## The water's surface a ray down meets at (x, z), or NAN.
func _water_y(space: PhysicsDirectSpaceState3D, x: float, z: float) -> float:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 500.0, z), Vector3(x, -500.0, z), 4))
	return NAN if hit.is_empty() else hit.position.y


## A place 30 m back from the water, west of from; the test fails on a place with no water in reach.
func _shore(world, terrain: Node, from: Vector3) -> Vector3:
	var p := from
	for i in 150:
		p.x -= 20.0
		var h: float = terrain.data.get_height(p)
		if not is_nan(h) and world.spot(p.x, h, p.z) == 1:
			p.x += 30.0
			p.y = terrain.data.get_height(p)
			return p
	return from


## A real building: zombies walk at it with the rider on its far side.
func _real_wall(world, terrain: Node) -> bool:
	print("zombies and a real building")
	var center := Vector3.ZERO
	var found := false
	# The first block of roof at least 24 m across around Smith Tower, on open ground on both sides.
	var gx := -188.0 - 300.0
	while gx < -188.0 + 300.0 and not found:
		var gz := -635.0 - 300.0
		while gz < -635.0 + 300.0 and not found:
			var h: float = terrain.data.get_height(Vector3(gx, 0.0, gz))
			var all_roof := true
			for off in [Vector2.ZERO, Vector2(12.0, 0.0), Vector2(-12.0, 0.0), Vector2(0.0, 12.0), Vector2(0.0, -12.0)]:
				all_roof = all_roof and world.spot(gx + off.x, h, gz + off.y) == 2
			if all_roof and world.spot(gx - 45.0, h, gz) == 0 and world.spot(gx + 45.0, h, gz) == 0:
				center = Vector3(gx, h, gz)
				found = true
			gz += 8.0
		gx += 8.0
	if not found:
		return _check("no block found round Smith Tower to test with", false)
	var r = Survival.Run.new(world, 44)
	r.spawning = false
	r.weapons = {}
	_tough(r)
	var starts := 0
	for i in 18:
		var a := (float(i) / 18.0 - 0.5) * PI * 0.9
		var sx: float = center.x - 45.0 * cos(a)
		var sz: float = center.z + 45.0 * sin(a)
		var sh: float = terrain.data.get_height(Vector3(sx, 0.0, sz))
		if not is_nan(sh) and world.spot(sx, sh, sz) == 0:
			r._add(i % 3, sx, sh, sz)
			starts += 1
	var rider := Vector3(center.x + 45.0, terrain.data.get_height(Vector3(center.x + 45.0, 0.0, center.z)), center.z)
	var was_in := 0
	var ticks := 3600
	for i in ticks:
		r.tick(DT, rider, Vector3.ZERO, true, 0.0, 0.0)
		if i % 6 == 0:
			for k in r.n:
				var h: float = terrain.data.get_height(Vector3(r.x[k], 0.0, r.z[k]))
				was_in += 1 if world.spot(r.x[k], h, r.z[k]) == 2 else 0
	var round_it := 0
	var beside := 0
	for k in r.n:
		var d := Vector2(r.x[k] - rider.x, r.z[k] - rider.z).length()
		round_it += 1 if d < 4.0 else 0
		beside += 1 if d >= 4.0 else 0
	return _check("%d walk at the block at (%.0f, %.0f) for 60 s, the rider behind it: %d round it, %d stopped short of it, %d checks found one under a roof" % [starts, center.x, center.z,
			round_it, beside, was_in], starts >= 6 and was_in == 0 and round_it + beside == starts)


## What the simulation costs a tick with the cap alive and every weapon at its last level, against the
## real map: on the playfield with the crowd round the rider, then with the rider riding at 15 m/s. The
## budget is that cost on a quiet machine, and a busy one stretches a tick's wall-clock time (G5): some
## ticks lose the core part way through and run 10 to 50 ms, and for stretches of a few ticks the process
## runs about 2.3 times slower. So the same run, one seed and one setup, is timed BUDGET_RUNS times over,
## one after another, and each tick keeps its least time of the passes: a busy stretch would have to fall on
## that tick in every pass, a third of a second apart. That least time is held to the budget as it reads,
## on average and at the 99th percentile. Then the same with a slowdown inside the timed tick, which must
## fail. `-- budget probe=45/1,90/10` also prints the budget's verdict on those slowdowns: 45 more hash
## builds on every tick, 90 on every 10th.
func _budget(terrain: Node, space: PhysicsDirectSpaceState3D, level: float) -> bool:
	print("the cost of a tick at the cap (budget %.1f ms of 16.7 ms): each tick's least time of %d passes of one run" % [BUDGET_MS, BUDGET_RUNS])
	var ok := true
	var at := Vector3(-4030.0, 0.0, 2088.0)
	at.y = terrain.data.get_height(at)
	for ms in [0.0, 15.0]:
		var d := _time_ticks(terrain, space, level, at, ms, 0, 1)
		print("    at %2.0f m/s, one pass alone: %.3f ms a tick on average, %.3f at the 99th percentile, %.3f at most" % [ms, d.one.mean, d.one.p99, d.one.max])
		ok = _check("at %2.0f m/s, %.0f alive on average, %d shots in 20 s: a tick's least of %d passes %.3f ms on average, %.3f at the 99th percentile and %.3f at most" % [ms,
				d.alive, d.shots, BUDGET_RUNS, d.least.mean, d.least.p99, d.least.max], _within(d) and d.alive >= Survival.CAP * 0.9 and d.same) and ok
	var slow := _time_ticks(terrain, space, level, at, 0.0, SLOW_HASHES, 1)
	ok = _check("with %d more hash builds in each timed tick: %.3f ms a tick on average and %.3f at the 99th percentile, over the budget" % [
			SLOW_HASHES, slow.least.mean, slow.least.p99], slow.same and not _within(slow)) and ok
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("probe="):
			continue
		for case in arg.trim_prefix("probe=").split(","):
			var hashes := int(case.get_slice("/", 0))
			var every := maxi(int(case.get_slice("/", 1)), 1)
			var p := _time_ticks(terrain, space, level, at, 0.0, hashes, every)
			print("    probe, %d more hash builds on every %d tick%s: %.3f ms on average and %.3f at the 99th percentile (one pass alone %.3f): %s%s" % [hashes, every,
					"" if every == 1 else "s", p.least.mean, p.least.p99, p.one.p99, "within the budget" if _within(p) else "over the budget", "" if p.same else ", the passes differed"])
	return ok


## One run at the cap at ms m/s, timed BUDGET_RUNS times over from the same start, each pass with a map
## of its own so that nothing one pass leaves behind in it makes the next cheaper. extra: as many more of
## the run's hash builds inside the timed tick, on every tick whose index divides by every.
func _time_ticks(terrain: Node, space: PhysicsDirectSpaceState3D, level: float, at: Vector3, ms: float, extra: int, every: int) -> Dictionary:
	var one := PackedFloat64Array()    # the first pass's ticks: what one run alone times
	var least := PackedFloat64Array()  # each tick's least time of the passes
	least.resize(1200)
	least.fill(INF)
	var alive := 0
	var shots := 0
	var end := []  # each pass's last state: they must match, or the least time means nothing
	for c in BUDGET_RUNS:
		var r = Survival.Run.new(Survival.CityWorld.new(terrain, space, level), 51)
		r.t = 560.0
		_tough(r)
		r.instant_pick = true
		r.weapons = {"rifle": 5, "sniper": 5, "avalauncher": 5, "rooster": 5}
		r.passives = {"damage": 5, "rate": 5, "projectiles": 5, "pickup": 5}
		var pos := at
		var vel := Vector3(0.0, 0.0, -ms)
		while r.n < Survival.CAP:  # the cap, spawned at once, and given time to walk in
			_at(r, pos, Vector3.ZERO)
			r._spawn_one(r._pick_kind())
		for k in r.n:
			r.hp[k] = 1e9
		var settle := 900 if ms == 0.0 else 60
		for i in settle:
			pos += vel * DT
			pos.y = terrain.data.get_height(pos)
			r.tick(DT, pos, vel, true, 0.5, 0.2)
			for k in r.n:
				r.hp[k] = 1e9
		var shots0: int = r.stats.shots
		for i in 1200:
			pos += vel * DT
			var h: float = terrain.data.get_height(pos)
			if not is_nan(h):
				pos.y = h
			var t0 := Time.get_ticks_usec()
			r.tick(DT, pos, vel, true, 0.5, 0.2)
			if i % every == 0:
				for e in extra:
					r._build_hash()
			var took := (Time.get_ticks_usec() - t0) / 1000.0
			least[i] = minf(least[i], took)
			if c == 0:
				one.append(took)
				alive += r.n
		if c == 0:
			shots = r.stats.shots - shots0
		end.append([r.n, r.kills, r.stats.shots, r.x])
	var same := true
	for e in end:
		same = same and e == end[0]
	return {"one": _spread(one), "least": _spread(least), "alive": float(alive) / one.size(), "shots": shots, "same": same}


func _spread(xs: PackedFloat64Array) -> Dictionary:
	var s := xs.duplicate()
	s.sort()
	var sum := 0.0
	for x in s:
		sum += x
	return {"mean": sum / s.size(), "p99": s[int(s.size() * 0.99)], "max": s[-1]}


## Within the budget: a tick's least time of the passes, on average and at the 99th percentile.
func _within(d: Dictionary) -> bool:
	return d.least.mean <= BUDGET_MS and d.least.p99 <= BUDGET_MS


## Every script variable of the rider and its profile, as text.
func _fields(rider: Node) -> Dictionary:
	var out := {}
	for owner_of in [rider, rider.profile]:
		for p in owner_of.get_property_list():
			if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				var v = owner_of.get(p.name)
				out["%s.%s" % [owner_of.get_class(), p.name]] = str(v.get_instance_id()) if v is Object else var_to_str(v)
	for b in ["global_transform", "velocity", "collision_layer", "collision_mask", "floor_max_angle", "floor_snap_length", "safe_margin", "max_slides"]:
		out[b] = var_to_str(rider.get(b))
	return out


func _rider_untouched() -> bool:
	print("nothing writes to the rider")
	var ok := true
	var scene := _scene()
	for i in 5:
		await physics_frame
	var ride: Node = scene.get_node("Ride")
	var e := _event(ride)
	ride.survival_seed = 3
	ride.start_event(e)
	while ride.state == ride.State.COUNT:
		await physics_frame
	ride.rider.set_physics_process(false)
	await physics_frame
	var r = ride.survival
	_tough(r)
	var before := _fields(ride.rider)
	# Every upgrade there is, level by level.
	var applied := 0
	for id in Survival.WEAPONS:
		for lvl in range(1, Survival.LEVEL_MAX + 1):
			r._apply({"id": id, "type": "weapon", "level": lvl})
			applied += 1
	for id in Survival.PASSIVES:
		for lvl in range(1, Survival.LEVEL_MAX + 1):
			r._apply({"id": id, "type": "passive", "level": lvl})
			applied += 1
	_tough(r)
	# And a crowd on top of it, the guns firing, for 10 s.
	var pos: Vector3 = ride.rider.global_position
	var took: float = r.damage_taken
	var kills0: int = r.kills
	r.t = 590.0
	while r.n < 60:
		_at(r, pos, Vector3.ZERO)
		r._spawn_one(Survival.WALKER)
	for k in 30:
		r.x[k] = pos.x + 0.3 * cos(k)
		r.z[k] = pos.z + 0.3 * sin(k)
		r.y[k] = pos.y
	for i in 600:
		await physics_frame
	var after := _fields(ride.rider)
	var changed := []
	for k in before:
		if before[k] != after[k]:
			changed.append(k)
	ok = _check("%d fields of the rider and its profile, unchanged by %d upgrades, %.0f health of touching and %d kills" % [before.size(), applied, r.damage_taken - took, r.kills - kills0],
			changed.is_empty() and applied == 45 and r.damage_taken > took and r.kills > kills0) and ok
	if not changed.is_empty():
		print("    changed: %s" % [changed])
	var hits := 0
	for c in ride.rider.get_children():
		if c is CollisionObject3D:
			hits += 1
	ok = _check("no zombie is a body: no node added under the rider, and its mask is still %d" % ride.rider.collision_mask, ride.rider.collision_mask == 5 and hits == 0) and ok
	ride.show_menu()
	scene.queue_free()
	await process_frame
	# The trace: the same run ridden with no zombies and with them, each on a new scene.
	var plain: Array = await _trace(false)
	var again: Array = await _trace(false)
	var zombies: Array = await _trace(true)
	var same_plain := _first_change(plain, again)
	ok = _check("two rides with no zombies match to full precision over %d ticks (first change: %d)" % [plain.size(), same_plain], same_plain < 0) and ok
	var same := _first_change(plain, zombies)
	return _check("a ride among zombies, the guns firing, matches one with none, to full precision, over %d ticks (first change: %d)" % [zombies.size(), same],
			same < 0 and zombies.size() >= 3000 and _last_stats.kills > 50 and _last_stats.alive > 100) and ok


var _last_stats := {}


## 60 s of the West Seattle fall line under the autopilot, the rider's position, velocity and heading
## each tick as bytes: a timed run, or the survival with the cap of zombies out and every level-up taken
## at once. Slow time changes the rider's delta by design, so this leaves it out.
func _trace(with_zombies: bool) -> Array:
	var scene := _scene()
	for i in 5:
		await physics_frame
	var ride: Node = scene.get_node("Ride")
	var e: Dictionary = _event(ride).duplicate()
	e.erase("gate")
	if with_zombies:
		ride.survival_seed = 5
		ride.survival_instant = true
		ride.start_event(e)
	else:
		ride.start_run(ride.course_named(e.course))
	while ride.state == ride.State.COUNT:
		await physics_frame
	ride.toggle_autopilot()
	var out := []
	var most := 0
	if with_zombies:
		ride.survival.t = 560.0
		_tough(ride.survival)
		ride.survival.weapons = {"rifle": 5, "sniper": 5, "avalauncher": 5, "rooster": 5}
	for i in 3600:
		await physics_frame
		var r: CharacterBody3D = ride.rider
		out.append(var_to_bytes([r.global_position, r.velocity, r.heading, r.on_snow, r.steer, r.tuck, r.brake]))
		if with_zombies:
			most = maxi(most, ride.survival.n)
	if with_zombies:
		_last_stats = {"kills": ride.survival.kills, "alive": most}
		print("    among zombies: %d kills, %d alive at most, %d shots, %.0f health of touching, level %d" % [ride.survival.kills, most, ride.survival.stats.shots, ride.survival.damage_taken, ride.survival.level])
	ride.show_menu()
	scene.queue_free()
	await process_frame
	return out


func _first_change(a: Array, b: Array) -> int:
	if a.size() != b.size():
		return mini(a.size(), b.size())
	for i in a.size():
		if a[i] != b[i]:
			return i
	return -1


## A course ridden mid-event on the map: the cross on Admiral Way, since it is short.
func _course_in_event() -> bool:
	print("a course mid-event")
	var ok := true
	var scene := _scene()
	for i in 5:
		await physics_frame
	var ride: Node = scene.get_node("Ride")
	var e := _event(ride)
	ride.survival_seed = 9
	ride.start_event(e)
	var r = ride.survival
	ok = _check("the rider starts on Hiawatha Playfield, %.0f m from the gate" % Vector2(ride.rider.global_position.x - e.gate[0], ride.rider.global_position.z - e.gate[1]).length(),
			Vector2(ride.rider.global_position.x - e.gate[0], ride.rider.global_position.z - e.gate[1]).length() < 2.0) and ok
	var line_c = ride.course_named(e.course)
	var fall: Dictionary = r.tracks[r._track_of(line_c)]
	ok = _check("the gate's line is under way, paid to %d00 m" % fall.paid, fall.started and fall.paid == floori(Survival.join_s(e, line_c) / 100.0)) and ok
	while ride.state == ride.State.COUNT:
		await physics_frame
	ride.toggle_autopilot()
	_tough(r)
	var cross = ride.course_named("Admiral Way cross")
	ride.set_line(cross, 60.0)
	for i in 30:
		await physics_frame
	var tr: Dictionary = r.tracks[r._track_of(cross)]
	ok = _check("dropped through its start banner, it starts with no count, the rider moving", tr.started and ride.state == ride.State.RIDE) and ok
	var limit := 120.0
	var t := 0.0
	while tr.paid < 2 and t < limit:
		await physics_frame
		t += 1.0 / 60.0
	var paid0: int = r.checkpoints
	ok = _check("two of its checkpoints ridden in %.1f s, paid %d in all" % [t, paid0], tr.paid >= 2) and ok
	# Off the line: nothing puts the rider back.
	var back0: int = ride.respawns
	var off: Vector3 = cross.point_at(250.0) + cross.direction_at(250.0).cross(Vector3.UP) * 120.0
	var terrain: Node = scene.get_node("Terrain3D")
	off.y = terrain.data.get_height(off) + Course.START_OVER_M
	ride.rider.place(off, Vector3.FORWARD)
	ride.rider.driver = null
	for i in 120:
		await physics_frame
	var stayed: float = Vector2(ride.rider.global_position.x - off.x, ride.rider.global_position.z - off.z).length()
	ok = _check("120 m off the line for 2 s: no reset, the rider %.1f m from there, the course still under way" % stayed, ride.respawns == back0 and stayed < 30.0 and tr.started) and ok
	# Picked up again at a later one.
	var k: int = tr.paid + 3
	ride.rider.place(cross.start_at(k * 100.0), cross.direction_at(k * 100.0))
	await physics_frame
	await physics_frame
	# Admiral to Alki Beach starts at the same banner and shares this line, so a checkpoint here pays for both.
	ok = _check("picked up at %d00 m: paid once for each of the 2 courses on this line, and the 2 skipped behind it not at all (%d more paid)" % [k, r.checkpoints - paid0],
			tr.paid == k and r.checkpoints == paid0 + 2) and ok
	# On to the finish, under the autopilot: its chest, its stop and its shuttle.
	var chests0: int = r.chests
	var clock0: float = ride.clock
	var next = r.next_course(cross)
	var stop: Dictionary = await _ride_to_shuttle(ride, r, cross, 120.0)
	t = stop.t
	ok = _check("its finish paid a chest (%d), and after %.1f s of it and the 3 s stop the shuttle took the rider to %s" % [r.chests - chests0, t, ride.course.name],
			r.chests == chests0 + 1 and tr.runs == 1 and ride.course == next) and ok
	ok = _stop_checked("on skis", stop) and ok
	var from_start := Vector2(ride.rider.global_position.x - next.points[0].x, ride.rider.global_position.z - next.points[0].z).length()
	ok = _check("the rider is %.1f m from its start, with the clock on from %.1f to %.1f s" % [from_start, clock0, ride.clock], from_start < 3.0 and ride.clock > clock0 + 3.0) and ok
	ok = _check("that start has started it", r.tracks[r._track_of(next)].started) and ok
	for i in 90:
		await physics_frame
	ok = _check("off the shuttle, the rider stands on the ground and rides on", ride.rider.is_physics_processing() and ride.rider.global_position.y > terrain.data.get_height(ride.rider.global_position) - 1.0) and ok
	# Sinking or leaving the map: back to the last place on the ground, for 10 health.
	var health0: float = r.health
	var backs0: int = r.backs
	var ground: Vector3 = ride.survival_ride.ground_at
	ride.rider.place(Vector3(ride.rider.global_position.x, terrain.data.get_height(ride.rider.global_position) - 40.0, ride.rider.global_position.z), Vector3.FORWARD)
	await physics_frame
	await physics_frame
	var near_ground: float = ride.rider.global_position.distance_to(ground)
	ok = _check("off the map: back on the ground at the last place, %.1f m off it, for %.0f health" % [near_ground, health0 - r.health],
			r.backs == backs0 + 1 and health0 - r.health >= Survival.BACK_COST and near_ground < 2.0) and ok
	# Set down at no speed on the Sound off Alki, where its collider stopped until task O1: the water holds the
	# rider, who sinks (rider.sunk), and goes back.
	health0 = r.health
	backs0 = r.backs
	ground = ride.survival_ride.ground_at
	var space: PhysicsDirectSpaceState3D = ride.rider.get_world_3d().direct_space_state
	var sea: Vector3 = _shore(Survival.CityWorld.new(terrain, space, Survival.sound_y(scene)), terrain, ride.course_named("Admiral to Alki Beach").points[-1])
	var water: float = _water_y(space, sea.x - 120.0, sea.z)
	ride.rider.place(Vector3(sea.x - 120.0, water + 0.2, sea.z), Vector3.LEFT)
	var sunk_t := 0.0
	var sank_at := NAN
	while r.backs == backs0 and sunk_t < 10.0:
		await physics_frame
		sunk_t += 1.0 / 60.0
		if ride.rider.sunk and is_nan(sank_at):
			sank_at = sunk_t
	ok = _check("set down on the Sound off Alki: the water at %.2f m, sunk %.2f s in, %.1f s to go back to the last place on the ground, for %.0f health" % [water, sank_at, sunk_t, health0 - r.health],
			not is_nan(sank_at) and sank_at < 0.5 and r.backs == backs0 + 1 and health0 - r.health >= Survival.BACK_COST
			and ride.rider.global_position.distance_to(ground) < 3.0) and ok
	# A level-up on the keys, on the map: time slows and the rider rides on.
	ride.toggle_autopilot()
	ride.toggle_autopilot()
	r.add_xp(r.xp_needed())
	while r.offer.is_empty():
		await physics_frame
	await physics_frame
	var clock_was: float = ride.rider.clock
	var slow_scale := Engine.time_scale
	for i in 60:
		await physics_frame
	var rode: float = ride.rider.clock - clock_was
	ok = await _pause_in_slow_time(ride, r) and ok
	var offered: Dictionary = r.offer[2]
	Input.action_press("ride_choice_3")
	await physics_frame
	await physics_frame
	Input.action_release("ride_choice_3")
	ok = _check("a level-up slows time to %.0f %%, the rider running on, %.2f s of its own clock in a real second, and key 3 takes %s: time back to %.0f %%" % [slow_scale * 100.0, rode, offered.name, Engine.time_scale * 100.0],
			is_equal_approx(slow_scale, Survival.SLOW) and absf(rode - Survival.SLOW) < 0.02 and r.offer.is_empty() and is_equal_approx(Engine.time_scale, 1.0)
			and (r.weapons.get(offered.id, 0) if offered.type == "weapon" else r.passives.get(offered.id, 0)) == offered.level) and ok
	ok = await _two_keys(ride, r) and ok
	# The free camera, opened in a shuttle's wait at its drop, leaves the rider waiting for its ground.
	ride.survival_ride.shuttle_pause = ride.SHUTTLE_PAUSE_S
	ride.hold_rider(ride.Hold.SHUTTLE, true)
	var shuttle_held: bool = not ride.rider.is_physics_processing()
	await _tap(KEY_TAB)
	await _tap(KEY_TAB)
	var waited: bool = not ride.rider.is_physics_processing() and ride.survival_ride.shuttle_pause > 0.0 and ride.is_held(ride.Hold.SHUTTLE)
	for i in 40:
		await physics_frame
	ok = _check("back from the free camera in a shuttle's wait: the rider waits it out, its hold held, then rides with none",
			shuttle_held and waited and ride.rider.is_physics_processing() and ride._held.is_empty()) and ok
	await _tap(KEY_ESCAPE)
	(ride.pause.panel.find_child("Restart", true, false) as Button).pressed.emit()
	await physics_frame
	ok = _check("Restart in a survival: a new run from the top, the old one's HUD cleared", ride.state == ride.State.COUNT and ride.survival != r
			and ride.survival.t == 0.0 and ride.survival.kills == 0 and not paused and Engine.time_scale == 1.0) and ok
	var view: Node = ride.survival_ride.view
	ride.show_menu()
	ok = _check("Back to the runs: the menu up, time at full, the view gone", ride.state == ride.State.MENU and Engine.time_scale == 1.0 and ride.survival == null
			and ride.survival_ride.view == null and view.is_queued_for_deletion()) and ok
	scene.queue_free()
	await process_frame
	ok = await _stop_on("snowboard", "on the board", 120.0) and ok
	# From above the bend 125 m before the end, which the snowskate slid off at 9 to 10 m/s (task I25).
	return await _stop_on("snowskate", "on the snowskate", 300.0, true) and ok


## The cross's end and its shuttle again, on rider profile [param kind], in an event of its own, and with
## [param handed] once more with the autopilot taking over at speed (_handed_over()).
func _stop_on(kind: String, on: String, from_m: float, handed := false) -> bool:
	var scene := _scene()
	for i in 5:
		await physics_frame
	var ride: Node = scene.get_node("Ride")
	ride.pick_rider(kind)
	ride.survival_seed = 9
	ride.start_event(_event(ride))
	var r = ride.survival
	while ride.state == ride.State.COUNT:
		await physics_frame
	ride.toggle_autopilot()
	_tough(r)
	var cross = ride.course_named("Admiral Way cross")
	ride.set_line(cross, 60.0)
	await physics_frame
	var stop: Dictionary = await _ride_to_shuttle(ride, r, cross, from_m)
	var ok := _check("the event is ridden %s" % on, ride.profile.kind == kind)
	ok = _stop_checked("%s, after %.1f s and the 3 s stop the shuttle took the rider to %s," % [on, stop.t, ride.course.name], stop) and ok
	ok = _check("that is the next on the list", ride.course == r.next_course(cross)) and ok
	if handed:
		ok = await _handed_over(ride, r, cross) and ok
	ride.show_menu()
	scene.queue_free()
	await process_frame
	return ok


## The keys, none pressed, ride the cross from 80 m before its end, and the autopilot takes over 60 m before it, too fast
## on the snowskate to stand by the end. The stop holds no speed past the end, so it stands there and rides back; holding
## 5 m/s on down the hill, it had no shuttle in 300 s (task I25, its ride review).
func _handed_over(ride: Node, r, cross) -> bool:
	while ride.survival_ride.shuttle_pause > 0.0:
		await physics_frame
	ride.set_line(cross, 60.0)
	await physics_frame
	ride.toggle_autopilot()
	ride.respawn(cross.length - 80.0)
	var t := 0.0
	while cross.length - ride.s > 60.0 and t < 30.0:
		await physics_frame
		t += 1.0 / 60.0
	var spd: float = ride.rider.velocity.length()
	ride.toggle_autopilot()
	var end: Vector3 = cross.points[-1]
	var farthest := -INF
	t = 0.0
	while ride.course == cross and t < 90.0:
		var flat := Vector3(ride.rider.global_position.x - end.x, 0.0, ride.rider.global_position.z - end.z)
		farthest = maxf(farthest, flat.dot(cross.direction_at(cross.length)))
		await physics_frame
		t += 1.0 / 60.0
		if not r.offer.is_empty():
			r.choose(0)
	return _check("the autopilot taking over at %.1f m/s, 60 m before the end: %.1f m past it at the farthest, and the shuttle after %.1f s" % [spd, farthest, t],
			spd > 10.0 and ride.course == r.next_course(cross))


## Rides the Admiral Way cross from [param from_m] before its end to its shuttle under the autopilot, taking each
## level-up's first choice. Its finish falls about 23° and the ground past it as much, where the autopilot's stop once
## reckoned flat snow and stood 30 m past the end (task I24). Returns the seconds taken, how many times the stop took
## over, where it first began braking (metres before the end, m/s), and, in horizontal metres along the line's last
## direction from its end, negative short of it, where the rider first stood still and the farthest it went, the
## overshoot.
func _ride_to_shuttle(ride: Node, r, cross, from_m: float) -> Dictionary:
	ride.respawn(cross.length - from_m)
	ride.rider.driver = ride.autopilot
	var end: Vector3 = cross.points[-1]
	var dir: Vector3 = cross.direction_at(cross.length)
	var out := {"t": 0.0, "brake_m": NAN, "brake_v": NAN, "stood": NAN, "stood_m": NAN, "farthest": -INF, "stops": 0}
	var was_stopping := false
	while out.t < 90.0:
		await physics_frame
		if ride.course != cross:  # the shuttle has dropped the rider at the next start
			break
		out.t += 1.0 / 60.0
		if not r.offer.is_empty():
			r.choose(0)
		var flat := Vector3(ride.rider.global_position.x - end.x, 0.0, ride.rider.global_position.z - end.z)
		var past: float = flat.dot(dir)
		var spd: float = ride.rider.velocity.length()
		out.farthest = maxf(out.farthest, past)
		out.stops += int(ride.stopping and not was_stopping)
		was_stopping = ride.stopping
		if ride.stopping and is_nan(out.brake_m):
			out.brake_m = -past
			out.brake_v = spd
		if ride.stopping and spd < Survival.STOP_MS and is_nan(out.stood):
			out.stood = past
			out.stood_m = flat.length()
	return out


## The check that the autopilot's stop took over once and stood the rider in the shuttle's marker, Survival.SHUTTLE_R_M
## round the line's end, the first time it stood still, with the overshoot printed.
func _stop_checked(on: String, stop: Dictionary) -> bool:
	var past := func(m: float) -> String: return "%.1f m %s the end" % [absf(m), "past" if m > 0.0 else "short of"]
	return _check("%s the autopilot braked %.1f m before the end at %.1f m/s and first stood %s, %.1f m from it, inside the marker's %.0f m; the overshoot, the farthest it went: %s; stops: %d" % [
			on, stop.brake_m, stop.brake_v, past.call(stop.stood), stop.stood_m, Survival.SHUTTLE_R_M, past.call(stop.farthest), stop.stops],
			stop.stood_m <= Survival.SHUTTLE_R_M and stop.stops == 1)


## The whole event under the autopilot, from its gate until the zombies win.
func _whole_event(kind: String) -> bool:
	print("the whole event under the autopilot, on the %s" % kind)
	var ok := true
	var scene := _scene()
	for i in 5:
		await physics_frame
	var ride: Node = scene.get_node("Ride")
	ride.pick_rider(kind)
	var e := _event(ride)
	var button: Button = ride.picker.event_list.get_node_or_null("Event_%s" % EVENT_ID)
	ok = _check("the picker lists it, open: %s" % (button.text.strip_edges() if button else "-"), button != null and not button.disabled) and ok
	ride.survival_seed = 13
	ride.start_event(e)
	var r = ride.survival
	while ride.state == ride.State.COUNT:
		await physics_frame
	ride.toggle_autopilot()
	var minute := 0
	var drops := 0
	var was = ride.course
	var ticks := 0
	var limit := 60 * 60 * 30  # real seconds of ticks: far more than any run takes
	var level_at := {}
	var off_max := 0.0
	var wall_t := Time.get_ticks_msec()
	while ride.result_state != ride.Result.OVER and ticks < limit:
		await physics_frame
		ticks += 1
		if ride.course != was:
			was = ride.course
			drops += 1
			print("    %s  shuttle to %s" % [_clock(r.t), was.name])
		if r.t >= (minute + 1) * 60.0:
			minute += 1
			level_at[minute] = r.level
			print("    %s  health %3.0f  level %2d  kills %4d  alive %3d  %s  %.0f km/h  %d bpm  %d chests  %d checkpoints  put back %d  (%.0f s of wall time)" % [_clock(r.t), r.health, r.level, r.kills, r.n, ride.course.name,
					ride.rider.velocity.length() * 3.6, roundi(r.heart.bpm), r.chests, r.checkpoints, r.backs, (Time.get_ticks_msec() - wall_t) / 1000.0])
	print("    %s" % ride.hud.middle.text.replace("\n", " | "))
	print("    weapons %s, passives %s, %d hits from %d shots, %d spawned, %d recycled, %d rejected on water, %d on roofs" % [r.weapons, r.passives, r.stats.hits, r.stats.shots, r.stats.spawned, r.stats.recycled, r.stats.water, r.stats.roof])
	ok = _check("survived %s, %d kills (%d bowled over), level %d, %d courses finished, %d shuttle drops, %d chests" % [_clock(r.t), r.kills, r.bowled, r.level, r.courses_done, drops, r.chests],
			ride.result_state == ride.Result.OVER and r.dead) and ok
	ok = _check("it ended inside the swarm or past the 2:00 gold", r.t > Survival.TIMER_S) and ok
	print("    the pace: level %d at 5:00, level %d at 10:00 (a Megabonk guide: 10 and 20)" % [level_at.get(5, 0), level_at.get(10, 0)])
	ok = _check("the shuttle was taken, and the kills paid", drops >= 1 and r.kills > 100 and r.level > 5) and ok
	var best: Dictionary = ride.career.best.get(EVENT_ID, {})
	var medal := Events.medal_for_survival(r.t, e.medals_survived_s)
	ok = _check("the result reaches the career object: %s, medal %s" % [best, medal], best.get("survived_s", 0.0) >= r.t - 1e-3) and ok
	ride.career.flush()
	var saved = JSON.parse_string(FileAccess.get_file_as_string(Events.career_path))
	ok = _check("and the career file", saved is Dictionary and saved.best.has(EVENT_ID) and saved.best[EVENT_ID].survived_s >= r.t - 1e-3 and saved.medals.get(EVENT_ID, "") != "") and ok
	await physics_frame
	await physics_frame
	ok = _check("the result stands alone on the screen, with no choice over it", ride.hud.choices.text == "" and ride.hud.middle.text.contains("Survived")) and ok
	var again: bool = ride.hud.middle.text.contains("Enter: again")
	ride.next_run()
	ok = _check("Enter rides it again, from the gate", again and ride.state == ride.State.COUNT and ride.survival != r and ride.survival.t == 0.0) and ok
	ride.show_menu()
	scene.queue_free()
	await process_frame
	return ok


func _clock(t: float) -> String:
	return "%d:%04.1f" % [int(t / 60.0), fmod(t, 60.0)]


## Two level-ups waiting, and two choice keys pressed in the same frame (task I6): the first key takes its choice from
## the offer on the screen, and the second is ignored rather than taking one from the next offer, which nobody has seen.
func _two_keys(ride: Node, r) -> bool:
	r.add_xp(r.xp_needed())
	r.add_xp(r.xp_needed())
	while r.offer.is_empty():
		await physics_frame
	await physics_frame
	var first: Dictionary = r.offer[0]
	var levels := _levels_held(r)
	Input.action_press("ride_choice_1")
	Input.action_press("ride_choice_2")
	await physics_frame
	await physics_frame
	Input.action_release("ride_choice_1")
	Input.action_release("ride_choice_2")
	var took: int = _levels_held(r) - levels
	var ok := _check("keys 1 and 2 in one frame with two level-ups waiting: %d choice taken (%s), the next offer up and untouched, time still slow (%.0f %%)" % [took, first.name, Engine.time_scale * 100.0],
			took == (0 if first.type == "first_aid" else 1) and r.offer.size() > 0 and is_equal_approx(Engine.time_scale, Survival.SLOW))
	r.choose(0)
	await physics_frame
	await physics_frame
	return ok


## The levels of every weapon and passive the run holds, summed: one more for each choice taken.
func _levels_held(r) -> int:
	var n := 0
	for id in r.weapons:
		n += r.weapons[id]
	for id in r.passives:
		n += r.passives[id]
	return n


## Esc in a level-up's slow time: the run, its clock, its zombies and the offer's own clock stop. Tab flies the
## free camera at full speed from there, Tab again comes back, the controls page holds it as the panel does (the
## project's time while it is up), and Esc brings the slow time back as it was.
func _pause_in_slow_time(ride: Node, r) -> bool:
	var slow := Engine.time_scale
	await _tap(KEY_ESCAPE)
	var t: float = r.t
	var left: float = r.offer_left
	var n: int = r.n
	var x: PackedFloat32Array = r.x.duplicate()
	for i in 120:
		await physics_frame
	var ok := _check("Esc in slow time: the run (%.2f s), the %d zombies and the offer's %.1f s all stopped" % [t, n, left],
			paused and r.t == t and r.offer_left == left and r.n == n and r.x == x and n > 0)
	await _tap(KEY_TAB)
	ok = _check("Tab from there: the free camera at full speed, the run still stopped", ride.state == ride.State.FREE and not paused
			and Engine.time_scale == 1.0 and r.t == t) and ok
	await _tap(KEY_TAB)
	ok = _check("Tab again: back in the pause", paused and ride.state == ride.State.RIDE and ride.pause.panel.visible) and ok
	(ride.pause.panel.find_child("Controls", true, false) as Button).pressed.emit()
	var page: Control = ride.hud.find_child("ControlsPage", true, false)
	for i in 30:
		await physics_frame
	ok = _check("the controls page from there: still stopped (%.2f s), the project's time" % r.t,
			page.visible and paused and r.t == t and Engine.time_scale == 1.0 and not ride.rider.is_physics_processing()) and ok
	await _tap(KEY_ESCAPE)
	ok = _check("Esc on the page: back in the pause", paused and ride.pause.panel.visible and not page.visible) and ok
	await _tap(KEY_ESCAPE)
	ok = _check("Esc: the slow time back as it was (%.0f %%), the offer still up" % [Engine.time_scale * 100.0],
			not paused and is_equal_approx(Engine.time_scale, slow) and is_equal_approx(slow, Survival.SLOW) and absf(r.offer_left - left) < 0.5 and not r.offer.is_empty()) and ok
	for i in 5:
		await physics_frame
	return _check("and the run goes on in it (%.2f s)" % r.t, r.t > t and is_equal_approx(Engine.time_scale, slow)) and ok


## A key pressed and let go, and the frames for it to arrive.
func _tap(k: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = true
	Input.parse_input_event(e)
	var up := e.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	await process_frame
	await process_frame
