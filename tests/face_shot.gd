# Close-ups of player faces: godot --path . --script res://tests/face_shot.gd
extends SceneTree

func _initialize() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._start_game(4, 0)
	await create_timer(2.0).timeout
	main.busy = true
	main.time_left = 999.0
	var cam := Camera3D.new()  # own camera, so the game's camera tweens can't move it
	cam.fov = 16.0
	main.add_child(cam)
	cam.current = true
	for s in 4:
		var d: Vector3 = main.SEAT_DIRS[s]
		var face := d * 7.0 + Vector3(0, 4.7, 0)
		cam.global_transform = Transform3D(Basis(), d * -2.0 + Vector3(0, 8.0, 0)).looking_at(face, Vector3.UP)
		await create_timer(0.2).timeout
		root.get_texture().get_image().save_png("res://tests/shots/face_%d.png" % s)
	quit(0)
