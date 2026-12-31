class_name Accounts
extends Node
## Player accounts on the internet server (a child of Net there, never on phones). Every account is a
## row in the `players` table (server/schema.sql), reached through Supabase's REST API:
##   DATA_URL = https://<project>.supabase.co/rest/v1    DATA_KEY = its secret key (sb_secret_...)
## While a player is connected their data is kept here in a Profile, so the coin rules are the ones in
## profile.gd; every change is written back.
## shortcut: one server process owns the data. Before running several, move the changes into SQL.

const TOP := 50               # rows on the leaderboard
const TOP_SECONDS := 20.0     # how long a fetched leaderboard is reused
const SAVE_TRIES := 6
const COLUMNS := "id,token_hash,google_id,online_wins,created_at,data"
const CARD := "id,name,avatar,level,online_wins,last_seen,frame:data->frame,country:data->>country"  # what others see
const ONLINE_SECONDS := 50.0  # a friend counts as online this long after the last contact
const INVITE_SECONDS := 300.0  # how long an invitation to a room is shown
const REFER_DAYS := 7          # a player this new can still name the friend who invited them
const REFER_MAX := 20          # friends one player is rewarded for

var url := ""
var key := ""
var players := {}   # token hash -> {id, hash, wins, profile, dirty, saving}
var _seen := {}     # player id -> seconds at the last contact; menus only connect for a moment, every 20 s
var of_peer := {}   # peer id -> player
var _loading := {}  # token hashes being fetched
var _acting := {}   # peers with a request in progress
var _tops := {}     # leaderboard filter -> {rows, at}
var _invites := {}  # player id -> {from (id), room, at}


## Handles one account request and returns the reply for the phone. `in_match`: does this player have a
## seat in an arena room? (Coins must not be spent then: the entry fee is taken when the game starts.)
func handle(pid: int, token: String, op: String, arg: Variant, backup: Dictionary, in_match: Callable) -> Dictionary:
	if _acting.has(pid):
		return {"error": "Please wait a moment"}
	_acting[pid] = true
	var reply := await _handle(pid, token, op, arg, backup, in_match)
	_acting.erase(pid)
	if not multiplayer.get_peers().has(pid):
		forget(pid)  # left while we were waiting for the database
	return reply


func _handle(pid: int, token: String, op: String, arg: Variant, backup: Dictionary, in_match: Callable) -> Dictionary:
	if token.length() != 64 or not token.is_valid_hex_number():
		return {"error": "Please update the game"}
	var p := await _open(token.sha256_text())
	if p.is_empty():
		return {"error": "Your account can't be reached right now. Please try again."}
	if of_peer.get(pid, p) != p:
		return {"error": "Please restart the game"}  # one account per connection
	of_peer[pid] = p
	_seen[p["id"]] = Time.get_ticks_msec() / 1000.0
	var prof: Node = p["profile"]
	var ours: bool = backup.get("account", "") in ["", p["id"]]
	if ours:
		prof.accept_backup(backup)
	prof.roll(prof.now())
	var reply := {}
	if op == "google":
		if p.get("seats", 0) > 0:
			reply = {"error": "Finish your game first"}
		elif backup.get("account", "") != p["id"]:
			reply = {"waiting": true}  # the phone learns its account from this reply, then asks again
		else:
			reply = await _google(pid, p, arg)
			if not is_same(of_peer.get(pid), p):
				p = of_peer[pid]
				ours = false
	elif op == "leaders":
		reply = await _leaders(p, arg if arg is String else "all")
	elif op == "week_prize":
		reply = await _week_prize(p)
	elif op in ["friends", "friend_add", "friend_yes", "friend_no", "friend_remove", "friend_gift", "gifts_take", "refer", "invite"]:
		reply = await _friends(p, op, arg)
	elif op == "buy" and in_match.call(p):
		reply = {"error": "Finish your game first"}
	elif op != "sync":
		reply = prof.act(op, arg, prof.now())
	_save(p)
	reply["account"] = account_of(p)
	if not ours:
		reply["account"]["backup"] = p["profile"].phone_part()
	return reply


