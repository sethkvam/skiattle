# Debug probe: place the rider at the start of one course and print every contact for a few seconds.
#   godot --headless --fixed-fps 60 --path game --script res://tools/probe_start.gd -- <scene> <course node>
extends SceneTree

const Course = preload("res://scripts/course.gd")
const Rider = preload("res://scripts/rider.gd")
const Autopilot = preload("res://scripts/autopilot.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var scene: Node3D = load(args[0]).instantiate()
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
	var course = Course.from_path(scene.get_node("Courses/" + args[1]))
	var rider: CharacterBody3D = Rider.new()
	scene.add_child(rider)
	var start: Vector3 = course.point_at(0.0)
	rider.set_physics_process(false)
	rider.place(course.start_at(0.0), course.direction_at(3.0))  # as test_runs.gd and the game start a run
	cam.global_position = start + Vector3.UP * 2.0
	for i in 30:
		await physics_frame
	print("start %s, terrain height there %.2f" % [start, terrain.data.get_height(start)])
	rider.driver = Autopilot.new(course)
	rider.set_physics_process(true)
	for f in 240:
		await physics_frame
		if f % 10 == 0:
			var touching := ""
			for i in rider.get_slide_collision_count():
				var c: KinematicCollision3D = rider.get_slide_collision(i)
				touching += " %s n%s at %s" % [rider.collider_name(c.get_collider()), c.get_normal(), c.get_position()]
			print("f %3d pos %s v %s snow %s floor %s n %s heading %s tuck %s brake %s steer %.2f |%s" % [f, rider.global_position, rider.velocity, rider.on_snow, rider.is_on_floor(), rider.get_floor_normal(), rider.heading, rider.tuck, rider.brake, rider.steer, touching])
	quit(0)
