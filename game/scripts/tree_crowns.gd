extends RefCounted
## The winter crowns `winter_trees.gd` draws near the camera (tasks V13, V19): three snow-laden firs and three bare
## broadleaves, each as a detailed crown and as a middle crown for further off.
##
## A fir is a trunk with boughs round it, each a card of scanned needles (`assets/textures/tree_sprays.webp`,
## pipeline/60_sprays.py) that bends down under its snow and folds along its stem like a roof, with a second card hanging
## from it so that it has a side. A broadleaf is a trunk, forks and branches of real thickness that end in cards of twigs.
## The middle crown lays the same boughs with fewer cards and fewer bends, so the swap between them moves nothing and it can
## cast the detailed crown's shadow.
##
## Every mesh is in `pipeline/treekit.py`'s unit space, 1 m tall with a 1 m crown radius, so a lidar tree's own transform
## gives it its height, crown width and yaw. `arrays()` touches nothing but its own data and runs on a worker thread.
##
## What a vertex carries for `shaders/tree_crown.gdshader`: UV its place in the sprays, or on the bark in turns round the limb
## and metres along it; COLOR r how open to the sky it is, g how much snow a bough holds or, on twigs, which cards a small tree
## goes without (those over the share it keeps), b how far it sways, a 1 on bark and 0 on a spray; and a tangent for the
## sprays' normals.

enum Kind { CONIFER, BROADLEAF }
enum Level { DETAILED, MIDDLE }

## Shapes of each kind.
const VARIANTS := 3
## The crowns are built in a frame 4 m tall and written at this scale.
const TO_UNIT := Vector3(1.0, 0.25, 1.0)
## Boughs of a fir at each level.
const BOUGHS := [104, 64]
## Cells of the sprays' picture: 4 across, firs in the top row and twigs in the bottom one. A cell is half as wide as it is
## tall, and the twigs' are drawn squeezed by 60_sprays.py's BARE_WIDE.
const CELLS := 4
const BARE_WIDE := 1.6
## The angle a turn of a golden spiral makes, which spaces the boughs round the trunk without a pattern.
const GOLDEN := 2.39996

var _rng := RandomNumberGenerator.new()
var _middle := false
var _at := PackedVector3Array()
var _normals := PackedVector3Array()
var _tangents := PackedFloat32Array()
var _uvs := PackedVector2Array()
var _paint := PackedColorArray()
var _index := PackedInt32Array()


## Which of its kind's shapes the tree that stands at `foot` has: the sum of `tree_crown()` in
## `shaders/tree_look.gdshaderinc`, in 32 bits, on the foot's place in eighths of a metre.
static func crown_of(foot: Vector3) -> int:
	var h := (((floori(foot.x * 8.0) & 0xffffffff) * 1597334677) ^ ((floori(foot.z * 8.0) & 0xffffffff) * 3812015801)) & 0xffffffff
	h = ((h ^ (h >> 16)) * 2246822519) & 0xffffffff
	return (h ^ (h >> 13)) % VARIANTS


## The mesh arrays (`ArrayMesh.add_surface_from_arrays()`) of one crown.
func arrays(kind: Kind, variant: int, level: Level) -> Array:
	_rng.seed = 173 + variant + (3 if kind == Kind.CONIFER else 0)
	_middle = level == Level.MIDDLE
	# New arrays, since the ones handed out last time are the caller's.
	_at = PackedVector3Array()
	_normals = PackedVector3Array()
	_tangents = PackedFloat32Array()
	_uvs = PackedVector2Array()
	_paint = PackedColorArray()
	_index = PackedInt32Array()
	if kind == Kind.CONIFER:
		_conifer()
	else:
		_broadleaf()
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = _at
	out[Mesh.ARRAY_NORMAL] = _normals
	out[Mesh.ARRAY_TANGENT] = _tangents
	out[Mesh.ARRAY_TEX_UV] = _uvs
	out[Mesh.ARRAY_COLOR] = _paint
	out[Mesh.ARRAY_INDEX] = _index
	return out


func _vertex(at: Vector3, normal: Vector3, tangent: Vector3, uv: Vector2, paint: Color) -> void:
	# The outer third of a crown is drawn in as far as it takes to stay inside the unit circle, and the lowest boughs rest
	# on the snow.
	var out := Vector2(at.x, at.z).length()
	if out > 0.7:
		var to := (0.7 + 0.3 * (1.0 - exp((0.7 - out) / 0.3))) / out
		at = Vector3(at.x * to, at.y, at.z * to)
	at.y = clampf(at.y, 0.0, 4.0)
	_at.append(at * TO_UNIT)
	_normals.append((normal / TO_UNIT).normalized())
	var t := ((tangent - normal * tangent.dot(normal) / normal.length_squared()) * TO_UNIT).normalized()
	_tangents.append_array([t.x, t.y, t.z, 1.0])
	_uvs.append(uv)
	_paint.append(paint)


# Joins two rows of `wide` vertices, the first starting at `a` and the second at `b`, facing the side their normals do.
func _join(a: int, b: int, wide: int) -> void:
	for i in wide - 1:
		_index.append_array([a + i, b + i, a + i + 1, a + i + 1, b + i, b + i + 1])


