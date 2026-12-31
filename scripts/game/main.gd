extends Node3D
## Table scene. Two modes:
## - local: 2-4 players take turns on one device; rules run here.
## - online: the server (autoload Net) runs the rules; this scene sends intent and plays
##   back the results it receives, so every player sees the same throws and moves.
## The table top is a picture (art/ui/bg_match.png); the board, pawns and shells on it are 3D.

const SEAT_COLORS: Array[Color] = [Color("#3b7dd8"), Color("#2f9e4f"), Color("#d63c3c"), Color("#e8b52e")]
const SEAT_NAMES: Array[String] = ["Blue", "Green", "Red", "Yellow"]
const SEAT_DIRS: Array[Vector3] = [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0)]
const PAWN_RADIUS := 0.2  # of the model's foot; a pawn alone on its square is drawn larger
const BOARD_Y := 0.03
const TRAY_FLOOR := 0.035    # height of the felt in a tray
const STEP_SECONDS := 0.17   # one square; keep in step with Net.anim_seconds
const PAD_POS := Vector3(-6.0, 0, 0.4)  # wide layout: throwing pad beside the board, as seen by the player at the bottom
const PAD_SCALE := 1.65     # pad and shells are drawn larger than life so throws are easy to read
const PAD_SCALE_TALL := 1.5
const FOE_ROOM := 160.0     # portrait: height kept free above the board for the opponents' throws
const PAD_TOP := 0.11       # height of the felt, before scaling
const BOARD_HALF := 4.35    # half the cloth's width, border included
const CHAT_LINES: Array[String] = ["Ashta!", "Chamma!", "Nice move!", "Oops!", "Hurry up!", "Good luck!", "Well played!", "Ha ha!",
	"Hello!", "Thank you!", "So close!", "What a throw!", "Lucky you!", "My turn soon!", "One more game?", "Bye!"]  # then the emojis, see Net.CHAT_PHRASES

var state: GameState
var busy := false
var selected_roll := 0
var heard_turn := -1  # whose turn was last announced
var time_left := 0.0
var online := false
var my_seat := -1
var awaiting := false          # online: sent an action, waiting for the server's result
var seat_names: Array = SEAT_NAMES.duplicate()
var queue: Array = []          # [result, snapshot] pairs waiting to be animated
var processing := false
var action_seq := 0           # bumps on every result; stale delayed actions check it
var pending_op := ""           # online action to run once connected ("create" / "join")
var challenge := ""            # code of the friend to invite into the room that is being created

var cam: Camera3D
var pawns_root: Node3D
var holds_root: Node3D  # rings under pawns that hold a square
var marks_root: Node3D
var _blob: StandardMaterial3D
var pawn_nodes := {}  # Vector2i(seat, pawn) -> MeshInstance3D
var cowries: Array[Node3D] = []

# UI
var ui: CanvasLayer
var player_cards := {}  # seat -> {panel, ring}
var corners: Array[Control] = []  # bottom left, bottom right, top right, top left
var pot_plaque: Control
var versus: VersusUI
const RECONNECTING := "Connection lost. Reconnecting..."
var versus_seconds := 4.0  # tests set 0 to skip the versus screen
var hint_label: Label
var throw_button: TextureButton
var throw_pulse: Tween
var chips_box: HBoxContainer
var timer_bar: ProgressBar
var banner: Label
var menu_panel: Control
var home: HomeUI
var game_mode := "practice"   # practice (vs Computer / Pass & Play), friends, arena
var game_arena := 0
var over_panel: Control
var over_list: Label
var bottom_bar: Control
var ui_root: Control
var chat_menu: PanelContainer
var chat_tab := "chat"
var tools_box: BoxContainer
var chat_last := -100.0
var paused := false
var pad_at := PAD_POS     # where the pad is in this layout
var pad_scale := PAD_SCALE
var foe_pad: Node3D       # portrait: opponents throw here, at the top
var foe_scale := 1.0
var pause_panel: Control
var top_bar: Control
var lobby_name: Control
var lobby_names: Array[String] = []
var lobby_buttons: BoxContainer
var name_edit: LineEdit
var code_edit: LineEdit
var status_label: Label
var lobby_panel: Control
var lobby_code: Control  # plaque
var lobby_list: Label
var add_bot_btn: Button
var start_btn: Button
var lan_list: VBoxContainer
var lan_code_edit: LineEdit
var lobby_title: Label
var lobby_slots: VBoxContainer
var lobby_spin := 0.0
var lobby_deadline := -1.0
var bot_seats: Array[int] = []  # local games: seats played by the computer
var seat_avatar := {}  # seat -> character / avatar index
var seat_info := {}    # online: seat -> {code, frame, country, ...} from the server
var seat_level := {}   # seat -> level shown on the player card (online)
var seat_captures := {}  # seat -> pawns captured this game
var last_local := [4, 3]  # last offline game: players, computer players
var sun: DirectionalLight3D
var board_node: Node3D
var pad_node: Node3D
var pass_before := 0     # season pass points then; the server adds them, so show only what arrived
var chests_before := 0   # chests you had when the match began
var clock_called := false  # "Clock is ticking!" was shown this turn
var search: VersusUI     # over the lobby while an arena looks for an opponent
var lucky_active := false
var lucky_result := {}
var _fps_t := 0.0
var world_env: Environment
var _retry := Callable()  # repeats the last online attempt (offline / server pages)


func _ready() -> void:
	if Net.dedicated:
		return  # the dedicated server needs no visuals
	Net.connected_ok.connect(_on_net_connected)
	Net.connection_lost.connect(_on_net_lost)
	Net.lobby_changed.connect(_on_lobby)
	Net.game_started.connect(_on_online_start)
	Net.game_result.connect(func(res: Dictionary, snap: Dictionary) -> void: _enqueue(res, snap))
	Net.server_message.connect(_on_server_message)
	Net.lan_games_changed.connect(_on_lan_games)
	Net.chat_received.connect(_show_chat)
	get_window().size_changed.connect(func() -> void:
		UIKit.fit_window(get_window())
		_layout_match())
	UIKit.fit_window(get_window())
	_build_world()
	_build_board()
	_build_cowries()
	_build_ui()
	_show_menu()
	if Profile.save_enabled:  # not in tests: every sync of a new player makes an account
		Net.account("sync")
		home.welcome()
	get_tree().quit_on_go_back = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and home != null:
		_go_back()


## Android's Back button: one step back. It never ends a match by itself; it opens the menu that can.
func _go_back() -> void:
	if home._busy or lucky_active or versus:
		return
	if over_panel.visible or lobby_panel.visible:
		_leave_online()
	elif pause_panel:
		_close_pause()
	elif state != null:
		_open_pause()
	elif home._state:
		home.hide_state()
	elif home._dialog:
		home.close_dialog()
	elif home._page != "home":
		home.show_page("home")
	else:
		get_tree().quit()


# ---------------------------------------------------------------- world

func _mat(color: Color, rough := 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	return m


func _box(size: Vector3, pos: Vector3, mat: Material, parent: Node) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _quad(size: float) -> PlaneMesh:
	var q := PlaneMesh.new()
	q.size = Vector2(size, size)
	return q


func _build_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CANVAS  # the table picture is drawn behind the 3D board
	e.background_canvas_max_layer = -1
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#ffe8cc")
	e.ambient_light_energy = 0.35
	ItemLooks.studio(e)
	env.environment = e
	world_env = e
	add_child(env)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60, 30, 0)
	sun.light_energy = 0.38  # with the ambient light this shows the cloth in its own colours
	sun.light_color = Color("#fff1dc")
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 45.0
	add_child(sun)
	var back := CanvasLayer.new()
	back.layer = -1
	add_child(back)
	var table := TextureRect.new()
	table.texture = UIKit.tex("bg_match")
	table.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	table.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	table.set_anchors_preset(Control.PRESET_FULL_RECT)
	table.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(table)
	apply_graphics()

	cam = Camera3D.new()
	cam.fov = 50.0
	add_child(cam)

	pad_node = _model("pad.glb")
	add_child(pad_node)
	foe_pad = _model("pad.glb")
	add_child(foe_pad)


## Seat 0-3 as this screen sees it: 0 = the bottom side (you, when playing online), then anti-clockwise.
func _side(seat: int) -> int:
	return posmod(seat - (my_seat if online else 0), 4)


## Two players in portrait sit side by side on top, you on the left.
func _two() -> bool:
	return not UIKit.wide and state != null and state.seats.size() == 2


## Which of `corners` holds this seat's panel.
func _corner(seat: int) -> int:
	return _side(seat) if not _two() else 3 if _side(seat) == 0 else 2


## The view is turned so that your own side of the board is at the bottom.
func _view_basis() -> Basis:
	return Basis(Vector3.UP, (my_seat if online else 0) * PI / 2)


## Centre of the felt surface of the cowrie pad.
func _pad_pos() -> Vector3:
	return _view_basis() * pad_at + Vector3(0, PAD_TOP * pad_scale, 0)


func _cell_pos(c: Vector2i, y := BOARD_Y) -> Vector3:
	return Vector3(c.x - 3, y, c.y - 3)


## Where a pawn waits outside the board: a row on the cloth's border, on its player's side.
func _tray_pos(seat: int, slot: float) -> Vector3:
	var out := SEAT_DIRS[seat]
	return out * 3.92 + Vector3(out.z, 0, -out.x) * (slot - (GameRules.PAWNS_PER_PLAYER - 1) / 2.0) * 0.52 + Vector3(0, BOARD_Y + TRAY_FLOOR, 0)


## Has this player no pawn on the squares (all still outside or home)?
func _none_on_board(seat: int) -> bool:
	return not state.pawns[seat].any(func(i: int) -> bool: return i >= 0 and i < BoardPath.LAST)


func _entry_text(seat: int) -> String:
	return "a " + " or ".join(state.entry_rolls(seat))


func _build_board() -> void:
	var board := Node3D.new()
	add_child(board)
	var g := Gradient.new()  # soft shadow of the cloth on the table
	g.set_color(0, Color(0, 0, 0, 0.75))
	g.set_color(1, Color(0, 0, 0, 0))
	g.set_offset(0, 0.8)
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 256
	gt.height = 256
	gt.fill = GradientTexture2D.FILL_SQUARE
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	var sm := StandardMaterial3D.new()
	sm.albedo_texture = gt
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_box(Vector3(9.7, 0.001, 9.7), Vector3(0, -0.02, 0.12), sm, board).mesh = _quad(9.7)
	board_node = _model("board.glb")
	board.add_child(board_node)  # printed cloth mat (grid and X squares are in its texture)
	# Soft colour wash on each player's start square; the printed X shows through.
	for s in 4:
		var tint := StandardMaterial3D.new()
		tint.albedo_color = Color(SEAT_COLORS[s], 0.28)
		tint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_box(Vector3(0.94, 0.002, 0.94), _cell_pos(BoardPath.cell(s, 0), 0.028), tint, board)
	pawns_root = Node3D.new()
	add_child(pawns_root)
	holds_root = Node3D.new()
	add_child(holds_root)
	marks_root = Node3D.new()
	add_child(marks_root)


const MODEL_DIR := "res://art/models/"


func _model(file: String) -> Node3D:
	return (load(MODEL_DIR + file) as PackedScene).instantiate()


## Recolours every surface that uses the Blender material `mat_name`.
func _tint(node: Node, mat_name: String, color: Color) -> void:
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m and m.resource_name == mat_name:
				var copy := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
				copy.albedo_color = color
				mi.set_surface_override_material(i, copy)


## Which portrait each seat shows: yours is your profile avatar, the others (online: their own
## avatars; computers: one that suits their name) or any that is still free.
func _assign_avatars(seats: Array, me: int, known := {}) -> void:
	seat_avatar.clear()
	var used: Array[int] = []
	for s: int in known:
		seat_avatar[s] = known[s]
		used.append(known[s])
	if me >= 0:
		seat_avatar[me] = Profile.data["avatar"]
		used.append(Profile.data["avatar"])
	var free: Array[int] = []
	for a in Profile.AVATARS:
		if not used.has(a):
			free.append(a)
	free.shuffle()
	for s: int in bot_seats:
		if not seat_avatar.has(s):
			seat_avatar[s] = Net.bot_avatar(seat_names[s], used)
			used.append(seat_avatar[s])
			free.erase(seat_avatar[s])
	for s: int in seats:
		if not seat_avatar.has(s):
			seat_avatar[s] = free.pop_front() if not free.is_empty() else s


