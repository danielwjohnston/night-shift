extends Node2D
## The pause menu, with pages for choosing a level, settings and controls.
## Works with the keyboard, the mouse and a controller.

const Neon := preload("res://Neon.gd")
const Settings := preload("res://Settings.gd")
const Levels := preload("res://Levels.gd")

const ROW := 46.0
const CONTROLS := [
	["Walk", "← →  or  A D", "Left stick or D-pad"],
	["Climb", "↑  or  W", "Up"],
	["Lift or drop a block", "↓  S  E  or  Space", "A  or  Down"],
	["Wait a beat", "X", "X"],
	["Undo", "U  or  Backspace", "B"],
	["Restart the level", "R", "Y"],
	["Next, previous level", "N,  P", "RB,  LB"],
	["Autopilot", "Z", "Back"],
	["Autopilot at full speed", "F", ""],
	["Menu", "Esc", "Start"],
	["Full screen", "F11  or  Alt + Enter", ""],
	["FPS counter", "F3", ""],
]

var game: Node2D # Main.gd
var page := "pause"
var selected := 0


func open() -> void:
	visible = true
	_show("pause")


func close() -> void:
	visible = false


func _show(new_page: String, row := 0) -> void:
	page = new_page
	selected = row
	queue_redraw()


## Each item has a text and an "act" to run; settings have a "value" and a "change" instead.
func _items() -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	var settings: Settings = game.settings
	match page:
		"pause":
			items = [
				{"text": "Resume", "act": close},
				{"text": "Restart level", "act": func() -> void: close(); game.restart_level()},
				{"text": "Choose a level", "act": _show.bind("levels")},
				{"text": "Settings", "act": _show.bind("settings")},
				{"text": "Controls", "act": _show.bind("controls")},
				{"text": "Linked rooms (test)", "act": func() -> void: close(); game.zen = false; game.open_room(0)},
				{"text": "Quit", "act": func() -> void: get_tree().quit()},
			]
		"settings":
			items = [
				{"text": "Full screen", "value": _on_off(settings.fullscreen), "change": func(_by: int) -> void: settings.fullscreen = not settings.fullscreen},
				{"text": "VSync", "value": _on_off(settings.vsync), "change": func(_by: int) -> void: settings.vsync = not settings.vsync},
				{"text": "FPS limit", "value": str(settings.fps_limit) if settings.fps_limit else "None", "change": func(by: int) -> void:
					var limits := Settings.FPS_LIMITS
					settings.fps_limit = limits[posmod(limits.find(settings.fps_limit) + by, limits.size())]},
				{"text": "Show FPS", "value": _on_off(settings.show_fps), "change": func(_by: int) -> void: settings.show_fps = not settings.show_fps},
				{"text": "Graphics", "value": ["Low", "Medium", "High"][settings.graphics], "change": func(by: int) -> void: settings.graphics = posmod(settings.graphics + by, 3)},
				{"text": "CRT screen", "value": _on_off(settings.crt), "change": func(_by: int) -> void: settings.crt = not settings.crt},
				{"text": "Sound effects", "value": "%d%%" % settings.sound, "change": func(by: int) -> void: settings.sound = clampi(settings.sound + by * 10, 0, 100)},
				{"text": "Music", "value": "%d%%" % settings.music, "change": func(by: int) -> void: settings.music = clampi(settings.music + by * 10, 0, 100)},
				{"text": "Warn when stuck", "value": _on_off(settings.warnings), "change": func(_by: int) -> void: settings.warnings = not settings.warnings},
				{"text": "Autopilot speed", "value": "Full" if settings.full_speed else "Normal", "change": func(_by: int) -> void: settings.full_speed = not settings.full_speed},
			]
		"levels":
			for number in range(1, Levels.ALL.size() + 1):
				items.append({"text": "%d  %s" % [number, Levels.ALL[number - 1].chapter], "number": number, "act": _play.bind(number)})
			var latest: int = game.latest_endless()
			items.append({"text": "Endless %d" % (latest - Levels.ALL.size()), "number": latest, "act": _play.bind(latest)})
	if page != "pause":
		items.append({"text": "Back", "act": _back})
	return items


func _on_off(value: bool) -> String:
	return "On" if value else "Off"


func _play(number: int) -> void:
	close()
	game.zen = false # you chose it, so you play it
	game.go_to(number)


func _back() -> void:
	if page == "pause":
		close()
	else:
		_show("pause", {"levels": 2, "settings": 3, "controls": 4}[page])


