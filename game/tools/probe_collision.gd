# Debug probe: every collision surface on the vertical through Godot (x, z), top down, with the
# Terrain3D height there. Terrain3D builds its collision round the camera, so the probe waits.
#   godot --headless --path game --script res://tools/probe_collision.gd -- x z [x z ...]
extends SceneTree

const Rider = preload("res://scripts/rider.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var scene: Node3D = load("res://seattle.tscn").instantiate()
	var ride := scene.get_node_or_null("Ride")
	if ride:
		scene.remove_child(ride)
		ride.free()
	get_root().add_child(scene)
	var terrain: Terrain3D = scene.get_node("Terrain3D")
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.current = true
	terrain.set_camera(cam)
	var space := scene.get_world_3d().direct_space_state
	for k in range(0, a.size() - 1, 2):
		var x := float(a[k])
		var z := float(a[k + 1])
		var h := terrain.data.get_height(Vector3(x, 0, z))
		cam.global_position = Vector3(x, h + 2.0, z)
		for i in 30:
			await physics_frame
		print("(%.1f, %.1f): Terrain3D height %.2f" % [x, z, h])
		for dx in [0.0, 0.5, -0.5]:
			var top := h + 60.0
			var line := "  x%+.1f:" % dx
			for n in 8:
				var q := PhysicsRayQueryParameters3D.create(Vector3(x + dx, top, z), Vector3(x + dx, h - 20.0, z))
				q.hit_back_faces = true
				var hit := space.intersect_ray(q)
				if hit.is_empty():
					break
				line += "  %.2f %s n.y %.2f" % [hit.position.y, Rider.collider_name(hit.collider), hit.normal.y]
				top = hit.position.y - 0.02
			print(line)
	quit()
