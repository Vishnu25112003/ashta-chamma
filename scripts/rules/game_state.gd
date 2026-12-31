class_name GameState
extends RefCounted
## Pure game rules, no visuals. Every action returns a result Dictionary with an
## "events" Array the presentation layer plays back in order. Kept engine-node-free so
## the same code can later run on an authoritative server.

enum Phase { THROW, MOVE, GAME_OVER }

const OUTSIDE := -1  # waiting to come onto the start square (path index 0)
const REMOVED := -2

var seats: Array[int] = []          # seats in play, in anti-clockwise turn order
var pawns: Array = []               # pawns[seat] = Array[int] of path indices (or OUTSIDE, REMOVED)
var has_captured: Array[bool] = [false, false, false, false]
var has_entered: Array[bool] = [false, false, false, false]  # brought in a pawn this match
var lives: Array[int] = []
var is_out: Array[bool] = [false, false, false, false]
var rank: Array[int] = [0, 0, 0, 0]  # 0 = still playing
var next_rank := 1
var current := 0
var phase := Phase.THROW
var rolls: Array[int] = []          # throw values waiting to be spent this turn
var bonus_streak := 0
var pending_bonus := 0              # extra throws earned by captures / reaching home
var rng := RandomNumberGenerator.new()


func _init(player_seats: Array[int], rng_seed: int = -1) -> void:
	seats = player_seats.duplicate()
	seats.sort()
	for s in 4:
		var arr: Array[int] = []
		if seats.has(s):
			for p in GameRules.PAWNS_PER_PLAYER:
				arr.append(OUTSIDE)
		pawns.append(arr)
		lives.append(GameRules.START_LIVES)
	if rng_seed >= 0:
		rng.seed = rng_seed
	else:
		rng.randomize()
	current = seats[0]


## Plain-data snapshot for sending over the network.
func to_dict() -> Dictionary:
	return {
		"seats": seats.duplicate(), "pawns": pawns.duplicate(true), "has_captured": has_captured.duplicate(),
		"has_entered": has_entered.duplicate(),
		"lives": lives.duplicate(), "is_out": is_out.duplicate(), "rank": rank.duplicate(),
		"next_rank": next_rank, "current": current, "phase": phase, "rolls": rolls.duplicate(),
		"bonus_streak": bonus_streak, "pending_bonus": pending_bonus,
	}


static func from_dict(d: Dictionary) -> GameState:
	var s: Array[int] = []
	s.assign(d["seats"])
	var g := GameState.new(s, 0)
	g.pawns.clear()
	for arr in d["pawns"]:
		var a: Array[int] = []
		a.assign(arr)
		g.pawns.append(a)
	g.has_captured.assign(d["has_captured"])
	g.has_entered.assign(d.get("has_entered", [true, true, true, true]))  # missing: a game server older than this app
	g.lives.assign(d["lives"])
	g.is_out.assign(d["is_out"])
	g.rank.assign(d["rank"])
	g.rolls.assign(d["rolls"])
	g.next_rank = d["next_rank"]
	g.current = d["current"]
	g.phase = d["phase"]
	g.bonus_streak = d["bonus_streak"]
	g.pending_bonus = d["pending_bonus"]
	return g


func is_active(seat: int) -> bool:
	return seats.has(seat) and rank[seat] == 0 and not is_out[seat]


func pawn_cell(seat: int, pawn: int) -> Vector2i:
	return BoardPath.cell(seat, pawns[seat][pawn])


func throw_cowries() -> Dictionary:
	var ups := 0
	for i in GameRules.COWRIES:
		if rng.randf() < 0.5:
			ups += 1
	return apply_throw(ups)


## Deterministic throw (used by tests and later by the network server).
func apply_throw(ups: int) -> Dictionary:
	if phase != Phase.THROW:
		return {"ok": false}
	var ev: Array = []
	var value := GameRules.throw_value(ups)
	var bonus := GameRules.is_bonus(ups)
	var res := {"ok": true, "kind": "throw", "seat": current, "ups": ups, "value": value, "bonus": bonus, "events": ev}
	if bonus:
		bonus_streak += 1
		if bonus_streak >= GameRules.MAX_BONUS_STREAK:
			ev.append({"type": "cancelled", "seat": current})
			_end_turn(ev)
			return res
		rolls.append(value)
		ev.append({"type": "bonus_throw", "seat": current})
	else:
		bonus_streak = 0
		rolls.append(value)
		phase = Phase.MOVE
		_resolve(ev)
	return res


## Throws that bring a pawn of this player onto the board.
func entry_rolls(seat: int) -> Array:
	return GameRules.ENTRY if has_entered[seat] else GameRules.FIRST_ENTRY


func can_move(seat: int, pawn: int, roll: int) -> bool:
	var idx: int = pawns[seat][pawn]
	if idx == OUTSIDE:
		return entry_rolls(seat).has(roll)
	if idx == REMOVED or idx >= BoardPath.LAST:
		return false
	var to := idx + roll
	if to > BoardPath.LAST:
		return false  # exact throw needed to reach the centre
	if GameRules.MUST_CAPTURE_TO_ENTER and to >= BoardPath.OUTER_LEN and not has_captured[seat]:
		return false
	return not _held(seat, BoardPath.cell(seat, to))


## Two pawns of one player on a square hold it: nobody else can land there. (On X squares everybody is safe anyway.)
func _held(seat: int, c: Vector2i) -> bool:
	if BoardPath.is_safe(c):
		return false
	for os in seats:
		if os != seat and is_holding(os, c):
			return true
	return false


