extends RefCounted

# Levels follow completed shifts, even when the player replays an earlier shift.
const LEVELS := ["Гараж", "Малая база", "Терминал", "Логистический парк", "Флагман"]
const MILESTONES := [0, 1, 4, 10, 18]
enum Decor { LIGHTS, PLANTS, VAN, SIGN }
const DECOR := [
	["Огни рампы", 25],
	["Зимний сад", 50],
	["Бирюзовый фургон", 80],
	["Неоновая вывеска", 120],
]
# Name, requirement, target, one-time reward.
const MEDALS := [
	["Первые шаги", "Отправить заказ", 1, 15],
	["Смена сдана", "Пройти смену", 1, 20],
	["Точно в цель", "Взять 3 звезды за смену", 1, 30],
	["Сортировщик", "Решить пазл дня", 1, 20],
	["Дизайнер", "Купить украшение", 1, 15],
	["Большой склад", "Пройти 4 смены", 4, 30],
	["Звёздный путь", "Собрать 30 звёзд", 30, 45],
	["Технопарк", "Пройти смену 17", 17, 50],
	["Праздник", "Пройти смену 21", 21, 60],
	["Директор", "Пройти все смены", 24, 100],
]

var owned := [false, false, false, false]
var enabled := [false, false, false, false]
var claimed := []
var solved_puzzle := false


func _init() -> void:
	claimed.resize(MEDALS.size())
	claimed.fill(false)


static func rank_for(cleared: int) -> int:
	return MILESTONES.bsearch(cleared, false) - 1


func decorate(index: int, wallet: RefCounted) -> bool:
	if index < 0 or index >= DECOR.size():
		return false
	if not owned[index]:
		var cost: int = DECOR[index][1]
		if wallet.coins < cost:
			return false
		wallet.coins -= cost
		owned[index] = true
	enabled[index] = not enabled[index]
	return true


func snapshot() -> Dictionary:
	return {"owned": owned.duplicate(), "enabled": enabled.duplicate(),
			"claimed": claimed.duplicate(), "solved_puzzle": solved_puzzle}


func restore(data: Variant) -> bool:
	if not data is Dictionary or not data.get("solved_puzzle") is bool:
		return false
	for key in ["owned", "enabled", "claimed"]:
		var size := MEDALS.size() if key == "claimed" else DECOR.size()
		if not data.get(key) is Array or data[key].size() != size:
			return false
		for flag in data[key]:
			if not flag is bool:
				return false
	for i in DECOR.size():
		if data.enabled[i] and not data.owned[i]:
			return false
	owned = data.owned.duplicate()
	enabled = data.enabled.duplicate()
	claimed = data.claimed.duplicate()
	solved_puzzle = data.solved_puzzle
	return true
