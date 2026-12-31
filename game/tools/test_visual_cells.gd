# Headless check of the near-detail cells (scripts/visual_cells.gd, task V12) with a made-up provider, no map loaded:
#   - keys on both sides of zero, on cell edges and on 1,024 m tile edges, against the city's own tree tiles;
#   - the contract's header round JSON, and headers and distances that must be refused;
#   - a path that crosses a tile corner, turns back, circles the corner and teleports, with every build late: after
#     each update one owner per cell, one of its two visuals up, and every budget kept; where it stops, the cells held
#     are the ones a brute-force scan says;
#   - hysteresis, prefetch ahead of travel, a jump there and back while builds run, and the cap on held cells;
#   - ten times as many far cells: the same cells touched, bytes and work;
#   - a worker thread's answers, real cameras swapped in the viewport, the graphics presets, and leaving the tree,
#     also with 80 ms worker tasks in flight that the provider waits for in cancel();
#   - a camera frame that isn't a number, a long frame that isn't a jump, request_replan(), is_settled() when off, and
#     a tight cap with the camera dithering over a tie, and over load_m;
#   - V14's index.json and its masks, where this checkout has built the street sites.
#   godot --headless --path game --script res://tools/test_visual_cells.gd
extends SceneTree

const VisualCells = preload("res://scripts/visual_cells.gd")
const SettingsScript = preload("res://scripts/settings.gd")

const SITES := "res://assets/street_sites"  # V14's, generated
const DT := 1.0 / 60.0
const BYTES := 1000  # what each fixture cell says it weighs
const LATE := 7  # updates a build takes
const QUEUED_MAX := 64  # most cells a plan may queue on these paths: twice the 32 the path was measured to need
const THREADS_MS := 20000  # the longest wait for worker threads: a busy machine runs hundreds of headless frames before they get a turn

var _ok := true


## Shows a Node3D per cell, some updates after it was asked, and checks the manager keeps its side of the contract.
class Fixture extends VisualCells.Provider:
	var parent: Node3D
	var cells := {}  # cell -> true, where it has something; empty means everywhere
	var late := 0  # updates a build takes; 0 answers inside build()
	var threaded := false
	var stops := false  # cancel() really stops the build
	var shown := {}  # cell -> its node: the distant visual is up everywhere else
	var made := 0  # nodes made, counted under `lock`: workers make them too
	var freed := 0
	var lock := Mutex.new()
	var delay_ms := 0  # how long a worker task takes before it answers
	var header := {}  # metadata() answers this when it isn't empty
	var joins := false  # cancel() waits for the task, then lets its answer come late, as a provider has to
	var asked := 0  # has_cell() calls
	var built := []  # cells in the order build() was called
	var wrong := PackedStringArray()
	var jobs := []  # [updates left, ticket]
	var tasks := {}  # generation -> worker task, until its answer is in

	func metadata() -> Dictionary:
		return header if not header.is_empty() else VisualCells.metadata()

	func has_cell(cell: Vector2i) -> bool:
		asked += 1
		return cells.is_empty() or cells.has(cell)

	func build(ticket: VisualCells.Ticket) -> void:
		built.append(ticket.cell)
		if threaded:
			tasks[ticket.generation] = WorkerThreadPool.add_task(func() -> void:
				if delay_ms > 0:
					OS.delay_msec(delay_ms)
				ticket.finish(_node(ticket), BYTES))
		elif late == 0:
			ticket.finish(_node(ticket), BYTES)
		else:
			jobs.append([late, ticket])

	func cancel(ticket: VisualCells.Ticket) -> bool:
		if joins and tasks.has(ticket.generation):
			WorkerThreadPool.wait_for_task_completion(tasks[ticket.generation])
			tasks.erase(ticket.generation)
			return false  # the task answered before it ended: that answer is on its way to discard()
		if stops:
			jobs = jobs.filter(func(j: Array) -> bool: return j[1] != ticket)
		return stops

	func activate(cell: Vector2i, payload: Variant) -> void:
		_join(payload)
		if shown.has(cell):
			wrong.append("%s shown twice" % cell)
		if payload.get_meta("cell") != cell:
			wrong.append("%s got %s's node" % [cell, payload.get_meta("cell")])
		shown[cell] = payload
		parent.add_child(payload)

	func evict(cell: Vector2i, payload: Variant) -> void:
		if shown.get(cell) != payload:
			wrong.append("%s evicted but not shown" % cell)
		shown.erase(cell)
		_free(payload)

	func discard(cell: Vector2i, payload: Variant) -> void:
		if shown.get(cell) == payload:
			wrong.append("%s discarded while shown" % cell)
		_join(payload)
		_free(payload)

	## One update's progress on the late builds.
	func tick() -> void:
		var done := []
		for j: Array in jobs:
			j[0] -= 1
			if j[0] <= 0:
				done.append(j)
		for j: Array in done:
			jobs.erase(j)
			j[1].finish(_node(j[1]), BYTES)

	func _node(ticket: VisualCells.Ticket) -> Node3D:
		lock.lock()
		made += 1
		lock.unlock()
		var n := Node3D.new()
		n.set_meta("cell", ticket.cell)
		n.set_meta("generation", ticket.generation)
		return n

	# A task nobody waits for keeps its lambda to the end, and Godot 4.7.2 crashes freeing it as it quits.
	func _join(n: Node) -> void:
		var generation: int = n.get_meta("generation")
		if tasks.has(generation):
			WorkerThreadPool.wait_for_task_completion(tasks[generation])
			tasks.erase(generation)

	func _free(n: Node) -> void:
		freed += 1
		n.free()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if OS.get_environment(VisualCells.ENV) != "":
		print("RESULT: FAIL (%s is set, and this test checks the modes it overrides)" % VisualCells.ENV)
		quit(1)
		return
	_keys()
	_contract()
	_path()
	_hysteresis_and_prefetch()
	_stale()
	_cap()
	_cap_hold()
	_cap_hold_at_load()
	_far_cells()
	await _threads()
	await _cameras()
	_disabled()
	_bad_frames()
	_replan_and_settled()
	await _leaving()
	print("RESULT: %s" % ("PASS" if _ok else "FAIL"))
	quit(0 if _ok else 1)


