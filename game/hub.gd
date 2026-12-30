extends "res://game/delivery_view.gd"

const Campaign := preload("res://game/campaign.gd")
const Economy := preload("res://game/economy.gd")
const Shift := preload("res://game/shift.gd")
const WALLET := Rect2(417, 14, 176, 96)
const PREV := Rect2(28, 962, 126, 90)
const MORE := Rect2(162, 962, 126, 90)
const LAST := Rect2(296, 962, 126, 90)
const PER_PAGE := 8
enum Tab { SHIFTS, DAILY, STORE, PUZZLE, DEPOT }
const PUZZLE_HINT := Rect2(40, 971, 310, 97)
const PUZZLE_RESET := Rect2(370, 971, 310, 97)
const Puzzle := preload("res://game/daily_puzzle.gd")
var puzzle: Puzzle:
	get:
		return campaign.economy.puzzle
var picked := -1
var pair_hint := []
var swapping := []

var campaign := Campaign.new()
var practice: Shift
var shift: Shift:
	get:
		return practice if practice != null else campaign.active
var page := 0
var tab := Tab.SHIFTS


func tab_rect(index: int) -> Rect2:
	return Rect2(20 + index * 137, 137, 131, 83)


func row_rect(index: int) -> Rect2:
	var local := index % PER_PAGE
	return Rect2(36 + (local % 2) * 331, 311 + floori(local / 2.0) * 162, 317, 148)


func offer_rect(i: int) -> Rect2:
	return Rect2(38, 315 + 185 * i, 644, 163)


func task_rect(i: int) -> Rect2:
	return Rect2(38, 319 + 235 * i, 644, 212)


func available_reward() -> bool:
	for i in 3:
		if campaign.economy.ready(i):
			return true
	return false


func available_medal() -> bool:
	for i in Depot.MEDALS.size():
		if campaign.medal_ready(i):
			return true
	return false


func hub_label(rect: Rect2, caption: String, on: bool) -> void:
	panel(rect, GOLD if on else Color("#234658"), 20)
	label_at(caption, rect.position.x, rect.get_center().y + 9, 23 if rect.size.x < 200 else 26, INK if on else PAPER, rect.size.x)


func draw_hub() -> void:
	for i in Tab.size():
		var rect := tab_rect(i)
		hub_label(rect, ["Смены", "Задания", "Магазин", "Пазл дня", "Склад"][i], i == tab)
		if (i == Tab.DAILY and available_reward()) or (i == Tab.DEPOT and available_medal()):
			draw_circle(rect.end - Vector2(18, 68), 10, Color("#ff7453"))
	match tab:
		Tab.SHIFTS:
			_shift_list()
		Tab.DAILY:
			_daily()
		Tab.STORE:
			_shop()
		Tab.PUZZLE:
			_puzzle()
		Tab.DEPOT:
			depot_panel(campaign)
			if available_medal():
				draw_circle(Vector2(671, 250), 10, PAINT[0])


