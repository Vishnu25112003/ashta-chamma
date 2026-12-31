# Pages with players, friends, chests and rewards in them (made-up data):
#   godot --path . --script res://tests/pages_shot.gd
extends SceneTree

var main: Node


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(0.5).timeout
	var h: Node = main.home
	var p: Node = main.get_node("/root/Profile")
	var now: float = p.now()
	p.data.merge({"name": "Meena", "level": 8, "country": "IN", "frame": 5, "gems": 60, "online_wins": 14, "won_coins": 5200, "games": 40, "wins": 22,
		"pass_season": p.season_of(now), "pass_points": 540, "pass_free": [0, 1], "daily_day": p.day_of(now) - 1, "daily_streak": 4,
		"chests": [{"type": 0, "at": int(now) - 5}, {"type": 1, "at": int(now) + 5000}, {"type": 2, "at": int(now) + 25000}]}, true)
	var people := []
	for i in 9:
		people.append({"code": "0A1B2C%02d" % i, "name": ["Asha", "Ravi Kumar", "Lakshmi", "Arjun", "A very long name", "Noor", "Tenzin", "Kiran", "Dev"][i], "avatar": i + 1,
			"level": 30 - i * 3, "frame": i + 3, "country": ["IN", "", "NP", "LK", "BD", "AE", "US", "GB", "IN"][i], "wins": 60 - i * 5, "rank": i + 1, "me": false, "online": i % 3 == 0, "gift": i % 2 == 0})
	h.friends = {"friends": people.slice(0, 5), "requests": people.slice(6, 8), "gifts": people.slice(0, 2), "can_refer": true, "invite": {"room": "K7QM", "name": "Asha"}}
	h.leaders = {"world": {"tab": "world", "wins": 14, "rank": 23, "top": people, "last": {"rank": 7, "wins": 31, "paid": false}}}
	h.show_page("leaders")
	await _shot("p_leaders")
	h._pages["leaders"].get_child(0)._last_week(h.leaders["world"])
	await _shot("p_last_week")
	for tab in ["challenge", "gifts", "inbox"]:
		h._tab["friends"] = tab
		h.show_page("friends")
		await _shot("p_friends_" + tab)
	for tab in ["info", "avatars", "frames"]:
		h._tab["profile"] = tab
		h.show_page("profile")
		await _shot("p_profile_" + tab)
	h._pages["profile"].get_child(0).open_countries()
	await _shot("p_countries")
	h.show_page("pass")
	await _shot("p_pass")
	h._pages["pass"].get_child(0).open_buy()
	await _shot("p_pass_buy")
	h.close_dialog()
	p.data.merge({"pass_premium": p.season_of(now), "pass_paid": [0]}, true)
	h.show_page("pass")
	await _shot("p_pass_paid")
	h.show_page("home")
	await _shot("p_home")
	print("GEMS NOTE ", "ok" if [h.gems_paid_note(20, 19, 1), h.gems_paid_note(20, 18, 0), h.gems_paid_note(20, 21, 1)] == ["You paid 2 gems and found 1 inside.", "You paid 2 gems.", ""] else "FAIL")
	h.open_chests()
	await _shot("p_chests")
	h.open_daily()
	await _shot("p_daily")
	h.open_shop_at("Gems")
	await _shot("p_shop_gems")
	h.show_rewards([{"coins": 1200}, {"gems": 6}, {"item": "pawn_glass"}], 2, "You got", "You paid 14 gems and found 6 inside.")
	await create_timer(1.9).timeout
	await _shot("p_open_1")
	await create_timer(0.6).timeout
	await _shot("p_open_fly")
	for i in 9:  # tap through
		h._dialog._tapped = true
		await create_timer(0.3).timeout
		if i == 2:
			await _shot("p_open_item")
	await create_timer(1.0).timeout
	await _shot("p_open_2")
	h.close_dialog()
	await _shot("p_open_after")
	print("PAGE BACK ", "ok" if h._pages["shop"].is_visible_in_tree() else "FAIL")
	print("PAGES DONE")
	quit()


func _shot(n: String) -> void:
	await create_timer(0.4).timeout
	await process_frame
	root.get_texture().get_image().save_png("res://tests/shots/%s.png" % n)
