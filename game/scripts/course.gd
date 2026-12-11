extends RefCounted
## Course polyline on the riding surface built from a Path3D node, providing horizontal arc-length
## lookups for the ride manager, autopilot, and tests: progress along the line, points ahead, travel
## direction, and upcoming water skim stretches. All lengths are measured in horizontal metres.
##
## This class is also the single source of truth for shared course-line conventions: how high course
## vertices sit above the snow, spawn height above the snow, finish tolerance, run time limits, and
## out-of-bounds vertical drop threshold.

## Vertical height in metres that exported course vertices sit above the snow surface.
## Build pipelines match this constant (verified by tools/check_copies.py), and snow_at() subtracts
## it to recover the snow elevation.
const LINE_OVER_M := 1.0
## Height in metres above the snow where a rider is placed on start or respawn.
## Keeps initial air time too brief to trigger trick scoring.
const START_OVER_M := 0.15
## Distance in metres before the end of the polyline that counts as crossing the finish.
const FINISH_M := 3.0
## Vertical drop in metres below the course's lowest point (or below ground in free-ride and survival
## modes) that is treated as falling off the map.
const OFF_MAP_M := 30.0

## Display title of the course.
var name := ""
## Course category metadata (for example, "run", "event", or "secret").
var kind := ""
## Trail difficulty rating for ski-area runs ("green", "blue", "black", or "double").
var rating := ""
## World-space polyline vertices in travel order.
var points := PackedVector3Array()
## Cumulative horizontal arc length in metres at each vertex in `points`.
var s := PackedFloat32Array()
## Total horizontal length of the course in metres.
var length := 0.0
## Water-skimming stretches as `[start_s, end_s]` pairs in horizontal metres.
var skim: Array = []
## Slalom gate positions as horizontal arc lengths in race order.
var gates: Array = []


## Builds a Course instance from a scene Path3D node and its metadata.
static func from_path(p: Path3D):
	var c = load("res://scripts/course.gd").new()
	c.name = String(p.get_meta("title", p.name))
	c.kind = String(p.get_meta("kind", ""))
	c.rating = String(p.get_meta("rating", ""))
	c.skim = p.get_meta("skim_m", [])
	c.gates = p.get_meta("gates_m", [])
	for i in p.curve.point_count:
		c.points.append(p.global_transform * p.curve.get_point_position(i))
	c._measure()
	return c


func _measure() -> void:
	s.resize(points.size())
	var acc := 0.0
	s[0] = 0.0
	for i in range(1, points.size()):
		acc += _flat(points[i] - points[i - 1]).length()
		s[i] = acc
	length = acc


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


# Returns segment index `i` such that segment `[i, i + 1]` contains arc length `t`.
func _segment(t: float) -> int:
	var lo := 0
	var hi := points.size() - 2
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		if s[mid] <= t:
			lo = mid
		else:
			hi = mid - 1
	return lo


## Returns the world-space point on the course polyline at arc length `t`, clamped to `[0, length]`.
func point_at(t: float) -> Vector3:
	t = clampf(t, 0.0, length)
	var i := _segment(t)
	var seg := s[i + 1] - s[i]
	return points[i].lerp(points[i + 1], 0.0 if seg <= 0.0 else (t - s[i]) / seg)


## Returns the estimated snow-surface point at arc length `t` (LINE_OVER_M below the polyline).
func snow_at(t: float) -> Vector3:
	return point_at(t) + Vector3.DOWN * LINE_OVER_M


## Returns the rider spawn position at arc length `t` (START_OVER_M above the snow surface).
func start_at(t: float) -> Vector3:
	return point_at(t) + Vector3.DOWN * (LINE_OVER_M - START_OVER_M)


## Returns true when arc length `t` has reached the finish threshold (within FINISH_M of the end).
func finished(t: float) -> bool:
	return t >= length - FINISH_M


## Returns the maximum allowed run duration in seconds (0.5 s per metre plus 120 s).
## Used by automated run checks, race rival timeouts, and full-course tests.
func time_limit() -> float:
	return length / 2.0 + 120.0


## Returns the horizontal unit travel direction at arc length `t`, sampled across a 4 m chord.
func direction_at(t: float) -> Vector3:
	var d := _flat(point_at(t + 2.0) - point_at(t - 2.0))
	return d.normalized() if d.length() > 1e-3 else Vector3.FORWARD


## Projects `pos` onto the nearest horizontal point along the course.
## When `hint >= 0`, restricts the search to segments within `window` metres of `hint` so switchbacks
## and overlapping lines are tracked in order. Returns `{s, offset, dist, point}` where `offset` is
## signed metres to the right of the travel direction and `dist` is horizontal distance in metres.
func locate(pos: Vector3, hint := -1.0, window := 60.0) -> Dictionary:
	var i0 := 0
	var i1 := points.size() - 2
	if hint >= 0.0:
		i0 = _segment(maxf(hint - window, 0.0))
		i1 = mini(_segment(minf(hint + window, length)) + 1, points.size() - 2)
	var p := _flat(pos)
	var best := INF
	var out := {}
	for i in range(i0, i1 + 1):
		var a := _flat(points[i])
		var ab := _flat(points[i + 1]) - a
		var l2 := ab.length_squared()
		var f := 0.0 if l2 == 0.0 else clampf((p - a).dot(ab) / l2, 0.0, 1.0)
		var q := a + ab * f
		var d2 := p.distance_squared_to(q)
		if d2 < best:
			best = d2
			var right := (ab.normalized() if l2 > 0.0 else Vector3.FORWARD).cross(Vector3.UP)
			out = {"s": s[i] + (s[i + 1] - s[i]) * f, "offset": (p - q).dot(right), "dist": sqrt(d2),
					"point": points[i].lerp(points[i + 1], f)}
	return out


## Returns horizontal metres from arc length `t` to the next water-skimming stretch starting within
## `ahead` metres (0.0 if already inside one), or INF if none is within range.
func water_ahead(t: float, ahead: float) -> float:
	for w in skim:
		if w[1] >= t and w[0] - t <= ahead:
			return maxf(w[0] - t, 0.0)
	return INF
