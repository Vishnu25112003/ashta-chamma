class_name HomeUI
extends Control
## Menus: home (arenas, modes, rewards), Shop, Collection, Leaderboard, Profile, Settings and the
## mode dialogs. Game actions are delegated to the table scene (`main`).

signal page_changed(page: String)

var main: Node
var arena := 0

# widgets main / tests use
var name_edit: LineEdit
var code_edit: LineEdit
var server_edit: LineEdit
var lan_list: VBoxContainer
var lan_ip_edit: LineEdit
var status_label: Label

var _pages := {}
var _nav := {}
var _page := "home"
var _top_avatar: Control
var _top_name: Label
var _top_level: Control
var _top_level_box: HBoxContainer
var _top_xp: TextureProgressBar
var _top_xp_text: Label
var _coins_pill: PanelContainer
var _card_holder: Control
var _arena_dots: HBoxContainer
var _play_btn: Button
var _gift_tile: Dictionary
var _daily_tile: Dictionary
var _lucky_tile: Dictionary
var _overlay: Control
var _dialog: Control
var _toast_tw: Tween
var _drag_x := 0.0
var _dragging := false
var _refreshers: Array[Callable] = []
var _rays: TextureRect
var _state: Control
var _busy: Control


func _init(p_main: Node) -> void:
	main = p_main
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UIKit.theme()
	arena = clampi(Profile.data["arena"], 0, Profile.ARENAS.size() - 1)
	_build()
	Profile.changed.connect(_refresh)
	_refresh()


func _process(_d: float) -> void:
	if visible and _page == "home":
		_update_reward_tiles()
		_rays.rotation += _d * 0.05


# ================================================================ layout

func _build() -> void:
	add_child(UIKit.backdrop())  # royal velvet + mandalas (the 3D table is paused behind it)
	_rays = TextureRect.new()  # slow golden light behind the arena card
	_rays.texture = UIKit.tex("glow_rays")
	_rays.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rays.custom_minimum_size = Vector2(760, 760)
	_rays.size = _rays.custom_minimum_size
	_rays.set_anchors_preset(Control.PRESET_CENTER)
	_rays.position = -_rays.size / 2 + Vector2(0, -10)
	_rays.pivot_offset = _rays.size / 2
	_rays.modulate = Color(1, 1, 1, 0.22)
	_rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rays)

	for p in ["home", "shop", "collection", "leaders", "profile"]:
		var c := Control.new()
		c.set_anchors_preset(Control.PRESET_FULL_RECT)
		c.offset_top = 92
		c.offset_bottom = -92
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.visible = p == "home"
		add_child(c)
		_pages[p] = c
	_build_home(_pages["home"])
	_build_shop(_pages["shop"], "shop")
	_build_shop(_pages["collection"], "collection")
	_build_leaders(_pages["leaders"])
	_build_profile(_pages["profile"])
	_build_top_bar()
	_build_nav()

	status_label = UIKit.label("", 22, UIKit.CREAM, 6)
	status_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	status_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	status_label.offset_top = -136
	status_label.offset_bottom = -100
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.custom_minimum_size.x = 700
	status_label.offset_left = -350
	status_label.offset_right = 350
	add_child(status_label)

	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overlay)


func _bar_style(img: String, top: bool) -> StyleBoxTexture:
	var sb := UIKit.sb_tex(img, 0, Vector4(16, 4, 16, 4))
	sb.texture_margin_top = 4 if top else 22
	sb.texture_margin_bottom = 22 if top else 4
	if top:
		sb.content_margin_bottom = 18
	else:
		sb.content_margin_top = 16
	return sb


func _build_top_bar() -> void:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", _bar_style("bar_top", true))
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.custom_minimum_size.y = 100
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	bar.add_child(h)

	var me := Button.new()  # tapping your chip opens the profile
	me.flat = true
	me.custom_minimum_size = Vector2(340, 78)
	me.pressed.connect(show_page.bind("profile"))
	me.tooltip_text = "Your profile"
	h.add_child(me)
	var mh := HBoxContainer.new()
	mh.add_theme_constant_override("separation", 10)
	mh.set_anchors_preset(Control.PRESET_FULL_RECT)
	mh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	me.add_child(mh)
	_top_avatar = Control.new()
	_top_avatar.custom_minimum_size = Vector2(72, 72)
	_top_avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_top_avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mh.add_child(_top_avatar)
	var mv := VBoxContainer.new()
	mv.alignment = BoxContainer.ALIGNMENT_CENTER
	mv.add_theme_constant_override("separation", -4)
	mv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mh.add_child(mv)
	_top_name = UIKit.label("", 24)
	mv.add_child(_top_name)
	_top_level_box = HBoxContainer.new()
	_top_level_box.add_theme_constant_override("separation", 6)
	_top_level_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mv.add_child(_top_level_box)
	_top_xp = UIKit.bar("bar_xp", 150, 16)
	_top_xp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_top_xp_text = UIKit.label("", 15, UIKit.MUTED, 3)

	var title := TextureRect.new()  # the logo's gold title
	title.texture = UIKit.tex("logo_title")
	title.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	title.custom_minimum_size = Vector2(220, 76)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(title)

	var coins := HBoxContainer.new()
	coins.add_theme_constant_override("separation", -12)
	coins.alignment = BoxContainer.ALIGNMENT_END
	coins.custom_minimum_size.x = 260
	h.add_child(coins)
	_coins_pill = UIKit.pill("coin", "0", 26)
	_coins_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_coins_pill.custom_minimum_size.x = 176
	coins.add_child(_coins_pill)
	var plus := UIKit.button("+", "green", Vector2(50, 50), 30)
	plus.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	plus.tooltip_text = "Get more coins"
	plus.pressed.connect(show_page.bind("shop"))
	coins.add_child(plus)
	var gear := UIKit.round_button("gear", 66)
	gear.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gear.tooltip_text = "Settings"
	gear.pressed.connect(open_settings)
	h.add_child(gear)


