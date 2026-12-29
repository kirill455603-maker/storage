extends RefCounted

enum Item { SHOES, CUP, BOOK }

const WIDTH := 5
const HEIGHT := 4
const SIZE := WIDTH * HEIGHT
const INTAKE := SIZE
const RESERVE := SIZE + 1
const EMPTY := -1

const S := Item.SHOES
const C := Item.CUP
const B := Item.BOOK

# Quantities use Item order. Each queue also contains stock for later orders.
const LEVELS := [
	{
		"title": "Приёмка", "blocked": [],
		"orders": [[2, 1, 0], [0, 1, 2], [2, 1, 1], [1, 2, 1], [2, 1, 2]],
		"start": {6: S, 7: C, 13: B, 15: C},
		"queue": [S, B, S, B, C, S, B, C, C, S, B, S, C, B, S],
	},
	{
		"title": "Первый затор", "blocked": [7],
		"orders": [[1, 1, 2], [2, 2, 0], [1, 0, 3], [2, 1, 1], [1, 2, 2]],
		"start": {1: B, 5: C, 9: S, 12: S, 18: C},
		"queue": [C, B, B, B, C, S, S, C, B, B, B, S, C, B, S, S],
	},
	{
		"title": "Узкий проход", "blocked": [6, 13],
		"orders": [[3, 0, 1], [1, 2, 2], [0, 3, 1], [2, 1, 2], [1, 3, 1]],
		"start": {0: C, 4: C, 8: B, 11: S, 16: B, 19: S},
		"queue": [C, B, B, S, S, S, B, C, B, C, S, C, C, B, S, C, C],
	},
	{
		"title": "Пересорт", "blocked": [3, 7, 16],
		"orders": [[2, 3, 0], [1, 1, 3], [3, 1, 1], [0, 3, 2], [2, 1, 2]],
		"start": {0: S, 4: B, 6: C, 9: S, 10: B, 13: B, 18: C},
		"queue": [B, S, B, C, B, S, S, C, S, C, C, C, B, C, S, C, S, B],
	},
	{
		"title": "Час пик", "blocked": [1, 8, 11, 18],
		"orders": [[3, 1, 1], [0, 3, 2], [2, 0, 3], [2, 3, 1], [1, 2, 3]],
		"start": {0: B, 3: S, 5: C, 7: B, 9: S, 12: B, 15: C, 19: C},
		"queue": [B, B, S, B, S, C, C, B, B, S, B, S, S, C, C, B, C, C, S],
	},
	{
		"title": "Полный склад", "blocked": [2, 6, 9, 13, 16],
		"orders": [[1, 4, 1], [3, 1, 2], [0, 2, 4], [3, 2, 1], [2, 2, 3]],
		"start": {0: S, 3: C, 5: B, 7: B, 10: C, 12: S, 14: S, 17: B, 19: C},
		"queue": [S, C, B, S, S, S, C, B, C, C, B, B, B, B, B, B, S, C, C, S, C, C],
	},
]

# Successive prefixes of each route form a connected loading area.
const ROUTES := [
	[5, 6, 7, 8, 9], [0, 1, 2, 3, 4], [0, 1, 2, 3, 4],
	[0, 1, 2, 5, 10], [0, 5, 6, 7, 10, 12], [0, 5, 10, 11, 12, 7, 8],
]

var moves := 0
var hints := 0
var history: Array[Dictionary] = []
var undo_limit := 1
var level: int
var layout: Dictionary:
	get:
		return LEVELS[level]
var completed := 0
var cursor := 0
var reserve := EMPTY
var board: Array[int] = []
var selected: Array[int] = []


func _init(index := 0) -> void:
	level = index
	reset()


func reset() -> void:
	moves = 0
	hints = 0
	history.clear()
	completed = 0
	cursor = 0
	reserve = EMPTY
	board.resize(SIZE)
	board.fill(EMPTY)
	for slot in layout.start:
		board[slot] = layout.start[slot]
	_refresh_selection()


# The campaign checks the inventory and bounds before passing a snapshot.
func restore(data: Dictionary) -> void:
	history.clear()
	moves = int(data.get("moves", data.cursor))
	hints = int(data.get("hints", 0))
	completed = int(data.completed)
	cursor = int(data.cursor)
	reserve = int(data.reserve)
	for i in SIZE:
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
	return board[slot] if slot >= 0 and slot < SIZE else EMPTY


# Always leave at least one free destination across the board and reserve.
# This lets players rearrange even if they take stock as early as possible.
func intake_full() -> bool:
	return board.count(EMPTY) - layout.blocked.size() <= int(reserve != EMPTY)


func can_move(source: int, target: int) -> bool:
	return (not finished() and item_at(source) != EMPTY
			and target not in layout.blocked
			and (source != INTAKE or not intake_full())
			and (target == RESERVE or (target >= 0 and target < SIZE))
			and item_at(target) == EMPTY)


