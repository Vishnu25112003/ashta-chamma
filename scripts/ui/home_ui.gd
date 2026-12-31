class_name HomeUI
extends Control
## Menus: Home (modes, rewards), Play Online (arenas), Shop, Collection, Settings and the pop-ups. The
## other pages have their own files: FriendsPage, LeadersPage, EventsPage, PassPage, ProfilePage. Everything has a portrait (phone) and a wide (PC) layout; the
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
var _coins_pill: PanelContainer
var _gems_pill: PanelContainer
var _mail_dot: Panel
var _pass_bar: Dictionary
var _card_holder: Control
var _card_size := Vector2.ZERO
var _arena_dots: HBoxContainer
var _gift_tile: Dictionary
var _tasks_tile: Dictionary
var _daily_tile: Dictionary
var _lucky_tile: Dictionary
var _leaders_tile: Dictionary
var _chests_tile: Dictionary
var _offer_tile: Dictionary
var _goal_bar: Dictionary
const CHEST_COLORS: Array[Color] = [Color("#8a4a1c"), Color("#234a9c"), Color("#a3182c")]  # wooden, silver, golden
const POLL_SECONDS := 20.0  # how often the menus ask for requests and invitations

var friends := {}  # the server's last answers, see accounts.gd
var leaders := {}  # tab -> answer
var poll_wait := POLL_SECONDS
var _polling := false
var _invite_shown := ""  # room code of the last invitation that popped up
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


func _process(delta: float) -> void:
	if visible and _page == "home":
		_update_reward_tiles()
	poll_wait -= delta
	if poll_wait <= 0.0 and not _polling and _free():
		_poll_friends()


## No dialog, message, lobby or typing in the way.
func _free() -> bool:
	return visible and _dialog == null and _state == null and _busy == null and not main.lobby_panel.visible \
		and not get_viewport().gui_get_focus_owner() is LineEdit


## Looks for new requests and invitations on every menu page, and shows an invitation once.
func _poll_friends() -> void:
	_polling = true
	await load_friends()
	_polling = false
	poll_wait = POLL_SECONDS
	var room: String = friends.get("invite", {}).get("room", "")
	if room != "" and room != _invite_shown and _free():
		_invite_shown = room
		if _page != "friends" or _tab["friends"] != "inbox":  # the inbox shows it already
			_open_invitation()


func _open_invitation() -> void:
	var v := open_popup("Invitation", 620)
	_row(v, 8).add_child(UIKit.icon("people", 120))
	_note(v, "%s invites you to play!" % friends["invite"]["name"], UIKit.CREAM)
	var r := _row(v, 16)
	var later := UIKit.pill_button("Later", "maroon", "", Vector2(230, 84), 30)
	later.pressed.connect(close_dialog)
	r.add_child(later)
	var join := UIKit.pill_button("Join", "green", "", Vector2(250, 84), 32)
	join.pressed.connect(join_invitation)
	r.add_child(join)


func join_invitation() -> void:
	close_dialog()
	if not friends.has("invite"):
		return
	code_edit.text = friends["invite"]["room"]
	friends.erase("invite")
	main._online_go("join")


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
	for p in ["home", "play", "shop", "collection", "leaders", "profile", "friends", "events", "pass"]:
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
	for e: Array in [["leaders", LeadersPage], ["profile", ProfilePage], ["friends", FriendsPage], ["events", EventsPage], ["pass", PassPage]]:
		_pages[e[0]].add_child(e[1].new(self))
	_build_nav(bottom, inset[1])
	var half := UIKit.fit(700) / 2
	status_label.offset_left = -half
	status_label.offset_right = half
	status_label.offset_bottom = -bottom - 14
	status_label.offset_top = status_label.offset_bottom - 36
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

	h.add_theme_constant_override("separation", 14 if UIKit.wide else 9)
	var me := Button.new()  # your portrait opens the profile
	me.flat = true
	me.custom_minimum_size = Vector2(94, 84)
	me.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	me.pressed.connect(show_page.bind("profile"))
	me.tooltip_text = "Your profile"
	h.add_child(me)
	_top_avatar = Control.new()
	_top_avatar.position = Vector2(0, -2)
	_top_avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	me.add_child(_top_avatar)
	var gear := UIKit.round_button("gear", 64, "wood")
	gear.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gear.tooltip_text = "Settings"
	gear.pressed.connect(open_settings)
	h.add_child(gear)
	var inbox := UIKit.round_button("", 64, "wood")
	inbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	inbox.tooltip_text = "Inbox"
	inbox.pressed.connect(open_inbox)
	var mail := Drawn.mail(36)
	mail.position = Vector2(14, 13)
	inbox.add_child(mail)
	_mail_dot = UIKit.badge(28)
	_mail_dot.position = Vector2(42, -4)
	inbox.add_child(_mail_dot)
	h.add_child(inbox)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(gap)
	_gems_pill = _money_pill("gem", 164, "Get more gems", open_shop_at.bind("Gems"))
	h.add_child(_gems_pill)
	_coins_pill = _money_pill("coin", 200, "Get more coins", open_coins)
	h.add_child(_coins_pill)


func _money_pill(icon_name: String, width: float, tip: String, cb: Callable) -> PanelContainer:
	var p := UIKit.pill(icon_name, "0", 25)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.custom_minimum_size.x = width
	var psb := UIKit.dark_box(0.95, 28, UIKit.FRAME)
	psb.content_margin_left = 6
	psb.content_margin_right = 4
	p.add_theme_stylebox_override("panel", psb)
	var value: Label = p.find_child("Value", true, false)
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var plus := UIKit.round_button("", 48, "green", "+")
	plus.tooltip_text = tip
	plus.add_theme_font_size_override("font_size", 34)
	plus.pressed.connect(cb)
	value.get_parent().add_child(plus)
	return p


func _build_nav(height: int, inset: int) -> void:
	var h := _bar_row("bar_bottom", false, height, inset)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 14 if UIKit.wide else 0)
	if not UIKit.wide:
		h.offset_top = 18  # keeps the open tab inside the bar, clear of its gold edge
		h.offset_bottom = -inset - 8
	for e in [["home", "Home", "home"], ["friends", "Friends", "people"], ["collection", "Collection", "pawn"],
			["events", "Events", "trophy"], ["shop", "Shop", "bag"]]:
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
		var dot := UIKit.badge(32)
		dot.name = "Dot"
		dot.position = Vector2(48 if UIKit.wide else 84, 2)
		b.add_child(dot)
	_style_nav()


func _style_nav() -> void:
	for k: String in _nav:
		var b: Button = _nav[k]
		var on := k == _page or (k == "home" and not _nav.has(_page))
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
	if not status_label.has_theme_stylebox_override("normal"):  # not a toast that is still showing
		status_label.text = ""
	_page = p
	for k: String in _pages:
		_pages[k].visible = k == p
	_style_nav()
	page_changed.emit(p)
	_refresh()
	UIKit.pop_in(_pages[p], 0.18)


# ================================================================ home page

