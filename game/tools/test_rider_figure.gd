# The jointed figure, on all three profiles, with a real rider on a made slope and a flat:
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_rider_figure.gd
# Reads the joints in a tuck, a carve each way, the air with each grab, a crash, getting up and prone, each
# against standing in the joint the pose names; the segment lengths against Drillis and Contini; that the
# feet stay on the plank and a grab's hand reaches the part it names; that carving skis stay level on the snow
# with the inside leg folded; the ski spacing; the wind-up and the whip into a spin; that a held grab grows with
# its hand still on the plank; that a pose blends over about 0.15 s;
# that the figure has no collision and writes nothing to the rider; and on skins that a stride slides the
# skis apart with the feet on them, that the skins show over the ski, and that a change-over bends to the
# plank and hands on to the next profile's figure with no jump. Down, the head and shoulders are out of the
# snow, and from the side the plank covers little of the body. On foot (walker.gd's figure) the hips are
# square to the way it walks, and the chase camera sees the head and the chest past the plank on the back.
# Exits 1 on any failure.
# With `-- --dump <file>` it writes every part of every pose as JSON for tools/figure_preview.py, which
# draws them on the CPU: a headless run has no pictures.
extends SceneTree

const Rider = preload("res://scripts/rider.gd")
const Figure = preload("res://scripts/rider_figure.gd")
const PROFILES := ["ski", "snowboard", "splitboard", "snowskate"]
const CHASE_HEAD_Y := 1.6  # chase_camera.gd looks from here
const CHASE_BACK := 6.0    # m behind, chase_camera.gd's distance ...
const CHASE_HEIGHT := 2.3  # ... and its height, a second eye to the task's CHASE_HEAD_Y
const SIDE_OFF := 3.6      # m, capture.gd's side view of a crash, from 0.30 m up at the point 0.25 m up over the rider
const PLANK_SHARE := 0.25  # the most of the body's rect, seen from the side down, that the plank's rect may cover
const SLOPE_DEG := 30.0
const SLOPE_AT := Vector3(0.0, 0.0, -1500.0)  # a point on the slope, which falls towards -z through it

var _world: Node3D
var _ok := true
var _dump := {}
var _profile_name := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	_world = Node3D.new()
	get_root().add_child(_world)
	_slab(Vector3.ZERO, 0.0, 400.0)  # the flat, around the origin
	_slab(SLOPE_AT, SLOPE_DEG, 3000.0)  # the slope, falling towards -z, clear of the flat
	for i in 3:
		await physics_frame
	for name_of in PROFILES:
		_profile_name = name_of
		_dump[name_of] = {}
		print("-- ", name_of)
		await _lengths()
		await _riding()
		await _blend_and_writes()
		await _on_foot()
		if _profile_name in ["ski", "splitboard"]:
			await _on_skins()
	var args := Array(OS.get_cmdline_user_args())
	var at := args.find("--dump")
	if at >= 0:
		var f := FileAccess.open(args[at + 1], FileAccess.WRITE)
		f.store_string(JSON.stringify(_dump))
		f.close()
	print("figure: %s in %.1f s" % ["PASS" if _ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if _ok else 1)


## A slab `length` long, falling towards -z by deg, whose top passes through `at`.
func _slab(at: Vector3, deg: float, length: float) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400.0, 1.0, length)
	cs.shape = box
	body.add_child(cs)
	body.rotation.x = deg_to_rad(-deg)
	body.position = at - body.basis.y * 0.5
	_world.add_child(body)


func _check(label: String, good: bool) -> void:
	print("  %-74s -> %s" % [label, "PASS" if good else "FAIL"])
	_ok = _ok and good


func _new_rider() -> CharacterBody3D:
	var rider: CharacterBody3D = Rider.new()
	rider.profile = load("res://riders/%s.tres" % _profile_name)
	_world.add_child(rider)
	return rider


func _free(rider: Node) -> void:
	rider.queue_free()
	await physics_frame


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


## Drillis and Contini's fractions of 1.75 m, read back off the joints; the head over the soles standing.
func _lengths() -> void:
	var rider := _new_rider()
	rider.set_physics_process(false)
	rider.place(Vector3(0.0, 0.5, 0.0), Vector3.FORWARD)
	await _frames(3)
	var fig: Figure = rider.figure
	var lengths := {
		"thigh": [fig.joint("HipL"), fig.joint("KneeL"), (0.530 - 0.285) * 1.75],
		"shin": [fig.joint("KneeL"), fig.joint("AnkleL"), (0.285 - 0.039) * 1.75],
		"upper arm": [fig.joint("ShoulderR"), fig.joint("ElbowR"), 0.186 * 1.75],
		"forearm": [fig.joint("ElbowR"), fig.joint("WristR"), 0.146 * 1.75],
	}
	var worst := 0.0
	for k: String in lengths:
		var row: Array = lengths[k]
		worst = maxf(worst, absf(row[0].global_position.distance_to(row[1].global_position) - row[2]))
	_check("thigh, shin, upper arm and forearm against the table: worst off by %.4f m" % worst, worst < 0.001)
	var shoulders: float = fig.joint("ShoulderL").global_position.distance_to(fig.joint("ShoulderR").global_position)
	_check("shoulders %.3f m apart (0.259 H = %.3f m)" % [shoulders, 0.259 * 1.75], absf(shoulders - 0.259 * 1.75) < 0.002)
	var head: float = fig.head_position().y - rider.global_position.y
	_check("standing, the head is %.3f m over the soles, within 0.1 m of %.1f m" % [head, CHASE_HEAD_Y], absf(head - CHASE_HEAD_Y) <= 0.1)
	_check("no collision in the figure", fig.find_children("*", "CollisionObject3D", true, false).is_empty())
	var parts := fig.find_children("*", "MeshInstance3D", true, false)
	var shadows := true
	for m: MeshInstance3D in parts:
		shadows = shadows and m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_check("%d parts, all casting shadows" % parts.size(), shadows and parts.size() >= 18)
	_snapshot("stand", rider)
	await _free(rider)


