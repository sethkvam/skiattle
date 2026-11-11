extends RefCounted
## The heli (task R3): H in a free-ride opens the map (scripts/map_overlay.gd), and a pick on it is a short flight
## and a drop. It is a scripted camera move and not a flight sim: nothing flies but the shot, and the rider waits
## out of sight until it is let go from the hover and falls as any rider falls.
##
## Finder answers where a drop may go. A pick on open ground takes the highest safe surface within NEARBY_M, which is
## how it elevates: a roof or a hilltop. A pick on a mark (a run start, a bus stop, a gate, the top of a lift) takes
## the mark, or the safe surface closest to it of the same sort: a mark on the ground stays on the ground, off the
## roof beside it. A pick with nothing safe near, as on the water, goes to the nearest street or piste. Flight is
## the shot. ride.gd holds the state, the flight and the keys; scripts/free_ride_mode.gd the phone, the boarding and the drop.

const Rider = preload("res://scripts/rider.gd")
const Survival = preload("res://scripts/survival.gd")

const DROP_CAP_M := Rider.EFH_CLEAN  # m a rider may fall from the door: McNeil et al.'s 1.5 m EFH, as the rider judges it
const DROP_M := 1.2         # m the door hovers over the surface; the fall comes out at 1.09 to 1.23 m of EFH (README)
const SAFE_SLOPE_DEG := 25.0  # under the 30 deg where slab avalanches start (avalanche.org), and Rider.LAND_TOL_DEG
const NEARBY_M := 150.0     # m round a pick that it looks, about 5 px of Seattle's map: a game value
const GRID_M := 8.0         # m between the places it reads: less than the clear ring's 14 m across, so no gap is missed
const FOOT_M := 3.0         # m round a place that must be the same surface: room to land on, away from a roof's edge
const FOOT_RAYS := 8
const ROTOR_R_M := 5.345    # m, the H125's 10.69 m main rotor (Airbus), the A-Star B3 North Cascade Heli flies
const CLEAR_M := 7.0        # m round the mast kept clear from the rotor up: the rotor and 1.65 m, for a tree's crown
const ROPE_M := 2.5         # m a lift's ropes run off its line (r50_export.py): they have no collider for a ray to meet
const ROTOR_OVER_DOOR_M := 2.8  # m from the door to the rotor: the H125's 3.34 m height (Rega) less the sill, an estimate
const SKY_M := 900.0        # m over the ground a ray starts: over the tallest roof and any tree
const BODY_RISE_M := 0.4    # m the body is lifted off the surface, testing that it fits: a 25 deg slope's rise under it, and more
const MARK_Y_M := 4.0       # m a mark may lie off what's under the sky there, before that's something else
const ROOF_M := 1.0         # m over the ground that a surface counts as a roof: Survival.ROOF_M

const CRUISE_MS := 70.0     # m/s, the H125's fast cruise of 252 km/h (Airbus): what the flight says it took
const TIME_SQUEEZE := 30.0  # how much shorter the shot is than the flight ...
const CRUISE_MIN_S := 2.0   # ... at least this ...
const CRUISE_MAX_S := 6.0   # ... and at most this
const CRUISE_CLEAR_M := 80.0  # m it flies over the highest thing on its way
const PATH_STEP_M := 100.0  # m between the readings of that
const PICKUP_S := 2.0       # s from the phone to on board
const HOVER_S := 1.0        # s in the hover, in which Terrain3D builds the ground (ride.gd's SHUTTLE_PAUSE_S is 0.5)
const HOVER_MAX_S := 3.0    # s it waits at most for something to land on
const HOVER_SLIDE_MS := 25.0  # m/s it slides over when its second look moves the drop
const CHECK_S := 0.8        # s into the hover it reads again, with the ground and trees built
const PICKUP_UP_M := 5.0    # m over the rider it picks up
const FROM_AWAY_M := 180.0  # m away it comes from
const FROM_UP_M := 60.0     # m up
## The ways in it tries, in order: from straight behind, then turned further round, each first at FROM_AWAY_M and
## FROM_UP_M (18 deg down), then 45 deg and 72 deg down over the same 190 m, so the pickup keeps its PICKUP_S and speed.
const WAYS_IN_DEG := [0.0, 45.0, -45.0, 90.0, -90.0, 135.0, -135.0]
const WAYS_DOWN_M := [[FROM_AWAY_M, FROM_UP_M], [134.2, 134.2], [FROM_UP_M, FROM_AWAY_M]]
const CABIN_R_M := 2.5      # m round the cabin kept clear on its way in: Machine's 1.6 x 1.7 x 4.2 m cabin fits in it ...
const CABIN_NEAR_M := 5.0   # ... till this far from the pickup, which a ray finishes: the rider may stand by a wall
const SIGHT_STEP_M := 20.0  # m between the ground's heights read under a line of sight, where its collider isn't built
## Where the pickup is watched from: on the rider's side of the machine, ahead of the pickup along the way in, at these
## m from it, nearest last for a narrow street, and turned off the way in by these degrees, PICKUP_CAM_UP_M over the
## pickup; and then from over the street. A spot must see the cabin at every physics frame of the pickup.
const PICKUP_CAM_M := [28.0, 22.0, 16.0]
const PICKUP_CAM_DEG := [40.0, -40.0, 75.0, -75.0, 10.0, -10.0]
const PICKUP_CAM_UP_M := 2.0  # 7 m over the street
const PICKUP_OVER_M := Vector2(10.0, 25.0)  # m back along the way in, and up
const PICKUP_LOOK := 0.3    # of the way from the machine to the rider the pickup's camera looks at: both in frame
const CAM_JOIN := 0.25      # of the cruise in which the camera goes from the pickup's spot to its place behind
const CAM_BACK_M := 40.0    # m behind it the camera flies ...
const CAM_UP_M := 16.0      # ... and over it ...
const CAM_SIDE_M := 10.0    # ... and to one side
const CAM_HOVER_M := 24.0   # m to one side in the hover
const CAM_HOVER_UP_M := 3.0
const CAM_CLEAR_M := 1.5    # m it stays over the ground
const FOV := 60.0
const LOCKED := "The heli opens with the city's goal"
const PROMPT := "Pick where the heli drops you"
const SKIP_KEY := "Space: skip the flight"

