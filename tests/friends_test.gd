# Leaderboard tabs, weekly prizes, friends, gifts, invitations and referral against a real database
# (PostgREST in front of a test database with server/schema.sql; it adds players to it):
#   DATA_URL=... godot --headless --path . --script res://tests/friends_test.gd      (prints FRIENDS ok / FAIL)
extends SceneTree

var acc: Node
var bad := 0
var tokens := {}


func _initialize() -> void:
	await process_frame
	acc = load("res://scripts/net/accounts.gd").new()
	acc.url = OS.get_environment("DATA_URL")
	root.add_child(acc)
	for n: String in ["asha", "ravi", "meena"]:
		tokens[n] = (n + str(Time.get_unix_time_from_system())).sha256_text()
	await _run()
	print("FRIENDS ", "ok" if bad == 0 else "FAIL (%d)" % bad)
	quit(bad)


func ask(who: String, op: String, arg: Variant = null) -> Dictionary:
	return await acc._handle(tokens.keys().find(who) + 10, tokens[who], op, arg,
		{"name": who.capitalize(), "level": 3, "country": "IN", "frame": 2 if who == "asha" else 14}, func(_p: Dictionary) -> bool: return false)


func player(who: String) -> Dictionary:
	return acc.of_peer[tokens.keys().find(who) + 10]


