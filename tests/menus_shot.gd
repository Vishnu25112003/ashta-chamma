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
	h.show_page("play")
	await create_timer(0.3).timeout
	await _shot("m_arena")
	var inside := true
	for card: Control in h._card_holder.get_children():
		var b: Control = card.find_child("Play", true, false)
		inside = inside and card.get_global_rect().grow(-8).encloses(b.get_global_rect())
	print("ARENA BUTTONS ", "inside" if inside else "FAIL: outside the card")
	h._set_arena(1)
	await create_timer(0.4).timeout
	await _shot("m_arena_locked")
	h._set_arena(0)
	h.show_page("home")
	for d in ["open_cpu", "open_pass", "open_friends", "open_wifi", "open_daily", "open_tasks", "open_free_rewards", "open_lucky_again", "open_chests",
			"open_chest_odds", "open_offer", "open_rate", "open_invite", "open_settings", "open_rules"]:
		h.call(d)
		await create_timer(0.35).timeout
		await _shot("m_" + d)
		h.close_dialog()
	for p in ["shop", "collection", "leaders", "profile", "friends", "events", "pass"]:
		h.show_page(p)
		await create_timer(0.35).timeout
		await _shot("m_page_" + p)
		if p == "collection":
			var scroll: ScrollContainer = h._pages[p].find_children("*", "ScrollContainer", true, false)[0]
			for kind in ["cowrie", "cloth", "pawn"]:
				h._tab["collection"] = kind
				h._refresh()
				await create_timer(0.1).timeout
				await _shot("m_collection_" + kind)
			scroll.scroll_vertical = 5000
			await _shot("m_collection_premium")
	for kind in ["pawn", "cowrie", "cloth"]:
		h._tab["shop"] = kind
		h.show_page("shop")
		await create_timer(0.35).timeout
		await _shot("m_shop_" + kind)
	# Changing the window shape rebuilds the pages; the shared fields must survive that and reopened dialogs.
	var wide: bool = root.size.x > root.size.y
	root.size = Vector2i(500, 900) if wide else Vector2i(1200, 675)
	await create_timer(0.5).timeout
	h.show_page("home")
	h.open_friends()
	h.close_dialog()
	await create_timer(0.1).timeout
	h.open_friends()
	var ok: bool = root.content_scale_size.x == (720 if wide else 1280) and is_instance_valid(main.code_edit) \
		and main.code_edit.is_visible_in_tree() and is_instance_valid(main.name_edit) and main.name_edit.is_inside_tree()
	h.close_dialog()
	await create_timer(0.3).timeout
	await _shot("m_home_resized")
	ok = ok and inside
	print("MENUS DONE" if ok else "MENUS FAIL: fields or layout wrong after a resize")
	quit(0 if ok else 1)


func _shot(n: String) -> void:
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("res://tests/shots/%s.png" % n)
