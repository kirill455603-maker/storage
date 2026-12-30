extends "res://game/express_view.gd"
const LOGO := preload("res://game/icon.svg")
const NAMES := ["Обувь", "Посуда", "Книги", "Техника", "Цветы", "Подарки"]
const SLOT := 126
const FIRST := Vector2(108, 459)
const INTAKE_CENTER := Vector2(180, 1031)
const RESERVE_CENTER := Vector2(540, 1031)
const ACTION := Rect2(220, 1143, 280, 100)
const NEXT := Rect2(100, 746, 520, 100)
const AGAIN := Rect2(100, 878, 520, 100)
const MENU := Rect2(27, 13, 378, 100)
const BACK := Rect2(72, 1100, 576, 100)
const HINT := Rect2(36, 1143, 172, 100)
const UNDO := Rect2(512, 1143, 172, 100)
const GUIDE := Rect2(604, 14, 90, 96)
const BONUS := Rect2(100, 1070, 520, 92)
const MUSIC := Rect2(42, 870, 310, 84)
const SOUNDS := Rect2(368, 870, 310, 84)
const TRAIN := Rect2(42, 969, 636, 91)
const LESSON := [
	[Shift.INTAKE, Shift.RESERVE, "Уберите обувь в запас"],
	[Shift.RESERVE, 5, "Поставьте обувь рядом с другой парой"],
	[-1, -1, "Есть три соседние коробки. Отправьте их"],
	[15, 12, "Перенесите чашку к книгам"],
	[Shift.INTAKE, 14, "Добавьте книги с приёмки"],
	[-1, -1, "Заказ готов. Нажмите «Отправить»"],
]
var sound := preload("res://game/sound.gd").new()
var audio_started := false
var step := 0
var congratulating := false
var pulse := 0.0
var rotating := false
var exchanged := -1
var dropped := -1
var accepted := false
enum Action { GUIDE, MENU, SEND, NEXT, AGAIN, HINT, UNDO, BONUS,
	WALLET, MUSIC, SOUNDS, TRAIN, SKIP, PAIR_HINT, PAIR_RESET,
	TODAY, WEEK, ROUTE_HINT, ROUTE_UNDO, ROUTE_RESET,
	TAB = 20, RACE = 26, CLAIM = 30, BUY = 40, SECTION = 50, DECOR = 60,
	MEDAL = 70, BOOK = 80, PAGE = 82, PICK = 90, EXPRESS = 130, THEME = 131 }
const NONE := -1
const MOUSE := -2

var advice: Array[int] = []
var ads := preload("res://game/reward_ads.gd").new()
var effect_time := 0.0
var effect_length := 0.0
var cargo := []
var landing := NONE
var drop_from := Vector2.ZERO
var gain := 0
var clock := Timer.new()
var save_path := "user://warehouse.json"
var save_failed := false
var choosing := false
var helping := false
var driving := false
var press_origin := Vector2.ZERO
var held_box := NONE
var pointer := NONE
var source := NONE
var finger := Vector2.ZERO
var pressed_action := NONE


func _ready() -> void:
	super()
	ads.changed.connect(queue_redraw)
	ads.earned.connect(_bonus)
	if ProjectSettings.get_setting("warehouse/ads/enabled", false) and Engine.has_singleton("WarehouseAds"):
		ads.attach(Engine.get_singleton("WarehouseAds"))
	if not save_path.is_empty() and campaign.load_progress(save_path):
		print_debug("Warehouse restored: shift=%d completed=%d cursor=%d" % [
				shift.level + 1, shift.completed, shift.cursor])
	print_debug("Warehouse wallet: coins=%d history=%d claimed=%d" % [
			campaign.economy.coins, int(campaign.economy.owned[0]), int(campaign.economy.claimed[0])])
	print_debug("Warehouse puzzle: solved=%d streak=%d" % [int(puzzle.solved()), puzzle.streak])
	print_debug("Warehouse depot: level=%d lights=%d medal=%d" % [
			campaign.rank() + 1, int(campaign.depot.enabled[0]), int(campaign.depot.claimed[0])])
	add_child(sound)
	sound.configure(false, campaign.sounds)
	print_debug("Warehouse sound: music=%d effects=%d" % [int(campaign.music), int(campaign.sounds)])
	set_process(false)
	if not campaign.trained and not save_path.is_empty():
		_train()
	clock.wait_time = 5.0
	clock.timeout.connect(_refresh_day)
	add_child(clock)
	clock.start()
	print_debug("Warehouse cup: wins=%d cups=%d first=%d record=%d" % [
			campaign.economy.victories(), campaign.economy.cups,
			campaign.economy.routes[0].best, campaign.fewest[0]])
	print_debug("Warehouse express: points=%d theme=%d chain=%d used=%d" % [
			campaign.express_points(), campaign.theme, shift.chain(), int(shift.swap_used)])
	print_debug("Warehouse ready")


func _train() -> void:
	choosing = false
	helping = false
	practice = Shift.new()
	step = 0
	pulse = 0.0
	advice.clear()
	set_process(true)


func _end_training() -> void:
	practice = null
	campaign.trained = true
	_clear_effect()
	_save()


func _refresh_day() -> void:
	var before := Economy.week(campaign.economy.day)
	if campaign.economy.refresh(Economy.today()):
		if before != Economy.week(campaign.economy.day):
			course = NONE
			tip = NONE
			if choosing and tab == Tab.DAILY and weekly:
				_clear_effect()
				_cancel()
		picked = NONE
		pair_hint.clear()
		if choosing and tab == Tab.PUZZLE:
			_clear_effect()
			_cancel()
		_save()
		queue_redraw()


func _effect(seconds: float, coins := 0) -> void:
	effect_length = seconds
	effect_time = 0.0
	gain = coins
	if coins != 0 and cargo.is_empty():
		sound.play("reward")
	set_process(true)


