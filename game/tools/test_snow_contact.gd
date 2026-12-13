# Headless check of the player's tracks and powder (scripts/snow_contact.gd, task V11). Headless Godot keeps no MultiMesh
# data, so the tracks are read from the `laid` signal, one for each groove.
#   - On a rider set by hand, for all six profiles in game/riders/: two tracks or one, how far apart and how wide; then a
#     ride through turns, braking, a pop, the air, water, a grind, a wall ride, a crash, a walk, a respawn, a helicopter
#     drop, a lift, a pause and a profile switch: nothing laid where no plank cuts snow, no groove across a break, and
#     the plumes off.
#   - The ring past two wraps: the slots in turn, the same 12,000 grooves, 16 vertices and 42 indices each.
#   - The game's random numbers left alone by a ride with a respawn, a landing and a crash in it.
#   - The settings switched live, and the node out of the tree and back.
#   - Seattle, through the Ride node: a seeded ride on skis and on the board with a respawn in it, then the cut against the
#     collision under it on a side slope, a bridge, a pier, a roof and a kicker; fresh snow at each start; another map's
#     root; the V3 study, which lays its own; the powder's colour in each of the map's lights.
# `-- --trace <file>` writes the two rides' state every tick at full precision. With `--off` it frees the tracks first and
# stops after the rides: tools/validate.sh compares the two files, so tracks that wrote to the rider or the ride fail.
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_snow_contact.gd
extends SceneTree

const SnowContact = preload("res://scripts/snow_contact.gd")
const SettingsScript = preload("res://scripts/settings.gd")
const CityLight = preload("res://scripts/city_light.gd")
const Rider = preload("res://scripts/rider.gd")
const Features = preload("res://scripts/features.gd")
const Winter = preload("res://v3/winter.gd")
const Scratch = preload("res://tools/scratch.gd")

const DT := 1.0 / 60.0
## Each profile's tracks and the width (m) of what cuts them, as rider_figure.gd builds it.
const PLANKS := {"ski": [2, 0.09], "ski_skins": [2, 0.09], "splitboard_skins": [2, 0.125],
		"snowboard": [1, 0.25], "splitboard": [1, 0.25], "snowskate": [1, 0.216]}
const RIDE_KINDS := ["ski", "snowboard"]
## A fast, straight descent (27.5 m/s at its best), so the rides brake, turn and land on it.
const RUN := "First Hill to Smith Tower"
const RIDE_S := 30
const RESPAWN_S := 20
## Grooves may lie this far over the collision under their middle (m). Their lift is 0.025; the body rides at or just
## inside its 0.02 m safe margin, and a groove is a straight line over ground that isn't.
const LIE_M := Vector2(-0.01, 0.05)

