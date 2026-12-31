# Accounts, coins and the leaderboard against a real server and database (see docs/FEATURE_PLAN.md):
# ROLE=server DATA_URL=... godot --headless --path . --script res://tests/accounts_test.gd -- --server
# ROLE=client DATA_URL=... godot --headless --path . --script res://tests/accounts_test.gd      (prints ACCOUNTS ok / FAIL)
# ROLE=partner ...                   (start it before the client: the real opponent, stopped by the client's end)
# This server ends arena games at once with Asha in first place. In arena 1 it starts without waiting for
# a second player, so that game is training against a computer.
extends SceneTree

var net: Node
var prof: Node
var main: Node
var bad := 0


func _initialize() -> void:
	await process_frame
	net = root.get_node("Net")
	prof = root.get_node("Profile")
	if OS.get_environment("ROLE") == "client":
		main = load("res://scenes/main.tscn").instantiate()
		main.versus_seconds = 0.0
		root.add_child(main)
		await _client()
		print("ACCOUNTS ", "ok" if bad == 0 else "FAIL (%d)" % bad)
		quit(bad)
	elif OS.get_environment("ROLE") == "partner":
		main = load("res://scenes/main.tscn").instantiate()
		main.versus_seconds = 0.0
		root.add_child(main)
		while true:
			main.name_edit.text = "Partner"
			main.start_arena(0)
			while not main.over_panel.visible:
				await process_frame
			main._leave_online()
			await create_timer(0.5).timeout


func _process(_d: float) -> bool:
	if net and net.is_server:
		for room: Dictionary in net.rooms.values():
			if room["public"] and room["state"] == null:
				room["auto_start"] = 0.0 if room["arena"] == 1 else INF
			elif room["public"] and room["state"].phase != GameState.Phase.GAME_OVER:
				var asha: int = room["members"].filter(func(m: Dictionary) -> bool: return m["name"] == "Asha")[0]["seat"]
				room["state"].rank.assign([1, 0, 2, 0] if asha == 0 else [2, 0, 1, 0])
				room["state"].phase = GameState.Phase.GAME_OVER
				net._broadcast.call_deferred(room, {"ok": true, "kind": "timeout", "seat": 0, "lives": 3, "action": {}, "events": [{"type": "life_lost"}, {"type": "game_over"}]})
	return false


func _client() -> void:
	prof.data["name"] = "Asha"
	prof.data["coins"] = 999999  # a cheat: must vanish
	eq((await net.account("sync")).has("error"), false, "first contact")
	eq(prof.data["coins"], 500, "a new account starts with 500 coins")
	eq(net.is_online, false, "disconnected again afterwards")
	eq((await net.account("gift"))["got"], 100, "free coins")
	prof.data["gift_at"] = 0
	prof.clock_offset = 0.0
	eq((await net.account("gift"))["got"], 0, "not twice, whatever the phone says")
	eq((await net.account("daily"))["got"], 100, "daily reward")
	var lucky: Dictionary = await net.account("lucky")
	eq(lucky["got"], prof.LUCKY_COINS[8 if lucky["ups"] == 0 else lucky["ups"]], "lucky throw")
	eq(prof.data["coins"], 700 + lucky["got"], "coins add up")
	prof.data["level"] = 3
	eq((await net.account("buy", "pawn_glass"))["got"], 1, "buys an item")
	eq(prof.owns("pawn_glass"), true, "owns it")
	eq((await net.account("buy", "pawn_maharaja"))["got"], 0, "premium is not sold for coins")
	eq((await net.account("nonsense")).has("error"), true, "unknown request")
	prof.record_game(1, 0, "practice")
	eq((await net.account("task", "win"))["got"], 100, "a daily task is paid")
	eq((await net.account("task", "win"))["got"], 0, "once")
	eq((await net.account("task", "cut"))["got"], 0, "not before it is done")
	main.name_edit.text = "Asha"
	var before: int = prof.data["coins"]
	main.start_arena(1)  # nobody else there
	var t := Time.get_ticks_msec() + 15000
	while not main.over_panel.visible and Time.get_ticks_msec() < t:
		await process_frame
	eq([main.game_mode, main.over_panel.visible, main.state != null and main.state.rank[main.my_seat] == 1], ["training", true, true], "won against a computer")
	eq([prof.data["coins"], prof.data["online_wins"]], [before, 0], "training: no fee, no prize, no win counted")
	main._leave_online()
	await create_timer(1.0).timeout
	var lists := []
	net.game_result.connect(func(_r: Dictionary, _s: Dictionary) -> void: lists.append(prof.data["coins"]))
	main.start_arena(0)
	t = Time.get_ticks_msec() + 15000
	while prof.data["online_wins"] == 0 and Time.get_ticks_msec() < t:
		await process_frame
	eq(prof.data["online_wins"], 1, "an arena win is counted")
	eq(lists, [before - 50], "entry fee taken at the start")
	eq(prof.data["coins"], before - 50 + 100, "prize paid by the server")
	main._leave_online()
	await create_timer(1.0).timeout
	before = prof.data["coins"]
	net.game_started.connect(func(_s: Dictionary, _n: Array, _me: int, _i: Array) -> void:
		net.multiplayer.multiplayer_peer.close(), CONNECT_ONE_SHOT)
	main.start_arena(0)  # the connection drops, and the match ends meanwhile
	t = Time.get_ticks_msec() + 15000
	while not main.over_panel.visible and Time.get_ticks_msec() < t:
		await process_frame
	eq(main.over_panel.visible, true, "back after a lost connection: the results are shown")
	eq([prof.data["online_wins"], prof.data["coins"]], [2, before - 50 + 100], "win and prize arrive although the phone was away")
	main._leave_online()
	await create_timer(1.0).timeout
	main.start_arena(0)
	t = Time.get_ticks_msec() + 15000
	while prof.data["online_wins"] == 2 and Time.get_ticks_msec() < t:
		await process_frame
	eq(prof.data["online_wins"], 3, "and the next match can start")
	main._leave_online()
	await create_timer(1.0).timeout  # the win is being saved
	var l: Dictionary = await net.account("leaders")
	eq(l["top"].any(func(r: Dictionary) -> bool: return r["me"] and r["name"] == "Asha" and r["wins"] == 3), true, "on the leaderboard")
	eq(l["rank"] >= 1, true, "has a rank")
	var token: String = prof.data["token"]
	var coins: int = prof.data["coins"]
	prof.data = prof.defaults()  # a new phone with the same secret
	prof.data["token"] = token
	await create_timer(1.0).timeout
	await net.account("sync")
	eq([prof.data["coins"], prof.data["online_wins"], prof.owns("pawn_glass")], [coins, 3, true], "coins, wins and items come back from the database")
	await _google(token, coins)


