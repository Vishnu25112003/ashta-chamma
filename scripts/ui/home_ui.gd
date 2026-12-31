class_name HomeUI
extends Control
## Menus: Home (modes, rewards), Play Online (arenas), Coin store, Collection, Leaderboard, Profile,
## Settings and the mode dialogs. Everything has a portrait (phone) and a wide (PC) layout; the
## pages are rebuilt when that changes. Game actions are delegated to the table scene (`main`).

signal page_changed(page: String)

var main: Node
var arena := 0

# widgets main / tests use
var name_edit: LineEdit
var code_edit: LineEdit
var lan_list: VBoxContainer
var lan_code_edit: LineEdit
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
var _tasks_tile: Dictionary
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
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overlay)
	add_child(status_label)  # over the full-screen pages, so their messages can be read
	_build()
	Profile.changed.connect(_refresh)
	resized.connect(_relayout)
	visibility_changed.connect(_relayout)


func _process(_d: float) -> void:
	if visible and _page == "home":
		_update_reward_tiles()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:  # fields that no open dialog owns
		for f: Control in [code_edit, lan_list, lan_code_edit]:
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
	lan_list = VBoxContainer.new()
	lan_list.add_theme_constant_override("separation", 6)
	lan_code_edit = LineEdit.new()
	lan_code_edit.placeholder_text = "Game code"
	lan_code_edit.max_length = 4
	lan_code_edit.custom_minimum_size = Vector2(240, 60)
	lan_code_edit.add_theme_font_size_override("font_size", 28)
	lan_code_edit.text_submitted.connect(func(_t: String) -> void: main._join_lan_code())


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
	_build_items(_pages["shop"], "shop")
	_build_items(_pages["collection"], "collection")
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
	plus.pressed.connect(open_coins)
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
		_load_leaders()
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

	# Round reward buttons: a row under the logo, or two on each side of a wide window
	var rewards := BoxContainer.new()
	var rewards_2 := rewards
	rewards.alignment = BoxContainer.ALIGNMENT_CENTER
	if UIKit.wide:
		rewards_2 = BoxContainer.new()
		for side: BoxContainer in [rewards, rewards_2]:
			side.vertical = true
			side.set_anchors_preset(Control.PRESET_CENTER_LEFT if side == rewards else Control.PRESET_CENTER_RIGHT)
			side.grow_vertical = Control.GROW_DIRECTION_BOTH
			side.add_theme_constant_override("separation", 14)
			page.add_child(side)
		rewards.offset_left = 120
		rewards_2.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		rewards_2.offset_right = -120
	else:
		rewards.add_theme_constant_override("separation", 8)
		col.add_child(rewards)
	_daily_tile = _reward_tile(rewards, "gift", "Daily Reward", open_daily)
	_tasks_tile = _reward_tile(rewards, "star", "Daily Tasks", open_tasks)
	_lucky_tile = _reward_tile(rewards_2, "shell", "Lucky Throw", _on_lucky)
	_gift_tile = _reward_tile(rewards_2, "coins", "Free Coins", _on_gift)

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
	_card_size = Vector2(238, 412) if UIKit.wide else Vector2(440, 740)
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


