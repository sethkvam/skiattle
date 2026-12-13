extends CharacterBody3D
## On-foot movement controller allowing a free-ride player to step out of their bindings, carry their
## plank on their back, walk streets and stairs, climb punched-window facades, mantle ledges, and
## click back into their bindings anywhere with footing.
##
## `ride.gd` swaps this body in for the rider while keeping the rider paused and hidden. The chase
## camera, tree colliders, map overlay, and free-ride session follow this node instead. Because it
## shares the rider's capsule dimensions with its soles at the origin, clicking back in places the
## rider smoothly at a standstill where the walker stood.
##
## Each physics frame, [member driver] populates [member move] (forward or up a wall), [member turn]
## (right or laterally along a wall), and [member act] (climb, mantle, or let go). One of four
## movement modes in [enum Mode] then steps the body:
##   - `WALK`: grounded movement at ski-boot pace scaled by Tobler's hiking function on the true
##     ground slope. Falls above [constant EFH_CRASH_M] knock the walker down temporarily.
##   - `STAIRS`: follows stairway polylines from `stairs.json` at stair-climbing pace, bypassing
##     steeply exaggerated terrain slopes.
##   - `CLIMB`: ascends punched-window building facades in world meters, refusing smooth glass
##     curtain walls and blank walls (classified via [Facades]).
##   - `MANTLE`: climbs onto a ledge or roof within arm's reach above the soles.
##
## All mode transitions pass through `_enter()`, which centralizes exit and entry invariants.
## Temporary control locks ([enum Lock]) suppress movement input during binding transitions and fall
## recovery. Edge-triggered presses of [member act] are sampled before locks zero inputs, so holding
## the action key through a lock never fires a spurious action when control returns.

## Preloaded articulated figure script used to visualize the walker with the plank carried on its back.
const RiderFigure = preload("res://scripts/rider_figure.gd")
## Window grid of every facade, shared with the building shader: the holds a climb goes by.
const FacadeLayout = preload("res://scripts/facade_layout.gd")

## Path to the exported stairway polyline metadata for Seattle.
const STAIRS_FILE := "res://stairs.json"
## Standard gravity in m/s^2 for falls and equivalent fall height calculations.
const G := 9.81
## Collision capsule radius in meters, matching the rider body.
const RADIUS := 0.3
## Collision capsule height in meters, matching the rider body.
const HEIGHT := 1.7

## Level walking speed in ski boots in m/s (4.0 km/h, Lasshofer et al. 2022, Front. Sports Act.
## Living 4:886025, measured for touring boots at 1.5 mmol/L blood lactate on 8 to 24 percent grades).
const WALK_MS := 4.0 / 3.6
## Speed multiplier applied when walking backward.
const BACK_SHARE := 0.6
## Horizontal ground acceleration in m/s^2 when starting or stopping a walk.
const ACCEL := 8.0
## Yaw turning speed in rad/s when turning on foot.
const TURN_RATE := 2.0
## Exponential slope decay constant for Tobler's hiking function (Tobler 1993, NCGIA Tech. Report 93-1).
const TOBLER_K := 3.5
## Grade offset of peak walking speed in Tobler's hiking function (a 5 percent downhill grade).
const TOBLER_S0 := 0.05
## Vertical exaggeration factor of the Seattle city map, divided out when computing true ground grade.
const RELIEF_SEATTLE := 3.0
## Distance traveled in meters per walking step cycle for the visual gait.
const STRIDE_M := 0.7

## Stairway climbing cadence in steps per minute (92 to 95 steps/min self-preferred pace on 13 to 31
## floors, Halder 2020, The Fight on the Flights, Lund University).
const STAIR_STEPS_MIN := 93.5
## Maximum horizontal distance in meters from a stairway centerline to engage [constant Mode.STAIRS].
const STAIR_CATCH_M := 2.5
## Minimum heading alignment cosine (roughly 45 degrees) required to enter or remain on a stairway.
const STAIR_CONE := 0.7
## Minimum remaining distance in meters along a stairway required to engage it.
const STAIR_LEFT_M := 2.0
## Maximum vertical gap in meters between the walker and stairway ground to avoid catching from bridges or roofs.
const STAIR_Y_M := 1.5
## Lateral offset in meters to either side of a stairway centerline when walking flights.
const STAIR_SIDE_M := 0.45
## Cooldown in seconds before re-entering stairs after an obstacle blocks both sides of a flight.
const STAIR_WAIT_S := 3.0

## Vertical facade climbing rate in meters per minute (508 m in 92 min, Alex Honnold's free solo of
## Taipei 101, 2026-01-25, used as an upper bound compared with Alain Robert's ~2.1 m/min wet ascent).
const CLIMB_M_MIN := 508.0 / 92.0
## Vertical facade climbing speed in m/s derived from [constant CLIMB_M_MIN].
const CLIMB_MS := CLIMB_M_MIN / 60.0
## Forward ray reach in meters from the capsule center to detect a climbable or mantleable wall.
const WALL_REACH_M := 0.8
## Clearance gap in meters between the capsule surface and the climbed wall face.
const WALL_GAP_M := 0.05
## Height in meters above the soles where forward wall rays and facade style checks are cast.
const CHEST_Y_M := 1.2
## Vertical climb interval in meters between facade style re-checks when climbing upward.
const STYLE_EVERY_M := 0.2

