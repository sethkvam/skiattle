extends CharacterBody3D
## Off the skis (task C1): in a free-ride the rider steps out of its bindings, carries the plank on its back,
## and walks, climbs and clicks back in anywhere, a roof included.
##
## ride.gd swaps this body in for the rider: the rider stays paused and hidden, and the camera, the trees'
## colliders, the map and the free-ride's session follow this instead. It has the same capsule and its soles
## at its origin, so a click-in leaves the rider where the walker stood, at a standstill.
##
## Each physics frame a driver sets move (+ ahead, or up a wall), turn (+ right, or along a wall) and act: the
## keys (Keys), or RandomWalk. Then one of four modes moves the body:
##   - WALK: on what's underfoot at the pace in boots, by Tobler's rule for the slope as it really is. Falling
##     off something is met like a rider's landing, and past EFH_CRASH it puts the walker down for a moment;
##   - STAIRS: along a stairway of game/stairs.json at the stair rate, in steps. The 3x relief makes a
##     stairway's ground up to 63 degrees, too steep to stand on, so this follows the line and reads the ground;
##   - CLIMB: up a punched-window facade at the climbing rate, in metres, so a tower's stretch changes only how
##     many metres there are. Curtain walls and blank walls refuse it (Facades);
##   - MANTLE: onto a ledge up to arm's reach over the soles, from the ground or off the top of a climb.
## _enter() is the one way between the modes, and does each one's entry and exit (task I8). A lock holds the keys
## whatever the mode: stepping out of the bindings, clicking into them and down after a fall, each for a time
## (Lock). A press of Space is the key going down, read before a lock takes the keys, so one held through a lock
## presses nothing when it lifts.

const RiderFigure = preload("res://scripts/rider_figure.gd")

const STAIRS_FILE := "res://stairs.json"  # pipeline/walk_stairs.py
const G := 9.81
const RADIUS := 0.3             # m, the rider's capsule (rider.gd) ...
const HEIGHT := 1.7             # ... and its height

## Walking in ski boots: 4.0 km/h, Lasshofer et al. (2022, Front. Sports Act. Living 4:886025), touring boots
## on skis at 1.5 mmol/L of blood lactate on 8 to 24 % treadmill grades. Nothing published gives a pace for
## walking on a street in alpine boots.
const WALK_MS := 4.0 / 3.6
const BACK_SHARE := 0.6         # of the pace walking backwards, a game value
const ACCEL := 8.0              # m/s² the pace comes and goes at, a game value: a stride or two
const TURN_RATE := 2.0          # rad/s on the keys, a game value
## Tobler's hiking function (Tobler 1993, NCGIA Tech. Report 93-1): W = 6 exp(-3.5 |S + 0.05|) km/h on a grade
## S. Only its share of the pace on the flat is used, at the true grade, the ground's over the map's relief.
const TOBLER_K := 3.5
const TOBLER_S0 := 0.05
const RELIEF_SEATTLE := 3.0     # the city's ground is 3x (README, Vertical exaggeration); a ski area's is true
const STRIDE_M := 0.7           # m a step, for the figure

## Up and down stairs: 92 to 95 steps a minute, the self-preferred pace up 13 and 31 floors, held for 9 to 15
## minutes (Halder 2020, The Fight on the Flights, Lund University), in ordinary shoes.
const STAIR_STEPS_MIN := 93.5
const STAIR_CATCH_M := 2.5      # m from a stairway's line that walking along it takes it: its width, and a margin
const STAIR_CONE := 0.7         # the most off its line, as a cosine (45 degrees), that does
const STAIR_LEFT_M := 2.0       # m of it that must be left ahead, or it's the way off it
const STAIR_Y_M := 1.5          # m over or under its ground that isn't on it: a roof over it, a bridge
const STAIR_SIDE_M := 0.45      # m to the side of the line, which may be the rail
const STAIR_WAIT_S := 3.0       # s before a stairway that stopped it can be taken again

