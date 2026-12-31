class_name RewardShow
extends TextureRect
## Opens a chest (or a present) on a lit stage: each reward rises as a big card and flies to the balance,
## then everything is shown together. The rewards are already in the account: this only shows them.
## A tap skips ahead.

signal closed

const GEM := Color("#6a1fb0")
const COIN := Color("#d9641a")

var _rewards: Array
var _chest: int
var _title: String
var _note: String
var _tapped := false
var _wallet := {}  # "coins" / "gems" -> {pill, value: Label, shown: int}


## rewards: see UIKit.reward_look. chest: 0-2, or -1 for a present.
func _init(rewards: Array, chest := -1, title := "You got", note := "") -> void:
	_rewards = rewards
	_chest = chest
	_title = title
	_note = note
	texture = _radial([Color("#c8323a"), Color("#8a1722"), Color("#2c070c")], [0.0, 0.45, 1.0])
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


static func _radial(colors: Array, at: Array) -> GradientTexture2D:
	var g := Gradient.new()
	g.colors = PackedColorArray(colors)
	g.offsets = PackedFloat32Array(at)
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 256
	t.height = 256
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 1.0)
	return t


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		_tapped = true


func _unhandled_key_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_accept"):
		_tapped = true


func _wait(sec: float) -> void:
	_tapped = false
	var end := Time.get_ticks_msec() + sec * 1000.0
	while not _tapped and Time.get_ticks_msec() < end:
		await get_tree().process_frame