## Rides the poses the rider's own physics makes. Standing's joints are what each one is held against.
func _riding() -> void:
	var rider := _new_rider()
	var fig: Figure = rider.figure
	rider.place(Vector3(0.0, 0.05, 0.0), Vector3.FORWARD)
	await _frames(40)
	var stand := fig.angles()
	_snapshot("ride", rider)
	if rider.profile.stance == 0:
		_spacing(rider, "standing", 2.0 * Figure.SKI_X)

	# A tuck, at speed on the slope.
	await _to_slope(rider, 12.0)
	rider.tuck = true
	await _frames(45)
	_require_speed(rider)
	var tuck := fig.angles()
	_check("tuck: knee %.0f° (standing %.0f°), hip %.0f° (%.0f°), spine+pelvis %.0f° (%.0f°)" % [_deg(tuck.knee_l), _deg(stand.knee_l),
			_deg(tuck.hip_l), _deg(stand.hip_l), _deg(tuck.pelvis_pitch + tuck.spine_pitch), _deg(stand.pelvis_pitch + stand.spine_pitch)],
			tuck.knee_l > stand.knee_l + 0.5 and tuck.pelvis_pitch + tuck.spine_pitch > stand.pelvis_pitch + stand.spine_pitch + 0.3)
	var head: float = fig.to_local(fig.head_position()).y
	_check("tuck: the head comes down to %.2f m" % head, head < 1.25)
	_snapshot("tuck", rider)
	rider.tuck = false

	# A carve each way.
	var leans := {}
	for steer in [-1.0, 1.0]:
		await _to_slope(rider, 14.0)
		rider.steer = steer
		await _frames(24)
		var a := fig.angles()
		leans[steer] = a
		rider.steer = 0.0
		_snapshot("carve_left" if steer < 0.0 else "carve_right", rider)
		var accel: float = minf(rider.velocity.length() * absf(_turn_rate(rider)), rider.profile.edge_hold * Rider.G)
		var edge: float = minf(atan2(accel, Rider.G), Figure.EDGE_MAX)
		_check("carve steer %+.0f: over %+.0f° (the edge %.0f°), and the spine stands back up %+.0f° roll, %+.0f° pitch" % [steer, _deg(a.lean), _deg(edge),
				_deg(a.spine_roll), _deg(a.spine_pitch - stand.spine_pitch)],
				a.lean * steer > 0.25 and absf(absf(a.lean) - edge) < 0.12)
		if rider.profile.stance == 0:
			_uneven(rider, steer, a, stand)
	_check("the two carves lean opposite ways, by the same", leans[-1.0].lean * leans[1.0].lean < 0.0
			and absf(absf(leans[-1.0].lean) - absf(leans[1.0].lean)) < 0.1)

	# A skid: square across the slope with the brake on, or sliding.
	await _to_slope(rider, 12.0)
	rider.brake = true
	await _frames(12)
	var skid := fig.angles()
	_check("skid: knee %.0f° (standing %.0f°)" % [_deg(skid.knee_l), _deg(stand.knee_l)], skid.knee_l > stand.knee_l + 0.15)
	_snapshot("skid", rider)
	rider.brake = false

	# A jump's crouch, its extension, then each grab; with a spin held, the wind-up and the whip (not on a deck).
	rider.place(Vector3(0.0, 0.05, 0.0), Vector3.FORWARD)
	await _frames(20)
	var spins: bool = rider.profile.kind != "snowskate"
	rider.jump = true
	rider.spin = 1.0 if spins else 0.0
	await _frames(36)
	var crouch := fig.angles()
	_check("jump held: knee %.0f° (standing %.0f°)" % [_deg(crouch.knee_l), _deg(stand.knee_l)], crouch.knee_l > stand.knee_l + 0.4)
	_snapshot("crouch", rider)
	rider.jump = false
	await _frames(9)
	var long := fig.angles()
	_check("off the jump: knee %.0f°, longer than standing" % _deg(long.knee_l), long.knee_l < stand.knee_l and not rider.on_snow)
	_snapshot("extend", rider)
	if spins:
		var wound: float = crouch.spine_yaw - stand.spine_yaw
		var whipped: float = long.spine_yaw - stand.spine_yaw
		_check("spin right held: wound up %+.0f° against it in the crouch, %+.0f° into it off the lip" % [_deg(wound), _deg(whipped)], wound > 0.5 and whipped < -0.7)
	if rider.profile.stance == 0:
		_spacing(rider, "in the air", 2.0 * Figure.SKI_X_AIR)
	rider.spin = 0.0
	await _grabs(rider, stand)
	if spins:
		_held_grabs(rider)

	# A crash, and getting up.
	await _crash(rider, stand)

	# The board's switch stance, by the rider's own state.
	if rider.profile.rides_switch:
		rider.place(Vector3(0.0, 0.05, 0.0), Vector3.FORWARD)
		await _frames(20)
		var regular := fig.angles()
		rider.riding_switch = true
		await _frames(20)
		var sw := fig.angles()
		_check("switch: the rig turns round (%.0f°), the head looks over the other shoulder (%.0f° from %.0f°)" % [_deg(sw.rig_yaw), _deg(sw.head_yaw), _deg(regular.head_yaw)],
				absf(sw.rig_yaw) > 3.0 and sw.head_yaw * regular.head_yaw < 0.0)
		_check("switch: the chest opens the other way (%.0f° from %.0f° off the plank)" % [_deg(sw.pelvis_yaw + sw.spine_yaw), _deg(regular.pelvis_yaw + regular.spine_yaw)],
				absf(sw.pelvis_yaw + sw.spine_yaw) > absf(regular.pelvis_yaw + regular.spine_yaw) + 0.5)
		_snapshot("switch", rider)
		rider.riding_switch = false

	# A manual's lift, on a deck.
	if rider.profile.deck_free:
		await _to_slope(rider, 10.0)
		rider.grab = true
		await _frames(30)
		var m := fig.angles()
		_check("manual: the deck's nose up %.0f°" % _deg(m.plank_pitch), rider._manual and absf(m.plank_pitch - deg_to_rad(Figure.MANUAL_DEG)) < 0.03)
		var low: Vector3 = fig.plank_position(Vector3(0.0, 0.0, 0.41))
		_check("manual: the tail on the snow, %.2f m off it" % absf(fig.to_local(low).y), absf(fig.to_local(low).y) < 0.03)
		_feet_on_plank(rider, "manual")
		_snapshot("manual", rider)
		rider.grab = false

	# A flick: the deck up clear of the snow, and the feet off it.
	if rider.profile.deck_free:
		rider.place(Vector3(0.0, 0.05, 0.0), Vector3.FORWARD)
		await _frames(15)
		rider.jump = true
		await _frames(36)
		rider.jump = false
		await _frames(2)
		rider.deck_flip = 1
		await _frames(8)
		var off_deck: float = fig.ankle_position(-1.0).distance_to(fig.foot_rest_position(-1.0))
		_check("a kickflip under way: the feet %.2f m off the deck, which is turned %.0f°" % [off_deck, rad_to_deg(rider._deck_roll)], off_deck > 0.1 and rider._deck_roll != 0.0)
		_snapshot("kickflip", rider)
		rider.deck_flip = 0

	# The grind's lean and the wall ride, by the pose alone.
	await _handed(rider, stand)
	if rider.profile.stance != 0:
		_down_both_ways(rider)

	# Prone on the mat, with the rider paused, as biathlon_ride.gd has it.
	rider.set_physics_process(false)
	rider.place(Vector3(0.0, 0.15, 0.0), Vector3.FORWARD)
	fig.lie_down(true, 0.15)
	await _frames(20)
	var prone := fig.angles()
	head = fig.head_position().y
	_check("prone: pelvis %.0f° over (standing %.0f°), the head %.2f m over the mat" % [_deg(prone.pelvis_pitch), _deg(stand.pelvis_pitch), head],
			prone.pelvis_pitch > 1.2 and absf(head - 0.4) < 0.1)
	_check("prone: square to the lane, pelvis %.1f° off it" % _deg(prone.pelvis_yaw), absf(prone.pelvis_yaw) < 0.01)
	var eye := Vector2(fig.head_position().x, fig.head_position().z)
	_check("prone: the head %.2f m from the sights' spot over the rider" % eye.length(), eye.length() < 0.2)
	_snapshot("prone", rider)
	fig.lie_down(false)
	await _frames(20)
	var up := fig.angles()
	_check("back up off the mat: pelvis %.0f°" % _deg(up.pelvis_pitch), absf(up.pelvis_pitch - stand.pelvis_pitch) < 0.05)
	await _free(rider)


