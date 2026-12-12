extends Node3D
## Local +Z points into the street. Batch repeated pieces by shape and finish.
const SNOW := "e5efff"
const IRON := "263244"
const GOLD := "ffca83"
const LETTER := "ffe5ad"
const SIGNS := ["CAFE", "BOOKS", "HOTEL"]
var escapes := 0
var balconies := 0
var roofs := 0
var shop_styles := {}
var batches := {}
var banks := SurfaceTool.new()
var bank_vertices := 0
var bank_count := 0
var night := false
var frame := Transform3D.IDENTITY

func part(at: Vector3, size: Vector3, paint: String, kind := "box") -> void:
	var key := kind + paint
	if not batches.has(key):
		batches[key] = []
	batches[key].append(frame * Transform3D(Basis.from_scale(size), at))

func build(course, terrain, dusk: bool) -> void:
	night = dusk
	banks.begin(Mesh.PRIMITIVE_TRIANGLES)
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
					_shop(s * side, terrain)
					_upper(space, s * side)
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
				_drift(terrain, 0.0, 0.0, 4.8 + sin(s * 0.7), 1.45, 0.64, s * side)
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
	if bank_vertices:
		banks.generate_normals()
		var snow := StandardMaterial3D.new()
		snow.vertex_color_use_as_albedo = true
		snow.roughness = 0.86
		var drifts := MeshInstance3D.new()
		drifts.mesh = banks.commit()
		drifts.material_override = snow
		add_child(drifts)
	print("V3 drift triangles=", bank_count * 256)
	for key in batches:
		_flush(key)
	print("V3 escape stacks=", escapes, " balcony stacks=", balconies, " roofs=", roofs)
	print("V3 shop fronts=", shops, " batches=", batches.size())

# Sample both the crest and feet of a windrow on the actual terrain. The ends
# taper under the surface. Skip broken ground instead of spanning a drop.
func _drift(terrain, x: float, z: float, half: float, width: float, height: float, seed_value: int) -> void:
	var start := bank_vertices
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	var phase := seed_value * 0.37
	for i in 17:
		var u := i / 8.0 - 1.0
		var along := x + half * u
		var bend := 0.12 * sin(phase + along * 1.4)
		var crest := height * (0.88 + 0.19 * sin(phase + along) + 0.09 * cos(3.1 * along))
		for j in 9:
			var v := j / 4.0 - 1.0
			var point := frame * Vector3(along, 0, z + bend + v * width)
			var ground: float = terrain.data.get_height(point)
			if not is_finite(ground) or absf(ground - point.y) > 1.2:
				return
			var profile := (1.0 - v*v) * (1.0 - 0.32*v)
			var depth := crest * (1.0 - u*u*u*u) * profile
			point.y = ground - 0.09 + depth
			# Cool the shallow toe into the street snow and keep the crest bright.
			colors.append(Color("8faddb").lerp(Color(SNOW), smoothstep(0.09, 0.72, depth)))
			points.append(point)
	for i in points.size():
		banks.set_color(colors[i])
		banks.add_vertex(points[i])
	bank_vertices += points.size()
	bank_count += 1
	for i in 16:
		for j in 8:
			var k := start + i*9 + j
			for index in [k,k+9,k+1, k+1,k+9,k+10]:
				banks.add_index(index)

