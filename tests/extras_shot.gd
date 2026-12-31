# Lucky Throw, shop items in play, and the menus after a level-up:
#   godot --path . --script res://tests/extras_shot.gd   (prints EXTRAS ok / FAIL ...)
extends SceneTree

var main: Node


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.versus_seconds = 0.0  # straight to the board
	root.add_child(main)
	await create_timer(0.8).timeout
	var prof: Node = root.get_node("Profile")
	var coins0: int = prof.data["coins"]
	main.start_lucky_throw(root.get_node("Profile").act("lucky", null, root.get_node("Profile").now()))
	await create_timer(1.2).timeout
	await _shot("x_lucky_ready")
	main._on_throw_pressed()
	await create_timer(1.5).timeout
	await _shot("x_lucky_result")
	await create_timer(2.5).timeout
	var lucky_ok: bool = prof.data["coins"] == coins0 + prof.LUCKY_COINS[GameRules.throw_value(main.lucky_result["ups"])] and not prof.lucky_ready(prof.now()) and main.home.visible
	# Buy and equip items, then play: they must show on the table.
	prof.data["level"] = 9
	prof.data["coins"] = 20000
	var bought := true
	for id in ["pawn_brass", "cowrie_golden", "cloth_indigo"]:
		bought = bought and prof.buy(id) and prof.equip(id)
	main.home.show_page("collection")
	await create_timer(0.4).timeout
	await _shot("x_collection")
	main.home.show_page("home")
	main.home.refresh_arenas()
	await create_timer(0.3).timeout
	await _shot("x_home_level9")
	main._start_game(4, 3)
	await create_timer(2.8).timeout
	main.busy = true
	await main._animate_cowries(0, 2)
	var pad: Vector3 = main._pad_pos()
	main.cam.global_transform = Transform3D(Basis(), pad + Vector3(0.0, 2.2, 1.6)).looking_at(pad, Vector3.UP)
	await create_timer(0.2).timeout
	await _shot("x_items_cowries")
	main._aim_camera()
	await create_timer(0.2).timeout
	await _shot("x_items_board")
	for id in ["pawn_maharaja", "cowrie_peacock", "cloth_mughal"]:  # premium set, as if bought
		prof.data["owned"].append(id)
		prof.equip(id)
	main._start_game(4, 3)
	await create_timer(2.8).timeout
	await _shot("x_items_premium")
	main.busy = true
	var where := []  # your shells land on the lower half of a portrait screen, an opponent's on the upper half
	for seat in [0, 1, 2]:
		await main._animate_cowries(seat, 2)
		where.append(main.cam.unproject_position(main.cowries[0].position).y / main.get_viewport().get_visible_rect().size.y)
		await _shot("x_throw_seat%d" % seat)
	if not load("res://scripts/ui/ui_kit.gd").wide:
		bought = bought and where[0] > 0.6 and where[1] < 0.4 and where[2] < 0.4
		print("THROW PLACES ", where)
	print("EXTRAS ", "ok" if lucky_ok and bought else "FAIL lucky=%s bought=%s" % [lucky_ok, bought])
	quit(0)


func _shot(n: String) -> void:
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("res://tests/shots/%s.png" % n)
