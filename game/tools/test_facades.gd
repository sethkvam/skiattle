# Headless check of what the facade shader, the walker and anything placed on a wall know about a building (task V5):
#   1. a class and an ID go through a UV and back unchanged, in a 32-bit mesh, up to the 31 bits an ID has, and to the same
#      UV as pipeline/building_id.py writes;
#   2. shaders/building.gdshader compiles (headless Godot compiles shaders, and lists no uniforms for one that fails);
#   3. scripts/facade_layout.gd on fixtures worked by hand: styles, finishes, floors 3.4 m and 4 m apart, opening centres
#      on masonry and curtain walls on both sides of the world's origin, holds and arches;
#   4. every building tile of seattle.tscn against its glb, in any order, since the importer sorts the vertices: as many of
#      each UV and colour, and SAMPLES_PER_TILE vertices where and how the glb has them; every class and ID valid, and
#      class and colour agreeing on every wall, no vertex's attributes compressed (Godot would quantise every ID to
#      16 bits) and every tile's .import asking for that. A building of class 0, one of 50_export_engine.py's NAMED
#      rows no landmark module rebuilt, is allowed and drawn as a landmark: neutral. It prints the buildings' vertex memory;
#   5. opening centres worked from a wall's exported normal, as a site beside the city has it, fall within SAME_M of the
#      ones worked from the imported mesh, whose normals the shader has;
#   6. the scene's materials: the _facade landmarks have their own, neutral one, and no UVs.
#   godot --headless --path game --script res://tools/test_facades.gd
extends SceneTree

const FacadeLayout = preload("res://scripts/facade_layout.gd")
const Scratch = preload("res://tools/scratch.gd")

const SHADER := "res://shaders/building.gdshader"
const UNIFORMS := ["snow", "glass", "landmark", "lit_fraction", "lit_energy", "interiors", "pane_wobble"]
const FORCE_UNCOMPRESSED := "meshes/force_disable_compression=true"
const REBUILD := "rebuild with (cd pipeline && ../.tools/env/bin/python 50_export_engine.py --buildings-only) && make import city-scene"
## IDs and their (u, v) for class 4, as pipeline/building_id.py's encode() gives them: small ones, each side of U's 16 bits
## and of a float32's 2^24, the highest OSM way in the map, and the first and last of the IDs made from a centroid.
const ENCODED := {
	1: Vector2(1, 4), 4712871: Vector2(59815, 572), 65535: Vector2(65535, 4), 65536: Vector2(0, 12),
	16777217: Vector2(1, 2052), 1568982153: Vector2(50313, 191524), 1610612736: Vector2(0, 196612),
	2147483647: Vector2(65535, 262140),
}
const WALL_NY := 0.6        # a face whose normal rises less than this is a wall: the shader's split
const SAME_M := 0.02        # m: how near two reckonings of one opening's centre must be
const ROOFS_EVERY := 40        # walls of a tile whose last floor is checked against their roof
const SAMPLES_PER_TILE := 240  # vertices of each tile looked up in its glb (4.), and their walls' openings compared (5.)

var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var settings := get_root().get_node_or_null("Settings")
	if _check("Settings autoload present", settings != null):
		settings.path = Scratch.saves().path_join("settings.json")  # so nothing here saves over the player's own
	_identity()
	_shader()
	_fixtures()
	_tiles()
	await _scene()
	print("facades: %s in %.1fs" % ["PASS" if _failed == 0 else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if _failed == 0 else 1)


func _check(what: String, ok: bool) -> bool:
	print("  %s: %s" % [what, "ok" if ok else "FAIL"])
	_failed += 0 if ok else 1
	return ok


# 1. Through the UVs of a mesh, as the tiles hold them.
func _identity() -> void:
	print("Class and ID")
	var uvs := PackedVector2Array()
	var want := []
	var encoded := true
	for id in ENCODED:
		encoded = encoded and FacadeLayout.uv_of(id, 4) == ENCODED[id]
		for cls in 5:
			want.append([id, cls])
			uvs.append(FacadeLayout.uv_of(id, cls))
	_check("%d IDs to %d encode as building_id.py has them" % [ENCODED.size(), ENCODED.keys().max()], encoded)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array()
	v.resize(uvs.size())
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, a)
	var back: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	var off := range(want.size()).filter(func(i): return want[i] != [FacadeLayout.id_of(back[i]), FacadeLayout.class_of(back[i])])
	_check("%d pairs read back from a mesh, %d of them changed" % [want.size(), off.size()], off.is_empty())
	_check("no UV, (0, 0), reads as a landmark with ID 0", FacadeLayout.class_of(Vector2.ZERO) == FacadeLayout.CLASS_LANDMARK
			and FacadeLayout.id_of(Vector2.ZERO) == 0)


