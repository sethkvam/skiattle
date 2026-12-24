extends Node
## The player's tracks and powder on Seattle's and the ski areas' snow (tasks V11, V16).
##
## Each physics tick, after the rider's own (`process_physics_priority`), reads the rider and lays what the planks cut
## since the last one: two grooves behind skis, one as wide as the plank behind a board. It writes nothing to the rider
## or the ride, so a ride is the same with and without it (the `snow_contact_same` step of tools/validate.sh).
##
## The grooves are the instances of one MultiMesh of `MAX_CUTS`, used as a ring: past the last slot the oldest cut is
## overwritten. Each lies on the plane the rider stands on (`global_position`, `ground_normal`), so tracks follow bridges,
## piers, roofs and built features, and on the terrain where that is within a hand of the plane.
##
## `ride_setup.gd` attaches one to every map's `Ride` node. It draws while the graphics settings want the snow
## surface (`Settings.wants_snow_surface()`: every preset but Low) and frees its meshes and particles when they don't. Rivals,
## ghosts and other players leave no tracks.
##
## The powder is lit by the map's own sun and sky (`shaders/powder.gdshader`, task V19).

const Rider = preload("res://scripts/rider.gd")
const RiderFigure = preload("res://scripts/rider_figure.gd")

## Emitted for each groove laid: its slot in the ring, 0 for the left ski or the board and 1 for the right ski, where it
## lies, and how far its floor is widened a side (m). Headless Godot keeps no MultiMesh data, so the test reads this.
signal laid(slot: int, lane: int, at: Transform3D, spread: float)

## Node name under `Ride`.
const NODE := "SnowContact"
## Grooves kept, V3's count: 1.3 km of a pair of skis' track at the shortest step, 2.6 km of a board's.
const MAX_CUTS := 12000
## Shortest groove laid (m). At 60 ticks a second a rider over 13 m/s lays one a tick, as long as the tick's travel.
const STEP_M := 0.22
## A move over this in one tick (m) is a jump to somewhere else, not riding: 120 m/s.
const BREAK_M := 2.0
## A step that leaves the plane of the snow by more than this (m) is a curb or a ledge: the track starts again past it.
const MAX_RISE_M := 0.1
## And over something built, by more than this share of its length: a banked turn's strips meet at up to 30 degrees.
const MOST_FOLD := 0.5
## Height of a groove's floor over the snow (m), V3's: its outer edges are 0.026 m lower, just under the surface.
const LIFT_M := 0.025
## Width of the plank the groove mesh is drawn for (m): rider_profile.gd's ski.
const SKI_WIDTH_M := 0.09
## Half the width of that groove's floor and lips (m), the crests of groove_mesh()'s profile: shaders/groove.gdshader moves
## them out by the spread. How far a groove runs on past its step (m), so that the next one leaves no gap on the outside of
## a turn: V3's for a ski's, and as much more for a wider floor, whose edge swings further.
const FLOOR_HALF_M := 0.074
const OVERLAP_M := 0.025
## Most a step's end is mitred: the tangent of half the turn to the next one.
const MOST_MITRE := 0.5
## The planks that cut one track, and their widths (m) in rider_figure.gd's build(). `plank_size` is the skis' alone.
const BOARD_WIDTH_M := {"snowboard": 0.25, "splitboard": 0.25, "snowskate": 0.216}
## Farther than this over the terrain (m), the snow underfoot lies on something else.
const OFF_GROUND_M := 0.5
## Ticks after the rider (0) and before the sound (1000).
const PRIORITY := 900
## The sky's light that a rider standing on the snow keeps off it: how dark it is under the boots, the size (m) of the patch
## across, up and along the planks, and the seconds it takes to go and come back with a jump.
const SHADE := 0.75
const SHADE_M := Vector3(1.5, 0.7, 2.3)
const SHADE_FADE_S := 0.12
## The share of the rider's own speed that thrown snow keeps, by eye from film of skiers: it hangs beside them and falls
## behind, and doesn't stand in the air where they were. How wide a plume opens round the way it is thrown (degrees).
const CARRIED := 0.45
const PLUME_SPREAD := 26.0
## How far over the snow the middle of the rider's back is, which the thrown snow keeps in sight.
const BACK_M := 1.05

