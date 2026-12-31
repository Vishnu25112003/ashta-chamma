class_name EventsPage
extends Control
## Everything that is running now, on one page. Each card opens its own page or pop-up.

var home: HomeUI
var _body: VBoxContainer


func _init(p_home: HomeUI) -> void:
	home = p_home
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_body = home._column(self, "Events")
	home._refreshers.append(refresh)


func refresh() -> void:
	if not is_visible_in_tree():
		return
	home._clear(_body)
	var t: float = Profile.now()
	var day_left := ceili((Profile.day_of(t) + 1) * 86400.0 - Profile.DAY_BIAS - t)
	var ds: Dictionary = Profile.daily_status(t)
	var tasks: Array = Profile.tasks(t)
	var ready := tasks.filter(func(k: Dictionary) -> bool: return k["ready"]).size()
	var claimed := tasks.filter(func(k: Dictionary) -> bool: return k["claimed"]).size()
	var lucky: bool = Profile.lucky_ready(t) or Profile.lucky_again_ready(t)
	var pass_n := home.pass_ready_count(t)
	var cards: Array[Control] = [
		_card("Daily Streak", "Come every day. Day 7 is the best!", Color("#a8420f"), "gift", 1 if ds["ready"] else 0,
			"Ready now" if ds["ready"] else "Next in " + UIKit.time_left(day_left), ds["day"] + (0 if ds["ready"] else 1), 7, home.open_daily),
		_card("Lucky Throw", "One free throw a day, up to 500 coins", Color("#6a22a0"), "shell", 1 if lucky else 0,
			"Ready now" if lucky else "Next in " + UIKit.time_left(day_left), 0, 0, home._on_lucky),
		_card("Daily Tasks", "Play, win and capture", Color("#12703a"), "star", ready,
			"New in " + UIKit.time_left(day_left), claimed, tasks.size(), home.open_tasks),
		_card("Weekly Ranking", "The best 50 win coins and gems", Color("#174fae"), "trophy", 0,
			"Ends in " + UIKit.time_left(Profile.week_seconds_left(t)), 0, 0, home.show_page.bind("leaders")),
		_card("Season Pass", "Play to climb %d steps" % Profile.PASS_FREE.size(), Color("#8a1a2c"), "crown", pass_n,
			"Ends in " + UIKit.time_left(Profile.season_seconds_left(t)), Profile.data["pass_points"] / Profile.PASS_STEP, Profile.PASS_FREE.size(), home.show_page.bind("pass")),
		_card("Arena Chests", "Win a chest in every arena match", Color("#7a5a12"), "chest_2", 0,
			"%d of %d places full" % [Profile.data["chests"].size(), Profile.CHEST_SLOTS], 0, 0, home.show_page.bind("play")),
	]
	var room := Control.new()  # for the tags on the first card
	room.custom_minimum_size.y = 2
	_body.add_child(room)
	_body.add_child(UIKit.card_rows(cards, 2 if UIKit.wide else 1, 26))
	home._note(_body, "Tournaments will come here later.")
	home._let_scroll(_body)


func _card(title: String, text: String, color: Color, pic: String, ready: int, when: String, done: int, goal: int, cb: Callable) -> Control:
	var b := Button.new()
	b.custom_minimum_size = Vector2(556, 178) if UIKit.wide else Vector2(676, 196)
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.tooltip_text = title
	b.pressed.connect(cb)
	UIKit.press_bounce(b)
	var card := UIKit.framed_card(b.custom_minimum_size, color, false)
	b.add_child(card)
	var art := UIKit.icon(pic, 140)
	art.set_anchors_and_offsets_preset(PRESET_CENTER_RIGHT, PRESET_MODE_MINSIZE, 34)
	b.add_child(art)
	var v := VBoxContainer.new()
	v.set_anchors_preset(PRESET_FULL_RECT)
	v.offset_left = 34
	v.offset_right = -190
	v.offset_top = 14
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(v)
	var l := UIKit.label(title, 36, UIKit.CREAM, 8)
	l.add_theme_font_override("font", UIKit.font(800))
	v.add_child(l)
	v.add_child(UIKit.label(text, 21, UIKit.CREAM, 4))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	line.mouse_filter = MOUSE_FILTER_IGNORE
	v.add_child(line)
	line.add_child(UIKit.icon("clock", 32))
	line.add_child(UIKit.label(when, 22, UIKit.GOLD, 4))
	if goal > 0:
		var bar := UIKit.bar("bar_xp", 240, 26)
		bar.max_value = goal
		bar.value = done
		bar.size_flags_horizontal = SIZE_SHRINK_BEGIN
		v.add_child(bar)
		var n := UIKit.centred(UIKit.label("%d/%d" % [done, goal], 18, UIKit.CREAM, 5))
		n.set_anchors_preset(PRESET_FULL_RECT)
		bar.add_child(n)
	if ready > 0:
		var tag := UIKit.tag("Collect now!", UIKit.GOOD)
		tag.position = Vector2(24, -6)
		b.add_child(tag)
		var dot := UIKit.badge(38)
		dot.position = Vector2(b.custom_minimum_size.x - 34, -8)
		b.add_child(dot)
		UIKit.set_badge(dot, ready)
	return b
