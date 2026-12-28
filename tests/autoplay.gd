# Plays a whole game through the real scene and saves screenshots.
# godot --path . --script res://tests/autoplay.gd   (needs a window, not --headless)
extends SceneTree

var main: Node
var shots := 0
var actions := 0


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.versus_seconds = 0.0  # straight to the board
	root.add_child(main)
	await process_frame
	await _shot("menu")
	main._start_game(4)
	Engine.time_scale = 4.0
	var t0 := Time.get_ticks_msec()
	while main.state != null and main.state.phase != GameState.Phase.GAME_OVER and actions < int(OS.get_environment("AUTOPLAY_MAX") if OS.has_environment("AUTOPLAY_MAX") else "900"):
		await process_frame
		if main.busy:
			continue
		actions += 1
		if main.state.phase == GameState.Phase.THROW:
			if actions in [1, 40]:
				Engine.time_scale = 1.0
				main._on_throw_pressed()
				await create_timer(0.5).timeout
				await _shot("throwing_%d" % actions)
				Engine.time_scale = 4.0
			else:
				main._on_throw_pressed()
		else:
			if actions in [2, 41, 200]:
				await create_timer(0.3).timeout
				await _shot("move_%d" % actions)
			var lm: Array = main.state.legal_moves()
			if main.busy or lm.is_empty():
				continue  # the game moved by itself meanwhile
			lm.shuffle()
			main._do_move(lm[0]["pawn"], lm[0]["roll_index"])
	Engine.time_scale = 1.0
	await create_timer(1.5).timeout
	await _shot("end")
	print("AUTOPLAY actions=%d phase=%s ranks=%s secs=%d" % [actions, main.state.phase if main.state else -1,
		main.state.rank if main.state else [], (Time.get_ticks_msec() - t0) / 1000])
	quit(0)


func _shot(label: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	shots += 1
	img.save_png("res://tests/shots/%02d_%s.png" % [shots, label])
