# Headless check of the winter pass on the ski areas (task V16): the snow's surface, the tracks and powder, and the streamed
# winter crowns, on Baker, Stevens and Crystal as resort.gd and ride_setup.gd attach them. Each layer's own test checks how
# it works (test_snow, test_snow_contact, test_winter_trees); this one checks it on each area's own ground, trees and runs.
#   - Two rides an area, on skis and on the board, down a run through its trees: the pass up and at work in every one.
#   - One trip by bus, Seattle, Baker, Stevens, Crystal and Seattle again. In each area, on High:
#       the colours painted on its ground, read from the terrain: snow on SNOW and GROOMED, none on ROCK, ROAD and CANOPY;
#       each tree within 300 m of its run drawn once, the crowns up before they can be seen along it, the tiles as built
#       once the camera has gone, and TreeCollision the same with the crowns and without;
#       two tracks or one for all six profiles, lying on the snow they cut;
#       its own mountain day in every light, and nothing of Seattle's street kits;
#       Low, Ultra, Medium and High chosen live: the map as built, to the same material objects, or the whole pass.
#     After each leg everything of the last map is freed. Back in Seattle: the same node count, the same listeners to Settings,
#     no orphan, and no engine or script error in any of it. The player's own settings file stays as it was.
# `-- --trace <file>` writes the rides' state every tick at full precision. `--off` rides on Low, without the pass, and stops
# after the rides: tools/validate.sh compares the two files, so a pass that moved a ride fails.
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_resort_winter.gd
extends SceneTree

const Scratch = preload("res://tools/scratch.gd")
const SettingsScript = preload("res://scripts/settings.gd")
const CityLight = preload("res://scripts/city_light.gd")
const SnowSurface = preload("res://scripts/snow_surface.gd")
const SnowContact = preload("res://scripts/snow_contact.gd")
const VisualCells = preload("res://scripts/visual_cells.gd")
const WinterTrees = preload("res://scripts/winter_trees.gd")
const TreeCrowns = preload("res://scripts/tree_crowns.gd")
const StreetDetail = preload("res://scripts/street_detail.gd")

const DT := 1.0 / 60.0
## Each area and a run of it that goes through its trees.
const RUNS := {"baker": "Nosedive", "stevens": "Outerlimits", "crystal": "I-5"}
## How far each area's crowns reach, as a share of Seattle's distances: `CROWN_REACH` in resort.gd.
const REACH := {"baker": 1.0, "stevens": 1.0, "crystal": 0.6}
const RIDE_KINDS := ["ski", "snowboard"]
const RIDE_S := 12
## Each profile's tracks and the width (m) of what cuts them, as rider_figure.gd builds it.
const PLANKS := {"ski": [2, 0.09], "ski_skins": [2, 0.09], "splitboard_skins": [2, 0.125],
		"snowboard": [1, 0.25], "splitboard": [1, 0.25], "snowskate": [1, 0.216]}