func _build_pawns() -> void:
	for ch in pawns_root.get_children():
		ch.queue_free()
	pawn_nodes.clear()
	var style: String = Profile.equipped("pawn")
	var mesh := ItemLooks.pawn_mesh(style)
	for s in state.seats:
		var mats := ItemLooks.pawn_materials(style, SEAT_COLORS[s])
		var tray := _model("tray.glb")
		tray.position = _tray_pos(s, (GameRules.PAWNS_PER_PLAYER - 1) / 2.0) - Vector3(0, TRAY_FLOOR, 0)
		tray.rotation.y = PI / 2 * s
		_tint(tray, "Felt", SEAT_COLORS[s].darkened(0.55))
		_tint(tray, "Socket", SEAT_COLORS[s].darkened(0.75))
		pawns_root.add_child(tray)
		for p in state.pawns[s].size():
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			ItemLooks.dress_pawn(mi, mats)
			mi.add_child(_blob_shadow())
			pawns_root.add_child(mi)
			pawn_nodes[Vector2i(s, p)] = mi


func _build_cowries() -> void:
	for i in GameRules.COWRIES:
		var root := _model("cowrie.glb")  # flat side with the slit = face up
		root.visible = false
		add_child(root)
		cowries.append(root)


## Soft dark spot under a pawn: phones draw no real shadows.
func _blob_shadow() -> MeshInstance3D:
	if _blob == null:
		var g := Gradient.new()
		g.colors = PackedColorArray([Color(0, 0, 0, 0.6), Color(0, 0, 0, 0.45), Color(0, 0, 0, 0)])
		g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.width = 64
		gt.height = 64
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		_blob = StandardMaterial3D.new()
		_blob.albedo_texture = gt
		_blob.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_blob.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var m := MeshInstance3D.new()
	m.name = "Shadow"
	m.mesh = _quad(0.62)
	m.material_override = _blob
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.position = Vector3(0.03, 0.006, 0.02)
	return m


## Lifts a pawn on its way over the board; the shadow stays on the ground and fades.
func _set_pawn(node: MeshInstance3D, ground: Vector3, height: float) -> void:
	node.position = ground + Vector3(0, height, 0)
	var sh: MeshInstance3D = node.get_node("Shadow")
	sh.position.y = 0.006 - height / node.scale.y
	sh.transparency = clampf(height * 1.2, 0.0, 0.7)


## Positions of every pawn, spreading pawns that share a square.
func _pawn_targets() -> Dictionary:
	var by_cell := {}
	var out := {}
	for s in state.seats:
		for p in state.pawns[s].size():
			if state.pawns[s][p] == GameState.REMOVED:
				continue
			if state.pawns[s][p] == GameState.OUTSIDE:
				out[Vector2i(s, p)] = {"pos": _tray_pos(s, p), "scale": 1.2}
				continue
			var c := state.pawn_cell(s, p)
			if not by_cell.has(c):
				by_cell[c] = []
			by_cell[c].append(Vector2i(s, p))
	for c: Vector2i in by_cell:
		var list: Array = by_cell[c]
		var n := list.size()
		var cols := ceili(sqrt(n))
		var rows := ceili(n / float(cols))
		var spacing := 0.46 if cols == 2 else 0.9 / cols
		var scale_f := minf(1.45, spacing / (PAWN_RADIUS * 2.05))
		for i in n:  # rows of pawns side by side, the last row centred too
			var row := i / cols
			var in_row := mini(cols, n - row * cols)
			var off := Vector3((i % cols - (in_row - 1) / 2.0) * spacing, 0, (row - (rows - 1) / 2.0) * spacing)
			out[list[i]] = {"pos": _cell_pos(c, BOARD_Y) + _view_basis() * off, "scale": scale_f}
	return out


func _layout_pawns(animate: bool) -> void:
	var targets := _pawn_targets()
	var tw: Tween = null
	for key: Vector2i in pawn_nodes:
		var node: MeshInstance3D = pawn_nodes[key]
		if not targets.has(key):
			node.visible = false
			continue
		node.visible = true
		var t: Dictionary = targets[key]
		if animate:
			if tw == null:
				tw = create_tween().set_parallel(true)
			tw.tween_property(node, "position", t["pos"], 0.18)
			tw.tween_property(node, "scale", Vector3.ONE * t["scale"], 0.18)
		else:
			node.position = t["pos"]
			node.scale = Vector3.ONE * t["scale"]
	_show_holds()
	if tw:
		await tw.finished


## A gold ring under two or more pawns that hold their square.
func _show_holds() -> void:
	for ch in holds_root.get_children():
		ch.queue_free()
	if state == null:
		return
	for s in state.seats:
		var seen := {}
		for i: int in state.pawns[s]:
			if i < 0 or seen.has(i):
				continue
			seen[i] = true
			var c := BoardPath.cell(s, i)
			if BoardPath.is_safe(c) or not state.is_holding(s, c):
				continue
			var ring := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 0.41
			tm.outer_radius = 0.47
			tm.rings = 32
			tm.ring_segments = 6
			ring.mesh = tm
			var m := StandardMaterial3D.new()
			m.albedo_color = Color("#f2b632")
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			ring.material_override = m
			ring.scale.y = 0.4
			ring.position = _cell_pos(c, BOARD_Y + 0.008)
			holds_root.add_child(ring)


# ---------------------------------------------------------------- camera

## Fixed view from above, slightly tilted, with the board in the middle of the table. Lucky Throw
## looks at the pad only.
func _aim_camera() -> void:
	if cam == null:
		return
	var turn := _view_basis()
	var size := get_viewport().get_visible_rect().size
	cam.v_offset = 0.0
	pad_at = PAD_POS
	pad_scale = PAD_SCALE
	foe_pad.visible = not UIKit.wide and not lucky_active
	if UIKit.wide or lucky_active:
		var target := Vector3(0, 0, 0.15)
		var from := Vector3(0, 11.6, 3.9) * maxf(1.0, 16.0 / 9.0 * size.y / size.x)  # narrow windows: step back
		if lucky_active:
			target = PAD_POS
			from = PAD_POS + Vector3(0, 6.6, 2.4) * (1.0 if UIKit.wide else 1.15)
		cam.global_transform = Transform3D(Basis(), turn * from).looking_at(turn * target, Vector3.UP)
	else:
		_aim_tall(turn, size)
	pad_node.position = _pad_pos() - Vector3(0, PAD_TOP * pad_scale, 0)
	pad_node.scale = Vector3.ONE * pad_scale
	for c in cowries:
		c.scale = Vector3.ONE * pad_scale


## Portrait: fits the board between the upper and lower player panels, with the pad under it.
func _aim_tall(turn: Basis, size: Vector2) -> void:
	var inset := home._safe_insets()
	var panels_end: float = inset[0] + TALL_TOP + PANEL_SIZE.y
	var low: float = 0.0 if _two() else PANEL_SIZE.y  # with two players there are no panels under the board
	var top := panels_end + FOE_ROOM
	var bottom: float = size.y - inset[1] - TALL_BOTTOM - low - 12
	var focal := size.y / 2 / tan(deg_to_rad(cam.fov / 2))
	var dist := 20.0
	pad_scale = PAD_SCALE_TALL
	for i in 6:  # size and position depend on each other: settles in a few rounds
		cam.global_transform = Transform3D(Basis(), turn * Vector3(0, 11.6, 3.2).normalized() * dist).looking_at(Vector3.ZERO, turn * Vector3.FORWARD)
		var left := cam.unproject_position(turn * Vector3(-BOARD_HALF, 0, BOARD_HALF))
		var right := cam.unproject_position(turn * Vector3(BOARD_HALF, 0, BOARD_HALF))
		var far := cam.unproject_position(turn * Vector3(0, 0, -BOARD_HALF))
		cam.v_offset += ((top + bottom) / 2 - (far.y + left.y) / 2) * dist / focal
		dist *= maxf((right.x - left.x) / (size.x - 12), (left.y - far.y) / (bottom - top))
	var spot := Vector2(size.x * 0.35, size.y - inset[1] - TALL_BOTTOM + 8 + THROW_SIZE / 2)
	pad_at = turn.inverse() * _table_at(spot)
	# The opponents' pad fills the gap between their panels and the board.
	var board_top := cam.unproject_position(turn * Vector3(0, 0, -BOARD_HALF)).y
	var foe_spot := Vector2(size.x / 2, (panels_end + board_top) / 2)
	foe_pad.position = _table_at(foe_spot)
	var unit := cam.unproject_position(foe_pad.position + turn * Vector3.RIGHT).x - foe_spot.x
	foe_scale = minf(board_top - panels_end - 6, 190.0) / unit / 1.77  # the pad is 1.77 wide
	foe_pad.scale = Vector3.ONE * foe_scale


## The point of the table under a point of the screen.
func _table_at(spot: Vector2) -> Vector3:
	var ray := cam.project_ray_normal(spot)
	var from := cam.project_ray_origin(spot)
	return from - ray * from.y / ray.y


## Is this seat played on this screen by a person?
func _is_mine(seat: int) -> bool:
	return seat == my_seat if online else not bot_seats.has(seat)


# ---------------------------------------------------------------- game flow

## Offline game: n players on this device, the last `bots` of them played by the computer.
func _start_game(n: int, bots := 0) -> void:
	var seats: Array[int] = [0, 2]
	if n == 3:
		seats = [0, 1, 2]
	elif n == 4:
		seats = [0, 1, 2, 3]
	Net.stop_lan_search()
	online = false
	my_seat = -1
	seat_names = SEAT_NAMES.duplicate()
	bot_seats.clear()
	if bots > 0:
		var me := name_edit.text.strip_edges().left(Net.MAX_NAME)
		seat_names[0] = me if me != "" else "You"
	var free_names := Net.bot_names([seat_names[0]])
	for i in bots:
		var s: int = seats[seats.size() - 1 - i]
		bot_seats.append(s)
		seat_names[s] = free_names[i]
	game_mode = "practice"
	last_local = [n, bots]
	seat_info.clear()
	seat_level.clear()
	for b in bot_seats:
		seat_level[b] = maxi(1, Profile.data["level"] + randi_range(-1, 2))
	_assign_avatars(seats, 0)
	_begin(GameState.new(seats))


func _on_online_start(snapshot: Dictionary, names: Array, seat: int, infos: Array = []) -> void:
	if game_mode == "arena" and infos.any(func(i: Dictionary) -> bool: return i.get("bot", false)):
		_no_players()  # a game server older than this app fills the seat with a computer
		return
	home.hide_busy()
	home.hide_state()
	Net.stop_lan_search()
	bot_seats.clear()
	online = true
	my_seat = seat
	seat_names = SEAT_NAMES.duplicate()
	for s in 4:
		if names[s] != "":
			seat_names[s] = names[s]
	_close_lobby()
	var snap_state := GameState.from_dict(snapshot)
	var known := {}
	seat_level.clear()
	seat_info.clear()
	for s2 in infos.size():
		if infos[s2] is Dictionary and not infos[s2].is_empty():
			seat_info[s2] = infos[s2]
			seat_level[s2] = int(infos[s2].get("level", 1))
			if s2 != seat:
				known[s2] = int(infos[s2].get("avatar", 0))
	_assign_avatars(snap_state.seats, seat, known)
	_begin(snap_state)


func _mode_title() -> String:
	match game_mode:
		"arena": return Profile.ARENAS[game_arena]["name"]
		"friends": return "Play with Friends"
	return "vs Computer" if not bot_seats.is_empty() else "Pass & Play"


## What the versus and results screens show about a player.
func _person(s: int) -> Dictionary:
	var mine := s == (my_seat if online else 0)
	var info: Dictionary = seat_info.get(s, {})
	return {"name": seat_names[s], "level": _seat_level(s), "avatar": seat_avatar.get(s, s), "color": SEAT_COLORS[s],
		"frame": Profile.data["frame"] if mine else clampi(int(info.get("frame", 0)), 0, Profile.FRAMES.size() - 1),
		"country": Profile.data["country"] if mine else str(info.get("country", "")), "code": "" if mine else str(info.get("code", ""))}


