extends SceneTree

const Shift := preload("res://game/shift.gd")
const Main := preload("res://game/main.tscn")
const Campaign := preload("res://game/campaign.gd")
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
		wave_pressure, risk_controls, whole_floor, growing_floor, growing_hints, first_impression, movement, invalid_drop, reserve_capacity, topology, exact_group,
		consistent_dispatch, restart, full_shift, input_events,
		campaign_playthrough, saved_game, recovery, shift_menu,
		dock_rules, hint_playthrough, undo_and_records, old_save, rewarded_ads, help_and_controls,
		daily_tasks, shop, migration, scanner_rules, marked_cells, hub_controls,
		puzzle_table, puzzle_rewards, puzzle_saves, puzzle_controls,
		depot_rewards, depot_controls, depot_migration, cargo_types,
		new_mechanics, new_pages, training, audio_controls, warehouse_upgrade,
		delivery_maps, weekly_rewards, route_saves, route_controls, move_records,
		express_rules, express_saves, express_controls, scotch_trails, scotch_album, cat_and_drag, home_shop, mischief_test, journal_test, celebration_test, mixer_test, balance_model, accessibility_test, packing_test, extra_events,
	]
	for test in cases:
		var before := failures
		var ok = test.call()
		if ok != true:
			check(false, "Test did not finish")
		print("PASS " if failures == before else "FAIL ", test.get_method())
	# The audio thread disposes stopped playbacks on subsequent mix cycles.
	# Let the main loop process those notifications after the last UI scene is freed.
	await create_timer(1.0).timeout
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
	check(g.chain() == 5 and g.best_chain == 5, "five express orders on the opening route")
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
	view.save_path = ""
	root.add_child(view)
	view.set_anchors_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(720, 1550)
	var start: Vector2 = view.center(IN)
	var end: Vector2 = view.center(5)
	check(view.slot_at(Vector2(28, 380)) == 0 and view.slot_at(Vector2(692, 913)) == 19, "snap rim to corner")
	check(view.slot_at(Vector2(21, 390)) == -1, "reject outside rim")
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


# Receive as early as the rules allow, then arrange each order in a
# connected area. The reserve is used for swaps when the floor is full.
const AREAS := [
	[0, 1, 2, 3, 4], [0, 1, 2, 3, 4], [0, 1, 2, 3, 4],
	[0, 1, 2, 5, 10], [0, 5, 6, 7, 10, 12], [0, 5, 10, 11, 12, 7, 8],
]


func arrange(g: Shift, follow := false) -> bool:
	if g.route_cost > 0:
		for i in 200:
			if not g.selected.is_empty():
				if follow and not g.trail().is_empty() and not g.trail_ready():
					var paw: int = g.trail()[0]
					if not g.pallet_at(paw).is_empty():
						g.move(paw,paw)
					return g.move(paw,HOLD) and g.move(HOLD,paw)
				return true
			var step := g.suggest()
			if step.is_empty() or not g.move(step[0],step[1]):
				return false
		return false
	while not g.intake_full() and g.item_at(IN) != EMPTY:
		var before := g.cursor
		for slot in g.board.size():
			if g.move(IN, slot):
				break
		if before == g.cursor:
			return false
	while not g.pallets.is_empty():
		var cell: int = g.pallets[0][0]
		if not g.move(cell, cell):
			return false
	if g.intake_full() and g.item_at(IN) != EMPTY:
		check(not g.move(IN, HOLD), "do not consume the last space for swaps")
	while g.needs_scan():
		var pad := g.scanner()
		if g.item_at(pad) == EMPTY:
			for slot in g.board.size():
				if g.move(slot, pad):
					break
		elif not g.move(pad, HOLD) or not g.move(HOLD, pad):
			return false
	var used := []
	for kind in g.order().size():
		for n in g.order()[kind]:
			var target: int = (AREAS[g.level] if g.level < 6 and g.plan_rank == 0 else g.route())[used.size()]
			if follow and g.level == 0 and g.completed >= 2:
				target = g.trail()[used.size()]
			if g.item_at(target) != kind:
				var src := -1
				for slot in g.board.size():
					if slot not in used and g.item_at(slot) == kind:
						src = slot
						break
				if src == -1:
					return false
				if g.item_at(target) != EMPTY and not g.move(target, HOLD):
					return false
				if not g.move(src, target):
					return false
				if g.reserve != EMPTY and not g.move(HOLD, src):
					return false
			used.append(target)
	if follow and g.stencil() and not g.trail().is_empty() and not g.trail_ready():
		var paw: int = g.trail()[0]
		return g.move(paw,HOLD) and g.move(HOLD,paw)
	return true


func campaign_playthrough() -> bool:
	var game := Campaign.new()
	check(Campaign.COUNT == 100 and not game.select(-1), "one hundred shifts")
	var last_total := 0
	for index in Campaign.COUNT:
		check(game.select(index) and not game.select(index + 1), "sequential access")
		var g := game.active
		var total: int = g.layout.start.size() + g.layout.queue.size()
		check((total > last_total if index < 34 else total >= 112 and total <= 132) and g.layout.blocked.size() <= 5, "difficulty increases")
		last_total = total
		for blocked in g.layout.blocked:
			check(not g.move(IN, blocked) and g.cursor == 0, "barrier rejects intake")
		for i in 5:
			if not arrange(g):
				printerr("Cannot arrange shift %d order %d" % [index + 1, i + 1])
				return false
			var counts := g.order().duplicate()
			counts.fill(0)
			for slot in g.selected:
				counts[g.item_at(slot)] += 1
			check(counts == g.order(), "highlight exact demand")
			if not game.send() or g.completed != i + 1:
				return false
			var copy := Campaign.new()
			check(copy.restore(JSON.parse_string(JSON.stringify(game.snapshot()))),
					"save accepted after each order")
			check(copy.snapshot() == game.snapshot(), "restore exact inventory and unlocks")
		check(g.finished() and game.cleared == index + 1, "completed shift")
		check(g.item_at(IN) == EMPTY and g.reserve == EMPTY and g.board.count(EMPTY) == g.board.size(),
				"no leftovers")
	check(game.select(0), "replay")
	game.active.reset()
	check(game.cleared == 100 and game.select(33) and game.active.finished(), "keep unlocks")
	return true


func test_path() -> String:
	return "user://test-progress-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]


func cleanup(path: String) -> void:
	for ext in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + ext):
			DirAccess.remove_absolute(path + ext)


func saved_game() -> bool:
	var path := test_path()
	var game := Campaign.new()
	check(not game.load_progress(path) and game.current == 0, "clean install")
	for i in 5:
		if not arrange(game.active) or not game.send():
			return false
	check(game.select(1) and arrange(game.active) and game.send(), "start shift two")
	check(game.active.move(game.active.board.find(B), HOLD), "hold stock before saving")
	check(game.save_progress(path), "save file")
	var saved := game.snapshot()
	check(game.select(0), "revisit finished shift")
	game.active.reset()
	check(game.save_progress(path), "save replay")
	var other := Campaign.new()
	check(other.load_progress(path) and other.snapshot() == game.snapshot(), "read disk")
	check(other.select(1) and other.active.reserve != EMPTY and other.active.completed == 1,
			"progress per shift")
	check(other.snapshot().shifts[1] == saved.shifts[1], "replay did not overwrite next shift")
	cleanup(path)
	return true