## Grooves may lie this far over the collision under their middle (m), as in test_snow_contact.gd.
const LIE_M := Vector2(-0.01, 0.05)
## The ground's colours as pipeline/r50_export.py names them, and whether each is snow.
const GROUND := {"SNOW": 1.0, "GROOMED": 1.0, "ROCK": 0.0, "ROAD": 0.0, "CANOPY": 0.0}
const SAMPLE_M := 8.0
## The fastest the autopilot rides, and the chase camera's height over the snow.
const RIDE_MPS := 40.0
const EYE_M := 2.5
const FLIGHT_M := 1000.0
const REACH_M := 300.0
const TRIP_S := 180.0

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
var _errors := Errors.new()
var _settings: Node
var _map: Node3D
var _cells: Node3D
var _trees: WinterTrees   # the crowns' provider on the map
var _eye := Node3D.new()  # what the cells follow in place of the camera
var _cuts: Array = []     # {lane, at, spread} since the last _cuts.clear()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	OS.add_logger(_errors)
	var args := Array(OS.get_cmdline_user_args())
	var at := args.find("--trace")
	var off := args.has("--off")
	_settings = root.get_node("Settings")
	var theirs := FileAccess.get_md5(SettingsScript.PATH)  # "" when the player has none
	_settings.path = Scratch.saves().path_join("settings.json")
	_use("low" if off else "high")
	await _rides(args[at + 1] if at >= 0 else "", off)
	if not off:
		print("  (%.1fs)" % ((Time.get_ticks_msec() - t0) / 1000.0))
		root.add_child(_eye)
		await _trip()
		_eye.free()
		_check("the player's own settings file is as it was, and the presets went to the scratch one",
				FileAccess.get_md5(SettingsScript.PATH) == theirs and FileAccess.file_exists(_settings.path))
	var said := _errors.said()
	_check("no engine or script error in any of it %s" % [said], said.is_empty())
	OS.remove_logger(_errors)
	print("resort winter: %s, %.1fs" % ["PASS" if _ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if _ok else 1)


func _use(preset: String, light := "day") -> void:
	_settings.values = SettingsScript.preset_values(preset)
	_settings.values.light = light
	_settings.apply()


# ---- the rides

func _rides(trace: String, off: bool) -> void:
	var lines := PackedStringArray()
	for key: String in RUNS:
		var area: Node3D = load("res://resorts/%s/%s.tscn" % [key, key]).instantiate()
		root.add_child(area)
		for i in 5:
			await physics_frame
		var ride: Node = area.get_node("Ride")
		var contact: Node = ride.get_node(SnowContact.NODE)
		var cells: Node3D = area.get_node(VisualCells.NODE)
		cells.set_mode(VisualCells.Mode.AUTO)  # whatever SKIATTLE_NEAR_DETAIL says
		contact.laid.connect(_on_laid)
		for kind in RIDE_KINDS:
			_cuts.clear()
			ride._use_profile(kind)
			ride.start_run(ride.course_named(RUNS[key]))
			while ride.state == ride.State.COUNT:
				await physics_frame
				lines.append(_state(ride))
			ride.toggle_autopilot()
			for i in RIDE_S * 60:
				await physics_frame
				lines.append(_state(ride))
			var up: int = cells.active_cells(WinterTrees.ID).size()
			var dressed: bool = area.get_node_or_null(SnowSurface.NODE) != null
			_check("%s, %s on %s: %.0f m ridden %s (%d grooves, %d cells of crowns)" % [key, kind, RUNS[key], ride.s,
					"on Low, the map as built" if off else "with the whole pass up", _cuts.size(), up],
					ride.s > 40.0 and (not dressed and _cuts.is_empty() and up == 0 if off else dressed and _cuts.size() > 150 and up > 20))
		area.free()
	if trace != "":
		var f := FileAccess.open(trace, FileAccess.WRITE)
		f.store_string("\n".join(lines) + "\n")
		f.close()
		print("  trace of %d ticks in %s" % [lines.size(), trace])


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


func _on_laid(_slot: int, lane: int, at: Transform3D, spread: float) -> void:
	_cuts.append({"lane": lane, "at": at, "spread": spread})


# ---- Seattle, Baker, Stevens, Crystal, Seattle

func _trip() -> void:
	var maps: Node = root.get_node("Maps")
	_use("high")
	change_scene_to_file(maps.seattle_scene)
	if not await _arrive(maps, "seattle"):
		return
	await _stand(_map.get_node("Ride").courses[0].points[0])
	var nodes := get_node_count()
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var listeners := _listeners()
	for key: String in RUNS.keys() + ["seattle"]:
		var t0 := Time.get_ticks_msec()
		var last := String(_map.get_meta("map_key", "seattle"))
		var gone := _held()
		_map = null
		_cells = null
		_trees = null
		var there: Array = maps.routes.filter(func(r: Dictionary) -> bool: return r.key == key)
		maps.board(there[0] if there else {"key": "seattle", "title": "Seattle", "scene": maps.seattle_scene, "operator": "", "road": "",
				"seattle_stop": "", "address": ""})
		if not await _arrive(maps, key):
			return
		for i in 30:
			await process_frame
		var left := gone.keys().filter(func(k: String) -> bool: return gone[k].get_ref() != null)
		_check("%s to %s: all %d of the last map's layers, materials and meshes are freed (left: %s)" % [last, key, gone.size(), left], left.is_empty())
		_check("  with no orphan node left behind (%d, then %d)" % [orphans, Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)],
				Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) <= orphans)
		if key != "seattle":
			await _area_checks(key)
			print("    (%s in %.1fs)" % [key, (Time.get_ticks_msec() - t0) / 1000.0])
	await _stand(_map.get_node("Ride").courses[0].points[0])
	_check("Seattle again: every layer up, its street kits too", _wrong(true).is_empty() and _cells.get_node_or_null(StreetDetail.NODE) != null
			and _cells.active_cells(StreetDetail.PROVIDER).size() > 0)
	_check("  as many nodes as before the trip (%d, then %d)" % [nodes, get_node_count()], get_node_count() == nodes)
	_check("  and the same things listening to Settings, once each (%d, then %d)" % [listeners.size(), _listeners().size()], _listeners() == listeners)


