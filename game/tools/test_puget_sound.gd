# Headless check that the Sound's water reaches the whole map (task O1). Its collider is a WorldBoundaryShape3D,
# which Jolt builds as a square physics/jolt_physics_3d/limits/world_boundary_shape_size a side round its body
# (2000 m by default; project.godot sets 40 km). Jolt's plane tests a shape, a cast or a ray against the plane
# alone, so the size moves only its bounds:
#   1. the square holds the scene's AOI, and a ray down meets the water at the Sound's level at each corner;
#   2. a rider dropped on the Sound 1 km from the origin, inside the old square, and one 4 km out on the same
#      bearing meet the water at the same height;
#   3. set down at 13 m/s heading out to sea in Elliott Bay inside the old square, 300 m off Alki Beach and 300 m
#      off the Fauntleroy dock, free-riding: it planes, slows every tick, sinks (rider.sunk) and is put back SUNK_S
#      later, skimming as far and for as long at all three;
#   4. on the High Point run, set down at 13 m/s on the water beside the Fauntleroy dock: it sinks and is put back
#      at the checkpoint SUNK_S later. A timed run puts a rider back at 60 m off its line, before a skim 300 m out
#      could sink, so the spots in 3 are ridden free; beside the dock is the one stretch of either run's last
#      300 m with open water within 40 m of the line;
#   5. the plane lies under all the land, and where Terrain3D has built no collider a ray down meets it under the
#      ground. On Alki's shore, within 1 m over the level, the survival's spot(), the heli's top() and the rivals'
#      height() read ground there; at Green Lake, whose mesh lies under the terrain filled over it, water, as before.
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_puget_sound.gd
# The files it writes are in a scratch folder (tools/scratch.gd), never the player's.
extends SceneTree

const FreeRide = preload("res://scripts/free_ride.gd")
const Heli = preload("res://scripts/heli.gd")
const Rider = preload("res://scripts/rider.gd")
const Rivals = preload("res://scripts/rivals.gd")
const Scratch = preload("res://tools/scratch.gd")

const SPEED := 13.0               # m/s set down on the water (the README skims 43 m from it, tucked; this rider stands)
const BEARING_DEG := 190.0        # from the origin, 10° north of west: Elliott Bay at 900 m, 1 km and 4 km
const OLD_HALF_M := 1000.0        # half the side of Jolt's default square, 2000 m
const NEAR_M := 1000.0            # a drop just inside it ...
const SKIM_IN_M := 900.0          # ... and a skim that stays inside it to its end
const FAR_M := 4000.0
const OFF_M := 300.0
const OPEN_M := 60.0              # m of open water ahead a spot needs: the skim and the sinking
const DEEP_M := 1.0               # m the ground stands under the Sound's level, for open water
const SAME_Y_M := 0.001           # m between the two drops' heights that counts as the same
const SAME_SKIM_M := 0.1          # m between the skims' lengths ...
const SAME_TICKS := 1             # ... and ticks between their sinkings
const BACK_TICKS := 2             # ticks off SUNK_S a put-back may come: the ride reads the rider's sunk a tick on
const WAIT_S := 10.0
const GREEN_LAKE := Vector3(-1138.0, 0.0, -8904.0)  # its middle
const NEAR_LEVEL_M := 1.0         # m over the Sound's level, or of lake under the ground, that a reading ray reaches