func _versus_screen() -> VersusUI:
	var order := state.seats.duplicate()
	if online:  # you first
		order.erase(my_seat)
		order.push_front(my_seat)
	var note := "Friendly game: no entry fee, full XP" if game_mode == "friends" else "Practice game: no entry fee, half XP"
	return VersusUI.new(_mode_title(), order.map(_person), game_arena if game_mode == "arena" else -1,
		Profile.ARENAS[game_arena]["fee"] if game_mode == "arena" else 0, note, versus_seconds, not online)


func _begin(new_state: GameState) -> void:
	state = new_state
	heard_turn = -1
	Sfx.music("match")
	seat_captures.clear()
	chests_before = Profile.data["chests"].size()
	pass_before = Profile.data["pass_points"]
	queue.clear()
	awaiting = false
	processing = false
	busy = true
	if versus:
		versus.queue_free()
		versus = null
	if versus_seconds > 0.0:
		home.visible = false
		versus = _versus_screen()
		ui_root.add_child(versus)
		await versus.done
		if state != new_state:
			return  # left, or the connection dropped, meanwhile
		versus.queue_free()
		versus = null
	_layout_match()
	_build_pawns()
	_layout_pawns(false)
	for c in cowries:
		c.visible = false
	menu_panel.visible = false
	over_panel.visible = false
	top_bar.visible = true
	bottom_bar.visible = true
	_rebuild_cards()
	apply_cosmetics()
	await _show_banner("%s starts" % seat_names[state.current], SEAT_COLORS[state.current])
	if state != new_state:
		return  # left during the banner
	busy = false
	if queue.is_empty():
		_after_action()
	else:
		_run_queue()  # results that arrived during the intro


## A player's panel reacts to the game: it jumps for joy (cheer, pump) or shakes (sad, shrug, out).
func _react(seat: int, kind: String) -> void:
	var c := corners[_corner(seat)]
	c.pivot_offset = c.size / 2
	var tw := c.create_tween()
	if kind in ["cheer", "pump"]:
		for i in 3 if kind == "cheer" else 1:
			tw.tween_property(c, "scale", Vector2.ONE * 1.12, 0.12).set_trans(Tween.TRANS_SINE)
			tw.tween_property(c, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_SINE)
	else:
		for a in [-0.05, 0.05, -0.03, 0.0]:
			tw.tween_property(c, "rotation", a, 0.08)


func _process(delta: float) -> void:
	if home == null:
		return  # dedicated server: no visuals
	if OS.is_debug_build() and OS.has_feature("mobile"):
		_fps_t += delta
		if _fps_t >= 5.0:  # debug APK only: frame rate in logcat for phone checks
			_fps_t = 0.0
			print("FPS %d  state=%s  3d=%s  draws=%d  prims=%dk  mem=%d MB" % [Engine.get_frames_per_second(),
				"game" if state else "menu", "off" if get_viewport().disable_3d else "on",
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000,
				OS.get_static_memory_usage() / 1048576])
	if get_viewport().disable_3d != home.visible:
		get_viewport().disable_3d = home.visible  # menus cover the table: skip 3D rendering
	if lobby_deadline >= 0.0 and lobby_panel.visible:
		(lobby_code.get_node("Text") as Label).text = "%d s" % ceili(maxf(0.0, lobby_deadline - _now()))
	if state == null or busy or state.phase == GameState.Phase.GAME_OVER:
		return
	if online and Net.rejoining:
		if hint_label.text != RECONNECTING:
			_clear_marks()
			hint_label.text = RECONNECTING
			_set_throw_enabled(false)
		awaiting = true  # until the "sync" result
		return
	if not online and (bot_seats.has(state.current) or paused):
		return  # the computer is thinking (see _after_action), or the game is paused
	if time_left <= 3.0 and ceili(time_left) != ceili(time_left - delta) and _my_turn():
		Sfx.play("tick")
	time_left -= delta
	if time_left <= 5.0 and not clock_called:
		clock_called = true
		_bubble(state.current, UIKit.label("Clock is ticking!", 22, UIKit.RUBY, 0))
	timer_bar.value = maxf(time_left, 0.0)
	if player_cards.has(state.current):
		var ring: TextureProgressBar = player_cards[state.current]["ring"]
		ring.value = maxf(time_left, 0.0)
		var k := clampf(time_left / GameRules.TURN_SECONDS, 0.0, 1.0)
		ring.tint_progress = Color("#ff4a3a").lerp(Color("#7dff7a"), k)
	if time_left <= 0.0 and not online:
		_on_timeout()  # online: the server runs the timer


func _exit_tree() -> void:
	UIKit.clear_cache()


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _my_turn() -> bool:
	if online:
		return state.current == my_seat
	return not bot_seats.has(state.current)


## Local computer player: one action per call, after a short pause.
func _bot_act() -> void:
	var expected := action_seq
	await get_tree().create_timer(Net.BOT_THINK).timeout
	if state == null or action_seq != expected or busy or awaiting or _my_turn() or state.phase == GameState.Phase.GAME_OVER:
		return
	if state.phase == GameState.Phase.THROW:
		_enqueue(state.throw_cowries(), {})
	else:
		var m := GameBot.choose(state)
		_enqueue(state.move(m["pawn"], m["roll_index"]), {})


func _unhandled_input(event: InputEvent) -> void:
	if state == null or busy or awaiting or not _my_turn():
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if state.phase == GameState.Phase.MOVE:
			_try_pick(event.position)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE and state.phase == GameState.Phase.THROW:
			_on_throw_pressed()


func _try_pick(screen_pos: Vector2) -> void:
	var origin := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	if absf(dir.y) < 0.0001:
		return
	var t := (BOARD_Y - origin.y) / dir.y
	if t < 0.0:
		return
	var hit := origin + dir * t
	var c := Vector2i(roundi(hit.x + 3.0), roundi(hit.z + 3.0))
	var fallback: Dictionary = {}
	var out := SEAT_DIRS[state.current]
	var outside := hit.dot(out) > 3.5 and absf(hit.dot(Vector3(out.z, 0, -out.x))) < 1.9  # the row of waiting pawns
	for m: Dictionary in state.legal_moves():
		if not outside if m["from"] == GameState.OUTSIDE else BoardPath.cell(state.current, m["from"]) != c:
			continue
		if m["roll_index"] == selected_roll or state.rolls[m["roll_index"]] == state.rolls[selected_roll]:
			_do_move(m["pawn"], selected_roll)
			return
		if fallback.is_empty():
			fallback = m
	if not fallback.is_empty():
		_do_move(fallback["pawn"], fallback["roll_index"])


func _on_throw_pressed() -> void:
	if lucky_active:
		_lucky_go()
		return
	if busy or awaiting or state == null or state.phase != GameState.Phase.THROW or not _my_turn():
		return
	if online:
		awaiting = true
		_set_throw_enabled(false)
		Net.send_throw()
	else:
		_set_throw_enabled(false)
		_enqueue(state.throw_cowries(), {})


func _do_move(pawn: int, roll_index: int) -> void:
	_clear_marks()
	if online:
		awaiting = true
		Net.send_move(pawn, roll_index)
	else:
		_enqueue(state.move(pawn, roll_index), {})


func _on_timeout() -> void:
	_enqueue(state.timeout(), {})


## Results are animated one after another. Online results carry the server's snapshot,
## which becomes the local state before the animation plays.
func _enqueue(res: Dictionary, snapshot: Dictionary) -> void:
	if state == null or not res.get("ok", false):
		return
	action_seq += 1
	queue.append([res, snapshot])
	if not processing and not busy:
		_run_queue()


func _run_queue() -> void:
	processing = true
	busy = true
	_clear_marks()
	while not queue.is_empty() and state != null:
		var item: Array = queue.pop_front()
		if not item[1].is_empty():
			state = GameState.from_dict(item[1])
		await _play_result(item[0])
	processing = false
	busy = false
	awaiting = false
	if state != null:
		_after_action()


func _play_result(res: Dictionary) -> void:
	match res["kind"]:
		"throw":
			await _play_throw(res)
		"move":
			await _play_move(res)
		"sync":  # back after a lost connection: the board jumps to where the game is now
			_layout_pawns(true)
			if state.phase == GameState.Phase.GAME_OVER:
				_show_game_over()
		"timeout":
			var ev: Array = res["events"]
			var action: Dictionary = res["action"]
			_react(res["seat"], "sad")
			Sfx.play("bad")
			await _show_banner("Time up! %s loses a life" % seat_names[res["seat"]], Color("#ff7b5c"))
			_rebuild_cards()
			if action.is_empty():
				await _play_events(ev.slice(1))
			else:
				await _play_result(action)


func _play_throw(res: Dictionary) -> void:
	await _animate_cowries(res["seat"], res["ups"])
	var col := Color("#ffd35c") if res["bonus"] else Color.WHITE
	var text: String = GameRules.throw_name(res["ups"])
	if res["bonus"]:
		text += "  (%d)  Throw again!" % res["value"]
	if res["bonus"]:
		Sfx.play("bonus")
		_react(res["seat"], "pump")
	await _show_banner(text, col, 0.6 if res["bonus"] else 0.2)  # normal throws: quick pop-up
	await _play_events(res["events"])


func _play_move(res: Dictionary) -> void:
	var seat: int = res["seat"]
	var node: MeshInstance3D = pawn_nodes[Vector2i(seat, res["pawn"])]
	_show_holds()
	node.scale = Vector3.ONE * 1.25
	var full := node.scale
	for i in range(res["from"] + 1, res["to"] + 1):  # hops from square to square and lands softly
		var from := Vector3(node.position.x, BOARD_Y, node.position.z)
		var target := _cell_pos(BoardPath.cell(seat, i), BOARD_Y)
		var far: bool = res["from"] == GameState.OUTSIDE
		var up := 0.55 if far else 0.32
		var tw := create_tween()
		tw.tween_method(func(t: float) -> void:
			_set_pawn(node, from.lerp(target, t), sin(t * PI) * up), 0.0, 1.0, STEP_SECONDS * (1.9 if far else 0.75)).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
		tw.tween_callback(Sfx.play.bind("step", randf_range(0.92, 1.1)))
		tw.tween_property(node, "scale", full * Vector3(1.1, 0.86, 1.1), STEP_SECONDS * 0.1)
		tw.tween_property(node, "scale", full, STEP_SECONDS * 0.15)
		await tw.finished
	for cap: Dictionary in res["captured"]:
		_react(cap["seat"], "sad")
	if not res["captured"].is_empty():
		var tw2 := create_tween().set_parallel(true)
		var spots := _pawn_targets()
		for cap: Dictionary in res["captured"]:
			var key := Vector2i(cap["seat"], cap["pawn"])
			var cn: MeshInstance3D = pawn_nodes[key]
			var from := cn.position
			tw2.tween_method(func(t: float) -> void:  # flies back outside in a high curve
				_set_pawn(cn, from.lerp(spots[key]["pos"], t), sin(t * PI) * 1.1), 0.0, 1.0, 0.45).set_trans(Tween.TRANS_SINE)
		await tw2.finished
	await _layout_pawns(true)
	await _play_events(res["events"])


