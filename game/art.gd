extends Control

# All coordinates are in the 720 × 1280 design space.
const INK := Color("#102534")
const PAPER := Color("#fff4d9")
const MUTED := Color("#aac5ce")
const MINT := Color("#66f2bd")
const GOLD := Color("#ffcd68")
const PAINT := [Color("#ff8969"), Color("#61ccf7"), Color("#ffd45e"), Color("#b799ff"), Color("#76dc92"), Color("#ff90bf")]
const PIGMENT := [Color("#be4b42"), Color("#247aa5"), Color("#c38324"), Color("#7648b2"), Color("#238554"), Color("#bf497c")]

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
		var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
		if width > center_width - 8:
			pixels = maxi(14, floori(pixels * (center_width - 8) / width))
			width = font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
		start += (center_width - width) / 2
	draw_string(font, Vector2(roundf(start), y), value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, color)


func tick(at: Vector2, color: Color, scale_factor := 1.0) -> void:
	draw_polyline(PackedVector2Array([at + Vector2(-11, 0) * scale_factor,
			at + Vector2(-3, 8) * scale_factor, at + Vector2(12, -9) * scale_factor]),
			color, 5 * scale_factor, true)


const GOODS := preload("res://game/goods.webp")


func symbol(kind: int, at: Vector2, factor := 1.0) -> void:
	var size := Vector2.ONE * 83 * factor
	var tile := Vector2(kind % 3, floori(kind / 3.0)) * 192
	draw_texture_rect_region(GOODS, Rect2(at - size / 2, size), Rect2(tile, Vector2.ONE * 192))


func crate(kind: int, center: Vector2, marked := false) -> void:
	var face := Rect2(center - Vector2(54, 57), Vector2(108, 104))
	for blur in [5, 9]:
		panel(Rect2(face.position + Vector2(0, 10), face.size).grow(blur), Color(0,0,0,0.08), 22)
	panel(Rect2(face.position + Vector2(-4, 9), face.size + Vector2(8, 8)), Color(0, 0, 0, 0.26), 20)
	if marked:
		panel(face.grow(11), Color(0.25, 1, 0.76, 0.25), 22)
	panel(Rect2(face.position + Vector2(0, 6), face.size + Vector2(0, 6)), INK, 16)
	panel(Rect2(face.position + Vector2(0, 3), face.size + Vector2(0, 6)), PIGMENT[kind], 16)
	panel(face, PAINT[kind], 16, PAINT[kind].lightened(0.35), 3)
	panel(face.grow(-8), Color(1, 1, 1, 0.07), 11, Color(0, 0, 0, 0.08), 2)
	for side in [-1, 1]:
		var edge := center + Vector2(48 * side, 0)
		draw_line(edge - Vector2(0, 36), edge + Vector2(0, 33), Color(1, 1, 1, 0.23), 3)
		for y in [-31, 25]:
			var p := center + Vector2(side * 40, y)
			draw_line(p, p + Vector2(-side * 9, 0), PIGMENT[kind], 2)
	draw_circle(center + Vector2(0, -3), 34, Color(1, 1, 1, 0.13))
	panel(Rect2(center + Vector2(-44, -49), Vector2(88, 10)), Color(1, 1, 1, 0.21), 5)
	draw_line(center + Vector2(-40, 39), center + Vector2(40, 39), Color(0, 0, 0, 0.09), 3)
	for x in [-37, 37]:
		panel(Rect2(center + Vector2(x - 6, 48), Vector2(12, 6)), Color(0, 0, 0, 0.2), 2)
	for x in [-42, 42]:
		for y in [-43, 33]:
			draw_circle(center + Vector2(x, y), 3, PIGMENT[kind])
	panel(Rect2(center + Vector2(-14, -56), Vector2(28, 15)), Color(1, 1, 1, 0.45), 2)
	panel(Rect2(center + Vector2(-14, 33), Vector2(28, 13)), Color(1, 1, 1, 0.35), 2)
	symbol(kind, center + Vector2(0, -4))
	if marked:
		panel(Rect2(center - Vector2(60, 62), Vector2(120, 124)), Color.TRANSPARENT, 20, MINT, 6)
		var badge := center + Vector2(41, -42)
		draw_circle(badge, 23, INK)
		draw_circle(badge, 19, MINT)
		tick(badge, INK, 1.0)


func truck(at: Vector2, color: Color, ground: Color) -> void:
	panel(Rect2(at + Vector2(-34, -22), Vector2(45, 37)), INK, 6)
	panel(Rect2(at + Vector2(-32, -20), Vector2(41, 32)), color, 5)
	panel(Rect2(at + Vector2(12, -10), Vector2(20, 22)), color, 4)
	panel(Rect2(at + Vector2(15, -6), Vector2(12, 9)), ground, 2)
	for x in [-19, 20]:
		draw_circle(at + Vector2(x, 13), 10, ground)
		draw_circle(at + Vector2(x, 13), 7, color)
		draw_circle(at + Vector2(x, 13), 4, ground)
	panel(Rect2(at + Vector2(-28,-18), Vector2(33,3)), Color(1,1,1,0.45), 1)
	draw_line(at + Vector2(17,-4), at + Vector2(22,-4), PAPER, 2)
	draw_circle(at + Vector2(30,6), 2, GOLD)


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


func coin(pos: Vector2, radius: float) -> void:
	draw_circle(pos + Vector2(0, radius * 0.13), radius, Color("#965322"))
	draw_circle(pos, radius, Color("#fff1ab"))
	draw_circle(pos, radius * 0.86, Color("#ffbc35"))
	draw_circle(pos, radius * 0.68, Color("#e99320"))
	star(pos, radius * 0.63, Color("#fff4b6"))


