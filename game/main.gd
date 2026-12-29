extends "res://game/art.gd"

const Shift := preload("res://game/shift.gd")
const Campaign := preload("res://game/campaign.gd")
const LOGO := preload("res://game/icon.svg")
const NAMES := ["Обувь", "Посуда", "Книги"]
const SLOT := 126
const FIRST := Vector2(108, 459)
const INTAKE_CENTER := Vector2(180, 1031)
const RESERVE_CENTER := Vector2(540, 1031)
const ACTION := Rect2(220, 1143, 280, 100)
const NEXT := Rect2(100, 746, 520, 100)
const AGAIN := Rect2(100, 878, 520, 100)
const MENU := Rect2(32, 13, 484, 100)
const BACK := Rect2(72, 1100, 576, 100)
const HINT := Rect2(36, 1143, 172, 100)
const UNDO := Rect2(512, 1143, 172, 100)
const GUIDE := Rect2(525, 10, 168, 104)
const BONUS := Rect2(100, 1070, 520, 92)
enum Action { GUIDE, MENU, SEND, NEXT, AGAIN, HINT, UNDO, BONUS, PICK }
const NONE := -1
const MOUSE := -2

var advice: Array[int] = []
var ads := preload("res://game/reward_ads.gd").new()
var campaign := Campaign.new()
var shift: Shift:
	get:
		return campaign.active
var save_path := "user://warehouse.json"
var save_failed := false
var choosing := false
var helping := false
var pointer := NONE
var source := NONE
var finger := Vector2.ZERO
var pressed_action := NONE


func _ready() -> void:
	super()
	ads.changed.connect(queue_redraw)
	ads.earned.connect(_bonus)
	if ProjectSettings.get_setting("warehouse/ads/enabled", false) and Engine.has_singleton("WarehouseAds"):
		ads.attach(Engine.get_singleton("WarehouseAds"))
	if not save_path.is_empty() and campaign.load_progress(save_path):
		print_debug("Warehouse restored: shift=%d completed=%d cursor=%d" % [
				shift.level + 1, shift.completed, shift.cursor])
	print_debug("Warehouse ready")


func _bonus() -> void:
	campaign.gold_theme = true
	_save()
	queue_redraw()


func _save() -> void:
	if not save_path.is_empty():
		save_failed = not campaign.save_progress(save_path)
		if save_failed:
			push_warning("Не удалось сохранить прогресс")


func center(slot: int) -> Vector2:
	if slot == Shift.INTAKE:
		return INTAKE_CENTER
	if slot == Shift.RESERVE:
		return RESERVE_CENTER
	return FIRST + Vector2(slot % Shift.WIDTH, floori(float(slot) / Shift.WIDTH)) * SLOT


func slot_at(pos: Vector2) -> int:
	for slot in Shift.SIZE + 2:
		var half := Vector2(63, 63) if slot < Shift.SIZE else Vector2(143, 78)
		if Rect2(center(slot) - half, 2 * half).has_point(pos):
			return slot
	return NONE


func row_rect(index: int) -> Rect2:
	return Rect2(48, 233 + 139 * index, 624, 117)


func _action_at(pos: Vector2) -> int:
	if helping:
		return Action.GUIDE if BACK.has_point(pos) or GUIDE.has_point(pos) or MENU.has_point(pos) else NONE
	if GUIDE.has_point(pos):
		return Action.GUIDE
	if MENU.has_point(pos):
		return Action.MENU
	if choosing:
		if BACK.has_point(pos):
			return Action.MENU
		for i in Campaign.COUNT:
			if i <= campaign.cleared and row_rect(i).has_point(pos):
				return Action.PICK + i
	elif shift.finished():
		if BONUS.has_point(pos) and not campaign.gold_theme and ads.available():
			return Action.BONUS
		if NEXT.has_point(pos):
			return Action.NEXT
		if AGAIN.has_point(pos):
			return Action.AGAIN
	elif HINT.has_point(pos) and shift.selected.is_empty():
		return Action.HINT
	elif UNDO.has_point(pos) and not shift.history.is_empty():
		return Action.UNDO
	elif ACTION.has_point(pos) and not shift.selected.is_empty():
		return Action.SEND
	return NONE


func _activate(action: int) -> void:
	if action != Action.HINT:
		advice.clear()
	match action:
		Action.GUIDE:
			helping = not helping
			return
		Action.HINT:
			if not advice.is_empty():
				advice.clear()
				return
			advice = shift.suggest()
			if not advice.is_empty():
				shift.hints += 1
		Action.UNDO:
			shift.undo()
		Action.BONUS:
			ads.request()
			return
		Action.MENU:
			choosing = not choosing
			return
		Action.SEND:
			campaign.send()
		Action.NEXT:
			if not campaign.select(shift.level + 1):
				choosing = true
				return
		Action.AGAIN:
			shift.reset()
		_:
			campaign.select(action - Action.PICK)
			choosing = false
	_save()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_press(event.index, event.position - origin(), event.pressed, event.canceled)
	elif event is InputEventScreenDrag and event.index == pointer:
		_drag(event.position - origin())
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_press(MOUSE, event.position - origin(), event.pressed, event.canceled)
	elif event is InputEventMouseMotion and pointer == MOUSE:
		_drag(event.position - origin())


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_MOUSE_EXIT:
		_cancel()


