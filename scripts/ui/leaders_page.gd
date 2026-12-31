class_name LeadersPage
extends Control
## Leaderboard: this week's arena wins in the world, your country and among friends, and all wins ever.
## The head with the prizes and your own place stay in view while the list scrolls.

const TABS := [["friends", "Friends"], ["country", "Country"], ["world", "World"], ["all", "All time"]]
const ICONS := {"friends": "people", "country": "globe", "world": "trophy", "all": "crown"}

var home: HomeUI
var _head: VBoxContainer
var _body: VBoxContainer
var _foot: VBoxContainer


func _init(p_home: HomeUI) -> void:
	home = p_home
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_body = home._column(self, "Leaderboard")
	var scroll := _body.get_parent() as Control
	_head = VBoxContainer.new()
	_head.size_flags_horizontal = SIZE_SHRINK_CENTER
	_head.custom_minimum_size.x = 684
	_foot = _head.duplicate()
	scroll.add_sibling(_foot)
	scroll.get_parent().add_child(_head)
	scroll.get_parent().move_child(_head, 1)
	home._refreshers.append(refresh)
	home.page_changed.connect(func(p: String) -> void:
		if p == "leaders":
			load_tab())


func load_tab() -> void:
	var tab: String = home._tab["leaders"]
	if home.leaders.get(tab, {}).has("error"):
		home.leaders.erase(tab)
	refresh()
	var res: Dictionary = await Net.account("leaders", tab)
	if res.has("top") and res.get("tab", "") != tab:
		res = res if tab == "all" else {"error": "Weekly rankings open after the next update of the game server."}
	if not res.has("error") or not home.leaders.get(tab, {}).has("top"):  # else keep showing the last list
		home.leaders[tab] = res
	refresh()


func refresh() -> void:
	if not is_visible_in_tree():
		return
	var tab: String = home._tab["leaders"]
	var data: Dictionary = home.leaders.get(tab, {})
	for c: Control in [_head, _body, _foot]:
		home._clear(c)
	_head.add_child(UIKit.tabs(TABS, tab, func(id: String) -> void:
		home._tab["leaders"] = id
		load_tab()))
	_head.add_child(_info(tab, data))

	if data.has("error"):
		home.error_note(_body, data["error"], load_tab)
	elif not data.has("top"):
		home._note(_body, "Loading the ranking...")
	elif tab == "country" and Profile.data["country"] == "":
		home._note(_body, "Choose your country on your profile to see its ranking.", UIKit.CREAM)
		var b := UIKit.pill_button("My profile", "green", "profile", Vector2(300, 84), 28)
		b.pressed.connect(home.show_page.bind("profile"))
		_body.add_child(b)
	else:
		for r: Dictionary in data["top"]:
			_body.add_child(home.player_row(r, r["rank"], [_wins(r["wins"])], Color("#1f6b2c") if r["me"] else Color(0, 0, 0, 0)))
		if data["top"].is_empty():
			home._note(_body, "No wins among your friends this week. Invite someone and play!" if tab == "friends" else "Nobody has won an arena match yet. Be the first!", UIKit.CREAM)
			if tab == "friends":
				var b := UIKit.pill_button("Invite friends", "blue", "people", Vector2(400, 84), 30)
				b.pressed.connect(home.open_invite)
				_body.add_child(b)
	if data.has("top"):
		var me := {"name": Profile.display_name(), "avatar": Profile.data["avatar"], "frame": Profile.data["frame"], "level": Profile.data["level"], "country": Profile.data["country"]}
		if data["rank"] > 0:
			_foot.add_child(home.player_row(me, data["rank"], [_wins(data.get("wins", 0))], Color("#1f6b2c")))
		else:
			home._note(_foot, "Beat a real player in an arena to get on the list.", UIKit.CREAM)
	home._let_scroll(_body)


func _wins(n: int) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	h.add_child(UIKit.icon("trophy", 42))
	h.add_child(UIKit.label(UIKit.format_coins(n), 30, UIKit.GOLD, 6))
	return h


