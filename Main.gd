extends Node2D
## Night Shift: carry blocks, build steps and reach the door.

const BlockLevel := preload("res://BlockLevel.gd")
const LevelMaker := preload("res://LevelMaker.gd")
const Levels := preload("res://Levels.gd")
const Neon := preload("res://Neon.gd")
const Settings := preload("res://Settings.gd")
const Shift := preload("res://Shift.gd")

const SAVE_PATH := "user://progress.cfg"
const KEPT_LEVELS := 20 # endless levels you can go back to
const STEP_TIME := 0.13
const ZEN_STEP_TIME := 0.26
const RACE_MOVES := 4 # moves for every frame at full speed

const PLAY_AREA := Rect2(30, 112, 1040, 452)
const HORIZON := 462.0

const AUTOPILOT_BUTTON := Rect2(764, 40, 136, 35)
const MENU_BUTTON := Rect2(910, 40, 120, 35)

const KEYS := {
	KEY_LEFT: "left", KEY_A: "left", KEY_RIGHT: "right", KEY_D: "right", KEY_UP: "up", KEY_W: "up",
	KEY_DOWN: "down", KEY_S: "down", KEY_E: "use", KEY_SPACE: "use", KEY_ENTER: "accept", KEY_KP_ENTER: "accept",
	KEY_U: "undo", KEY_BACKSPACE: "undo", KEY_R: "restart", KEY_N: "next", KEY_P: "previous", KEY_Z: "autopilot", KEY_X: "wait", KEY_F: "full speed",
	KEY_ESCAPE: "menu", KEY_F3: "fps", KEY_F11: "fullscreen",
}
const PAD := {
	JOY_BUTTON_DPAD_LEFT: "left", JOY_BUTTON_DPAD_RIGHT: "right", JOY_BUTTON_DPAD_UP: "up", JOY_BUTTON_DPAD_DOWN: "down",
	JOY_BUTTON_A: "use", JOY_BUTTON_B: "back", JOY_BUTTON_Y: "restart", JOY_BUTTON_X: "wait", JOY_BUTTON_RIGHT_SHOULDER: "next",
	JOY_BUTTON_LEFT_SHOULDER: "previous", JOY_BUTTON_BACK: "autopilot", JOY_BUTTON_START: "menu",
}
const REPEATING: Array[String] = ["left", "right", "undo", "back"] # these repeat while held
# The calculator's sprites: 8 x 8 pixels, one byte per row
const WALL: Array[int] = [0xFF, 0x08, 0x08, 0x08, 0xFF, 0x80, 0x80, 0x80]
const BLOCK: Array[int] = [0xFF, 0x81, 0xBD, 0xA5, 0xA5, 0xBD, 0x81, 0xFF]
const POWER: Array[int] = [0xFF, 0x89, 0x99, 0xBD, 0xBD, 0x99, 0x91, 0xFF]
const PRISM: Array[int] = [0xFF, 0x99, 0x99, 0xBD, 0xA5, 0xE7, 0xFF, 0xFF]
const PORTAL: Array[int] = [0x3C, 0x66, 0xC3, 0x81, 0x81, 0xC3, 0x66, 0x3C]
const DOOR: Array[int] = [0x7E, 0x42, 0x42, 0x42, 0x4A, 0x42, 0x42, 0x7E]
const PLAYER: Array[int] = [0x3C, 0x7F, 0x4A, 0x42, 0x3C, 0x18, 0x3C, 0x24]

# The calculator's mountains, in a 400 x 160 box; the right-hand side is mirrored
const LEFT_PEAKS: Array[Vector2] = [Vector2(-5, 60), Vector2(40, 22), Vector2(85, 78), Vector2(130, 38), Vector2(185, 104), Vector2(225, 76), Vector2(285, 130), Vector2(315, 116), Vector2(392, 160)]
const LEFT_RIDGES := [
	[40, 22, 30, 90, 50, 160], [40, 22, 62, 100, 50, 160], [85, 78, 62, 100, 110, 160], [130, 38, 120, 106, 110, 160],
	[130, 38, 155, 112, 110, 160], [185, 104, 155, 112, 180, 160], [225, 76, 215, 126, 180, 160], [225, 76, 250, 132, 240, 160],
	[285, 130, 250, 132], [315, 116, 320, 160]]
const RIGHT_PEAKS: Array[Vector2] = [Vector2(-5, 36), Vector2(30, 58), Vector2(75, 12), Vector2(135, 88), Vector2(170, 62), Vector2(230, 118), Vector2(262, 98), Vector2(330, 146), Vector2(382, 160)]
const RIGHT_RIDGES := [
	[30, 58, 40, 110, 20, 160], [75, 12, 70, 92, 90, 160], [75, 12, 104, 102, 90, 160], [30, 58, 70, 92],
	[135, 88, 104, 102, 150, 160], [170, 62, 165, 118, 150, 160], [170, 62, 198, 124, 210, 160], [230, 118, 198, 124],
	[262, 98, 260, 136, 210, 160], [262, 98, 290, 142, 280, 160]]

const LIGHT := Color("#ffe95c") # the beam and its bridges
const COATING := Color("#f1ecff")
const RING := Color("#5dffa8")
const SPRING := Color("#c8ff5c")

@export var font: Font
var level: BlockLevel
var number := 1 # first the hand-picked levels, everything after those is endless
var fewest := 0
var endless := {} # level number -> {"map", "fewest"}
var state := 0
var before := 0 # the position that the current animation starts from
var moving := 1.0 # how far that animation is, 0 to 1
var history: Array[int] = []
var status_text := ""

var zen := false
var zen_path := PackedByteArray()
var zen_wait := 0.0
var solver := Thread.new() # long solutions would make the game stutter
var solver_level: BlockLevel
var solver_from := 0

var racing := false # the autopilot is at full speed
var race_moves := 0
var race_levels := 0
var race_second := 0.0 # counts up to one, for the speed
var race_count := 0
var race_speed := 0
var known_path := PackedByteArray() # this level's solution, if it came with one

var makers: Array[LevelMaker] = []
var maker_threads: Array[Thread] = []
var ready_levels: Array[Dictionary] = []
var waiting_for := 0 # the level to go to once one has been made

var settings := Settings.new()
var best := {} # level number -> {"moves", "time"}
var play_time := 0.0
var assisted := false # autopilot helped, so the result does not count as yours
var held := "" # controller direction or button being held
var held_wait := 0.0
var stick := ""
var mouse_still := 0.0
var margin := Vector2.ZERO # extra room around the 1100 x 680 design, for other window shapes
var tile := 48.0
var origin := Vector2.ZERO
var hint := ""
var change := {} # how the blocks got from the last position to this one, for drawing
var route: Array[Vector2] = [] # the player's way through a spring or teleporter, for drawing
var route_gap := -1 # the part of the route that is a teleport
var slow := 1.0 # such moves take a little longer
var notice := "" # shown instead of the status until the next move
var checked := -1 # the last position known to be solvable or not
var still := 0.0 # seconds since the last move
var weather := "Clear"
var hour := ""
var stage := 0.0 # the sky: 0 sunset, 1 dusk, 2 midnight, 3 small hours, 4 dawn
var stage_wanted := 0.0
var fog := 0.0
var lightning := 8.0 # seconds until the next flash
var flash := 0.0
var room := -1 # which of the linked rooms in Shift.gd this is, or -1 for an ordinary level
var sent := 0 # how many blocks went down the chute
var freight_moves := 0
var slide := 1.0 # how far the view has moved from one linked room to the next
var arrived := 0.0 # how many of the sent blocks have come out of the chute, for drawing
var upstairs: BlockLevel # the room above, while the view moves
var upstairs_state := 0
var lamps: Array[Array] = [] # what gives off light in the level, for Effects.gd