# The map once it has loaded, its ride set up and its layers on.
func _arrive(maps: Node, key: String) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < TRIP_S * 1000.0:
		await process_frame
		if maps.current == key and current_scene and String(current_scene.get_meta("map_key", "seattle")) == key \
				and current_scene.get_node_or_null("Ride") and current_scene.get_node("Ride").hud:
			_map = current_scene
			_cells = _map.get_node(VisualCells.NODE)
			_cells.set_mode(VisualCells.Mode.AUTO)
			_cells.target = _eye
			_trees = _cells.provider(WinterTrees.ID)
			return true
	return _check("%s loads within %.0f s" % [key, TRIP_S], false)


func _listeners() -> Array:
	var got: Array = _settings.changed.get_connections().map(func(c: Dictionary) -> String:
		var who: Object = c.callable.get_object()
		return "%s.%s" % [who.get_script().resource_path.get_file() if who and who.get_script() else who, c.callable.get_method()])
	got.sort()
	return got


# Weak references to what the pass put on the map: its nodes, and the materials and meshes it made for them.
func _held() -> Dictionary:
	var contact: Node = _map.get_node("Ride/" + SnowContact.NODE)
	var all := {
		"the map": _map, "snow surface": _map.get_node(SnowSurface.NODE), "snow shader": _map.get_node("Terrain3D").material.shader_override,
		"tracks": contact, "grooves": contact.trail.multimesh, "powder material": contact._puff,
		"light": _map.get_node(CityLight.NODE), "environment": _map.get_node(CityLight.NODE)._env,
		"cells": _cells, "winter trees": _trees, "crowns": _trees._grove, "crown mesh": _trees._meshes[0][0],
		"crown material": _trees._crown_materials[0], "tile material": _trees._tile_material,
	}
	if _trees._grove.get_child_count() > 0:
		all["a cell's crowns"] = _trees._grove.get_child(0)
	var refs := {}
	for what: String in all:
		refs[what] = weakref(all[what])
	return refs


# ---- one area

func _area_checks(key: String) -> void:
	_check("%s on High: the whole pass, and nothing of Seattle's streets (wrong: %s)" % [key, _wrong(true)], _wrong(true).is_empty())
	_ground_checks()
	var line: Curve3D = null
	for p: Path3D in _map.get_node("Courses").get_children():
		if p.name == RUNS[key]:
			line = p.curve
	await _tree_checks(key, line)
	await _track_checks(line)
	await _preset_checks(line)


# What of the pass, `on` or off, isn't as it should be on the map now. Street kits are Seattle's alone.
func _wrong(on: bool) -> Array:
	var seattle := String(_map.get_meta("map_key", "seattle")) == "seattle"
	var terrain: Node = _map.get_node("Terrain3D")
	var surface: Node = _map.get_node_or_null(SnowSurface.NODE)
	var contact: Node = _map.get_node_or_null("Ride/" + SnowContact.NODE)
	var light: Node = _map.get_node(CityLight.NODE)
	var kits := _map.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.get_script() == StreetDetail)
	var got := {
		"snow surface": [surface != null and surface.is_dressed(), on],
		"snow shader": [terrain.material.shader_override_enabled, on],
		"tracks": [contact != null and contact.is_on() and contact.trail != null, on],
		"near cells": [_cells.enabled, on],
		"winter trees": [_trees != null, true],
		"crowns": [_trees._grove.get_child_count() > 0 or on, on],
		"light": [light.light, "day"],
		"snowfall": [light.get_node_or_null("Snowfall") != null, false],
		"street kits": [[kits.size(), _cells.provider(StreetDetail.PROVIDER) != null], [1, true] if seattle else [0, false]],
	}
	return got.keys().filter(func(k: String) -> bool: return got[k][0] != got[k][1])


