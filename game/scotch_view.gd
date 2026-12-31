extends "res://game/express_view.gd"

const CAT := preload("res://game/scotch.webp")
const PORTRAIT := Rect2(13, 5, 107, 111)
const PET := Rect2(205, 107, 310, 270)
var album := false
var stamped := false
var petting := false


func kitten(at: Vector2, width: float, pose: int, bounce := 0.0) -> void:
	var size_px := Vector2(width * (1 - 0.07 * bounce), width * (1 + 0.07 * bounce))
	var tile := Vector2(pose % 2, floori((pose % 4) / 2.0)) * 320
	draw_texture_rect_region(MOODS if pose >= 4 else CAT, Rect2(at - size_px / 2 - Vector2(0, bounce * 10), size_px),
			Rect2(tile, Vector2.ONE * 320))


func paw(at: Vector2, radius: float, color: Color) -> void:
	for offset in [Vector2(-0.74, -0.15), Vector2(-0.30, -0.64), Vector2(0.30, -0.64), Vector2(0.74, -0.15)]:
		draw_circle(at + offset * radius, radius * 0.25, color, true, -1, true)
	for x in [-0.24, 0.24]:
		draw_circle(at + Vector2(x, 0.43) * radius, radius * 0.39, color, true, -1, true)
	draw_circle(at + Vector2(0, 0.22) * radius, radius * 0.4, color, true, -1, true)


func dye(i: int, slot: int) -> Color:
	if i == 7:
		return Color.from_hsv(fmod(slot * 0.17, 1.0), 0.59, 1)
	if i == 6:
		return MINT.lerp(Color("#b698ff"), (slot % 5) / 4.0)
	return Campaign.INKS[i][2]


func ink_rect(i: int) -> Rect2:
	return Rect2(40 + (i % 2) * 326, 600 + floori(i / 2.0) * 114, 314, 103)


func cat_album(t: float) -> void:
	var total := campaign.prints_total()
	label_at("След Скотча", 0, 81, 52, PAPER, 720)
	draw_circle(Vector2(360, 240), 133, Color("#103345"))
	for i in 12:
		var pos := Vector2(360, 240) + Vector2(204, 0).rotated(i * TAU / 12)
		pos.y = 240 + (pos.y - 240) * 0.55
		if absf(pos.x - 360) > 160:
			paw(pos, 18, dye(campaign.ink, i))
	living_cat(Vector2(360, 240), 258, petting)
	if petting:
		for side in [-1, 1]:
			sparks(Vector2(360 + 126 * side, 200), t, GOLD)
	label_at("Погладьте Скотча", 0, 402, 24, MUTED, 720)
	label_at("Печати  %d / %d     ·     Смена %d   %d/3" % [total, Campaign.COUNT * 3, shift.level + 1, shift.print_count()], 0, 454, 32, GOLD, 720)
	panel(Rect2(41, 472, 638, 12), INK, 6)
	if total:
		panel(Rect2(41, 472, 638.0 * total / (Campaign.COUNT * 3), 12), MINT, 6)
	label_at("Заказы 3–5  ·  Соберите товары на лапках.", 0, 527, 26, PAPER, 720)
	label_at("Если лапка одна, поставьте туда последнюю коробку.", 0, 565, 24, MUTED, 720)
	for i in Campaign.INKS.size():
		var ink: Array = Campaign.INKS[i]
		var rect := ink_rect(i)
		var open := total >= int(ink[1])
		var color := dye(i, 2) if open else MUTED
		panel(rect, Color("#204659") if open else INK, 19, color if campaign.ink == i else Color.TRANSPARENT, 3)
		var spot := rect.position + Vector2(46, 51)
		paw(spot, 26, color)
		if i >= 6:
			for k in 4:
				draw_circle(spot + Vector2(k * 12 - 18, 33), 5, dye(i, k))
		label_at(ink[0], spot.x + 33, spot.y - 3, 26, PAPER, 219)
		var status := "Выбрано" if campaign.ink == i else "Выбрать"
		if not open:
			status = "Печати · %d / %d" % [total, ink[1]]
		label_at(status, spot.x + 33, spot.y + 29, 22, color, 219)


func cat_jump(t: float) -> void:
	var u := minf(1, t / 0.64)
	var x := lerpf(-92, 562, u)
	for i in 7:
		var pos := Vector2(75 + i * 70, 789 + 17 * (i % 2))
		if pos.x < x:
			paw(pos, 22, dye(campaign.ink, i))
	kitten(Vector2(x, 727 - 228 * sin(PI * u)), 191, 3 if u < 1 else 1, sin(u * TAU))
	if u >= 1:
		var v := (t - 0.64) / 0.36
		var total := campaign.prints_total()
		var title := "Печать Скотча  +1"
		for ink in Campaign.INKS:
			if total == ink[1]:
				title = "Новый след «%s»" % ink[0]
		panel(Rect2(44, 649, 428, 100), INK, 24, GOLD, 3)
		label_at(title, 47, 691, 30, GOLD, 422)
		label_at("Нажмите на кота вверху", 47, 726, 23, PAPER, 422)
		sparks(Vector2(550, 783), v, GOLD)


const MOODS := preload("res://game/moods.webp")
var last_touch := Time.get_ticks_msec() * 0.001
var idle := 0.0
var emotion := 0
var until := 0.0
var speech_end := -10.0
var words := PackedStringArray()


func touch_cat() -> void:
	if idle >= 22:
		react(6, "")
	last_touch = Time.get_ticks_msec() * 0.001
	idle = 0


