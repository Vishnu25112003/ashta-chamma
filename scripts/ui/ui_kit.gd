class_name UIKit
## Shared look for menus and HUD, matching the app logo: a warm wooden room, dark carved wood,
## maroon and polished gold (art in res://art/ui, made by art/source/build_ui.py). Static
## helpers that build ready-styled widgets.

const CREAM := Color("#fff3d6")
const GOLD := Color("#ffd35c")
const DARK := Color("#2a1a0e")
const MUTED := Color("#dcc3a0")
const GOOD := Color("#8cf08f")
const BAD := Color("#ff7b5c")
const WELL := Color("#1d0d07")  # dark wood, behind text
const RUBY := Color("#8a1a2c")
const EDGE := Color("#7a5230")  # dim border on dark wood
const FRAME := Color("#d9a441")  # gold border

const PANEL_MARGIN := 64.0  # corner size of panel_ornate.png
const FRAME_MARGIN := 56.0  # corner size of frame_card.png
const LOGO_RECT := Rect2(8, 74, 745, 669)  # the drawn part of logo.png

static var _tex := {}
static var _theme: Theme
static var _font: FontVariation
static var _circle: Shader
static var wide := true  # landscape layout (PC); false = portrait (phones, tall windows)


## Picks the layout for this window. Phones: always portrait. PC: follows the window.
static func fit_window(win: Window) -> void:
	wide = win.size.x >= win.size.y and not OS.has_feature("mobile")
	var base := Vector2i(1280, 720) if wide else Vector2i(720, 1280)
	if win.content_scale_size != base:
		win.content_scale_size = base


## A panel width that also fits the portrait layout.
static func fit(width: float) -> float:
	return minf(width, (1280.0 if wide else 720.0) - 32.0)


## Drops cached resources (call on exit so fonts and textures are freed before the servers).
static func clear_cache() -> void:
	_tex.clear()
	_theme = null
	_font = null
	_circle = null


static func tex(name: String) -> Texture2D:
	if not _tex.has(name):
		_tex[name] = load("res://art/ui/%s.png" % name)
	return _tex[name]


static func font(weight := 700) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = load("res://art/fonts/Baloo2.ttf")
	f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return f


static func sb_tex(name: String, margin: float, content := Vector4(18, 10, 18, 10), modulate := Color.WHITE) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = tex(name)
	sb.set_texture_margin_all(margin)
	sb.content_margin_left = content.x
	sb.content_margin_top = content.y
	sb.content_margin_right = content.z
	sb.content_margin_bottom = content.w
	sb.modulate_color = modulate
	return sb


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	_font = font(600)
	t.default_font = _font
	t.default_font_size = 22
	t.set_color("font_color", "Label", CREAM)
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.75))
	t.set_constant("outline_size", "Label", 4)
	_style_button(t, "Button", "btn_royal", CREAM)
	t.set_stylebox("panel", "PanelContainer", sb_tex("panel_ornate", PANEL_MARGIN, Vector4(30, 26, 30, 28)))
	var le := StyleBoxFlat.new()
	le.bg_color = WELL
	le.border_color = FRAME
	le.set_border_width_all(2)
	le.set_corner_radius_all(12)
	le.content_margin_left = 14
	le.content_margin_right = 14
	le.content_margin_top = 6
	le.content_margin_bottom = 6
	t.set_stylebox("normal", "LineEdit", le)
	var lef := le.duplicate()
	lef.border_color = GOLD
	t.set_stylebox("focus", "LineEdit", lef)
	t.set_color("font_color", "LineEdit", CREAM)
	t.set_color("font_placeholder_color", "LineEdit", Color(1, 0.95, 0.85, 0.4))
	var tip := StyleBoxFlat.new()
	tip.bg_color = WELL
	tip.set_corner_radius_all(8)
	tip.set_content_margin_all(8)
	t.set_stylebox("panel", "TooltipPanel", tip)
	_theme = t
	return t


