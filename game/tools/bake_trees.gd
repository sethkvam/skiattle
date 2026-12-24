# Takes the pictures that stand in for the trees far off (task V19): each of the six near crowns (scripts/tree_crowns.gd in
# shaders/tree_crown.gdshader) from 8 sides at 3 heights, its colour and its normals. pipeline/61_far_trees.py runs it and
# packs what it writes. It needs a display.
#
#   godot --path game --script res://tools/bake_trees.gd -- --out <dir>
#
# The camera looks through a crown's middle in the frame the crowns are built in, 4 m tall and 1 m round, with no
# perspective. shaders/tree_tile.gdshader looks back into the same frame, so a tree of any height and width gets a true
# picture from a stretched one.
extends SceneTree

const TreeCrowns = preload("res://scripts/tree_crowns.gd")
const WinterTrees = preload("res://scripts/winter_trees.gd")
const SIDES := 8
const HEIGHTS: Array[float] = [0.0, 28.0, 60.0]  # degrees above the level the camera looks down from
const FRAME := Vector2i(128, 256)
const FINER := 4             # pictures are taken this many times as fine
const COVERS_M := 4.6        # of the 4 m tall frame, from a picture's foot to its head


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[args.find("--out") + 1]
	var view := SubViewport.new()
	view.size = FRAME * FINER
	view.own_world_3d = true
	view.transparent_bg = true
	view.use_hdr_2d = true  # what the shader gives, untouched
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var eye := Camera3D.new()
	eye.projection = Camera3D.PROJECTION_ORTHOGONAL
	eye.size = COVERS_M
	eye.far = 40.0
	view.add_child(eye)
	var mat := ShaderMaterial.new()
	mat.shader = WinterTrees.CROWN_SHADER
	mat.set_shader_parameter("sprays", WinterTrees.SPRAYS)
	mat.set_shader_parameter("sprays_form", WinterTrees.SPRAYS_FORM)
	var tree := MeshInstance3D.new()
	tree.material_override = mat
	tree.scale = Vector3.ONE / TreeCrowns.TO_UNIT
	view.add_child(tree)
	var crowns := TreeCrowns.new()
	var frame := 0
	for kind in 2:
		for variant in TreeCrowns.VARIANTS:
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, crowns.arrays(kind, variant, TreeCrowns.Level.DETAILED))
			tree.mesh = mesh
			for up in HEIGHTS:
				for side in SIDES:
					var turn := TAU * side / SIDES
					var from := Vector3(sin(turn), 0.0, cos(turn)) * cos(deg_to_rad(up)) + Vector3.UP * sin(deg_to_rad(up))
					eye.look_at_from_position(Vector3.UP * 2.0 + from * 20.0, Vector3.UP * 2.0)
					for bake: int in [1, 2]:
						mat.set_shader_parameter("bake", bake)
						await process_frame
						await RenderingServer.frame_post_draw
						var picture := view.get_texture().get_image()
						picture.convert(Image.FORMAT_RGBAF)
						FileAccess.open(out.path_join("%03d_%d.f32" % [frame, bake]), FileAccess.WRITE).store_buffer(picture.get_data())
					frame += 1
	print("bake_trees: %d pictures" % frame)
	quit()
