extends "res://game/packing_view.gd"
const NAMES := ["Обувь", "Посуда", "Книги", "Техника", "Цветы", "Подарки"]
const SLOT := 132


func pitch() -> float:
	return minf(660.0 / shift.dimensions.x, 528.0 / shift.dimensions.y)


func _grid_origin() -> Vector2:
	return Vector2(360,646) - Vector2(shift.dimensions) * pitch() * 0.5


func _scale_at(slot: int) -> float:
	return 1.0 if slot >= Shift.INTAKE else pitch() / SLOT


func _local_cell(slot: int) -> Vector2:
	draw_set_transform(origin() + center(slot), 0, Vector2.ONE * _scale_at(slot))
	return Vector2.ZERO


func _piece(at: Vector2, offsets: Array, goods: Array, spacing: float, centered: bool) -> void:
	var bounds := Rect2(Vector2.ZERO, Vector2.ZERO)
	for offset in offsets:
		bounds = bounds.expand(Vector2(offset))
	if centered:
		spacing = minf(236.0 / (bounds.size.x + 1), 116.0 / (bounds.size.y + 1))
		at -= bounds.get_center() * spacing
	for i in offsets.size():
		var point := at + Vector2(offsets[i]) * spacing
		draw_set_transform(origin() + point, 0, Vector2.ONE * spacing / SLOT)
		panel(Rect2(-66,-66,132,132), GOLD, 13)
		if i == 0:
			panel(Rect2(-65,-65,130,130), MINT, 13)
		crate(goods[i], Vector2.ZERO)
	draw_set_transform(origin())


func _intake_goods() -> Array:
	return shift.layout.queue.slice(shift.cursor, shift.cursor + shift.bundle.size())


const INTAKE_CENTER := Vector2(180, 1031)
const RESERVE_CENTER := Vector2(540, 1031)
const ACTION := Rect2(220, 1143, 280, 100)
const NEXT := Rect2(100, 746, 520, 100)
const AGAIN := Rect2(48, 873, 203, 86)
const VISIT := Rect2(265, 873, 407, 86)
const DAILY_LINK := Rect2(48, 986, 305, 126)
const CUP_LINK := Rect2(367, 986, 305, 126)
const MENU := Rect2(27, 13, 378, 100)
const BACK := Rect2(72, 1100, 576, 100)
const HINT := Rect2(36, 1143, 172, 100)
const UNDO := Rect2(512, 1143, 172, 100)
const GUIDE := Rect2(604, 14, 90, 96)
const BONUS := Rect2(100, 1136, 520, 92)
const MUSIC := Rect2(42, 870, 310, 84)
const SOUNDS := Rect2(368, 870, 310, 84)
const TRAIN := Rect2(42, 969, 310, 91)
const VIBRATION := Rect2(368, 969, 310, 91)
var tilt := 0.0
var ambient := Timer.new()
const LESSON := [
	[Shift.INTAKE, 5, "Перетащите обувь к такой же коробке"],
	[-1, -1, "Есть три соседние коробки. Отправьте их"],
	[15, 12, "Перенесите чашку к книгам"],
	[Shift.INTAKE, 14, "Добавьте книги с приёмки"],
	[-1, -1, "Заказ готов. Нажмите «Отправить»"],
]
var sound := preload("res://game/sound.gd").new()
var audio_started := false
var mixing := false
const MOTION := Rect2(42,950,310,95)
const PARTICLES := Rect2(368,950,310,95)
var last_back := -5000
var paused_at := 0.0
const MIX := Rect2(429,151,233,73)
var step := 0
var congratulating := false
var new_record_gift := false
var new_card := ""
var pulse := 0.0
var rotating := false
var exchanged := -1
var dropped := -1
var accepted := false
enum Action { HAPTICS = 350, GUIDE = 0, MENU, SEND, NEXT, AGAIN, HINT, UNDO, BONUS,
	WALLET, MUSIC, SOUNDS, TRAIN, SKIP, PAIR_HINT, PAIR_RESET,
	TODAY, WEEK, ROUTE_HINT, ROUTE_UNDO, ROUTE_RESET,
	VISIT = 207, DAILY_LINK, CUP_LINK, CAT_BOOK, PET_CAT, INK_PICK,
	TAB = 20, RACE = 26, CLAIM = 30, BUY = 40, SECTION = 50, DECOR = 60,
	MEDAL = 70, BOOK = 80, PAGE = 82, PICK = 100, EXPRESS = 200, THEME = 201 }
const NONE := -1
const MOUSE := -2

var advice: Array[int] = []
var first_tip: Array[int] = []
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
	get_tree().quit_on_go_back = false
	ads.changed.connect(queue_redraw)
	ads.earned.connect(_bonus)
	if ProjectSettings.get_setting("warehouse/ads/enabled", false) and Engine.has_singleton("WarehouseAds"):
		ads.attach(Engine.get_singleton("WarehouseAds"))
	if not save_path.is_empty() and campaign.load_progress(save_path):
		if not campaign.loading.is_empty() and not shift.selected.is_empty() and Packing.required(shift.level,shift.completed):
			open_truck()
			if not loadout.resume(campaign.loading):
				open_truck()
		react(1, "С возвращением!")
		print_debug("Warehouse restored: shift=%d completed=%d cursor=%d" % [
				shift.level + 1, shift.completed, shift.cursor])
	print_debug("Warehouse wallet: coins=%d history=%d claimed=%d" % [
			campaign.economy.coins, int(campaign.economy.owned[0]), int(campaign.economy.claimed[0])])
	print_debug("Warehouse puzzle: solved=%d streak=%d" % [int(puzzle.solved()), puzzle.streak])
	print_debug("Warehouse depot: level=%d lights=%d medal=%d" % [
			campaign.rank() + 1, int(campaign.depot.enabled[0]), int(campaign.depot.claimed[0])])
	add_child(sound)
	sound.levels = campaign.levels
	sound.configure(false, false)
	print_debug("Warehouse sound: music=%d effects=%d" % [int(campaign.music), int(campaign.sounds)])
	set_process(false)
	if _first_order():
		react(1,"Привет! Я Скотч.")
		first_tip = shift.suggest()
		set_process(true)
	clock.wait_time = 5.0
	clock.timeout.connect(_refresh_day)
	add_child(clock)
	clock.start()
	add_child(ambient)
	ambient.timeout.connect(_animate_space)
	ambient.start(0.08)
	print_debug("Warehouse cup: wins=%d cups=%d first=%d record=%d" % [
			campaign.economy.victories(), campaign.economy.cups,
			campaign.economy.routes[0].best, campaign.fewest[0]])
	print_debug("Warehouse express: points=%d theme=%d chain=%d used=%d" % [
			campaign.express_points(), campaign.theme, shift.chain(), int(shift.swap_used)])
	print_debug("Warehouse stars: first=%d trained=%d" % [campaign.best[0], int(campaign.trained)])
	print_debug("Scotch: prints=%d ink=%d" % [campaign.prints_total(), campaign.ink])
	print_debug("Warehouse ready")
	if OS.has_feature("android") and OS.is_debug_build():
		clock.timeout.connect(_profile)


func _first_order() -> bool:
	return practice == null and not campaign.trained and not save_path.is_empty() \
			and campaign.cleared == 0 and shift.completed == 0


func _train() -> void:
	choosing = false
	helping = false
	practice = Shift.new()
	step = 0
	pulse = 0.0
	advice.clear()
	set_process(true)


func _end_training() -> void:
	if practice == null:
		campaign.trained = true
	practice = null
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
	effect_length = minf(0.13,seconds) if campaign.reduced else seconds
	effect_time = 0.0
	gain = coins
	if coins != 0 and cargo.is_empty():
		sound.play("reward")
	set_process(true)


func _clear_effect() -> void:
	stamped = false
	petting = false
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
	set_process(not album and (practice != null or (_first_order() and not choosing and not helping)))


func _process(delta: float) -> void:
	pulse = 0.0 if campaign.reduced else fmod(pulse + delta, 1.6)
	effect_time += delta
	if effect_length <= 0 and (campaign.reduced or idle > 22):
		set_process(false)
	if effect_length > 0 and effect_time >= effect_length:
		_clear_effect()
	queue_redraw()