static func _style_button(t: Theme, type: String, img: String, fc: Color) -> void:
	var c := Vector4(22, 8, 22, 14)
	t.set_stylebox("normal", type, sb_tex(img, 26, c))
	t.set_stylebox("hover", type, sb_tex(img, 26, c, Color(1.12, 1.12, 1.12)))
	t.set_stylebox("pressed", type, sb_tex(img, 26, Vector4(22, 11, 22, 11), Color(0.82, 0.82, 0.82)))
	t.set_stylebox("disabled", type, sb_tex("btn_grey", 26, c, Color(1, 1, 1, 0.7)))
	t.set_stylebox("focus", type, StyleBoxEmpty.new())
	t.set_color("font_color", type, fc)
	t.set_color("font_hover_color", type, fc)
	t.set_color("font_pressed_color", type, fc)
	t.set_color("font_focus_color", type, fc)
	t.set_color("font_disabled_color", type, Color(1, 1, 1, 0.6))
	t.set_color("font_outline_color", type, Color(0, 0, 0, 0.55))
	t.set_constant("outline_size", type, 5)
	t.set_constant("h_separation", type, 10)


## Glossy pill button. color: gold, green, red, blue, royal, orange, grey ("wood" = royal, maroon).
static func button(text: String, color := "royal", min_size := Vector2(0, 64), font_size := 24, icon_name := "") -> Button:
	if color == "wood":
		color = "royal"
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", font_size)
	var c := Vector4(22, 8, 22, 14)
	var img := "btn_" + color
	b.add_theme_stylebox_override("normal", sb_tex(img, 26, c))
	b.add_theme_stylebox_override("hover", sb_tex(img, 26, c, Color(1.12, 1.12, 1.12)))
	b.add_theme_stylebox_override("pressed", sb_tex(img, 26, Vector4(22, 11, 22, 11), Color(0.82, 0.82, 0.82)))
	var fc := DARK if color == "gold" else CREAM
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, fc)
	b.add_theme_color_override("font_disabled_color", CREAM)
	b.add_theme_color_override("font_outline_color", Color(1, 0.95, 0.8, 0.35) if color == "gold" else Color(0, 0, 0, 0.55))
	if icon_name != "":
		b.icon = tex("icon_" + icon_name)
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", int(min_size.y * 0.62))
	b.pivot_offset = min_size / 2
	press_bounce(b)
	return b


## Small squash on press, the tactile feel of a physical button.
static func press_bounce(b: BaseButton) -> void:
	b.button_down.connect(func() -> void:
		b.pivot_offset = b.size / 2
		b.create_tween().tween_property(b, "scale", Vector2.ONE * 0.94, 0.06))
	b.button_up.connect(func() -> void:
		b.create_tween().tween_property(b, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))


## Dark wood panel in a carved gold frame.
static func panel(content := Vector4(30, 26, 30, 28)) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sb_tex("panel_ornate", PANEL_MARGIN, content))
	return p


## Gold-edged bar or card background: leaderboard rows, shop cards. `lit` = the gold one (yours, in use).
static func row_box(lit := false, content := Vector4(18, 8, 18, 10)) -> StyleBoxTexture:
	return sb_tex("row_gold" if lit else "row_maroon", 28, content)


## Full-screen room backdrop, cropped to cover any aspect.
static func backdrop() -> TextureRect:
	var r := TextureRect.new()
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_PASS  # stops clicks reaching the table; the owner may use them
	var pick := func() -> void: r.texture = tex("bg_room_wide" if r.size.x >= r.size.y else "bg_room_tall")
	pick.call()
	r.resized.connect(pick)
	return r


## The logo emblem without its empty margins, scaled to whatever space it gets.
static func logo() -> TextureRect:
	var at := AtlasTexture.new()
	at.atlas = tex("logo")
	at.region = LOGO_RECT
	var r := TextureRect.new()
	r.texture = at
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Title plaque wide enough for its text.
static func title_plaque(text: String, min_width := 360.0, font_size := 32) -> TextureRect:
	var w := font(800).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 150.0
	return plaque(text, Vector2(minf(maxf(min_width, w), fit(2000)), 92), font_size)


## Gold-rimmed pill background. Its height must be one that build_ui.py draws for that colour.
static func pill_box(color: String, height: int, shade := Color.WHITE) -> StyleBoxTexture:
	var sb := sb_tex("pill_%s_%d" % [color, height], height / 2.0 - 1.0, Vector4(20, 4, 20, 8), shade)
	return sb


