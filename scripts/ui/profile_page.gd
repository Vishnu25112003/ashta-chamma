class_name ProfilePage
extends Control
## Your profile: name, ID, title and level on top; below, records and items, portraits, or frames.

const TABS := [["info", "Info"], ["avatars", "Avatars"], ["frames", "Frames"]]

var home: HomeUI
var _tabs: VBoxContainer
var _body: VBoxContainer
var _face: Control
var _flag: Button
var _id: Label
var _title: Label
var _xp: TextureProgressBar
var _xp_text: Label
var _star: Control


func _init(p_home: HomeUI) -> void:
	home = p_home
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_body = home._column(self, "Profile")
	var col := _body.get_parent().get_parent()
	var head := PanelContainer.new()
	head.add_theme_stylebox_override("panel", UIKit.row_box(false, Vector4(20, 14, 24, 20)))
	head.custom_minimum_size.x = 684
	head.size_flags_horizontal = SIZE_SHRINK_CENTER
	col.add_child(head)
	col.move_child(head, 1)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	head.add_child(h)
	_face = Control.new()
	_face.custom_minimum_size = Vector2.ONE * _side()
	h.add_child(_face)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 4)
	h.add_child(v)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	v.add_child(line)
	_flag = Button.new()
	_flag.flat = true
	_flag.custom_minimum_size = Vector2(64, 60)
	_flag.tooltip_text = "Choose your country"
	_flag.pressed.connect(open_countries)
	line.add_child(_flag)
	var edit := home.name_edit  # `main` reads it, so it moves here instead of being made anew
	edit.alignment = HORIZONTAL_ALIGNMENT_LEFT
	edit.custom_minimum_size = Vector2(0, 60)
	edit.size_flags_horizontal = SIZE_EXPAND_FILL
	edit.add_theme_font_size_override("font_size", 28)
	line.add_child(edit)
	var pen := Button.new()
	pen.flat = true
	pen.tooltip_text = "Change name"
	pen.custom_minimum_size = Vector2(58, 58)
	pen.add_child(UIKit.icon("pencil", 58))
	pen.pressed.connect(func() -> void:
		edit.grab_focus()
		edit.caret_column = edit.text.length())
	line.add_child(pen)
	var ids := HBoxContainer.new()
	v.add_child(ids)
	_id = UIKit.label("", 22, UIKit.MUTED, 4)
	_id.size_flags_horizontal = SIZE_EXPAND_FILL
	ids.add_child(_id)
	_title = UIKit.label("", 24, UIKit.GOLD, 5)
	_title.add_theme_font_override("font", UIKit.font(800))
	ids.add_child(_title)
	var bar_row := HBoxContainer.new()
	bar_row.add_theme_constant_override("separation", 6)
	v.add_child(bar_row)
	_xp = UIKit.bar("bar_xp", 300, 32)
	_xp.size_flags_horizontal = SIZE_EXPAND_FILL
	_xp.size_flags_vertical = SIZE_SHRINK_CENTER
	bar_row.add_child(_xp)
	_xp_text = UIKit.centred(UIKit.label("", 20, UIKit.CREAM, 5))
	_xp_text.set_anchors_preset(PRESET_FULL_RECT)
	_xp.add_child(_xp_text)
	_star = Control.new()
	_star.custom_minimum_size = Vector2(66, 66)
	bar_row.add_child(_star)
	_tabs = VBoxContainer.new()
	_tabs.size_flags_horizontal = SIZE_SHRINK_CENTER
	col.add_child(_tabs)
	col.move_child(_tabs, 2)
	home._refreshers.append(refresh)


func _side() -> float:
	return 140.0 if UIKit.wide else 200.0


func refresh() -> void:
	if not is_visible_in_tree():
		return
	var d: Dictionary = Profile.data
	for c: Control in [_face, _star, _flag, _tabs, _body]:
		home._clear(c)
	_face.add_child(Drawn.portrait(d["avatar"], d["frame"], _side()))
	_star.add_child(UIKit.level_badge(d["level"], 66))
	var flag := Drawn.flag(d["country"], 38)
	flag.position = Vector2(4, 11)
	_flag.add_child(flag)
	_id.text = "ID: %s" % (Profile.code() if Profile.code() != "" else "-")
	_title.text = Profile.title_of(d["level"])
	_xp.max_value = Profile.xp_needed(d["level"])
	_xp.value = d["xp"]
	_xp_text.text = "%d / %d XP" % [d["xp"], Profile.xp_needed(d["level"])]
	var tab: String = home._tab["profile"]
	_tabs.add_child(UIKit.tabs(TABS, tab, func(id: String) -> void:
		home._tab["profile"] = id
		(_body.get_parent() as ScrollContainer).scroll_vertical = 0
		refresh()))
	call("_" + tab)
	home._let_scroll(_body)


