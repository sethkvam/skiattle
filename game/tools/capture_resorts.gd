# Renders each ski area's capture views (manifest "views", pipeline/r50_export.py) to
# res://resorts/<key>/captures/*.png: the trail map's painted view and the view from the top lift
# toward the peak the resort is known for, to set beside the trail map and photographs.
# Needs a real display (it cannot run headless), as tools/capture.gd:
#   /Applications/Godot_mono.app/Contents/MacOS/Godot --path game --script res://tools/capture_resorts.gd [-- baker ...]
extends SceneTree

const SETTLE_FRAMES := 90  # Terrain3D LODs, shadows, visibility ranges and the backdrop settle


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var keys := OS.get_cmdline_user_args()
	if keys.is_empty():
		keys = PackedStringArray(["baker", "stevens", "crystal"])
	for key in keys:  # game/resorts/ is generated, so a fresh checkout has none
		if not FileAccess.file_exists("res://resorts/%s/manifest.json" % key):
			push_error("res://resorts/%s/manifest.json is missing: build the ski areas first (README, Running the ski areas)" % key)
			quit(1)
			return
	for key in keys:
		var dir := "res://resorts/%s" % key
		var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/manifest.json"))
		var scene: Node3D = load("%s/%s.tscn" % [dir, key]).instantiate()
		var ride := scene.get_node_or_null("Ride")  # no game: its menu would be in every shot
		if ride:
			scene.remove_child(ride)
			ride.free()
		get_root().add_child(scene)
		var terrain: Terrain3D = scene.get_node("Terrain3D")
		var cam: Camera3D = scene.get_node("Camera")
		cam.set_script(null)
		cam.make_current()
		terrain.set_camera(cam)
		DirAccess.make_dir_recursive_absolute(dir + "/captures")
		FileAccess.open(dir + "/captures/.gdignore", FileAccess.WRITE).close()
		for i in 600:
			await process_frame
			if not is_nan(terrain.data.get_height(Vector3(m.import_position[0] + 10.0, 0, m.import_position[2] + 10.0))):
				break
		var report := {}
		for v in m.views:
			var e: Array = v.eye
			var t: Array = v.target
			cam.fov = v.hfov
			cam.keep_aspect = Camera3D.KEEP_WIDTH
			cam.look_at_from_position(Vector3(e[0], e[1], e[2]), Vector3(t[0], t[1], t[2]))
			for i in SETTLE_FRAMES:
				await process_frame
			await RenderingServer.frame_post_draw
			get_root().get_viewport().get_texture().get_image().save_png(dir + "/captures/" + v.file)
			var entry := {"saved": true, "about": v.get("about", "")}
			if v.has("eye_ground_y"):
				var h := terrain.data.get_height(Vector3(e[0], 0, e[2]))
				entry["terrain_y"] = h
				entry["ok"] = not is_nan(h) and absf(h - float(v.eye_ground_y)) <= 0.5
			report[v.file] = entry
			print("%s: saved %s" % [key, v.file])
		var f := FileAccess.open(dir + "/captures/capture_report.json", FileAccess.WRITE)
		f.store_string(JSON.stringify(report, " "))
		f.close()
		scene.queue_free()
		await process_frame
	quit()