func is_holding(seat: int, c: Vector2i) -> bool:
	return pawns[seat].count(BoardPath.path(seat).find(c)) >= 2


## Legal moves for the current player: [{pawn, roll_index, roll, from, to}].
func legal_moves() -> Array:
	var out: Array = []
	if phase != Phase.MOVE:
		return out
	var seen_rolls: Array[int] = []
	for ri in rolls.size():
		var r := rolls[ri]
		if seen_rolls.has(r):
			continue
		seen_rolls.append(r)
		var seen_idx: Array[int] = []
		for p in pawns[current].size():
			var idx: int = pawns[current][p]
			if seen_idx.has(idx):
				continue  # pawns on the same square are interchangeable
			if can_move(current, p, r):
				seen_idx.append(idx)
				out.append({"pawn": p, "roll_index": ri, "roll": r, "from": idx, "to": 0 if idx == OUTSIDE else idx + r})
	return out


func move(pawn: int, roll_index: int) -> Dictionary:
	if phase != Phase.MOVE or roll_index < 0 or roll_index >= rolls.size():
		return {"ok": false}
	if pawn < 0 or pawn >= pawns[current].size():
		return {"ok": false}
	var seat := current
	var r := rolls[roll_index]
	if not can_move(seat, pawn, r):
		return {"ok": false}
	rolls.remove_at(roll_index)
	var from: int = pawns[seat][pawn]
	var to := 0 if from == OUTSIDE else from + r
	has_entered[seat] = true
	pawns[seat][pawn] = to
	var ev: Array = []
	var captured: Array = []
	var c := BoardPath.cell(seat, to)
	if not BoardPath.is_safe(c):
		for os in seats:
			if os == seat:
				continue
			for op in pawns[os].size():
				var oi: int = pawns[os][op]
				if oi >= 0 and BoardPath.cell(os, oi) == c:
					pawns[os][op] = OUTSIDE
					captured.append({"seat": os, "pawn": op})
	var res := {"ok": true, "kind": "move", "seat": seat, "pawn": pawn, "from": from, "to": to,
		"captured": captured, "home": to == BoardPath.LAST, "events": ev}
	if not captured.is_empty():
		has_captured[seat] = true
		pending_bonus += 1
		ev.append({"type": "capture", "seat": seat, "count": captured.size()})
	if to == BoardPath.LAST:
		if _all_home(seat):
			rank[seat] = next_rank
			next_rank += 1
			ev.append({"type": "finished", "seat": seat, "rank": rank[seat]})
			_end_turn(ev)
			return res
		pending_bonus += 1
		ev.append({"type": "home", "seat": seat})
	_resolve(ev)
	return res


## Turn timer ran out: lose a life, then act automatically (or go out at 0 lives).
func timeout() -> Dictionary:
	if phase == Phase.GAME_OVER:
		return {"ok": false}
	var seat := current
	var ev: Array = []
	lives[seat] -= 1
	ev.append({"type": "life_lost", "seat": seat, "lives": lives[seat]})
	var res := {"ok": true, "kind": "timeout", "seat": seat, "events": ev, "action": {}}
	if lives[seat] <= 0:
		is_out[seat] = true
		for p in pawns[seat].size():
			pawns[seat][p] = REMOVED
		ev.append({"type": "out", "seat": seat})
		_end_turn(ev)
		return res
	if phase == Phase.THROW:
		res["action"] = throw_cowries()
	else:
		var lm := legal_moves()
		res["action"] = move(lm[0]["pawn"], lm[0]["roll_index"])
	return res


## True when no throw at all would let this player move.
func _stuck(seat: int) -> bool:
	for p in pawns[seat].size():
		for ups in GameRules.COWRIES + 1:
			if can_move(seat, p, GameRules.throw_value(ups)):
				return false
	return true


func _all_home(seat: int) -> bool:
	for i: int in pawns[seat]:
		if i != BoardPath.LAST:
			return false
	return true


## After a move-phase change: discard unusable throws, grant earned throws, or end the turn.
func _resolve(ev: Array) -> void:
	while phase == Phase.MOVE:
		if rolls.is_empty():
			if pending_bonus > 0:
				pending_bonus -= 1
				phase = Phase.THROW
				ev.append({"type": "extra_throw", "seat": current})
			else:
				_end_turn(ev)
			return
		if legal_moves().is_empty():
			ev.append({"type": "no_move", "seat": current, "rolls": rolls.duplicate()})
			rolls.clear()
			continue
		return


func _end_turn(ev: Array) -> void:
	rolls.clear()
	pending_bonus = 0
	bonus_streak = 0
	var active: Array[int] = []
	for s in seats:
		if is_active(s):
			active.append(s)
	if active.size() <= 1:
		if active.size() == 1:
			rank[active[0]] = next_rank
			next_rank += 1
			ev.append({"type": "finished", "seat": active[0], "rank": rank[active[0]]})
		phase = Phase.GAME_OVER
		ev.append({"type": "game_over"})
		return
	if active.all(_stuck):  # everybody waits at the locked inside and nobody is left to capture
		for s in active:
			has_captured[s] = true
		ev.append({"type": "inside_open", "seat": current})
	var i := seats.find(current)
	while true:
		i = (i + 1) % seats.size()
		if is_active(seats[i]):
			break
	current = seats[i]
	phase = Phase.THROW
	ev.append({"type": "turn", "seat": current})
