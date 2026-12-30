extends "res://game/express_view.gd"

const CAT := preload("res://game/scotch.webp")
const PORTRAIT := Rect2(13, 5, 107, 111)
const PET := Rect2(205, 107, 310, 270)
var album := false
var stamped := false
var petting := false


func kitten(at: Vector2, width: float, pose: int, bounce := 0.0) -> void:
	var size_px := Vector2(width * (1 - 0.07 * bounce), width * (1 + 0.07 * bounce))
	var tile := Vector2(pose % 2, floori(pose / 2.0)) * 320
	draw_texture_rect_region(CAT, Rect2(at - size_px / 2 - Vector2(0, bounce * 10), size_px),
			Rect2(tile, Vector2.ONE * 320))


func paw(at: Vector2, radius: float, color: Color) -> void:
	for offset in [Vector2(-0.74, -0.15), Vector2(-0.30, -0.64), Vector2(0.30, -0.64), Vector2(0.74, -0.15)]:
		draw_circle(at + offset * radius, radius * 0.25, color, true, -1, true)
	for x in [-0.24, 0.24]:
		draw_circle(at + Vector2(x, 0.43) * radius, radius * 0.39, color, true, -1, true)
	draw_circle(at + Vector2(0, 0.22) * radius, radius * 0.4, color, true, -1, true)


func dye(i: int, slot: int) -> Color:
	if i == 7:
		return Color.from_hsv(fmod(slot * 0.17, 1.0), 0.59, 1)
	if i == 6:
		return MINT.lerp(Color("#b698ff"), (slot % 5) / 4.0)
	return Campaign.INKS[i][2]


func ink_rect(i: int) -> Rect2:
	return Rect2(40 + (i % 2) * 326, 600 + floori(i / 2.0) * 114, 314, 103)


func cat_album(t: float) -> void:
	var total := campaign.prints_total()
	label_at("След Скотча", 0, 81, 52, PAPER, 720)
	draw_circle(Vector2(360, 240), 133, Color("#103345"))
	for i in 12:
		var pos := Vector2(360, 240) + Vector2(204, 0).rotated(i * TAU / 12)
		pos.y = 240 + (pos.y - 240) * 0.55
		if absf(pos.x - 360) > 160:
			paw(pos, 18, dye(campaign.ink, i))
	kitten(Vector2(360, 240), 258, 1 if petting else 2, sin(t * PI))
	if petting:
		for side in [-1, 1]:
			sparks(Vector2(360 + 126 * side, 200), t, GOLD)
	label_at("Погладьте Скотча", 0, 402, 24, MUTED, 720)
	label_at("Печати  %d / %d     ·     Смена %d   %d/3" % [total, Campaign.COUNT * 3, shift.level + 1, shift.print_count()], 0, 454, 32, GOLD, 720)
	panel(Rect2(41, 472, 638, 12), INK, 6)
	if total:
		panel(Rect2(41, 472, 638.0 * total / (Campaign.COUNT * 3), 12), MINT, 6)
	label_at("Заказы 3–5  ·  Соберите товары на лапках.", 0, 527, 26, PAPER, 720)
	label_at("Если лапка одна, поставьте туда последнюю коробку.", 0, 565, 24, MUTED, 720)
	for i in Campaign.INKS.size():
		var ink: Array = Campaign.INKS[i]
		var rect := ink_rect(i)
		var open := total >= int(ink[1])
		var color := dye(i, 2) if open else MUTED
		panel(rect, Color("#204659") if open else INK, 19, color if campaign.ink == i else Color.TRANSPARENT, 3)
		var spot := rect.position + Vector2(46, 51)
		paw(spot, 26, color)
		if i >= 6:
			for k in 4:
				draw_circle(spot + Vector2(k * 12 - 18, 33), 5, dye(i, k))
		label_at(ink[0], spot.x + 33, spot.y - 3, 26, PAPER, 219)
		var status := "Выбрано" if campaign.ink == i else "Выбрать"
		if not open:
			status = "Печати · %d / %d" % [total, ink[1]]
		label_at(status, spot.x + 33, spot.y + 29, 22, color, 219)


func cat_jump(t: float) -> void:
	var u := minf(1, t / 0.64)
	var x := lerpf(-92, 562, u)
	for i in 7:
		var pos := Vector2(75 + i * 70, 789 + 17 * (i % 2))
		if pos.x < x:
			paw(pos, 22, dye(campaign.ink, i))
	kitten(Vector2(x, 727 - 228 * sin(PI * u)), 191, 3 if u < 1 else 1, sin(u * TAU))
	if u >= 1:
		var v := (t - 0.64) / 0.36
		var total := campaign.prints_total()
		var title := "Печать Скотча  +1"
		for ink in Campaign.INKS:
			if total == ink[1]:
				title = "Новый след «%s»" % ink[0]
		panel(Rect2(44, 649, 428, 100), INK, 24, GOLD, 3)
		label_at(title, 47, 691, 30, GOLD, 422)
		label_at("Нажмите на кота вверху", 47, 726, 23, PAPER, 422)
		sparks(Vector2(550, 783), v, GOLD)
