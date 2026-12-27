class_name GameRules
## Agreed house rules. Change values here, not in the game code.

const COWRIES := 4               # 4 shells: 1-3 = face-up count, all up = Chamma (4), all down = Ashta (8)
const PAWNS_PER_PLAYER := 4
const START_LIVES := 3           # lost by letting the turn timer run out
const MAX_BONUS_STREAK := 3      # this many bonus throws in a row cancels the turn
const TURN_SECONDS := 10.0
const MUST_CAPTURE_TO_ENTER := true


static func throw_value(ups: int) -> int:
	if ups == 0:
		return 8
	return ups


static func is_bonus(ups: int) -> bool:
	return ups == 0 or ups == COWRIES


static func throw_name(ups: int) -> String:
	if ups == 0:
		return "ASHTA!"
	if ups == COWRIES:
		return "CHAMMA!"
	return str(ups)