func move(source: int, target: int) -> bool:
	# Commit only on drop. A cancelled drag does not change the queue or board.
	if not can_move(source, target):
		return false
	history.append({"board": board.duplicate(), "reserve": reserve, "cursor": cursor})
	if history.size() > undo_limit:
		history.pop_front()
	moves += 1
	var item := item_at(source)
	if source == INTAKE:
		cursor += 1
	elif source == RESERVE:
		reserve = EMPTY
	else:
		board[source] = EMPTY
	if target == RESERVE:
		reserve = item
	else:
		board[target] = item
	_refresh_selection()
	return true


func send() -> bool:
	if selected.is_empty():
		return false
	history.clear()
	for slot in selected:
		board[slot] = EMPTY
	completed += 1
	_refresh_selection()
	return true


func undo() -> bool:
	if history.is_empty():
		return false
	var last: Dictionary = history.pop_back()
	board = last.board
	reserve = last.reserve
	cursor = last.cursor
	moves -= 1
	_refresh_selection()
	return true


func dock() -> int:
	return ROUTES[level][completed] if level >= 2 and not finished() else EMPTY


func dock_item() -> int:
	if level < 4 or finished():
		return EMPTY
	var index := completed
	for kind in 3:
		if index < order()[kind]:
			return kind
		index -= order()[kind]
	return EMPTY


func target_moves() -> int:
	return 2 * (layout.start.size() + layout.queue.size())


func stars() -> int:
	if not finished():
		return 0
	return 1 + int(moves <= target_moves()) + int(hints == 0)


func _refresh_selection() -> void:
	selected.clear()
	if dock_item() != EMPTY and item_at(dock()) != dock_item():
		return
	selected = find_group(board, order(), dock())


# A fixed target makes repeated hints converge even if every floor slot is
# occupied. Only offer ordinary moves, never change the inventory here.
func suggest() -> Array[int]:
	if finished() or not selected.is_empty():
		return []
	# Prefer an immediate dispatch over rebuilding a different group.
	if not intake_full() and item_at(INTAKE) != EMPTY:
		var trial := board.duplicate()
		for slot in SIZE:
			if not can_move(INTAKE, slot):
				continue
			trial[slot] = item_at(INTAKE)
			if ((dock_item() == EMPTY or trial[dock()] == dock_item())
					and not find_group(trial, order(), dock()).is_empty()):
				return [INTAKE, slot]
			trial[slot] = EMPTY
	var route: Array = ROUTES[level]
	if level == 0 and completed == 1:
		route = [12, 13, 14]
	var fixed := []
	for kind in 3:
		for n in order()[kind]:
			var dest: int = route[fixed.size()]
			if board[dest] == kind:
				fixed.append(dest)
				continue
			if board[dest] != EMPTY:
				return [dest, _free_except(dest)]
			for source in SIZE:
				if source not in fixed and board[source] == kind:
					return [source, dest]
			if reserve == kind:
				return [RESERVE, dest]
			if item_at(INTAKE) == kind:
				return [INTAKE, dest]
			return [INTAKE, _free_except(dest)]
	return []


func _free_except(excluded: int) -> int:
	for slot in range(SIZE - 1, -1, -1):
		if slot != excluded and slot not in layout.blocked and board[slot] == EMPTY:
			return slot
	return RESERVE


static func find_group(cells: Array[int], required: Array, anchor := EMPTY) -> Array[int]:
	if required.is_empty():
		return []
	var seen := {}
	var group: Array[int] = []
	var remaining := required.duplicate()
	for start in SIZE:
		if anchor != EMPTY and anchor != start:
			continue
		if _grow(cells, start, group, remaining, 0, seen):
			return group
	return []


# Extend from every selected cell so branched shapes work too. A bit mask
# identifies the subset independently of the order in which we reached it.
static func _grow(cells: Array[int], slot: int, group: Array[int],
		remaining: Array, mask: int, seen: Dictionary) -> bool:
	var item := cells[slot]
	if item == EMPTY or remaining[item] == 0:
		return false
	var next_mask := mask | (1 << slot)
	if seen.has(next_mask):
		return false
	seen[next_mask] = true
	group.append(slot)
	remaining[item] -= 1
	if remaining.max() == 0:
		return true
	for i in group.size():
		var origin := group[i]
		for neighbor in [origin - WIDTH, origin - 1, origin + 1, origin + WIDTH]:
			if neighbor < 0 or neighbor >= SIZE:
				continue
			if absi(neighbor % WIDTH - origin % WIDTH) > 1:
				continue
			if _grow(cells, neighbor, group, remaining, next_mask, seen):
				return true
	remaining[item] += 1
	group.pop_back()
	return false
