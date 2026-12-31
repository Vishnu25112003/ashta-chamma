# Lobby, versus screen, table and panel reactions:  godot --path . --script res://tests/match_shot.gd
extends SceneTree

var main: Node


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(0.8).timeout
	var ps := [{"name": "Priya", "level": 5, "avatar": 1, "host": true}, {"name": "Arjun", "level": 4, "avatar": 6},
		{"name": "Lakshmi", "level": 3, "avatar": 3, "bot": true}]
	main._on_lobby({"code": "K7QM", "you_host": true, "public": false, "lan": false, "players": ps})
	await _shot("v_lobby", 0.6)
	main._on_lobby({"code": "ABCD", "you_host": false, "public": true, "lan": false, "arena": 0, "starts_in": 8, "players": ps.slice(0, 1)})
	await _shot("v_lobby_quick", 0.6)
	await _shot("v_reel_1", 0.15)
	await _shot("v_reel_2", 0.35)
	main._on_server_message(root.get_node("Net").NO_PLAYERS)
	await _shot("v_no_players", 0.6)
	print("NO PLAYERS ", "ok" if main.home.state_kind() == "no_players" and not main.lobby_panel.visible and main.search == null else "FAIL")
	main.home.hide_state()
	var prof: Node = root.get_node("Profile")
	main._start_game(2, 1)
	await _shot("v_versus_2", 2.0)
	main._start_game(4, 3)
	main._show_menu()
	main.game_mode = "arena"  # as an online arena match, without a server
	main.game_arena = 0
	main._begin(GameState.new([0, 1, 2, 3] as Array[int]))
	await _shot("v_versus", 2.2)
	await create_timer(3.0).timeout
	var ok: bool = main.versus == null and main.state != null and prof.AVATARS == 12
	main.state.pawns[1][0] = 9
	main.state.pawns[2][1] = 17
	main.state.pawns[3][2] = 27
	main.state.pawns[3][3] = 27
	main.state.has_captured[3] = true
	main._layout_pawns(false)
	await _shot("v_table", 1.6)
	main._open_pause()
	await _shot("v_menu", 0.5)
	main._open_help()
	await _shot("v_help", 0.5)
	main._close_pause()
	main.busy = true
	main.time_left = 999.0
	main._react(0, "cheer")
	main._react(1, "sad")
	await main._animate_cowries(0, 2)
	await _shot("v_throw", 0.1)
	# Seen from another seat (as when joining online): your side is at the bottom, then a real tap moves a pawn offline.
	main.online = true
	main.my_seat = 1
	main.state.current = 1
	main.state.rolls.assign([2, 4])
	main.state.phase = GameState.Phase.MOVE
	main._aim_camera()
	main._layout_pawns(false)
	main._rebuild_cards()
	main.selected_roll = 0
	main.busy = false
	main._rebuild_chips()
	main._show_marks()
	await _shot("v_seat1", 0.3)
	var foot: Vector2 = main.cam.unproject_position(main._cell_pos(BoardPath.cell(1, 9), 0.1))
	ok = ok and foot.y > 0 and main._side(1) == 0 and main.cam.unproject_position(main._cell_pos(BoardPath.cell(1, 0), 0.0)).y > main.cam.unproject_position(Vector3.ZERO).y
	main.online = false
	main.bot_seats.clear()
	main.state.current = 0
	main.state.rolls.assign([1])
	main._layout_pawns(false)
	main._aim_camera()
	await process_frame
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	tap.position = main.cam.unproject_position(main._tray_pos(0, 0))
	tap.global_position = tap.position
	main.get_viewport().push_input(tap, true)
	await create_timer(1.0).timeout
	var tapped: bool = main.state.pawns[0].max() == 0
	print("TAP ", "ok" if tapped else "FAIL %s" % [main.state.pawns[0]])
	ok = ok and tapped
	# Ashta then 1 with every pawn outside: nothing moves until the player taps.
	while main.busy:
		await process_frame
	main.state = GameState.new([0, 1, 2, 3] as Array[int])
	main.state.apply_throw(0)
	main.state.apply_throw(1)
	main._layout_pawns(false)
	main._after_action()
	await create_timer(1.2).timeout
	var waits: bool = main.state.pawns[0].max() == -1 and main.selected_roll == 1 and main.marks_root.get_child_count() > 0
	print("WAITS ", "ok" if waits else "FAIL")
	ok = ok and waits
	main.state.pawns[0].assign([4, 4, 9, 9, 9, -1])
	main.state.pawns[1].assign([3, 3, 3, 3, -1, -1])
	main.state.pawns[2].assign([5, 5, 5, 5, 5, -1])
	main.state.pawns[3].assign([2, 2, -1, -1, -1, -1])
	main._clear_marks()
	main._layout_pawns(false)
	await _shot("v_hold", 0.3)
	main.busy = true
	main._animate_cowries(0, 3)
	for k in 6:
		await _shot("v_shell_%d" % k, 0.12)
	print("MATCH DONE" if ok else "MATCH FAIL: versus did not lead to the table")
	quit(0 if ok else 1)


func _shot(n: String, wait: float) -> void:
	await create_timer(wait).timeout
	await process_frame
	root.get_texture().get_image().save_png("res://tests/shots/%s.png" % n)