func _info() -> void:
	var d: Dictionary = Profile.data
	_body.add_child(home._section_label("In use"))
	var strip := home._grid(_body, 3, 12)
	for e: Array in home.KINDS:  # tap one to change it in the collection
		var it: Dictionary = Profile.item(Profile.equipped(e[0]))
		var mine: int = Profile.ITEMS.filter(func(x: Dictionary) -> bool: return x["kind"] == e[0] and Profile.owns(x["id"])).size()
		var all: int = Profile.ITEMS.filter(func(x: Dictionary) -> bool: return x["kind"] == e[0]).size()
		var b := Button.new()
		b.custom_minimum_size = Vector2(214, 196)
		b.text = "%s\nYou have %d of %d" % [it["name"], mine, all]
		b.icon = ItemLooks.icon(it["id"])
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.add_theme_constant_override("icon_max_width", 104)
		b.add_theme_constant_override("line_spacing", -6)
		b.add_theme_font_size_override("font_size", 21)
		for st in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(st, UIKit.row_box(false, Vector4(10, 10, 10, 14)))
		b.pressed.connect(func() -> void:
			home._tab["collection"] = e[0]
			home.show_page("collection"))
		UIKit.press_bounce(b)
		strip.add_child(b)
	var more := home._row(_body, 14)
	for e in [["My items", "maroon", "collection"], ["Get more", "green", "shop"]]:
		var b := UIKit.pill_button(e[0], e[1], "", Vector2(300, 84), 30)
		b.pressed.connect(func() -> void:
			if e[2] == "shop":
				home._tab["shop"] = "pawn"
			home.show_page(e[2]))
		more.add_child(b)
	_body.add_child(home._section_label("Records"))
	var games: int = d["games"]
	var g := home._grid(_body, 3 if UIKit.wide else 2, 12)
	for r in [["coins", "Arena winnings", UIKit.format_coins(d["won_coins"])], ["gift", "Daily streak", str(d["daily_streak"])],
			["trophy", "Games won", "%d of %d" % [d["wins"], games]], ["star", "Win rate", "%d%%" % (roundi(100.0 * d["wins"] / games) if games > 0 else 0)],
			["globe", "Arena wins", str(d["online_wins"])], ["medal_gold", "Podiums", str(d["podiums"])],
			["heart", "Win streak", str(d["streak"])], ["crown", "Best streak", str(d["best_streak"])],
			["pawn", "Captures", str(d["captures"])], ["coin", "Most coins", UIKit.format_coins(d["best_coins"])]]:
		g.add_child(home._stat_tile(r[0], r[1], r[2]))


func _avatars() -> void:
	var list: Array[Control] = []
	for i in Profile.AVATARS:
		var on: bool = i == Profile.data["avatar"]
		list.append(_choice(UIKit.avatar(i, 160), "", on, Profile.AVATAR_LEVELS[i], func() -> void:
			Profile.data["avatar"] = i
			Profile.save()))
	_body.add_child(UIKit.card_rows(list, 5 if UIKit.wide else 3, 12))


func _frames() -> void:
	var list: Array[Control] = []
	for i in Profile.FRAMES.size():
		var f: Dictionary = Profile.FRAMES[i]
		list.append(_choice(Drawn.portrait(Profile.data["avatar"], i, 160), f["name"], i == Profile.data["frame"], f["level"], func() -> void:
			Profile.data["frame"] = i
			Profile.save()))
	_body.add_child(UIKit.card_rows(list, 5 if UIKit.wide else 3, 12))


## One portrait or frame to choose; locked ones show the level that opens them.
func _choice(pic: Control, text: String, on: bool, level: int, cb: Callable) -> Control:
	var open: bool = on or Profile.data["level"] >= level
	var b := Button.new()
	b.custom_minimum_size = Vector2(216, 240)
	b.tooltip_text = text if text != "" else "Avatar"
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, UIKit.box(Color("#1f6b2c") if on else Color("#4a1018"), 20, UIKit.GOOD if on else UIKit.EDGE, 4 if on else 2))
	pic.position = Vector2(28, 14)
	pic.size = pic.custom_minimum_size
	pic.modulate = Color.WHITE if open else Color(0.4, 0.4, 0.4)
	b.add_child(pic)
	var l := UIKit.centred(UIKit.label("In use" if on else text if open else "Level %d" % level, 24, UIKit.GOOD if on else UIKit.CREAM if open else UIKit.GOLD, 5))
	if on and text != "":
		l.text = text + " · in use"
	elif open and not on and text == "":
		l.text = "Use"
	l.add_theme_font_override("font", UIKit.font(700))
	l.position = Vector2(0, 186)
	l.size = Vector2(216, 40)
	b.add_child(l)
	if not open:
		var lock := UIKit.icon("lock", 62)
		lock.position = Vector2(77, 60)
		lock.size = Vector2(62, 62)
		b.add_child(lock)
	b.pressed.connect(func() -> void:
		if open:
			cb.call()
		else:
			home.toast("Reach level %d to use this" % level))
	UIKit.press_bounce(b)
	return b


func open_countries() -> void:
	var v := home.open_popup("Your country")
	var g := home._grid(v, 5, 14)
	for c: String in Drawn.COUNTRIES + ([""] as Array[String]):
		var b := Button.new()
		b.flat = true
		b.custom_minimum_size = Vector2(100, 76)
		b.tooltip_text = c if c != "" else "Do not show"
		var f := Drawn.flag(c, 56)
		f.position = Vector2(9, 10)
		b.add_child(f)
		b.pressed.connect(func() -> void:
			Profile.data["country"] = c
			home.leaders.erase("country")
			home.close_dialog()
			Profile.save())
		g.add_child(b)
	home._note(v, "Others see the flag next to your name. Choose ? to show none.")