## Maximum overhead reach in meters above the soles, derived from Drillis and Contini (1966) proportions
## on [constant RiderFigure.H] (about 2.2 m at 1.75 m stature).
const ARM_REACH_M := RiderFigure.H * 0.818 + RiderFigure.UPPER_ARM + RiderFigure.FOREARM + RiderFigure.HAND_LENGTH
## Duration in seconds of a ledge or roof mantle transition.
const MANTLE_S := 1.5
## Fraction of [constant MANTLE_S] spent rising vertically before stepping horizontally onto the ledge.
const MANTLE_RISE := 0.7
## Candidate horizontal depths in meters past a wall face probed for flat standing room when mantling.
const MANTLE_DEPTHS: Array[float] = [0.6, 0.35, 0.15]
## Minimum ledge height in meters above the soles eligible for mantling (lower edges use step-up).
const MIN_LEDGE_M := 0.3
## Overhead ray origin height in meters used for open-sky and deep-water probes.
const SKY_M := 800.0
## Maximum vertical curb height in meters stepped over automatically while walking.
const STEP_UP_M := 0.5
## Time in seconds spent stepping out of or clicking back into bindings.
const BINDINGS_S := 2.0
## Equivalent fall height in meters above which a landing knocks the walker down.
const EFH_CRASH_M := 3.0
## Recovery duration in seconds spent down after a hard fall.
const DOWN_S := 2.0
## Water depth in meters above the soles that counts as sunk for the free-ride session.
const WADE_M := 0.5
## Physics frame cadence between deep-water probes and stairway catch checks.
const WATER_EVERY := 6
## Physics collision layer bitmask for terrain, buildings, and solid props.
const LAND_LAYER := 1
## Physics collision layer bitmask for lakes and Puget Sound water surfaces.
const WATER_LAYER := 4

## Normalized cardiovascular effort reported to the heart-rate model while walking on flat ground.
const WALK_EFFORT := 0.2
## Normalized cardiovascular effort while climbing stairs (Halder 2020 climbers peaked around 83 to 85 percent HR max).
const STAIR_EFFORT := 0.75
## Normalized cardiovascular effort while climbing or mantling a building facade.
const CLIMB_EFFORT := 0.65

## Active locomotion state of the walker.
enum Mode { WALK, STAIRS, CLIMB, MANTLE }

## Temporary input lock state suppressing player controls while a timed transition finishes.
## Setting a new lock supersedes any active lock, so a hard fall cancels an in-progress click-in.
enum Lock { FREE, STEPPING_OUT, CLICKING_IN, DOWN }

## Emitted when a requested climb, mantle, or stairway action cannot proceed, carrying a HUD message.
signal refused(why: String)
## Emitted once [constant Lock.CLICKING_IN] finishes so the game can swap the rider back in.
signal clicked_in

## Current movement mode, updated exclusively through `_enter()`.
var mode := Mode.WALK
## Current input lock state.
var lock := Lock.FREE
## Active control source whose `drive(walker, delta)` runs each physics tick (such as [Keys] or [RandomWalk]).
var driver: Object = null
## Forward/backward movement input in `[-1, 1]`, or vertical climb input on a wall.
var move := 0.0
## Steering input in `[-1, 1]`, positive right, or lateral traverse input on a wall.
var turn := 0.0
## Action button state used to climb walls, mantle ledges, or let go while climbing.
var act := false
## Riding profile carried on the walker's back.
var profile: Resource
## Articulated visual figure child node with back-carried equipment.
var figure: RiderFigure
## Current horizontal unit facing direction.
var heading := Vector3.FORWARD
## True when submerged deeper than [constant WADE_M], signaling the session to reset the walker.
var sunk := false
## True while down recovering from a hard fall ([constant Lock.DOWN]).
var fallen: bool:
	get:
		return lock == Lock.DOWN
## Number of hard falls suffered since the last [method place] call.
var falls := 0
## Vertical relief exaggeration factor of the active map (`3.0` on Seattle, `1.0` on ski areas).
var relief := 1.0
## Loaded stairway spatial index for the current map, or `null` when the map has no stairs.
var stairs: Stairs
## Facade classifier caching wall lookups for building meshes.
var facades := Facades.new()
## Window grid of the wall climbed now or last (a plain one until the first climb).
var wall := FacadeLayout.wall(FacadeLayout.CLASS_LANDMARK, 0, Color(1.0, 1.0, 1.0, 0.5), Vector3.ZERO, Vector3.BACK)
## Cumulative vertical meters climbed on facades since the last [method place] call.
var climbed_m := 0.0
## Count of window sills and lintels climbed past since the last [method place] call.
var holds_passed := 0
## Completed stairways since the last [method place] call, as dictionaries `{name, steps, t}`.
var stairs_taken: Array = []
## Number of mantles initiated since the last [method place] call.
var mantles := 0

var _terrain: Node
var _was_act := false           # previous frame act state sampled before locks clear inputs
var _lock_s := 0.0              # seconds remaining in the current lock
var _air_s := 0.0
var _stair := {}                # active stairway flight dictionary
var _stair_s := 0.0             # arc-length distance in meters along the active flight
var _stair_sign := 1.0          # travel direction along the active flight (+1 or -1)
var _stair_side := 1.0          # lateral side of the stairway centerline (+1 or -1)
var _stair_t := 0.0             # active moving time spent on the current flight
var _stair_wait_s := 0.0        # cooldown remaining before catching another stairway
var _wall_n := Vector3.ZERO     # outward horizontal normal of the wall currently climbed
var _style_y := INF             # height where facade style was last checked
var _mantle_from := Vector3.ZERO
var _mantle_to := Vector3.ZERO
var _mantle_t := 0.0
var _phase := 0.0               # visual stride phase in radians
var _pose_state := RiderFigure.Pose.new()
var _fit := PhysicsShapeQueryParameters3D.new()
var _ray := PhysicsRayQueryParameters3D.new()


## Player keyboard and gamepad driver for on-foot movement.
##
## Maps `ride_tuck`/`ride_brake` to forward walk or climb up/down, `ride_left`/`ride_right` to
## turning or lateral wall traversal, and `ride_jump` to climbing, mantling, or letting go.
class Keys:
	## Reads current player input actions and writes them onto walker [param w].
	func drive(w, _delta: float) -> void:
		w.move = Input.get_axis("ride_brake", "ride_tuck")
		w.turn = Input.get_axis("ride_left", "ride_right")
		w.act = Input.is_action_pressed("ride_jump")


