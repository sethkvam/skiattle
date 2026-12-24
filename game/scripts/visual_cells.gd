extends Node3D
## Streams presentation-only detail around the active camera in 64 m world cells (task V12).
##
## A cell's key is `(floor(x / 64), floor(z / 64))` on world metres, counted from the world origin, so 16 x 16 cells
## fill each 1,024 m tree tile exactly and every cell lies in one tile. Providers (`Provider`, below) own what a
## cell shows: V13's trees and V7's street kits each register one with `add_provider()`. This node only decides which
## cells each provider builds, when a finished build is shown, and when it goes.
##
## The order a provider can rely on, per cell: `build` starts the work while the distant visual stays up, the provider
## answers with `Ticket.finish()` then or any number of frames later, `activate` swaps the replacement in, and
## `evict` swaps the distant visual back. A build the camera left behind is cancelled. If its answer still comes, the
## payload goes to `discard` and is never shown, even when the same cell has been asked for again since.
##
## Each update looks only at the cells in a window around the camera and at the ones it holds, never at a list of
## the map's cells, so its work doesn't grow with the map. Attached by `seattle.gd` and `resort.gd`. Adds no colliders
## and reads nothing but the camera, so it can't move a ride.
##
## Two teardown rules for providers, because leaving the tree calls `evict` and `discard` for every cell at once, and
## stops builds that are still running:
##  1. Parent a provider's nodes under this node (`VisualCells`), or free them with `queue_free()` in `evict` and
##     `discard`. Never `free()` a child of the map's root from them: the root is in the middle of leaving the tree.
##  2. A provider that starts `WorkerThreadPool` tasks waits for each one (`wait_for_task_completion()`) in `cancel()`
##     as well as in `activate` and `discard`. A build the camera left is cancelled, and when `cancel()` returns true,
##     or the answer is a null result, neither `activate` nor `discard` is called for it. The provider waits for such a
##     task itself, or Godot 4.7.2 crashes on quitting. A build nobody cancelled may answer null too, and `cancel()` is
##     also called in the middle of play, where a wait holds the frame: have tasks read `is_cancelled()` and stop early.

## Version of the coordinate contract in `metadata()`. Raise it when a key would name different ground.
const SCHEMA_VERSION := 1
## Side length (m) of a cell.
const CELL_M := 64.0
## World `(x, z)` of the corner shared by cells `(0, 0)` and `(-1, -1)`.
const ORIGIN_XZ := Vector2.ZERO
## Unit of every coordinate and distance here.
const UNITS := "m"
## The coordinate contract `metadata()` returns, in types JSON keeps.
const CONTRACT := {
	"schema_version": SCHEMA_VERSION, "cell_m": CELL_M, "origin_xz": [ORIGIN_XZ.x, ORIGIN_XZ.y], "units": UNITS,
}
## Side length (m) of the tree tiles the cells divide.
const TILE_M := 1024.0
## Cells along one side of a tree tile.
const CELLS_PER_TILE := 16
## Node name given by `attach()`.
const NODE := "VisualCells"
## Furthest `unload_m` a provider may ask for (m). It bounds the window a plan looks at.
const MAX_RADIUS_M := 512.0
## A camera that moves further than this (m) in one update, plus `JUMP_SPEED_MPS` for each second the update covers,
## has jumped: its velocity is forgotten.
const JUMP_M := CELL_M
## Speed (m/s) a camera may fly at and still not have jumped. A long frame's travel is no jump.
const JUMP_SPEED_MPS := 200.0
## Rank bonus (m) of a cell already held, when `max_resident` leaves out some of the cells that are wanted. A held cell
## stays until another is nearer by more than this, inside `load_m` or in the band past it, so a camera dithering over a
## tie or over `load_m` doesn't swap them back and forth.
const HOLD_M := CELL_M * 0.5
## Most time (s) without a finite camera position that is counted in with the next good frame. It bounds how far the
## camera may have come back without having jumped.
const LOST_MAX_S := 5.0
## Time constant (s) of the velocity estimate, long enough to even out frames with no physics tick in them.
const VELOCITY_SMOOTH_S := 0.25
## Environment variable that sets `mode` for one run: `on` or `off`.
const ENV := "SKIATTLE_NEAR_DETAIL"
## Shadow tiers (`settings.gd`) that get near detail. Each preset has its own tier, so Low goes without, and
## a custom mix goes by its shadows.
const DETAIL_SHADOWS: Array[String] = ["medium", "high", "ultra"]