func _deg(a: float) -> float:
	return rad_to_deg(a)


func _turn_rate(rider: CharacterBody3D) -> float:
	var p: Resource = rider.profile
	return lerpf(p.turn_slow, p.turn_fast, clampf(rider.velocity.length() / Rider.TURN_V, 0.0, 1.0))


## On the slope, running straight down it (the slab falls towards -z) at v.
func _to_slope(rider: CharacterBody3D, v: float) -> void:
	var rad := deg_to_rad(SLOPE_DEG)
	var z := SLOPE_AT.z + 400.0
	rider.place(Vector3(0.0, SLOPE_AT.y + 400.0 * tan(rad) + 0.05, z), Vector3.FORWARD)
	rider.velocity = Vector3(0.0, -sin(rad), -cos(rad)) * v
	await _frames(12)


func _require_speed(rider: CharacterBody3D) -> void:
	_check("riding at %.1f m/s, over the push's %.1f m/s" % [rider.velocity.length(), rider.profile.skate_max], rider.velocity.length() > rider.profile.skate_max)


## Each of the profile's grabs, by the rider's own input, off a full jump on the flat.
func _grabs(rider: CharacterBody3D, stand: Dictionary) -> void:
	var fig: Figure = rider.figure
	var p: Resource = rider.profile
	for g in [[p.grab_tuck, true, false, 1.0], [p.grab_brake, false, true, 1.0], [p.grab_plain, false, false, 0.0]]:
		rider.place(Vector3(0.0, 0.05, 0.0), Vector3.FORWARD)
		await _frames(15)
		rider.jump = true
		await _frames(36)
		rider.jump = false
		await _frames(2)
		rider.tuck = g[1]
		rider.brake = g[2]
		rider.grab = true
		await _frames(24)
		var a := fig.angles()
		var hold: Array = fig.grab_point(g[0])
		var side: float = hold[0]
		var point: Vector3 = hold[1]
		var named := point.z < -0.3 if g[1] else (point.z > 0.3 if g[2] else (absf(point.z) < 0.1 and absf(point.x) > 0.1))
		var off: float = fig.hand_position(side).distance_to(fig.grip_position(g[0]))
		_check("%s in the air, %s hand on the plank at z %+.2f: %.3f m off it; knee %.0f° (standing %.0f°), plank %+.0f°" % [g[0], "left" if side < 0.0 else "right", point.z, off,
				_deg(a.knee_l), _deg(stand.knee_l), _deg(a.plank_pitch)],
				named and off < 0.03 and not rider.on_snow and a.knee_l > stand.knee_l + 0.2)
		_feet_on_plank(rider, String(g[0]))
		_snapshot("grab_" + String(g[0]).to_snake_case(), rider)
		rider.grab = false
		rider.tuck = false
		rider.brake = false