## The rider followed, and its Ride node (null in a test that has none).
var rider: Node
var ride: Node
## The map's Terrain3D node, whose paint says what the planks run over, or null.
var ground: Node
## True while something else draws the tracks: the V3 study (v3/winter.gd), which lays its own.
var stood_down := false:
	set(on):
		stood_down = on
		_refresh()
## The tracks, null while the settings turn them off.
var trail: MultiMeshInstance3D
## A plume for each lane, then the burst a landing throws up.
var plumes: Array[CPUParticles3D] = []
var burst: CPUParticles3D
## The soft shade under the rider, which no sun casts: at dusk and under cloud nothing else holds them to the snow.
var shade: Decal

var _powder: Array[CPUParticles3D] = []  # the plumes and the burst together
var _puffs: ShaderMaterial               # what they wear, which is told where the rider is
var _settings: Node
var _head := 0                  # the slot the next groove takes
var _bounds := AABB()           # round every groove so far, for culling
var _foot := Vector3.INF        # where the last grooves ended, INF after a break
var _normal := Vector3.UP       # the snow there
var _tips: Array[Vector3] = [Vector3.INF, Vector3.INF]
var _last := PackedInt32Array([-1, -1])                 # each lane's newest slot, -1 after a break
var _last_way: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]   # the way it runs
var _last_data: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # its spread, the mitre at its foot, and whether it lies on something built
var _at := Vector3.INF          # the rider last tick
var _clock := 0.0
var _profile: Resource
var _landings := 0
var _state := -1
var _clean := true              # nothing laid or thrown since forget()


## Adds the tracks to `on_ride` once its rider exists, and returns the node.
static func attach(on_ride: Node) -> Node:
	var contact: Node = load("res://scripts/snow_contact.gd").new()
	contact.name = NODE
	contact.ride = on_ride
	contact.rider = on_ride.rider
	contact.ground = on_ride.get_parent().get_node_or_null("Terrain3D")
	on_ride.add_child(contact)
	return contact


## True while there are tracks to lay.
func is_on() -> bool:
	return trail != null


## Takes every track off the snow, and what forget() does.
func clear() -> void:
	forget()
	_head = 0
	_bounds = AABB()
	if trail:
		trail.multimesh.visible_instance_count = 0


## Ends the track here and takes the powder out of the air: the next groove starts wherever the rider next meets the snow.
func forget() -> void:
	_lift()
	if _clean:
		return
	_clean = true
	for p in _powder:
		p.restart()  # drops the particles in flight, and starts it emitting
		p.emitting = false


## Whether planks are cutting snow: on it, and not on water, in a crash, a grind, a wall ride, the tick of a jump's pop
## or hidden (on foot, in the helicopter).
static func in_contact(r: Node) -> bool:
	return r.visible and r.on_snow and not (r.on_water or r.sunk or r.fallen or r.wall_riding or r.grinding or r._launched)


func _enter_tree() -> void:
	process_physics_priority = PRIORITY
	_settings = get_node_or_null("/root/Settings")
	if _settings:
		_settings.changed.connect(_refresh)
	_refresh()


func _exit_tree() -> void:
	if is_instance_valid(_settings):
		_settings.changed.disconnect(_refresh)
	_settings = null
	_take_down()


func _physics_process(_delta: float) -> void:
	if not is_on() or not is_instance_valid(rider):
		return
	if ride:
		if ride.state != _state and ride.state == ride.State.COUNT:
			clear()  # a run, a stage or a free-ride starts on fresh snow; a respawn within one keeps the tracks
		_state = ride.state
	follow(not rider.is_physics_processing())


