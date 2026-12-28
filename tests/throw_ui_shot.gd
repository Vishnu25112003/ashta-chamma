# Round throw button + cowrie shells: clicks it like a player and saves screenshots.
#   godot --path . --script res://tests/throw_ui_shot.gd   (prints CLICK ok / FAIL)
extends SceneTree

func _initialize() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.versus_seconds = 0.0  # straight to the board
	root.add_child(main)
	await process_frame
	main._start_game(4, 0)
	await create_timer(2.6).timeout
	_shot("throw_button")  # seat 0's turn: button enabled
	var rect: Rect2 = main.throw_button.get_global_rect()
	_click(rect.position + Vector2(3, 3))  # transparent corner: must be ignored
	await create_timer(0.1).timeout
	var corner_ignored: bool = main.state.rolls.is_empty() and not main.busy
	_click(rect.get_center())
	await create_timer(0.1).timeout
	var thrown: bool = main.busy or not main.state.rolls.is_empty()
	print("CLICK ", "ok" if corner_ignored and thrown and main.throw_button.disabled else "FAIL corner=%s thrown=%s" % [corner_ignored, thrown])
	await create_timer(0.3).timeout
	_shot("throw_button_off")
	await create_timer(1.0).timeout
	main.busy = true  # freeze so the shells stay on the pad
	var pad: Vector3 = main._pad_pos()
	main.cam.global_transform = Transform3D(Basis(), pad + Vector3(0.0, 2.2, 1.6)).looking_at(pad, Vector3.UP)
	await create_timer(0.2).timeout
	_shot("cowries_close")
	quit(0)

func _click(pos: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = pos
		e.global_position = pos
		root.push_input(e, true)  # positions are in UI units, whatever the window size

func _shot(n: String) -> void:
	root.get_texture().get_image().save_png("res://tests/shots/%s.png" % n)