func _crash(rider: CharacterBody3D, stand: Dictionary) -> void:
	var fig: Figure = rider.figure
	rider.place(Vector3(0.0, 2.0, 0.0), Vector3.FORWARD)
	rider.velocity = Vector3(0.0, 0.0, -6.0)
	await _frames(2)
	rider.flip = 1.0  # a half flip: on its head
	await _frames(30)
	rider.flip = 0.0
	var waited := 0
	while not rider.fallen and waited < 120:
		await physics_frame
		waited += 1
	await _frames(18)
	var a := fig.angles()
	_check("crash (%s): on its side, %.0f° over, knee %.0f° (standing %.0f°)" % [rider.crashes[-1].why if not rider.crashes.is_empty() else "none", _deg(a.lean), _deg(a.knee_l), _deg(stand.knee_l)],
			rider.fallen and absf(a.lean) > 1.1 and a.knee_l > stand.knee_l)
	var mid: Vector3 = fig.joint("Spine").global_position - rider.global_position
	_check("crash: the body lies over the capsule, its middle %.2f m off and %.2f m up" % [Vector2(mid.x, mid.z).length(), mid.y], Vector2(mid.x, mid.z).length() < 0.5 and mid.y > -0.1 and mid.y < 0.5)
	_head_out(rider)
	if rider.profile.stance != 0:
		_plank_beside(rider)
	_snapshot("crash", rider)
	waited = 0
	while rider.fallen and waited < 240:
		await physics_frame
		waited += 1
	await _frames(12)
	var rising := fig.angles()
	_check("getting up: %.0f° over and coming back, knee %.0f° (standing %.0f°)" % [_deg(rising.lean), _deg(rising.knee_l), _deg(stand.knee_l)],
			not rider.fallen and absf(rising.lean) > 0.2 and absf(rising.lean) < absf(a.lean) and rising.knee_l > stand.knee_l + 0.3)
	_snapshot("getting_up", rider)
	await _frames(45)
	var after := fig.angles()
	_check("up: %.0f° over" % _deg(after.lean), absf(after.lean) < 0.05)


## The skis' centre lines `want` m apart, across the heading.
func _spacing(rider: CharacterBody3D, when: String, want: float) -> void:
	var skis: Array[Node3D] = rider.figure._skis
	var apart: float = absf((skis[1].global_position - skis[0].global_position).dot(rider.heading.cross(Vector3.UP).normalized()))
	_check("%s: the skis %.3f m apart" % [when, apart], absf(apart - want) < 0.005)


## Carving on skis both stay on the snow: the leg inside the turn folds, the outside one stays long, and the inside ski
## runs ahead.
func _uneven(rider: CharacterBody3D, steer: float, a: Dictionary, stand: Dictionary) -> void:
	var skis: Array[Node3D] = rider.figure._skis
	var inside: float = a.knee_r if steer > 0.0 else a.knee_l
	var outside: float = a.knee_l if steer > 0.0 else a.knee_r
	var between: Vector3 = skis[1 if steer > 0.0 else 0].global_position - skis[0 if steer > 0.0 else 1].global_position
	var off_level: float = absf(between.dot(rider.ground_normal))
	var ahead: float = between.dot(rider.heading)
	_check("carve steer %+.0f: inside knee %.0f°, outside %.0f° (standing %.0f°), the skis level to %.3f m, the inside %.2f m ahead" % [steer, _deg(inside),
			_deg(outside), _deg(stand.knee_l), off_level, ahead], inside > outside + 0.5 and outside < stand.knee_l + 0.15 and off_level < 0.01 and ahead > 0.08)


## Each grab held for 1.5 s, handed straight to the figure: the knees fold further and the planks move, the hand still on
## them and the feet on them.
func _held_grabs(rider: CharacterBody3D) -> void:
	var fig: Figure = rider.figure
	var p: Resource = rider.profile
	rider.set_physics_process(false)
	for grab: String in [p.grab_tuck, p.grab_brake, p.grab_plain]:
		rider.place(Vector3(0.0, 3.0, 0.0), Vector3.FORWARD)
		var pose := Figure.Pose.new()
		pose.air_s = 0.5
		pose.grab_name = grab
		fig.reset()
		fig.pose(pose, 1.0 / 60.0)
		var fresh := fig.angles()
		var held_at: Vector3 = fig.grip_position(grab)
		for i in 90:
			fig.pose(pose, 1.0 / 60.0)
		var a := fig.angles()
		var side: float = fig.grab_point(grab)[0]
		var off: float = fig.hand_position(side).distance_to(fig.grip_position(grab))
		var folded: float = a.knee_l + a.knee_r - fresh.knee_l - fresh.knee_r
		var moved: float = fig.grip_position(grab).distance_to(held_at)
		_check("%s held 1.5 s: knees %+.0f° together, the grip moved %.2f m, the hand %.3f m off it" % [grab, _deg(folded), moved, off],
				folded > 0.05 and moved > 0.05 and off < 0.03)
		_feet_on_plank(rider, grab + " held")
		_snapshot("grab_" + grab.to_snake_case() + "_held", rider)
	fig.reset()
	rider.set_physics_process(true)