# One tapered limb of bark through `points`, each with its radius. `open` is how much sky it sees at its foot and its head.
func _limb(points: Array[Vector3], radii: PackedFloat32Array, sides: int, open := Vector2(0.6, 0.9), sway := Vector2.ZERO) -> void:
	var along := 0.0
	var before := -1
	for p in points.size():
		var axis := (points[mini(p + 1, points.size() - 1)] - points[maxi(p - 1, 0)]).normalized()
		var side := axis.cross(Vector3.UP if absf(axis.y) < 0.95 else Vector3.RIGHT).normalized()
		var first := _at.size()
		if p > 0:
			along += points[p].distance_to(points[p - 1])
		var t := p / float(points.size() - 1)
		for i in sides + 1:
			var out := side.rotated(axis, -TAU * i / sides)
			_vertex(points[p] + out * radii[p], out, axis.cross(out), Vector2(i / float(sides), along),
					Color(lerpf(open.x, open.y, t), 1.0, lerpf(sway.x, sway.y, t), 1.0))
		if before >= 0:
			_join(before, first, sides + 1)
		before = first


# A card of one spray along a bent stem: `stem` its points from foot to tip, `level` the way across it to its right, `wide`
# its half width, and `fold` how far its two halves drop from the stem, as a share of their width.
func _spray(cell: Vector2i, stem: Array[Vector3], level: Vector3, wide: float, fold: float, open: Vector2, snow: float, sway: float,
		lean: Vector3) -> void:
	var before := -1
	var across := 3 if fold > 0.0 else 2
	for p in stem.size():
		var t := p / float(stem.size() - 1)
		var axis := (stem[mini(p + 1, stem.size() - 1)] - stem[maxi(p - 1, 0)]).normalized()
		var up := level.cross(axis).normalized()
		var first := _at.size()
		for i in across:
			var u := i / float(across - 1)
			var off := (u - 0.5) * 2.0
			var at := stem[p] + level * off * wide - up * absf(off) * fold * wide
			var facing := (up + level * off * fold * 0.6).normalized() + lean
			_vertex(at, facing, level, Vector2((cell.x + 0.02 + u * 0.96) / CELLS, (cell.y + 0.995 - t * 0.99) / 2.0),
					Color(lerpf(open.x, open.y, maxf(t, absf(off) * 0.5)), snow, sway * t, 0.0))
		if before >= 0:
			_join(before, first, across)
		before = first


# A trunk, and boughs up it on a golden spiral: the lowest long and hanging, the highest short and rising, each bent under
# its snow and turned up again at the tip, as a Douglas fir's are.
func _conifer() -> void:
	var lean := Vector3(_rng.randf_range(-0.03, 0.03), 0.0, _rng.randf_range(-0.03, 0.03))
	var bole := func(y: float) -> Vector3: return Vector3.UP * y + lean * y * y * 0.25
	var points: Array[Vector3] = []
	var radii := PackedFloat32Array()
	for y: float in ([0.0, 1.2, 3.9] if _middle else [0.0, 0.18, 1.2, 2.6, 3.92]):
		points.append(bole.call(y))
		radii.append(lerpf(0.060, 0.004, pow(y / 3.92, 0.8)) + (0.022 if y == 0.0 else 0.0))
	_limb(points, radii, 5 if _middle else 9, Vector2(0.75, 0.5))
	var many: int = BOUGHS[0]
	var skip := many / float(BOUGHS[1])
	var bare := _rng.randf_range(0.05, 0.12)  # the share of the trunk below the first bough
	for i in many:
		var t := pow(i / float(many - 1), 0.88)
		var turn := i * GOLDEN + _rng.randf_range(-0.35, 0.35)
		var reach := (0.05 + 1.12 * pow(1.0 - t, 0.80)) * _rng.randf_range(0.70, 1.0) * (0.86 + 0.14 * sin(turn * 2.0 + _rng.randf()))
		if i < 6:
			reach *= _rng.randf_range(0.55, 0.9)  # shaded out
		var rise := lerpf(-0.16, 0.62, pow(t, 1.3)) + _rng.randf_range(-0.10, 0.10)
		var sag := lerpf(0.34, 0.08, t) * _rng.randf_range(0.7, 1.3)
		var cell := Vector2i(_rng.randi_range(0, 3), 0)
		var snow := _rng.randf_range(0.70, 1.15)
		var fold := _rng.randf_range(0.35, 0.62)
		if _middle and floorf(i / skip) == floorf((i - 1) / skip) and i > 0:
			continue  # a bough the middle crown leaves out, after its random numbers are drawn
		var d := Vector3(cos(turn), 0.0, sin(turn))
		var root: Vector3 = bole.call(lerpf(bare, 0.975, t) * 4.0)
		var stem: Array[Vector3] = []
		var bends := 2 if _middle else 4
		for k in bends + 1:
			var s := k / float(bends)
			stem.append(root + (d * s + Vector3.UP * (rise * s - sag * sin(s * PI * 0.80) * s)) * reach)
		var wide := reach * 0.27 * (1.35 if _middle else 1.0) + 0.02
		var level := d.cross(Vector3.UP)
		var open := Vector2(lerpf(0.18, 0.55, t), 1.0)
		_spray(cell, stem, level, wide, fold, open, snow, reach * 0.8, d * 0.35)
		# What hangs from it, seen from the side.
		var hung: Array[Vector3] = [stem[0].lerp(stem[1], 0.3) - Vector3.UP * reach * 0.05]
		if not _middle:
			hung.append(stem[2] - Vector3.UP * reach * 0.07)
		hung.append(stem[-1] - Vector3.UP * reach * 0.03)
		_spray(Vector2i((cell.x + 2) % 4, 0), hung, Vector3.UP.slide(d).normalized() * -1.0, wide * 0.62, 0.0, open * 0.8, snow * 0.55,
				reach * 0.8, Vector3.UP * 0.9 + d * 0.5)
	# The leader.
	var top: Vector3 = bole.call(3.62)
	for side in [Vector3.RIGHT, Vector3.BACK]:
		_spray(Vector2i(1, 0), [top, top + Vector3.UP * 0.42] as Array[Vector3], side, 0.075, 0.0, Vector2(0.8, 1.0), 0.6, 0.1, Vector3.UP)