func _build_nav() -> void:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", _bar_style("bar_bottom", false))
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.custom_minimum_size.y = 100
	add_child(bar)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 8)
	bar.add_child(h)
	for e in [["shop", "Shop", "bag"], ["collection", "Collection", "pawn"], ["home", "Home", "home"],
			["leaders", "Leaders", "trophy"], ["profile", "Profile", "profile"]]:
		var b := Button.new()
		b.text = e[1]
		b.icon = UIKit.tex("icon_" + e[2])
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.add_theme_constant_override("icon_max_width", 46)
		b.add_theme_font_size_override("font_size", 17)
		b.custom_minimum_size = Vector2(150, 80)
		b.pressed.connect(show_page.bind(e[0]))
		UIKit.press_bounce(b)
		h.add_child(b)
		_nav[e[0]] = b
	_style_nav()


func _style_nav() -> void:
	for k: String in _nav:
		var b: Button = _nav[k]
		var on := k == _page
		var sb: StyleBox
		if on:  # the open tab is a raised purple card
			sb = UIKit.sb_tex("card_purple", 34, Vector4(10, 4, 10, 12))
		else:
			sb = StyleBoxEmpty.new()
			sb.content_margin_top = 4
			sb.content_margin_bottom = 4
		for st in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(st, sb)
		var fc := UIKit.CREAM if on else UIKit.MUTED
		for k2 in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(k2, fc)
		b.modulate = Color.WHITE if on else Color(0.85, 0.85, 0.9)


func show_page(p: String) -> void:
	close_dialog()
	_page = p
	for k: String in _pages:
		_pages[k].visible = k == p
	_style_nav()
	if p == "leaders":
		_refresh_leaders()
	page_changed.emit(p)
	_refresh()
	UIKit.pop_in(_pages[p], 0.18)


# ================================================================ home page

func _build_home(page: Control) -> void:
	# Left: round reward buttons with a "ready" dot and a timer underneath
	var left := VBoxContainer.new()
	left.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	left.grow_vertical = Control.GROW_DIRECTION_BOTH
	left.offset_left = 30
	left.add_theme_constant_override("separation", 6)
	page.add_child(left)
	_daily_tile = _reward_tile(left, "gift", "Daily Reward", open_daily, "red")
	_lucky_tile = _reward_tile(left, "res://art/ui/cowrie_icon.png", "Lucky Throw", _on_lucky)
	_gift_tile = _reward_tile(left, "bag", "Free Coins", _on_gift)

	# Centre: arena carousel + PLAY
	var mid := VBoxContainer.new()
	mid.set_anchors_preset(Control.PRESET_CENTER)
	mid.grow_horizontal = Control.GROW_DIRECTION_BOTH
	mid.grow_vertical = Control.GROW_DIRECTION_BOTH
	mid.offset_left = -40
	mid.offset_right = -40
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.add_theme_constant_override("separation", 8)
	page.add_child(mid)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	mid.add_child(row)
	var prev := UIKit.round_button("", 60, "purple", "<")
	prev.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prev.pressed.connect(func() -> void: _set_arena(arena - 1, -1))
	prev.tooltip_text = "Previous arena"
	row.add_child(prev)
	_card_holder = Control.new()
	_card_holder.custom_minimum_size = Vector2(430, 318)
	_card_holder.clip_contents = true
	_card_holder.mouse_filter = Control.MOUSE_FILTER_STOP
	_card_holder.gui_input.connect(_on_card_input)
	row.add_child(_card_holder)
	var next := UIKit.round_button("", 60, "purple", ">")
	next.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	next.pressed.connect(func() -> void: _set_arena(arena + 1, 1))
	next.tooltip_text = "Next arena"
	row.add_child(next)
	_arena_dots = HBoxContainer.new()
	_arena_dots.alignment = BoxContainer.ALIGNMENT_CENTER
	_arena_dots.add_theme_constant_override("separation", 8)
	mid.add_child(_arena_dots)
	_play_btn = UIKit.button("PLAY", "green", Vector2(320, 84), 42)
	_play_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_play_btn.add_theme_font_override("font", UIKit.font(800))
	_play_btn.pressed.connect(_on_play)
	mid.add_child(_play_btn)
	var pulse := _play_btn.create_tween().set_loops()
	pulse.tween_property(_play_btn, "scale", Vector2.ONE * 1.04, 0.7).set_trans(Tween.TRANS_SINE)
	pulse.tween_property(_play_btn, "scale", Vector2.ONE, 0.7).set_trans(Tween.TRANS_SINE)
	_show_arena_card(0)

	# Right: more ways to play, as big glossy cards
	var right := VBoxContainer.new()
	right.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	right.grow_vertical = Control.GROW_DIRECTION_BOTH
	right.offset_right = -30
	right.add_theme_constant_override("separation", 12)
	page.add_child(right)
	for e in [["vs Computer", "Practice offline", "orange", "pawn", open_cpu],
			["Play with Friends", "Private room code", "red", "chat", open_friends],
			["Same Wi-Fi", "No internet needed", "blue", "wifi", open_wifi],
			["Pass & Play", "One phone, 2-4 players", "green", "pawn_white", open_pass]]:
		var b := UIKit.card_button(e[0], e[1], e[2], e[3], Vector2(300, 86))
		b.pressed.connect(e[4])
		right.add_child(b)


func _page_ribbon(t: String) -> Control:
	var r := UIKit.ribbon(t, 360, 30)
	r.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return r


func _section_label(t: String) -> Label:
	var l := UIKit.label(t, 16, UIKit.MUTED, 4)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _reward_tile(parent: Control, icon_name: String, text: String, cb: Callable, color := "purple") -> Dictionary:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", -6)
	box.custom_minimum_size.x = 132
	parent.add_child(box)
	var b := UIKit.round_button(icon_name, 92, color)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(cb)
	b.tooltip_text = text
	box.add_child(b)
	var name_l := UIKit.label(text, 18, UIKit.CREAM, 5)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(name_l)
	var sub := UIKit.label("", 16, UIKit.GOOD, 4)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	var dot := UIKit.notify_dot(22)
	dot.position = Vector2(68, 2)
	b.add_child(dot)
	return {"button": b, "sub": sub, "dot": dot}