## Seeded autonomous wandering driver used by autopilot mode and headless stress tests.
##
## Holds random headings for several seconds, probes obstacles to climb or mantle when stuck, and
## releases walls after a bounded climbing duration.
class RandomWalk:
	## Minimum time in seconds to hold a chosen heading before turning.
	const HOLD_MIN_S := 3.0
	## Maximum time in seconds to hold a chosen heading before turning.
	const HOLD_MAX_S := 12.0
	## Horizontal speed threshold in m/s below which the walker is considered blocked.
	const STUCK_MS := 0.2
	## Seconds spent blocked before pressing action to attempt a climb or mantle.
	const STUCK_S := 1.0
	## Seconds spent blocked before turning around to try another direction.
	const GIVE_UP_S := 2.5
	## Minimum duration in seconds to climb before releasing a facade.
	const CLIMB_MIN_S := 30.0
	## Maximum duration in seconds to climb before releasing a facade.
	const CLIMB_MAX_S := 180.0

	var _rng := RandomNumberGenerator.new()
	var _way := Vector3.ZERO
	var _hold := 0.0
	var _stuck := 0.0
	var _climb_s := 0.0

	## Creates a deterministic random-walk driver seeded with [param seed_value].
	func _init(seed_value: int) -> void:
		_rng.seed = seed_value

	## Advances the autonomous steering logic and writes controls onto walker [param w].
	func drive(w, delta: float) -> void:
		w.act = false
		w.move = 1.0
		w.turn = 0.0
		if w.mode == w.Mode.CLIMB:
			_climb_s -= delta
			if _climb_s <= 0.0:
				w.act = true
				_turn_from(w.heading.rotated(Vector3.UP, PI))
			return
		_climb_s = _rng.randf_range(CLIMB_MIN_S, CLIMB_MAX_S)
		if w.mode != w.Mode.WALK:
			return
		if _way == Vector3.ZERO:
			_way = w.heading
		_hold -= delta
		_stuck = _stuck + delta if Vector2(w.velocity.x, w.velocity.z).length() < STUCK_MS else 0.0
		w.act = _stuck > STUCK_S and _stuck - delta <= STUCK_S
		if _stuck > GIVE_UP_S:
			_stuck = 0.0
			_turn_from(w.heading.rotated(Vector3.UP, PI))
		elif _hold <= 0.0:
			_turn_from(_way)
		w.turn = clampf(-w.heading.signed_angle_to(_way, Vector3.UP) * 2.5, -1.0, 1.0)

	func _turn_from(from: Vector3) -> void:
		_way = from.rotated(Vector3.UP, _rng.randf_range(-PI / 2.0, PI / 2.0))
		_hold = _rng.randf_range(HOLD_MIN_S, HOLD_MAX_S)


## Spatial grid index over city stairway polylines loaded from JSON.
class Stairs:
	## Spatial hash grid cell size in meters.
	const CELL_M := 16.0
	## Parsed stairway flights, each a dictionary `{name, steps, xz, along, length}`.
	var flights: Array = []
	var _cells := {}            # Vector2i -> [[flight_index, segment_index]]

	## Loads stairway polylines from JSON [param file] and indexes every segment into grid cells.
	func _init(file: String) -> void:
		if not FileAccess.file_exists(file):
			return
		var d = JSON.parse_string(FileAccess.get_file_as_string(file))
		if not d is Dictionary:
			return
		for s in d.stairs:
			var xz := PackedVector2Array()
			var along := PackedFloat32Array()
			var length := 0.0
			for i in s.xz.size() / 2:
				var p := Vector2(s.xz[2 * i], s.xz[2 * i + 1])
				if i > 0:
					length += p.distance_to(xz[i - 1])
				xz.append(p)
				along.append(length)
			var f := flights.size()
			flights.append({"name": s.name, "steps": int(s.steps), "xz": xz, "along": along, "length": length})
			for k in xz.size() - 1:
				_file_segment(f, k, xz[k], xz[k + 1])

	func _file_segment(f: int, k: int, a: Vector2, b: Vector2) -> void:
		var n := maxi(ceili(a.distance_to(b) / (CELL_M / 2.0)), 1)
		var seen := {}
		for i in n + 1:
			var c := _cell(a.lerp(b, float(i) / n))
			if not seen.has(c):
				seen[c] = true
				if not _cells.has(c):
					_cells[c] = []
				_cells[c].append([f, k])

	func _cell(p: Vector2) -> Vector2i:
		return Vector2i(floori(p.x / CELL_M), floori(p.y / CELL_M))

	## Finds the closest stairway segment within [param reach] meters of XZ point [param at].
	## Returns `{flight, s, way, m}` or an empty dictionary when none is in range.
	func near(at: Vector2, reach: float) -> Dictionary:
		var best := {}
		var low := reach
		var c0 := _cell(at)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for fk in _cells.get(c0 + Vector2i(dx, dz), []):
					var f: Dictionary = flights[fk[0]]
					var a: Vector2 = f.xz[fk[1]]
					var b: Vector2 = f.xz[fk[1] + 1]
					var q := Geometry2D.get_closest_point_to_segment(at, a, b)
					var m := at.distance_to(q)
					if m < low:
						low = m
						best = {"flight": f, "s": f.along[fk[1]] + a.distance_to(q), "way": (b - a).normalized(), "m": m}
		return best

	## Samples position and unit horizontal tangent `[xz_point, tangent]` at arc length [param s]
	## meters along flight [param f].
	static func at_s(f: Dictionary, s: float) -> Array:
		var along: PackedFloat32Array = f.along
		var xz: PackedVector2Array = f.xz
		var k := along.bsearch(s, false) - 1
		k = clampi(k, 0, xz.size() - 2)
		var span := maxf(along[k + 1] - along[k], 1e-4)
		return [xz[k].lerp(xz[k + 1], clampf((s - along[k]) / span, 0.0, 1.0)), (xz[k + 1] - xz[k]).normalized()]


