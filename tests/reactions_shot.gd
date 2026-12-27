# Visual check of character reactions: godot --path . --script res://tests/reactions_shot.gd
extends SceneTree

func _initialize() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._start_game(4, 0)
	await create_timer(2.6).timeout
	main.busy = true  # freeze game flow; only poses play
	main.time_left = 999.0
	main.cam.global_transform = Transform3D(Basis(), Vector3(0, 13.5, 11.0)).looking_at(Vector3(0, -0.5, 0.5), Vector3.UP)
	main._react(0, "cheer", 3.0)
	main._react(1, "sad", 3.0)
	main._react(2, "pump", 3.0)
	main._react(3, "shrug", 3.0)
	await create_timer(1.1).timeout
	_shot("reactions_a")
	main.cam.global_transform = Transform3D(Basis(), Vector3(0, 6.0, -12.0)).looking_at(Vector3(0, 0, 3.0), Vector3.UP)
	await create_timer(0.3).timeout
	_shot("reactions_b")
	main._react(1, "out", -1.0)
	main._animate_cowries(0, 2)
	await create_timer(0.25).timeout
	_shot("throw_arm")
	await create_timer(1.0).timeout
	main.cam.global_transform = main._view_transform(0, 0)  # View.THROW: cowries on the pad
	await create_timer(0.2).timeout
	_shot("view_throw")
	main.cam.global_transform = main._view_transform(0, 1)  # View.BOARD
	await create_timer(0.2).timeout
	_shot("view_board")
	quit(0)

func _shot(n: String) -> void:
	root.get_texture().get_image().save_png("res://tests/shots/%s.png" % n)
