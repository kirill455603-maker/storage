extends RefCounted

const Shift := preload("res://game/shift.gd")
const Economy := preload("res://game/economy.gd")
const Depot := preload("res://game/depot.gd")
const VERSION := 12
const PRIORITY_PAY := 8
const INKS := [
	["Мандарин", 0, Color("#ffad55")], ["Мята", 1, Color("#68ffdc")],
	["Малина", 3, Color("#ff85ac")], ["Лаванда", 9, Color("#cda7ff")],
	["Лагуна", 24, Color("#61dbff")], ["Золото", 54, Color("#ffdf63")],
	["Северное сияние", 90, Color("#aafa8a")], ["Радуга", 102, Color.WHITE],
]
var ink := 0
var loading := {}
var helped: Array[int] = []
# Name, cumulative personal bests required, sky, floor and dispatch trail.
const THEMES := [
	["Терминал", 0, Color("#17445a"), Color("#081a2b"), Color("#66f2bd")],
	["Закат", 2, Color("#a14648"), Color("#2d183b"), Color("#ffb169")],
	["Полярная ночь", 12, Color("#086d71"), Color("#061437"), Color("#82ffeb")],
	["Сакура", 35, Color("#813d72"), Color("#261636"), Color("#ffb2da")],
	["Орбита", 80, Color("#453f99"), Color("#0d1035"), Color("#bfacff")],
	["Солнечный порт", 150, Color("#955717"), Color("#312123"), Color("#ffe173")],
]
var theme := 0
const OLD_COUNT := 6
const COUNT := 100

const Journal := preload("res://game/journal.gd")
var journal := Journal.new()
var depot := Depot.new()
var music := true
var sounds := true
var haptics := true
var reduced := false
var effects := true
var levels := [80,80,80]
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
	var moves_used := active.moves-active.order_start
	var opening := current==0 and active.completed==4 and cleared==0
	var prior := active.print_count()
	var old_chain := active.best_chain
	var premium := active.priority and current == cleared and active.completed == 4
	if not active.send():
		return false
	economy.refresh(Economy.today())
	last_gain = economy.deliver(goods, active.finished(), current == cleared)
	if premium:
		last_gain += PRIORITY_PAY
		economy.coins += PRIORITY_PAY
	if opening and 9 not in depot.gifts:
		depot.gifts.append(9)
		depot.wear[3] = 9
	journal.track(self,6,goods.reduce(func(a,b): return a+b,0))
	if moves_used == 1:
		journal.track(self,0)
	if active.chain() == 5 and old_chain < 5:
		journal.coupons += 1
	if active.chain() == 3:
		journal.track(self,1)
	if active.print_count() > prior:
		journal.track(self,3)
	if active.finished() and active.hints == 0:
		journal.track(self,4)
	if active.stencil():
		journal.track(self,7)
	if journal.special and active.express.back():
		journal.special = false
		economy.coins += 50
		last_gain += 50
	economy.coins += rank()
	last_gain += rank()
	if active.finished():
		previous_record = fewest[current]
		if previous_record == 0 or active.moves < previous_record:
			fewest[current] = active.moves
		cleared = maxi(cleared, current + 1)
		for g in shifts:
			g.expand_to(rank())
		best[current] = maxi(best[current], active.stars())
		_apply_upgrades()
	return true


func express_points() -> int:
	var total := 0
	for g in shifts:
		total += g.best_chain
	return total


func choose_theme(index: int) -> bool:
	if index < 0 or index >= THEMES.size() or express_points() < THEMES[index][1]:
		return false
	theme = index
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


func prints_total() -> int:
	var total := 0
	for g in shifts:
		total += g.print_count()
	return total


func snapshot() -> Dictionary:
	var states := []
	for i in mini(cleared + 1, COUNT):
		var g := shifts[i]
		var data := g.state()
		if g.route_cost > 0:
			data.run = {"start":g.checkpoint.duplicate(true), "cost":g.route_cost, "pad":g.pad_slot, "boosted":g.boosted,
					"spent":g.spent, "retries":g.retries, "priority":g.priority}
		states.append(data)
	return {"loading":loading.duplicate(true),"reduced":reduced,"effects":effects,"levels":levels.duplicate(),"journal": journal.snapshot(), "helped": helped.duplicate(), "haptics": haptics, "ink": ink, "version": VERSION, "theme": theme, "music": music, "sounds": sounds, "trained": trained,
			 "depot": depot.snapshot(), "economy": economy.snapshot(), "gold_theme": gold_theme, "best": best.duplicate(), "fewest": fewest.duplicate(), "current": current, "cleared": cleared, "shifts": states}


