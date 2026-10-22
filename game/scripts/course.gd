extends RefCounted
## A course as a polyline on the riding surface (a Path3D under Courses, from the manifest), with
## the arc-length lookups the ride and the autopilot need: progress along it, a point some metres
## ahead, the direction of travel and the sharpest turn coming up. Lengths are horizontal metres.

var name := ""
var kind := ""
var points := PackedVector3Array()
var s := PackedFloat32Array()  # arc length at each point
var length := 0.0


static func from_path(p: Path3D):
	var c = load("res://scripts/course.gd").new()
	c.name = String(p.get_meta("title", p.name))
	c.kind = String(p.get_meta("kind", ""))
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


## Radius (m) of the sharpest turn between arc lengths t and t + ahead, from the change of
## direction over 10 m chords; INF on a straight.
func min_radius(t: float, ahead: float) -> float:
	var r := INF
	var u := t
	var end := minf(t + ahead, length - 5.0)
	while u < end:
		var ang := acos(clampf(direction_at(u).dot(direction_at(u + 10.0)), -1.0, 1.0))
		if ang > 1e-3:
			r = minf(r, 10.0 / ang)
		u += 5.0
	return r