func recovery() -> bool:
	var path := test_path()
	var game := Campaign.new()
	check(game.active.move(IN, 5) and game.save_progress(path), "save highlighted order")
	check(game.send() and game.save_progress(path), "rotate backup")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{")
	file.close()
	var copy := Campaign.new()
	check(copy.load_progress(path) and copy.active.selected.size() == 3, "recover backup")
	check(copy.send() and copy.snapshot() == game.snapshot(), "restored selection can ship")
	var invalid := game.snapshot()
	invalid.shifts[0].board[0] = B
	check(not copy.restore(invalid), "reject invented goods")
	invalid = game.snapshot()
	invalid.shifts[0].cursor = 0.5
	check(not copy.restore(invalid), "reject fractional cursor")
	invalid = game.snapshot()
	invalid.current = 1
	check(not copy.restore(invalid), "reject locked shift")
	check(not copy.restore(null) and not copy.restore({"version": 999}), "invalid format")
	check(copy.snapshot() == game.snapshot(), "bad data does not mutate live game")
	cleanup(path)
	return true


func tap(view: Control, rect: Rect2) -> void:
	touch(view, rect.get_center(), true)
	touch(view, rect.get_center(), false)


func shift_menu() -> bool:
	var view := Main.instantiate()
	var path := test_path()
	view.save_path = path
	root.add_child(view)
	tap(view, view.WALLET)
	tap(view, view.MENU)
	tap(view, view.row_rect(1))
	check(view.choosing and view.shift.level == 0, "locked row")
	tap(view, view.BACK)
	for i in 5:
		if not arrange(view.shift):
			return false
		tap(view, view.ACTION)
	check(view.shift.finished(), "result screen")
	var balance: int = view.campaign.economy.coins
	tap(view, view.VISIT)
	check(view.choosing and view.tab == view.Tab.DEPOT and view.section == view.Section.STYLE, "first decor shortcut")
	tap(view, view.BACK)
	tap(view, view.DAILY_LINK)
	check(view.tab == view.Tab.PUZZLE, "daily puzzle shortcut")
	tap(view, view.BACK)
	tap(view, view.CUP_LINK)
	check(view.tab == view.Tab.DAILY and view.weekly and view.course == -1, "weekly shortcut")
	tap(view, view.BACK)
	check(view.shift.finished() and view.campaign.economy.coins == balance, "return to results safely")
	tap(view, view.NEXT)
	check(view.shift.level == 1 and not view.shift.finished(), "continue")
	touch(view, view.center(IN), true)
	touch(view, view.center(HOLD), false)
	var saved: Dictionary = view.campaign.snapshot()
	view.free()
	view = Main.instantiate()
	view.save_path = path
	root.add_child(view)
	check(view.campaign.snapshot() == saved and view.shift.reserve != EMPTY, "resume on startup")
	tap(view, view.MENU)
	tap(view, view.row_rect(0))
	tap(view, view.AGAIN)
	check(view.shift.completed == 0 and view.campaign.cleared == 1, "replay via menu")
	view.free()
	cleanup(path)
	return true


func dock_rules() -> bool:
	var g := Shift.new(2)
	g.board = cells({1: S, 2: S, 3: S, 4: B})
	check(Shift.find_group(g.board, g.order()).size() == 4, "ordinary order would match")
	check(g.move(4, 9) and not g.send(), "cannot bypass loading dock")
	check(g.move(9, 0) and g.send() and g.dock() == 1, "dock moves on dispatch")
	g = Shift.new(4)
	g.board = cells({0: B, 5: S, 6: S, 7: S, 10: C})
	check(g.move(10, HOLD) and g.move(HOLD, 10) and not g.send(), "wrong item at marked dock")
	check(g.move(0, HOLD) and g.move(5, 0) and g.move(HOLD, 5) and g.send(), "dock item matches")
	return true


func hint_playthrough() -> bool:
	for i in Campaign.COUNT:
		var g := Shift.new(i)
		for j in 5:
			for n in 80:
				if not g.selected.is_empty():
					break
				var next := g.suggest()
				if next.size() != 2 or not g.move(next[0], next[1]):
					printerr("Invalid hint ", next, " shift=", i + 1, " order=", j + 1)
					return false
			check(g.suggest().is_empty() and g.send(), "follow hints to delivery")
		check(g.finished(), "hints complete shift %d" % (i + 1))
		check(g.chain() == 5, "all express goals reachable in shift %d" % (i + 1))
		check(g.stars() == 3, "legal route within star target for shift %d" % (i + 1))
	return true


func undo_and_records() -> bool:
	var game := Campaign.new()
	var g := game.active
	var original := game.snapshot()
	check(g.move(IN, HOLD) and g.undo() and game.snapshot() == original, "undo intake")
	check(g.move(6, HOLD) and g.undo() and game.snapshot() == original, "undo board to reserve")
	check(g.move(IN, 5) and game.send() and not g.undo(), "no undo after shipping")
	for j in 4:
		if not arrange(g) or not game.send():
			return false
	var record := game.best[0]
	check(record >= 2 and game.preview_count() == 1, "achievement and preview")
	g.reset()
	g.hints = 1
	for j in 5:
		if not arrange(g) or not game.send():
			return false
	check(game.best[0] == record, "keep personal best")
	check(game.select(1), "select second")
	for j in 5:
		if not arrange(game.active) or not game.send():
			return false
	check(game.active.undo_limit == 2, "undo upgraded")
	return true


func old_save() -> bool:
	var game := Campaign.new()
	check(game.active.move(IN, 5) and game.send() and game.active.move(IN, HOLD), "prepare v1")
	var old := game.snapshot()
	old.version = 1
	old.erase("best")
	old.erase("gold_theme")
	old.shifts[0].erase("moves")
	old.shifts[0].erase("hints")
	var copy := Campaign.new()
	check(copy.restore(JSON.parse_string(JSON.stringify(old))), "migrate from 0.2.0")
	check(copy.active.completed == 1 and copy.active.reserve == B and copy.active.cursor == 2,
			"progress after migration")
	check(copy.snapshot().version == Campaign.VERSION, "write new save format")
	return true


class MockAds extends RefCounted:
	signal rewarded(id: int)
	signal closed(id: int)
	signal availability_changed
	var request_id := 0

	func is_ready() -> bool:
		return true

	func show_rewarded(id: int) -> void:
		request_id = id
		availability_changed.emit()


func rewarded_ads() -> bool:
	var ads := preload("res://game/reward_ads.gd").new()
	var mock := MockAds.new()
	var rewards := []
	ads.earned.connect(func(): rewards.append(1))
	check(not ads.request() and ads.attach(mock), "offline until plugin attached")
	check(ads.request() and not ads.request(), "only one pending request")
	mock.closed.emit(mock.request_id)
	check(rewards.is_empty() and ads.request(), "close without reward")
	mock.rewarded.emit(mock.request_id - 1)
	check(rewards.is_empty(), "ignore stale callback")
	mock.rewarded.emit(mock.request_id)
	mock.rewarded.emit(mock.request_id)
	check(rewards.size() == 1, "only one reward")
	return true

func help_and_controls() -> bool:
	var view := Main.instantiate()
	view.save_path = ""
	root.add_child(view)
	tap(view, view.GUIDE)
	touch(view, view.center(IN), true)
	touch(view, view.center(5), false)
	check(view.helping and view.shift.cursor == 0, "guide blocks moves")
	tap(view, view.BACK)
	tap(view, view.HINT)
	check(view.advice.size() == 2 and view.advice[0] == IN, "hint shows an intake move")
	for down in [true, false]:
		touch(view, view.center(view.advice[0 if down else 1]), down)
	check(not view.shift.selected.is_empty() and view.advice.is_empty(), "first hint enables shipment")
	tap(view, view.UNDO)
	check(view.shift.cursor == 0 and view.shift.hints == 1, "undo keeps hint count")
	view.free()
	return true


func daily_tasks() -> bool:
	var w := Campaign.Economy.new()
	check(w.refresh(20000) and not w.refresh(20000), "same day does not reset")
	check(w.claim(0) == 0 and not w.ready(-1), "no premature or invalid claim")
	for i in 5:
		w.deliver([2, 2, 2], i == 4, i == 4)
	check(w.coins == 45, "first win bonus")
	for i in 3:
		check(w.ready(i) and w.claim(i) > 0 and w.claim(i) == 0, "claim once")
	check(w.coins == 125 and not w.refresh(19999), "clock rollback cannot reset rewards")
	check(w.refresh(20001) and w.claimed.count(false) == 3 and w.progress == [0, 0, 0], "midnight")
	check(w.coins == 125 and w.goal(2) == 18, "balance survives new day")
	for i in 3:
		w.deliver([2, 2, 2], false, false)
	check(w.ready(2), "alternative daily box goal")
	var copy := Campaign.Economy.new()
	check(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) and copy.ready(2), "persist progress")
	var expected := w.coins
	for i in 3:
		if w.ready(i):
			expected += w.PAY[i]
	check(w.refresh(20005) and w.coins == expected, "missed day auto-credits outstanding rewards")
	check(not w.refresh(20005) and w.coins == expected, "no repeat payout")
	return true


func shop() -> bool:
	var game := Campaign.new()
	check(not game.buy(0) and not game.buy(4) and not game.buy(-1), "unaffordable or unknown")
	game.economy.coins = 420
	var goal := game.active.target_moves()
	for i in 4:
		check(game.buy(i) and not game.buy(i), "only one purchase per upgrade")
	check(game.economy.coins == 0, "exact total")
	var copy := Campaign.new()
	check(copy.restore(JSON.parse_string(JSON.stringify(game.snapshot()))), "restore shop")
	check(copy.active.undo_limit == 3 and copy.preview_count() == 1, "history and forecast")
	check(copy.active.free_hint == 1 and copy.active.target_moves() == goal + 6, "mentor and routing")
	var bad := game.snapshot()
	bad.economy.coins = -1
	check(not copy.restore(bad) and copy.snapshot() == game.snapshot(), "invalid balance rejected")
	bad = game.snapshot()
	bad.economy.claimed[0] = true
	check(not copy.restore(bad), "invalid claim rejected")
	return true


func legacy_boards(data: Dictionary) -> void:
	for i in data.shifts.size():
		var state: Dictionary = data.shifts[i]
		state.erase("plan_rank")
		state.board.resize(Shift.SIZE)
		if state.completed == 5:
			state.cursor = Shift.LEVELS[i].queue.size()
		elif state.completed == 0:
			state.cursor = 0
			state.moves = 0
			state.last_slot = EMPTY
			state.board = Shift.new(i).board


func migration() -> bool:
	var game := Campaign.new()
	for i in 6:
		if not game.select(i):
			return false
		for j in 5:
			if not arrange(game.active) or not game.send():
				return false
	var old := game.snapshot()
	old.version = 2
	legacy_boards(old)
	old.best.resize(6)
	old.shifts.resize(6)
	old.erase("economy")
	for state in old.shifts:
		state.erase("scanned")
	var copy := Campaign.new()
	check(copy.restore(JSON.parse_string(JSON.stringify(old))), "0.3.0 six-shift save")
	check(copy.cleared == 6 and copy.active.finished() and copy.best.slice(0, 6) == old.best, "keep stars")
	check(copy.economy.coins == 270 and copy.select(6) and not copy.select(7), "unlock seventh")
	check(copy.restore(copy.snapshot()) and copy.economy.coins == 270, "no double migration bonus")
	return true


func scanner_rules() -> bool:
	var g := Shift.new(10)
	check(g.needs_scan(), "new order needs scanning")
	var pad := g.scanner()
	if g.item_at(pad) != EMPTY:
		check(g.move(pad, HOLD), "clear scanner")
	check(g.move(IN, pad) and not g.needs_scan(), "activate scanner")
	check(g.undo() and g.needs_scan(), "undo scan")
	check(g.move(IN, pad), "scan again")
	var clone := Shift.new(10)
	var data := {"scanned": g.scanned, "completed": 0, "board": g.board,
			"reserve": g.reserve, "moves": g.moves, "cursor": g.cursor}
	check(Campaign._read_shift(clone, data) and clone.scanned, "saved scan")
	for i in 50:
		if clone.send():
			break
		var next := clone.suggest()
		if next.size() != 2 or not clone.move(next[0], next[1]):
			return false
	check(clone.completed == 1 and clone.needs_scan(), "scan again for next order")
	return true