func _build_home(page: Control) -> void:
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.offset_top = 34
	col.offset_bottom = -10
	col.add_theme_constant_override("separation", 14)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(col)

	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", 10)
	col.add_child(top)
	_gift_tile = _top_tile(top, "coins", "Free Rewards", open_free_rewards)
	_lucky_tile = _top_tile(top, "shell", "Lucky Throw", _on_lucky)
	_leaders_tile = _top_tile(top, "trophy", "Leaderboard", show_page.bind("leaders"))

	var mid := HBoxContainer.new()
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 40 if UIKit.wide else 8)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(mid)
	var left := _side_column(mid)
	var centre := VBoxContainer.new()
	centre.custom_minimum_size.x = 760 if UIKit.wide else 440
	centre.add_theme_constant_override("separation", 12)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(centre)
	var right := _side_column(mid)
	_daily_tile = _side_tile(left, "gift", "Streak", open_daily)
	_tasks_tile = _side_tile(left, "star", "Tasks", open_tasks)
	_side_tile(left, "people", "Invite", open_invite)
	_chests_tile = _side_tile(right, "chest_2", "Chests", open_chests)
	_offer_tile = _side_tile(right, "gem", "Offer", open_offer)
	_side_tile(right, "?", "Rules", open_rules)

	centre.add_child(_build_pass_bar())
	var list: Container = centre
	if UIKit.wide:
		list = GridContainer.new()
		(list as GridContainer).columns = 2
		list.size_flags_vertical = Control.SIZE_EXPAND_FILL
		list.add_theme_constant_override("h_separation", 12)
		list.add_theme_constant_override("v_separation", 12)
	var online := _banner("Play Online", "Win coins and chests", Color("#a81c26"), UIKit.tex("arena_3"), true, show_page.bind("play"))
	centre.add_child(online)
	if list != centre:
		centre.add_child(list)
	for e in [["vs Computer", "Offline practice", Color("#b06a10"), UIKit.tex("avatar_10"), open_cpu],
			["Play with Friends", "Room code, 2 to 4", Color("#6a22a0"), UIKit.tex("icon_people"), open_friends],
			["Same Wi-Fi", "No internet needed", Color("#174fae"), UIKit.tex("icon_wifi"), open_wifi],
			["Pass & Play", "One phone, 2 to 4", Color("#12703a"), UIKit.tex("icon_pawns"), open_pass]]:
		list.add_child(_banner(e[0], e[1], e[2], e[3], false, e[4]))


func _side_column(parent: Control) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 124
	v.add_theme_constant_override("separation", 0 if UIKit.wide else 6)  # a close stack from the top
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(v)
	return v


## A picture to tap with its name on a ribbon and, under it, what is happening there.
func _side_tile(parent: Control, icon_name: String, text: String, cb: Callable) -> Dictionary:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", -8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(box)
	var side := 78.0 if UIKit.wide else 104.0
	var b := UIKit.round_button("", side)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.tooltip_text = text
	b.pressed.connect(cb)
	var pic: Control = UIKit.icon(icon_name, side * 0.68) if icon_name != "?" else UIKit.centred(UIKit.title("?", int(side * 0.58)))
	pic.position = Vector2(side * 0.16, side * 0.1)
	pic.size = Vector2.ONE * side * 0.68
	b.add_child(pic)
	box.add_child(b)
	var l := UIKit.centred(UIKit.label(text, 21, UIKit.CREAM, 4))
	l.add_theme_font_override("font", UIKit.font(800))
	l.add_theme_stylebox_override("normal", UIKit.box(Color("#4a1018"), 14, UIKit.FRAME, 2, Vector4(6, 0, 6, 0)))
	box.add_child(l)
	var gap := Control.new()
	gap.custom_minimum_size.y = 12
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(gap)
	var sub := UIKit.centred(UIKit.label("", 19, UIKit.GOLD, 5))
	box.add_child(sub)
	var dot := UIKit.badge(32)
	dot.position = Vector2(side - 28, 0)
	b.add_child(dot)
	return {"button": b, "sub": sub, "dot": dot}


## One of the three wide buttons on top: icon on its edge, name, and a timer or "Collect now!".
func _top_tile(parent: Control, icon_name: String, text: String, cb: Callable) -> Dictionary:
	var b := Button.new()
	b.custom_minimum_size = Vector2(226, 92)
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, UIKit.row_box(false))
	b.tooltip_text = text
	b.pressed.connect(cb)
	UIKit.press_bounce(b)
	parent.add_child(b)
	var pic := UIKit.icon(icon_name, 56)
	pic.position = Vector2(85, -30)
	pic.size = Vector2(56, 56)
	b.add_child(pic)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_top = 22
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", -8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var name_l := UIKit.centred(UIKit.label(text, 24, UIKit.CREAM, 5))
	name_l.add_theme_font_override("font", UIKit.font(800))
	v.add_child(name_l)
	var sub := UIKit.centred(UIKit.label("", 20, UIKit.GOLD, 4))
	v.add_child(sub)
	var dot := UIKit.badge(34)
	dot.position = Vector2(200, -10)
	b.add_child(dot)
	return {"button": b, "sub": sub, "dot": dot}


## A card for one way to play: name on the left, picture on the right. `scene`: a wide picture that fills
## its half, else an icon.
func _banner(text: String, sub: String, color: Color, pic: Texture2D, scene: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(360, 80) if UIKit.wide else Vector2(360, 104 if not scene else 118)
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_stretch_ratio = 1.2 if scene else 1.0
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.tooltip_text = text
	b.pressed.connect(cb)
	UIKit.press_bounce(b)
	var card := UIKit.framed_card(Vector2(360, 80), color, false)
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(card)
	var inner: Control = card.get_node("Inner")
	var art := TextureRect.new()
	art.texture = pic
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED if scene else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.anchor_left = 0.45 if scene else 0.66
	art.offset_top = 0 if scene else 6
	art.offset_bottom = 0 if scene else -6
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(art)
	if scene:  # fades into the card's colour
		var sh := Shader.new()
		sh.code = "shader_type canvas_item; void fragment() { COLOR.a *= smoothstep(0.0, 0.55, UV.x); }"
		var m := ShaderMaterial.new()
		m.shader = sh
		art.material = m
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 30
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", -8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var l := UIKit.label(text, 40 if scene else 26 if UIKit.wide else 31, UIKit.CREAM, 8)
	l.add_theme_font_override("font", UIKit.font(800))
	l.add_theme_color_override("font_outline_color", color.darkened(0.75))
	v.add_child(l)
	v.add_child(UIKit.label(sub, 20, UIKit.GOLD, 4))
	return b


func _build_pass_bar() -> Control:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 78 if UIKit.wide else 92)
	var sb := UIKit.sb_tex("row_purple", 28)
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, sb)
	b.tooltip_text = "Season Pass"
	b.pressed.connect(show_page.bind("pass"))
	UIKit.press_bounce(b)
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 16
	h.offset_right = -18
	h.add_theme_constant_override("separation", 12)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	h.add_child(UIKit.icon("crown", 56 if UIKit.wide else 66))
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(line)
	var t := UIKit.label("Season Pass", 24, UIKit.GOLD, 5)
	t.add_theme_font_override("font", UIKit.font(800))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(t)
	var left := UIKit.label("", 20, UIKit.CREAM, 4)
	line.add_child(left)
	var bar := UIKit.bar("bar_xp", 200, 26)
	bar.max_value = Profile.PASS_STEP
	v.add_child(bar)
	var text := UIKit.centred(UIKit.label("", 18, UIKit.CREAM, 5))
	text.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar.add_child(text)
	var dot := UIKit.badge(34)
	dot.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	dot.offset_left = -26
	dot.offset_right = 8
	dot.offset_top = -10
	dot.offset_bottom = 24
	b.add_child(dot)
	_pass_bar = {"button": b, "left": left, "bar": bar, "text": text, "dot": dot}
	return b


