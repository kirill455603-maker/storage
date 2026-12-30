extends "res://game/hub.gd"

const EXPRESS_BADGE := Rect2(216, 125, 274, 76)
const EXPRESS_RESULT := Rect2(100, 145, 520, 88)
var collection := false
var unlocked_theme := -1


func theme_rect(i: int) -> Rect2:
	return Rect2(38 + 330 * (i % 2), 528 + 180 * floori(i / 2.0), 314, 164)


func bolt(at: Vector2, color: Color, scale_factor := 1.0) -> void:
	var shape := PackedVector2Array()
	for p in [Vector2(1, -17), Vector2(13, -17), Vector2(4, -3), Vector2(13, -3),
			Vector2(-7, 18), Vector2(-2, 3), Vector2(-12, 3)]:
		shape.append(at + p * scale_factor)
	draw_colored_polygon(shape, color)


func express_badge() -> void:
	var color := GOLD if shift.on_pace() else MUTED
	panel(EXPRESS_BADGE.grow(-6), INK, 17)
	bolt(Vector2(245, 163), MINT if shift.charged() else color)
	var value := "%d/%d" % [shift.moves - shift.order_start, shift.express_limit()]
	var title := "Обмен ×1" if shift.charged() else "Экспресс"
	label_at(title, 260, 170, 23, color, 125)
	label_at(value, 383, 171, 26, PAPER, 97)


func next_ticket() -> void:
	panel(Rect2(48, 272, 624, 48), Color("#e8ddc1"), 14)
	if shift.completed + 1 == shift.layout.orders.size():
		label_at("Последний заказ смены", 48, 305, 23, INK, 624)
		return
	label_at("Далее", 64, 305, 23, INK)
	var future: Array = shift.layout.orders[shift.completed + 1]
	var count := future.size() - future.count(0)
	var stride := minf(105, 506.0 / count)
	var x := 408.0 - (count - 1) * stride / 2.0 - 20
	for kind in future.size():
		if future[kind] == 0:
			continue
		draw_circle(Vector2(x, 296), 21, PAINT[kind])
		symbol(kind, Vector2(x, 296), 0.47)
		label_at("×%d" % future[kind], x + 24, 305, 22, INK)
		x += stride


func express_result() -> void:
	panel(EXPRESS_RESULT, INK, 24, GOLD, 3)
	bolt(Vector2(138, 189), GOLD, 1.25)
	label_at("Лучшая серия  %d / 5" % shift.best_chain, 167, 182, 25, PAPER)
	var points := campaign.express_points()
	var goal := "Все темы открыты"
	for entry in Campaign.THEMES:
		if points < entry[1]:
			goal = "«%s»  %d/%d" % [entry[0], points, entry[1]]
			break
	label_at(goal, 163, 214, 21, MUTED, 305)
	label_at("Темы  ›", 465, 199, 26, GOLD, 137)


func express_collection() -> void:
	label_at("Темы склада", 0, 87, 43, PAPER, 720)
	var score := campaign.express_points()
	panel(Rect2(36, 136, 648, 365), PAPER, 28)
	bolt(Vector2(90, 191), Color("#c26521"), 1.35)
	label_at("Экспресс", 122, 204, 39, INK)
	panel(Rect2(456, 158, 194, 62), INK, 18)
	label_at("%d / %d" % [score, 5 * Campaign.COUNT], 456, 199, 28, GOLD, 194)
	label_at("Уложитесь в лимит ходов на заказ.", 66, 263, 27, INK)
	label_at("Два подряд дают обмен на следующий заказ.", 66, 303, 24, INK, 0, false)
	label_at("Перетащите одну коробку на другую на поле.", 66, 339, 24, INK, 0, false)
	draw_dashed_line(Vector2(66, 363), Vector2(654, 363), Color("#cdbf9e"), 3, 10)
	label_at("Серия сейчас   %d     ·     Рекорд смены   %d" % [shift.chain(), shift.best_chain],
			36, 411, 25, INK, 648)
	label_at("Сумма рекордов всех смен открывает темы.", 36, 465, 24, INK, 648, false)
	for i in Campaign.THEMES.size():
		var entry: Array = Campaign.THEMES[i]
		var rect := theme_rect(i)
		var x := rect.position.x
		var y := rect.position.y
		var active := campaign.theme == i
		var available: bool = score >= entry[1]
		var accent: Color = entry[4]
		panel(rect, entry[2], 22, GOLD if active else Color("#72909c"), 4 if active else 2)
		panel(Rect2(x + 6, y + 78, 302, 80), entry[3], 17)
		var stop := Vector2(x + 78, y + 43)
		truck(stop, accent, INK)
		for j in 3:
			draw_line(stop + Vector2(-55, -10 + 7 * j), stop + Vector2(-37, -10 + 7 * j), accent, 3)
		for j in 3:
			star(Vector2(x + 154 + j * 32, y + 31 + (i + j) % 2 * 18), 6 + j * 2, accent)
		if active:
			draw_circle(Vector2(x + 272, y + 42), 22, GOLD)
			tick(Vector2(x + 272, y + 42), INK)
		label_at(entry[0], x, y + 111, 25, PAPER, 314)
		var caption := "Выбрано" if active else "Применить"
		if not available:
			caption = "Откроется при %d" % entry[1]
		label_at(caption, x, y + 143, 22, accent if available else MUTED, 314, false)


func express_toast(t: float) -> void:
	var chain := shift.chain()
	if chain == 0:
		return
	var caption := "Ещё один экспресс — и обмен!"
	if chain > 1:
		caption = ["", "", "Отлично!", "Мастер склада!", "Потрясающе!", "Идеальная смена!"][chain] + "  ×%d" % chain
	if unlocked_theme >= 0:
		caption = "Новая тема «%s»" % Campaign.THEMES[unlocked_theme][0]
	var y := 500 - 24 * smoothstep(0.0, 0.4, t)
	panel(Rect2(108, y, 504, 64), INK, 22, GOLD, 3)
	bolt(Vector2(144, y + 32), GOLD)
	label_at(caption, 168, y + 41, 24, PAPER, 425)