func _clear_effect() -> void:
	effect_length = 0.0
	cargo.clear()
	departure = NONE
	celebrating = false
	swapping.clear()
	exchanged = NONE
	unlocked_theme = NONE
	landing = NONE
	rotating = false
	congratulating = false
	accepted = false
	gain = 0
	set_process(practice != null)


func _process(delta: float) -> void:
	pulse = fmod(pulse + delta, 1.6)
	effect_time += delta
	if effect_length > 0 and effect_time >= effect_length:
		_clear_effect()
	queue_redraw()


func _bonus() -> void:
	campaign.gold_theme = true
	_save()
	queue_redraw()


func _save() -> void:
	if not save_path.is_empty():
		save_failed = not campaign.save_progress(save_path)
		if save_failed:
			push_warning("Не удалось сохранить прогресс")


func center(slot: int) -> Vector2:
	if slot == Shift.INTAKE:
		return INTAKE_CENTER
	if slot == Shift.RESERVE:
		return RESERVE_CENTER
	return FIRST + Vector2(slot % Shift.WIDTH, floori(float(slot) / Shift.WIDTH)) * SLOT


func slot_at(pos: Vector2) -> int:
	for slot in Shift.SIZE + 2:
		var half := Vector2(63, 63) if slot < Shift.SIZE else Vector2(143, 78)
		if Rect2(center(slot) - half, 2 * half).has_point(pos):
			return slot
	return NONE


func _action_at(pos: Vector2) -> int:
	if collection:
		if BACK.has_point(pos):
			return Action.EXPRESS
		for i in Campaign.THEMES.size():
			if theme_rect(i).has_point(pos) and campaign.express_points() >= Campaign.THEMES[i][1]:
				return Action.THEME + i
		return NONE
	if helping:
		if MUSIC.has_point(pos):
			return Action.MUSIC
		if SOUNDS.has_point(pos):
			return Action.SOUNDS
		if TRAIN.has_point(pos):
			return Action.TRAIN
		return Action.GUIDE if BACK.has_point(pos) or GUIDE.has_point(pos) or MENU.has_point(pos) else NONE
	if GUIDE.has_point(pos):
		return Action.GUIDE
	if practice != null:
		if WALLET.has_point(pos):
			return Action.SKIP
		if ACTION.has_point(pos) and not shift.selected.is_empty():
			return Action.SEND
		return NONE
	if not choosing and (EXPRESS_RESULT if shift.finished() else EXPRESS_BADGE).has_point(pos):
		return Action.EXPRESS
	if WALLET.has_point(pos):
		return Action.WALLET
	if MENU.has_point(pos):
		return Action.MENU
	if choosing:
		if BACK.has_point(pos):
			return Action.WEEK if _in_race() else Action.MENU
		for i in Tab.size():
			if tab_rect(i).has_point(pos):
				return Action.TAB + i
		if tab == Tab.SHIFTS:
			for i in page_count():
				if page_rect(i).has_point(pos):
					return Action.PAGE + i
			for i in range(page * PER_PAGE, mini((page + 1) * PER_PAGE, Campaign.COUNT)):
				if i <= campaign.cleared and row_rect(i).has_point(pos):
					return Action.PICK + i
		elif tab == Tab.PUZZLE:
			if PUZZLE_HINT.has_point(pos) and not puzzle.solved():
				return Action.PAIR_HINT
			if PUZZLE_RESET.has_point(pos) and puzzle.moves > 0:
				return Action.PAIR_RESET
		elif tab == Tab.DEPOT:
			for i in Section.size():
				if section_rect(i).has_point(pos):
					return Action.SECTION + i
			if section == Section.STYLE:
				for i in Depot.DECOR.size():
					if decor_rect(i).has_point(pos) and pos.x >= 435:
						return Action.DECOR + i
			elif section == Section.MEDALS:
				for i in 2:
					if medal_page_rect(i).has_point(pos):
						return Action.BOOK + i
				for i in range(medal_page * MEDAL_PAGE, (medal_page + 1) * MEDAL_PAGE):
					if medal_rect(i).has_point(pos) and campaign.medal_ready(i):
						return Action.MEDAL + i
		elif tab == Tab.DAILY:
			if TODAY.has_point(pos):
				return Action.TODAY
			if WEEK.has_point(pos):
				return Action.WEEK
			if weekly:
				if course == NONE:
					for i in 3:
						if route_card(i).has_point(pos):
							return Action.RACE + i
				else:
					var route := campaign.economy.routes[course]
					if NAV_TIP.has_point(pos) and not route.solved():
						return Action.ROUTE_HINT
					if NAV_UNDO.has_point(pos) and not route.solved() and not route.history.is_empty():
						return Action.ROUTE_UNDO
					if NAV_RESET.has_point(pos) and not route.history.is_empty():
						return Action.ROUTE_RESET
				return NONE
			for i in 3:
				if task_rect(i).has_point(pos) and campaign.economy.ready(i):
					return Action.CLAIM + i
		else:
			for i in Economy.SHOP.size():
				var rect := offer_rect(i)
				if rect.has_point(pos) and pos.x >= 480:
					return Action.BUY + i
	elif shift.finished():
		if BONUS.has_point(pos) and not campaign.gold_theme and ads.available():
			return Action.BONUS
		if NEXT.has_point(pos):
			return Action.NEXT
		if AGAIN.has_point(pos):
			return Action.AGAIN
	elif HINT.has_point(pos) and shift.selected.is_empty():
		return Action.HINT
	elif UNDO.has_point(pos) and not shift.history.is_empty():
		return Action.UNDO
	elif ACTION.has_point(pos) and not shift.selected.is_empty():
		return Action.SEND
	return NONE


