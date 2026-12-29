# Online test client. Start the server first:  godot --headless --path . -- --server
# ROLE=host  godot --path . --script res://tests/net_client.gd       (window, saves screenshots)
# ROLE=join  godot --headless --path . --script res://tests/net_client.gd
# The joiner idles through its first turn so the server's turn timer must fire.
extends SceneTree

var main: Node
var net: Node
var role := ""
var results := 0
var shots := 0
var idled := false


func _initialize() -> void:
	role = OS.get_environment("ROLE")
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	net = root.get_node_or_null("Net")
	print("[%s] Net autoload present: %s" % [role, net != null])
	net.game_result.connect(func(res: Dictionary, snap: Dictionary) -> void:
		results += 1
		print("[%s] SNAP %d %s %d" % [role, results, res["kind"], hash(var_to_bytes(snap))]))
	main.name_edit.text = "Host" if role == "host" else "Joiner"
	var room_file := "res://tests/shots/room.txt"
	if role == "host":
		main._online_go("create")
		if not await _wait(func() -> bool: return main.lobby_panel.visible, 10.0):
			return _finish("never reached lobby")
		FileAccess.open(room_file, FileAccess.WRITE).store_string(main.lobby_code.get_node("Text").text)
		print("[host] room ", main.lobby_code.get_node("Text").text)
		if not await _wait(func() -> bool: return main.lobby_names.has("Joiner"), 20.0):
			return _finish("joiner never arrived")
		net.add_bot()
		await create_timer(0.5).timeout
		await _shot("lobby")
		net.start_game()
	else:
		if not await _wait(func() -> bool: return FileAccess.file_exists(room_file), 20.0):
			return _finish("no room code")
		main.code_edit.text = FileAccess.get_file_as_string(room_file)
		main._online_go("join")
	if not await _wait(func() -> bool: return main.state != null, 20.0):
		return _finish("game never started")
	var t_end := Time.get_ticks_msec() + int(OS.get_environment("NET_SECS")) * 1000
	var shot_at := [8, 30, 60]
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() < t_end and main.state != null and main.state.phase != GameState.Phase.GAME_OVER:
		await process_frame
		var secs := (Time.get_ticks_msec() - t0) / 1000
		if role == "host" and not shot_at.is_empty() and secs >= shot_at[0]:
			shot_at.pop_front()
			await _shot("t%d" % secs)
		if main.busy or main.awaiting or not main._my_turn():
			continue
		if role == "join" and not idled:
			idled = true
			print("[join] idling through my first turn")
			await _wait(func() -> bool: return main.state.lives[main.my_seat] < GameRules.START_LIVES, 40.0)
			print("[join] lives now ", main.state.lives[main.my_seat])
			continue
		if main.state.phase == GameState.Phase.THROW:
			main._on_throw_pressed()
		else:
			var m := GameBot.choose(main.state)
			main._do_move(m["pawn"], m["roll_index"])
	_finish("ok")


func _finish(msg: String) -> void:
	var lives: Variant = main.state.lives if main.state else "-"
	print("[%s] DONE %s results=%d lives=%s" % [role, msg, results, lives])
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
	root.get_texture().get_image().save_png("res://tests/shots/net_%02d_%s.png" % [shots, label])