@onready var effects := $Effects
@onready var hud := $Hud
@onready var screen: ColorRect = $Finish/Screen
@onready var menu := $Menu
@onready var sound := $Sound
@onready var sunset: ColorRect = $Sunset


func _ready() -> void:
	menu.game = self
	effects.game = self
	hud.draw.connect(_draw_hud)
	for i in clampi(OS.get_processor_count() - 2, 1, 5): # more would only get in each other's way
		makers.append(LevelMaker.new())
		makers[i].random.randomize()
		maker_threads.append(Thread.new())
	settings.load_file()
	settings.apply_display()
	_apply_graphics()
	sound.set_volumes(settings.sound, settings.music)
	get_window().min_size = Vector2i(660, 408)
	get_viewport().size_changed.connect(_fit_window)
	_fit_window()
	_load_progress()


func _exit_tree() -> void:
	for maker in makers:
		maker.cancelled = true
	if solver.is_started():
		solver_level.cancelled = true
		solver.wait_to_finish()
	for thread in maker_threads:
		if thread.is_started():
			thread.wait_to_finish()


func _process(delta: float) -> void:
	_update_race(delta)
	_stock_levels()
	_repeat_held(delta)
	mouse_still += delta
	var hide_mouse: bool = mouse_still > 2.0 and not menu.visible
	var mouse := Input.MOUSE_MODE_HIDDEN if hide_mouse else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != mouse:
		Input.mouse_mode = mouse
	queue_redraw()
	hud.queue_redraw() # also keeps the FPS counter going in the menu
	if menu.visible:
		return
	effects.advance(delta)
	_move_sky(delta)
	_move_view(delta)
	moving = minf(1.0, moving + delta / (ZEN_STEP_TIME if zen else STEP_TIME) / slow)
	_check_stuck(delta)
	if not history.is_empty() and not level.won(state) and get_window().has_focus():
		play_time += delta # starts with the first move
	if zen:
		zen_wait -= delta
		for i in (RACE_MOVES if racing else 1):
			if waiting_for or zen_wait > 0.0:
				break
			var was := number
			_zen_step()
			if level.won(state) or number != was: # let every level be seen
				break
		if racing:
			before = state
			change = _compare()


## Centres the game and stretches the scenery to fill any window shape.
func _fit_window() -> void:
	var size := get_viewport_rect().size
	margin = ((size - Vector2(1100, 680)) / 2.0).max(Vector2.ZERO)
	position = margin
	sunset.position = -margin
	sunset.size = size
	sunset.material.set_shader_parameter("margin", margin)
	sunset.material.set_shader_parameter("size", size)
	menu.queue_redraw()


func _apply_graphics() -> void:
	sunset.material.set_shader_parameter("reflections", settings.graphics == 2)
	screen.material.set_shader_parameter("glow", [0.0, 0.7, 0.9][settings.graphics])
	screen.material.set_shader_parameter("glow_levels", [0, 3, 5][settings.graphics])
	screen.material.set_shader_parameter("crt", settings.crt)
	screen.visible = settings.graphics > 0 or settings.crt # costs nothing when not needed


func settings_changed() -> void:
	settings.apply_display()
	if racing:
		_free_frames()
	_apply_graphics()
	sound.set_volumes(settings.sound, settings.music)
	settings.save_file()
	menu.queue_redraw()


# ---------- Levels ----------


## At full speed the autopilot makes a few moves for every frame, and nothing holds the frames back.
func _update_race(delta: float) -> void:
	var race: bool = zen and settings.full_speed and not menu.visible
	if race != racing:
		racing = race
		sound.quiet = race
		if race:
			_free_frames()
			zen_wait = 0.0
			slide = 1.0
			arrived = sent
			route.clear()
			effects.clear()
		else:
			settings.apply_display()
	race_second += delta
	if race_second >= 1.0:
		race_speed = roundi(race_count / race_second)
		race_count = 0
		race_second = 0.0


func _free_frames() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0


## Keeps new levels in hand, made on other threads so that the game never stutters.
func _stock_levels() -> void:
	var busy := 0
	for i in makers.size():
		makers[i].hurry = waiting_for != 0
		if maker_threads[i].is_started() and not maker_threads[i].is_alive():
			ready_levels.append(maker_threads[i].wait_to_finish())
		busy += int(maker_threads[i].is_started())
	var made := latest_endless() - Levels.ALL.size() if not endless.is_empty() else 0
	for i in (makers.size() if racing else 1):
		if not maker_threads[i].is_started() and ready_levels.size() + busy < (makers.size() * 2 if racing else 3):
			busy += 1
			maker_threads[i].start(makers[i].make.bind(made + ready_levels.size() + busy))
	if waiting_for and not ready_levels.is_empty() and not menu.visible:
		go_to(waiting_for)


func go_to(wanted: int) -> void:
	notice = ""
	var entry: Dictionary
	if wanted < 1:
		return
	if wanted <= Levels.ALL.size():
		entry = Levels.ALL[wanted - 1]
	elif endless.has(wanted):
		entry = endless[wanted]
	elif wanted < number:
		status_text = "Only the latest %d endless levels are kept." % KEPT_LEVELS
		return
	elif ready_levels.is_empty():
		waiting_for = wanted
		status_text = "Making a new level..."
		return
	else:
		entry = ready_levels.pop_front()
		endless[wanted] = entry
		endless.erase(wanted - KEPT_LEVELS)
		if wanted - KEPT_LEVELS > Levels.ALL.size():
			best.erase(wanted - KEPT_LEVELS)
	waiting_for = 0
	number = wanted
	room = -1
	slide = 1.0
	level = BlockLevel.new()
	level.parse(entry.map)
	fewest = entry.fewest
	hint = entry.get("hint", "")
	known_path = BlockLevel.path_from(str(entry.get("path", "")))
	_set_sky()
	_restart()
	_fit_level()
	effects.clear()
	if not zen: # zen mode may run for hours; your own place is kept
		_save_progress()


## Goes to one of the linked rooms. Your place in the ordinary levels stays as it is.
func open_room(wanted: int) -> void:
	var going_down := wanted == 1
	if going_down:
		upstairs = level
		upstairs_state = state
		sent = level.sent(state)
		freight_moves = history.size()
	else:
		sent = 0
	waiting_for = 0
	room = wanted
	level = BlockLevel.new()
	level.parse(Shift.map(room, sent))
	fewest = Shift.ROOMS[1].fewest[sent] if going_down else Shift.ROOMS[0].fewest.min()
	hint = "%s came down the chute." % Shift.amount(sent) if going_down else Shift.ROOMS[0].hint
	known_path.clear()
	_set_sky()
	_restart()
	_fit_level()
	effects.clear()
	slide = 1.0
	if going_down and not racing:
		slide = 0.0
		arrived = 0.0
		zen_wait = 2.2


func _next_level() -> void:
	if room < 0:
		go_to(number + 1)
	else:
		open_room(1 - room)


## Down to the next linked room, where the blocks then come out of the chute.
func _move_view(delta: float) -> void:
	if slide < 1.0:
		slide = minf(1.0, slide + delta / 1.1)
	elif room == 1 and arrived < sent:
		var landed := int(arrived)
		arrived = minf(sent, arrived + delta / 0.4)
		if int(arrived) > landed:
			sound.play("drop")
			var pile := level.blocks_of(level.start).filter(func(block: int) -> bool: return block % level.width == Shift.CHUTE)
			effects.dust(_cell(pile[-1 - landed]), 0.0)