func _update_reward_tiles() -> void:
	var t: float = Profile.now()
	var ds: Dictionary = Profile.daily_status(t)
	_daily_tile["sub"].text = ("Day %d · Ready!" % (ds["day"] + 1)) if ds["ready"] else "Come back tomorrow"
	_daily_tile["sub"].add_theme_color_override("font_color", UIKit.GOOD if ds["ready"] else UIKit.MUTED)
	_daily_tile["dot"].visible = ds["ready"]
	var lr: bool = Profile.lucky_ready(t)
	_lucky_tile["sub"].text = "1 free throw!" if lr else "Tomorrow"
	_lucky_tile["sub"].add_theme_color_override("font_color", UIKit.GOOD if lr else UIKit.MUTED)
	_lucky_tile["dot"].visible = lr
	var left: int = Profile.gift_seconds_left(t)
	_gift_tile["sub"].text = "Collect %d" % Profile.GIFT_COINS if left == 0 else "%02d:%02d:%02d" % [left / 3600, left / 60 % 60, left % 60]
	_gift_tile["sub"].add_theme_color_override("font_color", UIKit.GOOD if left == 0 else UIKit.MUTED)
	_gift_tile["dot"].visible = left == 0


# ---------------------------------------------------------------- arena cards

func _arena_card(i: int) -> Control:
	var a: Dictionary = Profile.ARENAS[i]
	var unlocked: bool = Profile.arena_unlocked(i)
	var card := Control.new()
	card.custom_minimum_size = Vector2(430, 318)
	card.size = card.custom_minimum_size
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := UIKit.panel("royal", Vector4(18, 40, 18, 16))
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.offset_top = 26
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(frame)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(v)
	# picture window: the board art over the arena's felt colour
	var win := PanelContainer.new()
	var wsb := StyleBoxFlat.new()
	wsb.bg_color = Color(a["felt"])
	wsb.border_color = UIKit.FRAME
	wsb.set_border_width_all(3)
	wsb.set_corner_radius_all(14)
	win.add_theme_stylebox_override("panel", wsb)
	win.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	win.size_flags_vertical = Control.SIZE_EXPAND_FILL
	win.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(win)
	var art := TextureRect.new()
	art.texture = UIKit.tex("logo_board")
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.modulate = Color(1, 1, 1, 0.9)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	win.add_child(art)
	# arena colour wash, darker at the bottom for the numbers
	var grad := Gradient.new()
	grad.set_color(0, Color(Color(a["felt"]), 0.15))
	grad.set_color(1, Color(Color(a["felt"]).darkened(0.55), 0.92))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	var tr := TextureRect.new()
	tr.texture = gt
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	win.add_child(tr)
	var info := VBoxContainer.new()
	info.alignment = BoxContainer.ALIGNMENT_END
	info.add_theme_constant_override("separation", 0)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	win.add_child(info)
	var g := HBoxContainer.new()
	g.alignment = BoxContainer.ALIGNMENT_CENTER
	g.add_theme_constant_override("separation", 26)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(g)
	for e in [["ENTRY", "coin", a["fee"]], ["WIN UP TO", "trophy", Profile.prize(i, 1)]]:
		var col := VBoxContainer.new()
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_theme_constant_override("separation", -6)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		g.add_child(col)
		var cap := UIKit.label(e[0], 15, UIKit.CREAM, 4)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(cap)
		var hv := HBoxContainer.new()
		hv.alignment = BoxContainer.ALIGNMENT_CENTER
		hv.add_theme_constant_override("separation", 4)
		hv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(hv)
		hv.add_child(UIKit.icon(e[1], 42))
		var val := UIKit.label(UIKit.format_coins(e[2]), 32, UIKit.GOLD, 8)
		val.add_theme_font_override("font", UIKit.font(800))
		hv.add_child(val)
	var split := UIKit.label("1st %s  ·  2nd %s  ·  3rd %s" % [UIKit.format_coins(Profile.prize(i, 1)),
		UIKit.format_coins(Profile.prize(i, 2)), UIKit.format_coins(Profile.prize(i, 3))], 16, UIKit.CREAM, 4)
	split.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_child(split)
	var players := UIKit.label("4 PLAYERS  ·  ONLINE  ·  LEVEL %d+" % a["level"], 15, UIKit.MUTED, 3)
	players.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(players)
	var rib := UIKit.ribbon(a["name"], 330, 26)
	rib.position = Vector2((card.custom_minimum_size.x - 330) / 2, 0)
	rib.size = Vector2(330, 86)
	card.add_child(rib)
	if not unlocked:
		var lock := ColorRect.new()
		lock.color = Color(0.02, 0.02, 0.08, 0.66)
		lock.set_anchors_preset(Control.PRESET_FULL_RECT)
		lock.offset_left = 16
		lock.offset_top = 70
		lock.offset_right = -16
		lock.offset_bottom = -40
		lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(lock)
		var lv := VBoxContainer.new()
		lv.set_anchors_preset(Control.PRESET_FULL_RECT)
		lv.alignment = BoxContainer.ALIGNMENT_CENTER
		lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lock.add_child(lv)
		var li := UIKit.icon("lock", 76)
		li.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		lv.add_child(li)
		var ll := UIKit.label("Reach level %d" % a["level"], 28, UIKit.GOLD, 8)
		ll.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lv.add_child(ll)
	return card


func _show_arena_card(dir: int) -> void:
	var old: Array = _card_holder.get_children()
	var card := _arena_card(arena)
	_card_holder.add_child(card)
	if dir != 0:
		card.position.x = 440 * dir
		var tw := card.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(card, "position:x", 0.0, 0.25)
		for o: Control in old:
			tw.tween_property(o, "position:x", -440.0 * dir, 0.25)
		tw.chain().tween_callback(func() -> void:
			for o: Node in old:
				o.queue_free())
	else:
		for o: Node in old:
			o.queue_free()
	for ch in _arena_dots.get_children():
		ch.queue_free()
	for i in Profile.ARENAS.size():
		var d := Panel.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = UIKit.GOLD if i == arena else Color(1, 1, 1, 0.3)
		sb.set_corner_radius_all(6)
		d.add_theme_stylebox_override("panel", sb)
		d.custom_minimum_size = Vector2(26 if i == arena else 12, 12)
		_arena_dots.add_child(d)
	_refresh_play()


