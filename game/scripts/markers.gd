extends Node3D
## Visual course markers managed for the active ride: alternating red and blue gate poles every
## GATE_M metres along a run, banked-slalom gate poles planted on the snow and bank surfaces, and
## overhead start/finish banners.
##
## All generated nodes are purely visual with no physics collision shapes, so they never affect
## rider movement or physics traces.

const Course = preload("res://scripts/course.gd")
const Events = preload("res://scripts/events.gd")
const Features = preload("res://scripts/features.gd")
const Look = preload("res://scripts/look.gd")

## Default spacing in metres between consecutive course gate pole pairs.
const GATE_M := 25.0
## Default half-width in metres between the course centerline and each gate pole or banner post.
const GATE_HALF_W := 5.0

const _POLE_HEIGHT := 2.6


func _init() -> void:
	name = "CourseMarkers"


## Queues all child marker nodes for deletion at the end of the current frame.
func clear() -> void:
	for c in get_children():
		c.queue_free()


## Builds the standard marker set for course `c`: slalom gates when `c.gates` is populated or
## regular gate poles otherwise, plus START and FINISH banners. `terrain` is the map's Terrain3D
## node used to plant slalom poles onto the ground, or null.
func course(c, terrain: Node) -> void:
	if c.gates.is_empty():
		gates(c)
	else:
		slalom_gates(c, terrain)
	banner(c, 0.0, "START", Color(0.1, 0.6, 0.2))
	banner(c, c.length, "FINISH", Color(0.85, 0.1, 0.1))


## Builds alternating red and blue pole pairs at every slalom gate in `c.gates`, spaced at the
## scoring half-width (`Events.SLALOM_HALF_W`) and planted on terrain or sculpted course banks.
func slalom_gates(c, terrain: Node) -> void:
	var banks := Features.course_feature(get_parent(), c.name)
	var mm := _add_poles(0.03, c.gates.size(), "SlalomGates")
	for i in c.gates.size():
		var t: float = c.gates[i]
		var side: Vector3 = c.direction_at(t).cross(Vector3.UP)
		var col := Color(0.85, 0.1, 0.1) if i % 2 == 0 else Color(0.1, 0.25, 0.85)
		for k in 2:
			var v: float = Events.SLALOM_HALF_W * (1.0 if k == 0 else -1.0)
			var q: Vector3 = c.point_at(t) + side * v
			var y: float = q.y - Course.LINE_OVER_M
			if terrain:
				var h: float = terrain.data.get_height(q)
				y = h if not is_nan(h) else y
			if not banks.is_empty():
				y = maxf(y, Features.top_y(banks, t, v))
			mm.set_instance_transform(2 * i + k, Transform3D(Basis.IDENTITY, Vector3(q.x, y + _POLE_HEIGHT / 2.0, q.z)))
			mm.set_instance_color(2 * i + k, col)


## Builds alternating red and blue pole pairs every `step` metres along course `c`, offset `half_w`
## metres to either side of the centerline, starting at `first * step` metres.
func gates(c, step := GATE_M, half_w := GATE_HALF_W, first := 0.5) -> void:
	var n := int(c.length / step)
	var mm := _add_poles(0.05, n)
	for i in n:
		var t := (i + first) * step
		var p: Vector3 = c.snow_at(t)
		var side: Vector3 = c.direction_at(t).cross(Vector3.UP)
		var col := Color(0.85, 0.1, 0.1) if i % 2 == 0 else Color(0.1, 0.25, 0.85)
		for k in 2:
			var q := p + side * half_w * (1.0 if k == 0 else -1.0) + Vector3.UP * 0.5
			mm.set_instance_transform(2 * i + k, Transform3D(Basis.IDENTITY, q))
			mm.set_instance_color(2 * i + k, col)


func _add_poles(radius: float, pair_count: int, node_name := "") -> MultiMesh:
	var pole := CylinderMesh.new()
	pole.top_radius = radius
	pole.bottom_radius = radius
	pole.height = _POLE_HEIGHT
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = pole
	mm.instance_count = 2 * pair_count
	var mat := Look.painted({"moves": 1.0, "roughness": 0.5, "grain_amount": 0.3})
	var inst := MultiMeshInstance3D.new()
	if node_name != "":
		inst.name = node_name
	inst.multimesh = mm
	inst.material_override = mat
	add_child(inst)
	return mm


## Places a double-sided overhead banner perpendicular to course `c` at arc length `at`.
func banner(c, at: float, text: String, col: Color, half_w := GATE_HALF_W) -> void:
	banner_at(c.snow_at(at), c.direction_at(clampf(at, 3.0, c.length - 3.0)), text, col, half_w)


## Places a double-sided overhead banner at world position `p`, facing along horizontal direction `d`.
func banner_at(p: Vector3, d: Vector3, text: String, col: Color, half_w := GATE_HALF_W) -> void:
	var b := Node3D.new()
	b.position = p
	b.basis = Basis.looking_at(d, Vector3.UP)
	var mat := Look.plain(col, {"roughness": 0.75, "grain_amount": 0.4})
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.12
	cyl.bottom_radius = 0.12
	cyl.height = 4.5
	for x in [-half_w, half_w]:
		var post := MeshInstance3D.new()
		post.mesh = cyl
		post.material_override = mat
		post.position = Vector3(x, 2.0, 0.0)
		b.add_child(post)
	var bar := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(2.0 * half_w + 0.4, 0.9, 0.15)
	bar.mesh = box
	bar.material_override = mat
	bar.position = Vector3(0.0, 3.8, 0.0)
	b.add_child(bar)
	for sgn in [1.0, -1.0]:  # readable from both front and back
		var l := Label3D.new()
		l.text = text
		l.font_size = 96
		l.pixel_size = 0.006
		l.position = Vector3(0.0, 3.8, 0.09 * sgn)
		l.rotation.y = 0.0 if sgn > 0.0 else PI
		b.add_child(l)
	add_child(b)