## Finds the building wall a ray hit and reads its identity from the mesh, as `building.gdshader` does:
## openings from the vertex colour's alpha, class and ID from the UV. Its window grid is [FacadeLayout]'s.
## Building meshes are spatially indexed on first read.
class Facades:
	## Wall surface classification returned by [method style_at] and [method classify].
	enum { NOT_A_FACADE, BLANK, PUNCHED, CURTAIN }
	## Resource path identifying meshes rendered with the procedural building facade shader.
	const SHADER := "res://shaders/building.gdshader"
	## Absolute normal Y threshold above which a triangle is treated as a roof rather than a wall.
	const ROOF_NY := 0.6
	## Horizontal grid cell size in meters used to index wall triangles per mesh.
	const CELL_M := 16.0
	## Half-depth probe margin in meters along the surface normal when matching a ray hit to a triangle.
	const READ_M := 0.2

	var _tiles := {}             # MeshInstance3D instance_id -> [{v, n, c, uv, i, cells}] per surface

	## Returns the facade style enum for a physics ray [param hit] dictionary.
	func style_at(hit: Dictionary) -> int:
		var mi := _facade_hit(hit)
		if mi == null:
			return NOT_A_FACADE
		var at := _corner(mi, hit)
		return BLANK if at.is_empty() else classify(at[0].c[at[1]].a)

	## Returns the window grid of the wall a physics ray [param hit], or `null` where it isn't a facade's.
	func wall_at(hit: Dictionary) -> FacadeLayout.Wall:
		var mi := _facade_hit(hit)
		if mi == null:
			return null
		var at := _corner(mi, hit)
		if at.is_empty():
			return null
		var s: Dictionary = at[0]
		var k: int = at[1]
		var uv: Vector2 = s.uv[k] if not s.uv.is_empty() else Vector2.ZERO  # landmarks carry none
		return FacadeLayout.wall(FacadeLayout.class_of(uv), FacadeLayout.id_of(uv), s.c[k], hit.position,
				mi.global_transform.basis * s.n[k])

	## Maps a building vertex color [param alpha] value to `BLANK`, `PUNCHED`, or `CURTAIN`.
	static func classify(alpha: float) -> int:
		if alpha > FacadeLayout.CURTAIN_OVER:
			return CURTAIN
		return PUNCHED if alpha >= FacadeLayout.WINDOWS_OVER else BLANK

	# Returns the hit mesh if it wears the building shader, or null.
	func _facade_hit(hit: Dictionary) -> MeshInstance3D:
		var mi := (hit.collider.get_parent() if hit.collider is Node else null) as MeshInstance3D
		var mat := (mi.material_override if mi else null) as ShaderMaterial
		return mi if mat and mat.shader and mat.shader.resource_path == SHADER else null

	# Returns [surface, vertex index] of a corner of the wall triangle hit, or [] if none matches.
	func _corner(mi: MeshInstance3D, hit: Dictionary) -> Array:
		var id := mi.get_instance_id()
		if not _tiles.has(id):
			_tiles[id] = _read(mi.mesh)
		var to_mesh: Transform3D = mi.global_transform.affine_inverse()
		var p: Vector3 = to_mesh * hit.position
		var n: Vector3 = (to_mesh.basis * hit.normal).normalized()
		for s in _tiles[id]:
			var k := _wall_vertex(s, p, n)
			if k >= 0:
				return [s, k]
		return []

	func _read(mesh: Mesh) -> Array:
		var out := []
		for k in mesh.get_surface_count():
			var a: Array = mesh.surface_get_arrays(k)
			if a[Mesh.ARRAY_COLOR] == null or a[Mesh.ARRAY_INDEX] == null:
				continue
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
			var cells := {}
			for t in idx.size() / 3:
				var p0 := v[idx[3 * t]]
				var p1 := v[idx[3 * t + 1]]
				var p2 := v[idx[3 * t + 2]]
				var n := (p1 - p0).cross(p2 - p0)
				if absf(n.y) > ROOF_NY * n.length():
					continue
				var x0 := floori(minf(p0.x, minf(p1.x, p2.x)) / CELL_M)
				var x1 := floori(maxf(p0.x, maxf(p1.x, p2.x)) / CELL_M)
				var z0 := floori(minf(p0.z, minf(p1.z, p2.z)) / CELL_M)
				var z1 := floori(maxf(p0.z, maxf(p1.z, p2.z)) / CELL_M)
				for x in range(x0, x1 + 1):
					for z in range(z0, z1 + 1):
						var c := Vector2i(x, z)
						if not cells.has(c):
							cells[c] = PackedInt32Array()
						cells[c].append(t)
			out.append({"v": v, "n": a[Mesh.ARRAY_NORMAL], "c": a[Mesh.ARRAY_COLOR], "uv": uv, "i": idx, "cells": cells})
		return out

	# Returns the first vertex of the wall triangle at local point `p` facing `n`, or -1 if none matches.
	func _wall_vertex(s: Dictionary, p: Vector3, n: Vector3) -> int:
		var v: PackedVector3Array = s.v
		var idx: PackedInt32Array = s.i
		var from := p + n * READ_M
		var ts: PackedInt32Array = s.cells.get(Vector2i(floori(p.x / CELL_M), floori(p.z / CELL_M)), PackedInt32Array())
		for t in ts:
			var hit = Geometry3D.ray_intersects_triangle(from, -n, v[idx[3 * t]], v[idx[3 * t + 1]], v[idx[3 * t + 2]])
			if hit != null and from.distance_to(hit) < 2.0 * READ_M:
				return idx[3 * t]
		return -1


func _ready() -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = RADIUS
	shape.height = HEIGHT
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position.y = HEIGHT / 2.0
	add_child(cs)
	floor_max_angle = deg_to_rad(55.0)  # matches the rider body
	floor_snap_length = 0.6
	floor_stop_on_slope = true
	floor_block_on_wall = false
	floor_constant_speed = false
	max_slides = 6
	safe_margin = 0.02
	collision_layer = 2
	collision_mask = LAND_LAYER  # water is walked into and probed separately in _look_for_water()
	var fit := CapsuleShape3D.new()
	fit.radius = RADIUS - 0.02
	fit.height = HEIGHT - 0.1
	_fit.shape = fit
	_fit.collision_mask = LAND_LAYER
	_ray.collision_mask = LAND_LAYER
	stop()


