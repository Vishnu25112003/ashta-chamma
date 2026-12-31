extends Node
## Player progress (autoload "Profile"): name, avatar, level and XP, coins, stats, owned / equipped
## items, daily rewards and settings. Saved on this device. Once the phone has reached the game server
## ("linked"), the server decides the SERVER_KEYS and this is only a copy of them (see accounts.gd).
## Rules and numbers live here as plain functions so tests can check them without a UI.
## Times are unix seconds; "day" = calendar day in India. Functions that depend on time take `now`.

signal changed

const SAVE_PATH := "user://profile.cfg"
const START_COINS := 500
const AVATARS := 12

## Online quick-match arenas for ARENA_SEATS players. The winner takes the pot (all entry fees).
const ARENAS: Array[Dictionary] = [
	{"name": "Village Courtyard", "level": 1, "fee": 50, "felt": "#8e1f1a", "room": "#b98a5e"},
	{"name": "Town Chaupal", "level": 3, "fee": 200, "felt": "#1f5a8e", "room": "#a8b0a0"},
	{"name": "Temple Mandapam", "level": 6, "fee": 1000, "felt": "#7a5a12", "room": "#d6b77a"},
	{"name": "Haveli Hall", "level": 10, "fee": 5000, "felt": "#1d6b4a", "room": "#c78f7a"},
	{"name": "Royal Durbar", "level": 15, "fee": 25000, "felt": "#5b1f7a", "room": "#e0c27a"},
]
const ARENA_SEATS := 2   # two players: about 12 minutes; four took 40

const XP_BY_RANK: Array[int] = [0, 60, 40, 25]   # index = rank; others get XP_OTHER
const XP_OTHER := 10
const XP_PER_CAPTURE := 5

const DAILY_COINS: Array[int] = [100, 150, 200, 300, 400, 500, 1000]
const GIFT_COINS := 100
const GIFT_SECONDS := 4 * 3600
## Daily tasks, counted in every mode. key = what record_game() counts.
const TASKS: Array[Dictionary] = [
	{"id": "play", "text": "Play 2 games", "key": "task_games", "goal": 2, "coins": 50},
	{"id": "win", "text": "Win 1 game", "key": "task_wins", "goal": 1, "coins": 100},
	{"id": "cut", "text": "Capture 3 pawns", "key": "task_captures", "goal": 3, "coins": 50},
]
const LUCKY_COINS := {1: 25, 2: 0, 3: 100, 4: 200, 8: 500}  # by throw value; 2 up is a miss
const LUCKY_AGAIN_GEMS := 5  # one more throw after a miss
const START_GEMS := 20
const DAILY_GEMS: Array[int] = [0, 0, 5, 0, 0, 0, 20]

## Chests: won in arenas, never sold. coins / gems = least and most; item = chance of an item for coins.
const CHEST_SLOTS := 4
const CHESTS: Array[Dictionary] = [
	{"name": "Wooden Chest", "hours": 1, "coins": [50, 120], "gems": [0, 2], "item": 0.05},
	{"name": "Silver Chest", "hours": 3, "coins": [150, 400], "gems": [1, 4], "item": 0.10},
	{"name": "Golden Chest", "hours": 8, "coins": [500, 1500], "gems": [3, 8], "item": 0.15},
]
const ARENA_CHEST: Array[int] = [0, 0, 1, 1, 2]
const CHEST_GEMS_PER_HOUR := 2  # opens it early

## Season pass: the same for everyone, a new one every PASS_DAYS. Rewards per step.
const PASS_DAYS := 30
const PASS_STEP := 100
const PASS_WIN := 30
const PASS_LOSS := 15
const PASS_TASK := 20
const PASS_DAILY := 10
const PASS_FREE: Array[Dictionary] = [
	{"coins": 100}, {"gems": 2}, {"coins": 150}, {"coins": 200}, {"gems": 5}, {"coins": 250}, {"gems": 3}, {"coins": 300},
	{"coins": 350}, {"gems": 10}, {"coins": 400}, {"gems": 5}, {"coins": 500}, {"coins": 600}, {"gems": 20},
]
const PASS_PAID: Array[Dictionary] = [
	{"coins": 500}, {"gems": 10}, {"coins": 600}, {"gems": 15}, {"item": "cowrie_lotus"}, {"coins": 800}, {"gems": 20}, {"coins": 1000},
	{"gems": 25}, {"item": "cloth_mughal"}, {"coins": 1500}, {"gems": 30}, {"coins": 2000}, {"gems": 50}, {"item": "pawn_lapis"},
]
const PASS_ITEM_COINS := 1000  # instead of an item that is already owned
const PASS_INR := 149