## AUTO follows the graphics settings, ON and OFF don't.
enum Mode { AUTO, ON, OFF }
## A ticket's life: BUILDING, READY (finished, waiting its turn), then ACTIVE, or EMPTY when the build had nothing to
## show. CANCELLED and EVICTED are final.
enum State { BUILDING, READY, ACTIVE, EMPTY, CANCELLED, EVICTED }

## Most cells held at once over all providers, in any state from BUILDING to EMPTY. The nearest win.
@export var max_resident := 160
## Most builds unanswered or waiting to be shown, cancelled ones still running included.
@export var max_pending := 8
## Most builds started in one update.
@export var max_builds_per_frame := 2
## Most finished builds shown in one update.
@export var max_activations_per_frame := 2
## Most shown cells taken down in one update.
@export var max_evicts_per_frame := 4
## Seconds of travel to build ahead of the camera. 0 turns prefetching off.
@export var prefetch_s := 2.0
## Furthest the prefetch may lead the camera (m).
@export var prefetch_max_m := 128.0
## Distance (m) the camera, or the point it is heading for, moves before the cells are planned again.
@export var replan_m := 8.0

## Node followed in place of the viewport's active camera, for tests and captures.
var target: Node3D
## Set with `set_mode()`.
var mode := Mode.AUTO
## True while cells may be built: `mode` and, under AUTO, the graphics settings. Read only.
var enabled := true
## Smoothed ground velocity (m/s, world x and z) of the followed camera. Read only.
var velocity := Vector2.ZERO

## Counters. `resident` (shown cells), `pending`, `draining` (cancelled builds still running, counted in `pending`),
## `queued` and `resident_bytes` are current; the `peak_*` and `max_*` ones are maxima, the `frame_*` ones belong to
## the last update, and the rest are totals. `touched` counts every cell looked at: the window's and the held ones.
var stats := {
	"resident": 0, "pending": 0, "draining": 0, "queued": 0, "resident_bytes": 0,
	"peak_held": 0, "peak_pending": 0, "peak_queued": 0, "peak_resident_bytes": 0,
	"frame_touched": 0, "frame_builds": 0, "frame_activations": 0, "frame_evicts": 0,
	"max_frame_touched": 0, "last_update_usec": 0, "max_update_usec": 0,
	"plans": 0, "touched": 0, "builds": 0, "activations": 0, "evicts": 0, "empties": 0, "cancels": 0,
	"stale": 0, "over_cap": 0, "jumps": 0, "camera_changes": 0, "bad_frames": 0,
}

var _indices := {}    # StringName -> provider index
var _providers := {}  # provider index -> Provider, in the order they were added
var _slots := {}      # Vector3i(cell.x, cell.y, provider index) -> Ticket
var _queue: Array[Vector3i] = []        # cells to build, nearest first
var _finished: Array[Ticket] = []       # builds to show, in the order they finished
var _leaving: Array[Ticket] = []        # shown cells to take down
var _next_index := 0
var _generation := 0
var _dirty := true    # plan again whatever the camera did
var _camera_id := 0
var _at := Vector2.ZERO
var _planned_at := Vector2.ZERO
var _planned_ahead := Vector2.ZERO
var _lost_s := 0.0    # seconds of frames whose camera position wasn't finite, to LOST_MAX_S, counted in with the next good one