## The shift runs from sunset to dawn: once through the hand-picked levels, then again every 15 endless ones.
func _set_sky() -> void:
	var sky: Array
	if room >= 0:
		sky = [0.7, "9 PM", "Clear"]
	elif number <= Levels.ALL.size():
		sky = {
			"Blocks": [0.0, "7 PM", "Clear"], "Gates": [1.0, "9 PM", "Clear"], "Power": [1.5, "10 PM", "Rain"],
			"Belts": [2.0, "Midnight", "Fog"], "Timing": [2.4, "1 AM", "Storm"], "Cracks": [2.7, "2 AM", "Clear"],
			"Portals": [3.0, "3 AM", "Rain"], "Springs": [3.3, "4 AM", "Clear"], "Light": [3.6, "5 AM", "Fog"], "Coating": [3.8, "5:30 AM", "Rain"], "Overtime": [4.0, "6 AM", "Clear"],
		}[Levels.ALL[number - 1].chapter]
	else:
		@warning_ignore("integer_division")
		var group := (number - Levels.ALL.size() - 1) / 3 # the weather holds for three levels
		sky = [float(group % 5), ["7 PM", "9 PM", "Midnight", "3 AM", "6 AM"][group % 5], ["Clear", "Rain", "Fog", "Clear", "Storm", "Fog", "Rain"][group % 7]]
	if stage_wanted != sky[0] and hour == "":
		stage = sky[0] # no slow change when the game starts
	stage_wanted = sky[0]
	hour = sky[1]
	weather = sky[2]


func _move_sky(delta: float) -> void:
	stage = move_toward(stage, stage_wanted, delta * maxf(0.4, absf(stage - stage_wanted)))
	fog = move_toward(fog, {"Fog": 1.0, "Storm": 0.45, "Rain": 0.35}.get(weather, 0.0) if settings.graphics else 0.0, delta * 0.5)
	flash = move_toward(flash, 0.0, delta * 1.6)
	if weather == "Storm" and settings.graphics and not racing:
		lightning -= delta
		if lightning <= 0.0:
			lightning = randf_range(7.0, 16.0)
			flash = 0.55 # one soft flash, never a strobe
	sunset.material.set_shader_parameter("stage", stage)
	sunset.material.set_shader_parameter("fog", fog)
	sunset.material.set_shader_parameter("flash", flash)


## The newest endless level made so far, or the first one if there are none.
func latest_endless() -> int:
	return endless.keys().max() if not endless.is_empty() else Levels.ALL.size() + 1


func restart_level() -> void:
	zen = false
	waiting_for = 0
	_restart()


func _restart() -> void:
	play_time = 0.0
	assisted = false
	state = level.start
	before = state
	_settle()
	history.clear()
	zen_path.clear()
	zen_wait = 0.0 if racing else 0.9 # a short look at the level before setting off
	status_text = "Autopilot is solving this one." if zen else hint if hint else "Build your way to the door."


## The position has just been set, without an animation.
func _settle() -> void:
	change = _compare()
	route.clear()
	slow = 1.0
	moving = 1.0
	_moved()


func _moved() -> void:
	notice = ""
	checked = -1
	still = 0.0
	arrived = sent


## When you stop to think, finds out in the background whether the door can still be reached.
func _check_stuck(delta: float) -> void:
	still += delta
	if zen or waiting_for or not settings.warnings or history.is_empty() or level.won(state):
		return
	if solver.is_started():
		var outdated := solver_level != level or solver_from != state
		if outdated:
			solver_level.cancelled = true
		if solver.is_alive():
			return
		var solution: Dictionary = solver.wait_to_finish()
		if not outdated and not solver_level.cancelled:
			checked = state
			if solution.is_empty() and level.exhausted: # not just too long to search
				notice = ("The laser burned up a block. " if not change.burned.is_empty() else "") + "There is no way to the door from here. Press U to go back, or R to start again."
	elif still > 0.7 and checked != state:
		solver_level = level
		solver_from = state
		level.cancelled = false
		solver.start(level.solve.bind(state, 60000))


func _save_progress() -> void:
	var file := ConfigFile.new()
	file.set_value("progress", "version", 4)
	file.set_value("progress", "level", number)
	file.set_value("progress", "best", best)
	file.set_value("progress", "endless", endless)
	file.save(SAVE_PATH)


func _load_progress() -> void:
	var file := ConfigFile.new()
	var saved := 1
	if file.load(SAVE_PATH) == OK:
		# Version 2 added twelve levels after the third, version 3 twelve more after the fifteenth,
		# version 4 three after the twenty-seventh
		var version: Variant = file.get_value("progress", "version", 1)
		var moved := func(old: int) -> int:
			if version is int and version < 2 and old > 3:
				old += 12
			if version is int and version < 3 and old > 15:
				old += 12
			if version is int and version < 4 and old > 27:
				old += 3
			return old
		var levels: Variant = file.get_value("progress", "endless", {})
		if levels is Dictionary:
			for key: Variant in levels:
				var entry: Variant = levels[key]
				if key is int and entry is Dictionary and entry.get("map") is String and entry.get("fewest") is int and BlockLevel.new().parse(entry.map):
					endless[moved.call(key)] = entry
		var scores: Variant = file.get_value("progress", "best", {})
		if scores is Dictionary:
			for key: Variant in scores:
				var score: Variant = scores[key]
				if key is int and score is Dictionary and score.get("moves") is int and score.get("time") is float:
					best[moved.call(key)] = score
		var value: Variant = file.get_value("progress", "level", 1)
		if value is int:
			value = moved.call(value)
		if value is int and (endless.has(value) or (value >= 1 and value <= Levels.ALL.size())):
			saved = value
	go_to(saved)


# ---------- Playing ----------


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		if not event.pressed or event.keycode in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]:
			return
		var command: String = KEYS.get(event.keycode, "other")
		if event.alt_pressed and command == "accept":
			command = "fullscreen"
		if not event.echo or command in REPEATING or (menu.visible and command in ["up", "down"]):
			_command(command, event.echo)
	elif event is InputEventJoypadButton:
		var command: String = PAD.get(event.button_index, "")
		if event.pressed and command:
			_hold(command)
		elif command == held:
			held = ""
	elif event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		_stick_moved(event.device)
	elif event is InputEventMouse:
		mouse_still = 0.0
		var clicked: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
		var at: Vector2 = event.position
		if settings.crt: # the same bend as in Screen.gdshader
			var size := get_viewport_rect().size
			var c := at / size * 2.0 - Vector2.ONE
			at = (c * (Vector2.ONE + 0.03 * Vector2(c.y * c.y, c.x * c.x)) * 0.5 + Vector2(0.5, 0.5)) * size
		at -= position
		if menu.visible:
			menu.point_at(at, clicked)
		elif clicked and MENU_BUTTON.has_point(at):
			_command("menu")
		elif clicked and AUTOPILOT_BUTTON.has_point(at):
			_command("autopilot")


func _stick_moved(device: int) -> void:
	var lean := Vector2(Input.get_joy_axis(device, JOY_AXIS_LEFT_X), Input.get_joy_axis(device, JOY_AXIS_LEFT_Y))
	var direction := ""
	if lean.length() > (0.4 if stick else 0.6): # easier to keep than to start, so it does not flicker
		if absf(lean.x) > absf(lean.y):
			direction = "right" if lean.x > 0.0 else "left"
		else:
			direction = "down" if lean.y > 0.0 else "up"
	if direction == stick:
		return
	if held == stick:
		held = ""
	stick = direction
	if direction:
		_hold(direction)


func _hold(command: String) -> void:
	held = command
	held_wait = 0.35
	_command(command)


func _repeat_held(delta: float) -> void:
	if held not in REPEATING and not (menu.visible and held in ["up", "down"]):
		return
	held_wait -= delta
	if held_wait <= 0.0:
		held_wait = STEP_TIME
		_command(held, true)