## Finishes a Google sign-in that the phone started with the random text `state` (see server/google.ts).
## {waiting} until the player is done in the browser; {signed_in} when this account now belongs to the
## Google account; {switched} when the Google account already had a player, whom this phone opens now.
func _google(pid: int, p: Dictionary, state: Variant) -> Dictionary:
	var busy := {"error": "Google sign-in did not work. Please try again."}
	if not state is String or state.length() != 64 or not state.is_valid_hex_number():
		return busy
	var since := Time.get_datetime_string_from_unix_time(int(Time.get_unix_time_from_system()) - 600) + "Z"
	var res := await _http(HTTPClient.METHOD_DELETE, "logins?state_hash=eq.%s&created_at=gt.%s" % [state.sha256_text(), since])
	if not res["ok"]:
		return busy
	if res["rows"].is_empty():
		return {"waiting": true}
	var google_id: String = res["rows"][0]["google_id"]
	res = await _http(HTTPClient.METHOD_GET, "players?select=" + COLUMNS + "&google_id=eq." + google_id.uri_encode())
	if not res["ok"]:
		return busy
	if res["rows"].is_empty():
		if p["google"]:
			return {"error": "This player already belongs to another Google account"}
		res = await _http(HTTPClient.METHOD_PATCH, "players?select=id&id=eq." + str(p["id"]), {"google_id": google_id})
		if not res["ok"]:
			return busy
		p["google"] = true
		return {"signed_in": true}
	var row: Dictionary = res["rows"][0]
	if row["id"] == p["id"]:
		return {"signed_in": true}
	# Nobody may load the owner with the old secret while it changes hands.
	var old_hash: String = row["token_hash"]
	while _loading.has(old_hash):
		await get_tree().process_frame
	_loading[old_hash] = true
	var reply := await _take_over(pid, p, row["id"])
	_loading.erase(old_hash)
	return reply if not reply.is_empty() else busy


## This phone's secret opens the player `id` from now on; the guest `p` is left behind. {} = failed.
func _take_over(pid: int, p: Dictionary, id: String) -> Dictionary:
	var owner := {}
	for q: Dictionary in players.values():
		if q["id"] == id:
			owner = q  # open on another phone at this moment
	if owner.get("seats", 0) > 0:
		return {"error": "That player is in a match on another phone"}
	if not owner.is_empty():
		hold(owner)  # stays loaded if the other phone leaves now
	var res := await _http(HTTPClient.METHOD_POST, "rpc/take_over", {"guest": p["id"], "owner": id})
	if not res["ok"]:
		if not owner.is_empty():
			release(owner)
		return {}
	var token_hash: String = p["hash"]
	players.erase(token_hash)
	p["hash"] = "moved-" + str(p["id"])
	players[p["hash"]] = p
	if owner.is_empty():
		owner = await _open(token_hash)
		if owner.is_empty():
			return {}
		hold(owner)
	else:
		players.erase(owner["hash"])
		owner["hash"] = token_hash
		players[token_hash] = owner
	for other: int in of_peer.keys():
		if is_same(of_peer[other], owner):
			of_peer.erase(other)  # the other phone is signed out
	of_peer[pid] = owner
	release(owner)
	_close_if_idle(p)
	return {"switched": true}


## What the phone is told about its account.
func account_of(p: Dictionary) -> Dictionary:
	var out: Dictionary = p["profile"].server_part()
	out["id"] = p["id"]
	out["google"] = p["google"]
	out["online_wins"] = p["wins"]
	out["now"] = p["profile"].now()
	return out


## Entry fee. can_enter() was checked when they joined, and nothing can be bought since then.
func charge(p: Dictionary, arena: int) -> void:
	p["profile"].add_coins(-p["profile"].ARENAS[arena]["fee"])
	_save(p)


## An arena seat keeps the player loaded, so they are paid even if their connection is gone.
func hold(p: Dictionary) -> void:
	p["seats"] = p.get("seats", 0) + 1


func release(p: Dictionary) -> void:
	p["seats"] -= 1
	_close_if_idle(p)