## The scrolling column of a full page, under its title. No frame: the content sits on the room itself.
func _column(parent: Control, title := "") -> VBoxContainer:
	var shade := ColorRect.new()  # keeps text readable over the room
	shade.color = Color(0.06, 0.02, 0.015, 0.5)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(shade)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_top = 10
	v.add_theme_constant_override("separation", 10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(v)
	if title != "":
		v.add_child(_title(title))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 12  # a finger that moves scrolls, it does not press
	v.add_child(scroll)
	var body := VBoxContainer.new()
	body.custom_minimum_size.x = 1140 if UIKit.wide else 684
	body.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	scroll.add_child(body)
	return body


func _title(t: String) -> Control:
	return UIKit.plaque(t, Vector2(400, 76) if UIKit.wide else Vector2(480, 100), 32 if UIKit.wide else 38, true)


## Lets a finger drag the page even when it starts on a button or a card.
func _let_scroll(node: Node) -> void:
	for c: Control in node.find_children("*", "Control", true, false):
		if c.mouse_filter == Control.MOUSE_FILTER_STOP:
			c.mouse_filter = Control.MOUSE_FILTER_PASS


func _clear(node: Node) -> void:
	for ch in node.get_children():
		node.remove_child(ch)
		ch.queue_free()


func _grid(parent: Control, columns: int, gap := 14) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	g.add_theme_constant_override("h_separation", gap)
	g.add_theme_constant_override("v_separation", gap)
	parent.add_child(g)
	return g


## Section heading: a small plaque with gold lines running out of it.
func _section_label(t: String) -> Control:
	var r := UIKit.plaque(t, Vector2(470, 74), 25)
	r.texture = UIKit.tex("section")
	return r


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
	var tasks: Array = Profile.tasks(t)
	var ready_n := tasks.filter(func(k: Dictionary) -> bool: return k["ready"]).size()
	var open_n := tasks.filter(func(k: Dictionary) -> bool: return not k["claimed"]).size()
	_tasks_tile["sub"].text = "Collect!" if ready_n > 0 else "%d to do" % open_n if open_n > 0 else "All done"
	_tasks_tile["sub"].add_theme_color_override("font_color", UIKit.GOOD if open_n > 0 else UIKit.MUTED)
	_tasks_tile["dot"].visible = ready_n > 0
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
	var pic_h := _card_size.y * 0.33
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
	for e in [["medal_gold", UIKit.format_coins(Profile.prize(i, 1))], ["xp", "+%d" % Profile.XP_BY_RANK[1]]]:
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
	var rules := _card_strip("%d players · %d lives" % [Profile.ARENA_SEATS, GameRules.START_LIVES], int(15 * k), Color(0, 0, 0, 0.35))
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
	play.name = "Play"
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
	var v := open_dialog("Rules", 684)
	for t in ["Throw the %d cowries and move a pawn along the spiral to the centre square." % GameRules.COWRIES,
			"Land on another player's pawn to send it back to its start. X squares are safe.",
			"Capture once to open the inside. From the square just before your start, pawns cross diagonally onto the X square, go all the way round past the other three X squares, then round the inner squares to the centre.",
			"You have %d seconds for each turn. Miss it and you lose one of your %d lives." % [roundi(GameRules.TURN_SECONDS), GameRules.START_LIVES],
			"The first to bring all %d pawns home wins. In an arena the winner takes the prize pot. If no player joins, you train against the computer for free." % GameRules.PAWNS_PER_PLAYER]:
		var l := UIKit.label(t, 24, UIKit.CREAM, 3)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_stylebox_override("normal", UIKit.row_box(false, Vector4(28, 14, 28, 18)))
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
	status_label.add_theme_stylebox_override("normal", UIKit.dark_box(0.94, 20, UIKit.FRAME))  # readable over any page
	status_label.add_theme_color_override("font_color", UIKit.BAD if bad else UIKit.CREAM)
	if _toast_tw:
		_toast_tw.kill()
	status_label.modulate.a = 1.0
	_toast_tw = create_tween()
	_toast_tw.tween_interval(3.0)
	_toast_tw.tween_property(status_label, "modulate:a", 0.0, 0.5)
	_toast_tw.tween_callback(status_label.remove_theme_stylebox_override.bind("normal"))


## Opens a full-screen page with a title and a Back button; returns its column.
func open_dialog(title: String, width := 640.0) -> VBoxContainer:
	close_dialog()
	var page := Control.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.add_child(page)
	page.add_child(UIKit.backdrop())
	var inset := _safe_insets()
	var area := Control.new()
	area.set_anchors_preset(Control.PRESET_FULL_RECT)
	area.offset_top = inset[0] + 14
	area.offset_bottom = -inset[1] - 14
	page.add_child(area)
	var v := _column(area, title)
	v.custom_minimum_size.x = UIKit.fit(width)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 20)
	var back := UIKit.round_button("back", 70)
	back.tooltip_text = "Back"
	back.position = Vector2(24, 24)
	back.pressed.connect(close_dialog)
	area.add_child(back)
	_dialog = page
	page.ready.connect(func() -> void: UIKit.pop_in(area, 0.18))
	return v


func close_dialog() -> void:
	if _dialog and is_instance_valid(_dialog):
		for f: Control in [code_edit, lan_list, lan_code_edit]:  # reused by the next dialog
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
	var l := UIKit.label(text, 21 if UIKit.wide else 24, color, 4)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l


## A big card to tap: the people who will play, and a line of text. Faces: see UIKit.avatar.
func _choice(parent: Control, text: String, sub: String, faces: Array[int], cb: Callable) -> void:
	var b := Button.new()
	b.custom_minimum_size = Vector2(366, 250) if UIKit.wide else Vector2(660, 270)
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := UIKit.row_box(false)
		sb.modulate_color = {"hover": Color(1.15, 1.15, 1.15), "pressed": Color(0.85, 0.85, 0.85)}.get(st, Color.WHITE)
		b.add_theme_stylebox_override(st, sb)
	b.tooltip_text = text
	b.pressed.connect(func() -> void:
		close_dialog()
		cb.call())
	UIKit.press_bounce(b)
	parent.add_child(b)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var r := _row(v, 6 if UIKit.wide else 14)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in faces.size():
		r.add_child(UIKit.avatar(faces[i], 78 if UIKit.wide else 132, main.SEAT_COLORS[i].darkened(0.35)))
	v.add_child(UIKit.title(text, 28 if UIKit.wide else 38))
	var l := UIKit.label(sub, 18 if UIKit.wide else 24, UIKit.MUTED, 4)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)


func _choices(parent: Control) -> BoxContainer:
	var b := BoxContainer.new()
	b.vertical = not UIKit.wide
	b.alignment = BoxContainer.ALIGNMENT_CENTER
	b.add_theme_constant_override("separation", 18)
	parent.add_child(b)
	return b