# ================================================================ play online: pick an arena

func _build_play(page: Control) -> void:
	_card_size = Vector2(238, 412) if UIKit.wide else Vector2(470, 700)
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
	var goal := _build_goal_bar()
	if UIKit.wide:
		goal.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 14)
		page.add_child(goal)
	else:
		mid.add_child(goal)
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
	if not UIKit.wide:
		for right in [false, true]:
			var arrow := UIKit.round_button("back", 72)
			arrow.tooltip_text = "Next arena" if right else "Previous arena"
			arrow.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT if right else Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 14)
			(arrow.get_child(0) as TextureRect).flip_h = right
			arrow.pressed.connect(func() -> void: _set_arena(arena + (1 if right else -1)))
			page.add_child(arrow)
	refresh_arenas()


## Today's tasks as one bar over the arenas.
func _build_goal_bar() -> Control:
	var b := Button.new()
	b.custom_minimum_size = Vector2(300, 64) if UIKit.wide else Vector2(440, 88)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, UIKit.sb_tex("row_purple", 28))
	b.tooltip_text = "Daily tasks"
	b.pressed.connect(open_tasks)
	UIKit.press_bounce(b)
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 22
	h.offset_right = -16
	h.add_theme_constant_override("separation", 14)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", -2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var t := UIKit.centred(UIKit.label("Daily goal", 19 if UIKit.wide else 24, UIKit.CREAM, 4))
	t.add_theme_font_override("font", UIKit.font(800))
	v.add_child(t)
	var bar := UIKit.bar("bar_xp", 200, 22 if UIKit.wide else 26)
	bar.max_value = Profile.TASKS.size()
	v.add_child(bar)
	var text := UIKit.centred(UIKit.label("", 17, UIKit.CREAM, 5))
	text.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar.add_child(text)
	h.add_child(UIKit.icon("gift", 46 if UIKit.wide else 62))
	_goal_bar = {"bar": bar, "text": text}
	return b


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


func _set_tile(tile: Dictionary, sub: String, n: int) -> void:
	tile["sub"].text = sub
	UIKit.set_badge(tile["dot"], n)


## Everything on the menus that counts down or can be ready.
func _update_reward_tiles() -> void:
	var t: float = Profile.now()
	Profile.roll(t)
	var left: int = Profile.gift_seconds_left(t)
	_set_tile(_gift_tile, "Collect now!" if left == 0 else UIKit.time_left(left), 1 if left == 0 else 0)
	var lucky: bool = Profile.lucky_ready(t)
	var again: bool = Profile.lucky_again_ready(t)
	_set_tile(_lucky_tile, "1 free throw!" if lucky else "Try again!" if again else "Tomorrow", 1 if lucky else 0)
	_set_tile(_leaders_tile, "Ends in " + UIKit.time_left(Profile.week_seconds_left(t)), 0)
	var ds: Dictionary = Profile.daily_status(t)
	_set_tile(_daily_tile, "Day %d" % (ds["day"] + 1), 1 if ds["ready"] else 0)
	var tasks: Array = Profile.tasks(t)
	var ready_n := tasks.filter(func(k: Dictionary) -> bool: return k["ready"]).size()
	var done_n := tasks.filter(func(k: Dictionary) -> bool: return k["claimed"]).size()
	_set_tile(_tasks_tile, "%d of %d" % [done_n, tasks.size()], ready_n)
	var chests: int = Profile.data["chests"].size()
	var open_n := range(chests).filter(func(i: int) -> bool: return Profile.chest_seconds_left(i, t) == 0).size()
	_set_tile(_chests_tile, "%d of %d" % [chests, Profile.CHEST_SLOTS], open_n)
	_set_tile(_offer_tile, UIKit.time_left(Profile.week_seconds_left(t)).get_slice(" ", 0) + " left", 0)
	var pass_n := pass_ready_count(t)
	var points: int = Profile.data["pass_points"]
	var step := mini(points / Profile.PASS_STEP, Profile.PASS_FREE.size())
	var full := step == Profile.PASS_FREE.size()
	_pass_bar["left"].text = UIKit.time_left(Profile.season_seconds_left(t))
	_pass_bar["bar"].value = Profile.PASS_STEP if full else points % Profile.PASS_STEP
	_pass_bar["text"].text = "Complete" if full else "Step %d  ·  %d/%d" % [step + 1, points % Profile.PASS_STEP, Profile.PASS_STEP]
	UIKit.set_badge(_pass_bar["dot"], pass_n)
	if not _goal_bar.is_empty():
		_goal_bar["bar"].value = done_n
		_goal_bar["text"].text = "%d / %d tasks" % [done_n, tasks.size()]
	var mail: int = friends.get("requests", []).size() + (1 if friends.has("invite") else 0)
	var gifts: int = friends.get("gifts", []).size()
	UIKit.set_badge(_mail_dot, mail)
	for e in [["friends", mail + gifts], ["events", (1 if ds["ready"] else 0) + ready_n + (1 if lucky else 0) + pass_n], ["shop", open_n]]:
		UIKit.set_badge(_nav[e[0]].get_node("Dot"), e[1])


func pass_ready_count(t: float) -> int:
	var n := 0
	for i in Profile.PASS_FREE.size():
		n += (1 if Profile.pass_ready(i, false, t) else 0) + (1 if Profile.pass_ready(i, true, t) else 0)
	return n


# ---------------------------------------------------------------- arena cards

const CREST_ROOM := 40.0  # space above the cards for their crests
const ARENA_COLORS: Array[Color] = [Color("#12703a"), Color("#a81c26"), Color("#174fae"), Color("#a8620f"), Color("#6a22a0")]