func _ready() -> void:
	await get_tree().process_frame  # the size is known now
	_build_wallet()
	var side := minf(size.x * 0.54, size.y * 0.42)
	var floor_y := size.y * (0.56 if size.y > size.x else 0.5)  # top of the chest
	var mouth := Vector2(size.x / 2, floor_y + side * 0.42)  # where the light comes out
	var rays := Drawn.rays(side * 3.0)
	rays.position = mouth - Vector2.ONE * side * 1.5
	rays.modulate.a = 0.0
	add_child(rays)
	var shadow := _spot(Color(0, 0, 0, 0.5), Vector2(side * 1.25, side * 0.3))
	shadow.position = Vector2(size.x / 2 - side * 0.625, floor_y + side * 0.83)
	add_child(shadow)
	var box := UIKit.icon("gift" if _chest < 0 else "chest_%d" % _chest, side)
	box.size = Vector2(side, side)
	box.pivot_offset = Vector2(side / 2, side)
	var at := Vector2(size.x / 2 - side / 2, floor_y)
	box.position = at - Vector2(0, size.y * 0.5)
	add_child(box)
	var tw := box.create_tween()
	tw.tween_property(box, "position", at, 0.3).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(box, "scale", Vector2(1.12, 0.86), 0.07)
	tw.tween_property(box, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for a in [-0.06, 0.06, -0.09, 0.09, -0.11, 0.11, 0.0]:
		tw.tween_property(box, "rotation", a, 0.07)
	await _wait(1.1)
	tw.kill()
	box.position = at
	box.scale = Vector2.ONE
	box.rotation = 0.0
	if _chest >= 0:
		box.texture = UIKit.tex("icon_chest_open_%d" % _chest)
	Sfx.play("levelup")
	box.scale = Vector2(1.18, 0.84)
	box.create_tween().tween_property(box, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	rays.create_tween().tween_property(rays, "modulate:a", 1.0, 0.3)
	var light := _spot(Color("#fff0b0"), Vector2(side * 1.1, side * 0.6))
	light.position = mouth - light.size / 2
	add_child(light)
	var breathe := light.create_tween().set_loops()
	breathe.tween_property(light, "modulate:a", 0.55, 0.7)
	breathe.tween_property(light, "modulate:a", 0.95, 0.7)
	_sparkles(mouth, side)
	var left := UIKit.tag("", UIKit.GOLD)
	left.add_theme_font_size_override("font_size", 26)
	left.position = Vector2(size.x / 2 + side * 0.5, floor_y + side * 0.78)
	add_child(left)
	var hint := UIKit.centred(UIKit.label("Tap to continue", 24, Color(UIKit.CREAM, 0.7), 4))
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hint.offset_top = -64 if size.y > size.x else -34
	add_child(hint)
	var tall := minf(size.y * 0.33, 430.0)
	var mid := Vector2(size.x / 2, floor_y - tall * 0.5 - side * 0.02)
	for i in _rewards.size():
		left.visible = i < _rewards.size() - 1
		left.text = "+%d more" % (_rewards.size() - i - 1)
		await _show_card(_rewards[i], Vector2(tall * 0.68, tall), mouth, mid)
	for c: Node in get_children():
		if not c.has_meta("wallet"):
			c.queue_free()
	_everything()


## Soft round light or shadow.
func _spot(c: Color, side: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = _radial([c, Color(c, c.a * 0.5), Color(c, 0.0)], [0.0, 0.4, 1.0])
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.size = side
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


func _sparkles(at: Vector2, side: float) -> void:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)  # a four-pointed star
	for y in 32:
		for x in 32:
			var v := Vector2(absf(x - 15.5), absf(y - 15.5)) / 15.5
			img.set_pixel(x, y, Color(1, 1, 1, clampf((1.0 - sqrt(v.x) - sqrt(v.y)) * 6.0, 0.0, 1.0)))
	var p := CPUParticles2D.new()
	p.texture = ImageTexture.create_from_image(img)
	p.position = at
	p.amount = 34
	p.lifetime = 1.5
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(side * 0.32, 8)
	p.direction = Vector2.UP
	p.spread = 42
	p.gravity = Vector2(0, 70)
	p.initial_velocity_min = side * 0.35
	p.initial_velocity_max = side * 1.1
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.5
	p.angle_max = 45
	var g := Gradient.new()
	g.colors = PackedColorArray([Color.WHITE, Color("#ffe48a"), Color("#ffd35c00")])
	g.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	p.color_ramp = g
	add_child(p)


# ---------------------------------------------------------------- the balance on top

func _build_wallet() -> void:
	var row := HBoxContainer.new()
	row.set_meta("wallet", true)
	row.add_theme_constant_override("separation", 12)
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	row.offset_right = -18
	row.offset_top = 24 + (76 if size.y > size.x * 1.9 else 0)  # under a phone's camera
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	for k: String in ["gems", "coins"]:
		var sum := 0
		for r: Dictionary in _rewards:
			sum += int(r.get(k, 0))
		var p := UIKit.pill("gem" if k == "gems" else "coin", "", 27)
		p.custom_minimum_size.x = 170
		row.add_child(p)
		var l: Label = p.find_child("Value", true, false)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_wallet[k] = {"pill": p, "value": l, "shown": maxi(0, int(Profile.data[k]) - sum)}
		l.text = UIKit.format_coins(_wallet[k]["shown"])


## Coins or gems fly from `from` into the balance, which counts up.
func _fly(kind: String, amount: int, from: Vector2) -> void:
	var w: Dictionary = _wallet[kind]
	var pill: Control = w["pill"]
	var to := pill.get_global_rect().position - global_position + Vector2(28, pill.size.y / 2)
	Sfx.play("coin")
	for i in mini(10, amount):
		var c := UIKit.icon("gem" if kind == "gems" else "coin", 46)
		c.size = Vector2(46, 46)
		c.position = from - Vector2(23, 23)
		add_child(c)
		var out := from + Vector2.from_angle(TAU * i / 10.0) * randf_range(50, 110)
		var tw := c.create_tween()
		tw.tween_property(c, "position", out - Vector2(23, 23), 0.18).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.tween_interval(i * 0.03)
		tw.tween_property(c, "position", to - Vector2(23, 23), 0.4).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tw.tween_callback(c.queue_free)
	var start: int = w["shown"]
	w["shown"] = start + amount
	var up := pill.create_tween()
	up.tween_interval(0.55)
	up.tween_method(func(v: float) -> void: w["value"].text = UIKit.format_coins(roundi(v)), float(start), float(start + amount), 0.35)


# ---------------------------------------------------------------- cards

func _show_card(r: Dictionary, card_size: Vector2, from: Vector2, mid: Vector2) -> void:
	var card := reward_card(r, card_size)
	card.pivot_offset = card_size / 2
	card.position = from - card_size / 2
	card.scale = Vector2(0.1, 0.1)
	add_child(card)
	var tw := card.create_tween().set_parallel(true)
	tw.tween_property(card, "position", mid - card_size / 2, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "scale:y", 1.0, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var turn := card.create_tween()  # spins once on its way up
	for x: float in [0.5, -0.7, 1.0]:
		turn.tween_property(card, "scale:x", x, 0.15)
	Sfx.play("levelup" if r.has("item") else "turn")
	await _wait(2.2 if r.has("item") else 1.5)
	tw.kill()
	turn.kill()
	card.position = mid - card_size / 2
	card.scale = Vector2.ONE
	for k: String in _wallet:
		if r.get(k, 0) > 0:
			_fly(k, r[k], mid)
	var off := card.create_tween().set_parallel(true)
	off.tween_property(card, "scale", Vector2.ONE * 0.6, 0.25).set_ease(Tween.EASE_IN)
	off.tween_property(card, "modulate:a", 0.0, 0.25)
	off.chain().tween_callback(card.queue_free)
	await _wait(0.45)


## A tall card: what it is on top, the picture in a glow, the amount (or the rarity) below.
static func reward_card(r: Dictionary, side: Vector2) -> Control:
	var look := UIKit.reward_look(r)
	var item: bool = r.get("item", "") != ""
	var root: Control
	var head: String = look[1]
	var foot := ""
	var glow := UIKit.GOLD
	if item:
		var rare := Profile.rarity(Profile.item(r["item"]))
		foot = Profile.RARITIES[rare]
		glow = Color.WHITE
		root = Control.new()
		root.custom_minimum_size = side
		var art := UIKit.icon("res://art/ui/card_rarity_%d.png" % rare, 10)
		art.stretch_mode = TextureRect.STRETCH_SCALE
		art.position = Vector2(0, -side.y * 0.165)  # the picture has room for a crown on top
		art.size = Vector2(side.x, side.y * 1.18)
		root.add_child(art)
	else:
		if not r.has("chest"):
			head = "Gems" if r.get("gems", 0) > 0 else "XP" if r.has("xp") else "Season pass" if r.has("points") else "Coins"
			foot = look[1]
		root = UIKit.framed_card(side, GEM if r.get("gems", 0) > 0 else COIN)
		var sheen := Drawn.new(side, func(d: Drawn) -> void:
			d.draw_colored_polygon(PackedVector2Array([Vector2(0, side.y * 0.62), Vector2(side.x, side.y * 0.2), side, Vector2(0, side.y)]), Color(0, 0, 0, 0.13)))
		root.get_node("Inner").add_child(sheen)
	root.size = side
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ps := side.x * (0.6 if item else 0.68)
	var rays := Drawn.rays(side.x * 0.92, glow)
	rays.position = Vector2(side.x * 0.04, side.y * 0.5 - side.x * 0.46)
	root.add_child(rays)
	var pic := UIKit.icon("coin", ps)
	pic.texture = look[0]
	pic.size = Vector2(ps, ps)
	pic.position = Vector2((side.x - ps) / 2, side.y * 0.5 - ps / 2)
	root.add_child(pic)
	var texts := [[head, 0.12, 0.112 if head.length() < 9 else 0.09, UIKit.CREAM], [foot, 0.76, 0.1 if item else 0.17, UIKit.GOLD]]
	for t: Array in texts:
		var l := UIKit.centred(UIKit.label(t[0], int(side.x * t[2]), t[3], 8))
		l.add_theme_font_override("font", UIKit.font(800))
		l.position = Vector2(0, side.y * t[1])
		l.size = Vector2(side.x, side.y * 0.13)
		root.add_child(l)
	return root


func _everything() -> void:
	var tall := size.y > size.x
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_top = 0.0 if tall else 20.0
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 30 if tall else 10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	var ps := 300.0 if tall else 170.0
	var pic := UIKit.icon("gift" if _chest < 0 else "chest_open_%d" % _chest, ps)
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(pic)
	var glow := Drawn.rays(ps * 1.9)
	glow.show_behind_parent = true
	glow.position = Vector2.ONE * ps * -0.45
	pic.add_child(glow)
	v.add_child(UIKit.plaque(_title, Vector2(430, 104) if tall else Vector2(330, 76), 42 if tall else 32))
	var gap := Control.new()  # for the crests on the cards
	gap.custom_minimum_size.y = 14
	v.add_child(gap)
	var w := 208.0 if tall else 160.0
	var cards: Array[Control] = []
	for r: Dictionary in _rewards:
		cards.append(reward_card(r, Vector2(w, w * 1.45)))
	v.add_child(UIKit.card_rows(cards, 3, 18))
	if _note != "":
		v.add_child(UIKit.centred(UIKit.label(_note, 28 if tall else 22, UIKit.CREAM, 5)))
	var ok := UIKit.pill_button("Collect", "green", "", Vector2(340, 100) if tall else Vector2(260, 84), 40 if tall else 32)
	ok.pressed.connect(func() -> void:
		closed.emit()
		queue_free())
	v.add_child(ok)
	ok.grab_focus()
	await get_tree().process_frame
	for i in cards.size():  # one after the other
		var c := cards[i]
		c.pivot_offset = c.size / 2
		c.scale = Vector2.ZERO
		var tw := c.create_tween()
		tw.tween_interval(i * 0.12)
		tw.tween_property(c, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
