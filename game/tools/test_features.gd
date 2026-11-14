# Checks the built features (scripts/features.gd, from pipeline/features.py's res://features.json) in
# res://seattle.tscn, headless:
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_features.gd
# - Profiles: every PROBE_M along each feature, on its axis and PROBE_EDGE_M inside both edges, a physics
#   ray straight down against the features' layer (front faces only) hits that feature's own collider
#   within PROFILE_M of the height features.json gives there (its profile, and bank). Its ends (the big
#   air's finish alone: its in-run starts in the air) meet the ground under them, the terrain or a model,
#   within ENDS_M: features.json holds engine heights, so a terrain exported again without features.py
#   run after it fails here.
# - The big air: the rider (scripts/rider.gd, no input, so it flies standing up, in the drag the landing
#   was shaped with) is sent off the lip at each of SOFT_MS along the takeoff's 25°, then at KNUCKLE_MS
#   to come down on the deck short of the knuckle. Its flight from the lip is stepped as rider.gd flies
#   (gravity, then drag, then the move, at 60 Hz) until the body is CLEAR_M past the lip's edge, and the
#   rider is set going there. Each touchdown's EFH is read from the contact's normal and the velocity
#   into it, v_perp² / 2g; every soft speed must land at EFH_MAX or less.
#   Then the rider is sent up the kicker with no jump, to reach the lip at each of SOFT_MS: it must leave
#   the lip within LIP_DEG of the takeoff's angle and land at EFH_MAX or less, on rider.gd's own reading.
# Writes res://features_test_out.json; exits 1 if a check fails.
extends SceneTree

const Features = preload("res://scripts/features.gd")
const Rider = preload("res://scripts/rider.gd")