# A trunk that forks, forks that branch, and cards of twigs along every branch, all reaching for the light. The forks nearest
# the middle go up highest and the outer ones lean out, so the crown is a dome from near the ground up.
func _broadleaf() -> void:
	var sides := 4 if _middle else 7
	var fork_at := _rng.randf_range(0.70, 0.95)
	var bow := Vector3(_rng.randf_range(-0.05, 0.05), 0.0, _rng.randf_range(-0.05, 0.05))
	var trunk: Array[Vector3] = [Vector3.ZERO, Vector3.UP * 0.10, Vector3.UP * fork_at * 0.6 + bow, Vector3.UP * fork_at]
	_limb(trunk, PackedFloat32Array([0.082, 0.058, 0.049, 0.044]), sides + 1, Vector2(0.8, 0.8))
	var forks := 7
	for i in forks:
		var turn := i * GOLDEN + _rng.randf_range(-0.3, 0.3)
		var d := Vector3(cos(turn), 0.0, sin(turn))
		var spread := [0.10, 0.34, 0.42, 0.50, 0.56, 0.62, 0.66][i] * _rng.randf_range(0.9, 1.1) as float
		var tall := sqrt(1.0 - spread * spread)  # how far up the dome this fork can go
		var root := Vector3.UP * (fork_at - _rng.randf_range(0.0, 0.25))
		var knee := root + d * spread * 0.55 + Vector3.UP * _rng.randf_range(0.55, 0.75) * tall
		var fork := knee + d * spread * 0.42 + Vector3.UP * _rng.randf_range(0.65, 0.95) * tall
		_limb([root, knee, fork] as Array[Vector3], PackedFloat32Array([0.036, 0.026, 0.016]), maxi(sides - 2, 3), Vector2(0.8, 0.9),
				Vector2(0.0, 0.1))
		for j in 5:
			var out := d.rotated(Vector3.UP, (j - 2.0) * 0.8 + _rng.randf_range(-0.25, 0.25))
			var from := root.lerp(knee, 0.75) if j == 0 else knee.lerp(fork, [0.0, 0.35, 1.0, 1.0, 0.7][j])
			var lift := tall * (0.6 if j < 2 else 1.0)
			var elbow := from + out * _rng.randf_range(0.11, 0.18) + Vector3.UP * _rng.randf_range(0.16, 0.30) * lift
			var tip := elbow + out * _rng.randf_range(0.10, 0.17) + Vector3.UP * _rng.randf_range(0.24, 0.46) * lift
			_limb([from, elbow, tip] as Array[Vector3], PackedFloat32Array([0.014, 0.009, 0.004]), 3 if _middle else 5, Vector2(0.9, 1.0),
					Vector2(0.1, 0.3))
			for k in 4:
				var cell := Vector2i(_rng.randi_range(0, 3), 1)
				var way := (out.rotated(Vector3.UP, (k - 1.5) * 0.75 + _rng.randf_range(-0.2, 0.2)) * _rng.randf_range(0.3, 0.85)
						+ Vector3.UP * _rng.randf_range(0.55, 1.0) * lift).normalized()
				var long_ := _rng.randf_range(0.66, 0.98)
				var order := _rng.randf()
				var foot := from.lerp(tip, [0.25, 0.5, 0.75, 0.9][k])
				var turned := way.cross(Vector3.UP).normalized().rotated(way, _rng.randf_range(-1.2, 1.2))
				if _middle and k == 1:
					continue
				var stem: Array[Vector3] = [foot, foot + way * long_ + Vector3.UP * 0.06]
				if not _middle:
					stem.insert(1, foot + way * long_ * 0.5 + Vector3.UP * 0.015)
				_spray(cell, stem, turned, long_ * 0.25 * BARE_WIDE, 0.0, Vector2(0.9, 1.0), order, 0.5, Vector3.UP * 0.6 + out * 0.4)
