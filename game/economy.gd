extends RefCounted

const Delivery := preload("res://game/delivery.gd")

enum Upgrade { HISTORY, FORECAST, ROUTING, MENTOR }

const SHOP := [
	["Журнал", "На две отмены больше", 45],
	["Диспетчер", "Ещё одна коробка в прогнозе", 80],
	["Маршрутизатор", "Ещё 6 ходов для звезды", 120],
	["Наставник", "Первая подсказка без штрафа", 175],
]
const GOODS := ["Обувь", "Посуда", "Книги"]
const PAY := [15, 25, 40]
const ORDER_PAY := 5
const FIRST_PAY := 20

var routes: Array[Delivery] = []
var cups := 0
var puzzle := preload("res://game/daily_puzzle.gd").new()
var coins := 0
var owned := [false, false, false, false]
var day := -1
var progress := [0, 0, 0]
var claimed := [false, false, false]


static func today() -> int:
	# Use the device's civil date, independent of DST and network access.
	return floori(Time.get_unix_time_from_datetime_dict(Time.get_date_dict_from_system()) / 86400.0)


static func week(date: int) -> int:
	# The Unix epoch began on Thursday. Start the new week on Monday.
	return floori((date + 3) / 7.0)


func _start_week(date: int) -> void:
	routes.clear()
	for i in Delivery.MAPS.size():
		routes.append(Delivery.new(i, week(date)))


func victories() -> int:
	var total := 0
	for route in routes:
		total += int(route.best > 0)
	return total


func drive(index: int, direction: int) -> int:
	if index < 0 or index >= routes.size():
		return -1
	var first := routes[index].best == 0
	var gain := routes[index].drive(direction)
	if gain > 0:
		coins += gain
		if first and victories() == routes.size():
			cups += 1
	return gain


func refresh(date: int) -> bool:
	if date <= day:
		return false
	# Settle completed tasks before replacing the previous day's goals.
	if day >= 0:
		for i in PAY.size():
			claim(i)
	if routes.is_empty() or week(day) != week(date):
		_start_week(date)
	day = date
	puzzle.begin(day)
	progress.fill(0)
	claimed.fill(false)
	return true


func task_name(i: int) -> String:
	match i:
		0: return "Отправьте заказы"
		1: return "Отгрузите товар «%s»" % GOODS[day % 3]
		_: return "Завершите смену" if day % 2 == 0 else "Отправьте коробки"


func goal(i: int) -> int:
	match i:
		0: return 2 + day % 2
		1: return 4 + day % 3
		_: return 1 if day % 2 == 0 else 18


func deliver(order: Array, finished: bool, first: bool) -> int:
	var gain := ORDER_PAY + (FIRST_PAY if first and finished else 0)
	coins += gain
	var boxes := 0
	for count in order:
		boxes += count
	var delta := [1, order[day % 3], int(finished) if day % 2 == 0 else boxes]
	for i in 3:
		progress[i] = mini(goal(i), progress[i] + delta[i])
	return gain


func ready(i: int) -> bool:
	return i >= 0 and i < 3 and not claimed[i] and progress[i] >= goal(i)


func claim(i: int) -> int:
	if not ready(i):
		return 0
	claimed[i] = true
	coins += PAY[i]
	return PAY[i]


func buy(i: int) -> bool:
	if i < 0 or i >= SHOP.size() or owned[i] or coins < SHOP[i][2]:
		return false
	coins -= SHOP[i][2]
	owned[i] = true
	return true


func puzzle_move(a: int, b: int) -> int:
	var reward := puzzle.play(a, b)
	if reward > 0:
		coins += reward
	return reward


func snapshot() -> Dictionary:
	var records := []
	for route in routes:
		records.append(route.snapshot())
	return {"routes": records, "cups": cups, "puzzle": puzzle.snapshot(), "coins": coins, "owned": owned.duplicate(), "day": day,
			"progress": progress.duplicate(), "claimed": claimed.duplicate()}


static func _valid_number(value: Variant, limit: int) -> bool:
	return (typeof(value) in [TYPE_INT, TYPE_FLOAT] and value >= 0
			and value <= limit and value == int(value))


func restore(data: Variant) -> bool:
	if not data is Dictionary or not _valid_number(data.get("coins"), 1000000000):
		return false
	if not _valid_number(data.get("day"), 3652059):
		return false
	for key in ["owned", "progress", "claimed"]:
		if not data.get(key) is Array or data[key].size() != (SHOP.size() if key == "owned" else 3):
			return false
	for flag in data.owned + data.claimed:
		if not flag is bool:
			return false
	var loaded := preload("res://game/daily_puzzle.gd").new()
	loaded.begin(int(data.day))
	if data.has("puzzle") and not loaded.restore(data.puzzle):
		return false
	puzzle = loaded
	day = int(data.day)
	_start_week(day)
	if not _valid_number(data.get("cups", 0), 1000000):
		return false
	cups = int(data.get("cups", 0))
	if data.has("routes"):
		if not data.routes is Array or data.routes.size() != routes.size():
			return false
		for i in routes.size():
			if not routes[i].restore(data.routes[i]):
				return false
		if victories() == routes.size() and cups == 0:
			return false
	for i in 3:
		if not _valid_number(data.progress[i], goal(i)):
			return false
		if data.claimed[i] and data.progress[i] != goal(i):
			return false
		progress[i] = int(data.progress[i])
	coins = int(data.coins)
	owned = data.owned.duplicate()
	claimed = data.claimed.duplicate()
	return true