## The grind's lean and the wall ride, handed straight to the figure: test_grinds.gd and test_wall_rides.gd
## ride the real ones. Here it is which joint moves.
func _handed(rider: CharacterBody3D, stand: Dictionary) -> void:
	var fig: Figure = rider.figure
	rider.set_physics_process(false)
	rider.place(Vector3(0.0, 0.05, 0.0), Vector3.FORWARD)
	var p := Figure.Pose.new()
	p.grinding = true
	p.grind_lean = 0.4
	p.velocity = Vector3(0.0, 0.0, -8.0)
	for i in 30:
		fig.pose(p, 1.0 / 60.0)
	var g := fig.angles()
	_check("grind: over %.0f°, the upper body against it, knee %.0f° (standing %.0f°)" % [_deg(g.lean), _deg(g.knee_l), _deg(stand.knee_l)],
			absf(g.lean - 0.4) < 0.05 and g.knee_l > stand.knee_l and absf(g.spine_roll - stand.spine_roll) + absf(g.spine_pitch - stand.spine_pitch) > 0.1)
	_snapshot("grind", rider)
	p = Figure.Pose.new()
	p.wall_riding = true
	p.wall_normal = Vector3(-1.0, 0.0, 0.0)
	p.velocity = Vector3(0.0, 1.0, -9.0)
	for i in 30:
		fig.pose(p, 1.0 / 60.0)
	var w := fig.angles()
	# The wall on the right, the soles on it: the left hand is the lower, and reaches in towards the wall.
	var reach_in: float = fig.to_local(fig.hand_position(1.0)).y - fig.to_local(fig.hand_position(-1.0)).y
	_check("wall ride: the soles to the wall by %.2f m, the lower hand %.2f m nearer it" % [-fig.position.dot(p.wall_normal), reach_in],
			-fig.position.dot(p.wall_normal) > 0.25 and reach_in > 0.3 and w.knee_l > stand.knee_l)
	_snapshot("wall", rider)
	# On a web, 40° off the vertical ahead: hanging along it, the hand up it from the shoulder.
	rider.place(Vector3(0.0, 8.0, 0.0), Vector3.FORWARD)
	p = Figure.Pose.new()
	p.rope_up = Vector3(0.0, cos(deg_to_rad(40.0)), -sin(deg_to_rad(40.0)))
	p.spot_up = Vector3.UP
	p.air_s = 1.0
	p.velocity = Vector3(0.0, 0.0, -14.0)
	for i in 60:
		fig.pose(p, 1.0 / 60.0)
	var hand: Vector3 = fig.hand_position(fig.rope_hand)
	var shoulder: Vector3 = fig.joint("ShoulderR" if fig.rope_hand > 0.0 else "ShoulderL").global_position
	var off := rad_to_deg((hand - shoulder).angle_to(p.rope_up))
	var tilt := rad_to_deg(fig.global_basis.y.angle_to(Vector3.UP))
	_check("on a web: the hand %.2f m from its shoulder, %.0f° off the rope, the body over by %.0f°" % [hand.distance_to(shoulder), off, tilt],
			off < 15.0 and tilt > 20.0 and hand.distance_to(shoulder) > 0.5)
	_feet_on_plank(rider, "on a web")
	_snapshot("web", rider)
	fig.reset()
	rider.set_physics_process(true)


## Down on a board or a deck, handed straight to the figure, riding regular and switch: ridden switch the heel side is
## the other side of the heading, and the head is out of the snow and the plank flat on it all the same, with a deck on
## ahead along the slide.
func _down_both_ways(rider: CharacterBody3D) -> void:
	var fig: Figure = rider.figure
	rider.set_physics_process(false)
	for switch in [false, true]:
		rider.place(Vector3(0.0, 0.05, 0.0), Vector3.FORWARD)
		var p := Figure.Pose.new()
		p.on_snow = true
		p.fallen = true
		p.riding_switch = switch
		p.heading = Vector3.FORWARD
		p.velocity = Vector3.FORWARD * 4.0
		for i in 60:
			fig.pose(p, 1.0 / 60.0)
		var head: Vector3 = fig.head_position()
		var over: float = head.y - _snow_under(head, rider)
		var tilt: float = rad_to_deg(fig.joint("Plank").global_basis.y.angle_to(Vector3.UP))
		var deck: Node3D = fig.joint("Deck")
		var on := 0.0 if deck == null else (deck.global_position - rider.global_position).dot(p.heading)
		_check("down %s: the head %.2f m over the snow, the plank %.0f° off flat%s" % ["switch" if switch else "regular", over, tilt,
				"" if deck == null else ", the deck %.2f m on along the slide" % on],
				over >= Figure.HEAD_LENGTH / 2.0 and tilt < 10.0 and (deck == null or on > 0.8))
	fig.reset()
	rider.set_physics_process(true)