func _check(what: String, good: bool) -> bool:
	print("%s -> %s" % [what, "PASS" if good else "FAIL"])
	_ok = _ok and good
	return good


## A manager in the tree that follows `probe`, with one fixture provider.
func _setup(fixture: Fixture, at := Vector2.ZERO) -> Dictionary:
	var world := Node3D.new()
	get_root().add_child(world)
	var probe := Node3D.new()
	world.add_child(probe)
	probe.position = Vector3(at.x, 50.0, at.y)
	var cells: Node3D = VisualCells.attach(world)
	cells.set_mode(VisualCells.Mode.ON)
	cells.target = probe
	fixture.parent = cells
	if cells.is_processing() or not cells.add_provider(&"fixture", fixture) or not cells.is_processing():
		_check("idle with no provider, running with one", false)
	return {"world": world, "probe": probe, "cells": cells, "fixture": fixture}


func _step(s: Dictionary) -> void:
	s.cells.update(DT)
	s.fixture.tick()


func _settle(s: Dictionary) -> int:
	for i in 600:
		_step(s)
		if s.cells.is_settled() and s.cells.velocity.length() < 0.01:
			return i + 1
	_check("settles within 600 updates", false)
	return 600


## Distance from a point to a cell, worked out apart from the manager's own.
func _distance(at: Vector2, c: Vector2i) -> float:
	var dx := maxf(maxf(c.x * 64.0 - at.x, at.x - (c.x + 1) * 64.0), 0.0)
	var dz := maxf(maxf(c.y * 64.0 - at.y, at.y - (c.y + 1) * 64.0), 0.0)
	return sqrt(dx * dx + dz * dz)


func _keys() -> void:
	var want := {
		Vector2(0, 0): Vector2i(0, 0), Vector2(63.99, 63.99): Vector2i(0, 0), Vector2(64, 64): Vector2i(1, 1),
		Vector2(-0.01, 0.01): Vector2i(-1, 0), Vector2(0.01, -0.01): Vector2i(0, -1),
		Vector2(-64, -64): Vector2i(-1, -1), Vector2(-64.01, -64.01): Vector2i(-2, -2),
		Vector2(1023.99, 1024): Vector2i(15, 16), Vector2(-1024, -1024.01): Vector2i(-16, -17),
	}
	var bad := []
	for p: Vector2 in want:
		if VisualCells.cell_at(p) != want[p] or VisualCells.cell_of(Vector3(p.x, -7.0, p.y)) != want[p]:
			bad.append([p, VisualCells.cell_at(p)])
	_check("keys on both sides of zero and on cell and tile edges: %d of %d right %s"
			% [want.size() - bad.size(), want.size(), bad if bad else ""], bad.is_empty())

	# Every cell within one tile, and 256 to each, over the tiles round the origin.
	var count := {}
	var split := 0
	for cz in range(-32, 32):
		for cx in range(-32, 32):
			var r := VisualCells.cell_rect(Vector2i(cx, cz))
			var first := Vector2i(floori(r.position.x / 1024.0), floori(r.position.y / 1024.0))
			var last := Vector2i(ceili(r.end.x / 1024.0) - 1, ceili(r.end.y / 1024.0) - 1)
			if first != last or VisualCells.tile_of(Vector2i(cx, cz)) != first:
				split += 1
			count[first] = count.get(first, 0) + 1
	_check("4,096 cells round the origin: %d cross a 1,024 m tile's edge; %d tiles of %s cells"
			% [split, count.size(), count.values().max()],
			split == 0 and count.size() == 16 and count.values().all(func(n: int) -> bool: return n == 256))

	var m: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://manifest.json"))
	if not _check("the city's manifest is there (tools/link_main_data.sh)", m is Dictionary):
		return
	var origin: Array = m.trees.collision.origin_xz
	var whole := fposmod(origin[0], 1024.0) == 0.0 and fposmod(origin[1], 1024.0) == 0.0
	var tiles: Array = []
	for kind: String in m.trees.kinds:
		tiles.append_array(m.trees.kinds[kind].tiles)
	for t: Dictionary in tiles:
		whole = whole and fposmod(t.center[0], 1024.0) == 512.0 and fposmod(t.center[2], 1024.0) == 512.0
	_check("the city's %d tree tiles and TreeCollision's origin (%.0f, %.0f) lie on the cells' grid, its cells %.0f m"
			% [tiles.size(), origin[0], origin[1], m.trees.collision.cell_m],
			whole and not tiles.is_empty() and m.trees.tile_m == VisualCells.TILE_M and m.trees.collision.cell_m == VisualCells.CELL_M)


