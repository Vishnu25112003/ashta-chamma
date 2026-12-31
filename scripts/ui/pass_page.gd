class_name PassPage
extends Control
## Season Pass: steps in the middle, plain free rewards on the left, framed premium rewards on the right.

const HEAD := Color("#3a1466")
const ROYAL := Color("#5a1fa0")   # premium coins and gems
const SPECIAL := Color("#b0145a")  # premium items
const FREE_W := 286.0
const MID_W := 74.0
const PAID_W := 324.0

var home: HomeUI
var _head: VBoxContainer
var _body: VBoxContainer
var _foot: VBoxContainer
var _rays := ShaderMaterial.new()  # shared, one quad a card: Drawn.rays() on 15 cards is too slow on phones


func _init(p_home: HomeUI) -> void:
	home = p_home
	_rays.shader = Shader.new()
	_rays.shader.code = "shader_type canvas_item; void fragment() { vec2 p = UV - 0.5; float beam = smoothstep(0.1, 0.5, cos(atan(p.y, p.x) * 12.0)); COLOR.a *= beam * (1.0 - smoothstep(0.0, 0.5, length(p))); }"
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_body = home._column(self, "Season Pass")
	_body.add_theme_constant_override("separation", 0)
	var scroll := _body.get_parent() as Control
	_head = VBoxContainer.new()
	_head.size_flags_horizontal = SIZE_SHRINK_CENTER
	_head.custom_minimum_size.x = 684
	_foot = _head.duplicate()
	scroll.add_sibling(_foot)
	scroll.get_parent().add_child(_head)
	scroll.get_parent().move_child(_head, 1)
	home._refreshers.append(refresh)


func refresh() -> void:
	if not is_visible_in_tree():
		return
	var t: float = Profile.now()
	Profile.roll(t)
	var points: int = Profile.data["pass_points"]
	var n: int = Profile.PASS_FREE.size()
	var step := mini(points / Profile.PASS_STEP, n)
	var paid: bool = Profile.pass_premium(t)
	for c: Control in [_head, _body, _foot]:
		home._clear(c)

	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.box(HEAD, 20, UIKit.FRAME, 3, Vector4(18, 10, 18, 12)))
	_head.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	p.add_child(h)
	h.add_child(UIKit.icon("crown", 78))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(v)
	var line := HBoxContainer.new()
	v.add_child(line)
	var l := UIKit.label("Step %d of %d" % [step, n], 28, UIKit.GOLD, 5)
	l.add_theme_font_override("font", UIKit.font(800))
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	line.add_child(l)
	line.add_child(UIKit.icon("clock", 34))
	line.add_child(UIKit.label(UIKit.time_left(Profile.season_seconds_left(t)), 24, UIKit.CREAM, 4))
	var bar := UIKit.bar("bar_xp", 420, 30)
	bar.max_value = Profile.PASS_STEP
	bar.value = Profile.PASS_STEP if step == n else points % Profile.PASS_STEP
	v.add_child(bar)
	var bt := UIKit.centred(UIKit.label("Complete" if step == n else "%d/%d" % [points % Profile.PASS_STEP, Profile.PASS_STEP], 20, UIKit.CREAM, 5))
	bt.set_anchors_preset(PRESET_FULL_RECT)
	bar.add_child(bt)
	var i := UIKit.round_button("", 58, "wood", "i")
	i.tooltip_text = "How to get points"
	i.size_flags_vertical = SIZE_SHRINK_CENTER
	i.pressed.connect(_explain)
	h.add_child(i)
	var names := HBoxContainer.new()
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.add_theme_constant_override("separation", int(MID_W))
	_head.add_child(names)
	var free := UIKit.centred(UIKit.label("Free", 26, UIKit.CREAM, 5))
	free.custom_minimum_size.x = FREE_W
	free.size_flags_vertical = SIZE_SHRINK_END
	free.add_theme_stylebox_override("normal", UIKit.box(Color("#4a0d17"), 12, UIKit.EDGE, 2, Vector4(4, 4, 4, 4)))
	names.add_child(free)
	var gold := PanelContainer.new()
	gold.custom_minimum_size = Vector2(PAID_W, 66)
	gold.add_theme_stylebox_override("panel", UIKit.row_box(true, Vector4(12, 4, 12, 6)))
	names.add_child(gold)
	var g := HBoxContainer.new()
	g.alignment = BoxContainer.ALIGNMENT_CENTER
	g.add_theme_constant_override("separation", 10)
	gold.add_child(g)
	g.add_child(UIKit.icon("crown", 48))
	g.add_child(UIKit.title("Premium", 34))
	if not paid:
		g.add_child(UIKit.icon("lock", 32))

	for k in n:
		_body.add_child(_step(k, step, t))
	if not paid:
		var b := UIKit.pill_button("Get Premium  ₹%d" % Profile.PASS_INR, "orange", "crown", Vector2(460, 84) if not UIKit.wide else Vector2(330, 64), 32 if not UIKit.wide else 24)
		b.pressed.connect(open_buy)
		(h if UIKit.wide else _foot).add_child(b)
	home._let_scroll(_body)


