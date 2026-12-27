extends Node3D
## Table scene. Two modes:
## - local: 2-4 players take turns on one device; rules run here.
## - online: the server (autoload Net) runs the rules; this scene sends intent and plays
##   back the results it receives, so every player sees the same throws and moves.
## All visuals are built from primitives here; Blender models replace them later.

const SEAT_COLORS: Array[Color] = [Color("#3b7dd8"), Color("#2f9e4f"), Color("#d63c3c"), Color("#e8b52e")]
const SEAT_NAMES: Array[String] = ["Blue", "Green", "Red", "Yellow"]
const SEAT_DIRS: Array[Vector3] = [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0)]
const PAWN_RADIUS := 0.17
const BOARD_Y := 0.03
const PEOPLE_SCALE := 2.0   # characters, chairs and room are modelled at half size
const SEAT_DIST := 7.3      # seat root from the table centre (table top is 12.4 wide)
const PAD_DIST := 5.25      # cowrie pad: on the table strip between the board and the player
const PAD_SIDE := 1.7       # ...shifted to the player's right hand
const PAD_TOP := 0.11

enum View { THROW, BOARD }
const CHAT_LINES: Array[String] = ["Ashta!", "Chamma!", "Nice move!", "Oops!", "Hurry up!", "Good luck!", "Well played!", "Ha ha!"]

var state: GameState
var busy := false
var selected_roll := 0
var time_left := 0.0
var online := false
var my_seat := -1
var awaiting := false          # online: sent an action, waiting for the server's result
var seat_names: Array = SEAT_NAMES.duplicate()
var queue: Array = []          # [result, snapshot] pairs waiting to be animated
var processing := false
var action_seq := 0           # bumps on every result; stale delayed actions check it
var pending_op := ""           # online action to run once connected ("create" / "join")

var cam: Camera3D
var players_root: Node3D
var pawns_root: Node3D
var marks_root: Node3D
var pawn_nodes := {}  # Vector2i(seat, pawn) -> MeshInstance3D
var cowries: Array[Node3D] = []
var seat_badges := {}  # seat -> Label3D
var seat_parts := {}  # seat -> {body, arm_l, arm_r} and their rest positions
var poses := {}       # seat -> {kind, t0, dur}: the reaction each character is playing
var leans := {}       # seat -> current lean toward the table (smoothed)

# UI
var ui: CanvasLayer
var player_cards := {}  # seat -> {panel, lives, status}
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
var orbit_t := 0.0
var over_panel: PanelContainer
var over_list: Label
var bottom_bar: Control
var ui_root: Control
var chat_menu: GridContainer
var chat_last := -100.0
var paused := false
var pause_panel: Control
var top_bar: Control
var name_edit: LineEdit
var server_edit: LineEdit
var code_edit: LineEdit
var status_label: Label
var lobby_panel: PanelContainer
var lobby_code: Label
var lobby_list: Label
var add_bot_btn: Button
var start_btn: Button
var over_button: Button
var lan_list: VBoxContainer
var lan_ip_edit: LineEdit
var lobby_title: Label
var lobby_slots: HBoxContainer
var lobby_pot: Label
var lobby_spin := 0.0
var lobby_deadline := -1.0
var bot_seats: Array[int] = []  # local games: seats played by the computer
var seat_avatar := {}  # seat -> character / avatar index
var seat_level := {}   # seat -> level shown on the player card (online)
var seat_captures := {}  # seat -> pawns captured this game
var last_local := [4, 3]  # last offline game: players, computer players
var room_node: Node3D
var sun: DirectionalLight3D
var board_node: Node3D
var pad_nodes: Array[Node3D] = []
var lucky_active := false
var _fps_t := 0.0
var lamp: OmniLight3D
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
	_build_world()
	_build_board()
	_build_cowries()
	_build_ui()
	cam.global_transform = _view_transform(0, View.THROW)
	_show_menu()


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


func _build_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#1d1410")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#ffe8cc")
	e.ambient_light_energy = 0.35
	env.environment = e
	world_env = e
	add_child(env)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60, 30, 0)
	sun.light_energy = 0.75
	sun.light_color = Color("#fff1dc")
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 45.0
	add_child(sun)
	lamp = OmniLight3D.new()  # warm lamp over the table
	lamp.position = Vector3(0, 9, 0)
	lamp.omni_range = 20.0
	lamp.light_energy = 0.55
	lamp.light_color = Color("#ffc98a")
	add_child(lamp)
	apply_graphics()

	cam = Camera3D.new()
	cam.fov = 50.0
	add_child(cam)

	var room := _model("room.glb")
	room_node = room
	room.scale = Vector3.ONE * PEOPLE_SCALE
	add_child(room)
	add_child(_model("table.glb"))
	for s in 4:  # every seat has its own throwing pad, so the cowries never land on the board
		var pad := _model("pad.glb")
		pad.position = _pad_pos(s) - Vector3(0, PAD_TOP, 0)
		add_child(pad)
		pad_nodes.append(pad)

	players_root = Node3D.new()
	add_child(players_root)


## Right-hand direction of the player sitting at `seat` (they face the table centre).
func _seat_right(seat: int) -> Vector3:
	return (-SEAT_DIRS[seat]).cross(Vector3.UP)


## Centre of the felt surface of a seat's cowrie pad.
func _pad_pos(seat: int) -> Vector3:
	return SEAT_DIRS[seat] * PAD_DIST + _seat_right(seat) * PAD_SIDE + Vector3(0, PAD_TOP, 0)


func _cell_pos(c: Vector2i, y := BOARD_Y) -> Vector3:
	return Vector3(c.x - 3, y, c.y - 3)


func _build_board() -> void:
	var board := Node3D.new()
	add_child(board)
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
	marks_root = Node3D.new()
	add_child(marks_root)


## Bones the reactions move (game_engine rig from MPFB). Rotations are about model-space axes:
## X tips forward/back (negative = lean in), Z swings an arm out sideways.
const REACT_BONES: Array[String] = ["spine_01", "spine_02", "neck_01", "upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r"]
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


## Which character (avatar 0-3) sits at each seat: yours is your profile avatar, the others
## (online: their own avatars) or the remaining ones in order.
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
	for s: int in seats:
		if not seat_avatar.has(s):
			seat_avatar[s] = free.pop_front() if not free.is_empty() else s