func _shift_list() -> void:
	label_at(Shift.CHAPTERS[floori(page * PER_PAGE / 10.0)], 36, 282, 33, PAPER, 427)
	star(Vector2(505, 268), 22, GOLD)
	var total := 0
	for score in campaign.best:
		total += score
	label_at("%d / %d" % [total, Campaign.COUNT * 3], 541, 280, 32, GOLD)
	for i in range(page * PER_PAGE, mini((page + 1) * PER_PAGE, Campaign.COUNT)):
		var rect := row_rect(i)
		var x := rect.position.x
		var y := rect.position.y
		var unlocked := i <= campaign.cleared
		var g := campaign.shifts[i]
		var color := PAPER if unlocked else MUTED
		panel(rect, Color("#234a5f") if unlocked else Color("#173447"), 22,
				GOLD if i == shift.level else Color("#315267"), 3)
		panel(Rect2(x + 15, y + 15, 54, 46), MINT if i < campaign.cleared else INK, 14)
		label_at(str(i + 1), x + 15, y + 48, 28, INK if i < campaign.cleared else color, 54)
		label_at(g.layout.title, x + 80, y + 47, 26, color, 227)
		if unlocked:
			for j in 5:
				panel(Rect2(x + 24 + j * 55, y + 67, 48, 6), MINT if j < g.best_chain else INK, 3)
			for j in 3:
				star(Vector2(x + 46 + j * 48, y + 104), 21, GOLD if j < campaign.best[i] else Color("#54798b"))
			if g.finished() and campaign.fewest[i] > 0:
				label_at("%d х." % campaign.fewest[i], x + 172, y + 115, 25, MINT, 130)
			else:
				label_at("%d / 5" % g.completed, x + 200, y + 115, 28, MINT, 93)
		else:
			draw_arc(Vector2(x + 40, y + 98), 11, PI, TAU, 18, MUTED, 5, true)
			panel(Rect2(x + 23, y + 96, 34, 24), MUTED, 5)
			label_at("После смены %d" % i, x + 74, y + 113, 24, MUTED, 0, false)
	for i in page_count():
		if abs(i - clampi(page, 2, page_count()-3)) > 2:
			continue
		var first := i * PER_PAGE + 1
		var last := mini(first + PER_PAGE - 1, Campaign.COUNT)
		hub_label(page_rect(i), "%d–%d" % [first, last], page == i)


func page_count() -> int:
	return ceili(float(Campaign.COUNT) / PER_PAGE)


func page_rect(i: int) -> Rect2:
	var local := i - clampi(page - 2, 0, page_count()-5)
	if local < 0 or local >= 5:
		return Rect2()
	return Rect2(PREV.position + Vector2(local * 134, 0), PREV.size)


func _daily() -> void:
	var wallet := campaign.economy
	hub_label(TODAY, "Задания дня", not weekly)
	hub_label(WEEK, "Кубок недели", weekly)
	if weekly:
		if course < 0:
			cup_lobby(wallet)
		return
	for i in 3:
		var rect := task_rect(i)
		var y := rect.position.y
		var target := wallet.goal(i)
		var value: int = wallet.progress[i]
		var ready := wallet.ready(i)
		panel(rect, Color("#214458"), 26, MINT if ready else Color("#355c70"), 3)
		label_at(wallet.task_name(i), 66, y + 57, 32, PAPER)
		panel(Rect2(67, y + 96, 378, 20), INK, 10)
		if value > 0:
			panel(Rect2(67, y + 96, 378.0 * value / target, 20), MINT, 10)
		label_at("%d из %d" % [value, target], 68, y + 166, 29, MUTED)
		panel(Rect2(463, y + 78, 195, 106), GOLD if ready else INK, 19)
		if wallet.claimed[i]:
			tick(Vector2(560, y + 110), MINT, 1.2)
			label_at("Получено", 463, y + 163, 25, MINT, 195)
		else:
			coin(Vector2(526, y + 113), 20)
			label_at("+%d" % Economy.PAY[i], 554, y + 125, 29, INK if ready else GOLD)
			label_at("Забрать" if ready else "В работе", 463, y + 164, 25, INK if ready else MUTED, 195)
	label_at("В полночь награды зачислятся сами", 0, 1060, 27, MUTED, 720, false)


func _shop() -> void:
	var wallet := campaign.economy
	label_at("Улучшения", 44, 281, 36, PAPER)
	label_at("Навсегда", 526, 280, 26, MINT)
	for i in Economy.SHOP.size():
		var entry: Array = Economy.SHOP[i]
		var rect := offer_rect(i)
		var y := rect.position.y
		var owned: bool = wallet.owned[i]
		var enough: bool = wallet.coins >= entry[2]
		panel(rect, Color("#214458"), 23, MINT if owned else Color("#355c70"), 3)
		label_at(entry[0], 63, y + 61, 32, PAPER)
		label_at(entry[1], 63, y + 115, 23, MUTED, 0, false)
		panel(Rect2(488, y + 26, 169, 110), GOLD if enough and not owned else INK, 18)
		if owned:
			tick(Vector2(572, y + 61), MINT, 1.25)
			label_at("Куплено", 488, y + 112, 25, MINT, 169)
		else:
			coin(Vector2(533, y + 62), 19)
			label_at(str(entry[2]), 566, y + 73, 29, INK if enough else GOLD)
			label_at("Купить" if enough else "Не хватает", 488, y + 116, 22, INK if enough else MUTED, 169)


