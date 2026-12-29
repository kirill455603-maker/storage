extends RefCounted

enum Item { SHOES, CUP, BOOK }

const WIDTH := 5
const HEIGHT := 4
const SIZE := WIDTH * HEIGHT
const INTAKE := SIZE
const RESERVE := SIZE + 1
const EMPTY := -1

# Quantities are in Item order. Only the board can contribute to an order.
const ORDERS := [
	[2, 1, 0],
	[0, 1, 2],
	[2, 1, 1],
	[1, 2, 1],
	[2, 1, 2],
]
const START := {6: Item.SHOES, 7: Item.CUP, 13: Item.BOOK, 15: Item.CUP}
const QUEUE := [
	Item.SHOES, Item.BOOK, Item.SHOES, Item.BOOK, Item.CUP,
	Item.SHOES, Item.BOOK, Item.CUP, Item.CUP, Item.SHOES,
	Item.BOOK, Item.SHOES, Item.CUP, Item.BOOK, Item.SHOES,
]

var completed := 0
var cursor := 0
var reserve := EMPTY
var board: Array[int] = []
var selected: Array[int] = []


func _init() -> void:
	reset()


func reset() -> void:
	completed = 0
	cursor = 0
	reserve = EMPTY
	board.resize(SIZE)
	board.fill(EMPTY)
	for slot in START:
		board[slot] = START[slot]
	_refresh_selection()


func finished() -> bool:
	return completed == ORDERS.size()


func order() -> Array:
	return [] if finished() else ORDERS[completed]


func item_at(slot: int) -> int:
	if slot == INTAKE:
		return QUEUE[cursor] if cursor < QUEUE.size() else EMPTY
	if slot == RESERVE:
		return reserve
	return board[slot] if slot >= 0 and slot < SIZE else EMPTY


func can_move(source: int, target: int) -> bool:
	return (not finished() and item_at(source) != EMPTY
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