func _build_players(seats: Array = []) -> void:
	if seats.is_empty():
		seats = state.seats
	for ch in players_root.get_children():
		ch.queue_free()
	seat_badges.clear()
	seat_parts.clear()
	poses.clear()
	leans.clear()
	for s: int in seats:
		var d := SEAT_DIRS[s]
		var root := Node3D.new()
		players_root.add_child(root)
		root.position = d * SEAT_DIST
		root.look_at(Vector3.ZERO, Vector3.UP)  # face the table centre
		var rig := Node3D.new()  # scaled holder, so the name tag keeps its size
		rig.scale = Vector3.ONE * PEOPLE_SCALE
		root.add_child(rig)
		rig.add_child(_model("chair.glb"))
		var person := _model("person_%d.glb" % seat_avatar.get(s, s))  # MakeHuman (MPFB) people, seated pose baked in
		rig.add_child(person)
		_tint(person, "Cloth", SEAT_COLORS[s])  # the top has a white texture; tint = player colour
		var skel: Skeleton3D = person.find_children("*", "Skeleton3D", true, false)[0]
		var parts := {"skel": skel}
		for bone in REACT_BONES:
			var i := skel.find_bone(bone)
			var parent := skel.get_bone_parent(i)
			parts[bone] = {
				"i": i,
				"rest": skel.get_bone_rest(i),
				# rotates model-space axes into this bone's parent space
				"to_local": skel.get_bone_global_rest(parent).basis.inverse() if parent >= 0 else Basis(),
			}
		seat_parts[s] = parts
		var name_tag := Label3D.new()
		name_tag.text = seat_names[s]
		name_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		name_tag.font_size = 64
		name_tag.outline_size = 12
		name_tag.modulate = SEAT_COLORS[s].lightened(0.3)
		name_tag.position = Vector3(0, 3.35 * PEOPLE_SCALE, 0)
		root.add_child(name_tag)
		seat_badges[s] = name_tag


func _build_pawns() -> void:
	for ch in pawns_root.get_children():
		ch.queue_free()
	pawn_nodes.clear()
	var sph := SphereMesh.new()
	sph.radius = PAWN_RADIUS
	sph.height = PAWN_RADIUS * 2.0
	for s in state.seats:
		var m := _pawn_material(SEAT_COLORS[s])
		for p in state.pawns[s].size():
			var mi := MeshInstance3D.new()
			mi.mesh = sph
			mi.material_override = m
			pawns_root.add_child(mi)
			pawn_nodes[Vector2i(s, p)] = mi


func _build_cowries() -> void:
	for i in GameRules.COWRIES:
		var root := _model("cowrie.glb")  # flat side with the slit = face up
		root.position = Vector3(-0.45 + i * 0.3, 0.1, 0.0)
		root.visible = false
		add_child(root)
		cowries.append(root)


## Positions of every pawn, spreading pawns that share a square.
func _pawn_targets() -> Dictionary:
	var by_cell := {}
	for s in state.seats:
		for p in state.pawns[s].size():
			if state.pawns[s][p] == GameState.REMOVED:
				continue
			var c := state.pawn_cell(s, p)
			if not by_cell.has(c):
				by_cell[c] = []
			by_cell[c].append(Vector2i(s, p))
	var out := {}
	for c: Vector2i in by_cell:
		var list: Array = by_cell[c]
		var k := int(ceil(sqrt(list.size())))
		var spacing := 0.84 / k
		var scale_f := minf(1.0, spacing / (PAWN_RADIUS * 2.1))
		for i in list.size():
			var off := Vector3((i % k - (k - 1) / 2.0) * spacing, 0, (i / k - (k - 1) / 2.0) * spacing)
			out[list[i]] = {"pos": _cell_pos(c, BOARD_Y + PAWN_RADIUS * scale_f) + off, "scale": scale_f}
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
	if tw:
		await tw.finished


# ---------------------------------------------------------------- camera

func _view_transform(seat: int, view: View) -> Transform3D:
	var d := SEAT_DIRS[seat]
	if view == View.THROW:
		# From across the table, looking at the thrower and their pad over the board.
		return Transform3D(Basis(), -d * 1.5 + Vector3(0, 16.5, 0)).looking_at(d * 5.6 + Vector3(0, 1.5, 0), Vector3.UP)
	# From the mover's side, high above the board.
	return Transform3D(Basis(), d * 6.0 + Vector3(0, 11.5, 0)).looking_at(d * 0.8, Vector3.UP)


func _focus(seat: int, view: View, dur := 0.5) -> void:
	var from := cam.global_transform
	var to := _view_transform(seat, view)
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_method(func(t: float) -> void: cam.global_transform = from.interpolate_with(to, t), 0.0, 1.0, dur)
	await tw.finished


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
	for i in bots:
		var s: int = seats[seats.size() - 1 - i]
		bot_seats.append(s)
		seat_names[s] = Net.BOT_NAMES[i]
	if bots > 0:
		var me := name_edit.text.strip_edges().left(Net.MAX_NAME)
		seat_names[0] = me if me != "" else "You"
	game_mode = "practice"
	last_local = [n, bots]
	seat_level.clear()
	for b in bot_seats:
		seat_level[b] = maxi(1, Profile.data["level"] + randi_range(-1, 2))
	_assign_avatars(seats, 0)
	_begin(GameState.new(seats))


func _on_online_start(snapshot: Dictionary, names: Array, seat: int, infos: Array = []) -> void:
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
	lobby_panel.visible = false
	if game_mode == "arena" and not Profile.pay_fee(game_arena):
		game_mode = "friends"  # cannot happen normally (checked before matching); play without stakes
	var snap_state := GameState.from_dict(snapshot)
	var known := {}
	seat_level.clear()
	for s2 in infos.size():
		if infos[s2] is Dictionary and not infos[s2].is_empty():
			seat_level[s2] = int(infos[s2].get("level", 1))
			if s2 != seat:
				known[s2] = int(infos[s2].get("avatar", 0))
	_assign_avatars(snap_state.seats, seat, known)
	_begin(snap_state)


func _begin(new_state: GameState) -> void:
	state = new_state
	seat_captures.clear()
	queue.clear()
	awaiting = false
	processing = false
	_build_players()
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
	busy = true
	await _focus(state.current, View.THROW, 1.0)
	await _show_banner("%s starts" % seat_names[state.current], SEAT_COLORS[state.current])
	busy = false
	if queue.is_empty():
		_after_action()
	else:
		_run_queue()  # results that arrived during the intro


## Starts a reaction on a seated character. dur < 0 holds it until the next game.
## Kinds: throw, pump (one fist up), cheer (both arms, bouncing), sad (slump), shrug, out.
func _react(seat: int, kind: String, dur: float) -> void:
	if not seat_parts.has(seat):
		return
	if poses.get(seat, {}).get("kind", "") == "out":
		return  # someone who is out stays slumped
	poses[seat] = {"kind": kind, "t0": _now(), "dur": dur}


