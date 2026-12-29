extends RefCounted

const Shift := preload("res://game/shift.gd")
const Economy := preload("res://game/economy.gd")
const VERSION := 3
const OLD_COUNT := 6
const COUNT := len(Shift.LEVELS)

var economy := Economy.new()
var last_gain := 0
var best: Array[int] = []
var gold_theme := false
var current := 0
var cleared := 0
var _using_backup := false
var shifts: Array[Shift] = []
var active: Shift:
	get:
		return shifts[current]


func _init() -> void:
	economy.refresh(Economy.today())
	for i in COUNT:
		shifts.append(Shift.new(i))
		best.append(0)


func select(index: int) -> bool:
	if index < 0 or index >= COUNT or index > cleared:
		return false
	current = index
	return true


func send() -> bool:
	var goods := active.order()
	if not active.send():
		return false
	economy.refresh(Economy.today())
	last_gain = economy.deliver(goods, active.finished(), current == cleared)
	if active.finished():
		cleared = maxi(cleared, current + 1)
		best[current] = maxi(best[current], active.stars())
		_apply_upgrades()
	return true


func buy(index: int) -> bool:
	if not economy.buy(index):
		return false
	_apply_upgrades()
	return true


func _apply_upgrades() -> void:
	for g in shifts:
		g.undo_limit = 1 + int(cleared >= 2) + int(cleared >= 4)
		g.undo_limit += 2 if economy.owned[Economy.Upgrade.HISTORY] else 0
		g.move_bonus = 6 if economy.owned[Economy.Upgrade.ROUTING] else 0
		g.free_hint = int(economy.owned[Economy.Upgrade.MENTOR])


func preview_count() -> int:
	return int(cleared >= 1) + int(cleared >= 3) + int(economy.owned[Economy.Upgrade.FORECAST])


func snapshot() -> Dictionary:
	var states := []
	for i in mini(cleared + 1, COUNT):
		var g := shifts[i]
		states.append({"scanned": g.scanned, "moves": g.moves, "hints": g.hints, "completed": g.completed, "cursor": g.cursor,
				"reserve": g.reserve, "board": g.board.duplicate()})
	return {"version": VERSION, "economy": economy.snapshot(), "gold_theme": gold_theme, "best": best.duplicate(), "current": current, "cleared": cleared, "shifts": states}


# JSON numbers arrive as floats. Validate before converting or indexing.
static func _integer(value: Variant, low: int, high: int) -> bool:
	return (typeof(value) in [TYPE_INT, TYPE_FLOAT] and value >= low
			and value <= high and int(value) == value)


static func _read_shift(g: Shift, data: Variant) -> bool:
	if not data is Dictionary or not data.get("board") is Array:
		return false
	if not _integer(data.get("moves", 0), 0, 1000000000) or not _integer(data.get("hints", 0), 0, 1000000000):
		return false
	if (data.board.size() != Shift.SIZE or not _integer(data.get("reserve"), -1, 2)
			or not _integer(data.get("completed"), 0, g.layout.orders.size())
			or not _integer(data.get("cursor"), 0, g.layout.queue.size())):
		return false
	if not data.get("scanned", false) is bool:
		return false
	if data.get("scanned", false) and (not g.layout.has("scanner") or data.completed == 5):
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
	if not data is Dictionary or not _integer(data.get("version"), 1, VERSION):
		return false
	var old := int(data.version) < VERSION
	var saved_count := OLD_COUNT if old else COUNT
	var wallet := Economy.new()
	if not old and not wallet.restore(data.get("economy")):
		return false
	wallet.refresh(Economy.today())
	if not _integer(data.get("cleared"), 0, saved_count) or not data.get("shifts") is Array:
		return false
	var unlocked := mini(int(data.cleared) + 1, saved_count)
	if data.shifts.size() != unlocked or not _integer(data.get("current"), 0, unlocked - 1):
		return false
	var records: Array[int] = []
	if data.version >= 2 and (not data.get("best") is Array or data.best.size() != saved_count):
		return false
	for i in COUNT:
		var record = data.best[i] if data.version >= 2 and i < saved_count else int(i < data.cleared)
		if not _integer(record, 0, 3):
			return false
		records.append(int(record))
	var loaded: Array[Shift] = []
	for i in COUNT:
		var g := Shift.new(i)
		if i < unlocked and not _read_shift(g, data.shifts[i]):
			return false
		if g.finished() and i >= data.cleared:
			return false
		loaded.append(g)
	gold_theme = data.get("gold_theme", false) is bool and data.get("gold_theme", false)
	if old:
		# Credit historical deliveries once, without counting them as today's tasks.
		for i in unlocked:
			var delivered := 5 if i < data.cleared else loaded[i].completed
			wallet.coins += delivered * Economy.ORDER_PAY
		wallet.coins += int(data.cleared) * Economy.FIRST_PAY
	economy = wallet
	best = records
	shifts = loaded
	cleared = int(data.cleared)
	current = int(data.current)
	_apply_upgrades()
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