func marked_cells() -> bool:
	var g := Shift.new(6)
	var data := cells({6: S, 7: S, 8: C, 11: C, 12: B, 17: B})
	check(g._matching(data).is_empty(), "both docks must participate")
	data[17] = EMPTY
	data[13] = B
	check(g._matching(data).size() == 6, "linked docks")
	g = Shift.new(8)
	if not arrange(g):
		return false
	data = g.board.duplicate()
	data[1] = EMPTY
	check(g._matching(data).is_empty(), "no gaps in outline")
	g = Shift.new(12)
	if not arrange(g):
		return false
	data = g.board.duplicate()
	var a: int = g.footprint()[1]
	var b: int = g.footprint().back()
	var value := data[a]
	data[a] = data[b]
	data[b] = value
	check(g._matching(data).is_empty(), "correct stock, wrong addresses")
	return true


func hub_controls() -> bool:
	var v := Main.instantiate()
	v.save_path = ""
	root.add_child(v)
	tap(v, v.MENU)
	tap(v, v.MORE)
	check(v.page == 1 and v.choosing, "page two")
	tap(v, v.row_rect(8))
	check(v.choosing and v.shift.level == 0, "locked ninth shift")
	tap(v, v.tab_rect(1))
	var w = v.campaign.economy
	w.progress[0] = w.goal(0)
	tap(v, v.task_rect(0))
	tap(v, v.task_rect(0))
	check(w.coins == 15 and w.claimed[0], "daily UI claim once")
	tap(v, v.WALLET)
	w.coins = 45
	for down in [true, false]:
		touch(v, Vector2(565, 397), down)
	check(w.coins == 0 and w.owned[0], "shop UI purchase")
	tap(v, v.BACK)
	check(not v.choosing, "return to play")
	v.free()
	return true


func puzzle_table() -> bool:
	var p := Campaign.Economy.new().puzzle
	p.begin(20000)
	check(p.distances.size() == 1680, "all permutations of three goods, three of each")
	check(not p.can_swap(0, 4) and not p.can_swap(2, 3) and not p.can_swap(-1, 0), "invalid neighbors")
	for board in p.distances:
		p.board = board
		var distance: int = p.distances[board]
		if distance == 0:
			check(p.solved() and p.suggest().is_empty(), "unique goal")
			continue
		var pair := p.suggest()
		if pair.size() != 2 or not p.can_swap(pair[0], pair[1]):
			return false
		check(p.distances[p.exchanged(board, pair[0], pair[1])] == distance - 1, "hint reduces distance")
		for edge in p.EDGES:
			if p.distances[p.exchanged(board, edge[0], edge[1])] < distance - 1:
				return false
	var seen := {}
	for day in range(21000, 21365):
		p.begin(day)
		seen[p.board] = true
		if p.target() < 4 or p.target() > 8:
			return false
	check(seen.size() == 365, "distinct puzzles for a full year")
	return true


func solve_daily(w: Campaign.Economy) -> bool:
	for i in 10:
		if w.puzzle.solved():
			return true
		var pair := w.puzzle.suggest()
		if pair.size() != 2 or w.puzzle_move(pair[0], pair[1]) < 0:
			return false
	return false


func puzzle_rewards() -> bool:
	var w := Campaign.Economy.new()
	w.refresh(20000)
	var p := w.puzzle
	var pair := p.suggest()
	check(w.puzzle_move(0, 8) == -1 and p.moves == 0, "invalid swap is free")
	for i in 2:
		check(w.puzzle_move(pair[0], pair[1]) == 0, "two unnecessary moves")
	check(solve_daily(w) and w.coins == 20 and p.best == p.target() + 2, "first win")
	check(w.puzzle_move(0, 1) == -1 and p.streak == 1, "finished board locked")
	p.restart()
	check(solve_daily(w) and p.best == p.target() and w.coins == 30, "improved record bonus")
	p.restart()
	check(solve_daily(w) and p.streak == 1 and w.coins == 30, "no repeat payout")
	check(not w.refresh(19999) and p.solved(), "rollback cannot reopen rewards")
	check(w.refresh(20001) and p.streak == 1 and p.best == 0, "yesterday's streak carried over")
	check(solve_daily(w) and p.streak == 2 and w.coins == 60, "perfect first win")
	check(w.refresh(20003) and p.streak == 2 and w.coins == 60, "missed day keeps solved count and coins")
	return true


func puzzle_saves() -> bool:
	var g := Campaign.new()
	g.economy.coins = 70
	g.buy(0)
	var legacy := g.snapshot()
	legacy.economy.erase("puzzle")
	check(g.restore(JSON.parse_string(JSON.stringify(legacy))) and g.economy.coins == 25
			and g.economy.owned[0], "0.4.0 wallet without puzzle")
	var pair := g.economy.puzzle.suggest()
	g.economy.puzzle_move(pair[0], pair[1])
	var saved := g.snapshot()
	var copy := Campaign.new()
	check(copy.restore(JSON.parse_string(JSON.stringify(saved))) and copy.snapshot() == saved, "resume puzzle")
	check(solve_daily(copy.economy) and copy.economy.coins == 55, "complete after restore")
	check(g.restore(JSON.parse_string(JSON.stringify(copy.snapshot()))), "restore win")
	g.economy.puzzle.restart()
	check(solve_daily(g.economy) and g.economy.coins == 55, "persist paid bonuses")
	for invalid in [{"board": "000000000"}, {"moves": -1}, {"best": 1}, {"streak": -1}]:
		var data := g.snapshot()
		data.economy.puzzle.merge(invalid, true)
		check(not g.restore(data) and g.snapshot() == copy.snapshot(), "bad puzzle rejected atomically")
	return true


func puzzle_controls() -> bool:
	var v := Main.instantiate()
	v.save_path = ""
	root.add_child(v)
	tap(v, v.MENU)
	tap(v, v.tab_rect(v.Tab.PUZZLE))
	tap(v, v.PUZZLE_HINT)
	check(v.pair_hint == v.puzzle.suggest(), "puzzle tab and hint")
	var pair: Array = v.puzzle.suggest()
	var start: Vector2 = v.puzzle_center(pair[0])
	var end: Vector2 = v.puzzle_center(pair[1])
	touch(v, start, true)
	touch(v, end, false, 0, true)
	check(v.puzzle.moves == 0, "cancel drag")
	touch(v, start, true)
	touch(v, end, false)
	check(v.puzzle.moves == 1, "drag exchange")
	tap(v, v.PUZZLE_RESET)
	check(v.puzzle.moves == 0 and v.puzzle.board == v.puzzle.start, "restart today's layout")
	for i in v.puzzle.target():
		pair = v.puzzle.suggest()
		for slot in pair:
			touch(v, v.puzzle_center(slot), true)
			touch(v, v.puzzle_center(slot), false)
	check(v.puzzle.solved() and v.campaign.economy.coins == 30, "tap solution")
	check(v.campaign.medal_ready(3), "solving puzzle earns permanent achievement")
	tap(v, v.BACK)
	check(not v.choosing and v.shift.moves == 0 and v.shift.hints == 0, "independent of campaign")
	v.free()
	return true


func depot_rewards() -> bool:
	var game := Campaign.new()
	var home := game.depot
	var wallet := game.economy
	check(not home.decorate(0, wallet) and not home.decorate(-1, wallet), "reject unavailable decorations")
	check(game.claim_medal(0) == 0 and not game.medal_ready(10), "no unearned medal")
	for i in 5:
		if not arrange(game.active) or not game.send():
			return false
	check(game.rank() == 1 and wallet.coins == 45, "first level bonus starts next order")
	check(game.claim_medal(0) == 15 and game.claim_medal(0) == 0, "claim achievement once")
	check(game.claim_medal(1) == 20 and game.claim_medal(2) == 30, "clear and three stars")
	check(game.select(1) and arrange(game.active) and game.send() and game.last_gain == 6, "bonus paid")
	check(home.decorate(0, wallet) and wallet.coins == 91 and game.medal_ready(4), "buy lights")
	check(home.decorate(0, wallet) and not home.enabled[0] and home.decorate(0, wallet)
			and wallet.coins == 91, "free unmount and remount")
	var restored := Campaign.new()
	check(restored.restore(JSON.parse_string(JSON.stringify(game.snapshot())))
			and restored.snapshot() == game.snapshot() and restored.claim_medal(0) == 0, "persist decor and medals")
	var bad := game.snapshot()
	bad.depot.enabled[1] = true
	check(not restored.restore(bad) and restored.snapshot() == game.snapshot(), "reject unowned decor")
	bad = game.snapshot()
	bad.depot.claimed[1] = 1
	check(not restored.restore(bad), "reject malformed achievement")
	for i in 25:
		var expected := int(i >= 1) + int(i >= 4) + int(i >= 10) + int(i >= 18)
		check(Campaign.Depot.rank_for(i) == expected, "rank threshold")
	return true


func depot_controls() -> bool:
	var v := Main.instantiate()
	v.save_path = ""
	root.add_child(v)
	tap(v, v.MENU)
	tap(v, v.LAST)
	tap(v, v.row_rect(16))
	check(v.page == 2 and v.choosing and v.campaign.current == 0, "locked last page")
	tap(v, v.tab_rect(v.Tab.DEPOT))
	tap(v, v.section_rect(v.Section.STYLE))
	v.campaign.economy.coins = 275
	for i in 4:
		var at: Vector2 = v.decor_rect(i).get_center() + Vector2(192, 0)
		for down in [true, false]:
			touch(v, at, down)
	check(v.campaign.depot.enabled.count(true) == 4 and v.campaign.economy.coins == 0, "buy each decor")
	tap(v, v.section_rect(v.Section.MEDALS))
	tap(v, v.medal_rect(4))
	tap(v, v.medal_rect(4))
	check(v.campaign.economy.coins == 15 and v.campaign.depot.claimed[4], "claim designer")
	tap(v, v.medal_page_rect(1))
	tap(v, v.medal_rect(9))
	check(v.medal_page == 1 and v.campaign.economy.coins == 15, "other medals still locked")
	v.free()
	return true