# JSON numbers arrive as floats. Validate before converting or indexing.
static func _integer(value: Variant, low: int, high: int) -> bool:
	return (typeof(value) in [TYPE_INT, TYPE_FLOAT] and value >= low
			and value <= high and int(value) == value)


static func _read_shift(g: Shift, data: Variant, version := 6) -> bool:
	if not data is Dictionary or not data.get("board") is Array:
		return false
	if not _integer(data.get("moves", 0), 0, 1000000000) or not _integer(data.get("hints", 0), 0, 1000000000):
		return false
	if version >= 11:
		if not _integer(data.get("plan_rank"), 0, g.rank if g.level > 0 else 0):
			return false
		g.set_plan(int(data.plan_rank))
	var types: int = g.layout.orders[0].size()
	if (data.board.size() != (g.board.size() if version >= 10 else Shift.SIZE) or not _integer(data.get("reserve"), -1, types - 1)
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
	for slot in data.board.size():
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
	if occupied + g.layout.blocked.size() >= data.board.size() and data.reserve != Shift.EMPTY:
		return false
	if version < 7:
		# Older saves did not track moves per order. Start a fresh allowance
		# on the current order without awarding points for earlier deliveries.
		data = data.duplicate()
		data.express = []
		data.express.resize(int(data.completed))
		data.express.fill(false)
		data.order_start = int(data.get("moves", data.cursor)) if data.completed > 0 else 0
		data.best_chain = 0
		data.swap_used = false
	if not data.get("express") is Array or data.express.size() != data.completed:
		return false
	if not _integer(data.get("order_start"), 0, int(data.get("moves", data.cursor))):
		return false
	if not _integer(data.get("best_chain"), 0, g.layout.orders.size()) or not data.get("swap_used") is bool:
		return false
	var streak := 0
	for hit in data.express:
		if not hit is bool:
			return false
		streak = streak + 1 if hit else 0
		if streak > data.best_chain:
			return false
	if version < 8:
		data = data.duplicate()
		data.prints = 0
		data.last_slot = Shift.EMPTY
	if not _integer(data.get("prints"), 0, 7) or not _integer(data.get("last_slot"), -1, Shift.RESERVE):
		return false
	if not _integer(data.get("turns", 0), 0, 3) or not data.get("pallets", []) is Array:
		return false
	var used := {}
	for group in data.get("pallets", []):
		if not group is Array or group.size() < 2 or group.size() > g.rank + 1:
			return false
		var connected := []
		for cell in group:
			if not _integer(cell, 0, data.board.size()-1) or used.has(int(cell)) or data.board[int(cell)] == Shift.EMPTY:
				return false
			used[int(cell)] = true
			if not connected.is_empty() and not connected.has(int(cell)):
				return false
			connected.append_array(Shift.neighbors[int(cell)])
	if version < 10 and data.last_slot == Shift.SIZE + 1:
		data = data.duplicate()
		data.last_slot = Shift.RESERVE
	g.restore(data)
	if g.last_slot != Shift.EMPTY and (g.moves <= g.order_start or g.item_at(g.last_slot) == Shift.EMPTY or g.last_slot == Shift.INTAKE):
		return false
	if g.completed == 0 and g.order_start != 0:
		return false
	if g.finished() and g.order_start != g.moves:
		return false
	if g.swap_used and (g.finished() or streak < 2 or g.moves <= g.order_start):
		return false
	if version < 12 or not data.has("run"):
		return true
	var run = data.run
	if not run is Dictionary or not run.get("start") is Dictionary or g.finished() or g.level < 3 or g.plan_rank == 0 or g.completed == 0:
		return false
	if not _integer(run.get("cost"),1,400) or not _integer(run.get("spent"),0,2000) or not _integer(run.get("retries"),0,3):
		return false
	if not run.get("priority") is bool or (run.priority and (g.completed != 4 or run.retries > 0)):
		return false
	var attempts := g.moves - g.order_start
	if run.spent < attempts or run.spent > attempts*2:
		return false
	var base := Shift.new(g.level)
	base.expand_to(g.rank,false)
	if not _read_shift(base,g.run_start(run.start),11) or base.cursor > g.cursor:
		return false
	if not _integer(run.get("pad"),-1,g.board.size()-1) or not run.get("boosted") is bool:
		return false
	if run.pad in g.layout.blocked or (run.boosted and (run.pad < 0 or base.cursor >= g.cursor)):
		return false
	g.pad_slot = int(run.pad)
	g.boosted = run.boosted
	g.checkpoint = base.inventory()
	g.route_cost = int(run.cost)
	g.spent = int(run.spent)
	g.retries = int(run.retries)
	g.priority = run.priority
	return g.remaining() >= -1


func restore(data: Variant) -> bool:
	if not data is Dictionary or not _integer(data.get("version"), 1, VERSION):
		return false
	var old := int(data.version) < 3
	var saved_count: int = [0, OLD_COUNT, OLD_COUNT, 16, 24, 34, 34, 34, 34, COUNT, COUNT, COUNT, COUNT][int(data.version)]
	for key in ["music", "sounds", "trained", "haptics", "effects", "reduced"]:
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
	if data.version >= 6 and (not data.get("fewest") is Array or data.fewest.size() != saved_count):
		return false
	var loaded: Array[Shift] = []
	var points := 0
	for i in COUNT:
		var g := Shift.new(i)
		g.expand_to(Depot.rank_for(int(data.cleared)), i >= unlocked)
		if i < unlocked and not _read_shift(g, data.shifts[i], int(data.version)):
			return false
		# Old runs retain their exact inventory until restart. Upgrade untouched
		# shifts only after validating their original stock.
		if data.version < 11 and g.moves == 0 and g.cursor == 0 and g.completed == 0 and g.hints == 0 and g.turns == 0:
			g.reset()
		if g.finished() and i >= data.cleared:
			return false
		var minimum := g.moves if g.finished() else 0
		if data.version >= 6 and i < saved_count:
			if not _integer(data.fewest[i], 0, 1000000000):
				return false
			minimum = int(data.fewest[i])
			if minimum > 0 and (i >= data.cleared or minimum < ceili(float(Shift.LEVELS[i].queue.size()) / (g.rank + 1))):
				return false
			if g.finished() and g.moves > 0 and (minimum == 0 or minimum > g.moves):
				return false
		minima.append(minimum)
		if i >= data.cleared and g.prints >= (1 << maxi(0, g.completed - 2)):
			return false
		if i >= data.cleared and g.best_chain > g.completed:
			return false
		points += g.best_chain
		loaded.append(g)
	var selected_theme = data.get("theme") if data.version >= 7 else 0
	if not _integer(selected_theme, 0, THEMES.size() - 1) or points < THEMES[int(selected_theme)][1]:
		return false
	var chosen = data.get("ink") if data.version >= 8 else 0
	var total := 0
	for g in loaded:
		total += g.print_count()
	if not _integer(chosen, 0, INKS.size() - 1) or total < INKS[int(chosen)][1]:
		return false
	var diary := Journal.new()
	if data.has("journal") and not diary.restore(data.journal):
		return false
	var wins = data.get("helped", [])
	if not wins is Array or wins.size() > COUNT:
		return false
	var checked: Array[int] = []
	for win in wins:
		if not _integer(win,2,mini(data.cleared,COUNT-1)) or int(win) in checked:
			return false
		checked.append(int(win))
	var mix = data.get("levels",[80,80,80])
	if not mix is Array or mix.size()!=3:
		return false
	for volume in mix:
		if not _integer(volume,0,100):
			return false
	levels = [int(mix[0]),int(mix[1]),int(mix[2])]
	loading = data.get("loading",{}).duplicate(true) if data.get("loading") is Dictionary else {}
	journal = diary
	if not data.get("journal",{}).has("substitute") and data.cleared < 8 and diary.quest_day%8 == 7:
		diary.substitute = true
	helped = checked
	ink = int(chosen)
	theme = int(selected_theme)
	music = data.get("music", true)
	sounds = data.get("sounds", true)
	haptics = data.get("haptics", true)
	reduced = data.get("reduced",false)
	effects = data.get("effects",true)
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