const LAND := 1
const WATER := 4

## A flight's phases, in order: the map up to pick on, the drop looked for, the machine in to the rider, the cruise,
## and the hover over the drop till the door opens. Flight._enter_phase() is the one place a flight's phase is written.
enum Phase { PICK, SEARCH, PICKUP, CRUISE, HOVER }


## A phase's name in lower case, for a file or a line.
static func phase_name(p: Phase) -> String:
	return Phase.keys()[p].to_lower()


## Where a drop may go on one map.
class Finder:
	var places
	var space: PhysicsDirectSpaceState3D
	var terrain: Node
	var trees: Node             # the trees' colliders (scripts/tree_collision.gd), or null
	var tried := 0              # places tried by the last find()
	var cancelled := false      # the ride ended while find() looked
	var _lifts := []            # each lift's line, [Vector2, Vector2], from its mark
	var _ray := PhysicsRayQueryParameters3D.new()
	var _shape := PhysicsShapeQueryParameters3D.new()
	var _cylinder := CylinderShape3D.new()

	func _init(ride) -> void:
		places = ride.free_ride_mode.free_places()
		space = ride.rider.get_world_3d().direct_space_state
		terrain = ride.terrain
		trees = ride.trees
		for m in places.marks:
			if m.kind == "lift":
				_lifts.append(m.line)
		_ray.collision_mask = LAND | WATER
		_shape.collision_mask = LAND | WATER
		_shape.shape = _cylinder

	## What a ray from the sky lands on at (x, z): {y, n, kind}, with kind "ground", "roof", or "" where nobody can
	## land: water, a lift, a tree, off the map.
	func top(x: float, z: float) -> Dictionary:
		var h: float = places.world.height(x, z)
		if is_nan(h) or h < places.sound_y:
			return {"y": h, "n": Vector3.UP, "kind": ""}
		_ray.from = Vector3(x, h + SKY_M, z)
		_ray.to = Vector3(x, h - 1.0, z)
		var hit := space.intersect_ray(_ray)
		var c: Object = hit.get("collider")
		var water: bool = c is CollisionObject3D and (c.collision_layer & WATER) != 0
		# Nothing built here yet but the ground: Terrain3D's collider follows the camera, and the Sound's lies under it.
		if hit.is_empty() or (water and Survival.CityWorld.sound_under(hit.position.y, h, places.sound_y)):
			return {"y": h, "n": Vector3.UP, "kind": "ground"}
		if water:
			return {"y": hit.position.y, "n": hit.normal, "kind": ""}
		var what := Rider.collider_name(c)
		if what == "TreeCollision" or what.begins_with("lifts"):
			return {"y": hit.position.y, "n": hit.normal, "kind": ""}
		return {"y": hit.position.y, "n": hit.normal, "kind": "roof" if hit.position.y > h + ROOF_M else "ground"}

	## A rider can land at (x, z), and a heli hover over it, or {}: {pos, kind, slope_deg}.
	func safe(x: float, z: float) -> Dictionary:
		return safe_on(x, z, top(x, z))

	func safe_on(x: float, z: float, t: Dictionary) -> Dictionary:
		if t.kind == "" or under_rope(x, z):
			return {}
		var y: float = t.y
		var steep := 0.0
		for i in FOOT_RAYS:
			var a := i * TAU / FOOT_RAYS
			var f: Dictionary = top(x + cos(a) * FOOT_M, z + sin(a) * FOOT_M)
			if f.kind != t.kind:  # a roof's edge, a lift, water, a tree
				return {}
			steep = maxf(steep, atan(absf(f.y - y) / FOOT_M))
		if t.kind == "ground":  # its collider may not be built yet, so its own triangles are read off its heights
			steep = maxf(steep, _ground_slope(x, y, z))
		if rad_to_deg(steep) > SAFE_SLOPE_DEG or t.n.y < cos(deg_to_rad(SAFE_SLOPE_DEG)):
			return {}
		# The body fits, a little off the surface, and the rotor's way down from the sky is clear.
		if _hits(Vector3(x, y + BODY_RISE_M, z), Rider.RADIUS * 1.5, 1.7):
			return {}
		var rotor_y := y + DROP_M + ROTOR_OVER_DOOR_M
		if _hits(Vector3(x, rotor_y, z), CLEAR_M, SKY_M):
			return {}
		# The ground has no collider until the camera's near, so its height is read round the ring too.
		for i in FOOT_RAYS:
			var a := i * TAU / FOOT_RAYS
			var h: float = places.world.height(x + cos(a) * CLEAR_M, z + sin(a) * CLEAR_M)
			if is_nan(h) or h > rotor_y:
				return {}
		return {"pos": Vector3(x, y, z), "kind": t.kind, "slope_deg": rad_to_deg(steep)}

	## Whether a heli over (x, z) would have a lift's ropes through its rotor on the way down.
	func under_rope(x: float, z: float) -> bool:
		var q := Vector2(x, z)
		for l in _lifts:
			if q.distance_to(Geometry2D.get_closest_point_to_segment(q, l[0], l[1])) < CLEAR_M + ROPE_M:
				return true
		return false

	## The slope of the steepest triangle the ground's grid could have here, rad: each way along its axes, it's the
	## steeper leg of the two that meet at (x, z). NaN, a hole beside it, counts as too steep.
	func _ground_slope(x: float, y: float, z: float) -> float:
		var s: float = terrain.vertex_spacing
		var w: float = places.world.height(x - s, z)
		var e: float = places.world.height(x + s, z)
		var n: float = places.world.height(x, z - s)
		var o: float = places.world.height(x, z + s)
		if is_nan(w) or is_nan(e) or is_nan(n) or is_nan(o):
			return PI / 2.0
		return atan(Vector2(maxf(absf(w - y), absf(e - y)), maxf(absf(n - y), absf(o - y))).length() / s)

	## Whether anything stands in an upright cylinder from foot up.
	func _hits(foot: Vector3, radius: float, height: float) -> bool:
		_cylinder.radius = radius
		_cylinder.height = height
		_shape.transform = Transform3D(Basis.IDENTITY, foot + Vector3.UP * height / 2.0)
		return not space.intersect_shape(_shape, 1).is_empty()

	## The places within NEARBY_M of (x, z) with something to land on: [{x, z, top}].
	func around(x: float, z: float) -> Array:
		var out := []
		var n := ceili(NEARBY_M / GRID_M)
		for j in range(-n, n + 1):
			for i in range(-n, n + 1):
				var q := Vector2(x + i * GRID_M, z + j * GRID_M)
				var d := q.distance_to(Vector2(x, z))
				if d > NEARBY_M:
					continue
				var t: Dictionary = top(q.x, q.y)
				if t.kind != "":
					out.append({"x": q.x, "z": q.y, "top": t, "m": d})
		return out

	## The first safe place of list, or {}.
	func first_safe(list: Array) -> Dictionary:
		for c in list:
			tried += 1
			var d: Dictionary = safe_on(c.x, c.z, c.top)
			if not d.is_empty():
				return d
		return {}

	## The highest safe surface within NEARBY_M of (x, z), or {}.
	func highest(x: float, z: float) -> Dictionary:
		var list := around(x, z)
		list.sort_custom(func(a, b): return a.top.y > b.top.y)
		return first_safe(list)

	## The safe surface closest to (x, z) within NEARBY_M, or {}: the same sort as what stands there at height y, a
	## roof or the ground, if there's one of those, or else any.
	func closest(x: float, z: float, y: float) -> Dictionary:
		var list := around(x, z)
		list.sort_custom(func(a, b): return a.m < b.m)
		var kind := "roof" if y > places.world.height(x, z) + ROOF_M else "ground"
		var d := first_safe(list.filter(func(c): return c.top.kind == kind))
		return d if not d.is_empty() else first_safe(list)

	## The safe surface a pick means, or {}: spot is the node the trees' colliders follow.
	func find(x: float, z: float, mark: Dictionary, spot: Node3D) -> Dictionary:
		tried = 0
		var at := Vector3(x, 0.0, z)
		var kind := ""
		var d := {}
		await _trees_at(at, spot)
		if cancelled or not is_instance_valid(spot):
			return {}
		if not mark.is_empty():
			var t: Dictionary = top(x, z)
			if t.kind != "" and absf(t.y - mark.pos.y) <= MARK_Y_M:
				d = safe_on(x, z, t)
			if d.is_empty():
				d = closest(x, z, mark.pos.y)
			kind = mark.kind
		else:
			d = highest(x, z)
		if d.is_empty():  # nothing safe near: the nearest street or piste, and what's safe round that
			var n: Dictionary = places.nearest(at)
			kind = n.kind
			await _trees_at(n.pos, spot)
			if cancelled or not is_instance_valid(spot):
				return {}
			d = closest(n.pos.x, n.pos.z, n.pos.y)
		if d.is_empty():  # the first run's start, the last place known to have a rider on it
			var first: Dictionary = places.marks[0]
			kind = first.kind
			await _trees_at(first.pos, spot)
			if cancelled or not is_instance_valid(spot):
				return {}
			d = closest(first.pos.x, first.pos.z, first.pos.y)
		if d.is_empty():
			return {}
		d.what = kind if kind != "" else ("roof" if d.kind == "roof" else "high ground")
		d.m = Vector2(d.pos.x, d.pos.z).distance_to(Vector2(x, z))
		d.dir = mark.get("dir", Vector3.ZERO)
		return d

	## The trees' colliders stand only round their target, and a ray sees them only after a physics frame.
	func _trees_at(p: Vector3, spot: Node3D) -> void:
		spot.global_position = p
		if trees:
			trees.target = spot
			trees.fill_now()
		var tree := spot.get_tree()
		await tree.physics_frame
		await tree.physics_frame


