extends Node
## Multiplayer (autoload "Net"). One script, three roles:
## - Internet server (dedicated, no graphics): godot --headless --path . -- --server [--port=9080]
##   (online: see Dockerfile; accounts need DATA_URL and DATA_KEY, see accounts.gd)
##   Runs every room for room-code games and quick match.
## - Wi-Fi host: a player's own app runs the rooms AND plays (peer id 1). Other apps on the
##   same Wi-Fi find it through a UDP broadcast, so no internet server is involved.
## - Client: sends intent (throw / move) and plays back the results the server sends.
## The room logic always runs where the rooms live; clients never decide outcomes.

signal connected_ok
signal connection_lost(reason: String)
signal lobby_changed(info: Dictionary)
signal game_started(snapshot: Dictionary, names: Array, my_seat: int, infos: Array)
signal chat_received(seat: int, phrase: int)
signal game_result(result: Dictionary, snapshot: Dictionary)
signal server_message(text: String)
signal lan_games_changed(games: Array)
signal account_reply(id: int, reply: Dictionary)  # id 0: news the server sent by itself

const DEFAULT_PORT := 9080        # game connections (internet server and Wi-Fi host)
const DISCOVERY_PORT := 9081      # Wi-Fi host announcements
## Internet server address (Render, see docs/FEATURE_PLAN.md). Use online_server(), not this.
const LIVE_SERVER := "wss://ashta-chamma-server-bpui.onrender.com"
## Google sign-in: the page, and where Google sends the player afterwards (server/google.ts).
const GOOGLE_LOGIN := "https://accounts.google.com/o/oauth2/v2/auth?response_type=code&scope=openid&prompt=select_account" \
	+ "&client_id=273258926226-qolrejq14rlruesaa3tnb54u5h4ojns1.apps.googleusercontent.com" \
	+ "&redirect_uri=https%3A%2F%2Fjmjyvaruyqqunlezxaum.supabase.co%2Ffunctions%2Fv1%2Fgoogle&state="
const WAKE_SECONDS := 70.0        # a sleeping free server needs about a minute to answer
const MAX_NAME := 16
const CODE_CHARS := "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
const BOT_NAMES: Array[String] = ["Ravi", "Lakshmi", "Arjun", "Meena"]
const BOT_AVATARS := {"Ravi": [10, 6, 0], "Lakshmi": [1, 3, 7], "Arjun": [2, 8, 4], "Meena": [11, 5, 9]}  # portraits that suit each name
const BOT_THINK := 0.8
const INTRO_SECONDS := 5.5         # versus screen and "X starts" before the first turn (see main.gd)
const TIMER_GRACE := 1.5          # network + UI slack before the server's turn timer runs out
const QUICK_MATCH_WAIT := 30.0    # then the search ends: an arena match is never played against a computer
const NO_PLAYERS := "No players available. Please try again."
const ALIVE_SECONDS := 1.0         # how often a playing phone and the server say "still here"
const QUIET_SECONDS := 3.0         # nothing heard for this long: the player's turn timer waits
const LOST_SECONDS := 8.0          # a phone that hears nothing for this long connects again
const AWAY_SECONDS := 60.0         # how long a seat (and, in total, the turn timer) waits for its player
const CATCH_UP := 5.0              # a returning phone first plays what it missed
const LAN_TAG := "ASHTA1"
const ARENA_COUNT := 5            # quick-match arenas (see Profile.ARENAS)
const CHAT_PHRASES := 24          # quick-chat lines, then emojis (they live in the client: main.gd)
const CHAT_GAP := 1.5             # seconds between chat lines per player
const MAX_LEVEL := 999

var is_server := false   # this process runs rooms
var dedicated := false   # internet server without graphics
var hosting := false     # Wi-Fi host: runs rooms and plays (peer id 1)
var is_online := false   # connected to a server, or hosting
var rooms := {}          # code -> room Dictionary
var peer_room := {}      # peer id -> room code
var rng := RandomNumberGenerator.new()

var _broadcaster: PacketPeerUDP
var _broadcast_wait := 0.0
var _listener: PacketPeerUDP
var lan_games := {}      # "ip" -> {name, code, ip, players, seen}
var my_info := {"level": 1, "avatar": 0}  # shown to other players (set before joining)
var peer_info := {}      # server: peer id -> {level, avatar}
var chat_at := {}        # server: peer id -> time of the last chat line
var accounts: Accounts   # internet server only
var quiet := false       # client: connected only for an account request, not for a game

var _url := ""
var rejoining := false   # client: the connection dropped in a match and is being restored
var _seat := {}          # client: {code, key} of the seat in a running match
var _alive_wait := 0.0
var _silence := 0.0      # client: seconds since the server was last heard
var _asking := false
var _ask_id := 0


