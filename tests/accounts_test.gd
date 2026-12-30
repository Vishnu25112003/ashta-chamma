# Accounts, coins and the leaderboard against a real server and database (see docs/FEATURE_PLAN.md):
# ROLE=server DATA_URL=... godot --headless --path . --script res://tests/accounts_test.gd -- --server
# ROLE=client godot --headless --path . --script res://tests/accounts_test.gd      (prints ACCOUNTS ok / FAIL)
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
	eq(lucky["got"] > 0, true, "lucky throw")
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


func eq(a: Variant, b: Variant, what: String) -> void:
	if a != b:
		bad += 1
		print("FAIL ", what, ": got ", a, ", expected ", b)
	else:
		print("ok   ", what)
