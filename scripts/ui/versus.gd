class_name VersusUI
extends Control
## "Player versus player" screen: who plays, the entry coins flying into the pot, a countdown and a tip.
## The same screen shows the search for an opponent (`leave` given): the second player is still a
## row of passing faces then. Portrait or wide, like the menus.

signal done

const Boot := preload("res://scripts/ui/boot.gd")

var _count: Label
var _left := 0.0
var _skippable := false
var _searching := false
var _reel: ShaderMaterial  # faces passing by while the opponent is unknown
var _faces: Array[int] = []
var _reel_at := 0.0
var _reel_face := -1

const FACE_SECONDS := 0.4  # each face: slides in, then rests a moment
const REEL := """shader_type canvas_item;
uniform sampler2D next : filter_linear_mipmap;
uniform float shift = 0.0;
uniform vec4 bg : source_color;
varying vec4 tint;
void vertex() {
	tint = COLOR;
}
void fragment() {
	vec2 uv = UV + vec2(0.0, shift);
	vec4 now_t = texture(TEXTURE, uv);
	vec4 next_t = texture(next, uv - vec2(0.0, 1.0));
	vec4 t = uv.y < 1.0 ? now_t : next_t;
	COLOR = vec4(mix(bg.rgb, t.rgb, t.a), smoothstep(0.5, 0.47, length(UV - 0.5))) * tint;
}"""


## players: [{name, level, avatar, color, frame, country}], you first. fee 0 = a game without
## coins; `note` then says what it is for. arena -1 = no arena.
func _init(title: String, players: Array, arena: int, fee: int, note: String, seconds: float, skippable: bool, leave := Callable()) -> void:
	_left = seconds
	_skippable = skippable
	_searching = leave.is_valid()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.theme()
	add_child(UIKit.backdrop())
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 12 if UIKit.wide else 30)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.fit_holder(self).add_child(col)
	if arena >= 0 and not UIKit.wide:
		col.add_child(UIKit.emblem(arena, 380))
	else:
		col.add_child(UIKit.plaque(title, Vector2(430, 92) if UIKit.wide else Vector2(500, 112), 36 if UIKit.wide else 42, true))

	var cards: Array[Control] = []
	var vs := UIKit.icon("res://art/ui/vs.png", 150)
	if players.size() == 2 or _searching:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 40 if UIKit.wide else 6)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(row)
		for i in 2:
			var f := fighter(players[i] if i < players.size() else {}, 190 if UIKit.wide else 262, "Entry %s" % UIKit.format_coins(fee) if fee > 0 else "")
			cards.append(f)
			row.add_child(f)
		if _searching:
			_start_reel(cards[1].get_node("Face").get_child(0).get_child(0), players[0]["avatar"])
		vs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(vs)
		row.move_child(vs, 1)
	else:
		_many(col, players, cards, vs)

	if fee > 0:
		_add_pot(col, cards, fee, players.size())
	elif note != "":
		var l := UIKit.centred(UIKit.label(note, 24, UIKit.CREAM, 5), true)
		l.custom_minimum_size.x = UIKit.fit(640)
		l.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		l.add_theme_stylebox_override("normal", UIKit.box(Color("#4a0d17"), 20, UIKit.FRAME, 3, Vector4(20, 12, 20, 14)))
		col.add_child(l)
	var start := UIKit.plaque("", Vector2(470, 80) if UIKit.wide else Vector2(520, 100), 32)
	_count = start.get_node("Text")
	col.add_child(start)
	if _searching:
		var b := UIKit.pill_button("Leave", "red", "", Vector2(240, 84), 30)
		b.pressed.connect(leave)
		col.add_child(b)
	var tip := UIKit.centred(UIKit.label("Tip: " + Boot.TIPS[randi() % Boot.TIPS.size()], 21, UIKit.CREAM, 6), true)
	tip.add_theme_stylebox_override("normal", UIKit.dark_box(0.6, 16))
	tip.custom_minimum_size.x = UIKit.fit(640)
	tip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(tip)

	for i in cards.size():  # the players come in one after the other, then VS lands
		cards[i].modulate.a = 0.0
		var tw := cards[i].create_tween()
		tw.tween_interval(0.12 * i)
		tw.tween_callback(UIKit.pop_in.bind(cards[i], 0.3))
	vs.pivot_offset = vs.custom_minimum_size / 2
	vs.scale = Vector2.ZERO
	var vt := vs.create_tween()
	vt.tween_interval(0.12 * cards.size() + 0.2)
	vt.tween_property(vs, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## One player: framed portrait with the level star, name, flag and title, and a strip with `text`.
## An empty dictionary is a player who is still being looked for.
static func fighter(p: Dictionary, side: float, text := "") -> VBoxContainer:
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = side
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var face: Control
	if p.is_empty():
		face = Drawn.portrait(0, 0, side)
	else:
		face = Drawn.portrait(p["avatar"], p.get("frame", 0), side, (p["color"] as Color).darkened(0.35))
		var star := UIKit.level_badge(p["level"], side * 0.28)
		star.position = Vector2(side * 0.7, side * 0.68)
		face.add_child(star)
	face.name = "Face"
	face.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(face)
	var n := UIKit.centred(UIKit.label("Searching..." if p.is_empty() else p["name"], int(side * 0.115), UIKit.CREAM, 6))
	n.add_theme_font_override("font", UIKit.font(800))
	n.clip_text = true
	v.add_child(n)
	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 8)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(line)
	if p.get("country", "") != "":
		line.add_child(Drawn.flag(p["country"], 24))
	line.add_child(UIKit.label("..." if p.is_empty() else Profile.title_of(p["level"]), 22, UIKit.GOLD, 4))
	if text != "":
		var strip := UIKit.centred(UIKit.label(text, 24, UIKit.CREAM, 4))
		strip.add_theme_stylebox_override("normal", UIKit.box(Color("#4a0d17"), 14, UIKit.FRAME, 2, Vector4(10, 2, 10, 4)))
		v.add_child(strip)
	return v


