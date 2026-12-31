class_name GameBot
## Simple computer player: scores every legal move and picks the best.


static func choose(g: GameState) -> Dictionary:
	var best := {}
	var best_score := -INF
	for m: Dictionary in g.legal_moves():
		var s := score(g, m)
		if s > best_score:
			best_score = s
			best = m
	return best


static func score(g: GameState, m: Dictionary) -> float:
	var seat := g.current
	var from: int = m["from"]
	var to: int = m["to"]
	var v := float(to - from) * 0.5 + to * 0.05
	if to == BoardPath.LAST:
		v += 80.0
	var c := BoardPath.cell(seat, to)
	if BoardPath.is_safe(c) or to > 0 and g.pawns[seat].has(to):  # an X square, or holding it with another pawn
		v += 15.0
	else:
		for os in g.seats:
			if os == seat:
				continue
			for oi: int in g.pawns[os]:
				if oi >= 0 and BoardPath.cell(os, oi) == c:
					v += 100.0
		v -= _danger(g, seat, c) * 12.0
	if from > 0 and (BoardPath.is_safe(BoardPath.cell(seat, from)) or g.pawns[seat].count(from) == 2):
		v -= 8.0  # leaving a safe square, or a pawn that needs this one
	return v


## How many opponent pawns could land on cell c with one throw.
static func _danger(g: GameState, seat: int, c: Vector2i) -> int:
	var n := 0
	for os in g.seats:
		if os == seat or not g.is_active(os):
			continue
		var target := BoardPath.path(os).find(c)
		if target < 0:
			continue
		for oi: int in g.pawns[os]:
			if oi < 0 or oi >= target:
				continue
			var d := target - oi
			if d <= GameRules.COWRIES or d == GameRules.ASHTA:
				if target < BoardPath.OUTER_LEN or g.has_captured[os]:
					n += 1
	return n
