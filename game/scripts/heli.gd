extends RefCounted
## Scripted helicopter drop system for free-ride mode.
##
## Pressing H in free-ride opens the map overlay (`scripts/map_overlay.gd`), and picking a
## destination triggers a short scripted camera flight and drop. Nothing simulates flight physics:
## the helicopter and camera animate along a planned path while the rider waits out of sight until
## released from the hover.
##
## `Finder` locates a safe landing surface near the pick. Open-ground picks choose the highest safe
## surface within `NEARBY_M` (such as a roof or hilltop). Picks on map marks (run starts, bus stops,
## event gates, or lift tops) stay on the same surface kind as the mark so ground marks do not jump
## onto nearby roofs. Picks over unsafe areas such as water fall back to the nearest street or piste,
## and then to the first run start. `Flight` runs the camera sequence, `ride.gd` holds flight state
## and input routing, and `scripts/free_ride_mode.gd` owns the phone flow, boarding, and drop.

const Rider = preload("res://scripts/rider.gd")
const Look = preload("res://scripts/look.gd")
const Survival = preload("res://scripts/survival.gd")

## Maximum allowed equivalent fall height (m) from the helicopter door, matching clean landing tolerance.
const DROP_CAP_M := Rider.EFH_CLEAN
## Hover height (m) of the door sill above the landing surface, yielding 1.09 to 1.23 m EFH.
const DROP_M := 1.2
## Maximum safe landing slope in degrees, below both the 30 deg slab-avalanche threshold and `Rider.LAND_TOL_DEG`.
const SAFE_SLOPE_DEG := 25.0
## Search radius (m) around a map pick, roughly 5 pixels on the Seattle map.
const NEARBY_M := 150.0
## Grid spacing (m) for candidate drop samples, narrower than the 14 m rotor clearance diameter.
const GRID_M := 8.0
## Footprint radius (m) around a candidate drop that must share the same surface kind and safe slope.
const FOOT_M := 3.0
## Number of radial footprint samples checked around each candidate landing spot.
const FOOT_RAYS := 8
## Main rotor radius (m), matching the Airbus H125 (10.69 m diameter).
const ROTOR_R_M := 5.345
## Horizontal clearance radius (m) kept free around the rotor mast, including tree-crown margin.
const CLEAR_M := 7.0
## Lateral buffer (m) added around ski-lift lines where uncollided haul ropes hang.
const ROPE_M := 2.5
## Height (m) from the door sill up to the main rotor hub, estimated from the H125's 3.34 m height.
const ROTOR_OVER_DOOR_M := 2.8
## Vertical offset (m) above terrain where sky-down surface rays start, clearing all roofs and trees.
const SKY_M := 900.0
## Lift offset (m) applied to the rider-fit test cylinder so slopes up to 25 deg do not clip its base.
const BODY_RISE_M := 0.4
## Maximum vertical gap (m) between a map mark and the sky-ray surface before treating it as a different surface.
const MARK_Y_M := 4.0
## Height (m) above terrain at which a hit surface is classified as a roof, matching `Survival.ROOF_M`.
const ROOF_M := 1.0

