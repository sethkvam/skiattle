# The rider on simple ground, headless, against the speeds its physics should give, once on each
# rider profile (riders/ski.tres, snowboard.tres and snowskate.tres), each with its own numbers:
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_rider_physics.gd
# A straight run down a 20° plane, tucked, from rest: after t seconds the speed is set by gravity
# along the slope, gliding friction, drag and the push below SKATE_MAX (integrated here
# independently of the rider). Run on a box and on a heightmap, the shape Terrain3D uses.
# A steady carve on the flat, either way (a board's heelside and toeside grip differently), never
# comes out faster than coasting straight: turning hands back at most the energy the edges take. And skis on water slow as planing drag and air drag say
# (integrated here), until below V_PLANE the rider sinks.
# On a 30° side slope a stopped rider with its skis across the fall line holds its edges and
# stays put, and pushing with the skis pointing straight up, it steps up at CLIMB_V.
# Tricks off a 30° slope land clean when the rotation comes round (a 360 with a grab, a 180 come
# down backwards, which leaves a board riding switch at full speed and skis brought round at a
# cost, a backflip) and crash when it doesn't (a 270, half a backflip). Drops onto flat
# snow read the fall height as their EFH: 1.5 m lands clean, 4 m crashes, and the rider gets up
# and rides on. A wall met at 20 m/s crashes, at 3 m/s it doesn't. The pop off a lip is capped at
# POP_LIP, and on flat snow the jump still gives JUMP_MAX. Ridden up a 25° kicker at 16 m/s without
# the jump, the rider leaves the lip within 1° of 25°; over a feature's crest of SNAP_OFF or less, or a crest
# of 15° on the terrain, it stays on the snow. Off a 2 m ledge on the terrain's layer onto 20°, at every 0.5 m/s from 3
# to 24 m/s, it flies clear of the corner: it leaves within 1° of level and lands on the slope (task I13). Where snow
# is in the snap's reach past a built corner it holds: down a 40° model onto level snow it stays on the snow, and off a
# 0.59 m riser it never lets go (I13's review).
# Down a flight of the Salish Steps' risers and treads it rides the slope through their nosings, at the same speed and with
# no fall from 16 starts 1 cm apart, and lands on them alike wherever it comes down (task I19).
# Wall rides: at 12 m/s, 25° off a test wall with wall_ride held, the rider goes along it for the
# distance its entry and flight predict (integrated here, within 5 %) and lands clean; without the
# hold, too slow, or too square-on it doesn't ride. It tops out onto a low wall's roof, kicks off one
# wall onto another, climbs higher off a bank, and leaves a wall it lets go of. Met going down a street
# it doesn't turn the fall round, a brush doesn't ride, and a rise that only just reaches the top of a
# wall stumbles on its edge and stays up.
#
# Grinds, on a bar and a box built as spots.gd builds them: dropped on a level rail at 8 m/s, the
# rider slides the length steel friction and drag predict (closed form, ±5 %) and steps off; on a
# short rail it leaves the end with its speed; hands off the balance it falls off and lands on its
# feet; 25° off the line it locks, 45° off it doesn't; it rides into a rail's and a ledge's end; and
# riding alongside a rail doesn't lock it.
# On the snowskate, whose edges hold only edge_hold of the load, the 30° side slope slides it out
# instead and a shallower one holds; and its deck turns apart from the rider: a kickflip, heelflip,
# 360 flip and pop shove-it caught land clean with the rider's heading held, ones flicked too late
# to come round are bails and the rider gets up, an ollie off the flat has air for a kickflip, and
# a manual counts once held and drags.
# The boost (scoring.gd): tucked on the flat from 12 m/s, the speed is what its thrust, friction and drag
# give (integrated here); standing up or braking it adds nothing.
# Skins, on the skis and the splitboard (a solid board and a snowskate have none): up a 20° plane, on a
# box and on a heightmap, at the height Munter's own sum gives for that climb, standing still with
# nothing held, at his 4 km/h on the level, over a curb on either, slipping back past the pitch the
# nap holds and climbing the same slope on a traverse; and up 20° ground bumped by 0.1 m, whose creases can pin a walk. A change-over from a walk,
# W held all through it as the keys hold it, and from a slow ride: the speed never rises, it is the same
# either side of the profile changing, the rider stands across the slope when it does, and it rides
# off from there with no jump. Fast or in the air it refuses, and place() puts the rider back on its
# riding plank. A profile set halfway through a change-over, either way, ends it on that plank with none of
# the change-over left, and nothing finishes it later (task I8). The splitboard's riding numbers are the
# board's, so the gate's rides on the board stand for it.
#
# Webs (scripts/web.gd): on a 20 m rope under gravity alone the speed at the bottom is the drop's within
# 2 %, the speed along the rope stays 0 within 0.01 m/s, the far side comes back to the height it fell
# from, and a release at the bottom keeps the speed within 0.1 m/s. With the rider's own drag the swing
# matches a pendulum with that drag, integrated here. Steering does nothing on the rope. A shot finds the
# nearest face in its cone and no other; a web to a wall 40 m out and 20 m up tows a stopped rider up a
# 20° slope as the rope's angle says, and on the flat right to the wall without a crash; a shot into nothing
# changes nothing. A release at the bottom lands fast and soft, one high up crashes on its EFH; a rope comes
# taut past its anchor with no jerk and lifts the rider off the snow; a wall ride, a wall met too fast, or
# standing higher than its anchor ends it.
#
# Keys held at GO: through a start's drop each trick key counts for nothing, the rider lands clean with no trick, and it stays
# dead past the touchdown until it is let go and pressed again. A key pressed and let go in the drop leaves nothing behind. A heli's
# door and a web taken in the drop are real airs: a key pressed in them counts, and a key already down at the door stays dead until let go.
#
# The rider's mode and its hand-overs (task I4): mode() reads each state as these checks make it (the air, down, riding,
# changing over, skins, a wall, a rail, sunk, a web), flags set together by hand resolve in _physics_process()'s order, and
# where two hold together in a ride (a crash onto water, a change-over off skins, a wall met on a web) the frame goes the
# way mode() reads it. knock_down() on a rail or a wall ends the grind or the ride first, and a jump charged there pops
# nothing once down. P with spin, flip, grab and both flicks held leaves each at nothing on the autopilot's first frame.
# After the rope lets go over its anchor, within MIN_ROPE, down or at a wall ride's start, a web key still held shoots
# nothing until it is let go and pressed again, and a press after a miss let go shoots on its first frame.
# A crash into a wall 44 m up falls about 3 s, lands down, and gets up GETUP_S after the touchdown: the cap of
# SLIDE_MAX_S counts only the time on the snow; the same crash over a 30° slope tumbles TUMBLE_S on its clothes from the
# touchdown before its edges dig in. The autopilot's stuck timer stays at nothing while the rider is down
# and after a put-back. On the snowskate a slide before a hop and one after it are two records.
#
# place() after a landing, a grind and, on a deck, a manual and a flick: every script variable reads as on a new
# rider but for PLACE_KEEPS, the engine holds no contact, the first tick reads no floor, and the two ride alike.
extends SceneTree

const Rider = preload("res://scripts/rider.gd")
const Web = preload("res://scripts/web.gd")
const Spots = preload("res://scripts/spots.gd")
const Autopilot = preload("res://scripts/autopilot.gd")
const Course = preload("res://scripts/course.gd")
const PROFILES := ["res://riders/ski.tres", "res://riders/snowboard.tres", "res://riders/snowskate.tres"]
## The speeds off the ledge's corner (task I13), m/s, to past the 20 m/s test_contracts.gd rides it at. Under 3 m/s two
## frames' travel, which the rider looks ahead (rider.gd's _lets_go()), falls short of the 0.11 m round the corner that
## the safe margin reaches (√(0.32² − 0.3²)), and under √(g r) = 1.7 m/s a 0.3 m body rolls over a sharp edge rather
## than leaving it. And how far down from level it may leave.
const LEDGE_V0 := 3.0
const LEDGE_V1 := 24.0
const LEDGE_STEP := 0.5
const LEDGE_TURN_DEG := 1.0
## The ledge whose face leans (task T8): under STEP_UP, its face past floor_max_angle and short of WALL_NORMAL_Y's 60°.
const LEAN_H := 0.45
const LEAN_DEGS := [57.0, 59.0]
const LEAN_MS := [4.0, 10.0, 18.0]
## The terrain's hillside the rider isn't lifted up (task T8): its mean slopes, its height and its roughness in m.
const HILL_DEGS := [55.3, 56.0, 57.0]
const HILL_H := 6.0
const HILL_ROUGH_M := 0.15
const HILL_SEEDS := 4
const HILL_MS := [10.0, 14.0]
## Pike Street's Salish Steps (pipeline/market.py): their riser and tread, m, and how many of them; the speeds they are
## ridden at from STEPS_STARTS places 1 cm apart, and the most the speed 1 s past the edge may differ between those (task I19).
const STEPS_RISER := 0.5965
const STEPS_TREAD := 0.62
const STEPS_N := 24
const STEPS_V := [3.0, 5.15, 8.0]
const STEPS_SIDE := [15.0, 75.0]  # m/s, and degrees off their fall line: across them, down nearly along a riser
const STEPS_STARTS := 16
const STEPS_SPREAD := 0.5
const TOURERS := ["res://riders/ski.tres", "res://riders/splitboard.tres"]
## What place() leaves as it was, each with its reason; anything else in rider.gd must read as on a new rider.
const PLACE_KEEPS := {
	"driver": "whoever steers set it, and steers on after a restart",
	"profile": "what it rides: the player's pick outlasts a run",
	"figure": "the node the player sees",
	"_figure_pose": "the figure's scratch, written whole by place()",
	"climb_budget": "the mode's: a free-ride sets it as it starts (ride.gd's tour_allowed), and a put-back is part of the ride",
	"climb_left": "the free-ride's step-up spent so far: a put-back or clicking back in doesn't rest the legs",
}


## Holds W every frame, as the keys do.
class HoldTuck:
	func drive(r, _delta: float) -> void:
		r.tuck = true


## The keys in held, read every frame as ride.gd's Keys reads them; a driver, since the gate is on what a driver reads.
class HeldKeys:
	var held := {}

	func drive(r, _delta: float) -> void:
		r.jump = held.get("jump", false)
		r.web = held.get("web", false)
		r.spin = held.get("spin", 0.0)
		r.flip = held.get("flip", 0.0)
		r.grab = held.get("grab", false)
		r.deck_flip = held.get("deck_flip", 0)
		r.deck_shove = held.get("deck_shove", 0)


var _profile: Resource


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	get_root().add_child(world)
	var ok := true
	for path in PROFILES:
		_profile = load(path)
		print("== %s (%s)" % [_profile.name, path])
		ok = await _suite(world) and ok
	for path in TOURERS:
		_profile = load(path)
		print("== %s, on skins (%s)" % [_profile.name, path])
		ok = await _touring(world) and ok
	ok = await _no_skins(world) and ok
	ok = _splitboard_is_the_board() and ok
	quit(0 if ok else 1)


## A new rider on the profile under test.
func _rider() -> CharacterBody3D:
	var rider: CharacterBody3D = Rider.new()
	rider.profile = _profile
	return rider


func _suite(world: Node3D) -> bool:
	var ok := true
	for kind in ["box", "heightmap"]:
		var slope := deg_to_rad(20.0)
		var body := _plane(world, kind, 20.0)
		var rider: CharacterBody3D = _rider()
		world.add_child(rider)
		await physics_frame
		rider.place(Vector3(0, 0.05, 0), Vector3.FORWARD)
		rider.tuck = true
		var dt := 1.0 / Engine.physics_ticks_per_second
		var v_ref := 0.0
		var k: float = 0.5 * rider.RHO * _profile.cda_tuck / rider.MASS
		var line := "%-9s" % kind
		for i in int(6.0 / dt):
			await physics_frame
			var push: float = _profile.skate if v_ref < _profile.skate_max else 0.0
			v_ref += (rider.G * (sin(slope) - _profile.mu_glide * cos(slope)) - k * v_ref * v_ref + push) * dt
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
	ok = await _tricks(world) and ok
	ok = await _keys_at_go(world) and ok
	ok = await _drops(world) and ok
	ok = await _high_fall(world) and ok
	ok = await _tumble_after_fall(world) and ok
	ok = await _walls(world) and ok
	ok = await _pops(world) and ok
	ok = await _grinds(world) and ok
	ok = await _kicker_lip(world) and ok
	ok = await _crest(world, 1 | Rider.FEATURE_LAYER, 10.0, "a feature") and ok
	ok = await _crest(world, 1, 20.0, "the terrain") and ok
	ok = await _ledge_corner(world) and ok
	ok = await _leaning_ledge(world) and ok
	ok = await _rough_hillside(world) and ok
	ok = await _built_holds(world) and ok
	ok = await _steps(world) and ok
	ok = await _wall_rides(world) and ok
	ok = await _wall_and_grind(world) and ok
	ok = await _boost(world) and ok
	ok = await _webs(world) and ok
	if _profile.deck_free:
		ok = await _deck_tricks(world) and ok
		ok = await _ollie_flip(world) and ok
		ok = await _manual(world) and ok
	ok = await _modes(world) and ok
	ok = await _knocks(world) and ok
	ok = await _autopilot_keys(world) and ok
	ok = await _autopilot_stuck(world) and ok
	ok = await _place_resets(world) and ok
	return ok


## The script variables on which a differs from b, but for those place() keeps (PLACE_KEEPS), and the engine's
## own settings the rider changes.
func _differing(a: CharacterBody3D, b: CharacterBody3D) -> Array:
	var names := []
	for p in a.get_script().get_script_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE != 0 and not PLACE_KEEPS.has(p.name):
			names.append(p.name)
	names.append_array(["global_position", "velocity", "safe_margin", "floor_snap_length", "collision_mask", "collision_layer"])
	var out := []
	for name: String in names:
		var x = a.get(name)
		var y = b.get(name)
		if typeof(x) != typeof(y) or x != y:
			out.append("%s %s against %s" % [name, x, y])
	return out


## Every script variable place() must clear set to something else, so a variable no ride happens to touch, and
## one added later, is tested too. Returns the variables it has no way to set, which fail the test: teach it their type.
func _dirty(r: CharacterBody3D, body: Node) -> Array:
	var unknown := []
	for p in r.get_script().get_script_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE == 0 or PLACE_KEEPS.has(p.name):
			continue
		var v = r.get(p.name)
		match typeof(v):
			TYPE_BOOL:
				r.set(p.name, not v)
			TYPE_INT:
				r.set(p.name, v + 7)
			TYPE_FLOAT:
				r.set(p.name, v + 0.5)
			TYPE_VECTOR3:
				r.set(p.name, v + Vector3(0.1, 0.2, 0.3))
			TYPE_ARRAY:
				r.set(p.name, [null])
			TYPE_DICTIONARY:
				r.set(p.name, {"left": true})
			TYPE_PACKED_VECTOR3_ARRAY:
				r.set(p.name, PackedVector3Array([Vector3.ONE, Vector3.ZERO]))
			TYPE_OBJECT, TYPE_NIL:
				match String(p.class_name):
					"Node":
						r.set(p.name, body)
					"Resource":
						r.set(p.name, _profile)
					"RefCounted":
						r.set(p.name, Web.new(Vector3.UP * 50.0, 30.0))
					_:
						unknown.append("%s (%s)" % [p.name, p.class_name])
			_:
				unknown.append("%s (%s)" % [p.name, type_string(typeof(v))])
	return unknown


## place() leaves nothing of the ride before (task T4). A rider that has landed and ground, and on a deck ridden a
## manual and flicked it, is left standing on a slope, so the floor it last read tilts, then placed over flat ground
## beside a new rider: every script variable matches the new one's but for PLACE_KEEPS, the engine holds no contact,
## and the first tick reads no floor. Then the two ride on together, the same on each tick.
func _place_resets(world: Node3D) -> bool:
	var ground := _flat(world, Vector3(80.0, 1.0, 400.0), 1)
	var bar := Vector3.UP * Spots.RAIL_H
	var rail := _spot(world, "rail", bar + Vector3(0.0, 0.0, 10.0), bar + Vector3(0.0, 0.0, -30.0), Spots.RAIL_H)
	var slope := _plane(world, "box", 20.0)
	slope.position.x = 200.0
	var used := await _send(world, bar + Vector3(0.0, 0.3, 5.0), Vector3(0.0, 0.0, -8.0))
	var rode := await _until(func(): return used.grinds.size() > 0, 8.0)
	used.place(Vector3(0.0, 2.0, 150.0), Vector3.FORWARD)
	rode = await _until(func(): return used.landings.size() > 0, 2.0) and rode
	if _profile.deck_free:
		used.velocity = Vector3.FORWARD * 10.0
		used.grab = true
		await _until(func(): return used._manual, 1.0)
		for i in Engine.physics_ticks_per_second:
			await physics_frame
		used.grab = false
		await physics_frame
		rode = used.manuals.size() == 1 and rode
		used.place(Vector3(0.0, 3.0, 100.0), Vector3.FORWARD)
		used.deck_flip = 1
		await _until(func(): return used.on_snow, 2.0)
		rode = used.landings.size() > 0 and rode
	used.driver = null
	used.place(Vector3(200.0, 0.05, 0.0), Vector3.RIGHT)
	await _until(func(): return used.on_snow, 1.0)
	await physics_frame
	var stood: bool = used.is_on_floor() and used.get_floor_normal().y < 0.95
	var undirtied := _dirty(used, ground)

	var at := Vector3(0.0, 0.15, 150.0)
	var fresh: CharacterBody3D = _rider()
	world.add_child(fresh)
	fresh.place(at, Vector3.FORWARD)
	used.place(at, Vector3.FORWARD)
	var left := _differing(used, fresh)
	var contacts: bool = used.is_on_floor() or used.is_on_wall() or used.is_on_ceiling() or used.get_floor_normal() != Vector3.ZERO \
			or used.get_slide_collision_count() != 0 or used.get_platform_velocity() != Vector3.ZERO \
			or used.get_last_motion() != Vector3.ZERO or used.get_collision_exceptions().size() != 0
	await _until(func(): return used.clock > 0.0, 1.0)
	var no_floor: bool = not used.on_snow and used.ground_normal == Vector3.UP and used.air_s > 0.0
	var parted := []
	for i in Engine.physics_ticks_per_second:
		parted = _differing(used, fresh)
		if not parted.is_empty():
			parted.push_front("tick %d" % (i + 1))
			break
		await physics_frame
	var landed: bool = used.on_snow and fresh.on_snow
	var good: bool = rode and stood and undirtied.is_empty() and left.is_empty() and not contacts and no_floor and parted.is_empty() and landed
	print("place() after a ride, keeping only %s: no way to set %s, left %s, engine contacts %s, first tick reads a floor %s, parted from a new rider %s  -> %s"
			% [PLACE_KEEPS.keys(), undirtied, left, contacts, not no_floor, parted, "PASS" if good else "FAIL"])
	if not (rode and stood and landed):
		print("  the ride it's meant to follow: rode all of it %s, stood on the slope %s, landed after %s  -> FAIL" % [rode, stood, landed])
	used.queue_free()
	fresh.queue_free()
	rail.queue_free()
	slope.queue_free()
	ground.queue_free()
	await physics_frame
	return good


## Whether the rider has done what this trick key asks, in the air it is in.
func _did(rider: CharacterBody3D, key: String) -> bool:
	match key:
		"flip":
			return rider._air_pitch != 0.0
		"spin":
			return rider._air_yaw != 0.0
		"grab":
			return not rider._grabs.is_empty()
		"deck_flip":
			return rider._deck_roll_to != 0.0
		"deck_shove":
			return rider._deck_yaw_to != 0.0
	return false


## A jump held half a second and let go, into its air.
func _jump_with(rider: CharacterBody3D, keys: HeldKeys) -> void:
	keys.held["jump"] = true
	for i in 30:
		await physics_frame
	keys.held.erase("jump")
	await _until(func(): return not rider.on_snow, 0.5)


## A rider out of a heli's door, 1.2 m over the flat, with these keys down as it opens, once it has taken its first tick.
func _off_door(world: Node3D, held: Dictionary) -> CharacterBody3D:
	var rider: CharacterBody3D = await _clear_rider(world)
	var driver := HeldKeys.new()
	driver.held = held
	rider.driver = driver
	rider.place(Vector3(0.0, 1.2, 0.0), Vector3.FORWARD)
	rider.drop_for_real()
	await _until(func(): return rider.clock > 0.0, 1.0)
	return rider


