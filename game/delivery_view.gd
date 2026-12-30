extends "res://game/depot_view.gd"

const Delivery := preload("res://game/delivery.gd")
const TODAY := Rect2(36, 234, 316, 74)
const WEEK := Rect2(368, 234, 316, 74)
const YARD := Rect2(80, 394, 560, 560)
const NAV_TIP := Rect2(35, 973, 217, 96)
const NAV_UNDO := Rect2(262, 973, 185, 96)
const NAV_RESET := Rect2(457, 973, 228, 96)
const VAN := Color("#f27692")
const ROAD := Color("#284c63")
const BLOCK := Color("#839ab2")
var weekly := false
var course := -1
var tip := -1
var departure := -1
var celebrating := false


func route_card(index: int) -> Rect2:
	return Rect2(36, 466 + 176 * index, 648, 161)


func waypoint(cell: int) -> Vector2:
	var index := cell % Delivery.CELLS
	return Vector2(136 + 112 * (index % 5), 450 + 112 * floori(index / 5.0))


func _cup(at: Vector2, color: Color) -> void:
	for side in [-1, 1]:
		draw_arc(at + Vector2(side * 28, -10), 17, 0, TAU, 26, color, 7, true)
	panel(Rect2(at + Vector2(-32, -31), Vector2(64, 54)), color, 20)
	panel(Rect2(at + Vector2(-35, -34), Vector2(70, 10)), color, 4)
	panel(Rect2(at + Vector2(-6, 14), Vector2(12, 24)), color, 3)
	panel(Rect2(at + Vector2(-24, 35), Vector2(48, 9)), color, 4)
	star(at - Vector2(0, 6), 17, INK)


func _mini_map(route: Delivery, at: Vector2) -> void:
	panel(Rect2(at - Vector2(62, 62), Vector2(124, 124)), INK, 16)
	for cell in 25:
		var color := ROAD
		if cell in route.walls:
			color = BLOCK
		elif cell == route.start:
			color = VAN
		elif cell == route.pickup:
			color = GOLD
		elif cell == route.depot:
			color = MINT
		var point := at + Vector2(cell % 5 - 2, floori(cell / 5.0) - 2) * 22
		panel(Rect2(point - Vector2(9, 9), Vector2(18, 18)), color, 4)


func cup_lobby(wallet: RefCounted) -> void:
	panel(Rect2(36, 326, 648, 122), INK, 24)
	var all_done: bool = wallet.victories() == 3
	_cup(Vector2(111, 384), GOLD if all_done else MUTED)
	label_at("Кубок получен!" if all_done else "Рейсы  %d / 3" % wallet.victories(), 182, 378, 32, PAPER)
	label_at("Кубков · %d" % wallet.cups, 475, 377, 25, GOLD, 190)
	var days: int = 7 - (wallet.day + 3) % 7
	label_at("До смены маршрутов · %d дн." % days, 182, 420, 26, MUTED, 0, false)
	for i in 3:
		var route: Delivery = wallet.routes[i]
		var y := route_card(i).position.y
		var perfect := route.best == route.par
		panel(route_card(i), Color("#214458"), 23, GOLD if perfect else Color("#3d6477"), 3)
		_mini_map(route, Vector2(116, y + 80))
		label_at(Delivery.NAMES[i], 201, y + 52, 29, PAPER)
		label_at("Минимум · %d" % route.par, 201, y + 95, 25, MUTED, 0, false)
		if route.best > 0:
			label_at("Рекорд · %d" % route.best, 201, y + 134, 25, MINT)
		else:
			coin(Vector2(218, y + 126), 16)
			label_at("+%d" % Delivery.PAY[i], 247, y + 135, 25, GOLD)
		panel(Rect2(464, y + 37, 201, 88), MINT if route.best == 0 else INK, 20)
		var caption := "В путь" if route.steps.is_empty() else "Продолжить"
		if route.solved():
			caption = "Итог"
		label_at(caption, 464, y + 90, 24, INK if route.best == 0 else MINT, 201)
		if perfect:
			star(Vector2(646, y + 31), 19, GOLD)
	label_at("За минимум ходов ещё 10 монет за рейс", 0, 1045, 26, GOLD, 720, false)


