extends "res://game/home_view.gd"

const INVITE := Rect2(51,269,618,54)
const EXIT_GAME := Rect2(68,1112,584,94)
const TASKS := ["Доведите ленту от 1 до 4 по соседним клеткам","Запомните три золотые посылки","Найдите все пары игрушек","Разберите груз по списку слева направо","Проведите Скотча к звезде, толкая ящики","Обменяйте коробки по образцам в углу"]
const PATH := [0,1,2,3,7,6,5,4,8,9,10,11,15,14,13,12]
var playing := false
var from_calendar := false
var kitten_slot := 0
var swap_from := -1
var mode := 0
var deadline := 0.0
var reveal := 0.0
var opened := []
var grid := []
var pending := []
var marks := []
var notice := ""


func invitation() -> bool:
	return practice == null and shift.level >= 2 and shift.completed in [2,3] and shift.level not in campaign.helped


func cell(i: int) -> Rect2:
	return Rect2(62 + i%4*151,394+floori(i/4.0)*151,141,141)


func start_game(quest := -1) -> void:
	playing = true
	from_calendar = quest >= 0
	mode = quest if from_calendar else (shift.level-2)%6
	kitten_slot = 0
	swap_from = -1
	deadline = world_time + 40
	reveal = world_time + 2.5 if mode == 1 else 0
	opened.clear()
	pending.clear()
	grid.clear()
	marks.clear()
	notice = ""
	for i in 16:
		grid.append(i%8 if mode == 2 else i%6)
	grid.shuffle()
	if mode == 0:
		for i in [0,5,10,15]:
			marks.append(PATH[i] ^ [0,3,12,15][floori(shift.level/4.0)%4])
	elif mode == 1:
		var slots := range(16)
		slots.shuffle()
		marks = slots.slice(0,3)
	elif mode == 3:
		marks = grid.slice(0,8)
		marks.shuffle()
	elif mode == 4:
		grid = [5,9,8,1,2]
		marks = [6,3,7]
	elif mode == 5:
		for i in 16:
			grid[i] = floori(i/4.0)
		for pair in [[0,7],[1,8],[6,14],[11,12]]:
			var a: int = pair[0] ^ (shift.level%4)
			var b: int = pair[1] ^ (shift.level%4)
			var value = grid[a]
			grid[a] = grid[b]
			grid[b] = value


func adjacent(a: int,b: int) -> bool:
	return b>=0 and b<16 and (absi(a-b)==4 or (absi(a-b)==1 and floori(a/4.0)==floori(b/4.0)))


func pick_cell(i: int) -> bool:
	if i < 0 or i >= 16 or not playing or world_time >= deadline or world_time < reveal or i in opened:
		return false
	pending.clear()
	match mode:
		0:
			if opened.is_empty() and i != marks[0]:
				notice = "Начните с цифры 1"
				return false
			if not opened.is_empty():
				var delta: int = abs(opened.back()-i)
				if delta != 4 and (delta != 1 or floori(opened.back()/4.0) != floori(i/4.0)):
					notice = "Только по стороне"
					return false
			if i in marks and marks.find(i) != opened.filter(func(x): return x in marks).size():
				notice = "Соедините цифры по порядку"
				return false
			opened.append(i)
			notice = ""
			return i == marks.back()
		1:
			if i not in marks:
				notice = "Попробуйте ещё раз"
				opened.clear()
				reveal = world_time + 1.6
				return false
			opened.append(i)
			return opened.size() == 3
		2:
			if opened.size()%2 and grid[opened.back()] != grid[i]:
				pending = [opened.pop_back(),i]
				reveal = world_time + 0.75
				return false
			opened.append(i)
			return opened.size() == 16
		3:
			if grid[i] != marks[opened.size()]:
				notice = "Сначала возьмите отмеченный товар"
				return false
			notice = ""
			opened.append(i)
			return opened.size() == 8
		4:
			if not adjacent(kitten_slot,i) or i in marks:
				notice = "Идите на соседнюю клетку по стороне"
				return false
			if i in grid:
				var beyond := i+i-kitten_slot
				if not adjacent(i,beyond) or beyond in grid or beyond in marks or beyond==15:
					notice = "Для ящика нужно свободное место"
					return false
				grid[grid.find(i)] = beyond
			kitten_slot = i
			notice = ""
			return i==15
		5:
			if swap_from == -1:
				swap_from = i
				return false
			var tmp = grid[i]
			grid[i] = grid[swap_from]
			grid[swap_from] = tmp
			swap_from = -1
			for k in 16:
				if grid[k]!=floori(k/4.0):
					return false
			return true
	return false