## Up a wall: 508 m in 92 minutes, Alex Honnold up Taipei 101 with no rope on 2026-01-25 (CNN), in climbing shoes.
## That's the most this figure can be, with boots on and the plank on the back. Alain Robert took nearly four
## hours, in the wet with an injured elbow (Climbing magazine), about 2.1 m/min.
const CLIMB_M_MIN := 508.0 / 92.0
const CLIMB_MS := CLIMB_M_MIN / 60.0
const WALL_REACH_M := 0.8       # m ahead of the capsule's middle that a wall can be taken hold of
const WALL_GAP_M := 0.05        # m the capsule hangs off the wall
const CHEST_Y_M := 1.2          # m over the soles where the wall in front is read
const STYLE_EVERY_M := 0.2      # m climbed between reads of the wall's style

## Standing reach: the shoulder's height and the arm, as fractions of stature by Drillis and Contini (1966),
## the figure's own bones. 2.2 m at its 1.75 m.
const ARM_REACH_M := RiderFigure.H * 0.818 + RiderFigure.UPPER_ARM + RiderFigure.FOREARM + RiderFigure.HAND_LENGTH
const MANTLE_S := 1.5           # s to get up onto a ledge, a game value
const MANTLE_RISE := 0.7        # the share of that going up, then across
const MANTLE_DEPTHS: Array[float] = [0.6, 0.35, 0.15]  # m past the face to stand: a roof, a ledge, a wall's top
const MIN_LEDGE_M := 0.3        # m over the soles below which there's nothing to mantle: the step takes it
const SKY_M := 800.0            # m over a ledge a ray looks down from, over the tallest thing on any map
const STEP_UP_M := 0.5          # m, the highest ledge walked up without a hand (rider.gd's STEP_UP)
const BINDINGS_S := 2.0         # s to step out of the bindings or click into them, a game value
const EFH_CRASH_M := 3.0        # m of fall that puts the walker down: rider.gd's EFH_CRASH
const DOWN_S := 2.0             # s down, rider.gd's SLIDE_MAX_S
const WADE_M := 0.5             # m of water over the soles that's too deep to walk: sunk, for the session
const WATER_EVERY := 6          # frames between looks for water
const LAND_LAYER := 1
const WATER_LAYER := 4          # rider.gd's

## What a free-ride's heart reads (Biathlon.Heart), a share of the way from rest to maximum. On stairs Halder's
## climbers peaked at 83 to 85 % of maximum heart rate, about 0.75 of the way from Biathlon.HR_REST; game values
## otherwise.
const WALK_EFFORT := 0.2
const STAIR_EFFORT := 0.75
const CLIMB_EFFORT := 0.65

enum Mode { WALK, STAIRS, CLIMB, MANTLE }
## What holds the walker where it stands, its keys let go, for a time: FREE holds nothing; STEPPING_OUT and CLICKING_IN
## are BINDINGS_S in the bindings, DOWN is DOWN_S after a fall. The last a lock is set to wins: a hard landing while
## clicking in calls the click-in off.
enum Lock { FREE, STEPPING_OUT, CLICKING_IN, DOWN }

## A reason this walker can't do what was asked ("Too smooth to climb"), for the HUD.
signal refused(why: String)
## In the bindings, where it stands: ride.gd swaps the rider back in.
signal clicked_in

var mode := Mode.WALK           # _enter() alone writes it
var lock := Lock.FREE
var driver: Object = null
var move := 0.0
var turn := 0.0
var act := false
var profile: Resource
var figure: RiderFigure
var heading := Vector3.FORWARD
var sunk := false               # in over the knees: the session puts it back, as a sunk rider
var fallen: bool:               # down after a fall, for the figure
	get:
		return lock == Lock.DOWN
var falls := 0
var relief := 1.0               # of the map's ground
var stairs: Stairs              # of the map, or null
var facades := Facades.new()
var climbed_m := 0.0            # m gained on walls since place()
var holds_passed := 0           # sills and lintels passed since place()
var stairs_taken: Array = []    # [{name, steps, t}]: every stairway walked to its end since place()
var mantles := 0

