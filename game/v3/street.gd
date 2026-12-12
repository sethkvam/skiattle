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
			var upright := frame
			var axle := frame.basis.x * 2.0
			var rise: float = terrain.data.get_height(curb + axle) - terrain.data.get_height(curb - axle)
			if is_finite(rise) and absf(rise) < 1.6:
				frame.basis = frame.basis.rotated(frame.basis.z, atan2(rise, 4.0))
				part(Vector3.ZERO, Vector3(6,1.05,1.9), SNOW, "orb")
				if (s/16 + side) % 3 == 0 and absf(rise) < 1.1:
					_car(s)
			frame = upright
			if (s/16 + side) % 3 != 0:
				_tree(s * side)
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
	_nearby_conifers(course, terrain.get_parent().get_node("Trees"))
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

# treekit.py stores conifers in t_ tiles with unit height and crown radius.
# Copy only affected tiles. Physics reads separate trunk and bough files.
func _nearby_conifers(course, trees: Node3D) -> void:
	var corridor := AABB(course.points[0], Vector3.ZERO)
	for p in course.points:
		corridor = corridor.expand(p)
	corridor = corridor.grow(35)
	var count := 0
	for tile in trees.get_children():
		if not tile.name.begins_with("t_") or not tile.get_aabb().intersects(corridor):
			continue
		var source: MultiMesh = tile.multimesh
		var keep: Array[Transform3D] = []
		for i in source.instance_count:
			var pose := source.get_instance_transform(i)
			var p := pose.origin
			if not corridor.has_point(p) or course.locate(p).dist > 23:
				keep.append(pose)
				continue
			frame = pose
			_tree(hash(p), true)
			count += 1
		if keep.size() == source.instance_count:
			continue
		var distant := MultiMesh.new()
		distant.mesh = source.mesh
		distant.transform_format = MultiMesh.TRANSFORM_3D
		distant.instance_count = keep.size()
		for i in keep.size():
			distant.set_instance_transform(i, keep[i])
		tile.multimesh = distant
	print("V3 lidar crowns=", count)

func _tree(site: int, lidar := false) -> void:
	# Separate local seed so decoration never advances the game's random stream.
	var rng := RandomNumberGenerator.new()
	rng.seed = site
	var height := rng.randf_range(3.4, 6.6)
	var offset := Vector3(rng.randf_range(-2.9,-1.7),0,0)
	if lidar:
		frame.basis = frame.basis * Basis.from_scale(Vector3(1.0/(height*0.26),1.0/height,1.0/(height*0.26)))
		offset = Vector3.ZERO
	var trunk := frame
	part(offset + Vector3.UP * height * 0.38, Vector3(0.19,height*0.94,0.19), "493737")
	for level in 7:
		var t := level / 7.0
		var radius := height * lerpf(0.26,0.055,t)
		var phase := rng.randf_range(0,TAU)
		for twig in 5:
			var angle := phase + TAU * twig / 5.0
			var reach := radius * rng.randf_range(0.75,1.13)
			var at := offset + Vector3.UP * height * (0.26 + t * 0.75)
			var branch := Basis(Vector3.UP,angle) * Basis(Vector3.RIGHT,0.22)
			frame = trunk * Transform3D(branch,at)
			var center := Vector3(0,0,reach * 0.42)
			part(center, Vector3(radius*0.8,0.38,reach*1.32), "204343", "bough")
			part(center + Vector3.UP*0.13, Vector3(radius*0.76,0.29,reach*1.24), SNOW, "bough")
	frame = trunk

func _car(s: int) -> void:
	part(Vector3(0,0.6,0.85), Vector3(4.5,0.87,1.85), "743541" if s%32 == 8 else IRON)
	part(Vector3(0,1.18,0.85), Vector3(2.8,0.65,1.72), "435366")
	part(Vector3(0,1.5,0.85), Vector3(3.75,0.62,2.1), SNOW, "orb")
	for x in [-1.75,1.75]:
		part(Vector3(x,1,0.85), Vector3(1.3,0.5,2), SNOW, "orb")
		part(Vector3(x,0.15,1.7), Vector3(2.1,1.1,1.2), SNOW, "orb")

func _flush(key: String) -> void:
	var mesh: PrimitiveMesh = BoxMesh.new()
	if key.begins_with("bough"):
		mesh = SphereMesh.new()
		mesh.radial_segments = 6
		mesh.rings = 2
	if key.begins_with("orb"):
		mesh = SphereMesh.new()
		mesh.radial_segments = 12
		mesh.rings = 6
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
