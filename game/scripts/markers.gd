extends Node3D
## The course's markers (task P3, out of scripts/ride.gd): gate poles in pairs every GATE_M either side of the line, red
## and blue by turns, a slalom's gates on the snow, and banners over the start and the finish. ride.gd clears them and
## builds a run's, a free-ride's gates or a format's own (scripts/ride_mode.gd's markers()). They are only seen: nothing
## rides into them, so a change here needs no ride review (docs/OVERNIGHT.md, Review).

const Events = preload("res://scripts/events.gd")
const Features = preload("res://scripts/features.gd")

const GATE_M := 25.0
const GATE_HALF_W := 5.0


func _init() -> void:
	name = "CourseMarkers"


## Every marker gone, at the end of the frame.
func clear() -> void:
	for c in get_children():
		c.queue_free()


## A run's: the gates along course c, a slalom's where it has them, and the start and finish banners. terrain: the
## map's Terrain3D, which a slalom's poles stand on, or null.
func course(c, terrain: Node) -> void:
	if c.gates.is_empty():
		gates(c)
	else:
		slalom_gates(c, terrain)
	banner(c, 0.0, "START", Color(0.1, 0.6, 0.2))
	banner(c, c.length, "FINISH", Color(0.85, 0.1, 0.1))


## A pair of poles at each of a slalom's gates, red and blue by turns, on the snow at the width that counts
## as through it: on the course's banks where they stand over the ground, else on the ground.
func slalom_gates(c, terrain: Node) -> void:
	var banks := Features.course_feature(get_parent(), c.name)
	var pole := CylinderMesh.new()
	pole.top_radius = 0.03
	pole.bottom_radius = 0.03
	pole.height = 2.6
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = pole
	mm.instance_count = 2 * c.gates.size()
	for i in c.gates.size():
		var t: float = c.gates[i]
		var side: Vector3 = c.direction_at(t).cross(Vector3.UP)
		var col := Color(0.85, 0.1, 0.1) if i % 2 == 0 else Color(0.1, 0.25, 0.85)
		for k in 2:
			var v: float = Events.SLALOM_HALF_W * (1.0 if k == 0 else -1.0)
			var q: Vector3 = c.point_at(t) + side * v
			var y: float = q.y - 1.0  # course points sit 1 m over the snow
			if terrain:
				var h: float = terrain.data.get_height(q)
				y = h if not is_nan(h) else y
			if not banks.is_empty():
				y = maxf(y, Features.top_y(banks, t, v))
			mm.set_instance_transform(2 * i + k, Transform3D(Basis.IDENTITY, Vector3(q.x, y + pole.height / 2.0, q.z)))
			mm.set_instance_color(2 * i + k, col)
	var inst := MultiMeshInstance3D.new()
	inst.name = "SlalomGates"
	inst.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	inst.material_override = mat
	add_child(inst)


## Pairs of poles every step m along course c, half_w m either side of its line, the first at first steps.
func gates(c, step := GATE_M, half_w := GATE_HALF_W, first := 0.5) -> void:
	var pole := CylinderMesh.new()
	pole.top_radius = 0.05
	pole.bottom_radius = 0.05
	pole.height = 2.6
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = pole
	var n := int(c.length / step)
	mm.instance_count = 2 * n
	for i in n:
		var t := (i + first) * step
		var p: Vector3 = c.point_at(t) + Vector3.DOWN * 1.0  # on the snow
		var side: Vector3 = c.direction_at(t).cross(Vector3.UP)
		var col := Color(0.85, 0.1, 0.1) if i % 2 == 0 else Color(0.1, 0.25, 0.85)
		for k in 2:
			var q := p + side * half_w * (1.0 if k == 0 else -1.0) + Vector3.UP * 0.5
			mm.set_instance_transform(2 * i + k, Transform3D(Basis.IDENTITY, q))
			mm.set_instance_color(2 * i + k, col)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)


## A banner over course c at arc length at, square to the line there.
func banner(c, at: float, text: String, col: Color, half_w := GATE_HALF_W) -> void:
	banner_at(c.point_at(at) + Vector3.DOWN * 1.0, c.direction_at(clampf(at, 3.0, c.length - 3.0)), text, col, half_w)


func banner_at(p: Vector3, d: Vector3, text: String, col: Color, half_w := GATE_HALF_W) -> void:
	var b := Node3D.new()
	b.position = p
	b.basis = Basis.looking_at(d, Vector3.UP)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	for x in [-half_w, half_w]:
		var post := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.12
		cyl.bottom_radius = 0.12
		cyl.height = 4.5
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
	for sgn in [1.0, -1.0]:  # readable from both sides
		var l := Label3D.new()
		l.text = text
		l.font_size = 96
		l.pixel_size = 0.006
		l.position = Vector3(0.0, 3.8, 0.09 * sgn)
		l.rotation.y = 0.0 if sgn > 0.0 else PI
		b.add_child(l)
	add_child(b)
