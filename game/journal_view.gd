extends "res://game/mischief.gd"

const PHOTOS := preload("res://game/photos.webp")
const Journal := preload("res://game/journal.gd")
const CLAIM_GIFT := Rect2(68,456,584,94)
const OPEN_BOOK := Rect2(68,956,584,100)
const CLAIM_TASK := Rect2(68,632,584,85)
const LEFT := Rect2(38,155,100,92)
const RIGHT := Rect2(582,155,100,92)
var diary := false
var book := false
var spread := 3
var viewed := -1


func card_rect(i: int) -> Rect2:
	return Rect2(38 + i%3*218,279+floori(i/3.0)*248,207,232)


func required_shift(i: int) -> int:
	return i*10+1 if spread == 3 else 1 + ((i*11+spread*3)%100)


func journal_view() -> void:
	var j := campaign.journal
	var day := campaign.economy.day
	var week := Economy.week(day)
	label_at("Календарь Скотча",0,89,48,PAPER,720)
	label_at("Дней с подарками · %d" % j.days,0,157,31,MINT,720)
	label_at("Пропустили день? Прогресс сохранится",0,203,25,MUTED,720)
	for i in 7:
		var x := 38+(i%4)*163 + 81*int(i>=4)
		var y := 234+104*floori(i/4.0)
		var on := i == j.days%7
		panel(Rect2(x,y,153,95),MINT if on else INK,14)
		label_at("День %d" % (i+1),x,y+34,22,INK if on else MUTED,153)
		label_at(Journal.REWARDS[i],x,y+72,23,INK if on else PAPER,153)
	hub_label(CLAIM_GIFT,"Получить подарок" if day>j.last else "Сегодня уже получено",day>j.last)
	label_at("Бонус за 14, 30, 60 и 90 дней · 10 монет за день",0,590,24,GOLD,720)
	var count := j.score if j.quest_day == day else 0
	var can := count == j.goal(day) and not j.paid
	var note := "Получено" if j.paid and j.quest_day == day else "+35"
	if day%8 in [2,5] and count<j.goal(day):
		note = "Играть"
	hub_label(CLAIM_TASK,"%s · %d/%d · %s" % [Journal.QUESTS[j.objective(campaign)],count,j.goal(day),note],can)
	label_at(Journal.WEEK[week%4],0,775,32,PAPER,720)
	label_at("Товары за неделю · %d/120 · +100 и значок" % (j.weekly if week==j.week else 0),0,820,25,MUTED,720)
	for k in 4:
		star(Vector2(267+k*62,863),20,PAINT[k] if j.badges & (1<<k) else INK)
	var status := "Экспресс-заказ · +50 монет" if j.special else "Бесплатные подсказки · %d" % j.coupons
	label_at(status,0,925,27,MINT,720)
	hub_label(OPEN_BOOK,"Альбом · 63 карточки",true)


func draw_card(i: int, r: Rect2) -> void:
	var open := required_shift(i) <= campaign.cleared
	var at := r.get_center()
	panel(r,PAPER if open else INK,18,MINT if open else MUTED,2)
	if not open:
		paw(at-Vector2(0,20),37,MUTED)
		label_at("Смена %d" % required_shift(i),r.position.x,at.y+69,24,MUTED,r.size.x)
		return
	var side := r.size.x-26
	var box := Rect2(r.position+Vector2(13,11),Vector2.ONE*side)
	var p := box.get_center()
	var tint := Color.from_hsv(i/9.0,0.65,0.87)
	if spread == 3:
		draw_texture_rect_region(PHOTOS,box,Rect2(320*(i%3)+4,320*floori(i/3.0)+4,312,312))
	else:
		panel(box,tint.lightened(0.52),16)
		draw_set_transform(origin()+p,0,Vector2.ONE*side/175)
		match spread:
			0: crate(i%6,Vector2.ZERO)
			1,2: symbol((i+spread)%6,Vector2.ZERO,1.7)
			4,6: kitten(Vector2.ZERO,156,i%8)
			5:
				draw_set_transform(origin()+p,0,Vector2.ONE*side/87)
				truck(Vector2.ZERO,tint,INK)
		draw_set_transform(origin())
		star(box.position+Vector2(22,22),19,tint)
	label_at(Journal.CARDS[spread][i],r.position.x,r.end.y-14,28 if viewed>=0 else 21,INK,r.size.x)


func album_view() -> void:
	label_at("Альбом Скотча",0,96,44,GOLD,720)
	hub_label(LEFT,"‹",true)
	hub_label(RIGHT,"›",true)
	label_at(Journal.GROUPS[spread],140,211,34,PAPER,440)
	if viewed >= 0:
		draw_card(viewed,Rect2(56,306,608,666))
	else:
		for i in 9:
			draw_card(i,card_rect(i))
	label_at("Открывайте карточки за пройденные смены",0,1062,24,MUTED,720)
