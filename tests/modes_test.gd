# Exercises each play mode through the real menu code.
# MODE=cpu       vs 3 computer players, offline (window: screenshots)
# MODE=lan_host  hosts a Wi-Fi game, adds a computer, starts when the joiner arrives
# MODE=lan_join  finds the Wi-Fi game through discovery and joins it
# MODE=quick     quick match on the internet server (run two of these)
# SECS=how long to play. Time per action is printed so game length can be estimated.
extends SceneTree

var main: Node
var net: Node
var mode := ""
var results := 0
var my_actions := 0
var shots := 0


func _initialize() -> void:
	mode = OS.get_environment("MODE")
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	net = root.get_node("Net")
	net.game_result.connect(func(res: Dictionary, snap: Dictionary) -> void:
		results += 1
		print("[%s] SNAP %d %s %d" % [mode, results, res["kind"], hash(var_to_bytes(snap))]))
	main.name_edit.text = mode.capitalize()
	await _shot("menu")
	match mode:
		"cpu":
			main._start_game(4, 3)
		"lan_host":
			main._host_lan()
			if not await _wait(func() -> bool: return main.lobby_panel.visible, 5.0):
				return _finish("host lobby not shown")
			print("[lan_host] lobby shows: ", main.lobby_code.get_node("Text").text)
			if not await _wait(func() -> bool: return main.lobby_names.has("Lan Join"), 30.0):
				return _finish("joiner never arrived")
			net.add_bot()
			await create_timer(0.4).timeout
			await _shot("lan_lobby")
			net.start_game()
		"lan_join":
			main._start_lan_search()
			if not await _wait(func() -> bool: return not net.lan_games.is_empty(), 15.0):
				return _finish("no Wi-Fi game discovered")
			var g: Dictionary = net.lan_games.values()[0]
			print("[lan_join] discovered %s's game at %s code %s" % [g["name"], g["ip"], g["code"]])
			net.lan_games.clear()  # as on Wi-Fi that blocks the search: the typed code alone must be enough
			main.lan_code_edit.text = g["code"].to_lower()
			main._join_lan_code()
		"quick":
			if OS.has_environment("ARENA"):  # arena quick match: fee on start, prize on finish
				main.start_arena(int(OS.get_environment("ARENA")))
			else:
				main._online_go("quick")
			if not await _wait(func() -> bool: return main.lobby_panel.visible or main.state != null, 10.0):
				return _finish("no quick-match lobby")
			print("[quick] lobby: ", main.lobby_names)
			await create_timer(2.0).timeout
			print("[quick] countdown: ", main.lobby_code.get_node("Text").text)
			await _shot("quick_lobby")
	if not await _wait(func() -> bool: return main.state != null, 45.0):
		return _finish("game never started")
	print("[%s] game started, my seat %d, names %s, levels %s, avatars %s, coins %d" % [mode, main.my_seat, main.seat_names,
		main.seat_level, main.seat_avatar, root.get_node("Profile").data["coins"]])
	var t0 := Time.get_ticks_msec()
	var t_end := t0 + int(OS.get_environment("SECS")) * 1000
	var shot_at := [6, 25]
	while Time.get_ticks_msec() < t_end and main.state != null and main.state.phase != GameState.Phase.GAME_OVER:
		await process_frame
		var secs := (Time.get_ticks_msec() - t0) / 1000
		if not shot_at.is_empty() and secs >= shot_at[0]:
			shot_at.pop_front()
			await _shot("play_%d" % secs)
		if main.state == null or main.busy or main.awaiting or not main._my_turn():
			continue
		await create_timer(0.3).timeout  # a quick human
		if main.busy or main.awaiting or main.state == null or not main._my_turn():
			continue
		my_actions += 1
		if main.state.phase == GameState.Phase.THROW:
			main._on_throw_pressed()
		elif main.state.phase == GameState.Phase.MOVE:
			var m := GameBot.choose(main.state)
			if not m.is_empty():
				main._do_move(m["pawn"], m["roll_index"])
	var secs_played := (Time.get_ticks_msec() - t0) / 1000.0
	var total: int = results if main.online else main.action_seq
	print("[%s] PACE %d results in %.0f s = %.2f s per result" % [mode, total, secs_played, secs_played / maxf(1, total)])
	_finish("ok")


func _finish(msg: String) -> void:
	print("[%s] DONE %s results=%d my_actions=%d" % [mode, msg, results, my_actions])
	if net.is_online:
		net.leave()
	quit(0)


func _wait(cond: Callable, secs: float) -> bool:
	var t := Time.get_ticks_msec() + int(secs * 1000)
	while Time.get_ticks_msec() < t:
		if cond.call():
			return true
		await process_frame
	return false


func _shot(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await process_frame
	await process_frame
	shots += 1
	root.get_texture().get_image().save_png("res://tests/shots/%s_%02d_%s.png" % [mode, shots, label])
