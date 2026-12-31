# Contact sheet of everything painted in code:  godot --path . --script res://tests/drawn_shot.gd
extends SceneTree


func _initialize() -> void:
	await process_frame
	var drawn: GDScript = load("res://scripts/ui/drawn.gd")  # test scripts compile before autoloads exist
	var kit: GDScript = load("res://scripts/ui/ui_kit.gd")
	var bg := ColorRect.new()
	bg.color = Color("#3a1410")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var g := HFlowContainer.new()
	g.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(g)
	for i in 15:
		g.add_child(drawn.portrait(i % 12, i, 140))
	for i in 8:
		g.add_child(drawn.emoji(i, 120))
	for c in ["IN", "BD", "AE", "GB", ""]:
		g.add_child(drawn.flag(c, 60))
	for n: Control in [drawn.flame(true, 90), drawn.flame(false, 90), drawn.mail(90), drawn.menu(90), drawn.rays(160)]:
		g.add_child(n)
	for r in [{"coins": 500}, {"gems": 5}, {"item": "cloth_mughal"}, {"chest": 1}, {"xp": 60}, {"points": 30}]:
		g.add_child(kit.reward_card(r))
	g.add_child(kit.emblem(2, 300))
	await create_timer(0.3).timeout
	root.get_texture().get_image().save_png("res://tests/shots/d_drawn.png")
	quit(0)