func _activate(action: int) -> void:
	_clear_effect()
	_refresh_day()
	picked = NONE
	if action != Action.ROUTE_HINT:
		tip = NONE
	if action != Action.PAIR_HINT:
		pair_hint.clear()
	if action != Action.HINT:
		advice.clear()
	if action not in [Action.SEND, Action.SOUNDS]:
		sound.play("tap")
	if action == Action.EXPRESS:
		collection = not collection
		return
	if action >= Action.THEME:
		if campaign.choose_theme(action - Action.THEME):
			_save()
		return
	if action >= Action.PAGE and action < Action.PICK:
		page = action - Action.PAGE
		return
	if action >= Action.BOOK and action < Action.PAGE:
		medal_page = action - Action.BOOK
		return
	if action >= Action.MEDAL and action < Action.BOOK:
		var reward := campaign.claim_medal(action - Action.MEDAL)
		if reward > 0:
			_effect(0.8, reward)
			_save()
		return
	if action >= Action.DECOR and action < Action.MEDAL:
		var balance := campaign.economy.coins
		if campaign.depot.decorate(action - Action.DECOR, campaign.economy):
			_effect(0.7, campaign.economy.coins - balance)
			_save()
		return
	if action >= Action.SECTION and action < Action.DECOR:
		section = (action - Action.SECTION) as Section
		return
	if action >= Action.BUY and action < Action.SECTION:
		if campaign.buy(action - Action.BUY):
			_effect(0.7, -Economy.SHOP[action - Action.BUY][2])
			_save()
		return
	if action >= Action.CLAIM and action < Action.BUY:
		var reward := campaign.economy.claim(action - Action.CLAIM)
		if reward > 0:
			_effect(0.8, reward)
			_save()
		return
	if action >= Action.RACE and action < Action.CLAIM:
		course = action - Action.RACE
		return
	if action >= Action.TAB and action < Action.RACE:
		tab = (action - Action.TAB) as Tab
		return
	match action:
		Action.TODAY, Action.WEEK:
			weekly = action == Action.WEEK
			course = NONE
			return
		Action.ROUTE_HINT, Action.ROUTE_UNDO, Action.ROUTE_RESET:
			if course == NONE:
				return
			var route := campaign.economy.routes[course]
			if action == Action.ROUTE_HINT:
				var path := route.path_to_goal()
				tip = int(path[0]) if not path.is_empty() and tip == NONE else NONE
				return
			if action == Action.ROUTE_RESET:
				route.reset()
			else:
				var from := route.state
				if route.undo():
					departure = from
					_effect(0.26)
		Action.PAIR_HINT:
			pair_hint = puzzle.suggest().duplicate() if pair_hint.is_empty() else []
			return
		Action.PAIR_RESET:
			puzzle.restart()
		Action.WALLET:
			choosing = true
			tab = Tab.STORE
			return
		Action.MUSIC, Action.SOUNDS:
			if action == Action.MUSIC:
				campaign.music = not campaign.music
			else:
				campaign.sounds = not campaign.sounds
			sound.configure(campaign.music, campaign.sounds)
			if action == Action.SOUNDS:
				sound.play("tap")
		Action.TRAIN:
			_train()
			return
		Action.SKIP:
			_end_training()
			return
		Action.GUIDE:
			helping = not helping
			return
		Action.HINT:
			if not advice.is_empty():
				advice.clear()
				return
			advice = shift.suggest()
			if not advice.is_empty():
				shift.hints += 1
		Action.UNDO:
			shift.undo()
		Action.BONUS:
			ads.request()
			return
		Action.MENU:
			choosing = not choosing
			page = floori(shift.level / float(PER_PAGE))
			tab = Tab.SHIFTS
			return
		Action.SEND:
			for slot in shift.selected:
				cargo.append([center(slot), shift.board[slot]])
			if practice != null:
				if practice.send():
					step += 1
					if step == LESSON.size():
						_end_training()
						sound.play("finish")
						congratulating = true
						print_debug("Warehouse training completed")
						_effect(1.3)
					else:
						sound.play("dispatch")
						_effect(0.84)
				return
			var points := campaign.express_points()
			if campaign.send():
				var total := campaign.express_points()
				for i in Campaign.THEMES.size():
					if points < Campaign.THEMES[i][1] and total >= Campaign.THEMES[i][1]:
						unlocked_theme = i
				sound.play("finish" if shift.finished() else "dispatch")
				if shift.charged():
					sound.play("reward")
				_effect(1.25 if shift.finished() or shift.charged() else 0.84, campaign.last_gain)
		Action.NEXT:
			if not campaign.select(shift.level + 1):
				page = floori(shift.level / float(PER_PAGE))
				tab = Tab.SHIFTS
				choosing = true
				return
		Action.AGAIN:
			shift.reset()
		_:
			campaign.select(action - Action.PICK)
			choosing = false
	_save()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_press(event.index, event.position - origin(), event.pressed, event.canceled)
	elif event is InputEventScreenDrag and event.index == pointer:
		_drag(event.position - origin())
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_press(MOUSE, event.position - origin(), event.pressed, event.canceled)
	elif event is InputEventMouseMotion and pointer == MOUSE:
		_drag(event.position - origin())


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		sound.pause_audio(true)
	elif what in [NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN]:
		sound.pause_audio(false)
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_MOUSE_EXIT, NOTIFICATION_APPLICATION_PAUSED]:
		_cancel()


func _drag(pos: Vector2) -> void:
	finger = pos
	queue_redraw()


func _play_pair(target: int) -> void:
	var from := held_box
	_refresh_day()
	if held_box == NONE:
		return
	if from == target:
		from = picked
		if not puzzle.can_swap(from, target):
			picked = NONE if picked == target else target
			return
	var reward := campaign.puzzle_move(from, target)
	if reward < 0:
		return
	picked = NONE
	swapping = [from, target]
	if reward == 0:
		sound.play("drop")
	_effect(1.0 if puzzle.solved() else 0.26, reward)
	_save()


func _in_race() -> bool:
	return choosing and not helping and tab == Tab.DAILY and weekly and course >= 0