## Weekly world ranking prizes: up to this place, coins, gems. A week starts on Monday (India).
const WEEK_PRIZES: Array[Dictionary] = [
	{"to": 1, "coins": 2000, "gems": 50}, {"to": 2, "coins": 1000, "gems": 30},
	{"to": 10, "coins": 500, "gems": 15}, {"to": 50, "coins": 200, "gems": 5},
]

const FRIENDS_MAX := 50
const FRIEND_GIFT := 20
const FRIEND_GIFTS_A_DAY := 10
const REFER_COINS := 200
const REFER_GEMS := 10

## Portrait frames by level (drawn by FrameRing) and the level that opens each portrait.
const FRAMES: Array[Dictionary] = [
	{"name": "Brass", "level": 1}, {"name": "Ruby", "level": 1}, {"name": "Leaf", "level": 2}, {"name": "Sky", "level": 3},
	{"name": "Beads", "level": 4}, {"name": "Marigold", "level": 5}, {"name": "Silver", "level": 6}, {"name": "Cowrie", "level": 8},
	{"name": "Lotus", "level": 10}, {"name": "Emerald", "level": 12}, {"name": "Sun", "level": 14}, {"name": "Peacock", "level": 16},
	{"name": "Temple", "level": 20}, {"name": "Royal", "level": 25}, {"name": "Maharaja", "level": 30},
]
const AVATAR_LEVELS: Array[int] = [1, 1, 1, 1, 1, 1, 2, 4, 6, 8, 10, 12]
const TITLES := {1: "Beginner", 3: "Player", 6: "Skilled", 10: "Expert", 15: "Master", 20: "Grand Master", 30: "Legend"}
const RESCUE_COINS := 100
const RESCUE_BELOW := 50