## Lays what the rider cut since the last call. `held` is a rider whose physics is stopped (paused, in the menu, on foot):
## the powder hangs where it is until it goes on.
func follow(held := false) -> void:
	var p: Vector3 = rider.global_position
	# place() starts the rider's clock again. A held rider that moved was carried: a lift, a walk, the helicopter.
	if rider.clock < _clock or rider.profile != _profile or not rider.visible or (held and p != _at) or not p.distance_to(_at) < BREAK_M:
		forget()
	_at = p
	_clock = rider.clock
	_profile = rider.profile
	for e in _powder:
		e.speed_scale = 0.0 if held else 1.0
	if held:
		return
	_shade_under(p)
	_puffs.set_shader_parameter(&"body", Vector4(p.x, p.y + BACK_M, p.z, 1.0))
	var landed: bool = rider.landings.size() > _landings
	_landings = rider.landings.size()
	if not in_contact(rider):
		_lift()
		for plume in plumes:
			plume.emitting = false
		return
	_clean = false
	var n: Vector3 = rider.ground_normal
	var ahead: Vector3 = (rider.heading - n * rider.heading.dot(n)).normalized()
	var right := ahead.cross(n)
	# The body's round end meets a slope beside the soles, not under them, and rides its safe margin over the snow.
	var foot: Vector3 = p + Vector3.UP * Rider.RADIUS - n * (Rider.RADIUS + rider.safe_margin)
	# V3's rules: how fast, and how hard the edges work, each 0 to 1.
	var pace := smoothstep(2.0, 27.0, rider.velocity.length())
	var slip: float = rider.velocity.dot(right)
	var work := 1.0 if rider.brake else clampf(absf(slip) * 0.24 + absf(rider.steer) * 0.7, 0.0, 1.0)
	var board: bool = BOARD_WIDTH_M.has(rider.profile.kind)
	var width: float = BOARD_WIDTH_M[rider.profile.kind] if board else rider.profile.plank_size.x
	_throw(foot, n, ahead, right, pace, slip, work, width if board else 0.0)
	if landed:
		_land(foot, n, rider.landings[-1].efh)
	if _foot.is_finite() and foot.distance_to(_foot) < STEP_M:
		return
	foot += n * LIFT_M
	var size := Vector2(0.9 + 0.26 * work, 0.85 + 0.55 * pace * work)
	for lane in 1 if board else 2:
		var tip := _on_ground(foot if board else foot + right * (RiderFigure.SKI_X * _side(lane)), n)
		if _tips[lane].is_finite():
			_cut(lane, _tips[lane], tip, (_normal + n).normalized(), size, (width - SKI_WIDTH_M) / 2.0)
		_tips[lane] = tip
	_foot = foot - n * LIFT_M
	_normal = n


func _shade_under(p: Vector3) -> void:
	var down: float = 1.0 if rider.visible and rider.on_snow and not (rider.on_water or rider.sunk) else 0.0
	shade.albedo_mix = move_toward(shade.albedo_mix, down * SHADE, SHADE / SHADE_FADE_S * get_physics_process_delta_time())
	shade.visible = shade.albedo_mix > 0.0
	var n: Vector3 = rider.ground_normal
	var ahead: Vector3 = rider.heading - n * rider.heading.dot(n)
	if ahead.length() > 0.01:
		shade.global_transform = Transform3D(Basis.looking_at(ahead, n), p)


# -1 for the left ski, 1 for the right.
static func _side(lane: int) -> float:
	return -1.0 if lane == 0 else 1.0


# Ends the track: no groove joins the snow left to the snow met next.
func _lift() -> void:
	_foot = Vector3.INF
	_last.fill(-1)
	_tips.fill(Vector3.INF)


