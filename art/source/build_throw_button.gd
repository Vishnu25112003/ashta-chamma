# Puts six cowries (art/ui/cowrie_icon.png) on the round button, over the four it was drawn with. Run it once on
# the four-shell picture from git:  godot --headless --path . --script res://art/source/build_throw_button.gd
extends SceneTree

const SHELLS := [[Vector2(124, 104), -24.0], [Vector2(200, 88), 0.0], [Vector2(276, 104), 24.0],
	[Vector2(116, 196), -14.0], [Vector2(200, 184), 0.0], [Vector2(284, 196), 14.0]]
const TALL := 92.0


func _initialize() -> void:
	var img := Image.load_from_file("res://art/ui/throw_button.png")
	var shell := Image.load_from_file("res://art/ui/cowrie_icon.png")
	shell.convert(Image.FORMAT_RGBA8)
	img.convert(Image.FORMAT_RGBA8)
	for y in range(48, 262):  # plain felt: the usual red of each row
		var reds: Array[Color] = []
		for x in 400:
			var c := img.get_pixel(x, y)
			if Vector2(x - 200, y - 200).length() < 158 and c.g < 0.13 and c.r > 0.3:
				reds.append(c)
		reds.sort_custom(func(a: Color, b: Color) -> bool: return a.r < b.r)
		for x in range(68, 338):
			if Vector2(x - 200, y - 200).length() < 160 and not reds.is_empty():
				img.set_pixel(x, y, reds[reds.size() * 2 / 3])
	for shadow: bool in [true, false]:
		for s: Array in SHELLS:
			_stamp(img, shell, s[0] + (Vector2(3, 7) if shadow else Vector2.ZERO), deg_to_rad(s[1]), shadow)
	img.save_png("res://art/ui/throw_button.png")
	quit()


func _stamp(img: Image, shell: Image, at: Vector2, turn: float, shadow: bool) -> void:
	var k := shell.get_height() / TALL
	for y in range(int(at.y - TALL), int(at.y + TALL)):
		for x in range(int(at.x - TALL), int(at.x + TALL)):
			var sum := Color(0, 0, 0, 0)
			for i in 16:  # smooth edges
				var p := (Vector2(x + (i % 4) / 4.0, y + (i / 4) / 4.0) - at).rotated(-turn) * k + Vector2(shell.get_size()) / 2
				if p.x >= 0 and p.y >= 0 and p.x < shell.get_width() and p.y < shell.get_height():
					var c := shell.get_pixelv(Vector2i(p))
					sum += Color(c.r * c.a, c.g * c.a, c.b * c.a, c.a) / 16.0
			if sum.a > 0.0:
				var over := Color(0.12, 0.0, 0.01, sum.a * 0.45) if shadow else Color(sum.r / sum.a, sum.g / sum.a, sum.b / sum.a, sum.a)
				img.set_pixel(x, y, img.get_pixel(x, y).blend(over))