func _drive(pos: Vector2) -> void:
	_refresh_day()
	if not _in_race():
		return
	var route := campaign.economy.routes[course]
	var delta := pos - press_origin
	if delta.length() < 30:
		delta = pos - waypoint(route.state)
		if delta.length() < 50 or minf(absf(delta.x), absf(delta.y)) > 56:
			return
	var direction := 1 if delta.x > 0 else 3
	if absf(delta.y) > absf(delta.x):
		direction = 2 if delta.y > 0 else 0
	var from := route.state
	var reward := campaign.economy.drive(course, direction)
	if reward < 0:
		sound.play("return")
		return
	_clear_effect()
	tip = NONE
	departure = from
	celebrating = route.solved()
	if reward == 0:
		sound.play("ready" if from < 25 and route.state >= 25 else "dispatch")
	_effect(1.25 if celebrating else 0.30, reward)
	_save()


func _press(id: int, pos: Vector2, down: bool, canceled: bool) -> void:
	if down and not canceled and pointer == NONE:
		if not audio_started:
			audio_started = true
			sound.configure(campaign.music, campaign.sounds)
		pressed_action = _action_at(pos)
		if pressed_action == NONE and _in_race():
			if not YARD.has_point(pos) or campaign.economy.routes[course].solved():
				return
			driving = true
			press_origin = pos
		elif pressed_action == NONE and choosing and tab == Tab.PUZZLE and not helping:
			if puzzle.solved():
				return
			held_box = puzzle_cell(pos)
			if held_box == NONE:
				return
			_clear_effect()
			pair_hint.clear()
		elif pressed_action == NONE:
			var slot := slot_at(pos)
			if collection or helping or choosing or shift.finished() or shift.item_at(slot) == Shift.EMPTY:
				return
			if practice != null and slot != LESSON[step][0]:
				return
			if slot == Shift.INTAKE and shift.intake_full():
				return
			_clear_effect()
			source = slot
			sound.play("lift")
		pointer = id
		_drag(pos)
	elif pointer == id and (not down or canceled):
		if not canceled:
			if pressed_action != NONE and _action_at(pos) == pressed_action:
				_activate(pressed_action)
			elif driving:
				_drive(pos)
			elif held_box != NONE:
				_play_pair(puzzle_cell(pos))
			elif source != NONE:
				landing = source
				drop_from = pos - Vector2(0, 34 if id != MOUSE else 0)
				dropped = slot_at(pos)
				var scanning := shift.needs_scan() and dropped == shift.scanner()
				var exchange := shift.can_swap(source, dropped)
				var guided := practice != null
				accepted = (not guided or dropped == LESSON[step][1]) and shift.move(source, dropped)
				if accepted:
					exchanged = source if exchange else NONE
					rotating = source == Shift.INTAKE and shift.layout.has("rotor")
					landing = shift.landing_slot(source, dropped)
					advice.clear()
					if guided:
						step += 1
						pulse = 0
					else:
						_save()
					sound.play("ready" if not shift.selected.is_empty() else ("scan" if scanning else "drop"))
				else:
					sound.play("return")
				_effect(0.38 if rotating or exchanged != NONE else 0.26)
		_cancel()


func _cancel() -> void:
	pointer = NONE
	driving = false
	held_box = NONE
	source = NONE
	pressed_action = NONE
	queue_redraw()


func _draw() -> void:
	background(campaign.gold_theme and campaign.theme == 0, Campaign.THEMES[campaign.theme])
	# Keep the play area centered on taller phones and wider tablets.
	draw_set_transform(origin())
	if not collection:
		_header()
	if save_failed:
		label_at("Не удалось сохранить прогресс", 0, 1272, 24, GOLD, 720)
	if collection:
		express_collection()
		_button(BACK, "Вернуться", true)
		return
	if helping:
		_guide()
		return
	if choosing:
		draw_hub()
		if _in_race():
			var route := campaign.economy.routes[course]
			drive_board(route, effect_time)
			_button(NAV_TIP, "Подсказка" if tip < 0 else "Скрыть", not route.solved())
			_button(NAV_UNDO, "Назад", not route.solved() and not route.history.is_empty())
			_button(NAV_RESET, "Заново", not route.history.is_empty())
			if celebrating:
				confetti(effect_time / effect_length)
		if tab == Tab.PUZZLE:
			var dragged := held_box if held_box != NONE and finger.distance_to(puzzle_center(held_box)) > 54 else NONE
			puzzle_boxes(minf(effect_time / 0.26, 1.0), dragged, finger)
			_button(PUZZLE_HINT, "Подсказка" if pair_hint.is_empty() else "Скрыть", not puzzle.solved())
			_button(PUZZLE_RESET, "Заново", puzzle.moves > 0)
			if puzzle.solved() and not swapping.is_empty():
				confetti(effect_time / effect_length)
		_button(BACK, "К рейсам" if _in_race() else "Вернуться", true)
		_overlay()
		return
	if shift.finished():
		_results()
		_overlay()
		return
	_ticket()
	_floor()
	_docks()
	_button(ACTION, "Отправить", not shift.selected.is_empty())
	_button(HINT, "Скрыть" if not advice.is_empty() else "Подсказка", practice == null and shift.selected.is_empty())
	_button(UNDO, "Назад · %d" % (shift.history.size() if practice == null else 0), practice == null and not shift.history.is_empty())
	for slot in Shift.SIZE + 2:
		var item := shift.item_at(slot)
		if slot == Shift.INTAKE and shift.intake_full():
			continue
		if item != Shift.EMPTY and slot != source and slot != landing and slot != exchanged:
			var at := center(slot)
			if rotating and slot in shift.layout.rotor:
				var previous: int = shift.layout.rotor[shift.layout.rotor.find(slot) - 1]
				at = center(previous).lerp(at, smoothstep(0.0, 0.38, effect_time))
			crate(item, at, slot in shift.selected)
	if landing != NONE:
		var t := minf(1, effect_time / effect_length)
		var dest := center(landing)
		var animated := drop_from.lerp(dest, 1.0 - pow(1.0 - t, 3.0))
		if exchanged != NONE:
			var start := center(exchanged)
			var progress := smoothstep(0.0, 1.0, t)
			var arc := start.direction_to(dest).orthogonal() * sin(progress * PI) * 55
			crate(shift.board[exchanged], dest.lerp(start, progress) + arc, exchanged in shift.selected)
			animated = start.lerp(dest, progress) - arc
		if rotating and dropped != landing:
			animated = center(dropped).lerp(dest, smoothstep(0.0, 1.0, t))
		if accepted:
			sparks(dest, t, MINT if landing in shift.selected else GOLD)
		animated.y -= 9 * absf(sin(t * TAU)) * (1 - t)
		crate(shift.item_at(landing), animated, landing in shift.selected)
	_marks()
	var dock := shift.dock()
	if dock != NONE and shift.selected.is_empty():
		var at := center(dock)
		panel(Rect2(at - Vector2(61, 61), Vector2(122, 122)), Color.TRANSPARENT, 18, GOLD, 6)
		var pin := at + Vector2(40, -40)
		draw_circle(pin, 24, INK)
		draw_circle(pin, 20, GOLD)
		if shift.dock_item() == NONE:
			star(pin, 17, INK)
		else:
			symbol(shift.dock_item(), pin, 0.46)
	if not advice.is_empty() and source == NONE:
		for i in 2:
			var at := center(advice[i])
			panel(Rect2(at - Vector2(60, 60), Vector2(120, 120)), Color.TRANSPARENT, 17,
					GOLD if i == 0 else MINT, 7)
		guide_arrow(center(advice[0]), center(advice[1]))
	if practice != null:
		_training_marks()
	if source != NONE:
		if shift.charged():
			for slot in Shift.SIZE:
				if shift.can_swap(source, slot):
					var marker := center(slot) + Vector2(-40, -40)
					draw_circle(marker, 19, INK)
					bolt(marker, GOLD, 0.8)
		var target := slot_at(finger)
		if shift.can_move(source, target) and (practice == null or target == LESSON[step][1]):
			panel(Rect2(center(target) - Vector2(59, 59), Vector2(118, 118)),
					Color(0.4, 1, 0.7, 0.2), 14, GOLD if shift.can_swap(source, target) else MINT, 6)
		crate(shift.item_at(source), finger - Vector2(0, 34 if pointer != MOUSE else 0))
	_overlay()