func _arena_card(i: int) -> Control:
	var a: Dictionary = Profile.ARENAS[i]
	var open: bool = Profile.arena_unlocked(i)
	var k := _card_size.x / 238.0  # text and icons grow with the card
	var color := ARENA_COLORS[i]
	var card := UIKit.framed_card(_card_size, color.darkened(0.15), false)
	var top := UIKit.emblem(i, _card_size.x * (0.98 if UIKit.wide else 0.86))  # stands out over the card's edge
	top.size = top.custom_minimum_size
	top.position = Vector2((_card_size.x - top.size.x) / 2, -CREST_ROOM * 0.55)
	card.add_child(top)
	if not open:
		(top.get_child(0) as Control).modulate = Color(0.45, 0.42, 0.42)
		var lock := UIKit.icon("lock", 60 * k)
		lock.size = lock.custom_minimum_size
		lock.position = Vector2((_card_size.x - lock.size.x) / 2, top.size.y * 0.16)
		card.add_child(lock)

	var v := VBoxContainer.new()
	v.position = Vector2(15 * k, top.position.y + top.size.y + 2 * k)
	v.size = Vector2(_card_size.x - 30 * k, _card_size.y - v.position.y - 13 * k)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", int(4 * k))
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)
	v.add_child(_card_strip("Winner's rewards", int(14 * k), color.lightened(0.15)))
	var well := UIKit.box(Color(0, 0, 0, 0.35), int(8 * k), Color(1, 1, 1, 0.12), 1, Vector4(4 * k, 2 * k, 4 * k, 2 * k))
	var prizes_box := PanelContainer.new()
	prizes_box.add_theme_stylebox_override("panel", well)
	prizes_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(prizes_box)
	var prizes := HBoxContainer.new()
	prizes.add_theme_constant_override("separation", 0)
	prizes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prizes_box.add_child(prizes)
	for e in [["coins", UIKit.format_coins(Profile.prize(i, 1))], ["chest_%d" % Profile.ARENA_CHEST[i], "Chest"],
			["crown", "+%d" % Profile.PASS_WIN], ["xp", "+%d" % Profile.XP_BY_RANK[1]]]:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", int(-3 * k))
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		prizes.add_child(col)
		var ic := UIKit.icon(e[0], 32 * k)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		col.add_child(ic)
		col.add_child(UIKit.centred(UIKit.label(e[1], int(12 * k), UIKit.CREAM, 4)))
	var fee_box := PanelContainer.new()
	fee_box.add_theme_stylebox_override("panel", well)
	fee_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(fee_box)
	var fee := _row(fee_box, int(5 * k))
	fee.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fee.add_child(UIKit.label("Entry fee: %s" % UIKit.format_coins(a["fee"]), int(15 * k), UIKit.CREAM, 5))
	fee.add_child(UIKit.icon("coin", 21 * k))
	var rules := _card_strip("%d players · %d lives" % [Profile.ARENA_SEATS, GameRules.START_LIVES], int(14 * k), Color(0, 0, 0, 0.0))
	v.add_child(rules)
	var info := UIKit.round_button("", 26 * k, "wood", "i")
	info.add_theme_font_size_override("font_size", int(15 * k))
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


## The whole game, for the Rules page and the menu in a match: [title, text].
static func rules() -> Array:
	var n := GameRules.PAWNS_PER_PLAYER
	return [
		["Goal", "Bring all %d of your pawns to the centre square before the others." % n],
		["Throw the shells", "You throw %d shells. Count the shells that are up: 1 to %d. If all are down it is Ashta: %d points." % [GameRules.COWRIES, GameRules.COWRIES, GameRules.ASHTA]],
		["Extra throw", "You throw again after %d (all up) or %d (all down), after you cut a pawn, and when a pawn gets home. But %d times all up or all down in a row cancels your turn." % [GameRules.COWRIES, GameRules.ASHTA, GameRules.MAX_BONUS_STREAK]],
		["Enter the board", "All pawns wait outside. Your first pawn needs a 1 to enter. After that, every pawn enters with a 1 or a 5. It comes onto your start square."],
		["Cut a pawn", "Land on another player's pawn to cut it. It goes outside again and needs a 1 or a 5 to come back."],
		["Safe squares", "Pawns on a square with an X cannot be cut."],
		["Hold a square", "Two of your pawns on the same square hold it. Nobody can cut them or land there, but others can pass. A gold ring shows it."],
		["Open the inside", "Your pawns stop on the last square before your start until you cut a pawn. One cut opens the inside for all your pawns, for the whole match. If nobody can move any more, it opens for all."],
		["The way home", "Go once around the outside. Cross onto the X square, go around the middle ring, then around the small ring and into the centre. You need the exact number to reach the centre."],
		["Time and lives", "You have %d seconds for each turn. Miss it and you lose one of your %d lives. Without lives you are out." % [roundi(GameRules.TURN_SECONDS), GameRules.START_LIVES]],
		["Arena prize", "In an arena the winner takes the prize pot. If no player joins, you pay nothing."],
	]


static func add_rules(v: Control) -> void:
	for r: Array in rules():
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UIKit.row_box(false, Vector4(28, 12, 28, 16)))
		p.mouse_filter = Control.MOUSE_FILTER_PASS
		v.add_child(p)
		var c := VBoxContainer.new()
		c.add_theme_constant_override("separation", 0)
		p.add_child(c)
		c.add_child(UIKit.label(r[0], 26, UIKit.GOLD, 4))
		var l := UIKit.label(r[1], 22, UIKit.CREAM, 3)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		c.add_child(l)


func open_rules() -> void:
	add_rules(open_dialog("How to play", 684))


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
	if _coins_pill == null:
		return
	for ch in _top_avatar.get_children():
		ch.queue_free()
	_top_avatar.add_child(Drawn.portrait(Profile.data["avatar"], Profile.data["frame"], 90))
	var star := UIKit.level_badge(Profile.data["level"], 40)
	star.position = Vector2(58, 48)
	_top_avatar.add_child(star)
	_set_pill_value(_coins_pill, UIKit.format_coins(Profile.data["coins"]))
	_set_pill_value(_gems_pill, UIKit.format_coins(Profile.data["gems"]))
	_update_reward_tiles()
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


## A small window over the page, with a title and a close button; returns its column.
func open_popup(title: String, width := 640.0) -> VBoxContainer:
	close_dialog()
	var page := ColorRect.new()
	page.color = Color(0.05, 0.01, 0.01, 0.75)
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(page)
	_dialog = page
	var p := UIKit.panel(Vector4(34, 26, 34, 40))
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.custom_minimum_size.x = UIKit.fit(width)
	UIKit.fit_holder(page).add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	v.add_child(UIKit.title_plaque(title, 380, 34))
	var over := Control.new()  # a container child, so the button can sit on the corner
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(over)
	var x := UIKit.round_button("", 68, "red", "×")
	x.tooltip_text = "Close"
	x.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	x.position = Vector2(-26, -36)
	x.size = Vector2(68, 68)
	x.pressed.connect(close_dialog)
	over.add_child(x)
	x.grab_focus()
	page.ready.connect(func() -> void: UIKit.pop_in(p, 0.2))
	return v


