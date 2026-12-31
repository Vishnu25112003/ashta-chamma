# godot --headless --path . --script res://tests/test_runner.gd
extends SceneTree

var passed := 0
var failed := 0

const TESTS := [
	"test_path_shape", "test_path_rotation", "test_safe_squares", "test_throw_values",
	"test_enter", "test_simple_move_ends_turn", "test_bonus_throw_collects", "test_three_bonus_cancels",
	"test_capture_gate", "test_capture", "test_no_capture_on_safe", "test_exact_home",
	"test_no_move_skips", "test_timeout_lives", "test_finish_and_game_over", "test_two_players",
	"test_snapshot_roundtrip", "test_bot_prefers_capture", "test_bot_full_game",
	"test_hold", "test_nobody_can_move", "test_profile_levels", "test_profile_arena_game", "test_profile_rewards", "test_profile_shop", "test_items", "test_lan_code", "test_account_data", "test_daily_tasks",
	"test_chests", "test_season_pass", "test_week", "test_lucky_miss", "test_level_looks",
]


func test_snapshot_roundtrip() -> bool:
	var g := new_game([0, 1, 2] as Array[int])
	g.apply_throw(0)
	g.apply_throw(2)
	g.has_captured[1] = true
	g.lives[2] = 1
	var bytes := var_to_bytes(g.to_dict())  # what the network does
	var h := GameState.from_dict(bytes_to_var(bytes))
	eq(h.to_dict(), g.to_dict(), "snapshot survives encode/decode")
	eq(h.legal_moves().size(), g.legal_moves().size(), "same legal moves after restore")
	return true


func test_hold() -> bool:
	var g := new_game()
	var c := BoardPath.cell(0, 5)
	var there := BoardPath.path(1).find(c)
	g.pawns[0][0] = 2
	g.pawns[1][0] = there
	eq(g.can_move(0, 0, 3), true, "one pawn can be cut")
	g.pawns[1][1] = there
	eq(g.can_move(0, 0, 3), false, "two pawns hold the square")
	eq(g.can_move(0, 0, 4), true, "others can pass")
	eq(g.can_move(1, 2, there), true, "their own third pawn may join")
	g.pawns[2][0] = BoardPath.path(2).find(BoardPath.cell(0, 6))  # an X square
	g.pawns[2][1] = g.pawns[2][0]
	eq(g.can_move(0, 0, 4), true, "X squares stay open for all")
	g.pawns[0].fill(BoardPath.LAST)
	g.pawns[0][0] = 2
	eq(has_event(g.apply_throw(3), "no_move"), true, "nothing else to move: the throw is lost")
	return true


func test_nobody_can_move() -> bool:
	var g := new_game([0, 2] as Array[int])
	g.pawns[0].fill(BoardPath.OUTER_LEN - 1)
	g.pawns[2].fill(BoardPath.OUTER_LEN - 1)
	g.pawns[2][0] = BoardPath.OUTER_LEN - 2
	eq(has_event(g.apply_throw(3), "inside_open"), false, "one pawn can still move")
	g.apply_throw(1)
	eq(has_event(g.move(0, 0), "inside_open"), true, "all wait at the locked inside: it opens")
	eq([g.has_captured[0], g.has_captured[2], g.can_move(0, 0, 1)], [true, true, true], "for everybody")
	return true


func test_bot_prefers_capture() -> bool:
	var g := new_game()
	var target := BoardPath.cell(0, 5)
	g.pawns[1][0] = BoardPath.path(1).find(target)
	g.pawns[0][0] = 2
	g.apply_throw(3)
	var m := GameBot.choose(g)
	eq(m["pawn"], 0, "bot picks the capturing pawn")
	return true


func test_bot_full_game() -> bool:
	var g := new_game()
	var steps := 0
	while g.phase != GameState.Phase.GAME_OVER and steps < 20000:
		steps += 1
		if g.phase == GameState.Phase.THROW:
			g.throw_cowries()
		else:
			var m := GameBot.choose(g)
			g.move(m["pawn"], m["roll_index"])
	eq(g.phase, GameState.Phase.GAME_OVER, "four bots finish a game (%d actions)" % steps)
	print("  bot game finished in %d actions" % steps)
	return true


