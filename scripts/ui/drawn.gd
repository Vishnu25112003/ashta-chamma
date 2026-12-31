class_name Drawn
extends Control
## Small pictures painted in code, so they stay sharp at any size and need no art files: portrait
## frames, chat emojis, flags, the streak flame and light rays.

var _paint: Callable


func _init(side: Vector2, paint: Callable) -> void:
	custom_minimum_size = side
	size = side
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paint = paint


func _draw() -> void:
	_paint.call(self)


func _disc(at: Vector2, r: float, c: Color) -> void:
	draw_circle(at, r, c, true, -1.0, true)


func _ring(at: Vector2, r: float, w: float, c: Color) -> void:
	draw_arc(at, r, 0, TAU, 64, c, w, true)


## An ellipse of half sizes `half`, turned by `a`.
func _oval(at: Vector2, half: Vector2, a: float, c: Color) -> void:
	var pts := PackedVector2Array()
	for i in 20:
		pts.append(at + Vector2(cos(TAU * i / 20) * half.x, sin(TAU * i / 20) * half.y).rotated(a))
	draw_colored_polygon(pts, c)


# ---------------------------------------------------------------- portrait frames

## One per Profile.FRAMES: [dark metal, bright metal, jewel, ornament, how many].
const FRAME_LOOKS := [
	["#7a4a12", "#f0b63e", "#a3263a", "", 0], ["#5c0d18", "#e0404f", "#ffd35c", "", 0], ["#1c4a16", "#6fc24a", "#d8f08a", "leaf", 14],
	["#153f73", "#59a8f0", "#d9efff", "", 0], ["#6b3a10", "#d9902e", "#fff0cf", "bead", 20], ["#8a4a00", "#ffb52b", "#ff7a1a", "petal", 16],
	["#596270", "#e8eef5", "#7fc4ff", "bead", 12], ["#6b4a20", "#e7c27a", "#fff3dc", "shell", 10], ["#7a1f4c", "#f58abb", "#ffe1ee", "petal", 12],
	["#0b4a36", "#2fc48d", "#c9ffe9", "gem", 8], ["#8a4a00", "#ffd84a", "#fff3b0", "ray", 16], ["#0c3f5c", "#1fa3a8", "#3b62e0", "feather", 13],
	["#6b2a10", "#e8913c", "#ffd98a", "temple", 1], ["#3c1a6b", "#a06af0", "#ffd35c", "gem", 10], ["#8a5a00", "#ffd84a", "#e0203c", "crown", 14],
]


## The frame alone; the portrait's opening is FRAME_HOLE of its size.
const FRAME_HOLE := 0.66

static func frame(i: int, side: float) -> Drawn:
	var look: Array = FRAME_LOOKS[clampi(i, 0, FRAME_LOOKS.size() - 1)]
	return Drawn.new(Vector2(side, side), func(c: Drawn) -> void: c._frame(side, Color(look[0]), Color(look[1]), Color(look[2]), look[3], look[4]))


## A portrait in the frame its player has chosen.
static func portrait(avatar: int, frame_i: int, side: float, felt := Color("#7a2030")) -> Control:
	var root := Control.new()
	root.custom_minimum_size = Vector2(side, side)
	root.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	root.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hole := side * (FRAME_HOLE + 0.04)
	var face := UIKit.avatar(avatar, hole, felt, "")
	face.position = Vector2.ONE * (side - hole) / 2
	face.size = face.custom_minimum_size
	root.add_child(face)
	root.add_child(frame(frame_i, side))
	return root


