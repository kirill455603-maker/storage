extends Control

# All coordinates are in the 720 × 1280 design space.
const INK := Color("#102534")
const PAPER := Color("#fff4d9")
const MUTED := Color("#aac5ce")
const MINT := Color("#66f2bd")
const GOLD := Color("#ffcd68")
const PAINT := [Color("#ff8969"), Color("#61ccf7"), Color("#ffd45e")]
const PIGMENT := [Color("#be4b42"), Color("#247aa5"), Color("#c38324")]

var bold := FontVariation.new()


func _ready() -> void:
	bold.base_font = ThemeDB.fallback_font
	bold.variation_embolden = 0.65


func origin() -> Vector2:
	return ((size - Vector2(720, 1280)) / 2).floor()


func panel(rect: Rect2, color: Color, radius: int, edge := Color.TRANSPARENT, width := 0) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.set_border_width_all(width)
	box.border_color = edge
	draw_style_box(box, rect)


func label_at(value: String, x: float, y: float, pixels: int, color: Color,
		center_width := 0.0, heavy := true) -> void:
	var font: Font = bold if heavy else ThemeDB.fallback_font
	var start := x
	if center_width > 0:
		start += (center_width - font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x) / 2
	draw_string(font, Vector2(roundf(start), y), value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, color)


func tick(at: Vector2, color: Color, scale_factor := 1.0) -> void:
	draw_polyline(PackedVector2Array([at + Vector2(-11, 0) * scale_factor,
			at + Vector2(-3, 8) * scale_factor, at + Vector2(12, -9) * scale_factor]),
			color, 5 * scale_factor, true)


func symbol(kind: int, at: Vector2, factor := 1.0) -> void:
	draw_set_transform(origin() + at, 0, Vector2.ONE * factor)
	match kind:
		0: # Sneaker
			var shoe := PackedVector2Array([Vector2(-36, 16), Vector2(-34, -19),
					Vector2(-23, -22), Vector2(-16, -12), Vector2(-7, -13),
					Vector2(-2, -22), Vector2(17, -4), Vector2(31, 1),
					Vector2(36, 10), Vector2(36, 17), Vector2(-36, 17)])
			draw_colored_polygon(shoe, Color.WHITE)
			draw_polyline(shoe, INK, 4, true)
			draw_line(Vector2(-35, 8), Vector2(34, 8), INK, 4, true)
			for i in 3:
				var p := Vector2(-6 + i * 7, -15 + i * 6)
				draw_line(p, p + Vector2(-6, 8), INK, 3.5, true)
		1: # Mug on a saucer
			draw_arc(Vector2(19, -4), 12, -PI / 2, PI / 2, 20, INK, 10, true)
			draw_arc(Vector2(19, -4), 12, -PI / 2, PI / 2, 20, Color.WHITE, 4, true)
			panel(Rect2(-29, -23, 50, 44), Color.WHITE, 10, INK, 4)
			draw_line(Vector2(-26, -13), Vector2(18, -13), INK, 4)
			panel(Rect2(-35, 18, 63, 6), INK, 3)
			draw_circle(Vector2(-4, 2), 7, PAINT[1])
		2: # Open book
			for side in [-1, 1]:
				var page := PackedVector2Array([Vector2(0, -17), Vector2(11 * side, -23),
						Vector2(33 * side, -23), Vector2(33 * side, 17),
						Vector2(12 * side, 17), Vector2(0, 23), Vector2(0, -17)])
				draw_colored_polygon(page, Color.WHITE)
				draw_polyline(page, INK, 4, true)
				for y in [-9, 0, 9]:
					draw_line(Vector2(8 * side, y), Vector2(25 * side, y - 3), INK, 3, true)
	draw_set_transform(origin())


func crate(kind: int, center: Vector2, marked := false) -> void:
	var face := Rect2(center - Vector2(54, 57), Vector2(108, 104))
	panel(Rect2(face.position + Vector2(0, 6), face.size + Vector2(0, 6)), INK, 16)
	panel(Rect2(face.position + Vector2(0, 3), face.size + Vector2(0, 6)), PIGMENT[kind], 16)
	panel(face, PAINT[kind], 16, PAINT[kind].lightened(0.35), 3)
	for x in [-42, 42]:
		for y in [-43, 33]:
			draw_circle(center + Vector2(x, y), 3, PIGMENT[kind])
	panel(Rect2(center + Vector2(-14, -56), Vector2(28, 15)), Color(1, 1, 1, 0.45), 2)
	panel(Rect2(center + Vector2(-14, 33), Vector2(28, 13)), Color(1, 1, 1, 0.35), 2)
	symbol(kind, center + Vector2(0, -4))
	if marked:
		panel(Rect2(center - Vector2(60, 62), Vector2(120, 124)), Color.TRANSPARENT, 20, MINT, 6)
		var badge := center + Vector2(41, -42)
		draw_circle(badge, 20, INK)
		draw_circle(badge, 17, MINT)
		tick(badge, INK, 0.85)


func truck(at: Vector2, color: Color, ground: Color) -> void:
	panel(Rect2(at + Vector2(-32, -20), Vector2(41, 32)), color, 5)
	panel(Rect2(at + Vector2(12, -10), Vector2(20, 22)), color, 4)
	panel(Rect2(at + Vector2(15, -6), Vector2(12, 9)), ground, 2)
	for x in [-19, 20]:
		draw_circle(at + Vector2(x, 13), 10, ground)
		draw_circle(at + Vector2(x, 13), 7, color)


func star(pos: Vector2, radius: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 10:
		var length := radius if i % 2 == 0 else radius * 0.49
		points.append(pos + Vector2.UP.rotated(i * PI / 5) * length)
	draw_colored_polygon(points, color)


func guide_arrow(start: Vector2, end: Vector2) -> void:
	var axis := start.direction_to(end)
	var tip := end - axis * 14
	var tail := start + axis * 18
	var base := tip - axis * 24
	for color in [INK, GOLD]:
		var width := 18 if color == INK else 9
		draw_line(tail, tip, color, width, true)
		for side in [-1, 1]:
			draw_line(tip, base + axis.orthogonal() * side * 19, color, width, true)
