extends Node2D
## Sparks, dust and coloured light. Everything here is added on top of the picture, like real light.

const Neon := preload("res://Neon.gd")

var game: Node2D # Main.gd
var particles: Array[Dictionary] = []
var light := GradientTexture2D.new()


func _ready() -> void:
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.add_point(0.4, Color(1, 1, 1, 0.35))
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0))
	light.gradient = fade
	light.fill = GradientTexture2D.FILL_RADIAL
	light.fill_from = Vector2(0.5, 0.5)
	light.fill_to = Vector2(1.0, 0.5)
	light.width = 128
	light.height = 128


func clear() -> void:
	particles.clear()


## A block or the player landing on the cell at `at` (in cells).
func dust(at: Vector2, delay: float, strength := 1.0) -> void:
	for i in _amount(16 * strength):
		var side := 1.0 if i % 2 else -1.0
		_add(at + Vector2(0.5 + side * randf_range(0.1, 0.5), 0.97), Vector2(side * randf_range(0.6, 3.2), randf_range(-1.6, -0.1)) * strength, 2.5, randf_range(0.25, 0.55), Color("#c77dff"), delay)


func sparks(at: Vector2) -> void:
	for i in _amount(18):
		_add(at + Vector2(randf(), randf()), Vector2(randf_range(-1.6, 1.6), randf_range(-3.4, -0.6)), 4.0, randf_range(0.3, 0.6), Neon.CYAN)


func celebrate(at: Vector2) -> void:
	var colours := [Neon.CYAN, Neon.PINK, Neon.AMBER, Color.WHITE]
	for i in _amount(130):
		var out := Vector2.from_angle(randf_range(-PI, 0.0)) * randf_range(2.0, 9.5)
		_add(at + Vector2(0.5, 0.5), out, 7.0, randf_range(0.7, 1.6), colours[i % 4])


func _amount(high: float) -> int:
	return roundi(high * [0.0, 0.5, 1.0][game.settings.graphics])


func _add(at: Vector2, speed: Vector2, gravity: float, life: float, colour: Color, delay := 0.0) -> void:
	particles.append({"at": at, "speed": speed, "gravity": gravity, "life": life, "age": -delay, "colour": colour})


func advance(delta: float) -> void:
	for particle in particles:
		particle.age += delta
		if particle.age > 0.0:
			particle.speed.y += particle.gravity * delta
			particle.at += particle.speed * delta
	particles = particles.filter(func(particle: Dictionary) -> bool: return particle.age < particle.life)
	queue_redraw()


func _draw() -> void:
	if game.settings.graphics == 0:
		return
	var tile: float = game.tile
	if game.settings.graphics == 2:
		for lamp: Array in game.lamps: # [centre in cells, reach in cells, colour]
			var reach: float = lamp[1] * tile
			draw_texture_rect(light, Rect2(game.origin + lamp[0] * tile - Vector2(reach, reach), Vector2(reach, reach) * 2.0), false, lamp[2])
	if game.weather in ["Rain", "Storm"]:
		var size: Vector2 = Vector2(1100, 680) + game.margin * 2.0
		var seconds := Time.get_ticks_msec() / 1000.0
		for i in _amount(230 if game.weather == "Storm" else 150):
			# Each drop follows its own fixed path, so nothing needs to be remembered
			var speed := 620.0 + fposmod(i * 97.0, 260.0)
			var fall := fposmod(i * 173.3 + seconds * speed, size.y + 40.0)
			var x := fposmod(i * 211.7 - fall * 0.16, size.x)
			var drop: Vector2 = Vector2(x, fall - 30.0) - game.margin
			draw_line(drop, drop + Vector2(-0.16, 1.0) * speed * 0.03, Color("#8fdcff", 0.22), 1.3)
	var pixel := tile / 8.0
	for particle in particles:
		if particle.age > 0.0:
			var left: float = 1.0 - particle.age / particle.life
			var size := pixel * (0.5 + 0.6 * left)
			draw_rect(Rect2(game.origin + particle.at * tile - Vector2(size, size) / 2.0, Vector2(size, size)), Color(particle.colour, left))