## Big pill button: icon on the left, text in the rest, optional gold divider between them.
static func pill_button(text: String, color: String, icon_name: String, min_size: Vector2, font_size: int, divider := false) -> Button:
	var b := Button.new()
	b.custom_minimum_size = min_size
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var h := int(min_size.y)
	b.add_theme_stylebox_override("normal", pill_box(color, h))
	b.add_theme_stylebox_override("hover", pill_box(color, h, Color(1.12, 1.12, 1.12)))
	b.add_theme_stylebox_override("pressed", pill_box(color, h, Color(0.85, 0.85, 0.85)))
	b.add_theme_stylebox_override("disabled", pill_box(color, h, Color(0.55, 0.5, 0.48)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.tooltip_text = text.replace("\n", " ")
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = min_size.y * 0.36
	row.offset_right = -min_size.y * 0.26
	row.offset_bottom = -4
	row.add_theme_constant_override("separation", int(min_size.y * (0.18 if divider else 0.06)))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	if icon_name != "":
		row.add_child(icon(icon_name, min_size.y * 0.7))
	if divider:
		row.add_child(gold_line(min_size.y * 0.5))
	var l := label(text, font_size, CREAM, 6)
	l.name = "Text"
	l.add_theme_font_override("font", font(800))
	l.add_theme_color_override("font_outline_color", Color(0.12, 0.02, 0.02, 0.6))
	l.add_theme_constant_override("line_spacing", -int(font_size * 0.45))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	press_bounce(b)
	return b


## Maroon title plaque with gold ornaments (or laurels) at its ends. Its label is the child "Text".
static func plaque(text: String, size: Vector2, font_size: int, laurel := false) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex("plaque_laurel" if laurel else "plaque")
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.custom_minimum_size = size
	r.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := label(text, font_size, CREAM, 8)
	l.name = "Text"
	l.add_theme_font_override("font", font(800))
	l.add_theme_color_override("font_outline_color", Color("#3a0810"))
	l.add_theme_constant_override("line_spacing", -int(font_size * 0.45))
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	r.add_child(l)
	return r


## Card with an ornate gold frame over a coloured, softly lit field. Pictures go into its child
## "Inner" (clipped to the frame); anything else on top of the card itself.
static func framed_card(size: Vector2, color: Color, with_crest := true) -> Control:
	var root := Control.new()
	root.custom_minimum_size = size
	root.size = size
	root.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inner := Panel.new()
	inner.name = "Inner"
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(20)
	inner.add_theme_stylebox_override("panel", sb)
	inner.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 7)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(inner)
	var g := Gradient.new()
	g.set_color(0, color.lightened(0.22))
	g.set_color(1, color.darkened(0.45))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.3)
	gt.fill_to = Vector2(0.5, 1.05)
	var lit := TextureRect.new()
	lit.texture = gt
	lit.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lit.set_anchors_preset(Control.PRESET_FULL_RECT)
	lit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(lit)
	var frame := Panel.new()
	frame.add_theme_stylebox_override("panel", sb_tex("frame_card", FRAME_MARGIN))
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(frame)
	if not with_crest:
		return root
	var crest := icon("res://art/ui/crest.png", size.x * 0.34)
	crest.position = Vector2(size.x * 0.33, -size.x * 0.17)
	crest.size = crest.custom_minimum_size
	root.add_child(crest)
	return root


## A player as a framed card: big portrait on their colour, level star, name, and `foot` below.
## avatar -1 = an empty seat.
static func player_card(size: Vector2, color: Color, avatar_i: int, level: int, text: String, foot: Control = null) -> Control:
	color = Color.from_hsv(color.h, minf(1.0, color.s * 1.5), minf(1.0, color.v * 1.1))  # richer than the pawns
	var root := framed_card(size, color.darkened(0.1))
	var inner: Control = root.get_node("Inner")
	var split := size.y * 0.66
	var side := minf(split - 18.0, size.x - 14.0)
	var face := icon("profile", side)
	if avatar_i >= 0:
		face.texture = tex("avatar_%d" % (avatar_i % Profile.AVATARS))
	else:
		face.texture = tex("faceless_0")
		face.modulate = Color(0.45, 0.4, 0.38)
	face.size = Vector2(side, side)
	face.position = Vector2((size.x - 14.0 - side) / 2, split - side - 7.0)
	inner.add_child(face)
	var band := ColorRect.new()
	band.color = color.darkened(0.68)
	band.position = Vector2(0, split - 7.0)
	band.size = Vector2(size.x, size.y)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(band)
	if avatar_i >= 0:
		var star := level_badge(level, size.x * 0.27)
		star.position = Vector2(size.x * 0.69, split - size.x * 0.24)
		star.size = star.custom_minimum_size
		root.add_child(star)
	var v := VBoxContainer.new()
	v.position = Vector2(14, split)
	v.size = Vector2(size.x - 28, size.y - split - 14)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(v)
	var n := label(text, int(size.x * 0.11), CREAM, 6)
	n.add_theme_font_override("font", font(800))
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.clip_text = true
	v.add_child(n)
	if foot:
		foot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(foot)
	return root