## The feet stay on the plank: the ankle where the plank's frame has it.
func _feet_on_plank(rider: CharacterBody3D, label: String) -> void:
	var fig: Figure = rider.figure
	var worst := 0.0
	for side in [-1.0, 1.0]:
		worst = maxf(worst, fig.ankle_position(side).distance_to(fig.foot_rest_position(side)))
	_check("%s: feet within %.3f m of the plank" % [label, worst], worst < 0.03)


## Walks on a traverse of the slope, whose 30° is the most the nap holds straight up, with the skis apart and
## the feet on them, and changes over to riding: the body bends to the plank, and no frame moves the head far
## as the next profile's figure takes over.
func _on_skins() -> void:
	var rider := _new_rider()
	var ride_profile: Resource = rider.profile
	rider.place(SLOPE_AT + Vector3(0.0, 0.05, 0.0), Vector3(1.0, 0.0, 1.0).normalized())
	await _frames(40)
	rider.put_on_skins()
	await _frames(120)
	var fig: Figure = rider.figure
	var standing: float = fig.head_position().y - rider.global_position.y
	rider.tuck = true
	var apart := 0.0
	var worst := 0.0
	for i in 8 * Engine.physics_ticks_per_second:
		await physics_frame
		apart = maxf(apart, absf((fig.ankle_position(-1.0) - fig.ankle_position(1.0)).dot(rider.heading)))
		for side in [-1.0, 1.0]:
			worst = maxf(worst, fig.ankle_position(side).distance_to(fig.foot_rest_position(side)))
	_check("on skins: the feet up to %.2f m apart along the plank, on it within %.3f m" % [apart, worst], apart > 0.25 and worst < 0.03)
	_skins_seen(rider)
	_snapshot("skinning", rider)
	var moved: bool = rider.change_over()
	await _frames(45)
	var bent: float = fig.head_position().y - rider.global_position.y
	_check("changing over: bent to the plank, the head %.2f m up (%.2f m walking)" % [bent, standing], moved and bent < standing - 0.2)
	_snapshot("changing over", rider)
	var bent_at: Vector3 = fig.head_position()
	var was := bent_at
	var most := 0.0
	while rider.changing_over():
		await physics_frame
		most = maxf(most, rider.figure.head_position().distance_to(was))
		was = rider.figure.head_position()
	for i in 3:  # the first frames of the new figure's blend
		await physics_frame
		most = maxf(most, rider.figure.head_position().distance_to(was))
		was = rider.figure.head_position()
	await _frames(30)
	# A blend takes 28 % of the way in its first frame; a figure that started afresh would take all of it.
	var whole: float = rider.figure.head_position().distance_to(bent_at)
	_check("the next profile's figure takes over: the head %.3f m in a frame at most, of the %.2f m it rises" % [most, whole],
			rider.profile == ride_profile and whole > 0.3 and most < whole * 0.5)
	await _free(rider)


## Down, the middle of the head is out of the snow under it by the head's radius at least, and both shoulders are over it.
func _head_out(rider: CharacterBody3D) -> void:
	var fig: Figure = rider.figure
	var head: Vector3 = fig.head_position()
	var over: float = head.y - _snow_under(head, rider)
	var shoulders: Array[float] = []
	for j in ["ShoulderL", "ShoulderR"]:
		var at: Vector3 = fig.joint(j).global_position
		shoulders.append(at.y - _snow_under(at, rider))
	_check("crash: the head %.2f m over the snow (its radius %.3f m), the shoulders %.2f and %.2f m" % [over, Figure.HEAD_LENGTH / 2.0, shoulders[0], shoulders[1]],
			over >= Figure.HEAD_LENGTH / 2.0 and shoulders[0] > 0.0 and shoulders[1] > 0.0)


## The snow's height under `at`, by a ray that passes through the rider's own capsule.
func _snow_under(at: Vector3, rider: Node) -> float:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3.0, at + Vector3.DOWN * 3.0)
	q.exclude = [rider.get_rid()]
	var hit := _world.get_world_3d().direct_space_state.intersect_ray(q)
	return INF if hit.is_empty() else float(hit.position.y)


## Seen from either side as capture.gd's side view sees a crash, the plank's rect covers at most PLANK_SHARE of the body's
## (the pelvis, the trunk and the head with the neck), each the rect round its parts' boxes on the picture.
func _plank_beside(rider: CharacterBody3D) -> void:
	var fig: Figure = rider.figure
	var right: Vector3 = rider.heading.cross(Vector3.UP).normalized()
	var mid: Vector3 = rider.global_position + Vector3.UP * 0.25
	var body := []
	for j in ["Pelvis", "Spine", "Neck"]:
		body.append_array(fig.joint(j).get_children().filter(func(c: Node) -> bool: return c is MeshInstance3D))
	var plank := _shown(fig.joint("Plank").find_children("*", "MeshInstance3D", true, false))
	var shares: Array[float] = []
	for side in [1.0, -1.0]:
		var eye: Vector3 = mid + right * side * SIDE_OFF + Vector3.UP * 0.05
		var b := _rect(eye, mid, body)
		shares.append(_rect(eye, mid, plank).intersection(b).get_area() / b.get_area())
	_check("crash, from the side 3.6 m off: the plank covers %.0f %% of the body from the right, %.0f %% from the left (at most %.0f %%)" % [shares[0] * 100.0, shares[1] * 100.0, PLANK_SHARE * 100.0],
			shares[0] <= PLANK_SHARE and shares[1] <= PLANK_SHARE)