## Cruise airspeed (m/s) reported on the HUD, matching the Airbus H125 fast cruise of 252 km/h.
const CRUISE_MS := 70.0
## Compression factor converting real H125 flight time into on-screen cruise duration.
const TIME_SQUEEZE := 30.0
## Minimum on-screen cruise duration in seconds.
const CRUISE_MIN_S := 2.0
## Maximum on-screen cruise duration in seconds.
const CRUISE_MAX_S := 6.0
## Vertical clearance (m) flown above the highest obstacle sampled along the cruise path.
const CRUISE_CLEAR_M := 80.0
## Horizontal sampling interval (m) when finding the highest obstacle along the cruise path.
const PATH_STEP_M := 100.0
## Duration (s) of the approach and pickup sequence.
const PICKUP_S := 2.0
## Minimum hover duration (s) before release, giving Terrain3D time to build local ground collision.
const HOVER_S := 1.0
## Maximum hover wait (s) before forcing release even if terrain collision has not appeared.
const HOVER_MAX_S := 3.0
## Slide speed (m/s) used when the hover re-check adjusts the drop location.
const HOVER_SLIDE_MS := 25.0
## Elapsed hover time (s) at which the drop is re-checked with local ground and trees loaded.
const CHECK_S := 0.8
## Pickup hover height (m) above the waiting rider.
const PICKUP_UP_M := 5.0
## Default horizontal approach distance (m) for the pickup flight.
const FROM_AWAY_M := 180.0
## Default vertical approach offset (m) for the pickup flight.
const FROM_UP_M := 60.0
## Approach yaw offsets (deg) tried in order when choosing an unobstructed pickup path.
const WAYS_IN_DEG := [0.0, 45.0, -45.0, 90.0, -90.0, 135.0, -135.0]
## Approach [horizontal, vertical] offsets (m) preserving the 190 m approach distance at 18, 45, and 72 deg descent.
const WAYS_DOWN_M := [[FROM_AWAY_M, FROM_UP_M], [134.2, 134.2], [FROM_UP_M, FROM_AWAY_M]]
## Sphere-cast clearance radius (m) enclosing the 1.6 x 1.7 x 4.2 m cabin during approach checks.
const CABIN_R_M := 2.5
## Distance (m) from the pickup point where sphere-casting stops and a ray completes the clearance check.
const CABIN_NEAR_M := 5.0
## Horizontal step (m) when checking line-of-sight clearance against unbuilt terrain height data.
const SIGHT_STEP_M := 20.0
## Candidate camera distances (m) from the pickup point, ordered farthest to nearest for narrow streets.
const PICKUP_CAM_M := [28.0, 22.0, 16.0]
## Candidate camera azimuth offsets (deg) off the approach heading for pickup framing.
const PICKUP_CAM_DEG := [40.0, -40.0, 75.0, -75.0, 10.0, -10.0]
## Camera height (m) above the pickup point (7 m above street level).
const PICKUP_CAM_UP_M := 2.0
## Fallback overhead pickup camera offset as Vector2(back_along_approach_m, up_m).
const PICKUP_OVER_M := Vector2(10.0, 25.0)
## Interpolation factor from helicopter cabin toward the rider for the pickup camera look target.
const PICKUP_LOOK := 0.3
## Fraction of the cruise during which the camera blends from the pickup position to the chase offset.
const CAM_JOIN := 0.25
## Cruise camera offset (m) behind the helicopter.
const CAM_BACK_M := 40.0
## Cruise camera offset (m) above the helicopter.
const CAM_UP_M := 16.0
## Cruise camera lateral offset (m) to one side of the helicopter.
const CAM_SIDE_M := 10.0
## Hover camera lateral offset (m) to the side of the helicopter.
const CAM_HOVER_M := 24.0
## Hover camera vertical offset (m) above the helicopter.
const CAM_HOVER_UP_M := 3.0
## Minimum camera height (m) maintained above terrain elevation.
const CAM_CLEAR_M := 1.5
## Field of view (deg) used by the flight camera.
const FOV := 60.0
## HUD message shown when the player attempts to call the helicopter before unlocking it.
const LOCKED := "The heli opens with the city's goal"
## Map overlay prompt shown while choosing a helicopter drop destination.
const PROMPT := "Pick where the heli drops you"
## Bottom-left HUD hint shown during skippable flight phases.
const SKIP_KEY := "Space: skip the flight"

## Physics collision layer bit for solid terrain, buildings, and trees.
const LAND := 1
## Physics collision layer bit for water surfaces.
const WATER := 4

## Ordered phases of a helicopter flight, from map selection through drop release.
## `Flight._enter_phase()` is the single writer for phase transitions.
enum Phase { PICK, SEARCH, PICKUP, CRUISE, HOVER }


## Returns the lowercase name of flight phase `p` for logs and screenshot filenames.
static func phase_name(p: Phase) -> String:
	return Phase.keys()[p].to_lower()