## Configures terrain reference, vertical relief scale, and stairway index for [param map_key].
## `"seattle"` enables stairways and 3x relief scaling, while other maps use true 1x terrain relief.
func setup(map_key: String) -> void:
	_terrain = get_parent().get_node_or_null("Terrain3D")
	relief = RELIEF_SEATTLE if map_key == "seattle" else 1.0
	stairs = Stairs.new(STAIRS_FILE) if map_key == "seattle" else null


## Activates the walker where the rider stepped out at [param pos], inheriting [param facing],
## initial velocity [param v], and back-carried equipment from [param prof] after [constant BINDINGS_S].
func step_out(pos: Vector3, facing: Vector3, v: Vector3, prof: Resource) -> void:
	if profile != prof or figure == null:
		_build_figure(prof)
	place(pos, facing)
	velocity = v
	_lock(Lock.STEPPING_OUT, BINDINGS_S)
	visible = true
	set_physics_process(true)
	driver = Keys.new()


## Begins clicking back into bindings if upright on dry, solid footing.
##
## Returns an empty string on success (emitting [signal clicked_in] after [constant BINDINGS_S]), or
## a refusal reason for the HUD. When called on a stairway, temporarily tests for walkable ground
## underneath and restores the stairway state if the slope is too steep to stand on.
func click_in() -> String:
	if lock == Lock.CLICKING_IN:
		return ""
	if lock == Lock.DOWN:
		return "Down: up again in a moment"
	if sunk:  # requires dry land just like stepping out does
		return "Too deep to click in"
	if mode == Mode.STAIRS:
		var at := global_position
		var v := velocity
		_leave_stairs()
		if not is_on_floor():
			global_position = at
			velocity = v
			_enter(Mode.STAIRS)  # preserves the flight, arc length, and elapsed stair time
	if mode != Mode.WALK or not is_on_floor():
		return "Nothing to stand on here to click in"
	_lock(Lock.CLICKING_IN, BINDINGS_S)
	return ""


## Deactivates and hides the walker and disables its collision until the rider steps out again.
func stop() -> void:
	visible = false
	set_physics_process(false)
	collision_layer = 0
	collision_mask = 0
	_lock(Lock.FREE, 0.0)


## Teleports the walker to [param pos] facing [param facing], resetting velocity, locks, and counters.
func place(pos: Vector3, facing: Vector3) -> void:
	collision_layer = 2
	collision_mask = LAND_LAYER
	global_position = pos
	heading = _flat(facing)
	velocity = Vector3.ZERO
	sunk = false
	_lock(Lock.FREE, 0.0)
	move = 0.0
	turn = 0.0
	act = false
	_was_act = false
	_air_s = 0.0
	_stair_wait_s = 0.0
	climbed_m = 0.0
	holds_passed = 0
	mantles = 0
	falls = 0
	stairs_taken.clear()
	_enter(Mode.WALK)
	if figure:
		figure.reset()
		_pose_figure(1.0)


# Single transition funnel between movement modes, handling exit cleanup and entry invariants:
#   - Exiting STAIRS clamps planar velocity to walking speed.
#   - Entering WALK refreshes is_on_floor() so releasing a climb starts in air rather than stale ground.
#   - Entering CLIMB or MANTLE stops velocity, and MANTLE records its starting point and increments mantles.
func _enter(to: Mode) -> void:
	if mode == Mode.STAIRS and to != Mode.STAIRS:
		velocity = Vector3(velocity.x, 0.0, velocity.z).limit_length(WALK_MS)
	mode = to
	match to:
		Mode.WALK:
			_find_floor()
		Mode.CLIMB:
			velocity = Vector3.ZERO
		Mode.MANTLE:
			velocity = Vector3.ZERO
			_mantle_from = global_position
			_mantle_t = 0.0
			mantles += 1


# Activates a timed control lock, or clears it with Lock.FREE.
func _lock(what: Lock, s: float) -> void:
	lock = what
	_lock_s = s


# Performs a short downward probe so is_on_floor() and the floor normal reflect the current position.
func _find_floor() -> void:
	var v := velocity
	velocity = Vector3.DOWN
	move_and_slide()
	velocity = v


## Toggles [member driver] between [Keys] and a [RandomWalk] seeded with [param seed_value].
## Returns `true` when autonomous walking is now active.
func toggle_pilot(seed_value: int) -> bool:
	driver = Keys.new() if driver is RandomWalk else RandomWalk.new(seed_value)
	return driver is RandomWalk


## Returns normalized physical exertion in `[0, 1]` for the free-ride heart-rate simulation.
func effort() -> float:
	var flat := Vector2(velocity.x, velocity.z).length()
	match mode:
		Mode.STAIRS:
			return STAIR_EFFORT if absf(move) > 0.1 else 0.0
		Mode.CLIMB, Mode.MANTLE:
			return CLIMB_EFFORT
	return WALK_EFFORT * minf(flat / WALK_MS, 1.0)


## Returns a concise status string describing the walker's current lock, mode, and controls for the HUD.
func status() -> String:
	match lock:
		Lock.STEPPING_OUT:
			return "Out of the bindings, the skis on your back"
		Lock.CLICKING_IN:
			return "Clicking in"
		Lock.DOWN:
			return "Down: up again in %d s" % ceili(_lock_s)
	match mode:
		Mode.STAIRS:
			return "On the steps, %d a minute" % roundi(STAIR_STEPS_MIN)
		Mode.CLIMB:
			return "Climbing, %d m up at %.1f m/min   W/S up and down, A/D along, Space lets go" % [roundi(climbed_m), CLIMB_M_MIN]
		Mode.MANTLE:
			return "Over the edge"
	return "On foot   F clicks in, Space climbs or mantles"