func mischief_view() -> void:
	label_at("Кошачий переполох",0,91,46,GOLD,720)
	kitten(Vector2(111,194),151,7 if mode == 0 else 5,0.3*sin(world_time*5))
	label_at("Задание дня" if from_calendar else "Бонус  +20 монет",205,174,31,MINT,455)
	label_at("Осталось %d сек." % ceili(deadline-world_time),205,222,28,PAPER,455)
	label_at(TASKS[mode],25,300,30,PAPER,670)
	if mode == 3:
		for k in 8:
			var spot := Vector2(102+73*k,350)
			if k == opened.size():
				draw_circle(spot,33,GOLD)
			symbol(marks[k],spot,0.64)
			if k < opened.size():
				tick(spot,MINT)
	elif mode in [0,4]:
		hub_label(Rect2(204,319,312,62),"Смотать ленту" if mode==0 else "Вернуть ящики",false)
	elif mode == 5:
		label_at("Выберите две коробки" if swap_from<0 else "Теперь выберите вторую",0,365,25,GOLD,720)
	else:
		label_at("Показ" if reveal>world_time else "Открыто · %d" % opened.size(),0,363,28,GOLD,720)
	for i in 16:
		var r := cell(i)
		var spot := r.get_center()
		panel(r,Color("#265470") if i not in opened else Color("#267967"),19, MINT if i in opened else INK,3)
		if mode == 4:
			if i == kitten_slot:
				kitten(spot,126,0)
			elif i in grid:
				crate(2,spot)
			elif i in marks:
				label_at("×",r.position.x,spot.y+20,64,MUTED,141)
			elif i==15:
				star(spot,45,GOLD)
			elif adjacent(kitten_slot,i):
				paw(spot,23,MINT)
		elif mode == 5:
			crate(grid[i],spot)
			var pin := spot-Vector2(45,45)
			draw_circle(pin,25,INK)
			symbol(floori(i/4.0),pin,0.52)
			if i==swap_from:
				panel(r,Color.TRANSPARENT,18,GOLD,6)
		elif mode == 0:
			if i in marks:
				draw_circle(spot,33,GOLD)
				label_at(str(marks.find(i)+1),spot.x-32,spot.y+14,38,INK,64)
			else:
				draw_circle(spot,9,MUTED)
		elif mode == 1 and (i in opened or (i in marks and reveal>world_time)):
			star(spot,48,GOLD)
		elif mode == 3 or (mode == 2 and (i in opened or (i in pending and reveal>world_time))):
			if grid[i] < 6:
				symbol(grid[i],spot,1.05)
			elif grid[i] == 6:
				paw(spot,42,MINT)
			else:
				star(spot,47,GOLD)
		else:
			label_at("?",spot.x-50,spot.y+20,52,MUTED,100)
	if mode == 0:
		for k in range(1,opened.size()):
			var a := cell(opened[k-1]).get_center()
			var b := cell(opened[k]).get_center()
			draw_line(a.move_toward(b,33),b.move_toward(a,33),GOLD,16,true)
	label_at(notice if notice else "Основной заказ останется на месте",0,1057,26,MUTED,720)
	hub_label(EXIT_GAME,"К календарю" if from_calendar else "К заказу",true)