## Locates valid helicopter drop points on the active map.
class Finder:
	## Map places directory from `free_ride_mode.free_places()`.
	var places
	## Physics space used for surface rays and clearance shape queries.
	var space: PhysicsDirectSpaceState3D
	## Active Terrain3D node used to query vertex spacing for slope checks.
	var terrain: Node
	## Streamed tree collision manager (`scripts/tree_collision.gd`), or null if absent.
	var trees: Node
	## Count of candidate grid spots evaluated during the most recent `find()` call.
	var tried := 0
	## Set to true if the flight is aborted while an asynchronous `find()` is in progress.
	var cancelled := false
	var _lifts := []
	var _ray := PhysicsRayQueryParameters3D.new()
	var _shape := PhysicsShapeQueryParameters3D.new()
	var _cylinder := CylinderShape3D.new()

	## Initializes a drop finder bound to the physics space, terrain, trees, and lift lines of `ride`.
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

	## Casts downward from the sky at `(x, z)` and returns `{y, n, kind}`.
	## `kind` is `"ground"`, `"roof"`, or `""` when the spot is unlandable (water, lift, tree, or off-map).
	func top(x: float, z: float) -> Dictionary:
		var h: float = places.world.height(x, z)
		if is_nan(h) or h < places.sound_y:
			return {"y": h, "n": Vector3.UP, "kind": ""}
		_ray.from = Vector3(x, h + SKY_M, z)
		_ray.to = Vector3(x, h - 1.0, z)
		var hit := space.intersect_ray(_ray)
		var c: Object = hit.get("collider")
		var water: bool = c is CollisionObject3D and (c.collision_layer & WATER) != 0
		# Terrain3D builds collision around the camera, while the Sound plane sits beneath it.
		if hit.is_empty() or (water and Survival.CityWorld.sound_under(hit.position.y, h, places.sound_y)):
			return {"y": h, "n": Vector3.UP, "kind": "ground"}
		if water:
			return {"y": hit.position.y, "n": hit.normal, "kind": ""}
		var what := Rider.collider_name(c)
		if what == "TreeCollision" or what.begins_with("lifts"):
			return {"y": hit.position.y, "n": hit.normal, "kind": ""}
		return {"y": hit.position.y, "n": hit.normal, "kind": "roof" if hit.position.y > h + ROOF_M else "ground"}

	## Tests whether `(x, z)` is safe for a rider landing and helicopter hover.
	## Returns `{pos, kind, slope_deg}` when safe, or `{}` otherwise.
	func safe(x: float, z: float) -> Dictionary:
		return safe_on(x, z, top(x, z))

	## Validates a pre-sampled `top()` result `t` at `(x, z)` for slope, footprint, body fit, and rotor clearance.
	## Returns `{pos, kind, slope_deg}` when safe, or `{}` otherwise.
	func safe_on(x: float, z: float, t: Dictionary) -> Dictionary:
		if t.kind == "" or under_rope(x, z):
			return {}
		var y: float = t.y
		var steep := 0.0
		for i in FOOT_RAYS:
			var a := i * TAU / FOOT_RAYS
			var f: Dictionary = top(x + cos(a) * FOOT_M, z + sin(a) * FOOT_M)
			if f.kind != t.kind:
				return {}
			steep = maxf(steep, atan(absf(f.y - y) / FOOT_M))
		if t.kind == "ground":
			# Terrain collision may not be loaded yet, so check heightmap grid triangles directly.
			steep = maxf(steep, _ground_slope(x, y, z))
		if rad_to_deg(steep) > SAFE_SLOPE_DEG or t.n.y < cos(deg_to_rad(SAFE_SLOPE_DEG)):
			return {}
		if _hits(Vector3(x, y + BODY_RISE_M, z), Rider.RADIUS * 1.5, 1.7):
			return {}
		var rotor_y := y + DROP_M + ROTOR_OVER_DOOR_M
		if _hits(Vector3(x, rotor_y, z), CLEAR_M, SKY_M):
			return {}
		# Check terrain heights around the rotor ring in case local ground collision is unbuilt.
		for i in FOOT_RAYS:
			var a := i * TAU / FOOT_RAYS
			var h: float = places.world.height(x + cos(a) * CLEAR_M, z + sin(a) * CLEAR_M)
			if is_nan(h) or h > rotor_y:
				return {}
		return {"pos": Vector3(x, y, z), "kind": t.kind, "slope_deg": rad_to_deg(steep)}

	## Returns true if hovering over `(x, z)` would intersect a ski lift's haul-rope corridor.
	func under_rope(x: float, z: float) -> bool:
		var q := Vector2(x, z)
		for l in _lifts:
			if q.distance_to(Geometry2D.get_closest_point_to_segment(q, l[0], l[1])) < CLEAR_M + ROPE_M:
				return true
		return false

	## Returns the steepest terrain-grid triangle slope (rad) adjacent to `(x, y, z)`, or PI / 2 near a hole.
	func _ground_slope(x: float, y: float, z: float) -> float:
		var s: float = terrain.vertex_spacing
		var w: float = places.world.height(x - s, z)
		var e: float = places.world.height(x + s, z)
		var n: float = places.world.height(x, z - s)
		var o: float = places.world.height(x, z + s)
		if is_nan(w) or is_nan(e) or is_nan(n) or is_nan(o):
			return PI / 2.0
		return atan(Vector2(maxf(absf(w - y), absf(e - y)), maxf(absf(n - y), absf(o - y))).length() / s)

	## Returns true if any land or water collider overlaps an upright cylinder starting at `foot`.
	func _hits(foot: Vector3, radius: float, height: float) -> bool:
		_cylinder.radius = radius
		_cylinder.height = height
		_shape.transform = Transform3D(Basis.IDENTITY, foot + Vector3.UP * height / 2.0)
		return not space.intersect_shape(_shape, 1).is_empty()

	## Samples candidate landable points on a `GRID_M` grid within `NEARBY_M` of `(x, z)`.
	## Returns an array of `{x, z, top, m}` dictionaries.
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

	## Returns the first candidate in `list` that passes `safe_on()`, or `{}` if none pass.
	func first_safe(list: Array) -> Dictionary:
		for c in list:
			tried += 1
			var d: Dictionary = safe_on(c.x, c.z, c.top)
			if not d.is_empty():
				return d
		return {}

	## Returns the highest safe landing surface within `NEARBY_M` of `(x, z)`, or `{}`.
	func highest(x: float, z: float) -> Dictionary:
		var list := around(x, z)
		list.sort_custom(func(a, b): return a.top.y > b.top.y)
		return first_safe(list)

	## Returns the closest safe surface within `NEARBY_M` of `(x, z)`, preferring the same surface kind
	## (roof or ground) as height `y` before falling back to any safe surface.
	func closest(x: float, z: float, y: float) -> Dictionary:
		var list := around(x, z)
		list.sort_custom(func(a, b): return a.m < b.m)
		var kind := "roof" if y > places.world.height(x, z) + ROOF_M else "ground"
		var d := first_safe(list.filter(func(c): return c.top.kind == kind))
		return d if not d.is_empty() else first_safe(list)

	## Asynchronously resolves a map pick `(x, z)` and optional `mark` to a safe drop dictionary, or `{}`.
	## `spot` is positioned at each search area so streamed tree colliders populate before ray queries run.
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
		if d.is_empty():
			# Nothing safe nearby: fall back to the nearest street or piste, then the first run start.
			for fallback: Dictionary in [places.nearest(at), places.marks[0]]:
				kind = fallback.kind
				await _trees_at(fallback.pos, spot)
				if cancelled or not is_instance_valid(spot):
					return {}
				d = closest(fallback.pos.x, fallback.pos.z, fallback.pos.y)
				if not d.is_empty():
					break
		if d.is_empty():
			return {}
		d.what = kind if kind != "" else ("roof" if d.kind == "roof" else "high ground")
		d.m = Vector2(d.pos.x, d.pos.z).distance_to(Vector2(x, z))
		d.dir = mark.get("dir", Vector3.ZERO)
		return d

	## Moves `spot` to `p`, fills tree colliders around it, and waits two physics frames for queries to see them.
	func _trees_at(p: Vector3, spot: Node3D) -> void:
		spot.global_position = p
		if trees:
			trees.target = spot
			trees.fill_now()
		var tree := spot.get_tree()
		await tree.physics_frame
		await tree.physics_frame


