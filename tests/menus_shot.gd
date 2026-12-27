# Screenshots of every menu screen and dialog:  godot --path . --script res://tests/menus_shot.gd
# (Profile saving is off in test runs; this starts from a fresh profile.)
extends SceneTree

var main: Node


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(1.0).timeout
	await _shot("m_home")
	var h: Node = main.home  # untyped: test scripts compile before autoloads exist
	h._set_arena(1, 1)
	await create_timer(0.4).timeout
	await _shot("m_home_locked")
	h._set_arena(0, -1)
	for d in ["open_cpu", "open_pass", "open_friends", "open_wifi", "open_daily", "open_settings"]:
		h.call(d)
		await create_timer(0.35).timeout
		await _shot("m_" + d)
		h.close_dialog()
	for p in ["shop", "collection", "leaders", "profile"]:
		h.show_page(p)
		await create_timer(0.35).timeout
		await _shot("m_page_" + p)
	h.show_page("home")
	print("MENUS DONE")
	quit(0)


func _shot(n: String) -> void:
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("res://tests/shots/%s.png" % n)