func _contract() -> void:
	var head := VisualCells.metadata()
	var read: Dictionary = JSON.parse_string(JSON.stringify(head))
	read["cells"] = 12  # a file's own keys beside the contract's
	var refused := 0
	var others := [["schema_version", 2], ["cell_m", 96.0], ["origin_xz", [32.0, 0.0]], ["origin_xz", "0,0"], ["units", "ft"]]
	for o: Array in others:
		var d := head.duplicate()
		d[o[0]] = o[1]
		refused += int(VisualCells.mismatch(d) != "")
	var short := head.duplicate()
	short.erase("units")
	_check("header %s: accepted after a trip through JSON; %d of %d others refused, and one with no units"
			% [JSON.stringify(head), refused, others.size()],
			head == {"schema_version": 1, "cell_m": 64.0, "origin_xz": [0.0, 0.0], "units": "m"}
			and VisualCells.mismatch(read) == "" and refused == others.size() and VisualCells.mismatch(short) != "")
	var cells := VisualCells.new()
	var no := 0
	for d: Array in [[160.0, 160.0], [0.0, 64.0], [160.0, 600.0]]:
		var p := Fixture.new()
		p.load_m = d[0]
		p.unload_m = d[1]
		no += int(not cells.add_provider(&"p", p))
	var yes: bool = cells.add_provider(&"p", Fixture.new())
	_check("distances with no band, no reach or too far: %d of 3 refused; a name is taken once" % no,
			no == 3 and yes and not cells.add_provider(&"p", Fixture.new()))
	cells.free()
	# A file with a header of its own keeps the contract's four keys under "grid".
	var index := {"schema_version": 7, "crs": {"origin_xz": [-10240.0, -16384.0]}, "grid": VisualCells.metadata(), "tiles": 890}
	var index_read: Dictionary = JSON.parse_string(JSON.stringify(index))
	var wrong := 0
	var tries := [["cell_m", 128.0], ["origin_xz", [64.0, 0.0]], ["units", "ft"], ["schema_version", 2]]
	for o: Array in tries:
		var bad := index.duplicate(true)
		bad.grid[o[0]] = o[1]
		wrong += int(VisualCells.mismatch(bad).begins_with("grid: "))
	var no_units := index.duplicate(true)
	no_units.grid.erase("units")
	var flat_beside := head.duplicate()  # a flat header with a stray grid key that isn't one
	flat_beside["grid"] = "x"
	var lone := {"schema_version": 7, "origin_xz": [-10240.0, -16384.0]}  # a file's own keys, and no grid
	var nested := VisualCells.mismatch(index) == "" and VisualCells.mismatch(index_read) == "" and VisualCells.metadata() == head
	_check("an index.json-shaped header with the contract under grid: accepted, also after JSON, whatever its own schema_version and origin; %d of %d wrong grids, a grid with no units, a grid that isn't a dictionary and a header with no grid all refused" % [wrong, tries.size()],
			nested and wrong == tries.size() and VisualCells.mismatch(no_units).begins_with("grid: no units")
			and VisualCells.mismatch(flat_beside) != "" and VisualCells.mismatch(lone) != "")
	var carried_cells := VisualCells.new()
	var carried := Fixture.new()
	carried.header = index
	_check("a provider whose header is index-shaped registers", carried_cells.add_provider(&"index", carried))
	carried_cells.free()
	_street_sites()


## The index V14 wrote for this checkout, where there is one: its header is this contract, each tile's mask holds as many
## cells as the tile says, and a tile's own cells are the ones its mask names. Generated data, so a checkout without it passes.
func _street_sites() -> void:
	if not FileAccess.file_exists(SITES.path_join("index.json")):
		print("no street sites built here (make city FROM=57): their header isn't checked")
		return
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SITES.path_join("index.json")))
	var why := VisualCells.mismatch(index)
	var cells := 0
	var bad := 0
	for t: Array in index.tiles:
		var mask: String = t[5]
		var on := 0
		for bit in 256:
			on += _masked(mask, bit)
		cells += on
		bad += int(on != int(t[2]) or mask.length() != 64)
	var first: Array = index.tiles[0]
	var tile: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SITES.path_join("tile_%d_%d.json" % [first[0], first[1]])))
	for dz in 16:
		for dx in 16:
			var cell := Vector2i(int(first[0]) * 16 + dx, int(first[1]) * 16 + dz)
			bad += int(tile.cells.has("%d,%d" % [cell.x, cell.y]) != (_masked(first[5], dz * 16 + dx) == 1)
					or VisualCells.tile_of(cell) != Vector2i(int(first[0]), int(first[1])))
	_check("the street sites' index: mismatch() \"%s\", and \"%s\" for a tile; %d cells in %d tiles' masks, %d wrong"
			% [why, VisualCells.mismatch(tile), cells, index.tiles.size(), bad],
			why == "" and VisualCells.mismatch(tile) == "" and cells == int(index.cells) and bad == 0)


## Bit `bit` of a street-site tile's mask, as README "Street sites" gives its order.
func _masked(mask: String, bit: int) -> int:
	return mask[63 - (bit >> 2)].hex_to_int() >> (bit & 3) & 1


## Updates along `points` at `speed` m/s and returns what broke, after each update, of the rules that always hold.
func _ride(s: Dictionary, points: Array, speed: float) -> PackedStringArray:
	var broken := PackedStringArray()
	var cells: Node3D = s.cells
	var f: Fixture = s.fixture
	for p: Vector2 in points:
		var to := Vector3(p.x, 50.0, p.y)
		while s.probe.position != to:
			s.probe.position = s.probe.position.move_toward(to, speed * DT)
			_step(s)
			_rules(cells, f, broken)
	return broken