func _step(k: int, step: int, t: float) -> Control:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = SIZE_SHRINK_CENTER
	row.add_theme_constant_override("separation", 0)
	row.add_child(_free(k, step, t))
	var mid := Control.new()  # the chain with this step's number
	mid.custom_minimum_size = Vector2(MID_W, 176)
	mid.mouse_filter = MOUSE_FILTER_IGNORE
	var rail := ColorRect.new()
	rail.color = UIKit.FRAME if k < step else UIKit.EDGE
	rail.position = Vector2(MID_W / 2 - 5, 0)
	rail.size = Vector2(10, 176)
	rail.mouse_filter = MOUSE_FILTER_IGNORE
	mid.add_child(rail)
	var badge := Panel.new()
	badge.add_theme_stylebox_override("panel", UIKit.box(UIKit.FRAME if k < step else Color("#4a2a18"), 10, UIKit.GOLD, 3))
	badge.size = Vector2(52, 52)
	badge.pivot_offset = Vector2(26, 26)
	badge.position = Vector2(MID_W / 2 - 26, 62)
	badge.rotation = PI / 4
	badge.mouse_filter = MOUSE_FILTER_IGNORE
	mid.add_child(badge)
	var num := UIKit.centred(UIKit.label(str(k + 1), 28, UIKit.DARK if k < step else UIKit.CREAM, 0))
	num.add_theme_font_override("font", UIKit.font(800))
	num.position = Vector2(MID_W / 2 - 30, 60)
	num.size = Vector2(60, 56)
	mid.add_child(num)
	row.add_child(mid)
	row.add_child(_premium(k, step, t))
	return row


func _free(k: int, step: int, t: float) -> Control:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(FREE_W, 176)
	p.add_theme_stylebox_override("panel", UIKit.box(Color("#4a0d17"), 0, Color(1, 1, 1, 0.08), 1, Vector4(6, 6, 6, 6)))
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 8)
	p.add_child(h)
	var card := UIKit.reward_card(Profile.PASS_FREE[k], Vector2(130, 148))
	h.add_child(card)
	if _taken(k, false):
		card.modulate = Color(0.55, 0.55, 0.55)
	h.add_child(_action(k, false, step, t))
	return p