## Collection. kind: pawn / cowrie / cloth. First of each kind is free and owned from the start.
## "price" = coins, from "level" on. "inr" = premium: sold for money only (rupees). How they look: ItemLooks.
## Saves store the ids, so never rename or remove one.
const ITEMS: Array[Dictionary] = [
	{"id": "pawn_classic", "kind": "pawn", "name": "Classic", "level": 1, "price": 0},
	{"id": "pawn_glass", "kind": "pawn", "name": "Glass", "level": 2, "price": 300},
	{"id": "pawn_rosewood", "kind": "pawn", "name": "Rosewood", "level": 3, "price": 600},
	{"id": "pawn_brass", "kind": "pawn", "name": "Brass Lamp", "level": 5, "price": 1500},
	{"id": "pawn_clay", "kind": "pawn", "name": "Crackle Clay", "level": 6, "price": 2200},
	{"id": "pawn_marble", "kind": "pawn", "name": "Marble", "level": 8, "price": 4000},
	{"id": "pawn_silver", "kind": "pawn", "name": "Hammered", "level": 9, "price": 5000},
	{"id": "pawn_pearl", "kind": "pawn", "name": "Pearl", "level": 10, "price": 6500},
	{"id": "pawn_temple", "kind": "pawn", "name": "Temple", "level": 11, "price": 8000},
	{"id": "pawn_lotus", "kind": "pawn", "name": "Lotus", "level": 13, "price": 11000},
	{"id": "pawn_jade", "kind": "pawn", "name": "Jade", "level": 15, "price": 15000},
	{"id": "pawn_royal", "kind": "pawn", "name": "Royal Crown", "level": 1, "price": 0, "inr": 9},
	{"id": "pawn_filigree", "kind": "pawn", "name": "Filigree", "level": 1, "price": 0, "inr": 19},
	{"id": "pawn_peacock", "kind": "pawn", "name": "Peacock", "level": 1, "price": 0, "inr": 29},
	{"id": "pawn_lapis", "kind": "pawn", "name": "Lapis King", "level": 1, "price": 0, "inr": 39},
	{"id": "pawn_maharaja", "kind": "pawn", "name": "Maharaja", "level": 1, "price": 0, "inr": 49},
	{"id": "cowrie_ivory", "kind": "cowrie", "name": "Ivory", "level": 1, "price": 0},
	{"id": "cowrie_tiger", "kind": "cowrie", "name": "Tiger", "level": 2, "price": 400},
	{"id": "cowrie_zebra", "kind": "cowrie", "name": "Zebra", "level": 3, "price": 700},
	{"id": "cowrie_golden", "kind": "cowrie", "name": "Golden", "level": 4, "price": 1000},
	{"id": "cowrie_pearl", "kind": "cowrie", "name": "Pearl", "level": 6, "price": 1800},
	{"id": "cowrie_rose", "kind": "cowrie", "name": "Rose", "level": 7, "price": 2500},
	{"id": "cowrie_marble", "kind": "cowrie", "name": "Marble", "level": 8, "price": 3200},
	{"id": "cowrie_jade", "kind": "cowrie", "name": "Jade", "level": 9, "price": 4500},
	{"id": "cowrie_copper", "kind": "cowrie", "name": "Copper", "level": 10, "price": 6000},
	{"id": "cowrie_silver", "kind": "cowrie", "name": "Silver", "level": 11, "price": 7000},
	{"id": "cowrie_onyx", "kind": "cowrie", "name": "Onyx", "level": 12, "price": 8000},
	{"id": "cowrie_lapis", "kind": "cowrie", "name": "Lapis", "level": 1, "price": 0, "inr": 9},
	{"id": "cowrie_lotus", "kind": "cowrie", "name": "Lotus Print", "level": 1, "price": 0, "inr": 19},
	{"id": "cowrie_peacock", "kind": "cowrie", "name": "Peacock", "level": 1, "price": 0, "inr": 29},
	{"id": "cowrie_filigree", "kind": "cowrie", "name": "Filigree", "level": 1, "price": 0, "inr": 39},
	{"id": "cowrie_gold24", "kind": "cowrie", "name": "Pure Gold", "level": 1, "price": 0, "inr": 49},
	{"id": "cloth_cream", "kind": "cloth", "name": "Cream", "level": 1, "price": 0},
	{"id": "cloth_kalamkari", "kind": "cloth", "name": "Kalamkari", "level": 2, "price": 500},
	{"id": "cloth_indigo", "kind": "cloth", "name": "Indigo", "level": 3, "price": 800},
	{"id": "cloth_bandhani", "kind": "cloth", "name": "Bandhani", "level": 4, "price": 1200},
	{"id": "cloth_warli", "kind": "cloth", "name": "Warli", "level": 5, "price": 1600},
	{"id": "cloth_saffron", "kind": "cloth", "name": "Saffron", "level": 6, "price": 2000},
	{"id": "cloth_phulkari", "kind": "cloth", "name": "Phulkari", "level": 7, "price": 2800},
	{"id": "cloth_kanchi", "kind": "cloth", "name": "Kanchi Silk", "level": 8, "price": 3800},
	{"id": "cloth_emerald", "kind": "cloth", "name": "Emerald", "level": 9, "price": 5000},
	{"id": "cloth_ikat", "kind": "cloth", "name": "Ikat", "level": 10, "price": 6000},
	{"id": "cloth_ajrakh", "kind": "cloth", "name": "Ajrakh", "level": 12, "price": 8500},
	{"id": "cloth_madhubani", "kind": "cloth", "name": "Madhubani", "level": 1, "price": 0, "inr": 9},
	{"id": "cloth_mughal", "kind": "cloth", "name": "Mughal", "level": 1, "price": 0, "inr": 19},
	{"id": "cloth_royal", "kind": "cloth", "name": "Royal Velvet", "level": 1, "price": 0, "inr": 29},
	{"id": "cloth_night", "kind": "cloth", "name": "Peacock Night", "level": 1, "price": 0, "inr": 39},
	{"id": "cloth_brocade", "kind": "cloth", "name": "Gold Brocade", "level": 1, "price": 0, "inr": 49},
]

## Decided by the server once linked.
const SERVER_KEYS: Array[String] = ["coins", "best_coins", "owned", "daily_day", "daily_streak", "gift_at", "lucky_day", "rescue_day", "tasks_day", "tasks_claimed",
	"gems", "lucky_lost", "chests", "pass_season", "pass_points", "pass_free", "pass_paid", "pass_premium",
	"week", "week_wins", "last_week", "last_wins", "week_paid", "won_coins", "referred"]
## Kept by the server for itself: other players' ids and who got what.
const HIDDEN_KEYS: Array[String] = ["friends", "requests", "gifts", "gift_sent", "gift_day", "gift_count", "refer_paid", "refer_count"]
## Decided on the phone (offline games count too); the server keeps a backup. Never rank players by these.
const PHONE_KEYS: Array[String] = ["name", "avatar", "level", "xp", "games", "wins", "podiums", "captures", "streak", "best_streak", "equipped",
	"task_day", "task_games", "task_wins", "task_captures", "frame", "country"]
const DAY_BIAS := 330 * 60  # the day changes at midnight in India for everyone: phones and server must agree

const RARITIES: Array[String] = ["Common", "Rare", "Epic", "Legendary"]