func _physics_process(delta: float) -> void:
	if driver:
		driver.drive(self, delta)
	var pressed := act and not _was_act  # before a lock takes the keys: Space held through one is no press after it
	_was_act = act
	_stair_wait_s = maxf(_stair_wait_s - delta, 0.0)
	if lock != Lock.FREE:
		move = 0.0
		turn = 0.0
		act = false
		pressed = false
		_lock_s -= delta
		if _lock_s <= 0.0:
			var was := lock
			_lock(Lock.FREE, 0.0)
			if was == Lock.CLICKING_IN:
				clicked_in.emit()
				if not is_physics_processing():  # ride.gd has the rider out in its place, and this walker put away
					return
	match mode:
		Mode.WALK:
			_walk(delta, pressed)
		Mode.STAIRS:
			_walk_stairs(delta)
		Mode.CLIMB:
			_climb(delta, pressed)
		Mode.MANTLE:
			_mantle(delta)
	if Engine.get_physics_frames() % WATER_EVERY == 0:
		_look_for_water()
	_pose_figure(delta)


func _walk(delta: float, pressed: bool) -> void:
	heading = heading.rotated(Vector3.UP, -turn * TURN_RATE * delta).normalized()
	var on_floor := is_on_floor()
	if on_floor and pressed and _take_hold():
		return
	if absf(move) > 0.1 and _catch_stairs():  # a ramp too steep to be a floor is still on the steps
		return
	if on_floor:
		var n := get_floor_normal()
		var way: Vector3 = heading * signf(move)
		var want: Vector3 = way * WALK_MS * absf(move) * (1.0 if move >= 0.0 else BACK_SHARE) * _slope_share(n, way)
		var flat := Vector3(velocity.x, 0.0, velocity.z).move_toward(want, ACCEL * delta)
		# In the floor's plane, so that the slide doesn't shorten the pace in plan on a slope. The 3x relief
		# would halve it at 45 degrees.
		velocity = Vector3(flat.x, -(n.x * flat.x + n.z * flat.z) / maxf(n.y, 0.1), flat.z)
		_air_s = 0.0
		if _step_up(velocity * delta):
			return
	else:
		velocity.y -= G * delta
		_air_s += delta
	var v_in := velocity
	move_and_slide()
	if on_floor and not is_on_floor():
		apply_floor_snap()
	if not on_floor and is_on_floor():
		_land(v_in)


# Evaluates landing impact via equivalent fall height and knocks the walker down past EFH_CRASH_M.
func _land(v: Vector3) -> void:
	var into := maxf(-v.dot(get_floor_normal()), 0.0)
	_air_s = 0.0
	if into * into / (2.0 * G) > EFH_CRASH_M:
		_lock(Lock.DOWN, DOWN_S)
		falls += 1
		velocity = Vector3.ZERO


# Returns Tobler's speed multiplier along `way` on a floor with normal `n`, using the true ground grade.
func _slope_share(n: Vector3, way: Vector3) -> float:
	var grade := -(n.x * way.x + n.z * way.z) / maxf(n.y, 0.1) / relief
	return exp(-TOBLER_K * (absf(grade + TOBLER_S0) - TOBLER_S0))


# Automatically steps up curbs lower than STEP_UP_M without requiring a mantle action.
func _step_up(motion: Vector3) -> bool:
	var h := Vector3(motion.x, 0.0, motion.z)
	if h.length() < 0.003:
		return false
	var hit := KinematicCollision3D.new()
	if not test_move(global_transform, h, hit) or hit.get_normal().y >= 0.5:
		return false
	var lift := Vector3.UP * STEP_UP_M
	if test_move(global_transform, lift):
		return false
	var raised := global_transform.translated(lift)
	var into := -Vector3(hit.get_normal().x, 0.0, hit.get_normal().z).normalized() * RADIUS
	for across in [h, h + into]:
		if test_move(raised, across):
			continue
		var drop := KinematicCollision3D.new()
		if test_move(raised.translated(across), Vector3.DOWN * (STEP_UP_M + 0.1), drop) \
				and drop.get_normal().y >= cos(floor_max_angle):
			global_position = raised.origin + across + drop.get_travel()
			return true
	return false


# Handles the action key on foot: mantles a reachable ledge or starts climbing a punched facade.
func _take_hold() -> bool:
	var face := {}
	for y in [CHEST_Y_M, 0.5]:
		var hit := _cast(global_position + Vector3.UP * y, global_position + Vector3.UP * y + heading * WALL_REACH_M)
		if not hit.is_empty() and hit.normal.y < 0.5:
			face = hit
			break
	if face.is_empty():
		refused.emit("Nothing here to climb")
		return false
	var n := _flat(face.normal)
	var top := _ledge(face.position, n, global_position.y)
	if top != Vector3.INF:
		_start_mantle(top)
		return true
	match facades.style_at(face):
		Facades.PUNCHED:
			_start_climb(face, n)
			return true
		Facades.CURTAIN:
			refused.emit("Glass from here up: too smooth to climb")
		Facades.BLANK:
			refused.emit("A blank wall: nothing to hold")
		_:
			refused.emit("No holds on this")
	return false


# Casts a ray against the active collision mask, excluding this walker body.
func _cast(from: Vector3, to: Vector3) -> Dictionary:
	_ray.from = from
	_ray.to = to
	_ray.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(_ray)