## A start's drop, 0.15 m over flat snow, with a player's keys (task T7). Each trick key held from before GO: the rider lands clean, no
## trick to its name and no turn on its body; in the air of a jump after that the key still does nothing; let go and pressed again, it
## counts. Then the rest of what it rules: pressed and let go in the drop, a key counts at once afterwards; a heli's door and a web
## taken in the drop are real airs, and a key pressed in them counts.
func _keys_at_go(world: Node3D) -> bool:
	var ground := _flat(world, Vector3(400.0, 1.0, 400.0), 1)
	var at := Vector3(0.0, 0.15, 0.0)
	var ok := true
	var keys := [["flip", 1.0], ["flip", -1.0], ["spin", 1.0], ["spin", -1.0], ["grab", true]]
	if _profile.deck_free:
		keys.append_array([["deck_flip", 1], ["deck_flip", -1], ["deck_shove", 1], ["deck_shove", 2]])
	for c in keys:
		var rider: CharacterBody3D = await _clear_rider(world)
		var driver := HeldKeys.new()
		driver.held[c[0]] = c[1]
		rider.driver = driver
		rider.place(at, Vector3.FORWARD)
		await _until(func(): return rider.on_snow, 1.0)
		for i in 3:
			await physics_frame
		var l: Dictionary = rider.landings[0] if not rider.landings.is_empty() else {"result": "none", "tricks": []}
		var good: bool = l.result == "clean" and l.tricks.is_empty() and rider.crashes.is_empty() and not rider.fallen \
				and rider.heading.is_equal_approx(Vector3.FORWARD)
		await _jump_with(rider, driver)
		for i in 10:
			await physics_frame
		var dead: bool = not rider.on_snow and not _did(rider, c[0])
		driver.held.erase(c[0])
		await physics_frame
		driver.held[c[0]] = c[1]
		for i in 5:
			await physics_frame
		var again: bool = not rider.on_snow and _did(rider, c[0])
		print("%s %s held at GO: the drop lands %s %s, %d crashes; still dead in the jump after %s; pressed again it counts %s  -> %s"
				% [c[0], c[1], l.result, l.tricks, rider.crashes.size(), dead, again, "PASS" if good and dead and again else "FAIL"])
		ok = good and dead and again and ok
		rider.queue_free()
		await physics_frame
	# Pressed in the drop and held: as dead as a key held at GO. Pressed and let go in it: nothing left, so it counts straight after.
	var rider: CharacterBody3D = await _clear_rider(world)
	var driver := HeldKeys.new()
	rider.driver = driver
	rider.place(at, Vector3.FORWARD)
	for i in 3:
		await physics_frame
	driver.held["flip"] = 1.0
	driver.held["spin"] = 1.0
	for i in 3:
		await physics_frame
	driver.held.erase("spin")
	var late: bool = await _until(func(): return rider.on_snow, 1.0) and rider.crashes.is_empty() and not _did(rider, "flip") and not _did(rider, "spin")
	await _jump_with(rider, driver)
	for i in 5:
		await physics_frame
	var held_late: bool = not rider.on_snow and not _did(rider, "flip")
	driver.held["spin"] = 1.0
	for i in 5:
		await physics_frame
	var fresh: bool = not rider.on_snow and _did(rider, "spin")
	print("pressed in the drop: lands up %s; held on, dead in the jump after %s; let go in the drop, counts at once %s  -> %s"
			% [late, held_late, fresh, "PASS" if late and held_late and fresh else "FAIL"])
	ok = late and held_late and fresh and ok
	rider.queue_free()
	await physics_frame
	# A heli's door, 1.2 m up: a real air, once what's already down is marked. Held through it, a key does nothing and the fall lands
	# clean with no trick. Let go and pressed again in the fall, it counts.
	rider = await _off_door(world, {"flip": 1.0})
	await _until(func(): return not rider.landings.is_empty(), 2.0)
	var land: Dictionary = rider.landings[0] if not rider.landings.is_empty() else {"result": "none", "tricks": []}
	var door: bool = land.result == "clean" and land.tricks.is_empty() and rider.crashes.is_empty()
	print("a flip held through a heli's door: lands %s %s, %d crashes  -> %s" % [land.result, land.tricks, rider.crashes.size(), "PASS" if door else "FAIL"])
	ok = door and ok
	rider.queue_free()
	await physics_frame
	rider = await _off_door(world, {"spin": 1.0})
	for i in 3:
		await physics_frame
	var dead_door: bool = not _did(rider, "spin")
	rider.driver.held.erase("spin")
	await physics_frame
	rider.driver.held["spin"] = 1.0
	for i in 3:
		await physics_frame
	var again_door: bool = not rider.on_snow and _did(rider, "spin")
	print("a spin down as the door opens: dead %s; let go and pressed again in the fall it counts %s  -> %s" % [dead_door, again_door, "PASS" if dead_door and again_door else "FAIL"])
	ok = dead_door and again_door and ok
	rider.queue_free()
	await physics_frame
	# Pressed after it opens: a spin to a 180 lands clean, and a flip held on comes down on its head, as on any air.
	rider = await _off_door(world, {})
	while rider.landings.is_empty() and rider.clock < 2.0:
		rider.driver.held["spin"] = 1.0 if absf(rad_to_deg(rider._air_yaw)) < 180.0 else 0.0
		await physics_frame
	land = rider.landings[0] if not rider.landings.is_empty() else {"result": "none", "tricks": []}
	door = land.result == "clean" and _profile.spin_name(1, 1.0, _profile.stance) in land.tricks
	print("off a heli's door: a spin pressed in the fall lands %s %s  -> %s" % [land.result, land.tricks, "PASS" if door else "FAIL"])
	ok = door and ok
	rider.queue_free()
	await physics_frame
	rider = await _off_door(world, {})
	rider.driver.held["flip"] = 1.0
	await _until(func(): return not rider.landings.is_empty(), 2.0)
	land = rider.landings[0] if not rider.landings.is_empty() else {"result": "none", "tricks": []}
	door = land.result == "crash" and rider.crashes.size() == 1
	print("off a heli's door: a flip pressed in the fall and held on lands %s  -> %s" % [land.result, "PASS" if door else "FAIL"])
	ok = door and ok
	rider.queue_free()
	await physics_frame
	# A web taken in the drop: from there it is off the snow for as long as it swings.
	rider = await _clear_rider(world)
	driver = HeldKeys.new()
	driver.held["web"] = true
	rider.driver = driver
	rider.place(Vector3(0.0, 3.0, 0.0), Vector3.FORWARD)
	rider.rope = Web.new(Vector3(0.0, 40.0, -20.0), 42.0)
	for i in 2:
		await physics_frame
	driver.held["flip"] = 1.0
	for i in 5:
		await physics_frame
	var swung: bool = not rider.on_snow and rider.rope != null and _did(rider, "flip")
	print("a web taken in the drop: a flip pressed on it counts %s  -> %s" % [swung, "PASS" if swung else "FAIL"])
	ok = swung and ok
	rider.queue_free()
	if _profile.deck_free:  # the grab held at GO doesn't make a manual either, until it is pressed again
		rider = await _clear_rider(world)
		driver = HeldKeys.new()
		driver.held["grab"] = true
		rider.driver = driver
		rider.place(at, Vector3.FORWARD)
		await _until(func(): return rider.on_snow, 1.0)
		rider.velocity = Vector3.FORWARD * 10.0
		for i in 5:
			await physics_frame
		var no_manual: bool = rider.on_snow and not rider._manual
		driver.held.erase("grab")
		await physics_frame
		driver.held["grab"] = true
		var manual: bool = await _until(func(): return rider._manual, 0.5)
		print("grab held at GO on a deck: no manual on it %s; pressed again, a manual %s  -> %s" % [no_manual, manual, "PASS" if no_manual and manual else "FAIL"])
		ok = no_manual and manual and ok
		rider.queue_free()
	ground.queue_free()
	await physics_frame
	return ok


## A plane through the origin pitched deg, falling towards -z: a box, or a heightmap, the shape Terrain3D uses.
func _plane(world: Node3D, kind: String, deg: float) -> StaticBody3D:
	var slope := deg_to_rad(deg)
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
	return body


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
	var rider: CharacterBody3D = _rider()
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


## Speed after 2 s on the flat from 12 m/s with the boost set, and how it is ridden.
func _boosted(world: Node3D, thrust: float, tuck: bool, brake: bool) -> float:
	var body := _flat(world, Vector3(200.0, 1.0, 200.0), 1)
	var rider: CharacterBody3D = _rider()
	world.add_child(rider)
	await physics_frame
	rider.place(Vector3(0, 0.05, 60.0), Vector3.FORWARD)
	rider.velocity = Vector3.FORWARD * 12.0
	rider.tuck = tuck
	rider.brake = brake
	rider.boost = thrust
	for i in 2 * Engine.physics_ticks_per_second:
		await physics_frame
	var v := rider.velocity.length()
	rider.queue_free()
	body.queue_free()
	await physics_frame
	return v


func _boost(world: Node3D) -> bool:
	var thrust := 1.5
	var plain: float = await _boosted(world, 0.0, true, false)
	var boosted: float = await _boosted(world, thrust, true, false)
	var gain := boosted - plain
	# Integrated here: the thrust against gliding friction and tucked drag, from 12 m/s, for 2 s.
	var k: float = 0.5 * Rider.RHO * _profile.cda_tuck / Rider.MASS
	var v_ref := 12.0
	var dt := 1.0 / Engine.physics_ticks_per_second
	for i in 2 * Engine.physics_ticks_per_second:
		v_ref += (thrust - _profile.mu_glide * Rider.G - k * v_ref * v_ref) * dt
	var up: float = await _boosted(world, 0.0, false, false)
	var up_set: float = await _boosted(world, thrust, false, false)
	var braked: float = await _boosted(world, 0.0, true, true)
	var braked_set: float = await _boosted(world, thrust, true, true)
	var ok := absf(boosted - v_ref) < 0.05 * (v_ref - 12.0) + 0.05 and gain > 0.0 and up_set == up and braked_set == braked
	print("boost: %.2f m/s after 2 s at %.1f m/s² tucked (integrated %.2f), %.2f m/s more than without; standing %.2f = %.2f, braking %.2f = %.2f -> %s"
			% [boosted, thrust, v_ref, gain, up_set, up, braked_set, braked, "PASS" if ok else "FAIL"])
	return ok


func _carve(world: Node3D) -> bool:
	var straight: float = await _coast(world, 0.0, 12.0)
	var right: float = await _coast(world, 0.3, 12.0)
	var left: float = await _coast(world, -0.3, 12.0)
	# A plank whose edges let go still has to come round, at what they hold, rather than spin out.
	var ok := right <= straight + 0.05 and left <= straight + 0.05 and minf(right, left) > 1.0
	print("carve     12 m/s for 6 s: straight %.2f, carving right %.2f, left %.2f m/s  -> %s" % [straight, right, left,
			"PASS" if ok else "FAIL (a turn added speed)"])
	return ok


func _skim(world: Node3D) -> bool:
	var water := _flat(world, Vector3(60.0, 1.0, 600.0), Rider.WATER_LAYER)
	var rider: CharacterBody3D = _rider()
	world.add_child(rider)
	await physics_frame
	rider.place(Vector3(0, 0.05, 250.0), Vector3.FORWARD)
	rider.velocity = Vector3.FORWARD * 13.0
	rider.tuck = true
	var dt := 1.0 / Engine.physics_ticks_per_second
	var k: float = 0.5 * Rider.RHO * _profile.cda_tuck / Rider.MASS
	var v_ref := 13.0
	var worst := 0.0
	var line := "skim    "
	var t := 0.0
	var t_sink := -1.0
	while t < 12.0:
		await physics_frame
		t += dt
		if v_ref >= _profile.v_plane:
			var trim: float = _profile.trim_max * pow(_profile.v_plane / v_ref, 2.0)
			v_ref -= (Rider.G * tan(trim) + 0.5 * Rider.RHO_WATER * _profile.cf_wet * _profile.wet_area * v_ref * v_ref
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
			"PASS" if ok else "FAIL", worst * 100.0, "sunk" if sank_in_time else "still up", t - t_sink, _profile.v_plane])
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
	var rider: CharacterBody3D = _rider()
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
	# Past what its edges hold (a snowskate's), the plank slides out instead of holding.
	var holds: bool = _profile.edge_hold >= tan(slope)
	var ok: bool = (slid < 0.01 if holds else slid > 1.0) and absf(climb - Rider.CLIMB_V) < 0.05
	print("side slope 30°: stopped across it 5 s, slid %.3f m (%s); stepping up it %.2f m/s up (CLIMB_V %.2f)  -> %s"
			% [slid, "holds" if holds else "edge_hold %.2f lets go" % _profile.edge_hold, climb, Rider.CLIMB_V, "PASS" if ok else "FAIL"])
	rider.queue_free()
	body.queue_free()
	await physics_frame
	if not holds:
		ok = await _edge_limit(world) and ok
		ok = await _slide_air_slide(world) and ok
	return ok


## A plank whose edges let go: stopped across a slope just under edge_hold it stays put with no slide
## recorded, and just over it it slides out, recorded at that pitch.
func _edge_limit(world: Node3D) -> bool:
	var limit := rad_to_deg(atan(_profile.edge_hold))
	var ok := true
	for deg in [limit - 3.0, limit + 3.0]:
		var body := _flat(world, Vector3(200.0, 1.0, 200.0), 1)
		body.rotation.z = deg_to_rad(deg)
		var rider: CharacterBody3D = _rider()
		world.add_child(rider)
		await physics_frame
		rider.place(Vector3(0, 0.05, 0), Vector3.FORWARD)
		for i in 30:
			await physics_frame
		var p0 := rider.global_position
		for i in 3 * Engine.physics_ticks_per_second:
			await physics_frame
		var slid := rider.global_position.distance_to(p0)
		var good: bool = (slid < 0.01 and rider.slides.is_empty()) if deg < limit else (slid > 0.5 and rider.slides.size() == 1
				and absf(rider.slides[0].pitch_deg - deg) < 1.0 and not rider.slides[0].turn)
		print("edge limit %.0f°: across a %.1f° slope 3 s, slid %.3f m, %d slides recorded  -> %s"
				% [limit, deg, slid, rider.slides.size(), "PASS" if good else "FAIL"])
		ok = ok and good
		rider.queue_free()
		body.queue_free()
		await physics_frame
	return ok


## A new rider, its first physics frame spent clear of the ground, so that it is not still on the
## floor where place() puts it.
func _clear_rider(world: Node3D) -> CharacterBody3D:
	var rider: CharacterBody3D = _rider()
	rider.position = Vector3(0.0, 1000.0, 0.0)
	world.add_child(rider)
	await physics_frame
	return rider


## Physics frames until cond() holds or s seconds pass; returns whether it held.
func _until(cond: Callable, s: float) -> bool:
	for i in int(s * Engine.physics_ticks_per_second):
		await physics_frame
		if cond.call():
			return true
	return false


## Off a 30° slope at 10 m/s down it and 5 m/s off it, which lands about 1.2 s later at 1.3 m EFH
## (v⊥ comes back as it left), each case holds its input until its rotation is reached.
func _tricks(world: Node3D) -> bool:
	var slope := deg_to_rad(30.0)
	var body := _flat(world, Vector3(40.0, 1.0, 600.0), 1)
	body.rotation.x = -slope  # falls away towards -z
	var n := Vector3(0.0, cos(slope), -sin(slope))
	var down := Vector3(0.0, -sin(slope), -cos(slope))
	var ok := true
	# name, spin or flip input, the rotation it is held to (°), grab held (s), result, a trick it names
	# (a spin to the right: on a regular-stance board a backside one)
	var spin_name := func(halves: int) -> String: return _profile.spin_name(halves, 1.0, _profile.stance)
	for c in [["360 + grab", "spin", 360.0, 0.4, "clean", spin_name.call(2)], ["180", "spin", 180.0, 0.0, "clean", spin_name.call(1)],
			["270", "spin", 270.0, 0.0, "crash", ""], ["backflip", "flip", -360.0, 0.0, "clean", "Backflip"],
			["half backflip", "flip", -180.0, 0.0, "crash", ""]]:
		var rider: CharacterBody3D = await _clear_rider(world)
		rider.place(n * 0.1, Vector3.FORWARD)
		rider.velocity = down * 10.0 + n * 5.0
		var t := 0.0
		while rider.landings.is_empty() and t < 3.0:
			var turned: float = rad_to_deg(rider._air_yaw if c[1] == "spin" else rider._air_pitch)
			var input := signf(c[2]) if absf(turned) < absf(c[2]) else 0.0
			rider.spin = input if c[1] == "spin" else 0.0
			rider.flip = input if c[1] == "flip" else 0.0
			rider.grab = t < c[3]
			await physics_frame
			t += 1.0 / Engine.physics_ticks_per_second
		var l: Dictionary = rider.landings[0] if not rider.landings.is_empty() else {"result": "none",
				"efh": 0.0, "yaw_deg": 0.0, "tilt_deg": 0.0, "tricks": [], "switch": false, "speed": 0.0}
		var good: bool = l.result == c[4] and (c[5] == "" or c[5] in l.tricks)
		if c[0] == "360 + grab":
			good = good and _profile.grab_plain in l.tricks
		if c[0] == "180":  # come down backwards: a board rides on switch at full speed, skis are brought round
			good = good and l.switch and rider.riding_switch == _profile.rides_switch
			var touch: Vector3 = rider._touch_v
			var along_snow: float = (touch - n * touch.dot(n)).length()
			if _profile.rides_switch:
				good = good and l.speed > 0.9 * along_snow
			else:
				good = good and l.speed < 0.75 * along_snow
		if c[4] == "crash":  # down, and up again
			good = good and rider.fallen and await _until(func(): return not rider.fallen, 6.0)
		print("trick %-13s EFH %.2f m, plank %2.0f° off the travel, body %3.0f° off the normal: %s %s, %.1f m/s on%s  -> %s"
				% [c[0], l.efh, l.yaw_deg, l.tilt_deg, l.result, l.tricks, l.speed,
				", riding switch" if rider.riding_switch else "", "PASS" if good else "FAIL"])
		ok = ok and good
		rider.queue_free()
		await physics_frame
	body.queue_free()
	await physics_frame
	return ok


## Drops from rest onto flat snow: the EFH is the drop. From 4 m the rider crashes, gets up, and
## pushes off again.
func _drops(world: Node3D) -> bool:
	var body := _flat(world, Vector3(100.0, 1.0, 100.0), 1)
	var ok := true
	for h in [1.5, 4.0]:
		var rider: CharacterBody3D = await _clear_rider(world)
		rider.place(Vector3(0.0, h, 0.0), Vector3.FORWARD)
		await _until(func(): return not rider.landings.is_empty(), 3.0)
		var l: Dictionary = rider.landings[0] if not rider.landings.is_empty() else {"result": "none", "efh": 0.0}
		var good: bool = l.result == ("clean" if h < 2.0 else "crash")
		var note := ""
		if h < 2.0:
			good = good and absf(l.efh - h) <= 0.1
		else:
			var up: bool = await _until(func(): return not rider.fallen, 3.0)
			var t_up: float = rider.clock
			rider.tuck = true
			var off: bool = await _until(func(): return rider.velocity.length() > 1.0, 2.0)
			good = good and up and off
			note = ", up after %.1f s and pushing off" % (t_up - l.t) if up and off else ", still down"
		print("drop %.1f m onto flat snow: EFH %.2f m, %s%s  -> %s" % [h, l.efh, l.result, note, "PASS" if good else "FAIL"])
		ok = ok and good
		rider.queue_free()
		await physics_frame
	body.queue_free()
	await physics_frame
	return ok


## Straight into a 4 m wall 2 m ahead on flat snow.
func _walls(world: Node3D) -> bool:
	var floor := _flat(world, Vector3(100.0, 1.0, 100.0), 1)
	var wall := _flat(world, Vector3(20.0, 4.0, 1.0), 1)
	wall.position = Vector3(0.0, 4.0, -10.5)  # its face at z = -10
	var ok := true
	for v0 in [20.0, 3.0]:
		var rider: CharacterBody3D = await _clear_rider(world)
		rider.place(Vector3(0.0, 0.05, -8.0), Vector3.FORWARD)
		for i in 10:
			await physics_frame
		rider.velocity = Vector3.FORWARD * v0
		var met: bool = await _until(func(): return rider.global_position.z < -10.0 + Rider.RADIUS + 0.05, 2.0)
		for i in 30:
			await physics_frame
		var good: bool = met and (rider.crashes.size() == 1) == (v0 > 10.0)
		print("wall at %4.1f m/s: %s  -> %s" % [v0, "crashed, %.1f m/s into it" % rider.crashes[0].into
				if not rider.crashes.is_empty() else ("stopped by it, still up" if met else "never met it"),
				"PASS" if good else "FAIL"])
		ok = ok and good
		rider.queue_free()
		await physics_frame
	floor.queue_free()
	wall.queue_free()
	await physics_frame
	return ok


## A jump released riding up a 25° kicker at 16 m/s pops at most POP_LIP off it; a full charge on
## flat snow still adds JUMP_MAX.
func _pops(world: Node3D) -> bool:
	var ok := true
	var pops := []
	for kind in ["lip", "flat"]:
		var slope := deg_to_rad(25.0) if kind == "lip" else 0.0
		var body := _flat(world, Vector3(40.0, 1.0, 400.0), 1)
		body.rotation.x = slope  # rises towards -z
		var n := Vector3(0.0, cos(slope), sin(slope))
		var rider: CharacterBody3D = await _clear_rider(world)
		rider.place(n * 0.05, Vector3.FORWARD)
		for i in 10:
			await physics_frame
		if kind == "lip":
			rider.velocity = Vector3(0.0, sin(slope), -cos(slope)) * 16.0
		rider.jump = true
		for i in (10 if kind == "lip" else 45):
			await physics_frame
		rider.jump = false
		var pop := 0.0
		for i in 3:
			await physics_frame
			pop = maxf(pop, rider.velocity.dot(n))
		pops.append(pop)
		rider.queue_free()
		body.queue_free()
		await physics_frame
	ok = absf(pops[0] - Rider.POP_LIP) < 0.15 and absf(pops[1] - Rider.JUMP_MAX) < 0.15
	print("pop riding up a 25° kicker at 16 m/s: %.2f m/s off it (POP_LIP %.1f); full charge on the flat %.2f m/s (JUMP_MAX %.1f)  -> %s"
			% [pops[0], Rider.POP_LIP, pops[1], Rider.JUMP_MAX, "PASS" if ok else "FAIL"])
	return ok


class Balancer:
	func drive(r, _delta: float) -> void:
		r.steer = r.balance_steer() if r.grinding else 0.0


## A straight spot from a to b as spots.gd places one: its collider, group and metadata.
func _spot(world: Node3D, kind: String, a: Vector3, b: Vector3, h: float) -> StaticBody3D:
	var faces := PackedVector3Array()
	var rail := kind == "rail"
	var w := Spots.RAIL_W if rail else Spots.LEDGE_W
	Spots._tube(faces, PackedVector3Array([a, b]), PackedFloat32Array([a.y - (Spots.RAIL_W if rail else h), b.y - (Spots.RAIL_W if rail else h)]), w)
	var body := Spots._body(faces, Spots.COLOURS[kind], StandardMaterial3D.new())
	body.add_to_group(kind)
	body.set_meta("spot_id", 1)
	body.set_meta("kind", kind)
	body.set_meta("rideable", true)
	body.set_meta("height_over_ground_m", h)
	body.set_meta("placed", [PackedVector3Array([a, b])])
	world.add_child(body)
	return body


