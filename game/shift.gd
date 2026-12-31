extends RefCounted

enum Item { SHOES, CUP, BOOK, TECH, FLOWERS, GIFTS }

const WIDTH := 5
const HEIGHT := 4
const SIZE := WIDTH * HEIGHT
const INTAKE := 80
const RESERVE := 81
const FLOORS := [Vector2i(5,4), Vector2i(6,4), Vector2i(6,5), Vector2i(7,6),
		Vector2i(8,6), Vector2i(9,7), Vector2i(10,8)]
# Append each new strip. Original route, scanner and save IDs never move.
static var positions: Array[Vector2i] = []
static var indices := {}
static var neighbors := []
var rank := 0
var dimensions: Vector2i = FLOORS[0]
var pallets := []
var turns := 0
var bundle := [Vector2i.ZERO]
# Rows are separated by a slash. Read each shape in connected order so
# every prefix, including the saved pallet, can be validated independently.
const PATTERNS := [
	[], ["#"], ["##"], ["##/#.", "###"],
	["####", "##/##", "###/.#.", "#../###", "..#/###", ".##/##.", "##./.##"],
	["###/#.#", ".#./###/.#.", "###/.#./.#.", "#../#../###", "##./.##/..#",
	 "##/##/#.", "####/.#..", ".##/##./.#."],
	["###/###", "####/#..#", "###/.#./.##", "##./.##/.##", "####/.##.", "#.../####/...#"],
	["####/###.", "###/#.#/#.#", ".#./###/.#./.##", "####/.#../.##.", "##../.##./..##/...#", "####/#..#/...#"]
]
static var shapes := []


static func _parse_shape(pattern: String) -> Array:
	var pending := []
	var rows := pattern.split("/")
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] == "#":
				pending.append(Vector2i(x,y))
	var anchor: Vector2i = pending.front()
	var shape := [Vector2i.ZERO]
	pending.pop_front()
	for i in range(pattern.length()):
		if i >= shape.size():
			break
		for dir in [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]:
			var next: Vector2i = shape[i] + dir
			if next + anchor in pending:
				shape.append(next)
				pending.erase(next + anchor)
	assert(pending.is_empty())
	return shape

const EMPTY := -1

const S := Item.SHOES
const C := Item.CUP
const B := Item.BOOK
const T := Item.TECH
const F := Item.FLOWERS
const G := Item.GIFTS