func _ready() -> void:
	rng.randomize()
	multiplayer.connected_to_server.connect(func() -> void:
		print("connected_to_server")
		connected_ok.emit())
	multiplayer.connection_failed.connect(func() -> void: _drop("Could not reach the game"))
	multiplayer.server_disconnected.connect(func() -> void: _drop("The game host disconnected"))
	var args := OS.get_cmdline_user_args()
	if "--server" in args or OS.has_feature("dedicated_server"):
		var port := int(OS.get_environment("PORT")) if OS.get_environment("PORT") != "" else DEFAULT_PORT  # hosts like Render set it
		for a in args:
			if a.begins_with("--port="):
				port = int(a.get_slice("=", 1))
		dedicated = true
		if OS.get_environment("DATA_URL") != "":
			accounts = Accounts.new()
			accounts.url = OS.get_environment("DATA_URL")
			accounts.key = OS.get_environment("DATA_KEY")
			add_child(accounts)
		else:
			print("DATA_URL is not set: no accounts, so rooms by code work but arenas do not")
		if _start_rooms_server(port):
			print("Ashta Chamma server listening on port %d" % port)
		else:
			get_tree().quit(1)


# ================================================================ client API

## Test scripts use a server on this computer, so they never touch real players.
func online_server() -> String:
	return LIVE_SERVER if Profile.save_enabled else "ws://127.0.0.1:%d" % DEFAULT_PORT


func connect_to(url: String, for_account := false) -> void:
	quiet = for_account
	_url = url
	var peer := WebSocketMultiplayerPeer.new()
	if url == online_server():
		peer.handshake_timeout = WAKE_SECONDS
	var err := peer.create_client(url)
	if err != OK:
		if not quiet:
			connection_lost.emit("Could not connect (%s)" % error_string(err))
		return
	multiplayer.multiplayer_peer = peer
	is_online = true


func is_connected_to_server() -> bool:
	return is_online and not hosting and multiplayer.multiplayer_peer != null \
		and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


## Asks the game server something about this player's account ("sync", "daily", "gift", "lucky", "buy",
## "leaders", "friends"...: see accounts.gd) and takes over the coins and items it reports. Connects for it if needed. The reply has
## "error" if it did not work ("" = cancelled).
func account(op: String, arg: Variant = null) -> Dictionary:
	while _asking:
		await get_tree().process_frame
	_asking = true
	var reply := await _ask(op, arg)
	_asking = false
	return reply


func _ask(op: String, arg: Variant) -> Dictionary:
	const LOST := {"error": "Can't reach the game server. Check your internet and try again."}
	if is_online and not _on_game_server():
		return {"error": "Finish your Wi-Fi game first"}  # the secret token is for the game server only
	if not is_online:
		connect_to(online_server(), true)
	var give_up := _now() + WAKE_SECONDS
	while _on_game_server() and not is_connected_to_server() and _now() < give_up:
		await get_tree().process_frame
	if not _on_game_server():
		return LOST if quiet else {"error": ""}
	_ask_id += 1
	var id := _ask_id
	var box := {}
	var got := func(i: int, r: Dictionary) -> void:
		if i == id:
			box["reply"] = r
	account_reply.connect(got)
	if is_connected_to_server():
		srv_account.rpc_id(1, id, Profile.token(), op, arg, Profile.backup())
		give_up = _now() + 30.0
	while box.is_empty() and is_connected_to_server() and _now() < give_up:
		await get_tree().process_frame
	account_reply.disconnect(got)
	if quiet and _on_game_server():
		leave()
	return box.get("reply", LOST)


func _on_game_server() -> bool:
	return is_online and not hosting and _url == online_server()


## Starts a Wi-Fi game on this device. Other players on the same Wi-Fi see it in their list.
func host_lan(player_name: String) -> bool:
	leave()
	if not _start_rooms_server(DEFAULT_PORT):
		connection_lost.emit("Could not host on this device (port %d busy?)" % DEFAULT_PORT)
		return false
	hosting = true
	is_online = true
	_broadcaster = PacketPeerUDP.new()
	_broadcaster.set_broadcast_enabled(true)
	_broadcaster.set_dest_address("255.255.255.255", DISCOVERY_PORT)
	_h_info(1, my_info["level"], my_info["avatar"])
	_h_create(1, player_name, false)
	return true


func leave() -> void:
	_seat = {}
	if hosting:
		for pid in multiplayer.get_peers():
			cl_rejoined.rpc_id(pid, {})  # the game is gone: do not try to come back
		_broadcaster = null
		rooms.clear()
		peer_room.clear()
		hosting = false
		is_server = false
	elif is_connected_to_server():
		srv_leave.rpc_id(1)
	if multiplayer.multiplayer_peer is WebSocketMultiplayerPeer:
		_linger(multiplayer.multiplayer_peer)
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	is_online = false


