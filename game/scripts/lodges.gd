extends RefCounted
## The ski areas' plain buildings, dressed (task V18). `r50_export.py` gives each one OpenStreetMap draws a box of one brown,
## as tall as the lidar saw it. dress() reads the boxes back out of `lodges.glb` and draws in their place boarded walls with
## windows and a door (shaders/lodge.gdshader) under eaves, a gable where the plan is a rectangle, and the winter's snow on
## top. The boxes' collision stays as it was built. The two lodges modelled from the lidar keep their walls, and the half-metre
## steps of their roofs' cells go under a smooth load of snow, with a straight eave where the cells left a saw's edge and bare
## roofing where a face is too steep to hold any. dress_windows() glazes their windows.
## dress_lifts() does the same for the box that stands for each lift's terminal: a rounded shell in painted metal and glass.

const SHADER := preload("res://shaders/lodge.gdshader")
const BOX_WALL := Color8(112, 82, 62)      # WALL of pipeline/r50_export.py
const BOX_TERMINAL := Color8(150, 64, 52)  # its TERMINAL
const BOX_ROOF := Color8(236, 241, 248)    # its SNOW
const MODEL_ROOFS: Array[Color] = [Color8(92, 94, 98), Color8(74, 54, 44)]  # `roof` of resort_spec.json's lodge_models
const MODEL_TRIMS: Array[Color] = [Color8(96, 62, 38), Color8(38, 92, 86)]  # and its `trim`
const MODEL_PANE := Color8(38, 46, 54)     # the glass of r50_export.py's modelled_lodge()
const HANGING_M := 2.5                     # a box no taller is a roof on posts, and stays as it is
const FOOT_M := 1.0                        # how far below the lowest ground r50_export.py starts a wall

const EAVE_M := 0.6                        # the roof stands out this far
const DECK_M := 0.24                       # its thickness at the edge
const FASCIA_M := 0.34                     # the board along a modelled lodge's eave, over the pipeline's 0.3 m
const STEEP_DEG := 56.0                    # snow slides off a roof steeper than this
const STEPS_M := 0.42                      # how far a modelled eave's corners may move to lie in a line
const SNOW_M := 0.55                       # on top of it: Stevens Pass and Crystal hold metres on the ground by midwinter
const PITCH := 0.42                        # a gable's rise over its run, about 5 in 12
const RISE_M := 3.0                        # and at most this
const SECTION_M := 1.5                     # the snow's lumps along a ridge
const STAINS: Array[Color] = [Color8(104, 74, 54), Color8(138, 98, 66), Color8(134, 127, 116), Color8(122, 52, 42), Color8(74, 92, 78),
		Color8(92, 104, 116), Color8(88, 84, 82), Color8(120, 86, 60)]
const TRIMS: Array[Color] = [Color8(206, 200, 188), Color8(58, 46, 38), Color8(46, 58, 50)]
## COLOR.a, as the shader reads it.
const SNOW := 0.0
const SHELL := 0.3
const GLASS := 0.5
const TRIM := 0.6
const WALL := 1.0

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _lumps := FastNoiseLite.new()


## Dresses the boxes in `of`, whose other faces wear `plain`. Returns how many buildings it drew.
static func dress(of: MeshInstance3D, plain: Material) -> int:
	return new()._dress(of, plain)


## Dresses the lifts' terminals in `of`, whose other faces wear `plain`. Returns how many it drew.
static func dress_lifts(of: MeshInstance3D, plain: Material) -> int:
	return new()._dress_lifts(of, plain)


## Glazes the windows of `of`, the modelled lodges' details, whose other faces wear `plain`. Returns how many it glazed.
static func dress_windows(of: MeshInstance3D, plain: Material) -> int:
	return new()._dress_windows(of, plain)