func _drag(pos: Vector2) -> void:
	finger = pos
	queue_redraw()


func _press(id: int, pos: Vector2, down: bool, canceled: bool) -> void:
	if down and not canceled and pointer == NONE:
		pressed_action = _action_at(pos)
		if pressed_action == NONE:
			var slot := slot_at(pos)
			if helping or choosing or shift.finished() or shift.item_at(slot) == Shift.EMPTY:
				return
			if slot == Shift.INTAKE and shift.intake_full():
				return
			source = slot
		pointer = id
		_drag(pos)
	elif pointer == id and (not down or canceled):
		if not canceled:
			if pressed_action != NONE and _action_at(pos) == pressed_action:
				_activate(pressed_action)
			elif source != NONE and shift.move(source, slot_at(pos)):
				advice.clear()
				_save()
		_cancel()


func _cancel() -> void:
	pointer = NONE
	source = NONE
	pressed_action = NONE
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#392932") if campaign.gold_theme else Color("#102838"))
	# Keep the play area centered on taller phones and wider tablets.
	draw_set_transform(origin())
	_header()
	if save_failed:
		label_at("Не удалось сохранить прогресс", 0, 1272, 24, GOLD, 720)
	if helping:
		_guide()
		return
	if choosing:
		_shift_list()
		return
	if shift.finished():
		_results()
		return
	_ticket()
	_floor()
	_docks()
	_button(ACTION, "Отправить", not shift.selected.is_empty())
	_button(HINT, "Скрыть" if not advice.is_empty() else "Подсказка", shift.selected.is_empty())
	_button(UNDO, "Назад · %d" % shift.history.size(), not shift.history.is_empty())
	for slot in Shift.SIZE + 2:
		var item := shift.item_at(slot)
		if slot == Shift.INTAKE and shift.intake_full():
			continue
		if item != Shift.EMPTY and slot != source:
			crate(item, center(slot), slot in shift.selected)
	var dock := shift.dock()
	if dock != NONE and shift.selected.is_empty():
		var at := center(dock)
		panel(Rect2(at - Vector2(61, 61), Vector2(122, 122)), Color.TRANSPARENT, 18, GOLD, 6)
		var pin := at + Vector2(40, -40)
		draw_circle(pin, 24, INK)
		draw_circle(pin, 20, GOLD)
		if shift.dock_item() == NONE:
			star(pin, 17, INK)
		else:
			symbol(shift.dock_item(), pin, 0.46)
	if not advice.is_empty() and source == NONE:
		for i in 2:
			var at := center(advice[i])
			panel(Rect2(at - Vector2(60, 60), Vector2(120, 120)), Color.TRANSPARENT, 17,
					GOLD if i == 0 else MINT, 7)
		guide_arrow(center(advice[0]), center(advice[1]))
	if source != NONE:
		var target := slot_at(finger)
		if shift.can_move(source, target):
			panel(Rect2(center(target) - Vector2(59, 59), Vector2(118, 118)),
					Color(0.4, 1, 0.7, 0.2), 14, MINT, 4)
		crate(shift.item_at(source), finger - Vector2(0, 34 if pointer != MOUSE else 0))


func _header() -> void:
	panel(MENU, Color("#204659"), 22)
	draw_texture_rect(LOGO, Rect2(40, 22, 82, 82), false)
	label_at("Склад на смене", 131, 57, 34, PAPER)
	label_at("Смена %d из %d" % [shift.level + 1, Campaign.COUNT], 131, 94, 29, GOLD)
	for y in [48, 63, 78]:
		panel(Rect2(446, y, 42, 5), PAPER, 2)
	panel(Rect2(536, 35, 148, 58), Color("#204659"), 29)
	label_at("?", 546, 77, 34, MINT, 44)
	label_at("%d / 5" % shift.completed, 593, 76, 33, Color.WHITE)