func open_cpu() -> void:
	var v := open_dialog("vs Computer", 1140)
	_note(v, "How many computer players? Practice offline: no entry fee, half XP.")
	var box := _choices(v)
	for n in [1, 2, 3]:
		var faces: Array[int] = [Profile.data["avatar"]]
		for i in n:
			faces.append(-1 - i)
		_choice(box, "%d opponent%s" % [n, "" if n == 1 else "s"], "You and %d computer player%s" % [n, "" if n == 1 else "s"], faces,
			main._start_game.bind(n + 1, n))
	_let_scroll(v)


func open_pass() -> void:
	var v := open_dialog("Pass & Play", 1140)
	_note(v, "How many friends share this phone? Take turns and pass it on.")
	var box := _choices(v)
	for n in [2, 3, 4]:
		var faces: Array[int] = []
		for i in n:
			faces.append(-1 - i)
		_choice(box, "%d players" % n, "One phone, %d seats" % n, faces, main._start_game.bind(n, 0))
	_let_scroll(v)


## The people at the top of the "with friends" pages: you and three empty seats.
func _friends_row(parent: Control) -> void:
	var r := _row(parent, 12)
	for i in 4:
		r.add_child(UIKit.avatar(Profile.data["avatar"] if i == 0 else -1 - i, 110 if UIKit.wide else 148, main.SEAT_COLORS[i].darkened(0.35)))


func _code_row(parent: Control, field: LineEdit, cb: Callable) -> void:
	var r := _row(parent, 12)
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	r.add_child(field)
	var join := UIKit.pill_button("Join", "blue", "", Vector2(200, 84), 32)
	join.pressed.connect(cb)
	r.add_child(join)


func open_friends() -> void:
	var v := open_dialog("Play with Friends", 660)
	v.alignment = BoxContainer.ALIGNMENT_BEGIN  # the code field stays above the keyboard
	_friends_row(v)
	var create := UIKit.pill_button("Create a room", "green", "home", Vector2(520, 100), 36)
	create.pressed.connect(main._online_go.bind("create"))
	v.add_child(create)
	_note(v, "You get a code. Share it with your friends.")
	v.add_child(_section_label("Have a code?"))
	_code_row(v, code_edit, main._online_go.bind("join"))
	_note(v, "No entry fee. Full XP.")


func open_wifi() -> void:
	var v := open_dialog("Same Wi-Fi", 660)
	v.alignment = BoxContainer.ALIGNMENT_BEGIN
	_friends_row(v)
	var host := UIKit.pill_button("Host a game", "green", "wifi", Vector2(520, 100), 36)
	host.pressed.connect(main._host_lan)
	v.add_child(host)
	_note(v, "You get a code. Friends on the same Wi-Fi type it to join. No internet needed.")
	v.add_child(_section_label("Have a code?"))
	_code_row(v, lan_code_edit, main._join_lan_code)
	v.add_child(_section_label("Games near you"))
	v.add_child(lan_list)
	main._start_lan_search()


func open_daily() -> void:
	var t: float = Profile.now()
	var st: Dictionary = Profile.daily_status(t)
	var v := open_dialog("Daily Reward", 860)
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
		close_dialog()
		var got: int = (await act("daily")).get("got", 0)
		if got > 0:
			coin_burst(_daily_tile["button"], got))
	v.add_child(claim)


func open_tasks() -> void:
	var v := open_dialog("Daily Tasks", 684)
	_note(v, "Games in every mode count. New tasks every day at midnight.")
	for task: Dictionary in Profile.tasks(Profile.now()):
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UIKit.row_box(task["ready"], Vector4(24, 12, 20, 14)))
		v.add_child(p)
		var r := _row(p, 16)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.alignment = BoxContainer.ALIGNMENT_CENTER
		r.add_child(info)
		info.add_child(UIKit.label(task["text"], 27, UIKit.CREAM, 5))
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		info.add_child(line)
		var b := UIKit.bar("bar_xp", 190, 24)
		b.max_value = task["goal"]
		b.value = task["done"]
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(b)
		line.add_child(UIKit.label("%d/%d" % [task["done"], task["goal"]], 22, UIKit.CREAM, 4))
		var claim := UIKit.pill_button("Done" if task["claimed"] else "+%d" % task["coins"], "green", "" if task["claimed"] else "coin", Vector2(200, 84), 30)
		claim.disabled = not task["ready"]
		claim.pressed.connect(func() -> void:
			close_dialog()
			var got: int = (await act("task", task["id"])).get("got", 0)
			if got > 0:
				coin_burst(_tasks_tile["button"], got))
		r.add_child(claim)


## Runs a coin action (see Profile.act): on the server once this player has an account there, else on the
## phone. Shows its own errors; the result then has no "got".
func act(op: String, arg: Variant = null) -> Dictionary:
	if not Profile.data["linked"]:
		return Profile.act(op, arg, Profile.now())
	show_busy("Connecting to the game server...", Net.leave)
	var res: Dictionary = await Net.account(op, arg)
	hide_busy()
	if res.get("error", "") != "":
		toast(res["error"], true)
	return res