func _animate_space() -> void:
	var now := Time.get_ticks_msec() * 0.001
	idle = now - last_touch
	if idle >= 11 and idle < 11.15 and not album and not choosing and not helping:
		react(7, "Эта коробка подозрительно шуршит…")
	world_time = now
	decor_time = 0.0 if campaign.reduced else now
	if audio_started:
		var tune := 1 if home or album or diary else 2 if playing or _in_race() else 4 if shift.finished() else 3 if shift.level >= 30 and shift.level < 40 else 0
		sound.transition(tune)
	ambient.wait_time = 0.5 if idle > 22 or campaign.reduced else 0.08
	if OS.has_feature("android"):
		Engine.max_fps = 15 if idle > 22 and pointer == NONE and not playing else 60
	if source != NONE:
		tilt *= 0.48
	if playing and world_time >= deadline:
		close_bonus()
		react(0,"Вернёмся к заказу",true)
		_cancel()
	if playing or home or (choosing and tab == Tab.DEPOT) or album or (not choosing and not collection and not helping):
		queue_redraw()


func _buzz() -> void:
	if campaign.haptics and OS.has_feature("android"):
		Input.vibrate_handheld(16)


func _bonus() -> void:
	campaign.gold_theme = true
	_save()
	queue_redraw()


func _save() -> void:
	campaign.loading = loadout.snapshot() if loading_truck else {}
	if not save_path.is_empty():
		save_failed = not campaign.save_progress(save_path)
		if save_failed:
			push_warning("Не удалось сохранить прогресс")


func center(slot: int) -> Vector2:
	if slot == Shift.INTAKE:
		return INTAKE_CENTER
	if slot == Shift.RESERVE:
		return RESERVE_CENTER
	return _grid_origin() + (Vector2(Shift.positions[slot]) + Vector2.ONE * 0.5) * pitch()


func slot_at(pos: Vector2) -> int:
	# Accept the rim of the board and snap to the nearest edge cell.
	if Rect2(_grid_origin(), Vector2(shift.dimensions) * pitch()).grow(5).has_point(pos):
		var grid := Vector2i(((pos - _grid_origin()) / pitch()).floor())
		return Shift.indices[grid.clamp(Vector2i.ZERO, shift.dimensions - Vector2i.ONE)]
	for slot in [Shift.INTAKE, Shift.RESERVE]:
		var half := Vector2(143, 78)
		if Rect2(center(slot) - half, 2 * half).has_point(pos):
			return slot
	return NONE


const RUN_OK := Rect2(86,804,548,95)
const RUN_ALT := Rect2(86,924,548,87)
const RUN_BADGE := Rect2(218,128,272,66)
const WAVE_NAMES := ["Передышка","Разгон","Поток","Час пик","Финал волны"]
var run_sheet := false


func _offer_priority() -> bool:
	return campaign.current == campaign.cleared and shift.can_expedite()


func _run_visible() -> bool:
	return not (choosing or helping or loading_truck or diary or playing or home or album or collection) and practice == null and shift.route_cost > 0


func _run_badge() -> void:
	var left := maxi(0,shift.remaining())
	var color := PAINT[0] if left <= 3 else GOLD if shift.priority else MINT
	panel(RUN_BADGE,INK,16)
	bolt(Vector2(241,159),color,0.86)
	label_at("Энергия",260,154,21,PAPER,103)
	label_at("%d / %d" % [left,shift.energy_limit()],361,154,22,color,124)
	var detail: String = Shift.RULES[shift.tariff()] + (" −1" if shift.tariff() == 0 else " −2")
	if shift.charged():
		detail += " · Обмен"
	label_at(detail,236,177,17,PAPER,239)
	panel(Rect2(234,182,240,6),Color("#38566b"),3)
	if left > 0:
		panel(Rect2(234,182,maxf(5,240.0*left/shift.energy_limit()),6),color,3)


func _run_strip() -> void:
	panel(INVITE, INK, 16)
	for i in 5:
		var h := 9 + i*6
		panel(Rect2(69+i*12,313-h,8,h), GOLD if i <= shift.wave_step() else Color("#375566"),3)
	if shift.level == 3 and shift.completed == 1:
		label_at("Успейте собрать до разрядки   ›",138,305,23,GOLD,518)
	elif _offer_priority():
		label_at("Рискнуть ради +%d монет?   ›" % Campaign.PRIORITY_PAY,141,305,24,GOLD,510)
	else:
		var name: String = "Срочный рейс" if shift.priority else WAVE_NAMES[shift.wave_step()]
		var price := 1 if shift.tariff() == Shift.Tariff.STANDARD else 2
		label_at("%s   ·   %s −%d   ›" % [name,Shift.RULES[shift.tariff()],price],135,305,23,PAPER,518)


func _run_dialog() -> void:
	var failed := shift.lost()
	var accent := PAINT[0] if failed else GOLD if shift.priority else MINT
	draw_rect(Rect2(0,0,720,1280),Color(0.01,0.05,0.10,0.84))
	panel(Rect2(42,220,636,842),Color("#15374a"),32,accent,4)
	panel(Rect2(75,253,570,80),INK,24)
	truck(Vector2(132,294),accent,INK)
	label_at("СМЕНА %d    /    ЗАКАЗ %d ИЗ 5" % [shift.level+1,shift.completed+1],178,302,26,PAPER,442)
	var title: String = "Фургон уехал" if failed else WAVE_NAMES[shift.wave_step()]
	label_at(title,64,406,46,accent,592)
	if failed:
		label_at("Энергия закончилась до отправки.",65,470,29,PAPER,590)
		label_at("Собранные заказы и монеты сохранены.",65,516,25,MUTED,590)
		panel(Rect2(77,562,566,193),INK,24)
		label_at("Совет Скотча",95,615,28,GOLD,530)
		label_at(Shift.TACTICS[shift.tariff()],88,665,25,PAPER,544)
		var next_limit := shift.normal_limit(shift.retries + 1)
		var retry_text := "Без премии  ·  Энергия %d" if shift.priority else "Энергия на повтор  ·  %d"
		label_at(retry_text % next_limit,88,719,24,MINT,544)
		_button(RUN_OK,"Повторить заказ",true)
		_button(RUN_ALT,"К списку смен",true)
		return
	label_at("Перенос стоит 1 ед. энергии.",70,467,29,PAPER,580)
	label_at("Поворот и разделение бесплатны.",70,510,25,MUTED,580)
	label_at("Фигура с приёмки на +3 даёт заряд." if shift.pad_slot != NONE and not shift.boosted else "На последнем ходу ещё можно выиграть.",70,553,25,MUTED,580)
	var details := ["Все переносы стоят одинаково.", "Цель вне зоны или в запасе стоит 2.",
			"Перенос с приёмки стоит 2.", "Перенос с поля стоит 2.", "Одиночная коробка стоит 2."]
	label_at(details[shift.tariff()],65,609,27,GOLD,590)
	if _offer_priority():
		label_at("Срочный рейс даст +%d монет." % Campaign.PRIORITY_PAY,75,678,27,PAPER,570)
		label_at("Одна попытка с запасом %d вместо %d." % [shift.route_cost,shift.energy_limit()],75,727,24,MUTED,570)
		_button(RUN_OK,"Принять вызов",true)
		_button(RUN_ALT,"Обычный рейс",true)
	else:
		label_at(Shift.TACTICS[shift.tariff()],76,675,25,PAPER,568)
		label_at("Экспресс  %d / %d   ·   Серия  ×%d" % [shift.moves-shift.order_start,shift.express_limit(),shift.chain()],75,726,25,MINT,570)
		_button(RUN_OK,"Продолжить",true)
		_button(RUN_ALT,"Темы склада",true)