## A gold-framed royal card with the reward large in a glow; items get their own colour and turning rays.
func _premium(k: int, step: int, t: float) -> Control:
	var r: Dictionary = Profile.PASS_PAID[k]
	var special := r.has("item")
	var look := UIKit.reward_look(r)
	var holder := MarginContainer.new()
	holder.custom_minimum_size = Vector2(PAID_W, 176)
	holder.add_theme_constant_override("margin_top", 4)
	holder.add_theme_constant_override("margin_bottom", 4)
	var card := UIKit.framed_card(Vector2(PAID_W, 168), SPECIAL if special else ROYAL, false)
	holder.add_child(card)
	var glow := ColorRect.new()
	glow.material = _rays
	glow.color = Color(UIKit.GOLD, 0.55 if special else 0.25)
	glow.size = Vector2(230, 230)
	glow.position = Vector2(98, 66) - Vector2.ONE * 115
	glow.mouse_filter = MOUSE_FILTER_IGNORE
	card.get_node("Inner").add_child(glow)
	var pic := UIKit.icon("coin", 104)
	pic.texture = look[0]
	pic.position = Vector2(53, 14)
	pic.size = Vector2(104, 104)
	card.add_child(pic)
	var l := UIKit.centred(UIKit.label(look[1], 34 if look[1].length() < 8 else 25, UIKit.GOLD, 8))
	l.add_theme_font_override("font", UIKit.font(800))
	l.position = Vector2(14, 112)
	l.size = Vector2(182, 46)
	card.add_child(l)
	var side := CenterContainer.new()
	side.position = Vector2(186, 14)
	side.size = Vector2(124, 140)
	side.mouse_filter = MOUSE_FILTER_IGNORE
	card.add_child(side)
	side.add_child(_action(k, true, step, t))
	if _taken(k, true):
		pic.modulate = Color(0.6, 0.6, 0.6)
		glow.hide()
	return holder


func _taken(k: int, paid: bool) -> bool:
	return Profile.data["pass_paid" if paid else "pass_free"].any(func(x: Variant) -> bool: return int(x) == k)


## What can be done with a reward now: "Taken", the Get button or the lock.
func _action(k: int, paid: bool, step: int, t: float) -> Control:
	if _taken(k, paid):
		return UIKit.label("Taken", 23, UIKit.GOOD, 4)
	if Profile.pass_ready(k, paid, t):
		var b := UIKit.pill_button("Get", "green", "", Vector2(120, 64), 30)
		b.pressed.connect(func() -> void:
			var res := await home.act("pass", [k, paid])
			if res.has("coins"):
				home.show_rewards(home.split_rewards(res)))
		return b
	var lock := UIKit.round_button("lock", 72, "wood")
	lock.tooltip_text = "Locked"
	lock.size_flags_vertical = SIZE_SHRINK_CENTER
	lock.pressed.connect(func() -> void:
		if paid and not Profile.pass_premium(t):
			open_buy()
		else:
			home.toast("Reach step %d to get this" % (k + 1)))
	return lock


func _explain() -> void:
	var v := home.open_popup("Pass points")
	home._note(v, "%d points open one step. A new season starts every %d days; rewards you did not take are gone then." % [Profile.PASS_STEP, Profile.PASS_DAYS], UIKit.CREAM)
	for e in [["trophy", "Win an arena match", Profile.PASS_WIN], ["pawn", "Lose an arena match", Profile.PASS_LOSS], ["star", "Finish a daily task", Profile.PASS_TASK], ["gift", "Daily streak", Profile.PASS_DAILY]]:
		var r := home._setting_row(v, e[1])
		r.add_child(UIKit.icon(e[0], 48))
		r.add_child(UIKit.label("+%d" % e[2], 32, UIKit.GOLD, 5))


func open_buy() -> void:
	var v := home.open_popup("Get Premium", 684)
	home._note(v, "Get all of these as you climb, for this season:", UIKit.CREAM)
	var sum := {"coins": 0, "gems": 0}
	var cards: Array[Control] = []
	for r: Dictionary in Profile.PASS_PAID:
		if r.has("item"):
			cards.append(UIKit.reward_card(r, Vector2(150, 170)))
		for k: String in sum:
			sum[k] += r.get(k, 0)
	cards.push_front(UIKit.reward_card({"gems": sum["gems"]}, Vector2(150, 170)))
	cards.push_front(UIKit.reward_card({"coins": sum["coins"]}, Vector2(150, 170)))
	v.add_child(UIKit.card_rows(cards, 3, 12))
	home._note(v, "You also get the premium rewards of the steps you have already reached. Only looks, gems and coins: it never makes your throws better.")
	var b := UIKit.pill_button("₹%d" % Profile.PASS_INR, "green", "", Vector2(320, 100), 42)
	b.pressed.connect(home._buy_with_money)
	v.add_child(b)
