# In-engine verification: loads the built scene headless and samples what the
# engine itself reports, for pipeline/80_verify_report.py to compare.
#   godot --headless --path game --script res://tools/verify_engine.gd
extends SceneTree


func _initialize() -> void:
	var cp: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://checkpoints.json"))
	var scene: Node3D = load("res://seattle.tscn").instantiate()
	get_root().add_child(scene)
	for i in 4:
		await physics_frame
	var terrain: Terrain3D = scene.get_node("Terrain3D")
	var k: float = scene.get_meta("exaggeration")
	var out := {"exaggeration": k, "tower_scale": scene.get_meta("tower_scale"),
		"regions": terrain.data.get_region_count(), "ngs": [], "slopes": [], "buildings": []}

	for m in cp.ngs:
		out.ngs.append({"pid": m.pid, "engine_h": terrain.data.get_height(Vector3(m.x, 0, m.z)) / k})
	for s in cp.slopes:
		out.slopes.append(terrain.data.get_height(Vector3(s.x, 0, s.z)) / k)

	var space := scene.get_world_3d().direct_space_state
	for b in cp.buildings:
		var q := PhysicsRayQueryParameters3D.create(Vector3(b.x, 3000, b.z), Vector3(b.x, -200, b.z))
		var hit := space.intersect_ray(q)
		out.buildings.append(hit.position.y if hit else null)

	# Space Needle apex: highest vertex of the imported mesh, in world space.
	var needle: MeshInstance3D = scene.get_node("Landmarks/space_needle").find_children("*", "MeshInstance3D")[0]
	var verts: PackedVector3Array = needle.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var top := Vector3(0, -1e9, 0)
	for v in verts:
		if v.y > top.y:
			top = v
	top = needle.global_transform * top
	out["needle_apex"] = [top.x, top.y, top.z]

	var f := FileAccess.open("res://verify_engine_out.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	print("verify_engine: %d ngs, %d slopes, %d building rays, regions %d" % [out.ngs.size(), out.slopes.size(),
		out.buildings.size(), out.regions])
	quit()