## Poses every character each frame: breathing, leaning in on their turn, plus any reaction.
## Drives skeleton bones: the spine leans (the arms and head follow), the upper arms swing.
func _update_characters(delta: float) -> void:
	var t := _now()
	for s: int in seat_parts:
		var p: Dictionary = seat_parts[s]
		var skel: Skeleton3D = p["skel"]
		if not is_instance_valid(skel):
			continue
		var my_turn := state != null and state.current == s and state.phase != GameState.Phase.GAME_OVER
		leans[s] = lerpf(leans.get(s, 0.0), -0.09 if my_turn else 0.0, 1.0 - exp(-delta * 3.0))
		var rot: float = leans[s]
		var lift := 0.012 * sin(t * 2.1 + s * 1.7)  # breathing
		var ar := Vector3.ZERO
		var al := Vector3.ZERO
		var neck := 0.0
		var pose: Dictionary = poses.get(s, {})
		if not pose.is_empty():
			var dur: float = pose["dur"]
			var el := t - float(pose["t0"])
			var k := el / dur if dur > 0.0 else 0.0
			if dur > 0.0 and k >= 1.0:
				poses.erase(s)
			else:
				var env := sin(clampf(k, 0.0, 1.0) * PI)
				var hold := clampf(minf(k * 5.0, (1.0 - k) * 5.0), 0.0, 1.0) if dur > 0.0 else minf(1.0, el * 3.0)
				match pose["kind"]:
					"throw":
						ar.x = 1.2 * env
					"pump":
						al.x = (2.3 + 0.25 * sin(t * 15.0)) * hold
						lift += 0.06 * hold
					"cheer":
						ar.x = (2.4 + 0.2 * sin(t * 14.0)) * hold
						al.x = (2.4 + 0.2 * sin(t * 14.0 + 1.5)) * hold
						lift += 0.14 * absf(sin(t * 9.0)) * hold
					"sad", "out":
						rot -= 0.22 * hold
						lift -= 0.08 * hold
						neck = -0.35 * hold  # head hangs; hands stay on the table
					"shrug":
						ar.z = 0.5 * hold
						al.z = -0.5 * hold
						lift += 0.06 * hold
		_pose_bone(skel, p["spine_01"], rot * 0.5, 0.0, lift)
		_pose_bone(skel, p["spine_02"], rot * 0.5, 0.0, 0.0)
		_pose_bone(skel, p["neck_01"], neck, 0.0, 0.0)
		_pose_bone(skel, p["upperarm_r"], ar.x, ar.z, 0.0)
		_pose_bone(skel, p["upperarm_l"], al.x, al.z, 0.0)


## Sets a bone to its rest pose turned by `x` (tip forward/back) and `z` (swing sideways) around
## model-space axes, raised by `lift` model units.
func _pose_bone(skel: Skeleton3D, b: Dictionary, x: float, z: float, lift: float) -> void:
	var to_local: Basis = b["to_local"]
	var rest: Transform3D = b["rest"]
	var turn := Basis((to_local * Vector3.RIGHT).normalized(), x) * Basis((to_local * Vector3.BACK).normalized(), z)
	skel.set_bone_pose_rotation(b["i"], (turn * rest.basis).get_rotation_quaternion())
	skel.set_bone_pose_position(b["i"], rest.origin + to_local * Vector3(0, lift, 0))


func _process(delta: float) -> void:
	if home == null:
		return  # dedicated server: no visuals
	_update_characters(delta)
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
	if state == null and home.visible and not lucky_active:
		orbit_t += delta * 0.12  # slow sweep past your character, behind the menus
		var a := PI + sin(orbit_t) * 0.55
		cam.global_transform = Transform3D(Basis(), Vector3(sin(a) * 15.0, 9.0, cos(a) * 15.0)).looking_at(Vector3(0, 1.0, 2.5), Vector3.UP)
	if lobby_deadline >= 0.0 and lobby_panel.visible:
		lobby_title.text = "Finding players... starting in %d s" % ceili(maxf(0.0, lobby_deadline - _now()))
	if state == null or busy or state.phase == GameState.Phase.GAME_OVER:
		return
	if not online and (bot_seats.has(state.current) or paused):
		return  # the computer is thinking (see _after_action), or the game is paused
	time_left -= delta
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


## Only one possible move with one throw left: play it for the player.
func _auto_move(m: Dictionary) -> void:
	var expected := action_seq
	await get_tree().create_timer(0.35).timeout
	if state != null and action_seq == expected and not busy and not awaiting and state.phase == GameState.Phase.MOVE:
		_do_move(m["pawn"], m["roll_index"])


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
	for m: Dictionary in state.legal_moves():
		if BoardPath.cell(state.current, m["from"]) != c:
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
		"timeout":
			var ev: Array = res["events"]
			var action: Dictionary = res["action"]
			_react(res["seat"], "sad", 1.4)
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
		_react(res["seat"], "pump", 1.0)
	await _show_banner(text, col, 0.6 if res["bonus"] else 0.2)  # normal throws: quick pop-up
	await _play_events(res["events"])


func _play_move(res: Dictionary) -> void:
	var seat: int = res["seat"]
	var node: MeshInstance3D = pawn_nodes[Vector2i(seat, res["pawn"])]
	node.scale = Vector3.ONE
	for i in range(res["from"] + 1, res["to"] + 1):
		var target := _cell_pos(BoardPath.cell(seat, i), BOARD_Y + PAWN_RADIUS)
		var tw := create_tween()
		tw.tween_property(node, "position", target + Vector3(0, 0.3, 0), 0.05)
		tw.tween_property(node, "position", target, 0.05)
		await tw.finished
	for cap: Dictionary in res["captured"]:
		_react(cap["seat"], "sad", 1.6)
	if not res["captured"].is_empty():
		var tw2 := create_tween().set_parallel(true)
		for cap: Dictionary in res["captured"]:
			var cn: MeshInstance3D = pawn_nodes[Vector2i(cap["seat"], cap["pawn"])]
			var home := _cell_pos(BoardPath.cell(cap["seat"], 0), BOARD_Y + PAWN_RADIUS)
			tw2.tween_property(cn, "position", home, 0.4).set_trans(Tween.TRANS_QUAD)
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
				_react(s, "cheer", 1.4)
				await _show_banner("CUT!  Inside open.  Extra throw!", Color("#ff6a3d"))
			"home":
				_react(s, "pump", 1.0)
				await _show_banner("Pawn reached home! Extra throw!", Color("#7be08a"))
			"extra_throw":
				pass
			"bonus_throw":
				pass
			"no_move":
				_react(s, "shrug", 1.0)
				await _show_banner("No move for %s" % seat_names[s], Color("#cccccc"))
			"cancelled":
				_react(s, "sad", 1.4)
				await _show_banner("3 bonus throws in a row. Turn cancelled!", Color("#ff7b5c"))
			"finished":
				_react(s, "cheer", 2.6)
				var r: int = e["rank"]
				seat_badges[s].text = "%s  %s" % [seat_names[s], _ordinal(r)]
				await _show_banner("%s finishes %s!" % [seat_names[s], _ordinal(r)], Color("#ffd35c"))
			"out":
				_react(s, "out", -1.0)
				seat_badges[s].text = "%s  OUT" % seat_names[s]
				_layout_pawns(false)
				await _show_banner("%s is out (no lives left)" % seat_names[s], Color("#ff7b5c"))
			"life_lost":
				pass
			"turn":
				for c in cowries:
					c.visible = false
				await _focus(s, View.THROW)
			"game_over":
				_show_game_over()
		_rebuild_cards()