## Appends ski-area lift top marks from the resort manifest to `places.marks`, flagging the highest as major. Each
## carries its lift's `line` (bottom to top, world x and z) and `lift`, the lift's own name, which the map writes on it.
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
					"line": [foot, Vector2(x, z)], "lift": l.name})
	tops.sort_custom(func(a, b): return a.pos.y > b.pos.y)
	if not tops.is_empty():
		tops[0].major = true
	places.marks.append_array(tops)


## Procedural box-mesh helicopter visual modeled to H125 dimensions, with spinning rotor and departure fly-away.
class Machine extends Node3D:
	## Main rotor visual spin speed in RPM.
	const BLADE_RPM := 390.0
	## Duration (s) of the fly-away animation after the rider drops before freeing the node.
	const LEAVE_S := 4.0
	var _rotor: Node3D
	var _leaving := -1.0
	var _way := Vector3.FORWARD

	func _ready() -> void:
		name = "Heli"
		var paint := Look.plain(Color(0.72, 0.09, 0.08), {"roughness": 0.3, "grain_amount": 0.15})
		var dark := Look.plain(Color(0.08, 0.08, 0.1), {"roughness": 0.45, "grain_amount": 0.3})
		# Node origin sits at the door sill and forward is -Z to match `look_at()`.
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
			var angle := a * TAU / 3.0
			var b := _box(Vector3(ROTOR_R_M, 0.04, 0.3), Vector3.ZERO, dark, _rotor)
			b.rotation.y = angle
			b.position = Vector3(cos(angle), 0.0, -sin(angle)) * ROTOR_R_M / 2.0

	func _box(size: Vector3, at: Vector3, m: Material, to: Node3D = self) -> MeshInstance3D:
		var i := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = size
		i.mesh = box
		i.material_override = m
		i.position = at
		to.add_child(i)
		return i

	## Starts the helicopter flying away along horizontal direction `way` after dropping the rider.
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


