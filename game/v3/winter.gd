extends Node3D
const DIR := "res://v3/"
## Sunset on the game's date (20 February, Seattle): azimuth 254 degrees true (NOAA solar calculator),
## as a direction in the Godot frame (x east, z south).
const SUNSET_DIR := Vector3(-0.961, 0.0, 0.276)

var rider
var terrain
var tracks := MultiMesh.new()
var previous := Vector3.INF
var edges := [Vector3.INF, Vector3.INF]
var spray := CPUParticles3D.new()

func setup(city, course, stage: int, light: String) -> void:
	rider = city.get_node("Ride").rider
	terrain = city.get_node("Terrain3D")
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
	if stage >= 2:
		var street = preload("res://v3/street.gd").new()
		add_child(street)
		street.build(course, terrain, stage >= 3 and light == "dusk")
	if stage >= 3 and light == "overcast":
		var flakes := CPUParticles3D.new()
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

func _tracks() -> void:
	var groove := BoxMesh.new()
	groove.size = Vector3(0.105,0.018,1)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("97aecb")
	groove.material = mat
	tracks.transform_format = MultiMesh.TRANSFORM_3D
	tracks.mesh = groove
	tracks.instance_count = 12000
	tracks.visible_instance_count = 0
	var trail := MultiMeshInstance3D.new()
	trail.multimesh = tracks
	add_child(trail)
	spray.mesh = _grain(0.055)
	spray.amount = 96
	spray.lifetime = 0.46
	spray.direction = Vector3.UP
	spray.spread = 65
	spray.initial_velocity_min = 1.5
	spray.initial_velocity_max = 4
	spray.emitting = false
	add_child(spray)

func _physics_process(_delta: float) -> void:
	if not is_instance_valid(rider) or not spray.is_inside_tree():
		return
	var p: Vector3 = rider.global_position
	spray.global_position = p
	spray.emitting = rider.on_snow and absf(rider.steer) > 0.1 and rider.velocity.length() > 4
	if not rider.on_snow or rider.on_water:
		previous = Vector3.INF
		edges.fill(Vector3.INF)
		return
	var step := p - previous
	if step.length() < 0.22:
		return
	if step.length() > 2.0:
		edges.fill(Vector3.INF)
	var right: Vector3 = rider.heading.cross(Vector3.UP).normalized()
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
		basis.z *= d.length() + 0.04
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
	sun.light_bake_mode = Light3D.BAKE_DYNAMIC
	if light == "dusk":
		var mat := ShaderMaterial.new()
		mat.shader = load(DIR + "dusk_sky.gdshader")
		mat.set_shader_parameter("sunset_dir", SUNSET_DIR)
		mat.set_shader_parameter("energy", 0.42)
		sky.sky_material = mat
		# The twilight arch as a light: weak, warm, from 7 degrees over the sunset.
		sun.look_at_from_position(Vector3.ZERO, -(SUNSET_DIR + Vector3(0.0, 0.12, 0.0)).normalized())
		sun.light_color = Color(1.0, 0.62, 0.38)
		sun.light_energy = 0.0
		sun.visible = false   # the arch is too broad to cast the sharp shadows a DirectionalLight3D gives
		sun.light_angular_distance = 0.0
		env.ambient_light_energy = 1.0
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

func _snow(scene: Node3D, light: String) -> void:
	var tm = terrain.material
	tm.shader_override_enabled = true
	await scene.get_tree().process_frame
	var generated: Shader = tm.shader_override
	var code := generated.code
	var cut := code.find("void fragment()")
	var tail := "\tNORMAL_MAP_DEPTH = mat.normal_map_depth;"
	if cut < 0 or code.find(tail) < 0:
		push_error("photoreal: Terrain3D's shader has changed; the snow splice finds no anchor")
		return
	code = code.replace(tail, tail + """
	// photoreal look: the snow's surface (snow.gdshaderinc)
	pr_wpos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	pr_footprint = sqrt(length(dFdx(pr_wpos)) * length(dFdy(pr_wpos)));
	NORMAL = normalize(NORMAL - mat3(VIEW_MATRIX) * pr_snow_bump(pr_wpos, pr_footprint));
	ROUGHNESS = 0.7;
	SPECULAR = 0.3;
""")
	cut = code.find("void fragment()")
	code = code.insert(cut, "#include \"%ssnow.gdshaderinc\"\n\n" % DIR)
	code += "\n#include \"%ssnow_light.gdshaderinc\"\n" % DIR
	var spliced := Shader.new()
	spliced.code = code
	tm.shader_override = spliced
	tm.set_shader_param("pr_glint", {"morning": 1.0, "dusk": 0.07, "overcast": 0.1}[light])
	tm.set_shader_param("pr_micro", 1.0)
	tm.set_shader_param("pr_sss", Color(0.55, 0.78, 1.0))
