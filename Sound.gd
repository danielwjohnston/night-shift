extends Node
## Plays the sound effects and the music loop.

const EFFECTS := {
	"step": preload("res://sounds/step.wav"),
	"climb": preload("res://sounds/climb.wav"),
	"lift": preload("res://sounds/lift.wav"),
	"drop": preload("res://sounds/drop.wav"),
	"blocked": preload("res://sounds/blocked.wav"),
	"undo": preload("res://sounds/undo.wav"),
	"menu": preload("res://sounds/menu.wav"),
	"switch": preload("res://sounds/switch.wav"),
	"spring": preload("res://sounds/spring.wav"),
	"portal": preload("res://sounds/portal.wav"),
	"crack": preload("res://sounds/crack.wav"),
	"burn": preload("res://sounds/burn.wav"),
	"win": preload("res://sounds/win.wav"),
}
const MUSIC: AudioStreamWAV = preload("res://sounds/music.wav")

var quiet := false # no effects, only music
var players := {}
var music := AudioStreamPlayer.new()


func _ready() -> void:
	for effect: String in EFFECTS:
		var player := AudioStreamPlayer.new()
		player.stream = EFFECTS[effect]
		player.max_polyphony = 3
		add_child(player)
		players[effect] = player
	var loop: AudioStreamWAV = MUSIC.duplicate()
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = roundi(loop.get_length() * loop.mix_rate)
	music.stream = loop
	add_child(music)


func play(effect: String) -> void:
	if not quiet:
		players[effect].play()


func set_volumes(sound_percent: int, music_percent: int) -> void:
	for player: AudioStreamPlayer in players.values():
		player.volume_linear = sound_percent / 100.0
	music.volume_linear = music_percent / 100.0
	if music_percent == 0:
		music.stop()
	elif not music.playing:
		music.play()