func _after_action() -> void:
	if state.phase == GameState.Phase.GAME_OVER:
		return
	selected_roll = 0
	time_left = GameRules.TURN_SECONDS
	timer_bar.max_value = GameRules.TURN_SECONDS
	timer_bar.value = time_left
	_rebuild_cards()
	_rebuild_chips()
	var mine := _my_turn()
	var who: String = seat_names[state.current]
	var you := online or not bot_seats.is_empty()
	if not mine and not online:
		_bot_act()
	if state.phase == GameState.Phase.MOVE:
		_focus(state.current, View.BOARD, 0.5)
		if mine:
			_show_marks()
			hint_label.text = "%s: tap a glowing pawn to move" % ("Your turn" if you else who)
			var lm := state.legal_moves()
			if lm.size() == 1 and state.rolls.size() == 1:
				_auto_move(lm[0])
		else:
			hint_label.text = "%s is choosing a move..." % who
		_set_throw_enabled(false)
	else:
		_clear_marks()
		if mine:
			hint_label.text = "%s: throw the cowries%s" % ["Your turn" if you else who, "" if OS.has_feature("mobile") else " (Space)"]
		else:
			hint_label.text = "Waiting for %s to throw..." % who
		_set_throw_enabled(mine)
		if cam.global_transform.origin.distance_to(_view_transform(state.current, View.THROW).origin) > 0.1:
			_focus(state.current, View.THROW, 0.6)


func _animate_cowries(seat: int, ups: int) -> void:
	var d := SEAT_DIRS[seat]
	var faces: Array[bool] = []
	for i in GameRules.COWRIES:
		faces.append(i < ups)
	faces.shuffle()
	_react(seat, "throw", 0.55)  # lift the hand, then swing it forward as the shells leave
	await get_tree().create_timer(0.12).timeout
	var tw := create_tween().set_parallel(true)
	var hand := d * (SEAT_DIST - 2.6) + _seat_right(seat) * 0.9 + Vector3(0, 1.4, 0)
	var pad := _pad_pos(seat)
	for i in cowries.size():
		var cw := cowries[i]
		cw.visible = true
		var start := hand + Vector3(randf_range(-0.15, 0.15), 0, randf_range(-0.15, 0.15))
		# Land on this player's own pad, spread out so the shells don't overlap.
		var ang := TAU * (i + randf_range(-0.2, 0.2)) / cowries.size()
		var land := pad + Vector3(cos(ang), 0, sin(ang)) * randf_range(0.25, 0.5) + Vector3(0, 0.085 if faces[i] else 0.04, 0)
		var end_rot := Vector3(0.0 if faces[i] else PI, randf() * TAU, 0)
		var start_rot := end_rot + Vector3(TAU * 3, TAU, TAU * 2)
		cw.position = start
		cw.rotation = start_rot
		var dur := randf_range(0.55, 0.68)
		tw.tween_method(func(t: float) -> void:
			var p := start.lerp(land, t)
			p.y += sin(t * PI) * 1.2 * (1.0 - t * 0.4)
			cw.position = p
			cw.rotation = start_rot.lerp(end_rot, 1.0 - pow(1.0 - t, 3.0)),
			0.0, 1.0, dur)
	await tw.finished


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
		ring.position = _cell_pos(BoardPath.cell(state.current, m["from"]), BOARD_Y + 0.02)
		marks_root.add_child(ring)
		var pulse := ring.create_tween().set_loops()
		pulse.tween_property(ring, "scale", Vector3.ONE * 1.12, 0.45)
		pulse.tween_property(ring, "scale", Vector3.ONE, 0.45)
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

const THROW_SIZE := 128.0


