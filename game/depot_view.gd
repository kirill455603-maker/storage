extends "res://game/art.gd"

const Depot := preload("res://game/depot.gd")
const MEDAL_PAGE := 5
enum Section { GROWTH, STYLE, MEDALS }
var section := Section.GROWTH
var medal_page := 0


func section_rect(i: int) -> Rect2:
	return Rect2(31 + 222 * i, 238, 213, 78)


func decor_rect(i: int) -> Rect2:
	return Rect2(38, 676 + i * 100, 644, 90)


func medal_rect(i: int) -> Rect2:
	return Rect2(38, 338 + i % MEDAL_PAGE * 126, 644, 116)


func medal_page_rect(i: int) -> Rect2:
	return Rect2(38 + i * 330, 978, 314, 88)


func lights(x: float, y: float, count: int, step: float) -> void:
	for i in count:
		var pos := Vector2(x + step * i, y)
		draw_circle(pos, 14, Color(1, 0.9, 0.3, 0.18))
		draw_circle(pos, 7, GOLD)
		draw_circle(pos, 4, PAPER)


func shrub(x: float, y: float) -> void:
	for i in 3:
		var leaf := Vector2(x + 14 * (i-1), y - 25 - 18 * int(i == 1))
		draw_circle(leaf, 16, Color("#197958"))
		draw_circle(leaf - Vector2(3, 5), 13, Color("#68db85"))
	panel(Rect2(x - 18, y - 14, 36, 27), Color("#e27854"), 6)
	panel(Rect2(x - 21, y - 16, 42, 9), Color("#ffae76"), 3)


func depot_scene(rank_index: int, active: Array, factor := 1.0, at := Vector2(360, 496)) -> void:
	var base := origin() + at - Vector2(360, 496) * factor
	draw_set_transform(base, 0, Vector2.ONE * factor)
	var night := smoothstep(-0.45, 0.45, -cos(decor_time * TAU / 60))
	var sky := Color("#81cdec").lerp(Color("#25335c"), night)
	panel(Rect2(38, 334, 644, 323), sky, 28)
	draw_circle(Vector2(594, 389), 35, PAPER)
	for i in 14:
		var h := 31 + (i * 73) % 70
		panel(Rect2(41 + 45 * i, 492 - h, 47, h), sky.darkened(0.23), 4)
		for j in 3:
			panel(Rect2(47 + 45 * i + j * 12, 500 - h, 6, 12), sky.lightened(0.18), 1)
	panel(Rect2(38, 484, 644, 173), Color("#344b60"), 24)
	draw_rect(Rect2(38, 484, 644, 135), Color("#344b60"))
	for i in 10:
		panel(Rect2(57 + i * 63, 616, 39, 5), Color("#aec5ce"), 2)
	if rank_index >= 5:
		for x in [65, 557]:
			panel(Rect2(x, 355, 98, 69), INK, 9, MINT, 3)
			for i in 4:
				panel(Rect2(x + 10 + i * 21, 367, 14, 38), GOLD if rank_index == 6 else MUTED, 3)
	if rank_index == 6:
		for i in 5:
			star(Vector2(281 + i * 40, 350), 13, GOLD)
	var bays := mini(rank_index + 1, 5)
	var width := 116 * bays
	var left := 360 - width / 2.0
	panel(Rect2(left - 9, 429, width + 18, 139), Color("#cf7949"), 8)
	panel(Rect2(left - 20, 417, width + 40, 23), GOLD, 7)
	for i in bays:
		var x := left + 116 * i
		panel(Rect2(x + 9, 455, 98, 109), INK, 6)
		for j in 3:
			panel(Rect2(x + 11, 457 + 10 * j, 94, 8), Color("#7697aa"), 2)
		for j in 3:
			var bx := x + 23 + (j % 2) * 37 + 8 * sin(decor_time*2 + i)
			var by := 529 - floori(j / 2.0) * 35
			panel(Rect2(bx, by, 33, 32), PAINT[(i + j) % 6], 5)
			panel(Rect2(bx + 12, by, 9, 12), PAPER, 1)
		for k in 6:
			var roller := Vector2(x+16+14*k,560)
			draw_circle(roller,5,MUTED)
			draw_line(roller,roller+Vector2(4,0).rotated(decor_time*4),INK,2)
		if active[Depot.Decor.LIGHTS]:
			lights(x + 20, 447, 4, 25)
	panel(Rect2(left - 17, 562, width + 34, 13), Color("#172732"), 5)
	if active[Depot.Decor.SIGN]:
		panel(Rect2(247, 358, 226, 58), INK, 12, MINT, 4)
		label_at("МОЙ СКЛАД", 247, 398, 29, MINT, 226)
	else:
		panel(Rect2(319, 365, 82, 52), INK, 11)
		star(Vector2(343, 390), 15, GOLD)
		label_at(str(rank_index + 1), 356, 401, 29, PAPER, 35)
	if active[Depot.Decor.PLANTS]:
		for x in [88, 140, 584, 634]:
			shrub(x, 584)
	var travel := decor_time * 0.52
	draw_set_transform(base + Vector2(360 - 230 * cos(travel), 592) * factor, 0, Vector2(1 if sin(travel) >= 0 else -1,1) * 1.65 * factor)
	truck(Vector2.ZERO, MINT if active[Depot.Decor.VAN] else PAPER, INK)
	if active[Depot.Decor.VAN]:
		star(Vector2(-12, -5), 7.6, INK)
	draw_set_transform(origin())


