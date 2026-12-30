extends RefCounted

const Shift := preload("res://game/shift.gd")
const Economy := preload("res://game/economy.gd")
const Depot := preload("res://game/depot.gd")
const VERSION := 6
const OLD_COUNT := 6
const COUNT := len(Shift.LEVELS)

var depot := Depot.new()
var music := true
var sounds := true
var trained := false
var economy := Economy.new()
var last_gain := 0
var best: Array[int] = []
var fewest: Array[int] = []
var previous_record := 0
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
		fewest.append(0)


func select(index: int) -> bool:
	if index < 0 or index >= COUNT or index > cleared:
		return false
	previous_record = 0
	current = index
	return true


func send() -> bool:
	var goods := active.order()
	if not active.send():
		return false
	economy.refresh(Economy.today())
	last_gain = economy.deliver(goods, active.finished(), current == cleared)
	economy.coins += rank()
	last_gain += rank()
	if active.finished():
		previous_record = fewest[current]
		if previous_record == 0 or active.moves < previous_record:
			fewest[current] = active.moves
		cleared = maxi(cleared, current + 1)
		best[current] = maxi(best[current], active.stars())
		_apply_upgrades()
	return true


func rank() -> int:
	return Depot.rank_for(cleared)


func puzzle_move(a: int, b: int) -> int:
	var gain := economy.puzzle_move(a, b)
	if gain >= 0 and economy.puzzle.solved():
		depot.solved_puzzle = true
	return gain


func medal_progress(index: int) -> int:
	match index:
		0: return int(cleared > 0 or shifts[0].completed > 0)
		2: return int(best.has(3))
		3: return int(depot.solved_puzzle)
		4: return int(depot.owned.has(true))
		6:
			var total := 0
			for record in best:
				total += record
			return total
		_: return cleared


func medal_ready(index: int) -> bool:
	return index >= 0 and index < Depot.MEDALS.size() and not depot.claimed[index] \
			and medal_progress(index) >= Depot.MEDALS[index][2]


func claim_medal(index: int) -> int:
	if not medal_ready(index):
		return 0
	depot.claimed[index] = true
	var amount: int = Depot.MEDALS[index][3]
	economy.coins += amount
	return amount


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
		states.append({"sealed": g.sealed, "scanned": g.scanned, "moves": g.moves, "hints": g.hints, "completed": g.completed, "cursor": g.cursor,
				"reserve": g.reserve, "board": g.board.duplicate()})
	return {"version": VERSION, "music": music, "sounds": sounds, "trained": trained,
			 "depot": depot.snapshot(), "economy": economy.snapshot(), "gold_theme": gold_theme, "best": best.duplicate(), "fewest": fewest.duplicate(), "current": current, "cleared": cleared, "shifts": states}


# JSON numbers arrive as floats. Validate before converting or indexing.
static func _integer(value: Variant, low: int, high: int) -> bool:
	return (typeof(value) in [TYPE_INT, TYPE_FLOAT] and value >= low
			and value <= high and int(value) == value)


static func _read_shift(g: Shift, data: Variant) -> bool:
	if not data is Dictionary or not data.get("board") is Array:
		return false
	if not _integer(data.get("moves", 0), 0, 1000000000) or not _integer(data.get("hints", 0), 0, 1000000000):
		return false
	var types: int = g.layout.orders[0].size()
	if (data.board.size() != Shift.SIZE or not _integer(data.get("reserve"), -1, types - 1)
			or not _integer(data.get("completed"), 0, g.layout.orders.size())
			or not _integer(data.get("cursor"), 0, g.layout.queue.size())):
		return false
	if not data.get("scanned", false) is bool:
		return false
	if data.get("scanned", false) and (not g.layout.has("scanner") or data.completed == 5):
		return false
	if not data.get("sealed", false) is bool:
		return false
	if data.get("sealed", false) and (not g.layout.has("seal") or not data.get("scanned", false)):
		return false
	# Account for every item, including goods held in reserve.
	var stock := []
	stock.resize(types)
	stock.fill(0)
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
		if not _integer(item, -1, types - 1):
			return false
		if item != Shift.EMPTY:
			if slot in g.layout.blocked:
				return false
			occupied += 1
			stock[int(item)] -= 1
	if data.reserve != Shift.EMPTY:
		stock[int(data.reserve)] -= 1
	if stock.count(0) != types:
		return false
	if occupied + g.layout.blocked.size() >= Shift.SIZE and data.reserve != Shift.EMPTY:
		return false
	g.restore(data)
	return true


func restore(data: Variant) -> bool:
	if not data is Dictionary or not _integer(data.get("version"), 1, VERSION):
		return false
	var old := int(data.version) < 3
	var saved_count: int = [0, OLD_COUNT, OLD_COUNT, 16, 24, 34, COUNT][int(data.version)]
	for key in ["music", "sounds", "trained"]:
		if not data.get(key, true) is bool:
			return false
	var wallet := Economy.new()
	if not old and not wallet.restore(data.get("economy")):
		return false
	var building := Depot.new()
	if data.version >= 4:
		if not building.restore(data.get("depot")):
			return false
	else:
		building.solved_puzzle = wallet.puzzle.streak > 0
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
	var minima: Array[int] = []
	if data.version == VERSION and (not data.get("fewest") is Array or data.fewest.size() != COUNT):
		return false
	var loaded: Array[Shift] = []
	for i in COUNT:
		var g := Shift.new(i)
		if i < unlocked and not _read_shift(g, data.shifts[i]):
			return false
		if g.finished() and i >= data.cleared:
			return false
		var minimum := g.moves if g.finished() else 0
		if data.version == VERSION:
			if not _integer(data.fewest[i], 0, 1000000000):
				return false
			minimum = int(data.fewest[i])
			if minimum > 0 and (i >= data.cleared or minimum < g.layout.queue.size()):
				return false
			if g.finished() and g.moves > 0 and (minimum == 0 or minimum > g.moves):
				return false
		minima.append(minimum)
		loaded.append(g)
	music = data.get("music", true)
	sounds = data.get("sounds", true)
	trained = data.get("trained", true)
	gold_theme = data.get("gold_theme", false) is bool and data.get("gold_theme", false)
	if old:
		# Credit historical deliveries once, without counting them as today's tasks.
		for i in unlocked:
			var delivered := 5 if i < data.cleared else loaded[i].completed
			wallet.coins += delivered * Economy.ORDER_PAY
		wallet.coins += int(data.cleared) * Economy.FIRST_PAY
	depot = building
	economy = wallet
	best = records
	fewest = minima
	previous_record = 0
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