# Quantities use Item order. Each queue also contains stock for later orders.
static var LEVELS := [
	{
		"title": "Приёмка", "blocked": [],
		"tip": "Соберите заказ из соседних коробок",
		"orders": [[2, 1, 0], [0, 1, 2], [2, 1, 1], [1, 2, 1], [2, 1, 2]],
		"start": {6: S, 7: C, 13: B, 15: C},
		"queue": [S, B, S, B, C, S, B, C, C, S, B, S, C, B, S],
	},
	{
		"title": "Первый затор", "blocked": [7],
		"tip": "Отложите чашку для второго заказа",
		"orders": [[1, 1, 2], [2, 2, 0], [1, 0, 3], [2, 1, 1], [1, 2, 2]],
		"start": {1: B, 5: C, 6: S, 12: S, 18: C},
		"queue": [C, B, B, B, C, S, S, C, B, B, B, S, C, B, S, S],
	},
	{
		"title": "Узкий проход", "blocked": [6, 13],
		"tip": "Включите клетку со звездой в заказ",
		"orders": [[3, 0, 1], [1, 2, 2], [0, 3, 1], [2, 1, 2], [1, 3, 1]],
		"start": {1: S, 2: S, 3: B, 8: C, 11: B, 17: C},
		"queue": [C, B, B, S, S, S, B, C, B, C, S, C, C, B, S, C, C],
	},
	{
		"title": "Пересорт", "blocked": [3, 7, 16],
		"tip": "Звезда смещается после отправки",
		"orders": [[2, 3, 0], [1, 1, 3], [3, 1, 1], [0, 3, 2], [2, 1, 2]],
		"start": {0: S, 4: B, 6: C, 9: S, 10: B, 13: B, 18: C},
		"queue": [B, S, B, C, B, S, S, C, S, C, C, C, B, C, S, C, S, B],
	},
	{
		"title": "Час пик", "blocked": [1, 8, 11, 18],
		"tip": "На золотую клетку нужен товар со значка",
		"orders": [[3, 1, 1], [0, 3, 2], [2, 0, 3], [2, 3, 1], [1, 2, 3]],
		"start": {5: S, 6: S, 7: C, 10: B, 3: B, 9: C, 14: B, 19: C},
		"queue": [B, B, S, B, S, C, C, B, B, S, B, S, S, C, C, B, C, C, S],
	},
	{
		"title": "Полный склад", "blocked": [2, 6, 9, 13, 16],
		"tip": "Оставьте проход к золотой рамке",
		"orders": [[1, 4, 1], [3, 1, 2], [0, 2, 4], [3, 2, 1], [2, 2, 3]],
		"start": {0: S, 3: C, 5: B, 7: B, 10: C, 12: S, 14: S, 17: B, 19: C},
		"queue": [S, C, B, S, S, S, C, B, C, C, B, B, B, B, B, B, S, C, C, S, C, C],
	},
	{
		"title": "Два причала", "blocked": [0, 9, 15, 19], "mode": "dual",
		"tip": "Соедините две рамки одной группой",
		"orders": [[2, 2, 2], [1, 3, 2], [3, 2, 1], [2, 2, 3], [1, 4, 2]],
		"start": {6: S, 7: C, 8: C, 11: B, 17: B, 3: B, 5: C, 14: B},
		"queue": [B, B, S, C, B, S, B, C, C, C, B, C, B, S, S, S, S, C, C, C, C, S, C, S],
	},
	{
		"title": "Переправа", "blocked": [2, 5, 9, 16, 19], "mode": "dual",
		"tip": "Займите оба берега и свяжите их",
		"orders": [[3, 1, 2], [2, 3, 1], [1, 2, 4], [3, 3, 1], [2, 2, 3]],
		"start": {4: C, 17: C, 15: B, 14: S, 13: S, 3: B, 12: B, 8: C, 7: C},
		"queue": [C, S, S, C, C, S, B, C, C, B, B, B, C, S, S, B, S, S, B, B, S, C, B, S],
	},
	{
		"title": "По контуру", "blocked": [2, 7, 10, 17], "mode": "zone",
		"tip": "Заполните голубой контур целиком",
		"orders": [[1, 3, 2], [4, 1, 1], [2, 3, 2], [1, 2, 4], [3, 3, 2]],
		"start": {0: S, 1: S, 6: C, 11: C, 12: B, 9: C, 4: S, 8: C, 16: S, 19: S},
		"queue": [C, S, B, C, B, B, B, C, C, B, B, B, S, C, C, C, B, C, S, S, S, S, B, B],
	},
	{
		"title": "Поворот", "blocked": [0, 5, 10, 14, 18], "mode": "zone",
		"tip": "Начните с изгиба контура",
		"orders": [[2, 2, 3], [2, 2, 3], [3, 2, 2], [1, 3, 3], [2, 4, 1]],
		"start": {6: S, 19: S, 11: S, 15: C, 9: C, 8: C, 16: C, 2: S},
		"queue": [B, C, S, B, B, B, S, C, C, C, B, B, B, B, C, B, S, C, B, S, C, C, S, S, B, B, C],
	},
	{
		"title": "Контроль", "blocked": [1, 5, 12, 19], "mode": "scan",
		"tip": "Поставьте любую коробку на сканер",
		"scanner": 10,
		"orders": [[2, 2, 3], [2, 3, 2], [3, 1, 3], [1, 4, 2], [3, 3, 2]],
		"start": {4: S, 3: C, 8: C, 7: B, 6: B, 11: B, 14: C, 9: B, 15: B},
		"queue": [C, B, S, B, C, S, B, B, S, C, C, S, C, C, C, S, S, S, S, B, S, C, C, C, S, B, B],
	},
	{
		"title": "Инспекция", "blocked": [0, 3, 5, 12, 17], "mode": "scan_dual",
		"tip": "Сканируйте и соедините обе рамки",
		"scanner": 16,
		"orders": [[3, 3, 1], [1, 4, 2], [2, 3, 2], [3, 2, 3], [1, 3, 4]],
		"start": {16: B, 11: C, 7: B, 15: B, 19: S, 14: B, 6: S, 2: B, 9: C, 1: C},
		"queue": [C, C, S, S, B, B, B, S, C, C, C, B, S, C, C, B, C, S, S, B, S, C, C, S, C, B, C],
	},
	{
		"title": "По адресам", "blocked": [1, 5, 10, 19], "mode": "sort",
		"tip": "У каждой клетки свой товар",
		"orders": [[1, 2, 4], [3, 2, 2], [2, 3, 3], [4, 1, 3], [3, 3, 2]],
		"start": {9: S, 8: C, 13: B, 12: B, 7: B, 3: B, 16: S, 15: S},
		"queue": [B, B, C, S, B, C, B, S, B, B, C, C, S, C, C, S, S, C, B, B, B, S, B, C, S, S, S, C, S, C],
	},
	{
		"title": "Маршруты", "blocked": [1, 4, 10, 11, 18], "mode": "sort",
		"tip": "Разложите товары по двум веткам",
		"orders": [[2, 4, 1], [3, 3, 2], [3, 2, 3], [1, 3, 4], [4, 2, 2]],
		"start": {12: B, 13: S, 19: C, 14: C, 16: S, 0: C, 15: B, 3: B, 7: S},
		"queue": [B, S, C, C, S, C, B, C, C, B, C, C, S, B, C, S, S, C, B, S, C, S, B, B, B, C, S, B, S, S],
	},
	{
		"title": "Ночной рейс", "blocked": [1, 3, 10, 14, 19], "mode": "scan_zone",
		"tip": "Сканируйте и заполните контур",
		"scanner": 11,
		"orders": [[3, 2, 3], [1, 3, 4], [2, 4, 2], [4, 2, 2], [3, 3, 3]],
		"start": {13: C, 8: B, 5: B, 7: S, 11: S, 16: S, 2: C, 0: S, 15: C, 6: C},
		"queue": [B, C, B, B, S, B, C, S, B, B, C, C, S, S, S, B, S, B, C, B, B, S, S, C, C, B, C, S, C, B, C],
	},
	{
		"title": "Главный узел", "blocked": [0, 4, 5, 9, 17], "mode": "scan_sort",
		"tip": "Сначала сканер, затем адреса",
		"scanner": 15,
		"orders": [[3, 3, 2], [2, 2, 4], [1, 4, 3], [4, 1, 4], [2, 3, 4]],
		"start": {15: B, 2: C, 16: C, 14: B, 11: S, 3: C, 8: B, 13: C},
		"queue": [B, B, B, B, S, S, C, C, S, S, C, B, C, B, C, C, S, S, S, B, S, B, B, B, B, B, S, C, B, S, C, S, B, C],
	},
	{
		"title": "Электроника", "blocked": [0, 4, 5, 16], "mode": "zone",
		"tip": "Наушники можно ставить внутри контура",
		"orders": [[2, 1, 3, 2], [2, 2, 3, 1], [3, 3, 1, 2], [3, 2, 2, 2], [2, 3, 3, 1]],
		"start": {1: S, 6: S, 11: C, 12: B, 13: B, 8: B, 7: T, 15: B, 17: T},
		"queue": [C, S, B, C, T, S, C, S, B, T, S, S, C, C, C, T, T, B, C, T, B, S, S, S, B, B, S, B, C, T, S, C, C, B],
	},
	{
		"title": "Громче", "blocked": [0, 2, 9, 14, 18], "mode": "sort",
		"tip": "Найдите адрес техники на поле",
		"orders": [[3, 1, 3, 1], [2, 3, 3, 1], [1, 2, 3, 3], [3, 3, 2, 1], [3, 1, 2, 3]],
		"start": {11: B, 8: T, 15: C, 10: B, 17: S, 5: B, 19: B, 13: C, 16: S},
		"queue": [S, C, S, B, S, C, T, T, B, T, S, T, B, B, C, S, B, B, C, C, T, C, B, C, T, S, S, S, T, T, C, B, B, S, S],
	},
	{
		"title": "Оранжерея", "blocked": [0, 2, 5, 15, 19], "mode": "zone",
		"tip": "Оставьте в контуре место для цветов",
		"orders": [[1, 3, 3, 1, 1], [2, 1, 2, 2, 2], [3, 1, 2, 1, 2], [1, 1, 2, 2, 3], [1, 3, 1, 2, 2]],
		"start": {10: S, 11: C, 6: C, 7: C, 12: B, 9: B, 8: T, 18: F, 16: S},
		"queue": [S, B, B, T, F, C, B, S, B, T, F, C, B, T, F, S, B, F, F, S, F, T, C, S, T, T, C, B, F, T, F, B, S, C, F, C],
	},
	{
		"title": "Букеты", "blocked": [4, 6, 9, 15, 19], "mode": "scan_zone", "scanner": 14,
		"tip": "Проведите цветы через сканер",
		"orders": [[2, 1, 2, 3, 1], [1, 1, 1, 3, 3], [2, 1, 2, 2, 2], [1, 3, 1, 1, 3], [1, 2, 2, 2, 3]],
		"start": {18: F, 13: C, 10: T, 1: S, 2: T, 5: B, 16: B, 0: T, 11: T},
		"queue": [T, S, S, B, C, T, F, B, S, F, F, T, F, B, C, S, F, F, T, F, C, T, C, C, B, T, C, F, S, B, F, F, C, S, B, F, T],
	},
	{
		"title": "Сюрприз", "blocked": [1, 3, 5, 14, 17], "mode": "sort",
		"tip": "Подарки отмечены розовым бантом",
		"orders": [[1, 1, 1, 2, 2, 2], [1, 2, 2, 1, 1, 2], [1, 2, 2, 1, 1, 2], [3, 2, 2, 1, 1, 1], [2, 2, 1, 2, 1, 2]],
		"start": {9: S, 8: C, 7: B, 6: T, 11: T, 12: F, 13: F, 18: G, 0: F},
		"queue": [B, G, T, B, G, S, G, B, C, C, C, T, B, G, F, C, B, S, G, S, F, C, B, S, G, T, B, S, S, C, F, S, C, G, T, C, T, G],
	},
	{
		"title": "Ярмарка", "blocked": [0, 4, 9, 10, 17], "mode": "scan_zone", "scanner": 15,
		"tip": "Сверьте все шесть видов с накладной",
		"orders": [[3, 1, 1, 1, 2, 1], [2, 1, 1, 1, 2, 2], [2, 1, 3, 2, 1, 1], [1, 1, 3, 1, 1, 3], [2, 2, 2, 2, 1, 1]],
		"start": {12: C, 13: S, 18: S, 19: F, 3: S, 15: T, 5: F, 14: G, 6: S},
		"queue": [B, G, F, B, G, T, F, T, C, S, C, S, F, B, G, B, S, G, G, B, T, T, B, S, C, B, G, G, B, B, F, C, T, B, S, C, S, F, T],
	},
	{
		"title": "Карусель", "blocked": [0, 4, 8, 12, 19], "mode": "scan_sort", "scanner": 14,
		"tip": "Просканируйте груз до расстановки",
		"orders": [[1, 2, 1, 2, 1, 2], [3, 1, 1, 2, 2, 1], [2, 2, 2, 1, 1, 2], [1, 2, 1, 3, 1, 2], [1, 2, 2, 1, 1, 3]],
		"start": {2: S, 7: C, 6: C, 5: B, 10: T, 11: T, 16: F, 17: G, 18: G},
		"queue": [G, B, C, S, T, S, S, F, S, B, F, T, G, C, S, T, G, F, C, F, C, B, C, S, B, G, T, T, B, C, G, T, S, B, C, G, F, G, T, G],
	},
	{
		"title": "Мегасклад", "blocked": [0, 4, 5, 9, 19], "mode": "scan_sort", "scanner": 15,
		"tip": "Оставьте место у сканера для обмена",
		"orders": [[1, 2, 3, 1, 1, 2], [1, 2, 1, 1, 3, 2], [2, 1, 2, 1, 2, 2], [3, 2, 1, 2, 1, 1], [2, 1, 2, 3, 1, 1]],
		"start": {14: B, 13: B, 12: C, 1: B, 2: C, 15: G, 10: F, 6: S, 8: C},
		"queue": [F, T, G, F, T, C, B, S, G, T, C, G, F, F, G, B, S, F, B, G, C, S, G, S, T, F, C, S, B, B, G, T, S, B, S, T, S, T, C, T, F],
	},
	{
		"title": "Две печати", "blocked": [0, 5, 10, 19], "mode": "zone", "scanner": 15, "seal": 4,
		"tip": "Займите печати по порядку от 1 до 2",
		"orders": [[2, 1, 3, 1, 2, 1], [2, 1, 2, 1, 2, 2], [2, 2, 2, 1, 1, 2], [3, 1, 1, 1, 2, 2], [2, 2, 2, 2, 2, 1]],
		"start": {6: S, 7: S, 8: C, 11: B, 12: B, 13: B, 17: F, 18: F, 2: B},
		"queue": [G, G, T, B, S, F, C, T, F, B, B, G, S, G, G, S, C, T, F, B, S, S, C, S, T, G, F, C, F, S, T, G, S, T, G, F, C, B, F, C, S, B],
	},
	{
		"title": "Проверка", "blocked": [5, 10, 14, 15], "mode": "sort", "scanner": 4, "seal": 19,
		"tip": "Две печати и точные адреса",
		"orders": [[3, 1, 2, 1, 1, 2], [3, 1, 1, 1, 1, 3], [2, 3, 1, 1, 2, 1], [3, 3, 1, 1, 1, 2], [1, 2, 1, 3, 1, 3]],
		"start": {0: S, 7: B, 1: F, 11: B, 12: C, 4: S, 13: T, 16: S, 17: S},
		"queue": [C, G, G, S, G, T, F, B, G, T, C, S, G, S, C, C, F, B, S, C, C, G, F, S, B, S, G, C, G, T, F, B, S, F, T, S, T, G, C, G, G, T, C],
	},
	{
		"title": "Отражение", "blocked": [4, 5, 9, 14], "mode": "zone", "mirror": true,
		"tip": "После отправки контур отразится",
		"orders": [[2, 1, 2, 2, 1, 2], [1, 2, 2, 2, 2, 1], [2, 1, 3, 1, 2, 2], [3, 1, 1, 2, 2, 2], [3, 2, 1, 3, 1, 1]],
		"start": {3: S, 8: C, 13: B, 12: B, 11: T, 6: T, 1: F, 2: G, 16: C},
		"queue": [G, G, S, T, S, T, B, F, B, G, T, F, C, S, F, S, G, B, F, B, F, F, B, C, S, B, S, S, G, C, T, C, S, T, G, S, G, T, S, B, C, T, T, F],
	},
	{
		"title": "Два крыла", "blocked": [0, 4, 10, 15], "mode": "sort", "mirror": true,
		"tip": "Адреса поменяются местами",
		"orders": [[2, 3, 2, 1, 1, 1], [1, 2, 2, 1, 3, 2], [1, 2, 2, 1, 3, 2], [1, 2, 3, 1, 3, 1], [3, 1, 3, 2, 1, 1]],
		"start": {16: C, 1: C, 9: F, 17: T, 5: B, 12: B, 18: S, 14: S, 7: B},
		"queue": [G, C, G, C, T, F, G, C, B, S, C, F, F, F, F, B, G, G, S, B, C, B, S, F, T, F, F, T, B, C, B, F, T, B, G, C, B, F, S, S, G, T, B, S, C],
	},
	{
		"title": "Вращение", "blocked": [0, 4, 5, 14], "mode": "zone", "rotor": [1, 2, 7, 6],
		"tip": "Приёмка вращает золотую платформу",
		"orders": [[1, 1, 3, 1, 2, 3], [1, 2, 3, 1, 3, 1], [1, 1, 3, 2, 3, 1], [3, 2, 1, 2, 1, 2], [1, 2, 2, 2, 3, 1]],
		"start": {1: S, 2: C, 3: B, 8: B, 7: B, 6: G, 11: G, 12: G, 13: F},
		"queue": [T, G, F, T, B, F, S, C, F, F, B, B, S, C, B, B, T, T, B, F, C, G, T, S, F, F, F, B, T, C, C, G, G, T, F, S, S, B, F, T, C, C, G, B, S, F],
	},
	{
		"title": "На орбите", "blocked": [4, 10, 14, 15], "mode": "sort", "rotor": [7, 8, 13, 12],
		"tip": "Заполняйте адреса после поворота",
		"orders": [[2, 1, 2, 1, 2, 3], [3, 2, 1, 1, 2, 2], [1, 3, 2, 1, 2, 2], [3, 1, 3, 1, 1, 2], [1, 3, 1, 3, 2, 2]],
		"start": {8: G, 6: F, 17: F, 0: S, 5: C, 7: B, 11: G, 9: T, 16: G},
		"queue": [S, S, S, B, T, G, G, F, C, S, B, C, B, F, C, F, B, G, S, C, C, G, B, G, T, F, S, B, F, T, S, B, S, T, T, G, C, B, T, S, G, C, G, F, C, F, C],
	},
	{
		"title": "Оттиск", "blocked": [0, 4, 10, 15], "mode": "zone", "scanner": 5, "seal": 9, "mirror": true,
		"tip": "После двух печатей сверьте контур",
		"orders": [[1, 1, 2, 2, 3, 2], [2, 2, 1, 3, 2, 1], [1, 3, 1, 3, 1, 2], [3, 3, 2, 2, 1, 1], [2, 1, 2, 3, 2, 2]],
		"start": {19: F, 17: C, 9: T, 3: B, 12: S, 16: F, 11: T, 18: G, 13: F},
		"queue": [T, C, B, G, T, G, C, S, F, F, S, S, F, B, T, C, T, C, C, G, T, G, C, B, T, B, T, C, S, G, B, C, F, T, G, S, S, S, C, S, B, F, F, T, G, T, T, B],
	},
	{
		"title": "Ротор", "blocked": [4, 9, 10, 15], "mode": "sort", "scanner": 0, "seal": 14, "rotor": [11, 12, 17, 16],
		"tip": "Переносы с поля не крутят платформу",
		"orders": [[2, 1, 2, 3, 2, 1], [1, 1, 3, 3, 2, 1], [1, 3, 2, 3, 2, 1], [1, 2, 3, 1, 3, 2], [1, 2, 1, 2, 3, 3]],
		"start": {0: F, 3: B, 5: F, 14: C, 19: G, 6: T, 17: S, 1: B, 2: T},
		"queue": [B, F, T, S, S, T, T, T, C, G, B, B, F, B, F, C, T, T, F, S, C, C, T, F, B, B, G, C, C, B, B, S, G, F, T, S, F, F, G, F, C, G, T, C, G, T, G, F, B],
	},
	{
		"title": "Калейдоскоп", "blocked": [0, 5, 9, 10], "mode": "zone", "scanner": 15, "seal": 19, "mirror": true, "rotor": [12, 13, 18, 17],
		"tip": "Следите за отражением и поворотом",
		"orders": [[3, 1, 3, 1, 2, 1], [2, 1, 1, 2, 3, 3], [2, 3, 1, 3, 2, 1], [2, 3, 3, 1, 1, 2], [2, 1, 1, 3, 2, 3]],
		"start": {8: T, 15: B, 1: S, 19: G, 6: F, 16: S, 11: B, 4: S, 7: F},
		"queue": [F, S, B, C, G, T, T, F, B, F, S, C, F, C, G, G, F, T, S, C, S, G, T, T, B, F, B, C, T, G, S, G, C, C, C, B, G, F, S, B, T, F, S, T, S, G, T, C, G, B],
	},
	{
		"title": "Высший класс", "blocked": [0, 5, 9, 19], "mode": "sort", "scanner": 15, "seal": 4, "mirror": true, "rotor": [6, 7, 12, 11],
		"tip": "Две печати, поворот и смена адресов",
		"orders": [[1, 3, 1, 2, 2, 3], [2, 2, 2, 1, 2, 3], [3, 3, 1, 1, 3, 1], [3, 2, 1, 3, 1, 2], [2, 3, 2, 3, 1, 1]],
		"start": {12: G, 13: B, 6: G, 4: T, 11: S, 3: F, 16: F, 14: C, 1: C},
		"queue": [G, T, C, C, T, B, F, S, G, C, F, G, G, S, F, S, B, T, F, B, G, F, C, C, C, F, C, S, S, S, S, T, T, G, B, S, T, F, S, G, C, S, C, G, T, T, B, B, T, C, C],
	},
]

