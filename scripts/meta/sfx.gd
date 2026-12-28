extends Node
## Autoload "Sfx": sound effects and music. Files in res://audio are made by art/source/build_audio.py.
## The Sound and Music settings mute their buses.

const DIR := "res://audio/"

var _players := {}  # effect name -> its player
var _music: AudioStreamPlayer
var _song := ""
var _fade: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	apply()
	get_tree().node_added.connect(func(n: Node) -> void:  # every button taps
		if n is BaseButton and not n.pressed.is_connected(_tap):
			n.pressed.connect(_tap))


func _tap() -> void:
	play("tap")


func apply() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"SFX"), not Profile.setting("sound"))
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Music"), not Profile.setting("music"))


func play(sound: String, pitch := 1.0) -> void:
	if not _players.has(sound):
		var p := AudioStreamPlayer.new()
		p.stream = load(DIR + sound + ".ogg")
		p.bus = &"SFX"
		p.max_polyphony = 4
		add_child(p)
		_players[sound] = p
	_players[sound].pitch_scale = pitch
	_players[sound].play()


## Fades to another looping song ("menu" or "match"); nothing happens if it is already playing.
func music(song: String) -> void:
	if song == _song:
		return
	_song = song
	if _fade:
		_fade.custom_step(10.0)  # finish the last change first
	var old := _music
	var stream: AudioStreamOggVorbis = load(DIR + "music_%s.ogg" % song)
	stream.loop = true
	_music = AudioStreamPlayer.new()
	_music.stream = stream
	_music.bus = &"Music"
	_music.volume_linear = 0.0
	add_child(_music)
	_music.play()
	_fade = create_tween().set_parallel(true)
	_fade.tween_property(_music, "volume_linear", 1.0, 1.2)
	if old:
		_fade.tween_property(old, "volume_linear", 0.0, 1.2)
		_fade.chain().tween_callback(old.queue_free)
