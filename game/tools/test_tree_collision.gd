# Headless check of res://scripts/tree_collision.gd (streamed trunk and bough colliders):
#   - a ray at 1 m above the ground hits a known trunk at its surface; a ray across the gap
#     between two trunks misses; a sphere query overlaps the trunk and not the gap;
#   - a skier-sized capsule sliding at the trunk stops at it;
#   - a small conifer's boughs: the ray and the capsule stop at them, a ray just over them passes, a
#     taller conifer and a deciduous tree stop the ray at the trunk, the rider crashes into them on
#     skis and on the board by the wall rule, and they stream away and back;
#   - a capsule pressed into a trunk and a slope at once moves the same, to the bit, whether the slope's body
#     or the trees' cells were built first (task T6);
#   - timings: node start-up, the first fill around the camera, the per-frame update cost while
#     the camera skis through the densest forest, the refill after a 3 km teleport, and the frame
#     time riding through the map's densest small conifers with the boughs and without.
# usage:
#   python3 tools/tree_probe.py probe.json [city|baker|stevens|crystal]
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_tree_collision.gd -- probe.json
# probe.json names the collision data dir and the probes; tools/validate.sh writes a fresh one each run.
extends SceneTree

const Rider = preload("res://scripts/rider.gd")

const SLOW_MS := 5.0  # m/s the rider stops at the boughs at, under Rider.WALL_CRASH_V ...
const FAST_MS := 12.0  # ... and crashes into them at
const RUN_IN_M := 7.5  # m of the probe's 8 m of clear ground it rides first
const COST_RUNS := 2  # rides of the path with the boughs and without, in turn: load on a shared machine drifts
const COST_FRAMES := 1200
const COST_MS := 25.0  # m/s, about the autopilot's top speed
const TIE_SLOPE_DEG := 25.0  # the slope a trunk stands on in _tie(), about Orion's at its tie (task T6)
const TIE_PEN := 0.01  # m the capsule is pressed into the trunk and into the slope
const TIE_SIDES := 8


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not FileAccess.file_exists(args[0]):
		print("RESULT: FAIL (no probe; write one with tools/tree_probe.py and pass its path)")
		quit(1)
		return
	var pr: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var world := Node3D.new()
	get_root().add_child(world)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	cam.global_position = _v(pr.start)

	var t0 := Time.get_ticks_usec()
	var tc := Node3D.new()
	tc.name = "TreeCollision"
	tc.set_script(load("res://scripts/tree_collision.gd"))
	tc.data_dir = pr.data_dir
	tc.origin_xz = Vector2(pr.origin_xz[0], pr.origin_xz[1])
	tc.cell_m = pr.cell_m
	tc.tile_m = pr.tile_m
	world.add_child(tc)
	var t_ready := Time.get_ticks_usec() - t0
	t0 = Time.get_ticks_usec()
	tc.fill_now()
	var t_fill := Time.get_ticks_usec() - t0
	print("%s: startup: node ready %.3f ms; first fill %.1f ms: %d cells, %d trunks, %d boughs, %d tiles read, %d shapes"
			% [pr.area, t_ready / 1000.0, t_fill / 1000.0, tc.stats.cells, tc.stats.trunks, tc.stats.boughs,
			tc.stats.tile_loads, tc._shapes.size()])
	await physics_frame
	await physics_frame

	var ok := true
	var space := world.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(_v(pr.hit.from), _v(pr.hit.to)))
	var hit_ok: bool = not hit.is_empty() and hit.collider == tc and absf(hit.position.x - float(pr.hit.expect_x)) < 0.06
	print("ray at trunk: %s, hit x %s, trunk surface x %.3f -> %s"
			% [not hit.is_empty(), str(hit.get("position", Vector3.ZERO).x), pr.hit.expect_x, "PASS" if hit_ok else "FAIL"])
	ok = ok and hit_ok
	var miss := space.intersect_ray(PhysicsRayQueryParameters3D.create(_v(pr.miss.from), _v(pr.miss.to)))
	print("ray across a %.1f m gap between two trunks: %s -> %s"
			% [pr.miss.gap_m, "hit" if not miss.is_empty() else "no hit", "PASS" if miss.is_empty() else "FAIL"])
	ok = ok and miss.is_empty()

	var sphere := SphereShape3D.new()
	sphere.radius = 0.25
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = sphere
	var tr: Array = pr.hit.trunk
	sq.transform = Transform3D(Basis.IDENTITY, Vector3(tr[0] - tr[3], _v(pr.hit.from).y, tr[2]))
	var on_trunk := space.intersect_shape(sq).size()
	var gap_mid := (_v(pr.miss.from) + _v(pr.miss.to)) * 0.5
	sq.transform = Transform3D(Basis.IDENTITY, gap_mid)
	var in_gap := space.intersect_shape(sq).size()
	print("sphere r 0.25 m on the trunk surface: %d overlaps, in the gap: %d -> %s"
			% [on_trunk, in_gap, "PASS" if on_trunk > 0 and in_gap == 0 else "FAIL"])
	ok = ok and on_trunk > 0 and in_gap == 0

	var skier := CharacterBody3D.new()
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.7
	cs.shape = cap
	skier.add_child(cs)
	world.add_child(skier)
	var start := _v(pr.hit.from) + Vector3(0, 0.0, 0)
	skier.global_position = start
	await physics_frame
	var col := skier.move_and_collide(Vector3(8.0, 0, 0), true)
	var travel := col.get_travel().x if col else 8.0
	var expect := float(pr.hit.expect_x) - start.x - cap.radius
	var ski_ok := col != null and col.get_collider() == tc and absf(travel - expect) < 0.1
	print("capsule skier sliding 8 m at the trunk: stopped after %.2f m (expected %.2f) -> %s"
			% [travel, expect, "PASS" if ski_ok else "FAIL"])
	ok = ok and ski_ok
	skier.queue_free()
	await physics_frame
	ok = await _boughs(world, cam, tc, pr) and ok
	ok = await _tie(world, cam, tc, pr) and ok
	cam.global_position = _v(pr.start)
	tc.fill_now()

	# Streaming: ski east through the forest at 25 m/s, then at 60 m/s, one physics frame per step.
	for leg in [[25.0, 1200], [60.0, 600]]:
		var cost: Array[int] = []
		var built0: int = tc.stats.built_cells
		var phys: Array[float] = []
		for i in int(leg[1]):
			cam.global_position += Vector3(leg[0] / 60.0, 0, 0)
			await physics_frame
			cost.append(tc.stats.last_update_usec)
			phys.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		cost.sort()
		phys.sort()
		var mean := 0.0
		for c in cost:
			mean += c
		mean /= cost.size()
		print("ski %.0f m/s for %d frames: update mean %.3f ms, p99 %.3f ms, max %.3f ms; physics frame p50 %.3f ms; %d cells built, live %d cells / %d trunks"
				% [leg[0], leg[1], mean / 1000.0, cost[int(cost.size() * 0.99)] / 1000.0, cost[-1] / 1000.0,
				phys[phys.size() / 2], tc.stats.built_cells - built0, tc.stats.cells, tc.stats.trunks])

	# Teleport (a respawn) into the map tile with the most trees: frames until every wanted cell
	# exists, then the cost of building them all at once with fill_now.
	var dest := _v(pr.teleport)
	var dist := cam.global_position.distance_to(dest)
	cam.global_position = dest
	var frames := 0
	var worst := 0
	while true:
		await physics_frame
		frames += 1
		worst = maxi(worst, tc.stats.last_update_usec)
		if tc._queue.is_empty() or frames > 600:
			break
	print("teleport %.1f km: wanted cells built after %d frames (worst frame %.2f ms); live %d cells / %d trunks"
			% [dist / 1000.0, frames, worst / 1000.0, tc.stats.cells, tc.stats.trunks])
	tc.clear()
	t0 = Time.get_ticks_usec()
	tc.fill_now()
	print("fill_now after clear(): %.1f ms for %d cells / %d trunks / %d boughs"
			% [(Time.get_ticks_usec() - t0) / 1000.0, tc.stats.cells, tc.stats.trunks, tc.stats.boughs])
	await _cost(world, cam, tc, pr)
	print("RESULT: %s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)


## A small conifer's boughs against rays, a capsule and the rider, and streaming away and back.
func _boughs(world: Node3D, cam: Camera3D, tc: Node3D, pr: Dictionary) -> bool:
	var b: Dictionary = pr.bough
	var from := _v(b.from)
	var to := _v(b.to)
	cam.global_position = from
	tc.fill_now()
	await physics_frame
	await physics_frame
	var space := world.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))
	var ok: bool = not hit.is_empty() and hit.collider == tc and absf(hit.position.x - float(b.expect_x)) < 0.06
	print("ray at the boughs of a %.1f m conifer: hit x %s, collider surface x %.3f (radius %.2f m) -> %s"
			% [b.tree[4] * 2.0, str(hit.get("position", Vector3.ZERO).x), b.expect_x, b.tree[3], "PASS" if ok else "FAIL"])
	var over_from := Vector3(from.x, b.over_y, from.z)
	var over := space.intersect_ray(PhysicsRayQueryParameters3D.create(over_from, Vector3(to.x, b.over_y, to.z)))
	print("ray just over them, at %.2f m over the base: %s -> %s"
			% [b.over_y - b.tree[1], "hit" if not over.is_empty() else "no hit", "PASS" if over.is_empty() else "FAIL"])
	ok = ok and over.is_empty()
	for t: Dictionary in pr.trunk_only:
		cam.global_position = _v(t.from)
		tc.fill_now()
		await physics_frame
		await physics_frame
		space = world.get_world_3d().direct_space_state
		var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(_v(t.from), _v(t.to)))
		var t_ok: bool = not h.is_empty() and absf(h.position.x - float(t.expect_x)) < 0.06
		print("ray at a %s, crown %.2f m: hit x %s, trunk surface x %.3f -> %s"
				% [t.kind, t.crown_m, str(h.get("position", Vector3.ZERO).x), t.expect_x, "PASS" if t_ok else "FAIL"])
		ok = ok and t_ok
	cam.global_position = from
	tc.fill_now()
	await physics_frame
	await physics_frame

	var skier := CharacterBody3D.new()
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.7
	cs.shape = cap
	skier.add_child(cs)
	world.add_child(skier)
	skier.global_position = from
	await physics_frame
	var col := skier.move_and_collide(Vector3(8.0, 0, 0), true)
	var travel := col.get_travel().x if col else 8.0
	var expect := float(b.expect_x) - from.x - cap.radius
	var cap_ok := col != null and col.get_collider() == tc and absf(travel - expect) < 0.1
	print("capsule skier sliding 8 m at the boughs: stopped after %.2f m (expected %.2f) -> %s"
			% [travel, expect, "PASS" if cap_ok else "FAIL"])
	ok = ok and cap_ok
	skier.queue_free()

	# The rider, on a flat floor at the tree's snow, by the rule every wall goes by.
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 1.0, 12.0)
	floor_shape.shape = box
	floor_body.add_child(floor_shape)
	world.add_child(floor_body)
	floor_body.global_position = Vector3(float(b.expect_x) - 15.0, float(b.snow_y) - 0.5, from.z)
	for rider_name in ["ski", "snowboard"]:
		for v in [SLOW_MS, FAST_MS]:
			var rider: CharacterBody3D = Rider.new()
			rider.profile = load("res://riders/%s.tres" % rider_name)
			world.add_child(rider)
			rider.place(Vector3(float(b.expect_x) - RUN_IN_M, float(b.snow_y) + 0.02, from.z), Vector3.RIGHT)
			rider.velocity = Vector3(v, 0.0, 0.0)
			var frames := 0
			var furthest: float = rider.global_position.x  # a wall pushes the rider back a little after it stops
			while frames < 240 and rider.crashes.is_empty():
				await physics_frame
				frames += 1
				furthest = maxf(furthest, rider.global_position.x)
				if frames > 30 and rider.velocity.length() < 0.05:
					break
			var r_ok := false
			var said := ""
			if v == FAST_MS:
				r_ok = rider.crashes.size() == 1 and rider.crashes[0].why == "wall" and rider.crashes[0].collider == "TreeCollision"
				said = "crashes, %.1f m/s into %s" % [rider.crashes[0].into, rider.crashes[0].collider] if not rider.crashes.is_empty() else "no crash"
			else:
				var gap: float = float(b.expect_x) - furthest - Rider.RADIUS
				r_ok = rider.crashes.is_empty() and absf(gap) < 0.1
				said = "stops %.3f m from its contact, %d crashes" % [gap, rider.crashes.size()]
			print("%s at %.0f m/s at the boughs: %s -> %s" % [rider_name, v, said, "PASS" if r_ok else "FAIL"])
			ok = ok and r_ok
			world.remove_child(rider)
			rider.free()
	floor_body.queue_free()
	await physics_frame

	# Streamed: gone once the camera has left them behind, and back when it returns.
	var boughs_near: int = tc.stats.boughs
	cam.global_position = from + Vector3(2000.0, 0.0, 0.0)
	tc.fill_now()
	await physics_frame
	await physics_frame
	space = world.get_world_3d().direct_space_state
	var away := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))
	cam.global_position = from
	tc.fill_now()
	await physics_frame
	await physics_frame
	space = world.get_world_3d().direct_space_state
	var back := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))
	var s_ok: bool = boughs_near > 0 and away.is_empty() and not back.is_empty()
	print("streamed: %d boughs live here; 2 km away the ray %s; back, it %s, %d live -> %s"
			% [boughs_near, "misses" if away.is_empty() else "hits", "hits" if not back.is_empty() else "misses",
			tc.stats.boughs, "PASS" if s_ok else "FAIL"])
	return ok and s_ok