func background(gold_theme: bool, theme: Array) -> void:
	var top := Color("#572f40") if gold_theme else Color(theme[2])
	var bottom := Color("#251a30") if gold_theme else Color(theme[3])
	for i in 48:
		var h := size.y / 48.0
		draw_rect(Rect2(0, i * h, size.x, h + 1), top.lerp(bottom, i / 47.0))
	for x in [9.0, size.x - 9.0]:
		draw_line(Vector2(x, 0), Vector2(x, size.y), Color(1, 1, 1, 0.05), 4)
		for y in range(32, int(size.y), 68):
			draw_circle(Vector2(x, y), 3, Color(1, 1, 1, 0.12))


func dispatch_effect(cargo: Array, t: float, paint := MINT, streak_color := MINT) -> void:
	# Boxes lift off in sequence, converge at the truck, then leave the dock.
	var stop := Vector2(360 + 500 * pow(maxf(0, (t - 0.62) / 0.38), 2), 636)
	for i in cargo.size():
		var progress := clampf((t - i * 0.016) / 0.45, 0, 1)
		if progress >= 1:
			continue
		var p: Vector2 = cargo[i][0].lerp(stop, progress)
		p.y -= sin(progress * PI) * 116
		var scale_factor := 1.0 - progress * 0.7
		var kind: int = cargo[i][1]
		var side := 100 * scale_factor
		panel(Rect2(p - Vector2.ONE * side / 2, Vector2.ONE * side), PAINT[kind], 14, INK, 3)
		symbol(kind, p, scale_factor)
	if t > 0.34:
		for i in 7:
			var trail := stop + Vector2(-76 - fmod(i * 43 + t * 215, 210.0), i * 10 - 30)
			draw_line(trail, trail + Vector2(36, 0), Color(streak_color, 0.42), 4, true)
		for i in 3:
			var p := stop + Vector2(-60, i * 13 - 15)
			draw_line(p, p - Vector2(40 + i * 9, 0), streak_color, 5, true)
		var zoom := 1.0 + 1.25 * smoothstep(0.34, 0.55, t)
		stop.y -= 4 * sin(t * TAU * 4)
		draw_set_transform(origin() + stop, 0, Vector2.ONE * zoom)
		panel(Rect2(-33, 17, 74, 9), Color(0, 0, 0, 0.32), 5)
		truck(Vector2.ZERO, paint, INK)
		panel(Rect2(-27, -16, 31, 23), INK, 3)
		tick(Vector2(-12, -4), paint, 0.76)
		draw_circle(Vector2(30, 6), 3, PAPER)
		draw_set_transform(origin())


func confetti(t: float) -> void:
	if not particles:
		return
	for i in 42:
		var v := Vector2((i * 193 % 900) - 450, -260 - i * 79 % 550)
		var p := Vector2(360, 510) + v * t + Vector2(0, 1160 * t * t)
		var color: Color = [MINT, GOLD, PAINT[0], PAINT[1]][i % 4]
		color.a = clampf((1 - t) * 4, 0, 1)
		draw_line(p, p + Vector2.from_angle(10 * t + i) * 15, color, 7, true)


func sparks(at: Vector2, t: float, color: Color) -> void:
	if not particles:
		return
	color.a = 1.0 - t
	for i in 8:
		var direction := Vector2.from_angle(PI / 8 + i * TAU / 8)
		var start := at + direction * (58 + 28 * t)
		draw_line(start, start + direction * 13, color, 5, true)


var world_time := 0.0
var decor_time := 0.0
var particles := true


func warehouse_lane() -> void:
	# A miniature mezzanine between the loading bays and the action bar.
	panel(Rect2(36, 1104, 648, 33), Color("#0c2231"), 9)
	for x in [54, 166, 278, 390, 502, 614]:
		for i in 3:
			var p := Vector2(x + 19 * i, 1117 - i % 2 * 4)
			draw_rect(Rect2(p, Vector2(16, 13 + i % 2 * 4)), Color("#476071"))
			draw_rect(Rect2(p + Vector2(6,0), Vector2(4,6)), Color("#829098"))
		draw_rect(Rect2(x - 4, 1130, 65, 3), Color("#60828c"))
		draw_rect(Rect2(x - 4, 1108, 3, 25), Color("#60828c"))
		var lamp := Vector2(x + 79, 1107)
		draw_line(lamp - Vector2(7,0), lamp + Vector2(7,0), PAPER, 3)
		draw_colored_polygon(PackedVector2Array([lamp - Vector2(6,0),lamp + Vector2(6,0),lamp + Vector2(19,26),lamp + Vector2(-19,26)]),Color(1,0.87,0.52,0.13))
	var phase := fmod(decor_time, 20.0)
	var pos := Vector2(360 - 286 * cos(phase * PI / 10), 1123)
	draw_set_transform(origin() + pos, 0, Vector2(1 if phase < 10 else -1, 1))
	panel(Rect2(-18,-14,21,21), INK, 4, GOLD, 2)
	panel(Rect2(-15,-11,15,9), Color("#81cee2"), 2)
	panel(Rect2(-24,-3,31,11), GOLD, 4)
	draw_line(Vector2(9,-17), Vector2(9,6), MUTED, 3)
	draw_line(Vector2(9,5), Vector2(28,5), MUTED, 3)
	draw_rect(Rect2(11,-11,15,15), Color("#db8750"))
	draw_rect(Rect2(16,-11,5,7), PAPER)
	for x in [-16, 3]:
		draw_circle(Vector2(x,8), 6, INK)
		draw_circle(Vector2(x,8), 3, MUTED)
	draw_set_transform(origin())
