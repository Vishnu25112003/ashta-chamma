class_name FriendsPage
extends Control
## Friends: play together in a room, daily gifts, and the inbox with requests and invitations.

const REFRESH_SECONDS := 20.0  # while the page is open, so that an invitation to a room shows up

var home: HomeUI
var _head: VBoxContainer
var _body: VBoxContainer
var _filter := ""
var _wait := 0.0


func _init(p_home: HomeUI) -> void:
	home = p_home
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_body = home._column(self, "Friends")
	_head = VBoxContainer.new()
	_head.size_flags_horizontal = SIZE_SHRINK_CENTER
	_head.custom_minimum_size.x = 684
	_head.add_theme_constant_override("separation", 10)
	var col := _body.get_parent().get_parent()
	col.add_child(_head)
	col.move_child(_head, 1)
	home._refreshers.append(refresh)
	home.page_changed.connect(func(p: String) -> void:
		if p == "friends":
			_wait = 0.0)


func _process(delta: float) -> void:
	if not is_visible_in_tree() or home._dialog or home._busy or get_viewport().gui_get_focus_owner() is LineEdit:
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = REFRESH_SECONDS
		home.load_friends()


func refresh() -> void:
	if not is_visible_in_tree():
		return
	var tab: String = home._tab["friends"]
	var f: Dictionary = home.friends
	home._clear(_head)
	home._clear(_body)
	var mail: int = f.get("requests", []).size() + (1 if f.has("invite") else 0)
	var gifts: int = f.get("gifts", []).size()
	_head.add_child(UIKit.tabs([["challenge", "Challenge"], ["gifts", "Gifts" + (" (%d)" % gifts if gifts > 0 else "")],
		["inbox", "Inbox" + (" (%d)" % mail if mail > 0 else "")]], tab, func(id: String) -> void:
			home._tab["friends"] = id
			refresh()))
	if tab == "challenge":
		_rooms()
	if f.has("error"):
		if tab == "inbox":
			_my_id()
		home.error_note(_body, f["error"], home.load_friends)
	elif not f.has("friends"):
		home._note(_body, "Loading your friends...")
	else:
		call("_" + tab, f)
	home._let_scroll(_body)


func _box() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.box(Color(0.1, 0.045, 0.025, 0.92), 20, UIKit.FRAME, 2, Vector4(18, 12, 14, 14)))
	return p


func _rooms() -> void:
	var p := _box()
	_head.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	p.add_child(h)
	var l := UIKit.label("Private room\nfor 2 to 4", 23, UIKit.CREAM, 4)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(l)
	var make := UIKit.pill_button("Create room", "green", "", Vector2(224, 84), 27)
	make.pressed.connect(home.main._online_go.bind("create"))
	h.add_child(make)
	var join := UIKit.pill_button("Join room", "orange", "", Vector2(204, 84), 27)
	join.pressed.connect(home.open_friends)
	h.add_child(join)
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 10)
	_head.add_child(r)
	var find := LineEdit.new()
	find.placeholder_text = "Search list..."
	find.text = _filter
	find.custom_minimum_size.y = 64
	find.size_flags_horizontal = SIZE_EXPAND_FILL
	find.text_changed.connect(func(t: String) -> void:
		_filter = t
		_filter_rows())
	r.add_child(find)
	var inv := UIKit.pill_button("Invite", "blue", "", Vector2(160, 84), 27)
	inv.pressed.connect(home.open_invite)
	r.add_child(inv)
	var add := UIKit.pill_button("Add friend", "orange", "", Vector2(210, 84), 27)
	add.pressed.connect(_open_add)
	r.add_child(add)


func _filter_rows() -> void:
	for c in _body.get_children():
		if c.has_meta("who"):
			c.visible = _filter == "" or (c.get_meta("who") as String).containsn(_filter)


func _challenge(f: Dictionary) -> void:
	if f["friends"].is_empty():
		_empty("You haven't added any friends yet!")
		return
	for c: Dictionary in f["friends"]:
		var play := UIKit.pill_button("Challenge", "green", "", Vector2(190, 64), 25)
		play.pressed.connect(func() -> void:
			home.main.challenge = c["code"]
			home.main._online_go("create"))
		var more := UIKit.round_button("", 56, "wood", "×")
		more.tooltip_text = "Remove friend"
		more.pressed.connect(_ask_remove.bind(c))
		var row := home.player_row(c, 0, [play, more])
		row.set_meta("who", c["name"])
		_body.add_child(row)
	_filter_rows()


func _empty(text: String) -> void:
	var pic := UIKit.icon("people", 170)
	pic.size_flags_horizontal = SIZE_SHRINK_CENTER
	_body.add_child(pic)
	home._note(_body, text, UIKit.CREAM)