func depot_panel(game: RefCounted) -> void:
	for i in Section.size():
		var rect := section_rect(i)
		panel(rect, MINT if i == section else INK, 20)
		label_at(["Развитие", "Декор", "Достижения"][i], rect.position.x, 286, 26, INK if i == section else PAPER, 213)
	if section == Section.MEDALS:
		_medals(game)
		return
	var rank_index: int = game.rank()
	depot_scene(rank_index, game.depot.enabled)
	panel(Rect2(381, 580, 280, 65), INK, 20, GOLD, 3)
	label_at("Домик Скотча  ›", 381, 621, 27, GOLD, 280)
	if section == Section.STYLE:
		_decor_list(game)
		return
	panel(Rect2(38, 679, 644, 386), Color("#214458"), 24)
	label_at(Depot.LEVELS[rank_index], 66, 740, 35, PAPER, 427)
	label_at("Ур. %d / 7" % (rank_index + 1), 505, 738, 29, GOLD)
	label_at("Поле %d×%d  ·  Груз до %d  ·  Доход" % [game.active.dimensions.x, game.active.dimensions.y, rank_index + 1], 67, 799, 25, MUTED)
	coin(Vector2(550, 789), 21)
	label_at("+%d" % (5 + rank_index), 587, 800, 30, GOLD)
	for i in Depot.MILESTONES.size():
		var x := 87 + 91 * i
		if i > 0:
			draw_line(Vector2(x - 91, 874), Vector2(x, 874), MINT if i <= rank_index else INK, 11)
	for i in Depot.MILESTONES.size():
		var x := 87 + 91 * i
		var on := i <= rank_index
		draw_circle(Vector2(x, 874), 32, MINT if on else INK)
		star(Vector2(x, 874), 20, INK if on else MUTED)
		label_at(str(Depot.MILESTONES[i]), x - 50, 949, 27, PAPER, 100)
	var info := "Максимальный уровень склада"
	if rank_index + 1 < Depot.MILESTONES.size():
		info = "Пройдено смен для роста   %d / %d" % [game.cleared, Depot.MILESTONES[rank_index + 1]]
	label_at(info, 0, 1019, 29, MINT, 720)


func _decor_list(game: RefCounted) -> void:
	for i in Depot.DECOR.size():
		var rect := decor_rect(i)
		var y := rect.position.y
		var owned: bool = game.depot.owned[i]
		var on: bool = game.depot.enabled[i]
		var price: int = Depot.DECOR[i][1]
		var can_pay: bool = game.economy.coins >= price
		panel(rect, Color("#214458"), 20, MINT if on else Color("#355c70"), 2)
		label_at(Depot.DECOR[i][0], 61, y + 55, 27, PAPER)
		var face := (INK if on else MINT) if owned else (GOLD if can_pay else INK)
		panel(Rect2(435, y + 9, 234, 72), face, 17)
		if owned:
			label_at("Снять" if on else "Поставить", 435, y + 55, 27, MINT if on else INK, 234)
		else:
			coin(Vector2(468, y + 43), 18)
			var caption := "Купить · %d" % price if can_pay else "Цена · %d" % price
			label_at(caption, 490, y + 54, 25, INK if can_pay else GOLD, 168)


func _medals(game: RefCounted) -> void:
	for i in range(medal_page * MEDAL_PAGE, (medal_page + 1) * MEDAL_PAGE):
		var entry: Array = Depot.MEDALS[i]
		var y := medal_rect(i).position.y
		var ready: bool = game.medal_ready(i)
		var claimed: bool = game.depot.claimed[i]
		panel(medal_rect(i), Color("#214458"), 22, GOLD if ready else Color("#355c70"), 3)
		var medal := Vector2(93, y + 54)
		for side in [-1, 1]:
			draw_line(medal, medal + Vector2(side * 14, 39), PAINT[0] if ready or claimed else INK, 16)
		draw_circle(medal, 34, INK)
		draw_circle(medal, 29, GOLD if ready or claimed else Color("#557282"))
		star(medal, 21, INK)
		label_at(entry[0], 144, y + 47, 28, PAPER)
		label_at(entry[1], 144, y + 87, 23, MUTED, 0, false)
		panel(Rect2(487, y + 12, 181, 92), GOLD if ready else INK, 17)
		if claimed:
			tick(Vector2(574, y + 40), MINT)
			label_at("Получено", 487, y + 86, 23, MINT, 181)
		else:
			coin(Vector2(541, y + 39), 17)
			label_at("+%d" % entry[3], 568, y + 48, 25, INK if ready else GOLD)
			var progress := "%d / %d" % [game.medal_progress(i), entry[2]]
			label_at("Забрать" if ready else progress, 487, y + 86, 23, INK if ready else MUTED, 181)
	for i in 2:
		var rect := medal_page_rect(i)
		panel(rect, GOLD if medal_page == i else Color("#214458"), 20)
		label_at(["1 – 5", "6 – 10"][i], rect.position.x, 1032, 28, INK if medal_page == i else PAPER, 314)