func _dress(of: MeshInstance3D, plain: Material) -> int:
	var mesh := of.mesh
	var a := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var colours: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	# Every wall of a box, by its two corners in plan: [from, to, foot, top, its triangles].
	var walls := {}
	for i in range(0, index.size(), 3):
		var p := index[i]
		if absf(norms[p].y) > 0.05 or not _is_box(colours[p]):
			continue
		var at := [verts[p], verts[index[i + 1]], verts[index[i + 2]]]
		var one := Vector2(at[0].x, at[0].z)
		var two := one
		for q: Vector3 in at:
			if Vector2(q.x, q.z).distance_squared_to(one) > two.distance_squared_to(one):
				two = Vector2(q.x, q.z)
		var out := Vector2(norms[p].x, norms[p].z)
		if Vector2(one.y - two.y, two.x - one.x).dot(out) < 0.0:  # so that the walls run round the building one way
			var swap := one
			one = two
			two = swap
		var key := [_corner(one, 0.0), _corner(two, 0.0), roundi(maxf(at[0].y, maxf(at[1].y, at[2].y)) * 10.0)]
		var held: Array = walls.get(key, [one, two, INF, -INF, []])
		for q: Vector3 in at:
			held[2] = minf(held[2], q.y)
			held[3] = maxf(held[3], q.y)
		held[4].append(i)
		walls[key] = held
	var has_model := false
	# Round each building, wall after wall.
	var next := {}
	for key in walls:
		next[_corner(walls[key][0], walls[key][3])] = key
	var drawn := {}  # the roof's corners of every box drawn anew
	var gone := {}   # and its walls' triangles
	var buildings := 0
	while not next.is_empty():
		var start: Vector3i = next.keys()[0]
		var at := start
		var ring := PackedVector2Array()
		var tops := [INF, -INF]
		var tris := []
		while next.has(at):
			var wall: Array = walls[next[at]]
			next.erase(at)
			ring.append(wall[0])
			tris += wall[4]
			tops = [minf(tops[0], wall[2]), wall[3]]
			at = _corner(wall[1], wall[3])
		if at != start or ring.size() < 3 or tops[1] - tops[0] < HANGING_M or _area(ring) >= 0.0:
			continue  # a yard, or not a box: it stays as it was built
		for p in ring:
			drawn[_corner(p, tops[1])] = true
		for i in tris:
			gone[i] = true
		_build(_straight(ring), tops[0], tops[1])
		buildings += 1
	var kept := PackedInt32Array()
	var modelled := PackedInt32Array()
	var boards := {}  # the colour of the eaves' boards by the corners they hang from
	for i in range(0, index.size(), 3):
		var roof := true
		for k in 3:
			var q := verts[index[i + k]]
			roof = roof and drawn.has(_corner(Vector2(q.x, q.z), q.y))
		if roof or gone.has(i):
			continue
		var c := colours[index[i]]
		if _is_box(c, MODEL_TRIMS[0]) or _is_box(c, MODEL_TRIMS[1]):
			if absf(norms[index[i]].y) < 0.1:
				for k in 3:
					boards[_weld(verts[index[i + k]])] = c
			continue  # with the eave's underside
		if _is_box(c, MODEL_ROOFS[0]) or _is_box(c, MODEL_ROOFS[1]):
			has_model = true
		if _is_box(c, BOX_ROOF) or _is_box(c, MODEL_ROOFS[0]) or _is_box(c, MODEL_ROOFS[1]):
			modelled.append_array(index.slice(i, i + 3))
		else:
			kept.append_array(index.slice(i, i + 3))
	if has_model:
		_lay_snow(verts, modelled, boards)
	else:
		kept.append_array(modelled)
	if _v.is_empty():
		return 0
	_put(of, a, kept, plain)
	return buildings


static func _weld(p: Vector3) -> Vector3i:
	return Vector3i((p * 20.0).round())


