extends SceneTree

const Shift := preload("res://game/shift.gd")
const Main := preload("res://game/main.tscn")
const S := Shift.Item.SHOES
const C := Shift.Item.CUP
const B := Shift.Item.BOOK
const EMPTY := Shift.EMPTY
const IN := Shift.INTAKE
const HOLD := Shift.RESERVE

var failures := 0
var checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var cases := [
		movement, invalid_drop, reserve_capacity, topology, exact_group,
		consistent_dispatch, restart, full_shift, input_events,
	]
	for test in cases:
		var before := failures
		var ok = test.call()
		if ok != true:
			check(false, "Test did not finish")
		print("PASS " if failures == before else "FAIL ", test.get_method())
	print("%d tests, %d checks, %d failures" % [cases.size(), checks, failures])
	quit(1 if failures else 0)


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", message)


func movement() -> bool:
	var g := Shift.new()
	check(g.move(IN, 0), "place from intake")
	check(g.item_at(0) == S and g.item_at(IN) == B, "advance queue once")
	check(g.move(0, 19), "move across board")
	check(g.item_at(19) == S and g.item_at(0) == EMPTY, "move, do not copy")
	check(g.item_at(IN) == B, "board move preserves queue")
	return true


func invalid_drop() -> bool:
	var g := Shift.new()
	var old := g.board.duplicate()
	for pair in [[IN, 6], [IN, -1], [6, 7], [6, IN], [6, 6], [6, 22], [2, 1], [-1, 0], [HOLD, 0]]:
		check(not g.move(pair[0], pair[1]), "invalid move %s" % [pair])
		check(g.board == old and g.cursor == 0 and g.reserve == EMPTY, "drop is atomic")
	check(not g.send() and g.completed == 0, "cannot send partial order")
	return true


func reserve_capacity() -> bool:
	var g := Shift.new()
	check(g.move(IN, HOLD), "receive into reserve")
	check(g.selected.is_empty() and not g.send(), "reserve does not count")
	check(not g.move(IN, HOLD) and g.cursor == 1, "full reserve rejects intake")
	check(not g.move(7, HOLD) and g.item_at(7) == C, "full reserve rejects board")
	check(not g.move(HOLD, 6) and g.reserve == S, "failed drop retains reserve")
	check(g.move(HOLD, 5) and g.reserve == EMPTY and g.item_at(5) == S, "take back")
	check(g.move(5, HOLD) and g.item_at(5) == EMPTY, "reuse reserve")
	return true


func cells(items: Dictionary) -> Array[int]:
	var data: Array[int] = []
	data.resize(Shift.SIZE)
	data.fill(EMPTY)
	for slot in items:
		data[slot] = items[slot]
	return data


func topology() -> bool:
	for pair in [[0, 6], [4, 5], [2, 10], [14, 15]]:
		var data := cells({pair[0]: S, pair[1]: C})
		check(Shift.find_group(data, [1, 1, 0]).is_empty(), "diagonal, wrap or gap")
	for pair in [[0, 1], [7, 12], [14, 19], [18, 19]]:
		var data := cells({pair[0]: S, pair[1]: C})
		check(Shift.find_group(data, [1, 1, 0]).size() == 2, "orthogonal pair")
	var cross := cells({7: C, 2: B, 6: S, 8: B, 12: S})
	check(Shift.find_group(cross, [2, 1, 2]).size() == 5, "branched cluster")
	return true


func exact_group() -> bool:
	var data := cells({0: B, 1: S, 2: S, 3: S, 4: C, 8: B})
	var group := Shift.find_group(data, [2, 1, 0])
	group.sort()
	check(group == [2, 3, 4], "skip extra same and different items")
	check(Shift.find_group(cells({0: S, 1: B, 2: S, 3: C}), [2, 1, 0]).is_empty(),
			"extra box cannot bridge disconnected items")
	check(Shift.find_group(data, [1, 2, 0]).is_empty(), "do not substitute other goods")
	return true


func consistent_dispatch() -> bool:
	var g := Shift.new()
	check(g.move(IN, 5) and g.move(15, 1), "two alternative cups")
	var highlighted := g.selected.duplicate()
	check(highlighted.size() == 3 and 5 in highlighted and 6 in highlighted, "valid selection")
	check(highlighted == Shift.find_group(g.board, g.order()), "deterministic selection")
	var old := g.board.duplicate()
	check(g.send(), "send ready order")
	for i in Shift.SIZE:
		check(g.item_at(i) == (EMPTY if i in highlighted else old[i]), "only highlighted removed")
	check(g.completed == 1 and g.order() == [0, 1, 2], "next order")
	return true


func restart() -> bool:
	var g := Shift.new()
	check(g.move(IN, 5) and g.send() and g.move(IN, HOLD), "change state before reset")
	g.reset()
	var fresh := Shift.new()
	check(g.board == fresh.board and g.reserve == EMPTY and g.cursor == 0, "reset inventory")
	check(g.completed == 0 and g.selected.is_empty() and g.order() == fresh.order(), "reset progress")
	return true


func full_shift() -> bool:
	var g := Shift.new()
	var plan := [
		[[IN, 5]],
		[[IN, HOLD], [15, 12], [HOLD, 14]],
		[[IN, 0], [IN, 1], [IN, 2], [IN, 3]],
		[[IN, 5], [IN, 6], [IN, 7], [IN, 8]],
		[[IN, 10], [IN, 11], [IN, 12], [IN, 13], [IN, 14]],
	]
	for index in plan.size():
		for pair in plan[index]:
			check(g.move(pair[0], pair[1]), "legal turn for order %d" % (index + 1))
		check(g.send() and g.completed == index + 1, "deliver order %d" % (index + 1))
	check(g.finished() and g.order().is_empty(), "shift ends after five")
	check(g.board.count(EMPTY) == Shift.SIZE and g.item_at(IN) == EMPTY and g.reserve == EMPTY,
			"all inventory accounted for")
	check(not g.send() and not g.move(IN, 0), "no actions after finish")
	g.reset()
	check(not g.finished() and g.move(IN, 5) and g.send(), "play again")
	return true


func touch(view: Control, pos: Vector2, down: bool, id := 0, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.pressed = down
	event.canceled = canceled
	event.position = view.origin() + pos
	view._input(event)


func input_events() -> bool:
	var view := Main.instantiate()
	root.add_child(view)
	view.set_anchors_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(720, 1550)
	var start: Vector2 = view.center(IN)
	var end: Vector2 = view.center(5)
	touch(view, start, true)
	touch(view, end, false, 1)
	check(view.source == IN, "second finger ignored")
	touch(view, end, false, 0, true)
	check(view.shift.cursor == 0 and view.source == -1, "touch cancellation")
	touch(view, start, true)
	touch(view, Vector2.ZERO, false)
	check(view.shift.cursor == 0, "drop outside")
	for down in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = down
		mouse.position = view.origin() + (start if down else end)
		view._input(mouse)
	check(view.shift.selected.size() == 3, "mouse drag enables action")
	for down in [true, false]:
		touch(view, view.ACTION.get_center(), down)
	check(view.shift.completed == 1, "touch dispatch")
	touch(view, start, true)
	touch(view, view.center(HOLD), false)
	check(view.shift.reserve == B, "touch drag to reserve")
	view.free()
	return true