func _on_gift() -> void:
	if Profile.gift_seconds_left(Profile.now()) > 0 and not Profile.rescue_available(Profile.now()):
		toast("Next free coins in %s" % _gift_tile["sub"].text)
		return
	var res := await act("gift")
	var got: int = res.get("got", 0)
	if got > 0:
		coin_burst(_gift_tile["button"], got)
		if res.has("rescue"):
			toast("Out of coins? Here are %d to keep playing." % got)
	elif not res.has("error"):
		toast("Next free coins in %s" % _gift_tile["sub"].text)


func _on_lucky() -> void:
	if not Profile.lucky_ready(Profile.now()):
		toast("You've had today's Lucky Throw. Come back tomorrow!")
		return
	var res := await act("lucky")
	if res.get("got", 0) > 0:
		main.start_lucky_throw(res)


## Coins fly from a widget to the coin counter.
func coin_burst(from: Control, amount: int) -> void:
	Sfx.play("coin")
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


func _setting_row(parent: Control, text: String) -> HBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.row_box(false, Vector4(28, 10, 20, 14)))
	parent.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	p.add_child(h)
	var l := UIKit.label(text, 27)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	return h


func open_settings() -> void:
	var v := open_dialog("Settings", 684)
	var gr := _setting_row(v, "Graphics")
	for opt in [["auto", "Auto"], ["low", "Low"], ["high", "High"]]:
		var b := UIKit.pill_button(opt[1], "orange" if Profile.setting("graphics") == opt[0] else "maroon", "", Vector2(116, 64), 24)
		b.pressed.connect(func() -> void:
			Profile.set_setting("graphics", opt[0])
			if main.has_method("apply_graphics"):
				main.apply_graphics()
			open_settings())
		gr.add_child(b)
	for e in [["sound", "Sound effects"], ["music", "Music"], ["vibration", "Vibration"]]:
		var on: bool = Profile.setting(e[0])
		var b := UIKit.pill_button("On" if on else "Off", "green" if on else "maroon", "", Vector2(130, 64), 26)
		b.pressed.connect(func() -> void:
			Profile.set_setting(e[0], not Profile.setting(e[0]))
			Sfx.apply()
			open_settings())
		_setting_row(v, e[1]).add_child(b)
	var google := UIKit.pill_button("Signed in" if Profile.data["google"] else "Sign in", "green" if Profile.data["google"] else "orange", "", Vector2(190, 64), 26)
	google.disabled = Profile.data["google"]
	google.pressed.connect(open_google)
	_setting_row(v, "Google account").add_child(google)
	_note(v, "Ashta Chamma · font Baloo 2 (SIL Open Font License)", Color(1, 1, 1, 0.45))


func open_google() -> void:
	var v := open_dialog("Google account", 684)
	_note(v, "Sign in to keep your coins, items, level and wins safe, and to play on with them on a new phone.")
	_note(v, "If you signed in on another phone before, that player opens here and replaces the player on this phone.", UIKit.GOLD)
	var go := UIKit.pill_button("Continue with Google", "blue", "", Vector2(520, 100), 34)
	go.pressed.connect(func() -> void:
		close_dialog()
		_google_login())
	v.add_child(go)


## Opens Google in the browser, then asks the game server until the sign-in has arrived there.
func _google_login() -> void:
	var state := Crypto.new().generate_random_bytes(32).hex_encode()
	var login := {"on": true}
	OS.shell_open(Net.GOOGLE_LOGIN + state)
	show_busy("Sign in with Google in your browser, then come back here.", func() -> void: login["on"] = false)
	var give_up := Time.get_ticks_msec() + 300000
	var res := {}
	while login["on"] and Time.get_ticks_msec() < give_up:
		await get_tree().create_timer(2.0).timeout
		if login["on"]:
			res = await Net.account("google", state)
			if res.has("account") and not res.has("waiting"):
				break  # an answer from the server, good or bad; without one the connection failed: ask again
	if not login["on"]:
		return
	hide_busy()
	if res.has("switched"):
		name_edit.text = Profile.data["name"]
		toast("Welcome back, %s!" % Profile.display_name())
	elif res.has("signed_in"):
		toast("Signed in. Your progress is safe.")
	else:
		toast(res["error"] if res.get("error", "") != "" else "Google sign-in took too long. Please try again.", true)


# ================================================================ coin store / collection

## The + beside your coins.
func open_coins() -> void:
	_tab["shop"] = "coin"
	show_page("shop")