# Finds a clear standing point on top of a wall met at `face` (normal `n`) within arm's reach above `y`,
# or returns Vector3.INF if no open-sky ledge with headroom exists.
func _ledge(face: Vector3, n: Vector3, y: float) -> Vector3:
	var over := y + ARM_REACH_M
	for depth in MANTLE_DEPTHS:
		var q := face - n * depth
		var hit := _cast(Vector3(q.x, over + 0.05, q.z), Vector3(q.x, y + MIN_LEDGE_M, q.z))
		if hit.is_empty() or hit.normal.y < cos(floor_max_angle):
			continue
		# On a pitched roof the rounded capsule bottom contacts uphill of the soles.
		var top: Vector3 = hit.position + Vector3.UP * (RADIUS * (1.0 / hit.normal.y - 1.0) + 0.05)
		# Require open sky above the ledge so lower roofs running inside taller buildings are rejected.
		if not _fits(top) or not _cast(top + Vector3.UP * SKY_M, top + Vector3.UP * HEIGHT).is_empty():
			continue
		var here := Vector3(global_position.x, top.y + HEIGHT - 0.1, global_position.z)
		if not _cast(global_position + Vector3.UP * (HEIGHT - 0.1), here).is_empty():
			continue  # balcony or overhang overhead
		if not _cast(here, top + Vector3.UP * (HEIGHT - 0.1)).is_empty():
			continue
		return top
	return Vector3.INF


# Checks whether a slightly shrunk capsule fits at `p`, optionally ignoring terrain bumps and rails.
func _fits(p: Vector3, built_only := false) -> bool:
	_fit.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * (HEIGHT / 2.0))
	_fit.exclude = [get_rid()]
	for h in get_world_3d().direct_space_state.intersect_shape(_fit, 8):
		if built_only and h.collider is Node and (h.collider == _terrain or h.collider.is_in_group("rail")):
			continue
		return false
	return true


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z).normalized()


func _start_mantle(top: Vector3) -> void:
	_mantle_to = top
	_enter(Mode.MANTLE)


func _mantle(delta: float) -> void:
	_mantle_t += delta / MANTLE_S
	var t := minf(_mantle_t, 1.0)
	var p := _mantle_from
	p.y = lerpf(_mantle_from.y, _mantle_to.y, minf(t / MANTLE_RISE, 1.0))
	var across := maxf((t - MANTLE_RISE) / (1.0 - MANTLE_RISE), 0.0)
	p.x = lerpf(_mantle_from.x, _mantle_to.x, across)
	p.z = lerpf(_mantle_from.z, _mantle_to.z, across)
	global_position = p
	if t >= 1.0:
		_enter(Mode.WALK)


func _start_climb(face: Dictionary, n: Vector3) -> void:
	_wall_n = n
	_style_y = global_position.y
	wall = facades.wall_at(face)
	_enter(Mode.CLIMB)
	var to: Vector3 = face.position + n * (RADIUS + WALL_GAP_M)
	to.y = global_position.y
	# Align horizontally to the nearest window bay center if the wall continues there.
	var bay := wall.to_bay(to)
	var there := _cast(to + bay + Vector3.UP * CHEST_Y_M, to + bay + Vector3.UP * CHEST_Y_M - n * WALL_REACH_M)
	if not there.is_empty() and _flat(there.normal).dot(n) > 0.95 and _fits(to + bay + Vector3.UP * 0.5, true):
		to += bay
		to.y = _over_ground(to)
	figure.ease_by(global_position - to)
	global_position = to
	heading = -n


# Advances one physics frame of facade climbing, mantling over roofs or stopping at wall boundaries.
func _climb(delta: float, pressed: bool) -> void:
	if pressed:
		velocity = _wall_n * 0.5  # push slightly away from the wall on release
		_enter(Mode.WALK)
		return
	var n := _wall_n
	var y := global_position.y
	if move > 0.1:
		var face := _cast(global_position + Vector3.UP * CHEST_Y_M, global_position + Vector3.UP * CHEST_Y_M - n * WALL_REACH_M)
		var at: Vector3 = face.position if not face.is_empty() else global_position - n * (RADIUS + WALL_GAP_M)
		var top := _ledge(at, n, y)
		if top != Vector3.INF:
			_start_mantle(top)
			return
	var side := n.cross(Vector3.UP)  # + right when facing the wall
	var step := Vector3.UP * move * CLIMB_MS * delta - side * turn * CLIMB_MS * delta
	if step.length() < 1e-6:
		return
	var to := global_position + step
	if step.y < 0.0:
		var ground := KinematicCollision3D.new()
		if test_move(global_transform, step + Vector3.DOWN * 0.02, ground) and ground.get_normal().y >= 0.5:
			_enter(Mode.WALK)
			return
	var chest := to + Vector3.UP * CHEST_Y_M
	var hit := _cast(chest + n * 0.2, chest - n * WALL_REACH_M)
	if hit.is_empty() or hit.normal.y >= 0.5:
		refused.emit("The wall ends here")
		return
	if absf(to.y - _style_y) >= STYLE_EVERY_M or absf(turn) > 0.1:
		_style_y = to.y
		if facades.style_at(hit) != Facades.PUNCHED:
			refused.emit("No holds from here on")
			return
		wall = facades.wall_at(hit)
	var nn := _flat(hit.normal)
	var off: Vector3 = hit.position + nn * (RADIUS + WALL_GAP_M)
	to.x = off.x
	to.z = off.z
	to.y = _over_ground(to)
	if not _fits(to + Vector3.UP * 0.5, true):
		refused.emit("No room to climb on")
		return
	var over := wall.hold_over(y)
	if to.y >= over and y < over:
		holds_passed += 1
	climbed_m += step.y
	_wall_n = nn
	heading = -nn
	global_position = to