## A trunk and the ground touched at once (task T6). The rider's capsule, pressed TIE_PEN m into the probe's trunk
## and into a TIE_SLOPE_DEG slope through its foot, on TIE_SIDES sides of the trunk, makes one body_test_motion
## each, with the slope built before the trees' cells and then after them. Jolt's motion recovery pushes the capsule
## out of each contact in the order its query meets them, so the push from one changes the depth it reads at the
## other, and that order follows each body's history within a broadphase layer. The cells are kinematic, a layer
## Jolt reads after the static one the ground is in, so the ground comes first whichever was built first and
## the two travels must match to the bit.
func _tie(world: Node3D, cam: Camera3D, tc: Node3D, pr: Dictionary) -> bool:
	var tr: Array = pr.hit.trunk
	var foot := Vector3(tr[0], tr[1], tr[2])
	cam.global_position = _v(pr.hit.from)
	var slope := deg_to_rad(TIE_SLOPE_DEG)
	var normal := Vector3(sin(slope), cos(slope), 0.0)
	var body := CharacterBody3D.new()
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = Rider.RADIUS
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	body.add_child(cs)
	body.collision_layer = 2
	body.collision_mask = 1
	world.add_child(body)
	var params := PhysicsTestMotionParameters3D.new()
	params.margin = Rider.SAFE_MARGIN
	params.max_collisions = 6  # as move_and_slide asks
	params.recovery_as_collision = true
	var travels := {}
	for ground_first in [true, false]:
		tc.clear()
		var ground: StaticBody3D = null
		if ground_first:
			ground = _tie_ground(world, foot, slope)
			await physics_frame
			await physics_frame
		tc.fill_now()
		await physics_frame
		await physics_frame
		if not ground_first:
			ground = _tie_ground(world, foot, slope)
			await physics_frame
			await physics_frame
		var out := []
		for k in TIE_SIDES:
			var a := TAU * k / TIE_SIDES
			var side := Vector3(cos(a), 0.0, sin(a))
			var at: Vector3 = foot + side * (float(tr[3]) + Rider.RADIUS - TIE_PEN)
			# The slope's height under the capsule, then its lower sphere TIE_PEN into the slope.
			at.y = foot.y - (at.x - foot.x) * tan(slope) + (Rider.RADIUS - TIE_PEN) / normal.y - Rider.RADIUS
			params.from = Transform3D(Basis.IDENTITY, at)
			params.motion = (Vector3.DOWN - side) * 0.02  # into both, so both are reported
			var res := PhysicsTestMotionResult3D.new()
			PhysicsServer3D.body_test_motion(body.get_rid(), params, res)
			var seen := {}
			for i in res.get_collision_count():
				seen[Rider.collider_name(res.get_collider(i))] = true
			out.append([res.get_travel(), seen.size()])
		travels[ground_first] = out
		world.remove_child(ground)
		ground.free()
	body.queue_free()
	var same := 0
	var both := 0
	var apart := 0.0
	for k in TIE_SIDES:
		same += int(travels[true][k][0] == travels[false][k][0])
		both += int(travels[true][k][1] >= 2 and travels[false][k][1] >= 2)
		apart = maxf(apart, travels[true][k][0].distance_to(travels[false][k][0]))
	var t_ok := same == TIE_SIDES and both == TIE_SIDES
	print("a trunk and a %.0f° slope touched at once, on %d sides: both met on %d, the travel the same to the bit whichever was built first on %d (at most %.4f mm apart) -> %s"
			% [TIE_SLOPE_DEG, TIE_SIDES, both, same, apart * 1000.0, "PASS" if t_ok else "FAIL"])
	cam.global_position = _v(pr.start)
	tc.clear()
	tc.fill_now()
	await physics_frame
	return t_ok