var _level := 0.0
var _space: PhysicsDirectSpaceState3D
var _terrain: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	Scratch.saves()
	var maps: Node = get_root().get_node("Maps")
	change_scene_to_file(maps.seattle_scene)
	for i in 30:
		await process_frame
	print("Seattle loaded in %.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0))
	var scene: Node = current_scene
	var ride: Node = scene.get_node("Ride")
	ride._use_profile("ski")
	_level = (scene.get_node("PugetSoundWater") as Node3D).global_position.y
	_space = ride.rider.get_world_3d().direct_space_state
	_terrain = scene.get_node("Terrain3D")
	var ok := _reach(scene)
	ok = await _drops(ride) and ok
	ok = await _skims(ride) and ok
	ok = await _checkpoint(ride) and ok
	ok = _readers(ride) and ok
	print("puget sound: %s in %.1fs" % ["PASS" if ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if ok else 1)


## The limit's square round the Sound's body against the AOI, and a ray at each of its corners.
func _reach(scene: Node) -> bool:
	print("The Sound's reach")
	var size: float = ProjectSettings.get_setting("physics/jolt_physics_3d/limits/world_boundary_shape_size")
	var body: Vector3 = (scene.get_node("PugetSoundWater") as Node3D).global_position
	var aoi: Array = scene.get_meta("aoi_godot")  # x min, z min, x max, z max
	var far := 0.0
	for v in [aoi[0] - body.x, aoi[2] - body.x, aoi[1] - body.z, aoi[3] - body.z]:
		far = maxf(far, absf(v))
	var ok := _check("the square is %.0f m a side round (%.0f, %.0f); the AOI's farthest edge is %.0f m from it" % [size, body.x, body.z, far], size / 2.0 >= far)
	var q := PhysicsRayQueryParameters3D.new()
	q.collision_mask = Rider.WATER_LAYER
	for c in [Vector2(aoi[0], aoi[1]), Vector2(aoi[2], aoi[1]), Vector2(aoi[0], aoi[3]), Vector2(aoi[2], aoi[3])]:
		var p := Vector2(c.x - signf(c.x) * 1.0, c.y - signf(c.y) * 1.0)
		q.from = Vector3(p.x, _level + 10.0, p.y)
		q.to = Vector3(p.x, _level - 10.0, p.y)
		var hit := _space.intersect_ray(q)
		ok = _check("a ray down at the AOI's corner (%.0f, %.0f) meets the water at %s, the level %.3f" % [p.x, p.y,
				"%.3f" % hit.position.y if not hit.is_empty() else "nothing", _level],
				not hit.is_empty() and absf(hit.position.y - _level) < 1e-3) and ok
	return ok


## Dropped from 2 m at no speed, 1 km and 4 km out on one bearing: the height it first stands on.
func _drops(ride: Node) -> bool:
	print("Dropped on the Sound")
	var dir := _bearing()
	var met := []
	var ok := true
	for r in [NEAR_M, FAR_M]:
		var p: Vector3 = dir * r
		ok = _check("%.0f m out, (%.0f, %.0f) is open water" % [r, p.x, p.z], _open(p, dir)) and ok
		await _free(ride)
		var rider: CharacterBody3D = ride.rider
		rider.place(Vector3(p.x, _level + 2.0, p.z), dir)
		var y := NAN
		var on_water := false
		for i in int(3.0 * Engine.physics_ticks_per_second):
			await physics_frame
			if rider.is_on_floor():
				y = rider.global_position.y
				on_water = rider._floor_is_water()
				break
		met.append(y)
		ok = _check("  meets %s at %.4f, %.4f over the level" % ["the water" if on_water else "no water", y, y - _level],
				on_water and absf(y - _level) < 0.05) and ok
	return _check("1 km and 4 km out it meets the water at the same height, %.6f m apart" % absf(met[0] - met[1]),
			absf(met[0] - met[1]) < SAME_Y_M) and ok


## Free-riding, set down at SPEED heading out to sea at each spot: planes, slows, sinks, put back.
func _skims(ride: Node) -> bool:
	print("Skimmed out to sea, free-riding")
	var ok := true
	var inside: Vector3 = _bearing() * SKIM_IN_M
	var end: Vector3 = inside + _bearing() * OPEN_M
	ok = _check("the skim in Elliott Bay ends inside the old square, at (%.0f, %.0f)" % [end.x, end.z],
			absf(end.x) < OLD_HALF_M and absf(end.z) < OLD_HALF_M) and ok
	var spots := [["Elliott Bay inside the old square", inside, _bearing()]]
	var alki: Vector3 = _off(ride.course_named("Admiral to Alki Beach"), Vector3.LEFT)
	spots.append(["%.0f m off Alki Beach" % OFF_M, alki, Vector3.LEFT])
	var dock: Vector3 = _off(ride.course_named("High Point to the Fauntleroy ferry"), Vector3.LEFT)
	spots.append(["%.0f m off the Fauntleroy dock" % OFF_M, dock, Vector3.LEFT])
	var ref := {}
	for spot in spots:
		ok = _check("%s, (%.0f, %.0f), %.0f m from the origin, is open water" % [spot[0], spot[1].x, spot[1].z, Vector2(spot[1].x, spot[1].z).length()],
				_open(spot[1], spot[2])) and ok
		await _free(ride)
		var resets0: int = ride.free_ride_mode.session.resets.size()
		var m := await _skim(ride, spot[1], spot[2], func(): return ride.free_ride_mode.session.resets.size() > resets0)
		var why: String = ride.free_ride_mode.session.resets[-1].why if ride.free_ride_mode.session.resets.size() > resets0 else ""
		ok = _report(spot[0], m, "put back for \"%s\"" % why, why == "sunk", FreeRide.SUNK_S) and ok
		if ref.is_empty():
			ref = m
		else:
			ok = _check("  skims as it does inside the old square: %.2f m against %.2f, sinks %d ticks in against %d" % [m.skim, ref.skim, m.sunk, ref.sunk],
					absf(m.skim - ref.skim) < SAME_SKIM_M and absi(m.sunk - ref.sunk) <= SAME_TICKS) and ok
	return ok


## A timed run of the High Point run, set down on the water beside the dock: back at the checkpoint.
func _checkpoint(ride: Node) -> bool:
	print("Sunk on a timed run, beside the Fauntleroy dock")
	var c = ride.course_named("High Point to the Fauntleroy ferry")
	var found := {}
	for off in [15.0, 20.0, 25.0, 30.0, 35.0, 40.0]:
		var s: float = c.length - 300.0
		while s < c.length - OPEN_M and found.is_empty():
			var d: Vector3 = c.direction_at(s)
			d = Vector3(d.x, 0.0, d.z).normalized()
			for side in [1.0, -1.0]:
				var p: Vector3 = c.point_at(s) + Vector3(-d.z, 0.0, d.x) * side * off
				if found.is_empty() and _open(p, d):
					found = {"s": s, "p": p, "dir": d, "off": off}
			s += 10.0
		if not found.is_empty():
			break
	if found.is_empty():
		return _check("open water within 40 m of the line in its last 300 m", false)
	ride._show_menu()  # out of the free-ride, as Esc goes
	ride.start_run(c)
	ride.count = 0.0
	while ride.state != ride.State.RIDE:
		await physics_frame
	await physics_frame
	ride.respawn(found.s)  # along the line first, so the ride's place on it follows
	await physics_frame
	var respawns0: int = ride.respawns
	var m := await _skim(ride, found.p, found.dir, func(): return ride.respawns > respawns0)
	var at: Vector3 = c.point_at(ride.checkpoint) + Vector3.DOWN * 0.85  # where ride.gd's _respawn puts it
	var from_it: float = ride.rider.global_position.distance_to(at)
	var what := "at s %.0f, %.0f m off the line: put back at the checkpoint at %.0f m, %.2f m from its place" % [found.s, found.off, ride.checkpoint, from_it]
	# The checkpoint is the last 100 m the skim passed, ahead of where it was set down or the one before.
	var passed: bool = ride.checkpoint >= floorf(found.s / 100.0) * 100.0 and ride.checkpoint <= found.s + m.skim
	var ok := _report("on the run", m, what, ride.state == ride.State.RIDE and passed and from_it < 0.5, ride.SUNK_S)
	ride._show_menu()
	return ok


## The three readings that look down past the ground for water, where Terrain3D has built no collider: on Alki's
## shore the Sound's plane under the ground is ground; at Green Lake the lake's mesh under the ground is water.
func _readers(ride: Node) -> bool:
	print("Water under the ground")
	var places = ride.free_ride_mode.free_places()
	var finder = Heli.Finder.new(ride)
	var none: Array[RID] = []
	var reader = Rivals._Reader.new(_terrain, _space, none, _level)
	var shore := Vector3.INF
	var p: Vector3 = ride.course_named("Admiral to Alki Beach").points[-1]
	for i in 500:  # west from the finish to the first ground that close over the level
		var h: float = _terrain.data.get_height(p)
		if h >= _level and h < _level + NEAR_LEVEL_M:
			shore = p
			break
		p.x -= 1.0
	var lake := Vector3.INF
	for i in 60:  # out from Green Lake's middle to its mesh lying that close under the ground
		for k in 8:
			var q: Vector3 = GREEN_LAKE + Vector3(cos(k * TAU / 8.0), 0.0, sin(k * TAU / 8.0)) * i * 10.0
			var w := _down(q, Rider.WATER_LAYER)
			var h: float = _terrain.data.get_height(q)
			if lake.x == INF and not w.is_empty() and h - w.position.y > 0.0 and h - w.position.y < NEAR_LEVEL_M:
				lake = q
		if lake.x != INF:
			break
	var ok := _check("a place on Alki's shore within %.0f m over the level, and one on Green Lake with its water that close under the ground" % NEAR_LEVEL_M,
			shore.x != INF and lake.x != INF)
	if not ok:
		return false
	for spot in [["Alki's shore", shore, false], ["Green Lake", lake, true], ["Green Lake's middle", GREEN_LAKE, true]]:
		var at: Vector3 = spot[1]
		var h: float = _terrain.data.get_height(at)
		var w := _down(at, Rider.WATER_LAYER)
		var no_collider := _down(at, 1).is_empty()
		var s: int = places.world.spot(at.x, h, at.z)
		var t: Dictionary = finder.top(at.x, at.z)
		var r: float = reader.height(Vector3(at.x, 0.0, at.z), h)
		var wet: bool = spot[2]
		var read_ok: bool = r != r if wet else is_equal_approx(r, h)  # NAN is water to the rivals
		if spot[0] != "Green Lake's middle":
			read_ok = read_ok and s == (1 if wet else 0) and t.kind == ("" if wet else "ground")
		ok = _check("  %s (%.0f, %.0f): the ground %.2f m, water under it at %.2f m, no ground collider %s: spot %d, the heli's %s, the rivals' %.2f, read as %s" % [
				spot[0], at.x, at.z, h, w.position.y if not w.is_empty() else NAN, no_collider, s, "\"%s\"" % t.kind, r, "water" if wet else "ground"],
				no_collider and not w.is_empty() and read_ok) and ok
	return ok


## The first thing a ray down at p's (x, z) meets on mask, from 50 m over the ground to 40 m under it.
func _down(p: Vector3, mask: int) -> Dictionary:
	var h: float = _terrain.data.get_height(p)
	return _space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, h + 50.0, p.z), Vector3(p.x, h - 40.0, p.z), mask))


