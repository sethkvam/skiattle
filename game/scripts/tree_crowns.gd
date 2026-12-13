extends RefCounted
## The winter crowns `winter_trees.gd` draws near the camera (task V13): three snow-laden conifers and three snow-dusted
## bare broadleaves, each as a detailed crown and as a middle crown for further off.
##
## The detailed crowns are the V3 study's (`v3/forest.gd`), from the same seeds and the same draws, so each comes out
## triangle for triangle as it did there. The middle crown walks the same tree and leaves the twigs out: its trunk and boughs
## lie where the detailed crown's do, so the swap between them moves nothing and it can cast the detailed crown's shadow.
##
## Every mesh is in `pipeline/treekit.py`'s unit space, 1 m tall with a 1 m crown radius, so a lidar tree's own transform
## gives it its height, crown width and yaw. `arrays()` touches nothing but its own data and runs on a worker thread.

enum Kind { CONIFER, BROADLEAF }
enum Level { DETAILED, MIDDLE }

## Shapes of each kind.
const VARIANTS := 3
## Colours in sRGB, as the V3 study has them.
const BARK := Color("503936")
const FIR := Color("18413a")
const SNOW := Color("e2efff")
## The crowns are built in a frame 4 m tall and written at this scale.
const TO_UNIT := Vector3(1.0, 0.25, 1.0)
## How much wider the middle conifer's boughs are than the detailed one's, for the twigs they stand in for.
const MIDDLE_BOUGH := 1.5
## Share of snow in the green of the middle conifer's boughs, for the snow on those twigs.
const MIDDLE_SNOW := 0.5
## How much thicker the middle broadleaf's limbs are.
const MIDDLE_LIMB := 1.3

var _rng := RandomNumberGenerator.new()
var _st := SurfaceTool.new()
var _middle := false


## The mesh arrays (`ArrayMesh.add_surface_from_arrays()`) of one crown.
func arrays(kind: Kind, variant: int, level: Level) -> Array:
	_rng.seed = 173 + variant + (3 if kind == Kind.CONIFER else 0)
	_middle = level == Level.MIDDLE
	_st.clear()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if kind == Kind.CONIFER:
		_conifer()
	else:
		_broadleaf()
	_st.generate_normals()
	_st.index()
	return _st.commit_to_arrays()


# One tapered limb from `a` to `b`. With `cap`, the sides that face up are snow. A middle crown's limb of three sides is turned
# so that one of them faces straight up.
func _limb(a: Vector3, b: Vector3, radius: float, tip: float, paint: Color, cap := false, sides := 5) -> void:
	var axis := (b - a).normalized()
	var side := axis.cross(Vector3.UP if absf(axis.y) < 0.999 else Vector3.RIGHT).normalized()
	var top := side.cross(axis)
	var turn := -PI / 6.0 if _middle and sides == 3 else 0.0
	for i in sides:
		var u := side.rotated(axis, turn + TAU * i / sides)
		var v := side.rotated(axis, turn + TAU * (i + 1) / sides)
		_st.set_color(SNOW if cap and (u + v).dot(top) > 0.4 else paint)
		var x := (a + u * radius) * TO_UNIT
		var y := (b + u * tip) * TO_UNIT
		var z := (a + v * radius) * TO_UNIT
		for vertex: Vector3 in ([x, y, z] if tip == 0.0 else [x, y, z, z, y, (b + v * tip) * TO_UNIT]):
			_st.add_vertex(vertex)


# A trunk and 12 tiers of drooping boughs, each with six twigs. The middle crown draws the twigs' random numbers and not the
# twigs, so its boughs come out where the detailed crown's are.
func _conifer() -> void:
	_limb(Vector3.ZERO, Vector3.UP * 0.9, 0.072, 0.048, BARK, false, 4 if _middle else 9)
	_limb(Vector3.UP * 0.9, Vector3.UP * 4.0, 0.048, 0.002, BARK, false, 3 if _middle else 5)
	for tier in 12:
		var t := tier / 12.0
		var phase := _rng.randf_range(0, TAU)
		@warning_ignore("integer_division")
		var n := 8 - tier / 3
		for j in n:
			var d := Vector3.RIGHT.rotated(Vector3.UP, phase + TAU * j / n + _rng.randf_range(-0.16, 0.16))
			var reach := (1.0 - t * 0.86) * _rng.randf_range(0.74, 1.0)
			var base := Vector3.UP * (0.98 + 3 * t + _rng.randf_range(-0.08, 0.08))
			var end := base + (d - Vector3.UP * _rng.randf_range(0.24, 0.48)) * reach
			var green := FIR.lightened(_rng.randf_range(0, 0.09))
			if _middle:
				_limb(base, end, reach * 0.19 * MIDDLE_BOUGH, 0.014 * MIDDLE_BOUGH, green.lerp(SNOW, MIDDLE_SNOW), true, 3)
			else:
				_limb(base, end, reach * 0.19, 0.014, green, true, 6)
			for k in 6:
				var root := base.lerp(end, 0.12 + 0.12 * k)
				var twig := d.rotated(Vector3.UP, 0.82 if k % 2 else -0.82) - Vector3.UP * _rng.randf_range(0.24, 0.8)
				var length := reach * (0.46 - k * 0.047)
				if not _middle:
					_limb(root, root + twig * length, length * 0.34, 0.004, green, k % 3 != 0, 6)


# A trunk, eight forks, 24 branches and 96 tips. The detailed crown gives each tip a twig; the middle one's tips are points.
func _broadleaf() -> void:
	var wide := MIDDLE_LIMB if _middle else 1.0
	var sides := 3 if _middle else 5
	_limb(Vector3.ZERO, Vector3.UP * 1.56, 0.057, 0.035, BARK, false, 4 if _middle else 9)
	for i in 8:
		var d := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
		var root := Vector3.UP * _rng.randf_range(1.12, 1.54)
		var fork := root + d * _rng.randf_range(0.2, 0.46) + Vector3.UP * _rng.randf_range(0.58, 1.0)
		_limb(root, fork, 0.032 * wide, 0.019 * wide, BARK, true, sides)
		for j in 3:
			var branch := d.rotated(Vector3.UP, j - 1.0)
			var joint := fork + branch * 0.28 + Vector3.UP * _rng.randf_range(0.35, 0.78)
			_limb(fork, joint, 0.019 * wide, 0.009 * wide, BARK, true, sides)
			for k in 4:
				var tip := joint + branch.rotated(Vector3.UP, k - 1.5) * 0.27 + Vector3.UP * _rng.randf_range(0.25, 0.81)
				if _middle:
					_limb(joint, tip, 0.01 * wide, 0.0, BARK, false, 3)
				else:
					_limb(joint, tip, 0.01, 0.001, BARK, false, 4)
					_limb(joint.lerp(tip, 0.52), tip - d * 0.2, 0.005, 0.001, BARK, false, 3)