func _fill_coins(body: Control) -> void:
	var free := PanelContainer.new()
	free.add_theme_stylebox_override("panel", UIKit.row_box(false, Vector4(26, 10, 22, 14)))
	free.custom_minimum_size.x = 684
	free.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(free)
	var fr := HBoxContainer.new()
	fr.add_theme_constant_override("separation", 14)
	free.add_child(fr)
	fr.add_child(UIKit.icon("coins", 84))
	var ft := UIKit.label("Free coins\nevery 4 hours", 25, UIKit.CREAM, 5)
	ft.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ft.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fr.add_child(ft)
	var left: int = Profile.gift_seconds_left(Profile.now())
	var gb := UIKit.pill_button("Collect %d" % Profile.GIFT_COINS if left == 0 else "%dh %02dm" % [left / 3600, left / 60 % 60],
		"green", "" if left == 0 else "clock", Vector2(250, 84), 28)
	gb.disabled = left > 0
	gb.pressed.connect(_on_gift)
	fr.add_child(gb)
	var g := _grid(body, 3 if UIKit.wide else 2, 18)
	for i in Profile.COIN_PACKS.size():
		g.add_child(_pack_card(i))
	_note(body, "You can always play with free coins.")


func _pack_card(i: int) -> Control:
	var pack: Dictionary = Profile.COIN_PACKS[i]
	var best := i == Profile.COIN_PACKS.size() - 1
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.row_box(best, Vector4(14, 16, 14, 20)))
	p.custom_minimum_size = Vector2(333, 300 if UIKit.wide else 336)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	var pic := UIKit.icon("res://art/ui/coins_%d.png" % (i + 1), 130 if UIKit.wide else 164)
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(pic)
	v.add_child(UIKit.title(UIKit.format_coins(pack["coins"]), 36))
	var b := UIKit.pill_button("₹%s" % UIKit.format_coins(pack["inr"]), "green", "", Vector2(240, 84), 34)
	b.pressed.connect(_buy_with_money)
	v.add_child(b)
	if best:
		var over := Control.new()  # a container child, so the ribbon can sit where it likes
		over.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(over)
		var rib := UIKit.icon("res://art/ui/ribbon_best.png", 150)
		rib.size = Vector2(170, 90)
		rib.position = Vector2(148, -30)
		over.add_child(rib)
		var l := UIKit.label("Best value", 20, UIKit.CREAM, 4)
		l.add_theme_font_override("font", UIKit.font(800))
		l.position = Vector2(174, 20)
		l.rotation_degrees = -7
		over.add_child(l)
	return p


## shortcut: no payment service is connected, so this takes no money and gives nothing. When the game
## is on Google Play, start its billing here and grant the coins or item only after Google confirms.
func _buy_with_money() -> void:
	toast("Buying opens when the game is on Google Play. Nothing was charged.")


const KINDS := [["pawn", "Pawns"], ["cowrie", "Cowries"], ["cloth", "Maps"]]
var _tab := {"shop": "coin", "collection": "pawn"}  # the open tab of each page


## Shop: coins, then everything you do not own yet. Collection: every item. Tabs by kind, and in each
## tab a section for every rarity.
func _build_items(page: Control, mode: String) -> void:
	var shop := mode == "shop"
	var body := _column(page, "Shop" if shop else "Collection")
	var scroll := body.get_parent() as ScrollContainer
	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override("separation", 10)
	scroll.add_sibling(tabs)
	scroll.get_parent().move_child(tabs, 1)
	for e: Array in ([["coin", "Coins"]] if shop else []) + KINDS:
		var b := Button.new()
		b.name = e[0]
		b.text = e[1]
		b.icon = {"coin": UIKit.tex("icon_coin"), "pawn": ItemLooks.icon("pawn_royal"), "cowrie": ItemLooks.icon("cowrie_ivory"),
			"cloth": ItemLooks.icon("cloth_kanchi")}[e[0]]
		b.expand_icon = true
		b.custom_minimum_size = Vector2(210, 76) if UIKit.wide else Vector2(163 if shop else 220, 124)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT if UIKit.wide else HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER if UIKit.wide else VERTICAL_ALIGNMENT_TOP
		b.add_theme_constant_override("icon_max_width", 60 if UIKit.wide else 70)
		b.add_theme_font_override("font", UIKit.font(800))
		b.add_theme_font_size_override("font_size", 25)
		b.pressed.connect(func() -> void:
			_tab[mode] = e[0]
			scroll.scroll_vertical = 0
			_refresh())
		UIKit.press_bounce(b)
		tabs.add_child(b)
	var fill := func() -> void:
		if not page.visible:
			return
		var kind: String = _tab[mode]
		for b: Button in tabs.get_children():
			for st in ["normal", "hover", "pressed", "focus"]:
				b.add_theme_stylebox_override(st, UIKit.row_box(b.name == kind, Vector4(10, 8, 10, 10)))
		_clear(body)
		if kind == "coin":
			_fill_coins(body)
		else:
			if kind == "pawn":
				_note(body, "In a match, pawns take each player's colour.")
			for r in Profile.RARITIES.size():
				var cards := Profile.ITEMS.filter(func(it: Dictionary) -> bool:
					return it["kind"] == kind and Profile.rarity(it) == r and not (shop and Profile.owns(it["id"])))
				if cards.is_empty():
					continue
				body.add_child(_rarity_ribbon(r))
				var nodes: Array[Control] = []
				nodes.assign(cards.map(_item_card))
				var rows := UIKit.card_rows(nodes, 5 if UIKit.wide else 3, 12)
				rows.add_theme_constant_override("separation", 46 if r == 3 else 16)  # room for the crowns
				body.add_child(rows)
		_let_scroll(body)
	_refreshers.append(fill)
	fill.call()


