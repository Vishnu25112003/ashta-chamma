class_name HomeUI
extends Control
## Menus: Home (modes, rewards), Play Online (arenas), Shop, Collection, Leaderboard, Profile,
## Settings and the mode dialogs. Everything has a portrait (phone) and a wide (PC) layout; the
## pages are rebuilt when that changes. Game actions are delegated to the table scene (`main`).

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

var _screen: Control  # backdrop, bars and pages: rebuilt for a new layout
var _built_for := []   # the layout _screen was built for
var _pages := {}
var _nav := {}
var _page := "home"
var _top_avatar: Control
var _top_name: Label
var _top_xp: TextureProgressBar
var _top_xp_text: Label
var _coins_pill: PanelContainer
var _card_holder: Control
var _card_size := Vector2.ZERO
var _arena_dots: HBoxContainer
var _gift_tile: Dictionary
var _daily_tile: Dictionary
var _lucky_tile: Dictionary
var _overlay: Control
var _dialog: Control
var _toast_tw: Tween
var _drag_x := 0.0
var _dragging := false
var _refreshers: Array[Callable] = []
var _state: Control
var _busy: Control


func _init(p_main: Node) -> void:
	main = p_main
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UIKit.theme()
	arena = clampi(Profile.data["arena"], 0, Profile.ARENAS.size() - 1)
	_make_fields()
	status_label = UIKit.label("", 22, UIKit.CREAM, 8)
	status_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	status_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status_label)
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overlay)
	_build()
	Profile.changed.connect(_refresh)
	resized.connect(_relayout)
	visibility_changed.connect(_relayout)


func _process(_d: float) -> void:
	if visible and _page == "home":
		_update_reward_tiles()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:  # fields that no open dialog owns
		for f: Control in [code_edit, server_edit, lan_list, lan_ip_edit]:
			if is_instance_valid(f) and f.get_parent() == null:
				f.free()


# ================================================================ layout

## Text fields and lists that `main` holds on to; they outlive the pages and dialogs showing them.
func _make_fields() -> void:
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
	code_edit.custom_minimum_size = Vector2(240, 60)
	code_edit.add_theme_font_size_override("font_size", 28)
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


## Space the phone's camera cut-out and rounded corners need: [top, bottom], in UI units.
func _safe_insets() -> Array:
	if not OS.has_feature("mobile") or not is_inside_tree():
		return [0, 0]
	var win := Rect2(DisplayServer.window_get_position(), DisplayServer.window_get_size())
	var safe := Rect2(DisplayServer.get_display_safe_area()).intersection(win)
	if not safe.has_area():
		return [0, 0]
	var k := get_viewport_rect().size.y / win.size.y
	return [ceili((safe.position.y - win.position.y) * k), ceili((win.end.y - safe.end.y) * k)]


func _relayout() -> void:
	if is_visible_in_tree() and _built_for != [UIKit.wide, _safe_insets()]:
		if _built_for[0] != UIKit.wide:
			close_dialog()
		_build()


func _build() -> void:
	var inset := _safe_insets()
	_built_for = [UIKit.wide, inset]
	_refreshers.clear()
	_pages.clear()
	_nav.clear()
	if _screen:
		name_edit.get_parent().remove_child(name_edit)
		remove_child(_screen)
		_screen.queue_free()
	_screen = Control.new()
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_screen)
	move_child(_screen, 0)
	_screen.add_child(UIKit.backdrop())
	var top: int = (92 if UIKit.wide else 100) + inset[0]
	var bottom: int = (88 if UIKit.wide else 136) + inset[1]
	_build_top_bar(top, inset[0])
	for p in ["home", "play", "shop", "collection", "leaders", "profile"]:  # over the bar: the wide logo overlaps it
		var c := Control.new()
		c.set_anchors_preset(Control.PRESET_FULL_RECT)
		c.offset_top = top
		c.offset_bottom = -bottom
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.visible = p == _page
		_screen.add_child(c)
		_pages[p] = c
	_build_home(_pages["home"])
	_build_play(_pages["play"])
	_build_shop(_pages["shop"], "shop")
	_build_shop(_pages["collection"], "collection")
	_build_leaders(_pages["leaders"])
	_build_profile(_pages["profile"])
	_build_nav(bottom, inset[1])
	var half := UIKit.fit(700) / 2
	status_label.offset_left = -half
	status_label.offset_right = half
	status_label.offset_bottom = -bottom - 14
	status_label.offset_top = status_label.offset_bottom - 36
	_refresh_leaders()
	_refresh()