func _gifts(f: Dictionary) -> void:
	var p := _box()
	_body.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	p.add_child(h)
	h.add_child(UIKit.icon("gift", 84))
	var n: int = f["gifts"].size()
	var l := UIKit.label("%d gift%s waiting" % [n, "" if n == 1 else "s"] if n > 0 else "No gifts now", 27, UIKit.CREAM, 5)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(l)
	var take := UIKit.pill_button("Take all", "green", "", Vector2(210, 84), 30)
	take.disabled = n == 0
	take.pressed.connect(func() -> void:
		var res := await home.act("gifts_take")
		if res.get("got", 0) > 0:
			home.coin_burst(self, res["got"])
		elif not res.has("error"):
			home.toast("That's all for today. Take the rest tomorrow.")
		home.load_friends())
	h.add_child(take)
	home._note(_body, "Send every friend %d coins once a day. It costs you nothing." % Profile.FRIEND_GIFT)
	for c: Dictionary in f["friends"]:
		var b := UIKit.pill_button("Send" if c["gift"] else "Sent", "orange", "", Vector2(160, 64), 26)
		b.disabled = not c["gift"]
		b.pressed.connect(_do.bind("friend_gift", c["code"], "Gift sent to %s" % c["name"]))
		_body.add_child(home.player_row(c, 0, [b]))
	if f["friends"].is_empty():
		_empty("Add friends to send and get gifts.")


func _inbox(f: Dictionary) -> void:
	_my_id()
	if f.has("invite"):
		var p := _box()
		_body.add_child(p)
		var h := HBoxContainer.new()
		p.add_child(h)
		var l := UIKit.label("%s invites you to play!" % f["invite"]["name"], 26, UIKit.GOLD, 5)
		l.size_flags_horizontal = SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		h.add_child(l)
		var join := UIKit.pill_button("Join", "green", "", Vector2(180, 84), 32)
		join.pressed.connect(func() -> void:
			home.code_edit.text = f["invite"]["room"]
			f.erase("invite")
			home.main._online_go("join"))
		h.add_child(join)
	for c: Dictionary in f["requests"]:
		var yes := UIKit.pill_button("Accept", "green", "", Vector2(150, 64), 25)
		yes.pressed.connect(_do.bind("friend_yes", c["code"], "You and %s are friends now" % c["name"]))
		var no := UIKit.round_button("", 56, "red", "×")
		no.tooltip_text = "Decline"
		no.pressed.connect(_do.bind("friend_no", c["code"], "Request removed"))
		_body.add_child(home.player_row(c, 0, [yes, no]))
	if f["requests"].is_empty() and not f.has("invite"):
		home._note(_body, "No requests or invitations now.")
	if f["can_refer"]:
		_body.add_child(home._section_label("Did a friend invite you?"))
		home._note(_body, "Enter their ID: you get %d coins and %d gems." % [Profile.REFER_COINS, Profile.REFER_GEMS], UIKit.CREAM)
		_id_row(_body, "Get it", func(code: String) -> void:
			var res := await home.act("refer", code)
			if res.has("coins"):
				await home.show_rewards(home.split_rewards(res), -1, "Welcome gift")
			home.load_friends())


func _my_id() -> void:
	var p := _box()
	_body.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	p.add_child(h)
	var code: String = Profile.code()
	var l := UIKit.label("Your ID: %s" % (code if code != "" else "not ready yet"), 28, UIKit.CREAM, 5)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(l)
	var copy := UIKit.pill_button("Copy", "maroon", "", Vector2(150, 64), 26)
	copy.disabled = code == ""
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(code)
		home.toast("Your ID is copied"))
	h.add_child(copy)


## A field for a player ID and a button.
func _id_row(parent: Control, button_text: String, cb: Callable) -> void:
	var r := home._row(parent, 12)
	var e := LineEdit.new()
	e.max_length = 8
	e.placeholder_text = "Friend's ID"
	e.alignment = HORIZONTAL_ALIGNMENT_CENTER
	e.custom_minimum_size = Vector2(330, 80)
	e.add_theme_font_size_override("font_size", 34)
	r.add_child(e)
	var b := UIKit.pill_button(button_text, "green", "", Vector2(200, 84), 30)
	var go := func() -> void:
		var code := e.text.strip_edges().to_upper()
		if code.length() != 8 or not code.is_valid_hex_number():
			home.toast("A player ID has 8 letters and numbers", true)
		else:
			cb.call(code)
	b.pressed.connect(go)
	e.text_submitted.connect(func(_t: String) -> void: go.call())
	r.add_child(b)


func _open_add() -> void:
	var v := home.open_popup("Add friend")
	home._note(v, "Ask your friend for their player ID. It is on the profile page.", UIKit.CREAM)
	_id_row(v, "Add", func(code: String) -> void:
		home.close_dialog()
		add_friend(home, code))


static func add_friend(h: HomeUI, code: String) -> bool:
	var res := await h.act("friend_add", code)
	if not res.has("ok"):
		return false
	h.toast("You and %s are friends now" % res["name"] if res.has("friends") else "Request sent to %s" % res["name"])
	h.load_friends()
	return true


func _ask_remove(c: Dictionary) -> void:
	var v := home.open_popup("Remove friend?")
	home._note(v, "%s disappears from your list, and you from theirs." % c["name"], UIKit.CREAM)
	var r := home._row(v, 16)
	var no := UIKit.pill_button("Keep", "maroon", "", Vector2(230, 84), 30)
	no.pressed.connect(home.close_dialog)
	r.add_child(no)
	var yes := UIKit.pill_button("Remove", "red", "", Vector2(230, 84), 30)
	yes.pressed.connect(func() -> void:
		home.close_dialog()
		_do("friend_remove", c["code"], "Removed"))
	r.add_child(yes)


func _do(op: String, code: String, done: String) -> void:
	var res := await home.act(op, code)
	if res.has("ok"):
		home.toast(done)
	home.load_friends()