func _action_at(pos: Vector2) -> int:
	if _run_visible():
		if run_sheet or shift.lost():
			if RUN_OK.has_point(pos):
				return 741
			if RUN_ALT.has_point(pos):
				return 742
			return NONE
		if RUN_BADGE.has_point(pos) or (not invitation() and INVITE.has_point(pos)):
			return 740
	if loading_truck:
		return pack_action(pos)
	if diary:
		if BACK.has_point(pos):
			return 500
		if book:
			if LEFT.has_point(pos):
				return 501
			if RIGHT.has_point(pos):
				return 502
			if viewed >= 0:
				return 503
			for i in 9:
				if card_rect(i).has_point(pos) and required_shift(i) <= campaign.cleared:
					return 510+i
		elif CLAIM_GIFT.has_point(pos):
			return 504
		elif OPEN_BOOK.has_point(pos):
			return 505
		elif CLAIM_TASK.has_point(pos):
			return 506
		return NONE
	if playing:
		if EXIT_GAME.has_point(pos):
			return 401
		if mode in [0,4] and Rect2(204,319,312,62).has_point(pos):
			return 402
		for i in 16:
			if cell(i).has_point(pos):
				return 410+i
		return NONE
	if not choosing and not helping and not album and not collection and invitation() and INVITE.has_point(pos):
		return 400
	if home:
		if BACK.has_point(pos):
			return 310
		if ROOM.has_point(pos):
			return 311
		for i in 9:
			if category(i).has_point(pos):
				return 320+i
		for i in 3:
			if offer(i).has_point(pos):
				return 330+i
		return NONE
	if album:
		if BACK.has_point(pos):
			return Action.CAT_BOOK
		if PET.has_point(pos):
			return Action.PET_CAT
		for i in Campaign.INKS.size():
			if ink_rect(i).has_point(pos) and campaign.prints_total() >= Campaign.INKS[i][1]:
				return Action.INK_PICK + i
		return NONE
	if not collection and not helping and practice == null and not choosing and PORTRAIT.has_point(pos):
		return Action.CAT_BOOK
	if collection:
		if BACK.has_point(pos):
			return Action.EXPRESS
		for i in Campaign.THEMES.size():
			if theme_rect(i).has_point(pos) and campaign.express_points() >= Campaign.THEMES[i][1]:
				return Action.THEME + i
		return NONE
	if helping:
		if mixing:
			if MOTION.has_point(pos):
				return 601
			if PARTICLES.has_point(pos):
				return 602
			if BACK.has_point(pos) or GUIDE.has_point(pos):
				return 600
			for i in 3:
				for k in 6:
					if volume_button(i,k).has_point(pos):
						return 610+i*6+k
			return NONE
		if MIX.has_point(pos):
			return 600
		if MUSIC.has_point(pos):
			return Action.MUSIC
		if SOUNDS.has_point(pos):
			return Action.SOUNDS
		if VIBRATION.has_point(pos):
			return Action.HAPTICS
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
	if _first_order() and not choosing:
		if WALLET.has_point(pos):
			return Action.SKIP
		if HINT.has_point(pos):
			return NONE
	if not choosing and not _first_order() and (EXPRESS_RESULT if shift.finished() else EXPRESS_BADGE).has_point(pos):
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
			if section != Section.MEDALS and HOME_DOOR.has_point(pos):
				return 310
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
			if not weekly and Rect2(59,1000,602,78).has_point(pos):
				return 500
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
		if DAILY_LINK.has_point(pos):
			return Action.DAILY_LINK
		if CUP_LINK.has_point(pos):
			return Action.CUP_LINK
		if VISIT.has_point(pos):
			return Action.VISIT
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
		if Packing.required(shift.level,shift.completed):
			return 730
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
	if action in [740,741,742]:
		run_sheet = action == 740
		if action == 740:
			return
		if shift.lost():
			if action == 741:
				shift.retry()
				react(1,"Попробуем ещё раз!")
			else:
				choosing = true
				page = floori(shift.level / float(PER_PAGE))
				tab = Tab.SHIFTS
		elif _offer_priority():
			if action == 741:
				shift.priority = true
				sound.play("horn")
		elif action == 742:
			collection = true
		_save()
		return
	if action == 730:
		open_truck()
		sound.play("horn")
		_save()
		return
	if action >= 700:
		if action == 721 and loadout.done():
			loading_truck = false
			_activate(Action.SEND)
			return
		change_load(action)
		sound.play("return" if loadout.message else "tape" if action==701 else "drop")
		_save()
		return
	if action in [601,602]:
		if action == 601:
			campaign.reduced = not campaign.reduced
		else:
			campaign.effects = not campaign.effects
		_save()
		sound.play("tap")
		return
	if action == 600:
		mixing = not mixing
		sound.play("tap")
		return
	if action >= 610:
		var channel := floori((action-610)/6.0)
		campaign.levels[channel] = (action-610)%6*20
		sound.configure(campaign.music,campaign.sounds)
		sound.play("meow" if channel==2 else "tap")
		_save()
		return
	if action >= 500:
		var j := campaign.journal
		match action:
			500:
				if viewed >= 0:
					viewed = -1
				elif book:
					book = false
				else:
					diary = not diary
			501,502:
				spread = (spread + (1 if action==502 else 6))%7
				viewed = -1
			503: viewed = -1
			504:
				if j.claim(campaign,campaign.economy.day):
					_save()
					sound.play("reward")
					return
			505: book = true
			506:
				if j.quest_day == campaign.economy.day and j.score >= j.goal(j.quest_day) and not j.paid:
					j.paid = true
					campaign.economy.coins += 35
					_save()
					sound.play("reward")
					return
				elif campaign.economy.day%8 in [2,5] and (j.quest_day!=campaign.economy.day or not j.paid):
					diary = false
					start_game(1 if campaign.economy.day%8==2 else 4)
			_: viewed = action-510
		sound.play("tap")
		return
	if action >= 400:
		if action == 400:
			start_game()
		elif action == 401:
			close_bonus()
		elif action == 402:
			if mode==4:
				grid = [5,9,8,1,2]
				kitten_slot = 0
			opened.clear()
			notice = ""
		elif pick_cell(action-410):
			close_bonus()
			if from_calendar:
				campaign.journal.track(campaign,2 if mode==1 else 5)
				_save()
				sound.play("reward")
				return
			if shift.level not in campaign.helped:
				campaign.helped.append(shift.level)
				campaign.journal.track(campaign,5)
				if mode == 1:
					campaign.journal.track(campaign,2)
				campaign.economy.coins += 20
				_save()
				_effect(1.3,20)
				react(1,"Спасибо за помощь!",true)
				return
		sound.play("tap")
		return
	if action >= 310 and action < 350:
		feedback = ""
		if action == 310:
			home = not home
		elif action == 311:
			visit_time = world_time
			if campaign.depot.wear[group] < 0:
				feedback = "Выберите подарок для Скотча"
			sound.play("meow")
			return
		elif action >= 330:
			if shop_action(group*3+action-330):
				_save()
				sound.play("meow")
			else:
				sound.play("return")
			return
		else:
			group = action-320
			visit_time = world_time
		sound.play("tap")
		return
	if action == Action.HAPTICS:
		campaign.haptics = not campaign.haptics
		sound.play("tap")
		_buzz()
		_save()
		return
	if action == Action.CAT_BOOK:
		album = not album
		_clear_effect()
		sound.play("tap")
		return
	if action == Action.PET_CAT or action >= Action.INK_PICK:
		if action >= Action.INK_PICK:
			campaign.ink = action - Action.INK_PICK
			_save()
		petting = true
		sound.play("purr")
		sound.play("meow")
		_effect(0.82)
		return
	if action not in [Action.SEND, Action.SOUNDS]:
		sound.play("tap")
	if action in [Action.VISIT, Action.DAILY_LINK, Action.CUP_LINK]:
		choosing = true
		if action == Action.VISIT:
			tab = Tab.DEPOT
			section = Section.STYLE if _affordable_decor() >= 0 else Section.GROWTH
		elif action == Action.DAILY_LINK:
			tab = Tab.PUZZLE
		else:
			tab = Tab.DAILY
			weekly = true
			course = NONE
		return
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
				if campaign.journal.coupons > 0 and shift.hints >= shift.free_hint:
					campaign.journal.coupons -= 1
				else:
					shift.hints += 1
		Action.UNDO:
			shift.undo()
			if _first_order():
				first_tip = shift.suggest()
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
			var before := shift.prints
			var old_chain := shift.best_chain
			var first_clear := campaign.cleared == campaign.current
			if campaign.send():
				if shift.finished():
					sound.play("horn")
					if shift.level+1 in Depot.MILESTONES:
						sound.play("build")
				new_record_gift = shift.chain()==5 and old_chain<5
				new_card = ""
				if new_record_gift:
					sound.play("rare")
				if shift.finished() and first_clear:
					for k in 9:
						if shift.level == k*10:
							new_card = "Фото «%s»" % Journal.CARDS[3][k]
				stamped = shift.prints != before
				if shift.finished() and campaign.previous_record > shift.moves:
					react(1, "У нас новый рекорд!", true)
				elif shift.finished():
					react(1, "Попробуем ещё одну смену?", true)
				elif stamped:
					react(1, "Я нашёл кое-что интересное!")
				else:
					react(1, ["Лапка на месте!", "В путь!", "Мур-р, как быстро!", "Ещё одна?"][shift.completed-1])
				if stamped:
					sound.play("meow")
				campaign.trained = true
				var total := campaign.express_points()
				for i in Campaign.THEMES.size():
					if points < Campaign.THEMES[i][1] and total >= Campaign.THEMES[i][1]:
						unlocked_theme = i
				sound.play("finish" if shift.finished() else "dispatch")
				if shift.charged():
					sound.play("reward")
				_effect(3.2 if shift.finished() else 1.72 if stamped else 1.25 if shift.charged() else 1.18 if not shift.level and shift.completed == 1 else 0.9, campaign.last_gain)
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


