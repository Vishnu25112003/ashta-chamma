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
const COLUMNS := "id,token_hash,google_id,online_wins,data"

var url := ""
var key := ""
var players := {}   # token hash -> {id, hash, wins, profile, dirty, saving}
var of_peer := {}   # peer id -> player
var _loading := {}  # token hashes being fetched
var _acting := {}   # peers with a request in progress
var _top: Array = []
var _top_at := -INF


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
	var prof: Node = p["profile"]
	var ours: bool = backup.get("account", "") in ["", p["id"]]
	if ours:
		prof.accept_backup(backup)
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
		reply = await _leaders(p)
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
	p["profile"].add_coins(p["profile"].prize(arena, rank))
	if rank == 1:
		p["wins"] += 1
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


## {top: [{name, avatar, level, wins, rank, me}], rank}: rank 0 = no arena win yet.
func _leaders(p: Dictionary) -> Dictionary:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _top_at > TOP_SECONDS:
		var res := await _http(HTTPClient.METHOD_GET,
			"players?select=id,name,avatar,level,online_wins&online_wins=gt.0&order=online_wins.desc,created_at&limit=%d" % TOP)
		if not res["ok"]:
			return {"error": "The leaderboard can't be reached right now."}
		_top = res["rows"]
		_top_at = now
	var top := []
	var rank := 0
	for i in _top.size():
		var r: Dictionary = _top[i]
		var wins := int(r["online_wins"])
		var place: int = top[i - 1]["rank"] if i > 0 and top[i - 1]["wins"] == wins else i + 1  # equal wins share a place
		top.append({"name": r["name"], "avatar": int(r["avatar"]), "level": int(r["level"]), "wins": wins,
			"rank": place, "me": r["id"] == p["id"]})
	if p["wins"] > 0:
		var ahead := await _http(HTTPClient.METHOD_GET, "players?select=id&limit=1&online_wins=gt.%d" % p["wins"])
		if not ahead["ok"]:
			return {"error": "The leaderboard can't be reached right now."}
		rank = ahead["count"] + 1
	return {"top": top, "rank": rank}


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