## Sets a rider going at pos, along way, with a balancing driver or none.
func _send(world: Node3D, pos: Vector3, way: Vector3, balance := true) -> CharacterBody3D:
	var rider: CharacterBody3D = await _clear_rider(world)
	if balance:
		rider.driver = Balancer.new()
	rider.place(pos, way)
	rider.velocity = way
	return rider


func _grinds(world: Node3D) -> bool:
	var ok := true
	var floor := _flat(world, Vector3(80.0, 1.0, 400.0), 1)
	var bar := Vector3.UP * Spots.RAIL_H
	var long := _spot(world, "rail", bar + Vector3(0.0, 0.0, 10.0), bar + Vector3(0.0, 0.0, -150.0), Spots.RAIL_H)

	# Dropped onto the rail at 8 m/s: the length to GRIND_MIN_V from v' = -mu g - k v².
	var rider := await _send(world, bar + Vector3(0.0, 0.3, 5.0), Vector3(0.0, 0.0, -8.0))
	await _until(func(): return rider.grinds.size() > 0, 15.0)
	var pass_it: bool = rider.grinds.size() == 1 and rider.grinds[0].end == "slow"
	var k: float = 0.5 * Rider.RHO * _profile.cda_up / Rider.MASS
	var mg: float = _profile.mu_steel * Rider.G
	if rider.grinds.size() > 0:
		var g: Dictionary = rider.grinds[0]
		var want := log((mg + k * g.v_in * g.v_in) / (mg + k * Rider.GRIND_MIN_V * Rider.GRIND_MIN_V)) / (2.0 * k)
		pass_it = pass_it and absf(g.length_m - want) <= 0.05 * want and absf(g.v_in - 8.0) < 0.3
		print("grind dropped on a level rail at %.2f m/s: slid %.2f m, predicted %.2f m (%+.1f %%), %s  -> %s"
				% [g.v_in, g.length_m, want, 100.0 * (g.length_m - want) / want, g.end, "PASS" if pass_it else "FAIL"])
	else:
		print("grind dropped on a level rail: no lock  -> FAIL")
	ok = ok and pass_it
	rider.queue_free()

	# Hands off the balance at speed: off the side, no crash, and up on the snow.
	rider = await _send(world, bar + Vector3(0.0, 0.3, 5.0), Vector3(0.0, 0.0, -20.0), false)
	await _until(func(): return rider.grinds.size() > 0, 8.0)
	var ended: String = rider.grinds[0].end if rider.grinds.size() > 0 else "none"
	var off_at: float = rider.grinds[0].length_m if rider.grinds.size() > 0 else 0.0
	await _until(func(): return rider.on_snow, 3.0)
	for i in 30:
		await physics_frame
	pass_it = ended == "balance" and rider.on_snow and rider.crashes.is_empty() and not rider.fallen and not rider.grinding
	print("grind hands off at 20 m/s: %s after %.1f m, %d crashes, back on the snow %s  -> %s"
			% [ended, off_at, rider.crashes.size(), rider.on_snow, "PASS" if pass_it else "FAIL"])
	ok = ok and pass_it
	rider.queue_free()

	# Each angle off the line, travel and plank together.
	var locks := []
	for deg in [25.0, 45.0]:
		var way := Vector3(0.0, 0.0, -8.0).rotated(Vector3.UP, deg_to_rad(deg))
		# It has to come down on the bar to touch it: from 0.1 m up, that takes sqrt(2 x 0.1 / g).
		rider = await _send(world, bar + Vector3(0.0, 0.1, -20.0) - way * sqrt(0.2 / Rider.G), way)
		var locked := await _until(func(): return rider.grinding, 0.5)
		locks.append(locked)
		rider.queue_free()
		await physics_frame
	pass_it = locks[0] and not locks[1]
	print("grind 25° off the line locks %s, 45° off %s  -> %s" % [locks[0], locks[1], "PASS" if pass_it else "FAIL"])
	ok = ok and pass_it

	# Too hard to land: a 5 m drop along the rail misses the lock and crashes as on snow.
	rider = await _send(world, bar + Vector3(0.0, 5.0, -5.0), Vector3(0.0, 0.0, -8.0))
	var hard_lock := await _until(func(): return rider.grinding, 1.5)
	pass_it = not hard_lock and rider.crashes.size() > 0
	print("grind dropped from 5 m (EFH 5 m): locks %s, %d crashes  -> %s" % [hard_lock, rider.crashes.size(), "PASS" if pass_it else "FAIL"])
	ok = ok and pass_it
	rider.queue_free()
	await physics_frame

	# Riding alongside, 0.45 m off the line, on the snow: clear of the bar.
	rider = await _send(world, Vector3(0.45, 0.05, 0.0), Vector3(0.0, 0.0, -8.0))
	var beside := await _until(func(): return rider.grinding, 1.0)
	pass_it = not beside
	print("riding along beside a rail locks %s  -> %s" % [beside, "PASS" if pass_it else "FAIL"])
	ok = ok and pass_it
	rider.queue_free()

	# Drifting into its side on the snow: free until the body meets the bar, and 45° hits it as a wall.
	var side_x := []
	var side_locks := []
	for deg in [10.0, 45.0]:
		var drift := Vector3(0.0, 0.0, -6.0).rotated(Vector3.UP, deg_to_rad(deg))
		rider = await _send(world, Vector3(0.8, 0.05, 0.0), drift)
		var free_x: float = rider.global_position.x
		for i in 60:
			await physics_frame
			if rider.grinding:
				break
			free_x = absf(rider.global_position.x)
		side_x.append(free_x)
		side_locks.append(rider.grinding)
		rider.queue_free()
		await physics_frame
	var met: float = Rider.RADIUS + Spots.RAIL_W / 2.0 + Rider.GRIND_TOUCH + 6.0 * sin(deg_to_rad(10.0)) / Engine.physics_ticks_per_second
	pass_it = side_locks[0] and side_x[0] <= met and not side_locks[1]
	print("into a rail's side at 10°: locks %s, free to %.3f m off the line (touch by %.3f m); at 45° locks %s  -> %s"
			% [side_locks[0], side_x[0], met, side_locks[1], "PASS" if pass_it else "FAIL"])
	ok = ok and pass_it
	long.queue_free()
	await physics_frame

	# A 5 m rail: leaves the end with its speed, and lands on the snow.
	var short := _spot(world, "rail", bar, bar + Vector3(0.0, 0.0, -5.0), Spots.RAIL_H)
	rider = await _send(world, bar + Vector3(0.0, 0.3, 1.0), Vector3(0.0, 0.0, -8.0))
	await _until(func(): return rider.grinds.size() > 0, 3.0)
	await physics_frame
	var v_off: float = rider.velocity.length()
	var g_end: Dictionary = rider.grinds[0] if rider.grinds.size() > 0 else {"end": "none", "v_out": 0.0}
	await _until(func(): return rider.on_snow, 3.0)
	pass_it = g_end.end == "end" and absf(v_off - g_end.v_out) < 0.2 and rider.crashes.is_empty() and rider.on_snow
	print("grind off the end of a 5 m rail: %s at %.2f m/s, flying at %.2f m/s, %d crashes  -> %s"
			% [g_end.end, g_end.v_out, v_off, rider.crashes.size(), "PASS" if pass_it else "FAIL"])
	ok = ok and pass_it
	rider.queue_free()

	# Ridden into, end on, from the snow: the rail's end and a 0.4 m ledge's.
	await physics_frame
	rider = await _send(world, Vector3(0.0, 0.05, 3.0), Vector3(0.0, 0.0, -8.0))
	var rail_in := await _until(func(): return rider.grinding, 1.0)
	rider.queue_free()
	short.queue_free()
	await physics_frame
	var top := Vector3.UP * 0.4
	var ledge := _spot(world, "ledge", top, top + Vector3(0.0, 0.0, -20.0), 0.4)
	rider = await _send(world, Vector3(0.0, 0.05, 3.0), Vector3(0.0, 0.0, -8.0))
	var ledge_in := await _until(func(): return rider.grinding, 1.0)
	await _until(func(): return rider.grinds.size() > 0, 6.0)
	var g_ledge: Dictionary = rider.grinds[0] if rider.grinds.size() > 0 else {"length_m": 0.0, "end": "none"}
	pass_it = rail_in and ledge_in and rider.crashes.is_empty()
	print("ridden into end on: rail %s, ledge %s (%.1f m on concrete, %s), %d crashes  -> %s"
			% [rail_in, ledge_in, g_ledge.length_m, g_ledge.end, rider.crashes.size(), "PASS" if pass_it else "FAIL"])
	ok = ok and pass_it
	rider.queue_free()
	ledge.queue_free()
	floor.queue_free()
	await physics_frame
	return ok


## Up a 25° ramp whose top edge is the lip, reaching it at 16 m/s with no jump: the angle it leaves at.
func _kicker_lip(world: Node3D) -> bool:
	var slope := deg_to_rad(25.0)
	var run_up := 4.0
	var body := _flat(world, Vector3(20.0, 1.0, 20.0), 1 | Rider.FEATURE_LAYER)
	body.set_meta("type", "kicker")
	body.rotation.x = slope  # rises towards -z, with its lip 10 m along
	var ramp := Vector3(0.0, sin(slope), -cos(slope))
	var n := Vector3(0.0, cos(slope), sin(slope))
	var rider: CharacterBody3D = await _clear_rider(world)
	rider.set_physics_process(false)
	rider.place(ramp * (10.0 - run_up) + n * 0.02, Vector3.FORWARD)
	await physics_frame
	await physics_frame
	var v0 := sqrt(16.0 * 16.0 + 2.0 * rider.G * run_up * (sin(slope) + _profile.mu_glide * cos(slope)))
	rider.velocity = ramp * v0
	rider.set_physics_process(true)
	var left_ms := 0.0
	var left_deg := INF
	var last: Vector3 = rider.velocity
	var was_snow := false
	for i in 90:
		await physics_frame
		if was_snow and not rider.on_snow:
			left_ms = last.length()
			left_deg = rad_to_deg(atan2(last.y, Vector2(last.x, last.z).length()))
			break
		was_snow = rider.on_snow
		last = rider.velocity
	rider.queue_free()
	body.queue_free()
	await physics_frame
	var ok := absf(left_deg - 25.0) <= 1.0
	print("kicker    ridden up 25° with no jump: leaves the lip at %.2f m/s, %.1f° up  -> %s" % [left_ms, left_deg,
			"PASS" if ok else "FAIL (the snap held it to the lip)"])
	return ok


## At 16 m/s over a crest where a rise of rise_deg eases to 5°, on a heightmap on `layer`: on the snow throughout.
func _crest(world: Node3D, layer: int, rise_deg: float, what: String) -> bool:
	var hm := HeightMapShape3D.new()
	hm.map_width = 11
	hm.map_depth = 41
	var data := PackedFloat32Array()
	for j in hm.map_depth:  # 2 m cells, rising towards -z, the crest at j = 20
		var along := (20 - j) * 2.0
		var y := along * tan(deg_to_rad(5.0 if along > 0.0 else rise_deg))
		for i in hm.map_width:
			data.append(y)
	hm.map_data = data
	var cs := CollisionShape3D.new()
	cs.shape = hm
	cs.scale = Vector3(2.0, 1.0, 2.0)
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.set_meta("type", "kicker")
	body.add_child(cs)
	world.add_child(body)
	var rise := deg_to_rad(rise_deg)
	var rider: CharacterBody3D = await _clear_rider(world)
	rider.set_physics_process(false)
	rider.place(Vector3(0.0, -10.0 * tan(rise) + 0.02, 10.0), Vector3.FORWARD)
	await physics_frame
	await physics_frame
	rider.velocity = Vector3(0.0, sin(rise), -cos(rise)) * 16.0
	rider.set_physics_process(true)
	var on_at_start := false
	var off := 0
	for i in 90:  # past the crest and on up the 5°
		await physics_frame
		if rider.on_snow:
			on_at_start = true
		elif on_at_start:
			off += 1
	var passed: bool = rider.global_position.z < -5.0
	rider.queue_free()
	body.queue_free()
	await physics_frame
	var ok := on_at_start and passed and off == 0
	print("crest     16 m/s over a %.0f° rise easing to 5° on %s: %d frames off the snow  -> %s" % [rise_deg, what, off,
			"PASS" if ok else "FAIL (the crest launched it)"])
	return ok


## Up a LEAN_H m ledge whose face leans at each of LEAN_DEGS, met head on at each of LEAN_MS with nobody driving (task T8):
## the rider steps up it and rides on. The slide takes a face past floor_max_angle (55°) for a wall, so the step-up has
## to take it on from there. Until T8 it left every face under 60° to the slide, and neither moved the rider: at 57
## and 59° it stood at the face with its speed kept, at all three speeds.
func _leaning_ledge(world: Node3D) -> bool:
	var ground := StaticBody3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40.0, 2.0, 120.0)
	var gs := CollisionShape3D.new()
	gs.shape = box
	ground.add_child(gs)
	ground.position.y = -1.0
	world.add_child(ground)
	var up := 0
	var met := []
	for deg: float in LEAN_DEGS:
		var run := LEAN_H / tan(deg_to_rad(deg))
		var pts := PackedVector3Array()
		for x: float in [-20.0, 20.0]:
			pts.append_array([Vector3(x, 0.0, 0.0), Vector3(x, LEAN_H, -run), Vector3(x, LEAN_H, -60.0), Vector3(x, -0.5, -60.0),
					Vector3(x, -0.5, 0.0)])
		var shape := ConvexPolygonShape3D.new()
		shape.points = pts
		var cs := CollisionShape3D.new()
		cs.shape = shape
		var ledge := StaticBody3D.new()
		ledge.add_child(cs)
		world.add_child(ledge)
		for v: float in LEAN_MS:
			var rider: CharacterBody3D = await _clear_rider(world)
			rider.set_physics_process(false)
			rider.place(Vector3(0.0, 0.02, 3.0), Vector3.FORWARD)
			await physics_frame
			await physics_frame
			rider.velocity = Vector3.FORWARD * v
			rider.set_physics_process(true)
			var on_top := func() -> bool: return rider.global_position.z < -run - 1.0 and rider.global_position.y > LEAN_H - 0.05
			if await _until(on_top, 2.5) and rider.crashes.is_empty():
				up += 1
			else:
				met.append("%.0f° at %.0f m/s: z %.1f with %.1f m/s" % [deg, v, rider.global_position.z, rider.velocity.length()])
			rider.queue_free()
			await physics_frame
		ledge.queue_free()
		await physics_frame
	ground.queue_free()
	await physics_frame
	var ok := met.is_empty()
	print("up a %.2f m ledge with its face at %s° and %s m/s: %d of %d ride up it%s  -> %s" % [LEAN_H, LEAN_DEGS, LEAN_MS, up,
			LEAN_DEGS.size() * LEAN_MS.size(), "" if ok else ", not " + "; ".join(met), "PASS" if ok else "FAIL"])
	return ok


## Along the foot of a HILL_H m hillside on the terrain's own kind of shape, 1 m cells HILL_ROUGH_M rough, turned 10° into
## it, at each of HILL_DEGS and HILL_MS on HILL_SEEDS grounds, nobody driving (task T8's second review). Its facets read
## either side of floor_max_angle, and the rider must ride them as a slope: no frame may lift it over 0.1 m past three times
## its own speed's share. A step-up that takes any face past 55° lifts it 0.3–0.4 m at a time up the hill. Every other ground
## is a body with no node, as Terrain3D makes its own; the rest are a StaticBody3D, as events.gd's strip is.
func _rough_hillside(world: Node3D) -> bool:
	var rides := 0
	var lifted := 0
	var by := 0.0
	var dir := Vector3(cos(deg_to_rad(10.0)), 0.0, -sin(deg_to_rad(10.0)))
	for deg: float in HILL_DEGS:
		var run := HILL_H / tan(deg_to_rad(deg))
		for ground: int in HILL_SEEDS:
			var hm := HeightMapShape3D.new()
			hm.map_width = 121
			hm.map_depth = 41
			var data := PackedFloat32Array()
			for j in hm.map_depth:
				var z := j - 20.0  # the foot at z = 0, rising towards -z
				for i in hm.map_width:
					var y := clampf(-z / run, 0.0, 1.0) * HILL_H
					if z < -0.5 and z > -run - 0.5:
						y += HILL_ROUGH_M * (hash(Vector3i(i, j, ground + 1)) % 2001 / 1000.0 - 1.0)
					data.append(y)
			hm.map_data = data
			var body: StaticBody3D = null
			var bare := RID()
			if ground % 2 == 1:
				bare = _bare_body(world, hm.get_rid(), Transform3D.IDENTITY)
			else:
				var cs := CollisionShape3D.new()
				cs.shape = hm
				body = StaticBody3D.new()
				body.add_child(cs)
				world.add_child(body)
			for v: float in HILL_MS:
				var rider: CharacterBody3D = await _clear_rider(world)
				rider.set_physics_process(false)
				rider.place(Vector3(-40.0, 0.02, 0.86), dir)
				await physics_frame
				await physics_frame
				rider.velocity = dir * v
				rider.set_physics_process(true)
				var last := rider.global_position.y
				var steps := 0.0
				for i in 4 * Engine.physics_ticks_per_second:
					await physics_frame
					var up := rider.global_position.y - last
					last = rider.global_position.y
					if up > 3.0 * absf(rider.velocity.y) / Engine.physics_ticks_per_second + 0.1:
						steps += up
				rides += 1
				lifted += int(steps > 0.0)
				by += steps
				rider.queue_free()
				await physics_frame
			if body == null:
				PhysicsServer3D.free_rid(bare)
			else:
				body.queue_free()
			await physics_frame
	var ok := lifted == 0
	print("along a %.0f m hillside at %s° and %s m/s, %.2f m rough: %d of %d rides lifted up it, by %.2f m in all  -> %s"
			% [HILL_H, HILL_DEGS, HILL_MS, HILL_ROUGH_M, lifted, rides, by, "PASS" if ok else "FAIL"])
	return ok


## Off a 2 m ledge, a box on the terrain's layer as the city's decks, roofs and stairs are, onto a 20° slope (task I13),
## at each speed from LEDGE_V0 to LEDGE_V1, LEDGE_STEP apart, with nobody driving: each flies clear of the corner. It
## leaves the snow within LEDGE_TURN_DEG of level, down or up (gravity's share since it left taken out), touches
## nothing past the edge before it lands, and lands on the slope, 2 m or more down. Before I13 the corner turned the
## speed down its face at 42 of the 43 speeds, from 2.8° (at 18 m/s) to 55.5° (at 3.5 m/s); 53.8° at 14 m/s.
func _ledge_corner(world: Node3D) -> bool:
	var ledge := StaticBody3D.new()  # its top at y = 0 from z = 10 to the edge at z = -20
	var box := BoxShape3D.new()
	box.size = Vector3(40.0, 10.0, 30.0)
	var cs := CollisionShape3D.new()
	cs.shape = box
	ledge.add_child(cs)
	ledge.position = Vector3(0.0, -5.0, -5.0)
	world.add_child(ledge)
	var hm := HeightMapShape3D.new()  # 2 m under the top to the edge, then falling at 20°, 1 m cells to z = -190
	hm.map_width = 41
	hm.map_depth = 201
	var data := PackedFloat32Array()
	for j in hm.map_depth:
		var z := -190.0 + j
		for i in hm.map_width:
			data.append(-2.0 - maxf(-20.0 - z, 0.0) * tan(deg_to_rad(20.0)))
	hm.map_data = data
	var hcs := CollisionShape3D.new()
	hcs.shape = hm
	var slope := StaticBody3D.new()
	slope.add_child(hcs)
	slope.position.z = -90.0
	world.add_child(slope)
	var rider: CharacterBody3D = await _clear_rider(world)
	var bad := []
	var worst := -INF  # the most down from level any left at: under 0, up, where the top still bore it a frame into the air
	var worst_v := 0.0
	var efh_lo := INF
	var efh_hi := 0.0
	var count := 0
	var v0 := LEDGE_V0
	while v0 <= LEDGE_V1 + 0.01:
		count += 1
		rider.set_physics_process(false)
		rider.place(Vector3(0.0, 0.02, -17.0), Vector3.FORWARD)
		await physics_frame
		await physics_frame
		rider.velocity = Vector3.FORWARD * v0
		rider.set_physics_process(true)
		var turn := -INF  # ° down from level it left the snow at
		var touched := 0  # frames on the snow past the edge before the landing
		var was_snow := false
		for i in 4 * Engine.physics_ticks_per_second:
			await physics_frame
			if was_snow and not rider.on_snow and turn == -INF:
				var vy: float = rider.velocity.y + Rider.G * rider.air_s
				turn = rad_to_deg(atan2(-vy, Vector2(rider.velocity.x, rider.velocity.z).length()))
			elif rider.on_snow and turn != -INF and rider.landings.is_empty() and rider.global_position.z < -20.0:
				touched += 1
			if not rider.landings.is_empty():
				break
			was_snow = rider.on_snow
		var land: Dictionary = rider.landings[0] if not rider.landings.is_empty() else {}
		var clear: bool = turn != -INF and absf(turn) <= LEDGE_TURN_DEG and touched == 0 and not land.is_empty() and land.pos.y < -2.0
		if turn > worst:
			worst = turn
			worst_v = v0
		if not land.is_empty():
			efh_lo = minf(efh_lo, land.efh)
			efh_hi = maxf(efh_hi, land.efh)
		if not clear:
			bad.append("%.1f m/s (%s)" % [v0, ("left %.1f° down, %d frames on the snow past the edge, landed %s" % [turn, touched,
					("%.2f m down" % -land.pos.y) if not land.is_empty() else "nowhere in 4 s"]) if turn != -INF else "never left the snow"])
		v0 += LEDGE_STEP
	rider.queue_free()
	ledge.queue_free()
	slope.queue_free()
	await physics_frame
	var ok := bad.is_empty()
	print("ledge     off a 2 m ledge onto 20° at %.1f to %.1f m/s, %.1f m/s apart: %d of %d fly clear, leaving %s, landing %.2f to %.2f m EFH  -> %s"
			% [LEDGE_V0, LEDGE_V1, LEDGE_STEP, count - bad.size(), count,
			("at most %.1f° down (at %.1f m/s)" % [worst, worst_v]) if worst > 0.0 else "none of them down from level", efh_lo, efh_hi,
			"PASS" if ok else "FAIL (the corner turned it: %s)" % ", ".join(bad)])
	return ok