# Successive prefixes of each route form a connected loading area.
static var ROUTES := [
	[5, 6, 7, 8, 9], [0, 1, 2, 3, 4], [0, 1, 2, 3, 4],
	[0, 1, 2, 5, 10], [0, 5, 6, 7, 10, 12], [0, 5, 10, 11, 12, 7, 8],
	[6, 7, 8, 11, 12, 13, 17, 18, 16],
	[1, 6, 11, 12, 13, 8, 7, 18, 17],
	[0, 1, 6, 11, 12, 13, 14, 9, 4],
	[3, 8, 13, 12, 11, 6, 1, 2, 7],
	[4, 3, 8, 7, 6, 11, 16, 17, 18],
	[15, 10, 11, 6, 7, 8, 9, 14, 13],
	[9, 8, 13, 12, 7, 2, 3, 6, 11],
	[17, 12, 7, 6, 8, 5, 9, 14, 13],
	[0, 5, 6, 7, 8, 13, 18, 17, 16],
	[2, 7, 12, 11, 13, 6, 8, 16, 18],
	[1, 6, 11, 12, 13, 8, 7, 18, 17, 14],
	[4, 3, 8, 13, 12, 7, 6, 11, 16, 15],
	[10, 11, 6, 7, 12, 13, 8, 3, 14, 18],
	[0, 1, 2, 7, 12, 17, 16, 11, 13, 8],
	[9, 8, 7, 6, 11, 12, 13, 18, 16, 10],
	[16, 11, 12, 7, 8, 3, 2, 6, 13, 14],
	[2, 7, 6, 5, 10, 11, 16, 17, 18, 13],
	[12, 11, 6, 1, 2, 3, 8, 13, 17, 16],
	[6, 7, 8, 11, 12, 13, 1, 2, 3, 16, 17, 18],
	[17, 12, 7, 2, 1, 6, 11, 16, 18, 13, 8, 3],
	[3, 8, 13, 12, 11, 6, 7, 2, 1, 16, 17, 18],
	[16, 11, 6, 7, 8, 13, 18, 17, 12, 1, 2, 3],
	[1, 2, 3, 8, 7, 6, 11, 16, 17, 12, 13, 18],
	[18, 13, 12, 17, 16, 11, 6, 7, 8, 3, 2, 1],
	[11, 6, 1, 2, 7, 12, 17, 16, 18, 13, 8, 3],
	[8, 13, 12, 7, 2, 3, 1, 6, 11, 16, 17, 18],
	[6, 11, 12, 7, 2, 3, 8, 13, 18, 17, 16, 1],
	[12, 7, 8, 13, 11, 6, 1, 2, 3, 16, 17, 18],
]

