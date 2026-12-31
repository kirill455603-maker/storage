extends RefCounted

const REWARDS := ["25 монет","3 подсказки","Игрушка","Особый заказ","Новая вещь","100 монет","Корона"]
const MILESTONES := [14,30,60,90]
const QUESTS := ["Заказы за 1 ход","Серии из 3 экспрессов","Золотые посылки","Печати Скотча","Смены без подсказок","Помощь Скотчу","Отправленные товары","Заказы по контуру"]
const WEEK := ["Картонный карнавал","Мята и лента","Ночной рейс","Мартовские коты"]
const GROUPS := ["Посылки","Сувениры","Редкости","Фото Скотча","Истории","Грузовики","Профессии"]
const CARDS := [
	["Письмо из лета","Шуршащий конверт","Сундук моряка","Коробка с эхом","Снежная почта","Секретный тубус","Подарок в пути","Лунная бандероль","Посылка без адреса"],
	["Самовар · Тула","Янтарь · Калининград","Мост · Владивосток","Чак-чак · Казань","Маяк · Мурманск","Пряник · Вязьма","Чай · Сочи","Малахит · Пермь","Валенки · Кукмор"],
	["Фарфоровая лапка","Золотая лента","Карта ветров","Фонарь смотрителя","Штучный хрусталь","Вечная лампа","Алмазный ярлык","Шёлковый бант","Перо удачи"],
	["Мой первый рейс","Снег из коробки","Ночное дежурство","Без тормозов","Ленточный танец","Скажите «мяу»","Лучший друг","Пять минут ещё","Король коробок"],
	["В гараже замурлыкала коробка","Котёнка назвали Скотчем","Кепку сшили из старого флага","Лапка стала первой печатью","Первым грузом была обувь","Водитель оставил клубок","Кот освоил погрузчик","Ночью он сторожил звёзды","На вывеске появилась лапа"],
	["Спринт","Север","Почтальон","Ветер","Карамель","Ракета","Сумерки","Полярник","Комета"],
	["Кладовщик","Почтальон","Смотритель","Водитель","Инженер","Фотограф","Диспетчер","Директор","Звёздный капитан"]]
var days := 0
var last := -1
var coupons := 0
var special := false
var quest_day := -1
var substitute := false
var score := 0
var paid := false
var week := -1
var weekly := 0
var badges := 0


func claim(game: RefCounted, today: int) -> bool:
	if today <= last:
		return false
	last = today
	days += 1
	var wallet = game.economy
	match (days-1)%7:
		0: wallet.coins += 25
		1: coupons += 3
		2,4:
			var options := [9,10,11] if days%7 == 3 else [18,19,20,21,22,23,24,25,26]
			for item in game.depot.gifts:
				options.erase(item)
			if options.is_empty():
				wallet.coins += 75
			else:
				var id: int = options.front()
				game.depot.gifts.append(id)
				game.depot.wear[floori(id/3.0)] = id
		3:
			if special:
				wallet.coins += 50
			special = true
		5: wallet.coins += 100
		6:
			if days > 7:
				wallet.coins += 150
	if days in MILESTONES:
		wallet.coins += days*10
	return true


func goal(day: int) -> int:
	return (1+floori(day/8.0)%5) * (10 if day%8 == 6 else 1)


func objective(game: RefCounted) -> int:
	var date: int = game.economy.day
	var replace: bool = substitute if quest_day == date else game.cleared < 8
	return 6 if date%8 == 7 and replace else date%8


func track(game: RefCounted, kind: int, amount := 1) -> void:
	var day: int = game.economy.day
	if quest_day != day:
		quest_day = day
		substitute = day%8 == 7 and game.cleared < 8
		score = 0
		paid = false
	if objective(game) == kind and not paid:
		score = mini(goal(day),score+amount)
	var period: int = floori((day+3)/7.0)
	if period != week:
		week = period
		weekly = 0
	if kind == 6 and weekly < 120:
		weekly = mini(120,weekly+amount)
		if weekly == 120:
			badges |= 1 << (week%4)
			game.economy.coins += 100


func snapshot() -> Dictionary:
	return {"substitute":substitute,"days":days,"last":last,"coupons":coupons,"special":special,"quest_day":quest_day,"score":score,"paid":paid,"week":week,"weekly":weekly,"badges":badges}


func restore(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	for key in snapshot():
		var v = data.get(key, false if key == "substitute" else null)
		if key in ["paid","special","substitute"]:
			if not v is bool:
				return false
		elif typeof(v) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(v) or v != int(v) or v < (-1 if key in ["last","week","quest_day"] else 0) or v > 10000000:
			return false
		set(key,v)
	return weekly <= 120 and badges < 16 and score <= goal(maxi(0,quest_day))