func _bar_style(img: String, top: bool) -> StyleBoxTexture:
	var sb := UIKit.sb_tex(img, 0, Vector4(16, 4, 16, 4))
	sb.texture_margin_top = 4 if top else 22
	sb.texture_margin_bottom = 22 if top else 4
	return sb


## A wooden bar across the screen, `height` tall including the safe-area inset, and its row.
func _bar_row(img: String, top: bool, height: int, inset: int) -> HBoxContainer:
	var bar := Panel.new()
	bar.add_theme_stylebox_override("panel", _bar_style(img, top))
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = 0 if top else -height
	bar.offset_bottom = height if top else 0
	_screen.add_child(bar)
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_top = inset if top else 8
	h.offset_bottom = -10 if top else -inset
	bar.add_child(h)
	return h


func _build_top_bar(height: int, inset: int) -> void:
	var h := _bar_row("bar_top", true, height, inset)
	h.offset_left = 34 if UIKit.wide else 20
	h.offset_right = -h.offset_left
	h.add_theme_constant_override("separation", 14)

	var me := Button.new()  # tapping your chip opens the profile
	me.flat = true
	me.custom_minimum_size = Vector2(350, 78)
	me.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	me.pressed.connect(show_page.bind("profile"))
	me.tooltip_text = "Your profile"
	h.add_child(me)
	var mv := VBoxContainer.new()
	mv.set_anchors_preset(Control.PRESET_FULL_RECT)
	mv.offset_left = 70
	mv.alignment = BoxContainer.ALIGNMENT_CENTER
	mv.add_theme_constant_override("separation", -2)
	mv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	me.add_child(mv)
	var nm := MarginContainer.new()
	nm.add_theme_constant_override("margin_left", 22)
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mv.add_child(nm)
	_top_name = UIKit.label("", 24)
	_top_name.add_theme_font_override("font", UIKit.font(800))
	_top_name.clip_text = true
	nm.add_child(_top_name)
	_top_xp = UIKit.bar("bar_xp", 270, 26)
	mv.add_child(_top_xp)
	_top_xp_text = UIKit.label("", 17, UIKit.CREAM, 5)
	_top_xp_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	_top_xp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_top_xp_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_top_xp.add_child(_top_xp_text)
	_top_avatar = Control.new()  # after the bar, so the level star overlaps it
	_top_avatar.position = Vector2(0, -2)
	_top_avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	me.add_child(_top_avatar)

	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(gap)
	h.add_child(UIKit.gold_line(58))
	_coins_pill = UIKit.pill("coin", "0", 26)
	_coins_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_coins_pill.custom_minimum_size.x = 196
	var psb := UIKit.dark_box(0.95, 28, UIKit.FRAME)
	psb.content_margin_left = 8
	psb.content_margin_right = 4
	_coins_pill.add_theme_stylebox_override("panel", psb)
	h.add_child(_coins_pill)
	var value: Label = _coins_pill.find_child("Value", true, false)
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var plus := UIKit.round_button("", 48, "green", "+")
	plus.tooltip_text = "Get more coins"
	plus.add_theme_font_size_override("font_size", 34)
	plus.pressed.connect(show_page.bind("shop"))
	value.get_parent().add_child(plus)
	var gear := UIKit.round_button("gear", 66, "wood")
	gear.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gear.tooltip_text = "Settings"
	gear.pressed.connect(open_settings)
	h.add_child(gear)


func _build_nav(height: int, inset: int) -> void:
	var h := _bar_row("bar_bottom", false, height, inset)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 14 if UIKit.wide else 0)
	if not UIKit.wide:
		h.offset_top = 18  # keeps the open tab inside the bar, clear of its gold edge
		h.offset_bottom = -inset - 8
	for e in [["shop", "Shop", "bag"], ["collection", "Collection", "pawn"], ["home", "Home", "home"],
			["leaders", "Leaders", "trophy"], ["profile", "Profile", "profile"]]:
		var b := Button.new()
		b.text = e[1]
		b.icon = UIKit.tex("icon_" + e[2])
		b.expand_icon = true
		b.add_theme_font_override("font", UIKit.font(700))
		if UIKit.wide:
			b.custom_minimum_size = Vector2(204, 84)
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			b.add_theme_constant_override("icon_max_width", 50)
			b.add_theme_font_size_override("font_size", 24)
		else:
			b.custom_minimum_size.x = 138
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
			b.add_theme_constant_override("icon_max_width", 54)
			b.add_theme_font_size_override("font_size", 20)
		b.pressed.connect(show_page.bind(e[0]))
		UIKit.press_bounce(b)
		h.add_child(b)
		_nav[e[0]] = b
		if e[0] in ["shop", "leaders"]:
			h.add_child(UIKit.gold_line(54))
	_style_nav()