# Per-order targets, checked against a complete legal route in hint_playthrough.
# These measure moves since dispatch, independent of the shift's star target.
static var EXPRESS := [
	[2, 3, 5, 5, 6], [4, 8, 6, 9, 6], [8, 5, 7, 5, 7], [8, 8, 5, 6, 6],
	[7, 8, 8, 7, 9], [6, 8, 8, 10, 7], [6, 8, 9, 8, 7], [9, 6, 10, 6, 9],
	[9, 7, 10, 11, 8], [11, 11, 10, 15, 8], [6, 9, 13, 9, 13], [9, 9, 8, 8, 10],
	[10, 12, 9, 13, 9], [9, 10, 15, 12, 11], [13, 14, 17, 12, 10], [15, 10, 14, 16, 14],
	[4, 15, 10, 11, 13], [8, 13, 16, 17, 14], [9, 14, 14, 16, 13], [12, 14, 16, 22, 18],
	[5, 16, 17, 21, 11], [14, 17, 18, 16, 15], [5, 19, 20, 16, 16], [14, 21, 17, 20, 13],
	[11, 20, 21, 17, 18], [17, 22, 20, 24, 18], [13, 20, 19, 16, 14], [12, 22, 22, 20, 18],
	[13, 20, 28, 22, 22], [18, 25, 29, 26, 32], [15, 19, 19, 24, 18], [20, 24, 30, 34, 23],
	[22, 31, 29, 33, 26], [17, 31, 26, 28, 25],
]

# One permanent print per order 3–5. Last landing belongs to the undoable move.
var prints := 0
var last_slot := EMPTY
var order_start := 0
var express: Array[bool] = []
var best_chain := 0
var swap_used := false
var moves := 0
var hints := 0
var history: Array[Dictionary] = []
var undo_limit := 1
var move_bonus := 0
var free_hint := 0
var scanned := false
var sealed := false
var level: int
var completed := 0
var cursor := 0
var reserve := EMPTY
var board: Array[int] = []
var selected: Array[int] = []

# A plan belongs to a run. Replaying a shift uses the current building, but
# upgrading another shift cannot change an order that is already in progress.
static var plans := {}
var plan_rank := 0
var layout: Dictionary


func set_plan(value: int) -> void:
	plan_rank = value if level > 0 else 0
	if plan_rank == 0:
		layout = LEVELS[level]
		return
	var key := Vector2i(level, plan_rank)
	if not plans.has(key):
		plans[key] = _make_plan(FLOORS[plan_rank])
	layout = plans[key]