func _cut(lane: int, from: Vector3, to: Vector3, up: Vector3, size: Vector2, spread: float) -> void:
	var d := to - from
	var built := _off_ground((from + to) * 0.5)
	if d.length() < 0.01 or absf(d.dot(up)) > (maxf(MAX_RISE_M, d.length() * MOST_FOLD) if built else MAX_RISE_M):
		return
	var basis := Basis.looking_at(d, up)
	basis.x *= size.x
	basis.y *= size.y
	basis.z *= d.length() + OVERLAP_M * (FLOOR_HALF_M + spread) / FLOOR_HALF_M
	var at := Transform3D(basis, (from + to) * 0.5)
	var tracks := trail.multimesh
	tracks.set_instance_transform(_head, at)
	# Mitre this step to the last one of its lane: each end turns by half the angle between them.
	var turn := 0.0
	if _last[lane] >= 0:
		var along := d.normalized()
		var before := (_last_way[lane] - up * _last_way[lane].dot(up)).normalized()
		turn = clampf(tan(before.signed_angle_to(along, -up) * 0.5), -MOST_MITRE, MOST_MITRE)
		tracks.set_instance_custom_data(_last[lane], Color(_last_data[lane].x, _last_data[lane].y, turn, _last_data[lane].z))
	tracks.set_instance_custom_data(_head, Color(spread, turn, 0.0, float(built)))
	tracks.set_instance_color(_head, _paint((from + to) * 0.5))
	_last[lane] = _head
	_last_way[lane] = d.normalized()
	_last_data[lane] = Vector3(spread, turn, float(built))
	tracks.visible_instance_count = maxi(tracks.visible_instance_count, _head + 1)
	if not (_bounds.has_point(from) and _bounds.has_point(to)):
		# Set by hand, or the renderer goes through all 12,000 for it each frame one is laid.
		_bounds = (AABB(from, Vector3.ZERO) if _bounds.size == Vector3.ZERO else _bounds).expand(from).expand(to).grow(64.0)
		tracks.custom_aabb = _bounds
	laid.emit(_head, lane, at, spread)
	_head = (_head + 1) % MAX_CUTS


# `tip`, moved to stand as far over what is under it as over the plane the rider stands on, whose normal is `n`: beside the rider
# the snow can be a hand higher. Over the terrain that is the height it is drawn at, and over a roof, a deck or a banked turn the
# face the ray meets.
func _on_ground(tip: Vector3, n: Vector3) -> Vector3:
	if not is_instance_valid(ground):
		return tip
	var reach := n * 2.0 * MAX_RISE_M
	var under := PhysicsRayQueryParameters3D.create(tip + reach, tip - reach, rider.collision_mask, [rider.get_rid()])
	var met: Dictionary = rider.get_world_3d().direct_space_state.intersect_ray(under)
	if met.is_empty():
		return tip
	if met.collider != ground:
		return met.position + n * LIFT_M
	var off := _drawn_height(tip) + LIFT_M - tip.y
	return tip + Vector3.UP * off if absf(off) < MAX_RISE_M else tip


# The height the terrain is drawn at. `get_height` blends a square's four corners into a curved sheet, where the mesh is two flat
# triangles that meet along the line from the lowest x and z to the highest: on a hump the two are a hand apart.
func _drawn_height(at: Vector3) -> float:
	var step: float = ground.vertex_spacing
	var corner := Vector3(floorf(at.x / step), 0.0, floorf(at.z / step)) * step
	var x := (at.x - corner.x) / step
	var z := (at.z - corner.z) / step
	var near: float = ground.data.get_height(corner)
	var far: float = ground.data.get_height(corner + Vector3(step, 0.0, step))
	var side: float = ground.data.get_height(corner + (Vector3(step, 0.0, 0.0) if x > z else Vector3(0.0, 0.0, step)))
	return near + (side - near) * maxf(x, z) + (far - side) * minf(x, z)


# Whether `at` is on a roof, a bridge or a built feature, and not on the ground.
func _off_ground(at: Vector3) -> bool:
	return not is_instance_valid(ground) or not absf(ground.data.get_height(at) - at.y) < OFF_GROUND_M


# What the ground at `at` is painted (linear, blended between the painted points as the terrain's shader does it), so that the
# cut stops where swept brick or the forest floor shows. White, which is snow, on a roof, a bridge or a built feature.
func _paint(at: Vector3) -> Color:
	if _off_ground(at):
		return Color.WHITE
	var step: float = ground.vertex_spacing
	var corner := Vector3(floorf(at.x / step), 0.0, floorf(at.z / step)) * step
	var x := (at.x - corner.x) / step
	var row := func(z: float) -> Color:
		var from: Color = ground.data.get_color(corner + Vector3(0.0, 0.0, z)).srgb_to_linear()
		return from.lerp(ground.data.get_color(corner + Vector3(step, 0.0, z)).srgb_to_linear(), x)
	return row.call(0.0).lerp(row.call(step), (at.z - corner.z) / step)