func _style_nav() -> void:
	for k: String in _nav:
		var b: Button = _nav[k]
		var on := k == _page or (k == "home" and _page == "play")
		var sb: StyleBox
		if on:  # the open tab is a raised maroon card
			sb = UIKit.pill_box("maroon", 84) if UIKit.wide else UIKit.sb_tex("btn_royal", 26, Vector4(8, 8, 8, 12))
		else:
			sb = StyleBoxEmpty.new()
			sb.content_margin_left = 20
			sb.content_margin_right = 20
			sb.content_margin_top = 12
			sb.content_margin_bottom = 10
		for st in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(st, sb)
		var fc := UIKit.CREAM if on else UIKit.MUTED
		for k2 in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(k2, fc)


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
	# Logo on top (it takes the free height), then the ways to play
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.offset_top = -84 if UIKit.wide else 12
	col.add_theme_constant_override("separation", 16 if UIKit.wide else 24)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(col)
	var logo := UIKit.logo()
	logo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	logo.size_flags_stretch_ratio = 5.0
	col.add_child(logo)

	# Round reward buttons: a row under the logo, or a column on the left of a wide window
	var rewards := BoxContainer.new()
	rewards.vertical = UIKit.wide
	rewards.alignment = BoxContainer.ALIGNMENT_CENTER
	if UIKit.wide:
		rewards.set_anchors_preset(Control.PRESET_CENTER_LEFT)
		rewards.grow_vertical = Control.GROW_DIRECTION_BOTH
		rewards.offset_left = 120
		rewards.add_theme_constant_override("separation", 2)
		page.add_child(rewards)
	else:
		rewards.add_theme_constant_override("separation", 24)
		col.add_child(rewards)
	_daily_tile = _reward_tile(rewards, "gift", "Daily Reward", open_daily)
	_lucky_tile = _reward_tile(rewards, "shell", "Lucky Throw", _on_lucky)
	_gift_tile = _reward_tile(rewards, "coins", "Free Coins", _on_gift)

	var online := UIKit.pill_button("Play Online", "maroon", "globe", Vector2(526, 112) if UIKit.wide else Vector2(520, 136), 46 if UIKit.wide else 50, true)
	online.pressed.connect(show_page.bind("play"))
	col.add_child(online)
	for right in [false, true]:  # laurels hugging the ends of the button
		var leaf := UIKit.icon("laurel", 104)
		leaf.flip_h = right
		leaf.show_behind_parent = true
		leaf.pivot_offset = Vector2(52, 52)
		leaf.rotation_degrees = 22 if right else -22
		leaf.set_anchors_preset(Control.PRESET_CENTER_RIGHT if right else Control.PRESET_CENTER_LEFT)
		leaf.position = Vector2(-62 if right else -42, -54)
		leaf.size = Vector2(104, 104)
		online.add_child(leaf)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 20 if UIKit.wide else 14)
	grid.add_theme_constant_override("v_separation", 14 if UIKit.wide else 20)
	col.add_child(grid)
	for e in [["vs Computer", "orange", "pawn", open_cpu], ["Play with\nFriends", "red", "people", open_friends],
			["Same Wi-Fi", "blue", "wifi", open_wifi], ["Pass & Play", "green", "pawns", open_pass]]:
		var b := UIKit.pill_button(e[0], e[1], e[2], Vector2(324, 84) if UIKit.wide else Vector2(326, 100), 28 if UIKit.wide else 31)
		b.pressed.connect(e[3])
		grid.add_child(b)
	var rest := Control.new()  # leaves the table visible under the buttons
	rest.custom_minimum_size.y = 30
	rest.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rest.size_flags_stretch_ratio = 1.0 if UIKit.wide else 2.0
	rest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(rest)