var _terrain: Node
var _was_act := false           # act as the driver last set it, before any lock
var _lock_s := 0.0              # s left of the lock
var _air_s := 0.0
var _stair := {}                # the flight being walked ...
var _stair_s := 0.0             # ... m along its line ...
var _stair_sign := 1.0          # ... going this way along it ...
var _stair_side := 1.0          # ... on this side of its line ...
var _stair_t := 0.0             # ... for this long
var _stair_wait_s := 0.0        # s until a stairway can be taken again, after one stopped it (STAIR_WAIT_S)
var _wall_n := Vector3.ZERO     # the wall being climbed
var _style_y := INF             # where its style was last read
var _mantle_from := Vector3.ZERO
var _mantle_to := Vector3.ZERO
var _mantle_t := 0.0
var _phase := 0.0               # rad, the figure's stride
var _pose_state := RiderFigure.Pose.new()
var _fit := PhysicsShapeQueryParameters3D.new()
var _ray := PhysicsRayQueryParameters3D.new()


## Keys and pad: W/S (or the triggers) walk, or go up and down a wall; A/D turn, or go along it; Space climbs,
## mantles, or lets go.
class Keys:
	func drive(w, _delta: float) -> void:
		w.move = Input.get_axis("ride_brake", "ride_tuck")
		w.turn = Input.get_axis("ride_left", "ride_right")
		w.act = Input.is_action_pressed("ride_jump")


## A walk with nowhere to go: it holds a random way for some seconds, and takes a wall it walks into as it
## comes, climbing what it can for a while before letting go. Seeded, so a test repeats.
class RandomWalk:
	const HOLD_MIN_S := 3.0
	const HOLD_MAX_S := 12.0
	const STUCK_MS := 0.2     # m/s under which it counts as stuck
	const STUCK_S := 1.0      # s stuck before it tries the wall in front ...
	const GIVE_UP_S := 2.5    # ... and before it turns away from it
	const CLIMB_MIN_S := 30.0
	const CLIMB_MAX_S := 180.0
	var _rng := RandomNumberGenerator.new()
	var _way := Vector3.ZERO
	var _hold := 0.0
	var _stuck := 0.0
	var _climb_s := 0.0

	func _init(seed_value: int) -> void:
		_rng.seed = seed_value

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


## The map's stairways: where one is, its count of steps and the way along it.
class Stairs:
	const CELL_M := 16.0
	var flights: Array = []     # [{name, steps, xz (PackedVector2Array), along (m at each point), length}]
	var _cells := {}            # Vector2i -> [[flight, segment]]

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

	## The nearest stairway to (x, z) within reach m: {flight, s (m along it), way (along it), m}, or {}.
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

	## The point s m along a flight, and the way along it there.
	static func at_s(f: Dictionary, s: float) -> Array:
		var along: PackedFloat32Array = f.along
		var xz: PackedVector2Array = f.xz
		var k := along.bsearch(s, false) - 1
		k = clampi(k, 0, xz.size() - 2)
		var span := maxf(along[k + 1] - along[k], 1e-4)
		return [xz[k].lerp(xz[k + 1], clampf((s - along[k]) / span, 0.0, 1.0)), (xz[k + 1] - xz[k]).normalized()]