## What one kind of detail shows in a cell. Extend it (`extends "res://scripts/visual_cells.gd".Provider`) and
## register it with `add_provider()`. Every method is called on the main thread.
##
## The provider owns its nodes and its distant visuals. It keeps the distant visual of a cell up until `activate`, and
## after `evict` nothing of the cell's payload may be left. The manager never enumerates a provider's cells, so
## `has_cell` has to answer from an index and not by a search.
class Provider extends RefCounted:
	## Cells nearer the camera than this (m, to the cell's nearest edge) are built.
	var load_m := 160.0
	## Built cells stay until they are further than this (m). The gap to `load_m` is the hysteresis.
	var unload_m := 224.0

	## The contract the provider's data was written to, checked by `add_provider()`. A provider that reads a file
	## returns the file's own header.
	func metadata() -> Dictionary:
		return CONTRACT

	## True if the provider has anything to show in `_cell`. A held cell whose answer turns false goes at the next plan.
	func has_cell(_cell: Vector2i) -> bool:
		return false

	## Starts building `ticket.cell`. Answer once with `ticket.finish()`, before returning, in a later frame or from a
	## worker thread. Touch nothing on screen yet. A provider that starts a `WorkerThreadPool` task has to wait for it
	## (`wait_for_task_completion()`) in `activate` and `discard`, and in `cancel()`: a cancelled build, or one that
	## answers null, never reaches the first two. Godot 4.7.2 crashes on quitting with such a task never waited for.
	func build(ticket: Ticket) -> void:
		ticket.finish()

	## Asks for `_ticket`'s build to stop. Return true if it has and no answer will come, after waiting for any
	## `WorkerThreadPool` task of it. False means it runs on and will still call `finish()`; until then it counts
	## against `max_pending`, and the answer goes to `discard`. It is also called as the node leaves the tree.
	func cancel(_ticket: Ticket) -> bool:
		return false

	## Shows `_payload` and hides the cell's distant visual, in the same call so neither a gap nor both is drawn.
	func activate(_cell: Vector2i, _payload: Variant) -> void:
		pass

	## Brings the cell's distant visual back and frees `_payload`, with `queue_free()` unless its parent is the
	## `VisualCells` node. It is also called as the node leaves the tree.
	func evict(_cell: Vector2i, _payload: Variant) -> void:
		pass

	## Frees a `_payload` that was never shown, by the same rule as `evict`, and waits for its task.
	func discard(_cell: Vector2i, _payload: Variant) -> void:
		pass


## One request to build one cell. `generation` is different for every request, so an answer to an old one can't be
## taken for the answer to a newer request for the same cell.
class Ticket extends RefCounted:
	var cell: Vector2i
	## `(cell.x, cell.y, provider index)`, the manager's own key.
	var key: Vector3i
	var generation: int
	var provider: Provider
	var state := State.BUILDING
	var payload: Variant
	var bytes := 0
	var _cells: Node
	var _answered := false

	func _init(cells: Node, for_provider: Provider, for_key: Vector3i, number: int) -> void:
		_cells = cells
		provider = for_provider
		key = for_key
		cell = Vector2i(for_key.x, for_key.y)
		generation = number

	## True once the result is no longer wanted. A long build may read it to stop early, and still has to `finish()`.
	func is_cancelled() -> bool:
		return state == State.CANCELLED

	## Answers the request with what `activate` should get and its size in bytes. A null `result` means there is nothing to
	## show: the distant visual stays. From a worker thread the answer is handed to the main thread.
	func finish(result: Variant = null, size_bytes := 0) -> void:
		if OS.get_thread_caller_id() != OS.get_main_thread_id():
			var me := self  # held by the lambda until the main thread runs it
			(func() -> void: me.finish(result, size_bytes)).call_deferred()
			return
		if not _answered and is_instance_valid(_cells):
			_answered = true
			_cells._on_finished(self, result, size_bytes)
			return
		if _answered:
			push_warning("visual cells: a build of %s was answered twice" % cell)
		_answered = true
		if result != null:
			provider.discard(cell, result)


## Adds a `VisualCells` node under `root` and returns it. With no provider registered it does nothing each frame.
static func attach(root: Node3D) -> Node3D:
	var cells: Node3D = load("res://scripts/visual_cells.gd").new()
	cells.name = NODE
	root.add_child(cells)
	return cells