# ================================================================ play online: pick an arena

func _build_play(page: Control) -> void:
	_card_size = Vector2(238, 412) if UIKit.wide else Vector2(440, 700)
	var back := UIKit.round_button("back", 66)
	back.position = Vector2(34, 14)
	back.tooltip_text = "Back"
	back.pressed.connect(show_page.bind("home"))
	page.add_child(back)
	var mid := VBoxContainer.new()
	mid.set_anchors_preset(Control.PRESET_FULL_RECT)
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.add_theme_constant_override("separation", 4 if UIKit.wide else 14)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(mid)
	page.move_child(mid, 0)
	mid.add_child(UIKit.plaque("Play Online", Vector2(400, 76) if UIKit.wide else Vector2(440, 100), 34 if UIKit.wide else 42, true))
	var rewards := UIKit.pill_button("Collect Rewards", "orange", "gift", Vector2(280, 64) if UIKit.wide else Vector2(340, 84), 22 if UIKit.wide else 28)
	rewards.pressed.connect(open_daily)
	if UIKit.wide:
		rewards.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 14)
		page.add_child(rewards)
	else:
		rewards.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		mid.add_child(rewards)
	# Wide shows every arena; portrait shows one, with its neighbours peeking in at the sides.
	_card_holder = Control.new()
	_card_holder.custom_minimum_size = Vector2(0, _card_size.y + CREST_ROOM)
	_card_holder.clip_contents = true
	_card_holder.mouse_filter = Control.MOUSE_FILTER_STOP
	_card_holder.gui_input.connect(_on_card_input)
	_card_holder.resized.connect(_place_cards.bind(false))
	mid.add_child(_card_holder)
	_arena_dots = HBoxContainer.new()
	_arena_dots.alignment = BoxContainer.ALIGNMENT_CENTER
	_arena_dots.add_theme_constant_override("separation", 10)
	_arena_dots.visible = not UIKit.wide
	mid.add_child(_arena_dots)
	refresh_arenas()


func _page_ribbon(t: String) -> Control:
	return UIKit.title_plaque(t)


func _section_label(t: String) -> Label:
	var l := UIKit.label(t, 20, UIKit.GOLD, 5)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _reward_tile(parent: Control, icon_name: String, text: String, cb: Callable) -> Dictionary:
	var side := 106.0 if UIKit.wide else 120.0
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", -10)
	box.custom_minimum_size.x = 166
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(box)
	var b := UIKit.round_button(icon_name, side)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(cb)
	b.tooltip_text = text
	box.add_child(b)
	var name_l := UIKit.label(text, 20, UIKit.CREAM, 4)
	name_l.add_theme_font_override("font", UIKit.font(700))
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sb := UIKit.dark_box(1.0, 19, UIKit.FRAME)
	sb.bg_color = Color("#4a1018")
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	name_l.add_theme_stylebox_override("normal", sb)
	box.add_child(name_l)
	var gap := Control.new()
	gap.custom_minimum_size.y = 18
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(gap)
	var sub := UIKit.label("", 17, UIKit.GOOD, 5)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	var dot := UIKit.notify_dot(26)
	dot.position = Vector2(side - 28, 0)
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

const CREST_ROOM := 40.0  # space above the cards for their crests
const ARENA_COLORS: Array[Color] = [Color("#12703a"), Color("#a81c26"), Color("#174fae"), Color("#a8620f"), Color("#6a22a0")]


