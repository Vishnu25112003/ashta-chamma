class_name GameRules
## Agreed house rules. Change values here, not in the game code.

const COWRIES := 6               # each shell falls up or down by chance; the shells up are the points
const ASHTA := 12                # all shells down
const PAWNS_PER_PLAYER := 6
const FIRST_ENTRY := [1]         # pawns start outside: throws that bring in a player's first pawn of the match
const ENTRY := [1, 5]            # and every pawn after that, captured ones too
const START_LIVES := 3           # lost by letting the turn timer run out
const MAX_BONUS_STREAK := 3      # this many bonus throws in a row cancels the turn
const TURN_SECONDS := 10.0
const MUST_CAPTURE_TO_ENTER := true


static func throw_value(ups: int) -> int:
	if ups == 0:
		return ASHTA
	return ups


static func is_bonus(ups: int) -> bool:
	return ups == 0 or ups == COWRIES


static func throw_name(ups: int) -> String:
	if ups == 0:
		return "ASHTA!"
	if ups == COWRIES:
		return "CHAMMA!"
	return str(ups)