## Where the snap reaches snow past a built corner it holds, as before task I13 (its review): with nobody driving, down a
## 40° ramp, a model's trimesh on the terrain's layer, onto level snow (a heightmap) at 15, 20 and 25 m/s, the rider stays
## on the snow through the foot and keeps 90 % of its speed there (I13 at first let go at 25 m/s and lost 26 %); and off a
## 0.59 m riser onto level ground at 3 to 24 m/s it never lets go (the Salish Steps' are 0.5965 m, and the ball once
## reached 2 cm short of them). Nor off the edge of a feature's top, a trimesh on the features' layer with nothing under it
## for 2 m: every feature holds, and Jolt's overlap query, which meets no trimesh, once let it go at 6-24 m/s (c3bb99c).
## Nor at a crest of the snow, falling away at 60°, with a model's edge beside the line as the body's nearest contact
## (Volunteer Park's board brushes one): the terrain holds, and reading the nearest contact alone once let it go at
## 12-24 m/s (38fad60).
func _built_holds(world: Node3D) -> bool:
	var bad := []
	var deg := 40.0
	var top := Vector3(0.0, 30.0 * sin(deg_to_rad(deg)), 0.0)
	var foot := Vector3(0.0, 0.0, -30.0 * cos(deg_to_rad(deg)))
	var faces := PackedVector3Array()
	for p in [top + Vector3(-20, 0, 0), top + Vector3(20, 0, 0), foot + Vector3(20, 0, 0), top + Vector3(-20, 0, 0),
			foot + Vector3(20, 0, 0), foot + Vector3(-20, 0, 0)]:
		faces.append(p)
	var trimesh := ConcavePolygonShape3D.new()
	trimesh.backface_collision = true
	trimesh.set_faces(faces)
	var ramp := StaticBody3D.new()
	var rcs := CollisionShape3D.new()
	rcs.shape = trimesh
	ramp.add_child(rcs)
	world.add_child(ramp)
	var hm := HeightMapShape3D.new()
	hm.map_width = 41
	hm.map_depth = 201
	var data := PackedFloat32Array()
	data.resize(hm.map_width * hm.map_depth)
	data.fill(0.0)
	hm.map_data = data
	var hcs := CollisionShape3D.new()
	hcs.shape = hm
	var level := StaticBody3D.new()
	level.add_child(hcs)
	level.position.z = -100.0
	world.add_child(level)
	var rider: CharacterBody3D = await _clear_rider(world)
	var along := Vector3(0.0, -sin(deg_to_rad(deg)), -cos(deg_to_rad(deg)))
	var n := Vector3(0.0, cos(deg_to_rad(deg)), -sin(deg_to_rad(deg)))
	var worst := 1.0
	for v0 in [15.0, 20.0, 25.0]:
		rider.set_physics_process(false)
		rider.place(foot - along * 4.0 + n * 0.03, Vector3.FORWARD)
		await physics_frame
		await physics_frame
		rider.velocity = along * v0
		rider.set_physics_process(true)
		var v_in := 0.0
		var off := 0
		var past := 0
		while past < 30:
			await physics_frame
			if rider.global_position.z > foot.z + 0.3:
				v_in = rider.velocity.length()
			else:
				past += 1
				off += 0 if rider.on_snow else 1
		var kept: float = rider.velocity.length() / maxf(v_in, 0.01)
		worst = minf(worst, kept)
		if off > 0 or kept < 0.9:
			bad.append("down the ramp at %.0f m/s: %d frames off the snow, %.0f %% of the speed kept" % [v0, off, 100.0 * kept])
	ramp.queue_free()
	level.queue_free()
	var riser := _flat(world, Vector3(40.0, 10.0, 30.0), 1)  # its top at y = 0 from z = 10 to its edge at z = -20
	riser.position = Vector3(0.0, 0.0, -5.0)
	var below := _flat(world, Vector3(40.0, 10.0, 200.0), 1)  # 0.59 m under it from the edge on
	below.position = Vector3(0.0, -0.59, -120.0)
	await physics_frame
	var let_go: Array = await _let_go_speeds(rider)
	if not let_go.is_empty():
		bad.append("off the 0.59 m riser it let go at %s" % ", ".join(let_go))
	riser.queue_free()
	below.queue_free()
	var top_faces := PackedVector3Array([Vector3(-20, 0, 10), Vector3(20, 0, 10), Vector3(20, 0, -20),
			Vector3(-20, 0, 10), Vector3(20, 0, -20), Vector3(-20, 0, -20)])  # its edge at z = -20
	var feature_top := ConcavePolygonShape3D.new()
	feature_top.backface_collision = true
	feature_top.set_faces(top_faces)
	var feature := StaticBody3D.new()
	feature.collision_layer = 1 | Rider.FEATURE_LAYER
	var fcs := CollisionShape3D.new()
	fcs.shape = feature_top
	feature.add_child(fcs)
	world.add_child(feature)
	var ground := _flat(world, Vector3(40.0, 1.0, 200.0), 1)  # 2 m under it from the edge on
	ground.position = Vector3(0.0, -2.0, -120.0)
	await physics_frame
	let_go = await _let_go_speeds(rider)
	if not let_go.is_empty():
		bad.append("off a feature's edge it let go at %s" % ", ".join(let_go))
	feature.queue_free()
	ground.queue_free()
	# On the snow beside a model: a slab whose top edge runs along the line 0.15 m to the side and 5 cm over the snow, so
	# that it, not the snow, is the body's nearest contact, up to a crest where the snow falls away at 60°.
	var crest_data := PackedFloat32Array()
	for j in 201:
		for i in 41:
			crest_data.append(minf(0.0, (float(j) - 100.0 + 20.0) * tan(deg_to_rad(60.0))))  # 1 m cells; the crest at z = -20
	var crest_hm := HeightMapShape3D.new()
	crest_hm.map_width = 41
	crest_hm.map_depth = 201
	crest_hm.map_data = crest_data
	var crest_cs := CollisionShape3D.new()
	crest_cs.shape = crest_hm
	var snow := StaticBody3D.new()
	snow.add_child(crest_cs)
	world.add_child(snow)
	var e := 0.15
	var t := 0.05
	var slab_faces := PackedVector3Array()
	for p in [Vector3(e, t, 10), Vector3(10, t, 10), Vector3(10, t, -20), Vector3(e, t, 10), Vector3(10, t, -20), Vector3(e, t, -20),
			Vector3(e, t, 10), Vector3(e, t, -20), Vector3(e, -3, -20), Vector3(e, t, 10), Vector3(e, -3, -20), Vector3(e, -3, 10),
			Vector3(e, t, -20), Vector3(10, t, -20), Vector3(10, -3, -20), Vector3(e, t, -20), Vector3(10, -3, -20), Vector3(e, -3, -20)]:
		slab_faces.append(p)  # its top, its side along the line and its end at the crest
	var slab_shape := ConcavePolygonShape3D.new()
	slab_shape.backface_collision = true
	slab_shape.set_faces(slab_faces)
	var slab := StaticBody3D.new()
	var scs := CollisionShape3D.new()
	scs.shape = slab_shape
	slab.add_child(scs)
	world.add_child(slab)
	await physics_frame
	let_go = await _let_go_speeds(rider)
	if not let_go.is_empty():
		bad.append("on the snow beside a model it let go at the crest at %s" % ", ".join(let_go))
	rider.queue_free()
	snow.queue_free()
	slab.queue_free()
	await physics_frame
	var ok := bad.is_empty()
	print("built     down a 40° model onto level snow at 15-25 m/s: on the snow, %.0f %% of the speed kept at worst; off a 0.59 m riser, a feature's edge and a crest beside a model at 3-24 m/s: no let-go  -> %s"
			% [100.0 * worst, "PASS" if ok else "FAIL (%s)" % "; ".join(bad)])
	return ok


## The speeds, every 3 m/s from 3 to 24, at which the rider, set going along -z at (0, 0.02, -17) towards an edge at
## z = -20, lets go of a corner (`_let_go`) within 1 s.
func _let_go_speeds(rider: CharacterBody3D) -> Array:
	var let_go := []
	var v := 3.0
	while v <= 24.01:
		rider.set_physics_process(false)
		rider.place(Vector3(0.0, 0.02, -17.0), Vector3.FORWARD)
		await physics_frame
		await physics_frame
		rider.velocity = Vector3.FORWARD * v
		rider.set_physics_process(true)
		for i in Engine.physics_ticks_per_second:
			await physics_frame
			if rider._let_go:
				let_go.append("%.0f m/s" % v)
				break
		v += 3.0
	return let_go


## Down STEPS_N steps of the Salish Steps' riser and tread, a trimesh on the terrain's layer, with nobody driving (task I19).
## From STEPS_STARTS starts 1 cm apart, so that the body meets the nosings at every phase of its frames, the speed 1 s past
## the edge is the same within STEPS_SPREAD, it never leaves the snow, and it is past the foot with no fall. On `main` at
## 8fd4b80 the starts ended 2.3 m/s apart at 3 m/s, 8.2 apart at 5.15 with 5 falls, and 9.3 apart at 8 with 14 falls.
## Then out of the air: let go 0.3 m over the first step at 4 m/s, in 12 places over a tread's length, it lands clean each time,
## within 0.3 m of EFH (`main`: 0.20 to 3.87 m, 9 of 12 crash). Braked, it stops on them, as on level treads. And across them
## at STEPS_SIDE the same holds, where a riser looked for only behind the rider let it go again and again (I19's review).
func _steps(world: Node3D) -> bool:
	var faces := PackedVector3Array()
	var foot_z := -STEPS_TREAD * (STEPS_N - 1)
	for i in STEPS_N + 1:  # each tread, the first the floor over the flight, and the riser down from it
		var y := -STEPS_RISER * i
		var back := 30.0 if i == 0 else -STEPS_TREAD * (i - 1)
		var front := foot_z - 100.0 if i == STEPS_N else -STEPS_TREAD * i
		for p in [Vector3(-40, y, back), Vector3(40, y, back), Vector3(40, y, front),
				Vector3(-40, y, back), Vector3(40, y, front), Vector3(-40, y, front)]:
			faces.append(p)
		if i < STEPS_N:
			for p in [Vector3(-40, y, front), Vector3(40, y, front), Vector3(40, y - STEPS_RISER, front),
					Vector3(-40, y, front), Vector3(40, y - STEPS_RISER, front), Vector3(-40, y - STEPS_RISER, front)]:
				faces.append(p)
	var trimesh := ConcavePolygonShape3D.new()
	trimesh.backface_collision = true
	trimesh.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = trimesh
	var steps := StaticBody3D.new()
	steps.add_child(cs)
	world.add_child(steps)
	var rider: CharacterBody3D = await _clear_rider(world)
	var bad := []
	var said := []
	for run: Array in STEPS_V.map(func(v): return [v, 0.0]) + [STEPS_SIDE]:
		var v0: float = run[0]
		var way := Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(run[1]))
		var speeds := []
		var falls := 0
		var off := 0
		var short := 0
		for k in STEPS_STARTS:
			rider.set_physics_process(false)
			rider.place(Vector3(-20.0 * signf(run[1]), 0.02, 2.0 + 0.01 * k), way)
			await physics_frame
			await physics_frame
			rider.velocity = way * v0
			rider.set_physics_process(true)
			await _until(func(): return rider.global_position.z < 0.0, 2.0)
			for i in Engine.physics_ticks_per_second:
				await physics_frame
				off += 0 if rider.on_snow else 1
			speeds.append(rider.velocity.length())
			if run[1] == 0.0:
				short += 0 if await _until(func(): return rider.global_position.z < foot_z - 2.0, 4.0) else 1
			falls += rider.crashes.size()
		said.append("%.2f-%.2f from %.2f%s" % [speeds.min(), speeds.max(), v0, "" if run[1] == 0.0 else " at %.0f° across them" % run[1]])
		if speeds.max() - speeds.min() > STEPS_SPREAD or falls > 0 or off > 0 or short > 0:
			bad.append("at %.2f m/s, %.0f° off the fall line: %.2f m/s apart, %d falls, %d frames off the snow, %d short of the foot"
					% [v0, run[1], speeds.max() - speeds.min(), falls, off, short])
	var efh := []
	for k in 12:
		rider.set_physics_process(false)
		rider.place(Vector3(0.0, 0.3 - STEPS_RISER, -0.4 - STEPS_TREAD * k / 12.0), Vector3.FORWARD)
		await physics_frame
		await physics_frame
		rider.velocity = Vector3.FORWARD * 4.0
		rider.set_physics_process(true)
		await _until(func(): return not rider.landings.is_empty(), 2.0)
		var l: Dictionary = rider.landings[0] if not rider.landings.is_empty() else {"result": "none", "why": "", "efh": 0.0}
		efh.append(l.efh)
		if l.result != "clean":
			bad.append("let go over the steps at z %.2f: %s %s at %.2f m EFH" % [-0.4 - STEPS_TREAD * k / 12.0, l.result, l.why, l.efh])
	if efh.max() - efh.min() > 0.3:
		bad.append("let go over the steps: landings %.2f m EFH apart" % (efh.max() - efh.min()))
	rider.set_physics_process(false)
	rider.place(Vector3(0.0, 0.02, 2.0), Vector3.FORWARD)
	await physics_frame
	await physics_frame
	rider.velocity = Vector3.FORWARD * STEPS_V[1]
	rider.set_physics_process(true)
	await _until(func(): return rider.global_position.z < -1.0, 2.0)
	rider.brake = true
	var stopped: bool = await _until(func(): return rider.velocity.length() < 0.1, 4.0) and rider.global_position.z > foot_z
	if not stopped:
		bad.append("braked on the steps it is still going %.1f m/s at z %.1f" % [rider.velocity.length(), rider.global_position.z])
	rider.queue_free()
	steps.queue_free()
	await physics_frame
	var ok := bad.is_empty()
	print("steps     down %d steps of %.4f m on %.2f m treads, %d starts 1 cm apart: 1 s past the edge at %s m/s; let go over them, landing at %.2f-%.2f m EFH; braked, it stops on them %s  -> %s"
			% [STEPS_N, STEPS_RISER, STEPS_TREAD, STEPS_STARTS, ", ".join(said), efh.min(), efh.max(), stopped, "PASS" if ok else "FAIL (%s)" % "; ".join(bad)])
	return ok


## A floor, and a wall along x with its face at z = -3, height tall and thick 4 m. Returns both.
func _wall_site(world: Node3D, tall: float) -> Array:
	var floor := _flat(world, Vector3(400.0, 1.0, 100.0), 1)
	var wall := _flat(world, Vector3(300.0, tall, 4.0), 1)
	wall.position = Vector3(0.0, tall, -5.0)
	return [floor, wall]


## A rider on the snow z_off from the wall's face, going at v0 m/s, deg off the wall towards it. Runs
## along +x; its heading is the travel.
func _run_at_wall(world: Node3D, v0: float, deg: float, hold: bool, z_off := 1.5) -> CharacterBody3D:
	var rider: CharacterBody3D = await _clear_rider(world)
	var dir := Vector3(cos(deg_to_rad(deg)), 0.0, -sin(deg_to_rad(deg)))
	rider.place(Vector3(-100.0, 0.05, -3.0 + z_off), dir)
	for i in 10:
		await physics_frame
	rider.velocity = dir * v0
	rider.wall_ride = hold
	return rider


## The flight predicted from the velocity v as the wall is met, wall normal +z, by the rule the README
## states: the share carve of the energy into the wall turned up it (met falling, the speed it gives
## taken off the fall), mu_glide of it off the speed, then gravity and drag as rider.gd
## steps them, each frame's move at the new velocity, until back at the height it started. Returns
## {distance, height, v_down}.
func _predict_wall_ride(v: Vector3) -> Dictionary:
	var into := -v.z
	var rise: float = sqrt(v.y * v.y + _profile.carve * into * into) if v.y > 0.0 else v.y + sqrt(_profile.carve) * into
	var vel := Vector3(v.x, rise, 0.0)
	vel -= vel.normalized() * _profile.mu_glide * into
	var dt := 1.0 / Engine.physics_ticks_per_second
	var k: float = 0.5 * Rider.RHO * _profile.cda_up / Rider.MASS
	var pos := Vector2.ZERO  # along the wall, up it
	var top := 0.0
	while true:
		vel += Vector3(0.0, -Rider.G * dt, 0.0)
		vel -= vel * minf(k * vel.length() * dt, 1.0)
		pos += Vector2(vel.x, vel.y) * dt
		top = maxf(top, pos.y)
		if pos.y <= 0.0:
			return {"distance": pos.x, "height": top, "v_down": -vel.y}
	return {}


## Frames until the rider is on a wall; returns the velocity of the frame before it met it, and x as
## it met it.
func _meet_wall(rider: CharacterBody3D) -> Dictionary:
	var v: Vector3 = rider.velocity
	for i in 180:
		v = rider.velocity
		await physics_frame
		if rider.wall_riding:
			break
	return {"v": v, "x": rider.global_position.x}


## The task's check: 12 m/s, 25° off the wall, held. It keeps the velocity of the frame before it met
## the wall for the prediction, reads the ride off rider.gd and the distance off the position.
func _wall_rides(world: Node3D) -> bool:
	var ok := true
	var site := _wall_site(world, 8.0)
	var rider: CharacterBody3D = await _run_at_wall(world, 12.0, 25.0, true)
	var met: Dictionary = await _meet_wall(rider)
	var x_in: float = met.x
	var p := _predict_wall_ride(met.v)
	await _until(func(): return not rider.wall_riding, 4.0)
	var went: float = rider.global_position.x - x_in
	await _until(func(): return rider.on_snow, 1.0)
	var good: bool = rider.wall_rides.size() == 1 and rider.landings.size() == 1
	if good:
		var w: Dictionary = rider.wall_rides[0]
		var l: Dictionary = rider.landings[0]
		var err: float = absf(went - p.distance) / p.distance
		good = err < 0.05 and absf(w.height_m - p.height) / p.height < 0.05 and w.why == "floor" \
				and l.result == "clean" and rider.crashes.is_empty() and rider.impacts.is_empty()
		print("%s at 12 m/s, 25° off a wall: %.2f m along it (predicted %.2f, %.1f%% off), %.2f m up (predicted %.2f), %.2f s; %s at %.2f m EFH  -> %s"
				% [w.name, went, p.distance, err * 100.0, w.height_m, p.height, w.s, l.result, l.efh, "PASS" if good else "FAIL"])
	else:
		print("wall ride at 12 m/s: %d rides, %d landings  -> FAIL" % [rider.wall_rides.size(), rider.landings.size()])
	ok = ok and good
	await _free(rider)
	for case in [["no hold", 12.0, 25.0, false, false], ["5 m/s", 5.0, 25.0, true, false],
			["70° off it", 7.0, 70.0, true, false], ["a brush at 3°", 12.0, 3.0, true, false],
			["held, 40° off it", 11.0, 40.0, true, true]]:
		rider = await _run_at_wall(world, case[1], case[2], case[3], 1.0)
		for i in 120:
			await physics_frame
		var rode: bool = not rider.wall_rides.is_empty()
		good = rode == case[4] and rider.crashes.is_empty()
		print("%-17s %s, %d crashes  -> %s" % [case[0] + ":", "rode the wall" if rode else "did not ride it",
				rider.crashes.size(), "PASS" if good else "FAIL"])
		ok = ok and good
		await _free(rider)
	# The same wall where its collider is a plain node, as a streamed trunk's (the TreeCollision node) and the terrain's
	# (the Terrain3D node) are: nothing built, so held at 12 m/s and 25° it is not ridden.
	for b in site:
		b.collision_layer = 0
	var unbuilt := _unbuilt_wall(world, Vector3(300.0, 8.0, 4.0), Vector3(0.0, 4.0, -5.0))
	var floor_only := _flat(world, Vector3(400.0, 1.0, 100.0), 1)
	rider = await _run_at_wall(world, 12.0, 25.0, true, 1.0)
	for i in 120:
		await physics_frame
	var touched: bool = rider.global_position.z < -2.6  # against the face at z -3, a radius off it
	good = rider.wall_rides.is_empty() and rider.crashes.is_empty() and touched
	print("a wall with no StaticBody3D (a trunk's or the terrain's collider), held: %s, %d crashes  -> %s" % [
			"rode it" if not rider.wall_rides.is_empty() else "not ridden", rider.crashes.size(), "PASS" if good else "FAIL"])
	ok = ok and good
	await _free(rider)
	unbuilt[1].free()
	PhysicsServer3D.free_rid(unbuilt[0])
	PhysicsServer3D.free_rid(unbuilt[2])
	floor_only.queue_free()
	for b in site:
		b.collision_layer = 1
	await physics_frame
	# A trunk standing 6 cm proud of the wall's face partway along (as spot 2231 has one): the ride goes on past it
	# along the built wall, and comes down on the floor, as it does with no trunk there.
	rider = await _run_at_wall(world, 12.0, 25.0, true, 1.0)  # the same ride with no trunk, for its length
	for i in 180:
		await physics_frame
	var clear_m: float = rider.wall_rides[0].distance_m if not rider.wall_rides.is_empty() else 0.0
	await _free(rider)
	var trunk := _unbuilt_wall(world, Vector3(0.3, 8.0, 0.3), Vector3(-96.0, 4.0, -3.09))
	rider = await _run_at_wall(world, 12.0, 25.0, true, 1.0)
	for i in 180:
		await physics_frame
	var past: Dictionary = rider.wall_rides[0] if not rider.wall_rides.is_empty() else {}
	good = not past.is_empty() and past.why == "floor" and past.distance_m > 0.6 * clear_m and rider.crashes.is_empty()
	print("a trunk in the wall's face, held: %s, %.1f m along (%.1f with no trunk), %d crashes  -> %s" % [
			"ends " + past.why if not past.is_empty() else "no ride", past.get("distance_m", 0.0), clear_m, rider.crashes.size(), "PASS" if good else "FAIL"])
	ok = ok and good
	await _free(rider)
	trunk[1].free()
	PhysicsServer3D.free_rid(trunk[0])
	PhysicsServer3D.free_rid(trunk[2])
	await physics_frame
	ok = await _wall_into_unbuilt(world, site) and ok
	# Too hard into it is still a wall met: 16 m/s at 40° is 10.3 m/s into it.
	rider = await _run_at_wall(world, 16.0, 40.0, true, 1.0)
	for i in 60:
		await physics_frame
	good = rider.wall_rides.is_empty() and rider.crashes.size() == 1 and rider.crashes[0].why == "wall"
	print("16 m/s, 40° off it, held: %d crashes  -> %s" % [rider.crashes.size(), "PASS" if good else "FAIL"])
	ok = ok and good
	await _free(rider)
	# Letting go leaves the wall where it is, and the rider falls beside it.
	rider = await _run_at_wall(world, 12.0, 25.0, true, 1.0)
	await _until(func(): return rider.wall_riding, 1.0)
	for i in 12:
		await physics_frame
	# The figure's soles go to the wall: the one part of the lean a headless run can read.
	var to_wall: float = -rider.get_node("Visual").position.dot(rider.wall_normal)
	good = to_wall > 0.5 * rider.RADIUS
	print("the figure on the wall: %.2f m towards it  -> %s" % [to_wall, "PASS" if good else "FAIL"])
	ok = ok and good
	rider.wall_ride = false
	await physics_frame
	await physics_frame
	good = not rider.wall_riding and not rider.wall_rides.is_empty() and rider.wall_rides[0].why == "let go"
	print("let go on the wall: %s  -> %s" % [rider.wall_rides[0].why if not rider.wall_rides.is_empty() else "still on", "PASS" if good else "FAIL"])
	ok = ok and good
	await _free(rider)
	for b in site:
		b.queue_free()
	await physics_frame
	ok = await _wall_top(world) and ok
	ok = await _wall_transfer(world) and ok
	ok = await _wall_bank(world) and ok
	ok = await _wall_downhill(world) and ok
	ok = await _wall_edge(world) and ok
	return ok