## End of an arena game: prize, and a win for the leaderboard.
func finish(p: Dictionary, arena: int, rank: int) -> void:
	var prof: Node = p["profile"]
	prof.add_coins(prof.prize(arena, rank))
	prof.arena_rewards(arena, rank, prof.now())
	if rank == 1:
		p["wins"] += 1
	if prof.data["referred"] != "" and not prof.data["refer_paid"]:
		prof.data["refer_paid"] = true
		_pay_referrer(prof.data["referred"])
	_save(p)


func forget(pid: int) -> void:
	if _acting.has(pid):
		return  # handle() calls this again when it is done
	var p: Dictionary = of_peer.get(pid, {})
	of_peer.erase(pid)
	if not p.is_empty():
		_close_if_idle(p)


func _close_if_idle(p: Dictionary) -> void:
	if p["dirty"] or p["saving"] or p.get("seats", 0) > 0 or of_peer.values().any(func(o: Dictionary) -> bool: return is_same(o, p)):
		return
	if players.erase(p["hash"]):
		p["profile"].free()


# ---------------------------------------------------------------- database

## The player with this token hash; a new account the first time. {} if the database does not answer.
func _open(token_hash: String) -> Dictionary:
	while _loading.has(token_hash):
		await get_tree().process_frame
	if players.has(token_hash):
		return players[token_hash]
	_loading[token_hash] = true
	var res := await _http(HTTPClient.METHOD_GET, "players?select=" + COLUMNS + "&token_hash=eq." + token_hash)
	if res["ok"] and res["rows"].is_empty():
		res = await _http(HTTPClient.METHOD_POST, "players?select=" + COLUMNS, {"token_hash": token_hash})
	_loading.erase(token_hash)
	if not res["ok"] or res["rows"].is_empty():
		return {}
	var p := _player(res["rows"][0])
	players[token_hash] = p
	return p


func _player(row: Dictionary) -> Dictionary:
	var prof: Node = load("res://scripts/meta/profile.gd").new()
	prof.save_enabled = false
	prof.data = prof.merged(row["data"])
	return {"id": row["id"], "hash": row["token_hash"], "google": row["google_id"] != null, "wins": int(row["online_wins"]),
		"since": Time.get_unix_time_from_datetime_string(str(row["created_at"]).left(19)),
		"profile": prof, "dirty": false, "saving": false}


## Writes a player back. Changes made while a write is running go out in one more write after it.
func _save(p: Dictionary) -> void:
	p["dirty"] = true
	if p["saving"]:
		return
	p["saving"] = true
	var tries := 0
	while p["dirty"] and tries < SAVE_TRIES:
		p["dirty"] = false
		var d: Dictionary = p["profile"].data
		var res := await _http(HTTPClient.METHOD_PATCH, "players?select=id&id=eq." + str(p["id"]), {
			"name": p["profile"].display_name(), "avatar": d["avatar"], "level": d["level"], "online_wins": p["wins"],
			"data": p["profile"].cloud_data(), "last_seen": Time.get_datetime_string_from_system(true) + "Z"})
		if res["ok"] and not res["rows"].is_empty():
			tries = 0
		else:
			p["dirty"] = true
			tries += 1
			await get_tree().create_timer(2.0 * tries).timeout
	p["saving"] = false
	if p["dirty"]:
		push_error("Player %s could not be saved; kept in memory until the next change" % p["id"])
	_close_if_idle(p)