## Shows rewards that have just been paid: the chest or present opens, one card after the other.
func show_rewards(rewards: Array, chest := -1, title := "You got", note := "") -> void:
	close_dialog()
	var full: Array = rewards.filter(func(x: Dictionary) -> bool: return UIKit.reward_look(x)[1] != "0")
	if full.is_empty():
		return
	var show := RewardShow.new(full, chest, title, note)
	var behind := get_children().filter(func(c: Node) -> bool: return c is CanvasItem and c.visible and c != _overlay and c != status_label)
	for c: CanvasItem in behind:  # covered completely: phones need not draw it
		c.hide()
	show.tree_exiting.connect(func() -> void:
		if is_queued_for_deletion() or not is_inside_tree():
			return
		for c: CanvasItem in behind:
			if is_instance_valid(c):
				c.show()
		_refresh.call_deferred())
	_overlay.add_child(show)
	_dialog = show
	await show.closed
	_dialog = null


## {coins, gems, item} from the server as a list of single rewards.
func split_rewards(res: Dictionary) -> Array:
	var out := []
	for k in ["coins", "gems"]:
		if res.get(k, 0) > 0:
			out.append({k: res[k]})
	if res.get("item", "") != "":
		out.append({"item": res["item"]})
	return out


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


## The daily streak: seven flames, what each day gives, and today's reward.
func open_daily() -> void:
	close_dialog()
	var t: float = Profile.now()
	var st: Dictionary = Profile.daily_status(t)
	var today: int = st["day"]
	var streak: int = Profile.data["daily_streak"] if not st["ready"] else (Profile.data["daily_streak"] + 1 if Profile.data["daily_day"] == Profile.day_of(t) - 1 else 1)
	var page := ColorRect.new()
	page.color = Color(0.05, 0.01, 0.01, 0.88)
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(page)
	_dialog = page
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 18 if UIKit.wide else 34)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.fit_holder(page).add_child(v)
	v.add_child(UIKit.plaque("Daily Streak", Vector2(560, 116), 46, true))
	var cal := PanelContainer.new()  # a calendar page with the number of days
	cal.add_theme_stylebox_override("panel", UIKit.box(Color("#fff3d6"), 26, UIKit.FRAME, 6, Vector4(10, 0, 10, 8)))
	cal.custom_minimum_size = Vector2(220, 180 if UIKit.wide else 220)
	cal.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(cal)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", -6)
	cal.add_child(cv)
	var head := UIKit.centred(UIKit.label("DAYS IN A ROW", 20, UIKit.CREAM, 0))
	head.add_theme_font_override("font", UIKit.font(800))
	head.add_theme_stylebox_override("normal", UIKit.box(UIKit.RUBY, 16, UIKit.RUBY, 0, Vector4(4, 6, 4, 6)))
	cv.add_child(head)
	var n := UIKit.centred(UIKit.label("x%d" % streak, 92, UIKit.RUBY, 0))
	n.add_theme_font_override("font", UIKit.font(800))
	n.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cv.add_child(n)
	var row := _row(v, 4)
	for i in Profile.DAILY_COINS.size():
		var c := VBoxContainer.new()
		c.custom_minimum_size.x = 94
		c.add_theme_constant_override("separation", 0)
		row.add_child(c)
		var lit: bool = i < today or i == today and not st["ready"]
		var f := Drawn.flame(lit or i == today, 80 if lit or i == today else 66)
		f.size_flags_vertical = Control.SIZE_SHRINK_END
		var fh := CenterContainer.new()
		fh.custom_minimum_size.y = 84
		fh.add_child(f)
		c.add_child(fh)
		if i == today and st["ready"]:
			f.pivot_offset = Vector2(40, 76)
			var tw := f.create_tween().set_loops()
			tw.tween_property(f, "scale", Vector2.ONE * 1.18, 0.45).set_trans(Tween.TRANS_SINE)
			tw.tween_property(f, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_SINE)
		c.add_child(UIKit.centred(UIKit.label("Day %d" % (i + 1), 22, UIKit.GOLD if i == today else UIKit.CREAM, 5)))
		c.add_child(UIKit.reward_card({"coins": Profile.DAILY_COINS[i]}, Vector2(90, 96)))
		var extra := Control.new()
		extra.custom_minimum_size.y = 96
		extra.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if Profile.DAILY_GEMS[i] > 0:
			extra = UIKit.reward_card({"gems": Profile.DAILY_GEMS[i]}, Vector2(90, 96))
		c.add_child(extra)
		if i < today or lit:
			c.modulate = Color(0.75, 0.75, 0.75)
	var go := UIKit.title("Tap to collect" if st["ready"] else "Come back tomorrow for day %d" % ((today + 1) % 7 + 1), 38 if st["ready"] else 30)
	v.add_child(go)
	if st["ready"]:
		var blink := go.create_tween().set_loops()
		blink.tween_property(go, "modulate:a", 0.45, 0.7)
		blink.tween_property(go, "modulate:a", 1.0, 0.7)
	page.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and not e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			close_dialog()
			if st["ready"]:
				claim_daily())
	page.ready.connect(func() -> void: UIKit.pop_in(v, 0.25))


func claim_daily() -> void:
	var res := await act("daily")
	if res.get("got", 0) > 0:
		await show_rewards([{"coins": res["got"]}, {"gems": res.get("gems", 0)}], -1, "Daily reward")


func open_tasks() -> void:
	var v := open_popup("Daily Tasks", 684)
	_note(v, "Games in every mode count. Each task also gives %d pass points. New tasks at midnight." % Profile.PASS_TASK)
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
				coin_burst(self, got))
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
	close_dialog()
	if Profile.gift_seconds_left(Profile.now()) > 0 and not Profile.rescue_available(Profile.now()):
		toast("Next free coins in %s" % UIKit.time_left(Profile.gift_seconds_left(Profile.now())))
		return
	var res := await act("gift")
	var got: int = res.get("got", 0)
	if got > 0:
		coin_burst(self, got)
		if res.has("rescue"):
			toast("Out of coins? Here are %d to keep playing." % got)
	elif not res.has("error"):
		toast("Next free coins in %s" % UIKit.time_left(Profile.gift_seconds_left(Profile.now())))


## Free coins every few hours, and the rewards for watching a video.
func open_free_rewards() -> void:
	var v := open_popup("Free Rewards")
	v.add_child(UIKit.title("Free coins", 30))
	var left: int = Profile.gift_seconds_left(Profile.now())
	var ready: bool = left == 0 or Profile.rescue_available(Profile.now())
	var b := UIKit.pill_button("Collect" if ready else UIKit.time_left(left), "green", "" if ready else "clock", Vector2(210, 84), 30)
	b.disabled = not ready
	b.pressed.connect(_on_gift)
	v.add_child(_offer_row("", {"coins": Profile.GIFT_COINS}, b, ready))
	if not ready:
		b.create_tween().set_loops().tween_callback(func() -> void:
			var sec: int = Profile.gift_seconds_left(Profile.now())
			(b.find_child("Text", true, false) as Label).text = UIKit.time_left(sec)
			if sec == 0:
				open_free_rewards()).set_delay(1.0)
	v.add_child(UIKit.title("Watch and earn", 30))
	var i := 0
	for reward: Dictionary in AD_REWARDS:
		i += 1
		var ad := UIKit.pill_button("Video", "orange", "", Vector2(210, 84), 30)
		ad.modulate = Color(0.75, 0.75, 0.75)
		ad.pressed.connect(watch_ad)
		v.add_child(_offer_row(str(i), reward, ad, false))
	_note(v, "Videos open with the Google Play release.")