## The rect round these parts' boxes, seen from eye looking at target, in the picture's tangents of the angle off its middle.
func _rect(eye: Vector3, target: Vector3, parts: Array) -> Rect2:
	var view := Basis.looking_at(target - eye, Vector3.UP).inverse()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for m: MeshInstance3D in parts:
		var box := m.get_aabb()
		for k in 8:
			var p: Vector3 = view * (m.global_transform * box.get_endpoint(k) - eye)
			var s := Vector2(p.x, p.y) / -p.z
			lo = Vector2(minf(lo.x, s.x), minf(lo.y, s.y))
			hi = Vector2(maxf(hi.x, s.x), maxf(hi.y, s.y))
	return Rect2(lo, hi - lo)


func _shown(parts: Array) -> Array:
	return parts.filter(func(m: Node3D) -> bool: return m.is_visible_in_tree())


## Whether the line from a to b passes through any of these parts' boxes.
func _through(a: Vector3, b: Vector3, parts: Array) -> bool:
	for m: MeshInstance3D in parts:
		var inv := m.global_transform.affine_inverse()
		if m.get_aabb().intersects_segment(inv * a, inv * b):
			return true
	return false


## Some part of the skins stands over the ski's top face or past its tip or tail, and the chase camera's line to it misses
## both skis. A ski's own parts are its first two, the plank and its tip; what follows them is the skin.
func _skins_seen(rider: CharacterBody3D) -> void:
	var fig: Figure = rider.figure
	var eye: Vector3 = rider.global_position - rider.heading * CHASE_BACK + Vector3.UP * CHASE_HEAD_Y
	var length: float = fig.profile.plank_size.y
	var skis := []
	var skins := []
	for ski: Node3D in fig._skis:
		var parts := ski.get_children().filter(func(c: Node) -> bool: return c is MeshInstance3D)
		skis.append_array(parts.slice(0, 2))
		skins.append_array(parts.slice(2))
	var seen := 0
	for m: MeshInstance3D in skins:
		var box := m.get_aabb()
		var points: Array[Vector3] = [box.get_center()]
		for k in 8:
			points.append(box.get_endpoint(k).lerp(box.get_center(), 0.1))
		for at: Vector3 in points:
			var on_ski: Vector3 = m.transform * at  # in the ski's frame: top face at 0.03, the plank from -0.1 - L/2 to -0.1 + L/2
			var out := on_ski.y > 0.03 or on_ski.z > -0.1 + length / 2.0 or on_ski.z < -0.1 - length / 2.0 - 0.12
			if out and not _through(eye, m.global_transform * at, skis):
				seen += 1
				break
	_check("on skins: %d of the skins' %d parts show over the skis from the chase camera" % [seen, skins.size()], seen > 0)


## On foot, as walker.gd poses its figure, the plank on the back: the hips and chest square to the way it walks and the
## feet side by side, on the floor, off it and on a wall; the chase camera's lines to the head and the chest past the plank
## through a whole stride and on a wall; and shown again after a place() made while hidden, it stands at once.
func _on_foot() -> void:
	var holder := Node3D.new()
	_world.add_child(holder)
	var fig: Figure = Figure.new()
	holder.add_child(fig)
	fig.build(load("res://riders/%s.tres" % _profile_name), Rider.RADIUS)
	fig.carry_plank(true)
	var carried := fig.joint("Carried").find_children("*", "MeshInstance3D", true, false)
	var p := Figure.Pose.new()
	p.on_foot = true
	p.on_snow = true
	fig.reset()
	fig.pose(p, 1.0)
	var stand := fig.angles()
	var hand: Vector3 = fig.hand_position(1.0)
	var apart: float = absf((fig.ankle_position(-1.0) - fig.ankle_position(1.0)).dot(p.heading))
	_snap("on_foot", fig, holder.global_position, p.heading)
	var eyes: Array[Vector3] = []
	for y in [CHASE_HEAD_Y, CHASE_HEIGHT]:
		eyes.append(holder.global_position - p.heading * CHASE_BACK + Vector3.UP * y)
	var blocked := 0
	var looks := 0
	p.velocity = p.heading * 1.4
	p.stride = 0.35  # walker.gd's STRIDE_M / 2 at its walking pace
	p.step_lift = 0.12
	for i in 16:
		p.step_phase = TAU * i / 16.0
		fig.pose(p, 1.0)
		for eye in eyes:
			blocked += _sight_lines(fig, eye, carried)
			looks += 6
		if i == 4:
			_snap("walking", fig, holder.global_position, p.heading)
	p.velocity = Vector3.ZERO
	p.climbing = true
	p.hold_l = 1.9
	p.hold_r = 1.45
	fig.pose(p, 1.0)
	var climb := fig.angles()
	for eye in eyes:
		blocked += _sight_lines(fig, eye, carried)
		looks += 6
	_snap("climbing", fig, holder.global_position, p.heading)
	_check("on foot: from 6 m back, 1.6 and 2.3 m up, the lines to the head and the chest pass the plank on the back, %d of %d" % [looks - blocked, looks], blocked == 0)
	p.climbing = false
	p.on_snow = false
	p.air_s = 0.05
	fig.pose(p, 1.0)
	var air := fig.angles()
	var square := 0.0
	for a: Dictionary in [stand, climb, air]:
		square = maxf(square, maxf(absf(a.pelvis_yaw), absf(a.pelvis_yaw + a.spine_yaw)))
	_check("on foot: hips and chest square to the way it walks within %.1f°, the feet %.2f m apart along it standing" % [_deg(square), apart],
			square < 0.02 and apart < 0.05)
	# Up a wall, hidden, placed back on the floor (walker.gd's place() poses while the body is hidden), then shown.
	p.on_snow = true
	p.air_s = 0.0
	p.stride = 0.0
	p.step_lift = 0.0
	p.climbing = true
	fig.pose(p, 1.0)
	holder.visible = false
	p.climbing = false
	fig.reset()
	fig.pose(p, 1.0)
	holder.visible = true
	fig.pose(p, 1.0 / 60.0)
	var off: float = fig.hand_position(1.0).distance_to(hand)
	_check("stepping out again after a climb: the hand %.3f m from where standing puts it, at once" % off, off < 0.01)
	holder.queue_free()
	await physics_frame