## Coin packs for money (rupees), better value as they grow.
const COIN_PACKS: Array[Dictionary] = [
	{"coins": 1000, "inr": 29}, {"coins": 3000, "inr": 79}, {"coins": 6000, "inr": 149},
	{"coins": 13000, "inr": 299}, {"coins": 32000, "inr": 699}, {"coins": 75000, "inr": 1499},
]

const GEM_PACKS: Array[Dictionary] = [
	{"gems": 80, "inr": 49}, {"gems": 180, "inr": 99}, {"gems": 400, "inr": 199},
]
## Special offers for money, one each week in turn.
const OFFERS: Array[Dictionary] = [
	{"name": "Village Bundle", "inr": 99, "rewards": [{"coins": 5000}, {"gems": 60}]},
	{"name": "Temple Bundle", "inr": 199, "rewards": [{"coins": 10000}, {"gems": 100}, {"item": "cowrie_lapis"}]},
	{"name": "Royal Bundle", "inr": 299, "rewards": [{"coins": 15000}, {"gems": 150}, {"item": "cloth_royal"}]},
]

var data := {}
var save_enabled := true  # tests turn this off
var clock_offset := 0.0   # server time minus this phone's time


func _ready() -> void:
	for a in OS.get_cmdline_args():
		if a == "--script" or a == "-s":
			save_enabled = false  # script runs (tests) start fresh and never touch the player's save
			data = defaults()
			return
	load_profile()


static func defaults() -> Dictionary:
	return {
		"name": "", "avatar": 0, "level": 1, "xp": 0, "coins": START_COINS,
		"games": 0, "wins": 0, "podiums": 0, "captures": 0, "streak": 0, "best_streak": 0,
		"best_coins": START_COINS,
		"owned": ["pawn_classic", "cowrie_ivory", "cloth_cream"],
		"equipped": {"pawn": "pawn_classic", "cowrie": "cowrie_ivory", "cloth": "cloth_cream"},
		"daily_day": -1, "daily_streak": 0, "gift_at": 0, "lucky_day": -1, "rescue_day": -1,
		"tasks_day": -1, "tasks_claimed": [],  # paid on this day
		"task_day": -1, "task_games": 0, "task_wins": 0, "task_captures": 0,  # progress on this day
		"arena": 0, "online_wins": 0,
		"gems": START_GEMS, "lucky_lost": false, "chests": [],  # chests: {type, at = when it can be opened}
		"pass_season": -1, "pass_points": 0, "pass_free": [], "pass_paid": [], "pass_premium": -1,  # paid season
		"week": -1, "week_wins": 0, "last_week": -1, "last_wins": 0, "week_paid": -1, "won_coins": 0,
		"frame": 0, "country": "", "referred": "",
		"friends": [], "requests": [], "gifts": [], "gift_sent": {}, "gift_day": -1, "gift_count": 0, "refer_paid": false, "refer_count": 0,
		"account": "", "google": false,  # which server account this progress belongs to; signed in with Google?
		"token": "", "linked": false,  # the secret that opens this account; has the server answered yet?
		"settings": {"graphics": "auto", "sound": true, "music": true, "vibration": true},
	}


func load_profile() -> void:
	var cf := ConfigFile.new()
	var saved: Variant = cf.get_value("profile", "data", {}) if cf.load(SAVE_PATH) == OK else {}
	data = merged(saved if saved is Dictionary else {})
	var region := OS.get_locale().get_slice("_", 1).left(2)
	if data["country"] == "" and region.length() == 2 and region.to_upper() == region:
		data["country"] = region


## Defaults overlaid with saved values of the right type. (JSON has no whole numbers, so floats are
## accepted for them.)
static func merged(saved: Dictionary) -> Dictionary:
	var out := defaults()
	for k: String in saved:
		if out.has(k):
			if typeof(out[k]) == TYPE_INT and typeof(saved[k]) == TYPE_FLOAT:
				out[k] = int(saved[k])
			elif typeof(saved[k]) == typeof(out[k]):
				out[k] = saved[k]
	if not out["settings"].has("graphics"):
		out["settings"] = defaults()["settings"]
	return out


func save() -> void:
	changed.emit()
	if not save_enabled:
		return
	var cf := ConfigFile.new()
	cf.set_value("profile", "data", data)
	cf.save(SAVE_PATH)


# ---------------------------------------------------------------- account (see accounts.gd)

func _part(keys: Array[String]) -> Dictionary:
	var out := {}
	for k in keys:
		out[k] = data[k]
	return out


func backup() -> Dictionary:
	var out := _part(PHONE_KEYS)
	out["account"] = data["account"]  # the server ignores progress that belongs to another account
	return out