func depot_migration() -> bool:
	var old := Campaign.new()
	for i in 16:
		if not old.select(i):
			return false
		for j in 5:
			if not arrange(old.active) or not old.send():
				return false
	if not solve_daily(old.economy) or not old.buy(0):
		return false
	var data := old.snapshot()
	data.version = 3
	legacy_boards(data)
	data.erase("depot")
	data.best.resize(16)
	data.shifts.resize(16)
	var next := Campaign.new()
	check(next.restore(JSON.parse_string(JSON.stringify(data))), "migrate completed 0.5 campaign")
	check(next.rank() == 3 and next.select(16) and not next.select(17), "start new chapter")
	check(next.economy.snapshot() == old.economy.snapshot() and next.medal_ready(3), "puzzle, balance, upgrades")
	check(next.claim_medal(5) == 30 and next.claim_medal(7) == 0, "past accomplishments only")
	check(next.restore(next.snapshot()) and next.claim_medal(5) == 0, "migration idempotent")
	return true


func cargo_types() -> bool:
	for i in range(16, 24):
		var g := Shift.new(i)
		var count := 4 + int(i >= 18) + int(i >= 20)
		for n in 5:
			if g.order().size() != count or g.order().min() < 1:
				return false
			if not arrange(g):
				return false
			var route := g.footprint()
			check(Shift.find_group(g.board, g.order()).size() == route.size(), "connected six-type order")
			var item: int = g.selected.back()
			if not g.move(item, HOLD) or g.send():
				return false
			var state := {"board": g.board, "completed": g.completed, "reserve": g.reserve,
					"cursor": g.cursor, "scanned": g.scanned}
			var copy := Shift.new(i)
			check(Campaign._read_shift(copy, state) and copy.move(HOLD, item) and copy.send(), "restore held stock")
			check(g.undo() and g.send(), "undo and deliver new stock")
	var wallet := Campaign.Economy.new()
	wallet.refresh(20001)
	wallet.deliver([1, 1, 1, 2, 2, 3], false, false)
	check(wallet.progress[2] == 10, "new products count toward daily boxes")
	return true


func new_mechanics() -> bool:
	var g := Shift.new(24)
	var a: int = g.layout.scanner
	var b: int = g.layout.seal
	for pad in [a, b]:
		if g.item_at(pad) != EMPTY:
			if not g.move(pad, g._free_except(pad)):
				return false
	check(g.move(IN, b) and not g.scanned and g.needs_scan(), "second stamp alone is insufficient")
	check(g.move(b, a) and g.scanned and g.scanner() == b, "stamp one")
	check(g.move(a, b) and g.sealed and not g.needs_scan(), "stamp two")
	check(g.undo() and not g.sealed and g.needs_scan(), "undo stamp")
	check(arrange(g) and g.send() and not g.scanned and not g.sealed, "stamps reset every order")
	g = Shift.new(26)
	var original := g.route()
	check(arrange(g) and g.send(), "mirror order")
	for i in original.size():
		var j: int = original[i]
		check(g.route()[i] == j + 4 - 2 * (j % 5), "horizontal reflection")
	check(arrange(g) and g.send() and g.route() == original, "mirror returns")
	g = Shift.new(28)
	var ring: Array = g.layout.rotor
	var cell: int = ring[0]
	if g.item_at(cell) != EMPTY and not g.move(cell, HOLD):
		return false
	var old := g.board.duplicate()
	var incoming := g.item_at(IN)
	check(g.move(IN, cell) and g.item_at(ring[1]) == incoming, "new box rotates")
	for i in range(1, 4):
		check(g.item_at(ring[(i+1)%4]) == old[ring[i]], "existing box rotates")
	check(g.undo() and g.board == old and g.item_at(IN) == incoming, "undo whole rotation")
	return true


func new_pages() -> bool:
	var v := Main.instantiate()
	v.save_path = ""
	root.add_child(v)
	tap(v, v.MENU)
	tap(v, v.page_rect(4))
	check(v.page == 4 and v.page_count() == 13, "fifth page")
	v.campaign.cleared = Campaign.COUNT
	v.page = 12
	tap(v, v.row_rect(100))
	check(v.choosing, "unused tile ignored")
	tap(v, v.row_rect(99))
	check(not v.choosing and v.shift.level == 99, "select final shift")
	v.free()
	return true


func training() -> bool:
	var path := test_path()
	var v := Main.instantiate()
	v.save_path = path
	root.add_child(v)
	check(v._first_order() and v.practice == null, "new player starts in the campaign")
	touch(v, v.center(IN), true)
	touch(v, v.center(5), false)
	check(v.shift.selected.size() == 3 and v.shift.hints == 0, "one drag prepares first dispatch")
	v.free()
	v = Main.instantiate()
	v.save_path = path
	root.add_child(v)
	check(v._first_order() and v.shift.moves == 1, "resume guided order before dispatch")
	tap(v, v.ACTION)
	tap(v, v.ACTION)
	check(v.campaign.trained and v.shift.completed == 1, "first order counted exactly once")
	check(v.campaign.economy.coins == 5 and v.available_medal(), "tutorial pays and earns medal")
	v.free()
	v = Main.instantiate()
	v.save_path = path
	root.add_child(v)
	check(not v._first_order() and v.shift.completed == 1, "resume at second order")
	var old: Dictionary = v.campaign.snapshot()
	tap(v, v.GUIDE)
	tap(v, v.TRAIN)
	check(v.practice != null and v.shift.completed == 0, "manual replay")
	for pair in [[IN, 5], [], [15, 12], [IN, 14], []]:
		if pair.is_empty():
			tap(v, v.ACTION)
		else:
			touch(v, v.center(pair[0]), true)
			touch(v, v.center(pair[1]), false)
	check(v.congratulating and v.campaign.snapshot() == old, "replay cannot farm rewards")
	tap(v, v.GUIDE)
	tap(v, v.TRAIN)
	tap(v, v.WALLET)
	check(v.practice == null and v.campaign.snapshot() == old, "skip without touching save")
	v.free()
	cleanup(path)
	return true


func audio_controls() -> bool:
	var v := Main.instantiate()
	v.save_path = ""
	root.add_child(v)
	check(not v.sound.music.playing, "silent before first interaction")
	tap(v, v.GUIDE)
	check(v.sound.music.playing and v.sound.music.stream.loop, "loop starts")
	check(is_equal_approx(v.sound.music.stream.get_length(), 57.6), "full music asset imported")
	for key in v.sound.CUES:
		var clip: AudioStreamWAV = v.sound.clips[key]
		check(clip.get_length() > 0.05 and clip.data.count(0) < clip.data.size(), "nonempty effect " + key)
	tap(v, v.MUSIC)
	check(not v.sound.music.playing and v.sound.enabled, "music off independently")
	tap(v, v.SOUNDS)
	var game := Campaign.new()
	check(game.restore(v.campaign.snapshot()) and not game.sounds and not game.music, "mute saved")
	tap(v, v.MUSIC)
	check(v.sound.music.playing and not v.sound.enabled, "effects off independently")
	v.sound.pause_audio(true)
	check(v.sound.music.stream_paused, "pause in background")
	v.sound.pause_audio(false)
	check(not v.sound.music.stream_paused, "resume on focus")
	v.free()
	return true


func warehouse_upgrade() -> bool:
	var game := Campaign.new()
	for i in 24:
		if not game.select(i):
			return false
		for j in 5:
			if not arrange(game.active) or not game.send():
				return false
	if not game.depot.decorate(1, game.economy) or game.claim_medal(9) != 100:
		return false
	var old := game.snapshot()
	old.version = 4
	legacy_boards(old)
	for key in ["music", "sounds", "trained"]:
		old.erase(key)
	old.shifts.resize(24)
	old.best.resize(24)
	for state in old.shifts:
		state.erase("sealed")
	var copy := Campaign.new()
	check(copy.restore(JSON.parse_string(JSON.stringify(old))) and copy.select(24), "0.6.0 to 0.7.0")
	check(copy.trained and copy.depot.enabled[1] and copy.claim_medal(9) == 0, "preserve rewards and skip training")
	var pad := copy.active.scanner()
	check(pad != EMPTY and pad not in copy.active.layout.blocked, "scanner accessible")
	if copy.active.item_at(pad) == EMPTY:
		var first: int = copy.active.layout.start.keys()[0]
		check(copy.active.move(first,pad) and copy.active.scanned, "scan a single stored box")
	while copy.active.needs_scan():
		var pair := copy.active.suggest()
		if not copy.active.move(pair[0], pair[1]):
			return false
	var saved := copy.snapshot()
	check(copy.restore(saved) and copy.active.sealed and copy.snapshot() == saved, "persist two stamps")
	saved.shifts[24].scanned = false
	check(not copy.restore(saved), "reject second stamp without first")
	return true


const Delivery := preload("res://game/delivery.gd")


func delivery_maps() -> bool:
	var seen := {}
	for week in 64:
		for tier in 3:
			var route := Delivery.new(tier, week)
			var key := str([route.start, route.pickup, route.depot, route.walls])
			check(not seen.has(key), "distinct weekly layout")
			seen[key] = true
			check(route.par >= 4 + 3 * tier and route.par <= 6 + 3 * tier, "increasing difficulty")
			var queue := [route.start]
			var distances := {route.start: 0}
			var k := 0
			while k < queue.size():
				var state: int = queue[k]
				k += 1
				route.state = state
				if route.solved():
					check(distances[state] == route.par, "shortest path to depot")
					continue
				var path := route.path_to_goal()
				if path.is_empty():
					return false
				for d in 4:
					var stop := route.stop(state, d)
					if not distances.has(stop):
						queue.append(stop)
						distances[stop] = distances[state] + 1
			route.reset()
			var directions := route.path_to_goal()
			for digit in directions:
				if route.drive(int(digit)) < 0:
					return false
			check(route.solved() and route.best == route.par, "each board playable")
	check(seen.size() == 192, "all maps checked")
	return true