## The terrain's own colours, every SAMPLE_M across the area, through pr_snow_mask() as shaders/snow.gdshaderinc has it.
func _ground_checks() -> void:
	var mask := Expression.new()
	var line := _find("(?s)float pr_snow_mask\\(vec3 c\\) \\{\\s*return ([^;]*);\\s*\\}", FileAccess.get_file_as_string("res://shaders/snow.gdshaderinc"))
	mask.parse(line.get_string(1), ["c"])
	var text := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../pipeline/r50_export.py"))
	var named := {}
	for colour: String in GROUND:
		var rgb := _find("(?m)^%s = \\((\\d+), (\\d+), (\\d+)\\)" % colour, text)
		named[Color8(int(rgb.get_string(1)), int(rgb.get_string(2)), int(rgb.get_string(3))).to_rgba32()] = colour
	var data: Terrain3DData = _map.get_node("Terrain3D").data
	var aoi: Array = _map.get_meta("aoi_godot")
	var seen := {}
	for z in range(int(aoi[1]) + 4, int(aoi[3]), int(SAMPLE_M)):
		for x in range(int(aoi[0]) + 4, int(aoi[2]), int(SAMPLE_M)):
			var c := data.get_color(Vector3(x, 0, z))
			c.a = 1.0
			seen[c.to_rgba32()] = seen.get(c.to_rgba32(), 0) + 1
	var wrong := []
	var share := {}
	var total: int = seen.values().reduce(func(a: int, b: int) -> int: return a + b, 0)
	for rgb: int in seen:
		if not named.has(rgb):
			wrong.append("an unnamed colour %08x" % rgb)
			continue
		share[named[rgb]] = snappedf(100.0 * seen[rgb] / total, 0.1)
		var got: float = mask.execute([Color.hex(rgb).srgb_to_linear()])
		if not is_equal_approx(got, GROUND[named[rgb]]):
			wrong.append("%s %.2f" % [named[rgb], got])
	_check("  its ground, %d points in %% %s: the snow's surface on SNOW and GROOMED, the built look on the rest (wrong: %s)" % [total, share, wrong.slice(0, 4)],
			wrong.is_empty() and share.size() == GROUND.size())


func _find(pattern: String, text: String) -> RegExMatch:
	return RegEx.create_from_string(pattern).search(text)


# ---- the trees

## One update of the cells, with the worker tasks given the 60th of a second they would have had.
func _step() -> void:
	if not _trees._grove.jobs.is_empty():
		OS.delay_msec(16)
		_trees._grove._process(DT)
	_cells.update(DT)


## Puts the cells' camera over `p` and waits, in the game's own frames, until every cell it wants is up.
func _stand(p: Vector3) -> void:
	_eye.global_position = p + Vector3.UP * EYE_M
	for i in 1800:
		if _cells.stats.pending > 0 or not _trees._grove.jobs.is_empty():
			OS.delay_msec(16)
		await process_frame
		if i > 2 and _trees._grove.jobs.is_empty() and _cells.is_settled() and _cells.velocity.length() < 0.01:
			return
	_check("the cells settle within 1800 frames", false)


