# The chase camera down a map's steepest runs, on skis under the autopilot, through the Ride node, as a player sees it
# (task W3, from the probe #148's review wrote). Ranks the map's runs by the share of their line steeper than STEEP_DEG,
# rides the first few, and for each prints a CUT line for every frame the eye moves over 1 m from the head, then a
# PROBE line: frames under 3 m from the head, risen, to a side, the head out of view, its ray blocked, the eye under
# 0.3 m over the ground, the swaps between risen and not (and those within 0.5 s of the last), and how far the eye
# moved from the head in a frame. A probe, not a gate step: it fails nothing.
#   godot --headless --fixed-fps 60 --path game --script res://tools/probe_chase_camera.gd -- <scene> [runs, default 3] [s each, default 75]
extends SceneTree

const Scratch = preload("res://tools/scratch.gd")
const HEAD_M := 1.6
const STEEP_DEG := 28.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var count := int(args[1]) if args.size() > 1 else 3
	var secs := float(args[2]) if args.size() > 2 else 75.0
	Scratch.saves()
	get_root().size = Vector2i(1920, 1080)
	var scene: Node3D = load(args[0]).instantiate()
	get_root().add_child(scene)
	for i in 5:
		await physics_frame
	var ride: Node = scene.get_node("Ride")
	while ride.courses.is_empty():
		await physics_frame
	ride._use_profile("ski")
	var ranked: Array = []
	for c in ride.courses:
		var steep := 0
		var n := 0
		var s := 0.0
		while s + 10.0 < c.length:
			var a: Vector3 = c.point_at(s)
			var b: Vector3 = c.point_at(s + 10.0)
			var flat := Vector2(b.x - a.x, b.z - a.z).length()
			if rad_to_deg(atan2(a.y - b.y, flat)) > STEEP_DEG:
				steep += 1
			n += 1
			s += 10.0
		if n > 20:
			ranked.append([float(steep) / n, c])
	ranked.sort_custom(func(x, y): return x[0] > y[0])
	for k in mini(count, ranked.size()):
		await _ride(ride, ranked[k][1], ranked[k][0], secs)
	quit(0)


func _ride(ride: Node, c, share: float, secs: float) -> void:
	ride.start_run(c)
	while ride.state == ride.State.COUNT:
		await physics_frame
	ride.toggle_autopilot()
	var cam: Camera3D = ride.chase
	var r: CharacterBody3D = ride.rider
	var space := r.get_world_3d().direct_space_state
	var tick := 0
	var last := Vector3.ZERO
	var moves: Array[float] = []
	var near := 0      # ticks under 3 m from the head
	var risen := 0     # ticks more than 20 deg over the head
	var side := 0      # ticks more than 30 deg round from straight behind
	var unseen := 0    # ticks the head is out of view
	var blocked := 0   # ticks the ray from the eye to the head meets something
	var steep := 0     # ticks the rider goes down more than STEEP_DEG
	var swaps := 0     # times it went between risen and not
	var quick := 0     # of those, within 0.5 s of the one before
	var was_risen := false
	var last_swap := -1000
	var low := 0       # ticks the eye is under 0.3 m over the snow
	var swap_at := PackedStringArray()
	while ride.state == ride.State.RIDE and tick < int(secs * 60.0):
		await physics_frame
		tick += 1
		var head: Vector3 = r.global_position + Vector3.UP * HEAD_M
		var off: Vector3 = cam.global_position - head
		var m := off.length()
		var elev := rad_to_deg(asin(clampf(off.y / maxf(m, 0.001), -1.0, 1.0)))
		var flat := off * Vector3(1.0, 0.0, 1.0)
		var around := absf(rad_to_deg((-cam._dir).angle_to(flat))) if flat.length() > 0.1 else 0.0
		if tick > 1:
			moves.append((off - last).length())
			if (off - last).length() > 1.0 and cam.has_method("_wanted"):
				var lm := last.length()
				var le := rad_to_deg(asin(clampf(last.y / maxf(lm, 0.001), -1.0, 1.0)))
				var rv: Vector3 = r.velocity
				print("CUT %s at %.2f s: %.2f m in the tick; from %.2f m and %.0f deg up to %.2f m and %.0f deg up; at its spot %s; rider %.1f m/s going down %.0f deg, on snow %s; under the old eye: %s" % [
						c.name, tick / 60.0, (off - last).length(), lm, le, m, elev, _at_spot(cam),
						rv.length(), rad_to_deg(atan2(-rv.y, Vector2(rv.x, rv.z).length())), r.on_snow,
						"clear" if cam._clear(head, head + last) else "not clear"])
		last = off
		near += 1 if m < 3.0 else 0
		side += 1 if around > 30.0 else 0
		unseen += 0 if cam.is_position_in_frustum(head) else 1
		blocked += 0 if space.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, head, 1)).is_empty() else 1
		var v: Vector3 = r.velocity
		if v.length() > 4.0 and rad_to_deg(atan2(-v.y, Vector2(v.x, v.z).length())) > STEEP_DEG:
			steep += 1
		var under := space.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position + Vector3.DOWN * 0.3, 1))
		low += 0 if under.is_empty() else 1
		var now_risen := elev > 20.0
		risen += 1 if now_risen else 0
		if tick > 1 and now_risen != was_risen:
			swaps += 1
			if tick - last_swap < 30:
				quick += 1
			if swap_at.size() < 12:
				swap_at.append("%.2f" % (tick / 60.0))
			last_swap = tick
		was_risen = now_risen
	moves.sort()
	var big := 0
	var cuts := 0
	for d in moves:
		big += 1 if d > 0.25 else 0
		cuts += 1 if d > 1.0 else 0
	print("PROBE %s (%.0f %% of its line over %.0f deg): %d ticks, s %.0f m, fallen %s; rider steep %d; under 3 m %d, risen %d, to a side %d, head out of view %d, ray to the head blocked %d, eye under 0.3 m over the ground %d; risen swaps %d (%d within 0.5 s of the last; first at %s s); offset moved a tick: median %.3f, p99 %.3f, max %.3f m, over 0.25 m %d, over 1 m %d" % [
			c.name, share * 100.0, STEEP_DEG, tick, ride.s, r.fallen, steep, near, risen, side, unseen, blocked, low, swaps, quick,
			", ".join(swap_at), moves[moves.size() / 2] if not moves.is_empty() else 0.0,
			moves[int(moves.size() * 0.99)] if not moves.is_empty() else 0.0, moves[-1] if not moves.is_empty() else 0.0, big, cuts])
	ride.show_menu()
	await physics_frame


## Whether the camera stands at the spot it wants. _wanted() keeps whether it is looking round, so that is put back.
func _at_spot(cam: Camera3D) -> bool:
	var was: bool = cam._round
	var at := cam.global_position.distance_to(cam._wanted()) < 0.05
	cam._round = was
	return at
