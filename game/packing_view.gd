extends "res://game/journal_view.gd"

const Packing := preload("res://game/packing.gd")
const UNWRAP := Rect2(107,208,506,157)
const RETURN_ORDER := Rect2(44,1100,632,98)
const TONES := [Color("#8be6c7"),Color("#ffbc7a"),Color("#cba7ff")]
var loadout := Packing.new()
var loading_truck := false


func bay_rect(index: int) -> Rect2:
	var col := index%2
	if loadout.mirrored:
		col = 1-col
	return Rect2(50+col*316,450+floori(index/2.0)*143,302,132)


func load_button(i: int) -> Rect2:
	return Rect2(44+214*i,957,203,104)


func pack_action(pos: Vector2) -> int:
	if RETURN_ORDER.has_point(pos):
		return 700
	if loadout.done() and Rect2(44,957,632,104).has_point(pos):
		return 721
	if UNWRAP.has_point(pos):
		return 701
	for i in 6:
		if bay_rect(i).has_point(pos):
			return 710+i
	for i in 3:
		if load_button(i).has_point(pos):
			return 720+i
	return -1


func parcel(p: Dictionary, at: Vector2, vacant: bool) -> void:
	var t := loadout.tier
	var color: Color = TONES[p.tag] if t>=2 else PAPER
	var width := 119 if p.width==2 else 77
	panel(Rect2(at.x-128,at.y-45,width,90),INK if vacant else color,13,color,3)
	if not vacant or (t>=9 and p.row==1):
		symbol(p.kind,at+Vector2(-128+width/2.0,0),0.73)
	elif p.width==2:
		label_at("×2",at.x-128,at.y+11,31,color,width)
	var text: String = ["А","Б","В"][p.tag] if t>=2 else ""
	if t>=7:
		text += " · %d кг" % (1+p.row*4)
	elif t>=1 and p.row==2:
		text += " Холод"
	elif t>=3 and p.row==0:
		text += " Хрупкое"
	else:
		text += " Обычный"
	label_at(text,at.x-6,at.y+9,23,color,141)
	if p.pair:
		label_at("Пара",at.x,at.y+37,19,GOLD,128)


func draw_packing() -> void:
	var p := loadout
	label_at("Погрузка  ·  2 / 2",0,76,30,MINT,720)
	label_at(Packing.RULES[p.tier],24,145,41,PAPER,672)
	panel(UNWRAP,INK,24,GOLD,3)
	if not p.route_chosen:
		label_at("Выберите маршрут",0,304,33,GOLD,720)
	elif not p.returned:
		label_at("Вернуть лишнюю коробку",0,304,32,GOLD,720)
	elif p.locked:
		label_at("?    Снять ленту",0,304,35,GOLD,720)
	elif p.done():
		kitten(UNWRAP.get_center(),150,1)
	else:
		parcel(p.manifest[p.placed.size()],UNWRAP.get_center(),false)
	label_at(p.instruction(),28,417,26,PAPER,664)
	for i in 6:
		var r := bay_rect(i)
		var loaded := i in p.placed
		panel(r,Color("#1a5e58") if loaded else INK,18,GOLD if p.hint==i else MUTED,6 if p.hint==i else 2)
		parcel(p.manifest[p.placed.find(i)] if loaded else p.pads[i],r.get_center(),not loaded)
		if loaded:
			tick(r.position+Vector2(268,22),MINT,0.65)
	label_at(p.message if p.message else "Загружено  %d / 6" % p.placed.size(),29,921,24,GOLD,662)
	if not p.route_chosen:
		hub_label(load_button(0),"Левые",true)
		hub_label(load_button(2),"Правые",true)
	elif p.done():
		hub_label(Rect2(44,957,632,104),"Отправить заказ",true)
	else:
		hub_label(load_button(0),"Отменить",false)
		hub_label(load_button(1),"Совет",true)
		if p.tier>=5:
			hub_label(load_button(2),"Робот" if not p.robot_used else "Использован",not p.robot_used)
	hub_label(RETURN_ORDER,"Вернуться к коробкам",false)


func open_truck() -> void:
	var batch := []
	for i in shift.selected:
		batch.append(shift.board[i])
	loadout.begin(shift.level,shift.completed,batch)
	loading_truck = true


func change_load(action: int) -> void:
	var p := loadout
	p.message = ""
	if action == 700:
		loading_truck = false
	elif not p.route_chosen:
		if action in [720,722]:
			p.choose_route(action==722)
	elif action == 701:
		if not p.returned:
			p.returned = true
		else:
			p.locked = false
	elif action == 720 and not p.placed.is_empty():
		p.placed.pop_back()
		p.hint = -1
	elif action == 721 and not p.locked:
		p.hint = p.solve(p.placed)
	elif action == 722 and p.tier>=5 and not p.robot_used and not p.locked:
		if p.place(p.solve(p.placed)):
			p.robot_used = true
	elif action >= 710 and action < 716:
		p.place(action-710)
