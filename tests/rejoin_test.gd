# Lost connections in an online match. Start a server (godot --headless --path . -- --server), then for
# each CASE run both roles with the same ROOM_FILE:
#   ROLE=stay CASE=drop ROOM_FILE=/tmp/r godot --headless --path . --script res://tests/rejoin_test.gd
#   ROLE=away ...                                                    (prints REJOIN ok / FAIL)
# drop:  the connection closes             -> back in the same seat, no life lost
# dead:  the server is not heard any more  -> the same over a second connection
# sleep: the phone freezes for 20 s        -> the turn timer waited, no life lost
# leave: the player leaves                 -> a computer takes over at once
# host:  a Wi-Fi host leaves (no server needed) -> the other phone is told at once
# gone:  the game is killed                -> a computer takes over after AWAY_SECONDS
extends SceneTree

var net: Node
var main: Node
var said: Array[String] = []
var synced := false
var bad := 0


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.versus_seconds = 0.0
	root.add_child(main)
	await process_frame
	net = root.get_node("Net")
	net.server_message.connect(func(t: String) -> void: said.append(t))
	net.game_result.connect(func(r: Dictionary, _s: Dictionary) -> void: synced = synced or r["kind"] == "sync")
	var file := OS.get_environment("ROOM_FILE")
	var role := OS.get_environment("ROLE")
	if role == "stay":
		main.name_edit.text = "Stay"
		if OS.get_environment("CASE") == "host":
			main._host_lan()
		else:
			main._online_go("create")
		await _wait(func() -> bool: return main.lobby_panel.visible, 10.0)
		FileAccess.open(file, FileAccess.WRITE).store_string(main.lobby_code.get_node("Text").text)
		await _wait(func() -> bool: return main.lobby_names.has("Away"), 20.0)
		net.start_game()
	else:
		await _wait(func() -> bool: return FileAccess.file_exists(file) and FileAccess.get_file_as_string(file) != "", 20.0)
		main.name_edit.text = "Away"
		main.code_edit.text = FileAccess.get_file_as_string(file)
		if OS.get_environment("CASE") == "host":
			main._join_lan("127.0.0.1", main.code_edit.text)
		else:
			main._online_go("join")
	check(await _wait(func() -> bool: return main.state != null, 20.0), "the match starts")
	if main.state != null:
		await call("_" + role, OS.get_environment("CASE"))
	print("REJOIN ", role, " ", OS.get_environment("CASE"), " ", "ok" if bad == 0 else "FAIL (%d) %s" % [bad, said])
	quit(bad)


func _away(case: String) -> void:
	if case == "host":
		check(await _wait(func() -> bool: return main.state == null, 12.0) and not net.is_online, "told that the host left")
		return
	await _play_until(func() -> bool: return main.my_seat == main.state.current and not main.busy, 40.0)
	match case:
		"drop":
			net.multiplayer.multiplayer_peer.close()
		"dead":
			net._silence = 100.0
		"sleep":
			OS.delay_msec(20000)
		"leave":
			main._leave_online()
			await create_timer(1.0).timeout
			return
		"gone":
			OS.kill(OS.get_process_id())
	if case != "sleep":
		check(await _wait(func() -> bool: return synced, 15.0), "back in the match")
	await _play_until(func() -> bool: return false, 12.0)
	check(net.is_online and main.state != null and main.state.lives[main.my_seat] == 3, "still playing with all lives")


func _stay(case: String) -> void:
	var seat := 2  # the second player of two
	if case == "host":
		await create_timer(5.0).timeout
		main._leave_online()
		await create_timer(1.0).timeout
		return
	if case in ["leave", "gone"]:
		var t0 := Time.get_ticks_msec()
		var took := func() -> bool: return said.any(func(s: String) -> bool: return s.begins_with("Away left"))
		await _play_until(took, 100.0)
		check(took.call(), "a computer took over")
		check((Time.get_ticks_msec() - t0 > 55000) == (case == "gone"), "at the right time (%d s)" % ((Time.get_ticks_msec() - t0) / 1000))
	else:
		await _play_until(func() -> bool: return false, 40.0)
		check(not said.any(func(s: String) -> bool: return s.begins_with("Away left")), "nobody took the seat")
		if case == "sleep":
			check(said.any(func(s: String) -> bool: return s.begins_with("Waiting for Away")), "told to wait")
	check(main.state != null and main.state.lives[seat] == 3, "the other player lost no life")


func check(ok: bool, what: String) -> void:
	print("ok   " if ok else "FAIL ", what)
	if not ok:
		bad += 1


func _wait(cond: Callable, secs: float) -> bool:
	var t := Time.get_ticks_msec() + int(secs * 1000)
	while Time.get_ticks_msec() < t:
		if cond.call():
			return true
		await process_frame
	return false


func _play_until(cond: Callable, secs: float) -> void:
	var t := Time.get_ticks_msec() + int(secs * 1000)
	while Time.get_ticks_msec() < t and main.state != null and not cond.call():
		await process_frame
		if main.state == null or main.busy or main.awaiting or net.rejoining or not main._my_turn():
			continue
		if main.state.phase == GameState.Phase.THROW:
			main._on_throw_pressed()
		elif main.state.phase == GameState.Phase.MOVE:
			var m := GameBot.choose(main.state)
			main._do_move(m["pawn"], m["roll_index"])