func _tree_checks(key: String, line: Curve3D) -> void:
	var tiles := _map.get_node("Trees")
	var corner: Vector2 = _map.get_node("TreeCollision").origin_xz
	var as_built := _tile_look()
	var middle := line.sample_baked(line.get_baked_length() / 2.0)
	await _stand(middle)
	var got := _owners(corner)
	_check("  halfway down %s: %d trees in %.0f m, %d with crowns, %d not drawn exactly once; %d cells, %d batches, %.2f M triangles before culling, %d of %d tiles marked" % [
			RUNS[key], got[0], REACH_M, got[2], got[1], _cells.stats.resident, _trees.stats.batches, _trees.stats.triangles / 1e6, _trees.stats.tiles_marked, tiles.get_child_count()],
			got[0] > 500 and got[2] > 200 and got[1] == 0 and _trees.stats.tiles_marked in range(1, 5) and _cells.stats.over_cap == 0)

	# The three drawings have to change over at the same distances, or a tree is drawn twice or not at all in between.
	var bands := _trees._crown_materials.map(func(m: ShaderMaterial) -> Array: return [m.get_shader_parameter("near_band"), m.get_shader_parameter("far_band")])
	var want := [WinterTrees.NEAR_BAND * _trees.reach, WinterTrees.FAR_BAND * _trees.reach]
	_check("  the crowns reach %.0f %% as far as Seattle's, as this area's should (%.0f %%): middle ones from %.0f m, the tile's own by %.0f m, one distance in every shader, and cells from %.0f m" % [
			_trees.reach * 100.0, REACH[key] * 100.0, want[0].x, want[1].y, _trees.load_m],
			_trees.reach == REACH[key] and bands == [want, want] and _trees._tile_material.get_shader_parameter("far_band") == want[1] and _trees.load_m > want[1].y + _cells.replan_m
			and _trees.unload_m > _trees.load_m)

	# Down the run faster than the autopilot rides it: how near the nearest cell still to come ever was.
	await _stand(line.sample_baked(0.0))
	_cells.stats.max_update_usec = 0
	_cells.stats.peak_held = 0
	var late := INF
	var s := 0.0
	while s < minf(FLIGHT_M, line.get_baked_length()):
		s += RIDE_MPS * DT
		_eye.global_position = line.sample_baked(s) + Vector3.UP * EYE_M
		_step()
		var at := Vector2(_eye.global_position.x, _eye.global_position.z)
		for k: Vector3i in _cells._queue + _cells._slots.keys().filter(func(k: Vector3i) -> bool: return _cells._slots[k].state != VisualCells.State.ACTIVE):
			late = minf(late, VisualCells.distance_to_cell(at, Vector2i(k.x, k.y)))
	var far := WinterTrees.FAR_BAND.y * _trees.reach
	_check("  %.0f m down it at %.0f m/s: each cell up before its trees change, the last to come %.0f m off (%.0f); %d cells held at most, the slowest update %.1f ms" % [
			s, RIDE_MPS, late, far, _cells.stats.peak_held, _cells.stats.max_update_usec / 1000.0],
			late > far and _cells.stats.over_cap == 0)

	await _stand(middle)
	var tc: Node3D = _map.get_node("TreeCollision")
	tc.target = _eye
	var bodies := []
	for mode in [VisualCells.Mode.ON, VisualCells.Mode.OFF]:
		_cells.set_mode(mode)
		tc.clear()
		tc.fill_now()
		bodies.append([tc.stats.cells, tc.stats.trunks, tc.stats.boughs, hash(tc.trunks_near(Vector2(middle.x, middle.z), 150.0))])
	_cells.set_mode(VisualCells.Mode.AUTO)
	tc.target = null
	tc.clear()
	_check("  TreeCollision there, [cells, trunks, boughs, trunks in 150 m]: %s with the crowns and %s without; %d bodies of the crowns' own" % [
			bodies[0], bodies[1], _cells.find_children("*", "CollisionObject3D", true, false).size()],
			bodies[0] == bodies[1] and bodies[0][1] > 100 and _cells.find_children("*", "CollisionObject3D", true, false).is_empty())

	await _stand(middle)
	var were := _trees._grove.get_child_count()
	await _stand(middle + Vector3(40000.0, 0.0, 0.0))  # off the map: the cells go by eviction, not by a switch
	_check("  %d cells of crowns, then none with the camera gone: the tiles in their own material, unmarked and unwritten" % were,
			were > 10 and _trees._grove.get_child_count() == 0 and _trees.stats.tiles_marked == 0 and _tile_look() == as_built)