func _local_point(point: Vector2) -> Vector2:
	if OS.has_feature("android"):
		point = get_global_transform().affine_inverse() * point
	return point - origin()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_press(event.index, _local_point(event.position), event.pressed, event.canceled)
	elif event is InputEventScreenDrag and event.index == pointer:
		_drag(_local_point(event.position))
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_press(MOUSE, _local_point(event.position), event.pressed, event.canceled)
	elif event is InputEventMouseMotion and pointer == MOUSE:
		_drag(_local_point(event.position))


func close_bonus() -> void:
	playing = false
	if from_calendar:
		diary = true


func go_back() -> void:
	_cancel()
	if run_sheet:
		run_sheet = false
	elif _run_visible() and shift.lost():
		_activate(742)
	elif loading_truck:
		_activate(700)
	elif mixing:
		mixing = false
	elif helping:
		helping = false
	elif diary:
		_activate(500)
	elif playing:
		close_bonus()
	elif home:
		home = false
	elif album:
		album = false
	elif collection:
		collection = false
	elif _in_race():
		course = NONE
	elif choosing:
		choosing = false
	elif practice != null:
		_end_training()
	elif Time.get_ticks_msec()-last_back < 2000:
		_save()
		get_tree().quit()
	else:
		last_back = Time.get_ticks_msec()
		react(0,"Ещё раз для выхода",true)
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()
		return
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		sound.pause_audio(true)
		if not ambient.paused:
			paused_at = Time.get_ticks_msec()*0.001
		ambient.paused = true
	elif what in [NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN]:
		sound.pause_audio(false)
		if ambient.paused:
			if playing:
				var away := Time.get_ticks_msec()*0.001-paused_at
				deadline += away
				reveal += away
				world_time += away
			touch_cat()
			react(1, "С возвращением!")
		ambient.paused = false
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_MOUSE_EXIT, NOTIFICATION_APPLICATION_PAUSED]:
		_cancel()


func _lifted_position(pos: Vector2) -> Vector2:
	var lift := pos - Vector2(0, 56 if pointer != MOUSE else 14)
	var dest := slot_at(pos)
	if source != NONE and shift.can_move(source, dest) and (practice == null or dest == LESSON[step][1]):
		var distance := pos.distance_to(center(dest))
		lift = lift.lerp(center(dest), 0.88 * (1.0 - smoothstep(0, 75, distance)))
	return lift.clamp(Vector2(60, 65), Vector2(660, 1216))


func _drag(pos: Vector2) -> void:
	if source != NONE and not campaign.reduced:
		tilt = clampf(tilt * 0.5 + (pos.x - finger.x) * 0.004, -0.115, 0.115)
		last_touch = Time.get_ticks_msec() * 0.001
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
		if OS.has_feature("android"):
			Engine.max_fps = 60
		last_back = -5000
		touch_cat()
		if not audio_started:
			audio_started = true
			sound.configure(campaign.music, campaign.sounds)
		if not cargo.is_empty():
			_clear_effect()
			queue_redraw()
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
			if run_sheet or shift.lost():
				return
			var slot := slot_at(pos)
			if loading_truck or playing or home or album or collection or helping or choosing or shift.finished() or shift.item_at(slot) == Shift.EMPTY:
				return
			if practice != null and slot != LESSON[step][0]:
				return
			if slot == Shift.INTAKE and shift.intake_full():
				return
			_clear_effect()
			source = slot
			finger = pos
			tilt = 0
			sound.play("tape" if shift.item_at(slot) in [Shift.Item.GIFTS,Shift.Item.BOOK] else "lift")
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
				drop_from = _lifted_position(pos)
				dropped = slot_at(pos)
				if source == dropped and ((source == Shift.INTAKE and shift.bundle.size() > 1) or not shift.pallet_at(source).is_empty()):
					shift.move(source, dropped)
					advice.clear()
					landing = NONE
					sound.play("tape")
					_save()
					_cancel()
					return
				var scanning := shift.needs_scan() and dropped == shift.scanner()
				var exchange := shift.can_swap(source, dropped)
				var guided := practice != null
				var recharging := shift.gives_boost(source,dropped)
				accepted = (not guided or dropped == LESSON[step][1]) and shift.move(source, dropped)
				if accepted:
					_buzz()
					if source == Shift.INTAKE and shift.item_at(Shift.INTAKE) == Shift.Item.GIFTS:
						react(5, "А что в этой коробке?", true)
					exchanged = source if exchange else NONE
					rotating = source == Shift.INTAKE and shift.layout.has("rotor")
					landing = shift.landing_slot(source, dropped)
					advice.clear()
					if guided:
						step += 1
						pulse = 0
					else:
						if _first_order():
							first_tip = shift.suggest()
						_save()
					if shift.lost():
						sound.play("return")
					elif recharging:
						sound.play("reward")
						react(1,"Заряд +3!",true)
					else:
						sound.play("ready" if not shift.selected.is_empty() else ("scan" if scanning else "drop"))
				else:
					sound.play("return")
				if not accepted:
					_effect(0.46)
				else:
					_effect(0.38 if rotating or exchanged != NONE else 0.26)
		_cancel()


func _cancel() -> void:
	if _first_order() and not choosing and not helping:
		set_process(true)
	pointer = NONE
	driving = false
	held_box = NONE
	source = NONE
	pressed_action = NONE
	queue_redraw()