func _make_plan(size: Vector2i) -> Dictionary:
	var data: Dictionary = LEVELS[level].duplicate(true)
	# Traverse every row or column in alternating directions. Cropping a
	# contiguous section of this walk always leaves a connected target.
	var walk := []
	var vertical := level % 2 == 0
	var across := size.y if vertical else size.x
	var lines := size.x if vertical else size.y
	for line in lines:
		for i in across:
			var u := i if line % 2 == 0 else across - 1 - i
			var pos := Vector2i(line,u) if vertical else Vector2i(u,line)
			if level % 4 < 2:
				pos.x = size.x - 1 - pos.x
			if level % 8 < 4:
				pos.y = size.y - 1 - pos.y
			walk.append(indices[pos])
	var barriers: int = data.blocked.size()
	data.blocked = []
	for i in barriers:
		var cell = walk.pop_front() if i % 2 == 0 else walk.pop_back()
		data.blocked.append(cell)
	if data.has("rotor"):
		# Keep the platform clear of the barriers and preserve its geometry.
		var delta := size / 2 - positions[data.rotor[1]]
		for i in data.rotor.size():
			data.rotor[i] = indices[positions[data.rotor[i]] + delta]
	if data.has("scanner"):
		data.scanner = walk[1]
	if data.has("seal"):
		data.seal = walk[-2]
	var extra: int = [0,2,3,4,6,9,15][plan_rank]
	var width := ceili(walk.size() / 5.0)
	var stock: Array = data.start.values()
	data.start = {}
	data.queue = []
	data.paths = []
	data.limits = []
	var batches := []
	for j in 5:
		var order_data: Array = data.orders[j]
		var count: int = order_data.reduce(func(a,b): return a+b)
		var total := maxi(width, count + extra)
		for k in range(count,total):
			order_data[(level + j + k) % order_data.size()] += 1
		# Five overlapping windows cover the whole walk. Alternate ends on
		# mirror shifts so successive orders use opposite sides of the floor.
		var section: int = [0,4,1,3,2][j] if data.has("mirror") else j
		var first := clampi(roundi((section + 0.5)*walk.size()/5.0 - total/2.0), 0, walk.size()-total)
		if section == 0:
			first = 0
		elif section == 4:
			first = walk.size()-total
		var path := walk.slice(first,first+total)
		if data.has("mirror") and j % 2:
			path.reverse()
		data.paths.append(path)
		data.limits.append(EXPRESS[level][j] + 3*(total-count) + 1)
		batches.append(order_data.duplicate())
	# Allocate the original stock against the earliest orders that need it.
	# Stage part of the additional volume on shelves throughout the building.
	for kind in stock:
		for batch in batches:
			if batch[kind] > 0:
				batch[kind] -= 1
				break
	for j in 5:
		var batch: Array = batches[j]
		var staged := 0
		while batch.max() > 0:
			for i in batch.size():
				var kind: int = (level + j + i) % batch.size()
				if batch[kind] == 0:
					continue
				batch[kind] -= 1
				if staged < plan_rank and stock.size() < floori(walk.size()*0.26):
					stock.append(kind)
					staged += 1
				else:
					data.queue.append(kind)
	# Keep the introductory cup as the first delivery in shift two.
	if level == 1 and C in data.queue:
		data.queue.erase(C)
		data.queue.push_front(C)
	for i in stock.size():
		var index := floori((i+0.5)*walk.size()/stock.size())
		data.start[walk[index]] = stock[i]
	return data


# The first order is a breather. Each five-shift wave tightens the margin;
# a later chapter starts with slightly less slack than the previous one.
enum Tariff { STANDARD, OUTSIDE, INCOMING, HANDLING, SINGLE }
const RULES := ["Любой перенос", "Вне зоны", "С приёмки", "Перенос с поля", "По одной коробке"]
const TACTICS := [
	"Ставьте целую фигуру сразу в зону.",
	"Сначала освободите место в зоне.",
	"Соберите нужное из запаса на поле.",
	"Ставьте груз сразу на нужный адрес.",
	"Сохраняйте связки до последнего хода."
]
var checkpoint := {}
var route_cost := 0
var spent := 0
var retries := 0
var priority := false
const BOOST := 3
var pad_slot := EMPTY
var boosted := false


func wave_step() -> int:
	return level % 5


func tariff() -> int:
	if level < 5 or completed <= 1:
		return Tariff.STANDARD
	var choices := mini(4, 1 + floori(level / 5.0))
	return 1 + (level + completed - 2) % choices


func price(source: int, target: int) -> int:
	if source == target:
		return 0
	match tariff():
		Tariff.OUTSIDE:
			return 1 if target in route() else 2
		Tariff.INCOMING:
			return 2 if source == INTAKE else 1
		Tariff.HANDLING:
			return 2 if source < board.size() else 1
		Tariff.SINGLE:
			var linked := bundle.size() > 1 and target != RESERVE if source == INTAKE else not pallet_at(source).is_empty()
			return 1 if linked else 2
	return 1


func _find_pad() -> int:
	if level < 7 or completed < 2 or bundle.size() < 2:
		return EMPTY
	var zone := route()
	for i in board.size():
		var target := (level*7 + completed*11 + i) % board.size()
		if target in zone or target in layout.get("rotor",[]) or target in [scanner(),layout.get("seal",EMPTY)]:
			continue
		if not destinations(target,bundle).is_empty():
			return target
	return EMPTY


func gives_boost(source: int, target: int) -> bool:
	return pad_slot != EMPTY and not boosted and source == INTAKE and bundle.size() > 1 \
			and pad_slot in destinations(target,bundle)


func margin_percent() -> int:
	var slack: int = [68, 61, 50, 36, 20][wave_step()]
	return slack + [0, 30, 21, 12, 0][completed] - floori(level / 10.0)*2


func energy_limit() -> int:
	if route_cost == 0:
		return 0
	return (route_cost if priority else normal_limit(retries)) + (BOOST if boosted else 0)


func normal_limit(attempt: int) -> int:
	var cushion := maxi(4, ceili(route_cost * margin_percent() / 100.0))
	return route_cost + cushion + mini(attempt,3) * maxi(4, ceili(route_cost * 0.2))


func remaining() -> int:
	return energy_limit() - spent


func lost() -> bool:
	return route_cost > 0 and (remaining() < 0 or (remaining() == 0 and selected.is_empty()))


func can_expedite() -> bool:
	return route_cost > 0 and completed == 4 and retries == 0 and spent == 0 and not priority


func _clear_run() -> void:
	checkpoint = {}
	pad_slot = EMPTY
	boosted = false
	route_cost = 0
	spent = 0
	retries = 0
	priority = false


func _start_run() -> void:
	_clear_run()
	if finished() or level < 3 or plan_rank == 0 or completed == 0 or not selected.is_empty():
		return
	# Simulate a legal route on an isolated copy. The limit depends on stock
	# left by the player, including the reserve, rotor and linked pallets.
	var trial = get_script().new(level)
	trial.expand_to(rank, false)
	trial.set_plan(plan_rank)
	trial.restore(state())
	var cost := 0
	for i in 200:
		if not trial.selected.is_empty():
			route_cost = cost
			checkpoint = inventory()
			pad_slot = _find_pad()
			return
		var step: Array = trial.suggest()
		if step.is_empty():
			return
		cost += trial.price(step[0],step[1])
		if not trial.move(step[0],step[1]):
			return
	# A run without a verified route stays unrestricted.


func inventory() -> Dictionary:
	return {"board":board.duplicate(), "reserve":reserve, "cursor":cursor,
			"pallets":pallets.duplicate(true), "turns":turns}


func state() -> Dictionary:
	var data := inventory()
	data.merge({"plan_rank":plan_rank, "prints":prints, "last_slot":last_slot,
			"order_start":order_start, "express":express.duplicate(), "best_chain":best_chain,
			"swap_used":swap_used, "sealed":sealed, "scanned":scanned, "moves":moves,
			"hints":hints, "completed":completed})
	return data


func run_start(stock: Dictionary) -> Dictionary:
	var data := state()
	for key in ["board","reserve","cursor","pallets","turns"]:
		data[key] = stock.get(key)
	data.moves = order_start
	data.last_slot = EMPTY
	data.scanned = false
	data.sealed = false
	data.swap_used = false
	return data