## Three or four players: framed cards, two in a row (wide: all in one row) with VS in the middle.
func _many(col: Control, players: Array, cards: Array[Control], vs: Control) -> void:
	for p: Dictionary in players:
		cards.append(UIKit.player_card(Vector2(204, 262) if UIKit.wide else Vector2(284, 340), p["color"], p["avatar"], p["level"], p["name"]))
	if UIKit.wide:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 14)
		col.add_child(row)
		for c in cards:
			row.add_child(c)
		row.add_child(vs)
		row.move_child(vs, ceili(cards.size() / 2.0))
		return
	var stack := MarginContainer.new()  # overlays its children
	col.add_child(stack)
	stack.add_child(UIKit.card_rows(cards, 2, 44))
	var over := CenterContainer.new()
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.add_child(vs)
	stack.add_child(over)


## The prize pot: every player's entry fee flies into it as coins while the number counts up.
func _add_pot(col: Control, cards: Array[Control], fee: int, players: int) -> void:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 16)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(h)
	var pile := UIKit.icon("coin_pile", 100 if UIKit.wide else 140)
	h.add_child(pile)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.custom_minimum_size.x = 170
	v.add_theme_constant_override("separation", -10)
	h.add_child(v)
	v.add_child(UIKit.centred(UIKit.label("Winner takes", 24, UIKit.CREAM, 5)))
	var pot := UIKit.title(UIKit.format_coins(fee * 2), 56)
	v.add_child(pot)
	if _searching:
		return
	pot.text = "0"
	pile.scale = Vector2.ONE * 0.5
	pile.pivot_offset = pile.custom_minimum_size / 2
	var tw := create_tween()
	tw.tween_interval(1.0)
	tw.tween_callback(func() -> void:
		for c in cards:
			_fly(c.get_node("Face") if c.has_node("Face") else c, pile))
	tw.tween_interval(0.45)
	tw.tween_method(func(x: float) -> void:
		pot.text = UIKit.format_coins(roundi(x))
		pile.scale = Vector2.ONE * (0.5 + 0.5 * x / (fee * players)), 0.0, float(fee * players), 0.7)


func _fly(from: Control, to: Control) -> void:
	Sfx.play("coin")
	for i in 9:
		var c := UIKit.icon("coin", 46)
		add_child(c)
		c.global_position = from.get_global_rect().get_center() - Vector2(23, 23) + Vector2(randf_range(-40, 40), randf_range(-30, 30))
		var goal := to.get_global_rect().get_center() - Vector2(23, 23) + Vector2(randf_range(-22, 22), randf_range(-14, 14))
		var tw := c.create_tween()
		tw.tween_interval(i * 0.06)
		tw.tween_property(c, "global_position", goal, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(c.queue_free)


func _ready() -> void:
	if _searching:
		_process(0.0)


## The game's own faces roll through the round frame of the player who is being looked for.
func _start_reel(face: TextureRect, mine: int) -> void:
	for a in Profile.AVATARS:
		if a != mine:
			_faces.append(a)
	_faces.shuffle()
	var shader := Shader.new()
	shader.code = REEL
	_reel = ShaderMaterial.new()
	_reel.shader = shader
	_reel.set_shader_parameter("bg", Color("#7a2030"))
	face.material = _reel
	face.name = "Reel"


func _turn_reel(delta: float) -> void:
	_reel_at += delta / FACE_SECONDS
	var i := int(_reel_at)
	if i != _reel_face:
		_reel_face = i
		(find_child("Reel", true, false) as TextureRect).texture = UIKit.tex("avatar_%d" % _faces[i % _faces.size()])
		_reel.set_shader_parameter("next", UIKit.tex("avatar_%d" % _faces[(i + 1) % _faces.size()]))
	_reel.set_shader_parameter("shift", smoothstep(0.0, 1.0, minf(1.0, fmod(_reel_at, 1.0) / 0.7)))


func search_for(seconds: float) -> void:
	_left = seconds


func _process(delta: float) -> void:
	_left -= delta
	if _searching:
		_count.text = "Finding a player  %d s" % maxi(0, ceili(_left))
		_turn_reel(delta)
		return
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