func _rules(cells: Node3D, f: Fixture, broken: PackedStringArray) -> void:
	var st: Dictionary = cells.stats
	var active: Array = cells.active_cells(&"fixture")
	if active.size() != f.shown.size() or not active.all(func(c: Vector2i) -> bool: return f.shown.has(c)):
		broken.append("the manager says %d cells are up, the provider %d" % [active.size(), f.shown.size()])
	if cells.get_child_count() != f.shown.size():
		broken.append("%d nodes for %d cells" % [cells.get_child_count(), f.shown.size()])
	if st.resident != f.shown.size() or st.resident_bytes < st.resident * BYTES:
		broken.append("counters: %d resident, %d bytes, %d shown" % [st.resident, st.resident_bytes, f.shown.size()])
	if st.pending > cells.max_pending or st.peak_held > cells.max_resident or f.jobs.size() > cells.max_pending:
		broken.append("%d pending, %d held, %d running" % [st.pending, st.peak_held, f.jobs.size()])
	if (st.frame_builds > cells.max_builds_per_frame or st.frame_evicts > cells.max_evicts_per_frame
			or st.frame_activations > cells.max_activations_per_frame):
		broken.append("a frame of %d builds, %d evicts, %d shown" % [st.frame_builds, st.frame_evicts, st.frame_activations])
	broken.append_array(f.wrong)
	f.wrong.clear()


## Once settled and still: every cell nearer than load_m, none past unload_m. `replan_m` is how stale a plan may be.
func _right_cells(s: Dictionary) -> bool:
	var f: Fixture = s.fixture
	var at := Vector2(s.probe.position.x, s.probe.position.z)
	var c0 := Vector2i(floori(at.x / 64.0), floori(at.y / 64.0))
	for dz in range(-12, 13):
		for dx in range(-12, 13):
			var c := c0 + Vector2i(dx, dz)
			var d := _distance(at, c)
			if d < f.load_m - s.cells.replan_m and not f.shown.has(c) or d > f.unload_m + s.cells.replan_m and f.shown.has(c):
				return false
	for c: Vector2i in f.shown:
		if _distance(at, c) > f.unload_m + s.cells.replan_m:
			return false
	return true


func _path() -> void:
	var f := Fixture.new()
	f.late = LATE
	var corner := Vector2(1024, 1024)
	var s := _setup(f, corner - Vector2(400, 400))
	_settle(s)
	var start := _right_cells(s)
	var broken := _ride(s, [corner + Vector2(400, 400), corner - Vector2(400, 400)], 25.0)
	_settle(s)
	_check("across a tile's corner and back at 25 m/s: %d updates, %d builds, %d taken down; the right cells at both ends"
			% [2 * ceili(Vector2(800, 800).length() / 25.0 / DT), s.cells.stats.builds, s.cells.stats.evicts],
			start and _right_cells(s) and broken.is_empty())

	var circle := []
	for i in 17:
		circle.append(corner + Vector2.from_angle(TAU * i / 16.0) * 20.0)
	broken.append_array(_ride(s, circle, 25.0))
	_settle(s)
	var builds: int = s.cells.stats.builds
	for lap in 2:
		broken.append_array(_ride(s, circle, 25.0))
	_check("two more laps round the corner, 20 m out: %d cells built" % (s.cells.stats.builds - builds),
			s.cells.stats.builds == builds and broken.is_empty())

	var far := Vector2(-3000, 5000)
	broken.append_array(_ride(s, [far], 1e6))
	var n := _settle(s)
	_check("a jump of %.1f km: the right cells up after %d updates, %d jump counted" % [corner.distance_to(far) / 1000.0, n, s.cells.stats.jumps],
			_right_cells(s) and s.cells.stats.jumps == 1 and n < 60)
	_check("over it all, one owner a cell, one visual up and every budget kept: %d breaks %s; peaks %d held, %d pending, %d queued, %.0f kB; work %.3f ms at worst"
			% [broken.size(), broken.slice(0, 3), s.cells.stats.peak_held, s.cells.stats.peak_pending, s.cells.stats.peak_queued,
			s.cells.stats.peak_resident_bytes / 1000.0, s.cells.stats.max_update_usec / 1000.0],
			broken.is_empty() and s.cells.stats.peak_pending == s.cells.max_pending
			and s.cells.stats.peak_queued > 0 and s.cells.stats.peak_queued <= mini(s.cells.max_resident, QUEUED_MAX))
	s.world.free()


func _hysteresis_and_prefetch() -> void:
	var f := Fixture.new()
	var s := _setup(f, Vector2(32, 32))
	s.cells.prefetch_s = 0.0
	_settle(s)
	var edge := Vector2i(3, 0)  # 160 m from x = 32: just out of reach
	var before := f.shown.has(edge)
	_ride(s, [Vector2(50, 32)], 25.0)
	var taken := f.shown.has(edge)
	_ride(s, [Vector2(14, 32), Vector2(50, 32)], 25.0)  # the cells the other end reaches
	var builds: int = s.cells.stats.builds
	var evicts: int = s.cells.stats.evicts
	for i in 2:
		_ride(s, [Vector2(14, 32), Vector2(50, 32)], 25.0)
	_check("back and forth over a cell's load distance twice: %d built, %d taken down"
			% [s.cells.stats.builds - builds, s.cells.stats.evicts - evicts],
			not before and taken and s.cells.stats.builds == builds and s.cells.stats.evicts == evicts)
	_ride(s, [Vector2(-64, 32)], 25.0)
	_settle(s)
	var gone := not f.shown.has(edge)
	_check("past its unload distance the cell goes", gone)
	s.world.free()

	# The furthest cells built in front of and behind a camera going +x, then -x, at 25 m/s: 50 m of lead.
	f = Fixture.new()
	s = _setup(f, Vector2(32, 32))
	_settle(s)
	var lead := []
	for to: float in [1000.0, 0.0]:
		f.built.clear()
		var ahead := 0.0
		var behind := 0.0
		var way := signf(to - s.probe.position.x)
		while s.probe.position.x != to:
			s.probe.position.x = move_toward(s.probe.position.x, to, 25.0 * DT)
			var had := f.built.size()
			_step(s)
			if absf(s.probe.position.x - to) > 700.0:
				continue  # until the velocity has settled
			for c: Vector2i in f.built.slice(had):
				var d := _distance(Vector2(s.probe.position.x, 32.0), c)
				if ((c.x + 0.5) * 64.0 - s.probe.position.x) * way > 0.0:
					ahead = maxf(ahead, d)
				else:
					behind = maxf(behind, d)
		lead.append([ahead, behind])
	_check("at 25 m/s, 2 s of prefetch: going +x cells start up to %.0f m ahead and %.0f m behind, going back %.0f and %.0f m"
			% [lead[0][0], lead[0][1], lead[1][0], lead[1][1]],
			lead.all(func(l: Array) -> bool: return l[0] > f.load_m + 35.0 and l[0] < f.load_m + 51.0 and l[1] < f.load_m))
	s.world.free()