## Every tile's MultiMesh, its transforms, its material and its mask.
func _tile_look() -> Array:
	return _map.get_node("Trees").get_children().map(func(n: MultiMeshInstance3D) -> Array:
		return [n.multimesh, hash(n.multimesh.buffer), n.material_override, _rows(n)])


## The tile's mask as its node has it: 16 rows of bits, all zero for a node never marked.
func _rows(node: MultiMeshInstance3D) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in 4:
		var four: Variant = node.get_instance_shader_parameter("rows_%d" % i)
		for k in 4:
			out.append(four[k] if four is Vector4i else 0)
	return out


## Who draws each tree within REACH_M, from the nodes: the tiles' transforms and masks, and the crowns' transforms.
## Returns [trees, trees not drawn exactly once, trees in crowns].
func _owners(corner: Vector2) -> Array:
	var at := Vector2(_eye.global_position.x, _eye.global_position.z)
	var stands := {}  # foot -> [detailed, middle]
	for stand in _trees._grove.get_children():
		for node: MultiMeshInstance3D in stand.get_children():
			var b := node.multimesh.buffer
			for o in range(0, b.size(), WinterTrees.STRIDE):
				var foot := Vector3(b[o + 3], b[o + 7], b[o + 11])
				if not stands.has(foot):
					stands[foot] = [0, 0]
				stands[foot][int(node.name.begins_with("middle"))] += 1
	var out := [0, 0, 0]
	for node: MultiMeshInstance3D in _map.get_node("Trees").get_children():
		var name := node.name.split("_")
		var rect := Rect2(corner + Vector2(int(name[1]), int(name[2])) * VisualCells.TILE_M, Vector2.ONE * VisualCells.TILE_M)
		if at.distance_to(at.clamp(rect.position, rect.end)) > REACH_M:
			continue
		var worn := node.material_override == _trees._tile_material
		var rows := _rows(node)
		var b := node.multimesh.buffer
		for o in range(0, b.size(), WinterTrees.STRIDE):
			var foot := Vector3(b[o + 3], b[o + 7], b[o + 11])
			if at.distance_to(Vector2(foot.x, foot.z)) > REACH_M:
				continue
			var cell := VisualCells.cell_of(foot)
			var marked := worn and rows[cell.y & 15] >> (cell.x & 15) & 1 == 1
			var crowns: Array = stands.get(foot, [0, 0])
			var share := WinterTrees.shares(_eye.global_position.distance_to(foot), true, _trees.reach)
			var drawn: float = share.x * crowns[0] + share.y * crowns[1] + (share.z if marked else 1.0)
			out[0] += 1
			out[1] += int(absf(drawn - 1.0) > 1e-5 or crowns != ([1, 1] if marked else [0, 0]))
			out[2] += int(marked)
	return out


# ---- the tracks

