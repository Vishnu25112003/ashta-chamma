# Accounts, coins and the leaderboard against a real server and database (see docs/FEATURE_PLAN.md):
# ROLE=server DATA_URL=... godot --headless --path . --script res://tests/accounts_test.gd -- --server
# ROLE=client godot --headless --path . --script res://tests/accounts_test.gd      (prints ACCOUNTS ok / FAIL)
# This server starts arena games at once and ends them with the only human in first place.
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


func _process(_d: float) -> bool:
	if net and net.is_server:
		for room: Dictionary in net.rooms.values():
			if room["public"] and room["state"] == null:
				room["auto_start"] = 0.0
			elif room["public"] and room["state"].phase != GameState.Phase.GAME_OVER:
				room["state"].rank.assign([1, 0, 2, 0])
				room["state"].phase = GameState.Phase.GAME_OVER
				net._broadcast.call_deferred(room, {"ok": true, "kind": "timeout", "seat": 0, "lives": 3, "action": {}, "events": []})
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
	eq(lucky["got"] > 0, true, "lucky throw")
	eq(prof.data["coins"], 700 + lucky["got"], "coins add up")
	prof.data["level"] = 2
	eq((await net.account("buy", "pawn_glass"))["got"], 1, "buys an item")
	eq(prof.owns("pawn_glass"), true, "owns it")
	eq((await net.account("buy", "pawn_maharaja"))["got"], 0, "premium is not sold for coins")
	eq((await net.account("nonsense")).has("error"), true, "unknown request")
	var before: int = prof.data["coins"]
	var lists := []
	net.game_result.connect(func(_r: Dictionary, _s: Dictionary) -> void: lists.append(prof.data["coins"]))
	main.start_arena(0)
	var t := Time.get_ticks_msec() + 15000
	while prof.data["online_wins"] == 0 and Time.get_ticks_msec() < t:
		await process_frame
	eq(prof.data["online_wins"], 1, "an arena win is counted")
	eq(lists, [before - 50], "entry fee taken at the start")
	eq(prof.data["coins"], before - 50 + 100, "prize paid by the server")
	net.leave()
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
	net.leave()
	await create_timer(1.0).timeout
	main.start_arena(0)
	await create_timer(3.0).timeout
	eq(prof.data["online_wins"], 3, "and the next match can start")
	net.leave()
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


func eq(a: Variant, b: Variant, what: String) -> void:
	if a != b:
		bad += 1
		print("FAIL ", what, ": got ", a, ", expected ", b)
	else:
		print("ok   ", what)
