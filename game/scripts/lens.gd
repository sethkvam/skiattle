extends CompositorEffect
## What stands between the map and the picture of it (task V19): contact shadows before the scene is lit, then the air's
## haze and the motion blur over what was drawn, each a compute shader on the renderer's own buffers.
##
## `scripts/city_light.gd` makes one compositor per map with two of these on it: one `STAGE_CONTACT`, run between the depth
## prepass and the lighting, and one `STAGE_AIR`, run once everything is drawn and before anti-aliasing, bloom, exposure and
## the film curve. Both read one block of numbers (`shaders/lens_frame.glslinc`), packed here each frame.
##
## The contact shadows go to the materials as the global shader texture `contact_shadow` (`project.godot`), which stays white
## when there is no sun, on the presets without them, and on a renderer that has no RenderingDevice.

const STAGE_CONTACT := 0
const STAGE_AIR := 1
const FILES := {
	"contact": "res://shaders/contact_shadow.glsl",
	"air": "res://shaders/air.glsl",
	"tiles": "res://shaders/blur_tiles.glsl",
	"blur": "res://shaders/motion_blur.glsl",
}
const CONTEXT := &"skiattle_lens"
const TILE_PX := 20
const TEXTURE_USE := RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT \
		| RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
## Seconds the shutter is open, whatever the frame rate: 180 degrees at 72 frames a second, so that a slope a skier reads stays
## readable at speed.
const SHUTTER_S := 1.0 / 144.0
## The most of a frame's own travel a streak covers, so that a high frame rate doesn't draw several frames' worth.
const MOST_TRAVEL := 1.2
## Lamps the air shows the light of at once, and what a metre of it sends on to the eye of the light of one, by colour. The ice in
## the air is thicker here than the haze over the city, which a lamp 200 m off would hardly show in: a choice by eye.
const MOST_LAMPS := 24
const LAMP_LIGHT := Vector3(0.0080, 0.0056, 0.0030)

## What `city_light.gd` sets for the light and the preset. Radiances are the scene's own.
var toward_sun := Vector3.UP
var sun_colour := Color.BLACK
var sun_up := true            # false: no sun to cast a contact shadow
var rim := PackedColorArray() # the horizon's 32 colours, clockwise from the sun
var haze_per_m := 2.0e-5      # extinction of the haze at sea level
var air_per_m := 1.4e-5       # and of clear air, in blue
var haze_height := 1000.0     # m over which each thins to 1/e
var air_height := 8000.0
var sea_level := 0.0
var sun_in_haze := 0.35
var sun_glow := 0.76
var contact_reach := 1.0
var motion_blur := 1.0        # 0 turns it off
var vignette := 0.16
var longest_blur_px := 28.0
var lit_by_lamps := false     # the street lamps have a halo in the air
## The street lamps nearest the camera, four numbers each: where it is and how bright beside `LAMP_LIGHT`. `street_detail.gd` keeps it.
static var lamps := PackedFloat32Array()
## Reads the shaders' text off the disk and not their import: for trying a change out while the game runs.
var from_text := false

var _stage := STAGE_AIR
var _rd: RenderingDevice
var _pipes := {}
var _shaders := {}
var _frame: RID
var _nearest: RID
var _linear: RID
var _prev_clip := Projection.IDENTITY
var _last_ms := 0
var _n := 0
var _drawn: RID               # the contact shadows, and those they replaced: [RID, when]
var _drawn_size := Vector2i.ZERO
var _spent := []
static var _contact: Texture2DRD
static var _white: ImageTexture


func _init(stage := STAGE_AIR) -> void:
	_stage = stage
	if stage == STAGE_CONTACT:
		effect_callback_type = EFFECT_CALLBACK_TYPE_PRE_OPAQUE
	else:
		effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
		access_resolved_color = true
		needs_motion_vectors = true
	access_resolved_depth = true
	_rd = RenderingServer.get_rendering_device()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd:
		if _drawn.is_valid() and _contact and _contact.texture_rd_rid == _drawn:
			no_contact()
			_contact = null
		for rid in _shaders.values() + [_frame, _nearest, _linear, _drawn] + _spent.map(func(s: Array) -> RID: return s[0]):  # a pipeline goes with its shader
			if rid is RID and rid.is_valid():
				_rd.free_rid(rid)


## Whether this renderer can run it at all.
static func works() -> bool:
	return RenderingServer.get_rendering_device() != null


## Puts plain white on the materials' `contact_shadow`: nothing in shadow.
static func no_contact() -> void:
	if _white == null:
		var one := Image.create(1, 1, false, Image.FORMAT_L8)
		one.fill(Color.WHITE)
		_white = ImageTexture.create_from_image(one)
	RenderingServer.global_shader_parameter_set(&"contact_shadow", _white)


