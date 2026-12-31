extends Control
## Loading screen: the logo in the wooden room with a gold progress bar and game tips, while the
## table scene loads in the background. Then it hands over to res://scenes/main.tscn.

const MAIN := "res://scenes/main.tscn"
const MIN_SECONDS := 1.6  # long enough to read the logo, short enough not to annoy
const TIPS := [
	"All 6 shells up moves 6 and Ashta (all down) moves 12. Both give another throw!",
	"Your first pawn needs a 1 to enter. After that, a 1 or a 5 brings in a pawn.",
	"Two of your pawns on one square hold it: nobody can cut them.",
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
var _bottom: VBoxContainer
var _frame: PanelContainer
var _t := 0.0
var _shown := 0.0
var _done := false


func _ready() -> void:
	if Net.dedicated:  # the server has no screen: go straight to the game scene
		get_tree().change_scene_to_file.call_deferred(MAIN)
		return
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.theme()
	UIKit.fit_window(get_window())
	add_child(UIKit.backdrop())

	_logo = UIKit.logo()
	add_child(_logo)

	var bottom := VBoxContainer.new()
	_bottom = bottom
	bottom.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.add_theme_constant_override("separation", 8)
	add_child(bottom)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	bottom.add_child(row)
	var lab := UIKit.label("LOADING", 32, UIKit.GOLD, 6)
	lab.add_theme_font_override("font", UIKit.font(800))
	row.add_child(lab)
	_pct = UIKit.label("0%", 32, UIKit.GOLD, 6)
	_pct.add_theme_font_override("font", UIKit.font(800))
	row.add_child(_pct)
	_bar = UIKit.bar("bar_xp", 560, 30)
	_bar.max_value = 1.0
	_bar.step = 0.0
	_frame = PanelContainer.new()  # gold frame around the bar
	var fsb := UIKit.dark_box(0.95, 24, UIKit.FRAME)
	fsb.set_border_width_all(4)
	fsb.set_content_margin_all(7)
	_frame.add_theme_stylebox_override("panel", fsb)
	_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_frame.add_child(_bar)
	bottom.add_child(_frame)
	_tip = UIKit.label("Tip: " + TIPS[randi() % TIPS.size()], 21, UIKit.CREAM, 6)
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
	UIKit.fit_window(get_window())
	var s := get_viewport_rect().size
	_frame.custom_minimum_size.x = UIKit.fit(620)
	_tip.custom_minimum_size.x = UIKit.fit(820)
	_bottom.offset_bottom = -34.0 if UIKit.wide else -s.y * 0.24  # portrait: above the cowries on the table
	_logo.size = Vector2(minf(s.x - 80.0, 760.0), s.y - 230.0 if UIKit.wide else s.y * 0.46)
	_logo.pivot_offset = _logo.size / 2
	_logo.position = Vector2((s.x - _logo.size.x) / 2, 24.0 if UIKit.wide else s.y * 0.13)


func _process(delta: float) -> void:
	if _done or _bar == null:
		return
	_t += delta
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