## A built wall that ends at x -96 where something unbuilt goes on (as a terrain face or a trunk can): turned 20° into
## the ride, it is slid along and the ride ends there, not carried on; met square at 11 m/s, it is a crash.
func _wall_into_unbuilt(world: Node3D, site: Array) -> bool:
	var ok := true
	for b in site:
		b.collision_layer = 0
	var floor_only := _flat(world, Vector3(400.0, 1.0, 100.0), 1)
	var built := _flat(world, Vector3(54.0, 8.0, 4.0), 1)
	built.position = Vector3(-123.0, 8.0, -5.0)
	var a := deg_to_rad(20.0)
	var d := Vector3(cos(a), 0.0, sin(a))
	var out := Vector3(-sin(a), 0.0, cos(a))  # towards the rider
	var cases := [
		["a wall's end where something unbuilt turns 20° into the ride", Vector3(20.0, 8.0, 0.4),
			Vector3(-96.0, 4.0, -3.0) + d * 10.0 - out * 0.2, Basis(Vector3.UP, -a), "end"],
		["something unbuilt across the wall, met square", Vector3(0.4, 8.0, 4.0), Vector3(-95.8, 4.0, -1.0), Basis(), "crash"],
	]
	for c in cases:
		var obstacle := _unbuilt_wall(world, c[1], c[2], c[3])
		await physics_frame
		var rider: CharacterBody3D = await _run_at_wall(world, 12.0, 25.0, true, 1.0)
		for i in 180:
			await physics_frame
		var why: String = rider.wall_rides[0].why if not rider.wall_rides.is_empty() else "no ride"
		var good: bool = why == c[4] and (rider.crashes.size() == 1 and rider.crashes[0].why == "wall" if c[4] == "crash" else rider.crashes.is_empty())
		print("%s: the ride ends %s, %d crashes  -> %s" % [c[0], why, rider.crashes.size(), "PASS" if good else "FAIL"])
		ok = ok and good
		await _free(rider)
		obstacle[1].free()
		PhysicsServer3D.free_rid(obstacle[0])
		PhysicsServer3D.free_rid(obstacle[2])
	built.queue_free()
	floor_only.queue_free()
	for b in site:
		b.collision_layer = 1
	await physics_frame
	return ok


## A box on layer 1 whose collider is a plain Node3D, as tree_collision.gd builds a trunk's: a server body with
## the node's instance id. Returns [body RID, node, shape RID].
func _unbuilt_wall(world: Node3D, size: Vector3, at: Vector3, turn := Basis()) -> Array:
	var node := Node3D.new()
	world.add_child(node)
	var box := PhysicsServer3D.box_shape_create()
	PhysicsServer3D.shape_set_data(box, size * 0.5)
	var body := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_add_shape(body, box, Transform3D(turn, at))
	PhysicsServer3D.body_set_collision_layer(body, 1)
	PhysicsServer3D.body_set_collision_mask(body, 0)
	PhysicsServer3D.body_attach_object_instance_id(body, node.get_instance_id())
	PhysicsServer3D.body_set_space(body, world.get_world_3d().space)
	return [body, node, box]


func _free(rider: CharacterBody3D) -> void:
	rider.queue_free()
	await physics_frame


## Off a full jump (JUMP_MAX) into a 3 m wall at 12 m/s, 25° off it, the rider goes over its top and
## lands on it. With little carve, as on a snowskate, it only just gets there and stumbles on the edge.
func _wall_top(world: Node3D) -> bool:
	var site := _wall_site(world, 3.0)
	var rider: CharacterBody3D = await _run_at_wall(world, 12.0, 25.0, true, 3.6)
	rider.jump = true  # 3 m out at 5 m/s towards the wall: let go after the full charge's 0.6 s, just short of it
	for i in 36:
		await physics_frame
	rider.jump = false
	await _until(func(): return not rider.wall_rides.is_empty(), 2.0)
	await _until(func(): return rider.on_snow, 3.0)
	var w: Dictionary = rider.wall_rides[0] if not rider.wall_rides.is_empty() else {"why": "none", "height_m": 0.0}
	var y: float = rider.global_position.y
	var first: String = rider.landings[0].result if not rider.landings.is_empty() else "none"
	var over: bool = first == "stumble" if _profile.deck_free else absf(y - 3.0) < 0.1
	var good: bool = w.why == "top" and over and rider.crashes.is_empty()
	print("a full jump into a 3 m wall: left at its %s, %.2f m up it, stands %.2f m up, %d crashes  -> %s"
			% [w.why, w.height_m, y, rider.crashes.size(), "PASS" if good else "FAIL"])
	await _free(rider)
	for b in site:
		b.queue_free()
	await physics_frame
	return good


## Two walls 3 m apart (1.5 m for a snowskate, whose little carve leaves less air to cross in): a tap of
## the jump on the first kicks off it, and the second is ridden too.
func _wall_transfer(world: Node3D) -> bool:
	var site := _wall_site(world, 10.0)
	var far := _flat(world, Vector3(300.0, 10.0, 4.0), 1)
	far.position = Vector3(0.0, 10.0, 0.5 if _profile.deck_free else 2.0)  # its face at z = -1.5, or 0
	var rider: CharacterBody3D = await _run_at_wall(world, 13.0, 25.0, true, 1.0)
	await _until(func(): return rider.wall_riding, 1.0)
	for i in 6:
		await physics_frame
	rider.jump = true
	for i in 12:
		await physics_frame
	rider.jump = false
	await _until(func(): return rider.wall_rides.size() >= 2 or (rider.on_snow and not rider.wall_riding), 3.0)
	await _until(func(): return rider.on_snow, 4.0)
	var whys: Array = rider.wall_rides.map(func(w): return w.why)
	var good: bool = rider.wall_rides.size() == 2 and whys[0] == "kick" and whys[1] == "floor" and rider.crashes.is_empty()
	print("kick off one wall onto another: %d rides %s, %s  -> %s" % [rider.wall_rides.size(), str(whys),
			rider.landings[-1].result if not rider.landings.is_empty() else "no landing", "PASS" if good else "FAIL"])
	await _free(rider)
	far.queue_free()
	for b in site:
		b.queue_free()
	await physics_frame
	return good


## A 30° bank running into the wall, from the reference list's bank to wall: the rise it brings is
## kept, so at the same speed the rider goes as high as predicted, and higher than off the flat.
func _wall_bank(world: Node3D) -> bool:
	var site := _wall_site(world, 12.0)
	var slope := deg_to_rad(30.0)
	var bank := _flat(world, Vector3(300.0, 1.0, 12.0), 1)
	bank.rotation.x = slope  # rises towards -z, from y = 0 at z = 1 to the wall's foot
	bank.position.z = 1.0
	var n := Vector3(0.0, cos(slope), sin(slope))
	var dir := Vector3(cos(deg_to_rad(25.0)), 0.0, -sin(deg_to_rad(25.0)))
	var rider: CharacterBody3D = await _clear_rider(world)
	rider.place(Vector3(-100.0, tan(slope) * 1.0 + 0.05, 0.0), dir)
	for i in 5:
		await physics_frame
	rider.velocity = (dir - n * dir.dot(n)).normalized() * 14.0
	rider.wall_ride = true
	var met: Dictionary = await _meet_wall(rider)
	await _until(func(): return not rider.wall_rides.is_empty(), 3.0)
	var p := _predict_wall_ride(met.v)
	var flat := _predict_wall_ride(Vector3(met.v.x, 0.0, met.v.z))
	var h: float = rider.wall_rides[0].height_m if not rider.wall_rides.is_empty() else 0.0
	var good: bool = absf(h - p.height) / p.height < 0.05 and h > flat.height * 1.2
	print("a 30° bank into the wall at 14 m/s: %.2f m up it (predicted %.2f; %.2f with no rise)  -> %s"
			% [h, p.height, flat.height, "PASS" if good else "FAIL"])
	await _free(rider)
	bank.queue_free()
	for b in site:
		b.queue_free()
	await physics_frame
	return good


## Going down a 15° street beside a wall at 15 m/s, 10° towards it: the rider goes on falling on the
## wall, slower than the street falls, and comes back to the street soft. It must not turn the fall
## round into a rise.
func _wall_downhill(world: Node3D) -> bool:
	var slope := deg_to_rad(15.0)
	var street := _flat(world, Vector3(400.0, 1.0, 100.0), 1)
	street.rotation.z = -slope  # falls towards +x
	var wall := _flat(world, Vector3(420.0, 400.0, 4.0), 1)
	wall.position = Vector3(0.0, 200.0, -5.0)
	var rider: CharacterBody3D = await _clear_rider(world)
	var a := deg_to_rad(10.0)
	var dir := Vector3(cos(a), 0.0, -sin(a))
	var n := Vector3(sin(slope), cos(slope), 0.0)
	var down := (dir - n * dir.dot(n)).normalized()
	rider.place(Vector3(-50.0, 50.0 * tan(slope) + 0.05, 0.5), dir)
	for i in 5:
		await physics_frame
	rider.velocity = down * 15.0
	rider.wall_ride = true
	var met: Dictionary = await _meet_wall(rider)
	var on_wall: Vector3 = rider.velocity
	var p: float = met.v.y + sqrt(_profile.carve) * -met.v.z
	await _until(func(): return rider.on_snow and not rider.wall_riding, 3.0)
	var result: String = rider.landings[-1].result if not rider.landings.is_empty() else "no landing"
	var good: bool = met.v.y < 0.0 and on_wall.y < 0.0 and absf(on_wall.y - p) < 0.3 and result == "clean" and rider.crashes.is_empty()
	print("down a 15° street at 15 m/s, 10° towards a wall: %.2f m/s up as it met it, %.2f on it (predicted %.2f), %s  -> %s"
			% [met.v.y, on_wall.y, p, result, "PASS" if good else "FAIL"])
	await _free(rider)
	street.queue_free()
	wall.queue_free()
	await physics_frame
	return good


## Rising at about what it takes to reach the top of a 3 m wall, on each 0.1 m/s: one ride and no crash,
## however it comes down. Caught on the wall's edge, as at 7 m/s, it stumbles, loses the speed that costs
## and stays up; with enough rise, at 7.5 m/s, it lands clean on the top. Flipped past LAND_TOL_DEG on
## the way over, it crashes on the same edge.
func _wall_edge(world: Node3D) -> bool:
	var ok := true
	var site := _wall_site(world, 3.0)
	var stumbles := 0
	for i in 16:
		var rise := 6.0 + i * 0.1
		var rider: CharacterBody3D = await _edge_rider(world, rise)
		var before := 0.0  # the speed in the frame before it came down
		for f in 240:
			if not rider.landings.is_empty():
				break
			before = rider.velocity.length()
			await physics_frame
		var first: Dictionary = rider.landings[0] if not rider.landings.is_empty() else {"result": "none", "speed": 0.0}
		var y: float = rider.global_position.y
		for f in 120:  # off the edge, the way down is a landing too
			await physics_frame
		var whys: Array = rider.wall_rides.map(func(w): return w.why)
		var good: bool = whys.size() == 1 and rider.crashes.is_empty()
		if first.result == "stumble":
			stumbles += 1
			good = good and whys[0] == "top" and first.why == "edge" and first.speed <= before * Rider.STUMBLE_KEEP + 0.1
		if is_equal_approx(rise, 7.0):
			good = good and first.result == "stumble"
		if is_equal_approx(rise, 7.5):
			good = good and first.result == "clean" and absf(y - 3.0) < 0.1
		print("rising %.1f m/s at a 3 m wall: rides %s, first down %s at %.2f m up, %.1f m/s to %.1f; then %.2f m up at %.1f m/s, %d landings, %d crashes  -> %s"
				% [rise, str(whys), first.result, y, before, first.speed, rider.global_position.y, rider.velocity.length(),
				rider.landings.size(), rider.crashes.size(), "PASS" if good else "FAIL"])
		ok = ok and good
		await _free(rider)
	var flipped: CharacterBody3D = await _edge_rider(world, 7.0)
	await _until(func(): return not flipped.wall_rides.is_empty(), 4.0)
	flipped._air_pitch = deg_to_rad(90.0)
	await _until(func(): return flipped.on_snow, 4.0)
	var down: bool = flipped.crashes.size() == 1 and flipped.crashes[0].why == "tilted"
	print("flipped over the same edge: %d crashes  -> %s" % [flipped.crashes.size(), "PASS" if down else "FAIL"])
	ok = ok and down
	await _free(flipped)
	if _profile.deck_free:  # on a pad, the button that holds the wall is also the shove-it
		var held: CharacterBody3D = await _edge_rider(world, 7.0)
		await _until(func(): return held.wall_riding, 2.0)
		held.deck_shove = 1
		await _until(func(): return not held.landings.is_empty(), 4.0)
		var l: Dictionary = held.landings[0] if not held.landings.is_empty() else {"result": "none", "tricks": []}
		var calm: bool = l.result == "stumble" and l.tricks.is_empty() and held.crashes.is_empty()
		print("the same edge with the shove-it held from the wall: %s %s  -> %s" % [l.result, str(l.tricks), "PASS" if calm else "FAIL"])
		ok = ok and calm
		await _free(held)
	for b in site:
		b.queue_free()
	await physics_frame
	return ok


## Where the two meet. Off a rail's end straight onto a wall, the drop back down is judged like any
## other. Over the top of a `wall` spot, which is a ledge too, the rider keeps the speed it rises with
## rather than locking onto the coping on the way up.
func _wall_and_grind(world: Node3D) -> bool:
	var site := _wall_site(world, 8.0)
	var way := Vector3(cos(deg_to_rad(25.0)), 0.0, -sin(deg_to_rad(25.0)))
	var end := Vector3(0.0, Spots.RAIL_H, -3.0 + 0.34)
	var bar := _spot(world, "rail", end - way * 20.0, end, Spots.RAIL_H)
	var rider: CharacterBody3D = await _send(world, end - way * 5.0 + Vector3.UP * 0.2, way * 10.0)
	rider.wall_ride = true
	await _until(func(): return rider.wall_riding, 3.0)
	await _until(func(): return rider.on_snow, 3.0)
	var efh: float = rider.landings[-1].efh if not rider.landings.is_empty() else 0.0
	var ok: bool = rider.grinds.size() == 1 and rider.wall_rides.size() == 1 and efh > 0.5
	print("off a rail's end onto a wall: %d grinds, %d rides, down at %.2f m EFH  -> %s"
			% [rider.grinds.size(), rider.wall_rides.size(), efh, "PASS" if ok else "FAIL"])
	await _free(rider)
	bar.queue_free()
	for b in site:
		b.queue_free()
	await physics_frame

	var floor := _flat(world, Vector3(400.0, 1.0, 100.0), 1)
	var top := Vector3(0.0, 3.0, -3.0 - Spots.LEDGE_W * 0.5)
	var wall := _spot(world, "wall", top + Vector3.LEFT * 150.0, top + Vector3.RIGHT * 150.0, 3.0)
	wall.add_to_group("ledge")
	rider = await _edge_rider(world, 7.5)
	var peak := 0.0
	for f in 200:
		if not rider.landings.is_empty():
			break
		peak = maxf(peak, rider.global_position.y)
		await physics_frame
	var first: Dictionary = rider.landings[0] if not rider.landings.is_empty() else {"result": "none", "efh": 0.0}
	var up: bool = peak > 3.05 and first.efh > 0.01 and rider.crashes.is_empty()
	print("rising 7.5 m/s over a 3 m wall spot: to %.2f m, grinding %s, down %s at %.2f m EFH  -> %s"
			% [peak, rider.grinding, first.result, first.efh, "PASS" if up else "FAIL"])
	await _free(rider)
	wall.queue_free()
	floor.queue_free()
	await physics_frame
	return ok and up


func _edge_rider(world: Node3D, rise: float) -> CharacterBody3D:
	var rider: CharacterBody3D = await _clear_rider(world)
	var flat := Vector3(11.0, 0.0, -1.6)
	rider.place(Vector3(-100.0, 0.5, -2.6), flat)
	rider.move_and_slide()
	rider.velocity = flat + Vector3.UP * rise
	rider.wall_ride = true
	return rider
## Off the same 30° slope as _tricks, with a flick at once, or late: when the rider comes down towards
## the snow at 4 m/s, about 0.12 s before it lands at 5 m/s, which is too short for the deck to come round.
func _deck_tricks(world: Node3D) -> bool:
	var slope := deg_to_rad(30.0)
	var body := _flat(world, Vector3(40.0, 1.0, 600.0), 1)
	body.rotation.x = -slope
	var n := Vector3(0.0, cos(slope), -sin(slope))
	var down := Vector3(0.0, -sin(slope), -cos(slope))
	var ok := true
	# name, deck_flip, deck_shove, late, result, trick, roll and yaw (°) when caught
	for c in [["kickflip", 1, 0, false, "clean", "Kickflip", 360.0, 0.0], ["heelflip", -1, 0, false, "clean", "Heelflip", -360.0, 0.0],
			["pop shove-it", 0, 1, false, "clean", "Pop shove-it", 0.0, 180.0], ["360 flip", 1, 2, false, "clean", "360 flip", 360.0, 360.0],
			["late kickflip", 1, 0, true, "crash", "", 0.0, 0.0], ["late shove-it", 0, 1, true, "crash", "", 0.0, 0.0]]:
		var rider: CharacterBody3D = await _clear_rider(world)
		rider.place(n * 0.1, Vector3.FORWARD)
		rider.velocity = down * 10.0 + n * 5.0
		var heading: Vector3 = rider.heading
		var t := 0.0
		while rider.landings.is_empty() and t < 3.0:
			var now: bool = rider.velocity.dot(n) < -4.0 if c[3] else t > 0.05
			rider.deck_flip = c[1] if now else 0
			rider.deck_shove = c[2] if now else 0
			await physics_frame
			t += 1.0 / Engine.physics_ticks_per_second
		var l: Dictionary = rider.landings[0] if not rider.landings.is_empty() else {"result": "none", "why": "",
				"efh": 0.0, "tricks": [], "deck_roll_deg": 0.0, "deck_yaw_deg": 0.0, "deck_off_deg": 0.0, "spin_deg": 0.0}
		var good: bool = l.result == c[4] and rider.heading.dot(heading) > 0.999 and absf(l.spin_deg) < 0.01
		if c[4] == "clean":
			good = good and c[5] in l.tricks and absf(l.deck_roll_deg - c[6]) < 1.0 and absf(l.deck_yaw_deg - c[7]) < 1.0
		else:  # a bail: off the deck, no trick named for it, down and up again
			good = good and l.why == "deck" and l.deck_off_deg > Rider.CATCH_TOL_DEG and l.tricks.is_empty() \
					and rider.fallen and await _until(func(): return not rider.fallen, 6.0)
		print("deck %-13s EFH %.2f m, deck %4.0f° round its long axis, %4.0f° under the feet, %3.0f° off when it landed, rider's spin %.0f°: %s %s  -> %s"
				% [c[0], l.efh, l.deck_roll_deg, l.deck_yaw_deg, l.deck_off_deg, l.spin_deg, l.result, l.tricks, "PASS" if good else "FAIL"])
		ok = ok and good
		rider.queue_free()
		await physics_frame
	body.queue_free()
	await physics_frame
	return ok


