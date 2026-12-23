extends RefCounted
## The material of everything modelled in plain colour (task V18): `shaders/painted.gdshader`, which lays a scanned surface
## over it and takes the lens's contact shadows. Every script that makes such a thing asks here, so all of it is lit alike.

const PAINTED := preload("res://shaders/painted.gdshader")
const TWO_SIDED := preload("res://shaders/painted_two_sided.gdshader")
## The scanned surfaces a material can ask for as `grain`: layers of pipeline/59_surfaces.py.
enum Grain {AUTO = -1, BRICK_OLD, BRICK, CONCRETE, SANDSTONE, PLASTER, SIDING, ROCK, BARK_PINE, BARK}


## A material coloured by its mesh's vertices, with `more` of the shader's parameters.
static func painted(more := {}, two_sided := false) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = TWO_SIDED if two_sided else PAINTED
	for key in more:
		mat.set_shader_parameter(key, more[key])
	return mat


## A material of one colour, for a thing that may move: its grain moves with it.
static func plain(colour: Color, more := {}) -> ShaderMaterial:
	return painted({"tint": colour, "from_vertices": 0.0, "moves": 1.0}.merged(more, true))