func _training_marks() -> void:
	var pair: Array = LESSON[step]
	var blink := 0.5 + 0.5 * sin(pulse * TAU / 1.6)
	if pair[0] == NONE:
		panel(ACTION.grow(6 + 4 * blink), Color.TRANSPARENT, 28, GOLD, 5)
		return
	var start := center(pair[0])
	var end := center(pair[1])
	for pos in [start, end]:
		panel(Rect2(pos - Vector2.ONE * 62, Vector2.ONE * 124).grow(4 * blink),
				Color.TRANSPARENT, 22, GOLD if pos == start else MINT, 6)
	if source == NONE and effect_length == 0:
		guide_arrow(start, end)
		var cursor := start.lerp(end, smoothstep(0.1, 1.4, pulse))
		draw_circle(cursor, 23, Color(1, 1, 1, 0.45))
		draw_circle(cursor, 15, PAPER)
		draw_circle(cursor, 9, INK)


func _marks() -> void:
	if not shift.selected.is_empty() or shift.level < 6:
		return
	var targets := shift.footprint()
	for slot in targets:
		if slot == shift.dock() or not (shift.stencil() or (shift.dual() and slot == targets.back())):
			continue
		var point := center(slot)
		var frame := Color("#6fe0ff")
		panel(Rect2(point - Vector2(60, 60), Vector2(120, 120)), Color.TRANSPARENT, 18, frame, 5)
		if shift.sorting() or shift.dual():
			var pin := point + Vector2(39, -39)
			draw_circle(pin, 24, INK)
			draw_circle(pin, 20, frame)
			if shift.sorting():
				symbol(shift.required_at(slot), pin, 0.46)
			else:
				star(pin, 17, INK)
	if shift.layout.has("rotor"):
		var ring: Array = shift.layout.rotor
		var hub := (center(ring[0]) + center(ring[2])) * 0.5
		draw_circle(hub, 28, INK)
		draw_arc(hub, 17, -PI * 0.95, PI * 0.62, 24, GOLD, 5, true)
		draw_colored_polygon(PackedVector2Array([hub + Vector2(-14, 14), hub + Vector2(0, 6), hub + Vector2(-3, 25)]), GOLD)
	if shift.needs_scan():
		var at := center(shift.scanner())
		var violet := Color("#e1a3ff")
		panel(Rect2(at - Vector2(60, 60), Vector2(120, 120)), Color(0.58, 0.21, 0.93, 0.15), 18, violet, 6)
		panel(Rect2(at + Vector2(-51, 11), Vector2(102, 36)), INK, 10)
		var nameplate := "СКАН"
		if shift.layout.has("seal"):
			nameplate = "2 / 2" if shift.scanned else "1 / 2"
		label_at(nameplate, at.x - 50, at.y + 38, 24, violet, 100)


