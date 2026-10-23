# The rider on simple ground, headless, against the speeds its physics should give:
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_rider_physics.gd
# A straight run down a 20° plane, tucked, from rest: after t seconds the speed is set by gravity
# along the slope, gliding friction, drag and the push below SKATE_MAX (integrated here
# independently of the rider). Run on a box and on a heightmap, the shape Terrain3D uses.
# A steady carve on the flat never comes out faster than coasting straight: turning hands back
# at most the energy the edges take. And skis on water slow as planing drag and air drag say
# (integrated here), until below V_PLANE the rider sinks.
# On a 30° side slope a stopped rider with its skis across the fall line holds its edges and
# stays put, and pushing with the skis pointing straight up, it steps up at CLIMB_V.
extends SceneTree

const Rider = preload("res://scripts/rider.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	get_root().add_child(world)
	var ok := true
	for kind in ["box", "heightmap"]:
		var slope := deg_to_rad(20.0)
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		if kind == "box":
			var box := BoxShape3D.new()
			box.size = Vector3(40.0, 1.0, 600.0)
			cs.shape = box
			cs.position.y = -0.5
			body.rotation.x = -slope  # falls away towards -z
		else:
			var hm := HeightMapShape3D.new()
			hm.map_width = 21
			hm.map_depth = 301
			var data := PackedFloat32Array()
			for j in hm.map_depth:
				for i in hm.map_width:
					data.append(-(150 - j) * 2.0 * tan(slope))  # 2 m cells, falling towards -z
			hm.map_data = data
			cs.shape = hm
			cs.scale = Vector3(2.0, 1.0, 2.0)
		body.add_child(cs)
		world.add_child(body)
		var rider: CharacterBody3D = Rider.new()
		world.add_child(rider)
		await physics_frame
		rider.place(Vector3(0, 0.05, 0), Vector3.FORWARD)
		rider.tuck = true
		var dt := 1.0 / Engine.physics_ticks_per_second
		var v_ref := 0.0
		var k: float = 0.5 * rider.RHO * rider.CDA_TUCK / rider.MASS
		var line := "%-9s" % kind
		for i in int(6.0 / dt):
			await physics_frame
			var push: float = rider.SKATE if v_ref < rider.SKATE_MAX else 0.0
			v_ref += (rider.G * (sin(slope) - rider.MU_GLIDE * cos(slope)) - k * v_ref * v_ref + push) * dt
			if (i + 1) % 60 == 0:
				line += "  t%d %.1f/%.1f" % [(i + 1) / 60, rider.velocity.length(), v_ref]
		var err := absf(rider.velocity.length() - v_ref) / v_ref
		print(line, "  -> %s (%.0f%% off)" % ["PASS" if err < 0.05 else "FAIL", err * 100.0])
		ok = ok and err < 0.05
		rider.queue_free()
		body.queue_free()
		await physics_frame
	ok = await _carve(world) and ok
	ok = await _skim(world) and ok
	ok = await _side_slope(world) and ok
	quit(0 if ok else 1)


## A flat box on `layer`, top at y = 0.
func _flat(world: Node3D, size: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position.y = -0.5 * size.y
	body.add_child(cs)
	body.collision_layer = layer
	world.add_child(body)
	return body


## The rider on the flat at v0 along -z, standing up; steer held for 6 s. Returns its speed.
func _coast(world: Node3D, steer: float, v0: float) -> float:
	var body := _flat(world, Vector3(200.0, 1.0, 200.0), 1)
	var rider: CharacterBody3D = Rider.new()
	world.add_child(rider)
	await physics_frame
	rider.place(Vector3(0, 0.05, 60.0), Vector3.FORWARD)
	rider.velocity = Vector3.FORWARD * v0
	rider.steer = steer
	for i in 6 * Engine.physics_ticks_per_second:
		await physics_frame
	var v := rider.velocity.length()
	rider.queue_free()
	body.queue_free()
	await physics_frame
	return v


func _carve(world: Node3D) -> bool:
	var straight: float = await _coast(world, 0.0, 12.0)
	var carved: float = await _coast(world, 0.3, 12.0)
	var ok := carved <= straight + 0.05
	print("carve     12 m/s for 6 s: straight %.2f, carving %.2f m/s  -> %s" % [straight, carved,
			"PASS" if ok else "FAIL (a turn added speed)"])
	return ok


func _skim(world: Node3D) -> bool:
	var water := _flat(world, Vector3(60.0, 1.0, 600.0), Rider.WATER_LAYER)
	var rider: CharacterBody3D = Rider.new()
	world.add_child(rider)
	await physics_frame
	rider.place(Vector3(0, 0.05, 250.0), Vector3.FORWARD)
	rider.velocity = Vector3.FORWARD * 13.0
	rider.tuck = true
	var dt := 1.0 / Engine.physics_ticks_per_second
	var k: float = 0.5 * Rider.RHO * Rider.CDA_TUCK / Rider.MASS
	var v_ref := 13.0
	var worst := 0.0
	var line := "skim    "
	var t := 0.0
	var t_sink := -1.0
	while t < 12.0:
		await physics_frame
		t += dt
		if v_ref >= Rider.V_PLANE:
			var trim: float = Rider.TRIM_MAX * pow(Rider.V_PLANE / v_ref, 2.0)
			v_ref -= (Rider.G * tan(trim) + 0.5 * Rider.RHO_WATER * Rider.CF_WET * Rider.WET_AREA * v_ref * v_ref
					/ Rider.MASS + k * v_ref * v_ref) * dt
			if not rider.sunk and t > 0.1:
				worst = maxf(worst, absf(rider.velocity.length() - v_ref) / v_ref)
			if int(t / dt + 0.5) % 60 == 0:
				line += "  t%d %.1f/%.1f" % [roundi(t), rider.velocity.length(), v_ref]
		elif t_sink < 0.0:
			t_sink = t
		if t_sink > 0.0 and t > t_sink + 1.0:
			break
	var sank_in_time: bool = rider.sunk and rider.global_position.y < -0.5
	var ok := worst < 0.05 and sank_in_time
	print(line, "  -> %s (%.0f%% off while planing; %s %.1f s after the model's %.1f m/s)" % [
			"PASS" if ok else "FAIL", worst * 100.0, "sunk" if sank_in_time else "still up", t - t_sink, Rider.V_PLANE])
	rider.queue_free()
	water.queue_free()
	await physics_frame
	return ok


## A rider stopped on a 30° slope for 5 s, skis across the fall line and standing, then skis
## pointing up it and pushing. Returns whether it held still and then climbed at CLIMB_V.
func _side_slope(world: Node3D) -> bool:
	var slope := deg_to_rad(30.0)
	var body := _flat(world, Vector3(200.0, 1.0, 200.0), 1)
	body.rotation.z = slope  # rises towards +x
	var rider: CharacterBody3D = Rider.new()
	world.add_child(rider)
	await physics_frame
	rider.place(Vector3(0, 0.05, 0), Vector3.FORWARD)
	for i in 30:  # down onto the snow
		await physics_frame
	var p0 := rider.global_position
	for i in 5 * Engine.physics_ticks_per_second:
		await physics_frame
	var slid := rider.global_position.distance_to(p0)
	rider.heading = Vector3.RIGHT
	rider.tuck = true
	var y0 := rider.global_position.y
	for i in 5 * Engine.physics_ticks_per_second:
		await physics_frame
	var climb := (rider.global_position.y - y0) / 5.0
	var ok := slid < 0.01 and absf(climb - Rider.CLIMB_V) < 0.05
	print("side slope 30°: stopped across it 5 s, slid %.3f m; stepping up it %.2f m/s up (CLIMB_V %.2f)  -> %s"
			% [slid, climb, Rider.CLIMB_V, "PASS" if ok else "FAIL"])
	rider.queue_free()
	body.queue_free()
	await physics_frame
	return ok