func react(frame: int, line: String, important := false) -> void:
	emotion = frame
	until = Time.get_ticks_msec() * 0.001 + 1.65
	if line.is_empty() or (not important and until < speech_end + 10):
		return
	var mid := line.length() / 2.0
	var split := line.find(" ")
	for i in line.length():
		if line[i] == " " and absf(mid - i) < absf(mid - split):
			split = i
	words = PackedStringArray([line.left(split), line.substr(split + 1)])
	speech_end = until + 1.45


func cat_frame(happy: bool) -> int:
	if petting:
		return 1
	if world_time < until:
		return emotion
	if idle >= 22:
		return 2
	if idle >= 11 and idle < 14:
		return 7
	if happy:
		return 1
	return 4 if fmod(idle, 4.2) > 4.03 else 0


func living_cat(at: Vector2, width: float, happy: bool) -> void:
	if campaign.reduced:
		kitten(at,width,cat_frame(happy))
		return
	var frame := cat_frame(happy)
	var scale_px := width / 320.0
	var beat := sin(world_time * 3)
	if frame == 7:
		var end := at + Vector2(153, 82 + 28 * beat) * scale_px
		draw_line(at, end, GOLD, 11 * scale_px, true)
	if frame == 2:
		label_at("Z", at.x + width * 0.33, at.y - width * 0.33 + beat * 3, int(width * 0.18), PAPER)
	if frame == 1 and world_time < until:
		var phase := 1.65 - (until - world_time)
		if phase >= 0 and phase < 0.56:
			var u := phase / 0.56
			panel(Rect2(at + Vector2(-78,55) * scale_px,Vector2(156,86) * scale_px), Color("#c97939"), 6)
			panel(Rect2(at + Vector2(-14,55) * scale_px,Vector2(28,69) * scale_px), GOLD, 3)
			kitten(at + Vector2(-50 * (1-u), -48 * sin(u * PI)) * scale_px, width * 0.76, 3)
			return
	if frame in [0, 6, 7]:
		# Move the ears independently, keeping the cap and eyes anchored.
		var xs := [0, 35, 75, 120, 176, 218, 257, 320]
		var ys := [0, 20, 64, 106, 320]
		var points := PackedVector2Array()
		var uv := PackedVector2Array()
		for y in ys:
			for x in xs:
				var p := Vector2(x,y)
				uv.append((p + Vector2(frame % 2, 1 if frame >= 6 else 0) * 320) / 640.0)
				if frame == 6 and x >= 176 and y < 106:
					p.x += 17 * beat * (1.0 - y / 106.0)
				elif frame == 7 and x >= 218:
					p.y += beat * 9
				if frame == 0 and y < 106 and (x <= 75 or x >= 218):
					p.x += (1.0 - y / 106.0) * 13 * sin(world_time * 13) * pow(maxf(0,beat), 4)
				points.append(at + (p - Vector2(160,160 + beat * 3)) * scale_px)
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), ear_indices, points, PackedColorArray([Color.WHITE]), uv, PackedInt32Array(), PackedFloat32Array(), MOODS.get_rid() if frame >= 6 else CAT.get_rid())
		return
	kitten(at, width, frame, 0.35 * beat if frame != 1 else sin(world_time * 8) * 0.66)


var ear_indices := _grid()


func _grid() -> PackedInt32Array:
	var indices := PackedInt32Array()
	for row in 4:
		for col in 7:
			var i := row * 8 + col
			indices.append_array(PackedInt32Array([i, i+1, i+8, i+1, i+9, i+8]))
	return indices


const DISPATCH := preload("res://game/dispatch.webp")
const SPRITES := [Rect2(0,0,384,348),Rect2(385,0,383,348),Rect2(0,351,365,408),Rect2(366,351,402,408)]


func shipment_sprite(index: int, at: Vector2, width: float) -> void:
	var src: Rect2 = SPRITES[index]
	var extent := src.size * width / src.size.x
	draw_texture_rect_region(DISPATCH,Rect2(at-extent/2,extent),src)


func dispatch_effect(cargo: Array, t: float, paint := MINT, streak_color := MINT) -> void:
	var belt := smoothstep(0.54,0.78,t)
	var away := smoothstep(0.78,1,t)
	var point := Vector2(315 + 191*belt,612 - 22*sin(belt*PI))
	panel(Rect2(95,690,508,32),INK,16,paint,3)
	for i in 12:
		var x := 114 + fmod(39*i+390*t,468.0)
		draw_circle(Vector2(x,706),8,Color("#58778b"))
		draw_circle(Vector2(x+2,704),4,PAPER)
	if t < 0.78:
		var frame := 0 if t < 0.33 else 1 if t < 0.48 else 2
		shipment_sprite(frame,point,210 - 96*belt - 18*sin(PI*smoothstep(0.42,0.55,t)))
		for i in cargo.size():
			var u := clampf((t - i*0.012)/0.26,0,1)
			if u < 1:
				var p: Vector2 = cargo[i][0].lerp(point,u)
				symbol(cargo[i][1],p-Vector2(0,112*sin(PI*u)),1.18-u)
		if t > 0.25 and t < 0.62:
			var leap := sin(PI*(t-0.25)/0.37)
			kitten(Vector2(148+90*leap,587-91*leap),162*leap,3,leap)
		if frame == 2:
			sparks(point,(t-0.48)/0.30,streak_color)
	if t >= 0.52:
		var van := Vector2(846-293*smoothstep(0.52,0.74,t)+320*away,608+3*sin(48*t))
		shipment_sprite(3,van,239)
