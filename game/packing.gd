extends RefCounted

# A second, untimed part of the order. The manifest never consumes stock
# until the player accepts the loaded truck.
const INTRO := [34, 40, 45, 50, 55, 60, 65, 70, 75, 80, 85, 90, 95]
const RULES := ["Неизвестный груз", "Холодная полка", "Склад по цветам", "Хрупкий груз", "Двойная коробка", "Робот-помощник", "Возвраты", "По весу", "Два маршрута", "Заказ Скотча", "Парные коробки", "Международный рейс", "Последняя проверка"]
var tier := 0
var manifest := []
var pads := []
var placed := []
var locked := false
var returned := false
var robot_used := false
var mirrored := false
var route_chosen := false
var message := ""
var hint := -1


static func required(level: int, order: int) -> bool:
	return level >= 34 and (order == 1 or (order == 4 and level%10 == 9))


func begin(level: int, order: int, batch: Array) -> void:
	tier = INTRO.bsearch(level,false)-1
	placed.clear()
	manifest.clear()
	pads.clear()
	robot_used = false
	mirrored = false
	message = ""
	hint = -1
	locked = true
	returned = tier < 6
	route_chosen = tier < 8
	var items := batch.duplicate()
	items.sort()
	var offset := (level+order)%3
	# Two bays on each of three shelves. Each parcel has at least one
	# legal assignment by construction, including the two-cell pallets.
	for row in 3:
		for col in 2:
			var id := 2*row+col
			var width := 2 if tier >= 4 and (id+level)%3 == 0 else 1
			var tag := (row+col+offset)%3
			var kind: int = items[id%items.size()]
			var part := {"kind":kind,"tag":tag,"row":row,"width":width,"pair":false}
			pads.append(part.duplicate())
			manifest.append(part)
	# Combined freight is stowed in adjacent bays. Adjacent parcels use the
	# same shelf and can always be loaded in their original order.
	if tier >= 10:
		manifest[2].pair = true
		manifest[3].pair = true
	var order_ids := [4,0,2,3,5,1] if level%2 else [1,5,2,3,0,4]
	var sorted := []
	for i in order_ids:
		sorted.append(manifest[i])
	manifest = sorted


func fits(index: int, bay: int, path: Array) -> bool:
	if bay < 0 or bay >= 6 or bay in path:
		return false
	var p: Dictionary = manifest[index]
	var pad: Dictionary = pads[bay]
	if p.width > pad.width:
		return false
	if tier >= 1 and (p.row == 2) != (pad.row == 2):
		return false
	if tier >= 2 and p.tag != pad.tag:
		return false
	if tier >= 3 and p.row == 0 and pad.row != 0:
		return false
	if tier >= 7 and p.row != pad.row:
		return false
	if tier >= 9 and p.row == 1 and pad.kind != p.kind:
		return false
	if p.pair and index == 3 and path[2] != (bay ^ 1):
		return false
	return true


func solve(path: Array) -> int:
	if path.size() == 6:
		return 6
	for i in 6:
		if fits(path.size(),i,path) and solve(path+[i]) >= 0:
			return i
	return -1


func done() -> bool:
	return placed.size() == 6


func instruction() -> String:
	if done():
		return "Обе части собраны. Можно отправлять!"
	if not route_chosen:
		return "Выберите ворота. Справа кузов развёрнут"
	if not returned:
		return "Коснитесь возврата, чтобы освободить кузов"
	if locked:
		return "Снимите ленту касанием, чтобы узнать груз"
	var p: Dictionary = manifest[placed.size()]
	if p.pair and placed.size()==3:
		return "Поставьте вторую коробку рядом с первой"
	if tier >= 9 and p.row==1:
		return "Для Скотча — совместите товар и букву"
	if tier >= 7:
		return "Совместите вес, размер коробки и букву"
	if tier >= 4 and p.width==2:
		return "Длинная коробка занимает две секции"
	if tier >= 3 and p.row==0:
		return "Хрупкое ставьте только наверх"
	if tier >= 1 and p.row==2:
		return "Заморозка — только на нижнюю полку"
	if tier >= 2:
		return "Найдите такую же букву на обычной полке"
	return "Коснитесь свободного места для коробки"


func place(i: int) -> bool:
	message = ""
	hint = -1
	if done() or not route_chosen or not returned or locked:
		return false
	if not fits(placed.size(),i,placed) or solve(placed+[i]) < 0:
		message = "Здесь не поместится весь заказ. Нажмите «Совет»"
		return false
	placed.append(i)
	return true


func choose_route(right: bool) -> void:
	if route_chosen:
		return
	route_chosen = true
	mirrored = right
	if right:
		manifest.reverse()


func snapshot() -> Dictionary:
	return {"route":route_chosen,"right":mirrored,"locked":locked,"returned":returned,
		"robot":robot_used,"placed":placed.duplicate()}


func resume(data: Dictionary) -> bool:
	for key in ["route","right","locked","returned","robot"]:
		if not data.get(key) is bool:
			return false
	if not data.get("placed") is Array or data.placed.size() > 6:
		return false
	if data.route:
		choose_route(data.right)
	locked = data.locked
	returned = data.returned
	robot_used = data.robot
	for i in data.placed:
		if typeof(i) not in [TYPE_INT,TYPE_FLOAT] or i != int(i) or not place(int(i)):
			return false
	return true