func _stale() -> void:
	for stops: bool in [false, true]:
		var f := Fixture.new()
		f.late = 1000000  # finished by hand
		f.stops = stops
		var s := _setup(f, Vector2(32, 32))
		for i in 5:
			_step(s)
		var old := f.jobs.map(func(j: Array) -> VisualCells.Ticket: return j[1])
		var full: bool = old.size() == s.cells.max_pending
		s.probe.position.x = 5000.0
		_step(s)
		s.probe.position.x = 32.0
		_step(s)
		var most := f.jobs.size()
		# The same cells are wanted again. The old answers come last-first, before any new one.
		if not stops:
			for t: VisualCells.Ticket in old:
				f.jobs = f.jobs.filter(func(j: Array) -> bool: return j[1] != t)
				t.finish(f._node(t), BYTES)
			for i in 3:
				s.cells.update(DT)
		var none_up := f.shown.is_empty()
		f.late = 1
		for j: Array in f.jobs:
			j[0] = 1
		_settle(s)
		var newest := 0
		for t: VisualCells.Ticket in old:
			newest = maxi(newest, t.generation)
		var fresh := f.shown.values().all(func(n: Node) -> bool: return n.get_meta("generation") > newest)
		_check("a jump away and back with %d builds running that %s: %d late answers thrown away, none shown; the cells up are from new builds"
				% [old.size(), "stop" if stops else "can't stop", s.cells.stats.stale],
				full and none_up and fresh and most <= s.cells.max_pending and _right_cells(s) and f.wrong.is_empty()
				and s.cells.stats.stale == (0 if stops else old.size()) and f.made - f.freed == f.shown.size() and s.cells.stats.draining == 0)
		s.world.free()


func _cap() -> void:
	var f := Fixture.new()
	var s := _setup(f, Vector2(32, 32))
	s.cells.max_resident = 12
	_settle(s)
	var at := Vector2(32, 32)
	var first := _nearest(f, at)
	_ride(s, [Vector2(332, 32)], 25.0)
	_settle(s)
	_check("a cap of 12: %d cells held at most, the nearest ones, before and after a move of 300 m" % s.cells.stats.peak_held,
			s.cells.stats.peak_held == 12 and first and _nearest(f, Vector2(332, 32), 16.0 + VisualCells.HOLD_M))
	s.world.free()


## With the cap binding and the camera dithering over a tie, the cells held stay: nothing is built or taken down.
func _cap_hold() -> void:
	var f := Fixture.new()
	var s := _setup(f, Vector2.ZERO)  # a corner of four cells: ties all round, and 10 holds only some of the ring of 8
	s.cells.max_resident = 10
	s.cells.prefetch_s = 0.0
	_settle(s)
	var start := f.shown.size()
	_ride(s, [Vector2(-10, 0), Vector2(10, 0)], 25.0)  # one pass to find the cells for both ends
	_settle(s)
	var builds: int = s.cells.stats.builds
	var evicts: int = s.cells.stats.evicts
	var plans: int = s.cells.stats.plans
	var broken := PackedStringArray()
	for i in 12:
		broken.append_array(_ride(s, [Vector2(-10, 0), Vector2(10, 0), Vector2(0, -10), Vector2(0, 10)], 25.0))
	_check("a cap of 10 with the camera dithering 10 m over a tie, %d plans: %d cells built, %d taken down, %d held"
			% [s.cells.stats.plans - plans, s.cells.stats.builds - builds, s.cells.stats.evicts - evicts, f.shown.size()],
			start == 10 and s.cells.stats.plans - plans >= 12 and s.cells.stats.builds == builds and s.cells.stats.evicts == evicts
			and f.shown.size() == 10 and broken.is_empty())
	# Walking on still swaps them: a cell nearer by more than the hold wins.
	s.cells.max_resident = 12
	_ride(s, [Vector2(400, 0)], 25.0)
	_settle(s)
	_check("and walking 400 m on, the cells follow: the nearest 12 held again", f.shown.size() == 12 and _nearest(f, Vector2(400, 0), 16.0 + VisualCells.HOLD_M))
	s.world.free()