var _ok := true
var _settings: Node
var _cuts: Array = []  # {slot, lane, at, spread} since the last _cuts.clear()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var args := Array(OS.get_cmdline_user_args())
	var at := args.find("--trace")
	_settings = get_root().get_node("Settings")
	_settings.path = Scratch.saves().path_join("settings.json")
	_use("high")
	if not args.has("--off"):
		_rider_checks()
	await _seattle(args[at + 1] if at >= 0 else "", args.has("--off"))
	print("snow contact: %s, %.1fs" % ["PASS" if _ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if _ok else 1)


func _use(preset: String) -> void:
	_settings.values = SettingsScript.preset_values(preset)
	_settings.apply()


func _on_laid(slot: int, lane: int, at: Transform3D, spread: float) -> void:
	_cuts.append({"slot": slot, "lane": lane, "at": at, "spread": spread})


# ---- a rider set by hand

## A rider that stands still until _go() moves it, and tracks on it.
func _pair() -> Array:
	var rider: CharacterBody3D = Rider.new()
	get_root().add_child(rider)
	rider.set_physics_process(false)
	var contact := SnowContact.new()
	contact.rider = rider
	contact.laid.connect(_on_laid)
	get_root().add_child(contact)
	contact.set_physics_process(false)  # follow() is called here, a tick at a time
	return [rider, contact]


## Moves the rider `ticks` ticks along the snow at `v` m/s with `fields` set, and has the tracks follow.
func _go(rider: Node, contact: Node, ticks: int, v := 12.0, fields := {}) -> void:
	var base := {"on_snow": true, "on_water": false, "sunk": false, "fallen": false, "wall_riding": false, "grinding": false,
			"_launched": false, "steer": 0.0, "brake": false, "visible": true}
	base.merge(fields, true)
	for key in base:
		rider.set(key, base[key])
	for i in ticks:
		rider.heading = rider.heading.rotated(Vector3.UP, -rider.steer * 0.9 * DT)
		var n: Vector3 = rider.ground_normal
		rider.velocity = (rider.heading - n * rider.heading.dot(n)).normalized() * v
		rider.global_position += rider.velocity * DT
		rider.clock += DT
		contact.follow()


func _rider_checks() -> void:
	var pair := _pair()
	var rider: CharacterBody3D = pair[0]
	var contact: Node = pair[1]
	for kind in PLANKS:
		_plank_checks(rider, contact, kind)
	_ring_checks(rider, contact)
	_settings_checks(rider, contact)
	_tree_checks(rider, contact)
	contact.free()
	rider.free()


func _plank_checks(rider: CharacterBody3D, contact: Node, kind: String) -> void:
	var lanes: int = PLANKS[kind][0]
	var width: float = PLANKS[kind][1]
	var plank: Resource = load("res://riders/%s.tres" % kind)
	rider.place(Vector3(5000.0, 80.0, -3000.0), Vector3.FORWARD)
	rider.profile = plank  # after place(), which takes skins off
	rider.ground_normal = Vector3(0.4, 1.0, 0.0).normalized()  # across a 22° slope
	_cuts.clear()
	_go(rider, contact, 60)
	var sides := _cuts.map(func(c): return (c.at.origin - rider.global_position).slide(rider.velocity.normalized()))
	var lie := _cuts.all(func(c): return c.at.basis.y.normalized().dot(rider.ground_normal) > 0.9999)
	var spreads := _cuts.all(func(c): return is_equal_approx(c.spread, (width - 0.09) / 2.0))
	var apart := 0.0
	if lanes == 2 and sides.size() > 1:
		apart = (sides[1] as Vector3).distance_to(sides[0])
	_check("%s: %d track%s of %.3f m%s, square to the slope (%d grooves)" % [kind, lanes, "s" if lanes == 2 else "", width, ", %.2f m apart" % apart if lanes == 2 else "", _cuts.size()],
			_cuts.size() > 25 * lanes and _lanes() == range(lanes) and lie and spreads and (lanes == 1 or absf(apart - 0.26) < 0.002))

	var bad := []
	# Each leaves the snow or the plank's hold of it: [what, fields, the plumes stop].
	for off in [["the pop", {"_launched": true}], ["the air", {"on_snow": false}], ["water", {"on_water": true}], ["sunk", {"sunk": true}],
			["a grind", {"grinding": true}], ["a wall ride", {"wall_riding": true}], ["a crash", {"fallen": true}]]:
		rider.profile = plank
		if not _breaks(rider, contact, func() -> void: _go(rider, contact, 20, 12.0, off[1])):
			bad.append(off[0])
	# Each puts the rider somewhere else with its physics stopped for a while, or without.
	for move in [["a respawn", func() -> void: rider.place(rider.global_position + Vector3(0.6, 0.0, 0.6), Vector3.RIGHT)],
			["a walk", func() -> void: _carried(rider, contact, Vector3(1.5, 0.0, 0.0), true)],
			["a helicopter drop", func() -> void: _dropped(rider, contact)],
			["a bus", func() -> void: _bussed(rider, contact)],
			["a lift", func() -> void: _carried(rider, contact, Vector3(0.0, 0.5, 0.0), false)],
			["a teleport", func() -> void: rider.global_position += Vector3(0.0, 0.0, 4.0)],
			["a profile switch", func() -> void: rider.profile = rider.profile.duplicate()]]:
		rider.profile = plank
		if not _breaks(rider, contact, move[1], true):
			bad.append(move[0])
	_check("  no groove across a pop, the air, water, a grind, a wall ride, a crash, or any move but riding (joined: %s)" % [bad], bad.is_empty())

	rider.profile = plank
	var open := _widest_seam(rider, contact)
	_check("  a hard bend, 14° a groove: each runs %.1f mm past the next one's start on the outside" % (-open * 1000.0), open < 0.0)

	# A pause stops the powder where it is, and the track goes on from where it was.
	_go(rider, contact, 30)
	var before := _cuts.size()
	for i in 30:
		contact.follow(true)
	var frozen: bool = contact.plumes[0].speed_scale == 0.0
	_go(rider, contact, 3)
	_check("  a pause: nothing laid, the powder hangs, then on in one line", frozen and contact.plumes[0].speed_scale == 1.0
			and _cuts.size() > before and _joined(_cuts[before - lanes].at, _cuts[before].at))
	_go(rider, contact, 30, 25.0, {"steer": 1.0})
	var turning: float = contact.plumes[0].initial_velocity_max
	_go(rider, contact, 30, 25.0, {"brake": true})
	var braking: float = contact.plumes[0].initial_velocity_max
	_go(rider, contact, 30, 25.0)
	_check("  a plume for each track, more powder in a turn and under the brake than running straight (%.1f, %.1f, %.1f m/s)" % [turning, braking, contact.plumes[0].initial_velocity_max],
			contact.plumes[0].emitting and contact.plumes[1].emitting == (lanes == 2) and turning > contact.plumes[0].initial_velocity_max
			and braking > contact.plumes[0].initial_velocity_max)


## The widest gap (m, under 0 where they overlap) between the floors of one groove and the next, on the outside of a bend of
## 0.25 rad a groove, right and then left. The floor's outer edge is where shaders/groove.gdshader puts it.
func _widest_seam(rider: Node, contact: Node) -> float:
	var widest := -INF
	for bend in [-0.25, 0.25]:
		contact.forget()
		_cuts.clear()
		for i in 20:
			rider.heading = rider.heading.rotated(rider.ground_normal, bend)
			rider.steer = -signf(bend)
			rider.global_position += (rider.heading as Vector3).slide(rider.ground_normal).normalized() * 0.25
			contact.follow()
		var lanes := 1 + int(_cuts[1].lane)
		for i in _cuts.size() - lanes:
			var a: Dictionary = _cuts[i]
			var b: Dictionary = _cuts[i + lanes]
			var edge: float = signf(bend) * (SnowContact.FLOOR_HALF_M + a.spread)
			var gap: Vector3 = b.at * Vector3(edge, 0.0, 0.5) - a.at * Vector3(edge, 0.0, -0.5)
			widest = maxf(widest, gap.dot(-(a.at.basis.z + b.at.basis.z).normalized()))
	return widest


## Rides, does `what`, rides on: true if nothing was laid during it, the plumes stopped, and no groove joins the two
## sides. `drops` is a move that has to take the powder out of the air as well.
func _breaks(rider: Node, contact: Node, what: Callable, drops := false) -> bool:
	_go(rider, contact, 20)
	var before := _cuts.size()
	if before == 0 or not contact.plumes[0].emitting:
		return false
	what.call()
	var quiet: bool = drops or not contact.plumes[0].emitting
	var here: Vector3 = rider.global_position
	if drops:
		# The tick after the move, in the air at the new place.
		_go(rider, contact, 1, 12.0, {"on_snow": false})
		quiet = contact._clean and not contact.plumes[0].emitting and not contact.burst.emitting
	if _cuts.size() != before:
		return false
	_go(rider, contact, 20)
	var reach := 12.0 * 21 * DT + 0.5
	var near := _cuts.slice(before).all(func(c): return c.at.basis.z.length() < 0.5 and c.at.origin.distance_to(here) < reach)
	return quiet and _cuts.size() > before and near


## Moves the rider by hand a tick at a time with its physics stopped, as a walk, a lift or the helicopter does.
func _carried(rider: Node, contact: Node, by: Vector3, hidden: bool) -> void:
	rider.visible = not hidden
	for i in 10:
		rider.global_position += by / 10.0
		contact.follow(true)


func _dropped(rider: Node, contact: Node) -> void:
	_carried(rider, contact, Vector3(900.0, 400.0, 0.0), true)
	rider.place(rider.global_position, Vector3.BACK)


func _bussed(rider: Node, contact: Node) -> void:
	contact.follow(true)
	rider.place(rider.global_position + Vector3(-3000.0, 20.0, 50.0), Vector3.LEFT)


func _joined(a: Transform3D, b: Transform3D) -> bool:
	return a.origin.distance_to(b.origin) < 0.5


func _lanes() -> Array:
	var seen := {}
	for c in _cuts:
		seen[c.lane] = true
	var lanes := seen.keys()
	lanes.sort()
	return lanes


func _ring_checks(rider: CharacterBody3D, contact: Node) -> void:
	rider.profile = load("res://riders/ski.tres")
	rider.place(Vector3.ZERO, Vector3.FORWARD)
	contact.clear()
	_cuts.clear()
	var most := SnowContact.MAX_CUTS
	var tracks: MultiMesh = contact.trail.multimesh
	var mesh: Array = tracks.mesh.surface_get_arrays(0)
	var nodes := contact.get_child_count()
	_go(rider, contact, 100, 20.0)
	_check("a hundred ticks: as many grooves drawn as laid (%d)" % _cuts.size(), tracks.visible_instance_count == _cuts.size())
	seed(42)
	_go(rider, contact, int(2.2 * most / 2.0), 20.0, {"steer": 0.05})
	_check("the game's random numbers: none used by the tracks", randi() == _first_random(42))
	var in_turn := range(_cuts.size()).all(func(i): return _cuts[i].slot == i % most)
	_check("%d grooves, over two wraps: the slots in turn, the oldest overwritten" % _cuts.size(), _cuts.size() > 2 * most and in_turn)
	_check("and no more drawn: %d grooves of %d vertices and %d indices, %d nodes" % [tracks.visible_instance_count, mesh[Mesh.ARRAY_VERTEX].size(), mesh[Mesh.ARRAY_INDEX].size(), contact.get_child_count()],
			tracks.instance_count == most and tracks.visible_instance_count == most and mesh[Mesh.ARRAY_VERTEX].size() == 16
			and mesh[Mesh.ARRAY_INDEX].size() == 42 and contact.get_child_count() == nodes and contact.trail.multimesh == tracks)
	_check("the box they are culled by holds the newest", tracks.custom_aabb.has_point(_cuts[-1].at.origin))
	rider.landings.append({"efh": 1.5})
	_go(rider, contact, 1)
	_check("a landing throws a burst, once", contact.burst.emitting and not _second_burst(rider, contact))
	# Each of these restarts an emitter, which draws its seed from the game's random numbers unless it has its own.
	seed(42)
	rider.place(rider.global_position + Vector3(5.0, 0.0, 0.0), Vector3.FORWARD)
	_go(rider, contact, 10, 20.0)
	var restarted := contact.plumes[0].emitting as bool
	_go(rider, contact, 10, 20.0, {"on_snow": false})
	rider.landings.append({"efh": 1.5})
	_go(rider, contact, 10, 20.0)
	restarted = restarted and contact.burst.emitting
	_go(rider, contact, 10, 20.0, {"fallen": true})
	rider.place(rider.global_position, Vector3.FORWARD)
	_go(rider, contact, 10, 20.0)
	_check("  nor by a respawn, a landing's burst, and a crash and its respawn", restarted and randi() == _first_random(42))
	contact.clear()
	_cuts.clear()
	_go(rider, contact, 3, 20.0)
	_check("cleared: from the first slot again", _cuts[0].slot == 0 and tracks.visible_instance_count == _cuts.size())


func _first_random(from: int) -> int:
	seed(from)
	return randi()


func _second_burst(rider: Node, contact: Node) -> bool:
	contact.burst.emitting = false
	_go(rider, contact, 5)
	return contact.burst.emitting


func _settings_checks(rider: Node, contact: Node) -> void:
	for row in [["low", false], ["high", true], ["medium", false], ["ultra", true], ["low", false], ["high", true]]:
		_use(row[0])
		_cuts.clear()
		if row[1]:
			_go(rider, contact, 30)
		else:
			contact._physics_process(DT)  # what the engine calls: off, it doesn't reach follow()
		_check("%s: %s" % [row[0], "tracks, from an empty ring" if row[1] else "none, and their nodes freed"],
				(contact.is_on() and _cuts.size() > 20 and _cuts[0].slot == 0 and contact.get_child_count() == 4) if row[1]
				else (not contact.is_on() and contact.trail == null and contact.burst == null and contact.plumes.is_empty() and contact.get_child_count() == 0))


func _tree_checks(rider: Node, contact: Node) -> void:
	var trail: Node = contact.trail
	get_root().remove_child(contact)
	_check("out of the tree: nodes freed, and Settings has nothing connected to it", not is_instance_valid(trail) and contact.get_child_count() == 0
			and _settings.changed.get_connections().all(func(c): return c.callable.get_object() != contact))
	_use("ultra")
	_check("  a preset change there puts nothing up", not contact.is_on())
	_use("high")
	get_root().add_child(contact)
	_cuts.clear()
	_go(rider, contact, 30)
	_check("back in: tracks again", contact.is_on() and _cuts.size() > 20)


# ---- Seattle

func _seattle(trace: String, off: bool) -> void:
	var city: Node3D = load("res://seattle.tscn").instantiate()
	get_root().add_child(city)
	for i in 5:
		await physics_frame
	var ride: Node = city.get_node("Ride")
	var contact := ride.get_node_or_null(SnowContact.NODE)
	if not _check("Seattle's Ride has its tracks", contact != null and contact.is_on()):
		return
	if off:
		contact.free()
	else:
		contact.laid.connect(_on_laid)
	var lines := PackedStringArray()
	for kind in RIDE_KINDS:
		_cuts.clear()
		await _ride(ride, kind, lines)
		if not off:
			var lanes := 2 if kind == "ski" else 1
			_check("%s: rode %.0f m and laid %d grooves in %d track%s, each within a tick's travel" % [kind, ride.s, _cuts.size(), lanes, "s" if lanes == 2 else ""],
					ride.s > 50.0 and _cuts.size() > 300 and _lanes() == range(lanes) and _cuts.all(func(c): return c.at.basis.z.length() < 1.0))
	if trace != "":
		var f := FileAccess.open(trace, FileAccess.WRITE)
		f.store_string("\n".join(lines) + "\n")
		f.close()
		print("  trace of %d ticks in %s" % [lines.size(), trace])
	if not off:
		await _start_checks(ride, contact)
		_light_checks(city, contact)
		await _surface_checks(city, ride)
		await _study_checks(city, ride, contact)
		var elsewhere := Node3D.new()
		elsewhere.set_meta("map_key", "baker")
		var other := Node.new()
		elsewhere.add_child(other)
		_check("Baker gets none until V16", SnowContact.attach(other) == null and other.get_child_count() == 0)
		elsewhere.free()
	city.free()
	_check("Seattle closed: Settings has no track connected to it", _settings.changed.get_connections().all(func(c): return not c.callable.get_object() is SnowContact))


## The count, then RIDE_S on the autopilot with a respawn at RESPAWN_S, every tick's state into `lines`.
func _ride(ride: Node, kind: String, lines: PackedStringArray) -> void:
	ride._use_profile(kind)
	ride.start_run(ride.course_named(RUN))
	while ride.state == ride.State.COUNT:
		await physics_frame
		lines.append(_state(ride))
	ride.toggle_autopilot()
	for i in RIDE_S * 60:
		await physics_frame
		lines.append(_state(ride))
		if i == RESPAWN_S * 60:
			ride.respawn(ride.checkpoint)


## Every number, flag and vector rider.gd declares, and the body's own place and velocity, at full precision.
func _state(ride: Node) -> String:
	var r: CharacterBody3D = ride.rider
	var parts := [var_to_str(r.global_position), var_to_str(r.velocity), var_to_str(ride.s), var_to_str(ride.clock), ride.state]
	for p in r.get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.type in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_VECTOR3]:
			parts.append(var_to_str(r.get(p.name)))
	for log in [r.landings, r.crashes, r.impacts, r.grinds, r.wall_rides]:
		parts.append(log.size())
	return " ".join(parts.map(func(x): return str(x)))