## Manages a single helicopter flight across all `Phase` states from map pick to rider release.
## Created by `ride.gd` when the map opens, started by `go()`, and stepped by `tick()`.
class Flight:
	## Active ride controller (`scripts/ride.gd`).
	var ride
	## Drop-site finder used for the initial search and hover re-check.
	var sky: Finder
	## Resolved drop dictionary `{pos, kind, what, m, dir, slope_deg, search_ms, tried}`.
	var drop := {}
	## Current flight phase, mutated only by `_enter_phase()`.
	var phase := Phase.PICK
	## Horizontal distance (m) from pickup point to drop point.
	var flight_m := 0.0
	## Distance (m) the drop moved if the hover re-check relocated it.
	var moved_m := 0.0
	## Diagnostics describing the chosen pickup approach and camera visibility.
	var shot := {}
	## Temporary camera active while flying.
	var cam: Camera3D
	## Helicopter visual node active while flying.
	var machine: Machine
	## Temporary HUD container holding the flight status line and skip prompt.
	var hud: Control
	var _line: Label
	var _key: Label
	var _t := 0.0
	var _checked := false
	var _spot: Node3D
	var _from := Vector3.ZERO
	var _to := Vector3.ZERO
	var _dir := Vector3.FORWARD
	var _away := Vector3.ZERO
	var _pick_cam := Vector3.ZERO
	var _pick_seen := false
	var _cruise_y := 0.0
	var _cruise_s := CRUISE_MIN_S
	var _look0 := Vector3.ZERO
	var _facing := Vector3.ZERO
	var _pick := Vector2.ZERO
	var _mark_dir := Vector3.ZERO
	var _cast := PhysicsShapeQueryParameters3D.new()
	var _ball := SphereShape3D.new()

	## Creates a new flight in `Phase.PICK` bound to ride controller `r`.
	func _init(r) -> void:
		ride = r
		sky = Finder.new(r)
		_cast.shape = _ball
		_cast.collision_mask = LAND

	## Returns true once the pickup shot has begun (`Phase.PICKUP` or later).
	func flying() -> bool:
		return phase >= Phase.PICKUP

	## Resolves map pick `p` (`{x, z, mark}`) to a safe drop and starts the flight sequence, or cancels if none exists.
	func go(p: Dictionary) -> void:
		_enter_phase(Phase.SEARCH)
		var root: Node = ride.get_parent()
		_spot = Node3D.new()
		_spot.name = "HeliSpot"
		root.add_child(_spot)
		_facing = ride.free_ride_mode.free_body().heading
		_pick = Vector2(p.x, p.z)
		_mark_dir = p.mark.get("dir", Vector3.ZERO)
		var t0 := Time.get_ticks_usec()
		var d: Dictionary = await sky.find(p.x, p.z, p.mark, _spot)
		if sky.cancelled or not is_instance_valid(ride) or ride.heli != self:
			for n in [_spot, hud]:
				if is_instance_valid(n):
					n.queue_free()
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

	## Transitions to phase `p`, updating HUD text, helicopter and camera nodes, and rider visibility.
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

	## Updates the hover target position, tree-collider anchor, and drop heading from `drop`.
	func _set_drop() -> void:
		var q: Vector3 = drop.pos
		_to = q + Vector3.UP * DROP_M
		_spot.global_position = q
		if drop.get("dir", Vector3.ZERO) == Vector3.ZERO:
			drop.dir = sky.places.downhill(q.x, q.z, _facing) if drop.kind == "ground" else _facing

	## Formats the HUD cruise line for `left_m` remaining at H125 cruise speed.
	func _say(left_m: float) -> String:
		return "Heli: %.1f km to %s, %d s at 252 km/h" % [left_m / 1000.0, _about(), roundi(left_m / CRUISE_MS)]

	func _about() -> String:
		return {"run": "a run's start", "stop": "a bus stop", "gate": "an event's gate", "lift": "the top of the lift"}.get(drop.what, "the %s" % drop.what)

	## Displays the top status `line` and bottom-left `key` hint on the flight HUD overlay.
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

	## Returns the highest sampled surface elevation (m) along the straight line from pickup to drop.
	func _path_top() -> float:
		var top := maxf(_from.y, _to.y)
		var n := maxi(ceili(flight_m / PATH_STEP_M), 1)
		for i in n + 1:
			var q := _from.lerp(_to, float(i) / n)
			var t: Dictionary = sky.top(q.x, q.z)
			if not is_nan(t.y):
				top = maxf(top, t.y)
		return top

	## Picks the pickup approach vector and camera spot from `WAYS_IN_DEG` and `WAYS_DOWN_M`.
	## Prefers an unobstructed approach with full cabin visibility at every pickup physics frame,
	## falling back to the best visible pair or a pulled-in chase camera behind the pickup.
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

	## Returns valid pickup camera candidates `[{at, name}]` for an approach starting at `away`.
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

	## Counts how many of the `looks` pickup frames are visible from camera position `c`.
	## Samples every 4th frame first to fail early once `need` frames can no longer be reached.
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

	## Checks cabin clearance from `away` to the pickup using a sphere cast until `CABIN_NEAR_M`, then a ray.
	func _clear_way(away: Vector3) -> bool:
		var near := _cabin(_from) + (away - _from).normalized() * CABIN_NEAR_M
		_ball.radius = CABIN_R_M
		_cast.transform = Transform3D(Basis.IDENTITY, _cabin(away))
		_cast.motion = near - _cabin(away)
		var safe: PackedFloat32Array = sky.space.cast_motion(_cast)
		return safe[0] >= 1.0 and _over_ground(_cabin(away), near, CABIN_R_M) and _open(near, _cabin(_from))

	## Returns true when the segment from `a` to `b` hits no land collider and stays above terrain height data.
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

	## Skips directly from pickup or cruise into the hover phase.
	func skip() -> void:
		if phase == Phase.PICKUP or phase == Phase.CRUISE:
			_enter_phase(Phase.HOVER)

	## Advances the active flight animation by `delta` seconds.
	func tick(delta: float) -> void:
		if not flying():
			return
		_t += delta
		match phase:
			Phase.PICKUP:
				_pickup()
			Phase.CRUISE:
				_cruise()
			Phase.HOVER:
				_hover(delta)

	## Advances the pickup approach, turning toward the cruise heading over the final portion.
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
		else:
			_line.text = _say(Vector2(q.x - _to.x, q.z - _to.z).length())

	func _hover(delta: float) -> void:
		var f := smoothstep(0.0, 1.0, _t / HOVER_S)
		_pose(machine.global_position.move_toward(_to, HOVER_SLIDE_MS * delta))
		var at: Vector3 = machine.global_position
		_shoot(at + _cruise_cam().lerp(_dir.cross(Vector3.UP) * CAM_HOVER_M + Vector3.UP * CAM_HOVER_UP_M, f), at + Vector3.UP * 0.5)
		if not _checked and _t >= CHECK_S:
			_checked = true
			_look_again()
		if _t >= HOVER_S and ((_built() and machine.global_position.distance_to(_to) < 0.1) or _t >= HOVER_MAX_S):
			_let_go()

	## Re-validates the drop after local terrain and trees finish building, sliding to the closest safe spot if needed.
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
		drop.dir = _mark_dir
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

	## Places the helicopter at `q`, oriented along `way` (or the cruise direction `_dir` if zero).
	func _pose(q: Vector3, way := Vector3.ZERO) -> void:
		machine.global_position = q
		machine.look_at(q + (way if way != Vector3.ZERO else _dir) * 10.0, Vector3.UP)

	## Returns the cabin center for a helicopter whose door sill is at `q`.
	func _cabin(q: Vector3) -> Vector3:
		return q + Vector3.UP * 0.85

	func _level(v: Vector3) -> Vector3:
		return Vector3(v.x, 0.0, v.z).normalized()

	func _cruise_cam() -> Vector3:
		return -_dir * CAM_BACK_M + Vector3.UP * CAM_UP_M + _dir.cross(Vector3.UP) * CAM_SIDE_M

	## Places the flight camera near `want` looking at `look`, pulled forward of obstacles and kept above ground.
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

	## Cancels any pending search and frees all helicopter, camera, and HUD nodes immediately.
	func stop() -> void:
		sky.cancelled = true
		for n in [machine, cam, _spot, hud]:
			if is_instance_valid(n):
				n.queue_free()