func _play_events(events: Array) -> void:
	for e: Dictionary in events:
		var s: int = e.get("seat", 0)
		match e["type"]:
			"capture":
				seat_captures[s] = int(seat_captures.get(s, 0)) + int(e.get("count", 1))
				if not online and bot_seats.has(s) and randf() < 0.5:
					_show_chat(s, 7)  # "Ha ha!"
				_react(s, "cheer")
				Sfx.play("cut")
				await _show_banner("CUT!  Inside open.  Extra throw!", Color("#ff6a3d"))
			"home":
				_react(s, "pump")
				Sfx.play("home")
				await _show_banner("Pawn reached home! Extra throw!", Color("#7be08a"))
			"extra_throw":
				pass
			"inside_open":
				await _show_banner("Nobody can move. The inside opens for all!", Color("#ffd35c"))
			"bonus_throw":
				pass
			"no_move":
				_react(s, "shrug")
				await _show_banner("%s needs %s to enter" % [seat_names[s], _entry_text(s)] if _none_on_board(s) else "No move for %s" % seat_names[s], Color("#cccccc"))
			"cancelled":
				_react(s, "sad")
				Sfx.play("bad")
				await _show_banner("3 bonus throws in a row. Turn cancelled!", Color("#ff7b5c"))
			"finished":
				_react(s, "cheer")
				var r: int = e["rank"]
				await _show_banner("%s finishes %s!" % [seat_names[s], _ordinal(r)], Color("#ffd35c"))
			"out":
				_react(s, "out")
				_layout_pawns(false)
				Sfx.play("bad")
				await _show_banner("%s is out (no lives left)" % seat_names[s], Color("#ff7b5c"))
			"life_lost":
				pass
			"turn":
				for c in cowries:
					c.visible = false
			"game_over":
				_show_game_over()
		_rebuild_cards()


func _after_action() -> void:
	if state.phase == GameState.Phase.GAME_OVER:
		return
	var lm := state.legal_moves()
	selected_roll = 0 if lm.is_empty() else lm[0]["roll_index"]  # a throw that can be used
	time_left = GameRules.TURN_SECONDS
	clock_called = false
	timer_bar.max_value = GameRules.TURN_SECONDS
	timer_bar.value = time_left
	_rebuild_cards()
	_rebuild_chips()
	var mine := _my_turn()
	var who: String = seat_names[state.current]
	var you := online or not bot_seats.is_empty()
	if mine and state.current != heard_turn:
		Sfx.play("turn")
	heard_turn = state.current
	if not mine and not online:
		_bot_act()
	if state.phase == GameState.Phase.MOVE:
		if mine:
			_show_marks()
			hint_label.text = "Tap a glowing pawn" if not UIKit.wide else "%s: tap a glowing pawn to move" % ("Your turn" if you else who)
		else:
			hint_label.text = "%s is choosing a move..." % who
		_set_throw_enabled(false)
	else:
		_clear_marks()
		if mine:
			hint_label.text = "%s: throw %s%s" % ["Your turn" if you else who, _entry_text(state.current) + " to enter" if _none_on_board(state.current) else "the cowries",
				"" if OS.has_feature("mobile") else " (Space)"]
		else:
			hint_label.text = "Waiting for %s to throw..." % who
		_set_throw_enabled(mine)


func _animate_cowries(seat: int, ups: int) -> void:
	var faces: Array[bool] = []
	for i in GameRules.COWRIES:
		faces.append(i < ups)
	faces.shuffle()
	var tw := create_tween().set_parallel(true)
	var turn := _view_basis()
	# from the thrower's side of the table
	var hand := SEAT_DIRS[seat] * 6.5 + turn * Vector3(-1.5, 2.5, 0)
	var k := pad_scale
	var pad := _pad_pos()
	if foe_pad.visible and not _is_mine(seat):
		k = foe_scale
		pad = foe_pad.position + Vector3(0, PAD_TOP * k, 0)
	Sfx.play("shake")
	for hit: Array in [[0.46, 1.0], [0.72, 1.15], [0.86, 1.3]]:  # the bounces, see _shell_at
		get_tree().create_timer(hit[0]).timeout.connect(Sfx.play.bind("land", hit[1]))
	for i in cowries.size():
		var cw := cowries[i]
		cw.visible = true
		cw.scale = Vector3.ONE * k
		var start := hand + Vector3(randf_range(-0.25, 0.25), randf_range(-0.2, 0.2), randf_range(-0.25, 0.25))
		# Land on this player's own pad, spread out so the shells don't overlap.
		var ang := TAU * (i + randf_range(-0.2, 0.2)) / cowries.size()
		var land := pad + (Vector3(cos(ang), 0, sin(ang)) * randf_range(0.44, 0.52) + Vector3(0, 0.085 if faces[i] else 0.075, 0)) * k
		var way := Vector3(land.x - start.x, 0, land.z - start.z).normalized()
		var hits: Array[Vector3] = [start, land - way * randf_range(0.3, 0.42) * k, land - way * randf_range(0.06, 0.12) * k, land]
		var roll := Vector3.UP.cross(way)  # rolls forward, the way it flies
		var rest := Basis.from_euler(Vector3(0.0 if faces[i] else PI, randf() * TAU, 0))
		var spin := TAU * randf_range(1.6, 2.4)
		var rock := randf_range(0.18, 0.32) * (1 if randf() < 0.5 else -1)
		var last := randf_range(0.0, 0.05)
		tw.tween_method(func(t: float) -> void: _shell_at(cw, maxf(0.0, t - last), hits, roll, rest, spin, rock, k), 0.0, THROW_SECONDS + last, THROW_SECONDS + last)
	await tw.finished


const THROW_SECONDS := 1.1  # keep in step with Net.anim_seconds


## A shell t seconds after it left the hand: it flies, bounces twice while it rolls out, then rocks until it rests.
func _shell_at(cw: Node3D, t: float, hits: Array[Vector3], roll: Vector3, rest: Basis, spin: float, rock: float, k: float) -> void:
	var p := hits[3]
	var up := 0.0
	var part := [[0.0, 0.46, 1.1], [0.46, 0.72, 0.34 * k], [0.72, 0.86, 0.1 * k]]  # from, to, height
	for i in 3:
		if t < part[i][1]:
			var u: float = (t - part[i][0]) / (part[i][1] - part[i][0])
			p = hits[i].lerp(hits[i + 1], u)
			up = 4.0 * u * (1.0 - u) * part[i][2]
			break
	var angle := spin * pow(maxf(0.0, 1.0 - t / 0.86), 1.6)
	if t > 0.86:
		var s := (t - 0.86) / (THROW_SECONDS - 0.86)
		angle = rock * sin(s * TAU * 1.5) * (1.0 - s)
	up += absf(sin(angle)) * 0.07 * k  # on its edge it stands higher
	cw.transform = Transform3D((Basis(roll, angle) * rest).scaled(Vector3.ONE * k), p + Vector3(0, up, 0))


# ---------------------------------------------------------------- highlights

func _clear_marks() -> void:
	for ch in marks_root.get_children():
		ch.queue_free()


func _show_marks() -> void:
	_clear_marks()
	if state.rolls.is_empty():
		return
	var roll := state.rolls[selected_roll]
	var col := SEAT_COLORS[state.current]
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = col.lightened(0.35)
	var dot_mat := StandardMaterial3D.new()
	dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dot_mat.albedo_color = Color(col.r, col.g, col.b, 0.45)
	for m: Dictionary in state.legal_moves():
		if m["roll"] != roll:
			continue
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.36
		tm.outer_radius = 0.44
		ring.mesh = tm
		ring.material_override = ring_mat
		var big := 1.0
		if m["from"] == GameState.OUTSIDE:
			big = 0.65
			ring.position = _tray_pos(state.current, m["pawn"]) + Vector3(0, 0.02, 0)
		else:
			ring.position = _cell_pos(BoardPath.cell(state.current, m["from"]), BOARD_Y + 0.02)
		ring.scale = Vector3.ONE * big
		marks_root.add_child(ring)
		var pulse := ring.create_tween().set_loops()
		pulse.tween_property(ring, "scale", Vector3.ONE * 1.12 * big, 0.45)
		pulse.tween_property(ring, "scale", Vector3.ONE * big, 0.45)
		var dot := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.3
		cyl.bottom_radius = 0.3
		cyl.height = 0.01
		dot.mesh = cyl
		dot.material_override = dot_mat
		dot.position = _cell_pos(BoardPath.cell(state.current, m["to"]), BOARD_Y + 0.01)
		marks_root.add_child(dot)


# ---------------------------------------------------------------- UI

const THROW_SIZE := 190.0


## Round brass throw button (rendered in Blender) with a carved label under it.
func _build_throw_button() -> Control:
	var box := Control.new()
	box.custom_minimum_size = Vector2(THROW_SIZE, THROW_SIZE)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex: Texture2D = load("res://art/ui/throw_button.png")
	throw_button = TextureButton.new()
	throw_button.texture_normal = tex
	throw_button.ignore_texture_size = true
	throw_button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	throw_button.custom_minimum_size = Vector2(THROW_SIZE, THROW_SIZE)
	throw_button.pivot_offset = Vector2(THROW_SIZE, THROW_SIZE) / 2
	throw_button.size = Vector2(THROW_SIZE, THROW_SIZE)
	throw_button.tooltip_text = "Throw the cowries (Space)"
	var mask := BitMap.new()  # only the round part is clickable
	mask.create_from_image_alpha(tex.get_image(), 0.5)
	throw_button.texture_click_mask = mask
	throw_button.pressed.connect(_on_throw_pressed)
	throw_button.button_down.connect(func() -> void: create_tween().tween_property(throw_button, "scale", Vector2.ONE * 0.9, 0.06))
	throw_button.button_up.connect(func() -> void: create_tween().tween_property(throw_button, "scale", Vector2.ONE, 0.12))
	throw_button.mouse_entered.connect(func() -> void: throw_button.self_modulate = Color(1.12, 1.1, 1.05) if not throw_button.disabled else Color.WHITE)
	throw_button.mouse_exited.connect(func() -> void: throw_button.self_modulate = Color.WHITE)
	box.add_child(throw_button)
	var label := UIKit.label("THROW", 30, UIKit.CREAM, 8)
	label.add_theme_font_override("font", UIKit.font(800))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.position = Vector2(0, THROW_SIZE * 0.655)
	label.size.x = THROW_SIZE
	throw_button.add_child(label)
	return box


## Enabled: full colour with a slow "breathing" pulse. Disabled: dimmed and still.
func _set_throw_enabled(on: bool) -> void:
	throw_button.disabled = not on
	throw_button.get_parent().modulate = Color.WHITE if on else Color(0.55, 0.55, 0.55, 0.75)
	if throw_pulse:
		throw_pulse.kill()
		throw_pulse = null
	throw_button.scale = Vector2.ONE
	if on:
		throw_pulse = create_tween().set_loops()
		throw_pulse.tween_property(throw_button, "scale", Vector2.ONE * 1.06, 0.6).set_trans(Tween.TRANS_SINE)
		throw_pulse.tween_property(throw_button, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_SINE)


func _panel_style(alpha := 0.82) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.06, 0.05, alpha)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(10)
	return sb