## Server: the stored progress, for a phone that has just signed in to this account.
func phone_part() -> Dictionary:
	return _part(PHONE_KEYS)


func server_part() -> Dictionary:
	return _part(SERVER_KEYS)


## Server: what is stored in the database.
func cloud_data() -> Dictionary:
	return _part(SERVER_KEYS + PHONE_KEYS + HIDDEN_KEYS)


## Server: takes over what the phone decides. The phone can send anything, so check every value.
func accept_backup(b: Dictionary) -> void:
	for k in PHONE_KEYS:
		if typeof(data[k]) == TYPE_INT and typeof(b.get(k)) == TYPE_INT:
			data[k] = clampi(b[k], 0, 1_000_000_000)
	data["avatar"] = mini(data["avatar"], AVATARS - 1)
	data["level"] = clampi(data["level"], 1, 999)
	if data["frame"] >= FRAMES.size() or data["level"] < FRAMES[data["frame"]]["level"]:
		data["frame"] = 0
	var c: Variant = b.get("country")
	if c is String and (c == "" or (c.length() == 2 and c.to_upper() == c and c.is_valid_identifier())):
		data["country"] = c
	if b.get("name") is String:
		data["name"] = b["name"].strip_edges().left(16)
	if b.get("equipped") is Dictionary:
		for kind: String in data["equipped"]:
			var id: Variant = b["equipped"].get(kind)
			if id is String and owns(id) and item(id)["kind"] == kind:
				data["equipped"][kind] = id


## Phone: takes over what the server decides.
func apply_account(a: Dictionary) -> void:
	for k: String in SERVER_KEYS + (["online_wins"] as Array[String]):
		if typeof(a.get(k)) == typeof(data[k]):
			data[k] = a[k]
	if a.get("backup") is Dictionary:  # signed in to an account that has its own progress
		var b := merged(a["backup"])
		for k in PHONE_KEYS:
			data[k] = b[k]
	if a.get("id") is String and (a.has("backup") or data["account"] == ""):
		data["account"] = a["id"]
	data["google"] = a.get("google", false) == true
	clock_offset = float(a.get("now", now())) - Time.get_unix_time_from_system()
	for kind: String in data["equipped"]:
		if not owns(data["equipped"][kind]):
			data["equipped"][kind] = defaults()["equipped"][kind]
	data["linked"] = true
	save()


## The secret that opens this player's account, made on first use.
func token() -> String:
	if data["token"] == "":
		data["token"] = Crypto.new().generate_random_bytes(32).hex_encode()
		save()
	return data["token"]


## Everything that gives or spends coins outside a game. Runs on the server for linked players, else here.
func act(op: String, arg: Variant, t: float) -> Dictionary:
	roll(t)
	match op:
		"daily":
			var gems: int = DAILY_GEMS[daily_status(t)["day"]]
			var coins := claim_daily(t)
			return {"got": coins, "gems": gems if coins > 0 else 0}
		"gift":
			var got := claim_gift(t)
			return {"got": got} if got > 0 else {"got": claim_rescue(t), "rescue": true}
		"lucky", "lucky_again":
			if op == "lucky_again":
				if not lucky_again_ready(t) or not spend_gems(LUCKY_AGAIN_GEMS):
					return {"error": "You can't throw again now"}
				data["lucky_day"] = -1
			elif not lucky_ready(t):
				return {"got": 0}
			var ups := 0
			for i in GameRules.COWRIES:
				ups += randi() % 2
			return {"ups": ups, "got": claim_lucky(8 if ups == 0 else ups, t)}
		"task":
			return {"got": claim_task(arg, t) if arg is String else 0}
		"chest_open":
			return open_chest(arg, t) if arg is int else {}
		"chest_skip":
			return skip_chest(arg, t) if arg is int else {}
		"pass":
			return claim_pass(arg[0], arg[1], t) if arg is Array and arg.size() == 2 and arg[0] is int and arg[1] is bool else {}
		"buy":
			return {"got": 1 if arg is String and buy(arg) else 0}
	return {"error": "Please update the game"}


# ---------------------------------------------------------------- levels and XP

static func xp_needed(level: int) -> int:
	return 100 + 50 * (level - 1)


## XP for one finished game. practice = vs Computer / Pass & Play (half XP).
static func game_xp(rank: int, captures: int, practice: bool) -> int:
	var xp := XP_BY_RANK[rank] if rank >= 1 and rank <= 3 else XP_OTHER
	xp += XP_PER_CAPTURE * captures
	return xp / 2 if practice else xp


