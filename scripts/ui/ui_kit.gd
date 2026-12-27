class_name UIKit
## Shared look for menus and HUD, matching the app logo: indigo-to-plum velvet, gold mandala
## line-work, polished gold frames, glossy candy buttons (art in res://art/ui, made by
## art/source/build_ui.py). Static helpers that build ready-styled widgets.

const CREAM := Color("#fff3d6")
const GOLD := Color("#ffd35c")
const DARK := Color("#2a1a0e")
const MUTED := Color("#c9c4ee")
const GOOD := Color("#8cf08f")
const BAD := Color("#ff7b5c")
const NAVY := Color("#0e1240")
const RUBY := Color("#a3184a")
const EDGE := Color("#4b4f9c")  # dim border on navy
const FRAME := Color("#d9a441")  # gold border

static var _tex := {}
static var _theme: Theme
static var _font: FontVariation
static var _circle: Shader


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
	t.set_stylebox("panel", "PanelContainer", sb_tex("panel_royal", 44, Vector4(26, 22, 26, 24)))
	var le := StyleBoxFlat.new()
	le.bg_color = NAVY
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
	tip.bg_color = NAVY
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


## Glossy pill button. color: gold, green, red, blue, royal, orange, purple, grey ("wood" = royal).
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


## Framed panel. kind: royal (indigo velvet), plum, inset (dark well). Old names map across.
static func panel(kind := "royal", content := Vector4(26, 22, 26, 24)) -> PanelContainer:
	kind = {"wood": "royal", "felt": "plum"}.get(kind, kind)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sb_tex("panel_" + kind, 34 if kind == "inset" else 44, content))
	return p


## Full-screen royal backdrop (mandalas + sparkles), cropped to cover any aspect.
static func backdrop() -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex("bg_royal")
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_STOP
	return r


## Crimson title ribbon with folded tails.
static func ribbon(text: String, min_width := 320.0, font_size := 30) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxTexture.new()
	sb.texture = tex("ribbon")
	sb.texture_margin_left = 76
	sb.texture_margin_right = 76
	sb.content_margin_left = 84
	sb.content_margin_right = 84
	sb.content_margin_top = 4
	sb.content_margin_bottom = 26
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(min_width, 86)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := label(text, font_size, CREAM, 8)
	l.add_theme_color_override("font_outline_color", Color("#5a0c1e"))
	l.add_theme_font_override("font", font(800))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.name = "Text"
	p.add_child(l)
	return p


## Big glossy mode card: title + subtitle on the left, an icon breaking out on the right.
static func card_button(text: String, sub: String, color: String, icon_name: String, min_size := Vector2(280, 84)) -> Button:
	var b := Button.new()
	b.custom_minimum_size = min_size
	var c := Vector4(20, 8, 20, 18)
	var img := "card_" + color
	b.add_theme_stylebox_override("normal", sb_tex(img, 34, c))
	b.add_theme_stylebox_override("hover", sb_tex(img, 34, c, Color(1.1, 1.1, 1.1)))
	b.add_theme_stylebox_override("pressed", sb_tex(img, 34, c, Color(0.85, 0.85, 0.85)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.tooltip_text = text
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 22
	v.offset_right = -min_size.y
	v.offset_bottom = -10
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", -8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var t := label(text, 26, Color.WHITE, 7)
	t.add_theme_font_override("font", font(800))
	t.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.45))
	v.add_child(t)
	if sub != "":
		var s := label(sub, 16, Color(1, 1, 1, 0.92), 4)
		s.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.35))
		v.add_child(s)
	var ic := icon(icon_name, min_size.y * 0.95)
	ic.position = Vector2(min_size.x - min_size.y * 1.02, -min_size.y * 0.1)
	ic.size = ic.custom_minimum_size
	b.add_child(ic)
	b.pivot_offset = min_size / 2
	press_bounce(b)
	return b


## Round gold-rimmed icon button (side menu, settings, arrows).
static func round_button(icon_name: String, size := 84.0, color := "purple", text := "") -> Button:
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
	sb.bg_color = Color(0.045, 0.055, 0.17, alpha)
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
	l.add_theme_color_override("font_outline_color", Color("#2a1240"))
	l.add_theme_font_override("font", font(800))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## Round character portrait in a brass ring, on a felt disc.
static func avatar(index: int, size := 72.0, felt := Color("#2b2f86")) -> Control:
	var root := Control.new()
	root.custom_minimum_size = Vector2(size, size)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var face := TextureRect.new()
	face.texture = tex("avatar_%d" % clampi(index, 0, 3))
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.set_anchors_preset(Control.PRESET_FULL_RECT)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _circle == null:
		_circle = Shader.new()
		_circle.code = """shader_type canvas_item;
uniform vec4 bg : source_color = vec4(0.37, 0.07, 0.06, 1.0);
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	float r = length(UV - 0.5);
	COLOR = vec4(mix(bg.rgb, t.rgb, t.a), smoothstep(0.5, 0.47, r)) * COLOR;
}"""
	var mat := ShaderMaterial.new()
	mat.shader = _circle
	mat.set_shader_parameter("bg", felt)
	face.material = mat
	root.add_child(face)
	var ring := TextureRect.new()
	ring.texture = tex("avatar_ring")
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
