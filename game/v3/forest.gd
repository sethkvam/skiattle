extends RefCounted
## Visual replacements in treekit.py's unit space. Keep the lidar pose, including
## its yaw, height and crown width. TreeCollision reads independent data.
const BARK := Color("503936")
const FIR := Color("18413a")
const SNOW := Color("e2efff")
const UP := Vector3.UP
var rng := RandomNumberGenerator.new()
var st := SurfaceTool.new()
var meshes := {}

func build(course, trees: Node3D) -> void:
	var line := PackedVector2Array()
	var bounds := AABB(course.points[0], Vector3.ZERO)
	for s in range(0, ceili(course.length), 8):
		var p: Vector3 = course.point_at(s)
		line.append(Vector2(p.x, p.z))
		bounds = bounds.expand(p)
	bounds = bounds.grow(100)
	for tile in trees.get_children():
		if not tile.get_aabb().intersects(bounds):
			continue
		var fir: bool = tile.name.begins_with("t_")
		if not fir and not tile.name.begins_with("d_"):
			continue
		var source: MultiMesh = tile.multimesh
		var keep: Array[Transform3D] = []
		var groups := {}
		for i in source.instance_count:
			var pose := source.get_instance_transform(i)
			var p := pose.origin
			if not bounds.has_point(p) or not _near(Vector2(p.x, p.z), line):
				keep.append(pose)
				continue
			# Short batches let the camera cull whole stands behind a bend.
			var key := Vector3i(floori(p.x/96), floori(p.z/96), posmod(hash(p), 3))
			if not groups.has(key):
				groups[key] = []
			groups[key].append(pose)
		if groups.is_empty():
			continue
		tile.multimesh = _batch(source.mesh, keep)
		for key in groups:
			var stand := MultiMeshInstance3D.new()
			stand.multimesh = _batch(_crown(fir, key.z), groups[key])
			tile.add_child(stand)
		print("V3 ", tile.name, " detailed trees=", source.instance_count - keep.size())

func _near(p: Vector2, line: PackedVector2Array) -> bool:
	for q in line:
		if p.distance_squared_to(q) < 80 * 80:
			return true
	return false

func _batch(mesh: Mesh, poses: Array) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.mesh = mesh
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = poses.size()
	for i in poses.size():
		mm.set_instance_transform(i, poses[i])
	return mm

func _crown(fir: bool, variant: int) -> Mesh:
	var id := variant + (3 if fir else 0)
	if not meshes.has(id):
		rng.seed = 173 + id
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		if fir:
			_evergreen()
		else:
			_bare()
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		st.set_material(mat)
		st.generate_normals()
		st.index()
		meshes[id] = st.commit()
	return meshes[id]

# Build in a four-metre-high reference frame, then normalise before instancing.
# A snow cap covers just the upward faces of each tapered limb.
func _limb(a: Vector3, b: Vector3, radius: float, tip: float, paint: Color, cap := false, sides := 5) -> void:
	var axis := (b-a).normalized()
	var side := axis.cross(Vector3.UP if absf(axis.y) < 0.999 else Vector3.RIGHT).normalized()
	var top := side.cross(axis)
	var scale := Vector3(1, 0.25, 1)
	for i in sides:
		var u := side.rotated(axis, TAU*i/sides)
		var v := side.rotated(axis, TAU*(i+1)/sides)
		var color := SNOW if cap and (u+v).dot(top) > 0.4 else paint
		st.set_color(color)
		var x := (a+u*radius)*scale
		var y := (b+u*tip)*scale
		var z := (a+v*radius)*scale
		for vertex in [x,y,z,z,y,(b+v*tip)*scale]:
			st.add_vertex(vertex)

func _evergreen() -> void:
	_limb(Vector3.ZERO, UP*0.9, 0.072, 0.048, BARK, false, 9)
	_limb(UP*0.9, UP*4, 0.048, 0.002, BARK)
	for tier in 12:
		var t := tier / 12.0
		var phase := rng.randf_range(0, TAU)
		var n := 8 - tier / 3
		for j in n:
			var d := Vector3.RIGHT.rotated(UP, phase + TAU*j/n + rng.randf_range(-0.16,0.16))
			var reach := (1.0 - t*0.86) * rng.randf_range(0.74,1.0)
			var base := UP*(0.98 + 3*t + rng.randf_range(-0.08,0.08))
			var end := base + (d - UP*rng.randf_range(0.24,0.48))*reach
			var green := FIR.lightened(rng.randf_range(0,0.09))
			_limb(base,end,reach*0.19,0.014,green,true,6)
			for k in 6:
				var root := base.lerp(end, 0.12 + 0.12*k)
				var twig := d.rotated(UP, (0.82 if k%2 else -0.82)) - UP*rng.randf_range(0.24,0.8)
				var length := reach*(0.46 - k*0.047)
				_limb(root,root+twig*length,length*0.34,0.004,green,k%3 != 0,6)

func _bare() -> void:
	_limb(Vector3.ZERO, UP*1.56, 0.057, 0.035, BARK, false, 9)
	for i in 8:
		var d := Vector3.RIGHT.rotated(UP, i*2.4)
		var root := UP*rng.randf_range(1.12,1.54)
		var fork := root + d*rng.randf_range(0.2,0.46) + UP*rng.randf_range(0.58,1.0)
		_limb(root,fork,0.032,0.019,BARK,true)
		for j in 3:
			var branch := d.rotated(UP, j-1.0)
			var joint := fork + branch*0.28 + UP*rng.randf_range(0.35,0.78)
			_limb(fork,joint,0.019,0.009,BARK,true)
			for k in 4:
				var tip := joint + branch.rotated(UP, k-1.5)*0.27 + UP*rng.randf_range(0.25,0.81)
				_limb(joint,tip,0.01,0.001,BARK,false,4)
				_limb(joint.lerp(tip,0.52),tip-d*0.2,0.005,0.001,BARK,false,3)