func _draw() -> void:
	particles = campaign.effects and not campaign.reduced
	background(campaign.gold_theme and campaign.theme == 0, Campaign.THEMES[campaign.theme])
	# Keep the play area centered on taller phones and wider tablets.
	draw_set_transform(origin())
	if loading_truck:
		draw_packing()
		return
	if diary:
		if book:
			album_view()
		else:
			journal_view()
		_button(BACK,"Назад",true)
		return
	if playing:
		mischief_view()
		return
	if album:
		cat_album(minf(1, effect_time / 0.82) if petting else 0.0)
		_button(BACK, "Вернуться", true)
		return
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
	if home:
		label_at("Домик Скотча",0,190,42,PAPER,720)
		label_at("Печати открывают вещи и остаются в альбоме",0,247,25,MUTED,720)
		label_at("Монеты · %d" % campaign.economy.coins,0,300,30,GOLD,720)
		cat_room()
		_button(BACK,"На склад",true)
		return
	if choosing:
		draw_hub()
		if tab == Tab.DEPOT and section != Section.MEDALS:
			kitten(Vector2(210+110*sin(decor_time*0.68),605),87,3,0.43*sin(decor_time*7))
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
	_button(ACTION, "Погрузка" if Packing.required(shift.level,shift.completed) else "Отправить", not shift.selected.is_empty())
	if not _first_order():
		_button(HINT, "Скрыть" if not advice.is_empty() else "Подсказка", practice == null and not _first_order() and shift.selected.is_empty())
	if not _first_order() or not shift.history.is_empty():
		_button(UNDO, "Назад · %d" % (shift.history.size() if practice == null else 0), practice == null and not shift.history.is_empty())
	var moving := shift.pallet_at(source)
	for group in shift.pallets:
		if source in group:
			continue
		for cell in group:
			for other in Shift.neighbors[cell]:
				if other in group and cell < other:
					draw_line(center(cell), center(other), GOLD, pitch() * 0.88)
	for slot in range(shift.board.size()) + [Shift.INTAKE, Shift.RESERVE]:
		if slot in moving:
			continue
		if slot == Shift.INTAKE and shift.bundle.size() > 1 and source != slot and landing != slot:
			_piece(INTAKE_CENTER, shift.bundle, _intake_goods(), pitch(), true)
			continue
		var item := shift.item_at(slot)
		if slot == Shift.INTAKE and shift.intake_full():
			continue
		if item != Shift.EMPTY and slot != source and slot != landing and slot != exchanged:
			var at := center(slot)
			if rotating and slot in shift.layout.rotor:
				var previous: int = shift.layout.rotor[shift.layout.rotor.find(slot) - 1]
				at = center(previous).lerp(at, smoothstep(0.0, 0.38, effect_time))
			draw_set_transform(origin() + at, 0, Vector2.ONE * _scale_at(slot))
			crate(item, Vector2.ZERO, slot in shift.selected)
			draw_set_transform(origin())
	if landing != NONE:
		var t := minf(1, effect_time / effect_length)
		var dest := center(landing)
		var animated := drop_from.lerp(dest, 1.0 - pow(1.0 - t, 3.0))
		if exchanged != NONE:
			var start := center(exchanged)
			var progress := smoothstep(0.0, 1.0, t)
			var arc := start.direction_to(dest).orthogonal() * sin(progress * PI) * 55
			draw_set_transform(origin() + dest.lerp(start, progress) + arc, 0, Vector2.ONE * _scale_at(exchanged))
			crate(shift.board[exchanged], Vector2.ZERO, exchanged in shift.selected)
			draw_set_transform(origin())
			animated = start.lerp(dest, progress) - arc
		if rotating and dropped != landing:
			animated = center(dropped).lerp(dest, smoothstep(0.0, 1.0, t))
		if accepted:
			sparks(dest, t, MINT if landing in shift.selected else GOLD)
		animated.y -= 9 * absf(sin(t * TAU)) * (1 - t)
		var squash := 0.105 * sin((t - 0.4) * TAU / 0.6) * sin(t * PI) if t > 0.4 else 0.0
		draw_set_transform(origin() + animated, 0, Vector2(1 + squash, 1 - squash) * _scale_at(landing))
		crate(shift.item_at(landing), Vector2.ZERO, landing in shift.selected)
		draw_set_transform(origin())
	_marks()
	if shift.pad_slot != NONE and not shift.boosted and shift.selected.is_empty():
		var pad := _local_cell(shift.pad_slot)
		if shift.board[shift.pad_slot] != NONE:
			pad += Vector2(-30,-32)
		panel(Rect2(pad-Vector2(35,24),Vector2(70,48)),MINT,12,INK,3)
		bolt(pad-Vector2(19,0),INK,0.7)
		label_at("+3",pad.x-9,pad.y+9,26,INK,44)
	draw_set_transform(origin())
	if practice == null:
		for slot in shift.trail():
			var spot := _local_cell(slot)
			var small: bool = shift.board[slot] != Shift.EMPTY or slot == shift.scanner()
			if small:
				spot += Vector2(-36, -34)
			var r := 15.0 if small else 28.0
			var color := dye(campaign.ink, slot)
			draw_circle(spot, r + 6, INK)
			draw_circle(spot, r + 4, Color(color, 0.15))
			paw(spot, r, color)
	draw_set_transform(origin())
	var dock := shift.dock()
	if dock != NONE and shift.selected.is_empty():
		var at := _local_cell(dock)
		panel(Rect2(at - Vector2(61, 61), Vector2(122, 122)), Color.TRANSPARENT, 18, GOLD, 6)
		var pin := at + Vector2(40, -40)
		draw_circle(pin, 24, INK)
		draw_circle(pin, 20, GOLD)
		if shift.dock_item() == NONE:
			star(pin, 17, INK)
		else:
			symbol(shift.dock_item(), pin, 0.46)
	draw_set_transform(origin())
	if not advice.is_empty() and source == NONE:
		for i in 2:
			var at := _local_cell(advice[i])
			panel(Rect2(at - Vector2(60, 60), Vector2(120, 120)), Color.TRANSPARENT, 17,
					GOLD if i == 0 else MINT, 7)
		draw_set_transform(origin())
		if advice[0] != advice[1]:
			guide_arrow(center(advice[0]), center(advice[1]))
	if practice != null:
		_training_marks(LESSON[step][0], LESSON[step][1])
	elif _first_order() and advice.is_empty():
		if not shift.selected.is_empty():
			_training_marks(NONE, NONE)
		elif shift.moves == 0:
			_training_marks(Shift.INTAKE, 5)
		elif not first_tip.is_empty():
			_training_marks(first_tip[0], first_tip[1])
	if source != NONE:
		if shift.charged():
			for slot in shift.board.size():
				if shift.can_swap(source, slot):
					var marker := _local_cell(slot) + Vector2(-40, -40)
					draw_circle(marker, 19, INK)
					bolt(marker, GOLD, 0.8)
		for free in shift.board.size():
			if shift.can_move(source,free) and (practice == null or free == LESSON[step][1]):
				panel(Rect2(_local_cell(free)-Vector2.ONE*55,Vector2.ONE*110),Color(MINT,0.07),16,Color(MINT,0.36),3)
		draw_set_transform(origin())
		var target := slot_at(finger)
		if shift.can_move(source, target) and (practice == null or target == LESSON[step][1]):
			panel(Rect2(_local_cell(target) - Vector2(62, 62), Vector2(124, 124)),
					Color(0.4, 1, 0.7, 0.2), 14, GOLD if shift.can_swap(source, target) else MINT, 6)
			var cells := shift.destinations(target, shift.bundle) if source == Shift.INTAKE else shift.translated(source, target)
			for cell in cells:
				panel(Rect2(_local_cell(cell) - Vector2.ONE*62, Vector2.ONE*124), Color(MINT,0.36),14,MINT,6)
			draw_set_transform(origin())
			var destination := shift.landing_slot(source, target)
			if destination != target:
				guide_arrow(center(target), center(destination))
		elif target != NONE and target != source:
			panel(Rect2(_local_cell(target) - Vector2(62, 62), Vector2(124, 124)),
					Color(1, 0.3, 0.2, 0.18), 16, PAINT[0], 5)
		var lift := _lifted_position(finger)
		draw_set_transform(origin())
		if source == Shift.INTAKE and shift.bundle.size() > 1:
			_piece(lift, shift.bundle, _intake_goods(), pitch(), false)
			_overlay()
			return
		if not moving.is_empty():
			_piece(lift, moving.map(func(cell): return Shift.positions[cell] - Shift.positions[source]),
					moving.map(func(cell): return shift.board[cell]), pitch(), false)
			_overlay()
			return
		var shadow := lift + Vector2(tilt * 95, 19)
		for blur in [12, 6, 0]:
			panel(Rect2(shadow - Vector2(55, 54), Vector2(110, 108)).grow(blur), Color(0,0,0,0.16), 24)
		draw_set_transform(origin() + lift, tilt, Vector2.ONE * 1.075 * _scale_at(source))
		panel(Rect2(-60, -64, 120, 126), INK, 22, GOLD, 5)
		crate(shift.item_at(source), Vector2.ZERO)
		draw_set_transform(origin())
	_overlay()
	if run_sheet or shift.lost():
		_run_dialog()


func _training_marks(from_slot: int, to_slot: int) -> void:
	var blink := 0.5 + 0.5 * sin(pulse * TAU / 1.6)
	if from_slot == NONE:
		panel(ACTION.grow(6 + 4 * blink), Color.TRANSPARENT, 28, GOLD, 5)
		return
	var start := center(from_slot)
	var end := center(to_slot)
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
	if not shift.selected.is_empty() or (shift.level < 6 and shift.plan_rank == 0):
		return
	var targets := shift.footprint()
	for slot in targets:
		if slot == shift.dock() or not (shift.stencil() or (shift.dual() and slot == targets.back())):
			continue
		var point := _local_cell(slot)
		var frame := Color("#6fe0ff")
		panel(Rect2(point - Vector2(60, 60), Vector2(120, 120)), Color.TRANSPARENT, 18, frame, 5)
		if shift.sorting() and shift.board[slot] == shift.required_at(slot):
			draw_circle(point + Vector2(39, -39), 21, INK)
			tick(point + Vector2(39, -39), MINT)
		elif shift.sorting() or (shift.dual() and slot == targets.back()):
			var pin := point + Vector2(39, -39)
			draw_circle(pin, 24, INK)
			draw_circle(pin, 20, frame)
			if shift.sorting():
				symbol(shift.required_at(slot), pin, 0.46)
			else:
				star(pin, 17, INK)
	draw_set_transform(origin())
	if shift.layout.has("rotor"):
		var ring: Array = shift.layout.rotor
		var hub := (center(ring[0]) + center(ring[2])) * 0.5
		draw_circle(hub, 28, INK)
		draw_arc(hub, 17, -PI * 0.95, PI * 0.62, 24, GOLD, 5, true)
		draw_colored_polygon(PackedVector2Array([hub + Vector2(-14, 14), hub + Vector2(0, 6), hub + Vector2(-3, 25)]), GOLD)
	if shift.needs_scan():
		var at := _local_cell(shift.scanner())
		var violet := Color("#e1a3ff")
		panel(Rect2(at - Vector2(60, 60), Vector2(120, 120)), Color(0.58, 0.21, 0.93, 0.15), 18, violet, 6)
		panel(Rect2(at + Vector2(-51, 11), Vector2(102, 36)), INK, 10)
		var nameplate := "СКАН"
		if shift.layout.has("seal"):
			nameplate = "2 / 2" if shift.scanned else "1 / 2"
		label_at(nameplate, at.x - 50, at.y + 38, 24, violet, 100)