# Snow over roofs made of cells, each with corners of its own: the corners that meet become one, their heights even out, and
# the whole lies SNOW_M higher but at its edges and where it is too steep for any. Along an eave with a board (`boards`) the
# cells' steps are drawn out into a line, and the snow's lip and the board are drawn anew under it.
func _lay_snow(verts: PackedVector3Array, tris: PackedInt32Array, boards: Dictionary) -> void:
	var one_of := {}
	var points := PackedVector3Array()
	var to := PackedInt32Array()
	var bare := PackedFloat32Array()  # how much of the roof shows at a point, for being too steep for snow
	var faces := PackedVector3Array()
	var roofing := PackedColorArray()
	var board := []
	for i in tris:
		var key := _weld(verts[i])
		if not one_of.has(key):
			one_of[key] = points.size()
			points.append(verts[i])
			bare.append(0.0)
			faces.append(Vector3.ZERO)
			roofing.append(MODEL_ROOFS[0])
			board.append(boards.get(key))
		var at: int = one_of[key]
		to.append(at)
	var sides := {}  # each edge: how many triangles share it, and the third corner of one
	for i in range(0, to.size(), 3):
		var n := (points[to[i + 2]] - points[to[i]]).cross(points[to[i + 1]] - points[to[i]])
		for k in 3:
			var a := to[i + k]
			var b := to[i + (k + 1) % 3]
			faces[a] += n if n.y > 0.0 else -n
			var side := Vector2i(mini(a, b), maxi(a, b))
			var held: Vector2i = sides.get(side, Vector2i.ZERO)
			sides[side] = Vector2i(held.x + 1, to[i + (k + 2) % 3])
	var edge := PackedByteArray()
	edge.resize(points.size())
	# Each lodge's roof is of one stuff, which its eaves' boards tell, from there inward.
	var beside := {}
	for side: Vector2i in sides:
		for pair: Vector2i in [side, Vector2i(side.y, side.x)]:
			if not beside.has(pair.x):
				beside[pair.x] = []
			beside[pair.x].append(pair.y)
	var front := range(points.size()).filter(func(i: int) -> bool: return board[i] != null)
	for i: int in front:
		roofing[i] = MODEL_ROOFS[0 if _is_box(board[i], MODEL_TRIMS[0]) else 1]
	var reached := {}
	while not front.is_empty():
		var ahead := []
		for i: int in front:
			reached[i] = true
		for i: int in front:
			for j: int in beside[i]:
				if not reached.has(j):
					reached[j] = true
					roofing[j] = roofing[i]
					ahead.append(j)
		front = ahead
	var out := PackedVector3Array()  # the way out over the eave, from each corner on it
	out.resize(points.size())
	for side: Vector2i in sides:
		if sides[side].x == 1:
			edge[side.x] = 1
			edge[side.y] = 1
			var way := (points[side.y] - points[side.x]).cross(Vector3.UP)
			way = way if way.dot(points[sides[side].y] - points[side.x]) < 0.0 else -way
			out[side.x] += way
			out[side.y] += way
	var lift := PackedFloat32Array()
	lift.resize(points.size())
	for i in points.size():
		bare[i] = 1.0 - smoothstep(cos(deg_to_rad(STEEP_DEG + 6.0)), cos(deg_to_rad(STEEP_DEG - 6.0)), faces[i].normalized().y)
		lift[i] = SNOW_M * (0.3 if edge[i] else 1.0) * (1.0 - bare[i])
	var built := points.duplicate()
	var corner := _corners(points, sides)
	for round_ in 14:
		var sum := PackedVector3Array()
		var up := PackedVector2Array()
		var count := PackedInt32Array()
		sum.resize(points.size())
		up.resize(points.size())
		count.resize(points.size())
		for side: Vector2i in sides:
			var a := side.x
			var b := side.y
			var rim: bool = sides[side].x == 1
			if rim or not edge[a]:
				sum[a] += points[b]
				up[a] += Vector2(lift[b], bare[b])
				count[a] += 1
			if rim or not edge[b]:
				sum[b] += points[a]
				up[b] += Vector2(lift[a], bare[a])
				count[b] += 1
		for i in points.size():
			var mean := sum[i] / count[i]
			if not edge[i]:
				points[i] = Vector3(lerpf(points[i].x, mean.x, 0.3), lerpf(points[i].y, mean.y, 0.7), lerpf(points[i].z, mean.z, 0.3))
				lift[i] = lerpf(lift[i], up[i].x / count[i], 0.4)
				bare[i] = lerpf(bare[i], up[i].y / count[i], 0.3)
			elif board[i] != null and not corner[i]:
				points[i] = built[i] + (points[i].lerp(mean, 0.5) - built[i]).limit_length(STEPS_M)
	for i in points.size():
		if board[i] != null and edge[i]:
			out[i] = Vector3(out[i].x, 0.0, out[i].z).normalized()
	# The way out turns as slowly as the line does.
	for round_ in 4:
		var sum := out.duplicate()
		for side: Vector2i in sides:
			if sides[side].x == 1:
				sum[side.x] += out[side.y]
				sum[side.y] += out[side.x]
		for i in points.size():
			if edge[i]:
				out[i] = sum[i].normalized()
	for i in points.size():
		if edge[i] and board[i] != null:
			points[i] += out[i] * 0.16  # over the steps that are left in the eave's underside
	var norms := PackedVector3Array()
	norms.resize(points.size())
	var tops := points.duplicate()
	for i in points.size():
		tops[i].y += lift[i] + _lumps.get_noise_2d(points[i].x * 25.0, points[i].z * 25.0) * 0.25 * (1.0 - bare[i]) * (0.3 if edge[i] else 1.0)
	for i in range(0, to.size(), 3):
		var n := (tops[to[i + 2]] - tops[to[i]]).cross(tops[to[i + 1]] - tops[to[i]])
		for k in 3:
			norms[to[i + k]] += n if n.y > 0.0 else -n
	for i in to.size():
		var at := to[i]
		_add(tops[at], _rounded(norms[at], out[at] if edge[at] else Vector3.ZERO), _roofing(roofing[at]), Vector2(bare[at], 0.0), Vector2.ZERO)
	for side: Vector2i in sides:
		if sides[side].x != 1 or board[side.x] == null or board[side.y] == null:
			continue
		var a := side.x
		var b := side.y
		var way := (out[a] + out[b]).normalized()
		if (points[b] - points[a]).cross(Vector3.DOWN).dot(way) > 0.0:  # so that every face below runs round the roof one way
			a = side.y
			b = side.x
		var lip := []
		for i: int in [a, b]:
			var deep := maxf(tops[i].y - points[i].y, 0.02)
			lip.append([tops[i], points[i] + out[i] * minf(deep * 0.5, 0.08) + Vector3.UP * deep * 0.5, points[i]])
		for r in 2:
			var tilt := [0.8, 0.0, -0.5]
			for k: Array in [[0, r], [1, r], [1, r + 1], [0, r], [1, r + 1], [0, r + 1]]:
				var i: int = [a, b][k[0]]
				_add(lip[k[0]][k[1]], (out[i] + Vector3.UP * tilt[k[1]]).normalized(), _roofing(roofing[i]), Vector2(bare[i], 0.0), Vector2.ZERO)
		var wood: Color = board[a]
		wood.a = TRIM
		var foot := Vector3.DOWN * FASCIA_M
		_face(PackedVector3Array([points[a], points[b], points[b] + foot, points[a] + foot]), way, wood)
	# The underside, a hand above the board's foot.
	var reach := []
	for round_ in 4:  # as far in as the walls
		for side: Vector2i in sides:
			if board[side.x] == null and board[side.y] != null:
				reach.append([side.x, board[side.y]])
			elif board[side.y] == null and board[side.x] != null:
				reach.append([side.y, board[side.x]])
		for one: Array in reach:
			board[one[0]] = one[1]
		reach.clear()
	for i in range(0, to.size(), 3):
		if board[to[i]] == null or board[to[i + 1]] == null or board[to[i + 2]] == null:
			continue
		var wood: Color = board[to[i]]
		wood.a = TRIM
		var under := Vector3.DOWN * (FASCIA_M - 0.06)
		_face(PackedVector3Array([points[to[i]] + under, points[to[i + 1]] + under, points[to[i + 2]] + under]), Vector3.DOWN, wood)


