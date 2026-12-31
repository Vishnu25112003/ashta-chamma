# Loading screen, offline / 404 / lost pages and the connecting overlay, with real triggers:
#   godot --path . --script res://tests/states_shot.gd
extends SceneTree

var fails := 0


func _initialize() -> void:
	change_scene_to_file("res://scenes/boot.tscn")
	await create_timer(0.7).timeout
	await _shot("s_loading")
	var t := 0.0
	while (current_scene == null or current_scene.name == "Boot") and t < 20.0:
		await create_timer(0.1).timeout
		t += 0.1
	_check(current_scene != null and current_scene.has_method("start_arena"), "boot hands over to the table scene")
	await create_timer(0.6).timeout
	var main: Node = current_scene
	var h: Node = main.home
	await _shot("s_home_after_boot")
	_check(root.get_viewport().disable_3d, "3D paused behind the menus")

	for k in ["offline", "server", "lost", "not_found", "full", "no_players", "error"]:
		h.show_state(k, "", func() -> void: pass)
		await create_timer(0.35).timeout
		await _shot("s_state_" + k)
		_check(h.state_kind() == k, "state page " + k)
	h.hide_state()
	h.show_busy("Finding players...", func() -> void: pass)
	await create_timer(0.35).timeout
	await _shot("s_busy")
	h.hide_busy()

	# a real failed connection: nothing listens on port 1
	main._connect_then("quick", "ws://127.0.0.1:1")
	t = 0.0
	while h.state_kind() == "" and t < 15.0:
		await create_timer(0.2).timeout
		t += 0.2
	_check(h.state_kind() in ["server", "offline"], "unreachable server shows a state page (%s)" % h.state_kind())
	await _shot("s_real_unreachable")
	h.hide_state()
	# the server rejecting a room code
	root.get_node("Net").server_message.emit("Room ABCD not found")
	await create_timer(0.2).timeout
	_check(h.state_kind() == "not_found", "unknown room code shows 404")
	h.hide_state()
	print("STATES %s (%d failed)" % ["ok" if fails == 0 else "FAILED", fails])
	quit(1 if fails else 0)


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _shot(n: String) -> void:
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("res://tests/shots/%s.png" % n)