# Engages Mode.STAIRS when walking closely aligned along a stairway with enough flight remaining.
func _catch_stairs() -> bool:
	if stairs == null or _stair_wait_s > 0.0 or Engine.get_physics_frames() % WATER_EVERY != 0:
		return false
	var p := global_position
	var near: Dictionary = stairs.near(Vector2(p.x, p.z), STAIR_CATCH_M)
	if near.is_empty():
		return false
	var way: Vector3 = heading * signf(move)
	var along: float = way.x * near.way.x + way.z * near.way.y
	if absf(along) < STAIR_CONE:
		return false
	var sign_along := signf(along)
	var left: float = near.flight.length - near.s if sign_along > 0.0 else near.s
	if left < STAIR_LEFT_M:
		return false
	var at: Array = Stairs.at_s(near.flight, near.s)
	var side := Vector3(at[1].y, 0.0, -at[1].x)  # right of the flight's forward tangent
	var from_line := Vector3(p.x - at[0].x, 0.0, p.z - at[0].y)
	_stair_side = 1.0 if from_line.dot(side) >= 0.0 else -1.0
	var to := _stair_point(near.flight, near.s, _stair_side, p.y)
	if absf(to.y - p.y) > STAIR_Y_M or not _fits(to + Vector3.UP * 0.5, true):
		return false
	_stair = near.flight
	_stair_s = near.s
	_stair_sign = sign_along * signf(move)
	_stair_t = 0.0
	_enter(Mode.STAIRS)
	figure.ease_by(p - to)
	global_position = to
	return true


# Samples a world position at arc length `s` along flight `f`, offset to `side_sign` on the ground.
func _stair_point(f: Dictionary, s: float, side_sign: float, y: float) -> Vector3:
	var at: Array = Stairs.at_s(f, s)
	var side := Vector3(at[1].y, 0.0, -at[1].x) * side_sign * STAIR_SIDE_M
	var q := Vector3(at[0].x, y, at[0].y) + side
	var h: float = _ground_height(q)
	if not is_nan(h):
		q.y = h
	return q


# Clamps `q.y` so it never drops below the terrain height at `(q.x, q.z)`.
func _over_ground(q: Vector3) -> float:
	var h := _ground_height(q)
	return q.y if is_nan(h) else maxf(q.y, h)


func _ground_height(q: Vector3) -> float:
	return _terrain.data.get_height(q) if _terrain else NAN


func _walk_stairs(delta: float) -> void:
	var f := _stair
	var going := _stair_sign * signf(move) if absf(move) > 0.1 else 0.0
	var at: Array = Stairs.at_s(f, _stair_s)
	var way := Vector3(at[1].x, 0.0, at[1].y) * _stair_sign
	heading = heading.rotated(Vector3.UP, -turn * TURN_RATE * delta).normalized()
	if absf(turn) < 0.1:
		heading = way
	elif heading.dot(way) < STAIR_CONE:
		_leave_stairs()
		return
	_stair_t += delta if going != 0.0 else 0.0
	var plan_ms: float = STAIR_STEPS_MIN / 60.0 * f.length / f.steps * absf(move)
	var s: float = _stair_s + going * plan_ms * delta
	var ended: bool = s <= 0.0 or s >= f.length
	s = clampf(s, 0.0, f.length)
	var from := global_position
	var to := _stair_point(f, s, _stair_side, from.y)
	var walked := to - from  # track forward stair motion only, excluding any lateral lane swap below
	if not _fits(to + Vector3.UP * 0.5, true):
		# Try the opposite side of the stairway centerline, or leave stairs on cooldown if both sides are blocked.
		to = _stair_point(f, s, -_stair_side, from.y)
		if not _fits(to + Vector3.UP * 0.5, true):
			refused.emit("Something's in the way on these steps")
			_stair_wait_s = STAIR_WAIT_S
			_leave_stairs()
			return
		_stair_side = -_stair_side
		figure.ease_by(from - to)
	_stair_s = s
	global_position = to
	# Use `walked` instead of `to - from` so a single-frame lane swap does not spike camera or HUD speed.
	velocity = walked / delta
	_phase += PI * STAIR_STEPS_MIN / 60.0 * delta * going
	if ended:
		stairs_taken.append({"name": f.name, "steps": f.steps, "t": _stair_t})
		_leave_stairs()


# Exits Mode.STAIRS by lifting clear of the exaggerated ramp and settling onto walkable terrain.
func _leave_stairs() -> void:
	global_position += Vector3.UP * 0.35
	move_and_collide(Vector3.DOWN * 0.6)
	_enter(Mode.WALK)


# Probes downward from SKY_M against the water layer so a walker submerged deep off a dock is still
# detected as sunk (rays starting below the water plane would miss one-sided water colliders).
func _look_for_water() -> void:
	_ray.collision_mask = WATER_LAYER
	var hit := _cast(global_position + Vector3.UP * SKY_M, global_position)
	_ray.collision_mask = LAND_LAYER
	sunk = not hit.is_empty() and hit.position.y > global_position.y + WADE_M


func _build_figure(prof: Resource) -> void:
	if figure:
		remove_child(figure)
		figure.queue_free()
	profile = prof
	figure = RiderFigure.new()
	figure.name = "Visual"
	add_child(figure)
	figure.build(prof, RADIUS)
	figure.carry_plank(true)


# Populates the visual figure pose for walking, stair climbing, facade climbing, or falling.
func _pose_figure(delta: float) -> void:
	if figure == null:
		return
	var p := _pose_state
	var flat := Vector2(velocity.x, velocity.z).length()
	p.on_foot = true
	p.heading = heading
	p.velocity = velocity
	p.fallen = fallen
	p.on_snow = is_on_floor() or mode != Mode.WALK
	p.air_s = _air_s
	p.climbing = mode == Mode.CLIMB or mode == Mode.MANTLE
	p.step_lift = 0.0
	if p.climbing:
		# Alternate left and right hands across successive window sill and lintel holds.
		var y := global_position.y
		var lead := wall.hold_over(y + 0.4)
		var even := int(floorf(lead / (wall.floor_m / 2.0))) % 2 == 0
		var reach := minf(lead - y, ARM_REACH_M)  # a tall opening's lintel is held once it's in reach
		var other := maxf(reach - 0.45, 0.6)
		p.hold_l = reach if even else other
		p.hold_r = other if even else reach
	else:
		if mode == Mode.WALK:
			_phase += PI * flat / STRIDE_M * delta
		p.step_phase = _phase
		p.stride = clampf(flat / WALK_MS, 0.0, 1.0) * STRIDE_M / 2.0
		p.step_lift = 0.12 if mode == Mode.WALK else 0.3
	figure.pose(p, delta)