## The tops of a ski area's lifts, as marks on its map: the highest is named, as r50_export.py's summit view has it.
static func add_lifts(places) -> void:
	var path := "res://resorts/%s/manifest.json" % places.key
	if places.key == "seattle" or not FileAccess.file_exists(path):
		return
	var m = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not m is Dictionary or not m.has("lifts"):
		return
	var origin: Array = m.origin_utm10n
	var tops := []
	for l in m.lifts:
		var x: float = l.top_utm[0] - origin[0]
		var z: float = origin[1] - l.top_utm[1]
		var h: float = places.world.height(x, z)
		if not is_nan(h):
			var foot := Vector2(l.bottom_utm[0] - origin[0], origin[1] - l.bottom_utm[1])
			tops.append({"kind": "lift", "name": "Top of %s" % l.name, "pos": Vector3(x, h, z), "dir": Vector3.ZERO, "major": false,
					"line": [foot, Vector2(x, z)]})
	tops.sort_custom(func(a, b): return a.pos.y > b.pos.y)
	if not tops.is_empty():
		tops[0].major = true
	places.marks.append_array(tops)


## The heli itself: an H125's size in boxes, its rotor turning, and off when the rider is out.
class Machine extends Node3D:
	const BLADE_RPM := 390.0  # a game value: it only has to blur
	const LEAVE_S := 4.0
	var _rotor: Node3D
	var _leaving := -1.0
	var _way := Vector3.FORWARD

	func _ready() -> void:
		name = "Heli"
		var paint := StandardMaterial3D.new()
		paint.albedo_color = Color(0.72, 0.09, 0.08)
		var dark := StandardMaterial3D.new()
		dark.albedo_color = Color(0.08, 0.08, 0.1)
		# The door's sill is at this node's origin; forward is -z, as look_at has it.
		_box(Vector3(1.6, 1.7, 4.2), Vector3(0.0, 0.85, 0.3), paint)
		_box(Vector3(0.35, 0.45, 5.6), Vector3(0.0, 1.5, 4.4), paint)
		_box(Vector3(0.12, 1.5, 0.8), Vector3(0.0, 2.0, 7.0), paint)
		_box(Vector3(2.0, 0.08, 0.5), Vector3(0.0, 1.4, 5.8), paint)
		_box(Vector3(0.08, 0.08, 3.6), Vector3(0.95, -0.3, 0.3), dark)
		_box(Vector3(0.08, 0.08, 3.6), Vector3(-0.95, -0.3, 0.3), dark)
		_box(Vector3(2.0, 0.08, 0.08), Vector3(0.0, -0.1, -0.7), dark)
		_box(Vector3(2.0, 0.08, 0.08), Vector3(0.0, -0.1, 1.3), dark)
		_box(Vector3(0.25, ROTOR_OVER_DOOR_M - 1.7, 0.25), Vector3(0.0, (ROTOR_OVER_DOOR_M + 1.7) / 2.0, 0.3), dark)
		_rotor = Node3D.new()
		_rotor.position = Vector3(0.0, ROTOR_OVER_DOOR_M, 0.3)
		add_child(_rotor)
		for a in 3:
			var b := _box(Vector3(ROTOR_R_M, 0.04, 0.3), Vector3.ZERO, dark, _rotor)
			b.rotation.y = a * TAU / 3.0
			b.position = Vector3(cos(a * TAU / 3.0), 0.0, -sin(a * TAU / 3.0)) * ROTOR_R_M / 2.0

	func _box(size: Vector3, at: Vector3, m: Material, to: Node3D = self) -> MeshInstance3D:
		var i := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = size
		i.mesh = box
		i.material_override = m
		i.position = at
		to.add_child(i)
		return i

	func leave(way: Vector3) -> void:
		_leaving = 0.0
		_way = way

	func _physics_process(delta: float) -> void:
		_rotor.rotate_y(BLADE_RPM / 60.0 * TAU * delta)
		if _leaving < 0.0:
			return
		_leaving += delta
		global_position += (_way * minf(_leaving * 12.0, CRUISE_MS) + Vector3.UP * minf(_leaving * 8.0, 15.0)) * delta
		if _leaving > LEAVE_S:
			queue_free()


