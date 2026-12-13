extends Node3D
const DIR := "res://v3/"
const SnowSurface = preload("res://scripts/snow_surface.gd")
const CityLight = preload("res://scripts/city_light.gd")
## Sunset on the game's date (20 February, Seattle): azimuth 254 degrees true (NOAA solar calculator),
## as a direction in the Godot frame (x east, z south).
const SUNSET_DIR := Vector3(-0.961, 0.0, 0.276)

var rider
var terrain
var tracks := MultiMesh.new()
var previous := Vector3.INF
var edges := [Vector3.INF, Vector3.INF]
var plumes: Array[CPUParticles3D] = []
## The map's SnowSurface node, the parameters it had before this study changed them, and whether this study attached it.
var snow
var map_snow := {}
var brought_snow := false
## The map's CityLight node, which stands aside for this study's own light.
var map_light
## This study's own snowfall, on the chase camera.
var flakes: CPUParticles3D
## The sun's own direction, which overcast keeps and the other lights turn away from.
var sun_basis

func setup(city, course, stage: int, light: String, street_detail := true) -> void:
	rider = city.get_node("Ride").rider
	terrain = city.get_node("Terrain3D")
	# Every stage builds on the map's day, whatever the light setting, as it did before there was one (V6).
	map_light = city.get_node_or_null(CityLight.NODE)
	if map_light:
		map_light.hold_day()
	if stage >= 3:
		# Keep the selected preset's occlusion and indirect lighting.
		var env: Environment = city.get_node("Environment").environment.duplicate()
		city.get_node("Environment").environment = env
		_light(env, city.get_node("Sun"), light)
	if stage >= 4:
		_facades(city, light)
	if stage >= 5 and light == "dusk":
		var env: Environment = city.get_node("Environment").environment
		env.fog_light_color = Color("906caa")
		env.fog_density = 0.00018
		env.fog_aerial_perspective = 0.32
	if DisplayServer.get_name() != "headless":
		await _snow(city, light if stage >= 3 else "morning")
	_tracks()
	if stage >= 2 and not street_detail:
		preload("res://v3/forest.gd").new().build(course, city.get_node("Trees"))
	if stage >= 2 and street_detail:
		var street = preload("res://v3/street.gd").new()
		add_child(street)
		street.build(course, terrain, stage >= 3 and light == "dusk")
	if stage >= 3 and light == "overcast":
		flakes = CPUParticles3D.new()
		flakes.amount = 2400
		flakes.lifetime = 5
		flakes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		flakes.emission_box_extents = Vector3(14, 6, 18)
		flakes.gravity = Vector3(0.4,-1,0)
		flakes.local_coords = true
		flakes.mesh = _grain(0.033)
		city.get_node("Ride").chase.add_child(flakes)
		flakes.position = Vector3(0,6,-12)

func _grain(size_m: float) -> Mesh:
	var flake := BoxMesh.new()
	flake.size = Vector3.ONE * size_m
	return flake

# A low centre and two uneven shoulders. The floor rides just over Terrain3D
# so the cut reads without changing terrain heights or collision.
func _groove() -> ArrayMesh:
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile := [Vector2(-0.12,-0.026), Vector2(-0.074,0.027),
		Vector2(-0.047,0.005), Vector2(-0.031,0), Vector2(0.032,0),
		Vector2(0.05,0.008), Vector2(0.075,0.03), Vector2(0.12,-0.026)]
	var shades := ["afc5de","eff6ff","799abc","6586ac","89a9c7","bbd4ea","f4f9ff","b3cce2"]
	for i in profile.size():
		for z in [-0.5,0.5]:
			strip.set_color(Color(shades[i]))
			strip.add_vertex(Vector3(profile[i].x,profile[i].y,z))
		if i > 0:
			var k := 2 * i
			for index in [k-2,k,k-1,k-1,k,k+1]:
				strip.add_index(index)
	strip.generate_normals()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://v3/groove.gdshader")
	strip.set_material(mat)
	return strip.commit()

func _tracks() -> void:
	tracks.transform_format = MultiMesh.TRANSFORM_3D
	tracks.mesh = _groove()
	tracks.instance_count = 12000
	tracks.visible_instance_count = 0
	var trail := MultiMeshInstance3D.new()
	trail.multimesh = tracks
	add_child(trail)
	# Soft-edged powder fades as it settles. World-space particles stay behind
	# the skis when the rider changes direction.
	var puff := QuadMesh.new()
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var falloff := GradientTexture2D.new()
	falloff.fill = GradientTexture2D.FILL_RADIAL
	falloff.fill_from = Vector2(0.5,0.5)
	falloff.fill_to = Vector2(1,0.5)
	falloff.gradient = Gradient.new()
	falloff.gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0)])
	mat.albedo_texture = falloff
	puff.material = mat
	for ski in 2:
		var plume := CPUParticles3D.new()
		plume.mesh = puff
		plume.amount = 55
		plume.lifetime = 0.32
		plume.local_coords = false
		plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plume.spread = 32
		plume.gravity = Vector3.DOWN * 9.8
		plume.color_ramp = Gradient.new()
		plume.color_ramp.colors = PackedColorArray([Color(0.85,0.93,1,0.27),Color(0.77,0.88,1,0)])
		plume.emitting = false
		add_child(plume)
		plumes.append(plume)