# The corners of a roof's outline, which are to stay: where the way along it turns most, seen over eight steps of its cells.
static func _corners(points: PackedVector3Array, sides: Dictionary) -> PackedByteArray:
	const REACH := 4
	var next := {}
	for side: Vector2i in sides:
		if sides[side].x == 1:
			for pair: Vector2i in [side, Vector2i(side.y, side.x)]:
				if not next.has(pair.x):
					next[pair.x] = []
				next[pair.x].append(pair.y)
	var out := PackedByteArray()
	out.resize(points.size())
	var seen := {}
	for start: int in next:
		if seen.has(start) or next[start].size() != 2:
			continue
		var line := PackedInt32Array([start])
		seen[start] = true
		var at: int = next[start][0]
		while at != start and not seen.has(at) and next[at].size() == 2:
			line.append(at)
			seen[at] = true
			at = next[at][1] if next[at][0] == line[-2] else next[at][0]
		if at != start:  # it ends where two outlines touch
			continue
		var n := line.size()
		var turns := PackedFloat32Array()
		for i in n:
			var before := points[line[i]] - points[line[(i - REACH + n * REACH) % n]]
			var after := points[line[(i + REACH) % n]] - points[line[i]]
			turns.append(before.angle_to(after))
		for i in n:
			var most := turns[i] > deg_to_rad(38.0)
			for k in range(-REACH, REACH + 1):
				most = most and turns[i] >= turns[(i + k + n * REACH) % n]
			if most:
				out[line[i]] = 1
	return out


static func _rounded(n: Vector3, out: Vector3) -> Vector3:
	return (n.normalized() + out * 0.5).normalized()


static func _roofing(c: Color) -> Color:
	return Color(c.r, c.g, c.b, SNOW)