## Round brass throw button (rendered in Blender) with a carved label under it.
func _build_throw_button() -> Control:
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", -14)
	var tex: Texture2D = load("res://art/ui/throw_button.png")
	throw_button = TextureButton.new()
	throw_button.texture_normal = tex
	throw_button.ignore_texture_size = true
	throw_button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	throw_button.custom_minimum_size = Vector2(THROW_SIZE, THROW_SIZE)
	throw_button.pivot_offset = Vector2(THROW_SIZE, THROW_SIZE) / 2
	throw_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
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
	var label := Label.new()
	label.text = "THROW"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", Color("#ffe3a3"))
	label.add_theme_constant_override("outline_size", 8)
	label.add_theme_color_override("font_outline_color", Color("#3b2214"))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(label)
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

	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_top = 12
	top.offset_left = 12
	top.offset_right = -12
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", 12)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	top_bar = top

	var bottom := VBoxContainer.new()
	bottom.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.offset_bottom = -16
	bottom.alignment = BoxContainer.ALIGNMENT_END
	bottom.add_theme_constant_override("separation", 8)
	var hud := Control.new()  # bottom HUD: centre bar + throw button in the corner
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud)
	hud.add_child(bottom)
	bottom_bar = hud
	var throw_box := _build_throw_button()
	throw_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	throw_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	throw_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	throw_box.offset_right = -28
	throw_box.offset_bottom = -18
	hud.add_child(throw_box)

	hint_label = UIKit.label("", 21, UIKit.CREAM, 4)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var hsb := UIKit.dark_box(0.72, 18)
	hsb.content_margin_left = 18
	hsb.content_margin_right = 18
	hint_label.add_theme_stylebox_override("normal", hsb)
	hint_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bottom.add_child(hint_label)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	bottom.add_child(row)
	chips_box = HBoxContainer.new()
	chips_box.add_theme_constant_override("separation", 6)
	row.add_child(chips_box)

	timer_bar = ProgressBar.new()  # kept for its value; the HUD shows the ring on the player card

	# Bottom-left: quick chat and pause
	var tools := HBoxContainer.new()
	tools.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	tools.grow_vertical = Control.GROW_DIRECTION_BEGIN
	tools.offset_left = 24
	tools.offset_bottom = -22
	tools.add_theme_constant_override("separation", 10)
	hud.add_child(tools)
	var chat_btn := UIKit.button("", "wood", Vector2(70, 70), 20, "chat")
	chat_btn.add_theme_constant_override("icon_max_width", 50)
	chat_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chat_btn.tooltip_text = "Quick chat"
	chat_btn.pressed.connect(_toggle_chat)
	tools.add_child(chat_btn)
	var pause_btn := UIKit.button("", "wood", Vector2(70, 70), 20, "pause")
	pause_btn.add_theme_constant_override("icon_max_width", 40)
	pause_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_btn.tooltip_text = "Pause"
	pause_btn.pressed.connect(_open_pause)
	tools.add_child(pause_btn)
	chat_menu = GridContainer.new()
	chat_menu.columns = 2
	chat_menu.add_theme_constant_override("h_separation", 8)
	chat_menu.add_theme_constant_override("v_separation", 8)
	chat_menu.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	chat_menu.grow_vertical = Control.GROW_DIRECTION_BEGIN
	chat_menu.offset_left = 24
	chat_menu.offset_bottom = -104
	chat_menu.visible = false
	hud.add_child(chat_menu)
	for i in CHAT_LINES.size():
		var cb := UIKit.button(CHAT_LINES[i], "wood", Vector2(170, 52), 20)
		cb.pressed.connect(_send_chat.bind(i))
		chat_menu.add_child(cb)

	banner = Label.new()
	banner.set_anchors_preset(Control.PRESET_CENTER)
	banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	banner.grow_vertical = Control.GROW_DIRECTION_BOTH
	banner.offset_top = -160
	banner.offset_bottom = -80
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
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
	server_edit = home.server_edit
	status_label = home.status_label
	lan_list = home.lan_list
	lan_ip_edit = home.lan_ip_edit

	# Matchmaking / room lobby: four seats filling up, the code or arena pot, buttons.
	lobby_panel = UIKit.panel("wood", Vector4(34, 24, 34, 30))
	lobby_panel.theme = UIKit.theme()
	lobby_panel.set_anchors_preset(Control.PRESET_CENTER)
	lobby_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	lobby_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	lobby_panel.custom_minimum_size.x = 820
	lobby_panel.visible = false
	root.add_child(lobby_panel)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 12)
	lobby_panel.add_child(lv)
	lobby_title = UIKit.label("", 22, UIKit.MUTED, 4)
	lobby_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_child(lobby_title)
	lobby_code = UIKit.title("", 54)
	lv.add_child(lobby_code)
	lobby_slots = HBoxContainer.new()
	lobby_slots.alignment = BoxContainer.ALIGNMENT_CENTER
	lobby_slots.add_theme_constant_override("separation", 14)
	lv.add_child(lobby_slots)
	lobby_pot = UIKit.label("", 22, UIKit.GOLD, 5)
	lobby_pot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_child(lobby_pot)
	lobby_list = UIKit.label("", 18, UIKit.MUTED, 3)  # plain list + notes (also read by tests)
	lobby_list.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lobby_list.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lv.add_child(lobby_list)
	var lb := HBoxContainer.new()
	lb.alignment = BoxContainer.ALIGNMENT_CENTER
	lb.add_theme_constant_override("separation", 12)
	lv.add_child(lb)
	add_bot_btn = UIKit.button("Add computer", "blue", Vector2(220, 62), 22, "profile")
	add_bot_btn.pressed.connect(func() -> void: Net.add_bot())
	lb.add_child(add_bot_btn)
	start_btn = UIKit.button("Start game", "green", Vector2(220, 62), 24)
	start_btn.pressed.connect(func() -> void: Net.start_game())
	lb.add_child(start_btn)
	var leave := UIKit.button("Leave", "red", Vector2(150, 62), 22)
	leave.pressed.connect(_leave_online)
	lb.add_child(leave)

	# Results (filled in by _show_game_over)
	over_panel = UIKit.panel("wood", Vector4(34, 22, 34, 28))
	over_panel.set_anchors_preset(Control.PRESET_CENTER)
	over_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	over_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	over_panel.custom_minimum_size.x = 860
	over_panel.visible = false
	root.add_child(over_panel)
	over_list = Label.new()  # plain ranking text (tests and logs)
	over_button = UIKit.button("Home", "wood", Vector2(220, 66), 24, "home")
	over_button.pressed.connect(_leave_online)


func _show_menu() -> void:
	state = null
	Net.stop_lan_search()
	for c in cowries:
		c.visible = false
	_assign_avatars([0], 0)
	seat_names[0] = Profile.display_name()
	_build_players([0])  # your character waits at the table behind the menus
	for b: Label3D in seat_badges.values():
		b.visible = false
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
	lobby_panel.visible = false
	over_panel.visible = false
	top_bar.visible = false
	bottom_bar.visible = false


# ---------------------------------------------------------------- online

## Internet modes: connect to the game server, then run the chosen action.
func _online_go(op: String) -> void:
	if op != "quick":
		game_mode = "friends"
	if op == "join" and code_edit.text.strip_edges().length() != 4:
		status_label.text = "Enter the 4-letter room code"
		return
	_connect_then(op, server_edit.text.strip_edges())


func _connect_then(op: String, url: String) -> void:
	if Net.hosting:
		Net.leave()
	pending_op = op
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
			Net.quick_match(player_name, game_arena if game_mode == "arena" else 0)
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


## Joins a Wi-Fi host. With no code (typed IP), the host's open room is looked up first.
func _join_lan(ip: String, code: String) -> void:
	game_mode = "friends"
	if ip.is_empty():
		status_label.text = "Pick a game from the list, or type the host's IP"
		return
	if code.is_empty():
		for g: Dictionary in Net.lan_games.values():
			if g["ip"] == ip:
				code = g["code"]
	if code.is_empty():
		status_label.text = "No game found at %s yet. Is the host on the same Wi-Fi?" % ip
		return
	_connect_then("lan:" + code, "ws://%s:%d" % [ip, Net.DEFAULT_PORT])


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


func _local_ips() -> Array[String]:
	var out: Array[String] = []
	for a in IP.get_local_addresses():
		if a.begins_with("192.168.") or a.begins_with("10.") or (a.begins_with("172.") and int(a.get_slice(".", 1)) in range(16, 32)):
			out.append(a)
	return out