func weekly_rewards() -> bool:
	var w := Campaign.Economy.new()
	w.refresh(4) # Monday
	check((w.day + 3) % 7 == 0, "Monday boundary")
	var r := w.routes[0]
	check(w.drive(-1, 0) < 0 and w.drive(0, 5) < 0 and r.history.is_empty(), "invalid drive")
	for d in [0, 2, 0, 2]:
		w.drive(0, d)
	for digit in r.path_to_goal():
		w.drive(0, int(digit))
	check(r.solved() and not r.undo() and w.coins == 15 and r.best > r.par, "long route earns base reward")
	for i in 3:
		r = w.routes[i]
		r.reset()
		for digit in r.path_to_goal():
			w.drive(i, int(digit))
		check(r.best == r.par and w.victories() == i + 1, "personal best")
	check(w.coins == 110 and w.cups == 1, "three routes one trophy")
	r.reset()
	for digit in r.path_to_goal():
		w.drive(2, int(digit))
	check(w.coins == 110 and w.cups == 1, "no duplicate award")
	check(w.refresh(10) and w.victories() == 3, "Sunday retains records")
	check(w.refresh(11) and w.victories() == 0 and w.cups == 1 and w.coins == 110, "Monday reset")
	check(not w.refresh(4) and w.routes[2] != r and w.victories() == 0, "no rollback")
	return true


func route_saves() -> bool:
	var g := Campaign.new()
	var r := g.economy.routes[2]
	var path := r.path_to_goal()
	for digit in path:
		g.economy.drive(2, int(digit))
		if r.state >= 25:
			break
	var copy := Campaign.new()
	var data := g.snapshot()
	check(copy.restore(JSON.parse_string(JSON.stringify(data))) and copy.snapshot() == data, "resume loaded van")
	var restored := copy.economy.routes[2]
	check(restored.state == r.state and restored.undo() and restored.state < 25, "undo pickup after restart")
	check(restored.drive(int(r.steps[-1])) == 0 and restored.state == r.state, "restore after undo")
	data.economy.routes[2].steps += "x"
	check(not copy.restore(data) and copy.snapshot() == g.snapshot(), "invalid move history rejected")
	data = g.snapshot()
	data.economy.routes[1].best = 1
	check(not copy.restore(data), "impossible record rejected")
	return true


func route_controls() -> bool:
	var v := Main.instantiate()
	v.save_path = ""
	root.add_child(v)
	tap(v, v.MENU)
	tap(v, v.tab_rect(v.Tab.DAILY))
	tap(v, v.WEEK)
	tap(v, v.route_card(0))
	check(v._in_race() and v.course == 0, "open weekly screen")
	var r: Delivery = v.campaign.economy.routes[0]
	tap(v, v.NAV_TIP)
	check(v.tip == int(r.path_to_goal()[0]), "show optimal move")
	var start: Vector2 = v.waypoint(r.start)
	var end: Vector2 = v.waypoint(r.stop(r.start, v.tip))
	touch(v, start, true)
	touch(v, end, false, 0, true)
	check(r.history.is_empty(), "cancelled swipe")
	touch(v, start, true)
	touch(v, end, false)
	check(r.history.size() == 1 and v.tip == -1, "swipe to stop")
	tap(v, v.NAV_UNDO)
	check(r.state == r.start and r.history.is_empty(), "undo from UI")
	for digit in r.path_to_goal():
		var target: Vector2 = v.waypoint(r.stop(r.state, int(digit)))
		touch(v, target, true)
		touch(v, target, false)
	check(r.solved() and v.campaign.economy.coins == 25 and v.shift.moves == 0, "tap to finish")
	tap(v, v.NAV_RESET)
	check(r.state == r.start and r.best == r.par, "replay preserves record")
	tap(v, v.BACK)
	check(v.course == -1 and v.weekly and v.choosing, "back to list")
	tap(v, v.TODAY)
	check(not v.weekly, "return to daily tasks")
	v.free()
	return true


func move_records() -> bool:
	var game := Campaign.new()
	for extra in [3, 0, 2]:
		game.active.reset()
		for i in extra:
			if not game.active.move(6, HOLD) or not game.active.move(HOLD, 6):
				return false
		for j in 5:
			if not arrange(game.active) or not game.send():
				return false
		if extra == 0:
			check(game.fewest[0] == game.previous_record - 6, "faster replay improves record")
		if extra == 2:
			check(game.fewest[0] == game.previous_record, "slower replay keeps record")
	var copy := Campaign.new()
	check(copy.restore(game.snapshot()) and copy.fewest == game.fewest, "records persist")
	var data := game.snapshot()
	data.version = 5
	legacy_boards(data)
	data.best.resize(34)
	data.erase("fewest")
	data.economy.erase("routes")
	data.economy.erase("cups")
	check(copy.restore(data) and copy.fewest[0] == game.active.moves, "0.7.0 uses last finished run")
	check(copy.economy.coins == game.economy.coins and copy.economy.victories() == 0, "no migration payments")
	return true


func express_start(game: Campaign) -> bool:
	var g := game.active
	return g.move(IN, 5) and game.send() and g.move(15, 12) and g.move(IN, 14) and game.send()


func express_rules() -> bool:
	var game := Campaign.new()
	var g := game.active
	check(not game.choose_theme(1) and not game.choose_theme(-1), "no early theme")
	if not express_start(game):
		return false
	check(g.charged() and g.chain() == 2 and game.express_points() == 2, "earn exchange")
	check(game.choose_theme(1) and game.economy.coins == 10, "free sunset theme")
	check(g.move(IN, 0) and g.move(IN, 1) and g.move(IN, 2), "stage three goods")
	var before := game.snapshot()
	for pair in [[IN, 0], [1, 1], [1, -1], [HOLD, 1], [0, 5]]:
		check(not g.can_swap(pair[0], pair[1]), "only distinct occupied floor goods")
	check(g.move(0, 1) and g.board[0] == B and g.board[1] == S and not g.charged(), "swap in one move")
	check(not g.move(0, 1) and g.undo() and game.snapshot() == before, "undo restores exchange")
	check(g.move(0, 1) and g.move(IN, 3) and g.on_pace(), "limit inclusive")
	check(g.move(3, HOLD) and not g.on_pace() and g.undo() and g.on_pace(), "recover at limit")
	check(game.send() and g.charged() and g.chain() == 3, "exchange recharges on next order")
	for i in 4:
		if not g.move(IN, i):
			return false
	check(g.move(0, HOLD) and g.move(HOLD, 0) and not g.on_pace(), "overshoot")
	check(game.send() and g.chain() == 0 and not g.charged(), "late order still ships")
	for i in 5:
		if not g.move(IN, i):
			return false
	check(game.send() and g.chain() == 1 and g.best_chain == 3, "rebuild after a miss")
	g.reset()
	check(g.chain() == 0 and g.best_chain == 3 and not g.charged(), "replay keeps record only")
	check(express_start(game) and game.express_points() == 3, "no duplicate theme points")
	return true


func express_saves() -> bool:
	var game := Campaign.new()
	var g := game.active
	if not express_start(game) or not game.choose_theme(1) or not g.move(IN, 0) or not g.move(IN, 1):
		return false
	var copy := Campaign.new()
	check(copy.restore(JSON.parse_string(JSON.stringify(game.snapshot()))) and copy.active.charged(),
			"resume with charge")
	check(g.move(1, 0) and copy.restore(JSON.parse_string(JSON.stringify(game.snapshot())))
			and copy.snapshot() == game.snapshot() and not copy.active.charged(), "spent charge survives restart")
	for change in [["express", [false]], ["order_start", g.moves + 1], ["swap_used", 1],
			["express", [true, false]], ["best_chain", 1], ["best_chain", 5], ["express", [1, true]]]:
		var broken := game.snapshot()
		broken.shifts[0][change[0]] = change[1]
		check(not copy.restore(broken) and copy.snapshot() == game.snapshot(), "invalid express state rejected")
	var old := game.snapshot()
	old.theme = 5
	check(not copy.restore(old), "locked theme rejected")
	old.version = 6
	old.best.resize(34)
	old.fewest.resize(34)
	old.erase("theme")
	for key in ["express", "order_start", "swap_used", "best_chain"]:
		old.shifts[0].erase(key)
	check(copy.restore(old) and copy.active.board == g.board and copy.active.moves == g.moves
			and copy.active.order_start == g.moves and copy.express_points() == 0, "0.8.0 resumes mid-order")
	check(copy.restore(copy.snapshot()) and copy.economy.coins == 10, "migration idempotent")
	return true


func express_controls() -> bool:
	var v := Main.instantiate()
	v.campaign.music = false
	v.campaign.sounds = false
	v.save_path = ""
	root.add_child(v)
	for pair in [[IN, 5], [15, 12], [IN, 14], [IN, 0], [IN, 1]]:
		touch(v, v.center(pair[0]), true)
		touch(v, v.center(pair[1]), false)
		if not v.shift.selected.is_empty():
			tap(v, v.ACTION)
	check(v.shift.charged(), "two touch dispatches earn a charge")
	tap(v, v.EXPRESS_BADGE)
	tap(v, v.theme_rect(4))
	check(v.collection and v.campaign.theme == 0, "locked theme ignores taps")
	tap(v, v.theme_rect(1))
	tap(v, v.BACK)
	check(not v.collection and v.campaign.theme == 1, "apply and return")
	for canceled in [true, false]:
		touch(v, v.center(0), true)
		touch(v, v.center(1), false, 0, canceled)
		check(v.shift.charged() == canceled, "only valid drop uses charge")
	check(v.exchanged == 0 and v.landing == 1, "animate both directions")
	tap(v, v.UNDO)
	check(v.shift.charged() and v.shift.board[0] == S, "touch undo restores charge")
	v.free()
	return true


