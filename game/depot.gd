extends RefCounted

# Levels follow completed shifts, even when the player replays an earlier shift.
const LEVELS := ["Старый гараж", "Небольшой склад", "Городской склад", "Логистический центр", "Автоматизированный склад", "Международный терминал", "Логистическая империя"]
const MILESTONES := [0, 1, 4, 10, 18, 26, 34]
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
	["Директор", "Пройти 24 смены", 24, 100],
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
	return {"gifts": gifts.duplicate(), "wear": wear.duplicate(), "owned": owned.duplicate(), "enabled": enabled.duplicate(),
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
	var items = data.get("gifts", [])
	var equipped = data.get("wear", empty_slots())
	if not valid_home(items, equipped):
		return false
	gifts.assign(items)
	wear.assign(equipped)
	owned = data.owned.duplicate()
	enabled = data.enabled.duplicate()
	claimed = data.claimed.duplicate()
	solved_puzzle = data.solved_puzzle
	return true


const GROUPS := ["Лежанка", "Домик", "Когтеточка", "Игрушка", "Миска", "Коврик", "Кепка", "Ошейник", "Костюм"]
const STYLES := ["Мята", "Мандарин", "Звёздная ночь"]
const PRICES := [15, 55, 120]
const STAMPS := [0, 3, 12]
var gifts: Array[int] = []
var wear: Array[int] = empty_slots()


static func empty_slots() -> Array[int]:
	return [-1,-1,-1,-1,-1,-1,-1,-1,-1]


static func valid_home(items: Variant, equipped: Variant) -> bool:
	if not items is Array or not equipped is Array or equipped.size() != GROUPS.size() or items.size() > 27:
		return false
	var seen := {}
	for item in items + equipped:
		if typeof(item) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(item) or int(item) != item or item < -1 or item >= 27:
			return false
	for item in items:
		if item < 0 or seen.has(int(item)):
			return false
		seen[int(item)] = true
	for group in GROUPS.size():
		var id := int(equipped[group])
		if id != -1 and (not seen.has(id) or floori(id / 3.0) != group):
			return false
	return true


func furnish(id: int, wallet: RefCounted, prints: int) -> bool:
	if id < 0 or id >= 27:
		return false
	var group := floori(id / 3.0)
	var tier := id % 3
	if id not in gifts:
		if prints < STAMPS[tier] or wallet.coins < PRICES[tier]:
			return false
		wallet.coins -= PRICES[tier]
		gifts.append(id)
	wear[group] = -1 if wear[group] == id else id
	return true