func _build_ui() -> void:
	ui = CanvasLayer.new()
	add_child(ui)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UIKit.theme()
	ui_root = root
	ui.add_child(root)

	var top := Control.new()  # one player panel per corner, and the prize pot
	top.set_anchors_preset(Control.PRESET_FULL_RECT)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	top_bar = top
	for i in 4:
		var corner := Control.new()
		corner.custom_minimum_size = PANEL_SIZE
		corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_child(corner)
		corners.append(corner)
	pot_plaque = UIKit.plaque("", Vector2(310, 74), 32)
	top.add_child(pot_plaque)

	var bottom := HBoxContainer.new()  # hint, then the throws you can use
	bottom.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 10)
	var hud := Control.new()  # bottom HUD: centre bar + throw button in the corner
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud)
	hud.add_child(bottom)
	bottom_bar = hud
	hud.add_child(_build_throw_button())

	hint_label = UIKit.label("", 21, UIKit.CREAM, 4)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var hsb := UIKit.dark_box(0.92, 24, UIKit.FRAME)
	hsb.content_margin_top = 8
	hsb.content_margin_bottom = 8
	hsb.content_margin_left = 18
	hsb.content_margin_right = 18
	hint_label.add_theme_stylebox_override("normal", hsb)
	hint_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bottom.add_child(hint_label)

	chips_box = HBoxContainer.new()
	chips_box.add_theme_constant_override("separation", 6)
	bottom.add_child(chips_box)

	timer_bar = ProgressBar.new()  # kept for its value; the HUD shows the ring on the player card

	# Quick chat and pause
	var tools := BoxContainer.new()
	tools.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(tools)
	for e in [["chat", "Quick chat", _toggle_chat], ["", "Menu", _open_pause]]:
		var b := UIKit.round_button(e[0], 78)
		b.tooltip_text = e[1]
		b.pressed.connect(e[2])
		if e[0] == "":
			var lines := Drawn.menu(42)
			lines.position = Vector2(18, 17)
			b.add_child(lines)
		tools.add_child(b)
	tools_box = tools
	chat_menu = PanelContainer.new()
	chat_menu.add_theme_stylebox_override("panel", UIKit.box(Color(0.16, 0.04, 0.05, 0.97), 24, UIKit.FRAME, 3, Vector4(12, 12, 12, 14)))
	chat_menu.visible = false
	hud.add_child(chat_menu)

	banner = Label.new()
	banner.set_anchors_preset(Control.PRESET_CENTER)
	banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	banner.grow_vertical = Control.GROW_DIRECTION_BOTH
	banner.offset_top = -160
	banner.offset_bottom = -80
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	banner.add_theme_font_size_override("font_size", 46)
	banner.add_theme_constant_override("outline_size", 14)
	banner.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.modulate.a = 0.0
	root.add_child(banner)

	# Home screen and the other menus (scripts/ui/home_ui.gd)
	home = HomeUI.new(self)
	root.add_child(home)
	menu_panel = home
	name_edit = home.name_edit
	code_edit = home.code_edit
	status_label = home.status_label
	lan_list = home.lan_list
	lan_code_edit = home.lan_code_edit

	# Matchmaking / room lobby: name, room code (or countdown), four seats filling up, buttons.
	lobby_panel = UIKit.backdrop()
	lobby_panel.visible = false
	root.add_child(lobby_panel)
	var lv := VBoxContainer.new()
	lv.set_anchors_preset(Control.PRESET_FULL_RECT)
	lv.alignment = BoxContainer.ALIGNMENT_CENTER
	lv.add_theme_constant_override("separation", 14)
	lobby_panel.add_child(lv)
	lobby_name = UIKit.plaque("", Vector2(470, 92), 36, true)
	lv.add_child(lobby_name)
	lobby_code = UIKit.plaque("", Vector2(400, 104), 46)
	var code_l: Label = lobby_code.get_node("Text")
	code_l.offset_top = 22
	code_l.add_theme_color_override("font_color", UIKit.GOLD)
	lobby_title = UIKit.label("", 18, UIKit.CREAM, 4)
	lobby_title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	lobby_title.offset_top = 13
	lobby_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lobby_code.add_child(lobby_title)
	lv.add_child(lobby_code)
	lobby_slots = VBoxContainer.new()
	lv.add_child(lobby_slots)
	lobby_list = UIKit.label("", 20, UIKit.CREAM, 5)  # what happens next
	lobby_list.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_child(lobby_list)
	lobby_buttons = BoxContainer.new()
	lobby_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	lobby_buttons.add_theme_constant_override("separation", 14)
	lv.add_child(lobby_buttons)
	add_bot_btn = UIKit.pill_button("Add computer", "blue", "profile", Vector2(320, 84), 28)
	add_bot_btn.pressed.connect(func() -> void: Net.add_bot())
	lobby_buttons.add_child(add_bot_btn)
	start_btn = UIKit.pill_button("Start game", "green", "", Vector2(320, 84), 32)
	start_btn.pressed.connect(func() -> void: Net.start_game())
	lobby_buttons.add_child(start_btn)
	var leave := UIKit.pill_button("Leave", "red", "", Vector2(240, 84), 28)
	leave.pressed.connect(_leave_online)
	lobby_buttons.add_child(leave)

	# Results (filled in by _show_game_over)
	over_panel = UIKit.backdrop()
	over_panel.visible = false
	root.add_child(over_panel)
	over_list = Label.new()  # plain ranking text (tests and logs)


const TALL_TOP := 98.0      # portrait: space above the upper player panels (the pot)
const TALL_BOTTOM := 290.0  # portrait: space under the lower player panels (pad, THROW, then chat, hint, menu)

## Places the match UI. Wide: panels in the corners, tools left, THROW right. Portrait, from the top:
## pot, two panels, board, two panels (3 or 4 players), pad and THROW, then chat / hint / menu.
func _layout_match() -> void:
	if home == null:
		return  # still building
	var tall := not UIKit.wide
	var inset := home._safe_insets()
	var presets := [Control.PRESET_BOTTOM_LEFT, Control.PRESET_BOTTOM_RIGHT, Control.PRESET_TOP_RIGHT, Control.PRESET_TOP_LEFT]
	for i in 4:
		_place(corners[i], presets[i], 16, (-(inset[1] + TALL_BOTTOM - 16) if i < 2 else inset[0] + TALL_TOP - 16) if tall else 0.0)
	_place(pot_plaque, Control.PRESET_CENTER_TOP, 8, inset[0] if tall else 0)
	var throw_box: Control = throw_button.get_parent()
	if not tall:
		_place(throw_box, Control.PRESET_CENTER_RIGHT, 70)
	elif lucky_active:
		_place(throw_box, Control.PRESET_CENTER_BOTTOM, 90, -inset[1])
	else:
		_place(throw_box, Control.PRESET_BOTTOM_RIGHT, 60, -inset[1] - 34)
	(hint_label.get_parent() as Control).offset_bottom = (-30.0 - inset[1]) if tall else -12.0
	tools_box.vertical = not tall
	if tall:  # one button in each lower corner
		tools_box.add_theme_constant_override("separation", roundi(get_viewport().get_visible_rect().size.x - 40 - 2 * 78))
		_place(tools_box, Control.PRESET_BOTTOM_LEFT, 16, -inset[1])
		_place(chat_menu, Control.PRESET_BOTTOM_LEFT, 16, -inset[1] - 92)
	else:
		tools_box.add_theme_constant_override("separation", 14)
		_place(tools_box, Control.PRESET_CENTER_LEFT, 26)
		_place(chat_menu, Control.PRESET_CENTER_LEFT, 118)
	banner.custom_minimum_size.x = UIKit.fit(1100)
	_aim_camera()


func _place(c: Control, preset: Control.LayoutPreset, margin: int, down := 0.0) -> void:
	c.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, margin)
	c.offset_top += down
	c.offset_bottom += down


func _show_menu() -> void:
	state = null
	Sfx.music("menu")
	_layout_match()
	Net.stop_lan_search()
	for c in cowries:
		c.visible = false
	_assign_avatars([0], 0)
	seat_names[0] = Profile.display_name()
	if versus:
		versus.queue_free()
		versus = null
	for ch in pawns_root.get_children():
		ch.queue_free()
	pawn_nodes.clear()
	home.visible = true
	home.refresh_arenas()
	home.hide_busy()
	queue.clear()
	busy = false
	awaiting = false
	_clear_marks()
	menu_panel.visible = true
	lobby_deadline = -1.0
	challenge = ""
	_close_lobby()
	over_panel.visible = false
	top_bar.visible = false
	bottom_bar.visible = false


func _close_lobby() -> void:
	lobby_panel.visible = false
	if search:
		search.queue_free()
		search = null


# ---------------------------------------------------------------- online

## Internet modes: connect to the game server, then run the chosen action.
func _online_go(op: String) -> void:
	if op != "quick":
		game_mode = "friends"
	if op == "join" and code_edit.text.strip_edges().length() != 4:
		status_label.text = "Enter the 4-letter room code"
		return
	_connect_then(op, Net.online_server())


func _connect_then(op: String, url: String) -> void:
	if Net.hosting:
		Net.leave()
	pending_op = op
	Net.quiet = false  # a connection opened for an account request may be reused: keep it now
	if Net.is_connected_to_server():
		_on_net_connected()
		return
	status_label.text = "Connecting..."
	_retry = _connect_then.bind(op, url)
	home.show_busy("Finding players..." if op == "quick" else "Connecting to the game server...", func() -> void:
		pending_op = ""
		Net.leave()
		status_label.text = "")
	Net.connect_to(url)


func _on_net_connected() -> void:
	Net.my_info = {"level": Profile.data["level"], "avatar": Profile.data["avatar"]}
	var player_name := name_edit.text.strip_edges()
	match pending_op:
		"create":
			Net.create_room(player_name)
		"join":
			Net.join_room(code_edit.text, player_name)
		"quick":
			var reply := await Net.account("sync")  # the server must know the account before it takes a fee
			if reply.has("error"):
				if reply["error"] != "" and Net.is_online:
					Net.leave()
					_on_net_lost("Could not open your account")
				return
			Net.quick_match(player_name, game_arena)
		_:
			if pending_op.begins_with("lan:"):
				Net.join_room(pending_op.trim_prefix("lan:"), player_name)
	pending_op = ""
	status_label.text = ""


# ---------------------------------------------------------------- same Wi-Fi

func _host_lan() -> void:
	game_mode = "friends"
	Net.my_info = {"level": Profile.data["level"], "avatar": Profile.data["avatar"]}
	Net.stop_lan_search()
	if Net.host_lan(name_edit.text.strip_edges()):
		status_label.text = ""


func _join_lan(ip: String, code: String) -> void:
	game_mode = "friends"
	_connect_then("lan:" + code, "ws://%s:%d" % [ip, Net.DEFAULT_PORT])


## Joins the Wi-Fi game with the typed code: one the search found, else the address inside the code.
func _join_lan_code() -> void:
	var code := lan_code_edit.text.strip_edges().to_upper()
	var ip: String = Net.lan_code_ip(code, Net.local_ip())
	for g: Dictionary in Net.lan_games.values():
		if g["code"] == code:
			ip = g["ip"]
	if ip.is_empty():
		home.toast("Type the 4-letter code from your friend's screen" if code.length() != 4 or not Net.local_ip().is_empty()
			else "Connect to the same Wi-Fi as your friend first", true)
		return
	_join_lan(ip, code)


func _start_lan_search() -> void:
	_on_lan_games([])
	if not Net.start_lan_search():
		status_label.text = "Cannot search this Wi-Fi (another copy of the game may be searching)"


func _on_lan_games(games: Array) -> void:
	for ch in lan_list.get_children():
		ch.queue_free()
	if games.is_empty():
		home._note(lan_list, "Searching... ask a friend to tap \"Host a game\"")
		return
	for g: Dictionary in games:
		var b := UIKit.button("Join %s's game  (%d/4)" % [g["name"], g["players"]], "green", Vector2(0, 56), 22, "pawn")
		b.pressed.connect(_join_lan.bind(g["ip"], g["code"]))
		lan_list.add_child(b)


func _on_net_lost(reason: String) -> void:
	var wifi := pending_op.begins_with("lan:")
	pending_op = ""
	var was_playing := state != null and online
	var in_lobby := lobby_panel.visible
	_show_menu()
	status_label.text = reason
	var kind := "lost"
	if reason.begins_with("Could not host"):
		kind = "error"
	elif wifi:
		kind = "wifi"
	elif reason.begins_with("Could not"):  # never got through
		kind = "server" if _has_network() else "offline"
	elif not was_playing and not in_lobby:
		kind = "server" if _has_network() else "offline"
	home.show_state(kind, reason, _retry if kind != "error" and _retry.is_valid() else Callable())


## True when the device has any non-loopback network address (Wi-Fi or mobile data).
func _has_network() -> bool:
	for a: String in IP.get_local_addresses():
		if not (a.begins_with("127.") or a == "::1" or a.begins_with("fe80") or a.begins_with("169.254.")):
			return true
	return false