func _overlay() -> void:
	if effect_length <= 0.0 or campaign.reduced:
		return
	var t := clampf(effect_time / effect_length, 0, 1)
	if congratulating:
		panel(Rect2(88, 496, 544, 126), INK, 24, MINT, 3)
		label_at("Обучение пройдено!", 0, 572, 38, MINT, 720)
		confetti(t)
	if not cargo.is_empty():
		if shift.finished():
			if effect_time < 0.68:
				dispatch_effect(cargo, effect_time/0.68, GOLD if shift.chain()==5 else MINT, GOLD)
				return
			confetti(t)
			if effect_time < 1.22:
				kitten(Vector2(360,574),235,1,sin(effect_time*13))
			if shift.chain() == 5:
				panel(Rect2(90,245,540,65),INK,18,GOLD,3)
				label_at("Идеальная смена!  ×5",90,289,33,GOLD,540)
			elif unlocked_theme >= 0:
				panel(Rect2(81, 249, 558, 62), INK, 18)
				label_at("Новая тема «%s»" % Campaign.THEMES[unlocked_theme][0], 81, 290, 26, GOLD, 558)
		else:
			var trail: Color = Campaign.THEMES[campaign.theme][4]
			dispatch_effect(cargo, t, Color("#27d8de") if campaign.depot.enabled[Depot.Decor.VAN] else trail, trail)
			if practice == null and not stamped:
				express_toast(t)
		if stamped and not shift.finished() and t >= 0.64:
			cat_jump(t)
		elif shift.finished():
			if effect_time < 1.61:
				return
			if effect_time >= 2.45:
				var prizes := PackedStringArray()
				if new_card:
					prizes.append(new_card)
				if new_record_gift:
					prizes.append("+1 подсказка")
				if shift.level == 0:
					prizes.append("Игрушка Скотча")
				if not prizes.is_empty():
					panel(Rect2(42,1129,636,96),INK,22,GOLD,3)
					label_at(" · ".join(prizes),48,1187,26,GOLD,624)
				return
			t = (effect_time-1.61)/0.84
	if gain != 0:
		if not cargo.is_empty() and not shift.finished():
			t = smoothstep(0.68,1.0,t)
			if t <= 0:
				return
			for i in 3:
				var u := clampf(t*1.35 - i*0.16,0,1)
				coin(Vector2(368,602).lerp(Vector2(454,49),u)+Vector2(90*sin(PI*u),0),18-5*u)
		var y := 202.0 - 76.0 * sin(t * PI * 0.5)
		panel(Rect2(430, y - 28, 147, 56), INK, 24, GOLD, 2)
		coin(Vector2(458, y), 17)
		label_at("%+d" % gain, 478, y + 10, 28, GOLD, 86)


func _header() -> void:
	if practice != null and not helping:
		panel(MENU, Color("#204659"), 22)
		label_at("Тренировка   %d / %d" % [step + 1, LESSON.size()], 27, 65, 31, PAPER, 378)
		for i in LESSON.size():
			panel(Rect2(61 + 53 * i, 83, 44, 8), MINT if i <= step else INK, 4)
		hub_label(WALLET, "Пропустить", false)
		hub_label(GUIDE, "?", false)
		return
	panel(MENU, Color("#15384b"), 25, MINT if campaign.depot.enabled[Depot.Decor.SIGN] else Color.TRANSPARENT, 3)
	living_cat(Vector2(68, 54), 96, stamped or shift.trail_ready())
	panel(Rect2(24, 88, 88, 29), INK, 13)
	label_at("Скотч", 24, 110, 21, GOLD, 88)
	if speaking():
		panel(Rect2(113, 19, 232, 60), PAPER, 15)
		draw_colored_polygon(PackedVector2Array([Vector2(103,46),Vector2(120,36),Vector2(120,52)]), PAPER)
		label_at(words[0], 114, 43, 21, INK, 230)
		label_at(words[1], 114, 68, 21, INK, 230)
	else:
		label_at(shift.layout.title, 112, 55, 28, PAPER, 232)
	label_at("Смена %d / %d" % [shift.level + 1, Campaign.COUNT], 111, 104 if speaking() else 91, 22 if speaking() else 26, GOLD)
	for y in [49, 63, 77]:
		panel(Rect2(352, y, 35, 5), PAPER, 2)
	if available_reward() or available_medal():
		draw_circle(Vector2(389, 32), 12, Color("#ff7756"))
		draw_circle(Vector2(389, 32), 6, PAPER)
	if _first_order() and not choosing and not helping:
		hub_label(WALLET, "Пропустить", false)
	else:
		_wallet()
	panel(GUIDE, Color("#204659"), 22)
	label_at("?", 604, 79, 45, MINT, 90)


func _wallet() -> void:
	panel(WALLET, INK, 22, Color("#477589"), 2)
	coin(Vector2(454, 49), 23)
	var balance := str(campaign.economy.coins)
	label_at(balance, 482, 60, 29 if balance.length() <= 5 else 16, GOLD, 104)
	label_at("МАГАЗИН", 417, 94, 20, MUTED, 176)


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
	elif _first_order():
		label_at("Первая отправка", 236, 171, 26, INK)
		coin(Vector2(553, 160), 20)
		label_at("+%d" % Economy.ORDER_PAY, 583, 170, 29, INK)
	else:
		if shift.route_cost > 0:
			_run_badge()
		else:
			express_badge()
		star(Vector2(515, 146), 14, Color("#df8d26"))
		label_at("%d / %d" % [shift.moves, shift.target_moves()], 532, 154, 24, INK, 136)
		coin(Vector2(515, 176), 13)
		label_at("+%d за заказ" % (Economy.ORDER_PAY + campaign.rank() + (Campaign.PRIORITY_PAY if shift.priority else 0)), 532, 183, 19, INK, 136)
	draw_dashed_line(Vector2(56, 196), Vector2(664, 196), Color("#cdbf9e"), 3, 10)
	var packed := shift.packed_quantities() if shift.plan_rank > 0 else []
	var types := need.size() - need.count(0)
	var part := 612.0 / types
	var left := 54.0
	for kind in need.size():
		if need[kind] == 0:
			continue
		var point := Vector2(left + part / 2 - (54 if types <= 3 else 21), 234)
		draw_circle(point, 30 if types <= 3 else 27, PAINT[kind])
		symbol(kind, point, 0.64 if types <= 3 else 0.58)
		var quantity := "×%d" % need[kind]
		var ink := INK
		if not packed.is_empty():
			quantity = "%d/%d" % [packed[kind],need[kind]]
			if packed[kind] == need[kind]:
				ink = Color("#08745c")
			elif packed[kind] > need[kind]:
				ink = Color("#a53524")
		if types <= 3:
			label_at(NAMES[kind], point.x + 38, 228, 23, INK)
			label_at(quantity, point.x + 38, 260, 31, ink)
		else:
			label_at(quantity, point.x + 29, 243, 22 if quantity.length() <= 3 else 18, ink)
		if not shift.selected.is_empty():
			var mark := point + Vector2(-19, -20)
			draw_circle(mark, 13, INK)
			tick(mark, MINT, 0.7)
		left += part
	if _first_order():
		label_at("Собирайте заказы без таймера", 0, 306, 25, INK, 720)
	elif invitation():
		panel(INVITE, INK, 18)
		paw(Vector2(88,296),16,GOLD)
		label_at("Помочь Скотчу  ·  40 сек.  ·  +20 монет",112,305,24,GOLD,528)
	elif shift.route_cost > 0:
		_run_strip()
	elif practice == null:
		next_ticket()
	else:
		label_at("Тренировка без подсчёта ходов", 0, 306, 23, INK, 720, false)