## The plumes and the burst take each light's tint as the light goes on, and the day's is V3's own colour.
func _light_checks(city: Node3D, contact: Node) -> void:
	var light: Node = city.get_node(CityLight.NODE)
	var wrong := []
	for to: String in ["dusk", "day", "overcast", "morning", "dusk"]:
		light.apply(to, true)
		var want: Color = SnowContact.POWDER_TINT[to]
		for p: CPUParticles3D in contact.plumes + [contact.burst]:
			if not (p.mesh as QuadMesh).material.albedo_color.srgb_to_linear().is_equal_approx(want):
				wrong.append("%s in %s" % [p.name, to])
	_check("the powder takes each light's tint as it goes on (wrong: %s)" % [wrong], wrong.is_empty())
	var plain: Color = ((SnowContact.powder_mesh() as QuadMesh).material as StandardMaterial3D).albedo_color
	_check("  a tint for each of the map's lights and no other, the day's V3's own, none brighter", SnowContact.POWDER_TINT.keys() == CityLight.LIGHTS.keys()
			and SnowContact.POWDER_TINT.day == plain and SnowContact.POWDER_TINT.values().all(func(c): return maxf(c.r, maxf(c.g, c.b)) <= 1.0))
	_use("medium")
	light.apply("dusk", false)
	_use("high")
	_check("  and powder put up later starts in the light that is on (%s)" % light.light, contact._puff.albedo_color.srgb_to_linear().is_equal_approx(SnowContact.POWDER_TINT[light.light]))