func _rarity_ribbon(r: int) -> Control:
	var t := UIKit.plaque(Profile.RARITIES[r], Vector2(370, 120), 32)
	t.texture = UIKit.tex("ribbon_rarity_%d" % r)
	(t.get_node("Text") as Control).offset_left = 54  # clear of the gem
	if r == 3:
		t.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		t.custom_minimum_size.y = 120
	return t


const CARD := Vector2(220, 294)


func _item_card(it: Dictionary) -> Control:
	var id: String = it["id"]
	var eq: bool = Profile.equipped(it["kind"]) == id
	var card := Control.new()
	card.custom_minimum_size = CARD
	var frame := UIKit.icon("res://art/ui/card_rarity_%d.png" % Profile.rarity(it), CARD.x)
	frame.stretch_mode = TextureRect.STRETCH_SCALE
	frame.custom_minimum_size = Vector2(CARD.x, CARD.y * 589 / 495)  # the picture has room for a crown on top
	_put(card, frame, Vector2(0, -CARD.y * 83 / 495))
	var rich: bool = Profile.rarity(it) == 3  # the legendary frame is thicker: everything sits a little tighter
	var ps := 116.0 if rich else 136.0
	_put(card, item_preview(it, ps), Vector2((CARD.x - ps) / 2, 26 if rich else 20))
	var n := UIKit.label(it["name"], 22, UIKit.CREAM, 6)
	n.add_theme_font_override("font", UIKit.font(800))
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.custom_minimum_size = Vector2(CARD.x, 34)
	_put(card, n, Vector2(0, 138 if rich else 150))
	var size := Vector2(138, 64) if rich else Vector2(162, 64)
	var why: String = Profile.buy_block_reason(id)
	var price: String = UIKit.format_coins(it["price"])
	var b: Button
	if eq:
		b = UIKit.pill_button("In use", "maroon", "", size, 24)
		b.disabled = true
		_put(card, UIKit.icon("star", 50), Vector2(CARD.x - 58, 6))
	elif Profile.owns(id):
		b = UIKit.pill_button("Use", "green", "", size, 26)
		b.pressed.connect(func() -> void: Profile.equip(id))
	elif it.has("inr"):
		b = UIKit.pill_button("₹%d" % it["inr"], "green", "", size, 28)
		b.pressed.connect(_buy_with_money)
	elif why.begins_with("Level"):
		b = UIKit.pill_button("Level %d\n%s" % [it["level"], price], "maroon", "lock", size, 19)
		b.disabled = true
	else:
		b = UIKit.pill_button(price, "orange", "coin", size, 24)
		b.pressed.connect(func() -> void:
			if Profile.data["coins"] < it["price"]:
				toast("You need %s coins. Tap + for more." % price, true)
			elif (await act("buy", id)).get("got", 0) > 0:
				Profile.equip(id)
				Sfx.play("coin")
				toast("%s bought. It is on your table now!" % it["name"]))
	_put(card, b, Vector2((CARD.x - size.x) / 2, 176 if rich else 196))
	return card


## Picture of a collection item, a photo of the real 3D item (build_assets.py photos).
func item_preview(it: Dictionary, size: float) -> Control:
	var c := UIKit.icon("profile", size)
	c.texture = ItemLooks.icon(it["id"])
	c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return c


# ================================================================ leaderboard / profile

var _leaders_body: BoxContainer


## Two halves of a page: stacked on a phone, side by side in a wide window.
func _halves(body: Control) -> BoxContainer:
	var b := BoxContainer.new()
	b.vertical = not UIKit.wide
	b.add_theme_constant_override("separation", 34 if UIKit.wide else 14)
	body.add_child(b)
	return b


func _put(parent: Control, c: Control, at: Vector2) -> void:
	c.position = at
	c.size = c.custom_minimum_size
	parent.add_child(c)


func _build_leaders(page: Control) -> void:
	_leaders_body = _halves(_column(page, "Leaderboard"))