func _command(command: String, repeated := false) -> void:
	if command == "fps":
		settings.show_fps = not settings.show_fps
		return settings_changed()
	if command == "fullscreen":
		settings.fullscreen = not settings.fullscreen
		return settings_changed()
	if menu.visible:
		if not (repeated and command in ["undo", "back"]):
			menu.command(command)
		return
	if command == "menu":
		sound.play("menu")
		return menu.open()
	if command == "full speed":
		if zen:
			settings.full_speed = not settings.full_speed
		elif not waiting_for:
			settings.full_speed = true
			race_moves = 0
			race_levels = 0
			_start_autopilot()
		return settings_changed()
	if zen:
		# Anything else gives you control, without also making a move
		if not repeated:
			zen = false
			waiting_for = 0
			status_text = "Autopilot off. Your move."
		return
	if command == "autopilot":
		race_moves = 0
		race_levels = 0
		return _start_autopilot()
	if waiting_for or slide < 1.0:
		return
	if room >= 0 and command == "next" and not level.won(state):
		notice = "Finish this room first. The next one depends on it."
		return

	match command:
		"restart":
			_restart()
		"next":
			_next_level()
		"previous":
			if room == 1:
				open_room(0)
			else:
				go_to(number - 1 if room < 0 else number)
		"undo", "back":
			if not history.is_empty() and not level.won(state):
				state = history.pop_back()
				before = state
				_settle()
				sound.play("undo")
		"accept", "use", "down":
			if not level.won(state):
				if command != "accept":
					_act(BlockLevel.USE, repeated)
			elif command != "down":
				_next_level()
		"left":
			_act(BlockLevel.LEFT, repeated)
		"right":
			_act(BlockLevel.RIGHT, repeated)
		"up":
			_act(BlockLevel.UP, repeated)
		"wait":
			_act(BlockLevel.WAIT, repeated)


func _start_autopilot() -> void:
	zen = true
	zen_path.clear()
	zen_wait = 0.4
	status_text = "Autopilot is solving this one."


func _act(action: int, repeated := false) -> void:
	if level.won(state):
		return
	var next := level.move(state, action)
	if next < 0:
		if not repeated:
			sound.play("blocked")
		return
	history.append(state)
	before = state
	state = next
	if racing and zen: # no time for animation, sound or messages
		moving = 1.0
		assisted = true
		race_moves += 1
		race_count += 1
		if level.won(state):
			race_levels += 1
			_finish()
		return
	moving = 0.0
	change = _compare()
	_plan_route(action)
	_moved()
	assisted = assisted or zen
	_show_effects()
	if level.won(state):
		sound.play("win")
		_finish()
	elif action == BlockLevel.USE:
		sound.play("lift" if state & BlockLevel.CARRYING else "drop")
	else:
		sound.play("climb" if action == BlockLevel.UP else "step")
	if level.special and (level.gates_open(state) != level.gates_open(before) or level.belts_run(state) != level.belts_run(before) or level.powered(state) != level.powered(before)):
		sound.play("switch")
	if not change.sent.is_empty() and action != BlockLevel.USE:
		sound.play("drop")
	if level.lit(state) != level.lit(before):
		sound.play("switch")
	if level.broken(state) != level.broken(before):
		sound.play("crack")
	if not change.burned.is_empty():
		sound.play("burn")
		notice = "The laser burned up a block. Press U to take that back."
	elif level.coat(before) and not level.coat(state):
		notice = "The coat has worn off."
	elif level.coat(state) > level.coat(before):
		sound.play("switch")
	elif level.tubes.is_empty() and level.power_cell(state) in level.gates and not level.gates_open(state) and level.gates_open(before):
		notice = "The laser cannot burn this one, but it is stuck until the laser is off."


## Works out the way through a spring or teleporter, which is not a straight line.
func _plan_route(action: int) -> void:
	route.clear()
	route_gap = -1
	slow = 1.0
	if action > BlockLevel.RIGHT or (level.springs.is_empty() and level.portals.is_empty()):
		return
	var from := before & 255
	var player := state & 255
	var ahead := 1 if action == BlockLevel.RIGHT else -1
	var spot := from
	if from not in level.springs or player == from + ahead:
		spot += ahead
	while not level.walls[spot] and spot not in level.springs and spot not in level.portals:
		spot += level.width
	if spot in level.portals and player == level.portals[1 - level.portals.find(spot)]:
		route = [_cell(from), Vector2(_cell(spot).x, _cell(from).y), _cell(spot), _cell(player), _cell(player)]
		route_gap = 2
		slow = 1.7
		sound.play("portal")
		effects.sparks(_cell(spot))
		effects.sparks(_cell(player))
	elif spot in level.springs and player != spot:
		var peak := _cell(level.jump_from(spot, state))
		if peak.x == _cell(player).x:
			route = [_cell(from), _cell(spot), Vector2(_cell(spot).x, peak.y), peak, _cell(player)]
			slow = 2.6
			sound.play("spring")


func _show_effects() -> void:
	var step := ZEN_STEP_TIME if zen else STEP_TIME
	if change.dropped:
		effects.dust(_cell(change.dropped), step)
	if change.lifted:
		effects.sparks(_cell(change.lifted))
	for block: int in change.burned:
		effects.sparks(_cell(block))
		effects.celebrate(_cell(block))
	for pair: Array in change.pairs:
		if _cell(pair[1]).y > _cell(pair[0]).y:
			effects.dust(_cell(pair[1]), step)
	if _cell(state & 255).y > _cell(before & 255).y:
		effects.dust(_cell(state & 255), step, 0.6)
	if level.powered(state) and not level.powered(before):
		effects.sparks(_cell(level.socket))
		effects.sparks(_cell(level.door))
	var gone := level.broken(state) & ~level.broken(before)
	for i in level.cracked.size():
		if gone & 1 << i:
			effects.dust(_cell(level.cracked[i]), 0.0)
			effects.dust(_cell(level.cracked[i]) + Vector2.DOWN, 0.1)
	if level.lit(state) and not level.lit(before):
		for receiver in level.receivers:
			effects.sparks(_cell(receiver))
	if level.won(state):
		effects.celebrate(_cell(level.door))


## Works out which block went where: {"pairs": [[from, to]], "lifted": cell or 0, "dropped": cell or 0, "burned": cells,
## "sent": where the blocks that went down the chute came from, 0 for the player's hands}
func _compare() -> Dictionary:
	var olds := level.blocks_of(before)
	var news := level.blocks_of(state)
	var had := before & BlockLevel.CARRYING != 0
	var has := state & BlockLevel.CARRYING != 0
	var result := {"pairs": [], "lifted": 0, "dropped": 0, "burned": [], "sent": []}
	if has and not had:
		result.lifted = (before & 255) + (1 if before & BlockLevel.FACING_RIGHT else -1)
		olds.erase(result.lifted)
	# A coat comes and goes, so a coated block is matched like any other
	var old_cell := level.power_cell(before) if level.tubes.is_empty() else 0
	var new_cell := level.power_cell(state) if level.tubes.is_empty() else 0
	if new_cell:
		news.erase(new_cell)
		if old_cell:
			olds.erase(old_cell)
			result.pairs.append([old_cell, new_cell])
		else:
			result.dropped = new_cell
	for i in level.sent(state) - level.sent(before):
		var top: int = level.chutes[0] - level.width
		var ahead := (before & 255) + (1 if before & BlockLevel.FACING_RIGHT else -1)
		if had and not has and not level.carries_power_cell(before) and 0 not in result.sent and ahead % level.width == top % level.width:
			result.sent.append(0)
			continue
		var nearest := olds[0]
		for block in olds:
			if _cell(block).distance_squared_to(_cell(top)) < _cell(nearest).distance_squared_to(_cell(top)):
				nearest = block
		olds.erase(nearest)
		result.sent.append(nearest)
	var lost := olds.size() + int(had and not has and not result.dropped and 0 not in result.sent) - news.size()
	for block: int in olds.duplicate():
		if lost > 0 and block in level.gates:
			lost -= 1
			olds.erase(block)
			result.burned.append(block)
	while olds.size() > news.size(): # it was still on its way into the laser
		result.burned.append(olds.pop_back())
	var best_match := _match_blocks(olds, news)
	result.pairs.append_array(best_match[1])
	for block in news:
		if not best_match[1].any(func(pair: Array) -> bool: return pair[1] == block):
			result.dropped = block
	return result


