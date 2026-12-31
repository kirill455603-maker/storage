extends SceneTree

var view
var frame := 0
var dry := DisplayServer.get_name() == "headless"

func _initialize():
	call_deferred("record")

func frames(count: int):
	for i in count:
		if dry:
			await process_frame
		else:
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			if img.save_jpg("res://build/frames/%04d.jpg" % frame, 0.94) != OK:
				quit(1)
				return
		frame += 1

func drag(from: int, to: int):
	var a: Vector2 = view.center(from)
	var b: Vector2 = view.center(to)
	view._press(0,a,true,false)
	for i in 28:
		view._drag(a.lerp(b,smoothstep(0,27,i)))
		await frames(1)
	await frames(8)
	view._press(0,b,false,false)
	await frames(20)

func tap(pos: Vector2):
	view._press(0,pos,true,false)
	await frames(3)
	view._press(0,pos,false,false)
	await frames(17)

func pick(source: int, aim: Vector2) -> int:
	var g = view.shift
	var best := -1
	var score := INF
	for target in g.board.size():
		if source == target or not g.can_move(source,target):
			continue
		var cells = g.destinations(target,g.bundle) if source == view.Shift.INTAKE else g.translated(source,target)
		var avg := Vector2.ZERO
		var cost := 0.0
		for cell in cells:
			avg += view.center(cell)
			if cell in g.layout.get("rotor",[]):
				cost += 1000
		avg /= cells.size()
		cost += avg.distance_to(aim)
		if cost < score:
			score = cost
			best = target
	return best

func record():
	root.size = Vector2i(720,1280)
	for rank in 7:
		view = preload("res://game/main.tscn").instantiate()
		view.save_path = ""
		root.add_child(view)
		var n = view.Campaign.Depot.MILESTONES[rank]
		view.campaign.cleared = n
		view.campaign.select(n)
		view.shift.expand_to(rank)
		view.queue_redraw()
		await frames(18)
		var intake = view.Shift.INTAKE
		if rank == 0:
			await drag(intake,5)
			await tap(view.ACTION.get_center())
			await frames(62)
		else:
			await tap(view.center(intake))
			var target = pick(intake, Vector2(430,695))
			print("Stage ",rank," shape=",view.shift.bundle," target=",target)
			if target < 0:
				quit(1)
				return
			await drag(intake,target)
			var next = pick(intake, Vector2(235,805))
			if rank in [1,3,6] and not view.shift.pallet_at(target).is_empty():
				var dest = pick(target,Vector2(190,780))
				if dest >= 0:
					await drag(target,dest)
				else:
					await drag(intake,next)
			elif next >= 0:
				await drag(intake,next)
			else:
				await tap(view.center(target))
				await frames(36)
			await frames(6)
			print("Pallets ",view.shift.pallets," received ",view.shift.cursor," moves ",view.shift.moves)
		print("End frame ",frame)
		view.free()
	if not dry:
		view = preload("res://game/main.tscn").instantiate()
		view.save_path = ""
		root.add_child(view)
		view.campaign.cleared = 95
		view.campaign.select(95)
		view.shift.expand_to(6)
		view.queue_redraw()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://build/loading/shift-096.png")
		view.free()
	await create_timer(1.0).timeout
	quit()