func _set_arena(i: int, dir: int) -> void:
	i = clampi(i, 0, Profile.ARENAS.size() - 1)
	if i == arena:
		return
	arena = i
	Profile.data["arena"] = i
	_show_arena_card(dir)


func _on_card_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_dragging = true
			_drag_x = 0.0
		elif _dragging:
			_dragging = false
			if absf(_drag_x) > 50.0:
				_set_arena(arena - signi(int(_drag_x)), -signi(int(_drag_x)))
			elif Profile.arena_unlocked(arena):
				_on_play()
	elif e is InputEventMouseMotion and _dragging:
		_drag_x += e.relative.x


func _refresh_play() -> void:
	var a: Dictionary = Profile.ARENAS[arena]
	_play_btn.text = "PLAY" if Profile.arena_unlocked(arena) else "LOCKED"
	_play_btn.disabled = not Profile.arena_unlocked(arena)


func _on_play() -> void:
	var a: Dictionary = Profile.ARENAS[arena]
	if not Profile.arena_unlocked(arena):
		toast("Reach level %d to play in %s" % [a["level"], a["name"]])
		return
	if Profile.data["coins"] < a["fee"]:
		toast("You need %s coins. Collect free coins in Rewards." % UIKit.format_coins(a["fee"]), true)
		return
	Profile.save()
	main.start_arena(arena)


# ================================================================ refresh

func _refresh() -> void:
	if _top_name == null:
		return
	_top_name.text = Profile.display_name()
	for ch in _top_avatar.get_children():
		ch.queue_free()
	var av := UIKit.avatar(Profile.data["avatar"], 68)
	_top_avatar.add_child(av)
	for ch in _top_level_box.get_children():
		_top_level_box.remove_child(ch)
		if ch != _top_xp and ch != _top_xp_text:
			ch.queue_free()
	_top_level_box.add_child(UIKit.level_badge(Profile.data["level"], 34))
	_top_level_box.add_child(_top_xp)
	_top_level_box.add_child(_top_xp_text)
	_top_xp.max_value = Profile.xp_needed(Profile.data["level"])
	_top_xp.value = Profile.data["xp"]
	_top_xp_text.text = "%d/%d" % [Profile.data["xp"], Profile.xp_needed(Profile.data["level"])]
	_set_pill_value(_coins_pill, UIKit.format_coins(Profile.data["coins"]))
	for f: Callable in _refreshers:
		f.call()


func _set_pill_value(p: Control, text: String) -> void:
	var l := p.find_child("Value", true, false) as Label
	if l:
		l.text = text


## Re-draws the arena card (after a level-up the lock disappears).
func refresh_arenas() -> void:
	_show_arena_card(0)


# ================================================================ dialogs

func toast(text: String, bad := false) -> void:
	status_label.text = text
	status_label.add_theme_color_override("font_color", UIKit.BAD if bad else UIKit.CREAM)
	if _toast_tw:
		_toast_tw.kill()
	status_label.modulate.a = 1.0
	_toast_tw = create_tween()
	_toast_tw.tween_interval(3.0)
	_toast_tw.tween_property(status_label, "modulate:a", 0.0, 0.5)


func open_dialog(title: String, width := 560.0) -> VBoxContainer:
	close_dialog()
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.01, 0.06, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			close_dialog())
	_overlay.add_child(dim)
	var holder := VBoxContainer.new()  # ribbon overlaps the panel's top edge
	holder.set_anchors_preset(Control.PRESET_CENTER)
	holder.grow_horizontal = Control.GROW_DIRECTION_BOTH
	holder.grow_vertical = Control.GROW_DIRECTION_BOTH
	holder.add_theme_constant_override("separation", -40)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.add_child(holder)
	var rib := UIKit.ribbon(title, maxf(340.0, minf(width - 60.0, 120.0 + title.length() * 17.0)), 30)
	rib.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rib.z_index = 1
	var p := UIKit.panel("royal", Vector4(34, 50, 34, 30))
	p.custom_minimum_size.x = width
	holder.add_child(p)
	holder.add_child(rib)
	holder.move_child(rib, 0)
	p.gui_input.connect(func(e: InputEvent) -> void: p.accept_event())
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	var x := UIKit.round_button("", 58, "red", "X")
	x.tooltip_text = "Close"
	x.pressed.connect(close_dialog)
	dim.add_child(x)  # not inside the panel: containers would stretch it
	p.item_rect_changed.connect(func() -> void:
		x.position = p.global_position - dim.global_position + Vector2(p.size.x - 50, -18))
	_dialog = dim
	p.ready.connect(func() -> void: UIKit.pop_in(holder))
	return v


func close_dialog() -> void:
	if _dialog and is_instance_valid(_dialog):
		_dialog.queue_free()
		if main.has_method("_on_dialog_closed"):
			main._on_dialog_closed()
	_dialog = null


func _row(parent: Control, sep := 12) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	r.add_theme_constant_override("separation", sep)
	parent.add_child(r)
	return r


func _note(parent: Control, text: String, color := UIKit.MUTED) -> Label:
	var l := UIKit.label(text, 19, color, 3)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l


func open_cpu() -> void:
	var v := open_dialog("vs Computer")
	_note(v, "Practice offline. No entry fee; you earn half XP.")
	var r := _row(v)
	for n in [1, 2, 3]:
		var b := UIKit.button("%d opponent%s" % [n, "" if n == 1 else "s"], "gold", Vector2(160, 66), 22)
		b.pressed.connect(func() -> void:
			close_dialog()
			main._start_game(n + 1, n))
		r.add_child(b)