# The plumes off the planks' tails. V3's rules for each ski's; a board (`board_m` wide, 0 for skis) throws one, off the
# edge it slides towards.
func _throw(foot: Vector3, n: Vector3, ahead: Vector3, right: Vector3, pace: float, slip: float, work: float, board_m: float) -> void:
	for lane in plumes.size():
		var plume := plumes[lane]
		plume.emitting = pace > 0.01 and (lane == 0 or board_m == 0.0)
		if not plume.emitting:
			continue
		var side := clampf(slip, -1.0, 1.0) if board_m > 0.0 else _side(lane)
		var force := pace * (0.21 + work * (1.0 if board_m > 0.0 else clampf(0.75 + side * slip * 0.15, 0.4, 1.0)))
		plume.global_position = foot + right * side * (board_m / 2.0 if board_m > 0.0 else RiderFigure.SKI_X) - ahead * 0.38 + n * 0.06
		var out := (right * side * (0.44 + force) + n * 0.8).normalized()
		var least := 0.55 + force * 1.5
		var most := 1.0 + force * 3.6
		var with_rider: Vector3 = rider.velocity * CARRIED
		var middle := with_rider + out * (least + most) * 0.5
		plume.direction = middle.normalized()
		plume.initial_velocity_min = (with_rider + out * least).length()
		plume.initial_velocity_max = (with_rider + out * most).length()
		plume.spread = rad_to_deg(atan2((least + most) * 0.5 * tan(deg_to_rad(PLUME_SPREAD)), middle.length()))
		plume.scale_amount_min = 0.025 + force * 0.07
		plume.scale_amount_max = 0.09 + force * 0.42


# The burst a landing throws up, by its equivalent fall height: full at the height the rider crashes from. The sizes are
# choices.
func _land(foot: Vector3, n: Vector3, efh: float) -> void:
	var hit := clampf(efh / Rider.EFH_CRASH, 0.1, 1.0)
	burst.global_position = foot + n * 0.06
	burst.direction = n
	burst.initial_velocity_min = 0.6 + hit
	burst.initial_velocity_max = 1.2 + hit * 3.4
	burst.scale_amount_min = 0.04 + hit * 0.08
	burst.scale_amount_max = 0.12 + hit * 0.42
	burst.restart()


# Puts the tracks up or takes them down, as the settings and `stood_down` have it.
func _refresh() -> void:
	if not is_inside_tree():
		return
	var want: bool = not stood_down and _settings != null and _settings.wants_snow_surface(_settings.values)
	if want and not is_on():
		_put_up()
	elif not want:
		_take_down()


func _put_up() -> void:
	var tracks := MultiMesh.new()
	tracks.transform_format = MultiMesh.TRANSFORM_3D
	tracks.use_custom_data = true
	tracks.use_colors = true
	tracks.mesh = track_mesh()
	tracks.instance_count = MAX_CUTS
	trail = MultiMeshInstance3D.new()
	trail.name = "Tracks"
	trail.multimesh = tracks
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # 3 cm lips, drawn again in each shadow cascade
	add_child(trail)
	var puff := puff_mesh()
	_puffs = puff.material
	for lane in 2:
		plumes.append(_emitter("Plume%d" % lane, puff, 110, 0.62, PLUME_SPREAD, 11 + lane))
	burst = _emitter("Burst", puff, 170, 1.0, 65.0, 13)
	burst.one_shot = true
	burst.explosiveness = 0.9
	_powder.assign(plumes + [burst])
	shade = _shade_patch()
	add_child(shade)
	_landings = rider.landings.size() if is_instance_valid(rider) else 0
	_at = Vector3.INF
	clear()


func _take_down() -> void:
	for node in [trail, burst, shade] + plumes:
		if is_instance_valid(node):
			node.free()
	trail = null
	burst = null
	shade = null
	plumes.clear()
	_powder.clear()
	_clean = true
	clear()


static func _shade_patch() -> Decal:
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1.0, 0.5)
	soft.width = 128
	soft.height = 128
	soft.gradient = Gradient.new()
	soft.gradient.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	soft.gradient.colors = PackedColorArray([1.0, 0.74, 0.32, 0.08, 0.0].map(func(a: float) -> Color: return Color(0.02, 0.03, 0.06, a)))
	var patch := Decal.new()
	patch.name = "Shade"
	patch.texture_albedo = soft
	patch.size = SHADE_M
	patch.upper_fade = 0.6
	patch.lower_fade = 0.3
	patch.albedo_mix = 0.0
	return patch


