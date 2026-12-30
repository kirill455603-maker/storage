extends RefCounted

# A stop is a floor index plus 25 if the package is on board.
const WIDTH := 5
const CELLS := 25
const DIRS := [-5, 1, 5, -1]
const NAMES := ["Утренний рейс", "Тесный двор", "Час доставки"]
const PAY := [15, 25, 40]
const BONUS := 10
# Start, pickup, depot, obstacles. Each course has eight orientations.
const MAPS := [
	[
		[15, 24, 6, [0, 4, 5, 21]],
		[17, 14, 13, [1, 4, 8, 9, 22]],
		[1, 10, 6, [3, 5, 14, 17, 18, 19]],
		[14, 3, 15, [12, 19, 20, 24]],
		[20, 3, 24, [0, 4, 10, 12, 22]],
		[10, 14, 23, [5, 6, 7, 8, 12, 24]],
		[9, 20, 18, [0, 13, 14, 24]],
		[24, 10, 17, [0, 6, 12, 18, 20]],
	],
	[
		[23, 2, 8, [3, 4, 11, 15, 24]],
		[23, 21, 18, [4, 6, 8, 17, 22, 24]],
		[2, 6, 11, [1, 4, 5, 8, 9, 10, 15]],
		[17, 13, 0, [7, 8, 11, 16, 22]],
		[23, 4, 18, [0, 2, 10, 11, 13, 24]],
		[14, 2, 12, [3, 6, 8, 9, 13, 18, 20]],
		[5, 3, 22, [0, 1, 2, 15, 23]],
		[20, 22, 15, [4, 6, 9, 13, 21, 24]],
	],
	[
		[21, 9, 19, [1, 7, 14, 16, 17, 20]],
		[14, 1, 23, [2, 9, 10, 11, 17, 18, 22]],
		[15, 13, 4, [0, 1, 8, 9, 16, 17, 20, 22]],
		[11, 19, 2, [0, 3, 5, 12, 14, 16]],
		[15, 6, 16, [1, 5, 11, 12, 13, 22, 24]],
		[22, 16, 12, [1, 2, 4, 5, 6, 17, 20, 21]],
		[20, 0, 21, [4, 5, 9, 12, 14, 17]],
		[10, 0, 1, [4, 5, 15, 16, 17, 18, 21]],
	],
]

var tier: int
var start: int
var pickup: int
var depot: int
var walls: Array[int] = []
var state: int
var history: Array[int] = []
var steps := ""
var par: int
var best := 0


func _init(index: int, week: int) -> void:
	tier = index
	var layout: Array = MAPS[index][week % 8]
	var orientation := (floori(week / 8.0) + index * 3) % 8
	start = _transform(layout[0], orientation)
	pickup = _transform(layout[1], orientation)
	depot = _transform(layout[2], orientation)
	for cell in layout[3]:
		walls.append(_transform(cell, orientation))
	state = start
	par = path_to_goal().length()


static func _transform(cell: int, orientation: int) -> int:
	var p := Vector2i(cell % WIDTH, floori(float(cell) / WIDTH))
	if orientation >= 4:
		p.x = WIDTH - 1 - p.x
	for i in orientation % 4:
		p = Vector2i(WIDTH - 1 - p.y, p.x)
	return p.y * WIDTH + p.x


func solved() -> bool:
	return state == CELLS + depot


func stop(from: int, direction: int) -> int:
	if direction < 0 or direction >= DIRS.size():
		return from
	var cell := from % CELLS
	var delta: int = DIRS[direction]
	while true:
		var next := cell + delta
		if next < 0 or next >= CELLS or next in walls or absi(next % WIDTH - cell % WIDTH) > 1:
			break
		cell = next
	# Passing the package or the destination does not count as a stop.
	return cell + (CELLS if from >= CELLS or cell == pickup else 0)


# Breadth-first search over both empty and loaded states.
func path_to_goal() -> String:
	var queue := [state]
	var paths := {state: ""}
	var head := 0
	while head < queue.size():
		var at: int = queue[head]
		head += 1
		if at == CELLS + depot:
			return paths[at]
		for direction in DIRS.size():
			var next := stop(at, direction)
			if not paths.has(next):
				paths[next] = paths[at] + str(direction)
				queue.append(next)
	return ""


func _advance(direction: int) -> bool:
	var next := stop(state, direction)
	if solved() or next == state:
		return false
	history.append(state)
	steps += str(direction)
	state = next
	return true


# Return -1 for a blocked move, otherwise the amount to credit.
func drive(direction: int) -> int:
	if not _advance(direction):
		return -1
	if not solved():
		return 0
	var gain: int = PAY[tier] if best == 0 else 0
	if history.size() == par and best != par:
		gain += BONUS
	if best == 0 or history.size() < best:
		best = history.size()
	return gain


func undo() -> bool:
	if solved() or history.is_empty():
		return false
	state = history.pop_back()
	steps = steps.left(-1)
	return true


func reset() -> void:
	history.clear()
	steps = ""
	state = start


func snapshot() -> Dictionary:
	return {"best": best, "steps": steps}


func restore(data: Variant) -> bool:
	if not data is Dictionary or not data.get("steps") is String:
		return false
	var record = data.get("best")
	if typeof(record) not in [TYPE_INT, TYPE_FLOAT] or record < 0 or record > 1000000000 or record != int(record):
		return false
	if record != 0 and record < par:
		return false
	reset()
	for digit in data.steps:
		if digit not in "0123" or not _advance(int(digit)):
			return false
	if solved() and (record == 0 or record > history.size()):
		return false
	best = int(record)
	return true