func _frame(side: float, dark: Color, bright: Color, jewel: Color, ornament: String, n: int) -> void:
	var m := Vector2.ONE * side / 2
	var r := side * FRAME_HOLE / 2 + side * 0.03
	var o := side * 0.44  # where ornaments sit
	for k in n:
		var a := TAU * k / n - PI / 2
		var d := Vector2.from_angle(a)
		match ornament:
			"leaf", "petal":
				var half := Vector2(side * 0.07, side * (0.026 if ornament == "leaf" else 0.045))
				_oval(m + d * o * 0.96, half * 1.18, a, dark)
				_oval(m + d * o * 0.96, half, a, bright)
				_oval(m + d * o * 0.95, half * 0.45, a, jewel)
			"bead":
				_disc(m + d * o * 0.96, side * 0.036, dark)
				_disc(m + d * o * 0.96, side * 0.028, jewel)
			"shell":
				_oval(m + d * o * 0.97, Vector2(side * 0.062, side * 0.043), a + PI / 2, dark)
				_oval(m + d * o * 0.97, Vector2(side * 0.052, side * 0.034), a + PI / 2, jewel)
				draw_line(m + d * o * 0.97 - d.orthogonal() * side * 0.038, m + d * o * 0.97 + d.orthogonal() * side * 0.038, dark, side * 0.012, true)
			"ray":
				var w := d.orthogonal() * side * 0.04
				draw_colored_polygon([m + d * r + w, m + d * side * (0.5 if k % 2 == 0 else 0.46), m + d * r - w], bright)
			"gem":
				_gem(m + d * o * 0.97, side * 0.045, dark, jewel)
			"feather":
				var b := PI / 2 + PI + (k - (n - 1) / 2.0) * 0.27  # a fan over the top
				var f := Vector2.from_angle(b)
				_oval(m + f * o * 0.95, Vector2(side * 0.085, side * 0.042), b, dark)
				_oval(m + f * o * 0.97, Vector2(side * 0.07, side * 0.033), b, bright)
				_disc(m + f * o * 1.0, side * 0.026, Color("#ffd35c"))
				_disc(m + f * o * 1.0, side * 0.016, jewel)
			"crown":
				_gem(m + d * o * 0.93, side * 0.03, dark, jewel if k % 2 else Color("#fff3d6"))
	_ring(m, r + side * 0.02, side * 0.085, dark)
	_ring(m, r + side * 0.02, side * 0.06, bright)
	draw_arc(m, r + side * 0.032, PI * 1.05, PI * 1.75, 32, bright.lightened(0.6), side * 0.014, true)
	draw_arc(m, r + side * 0.006, PI * 0.1, PI * 0.8, 32, bright.darkened(0.3), side * 0.016, true)
	match ornament:
		"temple":  # a stepped tower on top, lamps at the sides
			for step in 4:
				var w := side * (0.15 - step * 0.035)
				var y := side * (0.15 - step * 0.04)
				draw_rect(Rect2(m.x - w - side * 0.01, y - side * 0.01, w * 2 + side * 0.02, side * 0.05), dark)
				draw_rect(Rect2(m.x - w, y, w * 2, side * 0.034), bright if step % 2 == 0 else jewel)
			_disc(Vector2(m.x, side * 0.02), side * 0.02, jewel)
			for a in [0.0, PI / 2, PI]:
				_gem(m + Vector2.from_angle(a) * (r + side * 0.02), side * 0.04, dark, jewel)
		"crown":
			var top := side * 0.13
			var pts := PackedVector2Array([Vector2(-0.17, 0.05), Vector2(-0.2, -0.1), Vector2(-0.09, -0.03), Vector2(0, -0.13), Vector2(0.09, -0.03), Vector2(0.2, -0.1), Vector2(0.17, 0.05)])
			for i in pts.size():
				pts[i] = Vector2(m.x, top) + pts[i] * side
			draw_colored_polygon(pts, bright)
			pts.append(pts[0])
			draw_polyline(pts, dark, side * 0.014, true)
			for i in 3:
				_disc(Vector2(m.x + (i - 1) * side * 0.09, top + side * 0.015), side * 0.022, jewel)
		"":
			for a in [0.0, PI / 2, PI, PI * 1.5]:
				_gem(m + Vector2.from_angle(a) * (r + side * 0.02), side * 0.042, dark, jewel)