## Leaderboard. tab: "world", "country", "friends" (wins of this week) or "all" (wins since the start).
## {tab, wins, rank (0 = no win yet), top: [{code, name, avatar, level, frame, country, wins, rank, me}], last}
## shortcut: weekly wins live in the jsonb column without an index; add one from about 100,000 players.
func _leaders(p: Dictionary, tab: String) -> Dictionary:
	const DOWN := {"error": "The leaderboard can't be reached right now."}
	var d: Dictionary = p["profile"].data
	var column := "online_wins"
	var filter := ""
	if tab != "all":
		column = "data->week_wins"
		filter = "&data->>week=eq.%d" % d["week"]
	if tab == "country":
		if d["country"] == "":
			return {"tab": tab, "top": [], "rank": 0, "wins": d["week_wins"]}
		filter += "&data->>country=eq." + d["country"]
	elif tab == "friends":
		filter += "&id=in.(%s)" % ",".join([p["id"]] + d["friends"])
	var now := Time.get_ticks_msec() / 1000.0
	var cache: Dictionary = _tops.get(filter, {})
	if cache.is_empty() or now - cache["at"] > TOP_SECONDS:
		var res := await _http(HTTPClient.METHOD_GET, "players?select=%s,wins:%s&%s=gt.0%s&order=%s.desc,created_at&limit=%d" % [CARD, column, column, filter, column, TOP])
		if not res["ok"]:
			return DOWN
		for f: String in _tops.keys():
			if now - _tops[f]["at"] > TOP_SECONDS:
				_tops.erase(f)
		cache = {"rows": res["rows"], "at": now}
		if tab != "friends":
			_tops[filter] = cache
	var top := []
	for i: int in cache["rows"].size():
		var r := _card(cache["rows"][i])
		r["wins"] = int(cache["rows"][i]["wins"])
		r["rank"] = top[i - 1]["rank"] if i > 0 and top[i - 1]["wins"] == r["wins"] else i + 1  # equal wins share a place
		r["me"] = cache["rows"][i]["id"] == p["id"]
		top.append(r)
	var wins: int = p["wins"] if tab == "all" else d["week_wins"]
	var rank := 0
	if wins > 0:
		var ahead := await _http(HTTPClient.METHOD_GET, "players?select=id&limit=1&%s=gt.%d%s" % [column, wins, filter])
		if not ahead["ok"]:
			return DOWN
		rank = ahead["count"] + 1
	var out := {"tab": tab, "top": top, "rank": rank, "wins": wins}
	if _has_last_week(p):
		var last := await _last_rank(p)
		if last > 0:
			out["last"] = {"rank": last, "wins": d["last_wins"], "paid": d["week_paid"] == d["last_week"]}
	return out


func _has_last_week(p: Dictionary) -> bool:
	var d: Dictionary = p["profile"].data
	return d["last_wins"] > 0 and d["last_week"] == d["week"] - 1


## Place in last week's world ranking, 0 if the database does not answer. Players who have not been here
## since still have it as their current week.
func _last_rank(p: Dictionary) -> int:
	var d: Dictionary = p["profile"].data
	var res := await _http(HTTPClient.METHOD_GET, "players?select=id&limit=1&or=(and(data->>last_week.eq.%d,data->last_wins.gt.%d),and(data->>week.eq.%d,data->week_wins.gt.%d))"
		% [d["last_week"], d["last_wins"], d["last_week"], d["last_wins"]])
	return res["count"] + 1 if res["ok"] else 0


func _week_prize(p: Dictionary) -> Dictionary:
	if not _has_last_week(p):
		return {}
	var rank := await _last_rank(p)
	var prof: Node = p["profile"]
	var prize: Dictionary = prof.week_prize(rank)
	if prize.is_empty() or not _has_last_week(p) or prof.data["week_paid"] == prof.data["last_week"]:
		return {}
	prof.data["week_paid"] = prof.data["last_week"]
	prof.data["gems"] += prize["gems"]
	prof.add_coins(prize["coins"])
	return {"coins": prize["coins"], "gems": prize["gems"], "rank": rank}


# ---------------------------------------------------------------- friends

func _card(row: Dictionary) -> Dictionary:
	return {"code": code_of(row["id"]), "name": row["name"], "avatar": int(row["avatar"]), "level": int(row["level"]),
		"wins": int(row["online_wins"]), "frame": int(row["frame"]) if row["frame"] != null else 0,
		"country": row["country"] if row["country"] != null else ""}


static func code_of(id: String) -> String:
	return id.left(8).to_upper()


