# In-game HUD, chat, pause, results and level-up screenshots:
#   godot --path . --script res://tests/hud_shot.gd
extends SceneTree

var main: Node


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.versus_seconds = 0.0  # straight to the board
	root.add_child(main)
	await create_timer(0.8).timeout
	main._start_game(4, 3)
	await create_timer(3.0).timeout
	await _shot("h_hud")
	main._show_chat(0, 0)
	main._show_chat(2, 7)
	await create_timer(0.3).timeout
	await _shot("h_chat")
	main._toggle_chat()
	await create_timer(0.3).timeout
	await _shot("h_chat_menu")
	main._toggle_chat()
	main._open_pause()
	await create_timer(0.3).timeout
	await _shot("h_pause")
	main._close_pause()
	# Fake a finished game: you 1st with 2 captures, enough XP to level up.
	main.busy = true
	var st = main.state
	for i in 4:
		st.rank[i] = [1, 3, 2, 0][i]
	st.is_out[3] = true
	for i in 3:
		st.pawns[i].fill(BoardPath.LAST)
	main.game_mode = "arena"
	st.phase = 2  # GAME_OVER
	main.seat_captures[0] = 2
	main.get_node("/root/Profile").data["xp"] = 90
	main._show_game_over()
	await create_timer(1.2).timeout
	await _shot("h_band")
	await create_timer(2.4).timeout
	await _shot("h_results")
	await create_timer(1.6).timeout
	await _shot("h_levelup")
	print("HUD DONE level=", main.get_node("/root/Profile").data["level"])
	quit(0)


func _shot(n: String) -> void:
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("res://tests/shots/%s.png" % n)