func _on_lobby(info: Dictionary) -> void:
	home.hide_busy()
	menu_panel.visible = false
	lobby_buttons.vertical = not UIKit.wide
	lobby_panel.visible = true
	lobby_deadline = -1.0
	if search and not info["public"]:
		search.queue_free()
		search = null
	var title: Label = lobby_name.get_node("Text")
	var code: Label = lobby_code.get_node("Text")
	title.text = "Play with Friends"
	code.text = info["code"]
	lobby_title.text = "ROOM CODE"
	var notes: Array[String] = []
	var host: bool = info["you_host"]
	if info["public"]:
		lobby_deadline = _now() + float(info["starts_in"])
		var ar: int = clampi(int(info.get("arena", 0)), 0, Profile.ARENAS.size() - 1)
		title.text = Profile.ARENAS[ar]["name"]
		lobby_title.text = "FINDING PLAYERS"
		notes.append("Entry %s  ·  Prize pot %s" % [UIKit.format_coins(Profile.ARENAS[ar]["fee"]), UIKit.format_coins(Profile.prize(ar, 1))])
		if search == null:
			seat_info.clear()
			var me := {"name": Profile.display_name(), "level": Profile.data["level"], "avatar": Profile.data["avatar"], "color": SEAT_COLORS[0],
				"frame": Profile.data["frame"], "country": Profile.data["country"]}
			search = VersusUI.new(title.text, [me], ar, Profile.ARENAS[ar]["fee"], "", float(info["starts_in"]), false, _leave_online)
			lobby_panel.add_child(search)
		search.search_for(float(info["starts_in"]))
	elif info["lan"]:
		title.text = "Same Wi-Fi"
		lobby_title.text = "WI-FI CODE"
		if host:
			notes.append("Friends open \"Same Wi-Fi\" and tap your game, or type this code.")
	else:
		notes.append("Share the room code with your friends.")
		if host and challenge != "":
			_invite(challenge, info["code"])
			challenge = ""
	if not host and not info["public"]:
		notes.append("Waiting for the host to start...")
	lobby_list.text = "\n".join(notes)
	for ch in lobby_slots.get_children():
		ch.queue_free()
	var players: Array = info["players"]
	lobby_names.assign(players.map(func(p: Dictionary) -> String: return p["name"]))
	var cards: Array[Control] = []
	for i in Profile.ARENA_SEATS if info["public"] else 4:
		cards.append(_lobby_slot(players[i] if i < players.size() else {}, i))
	lobby_slots.add_child(UIKit.card_rows(cards, 4 if UIKit.wide else 2, 16))
	add_bot_btn.visible = host
	add_bot_btn.disabled = players.size() >= 4
	start_btn.visible = host
	start_btn.disabled = players.size() < 2


## Puts an invitation to this room into a friend's inbox.
func _invite(friend: String, room: String) -> void:
	var res := await Net.account("invite", [friend, room])
	if lobby_panel.visible and lobby_code.get_node("Text").text == room:
		lobby_list.text += "\n" + (str(res["error"]) if res.has("error") else "Your friend sees the invitation in their inbox.")


## One seat in the lobby: a player card, or an empty seat that is waiting.
func _lobby_slot(p: Dictionary, i: int) -> Control:
	var size := Vector2(214, 290) if UIKit.wide else Vector2(250, 304)
	if p.is_empty():
		var card := UIKit.player_card(size, SEAT_COLORS[i], -1, 0, "Waiting...")
		var tw := card.create_tween().set_loops()
		tw.tween_property(card, "modulate", Color(0.7, 0.7, 0.7), 0.7)
		tw.tween_property(card, "modulate", Color.WHITE, 0.7)
		return card
	var foot := UIKit.tag("READY", Color("#8fdc6a"))
	if p.get("host", false):
		foot = UIKit.tag("HOST", UIKit.GOLD)
	elif p.get("bot", false):
		foot = UIKit.tag("COMPUTER", Color("#c79be8"))
	return UIKit.player_card(size, SEAT_COLORS[i], int(p.get("avatar", 0)), int(p.get("level", 1)), p["name"], foot)


func _on_server_message(text: String) -> void:
	awaiting = false  # a rejected action: let the player try again
	if text == Net.NO_PLAYERS:
		_no_players()
		return
	if state == null:
		home.hide_busy()
		status_label.text = text
		if text.ends_with("not found") or text.ends_with("is full"):
			home.show_state("not_found" if text.ends_with("not found") else "full", text)
		if lobby_panel.visible:
			lobby_list.text += "\n" + text
	else:
		_show_banner(text, Color("#ffb38a"), 1.6)
		if not busy:
			_after_action()


## The search for an opponent ended without one. Nothing was paid.
func _no_players() -> void:
	_leave_online()
	home.show_state("no_players", "", _retry)


func _leave_online() -> void:
	if Net.is_online:
		Net.leave()
	online = false
	_show_menu()


func _show_game_over() -> void:
	var order := state.seats.duplicate()
	order.sort_custom(func(x: int, y: int) -> bool:
		var rx: int = state.rank[x] if state.rank[x] > 0 else 99
		var ry: int = state.rank[y] if state.rank[y] > 0 else 99
		return rx < ry)
	var lines: Array[String] = []
	for s: int in order:
		lines.append("%s   %s" % [_ordinal(state.rank[s]) if state.rank[s] > 0 else "Out", seat_names[s]])
	over_list.text = "\n".join(lines)
	var me := my_seat if online else 0
	var earned := {}
	if state.seats.has(me):
		earned = Profile.record_game(state.rank[me], int(seat_captures.get(me, 0)), game_mode, game_arena)
	var won := state.seats.has(me) and state.rank[me] == 1
	var ended := state
	chat_menu.visible = false
	await _win_band(won, me)
	if state != ended:
		return  # left meanwhile
	bottom_bar.visible = false
	top_bar.visible = false
	_close_pause()
	for ch in over_panel.get_children():
		ch.queue_free()
	var wide := UIKit.wide
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 10 if wide else 26)
	UIKit.fit_holder(over_panel).add_child(v)
	v.add_child(UIKit.plaque("You won!" if won else "Results", Vector2(430, 100) if wide else Vector2(540, 128), 40 if wide else 50, true))
	var new_chest: int = int(Profile.data["chests"].back()["type"]) if game_mode == "arena" and Profile.data["chests"].size() > chests_before else -1
	if state.seats.size() == 2 and state.seats.has(me):
		_duel_results(v, me, won, earned, new_chest)
	else:
		_table_results(v, order, me, earned)
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 20)
	v.add_child(btns)
	var bs := Vector2(300, 84) if wide else Vector2(320, 100)
	if game_mode != "friends":
		var again := UIKit.pill_button("Play again", "green", "", bs, 34)
		again.pressed.connect(_play_again)
		btns.add_child(again)
	var to_home := UIKit.pill_button("Home", "maroon", "home", bs, 34)
	to_home.pressed.connect(_leave_online)
	btns.add_child(to_home)
	over_panel.move_to_front()  # over chat bubbles that are still showing
	over_panel.visible = true
	if new_chest >= 0:
		await get_tree().create_timer(2.4).timeout
		if over_panel.visible and state == ended:
			await _chest_popup(new_chest)
	if not earned.is_empty() and not earned["levels"].is_empty():
		await get_tree().create_timer(1.6 if new_chest < 0 else 0.3).timeout
		if over_panel.visible and state == ended:
			_level_up_popup(earned)


## The moment the match ends: a band across the table, with gold paper for the winner.
func _win_band(won: bool, me: int) -> void:
	Sfx.play("win" if won else "lose")
	var winner := state.rank.find(1)
	var root := ColorRect.new()
	root.color = Color(0, 0, 0, 0.45)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.add_child(root)
	var here := state.seats.has(me) and _is_mine(me) and (online or not bot_seats.is_empty())
	var band := UIKit.centred(UIKit.title("YOU WIN!" if won and here else "YOU LOSE" if here else "%s WINS!" % seat_names[winner].to_upper() if winner >= 0 else "GAME OVER", 96 if won or not here else 76))
	band.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	band.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	band.anchor_left = 0.0
	band.anchor_right = 1.0
	band.offset_left = -8
	band.offset_right = 8
	band.offset_top = -100
	band.offset_bottom = 100
	band.add_theme_stylebox_override("normal", UIKit.box(Color("#8a1420") if won or not here else Color("#2a2a34"), 0, UIKit.GOLD if won or not here else Color("#8a8a96"), 6))
	root.add_child(band)
	band.pivot_offset = Vector2(root.size.x / 2 + 8, 100)
	band.scale = Vector2(1.0, 0.0)
	band.create_tween().tween_property(band, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if won or not here:
		UIKit.confetti(root)
	await get_tree().create_timer(2.2).timeout
	root.queue_free()


## Two players: the winner with a crown beside the other, what you earned, and "add friend".
func _duel_results(v: VBoxContainer, me: int, won: bool, earned: Dictionary, new_chest: int) -> void:
	var foe: int = state.seats[0] if state.seats[1] == me else state.seats[1]
	var side := 170.0 if UIKit.wide else 250.0
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 40 if UIKit.wide else 10)
	v.add_child(row)
	var people := {}
	for s: int in [me, foe]:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		row.add_child(col)
		var first: bool = state.rank[s] == 1
		var tag := UIKit.tag("★ Winner ★", UIKit.GOLD)
		tag.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		tag.modulate.a = 1.0 if first else 0.0
		col.add_child(tag)
		var gap := Control.new()
		gap.custom_minimum_size.y = side * 0.2
		col.add_child(gap)
		var p := _person(s)
		people[s] = p
		var f := VersusUI.fighter(p, side, "%d of %d pawns home" % [state.pawns[s].count(BoardPath.LAST), GameRules.PAWNS_PER_PLAYER])
		col.add_child(f)
		var face: Control = f.get_node("Face")
		if first:
			var glow := Drawn.rays(side * 1.7)
			glow.show_behind_parent = true
			glow.position = -Vector2.ONE * side * 0.35
			face.add_child(glow)
			var crown := UIKit.icon("res://art/ui/crown.png", side * 0.42)
			crown.position = Vector2(side * 0.29, -side * 0.25)
			crown.size = crown.custom_minimum_size
			face.add_child(crown)
		else:
			face.modulate = Color(0.72, 0.72, 0.72)
		UIKit.pop_in(col, 0.3)
	var vs := UIKit.icon("res://art/ui/vs.png", 120)
	vs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(vs)
	row.move_child(vs, 1)
	if people[foe]["code"] != "" and not Profile.data["friends"].has(people[foe]["code"]):
		var add := UIKit.pill_button("Add friend", "orange", "people", Vector2(maxf(side, 210), 64), 24)
		add.pressed.connect(func() -> void:
			add.disabled = true
			var res := await Net.account("friend_add", people[foe]["code"])
			(add.find_child("Text", true, false) as Label).text = "Sent" if res.has("ok") else "Not now")
		row.get_child(2).add_child(add)
		var same := Control.new()  # keeps both portraits at one height
		same.custom_minimum_size.y = 64
		row.get_child(0).add_child(same)
	if earned.is_empty():
		return
	var cards: Array[Control] = []
	var rewards: Array[Dictionary] = [{"xp": earned["xp"]}]
	if earned["coins"] > 0:
		rewards.push_front({"coins": earned["coins"]})
	if earned["pass"] > 0 and Profile.data["pass_points"] > pass_before:
		rewards.append({"points": earned["pass"]})
	if new_chest >= 0:
		rewards.append({"chest": new_chest})
	for i in rewards.size():
		var c := UIKit.reward_card(rewards[i], Vector2(120, 136) if UIKit.wide else Vector2(154, 174))
		c.modulate.a = 0.0
		var tw := c.create_tween()
		tw.tween_interval(0.4 + 0.2 * i)
		tw.tween_callback(UIKit.pop_in.bind(c, 0.3))
		cards.append(c)
	v.add_child(UIKit.card_rows(cards, 4, 12))
	if won and game_mode == "arena" and new_chest < 0 and chests_before >= Profile.CHEST_SLOTS:
		v.add_child(UIKit.centred(UIKit.label("No chest: your chest places are full. Open one first!", 22, UIKit.GOLD, 5)))
	var xp_row := _earnings_row(earned)
	xp_row.custom_minimum_size.x = UIKit.fit(684)
	xp_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(xp_row)
	if won and game_mode == "arena":
		var ad := UIKit.pill_button("2x coins for a video", "orange", "coins", Vector2(420, 84), 28)
		ad.modulate = Color(0.75, 0.75, 0.75)
		ad.pressed.connect(func() -> void: (ad.find_child("Text", true, false) as Label).text = "Opens on Google Play")
		v.add_child(ad)