func _initialize() -> void:
	for t: String in TESTS:
		if call(t) != true:
			failed += 1
			push_error("FAIL %s: did not finish (runtime error?)" % t)
	print("Results: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func fresh_profile() -> Node:
	var p: Node = load("res://scripts/meta/profile.gd").new()
	p.save_enabled = false
	p.data = p.defaults()
	return p


func test_profile_levels() -> bool:
	var p := fresh_profile()
	eq(p.xp_needed(1), 100, "level 1 needs 100 xp")
	eq(p.xp_needed(3), 200, "level 3 needs 200 xp")
	eq(p.game_xp(1, 2, false), 70, "1st + 2 captures")
	eq(p.game_xp(4, 0, false), 10, "4th place xp")
	eq(p.game_xp(1, 0, true), 30, "practice gives half")
	var reached: Array[int] = p.add_xp(260)
	eq(reached, [2, 3] as Array[int], "260 xp from level 1 reaches level 3")
	eq(p.data["xp"], 10, "leftover xp")
	eq(p.unlocks_at(3).has("Arena: Town Chaupal"), true, "level 3 unlocks Town Chaupal")
	p.free()
	return true


func test_profile_arena_game() -> bool:
	var p := fresh_profile()
	eq(p.prize(0, 1), 100, "village: the winner takes both fees")
	eq(p.prize(4, 1), 50000, "durbar prize")
	eq(p.prize(0, 2), 0, "2nd wins nothing")
	eq(p.prize(0, 0), 0, "out of lives wins nothing")
	eq(p.can_enter(1), false, "town locked at level 1")
	eq(p.can_enter(0), true, "village open")
	var r: Dictionary = p.record_game(1, 1, "arena", 0)
	eq(r["coins"], 100, "prize reported")
	eq(p.data["coins"], 500, "the server pays it, not the phone")
	eq(r["xp"], 65, "xp for win + capture")
	eq(fresh_profile().record_game(1, 0, "practice", 0)["coins"], 0, "practice wins no coins")
	eq([p.data["wins"], p.data["games"], p.data["streak"]], [1, 1, 1], "stats")
	p.record_game(4, 0, "practice")
	eq(p.data["streak"], 0, "streak broken")
	eq(p.data["coins"], 500, "practice pays no coins")
	p.data["coins"] = 10
	eq(p.can_enter(0), false, "cannot enter without coins")
	p.free()
	return true


func test_profile_rewards() -> bool:
	var p := fresh_profile()
	var day := 86400.0
	var t0 := 1000.0 * day + 43200.0
	eq(p.daily_status(t0)["coins"], 100, "first daily is 100")
	eq(p.claim_daily(t0), 100, "claim day 1")
	eq(p.claim_daily(t0 + 60), 0, "no second claim the same day")
	eq(p.claim_daily(t0 + day), 150, "day 2")
	eq(p.claim_daily(t0 + 3 * day), 100, "missed a day: back to day 1")
	eq(p.claim_gift(t0), 100, "gift ready at start")
	eq(p.claim_gift(t0 + 3600), 0, "gift waits 4 hours")
	eq(p.gift_seconds_left(t0 + 3600), 3 * 3600, "gift timer")
	eq(p.claim_lucky(12, t0), 500, "lucky ashta")
	eq(p.claim_lucky(12, t0 + 10), 0, "lucky once a day")
	p.data["coins"] = 0
	eq(p.claim_rescue(t0 + 10), 100, "rescue when broke")
	eq(p.claim_rescue(t0 + 20), 0, "rescue once a day")
	p.free()
	return true


func test_items() -> bool:
	var p: Node = load("res://scripts/meta/profile.gd").new()
	p.save_enabled = false
	p.data = p.defaults()
	p.data["level"] = 99
	p.data["coins"] = 999999
	var count := {}
	var ids := {}
	for it: Dictionary in p.ITEMS:
		ids[it["id"]] = true
		count[it["kind"]] = count.get(it["kind"], 0) + 1
		eq(ResourceLoader.exists("res://art/ui/items/%s.webp" % it["id"]), true, "card picture of " + it["id"])
		eq(ItemLooks.LOOKS.has(it["id"]) or ResourceLoader.exists(ItemLooks.DIR + it["id"] + ".webp"), true, "look of " + it["id"])
		if it.has("inr"):
			eq(it["inr"] >= 9 and it["inr"] <= 50, true, "legendary price is 9 to 50 rupees: " + it["id"])
			eq(not p.buy(it["id"]) and not p.owns(it["id"]) and p.data["coins"] == 999999, true, "premium is never sold for coins: " + it["id"])
	eq(ids.size(), p.ITEMS.size(), "item ids are unique")
	for kind in ["pawn", "cowrie", "cloth"]:
		for r in p.RARITIES.size():
			eq(p.ITEMS.any(func(it: Dictionary) -> bool: return it["kind"] == kind and p.rarity(it) == r), true, "%s has %s items" % [kind, p.RARITIES[r]])
	for sound in ["tap", "shake", "land", "step", "cut", "home", "bonus", "turn", "tick", "bad", "coin", "win", "lose", "levelup", "music_menu", "music_match"]:
		eq(ResourceLoader.exists("res://audio/%s.ogg" % sound), true, "sound " + sound)
	for bus in ["Music", "SFX"]:
		eq(AudioServer.get_bus_index(bus) > 0, true, "audio bus " + bus)
	for kind in ["pawn", "cowrie", "cloth"]:
		eq(count[kind] >= 15 and count[kind] <= 20, true, "15 to 20 items: " + kind)
	for id in ["pawn_glass", "pawn_brass", "pawn_marble", "cowrie_golden", "cowrie_rose", "cowrie_onyx", "cloth_indigo", "cloth_saffron", "cloth_emerald"]:
		eq(ids.has(id), true, "items from older saves still exist: " + id)
	p.free()
	return true


func test_account_data() -> bool:
	var p := fresh_profile()
	p.act("gift", null, 1.8e9 + 0.5)
	var back: Dictionary = p.merged(JSON.parse_string(JSON.stringify(p.data)))
	eq(back, p.data, "account data survives the database (the free coins timer too)")
	p.accept_backup({"level": 7, "coins": 999999, "owned": ["pawn_maharaja"], "avatar": 99, "wins": -5, "xp": "x",
		"name": "A very long name indeed", "equipped": {"pawn": "pawn_maharaja", "cloth": "cowrie_ivory"}})
	eq([p.data["coins"], p.data["owned"].size()], [600, 3], "a phone cannot give itself coins or items")
	eq([p.data["level"], p.data["avatar"], p.data["wins"], p.data["xp"]], [7, p.AVATARS - 1, 0, 0], "values are checked")
	eq([p.data["name"].length(), p.equipped("pawn"), p.equipped("cloth")], [16, "pawn_classic", "cloth_cream"], "name and equipped are checked")
	p.data["owned"].append("pawn_glass")
	p.equip("pawn_glass")
	var server := fresh_profile()
	server.data["coins"] = 42
	p.apply_account(server.server_part())
	eq([p.data["coins"], p.equipped("pawn"), p.data["linked"]], [42, "pawn_classic", true], "the server's coins and items win")
	eq(p.token().length(), 64, "token")
	server.free()
	p.free()
	return true


func test_daily_tasks() -> bool:
	var p := fresh_profile()
	var t: float = p.now()
	eq(p.act("task", "play", t)["got"], 0, "nothing to claim before playing")
	p.record_game(1, 2, "practice")
	p.record_game(2, 5, "friends")
	eq(p.tasks(t).map(func(k: Dictionary) -> int: return k["done"]), [2, 1, 3], "every mode counts; progress stops at the goal")
	var server := fresh_profile()
	server.accept_backup(p.backup())
	eq([server.act("task", "play", t)["got"], server.act("task", "win", t)["got"], server.act("task", "cut", t)["got"]], [50, 100, 50], "the server pays each task")
	eq([server.act("task", "win", t)["got"], server.act("task", "x", t)["got"], server.act("task", null, t)["got"]], [0, 0, 0], "once, and only real tasks")
	eq(server.data["coins"], 700, "coins added")
	p.apply_account(server.server_part())
	eq(p.tasks(t).any(func(k: Dictionary) -> bool: return k["ready"]), false, "the phone sees them as claimed")
	eq(p.tasks(t + 86400)[0]["done"], 0, "a new day starts from zero")
	eq(server.act("task", "win", t + 86400)["got"], 0, "yesterday's progress does not pay again")
	server.free()
	p.free()
	return true


func test_lan_code() -> bool:
	var net: GDScript = load("res://scripts/net/net.gd")
	for ip in ["192.168.0.1", "192.168.1.5", "192.168.255.255", "10.42.0.1", "172.16.9.77"]:
		for salt in [0, 1, 13, 14, 4000000000]:
			var code: String = net.lan_code(ip, salt)
			eq(code.length(), 4, "code length")
			var mine: String = ip.get_slice(".", 0) + "." + ip.get_slice(".", 1) + ".3.4"
			eq(net.lan_code_ip(code, mine), ip, "code leads back to the host")
	for bad in ["", "AB", "ABCDE", "AB1!", "IOIO"]:
		eq(net.lan_code_ip(bad, "192.168.1.2"), "", "bad code " + bad)
	eq(net.lan_code_ip("ABCD", ""), "", "no network")
	return true


func test_chests() -> bool:
	var p := fresh_profile()
	var t := 1.8e9
	for i in p.CHEST_SLOTS + 2:
		p.arena_rewards(0, 1, t)
	eq(p.data["chests"].size(), p.CHEST_SLOTS, "no more chests than places")
	p.arena_rewards(0, 2, t)
	eq(p.data["chests"].size(), p.CHEST_SLOTS, "a loser gets none")
	eq(p.act("chest_open", 0, t), {}, "still locked")
	eq(p.act("chest_open", 99, t), {}, "no such chest")
	eq(p.act("chest_open", "0", t), {}, "a bad argument is ignored")
	var coins: int = p.data["coins"]
	var got: Dictionary = p.act("chest_open", 0, t + p.CHESTS[0]["hours"] * 3600)
	eq(got["coins"] >= p.CHESTS[0]["coins"][0] and p.data["coins"] == coins + got["coins"], true, "opened when its time came")
	eq(p.data["chests"].size(), p.CHEST_SLOTS - 1, "and gone")
	p.data["gems"] = 0
	eq(p.act("chest_skip", 0, t), {}, "no gems, no early opening")
	p.data["gems"] = 50
	eq(p.act("chest_skip", 0, t).has("type"), true, "opened early")
	eq(p.data["chests"].size(), p.CHEST_SLOTS - 2, "early opening uses the chest up")
	return true


func test_season_pass() -> bool:
	var p := fresh_profile()
	var t := 1.8e9
	p.roll(t)
	eq(p.act("pass", [0, false], t), {}, "step 1 not reached")
	p.pass_add(p.PASS_STEP, t)
	eq(p.act("pass", [0, true], t), {}, "premium not bought")
	eq(p.act("pass", [0, false], t).get("coins", 0), p.PASS_FREE[0]["coins"], "free step 1")
	eq(p.act("pass", [0, false], t), {}, "only once")
	eq(p.act("pass", [-1, false], t), {}, "no such step")
	eq(p.act("pass", [0], t), {}, "a bad argument is ignored")
	p.roll(t + p.PASS_DAYS * 86400.0)
	eq([p.data["pass_points"], p.data["pass_free"].size()], [0, 0], "a new season starts empty")
	return true


func test_week() -> bool:
	var p := fresh_profile()
	var t := 1.8e9
	p.roll(t)
	p.arena_rewards(0, 1, t)
	p.arena_rewards(0, 2, t)
	eq(p.data["week_wins"], 1, "only wins count")
	p.roll(t + 7 * 86400.0)
	eq([p.data["week_wins"], p.data["last_wins"]], [0, 1], "a new week keeps last week's wins")
	eq(p.week_prize(1)["coins"] > p.week_prize(10)["coins"], true, "first gets more")
	eq(p.week_prize(51), {}, "place 51 gets nothing")
	eq(p.week_of(4 * 86400.0 - p.DAY_BIAS) - p.week_of(4 * 86400.0 - p.DAY_BIAS - 1), 1, "weeks start on Monday, midnight in India")
	return true


func test_lucky_miss() -> bool:
	var p := fresh_profile()
	var t := 1.8e9
	eq(p.act("lucky_again", null, t).has("error"), true, "no second throw before a miss")
	p.data["gems"] = p.LUCKY_AGAIN_GEMS
	eq(p.claim_lucky(2, t), 0, "two up is a miss")
	eq(p.lucky_again_ready(t), true, "try again")
	eq(p.act("lucky_again", null, t).has("ups"), true, "thrown again")
	eq(p.data["gems"], 0, "for gems")
	return true


func test_level_looks() -> bool:
	var p := fresh_profile()
	eq(p.AVATAR_LEVELS.size(), p.AVATARS, "a level for every avatar")
	eq([p.FRAMES.size(), p.FRAMES[0]["level"]], [15, 1], "15 frames, the first is free")
	eq([p.title_of(1), p.title_of(9), p.title_of(99)], ["Beginner", "Skilled", "Legend"], "titles")
	eq(p.PASS_FREE.size(), p.PASS_PAID.size(), "both pass tracks have the same steps")
	for r: Dictionary in p.PASS_FREE + p.PASS_PAID:
		eq(not r.has("item") or not p.item(r["item"]).is_empty(), true, "pass item exists")
	return true


func test_profile_shop() -> bool:
	var p := fresh_profile()
	eq(p.buy_block_reason("pawn_glass"), "Level 2", "level-locked item")
	p.data["level"] = 2
	eq(p.buy("pawn_glass"), true, "buy glass pawns")
	eq(p.data["coins"], 200, "price paid")
	eq(p.buy("pawn_glass"), false, "cannot buy twice")
	eq(p.equip("pawn_glass"), true, "equip owned")
	eq(p.equipped("pawn"), "pawn_glass", "equipped")
	eq(p.equip("cowrie_onyx"), false, "cannot equip unowned")
	p.free()
	return true


func eq(actual, expected, label: String) -> void:
	if actual == expected:
		passed += 1
	else:
		failed += 1
		push_error("FAIL %s: expected %s, got %s" % [label, expected, actual])


func has_event(res: Dictionary, type: String) -> bool:
	for e in res.get("events", []):
		if e["type"] == type:
			return true
	return false


## A game in which every pawn has already come onto its start square.
func new_game(seats: Array[int] = [0, 1, 2, 3]) -> GameState:
	var g := GameState.new(seats, 1)
	for s in seats:
		g.pawns[s].fill(0)
		g.has_entered[s] = true
	return g


func test_enter() -> bool:
	var g := GameState.new([0, 2] as Array[int], 1)
	eq(g.pawns[0], [-1, -1, -1, -1, -1, -1] as Array[int], "six pawns wait outside")
	eq(has_event(g.apply_throw(5), "no_move"), true, "a 5 does not bring in the first pawn")
	g.apply_throw(2)
	eq(g.current, 0, "nobody is in yet: turns pass")
	g.apply_throw(6)
	g.apply_throw(1)
	eq(g.legal_moves().map(func(m: Dictionary) -> Array: return [m["from"], m["to"], m["roll"]]), [[-1, 0, 1]], "only the 1 brings a pawn in, onto the start")
	g.move(0, 1)
	eq(g.pawns[0][0], 0, "in")
	g.move(0, 0)
	eq([g.pawns[0][0], g.current], [6, 2], "and the 6 moves it on")
	g.apply_throw(3)
	g.apply_throw(5)
	eq(g.legal_moves().any(func(m: Dictionary) -> bool: return m["from"] == -1), true, "later a 5 brings one in too")
	eq(g.legal_moves().size(), 2, "or moves the pawn on the board: a choice")
	eq(GameState.from_dict(g.to_dict()).entry_rolls(0), [1, 5], "the snapshot remembers it")
	eq(g.entry_rolls(2), [1], "each player needs their own first 1")
	g.pawns[0].fill(-1)
	eq([g.can_move(0, 0, 5), g.can_move(0, 0, 1), g.can_move(0, 0, 4)], [true, true, false], "all cut: 1 or 5 again")
	return true


func test_path_shape() -> bool:
	var p := BoardPath.path(0)
	eq(p.size(), 49, "path length")
	var uniq := {}
	for c in p:
		uniq[c] = true
	eq(uniq.size(), 49, "path visits every cell once")
	eq(p[0], Vector2i(3, 6), "start")
	eq(p[23], Vector2i(2, 6), "last outer: the square just before the start")
	eq(p[24], Vector2i(1, 5), "goes inside diagonally onto the X box")
	eq([p[28], p[32], p[36]], [Vector2i(1, 1), Vector2i(5, 1), Vector2i(5, 5)], "then the other three X boxes")
	eq(p[39], Vector2i(2, 5), "last middle: the whole ring is walked")
	eq([p[40], p[42], p[44], p[46]], [Vector2i(2, 4), Vector2i(2, 2), Vector2i(4, 2), Vector2i(4, 4)], "inner ring clockwise")
	eq(p[47], Vector2i(3, 4), "last inner: just below the centre")
	eq(p[48], Vector2i(3, 3), "centre")
	eq(p.size() - 1, BoardPath.LAST, "LAST is the centre")
	for s in 4:
		eq(BoardPath.is_safe(BoardPath.cell(s, BoardPath.OUTER_LEN)), true, "seat %d enters on an X box" % s)
		var g := new_game()
		g.pawns[s][0] = BoardPath.OUTER_LEN - 1
		eq(g.can_move(s, 0, 1), false, "seat %d waits outside without a capture" % s)
		g.has_captured[s] = true
		eq(g.can_move(s, 0, 1), true, "seat %d: one point crosses onto the X box" % s)
	var adjacent := true
	for i in range(1, p.size()):
		var d: Vector2i = p[i] - p[i - 1]
		if i != BoardPath.OUTER_LEN and absi(d.x) + absi(d.y) != 1:
			adjacent = false
	eq(adjacent, true, "every other step is to a neighbouring cell, the last one too")
	return true


func test_path_rotation() -> bool:
	eq(BoardPath.cell(1, 0), Vector2i(6, 3), "seat 1 start (right)")
	eq(BoardPath.cell(2, 0), Vector2i(3, 0), "seat 2 start (top)")
	eq(BoardPath.cell(3, 0), Vector2i(0, 3), "seat 3 start (left)")
	eq(BoardPath.cell(1, BoardPath.LAST), Vector2i(3, 3), "seat 1 ends in centre")
	eq(BoardPath.cell(1, 1), Vector2i(6, 2), "seat 1 moves anti-clockwise (up)")
	return true


func test_safe_squares() -> bool:
	eq(BoardPath.SAFE.size(), 9, "nine safe squares")
	for s in 4:
		eq(BoardPath.is_safe(BoardPath.cell(s, 0)), true, "start %d safe" % s)
	return true


func test_throw_values() -> bool:
	eq(GameRules.throw_value(0), 12, "all down = Ashta 12")
	eq(GameRules.throw_value(6), 6, "all up = 6")
	eq(GameRules.throw_value(2), 2, "two up = 2")
	eq(GameRules.is_bonus(0), true, "Ashta bonus")
	eq(GameRules.is_bonus(6), true, "all up bonus")
	eq(GameRules.is_bonus(4), false, "4 no bonus")
	return true


func test_simple_move_ends_turn() -> bool:
	var g := new_game()
	g.apply_throw(2)
	eq(g.phase, GameState.Phase.MOVE, "move phase after 2")
	var res := g.move(0, 0)
	eq(res["ok"], true, "move ok")
	eq(g.pawns[0][0], 2, "pawn advanced")
	eq(g.current, 1, "turn passes anti-clockwise to seat 1")
	eq(g.phase, GameState.Phase.THROW, "next player throws")
	return true


func test_bonus_throw_collects() -> bool:
	var g := new_game()
	g.apply_throw(0)  # Ashta
	eq(g.phase, GameState.Phase.THROW, "throw again after Ashta")
	g.apply_throw(1)
	eq(g.rolls, [12, 1] as Array[int], "both throws kept")
	g.move(0, 0)  # spend 12
	eq(g.current, 0, "still my turn with a throw left")
	g.move(1, 0)  # spend 1 on another pawn
	eq(g.current, 1, "turn passes after spending all")
	return true


func test_three_bonus_cancels() -> bool:
	var g := new_game()
	g.apply_throw(6)
	g.apply_throw(0)
	var res := g.apply_throw(6)
	eq(has_event(res, "cancelled"), true, "third bonus cancels")
	eq(g.current, 1, "turn passed")
	eq(g.pawns[0], [0, 0, 0, 0, 0, 0] as Array[int], "nothing moved")
	return true


func test_capture_gate() -> bool:
	var g := new_game()
	g.pawns[0][0] = 21
	g.phase = GameState.Phase.MOVE
	g.rolls = [3] as Array[int]
	eq(g.can_move(0, 0, 3), false, "cannot enter middle ring without a capture")
	eq(g.can_move(0, 0, 1), true, "can still move within the outer ring")
	g.has_captured[0] = true
	eq(g.can_move(0, 0, 3), true, "gate opens after a capture")
	return true


func test_capture() -> bool:
	var g := new_game()
	# seat 0 index 4 = (6,5). Put seat 1's pawn on that cell: seat 1 index 22 = rotate? find it.
	var target := BoardPath.cell(0, 4)
	var idx1 := BoardPath.path(1).find(target)
	g.pawns[1][0] = idx1
	g.pawns[0][0] = 1
	g.apply_throw(3)
	var res := g.move(0, 0)
	eq(res["captured"].size(), 1, "captured one pawn")
	eq(g.pawns[1][0], GameState.OUTSIDE, "captured pawn goes outside")
	eq(g.has_captured[0], true, "gate opened")
	eq(g.phase, GameState.Phase.THROW, "capture earns a throw")
	eq(g.current, 0, "same player throws again")
	return true


func test_no_capture_on_safe() -> bool:
	var g := new_game()
	var target := Vector2i(5, 5)  # middle-ring corner (safe)
	g.has_captured[0] = true
	g.has_captured[1] = true
	g.pawns[1][0] = BoardPath.path(1).find(target)
	g.pawns[0][0] = BoardPath.path(0).find(target) - 2
	g.apply_throw(2)
	var res := g.move(0, 0)
	eq(res["captured"].size(), 0, "no capture on safe square")
	return true


func test_exact_home() -> bool:
	var g := new_game()
	g.has_captured[0] = true
	g.pawns[0][0] = BoardPath.LAST - 2
	eq(g.can_move(0, 0, 3), false, "overshooting the centre is not allowed")
	eq(g.can_move(0, 0, 2), true, "exact throw reaches the centre")
	g.apply_throw(2)
	var res := g.move(0, 0)
	eq(res["home"], true, "pawn home")
	eq(g.phase, GameState.Phase.THROW, "reaching home earns a throw")
	eq(g.current, 0, "same player")
	return true


func test_no_move_skips() -> bool:
	var g := new_game()
	for p in 6:
		g.pawns[0][p] = 22  # gate locked, 3 can't be used
	var res := g.apply_throw(3)
	eq(has_event(res, "no_move"), true, "no move event")
	eq(g.current, 1, "turn skipped")
	eq(g.lives[0], 3, "no life lost for having no move")
	return true


func test_timeout_lives() -> bool:
	var g := new_game([0, 2] as Array[int])
	for i in 2:
		g.current = 0
		g.phase = GameState.Phase.THROW
		g.timeout()
	eq(g.lives[0], 1, "two lives lost")
	eq(g.is_out[0], false, "still in")
	g.current = 0
	g.phase = GameState.Phase.THROW
	g.rolls.clear()
	var res := g.timeout()
	eq(g.is_out[0], true, "out after three timeouts")
	eq(g.pawns[0][0], GameState.REMOVED, "pawns removed")
	eq(has_event(res, "game_over"), true, "only one player left -> game over")
	eq(g.rank[2], 1, "remaining player ranked")
	return true


func test_finish_and_game_over() -> bool:
	var g := new_game([0, 1, 2] as Array[int])
	g.has_captured[0] = true
	g.pawns[0] = [BoardPath.LAST, BoardPath.LAST, BoardPath.LAST, BoardPath.LAST, BoardPath.LAST, BoardPath.LAST - 1] as Array[int]
	g.apply_throw(1)
	var res := g.move(5, 0)
	eq(has_event(res, "finished"), true, "finished event")
	eq(g.rank[0], 1, "first place")
	eq(g.current, 1, "turn passes on")
	eq(g.phase, GameState.Phase.THROW, "game continues for others")
	# seat 1 throws; then seat 2; seat 0 must be skipped.
	g.apply_throw(1)
	g.move(0, 0)
	eq(g.current, 2, "seat 2")
	g.apply_throw(1)
	g.move(0, 0)
	eq(g.current, 1, "winner is skipped")
	return true


func test_two_players() -> bool:
	var g := new_game([0, 2] as Array[int])
	g.apply_throw(1)
	g.move(0, 0)
	eq(g.current, 2, "two players sit opposite")
	return true