## Keeps a connection we left open for a moment: the other side ignores a goodbye that arrives with the close.
func _linger(peer: WebSocketMultiplayerPeer) -> void:
	peer.poll()
	await get_tree().create_timer(0.3).timeout
	peer.close()


func create_room(player_name: String) -> void:
	_send_info()
	_send("create_room", [player_name])


func join_room(code: String, player_name: String) -> void:
	_send_info()
	_send("join_room", [code, player_name])


func quick_match(player_name: String, arena := 0) -> void:
	_send_info()
	_send("quick_match", [player_name, arena])


func send_chat(phrase: int) -> void:
	_send("chat", [phrase])


func _send_info() -> void:
	_send("info", [int(my_info["level"]), int(my_info["avatar"])])


func add_bot() -> void:
	_send("add_bot")


func start_game() -> void:
	_send("start")


func send_throw() -> void:
	_send("throw")


func send_move(pawn: int, roll_index: int) -> void:
	_send("move", [pawn, roll_index])


## Wi-Fi discovery: listen for hosts on the local network.
func start_lan_search() -> bool:
	stop_lan_search()
	_listener = PacketPeerUDP.new()
	if _listener.bind(DISCOVERY_PORT) != OK:
		_listener = null
		return false
	return true


func stop_lan_search() -> void:
	if _listener:
		_listener.close()
	_listener = null
	lan_games.clear()


## Sends a client request to wherever the rooms live (this app when hosting).
func _send(method: String, args: Array = []) -> void:
	if hosting:
		callv("_h_" + method, [1] + args)
	elif is_connected_to_server():
		callv("rpc_id", [1, StringName("srv_" + method)] + args)


func _drop(reason: String) -> void:
	if not is_online or hosting or rejoining:
		return
	print("connection lost: ", reason)
	if not _seat.is_empty():
		_rejoin()
		return
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	is_online = false
	if not quiet:
		connection_lost.emit(reason)


## Connects again and takes the same seat back; gives up after AWAY_SECONDS.
func _rejoin() -> void:
	rejoining = true
	var give_up := _now() + AWAY_SECONDS
	var seat := _seat
	var back := false
	while is_same(_seat, seat) and _now() < give_up and not back:
		multiplayer.multiplayer_peer.close()
		var peer := WebSocketMultiplayerPeer.new()
		peer.handshake_timeout = LOST_SECONDS
		if peer.create_client(_url) == OK:
			multiplayer.multiplayer_peer = peer
			var tries_until := _now() + LOST_SECONDS
			while is_same(_seat, seat) and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTING and _now() < tries_until:
				await get_tree().process_frame
			if is_same(_seat, seat) and is_connected_to_server():
				_silence = 0.0
				seat["reply"] = null
				srv_rejoin.rpc_id(1, seat["code"], seat["key"])
				while is_same(_seat, seat) and seat["reply"] == null and is_connected_to_server() and _now() < tries_until:
					await get_tree().process_frame
				back = seat["reply"] != null
		if is_same(_seat, seat) and not back:
			await get_tree().create_timer(1.0).timeout
	rejoining = false
	if not is_same(_seat, seat):
		return  # the player left meanwhile
	if back and not seat["reply"].is_empty():
		print("back in the match")
		cl_result({"ok": true, "kind": "sync", "events": []}, seat["reply"])
		return
	leave()
	connection_lost.emit("You were away too long. The match went on without you.")


func _process(delta: float) -> void:
	if not _seat.is_empty() and not hosting and not rejoining:
		_silence += minf(delta, 0.5)  # a phone waking up from the background must not count the gap
		_alive_wait -= delta
		if _alive_wait <= 0.0:
			_alive_wait = ALIVE_SECONDS
			_send("alive")
		if _silence > LOST_SECONDS:
			_drop("The game server is not answering")
	if _listener:
		_poll_lan()
	if _broadcaster:
		_broadcast_wait -= delta
		if _broadcast_wait <= 0.0:
			_broadcast_wait = 1.0
			_announce()
	if is_server:
		_tick_rooms(delta)


func _announce() -> void:
	var room: Dictionary = rooms.get(peer_room.get(1, ""), {})
	if room.is_empty() or room["state"] != null or room["members"].size() >= 4:
		return
	var msg := "%s|%s|%s|%d" % [LAN_TAG, room["code"], room["members"][0]["name"].replace("|", " "), room["members"].size()]
	_broadcaster.put_packet(msg.to_utf8_buffer())


func _poll_lan() -> void:
	var changed := false
	while _listener.get_available_packet_count() > 0:
		var text := _listener.get_packet().get_string_from_utf8()
		var ip := _listener.get_packet_ip()
		var parts := text.split("|")
		if parts.size() != 4 or parts[0] != LAN_TAG or ip.is_empty():
			continue
		if not lan_games.has(ip) or lan_games[ip]["players"] != int(parts[3]):
			changed = true
		lan_games[ip] = {"ip": ip, "code": parts[1], "name": parts[2], "players": int(parts[3]), "seen": _now()}
	for ip: String in lan_games.keys():
		if _now() - lan_games[ip]["seen"] > 3.5:
			lan_games.erase(ip)
			changed = true
	if changed:
		lan_games_changed.emit(lan_games.values())