func _arena_card(i: int) -> Control:
	var a: Dictionary = Profile.ARENAS[i]
	var open: bool = Profile.arena_unlocked(i)
	var k := _card_size.x / 238.0  # text and icons grow with the card
	var card := UIKit.framed_card(_card_size, ARENA_COLORS[i].darkened(0.15))
	var pic_h := _card_size.y * 0.37
	var art := TextureRect.new()
	art.texture = UIKit.tex("arena_%d" % i)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.size = Vector2(_card_size.x - 14, pic_h)
	art.modulate = Color.WHITE if open else Color(0.45, 0.42, 0.42)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.get_node("Inner").add_child(art)
	if not open:
		var lock := UIKit.icon("lock", 60 * k)
		lock.size = lock.custom_minimum_size
		lock.position = Vector2((_card_size.x - lock.size.x) / 2, pic_h * 0.3)
		card.add_child(lock)
	var name_h := 54 * minf(k, 1.6)
	var plaque := UIKit.plaque(a["name"], Vector2(_card_size.x - 10, name_h), int(18 * k))
	plaque.size = plaque.custom_minimum_size
	plaque.position = Vector2(5, pic_h - name_h * 0.45)
	card.add_child(plaque)

	var v := VBoxContainer.new()
	v.position = Vector2(14 * k, pic_h + name_h * 0.6)
	v.size = Vector2(_card_size.x - 28 * k, _card_size.y - v.position.y - 14 * k)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", int(5 * k))
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)
	v.add_child(_card_strip("Rewards", int(15 * k), ARENA_COLORS[i].lightened(0.12)))
	var prizes := HBoxContainer.new()
	prizes.add_theme_constant_override("separation", 0)
	prizes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(prizes)
	for e in [["medal_gold", UIKit.format_coins(Profile.prize(i, 1))], ["medal_silver", UIKit.format_coins(Profile.prize(i, 2))],
			["medal_bronze", UIKit.format_coins(Profile.prize(i, 3))], ["xp", "+%d" % Profile.XP_BY_RANK[1]]]:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", int(-3 * k))
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		prizes.add_child(col)
		var ic := UIKit.icon(e[0], 36 * k)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		col.add_child(ic)
		var amount := UIKit.label(e[1], int(14 * k), UIKit.CREAM, 4)
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(amount)
	var fee := _row(v, int(6 * k))
	fee.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fee.add_child(UIKit.label("Entry %s" % UIKit.format_coins(a["fee"]), int(18 * k), UIKit.CREAM, 5))
	fee.add_child(UIKit.icon("coin", 25 * k))
	var rules := _card_strip("%d pawns · %d lives" % [GameRules.PAWNS_PER_PLAYER, GameRules.START_LIVES], int(15 * k), Color(0, 0, 0, 0.35))
	v.add_child(rules)
	var info := UIKit.round_button("", 28 * k, "wood", "i")
	info.add_theme_font_size_override("font_size", int(16 * k))
	info.tooltip_text = "Rules"
	info.pressed.connect(open_rules)
	info.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE)
	rules.add_child(info)
	var play := UIKit.pill_button("PLAY" if open else "Level %d" % a["level"], "green" if open else "maroon", "" if open else "lock",
		Vector2(178, 64) if UIKit.wide else Vector2(320, 100), (28 if open else 23) if UIKit.wide else 46)
	play.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	play.pressed.connect(func() -> void:
		_set_arena(i)
		_on_play())
	v.add_child(play)
	return card


func _card_strip(text: String, font_size: int, color: Color) -> Label:
	var l := UIKit.label(text, font_size, UIKit.CREAM, 4)
	l.add_theme_font_override("font", UIKit.font(700))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(8)
	sb.content_margin_top = font_size * 0.12
	sb.content_margin_bottom = font_size * 0.12
	l.add_theme_stylebox_override("normal", sb)
	return l


## Draws the arena cards again (after a level-up a lock disappears).
func refresh_arenas() -> void:
	for ch in _card_holder.get_children():
		_card_holder.remove_child(ch)
		ch.queue_free()
	for i in Profile.ARENAS.size():
		_card_holder.add_child(_arena_card(i))
	_place_cards(false)


func _place_cards(animate: bool) -> void:
	var gap := 11.0 if UIKit.wide else 26.0
	var n := _card_holder.get_child_count()
	var first := (_card_holder.size.x - _card_size.x) / 2 - (((n - 1) / 2.0) if UIKit.wide else float(arena)) * (_card_size.x + gap)
	var tw: Tween = _card_holder.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT) if animate and n > 0 else null
	for i in n:
		var c: Control = _card_holder.get_child(i)
		var to := Vector2(first + i * (_card_size.x + gap), CREST_ROOM - 4)
		if tw:
			tw.tween_property(c, "position", to, 0.25)
		else:
			c.position = to
	for ch in _arena_dots.get_children():
		ch.queue_free()
	for i in n:
		var d: Control = UIKit.icon("coin", 26) if i == arena else UIKit.label("•", 26, UIKit.CREAM, 4)
		_arena_dots.add_child(d)