## The same with the cap binding at `load_m` itself: a 10 m dither carries cells over that distance and back, and held
## cells keep their place in the band up to `unload_m`.
func _cap_hold_at_load() -> void:
	var f := Fixture.new()
	f.load_m = 160.0
	f.unload_m = 224.0
	var a := Vector2(27, 32)
	var b := Vector2(37, 32)
	var s := _setup(f, a)
	s.cells.max_resident = 28
	s.cells.prefetch_s = 0.0
	_settle(s)
	var start := f.shown.duplicate()
	var crossed := 0
	for c: Vector2i in start:
		crossed += int(_distance(a, c) < f.load_m and _distance(b, c) >= f.load_m)
	var builds: int = s.cells.stats.builds
	var plans: int = s.cells.stats.plans
	var broken := PackedStringArray()
	for i in 12:
		broken.append_array(_ride(s, [b, a], 25.0))
	var st: Dictionary = s.cells.stats
	_check("a cap of 28 with the camera dithering 10 m, %d of its cells crossing load_m, %d plans: %d cells built, %d taken down, %d cancelled"
			% [crossed, st.plans - plans, st.builds - builds, st.evicts, st.cancels],
			start.size() == 28 and crossed > 0 and st.plans - plans >= 12 and st.builds == builds and st.evicts == 0 and st.cancels == 0
			and f.shown == start and broken.is_empty())
	s.world.free()


## True if no cell left out is nearer than one shown (by more than `slack`: a plan may be stale, and held cells win ties).
func _nearest(f: Fixture, at: Vector2, slack := 16.0) -> bool:
	var furthest := 0.0
	for c: Vector2i in f.shown:
		furthest = maxf(furthest, _distance(at, c))
	for cz in range(-4, 5):
		for cx in range(-6, 12):
			if not f.shown.has(Vector2i(cx, cz)) and _distance(at, Vector2i(cx, cz)) < furthest - slack:
				return false
	return f.shown.size() == 12


## The same ride with `n` and 10 `n` cells that have something, all beyond the ride's reach but its own corridor.
func _far_cells() -> void:
	var rows := []
	var still := 0
	for n: int in [2000, 20000]:
		var f := Fixture.new()
		f.late = LATE
		for cz in range(-8, 9):
			for cx in range(-8, 40):
				f.cells[Vector2i(cx, cz)] = true
		for i in n:
			f.cells[Vector2i(100 + i % 200, 100 + i / 200)] = true
		var s := _setup(f, Vector2(32, 32))
		_settle(s)
		s.cells.stats.max_update_usec = 0
		var usec := 0
		var updates := 0
		while s.probe.position.x < 1800.0:
			s.probe.position.x += 25.0 * DT
			_step(s)
			usec += s.cells.stats.last_update_usec
			updates += 1
		_settle(s)
		var touched: int = s.cells.stats.touched
		for i in 60:
			_step(s)
		still += s.cells.stats.touched - touched
		var st: Dictionary = s.cells.stats
		rows.append([st.touched, st.max_frame_touched, f.asked, st.peak_resident_bytes, st.builds, st.plans])
		print("    %d cells with detail: %d plans in %d updates touch %.1f cells an update, %d at most; peak %d bytes resident; %.1f us an update, %d at worst"
				% [f.cells.size(), st.plans, updates, float(st.touched) / updates, st.max_frame_touched, st.peak_resident_bytes,
				float(usec) / updates, st.max_update_usec])
		s.world.free()
	_check("ten times the far cells change nothing: touched, asked, bytes, builds and plans are the same; a camera at rest touches %d cells" % still,
			rows[0] == rows[1] and still == 0)


func _threads() -> void:
	var f := Fixture.new()
	f.threaded = true
	var s := _setup(f, Vector2(32, 32))
	var until := Time.get_ticks_msec() + THREADS_MS
	while not s.cells.is_settled() and Time.get_ticks_msec() < until:
		await process_frame
	_check("built on worker threads: %d cells up, the right ones" % f.shown.size(), _right_cells(s) and f.wrong.is_empty())
	s.world.free()


func _cameras() -> void:
	var f := Fixture.new()
	var s := _setup(f)
	s.cells.target = null
	var spots := {"chase": Vector2(32, 32), "free": Vector2(2000, -900), "spectator": Vector2(-1500, 700)}
	var cams := {}
	for who: String in spots:
		var cam := Camera3D.new()
		s.world.add_child(cam)
		cam.position = Vector3(spots[who].x, 80.0, spots[who].y)
		cams[who] = cam
	var right := []
	for who: String in ["chase", "free", "spectator", "chase"]:
		cams[who].make_current()
		for i in 200:
			await process_frame
			if i > 1 and s.cells.is_settled():
				break
		s.probe.position = cams[who].position
		right.append(_right_cells(s))
	_check("the cells follow the viewport's camera from chase to free to spectator and back: %d of 4 right, %d changes"
			% [right.count(true), s.cells.stats.camera_changes], right.count(true) == 4 and s.cells.stats.camera_changes == 3)

	# A hand-over at the same spot, as Tab does from the chase camera: nothing is rebuilt.
	var builds: int = s.cells.stats.builds
	cams.free.global_transform = cams.chase.global_transform
	cams.free.make_current()
	for i in 10:
		await process_frame
	var same: bool = s.cells.stats.builds == builds and s.cells.camera() == cams.free
	# An injected camera wins over the viewport's, and a freed one gives way to it.
	var extra := Node3D.new()
	s.world.add_child(extra)
	s.cells.target = extra
	var injected: bool = s.cells.camera() == extra
	extra.free()
	_check("a hand-over in place rebuilds nothing; a test's own camera wins until it is freed",
			same and injected and s.cells.camera() == cams.free)
	s.world.free()


