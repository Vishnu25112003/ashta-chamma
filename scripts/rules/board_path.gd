class_name BoardPath
## 7x7 board geometry. Cells are Vector2i(col, row), row 6 = bottom (seat 0).
## Path per seat: 24 outer (anti-clockwise, all of it) -> diagonally onto the middle ring's X box -> 16 middle
## (clockwise, past the other three X boxes) -> 8 inner (clockwise) -> straight into the centre. Every square is used.

const SIZE := 7
const OUTER_LEN := 24
const LAST := 48  # index of the centre square (home)
const CENTER := Vector2i(3, 3)
const SAFE := [
	Vector2i(3, 6), Vector2i(6, 3), Vector2i(3, 0), Vector2i(0, 3),  # starts
	Vector2i(1, 1), Vector2i(5, 1), Vector2i(1, 5), Vector2i(5, 5),  # middle-ring corners
	Vector2i(3, 3),  # centre
]

static var _paths: Array = []


static func path(seat: int) -> Array:
	if _paths.is_empty():
		var base := _build_base()
		for s in 4:
			var p: Array = []
			for c in base:
				p.append(_rotate(c, s))
			_paths.append(p)
	return _paths[seat]


static func cell(seat: int, index: int) -> Vector2i:
	return path(seat)[index]


static func is_safe(c: Vector2i) -> bool:
	return SAFE.has(c)


static func _build_base() -> Array:
	var p: Array = []
	p.append_array(_walk(Vector2i(3, 6), Vector2i(1, 0), 0, 6, OUTER_LEN, true))
	p.append_array(_walk(Vector2i(1, 5), Vector2i(0, -1), 1, 5, 16, false))
	p.append_array(_walk(Vector2i(2, 4), Vector2i(0, -1), 2, 4, 8, false))
	p.append(CENTER)
	return p


## Walks n cells around the square ring [lo..hi], turning at the corners.
## Screen coordinates (row grows downward): anti-clockwise turn is (dx,dy)->(dy,-dx).
static func _walk(start: Vector2i, dir: Vector2i, lo: int, hi: int, n: int, ccw: bool) -> Array:
	var out: Array = []
	var pos := start
	for i in n:
		out.append(pos)
		var nxt := pos + dir
		if nxt.x < lo or nxt.x > hi or nxt.y < lo or nxt.y > hi:
			dir = Vector2i(dir.y, -dir.x) if ccw else Vector2i(-dir.y, dir.x)
			nxt = pos + dir
		pos = nxt
	return out


## Rotates a cell 90 degrees anti-clockwise around the centre, `times` times.
static func _rotate(c: Vector2i, times: int) -> Vector2i:
	var d := c - CENTER
	for i in times:
		d = Vector2i(d.y, -d.x)
	return CENTER + d