func scotch_trails() -> bool:
	var game := Campaign.new()
	for i in Campaign.COUNT:
		game.select(i)
		var g := game.active
		for j in 5:
			if not arrange(g, true):
				return false
			if j < 2:
				check(g.trail().is_empty(), "ordinary opening")
			else:
				if g.stencil():
					var slot: int = g.trail()[0]
					if not g.trail_ready():
						check(g.move(slot, HOLD) and g.move(HOLD, slot), "last paw")
					if g.route_cost == 0 or g.remaining() >= 4:
						check(g.move(slot,HOLD) and g.move(HOLD,slot) and g.undo() and not g.trail_ready() and g.move(HOLD,slot), "undo last paw")
				else:
					check(not Shift.find_group(g.board, g.order(), g.dock(), g.footprint().back() if g.dual() else EMPTY).is_empty(), "legal paw group")
				check(g.trail_ready(), "paw shift %d order %d" % [i + 1, j + 1])
				var copy := Campaign.new()
				check(copy.restore(game.snapshot()) and copy.active.trail_ready(), "keep last landing")
			check(game.send(), "dispatch paw")
		check(g.prints == 7, "three unique prints")
	check(game.prints_total() == 300, "complete album")
	game.select(0)
	game.active.reset()
	for j in 3:
		check(arrange(game.active, true) and game.send(), "replay")
	check(game.prints_total() == 300, "no repeat awards")
	var old := game.snapshot()
	old.version = 7
	legacy_boards(old)
	old.best.resize(34)
	old.fewest.resize(34)
	old.shifts.resize(34)
	old.cleared = 34
	check(game.restore(old) and game.prints_total() == 0 and game.active.completed == 3, "v7 migration")
	var corrupt := game.snapshot()
	corrupt.ink = 7
	check(not game.restore(corrupt), "locked ink")
	corrupt = game.snapshot()
	corrupt.shifts[0].prints = 8
	check(not game.restore(corrupt), "bad print mask")
	return true


func scotch_album() -> bool:
	var v = Main.instantiate()
	v.save_path = ""
	root.add_child(v)
	for i in 3:
		check(arrange(v.shift, true), "prepare paw")
		v._activate(v.Action.SEND)
	check(v.stamped, "celebrate first print")
	for at in [v.PORTRAIT.get_center(), v.PET.get_center(), v.ink_rect(2).get_center()]:
		touch(v, at, true)
		touch(v, at, false)
	check(v.album and v.petting and v.campaign.ink == 0, "pet and keep locked ink")
	for at in [v.ink_rect(1).get_center(), v.BACK.get_center()]:
		touch(v, at, true)
		touch(v, at, false)
	var restored := Campaign.new()
	check(not v.album and restored.restore(v.campaign.snapshot()) and restored.ink == 1, "mint equipped")
	v.free()
	return true


func cat_and_drag() -> bool:
	var v = Main.instantiate()
	v.save_path = ""
	root.add_child(v)
	v.idle = 4.12
	check(v.cat_frame(false) == 4, "blink")
	v.idle = 12
	check(v.cat_frame(false) == 7, "packing tape")
	v.idle = 23
	check(v.cat_frame(true) == 2, "sleep overrides trail")
	v.touch_cat()
	check(v.cat_frame(false) == 6, "wake and stretch")
	v.react(1, "Мяу! Отличная работа!")
	var first = v.words
	v.react(5, "А что в этой коробке?")
	check(v.words == first and v.cat_frame(false) == 5, "speech cooldown independent of pose")
	touch(v, v.center(IN), true)
	var dest = v.center(5)
	v._drag(dest)
	check(v.tilt < 0 and v._lifted_position(dest).distance_to(dest) < 9, "snap and tilt")
	check(v._lifted_position(v.center(6)).distance_to(v.center(6)) == 56, "occupied cell repels")
	touch(v, dest, false)
	check(v.accepted and v.landing == 5, "magnet matches drop")
	tap(v, v.GUIDE)
	tap(v, v.VIBRATION)
	var restored := Campaign.new()
	var data = v.campaign.snapshot()
	check(restored.restore(data) and not restored.haptics, "haptics saved")
	data.erase("haptics")
	check(restored.restore(data) and restored.haptics, "legacy settings")
	data.haptics = 1
	check(not restored.restore(data), "invalid haptic setting")
	v.free()
	return true


func home_shop() -> bool:
	var v = Main.instantiate()
	v.save_path = ""
	root.add_child(v)
	tap(v, v.MENU)
	tap(v, v.tab_rect(v.Tab.DEPOT))
	tap(v, v.HOME_DOOR)
	check(v.home, "door opens")
	var d = v.campaign.depot
	var wallet = v.campaign.economy
	wallet.coins = 45
	tap(v,v.category(3))
	tap(v,v.offer(1))
	check(wallet.coins == 45 and d.gifts.is_empty(), "locked toy")
	tap(v,v.offer(0))
	check(wallet.coins == 30 and d.wear[3] == 9, "first gift")
	tap(v,v.offer(0))
	check(wallet.coins == 30 and d.wear[3] == -1, "free removal")
	tap(v,v.offer(0))
	check(wallet.coins == 30 and d.wear[3] == 9, "free re-equip")
	tap(v,v.BACK)
	check(not v.home and v.choosing, "back to depot")
	wallet.coins = 6000
	check(not d.furnish(2,wallet,11), "rare needs stamps")
	for i in 27:
		check(d.furnish(i,wallet,12), "all variants")
	var restored := Campaign.new()
	check(restored.restore(JSON.parse_string(JSON.stringify(v.campaign.snapshot()))) and restored.depot.wear == d.wear and restored.depot.gifts.size() == 27, "all items roundtrip")
	var data = d.snapshot()
	data.wear[0] = 4
	check(not d.restore(data), "wrong slot")
	data.erase("wear")
	data.erase("gifts")
	check(d.restore(data) and d.gifts.is_empty(), "legacy depot")
	for i in 7:
		check(d.rank_for(d.MILESTONES[i]) == i, "seven tiers")
	v.free()
	return true


func mischief_test() -> bool:
	var v = Main.instantiate()
	v.save_path = ""
	root.add_child(v)
	for n in 6:
		v.campaign.select(n)
		for j in 5:
			if j == 2 and n >= 2:
				var before = v.campaign.snapshot()
				tap(v,v.INVITE)
				check(v.playing and v.mode == n-2, "optional game")
				tap(v,v.EXIT_GAME)
				check(not v.playing and before == v.campaign.snapshot(),"cancel without changes")
				tap(v,v.INVITE)
				v.world_time += 3
				var solution = []
				match v.mode:
					0: solution = v.PATH
					1: solution = v.marks.duplicate()
					2:
						for k in 8:
							solution.append(v.grid.find(k))
							solution.append(v.grid.rfind(k))
					3:
						var pool = v.grid.duplicate()
						for k in v.marks:
							var i = pool.find(k)
							solution.append(i)
							pool[i] = -1
				for i in solution:
					tap(v,v.cell(i))
				check(not v.playing and not v.invitation() and v.campaign.economy.coins == before.economy.coins+20, "win once")
				check(before.shifts == v.campaign.snapshot().shifts,"orders unaffected")
				var copy := Campaign.new()
				check(copy.restore(v.campaign.snapshot()) and n in copy.helped,"bonus retained")
			if not arrange(v.shift) or not v.campaign.send():
				return false
	v.free()
	return true


func journal_test() -> bool:
	var game := Campaign.new()
	var j = game.journal
	for i in 90:
		var date := 1000+i*3
		var balance := game.economy.coins
		check(j.claim(game,date) and not j.claim(game,date) and j.days == i+1, "one gift even after gaps")
		if i+1 in j.MILESTONES:
			check(game.economy.coins >= balance+(i+1)*10,"milestone")
	check(j.coupons == 39 and j.special and game.depot.gifts.size()==12, "cycle and duplicate protection")
	var variants := {}
	for day in 40:
		var key := "%s %d" % [j.QUESTS[day%8],j.goal(day)]
		variants[key] = true
	check(variants.size() == 40,"40 tasks")
	for week in 4:
		game.economy.day = 20000+week*7
		j.track(game,6,120)
	check(j.badges == 15,"four weekly events")
	game.economy.refresh(22000)
	var copy := Campaign.new()
	check(copy.restore(JSON.parse_string(JSON.stringify(game.snapshot()))) and copy.journal.snapshot()==j.snapshot(),"calendar round trip")
	var v = Main.instantiate()
	v.save_path = ""
	root.add_child(v)
	tap(v,v.MENU)
	tap(v,v.tab_rect(v.Tab.DAILY))
	tap(v,Rect2(59,1000,602,78))
	tap(v,v.CLAIM_GIFT)
	tap(v,v.OPEN_BOOK)
	check(v.diary and v.book and v.campaign.economy.coins==25,"calendar UI")
	var cards := 0
	for group in j.CARDS:
		cards += group.size()
	check(cards==63,"seven collections")
	tap(v,v.card_rect(0))
	check(v.viewed==-1,"locked photo")
	v.campaign.cleared = 1
	tap(v,v.card_rect(0))
	check(v.viewed==0,"photo opens")
	v.free()
	return true


