# The chase camera down a map's steepest runs, on skis under the autopilot, through the Ride node, as a player sees it
# (task W3, from the probe #148's review wrote). Ranks the map's runs by the share of their line steeper than STEEP_DEG,
# rides the first few, and for each prints a CUT line for every frame the eye moves over 1 m from the head, then a
# PROBE line: frames under 3 m from the head, risen, to a side, the head out of view, its ray blocked, the eye under
# 0.3 m over the ground, the swaps between risen and not (and those within 0.5 s of the last), and how far the eye
# moved from the head in a frame. Then (task U9) a TUCK line: how far back, how high over the soles, how high over the snow under it and how
# wide the camera stood in the ticks tucked on the snow over FAST_MS; an AIR line for each air over AIR_MIN_S: how far the camera pulled back,
# and the share of the air the spot it landed on was in the frame; and a RIDE line, a hash of where the rider was and how
# fast on every tick, which two cameras that move no ride print alike. A probe, not a gate step: it fails nothing.
#   godot --headless --fixed-fps 60 --path game --script res://tools/probe_chase_camera.gd -- <scene> [runs, default 3, or names with commas between] [s each, default 75] [bomb]
# With `bomb` the autopilot only steers: W is held and the brake never is, as a player takes a hill.
extends SceneTree

const Scratch = preload("res://tools/scratch.gd")
const HEAD_M := 1.6
const STEEP_DEG := 28.0
const FAST_MS := 15.0   # m/s, the TUCK line's floor: 54 km/h
const AIR_MIN_S := 0.5  # s, the shortest air with a line of its own


## The autopilot's steering with the tuck held and the brake let go.
class Bomb:
	var bot: Object

	func drive(r, delta: float) -> void:
		bot.drive(r, delta)
		r.tuck = true
		r.brake = false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var named: PackedStringArray = args[1].split(",") if args.size() > 1 and not args[1].is_valid_int() else PackedStringArray()
	var count := int(args[1]) if args.size() > 1 and named.is_empty() else 3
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
		if named.has(c.name) if not named.is_empty() else n > 20:
			ranked.append([float(steep) / n, c])
	ranked.sort_custom(func(x, y): return x[0] > y[0])
	for k in ranked.size() if not named.is_empty() else mini(count, ranked.size()):
		await _ride(ride, ranked[k][1], ranked[k][0], secs)
	quit(0)


func _ride(ride: Node, c, share: float, secs: float) -> void:
	ride.start_run(c)
	while ride.state == ride.State.COUNT:
		await physics_frame
	ride.toggle_autopilot()
	if OS.get_cmdline_user_args().has("bomb"):
		var bomb := Bomb.new()
		bomb.bot = ride.autopilot
		ride.rider.driver = bomb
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
	var rounds := 0    # times it began to look round
	var was_round := false
	var tucks := []    # [m back, m over the soles, vertical fov, m over the snow] of each tick tucked on the snow over FAST_MS
	var top := 0.0
	var air := []      # [eye, fov, m from the head] of each tick of the air under way
	var sha := HashingContext.new()
	sha.start(HashingContext.HASH_SHA256)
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
		top = maxf(top, r.velocity.length())
		sha.update(var_to_bytes([r.global_position, r.velocity]))
		rounds += 1 if cam._round and not was_round else 0
		was_round = cam._round
		if r.on_snow and r.tuck and r.velocity.length() > FAST_MS:
			var snow := space.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position + Vector3.DOWN * 50.0, 1))
			tucks.append([Vector2(off.x, off.z).length(), off.y + HEAD_M, cam.fov, 50.0 if snow.is_empty() else cam.global_position.y - snow.position.y])
		if r.mode() == r.Mode.AIR:
			air.append([cam.global_transform, cam.fov, m])
		else:
			if air.size() > AIR_MIN_S * 60.0:
				_print_air(c.name, tick, air, r.global_position)
			air = []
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
	print("SPEED %s: top %.1f km/h, %d landings, %d crashes" % [c.name, top * 3.6, r.landings.size(), r.crashes.size()])
	print("TUCK %s: %d ticks tucked over %.0f km/h; median %.2f m back, %.2f m over the soles, %.2f m over the snow, %.1f deg; widest %.1f deg; looked round %d times" % [
			c.name, tucks.size(), FAST_MS * 3.6, _median(tucks, 0), _median(tucks, 1), _median(tucks, 3), _median(tucks, 2),
			tucks.reduce(func(most, t): return maxf(most, t[2]), 0.0), rounds])
	print("RIDE %s: %s" % [c.name, sha.finish().hex_encode().left(16)])
	ride.show_menu()
	await physics_frame


func _median(rows: Array, i: int) -> float:
	var col := rows.map(func(row): return row[i])
	col.sort()
	return col[col.size() / 2] if not col.is_empty() else 0.0


## One air, now that it is known where it came down (`spot`): on a 16:9 frame, the share of it the spot was inside.
func _print_air(run: String, tick: int, air: Array, spot: Vector3) -> void:
	var seen := 0
	for a: Array in air:
		var p: Vector3 = a[0].affine_inverse() * spot
		var h := -p.z * tan(deg_to_rad(a[1]) / 2.0)
		seen += 1 if p.z < 0.0 and absf(p.y) < h and absf(p.x) < h * 16.0 / 9.0 else 0
	print("AIR %s, down at %.2f s after %.2f s: %.2f m from the head at takeoff, %.2f m at the most; the landing in the frame for %.0f %% of it" % [
			run, tick / 60.0, air.size() / 60.0, air[0][2], air.map(func(a): return a[2]).max(), 100.0 * seen / air.size()])


## Whether the camera stands at the spot it wants. _wanted() keeps whether it is looking round, so that is put back.
func _at_spot(cam: Camera3D) -> bool:
	var was: bool = cam._round
	var at := cam.global_position.distance_to(cam._wanted()) < 0.05
	cam._round = was
	return at