func _physics_process(_delta: float) -> void:
	if not is_instance_valid(rider) or plumes.is_empty():
		return
	var p: Vector3 = rider.global_position
	var contact: bool = rider.on_snow and not rider.on_water
	var right: Vector3 = rider.heading.cross(Vector3.UP).normalized()
	var speed := smoothstep(2.0, 27.0, rider.velocity.length())
	var slip: float = rider.velocity.dot(right)
	var load_factor := clampf(absf(slip)*0.24 + absf(rider.steer)*0.7, 0.0, 1.0)
	if rider.brake:
		load_factor = 1.0
	for ski in 2:
		var plume := plumes[ski]
		plume.emitting = contact and speed > 0.01
		if not plume.emitting:
			continue
		var side := -1.0 if ski == 0 else 1.0
		var force := speed * (0.21 + load_factor * clampf(0.75 + side * slip * 0.15,0.4,1.0))
		plume.global_position = p + right * side * 0.19 - rider.heading * 0.38 + Vector3.UP * 0.06
		plume.direction = (right * side * (0.44 + force) + Vector3.UP - rider.heading * 0.25).normalized()
		plume.initial_velocity_min = 0.55 + force * 1.5
		plume.initial_velocity_max = 1.0 + force * 4.2
		plume.scale_amount_min = 0.025 + force * 0.07
		plume.scale_amount_max = 0.09 + force * 0.42
	if not contact:
		previous = Vector3.INF
		edges.fill(Vector3.INF)
		return
	var step := p - previous
	if step.length() < 0.22:
		return
	if step.length() > 2.0:
		edges.fill(Vector3.INF)
	for ski in 2:
		var tip := p + right * (-0.19 if ski == 0 else 0.19)
		tip.y = terrain.data.get_height(tip) + 0.025
		var from: Vector3 = edges[ski]
		edges[ski] = tip
		if not tip.is_finite() or not from.is_finite():
			continue
		var d := tip - from
		if Vector2(d.x, d.z).length() < 0.01 or d.length() > 2.0:
			continue
		var i := tracks.visible_instance_count
		if i >= tracks.instance_count:
			break
		var basis := Basis.looking_at(d, Vector3.UP)
		basis.x *= 0.9 + 0.26 * load_factor
		basis.y *= 0.85 + 0.55 * speed * load_factor
		basis.z *= d.length() + 0.025
		tracks.set_instance_transform(i, Transform3D(basis, (tip + from) * 0.5))
		tracks.visible_instance_count = i + 1
	previous = p