func _shop(site: int, terrain) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = site
	# Bias the downhill blocks toward older, deeper shop fronts.
	var style := rng.randi_range(0, 2)
	if abs(site) > 760 and style == 1:
		style = 0 if site > 0 else 2
	# Walk each side in order. Avoid matching neighbours and mirrored shops.
	var previous: int = shop_styles.get(site - signi(site)*16, -1)
	var opposite: int = shop_styles.get(-site, -1)
	while style == previous or style == opposite:
		style = (style + 1) % SIGNS.size()
	shop_styles[site] = style
	var trim: String = ["884539", "245459", "514342"][style]
	var stone: String = ["c7a47c", "aeb9bd", "a46a4f"][style]
	var bays := 3 + style
	var span := rng.randf_range(5.6, 7.4)
	var pitch := span / bays
	var door := rng.randi_range(0, bays - 1)
	var entry := (door + 0.5) * pitch - span/2
	var facade := frame
	part(Vector3(0,1.15,0.09), Vector3(span,4.4,0.2), IRON)
	for i in bays:
		var x := (i + 0.5) * pitch - span/2
		var glass := "384553" if i == door or rng.randf() < 0.22 else GOLD
		# Leave the entry behind the line of display windows.
		frame = facade.translated_local(Vector3(0,0,0 if i == door else 0.55))
		part(Vector3(x,1.65,0.21), Vector3(pitch-0.18,2.55,0.07), glass)
		part(Vector3(x,2.47,0.27), Vector3(pitch,0.09,0.12), trim)
		part(Vector3(x,2.72,0.27), Vector3(0.055,0.47,0.1), IRON)
		if i == door:
			part(Vector3(x,1.1,0.26), Vector3(pitch-0.23,2.6,0.08), trim)
			part(Vector3(x,1.55,0.32), Vector3(pitch-0.46,1.39,0.05), "394555")
			part(Vector3(x+pitch*0.31,1.07,0.38), Vector3(0.045,0.42,0.055), stone)
			for side in [-1,1]:
				part(Vector3(x+side*(pitch/2-0.10),1.1,0.54), Vector3(0.16,2.86,0.79), stone)
			part(Vector3(x,2.49,0.6),Vector3(pitch,0.16,0.88),trim)
			part(Vector3(x,2.39,0.65),Vector3(pitch*0.52,0.035,0.1),GOLD)
			part(Vector3(x,0.015,0.68),Vector3(pitch,0.15,1.02),stone)
		else:
			_display(x, pitch, style, trim, glass == GOLD)
			part(Vector3(x,0.13,0.33), Vector3(pitch,0.83,0.26), trim)
			part(Vector3(x,0.6,0.39), Vector3(pitch,0.09,0.32), SNOW)
	frame = facade
	for i in bays+1:
		var x := i*pitch - span/2
		part(Vector3(x,1.26,0.46), Vector3(0.18,4.2,0.96), stone)
		part(Vector3(x,3.0,0.55), Vector3(0.32,0.18,1.02), stone)
		if style == 2:
			part(Vector3(x,0.32,0.56), Vector3(0.32,1.3,1.06), stone)
			part(Vector3(x,2.86,0.56), Vector3(0.39,0.11,1.09), trim)
	# A sloping fabric awning, a shallow stone cornice or a projecting entry.
	var reach := 1.45 if style == 0 else (1.05 if style == 1 else 1.2)
	var cover := pitch + 0.52 if style == 2 else span + 0.35
	var pivot := Vector3(entry if style == 2 else 0.0,3.27,0.1)
	frame = facade * Transform3D(Basis(Vector3.RIGHT,0.25 if style == 0 else 0.0),pivot)
	part(Vector3(0,0,reach/2), Vector3(cover,0.2,reach), trim)
	part(Vector3(0,-0.1,reach), Vector3(cover,0.3,0.1), trim)
	part(Vector3(0,0.14,reach/2), Vector3(cover+0.06,0.13,reach+0.07), SNOW)
	for i in 5:
		var x := cover * (i-2) / 5.0
		part(Vector3(x,0.18,reach*0.72), Vector3(cover*0.27,rng.randf_range(0.14,0.32),reach*0.63), SNOW,"orb")
	if style == 0:
		for stripe in 9:
			part(Vector3((stripe-4)*cover/9,-0.1,reach+0.055), Vector3(cover/18,0.3,0.025), LETTER)
	frame = facade
	# A stepped cornice and a projecting sign perpendicular to the wall.
	part(Vector3(0,3.52,0.46), Vector3(span+0.32,0.33,1.04), stone)
	part(Vector3(0,3.76,0.53), Vector3(span+0.55,0.15,1.19), SNOW)
	_blade((span/2-0.34) * (-1 if entry>0 else 1), style, trim)
	for side in [-1,1]:
		var end: float = side * span/2
		var gap: float = entry + side * (pitch/2 + 0.22)
		if absf(end-gap) > 0.75:
			_drift(terrain, (end+gap)/2, 0.7, absf(end-gap)/2, 0.84, 0.83, site+side)