## The jump tapped on the flat is an ollie, with the air for one kickflip: named so, and caught.
func _ollie_flip(world: Node3D) -> bool:
	var body := _flat(world, Vector3(100.0, 1.0, 200.0), 1)
	var ok := true
	for c in [[0, "Ollie"], [1, "Kickflip"]]:
		var rider: CharacterBody3D = await _clear_rider(world)
		rider.place(Vector3(0.0, 0.05, 60.0), Vector3.FORWARD)
		rider.velocity = Vector3.FORWARD * 6.0
		await _until(func(): return rider.on_snow, 1.0)
		rider.jump = true
		await physics_frame
		rider.jump = false
		var flew := await _until(func(): return not rider.on_snow, 0.5)
		rider.deck_flip = c[0]
		await _until(func(): return not rider.landings.is_empty(), 2.0)
		var l: Dictionary = rider.landings[0] if not rider.landings.is_empty() else {"result": "none", "air_s": 0.0, "tricks": []}
		var good: bool = flew and l.result == "clean" and l.tricks == [c[1]]
		print("tapped jump, %.2f s of air: %s %s  -> %s" % [l.air_s, l.result, l.tricks, "PASS" if good else "FAIL"])
		ok = ok and good
		rider.queue_free()
		await physics_frame
	body.queue_free()
	await physics_frame
	return ok


## On the flat from 10 m/s for 2 s: a manual held that long counts and costs speed against coasting,
## on the nose with tuck, and one let go early doesn't count. Held into a wall it ends at the crash,
## and held down to MANUAL_V with the push on it ends once rather than chattering against the push.
func _manual(world: Node3D) -> bool:
	var body := _flat(world, Vector3(100.0, 1.0, 200.0), 1)
	var ok := true
	var coast := 0.0
	for c in [["coast", false, false, 2.0], ["manual", true, false, 2.0], ["nose manual", true, true, 2.0], ["short", true, false, 0.2]]:
		var rider: CharacterBody3D = await _clear_rider(world)
		rider.place(Vector3(0.0, 0.05, 80.0), Vector3.FORWARD)
		rider.velocity = Vector3.FORWARD * 10.0
		await _until(func(): return rider.on_snow, 1.0)
		rider.velocity = Vector3.FORWARD * 10.0
		rider.grab = c[1]
		rider.tuck = c[2]
		for i in int(c[3] * Engine.physics_ticks_per_second):
			await physics_frame
		rider.grab = false
		rider.tuck = false
		var v: float = rider.velocity.length()
		await physics_frame
		var good := true
		if c[0] == "coast":
			coast = v
			good = rider.manuals.is_empty()
		elif c[0] == "short":
			good = rider.manuals.is_empty()
		else:
			var want: String = "Nose manual" if c[2] else "Manual"
			good = rider.manuals.size() == 1 and rider.manuals[0].name == want and absf(rider.manuals[0].s - c[3]) < 0.1 and v < coast - 0.5
		print("%-12s %.1f s: %.2f m/s after (coasting %.2f), counted %d  -> %s" % [c[0], c[3], v, coast, rider.manuals.size(), "PASS" if good else "FAIL"])
		ok = ok and good
		rider.queue_free()
		await physics_frame
	var slow: CharacterBody3D = await _clear_rider(world)
	slow.place(Vector3(0.0, 0.05, 80.0), Vector3.FORWARD)
	await _until(func(): return slow.on_snow, 1.0)
	slow.velocity = Vector3.FORWARD * 4.0
	slow.grab = true
	slow.tuck = true
	for i in 8 * Engine.physics_ticks_per_second:
		await physics_frame
	var once: bool = slow.manuals.size() == 1 and not slow._manual
	print("manual held down to %.1f m/s for 8 s with the push on: counted %d  -> %s" % [Rider.MANUAL_V, slow.manuals.size(), "PASS" if once else "FAIL"])
	ok = ok and once
	slow.queue_free()
	await physics_frame
	var wall := _flat(world, Vector3(20.0, 6.0, 1.0), 1)
	wall.position = Vector3(0.0, 6.0, 40.0)
	var into: CharacterBody3D = await _clear_rider(world)
	into.place(Vector3(0.0, 0.05, 60.0), Vector3.FORWARD)
	await _until(func(): return into.on_snow, 1.0)
	into.velocity = Vector3.FORWARD * 15.0
	into.grab = true
	await _until(func(): return into.fallen, 3.0)
	var ended: bool = into.fallen and not into._manual and into.manuals.size() == 1 and into.manuals[0].lost and into.air_tricks().is_empty()
	print("manual into a wall at 15 m/s: fallen %s, manual over and counted lost  -> %s" % [into.fallen, "PASS" if ended else "FAIL"])
	ok = ok and ended
	into.queue_free()
	wall.queue_free()
	await physics_frame
	body.queue_free()
	await physics_frame
	return ok


## A new rider down on the snow at pos, the plank along facing.
func _standing(world: Node3D, pos: Vector3, facing: Vector3) -> CharacterBody3D:
	var rider: CharacterBody3D = await _clear_rider(world)
	rider.place(pos, facing)
	for i in 30:
		await physics_frame
	return rider


## The rider's speed and place each frame for s seconds, while it may change over: the most the speed
## rose in a frame, the furthest the rider moved in one, when the profile changed, and the speed either
## side of that.
func _watch(rider: CharacterBody3D, s: float) -> Dictionary:
	var dt := 1.0 / Engine.physics_ticks_per_second
	var from: Resource = rider.profile
	var last := rider.velocity.length()
	var pos := rider.global_position
	var out := {"rise": 0.0, "step": 0.0, "at": -1.0, "before": 0.0, "after": 0.0}
	var t := 0.0
	while t < s:
		await physics_frame
		t += dt
		var v := rider.velocity.length()
		out.rise = maxf(out.rise, v - last)
		out.step = maxf(out.step, rider.global_position.distance_to(pos))
		if out.at < 0.0 and rider.profile != from:
			out.at = t
			out.before = last
			out.after = v
		last = v
		pos = rider.global_position
	return out


## See the head of this file. _profile is the riding plank.
func _touring(world: Node3D) -> bool:
	var ok := true
	var skins: Resource = load(_profile.skins_path)
	var tps := Engine.physics_ticks_per_second
	var dt := 1.0 / tps
	var slope := deg_to_rad(20.0)
	# Munter's sum for a climb of 100 m up this plane, worked here apart from the profile: hours for
	# the km of level ground and the 100 m of height, at his rate.
	var hours: float = (100.0 / tan(slope) / 1000.0 + 100.0 / 100.0) / 4.0
	var gain_ref := 100.0 / hours
	for kind in ["box", "heightmap"]:
		var body := _plane(world, kind, 20.0)
		var rider: CharacterBody3D = await _standing(world, Vector3(0.0, 0.05, 0.0), Vector3.BACK)
		var on: bool = rider.put_on_skins()
		for i in 2 * tps:  # the nap stops what it slid back while it was still riding
			await physics_frame
		var p0 := rider.global_position
		for i in 5 * tps:
			await physics_frame
		var slid := rider.global_position.distance_to(p0)
		rider.tuck = true
		for i in 2 * tps:  # into its stride
			await physics_frame
		var a := rider.global_position
		for i in 30 * tps:
			await physics_frame
		var b := rider.global_position
		var gain := (b.y - a.y) / 30.0 * 3600.0
		var pace := b.distance_to(a) / 30.0
		var good: bool = on and slid < 0.01 and absf(gain - gain_ref) / gain_ref < 0.05 and absf(pace - skins.skin_pace(sin(slope))) / pace < 0.05
		print("%-9s up 20°: stood %.3f m in 5 s; %.0f m/h up against Munter's %.0f, %.3f m/s along it  -> %s"
				% [kind, slid, gain, gain_ref, pace, "PASS" if good else "FAIL"])
		ok = ok and good
		# From that walk, the change-over back to riding, with W held all through it as the keys hold it.
		rider.driver = HoldTuck.new()
		var left: bool = rider.change_over()
		var watch: Dictionary = await _watch(rider, skins.change_s + 0.5)
		var across := rad_to_deg(asin(absf(rider.heading.z)))
		var stood_at := rider.global_position
		for i in 2 * tps:
			await physics_frame
		var stood := rider.global_position.distance_to(stood_at)
		rider.driver = null
		rider.tuck = false
		good = left and rider.profile == _profile and watch.rise < 1e-3 and absf(watch.after - watch.before) < 0.01 \
				and absf(watch.at - skins.change_s) <= 2.0 * dt and watch.step < pace * dt * 1.5 and across < 1.0 and stood < 0.01
		print("%-9s change-over at %.1f s: speed %.3f then %.3f m/s, rose %.4f at most, %.4f m in a frame at most; %.1f° off across, slid %.3f m in 2 s  -> %s"
				% [kind, watch.at, watch.before, watch.after, watch.rise, watch.step, across, stood, "PASS" if good else "FAIL"])
		ok = ok and good
		# And off down the fall line, from a stand: gravity builds the speed, with nothing sudden.
		var most := 0.0
		var last := rider.velocity.length()
		for i in 6 * tps:
			rider.steer = clampf(-rider.heading.signed_angle_to(Vector3.FORWARD, Vector3.UP) * 3.0, -1.0, 1.0)
			await physics_frame
			most = maxf(most, rider.velocity.length() - last)
			last = rider.velocity.length()
		good = last > 5.0 and most < Rider.G * dt
		print("%-9s rides off: %.1f m/s after 6 s, rising at most %.3f m/s a frame (g dt %.3f)  -> %s" % [kind, last, most, Rider.G * dt, "PASS" if good else "FAIL"])
		ok = ok and good
		rider.queue_free()
		body.queue_free()
		await physics_frame
	ok = await _touring_flat(world, skins) and ok
	ok = await _touring_steep(world) and ok
	ok = await _touring_bumps(world) and ok
	ok = await _change_over_ended(world, skins) and ok
	return ok


## A profile set halfway through a change-over (task I8), onto skins and back: the change-over ends there, on the plank
## set, with none of it left (the countdown, the plank it was to end on, the plank the skins went on over, the stride,
## W held back), and nothing finishes it the change_s after. Before I8 the setter zeroed only the countdown.
func _change_over_ended(world: Node3D, skins: Resource) -> bool:
	var M: Dictionary = Rider.Mode
	var ground := _flat(world, Vector3(40.0, 1.0, 40.0), 1)
	var rider: CharacterBody3D = await _standing(world, Vector3(0.0, 0.05, 0.0), Vector3.FORWARD)
	var got := []
	for to: Resource in [_profile, skins]:
		if to == skins:
			rider.put_on_skins()
		var began: bool = rider.change_over()
		for i in Engine.physics_ticks_per_second / 2:
			await physics_frame
		var during: bool = rider.mode() == M.CHANGING
		rider.profile = to
		var left := []
		for k in ["_change_left", "_change_to", "_ride_profile", "_walk_v", "_tuck_wait"]:
			if rider.get(k):
				left.append(k)
		var mode_now: int = rider.mode()
		for i in int((skins.change_s + 0.5) * Engine.physics_ticks_per_second):
			await physics_frame
		got.append([to.name, began and during, left, M.keys()[mode_now], rider.profile == to and rider.mode() == mode_now])
	var good: bool = got.all(func(g): return g[1] and g[2].is_empty() and g[4]) and got[0][3] == "SNOW" and got[1][3] == "SKINS"
	print("a profile set mid change-over [plank set, changing over then, fields left, mode after, kept]: %s  -> %s" % [got, "PASS" if good else "FAIL"])
	await _free(rider)
	ground.queue_free()
	await physics_frame
	return good


## Up ground like the real thing: 2 m cells of a 20° heightmap, each corner off by up to 0.1 m, so that
## every few decimetres there is a crease between cells pitched 15–25°. A plane has no crease, and a walk
## that holds its pace on one slows at these or, on real ground (test_ride_mode.gd), stands vibrating. The
## pace goes by each cell's pitch: 0.22 m/s up a 25° one, so no second should go under 0.2 m.
func _touring_bumps(world: Node3D) -> bool:
	var tps := Engine.physics_ticks_per_second
	var slope := deg_to_rad(20.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var hm := HeightMapShape3D.new()
	hm.map_width = 21
	hm.map_depth = 301
	var data := PackedFloat32Array()
	for j in hm.map_depth:
		for i in hm.map_width:
			data.append(-(150 - j) * 2.0 * tan(slope) + rng.randf_range(-0.1, 0.1))
	hm.map_data = data
	var cs := CollisionShape3D.new()
	cs.shape = hm
	cs.scale = Vector3(2.0, 1.0, 2.0)
	var body := StaticBody3D.new()
	body.add_child(cs)
	world.add_child(body)
	var rider: CharacterBody3D = await _standing(world, Vector3(0.0, 0.05, 0.0), Vector3.BACK)
	rider.put_on_skins()
	for i in 2 * tps:
		await physics_frame
	rider.driver = HoldTuck.new()
	var y0 := rider.global_position.y
	var worst := INF
	var at := rider.global_position
	for s in 60:
		for i in tps:
			await physics_frame
		worst = minf(worst, rider.global_position.distance_to(at))
		at = rider.global_position
	var gain: float = (rider.global_position.y - y0) * 60.0
	var good: bool = gain > 280.0 and gain < 350.0 and worst > 0.2 and rider.crashes.is_empty()
	print("over 20° ground's creases, 60 s: %.0f m/h up, at least %.2f m in any second  -> %s" % [gain, worst, "PASS" if good else "FAIL"])
	rider.queue_free()
	body.queue_free()
	await physics_frame
	return good


## On the level: Munter's rate itself, a change-over from a slow ride, what stops one, and place().
func _touring_flat(world: Node3D, skins: Resource) -> bool:
	var tps := Engine.physics_ticks_per_second
	var body := _flat(world, Vector3(400.0, 1.0, 400.0), 1)
	var rider: CharacterBody3D = await _standing(world, Vector3(0.0, 0.05, 0.0), Vector3.FORWARD)
	rider.velocity = rider.heading * 1.5
	await physics_frame
	var started: bool = rider.change_over()
	var watch: Dictionary = await _watch(rider, skins.change_s + 0.5)
	var good: bool = started and rider.on_skins() and watch.rise < 1e-3 and absf(watch.after - watch.before) < 0.01 \
			and absf(watch.at - skins.change_s) <= 2.0 / tps
	print("from 1.5 m/s on the level to skins at %.1f s: rose %.4f m/s at most, %.3f then %.3f m/s  -> %s"
			% [watch.at, watch.rise, watch.before, watch.after, "PASS" if good else "FAIL"])
	var ok := good
	rider.tuck = true
	for i in 3 * tps:
		await physics_frame
	var a := rider.global_position
	for i in 10 * tps:
		await physics_frame
	var pace := rider.global_position.distance_to(a) / 10.0
	var walking := absf(pace - 4.0 / 3.6) / (4.0 / 3.6) < 0.05
	print("on skins on the level: %.2f m/s against 4 km/h's %.2f  -> %s" % [pace, 4.0 / 3.6, "PASS" if walking else "FAIL"])
	ok = ok and walking
	rider.tuck = false
	rider.place(Vector3(0.0, 0.05, 0.0), Vector3.FORWARD)
	var back: bool = rider.profile == _profile and not rider.on_skins()
	for i in 30:
		await physics_frame
	rider.velocity = rider.heading * (Rider.CHANGE_V + 1.0)
	await physics_frame
	var fast: bool = rider.change_over()
	rider.place(Vector3(0.0, 50.0, 0.0), Vector3.FORWARD)
	for i in 5:  # is_on_floor() reads the last frame's floor for the first of them
		await physics_frame
	var high: bool = rider.change_over()
	good = back and not fast and not high
	print("place() rides again: %s; change-over refused at %.0f m/s: %s, in the air: %s  -> %s"
			% [back, Rider.CHANGE_V + 1.0, not fast, not high, "PASS" if good else "FAIL"])
	rider.queue_free()
	body.queue_free()
	await physics_frame
	return ok and good


## At a 0.2 m curb on the level and across a 20° street, at a walk that stops short of one without its
## own reach; and up a 35° plane, past what the nap holds.
func _touring_steep(world: Node3D) -> bool:
	var tps := Engine.physics_ticks_per_second
	var good := true
	for deg in [0.0, 20.0]:
		var ground := _plane(world, "box", deg)
		var curb := _flat(world, Vector3(40.0, 2.0, 6.0), 1)
		curb.position = Vector3(0.0, 2.0 * tan(deg_to_rad(deg)) + 0.2, 5.0)
		var walker: CharacterBody3D = await _standing(world, Vector3(0.0, 0.05, 0.0), Vector3.BACK)
		walker.put_on_skins()
		walker.tuck = true
		for i in 30 * tps:
			await physics_frame
		var along: float = walker.global_position.z
		print("up a 0.2 m curb on %.0f°: %.1f m along after 30 s  -> %s" % [deg, along, "PASS" if along > 3.0 else "FAIL"])
		good = good and along > 3.0
		walker.queue_free()
		ground.queue_free()
		curb.queue_free()
		await physics_frame
	var plane := _plane(world, "box", 35.0)
	var rider: CharacterBody3D = await _standing(world, Vector3(0.0, 0.05, 0.0), Vector3.BACK)
	rider.put_on_skins()
	rider.tuck = true
	var y0 := rider.global_position.y
	for i in 5 * tps:
		await physics_frame
	var fell := y0 - rider.global_position.y
	var slips: bool = fell > 1.0
	print("walking at a 35° plane: the nap lets go, %.1f m down in 5 s  -> %s" % [fell, "PASS" if slips else "FAIL"])
	rider.queue_free()
	await physics_frame
	# The same slope on a traverse, 45° off the fall line, is a plank pitched 24°: what a skin track does.
	rider = await _standing(world, Vector3(0.0, 0.05, 0.0), Vector3(1.0, 0.0, 1.0))
	rider.put_on_skins()
	for i in 2 * tps:
		await physics_frame
	var y1 := rider.global_position.y
	rider.tuck = true
	for i in 10 * tps:
		await physics_frame
	var climbed := rider.global_position.y - y1
	var traverses: bool = climbed > 0.5
	print("and on a traverse 45° off its fall line: %.2f m up in 10 s  -> %s" % [climbed, "PASS" if traverses else "FAIL"])
	slips = slips and traverses
	rider.queue_free()
	plane.queue_free()
	await physics_frame
	return good and slips


## A solid board and a deck have no halves to walk on.
func _no_skins(world: Node3D) -> bool:
	var body := _flat(world, Vector3(40.0, 1.0, 40.0), 1)
	var ok := true
	for path in ["res://riders/snowboard.tres", "res://riders/snowskate.tres"]:
		_profile = load(path)
		var rider: CharacterBody3D = await _standing(world, Vector3(0.0, 0.05, 0.0), Vector3.FORWARD)
		var refused: bool = not rider.can_tour() and not rider.change_over() and not rider.put_on_skins() and rider.profile == _profile
		print("%s: no skins  -> %s" % [_profile.name, "PASS" if refused else "FAIL"])
		ok = ok and refused
		rider.queue_free()
		await physics_frame
	body.queue_free()
	await physics_frame
	return ok


## The gate rides the board, not the splitboard, so every number that moves a ride has to be the same.
func _splitboard_is_the_board() -> bool:
	var board: Resource = load("res://riders/snowboard.tres")
	var split: Resource = load("res://riders/splitboard.tres")
	var differ := []
	for p in board.get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and not p.name in ["kind", "name", "skins_path", "plank_color", "jacket_color", "plank_size"] \
				and board.get(p.name) != split.get(p.name):
			differ.append(p.name)
	print("the splitboard rides on the board's numbers: differs in %s  -> %s" % [differ, "PASS" if differ.is_empty() else "FAIL"])
	return differ.is_empty()


func _webs(world: Node3D) -> bool:
	var ok := true
	ok = await _web_pendulum(world, 60.0) and ok
	ok = await _web_pendulum(world, 90.0) and ok
	ok = await _web_far_side(world) and ok
	ok = await _web_drag(world) and ok
	ok = await _web_no_steering(world) and ok
	ok = await _web_shots(world) and ok
	ok = await _web_tow(world) and ok
	ok = await _web_tow_to_wall(world) and ok
	ok = await _web_tow_across(world) and ok
	ok = await _web_miss(world) and ok
	ok = await _web_release(world, "bottom") and ok
	ok = await _web_release(world, "high") and ok
	ok = await _web_lift(world) and ok
	ok = await _web_ends(world) and ok
	ok = await _web_key(world) and ok
	return ok


## A rider in open air with its hand deg off under an anchor at y 100, along +x from it, on a rope of
## rope_m, heading -x (the way the swing starts). Drag off unless with_drag.
func _on_rope(world: Node3D, deg: float, rope_m: float, with_drag: bool, anchor := Vector3(0.0, 100.0, 0.0)) -> CharacterBody3D:
	var rider: CharacterBody3D = await _clear_rider(world)
	if not with_drag:
		var bare: Resource = _profile.duplicate()
		bare.cda_up = 0.0
		bare.cda_tuck = 0.0
		rider.profile = bare
	var a := deg_to_rad(deg)
	var hand := anchor + Vector3(sin(a), -cos(a), 0.0) * rope_m
	rider.place(hand - Vector3.UP * Web.HAND, Vector3.LEFT)
	rider.rope = Web.new(anchor, rope_m)
	rider.web = true
	return rider


## How fast it goes along the rope: + towards the anchor.
func _along_rope(rider: CharacterBody3D) -> float:
	var hand: Vector3 = rider.global_position + Vector3.UP * Web.HAND
	return rider.velocity.dot((rider.rope.anchor - hand).normalized())


## Down to the bottom from deg off: v = sqrt(2 g h), the rope at right angles to the motion all the way
## (½v² = g h: the tension does no work, OpenStax University Physics 1, 15.4), and a release there.
func _web_pendulum(world: Node3D, deg: float) -> bool:
	var rider := await _on_rope(world, deg, 20.0, false)
	var top: float = rider.global_position.y
	var along := 0.0
	var frames := 0
	while frames < 600 and (frames < 3 or rider.velocity.y < 0.0):
		await physics_frame
		frames += 1
		if rider.rope.taut:
			along = maxf(along, absf(_along_rope(rider)))
	var drop: float = top - rider.global_position.y
	var v: float = rider.velocity.length()
	var want := sqrt(2.0 * Rider.G * drop)
	rider.web = false
	await physics_frame
	await physics_frame
	var after: float = rider.velocity.length()
	var good: bool = absf(v - want) / want < 0.02 and along < 0.01 and frames < 600 and rider.rope == null and absf(after - v) < 0.1
	print("web 20 m from %.0f° off: %.2f m/s at the bottom after %.2f m (drop's %.2f, %.2f%% off), at most %.5f m/s along the rope; let go: %.2f m/s  -> %s"
			% [deg, v, drop, want, absf(v - want) / want * 100.0, along, after, "PASS" if good else "FAIL"])
	await _free(rider)
	return good


## On up the far side, back to the height it fell from.
func _web_far_side(world: Node3D) -> bool:
	var rider := await _on_rope(world, 60.0, 20.0, false)
	var top: float = rider.global_position.y
	var high := -INF
	var rising := false
	for i in 600:
		await physics_frame
		rising = rising or rider.velocity.y > 0.0
		high = maxf(high, rider.global_position.y)
		if rising and rider.velocity.y <= 0.0:
			break
	var drop := 10.0  # 20 m rope from 60° off
	var good: bool = rising and absf(top - high) / drop < 0.02
	print("web, the far side: back to %.3f m under where it fell from, of a %.0f m drop  -> %s" % [top - high, drop, "PASS" if good else "FAIL"])
	await _free(rider)
	return good


## With the rider's own drag (rider.gd's _drag), against the same swing integrated here by the angle:
## L θ'' = -g sin θ - k (L θ')|L θ'|, k = ½ρ CdA / m.
func _web_drag(world: Node3D) -> bool:
	var rider := await _on_rope(world, 90.0, 20.0, true)
	var k: float = 0.5 * Rider.RHO * _profile.cda_up / Rider.MASS
	var theta := PI / 2.0
	var w := 0.0
	var h := 1.0 / 6000.0
	var frames := 0
	while frames < 600 and (frames < 3 or rider.velocity.y < 0.0):
		await physics_frame
		frames += 1
	var v: float = rider.velocity.length()
	rider.web = false
	while theta > 0.0:
		w += (-Rider.G / 20.0 * sin(theta) - k * 20.0 * w * absf(w)) * h
		theta += w * h
	var want := absf(w) * 20.0
	var dry := sqrt(2.0 * Rider.G * 20.0)
	var good := absf(v - want) / want < 0.01 and want < dry
	print("web with drag (CdA %.2f m²): %.2f m/s at the bottom, %.2f integrated, %.2f without drag  -> %s" % [_profile.cda_up, v, want, dry, "PASS" if good else "FAIL"])
	await _free(rider)
	return good


## Steering on the rope changes nothing: the same swing, to the bit, with the skis going its way.
func _web_no_steering(world: Node3D) -> bool:
	var ends := []
	for steer in [0.0, 1.0]:
		var rider := await _on_rope(world, 60.0, 20.0, false)
		for i in 120:
			rider.steer = steer
			await physics_frame
		ends.append([rider.global_position, rider.velocity, rider.heading])
		await _free(rider)
	var good: bool = ends[0] == ends[1] and ends[1][2].dot(Vector3.LEFT) > 0.99
	print("web, steering hard on the rope: same swing %s, skis off the way %.1f°  -> %s" % [ends[0] == ends[1], rad_to_deg(acos(minf(ends[1][2].dot(Vector3.LEFT), 1.0))), "PASS" if good else "FAIL"])
	return good


## A wall on layer 1, its top at `top`, its face at z = -out, standing `tall` high.
func _web_wall(world: Node3D, out: float, top: float, tall: float, wide := 60.0, x := 0.0) -> StaticBody3D:
	var wall := _flat(world, Vector3(wide, tall, 1.0), 1)
	wall.position = Vector3(x, top, -out - 0.5)
	return wall


## What a shot finds, from a stopped rider at the origin heading -z: the cone's range and height, and
## only the nearest. Each case: [name, walls as [out, top, tall, wide, x], the wall it should stick to or -1].
func _web_shots(world: Node3D) -> bool:
	var ok := true
	var floor := _flat(world, Vector3(400.0, 1.0, 400.0), 1)
	var trunk := {}
	for c in [["40 m out, 20 m up", [[40.0, 22.0, 4.0, 60.0, 0.0]], 0],
			["140 m out: past its reach", [[140.0, 90.0, 90.0, 60.0, 0.0]], -1],
			["only 8 m up, 30 m out", [[30.0, 8.0, 8.0, 60.0, 0.0]], -1],
			["25 m to the side, 30 m out", [[30.0, 40.0, 40.0, 20.0, 35.0]], -1],
			["behind it", [[-40.0, 40.0, 40.0, 60.0, 0.0]], -1],
			["a trunk's body, 30 m out", [[30.0, 40.0, 40.0, 60.0, 0.0]], -1],
			["30 m and 50 m out: the nearer", [[50.0, 45.0, 45.0, 60.0, 0.0], [30.0, 30.0, 30.0, 60.0, 0.0]], 1]]:
		var walls := []
		for w in c[1]:
			walls.append(_web_wall(world, w[0], w[1], w[2], w[3], w[4]))
		if c[0].begins_with("a trunk"):
			walls[0].collision_layer = 0
			trunk = _body_with_no_node(world, Vector3(60.0, 40.0, 1.0), Transform3D(Basis.IDENTITY, Vector3(0.0, 20.0, -30.5)))
		var rider: CharacterBody3D = await _clear_rider(world)
		rider.place(Vector3(0.0, 0.05, 0.0), Vector3.FORWARD)
		await _until(func(): return rider.on_snow, 1.0)
		await physics_frame
		rider.web = true
		await physics_frame
		await physics_frame
		var good: bool = rider.rope == null if c[2] < 0 else (rider.rope != null
				and absf(rider.rope.anchor.z + c[1][c[2]][0]) < 0.01
				and rider.rope.anchor.y - rider.global_position.y >= Web.ABOVE
				and rider.rope.anchor.distance_to(rider.global_position) <= Web.REACH + Web.HAND)
		print("web shot, %s: %s  -> %s" % [c[0], "stuck at %s" % rider.rope.anchor if rider.rope else "a miss", "PASS" if good else "FAIL"])
		ok = ok and good
		await _free(rider)
		_free_body(trunk)
		trunk = {}
		for w in walls:
			w.queue_free()
		await physics_frame
	# Up the wall from the nearest hit, no further off than the rule lets it, so the arc crosses the face higher.
	var face := _web_wall(world, 30.0, 40.0, 40.0)
	var rider: CharacterBody3D = await _clear_rider(world)
	rider.place(Vector3(0.0, 0.05, 0.0), Vector3.FORWARD)
	await _until(func(): return rider.on_snow, 1.0)
	await physics_frame
	var from: Vector3 = rider.global_position + Vector3.UP * Web.HAND
	var found: Array = Web.hits(rider, 0, Web.RAYS)
	var nearest := INF
	var nearest_y := 0.0
	for hit: Dictionary in found:
		if hit.position.distance_to(from) < nearest:
			nearest = hit.position.distance_to(from)
			nearest_y = hit.position.y
	var at: Dictionary = Web.pick(found, from)
	var higher: bool = at.position.y > nearest_y + 1.0 and at.position.distance_to(from) <= nearest + Web.HIGHER_WITHIN_M
	print("web shot, the higher of what's near: %.1f m up at %.1f m, the nearest %.1f m up at %.1f m  -> %s" % [at.position.y, at.position.distance_to(from), nearest_y, nearest, "PASS" if higher else "FAIL"])
	ok = ok and higher
	await _free(rider)
	face.queue_free()
	floor.queue_free()
	await physics_frame
	return ok


## A body on layer 1 with no StaticBody3D of its own, as Terrain3D and tree_collision.gd make theirs: the
## rider stands on it and a web's ray goes through it. {body, shape}: _free_body() frees them.
func _body_with_no_node(world: Node3D, size: Vector3, at: Transform3D) -> Dictionary:
	var shape := PhysicsServer3D.box_shape_create()
	PhysicsServer3D.shape_set_data(shape, size * 0.5)
	return {"body": _bare_body(world, shape, at), "shape": shape}


## The body alone, of a shape its caller keeps.
func _bare_body(world: Node3D, shape: RID, at: Transform3D) -> RID:
	var body := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_collision_layer(body, 1)
	PhysicsServer3D.body_set_collision_mask(body, 0)
	PhysicsServer3D.body_attach_object_instance_id(body, world.get_instance_id())
	PhysicsServer3D.body_add_shape(body, shape, at)
	PhysicsServer3D.body_set_space(body, world.get_world_3d().space)
	return body


func _free_body(b: Dictionary) -> void:
	if b.is_empty():
		return
	PhysicsServer3D.free_rid(b.body)
	PhysicsServer3D.free_rid(b.shape)


## Ground of `deg` rising towards -z, its top through the origin, as the terrain would be.
func _web_slope(world: Node3D, deg: float) -> Dictionary:
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(deg))
	return _body_with_no_node(world, Vector3(80.0, 1.0, 600.0), Transform3D(tilt, tilt * Vector3(0.0, -0.5, 0.0)))


