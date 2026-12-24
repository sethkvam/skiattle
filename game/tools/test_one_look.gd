# Headless check of Seattle's production layers working together (task V8): the snow surface, the tracks and powder, the
# light, the facades, and the winter trees and street kits that share one VisualCells node. Each layer's own test checks it
# alone.
#   - A camera rides James Street and Interlaken at 30 m/s, over the autopilot's fastest, with the trees and the kits both
#     streaming: the shared caps never turn a cell away, each kind is up before it can be seen, and the few cells built a
#     second time, which the look-ahead pointed at before a bend, are past that too.
#   - It turns back 200 m past a cell's edge, then paces 12 m either side of one: no cell is rebuilt for the pacing.
#   - The fades, worked out from the nodes that are up, at the rider's height and 45 m over it: fine props are gone before
#     the fronts, the glass and the roofs' own pieces, and those before the buildings and the trees' distant tiles.
#   - Arrivals: on the frame a cell of kits comes up, how much of each of its batches Godot would draw from the camera as it
#     is then. Zero on both rides. Flown again 45 m up it may be at most ROOF_ARRIVAL: a camera higher than the kits' fades
#     allow for (`StreetDetail.VIEWER_M`) can see a tower's roof pieces part-way in, but never whole, as they were before V8.
#   - Every graphics preset in every light, switched live with the cells up: each layer on or off, and all in one light.
#   - The HUD's bars and the survival arrow, readable over anything from a black wall to sunlit snow.
#   - Seattle, Baker and Seattle again by bus: every layer of the first Seattle freed, nothing left listening to Settings,
#     and the second with as many nodes as the first. tools/test_resort_winter.gd makes the whole round of the ski areas.
# Headless draws nothing: tools/capture_look.gd takes the same city's stills and timings on a display.
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_one_look.gd
extends SceneTree

const Scratch = preload("res://tools/scratch.gd")
const SettingsScript = preload("res://scripts/settings.gd")
const CityLight = preload("res://scripts/city_light.gd")
const SnowSurface = preload("res://scripts/snow_surface.gd")
const SnowContact = preload("res://scripts/snow_contact.gd")
const VisualCells = preload("res://scripts/visual_cells.gd")
const WinterTrees = preload("res://scripts/winter_trees.gd")
const StreetDetail = preload("res://scripts/street_detail.gd")
const Hud = preload("res://scripts/hud.gd")

const DT := 1.0 / 60.0
const RUNS := ["First Hill to Smith Tower", "Interlaken ravine"]
const RIDE_MPS := 30.0
## The chase camera's height over the snow, and a roof's, near enough (m).
const EYE_M := 2.5
const ROOF_M := 45.0
## A cell that comes up nearer than this (m to its edge) could be seen arriving: the far end of the kits' longest fade, and
## of the crowns' hand-over to their tile.
const SEEN_M := {StreetDetail.PROVIDER: 160.0, WinterTrees.ID: 180.0}
const TRIP_S := 180.0
const ROOF_FLIGHT := "from a roof"
## The most of a batch that may show as its cell comes up on that flight. It reads 0.000; with the fades measured from the
## ground the roof pieces read 1.000.
const ROOF_ARRIVAL := 0.5
## Sunlit groomed snow by day as the display shows it: the middle of it in a still from James Street.
const SUNLIT_SNOW := Color8(197, 210, 230)