## Adds XP; returns the new levels reached (empty if none).
func add_xp(amount: int) -> Array[int]:
	var reached: Array[int] = []
	data["xp"] += amount
	while data["xp"] >= xp_needed(data["level"]):
		data["xp"] -= xp_needed(data["level"])
		data["level"] += 1
		reached.append(data["level"])
	return reached


## What becomes available at exactly this level: arena names and item names.
static func unlocks_at(level: int) -> Array[String]:
	var out: Array[String] = []
	for a: Dictionary in ARENAS:
		if a["level"] == level:
			out.append("Arena: " + a["name"])
	for it: Dictionary in ITEMS:
		if it["level"] == level and it["price"] > 0:
			out.append("%s %s" % [it["name"], {"pawn": "pawns", "cowrie": "cowries", "cloth": "map"}[it["kind"]]])
	for f: Dictionary in FRAMES:
		if f["level"] == level and level > 1:
			out.append(f["name"] + " frame")
	if level > 1 and AVATAR_LEVELS.has(level):
		out.append("New avatar")
	return out


# ---------------------------------------------------------------- arenas and coins

static func prize(arena: int, rank: int) -> int:
	return ARENAS[arena]["fee"] * ARENA_SEATS if rank == 1 else 0


func arena_unlocked(arena: int) -> bool:
	return data["level"] >= ARENAS[arena]["level"]


func can_enter(arena: int) -> bool:
	return arena_unlocked(arena) and data["coins"] >= ARENAS[arena]["fee"]


func add_coins(n: int) -> void:
	data["coins"] = maxi(0, data["coins"] + n)
	data["best_coins"] = maxi(data["best_coins"], data["coins"])
	save()


## Records a finished game. mode: "arena" (fee paid, prize by rank), "friends" (full XP, no coins),
## "practice" (vs Computer / Pass & Play: half XP), "training" (arena against a computer: the same). Returns what was earned, for the results screen.
## The coins are only reported: the server has already paid them (accounts.gd).
func record_game(rank: int, captures: int, mode: String, arena := 0) -> Dictionary:
	var coins := prize(arena, rank) if mode == "arena" else 0
	var xp := game_xp(rank, captures, mode in ["practice", "training"])
	var level_before: int = data["level"]
	var xp_before: int = data["xp"]
	data["games"] += 1
	data["captures"] += captures
	var today := day_of(now())
	if data["task_day"] != today:
		data["task_day"] = today
		for task: Dictionary in TASKS:
			data[task["key"]] = 0
	data["task_games"] += 1
	data["task_wins"] += 1 if rank == 1 else 0
	data["task_captures"] += captures
	if rank == 1:
		data["wins"] += 1
		data["streak"] += 1
		data["best_streak"] = maxi(data["best_streak"], data["streak"])
	else:
		data["streak"] = 0
	if rank >= 1 and rank <= 3:
		data["podiums"] += 1
	var levels := add_xp(xp)
	save()
	var unlocks: Array[String] = []
	for l in levels:
		unlocks.append_array(unlocks_at(l))
	return {"pass": (PASS_WIN if rank == 1 else PASS_LOSS) if mode == "arena" else 0,
		"coins": coins, "xp": xp, "levels": levels, "unlocks": unlocks,
		"level_before": level_before, "xp_before": xp_before}


# ---------------------------------------------------------------- rewards

static func day_of(unix: float) -> int:
	return floori((unix + DAY_BIAS) / 86400.0)


func now() -> float:
	return Time.get_unix_time_from_system() + clock_offset


## Daily reward: {ready, day (0-6 index of the reward to claim), coins}.
func daily_status(t: float) -> Dictionary:
	var today := day_of(t)
	var last: int = data["daily_day"]
	var streak: int = data["daily_streak"] if last == today - 1 or last == today else 0
	var idx := streak % DAILY_COINS.size()
	if last == today:
		idx = (streak - 1) % DAILY_COINS.size()
	return {"ready": last != today, "day": idx, "coins": DAILY_COINS[idx]}


func claim_daily(t: float) -> int:
	var st := daily_status(t)
	if not st["ready"]:
		return 0
	var today := day_of(t)
	data["daily_streak"] = data["daily_streak"] + 1 if data["daily_day"] == today - 1 else 1
	data["daily_day"] = today
	data["gems"] += DAILY_GEMS[st["day"]]
	pass_add(PASS_DAILY, t)
	add_coins(st["coins"])
	return st["coins"]