func retry() -> bool:
	if not lost():
		return false
	var start := run_start(checkpoint)
	restore(start)
	boosted = false
	retries = mini(3,retries+1)
	priority = false
	spent = 0
	return true


func _init(index := 0) -> void:
	level = index
	reset()


func expand_to(value: int, fresh := true) -> void:
	if value <= rank:
		return
	rank = value
	dimensions = FLOORS[rank]
	if fresh and moves == 0 and completed == 0 and cursor == 0:
		reset()
		return
	if not checkpoint.is_empty():
		while checkpoint.board.size() < dimensions.x * dimensions.y:
			checkpoint.board.append(EMPTY)
	while board.size() < dimensions.x * dimensions.y:
		board.append(EMPTY)
	for step in history:
		while step.board.size() < board.size():
			step.board.append(EMPTY)
	_refresh_selection()


func pallet_at(slot: int) -> Array:
	for group in pallets:
		if slot in group:
			return group
	return []


func translated(source: int, target: int) -> Array[int]:
	var group := pallet_at(source)
	if group.is_empty() or source == target:
		return []
	var offsets := group.map(func(cell): return positions[cell] - positions[source])
	return destinations(target, offsets, group)


func rotate_intake() -> bool:
	if bundle.size() < 2:
		return false
	turns = (turns + 1) % 4
	bundle = _rotated(bundle)
	return true


func _rotated(shape: Array) -> Array:
	return shape.map(func(v): return Vector2i(-v.y, v.x))


func destinations(target: int, shape: Array, moving := []) -> Array[int]:
	var result: Array[int] = []
	if target < 0 or target >= board.size():
		return result
	for offset in shape:
		var cell: int = indices.get(positions[target] + offset, EMPTY)
		if cell < 0 or cell >= board.size() or cell in layout.blocked or (board[cell] != EMPTY and cell not in moving):
			return []
		result.append(cell)
	return result


func _next_bundle() -> Array:
	var space: int = board.count(EMPTY) - layout.blocked.size() - int(reserve != EMPTY)
	var limit := mini(rank + 1, mini(space, layout.queue.size() - cursor))
	# Keep the introductory lesson playable on replays.
	if level == 0 or limit < 2:
		return shapes[1][0]
	# Mix shapes without rerolling when a player reloads or undoes a move.
	var roll := absi(hash(Vector2i(level,cursor)))
	if cursor > 0 and limit >= 4:
		limit = mini(limit, [rank + 1,4,3,5,4,6,rank+1][roll % 7])
	if limit > 3 and layout.queue.size() - cursor == limit + 1:
		limit -= 1
	for count in range(limit,1,-1):
		var variants: Array = shapes[count]
		for attempt in variants.size():
			var shape: Array = variants[((roll >> 5) + attempt) % variants.size()]
			for rotation in 4:
				for target in board.size():
					if board[target] != EMPTY or target in layout.blocked:
						continue
					if not destinations(target, shape).is_empty():
						for i in turns:
							shape = _rotated(shape)
						return shape
				shape = _rotated(shape)
	return shapes[1][0]


func reset() -> void:
	_clear_run()
	set_plan(rank)
	turns = 0
	pallets.clear()
	last_slot = EMPTY
	express.clear()
	order_start = 0
	swap_used = false
	sealed = false
	scanned = false
	moves = 0
	hints = 0
	history.clear()
	completed = 0
	cursor = 0
	reserve = EMPTY
	board.resize(dimensions.x * dimensions.y)
	board.fill(EMPTY)
	for slot in layout.start:
		board[slot] = layout.start[slot]
	_refresh_selection()


# The campaign checks the inventory and bounds before passing a snapshot.
func restore(data: Dictionary) -> void:
	history.clear()
	turns = int(data.get("turns", 0))
	pallets.clear()
	for group in data.get("pallets", []):
		pallets.append(group.map(func(cell): return int(cell)))
	sealed = data.get("sealed", false)
	scanned = data.get("scanned", false)
	moves = int(data.get("moves", data.cursor))
	hints = int(data.get("hints", 0))
	completed = int(data.completed)
	prints = int(data.get("prints", 0))
	last_slot = int(data.get("last_slot", EMPTY))
	order_start = data.order_start
	express.assign(data.express)
	best_chain = data.best_chain
	swap_used = data.swap_used
	cursor = int(data.cursor)
	reserve = int(data.reserve)
	for i in data.board.size():
		board[i] = int(data.board[i])
	_refresh_selection()


func finished() -> bool:
	return completed == layout.orders.size()


func order() -> Array:
	return [] if finished() else layout.orders[completed]


func item_at(slot: int) -> int:
	if slot == INTAKE:
		return layout.queue[cursor] if cursor < layout.queue.size() else EMPTY
	if slot == RESERVE:
		return reserve
	return board[slot] if slot >= 0 and slot < board.size() else EMPTY


# Always leave at least one free destination across the board and reserve.
# This lets players rearrange even if they take stock as early as possible.
func intake_full() -> bool:
	return board.count(EMPTY) - layout.blocked.size() <= int(reserve != EMPTY)


func can_move(source: int, target: int) -> bool:
	if lost() or (route_cost > 0 and remaining() == 0):
		return false
	if not pallet_at(source).is_empty():
		return not finished() and (source == target or not translated(source, target).is_empty())
	if source == INTAKE and target != RESERVE and bundle.size() > 1:
		return not finished() and not destinations(target, bundle).is_empty()
	return can_swap(source, target) or (not finished() and item_at(source) != EMPTY
			and target not in layout.blocked
			and (source != INTAKE or not intake_full())
			and (target == RESERVE or (target >= 0 and target < board.size()))
			and item_at(target) == EMPTY)


func express_limit() -> int:
	return 0 if finished() else layout.get("limits", EXPRESS[level])[completed]


func on_pace() -> bool:
	return not finished() and moves - order_start <= express_limit()


func chain() -> int:
	var count := 0
	for i in range(express.size() - 1, -1, -1):
		if not express[i]:
			break
		count += 1
	return count


func charged() -> bool:
	return not finished() and chain() >= 2 and not swap_used


func can_swap(a: int, b: int) -> bool:
	return charged() and pallet_at(a).is_empty() and pallet_at(b).is_empty() and a >= 0 and a < board.size() and b >= 0 and b < board.size() \
			and board[a] != EMPTY and board[b] != EMPTY and board[a] != board[b]


func move(source: int, target: int) -> bool:
	# Commit only on drop. A cancelled drag does not change the queue or board.
	if lost():
		return false
	if source == INTAKE and target == INTAKE:
		return not finished() and rotate_intake()
	if not can_move(source, target):
		return false
	history.append({"boosted":boosted, "spent":spent, "pallets": pallets.duplicate(true), "turns": turns, "moves": moves, "last_slot": last_slot, "board": board.duplicate(), "reserve": reserve, "cursor": cursor,
			"scanned": scanned, "sealed": sealed, "swap_used": swap_used})
	if history.size() > undo_limit:
		history.pop_front()
	var moving := pallet_at(source)
	if not moving.is_empty() and source == target:
		pallets.erase(moving)
		return true
	if route_cost > 0:
		spent += price(source,target)
		if gives_boost(source,target):
			boosted = true
	last_slot = landing_slot(source, target)
	moves += 1
	var item := item_at(source)
	var scanned_cell := target == scanner()
	if not moving.is_empty():
		var cells := translated(source, target)
		var goods := moving.map(func(slot): return board[slot])
		for cell in moving:
			board[cell] = EMPTY
		for i in cells.size():
			board[cells[i]] = goods[i]
		scanned_cell = scanner() in cells
		pallets.erase(moving)
		pallets.append(cells)
	elif source == INTAKE:
		turns = 0
		if target != RESERVE:
			var cells := destinations(target, bundle)
			if cells.size() > 1:
				pallets.append(cells)
			for cell in cells:
				board[cell] = layout.queue[cursor]
				scanned_cell = scanned_cell or cell == scanner()
				cursor += 1
		else:
			cursor += 1
	elif source == RESERVE:
		reserve = EMPTY
	else:
		# A charged board-to-board transfer exchanges both goods in one move.
		if item_at(target) != EMPTY:
			swap_used = true
		board[source] = item_at(target)
	if target == RESERVE:
		reserve = item
	else:
		board[target] = item
	if needs_scan() and scanned_cell:
		if scanned:
			sealed = true
		else:
			scanned = true
	if source == INTAKE and layout.has("rotor"):
		var ring: Array = layout.rotor
		_unpack_touching(ring)
		var carry := board[ring.back()]
		for cell in ring:
			var before := board[cell]
			board[cell] = carry
			carry = before
	_refresh_selection()
	return true