## A web at a wall 40 m out and 20 m up from a stopped rider on a 20° slope: the climb the rope's angle
## gives, integrated here along the snow: a = TOW_A cos(the rope's angle to the snow) - g sin 20° - μ g
## cos 20° - drag, while the speed along the rope is under TOW_V. Then on to the wall, standing.
func _web_tow(world: Node3D) -> bool:
	var pitch := deg_to_rad(20.0)
	var slope := _web_slope(world, 20.0)
	var wall := _web_wall(world, 40.0, 22.0, 4.0)
	var rider: CharacterBody3D = await _clear_rider(world)
	rider.place(Vector3(0.0, 0.05, 0.0), Vector3.FORWARD)
	rider.web = true
	await _until(func(): return rider.rope != null and rider.on_snow, 1.0)
	var good: bool = rider.rope != null
	var line := "web on a 20° slope at a wall 40 m out, 20 m up: "
	if good:
		var anchor: Vector3 = rider.rope.anchor
		var snow := Vector3(0.0, sin(pitch), -cos(pitch))  # up the slope
		var n := Vector3(0.0, cos(pitch), sin(pitch))
		var p: Vector3 = rider.global_position + Vector3.UP * Web.HAND
		var v := 0.0
		var y0: float = rider.global_position.y
		var dt := 1.0 / Engine.physics_ticks_per_second
		var k: float = 0.5 * Rider.RHO * _profile.cda_up / Rider.MASS
		var rope_deg := rad_to_deg(asin((anchor - p).normalized().dot(n)))
		for i in 150:  # 2.5 s
			await physics_frame
			var u := (anchor - p).normalized()
			if v < Web.TOW_V:
				v += Web.TOW_A * (u - n * u.dot(n)).length() * dt
			v -= (Rider.G * sin(pitch) + _profile.mu_glide * Rider.G * cos(pitch) + k * v * v) * dt
			v = maxf(v, 0.0)
			p += snow * v * dt
		var rose: float = rider.global_position.y - y0
		var want: float = p.y - Web.HAND - y0
		good = rider.on_snow and not rider.fallen and absf(rose - want) / want < 0.05 and absf(rider.velocity.length() - v) / v < 0.05
		line += "rope %.1f° over the snow, %.2f m up and %.2f m/s after 2.5 s (integrated %.2f and %.2f)" % [rope_deg, rose, rider.velocity.length(), want, v]
		var reached := await _until(func(): return absf(rider.global_position.z - anchor.z) < 8.0, 12.0)
		good = good and reached and rider.crashes.is_empty() and rider.rope != null
		line += ", within 8 m of the wall %s, crashes %d" % [reached, rider.crashes.size()]
	print(line, "  -> %s" % ("PASS" if good else "FAIL"))
	await _free(rider)
	wall.queue_free()
	_free_body(slope)
	await physics_frame
	return good


## Towed across the flat right up to the face it is stuck to: as the rope steepens the speed along it falls,
## and the speed into the wall must stay under what a crash takes.
func _web_tow_to_wall(world: Node3D) -> bool:
	var floor := _flat(world, Vector3(200.0, 1.0, 200.0), 1)
	var wall := _web_wall(world, 40.0, 30.0, 30.0)
	var rider: CharacterBody3D = await _clear_rider(world)
	rider.place(Vector3(0.0, 0.05, 0.0), Vector3.FORWARD)
	await _until(func(): return rider.on_snow, 1.0)
	rider.web = true
	var fastest := 0.0
	var reached := false
	for i in 900:
		await physics_frame
		fastest = maxf(fastest, -rider.velocity.z)
		if rider.fallen or rider.global_position.z < -39.0:
			reached = true
			break
	var good: bool = reached and rider.crashes.is_empty() and fastest < Rider.WALL_CRASH_V
	print("web towed across the flat to its wall: at most %.2f m/s towards it (a crash takes %.2f), crashes %d  -> %s" % [fastest, Rider.WALL_CRASH_V, rider.crashes.size(), "PASS" if good else "FAIL"])
	await _free(rider)
	wall.queue_free()
	floor.queue_free()
	await physics_frame
	return good


## Stopped across the slope with the rope up it: the skis come round to the pull and it climbs. A
## rider's skis left across the pull would hold it there on their edges.
func _web_tow_across(world: Node3D) -> bool:
	var slope := _web_slope(world, 20.0)
	var rider: CharacterBody3D = await _clear_rider(world)
	rider.place(Vector3(0.0, 0.05, 0.0), Vector3.RIGHT)
	await _until(func(): return rider.on_snow, 1.0)
	var y0: float = rider.global_position.y
	rider.rope = Web.new(Vector3(0.0, 20.0, -40.0), 44.0)
	rider.web = true
	for i in 240:
		await physics_frame
	var rose: float = rider.global_position.y - y0
	var off := rad_to_deg(rider.heading.angle_to(Vector3.FORWARD))
	var good: bool = rose > 2.0 and off < 10.0 and rider.crashes.is_empty()
	print("web, stopped with its skis across the slope: %.2f m up in 4 s, skis %.1f° off the rope  -> %s" % [rose, off, "PASS" if good else "FAIL"])
	await _free(rider)
	_free_body(slope)
	await physics_frame
	return good


## A shot into nothing changes nothing: on a slope and in the air, to the bit, with the key held or not.
func _web_miss(world: Node3D) -> bool:
	var slope := _web_slope(world, 20.0)
	var ends := []
	var ropes := 0
	for held in [false, true]:
		var rider: CharacterBody3D = await _clear_rider(world)
		rider.place(Vector3(0.0, 0.05, 0.0), Vector3.FORWARD)
		rider.velocity = Vector3(0.0, 2.0, -8.0)
		rider.web = held
		for i in 180:
			await physics_frame
			ropes += 1 if rider.rope else 0
		ends.append([rider.global_position, rider.velocity, rider.heading, rider.landings.size(), rider.air_s, rider.swings.size()])
		await _free(rider)
	_free_body(slope)
	await physics_frame
	var good: bool = ends[0] == ends[1] and ropes == 0
	print("web into nothing, the key held for 3 s: the same ride to the bit %s, %d frames on a rope  -> %s" % [ends[0] == ends[1], ropes, "PASS" if good else "FAIL"])
	return good


## Let go at the bottom, 1 m over the snow, it lands fast and soft; let go high on the far side, it
## falls the height and crashes on its EFH (S3's limits, measured by _land as for any air).
func _web_release(world: Node3D, where: String) -> bool:
	var floor := _flat(world, Vector3(400.0, 1.0, 400.0), 1)
	var rider := await _on_rope(world, 60.0, 20.0, true, Vector3(0.0, 22.0, 0.0))
	var v := 0.0
	var at := 0
	var climbed := false
	for i in 600:
		await physics_frame
		at = i
		if where == "bottom" and i > 3 and rider.velocity.y >= 0.0:
			break
		climbed = climbed or rider.velocity.y > 3.0
		if where == "high" and climbed and rider.velocity.y < 1.0:  # slowing near the top of the far side
			break
	v = rider.velocity.length()
	rider.web = false
	await _until(func(): return rider.on_snow, 5.0)
	var good: bool = not rider.landings.is_empty()
	var line := "web let go %s at %.1f m/s (frame %d): " % [where, v, at]
	if good:
		var l: Dictionary = rider.landings[-1]
		line += "%s, EFH %.2f m, %.2f m/s after" % [l.result, l.efh, l.speed]
		good = (l.result == "clean" and l.efh <= Rider.EFH_CLEAN and l.speed > v - 1.0) if where == "bottom" \
				else (l.result == "crash" and l.why == "efh" and rider.fallen)
		good = good and rider.rope == null and rider.swings.size() == 1
	print(line, "  -> %s" % ("PASS" if good else "FAIL"))
	await _free(rider)
	floor.queue_free()
	await physics_frame
	return good


## Riding at 20 m/s under an anchor 30 m on and 20 m up: flying to it the rope has no effect, past it
## it comes taut with no jerk, and lifts the rider off the snow, into a swing that gains no energy.
func _web_lift(world: Node3D) -> bool:
	var floor := _flat(world, Vector3(40.0, 1.0, 800.0), 1)
	var rider: CharacterBody3D = await _clear_rider(world)
	rider.place(Vector3(0.0, 0.05, 100.0), Vector3.FORWARD)
	await _until(func(): return rider.on_snow, 1.0)
	rider.velocity = Vector3.FORWARD * 20.0
	var anchor := Vector3(0.0, 20.0, 40.0)
	rider.rope = Web.new(anchor, anchor.distance_to(rider.global_position + Vector3.UP * Web.HAND))
	rider.web = true
	var high := 0.0
	var lift_v := -1.0  # the speed it came off the snow at
	var energy := INF
	var gained := 0.0
	var worst_jerk := 0.0
	var was: float = rider.velocity.length()
	for i in 600:
		await physics_frame
		if rider.rope == null or (lift_v >= 0.0 and rider.velocity.y <= 0.0):  # to the top of the swing
			break
		high = maxf(high, rider.global_position.y)
		if not rider.on_snow:
			if lift_v < 0.0:
				lift_v = was
			var e: float = 0.5 * rider.velocity.length_squared() + Rider.G * rider.global_position.y
			gained = maxf(gained, e - energy)
			energy = minf(energy, e)
			worst_jerk = maxf(worst_jerk, was - rider.velocity.length())
		was = rider.velocity.length()
		if rider.on_snow and high > 1.0:
			break
	# The rise is the speed's at the lift, v²/2g, less the drag: it can't be more, and the swing is too short for the drag to take a fifth.
	var want: float = lift_v * lift_v / (2.0 * Rider.G)
	var good: bool = lift_v > 0.0 and high <= want and high > 0.8 * want and gained < 0.05 and worst_jerk < 0.5 and rider.crashes.is_empty()
	print("web past its anchor from 20 m/s, 60 m out: off the snow at %.1f m/s, up %.1f m of v²/2g %.1f m, %.3f m²/s² gained in the air, at most %.3f m/s lost in a frame  -> %s" % [lift_v, high, want, gained, worst_jerk, "PASS" if good else "FAIL"])
	await _free(rider)
	floor.queue_free()
	await physics_frame
	return good


## A wall ride takes it over, and a wall met too fast puts the rider down: the web is gone either way.
func _web_ends(world: Node3D) -> bool:
	var site := _wall_site(world, 12.0)
	var rider := await _run_at_wall(world, 12.0, 25.0, true)
	rider.rope = Web.new(rider.global_position + Vector3(10.0, 30.0, 0.0), 40.0)
	rider.web = true
	var rode := await _until(func(): return rider.wall_riding, 2.0)
	await physics_frame
	var off_wall: bool = rode and rider.rope == null
	await _free(rider)
	# With no key for a wall ride: a web's swing ends on the wall under the crash speed, and with no web the same run doesn't ride.
	var unkeyed := await _run_at_wall(world, 12.0, 25.0, false)
	unkeyed.rope = Web.new(unkeyed.global_position + Vector3(10.0, 30.0, 0.0), 40.0)
	unkeyed.web = true
	var rode_unkeyed := await _until(func(): return unkeyed.wall_riding, 2.0)
	await _free(unkeyed)
	var plain := await _run_at_wall(world, 12.0, 25.0, false)
	var rode_plain := await _until(func(): return plain.wall_riding, 2.0)
	await _free(plain)
	# A swing's bottom against a wall, at 14 m/s.
	var block := _flat(world, Vector3(4.0, 60.0, 60.0), 1)
	block.position = Vector3(-3.0, 30.0 + 60.0, 200.0)
	var fast := await _on_rope(world, 60.0, 20.0, false, Vector3(0.0, 100.0, 200.0))
	var hit := await _until(func(): return fast.fallen, 4.0)
	await physics_frame
	var down: bool = hit and fast.rope == null
	await _free(fast)
	block.queue_free()
	for b in site:
		b.queue_free()
	await physics_frame
	# Standing on a roof higher than its anchor, as after a swing let go a beat late: it isn't dragged off.
	var roof := _flat(world, Vector3(200.0, 1.0, 200.0), 1)
	var high: CharacterBody3D = await _clear_rider(world)
	high.place(Vector3(0.0, 0.05, 0.0), Vector3.FORWARD)
	await _until(func(): return high.on_snow, 1.0)
	high.rope = Web.new(Vector3(0.0, -15.0, -25.0), 30.0)
	high.web = true
	for i in 30:
		await physics_frame
	var stayed: bool = high.rope == null and high.velocity.length() < 0.5 and high.swings.size() == 1
	await _free(high)
	roof.queue_free()
	await physics_frame
	var good: bool = off_wall and down and stayed and rode_unkeyed and not rode_plain
	print("web: gone on a wall ride %s, ridden with no key on a web %s and not off one %s, gone on a crash %s, gone over its anchor with the rider staying put %s  -> %s" % [off_wall, rode_unkeyed, not rode_plain, down, stayed, "PASS" if good else "FAIL"])
	return good