func open_pass() -> void:
	var v := open_dialog("Pass & Play")
	_note(v, "Friends share this device and take turns. Practice XP.")
	var r := _row(v)
	for n in [2, 3, 4]:
		var b := UIKit.button("%d players" % n, "gold", Vector2(160, 66), 22)
		b.pressed.connect(func() -> void:
			close_dialog()
			main._start_game(n, 0))
		r.add_child(b)


func open_friends() -> void:
	var v := open_dialog("Play with Friends", 600)
	_note(v, "Create a room and share its code, or join a friend's room. No fee, full XP.")
	var create := UIKit.button("Create a room", "gold", Vector2(0, 66), 24, "home")
	create.pressed.connect(main._online_go.bind("create"))
	v.add_child(create)
	var r := _row(v, 10)
	code_edit.custom_minimum_size = Vector2(240, 60)
	code_edit.add_theme_font_size_override("font_size", 28)
	if code_edit.get_parent():
		code_edit.get_parent().remove_child(code_edit)
	r.add_child(code_edit)
	var join := UIKit.button("Join", "blue", Vector2(160, 64), 24)
	join.pressed.connect(main._online_go.bind("join"))
	r.add_child(join)
	var adv := HBoxContainer.new()
	adv.add_theme_constant_override("separation", 8)
	v.add_child(adv)
	adv.add_child(UIKit.label("Server", 17, UIKit.MUTED, 3))
	if server_edit.get_parent():
		server_edit.get_parent().remove_child(server_edit)
	adv.add_child(server_edit)


func open_wifi() -> void:
	var v := open_dialog("Same Wi-Fi", 620)
	_note(v, "No internet needed. One phone hosts, the others join. No fee, full XP.")
	var host := UIKit.button("Host a game on this Wi-Fi", "gold", Vector2(0, 66), 24, "home")
	host.pressed.connect(main._host_lan)
	v.add_child(host)
	v.add_child(_section_label("GAMES ON YOUR WI-FI"))
	if lan_list.get_parent():
		lan_list.get_parent().remove_child(lan_list)
	v.add_child(lan_list)
	var r := _row(v, 8)
	if lan_ip_edit.get_parent():
		lan_ip_edit.get_parent().remove_child(lan_ip_edit)
	r.add_child(lan_ip_edit)
	var j := UIKit.button("Join IP", "blue", Vector2(140, 56), 20)
	j.pressed.connect(func() -> void: main._join_lan(lan_ip_edit.text.strip_edges(), ""))
	r.add_child(j)
	main._start_lan_search()


func open_daily() -> void:
	var t: float = Profile.now()
	var st: Dictionary = Profile.daily_status(t)
	var v := open_dialog("Daily Reward", 820)
	_note(v, "Come back every day. Day 7 gives the biggest prize; missing a day starts again from Day 1.")
	var r := _row(v, 10)
	for i in Profile.DAILY_COINS.size():
		var claimed: bool = i < st["day"] or (i == st["day"] and not st["ready"])
		var today: bool = i == st["day"]
		var p := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = UIKit.RUBY if today else Color(0.05, 0.06, 0.2, 0.92)
		sb.border_color = UIKit.GOLD if today else UIKit.EDGE
		sb.set_border_width_all(3 if today else 2)
		sb.set_corner_radius_all(14)
		sb.set_content_margin_all(8)
		p.add_theme_stylebox_override("panel", sb)
		p.custom_minimum_size = Vector2(92, 120)
		r.add_child(p)
		var c := VBoxContainer.new()
		c.alignment = BoxContainer.ALIGNMENT_CENTER
		p.add_child(c)
		var d := UIKit.label("Day %d" % (i + 1), 18, UIKit.MUTED, 3)
		d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c.add_child(d)
		var ic := UIKit.icon("gift" if i == 6 else "coin", 44)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		c.add_child(ic)
		var a := UIKit.label(UIKit.format_coins(Profile.DAILY_COINS[i]), 20, UIKit.GOLD, 4)
		a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c.add_child(a)
		if claimed:
			p.modulate = Color(0.55, 0.55, 0.55)
	var claim := UIKit.button("Claim %s" % UIKit.format_coins(st["coins"]) if st["ready"] else "Claimed today", "green", Vector2(280, 70), 28)
	claim.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	claim.disabled = not st["ready"]
	claim.pressed.connect(func() -> void:
		var got: int = Profile.claim_daily(Profile.now())
		close_dialog()
		if got > 0:
			coin_burst(_daily_tile["button"], got))
	v.add_child(claim)


func _on_gift() -> void:
	var t: float = Profile.now()
	var got: int = Profile.claim_gift(t)
	if got > 0:
		coin_burst(_gift_tile["button"], got)
	elif Profile.rescue_available(t):
		got = Profile.claim_rescue(t)
		coin_burst(_gift_tile["button"], got)
		toast("Out of coins? Here are %d to keep playing." % got)
	else:
		toast("Next free coins in %s" % _gift_tile["sub"].text)


func _on_lucky() -> void:
	if not Profile.lucky_ready(Profile.now()):
		toast("You've had today's Lucky Throw. Come back tomorrow!")
		return
	main.start_lucky_throw()


