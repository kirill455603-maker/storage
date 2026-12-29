extends "res://game/art.gd"

const Shift := preload("res://game/shift.gd")
const LOGO := preload("res://game/icon.svg")
const NAMES := ["Обувь", "Посуда", "Книги"]
const SLOT := 126
const FIRST := Vector2(108, 459)
const INTAKE_CENTER := Vector2(180, 1031)
const RESERVE_CENTER := Vector2(540, 1031)
const ACTION := Rect2(36, 1143, 648, 100)
const AGAIN := Rect2(100, 796, 520, 100)
const NONE := -1
const MOUSE := -2

var shift := Shift.new()
var pointer := NONE
var source := NONE
var finger := Vector2.ZERO
var pressing := false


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


func action_rect() -> Rect2:
	return AGAIN if shift.finished() else ACTION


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
		pressing = action_rect().has_point(pos) and (shift.finished() or not shift.selected.is_empty())
		if not pressing:
			var slot := slot_at(pos)
			if shift.finished() or shift.item_at(slot) == Shift.EMPTY:
				return
			source = slot
		pointer = id
		_drag(pos)
	elif pointer == id and (not down or canceled):
		if not canceled:
			if pressing and action_rect().has_point(pos):
				if shift.finished():
					shift.reset()
				else:
					shift.send()
			elif source != NONE:
				shift.move(source, slot_at(pos))
		_cancel()


func _cancel() -> void:
	pointer = NONE
	source = NONE
	pressing = false
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#102838"))
	# Keep the play area centered on taller phones and wider tablets.
	draw_set_transform(origin())
	_header()
	if shift.finished():
		_results()
		return
	_ticket()
	_floor()
	_docks()
	_button(ACTION, "Отправить", not shift.selected.is_empty())
	for slot in Shift.SIZE + 2:
		var item := shift.item_at(slot)
		if item != Shift.EMPTY and slot != source:
			crate(item, center(slot), slot in shift.selected)
	if source != NONE:
		var target := slot_at(finger)
		if shift.can_move(source, target):
			panel(Rect2(center(target) - Vector2(59, 59), Vector2(118, 118)),
					Color(0.4, 1, 0.7, 0.2), 14, MINT, 4)
		crate(shift.item_at(source), finger - Vector2(0, 34 if pointer != MOUSE else 0))


func _header() -> void:
	draw_texture_rect(LOGO, Rect2(28, 22, 86, 86), false)
	label_at("Склад на смене", 125, 80, 46, PAPER)
	panel(Rect2(536, 35, 148, 58), Color("#204659"), 29)
	tick(Vector2(566, 65), MINT)
	label_at("%d / 5" % shift.completed, 593, 76, 33, Color.WHITE)


func _ticket() -> void:
	var need := shift.order()
	panel(Rect2(36, 134, 648, 184), INK.darkened(0.45), 24)
	panel(Rect2(36, 126, 648, 184), PAPER, 24)
	label_at("ЗАКАЗ № %d" % (shift.completed + 1), 65, 175, 31, INK)
	var x := 647
	for i in [3, 1, 4, 1, 2, 2, 4, 2, 1, 3, 2, 1, 3, 1, 1, 3, 4, 1, 2]:
		draw_rect(Rect2(x, 148, i * 2, 30), INK)
		x -= i * 2 + 4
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
	elif shift.cursor == 0 and shift.board[6] == Shift.Item.SHOES and shift.board[7] == Shift.Item.CUP:
		hint = "Перетащите обувь с приёмки"
	label_at(hint, 0, 367, 30, MINT if ready_to_send else MUTED, 720, false)
	panel(Rect2(26, 385, 668, 538), Color("#091c29"), 27)
	panel(Rect2(26, 377, 668, 538), Color("#416275"), 27, Color("#587c8a"), 3)
	for slot in Shift.SIZE:
		var pos := center(slot)
		var rect := Rect2(pos - Vector2(59, 59), Vector2(118, 118))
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
	if shift.item_at(Shift.INTAKE) == Shift.EMPTY:
		panel(Rect2(99, 1002, 162, 58), INK, 15)
		label_at("Пусто", 99, 1042, 29, MUTED, 162)
	panel(Rect2(396, 972, 288, 127), Color("#183748"), 18, Color("#446777"), 3)
	for x in [445, 635]:
		for y in [997, 1073]:
			var p := Vector2(x, y)
			draw_line(p, p + Vector2(signf(540 - x) * 22, 0), MUTED, 4)
			draw_line(p, p + Vector2(0, signf(1035 - y) * 18), MUTED, 4)
	label_at("+", 396, 1050, 48, MUTED, 288)


func _button(rect: Rect2, caption: String, enabled: bool) -> void:
	var face := MINT if enabled else Color("#375566")
	var text_color := INK if enabled else Color("#aec4cd")
	var pushed := pressing and rect.has_point(finger)
	panel(Rect2(rect.position + Vector2(0, 8), rect.size), face.darkened(0.45), 24)
	if pushed:
		rect.position.y += 6
	panel(rect, face, 24)
	var offset := 0
	if not shift.finished():
		truck(rect.get_center() - Vector2(129, 1), text_color, face)
		offset = 40
	label_at(caption, rect.position.x + offset, rect.position.y + 64, 41, text_color, rect.size.x)


func _results() -> void:
	panel(Rect2(48, 295, 624, 670), PAPER, 36)
	draw_circle(Vector2(360, 419), 78, MINT)
	tick(Vector2(360, 419), INK, 3.6)
	label_at("Смена завершена!", 0, 584, 52, INK, 720)
	label_at("Отправлено заказов", 0, 657, 34, INK, 720, false)
	label_at("%d из 5" % shift.completed, 0, 743, 64, INK, 720)
	_button(AGAIN, "Заново", true)
