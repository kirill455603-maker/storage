extends "res://game/scotch_view.gd"

const HOME_DOOR := Rect2(376, 565, 294, 91)
const ROOM := Rect2(38, 342, 644, 300)
const TINT := [Color("#65e9c2"), Color("#ff9362"), Color("#aa8eff")]
const SPOTS := [Vector2(145,527),Vector2(140,442),Vector2(593,451),Vector2(471,563),Vector2(567,578),Vector2(342,577)]
var home := false
var group := 0
var visit_time := -10.0
var feedback := ""


func category(i: int) -> Rect2:
	return Rect2(38 + i%3 * 217, 656 + floori(i/3.0)*73, 209, 66)


func offer(i: int) -> Rect2:
	return Rect2(38 + i*217, 883, 209, 139)


func shop_action(id: int) -> bool:
	var depot := campaign.depot
	if not depot.furnish(id, campaign.economy, campaign.prints_total()):
		feedback = "Нужно печатей · %d" % Depot.STAMPS[id%3] if campaign.prints_total() < Depot.STAMPS[id%3] else "Не хватает монет"
		return false
	visit_time = world_time
	feedback = "Мур-р-р!" if depot.wear[group] == id else "Убрано в шкаф"
	return true


func cat_room() -> void:
	var depot := campaign.depot
	panel(ROOM, Color("#476884"), 24)
	panel(Rect2(38,498,644,144), Color("#aa6548"), 23)
	for i in 4:
		draw_line(Vector2(50,515+i*34),Vector2(670,515+i*34),Color("#8b513e"),3)
	panel(Rect2(222,349,272,106), INK, 17)
	label_at("Уголок Скотча",222,391,30,PAPER,272)
	label_at("%d / 27  ·  Печатей %d" % [depot.gifts.size(),campaign.prints_total()],222,430,23,GOLD,272)
	for i in [5,1,2,0,3,4]:
		var id := depot.wear[i]
		if id < 0:
			continue
		var c: Color = TINT[id%3]
		var at: Vector2 = SPOTS[i]
		match i:
			0:
				panel(Rect2(at-Vector2(85,31),Vector2(170,69)), c, 31, INK, 5)
				panel(Rect2(at-Vector2(67,21),Vector2(134,35)), c.darkened(0.3), 18)
			1:
				panel(Rect2(78,405,126,108), c, 16, INK, 5)
				draw_colored_polygon(PackedVector2Array([Vector2(58,410),Vector2(141,356),Vector2(222,410)]), c.darkened(0.33))
				panel(Rect2(103,434,75,78), INK, 30)
			2:
				panel(Rect2(577,397,32,118), GOLD, 12)
				for k in 9:
					draw_line(Vector2(577,409+k*11),Vector2(609,401+k*11),INK,2)
				for y in [390,509]:
					panel(Rect2(540,y,105,19), c, 9)
			3:
				at.x += 25*sin(decor_time*5)
				draw_circle(at, 26, c)
				draw_arc(at, 18, 0, PI, 16, PAPER, 4)
			4:
				panel(Rect2(525,562,92,42),c,17,INK,4)
				panel(Rect2(531,561,80,13),PAPER,6)
			5:
				panel(Rect2(195,528,284,94),c,42,INK,5)
				panel(Rect2(212,542,250,66),c.darkened(0.17),31,PAPER,3)
		if id%3 == 2:
			star(at, 13, GOLD)
	var age := world_time - visit_time
	var interacting := age < 3 and depot.wear[group] >= 0
	var cat := Vector2(335,548)
	if interacting and group < 6 and not campaign.reduced:
		cat = cat.lerp(SPOTS[group] - Vector2(0,32), smoothstep(0,0.65,age) * (1-smoothstep(2.35,3,age)))
		cat.y -= 27 * sin(PI * clampf(age/0.65,0,1))
		if group in [2,3,4]:
			cat += Vector2(-49, 12*sin(age*12))
	var pose := 0
	if interacting:
		pose = [2,0,6,3,4,6,1,1,1][group]
	kitten(cat, 151, pose, 0.22*sin(decor_time*3))
	if campaign.journal.days >= 7:
		for x in [-24,0,24]:
			star(cat+Vector2(x,-76),17,GOLD)
	for i in [8,7,6]:
		var id := depot.wear[i]
		if id < 0:
			continue
		var color: Color = TINT[id%3]
		var y := cat.y + (39 if i == 8 else 14 if i == 7 else -58)
		var w := 40 if i == 8 else 31
		panel(Rect2(cat.x-w,y,2*w,27 if i==8 else 13),color,6,INK,2)
		if i == 7:
			draw_circle(Vector2(cat.x,y+12),8,GOLD)
		else:
			star(Vector2(cat.x,y+7),9,GOLD)
	for i in 9:
		var r := category(i)
		panel(r, MINT if i == group else INK, 17)
		label_at(Depot.GROUPS[i],r.position.x,r.position.y+43,24,INK if i==group else PAPER,209)
	for i in 3:
		var id := group*3+i
		var r := offer(i)
		panel(r,INK,18,TINT[i],3)
		label_at(Depot.STYLES[i],r.position.x,924,24,TINT[i],209)
		var owned := id in depot.gifts
		var cost := "В шкафу" if owned else "%d монет" % Depot.PRICES[i]
		var action := "Убрать" if id == depot.wear[group] else "Выбрать" if owned else "Купить"
		if not owned and campaign.prints_total() < Depot.STAMPS[i]:
			action = "Печати · %d" % Depot.STAMPS[i]
		label_at(cost,r.position.x,963,24,PAPER,209)
		label_at(action,r.position.x,1000,23,GOLD,209)
	label_at(feedback if feedback else "Коснитесь комнаты, чтобы позвать Скотча",0,1066,25,MUTED,720)