func again() -> void:
	from_text = true
	for name in _shaders:
		_rd.free_rid(_shaders[name])
	_shaders.clear()
	_pipes.clear()


func _pipe(name: String) -> RID:
	if _pipes.has(name):
		return _pipes[name]
	var spirv: RDShaderSPIRV
	if from_text:
		var source := RDShaderSource.new()
		source.source_compute = FileAccess.get_file_as_string(FILES[name]).replace("#[compute]", "").replace(
				"#include \"lens_frame.glslinc\"", FileAccess.get_file_as_string("res://shaders/lens_frame.glslinc")).strip_edges()
		spirv = _rd.shader_compile_spirv_from_source(source)
		if spirv.compile_error_compute != "":
			push_error("lens: %s: %s" % [name, spirv.compile_error_compute])
	else:
		spirv = load(FILES[name]).get_spirv()
	_shaders[name] = _rd.shader_create_from_spirv(spirv)
	_pipes[name] = _rd.compute_pipeline_create(_shaders[name])
	return _pipes[name]


func _sampler(filter: RenderingDevice.SamplerFilter) -> RID:
	var state := RDSamplerState.new()
	state.min_filter = filter
	state.mag_filter = filter
	return _rd.sampler_create(state)


func _render_callback(_type: int, data: RenderData) -> void:
	var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
	var scene := data.get_render_scene_data()
	if _rd == null or buffers == null or scene == null or rim.size() != 32:
		return
	var size := buffers.get_internal_size()
	if size.x < 8 or size.y < 8:
		return
	if not _nearest.is_valid():
		_nearest = _sampler(RenderingDevice.SAMPLER_FILTER_NEAREST)
		_linear = _sampler(RenderingDevice.SAMPLER_FILTER_LINEAR)
	_n += 1
	var cam := scene.get_cam_transform()
	var lens := _upright(scene.get_cam_projection())
	_pack(cam, lens, size)
	if _stage == STAGE_CONTACT:
		_contact_shadows(buffers, size)
	else:
		_air_and_blur(buffers, size)
	_prev_clip = lens * Projection(cam.affine_inverse())


# The projection as the camera has it: the renderer hands over one with y down and this frame's anti-aliasing offset in it.
static func _upright(lens: Projection) -> Projection:
	if lens.y.y < 0.0:
		for column in 4:
			lens[column].y = -lens[column].y
	lens.z.x = 0.0
	lens.z.y = 0.0
	return lens


# How near and how far it sees. The renderer's depth runs from 1 at the near plane to 0 at the far one, which leaves
# near over far, a millionth here, where a plain projection has -1.
static func _reach(lens: Projection) -> Vector2:
	if lens.z.z < -0.5:
		return Vector2(lens.get_z_near(), lens.get_z_far())
	return Vector2(lens.w.z / (1.0 + lens.z.z), lens.w.z / maxf(lens.z.z, 1e-8))


func _contact_shadows(buffers: RenderSceneBuffersRD, size: Vector2i) -> void:
	# The materials hold on to this texture, so it is this effect's own and not the viewport's, which lets its go the moment
	# its size or anti-aliasing changes. One that is replaced stays until no frame on its way draws with it.
	if size != _drawn_size:
		if _drawn.is_valid():
			_spent.append([_drawn, _n])
		var format := RDTextureFormat.new()
		format.format = RenderingDevice.DATA_FORMAT_R8_UNORM
		format.width = size.x
		format.height = size.y
		format.usage_bits = TEXTURE_USE
		_drawn = _rd.texture_create(format, RDTextureView.new())
		_rd.texture_clear(_drawn, Color.WHITE, 0, 1, 0, 1)
		_drawn_size = size
	if not _spent.is_empty() and _n > int(_spent[0][1]) + 4:
		_rd.free_rid(_spent.pop_front()[0])
	var out := _drawn
	if _contact == null or _contact.texture_rd_rid != out:
		if _contact == null:
			_contact = Texture2DRD.new()
		_contact.texture_rd_rid = out
		RenderingServer.global_shader_parameter_set(&"contact_shadow", _contact)
	if not sun_up:
		_rd.texture_clear(out, Color.WHITE, 0, 1, 0, 1)
		return
	_run("contact", size, [_read(buffers.get_depth_layer(0), 1), _image(out, 2)])