## What a wall is, read from the building mesh's vertex alpha as building.gdshader reads it, and where the
## windows in a punched facade put its holds. The first read in a tile files its walls by where they are.
class Facades:
	enum { NOT_A_FACADE, BLANK, PUNCHED, CURTAIN }
	const SHADER := "res://shaders/building.gdshader"
	const CURTAIN_OVER := 0.75   # the shader's `style > 0.75`
	const WINDOWS_OVER := 0.2    # its `step(0.2, style)`
	const ROOF_NY := 0.6         # its `n.y > 0.6`: snow, not a wall
	const CELL_M := 16.0
	const READ_M := 0.2          # m off the wall a triangle can be and still be the one a ray hit
	## The shader's punched window, in metres of the world: a window 0.5 of the floor high, centred at 0.55 of
	## it, and 0.45 of the bay wide in the middle of a bay.
	const FLOOR_M := 3.4
	const BAY_M := 3.2
	const SILL := 0.30
	const LINTEL := 0.80
	var _tiles := {}             # the mesh's instance id -> {v, c, i, cells} for each surface

	## The style of the wall a ray hit: hit is what intersect_ray returns.
	func style_at(hit: Dictionary) -> int:
		var mi = hit.collider.get_parent() if hit.collider is Node else null
		if not mi is MeshInstance3D or not _is_facade(mi):
			return NOT_A_FACADE
		var id: int = mi.get_instance_id()
		if not _tiles.has(id):
			_tiles[id] = _read(mi.mesh)
		var to_mesh: Transform3D = mi.global_transform.affine_inverse()
		var p: Vector3 = to_mesh * hit.position
		var n: Vector3 = (to_mesh.basis * hit.normal).normalized()
		for s in _tiles[id]:
			var a := _alpha(s, p, n)
			if a >= 0.0:
				return classify(a)
		return BLANK

	static func classify(alpha: float) -> int:
		if alpha > CURTAIN_OVER:
			return CURTAIN
		return PUNCHED if alpha >= WINDOWS_OVER else BLANK

	static func _is_facade(mi: MeshInstance3D) -> bool:
		var m := mi.material_override as ShaderMaterial
		return m != null and m.shader != null and m.shader.resource_path == SHADER

	func _read(mesh: Mesh) -> Array:
		var out := []
		for k in mesh.get_surface_count():
			var a: Array = mesh.surface_get_arrays(k)
			if a[Mesh.ARRAY_COLOR] == null or a[Mesh.ARRAY_INDEX] == null:
				continue
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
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
			out.append({"v": v, "c": a[Mesh.ARRAY_COLOR], "i": idx, "cells": cells})
		return out

	## The alpha of the wall triangle at p (in the mesh's frame) facing n, or -1.
	func _alpha(s: Dictionary, p: Vector3, n: Vector3) -> float:
		var v: PackedVector3Array = s.v
		var idx: PackedInt32Array = s.i
		var from := p + n * READ_M
		var ts: PackedInt32Array = s.cells.get(Vector2i(floori(p.x / CELL_M), floori(p.z / CELL_M)), PackedInt32Array())
		for t in ts:
			var hit = Geometry3D.ray_intersects_triangle(from, -n, v[idx[3 * t]], v[idx[3 * t + 1]], v[idx[3 * t + 2]])
			if hit != null and from.distance_to(hit) < 2.0 * READ_M:
				return s.c[idx[3 * t]].a
		return -1.0

	## The sill or lintel next over y, m of the world: two to a floor.
	static func hold_over(y: float) -> float:
		var v := y / FLOOR_M
		var f := floorf(v)
		var at := v - f
		if at < SILL:
			return (f + SILL) * FLOOR_M
		if at < LINTEL:
			return (f + LINTEL) * FLOOR_M
		return (f + 1.0 + SILL) * FLOOR_M

	## How far along a wall facing n the middle of the nearest window's bay is from p.
	static func to_bay(p: Vector3, n: Vector3) -> Vector3:
		var t := Vector2(-n.z, n.x).normalized()  # the shader's
		var u := Vector2(p.x, p.z).dot(t) / BAY_M
		var off := (floorf(u) + 0.5 - u) * BAY_M
		return Vector3(t.x, 0.0, t.y) * off


func _ready() -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = RADIUS
	shape.height = HEIGHT
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position.y = HEIGHT / 2.0
	add_child(cs)
	floor_max_angle = deg_to_rad(55.0)  # as the rider's
	floor_snap_length = 0.6
	floor_stop_on_slope = true
	floor_block_on_wall = false
	floor_constant_speed = false
	max_slides = 6
	safe_margin = 0.02
	collision_layer = 2
	collision_mask = LAND_LAYER  # water is walked into: see _look_for_water()
	var fit := CapsuleShape3D.new()
	fit.radius = RADIUS - 0.02
	fit.height = HEIGHT - 0.1
	_fit.shape = fit
	_fit.collision_mask = LAND_LAYER
	_ray.collision_mask = LAND_LAYER
	stop()


## Which map this is: "seattle" has stairways and its relief.
func setup(map_key: String) -> void:
	_terrain = get_parent().get_node_or_null("Terrain3D")
	relief = RELIEF_SEATTLE if map_key == "seattle" else 1.0
	stairs = Stairs.new(STAIRS_FILE) if map_key == "seattle" else null