func _shader() -> void:
	print("Shader")
	var names := (load(SHADER) as Shader).get_shader_uniform_list().map(func(u): return u.name)
	_check("%s compiles, with its uniforms %s" % [SHADER.get_file(), names], UNIFORMS.all(func(n): return n in names))


# 3. Numbers worked by hand from the shader's rules: bays count from the world's origin, floors from y = 0.
func _fixtures() -> void:
	print("Layout")
	var punched := Color8(150, 150, 148, 128)
	var south := Vector3(0.0, 0.0, 1.0)
	var w := FacadeLayout.wall(FacadeLayout.CLASS_LANDMARK, 0, punched, Vector3(50.0, 9.0, -200.0), south)
	_check("a landmark is neutral, in 3.2 m bays and 3.4 m floors", w.finish == FacadeLayout.FINISH_NEUTRAL and w.windows
			and not w.arched and w.bay_m == 3.2 and w.floor_m == 3.4)
	_check("  its line starts at %s and runs %s" % [w.origin, w.along], w.origin.is_equal_approx(Vector3(0, 0, -200)) and w.along.is_equal_approx(Vector3.LEFT))
	_at("  bay 0 of floor 0", w.centre(Vector2i(0, 0)), Vector3(-1.6, 1.87, -200.0))
	_at("  bay -16 of floor 2", w.centre(Vector2i(-16, 2)), Vector3(49.6, 8.67, -200.0))
	var some := w.centres(-54.0, -45.0, 4.0, 13.0)  # three openings on each of floors 1 to 3: the next ones are cut
	_check("  on 9 m of it, 4 m to 13 m up, %d whole openings" % some.size(), some.size() == 9
			and some[4].distance_to(Vector3(49.6, 8.67, -200.0)) < 0.002)
	_check("  holds from 0 m up: %s" % str(_holds(w)), _near(_holds(w), [1.02, 2.72, 4.42, 6.12]))
	_check("  4 m off a bay's middle is 0.8 m off the next", w.to_bay(Vector3(49.6 - 4.0, 8.0, -200.0)).is_equal_approx(Vector3(0.8, 0, 0)))
	# A curtain wall facing north-east, its line 100 m from the origin: 1.6 m bays, 4 m floors.
	var ne := Vector3(1.0, 0.0, -1.0).normalized()
	w = FacadeLayout.wall(FacadeLayout.CLASS_CURTAIN, 77, Color8(84, 100, 116, 255), ne * 100.0 + Vector3(1, 0, 1) * 300.0, ne)
	_check("a curtain wall is glass, in 1.6 m bays and 4 m floors", w.finish == FacadeLayout.FINISH_GLASS and w.curtain and w.bay_m == 1.6 and w.floor_m == 4.0)
	_at("  bay 2 of floor 10", w.centre(Vector2i(2, 10)), ne * 100.0 + Vector3(1, 0, 1).normalized() * 4.0 + Vector3.UP * 42.2)
	w = FacadeLayout.wall(FacadeLayout.CLASS_BLANK, 5, Color8(152, 152, 148, 0), Vector3.ZERO, south)
	_check("a blank wall has no openings", not w.windows and w.centres(-100.0, 100.0, 0.0, 100.0).is_empty())
	_check("an unknown class is neutral", FacadeLayout.finish_of(6, 0.1) == FacadeLayout.FINISH_NEUTRAL)
	# Every finish a midrise and a house can have, by the IDs from 1.
	var brick := Color8(142, 86, 68, 128)
	var seen := {}
	for id in range(1, 400):
		for cls in [FacadeLayout.CLASS_MIDRISE, FacadeLayout.CLASS_HOUSE]:
			w = FacadeLayout.wall(cls, id, brick, Vector3.ZERO, south)
			seen[[cls, w.finish, w.bay_m, w.floor_m, w.arched]] = seen.get([cls, w.finish, w.bay_m, w.floor_m, w.arched], 0) + 1
			if FacadeLayout.wall(cls, id, punched, Vector3.ZERO, south).arched:
				seen["grey arches"] = true
	_check("399 midrises and 399 houses in red: %s" % seen, seen.size() == 5
			and seen.has([FacadeLayout.CLASS_MIDRISE, FacadeLayout.FINISH_BRICK, 3.9, 3.4, true])
			and seen.has([FacadeLayout.CLASS_MIDRISE, FacadeLayout.FINISH_PAINTED, 3.2, 3.4, false])
			and seen.has([FacadeLayout.CLASS_MIDRISE, FacadeLayout.FINISH_STONE, 2.55, 3.4, false])
			and seen.has([FacadeLayout.CLASS_HOUSE, FacadeLayout.FINISH_PAINTED, 3.2, 3.4, false])
			and seen.has([FacadeLayout.CLASS_HOUSE, FacadeLayout.FINISH_STONE, 2.55, 3.4, false]))