func _ticket() -> void:
	var need := shift.order()
	panel(Rect2(36, 134, 648, 184), INK.darkened(0.45), 24)
	panel(Rect2(36, 126, 648, 184), PAPER, 24)
	label_at("ЗАКАЗ № %d" % (shift.completed + 1), 65, 175, 31, INK)
	star(Vector2(443, 162), 19, Color("#df8d26"))
	label_at("Ходы  %d / %d" % [shift.moves, shift.target_moves()], 473, 173, 25, INK)
	draw_dashed_line(Vector2(60, 195), Vector2(660, 195), Color("#cdbf9e"), 3, 10)
	var part := 612.0 / (3 - need.count(0))
	var left := 54.0
	for kind in need.size():
		if need[kind] == 0:
			continue
		var point := Vector2(left + part / 2 - 54, 252)
		draw_circle(point, 36, PAINT[kind])
		symbol(kind, point, 0.72)
		label_at(NAMES[kind], point.x + 47, 244, 24, INK)
		label_at("× %d" % need[kind], point.x + 47, 282, 34, INK)
		left += part


func _floor() -> void:
	var ready_to_send := not shift.selected.is_empty()
	var hint := "Соедините коробки сторонами"
	if ready_to_send:
		hint = "Заказ собран! Можно отправлять"
	elif not advice.is_empty():
		hint = "Перенесите коробку по стрелке"
	elif shift.dock_item() != NONE:
		hint = "В золотую рамку — " + NAMES[shift.dock_item()].to_lower()
	elif shift.dock() != NONE:
		hint = "Включите клетку со звездой в заказ"
	elif shift.intake_full():
		hint = "Используйте запас для перестановки"
	elif shift.level > 0 and shift.cursor == 0 and shift.completed == 0:
		hint = "Полосатые клетки закрыты"
	elif (shift.level == 0 and shift.cursor == 0 and shift.board[6] == Shift.Item.SHOES
			and shift.board[7] == Shift.Item.CUP):
		hint = "Перетащите обувь с приёмки"
	label_at(hint, 0, 367, 30, MINT if ready_to_send else MUTED, 720, false)
	panel(Rect2(26, 385, 668, 538), Color("#091c29"), 27)
	panel(Rect2(26, 377, 668, 538), Color("#416275"), 27, Color("#587c8a"), 3)
	for slot in Shift.SIZE:
		var pos := center(slot)
		var rect := Rect2(pos - Vector2(59, 59), Vector2(118, 118))
		if slot in shift.layout.blocked:
			panel(rect, INK, 14)
			for offset in [-32, 32]:
				for i in 5:
					var v := pos + Vector2(-32 + 16 * i, offset)
					draw_line(v + Vector2(-6, 10), v + Vector2(6, -10), GOLD, 9, true)
			label_at("×", pos.x - 59, pos.y + 13, 42, MUTED, 118)
			continue
		panel(rect, Color("#183647"), 14, Color("#132f40"), 3)
		draw_line(pos - Vector2(9, 0), pos + Vector2(9, 0), Color("#305163"), 4)
		draw_line(pos - Vector2(0, 9), pos + Vector2(0, 9), Color("#305163"), 4)
	for y in [389, 903]:
		for side in [64, 548]:
			for i in 7:
				var p := Vector2(side + 17 * i, y)
				draw_line(p - Vector2(4, -5), p + Vector2(4, -5), GOLD, 8, true)


func _docks() -> void:
	label_at("ПРИЁМКА", 30, 960, 27, GOLD, 300)
	label_at("ЗАПАС", 390, 960, 27, MUTED, 300)
	panel(Rect2(36, 972, 288, 127), Color("#081d2b"), 18)
	for i in 10:
		panel(Rect2(47 + 27 * i, 981, 20, 108), Color("#2a4b60"), 10)
		panel(Rect2(50 + 27 * i, 991, 4, 88), Color("#406177"), 2)
	if shift.item_at(Shift.INTAKE) == Shift.EMPTY or shift.intake_full():
		panel(Rect2(99, 1002, 162, 58), INK, 15)
		label_at("Пауза" if shift.intake_full() else "Пусто", 99, 1042, 29, MUTED, 162)
	for offset in campaign.preview_count():
		var index := shift.cursor + offset + 1
		if index < shift.layout.queue.size():
			var pos := Vector2(360, 1002 + offset * 60)
			if offset == 0:
				label_at("ДАЛЕЕ", 312, 957, 20, MUTED, 96)
			draw_circle(pos, 27, PAINT[shift.layout.queue[index]])
			symbol(shift.layout.queue[index], pos, 0.55)
	panel(Rect2(396, 972, 288, 127), Color("#183748"), 18, Color("#446777"), 3)
	for x in [445, 635]:
		for y in [997, 1073]:
			var p := Vector2(x, y)
			draw_line(p, p + Vector2(signf(540 - x) * 22, 0), MUTED, 4)
			draw_line(p, p + Vector2(0, signf(1035 - y) * 18), MUTED, 4)
	label_at("+", 396, 1050, 48, MUTED, 288)