## Off the plank where the rider stood, moving as it moved, in its boots after BINDINGS_S.
func step_out(pos: Vector3, facing: Vector3, v: Vector3, prof: Resource) -> void:
	if profile != prof or figure == null:
		_build_figure(prof)
	place(pos, facing)
	velocity = v
	_lock(Lock.STEPPING_OUT, BINDINGS_S)
	visible = true
	set_physics_process(true)
	driver = Keys.new()


## Starts clicking in, if it's up, on dry land and on something to stand on: "" or why not. clicked_in says when
## it's done. On a stairway it steps off the steps to see; refused, it is back on them where it was.
func click_in() -> String:
	if lock == Lock.CLICKING_IN:
		return ""
	if lock == Lock.DOWN:
		return "Down: up again in a moment"
	if sunk:  # as rider.can_step_out() asks for dry land
		return "Too deep to click in"
	if mode == Mode.STAIRS:
		var at := global_position
		var v := velocity
		_leave_stairs()
		if not is_on_floor():
			global_position = at
			velocity = v
			_enter(Mode.STAIRS)  # the flight, where it is along it and its time on it are as they were
	if mode != Mode.WALK or not is_on_floor():
		return "Nothing to stand on here to click in"
	_lock(Lock.CLICKING_IN, BINDINGS_S)
	return ""


## Out of the game until the rider steps out again.
func stop() -> void:
	visible = false
	set_physics_process(false)
	collision_layer = 0
	collision_mask = 0
	_lock(Lock.FREE, 0.0)


## Standing at pos, with nothing under way.
func place(pos: Vector3, facing: Vector3) -> void:
	collision_layer = 2
	collision_mask = LAND_LAYER
	global_position = pos
	heading = Vector3(facing.x, 0.0, facing.z).normalized()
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


## The one way into a mode: the old mode's exit, then the new one's entry. What a mode starts from (the flight and where
## along it, the wall, the ledge) its caller sets first.
##   - out of STAIRS: the speed is the walk's in plan, and no more than its pace;
##   - into WALK: the floor that is under it now (_find_floor()). Walking reads is_on_floor() first thing, which a climb
##     or a mantle would otherwise leave as it was at the wall's foot: a walker that let go 5 m up walked its first
##     frame as if on the ground;
##   - into CLIMB or MANTLE: at a standstill. A mantle counts, and goes from where the walker is.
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


## Holds the keys for s, or with FREE lets go. One timer counts every lock.
func _lock(what: Lock, s: float) -> void:
	lock = what
	_lock_s = s


## Meets what's under it now: is_on_floor() and its normal are otherwise from wherever it last moved.
func _find_floor() -> void:
	var v := velocity
	velocity = Vector3.DOWN
	move_and_slide()
	velocity = v


## Between the keys and a random walk, for P.
func toggle_pilot(seed_value: int) -> bool:
	driver = Keys.new() if driver is RandomWalk else RandomWalk.new(seed_value)
	return driver is RandomWalk


## How hard this is, for the free-ride's heart (FreeRide.Session.tick).
func effort() -> float:
	var flat := Vector2(velocity.x, velocity.z).length()
	match mode:
		Mode.STAIRS:
			return STAIR_EFFORT if absf(move) > 0.1 else 0.0
		Mode.CLIMB, Mode.MANTLE:
			return CLIMB_EFFORT
	return WALK_EFFORT * minf(flat / WALK_MS, 1.0)


## What the HUD says it's doing.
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


## The fall's equivalent height is the rider's: the speed into what it landed on, squared over 2g.
func _land(v: Vector3) -> void:
	var into := maxf(-v.dot(get_floor_normal()), 0.0)
	_air_s = 0.0
	if into * into / (2.0 * G) > EFH_CRASH_M:
		_lock(Lock.DOWN, DOWN_S)
		falls += 1
		velocity = Vector3.ZERO


## Tobler's share of the pace on the flat, going along way on a floor with normal n, at the true grade.
func _slope_share(n: Vector3, way: Vector3) -> float:
	var grade := -(n.x * way.x + n.z * way.z) / maxf(n.y, 0.1) / relief
	return exp(-TOBLER_K * (absf(grade + TOBLER_S0) - TOBLER_S0))


