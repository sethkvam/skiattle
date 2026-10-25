# Headless check of res://scripts/tree_collision.gd (streamed trunk colliders):
#   - a ray at 1 m above the ground hits a known trunk at its surface; a ray across the gap
#     between two trunks misses; a sphere query overlaps the trunk and not the gap;
#   - a skier-sized capsule sliding at the trunk stops at it;
#   - timings: node start-up, the first fill around the camera, the per-frame update cost while
#     the camera skis through the densest forest, and the refill after a 3 km teleport.
# usage:
#   python3 tools/tree_probe.py probe.json
#   godot --headless --path game --script res://tools/test_tree_collision.gd -- probe.json
# probe.json names the collision data dir and the probes; tools/validate.sh writes a fresh one each run.
extends SceneTree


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
	print("startup: node ready %.3f ms; first fill %.1f ms: %d cells, %d trunks, %d tiles read, %d shapes"
			% [t_ready / 1000.0, t_fill / 1000.0, tc.stats.cells, tc.stats.trunks, tc.stats.tile_loads, tc._shapes.size()])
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
	print("fill_now after clear(): %.1f ms for %d cells / %d trunks"
			% [(Time.get_ticks_usec() - t0) / 1000.0, tc.stats.cells, tc.stats.trunks])
	print("RESULT: %s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)


func _v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
