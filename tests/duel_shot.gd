# Two-player screens: search, versus, table, chat, menu, win band, results, chest pop-up:
#   godot --path . --script res://tests/duel_shot.gd
extends SceneTree

var main: Node


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(0.6).timeout
	var p: Node = main.get_node("/root/Profile")
	p.data["level"] = 9
	p.data["frame"] = 4
	p.data["country"] = "IN"
	p.data["xp"] = p.xp_needed(9) - 20
	main._on_lobby({"code": "ABCD", "you_host": false, "public": true, "lan": false, "arena": 2, "starts_in": 8, "players": [{"name": "Me", "level": 9, "avatar": 0}]})
	await create_timer(1.0).timeout
	await _shot("v_search")
	main.game_mode = "arena"
	main.game_arena = 2
	var st = load("res://scripts/rules/game_state.gd").new([0, 2] as Array[int])
	main._on_online_start(st.to_dict(), ["Asha", "", "Me", ""], 2, [{"level": 12, "avatar": 5, "code": "0A1B2C3D", "frame": 7, "country": "IN"}, {}, {"level": 9, "avatar": 0}, {}])
	await create_timer(1.45).timeout
	await _shot("v_versus_fly")
	await create_timer(1.5).timeout
	await _shot("v_versus")
	await create_timer(2.6).timeout
	main._show_chat(2, 0)
	main._show_chat(0, 16)
	main._toggle_chat()
	await create_timer(0.4).timeout
	await _shot("v_hud")
	main.chat_tab = "emoji"
	main._fill_chat()
	main._bubble(0, load("res://scripts/ui/ui_kit.gd").label("Clock is ticking!", 22, Color.BLACK, 0))
	await create_timer(0.4).timeout
	await _shot("v_emoji")
	main._toggle_chat()
	main._open_pause()
	await create_timer(0.3).timeout
	await _shot("v_menu")
	main._open_help()
	await create_timer(0.3).timeout
	await _shot("v_help")
	main._close_pause()
	main.busy = true
	main.state.rank[2] = 1
	main.state.rank[0] = 2
	main.state.pawns[2].fill(BoardPath.LAST)
	main.state.phase = 2  # GAME_OVER
	p.arena_rewards(2, 1, p.now())
	main._show_game_over()
	await create_timer(1.0).timeout
	await _shot("v_band")
	await create_timer(2.5).timeout
	await _shot("v_results")
	await create_timer(1.6).timeout
	await _shot("v_chest")
	var ok: bool = main.over_panel.visible and p.data["chests"].size() == 1
	print("DUEL DONE" if ok else "DUEL FAIL")
	quit(0 if ok else 1)


func _shot(n: String) -> void:
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("res://tests/shots/%s.png" % n)