const AD_REWARDS: Array[Dictionary] = [{"coins": 200}, {"coins": 300}, {"gems": 5}, {"chest": 0}]

## shortcut: there is no ads service yet, so nothing is shown and nothing is given. When AdMob is
## connected, show a rewarded video here and let the server pay after Google confirms it.
func watch_ad() -> void:
	toast("Video rewards open when the game is on Google Play.")


func _offer_row(number: String, reward: Dictionary, button: Button, lit: bool) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.box(Color("#1f6b2c") if lit else Color("#4a1018"), 18, UIKit.GOOD if lit else UIKit.EDGE, 3, Vector4(16, 6, 12, 8)))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	p.add_child(h)
	if number == "":
		h.add_child(UIKit.icon("clock", 44))
	else:
		var n := UIKit.centred(UIKit.label(number, 28, UIKit.CREAM, 4))
		n.custom_minimum_size.x = 44
		n.add_theme_stylebox_override("normal", UIKit.box(Color(0, 0, 0, 0.45), 10, UIKit.EDGE, 1, Vector4(4, 0, 4, 0)))
		n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(n)
	var look := UIKit.reward_look(reward)
	var pic := UIKit.icon("coin", 72)
	pic.texture = look[0]
	h.add_child(pic)
	var l := UIKit.label(look[1], 30, UIKit.CREAM, 5)
	l.add_theme_font_override("font", UIKit.font(800))
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	h.add_child(button)
	return p


func _on_lucky() -> void:
	var t: float = Profile.now()
	if Profile.lucky_again_ready(t):
		open_lucky_again()
		return
	if not Profile.lucky_ready(t):
		toast("You've had today's Lucky Throw. Come back tomorrow!")
		return
	throw_lucky("lucky")


func throw_lucky(op: String) -> void:
	close_dialog()
	var res := await act(op)
	if res.has("ups"):
		main.start_lucky_throw(res)


## After a miss: give up for today, or throw once more.
func open_lucky_again() -> void:
	var v := open_popup("No luck this time!", 660)
	var pic := UIKit.icon("shell", 130)
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(pic)
	_note(v, "Two shells up wins nothing. Do you want another try?", UIKit.CREAM)
	var ad := UIKit.pill_button("Try again for a video", "orange", "", Vector2(520, 84), 28)
	ad.modulate = Color(0.75, 0.75, 0.75)
	ad.pressed.connect(watch_ad)
	v.add_child(ad)
	var r := _row(v, 16)
	var no := UIKit.pill_button("Give up", "red", "", Vector2(252, 100), 32)
	no.pressed.connect(close_dialog)
	r.add_child(no)
	var again := UIKit.pill_button("Try again\n%d gems" % Profile.LUCKY_AGAIN_GEMS, "green", "gem", Vector2(252, 100), 26)
	again.pressed.connect(func() -> void:
		if Profile.data["gems"] < Profile.LUCKY_AGAIN_GEMS:
			toast("You need %d gems. Find gems in chests, the pass and the daily streak." % Profile.LUCKY_AGAIN_GEMS, true)
		else:
			throw_lucky("lucky_again"))
	r.add_child(again)


# ================================================================ chests, offers, rating, invitations

func open_chests() -> void:
	var v := open_popup("My Chests", 684)
	_note(v, "Win a chest in every arena match against a real player. You can keep %d." % Profile.CHEST_SLOTS, UIKit.CREAM)
	v.add_child(chest_slots())
	var info := UIKit.pill_button("What is inside?", "maroon", "", Vector2(330, 84), 27)
	info.pressed.connect(open_chest_odds)
	v.add_child(info)


## What every chest can hold, with its chances.
func open_chest_odds() -> void:
	var v := open_popup("Inside the chests", 684)
	for i in Profile.CHESTS.size():
		var c: Dictionary = Profile.CHESTS[i]
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UIKit.row_box(false, Vector4(18, 8, 18, 12)))
		v.add_child(p)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 16)
		p.add_child(h)
		h.add_child(UIKit.icon("chest_%d" % i, 96))
		h.add_child(UIKit.label("%s · opens in %d h\n%s to %s coins, %d to %d gems\n%d%% chance of an item" % [c["name"], c["hours"],
			UIKit.format_coins(c["coins"][0]), UIKit.format_coins(c["coins"][1]), c["gems"][0], c["gems"][1], roundi(c["item"] * 100)], 22, UIKit.CREAM, 4))
	_note(v, "Chests are won, never sold.")


## The four places for chests, with their countdowns.
func chest_slots() -> Control:
	var cards: Array[Control] = []
	for i in Profile.CHEST_SLOTS:
		var full: bool = i < Profile.data["chests"].size()
		var type: int = int(Profile.data["chests"][i]["type"]) if full else 0
		var p := UIKit.framed_card(Vector2(148, 250), CHEST_COLORS[type] if full else Color("#24120c"), false)
		cards.append(p)
		if not full:
			p.modulate = Color(1, 1, 1, 0.6)
		var v := VBoxContainer.new()
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(v)
		var pic := UIKit.icon("chest_%d" % type, 128)
		pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(pic)
		if not full:
			pic.modulate = Color(0, 0, 0, 0.5)
			v.add_child(UIKit.centred(UIKit.label("Empty", 22, UIKit.MUTED, 3)))
			continue
		if Profile.chest_seconds_left(i, Profile.now()) == 0:
			var rays := Drawn.rays(190)
			rays.position = Vector2(-21, -15)
			p.get_node("Inner").add_child(rays)
		var time := UIKit.centred(UIKit.label("", 22, UIKit.GOLD, 5))
		v.add_child(time)
		var b := UIKit.pill_button("Open", "green", "", Vector2(130, 64), 24)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(_open_chest.bind(i))
		v.add_child(b)
		var tick := func() -> void:
			if i >= Profile.data["chests"].size():
				return
			var left: int = Profile.chest_seconds_left(i, Profile.now())
			time.text = "Ready!" if left == 0 else UIKit.time_left(left)
			(b.find_child("Text", true, false) as Label).text = "Open" if left == 0 else "%d gems" % Profile.chest_skip_gems(left)
		tick.call()
		p.ready.connect(func() -> void: p.create_tween().set_loops().tween_callback(tick).set_delay(1.0))
	return UIKit.card_rows(cards, 4, 8)


func _open_chest(i: int) -> void:
	var left: int = Profile.chest_seconds_left(i, Profile.now())
	var gems: int = Profile.chest_skip_gems(left)
	if left == 0:
		_take_chest("chest_open", i)
	elif Profile.data["gems"] < gems:
		toast("You need %d gems to open it now. Or wait %s." % [gems, UIKit.time_left(left)], true)
	else:
		var v := open_popup("Open it now?", 600)
		_note(v, "The chest opens by itself in %s. Open it now for %d gems? You have %d." % [UIKit.time_left(left), gems, Profile.data["gems"]], UIKit.CREAM)
		var r := _row(v, 16)
		var no := UIKit.pill_button("Wait", "maroon", "", Vector2(230, 84), 30)
		no.pressed.connect(close_dialog)
		r.add_child(no)
		var yes := UIKit.pill_button("%d gems" % gems, "green", "gem", Vector2(250, 84), 28)
		yes.pressed.connect(_take_chest.bind("chest_skip", i))
		r.add_child(yes)