func _disabled() -> void:
	var settings := get_root().get_node_or_null("Settings")
	if not _check("Settings autoload present", settings != null):
		return
	var f := Fixture.new()
	f.late = LATE
	var s := _setup(f, Vector2(32, 32))
	s.cells.set_mode(VisualCells.Mode.AUTO)
	var own: Dictionary = settings.values
	var got := []
	for preset: String in ["high", "low", "ultra", "low", "medium"]:
		settings.values = SettingsScript.preset_values(preset)
		settings.apply()  # nothing is saved
		var asked := f.asked
		for i in 60:
			_step(s)
		var off: bool = f.shown.is_empty() and f.made == f.freed and f.asked == asked and not s.cells.is_processing()
		got.append(off if preset == "low" else _right_cells(s) and s.cells.is_processing())
	_check("High, Ultra and Medium show detail; Low takes it all down and asks for nothing: %s" % [got], got == [true, true, true, true, true])
	settings.values = SettingsScript.preset_values("high")
	settings.apply()
	for i in 4:
		_step(s)  # builds in flight
	s.cells.set_mode(VisualCells.Mode.OFF)
	var left := f.shown.size()
	for i in LATE:
		_step(s)
	var off: bool = not s.cells.enabled and left == 0 and f.shown.is_empty() and f.made == f.freed and s.cells.stats.pending == 0
	s.cells.set_mode(VisualCells.Mode.ON)
	_settle(s)
	_check("opted out on High, mid-build: nothing up and the late answers freed; on again it fills", off and _right_cells(s))
	settings.values = own
	settings.apply()
	s.world.free()


func _leaving() -> void:
	var f := Fixture.new()
	f.late = 3
	var s := _setup(f, Vector2(32, 32))
	for i in 12:
		_step(s)
	var up := f.shown.size()
	var running := f.jobs.size()
	s.world.free()
	var at_once := f.shown.is_empty() and f.made == f.freed
	f.late = 1
	for i in 3:
		f.tick()  # the builds still running answer a manager that is gone
	_check("the map leaves with %d cells up and %d builds running: all released at once, the late answers freed after" % [up, running],
			up > 0 and running > 0 and at_once and f.made == f.freed and f.wrong.is_empty())

	f = Fixture.new()
	f.threaded = true
	s = _setup(f, Vector2(32, 32))
	for i in 4:
		s.cells.update(DT)
	s.world.free()
	var until := Time.get_ticks_msec() + THREADS_MS
	while f.freed < f.built.size() and Time.get_ticks_msec() < until:
		await process_frame
	_check("and with %d builds on worker threads: %d nodes made, %d freed" % [f.built.size(), f.made, f.freed],
			f.made == f.built.size() and f.made == f.freed and f.shown.is_empty() and f.tasks.is_empty())

	# Quitting with 80 ms worker tasks in flight, a provider that waits for them in cancel().
	f = Fixture.new()
	f.threaded = true
	f.joins = true
	f.delay_ms = 80
	s = _setup(f, Vector2(32, 32))
	for i in 6:
		s.cells.update(DT)
	var in_flight := f.tasks.size()
	var pending: int = s.cells.max_pending
	var t0 := Time.get_ticks_msec()
	s.world.free()
	var took := Time.get_ticks_msec() - t0
	var waited := f.tasks.is_empty()
	for i in 300:
		await process_frame
		if f.freed == f.made:
			break
	_check("quitting with %d 80 ms worker tasks in flight: left the tree in %d ms, every task waited for, %d nodes made and %d freed"
			% [in_flight, took, f.made, f.freed],
			in_flight == pending and took < 2000 and waited and f.made == f.built.size() and f.made == f.freed
			and f.shown.is_empty() and f.wrong.is_empty())

	# Taken out of the tree and put back, as a scene change that keeps the map would.
	f = Fixture.new()
	s = _setup(f, Vector2(32, 32))
	_settle(s)
	var n := f.shown.size()
	get_root().remove_child(s.world)
	var none := f.shown.is_empty()
	get_root().add_child(s.world)
	_settle(s)
	s.cells.remove_provider(&"fixture")
	_check("out of the tree and back: %d cells, none, %d again; its provider removed, none" % [n, n],
			none and n > 0 and f.made == 2 * n and f.freed == 2 * n and f.shown.is_empty())
	s.world.free()

	# A provider removed with cells still queued, and no camera to plan again for.
	f = Fixture.new()
	s = _setup(f, Vector2(32, 32))
	_step(s)
	s.cells.remove_provider(&"fixture")
	s.cells.add_provider(&"other", Fixture.new())
	s.cells.target = null
	_step(s)
	_check("a provider removed with cells queued builds no more: %d built, %d freed" % [f.built.size(), f.freed],
			s.cells.camera() == null and f.built.size() == s.cells.max_builds_per_frame and f.freed == f.made)
	s.world.free()