## Over a step low enough not to need a hand, as the rider steps up a ledge (rider.gd's _step_up).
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


## Space: mantle what's in front if it's within reach, or climb it if it has holds. Says why not otherwise.
func _take_hold() -> bool:
	var face := _face_ahead(global_position, heading)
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


## The wall ahead of a body at p facing way, at the chest or the knee: what intersect_ray gives, or {}.
func _face_ahead(p: Vector3, way: Vector3) -> Dictionary:
	for y in [CHEST_Y_M, 0.5]:
		var hit := _cast(p + Vector3.UP * y, p + Vector3.UP * y + way * WALL_REACH_M)
		if not hit.is_empty() and hit.normal.y < 0.5:
			return hit
	return {}


## A ray on the land's layer. The buildings' colliders are one-sided: a ray or a body from inside one passes out
## through its walls, whatever the query asks for.
func _cast(from: Vector3, to: Vector3) -> Dictionary:
	_ray.from = from
	_ray.to = to
	_ray.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(_ray)


## Where to stand on top of a wall met at face, its normal n, from soles at y: up to arm's reach over them,
## with room to stand there and a clear way up and over. Vector3.INF if there's none.
func _ledge(face: Vector3, n: Vector3, y: float) -> Vector3:
	var over := y + ARM_REACH_M
	for depth in MANTLE_DEPTHS:
		var q := face - n * depth
		var hit := _cast(Vector3(q.x, over + 0.05, q.z), Vector3(q.x, y + MIN_LEDGE_M, q.z))
		if hit.is_empty() or hit.normal.y < cos(floor_max_angle):
			continue
		# On a pitched roof the capsule's round foot touches it uphill of its soles.
		var top: Vector3 = hit.position + Vector3.UP * (RADIUS * (1.0 / hit.normal.y - 1.0) + 0.05)
		if not _fits(top) or _under_something(top):
			continue
		var here := Vector3(global_position.x, top.y + HEIGHT - 0.1, global_position.z)
		if not _cast(global_position + Vector3.UP * (HEIGHT - 0.1), here).is_empty():
			continue  # a balcony or an overhang over the head
		if not _cast(here, top + Vector3.UP * (HEIGHT - 0.1)).is_empty():
			continue
		return top
	return Vector3.INF


## Whether the capsule, a touch smaller, has room with its soles at p. Going along a line of its own, a stairway
## or a wall, only what's built counts: not the bumps in a 3x ramp, nor a stairway's own rail.
func _fits(p: Vector3, built_only := false) -> bool:
	_fit.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * (HEIGHT / 2.0))
	_fit.exclude = [get_rid()]
	for h in get_world_3d().direct_space_state.intersect_shape(_fit, 8):
		if built_only and h.collider is Node and (h.collider == _terrain or h.collider.is_in_group("rail")):
			continue
		return false
	return true


## Whether anything is over p. A lower part's roof can run on inside the taller part beside it, where nothing
## would stop the body, so a ledge has to be under open sky. That turns down a ledge under a bridge too.
func _under_something(p: Vector3) -> bool:
	return not _cast(p + Vector3.UP * SKY_M, p + Vector3.UP * HEIGHT).is_empty()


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
	_enter(Mode.CLIMB)
	var to: Vector3 = face.position + n * (RADIUS + WALL_GAP_M)
	to.y = global_position.y
	# To the middle of a bay, where the windows are, if the wall goes on that far.
	var bay := Facades.to_bay(to, n)
	var there := _cast(to + bay + Vector3.UP * CHEST_Y_M, to + bay + Vector3.UP * CHEST_Y_M - n * WALL_REACH_M)
	if not there.is_empty() and _flat(there.normal).dot(n) > 0.95 and _fits(to + bay + Vector3.UP * 0.5, true):
		to += bay
		to.y = _over_ground(to)
	figure.ease_by(global_position - to)
	global_position = to
	heading = -n