## The pairing in which the blocks travel least: [distance, [[from, to]]]
func _match_blocks(olds: Array[int], news: Array[int]) -> Array:
	if olds.is_empty():
		return [0.0, []]
	if olds == news:
		return [0.0, olds.map(func(block: int) -> Array: return [block, block])]
	var best_match := [INF, []]
	for block in news:
		var rest := _match_blocks(olds.slice(1), news.filter(func(other: int) -> bool: return other != block) as Array[int])
		var distance: float = rest[0] + _cell(olds[0]).distance_squared_to(_cell(block))
		if distance < best_match[0]:
			best_match = [distance, [[olds[0], block]] + rest[1]]
	return best_match


func _finish() -> void:
	var moves := history.size()
	var verdict := "the fewest possible!" if moves <= fewest else "the fewest possible is %d." % fewest
	status_text = "Solved in %d moves, %s" % [moves, verdict]
	if room == 0:
		status_text += " %s went down the chute." % Shift.amount(level.sent(state))
	elif room == 1:
		status_text = "Freight %d + Reclamation %d = %d moves. The fewest for both together is %d." % [freight_moves, moves, freight_moves + moves, Shift.fewest_together()]
	if zen:
		return
	if room >= 0:
		status_text += " Press Enter to go down." if room == 0 else " Press Enter to try again."
		return
	status_text += " Press Enter for the next level."
	if assisted:
		return
	var old: Dictionary = best.get(number, {})
	if old.is_empty() or moves < old.moves or (moves == old.moves and play_time < old.time):
		best[number] = {"moves": moves, "time": play_time}
		_save_progress()


func _zen_step() -> void:
	if level.won(state):
		_next_level()
		return
	if zen_path.is_empty() and state == level.start and not known_path.is_empty():
		zen_path = known_path.duplicate()
		known_path.clear() # should it not work after all, the solver takes over
	if zen_path.is_empty():
		if not solver.is_started():
			solver_level = level
			solver_from = state
			level.cancelled = false
			solver.start(level.solve.bind(state, 1000000 if state == level.start else 60000))
			return
		var outdated := solver_level != level or solver_from != state
		if outdated:
			solver_level.cancelled = true
		if solver.is_alive():
			return
		var solution: Dictionary = solver.wait_to_finish()
		if outdated or solver_level.cancelled:
			return
		if solution.is_empty(): # stuck: start this level again, which can always be solved
			_restart()
			return
		zen_path = solution.path
	_act(zen_path[0])
	zen_path.remove_at(0)
	zen_wait = 0.0 if racing else 2.0 if level.won(state) else ZEN_STEP_TIME * slow


# ---------- Drawing ----------


## The sky, sun and grid are the Sunset node's shader, behind all of this.
func _draw() -> void:
	_draw_mountains(LEFT_PEAKS, LEFT_RIDGES, false)
	_draw_mountains(RIGHT_PEAKS, RIGHT_RIDGES, true)
	_draw_horizon()
	if fog > 0.0:
		_draw_fog()
	if room < 0:
		_draw_level()
	else:
		_draw_rooms()


## The linked rooms are one building: while the view moves, the room above is still there.
func _draw_rooms() -> void:
	var home := origin
	var down := smoothstep(0.0, 1.0, slide)
	var floor_height := level.height * tile
	if slide < 1.0:
		var now := [level, state, before, change]
		level = upstairs
		state = upstairs_state
		before = state
		change = _compare()
		room = 0
		origin.y = roundf(home.y - down * floor_height)
		_draw_backdrop()
		_draw_level(false)
		room = 1
		level = now[0]
		state = now[1]
		before = now[2]
		change = now[3]
		origin.y += floor_height
	_draw_backdrop()
	_draw_level()
	if slide < 1.0:
		lamps.clear() # they would be in the wrong place
	origin = home


## A rectangle measured in cells.
func _area(x: float, y: float, w: float, h: float, colour: Color) -> void:
	draw_rect(Rect2(origin + Vector2(x, y) * tile, Vector2(w, h) * tile), colour)


## The inside of a linked room, and the earth that Reclamation is dug into.
func _draw_backdrop() -> void:
	var look: Dictionary = Shift.ROOMS[room]
	var wall: Color = look.wall
	var trim := Color(look.bricks, 0.35)
	var side := (origin.x + margin.x) / tile + 1.0
	var width := level.width
	var top := level.height if room == 0 else 0 if slide < 1.0 else -level.height
	_area(-side, top, width + 2.0 * side, 3 * level.height, Color("#0b0718"))
	if room == 0:
		# A big window in the hall, with the sky behind it
		_area(0, 0, width, 1.6, wall)
		_area(0, 1.6, 1.5, 3.0, wall)
		_area(7.5, 1.6, width - 7.5, 3.0, wall)
		_area(0, 4.6, width, level.height - 4.6, wall)
		for i in 4:
			_area(1.5 + i * 1.94, 1.6, 0.12, 3.0, trim)
		for y: float in [1.6, 3.05, 4.5]:
			_area(1.5, y, 5.95, 0.1, trim)
		_sign(Vector2(4.5, 5.35), "FREIGHT", 22, trim)
	else:
		_area(0, 0, width, level.height, wall)
		for pipe: Array in [[1.7, 0.22], [2.15, 0.12]]:
			_area(1, pipe[0], width - 2, pipe[1], Color(look.bricks, 0.16))
		for x in range(2, width - 1, 4):
			_area(x, 1.55, 0.18, 0.85, Color(look.bricks, 0.22))
		_sign(Vector2(7.2, 3.7), "RECLAMATION", 22, trim)