## Google sign-in, with a row in `logins` as server/google.ts leaves it.
func _google(token: String, coins: int) -> void:
	var google_id := "test-" + str(Time.get_unix_time_from_system())
	var level := 4
	prof.data["name"] = "Asha"
	prof.data["level"] = level
	eq((await net.account("google", "f".repeat(64))).has("waiting"), true, "not signed in in the browser yet")
	eq((await net.account("google", "x")).has("error"), true, "a bad request")
	var state := await _browser(google_id)
	eq((await net.account("google", state)).has("signed_in"), true, "first sign-in keeps this player")
	eq([prof.data["google"], prof.data["coins"]], [true, coins], "shown as signed in")
	eq((await net.account("google", state)).has("waiting"), true, "a sign-in works once")
	prof.data = prof.defaults()  # a new phone, already played on
	prof.record_game(1, 9, "friends")
	await net.account("sync")
	var guest: String = prof.data["account"]
	eq([prof.data["coins"], prof.data["google"]], [500, false], "a new phone starts as a guest")
	var guest_token: String = prof.data["token"]
	eq((await net.account("google", await _browser(google_id))).has("switched"), true, "sign-in on the new phone")
	eq([prof.data["coins"], prof.data["online_wins"], prof.owns("pawn_glass"), prof.data["level"], prof.data["name"]],
		[coins, 3, true, level, "Asha"], "everything is there, level and name too")
	eq([prof.data["token"] == guest_token, prof.data["account"] != guest], [true, true], "the new phone's secret opens it now")
	var xp: int = prof.data["xp"]
	prof.record_game(3, 0, "practice")
	await net.account("sync")
	prof.data = prof.defaults()
	prof.data["token"] = guest_token
	await create_timer(1.0).timeout
	prof.data["account"] = "somebody else"
	await net.account("sync")
	eq(prof.data["xp"], xp + 12, "progress of another account is not taken over; the stored one comes back")
	prof.data["token"] = token  # the old phone
	await net.account("sync")
	eq([prof.data["coins"], prof.data["google"], prof.data["level"], prof.data["online_wins"]], [500, false, 1, 0], "the old phone is signed out")


func _browser(google_id: String) -> String:
	var state := Crypto.new().generate_random_bytes(32).hex_encode()
	var req := HTTPRequest.new()
	root.add_child(req)
	req.request(OS.get_environment("DATA_URL") + "/logins", ["Content-Type: application/json"], HTTPClient.METHOD_POST,
		JSON.stringify({"state_hash": state.sha256_text(), "google_id": google_id}))
	eq((await req.request_completed)[1], 201, "browser part done")
	req.queue_free()
	return state


func eq(a: Variant, b: Variant, what: String) -> void:
	if a != b:
		bad += 1
		print("FAIL ", what, ": got ", a, ", expected ", b)
	else:
		print("ok   ", what)