## How many of the lines from the eye to the head joint and to the chest, and to points halfway out to each one's sides,
## pass through the carried plank.
func _sight_lines(fig: Figure, eye: Vector3, carried: Array) -> int:
	var spine: Transform3D = fig.joint("Spine").global_transform
	var head: Vector3 = fig.head_position()
	var across: Vector3 = (head - eye).cross(Vector3.UP).normalized()
	var out := 0
	for k in [-1.0, 0.0, 1.0]:
		out += int(_through(eye, head + across * k * Figure.HEAD_LENGTH / 4.0, carried))
		out += int(_through(eye, spine * Vector3(k * Figure.CHEST_WIDTH / 4.0, Figure.TRUNK_LENGTH * 0.7, 0.0), carried))
	return out


## A step to a crash takes about 0.15 s and never jumps; and the figure writes nothing back.
func _blend_and_writes() -> void:
	var rider := _new_rider()
	var fig: Figure = rider.figure
	rider.set_physics_process(false)
	rider.place(Vector3(0.0, 0.05, 0.0), Vector3.FORWARD)
	await physics_frame
	var fields := _fields(rider)
	var p := Figure.Pose.new()
	var from: float = fig.angles().pelvis_y
	var dt := 1.0 / 60.0
	p.on_snow = true
	p.tuck = true
	p.velocity = Vector3(0.0, 0.0, -20.0)
	fig.pose(p, 1.0)  # the first of a tuck, from a settled stand
	var goal: float = fig.angles().pelvis_y
	p.tuck = false
	fig.pose(p, 1.0)
	var biggest := 0.0
	var was: float = fig.angles().pelvis_y
	p.tuck = true
	var at_blend := 0.0
	for i in int(0.15 / dt):
		fig.pose(p, dt)
		var y: float = fig.angles().pelvis_y
		biggest = maxf(biggest, absf(y - was))
		was = y
		at_blend = y
	var done := 1.0 - absf(at_blend - goal) / absf(from - goal)
	_check("a tuck's pelvis is %.0f %% of the way in 0.15 s, in steps of at most %.1f cm" % [done * 100.0, biggest * 100.0],
			done > 0.85 and biggest < 0.3 * absf(from - goal))
	var t0 := Time.get_ticks_usec()
	for i in 2000:
		p.steer = 0.5 if i % 2 == 0 else -0.5
		fig.pose(p, dt)
	var us := float(Time.get_ticks_usec() - t0) / 2000.0
	print("  a pose takes %.0f us" % us)
	var after := _fields(rider)
	var changed := []
	for k: String in fields:
		if fields[k] != after.get(k):
			changed.append(k)
	_check("%d fields of the rider unchanged by 2000 poses of the figure" % fields.size(), changed.is_empty() and fields.size() > 50)
	if not changed.is_empty():
		print("  changed: ", changed)
	await _free(rider)


func _fields(rider: Node) -> Dictionary:
	var out := {}
	for p in rider.get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var v = rider.get(p.name)
			out[p.name] = str(v.get_instance_id()) if v is Object else var_to_str(v)
	for b in ["global_transform", "velocity", "collision_layer", "collision_mask", "floor_max_angle", "floor_snap_length", "safe_margin", "max_slides"]:
		out[b] = var_to_str(rider.get(b))
	return out


## Every part of the figure as it stands, for tools/figure_preview.py.
func _snapshot(pose_name: String, rider: CharacterBody3D) -> void:
	_snap(pose_name, rider.figure, rider.global_position, rider.heading)


func _snap(pose_name: String, fig: Figure, origin: Vector3, heading: Vector3) -> void:
	var parts := []
	for m: MeshInstance3D in fig.find_children("*", "MeshInstance3D", true, false):
		if not m.is_visible_in_tree():
			continue
		var x := m.global_transform
		var part := {"xform": [x.basis.x.x, x.basis.x.y, x.basis.x.z, x.basis.y.x, x.basis.y.y, x.basis.y.z, x.basis.z.x, x.basis.z.y, x.basis.z.z,
				x.origin.x - origin.x, x.origin.y - origin.y, x.origin.z - origin.z],
				"color": [m.material_override.albedo_color.r, m.material_override.albedo_color.g, m.material_override.albedo_color.b]}
		if m.mesh is BoxMesh:
			part["box"] = [m.mesh.size.x, m.mesh.size.y, m.mesh.size.z]
		elif m.mesh is CapsuleMesh:
			part["capsule"] = [m.mesh.radius, m.mesh.height]
		elif m.mesh is CylinderMesh:
			part["cylinder"] = [m.mesh.top_radius, m.mesh.height]
		elif m.mesh is SphereMesh:
			part["sphere"] = [m.mesh.radius]
		parts.append(part)
	var b := fig.global_basis
	_dump[_profile_name][pose_name] = {"parts": parts, "heading": [heading.x, heading.y, heading.z],
			"basis": [b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z]}