func _at(what: String, got: Vector3, want: Vector3) -> void:
	_check("%s is centred on %s" % [what, got], got.distance_to(want) < 0.002)


func _holds(w: FacadeLayout.Wall) -> Array:
	var y := 0.0
	var out := []
	for i in 4:
		y = w.hold_over(y + 0.01)
		out.append(y)
	return out


func _near(got: Array, want: Array) -> bool:
	return got.size() == want.size() and range(got.size()).all(func(i): return absf(got[i] - want[i]) < 0.001)


# 4. and 5.
func _tiles() -> void:
	print("Building tiles")
	var t0 := Time.get_ticks_msec()
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://manifest.json"))
	var ids := {}
	var by_class := [0, 0, 0, 0, 0]
	var n := {"vertices": 0, "bytes": 0, "no_uv": 0, "pairs": 0, "sampled": 0, "lost": 0, "class": 0, "wall": 0, "walls": 0, "apart": 0.0,
			"compressed": 0, "unpinned": 0, "spanned": 0, "unspanned": 0, "roofed": 0, "misroofed": 0}
	for tile in manifest.buildings:
		if not FileAccess.get_file_as_string(String(tile.path) + ".import").contains(FORCE_UNCOMPRESSED):
			n.unpinned += 1
		var glb := _glb(tile.path)
		_last_floors(glb, n)
		var root: Node = (load(tile.path) as PackedScene).instantiate()
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			_tile(mi.mesh, glb, ids, by_class, n)
		root.free()
	_check("%d tiles with %d vertices, %d meshes without a class and an ID%s" % [manifest.buildings.size(), n.vertices, n.no_uv,
			"" if n.no_uv == 0 else ": " + REBUILD], n.no_uv == 0 and n.vertices > 0)
	_check("meshes without their glb's count of each UV and colour: %d" % n.pairs, n.pairs == 0)
	_check("%d vertices sampled, %d of them without one in the glb in the same place, with the same UV and colour and a normal that stored_normal() makes theirs"
			% [n.sampled, n.lost], n.sampled > 0 and n.lost == 0)
	_check("tiles whose .import lacks %s, or whose meshes Godot compressed anyway: %d, %d%s" % [FORCE_UNCOMPRESSED, n.unpinned, n.compressed,
			"" if n.unpinned + n.compressed == 0 else ": " + REBUILD], n.unpinned == 0 and n.compressed == 0)
	_check("vertices without a class from 0 to 4 and an ID: %d" % n["class"], n["class"] == 0)
	_check("wall vertices whose class and openings disagree: %d" % n.wall, n.wall == 0)
	_check("tall buildings' wall vertices with a place on their wall (UV2) as exported: %d, and without one between its corners: %d" % [n.spanned, n.unspanned],
			n.spanned > 0 and n.unspanned == 0)
	_check("walls of punched windows, one in %d of each tile's: %d, whose colour doesn't say which is the last floor under their roof: %d%s" % [ROOFS_EVERY,
			n.roofed, n.misroofed, "" if n.misroofed == 0 else ": " + REBUILD], n.roofed > 0 and n.misroofed == 0)
	_check("%d walls' openings from their exported normals, %.1f mm at most from those the imported normals give" % [n.walls, n.apart * 1000.0],
			n.walls > 0 and n.apart < SAME_M)
	print("  %d buildings: %d vertices on blank ones, %d on houses, %d on midrises, %d on curtain walls, %d on named landmarks left in the tiles"
			% [ids.size(), by_class[1], by_class[2], by_class[3], by_class[4], by_class[0]])
	print("  building vertex memory: %.1f MB, %.1f bytes a vertex (%.1fs)" % [n.bytes / 1e6, float(n.bytes) / maxi(n.vertices, 1),
			(Time.get_ticks_msec() - t0) / 1000.0])