func _light(env: Environment, sun: DirectionalLight3D, light: String) -> void:
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_agx_contrast = 1.4
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.tonemap_agx_white = 10.0
	var sky := Sky.new()
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.sky = sky
	env.fog_enabled = true
	env.fog_sky_affect = 0.0
	env.ambient_light_sky_contribution = 1.0
	sun.light_bake_mode = Light3D.BAKE_DYNAMIC
	if sun_basis == null:
		sun_basis = sun.basis
	if light == "dusk":
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/winter_sky.gdshader")
		mat.set_shader_parameter("sunset_dir", SUNSET_DIR)
		mat.set_shader_parameter("energy", 0.42)
		sky.sky_material = mat
		# The twilight arch as a light: weak, warm, from 7 degrees over the sunset.
		sun.look_at_from_position(Vector3.ZERO, -(SUNSET_DIR + Vector3(0.0, 0.12, 0.0)).normalized())
		sun.light_color = Color(1.0, 0.62, 0.38)
		sun.light_energy = 0.0
		sun.visible = false   # the arch is too broad to cast the sharp shadows a DirectionalLight3D gives
		sun.light_angular_distance = 0.0
		env.tonemap_exposure = 1.45
		# Cool skylight keeps the rider readable between lamps.
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color("879cd5")
		env.ambient_light_sky_contribution = 0.42
		env.ambient_light_energy = 1.15
		env.fog_light_color = Color(0.05, 0.07, 0.12)
		env.fog_density = 3.0e-5
		env.fog_aerial_perspective = 0.85
	elif light == "overcast":
		var mat := ProceduralSkyMaterial.new()
		mat.sky_top_color = Color(0.46, 0.48, 0.51)
		mat.sky_horizon_color = Color(0.62, 0.63, 0.65)
		mat.ground_horizon_color = Color(0.60, 0.62, 0.65)
		mat.ground_bottom_color = Color(0.50, 0.52, 0.56)
		mat.sun_angle_max = 0.0
		mat.sky_curve = 0.3
		mat.energy_multiplier = 1.6
		sky.sky_material = mat
		# Under stratus the sun is a brighter patch of cloud: a little direct light, shadows barely there.
		sun.visible = true
		sun.basis = sun_basis
		sun.light_energy = 0.25
		sun.light_color = Color(1.0, 0.98, 0.95)
		sun.light_angular_distance = 0.0
		sun.shadow_opacity = 0.5
		env.ambient_light_energy = 1.0
		env.tonemap_exposure = 1.35
		env.fog_light_color = Color(0.60, 0.62, 0.65)
		env.fog_density = 6.0e-5
		env.fog_aerial_perspective = 0.3
	else:
		sun.visible = true
		sun.shadow_opacity = 1.0
		sun.look_at_from_position(Vector3.ZERO, Vector3(-1,-0.38,-0.35))
		var mat := PhysicalSkyMaterial.new()
		mat.turbidity = 2.2
		mat.rayleigh_coefficient = 2.0
		mat.mie_coefficient = 0.004
		mat.mie_eccentricity = 0.8
		mat.sun_disk_scale = 1.0
		# The world below the horizon is snow in sun: it is what lights the underside of things.
		mat.ground_color = Color(0.62, 0.66, 0.74)
		mat.energy_multiplier = 3.4
		sky.sky_material = mat
		sun.light_color = Color(1.0, 0.93, 0.82)   # a 28 degree sun through 2.1 air masses
		sun.light_energy = 4.2
		sun.light_angular_distance = 0.53
		env.ambient_light_energy = 1.0
		env.tonemap_exposure = 0.8
		env.fog_light_color = Color(0.62, 0.72, 0.86)
		env.fog_density = 1.4e-5
		env.fog_aerial_perspective = 0.9


func _facades(scene: Node3D, light: String) -> void:
	var facade := ShaderMaterial.new()
	facade.shader = load(DIR + "facade.gdshader")
	facade.set_shader_parameter("interiors", 1.0)
	# By day one room in twenty has a light on and it barely shows; at dusk most flats and many office floors do.
	facade.set_shader_parameter("lit_fraction", {"morning": 0.05, "dusk": 0.30, "overcast": 0.18}[light])
	facade.set_shader_parameter("lit_energy", {"morning": 0.12, "dusk": 1.5, "overcast": 0.25}[light])
	var old: Shader = load("res://shaders/building.gdshader")
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var m := mi.material_override as ShaderMaterial
		if m and m.shader == old:
			mi.material_override = facade

# The map's snow surface (scripts/snow_surface.gd), dressing every terrain pixel as this study did before the
# snow_mask, whatever the graphics preset: it attaches one on Low and Medium, where seattle.gd doesn't, and pins it so
# Settings leaves it be. When this node leaves, the map's parameters go back on and the pin comes off, and a surface this
# study attached goes too unless the preset now wants one.
func _snow(scene: Node3D, light: String) -> void:
	if snow == null:
		brought_snow = scene.get_node_or_null(SnowSurface.NODE) == null
		snow = SnowSurface.attach(scene)
		map_snow = snow.params.duplicate()
		snow.pinned = true  # the study wears the snow on Low and Medium too: Settings leaves a pinned surface be
	snow.apply_light(light)
	snow.set_light_params({"pr_everywhere": 1.0})
	await scene.get_tree().process_frame  # the frame this step has always taken: the ride starts on the same tick

func _exit_tree() -> void:
	if is_instance_valid(snow):
		snow.pinned = false
		snow.set_light_params(map_snow)
		if brought_snow and not _preset_wants_snow(snow):
			# The map is in the middle of letting this node go, and can't let another go until it has.
			_detach_snow.call_deferred(snow)
	if is_instance_valid(flakes):
		flakes.queue_free()
	if is_instance_valid(map_light):
		map_light.release.call_deferred()  # once this node has gone: the map's own light, as the settings have it

static func _preset_wants_snow(surface: Node) -> bool:
	var settings := surface.get_node_or_null("/root/Settings") if surface.is_inside_tree() else null
	return settings != null and settings.wants_snow_surface(settings.values)

# Static, since the study may be gone by now. So may the surface, with its map or by a preset change; or it may be wanted again.
static func _detach_snow(surface) -> void:
	if is_instance_valid(surface) and surface.is_inside_tree() and not surface.pinned and not _preset_wants_snow(surface):
		SnowSurface.detach(surface.get_parent())