func _start_checks(ride: Node, contact: Node) -> void:
	var tracks: MultiMesh = contact.trail.multimesh
	var had := tracks.visible_instance_count
	ride.respawn(ride.checkpoint)
	await physics_frame
	await physics_frame
	var kept := tracks.visible_instance_count
	ride.start_run(ride.course_named(RUN))
	await physics_frame
	await physics_frame
	_check("a respawn keeps the tracks (%d, then %d), a restart is on fresh snow (%d)" % [had, kept, tracks.visible_instance_count],
			had > 300 and kept >= had and tracks.visible_instance_count == 0)


## Sends the rider over each surface and finds every groove on the collision it rode.
func _surface_checks(city: Node3D, ride: Node) -> void:
	var rider: CharacterBody3D = ride.rider
	ride.enter(ride.State.MENU)  # nobody to put the rider back on a course ...
	ride.hold_rider(ride.Hold.MENU, false)  # ... and it rides all the same
	ride.set_driver(ride.Driver.NONE)
	Features.set_course(city, "Kinnear Park slopestyle")
	var lip := Vector3(-2558.122, 208.502, -3465.228)
	var up_kicker := Vector3(sin(deg_to_rad(119.126)), 0.0, -cos(deg_to_rad(119.126)))
	for row in [["a side slope", _side_slope(city), Vector3.ZERO, 8.0, ""],
			["a bridge", Vector3(339.146, 53.93, 433.788), Vector3(-0.7976, 0.0, -0.6006), 6.0, "bridges"],
			# Past z -3539, where the ground it stands flush with at its shore end falls away under it.
			["a pier", Vector3(-3868.286, 7.543, -3545.0), Vector3(0.0, 0.0, -1.0), 8.0, "piers"],
			["a roof", Vector3(-7388.639, 16.727, -7282.063), Vector3(-0.842, 0.0, 0.539), 6.0, "Buildings"],
			["a kicker", lip - up_kicker * 8.0, up_kicker, 13.0, "Features"]]:
		var at: Vector3 = row[1]
		var way: Vector3 = row[2]
		if row[0] == "a side slope":
			way = _across(city, at)
		for kind in RIDE_KINDS:
			ride._use_profile(kind)
			await _surface_check(city, rider, row[0], kind, at, way, row[3], row[4])