## Rider.mode() (task I4): each state as the checks above make it, read off a ride, and flags set together by hand that
## resolve in _physics_process()'s order. Where two hold together in a ride, the frame goes the way mode() reads it: a crash
## onto water is down and sunk, and reads down; a change-over off skins runs its clock, and reads changing over; a wall met
## on a web is a wall ride, and the web is gone the frame after.
func _modes(world: Node3D) -> bool:
	var M: Dictionary = Rider.Mode
	var got := {}  # state: whether mode() read it there
	var ground := _flat(world, Vector3(100.0, 1.0, 100.0), 1)
	var rider: CharacterBody3D = await _clear_rider(world)
	rider.place(Vector3(0.0, 4.0, 0.0), Vector3.FORWARD)  # 4 m onto flat snow: a crash
	await physics_frame
	got["air"] = rider.mode() == M.AIR
	got["down"] = await _until(func(): return rider.fallen, 3.0) and rider.mode() == M.DOWN
	got["snow"] = await _until(func(): return not rider.fallen, 3.0) and rider.on_snow and rider.mode() == M.SNOW
	if _profile.skins_path != "":
		got["changing over"] = rider.change_over() and rider.mode() == M.CHANGING
		got["skins"] = await _until(func(): return not rider.changing_over(), 5.0) and rider.mode() == M.SKINS
		var back: bool = rider.change_over()
		await physics_frame
		got["changing over, on skins"] = back and rider.on_skins() and rider.mode() == M.CHANGING
	await _free(rider)
	ground.queue_free()
	var site := _wall_site(world, 12.0)
	rider = await _run_at_wall(world, 12.0, 25.0, true)
	rider.rope = Web.new(rider.global_position + Vector3(10.0, 30.0, 0.0), 40.0)
	rider.web = true
	var rode := await _until(func(): return rider.wall_riding, 2.0)
	got["wall, on a web"] = rode and rider.rope != null and rider.mode() == M.WALL
	await physics_frame
	got["wall"] = rider.rope == null and rider.mode() == M.WALL
	await _free(rider)
	for b in site:
		b.queue_free()
	var floor := _flat(world, Vector3(80.0, 1.0, 400.0), 1)
	var bar := Vector3.UP * Spots.RAIL_H
	var rail := _spot(world, "rail", bar + Vector3(0.0, 0.0, 10.0), bar + Vector3(0.0, 0.0, -150.0), Spots.RAIL_H)
	rider = await _send(world, bar + Vector3(0.0, 0.3, 5.0), Vector3(0.0, 0.0, -8.0))
	got["grind"] = await _until(func(): return rider.grinding, 2.0) and rider.mode() == M.GRIND
	await _free(rider)
	rail.queue_free()
	floor.queue_free()
	var water := _flat(world, Vector3(60.0, 1.0, 60.0), Rider.WATER_LAYER)
	rider = await _clear_rider(world)
	rider.place(Vector3(0.0, 0.05, 0.0), Vector3.FORWARD)
	rider.velocity = Vector3.FORWARD * 2.0  # too slow to plane
	got["sunk"] = await _until(func(): return rider.sunk, 2.0) and not rider.fallen and rider.mode() == M.SUNK
	await _free(rider)
	rider = await _clear_rider(world)
	rider.place(Vector3(0.0, 4.0, 0.0), Vector3.FORWARD)
	got["down and sunk"] = await _until(func(): return rider.sunk, 3.0) and rider.fallen and rider.mode() == M.DOWN
	await _free(rider)
	water.queue_free()
	rider = await _on_rope(world, 60.0, 20.0, false)
	await physics_frame
	got["rope"] = rider.rope != null and not rider.on_snow and rider.mode() == M.ROPE
	await _free(rider)
	# By hand, each pair of flags in mode()'s order, the first winning; a pair neither of whose flags is set reads the next.
	var skins: Resource = load("res://riders/ski_skins.tres")
	var web := Web.new(Vector3.UP * 50.0, 30.0)
	var wrong := []
	for c in [[{"fallen": true, "sunk": true}, M.DOWN], [{"sunk": true, "tour": Rider.Tour.TO_SKINS}, M.SUNK],
			[{"profile": skins, "tour": Rider.Tour.TO_RIDING}, M.CHANGING], [{"profile": skins, "wall_riding": true}, M.SKINS],
			[{"wall_riding": true, "grinding": true}, M.WALL], [{"grinding": true, "rope": web}, M.GRIND],
			[{"rope": web, "on_snow": true}, M.ROPE], [{"on_snow": true}, M.SNOW], [{}, M.AIR]]:
		var r: CharacterBody3D = Rider.new()
		for k: String in c[0]:  # in order: a new profile clears a change-over
			r.set(k, c[0][k])
		if r.mode() != c[1]:
			wrong.append("%s read %s" % [c[0].keys(), M.keys()[r.mode()]])
		r.free()
	await physics_frame
	var missed := got.keys().filter(func(k): return not got[k])
	var good: bool = missed.is_empty() and wrong.is_empty()
	print("mode() in each state: %d read, missed %s; flags set together by hand, read wrong %s  -> %s"
			% [got.size(), missed, wrong, "PASS" if good else "FAIL"])
	return good


## knock_down() (task I4): on a rail or a wall it ends the grind or the ride first, as "knock", and a jump charged there
## pops nothing once the rider is down: off the rail it rises no more than the body's safe margin, where a pop at JUMP_MIN
## would rise 0.46 m, and off the wall it doesn't kick away from it at JUMP_MIN.
func _knocks(world: Node3D) -> bool:
	var floor := _flat(world, Vector3(80.0, 1.0, 400.0), 1)
	var bar := Vector3.UP * Spots.RAIL_H
	var rail := _spot(world, "rail", bar + Vector3(0.0, 0.0, 10.0), bar + Vector3(0.0, 0.0, -150.0), Spots.RAIL_H)
	var rider := await _send(world, bar + Vector3(0.0, 0.3, 5.0), Vector3(0.0, 0.0, -8.0))
	var locked := await _until(func(): return rider.grinding, 2.0)
	rider.jump = true  # charging: the balancing driver sets only the steer
	for i in 20:
		await physics_frame
	var y0: float = rider.global_position.y
	rider.knock_down("a test", Vector3.ZERO)
	var rail_end: String = rider.grinds[-1].end if not rider.grinds.is_empty() else "none"
	var off_rail: bool = locked and not rider.grinding and rider.fallen and rider.grinds.size() == 1
	rider.jump = false
	var rose := -INF
	for i in 30:
		await physics_frame
		rose = maxf(rose, rider.global_position.y - y0)
	await _free(rider)
	rail.queue_free()
	floor.queue_free()
	var site := _wall_site(world, 8.0)
	rider = await _run_at_wall(world, 12.0, 25.0, true)
	var rode := await _until(func(): return rider.wall_riding, 1.0)
	rider.jump = true
	for i in 12:
		await physics_frame
	var n: Vector3 = rider.wall_normal
	var out0: float = rider.velocity.dot(n)
	rider.knock_down("a test", Vector3.ZERO)
	var wall_why: String = rider.wall_rides[-1].why if not rider.wall_rides.is_empty() else "none"
	var off_wall: bool = rode and not rider.wall_riding and rider.fallen
	rider.jump = false
	var kick := -INF
	for i in 10:
		await physics_frame
		kick = maxf(kick, rider.velocity.dot(n) - out0)
	await _free(rider)
	for b in site:
		b.queue_free()
	await physics_frame
	var good: bool = off_rail and rail_end == "knock" and rose < 0.1 and off_wall and wall_why == "knock" and kick < 1.5
	print("knocked down with a jump charging, on a rail: off it %s (%s), %+.2f m up after; on a wall: off it %s (%s), %+.1f m/s off it after  -> %s"
			% [off_rail, rail_end, rose, off_wall, wall_why, kick, "PASS" if good else "FAIL"])
	return good


## P (task I4): the keys' rider handed to the autopilot with spin, flip, grab and both flicks held has each at nothing on
## the autopilot's first frame.
func _autopilot_keys(world: Node3D) -> bool:
	var ground := _flat(world, Vector3(100.0, 1.0, 400.0), 1)
	var rider: CharacterBody3D = await _clear_rider(world)
	var keys := HeldKeys.new()
	rider.driver = keys
	rider.place(Vector3(0.0, 0.15, 0.0), Vector3.FORWARD)
	await _until(func(): return rider.on_snow, 1.0)
	keys.held = {"spin": 1.0, "flip": 1.0, "grab": true, "deck_flip": 1, "deck_shove": 1}  # pressed on the snow: they count
	await physics_frame
	var held: bool = rider.spin == 1.0 and rider.flip == 1.0 and rider.grab and rider.deck_flip == 1 and rider.deck_shove == 1
	var line = Course.new()
	line.points = PackedVector3Array([Vector3(0.0, 1.0, 0.0), Vector3(0.0, 1.0, -300.0)])
	line._measure()
	rider.driver = Autopilot.new(line)
	await physics_frame
	var let_go: bool = rider.spin == 0.0 and rider.flip == 0.0 and not rider.grab and rider.deck_flip == 0 and rider.deck_shove == 0
	print("P with spin, flip, grab and both flicks held: held %s; on the autopilot's first frame spin %s, flip %s, grab %s, flicks %s and %s  -> %s"
			% [held, rider.spin, rider.flip, rider.grab, rider.deck_flip, rider.deck_shove, "PASS" if held and let_go else "FAIL"])
	await _free(rider)
	ground.queue_free()
	await physics_frame
	return held and let_go


## The web key through a release it didn't make (task I4): with something to stick to in the cone, a key still held after
## the rope lets go shoots nothing until it is let go and pressed again, and then it shoots on its first frame. Over its
## anchor, within MIN_ROPE of it, down after a knock (held until the rider is up), and at a wall ride's start (held off the
## wall). And a press after a miss let go shoots on its first frame, with no retry wait left.
func _web_key(world: Node3D) -> bool:
	var ok := true
	var floor := _flat(world, Vector3(400.0, 1.0, 400.0), 1)
	var wall := _web_wall(world, 40.0, 22.0, 4.0)  # what a shot from the origin heading -z sticks to
	for why in ["over its anchor", "within MIN_ROPE", "down"]:
		var rider: CharacterBody3D = await _clear_rider(world)
		var keys := HeldKeys.new()
		rider.driver = keys
		rider.place(Vector3(0.0, 0.05, 0.0), Vector3.FORWARD)
		await _until(func(): return rider.on_snow, 1.0)
		await physics_frame
		var hand: Vector3 = rider.global_position + Vector3.UP * Web.HAND
		var first: RefCounted = Web.new(hand + {"over its anchor": Vector3(0.0, -15.0, -25.0), "within MIN_ROPE": Vector3(0.0, 0.5, -1.0),
				"down": Vector3(0.0, 21.0, -40.0)}[why], 30.0 if why == "over its anchor" else 1.2 if why == "within MIN_ROPE" else 45.0)
		rider.rope = first
		keys.held["web"] = true
		if why == "down":
			rider.knock_down("a test", Vector3.ZERO)
		ok = await _web_key_case(rider, keys, first, why, 90 if why == "down" else 30) and ok
		await _free(rider)
	# A miss let go, then pressed at the wall: no wait left from the miss.
	var rider: CharacterBody3D = await _clear_rider(world)
	var keys := HeldKeys.new()
	rider.driver = keys
	rider.place(Vector3(0.0, 0.05, 0.0), Vector3.BACK)  # away from the wall: nothing in the cone
	await _until(func(): return rider.on_snow, 1.0)
	await physics_frame
	keys.held["web"] = true
	await physics_frame
	var missed: bool = rider.rope == null and rider.web_wait > 0.0
	keys.held.erase("web")
	await physics_frame
	rider.heading = Vector3.FORWARD
	keys.held["web"] = true
	await physics_frame
	var at_once: bool = missed and rider.rope != null
	print("web: a miss let go, then pressed at a wall: missed %s, a rope on the press's first frame %s  -> %s"
			% [missed, rider.rope != null, "PASS" if at_once else "FAIL"])
	ok = at_once and ok
	await _free(rider)
	wall.queue_free()
	floor.queue_free()
	await physics_frame
	# At a wall ride's start: the rope goes; let go of the wall, the key still held shoots nothing at the block ahead.
	var site := _wall_site(world, 12.0)
	var block := _flat(world, Vector3(1.0, 60.0, 80.0), 1)
	block.position = Vector3(-40.0, 60.0, -3.0)  # across the way, 40-60 m on: in the cone off the wall
	rider = await _run_at_wall(world, 12.0, 25.0, true)
	keys = HeldKeys.new()
	keys.held["web"] = true
	rider.driver = keys
	var first: RefCounted = Web.new(rider.global_position + Vector3(10.0, 30.0, 0.0), 40.0)
	rider.rope = first
	var rode := await _until(func(): return rider.wall_riding, 2.0)
	for i in 10:
		await physics_frame
	rider.wall_ride = false
	ok = await _web_key_case(rider, keys, first, "at a wall ride's start", 30, rode) and ok
	await _free(rider)
	block.queue_free()
	for b in site:
		b.queue_free()
	await physics_frame
	return ok


## One of _web_key's releases: frames with the key held, in which `first` must have let go and no other rope come, then a
## frame let go, and the press after it, which must shoot on its first frame.
func _web_key_case(rider: CharacterBody3D, keys: HeldKeys, first: RefCounted, why: String, frames: int, ready := true) -> bool:
	var shot := false
	for i in frames:
		await physics_frame
		shot = shot or (rider.rope != null and rider.rope != first)
	var gone: bool = rider.rope == null and rider.swings.size() == 1 and not rider.fallen
	keys.held.erase("web")
	await physics_frame
	keys.held["web"] = true
	await physics_frame
	var again: bool = rider.rope != null and rider.rope != first
	var good: bool = ready and gone and not shot and again
	print("web let go %s, the key held %d frames: gone %s, shot again while held %s; let go and pressed, a rope on the first frame %s  -> %s"
			% [why, frames, gone, shot, again, "PASS" if good else "FAIL"])
	return good


## A crash high up (task I4): a wall met too fast 44 m over flat snow puts the rider down, and it falls about 3 s. It lands
## down, and the get-up counts from the touchdown: no sooner than GETUP_S after it, as on any crash on the snow, and within
## the cap of SLIDE_MAX_S on the snow, which counted the fall too before and stood the rider up as it landed.
func _high_fall(world: Node3D) -> bool:
	var floor := _flat(world, Vector3(100.0, 1.0, 100.0), 1)
	var wall := _flat(world, Vector3(20.0, 60.0, 1.0), 1)
	wall.position = Vector3(0.0, 60.0, -10.5)  # its face at z = -10, 60 m high
	var rider: CharacterBody3D = await _clear_rider(world)
	rider.place(Vector3(0.0, 44.0, -8.0), Vector3.FORWARD)
	rider.velocity = Vector3.FORWARD * 20.0
	var crashed := await _until(func(): return rider.fallen, 1.0)
	var t_crash: float = rider.clock
	var landed := await _until(func(): return rider.on_snow, 5.0)
	var t_land: float = rider.clock
	var down: bool = rider.fallen
	var up := await _until(func(): return not rider.fallen, 4.0)
	var after: float = rider.clock - t_land
	var dt := 1.0 / Engine.physics_ticks_per_second
	var good: bool = crashed and not rider.crashes.is_empty() and rider.crashes[0].why == "wall" and landed and t_land - t_crash > 2.5 \
			and down and up and after >= Rider.GETUP_S - 1.5 * dt and after <= Rider.SLIDE_MAX_S + dt  # the touchdown's frame is the first of GETUP_S's
	print("crashed into a wall 44 m up: fell %.2f s, down as it lands %s, up %.2f s after (GETUP_S %.1f s, the cap %.1f s on the snow)  -> %s"
			% [t_land - t_crash, down, after, Rider.GETUP_S, Rider.SLIDE_MAX_S, "PASS" if good else "FAIL"])
	await _free(rider)
	wall.queue_free()
	floor.queue_free()
	await physics_frame
	return good


## The autopilot's stuck timer (task I4): it doesn't count while the rider is down, so it has no hop waiting as the rider
## gets up, and a put-back (place(), which starts the rider's clock again) starts it at nothing.
func _autopilot_stuck(world: Node3D) -> bool:
	var ground := _flat(world, Vector3(100.0, 1.0, 400.0), 1)
	var line = Course.new()
	line.points = PackedVector3Array([Vector3(0.0, 1.0, 50.0), Vector3(0.0, 1.0, -300.0)])
	line._measure()
	var rider: CharacterBody3D = await _clear_rider(world)
	var bot = Autopilot.new(line)
	rider.driver = bot
	rider.place(Vector3(0.0, 4.0, 0.0), Vector3.FORWARD)  # 4 m onto flat snow: a crash
	var fell := await _until(func(): return rider.fallen, 3.0)
	var most := 0.0
	var frames := 0
	while rider.fallen and frames < 5 * Engine.physics_ticks_per_second:
		await physics_frame
		frames += 1
		most = maxf(most, bot._stuck)
	var stuck_up: float = bot._stuck
	bot._stuck = 0.9  # as if it had stood still most of the second before a hop
	rider.place(Vector3(0.0, 0.05, 0.0), Vector3.FORWARD)
	await physics_frame
	var put_back: float = bot._stuck
	var good: bool = fell and not rider.fallen and most == 0.0 and put_back == 0.0
	print("autopilot down %.2f s: stuck at most %.2f s while down, %.2f s on getting up; put back with 0.9 s stuck: %.2f s  -> %s"
			% [frames / float(Engine.physics_ticks_per_second), most, stuck_up, put_back, "PASS" if good else "FAIL"])
	await _free(rider)
	ground.queue_free()
	await physics_frame
	return good


## A slide, a jump and a slide (task I4): across a slope 3° past what its edges hold, a plank slides out, hops, and slides
## out again where it lands, and those are two records. The air is longer than a catch (SLIDE_GAP_S), which before ran only
## on the snow, so the slide went on through the air as one record.
func _slide_air_slide(world: Node3D) -> bool:
	var deg := rad_to_deg(atan(_profile.edge_hold)) + 3.0
	var body := _flat(world, Vector3(200.0, 1.0, 200.0), 1)
	body.rotation.z = deg_to_rad(deg)
	var rider: CharacterBody3D = await _clear_rider(world)
	rider.place(Vector3(0.0, 0.05, 0.0), Vector3.FORWARD)
	var first := await _until(func(): return rider.slides.size() == 1, 3.0)
	for i in 10:
		await physics_frame
	rider.jump = true
	for i in 6:  # a tap: 3.7 m/s off the snow
		await physics_frame
	rider.jump = false
	var flew := await _until(func(): return not rider.on_snow, 0.5)
	var air := 0.0
	for i in 3 * Engine.physics_ticks_per_second:
		if rider.on_snow:
			break
		air = maxf(air, rider.air_s)
		await physics_frame
	var second := await _until(func(): return rider.slides.size() == 2, 3.0)
	for i in 30:
		await physics_frame
	var l: Dictionary = rider.landings[-1] if not rider.landings.is_empty() else {"result": "none"}
	var good: bool = first and flew and air > Rider.SLIDE_GAP_S and l.result != "crash" and second and rider.slides.size() == 2
	print("across %.1f°: slid out %s, hopped %.2f s and landed %s, slid out again as a record of its own %s (%d records)  -> %s"
			% [deg, first, air, l.result, second, rider.slides.size(), "PASS" if good else "FAIL"])
	await _free(rider)
	body.queue_free()
	await physics_frame
	return good


## The tumble after a crash high up (the owner, 2026-11-06): a wall met too fast 44 m over a 30° slope puts the rider down, it
## falls about 3 s, and from the touchdown it slides TUMBLE_S on its clothes, which on 30° keeps its speed (g sin 30° is more
## than μ g cos 30°), before the edges dig in and take a share of it every frame. Before, the fall counted towards the 0.5 s
## and the edges were in as it landed.
func _tumble_after_fall(world: Node3D) -> bool:
	var slope := deg_to_rad(30.0)
	var body := _flat(world, Vector3(40.0, 1.0, 400.0), 1)
	body.rotation.x = slope  # falls away towards +z, through the origin
	var wall := _flat(world, Vector3(20.0, 100.0, 1.0), 1)
	wall.position = Vector3(0.0, 90.0, -10.5)  # its face at z = -10, from under the slope to 90 m up
	var rider: CharacterBody3D = await _clear_rider(world)
	rider.place(Vector3(0.0, 10.0 * tan(slope) + 44.0, -8.0), Vector3.FORWARD)
	rider.velocity = Vector3.FORWARD * 20.0
	var crashed := await _until(func(): return rider.fallen, 1.0)
	var t_crash: float = rider.clock
	var landed := await _until(func(): return rider.on_snow, 5.0)
	var t_land: float = rider.clock
	var down: bool = rider.fallen
	var dt := 1.0 / Engine.physics_ticks_per_second
	# The first frame the speed falls by half what the edges take in a frame (10/s on skis and the board, 4/s on the deck):
	# the edges are in. On the clothes it rises.
	var edge_loss: float = 1.0 - exp(-minf(_profile.grip, _profile.grip_heel) * dt)
	var t_edges := -1.0
	var was: float = rider.velocity.length()
	var at_land := was
	for i in 2 * Engine.physics_ticks_per_second:
		await physics_frame
		var v: float = rider.velocity.length()
		if v < (1.0 - 0.5 * edge_loss) * was:
			t_edges = rider.clock
			break
		was = v
	var tumbled := t_edges - t_land
	var good: bool = crashed and rider.crashes[0].why == "wall" and landed and down and t_land - t_crash > 2.5 and at_land > 5.0 \
			and absf(tumbled - Rider.TUMBLE_S) <= 2.0 * dt
	print("crashed into a wall 44 m over a 30° slope: fell %.2f s, down as it lands %s at %.1f m/s, tumbled %.2f s on the snow before the edges dug in (TUMBLE_S %.1f s)  -> %s"
			% [t_land - t_crash, down, at_land, tumbled, Rider.TUMBLE_S, "PASS" if good else "FAIL"])
	await _free(rider)
	wall.queue_free()
	body.queue_free()
	await physics_frame
	return good
