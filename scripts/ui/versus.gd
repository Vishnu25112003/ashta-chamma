class_name VersusUI
extends Control
## "Player versus player" screen before every match: who plays, what everyone paid, the prizes and
## the main rules, with a countdown. Portrait or wide, like the menus.

signal done

var _count: Label
var _left := 0.0
var _skippable := false


## players: [{name, level, avatar, color, bot}]. fee 0 = a game without coins; `note` then says what it is for.
func _init(title: String, players: Array, fee: int, prizes: Array, note: String, seconds: float, skippable: bool) -> void:
	_left = seconds
	_skippable = skippable
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.theme()
	add_child(UIKit.backdrop())
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 14 if UIKit.wide else 24)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	col.add_child(UIKit.plaque(title, Vector2(430, 92) if UIKit.wide else Vector2(500, 112), 36 if UIKit.wide else 42, true))

	var cards: Array[Control] = []
	for p: Dictionary in players:
		var foot: Control = UIKit.coin_tag("Entry %s" % UIKit.format_coins(fee)) if fee > 0 else null
		if p.get("bot", false):
			foot = UIKit.tag("COMPUTER", Color("#c79be8"))
		cards.append(UIKit.player_card(Vector2(204, 262) if UIKit.wide else Vector2(284, 340), p["color"], p["avatar"], p["level"], p["name"], foot))
	var vs := UIKit.icon("res://art/ui/vs.png", 190 if UIKit.wide else 150)
	if UIKit.wide:  # half the players, VS, the other half
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 14)
		col.add_child(row)
		for c in cards:
			row.add_child(c)
		row.add_child(vs)
		row.move_child(vs, ceili(cards.size() / 2.0))
	else:  # rows of two with VS over the middle
		var rows := UIKit.card_rows(cards, 2, 44)
		col.add_child(rows)
		var over := CenterContainer.new()
		over.mouse_filter = Control.MOUSE_FILTER_IGNORE
		over.add_child(vs)
		var stack := MarginContainer.new()  # overlays its children
		col.add_child(stack)
		rows.reparent(stack)
		stack.add_child(over)

	col.add_child(_prize_panel(fee, players.size(), prizes) if fee > 0 else _note_panel(note))
	var facts := HBoxContainer.new()
	facts.alignment = BoxContainer.ALIGNMENT_CENTER
	facts.add_theme_constant_override("separation", 14)
	col.add_child(facts)
	for e in [["people", "%d players" % players.size()], ["clock", "%d s per turn" % roundi(GameRules.TURN_SECONDS)], ["heart", "%d lives" % GameRules.START_LIVES]]:
		facts.add_child(UIKit.pill(e[0], e[1], 22))
	var start := UIKit.plaque("", Vector2(470, 80) if UIKit.wide else Vector2(520, 100), 34)
	_count = start.get_node("Text")
	col.add_child(start)

	for i in cards.size():  # cards drop in one after the other, then VS lands
		cards[i].modulate.a = 0.0
		var tw := cards[i].create_tween()
		tw.tween_interval(0.12 * i)
		tw.tween_callback(UIKit.pop_in.bind(cards[i], 0.3))
	vs.pivot_offset = vs.custom_minimum_size / 2
	vs.scale = Vector2.ZERO
	var vt := vs.create_tween()
	vt.tween_interval(0.12 * cards.size() + 0.2)
	vt.tween_property(vs, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _prize_panel(fee: int, players: int, prizes: Array) -> Control:
	var p := _gold_box()
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20 if UIKit.wide else 14)
	p.add_child(h)
	h.add_child(UIKit.icon("coin_pile", 110))
	h.add_child(UIKit.gold_line(90))
	var mid := VBoxContainer.new()
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", -8)
	h.add_child(mid)
	var cap := UIKit.label("PRIZE POT", 24, UIKit.CREAM, 5)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mid.add_child(cap)
	var pot := UIKit.title("0", 50)
	mid.add_child(pot)
	var tw := pot.create_tween()  # everyone's entry fee counts up into the pot
	tw.tween_interval(0.9)
	tw.tween_method(func(x: float) -> void: pot.text = UIKit.format_coins(roundi(x)), 0.0, float(fee * players), 0.9)
	h.add_child(UIKit.gold_line(90))
	var g := GridContainer.new()
	g.columns = 2
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 0)
	h.add_child(g)
	for i in prizes.size():
		g.add_child(UIKit.icon("medal_gold", 34))
		g.add_child(UIKit.label(UIKit.format_coins(prizes[i]), 25, UIKit.GOLD, 5))
	return p


func _note_panel(note: String) -> Control:
	var p := _gold_box()
	var l := UIKit.label(note, 24, UIKit.CREAM, 5)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(l)
	return p


func _gold_box() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := UIKit.dark_box(0.96, 24, UIKit.FRAME)
	sb.bg_color = Color("#4a0d17")
	sb.set_border_width_all(4)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(UIKit.fit(700), 0)
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return p


func _process(delta: float) -> void:
	_left -= delta
	_count.text = "Match starts in %d" % maxi(1, ceili(_left))
	if _left <= 0.0:
		_finish()


## Offline games can be started straight away with a tap; online everyone starts together.
func _gui_input(e: InputEvent) -> void:
	if _skippable and e is InputEventMouseButton and e.pressed:
		_finish()


func _finish() -> void:
	set_process(false)
	_skippable = false
	done.emit()
