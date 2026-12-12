extends Node3D
## Local +Z points into the street. Batch repeated pieces by shape and finish.
const SNOW := "e5efff"
const IRON := "263244"
const GOLD := "ffca83"
var batches := {}
var night := false
var frame := Transform3D.IDENTITY

func part(at: Vector3, size: Vector3, paint: String, kind := "box") -> void:
	var key := kind + paint
	if not batches.has(key):
		batches[key] = []
	batches[key].append(frame * Transform3D(Basis.from_scale(size), at))

func build(course, terrain, dusk: bool) -> void:
	night = dusk
	var space := get_world_3d().direct_space_state
	var shops := 0
	for side in [-1, 1]:
		var last := Vector3.INF
		for s in range(40, int(course.length)-12, 16):
			var center: Vector3 = course.snow_at(s)
			var across: Vector3 = course.direction_at(s).cross(Vector3.UP).normalized() * side
			var eye := center + Vector3.UP * 2.6
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + across * 24))
			var width := 12.0
			if not hit.is_empty() and hit.normal.dot(-across) > 0.88:
				width = eye.distance_to(hit.position)
				if width < 8:
					last = Vector3.INF
					continue
				var foot: Vector3 = hit.position
				foot.y = terrain.data.get_height(foot)
				if foot.is_finite() and absf(foot.y-center.y) < 2.5:
					frame = Transform3D(Basis.looking_at(-hit.normal, Vector3.UP), foot)
					_shop(s)
					shops += 1
			var curb := center + across * minf(width-2.2, 8.5)
			curb.y = terrain.data.get_height(curb)
			if not curb.is_finite() or absf(curb.y-center.y) > 2.5:
				last = Vector3.INF
				continue
			frame = Transform3D(Basis.looking_at(across, Vector3.UP), curb)
			part(Vector3.ZERO, Vector3(6,1.05,1.9), SNOW, "orb")
			if (s/16 + side) % 3 == 0:
				_car(s)
			else:
				_tree()
			var top := curb + Vector3.UP * 6.0
			part(Vector3(0,3,0), Vector3(0.12,6,0.12), IRON)
			part(Vector3(0,5.8,0.6), Vector3(0.12,0.12,1.3), IRON)
			part(Vector3(0,5.68,1.2), Vector3(0.45,0.24,0.65), GOLD)
			part(Vector3(0,2.7,0.1), Vector3(0.68,0.87,0.06), "346272")
			part(Vector3(0,2.8,0.14), Vector3(0.49,0.1,0.03), SNOW)
			if night and s % 32 == 8:
				var lamp := OmniLight3D.new()
				lamp.light_color = Color(GOLD)
				lamp.light_energy = 3.5
				lamp.omni_range = 11
				lamp.distance_fade_enabled = true
				lamp.distance_fade_begin = 65
				lamp.distance_fade_length = 25
				add_child(lamp)
				lamp.position = top - across * 1.2
			if top.distance_to(last) < 21:
				frame = Transform3D(Basis.looking_at(top-last,Vector3.UP), (top+last)/2)
				part(Vector3.ZERO, Vector3(0.035,0.035,top.distance_to(last)), IRON)
			last = top
	for key in batches:
		_flush(key)
	print("V3 shop fronts=", shops, " batches=", batches.size())

func _shop(s: int) -> void:
	part(Vector3(0,1.6,0.08), Vector3(6,3.8,0.2), IRON)
	for x in [-2,0,2]:
		part(Vector3(x,1.6,0.2), Vector3(1.82,2.5,0.08), GOLD if x else "394555")
		part(Vector3(x,2.36,0.27), Vector3(1.9,0.08,0.09), IRON)
		part(Vector3(x,1.6,0.26), Vector3(0.06,2.5,0.08), IRON)
	part(Vector3(0,3.1,0.72), Vector3(6.4,0.4,1.5), "813d38" if s%32 == 8 else "245459")
	part(Vector3(0,3.35,0.72), Vector3(6.45,0.14,1.55), SNOW)
	part(Vector3(-2,0,0.4), Vector3(3.4,1,1.5), SNOW, "orb")

func _tree() -> void:
	part(Vector3(-2,1.7,0), Vector3(0.24,3.4,0.24), "493737")
	for i in 3:
		var width := 2.5-i*0.5
		part(Vector3(-2,2+i,0), Vector3(width,2.4,width), "204343", "fir")
		part(Vector3(-2,2.29+i,0), Vector3(width*0.94,2.1,width*0.94), SNOW, "fir")

func _car(s: int) -> void:
	part(Vector3(0,0.6,0.85), Vector3(4.5,0.87,1.85), "743541" if s%32 == 8 else IRON)
	part(Vector3(0,1.18,0.85), Vector3(2.8,0.65,1.72), "435366")
	part(Vector3(0,1.5,0.85), Vector3(3.75,0.62,2.1), SNOW, "orb")
	for x in [-1.75,1.75]:
		part(Vector3(x,1,0.85), Vector3(1.3,0.5,2), SNOW, "orb")
		part(Vector3(x,0.15,1.7), Vector3(2.1,1.1,1.2), SNOW, "orb")

func _flush(key: String) -> void:
	var mesh: PrimitiveMesh = BoxMesh.new()
	if key.begins_with("orb"):
		mesh = SphereMesh.new()
		mesh.radial_segments = 12
		mesh.rings = 6
	elif key.begins_with("fir"):
		mesh = CylinderMesh.new()
		mesh.top_radius = 0
		mesh.height = 1
		mesh.radial_segments = 10
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(key.right(6))
	if night and key.ends_with(GOLD):
		mat.emission_enabled = true
		mat.emission = Color(GOLD)
		mat.emission_energy_multiplier = 1.7
	mesh.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = batches[key].size()
	for i in mm.instance_count:
		mm.set_instance_transform(i, batches[key][i])
	var group := MultiMeshInstance3D.new()
	group.multimesh = mm
	add_child(group)
