extends "res://game/art.gd"

const Campaign := preload("res://game/campaign.gd")
const Economy := preload("res://game/economy.gd")
const Shift := preload("res://game/shift.gd")
const WALLET := Rect2(417, 14, 176, 96)
const PREV := Rect2(38, 962, 309, 90)
const MORE := Rect2(373, 962, 309, 90)
const PER_PAGE := 8
enum Tab { SHIFTS, DAILY, STORE }

var campaign := Campaign.new()
var shift: Shift:
	get:
		return campaign.active
var page := 0
var tab := Tab.SHIFTS


func tab_rect(index: int) -> Rect2:
	return Rect2(35 + index * 220, 137, 210, 83)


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


func hub_label(rect: Rect2, caption: String, on: bool) -> void:
	panel(rect, GOLD if on else Color("#234658"), 20)
	label_at(caption, rect.position.x, rect.get_center().y + 10, 29, INK if on else PAPER, rect.size.x)


func draw_hub() -> void:
	for i in 3:
		var rect := tab_rect(i)
		hub_label(rect, ["Смены", "Задания", "Магазин"][i], i == tab)
		if i == Tab.DAILY and available_reward():
			draw_circle(rect.end - Vector2(18, 68), 10, Color("#ff7453"))
	match tab:
		Tab.SHIFTS:
			_shift_list()
		Tab.DAILY:
			_daily()
		Tab.STORE:
			_shop()


func _shift_list() -> void:
	label_at("Маршрут смен", 42, 282, 36, PAPER)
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
		label_at(g.layout.title, x + 80, y + 47, 26, color)
		if unlocked:
			for j in 3:
				star(Vector2(x + 46 + j * 48, y + 104), 21, GOLD if j < campaign.best[i] else Color("#54798b"))
			label_at("%d / 5" % g.completed, x + 200, y + 115, 28, MINT, 93)
		else:
			draw_arc(Vector2(x + 40, y + 98), 11, PI, TAU, 18, MUTED, 5, true)
			panel(Rect2(x + 23, y + 96, 34, 24), MUTED, 5)
			label_at("После смены %d" % i, x + 74, y + 113, 24, MUTED, 0, false)
	hub_label(PREV, "Смены 1–8", page == 0)
	hub_label(MORE, "Смены 9–16", page == 1)


func _daily() -> void:
	var wallet := campaign.economy
	label_at("Задания дня", 44, 282, 36, PAPER)
	label_at("До полуночи", 476, 279, 26, MUTED, 0, false)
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
	label_at("Награды можно забрать до конца дня", 0, 1060, 27, MUTED, 720, false)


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