## Counts the errors the engine and the scripts log. Warnings don't count. The engine may call it from any thread.
class Errors extends Logger:
	var _said := []
	var _lock := Mutex.new()

	func _log_error(function: String, _file: String, _line: int, code: String, rationale: String, _editor_notify: bool,
			error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING:
			_lock.lock()
			_said.append("%s: %s" % [function, rationale if rationale != "" else code])
			_lock.unlock()

	func said() -> Array:
		_lock.lock()
		var copy := _said.duplicate()
		_lock.unlock()
		return copy


var _ok := true
var _settings: Node
var _city: Node3D
var _cells: Node3D
var _errors := Errors.new()
var _eye := Node3D.new()        # what the cells follow in place of the camera
var _held := {}                 # keys of the cells held a frame ago
var _seen := {}                 # and of every cell held since _watch_from_here()
var _again: Array[float] = []   # how far off (m) each cell was that came back, since the same
var _builds_before := 0
var _late := {}                 # provider -> the nearest (m) a cell still to come has been, since the same
var _worst_fade := {}           # batch that should outlast FINE -> the most FINE has shown more of itself than it
var _active := {}               # keys of the cells of kits that were up a frame ago
var _arrivals := {}             # flight -> {"cells": how many came up, "worst": batch -> the most of it drawn as its cell did}
var _flight := ""               # what _watch() files arrivals under, or "" for none
var _fades_looked_at := true    # whether _fly() takes the fades' order from the nodes as it goes


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	OS.add_logger(_errors)
	_settings = root.get_node("Settings")
	_settings.path = Scratch.saves().path_join("settings.json")
	_use("high", "day")
	var maps: Node = root.get_node("Maps")
	change_scene_to_file(maps.seattle_scene)
	if not await _arrive(maps, "seattle"):
		quit(1)
		return
	root.add_child(_eye)
	await _settle()
	var first := _layers()
	_check("Seattle on High has every layer: %s" % ", ".join(first.keys()), first.values().all(func(l) -> bool: return l != null))
	var nodes := get_node_count()
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var listeners := _listeners()

	_hud_checks()
	for run: String in RUNS:
		await _ride(run)
	await _ride_roof()
	await _turn_back()
	_fade_checks()
	_arrival_checks()
	await _matrix()
	print("  (%.1fs)" % ((Time.get_ticks_msec() - t0) / 1000.0))

	_use("high", "day")
	var gone := first.values().map(func(l) -> WeakRef: return weakref(l))
	var names := first.keys()
	first.clear()
	await _trip(maps, gone, names, nodes, orphans, listeners)
	var said := _errors.said()
	_check("no engine or script error in any of it %s" % [said], said.is_empty())
	OS.remove_logger(_errors)
	_eye.free()
	print("one look: %s, %.1fs" % ["PASS" if _ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if _ok else 1)


func _use(preset: String, light: String) -> void:
	_settings.values = SettingsScript.preset_values(preset)
	_settings.values.light = light
	_settings.apply()


# The map once it has loaded, its ride set up and its layers on.
func _arrive(maps: Node, key: String) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < TRIP_S * 1000.0:
		await process_frame
		if maps.current == key and current_scene and String(current_scene.get_meta("map_key", "seattle")) == key \
				and current_scene.get_node_or_null("Ride") and current_scene.get_node("Ride").hud:
			_city = current_scene
			_cells = _city.get_node_or_null(VisualCells.NODE)
			if _cells:
				_cells.set_mode(VisualCells.Mode.AUTO)  # whatever SKIATTLE_NEAR_DETAIL says
			return true
	return _check("%s loads within %.0f s" % [key, TRIP_S], false)


func _layers() -> Dictionary:
	return {
		"light": _city.get_node_or_null(CityLight.NODE),
		"snow surface": _city.get_node_or_null(SnowSurface.NODE),
		"tracks and powder": _city.get_node_or_null("Ride/" + SnowContact.NODE),
		"near cells": _cells,
		"winter trees": _cells.provider(WinterTrees.ID),
		"street kits": _cells.get_node_or_null(StreetDetail.NODE),
		"street provider": _cells.provider(StreetDetail.PROVIDER),
	}


func _listeners() -> Array:
	var got: Array = _settings.changed.get_connections().map(func(c: Dictionary) -> String:
		var who: Object = c.callable.get_object()
		return "%s.%s" % [who.get_script().resource_path.get_file() if who and who.get_script() else who, c.callable.get_method()])
	got.sort()
	return got


# ---- the near cells

# One frame. A worker gets the time it would have at 60 frames a second, and no more.
func _frame() -> void:
	if _cells.stats.pending > 0:
		OS.delay_msec(16)
	await process_frame


func _settle() -> void:
	for i in 1800:
		await _frame()
		if i > 2 and _cells.is_settled() and _cells.velocity.length() < 0.01:
			return
	_check("the cells settle within 1800 frames", false)


func _watch_from_here() -> void:
	_held = _keys()
	_seen = _held.duplicate()
	_again.clear()
	_builds_before = _cells.stats.builds
	_late = {StreetDetail.PROVIDER: INF, WinterTrees.ID: INF}
	_active = _street_cells_up()
	_cells.stats.over_cap = 0
	_cells.stats.peak_held = _cells._slots.size()


# Reads the node after a frame: what it holds, and how near the nearest cell is that it wants and hasn't shown yet.
func _watch() -> void:
	var at := Vector2(_eye.global_position.x, _eye.global_position.z)
	var waiting: Array = _cells._queue.duplicate()
	for key: Vector3i in _cells._slots:
		if _seen.has(key) and not _held.has(key):
			_again.append(VisualCells.distance_to_cell(at, Vector2i(key.x, key.y)))
		_seen[key] = true
		if _cells._slots[key].state != VisualCells.State.ACTIVE:
			waiting.append(key)
	_held = _keys()
	_note_arrivals()
	for key: Vector3i in waiting:
		for id in _late:
			if _cells._indices[id] == key.z:
				_late[id] = minf(_late[id], VisualCells.distance_to_cell(at, Vector2i(key.x, key.y)))


# The cells of kits that are up, by key.
func _street_cells_up() -> Dictionary:
	var up := {}
	var street: int = _cells._indices[StreetDetail.PROVIDER]
	for key: Vector3i in _cells._slots:
		if key.z == street and _cells._slots[key].state == VisualCells.State.ACTIVE:
			up[key] = true
	return up


# Files, under the flight, how much of each batch of a cell that came up since the last frame Godot draws from the real
# camera now: the arrival the player could see.
func _note_arrivals() -> void:
	var now := _street_cells_up()
	if _flight != "":
		var got: Dictionary = _arrivals.get_or_add(_flight, {"cells": 0, "worst": {}})
		var kits: Node = _cells.get_node(StreetDetail.NODE)
		for key: Vector3i in now:
			var cell := kits.get_node_or_null("street_%d_%d" % [key.x, key.y]) if not _active.has(key) else null
			if cell == null:
				continue
			got.cells += 1
			for mmi: MultiMeshInstance3D in cell.get_children():
				got.worst[mmi.name] = maxf(got.worst.get(mmi.name, 0.0), _share(mmi, _eye.global_position))
	_active = now


# The keys alone: the tickets hold their provider, which has to be gone with the map.
func _keys() -> Dictionary:
	var held := {}
	for key in _cells._slots:
		held[key] = true
	return held


func _built() -> int:
	return int(_cells.stats.builds) - _builds_before


# Carries the cells' camera along `line` at `speed` m/s, `up` over it.
func _fly(line: Curve3D, from: float, to: float, speed: float, up := EYE_M) -> void:
	var s := from
	while s != to:
		s = move_toward(s, to, speed * DT)
		_eye.global_position = line.sample_baked(s) + Vector3.UP * up
		await _frame()
		_watch()
		if _fades_looked_at and Engine.get_process_frames() % 20 == 0:
			_look_at_fades()


func _line(run: String) -> Curve3D:
	for p: Path3D in _city.get_node("Courses").get_children():
		if p.name == run:
			return p.curve
	return null


func _stand_at(p: Vector3) -> void:
	_eye.global_position = p
	_cells.target = _eye
	await _settle()
	_watch_from_here()


func _ride(run: String) -> void:
	var line := _line(run)
	var length := line.get_baked_length()
	await _stand_at(line.sample_baked(0.0) + Vector3.UP * EYE_M)
	_cells.stats.max_update_usec = 0
	var t0 := Time.get_ticks_msec()
	_flight = run
	await _fly(line, 0.0, length, RIDE_MPS)
	_flight = ""
	var trees: int = _cells.active_cells(WinterTrees.ID).size()
	var streets: int = _cells.active_cells(StreetDetail.PROVIDER).size()
	_check("%s, %.0f m at %.0f m/s with both kinds (%d of trees and %d of kits up at the end): at most %d of %d cells held, %d turned away" % [
			run, length, RIDE_MPS, trees, streets, _cells.stats.peak_held, _cells.max_resident, _cells.stats.over_cap],
			trees > 0 and streets > 0 and _cells.stats.over_cap == 0 and _cells.stats.peak_held <= _cells.max_resident)
	_check("  %d cells built on the way, %d of them a second time%s" % [_built(), _again.size(), ", the nearest %.0f m off" % _again.min() if _again else ""],
			_again.size() * 20 <= _built() and _again.all(func(d: float) -> bool: return d >= SEEN_M.values().max()))
	_check("  each up before it can be seen: the last to come was %s" % [_late_line()],
			_late.keys().all(func(id) -> bool: return _late[id] >= SEEN_M[id]))
	print("    (the slowest update %.1f ms, %.1fs)" % [_cells.stats.max_update_usec / 1000.0, (Time.get_ticks_msec() - t0) / 1000.0])


# The first run again with the camera ROOF_M up, over the downtown towers: where a tower's roof pieces are nearest the eye.
func _ride_roof() -> void:
	var line := _line(RUNS[0])
	await _stand_at(line.sample_baked(0.0) + Vector3.UP * ROOF_M)
	_flight = ROOF_FLIGHT
	_fades_looked_at = false
	await _fly(line, 0.0, line.get_baked_length(), RIDE_MPS, ROOF_M)
	_fades_looked_at = true
	_flight = ""


func _late_line() -> String:
	return ", ".join(_late.keys().map(func(id) -> String:
		return "%s %s" % [id, "%.0f m off (%.0f)" % [_late[id], SEEN_M[id]] if is_finite(_late[id]) else "never waited for"]))


func _turn_back() -> void:
	var line := _line(RUNS[0])
	# Where the run crosses a cell's edge, near its middle.
	var edge := line.get_baked_length() / 2.0
	var cell := VisualCells.cell_of(line.sample_baked(edge))
	while VisualCells.cell_of(line.sample_baked(edge)) == cell:
		edge += 0.5
	await _stand_at(line.sample_baked(edge - 200.0) + Vector3.UP * EYE_M)
	await _fly(line, edge - 200.0, edge + 200.0, RIDE_MPS)
	var down := _built()
	var twice := _again.size()
	await _fly(line, edge + 200.0, edge - 200.0, RIDE_MPS)
	var back := _built() - down
	_check("200 m past a cell's edge and back: %d cells built going and %d coming back, at most %d held, %d turned away; the last to come was %s" % [
			down, back, _cells.stats.peak_held, _cells.stats.over_cap, _late_line()],
			twice == 0 and back <= down and _cells.stats.over_cap == 0 and _late.keys().all(func(id) -> bool: return _late[id] >= SEEN_M[id]))
	await _stand_at(line.sample_baked(edge - 12.0) + Vector3.UP * EYE_M)
	await _fly(line, edge - 12.0, edge + 12.0, 6.0)
	await _fly(line, edge + 12.0, edge - 12.0, 6.0)
	var builds: int = _cells.stats.builds
	var evicts: int = _cells.stats.evicts
	for i in 4:
		await _fly(line, edge - 12.0, edge + 12.0, 6.0)
		await _fly(line, edge + 12.0, edge - 12.0, 6.0)
	_check("pacing 12 m either side of it, four times more: %d built, %d taken down" % [_cells.stats.builds - builds, _cells.stats.evicts - evicts],
			_cells.stats.builds == builds and _cells.stats.evicts == evicts)


# ---- the fades

# How much of `mmi` Godot draws for a camera at `from`: VISIBILITY_RANGE_FADE_SELF, by the distance to its middle.
static func _share(mmi: MultiMeshInstance3D, from: Vector3) -> float:
	var d := from.distance_to(mmi.global_transform * mmi.multimesh.custom_aabb.get_center())
	var end := mmi.visibility_range_end
	var margin := mmi.visibility_range_end_margin
	return clampf((end + margin - d) / (2.0 * margin), 0.0, 1.0)


# Every cell of kits that is up, from the rider's height and from a roof's: how much more of its fine props shows than of
# each batch that should outlast them.
func _look_at_fades() -> void:
	for over: float in [0.0, ROOF_M - EYE_M]:
		var from := _eye.global_position + Vector3.UP * over
		for cell: Node in _cells.get_node(StreetDetail.NODE).get_children():
			var fine := cell.get_node_or_null("Fine") as MultiMeshInstance3D
			if fine == null:
				continue
			var shown := _share(fine, from)
			for batch: String in ["Form", "Glass", "Roof"]:
				var other := cell.get_node_or_null(batch) as MultiMeshInstance3D
				if other:
					_worst_fade[batch] = maxf(_worst_fade.get(batch, -INF), shown - _share(other, from))


func _worst_line(flight: String) -> String:
	var got: Dictionary = _arrivals.get(flight, {"cells": 0, "worst": {}})
	return "%d cells up, the most of any batch drawn as its cell came up: %s" % [got.cells,
			", ".join(got.worst.keys().map(func(b: String) -> String: return "%s %.3f" % [b, got.worst[b]]))]


# What each batch of a cell of kits showed on the frame the cell came up, from the camera as it was.
func _arrival_checks() -> void:
	for run: String in RUNS:
		var got: Dictionary = _arrivals.get(run, {"cells": 0, "worst": {}})
		_check("every batch of kits arrives from nothing on %s (%s)" % [run, _worst_line(run)],
				got.cells > 0 and got.worst.values().all(func(v: float) -> bool: return v <= 0.0))
	var roof: Dictionary = _arrivals.get(ROOF_FLIGHT, {"cells": 0, "worst": {}})
	_check("and %.0f m up on %s at most %.1f of any (%s)" % [ROOF_M, RUNS[0], ROOF_ARRIVAL, _worst_line(ROOF_FLIGHT)],
			roof.cells > 0 and roof.worst.values().all(func(v: float) -> bool: return v <= ROOF_ARRIVAL))


func _fade_checks() -> void:
	_check("every cell's fine props fade before its fronts, its glass and its roof pieces, from the street and from a roof (the most they led by: %s)" % [_worst_fade],
			_worst_fade.size() == 3 and _worst_fade.values().all(func(v: float) -> bool: return v <= 0.0))
	var kits := 0.0
	for r: Vector2 in StreetDetail.RANGES:
		kits = maxf(kits, r.x + r.y)
	var nearest := {}
	for group: String in ["Buildings", "Trees"]:
		nearest[group] = INF
		for g: GeometryInstance3D in _city.get_node(group).find_children("*", "GeometryInstance3D", true, false):
			if g.visibility_range_end > 0.0:
				nearest[group] = minf(nearest[group], g.visibility_range_end - g.visibility_range_end_margin)
	_check("and long before what they stand on: the kits are gone by %.0f m; the first building to go starts at %.0f m, the first tile of trees at %.0f m" % [
			kits, nearest.Buildings, nearest.Trees], nearest.values().all(func(v: float) -> bool: return v > 5.0 * kits))


# ---- every preset in every light

func _matrix() -> void:
	await _stand_at(_line(RUNS[0]).sample_baked(300.0) + Vector3.UP * EYE_M)
	for light: String in CityLight.LIGHTS:
		var wrong := []
		for preset: String in ["medium", "low", "high", "low", "ultra"]:  # on and off by turns
			_use(preset, light)
			await _settle()
			await process_frame
			var bad := _bad(preset, light)
			if not bad.is_empty():
				wrong.append("%s: %s" % [preset, ", ".join(bad)])
		_check("%s on Low, High, Medium and Ultra: every layer on or off with the preset and in the one light %s" % [light, wrong], wrong.is_empty())


# The layers that aren't as `preset` and `light` have them.
func _bad(preset: String, light: String) -> Array:
	var near := preset != "low"  # the snow and what stands on it
	var rich := preset in ["high", "ultra"]  # what a light adds
	var layers := _layers()
	var streets: Node = layers["street kits"]
	var contact: Node = layers["tracks and powder"]
	var surface: Node = layers["snow surface"]
	var rooms: Array = CityLight.ROOMS.get(light, CityLight.DARK_ROOMS)
	var got := {
		"the light": [layers.light.light, light],
		"snowfall": [layers.light.get_node_or_null("Snowfall") != null, rich and light == CityLight.SNOWS],
		"snow surface": [surface != null and surface.is_dressed(), near],
		"glints": [surface.params.pr_glint if surface else null, SnowSurface.LIGHTS[light].pr_glint if near else null],
		"tracks": [contact.is_on(), near],
		"powder": [contact.plumes.size(), 2 if near else 0],
		"near cells": [_cells.enabled, near],
		"trees up": [_cells.active_cells(WinterTrees.ID).size() > 0, near],
		"trees marked": [layers["winter trees"].stats.tiles_marked > 0, near],
		"kits up": [_cells.active_cells(StreetDetail.PROVIDER).size() > 0, near],
		"street lamps": [streets.lamps_lit, light == "dusk"],
		"lamps' lights": [streets.lights_on() > 0, near and light == "dusk"],
	}
	for mat: ShaderMaterial in _city.building_materials():
		var name := "landmarks" if mat.get_shader_parameter("landmark") else "buildings"
		got["rooms in the %s" % name] = [[mat.get_shader_parameter("lit_fraction"), mat.get_shader_parameter("lit_energy")], rooms]
		got["detail of the %s" % name] = [{"interiors": mat.get_shader_parameter("interiors"), "pane_wobble": mat.get_shader_parameter("pane_wobble"),
				"houses_m": _houses_m()}, SettingsScript.FACADE_DETAIL[preset]]
	return got.keys().filter(func(k: String) -> bool: return got[k][0] != got[k][1])


# How far off every low-rise tile is drawn (m), or -1 when they differ.
func _houses_m() -> float:
	var far := {}
	for tile in _city.get_node("Buildings").get_children():
		if tile.name.begins_with("low_"):
			for mi: MeshInstance3D in tile.find_children("*", "MeshInstance3D", true, false):
				far[mi.visibility_range_end] = true
	return far.keys()[0] if far.size() == 1 else -1.0


# ---- the HUD over it all

func _hud_checks() -> void:
	var hud: Node = _city.get_node("Ride").hud
	if hud.arrow == null:
		hud._build_survival()
		hud.show_survival(false)
	var least := INF
	for bar: ProgressBar in [hud.progress, hud.health_bar, _city.get_node("Ride").scoring._bar]:
		var track: Color = bar.get_theme_stylebox("background").bg_color * bar.modulate
		var fill: Color = bar.get_theme_stylebox("fill").bg_color * bar.modulate
		for behind: Color in [Color.BLACK, SUNLIT_SNOW, Color.WHITE]:
			least = minf(least, _contrast(behind.blend(track).blend(fill), behind.blend(track)))
	_check("the HUD's bars: filled from empty by %.1f:1 at least over a black wall, sunlit snow and pure white (WCAG 2.2's 3:1 for a graphic)" % least, least >= 3.0)
	var lines: Array = hud.arrow.find_children("*", "Line2D", false, false)
	var off := _contrast(hud.arrow.color, lines[0].default_color) if lines else 1.0
	_check("the survival arrow has a dark line all round, %.1f:1 against it" % off,
			lines.size() == 1 and lines[0].closed and lines[0].points == hud.arrow.polygon and off >= 3.0)


# WCAG 2.2's contrast ratio of two opaque sRGB colours.
static func _contrast(a: Color, b: Color) -> float:
	var of := func(c: Color) -> float:
		var l := c.srgb_to_linear()
		return 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b + 0.05
	return maxf(of.call(a), of.call(b)) / minf(of.call(a), of.call(b))


# ---- Seattle, Baker, Seattle

func _trip(maps: Node, gone: Array, names: Array, nodes: int, orphans: float, listeners: Array) -> void:
	_cells.target = null
	_city = null
	_cells = null
	maps.board(maps.routes.filter(func(r: Dictionary) -> bool: return r.key == "baker")[0])
	if not await _arrive(maps, "baker"):
		return
	for i in 30:
		await process_frame
	var left := range(gone.size()).filter(func(i: int) -> bool: return gone[i].get_ref() != null).map(func(i: int) -> String: return names[i])
	_check("in Baker, every layer of Seattle is freed (left: %s)" % [left], left.is_empty())
	var theirs := _layers().keys().filter(func(l: String) -> bool: return _layers()[l] != null)
	_check("  which has the layers the ski areas share, in its own day, and none of the street kits (has: %s)" % ", ".join(theirs),
			_city.get_node(CityLight.NODE).light == "day" and theirs == ["light", "snow surface", "tracks and powder", "near cells", "winter trees"])
	_check("  and no orphan nodes are left behind (%d, then %d)" % [orphans, Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)],
			Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) <= orphans)
	maps.board({"key": "seattle", "title": "Seattle", "scene": maps.seattle_scene} if maps.departures().is_empty() else maps.departures()[0])
	if not await _arrive(maps, "seattle"):
		return
	await _settle()
	var again := _layers()
	_check("back in Seattle every layer is up again, in the light the settings have (%s)" % again.light.light,
			again.values().all(func(l) -> bool: return l != null) and again.light.light == "day" and _bad("high", "day").is_empty())
	_check("  with the same things listening to Settings, once each (%d, then %d)" % [listeners.size(), _listeners().size()], _listeners() == listeners)
	_check("  as many nodes (%d, then %d), and no orphans (%d)" % [nodes, get_node_count(), Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)],
			get_node_count() == nodes and Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) <= orphans)


func _check(what: String, cond: bool) -> bool:
	print("  %s: %s" % [what, "ok" if cond else "FAIL"])
	_ok = _ok and cond
	return cond