func _surface_check(city: Node3D, rider: CharacterBody3D, what: String, kind: String, at: Vector3, way: Vector3, v: float, on: String) -> void:
	var space := city.get_world_3d().direct_space_state
	rider.place(at + Vector3.UP * 0.5, way)
	city.get_node("Ride").use_camera(city.get_node("Ride").chase, true)
	rider.set_physics_process(false)
	for i in 30:
		await physics_frame  # Terrain3D builds its collision round the camera
	var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3.0, at + Vector3.DOWN * 3.0, 1, [rider.get_rid()]))
	if not down.is_empty():
		rider.place(down.position + Vector3.UP * 0.05, way)
	rider.velocity = way * v
	rider.set_physics_process(true)
	_cuts.clear()
	for i in 60:
		await physics_frame
	var worst := Vector2(INF, -INF)
	var ours := 0
	var steep := 0.0
	for c in _cuts:
		var up: Vector3 = c.at.basis.y.normalized()
		var p: Vector3 = c.at.origin
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + up * 0.6, p - up * 0.6, 1, [rider.get_rid()]))
		if hit.is_empty():
			worst = Vector2(-INF, INF)
			continue
		var over := (p - hit.position as Vector3).dot(hit.normal)
		worst = Vector2(minf(worst.x, over), maxf(worst.y, over))
		steep = maxf(steep, rad_to_deg(acos(clampf(up.y, -1.0, 1.0))))
		if on == "" or on in String(hit.collider.get_path()):
			ours += 1
	_check("%s, %s: %d grooves, %d on it, %.3f to %.3f m over the collision, up to %.0f° of slope" % [what, kind, _cuts.size(), ours, worst.x, worst.y, steep],
			_cuts.size() >= 8 and ours >= _cuts.size() / 2 and worst.x > LIE_M.x and worst.y < LIE_M.y and (what != "a side slope" or steep > 15.0))