func _emitter(what: String, puff: Mesh, amount: int, lifetime: float, spread: float, fixed_seed: int) -> CPUParticles3D:
	var p := powder_emitter(puff, amount, lifetime, spread)
	p.name = what
	p.use_fixed_seed = true  # otherwise each restart() draws its seed from the game's own random numbers
	p.seed = fixed_seed
	# The air holds crystals this small back within a metre or two, and they come down slower than they went up.
	p.gravity = Vector3.DOWN * 5.0
	p.damping_min = 1.5
	p.damping_max = 4.5
	p.color_ramp.offsets = PackedFloat32Array([0.0, 0.12, 1.0])
	p.color_ramp.colors = PackedColorArray([Color(1, 1, 1, 0.12), Color(1, 1, 1, 0.42), Color(1, 1, 1, 0)])
	add_child(p)
	return p


## An emitter of `amount` puffs that live `lifetime` seconds, off until told. World-space particles stay behind the
## planks when the rider changes direction.
static func powder_emitter(puff: Mesh, amount: int, lifetime: float, spread: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = puff
	p.amount = amount
	p.lifetime = lifetime
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.spread = spread
	p.gravity = Vector3.DOWN * 9.8
	p.color_ramp = Gradient.new()
	p.color_ramp.colors = PackedColorArray([Color(0.85, 0.93, 1, 0.27), Color(0.77, 0.88, 1, 0)])
	p.emitting = false
	return p


## The quad each puff is drawn on.
static func puff_mesh() -> Mesh:
	var puff := QuadMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/powder.gdshader")
	puff.material = mat
	return puff


## The V3 study's (v3/winter.gd) powder: a soft-edged quad that faces the camera, in V3's colours whatever the light.
static func powder_mesh() -> Mesh:
	var puff := QuadMesh.new()
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var falloff := GradientTexture2D.new()
	falloff.fill = GradientTexture2D.FILL_RADIAL
	falloff.fill_from = Vector2(0.5, 0.5)
	falloff.fill_to = Vector2(1, 0.5)
	falloff.gradient = Gradient.new()
	falloff.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	mat.albedo_texture = falloff
	puff.material = mat
	return puff


## One metre of a track along z: the flat card shaders/snow_track.gdshader draws the cut on, which gives it its width too.
static func track_mesh() -> ArrayMesh:
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	strip.set_normal(Vector3.UP)
	for corner: Vector3 in [Vector3(-0.129, 0, 0.5), Vector3(-0.129, 0, -0.5), Vector3(0.129, 0, 0.5), Vector3(0.129, 0, -0.5)]:
		strip.add_vertex(corner)
	for index in [0, 1, 2, 2, 1, 3]:
		strip.add_index(index)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/snow_track.gdshader")
	strip.set_material(mat)
	return strip.commit()


## The V3 study's groove (v3/winter.gd), one metre of it along z: a low centre and two uneven shoulders, 16 vertices and 14 triangles. The floor
## rides just over the snow, so the cut reads without changing terrain heights or collision.
static func groove_mesh() -> ArrayMesh:
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile := [Vector2(-0.12, -0.026), Vector2(-0.074, 0.027),
		Vector2(-0.047, 0.005), Vector2(-0.031, 0), Vector2(0.032, 0),
		Vector2(0.05, 0.008), Vector2(0.075, 0.03), Vector2(0.12, -0.026)]
	var shades := ["afc5de", "eff6ff", "799abc", "6586ac", "89a9c7", "bbd4ea", "f4f9ff", "b3cce2"]
	for i in profile.size():
		for z in [-0.5, 0.5]:
			strip.set_color(Color(shades[i]))
			strip.add_vertex(Vector3(profile[i].x, profile[i].y, z))
		if i > 0:
			var k := 2 * i
			for index in [k-2, k, k-1, k-1, k, k+1]:
				strip.add_index(index)
	strip.generate_normals()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/groove.gdshader")
	strip.set_material(mat)
	return strip.commit()