## Coins fly from a widget to the coin counter.
func coin_burst(from: Control, amount: int) -> void:
	var start := from.get_global_rect().get_center()
	var end := _coins_pill.get_global_rect().get_center() + Vector2(-50, 0)
	for i in 10:
		var c := UIKit.icon("coin", 40)
		c.position = start - Vector2(20, 20)
		add_child(c)
		var mid := start.lerp(end, 0.5) + Vector2(randf_range(-120, 120), randf_range(-140, -40))
		var tw := c.create_tween()
		tw.tween_interval(i * 0.05)
		tw.tween_method(func(k: float) -> void:
			var a := start.lerp(mid, k)
			var b := mid.lerp(end, k)
			c.position = a.lerp(b, k) - Vector2(20, 20), 0.0, 1.0, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tw.tween_callback(c.queue_free)
	var pop := _coins_pill.create_tween()
	_coins_pill.pivot_offset = _coins_pill.size / 2
	pop.tween_interval(0.6)
	pop.tween_property(_coins_pill, "scale", Vector2.ONE * 1.15, 0.1)
	pop.tween_property(_coins_pill, "scale", Vector2.ONE, 0.2)
	toast("+%s coins" % UIKit.format_coins(amount))


func open_settings() -> void:
	var v := open_dialog("Settings", 560)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 24)
	g.add_theme_constant_override("v_separation", 12)
	v.add_child(g)
	g.add_child(UIKit.label("Graphics", 22))
	var gr := HBoxContainer.new()
	gr.add_theme_constant_override("separation", 6)
	g.add_child(gr)
	for opt in [["auto", "Auto"], ["low", "Low"], ["high", "High"]]:
		var b := UIKit.button(opt[1], "gold" if Profile.setting("graphics") == opt[0] else "wood", Vector2(100, 52), 20)
		b.pressed.connect(func() -> void:
			Profile.set_setting("graphics", opt[0])
			if main.has_method("apply_graphics"):
				main.apply_graphics()
			open_settings())
		gr.add_child(b)
	for e in [["sound", "Sound effects"], ["music", "Music"], ["vibration", "Vibration"]]:
		g.add_child(UIKit.label(e[1], 22))
		var on: bool = Profile.setting(e[0])
		var b := UIKit.button("On" if on else "Off", "green" if on else "grey", Vector2(100, 52), 20)
		b.pressed.connect(func() -> void:
			Profile.set_setting(e[0], not Profile.setting(e[0]))
			open_settings())
		g.add_child(b)
	_note(v, "Sound and music arrive in a later update; your choice is saved now.")
	_note(v, "Ashta Chamma · font Baloo 2 (SIL Open Font License)", Color(1, 1, 1, 0.45))


# ================================================================ shop / collection

func _build_shop(page: Control, mode: String) -> void:
	var p := UIKit.panel("wood", Vector4(28, 18, 28, 22))
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.offset_left = 60
	p.offset_right = -60
	p.offset_top = 14
	p.offset_bottom = -14
	page.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	v.add_child(_page_ribbon("Shop" if mode == "shop" else "Collection"))
	var sub := _note(v, "Spend coins on new pawns, cowries and board cloths." if mode == "shop"
		else "Choose what you play with. Tap an item you own to use it.")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)
	var fill := func() -> void:
		for ch in body.get_children():
			ch.queue_free()
		if mode == "shop":
			var gift_row := _row(body, 16)
			var left: int = Profile.gift_seconds_left(Profile.now())
			gift_row.add_child(UIKit.icon("bag", 56))
			gift_row.add_child(UIKit.label("Free coins every 4 hours", 22))
			var gb := UIKit.button("Collect %d" % Profile.GIFT_COINS if left == 0 else "Ready in %dh %02dm" % [left / 3600, left / 60 % 60],
				"green", Vector2(240, 58), 22, "coin")
			gb.disabled = left > 0
			gb.pressed.connect(_on_gift)
			gift_row.add_child(gb)
		for kind in ["pawn", "cowrie", "cloth"]:
			body.add_child(_section_label({"pawn": "PAWNS", "cowrie": "COWRIE SHELLS", "cloth": "BOARD CLOTHS"}[kind]))
			var r := _row(body, 14)
			for it: Dictionary in Profile.ITEMS:
				if it["kind"] == kind and (mode == "collection" or it["price"] > 0):
					r.add_child(_item_card(it, mode))
	_refreshers.append(func() -> void:
		if page.visible:
			fill.call())
	fill.call()


func _item_card(it: Dictionary, mode: String) -> Control:
	var owned: bool = Profile.owns(it["id"])
	var eq: bool = Profile.equipped(it["kind"]) == it["id"]
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.2, 0.92)
	sb.border_color = UIKit.GOLD if eq else UIKit.EDGE
	sb.set_border_width_all(3 if eq else 2)
	sb.set_corner_radius_all(16)
	sb.set_content_margin_all(10)
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(200, 0)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	var prev := item_preview(it, 86)
	prev.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(prev)
	var n := UIKit.label(it["name"], 22)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(n)
	var b: Button
	if mode == "shop":
		var why: String = Profile.buy_block_reason(it["id"])
		if owned:
			b = UIKit.button("Owned", "grey", Vector2(170, 52), 20)
			b.disabled = true
		elif why.begins_with("Level"):
			b = UIKit.button(why, "grey", Vector2(170, 52), 20, "lock")
			b.disabled = true
		else:
			b = UIKit.button(UIKit.format_coins(it["price"]), "gold", Vector2(170, 52), 22, "coin")
			b.pressed.connect(func() -> void:
				if Profile.buy(it["id"]):
					Profile.equip(it["id"])
					toast("%s bought and equipped!" % it["name"])
				else:
					toast(Profile.buy_block_reason(it["id"]), true))
	else:
		if eq:
			b = UIKit.button("In use", "green", Vector2(170, 52), 20)
			b.disabled = true
		elif owned:
			b = UIKit.button("Use", "gold", Vector2(170, 52), 22)
			b.pressed.connect(func() -> void: Profile.equip(it["id"]))
		else:
			b = UIKit.button("Shop", "wood", Vector2(170, 52), 20, "bag")
			b.pressed.connect(show_page.bind("shop"))
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(b)
	return p


## Small picture of a collection item (drawn from icons + its colours).
func item_preview(it: Dictionary, size: float) -> Control:
	var look: Dictionary = main.item_look(it["id"]) if main.has_method("item_look") else {}
	var tint: Color = look.get("ui", Color.WHITE)
	var c: TextureRect
	match it["kind"]:
		"pawn":
			c = UIKit.icon("pawn_white", size)
			c.modulate = tint
		"cowrie":
			c = UIKit.icon("res://art/ui/cowrie_icon.png", size)
			c.modulate = tint
		_:
			c = UIKit.icon("res://art/ui/cloth_icon.png", size)
			c.modulate = tint
	return c