func _overlay() -> void:
	if effect_length <= 0.0:
		return
	var t := clampf(effect_time / effect_length, 0, 1)
	if congratulating:
		panel(Rect2(88, 496, 544, 126), INK, 24, MINT, 3)
		label_at("Обучение пройдено!", 0, 572, 38, MINT, 720)
		confetti(t)
	if not cargo.is_empty():
		if shift.finished():
			confetti(t)
			if unlocked_theme >= 0:
				panel(Rect2(81, 249, 558, 62), INK, 18)
				label_at("Новая тема «%s»" % Campaign.THEMES[unlocked_theme][0], 81, 290, 26, GOLD, 558)
		else:
			var trail: Color = Campaign.THEMES[campaign.theme][4]
			dispatch_effect(cargo, t, Color("#27d8de") if campaign.depot.enabled[Depot.Decor.VAN] else trail, trail)
			if practice == null:
				express_toast(t)
	if gain != 0:
		var y := 202.0 - 76.0 * sin(t * PI * 0.5)
		panel(Rect2(430, y - 28, 147, 56), INK, 24, GOLD, 2)
		coin(Vector2(458, y), 17)
		label_at("%+d" % gain, 478, y + 10, 28, GOLD, 86)


func _header() -> void:
	if practice != null and not helping:
		panel(MENU, Color("#204659"), 22)
		label_at("Обучение    %d / 6" % (step + 1), 27, 65, 31, PAPER, 378)
		for i in LESSON.size():
			panel(Rect2(61 + 53 * i, 83, 44, 8), MINT if i <= step else INK, 4)
		hub_label(WALLET, "Пропустить", false)
		hub_label(GUIDE, "?", false)
		return
	panel(MENU, Color("#204659"), 22, MINT if campaign.depot.enabled[Depot.Decor.SIGN] else Color.TRANSPARENT, 3)
	draw_texture_rect(LOGO, Rect2(33, 25, 74, 74), false)
	label_at("Склад на смене", 111, 55, 27, PAPER)
	label_at("Смена %d / %d" % [shift.level + 1, Campaign.COUNT], 111, 91, 26, GOLD)
	for y in [49, 63, 77]:
		panel(Rect2(352, y, 35, 5), PAPER, 2)
	if available_reward() or available_medal():
		draw_circle(Vector2(389, 32), 12, Color("#ff7756"))
		draw_circle(Vector2(389, 32), 6, PAPER)
	panel(WALLET, INK, 22, Color("#477589"), 2)
	coin(Vector2(454, 49), 23)
	var balance := str(campaign.economy.coins)
	label_at(balance, 482, 60, 29 if balance.length() <= 5 else 16, GOLD, 104)
	label_at("МАГАЗИН", 417, 94, 20, MUTED, 176)
	panel(GUIDE, Color("#204659"), 22)
	label_at("?", 604, 79, 45, MINT, 90)


func _ticket() -> void:
	var need := shift.order()
	panel(Rect2(36, 132, 648, 201), INK.darkened(0.45), 24)
	panel(Rect2(36, 126, 648, 201), PAPER, 24)
	var orders := 2 if practice != null else 5
	label_at("ЗАКАЗ  %d / %d" % [shift.completed + 1, orders], 56, 165, 24, INK)
	for i in orders:
		var color := Color("#d6c9ac")
		if i < shift.completed:
			color = Color("#169373") if shift.express[i] else Color("#72909c")
		elif i == shift.completed:
			color = Color("#e8951c")
		panel(Rect2(58 + i * 31, 177, 24, 7), color, 3)
	if practice != null:
		label_at("Пробная сборка", 409, 172, 25, INK)
	else:
		express_badge()
		star(Vector2(515, 146), 14, Color("#df8d26"))
		label_at("%d / %d" % [shift.moves, shift.target_moves()], 532, 154, 21, INK, 136)
		coin(Vector2(515, 176), 13)
		label_at("+%d за заказ" % (Economy.ORDER_PAY + campaign.rank()), 532, 183, 19, INK, 136)
	draw_dashed_line(Vector2(56, 196), Vector2(664, 196), Color("#cdbf9e"), 3, 10)
	var types := need.size() - need.count(0)
	var part := 612.0 / types
	var left := 54.0
	for kind in need.size():
		if need[kind] == 0:
			continue
		var point := Vector2(left + part / 2 - (54 if types <= 3 else 21), 234)
		draw_circle(point, 30 if types <= 3 else 27, PAINT[kind])
		symbol(kind, point, 0.64 if types <= 3 else 0.58)
		if types <= 3:
			label_at(NAMES[kind], point.x + 38, 228, 21, INK)
			label_at("× %d" % need[kind], point.x + 38, 259, 28, INK)
		else:
			label_at("×%d" % need[kind], point.x + 30, 244, 26, INK)
		left += part
	if practice == null:
		next_ticket()
	else:
		label_at("Тренировка без подсчёта ходов", 0, 306, 23, INK, 720, false)