## Cards in centred rows of `per_row`.
static func card_rows(cards: Array[Control], per_row: int, gap: int) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row: HBoxContainer
	for i in cards.size():
		if i % per_row == 0:
			row = HBoxContainer.new()
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			row.add_theme_constant_override("separation", gap)
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			v.add_child(row)
		row.add_child(cards[i])
	return v


## Text and a coin in a small gold-edged pill.
static func coin_tag(text: String) -> PanelContainer:
	var p := pill("coin", text, 20)
	var h := p.get_child(0)
	h.move_child(h.get_child(0), 1)
	return p


## Small coloured status label, e.g. HOST.
static func tag(text: String, color: Color) -> Label:
	var l := label(text, 18, DARK, 0)
	l.add_theme_font_override("font", font(800))
	var sb := dark_box(1.0, 14, color.lightened(0.45))
	sb.bg_color = color
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	l.add_theme_stylebox_override("normal", sb)
	return l


## Thin vertical gold divider.
static func gold_line(height: float) -> ColorRect:
	var c := ColorRect.new()
	c.color = Color(FRAME, 0.7)
	c.custom_minimum_size = Vector2(2, height)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## Round gold-rimmed icon button (side menu, settings, arrows).
static func round_button(icon_name: String, size := 84.0, color := "maroon", text := "") -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(size, size)
	var sb := StyleBoxTexture.new()
	sb.texture = tex("round_" + color)
	for st in ["normal", "hover", "pressed"]:
		var s2 := sb.duplicate() as StyleBoxTexture
		s2.modulate_color = {"normal": Color.WHITE, "hover": Color(1.12, 1.12, 1.12), "pressed": Color(0.85, 0.85, 0.85)}[st]
		b.add_theme_stylebox_override(st, s2)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	if icon_name != "":
		var ic := icon(icon_name, size * 0.56)
		ic.set_anchors_preset(Control.PRESET_FULL_RECT)
		ic.offset_left = size * 0.2
		ic.offset_right = -size * 0.2
		ic.offset_top = size * 0.18
		ic.offset_bottom = -size * 0.22
		b.add_child(ic)
	if text != "":
		b.text = text
		b.add_theme_font_size_override("font_size", int(size * 0.42))
		b.add_theme_font_override("font", font(800))
		b.add_theme_constant_override("outline_size", 6)
		b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.5))
	b.pivot_offset = Vector2(size, size) / 2
	press_bounce(b)
	return b


## Small red "something is ready" dot.
static func notify_dot(size := 20.0) -> Panel:
	var dot := Panel.new()
	var dsb := StyleBoxFlat.new()
	dsb.bg_color = Color("#ff3b30")
	dsb.set_corner_radius_all(int(size / 2))
	dsb.border_color = Color.WHITE
	dsb.set_border_width_all(2)
	dot.add_theme_stylebox_override("panel", dsb)
	dot.size = Vector2(size, size)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return dot


## Dark translucent rounded box (chips, pills, HUD cards).
static func dark_box(alpha := 0.78, radius := 18, border := Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.045, 0.025, alpha)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 10
	sb.content_margin_right = 14
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	if border.a > 0:
		sb.border_color = border
		sb.set_border_width_all(2)
	return sb


static func icon(name: String, size := 40.0) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex("icon_" + name) if not name.begins_with("res://") else load(name)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(size, size)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func label(text: String, size := 22, color := CREAM, outline := 4) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", outline)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Big gold title with a dark carved outline.
static func title(text: String, size := 48) -> Label:
	var l := label(text, size, GOLD, 12)
	l.add_theme_color_override("font_outline_color", Color("#2a0d06"))
	l.add_theme_font_override("font", font(800))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## Round character portrait in a brass ring, on a felt disc. -1 to -4 = people without a face (not chosen yet).