## A slab whose top is a slope down toward +x through foot, as Terrain3D's collision is a static body of its own.
func _tie_ground(world: Node3D, foot: Vector3, slope: float) -> StaticBody3D:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40.0, 1.0, 40.0)
	shape.shape = box
	ground.add_child(shape)
	world.add_child(ground)
	var b := Basis(Vector3.BACK, -slope)
	ground.global_transform = Transform3D(b, foot - b.y * 0.5)
	return ground


## The frame time riding the probe's path through the map's densest small conifers, the boughs on and
## off in turn. Each frame the path's rider casts what the autopilot casts (a sphere 0.7 s ahead) and
## moves as the rider does (a capsule's test_move). Reported, not judged: no display, so no drawing, which
## colliders don't add to, and the machine may be shared.
func _cost(world: Node3D, cam: Camera3D, tc: Node3D, pr: Dictionary) -> void:
	var path: Array = pr.path
	var ball := SphereShape3D.new()
	ball.radius = Rider.RADIUS + 0.1
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.collision_mask = 1
	var body := CharacterBody3D.new()
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = Rider.RADIUS
	cap.height = 1.7
	cs.shape = cap
	body.add_child(cs)
	world.add_child(body)
	q.exclude = [body.get_rid()]
	var frames := {true: [], false: []}
	var updates := {true: [], false: []}
	var fills := {true: 0.0, false: 0.0}
	var live := {true: 0, false: 0}
	var step := COST_MS / 60.0
	for run in COST_RUNS * 2:
		var on := run % 2 == 1
		tc.clear()
		tc.boughs = on
		cam.global_position = _v(path[0])
		var t0 := Time.get_ticks_usec()
		tc.fill_now()
		fills[on] += (Time.get_ticks_usec() - t0) / 1000.0 / COST_RUNS
		await physics_frame
		var last := Time.get_ticks_usec()
		for f in COST_FRAMES:
			var at: float = f * step / float(path[1][0] - path[0][0])
			var i := mini(int(at), path.size() - 2)
			var p := _v(path[i]).lerp(_v(path[i + 1]), minf(at - i, 1.0))
			cam.global_position = p
			body.global_position = p
			var space := world.get_world_3d().direct_space_state
			q.transform = Transform3D(Basis.IDENTITY, p)
			q.motion = Vector3(COST_MS * 0.7, 0.0, 0.0)
			space.cast_motion(q)
			body.test_move(body.global_transform, Vector3(step, 0.0, 0.0))
			await physics_frame
			var now := Time.get_ticks_usec()
			frames[on].append(now - last)
			updates[on].append(tc.stats.last_update_usec)
			last = now
		live[on] = maxi(live[on], tc.stats.boughs)
	tc.boughs = true
	body.queue_free()
	for on in [false, true]:
		frames[on].sort()
		updates[on].sort()
	var n: int = frames[true].size()
	print("%s, %s (%d boughs in it): frame p50 %.3f ms without the boughs, %.3f ms with; p99 %.3f / %.3f ms; worst %.3f / %.3f ms; update p99 %.3f / %.3f ms; fill_now %.1f / %.1f ms; %d boughs live; %d frames each"
			% [pr.area, pr.bough_tile[0], pr.bough_tile[1],
			frames[false][n / 2] / 1000.0, frames[true][n / 2] / 1000.0,
			frames[false][n * 99 / 100] / 1000.0, frames[true][n * 99 / 100] / 1000.0,
			frames[false][-1] / 1000.0, frames[true][-1] / 1000.0,
			updates[false][n * 99 / 100] / 1000.0, updates[true][n * 99 / 100] / 1000.0,
			fills[false], fills[true], live[true], n])


func _v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