func puzzle_center(i: int) -> Vector2:
	return Vector2(192 + i % 3 * 168, 506 + floori(i / 3.0) * 144)


func puzzle_cell(pos: Vector2) -> int:
	for i in 9:
		if Rect2(puzzle_center(i) - Vector2(82, 71), Vector2(164, 142)).has_point(pos):
			return i
	return -1


func _puzzle() -> void:
	label_at("Сортировка", 43, 278, 36, PAPER)
	label_at("Решено дней · %d" % puzzle.streak, 370, 276, 27, GOLD, 316)
	label_at("Ходы  %d     ·     Минимум  %d" % [puzzle.moves, puzzle.target()], 0, 325, 29, MUTED, 720, false)
	for i in 3:
		var x := puzzle_center(i).x
		panel(Rect2(x - 79, 351, 158, 519), Color("#102b3c"), 28, PAINT[i + 3].darkened(0.35), 3)
		panel(Rect2(x - 77, 353, 154, 72), PAINT[i + 3], 23)
		symbol(i + 3, Vector2(x, 389), 0.81)
		for y in [576, 720]:
			draw_dashed_line(Vector2(x - 63, y), Vector2(x + 63, y), Color("#36586c"), 3, 10)
	var status := "Соберите столбцы, меняя соседей местами"
	if puzzle.solved():
		status = "Идеально! Обе награды получены" if puzzle.moves == puzzle.target() else "Готово! Ваш рекорд — %d" % puzzle.best
	elif picked >= 0:
		status = "Теперь коснитесь подсвеченного соседа"
	elif not pair_hint.is_empty():
		status = "Поменяйте местами коробки по стрелке"
	elif puzzle.best != 0:
		status = "Рекорд дня — %d. Попробуйте ещё раз" % puzzle.best
	label_at(status, 0, 914, 26, MINT if puzzle.solved() else PAPER, 720, false)
	var reward := "За решение +%d   ·   За минимум +%d" % [Puzzle.WIN, Puzzle.PERFECT]
	if puzzle.best == puzzle.target():
		reward = "Новый пазл в полночь"
	elif puzzle.best > 0:
		reward = "За минимум ещё +%d" % Puzzle.PERFECT
	coin(Vector2(106, 942), 15)
	label_at(reward, 132, 951, 24, GOLD, 472)


func puzzle_boxes(t: float, held: int, pos: Vector2) -> void:
	for i in 9:
		var at := puzzle_center(i)
		var kind := int(puzzle.board[i])
		if i in swapping:
			var other := puzzle_center(swapping[1 - swapping.find(i)])
			var f := smoothstep(0.0, 1.0, t)
			at = other.lerp(at, f) + other.direction_to(at).orthogonal() * sin(f * PI) * 38
		elif i == held:
			continue
		crate(kind + 3, at, i % 3 == kind and i not in swapping)
		if i == picked or i in pair_hint or puzzle.can_swap(picked, i):
			var color := GOLD if i == picked or i in pair_hint else MINT
			panel(Rect2(at - Vector2(68, 68), Vector2(136, 136)), Color.TRANSPARENT, 22, color, 5)
	if not pair_hint.is_empty():
		guide_arrow(puzzle_center(pair_hint[0]), puzzle_center(pair_hint[1]))
	if held >= 0:
		crate(int(puzzle.board[held]) + 3, pos - Vector2(0, 22))