func _floor() -> void:
	var ready_to_send := not shift.selected.is_empty()
	var hint := "Соедините коробки сторонами"
	if practice != null:
		hint = LESSON[step][2]
	elif landing != NONE and not accepted:
		hint = "Место занято — выберите свободное"
		if dropped in shift.layout.blocked:
			hint = "Полосатая клетка закрыта"
		elif dropped == Shift.INTAKE or dropped == NONE or dropped == landing:
			hint = "Перетащите на поле или в запас"
	elif not advice.is_empty() and advice[0] == advice[1]:
		hint = "Коснитесь приёмки для поворота" if advice[0] == Shift.INTAKE else "Коснитесь груза, чтобы разделить"
	elif source == Shift.INTAKE and shift.bundle.size() > 1:
		hint = "Касание — поворот · В запас — одну коробку"
	elif not shift.pallets.is_empty() and not ready_to_send and advice.is_empty():
		hint = "Коснитесь фигуры, чтобы разделить"
	elif _first_order() and ready_to_send:
		hint = "Готово! Нажмите «Отправить»"
	elif _first_order() and shift.moves == 0:
		hint = LESSON[0][2]
	elif _first_order():
		hint = "Соедините коробки по стрелке"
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
	elif shift.level == 0 and shift.completed == 1 and shift.moves == shift.order_start and shift.board[15] == Shift.Item.CUP and shift.board[13] == Shift.Item.BOOK:
		hint = "Передвиньте чашку к книге"
	elif shift.level == 0 and shift.completed == 1 and shift.chain() == 1 and shift.on_pace():
		hint = "Уложитесь в 3 хода для обмена"
	elif shift.plan_rank > 0 and not shift.needs_scan() and not shift.sorting():
		hint = "Соберите заказ в голубых рамках" if shift.dock() == NONE else "Заполните контур и золотую клетку"
	elif shift.plan_rank > 0 and shift.needs_scan():
		hint = "Печать 2 · Займите вторую рамку" if shift.scanned else "Перенесите коробку на сканер"
	elif shift.level in [2,3,4] and shift.moves == 0:
		hint = ["Обойдите две закрытые клетки", "Оставьте свободный проход к центру", "Уберите лишнюю коробку в запас"][shift.level-2]
	elif shift.level == 1 and shift.moves == 0:
		hint = "Чашку в запас — за ней нужная книга"
	elif shift.level == 1 and shift.reserve == Shift.Item.CUP and shift.completed == 0 and shift.board[6] == Shift.Item.SHOES and shift.cursor == 1:
		hint = "Добавьте книгу к группе слева"
	elif shift.level == 1 and shift.reserve == Shift.Item.CUP and shift.completed == 1:
		hint = "Возьмите чашку из запаса"
	elif shift.charged() and shift.moves == shift.order_start and shift.level < 2:
		hint = "Обмен! Перетащите коробку на другую"
	elif shift.moves == 0 and shift.level >= 2:
		hint = shift.layout.tip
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
	if shift.level == 0 and shift.completed == 1 and shift.moves == shift.order_start and not ready_to_send:
		hint = "Экспресс за 3 хода · Чашку к книге"
	if practice == null and not shift.trail().is_empty() and advice.is_empty() and not shift.needs_scan() and (landing == NONE or accepted):
		if shift.trail_ready():
			hint = "Скотч доволен! Отправляйте заказ"
		elif ready_to_send:
			hint = "Можно отправить или собрать на лапках"
			if shift.stencil():
				hint = "Для печати верните коробку на лапку"
		elif shift.stencil():
			hint = "Бонус Скотча · Последнюю на лапку"
		else:
			hint = "Бонус Скотча · Соберите заказ на лапках"
	var tint := MINT if ready_to_send else MUTED
	if shift.route_cost > 0:
		var target := slot_at(finger)
		if source != NONE and source != target and shift.can_move(source,target):
			var cost := shift.price(source,target)
			var bonus := Shift.BOOST if shift.gives_boost(source,target) else 0
			var left := shift.remaining()-cost+bonus
			hint = "Цена хода  −%d   ·   Останется %d" % [cost,left]
			if bonus:
				hint = "Заряд +3   ·   Цена −%d   ·   Останется %d" % [cost,left]
			if left < 0:
				hint = "Не хватит энергии! Рейс будет сорван"
			elif left == 0:
				hint = "Последний ход! Нужно собрать заказ"
			tint = PAINT[0] if left <= 0 else GOLD
		elif ready_to_send and shift.remaining() == 0:
			hint = "Последний ход! Заказ можно отправить"
		elif not ready_to_send and shift.remaining() <= 3 and advice.is_empty():
			hint = "Энергия  %d  ·  Продумайте ход" % shift.remaining()
			tint = PAINT[0]
		elif shift.moves == shift.order_start and not ready_to_send and advice.is_empty() and not shift.needs_scan():
			hint = "Фигура с приёмки на +3 даёт заряд" if shift.pad_slot != NONE else "Нажмите на энергию, чтобы узнать правила"
	label_at(hint, 0, 365, 26 if hint.length() > 35 else 30, tint, 720, false)
	panel(Rect2(18, 390, 684, 535), Color("#091c29"), 27)
	var targets := shift.footprint() if shift.plan_rank > 0 else []
	var chapter_color: Color = [Color("#396679"),Color("#3a7466"),Color("#795060"),Color("#464c7d"),Color("#327c96"),Color("#906750"),Color("#476681"),Color("#427575"),Color("#86548d"),Color("#987537")][floori(shift.level/10.0)]
	panel(Rect2(18, 377, 684, 538), chapter_color, 27, Color("#587c8a"), 3)
	for slot in shift.board.size():
		var pos := _local_cell(slot)
		var rect := Rect2(pos - Vector2(62, 62), Vector2(124, 124))
		if slot in shift.layout.blocked:
			panel(rect, INK, 14)
			for offset in [-32, 32]:
				for i in 5:
					var v := pos + Vector2(-32 + 16 * i, offset)
					draw_line(v + Vector2(-6, 10), v + Vector2(6, -10), GOLD, 9, true)
			label_at("×", pos.x - 59, pos.y + 13, 42, MUTED, 118)
			continue
		var rotor: bool = slot in shift.layout.get("rotor", [])
		var tile := Color("#18536a") if slot in targets else Color("#15374a")
		panel(rect, Color("#594931") if rotor else tile, 15, GOLD if rotor else Color("#132b3b"), 3)
		panel(Rect2(pos - Vector2(51, 51), Vector2(102, 7)), Color("#102936"), 4)
		panel(Rect2(pos + Vector2(-46, 45), Vector2(92, 4)), Color("#28495b"), 2)
		draw_line(pos - Vector2(9, 0), pos + Vector2(9, 0), Color("#305163"), 4)
		draw_line(pos - Vector2(0, 9), pos + Vector2(0, 9), Color("#305163"), 4)
	draw_set_transform(origin())
	if campaign.depot.enabled[Depot.Decor.LIGHTS]:
		for y in [388, 904]:
			lights(222, y, 7, 46)
	for y in [389, 903]:
		for side in [64, 548]:
			for i in 7:
				var p := Vector2(side + 17 * i, y)
				draw_line(p - Vector2(4, -5), p + Vector2(4, -5), GOLD, 8, true)


func _docks() -> void:
	warehouse_lane()
	if shift.bundle.size() > 1:
		label_at("ПОВЕРНУТЬ · ×%d" % shift.bundle.size(), 30, 960, 24, GOLD, 300)
	else:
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
			var point := Vector2(x + i * 13 + fmod(decor_time * 32, 13), 1035)
			draw_polyline(PackedVector2Array([point + Vector2(-6, -11), point + Vector2(4, 0),
					point + Vector2(-6, 11)]), Color("#7592a2"), 4, true)
	if shift.item_at(Shift.INTAKE) == Shift.EMPTY or shift.intake_full():
		panel(Rect2(99, 1002, 162, 58), INK, 15)
		label_at("Пауза" if shift.intake_full() else "Пусто", 99, 1042, 29, MUTED, 162)
	for offset in campaign.preview_count():
		var index := shift.cursor + offset + shift.bundle.size()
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
	if rect in [AGAIN, VISIT]:
		face = GOLD if rect == VISIT else Color("#c1dae0")
	var text_color := INK if enabled else Color("#aec4cd")
	var pushed := pressed_action != NONE and rect.has_point(finger)
	panel(Rect2(rect.position + Vector2(0, 8), rect.size), face.darkened(0.45), 24)
	if pushed:
		rect.position.y += 6
	panel(rect, face, 24)
	if enabled:
		panel(Rect2(rect.position + Vector2(20, 5), Vector2(rect.size.x - 40, 4)), Color(1,1,1,0.32), 2)
	var pixels := 38
	if rect == NEXT:
		pixels = 32
	elif rect in [AGAIN, VISIT, NAV_TIP, NAV_UNDO, NAV_RESET]:
		pixels = 27
	elif rect.size == HINT.size:
		pixels = 26
	elif rect.size == ACTION.size or rect.size == BONUS.size or rect.size == PUZZLE_HINT.size:
		pixels = 32
	label_at(caption, rect.position.x, rect.get_center().y + pixels * 0.34, pixels, text_color, rect.size.x)


func _affordable_decor() -> int:
	for i in Depot.DECOR.size():
		if not campaign.depot.owned[i] and campaign.economy.coins >= Depot.DECOR[i][1]:
			return i
	return NONE