func _set_arena(i: int) -> void:
	i = clampi(i, 0, Profile.ARENAS.size() - 1)
	if i == arena:
		return
	arena = i
	Profile.data["arena"] = i
	_place_cards(not UIKit.wide)


## The short rules behind the "i" on an arena card.
func open_rules() -> void:
	var v := open_dialog("Rules")
	for t in ["Throw the %d cowries and move a pawn along the spiral to the centre square." % GameRules.COWRIES,
			"Land on another player's pawn to send it back to its start. X squares are safe.",
			"Capture once to open the inside. Pawns enter on the X square, pass the other three X squares, then go to the centre.",
			"You have %d seconds for each turn. Miss it and you lose one of your %d lives." % [roundi(GameRules.TURN_SECONDS), GameRules.START_LIVES],
			"The first to bring all %d pawns home wins. The top three share the prize pot." % GameRules.PAWNS_PER_PLAYER]:
		var l := UIKit.label(t, 22, UIKit.CREAM, 3)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)


func _on_card_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_dragging = true
			_drag_x = 0.0
		elif _dragging:
			_dragging = false
			if absf(_drag_x) > 50.0:
				_set_arena(arena - signi(int(_drag_x)))
			elif not UIKit.wide and absf(e.position.x - _card_holder.size.x / 2) > _card_size.x / 2:
				_set_arena(arena + signi(int(e.position.x - _card_holder.size.x / 2)))  # tapped a neighbour
	elif e is InputEventMouseMotion and _dragging:
		_drag_x += e.relative.x


func _on_play() -> void:
	var a: Dictionary = Profile.ARENAS[arena]
	if not Profile.arena_unlocked(arena):
		toast("Reach level %d to play in %s" % [a["level"], a["name"]])
		return
	if Profile.data["coins"] < a["fee"]:
		toast("You need %s coins. Collect free coins on the Home page." % UIKit.format_coins(a["fee"]), true)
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
	_top_avatar.add_child(UIKit.avatar(Profile.data["avatar"], 82))
	var star := UIKit.level_badge(Profile.data["level"], 40)
	star.position = Vector2(56, 40)
	_top_avatar.add_child(star)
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


func open_dialog(title: String, width := 640.0) -> VBoxContainer:
	close_dialog()
	width = UIKit.fit(width)
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.015, 0.01, 0.7)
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
	var rib := UIKit.title_plaque(title)
	rib.z_index = 1
	var p := UIKit.panel(Vector4(36, 62, 36, 36))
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
		x.position = p.global_position - dim.global_position + Vector2(p.size.x - 44, -22))
	_dialog = dim
	p.ready.connect(func() -> void: UIKit.pop_in(holder))
	return v


func close_dialog() -> void:
	if _dialog and is_instance_valid(_dialog):
		for f: Control in [code_edit, server_edit, lan_list, lan_ip_edit]:  # reused by the next dialog
			if f.get_parent():
				f.get_parent().remove_child(f)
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


## A row that wraps onto more lines in the portrait layout.
func _flow(parent: Control, sep := 12) -> Container:
	if UIKit.wide:
		return _row(parent, sep)
	var r := HFlowContainer.new()
	r.alignment = FlowContainer.ALIGNMENT_CENTER
	r.add_theme_constant_override("h_separation", sep)
	r.add_theme_constant_override("v_separation", sep)
	parent.add_child(r)
	return r


func _note(parent: Control, text: String, color := UIKit.MUTED) -> Label:
	var l := UIKit.label(text, 21, color, 4)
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
	var v := open_dialog("Play with Friends", 660)
	_note(v, "Create a room and share its code, or join a friend's room. No fee, full XP.")
	var create := UIKit.pill_button("Create a room", "green", "home", Vector2(440, 84), 30)
	create.pressed.connect(main._online_go.bind("create"))
	v.add_child(create)
	var r := _row(v, 10)
	r.add_child(code_edit)
	var join := UIKit.button("Join", "blue", Vector2(160, 64), 24)
	join.pressed.connect(main._online_go.bind("join"))
	r.add_child(join)
	var adv := HBoxContainer.new()
	adv.add_theme_constant_override("separation", 8)
	v.add_child(adv)
	adv.add_child(UIKit.label("Server", 17, UIKit.MUTED, 3))
	adv.add_child(server_edit)