## Today's tasks: TASKS with {done (how far), claimed, ready}.
func tasks(t: float) -> Array[Dictionary]:
	var today := day_of(t)
	var out: Array[Dictionary] = []
	for task: Dictionary in TASKS:
		var done: int = mini(data[task["key"]], task["goal"]) if data["task_day"] == today else 0
		var claimed: bool = data["tasks_day"] == today and data["tasks_claimed"].has(task["id"])
		out.append(task.merged({"done": done, "claimed": claimed, "ready": done >= task["goal"] and not claimed}))
	return out


## shortcut: the phone reports the progress (offline games count too), so a cheat can take one day's
## tasks, 200 coins, every day. Count online games only if that starts to matter.
func claim_task(id: String, t: float) -> int:
	for task in tasks(t):
		if task["id"] == id and task["ready"]:
			if data["tasks_day"] != day_of(t):
				data["tasks_day"] = day_of(t)
				data["tasks_claimed"] = []
			data["tasks_claimed"].append(id)
			pass_add(PASS_TASK, t)
			add_coins(task["coins"])
			return task["coins"]
	return 0


func gift_seconds_left(t: float) -> int:
	return maxi(0, ceili(data["gift_at"] - t))


func claim_gift(t: float) -> int:
	if gift_seconds_left(t) > 0:
		return 0
	data["gift_at"] = int(t) + GIFT_SECONDS
	add_coins(GIFT_COINS)
	return GIFT_COINS


func lucky_ready(t: float) -> bool:
	return data["lucky_day"] != day_of(t)


## Lucky Throw: call with the throw value (1-4 or 8) once a day.
func claim_lucky(value: int, t: float) -> int:
	if not lucky_ready(t):
		return 0
	data["lucky_day"] = day_of(t)
	var c: int = LUCKY_COINS.get(value, 0)
	data["lucky_lost"] = c == 0
	add_coins(c)
	return c


func lucky_again_ready(t: float) -> bool:
	return data["lucky_lost"] and data["lucky_day"] == day_of(t)


## Out of coins and nothing else to claim: a small daily top-up so the player can keep playing.
func rescue_available(t: float) -> bool:
	return data["coins"] < RESCUE_BELOW and gift_seconds_left(t) > 0 and data["rescue_day"] != day_of(t)


func claim_rescue(t: float) -> int:
	if not rescue_available(t):
		return 0
	data["rescue_day"] = day_of(t)
	add_coins(RESCUE_COINS)
	return RESCUE_COINS


func spend_gems(n: int) -> bool:
	if data["gems"] < n:
		return false
	data["gems"] -= n
	return true


# ---------------------------------------------------------------- seasons, weeks, arena rewards

static func season_of(t: float) -> int:
	return floori(day_of(t) / float(PASS_DAYS))


static func week_of(t: float) -> int:
	return floori((day_of(t) + 3) / 7.0)  # day 0 was a Thursday


static func season_seconds_left(t: float) -> int:
	return ceili((season_of(t) + 1) * PASS_DAYS * 86400.0 - DAY_BIAS - t)


static func week_seconds_left(t: float) -> int:
	return ceili(((week_of(t) + 1) * 7 - 3) * 86400.0 - DAY_BIAS - t)


static func offer(t: float) -> Dictionary:
	return OFFERS[week_of(t) % OFFERS.size()]


## Starts a new season or week when it is time. Call before reading or changing their values.
func roll(t: float) -> void:
	if data["pass_season"] != season_of(t):
		data["pass_season"] = season_of(t)
		data["pass_points"] = 0
		data["pass_free"] = []
		data["pass_paid"] = []
	if data["week"] != week_of(t):
		if data["week_wins"] > 0:  # kept for the prize
			data["last_week"] = data["week"]
			data["last_wins"] = data["week_wins"]
		data["week"] = week_of(t)
		data["week_wins"] = 0


func pass_add(n: int, t: float) -> void:
	roll(t)
	data["pass_points"] = mini(data["pass_points"] + n, PASS_STEP * PASS_FREE.size())


func pass_premium(t: float) -> bool:
	return data["pass_premium"] == season_of(t)


func pass_ready(step: int, paid: bool, t: float) -> bool:
	if step < 0 or step >= PASS_FREE.size() or data["pass_season"] != season_of(t):
		return false
	return data["pass_points"] >= (step + 1) * PASS_STEP and (not paid or pass_premium(t)) \
		and not data["pass_paid" if paid else "pass_free"].any(func(x: Variant) -> bool: return int(x) == step)


## Takes one pass reward: {coins, gems, item} or {} if it is not open.
func claim_pass(step: int, paid: bool, t: float) -> Dictionary:
	if not pass_ready(step, paid, t):
		return {}
	data["pass_paid" if paid else "pass_free"].append(step)
	var r: Dictionary = (PASS_PAID if paid else PASS_FREE)[step]
	return _give(r.get("coins", 0), r.get("gems", 0), r.get("item", ""))