## Returns the coordinate contract, in types JSON keeps, for the header of a data file keyed by cell.
static func metadata() -> Dictionary:
	return CONTRACT.duplicate(true)


## Says how `other`, a header like `metadata()`'s, disagrees with this contract, or "" if it doesn't. A file with a
## header of its own (V14's `index.json`, with its `format_version` and CRS origin) keeps the contract's four
## keys in a `grid` dictionary, and that is what is checked; its other keys are the file's. Without a `grid`, the keys
## are read from `other` itself. Further keys are ignored, and numbers may come as JSON's floats.
static func mismatch(other: Dictionary) -> String:
	if other.has("grid"):
		if not other.grid is Dictionary:
			return "grid is not a dictionary"
		var why := _mismatch_keys(other.grid)
		return "grid: " + why if why != "" else ""
	return _mismatch_keys(other)


static func _mismatch_keys(other: Dictionary) -> String:
	for key: String in CONTRACT:
		if not other.has(key):
			return "no %s" % key
		var got: Variant = other[key]
		if key == "origin_xz" and got is Vector2:
			got = [got.x, got.y]
		var same := false
		if CONTRACT[key] is Array:
			same = got is Array and got.size() == 2 and _same_number(got[0], CONTRACT[key][0]) and _same_number(got[1], CONTRACT[key][1])
		elif CONTRACT[key] is String:
			same = got is String and got == CONTRACT[key]
		else:
			same = _same_number(got, CONTRACT[key])
		if not same:
			return "%s is %s, not %s" % [key, got, CONTRACT[key]]
	return ""


static func _same_number(a: Variant, b: Variant) -> bool:
	return (a is float or a is int) and float(a) == float(b)


## Returns the cell holding world point `p`. A point on an edge belongs to the cell on its +x or +z side.
static func cell_of(p: Vector3) -> Vector2i:
	return cell_at(Vector2(p.x, p.z))


## Returns the cell holding world `(x, z)`.
static func cell_at(xz: Vector2) -> Vector2i:
	return Vector2i(floori((xz.x - ORIGIN_XZ.x) / CELL_M), floori((xz.y - ORIGIN_XZ.y) / CELL_M))


## Returns the 1,024 m tile holding `cell`, counted from the world origin. The pipeline's tile files count from the map's
## north-west corner, a whole number of these away.
static func tile_of(cell: Vector2i) -> Vector2i:
	return Vector2i(floori(float(cell.x) / CELLS_PER_TILE), floori(float(cell.y) / CELLS_PER_TILE))


## Returns the ground `cell` covers, in world `(x, z)`.
static func cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(ORIGIN_XZ + Vector2(cell) * CELL_M, Vector2(CELL_M, CELL_M))


## Returns the distance (m) from world `(x, z)` to the nearest point of `cell`, 0 inside it.
static func distance_to_cell(xz: Vector2, cell: Vector2i) -> float:
	var r := cell_rect(cell)
	return xz.distance_to(xz.clamp(r.position, r.end))


func _enter_tree() -> void:
	process_priority = 100  # after the free camera has moved
	var forced := OS.get_environment(ENV).to_lower()
	if forced in ["on", "off"]:
		mode = Mode.ON if forced == "on" else Mode.OFF
	var settings := get_node_or_null("/root/Settings")
	if settings:
		settings.changed.connect(_refresh)
	_refresh()


func _ready() -> void:
	_refresh()  # Godot turns `_process` on just before this, whatever `_enter_tree` chose


func _exit_tree() -> void:
	var settings := get_node_or_null("/root/Settings")
	if settings and settings.changed.is_connected(_refresh):
		settings.changed.disconnect(_refresh)
	clear()


func _process(delta: float) -> void:
	update(delta)