# Each window comes as two boxes, a frame and before it a pane 3 cm nearer.
func _dress_windows(of: MeshInstance3D, plain: Material) -> int:
	var a := of.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var colours: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var kept := PackedInt32Array()
	var faces := {true: [], false: []}  # of panes, and of frames
	for i in range(0, index.size(), 3):
		var pane := _is_box(colours[index[i]], MODEL_PANE)
		faces[pane].append(i)
		if not pane:
			kept.append_array(index.slice(i, i + 3))
	var boxes := {}
	for pane: bool in faces:
		var root := {}  # corners of one box lead to one of them
		for i: int in faces[pane]:
			var keys := [_weld(verts[index[i]]), _weld(verts[index[i + 1]]), _weld(verts[index[i + 2]])].map(func(k: Vector3i) -> Vector3i:
				while root.get(k, k) != k:
					k = root[k]
				return k)
			for k: Vector3i in keys:
				root[k] = keys[0]
		var held := {}
		for i: int in faces[pane]:
			for k in 3:
				var at := _weld(verts[index[i + k]])
				var place := at
				while root[place] != place:
					place = root[place]
				if not held.has(place):
					held[place] = {}
				held[place][at] = verts[index[i + k]]
		boxes[pane] = held.values().map(func(corners: Dictionary) -> Array: return corners.values())
	var middles := PackedVector3Array()
	var tints := PackedColorArray()
	for corners: Array in boxes[false]:
		middles.append(corners.reduce(func(sum: Vector3, p: Vector3) -> Vector3: return sum + p, Vector3.ZERO) / corners.size())
	for i in kept:
		tints.append(colours[i])
	var glazed := 0
	for corners: Array in boxes[true]:
		if corners.size() != 8 or middles.is_empty():
			continue
		var middle: Vector3 = corners.reduce(func(sum: Vector3, p: Vector3) -> Vector3: return sum + p, Vector3.ZERO) / 8.0
		var frame := middles[0]
		for m in middles:
			if m.distance_squared_to(middle) < frame.distance_squared_to(middle):
				frame = m
		var way := middle - frame
		way = Vector3(way.x, 0.0, way.z).normalized()
		var right := Vector3.UP.cross(way)
		var half := Vector3.ZERO  # to the right, up and out
		for p: Vector3 in corners:
			var d := p - middle
			half = half.max(Vector3(absf(d.dot(right)), absf(d.y), absf(d.dot(way))))
		var tint := Color8(46, 78, 58) if tints.is_empty() else tints[0]
		for i in range(0, kept.size(), 3):
			if verts[kept[i]].distance_squared_to(frame) < 4.0:
				tint = tints[i]
				break
		tint.a = GLASS
		var at := middle + way * half.z
		var points := PackedVector3Array()
		var uvs := PackedVector2Array()
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			points.append(at + right * half.x * c.x + Vector3.UP * half.y * c.y)
			uvs.append(Vector2(half.x * c.x, half.y * c.y))
		_face(points, way, tint, uvs, Vector2(half.x, half.y))
		glazed += 1
	if glazed:
		_put(of, a, kept, plain)
	return glazed


# The terminals come two to a lift, foot and head, each a box of twelve triangles after the one before.
func _dress_lifts(of: MeshInstance3D, plain: Material) -> int:
	var a := of.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var colours: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var kept := PackedInt32Array()
	var boxes := []
	for i in range(0, index.size(), 3):
		if _is_box(colours[index[i]], BOX_TERMINAL):
			if boxes.is_empty() or boxes[-1].size() == 36:
				boxes.append([])
			for k in 3:
				boxes[-1].append(verts[index[i + k]])
		else:
			kept.append_array(index.slice(i, i + 3))
	if boxes.is_empty() or boxes.size() % 2 or boxes[-1].size() != 36:
		return 0
	var bounds := boxes.map(func(b: Array) -> AABB:
		return b.reduce(func(to: AABB, p: Vector3) -> AABB: return to.expand(p), AABB(b[0], Vector3.ZERO)))
	for i in boxes.size():
		var line: Vector3 = bounds[i ^ 1].get_center() - bounds[i].get_center()
		line = Vector3(line.x, 0.0, line.z).normalized()
		var middle: Vector3 = bounds[i].get_center()
		# The box's own way along the line, and its size that way and across.
		var ahead := line
		for p: Vector3 in boxes[i]:
			for q: Vector3 in boxes[i]:
				var edge := Vector3(q.x - p.x, 0.0, q.z - p.z)
				if absf(edge.length() - 10.0) < 0.3 and edge.normalized().dot(line) > 0.8:
					ahead = edge.normalized()
		_terminal(middle, ahead, Vector3(10.0, bounds[i].size.y, 10.0))
	_put(of, a, kept, plain)
	return boxes.size()


# The mesh with the triangles that were `kept`, in `plain`, and what was drawn anew.
func _put(of: MeshInstance3D, a: Array, kept: PackedInt32Array, plain: Material) -> void:
	var out := ArrayMesh.new()
	if not kept.is_empty():
		a[Mesh.ARRAY_INDEX] = kept
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		out.surface_set_material(0, plain)
	var ours := []
	ours.resize(Mesh.ARRAY_MAX)
	ours[Mesh.ARRAY_VERTEX] = _v
	ours[Mesh.ARRAY_NORMAL] = _n
	ours[Mesh.ARRAY_COLOR] = _c
	ours[Mesh.ARRAY_TEX_UV] = _uv
	ours[Mesh.ARRAY_TEX_UV2] = _uv2
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ours)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	out.surface_set_material(out.get_surface_count() - 1, mat)
	of.mesh = out
	of.material_override = null


static func _is_box(c: Color, of := BOX_WALL) -> bool:
	return absf(c.r - of.r) + absf(c.g - of.g) + absf(c.b - of.b) < 0.02


static func _corner(p: Vector2, y: float) -> Vector3i:
	return Vector3i(roundi(p.x * 10.0), roundi(y * 10.0), roundi(p.y * 10.0))