## Three or four players: the podium and a table.
func _table_results(v: VBoxContainer, order: Array, me: int, earned: Dictionary) -> void:
	var wide := UIKit.wide
	var body := BoxContainer.new()  # wide: podium beside the table; portrait: above it
	body.vertical = not wide
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_theme_constant_override("separation", 24)
	v.add_child(body)
	body.add_child(_podium(560 if wide else 640))
	var table := VBoxContainer.new()
	table.alignment = BoxContainer.ALIGNMENT_CENTER
	table.add_theme_constant_override("separation", 10)
	table.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	table.custom_minimum_size.x = UIKit.fit(680) if not wide else 640.0
	body.add_child(table)
	for i in order.size():
		var row := _result_row(order[i], order[i] == me)
		table.add_child(row)
		row.modulate.a = 0.0  # the rows appear one after the other
		var tw := row.create_tween()
		tw.tween_interval(0.35 + 0.14 * i)
		tw.tween_callback(UIKit.pop_in.bind(row, 0.25))
	if not earned.is_empty():
		table.add_child(_earnings_row(earned))


## The chest you won, and when it opens.
func _chest_popup(type: int) -> void:
	Sfx.play("levelup")
	var v := _popup("Victory Chest")
	var pic := UIKit.icon("chest_%d" % type, 260)
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(pic)
	v.add_child(UIKit.title(Profile.CHESTS[type]["name"], 36))
	v.add_child(UIKit.centred(UIKit.label("Opens in %d h. You find it under Chests on the home page." % Profile.CHESTS[type]["hours"], 22, UIKit.CREAM, 4), true))
	var ok := UIKit.pill_button("Great!", "green", "", Vector2(280, 84), 32)
	v.add_child(ok)
	ok.grab_focus()
	await ok.pressed
	_popup_dim(v).queue_free()


## A panel in the middle of the match screen; returns its column.
func _popup(title: String) -> VBoxContainer:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	(over_panel if over_panel.visible else ui_root).add_child(dim)  # goes away together with the results
	var p := UIKit.panel(Vector4(40, 32, 40, 42))
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.custom_minimum_size.x = UIKit.fit(560)
	UIKit.fit_holder(dim).add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	v.add_child(UIKit.title_plaque(title, 380, 36))
	UIKit.pop_in(p)
	return v


func _popup_dim(v: VBoxContainer) -> Control:
	return v.get_parent().get_parent().get_parent()  # panel, fitting layer, dim


func _play_again() -> void:
	var mode := game_mode
	var arena := game_arena
	_leave_online()
	if mode == "arena":
		home._set_arena(arena)
		home._on_play()
	elif mode == "practice":
		_start_game(last_local[0], last_local[1])


## Carved podium, `width` wide, with the first three players standing on it.
func _podium(width: float) -> Control:
	var pic := UIKit.tex("podium")
	var box := Control.new()
	var big := width * 0.32
	var top := big * 1.22  # room for the winner's portrait and crown
	box.custom_minimum_size = Vector2(width, top + width * pic.get_height() / pic.get_width())
	box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var steps := TextureRect.new()
	steps.texture = pic
	steps.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	steps.position.y = top
	steps.size = Vector2(width, box.custom_minimum_size.y - top)
	box.add_child(steps)
	for s: int in state.seats:
		var r: int = state.rank[s]
		if r < 1 or r > 3:
			continue
		var side := big if r == 1 else big * 0.84
		var foot: Vector2 = [Vector2(0.508, 0.03), Vector2(0.19, 0.115), Vector2(0.818, 0.14)][r - 1] * width  # middle of the velvet
		var av := UIKit.avatar(seat_avatar.get(s, s), side, SEAT_COLORS[s].darkened(0.35), "ring_ornate")
		av.position = Vector2(foot.x - side / 2, top + foot.y - side)
		av.size = av.custom_minimum_size
		box.add_child(av)
		if r == 1:
			var crown := UIKit.icon("res://art/ui/crown.png", side * 0.5)
			crown.position = Vector2(side * 0.25, -side * 0.31)
			crown.size = crown.custom_minimum_size
			av.add_child(crown)
		av.modulate.a = 0.0
		var tw := av.create_tween()
		tw.tween_interval([0.5, 0.3, 0.1][r - 1])  # 3rd, 2nd, then the winner
		tw.tween_callback(UIKit.pop_in.bind(av, 0.3))
	return box


## One line of the results table: place, portrait, name, pawns home and, in an arena, coins won.
func _result_row(s: int, mine: bool) -> Control:
	var h := 76.0 if UIKit.wide else 92.0
	var r: int = state.rank[s]
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.row_box(mine, Vector4(18, 5, 20, 7)))
	p.custom_minimum_size.y = h
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	p.add_child(row)
	if r > 0:
		row.add_child(UIKit.icon(["medal_gold", "medal_silver", "medal_bronze", "rank_4"][r - 1], h * 0.68))
	else:
		var out := UIKit.label("Out", 24, UIKit.BAD, 5)
		out.custom_minimum_size.x = h * 0.68
		out.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(out)
	var av := UIKit.avatar(seat_avatar.get(s, s), h * 0.8, SEAT_COLORS[s].darkened(0.35))
	av.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(av)
	var n := UIKit.label(seat_names[s], 27, UIKit.CREAM, 6)
	n.add_theme_font_override("font", UIKit.font(800))
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(n)
	row.add_child(UIKit.gold_line(h * 0.5))
	var pawn := UIKit.icon("pawn_white", h * 0.5)
	pawn.modulate = SEAT_COLORS[s].lightened(0.2)
	row.add_child(pawn)
	row.add_child(UIKit.label("%d/%d" % [state.pawns[s].count(BoardPath.LAST), GameRules.PAWNS_PER_PLAYER], 26, UIKit.CREAM, 5))
	if game_mode == "arena":
		row.add_child(UIKit.gold_line(h * 0.5))
		row.add_child(UIKit.icon("coin", h * 0.46))
		var won: int = Profile.prize(game_arena, r)
		var c := UIKit.label("+%s" % UIKit.format_coins(won) if won > 0 else "0", 28, UIKit.GOLD, 6)
		c.custom_minimum_size.x = 96
		row.add_child(c)
	return p


## Your coins and XP from this game, with the XP bar filling up.
func _earnings_row(e: Dictionary) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.row_box(false, Vector4(18, 8, 18, 10)))
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 14)
	p.add_child(h)
	var coin_icon := UIKit.icon("coin_pile", 62)
	h.add_child(coin_icon)
	var coins := UIKit.label("+0", 30, UIKit.GOLD, 6)
	coins.custom_minimum_size.x = 120
	h.add_child(coins)
	coin_icon.visible = game_mode == "arena" and state.seats.size() > 2  # two players: on its own card
	coins.visible = coin_icon.visible
	var tw := coins.create_tween()
	tw.tween_method(func(x: float) -> void: coins.text = "+" + UIKit.format_coins(roundi(x)), 0.0, float(e["coins"]), 1.0)
	h.add_child(UIKit.level_badge(e["level_before"], 60))
	var xb := UIKit.bar("bar_xp", 170, 24)
	xb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	xb.max_value = Profile.xp_needed(e["level_before"])
	xb.value = e["xp_before"]
	h.add_child(xb)
	var target: float = minf(xb.max_value, e["xp_before"] + e["xp"])
	var tw2 := xb.create_tween()
	tw2.tween_interval(0.3)
	tw2.tween_property(xb, "value", target, 1.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	h.add_child(UIKit.label("+%d XP" % e["xp"], 26, UIKit.GOOD, 5))
	if game_mode == "practice":
		h.add_child(UIKit.label("(practice: half XP)", 19, UIKit.MUTED, 4))
	return p


func _level_up_popup(e: Dictionary) -> void:
	Sfx.play("levelup")
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	over_panel.add_child(dim)
	var p := UIKit.panel(Vector4(44, 34, 44, 44))
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.custom_minimum_size.x = 520
	UIKit.fit_holder(dim).add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	v.add_child(UIKit.plaque("LEVEL UP!", Vector2(440, 118), 40, true))
	var badge := UIKit.level_badge(e["levels"].back(), 170)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(badge)
	if e["unlocks"].is_empty():
		v.add_child(UIKit.label("Keep playing to unlock new arenas and items.", 19, UIKit.CREAM, 3))
	else:
		var u := UIKit.label("Unlocked:", 20, UIKit.MUTED, 3)
		u.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(u)
		for line: String in e["unlocks"]:
			var l := UIKit.label(line, 24, UIKit.GOLD, 5)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(l)
	var ok := UIKit.pill_button("Great!", "green", "", Vector2(280, 84), 32)
	ok.pressed.connect(dim.queue_free)
	v.add_child(ok)
	UIKit.pop_in(p, 0.35)
	var spin := badge.create_tween().set_loops(3)
	badge.pivot_offset = Vector2(85, 85)
	spin.tween_property(badge, "scale", Vector2.ONE * 1.15, 0.25)
	spin.tween_property(badge, "scale", Vector2.ONE, 0.25)


func _rebuild_cards() -> void:
	for c in corners:
		for ch in c.get_children():
			ch.queue_free()
	player_cards.clear()
	if state == null:
		return
	for s: int in state.seats:
		corners[_corner(s)].add_child(_player_card(s))
	var l: Label = pot_plaque.get_node("Text")
	var pot: int = Profile.prize(game_arena, 1) if game_mode == "arena" else 0
	l.text = UIKit.format_coins(pot) if pot > 0 else _mode_title()
	l.add_theme_font_size_override("font_size", 38 if pot > 0 else 27)
	l.offset_left = 44 if pot > 0 else 0
	if pot > 0 and not pot_plaque.has_node("Coin"):
		var coin := UIKit.icon("coin_pile", 84)
		coin.name = "Coin"
		coin.position = Vector2(30, -8)
		coin.size = Vector2(84, 84)
		pot_plaque.add_child(coin)
	if pot_plaque.has_node("Coin"):
		pot_plaque.get_node("Coin").visible = pot > 0


const PANEL_SIZE := Vector2(326, 128)

## HUD card: avatar with the turn timer ring and level star, name, lives (hearts), pawns home
## and whether the inner rings are open (captured at least once).
func _player_card(s: int) -> Control:
	var turn := s == state.current and state.phase != GameState.Phase.GAME_OVER
	var root := Control.new()
	root.size = PANEL_SIZE
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pc := PanelContainer.new()
	var sb := UIKit.dark_box(0.95, 22, SEAT_COLORS[s].lightened(0.45) if turn else UIKit.FRAME)
	sb.set_border_width_all(3)
	if turn:
		sb.shadow_color = Color(SEAT_COLORS[s].lightened(0.2), 0.75)
		sb.shadow_size = 16
	sb.content_margin_left = 3
	sb.content_margin_right = 3
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	pc.add_theme_stylebox_override("panel", sb)
	pc.position = Vector2(62, 18)
	pc.size = Vector2(PANEL_SIZE.x - 62, 94)
	root.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	pc.add_child(v)
	var n := UIKit.label(seat_names[s] + (" (you)" if online and s == my_seat else ""), 21, UIKit.CREAM, 5)
	n.add_theme_font_override("font", UIKit.font(800))
	n.clip_text = true
	var nsb := StyleBoxFlat.new()  # name strip in the pawn colour
	nsb.bg_color = SEAT_COLORS[s].darkened(0.35)
	nsb.corner_radius_top_left = 18
	nsb.corner_radius_top_right = 18
	nsb.content_margin_left = 68
	nsb.content_margin_right = 10
	nsb.content_margin_top = 3
	nsb.content_margin_bottom = 2
	n.add_theme_stylebox_override("normal", nsb)
	v.add_child(n)
	var pad := MarginContainer.new()
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_left", 72)
	v.add_child(pad)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	pad.add_child(row)

	var av := Drawn.portrait(seat_avatar.get(s, s), _person(s)["frame"], 112, SEAT_COLORS[s].darkened(0.35))
	av.position = Vector2(4, 8)
	av.size = Vector2(112, 112)
	root.add_child(av)
	var ring := TextureProgressBar.new()  # countdown around the portrait of the player to move
	ring.texture_progress = UIKit.tex("avatar_ring")
	ring.fill_mode = TextureProgressBar.FILL_CLOCKWISE
	ring.nine_patch_stretch = true
	ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 1)
	ring.max_value = GameRules.TURN_SECONDS
	ring.value = time_left if turn else 0.0
	ring.visible = turn
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	av.add_child(ring)
	var badge := UIKit.level_badge(_seat_level(s), 42)
	badge.position = Vector2(80, 76)
	av.add_child(badge)
	if state.rank[s] > 0:
		row.add_child(UIKit.icon(["", "medal_gold", "medal_silver", "medal_bronze"][mini(state.rank[s], 3)] if state.rank[s] <= 3 else "trophy", 26))
		row.add_child(UIKit.label("Finished " + _ordinal(state.rank[s]), 17, UIKit.GOLD, 3))
	elif state.is_out[s]:
		row.add_child(UIKit.label("OUT", 18, UIKit.BAD, 3))
	else:
		for i in GameRules.START_LIVES:
			var heart := UIKit.icon("heart", 24)
			if i >= state.lives[s]:
				heart.modulate = Color(0.25, 0.25, 0.25, 0.7)
			row.add_child(heart)
		var home := 0
		for i: int in state.pawns[s]:
			if i == BoardPath.LAST:
				home += 1
		var sp := Control.new()
		sp.custom_minimum_size.x = 6
		row.add_child(sp)
		var pawn := UIKit.icon("pawn_white", 24)
		pawn.modulate = SEAT_COLORS[s].lightened(0.2)
		row.add_child(pawn)
		row.add_child(UIKit.label("%d/%d" % [home, GameRules.PAWNS_PER_PLAYER], 17, UIKit.CREAM, 3))
		var gate := UIKit.icon("lock", 22)
		gate.modulate = Color(1, 1, 1, 0.25) if state.has_captured[s] else Color.WHITE
		gate.tooltip_text = "Inner rings open" if state.has_captured[s] else "Capture a pawn to open the inner rings"
		gate.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(gate)
	if state.is_out[s]:
		root.modulate = Color(0.6, 0.6, 0.6)
	player_cards[s] = {"panel": pc, "ring": ring}
	return root