func _gem(at: Vector2, r: float, dark: Color, c: Color) -> void:
	for e: Array in [[r * 1.3, dark], [r, c]]:
		draw_colored_polygon([at + Vector2(0, -e[0]), at + Vector2(e[0], 0), at + Vector2(0, e[0]), at + Vector2(-e[0], 0)], e[1])
	draw_colored_polygon([at + Vector2(0, -r), at + Vector2(r * 0.35, -r * 0.2), at + Vector2(-r, 0)], c.lightened(0.5))


# ---------------------------------------------------------------- chat emojis

const EMOJIS: Array[String] = ["Happy", "Laughing", "Cool", "In love", "Surprised", "Sad", "Angry", "Thinking"]


static func emoji(i: int, side: float) -> Drawn:
	return Drawn.new(Vector2(side, side), func(c: Drawn) -> void: c._emoji(i, side))


func _emoji(i: int, s: float) -> void:
	var m := Vector2(s, s) / 2
	var ink := Color("#4a2408")
	var face := Color("#ff7a4a") if i == 6 else Color("#ffd23f")
	_disc(m, s * 0.47, face.darkened(0.35))
	_disc(m, s * 0.44, face)
	_oval(m + Vector2(-0.12, -0.26) * s, Vector2(0.17, 0.07) * s, -0.5, face.lightened(0.45))
	var el := m + Vector2(-0.16, -0.07) * s
	var er := m + Vector2(0.16, -0.07) * s
	var mouth := m + Vector2(0, 0.12) * s
	var w := s * 0.045
	match i:
		0:
			for e: Vector2 in [el, er]:
				_oval(e, Vector2(0.05, 0.075) * s, 0, ink)
				_disc(e + Vector2(0.015, -0.03) * s, s * 0.018, Color.WHITE)
			draw_arc(m, s * 0.25, PI * 0.15, PI * 0.85, 24, ink, w, true)
		1:
			for e: Vector2 in [el, er]:
				draw_arc(e + Vector2(0, 0.03) * s, s * 0.075, PI * 1.1, PI * 1.9, 12, ink, w, true)
			var open := PackedVector2Array()
			for k in 17:
				open.append(m + Vector2(0, 0.05) * s + Vector2.from_angle(PI * k / 16) * s * 0.26)
			draw_colored_polygon(open, ink)
			_oval(m + Vector2(0, 0.23) * s, Vector2(0.13, 0.06) * s, 0, Color("#ff5a5a"))
			draw_rect(Rect2(m + Vector2(-0.2, 0.05) * s, Vector2(0.4, 0.055) * s), Color.WHITE)
			for e: Vector2 in [Vector2(-0.33, 0.02), Vector2(0.33, 0.02)]:
				_oval(m + e * s, Vector2(0.05, 0.08) * s, 0, Color("#58b8ff"))
		2:
			for e: Vector2 in [el, er]:
				draw_colored_polygon([e + Vector2(-0.14, -0.07) * s, e + Vector2(0.14, -0.07) * s, e + Vector2(0.1, 0.08) * s, e + Vector2(-0.1, 0.08) * s], Color("#20140c"))
				draw_line(e + Vector2(-0.07, 0.03) * s, e + Vector2(0.0, -0.04) * s, Color(1, 1, 1, 0.6), s * 0.025, true)
			draw_line(m + Vector2(-0.42, -0.14) * s, m + Vector2(0.42, -0.14) * s, Color("#20140c"), s * 0.04, true)
			draw_arc(m + Vector2(0.03, 0.02) * s, s * 0.2, PI * 0.15, PI * 0.7, 20, ink, w, true)
		3:
			for e: Vector2 in [el, er]:
				for side in [-1, 1]:
					_disc(e + Vector2(side * 0.045, -0.03) * s, s * 0.062, Color("#e8203c"))
				draw_colored_polygon([e + Vector2(-0.1, 0.0) * s, e + Vector2(0.1, 0.0) * s, e + Vector2(0, 0.12) * s], Color("#e8203c"))
			draw_arc(m + Vector2(0, 0.02) * s, s * 0.22, PI * 0.12, PI * 0.88, 24, ink, w, true)
		4:
			for e: Vector2 in [el, er]:
				_disc(e, s * 0.085, Color.WHITE)
				_disc(e, s * 0.04, ink)
				draw_arc(e + Vector2(0, -0.08) * s, s * 0.09, PI * 1.2, PI * 1.8, 12, ink, w * 0.7, true)
			_oval(mouth + Vector2(0, 0.08) * s, Vector2(0.08, 0.11) * s, 0, ink)
		5:
			for e: Vector2 in [el, er]:
				_oval(e, Vector2(0.045, 0.065) * s, 0, ink)
			draw_line(el + Vector2(-0.09, -0.08) * s, el + Vector2(0.06, -0.14) * s, ink, w * 0.8, true)
			draw_line(er + Vector2(0.09, -0.08) * s, er + Vector2(-0.06, -0.14) * s, ink, w * 0.8, true)
			draw_arc(m + Vector2(0, 0.33) * s, s * 0.17, PI * 1.2, PI * 1.8, 20, ink, w, true)
			_oval(el + Vector2(-0.03, 0.17) * s, Vector2(0.045, 0.085) * s, 0, Color("#58b8ff"))
		6:
			for e: Vector2 in [el, er]:
				_oval(e + Vector2(0, 0.02) * s, Vector2(0.045, 0.055) * s, 0, ink)
			draw_line(el + Vector2(-0.1, -0.12) * s, el + Vector2(0.09, -0.03) * s, ink, w * 1.2, true)
			draw_line(er + Vector2(0.1, -0.12) * s, er + Vector2(-0.09, -0.03) * s, ink, w * 1.2, true)
			draw_rect(Rect2(m + Vector2(-0.17, 0.13) * s, Vector2(0.34, 0.12) * s), ink)
			for k in 4:
				draw_rect(Rect2(m + Vector2(-0.155 + k * 0.08, 0.145) * s, Vector2(0.065, 0.09) * s), Color.WHITE)
		7:
			for e: Vector2 in [el, er]:
				_disc(e, s * 0.075, Color.WHITE)
				_disc(e + Vector2(0.03, -0.035) * s, s * 0.036, ink)
			draw_line(er + Vector2(-0.08, -0.15) * s, er + Vector2(0.1, -0.17) * s, ink, w * 0.8, true)
			draw_line(mouth + Vector2(-0.1, 0.06) * s, mouth + Vector2(0.12, 0.02) * s, ink, w, true)
			_disc(m + Vector2(-0.14, 0.33) * s, s * 0.09, face.darkened(0.15))