# Of a ring in plan (x east, y south), under zero when its walls face out of it.
static func _area(ring: PackedVector2Array) -> float:
	var sum := 0.0
	for i in ring.size():
		sum += ring[i].cross(ring[(i + 1) % ring.size()])
	return sum * 0.5


# The ring without the corners that hardly turn.
static func _straight(ring: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in ring.size():
		var before := (ring[i] - ring[i - 1]).normalized()
		var after := (ring[(i + 1) % ring.size()] - ring[i]).normalized()
		if absf(before.cross(after)) > 0.12:
			out.append(ring[i])
	return out if out.size() >= 3 else ring


# ---- one building

func _build(ring: PackedVector2Array, foot: float, top: float) -> void:
	var roll := RandomNumberGenerator.new()
	roll.seed = hash(Vector2i(ring[0] * 10.0))
	var stain: Color = STAINS[roll.randi() % STAINS.size()]
	var trim: Color = TRIMS[roll.randi() % TRIMS.size()]
	stain = stain.darkened(roll.randf() * 0.15)
	stain.a = WALL
	trim.a = TRIM
	# By a hut in the woods the lidar's height is the trees'. None is much taller than it is wide.
	var round_ := 0.0
	for i in ring.size():
		round_ += ring[i].distance_to(ring[(i + 1) % ring.size()])
	top = minf(top, foot + FOOT_M + maxf(4.5, 1.5 + 1.2 * 4.0 * absf(_area(ring)) / round_))
	var square := ring.size() == 4
	for i in ring.size():
		var turn := (ring[i] - ring[i - 1]).normalized().dot((ring[(i + 1) % ring.size()] - ring[i]).normalized())
		square = square and absf(turn) < 0.2
	if square:
		_gabled(ring, foot, top, stain, trim)
	else:
		for i in ring.size():
			_wall(ring[i], ring[(i + 1) % ring.size()], foot, top - DECK_M, stain)
		_flat(ring, top, trim)


# A wall, up to a point over its middle if `peak` is above `top`.
func _wall(from: Vector2, to: Vector2, foot: float, top: float, stain: Color, peak := -INF) -> void:
	var along := from.distance_to(to)
	var n := Vector3(from.y - to.y, 0.0, to.x - from.x) / along
	var points := PackedVector3Array([_at(from, foot), _at(to, foot), _at(to, top), _at(from, top)])
	var uvs := PackedVector2Array([Vector2(0, -FOOT_M), Vector2(along, -FOOT_M), Vector2(along, top - foot - FOOT_M), Vector2(0, top - foot - FOOT_M)])
	if peak > top:
		points.insert(3, _at((from + to) * 0.5, peak))
		uvs.insert(3, Vector2(along * 0.5, peak - foot - FOOT_M))
	_face(points, n, stain, uvs, Vector2(along, top - foot - FOOT_M))


func _gabled(ring: PackedVector2Array, foot: float, top: float, stain: Color, trim: Color) -> void:
	if ring[0].distance_to(ring[1]) < ring[1].distance_to(ring[2]):
		ring = PackedVector2Array([ring[1], ring[2], ring[3], ring[0]])  # the first wall is a long one
	var length := ring[0].distance_to(ring[1])
	var half := ring[1].distance_to(ring[2]) * 0.5
	var rise := minf(half * PITCH, RISE_M)
	# The lidar's height is near the top of what it saw: the roof stands half over it and half under.
	var eave := maxf(top - rise * 0.5, foot + FOOT_M + 2.1)
	var ridge := eave + rise
	_wall(ring[0], ring[1], foot, eave, stain)
	_wall(ring[1], ring[2], foot, eave, stain, ridge)
	_wall(ring[2], ring[3], foot, eave, stain)
	_wall(ring[3], ring[0], foot, eave, stain, ridge)
	# The roof is one outline across the ridge, drawn along it.
	var middle := (ring[0] + ring[1] + ring[2] + ring[3]) * 0.25
	var ways: Array[Vector3] = [_at((ring[1] - ring[0]).normalized(), 0.0), _at((ring[2] - ring[1]).normalized(), 0.0)]
	var centre := _at(middle, 0.0)
	var slope := rise / half
	var out := half + EAVE_M
	var end := length * 0.5 + EAVE_M
	var line := func(across: float, up: float) -> Vector3:
		return centre + ways[1] * across + Vector3.UP * (ridge - slope * absf(across) + up)
	for side: float in [-1.0, 1.0]:
		var n := (ways[1] * side * slope + Vector3.UP).normalized()
		var near: Vector3 = ways[0] * end
		_face(PackedVector3Array([line.call(0.0, 0.0) - near, line.call(0.0, 0.0) + near, line.call(out * side, 0.0) + near, line.call(out * side, 0.0) - near]), -n, trim)
		_face(PackedVector3Array([line.call(out * side, 0.0) - near, line.call(out * side, 0.0) + near, line.call(out * side, DECK_M) + near, line.call(out * side, DECK_M) - near]), ways[1] * side, trim)
		for tip: float in [-1.0, 1.0]:
			near = ways[0] * end * tip
			_face(PackedVector3Array([line.call(0.0, 0.0) + near, line.call(out * side, 0.0) + near, line.call(out * side, DECK_M) + near, line.call(0.0, DECK_M) + near]), ways[0] * tip, trim)
	# The snow: [across, how much of its depth], rounded over the eaves and the ridge.
	var shape := [[-out, 0.0], [-out - 0.07, 0.35], [-out - 0.03, 0.72], [-out + 0.16, 0.95], [-out + 0.45, 1.0], [-half * 0.5, 1.0], [-0.5, 1.0],
			[0.0, 1.0 - slope * 0.35], [0.5, 1.0], [half * 0.5, 1.0], [out - 0.45, 1.0], [out - 0.16, 0.95], [out + 0.03, 0.72], [out + 0.07, 0.35], [out, 0.0]]
	var rows := []
	var stands := [[-end, 0.0], [-end - 0.05, 0.4], [-end, 0.75], [-end + 0.18, 0.95]]
	var parts := maxi(int(end * 2.0 / SECTION_M), 2)
	for i in parts + 1:
		stands.append([lerpf(-end + 0.45, end - 0.45, float(i) / parts), 1.0])
	stands += [[end - 0.18, 0.95], [end, 0.75], [end + 0.05, 0.4], [end, 0.0]]
	for s in stands:
		var row := PackedVector3Array()
		for p in shape:
			var place: Vector3 = line.call(p[0], DECK_M) + ways[0] * s[0]
			row.append(place + Vector3.UP * (minf(p[1], s[1]) * SNOW_M * (1.0 + _lumps.get_noise_2d(place.x * 25.0, place.z * 25.0) * 0.7)))
		rows.append(row)
	_loft(rows, false)


func _flat(ring: PackedVector2Array, top: float, trim: Color) -> void:
	var deck := _grown(ring, EAVE_M)
	for i in deck.size():
		var from := deck[i]
		var to := deck[(i + 1) % deck.size()]
		_face(PackedVector3Array([_at(from, top - DECK_M), _at(to, top - DECK_M), _at(to, top), _at(from, top)]),
				Vector3(from.y - to.y, 0.0, to.x - from.x).normalized(), trim)
	_sheet(deck, top - DECK_M, false, trim)
	var rows := []
	for s in [[0.0, 0.0], [0.06, 0.35], [0.02, 0.72], [-0.16, 0.95], [-0.42, 1.0]]:
		var row := PackedVector3Array()
		for p in _grown(ring, EAVE_M + s[0]):
			row.append(_at(p, top + s[1] * SNOW_M))
		rows.append(row)
	_loft(rows, true)
	_sheet(_grown(ring, EAVE_M - 0.42), top + SNOW_M, true, Color(1, 1, 1, SNOW))


# A lift's terminal: `size` along the line, up and across, over the posts the pipeline stands it on.
func _terminal(middle: Vector3, ahead: Vector3, size: Vector3) -> void:
	var across := ahead.cross(Vector3.UP)
	var half := size * 0.5
	# Its outline across the line, from under one side over the top to the other: [across, up], -1 to 1.
	var outline := PackedVector2Array([Vector2(-0.62, -1.0), Vector2(-0.86, -0.98), Vector2(-0.96, -0.86), Vector2(-1.0, -0.6), Vector2(-1.0, 0.0),
			Vector2(-0.97, 0.45), Vector2(-0.88, 0.76), Vector2(-0.70, 0.93), Vector2(-0.40, 1.0), Vector2(0.0, 1.02)])
	for i in range(outline.size() - 2, -1, -1):
		outline.append(Vector2(-outline[i].x, outline[i].y))
	# Along the line it draws in to a blunt nose at either end: [along, how much of the outline].
	var stands := [[-1.0, 0.60], [-0.985, 0.72], [-0.94, 0.82], [-0.84, 0.91], [-0.66, 0.98], [-0.4, 1.0], [0.0, 1.0],
			[0.4, 1.0], [0.66, 0.98], [0.84, 0.91], [0.94, 0.82], [0.985, 0.72], [1.0, 0.60]]
	var shell := []
	var cap := []
	for s in stands:
		var row := PackedVector3Array()
		var over := PackedVector3Array()
		for i in outline.size():
			var p := outline[i]
			var place := middle + ahead * half.x * float(s[0]) + across * half.z * p.x * lerpf(float(s[1]), 1.0, 0.45) + Vector3.UP * (half.y * p.y * float(s[1]))
			row.append(place)
			if i >= 6 and i <= 12:
				var deep := [0.0, 0.7, 1.0, 1.0, 1.0, 0.7, 0.0][i - 6] as float
				over.append(place + Vector3.UP * (deep * smoothstep(1.0, 0.86, absf(s[0])) * 0.45 - 0.02))
		shell.append(row)
		cap.append(over)
	var paint := Color8(206, 208, 210)
	paint.a = SHELL
	_loft(shell, false, paint, middle.y, half.y)
	_loft(cap, false)
	for tip: float in [-1.0, 1.0]:
		var row: PackedVector3Array = shell[0] if tip < 0.0 else shell[-1]
		_face(row, ahead * tip, paint, _heights(row, middle.y, half.y))
	# Its underside, where the chairs come in.
	for i in shell.size() - 1:
		_face(PackedVector3Array([shell[i][0], shell[i][-1], shell[i + 1][-1], shell[i + 1][0]]), Vector3.DOWN, Color(0.16, 0.17, 0.18, TRIM))


# UVs for a shell: how far up it a point is, -1 to 1.
static func _heights(points: PackedVector3Array, middle: float, half: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(Vector2(0.0, (p.y - middle) / half))
	return out


# ---- faces

static func _at(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


# The ring moved out by `m`, corner for corner.
static func _grown(ring: PackedVector2Array, m: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in ring.size():
		var before := (ring[i] - ring[i - 1]).normalized()
		var after := (ring[(i + 1) % ring.size()] - ring[i]).normalized()
		var n1 := Vector2(-before.y, before.x)
		var n2 := Vector2(-after.y, after.x)
		out.append(ring[i] + (n1 + n2) / maxf(1.0 + n1.dot(n2), 0.4) * m)
	return out


# A flat convex face that looks along `n`.
func _face(points: PackedVector3Array, n: Vector3, colour: Color, uvs := PackedVector2Array(), size := Vector2.ZERO) -> void:
	var turned := (points[1] - points[0]).cross(points[2] - points[0]).dot(n) > 0.0  # front faces are clockwise
	for i in range(1, points.size() - 1):
		for k: int in [0, i + 1, i] if turned else [0, i, i + 1]:
			_add(points[k], n, colour, uvs[k] if uvs else Vector2.ZERO, size)


func _sheet(ring: PackedVector2Array, y: float, up: bool, colour: Color) -> void:
	var tris := Geometry2D.triangulate_polygon(ring)
	for i in range(0, tris.size(), 3):
		_face(PackedVector3Array([_at(ring[tris[i]], y), _at(ring[tris[i + 1]], y), _at(ring[tris[i + 2]], y)]), Vector3.UP if up else Vector3.DOWN, colour)


# A smooth surface over rows of points: snow, or `colour`, with UVs of how far along it is and how far up from `middle`.
# `closed` rows run round.
func _loft(rows: Array, closed: bool, colour := Color(1, 1, 1, SNOW), middle := 0.0, half := 0.0) -> void:
	var across: int = rows[0].size()
	var norms := []
	for r in rows.size():
		var row := PackedVector3Array()
		for i in across:
			var left: Vector3 = rows[r][(i - 1 + across) % across if closed else maxi(i - 1, 0)]
			var right: Vector3 = rows[r][(i + 1) % across if closed else mini(i + 1, across - 1)]
			var n: Vector3 = (right - left).cross(rows[mini(r + 1, rows.size() - 1)][i] - rows[maxi(r - 1, 0)][i])
			row.append(n)
		norms.append(row)
	# One way round for all of it: the snow's middle looks up.
	var sum := Vector3.ZERO
	for row in norms:
		for n: Vector3 in row:
			sum += n
	var flip := -1.0 if sum.y < 0.0 else 1.0
	for r in rows.size() - 1:
		for i in across if closed else across - 1:
			var j := (i + 1) % across
			var corners := [[r, i], [r, j], [r + 1, j], [r + 1, i]]
			for k: int in [0, 1, 2, 0, 2, 3] if flip < 0.0 else [0, 2, 1, 0, 3, 2]:
				var n: Vector3 = norms[corners[k][0]][corners[k][1]] * flip
				var p: Vector3 = rows[corners[k][0]][corners[k][1]]
				var uv := Vector2(rows[0][0].distance_to(rows[corners[k][0]][0]), (p.y - middle) / half) if half > 0.0 else Vector2.ZERO
				_add(p, n.normalized() if n.length_squared() > 1e-10 else Vector3.UP, colour, uv, Vector2.ZERO)


func _add(p: Vector3, n: Vector3, colour: Color, uv: Vector2, uv2: Vector2) -> void:
	_v.append(p)
	_n.append(n)
	_c.append(colour)
	_uv.append(uv)
	_uv2.append(uv2)