# Ray tests use the existing city only. All additions are visual.
func _supported(space: PhysicsDirectSpaceState3D, y: float, half: float) -> bool:
	for x in [-half,0.0,half]:
		var p := frame * Vector3(x,y,0)
		var out := frame.basis.z
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p+out*1.9,p-out*0.3))
		if hit.is_empty() or hit.normal.dot(out) < 0.98 or p.distance_to(hit.position) > 0.18:
			return false
	return true

func _upper(space: PhysicsDirectSpaceState3D, site: int) -> void:
	var wall := frame
	var height := 0.0
	# Check both sides of the parapet and the setback mechanical enclosure.
	for offset in [Vector2(-3,-0.45),Vector2(3,-0.45),Vector2(-2,-4),Vector2(2,-4)]:
		var p := wall * Vector3(offset.x,0,offset.y)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*180,p))
		if hit.is_empty() or hit.normal.y < 0.98:
			return
		var h: float = hit.position.y - wall.origin.y
		if h < 5 or (height > 0 and absf(height-h) > 0.18):
			return
		height = h
	if not _supported(space,height-0.6,3.0):
		return
	frame = wall.translated_local(Vector3.UP*height)
	_roof(site)
	roofs += 1
	frame = wall
	var escape: bool = shop_styles[site] == 0
	var half := 2.4 if escape else 1.84
	# Follow the world-space sill grid in facade.gdshader. Clear blade signs.
	var y := ceilf((wall.origin.y+7.65-0.95)/3.4)*3.4+0.95-wall.origin.y
	# A single floor gets a complete balcony instead of an empty stairwell.
	escape = escape and y+5.75 < height and _supported(space,y+3.4,half)
	var count := 0
	while y+2.35 < height and count < 6 and _supported(space,y,half):
		frame = wall.translated_local(Vector3.UP*y)
		_landing(half,escape)
		if escape and count > 0:
			_stairs(1 if count%2 else -1)
		frame = wall
		y += 3.4
		count += 1
	if count:
		if escape:
			escapes += 1
		else:
			balconies += 1

func _roof(site: int) -> void:
	var kind := posmod(hash(site),3)
	part(Vector3(0,0.28,-0.13),Vector3(6.8,0.68,0.42),IRON)
	part(Vector3(0,0.66,-0.11),Vector3(6.94,0.18,0.57),SNOW)
	if kind == 0:
		for x in [-1.3,0.8]:
			part(Vector3(x,1.14,-2),Vector3(0.92,2.4,0.94),"884539")
			part(Vector3(x,2.34,-2),Vector3(1.14,0.18,1.13),IRON)
			part(Vector3(x,2.48,-2),Vector3(1.18,0.16,1.2),SNOW)
	else:
		var h := 2.85 if kind == 1 else 1.45
		part(Vector3(0,h/2,-2.52),Vector3(3.6,h,2.7),"514342")
		part(Vector3(0,h+0.08,-2.52),Vector3(3.86,0.23,2.89),SNOW)
		for i in 5:
			part(Vector3(0,0.47+i*0.17,-1.12),Vector3(2.69,0.09,0.16),IRON)
		if kind == 1:
			part(Vector3(1.2,2.9,-2.8),Vector3(0.09,5.9,0.09),IRON)
			for i in 3:
				part(Vector3(1.2,4.85+i*0.36,-2.8),Vector3(1.6-i*0.3,0.06,0.06),IRON)

func _landing(half: float, escape: bool) -> void:
	var paint := IRON if escape else "aeb9bd"
	var depth := 1.64 if escape else 1.32
	# Split steel platforms leave a central stairwell.
	for side in [-1,1]:
		if escape:
			part(Vector3(side*1.96,0,depth/2),Vector3(0.9,0.15,depth),IRON)
		else:
			part(Vector3(side*half/2,0,depth/2),Vector3(half,0.23,depth),paint)
			part(Vector3(side*half/2,0.15,depth/2),Vector3(half,0.12,depth),SNOW)
		# Open rail ends keep the diagonal flights readable from the chase camera.
		for bar in 5:
			part(Vector3(side*half,0.56,depth*bar/5),Vector3(0.07,1.08,0.055),IRON)
		part(Vector3(side*half,1.06,depth/2),Vector3(0.1,0.11,depth),IRON)
		var landing := frame
		frame = landing * Transform3D(Basis(Vector3.RIGHT,-0.54),Vector3(side*(half-0.23),-0.46,0.56))
		part(Vector3.ZERO,Vector3(0.11,0.13,1.42),IRON)
		frame = landing
		part(Vector3(side*half,1.16,depth/2),Vector3(0.13,0.12,depth),SNOW)
	part(Vector3(0,0.04,depth),Vector3(half*2,0.19,0.12),paint)
	part(Vector3(0,1.04,depth),Vector3(half*2,0.09,0.1),IRON)
	part(Vector3(0,1.13,depth),Vector3(half*2,0.1,0.13),SNOW)
	for i in 13:
		part(Vector3(half*(i/6.0-1.0),0.54,depth),Vector3(0.055,1.04,0.065),IRON)