static func avatar(index: int, size := 72.0, felt := Color("#7a2030"), ring_name := "avatar_ring") -> Control:
	var root := Control.new()
	root.custom_minimum_size = Vector2(size, size)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var face := TextureRect.new()
	face.texture = tex("avatar_%d" % (index % Profile.AVATARS) if index >= 0 else "faceless_%d" % ((-1 - index) % 4))
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.set_anchors_preset(Control.PRESET_FULL_RECT)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _circle == null:
		_circle = Shader.new()
		_circle.code = """shader_type canvas_item;
uniform vec4 bg : source_color = vec4(0.37, 0.07, 0.06, 1.0);
varying vec4 tint;  // COLOR in fragment() already contains the picture
void vertex() {
	tint = COLOR;
}
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	float r = length(UV - 0.5);
	COLOR = vec4(mix(bg.rgb, t.rgb, t.a), smoothstep(0.5, 0.47, r)) * tint;
}"""
	var mat := ShaderMaterial.new()
	mat.shader = _circle
	mat.set_shader_parameter("bg", felt)
	face.material = mat
	if ring_name == "ring_ornate":  # its ornaments stand out, so the opening is smaller
		face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, int(size * 0.115))
	root.add_child(face)
	if ring_name == "":  # framed by Drawn.portrait
		return root
	var ring := TextureRect.new()
	ring.texture = tex(ring_name)
	ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(ring)
	return root


## Level number on a gold star.
static func level_badge(level: int, size := 40.0) -> Control:
	var c := icon("star", size)
	var l := label(str(level), int(size * 0.42), DARK, 0)
	l.add_theme_font_override("font", font(800))
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.position.y = size * 0.04
	c.add_child(l)
	return c


## Rounded progress bar (brass fill in a dark groove).
static func bar(fill := "bar_xp", width := 160.0, height := 16.0) -> TextureProgressBar:
	var b := TextureProgressBar.new()
	b.texture_under = tex("bar_bg")
	b.texture_progress = tex(fill)
	b.nine_patch_stretch = true
	b.stretch_margin_left = 13
	b.stretch_margin_right = 13
	b.stretch_margin_top = 6
	b.stretch_margin_bottom = 6
	b.custom_minimum_size = Vector2(width, height)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


## Icon + value in a dark pill, e.g. coins.
static func pill(icon_name: String, text: String, font_size := 24) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", dark_box(0.85, 22, FRAME))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	p.add_child(h)
	h.add_child(icon(icon_name, font_size * 1.5))
	var l := label(text, font_size, CREAM)
	l.name = "Value"
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	return p


static func format_coins(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if n < 0 else "") + s + out