## Halfway along the first course's steepest 20 m, where a traverse stands across the slope.
func _side_slope(city: Node3D) -> Vector3:
	var terrain: Terrain3D = city.get_node("Terrain3D")
	var best := Vector3.ZERO
	var most := 0.0
	for c in city.get_node("Ride").courses:
		for i in range(0, c.points.size(), 10):
			var n: Vector3 = terrain.data.get_normal(c.points[i])
			var tilt := rad_to_deg(acos(clampf(n.y, -1.0, 1.0)))
			if tilt > most and tilt < 30.0:
				most = tilt
				best = c.points[i]
	return best


func _across(city: Node3D, at: Vector3) -> Vector3:
	var n: Vector3 = city.get_node("Terrain3D").data.get_normal(at)
	return Vector3(n.z, 0.0, -n.x).normalized()


## The V3 study lays its own tracks: the game's stand down for it and come back when it leaves.
func _study_checks(city: Node3D, ride: Node, contact: Node) -> void:
	var winter := Winter.new()
	city.add_child(winter)
	await winter.setup(city, ride.courses[0], 1, "morning")
	_check("the V3 study's tracks in place of the game's", not contact.is_on() and winter.plumes.size() == 2)
	_settings.apply()
	_check("  through a preset change", not contact.is_on())
	winter.free()
	_check("  and the game's again after it", contact.is_on())


func _check(what: String, cond: bool) -> bool:
	print("  %s: %s" % [what, "ok" if cond else "FAIL"])
	_ok = _ok and cond
	return cond