func _on_net_lost(reason: String) -> void:
	pending_op = ""
	var was_playing := state != null and online
	var in_lobby := lobby_panel.visible
	_show_menu()
	status_label.text = reason
	var kind := "lost"
	if reason.begins_with("Could not host"):
		kind = "error"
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
	if not lobby_panel.visible:
		lobby_panel.visible = true
		UIKit.pop_in(lobby_panel)
	lobby_code.text = info["code"]
	lobby_deadline = -1.0
	lobby_pot.text = ""
	if info["public"]:
		lobby_deadline = _now() + float(info["starts_in"])
		lobby_title.text = "Finding players..."
		var ar: int = clampi(int(info.get("arena", 0)), 0, Profile.ARENAS.size() - 1)
		lobby_code.text = Profile.ARENAS[ar]["name"]
		lobby_pot.text = "Entry %s  ·  1st prize %s  ·  Pot %s" % [UIKit.format_coins(Profile.ARENAS[ar]["fee"]),
			UIKit.format_coins(Profile.prize(ar, 1)), UIKit.format_coins(Profile.ARENAS[ar]["fee"] * 4)]
	elif info["lan"]:
		var ips := _local_ips()
		lobby_title.text = "Wi-Fi game. Friends open \"Same Wi-Fi\" to see it."
		lobby_code.text = ips[0] if not ips.is_empty() else info["code"]
	else:
		lobby_title.text = "Room code: share it with your friends"
	var lines: Array[String] = []
	for ch in lobby_slots.get_children():
		ch.queue_free()
	var players: Array = info["players"]
	for i in 4:
		lobby_slots.add_child(_lobby_slot(players[i] if i < players.size() else {}))
	for p: Dictionary in players:
		lines.append("%s%s" % [p["name"], " (host)" if p["host"] else ""])
	lobby_list.text = "  ·  ".join(lines)
	var host: bool = info["you_host"]
	add_bot_btn.visible = host
	add_bot_btn.disabled = players.size() >= 4
	start_btn.visible = host
	start_btn.disabled = players.size() < 2
	if info["public"]:
		lobby_list.text += "\nComputer players fill empty seats when the timer ends."
	elif not host:
		lobby_list.text += "\nWaiting for the host to start..."


## One seat in the lobby: avatar, name and level, or an empty "searching" seat.
func _lobby_slot(p: Dictionary) -> Control:
	var box := PanelContainer.new()
	var sb := UIKit.dark_box(0.85, 18, UIKit.FRAME if not p.is_empty() else UIKit.EDGE)
	sb.set_content_margin_all(12)
	box.add_theme_stylebox_override("panel", sb)
	box.custom_minimum_size = Vector2(170, 196)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 4)
	box.add_child(v)
	if p.is_empty():
		var q := UIKit.icon("profile", 96)
		q.modulate = Color(0.3, 0.25, 0.2, 0.8)
		q.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		q.pivot_offset = Vector2(48, 48)
		q.name = "Searching"
		v.add_child(q)
		var l := UIKit.label("Searching...", 19, UIKit.MUTED, 3)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
		var tw := q.create_tween().set_loops()
		tw.tween_property(q, "modulate:a", 0.3, 0.6)
		tw.tween_property(q, "modulate:a", 0.9, 0.6)
		return box
	var av := UIKit.avatar(int(p.get("avatar", 0)), 100)
	av.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(av)
	var badge := UIKit.level_badge(int(p.get("level", 1)), 40)
	badge.position = Vector2(66, 62)
	av.add_child(badge)
	var n := UIKit.label(p["name"], 20)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.clip_text = true
	n.custom_minimum_size.x = 150
	v.add_child(n)
	var tag := UIKit.label("Host" if p.get("host", false) else ("Computer" if p.get("bot", false) else "Ready"), 16,
		UIKit.GOLD if p.get("host", false) else UIKit.GOOD, 3)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(tag)
	UIKit.pop_in(box)
	return box


func _on_server_message(text: String) -> void:
	awaiting = false  # a rejected action: let the player try again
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
	bottom_bar.visible = false
	top_bar.visible = false
	chat_menu.visible = false
	_close_pause()
	for ch in over_panel.get_children():
		if ch != over_list and ch != over_button:
			ch.queue_free()
	if over_button.get_parent():
		over_button.get_parent().remove_child(over_button)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	over_panel.add_child(v)
	var won := state.seats.has(me) and state.rank[me] == 1
	v.add_child(_ribbon("You won!" if won else "Results", 400, 36))
	# Podium: 2nd, 1st, 3rd (1st raised), then everyone else
	var pod := HBoxContainer.new()
	pod.alignment = BoxContainer.ALIGNMENT_CENTER
	pod.add_theme_constant_override("separation", 18)
	v.add_child(pod)
	var by_rank := {}
	for s: int in state.seats:
		by_rank[state.rank[s]] = s
	for r in [2, 1, 3, 4]:
		if by_rank.has(r):
			pod.add_child(_podium_place(by_rank[r], r, me))
	for s: int in state.seats:
		if state.rank[s] == 0:
			pod.add_child(_podium_place(s, 0, me))
	if not earned.is_empty():
		v.add_child(_earnings_row(earned))
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 14)
	v.add_child(btns)
	if game_mode != "friends":
		var again := UIKit.button("Play again", "green", Vector2(260, 66), 26)
		again.pressed.connect(_play_again)
		btns.add_child(again)
	btns.add_child(over_button)
	over_panel.visible = true
	UIKit.pop_in(over_panel, 0.3)
	if not earned.is_empty() and not earned["levels"].is_empty():
		await get_tree().create_timer(1.6).timeout
		_level_up_popup(earned)


func _play_again() -> void:
	var mode := game_mode
	var arena := game_arena
	_leave_online()
	if mode == "arena":
		home._set_arena(arena, 0)
		home._on_play()
	elif mode == "practice":
		_start_game(last_local[0], last_local[1])