## Places the rider at p on the water heading dir at SPEED and watches it until back() says it is back.
func _skim(ride: Node, p: Vector3, dir: Vector3, back: Callable) -> Dictionary:
	var rider: CharacterBody3D = ride.rider
	var from := Vector3(p.x, _level + 0.05, p.z)
	rider.place(from, dir)
	rider.velocity = dir * SPEED
	var m := {"planed": false, "slowed": true, "sunk": -1, "back": -1, "skim": 0.0, "v": SPEED}
	var last := SPEED
	for t in range(1, int(WAIT_S * Engine.physics_ticks_per_second)):
		await physics_frame
		if back.call():
			m.back = t
			break
		if m.sunk >= 0:
			continue
		if rider.sunk:
			m.sunk = t
			m.skim = Vector2(rider.global_position.x - from.x, rider.global_position.z - from.z).length()
			m.v = rider.velocity.length()
			continue
		m.planed = m.planed or rider.on_water
		var v := rider.velocity.length()
		if t > 1:  # the first tick drops it the 5 cm onto the water
			m.slowed = m.slowed and v < last
		last = v
	return m


## One spot's checks: planed, slowed, sank, and back SUNK_S later.
func _report(what: String, m: Dictionary, back: String, back_ok: bool, sunk_s: float) -> bool:
	var tps := Engine.physics_ticks_per_second
	var waited: float = float(m.back - m.sunk) / tps if m.back >= 0 and m.sunk >= 0 else NAN
	return _check("  %s: %s, %s, sunk after %.2f m in %.2f s at %.1f m/s, then %s %.2f s later (SUNK_S %.1f)" % [what,
			"planed" if m.planed else "never planed", "slowing every tick" if m.slowed else "not slowing", m.skim,
			float(m.sunk) / tps, m.v, back, waited, sunk_s],
			m.planed and m.slowed and m.sunk > 0 and m.back > 0 and back_ok and absf(waited - sunk_s) <= BACK_TICKS / float(tps))