## Fades + pops a control in.
static func pop_in(c: Control, dur := 0.22) -> void:
	c.pivot_offset = c.size / 2
	c.modulate.a = 0.0
	c.scale = Vector2.ONE * 0.9
	var tw := c.create_tween().set_parallel(true)
	tw.tween_property(c, "modulate:a", 1.0, dur)
	tw.tween_property(c, "scale", Vector2.ONE, dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# ---------------------------------------------------------------- shared by the pages and pop-ups

## A layer over `page` that shrinks when what it holds is taller than the screen (wide windows).
static func fit_holder(page: Control) -> Control:
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(holder)
	var fit_it := func() -> void:
		if holder.get_child_count() > 0:
			var need: float = (holder.get_child(0) as Control).get_combined_minimum_size().y + 40
			holder.pivot_offset = holder.size / 2
			holder.scale = Vector2.ONE * minf(1.0, holder.size.y / need)
	holder.resized.connect(fit_it)
	holder.child_entered_tree.connect(func(c: Node) -> void:
		(c as Control).grow_vertical = Control.GROW_DIRECTION_BOTH
		(c as Control).minimum_size_changed.connect(fit_it)
		fit_it.call_deferred())
	return holder


## Text for a time left: 3d 04h, 2h 05m or 04:59.
static func time_left(sec: int) -> String:
	if sec >= 86400:
		return "%dd %02dh" % [sec / 86400, sec / 3600 % 24]
	return "%dh %02dm" % [sec / 3600, sec / 60 % 60] if sec >= 3600 else "%02d:%02d" % [sec / 60, sec % 60]


## Rounded box in one colour with a gold (or other) edge.
static func box(color: Color, radius := 16, border := FRAME, width := 2, content := Vector4(14, 8, 14, 10)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.content_margin_left = content.x
	sb.content_margin_top = content.y
	sb.content_margin_right = content.z
	sb.content_margin_bottom = content.w
	return sb


static func centred(l: Label, wrap := false) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## A number on a red dot; hidden at 0.
static func badge(side := 34.0) -> Panel:
	var dot := notify_dot(side)
	var l := centred(label("", int(side * 0.6), Color.WHITE, 0))
	l.name = "Count"
	l.add_theme_font_override("font", font(800))
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	dot.add_child(l)
	dot.visible = false
	return dot


static func set_badge(dot: Control, n: int) -> void:
	dot.visible = n > 0
	(dot.get_node("Count") as Label).text = str(n)


## An arena's picture in a gold frame with its name on a plaque: arena cards, versus and results.
static func emblem(arena_i: int, width: float) -> Control:
	var h := width * 0.62
	var root := Control.new()
	root.custom_minimum_size = Vector2(width, h + width * 0.13)
	root.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pic := framed_card(Vector2(width * 0.8, h), Color("#4a0d17"))
	pic.position.x = width * 0.1
	var art := TextureRect.new()
	art.texture = tex("arena_%d" % arena_i)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.get_node("Inner").add_child(art)
	root.add_child(pic)
	var p := plaque(Profile.ARENAS[arena_i]["name"], Vector2(width, width * 0.25), int(width * 0.078))
	p.position.y = h - width * 0.12
	p.size = p.custom_minimum_size
	root.add_child(p)
	return root


## Picture and text for one reward: {coins}, {gems}, {item}, {chest}, {xp} or {points} (season pass).
static func reward_look(r: Dictionary) -> Array:
	if r.get("item", "") != "":
		return [ItemLooks.icon(r["item"]), Profile.item(r["item"])["name"]]
	if r.has("chest"):
		return [tex("icon_chest_%d" % r["chest"]), Profile.CHESTS[r["chest"]]["name"]]
	if r.get("gems", 0) > 0:
		return [tex("icon_gem"), format_coins(r["gems"])]
	if r.has("xp"):
		return [tex("icon_xp"), "+%d XP" % r["xp"]]
	if r.has("points"):
		return [tex("icon_crown"), "+%d pass" % r["points"]]
	return [tex("icon_coins"), format_coins(r.get("coins", 0))]


## One reward as a small gold-edged card.
static func reward_card(r: Dictionary, side := Vector2(120, 136)) -> PanelContainer:
	var look := reward_look(r)
	var p := PanelContainer.new()
	p.custom_minimum_size = side
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", box(Color("#7a1a28"), int(side.x * 0.12), FRAME, 3, Vector4(4, 6, 4, 4)))
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	var pic := icon("coin", side.y * 0.56)
	pic.texture = look[0]
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(pic)
	var fs := int(side.x * 0.17)
	var l := centred(label(look[1], fs if look[1].length() < 10 else int(fs * 0.78), CREAM, 4))
	l.add_theme_font_override("font", font(800))
	v.add_child(l)
	return p


## Row of tabs that look like the pages' other tabs. items: [[id, text]...]. `pick` gets the id.
static func tabs(items: Array, current: String, pick: Callable) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 6)
	var w: float = (fit(700) - 6.0 * (items.size() - 1)) / items.size()
	for e: Array in items:
		var b := Button.new()
		b.name = e[0]
		b.text = e[1]
		b.custom_minimum_size = Vector2(w, 64)
		b.add_theme_font_override("font", font(800))
		b.add_theme_font_size_override("font_size", 25)
		var on: bool = e[0] == current
		for st in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(st, row_box(on, Vector4(6, 6, 6, 8)))
		b.pressed.connect(pick.bind(e[0]))
		h.add_child(b)
	return h


## Gold paper falling over `parent`.
static func confetti(parent: Control) -> void:
	var c := CPUParticles2D.new()
	var img := Image.create(12, 7, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	c.texture = ImageTexture.create_from_image(img)
	c.position = Vector2(parent.size.x / 2, -20)
	c.amount = 90
	c.lifetime = 3.2
	c.one_shot = true
	c.explosiveness = 0.35
	c.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	c.emission_rect_extents = Vector2(parent.size.x / 2, 10)
	c.direction = Vector2.DOWN
	c.spread = 25
	c.gravity = Vector2(0, 260)
	c.initial_velocity_min = 120
	c.initial_velocity_max = 360
	c.angular_velocity_min = -360
	c.angular_velocity_max = 360
	c.angle_max = 360
	c.scale_amount_min = 1.0
	c.scale_amount_max = 2.2
	var g := Gradient.new()
	g.set_color(0, Color("#ffe07a"))
	g.set_color(1, Color("#ff9a2b"))
	g.add_point(0.5, Color("#e0304a"))
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	c.color_initial_ramp = g
	c.finished.connect(c.queue_free)
	parent.add_child(c)
	c.emitting = true
