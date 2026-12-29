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
	for slot in selected:
		board[slot] = EMPTY
	completed += 1
	_refresh_selection()
	return true


func _refresh_selection() -> void:
	selected = find_group(board, order())


static func find_group(cells: Array[int], required: Array) -> Array[int]:
	if required.is_empty():
		return []
	var seen := {}
	var group: Array[int] = []
	var remaining := required.duplicate()
	for start in SIZE:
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