func _info(tab: String, data: Dictionary) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.box(Color(0.1, 0.045, 0.025, 0.92), 20, UIKit.FRAME, 2, Vector4(16, 8, 14, 12)))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	h.add_child(UIKit.icon(ICONS[tab], 64))
	var t := VBoxContainer.new()
	t.size_flags_horizontal = SIZE_EXPAND_FILL
	t.alignment = BoxContainer.ALIGNMENT_CENTER
	t.add_theme_constant_override("separation", -6)
	h.add_child(t)
	var name_l := UIKit.label({"friends": "Friends", "country": "Your country", "world": "World", "all": "All time"}[tab], 28, UIKit.CREAM, 5)
	name_l.add_theme_font_override("font", UIKit.font(800))
	t.add_child(name_l)
	t.add_child(UIKit.label("Arena wins since the start" if tab == "all" else "Ends in " + UIKit.time_left(Profile.week_seconds_left(Profile.now())), 21, UIKit.GOLD, 4))
	var i := UIKit.round_button("", 58, "wood", "i")
	i.tooltip_text = "How the ranking works"
	i.size_flags_vertical = SIZE_SHRINK_CENTER
	i.pressed.connect(_explain)
	h.add_child(i)
	var last := UIKit.pill_button("Last week", "orange", "", Vector2(180, 64), 24)
	last.pressed.connect(_last_week.bind(data))
	if data.has("last") and not data["last"]["paid"] and not Profile.week_prize(data["last"]["rank"]).is_empty():
		var dot := UIKit.badge(30)
		dot.position = Vector2(156, -8)
		last.add_child(dot)
		UIKit.set_badge(dot, 1)
	h.add_child(last)
	if tab == "world":
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 8)
		v.add_child(r)
		var from := 1
		for e: Dictionary in Profile.WEEK_PRIZES:
			var c := PanelContainer.new()
			c.size_flags_horizontal = SIZE_EXPAND_FILL
			c.add_theme_stylebox_override("panel", UIKit.box(Color(0, 0, 0, 0.45), 12, UIKit.EDGE, 1, Vector4(4, 0, 4, 4)))
			r.add_child(c)
			var cv := VBoxContainer.new()
			cv.add_theme_constant_override("separation", -6)
			c.add_child(cv)
			cv.add_child(UIKit.centred(UIKit.label(str(from) if from == e["to"] else "%d - %d" % [from, e["to"]], 21, UIKit.GOLD, 4)))
			for m in [["coin", e["coins"]], ["gem", e["gems"]]]:
				var l := HBoxContainer.new()
				l.alignment = BoxContainer.ALIGNMENT_CENTER
				l.add_theme_constant_override("separation", 4)
				l.add_child(UIKit.icon(m[0], 24))
				l.add_child(UIKit.label(UIKit.format_coins(m[1]), 21, UIKit.CREAM, 4))
				cv.add_child(l)
			from = e["to"] + 1
	return p


func _explain() -> void:
	var v := home.open_popup("Ranking")
	for t in ["Every win against a real player in Play Online counts. Games against the computer do not.",
			"A week starts on Monday at midnight in India. The best 50 of the world win coins and gems.",
			"Collect your prize with the Last week button."]:
		home._note(v, t, UIKit.CREAM)


func _last_week(data: Dictionary) -> void:
	var v := home.open_popup("Last week")
	if not data.has("last"):
		home._note(v, "You had no arena wins last week. Win matches this week to get a prize!", UIKit.CREAM)
		return
	var last: Dictionary = data["last"]
	var prize: Dictionary = Profile.week_prize(last["rank"])
	v.add_child(UIKit.title("Place %s in the world" % UIKit.format_coins(last["rank"]), 38))
	home._note(v, "%d arena wins" % last["wins"], UIKit.CREAM)
	if prize.is_empty():
		home._note(v, "The best 50 win a prize. Try again this week!", UIKit.CREAM)
	elif last["paid"]:
		home._note(v, "You have collected your prize.", UIKit.GOOD)
	else:
		var r := home._row(v, 12)
		r.add_child(UIKit.reward_card({"coins": prize["coins"]}, Vector2(150, 170)))
		r.add_child(UIKit.reward_card({"gems": prize["gems"]}, Vector2(150, 170)))
		var b := UIKit.pill_button("Collect", "green", "", Vector2(300, 100), 38)
		b.pressed.connect(func() -> void:
			home.close_dialog()
			var res := await home.act("week_prize")
			if res.has("rank"):
				await home.show_rewards(home.split_rewards(res), -1, "Place %d" % res["rank"])
			load_tab())
		v.add_child(b)