# ================================================================ server → client

@rpc("authority", "call_remote", "reliable")
func cl_lobby(info: Dictionary) -> void:
	lobby_changed.emit(info)


@rpc("authority", "call_remote", "reliable")
func cl_game_started(snapshot: Dictionary, names: Array, my_seat: int, infos: Array, code: String, key: String) -> void:
	_seat = {"code": code, "key": key}
	_silence = 0.0
	game_started.emit(snapshot, names, my_seat, infos)


@rpc("authority", "call_remote", "reliable")
func cl_chat(seat: int, phrase: int) -> void:
	chat_received.emit(seat, phrase)


@rpc("authority", "call_remote", "reliable")
func cl_alive() -> void:
	_silence = 0.0


## Answer to srv_rejoin: the game as it is now; {} = the seat is gone (also sent when a Wi-Fi host leaves).
@rpc("authority", "call_remote", "reliable")
func cl_rejoined(snapshot: Dictionary) -> void:
	if rejoining:
		_seat["reply"] = snapshot
	else:
		_seat = {}


@rpc("authority", "call_remote", "reliable")
func cl_result(result: Dictionary, snapshot: Dictionary) -> void:
	if snapshot["phase"] == GameState.Phase.GAME_OVER:
		_seat = {}  # nothing left to come back to
	game_result.emit(result, snapshot)


@rpc("authority", "call_remote", "reliable")
func cl_message(text: String) -> void:
	server_message.emit(text)


@rpc("authority", "call_remote", "reliable")
func cl_account(id: int, reply: Dictionary) -> void:
	if _on_game_server():  # a Wi-Fi host has no say over coins
		if reply.get("account") is Dictionary:
			Profile.apply_account(reply["account"])
		account_reply.emit(id, reply)


## Sends to one player; the host's own player (peer 1) is called directly.
func _to(peer: int, method: String, args: Array) -> void:
	if hosting and peer == 1:
		callv(method, args)
	elif multiplayer.get_peers().has(peer):
		callv("rpc_id", [peer, StringName(method)] + args)


# ================================================================ client → server RPCs

@rpc("any_peer", "call_remote", "reliable")
func srv_create_room(player_name: String) -> void:
	if is_server:
		_h_create(multiplayer.get_remote_sender_id(), player_name, false)


@rpc("any_peer", "call_remote", "reliable")
func srv_join_room(code: String, player_name: String) -> void:
	if is_server:
		_h_join_room(multiplayer.get_remote_sender_id(), code, player_name)


@rpc("any_peer", "call_remote", "reliable")
func srv_quick_match(player_name: String, arena: int) -> void:
	if is_server:
		_h_quick_match(multiplayer.get_remote_sender_id(), player_name, arena)


@rpc("any_peer", "call_remote", "reliable")
func srv_info(level: int, avatar: int) -> void:
	if is_server:
		_h_info(multiplayer.get_remote_sender_id(), level, avatar)


@rpc("any_peer", "call_remote", "reliable")
func srv_account(id: int, token: String, op: String, arg: Variant, backup: Dictionary) -> void:
	if not is_server:
		return
	var pid := multiplayer.get_remote_sender_id()
	var reply := {"error": "This server has no accounts"}
	if accounts:
		reply = await accounts.handle(pid, token, op, arg, backup, _in_arena)
	_to(pid, "cl_account", [id, reply])


@rpc("any_peer", "call_remote", "reliable")
func srv_chat(phrase: int) -> void:
	if is_server:
		_h_chat(multiplayer.get_remote_sender_id(), phrase)