## One frame on the wall. Over the top it mantles; off the holds, the ground or the wall's end, it stops.
func _climb(delta: float, pressed: bool) -> void:
	if pressed:
		_let_go()
		return
	var n := _wall_n
	velocity = Vector3.ZERO
	var y := global_position.y
	if move > 0.1:
		var face := _cast(global_position + Vector3.UP * CHEST_Y_M, global_position + Vector3.UP * CHEST_Y_M - n * WALL_REACH_M)
		var at: Vector3 = face.position if not face.is_empty() else global_position - n * (RADIUS + WALL_GAP_M)
		var top := _ledge(at, n, y)
		if top != Vector3.INF:
			_start_mantle(top)
			return
	var side := n.cross(Vector3.UP)  # + right, looking at the wall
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
	var nn := _flat(hit.normal)
	var off: Vector3 = hit.position + nn * (RADIUS + WALL_GAP_M)
	to.x = off.x
	to.z = off.z
	to.y = _over_ground(to)
	if not _fits(to + Vector3.UP * 0.5, true):
		refused.emit("No room to climb on")
		return
	var over := Facades.hold_over(y)
	if to.y >= over and y < over:
		holds_passed += 1
	climbed_m += step.y
	_wall_n = nn
	heading = -nn
	global_position = to


## Off the wall with a push away from it, onto whatever is under it: the ground at the wall's foot, or the air.
func _let_go() -> void:
	velocity = _wall_n * 0.5
	_enter(Mode.WALK)


## Takes the stairway it's walking along, if it's on its ground with enough of it left that way.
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
	var side := Vector3(at[1].y, 0.0, -at[1].x)  # to the right of the line's way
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


## The place s m along a flight, to one side of its line, on its ground (or at y where there's none).
func _stair_point(f: Dictionary, s: float, side_sign: float, y: float) -> Vector3:
	var at: Array = Stairs.at_s(f, s)
	var side := Vector3(at[1].y, 0.0, -at[1].x) * side_sign * STAIR_SIDE_M
	var q := Vector3(at[0].x, y, at[0].y) + side
	var h: float = _ground_height(q)
	if not is_nan(h):
		q.y = h
	return q


## q's height, or the ground's where that's higher.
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
	var walked := to - from  # this frame's way along the steps: a swap to the line's far side below adds none to it
	if not _fits(to + Vector3.UP * 0.5, true):
		# Round it on the far side of the line, or give up on these steps for a moment.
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
	# The swap is 0.9 m across in a frame, 54 m/s, which the chase camera, the HUD's km/h and the figure's stride
	# would read as speed. The figure eases across it instead.
	velocity = walked / delta
	_phase += PI * STAIR_STEPS_MIN / 60.0 * delta * going
	if ended:
		stairs_taken.append({"name": f.name, "steps": f.steps, "t": _stair_t})
		_leave_stairs()


## Back to walking from a stairway: its ramp may be steeper than a floor, so the capsule is lifted clear of it
## and let down onto what's there.
func _leave_stairs() -> void:
	global_position += Vector3.UP * 0.35
	move_and_collide(Vector3.DOWN * 0.6)
	_enter(Mode.WALK)


## Too deep to walk in a lake's or the Sound's collider: on this layer a walker has no footing, so it goes on
## down, and the session counts it sunk. The look comes down from SKY_M over the soles, not from the head: a ray
## that starts under a water's surface doesn't meet it, and a walker off a dock's end is soon deeper than it is
## tall, 21 m under the Sound at the Fauntleroy dock (task O1).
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


## Hands the figure this frame's state, the plank on its back.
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
		_pose_holds(p)
	else:
		if mode == Mode.WALK:
			_phase += PI * flat / STRIDE_M * delta
		p.step_phase = _phase
		p.stride = clampf(flat / WALK_MS, 0.0, 1.0) * STRIDE_M / 2.0
		p.step_lift = 0.12 if mode == Mode.WALK else 0.3
	figure.pose(p, delta)


## The next hold in reach goes to one hand, the other a little under it, turn about as the holds go by.
func _pose_holds(p: RiderFigure.Pose) -> void:
	var y := global_position.y
	var lead := Facades.hold_over(y + 0.4)
	var even := int(floorf(lead / (Facades.FLOOR_M / 2.0))) % 2 == 0
	var reach := lead - y
	var other := maxf(reach - 0.45, 0.6)
	p.hold_l = reach if even else other
	p.hold_r = other if even else reach