const PROBE_M := 0.5
const PROBE_EDGE_M := 0.1
const STEP_GAP_M := 0.05    # samples keep this far from a step (the lip's back face)
const PROFILE_M := 0.1
const ENDS_M := 0.15
const SOFT_MS := [15.0, 16.5, 18.0]
const KNUCKLE_MS := 13.0
const EFH_MAX := 1.8
const CLEAR_M := 0.4        # m past the lip's edge the rider is set flying: the body is 0.3 m round
const RUN_UP_M := 1.5       # m up the kicker's straight the rider starts the ride up from
const LIP_DEG := 1.0
const REACH_MS := 0.2       # m/s the ride up may reach the lip off the speed it is sent for


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var fj := Features.load_data()
	var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://manifest.json"))
	var runs := Features.runs_of(m.courses)
	var scene: Node3D = load("res://seattle.tscn").instantiate()
	var ride := scene.get_node_or_null("Ride")
	if ride:
		scene.remove_child(ride)
		ride.free()
	get_root().add_child(scene)
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.current = true
	var terrain: Terrain3D = scene.get_node("Terrain3D")
	terrain.set_camera(cam)
	for i in 3:
		await physics_frame
	var space := scene.get_world_3d().direct_space_state
	print("scene loaded in %.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0))

	# Profiles.
	var features_rids: Array[RID] = []
	for body in scene.get_node("Features").get_children():
		features_rids.append((body as StaticBody3D).get_rid())
	var profiles := []
	var ok := true
	for f: Dictionary in fj.features:
		var body := scene.get_node_or_null("Features/%s" % f.id)
		var r := {"id": f.id, "type": f.type, "samples": 0, "missed": 0, "worst_m": 0.0, "worst_at": []}
		if body == null:
			r.missed = -1
			profiles.append(r)
			ok = false
			continue
		var steps := []
		for i in range(1, f.profile.size()):
			if absf(float(f.profile[i][0]) - float(f.profile[i - 1][0])) < 1e-6:
				steps.append(float(f.profile[i][0]))
		var sp := Features.span(f)
		var a: float = f.across[0] + PROBE_EDGE_M
		var b: float = f.across[1] - PROBE_EDGE_M
		var u := sp.x + STEP_GAP_M
		while u <= sp.y - STEP_GAP_M:
			if steps.any(func(w: float) -> bool: return absf(u - w) < STEP_GAP_M):
				u += PROBE_M
				continue
			for v in ([a, 0.0, b] if a < 0.0 and b > 0.0 else [a, (a + b) / 2.0, b]):
				var p := Features.frame_point(f, runs, u, v)
				var want := Features.top_y(f, u, v)
				var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, want + 5.0, p.y), Vector3(p.x, want - 5.0, p.y),
						Features.FEATURE_LAYER)
				q.hit_back_faces = false
				var hit := space.intersect_ray(q)
				r.samples += 1
				if hit.is_empty() or hit.collider != body:
					r.missed += 1
					continue
				var err := absf(hit.position.y - want)
				if err > r.worst_m:
					r.worst_m = err
					r.worst_at = [snappedf(u, 0.01), snappedf(v, 0.01)]
			u += PROBE_M
		r.worst_m = snappedf(r.worst_m, 0.001)
		r.ends_off_ground_m = []
		for w in ([sp.y] if f.type == "big air" else [sp.x, sp.y]):
			var p := Features.frame_point(f, runs, w, 0.0)
			var y := Features.profile_at(f.profile, w)
			var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, y + 3.0, p.y), Vector3(p.x, y - 3.0, p.y), 1,
					features_rids)
			var hit := space.intersect_ray(q)
			# Terrain3D's collision is only built round the camera: the terrain's own height, or a model's.
			var g := terrain.data.get_height(Vector3(p.x, 0.0, p.y))
			if not hit.is_empty():
				g = hit.position.y if is_nan(g) else maxf(g, hit.position.y)
			r.ends_off_ground_m.append(snappedf(y - g, 0.01) if not is_nan(g) else INF)
		r.pass = r.missed == 0 and r.worst_m <= PROFILE_M and r.ends_off_ground_m.all(
				func(e: float) -> bool: return absf(e) <= ENDS_M)
		ok = ok and r.pass
		profiles.append(r)
		print("%-18s %-8s %5d samples, %d missed, worst %.3f m at %s, ends %s m off the ground  %s" % [f.id,
				f.type, r.samples, r.missed, r.worst_m, r.worst_at, r.ends_off_ground_m, "PASS" if r.pass else "FAIL"])

	# The big air.
	var big: Dictionary = {}
	for f: Dictionary in fj.features:
		if f.type == "big air":
			big = f
	var rider: CharacterBody3D = Rider.new()
	scene.add_child(rider)
	var jumps := []
	for v in SOFT_MS + [KNUCKLE_MS]:
		var j: Dictionary = await _off_lip(big, runs, rider, cam, v)
		j.soft = v in SOFT_MS
		j.pass = not j.soft or (j.landed and j.efh_m <= EFH_MAX and j.v_in_matches_rider)
		ok = ok and j.pass
		jumps.append(j)
		print("big air off the lip at %.2f m/s, %.1f° up: lands %.1f m out on %.1f° snow, v_perp %.2f m/s, EFH %.2f m (rider.gd: %.2f m, %s)  %s"
				% [j.takeoff_ms, j.takeoff_deg, j.lands_m, j.slope_deg, j.v_perp_ms, j.efh_m, j.rider_efh_m, j.result,
				("PASS" if j.pass else "FAIL") if j.soft else "reported"])
	var ridden := []
	for v in SOFT_MS:
		var j: Dictionary = await _ride_up(big, runs, rider, cam, v)
		j.reach_ms = v
		j.pass = j.left and j.landed and absf(j.takeoff_ms - v) <= REACH_MS \
				and absf(j.takeoff_deg - float(big.design.takeoff_deg)) <= LIP_DEG and j.rider_efh_m <= EFH_MAX
		ok = ok and j.pass
		ridden.append(j)
		print("big air ridden up the kicker for %.1f m/s: leaves the lip at %.2f m/s, %.1f° up; lands %.1f m out, EFH %.2f m (%s)  %s"
				% [v, j.takeoff_ms, j.takeoff_deg, j.lands_m, j.rider_efh_m, j.result, "PASS" if j.pass else "FAIL"])
	var out := {"profiles": profiles, "big_air": jumps, "ridden_up_the_kicker": ridden, "pass": ok}
	var fo := FileAccess.open("res://features_test_out.json", FileAccess.WRITE)
	fo.store_string(JSON.stringify(out, " "))
	fo.close()
	print("%s in %.1fs" % ["PASS" if ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if ok else 1)


## The big air's lip (its top's middle) and the takeoff's direction, horizontal and up the kicker.
func _lip(f: Dictionary, runs: Dictionary) -> Array:
	var th := deg_to_rad(float(f.design.takeoff_deg))
	var h := deg_to_rad(float(f.frame.heading_deg))
	var dir := Vector3(sin(h), 0.0, -cos(h))
	var lip_xz := Features.frame_point(f, runs, 0.0, 0.0)
	return [Vector3(lip_xz.x, float(f.frame.origin[1]), lip_xz.y), dir, dir * cos(th) + Vector3.UP * sin(th)]


## Sends the rider off the big air's lip at v along the takeoff, and reads its touchdown.
func _off_lip(f: Dictionary, runs: Dictionary, rider: CharacterBody3D, cam: Camera3D, v: float) -> Dictionary:
	var l := _lip(f, runs)
	var lip: Vector3 = l[0]
	var dir: Vector3 = l[1]
	cam.global_position = lip + Vector3.UP * 3.0
	var p := lip
	var vel: Vector3 = l[2] * v
	var dt := 1.0 / Engine.physics_ticks_per_second
	var k: float = 0.5 * Rider.RHO * rider.profile.cda_up / Rider.MASS
	while Vector2(p.x - lip.x, p.z - lip.z).length() < CLEAR_M:
		vel.y -= Rider.G * dt
		vel -= vel * minf(k * vel.length() * dt, 1.0)
		p += vel * dt
	rider.set_physics_process(false)
	rider.place(p, dir)
	rider.move_and_slide()  # in the air: forgets the floor it last stood on
	var j := await _fly(rider, vel, lip, dir)
	j.left = true
	j.takeoff_ms = snappedf(v, 0.01)
	j.takeoff_deg = float(f.design.takeoff_deg)
	return j


## Sends the rider up the big air's kicker so it reaches the lip at about v, and reads where it leaves the
## lip (the last velocity on the snow) and its touchdown.
func _ride_up(f: Dictionary, runs: Dictionary, rider: CharacterBody3D, cam: Camera3D, v: float) -> Dictionary:
	var l := _lip(f, runs)
	var lip: Vector3 = l[0]
	var dir: Vector3 = l[1]
	var ramp: Vector3 = l[2]
	var th := deg_to_rad(float(f.design.takeoff_deg))
	cam.global_position = lip + Vector3.UP * 3.0
	var k: float = 0.5 * Rider.RHO * rider.profile.cda_up / Rider.MASS
	var v0 := sqrt(v * v + 2.0 * RUN_UP_M * (Rider.G * (sin(th) + rider.profile.mu_glide * cos(th)) + k * v * v))
	rider.set_physics_process(false)
	rider.place(lip - ramp * RUN_UP_M + (Vector3.UP * cos(th) - dir * sin(th)) * 0.02, dir)
	for i in 2:
		await physics_frame
	# Forgets the floor of the last landing, whose normal would take the first step's speed off the ramp.
	rider.move_and_slide()
	return await _fly(rider, ramp * v0, lip, dir)


## Lets the rider go at vel and watches for its touchdown: the contact's normal (the slide's floor
## collision) and the velocity it met the snow with (the last air velocity taken one more step through
## gravity and drag, as rider.gd flies), beside rider.gd's own reading of the landing; and, if it starts
## on the snow, where it left it.
func _fly(rider: CharacterBody3D, vel: Vector3, lip: Vector3, dir: Vector3) -> Dictionary:
	rider.velocity = vel
	rider.set_physics_process(true)
	var out := {"left": false, "landed": false, "takeoff_ms": 0.0, "takeoff_deg": 0.0, "lands_m": 0.0,
			"slope_deg": 0.0, "v_perp_ms": 0.0, "efh_m": 0.0, "rider_efh_m": 0.0, "result": "",
			"v_in_matches_rider": false}
	var dt := 1.0 / Engine.physics_ticks_per_second
	var k: float = 0.5 * Rider.RHO * rider.profile.cda_up / Rider.MASS
	var was_snow := false
	var on_ramp := 0
	var v_last := vel
	var air := 0.0
	for tick in 600:
		await physics_frame
		# The touchdown: the step that met the snow left the body on the floor, and rider.gd takes the
		# landing at the next step (on_snow is still false here).
		if rider.is_on_floor() and not rider.on_snow and air > Rider.LAND_AIR_S:
			var n := Vector3.ZERO
			for i in rider.get_slide_collision_count():
				var c := rider.get_slide_collision(i)
				if c.get_normal().y >= Rider.WALL_NORMAL_Y:
					n = c.get_normal()
			if n == Vector3.ZERO:
				n = rider.get_floor_normal()
			var v_in := v_last + Vector3(0.0, -Rider.G * dt, 0.0)
			v_in -= v_in * minf(k * v_in.length() * dt, 1.0)
			var vp := maxf(-v_in.dot(n), 0.0)
			var at := rider.global_position - lip
			out.landed = true
			out.lands_m = snappedf(Vector3(at.x, 0.0, at.z).dot(dir), 0.1)
			out.slope_deg = snappedf(rad_to_deg(acos(clampf(n.y, -1.0, 1.0))), 0.1)
			out.v_perp_ms = snappedf(vp, 0.01)
			out.efh_m = snappedf(vp * vp / (2.0 * Rider.G), 0.01)
			out.v_in_matches_rider = v_in.distance_to(rider._touch_v) < 1e-3
			await physics_frame
			if rider.landings.size() > 0:
				out.rider_efh_m = snappedf(rider.landings[-1].efh, 0.01)
				out.result = rider.landings[-1].result
			break
		if rider.on_snow:
			on_ramp += 1
		if was_snow and not rider.on_snow and not out.left and on_ramp >= 2:
			out.left = true
			out.takeoff_ms = snappedf(v_last.length(), 0.01)
			out.takeoff_deg = snappedf(rad_to_deg(atan2(v_last.y, Vector2(v_last.x, v_last.z).length())), 0.1)
		if not rider.on_snow:
			air += dt
		was_snow = rider.on_snow
		v_last = rider.velocity
	rider.set_physics_process(false)
	return out