func _podium_place(s: int, r: int, me: int) -> Control:
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_END
	col.add_theme_constant_override("separation", 2)
	var big := r == 1
	if r >= 1 and r <= 3:
		var medal := UIKit.icon(["medal_gold", "medal_silver", "medal_bronze"][r - 1], 54 if big else 44)
		medal.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		col.add_child(medal)
	var av := UIKit.avatar(seat_avatar.get(s, s), 118 if big else 92, SEAT_COLORS[s].darkened(0.45))
	av.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(av)
	var n := UIKit.label(seat_names[s] + (" (you)" if s == me and seat_names[s] != "You" and (online or not bot_seats.is_empty()) else ""), 20, SEAT_COLORS[s].lightened(0.35))
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(n)
	var step := PanelContainer.new()  # the podium block
	var sb := StyleBoxFlat.new()
	sb.bg_color = UIKit.RUBY if r == 1 else Color(0.06, 0.07, 0.22, 0.95)
	sb.border_color = UIKit.GOLD if r == 1 else Color("#8a6a3a")
	sb.set_border_width_all(2)
	sb.corner_radius_top_left = 10
	sb.corner_radius_top_right = 10
	sb.set_content_margin_all(6)
	step.add_theme_stylebox_override("panel", sb)
	step.custom_minimum_size = Vector2(170, [0, 70, 46, 30, 22][clampi(r, 0, 4)] + 10)
	var sv := VBoxContainer.new()
	sv.alignment = BoxContainer.ALIGNMENT_CENTER
	step.add_child(sv)
	var rl := UIKit.label(_ordinal(r) if r > 0 else "Out", 26 if big else 22, UIKit.GOLD if r == 1 else UIKit.CREAM, 5)
	rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sv.add_child(rl)
	if game_mode == "arena" and r >= 1 and r <= 3:
		var pr := UIKit.label("+%s" % UIKit.format_coins(Profile.prize(game_arena, r)), 18, UIKit.GOLD, 4)
		pr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sv.add_child(pr)
	col.add_child(step)
	return col


## Your coins and XP from this game, with the XP bar filling up.
func _earnings_row(e: Dictionary) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.dark_box(0.85, 16, UIKit.FRAME))
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 14)
	p.add_child(h)
	var coin_icon := UIKit.icon("coin", 44)
	h.add_child(coin_icon)
	var coins := UIKit.label("+0", 30, UIKit.GOLD, 6)
	coins.custom_minimum_size.x = 120
	h.add_child(coins)
	coin_icon.visible = game_mode == "arena"
	coins.visible = game_mode == "arena"
	var tw := coins.create_tween()
	tw.tween_method(func(x: float) -> void: coins.text = "+" + UIKit.format_coins(roundi(x)), 0.0, float(e["coins"]), 1.0)
	h.add_child(UIKit.level_badge(e["level_before"], 44))
	var xb := UIKit.bar("bar_xp", 280, 22)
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
		h.add_child(UIKit.label("(practice: half XP)", 16, UIKit.MUTED, 3))
	return p


func _level_up_popup(e: Dictionary) -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.add_child(dim)
	var p := UIKit.panel("felt", Vector4(40, 26, 40, 30))
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.custom_minimum_size.x = 520
	dim.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	v.add_child(_ribbon("LEVEL UP!", 400, 38))
	var badge := UIKit.level_badge(e["levels"].back(), 120)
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
	var ok := UIKit.button("Great!", "gold", Vector2(220, 64), 26)
	ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ok.pressed.connect(dim.queue_free)
	v.add_child(ok)
	UIKit.pop_in(p, 0.35)
	var spin := badge.create_tween().set_loops(3)
	badge.pivot_offset = Vector2(60, 60)
	spin.tween_property(badge, "scale", Vector2.ONE * 1.15, 0.25)
	spin.tween_property(badge, "scale", Vector2.ONE, 0.25)


func _rebuild_cards() -> void:
	for ch in top_bar.get_children():
		ch.queue_free()
	player_cards.clear()
	if state == null:
		return
	for s: int in state.seats:
		var card := _player_card(s)
		top_bar.add_child(card)


## HUD card: avatar with the turn timer ring and level star, name, lives (hearts), pawns home
## and whether the inner rings are open (captured at least once).
func _player_card(s: int) -> Control:
	var turn := s == state.current and state.phase != GameState.Phase.GAME_OVER
	var pc := PanelContainer.new()
	var sb := UIKit.dark_box(0.86, 20, SEAT_COLORS[s].lightened(0.25) if turn else UIKit.EDGE)
	if turn:
		sb.set_border_width_all(3)
		sb.shadow_color = Color(SEAT_COLORS[s], 0.55)
		sb.shadow_size = 10
	sb.content_margin_left = 8
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	pc.add_theme_stylebox_override("panel", sb)
	pc.custom_minimum_size.x = 268
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	pc.add_child(h)
	var av := UIKit.avatar(seat_avatar.get(s, s), 64, SEAT_COLORS[s].darkened(0.45))
	av.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(av)
	var ring := TextureProgressBar.new()  # countdown around the avatar of the player to move
	ring.texture_progress = UIKit.tex("avatar_ring")
	ring.fill_mode = TextureProgressBar.FILL_CLOCKWISE
	ring.nine_patch_stretch = true
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring.offset_left = -4
	ring.offset_top = -4
	ring.offset_right = 4
	ring.offset_bottom = 4
	ring.max_value = GameRules.TURN_SECONDS
	ring.value = time_left if turn else 0.0
	ring.visible = turn
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	av.add_child(ring)
	var badge := UIKit.level_badge(_seat_level(s), 28)
	badge.position = Vector2(42, 40)
	av.add_child(badge)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var n := UIKit.label(seat_names[s] + (" (you)" if online and s == my_seat else ""), 19, SEAT_COLORS[s].lightened(0.35))
	n.clip_text = true
	n.custom_minimum_size.x = 170
	v.add_child(n)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	v.add_child(row)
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
		sp.custom_minimum_size.x = 8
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
	player_cards[s] = {"panel": pc, "ring": ring}
	return pc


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
	for i in state.rolls.size():
		var sel := i == selected_roll
		var b := UIKit.button(str(state.rolls[i]), "green" if sel else "gold", Vector2(64, 64), 32)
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
	_connect_then("quick", server_edit.text.strip_edges())


## Lucky Throw: once a day, throw the cowries at your own pad for coins.
func start_lucky_throw() -> void:
	if lucky_active:
		return
	lucky_active = true
	home.visible = false
	await _focus(0, View.THROW, 0.8)
	bottom_bar.visible = true
	timer_bar.visible = false
	chips_box.visible = false
	hint_label.text = "Your Lucky Throw! Ashta (all down) wins 500 coins"
	_set_throw_enabled(true)


func _lucky_go() -> void:
	_set_throw_enabled(false)
	var ups := 0
	for i in GameRules.COWRIES:
		if randf() < 0.5:
			ups += 1
	var value := 8 if ups == 0 else ups
	await _animate_cowries(0, ups)
	var got: int = Profile.claim_lucky(value, Profile.now())
	_react(0, "cheer" if value >= 4 else "pump", 1.6)
	var what: String = {8: "ASHTA!", 4: "CHAMMA!"}.get(value, "%d up" % value)
	await _show_banner("%s  +%d coins" % [what, got], Color("#ffd35c"), 1.4)
	bottom_bar.visible = false
	timer_bar.visible = true
	chips_box.visible = true
	lucky_active = false
	_show_menu()
	if got > 0:
		home.coin_burst(home._lucky_tile["button"], got)