func _destination(p: Vector2) -> void:
	panel(Rect2(p - Vector2(48, 48), Vector2(96, 96)), MINT, 17)
	panel(Rect2(p + Vector2(-30, -10), Vector2(60, 40)), INK, 4)
	draw_colored_polygon(PackedVector2Array([p + Vector2(-39,-11), p + Vector2(0,-35), p + Vector2(39,-11)]), INK)
	for i in 3:
		panel(Rect2(p + Vector2(-19, 1 + i * 10), Vector2(38, 6)), MINT, 2)


func _package(p: Vector2) -> void:
	panel(Rect2(p - Vector2(39, 36), Vector2(78, 76)), Color("#b16c28"), 12)
	panel(Rect2(p - Vector2(39, 40), Vector2(78, 72)), GOLD, 12)
	panel(Rect2(p + Vector2(-9, -40), Vector2(18, 28)), PAPER, 3)
	star(p + Vector2(0, 9), 18, INK)


func drive_board(route: Delivery, time: float) -> void:
	var position_on_road := waypoint(route.state)
	var loaded := route.state >= Delivery.CELLS
	var target := "К складу" if loaded else "Заберите груз"
	if route.solved():
		target = "Доставлено!"
	label_at(target, 46, 342, 28, MINT if loaded else GOLD)
	label_at("Ходы  %d   ·   Цель  %d" % [route.steps.length(), route.par], 311, 342, 25, PAPER, 357)
	var instruction := "Свайп — до края или преграды"
	if route.solved():
		instruction = "Обе награды получены" if route.best == route.par else "Повторите за минимум ходов для бонуса"
	elif tip >= 0:
		instruction = "Проведите пальцем по стрелке"
	label_at(instruction, 0, 374, 23, MUTED, 720, false)
	panel(YARD.grow(10), INK, 30, Color("#4c7186"), 3)
	for cell in Delivery.CELLS:
		var p := waypoint(cell)
		var tile := Rect2(p - Vector2(53, 53), Vector2(106, 106))
		panel(tile, ROAD, 15)
		if cell in route.walls:
			panel(tile, Color("#405979"), 15)
			panel(Rect2(tile.position, Vector2(106, 94)), BLOCK, 15, Color("#adc1ce"), 3)
			for offset in [-30, 0, 30]:
				panel(Rect2(p + Vector2(offset - 5, -34), Vector2(10, 59)), Color("#566f89"), 5)
			continue
		draw_circle(p, 5, Color("#557589"))
		if cell == route.pickup and not loaded:
			_package(p)
		if cell == route.depot:
			_destination(p)
	if departure >= 0:
		var old := waypoint(departure)
		var f := smoothstep(0.0, 0.26, time)
		position_on_road = old.lerp(position_on_road, f)
		if f < 1:
			draw_dashed_line(old, position_on_road, PAPER, 5, 9)
			loaded = departure >= Delivery.CELLS
	if not route.solved():
		for i in Delivery.DIRS.size():
			var towards := waypoint(route.stop(route.state, i))
			if towards == waypoint(route.state):
				continue
			var axis := waypoint(route.state).direction_to(towards)
			var mark := waypoint(route.state) + axis * 47
			draw_polyline(PackedVector2Array([mark - axis*7 + axis.orthogonal()*9, mark,
					mark - axis*7 - axis.orthogonal()*9]), PAPER, 5, true)
	draw_circle(position_on_road, 40, INK)
	truck(position_on_road, VAN, INK)
	if loaded:
		star(position_on_road + Vector2(-11, -5), 13, GOLD)
	if tip >= 0:
		guide_arrow(position_on_road, waypoint(route.stop(route.state, tip)))
	if route.solved() and (departure < 0 or time >= 0.26):
		panel(Rect2(99, 593, 522, 155), INK, 26, GOLD, 3)
		var perfect := route.steps.length() == route.par
		label_at("Идеальный рейс!" if perfect else "Груз на месте!", 0, 654, 38, PAPER, 720)
		label_at("Рекорд  %d   ·   Минимум  %d" % [route.best, route.par], 0, 712, 28, GOLD, 720)