## A free-ride under way, the rider on its feet and riding.
func _free(ride: Node) -> void:
	ride.free_ride_mode.start_free_ride()
	while not (ride.state == ride.State.RIDE and ride.rider.is_physics_processing()):
		await physics_frame
	await physics_frame
	ride.rider.driver = null


## OFF_M out to sea from where the water starts past a run's end, along dir.
func _off(c, dir: Vector3) -> Vector3:
	var p: Vector3 = c.point_at(c.length)
	for i in 1000:
		if _open(p, dir, 0.0):
			break
		p += dir * 2.0
	return p + dir * OFF_M


## Whether from p along dir there is open water for len m: the ground under the level by DEEP_M, and no deck or
## hull over it. Terrain3D builds its collider only round the camera, so the ground is read from its heights.
func _open(p: Vector3, dir: Vector3, len := OPEN_M) -> bool:
	var q := PhysicsRayQueryParameters3D.new()
	q.collision_mask = 1
	var d := 0.0
	while d <= len:
		var a := p + dir * d
		q.from = Vector3(a.x, _level + 40.0, a.z)
		q.to = Vector3(a.x, _level - 0.5, a.z)
		if not (_terrain.data.get_height(a) < _level - DEEP_M) or not _space.intersect_ray(q).is_empty():
			return false
		d += 2.0
	return true


func _bearing() -> Vector3:
	return Vector3(cos(deg_to_rad(BEARING_DEG)), 0.0, sin(deg_to_rad(BEARING_DEG)))


func _check(what: String, cond: bool) -> bool:
	print("  %s: %s" % [what, "ok" if cond else "FAIL"])
	return cond