func command(name: String) -> void:
	var items := _items()
	match name:
		"up":
			selected = posmod(selected - 1, items.size())
		"down":
			selected = posmod(selected + 1, items.size())
		"left", "right":
			if page == "levels": # six columns
				selected = clampi(selected + (7 if name == "right" else -7), 0, items.size() - 1)
			elif items[selected].has("change"):
				_change(items[selected], 1 if name == "right" else -1)
			else:
				return
		"accept", "use":
			if items[selected].has("change"):
				_change(items[selected], 1)
			else:
				items[selected].act.call()
		"menu", "back", "undo":
			_back()
		_:
			return
	game.sound.play("menu")
	queue_redraw()


func _change(item: Dictionary, by: int) -> void:
	item.change.call(by)
	game.settings_changed()


func point_at(at: Vector2, clicked: bool) -> void:
	var items := _items()
	for i in items.size():
		var rect := _item_rect(i, items.size())
		if not rect.has_point(at):
			continue
		if selected != i:
			selected = i
			queue_redraw()
		if clicked:
			if items[i].has("change") and at.x < rect.position.x + rect.size.x * 0.72 and at.x > rect.get_center().x:
				command("left") # the arrow before the value
			else:
				command("accept")
		return


func _panel_rect() -> Rect2:
	var size: Vector2 = {
		"pause": Vector2(420, 446), "settings": Vector2(560, 622),
		"levels": Vector2(1000, 518), "controls": Vector2(800, 584),
	}[page]
	return Rect2(Vector2(550, 340) - size / 2.0, size)


func _item_rect(index: int, count: int) -> Rect2:
	var panel := _panel_rect().grow_individual(-30, -84, -30, -24)
	if page == "controls" or (page == "levels" and index == count - 1): # only "Back", at the bottom
		return Rect2(panel.position.x, panel.end.y - 38, panel.size.x, 38)
	if page == "levels":
		@warning_ignore("integer_division")
		var column := index / 7
		var width := (panel.size.x - 40) / 6.0
		return Rect2(panel.position.x + column * (width + 8), panel.position.y + (index % 7) * ROW, width, 38)
	return Rect2(panel.position.x, panel.position.y + index * ROW, panel.size.x, 38)


func _draw() -> void:
	var font: Font = game.font
	draw_rect(Rect2(-game.margin, Vector2(1100, 680) + game.margin * 2.0), Color("#0a0320", 0.75))
	var panel := _panel_rect()
	Neon.panel(self, panel)
	var title: String = {"pause": "Paused", "levels": "Choose a level", "settings": "Settings", "controls": "Controls"}[page]
	draw_string(font, panel.position + Vector2(0, 54), title, HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 28, Neon.CYAN)

	if page == "controls":
		var y := panel.position.y + 96
		for x: Array in [[300, "Keyboard"], [540, "Controller"]]:
			draw_string(font, Vector2(panel.position.x + x[0], y), x[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#ff9fd2"))
		for line: Array in CONTROLS:
			y += 33
			for i in 3:
				draw_string(font, Vector2(panel.position.x + [40, 300, 540][i], y), line[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Neon.TEXT if i else Neon.MUTED)

	if page == "levels":
		draw_string(font, panel.position + Vector2(0, 432), "The numbers on the right are your best moves, blue when nobody could do better.", HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 15, Neon.MUTED)

	var items := _items()
	for i in items.size():
		var item := items[i]
		var rect := _item_rect(i, items.size())
		var lit := i == selected
		if not item.has("value") and not item.has("number"):
			Neon.button(self, font, rect, item.text, 18, lit)
			continue
		Neon.button(self, font, rect, "", 18, lit)
		var colour := Color("#ffa6d8") if lit else Neon.TEXT
		draw_string(font, rect.position + Vector2(12 if item.has("number") else 16, 25), item.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17 if item.has("number") else 18, colour)
		if item.has("value"):
			var half := rect.size.x / 2.0
			draw_string(font, rect.position + Vector2(half, 25), "‹   %s   ›" % item.value, HORIZONTAL_ALIGNMENT_CENTER, half, 18, Neon.CYAN)
		else:
			var best: Dictionary = game.best.get(item.number, {})
			if not best.is_empty():
				var perfect: bool = item.number <= Levels.ALL.size() and best.moves <= Levels.ALL[item.number - 1].fewest
				draw_string(font, rect.position + Vector2(0, 25), str(best.moves), HORIZONTAL_ALIGNMENT_RIGHT, rect.size.x - 14, 16, Neon.CYAN if perfect else Neon.AMBER)