## The loaded player whose id starts with this code; {} = nobody, or the database does not answer.
func _find(code: Variant) -> Dictionary:
	if not code is String or code.length() != 8 or not code.is_valid_hex_number():
		return {}
	var c: String = code.to_lower()
	for q: Dictionary in players.values():
		if q["id"].begins_with(c):
			return q
	var res := await _http(HTTPClient.METHOD_GET,
		"players?select=token_hash&limit=1&id=gte.%s-0000-0000-0000-000000000000&id=lte.%s-ffff-ffff-ffff-ffffffffffff" % [c, c])
	if not res["ok"] or res["rows"].is_empty():
		return {}
	return await _open(res["rows"][0]["token_hash"])


func _friends(p: Dictionary, op: String, arg: Variant) -> Dictionary:
	var prof: Node = p["profile"]
	var d: Dictionary = prof.data
	var today: int = prof.day_of(prof.now())
	if op == "friends":
		return await _friend_list(p, today)
	if op == "gifts_take":
		if d["gift_day"] != today:
			d["gift_day"] = today
			d["gift_count"] = 0
		var n := mini(d["gifts"].size(), prof.FRIEND_GIFTS_A_DAY - d["gift_count"])
		d["gifts"] = d["gifts"].slice(n)
		d["gift_count"] += n
		prof.add_coins(n * prof.FRIEND_GIFT)
		return {"got": n * prof.FRIEND_GIFT}
	hold(p)  # stays loaded while the other player is fetched
	var q := await _find(arg[0] if op == "invite" and arg is Array and arg.size() == 2 else arg)
	var reply := _with_friend(p, q, op, arg, today)
	release(p)
	return reply


## The part that changes both players: no waiting in here, so nothing can come in between.
func _with_friend(p: Dictionary, q: Dictionary, op: String, arg: Variant, today: int) -> Dictionary:
	if q.is_empty():
		return {"error": "No player has this ID"}
	if is_same(p, q):
		return {"error": "That is your own ID"}
	var prof: Node = p["profile"]
	var d: Dictionary = prof.data
	var e: Dictionary = q["profile"].data
	var reply := {"ok": true, "name": q["profile"].display_name()}
	match op:
		"friend_add":
			if d["friends"].has(q["id"]):
				reply = {"error": "You are already friends"}
			elif d["requests"].has(q["id"]):
				reply = _befriend(p, q)
			elif e["requests"].size() >= prof.FRIENDS_MAX:
				reply = {"error": "This player has too many open requests"}
			elif not e["requests"].has(p["id"]):
				e["requests"].append(p["id"])
		"friend_yes":
			reply = _befriend(p, q) if d["requests"].has(q["id"]) else {"error": "This request is gone"}
		"friend_no":
			d["requests"].erase(q["id"])
		"friend_remove":
			d["friends"].erase(q["id"])
			e["friends"].erase(p["id"])
		"friend_gift":
			if not d["friends"].has(q["id"]) or int(d["gift_sent"].get(q["id"], -1)) == today:
				reply = {"error": "You have sent this friend a gift today"}
			elif e["gifts"].size() >= prof.FRIENDS_MAX:
				reply = {"error": "This friend's gift box is full"}
			else:
				d["gift_sent"][q["id"]] = today
				e["gifts"].append(p["id"])
		"refer":
			if d["referred"] != "" or p["since"] < Time.get_unix_time_from_system() - REFER_DAYS * 86400:
				reply = {"error": "Only new players can enter a friend's ID here"}
			elif e["referred"] == code_of(p["id"]):
				reply = {"error": "You invited this player yourself"}
			else:
				d["referred"] = code_of(q["id"])
				d["gems"] += prof.REFER_GEMS
				prof.add_coins(prof.REFER_COINS)
				_befriend(p, q)
				reply.merge({"coins": prof.REFER_COINS, "gems": prof.REFER_GEMS})
		"invite":
			var room: String = arg[1] if arg is Array and arg[1] is String else ""
			if not d["friends"].has(q["id"]) or room.length() != 4 or not ("A" + room).is_valid_ascii_identifier():
				reply = {"error": "You can only invite friends"}
			else:
				_invites[q["id"]] = {"from": p["id"], "room": room, "at": Time.get_ticks_msec() / 1000.0}
	_save(q)
	return reply