func _take_chest(op: String, i: int) -> void:
	close_dialog()
	var before: int = Profile.data["gems"]
	var res := await act(op, i)
	if res.has("type"):
		show_rewards(split_rewards(res), res["type"], "You got", gems_paid_note(before, Profile.data["gems"], res["gems"]))


## A chest can hold gems itself, so the balance falls by less than the price: say both numbers.
static func gems_paid_note(before: int, after: int, found: int) -> String:
	var paid := before + found - after
	if paid <= 0:
		return ""
	return "You paid %d gems" % paid + (" and found %d inside." % found if found > 0 else ".")


## This week's special offer.
func open_offer() -> void:
	var o: Dictionary = Profile.offer(Profile.now())
	var v := open_popup(o["name"], 684)
	v.add_child(offer_body(o))


func offer_body(o: Dictionary) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	var r := _row(v, 10)
	for i in o["rewards"].size():
		if i > 0:
			r.add_child(UIKit.title("+", 44))
		r.add_child(UIKit.reward_card(o["rewards"][i], Vector2(164, 186)))
	var b := UIKit.pill_button("₹%d" % o["inr"], "green", "", Vector2(300, 100), 42)
	b.pressed.connect(_buy_with_money)
	v.add_child(b)
	_note(v, "Ends in %s" % UIKit.time_left(Profile.week_seconds_left(Profile.now())), UIKit.GOLD)
	return v


## The game's page in the store; empty until it is published there.
const STORE_URL := ""

## Asks every player the same way: Google Play forbids sending only happy players to the store.
func open_rate() -> void:
	var v := open_popup("Rate the game", 620)
	var stars := _row(v, 6)
	for i in 5:
		stars.add_child(UIKit.icon("star", 84))
	_note(v, "Do you like Ashta Chamma? Tell others what you think. Thank you for your support!", UIKit.CREAM)
	var r := _row(v, 16)
	var later := UIKit.pill_button("Later", "maroon", "", Vector2(230, 84), 30)
	later.pressed.connect(close_dialog)
	r.add_child(later)
	var go := UIKit.pill_button("Rate", "green", "star", Vector2(250, 84), 32)
	go.pressed.connect(func() -> void:
		close_dialog()
		if STORE_URL == "":
			toast("Rating opens when the game is on Google Play.")
		else:
			Profile.set_setting("rated", true)
			OS.shell_open(STORE_URL))
	r.add_child(go)


## Your player ID and an invitation to send.
func open_invite() -> void:
	var v := open_popup("Invite friends", 660)
	_row(v, 8).add_child(UIKit.icon("people", 120))
	_note(v, "A new friend who enters your ID gets %d coins and %d gems. You get the same after their first match in an arena." % [Profile.REFER_COINS, Profile.REFER_GEMS], UIKit.CREAM)
	var code: String = Profile.code()
	if code == "":
		_note(v, "Your ID appears here after the first contact with the game server.", UIKit.GOLD)
		return
	v.add_child(UIKit.centred(UIKit.label("Your ID", 24, UIKit.MUTED, 4)))
	v.add_child(UIKit.plaque(code, Vector2(440, 96), 44))
	var text := "Play Ashta Chamma with me! Install the game, open Friends > Inbox and enter my ID: %s" % code
	var r := _row(v, 14)
	var copy := UIKit.pill_button("Copy", "maroon", "", Vector2(220, 84), 30)
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(text)
		toast("Copied. Paste it in any chat."))
	r.add_child(copy)
	var send := UIKit.pill_button("WhatsApp", "green", "", Vector2(260, 84), 30)
	send.pressed.connect(func() -> void: OS.shell_open("https://wa.me/?text=" + text.uri_encode()))
	r.add_child(send)


func open_inbox() -> void:
	_tab["friends"] = "inbox"
	show_page("friends")


## Asks the server for friends, requests, gifts and invitations.
func load_friends() -> void:
	var res: Dictionary = await Net.account("friends")
	if res.has("friends"):
		friends = res
	elif friends.is_empty() or friends.has("error"):
		friends = {"error": "Friends open after the next update of the game server." if res.get("error", "") == "Please update the game" else res.get("error", "")}
	_refresh()


## When the game opens: today's streak first, then this week's offer (once a day).
func welcome() -> void:
	await get_tree().create_timer(0.8).timeout
	var free := func() -> bool: return visible and _page == "home" and _dialog == null and _state == null and _busy == null and not main.lobby_panel.visible
	if free.call() and Profile.daily_status(Profile.now())["ready"]:
		open_daily()
	elif free.call() and Profile.data["games"] > 2 and Profile.setting("offer_day") != Profile.day_of(Profile.now()):
		Profile.set_setting("offer_day", Profile.day_of(Profile.now()))
		open_offer()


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
	var rate := UIKit.pill_button("Rate", "orange", "star", Vector2(190, 64), 26)
	rate.pressed.connect(open_rate)
	_setting_row(v, "Rate the game").add_child(rate)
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
	open_shop_at("Coins")


## Opens the shop's first tab at one of its sections.
func open_shop_at(section: String) -> void:
	_tab["shop"] = "coin"
	show_page("shop")
	await get_tree().process_frame
	await get_tree().process_frame
	var head := _pages["shop"].find_child("Section " + section, true, false) as Control
	if head:
		var scroll := head.get_parent().get_parent() as ScrollContainer
		scroll.scroll_vertical = int(head.position.y)


func _shop_section(body: Control, text: String) -> void:
	var l := _section_label(text)
	l.name = "Section " + text
	body.add_child(l)