func _unpack_touching(slots: Array) -> void:
	for cell in slots:
		var group := pallet_at(cell)
		if not group.is_empty():
			pallets.erase(group)


func send() -> bool:
	if lost() or selected.is_empty():
		return false
	if trail_ready():
		prints |= 1 << (completed - 2)
	last_slot = EMPTY
	history.clear()
	_unpack_touching(selected)
	for slot in selected:
		board[slot] = EMPTY
	sealed = false
	scanned = false
	express.append(on_pace())
	best_chain = maxi(best_chain, chain())
	order_start = moves
	swap_used = false
	completed += 1
	_refresh_selection()
	_start_run()
	return true


func undo() -> bool:
	if lost() or history.is_empty():
		return false
	var last: Dictionary = history.pop_back()
	last_slot = last.last_slot
	board = last.board
	reserve = last.reserve
	cursor = last.cursor
	sealed = last.sealed
	swap_used = last.swap_used
	scanned = last.scanned
	boosted = last.boosted
	spent = last.spent
	moves = last.moves
	turns = last.turns
	pallets = last.pallets
	_refresh_selection()
	return true


func route() -> Array:
	if plan_rank > 0:
		return layout.paths[mini(completed,4)]
	var base: Array = ROUTES[level]
	if not layout.has("mirror") or completed % 2 == 0:
		return base
	var reflected := []
	for slot in base:
		reflected.append(slot + WIDTH - 1 - 2 * (slot % WIDTH))
	return reflected


func landing_slot(source: int, target: int) -> int:
	if source == INTAKE and layout.has("rotor"):
		var ring: Array = layout.rotor
		var index := ring.find(target)
		if index >= 0:
			return ring[(index + 1) % ring.size()]
	return target


func dock() -> int:
	return route()[completed] if level >= 2 and not finished() else EMPTY


func dock_item() -> int:
	if level < 4 or finished():
		return EMPTY
	var index := completed
	for kind in order().size():
		if index < order()[kind]:
			return kind
		index -= order()[kind]
	return EMPTY


func target_moves() -> int:
	# A full express route should also qualify for the shift's move star.
	var budget := 0
	for limit in layout.get("limits", EXPRESS[level]):
		budget += limit
	return maxi(2 * (layout.start.size() + layout.queue.size()), budget) + move_bonus


func stars() -> int:
	if not finished():
		return 0
	return 1 + int(moves <= target_moves()) + int(hints <= free_hint)


func scanner() -> int:
	if finished():
		return EMPTY
	if scanned and layout.has("seal"):
		return layout.seal
	return layout.get("scanner", EMPTY)


func needs_scan() -> bool:
	return scanner() != EMPTY and (not scanned or (layout.has("seal") and not sealed))


func dual() -> bool:
	return layout.get("mode", "") in ["dual", "scan_dual"]


func stencil() -> bool:
	return plan_rank > 0 or layout.get("mode", "") in ["zone", "sort", "scan_zone", "scan_sort"]


func sorting() -> bool:
	return layout.get("mode", "") in ["sort", "scan_sort"]


func footprint() -> Array:
	if finished():
		return []
	var need := order()
	var count := 0
	for quantity in need:
		count += quantity
	return route().slice(0, count)


func required_at(slot: int) -> int:
	if slot == dock():
		return dock_item()
	if not sorting():
		return EMPTY
	var index: int = footprint().find(slot)
	if index < 0:
		return EMPTY
	for kind in order().size():
		if index < order()[kind]:
			return kind
		index -= order()[kind]
	return EMPTY


func trail() -> Array:
	if completed < 2 or finished():
		return []
	if level == 0:
		return [[6, 11, 12, 13], [7, 8, 12, 13], [7, 11, 12, 13, 17]][completed - 2]
	var cells := footprint()
	if stencil():
		return [cells[(completed + level + 1) % cells.size()]]
	return cells


func trail_ready() -> bool:
	if completed < 2 or selected.is_empty():
		return false
	var cells := trail()
	if stencil():
		return last_slot == cells[0] or cells[0] in pallet_at(last_slot)
	return cells.size() == selected.size() and cells.all(func(slot): return slot in selected)


func print_count() -> int:
	return (prints & 1) + ((prints >> 1) & 1) + ((prints >> 2) & 1)


# Show exactly which goods already count towards the marked area.
func packed_quantities() -> Array:
	var packed := order().duplicate()
	packed.fill(0)
	for cell in footprint():
		var kind := board[cell]
		var required := required_at(cell)
		if kind != EMPTY and (required == EMPTY or required == kind):
			packed[kind] += 1
	return packed


func _matching(cells: Array[int]) -> Array[int]:
	if finished() or needs_scan():
		return []
	if dock_item() != EMPTY and cells[dock()] != dock_item():
		return []
	if stencil():
		var tiles: Array[int] = []
		var counts := order().duplicate()
		counts.fill(0)
		for slot in footprint():
			var item := cells[slot]
			if item == EMPTY or (sorting() and item != required_at(slot)):
				return []
			counts[item] += 1
			tiles.append(slot)
		if counts == order():
			return tiles
		return []
	var other: int = footprint().back() if dual() else EMPTY
	# Prefer a complete paw shape over a second valid neighbouring group.
	if completed >= 2:
		var marked := trail()
		var exact: Array[int] = []
		var remaining := order().duplicate()
		for slot in marked:
			var kind := cells[slot]
			if kind == EMPTY or remaining[kind] == 0:
				break
			remaining[kind] -= 1
			exact.append(slot)
		if exact.size() == marked.size() and (dock() == EMPTY or dock() in exact):
			return exact
	return find_group(cells, order(), dock(), other)


func _refresh_selection() -> void:
	selected = _matching(board)
	bundle = _next_bundle()


# A fixed target makes repeated hints converge even if every floor slot is
# occupied. Only offer ordinary moves, never change the inventory here.
func suggest() -> Array[int]:
	if lost() or not selected.is_empty() or finished():
		return []
	if not pallets.is_empty():
		var cell: int = pallets[0][0]
		return [cell, cell]
	var step := _suggest()
	if step.is_empty() or step[0] != INTAKE or can_move(INTAKE, step[1]):
		return step
	# A pallet may not fit at the desired cell. Stage it elsewhere first.
	for slot in range(board.size() - 1, -1, -1):
		if can_move(INTAKE, slot):
			return [INTAKE, slot]
	if bundle.size() > 1:
		return [INTAKE, INTAKE]
	return []