func _button(rect: Rect2, caption: String, enabled: bool) -> void:
	var face := MINT if enabled else Color("#375566")
	if rect == HINT and enabled:
		face = GOLD
	elif rect == UNDO and enabled:
		face = Color("#84d8fa")
	if rect == AGAIN:
		face = GOLD
	var text_color := INK if enabled else Color("#aec4cd")
	var pushed := pressed_action != NONE and rect.has_point(finger)
	panel(Rect2(rect.position + Vector2(0, 8), rect.size), face.darkened(0.45), 24)
	if pushed:
		rect.position.y += 6
	panel(rect, face, 24)
	var pixels := 38
	if rect.size == HINT.size:
		pixels = 26
	elif rect.size == ACTION.size or rect.size == BONUS.size:
		pixels = 32
	label_at(caption, rect.position.x, rect.get_center().y + pixels * 0.34, pixels, text_color, rect.size.x)


func _shift_list() -> void:
	label_at("Выберите смену", 48, 191, 42, PAPER)
	star(Vector2(512, 177), 24, GOLD)
	var total := 0
	for score in campaign.best:
		total += score
	label_at("%d / 18" % total, 548, 190, 32, GOLD)
	for i in Campaign.COUNT:
		var rect := row_rect(i)
		var open := i <= campaign.cleared
		var g := campaign.shifts[i]
		var y := rect.position.y
		var color := PAPER if open else MUTED
		panel(rect, Color("#204659") if open else Color("#163345"), 20,
				GOLD if i == shift.level else Color.TRANSPARENT, 3)
		draw_circle(Vector2(111, y + 58), 36, MINT if i < campaign.cleared else INK)
		label_at(str(i + 1), 75, y + 71, 37, INK if i < campaign.cleared else color, 72)
		label_at(g.layout.title, 172, y + 52, 34, color)
		var boxes: int = g.layout.start.size() + g.layout.queue.size()
		label_at("Коробок: %d    Закрыто клеток: %d" % [boxes, g.layout.blocked.size()], 172, y + 91, 23, MUTED, 0, false)
		if g.finished():
			for j in 3:
				star(Vector2(560 + j * 38, y + 53), 19, GOLD if j < campaign.best[i] else MUTED)
		elif open:
			label_at("%d / 5" % g.completed, 537, y + 69, 29, GOLD, 113)
		else:
			draw_arc(Vector2(602, y + 52), 13, PI, TAU, 20, MUTED, 5, true)
			panel(Rect2(582, y + 50, 40, 30), MUTED, 6)
	_button(BACK, "Вернуться", true)


func _results() -> void:
	var final := shift.level == Campaign.COUNT - 1
	panel(Rect2(48, 220, 624, 830), PAPER, 36)
	for i in 3:
		star(Vector2(234 + i * 126, 337 if i == 1 else 359), 64, Color("#ed9e22") if i < shift.stars() else Color("#d6c6a9"))
	label_at("Все смены пройдены!" if final else "Смена завершена!", 0, 478, 47, INK, 720)
	label_at("Заказы 5 / 5     Ходы %d / %d" % [shift.moves, shift.target_moves()], 0, 545, 33, INK, 720)
	label_at("Подсказок: %d     Рекорд: %d из 3" % [shift.hints, campaign.best[shift.level]], 0, 600, 29, INK, 720, false)
	var upgrades := ["Видна следующая коробка", "Можно отменить два хода",
			"Видны две следующие коробки", "Можно отменить три хода",
			"Открыта последняя смена", "Соберите все 18 звёзд"]
	var progress_text: String = upgrades[shift.level]
	if final and campaign.best.count(3) == Campaign.COUNT:
		progress_text = "Все 18 звёзд собраны!"
	label_at(progress_text, 0, 683, 31, INK, 720)
	_button(NEXT, "Выбрать смену" if final else "Дальше", true)
	_button(AGAIN, "Заново", true)
	if not campaign.gold_theme and ads.available():
		_button(BONUS, "Реклама за новую тему", true)



func _guide() -> void:
	panel(Rect2(36, 140, 648, 913), PAPER, 28)
	label_at("Как играть", 0, 212, 43, INK, 720)
	var lines := [
		["Сборка", "Соберите товары из заказа рядом.", "Соединяйте их сторонами клеток."],
		["Ходы", "Лишнюю коробку перенесите в запас.", "«Назад» отменяет ход до отправки."],
		["С третьей смены", "Соберите заказ на золотой клетке.", "С пятой смены учитывайте её значок."],
		["Подсказка", "Тяните коробку по стрелке.", "Подсказки бесплатны на всех сменах."],
		["Три звезды", "За смену, за цель по ходам и за игру", "без подсказок — по одной звезде."],
	]
	for i in lines.size():
		var y := 282 + i * 158
		label_at(lines[i][0], 70, y, 34, INK)
		label_at(lines[i][1], 70, y + 46, 28, INK, 0, false)
		label_at(lines[i][2], 70, y + 84, 28, INK, 0, false)
	_button(BACK, "Вернуться", true)