func _give(coins: int, gems: int, id := "") -> Dictionary:
	if id != "" and owns(id):
		id = ""
		coins += PASS_ITEM_COINS
	if id != "":
		data["owned"].append(id)
	data["gems"] += gems
	add_coins(coins)  # saves
	return {"coins": coins, "gems": gems, "item": id}


## Server: what an arena match against a real player gives besides the prize.
func arena_rewards(arena: int, rank: int, t: float) -> void:
	pass_add(PASS_WIN if rank == 1 else PASS_LOSS, t)
	if rank == 1:
		data["week_wins"] += 1
		data["won_coins"] += prize(arena, rank)
		if data["chests"].size() < CHEST_SLOTS:
			var type := ARENA_CHEST[arena]
			data["chests"].append({"type": type, "at": int(t) + CHESTS[type]["hours"] * 3600})


func chest_seconds_left(i: int, t: float) -> int:
	return maxi(0, ceili(data["chests"][i]["at"] - t))


static func chest_skip_gems(seconds: int) -> int:
	return ceili(seconds / 3600.0) * CHEST_GEMS_PER_HOUR


## Opens a chest whose time is up: {coins, gems, item, type}, or {}.
func open_chest(i: int, t: float) -> Dictionary:
	if i < 0 or i >= data["chests"].size() or chest_seconds_left(i, t) > 0:
		return {}
	var type := int(data["chests"][i]["type"])
	var c: Dictionary = CHESTS[type]
	data["chests"].remove_at(i)
	var id := ""
	if randf() < c["item"]:
		var fits := ITEMS.filter(func(it: Dictionary) -> bool:
			return not it.has("inr") and rarity(it) <= type and not owns(it["id"]))
		if not fits.is_empty():
			id = fits.pick_random()["id"]
	var got := _give(randi_range(c["coins"][0], c["coins"][1]), randi_range(c["gems"][0], c["gems"][1]), id)
	got["type"] = type
	return got


func skip_chest(i: int, t: float) -> Dictionary:
	if i < 0 or i >= data["chests"].size() or not spend_gems(chest_skip_gems(chest_seconds_left(i, t))):
		return {}
	data["chests"][i]["at"] = 0
	return open_chest(i, t)


## Prize for a place in last week's world ranking; {} = none.
static func week_prize(rank: int) -> Dictionary:
	for p: Dictionary in WEEK_PRIZES:
		if rank >= 1 and rank <= p["to"]:
			return p
	return {}


static func title_of(level: int) -> String:
	var out := ""
	for l: int in TITLES:
		if level >= l:
			out = TITLES[l]
	return out


## What friends type to find this player: the start of the account id. "" before the first contact.
func code() -> String:
	return data["account"].left(8).to_upper()


# ---------------------------------------------------------------- collection

## 0-3, see RARITIES: from the level that opens an item; everything sold for money is legendary.
static func rarity(it: Dictionary) -> int:
	return 3 if it.has("inr") else 2 if it["level"] >= 10 else 1 if it["level"] >= 6 else 0


static func item(id: String) -> Dictionary:
	for it: Dictionary in ITEMS:
		if it["id"] == id:
			return it
	return {}


func owns(id: String) -> bool:
	return data["owned"].has(id)


## "" if the item can be bought now, else the reason it cannot.
func buy_block_reason(id: String) -> String:
	var it := item(id)
	if it.is_empty():
		return "Unknown item"
	if owns(id):
		return "Owned"
	if it.has("inr"):
		return "Premium"
	if data["level"] < it["level"]:
		return "Level %d" % it["level"]
	if data["coins"] < it["price"]:
		return "Not enough coins"
	return ""


func buy(id: String) -> bool:
	if buy_block_reason(id) != "":
		return false
	data["owned"].append(id)
	add_coins(-item(id)["price"])  # saves
	return true


func equip(id: String) -> bool:
	if not owns(id):
		return false
	data["equipped"][item(id)["kind"]] = id
	save()
	return true


func equipped(kind: String) -> String:
	return data["equipped"].get(kind, "")


# ---------------------------------------------------------------- misc

func set_player_name(n: String) -> void:
	data["name"] = n.strip_edges().left(16)
	save()


func display_name() -> String:
	return data["name"] if data["name"] != "" else "Player"


func setting(key: String) -> Variant:
	return data["settings"].get(key)


func set_setting(key: String, value: Variant) -> void:
	data["settings"][key] = value
	save()