func _tile(mesh: Mesh, glb: Dictionary, ids: Dictionary, by_class: Array, n: Dictionary) -> void:
	for k in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(k)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var d := RenderingServer.mesh_get_surface(mesh.get_rid(), k)
		n.vertices += v.size()
		n.bytes += d.vertex_data.size() + d.attribute_data.size()
		if int(d.format) & RenderingServer.ARRAY_FLAG_COMPRESS_ATTRIBUTES != 0:
			n.compressed += 1
		if a[Mesh.ARRAY_TEX_UV] == null or not glb.has("TEXCOORD_0"):
			n.no_uv += 1
			continue
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var nrm: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var spans := PackedVector2Array()
		if glb.has("TEXCOORD_1"):
			spans = a[Mesh.ARRAY_TEX_UV2]
			_spans(spans, nrm, n)
		var rgba := PackedInt32Array()
		rgba.resize(v.size())
		var sampled := {}  # position: the indices of the glb's vertices there
		var every := maxi(v.size() / SAMPLES_PER_TILE, 1)
		var last := Vector2(-1.0, -1.0)
		var cls := 0
		for i in v.size():
			var u := uv[i]
			if u != last:
				last = u
				cls = FacadeLayout.class_of(u)
				var id := FacadeLayout.id_of(u)
				ids[id] = true
				if cls > 4 or id < 1 or u != FacadeLayout.uv_of(id, cls):
					n["class"] += 1
					cls = 0
			by_class[cls] += 1
			rgba[i] = c[i].to_abgr32()
			if absf(nrm[i].y) < WALL_NY and cls != FacadeLayout.CLASS_LANDMARK:  # a named landmark has its own style
				var alpha := c[i].a
				if (cls == FacadeLayout.CLASS_CURTAIN) != (alpha > FacadeLayout.CURTAIN_OVER) \
						or (cls == FacadeLayout.CLASS_BLANK) != (alpha < FacadeLayout.WINDOWS_OVER):
					n.wall += 1
			if i % every == 0:
				sampled[v[i]] = PackedInt32Array()
		n.pairs += 0 if _pairs(uv, rgba) == _pairs(glb.TEXCOORD_0, glb.COLOR_0) else 1
		for i in glb.POSITION.size():
			if sampled.has(glb.POSITION[i]):
				sampled[glb.POSITION[i]].append(i)
		for i in range(0, v.size(), every):
			n.sampled += 1
			var twin := -1
			for j in sampled[v[i]]:
				if glb.TEXCOORD_0[j] == uv[i] and (spans.is_empty() or glb.TEXCOORD_1[j] == spans[i]) and glb.COLOR_0[j] == rgba[i] and nrm[i].is_equal_approx(FacadeLayout.stored_normal(glb.NORMAL[j])):
					twin = j
					break
			if twin < 0:
				n.lost += 1
			elif absf(nrm[i].y) < WALL_NY:
				_opening(v[i], nrm[i], glb.NORMAL[twin], c[i], uv[i], n)


# Whether each wall vertex lies between its wall's two corners, by meshkit.wall_spans()'s numbers: metres from the right-hand one, and
# the wall's width plus 512 times its number. A roof has neither.
func _spans(spans: PackedVector2Array, nrm: PackedVector3Array, n: Dictionary) -> void:
	for i in spans.size():
		if absf(nrm[i].y) < WALL_NY:
			var wide := fmod(spans[i].y, 512.0)
			n.spanned += 1
			n.unspanned += 0 if wide > 0.0 and spans[i].x > -0.02 and spans[i].x < wide + 0.02 else 1
		elif spans[i] != Vector2.ZERO:
			n.unspanned += 1


# Whether the alpha of every ROOFS_EVERY-th punched wall says which is the last floor whose windows its roof leaves whole. A wall is four vertices
# in a row in the glb, one normal, the roof's height the highest of them.
func _last_floors(glb: Dictionary, n: Dictionary) -> void:
	var i := 0
	var walls := 0
	while i < glb.POSITION.size():
		if absf(glb.NORMAL[i].y) >= WALL_NY:
			i += 1
			continue
		var rgba := Color.from_rgba8(glb.COLOR_0[i] & 255, (glb.COLOR_0[i] >> 8) & 255, (glb.COLOR_0[i] >> 16) & 255, (glb.COLOR_0[i] >> 24) & 255)
		var cls := FacadeLayout.class_of(glb.TEXCOORD_0[i]) if glb.has("TEXCOORD_0") else 0
		if (cls == FacadeLayout.CLASS_HOUSE or cls == FacadeLayout.CLASS_MIDRISE) and walls % ROOFS_EVERY == 0:
			var top := maxf(maxf(glb.POSITION[i].y, glb.POSITION[i + 1].y), maxf(glb.POSITION[i + 2].y, glb.POSITION[i + 3].y))
			var wall := FacadeLayout.wall(cls, FacadeLayout.id_of(glb.TEXCOORD_0[i]), rgba, glb.POSITION[i], glb.NORMAL[i])
			n.roofed += 1
			n.misroofed += 0 if FacadeLayout.last_floor_of(rgba) == posmod(FacadeLayout.last_floor(top, wall.lintel_m), FacadeLayout.LAST_FLOORS) else 1
		walls += 1
		i += 4