func _bad_frames() -> void:
	# A camera frame with no position (NaN, then infinity) is skipped, and the next good one carries on.
	var f := Fixture.new()
	var s := _setup(f, Vector2(32, 32))
	_settle(s)
	_ride(s, [Vector2(600, 32)], 25.0)
	var before: Vector2 = s.cells.velocity
	var good: Vector3 = s.probe.position
	var builds: int = s.cells.stats.builds
	for bad: Vector3 in [Vector3(NAN, 50.0, 32.0), Vector3(good.x, 50.0, INF), Vector3(NAN, 50.0, NAN)]:
		s.probe.position = bad
		_step(s)
	var held: Vector2 = s.cells.velocity
	s.probe.position = good + Vector3(25.0 * DT * 4.0, 0.0, 0.0)
	_step(s)
	var after: Vector2 = s.cells.velocity
	var broken := _ride(s, [Vector2(1000, 32)], 25.0)
	var running: Vector2 = s.cells.velocity
	_settle(s)
	var st: Dictionary = s.cells.stats
	_check("three camera frames that aren't numbers: velocity %.1f, %.1f and then %.1f m/s, still finite and still running at %.1f; normal streaming resumes, %d jumps, %d bad frames counted"
			% [before.x, held.x, after.x, running.x, st.jumps, st.bad_frames],
			before.is_finite() and absf(before.x - 25.0) < 2.0 and held == before and after.is_finite() and absf(after.x - 25.0) < 4.0
			and absf(running.x - 25.0) < 2.0 and st.bad_frames == 3 and st.jumps == 0 and builds > 0 and broken.is_empty() and _right_cells(s))
	# Not a number from the first frame on: nothing is planned, and nothing breaks.
	s.world.free()
	f = Fixture.new()
	s = _setup(f, Vector2(NAN, 50.0))
	for i in 5:
		_step(s)
	var idle: bool = f.built.is_empty() and s.cells.velocity == Vector2.ZERO and s.cells.stats.bad_frames == 5
	s.probe.position = Vector3(32.0, 50.0, 32.0)
	_settle(s)
	_check("a camera that starts with no position builds nothing until it has one, and then fills", idle and _right_cells(s))
	# A minute without a position counts as LOST_MAX_S: coming back 2 km away is a jump, not a minute's travel.
	s.probe.position = Vector3(NAN, 50.0, 32.0)
	for i in 60:
		s.cells.update(1.0)
	s.probe.position = Vector3(2032.0, 50.0, 32.0)
	_step(s)
	_check("2 km on after 60 s without a position: %d jump, velocity %.1f m/s" % [s.cells.stats.jumps, s.cells.velocity.length()],
			s.cells.stats.jumps == 1 and s.cells.velocity == Vector2.ZERO)
	s.world.free()

	# A long frame is not a jump: 75 m in a 3 s hitch is 25 m/s. A teleport still is one, however long the frame.
	f = Fixture.new()
	s = _setup(f, Vector2(32, 32))
	_settle(s)
	_ride(s, [Vector2(600, 32)], 25.0)
	var jumps: int = s.cells.stats.jumps
	s.probe.position.x += 75.0
	s.cells.update(3.0)
	var hitch: Vector2 = s.cells.velocity
	var same: int = s.cells.stats.jumps
	s.probe.position.x += 5000.0
	s.cells.update(3.0)
	var teleported: int = s.cells.stats.jumps
	s.probe.position.x += 100.0
	s.cells.update(DT)  # 100 m in one 60 Hz frame is 6 km/s
	_check("75 m over a 3 s frame: velocity %.1f m/s and %d jumps; 5 km in one is a jump, and so is 100 m in a 60 Hz frame (%d)"
			% [hitch.x, same - jumps, s.cells.stats.jumps - jumps],
			absf(hitch.x - 25.0) < 2.0 and same == jumps and teleported == jumps + 1 and s.cells.stats.jumps == jumps + 2)
	s.world.free()


func _replan_and_settled() -> void:
	# request_replan() has a provider whose answers changed built, without anyone else's cells being cleared.
	var f := Fixture.new()
	f.cells = {Vector2i(0, 0): true}
	var s := _setup(f, Vector2(32, 32))
	var other := Fixture.new()
	other.parent = s.cells
	other.cells = {Vector2i(1, 0): true}
	s.cells.add_provider(&"other", other)
	var unsettled: bool = not s.cells.is_settled()
	_settle(s)
	f.cells[Vector2i(0, 1)] = true  # something new in reach, and a camera that hasn't moved
	for i in 30:
		_step(s)
	var missed: bool = not f.shown.has(Vector2i(0, 1)) and s.cells.is_settled()
	var evicts: int = s.cells.stats.evicts
	s.cells.request_replan()
	var asked: bool = not s.cells.is_settled()
	_settle(s)
	_check("request_replan(): a cell that was added is built without moving the camera, and nothing else is taken down or rebuilt (%d built, %d taken down)"
			% [f.built.size() + other.built.size(), s.cells.stats.evicts],
			unsettled and missed and asked and f.shown.has(Vector2i(0, 1)) and f.shown.has(Vector2i(0, 0)) and other.shown.has(Vector2i(1, 0))
			and f.built.size() == 2 and other.built.size() == 1 and s.cells.stats.evicts == evicts and f.freed == 0 and other.freed == 0)
	f.cells.erase(Vector2i(0, 1))  # and one the provider no longer has goes, though the camera stands beside it
	s.cells.request_replan()
	_settle(s)
	_check("and a held cell the provider no longer has is taken down, alone", f.shown.keys() == [Vector2i(0, 0)] and f.freed == 1
			and other.shown.has(Vector2i(1, 0)) and s.cells.stats.evicts == evicts + 1)
	s.world.free()

	# is_settled() with nothing to wait for: no provider, or switched off.
	var bare: Node3D = VisualCells.new()
	var none: bool = bare.is_settled()
	bare.free()
	f = Fixture.new()
	s = _setup(f, Vector2(32, 32))
	var waiting: bool = not s.cells.is_settled()
	s.cells.set_mode(VisualCells.Mode.OFF)
	var off: bool = s.cells.is_settled()
	for i in 5:
		_step(s)
	var still_off: bool = s.cells.is_settled()
	s.cells.set_mode(VisualCells.Mode.ON)
	var again: bool = not s.cells.is_settled()
	_settle(s)
	_check("is_settled(): true with no provider and when off, however long; false while there is a plan to carry out",
			none and waiting and off and still_off and again)
	s.world.free()