## Registers `provider` under `id`. Refuses it, with a warning, when `id` is taken, its data was written to another
## contract, or its distances don't leave a hysteresis band within `MAX_RADIUS_M`.
func add_provider(id: StringName, provider: Provider) -> bool:
	var why := mismatch(provider.metadata())
	if _indices.has(id):
		why = "the name is taken"
	elif why == "" and not (provider.load_m > 0.0 and provider.unload_m > provider.load_m and provider.unload_m <= MAX_RADIUS_M):
		why = "load_m %.0f and unload_m %.0f: need 0 < load < unload <= %.0f" % [provider.load_m, provider.unload_m, MAX_RADIUS_M]
	if why != "":
		push_warning("visual cells: %s refused: %s" % [id, why])
		return false
	_indices[id] = _next_index
	_providers[_next_index] = provider
	_next_index += 1
	_dirty = true
	_refresh()
	return true


## Takes down every cell of the provider registered under `id` at once and forgets it.
func remove_provider(id: StringName) -> void:
	if not _indices.has(id):
		return
	var index: int = _indices[id]
	for t: Ticket in _slots.values():
		if t.key.z == index:
			_drop(t)
	_indices.erase(id)
	_providers.erase(index)
	_queue = _queue.filter(func(key: Vector3i) -> bool: return key.z != index)
	_forget_dropped()
	_dirty = true
	_refresh()


## Returns the provider registered under `id`, or null.
func provider(id: StringName) -> Provider:
	return _providers.get(_indices.get(id))


## Sets `mode`. Turning detail off takes every cell down at once and leaves the distant visuals.
func set_mode(to: Mode) -> void:
	mode = to
	_refresh()


## Returns the node whose position the cells follow: `target`, or the viewport's active camera, whichever of the chase,
## free, scope or spectator cameras that is. Null when there is neither.
func camera() -> Node3D:
	if is_instance_valid(target) and target.is_inside_tree():
		return target
	return get_viewport().get_camera_3d() if is_inside_tree() else null


## Returns true while `cell` of provider `id` shows its replacement. Its distant visual is up otherwise.
func is_active(id: StringName, cell: Vector2i) -> bool:
	var t: Ticket = _slots.get(Vector3i(cell.x, cell.y, _indices.get(id, -1)))
	return t != null and t.state == State.ACTIVE


## Returns the cells of provider `id` that show their replacement.
func active_cells(id: StringName) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var index: int = _indices.get(id, -1)
	for key: Vector3i in _slots:
		if key.z == index and _slots[key].state == State.ACTIVE:
			out.append(Vector2i(key.x, key.y))
	return out


## Asks for the cells to be planned again on the next update, as when a provider's `has_cell()` answers have changed.
## It builds, cancels and takes down nothing itself. That plan lets go of the cells whose answer turned false; cells that
## are still wanted stay as they are, and so do other providers'.
func request_replan() -> void:
	_dirty = true


## Returns true when the last plan is carried out: nothing to build, show or take down. A node that is off, or has no
## provider, has nothing to wait for, so it is always settled.
func is_settled() -> bool:
	if not enabled or _providers.is_empty():
		return true
	return not _dirty and _queue.is_empty() and _leaving.is_empty() and stats.pending == 0