# How many vertices have each UV and colour. One building's follow each other, so most steps only count on.
func _pairs(uv: PackedVector2Array, rgba: PackedInt32Array) -> Dictionary:
	var out := {}
	var u := Vector2(-1.0, -1.0)
	var c := 0
	var run := 0
	for i in uv.size():
		if uv[i] != u or rgba[i] != c:
			if run > 0:
				out[Vector3i(int(u.x), int(u.y), c)] = out.get(Vector3i(int(u.x), int(u.y), c), 0) + run
			u = uv[i]
			c = rgba[i]
			run = 0
		run += 1
	out[Vector3i(int(u.x), int(u.y), c)] = out.get(Vector3i(int(u.x), int(u.y), c), 0) + run
	return out


# The opening nearest a wall's corner, from its exported normal and from the imported one.
func _opening(p: Vector3, drawn: Vector3, exported: Vector3, rgba: Color, uv: Vector2, n: Dictionary) -> void:
	var cls := FacadeLayout.class_of(uv)
	var id := FacadeLayout.id_of(uv)
	var here := FacadeLayout.wall(cls, id, rgba, p, drawn)
	if not here.windows:
		return
	var site := FacadeLayout.wall(cls, id, rgba, p, FacadeLayout.stored_normal(exported))
	n.walls += 1
	n.apart = maxf(n.apart, site.centre(site.cell(p + site.to_bay(p))).distance_to(here.centre(here.cell(p + here.to_bay(p)))))


# A building tile's attributes as 50_export_engine.py wrote them: {name: packed array}, with the colours as ABGR integers.
func _glb(path: String) -> Dictionary:
	var file := FileAccess.get_file_as_bytes(path)
	var length := file.decode_u32(12)
	var gltf: Dictionary = JSON.parse_string(file.slice(20, 20 + length).get_string_from_utf8())
	var out := {}
	var attributes: Dictionary = gltf.meshes[0].primitives[0].attributes
	for key in attributes:
		var accessor: Dictionary = gltf.accessors[attributes[key]]
		var view: Dictionary = gltf.bufferViews[accessor.bufferView]
		var from := int(28 + length + view.get("byteOffset", 0) + accessor.get("byteOffset", 0))
		out[key] = file.slice(from, from + int(accessor.count) * {"POSITION": 12, "NORMAL": 12, "TEXCOORD_0": 8, "TEXCOORD_1": 8, "COLOR_0": 4}[key])
	out.POSITION = out.POSITION.to_vector3_array()
	out.NORMAL = out.NORMAL.to_vector3_array()
	out.COLOR_0 = out.COLOR_0.to_int32_array()
	for key in ["TEXCOORD_0", "TEXCOORD_1"]:
		if out.has(key):
			out[key] = out[key].to_vector2_array()
	return out


# 6. The scene as the game runs it: seattle.gd has dressed it.
func _scene() -> void:
	print("seattle.tscn")
	change_scene_to_file("res://seattle.tscn")
	for i in 10:
		await process_frame
	var plain := {}
	var off := 0
	for mi: MeshInstance3D in current_scene.get_node("Buildings").find_children("*", "MeshInstance3D", true, false):
		var mat := mi.material_override as ShaderMaterial
		if mat == null or mat.shader.resource_path != SHADER or mat.get_shader_parameter("landmark"):
			off += 1
		plain[mat] = true
	_check("%d building material, %d tiles without it" % [plain.size(), off], plain.size() == 1 and off == 0)
	var landmarks: Array = current_scene.get_node("Landmarks").find_children("*_facade*", "MeshInstance3D", true, false)
	var wrong := landmarks.filter(func(mi: MeshInstance3D) -> bool:
		var mat := mi.material_override as ShaderMaterial
		return mat == null or mat.shader.resource_path != SHADER or plain.has(mat) or mat.get_shader_parameter("landmark") != true \
				or mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV] != null)
	_check("%d landmark facades, %d without the neutral material or with a UV: %s" % [landmarks.size(), wrong.size(), wrong.map(func(mi): return mi.name)],
			landmarks.size() > 0 and wrong.is_empty())