func _suggest() -> Array[int]:
	if finished() or not selected.is_empty():
		return []
	if needs_scan():
		var pad := scanner()
		if board[pad] != EMPTY:
			return [pad, _free_except(pad)]
		if reserve != EMPTY:
			return [RESERVE, pad]
		if can_move(INTAKE, pad):
			return [INTAKE, pad]
		for slot in board.size():
			if board[slot] != EMPTY:
				return [slot, pad]
	# Prefer an immediate dispatch over rebuilding a different group.
	if plan_rank == 0 and not layout.has("rotor") and not intake_full() and item_at(INTAKE) != EMPTY:
		var trial := board.duplicate()
		for slot in board.size():
			if not can_move(INTAKE, slot):
				continue
			var batch := destinations(slot, bundle)
			for i in batch.size():
				trial[batch[i]] = layout.queue[cursor+i]
			if not _matching(trial).is_empty():
				return [INTAKE, slot]
			for cell in batch:
				trial[cell] = EMPTY
	# Collect missing goods before sorting the platform. Otherwise each
	# intake can undo the placement of up to four correctly sorted crates.
	if (plan_rank > 0 or layout.has("rotor")) and not intake_full() and item_at(INTAKE) != EMPTY:
		for kind in order().size():
			if board.count(kind) + int(reserve == kind) < order()[kind]:
				return [INTAKE, _free_except(EMPTY)]
	# Park the extra mug so the book behind it can complete the left cluster.
	if plan_rank == 0 and level == 1 and moves == 0 and board[6] == S:
		return [INTAKE, RESERVE]
	var path := route()
	if level == 0:
		if completed == 1:
			path = [12, 13, 14]
		elif completed >= 2 and item_at(INTAKE) != EMPTY:
			# The final three batches arrive in order. Preserve their order on the belt.
			var received := board.size() - board.count(EMPTY)
			if reserve == EMPTY and received < path.size() and can_move(INTAKE, path[received]):
				return [INTAKE, path[received]]
	var fixed := []
	for kind in order().size():
		for n in order()[kind]:
			var dest: int = path[fixed.size()]
			if board[dest] == kind:
				fixed.append(dest)
				continue
			if board[dest] != EMPTY:
				return [dest, _free_except(dest)]
			for source in board.size():
				if source not in fixed and board[source] == kind:
					return [source, dest]
			if reserve == kind:
				return [RESERVE, dest]
			if item_at(INTAKE) == kind:
				return [INTAKE, dest]
			return [INTAKE, _free_except(dest)]
	return []


func _free_except(excluded: int) -> int:
	for slot in range(board.size() - 1, -1, -1):
		if slot != excluded and slot not in layout.blocked and board[slot] == EMPTY:
			return slot
	return RESERVE


static func find_group(cells: Array[int], required: Array, anchor := EMPTY, other := EMPTY) -> Array[int]:
	if required.is_empty():
		return []
	for kind in required.size():
		if cells.count(kind) < required[kind]:
			return []
	var seen := {}
	var group: Array[int] = []
	var remaining := required.duplicate()
	for start in cells.size():
		if anchor != EMPTY and anchor != start:
			continue
		if _grow(cells, start, group, remaining, Vector3i.ZERO, seen, other):
			return group
	return []


# Extend from every selected cell so branched shapes work too. A bit mask
# identifies the subset independently of the order in which we reached it.
static func _grow(cells: Array[int], slot: int, group: Array[int],
		remaining: Array, mask: Vector3i, seen: Dictionary, other: int) -> bool:
	var item := cells[slot]
	if item == EMPTY or remaining[item] == 0:
		return false
	var next_mask := mask
	next_mask[floori(slot / 30.0)] |= 1 << (slot % 30)
	if seen.has(next_mask):
		return false
	seen[next_mask] = true
	group.append(slot)
	remaining[item] -= 1
	if remaining.max() == 0 and (other == EMPTY or other in group):
		return true
	for i in group.size():
		var origin := group[i]
		for neighbor in neighbors[origin]:
			if neighbor >= cells.size():
				continue
			if _grow(cells, neighbor, group, remaining, next_mask, seen, other):
				return true
	remaining[item] += 1
	group.pop_back()
	return false


const CHAPTERS := ["Первый рабочий день","Большая поставка","Сезон распродаж","Ночная смена","Холодный склад","Хрупкий груз","Роботизация","Международные заказы","Кошачий переполох","Легенда логистики"]
const TITLES := ["Полночь","Иней","Хрусталь","Автопилот","Таможня","Мур-маркет","Высшая лига"]
const ROUTE_NAMES := ["Старт","Петля","Ворота","Разъезд","Спринт","Вираж","Квартал","Дубль","Рывок","Финал"]


static func _static_init() -> void:
	for patterns in PATTERNS:
		var group := []
		for pattern in patterns:
			var shape := _parse_shape(pattern)
			assert(shape.size() == shapes.size())
			group.append(shape)
		shapes.append(group)
	for size in FLOORS:
		for y in size.y:
			for x in size.x:
				var pos := Vector2i(x,y)
				if not indices.has(pos):
					indices[pos] = positions.size()
					positions.append(pos)
	for pos in positions:
		var adjacent := []
		for direction in [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]:
			if indices.has(pos + direction):
				adjacent.append(indices[pos + direction])
		neighbors.append(adjacent)

	# Hand-built connected paths, reflected between orders. Each batch
	# fits even with one reserve slot and can be sorted in any order.
	var paths := [
		[6,7,8,13,12,11,10,5,0,1,2,3],
		[12,7,6,11,16,17,18,13,8,3,2,1],
		[7,12,11,6,1,2,3,8,13,18,17,16],
		[11,6,7,12,13,8,3,2,1,0,5,10],
		[8,7,6,11,12,13,18,17,16,15,10,5]]
	for n in range(34,100):
		var chapter := floori(n/10.0)
		var stage := n%10
		var final := stage == 9
		var path: Array = paths[(n+chapter)%5].duplicate()
		if stage >= 5:
			path.reverse()
		var layout_data := {"orders":[], "queue":[], "start":{}, "blocked":[4,19],
				"mode":"sort" if final or n%3 == 0 else "zone" if n%3 == 1 else "dual",
				"title": TITLES[chapter-3]+" · "+ROUTE_NAMES[stage], "tip":"Соберите обе отмеченные клетки"}
		if n%2 == 0 or final:
			layout_data.mirror = true
			layout_data.blocked = []
		if layout_data.mode == "sort":
			layout_data.tip = "Разложите товары в порядке значков"
		elif layout_data.mode == "zone":
			layout_data.tip = "Заполните все клетки контура"
		if chapter in [4,5,7,9] or final:
			layout_data.scanner = 0 if n%2 == 0 else 15
			layout_data.tip = "Сначала поставьте коробку на сканер"
			if stage >= 5:
				layout_data.seal = 19 if layout_data.has("mirror") else 3
				layout_data.tip = "Проведите груз через обе рамки"
		if chapter in [6,8,9] or final:
			layout_data.rotor = [6,7,12,11] if stage<5 else [7,8,13,12]
			layout_data.tip = "Приёмка сдвигает четыре коробки"
		if chapter == 4:
			layout_data.rotor = [5,6,7,8]
			layout_data.tip = "Приёмка сдвигает ленту вправо"
		var limits := []
		for order_id in 5:
			var qty := 7 + mini(5, floori(stage/3.0) + order_id%2 + int(chapter >= 8))
			var batch := [0,0,0,0,0,0]
			for j in qty:
				var item := (n*7 + order_id*5 + j*5 + floori(j/3.0)*stage) % 6
				batch[item] += 1
				layout_data.queue.append(item)
			layout_data.orders.append(batch)
			limits.append(3*qty + 4)
		LEVELS.append(layout_data)
		ROUTES.append(path)
		EXPRESS.append(limits)