func _refresh_leaders() -> void:
	_clear(_leaders_body)
	var d: Dictionary = Profile.data
	var w := 440.0 if UIKit.wide else 684.0
	var hero := Control.new()  # you on the velvet stand, under the crown
	hero.custom_minimum_size = Vector2(w, 440)
	_leaders_body.add_child(hero)
	var mid := w / 2
	var stand := UIKit.icon("res://art/ui/pedestal.png", 420)
	stand.custom_minimum_size = Vector2(420, 165)
	_put(hero, stand, Vector2(mid - 210, 270))
	_put(hero, UIKit.avatar(d["avatar"], 240, Color("#7a2030"), "ring_ornate"), Vector2(mid - 120, 70))
	_put(hero, UIKit.icon("res://art/ui/crown.png", 116), Vector2(mid - 58, -6))
	_put(hero, UIKit.level_badge(d["level"], 78), Vector2(mid + 62, 226))
	var rank: int = _leaders.get("rank", 0)
	_put(hero, UIKit.plaque("%s  #%d" % [Profile.display_name(), rank] if rank > 0 else Profile.display_name(), Vector2(330, 76), 26), Vector2(mid - 165, 338))
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 12)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_leaders_body.add_child(list)
	list.add_child(_section_label("World ranking"))
	if _leaders.has("error"):
		_note(list, _leaders["error"])
		var again := UIKit.pill_button("Try again", "green", "", Vector2(260, 84), 28)
		again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		again.pressed.connect(_load_leaders)
		list.add_child(again)
	elif not _leaders.has("top"):
		_note(list, "Loading the world ranking...")
	elif _leaders["top"].is_empty():
		_note(list, "Nobody has beaten a real player yet. Be the first!")
	else:
		for r: Dictionary in _leaders["top"]:
			list.add_child(_rank_row(r))
	if _leaders.has("top") and rank == 0:
		_note(list, "Beat a real player in Play Online to get on the list.")
	_let_scroll(_leaders_body)


var _leaders := {}  # the server's last answer: {top, rank} or {error}


func _load_leaders() -> void:
	_leaders.erase("error")
	_refresh_leaders()
	var res: Dictionary = await Net.account("leaders")
	if not res.has("error"):
		_leaders = res
	elif not _leaders.has("top"):  # else keep showing the last list
		_leaders = {"error": res["error"] if res["error"] != "" else "Loading was stopped."}
	_refresh_leaders()


func _rank_row(r: Dictionary) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.row_box(r["me"], Vector4(24, 6, 34, 10)))
	p.custom_minimum_size.y = 72 if UIKit.wide else 98
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	p.add_child(h)
	var side := 48 if UIKit.wide else 68
	var place: Control
	if r["rank"] <= 3:
		place = UIKit.icon(["medal_gold", "medal_silver", "medal_bronze"][r["rank"] - 1], side)
	else:
		place = UIKit.label(str(r["rank"]), 26 if UIKit.wide else 32, UIKit.CREAM, 5)
		(place as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		place.custom_minimum_size.x = side
	place.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(place)
	var face := UIKit.avatar(r["avatar"], side)
	face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(face)
	var n := UIKit.label(r["name"], 24 if UIKit.wide else 28)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(n)
	var w := UIKit.label("%d win%s" % [r["wins"], "" if r["wins"] == 1 else "s"], 26 if UIKit.wide else 32, UIKit.GOLD, 6)
	w.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(w)
	return p


func _stat_row(icon_name: String, text: String, value: String) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.row_box(false, Vector4(30, 6, 34, 10)))
	p.custom_minimum_size.y = 72 if UIKit.wide else 98
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	p.add_child(h)
	h.add_child(UIKit.icon(icon_name, 48 if UIKit.wide else 64))
	var l := UIKit.label(text, 24 if UIKit.wide else 28)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	h.add_child(UIKit.label(value, 30 if UIKit.wide else 38, UIKit.GOLD, 5))
	return p


## One record as a tile: icon, what it is, and a big number.
func _stat_tile(icon_name: String, text: String, value: String) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.row_box(false, Vector4(20, 8, 14, 12)))
	p.custom_minimum_size = Vector2(326, 96) if UIKit.wide else Vector2(335, 126)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	p.add_child(h)
	h.add_child(UIKit.icon(icon_name, 60 if UIKit.wide else 78))
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", -8)
	h.add_child(v)
	v.add_child(UIKit.label(text, 22, UIKit.CREAM, 4))
	v.add_child(UIKit.label(value, 34 if UIKit.wide else 42, UIKit.GOLD, 6))
	return p