# ================================================================ leaderboard / profile

var _leaders_body: VBoxContainer


func _build_leaders(page: Control) -> void:
	var p := UIKit.panel("wood", Vector4(28, 18, 28, 22))
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.custom_minimum_size = Vector2(720, 0)
	page.add_child(p)
	_leaders_body = VBoxContainer.new()
	_leaders_body.add_theme_constant_override("separation", 10)
	p.add_child(_leaders_body)


func _refresh_leaders() -> void:
	for ch in _leaders_body.get_children():
		ch.queue_free()
	_leaders_body.add_child(_page_ribbon("Leaderboard"))
	var d: Dictionary = Profile.data
	var rows := [["trophy", "Games won", str(d["wins"])], ["medal_gold", "Podium finishes", str(d["podiums"])],
		["star", "Level", str(d["level"])], ["coin", "Most coins held", UIKit.format_coins(d["best_coins"])],
		["heart", "Best win streak", str(d["best_streak"])]]
	_leaders_body.add_child(_section_label("YOUR RECORDS"))
	for r in rows:
		_leaders_body.add_child(_stat_row(r[0], r[1], r[2]))
	_note(_leaders_body, "World rankings appear here once the online server is live.", UIKit.MUTED)


func _stat_row(icon_name: String, text: String, value: String) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.dark_box(0.85, 14))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	p.add_child(h)
	h.add_child(UIKit.icon(icon_name, 40))
	var l := UIKit.label(text, 22)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	h.add_child(UIKit.label(value, 26, UIKit.GOLD, 5))
	return p


var _profile_body: VBoxContainer


func _build_profile(page: Control) -> void:
	name_edit = LineEdit.new()
	name_edit.max_length = 16
	name_edit.placeholder_text = "Your name"
	name_edit.text = Profile.data["name"]
	name_edit.custom_minimum_size = Vector2(320, 56)
	name_edit.add_theme_font_size_override("font_size", 24)
	name_edit.text_changed.connect(func(t: String) -> void: Profile.set_player_name(t))
	code_edit = LineEdit.new()
	code_edit.placeholder_text = "Room code"
	code_edit.max_length = 4
	code_edit.text_submitted.connect(func(_t: String) -> void: main._online_go("join"))
	server_edit = LineEdit.new()
	server_edit.text = Net.ONLINE_SERVER
	server_edit.custom_minimum_size = Vector2(380, 40)
	server_edit.add_theme_font_size_override("font_size", 16)
	lan_list = VBoxContainer.new()
	lan_list.add_theme_constant_override("separation", 6)
	lan_ip_edit = LineEdit.new()
	lan_ip_edit.placeholder_text = "or type the host's IP, e.g. 192.168.1.5"
	lan_ip_edit.custom_minimum_size = Vector2(380, 54)
	lan_ip_edit.text_submitted.connect(func(_t: String) -> void: main._join_lan(lan_ip_edit.text.strip_edges(), ""))

	var p := UIKit.panel("wood", Vector4(30, 18, 30, 22))
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.custom_minimum_size = Vector2(900, 0)
	page.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 30)
	p.add_child(h)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	h.add_child(left)
	left.add_child(_page_ribbon("Profile"))
	left.add_child(_section_label("NAME"))
	left.add_child(name_edit)
	left.add_child(_section_label("AVATAR · YOUR CHARACTER AT THE TABLE"))
	var avs := HBoxContainer.new()
	avs.add_theme_constant_override("separation", 10)
	left.add_child(avs)
	_profile_body = VBoxContainer.new()
	_profile_body.add_theme_constant_override("separation", 8)
	_profile_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(_profile_body)
	var fill := func() -> void:
		if not page.visible and _profile_body.get_child_count() > 0:
			return
		for ch in avs.get_children():
			ch.queue_free()
		for i in Profile.AVATARS:
			var b := Button.new()
			b.custom_minimum_size = Vector2(92, 92)
			b.flat = true
			b.tooltip_text = "Avatar %d" % (i + 1)
			var a := UIKit.avatar(i, 88, UIKit.RUBY if i == Profile.data["avatar"] else UIKit.NAVY)
			a.position = Vector2(2, 2)
			b.add_child(a)
			if i == Profile.data["avatar"]:
				var tick := UIKit.icon("star", 32)
				tick.position = Vector2(62, -4)
				b.add_child(tick)
			b.pressed.connect(func() -> void:
				Profile.data["avatar"] = i
				Profile.save())
			UIKit.press_bounce(b)
			avs.add_child(b)
		for ch in _profile_body.get_children():
			ch.queue_free()
		var d: Dictionary = Profile.data
		var lv := HBoxContainer.new()
		lv.add_theme_constant_override("separation", 10)
		_profile_body.add_child(lv)
		lv.add_child(UIKit.level_badge(d["level"], 64))
		var xv := VBoxContainer.new()
		xv.alignment = BoxContainer.ALIGNMENT_CENTER
		lv.add_child(xv)
		xv.add_child(UIKit.label("Level %d" % d["level"], 26, UIKit.GOLD, 5))
		var xb := UIKit.bar("bar_xp", 280, 20)
		xb.max_value = Profile.xp_needed(d["level"])
		xb.value = d["xp"]
		xv.add_child(xb)
		xv.add_child(UIKit.label("%d / %d XP to level %d" % [d["xp"], Profile.xp_needed(d["level"]), d["level"] + 1], 16, UIKit.MUTED, 3))
		var games: int = d["games"]
		for r in [["pawn", "Games played", str(games)], ["trophy", "Wins", str(d["wins"])],
				["star", "Win rate", "%d%%" % (roundi(100.0 * d["wins"] / games) if games > 0 else 0)],
				["medal_silver", "Captures", str(d["captures"])], ["heart", "Best win streak", str(d["best_streak"])]]:
			_profile_body.add_child(_stat_row(r[0], r[1], r[2]))
	_refreshers.append(fill)
	fill.call()


# ================================================================ state pages (offline, 404, lost)