func celebration_test() -> bool:
	var v = Main.instantiate()
	v.save_path = ""
	root.add_child(v)
	for replay in 2:
		if replay:
			v.shift.reset()
		for order in 5:
			while v.shift.selected.is_empty():
				var step = v.shift.suggest()
				if step.is_empty() or not v.shift.move(step[0],step[1]):
					return false
			v._activate(v.Action.SEND)
		check(v.campaign.journal.coupons == 1 and v.campaign.depot.gifts.count(9) == 1,"perfect bonus once")
		var before = v.campaign.snapshot()
		touch(v,Vector2(45,500),true)
		touch(v,Vector2(45,500),false)
		check(v.cargo.is_empty() and before == v.campaign.snapshot(),"skip keeps rewards")
	v.free()
	return true


func mixer_test() -> bool:
	var v = Main.instantiate()
	v.save_path = ""
	root.add_child(v)
	tap(v,v.GUIDE)
	tap(v,v.MIX)
	for i in 3:
		tap(v,v.volume_button(i,i))
	check(v.campaign.levels==[0,20,40],"three independent channels")
	var game := Campaign.new()
	check(game.restore(v.campaign.snapshot()) and game.levels==v.campaign.levels,"levels saved")
	for i in range(1,5):
		v.sound.transition(i)
		check(v.sound.music.stream.loop and v.sound.music.stream.get_length()>15 and v.sound.scene==i,"switch original loop")
	v.free()
	return true


func balance_model() -> bool:
	# Two offline profiles. Ignore medals, ads, calendar and all additional income.
	var base := 0
	var game := Campaign.new()
	var shopper := Campaign.new()
	var total_spent := 0
	var last_buy := 0
	var gap := 0
	var receipts := []
	for i in 100:
		if not game.select(i):
			return false
		for j in 5:
			if not arrange(game.active,true) or not game.send():
				return false
			base += game.last_gain
			shopper.economy.coins += game.last_gain
		if i == 0:
			check(game.depot.gifts.has(9) and game.rank()==1 and base==45, "garage, toy, journal")
			shopper.depot.gifts.append(9)
		var before := shopper.economy.coins
		for k in 4:
			shopper.buy(k)
		for k in 4:
			if not shopper.depot.owned[k]:
				shopper.depot.decorate(k,shopper.economy)
		for tier in 3:
			for group in 9:
				var id := group*3+tier
				if id not in shopper.depot.gifts:
					shopper.depot.furnish(id,shopper.economy,game.prints_total())
		if before != shopper.economy.coins:
			gap = maxi(gap,i+1-last_buy)
			last_buy = i+1
			total_spent += before-shopper.economy.coins
		if (i+1)%10==0:
			receipts.append([i+1,base,total_spent,shopper.economy.coins])
		check(shopper.economy.coins>=0 and game.cleared==i+1, "can progress without spending")
	print("BALANCE ",receipts," longest gap ",gap," last purchase ",last_buy)
	check(game.cleared==100 and base==7035,"100 shifts without purchases")
	check(shopper.economy.owned.count(true)==4 and shopper.depot.owned.count(true)==4 and shopper.depot.gifts.size()==27,"all upgrades affordable")
	check(gap<=8 and last_buy>=75 and last_buy<=100,"regular upgrades")
	return true


func accessibility_test() -> bool:
	var v = Main.instantiate()
	v.save_path = ""
	root.add_child(v)
	tap(v,v.GUIDE)
	tap(v,v.MIX)
	tap(v,v.PARTICLES)
	tap(v,v.MOTION)
	var copy := Campaign.new()
	check(copy.restore(v.campaign.snapshot()) and copy.reduced and not copy.effects,"visual settings persist")
	v.go_back()
	check(v.helping and not v.mixing,"back from settings")
	v.go_back()
	check(not v.helping,"back from guide")
	tap(v,v.MENU)
	v.go_back()
	check(not v.choosing,"back from menu")
	v.set_anchors_preset(Control.PRESET_TOP_LEFT)
	for dims in [Vector2(720,1280),Vector2(720,1600),Vector2(960,1280)]:
		v.size = dims
		check(Rect2(Vector2.ZERO,dims).encloses(Rect2(v.origin(),Vector2(720,1280))),"safe canvas")
	v.free()
	return true


func packing_test() -> bool:
	var v = Main.instantiate()
	v.save_path = ""
	root.add_child(v)
	for n in range(34,100):
		v.campaign.cleared = n
		v.campaign.select(n)
		for j in 5:
			if not arrange(v.shift):
				return false
			if v.Packing.required(n,j):
				for route in [0,2]:
					tap(v,v.ACTION)
					check(v.loading_truck and v.shift.completed==j,"manifest precedes shipping")
					if not v.loadout.route_chosen:
						tap(v,v.load_button(route))
					if not v.loadout.returned:
						tap(v,v.UNWRAP)
					tap(v,v.UNWRAP)
					if v.loadout.tier>=5:
						tap(v,v.load_button(2))
						check(v.loadout.robot_used,"robot assists")
					tap(v,v.load_button(1))
					tap(v,v.bay_rect(v.loadout.hint))
					var restored = v.Packing.new()
					var batch := []
					for cell in v.shift.selected:
						batch.append(v.shift.board[cell])
					restored.begin(n,j,batch)
					check(restored.resume(JSON.parse_string(JSON.stringify(v.campaign.loading))) and restored.placed==v.loadout.placed,"restore loading")
					tap(v,v.load_button(0))
					for k in 6:
						if v.loadout.done():
							break
						var i = v.loadout.solve(v.loadout.placed)
						if i < 0:
							return false
						tap(v,v.bay_rect(i))
					check(v.loadout.done(),"all six parcels fit")
					if route==0:
						v.go_back()
						check(v.shift.completed==j and not v.loading_truck,"cancel retains goods")
					else:
						tap(v,v.load_button(1))
						check(v.shift.completed==j+1 and not v.loading_truck,"dispatch one order")
			elif not v.campaign.send():
				return false
	v.free()
	return true


func extra_events() -> bool:
	var v = Main.instantiate()
	v.save_path = ""
	root.add_child(v)
	v.choosing = true
	v.tab = v.Tab.DAILY
	v.diary = true
	var day: int = v.campaign.economy.day
	v.campaign.economy.refresh(day+((5-day%8+8)%8))
	tap(v,v.CLAIM_TASK)
	check(v.playing and v.mode == 4 and not v.diary,"daily rescue without replaying campaign")
	tap(v,v.cell(1))
	check(v.kitten_slot==0, "cannot push two boxes")
	tap(v,v.cell(4))
	v._activate(402)
	check(v.kitten_slot==0, "reset rescue")
	for i in [4,8,9,10,14,15]:
		tap(v,v.cell(i))
	check(not v.playing and v.diary and v.campaign.journal.score==1,"rescue complete")
	check(v.campaign.economy.coins==0 and v.campaign.helped.is_empty(),"no unlimited coins")
	v.diary = false
	v.choosing = false
	v.campaign.cleared = 7
	v.campaign.select(7)
	for i in 2:
		check(arrange(v.shift) and v.campaign.send(),"start swap event")
	var initial_balance: int = v.campaign.economy.coins
	tap(v,v.INVITE)
	check(v.mode==5 and v.playing,"swap offered")
	for k in [0,7,1,8,6,14,11,12]:
		tap(v,v.cell(k^3))
	check(not v.playing and v.campaign.helped.has(7) and v.campaign.economy.coins==initial_balance+20,"solve swaps")
	v.free()
	return true


func first_impression() -> bool:
	var splash := str(ProjectSettings.get_setting("application/boot_splash/image"))
	check(ProjectSettings.get_setting("application/boot_splash/show_image") and not splash.is_empty(), "custom boot splash enabled")
	var image := Image.new()
	var decoded := image.load_png_from_buffer(FileAccess.get_file_as_bytes(splash))
	check(decoded == OK and image.get_height() > image.get_width(), "portrait boot PNG decodes before resource import")
	var game := Campaign.new()
	game.economy.day = 15
	var j := game.journal
	check(j.objective(game)==6,"substitute before contours")
	j.track(game,6,1)
	game.cleared = 8
	check(j.objective(game)==6 and j.score==1,"keep today's goal")
	game.economy.day += 8
	check(j.objective(game)==7,"contours available tomorrow")
	var view = Main.instantiate()
	view.save_path = ""
	root.add_child(view)
	for dims in [Vector2(720,1280),Vector2(720,1600),Vector2(960,1280)]:
		var safe := Rect2(Vector2(0,52),dims-Vector2(0,106))
		var fit = view.safe_transform(dims,safe)
		for slot in 20:
			var pos = view.center(slot)
			var screen = fit*(pos+(dims-Vector2(720,1280))/2)
			check(safe.has_point(screen) and view.slot_at(fit.affine_inverse()*screen-(dims-Vector2(720,1280))/2)==slot,"safe touch")
	view.free()
	return true