func _befriend(p: Dictionary, q: Dictionary) -> Dictionary:
	var a: Dictionary = p["profile"].data
	var b: Dictionary = q["profile"].data
	if maxi(a["friends"].size(), b["friends"].size()) >= p["profile"].FRIENDS_MAX:
		return {"error": "One of you has too many friends already"}
	for pair in [[a, q["id"]], [b, p["id"]]]:
		pair[0]["requests"].erase(pair[1])
		if not pair[0]["friends"].has(pair[1]):
			pair[0]["friends"].append(pair[1])
	return {"ok": true, "friends": true, "name": q["profile"].display_name()}


## {friends, requests, gifts: player cards, invite: {room, name}, can_refer}. Friends also have online and gift (can be sent).
func _friend_list(p: Dictionary, today: int) -> Dictionary:
	var d: Dictionary = p["profile"].data
	var out := {"friends": [], "requests": [], "gifts": [],
		"can_refer": d["referred"] == "" and p["since"] >= Time.get_unix_time_from_system() - REFER_DAYS * 86400}
	var ids := {}
	for id: String in d["friends"] + d["requests"] + d["gifts"]:
		ids[id] = true
	if ids.is_empty():
		return out
	var res := await _http(HTTPClient.METHOD_GET, "players?select=%s&id=in.(%s)" % [CARD, ",".join(ids.keys())])
	if not res["ok"]:
		return {"error": "Your friends can't be reached right now."}
	var cards := {}
	for row: Dictionary in res["rows"]:
		cards[row["id"]] = _card(row)
	var here := {}
	for q: Dictionary in of_peer.values():
		here[q["id"]] = true
	for list: String in ["friends", "requests", "gifts"]:
		for id: String in d[list]:
			if cards.has(id):
				var c: Dictionary = cards[id].duplicate()
				if list == "friends":
					c["online"] = here.has(id) or Time.get_ticks_msec() / 1000.0 - _seen.get(id, -ONLINE_SECONDS) < ONLINE_SECONDS
					c["gift"] = int(d["gift_sent"].get(id, -1)) != today
				out[list].append(c)
	var inv: Dictionary = _invites.get(p["id"], {})
	if not inv.is_empty() and Time.get_ticks_msec() / 1000.0 - inv["at"] < INVITE_SECONDS and cards.has(inv["from"]):
		out["invite"] = {"room": inv["room"], "name": cards[inv["from"]]["name"]}
	else:
		_invites.erase(p["id"])
	return out


func _pay_referrer(code: String) -> void:
	var q := await _find(code)
	if q.is_empty() or q["profile"].data["refer_count"] >= REFER_MAX:
		return
	q["profile"].data["refer_count"] += 1
	q["profile"].data["gems"] += q["profile"].REFER_GEMS
	q["profile"].add_coins(q["profile"].REFER_COINS)
	_save(q)


## {ok, rows, count}: count = all matching rows, also those beyond a limit.
func _http(method: HTTPClient.Method, path: String, body: Variant = null) -> Dictionary:
	var req := HTTPRequest.new()
	req.timeout = 10.0
	add_child(req)
	var err := req.request(url.path_join(path), ["apikey: " + key, "Content-Type: application/json",
		"Prefer: return=representation, count=exact"], method, "" if body == null else JSON.stringify(body))
	var out := {"ok": false, "rows": [], "count": 0}
	if err == OK:
		var r: Array = await req.request_completed
		var rows: Variant = JSON.parse_string(r[3].get_string_from_utf8()) if r[0] == HTTPRequest.RESULT_SUCCESS and r[1] != 204 else null
		if r[1] == 204:
			rows = []  # a database function without a result
		if r[1] >= 200 and r[1] < 300 and rows is Array:
			out["ok"] = true
			out["rows"] = rows
			for h: String in r[2]:
				if h.to_lower().begins_with("content-range:"):
					out["count"] = int(h.get_slice("/", 1))
		else:
			printerr("database: %s failed (result %d, HTTP %d)" % [path.get_slice("?", 0), r[0], r[1]])
	req.queue_free()
	return out