func _sign(centre: Vector2, text: String, size: int, colour: Color) -> void:
	draw_string(font, origin + centre * tile - Vector2(200, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 400, size, colour)


## The same chute from both sides: SCRAP upstairs, INCOMING downstairs.
func _draw_chute() -> void:
	var steel := Color("#b9a9d8")
	var first := _cell(level.chutes[0]).y if room == 0 else 0.0
	var last := float(level.height) if room == 0 else 1.5
	_area(Shift.CHUTE, first, 1, last - first, Color("#3a2c58"))
	_area(Shift.CHUTE + 0.125, first, 0.75, last - first, Color("#080412"))
	for x: float in [0.0, 0.875]:
		_area(Shift.CHUTE + x, first, 0.125, last - first, steel)
	var label_at := Vector2(Shift.CHUTE + 0.5, 4.5 if room == 0 else 2.0)
	var label := "SCRAP" if room == 0 else "INCOMING"
	if room == 0: # two flaps that people can walk on
		var open: bool = not change.sent.is_empty() and moving > 0.4 and moving < 1.0
		for i in 8:
			if not open or i in [0, 7]:
				_area(Shift.CHUTE + i / 8.0, first, 0.125, 0.25, Neon.AMBER if i % 4 < 2 else Color("#8a4a2c"))
	var half := (_text_width(label, 17) + 18.0) / tile / 2.0
	_area(label_at.x - half, label_at.y - 0.4, half * 2.0, 0.55, Neon.AMBER)
	_sign(label_at + Vector2(0, 0.02), label, 17, Color("#1c0840"))


## Drawn by the Hud node, so that light and sparks stay behind it.
func _draw_hud() -> void:
	_draw_header()
	_draw_status()
	if settings.show_fps:
		var fps := Engine.get_frames_per_second()
		_text(Vector2(858, 15) + Vector2(margin.x, -margin.y), "%d FPS" % fps, 14, Neon.CYAN, HORIZONTAL_ALIGNMENT_RIGHT, 232)


func _draw_mountains(peaks: Array[Vector2], ridges: Array, right: bool) -> void:
	var place := func(x: float, y: float) -> Vector2:
		x *= 506.0 / 400.0
		return Vector2(1100.0 + margin.x - x if right else x - margin.x, HORIZON - 157.0 + y * 157.0 / 160.0)
	var outline := PackedVector2Array()
	for peak in peaks:
		outline.append(place.call(peak.x, peak.y))
	var shape := outline.duplicate()
	shape.append(place.call(-5, 160))
	draw_colored_polygon(shape, Color("#17063a"))
	for ridge: Array in ridges:
		var line := PackedVector2Array()
		for i in range(0, ridge.size(), 2):
			line.append(place.call(ridge[i], ridge[i + 1]))
		draw_polyline(line, Color(Neon.CYAN, 0.35), 1.25, true)
	draw_polyline(outline, Neon.CYAN, 1.25, true)


func _draw_horizon() -> void:
	var clear := Color(Neon.PINK, 0.0)
	var glow := Color(Neon.PINK, 0.6)
	var left := -margin.x
	var right := 1100.0 + margin.x
	draw_polygon([Vector2(left, HORIZON - 24), Vector2(right, HORIZON - 24), Vector2(right, HORIZON), Vector2(left, HORIZON)], [clear, clear, glow, glow])
	draw_rect(Rect2(left, HORIZON - 1, right - left, 2), Color("#ffc1e3"))


## Two drifting banks in front of the mountains, but behind the level.
func _draw_fog() -> void:
	var seconds := Time.get_ticks_msec() / 1000.0
	var width := (1100.0 + margin.x * 2.0) / 24.0
	for bank: Array in [[290.0, 420.0, 510.0, 0.14, 0.010], [350.0, 480.0, 610.0, -0.2, 0.007]]:
		for i in 24:
			var left := i * width - margin.x
			var thick := func(x: float) -> Color: return Color("#93a6dc", fog * (0.3 + 0.2 * sin(x * bank[4] + seconds * bank[3] * 2.0)))
			var a: Color = thick.call(left)
			var b: Color = thick.call(left + width)
			for edge: float in [bank[0], bank[2]]:
				draw_polygon([Vector2(left, edge), Vector2(left + width, edge), Vector2(left + width, bank[1]), Vector2(left, bank[1])], [Color(a, 0.0), Color(b, 0.0), b, a])


## The ceiling is not drawn, so it needs no room.
func _fit_level() -> void:
	var columns := level.width
	var rows := level.height - 1
	tile = 8.0 * floorf(minf(PLAY_AREA.size.x / columns, PLAY_AREA.size.y / rows) / 8.0) # whole pixels for the sprites
	origin.x = roundf(PLAY_AREA.get_center().x - columns * tile / 2.0)
	origin.y = PLAY_AREA.end.y - level.height * tile


func _cell(cell: int) -> Vector2:
	@warning_ignore("integer_division")
	return Vector2(cell % level.width, cell / level.width)


func _sprite(rows: Array[int], at: Vector2, colour: Color, fill := Color.TRANSPARENT, mirror := false) -> void:
	var corner := (origin + at * tile).round()
	var pixel := tile / 8.0
	if fill.a > 0.0:
		draw_rect(Rect2(corner, Vector2(tile, tile)), fill)
	for y in 8:
		var x := 0
		while x < 8:
			var from := x
			while x < 8 and rows[y] >> (x if mirror else 7 - x) & 1:
				x += 1
			if x > from: # neighbouring pixels are drawn as one strip
				draw_rect(Rect2(corner + Vector2(from, y) * pixel, Vector2((x - from) * pixel, pixel)), colour)
			else:
				x += 1


func _draw_block(at: Vector2, power := false) -> void:
	var colour := Neon.PINK if power else Neon.CYAN
	if power and not level.tubes.is_empty():
		_sprite(BLOCK, at, COATING, Color("#6a5f9a"))
		for i in level.coat(state): # what is left of the coat
			_bit(at, 1 + 2 * i, 6, 2 if i == 2 else 1, 1, Neon.PINK)
		lamps.append([at + Vector2(0.5, 0.5), 1.9, Color(COATING, 0.3)])
		return
	if power and level.is_prism:
		_sprite(PRISM, at, Color("#fffbe0"), Color("#8a6a1c"))
		lamps.append([at + Vector2(0.5, 0.5), 1.9, Color(LIGHT, 0.3)])
		return
	_sprite(POWER if power else BLOCK, at, Color("#ffb3df") if power else colour, Color("#8a1060") if power else Color("#0b2b45"))
	lamps.append([at + Vector2(0.5, 0.5), 1.7, Color(colour, 0.22)])


## A rectangle inside a cell, measured in the sprites' pixels.
func _bit(at: Vector2, x: float, y: float, w: float, h: float, colour: Color) -> void:
	var pixel := tile / 8.0
	draw_rect(Rect2((origin + at * tile).round() + Vector2(x, y) * pixel, Vector2(w, h) * pixel), colour)


func _draw_machinery() -> void:
	var seconds := Time.get_ticks_msec() / 1000.0
	var runs := level.belts_run(state)
	for belt: int in level.belts:
		var at := _cell(belt)
		var colour := Neon.AMBER if runs else Color("#6b5a8a")
		_bit(at, 0, 0, 8, 8, Color("#1c0840"))
		_bit(at, 0, 0, 8, 1, colour)
		_bit(at, 0, 6, 8, 1, colour)
		var direction: int = level.belts[belt]
		var shift := int(seconds * 10.0) * direction if runs else 0
		for arrow: int in [0, 4]:
			for row in 3:
				_bit(at, posmod(arrow + shift + (direction if row == 1 else 0), 8), 2 + row, 1, 1, colour)

	var blocks := level.blocks_of(state)
	for plate in level.plates:
		var down: bool = plate == state & 255 or plate in blocks
		_bit(_cell(plate), 1, 7 if down else 6, 6, 1 if down else 2, Neon.CYAN if down else Neon.AMBER)
		lamps.append([_cell(plate) + Vector2(0.5, 0.9), 1.2, Color(Neon.CYAN if down else Neon.AMBER, 0.3)])
	var open := not level.gates.is_empty() and level.gates_open(state)
	var shield := (state & 255) - level.width if level.carries_power_cell(state) and not level.tubes.is_empty() and not level.plates_down(state) else 0
	for gate in level.gates: # a laser beam from top to bottom, only a trace of it when open
		var at := _cell(gate)
		if open and not (gate < shield): # a coated block overhead stops it there
			_bit(at, 3.5, 0, 1, 8, Color(Neon.PINK, 0.2))
		else:
			var strength := 0.85 + 0.15 * sin(seconds * 14.0)
			_bit(at, 1, 0, 6, 8, Color("#ff2d55", 0.3 * strength))
			_bit(at, 2.5, 0, 3, 8, Color("#ff2d55", strength))
			_bit(at, 3.5, 0, 1, 8, Color("#fff0f4"))

	for switch in level.switches:
		var at := _cell(switch)
		_bit(at, 1, 6, 6, 2, Color("#be96ff"))
		for i in 3: # the lever leans the other way once the belts have stopped
			_bit(at, (2 + i) if not runs else (5 - i), 5 - i, 1, 1, Color.WHITE)
		_bit(at, 5 if not runs else 2, 2, 1, 1, Neon.CYAN if not runs else Neon.PINK)
	if level.socket:
		var lit := level.powered(state)
		var colour := Neon.CYAN if lit else Color("#ff6fc0")
		for part: Array in [[0, 7, 8, 1], [0, 4, 1, 3], [7, 4, 1, 3]]:
			_bit(_cell(level.socket), part[0], part[1], part[2], part[3], colour)
		if not lit:
			_bit(_cell(level.socket), 3, 2 + int(seconds * 2.0) % 2, 2, 2, Color(colour, 0.7)) # "put it here"

	for late: bool in [false, true]:
		# 0 and 1 solid, 2 gone, 3 about to come back
		var turn := (level.beat(state) + (2 if late else 0)) & 3
		for bridge in (level.late_bridges if late else level.bridges):
			var at := _cell(bridge)
			if turn < 2:
				var strength := 1.0 if turn == 0 else 0.55 + 0.25 * sin(seconds * 18.0) # flickers before it goes
				_bit(at, 0, 0, 8, 3, Color("#8a5cff", strength))
				_bit(at, 0, 0, 8, 1, Color(1, 1, 1, strength))
				lamps.append([at + Vector2(0.5, 0.2), 1.4, Color("#8a5cff", 0.4 * strength)])
			else:
				for x: int in [0, 3, 6]:
					_bit(at, x, 0, 2, 1, Color("#c8b0ff", 0.95 if turn == 3 else 0.3))


## Cracked floors, teleporters, springs, and the beam with what belongs to it.
func _draw_more_machinery() -> void:
	var seconds := Time.get_ticks_msec() / 1000.0
	var gone := level.broken(state)
	for i in level.cracked.size():
		var at := _cell(level.cracked[i])
		if gone & 1 << i:
			_bit(at, 0, 0, 1, 2, Color("#a678d8", 0.5)) # crumbs at the edges
			_bit(at, 7, 0, 1, 1, Color("#a678d8", 0.5))
			continue
		if level.cracked[i] == (state & 255) + level.width: # it will not hold much longer
			at.x += 0.03 * sin(seconds * 50.0)
		_bit(at, 0, 0, 8, 4, Color("#3b2160"))
		_bit(at, 0, 0, 8, 1, Color("#a678d8"))
		for crack: Array in [[2, 0, 1, 2], [3, 1, 1, 2], [2, 3, 1, 1], [5, 0, 1, 1], [6, 1, 1, 2]]:
			_bit(at, crack[0], crack[1], crack[2], crack[3], Color("#0a0320"))
		_bit(at, 1, 4, 2, 1, Color("#3b2160"))
		_bit(at, 4, 4, 3, 1, Color("#3b2160"))

	for portal in level.portals:
		var at := _cell(portal)
		_sprite(PORTAL, at, RING)
		var size := 1 + int(seconds * 4.0) % 3 # rings run inwards
		_bit(at, 1 + size, 1 + size, 6 - 2 * size, 6 - 2 * size, Color(RING, 0.35))
		lamps.append([at + Vector2(0.5, 0.5), 2.0 + 0.2 * sin(seconds * 3.0), Color(RING, 0.35)])

	for tube in level.tubes:
		var at := _cell(tube)
		_bit(at, 1, 7, 6, 1, Color(COATING, 0.8)) # a puddle
		for i in 3:
			var fall := fposmod(seconds * 1.3 + i / 3.0, 1.0)
			_bit(at, [3, 4, 3][i], -10 + fall * 17.0, 1, 2, Color(COATING, 0.9))
		_bit(at, 1, -16, 6, 4, Color("#7b6bb0"))
		_bit(at, 2, -12, 4, 2, Color("#a99ae0"))
		_bit(at, 2, -16, 1, 4, Color("#c9bdf5"))
		lamps.append([at + Vector2(0.5, 0.5), 1.5, Color(COATING, 0.2)])

	for spring in level.springs:
		var at := _cell(spring)
		var top := 3
		if route.size() and route_gap < 0 and moving < 0.5:
			top = 5 if moving < 0.25 else 0 # pressed down, then let go
		_bit(at, 1, top, 6, 1, SPRING)
		for y in range(top + 1, 7):
			_bit(at, 2 if (y - top) % 2 else 4, y, 2, 1, Color(SPRING, 0.75))
		_bit(at, 0, 7, 8, 1, Color("#7a9a3a"))
		lamps.append([at + Vector2(0.5, 0.7), 1.2, Color(SPRING, 0.25)])

	var on := level.lit(state)
	for emitter: int in level.emitters:
		var path := level.beam(emitter, state)
		for i in range(1, path.size()):
			var a := _cell(path[i - 1]) + Vector2(0.5, 0.5)
			var b := _cell(path[i]) + Vector2(0.5, 0.5)
			if i == path.size() - 1:
				b -= (b - a) * 0.5
			a = origin + a * tile
			b = origin + b * tile
			draw_line(a, b, Color(LIGHT, 0.25 + 0.05 * sin(seconds * 9.0)), tile * 0.26)
			draw_line(a, b, Color("#fffce0"), tile * 0.08)
			if i % 2:
				lamps.append([(b - origin) / tile, 1.3, Color(LIGHT, 0.2)])
		var at := _cell(emitter)
		_bit(at, 0, 0, 8, 8, Color("#8a6a1c"))
		_bit(at, 1, 1, 6, 6, Color("#2a1440"))
		_bit(at, 4 if level.emitters[emitter] > 0 else 0, 3, 4, 2, Color("#fffce0"))
	for receiver in level.receivers:
		var at := _cell(receiver)
		_bit(at, 0, 0, 8, 8, LIGHT if on else Color("#8a6a1c"))
		_bit(at, 1, 1, 6, 6, Color("#2a1440"))
		_bit(at, 2, 2, 4, 4, Color("#fffce0") if on else Color("#5e4818"))
		_bit(at, 3, 7, 2, 1, Color("#fffce0")) # the light goes in here
		if on:
			lamps.append([at + Vector2(0.5, 0.5), 2.4, Color(LIGHT, 0.5)])
	for bridge in level.light_bridges:
		var at := _cell(bridge)
		if on:
			_bit(at, 0, 0, 8, 3, Color(LIGHT, 0.6))
			_bit(at, 0, 0, 8, 1, Color("#fffce0"))
			lamps.append([at + Vector2(0.5, 0.2), 1.4, Color(LIGHT, 0.35)])
		else:
			for x: int in [0, 3, 6]:
				_bit(at, x, 0, 2, 1, Color(LIGHT, 0.4))


func _draw_level(with_player := true) -> void:
	lamps.clear()
	lamps.append([_cell(level.door) + Vector2(0.5, 0.5), 3.2 + 0.25 * sin(Time.get_ticks_msec() / 450.0), Color("#ffb45c", 0.5 if level.powered(state) else 0.06)])
	var bricks: Color = Shift.ROOMS[room].bricks if room >= 0 else Neon.PINK
	var mortar: Color = Shift.ROOMS[room].mortar if room >= 0 else Color("#1c0840")
	for cell in level.walls.size():
		if _is_ground(cell) and not (level.belts.has(cell) or level.emitters.has(cell) or cell in level.cracked or cell in level.receivers):
			_sprite(WALL, _cell(cell), bricks, mortar)

	_draw_machinery()
	_draw_more_machinery()
	_sprite(DOOR, _cell(level.door), Color("#ffe27a") if level.powered(state) else Color("#77668f"), Color("#5a1260") if level.powered(state) else Color("#1a0d30"))

	var from := _cell(before & 255)
	var to := _cell(state & 255)
	var t := moving
	# Walking off a ledge goes sideways first, then down; climbing goes up first
	var sideways := t
	var upright := t
	if to.y > from.y:
		sideways = minf(1.0, t * 2.0)
		upright = maxf(0.0, t * 2.0 - 1.0)
	elif to.y < from.y:
		sideways = maxf(0.0, t * 2.0 - 1.0)
		upright = minf(1.0, t * 2.0)
	var at := Vector2(lerpf(from.x, to.x, sideways), lerpf(from.y, to.y, upright))
	if not route.is_empty():
		var part := mini(int(t * (route.size() - 1)), route.size() - 2)
		var along := t * (route.size() - 1) - part
		at = route[part].lerp(route[part + 1], along if part != route_gap else roundf(along))

	var carried := at + Vector2.UP
	var show_carried := state & BlockLevel.CARRYING != 0
	var power := level.carries_power_cell(state)
	for pair: Array in change.pairs: # blocks ride sideways first, then fall
		var block_from := _cell(pair[0])
		var block_to := _cell(pair[1])
		var spot := block_to
		if pair[0] != pair[1]:
			var both := block_from.x != block_to.x and block_from.y != block_to.y
			spot.x = lerpf(block_from.x, block_to.x, minf(1.0, t * 2.0) if both else t)
			spot.y = lerpf(block_from.y, block_to.y, maxf(0.0, t * 2.0 - 1.0) if both else t)
			if absf(block_from.x - block_to.x) > 1.0: # through a teleporter
				spot = block_from if t < 0.5 else block_to
		if room == 1 and arrived < sent and pair[1] % level.width == Shift.CHUTE: # still on its way down
			var order := roundi(_floor_row(Shift.CHUTE) - spot.y)
			var fallen := clampf(arrived - order, 0.0, 1.0)
			spot.y = lerpf(0.0, spot.y, fallen * fallen)
		_draw_block(spot, level.has_cell and pair[1] == level.power_cell(state))
	for block: int in change.burned:
		if t < 1.0: # white-hot, then gone
			_sprite(BLOCK, _cell(block), Color(1, 0.9, 0.9, 1.0 - t), Color(1, 0.3, 0.4, 0.8 * (1.0 - t)))
	for block: int in change.sent:
		if t < 1.0:
			var hatch := _cell(level.chutes[0])
			_draw_block(_swing(at if block == 0 else _cell(block) + Vector2.DOWN, hatch, t))
	if room >= 0:
		_draw_chute()
	if change.dropped: # over first, then down
		var spot := _cell(change.dropped)
		if change.dropped in level.portals and absf(spot.x - to.x) != 1.0: # in here, out over there
			var entrance := _cell(level.portals[1 - level.portals.find(change.dropped)])
			carried = _swing(at, entrance, t / 0.7) if t < 0.7 else spot
		else:
			carried = _swing(at, spot, t)
		show_carried = true
		power = level.has_cell and change.dropped == level.power_cell(state)
	elif change.lifted:
		carried = _swing(at, _cell(change.lifted), 1.0 - t)
	if show_carried:
		_draw_block(carried, power)
	if not with_player:
		return
	# A dark outline keeps the player clear against the bright sun
	var left := state & BlockLevel.FACING_RIGHT == 0
	for side: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		_sprite(PLAYER, at + side * 2.0 / tile, Color("#12062e"), Color.TRANSPARENT, left)
	_sprite(PLAYER, at, Color.WHITE, Color.TRANSPARENT, left)


## The row just above the ground in this column.
func _floor_row(x: int) -> int:
	var y := level.height - 1
	while level.walls[y * level.width + x]:
		y -= 1
	return y


func _swing(player: Vector2, spot: Vector2, amount: float) -> Vector2:
	return Vector2(
		lerpf(player.x, spot.x, minf(1.0, amount * 2.0)),
		lerpf(player.y - 1.0, spot.y, maxf(0.0, amount * 2.0 - 1.0))
	)


## Leaves out the ceiling and the side walls above the ground, so the sky shows.
func _is_ground(cell: int) -> bool:
	if room >= 0: # these have a roof
		return level.walls[cell] != 0
	if cell < level.width:
		return false
	var x := cell % level.width
	if x == 0:
		return level.walls[cell + 1] != 0
	if x == level.width - 1:
		return level.walls[cell - 1] != 0
	return level.walls[cell] != 0


func _draw_header() -> void:
	Neon.panel(hud, Rect2(42, 20, 1016, 76))
	var endless_number := number - Levels.ALL.size()
	var title := "Endless level %d" % endless_number if endless_number > 0 else "Level %d of %d" % [number, Levels.ALL.size()]
	if room >= 0:
		title = "Linked room %d of 2" % (room + 1)
	_text(Vector2(330, 56), title, 19, Neon.TEXT, HORIZONTAL_ALIGNMENT_CENTER, 220)
	var place: String = Shift.ROOMS[room].name if room >= 0 else Levels.ALL[number - 1].chapter if endless_number <= 0 else weather
	_text(Vector2(330, 78), "%s, %s" % [place, hour], 15, Neon.MUTED, HORIZONTAL_ALIGNMENT_CENTER, 220)
	_text(Vector2(545, 65), _clock(play_time), 18, Neon.AMBER, HORIZONTAL_ALIGNMENT_RIGHT, 75)
	_text(Vector2(625, 65), "%d moves" % history.size(), 18, Neon.CYAN, HORIZONTAL_ALIGNMENT_RIGHT, 115)
	# Like the calculator's buttons: violet normally, pink when switched on
	Neon.button(hud, font, AUTOPILOT_BUTTON, "Full speed" if racing else "Autopilot on" if zen else "Autopilot off", 16, zen)
	Neon.button(hud, font, MENU_BUTTON, "Menu (Esc)", 16, false)


func _clock(seconds: float) -> String:
	@warning_ignore("integer_division")
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]