func _stairs(direction: int) -> void:
	var landing := frame
	for step in 16:
		var t := step/16.0
		part(Vector3(direction*(1.54-3.08*t),-3.4*t,0.78),Vector3(0.24,0.085,1.02),IRON)
	for z in [0.29,1.27]:
		frame = landing * Transform3D(Basis(Vector3.BACK,direction*atan2(3.4,3.08)),Vector3(0,-1.78,z))
		part(Vector3.ZERO,Vector3(4.64,0.15,0.09),IRON)
	frame = landing

# Silhouettes break up the illuminated backing without transparent glass.
func _display(x: float, pitch: float, style: int, trim: String, lit: bool) -> void:
	var width := pitch - 0.18
	if style == 1:
		for row in 3:
			var y := 0.85 + row*0.38
			part(Vector3(x,y,0.33), Vector3(width,0.06,0.13), IRON)
			for book in 6:
				var h := 0.15 + 0.13*absf(sin(x*4 + row + book*2))
				var paint: String = ["884539",IRON,trim][(book+row)%3]
				part(Vector3(x + width*(book-2.5)/7,y+h/2,0.31), Vector3(width/10,h,0.09),paint)
	elif style == 0:
		part(Vector3(x,0.99,0.31), Vector3(width,0.14,0.12), trim)
		for side in [-1,1]:
			var at: float = x + side*width*0.23
			part(Vector3(at,2.24,0.31), Vector3(0.025,0.47,0.04), IRON)
			part(Vector3(at,2,0.32), Vector3(0.35,0.19,0.14), IRON,"orb")
			part(Vector3(at,1.93,0.32), Vector3(0.23,0.08,0.12), LETTER if lit else trim)
			part(Vector3(at,1.15,0.32), Vector3(0.17,0.2,0.1), IRON)
	else:
		for side in [-1,1]:
			part(Vector3(x+side*width*0.34,1.54,0.29), Vector3(width*0.24,1.8,0.06), trim)
		part(Vector3(x,1.54,0.34), Vector3(0.055,1.8,0.1), IRON)

func _blade(x: float, style: int, trim: String) -> void:
	var wall := frame
	var vertical := style == 2
	var size := Vector3(0.18,3.35,0.98) if vertical else Vector3(0.18,0.95,2.15)
	var center := Vector3(x,5.7 if vertical else 4.58,0.56+size.z/2)
	for side in [-1,1]:
		part(Vector3(x,center.y+side*size.y*0.36,0.31), Vector3(0.1,0.1,0.64), IRON)
	part(center,size,trim)
	part(center+Vector3.UP*(size.y/2+0.055), Vector3(0.26,0.12,size.z+0.09), SNOW)
	for side in [-1,1]:
		frame = wall * Transform3D(Basis(Vector3.UP,side*PI/2),center)
		part(Vector3(0,0,0.095), Vector3(size.z-0.1,size.y-0.1,0.025), IRON)
		part(Vector3(0,0,0.115), Vector3.ONE, LETTER, SIGNS[style])
	frame = wall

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
	var sign := key.left(-6)
	if sign in SIGNS:
		var letters := TextMesh.new()
		letters.text = "H\nO\nT\nE\nL" if sign == "HOTEL" else sign
		letters.font_size = 64
		letters.pixel_size = 0.007 if sign == "HOTEL" else 0.0068
		letters.depth = 0.015
		letters.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		mesh = letters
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
	if night and (key.ends_with(GOLD) or sign in SIGNS):
		mat.emission_enabled = true
		mat.emission = Color(GOLD)
		mat.emission_energy_multiplier = 1.45 if sign in SIGNS else 0.85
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