func _fill_store(body: Control) -> void:
	_shop_section(body, "Special offer")
	var o: Dictionary = Profile.offer(Profile.now())
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.sb_tex("row_purple", 28, Vector4(20, 18, 20, 18)))
	p.custom_minimum_size.x = 684
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(p)
	var pv := VBoxContainer.new()
	p.add_child(pv)
	pv.add_child(UIKit.title(o["name"], 40))
	pv.add_child(offer_body(o))
	_shop_section(body, "Season Pass")
	var ps := PanelContainer.new()
	ps.add_theme_stylebox_override("panel", UIKit.row_box(true, Vector4(22, 10, 18, 14)))
	ps.custom_minimum_size.x = 684
	ps.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(ps)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	ps.add_child(h)
	h.add_child(UIKit.icon("crown", 84))
	var pt := UIKit.label("15 steps of rewards\nEnds in %s" % UIKit.time_left(Profile.season_seconds_left(Profile.now())), 25, UIKit.CREAM, 5)
	pt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(pt)
	var look := UIKit.pill_button("See", "green", "", Vector2(200, 84), 30)
	look.pressed.connect(show_page.bind("pass"))
	h.add_child(look)
	_shop_section(body, "Free")
	var left: int = Profile.gift_seconds_left(Profile.now())
	var gb := UIKit.pill_button("Collect" if left == 0 else UIKit.time_left(left), "green", "" if left == 0 else "clock", Vector2(210, 84), 28)
	gb.disabled = left > 0
	gb.pressed.connect(_on_gift)
	var free := _offer_row("", {"coins": Profile.GIFT_COINS}, gb, left == 0)
	free.custom_minimum_size.x = 684
	free.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(free)
	_shop_section(body, "Chests")
	body.add_child(chest_slots())
	_note(body, "You win chests in the arenas.")
	_shop_section(body, "Gems")
	var gems := _grid(body, 3, 12)
	for i in Profile.GEM_PACKS.size():
		gems.add_child(_money_card(UIKit.tex("icon_gem"), Profile.GEM_PACKS[i]["gems"], Profile.GEM_PACKS[i]["inr"], 74 + i * 22))
	_shop_section(body, "Coins")
	var g := _grid(body, 3, 12)
	for i in Profile.COIN_PACKS.size():
		g.add_child(_money_card(load("res://art/ui/coins_%d.png" % (i + 1)), Profile.COIN_PACKS[i]["coins"], Profile.COIN_PACKS[i]["inr"], 124, i == Profile.COIN_PACKS.size() - 1))
	_note(body, "You can always play with free coins.")


func _money_card(pic_tex: Texture2D, amount: int, inr: int, pic_size: float, best := false) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.row_box(best, Vector4(8, 14, 8, 18)))
	p.custom_minimum_size = Vector2(220, 268)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	p.add_child(v)
	var holder := CenterContainer.new()
	holder.custom_minimum_size.y = 128
	v.add_child(holder)
	var pic := UIKit.icon("coin", pic_size)
	pic.texture = pic_tex
	holder.add_child(pic)
	v.add_child(UIKit.title(UIKit.format_coins(amount), 32))
	var b := UIKit.pill_button("₹%s" % UIKit.format_coins(inr), "green", "", Vector2(180, 64), 28)
	b.pressed.connect(_buy_with_money)
	v.add_child(b)
	if best:
		var over := Control.new()  # a container child, so the tag can sit where it likes
		over.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(over)
		var l := UIKit.tag("Best value", UIKit.GOLD)
		l.position = Vector2(44, -28)
		over.add_child(l)
	return p


## shortcut: no payment service is connected, so this takes no money and gives nothing. When the game
## is on Google Play, start its billing here and grant the coins or item only after Google confirms.
func _buy_with_money() -> void:
	toast("Buying opens when the game is on Google Play. Nothing was charged.")


const KINDS := [["pawn", "Pawns"], ["cowrie", "Cowries"], ["cloth", "Maps"]]
var _tab := {"shop": "coin", "collection": "pawn", "friends": "challenge", "leaders": "world", "profile": "info"}  # the open tab of each page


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
	for e: Array in ([["coin", "Store"]] if shop else []) + KINDS:
		var b := Button.new()
		b.name = e[0]
		b.text = e[1]
		b.icon = {"coin": UIKit.tex("icon_bag"), "pawn": ItemLooks.icon("pawn_royal"), "cowrie": ItemLooks.icon("cowrie_ivory"),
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
	var jump := HBoxContainer.new()  # short cuts at the bottom of the store
	jump.alignment = BoxContainer.ALIGNMENT_CENTER
	jump.add_theme_constant_override("separation", 10)
	jump.visible = false
	scroll.get_parent().add_child(jump)
	for e in [["Chests", "chest_2"], ["Gems", "gem"], ["Coins", "coins"]]:
		var j := UIKit.pill_button(e[0], "orange", e[1], Vector2(214, 64), 25)
		j.pressed.connect(open_shop_at.bind(e[0]))
		jump.add_child(j)
	var fill := func() -> void:
		if not page.visible:
			return
		var kind: String = _tab[mode]
		jump.visible = kind == "coin"
		for b: Button in tabs.get_children():
			for st in ["normal", "hover", "pressed", "focus"]:
				b.add_theme_stylebox_override(st, UIKit.row_box(b.name == kind, Vector4(10, 8, 10, 10)))
		_clear(body)
		if kind == "coin":
			_fill_store(body)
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


func _put(parent: Control, c: Control, at: Vector2) -> void:
	c.position = at
	c.size = c.custom_minimum_size
	parent.add_child(c)


## Another player as one line: place or nothing, portrait, flag and name, title, then `extra` on the right.
## c: a player card from the server (see accounts.gd). color: the row's background, or none for the usual one.
func player_row(c: Dictionary, place := 0, extra: Array[Control] = [], color := Color(0, 0, 0, 0)) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.row_box(false, Vector4(14, 4, 18, 8)) if color.a == 0 else UIKit.box(color, 24, UIKit.FRAME, 4, Vector4(14, 4, 18, 8)))
	p.custom_minimum_size = Vector2(684 if UIKit.wide else 0, 100)
	if UIKit.wide:
		p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	p.add_child(h)
	if place > 0:
		var rank: Control
		if place <= 3:
			rank = UIKit.icon(["medal_gold", "medal_silver", "medal_bronze"][place - 1], 68)
		else:
			rank = UIKit.centred(UIKit.label(str(place) if place < 100000 else "99999+", 28 if place < 1000 else 20, UIKit.CREAM, 5))
			rank.add_theme_stylebox_override("normal", UIKit.box(Color(0, 0, 0, 0.4), 12, UIKit.EDGE, 1, Vector4(4, 4, 4, 4)))
			rank.custom_minimum_size.x = 68
		rank.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(rank)
	var face := Drawn.portrait(c["avatar"], c.get("frame", 0), 88)
	var star := UIKit.level_badge(c["level"], 38)
	star.position = Vector2(58, -2)
	face.add_child(star)
	h.add_child(face)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", -4)
	h.add_child(v)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	v.add_child(line)
	line.add_child(Drawn.flag(c.get("country", ""), 24))
	var n := UIKit.label(c["name"], 27, UIKit.CREAM, 5)
	n.add_theme_font_override("font", UIKit.font(800))
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_child(n)
	v.add_child(UIKit.label(Profile.title_of(c["level"]) + ("  ·  Online" if c.get("online", false) else ""), 20, UIKit.GOOD if c.get("online", false) else UIKit.GOLD, 4))
	for e in extra:
		e.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(e)
	return p


func error_note(parent: Control, text: String, again: Callable) -> void:
	_note(parent, text if text != "" else "Loading was stopped.", UIKit.CREAM)
	var b := UIKit.pill_button("Try again", "green", "", Vector2(260, 84), 28)
	b.pressed.connect(again)
	parent.add_child(b)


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


## The portraits are a tab of the profile.
func open_avatars() -> void:
	_tab["profile"] = "avatars"
	show_page("profile")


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
	"no_players": {"icon": "search", "title": "No players available", "big": "",
		"text": "Nobody else is looking for a match right now.\nYou paid nothing. Please try again."},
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
