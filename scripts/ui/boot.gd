extends Control
## Loading screen: the logo on royal velvet with a gold progress bar and game tips, while the
## table scene loads in the background. Then it hands over to res://scenes/main.tscn.

const MAIN := "res://scenes/main.tscn"
const MIN_SECONDS := 1.6  # long enough to read the logo, short enough not to annoy
const TIPS := [
	"Chamma (all 4 shells up) moves 4 and Ashta (all down) moves 8. Both give a bonus throw!",
	"Pawns standing on the crossed squares are safe from capture.",
	"Capture an opponent's pawn before you can enter the inner ring.",
	"Three bonus throws in a row cancel your turn. Don't get greedy!",
	"Each turn has a timer. Let it run out three times and you're out.",
	"Collect free coins every 4 hours and your Daily Reward every day.",
	"Win games to level up and unlock the bigger arenas.",
]

var _bar: TextureProgressBar
var _pct: Label
var _tip: Label
var _logo: TextureRect
var _rays: TextureRect
var _t := 0.0
var _shown := 0.0
var _done := false


func _ready() -> void:
	if Net.dedicated:  # the server has no screen: go straight to the game scene
		get_tree().change_scene_to_file.call_deferred(MAIN)
		return
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.theme()
	add_child(UIKit.backdrop())

	_rays = TextureRect.new()
	_rays.texture = UIKit.tex("glow_rays")
	_rays.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rays.size = Vector2(820, 820)
	_rays.pivot_offset = _rays.size / 2
	_rays.modulate = Color(1, 1, 1, 0.35)
	_rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rays)

	_logo = TextureRect.new()
	_logo.texture = UIKit.tex("logo")
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.size = Vector2(430, 430)
	_logo.pivot_offset = _logo.size / 2
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mask := ShaderMaterial.new()  # soft rounded corners so the square logo sits on the velvet
	mask.shader = Shader.new()
	mask.shader.code = """shader_type canvas_item;
void fragment() {
	vec2 q = abs(UV - 0.5) - 0.5 + 0.09;
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.09;
	COLOR = texture(TEXTURE, UV) * COLOR;
	COLOR.a *= smoothstep(0.0, -0.025, d);
}"""
	_logo.material = mask
	add_child(_logo)

	var bottom := VBoxContainer.new()
	bottom.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.offset_bottom = -34
	bottom.add_theme_constant_override("separation", 8)
	add_child(bottom)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	bottom.add_child(row)
	var lab := UIKit.label("LOADING", 24, UIKit.GOLD, 6)
	lab.add_theme_font_override("font", UIKit.font(800))
	row.add_child(lab)
	_pct = UIKit.label("0%", 24, UIKit.CREAM, 6)
	row.add_child(_pct)
	_bar = UIKit.bar("bar_xp", 560, 30)
	_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_bar.max_value = 1.0
	_bar.step = 0.0
	bottom.add_child(_bar)
	_tip = UIKit.label("Tip: " + TIPS[randi() % TIPS.size()], 19, UIKit.MUTED, 4)
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip.custom_minimum_size.x = 820
	bottom.add_child(_tip)

	ResourceLoader.load_threaded_request(MAIN)
	get_viewport().size_changed.connect(_layout)
	_layout()
	_logo.scale = Vector2.ONE * 0.85
	_logo.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_logo, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_logo, "modulate:a", 1.0, 0.4)


func _layout() -> void:
	var s := get_viewport_rect().size
	var side := clampf(s.y - 250.0, 240.0, 460.0)
	_logo.size = Vector2(side, side)
	_logo.pivot_offset = _logo.size / 2
	_logo.position = Vector2((s.x - side) / 2, maxf(14.0, (s.y - 150.0 - side) / 2))
	_rays.position = _logo.position + _logo.size / 2 - _rays.size / 2


func _process(delta: float) -> void:
	if _done or _bar == null:
		return
	_t += delta
	_rays.rotation += delta * 0.12
	var prog := []
	var st := ResourceLoader.load_threaded_get_status(MAIN, prog)
	if st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		_done = true
		_tip.text = "Could not load the game. Please reinstall or update the app."
		_tip.add_theme_color_override("font_color", UIKit.BAD)
		return
	var real: float = 1.0 if st == ResourceLoader.THREAD_LOAD_LOADED else (prog[0] if prog.size() > 0 else 0.0)
	var target := minf(real * 0.9 + 0.1 * minf(_t / MIN_SECONDS, 1.0), _t / MIN_SECONDS)  # never faster than MIN_SECONDS
	_shown = move_toward(_shown, target, delta * 1.5)
	_bar.value = _shown
	_pct.text = "%d%%" % roundi(_shown * 100.0)
	if st == ResourceLoader.THREAD_LOAD_LOADED and _shown >= 0.999:
		_done = true
		_pct.text = "100%"
		_finish.call_deferred()


func _finish() -> void:
	await get_tree().process_frame  # let "100%" draw before the table is built
	var packed: PackedScene = ResourceLoader.load_threaded_get(MAIN)
	get_tree().change_scene_to_packed(packed)