const STATES := {
	"offline": {"icon": "wifi_off", "title": "You're offline", "big": "",
		"text": "No internet connection. Check your Wi-Fi or mobile data and try again.\nYou can still play vs Computer, Pass & Play, or Same Wi-Fi without internet."},
	"server": {"icon": "cloud_off", "title": "Server unreachable", "big": "",
		"text": "We can't reach the game server right now. It may be busy or under maintenance.\nTry again in a minute, or play offline meanwhile."},
	"lost": {"icon": "wifi_off", "title": "Connection lost", "big": "",
		"text": "The connection dropped. Online games can't be resumed, but your coins, level and items are safe."},
	"not_found": {"icon": "search", "title": "Room not found", "big": "404",
		"text": "There is no open room with that code. Check the 4 letters with your friend; rooms close once the game starts or everyone leaves."},
	"full": {"icon": "lock", "title": "Room is full", "big": "",
		"text": "That room already has 4 players. Ask your friend to make a new room, or create your own."},
	"error": {"icon": "cloud_off", "title": "Something went wrong", "big": "",
		"text": "That didn't work. Please try again."},
}


## Full-screen page for network problems. kind: a STATES key. retry: what "Try again" does.
func show_state(kind: String, detail := "", retry := Callable()) -> void:
	hide_busy()
	hide_state()
	close_dialog()
	visible = true
	var st: Dictionary = STATES.get(kind, STATES["error"])
	_state = Control.new()
	_state.name = "StatePage_" + kind
	_state.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_state)
	var bg := UIKit.backdrop()
	_state.add_child(bg)
	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.01, 0.06, 0.35)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_state.add_child(shade)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_CENTER)
	col.grow_horizontal = Control.GROW_DIRECTION_BOTH
	col.grow_vertical = Control.GROW_DIRECTION_BOTH
	col.add_theme_constant_override("separation", -40)
	_state.add_child(col)
	var rib := UIKit.ribbon(st["title"], 420, 32)
	rib.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rib.z_index = 1
	col.add_child(rib)
	var p := UIKit.panel("royal", Vector4(44, 56, 44, 34))
	p.custom_minimum_size.x = 680
	col.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	var art := HBoxContainer.new()
	art.alignment = BoxContainer.ALIGNMENT_CENTER
	art.add_theme_constant_override("separation", 16)
	v.add_child(art)
	if st["big"] != "":
		var big := UIKit.title(st["big"], 96)
		art.add_child(big)
	var ich := Control.new()  # plain holder so the float tween isn't undone by the container
	ich.custom_minimum_size = Vector2(120, 120)
	ich.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.add_child(ich)
	var ic := UIKit.icon(st["icon"], 120)
	ic.size = Vector2(120, 120)
	ich.add_child(ic)
	var bob := ic.create_tween().set_loops()  # gentle float so the page doesn't feel frozen
	bob.tween_property(ic, "position:y", -8.0, 0.9).set_trans(Tween.TRANS_SINE).as_relative()
	bob.tween_property(ic, "position:y", 8.0, 0.9).set_trans(Tween.TRANS_SINE).as_relative()
	var msg := _note(v, st["text"], UIKit.CREAM)
	msg.add_theme_font_size_override("font_size", 21)
	if detail != "":
		_note(v, detail, UIKit.MUTED)
	var r := _row(v, 14)
	var first: Button
	if retry.is_valid():
		first = UIKit.button("Try again", "green", Vector2(200, 66), 24)
		first.pressed.connect(func() -> void:
			hide_state()
			retry.call())
		r.add_child(first)
	match kind:
		"not_found", "full":
			var b := UIKit.button("Enter a code", "gold", Vector2(210, 66), 24)
			b.pressed.connect(func() -> void:
				hide_state()
				open_friends())
			r.add_child(b)
			var c := UIKit.button("Create a room", "blue", Vector2(220, 66), 24)
			c.pressed.connect(func() -> void:
				hide_state()
				main._online_go("create"))
			r.add_child(c)
		"error":
			pass
		_:
			var off := UIKit.button("Play offline", "orange", Vector2(210, 66), 24, "pawn")
			off.pressed.connect(func() -> void:
				hide_state()
				open_cpu())
			r.add_child(off)
	var home_b := UIKit.button("Home", "royal", Vector2(170, 66), 24, "home")
	home_b.pressed.connect(hide_state)
	r.add_child(home_b)
	if first == null:
		first = home_b
	first.call_deferred("grab_focus")
	UIKit.pop_in(col)


func hide_state() -> void:
	if _state and is_instance_valid(_state):
		_state.queue_free()
	_state = null


func state_kind() -> String:
	return _state.name.trim_prefix("StatePage_") if _state and is_instance_valid(_state) else ""


## "Connecting..." overlay with a spinning cowrie and Cancel.
func show_busy(text: String, cancel := Callable()) -> void:
	hide_busy()
	_busy = ColorRect.new()
	(_busy as ColorRect).color = Color(0.01, 0.01, 0.06, 0.82)
	_busy.set_anchors_preset(Control.PRESET_FULL_RECT)
	_busy.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_busy)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER)
	v.grow_horizontal = Control.GROW_DIRECTION_BOTH
	v.grow_vertical = Control.GROW_DIRECTION_BOTH
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	_busy.add_child(v)
	var spin := UIKit.icon("res://art/ui/cowrie_icon.png", 110)
	spin.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	spin.pivot_offset = Vector2(55, 55)
	v.add_child(spin)
	spin.create_tween().set_loops().tween_property(spin, "rotation", TAU, 1.2).as_relative()
	var l := UIKit.label(text, 26, UIKit.CREAM, 6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	if cancel.is_valid():
		var b := UIKit.button("Cancel", "red", Vector2(180, 60), 22)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(func() -> void:
			hide_busy()
			cancel.call())
		v.add_child(b)
	UIKit.pop_in(v)


func hide_busy() -> void:
	if _busy and is_instance_valid(_busy):
		_busy.queue_free()
	_busy = null