func open_wifi() -> void:
	var v := open_dialog("Same Wi-Fi", 660)
	_note(v, "No internet needed. One phone hosts, the others join. No fee, full XP.")
	var host := UIKit.pill_button("Host a game", "green", "wifi", Vector2(440, 84), 30)
	host.pressed.connect(main._host_lan)
	v.add_child(host)
	v.add_child(_section_label("GAMES ON YOUR WI-FI"))
	v.add_child(lan_list)
	var r := _row(v, 8)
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
	var r := _flow(v, 10)
	for i in Profile.DAILY_COINS.size():
		var claimed: bool = i < st["day"] or (i == st["day"] and not st["ready"])
		var today: bool = i == st["day"]
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UIKit.row_box(today, Vector4(8, 8, 8, 12)))
		p.custom_minimum_size = Vector2(98 if UIKit.wide else 138, 132)
		r.add_child(p)
		var c := VBoxContainer.new()
		c.alignment = BoxContainer.ALIGNMENT_CENTER
		p.add_child(c)
		var d := UIKit.label("Day %d" % (i + 1), 20, UIKit.CREAM, 4)
		d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c.add_child(d)
		var ic := UIKit.icon("gift" if i == 6 else "coin", 54)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		c.add_child(ic)
		var a := UIKit.label(UIKit.format_coins(Profile.DAILY_COINS[i]), 20, UIKit.GOLD, 4)
		a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c.add_child(a)
		if claimed:
			p.modulate = Color(0.55, 0.55, 0.55)
	var claim := UIKit.pill_button("Claim %s" % UIKit.format_coins(st["coins"]) if st["ready"] else "Claimed today", "green", "coin", Vector2(340, 84), 32)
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
	var v := open_dialog("Settings", 620)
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
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		g.add_child(b)
	_note(v, "Sound and music arrive in a later update; your choice is saved now.")
	_note(v, "Ashta Chamma · font Baloo 2 (SIL Open Font License)", Color(1, 1, 1, 0.45))


# ================================================================ shop / collection

func _build_shop(page: Control, mode: String) -> void:
	var p := UIKit.panel(Vector4(28, 18, 28, 22))
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.offset_left = 60 if UIKit.wide else 16
	p.offset_right = -p.offset_left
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
			var r := _flow(body, 14)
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
	p.add_theme_stylebox_override("panel", UIKit.row_box(eq, Vector4(8, 12, 8, 14)))
	var width := 200 if UIKit.wide else (192 if mode == "shop" else 144)  # one kind per line on a phone
	p.custom_minimum_size.x = width
	var btn := Vector2(width - 20, 54)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	var prev := item_preview(it, 96)
	prev.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(prev)
	var n := UIKit.label(it["name"], 22, UIKit.CREAM, 5)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(n)
	var b: Button
	if mode == "shop":
		var why: String = Profile.buy_block_reason(it["id"])
		if owned:
			b = UIKit.button("Owned", "grey", btn, 20)
			b.disabled = true
		elif why.begins_with("Level"):
			b = UIKit.button(why, "grey", btn, 20, "lock")
			b.disabled = true
		else:
			b = UIKit.button(UIKit.format_coins(it["price"]), "gold", btn, 22, "coin")
			b.pressed.connect(func() -> void:
				if Profile.buy(it["id"]):
					Profile.equip(it["id"])
					toast("%s bought and equipped!" % it["name"])
				else:
					toast(Profile.buy_block_reason(it["id"]), true))
	else:
		if eq:
			b = UIKit.button("In use", "green", btn, 20)
			b.disabled = true
		elif owned:
			b = UIKit.button("Use", "gold", btn, 22)
			b.pressed.connect(func() -> void: Profile.equip(it["id"]))
		else:
			b = UIKit.button("Shop", "wood", btn, 20, "bag")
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

var _leaders_body: BoxContainer


func _build_leaders(page: Control) -> void:
	var p := UIKit.panel(Vector4(34, 24, 34, 40))
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.custom_minimum_size.x = UIKit.fit(900)
	page.add_child(p)
	_leaders_body = BoxContainer.new()  # wide: you on the left, your records on the right
	_leaders_body.vertical = not UIKit.wide
	_leaders_body.add_theme_constant_override("separation", 34 if UIKit.wide else 10)
	p.add_child(_leaders_body)