@rpc("any_peer", "call_remote", "reliable")
func srv_add_bot() -> void:
	if is_server:
		_h_add_bot(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func srv_leave() -> void:
	if is_server:
		_leave(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func srv_alive() -> void:
	if is_server:
		_h_alive(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func srv_rejoin(code: String, key: String) -> void:
	if is_server:
		_h_rejoin(multiplayer.get_remote_sender_id(), code, key)


@rpc("any_peer", "call_remote", "reliable")
func srv_start() -> void:
	if is_server:
		_h_start(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func srv_throw() -> void:
	if is_server:
		_h_throw(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func srv_move(pawn: int, roll_index: int) -> void:
	if is_server:
		_h_move(multiplayer.get_remote_sender_id(), pawn, roll_index)


# ================================================================ room logic (server / host)

func _start_rooms_server(port: int) -> bool:
	var peer := WebSocketMultiplayerPeer.new()
	var err := peer.create_server(port)
	if err != OK:
		push_error("Cannot listen on port %d: %s" % [port, error_string(err)])
		return false
	multiplayer.multiplayer_peer = peer
	is_server = true
	if not multiplayer.peer_disconnected.is_connected(_on_peer_left):
		multiplayer.peer_connected.connect(func(id: int) -> void: print("peer_connected ", id))
		multiplayer.peer_disconnected.connect(_on_peer_left)
	return true


func _h_create(pid: int, player_name: String, public: bool, arena := -1) -> Dictionary:
	_leave(pid)
	var code := lan_code(local_ip(), rng.randi()) if hosting else _new_code()
	var room := {"code": code, "host": -1 if public else pid, "members": [], "state": null,
		"deadline": INF, "public": public, "auto_start": _now() + QUICK_MATCH_WAIT, "arena": arena}
	rooms[code] = room
	_add_member(room, pid, player_name)
	print("room %s created by %d%s" % [code, pid, " (quick match)" if public else ""])
	_send_lobby(room)
	return room


func _h_join_room(pid: int, code: String, player_name: String) -> void:
	code = code.strip_edges().to_upper()
	var room: Dictionary = rooms.get(code, {})
	if room.is_empty() or room["public"]:
		_to(pid, "cl_message", ["Room %s not found" % code])
		return
	if room["state"] != null:
		_to(pid, "cl_message", ["That game has already started"])
		return
	if room["members"].size() >= 4:
		_to(pid, "cl_message", ["Room %s is full" % code])
		return
	_leave(pid)
	_add_member(room, pid, player_name)
	print("peer %d joined room %s" % [pid, code])
	_send_lobby(room)


## Player info shown to others (level badge, avatar). Clamped: clients can send anything.
func _h_info(pid: int, level: int, avatar: int) -> void:
	peer_info[pid] = {"level": clampi(level, 1, MAX_LEVEL), "avatar": clampi(avatar, 0, Profile.AVATARS - 1)}


## Quick chat: a fixed phrase number only (no free text), at most one line per CHAT_GAP.
func _h_chat(pid: int, phrase: int) -> void:
	var room := _room_of(pid)
	if room.is_empty() or room["state"] == null or phrase < 0 or phrase >= CHAT_PHRASES:
		return
	if _now() - float(chat_at.get(pid, -100.0)) < CHAT_GAP:
		return
	chat_at[pid] = _now()
	var seat := -1
	for m: Dictionary in room["members"]:
		if m["peer"] == pid and not m["bot"]:
			seat = m["seat"]
	if seat < 0:
		return
	for m: Dictionary in room["members"]:
		if not m["bot"]:
			_to(m["peer"], "cl_chat", [seat, phrase])


func _h_quick_match(pid: int, player_name: String, arena := 0) -> void:
	arena = clampi(arena, 0, ARENA_COUNT - 1)
	var p: Dictionary = accounts.of_peer.get(pid, {}) if accounts else {}
	if p.is_empty():
		_to(pid, "cl_message", ["Your account can't be reached right now. Please try again."])
		return
	_leave(pid)
	for room: Dictionary in rooms.values():  # they closed the game in a match and start a new one
		for m: Dictionary in room["members"]:
			if m["peer"] == 0 and is_same(m.get("account"), p):
				_vacate(room, m)
	if _in_arena(p):
		_to(pid, "cl_message", ["You are already playing on another phone"])
		return
	if not p["profile"].can_enter(arena):
		_to(pid, "cl_message", ["You can't enter this arena yet"])
		return
	for room: Dictionary in rooms.values():
		if room["public"] and room["state"] == null and room["members"].size() < Profile.ARENA_SEATS and room["arena"] == arena:
			_add_member(room, pid, player_name)
			print("peer %d joined quick match %s" % [pid, room["code"]])
			if room["members"].size() >= Profile.ARENA_SEATS:
				_start_room(room)
			else:
				_send_lobby(room)
			return
	_h_create(pid, player_name, true, arena)


## Does this account have a seat in an arena room (waiting or playing)?
func _in_arena(p: Dictionary) -> bool:
	for room: Dictionary in rooms.values():
		for m: Dictionary in room["members"]:
			if not m["bot"] and is_same(m.get("account"), p):
				return true
	return false


## Tells an arena player their new balance.
func _send_account(m: Dictionary) -> void:
	_to(m["peer"], "cl_account", [0, {"account": accounts.account_of(m["account"])}])


func _h_add_bot(pid: int) -> void:
	var room := _room_of(pid)
	if room.is_empty() or room["host"] != pid or room["state"] != null or room["members"].size() >= 4:
		return
	_add_bot_to(room)
	_send_lobby(room)


func _add_bot_to(room: Dictionary) -> void:
	var used: Array = room["members"].map(func(m: Dictionary) -> String: return m["name"])
	var bot_name := bot_names(used)[0]  # four names, at most three other players
	var taken: Array = room["members"].map(func(m: Dictionary) -> int: return m["avatar"])
	var av := bot_avatar(bot_name, taken)
	var lvl := 1 + rng.randi_range(0, 4)
	room["members"].append({"peer": 0, "name": bot_name, "bot": true, "seat": -1, "level": lvl, "avatar": av})


func _h_start(pid: int) -> void:
	var room := _room_of(pid)
	if room.is_empty() or room["host"] != pid or room["state"] != null:
		return
	if room["members"].size() < 2:
		_to(pid, "cl_message", ["Need at least 2 players (add a computer player)"])
		return
	_start_room(room)


## Names for computer players that nobody at the table has.
static func bot_names(used: Array) -> Array[String]:
	return BOT_NAMES.filter(func(n: String) -> bool: return not used.has(n))


## A portrait for a computer player that suits its name and is not used yet.
static func bot_avatar(bot_name: String, taken: Array) -> int:
	var fits: Array = BOT_AVATARS.get(bot_name, [0])
	for a: int in fits:
		if not taken.has(a):
			return a
	return fits[0]


func _start_room(room: Dictionary) -> void:
	var members: Array = room["members"]
	var seats: Array[int] = [0, 2]
	if members.size() == 3:
		seats = [0, 1, 2]
	elif members.size() == 4:
		seats = [0, 1, 2, 3]
	var names := ["", "", "", ""]
	var infos := [{}, {}, {}, {}]
	for i in members.size():
		members[i]["seat"] = seats[i]
		names[seats[i]] = members[i]["name"]
		infos[seats[i]] = {"level": members[i]["level"], "avatar": members[i]["avatar"], "bot": members[i]["bot"]}
		infos[seats[i]].merge(members[i].get("look", {}))
	var state := GameState.new(seats)
	room["state"] = state
	var snap := state.to_dict()
	room["staked"] = room["public"]
	for m: Dictionary in members:
		if room["staked"]:
			accounts.charge(m["account"], room["arena"])
			_send_account(m)
		if not m["bot"]:
			m["key"] = Crypto.new().generate_random_bytes(16).hex_encode()
			m["heard"] = _now()
			m["waited"] = 0.0
			_to(m["peer"], "cl_game_started", [snap, names, m["seat"], infos, room["code"], m["key"]])
	print("room %s started with %d players" % [room["code"], members.size()])
	_schedule(room, INTRO_SECONDS)


func _h_throw(pid: int) -> void:
	var room := _turn_room(pid)
	if room.is_empty():
		return
	var state: GameState = room["state"]
	if state.phase == GameState.Phase.THROW:
		_broadcast(room, state.throw_cowries())


func _h_move(pid: int, pawn: int, roll_index: int) -> void:
	var room := _turn_room(pid)
	if room.is_empty():
		return
	var res := (room["state"] as GameState).move(pawn, roll_index)
	if not res.get("ok", false):
		_to(pid, "cl_message", ["That move is not allowed"])
		return
	_broadcast(room, res)


func _tick_rooms(delta: float) -> void:
	var now := _now()
	for room: Dictionary in rooms.values():
		var state: GameState = room["state"]
		if state == null:
			if room["public"] and now >= room["auto_start"]:
				for m: Dictionary in room["members"].duplicate():
					_to(m["peer"], "cl_message", [NO_PLAYERS])
					_vacate(room, m)
			continue
		_drop_missing(room)
		if state.phase == GameState.Phase.GAME_OVER:
			continue
		var m := _member_by_seat(room, state.current)
		_wait_for_quiet(room, m, delta)
		if now < room["deadline"]:
			continue
		if m["bot"]:
			if state.phase == GameState.Phase.THROW:
				_broadcast(room, state.throw_cowries())
			else:
				var mv := GameBot.choose(state)
				_broadcast(room, state.move(mv["pawn"], mv["roll_index"]))
		else:
			print("room %s: seat %d timed out" % [room["code"], state.current])
			_broadcast(room, state.timeout())


## A player who has not been heard for AWAY_SECONDS loses the seat to a computer.
func _drop_missing(room: Dictionary) -> void:
	var over: bool = room["state"].phase == GameState.Phase.GAME_OVER  # phones on the results page say nothing
	for m: Dictionary in room["members"]:
		if m["bot"] or _is_host(m) or (over and m["peer"] != 0) or _now() - m["heard"] < AWAY_SECONDS:
			continue
		var pid: int = m["peer"]
		_vacate(room, m)
		if pid != 0:
			multiplayer.multiplayer_peer.disconnect_peer(pid)


func _is_host(m: Dictionary) -> bool:
	return hosting and m["peer"] == 1


## A dropped or stalled connection must not cost lives: the turn timer waits, AWAY_SECONDS per match.
func _wait_for_quiet(room: Dictionary, m: Dictionary, delta: float) -> void:
	var is_quiet: bool = not m["bot"] and not _is_host(m) and _now() - m["heard"] > QUIET_SECONDS and m["waited"] < AWAY_SECONDS
	if is_quiet:
		m["waited"] += delta
		room["deadline"] = maxf(room["deadline"], _now() + CATCH_UP + GameRules.TURN_SECONDS + TIMER_GRACE)
	if is_quiet != room.get("waiting", false):
		room["waiting"] = is_quiet
		if is_quiet:
			_tell_others(room, m, "Waiting for %s to reconnect..." % m["name"])
		else:
			_tell_others(room, {}, "The game goes on")  # everyone: it also restarts the timer they see


func _tell_others(room: Dictionary, m: Dictionary, text: String) -> void:
	for x: Dictionary in room["members"]:
		if not x["bot"] and not is_same(x, m):
			_to(x["peer"], "cl_message", [text])


func _h_alive(pid: int) -> void:
	for m: Dictionary in _room_of(pid).get("members", []):
		if m["peer"] == pid:
			m["heard"] = _now()
	_to(pid, "cl_alive", [])


## A player whose connection dropped takes their seat back with the key from cl_game_started.
func _h_rejoin(pid: int, code: String, key: String) -> void:
	var room: Dictionary = rooms.get(code, {})
	if not room.is_empty() and room["state"] != null and key != "":
		for m: Dictionary in room["members"]:
			if m["bot"] or m["key"] != key:
				continue
			var old: int = m["peer"]
			_leave(pid)
			peer_room.erase(old)
			m["peer"] = pid
			m["heard"] = _now()
			peer_room[pid] = code
			if m.has("account"):
				accounts.of_peer[pid] = m["account"]
				_send_account(m)
			print("room %s: seat %d is back" % [code, m["seat"]])
			_to(pid, "cl_rejoined", [(room["state"] as GameState).to_dict()])
			if multiplayer.get_peers().has(old):
				multiplayer.multiplayer_peer.disconnect_peer.call_deferred(old)  # their stalled first connection
			return
	_to(pid, "cl_rejoined", [{}])


## Sends a result + fresh snapshot to every human in the room, then restarts the turn timer.
func _broadcast(room: Dictionary, res: Dictionary) -> void:
	var snap := (room["state"] as GameState).to_dict()
	for m: Dictionary in room["members"]:
		if not m["bot"]:
			_to(m["peer"], "cl_result", [res, snap])
	if room["staked"] and snap["phase"] == GameState.Phase.GAME_OVER:
		for m: Dictionary in room["members"]:
			if not m["bot"]:
				accounts.finish(m["account"], room["arena"], snap["rank"][m["seat"]])
				_send_account(m)
		room["staked"] = false  # paid once
	_schedule(room, anim_seconds(res))


func _schedule(room: Dictionary, anim: float) -> void:
	var state: GameState = room["state"]
	if state.phase == GameState.Phase.GAME_OVER:
		room["deadline"] = INF
		return
	var m := _member_by_seat(room, state.current)
	var wait := BOT_THINK if m["bot"] else GameRules.TURN_SECONDS + TIMER_GRACE
	room["deadline"] = _now() + anim + wait


## Roughly how long clients spend animating a result (keep in step with main.gd's timings).
static func anim_seconds(res: Dictionary) -> float:
	var t := 0.0
	match res.get("kind", ""):
		"throw":
			t += 1.15 + (1.0 if res["bonus"] else 0.6)
		"move":
			t += (int(res["to"]) - int(res["from"])) * 0.17 + 0.3
			if not res["captured"].is_empty():
				t += 0.4
		"timeout":
			t += 1.0
			if not res["action"].is_empty():
				t += anim_seconds(res["action"])
	for e: Dictionary in res.get("events", []):
		if e["type"] in ["capture", "home", "no_move", "cancelled", "finished", "out", "inside_open"]:
			t += 1.0
		elif e["type"] == "turn":
			t += 0.6
	return t


func _on_peer_left(pid: int) -> void:
	print("peer_disconnected ", pid)
	peer_info.erase(pid)
	chat_at.erase(pid)
	var room := _room_of(pid)
	if room.is_empty() or room["state"] == null:
		_leave(pid)
	else:  # in a match the seat waits for them (see _drop_missing)
		peer_room.erase(pid)
		for m: Dictionary in room["members"]:
			if m["peer"] == pid:
				m["peer"] = 0
	if accounts:
		accounts.forget(pid)


func _leave(pid: int) -> void:
	var room := _room_of(pid)
	for m: Dictionary in room.get("members", []):
		if m["peer"] == pid and not m["bot"]:
			_vacate(room, m)
			return


## Frees a player's seat: in the lobby it is empty again, in a game a computer takes over.
func _vacate(room: Dictionary, m: Dictionary) -> void:
	var members: Array = room["members"]
	var pid: int = m["peer"]
	peer_room.erase(pid)
	if room["state"] == null:
		members.erase(m)
	else:
		# Mid-game: a computer takes over the seat so the game can go on.
		m["bot"] = true
		m["peer"] = 0
		if room["state"].phase != GameState.Phase.GAME_OVER:
			_tell_others(room, m, "%s left. A computer plays for them." % m["name"])
		if (room["state"] as GameState).current == m["seat"]:
			room["deadline"] = minf(room["deadline"], _now() + BOT_THINK)
	if m.has("account"):
		accounts.release(m["account"])
		m.erase("account")
	var humans := members.filter(func(x: Dictionary) -> bool: return not x["bot"])
	if humans.is_empty():
		rooms.erase(room["code"])
		print("room %s closed" % room["code"])
		return
	if room["host"] == pid:
		room["host"] = humans[0]["peer"]
	if room["state"] == null:
		_send_lobby(room)


func _add_member(room: Dictionary, pid: int, player_name: String) -> void:
	var n := player_name.strip_edges().left(MAX_NAME)
	if n.is_empty():
		n = "Player"
	var info: Dictionary = peer_info.get(pid, {"level": 1, "avatar": 0})
	var m := {"peer": pid, "name": n, "bot": false, "seat": -1, "level": info["level"], "avatar": info["avatar"], "look": {}}
	var known: Dictionary = accounts.of_peer.get(pid, {}) if accounts else {}
	if not known.is_empty():
		m["look"] = {"code": Accounts.code_of(known["id"]), "frame": known["profile"].data["frame"], "country": known["profile"].data["country"]}
	if room["public"]:
		m["account"] = accounts.of_peer[pid]
		accounts.hold(m["account"])
	room["members"].append(m)
	peer_room[pid] = room["code"]


func _send_lobby(room: Dictionary) -> void:
	var players: Array = []
	for m: Dictionary in room["members"]:
		players.append({"name": m["name"], "bot": m["bot"], "host": m["peer"] == room["host"],
			"level": m["level"], "avatar": m["avatar"]}.merged(m.get("look", {})))
	var starts_in := maxf(0.0, room["auto_start"] - _now()) if room["public"] else -1.0
	for m: Dictionary in room["members"]:
		if not m["bot"]:
			_to(m["peer"], "cl_lobby", [{"code": room["code"], "players": players, "public": room["public"],
				"starts_in": starts_in, "lan": hosting, "you_host": m["peer"] == room["host"], "arena": room["arena"]}])


func _room_of(pid: int) -> Dictionary:
	return rooms.get(peer_room.get(pid, ""), {})


## The sender's room, only if the game is running and it is the sender's turn.
func _turn_room(pid: int) -> Dictionary:
	var room := _room_of(pid)
	if room.is_empty() or room["state"] == null:
		return {}
	var m := _member_by_seat(room, (room["state"] as GameState).current)
	if m.is_empty() or m["bot"] or m["peer"] != pid:
		return {}
	return room


func _member_by_seat(room: Dictionary, seat: int) -> Dictionary:
	for m: Dictionary in room["members"]:
		if m["seat"] == seat:
			return m
	return {}


## This device's address on the Wi-Fi (home networks first; mobile data also uses 10.x).
static func local_ip() -> String:
	var found := ""
	for a in IP.get_local_addresses():
		if a.begins_with("192.168."):
			return a
		if a.begins_with("10.") or (a.begins_with("172.") and int(a.get_slice(".", 1)) in range(16, 32)):
			found = a
	return found


## Wi-Fi room code. It holds the last two parts of the host's address, so a friend on the same Wi-Fi
## can join with the code alone, even where the router blocks the search. `salt` varies the code.
static func lan_code(ip: String, salt := 0) -> String:
	var base := CODE_CHARS.length()
	var n := int(ip.get_slice(".", 2)) * 256 + int(ip.get_slice(".", 3)) + 65536 * posmod(salt, base ** 4 / 65536)
	var c := ""
	for i in 4:
		c = CODE_CHARS[n % base] + c
		n /= base
	return c


## The host's address for a Wi-Fi code, seen from `my_ip`; "" if the code or address is not usable.
static func lan_code_ip(code: String, my_ip: String) -> String:
	if code.length() != 4 or my_ip.get_slice_count(".") != 4:
		return ""
	var n := 0
	for ch in code:
		var d := CODE_CHARS.find(ch)
		if d < 0:
			return ""
		n = n * CODE_CHARS.length() + d
	n %= 65536
	return "%s.%s.%d.%d" % [my_ip.get_slice(".", 0), my_ip.get_slice(".", 1), n / 256, n % 256]


func _new_code() -> String:
	while true:
		var c := ""
		for i in 4:
			c += CODE_CHARS[rng.randi_range(0, CODE_CHARS.length() - 1)]
		if not rooms.has(c):
			return c
	return ""


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