func _floor() -> void:
	var ready_to_send := not shift.selected.is_empty()
	var hint := "Соедините коробки сторонами"
	if practice != null:
		hint = LESSON[step][2]
	elif ready_to_send:
		hint = "Заказ собран! Можно отправлять"
		if shift.on_pace() and shift.completed < 4:
			hint = "Экспресс · Серия ×%d" % (shift.chain() + 1)
			if shift.chain() >= 1:
				hint += "  ·  Дальше обмен"
	elif not advice.is_empty():
		hint = "Перенесите коробку по стрелке"
	elif shift.can_swap(source, slot_at(finger)):
		hint = "Отпустите для обмена за один ход"
	elif shift.charged() and shift.moves == shift.order_start:
		hint = "Обмен! Перетащите коробку на другую"
	elif shift.needs_scan():
		hint = "Перенесите коробку на сканер"
		if shift.layout.has("seal"):
			hint = "Печать 2 · Займите вторую рамку" if shift.scanned else "Печать 1 · Займите первую рамку"
	elif shift.layout.has("rotor") and (shift.history.is_empty() or shift.moves <= 4):
		hint = "Приёмка вращает четыре клетки"
	elif shift.layout.has("mirror") and shift.completed % 2 == 1:
		hint = "Контур отражён · Сверьте рамки"
	elif shift.sorting():
		hint = "Сверьте товары со значками в рамках"
	elif shift.stencil():
		hint = "Заполните контур и золотую клетку"
	elif shift.dual():
		hint = "Соедините обе рамки в одном заказе"
	elif shift.dock_item() != NONE:
		hint = "В золотую рамку — " + NAMES[shift.dock_item()].to_lower()
	elif shift.dock() != NONE:
		hint = "Включите клетку со звездой в заказ"
	elif shift.intake_full():
		hint = "Используйте запас для перестановки"
	elif shift.level > 0 and shift.cursor == 0 and shift.completed == 0:
		hint = "Полосатые клетки закрыты"
	elif (shift.level == 0 and shift.cursor == 0 and shift.board[6] == Shift.Item.SHOES
			and shift.board[7] == Shift.Item.CUP):
		hint = "Перетащите обувь с приёмки"
	label_at(hint, 0, 365, 26 if practice != null else 30, MINT if ready_to_send else MUTED, 720, false)
	panel(Rect2(26, 390, 668, 535), Color("#091c29"), 27)
	panel(Rect2(26, 377, 668, 538), Color("#416275"), 27, Color("#587c8a"), 3)
	for slot in Shift.SIZE:
		var pos := center(slot)
		var rect := Rect2(pos - Vector2(59, 59), Vector2(118, 118))
		if slot in shift.layout.blocked:
			panel(rect, INK, 14)
			for offset in [-32, 32]:
				for i in 5:
					var v := pos + Vector2(-32 + 16 * i, offset)
					draw_line(v + Vector2(-6, 10), v + Vector2(6, -10), GOLD, 9, true)
			label_at("×", pos.x - 59, pos.y + 13, 42, MUTED, 118)
			continue
		var rotor: bool = slot in shift.layout.get("rotor", [])
		panel(rect, Color("#594931") if rotor else Color("#173244"), 15, GOLD if rotor else Color("#132b3b"), 3)
		panel(Rect2(pos - Vector2(51, 51), Vector2(102, 7)), Color("#102936"), 4)
		panel(Rect2(pos + Vector2(-46, 45), Vector2(92, 4)), Color("#28495b"), 2)
		draw_line(pos - Vector2(9, 0), pos + Vector2(9, 0), Color("#305163"), 4)
		draw_line(pos - Vector2(0, 9), pos + Vector2(0, 9), Color("#305163"), 4)
	if campaign.depot.enabled[Depot.Decor.LIGHTS]:
		for y in [388, 904]:
			lights(222, y, 7, 46)
	for y in [389, 903]:
		for side in [64, 548]:
			for i in 7:
				var p := Vector2(side + 17 * i, y)
				draw_line(p - Vector2(4, -5), p + Vector2(4, -5), GOLD, 8, true)


func _docks() -> void:
	label_at("ПРИЁМКА", 30, 960, 27, GOLD, 300)
	label_at("ЗАПАС", 390, 960, 27, MUTED, 300)
	panel(Rect2(36, 972, 288, 127), Color("#081d2b"), 18)
	for i in 10:
		panel(Rect2(47 + 27 * i, 981, 20, 108), Color("#2a4b60"), 10)
		panel(Rect2(50 + 27 * i, 991, 4, 88), Color("#406177"), 2)
		for y in [988, 1082]:
			draw_circle(Vector2(57 + i * 27, y), 4, Color("#6a8a99"))
	for x in [75, 268]:
		for i in 2:
			var point := Vector2(x + i * 13, 1035)
			draw_polyline(PackedVector2Array([point + Vector2(-6, -11), point + Vector2(4, 0),
					point + Vector2(-6, 11)]), Color("#7592a2"), 4, true)
	if shift.item_at(Shift.INTAKE) == Shift.EMPTY or shift.intake_full():
		panel(Rect2(99, 1002, 162, 58), INK, 15)
		label_at("Пауза" if shift.intake_full() else "Пусто", 99, 1042, 29, MUTED, 162)
	for offset in campaign.preview_count():
		var index := shift.cursor + offset + 1
		if index < shift.layout.queue.size():
			var pos := Vector2(360, 1035 + (offset - (campaign.preview_count() - 1) / 2.0) * 47)
			if offset == 0:
				label_at("ДАЛЕЕ", 312, 957, 20, MUTED, 96)
			draw_circle(pos, 22, PAINT[shift.layout.queue[index]])
			symbol(shift.layout.queue[index], pos, 0.49)
	panel(Rect2(396, 972, 288, 127), Color("#183748"), 18, Color("#446777"), 3)
	for x in [445, 635]:
		for y in [997, 1073]:
			var p := Vector2(x, y)
			draw_line(p, p + Vector2(signf(540 - x) * 22, 0), MUTED, 4)
			draw_line(p, p + Vector2(0, signf(1035 - y) * 18), MUTED, 4)
	label_at("+", 396, 1050, 48, MUTED, 288)
	if campaign.depot.enabled[Depot.Decor.PLANTS]:
		for x in [71, 649]:
			draw_set_transform(origin() + Vector2(x, 960), 0, Vector2.ONE * 0.52)
			shrub(0, 0)
		draw_set_transform(origin())


func _button(rect: Rect2, caption: String, enabled: bool) -> void:
	var face := MINT if enabled else Color("#375566")
	if rect in [HINT, PUZZLE_HINT, NAV_TIP] and enabled:
		face = GOLD
	elif rect == UNDO and enabled:
		face = Color("#84d8fa")
	if rect == AGAIN:
		face = GOLD
	var text_color := INK if enabled else Color("#aec4cd")
	var pushed := pressed_action != NONE and rect.has_point(finger)
	panel(Rect2(rect.position + Vector2(0, 8), rect.size), face.darkened(0.45), 24)
	if pushed:
		rect.position.y += 6
	panel(rect, face, 24)
	var pixels := 38
	if rect in [NAV_TIP, NAV_UNDO, NAV_RESET]:
		pixels = 28
	elif rect.size == HINT.size:
		pixels = 26
	elif rect.size == ACTION.size or rect.size == BONUS.size or rect.size == PUZZLE_HINT.size:
		pixels = 32
	label_at(caption, rect.position.x, rect.get_center().y + pixels * 0.34, pixels, text_color, rect.size.x)