func _refresh_leaders() -> void:
	for ch in _leaders_body.get_children():
		ch.queue_free()
	var you := VBoxContainer.new()
	you.alignment = BoxContainer.ALIGNMENT_CENTER
	you.add_theme_constant_override("separation", 10)
	_leaders_body.add_child(you)
	var list := VBoxContainer.new()
	list.alignment = BoxContainer.ALIGNMENT_CENTER
	list.add_theme_constant_override("separation", 10)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_leaders_body.add_child(list)
	you.add_child(_page_ribbon("Leaderboard"))
	var d: Dictionary = Profile.data
	var rows := [["trophy", "Games won", str(d["wins"])], ["medal_gold", "Podium finishes", str(d["podiums"])],
		["star", "Level", str(d["level"])], ["coin", "Most coins held", UIKit.format_coins(d["best_coins"])],
		["heart", "Best win streak", str(d["best_streak"])]]
	var who := Control.new()  # your portrait with the crown
	who.custom_minimum_size = Vector2(190, 232)
	who.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	you.add_child(who)
	var av := UIKit.avatar(d["avatar"], 190, Color("#7a2030"), "ring_ornate")
	av.position.y = 42
	av.size = av.custom_minimum_size
	who.add_child(av)
	var crown := UIKit.icon("res://art/ui/crown.png", 92)
	crown.position = Vector2(49, -14)
	crown.size = crown.custom_minimum_size
	who.add_child(crown)
	var star := UIKit.level_badge(d["level"], 66)
	star.position = Vector2(132, 164)
	star.size = star.custom_minimum_size
	who.add_child(star)
	var nm := UIKit.title(Profile.display_name(), 34)
	you.add_child(nm)
	list.add_child(_section_label("YOUR RECORDS"))
	for r in rows:
		list.add_child(_stat_row(r[0], r[1], r[2]))
	_note(list, "World rankings appear here once the online server is live.", UIKit.MUTED)


func _stat_row(icon_name: String, text: String, value: String) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.row_box(false, Vector4(22, 6, 26, 8)))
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
	var p := UIKit.panel(Vector4(34, 24, 34, 46))
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.custom_minimum_size.x = UIKit.fit(900)
	page.add_child(p)
	var h := BoxContainer.new()
	h.vertical = not UIKit.wide
	h.add_theme_constant_override("separation", 30 if UIKit.wide else 16)
	p.add_child(h)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	h.add_child(left)
	left.add_child(_page_ribbon("Profile"))
	left.add_child(_section_label("NAME"))
	left.add_child(name_edit)
	left.add_child(_section_label("AVATAR"))
	var avs := GridContainer.new()
	avs.columns = 6
	avs.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	avs.add_theme_constant_override("h_separation", 6)
	avs.add_theme_constant_override("v_separation", 6)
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
			var a := UIKit.avatar(i, 88, Color("#c98a1e") if i == Profile.data["avatar"] else Color("#8a2a34"))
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
	shade.color = Color(0.04, 0.015, 0.01, 0.35)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_state.add_child(shade)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_CENTER)
	col.grow_horizontal = Control.GROW_DIRECTION_BOTH
	col.grow_vertical = Control.GROW_DIRECTION_BOTH
	col.add_theme_constant_override("separation", -40)
	_state.add_child(col)
	var rib := UIKit.title_plaque(st["title"], 440, 34)
	rib.z_index = 1
	col.add_child(rib)
	var p := UIKit.panel(Vector4(44, 66, 44, 42))
	p.custom_minimum_size.x = UIKit.fit(680)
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
	ich.custom_minimum_size = Vector2(170, 170)
	ich.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.add_child(ich)
	var ic := UIKit.icon(st["icon"], 170)
	ic.size = Vector2(170, 170)
	ich.add_child(ic)
	var bob := ic.create_tween().set_loops()  # gentle float so the page doesn't feel frozen
	bob.tween_property(ic, "position:y", -8.0, 0.9).set_trans(Tween.TRANS_SINE).as_relative()
	bob.tween_property(ic, "position:y", 8.0, 0.9).set_trans(Tween.TRANS_SINE).as_relative()
	var msg := _note(v, st["text"], UIKit.CREAM)
	msg.add_theme_font_size_override("font_size", 23)
	if detail != "":
		_note(v, detail, UIKit.MUTED)
	var r := _flow(v, 14)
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
	(_busy as ColorRect).color = Color(0.04, 0.015, 0.01, 0.85)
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
