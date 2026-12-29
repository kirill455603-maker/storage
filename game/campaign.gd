extends RefCounted

const Shift := preload("res://game/shift.gd")
const VERSION := 1
const COUNT := len(Shift.LEVELS)

var current := 0
var cleared := 0
var _using_backup := false
var shifts: Array[Shift] = []
var active: Shift:
	get:
		return shifts[current]


func _init() -> void:
	for i in COUNT:
		shifts.append(Shift.new(i))


func select(index: int) -> bool:
	if index < 0 or index >= COUNT or index > cleared:
		return false
	current = index
	return true


func send() -> bool:
	if not active.send():
		return false
	if active.finished():
		cleared = maxi(cleared, current + 1)
	return true


func snapshot() -> Dictionary:
	var states := []
	for i in mini(cleared + 1, COUNT):
		var g := shifts[i]
		states.append({"completed": g.completed, "cursor": g.cursor,
				"reserve": g.reserve, "board": g.board.duplicate()})
	return {"version": VERSION, "current": current, "cleared": cleared, "shifts": states}


# JSON numbers arrive as floats. Validate before converting or indexing.
static func _integer(value: Variant, low: int, high: int) -> bool:
	return (typeof(value) in [TYPE_INT, TYPE_FLOAT] and value >= low
			and value <= high and int(value) == value)


static func _read_shift(g: Shift, data: Variant) -> bool:
	if not data is Dictionary or not data.get("board") is Array:
		return false
	if (data.board.size() != Shift.SIZE or not _integer(data.get("reserve"), -1, 2)
			or not _integer(data.get("completed"), 0, g.layout.orders.size())
			or not _integer(data.get("cursor"), 0, g.layout.queue.size())):
		return false
	# Account for every item, including goods held in reserve.
	var stock := [0, 0, 0]
	for item in g.layout.start.values():
		stock[item] += 1
	for i in int(data.cursor):
		stock[g.layout.queue[i]] += 1
	for i in int(data.completed):
		for kind in stock.size():
			stock[kind] -= g.layout.orders[i][kind]
	var occupied := 0
	for slot in Shift.SIZE:
		var item = data.board[slot]
		if not _integer(item, -1, 2):
			return false
		if item != Shift.EMPTY:
			if slot in g.layout.blocked:
				return false
			occupied += 1
			stock[int(item)] -= 1
	if data.reserve != Shift.EMPTY:
		stock[int(data.reserve)] -= 1
	if stock != [0, 0, 0]:
		return false
	if occupied + g.layout.blocked.size() >= Shift.SIZE and data.reserve != Shift.EMPTY:
		return false
	g.restore(data)
	return true


func restore(data: Variant) -> bool:
	if not data is Dictionary or not _integer(data.get("version"), VERSION, VERSION):
		return false
	if not _integer(data.get("cleared"), 0, COUNT) or not data.get("shifts") is Array:
		return false
	var unlocked := mini(int(data.cleared) + 1, COUNT)
	if data.shifts.size() != unlocked or not _integer(data.get("current"), 0, unlocked - 1):
		return false
	var loaded: Array[Shift] = []
	for i in COUNT:
		var g := Shift.new(i)
		if i < unlocked and not _read_shift(g, data.shifts[i]):
			return false
		if g.finished() and i >= data.cleared:
			return false
		loaded.append(g)
	shifts = loaded
	cleared = int(data.cleared)
	current = int(data.current)
	return true


func load_progress(path: String) -> bool:
	for candidate in [path, path + ".bak"]:
		if not FileAccess.file_exists(candidate):
			continue
		var file := FileAccess.open(candidate, FileAccess.READ)
		var json := JSON.new()
		if file != null and json.parse(file.get_as_text()) == OK and restore(json.data):
			_using_backup = candidate != path
			return true
	return false


func save_progress(path: String) -> bool:
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	var success := file.store_string(JSON.stringify(snapshot()))
	file.close()
	if not success:
		return false
	# Keep the last complete save if the app stops between renames.
	if not _using_backup and FileAccess.file_exists(path):
		if DirAccess.rename_absolute(path, path + ".bak") != OK:
			return false
	if DirAccess.rename_absolute(temp, path) != OK:
		return false
	_using_backup = false
	return true