## One flight, from the phone to the rider let go, through its Phase. ride.gd makes it as the map opens, hands it the
## pick (go()), and ticks it in State.HELI.
class Flight:
	var ride
	var sky: Finder
	var drop := {}              # what Finder found: {pos, kind, what, m, dir, slope_deg}
	var phase := Phase.PICK     # written only by _enter_phase()
	var flight_m := 0.0
	var moved_m := 0.0          # m the hover's second look moved the drop
	var shot := {}              # how the pickup's shot was set up: {turn_deg, down_deg, cam, seen, looks, clear, tried, sights, ms}
	var cam: Camera3D
	var machine: Machine
	var hud: Control            # the flight's line and its key, while the riding HUD is down (ride.gd's ENTER)
	var _line: Label
	var _key: Label
	var _t := 0.0
	var _checked := false
	var _spot: Node3D           # where the trees' colliders follow
	var _from := Vector3.ZERO   # where it picks up
	var _to := Vector3.ZERO     # the door over the drop
	var _dir := Vector3.FORWARD
	var _away := Vector3.ZERO   # where it comes in from
	var _pick_cam := Vector3.ZERO  # where the pickup is watched from
	var _pick_seen := false     # a spot was found; else the pickup's camera is the cruise's, pulled in front of what's between
	var _cruise_y := 0.0
	var _cruise_s := CRUISE_MIN_S
	var _look0 := Vector3.ZERO
	var _facing := Vector3.ZERO
	var _pick := Vector2.ZERO
	var _mark_dir := Vector3.ZERO
	var _delta := 0.0
	var _cast := PhysicsShapeQueryParameters3D.new()
	var _ball := SphereShape3D.new()

	func _init(r) -> void:
		ride = r
		sky = Finder.new(r)
		_cast.shape = _ball
		_cast.collision_mask = LAND

	## The shot has begun: the machine is on its way in.
	func flying() -> bool:
		return phase >= Phase.PICKUP

	## From the pick {x, z, mark}: finds where it goes, then starts the shot, or gives up.
	func go(p: Dictionary) -> void:
		_enter_phase(Phase.SEARCH)
		var root: Node = ride.get_parent()
		_spot = Node3D.new()
		_spot.name = "HeliSpot"
		root.add_child(_spot)
		_facing = ride.free_ride_mode.free_body().heading  # the walker's, waiting on foot
		_pick = Vector2(p.x, p.z)
		_mark_dir = p.mark.get("dir", Vector3.ZERO)
		var t0 := Time.get_ticks_usec()
		var d: Dictionary = await sky.find(p.x, p.z, p.mark, _spot)
		if sky.cancelled or not is_instance_valid(ride) or ride.heli != self:  # the ride ended while it looked
			for n in [_spot, hud]:
				if is_instance_valid(n):
					n.queue_free()  # not stopped, only no longer wanted
			return
		if d.is_empty():
			ride.free_ride_mode.heli_failed()
			stop()
			return
		d.search_ms = (Time.get_ticks_usec() - t0) / 1000.0
		d.tried = sky.tried
		drop = d
		var r: CharacterBody3D = ride.free_ride_mode.free_body()
		_from = r.global_position + Vector3.UP * PICKUP_UP_M
		_look0 = r.global_position + Vector3.UP * 1.2
		_set_drop()
		var way := Vector2(_to.x - _from.x, _to.z - _from.z)
		flight_m = way.length()
		_dir = Vector3(way.x, 0.0, way.y).normalized() if flight_m > 1.0 else r.heading
		_cruise_y = _path_top() + CRUISE_CLEAR_M
		_cruise_s = clampf(flight_m / CRUISE_MS / TIME_SQUEEZE, CRUISE_MIN_S, CRUISE_MAX_S)
		_enter_phase(Phase.PICKUP)

	## The one place phase is written, with what each phase starts with: its line and key; for the pickup the machine,
	## the camera and where both go; from the cruise on the rider out of sight, aboard from the skis or on foot; for
	## the hover the door over the drop and its second look to come.
	func _enter_phase(p: Phase) -> void:
		phase = p
		_t = 0.0
		if p >= Phase.CRUISE:
			ride.free_ride_mode.free_body().visible = false
		match p:
			Phase.SEARCH:
				_show("Heli: looking for a place to drop", "")
			Phase.PICKUP:
				var t0 := Time.get_ticks_usec()
				_set_shot()
				shot.ms = (Time.get_ticks_usec() - t0) / 1000.0
				var root: Node = ride.get_parent()
				machine = Machine.new()
				root.add_child(machine)
				cam = Camera3D.new()
				cam.name = "HeliCamera"
				cam.far = ride.chase.far
				cam.fov = FOV
				root.add_child(cam)
				ride.use_camera(cam)
				_pickup()
				_show(_say(flight_m), SKIP_KEY)
			Phase.HOVER:
				_checked = false
				_pose(_to)
				_show("Heli: over %s, the door opens" % _about(), "")

	## Where the door goes for the drop as it stands, and what it faces.
	func _set_drop() -> void:
		var q: Vector3 = drop.pos
		_to = q + Vector3.UP * DROP_M
		_spot.global_position = q
		if drop.get("dir", Vector3.ZERO) == Vector3.ZERO:
			drop.dir = sky.places.downhill(q.x, q.z, _facing) if drop.kind == "ground" else _facing

	## The line for left_m still to fly, at the H125's cruise.
	func _say(left_m: float) -> String:
		return "Heli: %.1f km to %s, %d s at 252 km/h" % [left_m / 1000.0, _about(), roundi(left_m / CRUISE_MS)]

	func _about() -> String:
		return {"run": "a run's start", "stop": "a bus stop", "gate": "an event's gate", "lift": "the top of the lift"}.get(drop.what, "the %s" % drop.what)

	## The flight's line at the top, where the clock stands, and its key on the bottom line, where the legend does.
	func _show(line: String, key: String) -> void:
		if hud == null:
			hud = Control.new()
			hud.name = "HeliHud"
			hud.set_anchors_preset(Control.PRESET_FULL_RECT)
			hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ride.hud.add_child(hud)
			_line = ride.hud.label(hud, 30, Vector2.ZERO)
			_line.set_anchors_preset(Control.PRESET_CENTER_TOP)
			_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_line.offset_left = -600
			_line.offset_right = 600
			_line.offset_top = 16
			_key = ride.hud.label(hud, 16, Vector2.ZERO)
			_key.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
			_key.grow_vertical = Control.GROW_DIRECTION_BEGIN
			_key.offset_left = 24
			_key.offset_top = -16
			_key.offset_bottom = -16
		_line.text = line
		_key.text = key

	## The highest thing along the way, m.
	func _path_top() -> float:
		var top := maxf(_from.y, _to.y)
		var n := maxi(ceili(flight_m / PATH_STEP_M), 1)
		for i in n + 1:
			var q := _from.lerp(_to, float(i) / n)
			var t: Dictionary = sky.top(q.x, q.z)
			if not is_nan(t.y):
				top = maxf(top, t.y)
		return top

	## Where it comes in from and where that's watched from. Of the ways in (WAYS_IN_DEG, WAYS_DOWN_M), the first with
	## nothing in its cabin's way and a camera spot that sees the cabin at every physics frame of the pickup, with
	## nothing between. With none, the way and spot that see it most, a clear way first; and with no spot at all, the
	## cruise's place behind the pickup, pulled in front of what's between as the cruise's camera is.
	func _set_shot() -> void:
		_away = _from - _dir * FROM_AWAY_M + Vector3.UP * FROM_UP_M
		_pick_cam = _from + _cruise_cam()
		_pick_seen = false
		var looks := int(PICKUP_S * Engine.physics_ticks_per_second) + 1
		shot = {"turn_deg": 0.0, "down_deg": rad_to_deg(atan2(FROM_UP_M, FROM_AWAY_M)), "cam": "behind, pulled in", "seen": 0, "looks": looks,
				"clear": false, "tried": 0, "sights": 0}
		var best := -1
		for turn: float in WAYS_IN_DEG:
			var back := -_dir.rotated(Vector3.UP, deg_to_rad(turn))
			for down: Array in WAYS_DOWN_M:
				var away: Vector3 = _from + back * down[0] + Vector3.UP * down[1]
				var clear := _clear_way(away)
				var bonus := 1 if clear else 0
				for c: Dictionary in _pickup_cams(away):
					shot.tried += 1
					var seen := _sees(c.at, away, looks, (best - bonus) / 2 + 1)
					if seen * 2 + bonus > best:
						best = seen * 2 + bonus
						_away = away
						_pick_cam = c.at
						_pick_seen = true
						shot.merge({"turn_deg": turn, "down_deg": rad_to_deg(atan2(down[1], down[0])), "cam": c.name, "seen": seen, "clear": clear}, true)
					if best == looks * 2 + 1:
						return

	## The spots a pickup coming in from away may be watched from, in PICKUP_CAM_M's and PICKUP_CAM_DEG's order,
	## [{at, name}]: each over the ground, in the open with the pickup, and touching nothing.
	func _pickup_cams(away: Vector3) -> Array:
		var come := _level(_from - away)
		var side := come.cross(Vector3.UP)
		var out := []
		for m: float in PICKUP_CAM_M:
			for a: float in PICKUP_CAM_DEG:
				var c := _from + (come * cos(deg_to_rad(a)) + side * sin(deg_to_rad(a))) * m + Vector3.UP * PICKUP_CAM_UP_M
				if _spot_ok(c):
					out.append({"at": c, "name": "%+.0f deg off its way, %.0f m" % [a, m]})
		var over := _from - come * PICKUP_OVER_M.x + Vector3.UP * PICKUP_OVER_M.y
		if _spot_ok(over):
			out.append({"at": over, "name": "over the street"})
		return out

	func _spot_ok(c: Vector3) -> bool:
		var h: float = sky.places.world.height(c.x, c.z)
		if is_nan(h) or c.y < h + CAM_CLEAR_M or not _open(_from, c):
			return false
		_ball.radius = 1.0
		_cast.transform = Transform3D(Basis.IDENTITY, c)
		_cast.motion = Vector3.ZERO
		return sky.space.intersect_shape(_cast, 1).is_empty()

	## At how many of the pickup's looks frames the camera at c sees the cabin coming in from away: every 4th frame from
	## the far end first, then those between, so that a spot that misses shows it soon; it stops once it can't reach need.
	func _sees(c: Vector3, away: Vector3, looks: int, need: int) -> int:
		var n := 0
		var read := 0
		for first in 4:
			for i in range(first, looks, 4):
				if n + looks - read < need:
					return n
				read += 1
				shot.sights += 1
				if _open(c, _cabin(away.lerp(_from, smoothstep(0.0, 1.0, float(i) / (looks - 1))))):
					n += 1
		return n

	## Whether the cabin can come in from away to the pickup with nothing in its way: a ball round it to CABIN_NEAR_M
	## off, then a ray, since any way in meets what stands beside the pickup there.
	func _clear_way(away: Vector3) -> bool:
		var near := _cabin(_from) + (away - _from).normalized() * CABIN_NEAR_M
		_ball.radius = CABIN_R_M
		_cast.transform = Transform3D(Basis.IDENTITY, _cabin(away))
		_cast.motion = near - _cabin(away)
		var safe: PackedFloat32Array = sky.space.cast_motion(_cast)
		return safe[0] >= 1.0 and _over_ground(_cabin(away), near, CABIN_R_M) and _open(near, _cabin(_from))

	## Nothing between a and b: no collider, and the ground under the line, read off its heights where its collider
	## isn't built yet.
	func _open(a: Vector3, b: Vector3) -> bool:
		var ray := PhysicsRayQueryParameters3D.create(a, b, LAND)
		return sky.space.intersect_ray(ray).is_empty() and _over_ground(a, b, 0.0)

	func _over_ground(a: Vector3, b: Vector3, room: float) -> bool:
		var n := maxi(ceili(a.distance_to(b) / SIGHT_STEP_M), 1)
		for i in n + 1:
			var q := a.lerp(b, float(i) / n)
			var h: float = sky.places.world.height(q.x, q.z)
			if not is_nan(h) and q.y < h + room:
				return false
		return true

	## Skips what's left of the flight, for the player who's seen it, and for a test.
	func skip() -> void:
		if phase == Phase.PICKUP or phase == Phase.CRUISE:
			_enter_phase(Phase.HOVER)

	func tick(delta: float) -> void:
		if not flying():
			return
		_t += delta
		_delta = delta
		match phase:
			Phase.PICKUP:
				_pickup()
			Phase.CRUISE:
				_cruise()
			Phase.HOVER:
				_hover()
		if phase == Phase.CRUISE:
			_line.text = _say(Vector2(machine.global_position.x - _to.x, machine.global_position.z - _to.z).length())

	## In from away, turning from the way it comes to the way it goes over the last of it, watched from the pickup's spot.
	func _pickup() -> void:
		var f := smoothstep(0.0, 1.0, _t / PICKUP_S)
		_pose(_away.lerp(_from, f), _level(_from - _away).slerp(_dir, smoothstep(0.6, 1.0, f)))
		var look := _cabin(machine.global_position).lerp(_look0, PICKUP_LOOK)
		if _pick_seen:
			cam.global_position = _pick_cam
			cam.look_at(look, Vector3.UP)
		else:
			_shoot(_pick_cam, look)
		if _t >= PICKUP_S:
			_enter_phase(Phase.CRUISE)

	func _cruise() -> void:
		var f := minf(_t / _cruise_s, 1.0)
		var along := smoothstep(0.2, 0.8, f)
		var y := lerpf(_from.y, _cruise_y, smoothstep(0.0, 0.2, f)) if f < 0.5 else lerpf(_to.y, _cruise_y, 1.0 - smoothstep(0.8, 1.0, f))
		var q := _from.lerp(_to, along)
		q.y = y
		_pose(q)
		_shoot(_pick_cam.lerp(q + _cruise_cam(), smoothstep(0.0, CAM_JOIN, f)), q)
		if f >= 1.0:
			_enter_phase(Phase.HOVER)

	func _hover() -> void:
		var f := smoothstep(0.0, 1.0, _t / HOVER_S)
		_pose(machine.global_position.move_toward(_to, HOVER_SLIDE_MS * _delta))  # the second look can move it
		var at: Vector3 = machine.global_position
		_shoot(at + _cruise_cam().lerp(_dir.cross(Vector3.UP) * CAM_HOVER_M + Vector3.UP * CAM_HOVER_UP_M, f), at + Vector3.UP * 0.5)
		if not _checked and _t >= CHECK_S:
			_checked = true
			_look_again()
		if _t >= HOVER_S and ((_built() and machine.global_position.distance_to(_to) < 0.1) or _t >= HOVER_MAX_S):
			_let_go()

	## With the ground and the trees here built, whether the drop still stands up, or the closest that does.
	func _look_again() -> void:
		var q: Vector3 = drop.pos
		if not sky.safe(q.x, q.z).is_empty():
			return
		var d: Dictionary = sky.closest(q.x, q.z, q.y)
		if d.is_empty():
			return
		moved_m = d.pos.distance_to(q)
		drop.pos = d.pos
		drop.kind = d.kind
		drop.slope_deg = d.slope_deg
		drop.m = Vector2(d.pos.x, d.pos.z).distance_to(_pick)
		drop.dir = _mark_dir  # a downhill read at the old place doesn't hold at the new one
		_set_drop()

	func _built() -> bool:
		var q: Vector3 = drop.pos
		var ray := PhysicsRayQueryParameters3D.create(q + Vector3.UP * 3.0, q + Vector3.DOWN * 3.0, LAND)
		return not sky.space.intersect_ray(ray).is_empty()

	func _let_go() -> void:
		machine.leave(_dir)
		for n in [cam, _spot, hud]:
			if is_instance_valid(n):
				n.queue_free()
		ride.free_ride_mode.heli_dropped(self)

	## The machine at q, facing way (the way it flies, if none).
	func _pose(q: Vector3, way := Vector3.ZERO) -> void:
		machine.global_position = q
		machine.look_at(q + (way if way != Vector3.ZERO else _dir) * 10.0, Vector3.UP)

	## The middle of the cabin of a machine whose door is at q.
	func _cabin(q: Vector3) -> Vector3:
		return q + Vector3.UP * 0.85

	func _level(v: Vector3) -> Vector3:
		return Vector3(v.x, 0.0, v.z).normalized()

	func _cruise_cam() -> Vector3:
		return -_dir * CAM_BACK_M + Vector3.UP * CAM_UP_M + _dir.cross(Vector3.UP) * CAM_SIDE_M

	## The camera at want looking at look, pulled in front of anything between, and over the ground.
	func _shoot(want: Vector3, look: Vector3) -> void:
		var ray := PhysicsRayQueryParameters3D.create(look, want, LAND)
		var hit: Dictionary = sky.space.intersect_ray(ray)
		var at: Vector3 = want if hit.is_empty() else hit.position + (look - hit.position).normalized() * 0.4
		var h: float = sky.places.world.height(at.x, at.z)
		if not is_nan(h):
			at.y = maxf(at.y, h + CAM_CLEAR_M)
		cam.global_position = at
		if at.distance_to(look) > 0.1:
			cam.look_at(look, Vector3.UP)

	## The ride ended with it in the air, or before: nothing of it stays.
	func stop() -> void:
		sky.cancelled = true  # a go() still waiting on find() may or may not resume: a RefCounted's coroutines die with it
		for n in [machine, cam, _spot, hud]:
			if is_instance_valid(n):
				n.queue_free()