## A second on the run's snow for each profile, then each groove against the collision under it.
func _track_checks(line: Curve3D) -> void:
	var ride: Node = _map.get_node("Ride")
	var rider: CharacterBody3D = ride.rider
	var contact: Node = ride.get_node(SnowContact.NODE)
	contact.laid.connect(_on_laid)
	ride.enter(ride.State.MENU)  # nobody to put the rider back on a course ...
	ride.hold_rider(ride.Hold.MENU, false)  # ... and it rides all the same
	ride.set_driver(ride.Driver.NONE)
	rider.visible = true
	var space := _map.get_world_3d().direct_space_state
	var s := line.get_baked_length() * 0.4
	var at := line.sample_baked(s)
	var way := ((line.sample_baked(s + 10.0) - at) * Vector3(1, 0, 1)).normalized()
	var wrong := []
	var worst := Vector2(INF, -INF)
	var counts := []
	for kind: String in PLANKS:
		rider.place(at + Vector3.UP * 0.5, way)
		ride.use_camera(ride.chase, true)
		rider.set_physics_process(false)
		for i in 30:
			await physics_frame  # Terrain3D builds its collision round the camera
		var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 5.0, at + Vector3.DOWN * 5.0, 1, [rider.get_rid()]))
		if down.is_empty():
			wrong.append("%s: no ground" % kind)
			continue
		rider.place(down.position + Vector3.UP * 0.05, way)
		rider.profile = load("res://riders/%s.tres" % kind)  # after place(), which takes skins off
		rider.velocity = way.slide(down.normal).normalized() * 8.0
		rider.set_physics_process(true)
		_cuts.clear()
		for i in 60:
			await physics_frame
		var lanes := {}
		var lies := true
		for c: Dictionary in _cuts:
			lanes[c.lane] = true
			lies = lies and is_equal_approx(c.spread, (PLANKS[kind][1] - 0.09) / 2.0)
			var up: Vector3 = c.at.basis.y.normalized()
			var p: Vector3 = c.at.origin
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + up * 0.6, p - up * 0.6, 1, [rider.get_rid()]))
			var over := (p - hit.position as Vector3).dot(hit.normal) if hit else INF
			worst = Vector2(minf(worst.x, over), maxf(worst.y, over))
		counts.append(_cuts.size())
		if lanes.size() != PLANKS[kind][0] or _cuts.size() < 10 * PLANKS[kind][0] or not lies:
			wrong.append("%s: %d grooves in %d tracks" % [kind, _cuts.size(), lanes.size()])
	_check("  the six profiles' tracks, %s grooves in a second, %.3f to %.3f m over the snow's collision (wrong: %s)" % [counts, worst.x, worst.y, wrong],
			wrong.is_empty() and worst.x > LIE_M.x and worst.y < LIE_M.y)
	contact.laid.disconnect(_on_laid)


# ---- the presets

## Each preset chosen as the settings screen does it, then every light on High.
func _preset_checks(line: Curve3D) -> void:
	var terrain: Node = _map.get_node("Terrain3D")
	var material: Resource = terrain.material
	var body: RID = terrain.collision.get_rid()
	await _stand(line.sample_baked(line.get_baked_length() / 2.0))
	var off_look := []
	var wrong := []
	for preset: String in ["low", "ultra", "medium", "high"]:
		_settings.use_preset(preset)
		var on := preset in ["high", "ultra"]
		if on:
			await _stand(line.sample_baked(line.get_baked_length() / 2.0))
		# Off, it is all gone within the call that switched it.
		var bad := _wrong(on)
		if terrain.material != material or on != (material.shader_override != null) or on != material.get("_shader_parameters").has(&"pr_glint"):
			bad.append("the terrain's material")
		if not body.is_valid() or terrain.collision.get_rid() != body:
			bad.append("the terrain's collision body")
		if on != (_trees.stats.tiles_marked > 0):
			bad.append("the tiles' marks")
		if not on:
			off_look.append(_tile_look())
		if bad:
			wrong.append("%s: %s" % [preset, ", ".join(bad)])
	var plain: bool = off_look[0].all(func(t: Array) -> bool: return t[2] is StandardMaterial3D and t[3].count(0) == 16)
	_check("  Low, Ultra, Medium and High chosen live: the map as built, its own materials back, or the whole pass, and one collision body throughout %s" % [wrong],
			wrong.is_empty() and plain and off_look[0] == off_look[1])
	var contact: Node = _map.get_node("Ride/" + SnowContact.NODE)
	var surface: Node = _map.get_node(SnowSurface.NODE)
	var sky: Sky = _map.get_node(CityLight.NODE)._env.sky
	var moved := []
	for light: String in CityLight.LIGHTS:
		_use("high", light)
		var tint: Color = contact._puff.albedo_color.srgb_to_linear()
		if not (_wrong(true).is_empty() and surface.params.pr_glint == SnowSurface.LIGHTS.day.pr_glint and tint.is_equal_approx(SnowContact.POWDER_TINT.day)
				and _map.get_node(CityLight.NODE)._env.sky == sky):
			moved.append(light)
	_use("high")
	_check("  its own mountain day, sky, glints and powder whichever light is chosen (moved by: %s)" % [moved], moved.is_empty())


func _check(what: String, cond: bool) -> bool:
	print("  %s: %s" % [what, "ok" if cond else "FAIL"])
	_ok = _ok and cond
	return cond