func _results() -> void:
	var final := shift.level == Campaign.COUNT - 1
	panel(Rect2(48, 202, 624, 830), PAPER, 36)
	express_result()
	for i in 3:
		var progress := smoothstep(0.0, 0.34, effect_time - i * 0.14) if not cargo.is_empty() else 1.0
		var radius := 64 * (0.1 + 0.9 * progress + 0.23 * sin(progress * PI))
		star(Vector2(234 + i * 126, 337 if i == 1 else 359), radius, Color("#ed9e22") if i < shift.stars() else Color("#d6c6a9"))
	label_at("Все смены пройдены!" if final else "Смена завершена!", 0, 478, 47, INK, 720)
	label_at("Заказы 5 / 5     Ходы %d / %d" % [shift.moves, shift.target_moves()], 0, 545, 33, INK, 720)
	label_at("Подсказок: %d     Звёзд: %d из 3" % [shift.hints, campaign.best[shift.level]], 0, 590, 28, INK, 720, false)
	var record := campaign.fewest[shift.level]
	var caption := "Рекорд по ходам · %d" % record
	if campaign.previous_record > record:
		caption = "Новый рекорд!   %d → %d" % [campaign.previous_record, record]
	panel(Rect2(113, 609, 494, 59), Color("#bdeed7"), 20)
	label_at(caption, 113, 649, 27, INK, 494)
	var news := ["Видна следующая коробка", "Можно отменить два хода",
			"Видны две следующие коробки", "Можно отменить три хода"]
	var progress_text := "Дальше — " + str(Shift.LEVELS[shift.level + 1].title) if not final else "Соберите все 102 звезды"
	if shift.level < news.size():
		progress_text = news[shift.level]
	if final and campaign.best.count(3) == Campaign.COUNT:
		progress_text = "Все 102 звезды собраны!"
	label_at(progress_text, 0, 715, 28, INK, 720)
	_button(NEXT, "Выбрать смену" if final else "Дальше", true)
	_button(AGAIN, "Заново", true)
	if not campaign.gold_theme and ads.available():
		_button(BONUS, "Реклама за новую тему", true)



func _guide() -> void:
	panel(Rect2(36, 140, 648, 708), PAPER, 28)
	label_at("Как играть", 0, 195, 37, INK, 720)
	var lines := [
		["Сборка", "Соедините коробки сторонами.", "Рамки и их значки входят в заказ."],
		["Ходы", "Лишнюю коробку перенесите в запас.", "«Назад» отменяет ход до отправки."],
		["Особые клетки", "Заполните выделенный контур.", "На «СКАН» положите любую коробку."],
		["Задания и магазин", "В меню смен есть задания на день.", "Нажмите на монеты для покупок."],
		["Три звезды", "За смену, за цель по ходам и за игру", "без подсказок — по одной звезде."],
	]
	if not choosing and shift.level >= 24:
		lines = [
			["Две печати", "Положите коробку на 1, затем на 2.", "Можно использовать разные коробки."],
			["Отражение", "После отправки контур меняет", "сторону. Сверяйте адреса заново."],
			["Платформа", "Любой ход с приёмки вращает", "четыре клетки по часовой стрелке."],
			["Перестановки", "Переносы с поля и из запаса", "не поворачивают платформу."],
			["Отмена", "Кнопка «Назад» вернёт и коробки,", "и отметки сканеров."],
		]
	elif choosing and tab == Tab.DAILY and weekly:
		lines = [
			["Доставка", "Остановитесь на жёлтой коробке,", "затем у зелёного склада."],
			["Движение", "Проведите пальцем в сторону или", "нажмите клетку в ряду фургона."],
			["Остановки", "Фургон едет до края или преграды.", "Если проехали мимо, груз останется."],
			["Рекорд", "За минимум ходов ещё 10 монет.", "Подсказки и отмена бесплатны."],
			["Кубок", "Завершите все три рейса за неделю.", "Новые маршруты каждый понедельник."],
		]
	elif choosing and tab == Tab.DEPOT:
		lines = [
			["Развитие", "Проходите новые смены. С каждым", "уровнем заказ приносит на 1 больше."],
			["Декор", "Нажмите «Купить» для установки.", "Повторная установка бесплатна."],
			["Достижения", "Заберите монеты за каждую цель.", "Награды не сгорают в полночь."],
			["Товары", "С 17-й смены появится техника,", "с 19-й — цветы, с 21-й — подарки."],
			["Пазл дня", "Все новые товары можно увидеть", "в пазле уже сейчас."],
		]
	elif choosing and tab == Tab.PUZZLE:
		lines = [
			["Сортировка", "Соберите под каждым значком", "три коробки с таким же товаром."],
			["Обмен", "Коснитесь двух соседей по стороне", "или перетащите одного на другого."],
			["Подсказка", "Стрелка покажет лучший обмен.", "За подсказку нет штрафа."],
			["Награды", "За решение вы получите 20 монет.", "Уложитесь в минимум ещё за 10."],
			["Серия", "Решайте пазл каждый день.", "В полночь появится новая задача."],
		]
	for i in lines.size():
		var y := 243 + i * 122
		label_at(lines[i][0], 70, y, 29, INK)
		label_at(lines[i][1], 70, y + 36, 26, INK, 0, false)
		label_at(lines[i][2], 70, y + 69, 26, INK, 0, false)
	hub_label(MUSIC, "Музыка · " + ("вкл" if campaign.music else "выкл"), campaign.music)
	hub_label(SOUNDS, "Звуки · " + ("вкл" if campaign.sounds else "выкл"), campaign.sounds)
	hub_label(TRAIN, "Повторить обучение", false)
	_button(BACK, "Вернуться", true)