func _air_and_blur(buffers: RenderSceneBuffersRD, size: Vector2i) -> void:
	var colour := buffers.get_color_layer(0)
	var depth := buffers.get_depth_layer(0)
	var velocity := buffers.get_velocity_layer(0)
	var half := RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	var from := _texture(buffers, &"picture", half, size)
	var motion := _texture(buffers, &"motion", half, size)
	_run("air", size, [_read(depth, 1), _read(velocity if velocity.is_valid() else depth, 2), _image(colour, 3), _image(from, 4),
			_image(motion, 5)])
	if motion_blur <= 0.0:
		return
	var grid := Vector2i(ceili(size.x / float(TILE_PX)), ceili(size.y / float(TILE_PX)))
	var pair := RenderingDevice.DATA_FORMAT_R16G16_SFLOAT
	var tiles := _texture(buffers, &"tiles", pair, grid)
	var longest := _texture(buffers, &"longest", pair, grid)
	_run("tiles", grid, [_read(motion, 1), _image(tiles, 2)], PackedInt32Array([grid.x, grid.y, 0, 0]))
	_run("tiles", grid, [_read(tiles, 1), _image(longest, 2)], PackedInt32Array([grid.x, grid.y, 1, 0]))
	_run("blur", size, [_read(from, 1, _linear), _read(motion, 2), _read(longest, 3), _image(colour, 4)])


# A texture of the viewport's own, which goes with its buffers when its size changes.
func _texture(buffers: RenderSceneBuffersRD, name: StringName, format: RenderingDevice.DataFormat, size: Vector2i) -> RID:
	if not buffers.has_texture(CONTEXT, name):
		buffers.create_texture(CONTEXT, name, format, TEXTURE_USE, RenderingDevice.TEXTURE_SAMPLES_1, size, 1, 1, true, false)
	return buffers.get_texture_slice(CONTEXT, name, 0, 0, 1, 1)


func _read(texture: RID, binding: int, sampler := _nearest) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	u.binding = binding
	u.add_id(sampler)
	u.add_id(texture)
	return u


func _image(texture: RID, binding: int) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	u.binding = binding
	u.add_id(texture)
	return u


func _run(name: String, size: Vector2i, uniforms: Array[RDUniform], push := PackedInt32Array()) -> void:
	var pipe := _pipe(name)
	if not pipe.is_valid():
		return
	var frame := RDUniform.new()
	frame.uniform_type = RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER
	frame.binding = 0
	frame.add_id(_frame)
	var bound := UniformSetCacheRD.get_cache(_shaders[name], 0, [frame] + uniforms)
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, pipe)
	_rd.compute_list_bind_uniform_set(list, bound, 0)
	if not push.is_empty():
		_rd.compute_list_set_push_constant(list, push.to_byte_array(), push.size() * 4)
	_rd.compute_list_dispatch(list, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
	_rd.compute_list_end()


# shaders/lens_frame.glslinc's block, in its order.
func _pack(cam: Transform3D, lens: Projection, size: Vector2i) -> void:
	var now := Time.get_ticks_usec()
	var dt := clampf((now - _last_ms) / 1e6, 1.0 / 400.0, 0.1)
	_last_ms = now
	if OS.has_feature("movie") or Engine.has_meta(&"fixed_frame_s"):
		dt = Engine.get_meta(&"fixed_frame_s", 1.0 / 60.0)
	var travel := minf(SHUTTER_S / dt, MOST_TRAVEL) * motion_blur
	var sun := cam.basis.inverse() * toward_sun
	var v := PackedFloat32Array()
	for m in [Projection(cam), _prev_clip]:
		for column in 4:
			for row in 4:
				v.append(m[column][row])
	var reach := _reach(lens)
	v.append_array([lens.x.x, lens.y.y, reach.x, reach.y,
			size.x, size.y, 1.0 / size.x, 1.0 / size.y,
			sun.x, sun.y, sun.z, 1.0 if sun_up else 0.0,
			haze_per_m, air_per_m, haze_height, air_height,
			sea_level, sun_in_haze, _n % 64, contact_reach,
			travel, longest_blur_px * size.y / 1080.0, vignette, 1.0 if motion_blur > 0.0 else 0.0,
			sun_colour.r, sun_colour.g, sun_colour.b, sun_glow,
			toward_sun.x, toward_sun.y, toward_sun.z, 0.0])
	for c in rim:
		v.append_array([c.r, c.g, c.b, 0.0])
	var shown := lamps.slice(0, MOST_LAMPS * 4) if lit_by_lamps else PackedFloat32Array()
	var how_many := shown.size() / 4
	shown.resize(MOST_LAMPS * 4)
	v.append_array(shown)
	v.append_array([LAMP_LIGHT.x, LAMP_LIGHT.y, LAMP_LIGHT.z, how_many])
	var bytes := v.to_byte_array()
	if not _frame.is_valid():
		_frame = _rd.uniform_buffer_create(bytes.size(), bytes)
	else:
		_rd.buffer_update(_frame, 0, bytes.size(), bytes)