func _result_links() -> void:
	var decor := _affordable_decor()
	var visit := "Развитие склада"
	if decor != NONE:
		visit = "%s · %d" % Depot.DECOR[decor]
	if shift.level == 0:
		visit = "К Скотчу и на склад"
	_button(VISIT, visit, true)
	var daily := "За решение +%d" % Puzzle.WIN
	if puzzle.best == puzzle.target():
		daily = "Новый в полночь"
	elif puzzle.best > 0:
		daily = "За минимум +%d" % Puzzle.PERFECT
	elif puzzle.moves > 0:
		daily = "Ходов %d · +%d" % [puzzle.moves, Puzzle.WIN]
	var wallet := campaign.economy
	var rewards := 0
	for i in wallet.routes.size():
		var route := wallet.routes[i]
		if route.best == 0:
			rewards += Delivery.PAY[i]
		if route.best != route.par:
			rewards += Delivery.BONUS
	var cup := "Рейсы %d/3 · +%d" % [wallet.victories(), rewards] if rewards else "Кубок получен"
	for link in [[DAILY_LINK, "Пазл дня", daily], [CUP_LINK, "Кубок недели", cup]]:
		var rect: Rect2 = link[0]
		panel(rect, Color("#204659"), 22, Color("#497688"), 2)
		label_at(link[1] + "  ›", rect.position.x, rect.position.y + 51, 29, PAPER, rect.size.x)
		label_at(link[2], rect.position.x, rect.position.y + 95, 25, GOLD, rect.size.x)


func _results() -> void:
	var final := shift.level == Campaign.COUNT - 1
	var rank_index := campaign.rank()
	panel(Rect2(36, 185, 648, 535), PAPER, 32)
	express_result()
	var title := "Смена %d завершена!" % (shift.level + 1)
	if final:
		title = "Все смены пройдены!"
	label_at(title, 0, 291, 39, INK, 720)
	for i in 3:
		var t := smoothstep(0.0, 0.32, effect_time - 1.05 - i * 0.14) if not cargo.is_empty() else 1.0
		var radius := 36 * (0.1 + 0.9 * t + 0.23 * sin(t * PI))
		star(Vector2(116 + i * 76, 350), radius, Color("#ee9c19") if i < shift.stars() else Color("#d6c6a9"))
	label_at("Ходы %d/%d · Подсказки %d" % [shift.moves, shift.target_moves(), shift.hints], 311, 341, 24, INK, 354)
	var record := campaign.fewest[shift.level]
	var caption := "Рекорд по ходам · %d" % record
	if campaign.previous_record > record:
		caption = "Новый рекорд!  %d → %d" % [campaign.previous_record, record]
	label_at(caption, 311, 378, 24, Color("#096452"), 354)
	var milestone: bool = rank_index > 0 and shift.level + 1 == Depot.MILESTONES[rank_index]
	var depot_title: String = Depot.LEVELS[rank_index]
	if milestone:
		depot_title = "%s  →  %s" % [Depot.LEVELS[rank_index - 1], depot_title]
	elif rank_index + 1 < Depot.LEVELS.size():
		depot_title = "До уровня «%s» · смен %d" % [Depot.LEVELS[rank_index + 1], Depot.MILESTONES[rank_index + 1] - campaign.cleared]
	label_at(depot_title, 0, 431, 29, INK, 720)
	if milestone:
		var built := smoothstep(2.0,2.52,effect_time) if not cargo.is_empty() else 1.0
		depot_scene(rank_index-1,campaign.depot.enabled,0.42,Vector2(202,549))
		depot_scene(rank_index,campaign.depot.enabled,0.42,Vector2(518,549))
		label_at("Было",80,471,24,INK,244)
		label_at("Стало",396,471,24,INK,244)
		if built < 1:
			var height := 132*(1-built)
			panel(Rect2(384,482,267,height), INK, 6)
			for i in 12:
				var p := Vector2(396+i*21,482+height)
				draw_line(p-Vector2(5,-6),p+Vector2(5,-6),GOLD,8,true)
			sparks(Vector2(400+built*230,482+height),built,GOLD)
		kitten(Vector2(360,568),101,1)
	else:
		depot_scene(rank_index, campaign.depot.enabled, 0.72, Vector2(360, 568))
		kitten(Vector2(110, 582), 138, 1 if shift.prints else 0)
	for i in 3:
		paw(Vector2(74 + 26 * i, 665), 12, Color("#d47120") if (cargo.is_empty() or effect_time >= 1.82 + i*0.08) and shift.prints & (1 << i) else Color("#bcaf97"))
	panel(Rect2(153, 649, 414, 53), INK, 18)
	coin(Vector2(194, 675), 17)
	label_at("+%d за каждый заказ" % (Economy.ORDER_PAY + rank_index), 208, 685, 26, GOLD, 332)
	var next := "Выбрать смену"
	if not final:
		next = "Смена %d · %s" % [shift.level + 2, Shift.LEVELS[shift.level + 1].title]
	_button(NEXT, next, true)
	_button(AGAIN, "Заново", true)
	_result_links()
	if not campaign.gold_theme and ads.available():
		_button(BONUS, "Реклама за новую тему", true)
	else:
		var news := ["Видна следующая коробка", "Можно отменить два хода",
				"Видны две следующие коробки", "Можно отменить три хода"]
		var note := "Все 300 звёзд собраны!" if campaign.best.count(3) == Campaign.COUNT else "Соберите все 300 звёзд"
		if shift.level == 0:
			note = "В домике вас ждёт игрушка, в альбоме — фото"
		elif shift.level < news.size():
			note = news[shift.level]
		elif not final:
			note = Shift.LEVELS[shift.level + 1].tip
		label_at(note, 0, 1184, 26, PAPER, 720)


func volume_button(row: int, step_index: int) -> Rect2:
	return Rect2(50+step_index*104,339+234*row,99,102)


func _guide() -> void:
	if mixing:
		label_at("Звук и эффекты",0,208,42,PAPER,720)
		for i in 3:
			label_at(["Музыка","Склад и эффекты","Скотч"][i],0,306+234*i,32,PAPER,720)
			for k in 6:
				hub_label(volume_button(i,k),str(k*20)+"%",campaign.levels[i]==k*20)
		hub_label(MOTION,"Меньше движения",campaign.reduced)
		hub_label(PARTICLES,"Частицы",campaign.effects)
		_button(BACK,"Назад",true)
		return
	panel(Rect2(36, 140, 648, 708), PAPER, 28)
	label_at("Как играть", 51, 195, 37, INK, 348)
	hub_label(MIX,"Звук и эффекты",true)
	var lines := [
		["Сборка", "Соедините коробки сторонами.", "Рамки и их значки входят в заказ."],
		["Ходы", "Лишнюю коробку перенесите в запас.", "«Назад» отменяет ход до отправки."],
		["Особые клетки", "Заполните выделенный контур.", "На «СКАН» положите любую коробку."],
		["Задания и магазин", "В меню смен есть задания на день.", "Нажмите на монеты для покупок."],
		["Три звезды", "За смену, за цель по ходам и за игру", "без подсказок — по одной звезде."],
	]
	if not choosing and shift.plan_rank > 0:
		lines[0] = ["Сборка", "Заполните подсвеченную зону.", "В заказе видны сбор и цель, например 2/5."]
	if not choosing and shift.rank > 0:
		lines[3] = ["Фигуры", "Касание на приёмке — поворот.", "Касание на поле — разделить груз."]
	if not choosing and shift.level >= 24:
		lines = [
			["Две печати", "Положите коробку на 1, затем на 2.", "Можно использовать разные коробки."],
			["Отражение", "После отправки контур меняет", "сторону. Сверяйте адреса заново."],
			["Платформа", "Любой ход с приёмки вращает", "четыре клетки по часовой стрелке."],
			["Перестановки", "Переносы с поля и из запаса", "не поворачивают платформу."],
			["Фигуры", "Касание на приёмке — поворот.", "Касание на поле — разделить груз."],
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
			["Прогресс", "Пропуск дня сохраняет результат.", "В полночь появится новая задача."],
		]
	for i in lines.size():
		var y := 243 + i * 122
		label_at(lines[i][0], 70, y, 29, INK)
		label_at(lines[i][1], 70, y + 36, 26, INK, 0, false)
		label_at(lines[i][2], 70, y + 69, 26, INK, 0, false)
	hub_label(MUSIC, "Музыка · " + ("вкл" if campaign.music else "выкл"), campaign.music)
	hub_label(SOUNDS, "Звуки · " + ("вкл" if campaign.sounds else "выкл"), campaign.sounds)
	hub_label(TRAIN, "Обучение", false)
	hub_label(VIBRATION, "Вибрация · " + ("вкл" if campaign.haptics else "выкл"), campaign.haptics)
	_button(BACK, "Вернуться", true)


func speaking() -> bool:
	return world_time < speech_end and not choosing and not helping


func _profile() -> void:
	print_debug("Warehouse profile: fps=%d memory=%d objects=%d" % [Engine.get_frames_per_second(),OS.get_static_memory_usage(),Performance.get_monitor(Performance.OBJECT_COUNT)])
