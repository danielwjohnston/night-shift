extends RefCounted
## The calculator's colours, panels and buttons, shared by the game and its menu.

const PINK := Color("#ff3fa4")
const CYAN := Color("#5cf2ff")
const AMBER := Color("#ffb45c")
const TEXT := Color("#f5eaff")
const MUTED := Color("#c9b5ea")

static var box := StyleBoxFlat.new()


static func button(canvas: CanvasItem, font: Font, rect: Rect2, text: String, size: int, lit: bool) -> void:
	box.bg_color = Color("#5a1260") if lit else Color("#2a1458")
	box.border_color = Color(PINK, 0.65) if lit else Color("#be96ff", 0.35)
	box.set_border_width_all(1)
	box.set_corner_radius_all(8)
	box.shadow_size = 0
	canvas.draw_style_box(box, rect)
	var baseline := rect.get_center().y + (font.get_ascent(size) - font.get_descent(size)) / 2.0
	canvas.draw_string(font, Vector2(rect.position.x, baseline), text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, size, Color("#ffa6d8") if lit else TEXT)


## The calculator's case: dark violet, a neon edge from cyan to amber, and a pink glow.
static func panel(canvas: CanvasItem, rect: Rect2) -> void:
	box.bg_color = Color("#120730")
	box.set_border_width_all(0)
	box.set_corner_radius_all(18)
	box.shadow_color = Color(PINK, 0.3)
	box.shadow_size = 14
	canvas.draw_style_box(box, rect)

	var points := PackedVector2Array()
	var inner := rect.grow(-18.0)
	for corner in 4:
		var centre: Vector2 = [inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y)][corner]
		for i in 9:
			points.append(centre + Vector2(-18, 0).rotated((corner + i / 8.0) * PI / 2.0))
		if corner % 2 == 0: # points along the long sides, so that the colours can change there
			var to := inner.end.x if corner == 0 else inner.position.x
			for i in range(1, 24):
				points.append(Vector2(lerpf(centre.x, to, i / 24.0), rect.position.y if corner == 0 else rect.end.y))
	points.append(points[0])
	var colours := PackedColorArray()
	for point in points:
		var along := (point.x - rect.position.x) / rect.size.x
		if along < 0.35:
			colours.append(CYAN.lerp(Color("#8a5cff"), along / 0.35))
		elif along < 0.68:
			colours.append(Color("#8a5cff").lerp(PINK, (along - 0.35) / 0.33))
		else:
			colours.append(PINK.lerp(AMBER, (along - 0.68) / 0.32))
	canvas.draw_polyline_colors(points, colours, 2.0, true)