func _draw_status() -> void:
	Neon.panel(hud, Rect2(42, 580, 1016, 80))
	var warn := notice != "" and not zen
	var race_text := "Full speed: %d moves a second. %d levels solved in %d moves." % [race_speed, race_levels, race_moves]
	_text(Vector2(68, 608), notice if warn else race_text if racing and not waiting_for else status_text, 18, Neon.AMBER if warn else Neon.TEXT, HORIZONTAL_ALIGNMENT_LEFT, 960)
	if room < 0 and best.has(number) and not warn:
		_text(Vector2(760, 608), "Your best: %d moves, %s" % [best[number].moves, _clock(best[number].time)], 16, Neon.AMBER, HORIZONTAL_ALIGNMENT_RIGHT, 272)
	if zen:
		_text(Vector2(68, 641), "F changes the speed. Any other key lets you take over.", 15, Neon.MUTED)
		return
	var x := 68.0
	for key: Array in [["← →", "walk"], ["↑", "climb"], ["↓ / Space", "lift, drop"], ["U", "undo"], ["R", "restart"], ["N", "next"], ["P", "back"], ["Z", "autopilot"]]:
		x = _draw_hint(x, key[0], key[1])
	if level.can_wait:
		_draw_hint(x, "X", "wait")


func _draw_hint(x: float, key: String, action: String) -> float:
	var key_width := _text_width(key, 15) + 18.0
	Neon.button(hud, font, Rect2(x, 622, key_width, 26), key, 15, false)
	_text(Vector2(x + key_width + 7.0, 640), action, 15, Neon.MUTED)
	return x + key_width + 7.0 + _text_width(action, 15) + 22.0


func _text_width(text: String, size: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


func _text(at: Vector2, text: String, size: int, colour: Color, alignment := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	hud.draw_string(font, at, text, alignment, width, size, colour)
