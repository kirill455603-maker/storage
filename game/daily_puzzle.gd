extends RefCounted

# A digit is a product type. The board is stored row by row.
const GOAL := "012012012"
const EDGES := [
	[0, 1], [1, 2], [3, 4], [4, 5], [6, 7], [7, 8],
	[0, 3], [1, 4], [2, 5], [3, 6], [4, 7], [5, 8],
]
const WIN := 20
const PERFECT := 10

static var distances := {GOAL: 0}
static var _choices := {}

var start := ""
var board := ""
var moves := 0
var best := 0
var day := -1
var streak := 0
var last_win := -1


static func exchanged(state: String, a: int, b: int) -> String:
	var result := state
	result[a] = state[b]
	result[b] = state[a]
	return result


# Every swap is reversible. Breadth-first search from the sorted board
# computes exact distances for all 9! / (3! ^ 3) possible boards once.
static func _build_table() -> void:
	var queue := [GOAL]
	var head := 0
	while head < queue.size():
		var state: String = queue[head]
		head += 1
		var distance: int = distances[state] + 1
		for edge in EDGES:
			if state[edge[0]] == state[edge[1]]:
				continue
			var next := exchanged(state, edge[0], edge[1])
			if distances.has(next):
				continue
			distances[next] = distance
			queue.append(next)
			if not _choices.has(distance):
				_choices[distance] = []
			_choices[distance].append(next)


func begin(date: int) -> void:
	if _choices.is_empty():
		_build_table()
	if date <= day:
		return
	day = date
	if day - last_win > 1:
		streak = 0
		last_win = -1
	var pool: Array = _choices[4 + day % 5]
	start = pool[floori(day / 5.0) % pool.size()]
	best = 0
	restart()


func restart() -> void:
	board = start
	moves = 0


func target() -> int:
	return distances[start]


func solved() -> bool:
	return board == GOAL


func can_swap(a: int, b: int) -> bool:
	if start.is_empty() or solved() or a < 0 or b < 0 or a >= 9 or b >= 9 or board[a] == board[b]:
		return false
	return absi(a - b) == 3 or (absi(a - b) == 1 and maxi(a, b) % 3 != 0)


func suggest() -> Array:
	if start.is_empty() or solved():
		return []
	for edge in EDGES:
		if distances[exchanged(board, edge[0], edge[1])] < distances[board]:
			return edge
	return []


# Negative means rejected. A legal swap can earn zero, one or both bonuses.
func play(a: int, b: int) -> int:
	if not can_swap(a, b):
		return -1
	board = exchanged(board, a, b)
	moves += 1
	if not solved():
		return 0
	var reward := 0
	if best == 0:
		reward += WIN
		streak += 1
		last_win = day
	if moves == target() and best != target():
		reward += PERFECT
	best = moves if best == 0 else mini(best, moves)
	return reward


func snapshot() -> Dictionary:
	return {"board": board, "moves": moves, "best": best, "streak": streak, "last_win": last_win}


func restore(data: Variant) -> bool:
	if not data is Dictionary or not data.get("board") is String or not distances.has(data.board):
		return false
	for key in ["moves", "best", "streak", "last_win"]:
		var value = data.get(key)
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or value < (-1 if key == "last_win" else 0) \
				or value > 1000000000 or value != int(value):
			return false
	if data.best != 0 and data.best < target():
		return false
	if data.board == GOAL and (data.best == 0 or data.moves < data.best):
		return false
	if data.moves == 0 and data.board != start:
		return false
	if absi(target() - distances[data.board]) > data.moves:
		return false
	if data.streak == 0:
		if data.last_win != -1 or data.best != 0:
			return false
	elif data.last_win != day - int(data.best == 0) or data.streak > data.last_win + 1:
		return false
	board = data.board
	moves = int(data.moves)
	best = int(data.best)
	streak = int(data.streak)
	last_win = int(data.last_win)
	return true