# ---------------------------------------------------------------- flags, flame, rays

const COUNTRIES: Array[String] = ["IN", "BD", "NP", "LK", "PK", "AE", "SA", "MY", "SG", "GB", "US", "CA", "AU"]


## Flags of plain stripes are painted; others show the country's two letters.
static func flag(country: String, height: float) -> Control:
	var side := Vector2(height * 1.45, height)
	var c := Drawn.new(side, func(d: Drawn) -> void:
		var full := Rect2(Vector2.ZERO, side)
		match country:
			"IN":
				for i in 3:
					d.draw_rect(Rect2(0, side.y * i / 3, side.x, side.y / 3 + 0.5), [Color("#ff9933"), Color.WHITE, Color("#138808")][i])
				d._ring(side / 2, side.y * 0.13, maxf(1.0, side.y * 0.035), Color("#000080"))
				for k in 12:
					d.draw_line(side / 2, side / 2 + Vector2.from_angle(TAU * k / 12) * side.y * 0.13, Color("#000080"), 1.0, true)
			"BD":
				d.draw_rect(full, Color("#006a4e"))
				d._disc(side * Vector2(0.45, 0.5), side.y * 0.3, Color("#f42a41"))
			"AE":
				for i in 3:
					d.draw_rect(Rect2(0, side.y * i / 3, side.x, side.y / 3 + 0.5), [Color("#00732f"), Color.WHITE, Color.BLACK][i])
				d.draw_rect(Rect2(0, 0, side.x * 0.26, side.y), Color("#ff0000"))
			_:
				d.draw_rect(full, Color("#1c3f7a"))
		d.draw_rect(full, Color(1, 0.9, 0.7, 0.7), false, 2.0))
	if not country in ["IN", "BD", "AE"]:
		var l := UIKit.label(country if country != "" else "?", int(height * 0.6), Color.WHITE, 0)
		l.add_theme_font_override("font", UIKit.font(800))
		l.set_anchors_preset(Control.PRESET_FULL_RECT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		c.add_child(l)
	return c


## One day of the streak: burning, or an empty outline.
static func flame(lit: bool, side: float) -> Drawn:
	return Drawn.new(Vector2(side, side), func(d: Drawn) -> void:
		var shape := func(k: float) -> PackedVector2Array:
			var pts := PackedVector2Array()
			for p: Vector2 in [Vector2(0, -0.48), Vector2(0.1, -0.25), Vector2(0.27, -0.08), Vector2(0.33, 0.14), Vector2(0.25, 0.34), Vector2(0.08, 0.45),
					Vector2(-0.1, 0.45), Vector2(-0.27, 0.33), Vector2(-0.33, 0.12), Vector2(-0.24, -0.1), Vector2(-0.14, 0.0), Vector2(-0.1, -0.24)]:
				pts.append(Vector2(side / 2, side * 0.95) + (p - Vector2(0, 0.45)) * side * k)
			return pts
		if lit:
			d.draw_colored_polygon(shape.call(1.0), Color("#e0301e"))
			d.draw_colored_polygon(shape.call(0.8), Color("#ff8a1f"))
			d.draw_colored_polygon(shape.call(0.5), Color("#ffe45c"))
		else:
			d.draw_colored_polygon(shape.call(0.95), Color(0, 0, 0, 0.45))
			var line: PackedVector2Array = shape.call(0.95)
			line.append(line[0])
			d.draw_polyline(line, Color("#c0502a"), 3.0, true))


## Slowly turning beams of light behind something special.
static func rays(side: float, color := Color("#ffd35c")) -> Drawn:
	var c := Drawn.new(Vector2(side, side), func(d: Drawn) -> void:
		var m := Vector2.ONE * side / 2
		for k in 12:
			var a := TAU * k / 12
			d.draw_polygon([m, m + Vector2.from_angle(a - 0.12) * side / 2, m + Vector2.from_angle(a + 0.12) * side / 2],
				[Color(color, 0.55), Color(color, 0.0), Color(color, 0.0)]))
	c.pivot_offset = Vector2.ONE * side / 2
	c.ready.connect(func() -> void: c.create_tween().set_loops().tween_property(c, "rotation", TAU, 14.0).as_relative())
	return c


## An envelope for the inbox button.
static func mail(side: float) -> Drawn:
	return Drawn.new(Vector2(side, side), func(d: Drawn) -> void:
		var r := Rect2(side * 0.06, side * 0.2, side * 0.88, side * 0.62)
		d.draw_rect(r, Color("#f4b93c"))
		d.draw_colored_polygon([r.position, r.position + Vector2(r.size.x, 0), r.get_center() + Vector2(0, side * 0.1)], Color("#ffe08a"))
		d.draw_polyline([r.position, r.get_center() + Vector2(0, side * 0.1), r.position + Vector2(r.size.x, 0)], Color("#7a4a12"), side * 0.045, true)
		d.draw_rect(r, Color("#7a4a12"), false, side * 0.045))


## Three lines: the menu button.
static func menu(side: float) -> Drawn:
	return Drawn.new(Vector2(side, side), func(d: Drawn) -> void:
		for y in [0.26, 0.5, 0.74]:
			d.draw_line(Vector2(side * 0.2, side * y), Vector2(side * 0.8, side * y), Color("#ffd35c"), side * 0.12, true))