func _run() -> void:
	var asha: Dictionary = await ask("asha", "sync")
	await ask("ravi", "sync")
	await ask("meena", "sync")
	eq([asha["account"]["coins"], asha["account"]["gems"]], [500, 20], "a new player's coins and gems")
	eq(asha["account"].has("friends"), false, "other players' ids stay on the server")
	var codes := {}
	for w: String in tokens:
		codes[w] = acc.code_of(player(w)["id"])

	for wrong: Variant in [null, 5, "", "zzzzzzzz", "00000000", "1,2,3,4,", codes["asha"]]:
		eq((await ask("asha", "friend_add", wrong)).has("error"), true, "not a friend's ID: %s" % str(wrong).left(8))
	eq((await ask("asha", "friend_add", codes["ravi"])).get("ok"), true, "asks Ravi")
	await ask("asha", "friend_add", codes["ravi"])
	eq((await ask("asha", "friends"))["friends"].size(), 0, "not friends before Ravi agrees")
	eq((await ask("asha", "friend_yes", codes["ravi"])).has("error"), true, "nobody can say yes to their own request")
	var list: Dictionary = await ask("ravi", "friends")
	eq(list["requests"].map(func(c: Dictionary) -> String: return c["name"]), ["Asha"], "one request, with a name")
	eq(list["requests"][0]["frame"], 2, "and the frame")
	await ask("ravi", "friend_yes", codes["asha"])
	list = await ask("asha", "friends")
	eq([list["friends"].size(), list["friends"][0]["name"], list["friends"][0]["online"], list["friends"][0]["gift"]], [1, "Ravi", true, true], "friends now")
	var ravi_id: String = player("ravi")["id"]
	acc.of_peer.erase(11)
	eq((await ask("asha", "friends"))["friends"][0]["online"], true, "Ravi's menu has just asked and hung up: still online")
	acc._seen[ravi_id] -= 60
	eq((await ask("asha", "friends"))["friends"][0]["online"], false, "gone for a minute: offline")
	await ask("ravi", "sync")
	eq(list["friends"][0]["frame"], 0, "a frame above their level is not shown")

	eq((await ask("asha", "friend_gift", codes["ravi"])).get("ok"), true, "sends a gift")
	eq((await ask("asha", "friend_gift", codes["ravi"])).has("error"), true, "one a day")
	eq((await ask("asha", "friend_gift", codes["meena"])).has("error"), true, "only to friends")
	eq((await ask("ravi", "gifts_take"))["got"], 20, "Ravi takes it")
	eq((await ask("ravi", "gifts_take"))["got"], 0, "once")

	eq((await ask("asha", "invite", [codes["ravi"], "7ABC"])).get("ok"), true, "invites to a room")
	eq((await ask("asha", "invite", [codes["meena"], "7ABC"])).has("error"), true, "only friends")
	eq((await ask("asha", "invite", [codes["ravi"], "a&=;"])).has("error"), true, "a bad room code")
	eq((await ask("ravi", "friends")).get("invite"), {"room": "7ABC", "name": "Asha"}, "Ravi sees it")

	var r: Dictionary = await ask("meena", "refer", codes["asha"])
	eq([r.get("coins"), r["account"]["coins"], r["account"]["gems"]], [200, 700, 30], "Meena names the friend who invited her")
	eq((await ask("meena", "refer", codes["ravi"])).has("error"), true, "once")
	eq((await ask("asha", "refer", codes["meena"])).has("error"), true, "not each other")
	player("ravi")["since"] -= 30 * 86400
	eq((await ask("ravi", "refer", codes["meena"])).has("error"), true, "only new players")
	eq((await ask("asha", "sync"))["account"]["coins"], 500, "nothing for Asha yet")
	acc.finish(player("meena"), 0, 1)
	await create_timer(0.5).timeout
	asha = await ask("asha", "sync")
	eq([asha["account"]["coins"], asha["account"]["gems"]], [700, 30], "paid after Meena's first arena match")
	acc.finish(player("meena"), 0, 2)
	await create_timer(0.5).timeout
	eq((await ask("asha", "sync"))["account"]["coins"], 700, "and only then")

	var m: Dictionary = (await ask("meena", "sync"))["account"]
	eq([m["week_wins"], m["chests"].size(), m["pass_points"], m["won_coins"]], [1, 1, 45, 100], "an arena win: week, chest, pass")
	eq((await ask("meena", "chest_open", 0)).has("coins"), false, "a chest needs its time")
	r = await ask("meena", "chest_skip", 0)
	eq([r.has("coins"), r["account"]["chests"].size(), r["account"]["gems"] >= 28], [true, 0, true], "or gems")
	eq((await ask("meena", "chest_open", 5)).has("coins"), false, "no such chest")

	for tab: String in ["world", "country", "friends", "all"]:
		var l: Dictionary = await ask("asha" if tab != "all" else "meena", "leaders", tab)
		eq(l["top"].any(func(c: Dictionary) -> bool: return c["code"] == codes["meena"] and c["wins"] == 1), true, tab + ": Meena is on the list")
		eq(l["rank"] > 0, tab == "all", tab + ": own place")
	eq((await ask("ravi", "leaders", "friends"))["top"].size(), 0, "Meena is not Ravi's friend")

	var d: Dictionary = player("meena")["profile"].data
	d["week_wins"] = 100000 + int(Time.get_unix_time_from_system()) % 1000000  # surely the best of that week
	d["week"] -= 1
	m = (await ask("meena", "sync"))["account"]
	eq([m["week_wins"], m["last_wins"] >= 100000], [0, true], "a new week starts from zero")
	eq((await ask("meena", "leaders", "world"))["last"]["rank"], 1, "first place last week")
	var before: int = m["coins"]
	r = await ask("meena", "week_prize")
	eq([r["coins"], r["gems"], r["account"]["coins"]], [2000, 50, before + 2000], "the prize")
	eq((await ask("meena", "week_prize")).has("coins"), false, "once")

	await ask("asha", "friend_remove", codes["ravi"])
	eq((await ask("ravi", "friends"))["friends"].size(), 0, "gone on both sides")
	await create_timer(1.0).timeout  # everything written: read it back
	var saved: int = player("asha")["profile"].data["friends"].size()
	for pid: int in acc.of_peer.keys():
		acc.forget(pid)
	eq(acc.players.size(), 0, "nobody left in memory")
	await ask("asha", "sync")
	eq([saved, player("asha")["profile"].data["friends"].size()], [1, 1], "friends come back from the database")


func eq(a: Variant, b: Variant, what: String) -> void:
	if a != b:
		bad += 1
		print("FAIL ", what, ": got ", a, ", expected ", b)
	else:
		print("ok   ", what)