func _build_profile(page: Control) -> void:
	var halves := _halves(_column(page))
	var w := 440.0 if UIKit.wide else 684.0
	var mid := w / 2
	var hero := Control.new()
	hero.custom_minimum_size = Vector2(w, 520)
	halves.add_child(hero)
	var velvet := UIKit.icon("res://art/ui/curtain.png", w)
	velvet.stretch_mode = TextureRect.STRETCH_SCALE
	velvet.custom_minimum_size = Vector2(w + 70, 440)
	_put(hero, velvet, Vector2(-35, 0))
	_put(hero, _title("Profile"), Vector2(mid - (200 if UIKit.wide else 240), 2))
	var face := Control.new()
	face.custom_minimum_size = Vector2(270, 270)
	_put(hero, face, Vector2(mid - 135, 100))
	var pencil := Button.new()  # top right of the portrait: choose another one
	pencil.flat = true
	pencil.tooltip_text = "Change avatar"
	pencil.custom_minimum_size = Vector2(84, 84)
	pencil.add_child(UIKit.icon("pencil", 84))
	pencil.pressed.connect(open_avatars)
	UIKit.press_bounce(pencil)
	_put(hero, pencil, Vector2(mid + 62, 96))
	name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_edit.custom_minimum_size = Vector2(340, 62)
	name_edit.add_theme_font_size_override("font_size", 30)
	_put(hero, name_edit, Vector2(mid - 170, 374))
	var rename := Button.new()
	rename.flat = true
	rename.tooltip_text = "Change name"
	rename.custom_minimum_size = Vector2(60, 60)
	rename.add_child(UIKit.icon("pencil", 60))
	rename.pressed.connect(func() -> void:
		name_edit.grab_focus()
		name_edit.caret_column = name_edit.text.length())
	_put(hero, rename, Vector2(mid + 140, 375))
	var xb := UIKit.bar("bar_xp", 330, 34)
	_put(hero, xb, Vector2(mid - 140, 462))
	var xt := UIKit.label("", 21, UIKit.CREAM, 5)
	xt.set_anchors_preset(Control.PRESET_FULL_RECT)
	xt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	xt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	xb.add_child(xt)
	var badge := Control.new()
	badge.custom_minimum_size = Vector2(76, 76)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_put(hero, badge, Vector2(mid - 190, 440))
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	halves.add_child(body)
	var fill := func() -> void:
		if not page.visible:
			return
		var d: Dictionary = Profile.data
		for c: Control in [face, badge, body]:
			_clear(c)
		face.add_child(UIKit.avatar(d["avatar"], 270, Color("#7a2030"), "ring_ornate"))
		badge.add_child(UIKit.level_badge(d["level"], 76))
		xb.max_value = Profile.xp_needed(d["level"])
		xb.value = d["xp"]
		xt.text = "%d / %d XP" % [d["xp"], Profile.xp_needed(d["level"])]
		body.add_child(_section_label("Records"))
		var g := _grid(body, 2, 12)
		var games: int = d["games"]
		for r in [["pawns", "Games played", str(games)], ["trophy", "Wins", str(d["wins"])],
				["star", "Win rate", "%d%%" % (roundi(100.0 * d["wins"] / games) if games > 0 else 0)],
				["pawn", "Captures", str(d["captures"])], ["medal_gold", "Podiums", str(d["podiums"])],
				["heart", "Best streak", str(d["best_streak"])], ["globe", "Online wins", str(d["online_wins"])],
				["coin", "Most coins", UIKit.format_coins(d["best_coins"])]]:
			g.add_child(_stat_tile(r[0], r[1], r[2]))
		body.add_child(_section_label("In use"))
		var strip := _grid(body, 3, 12)
		for e: Array in KINDS:  # tap one to change it in the collection
			var it: Dictionary = Profile.item(Profile.equipped(e[0]))
			var b := Button.new()
			b.custom_minimum_size = Vector2(214, 176)
			b.text = it["name"]
			b.icon = ItemLooks.icon(it["id"])
			b.expand_icon = true
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
			b.add_theme_constant_override("icon_max_width", 112)
			b.add_theme_font_size_override("font_size", 22)
			for st in ["normal", "hover", "pressed", "focus"]:
				b.add_theme_stylebox_override(st, UIKit.row_box(false, Vector4(10, 10, 10, 14)))
			b.pressed.connect(func() -> void:
				_tab["collection"] = e[0]
				show_page("collection"))
			UIKit.press_bounce(b)
			strip.add_child(b)
		_let_scroll(halves)
	_refreshers.append(fill)


## Every portrait, on its own page. Tapping one uses it.
func open_avatars() -> void:
	var v := open_dialog("Choose avatar", 1140)
	var g := _grid(v, 6 if UIKit.wide else 3, 16)
	for i in Profile.AVATARS:
		var on: bool = i == Profile.data["avatar"]
		var side := 170 if UIKit.wide else 204
		var b := Button.new()
		b.flat = true
		b.custom_minimum_size = Vector2(side, side)
		b.tooltip_text = "Avatar %d" % (i + 1)
		b.add_child(UIKit.avatar(i, side, Color("#c98a1e") if on else Color("#7a2030"), "ring_ornate" if on else "avatar_ring"))
		if on:
			var tick := UIKit.icon("star", 56)
			tick.position = Vector2(side - 60, 0)
			b.add_child(tick)
		b.pressed.connect(func() -> void:
			Profile.data["avatar"] = i
			Profile.save()
			close_dialog())
		UIKit.press_bounce(b)
		g.add_child(b)
	_let_scroll(v)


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
	"wifi": {"icon": "wifi_off", "title": "Game not found", "big": "",
		"text": "No game answered to that code. Check the 4 letters, and that both phones are on the same Wi-Fi."},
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
	shade.color = Color(0.06, 0.02, 0.015, 0.5)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_state.add_child(shade)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_CENTER)
	col.grow_horizontal = Control.GROW_DIRECTION_BOTH
	col.grow_vertical = Control.GROW_DIRECTION_BOTH
	_state.add_child(col)
	col.add_child(UIKit.title_plaque(st["title"], 480, 38))
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = UIKit.fit(680)
	v.add_theme_constant_override("separation", 16)
	col.add_child(v)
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
		"wifi":
			var b := UIKit.button("Enter a code", "gold", Vector2(210, 66), 24)
			b.pressed.connect(func() -> void:
				hide_state()
				open_wifi())
			r.add_child(b)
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