## Follows the camera and does one frame's share of the work. `_process` calls it.
func update(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	stats.frame_touched = 0
	stats.frame_builds = 0
	stats.frame_activations = 0
	stats.frame_evicts = 0
	if not enabled or _providers.is_empty():
		return
	var cam := camera()
	if cam:
		var ahead := _follow(cam, delta)
		if _camera_id != 0 and (_dirty or _at.distance_to(_planned_at) > replan_m or ahead.distance_to(_planned_ahead) > replan_m):
			_plan(ahead)  # not before the camera has had one good position
	_take_down()
	_start_builds()
	_show_finished()
	stats.queued = _queue.size()
	stats.touched += stats.frame_touched
	stats.max_frame_touched = maxi(stats.max_frame_touched, stats.frame_touched)
	stats.last_update_usec = Time.get_ticks_usec() - t0
	stats.max_update_usec = maxi(stats.max_update_usec, stats.last_update_usec)


## Cancels every build and takes every cell down at once, leaving the distant visuals. Providers stay registered, and the
## next update starts again.
func clear() -> void:
	for t: Ticket in _slots.values():
		_drop(t)
	_queue.clear()
	stats.queued = 0
	_forget_dropped()
	velocity = Vector2.ZERO
	_camera_id = 0
	_lost_s = 0.0
	_dirty = true


# Works out `enabled` from the mode and the settings, and stops the node's frames when it has nothing to do.
func _refresh() -> void:
	var on := mode == Mode.ON
	if mode == Mode.AUTO:
		var settings := get_node_or_null("/root/Settings") if is_inside_tree() else null
		on = settings == null or settings.values.get("shadows") in DETAIL_SHADOWS
	if enabled and not on:
		clear()
	enabled = on
	set_process(enabled and not _providers.is_empty())


# Updates the position and velocity from the camera and returns the point it is heading for. A different camera or a
# jump starts the velocity again, so neither reads as speed. A frame whose camera position isn't a number changes
# nothing, and its time is counted in with the next good frame, so the velocity never sees the gap as speed.
func _follow(cam: Node3D, delta: float) -> Vector2:
	var pos := cam.global_position
	if not (is_finite(pos.x) and is_finite(pos.z)):
		stats.bad_frames += 1
		if is_finite(delta) and delta > 0.0:
			_lost_s = minf(_lost_s + delta, LOST_MAX_S)
		return _heading()
	var p := Vector2(pos.x, pos.z)
	var dt := (delta if is_finite(delta) and delta > 0.0 else 0.0) + _lost_s
	_lost_s = 0.0
	var moved := p - _at
	var known := _camera_id != 0
	var jumped := known and moved.length() > JUMP_M + JUMP_SPEED_MPS * dt
	if jumped:
		stats.jumps += 1
	if known and cam.get_instance_id() != _camera_id:
		stats.camera_changes += 1
		velocity = Vector2.ZERO
	elif jumped or not known:
		velocity = Vector2.ZERO
	elif dt > 0.0:
		var to := velocity.lerp(moved / dt, 1.0 - exp(-dt / VELOCITY_SMOOTH_S))
		velocity = to if to.is_finite() else Vector2.ZERO
	_camera_id = cam.get_instance_id()
	_at = p
	return _heading()


# The point the camera is heading for, `prefetch_s` ahead along its velocity.
func _heading() -> Vector2:
	return _at + (velocity * prefetch_s).limit_length(prefetch_max_m)


# Decides which cells to build, keep and take down. Looks at the window each provider's `load_m` spans around the
# camera and the point ahead, and at the held cells, and at nothing else.
func _plan(ahead: Vector2) -> void:
	_planned_at = _at
	_planned_ahead = ahead
	_dirty = false
	stats.plans += 1
	var touched := 0
	var wanted := []  # [0 round the camera: inside load_m, or held inside unload_m, 1 only ahead; rank (m); key]
	var in_reach := {}
	for index: int in _providers:
		var provider: Provider = _providers[index]
		var reach := Vector2(provider.load_m, provider.load_m)
		var lo := cell_at(_at.min(ahead) - reach)
		var hi := cell_at(_at.max(ahead) + reach)
		for cz in range(lo.y, hi.y + 1):
			for cx in range(lo.x, hi.x + 1):
				touched += 1
				var cell := Vector2i(cx, cz)
				var near := distance_to_cell(_at, cell)
				if minf(near, distance_to_cell(ahead, cell)) < provider.load_m and provider.has_cell(cell):
					var key := Vector3i(cx, cz, index)
					in_reach[key] = true
					if not _slots.has(key):
						wanted.append([0 if near < provider.load_m else 1, near, key])

	# Held cells past unload_m go, and so do those the provider no longer has. The rest are ranked HOLD_M nearer than they
	# are, on both sides of load_m, so the cap swaps cells only for ones clearly nearer.
	_leaving.clear()
	for key: Vector3i in _slots.keys():
		touched += 1
		var t: Ticket = _slots[key]
		var near := distance_to_cell(_at, t.cell)
		if not in_reach.has(key):
			if minf(near, distance_to_cell(ahead, t.cell)) > t.provider.unload_m or not t.provider.has_cell(t.cell):
				_release(t)
				continue
		wanted.append([0 if near <= t.provider.unload_m else 1, near - HOLD_M, key])
	wanted.sort()  # by distance, then by key, so the order never depends on how the window was walked
	if wanted.size() > max_resident:
		for w: Array in wanted.slice(max_resident):
			if in_reach.has(w[2]):
				stats.over_cap += 1
			if _slots.has(w[2]):
				_release(_slots[w[2]])
		wanted.resize(max_resident)

	_queue.clear()
	for w: Array in wanted:
		if not _slots.has(w[2]):
			_queue.append(w[2])
	stats.frame_touched = touched
	stats.peak_queued = maxi(stats.peak_queued, _queue.size())


# Lets a held cell go: a build at once, a shown one when the frame budget reaches it.
func _release(t: Ticket) -> void:
	if t.state == State.ACTIVE:
		_leaving.append(t)
	else:
		_drop(t)


# Ends a held cell now, whatever state it is in.
func _drop(t: Ticket) -> void:
	_slots.erase(t.key)
	match t.state:
		State.ACTIVE:
			t.state = State.EVICTED
			stats.resident -= 1
			stats.resident_bytes -= t.bytes
			stats.evicts += 1
			t.provider.evict(t.cell, t.payload)
		State.READY:
			t.state = State.CANCELLED
			stats.cancels += 1
			stats.pending -= 1
			stats.resident_bytes -= t.bytes
			t.provider.discard(t.cell, t.payload)
		State.BUILDING:
			t.state = State.CANCELLED
			stats.cancels += 1
			stats.draining += 1
			if t.provider.cancel(t) and not t._answered:  # `cancel` may have answered it itself
				t._answered = true
				stats.pending -= 1
				stats.draining -= 1
	t.payload = null


# Clears the work lists of cells that `_drop` ended outside a plan.
func _forget_dropped() -> void:
	_finished = _finished.filter(func(t: Ticket) -> bool: return t.state == State.READY)
	_leaving = _leaving.filter(func(t: Ticket) -> bool: return t.state == State.ACTIVE)


func _take_down() -> void:
	while stats.frame_evicts < max_evicts_per_frame and not _leaving.is_empty():
		_drop(_leaving.pop_front())
		stats.frame_evicts += 1


func _start_builds() -> void:
	while (stats.frame_builds < max_builds_per_frame and stats.pending < max_pending and _slots.size() < max_resident
			and not _queue.is_empty()):
		var key: Vector3i = _queue.pop_front()
		_generation += 1
		var t := Ticket.new(self, _providers[key.z], key, _generation)
		_slots[key] = t
		stats.pending += 1
		stats.builds += 1
		stats.frame_builds += 1
		stats.peak_held = maxi(stats.peak_held, _slots.size())
		stats.peak_pending = maxi(stats.peak_pending, stats.pending)
		t.provider.build(t)


func _show_finished() -> void:
	while stats.frame_activations < max_activations_per_frame and not _finished.is_empty():
		var t: Ticket = _finished.pop_front()
		if t.state != State.READY:
			continue  # cancelled while it waited
		t.state = State.ACTIVE
		stats.pending -= 1
		stats.resident += 1
		stats.activations += 1
		stats.frame_activations += 1
		t.provider.activate(t.cell, t.payload)


# Takes a build's answer, from `Ticket.finish()`.
func _on_finished(t: Ticket, result: Variant, size_bytes: int) -> void:
	if t.state == State.CANCELLED:
		stats.pending -= 1
		stats.draining -= 1
		stats.stale += 1
		if result != null:
			t.provider.discard(t.cell, result)
		return
	if result == null:
		t.state = State.EMPTY
		stats.pending -= 1
		stats.empties += 1
		return
	t.state = State.READY
	t.payload = result
	t.bytes = size_bytes
	stats.resident_bytes += size_bytes
	stats.peak_resident_bytes = maxi(stats.peak_resident_bytes, stats.resident_bytes)
	_finished.append(t)
