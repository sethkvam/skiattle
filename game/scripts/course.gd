extends RefCounted
## A course as a polyline on the riding surface (a Path3D under Courses, from the manifest), with
## the arc-length lookups the ride and the autopilot need: progress along it, a point some metres
## ahead, the direction of travel and the water coming up. Lengths are horizontal metres.
##
## It is also the one home of what every ride and test reads off a line (task I10): how far over the snow its points sit,
## where a ride puts the rider on it, where it finishes, how long a run of it may take and how far under it is off the map.

## m a course's points sit over the snow. The pipeline lays every line so (pipeline/51_runs.py, r40_runs.py,
## r41_banked_slalom.py, each with a copy that tools/check_copies.py holds to this one), and what reads the snow under a
## line takes it off (snow_at()).
const LINE_OVER_M := 1.0
## m over the snow a ride puts the rider at a start or a put-back (start_at()): 0.15 m of air, too short for a trick
## (rider.gd's _gate_tricks()).
const START_OVER_M := 0.15
## m short of its end that a course is finished (finished()).
const FINISH_M := 3.0
## m under a line's lowest point that is off the map; with no line under the rider (a free-ride, a survival), m under the
## ground.
const OFF_MAP_M := 30.0

var name := ""
var kind := ""
var rating := ""   # a ski area's run: green, blue, black or double (its trail-map mark)
var points := PackedVector3Array()
var s := PackedFloat32Array()  # arc length at each point
var length := 0.0
## [[s0, s1], ...]: the stretches skimmed over water (Colman Pool).
var skim: Array = []
## [s, ...]: the arc lengths of a slalom's gates, in race order (the Legendary Banked Slalom).
var gates: Array = []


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


## Index i of the segment [i, i + 1] that holds arc length t.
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


## The point of the course at arc length t (clamped to the course).
func point_at(t: float) -> Vector3:
	t = clampf(t, 0.0, length)
	var i := _segment(t)
	var seg := s[i + 1] - s[i]
	return points[i].lerp(points[i + 1], 0.0 if seg <= 0.0 else (t - s[i]) / seg)


## The snow under the line at arc length t: LINE_OVER_M under its point.
func snow_at(t: float) -> Vector3:
	return point_at(t) + Vector3.DOWN * LINE_OVER_M


## Where a ride puts the rider at arc length t: START_OVER_M over the snow under the line.
func start_at(t: float) -> Vector3:
	return point_at(t) + Vector3.DOWN * (LINE_OVER_M - START_OVER_M)


## Whether arc length t has reached the finish, FINISH_M short of the end.
func finished(t: float) -> bool:
	return t >= length - FINISH_M


## s a run of this course has to finish in: half a second a metre, and two minutes. test_runs.gd fails a run past it, a
## race takes a rival out past it, and the tests that ride a course whole wait that long.
func time_limit() -> float:
	return length / 2.0 + 120.0


## Horizontal unit direction of travel at arc length t, over a 4 m chord.
func direction_at(t: float) -> Vector3:
	var d := _flat(point_at(t + 2.0) - point_at(t - 2.0))
	return d.normalized() if d.length() > 1e-3 else Vector3.FORWARD


## The nearest point of the course to pos, horizontally. With hint >= 0 only segments within
## window m of arc length hint are searched, so a course that doubles back is followed in order.
## Returns {s, offset (m, + right of the direction of travel), dist (m), point}.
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


## Metres from arc length t to the start of the next stretch over water within `ahead`, or INF.
func water_ahead(t: float, ahead: float) -> float:
	for w in skim:
		if w[1] >= t and w[0] - t <= ahead:
			return maxf(w[0] - t, 0.0)
	return INF