func _ribbon(text: String, width: float, size: int) -> Control:
	var r := UIKit.ribbon(text, width, size)
	r.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return r


func _on_dialog_closed() -> void:
	if state == null:
		Net.stop_lan_search()


## Colours / materials of collection items. ui = tint for the shop preview.
func item_look(id: String) -> Dictionary:
	return {
		"pawn_classic": {"ui": Color("#3b7dd8")},
		"pawn_glass": {"ui": Color(0.7, 0.9, 1.0, 0.8)},
		"pawn_brass": {"ui": Color("#e7b75a")},
		"pawn_marble": {"ui": Color("#e9e4dc")},
		"cowrie_ivory": {"ui": Color.WHITE, "tint": Color.WHITE},
		"cowrie_golden": {"ui": Color("#ffcf6a"), "tint": Color(1.0, 0.78, 0.38), "metal": 0.7},
		"cowrie_rose": {"ui": Color("#ffb3bd"), "tint": Color(1.0, 0.7, 0.74)},
		"cowrie_onyx": {"ui": Color("#4a4a52"), "tint": Color(0.28, 0.28, 0.31)},
		"cloth_cream": {"ui": Color.WHITE, "tint": Color.WHITE},
		"cloth_indigo": {"ui": Color("#8ea6ff"), "tint": Color(0.62, 0.7, 1.0)},
		"cloth_saffron": {"ui": Color("#ffc77a"), "tint": Color(1.0, 0.82, 0.55)},
		"cloth_emerald": {"ui": Color("#8fe3a6"), "tint": Color(0.68, 0.95, 0.74)},
	}.get(id, {"ui": Color.WHITE})


## Material for one player's pawns in the equipped style.
func _pawn_material(color: Color) -> StandardMaterial3D:
	var m := _mat(color, 0.35)
	match Profile.equipped("pawn"):
		"pawn_glass":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color = Color(color.r, color.g, color.b, 0.72)
			m.roughness = 0.05
		"pawn_brass":
			m.albedo_color = color.lerp(Color("#d9a441"), 0.2)
			m.metallic = 0.65
			m.roughness = 0.22
		"pawn_marble":
			m.albedo_color = color.lightened(0.3)
			m.roughness = 0.12
			m.clearcoat_enabled = true
	return m


## Equipped cowries and board cloth; in arena games, the arena's felt colour on pads and rug.
func apply_cosmetics() -> void:
	var cl: Dictionary = item_look(Profile.equipped("cowrie"))
	for c in cowries:
		for mi: MeshInstance3D in c.find_children("*", "MeshInstance3D", true, false):
			var base := mi.mesh.surface_get_material(0) as BaseMaterial3D
			var m := base.duplicate() as BaseMaterial3D
			m.albedo_color = cl.get("tint", Color.WHITE)
			m.metallic = cl.get("metal", 0.0)
			mi.set_surface_override_material(0, m)
	var bl: Dictionary = item_look(Profile.equipped("cloth"))
	_tint(board_node, "BoardCloth", bl.get("tint", Color.WHITE))
	var arena_on := state != null and game_mode == "arena"
	for p in pad_nodes:
		_untint(p, "Felt")
	_untint(room_node, "Rug")
	if arena_on:  # arena colours on the pads and the rug
		var felt := Color(Profile.ARENAS[game_arena]["felt"])
		for p in pad_nodes:
			_tint(p, "Felt", felt)
		_tint(room_node, "Rug", felt.darkened(0.1))


func _untint(node: Node, mat_name: String) -> void:
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m and m.resource_name == mat_name:
				mi.set_surface_override_material(i, null)


## Graphics setting: auto = low on phones, high elsewhere.
## Low (and Auto on phones) is fill-rate bound. Measured on an Adreno 613 (vivo V2355), 4 players:
## shadows ~12 FPS; no shadows + 75% res 24 FPS; the lamp off adds +10 (it is an extra light pass
## over the whole table); lamp off + 60% res = 44 FPS. Brighter sun / ambient stand in for the lamp.
func apply_graphics() -> void:
	var g: String = Profile.setting("graphics")
	var low := g == "low" or (g == "auto" and OS.has_feature("mobile"))
	sun.shadow_enabled = not low
	lamp.visible = not low
	sun.light_energy = 0.95 if low else 0.75
	sun.light_color = Color("#ffe6c4") if low else Color("#fff1dc")
	world_env.ambient_light_energy = 0.5 if low else 0.35
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED if low else Viewport.MSAA_2X
	get_viewport().scaling_3d_scale = 0.6 if low else 1.0


# ---------------------------------------------------------------- quick chat and pause

func _toggle_chat() -> void:
	chat_menu.visible = not chat_menu.visible and state != null
	if chat_menu.visible:
		UIKit.pop_in(chat_menu)


func _send_chat(i: int) -> void:
	chat_menu.visible = false
	if _now() - chat_last < Net.CHAT_GAP:
		return
	chat_last = _now()
	if online:
		Net.send_chat(i)  # the server echoes it to everyone, including us
	else:
		_show_chat(0 if not bot_seats.is_empty() else state.current, i)


## Speech bubble under a player's card for a moment.
func _show_chat(seat: int, i: int) -> void:
	if state == null or not player_cards.has(seat) or i < 0 or i >= CHAT_LINES.size():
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
	var l := UIKit.label(CHAT_LINES[i], 22, UIKit.DARK, 0)
	bubble.add_child(l)
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(bubble)
	var r := card.get_global_rect()
	bubble.position = Vector2(r.position.x + 20, r.end.y + 8)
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
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.add_child(dim)
	pause_panel = dim
	var p := UIKit.panel("wood", Vector4(34, 24, 34, 30))
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.custom_minimum_size.x = 460
	dim.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	v.add_child(_ribbon("Paused" if paused else "Menu", 320, 32))
	if online:
		var n := UIKit.label("Online games keep going while this menu is open.", 17, UIKit.MUTED, 3)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(n)
	var resume := UIKit.button("Resume", "green", Vector2(0, 66), 26)
	resume.pressed.connect(_close_pause)
	v.add_child(resume)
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
	var leave := UIKit.button("Leave game", "red", Vector2(0, 62), 24)
	leave.pressed.connect(func() -> void:
		if leave.text == "Leave game":
			leave.text = "Tap again to leave" + (" (fee is lost)" if game_mode == "arena" else "")
			return
		_close_pause()
		_leave_online())
	v.add_child(leave)
	UIKit.pop_in(p)


func _close_pause() -> void:
	if pause_panel:
		pause_panel.queue_free()
	pause_panel = null
	paused = false
