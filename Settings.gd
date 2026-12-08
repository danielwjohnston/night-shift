extends RefCounted
## Choices from the settings menu, kept between games.

const PATH := "user://settings.cfg"
const FPS_LIMITS: Array[int] = [0, 30, 60, 120, 144, 240] # 0 is no limit

var fullscreen := false
var vsync := true
var fps_limit := 0
var show_fps := true
var graphics := 2 # low, medium, high
var crt := false
var sound := 70 # per cent
var music := 40
var full_speed := false # autopilot: as fast as the computer can
var warnings := true # say so when the level can no longer be solved


func load_file() -> void:
	var file := ConfigFile.new()
	if file.load(PATH) != OK:
		return
	for key in _names():
		var value: Variant = file.get_value("settings", key, get(key))
		if typeof(value) == typeof(get(key)):
			set(key, value)
	if fps_limit not in FPS_LIMITS:
		fps_limit = 0
	graphics = clampi(graphics, 0, 2)
	sound = clampi(sound, 0, 100)
	music = clampi(music, 0, 100)


func save_file() -> void:
	var file := ConfigFile.new()
	for key in _names():
		file.set_value("settings", key, get(key))
	file.save(PATH)


func apply_display() -> void:
	var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	if full != fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = fps_limit


func _names() -> Array[String]:
	return ["fullscreen", "vsync", "fps_limit", "show_fps", "graphics", "crt", "sound", "music", "warnings", "full_speed"]