func growing_floor() -> bool:
	var v = Main.instantiate()
	v.save_path = ""
	root.add_child(v)
	var previous := 0
	for rank in Shift.FLOORS.size():
		var level: int = Campaign.Depot.MILESTONES[rank]
		v.campaign.cleared = level
		v.campaign.select(level)
		var g: Shift = v.shift
		g.expand_to(rank)
		g.undo_limit = 3
		check(g.board.size() > previous, "new building increases floor")
		previous = g.board.size()
		for slot in g.board.size():
			check(v.slot_at(v.center(slot)) == slot, "all cells reachable")
		if rank == 0:
			continue
		check(g.bundle.size() == rank+1, "bigger intake at each milestone")
		var shape := g.bundle.duplicate()
		for turn in 4:
			touch(v,v.center(IN),true)
			touch(v,v.center(IN),false)
			check(g.turns == (turn+1)%4, "tap rotates")
		check(g.bundle == shape and g.moves == 0, "rotation is free")
		check(not g.move(IN,g.board.size()-1) and g.cursor == 0, "reject partial placement")
		for target in range(g.board.size()-1,-1,-1):
			if g.can_move(IN,target):
				check(g.move(IN,target), "place complete pallet")
				break
		check(g.cursor == shape.size(), "one intake consumes whole pallet")
		if not g.pallets.is_empty():
			var group: Array = g.pallets[0]
			var anchor: int = group.back()
			var before := g.board.duplicate()
			for dest in g.board.size():
				if dest != anchor and g.can_move(anchor,dest):
					check(g.move(anchor,dest) and g.pallet_at(dest).size() == group.size(), "move by any part")
					check(g.undo() and g.board == before, "undo whole move")
					break
			check(g.move(anchor,anchor) and g.pallets.is_empty(), "tap to unpack")
			check(g.undo() and g.pallet_at(anchor) == group, "undo unpack")
		check(g.undo() and g.cursor == 0 and g.pallets.is_empty(), "undo intake")
	v.free()
	var game := Campaign.new()
	for i in 5:
		if not arrange(game.active) or not game.send():
			return false
	game.select(1)
	var active := game.active
	active.rotate_intake()
	for target in active.board.size():
		if active.move(IN,target):
			break
	var copy := Campaign.new()
	check(copy.restore(JSON.parse_string(JSON.stringify(game.snapshot()))) and copy.active.pallets == active.pallets, "reload pallet")
	var old := game.snapshot()
	old.version = 9
	legacy_boards(old)
	for state in old.shifts:
		state.erase("pallets")
		state.erase("turns")
	check(copy.restore(old) and copy.active.board.size() == 24, "upgrade old floor")
	return true


func growing_hints() -> bool:
	for i in Campaign.COUNT:
		var g := Shift.new(i)
		g.expand_to(Campaign.Depot.rank_for(i))
		for j in 5:
			if i >= 3 and j > 0:
				check(g.route_cost > 0 or not g.selected.is_empty(), "verified energy budget %d/%d" % [i+1,j+1])
			for n in 100:
				if not g.selected.is_empty():
					break
				var step := g.suggest()
				if step.size() != 2 or not g.move(step[0],step[1]):
					printerr("Bad growth hint ", i, " ",j," ",step)
					return false
			if not g.send():
				printerr("Growth hint loop ", i, " ",j)
				return false
		check(g.finished() and g.chain() == 5, "all expanded orders solvable on pace")
	return true

func whole_floor() -> bool:
	check(Shift.shapes[4].size() == 7, "seven four-cell pieces")
	var rotations := {}
	for count in range(2,8):
		for shape in Shift.shapes[count]:
			var rotated: Array = shape
			for turn in 4:
				var origin: Vector2i = rotated.min()
				var key := rotated.map(func(v): return v - origin)
				key.sort()
				if turn == 0:
					check(not rotations.has(str(key)), "distinct piece up to rotation")
				rotations[str(key)] = true
				rotated = rotated.map(func(v): return Vector2i(-v.y,v.x))
			var seen := {}
			for cell in shape:
				check(not seen.has(cell), "no repeated squares")
				seen[cell] = true
			check(seen.size() == count, "correct pallet size")
	for i in range(1,Campaign.COUNT):
		for rank in range(Campaign.Depot.rank_for(i),7):
			var g := Shift.new(i)
			g.expand_to(rank)
			var covered := {}
			for cells in g.layout.paths:
				var previous := EMPTY
				for cell in cells:
					if cell in g.layout.blocked or cell >= g.board.size() or (previous != EMPTY and cell not in Shift.neighbors[previous]):
						return false
					covered[cell] = true
					previous = cell
			check(covered.size() == g.board.size()-g.layout.blocked.size(), "every usable cell is a target")
			check(g.layout.queue.size() > Shift.LEVELS[i].queue.size(), "increased deliveries")
			check(g.bundle.size() == rank+1, "full-sized first pallet")
			for cell in g.layout.get("rotor",[]):
				check(cell not in g.layout.blocked and covered.has(cell), "working platform")
			for key in ["scanner","seal"]:
				if g.layout.has(key):
					check(covered.has(g.layout[key]), "accessible scanner")
	# Preserve a v10 run with a linked delivery, then apply new goals on replay.
	var game := Campaign.new()
	game.cleared = 1
	game.select(1)
	var old := game.active
	old.expand_to(1,false)
	if not old.move(IN,2):
		return false
	var save := game.snapshot()
	save.version = 10
	game.shifts[0].expand_to(1)
	save.shifts[0].board = game.shifts[0].board
	for state in save.shifts:
		state.erase("plan_rank")
	var copy := Campaign.new()
	check(copy.restore(JSON.parse_string(JSON.stringify(save))), "read v10 inventory")
	check(copy.active.board == old.board and copy.active.pallets == old.pallets and copy.active.plan_rank == 0, "keep active pallet")
	copy.active.reset()
	check(copy.active.plan_rank == 1 and copy.active.layout.queue.size() == 26, "new plan after restart")
	return true


func play_order(g: Shift) -> bool:
	for i in 200:
		if not g.selected.is_empty():
			return true
		var move := g.suggest()
		if move.is_empty() or not g.move(move[0],move[1]):
			return false
	return false


func wave_pressure() -> bool:
	var game := Campaign.new()
	var tariffs := {}
	var active_count := 0
	var pads := 0
	for level in Campaign.COUNT:
		game.select(level)
		var g := game.active
		check(g.route_cost == 0,"open each shift without time pressure")
		for order_id in 5:
			if level >= 3 and order_id > 0:
				check(g.route_cost > 0, "route verified before limiting energy")
				active_count += 1
				tariffs[g.tariff()] = true
				if g.pad_slot != EMPTY:
					pads += 1
					check(g.gives_boost(IN,g.pad_slot) and g.pad_slot not in g.route(),"bonus reachable outside target")
				if order_id == 4:
					g.priority = true
			if not play_order(g):
				return false
			if g.priority:
				check(g.remaining() >= 0 and not g.lost(),"last energy may complete order")
			var premium := g.priority
			var rank := game.rank()
			if not game.send():
				return false
			if premium:
				check(game.last_gain == Campaign.Economy.ORDER_PAY + Campaign.Economy.FIRST_PAY + rank + Campaign.PRIORITY_PAY,"premium paid once")
	check(active_count == 388 and tariffs.size() == 5 and pads > 200,"all risk rules exercised")
	for level in range(5,100):
		var g := Shift.new(level)
		g.completed = 4
		var prev := Shift.new(level-1)
		prev.completed = 4
		check((g.margin_percent() > prev.margin_percent()) == (level%5 == 0), "recovery every fifth shift")
		if level >= 10:
			var older := Shift.new(level-10)
			older.completed = 4
			check(g.margin_percent() < older.margin_percent(), "higher chapter pressure")
	return true


func risk_controls() -> bool:
	var v = Main.instantiate()
	v.save_path = ""
	root.add_child(v)
	var game: Campaign = v.campaign
	for i in 8:
		game.select(i)
		for j in (2 if i==7 else 5):
			if not play_order(game.active) or not game.send():
				return false
	var g := game.active
	var pad := g.pad_slot
	var baseline := g.energy_limit()
	var old := g.inventory()
	check(pad != EMPTY and not g.move(IN,-1) and g.spent == 0,"miss is free")
	var price := g.price(IN,pad)
	check(g.move(IN,pad) and g.boosted and g.remaining() == baseline+3-price,"recharge on intake")
	var copy := Campaign.new()
	check(copy.restore(JSON.parse_string(JSON.stringify(game.snapshot()))) and copy.active.boosted and copy.active.remaining()==g.remaining(),"recharge persists")
	check(g.undo() and not g.boosted and g.inventory()==old and g.spent==0,"undo returns energy and pad")
	for j in 2:
		if not play_order(g) or not game.send():
			return false
	check(g.can_expedite(),"offer before final order")
	tap(v,v.INVITE)
	check(v.run_sheet,"open risk briefing")
	tap(v,v.RUN_OK)
	check(g.priority and g.energy_limit()==g.route_cost,"accept tight budget")
	var winning := game.snapshot()
	var start := g.inventory()
	var coins := game.economy.coins
	var steps := g.moves
	for i in 200:
		if g.lost():
			break
		var step := g.suggest()
		if step.is_empty():
			return false
		if not g.pallets.is_empty() or g.board.count(EMPTY)==g.board.size():
			if not g.move(step[0],step[1]):
				return false
			continue
		var slot := g.board.find(EMPTY)
		for cell in g.board.size():
			if g.can_move(cell,HOLD):
				slot = cell
				break
		if g.reserve != EMPTY:
			slot = g._free_except(EMPTY)
			if not g.move(HOLD,slot):
				return false
		elif not g.move(slot,HOLD):
			return false
	check(g.lost() and not game.send() and not g.undo() and not g.move(IN,HOLD),"defeat blocks play and payment")
	check(game.restore(JSON.parse_string(JSON.stringify(game.snapshot()))) and game.active.lost(),"defeat persists across restart")
	var broken := game.snapshot()
	broken.shifts[7].run.start.cursor = -1
	check(not copy.restore(broken),"validate retry inventory")
	tap(v,v.RUN_ALT)
	check(v.choosing,"can leave after defeat")
	tap(v,v.BACK)
	tap(v,v.RUN_OK)
	g = game.active
	check(not g.lost() and not g.priority and g.retries == 1 and g.remaining() > g.route_cost,"retry with relief")
	check(g.inventory()==start and g.completed==4 and g.moves==steps and game.economy.coins==coins,"restore only this order")
	check(play_order(g) and game.send() and game.last_gain==Campaign.Economy.ORDER_PAY+Campaign.Economy.FIRST_PAY+2,"no lost premium")
	check(copy.restore(winning) and play_order(copy.active) and copy.active.remaining()==0 and copy.send(),"dispatch on last unit")
	check(copy.economy.coins == game.economy.coins+Campaign.PRIORITY_PAY,"premium difference")
	v.free()
	return true
