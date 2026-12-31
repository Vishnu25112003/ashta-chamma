class_name RewardShow
extends ColorRect
## Opens a chest (or a present), shows each reward by itself and then everything together.
## The rewards are already in the account: this only shows them. A tap skips ahead.

signal closed

var _rewards: Array
var _chest: int
var _title: String
var _tapped := false


## rewards: see UIKit.reward_look. chest: 0-2, or -1 for a present.
func _init(rewards: Array, chest := -1, title := "You got") -> void:
	_rewards = rewards
	_chest = chest
	_title = title
	color = Color(0.13, 0.02, 0.03, 0.96)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		_tapped = true


func _wait(sec: float) -> void:
	_tapped = false
	var end := Time.get_ticks_msec() + sec * 1000.0
	while not _tapped and Time.get_ticks_msec() < end:
		await get_tree().process_frame


func _ready() -> void:
	await get_tree().process_frame  # the size is known now
	var mid := size / 2
	var side := minf(size.x, size.y) * 0.42
	var rays := Drawn.rays(side * 2.6)
	rays.position = mid + Vector2(0, side * 0.35) - Vector2.ONE * side * 1.3
	rays.modulate.a = 0.0
	add_child(rays)
	var box := UIKit.icon("gift" if _chest < 0 else "chest_%d" % _chest, side)
	box.size = Vector2(side, side)
	box.pivot_offset = Vector2(side / 2, side)
	box.position = mid + Vector2(-side / 2, 0)
	add_child(box)
	UIKit.pop_in(box, 0.25)
	var shake := box.create_tween()
	shake.tween_interval(0.35)
	for a in [-0.08, 0.08, -0.1, 0.1, -0.06, 0.0]:
		shake.tween_property(box, "rotation", a, 0.07)
	await _wait(0.95)
	shake.kill()
	box.rotation = 0.0
	if _chest >= 0:
		box.texture = UIKit.tex("icon_chest_open_%d" % _chest)
	Sfx.play("levelup")
	box.scale = Vector2(1.15, 0.85)
	box.create_tween().tween_property(box, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	rays.create_tween().tween_property(rays, "modulate:a", 1.0, 0.3)
	for r: Dictionary in _rewards:
		var card := UIKit.reward_card(r, Vector2(side * 0.72, side * 0.84))
		add_child(card)
		card.size = card.custom_minimum_size
		card.pivot_offset = card.size / 2
		card.position = mid + Vector2(-card.size.x / 2, 0)
		card.scale = Vector2.ONE * 0.2
		var tw := card.create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(card, "scale", Vector2.ONE, 0.35)
		tw.tween_property(card, "position:y", mid.y - card.size.y - side * 0.12, 0.35)
		Sfx.play("coin")
		await _wait(1.1)
		card.queue_free()
	box.queue_free()
	rays.queue_free()
	_everything()


func _everything() -> void:
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 26)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	var pic := UIKit.icon("gift" if _chest < 0 else "chest_open_%d" % _chest, 190)
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(pic)
	v.add_child(UIKit.title(_title, 52))
	var cards: Array[Control] = []
	for r: Dictionary in _rewards:
		cards.append(UIKit.reward_card(r, Vector2(180, 206)))
	v.add_child(UIKit.card_rows(cards, 3, 16))
	var ok := UIKit.pill_button("Collect", "green", "", Vector2(320, 100), 38)
	ok.pressed.connect(func() -> void:
		closed.emit()
		queue_free())
	v.add_child(ok)
	ok.grab_focus()
	UIKit.pop_in(v, 0.25)