func _seat_level(s: int) -> int:
	if seat_level.has(s):
		return seat_level[s]
	if (not online and s == 0) or (online and s == my_seat):
		return Profile.data["level"]
	return 1


func _rebuild_chips() -> void:
	for ch in chips_box.get_children():
		ch.queue_free()
	if state == null:
		return
	var side := 64.0 if UIKit.wide else clampf(240.0 / maxi(1, state.rolls.size()) - 6.0, 40.0, 64.0)
	for i in state.rolls.size():
		var sel := i == selected_roll
		var b := UIKit.button(str(state.rolls[i]), "green" if sel else "gold", Vector2(side, 64), 32)
		b.tooltip_text = "Move %d" % state.rolls[i]
		b.disabled = state.phase != GameState.Phase.MOVE or not _my_turn()
		b.pressed.connect(_on_chip.bind(i))
		chips_box.add_child(b)


func _on_chip(i: int) -> void:
	if busy:
		return
	selected_roll = i
	_rebuild_chips()
	_show_marks()


func _show_banner(text: String, color: Color, hold := 0.6) -> void:
	banner.text = text
	banner.add_theme_color_override("font_color", color)
	banner.scale = Vector2.ONE
	var tw := create_tween()
	tw.tween_property(banner, "modulate:a", 1.0, 0.15)
	tw.tween_interval(hold)
	tw.tween_property(banner, "modulate:a", 0.0, 0.25)
	await tw.finished


func _ordinal(n: int) -> String:
	match n:
		1: return "1st"
		2: return "2nd"
		3: return "3rd"
	return "%dth" % n


# ---------------------------------------------------------------- arenas, rewards, cosmetics

## PLAY on an arena card: online quick match for that arena; the fee is taken when the game starts.
func start_arena(arena: int) -> void:
	game_mode = "arena"
	game_arena = arena
	_connect_then("quick", Net.online_server())


## Lucky Throw: once a day, throw the cowries at your own pad for coins. result: {ups, got}, already
## decided and paid (Profile.act); the throw shows it.
func start_lucky_throw(result: Dictionary) -> void:
	if lucky_active:
		return
	lucky_result = result
	lucky_active = true
	home.visible = false
	_layout_match()
	for c in cowries:
		c.visible = false
	bottom_bar.visible = true
	tools_box.visible = false
	board_node.get_parent().visible = false
	timer_bar.visible = false
	chips_box.visible = false
	hint_label.text = "Ashta (all down) wins %d coins. 2 up wins nothing." % Profile.LUCKY_COINS[GameRules.ASHTA]
	_set_throw_enabled(true)


func _lucky_go() -> void:
	_set_throw_enabled(false)
	var ups: int = lucky_result["ups"]
	await _animate_cowries(0, ups)
	var got: int = lucky_result["got"]
	var what: String = GameRules.throw_name(ups) if GameRules.is_bonus(ups) else "%d up" % ups
	await _show_banner("%s  +%d coins" % [what, got] if got > 0 else "%s: no luck" % what, Color("#ffd35c"), 1.4)
	bottom_bar.visible = false
	timer_bar.visible = true
	chips_box.visible = true
	lucky_active = false
	tools_box.visible = true
	board_node.get_parent().visible = true
	_show_menu()
	if got > 0:
		home.coin_burst(home._lucky_tile["button"], got)
	elif Profile.lucky_again_ready(Profile.now()):
		home.open_lucky_again()


func _on_dialog_closed() -> void:
	if state == null:
		Net.stop_lan_search()


## Equipped cowries and board cloth; in arena games, the arena's felt colour on the pad.
func apply_cosmetics() -> void:
	for c in cowries:
		ItemLooks.dress_cowrie(c, Profile.equipped("cowrie"))
	ItemLooks.dress_cloth(board_node, Profile.equipped("cloth"))
	var arena_on := state != null and game_mode == "arena"
	for p in [pad_node, foe_pad]:
		_tint(p, "Felt", Color(Profile.ARENAS[game_arena]["felt"] if arena_on else "#8e1f1a").darkened(0.4))


## Graphics setting: auto = low on phones, high elsewhere. Low drops shadows and anti-aliasing.
func apply_graphics() -> void:
	var g: String = Profile.setting("graphics")
	var low := g == "low" or (g == "auto" and OS.has_feature("mobile"))
	sun.shadow_enabled = not low
	sun.light_energy = 0.38
	world_env.ambient_light_energy = 0.27 if low else 0.24
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED if low else Viewport.MSAA_4X


# ---------------------------------------------------------------- quick chat and pause

func _toggle_chat() -> void:
	chat_menu.visible = not chat_menu.visible and state != null
	if chat_menu.visible:
		_fill_chat()
		UIKit.pop_in(chat_menu)


func _fill_chat() -> void:
	for ch in chat_menu.get_children():
		chat_menu.remove_child(ch)
		ch.queue_free()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	chat_menu.add_child(v)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	v.add_child(tabs)
	for e in [["chat", "Chat"], ["emoji", "Emoji"]]:
		var t := UIKit.button(e[1], "gold" if chat_tab == e[0] else "wood", Vector2(196, 60), 24)
		t.pressed.connect(func() -> void:
			chat_tab = e[0]
			_fill_chat())
		tabs.add_child(t)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(400, 330)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var g := GridContainer.new()
	g.columns = 2 if chat_tab == "chat" else 4
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	scroll.add_child(g)
	if chat_tab == "chat":
		for i in CHAT_LINES.size():
			var b := UIKit.button(CHAT_LINES[i], "wood", Vector2(190, 60), 20)
			b.pressed.connect(_send_chat.bind(i))
			g.add_child(b)
	else:
		for i in Drawn.EMOJIS.size():
			var b := Button.new()
			b.flat = true
			b.custom_minimum_size = Vector2(92, 92)
			b.tooltip_text = Drawn.EMOJIS[i]
			var pic := Drawn.emoji(i, 80)
			pic.position = Vector2(6, 6)
			b.add_child(pic)
			UIKit.press_bounce(b)
			b.pressed.connect(_send_chat.bind(CHAT_LINES.size() + i))
			g.add_child(b)
	home._let_scroll(g)
	_layout_match.call_deferred()


func _send_chat(i: int) -> void:
	chat_menu.visible = false
	if _now() - chat_last < Net.CHAT_GAP:
		return
	chat_last = _now()
	if online:
		Net.send_chat(i)  # the server echoes it to everyone, including us
	else:
		_show_chat(0 if not bot_seats.is_empty() else state.current, i)


## Speech bubble under a player's card for a moment: a phrase or, after the phrases, an emoji.
func _show_chat(seat: int, i: int) -> void:
	if i >= 0 and i < CHAT_LINES.size():
		_bubble(seat, UIKit.label(CHAT_LINES[i], 22, UIKit.DARK, 0))
	elif i >= CHAT_LINES.size() and i < CHAT_LINES.size() + Drawn.EMOJIS.size():
		_bubble(seat, Drawn.emoji(i - CHAT_LINES.size(), 96))


func _bubble(seat: int, content: Control) -> void:
	if state == null or not player_cards.has(seat):
		content.free()
		return
	var card: Control = player_cards[seat]["panel"]
	var bubble := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#fbf6ea")
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 4
	bubble.add_theme_stylebox_override("panel", sb)
	bubble.add_child(content)
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var old := ui_root.get_node_or_null("Bubble%d" % seat)
	if old:  # a player says one thing at a time
		ui_root.remove_child(old)
		old.queue_free()
	bubble.name = "Bubble%d" % seat
	ui_root.add_child(bubble)
	var r := card.get_global_rect()
	bubble.position = Vector2(r.position.x + 60, r.end.y + 8 if r.position.y < ui_root.size.y / 2 else r.position.y - 20 - bubble.get_combined_minimum_size().y)
	UIKit.pop_in(bubble)
	var tw := bubble.create_tween()
	tw.tween_interval(2.2)
	tw.tween_property(bubble, "modulate:a", 0.0, 0.4)
	tw.tween_callback(bubble.queue_free)


func _open_pause() -> void:
	if state == null or pause_panel:
		return
	chat_menu.visible = false
	paused = not online  # online games keep running on the server
	var v := _popup("Paused" if paused else "Menu")
	pause_panel = _popup_dim(v)
	if online:
		var n := UIKit.label("Online games keep going while this menu is open.", 17, UIKit.MUTED, 3)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(n)
	var resume := UIKit.pill_button("Resume", "green", "", Vector2(400, 84), 32)
	resume.pressed.connect(_close_pause)
	v.add_child(resume)
	var help := UIKit.pill_button("How to play", "blue", "", Vector2(400, 84), 28)
	help.pressed.connect(_open_help)
	v.add_child(help)
	var gr := HBoxContainer.new()
	gr.alignment = BoxContainer.ALIGNMENT_CENTER
	gr.add_theme_constant_override("separation", 8)
	v.add_child(gr)
	gr.add_child(UIKit.label("Graphics", 20))
	for opt in [["auto", "Auto"], ["low", "Low"], ["high", "High"]]:
		var b := UIKit.button(opt[1], "gold" if Profile.setting("graphics") == opt[0] else "wood", Vector2(96, 50), 19)
		b.pressed.connect(func() -> void:
			Profile.set_setting("graphics", opt[0])
			apply_graphics()
			_close_pause()
			_open_pause())
		gr.add_child(b)
	var leave := UIKit.pill_button("Leave game", "red", "", Vector2(400, 84), 28)
	leave.pressed.connect(func() -> void:
		var lt: Label = leave.find_child("Text", true, false)
		if lt.text == "Leave game":
			lt.text = "Tap again to leave" + ("\n(fee is lost)" if game_mode == "arena" else "")
			return
		_close_pause()
		_leave_online())
	v.add_child(leave)


## The rules and the throws, over the match menu.
func _open_help() -> void:
	var v := _popup("How to play")
	var dim := _popup_dim(v)
	(v.get_parent() as Control).custom_minimum_size.x = UIKit.fit(680)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size.y = 400 if UIKit.wide else 860
	v.add_child(sc)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	sc.add_child(list)
	HomeUI.add_rules(list)
	var ok := UIKit.pill_button("Back", "green", "", Vector2(280, 84), 30)
	ok.pressed.connect(dim.queue_free)
	v.add_child(ok)
	ok.grab_focus()
	pause_panel.tree_exiting.connect(func() -> void:
		if is_instance_valid(dim):
			dim.queue_free())


func _close_pause() -> void:
	if pause_panel:
		pause_panel.queue_free()
	pause_panel = null
	paused = false
